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
    M.printed = {}
    M.player = { name = "Huntress", realm = "Stormwind", class = "HUNTER", level = 60, faction = "Alliance" }
    M.items = {}
    M.bags = {}
    M.equipped = {}
    M.journal = {}
    M.journalNames = { instances = {}, encounters = {} }
    M.searchPolls = 2       -- EJ_IsSearchFinished is true after this many polls
    M.search = nil
    M.guideOpen = false
    M.tooltipHooks = {}
end

function M.link(id)
    local it = M.items[id]
    if not it then return nil end
    return string.format("|cff0070dd|Hitem:%d::::::::60:::::|h[%s]|h|r", id, it.name)
end

local function newFrame()
    local f = { scripts = {}, shown = true }
    function f:RegisterEvent(e)
        M.events[e] = M.events[e] or {}
        table.insert(M.events[e], self)
    end
    function f:UnregisterEvent() end
    function f:SetScript(n, fn) self.scripts[n] = fn end
    function f:IsShown() return self.shown end
    return f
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
    G.CreateFrame = function() return newFrame() end
    G.InCombatLockdown = function() return false end
    G.SlashCmdList = {}
    G.C_AddOns = { GetAddOnMetadata = function() return "test" end }
    G.UnitName = function() return M.player.name end
    G.GetNormalizedRealmName = function() return M.player.realm end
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
    G.GetInventoryItemLink = function(_, slot) return M.equipped[slot] and M.link(M.equipped[slot]) end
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
            return id, "Armor", "Misc", it.equipLoc, 0, 4, 0
        end,
        GetItemInfo = function(id)
            local it = M.items[id]
            if not it then return nil end
            return it.name, M.link(id), it.quality or 3, 60, 55, "Armor", "Misc", 1, it.equipLoc
        end,
        IsEquippableItem = function(id)
            local it = M.items[id]
            return it ~= nil and it.equipLoc ~= nil and it.equipLoc ~= ""
        end,
        GetItemStats = function(link)
            local id = tonumber(link:match("item:(%d+)"))
            local it = id and M.items[id]
            local copy = {}
            for k, v in pairs(it and it.stats or {}) do copy[k] = v end
            return copy
        end,
    }
    G.ITEM_MOD_AGILITY_SHORT = "Agility"
    G.ITEM_MOD_STAMINA_SHORT = "Stamina"
    G.C_Timer = { After = function(_, fn) table.insert(M.timers, fn) end }

    G.EncounterJournal = { IsShown = function() return M.guideOpen end }
    G.EJ_SetSearch = function(text) M.search = { text = text:lower(), polls = 0 } end
    G.EJ_ClearSearch = function() M.search = nil end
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

    G.GameTooltip = { SetOwner = noop, SetText = noop, AddLine = noop, Show = noop, Hide = noop }
    G.TooltipDataProcessor = {
        AddTooltipPostCall = function(kind, fn) table.insert(M.tooltipHooks, { kind = kind, fn = fn }) end,
    }
end

-- Show an item tooltip; returns the lines hooks added.
function M.tooltip(G, itemID)
    local lines = {}
    local tip = { AddLine = function(_, text) lines[#lines + 1] = text end }
    G.GameTooltip.AddLine = tip.AddLine
    for _, h in ipairs(M.tooltipHooks) do h.fn(G.GameTooltip, { id = itemID }) end
    G.GameTooltip.AddLine = noop
    return lines
end

M.reset()
return M
