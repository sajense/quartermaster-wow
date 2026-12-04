-- Quartermaster: where to get an item.
--
-- Answers, most specific first:
--   your own note (db.notes, e.g. carried over from a spreadsheet)
--   boss drops read from the Adventure Guide (db.drops, Journal.lua)
--   what the add-on saw in game (db.found, Learn.lua): vendors, quest
--     rewards, creature drops
--   AtlasLoot, when installed (AtlasLoot.lua): dungeon and raid loot,
--     crafting, reputation and PvP rewards
--   the bundled source table (Data/Sources.lua)
-- Entries share one shape:
--   { "quest", "Quest name", "Giver", "Zone" }  { "vendor", "NPC", "Cost", "Zone" }
--   { "crafted", "Profession", "Category" }     { "drop", "Boss", "Instance" }
--   { "reputation", "Faction", "Standing" }    { "pvp", "List", "Group" }  { "other", "List", "Group" }

local _, QM = ...
local Sources = QM:RegisterModule("Sources", {})

local function line(kind, text) return { kind = kind, text = text } end

local function join(...)
    local parts = {}
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if v and v ~= "" then parts[#parts + 1] = v end
    end
    return table.concat(parts, ", ")
end

local FORMAT = {
    quest = function(e) return line("quest", "Quest: " .. join(e[2], e[3] and ("from " .. e[3]), e[4])) end,
    vendor = function(e) return line("vendor", "Vendor: " .. join(e[2], e[3], e[4])) end,
    crafted = function(e) return line("crafted", "Crafted: " .. join(e[2], e[3])) end,
    drop = function(e) return line("drop", "Drop: " .. join(e[2], e[3])) end,
    reputation = function(e) return line("reputation", "Reputation: " .. join(e[2], e[3])) end,
    pvp = function(e) return line("pvp", "PvP: " .. join(e[2], e[3])) end,
    other = function(e) return line("other", join(e[2], e[3])) end,
}

-- Every known source of an item, as entries (see above), Forever's own
-- first: what the Adventure Guide and the game showed, then AtlasLoot,
-- then the bundled table. The same source from two places is kept once.
function Sources:Entries(itemID)
    local out, seen = {}, {}
    local function add(e)
        local k = table.concat({ e[1] or "", e[2] or "", e[3] or "" }, "|")
        local kept = seen[k]
        if kept then
            -- The same source again: keep what only this one knows
            -- (AtlasLoot's instance and map IDs for a drop the guide found).
            if kept[1] == "drop" then
                if kept[4] == nil and e[4] ~= nil then kept[4] = e[4] end
                if kept[5] == nil and e[5] ~= nil then kept[5] = e[5] end
            end
            return
        end
        if e[1] == "drop" then e = { e[1], e[2], e[3], e[4], e[5] } end   -- a copy: saved ones stay as they are
        seen[k] = e
        out[#out + 1] = e
    end
    for _, d in ipairs(QM.db.drops and QM.db.drops[itemID] or {}) do add({ "drop", d.boss, d.instance }) end
    for _, e in ipairs(QM.db.found and QM.db.found[itemID] or {}) do add(e) end
    for _, e in ipairs(QM.AtlasLoot:Entries(itemID)) do add(e) end
    local bundled = _G.QuartermasterSources and _G.QuartermasterSources[itemID]
    for _, e in ipairs(bundled or {}) do add(e) end
    return out
end

-- One entry as text ("Drop: Edwin VanCleef, The Deadmines").
function Sources:Text(e)
    local f = FORMAT[e[1]]
    local l = f and f(e)
    return l and l.text or nil
end

-- { { kind, text }, ... } for tooltips and the window, empty when nothing
-- is known.
function Sources:Get(itemID)
    local out = {}
    local note = QM.db.notes[itemID]
    if note and note ~= "" then out[#out + 1] = line("note", note) end
    local seen = {}
    for _, e in ipairs(self:Entries(itemID)) do
        local f = FORMAT[e[1]]
        local l = f and f(e)
        if l and not seen[l.text] then
            seen[l.text] = true
            out[#out + 1] = l
        end
    end
    return out
end

function Sources:SetNote(itemID, text)
    if text and text:match("%S") then
        QM.db.notes[itemID] = text
    else
        QM.db.notes[itemID] = nil
    end
end
