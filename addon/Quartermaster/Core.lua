-- Quartermaster: core setup, saved data and the event hub.

local ADDON_NAME, QM = ...
_G.Quartermaster = QM

QM.version = (C_AddOns and C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version")) or "dev"

-- Everything is saved account-wide: alts need to see each other's lists.
local DEFAULTS = {
    blocked = {},          -- last few blocked actions (see Blocked.lua)
    settings = {
        tooltip = true,    -- "Wanted by ..." lines on item tooltips
        tooltipSelf = true, -- include your own character in those lines
    },
    chars = {},            -- ["Name-Realm"] = character record, see newChar
    accountBank = {},      -- [itemID] = count, shared by all characters
    notes = {},            -- [itemID] = your own note ("Quest: ... from ...")
    drops = {},            -- [itemID] = { { instance, boss } }, learned from the Adventure Guide
}

local function copyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            copyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end
QM.copyDefaults = copyDefaults

local function newChar()
    return {
        wish = {},         -- [slotID] = { itemID, itemID, ... }; first is the BiS, rest are alternatives
        equipped = {},     -- [slotID] = itemID
        links = {},        -- [slotID] = item link (for stat comparison)
        bags = {},         -- [itemID] = { n = count, free = unbound count }
        bank = {},         -- same, as of the last bank visit
    }
end

function QM:Print(msg, ...)
    print("|cffd4a017Quartermaster|r: " .. string.format(msg, ...))
end

function QM:PlayerKey()
    local name = UnitName("player")
    local realm = GetNormalizedRealmName and GetNormalizedRealmName() or ""
    return name .. "-" .. (realm or "")
end

-- The record for a character, created on first use.
function QM:Char(key)
    key = key or self.me
    local c = self.db.chars[key]
    if not c then
        c = newChar()
        self.db.chars[key] = c
    end
    copyDefaults(newChar(), c)
    return c
end

-- Characters other than `key`, sorted by name.
function QM:OtherChars(key)
    local list = {}
    for k in pairs(self.db.chars) do
        if k ~= key then list[#list + 1] = k end
    end
    table.sort(list)
    return list
end

-- "Name" for characters on your realm, "Name-Realm" otherwise.
function QM:ShortName(key)
    local me = self.me or ""
    local myRealm = me:match("%-(.*)$")
    local name, realm = key:match("^(.-)%-(.*)$")
    if name and realm == myRealm then return name end
    return key
end

-- Simple module registry: each module may define OnLoad / OnLogin.
QM.modules = {}
QM.moduleOrder = {}
function QM:RegisterModule(name, module)
    self.modules[name] = module
    self.moduleOrder[#self.moduleOrder + 1] = name
    self[name] = module
    return module
end

local frame = CreateFrame("Frame")
QM.eventFrame = frame
QM.handlers = {}

function QM:On(event, fn)
    if not self.handlers[event] then
        self.handlers[event] = {}
        frame:RegisterEvent(event)
    end
    table.insert(self.handlers[event], fn)
end

frame:SetScript("OnEvent", function(_, event, ...)
    local list = QM.handlers[event]
    if list then
        for i = 1, #list do list[i](event, ...) end
    end
end)

-- Quartermaster's own messages (e.g. WISHLIST_CHANGED), for the window.
QM.listeners = {}
function QM:Listen(msg, fn)
    self.listeners[msg] = self.listeners[msg] or {}
    table.insert(self.listeners[msg], fn)
end
function QM:Fire(msg, ...)
    for _, fn in ipairs(self.listeners[msg] or {}) do fn(msg, ...) end
end

local function eachModule(hook)
    for _, name in ipairs(QM.moduleOrder) do
        local m = QM.modules[name]
        if m[hook] then m[hook](m) end
    end
end

QM:On("ADDON_LOADED", function(_, name)
    if name ~= ADDON_NAME then return end
    QuartermasterDB = QuartermasterDB or {}
    copyDefaults(DEFAULTS, QuartermasterDB)
    QM.db = QuartermasterDB
    eachModule("OnLoad")
end)

QM:On("PLAYER_LOGIN", function()
    QM.me = QM:PlayerKey()
    local c = QM:Char(QM.me)
    local _, classFile = UnitClass("player")
    c.class = classFile
    c.level = UnitLevel("player")
    c.faction = UnitFactionGroup("player")
    eachModule("OnLogin")
end)

QM:On("PLAYER_LEVEL_UP", function(_, level)
    if QM.me then QM:Char().level = level end
end)
