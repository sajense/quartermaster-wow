-- Quartermaster: where gear comes from, from AtlasLoot.
--
-- AtlasLoot Classic Forever is the most used loot addon for WoW Forever
-- (about 6 million downloads, kept up to date for Forever's phases). When
-- it's installed, Quartermaster asks it where items come from instead of
-- shipping a database of its own: AtlasLoot's loot modules are loaded
-- (they load on demand, as when you open AtlasLoot), and their tables are
-- read into an item -> source index once per session.
--
-- AtlasLoot's tables (AtlasLootClassic's ItemDB, GPLv2):
--   AtlasLoot.ItemDB.Storage[moduleName][contentName] = {
--     name, items = { [i] = { name = boss, [difficulty] = { { pos, itemID }, ... } } } }
-- Only read, never changed; everything is wrapped in pcall, so a change in
-- AtlasLoot can't break Quartermaster (it then just has no AtlasLoot data).

local _, QM = ...
local AL = QM:RegisterModule("AtlasLoot", {})

local function storage()
    local atlas = _G.AtlasLoot
    return atlas and type(atlas.ItemDB) == "table" and type(atlas.ItemDB.Storage) == "table"
        and atlas.ItemDB.Storage or nil
end

function AL:Installed() return storage() ~= nil end

-- What kind of source a module's tables are, by the module's name.
local function kindOf(moduleName)
    local m = moduleName:lower()
    if m:find("dungeon") or m:find("raid") then return "drop" end
    if m:find("craft") then return "crafted" end
    if m:find("faction") then return "reputation" end
    if m:find("pvp") then return "pvp" end
    return "other"
end

local function call(obj, method, ...)
    local fn = obj and obj[method]
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, obj, ...)
    if ok and type(v) == "string" then return v end
    return nil
end

-- Ask AtlasLoot to load its loot modules (out of combat, like opening it).
function AL:Load()
    local atlas = _G.AtlasLoot
    local loader = atlas and atlas.Loader
    if loader and type(loader.LoadAllModules) == "function" and not InCombatLockdown() then
        pcall(loader.LoadAllModules, loader)
    end
end

-- A recipe spell's crafted item, from AtlasLoot's profession data; an ID
-- that isn't a recipe spell is already an item.
local function craftedItem(id)
    local prof = _G.AtlasLoot and _G.AtlasLoot.Data and _G.AtlasLoot.Data.Profession
    if not (prof and prof.IsProfessionSpell and prof.GetCreatedItemID) then return nil end
    local ok, isSpell = pcall(prof.IsProfessionSpell, id)
    if not ok then return nil end
    if not isSpell then return id end
    local ok2, item = pcall(prof.GetCreatedItemID, id)
    return ok2 and item or nil
end

-- Count the tables AtlasLoot has loaded, to notice when more arrive.
local function contentCount(store)
    local n = 0
    for _, module in pairs(store) do
        if type(module) == "table" then
            for _, content in pairs(module) do
                if type(content) == "table" and type(content.items) == "table" then n = n + 1 end
            end
        end
    end
    return n
end

-- index[itemID] = { { kind, a, b }, ... } in the bundled table's shape:
--   { "drop", boss, instance, instanceMapID, uiMapID } / { "crafted", profession, category } /
--   { "reputation", faction, standing } / { "pvp", list, group } / { "other", list, group }
function AL:Index()
    local store = storage()
    if not store then return {} end
    local count = contentCount(store)
    if self.index and self.indexedCount == count then return self.index end
    local index, items = {}, 0
    for moduleName, module in pairs(store) do
        if type(module) == "table" and type(moduleName) == "string" then
            local kind = kindOf(moduleName)
            for contentName, content in pairs(module) do
                if type(content) == "table" and type(content.items) == "table" then
                    local place = call(content, "GetName", true) or content.name or tostring(contentName)
                    for i, boss in ipairs(content.items) do
                        if type(boss) == "table" and not boss.link then
                            local who = call(content, "GetNameForItemTable", i, true) or boss.name
                            for diff, list in pairs(boss) do
                                if type(diff) == "number" and type(list) == "table" then
                                    for _, e in ipairs(list) do
                                        local itemID = type(e) == "table" and e[2]
                                        -- Crafting tables list the recipe's spell, not the item:
                                        -- AtlasLoot knows the item it makes (none for enchants).
                                        if kind == "crafted" and type(itemID) == "number" then
                                            itemID = craftedItem(itemID)
                                        end
                                        if type(itemID) == "number" and itemID > 0 then
                                            local entry = { kind, who, place,
                                                kind == "drop" and tonumber(content.InstanceID) or nil,
                                                kind == "drop" and tonumber(content.MapID) or nil }
                                            if kind == "crafted" or kind == "reputation"
                                                or kind == "pvp" or kind == "other" then
                                                entry = { kind, place, who }
                                            end
                                            index[itemID] = index[itemID] or {}
                                            local dup = false
                                            for _, x in ipairs(index[itemID]) do
                                                if x[2] == entry[2] and x[3] == entry[3] then dup = true break end
                                            end
                                            if not dup then
                                                table.insert(index[itemID], entry)
                                                items = items + 1
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    self.index, self.indexedCount, self.items = index, count, items
    return index
end

-- Sources for one item, or an empty list.
function AL:Entries(itemID)
    local ok, index = pcall(self.Index, self)
    return ok and index[itemID] or {}
end

function AL:Status()
    if not self:Installed() then
        return "AtlasLoot: not installed (AtlasLoot Classic Forever adds sources for dungeon, raid and crafted gear)"
    end
    self:Entries(0)
    return string.format("AtlasLoot: %d sources from %d loot tables", self.items or 0, self.indexedCount or 0)
end

function AL:OnLogin()
    if not self:Installed() then return end
    -- After AtlasLoot has set itself up; again after combat if needed.
    C_Timer.After(3, function()
        self:Load()
        C_Timer.After(2, function() QM:Fire("SOURCES_CHANGED") end)
    end)
end
