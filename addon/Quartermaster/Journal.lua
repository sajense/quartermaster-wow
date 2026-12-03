-- Quartermaster: the Adventure Guide's own search, for boss drops.
--
-- EJ_SetSearch searches every instance the game knows, as Forever has them
-- (changed loot tables and Forever-only dungeons included), and each item
-- result carries its instance and boss. The search is shared with
-- Blizzard's Adventure Guide, so we only search while it is closed, one
-- search at a time, and clear it afterwards.
--
-- What we learn is saved (db.drops), so sources show up later without
-- searching again.

local _, QM = ...
local Journal = QM:RegisterModule("Journal", {})

local STYPE_ITEM = 0          -- EJ_STYPE_ITEM in Blizzard_EncounterJournal
local POLL, TIMEOUT = 0.1, 8  -- seconds

function Journal:Available()
    return EJ_SetSearch ~= nil and EJ_GetSearchResult ~= nil
end

function Journal:GuideOpen()
    local f = _G.EncounterJournal
    return f and f.IsShown and f:IsShown() or false
end

local function nameOf(fn, id)
    if not id or id == 0 or not fn then return nil end
    local ok, name = pcall(fn, id)
    return ok and name or nil
end

local function collect()
    local out, seen = {}, {}
    for i = 1, EJ_GetNumSearchResults() or 0 do
        local id, stype, difficultyID, instanceID, encounterID, link = EJ_GetSearchResult(i)
        if stype == STYPE_ITEM and id then
            local drop = {
                instance = nameOf(EJ_GetInstanceInfo, instanceID),
                boss = nameOf(EJ_GetEncounterInfo, encounterID),
                difficultyID = difficultyID,
            }
            if not seen[id] then
                seen[id] = { itemID = id, link = link, drops = {}, where = {} }
                out[#out + 1] = seen[id]
            end
            -- One result per difficulty: keep each boss once.
            local where = tostring(drop.instance) .. "|" .. tostring(drop.boss)
            if not seen[id].where[where] then
                seen[id].where[where] = true
                table.insert(seen[id].drops, drop)
            end
        end
    end
    for _, r in ipairs(out) do r.where = nil end
    return out
end

-- Remember where items drop, without duplicates.
function Journal:Learn(results)
    local drops = QM.db.drops
    for _, r in ipairs(results) do
        drops[r.itemID] = drops[r.itemID] or {}
        local known = drops[r.itemID]
        for _, d in ipairs(r.drops) do
            local dup = false
            for _, k in ipairs(known) do
                if k.instance == d.instance and k.boss == d.boss then dup = true break end
            end
            if not dup then known[#known + 1] = { instance = d.instance, boss = d.boss } end
        end
    end
end

-- Search item names. callback(results) with
-- { { itemID, link, drops = { { instance, boss, difficultyID } } } },
-- or callback(nil, reason).
function Journal:Search(text, callback)
    if not self:Available() then return callback(nil, "no Adventure Guide in this client") end
    if self:GuideOpen() then return callback(nil, "close the Adventure Guide to search it") end
    if not text or #text < 3 then return callback(nil, "type at least 3 letters") end

    if self.pending then self.pending(nil, "replaced by a newer search") end
    self.pending = callback
    EJ_SetSearch(text)

    -- The search runs in the background from the next frame on, so don't
    -- trust "finished" until it has looked at something: until then it
    -- still reports the last (cleared) search. EJ_GetSearchSize is 0 while
    -- the guide's search data is still loading, as Blizzard's own search
    -- box shows.
    local waited = 0
    local function finish()
        local results = collect()
        EJ_ClearSearch()
        local cb = self.pending
        self.pending = nil
        if cb then
            self:Learn(results)
            cb(results)
        end
    end
    local function poll()
        if self.pending ~= callback then return end   -- replaced
        local size = EJ_GetSearchSize() or 0
        local started = waited > 0 and size > 0
        if (started and EJ_IsSearchFinished()) or waited >= TIMEOUT then
            finish()
        else
            waited = waited + POLL
            C_Timer.After(POLL, poll)
        end
    end
    C_Timer.After(POLL, poll)
end

function Journal:OnLoad()
    QM.db.drops = QM.db.drops or {}
end
