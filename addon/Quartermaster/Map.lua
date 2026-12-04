-- Quartermaster: sources on the map.
--
-- Where a source is on the map, from the game itself:
--   dungeon and raid drops: the instance's entrance, from the game's map
--     data (C_EncounterJournal.GetDungeonEntrancesForMap on each
--     continent), matched by name
--   vendors, quest givers and creatures seen in game: where you stood when
--     you saw them (Learn.lua stores it with the source)
-- "Show on map" sets the game's own map pin (user waypoint) and tracks it
-- so the game shows the way, then opens the world map there, like other
-- add-ons do. Not in gamepad mode: there an add-on opening the map gets
-- the game's own map actions blocked ("Quartermaster has been blocked
-- from an action only available to the Blizzard UI"), so you open it.

local _, QM = ...
local Map = QM:RegisterModule("Map", {})

local CONTINENT, ZONE = 2, 3             -- Enum.UIMapType

local function norm(name)
    return name and name:lower():gsub("^the ", ""):gsub("[^%w]", "") or nil
end

-- Where the player stands: { mapID, x, y } or nil (e.g. inside instances).
function Map:Here()
    if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
    local ok, mapID = pcall(C_Map.GetBestMapForUnit, "player")
    if not ok or not mapID then return nil end
    local ok2, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
    if not ok2 or not pos then return nil end
    local x, y = pos:GetXY()
    if not x or (x == 0 and y == 0) then return nil end
    return { mapID, math.floor(x * 10000) / 10000, math.floor(y * 10000) / 10000 }
end

