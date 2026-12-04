-- Quartermaster: planning enchants.
--
-- Each enchantable slot can have a planned enchant next to its planned
-- item, and the Stats tab counts it. Where the pieces come from:
--   the enchants: the game's own spell data, looked up like item names
--     (Index.lua): the client's enchanting spells are named "Enchant
--     Gloves - Agility" and so on, so their names are read once in the
--     background. The name before " - " is taken from one known spell per
--     slot, so it works in every client language. AtlasLoot's Enchanting
--     list is added when AtlasLoot happens to be installed; not needed.
--   what an enchant gives: the game's own spell description
--     ("Permanently enchant gloves to increase Agility by 5."), read into
--     stats
--   what's on your gear now: the "Enchanted:" line of the worn item's
--     tooltip (C_TooltipInfo), read the same way
-- A planned enchant replaces the current one in the plan's numbers:
-- planned minus current. "Keep current enchant" (nothing planned) changes
-- nothing; "No enchant" takes the current one off.
--
-- Stats are read from English text; in other client languages the enchant
-- still shows, but its stats aren't counted.

local _, QM = ...
local Enchants = QM:RegisterModule("Enchants", {})
Enchants.kind = {}           -- spellID -> "Weapon", "2H Weapon", ... (from its name)

-- Slots enchants go on, and the AtlasLoot categories (English names, and
-- AtlasLoot's own translations when it has them) for each.
Enchants.SLOTS = {
    [15] = { "Cloak" }, [5] = { "Chest" }, [9] = { "Wrist" }, [10] = { "Hand" }, [8] = { "Feet" },
    [16] = { "Weapon", "2H Weapon" }, [17] = { "Weapon", "Shield" },
}
local NONE = 0                       -- plan.enchants[slot] = 0: no enchant

-- One enchanting spell per kind (Classic spell IDs), for the localized
-- name before " - ": "Enchant Gloves", "Handschuhe verzaubern", ...
local REFERENCE = {
    Hand = 13815, Feet = 7867, Wrist = 20011, Chest = 7420, Cloak = 7454,
    Weapon = 7786, ["2H Weapon"] = 7745, Shield = 20017,
}
-- Spell IDs looked at: the Classic-era range. The client also has modern
-- enchants, at much higher IDs, which aren't in WoW Forever.
Enchants.MAX_SPELL = 60000
local SCAN_STEP = 2000

local LINE_ENCHANT = 15              -- Enum.TooltipDataLineType.ItemEnchantmentPermanent

-- Stat words in enchant texts -> the item stat keys the game uses.
local WORDS = {
    agility = "ITEM_MOD_AGILITY_SHORT", strength = "ITEM_MOD_STRENGTH_SHORT",
    stamina = "ITEM_MOD_STAMINA_SHORT", intellect = "ITEM_MOD_INTELLECT_SHORT",
    spirit = "ITEM_MOD_SPIRIT_SHORT", armor = "RESISTANCE0_NAME",
    defense = "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT", ["attack power"] = "ITEM_MOD_ATTACK_POWER_SHORT",
}
local PRIMARY = { "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT", "ITEM_MOD_STAMINA_SHORT",
    "ITEM_MOD_INTELLECT_SHORT", "ITEM_MOD_SPIRIT_SHORT" }

-- "+5 Agility", "increase Agility by 5", "all stats by 3" -> { key = value }.
function Enchants:Parse(text)
    local out = {}
    if type(text) ~= "string" then return out end
    local t = text:lower()
    -- Procs and short effects ("increases Strength by 100 for 15 sec") aren't
    -- lasting stats: not counted.
    if t:find("%d+ sec") or t:find("chance") or t:find("when attacking") then return out end
    local function put(word, n)
        n = tonumber(n)
        if not n then return end
        word = word:gsub("^%s+", ""):gsub("%s+$", "")
        if word == "all stats" or word == "all attributes" then
            for _, k in ipairs(PRIMARY) do out[k] = (out[k] or 0) + n end
            return
        end
        local key = WORDS[word]
        if key then out[key] = (out[key] or 0) + n end
    end
    -- "... increase Agility by 5"
    for word, n in t:gmatch("([%a ]+) by (%d+)") do
        put((word:gsub("^.*increases? ", ""):gsub("^.*grants? ", ""):gsub("^your ", "")), n)
    end
    -- "+5 Agility", "1 additional armor": the known stat name the words start with.
    local function lead(rest, n)
        rest = rest:gsub("^%s+", "")
        if rest:sub(1, 9) == "all stats" then return put("all stats", n) end
        for word in pairs(WORDS) do
            if rest:sub(1, #word) == word then return put(word, n) end
        end
    end
    for n, rest in t:gmatch("%+(%d+) ([%a ]+)") do lead(rest, n) end
    for n, rest in t:gmatch("(%d+) additional ([%a ]+)") do lead(rest, n) end
    return out
end

-- Short text for stats: "+5 Agility, +3 Stamina".
function Enchants:Summary(stats)
    local parts = {}
    for k, v in pairs(stats) do parts[#parts + 1] = string.format("+%d %s", v, QM.Stats.Label(k)) end
    table.sort(parts)
    return table.concat(parts, ", ")
end

local function locale(name)
    local L = _G.AtlasLoot and _G.AtlasLoot.IngameLocales
    return L and rawget(L, name) or name
end

-- ---------------------------------------------------------------------------
-- The enchants, from the game's spell names
-- ---------------------------------------------------------------------------

local function spellName(id)
    local ok, name = pcall(C_Spell.GetSpellName, id)
    return ok and name or nil
end

-- "Enchant Gloves" for each kind, in the client's language.
local function prefixes()
    local out = {}
    for kind, id in pairs(REFERENCE) do
        local name = spellName(id)
        local p = name and name:match("^(.-) %- ")
        if p then out[kind] = p .. " - " end
    end
    return out
end

-- Read the spell names in the background: { [slotID] = { spellID, ... } }.
function Enchants:Scan()
    if self.scanning or self.scanned or not (C_Spell and C_Spell.GetSpellName) then return end
    local pre = prefixes()
    if not next(pre) then return end
    self.scanning = true
    local found, seen, id = {}, {}, 0
    local function step()
        local stop = math.min(id + SCAN_STEP, self.MAX_SPELL)
        while id < stop do
            id = id + 1
            local name = spellName(id)
            if name and not seen[name] and not name:find("DND", 1, true) then
                for slotID, kinds in pairs(self.SLOTS) do
                    for _, kind in ipairs(kinds) do
                        local p = pre[kind]
                        if p and name:sub(1, #p) == p then
                            seen[name] = true
                            self.kind[id] = kind
                            found[slotID] = found[slotID] or {}
                            table.insert(found[slotID], id)
                        end
                    end
                end
            end
        end
        if id < self.MAX_SPELL then return C_Timer.After(0.05, step) end
        self.found, self.scanning, self.scanned, self.byslot = found, false, true, nil
        QM:Fire("STATS_CHANGED")
    end
    step()
end

-- ---------------------------------------------------------------------------
-- AtlasLoot's list, when it's installed (optional)
-- ---------------------------------------------------------------------------

local function fromAtlasLoot(byslot)
    local atlas = _G.AtlasLoot
    local store = atlas and atlas.ItemDB and atlas.ItemDB.Storage
    if type(store) ~= "table" then return end
    for _, module in pairs(store) do
        local content = type(module) == "table" and module.Enchanting
        if type(content) == "table" and type(content.items) == "table" then
            for _, group in ipairs(content.items) do
                local name = type(group) == "table" and type(group.name) == "string" and group.name or ""
                for slotID, cats in pairs(Enchants.SLOTS) do
                    for _, cat in ipairs(cats) do
                        local prefix = locale(cat)
                        if name == prefix or name:sub(1, #prefix + 3) == prefix .. " - " then
                            for diff, list in pairs(group) do
                                if type(diff) == "number" and type(list) == "table" then
                                    for _, e in ipairs(list) do
                                        if type(e) == "table" and type(e[2]) == "number" then
                                            Enchants.kind[e[2]] = Enchants.kind[e[2]] or cat
                                            byslot[slotID] = byslot[slotID] or {}
                                            table.insert(byslot[slotID], e[2])
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

-- { [slotID] = { spellID, ... } }: the game's enchants, plus AtlasLoot's
-- when it's installed; each once, sorted by name.
function Enchants:Table()
    if self.byslot then return self.byslot end
    local byslot = {}
    for slotID, list in pairs(self.found or {}) do
        byslot[slotID] = {}
        for _, id in ipairs(list) do table.insert(byslot[slotID], id) end
    end
    fromAtlasLoot(byslot)
    for slotID, list in pairs(byslot) do
        local seen, out = {}, {}
        for _, id in ipairs(list) do
            local name = spellName(id) or tostring(id)
            if not seen[name] then
                seen[name] = true
                out[#out + 1] = id
            end
        end
        table.sort(out, function(a, b) return (spellName(a) or "") < (spellName(b) or "") end)
        byslot[slotID] = out
    end
    self.byslot = byslot
    return byslot
end

function Enchants:For(slotID) return self:Table()[slotID] or {} end

-- Which kinds of enchant the item in a slot can take, as the game's
-- enchanting rules go: "Enchant Weapon" on any melee weapon, "Enchant 2H
-- Weapon" only on two-handed ones, "Enchant Shield" only on shields;
-- held-in-off-hand items take none. The item: the planned one, else the
-- equipped one. Nil: no item there, so any kind of the slot.
local FITS = {
    INVTYPE_2HWEAPON = { Weapon = true, ["2H Weapon"] = true },
    INVTYPE_SHIELD = { Shield = true },
    INVTYPE_WEAPON = { Weapon = true }, INVTYPE_WEAPONMAINHAND = { Weapon = true },
    INVTYPE_WEAPONOFFHAND = { Weapon = true },
}
local NOTHING = {}

local function equipLocOf(itemID)
    if not itemID then return nil end
    local _, _, _, equipLoc = C_Item.GetItemInfoInstant(itemID)
    return equipLoc
end

-- The item the plan has in a slot: the planned one, else the equipped one.
function Enchants:ItemIn(key, slotID)
    local itemID = QM.Wishlist:Get(key, slotID)[1]
    if itemID then return itemID end
    local c = QM.db.chars[key]
    return c and c.equipped and c.equipped[slotID]
end

-- The kind of an enchant: from its name, refined by its description
-- ("Permanently enchant a two-handed melee weapon ..."), both the game's.
function Enchants:KindOf(spellID)
    local kind = self.kind[spellID]
    local ok, text = pcall(C_Spell.GetSpellDescription, spellID)
    text = ok and type(text) == "string" and text:lower() or ""
    if text:find("two%-handed") or text:find("two handed") then return "2H Weapon" end
    if kind == nil and text:find("shield") then return "Shield" end
    return kind
end

function Enchants:Fits(key, slotID)
    if slotID ~= 16 and slotID ~= 17 then return nil end
    -- A two-hander planned in the main hand: nothing in the off hand.
    if slotID == 17 and equipLocOf(QM.Wishlist:Get(key, 16)[1]) == "INVTYPE_2HWEAPON" then return NOTHING end
    local itemID = self:ItemIn(key, slotID)
    if not itemID then return nil end
    return FITS[equipLocOf(itemID)] or NOTHING
end

-- ---------------------------------------------------------------------------
-- The game's own check: C_TradeSkillUI.IsEnchantTargetValid(recipe, item).
-- It needs a recipe the character knows and an item it owns, and it's read
-- while the professions window is open (when the game has the recipes).
-- Verdicts are saved per character: { ["spellID:itemID"] = true / false }.
-- ---------------------------------------------------------------------------

-- The GUID of a copy of an item the player has: equipped or in the bags.
local function ownedGUID(itemID)
    if not (ItemLocation and C_Item.GetItemGUID) then return nil end
    for slot = 1, 19 do
        if GetInventoryItemID("player", slot) == itemID then
            local ok, guid = pcall(C_Item.GetItemGUID, ItemLocation:CreateFromEquipmentSlot(slot))
            if ok and guid then return guid end
        end
    end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for i = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            if C_Container.GetContainerItemID(bag, i) == itemID then
                local ok, guid = pcall(C_Item.GetItemGUID, ItemLocation:CreateFromBagAndSlot(bag, i))
                if ok and guid then return guid end
            end
        end
    end
end

local function knows(spellID)
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        local ok, known = pcall(C_SpellBook.IsSpellKnown, spellID)
        if ok and known then return true end
    end
    local ok, info = pcall(C_TradeSkillUI.GetRecipeInfo, spellID)
    return ok and type(info) == "table" and info.learned or false
end

-- Ask the game about every known enchant for the items this character's
-- plan has in the enchantable slots.
function Enchants:AskGame()
    if not (C_TradeSkillUI and C_TradeSkillUI.IsEnchantTargetValid) then return 0 end
    local c = QM.db.chars[QM.me]
    if not c then return 0 end
    c.enchantFits = c.enchantFits or {}
    local n = 0
    for slotID in pairs(self.SLOTS) do
        local itemID = self:ItemIn(QM.me, slotID)
        local guid = itemID and ownedGUID(itemID)
        if guid then
            for _, spellID in ipairs(self:For(slotID)) do
                if knows(spellID) then
                    local ok, valid = pcall(C_TradeSkillUI.IsEnchantTargetValid, spellID, guid)
                    if ok and type(valid) == "boolean" then
                        c.enchantFits[spellID .. ":" .. itemID] = valid
                        n = n + 1
                    end
                end
            end
        end
    end
    if n > 0 then QM:Fire("STATS_CHANGED") end
    return n
end

-- The game's saved verdict for an enchant on the item in a slot, or nil.
function Enchants:GameSays(key, slotID, spellID)
    local itemID = self:ItemIn(key, slotID)
    local c = QM.db.chars[key]
    local fits = itemID and c and c.enchantFits
    if fits == nil then return nil end
    return fits[spellID .. ":" .. itemID]
end

-- Can this enchant go on the item the plan has in the slot? The game's own
-- verdict when there is one, otherwise the rule from the enchant's kind.
-- False and the reason when it can't. Keep current / No enchant always can.
function Enchants:Valid(key, slotID, spellID)
    if spellID == nil or spellID == NONE then return true end
    local game = self:GameSays(key, slotID, spellID)
    if game == true then return true end
    if game == false then return false, "the game doesn't allow it on this item" end
    local fits = self:Fits(key, slotID)
    if not fits then return true end
    local kind = self:KindOf(spellID)
    if kind == nil or fits[kind] then return true end
    if fits == NOTHING then
        if slotID == 17 and equipLocOf(QM.Wishlist:Get(key, 16)[1]) == "INVTYPE_2HWEAPON" then
            return false, "the plan has a two-handed weapon"
        end
        return false, "this item can't be enchanted"
    end
    if kind == "2H Weapon" then return false, "needs a two-handed weapon" end
    if kind == "Shield" then return false, "needs a shield" end
    return false, "needs a weapon"
end

-- The enchants for the item in a slot.
function Enchants:ForSlot(key, slotID)
    local out = {}
    for _, id in ipairs(self:For(slotID)) do
        if self:Valid(key, slotID, id) then out[#out + 1] = id end
    end
    return out
end

function Enchants:Name(spellID)
    if spellID == NONE then return "No enchant" end
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
    return name or ("Enchant " .. spellID)
end

function Enchants:Icon(spellID)
    return C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(spellID) or 136244
end

-- What an enchant gives, from its description (loaded on demand).
function Enchants:Stats(spellID)
    if not spellID or spellID == NONE then return {} end
    self.cache = self.cache or {}
    if self.cache[spellID] then return self.cache[spellID] end
    local text = C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(spellID)
    if not text or text == "" then
        -- Ask the game once; SPELL_DATA_LOAD_RESULT redraws when it's there.
        self.requested = self.requested or {}
        if not self.requested[spellID] and C_Spell and C_Spell.RequestLoadSpellData then
            self.requested[spellID] = true
            C_Spell.RequestLoadSpellData(spellID)
        end
        return {}
    end
    self.cache[spellID] = self:Parse(text)
    return self.cache[spellID]
end

-- ---------------------------------------------------------------------------
-- Planned and current
-- ---------------------------------------------------------------------------

function Enchants:Planned(key, slotID)
    local plan = QM.Plans:Active(key)
    return plan.enchants and plan.enchants[slotID]
end

-- spellID, NONE (0) or nil (keep current).
function Enchants:Set(key, slotID, spellID)
    if not self:Valid(key, slotID, spellID) then return false end
    local plan = QM.Plans:Active(key)
    plan.enchants = plan.enchants or {}
    plan.enchants[slotID] = spellID
    QM:Fire("WISHLIST_CHANGED", key)
    QM:Fire("STATS_CHANGED")
    return true
end

-- The enchant on worn gear: its text, as the item's tooltip shows it.
function Enchants:ScanWorn()
    local c = QM:Char()
    c.enchantText = {}
    if not (C_TooltipInfo and C_TooltipInfo.GetInventoryItem) then return end
    for slotID in pairs(self.SLOTS) do
        local ok, data = pcall(C_TooltipInfo.GetInventoryItem, "player", slotID)
        for _, line in ipairs(ok and data and data.lines or {}) do
            if line.type == LINE_ENCHANT and line.leftText then
                c.enchantText[slotID] = line.leftText:gsub("^[^:]*:%s*", "")
            end
        end
    end
end

function Enchants:CurrentText(key, slotID)
    local c = QM.db.chars[key]
    return c and c.enchantText and c.enchantText[slotID]
end

function Enchants:Current(key, slotID) return self:Parse(self:CurrentText(key, slotID)) end

-- Does the plan keep the worn item in this slot? An enchant stays on its
-- item: a different planned item comes without the worn one's enchant.
function Enchants:KeepsItem(key, slotID)
    local planned = QM.Wishlist:Get(key, slotID)[1]
    local c = QM.db.chars[key]
    local worn = c and c.equipped and c.equipped[slotID]
    return planned == nil or planned == worn
end

-- Stats of the enchants worn now, and with the plan: { key = value } each.
-- In the plan: the planned enchant; with none planned, the worn enchant if
-- the plan keeps the worn item, otherwise nothing.
function Enchants:Totals(key)
    local now, plan = {}, {}
    local function add(t, stats) for k, v in pairs(stats) do t[k] = (t[k] or 0) + v end end
    for slotID in pairs(self.SLOTS) do
        local cur = self:Current(key, slotID)
        add(now, cur)
        local p = self:Planned(key, slotID)
        if p ~= nil then
            if self:Valid(key, slotID, p) then add(plan, self:Stats(p)) end
        elseif self:KeepsItem(key, slotID) then
            add(plan, cur)
        end
    end
    return now, plan
end

function Enchants:OnLogin()
    self:ScanWorn()
    C_Timer.After(8, function() self:Scan() end)       -- after the item names have a head start
    QM:On("PLAYER_EQUIPMENT_CHANGED", function() self:ScanWorn() end)
    -- Enchanting worn gear changes the item, not the equipment.
    QM:On("UNIT_INVENTORY_CHANGED", function(_, unit)
        if unit == "player" then
            self:ScanWorn()
            QM:Fire("STATS_CHANGED")
        end
    end)
    -- Spell texts arriving: redraw once, not once per enchant.
    QM:On("SPELL_DATA_LOAD_RESULT", function(_, spellID, ok)
        if not (ok and self.requested and self.requested[spellID]) or self.redrawQueued then return end
        self.redrawQueued = true
        C_Timer.After(0.5, function()
            self.redrawQueued = false
            QM:Fire("STATS_CHANGED")
        end)
    end)
    QM:Listen("SOURCES_CHANGED", function() self.byslot = nil end)    -- AtlasLoot loaded more
    -- The professions window: the game can check enchants against items.
    local function ask()
        if self.askQueued then return end
        self.askQueued = true
        C_Timer.After(1, function()
            self.askQueued = false
            self:AskGame()
        end)
    end
    QM:On("TRADE_SKILL_SHOW", ask)
    QM:On("TRADE_SKILL_LIST_UPDATE", ask)
end
