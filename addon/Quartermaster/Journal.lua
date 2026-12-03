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

-- --------------------------------------------------------------------------
-- Reading the guide's loot tables
-- --------------------------------------------------------------------------
-- The name search only finds what you type. To show where every planned
-- item drops, the guide's loot tables are read once in the background:
-- each tier, each dungeon and raid, all of its loot (for every class),
-- one instance per step, while the guide is closed. The guide's own
-- choices (tier, class filter, slot filter) are put back afterwards.

local WALK_STEP = 0.05
local WALK_VERSION = 1

-- Is the Adventure Guide there at all? (A game rule can turn it off.)
function Journal:Enabled()
    if not (EJ_GetNumTiers and EJ_SelectTier and EJ_GetInstanceByIndex and EJ_SelectInstance
        and EJ_GetNumLoot and C_EncounterJournal and C_EncounterJournal.GetLootInfoByIndex) then
        return false, "no Adventure Guide in this client"
    end
    if GameRulesUtil and GameRulesUtil.EJIsDisabled and GameRulesUtil.EJIsDisabled() then
        return false, "the Adventure Guide is turned off in this game mode"
    end
    if (EJ_GetNumTiers() or 0) == 0 then return false, "the Adventure Guide has no content" end
    return true
end

-- All instances, as { tier, raid, index } jobs.
local function instanceJobs()
    local jobs = {}
    for tier = 1, EJ_GetNumTiers() do
        EJ_SelectTier(tier)
        for _, raid in ipairs({ false, true }) do
            local i = 1
            while EJ_GetInstanceByIndex(i, raid) do
                jobs[#jobs + 1] = { tier = tier, raid = raid, index = i }
                i = i + 1
            end
        end
    end
    return jobs
end

-- Read one instance's loot. Returns how many items it has, or nil when
-- the game is still loading some of its loot (then it's read again).
local function readInstance(job, walk)
    EJ_SelectTier(job.tier)
    local instanceID, instanceName = EJ_GetInstanceByIndex(job.index, job.raid)
    if not instanceID then return 0 end
    EJ_SelectInstance(instanceID)
    local found, results, missing = 0, {}, false
    local function add(itemID, encounterID)
        if not itemID then return end
        local boss = encounterID and nameOf(EJ_GetEncounterInfo, encounterID)
        results[#results + 1] = { itemID = itemID, drops = { { instance = instanceName, boss = boss } } }
        found = found + 1
    end
    -- Boss by boss, so each item knows its boss.
    local e = 1
    while true do
        local _, _, encounterID = EJ_GetEncounterInfoByIndex(e, instanceID)
        if not encounterID then break end
        EJ_SelectEncounter(encounterID)
        for i = 1, EJ_GetNumLoot() or 0 do
            local info = C_EncounterJournal.GetLootInfoByIndex(i)
            if info and info.itemID then
                add(info.itemID, info.encounterID or encounterID)
            else
                missing = true            -- loot data still on its way
            end
        end
        e = e + 1
    end
    if missing and (job.tries or 0) < 5 then
        job.tries = (job.tries or 0) + 1
        return nil
    end
    Journal:Learn(results)
    walk.instances = walk.instances + 1
    walk.items = walk.items + found
    return found
end

function Journal:WalkDone()
    local w = QM.db.journalWalk
    return w and w.done and w.build == select(2, GetBuildInfo()) and w.version == WALK_VERSION
end

function Journal:Walk()
    if self.walking or self:WalkDone() then return end
    local ok, why = self:Enabled()
    if not ok then
        QM.db.journalWalk = { why = why }
        return
    end
    self.walking = true
    local walk = { instances = 0, items = 0, build = select(2, GetBuildInfo()), version = WALK_VERSION }
    local jobs, n
    local saved
    local function save()
        saved = {
            tier = EJ_GetCurrentTier and EJ_GetCurrentTier(),
            class = EJ_GetLootFilter and { EJ_GetLootFilter() },
            slot = C_EncounterJournal.GetSlotFilter and C_EncounterJournal.GetSlotFilter(),
        }
        if EJ_SetLootFilter then EJ_SetLootFilter(0, 0) end           -- every class
        if C_EncounterJournal.ResetSlotFilter then C_EncounterJournal.ResetSlotFilter() end
    end
    local function restore()
        if saved.class and EJ_SetLootFilter then EJ_SetLootFilter(saved.class[1] or 0, saved.class[2] or 0) end
        if saved.slot and C_EncounterJournal.SetSlotFilter then C_EncounterJournal.SetSlotFilter(saved.slot) end
        if saved.tier then EJ_SelectTier(saved.tier) end
    end
    local function step()
        if self:GuideOpen() or InCombatLockdown() then
            return C_Timer.After(1, step)        -- try again later
        end
        save()
        if not jobs then jobs, n = instanceJobs(), 1 end
        local again = false
        if jobs[n] then
            if readInstance(jobs[n], walk) then n = n + 1 else again = true end
        end
        restore()
        if again then return C_Timer.After(0.5, step) end     -- give the loot data a moment
        if jobs[n] then return C_Timer.After(WALK_STEP, step) end
        walk.done = true
        QM.db.journalWalk = walk
        self.walking = false
        QM:Fire("SOURCES_CHANGED")
    end
    C_Timer.After(WALK_STEP, step)
end

-- What the walk found, for /qm sources.
function Journal:WalkStatus()
    local w = QM.db.journalWalk or {}
    if self.walking then return "reading the Adventure Guide's loot tables..." end
    if w.why then return "Adventure Guide not read: " .. w.why end
    if w.done then
        return string.format("Adventure Guide: %d dungeons and raids, %d drops read", w.instances or 0, w.items or 0)
    end
    return "Adventure Guide not read yet"
end

function Journal:OnLoad()
    QM.db.drops = QM.db.drops or {}
end

function Journal:OnLogin()
    C_Timer.After(5, function() self:Walk() end)
end
