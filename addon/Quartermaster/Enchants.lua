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
    local plan = QM.Plans:Active(key)
    plan.enchants = plan.enchants or {}
    plan.enchants[slotID] = spellID
    QM:Fire("WISHLIST_CHANGED", key)
    QM:Fire("STATS_CHANGED")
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
            add(plan, self:Stats(p))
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
end
