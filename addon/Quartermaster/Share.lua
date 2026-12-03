-- Quartermaster: lists as text, to paste to a friend or between accounts.
--
-- Format: "QM1;slot:id,id;slot:id" (BiS items first, then alternatives).

local _, QM = ...
local Share = QM:RegisterModule("Share", {})

local PREFIX = "QM1"

function Share:Export(key)
    local parts = { PREFIX }
    for _, s in ipairs(QM.Slots.list) do
        local list = QM.Wishlist:Get(key, s.id)
        if #list > 0 then
            local ids = {}
            for i, id in ipairs(list) do ids[i] = tostring(id) end
            parts[#parts + 1] = s.id .. ":" .. table.concat(ids, ",")
        end
    end
    return table.concat(parts, ";")
end

-- Read a string into { [slotID] = { ids } }, or nil and a reason.
function Share:Parse(text)
    text = (text or ""):gsub("%s", "")
    local head = text:match("^([^;]+)")
    if head ~= PREFIX then return nil, "not a Quartermaster list" end
    local out = {}
    for slot, ids in text:gmatch(";(%d+):([%d,]+)") do
        local slotID = tonumber(slot)
        if QM.Slots.byID[slotID] then
            out[slotID] = {}
            for id in ids:gmatch("%d+") do table.insert(out[slotID], tonumber(id)) end
        end
    end
    return out
end

local function fits(itemID, slotID)
    for _, id in ipairs(QM.Slots:ForItem(itemID) or {}) do
        if id == slotID then return true end
    end
    return false
end

-- Replace `key`'s list with the one in the string. Items that don't go in
-- their slot (or aren't gear) and repeats are skipped.
-- Returns items added and items skipped, or nil and a reason.
function Share:Import(key, text)
    local list, err = self:Parse(text)
    if not list then return nil, err end
    local wish = QM.Plans:Slots(key)
    wipe(wish)
    local n, skipped = 0, 0
    for slotID, ids in pairs(list) do
        local kept, seen = {}, {}
        for _, id in ipairs(ids) do
            if fits(id, slotID) and not seen[id] then
                seen[id] = true
                kept[#kept + 1] = id
            else
                skipped = skipped + 1
            end
        end
        if #kept > 0 then wish[slotID] = kept end
        n = n + #kept
    end
    QM:Fire("WISHLIST_CHANGED", key)
    return n, skipped
end
