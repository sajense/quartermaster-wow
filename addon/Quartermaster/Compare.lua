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

-- Stats summed over several links (a two-hander replaces main + off hand).
local function sum(links)
    local total = {}
    for _, link in ipairs(links) do
        for k, v in pairs(stats(link)) do total[k] = (total[k] or 0) + v end
    end
    return total
end

-- { { key, label, delta }, ... } for stats that differ, biggest gain first.
-- oldLink can be one link or a list of links.
function Compare:Delta(newLink, oldLink)
    local new = stats(newLink)
    local old = type(oldLink) == "table" and sum(oldLink) or stats(oldLink)
    local keys = {}
    for k in pairs(new) do keys[k] = true end
    for k in pairs(old) do keys[k] = true end
    local out = {}
    for k in pairs(keys) do
        -- Round away float noise (weapon DPS is fractional).
        local d = math.floor(((new[k] or 0) - (old[k] or 0)) * 10 + 0.5) / 10
        if d ~= 0 then out[#out + 1] = { key = k, label = label(k), delta = d } end
    end
    table.sort(out, function(a, b)
        if a.delta ~= b.delta then return a.delta > b.delta end
        return a.key < b.key
    end)
    return out
end

-- What `key` wears in a slot: live for the logged-in character (links can
-- be missing when gear is scanned at login), saved for alts.
local function worn(key, c, slotID)
    if key == QM.me then
        local link = GetInventoryItemLink("player", slotID)
        if link then c.links[slotID] = link end
    end
    return c.links[slotID]
end

-- Against what `key` wears in the slots the item fits (both, for rings,
-- trinkets and one-handers). A two-hander is compared with main hand and
-- off hand together. { { slotID, equippedLink, delta }, ... }
function Compare:ForChar(key, itemLink)
    local c = QM.db.chars[key]
    local id = QM.Search:ParseItem(itemLink)
    local out = {}
    if not c or not id then return out end
    local _, _, _, equipLoc = C_Item.GetItemInfoInstant(id)
    for _, slotID in ipairs(QM.Slots:ForItem(id) or {}) do
        local old = worn(key, c, slotID)
        local against = old
        if equipLoc == "INVTYPE_2HWEAPON" then
            local off = worn(key, c, 17)
            if off then against = old and { old, off } or off end
        end
        out[#out + 1] = { slotID = slotID, equippedLink = old, delta = self:Delta(itemLink, against) }
    end
    return out
end

-- "+12 Agility, -3 Stamina"
function Compare:Format(delta, max)
    local parts = {}
    for i, d in ipairs(delta) do
        if max and i > max then break end
        local color = d.delta > 0 and "|cff20ff20+" or "|cffff4040"
        local n = d.delta % 1 == 0 and string.format("%d", d.delta) or string.format("%.1f", d.delta)
        parts[#parts + 1] = string.format("%s%s %s|r", color, n, d.label)
    end
    return table.concat(parts, ", ")
end
