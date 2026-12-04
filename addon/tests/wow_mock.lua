-- Minimal stand-in for the WoW client API, enough to load Quartermaster
-- outside the game and drive it with events. Not an emulator: it covers
-- what Quartermaster calls.

local M = {}

local function noop() end

-- Test fixtures, reset by M.reset().
-- M.items[id] = { name, equipLoc, quality, stats = { ITEM_MOD_X_SHORT = n } }
-- M.bags[bag][slot] = { itemID, isBound, stackCount }
-- M.equipped[slotID] = itemID
-- M.journal = { { id, stype, instanceID, encounterID, difficultyID } } (search results)
function M.reset()
    M.events = {}           -- frames listening, by event
    M.timers = {}
    M.uncached, M.loadRequests = {}, {}
    M.printed = {}
    -- Forever: first name + surname (UnitFullName's second value), no realms.
    M.player = { name = "Huntress", surname = "Stormwind", realm = "Normal", class = "HUNTER", level = 60,
        faction = "Alliance" }
    M.items = {}
    M.bags = {}
    M.equipped = {}
    M.journal = {}
    M.journalNames = { instances = {}, encounters = {} }
    M.searchPolls = 2       -- EJ_IsSearchFinished is true after this many polls
    M.search = nil
    M.guideOpen = false
    M.tooltipHooks = {}
    M.named = {}
    M.cursor = nil
    M.focus = nil
    M.tip = { lines = {} }
    M.sets = {}
    -- Character sheet numbers: Hit Rating per CR index, % per point of
    -- rating, hit from everything else, and whether stats are secret now.
    M.combat = { rating = { [6] = 0, [7] = 0, [8] = 0, [9] = 0, [10] = 0, [11] = 0, [24] = 0 }, ratio = 0.1,
        other = { melee = 0, ranged = 0, spell = 0 }, expertise = nil, secret = false }
    -- What one point of each primary stat (1-5) converts to, like the game's
    -- converters: 1 AP per Str/Agi, 2 ranged AP per Agi, 1% crit per 20 Agi
    -- (as a fraction), 1% spell crit per 60 Int.
    M.convert = { ap = { [1] = 1, [2] = 1 }, rap = { [2] = 2 }, crit = { [2] = 1 / 2000 },
        spellCrit = { [4] = 1 / 6000 } }
    M.inCombat = false
    -- The character sheet (talents included); nil = the game gives nothing.
    M.sheet = nil
    M.settings = {}
    M.openedSettings = nil
end

function M.link(id)
    local it = M.items[id]
    if not it then return nil end
    return string.format("|cff0070dd|Hitem:%d::::::::60:::::|h[%s]|h|r", id, it.name)
end

-- Widgets: a frame, button, edit box, font string or texture. Methods the
-- tests care about keep state; any other method (capitalised name, like
-- the game's) is a no-op. Lower-case keys are plain fields, nil when unset.
local Methods = {}
M.Methods = Methods

local function runScript(w, name, ...)
    if w.scripts[name] then w.scripts[name](w, ...) end
    for _, h in ipairs(w.hooks[name] or {}) do h(w, ...) end
end
M.runScript = runScript

function Methods:SetScript(n, fn) self.scripts[n] = fn end
function Methods:GetScript(n) return self.scripts[n] end
function Methods:HookScript(n, fn)
    self.hooks[n] = self.hooks[n] or {}
    table.insert(self.hooks[n], fn)
end
function Methods:RegisterEvent(e)
    M.events[e] = M.events[e] or {}
    table.insert(M.events[e], self)
end
function Methods:Show()
    if self.shown then return end
    self.shown = true
    runScript(self, "OnShow")
end
function Methods:Hide()
    if not self.shown then return end
    self.shown = false
    runScript(self, "OnHide")
end
function Methods:SetShown(v) if v then self:Show() else self:Hide() end end
function Methods:IsShown() return self.shown end
function Methods:IsVisible()
    local w = self
    while w do
        if not w.shown then return false end
        w = w.parent
    end
    return true
end
function Methods:SetText(t)
    assert(t == nil or type(t) == "string" or type(t) == "number", "SetText needs a string, got " .. type(t))
    local old = self.text
    self.text = t and tostring(t) or nil
    if self.kind == "EditBox" and old ~= self.text then runScript(self, "OnTextChanged", true) end
end
function Methods:GetText() return self.text or (self.kind == "EditBox" and "" or nil) end
function Methods:SetTexture(t) self.texture = t end
function Methods:GetTexture() return self.texture end
function Methods:SetAtlas(a) self.atlas = a end
function Methods:SetDesaturated(v) self.desaturated = v end
function Methods:SetSize(w, h) self.width, self.height = w, h end
function Methods:SetScale(s) self.scale = s end
function Methods:GetScale() return self.scale or 1 end
function Methods:SetWidth(w) self.width = w end
function Methods:SetHeight(h) self.height = h end
function Methods:GetWidth() return self.width or 0 end
function Methods:GetHeight() return self.height or 0 end
function Methods:SetEnabled(v) self.disabled = not v end
function Methods:Enable() self.disabled = false end
function Methods:Disable() self.disabled = true end
function Methods:IsEnabled() return not self.disabled end
function Methods:SetChecked(v) self.checked = v and true or false end
function Methods:GetChecked() return self.checked or false end
function Methods:SetValue(v) self.value = v end
function Methods:GetValue() return self.value end
-- Focus moves like the game's: the old box loses it, the new one gains it.
function Methods:SetFocus()
    if M.focus == self then return end
    local old = M.focus
    M.focus = self
    if old then runScript(old, "OnEditFocusLost") end
    runScript(self, "OnEditFocusGained")
end
function Methods:ClearFocus()
    if M.focus ~= self then return end
    M.focus = nil
    runScript(self, "OnEditFocusLost")
end
function Methods:HasFocus() return M.focus == self end
function Methods:SetTextColor(r, g, b) self.color = { r, g, b } end
function Methods:SetPoint(...) self.points = self.points or {} table.insert(self.points, { ... }) end
function Methods:ClearAllPoints() self.points = {} end
function Methods:GetPoint()
    local p = (self.points or {})[1]
    if p then return p[1], p[2], p[3], p[4], p[5] end
end
function Methods:CreateTexture() return M.widget("Texture", nil, self) end
function Methods:CreateFontString() return M.widget("FontString", nil, self) end
function Methods:CreateMaskTexture() return M.widget("MaskTexture", nil, self) end
function Methods:SetID(id) self.id = id end
function Methods:GetID() return self.id end
function Methods:SetAlpha(a) self.alpha = a end
function Methods:GetFrameLevel() return self.level or 1 end
function Methods:SetFrameLevel(l) self.level = l end
function Methods:IsMouseOver() return false end

local meta = {
    __index = function(_, k)
        if Methods[k] then return Methods[k] end
        if type(k) == "string" and k:match("^%u") then return noop end
        return nil
    end,
}

function M.widget(kind, name, parent)
    local w = setmetatable({ kind = kind, name = name, parent = parent, scripts = {}, hooks = {},
        shown = true }, meta)
    if name then M.named[name] = w end
    return w
end

-- Click a button like the player would.
function M.click(w, mouse)
    assert(w.shown, "clicking a hidden " .. tostring(w.name or w.kind))
    if w.kind == "CheckButton" then w.checked = not w.checked end   -- the game flips it first
    runScript(w, "OnClick", mouse or "LeftButton")
end

function M.fire(event, ...)
    for _, f in ipairs(M.events[event] or {}) do
        local fn = f.scripts.OnEvent
        if fn then fn(f, event, ...) end
    end
end

-- Run queued C_Timer callbacks until none are left (or a safety limit).
function M.runTimers()
    for _ = 1, 1000 do
        local t = table.remove(M.timers, 1)
        if not t then return end
        M.now = (M.now or 0) + 0.1           -- each timer is about a step later
        t()
    end
    error("timers never settled")
end

function M.install(G)
    G.print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring(select(i, ...)) end
        table.insert(M.printed, table.concat(parts, " "))
    end
    G.GetServerTime = os.time
    G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    G.CreateFrame = function(kind, name, parent) return M.widget(kind, name, parent) end
    G.UIParent = M.widget("Frame", "UIParent")
    G.UISpecialFrames = {}
    G.PanelTemplates_SetNumTabs = function(f, n) f.numTabs = n end
    G.PanelTemplates_SetTab = function(f, id) f.selectedTab = id end
    G.hooksecurefunc = function(t, name, fn)
        local orig = t[name]
        t[name] = function(...)
            local r = orig(...)
            fn(...)
            return r
        end
    end
    G.ChatFrameUtil = { InsertLink = function() return false end }
    G.GetCursorInfo = function()
        if M.cursor then return "item", M.cursor end
        return nil
    end
    G.ClearCursor = function() M.cursor = nil end
    G.GetInventorySlotInfo = function(name) return 0, "Interface\\PaperDoll\\" .. name end
    G.InCombatLockdown = function() return M.inCombat end
    G.CR_HIT_MELEE, G.CR_HIT_RANGED, G.CR_HIT_SPELL = 6, 7, 8
    G.CR_HUNTER_HIT_CAP_TOOLTIP = "Hunter hit cap note for level %d."
    G.GetCombatRating = function(cr) return M.combat.rating[cr] or 0 end
    G.GetCombatRatingBonus = function(cr) return (M.combat.rating[cr] or 0) * M.combat.ratio end
    G.GetCombatRatingBonusForCombatRatingValue = function(_, v) return v * M.combat.ratio end
    G.GetHitModifier = function() return M.combat.other.melee end
    G.GetRangedHitModifier = function() return M.combat.other.ranged end
    G.GetSpellHitModifier = function() return M.combat.other.spell end
    G.C_Secrets = { ShouldUnitStatsBeSecret = function() return M.combat.secret end }
    G.CR_CRIT_MELEE, G.CR_CRIT_RANGED, G.CR_CRIT_SPELL = 9, 10, 11
    local function sheet(f) return function(...) if M.sheet then return f(M.sheet, ...) end end end
    G.UnitStat = sheet(function(s, _, i) local v = s.primary[i] or 0 return v, v, 0, 0 end)
    G.UnitAttackPower = sheet(function(s) return s.ap, 0, 0 end)
    G.UnitRangedAttackPower = sheet(function(s) return s.rap, 0, 0 end)
    G.GetCritChance = sheet(function(s) return s.crit.melee end)
    G.GetRangedCritChance = sheet(function(s) return s.crit.ranged end)
    G.GetSpellCritChance = sheet(function(s) return s.crit.spell end)
    G.GetSpellBonusDamage = sheet(function(s) return s.spell end)
    G.GetSpellBonusHealing = sheet(function(s) return s.heal end)
    G.UnitArmor = sheet(function(s) return s.armor, s.armor, s.armor end)
    -- Converters: 1% crit per 20 Agility (as a fraction, like the game),
    -- 1 attack power per Agility, 2 ranged attack power per Agility.
    G.GetCritChanceFromStat = function(stat, v) return (M.convert.crit[stat] or 0) * v end
    G.GetSpellCritChanceFromStat = function(stat, v) return (M.convert.spellCrit[stat] or 0) * v end
    G.GetAttackPowerForStat = function(stat, v) return (M.convert.ap[stat] or 0) * v end
    G.GetRangedAttackPowerForStat = function(stat, v) return (M.convert.rap[stat] or 0) * v end
    G.CR_EXPERTISE = 24
    G.GetExpertise = function()
        local e = M.combat.expertise
        if e == nil then return nil end
        return e, e, 0
    end
    G.Settings = {
        VarType = { Boolean = "boolean" },
        RegisterVerticalLayoutCategory = function(name) return { name = name, GetID = function() return 7 end } end,
        RegisterProxySetting = function(_, var, _, label, default, get, set)
            local s = { var = var, label = label, default = default, get = get, set = set }
            M.settings[var] = s
            return s
        end,
        CreateCheckbox = function() end,
        RegisterAddOnCategory = function() end,
        NotifyUpdate = function() end,
        OpenToCategory = function(id) M.openedSettings = id end,
    }
    G.issecretvalue = function() return false end
    G.SlashCmdList = {}
    G.C_AddOns = { GetAddOnMetadata = function() return "test" end }
    G.UnitName = function() return M.player.name end
    G.GetNormalizedRealmName = function() return M.player.realm end
    G.UnitFullName = function() return M.player.name, M.player.surname end
    G.UnitClass = function() return M.player.class, M.player.class end
    G.UnitLevel = function() return M.player.level end
    G.UnitFactionGroup = function() return M.player.faction end
    G.Enum = {
        BagIndex = {
            Backpack = 0, CharacterBankTab_1 = 6, CharacterBankTab_2 = 7,
            AccountBankTab_1 = 15, AccountBankTab_2 = 16,
        },
        TooltipDataType = { Item = 0 },
    }
    G.GetInventoryItemID = function(_, slot) return M.equipped[slot] end
    -- M.suffix[itemID]: the worn copy has a random suffix (extra stats in its link).
    G.GetInventoryItemLink = function(_, slot)
        local id = M.equipped[slot]
        local link = id and M.link(id)
        if link and M.suffix and M.suffix[id] then link = link:gsub("item:(%d+):", "item:%1:sfx:") end
        return link
    end
    G.C_Container = {
        GetContainerNumSlots = function(bag) return M.bags[bag] and 16 or 0 end,
        GetContainerItemInfo = function(bag, slot)
            local b = M.bags[bag]
            local it = b and b[slot]
            if not it then return nil end
            return { itemID = it.itemID, isBound = it.isBound or false, stackCount = it.stackCount or 1,
                hyperlink = M.link(it.itemID) }
        end,
    }
    G.C_Item = {
        GetItemInfoInstant = function(id)
            local it = M.items[id]
            if not it then return nil end
            return id, "Armor", "Misc", it.equipLoc, 0, it.class or 4, it.subclass or 0
        end,
        GetItemInfo = function(id)
            if type(id) == "string" then id = tonumber(id:match("item:(%d+)")) end
            local it = id and M.items[id]
            if not it then return nil end
            return it.name, M.link(id), it.quality or 3, 60, it.reqLevel or 55, "Armor", "Misc", 1, it.equipLoc,
                0, 0, 4, 0, it.bind or 2, 0, it.setID, false
        end,
        GetItemSetInfo = function(setID) return M.sets[setID] end,
        -- M.uncached[id]: the server must send it first (RequestLoadItemDataByID).
        IsItemDataCachedByID = function(id) return not M.uncached[id] end,
        RequestLoadItemDataByID = function(id) M.loadRequests[#M.loadRequests + 1] = id end,
        IsEquippableItem = function(id)
            local it = M.items[id]
            return it ~= nil and it.equipLoc ~= nil and it.equipLoc ~= ""
        end,
        GetItemIconByID = function(id) return 1000 + id end,
        GetItemQualityColor = function() return 1, 1, 1, "ffffffff" end,
        GetItemStats = function(link)
            local id = tonumber(link:match("item:(%d+)"))
            local it = id and M.items[id]
            local copy = {}
            for k, v in pairs(it and it.stats or {}) do copy[k] = v end
            if link:find(":sfx:", 1, true) and M.suffix and M.suffix[id] then
                for k, v in pairs(M.suffix[id]) do copy[k] = (copy[k] or 0) + v end
            end
            return copy
        end,
    }
    G.ITEM_MOD_AGILITY_SHORT = "Agility"
    G.ITEM_MOD_STAMINA_SHORT = "Stamina"
    G.C_Timer = { After = function(_, fn) table.insert(M.timers, fn) end }
    G.GetBuildInfo = function() return "1.60.1", M.build or "71139", "Dec 1 2026", 16001 end
    G.GetTime = function() return M.now or 0 end

    G.EncounterJournal = { IsShown = function() return M.guideOpen end }
    G.EJ_SetSearch = function(text) M.search = { text = text:lower(), polls = 0 } end
    G.EJ_ClearSearch = function() M.search = nil end
    G.EJ_GetSearchSize = function() return M.searchSize or 500 end
    G.EJ_IsSearchFinished = function()
        M.search.polls = M.search.polls + 1
        return M.search.polls >= M.searchPolls
    end
    local function hits()
        local out = {}
        if not M.search then return out end
        for _, r in ipairs(M.journal) do
            local it = M.items[r.id]
            if it and it.name:lower():find(M.search.text, 1, true) then out[#out + 1] = r end
        end
        return out
    end
    G.EJ_GetNumSearchResults = function() return #hits() end
    G.EJ_GetSearchResult = function(i)
        local r = hits()[i]
        return r.id, r.stype or 0, r.difficultyID or 1, r.instanceID, r.encounterID, M.link(r.id)
    end
    G.EJ_GetInstanceInfo = function(id) return M.journalNames.instances[id] end
    G.EJ_GetEncounterInfo = function(id) return M.journalNames.encounters[id] end

    -- Tooltips (the game's and add-ons' own) all write to M.tip.
    local function newTip(name)
        local tip = M.widget("GameTooltip", name)
        function tip:SetOwner() M.tip = { lines = {}, owner = name } end
        function tip:SetText(t) M.tip.lines = { t } end
        function tip:AddLine(t) table.insert(M.tip.lines, t) end
        function tip:SetItemByID(id)
            M.tip.itemID = id
            for _, h in ipairs(M.tooltipHooks) do h.fn(tip, { id = id }) end
        end
        function tip:SetHyperlink(link)
            M.tip.link = link
            tip:SetItemByID(tonumber(link:match("item:(%d+)")))
        end
        return tip
    end
    G.CreateFrame = function(kind, name, parent)
        if kind == "GameTooltip" then
            local t = newTip(name)
            if name then G[name] = t end
            return t
        end
        return M.widget(kind, name, parent)
    end
    G.GameTooltip = newTip("GameTooltip")
    G.GetCursorPosition = function() return 0, 0 end
    G.UnitRace = function() return "Human", "Human" end
    -- The game's item button helpers.
    G.SetItemButtonTexture = function(b, t) b.iconTexture = t end
    G.SetItemButtonQuality = function(b, q) b.quality = q end
    G.SetItemButtonDesaturated = function(b, d) b.grey = d end
    G.SetItemButtonTextureVertexColor = function(b, r, g, bl) b.tint = { r, g, bl } end
    G.TooltipDataProcessor = {
        AddTooltipPostCall = function(kind, fn) table.insert(M.tooltipHooks, { kind = kind, fn = fn }) end,
    }
end

-- Show an item tooltip; returns the lines hooks added.
function M.tooltip(G, itemID)
    G.GameTooltip:SetOwner()
    G.GameTooltip:SetItemByID(itemID)
    return M.tip.lines
end

M.reset()
return M