-- The zone and continent maps to look on: the world map's children, or,
-- when that gives none, every map ID the game knows (once).
local MAX_MAP = 5000
local function mapsToSearch()
    local maps = {}
    local world = C_Map.GetFallbackWorldMapID and C_Map.GetFallbackWorldMapID()
    if C_Map.GetMapChildrenInfo then
        for _, kind in ipairs({ ZONE, CONTINENT }) do         -- zones first: closer maps
            local ok, list = pcall(C_Map.GetMapChildrenInfo, world or 947, kind, true)
            for _, info in ipairs(ok and list or {}) do maps[#maps + 1] = info.mapID end
        end
    end
    if #maps == 0 and C_Map.GetMapInfo then
        for _, kind in ipairs({ ZONE, CONTINENT }) do
            for id = 1, MAX_MAP do
                local ok, info = pcall(C_Map.GetMapInfo, id)
                if ok and info and info.mapType == kind then maps[#maps + 1] = id end
            end
        end
    end
    return maps
end

-- Every dungeon and raid entrance the game marks on its continent and zone
-- maps: by name, by the instance's map ID and by its Adventure Guide ID,
-- so names that differ still match. Kept for the session once some are
-- found; looked for again a minute later when none were.
function Map:Entrances()
    local known = self.entrances
    if known and (known.count > 0 or GetTime() - known.at < 60) then return known end
    local byName, byMap, byJournal, count = {}, {}, {}, 0
    if C_Map and C_EncounterJournal and C_EncounterJournal.GetDungeonEntrancesForMap then
        for _, mapID in ipairs(mapsToSearch()) do
            local ok, list = pcall(C_EncounterJournal.GetDungeonEntrancesForMap, mapID)
            for _, e in ipairs(ok and list or {}) do
                local x, y = e.position:GetXY()
                local at = { mapID, x, y, e.name }
                local key = norm(e.name)
                if key and not byName[key] then
                    byName[key] = at
                    count = count + 1
                end
                if e.journalInstanceID and not byJournal[e.journalInstanceID] then
                    byJournal[e.journalInstanceID] = at
                end
                if e.journalInstanceID and EJ_GetInstanceInfo then
                    local ok2, instanceMap = pcall(function()
                        return select(10, EJ_GetInstanceInfo(e.journalInstanceID))
                    end)
                    if ok2 and instanceMap and not byMap[instanceMap] then byMap[instanceMap] = at end
                end
            end
        end
    end
    self.entrances = { byName = byName, byMap = byMap, byJournal = byJournal, count = count, at = GetTime() }
    return self.entrances
end

-- The Adventure Guide's instances by name: { [norm name] = journalInstanceID },
-- read once (tier by tier, putting the guide's tier back), not while the
-- guide is open.
function Map:JournalIDs()
    if self.journalIDs then return self.journalIDs end
    if not (EJ_GetNumTiers and EJ_SelectTier and EJ_GetInstanceByIndex) or QM.Journal:GuideOpen() then return {} end
    local ids = {}
    local tier = EJ_GetCurrentTier and EJ_GetCurrentTier()
    pcall(function()
        for t = 1, EJ_GetNumTiers() or 0 do
            EJ_SelectTier(t)
            for _, raid in ipairs({ false, true }) do
                local i = 1
                while true do
                    local id, name = EJ_GetInstanceByIndex(i, raid)
                    if not id then break end
                    if name and not ids[norm(name)] then ids[norm(name)] = id end
                    i = i + 1
                end
            end
        end
    end)
    if tier and tier > 0 then pcall(EJ_SelectTier, tier) end
    self.journalIDs = ids
    return ids
end

local function journalID(name)
    if not name then return nil end
    local ids = Map:JournalIDs()
    return ids[norm(name)] or ids[norm(name:match("^(.-) %- ") or "")] or ids[norm(name:match("^(.-): ") or "")]
        or ids[norm(name:match("^(.-) %(") or "")]
end

-- The zone a map is in: the map and its parents up to a zone.
-- mapID, zone name.
local function zoneFrom(mapID)
    if not (C_Map and C_Map.GetMapInfo) then return nil end
    for _ = 1, 6 do
        if not mapID or mapID == 0 then return nil end
        local okInfo, info = pcall(C_Map.GetMapInfo, mapID)
        if not okInfo or not info then return nil end
        if info.mapType == ZONE then return mapID, info.name end
        if info.mapType and info.mapType < ZONE then return nil end   -- above zones: no single zone
        mapID = info.parentMapID
    end
end

-- The game's dungeon maps by name: { [norm name] = uiMapID }, read once from
-- every map ID the game knows (the map's own data, no other source).
local DUNGEON = 4                        -- Enum.UIMapType.Dungeon
function Map:DungeonMaps()
    if self.dungeonMaps then return self.dungeonMaps end
    local byName, count = {}, 0
    if C_Map and C_Map.GetMapInfo then
        for id = 1, MAX_MAP do
            local ok, info = pcall(C_Map.GetMapInfo, id)
            if ok and info and info.mapType == DUNGEON and info.name then
                local key = norm(info.name)
                -- Several floors share a name: the first one that's in a zone.
                if key and not byName[key] and zoneFrom(id) then
                    byName[key] = id
                    count = count + 1
                end
            end
        end
    end
    self.dungeonMaps = { byName = byName, count = count }
    return self.dungeonMaps
end

local function dungeonMap(name)
    if not name then return nil end
    local byName = Map:DungeonMaps().byName
    return byName[norm(name)] or byName[norm(name:match("^(.-) %- ") or "")]
        or byName[norm(name:match("^(.-): ") or "")] or byName[norm(name:match("^(.-) %(") or "")]
end

-- The zone an instance is in, from the Adventure Guide's instance map.
local function zoneOf(id)
    local ok, areaMap = pcall(function() return select(7, EJ_GetInstanceInfo(id)) end)
    return zoneFrom(ok and areaMap or nil)
end

-- On a zone map: the link to the instance's map (the game's map links), or
-- a point of interest of that name. x, y or nil.
local function markOnZone(zone, uiMap, name)
    if C_Map.GetMapLinksForMap and uiMap then
        local ok, links = pcall(C_Map.GetMapLinksForMap, zone)
        for _, l in ipairs(ok and links or {}) do
            if l.linkedUiMapID == uiMap then return l.position:GetXY() end
        end
    end
    if C_AreaPoiInfo and C_AreaPoiInfo.GetAreaPOIForMap and C_AreaPoiInfo.GetAreaPOIInfo and name then
        local ok, ids = pcall(C_AreaPoiInfo.GetAreaPOIForMap, zone)
        for _, id in ipairs(ok and ids or {}) do
            local okInfo, info = pcall(C_AreaPoiInfo.GetAreaPOIInfo, zone, id)
            if okInfo and info and info.name and norm(info.name) == norm(name) then return info.position:GetXY() end
        end
    end
end

-- A drop's place: the entrance (from the game's map data), else the zone
-- the instance is in (no pin; the map opens there). The zone comes from the
-- Adventure Guide, or from the instance's own map (AtlasLoot's map ID)
-- and the game's map parents.
function Map:DropPlace(instance, instanceMap, uiMap)
    local at = self:Entrance(instance, instanceMap)
    if at then return { at[1], at[2], at[3], instance .. " (entrance)" } end
    at = self:BundledEntrance(instance)
    if at then return { at[1], at[2] / 100, at[3] / 100, instance .. " (entrance)" } end
    local id = journalID(instance)
    at = id and self:Entrances().byJournal[id]
    if at then return { at[1], at[2], at[3], instance .. " (entrance)" } end
    local zone, zoneName
    if id then zone, zoneName = zoneOf(id) end
    -- The game's own dungeon map of that name; AtlasLoot's map ID only when
    -- it names the same place in this client (its IDs are Classic Era's).
    local own = dungeonMap(instance)
    if own then
        uiMap = own
    elseif uiMap then
        local ok, info = pcall(C_Map.GetMapInfo, uiMap)
        if not (ok and info and info.name and norm(info.name) == norm(instance)) then uiMap = nil end
    end
    if not zone and uiMap then zone, zoneName = zoneFrom(uiMap) end
    if zone then
        local x, y = markOnZone(zone, uiMap, instance)
        if x then return { zone, x, y, instance .. " (entrance)" } end
        -- The zone's own entrances, asked directly.
        if id and C_EncounterJournal and C_EncounterJournal.GetDungeonEntrancesForMap then
            local ok, list = pcall(C_EncounterJournal.GetDungeonEntrancesForMap, zone)
            for _, e in ipairs(ok and list or {}) do
                if e.journalInstanceID == id then
                    local ex, ey = e.position:GetXY()
                    return { zone, ex, ey, instance .. " (entrance)" }
                end
            end
        end
        return { zone, nil, nil, instance .. ", " .. (zoneName or "?"), zoneOnly = zoneName or "?" }
    end
end

-- An instance's entrance: by its map ID, else by name (also without a
-- wing: "Scarlet Monastery - Library" finds "Scarlet Monastery").
function Map:Entrance(name, instanceMap)
    local e = self:Entrances()
    if instanceMap and e.byMap[instanceMap] then return e.byMap[instanceMap] end
    if not name then return nil end
    return e.byName[norm(name)] or e.byName[norm(name:match("^(.-) %- ") or "")]
        or e.byName[norm(name:match("^(.-): ") or "")]
end

-- The first source of an item that has a place on the map:
-- { mapID, x, y, title } or nil.
-- Where an item comes from in the bundled data (Data/Places.lua, from
-- QuestieDB's Forever tables): your faction's place first.
local KIND = { drop = "Drop", object = "Found in", vendor = "Vendor", quest = "Quest" }
function Map:Bundled(itemID)
    local list = _G.QuartermasterPlaces and _G.QuartermasterPlaces[itemID]
    if not list then return nil end
    local mine = UnitFactionGroup and UnitFactionGroup("player")
    mine = mine == "Horde" and "H" or mine == "Alliance" and "A" or nil
    local pick
    for _, p in ipairs(list) do
        if p[6] == nil or p[6] == mine then pick = p break end
    end
    pick = pick or list[1]
    local title = (KIND[pick[1]] or "Source") .. ": " .. pick[5] .. (pick[7] and " (dungeon entrance)" or "")
    return { pick[2], pick[3] / 100, pick[4] / 100, title }
end

-- The first place on the map for an item: where you saw its source in game,
-- then the bundled places, then a dungeon drop's entrance or zone.
function Map:For(itemID)
    local entries = QM.Sources:Entries(itemID)
    for _, e in ipairs(entries) do
        if e.map then
            return { e.map[1], e.map[2], e.map[3], QM.Sources:Text(e) }
        end
    end
    local bundled = self:Bundled(itemID)
    if bundled then return bundled end
    for _, e in ipairs(entries) do
        if e[1] == "drop" and e[3] then
            local place = self:DropPlace(e[3], e[4], e[5])
            if place then return place end
        end
    end
    return nil
end

-- A dungeon's entrance from the bundled data, by name (also without "The"
-- or a wing).
function Map:BundledEntrance(name)
    local all = _G.QuartermasterEntrances
    if not (all and name) then return nil end
    if not self.entranceNames then
        self.entranceNames = {}
        for n, list in pairs(all) do self.entranceNames[norm(n)] = list[1] end
    end
    local byName = self.entranceNames
    return byName[norm(name)] or byName[norm(name:match("^(.-) %- ") or "")]
        or byName[norm(name:match("^(.-): ") or "")] or byName[norm(name:match("^(.-) %(") or "")]
end

local function gamepad()
    return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() or false
end

-- Pin it on the map, track it, open the map (mouse and keyboard only).
-- Returns ok, opened (or false, why).
function Map:Show(place)
    if not place then return false, "no place on the map known for this source" end
    local mapID, x, y = place[1], place[2], place[3]
    -- Only the zone is known: open its map (no pin to place).
    if place.zoneOnly then
        if OpenWorldMap and not gamepad() and not InCombatLockdown() then
            OpenWorldMap(mapID)
            return true, true
        end
        return false, "the entrance isn't marked on the game's maps; it's in " .. place.zoneOnly
    end
    if not (C_Map and C_Map.SetUserWaypoint and UiMapPoint) then return false, "this client has no map pins" end
    if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(mapID) then
        return false, "the game doesn't allow a map pin there"
    end
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(mapID, x, y))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
    if OpenWorldMap and not gamepad() and not InCombatLockdown() then
        OpenWorldMap(mapID)
        return true, true
    end
    return true, false
end
