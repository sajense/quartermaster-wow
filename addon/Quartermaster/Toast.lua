-- Quartermaster: a toast when you get a planned item.
--
-- When gear lands in your bags (looted, bought, from the mail) and one of
-- your characters has it in a plan, a toast in the game's loot-toast art
-- says so: for you ("Main Hand, planned"), or for an alt (send it on), and
-- a line in chat. Setting: Options > AddOns > Quartermaster.

local _, QM = ...
local Toast = QM:RegisterModule("Toast", {})

local SHOW = 6                       -- seconds on screen

function Toast:Build()
    if self.frame then return self.frame end
    local f = CreateFrame("Button", "QuartermasterToast", UIParent)
    f:SetSize(276, 96)
    -- Where the game's own loot toasts appear: low, above the action bars.
    f:SetPoint("BOTTOM", 0, 230)
    f:SetFrameStrata("DIALOG")
    f:Hide()
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\LootFrame\\LootToast")
    bg:SetTexCoord(0.28222656, 0.55175781, 0.578125, 0.953125)
    bg:SetAllPoints()
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(52, 52)
    f.icon:SetPoint("LEFT", 26, 0)
    -- A plain border in the item's quality colour (the toast's glow art
    -- washed the icon out white).
    f.border = f:CreateTexture(nil, "OVERLAY")
    f.border:SetTexture("Interface\\Common\\WhiteIconFrame")
    f.border:SetAllPoints(f.icon)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.title:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 10, -2)
    f.title:SetPoint("RIGHT", -18, 0)
    f.title:SetJustifyH("LEFT")
    f.name = f:CreateFontString(nil, "OVERLAY", "GameFontNormalMed3")
    f.name:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -3)
    f.name:SetPoint("RIGHT", -18, 0)
    f.name:SetJustifyH("LEFT")
    f.name:SetWordWrap(false)
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.text:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -3)
    f.text:SetPoint("RIGHT", -18, 0)
    f.text:SetJustifyH("LEFT")
    -- Click: open Quartermaster on that slot.
    f:SetScript("OnClick", function(btn)
        btn:Hide()
        if btn.key and btn.slotID then
            QM.Window:SetShown(true)
            QM.Window:ShowChar(btn.key)
            QM.Window:Select(btn.slotID)
        end
    end)
    self.frame = f
    return f
end

-- What to say about an item: nil if nobody planned it. Your own plans
-- come first; otherwise the first alt that wants it.
function Toast:Message(itemID)
    local who = QM.Wishlist:WhoWants(itemID)
    if #who == 0 then return nil end
    -- Yours only while you still needed it: not a second copy of something
    -- you already had (two of one ring planned count as two).
    local needed = 0
    for _, row in ipairs(QM.Wishlist:Rows(QM.me)) do
        if row.pick == itemID then needed = needed + 1 end
    end
    local stillNeeded = QM.Inventory:Count(QM.me, itemID) <= needed
    local mine, alt
    for _, w in ipairs(who) do
        if w.key == QM.me and not mine and (w.rank > 1 or stillNeeded) then mine = w end
        if w.key ~= QM.me and not alt then alt = w end
    end
    if not mine and not alt then return nil end
    local w = mine or alt
    local rank = w.rank == 1 and "" or (", alternative " .. (w.rank - 1))
    local text
    if mine then
        text = QM.Slots:Name(w.slotID) .. rank
        if alt then text = text .. string.format(" · Also planned by %s", QM:ColoredName(alt.key)) end
    else
        text = string.format("Planned by %s: %s%s", QM:ColoredName(w.key), QM.Slots:Name(w.slotID), rank)
    end
    return text, w
end

function Toast:Show(itemID)
    if QM.db.settings.toast == false then return end
    local text, w = self:Message(itemID)
    if not text then return end
    local f = self:Build()
    local name, link, quality = C_Item.GetItemInfo(itemID)
    f.icon:SetTexture(C_Item.GetItemIconByID(itemID))
    f.title:SetText("Planned item received")
    f.name:SetText(name or ("Item " .. itemID))
    local r, g, b = C_Item.GetItemQualityColor(quality or 1)
    f.name:SetTextColor(r or 1, g or 1, b or 1)
    f.border:SetVertexColor(r or 1, g or 1, b or 1)
    f.text:SetText(text)
    f.key, f.slotID = w.key, w.slotID
    f:Show()
    if SOUNDKIT and SOUNDKIT.UI_EPICLOOT_TOAST then PlaySound(SOUNDKIT.UI_EPICLOOT_TOAST) end
    QM:Print("%s: %s", link or QM:ItemText(itemID), text)
    self.shownAt = (self.shownAt or 0) + 1
    local mark = self.shownAt
    C_Timer.After(SHOW, function()
        if self.shownAt == mark then f:Hide() end
    end)
end

function Toast:OnLogin()
    QM:Listen("ITEM_GAINED", function(_, itemID) self:Show(itemID) end)
end
