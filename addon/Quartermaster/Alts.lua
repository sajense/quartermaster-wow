-- Quartermaster: passing bind-on-equip gear between your characters.

local _, QM = ...
local Alts = QM:RegisterModule("Alts", {})

-- How an unbound item (BoE not yet equipped) can get from one character to
-- another: mail within the same realm (Forever: ruleset) and faction;
-- otherwise only the Warband bank, if the account has one (mail across
-- realms only takes account-bound items).
function Alts:Route(fromKey, toKey)
    local from, to = QM.db.chars[fromKey], QM.db.chars[toKey]
    if not (from and to) then return "Warband bank" end
    -- Same realm (on Forever: the same ruleset) and the same faction.
    local sameRealm = from.realm == nil or to.realm == nil or from.realm == to.realm
    local sameFaction = from.faction == nil or to.faction == nil or from.faction == to.faction
    if sameRealm and sameFaction then return "mail" end
    return "Warband bank"
end

local function wantsItself(key, itemID)
    for _, w in ipairs(QM.Wishlist:WhoWants(itemID)) do
        if w.key == key then return true end
    end
    return false
end

-- Unbound gear `key` holds that another character wants and doesn't own:
-- { { itemID, to, slotID, rank, route }, ... }. Gear the holder has on its
-- own list is left out: it's theirs to wear.
function Alts:GiveAway(key)
    local c = QM.db.chars[key]
    local out = {}
    if not c then return out end
    local seen = {}
    for _, held in ipairs({ c.bags, c.bank }) do
        for itemID, h in pairs(held or {}) do
            if (h.free or 0) > 0 and not seen[itemID] and not wantsItself(key, itemID) then
                seen[itemID] = true
                for _, w in ipairs(QM.Wishlist:WhoWants(itemID)) do
                    if w.key ~= key and not QM.Inventory:Where(w.key, itemID) then
                        out[#out + 1] = {
                            itemID = itemID, to = w.key, slotID = w.slotID, rank = w.rank,
                            route = self:Route(key, w.key),
                        }
                    end
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        return a.itemID < b.itemID
    end)
    return out
end

-- Items on `key`'s list that wait unbound on an alt or in the Warband bank:
-- { { itemID, from, slotID }, ... }
function Alts:Waiting(key)
    local out = {}
    for _, row in ipairs(QM.Wishlist:Rows(key)) do
        for _, itemID in ipairs(row.items) do
            local status, from = QM.Wishlist:Status(key, itemID)
            if status == "alt" then
                out[#out + 1] = { itemID = itemID, from = from, slotID = row.slotID }
            end
        end
    end
    return out
end
