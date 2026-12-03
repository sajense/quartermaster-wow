-- Quartermaster: where to get an item.
--
-- Three kinds of answer, most specific first:
--   your own note (db.notes, e.g. carried over from a spreadsheet)
--   boss drops learned from the Adventure Guide (db.drops, Journal.lua)
--   what the add-on saw in game (db.found, Learn.lua): vendors, quest
--     rewards, creature drops
--   the bundled source table (Data/Sources.lua): quests, vendors, crafting
--     QuartermasterSources[itemID] = { { "quest", "Quest name", "Giver", "Zone" },
--                                      { "vendor", "NPC", "Cost", "Zone" },
--                                      { "crafted", "Profession" },
--                                      { "drop", "Boss", "Instance" } }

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
    crafted = function(e) return line("crafted", "Crafted: " .. join(e[2])) end,
    drop = function(e) return line("drop", "Drop: " .. join(e[2], e[3])) end,
}

-- { { kind, text }, ... }, empty when nothing is known.
function Sources:Get(itemID)
    local out = {}
    local note = QM.db.notes[itemID]
    if note and note ~= "" then out[#out + 1] = line("note", note) end

    local seen = {}
    for _, d in ipairs(QM.db.drops and QM.db.drops[itemID] or {}) do
        local text = "Drop: " .. join(d.boss, d.instance)
        if not seen[text] then
            seen[text] = true
            out[#out + 1] = line("drop", text)
        end
    end

    local entries = {}
    for _, e in ipairs(QM.db.found and QM.db.found[itemID] or {}) do entries[#entries + 1] = e end
    local bundled = _G.QuartermasterSources and _G.QuartermasterSources[itemID]
    for _, e in ipairs(bundled or {}) do entries[#entries + 1] = e end
    for _, e in ipairs(entries) do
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
