-- Quartermaster: equipment slots and which items go in them.
--
-- The 17 gear slots, in paper-doll order. Shirt (4), tabard (19) and ammo
-- (0) are left out. Forever's character sheet keeps the Classic ranged slot
-- (18): bows, guns, crossbows, wands, thrown weapons, and the relics
-- (librams, idols, totems) of classes that can't use those.

local _, QM = ...
local Slots = QM:RegisterModule("Slots", {})

Slots.list = {
    { id = 1,  key = "Head" },
    { id = 2,  key = "Neck" },
    { id = 3,  key = "Shoulder" },
    { id = 15, key = "Back" },
    { id = 5,  key = "Chest" },
    { id = 9,  key = "Wrist" },
    { id = 10, key = "Hands" },
    { id = 6,  key = "Waist" },
    { id = 7,  key = "Legs" },
    { id = 8,  key = "Feet" },
    { id = 11, key = "Finger 1" },
    { id = 12, key = "Finger 2" },
    { id = 13, key = "Trinket 1" },
    { id = 14, key = "Trinket 2" },
    { id = 16, key = "Main Hand" },
    { id = 17, key = "Off Hand" },
    { id = 18, key = "Ranged" },
}

Slots.byID = {}
for i, s in ipairs(Slots.list) do
    s.order = i
    Slots.byID[s.id] = s
end

-- Equip location (from C_Item.GetItemInfoInstant) -> slots it can go in.
local FOR_EQUIP_LOC = {
    INVTYPE_HEAD = { 1 },
    INVTYPE_NECK = { 2 },
    INVTYPE_SHOULDER = { 3 },
    INVTYPE_CLOAK = { 15 },
    INVTYPE_CHEST = { 5 },
    INVTYPE_ROBE = { 5 },
    INVTYPE_WRIST = { 9 },
    INVTYPE_HAND = { 10 },
    INVTYPE_WAIST = { 6 },
    INVTYPE_LEGS = { 7 },
    INVTYPE_FEET = { 8 },
    INVTYPE_FINGER = { 11, 12 },
    INVTYPE_TRINKET = { 13, 14 },
    INVTYPE_WEAPON = { 16, 17 },
    INVTYPE_2HWEAPON = { 16 },
    INVTYPE_WEAPONMAINHAND = { 16 },
    INVTYPE_RANGED = { 18 },
    INVTYPE_RANGEDRIGHT = { 18 },
    INVTYPE_THROWN = { 18 },
    INVTYPE_RELIC = { 18 },
    INVTYPE_WEAPONOFFHAND = { 17 },
    INVTYPE_SHIELD = { 17 },
    INVTYPE_HOLDABLE = { 17 },
}

-- Enum.InventoryType numbers (used by the bundled item index) -> equip location.
Slots.invTypeToEquipLoc = {
    [1] = "INVTYPE_HEAD", [2] = "INVTYPE_NECK", [3] = "INVTYPE_SHOULDER",
    [5] = "INVTYPE_CHEST", [6] = "INVTYPE_WAIST", [7] = "INVTYPE_LEGS",
    [8] = "INVTYPE_FEET", [9] = "INVTYPE_WRIST", [10] = "INVTYPE_HAND",
    [11] = "INVTYPE_FINGER", [12] = "INVTYPE_TRINKET", [13] = "INVTYPE_WEAPON",
    [14] = "INVTYPE_SHIELD", [15] = "INVTYPE_RANGED", [16] = "INVTYPE_CLOAK",
    [17] = "INVTYPE_2HWEAPON", [20] = "INVTYPE_ROBE", [21] = "INVTYPE_WEAPONMAINHAND",
    [22] = "INVTYPE_WEAPONOFFHAND", [23] = "INVTYPE_HOLDABLE", [25] = "INVTYPE_THROWN",
    [26] = "INVTYPE_RANGEDRIGHT", [28] = "INVTYPE_RELIC",
}

function Slots:ForEquipLoc(equipLoc)
    return FOR_EQUIP_LOC[equipLoc or ""]
end

-- Slots an item can go in, or nil if it isn't gear.
function Slots:ForItem(itemID)
    if not itemID then return nil end
    local _, _, _, equipLoc = C_Item.GetItemInfoInstant(itemID)
    return FOR_EQUIP_LOC[equipLoc or ""]
end

-- Slot ID from a number or a name ("head", "finger 2", "ring2", "mh").
local ALIASES = {
    shoulders = 3, cloak = 15, back = 15, wrists = 9, bracers = 9, gloves = 10, hands = 10,
    belt = 6, boots = 8, ring = 11, ring1 = 11, ring2 = 12, finger1 = 11, finger2 = 12,
    trinket = 13, trinket1 = 13, trinket2 = 14, mh = 16, mainhand = 16, weapon = 16,
    oh = 17, offhand = 17, shield = 17,
    bow = 18, gun = 18, crossbow = 18, wand = 18, thrown = 18,
    relic = 18, libram = 18, idol = 18, totem = 18,
}
function Slots:Parse(text)
    if not text or text == "" then return nil end
    local n = tonumber(text)
    if n and self.byID[n] then return n end
    local key = text:lower():gsub("[%s_%-]", "")
    if ALIASES[key] then return ALIASES[key] end
    for _, s in ipairs(self.list) do
        if s.key:lower():gsub("%s", "") == key then return s.id end
    end
    return nil
end

function Slots:Name(slotID)
    local s = self.byID[slotID]
    return s and s.key or tostring(slotID)
end
