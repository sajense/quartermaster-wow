-- Quartermaster: what each character has on, in bags and in the bank.
--
-- Saved account-wide so alts can be compared. Only gear is kept, to keep
-- the saved file small. The bank can only be read while it is open, so the
-- bank record is whatever it held at the last visit.

local _, QM = ...
local Inventory = QM:RegisterModule("Inventory", {})

local BAGS = { 0, 1, 2, 3, 4 }   -- backpack and the four bag slots

local function bankBags(prefix)
    local list = {}
    if Enum and Enum.BagIndex then
        for i = 1, 20 do
            local v = Enum.BagIndex[prefix .. i]
            if v == nil then break end
            list[#list + 1] = v
        end
    end
    return list
end

local function isGear(itemID)
    local ok, yes = pcall(C_Item.IsEquippableItem, itemID)
    return ok and yes
end

-- { [itemID] = { n = count, free = unbound count } } for some bags.
local function scan(bags)
    local held = {}
    for _, bag in ipairs(bags) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID and isGear(info.itemID) then
                local h = held[info.itemID]
                -- The link keeps the item's random suffix ("of the Tiger": +Str, +Agi).
                if not h then h = { n = 0, free = 0, link = info.hyperlink } held[info.itemID] = h end
                local count = info.stackCount or 1
                h.n = h.n + count
                if not info.isBound then h.free = h.free + count end
            end
        end
    end
    return held
end

function Inventory:ScanEquipped()
    local c = QM:Char()
    c.equipped, c.links = {}, {}
    for _, s in ipairs(QM.Slots.list) do
        c.equipped[s.id] = GetInventoryItemID("player", s.id)
        c.links[s.id] = GetInventoryItemLink("player", s.id)
    end
    c.scanned = GetServerTime()
    QM:Fire("INVENTORY_CHANGED")
end

-- Bags rescanned: anything the character now owns more of than at the
-- last bag scan (looted, bought, from the mail) is announced as
-- ITEM_GAINED, itemID. Totals count worn, bags and bank, so equipping or
-- taking off gear isn't gaining it. Not on the first scan of a session,
-- and not while the bank is open (moving gear out of the bank isn't
-- gaining it either).
function Inventory:ScanBags()
    QM:Char().bags = scan(BAGS)
    QM:Fire("INVENTORY_CHANGED")
    self:QueueGainCheck()
end

-- A moment after the bags change (so worn gear is rescanned too).
function Inventory:QueueGainCheck()
    if self.gainQueued then return end
    self.gainQueued = true
    C_Timer.After(0.5, function()
        self.gainQueued = false
        self:CheckGains()
    end)
end

function Inventory:CheckGains(silent)
    local c = QM:Char()
    local totals = {}
    for id in pairs(c.bags or {}) do totals[id] = self:Count(QM.me, id) end
    for _, id in pairs(c.equipped or {}) do totals[id] = self:Count(QM.me, id) end
    for id in pairs(c.bank or {}) do totals[id] = self:Count(QM.me, id) end
    local before = self.totals
    self.totals = totals
    if silent or not before or self.bankOpen then return end
    for id, n in pairs(totals) do
        if n > (before[id] or 0) then QM:Fire("ITEM_GAINED", id) end
    end
end

function Inventory:ScanBank()
    QM:Char().bank = scan(bankBags("CharacterBankTab_"))
    local account = {}
    for id, h in pairs(scan(bankBags("AccountBankTab_"))) do account[id] = h.n end
    QM.db.accountBank = account
    QM:Fire("INVENTORY_CHANGED")
end

function Inventory:ScanAll()
    self:ScanEquipped()
    self:ScanBags()
    if self.bankOpen then self:ScanBank() end
end

-- Where a character has an item: "equipped", "bags", "bank" or nil.
function Inventory:Where(key, itemID)
    local c = QM.db.chars[key]
    if not c then return nil end
    for _, id in pairs(c.equipped or {}) do
        if id == itemID then return "equipped" end
    end
    if c.bags and c.bags[itemID] then return "bags" end
    if c.bank and c.bank[itemID] then return "bank" end
    return nil
end

-- How many copies a character owns: worn + bags + bank.
function Inventory:Count(key, itemID)
    local c = QM.db.chars[key]
    if not c then return 0 end
    local n = 0
    for _, id in pairs(c.equipped or {}) do
        if id == itemID then n = n + 1 end
    end
    for _, where in ipairs({ c.bags, c.bank }) do
        local h = where and where[itemID]
        if h then n = n + (h.n or 0) end
    end
    return n
end

-- Unbound copies a character holds (bags + bank), for passing to alts.
function Inventory:Free(key, itemID)
    local c = QM.db.chars[key]
    if not c then return 0 end
    local n = 0
    for _, where in ipairs({ c.bags, c.bank }) do
        local h = where and where[itemID]
        if h then n = n + (h.free or 0) end
    end
    return n
end

function Inventory:OnLogin()
    self:ScanAll()
    QM:On("PLAYER_EQUIPMENT_CHANGED", function() self:ScanEquipped() end)
    QM:On("BAG_UPDATE_DELAYED", function()
        self:ScanBags()
        if self.bankOpen then self:ScanBank() end
    end)
    QM:On("BANKFRAME_OPENED", function()
        self.bankOpen = true
        self:ScanBank()
    end)
    -- Leaving the bank: take stock without announcing (moves aren't gains).
    QM:On("BANKFRAME_CLOSED", function()
        self.bankOpen = false
        self:CheckGains(true)
    end)
end
