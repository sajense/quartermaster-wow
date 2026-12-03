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

local CONTINENT = 2                      -- Enum.UIMapType.Continent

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

-- Every dungeon and raid entrance the game marks, by name, once per session.
function Map:Entrances()
    if self.entrances then return self.entrances end
    local out = {}
    if C_Map and C_Map.GetMapChildrenInfo and C_EncounterJournal and C_EncounterJournal.GetDungeonEntrancesForMap then
        local world = C_Map.GetFallbackWorldMapID and C_Map.GetFallbackWorldMapID()
        local ok, continents = pcall(C_Map.GetMapChildrenInfo, world or 947, CONTINENT, true)
        for _, info in ipairs(ok and continents or {}) do
            local ok2, list = pcall(C_EncounterJournal.GetDungeonEntrancesForMap, info.mapID)
            for _, e in ipairs(ok2 and list or {}) do
                local x, y = e.position:GetXY()
                out[norm(e.name)] = { info.mapID, x, y, e.name }
            end
        end
    end
    self.entrances = out
    return out
end

-- The first source of an item that has a place on the map:
-- { mapID, x, y, title } or nil.
function Map:For(itemID)
    for _, e in ipairs(QM.Sources:Entries(itemID)) do
        if e.map then
            return { e.map[1], e.map[2], e.map[3], QM.Sources:Text(e) }
        end
        if e[1] == "drop" and e[3] then
            local at = self:Entrances()[norm(e[3])]
            if at then return { at[1], at[2], at[3], e[3] .. " (entrance)" } end
        end
    end
    return nil
end

local function gamepad()
    return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() or false
end

-- Pin it on the map, track it, open the map (mouse and keyboard only).
-- Returns ok, opened (or false, why).
function Map:Show(place)
    if not place then return false, "no place on the map known for this source" end
    local mapID, x, y = place[1], place[2], place[3]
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
