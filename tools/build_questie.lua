#!/usr/bin/env texlua
--[[
Build addon/Quartermaster/Data/Questie.lua: where gear comes from, on the map.

Input: a checkout of QuestieDB (https://github.com/Questie/QuestieDB), its
WoW Forever data:
  data/Forever/forever{Item,Npc,Object,Quest}DB.lua
  support/Forever/Zones/{dungeons,areaIdToUiMapId,subZoneToParentZone}.lua
QuestieDB's Forever data is checked against the Forever client (1.60.1);
the Questie team allows copying it under the GPLv3 (see QuestieDB's
LICENSE.md), which is why Quartermaster is GPLv3.

Output, per gear item (weapons and armor): its sources in Sources.lua's
entry shape (quests with level and faction, vendors, creature and object
drops, world drops), each with its place on the map where known; and the
dungeon and raid entrances by name, for drops known from elsewhere.

Usage:
  texlua tools/build_questie.lua <QuestieDB dir> [out file]
]]

local root = arg[1] or error("usage: build_questie.lua <QuestieDB dir> [out]")
local out = arg[2] or "addon/Quartermaster/Data/Questie.lua"

-- ---------------------------------------------------------------------------
-- Load QuestieDB's files with just enough of Questie around them
-- ---------------------------------------------------------------------------

local modules = {}
local function module(name)
    modules[name] = modules[name] or { private = {}, zoneIDs = setmetatable({}, { __index = function() return 0 end }) }
    return modules[name]
end
_G.QuestieLoader = { ImportModule = function(_, name) return module(name) end }
_G.UnitFactionGroup = function() return "Alliance" end
module("Expansions").Current = 0           -- Forever is Era-based: later-expansion overrides don't apply
module("Expansions").Wotlk, module("Expansions").Cata = 3, 4

local function run(path)
    local chunk = assert(loadfile(root .. "/" .. path))
    chunk()
end

local function tableOf(text)
    if type(text) == "table" then return text end
    return assert(load(text))()
end

run("support/Forever/Zones/areaIdToUiMapId.lua")
run("support/Forever/Zones/subZoneToParentZone.lua")
run("support/Forever/Zones/instanceIdToAreaId.lua")
run("support/Forever/Zones/dungeons.lua")
local Z = module("ZoneDB").private

local areaToMap = tableOf(Z.areaIdToUiMapId)
for k, v in pairs(tableOf(Z.areaIdToUiMapIdOverride)) do areaToMap[k] = v end
local parentZone = tableOf(Z.subZoneToParentZone)
for k, v in pairs(tableOf(Z.subZoneToParentZoneOverride)) do parentZone[k] = v end
local dungeons = Z.dungeons

-- A dungeon by any of its area IDs (alternative IDs too).
local dungeonOf = {}
for areaID, d in pairs(dungeons) do
    dungeonOf[areaID] = d
    for _, alt in ipairs(d[2] or {}) do dungeonOf[alt] = d end
end

local function mapFor(areaID)
    for _ = 1, 4 do
        if not areaID then return nil end
        local m = areaToMap[areaID]
        if m and m ~= 0 then return m end
        areaID = parentZone[areaID]
    end
end

local QuestieDB = module("QuestieDB")
run("data/Forever/foreverItemDB.lua")
run("data/Forever/foreverNpcDB.lua")
run("data/Forever/foreverObjectDB.lua")
run("data/Forever/foreverQuestDB.lua")
local items = tableOf(QuestieDB.itemData)
local npcs = tableOf(QuestieDB.npcData)
local objects = tableOf(QuestieDB.objectData)
local quests = tableOf(QuestieDB.questData)
local IK, NK, OK, QK = QuestieDB.itemKeys, QuestieDB.npcKeys, QuestieDB.objectKeys, QuestieDB.questKeys

-- ---------------------------------------------------------------------------
-- Places
-- ---------------------------------------------------------------------------

local function round(v) return math.floor(v * 10 + 0.5) / 10 end

-- The first usable point of a spawn list: { uiMap, x, y, entrance }.
-- Inside a dungeon: its entrance instead (the inside isn't on the world map).
local function pointOf(spawns)
    if type(spawns) ~= "table" then return nil end
    local areas = {}
    for areaID in pairs(spawns) do areas[#areas + 1] = areaID end
    table.sort(areas)
    for _, areaID in ipairs(areas) do
        local d = dungeonOf[areaID]
        if d and d[4] and d[4][1] then
            local e = d[4][1]
            local m = mapFor(e[1])
            if m then return { m, round(e[2]), round(e[3]), true } end
        else
            local m = mapFor(areaID)
            for _, p in ipairs(spawns[areaID]) do
                if type(p) == "table" and p[1] and p[1] >= 0 and p[1] <= 100 and p[2] >= 0 and p[2] <= 100 then
                    if m then return { m, round(p[1]), round(p[2]), false } end
                end
            end
        end
    end
end

local function factionOf(npc)
    local f = npc and npc[NK.friendlyToFaction]
    if f == "A" or f == "H" then return f end
    return nil
end

-- A quest's faction from the races that may take it (the classic races;
-- 0 or both sides: nil), else its giver's.
local ALLIANCE_RACES, HORDE_RACES = 1 + 4 + 8 + 64, 2 + 16 + 32 + 128
local function band(a, b)
    local r, bit = 0, 1
    while a > 0 and b > 0 do
        if a % 2 == 1 and b % 2 == 1 then r = r + bit end
        a, b, bit = math.floor(a / 2), math.floor(b / 2), bit * 2
    end
    return r
end
local function questFaction(q, giver)
    local races = q[QK.requiredRaces] or 0
    local a, h = band(races, ALLIANCE_RACES) > 0, band(races, HORDE_RACES) > 0
    if a and not h then return "A" end
    if h and not a then return "H" end
    return factionOf(giver)
end

-- The dungeon a spawn list is in (its name), if it's inside one.
local function dungeonName(spawns)
    if type(spawns) ~= "table" then return nil end
    for areaID in pairs(spawns) do
        local d = dungeonOf[areaID]
        if d then return d[1] end
    end
end

local GEAR = { [2] = true, [4] = true }      -- item classes: weapon, armor
local LIMIT = { quest = 3, vendor = 3, drop = 4, object = 2 }
local WORLD_DROP = 6                          -- more droppers than this: a world drop, no single place

local function quote(s) return (string.format("%q", s):gsub("\\\n", "\\n")) end
local function q(v) return v == nil and "nil" or quote(v) end

local rows, count, placed = {}, 0, 0
local ids = {}
for id in pairs(items) do ids[#ids + 1] = id end
table.sort(ids)
for _, itemID in ipairs(ids) do
    local it = items[itemID]
    if GEAR[it[IK.class]] then
        local entries, n, seen, hasPlace = {}, {}, {}, false
        -- { kind, a, b, c } plus map = { uiMap, x, y } (0-1), and extras.
        local function add(kind, a, b, c, point, extra)
            n[kind] = (n[kind] or 0) + 1
            if n[kind] > LIMIT[kind] then return end
            local key = kind .. "|" .. tostring(a) .. "|" .. tostring(b)
            if seen[key] then return end
            seen[key] = true
            local parts = { q(kind), q(a), q(b), q(c) }
            if point then
                parts[#parts + 1] = string.format("map={%d,%.3f,%.3f}", point[1], point[2] / 100, point[3] / 100)
                if point[4] then parts[#parts + 1] = "entrance=1" end
                hasPlace = true
            end
            for k, v in pairs(extra or {}) do
                parts[#parts + 1] = k .. "=" .. (type(v) == "number" and tostring(v) or quote(v))
            end
            entries[#entries + 1] = "{" .. table.concat(parts, ",") .. "}"
        end
        for _, qid in ipairs(it[IK.questRewards] or {}) do
            local qd = quests[qid]
            if qd then
                local starts = qd[QK.startedBy]
                local giver, giverName, point
                for _, nid in ipairs(starts and starts[1] or {}) do
                    if npcs[nid] then
                        giver, giverName, point = npcs[nid], npcs[nid][NK.name], pointOf(npcs[nid][NK.spawns])
                        break
                    end
                end
                if not giverName then
                    for _, oid in ipairs(starts and starts[2] or {}) do
                        if objects[oid] then
                            giverName, point = objects[oid][OK.name], pointOf(objects[oid][OK.spawns])
                            break
                        end
                    end
                end
                local level = qd[QK.questLevel]
                add("quest", qd[QK.name], giverName, nil, point,
                    { level = (type(level) == "number" and level > 0) and level or nil,
                      faction = questFaction(qd, giver) })
            end
        end
        for _, nid in ipairs(it[IK.vendors] or {}) do
            local v = npcs[nid]
            if v then add("vendor", v[NK.name], nil, nil, pointOf(v[NK.spawns]), { faction = factionOf(v) }) end
        end
        local drops = it[IK.npcDrops] or {}
        if #drops > WORLD_DROP then
            add("drop", "World drop", nil, nil, nil)
        else
            for _, nid in ipairs(drops) do
                local m = npcs[nid]
                if m then add("drop", m[NK.name], dungeonName(m[NK.spawns]), nil, pointOf(m[NK.spawns])) end
            end
        end
        local odrops = it[IK.objectDrops] or {}
        for i, oid in ipairs(odrops) do
            local o = objects[oid]
            if o and i <= LIMIT.object then
                add("object", o[OK.name], dungeonName(o[OK.spawns]), nil, pointOf(o[OK.spawns]))
            end
        end
        if #entries > 0 then
            rows[#rows + 1] = string.format("[%d]={%s},", itemID, table.concat(entries, ","))
            count = count + 1
            if hasPlace then placed = placed + 1 end
        end
    end
end

-- Entrances by dungeon name (every entrance of it; wings that share a
-- name share their entrances, each once).
local byName, order = {}, {}
local areaIDs = {}
for areaID in pairs(dungeons) do areaIDs[#areaIDs + 1] = areaID end
table.sort(areaIDs)
for _, areaID in ipairs(areaIDs) do
    local d = dungeons[areaID]
    for _, e in ipairs(d[4] or {}) do
        local m = mapFor(e[1])
        if m then
            local point = string.format("{%d,%s,%s}", m, round(e[2]), round(e[3]))
            local entry = byName[d[1]]
            if not entry then
                entry = { seen = {}, list = {} }
                byName[d[1]] = entry
                order[#order + 1] = d[1]
            end
            if not entry.seen[point] then
                entry.seen[point] = true
                entry.list[#entry.list + 1] = point
            end
        end
    end
end
table.sort(order)
local names = {}
for _, name in ipairs(order) do
    names[#names + 1] = string.format("[%s]={%s},", quote(name), table.concat(byName[name].list, ","))
end

local f = assert(io.open(out, "w"))
f:write([[
-- Quartermaster: where gear comes from. GENERATED by tools/build_questie.lua
-- - do not edit by hand.
--
-- Data from QuestieDB (https://github.com/Questie/QuestieDB), its WoW
-- Forever tables, by the Questie team and contributors; used under the
-- GNU GPL v3 (see LICENSE). Thank you, Questie.
--
-- QuartermasterQuestie[itemID] = { entry, ... }, entries as in Sources.lua:
--   { "quest", quest, giver, nil, map=, level=, faction= }   { "vendor", npc, nil, nil, map=, faction= }
--   { "drop", creature or "World drop", dungeon, nil, map=, entrance= }   { "object", container, dungeon, nil, map= }
--   map = { uiMapID, x, y } (0-1); entrance=1: the dungeon's entrance; faction "A" or "H" (nil: both).
--   The zone is filled in from the map in game.
-- QuartermasterEntrances[instance name] = { { uiMapID, x, y }, ... } (x, y in percent)

QuartermasterQuestie = {
]])
f:write(table.concat(rows, "\n"), "\n}\n\nQuartermasterEntrances = {\n", table.concat(names, "\n"), "\n}\n")
f:close()
print(string.format("%d items with sources (%d with a place), %d dungeons and raids -> %s",
    count, placed, #names, out))
