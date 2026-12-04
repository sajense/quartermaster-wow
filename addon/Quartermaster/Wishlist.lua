-- Quartermaster: the items of a character's active plan (see Plans.lua).
--
-- One list per slot: the first item is the BiS (best in slot), the rest
-- are alternatives in order. A slot counts as done when you own the BiS:
-- worn, in your bags or in your bank.

local _, QM = ...
local Wishlist = QM:RegisterModule("Wishlist", {})

local function indexOf(list, v)
    for i, x in ipairs(list) do if x == v then return i end end
    return nil
end

-- Which slot an item goes in when none is given: for rings, trinkets and
-- one-handers, the first matching slot that has no BiS yet.
function Wishlist:DefaultSlot(key, itemID)
    local slots = QM.Slots:ForItem(itemID)
    if not slots then return nil end
    local wish = QM.Plans:Slots(key)
    for _, id in ipairs(slots) do
        if wish[id] and indexOf(wish[id], itemID) then return id end
    end
    for _, id in ipairs(slots) do
        if not wish[id] or #wish[id] == 0 then return id end
    end
    return slots[1]
end

-- Add an item. asBackup puts it after the BiS instead of making it the
-- BiS. Returns the slot and its position, or nil and a reason.
function Wishlist:Add(key, itemID, slotID, asBackup)
    if not itemID then return nil, "no item" end
    local fits = QM.Slots:ForItem(itemID)
    if not fits then return nil, "not gear" end
    local c = QM.db.chars[key]
    local ok, only = QM.Search:FactionCanUse(itemID, c and c.faction)
    if not ok then return nil, only .. " only" end
    slotID = slotID or self:DefaultSlot(key, itemID)
    if not indexOf(fits, slotID) then
        return nil, "doesn't go in " .. QM.Slots:Name(slotID)
    end
    local wish = QM.Plans:Slots(key)
    wish[slotID] = wish[slotID] or {}
    local list = wish[slotID]
    local at = indexOf(list, itemID)
    if at then
        if asBackup or at == 1 then return slotID, at end
        table.remove(list, at)
    end
    if asBackup then
        list[#list + 1] = itemID
    else
        table.insert(list, 1, itemID)
    end
    QM:Fire("WISHLIST_CHANGED", key)
    return slotID, indexOf(list, itemID)
end

-- Plan what the character has equipped in a slot again. The item planned
-- until now stays as the first alternative, so nothing is lost.
-- Returns the equipped itemID, or nil, why (e.g. nothing equipped there).
function Wishlist:UseEquipped(key, slotID)
    local c = QM.db.chars[key]
    local worn = c and c.equipped and c.equipped[slotID]
    if not worn then return nil, "nothing equipped in " .. QM.Slots:Name(slotID) end
    local ok, why = self:Add(key, worn, slotID)
    if not ok then return nil, why end
    return worn
end

-- Remove an item from one slot, or from every slot.
function Wishlist:Remove(key, itemID, slotID)
    local wish = QM.Plans:Slots(key)
    local removed = false
    for id, list in pairs(wish) do
        if not slotID or id == slotID then
            local at = indexOf(list, itemID)
            if at then table.remove(list, at) removed = true end
            if #list == 0 then wish[id] = nil end
        end
    end
    if removed then QM:Fire("WISHLIST_CHANGED", key) end
    return removed
end

function Wishlist:Clear(key, slotID)
    local wish = QM.Plans:Slots(key)
    if slotID then wish[slotID] = nil else wipe(wish) end
    QM:Fire("WISHLIST_CHANGED", key)
end

function Wishlist:Get(key, slotID)
    local plan = QM.Plans:Active(key, true)
    return plan and plan.slots[slotID] or {}
end

-- Status of one item for one character:
-- "equipped", "bags", "bank", "alt" (unbound on another character or in
-- the Warband bank) or "missing". Second value: where, for "alt".
function Wishlist:Status(key, itemID)
    local where = QM.Inventory:Where(key, itemID)
    if where then return where end
    if (QM.db.accountBank[itemID] or 0) > 0 then return "alt", "Warband bank" end
    for _, other in ipairs(QM:OtherChars(key)) do
        if QM.Inventory:Free(other, itemID) > 0 then return "alt", other end
    end
    return "missing"
end

local OWNED = { equipped = true, bags = true, bank = true }
function Wishlist:Owned(key, itemID)
    return OWNED[self:Status(key, itemID)] or false
end

local STATUS = {
    equipped = "|cff20ff20equipped|r", bags = "|cff20ff20in bags|r", bank = "|cff20ff20in bank|r",
    alt = "|cffffd100on %s|r", missing = "|cff999999needed|r",
}

-- "equipped", "in bags", "on Tank", ... coloured for display.
function Wishlist:StatusText(status, from)
    local s = STATUS[status] or ""
    if status == "alt" then
        s = s:format(from == "Warband bank" and "Warband bank" or QM:ColoredName(from or "?"))
    end
    return s
end

-- Slots in paper-doll order with the BiS and its status, for display.
-- When the same item is the BiS for two slots (two of one ring), each
-- slot needs its own copy: the second only counts as owned with two.
function Wishlist:Rows(key)
    local rows, claimed = {}, {}
    local c = QM.db.chars[key]
    for _, s in ipairs(QM.Slots.list) do
        local list = self:Get(key, s.id)
        local pick = list[1]
        local status, from
        if pick then
            status, from = self:Status(key, pick)
            if OWNED[status] then
                claimed[pick] = (claimed[pick] or 0) + 1
                if QM.Inventory:Count(key, pick) < claimed[pick] then
                    status, from = "missing", nil
                end
            end
        end
        rows[#rows + 1] = {
            slotID = s.id, slot = s.key, items = list, pick = pick,
            status = status, from = from,
            equipped = c and c.equipped and c.equipped[s.id],
        }
    end
    return rows
end

-- The sheet's header: slots with a BiS, how many are owned, percent.
function Wishlist:Progress(key)
    local total, done = 0, 0
    for _, row in ipairs(self:Rows(key)) do
        if row.pick then
            total = total + 1
            if OWNED[row.status] then done = done + 1 end
        end
    end
    local pct = total > 0 and math.floor(done * 100 / total + 0.5) or 0
    return total, done, pct
end

-- Who wants what, across every plan of every character, built once and
-- kept until a plan changes (WISHLIST_CHANGED) or a character logs in.
-- Tooltips ask on every hover and the BoE scan asks for every bag item,
-- so this is the hot path.
local wanted

function Wishlist:Invalidate()
    wanted = nil
end

local function buildWanted()
    local map, seen = {}, {}
    for key in pairs(QM.db.chars) do
        local activeIndex = QM.Plans:ActiveIndex(key)
        for i, plan in ipairs(QM.Plans:List(key)) do
            for slotID, list in pairs(plan.slots) do
                for at, itemID in ipairs(list) do
                    local id = key .. "#" .. slotID .. "#" .. itemID
                    local w = seen[id]
                    if not w then
                        w = { key = key, slotID = slotID, rank = at, plan = plan.name, active = i == activeIndex }
                        seen[id] = w
                        map[itemID] = map[itemID] or {}
                        table.insert(map[itemID], w)
                    elseif at < w.rank or (at == w.rank and i == activeIndex) then
                        w.rank, w.plan, w.active = at, plan.name, i == activeIndex
                    end
                end
            end
        end
    end
    for _, list in pairs(map) do
        table.sort(list, function(a, b)
            if a.key ~= b.key then return a.key < b.key end
            return a.slotID < b.slotID
        end)
    end
    return map
end

local NONE = {}

-- Every character that has an item in any of their plans:
-- { { key, slotID, rank, plan, active }, ... } with rank 1 = the BiS. One
-- entry per character and slot (the best rank; `plan` names that plan,
-- `active` says whether it is the character's active plan). Shared: don't
-- change the returned list.
function Wishlist:WhoWants(itemID)
    wanted = wanted or buildWanted()
    return wanted[itemID] or NONE
end

function Wishlist:OnLoad()
    QM:Listen("WISHLIST_CHANGED", function() wanted = nil end)
end

function Wishlist:OnLogin()
    wanted = nil
end
