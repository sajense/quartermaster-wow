-- Quartermaster: what an item would change compared with what is worn.
--
-- Class-neutral: plain stat differences, no weights. Uses the item links
-- saved per character, so alts can be compared from any character.

local _, QM = ...
local Compare = QM:RegisterModule("Compare", {})

local function stats(link)
    if not link then return {} end
    local ok, s = pcall(C_Item.GetItemStats, link)
    return ok and s or {}
end

local function label(key)
    local text = _G[key]
    if type(text) == "string" then return text end
    return (key:gsub("^ITEM_MOD_", ""):gsub("_SHORT$", ""):gsub("_", " "):lower())
end

-- { { key, label, delta }, ... } for stats that differ, biggest gain first.
function Compare:Delta(newLink, oldLink)
    local new, old = stats(newLink), stats(oldLink)
    local keys = {}
    for k in pairs(new) do keys[k] = true end
    for k in pairs(old) do keys[k] = true end
    local out = {}
    for k in pairs(keys) do
        local d = (new[k] or 0) - (old[k] or 0)
        if d ~= 0 then out[#out + 1] = { key = k, label = label(k), delta = d } end
    end
    table.sort(out, function(a, b)
        if a.delta ~= b.delta then return a.delta > b.delta end
        return a.key < b.key
    end)
    return out
end

-- Against what `key` wears in `slotID`; for rings, trinkets and one-handers
-- against each slot the item fits. { { slotID, equippedLink, delta }, ... }
function Compare:ForChar(key, itemLink)
    local c = QM.db.chars[key]
    local id = QM.Search:ParseItem(itemLink)
    local out = {}
    if not c or not id then return out end
    for _, slotID in ipairs(QM.Slots:ForItem(id) or {}) do
        local worn = c.links[slotID]
        out[#out + 1] = { slotID = slotID, equippedLink = worn, delta = self:Delta(itemLink, worn) }
    end
    return out
end

-- "+12 Agility, -3 Stamina"
function Compare:Format(delta, max)
    local parts = {}
    for i, d in ipairs(delta) do
        if max and i > max then break end
        local color = d.delta > 0 and "|cff20ff20+" or "|cffff4040"
        parts[#parts + 1] = string.format("%s%s %s|r", color, tostring(d.delta), d.label)
    end
    return table.concat(parts, ", ")
end
