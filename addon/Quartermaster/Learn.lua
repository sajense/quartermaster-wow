-- Quartermaster: learning where gear comes from, as you play.
--
-- WoW Forever changed loot, quest rewards and vendors, so instead of a
-- Classic table that may be wrong, the add-on writes down what the game
-- shows you: a vendor's gear when you open the vendor, a quest's reward
-- choices when you read or hand in the quest, and what you loot from a
-- creature. Kept for the account (db.found), in the same shape as the
-- bundled table, so every character's travels help the others.

local _, QM = ...
local Learn = QM:RegisterModule("Learn", {})

local function gear(itemID)
    if not itemID then return false end
    local _, _, _, equipLoc = C_Item.GetItemInfoInstant(itemID)
    return QM.Slots:ForEquipLoc(equipLoc) ~= nil
end

local function idOf(link)
    return link and tonumber(link:match("item:(%d+)"))
end

local function zone()
    local z = GetRealZoneText and GetRealZoneText()
    return z ~= "" and z or nil
end

-- Remember one source for an item: { kind, a, b, c, map = { mapID, x, y } }
-- (map: where you stood, for "Show on map"). Same source twice is kept once.
function Learn:Add(itemID, entry)
    if not gear(itemID) then return false end
    entry.map = entry.map or QM.Map:Here()
    local found = QM.db.found
    found[itemID] = found[itemID] or {}
    for _, e in ipairs(found[itemID]) do
        if e[1] == entry[1] and e[2] == entry[2] and e[3] == entry[3] then
            e.map = e.map or entry.map
            return false
        end
    end
    table.insert(found[itemID], entry)
    QM:Fire("SOURCES_CHANGED")
    return true
end

function Learn:Merchant()
    local npc = UnitName("npc")
    for i = 1, GetMerchantNumItems() or 0 do
        local itemID = GetMerchantItemID(i)
        if gear(itemID) then
            local info = C_MerchantFrame.GetItemInfo(i)
            local price = info and info.price and info.price > 0 and GetMoneyString(info.price) or nil
            self:Add(itemID, { "vendor", npc, price, zone() })
        end
    end
end

function Learn:Quest()
    local title = GetTitleText()
    if not title or title == "" then return end
    local giver = UnitName("questnpc") or UnitName("npc")
    local function each(kind, count)
        for i = 1, count or 0 do
            local itemID = idOf(GetQuestItemLink(kind, i))
            if itemID then self:Add(itemID, { "quest", title, giver, zone() }) end
        end
    end
    each("choice", GetNumQuestChoices())
    each("reward", GetNumQuestRewards())
end

function Learn:Loot()
    -- Who it came from: the dead creature you're targeting, if any.
    local from = UnitExists("target") and UnitIsDead("target") and not UnitIsPlayer("target")
        and UnitName("target") or nil
    if not from then return end
    for i = 1, GetNumLootItems() or 0 do
        local itemID = idOf(GetLootSlotLink(i))
        if itemID then self:Add(itemID, { "drop", from, zone() }) end
    end
end

function Learn:OnLoad()
    QM.db.found = QM.db.found or {}
    QM:On("MERCHANT_SHOW", function() self:Merchant() end)
    QM:On("QUEST_DETAIL", function() self:Quest() end)
    QM:On("QUEST_COMPLETE", function() self:Quest() end)
    QM:On("LOOT_OPENED", function() self:Loot() end)
end
