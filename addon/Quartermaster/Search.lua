-- Quartermaster: finding items by name, link or ID.
--
-- Layers, merged (see docs/plan.md):
--   1. an item link or ID: exact, any item
--   2. item names by name: the bundled index (Data/Items.lua, when it has
--      been generated) and the index learned in game (Index.lua), covering
--      quest rewards, vendor, crafted and world-drop gear
--   3. the Adventure Guide search (Journal.lua): boss drops with their source
-- Layers 1 and 2 answer at once; 3 arrives a moment later.

local _, QM = ...
local Search = QM:RegisterModule("Search", {})

local MAX = 50

-- Item ID from "12345", "item:12345" or a full item link.
function Search:ParseItem(text)
    if not text then return nil end
    local id = text:match("item:(%d+)") or text:match("^%s*(%d+)%s*$")
    return id and tonumber(id) or nil
end

local function index() return _G.QuartermasterItems or {} end

-- Lower-case names, made once: search runs on every keystroke and the
-- index holds ~20,000 items.
local lowered, loweredFrom
local function lowerNames()
    local items = index()
    if loweredFrom ~= items then
        lowered, loweredFrom = {}, items
        for id, e in pairs(items) do lowered[id] = e[1]:lower() end
    end
    return lowered
end

local FACTIONS = { [1] = "Horde", [2] = "Alliance" }

-- Known entry as a result: { itemID, name, equipLoc, quality, itemLevel,
-- reqLevel, classMask, faction ("Horde" / "Alliance" for one-faction items) }.
-- The bundled index wins (it knows class and faction); the learned one
-- stores equipLoc as a string.
function Search:Entry(itemID)
    local e = index()[itemID] or QM.Index:Items()[itemID]
    if not e then return nil end
    return {
        itemID = itemID, name = e[1],
        equipLoc = type(e[2]) == "string" and e[2] or QM.Slots.invTypeToEquipLoc[e[2]],
        quality = e[3], itemLevel = e[4], reqLevel = e[5], classMask = e[6], faction = FACTIONS[e[7]],
    }
end

-- Can a character of this faction get it? Items only one faction can have
-- (Darkspear Raiders vs Theramore Expeditionary Force rewards, faction quest
-- rewards) are marked in the game's item data. Unknown items pass.
function Search:FactionCanUse(itemID, faction)
    local e = index()[itemID]
    local only = e and FACTIONS[e[7]]
    return not only or not faction or only == faction, only
end

-- Can a class (classID 1-13) use it, by the item's class restriction.
-- Armor type and weapon skills are not checked.
function Search:ClassCanUse(entry, classID)
    local mask = entry.classMask
    if not mask or mask <= 0 or not classID then return true end
    return math.floor(mask / 2 ^ (classID - 1)) % 2 == 1
end

local function matches(entry, opts)
    if opts.slotID then
        local fits = QM.Slots:ForEquipLoc(entry.equipLoc)
        local ok = false
        for _, id in ipairs(fits or {}) do if id == opts.slotID then ok = true end end
        if not ok then return false end
    end
    if opts.classID and not Search:ClassCanUse(entry, opts.classID) then return false end
    if opts.faction and entry.faction and entry.faction ~= opts.faction then return false end
    if opts.minQuality and (entry.quality or 0) < opts.minQuality then return false end
    return true
end

-- Name search in the bundled index. Words can come in any order; names
-- that start with the text rank first, then by quality and item level.
function Search:Local(text, opts)
    opts = opts or {}
    local words = {}
    for w in (text or ""):lower():gmatch("%S+") do words[#words + 1] = w end
    if #words == 0 then return {} end
    local whole = table.concat(words, " ")
    local out, seen = {}, {}
    local function test(id, name)
        if seen[id] then return end
        seen[id] = true
        local hit = true
        for _, w in ipairs(words) do
            if not name:find(w, 1, true) then hit = false break end
        end
        if hit then
            local entry = self:Entry(id)
            if matches(entry, opts) then
                entry.prefix = name:sub(1, #whole) == whole
                out[#out + 1] = entry
            end
        end
    end
    for id, name in pairs(lowerNames()) do test(id, name) end
    for id, name in pairs(QM.Index.lowered) do test(id, name) end
    table.sort(out, function(a, b)
        if a.prefix ~= b.prefix then return a.prefix end
        if (a.quality or 0) ~= (b.quality or 0) then return (a.quality or 0) > (b.quality or 0) end
        if (a.itemLevel or 0) ~= (b.itemLevel or 0) then return (a.itemLevel or 0) > (b.itemLevel or 0) end
        return a.name < b.name
    end)
    while #out > MAX do out[#out] = nil end
    return out
end

-- Full search. callback(results, done, note) runs once with the instant
-- results and again (done = true) when the journal answers; `note` says
-- why the journal couldn't be searched, if it couldn't. Results from the
-- journal carry `drops`; items found both ways are merged.
function Search:Run(text, opts, callback)
    opts = opts or {}
    local results, byID = {}, {}
    local function add(r)
        if byID[r.itemID] then
            byID[r.itemID].drops = byID[r.itemID].drops or r.drops
            byID[r.itemID].link = byID[r.itemID].link or r.link
            return
        end
        byID[r.itemID] = r
        results[#results + 1] = r
    end

    local id = self:ParseItem(text)
    if id then
        add(self:Entry(id) or { itemID = id, link = text:match("|H.-|h.-|h") })
        return callback(results, true)
    end

    for _, r in ipairs(self:Local(text, opts)) do add(r) end
    callback(results, false)

    QM.Journal:Search(text, function(found, why)
        for _, r in ipairs(found or {}) do
            local entry = self:Entry(r.itemID)
            if entry then
                entry.drops, entry.link = r.drops, r.link
                if matches(entry, opts) then add(entry) end
            else
                -- Not in the index (new in this build?): check the slot live.
                local fits, ok = QM.Slots:ForItem(r.itemID), not opts.slotID
                for _, s in ipairs(fits or {}) do if s == opts.slotID then ok = true end end
                if fits and ok then add(r) end
            end
        end
        callback(results, true, why)
    end)
end
