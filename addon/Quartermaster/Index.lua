-- Quartermaster: an item index learned from the game itself.
--
-- The bundled index (Data/Items.lua) needs an export of the game's item
-- table, which isn't available for WoW Forever yet. So the add-on learns
-- the names in the background instead: GetItemInfoInstant tells which
-- item IDs are gear (from the client's own data, no server trip), and
-- each gear item's name, quality and levels are loaded from the server a
-- few dozen at a time. What's learned is kept for the account, so this
-- runs once (and again, only for the rest, after a game update).
--
-- Items above the level cap are left out (the client also knows modern
-- gear), so search shows what a Forever character can wear.
--
-- Entries use the bundled format: { name, equipLoc, quality, itemLevel,
-- requiredLevel } (equipLoc as a string here, a number in Data/Items.lua).

local _, QM = ...
local Index = QM:RegisterModule("Index", {})

Index.MAX_ID = 300000        -- past the highest item ID in the client
Index.MAX_LEVEL = 60         -- WoW Forever's level cap
local IN_FLIGHT = 40         -- server requests at a time
local CHECKS = 1000          -- IDs looked at per step (local, cheap)
local STEP = 0.1             -- seconds between steps
local GIVE_UP = 10           -- seconds to wait for one item
local VERSION = 1

local pending, inFlight = {}, 0
Index.lowered = {}           -- itemID -> lower-case name, for search

local function store() return QM.db.index end

function Index:Items() return store() and store().items or {} end

-- Fraction of the IDs looked at, 0-1, and items known.
function Index:Progress()
    local s = store()
    if not s then return 0, 0 end
    return math.min(1, s.cursor / self.MAX_ID), s.count
end

function Index:Done()
    local s = store()
    return s ~= nil and s.cursor >= self.MAX_ID and inFlight == 0
end

local function gear(itemID)
    local _, _, _, equipLoc = C_Item.GetItemInfoInstant(itemID)
    return equipLoc and QM.Slots:ForEquipLoc(equipLoc) ~= nil
end

function Index:Record(itemID)
    local name, _, quality, itemLevel, reqLevel, _, _, _, equipLoc = C_Item.GetItemInfo(itemID)
    if not name or not QM.Slots:ForEquipLoc(equipLoc) then return false end
    if (reqLevel or 0) > self.MAX_LEVEL then return false end
    local s = store()
    if not s.items[itemID] then s.count = s.count + 1 end
    s.items[itemID] = { name, equipLoc, quality, itemLevel, reqLevel }
    self.lowered[itemID] = name:lower()
    self.dirty = true
    return true
end

local function settle(itemID)
    if pending[itemID] then
        pending[itemID] = nil
        inFlight = inFlight - 1
    end
end

function Index:Step()
    local s = store()
    if not s then return end
    -- Requests the server never answered.
    local now = GetTime()
    for id, t in pairs(pending) do
        if now - t > GIVE_UP then settle(id) end
    end
    if InCombatLockdown() then return end
    local checked = 0
    while s.cursor < self.MAX_ID and inFlight < IN_FLIGHT and checked < CHECKS do
        s.cursor = s.cursor + 1
        checked = checked + 1
        local id = s.cursor
        if gear(id) then
            if C_Item.IsItemDataCachedByID(id) then
                self:Record(id)
            else
                pending[id] = now
                inFlight = inFlight + 1
                C_Item.RequestLoadItemDataByID(id)
            end
        end
    end
    if self.dirty then
        self.dirty = false
        QM:Fire("INDEX_CHANGED")
    end
end

function Index:Run()
    if self.running then return end
    self.running = true
    local function tick()
        self:Step()
        if self:Done() then
            self.running = false
            QM:Fire("INDEX_CHANGED")
            return
        end
        C_Timer.After(STEP, tick)
    end
    C_Timer.After(STEP, tick)
end

function Index:OnLoad()
    local build = select(2, GetBuildInfo())
    local s = QM.db.index
    if type(s) ~= "table" or s.version ~= VERSION then
        s = { version = VERSION, items = {}, count = 0, cursor = 0 }
        QM.db.index = s
    end
    -- A game update can add items: look again, keeping what's known.
    if s.build ~= build then s.build, s.cursor = build, 0 end
    for id, e in pairs(s.items) do self.lowered[id] = e[1]:lower() end

    QM:On("ITEM_DATA_LOAD_RESULT", function(_, itemID, ok)
        if not pending[itemID] then return end
        settle(itemID)
        if ok then self:Record(itemID) end
    end)
end

function Index:OnLogin()
    self:Run()
end
