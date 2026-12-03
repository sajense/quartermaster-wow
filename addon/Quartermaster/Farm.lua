-- Quartermaster: what is left to farm, grouped by where it comes from.
--
-- Every BiS of the active plan you don't own yet, under its source: the
-- dungeon or raid it drops in (from the Adventure Guide), the quest,
-- vendor or profession (bundled table), your own note, or "Source not
-- known yet". Places with the most items come first, so a run that clears
-- several slots shows at the top. Items waiting on an alt are listed
-- under "On your other characters" instead.

local _, QM = ...
local Farm = QM:RegisterModule("Farm", {})

local UNKNOWN = "Source not known yet"
local ON_ALTS = "On your other characters"

-- Where an item comes from, as a group title and a detail line.
function Farm:Place(itemID)
    local drops = QM.db.drops and QM.db.drops[itemID]
    if drops and drops[1] then
        return drops[1].instance or UNKNOWN, drops[1].boss
    end
    local bundled = _G.QuartermasterSources and _G.QuartermasterSources[itemID]
    local e = bundled and bundled[1]
    if e then
        if e[1] == "drop" then return e[3] or UNKNOWN, e[2] end
        if e[1] == "quest" then return e[4] or "Quests", "Quest: " .. (e[2] or "?") end
        if e[1] == "vendor" then return e[4] or "Vendors", "Vendor: " .. (e[2] or "?") end
        if e[1] == "crafted" then return e[2] or "Crafting", "Crafted" end
    end
    local note = QM.db.notes[itemID]
    if note and note ~= "" then return "Your notes", note end
    return UNKNOWN, nil
end

-- { { title, items = { { itemID, slotID, detail } } }, ... }
function Farm:Groups(key)
    local groups, byTitle = {}, {}
    local function put(title, item)
        local g = byTitle[title]
        if not g then
            g = { title = title, items = {} }
            byTitle[title] = g
            groups[#groups + 1] = g
        end
        g.items[#g.items + 1] = item
    end
    for _, row in ipairs(QM.Wishlist:Rows(key)) do
        if row.pick and row.status == "alt" then
            put(ON_ALTS, { itemID = row.pick, slotID = row.slotID,
                detail = QM.Wishlist:StatusText(row.status, row.from) })
        elseif row.pick and row.status == "missing" then
            local title, detail = self:Place(row.pick)
            put(title, { itemID = row.pick, slotID = row.slotID, detail = detail })
        end
    end
    local rank = { [ON_ALTS] = 1, [UNKNOWN] = 2 }
    table.sort(groups, function(a, b)
        local ra, rb = rank[a.title] or 0, rank[b.title] or 0
        if ra ~= rb then return ra < rb end
        if #a.items ~= #b.items then return #a.items > #b.items end
        return a.title < b.title
    end)
    return groups
end
