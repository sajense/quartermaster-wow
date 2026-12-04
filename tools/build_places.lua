#!/usr/bin/env texlua
--[[
Build addon/Quartermaster/Data/Places.lua: where gear comes from, on the map.

Input: a checkout of QuestieDB (https://github.com/Questie/QuestieDB), its
WoW Forever data:
  data/Forever/forever{Item,Npc,Object,Quest}DB.lua
  support/Forever/Zones/{dungeons,areaIdToUiMapId,subZoneToParentZone}.lua
QuestieDB's Forever data is checked against the Forever client (1.60.1);
the Questie team allows copying it under the GPLv3 (see QuestieDB's
LICENSE.md), which is why Quartermaster is GPLv3.

Output, per gear item (weapons and armor): up to three places
  { kind, uiMapID, x, y, label, faction }
  kind: "drop", "object", "vendor", "quest"; x, y in percent;
  faction: "A", "H" or nil (both); entrance places end with ", 1".
and the dungeon and raid entrances by name, for drops known from elsewhere.

Usage:
  texlua tools/build_places.lua <QuestieDB dir> [out file]
]]

local root = arg[1] or error("usage: build_places.lua <QuestieDB dir> [out]")
local out = arg[2] or "addon/Quartermaster/Data/Places.lua"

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

local GEAR = { [2] = true, [4] = true }      -- item classes: weapon, armor
local MAX_PLACES = 3
local WORLD_DROP = 6                          -- more droppers than this: a world drop, no single place

local function quote(s) return string.format("%q", s):gsub("\\\n", "\\n") end

local rows, count = {}, 0
local ids = {}
for id in pairs(items) do ids[#ids + 1] = id end
table.sort(ids)
for _, itemID in ipairs(ids) do
    local it = items[itemID]
    if GEAR[it[IK.class]] then
        local places, seen = {}, {}
        local function add(kind, point, label, faction)
            if not point or #places >= MAX_PLACES then return end
            local key = point[1] .. ":" .. point[2] .. ":" .. point[3]
            if seen[key] then return end
            seen[key] = true
            places[#places + 1] = string.format("{%q,%d,%s,%s,%s,%s%s}", kind, point[1], point[2], point[3],
                quote(label), faction and string.format("%q", faction) or "nil", point[4] and ",1" or "")
        end
        for _, qid in ipairs(it[IK.questRewards] or {}) do
            local q = quests[qid]
            local starts = q and q[QK.startedBy]
            for _, nid in ipairs(starts and starts[1] or {}) do
                local n = npcs[nid]
                if n then add("quest", pointOf(n[NK.spawns]), q[QK.name] .. " (" .. n[NK.name] .. ")", factionOf(n)) end
            end
            for _, oid in ipairs(starts and starts[2] or {}) do
                local o = objects[oid]
                if o then add("quest", pointOf(o[OK.spawns]), q[QK.name] .. " (" .. o[OK.name] .. ")") end
            end
        end
        for _, nid in ipairs(it[IK.vendors] or {}) do
            local n = npcs[nid]
            if n then add("vendor", pointOf(n[NK.spawns]), n[NK.name], factionOf(n)) end
        end
        local drops = it[IK.npcDrops] or {}
        if #drops <= WORLD_DROP then
            for _, nid in ipairs(drops) do
                local n = npcs[nid]
                if n then add("drop", pointOf(n[NK.spawns]), n[NK.name]) end
            end
        end
        local odrops = it[IK.objectDrops] or {}
        if #odrops <= WORLD_DROP then
            for _, oid in ipairs(odrops) do
                local o = objects[oid]
                if o then add("object", pointOf(o[OK.spawns]), o[OK.name]) end
            end
        end
        if #places > 0 then
            rows[#rows + 1] = string.format("[%d]={%s},", itemID, table.concat(places, ","))
            count = count + 1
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
-- Quartermaster: where gear comes from, on the map. GENERATED by
-- tools/build_places.lua - do not edit by hand.
--
-- Data from QuestieDB (https://github.com/Questie/QuestieDB), its WoW
-- Forever tables, by the Questie team and contributors; used under the
-- GNU GPL v3 (see LICENSE). Thank you, Questie.
--
-- QuartermasterPlaces[itemID] = { { kind, uiMapID, x, y, label, faction[, entrance] }, ... }
--   x, y in percent; faction "A", "H" or nil; entrance 1: a dungeon's entrance.
-- QuartermasterEntrances[instance name] = { { uiMapID, x, y }, ... }

QuartermasterPlaces = {
]])
f:write(table.concat(rows, "\n"), "\n}\n\nQuartermasterEntrances = {\n", table.concat(names, "\n"), "\n}\n")
f:close()
print(string.format("%d items with places, %d dungeons and raids -> %s", count, #names, out))
