-- Quartermaster: can this character use it?
--
-- For the character you're logged in as, the game answers
-- (C_PlayerInfo.CanUseItem): weapon skills not learned yet show up too.
-- For your other characters, the class's armor and weapon types decide
-- (as in Classic; e.g. warriors use bows, guns, crossbows and thrown in
-- the ranged slot). Level is told apart: gear you're too low for is
-- usable later, not "can't use".

local _, QM = ...
local Usable = QM:RegisterModule("Usable", {})

local WEAPON, ARMOR = 2, 4                 -- Enum.ItemClass

-- Enum.ItemWeaponSubclass / Enum.ItemArmorSubclass per class.
local function set(list)
    local s = {}
    for _, v in ipairs(list) do s[v] = true end
    return s
end
Usable.CLASSES = {
    WARRIOR = { weapon = set({ 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 }), armor = set({ 1, 2, 3, 4, 6 }) },
    PALADIN = { weapon = set({ 0, 1, 4, 5, 6, 7, 8 }), armor = set({ 1, 2, 3, 4, 6, 7 }) },
    HUNTER = { weapon = set({ 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 }), armor = set({ 1, 2, 3 }) },
    ROGUE = { weapon = set({ 2, 3, 4, 7, 13, 15, 16, 18 }), armor = set({ 1, 2 }) },
    PRIEST = { weapon = set({ 4, 10, 15, 19 }), armor = set({ 1 }) },
    SHAMAN = { weapon = set({ 0, 1, 4, 5, 10, 13, 15 }), armor = set({ 1, 2, 3, 6, 9 }) },
    MAGE = { weapon = set({ 7, 10, 15, 19 }), armor = set({ 1 }) },
    WARLOCK = { weapon = set({ 7, 10, 15, 19 }), armor = set({ 1 }) },
    DRUID = { weapon = set({ 4, 5, 10, 13, 15 }), armor = set({ 1, 2, 8 }) },
}
-- Anyone: generic weapons and fishing poles; jewelry and trinkets
-- (armor "Miscellaneous"), cosmetic gear and relics.
local ANY_WEAPON = set({ 14, 20 })
local ANY_ARMOR = set({ 0, 5, 11 })

local function typeName(classID, subclassID)
    local name = C_Item.GetItemSubClassInfo and C_Item.GetItemSubClassInfo(classID, subclassID)
    return name or "this type"
end

-- ok, why. why is a short text when not ok ("Plate", "Guns: not learned").
function Usable:Check(key, itemID)
    local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(itemID)
    if classID ~= WEAPON and classID ~= ARMOR then return true end
    local c = QM.db.chars[key]
    local rules = c and self.CLASSES[c.class or ""]
    local byClass = true
    if rules then
        if classID == WEAPON then
            byClass = ANY_WEAPON[subclassID] or rules.weapon[subclassID] or false
        else
            byClass = ANY_ARMOR[subclassID] or rules.armor[subclassID] or false
        end
    end
    if not byClass then return false, typeName(classID, subclassID) end
    if key == QM.me and C_PlayerInfo and C_PlayerInfo.CanUseItem then
        if C_PlayerInfo.CanUseItem(itemID) == false and not self:TooLow(key, itemID) then
            return false, typeName(classID, subclassID) .. ": skill not learned"
        end
    end
    return true
end

-- The level the item needs, when the character is below it.
function Usable:TooLow(key, itemID)
    local reqLevel = select(5, C_Item.GetItemInfo(itemID))
    local c = QM.db.chars[key]
    if reqLevel and c and c.level and reqLevel > c.level then return reqLevel end
    return nil
end
