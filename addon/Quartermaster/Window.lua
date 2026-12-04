-- Quartermaster: the planning window.
--
--   +--------------------------------------------------------------------+
--   | [Huntress v] [Pre-raid v]            | Slot: search, planned item |
--   | 2 of 13 planned items owned · 15%    |   + alternatives, where to |
--   | [====                          ]     |   get it, stat change, set,|
--   | [Head]                    [Hands]    |   note / enchant           |
--   | [Neck]     .--------.     [Waist]    | Stats: now vs plan, focus  |
--   | [Shoulder] | model  |     [Legs]     |   stats, item sets         |
--   | [Back]     | in the |     [Feet]     | Farm: what's left, by      |
--   | [Chest]    | plan's |     [Finger 1] |   dungeon / quest / vendor |
--   | [Wrist]    |  gear  |     [Finger 2] | Alts: BoE gear between     |
--   |            '--------'     [Trinket 1]|   your characters          |
--   |      [Plan] [Worn]        [Trinket 2]|                            |
--   |        [Main] [Off] [Ranged]         |                            |
--   +--------------------------------------------------------------------+
--     [Slot] [Stats] [Farm] [Alts]
--
-- Planning is the point: pick a character and one of its plans, choose the
-- gear you plan for each slot (and alternatives), and see at once what the
-- plan does to your stats and where every missing piece comes from. The
-- slots sit around the character like the game's character page, and the
-- model wears the plan. Plans can start empty, from what you wear now, or
-- as a copy to try changes on.
--
-- Natural look: Blizzard's window, tabs, buttons and list highlight; item
-- icons in the action-bar icon frame, and the action bar's border art
-- around the slot columns. Handed to Forever's gamepad navigation like
-- DeckHand's window; menus are Choice.lua lists (Blizzard's menus get
-- blocked when add-ons open them in gamepad mode).

local _, QM = ...
local W = QM:RegisterModule("Window", {})

local WIDTH, HEIGHT = 928, 560
local LEFT_X = 22
local DOLL_W = 388           -- the character page: slots around the model
local ICON, ICON_STEP = 40, 45
local INSET = 11             -- slots sit this far inside the character page's frame
local ENCHANT = 26           -- the round enchant sockets, on the outer edge of the gear slots
local SIDE = INSET + ENCHANT / 2 + 2             -- side columns: room for the half that sticks out
-- The window's grey top bar (y -22 to -60) holds the character and plan
-- buttons and the search box; everything else sits in the main box below it.
local TOP_BAR_Y = -31        -- buttons and boxes in the top bar
local MAIN_Y = -66           -- first line inside the main box
local LIST_Y = MAIN_Y - 18   -- lists start under their heading
local SLOTS_Y = -102
local RIGHT_X = LEFT_X + DOLL_W + 26
local RIGHT_W = WIDTH - RIGHT_X - 18
local ROW_H = 36
local MAX_ROWS = 11          -- rows in the pool (search, Gear, Farm, Alts)
local SLOT_ROWS = 5          -- the slot's own items (where-to-get-it and the note take the rest)

W.TABS = { "Gear", "Slot", "Stats", "Farm", "Alts" }
local TAB_GEAR, TAB_SLOT, TAB_STATS, TAB_FARM = 1, 2, 3, 4   -- 5: Alts
W.TAB_GEAR, W.TAB_SLOT, W.TAB_STATS, W.TAB_FARM, W.TAB_ALTS = 1, 2, 3, 4, 5

-- Character page order: left column, right column, weapons underneath.
W.COLUMNS = {
    { 1, 2, 3, 15, 5, 9 },
    { 10, 6, 7, 8, 11, 12, 13, 14 },
    { 16, 17, 18 },
}

-- Empty-slot art, from the game's own paper doll.
local SLOT_NAMES = {
    [1] = "HeadSlot", [2] = "NeckSlot", [3] = "ShoulderSlot", [15] = "BackSlot", [5] = "ChestSlot",
    [9] = "WristSlot", [10] = "HandsSlot", [6] = "WaistSlot", [7] = "LegsSlot", [8] = "FeetSlot",
    [11] = "Finger0Slot", [12] = "Finger1Slot", [13] = "Trinket0Slot", [14] = "Trinket1Slot",
    [16] = "MainHandSlot", [17] = "SecondaryHandSlot", [18] = "RangedSlot",
}

local GOLD = "|cffffd100"
-- A global string of the game's (GlobalStrings), with a fallback.
local function gs(name, fallback)
    local v = _G[name]
    return type(v) == "string" and v or fallback
end
local OWNED = { equipped = true, bags = true, bank = true }

local function emptyIcon(slotID)
    local ok, _, texture = pcall(GetInventorySlotInfo, SLOT_NAMES[slotID])
    return ok and texture or "Interface\\PaperDoll\\UI-Backpack-EmptySlot"
end

-- Name, quality, icon and link for an item, loaded or not. Items nobody
-- has discovered yet in Forever have no name until the game learns it;
-- GET_ITEM_INFO_RECEIVED redraws then.
function W:ItemInfo(itemID)
    local name, link, quality = C_Item.GetItemInfo(itemID)
    if not name then
        local e = QM.Search:Entry(itemID)
        name, quality = e and e.name, e and e.quality
    end
    return name or ("Item " .. itemID), quality or 1, C_Item.GetItemIconByID(itemID), link
end

local function qualityColor(quality)
    local r, g, b = C_Item.GetItemQualityColor(quality or 1)
    return r or 1, g or 1, b or 1
end

-- --------------------------------------------------------------------------
-- Building blocks
-- --------------------------------------------------------------------------

-- An icon in the action bar's frame: masked icon, IconFrame art on top.
local function actionIcon(parent, size)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetSize(size, size)
    local mask = parent:CreateMaskTexture()
    mask:SetAtlas("UI-HUD-ActionBar-IconFrame-Mask")
    mask:SetAllPoints(icon)
    icon:AddMaskTexture(mask)
    local frame = parent:CreateTexture(nil, "OVERLAY")
    frame:SetAtlas("UI-HUD-ActionBar-IconFrame")
    frame:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, 0)
    frame:SetSize(size * 46 / 45, size)
    return icon, frame
end

-- A list button: action-bar icon, name, a second line, list highlight.
local function newItemButton(parent, name, width, height)
    local b = CreateFrame("Button", name, parent)
    b:SetSize(width, height)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.icon, b.iconFrame = actionIcon(b, height - 6)
    b.icon:SetPoint("LEFT", 3, 0)
    b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 7, -2)
    b.name:SetPoint("RIGHT", -4, 0)
    b.name:SetJustifyH("LEFT")
    b.name:SetWordWrap(false)
    b.sub = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    b.sub:SetPoint("BOTTOMLEFT", b.icon, "BOTTOMRIGHT", 7, 2)
    b.sub:SetPoint("RIGHT", -4, 0)
    b.sub:SetJustifyH("LEFT")
    b.sub:SetWordWrap(false)
    -- Done (planned and owned): the name struck through, like a ticked-off line.
    b.strike = b:CreateTexture(nil, "OVERLAY")
    b.strike:SetColorTexture(0.75, 0.75, 0.75, 0.9)
    b.strike:SetHeight(1)
    b.strike:SetPoint("LEFT", b.name, "LEFT", 0, -1)
    b.strike:Hide()
    b.selected = b:CreateTexture(nil, "BACKGROUND")
    b.selected:SetAllPoints()
    b.selected:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    b.selected:SetBlendMode("ADD")
    b.selected:SetAlpha(0.6)
    b.selected:Hide()
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    b:SetScript("OnLeave", function() W:HideTips() end)
    return b
end

local function showItem(b, itemID)
    local name, quality, icon = W:ItemInfo(itemID)
    b.icon:SetTexture(icon)
    b.icon:SetDesaturated(false)
    b.icon:Show()
    b.iconFrame:Show()
    b.name:SetText(name)
    b.name:SetTextColor(qualityColor(quality))
end

-- A group title row in a list (Farm tab): no icon, gold text.
local function showHeader(b, title, sub)
    b.icon:Hide()
    b.iconFrame:Hide()
    b.name:SetText(title)
    b.name:SetTextColor(1, 0.82, 0)
    b.sub:SetText(sub or "")
end

-- Size a button to its text, within limits: long text is cut with "...".
local function fitButton(b, minW, maxW)
    local fs = b.GetFontString and b:GetFontString()
    if not fs then return end
    fs:SetWidth(0)
    local w = (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth() or 0
    w = math.max(minW, math.min(maxW, math.ceil(w) + 28))
    b:SetWidth(w)
    fs:SetWidth(w - 16)
end

local function button(parent, name, text, width, onClick)
    local b = CreateFrame("Button", name, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    -- Long text is cut with "..." inside the button, never drawn past it.
    local fs = b.GetFontString and b:GetFontString()
    if fs then
        fs:SetWidth(width - 16)
        fs:SetWordWrap(false)
    end
    if onClick then b:SetScript("OnClick", onClick) end
    return b
end

-- --------------------------------------------------------------------------
-- Tooltips
-- --------------------------------------------------------------------------

-- The item tooltip, then where to get it, what it changes for the
-- character shown, the slot's note, and a hint.
-- Our own tooltip: the game's item comparison tooltips would compare with
-- the logged-in character (wrong for alts) and pile up on dual-wielders;
-- the "vs" lines here compare with the character shown.
function W:Tip()
    if not self.tip then
        self.tip = CreateFrame("GameTooltip", "QuartermasterTooltip", UIParent, "GameTooltipTemplate")
    end
    return self.tip
end

function W:ItemTooltip(owner, itemID, hint, slotID)
    local tip = self:Tip()
    tip:SetOwner(owner, "ANCHOR_RIGHT")
    -- The character's own copy when it has one (random suffix stats).
    local own = QM.Stats:LinkFor(itemID, self.key, slotID)
    if own:find("|H", 1, true) then tip:SetHyperlink(own) else tip:SetItemByID(itemID) end
    local usable, why = QM.Usable:Check(self.key, itemID)
    if not usable then tip:AddLine(QM:ShortName(self.key) .. " cannot use this item: " .. why, 1, 0.25, 0.25, true) end
    for _, l in ipairs(QM.Sources:Get(itemID, self.key)) do
        tip:AddLine(l.text, 0.6, 0.8, 1, true)
    end
    for _, c in ipairs(QM.Compare:ForChar(self.key, own)) do
        if #c.delta > 0 then
            tip:AddLine("vs " .. QM.Slots:Name(c.slotID) .. ": " .. QM.Compare:Format(c.delta, 5), 1, 1, 1, true)
        end
    end
    local note = slotID and QM.Plans:Note(self.key, slotID)
    if note then tip:AddLine("Note: " .. note, 1, 0.82, 0, true) end
    if hint then tip:AddLine(hint, 0.5, 0.5, 0.5, true) end
    tip:Show()
end

function W:HideTips()
    GameTooltip:Hide()
    if self.tip then self.tip:Hide() end
end

local function textTooltip(owner, title, text)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(title)
    if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
    GameTooltip:Show()
end

-- --------------------------------------------------------------------------
-- Slots (left)
-- --------------------------------------------------------------------------

local function cursorItem()
    local kind, itemID = GetCursorInfo()
    if kind == "item" then return itemID end
    return nil
end

function W:DropOnSlot(slotID)
    local itemID = cursorItem()
    if not itemID then return false end
    ClearCursor()
    local slot, why = QM.Wishlist:Add(self.key, itemID, slotID)
    if not slot then
        -- Dropped on the wrong slot: put it where it goes instead.
        slot, why = QM.Wishlist:Add(self.key, itemID)
    end
    if slot then
        self.slotID = slot
        self:Refresh()
    else
        QM:Print("can't add %s: %s", QM:ItemText(itemID), why)
    end
    return true
end

-- Where each slot sits on the character page: left column, right column,
-- weapons centred underneath. The left column has fewer slots (no shirt
-- or tabard), spread over the same height.
function W:SlotPoint(col, row)
    local rightRows = #self.COLUMNS[2]
    if col == 1 then
        -- Same spacing as the right column, from the top, like the game's page.
        return LEFT_X + SIDE, SLOTS_Y - (row - 1) * ICON_STEP
    elseif col == 2 then
        return LEFT_X + DOLL_W - ICON - SIDE, SLOTS_Y - (row - 1) * ICON_STEP
    end
    local n = #self.COLUMNS[3]
    local x0 = LEFT_X + (DOLL_W - n * ICON - (n - 1) * 10) / 2
    return x0 + (row - 1) * (ICON + 10), SLOTS_Y - rightRows * ICON_STEP - 10
end

-- The slot buttons are the game's own item buttons with the character
-- page's gear-slot frame (UI-Character-Info-GearSlot) and quality border,
-- so they look like the character page's slots.
function W:BuildSlots(f)
    f.slots = {}
    local panel = CreateFrame("Frame", nil, f)
    panel:SetPoint("TOPLEFT", LEFT_X - 10, SLOTS_Y + 12)
    panel:SetSize(DOLL_W + 20, #self.COLUMNS[2] * ICON_STEP + ICON + 30)
    panel.border = panel:CreateTexture(nil, "BACKGROUND", nil, -3)
    panel.border:SetAtlas("UI-HUD-ActionBar-Frame")
    panel.border:SetAllPoints()
    f.doll = panel
    for col, ids in ipairs(self.COLUMNS) do
        for row, slotID in ipairs(ids) do
            local b = CreateFrame("ItemButton", "QuartermasterSlot" .. slotID, f)
            b:SetSize(ICON, ICON)
            b:SetPoint("TOPLEFT", self:SlotPoint(col, row))
            b:SetFrameLevel(f.doll:GetFrameLevel() + 20)    -- above the model
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            b.slotFrame = b:CreateTexture(nil, "BACKGROUND", nil, -1)
            b.slotFrame:SetAtlas("UI-Character-Info-GearSlot", true)
            b.slotFrame:SetPoint("CENTER")
            -- Selected slot: a gold glow, like a checked button.
            b.selected = b:CreateTexture(nil, "OVERLAY", nil, 2)
            b.selected:SetTexture("Interface\\Buttons\\CheckButtonHilight")
            b.selected:SetBlendMode("ADD")
            b.selected:SetAllPoints()
            b.selected:Hide()
            b.owned = b:CreateTexture(nil, "OVERLAY", nil, 3)
            b.owned:SetAtlas("UI-Character-Info-Icon-Tick", true)
            b.owned:SetPoint("BOTTOMRIGHT", 2, -2)
            b.owned:Hide()
            b.badge = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
            b.badge:SetPoint("TOPRIGHT", -2, -2)
            b.slotID = slotID
            b:SetScript("OnClick", function(btn)
                if W:DropOnSlot(btn.slotID) then return end
                W:Select(btn.slotID)
            end)
            b:SetScript("OnReceiveDrag", function(btn) W:DropOnSlot(btn.slotID) end)
            b:SetScript("OnEnter", function(btn) W:SlotTooltip(btn) end)
            b:SetScript("OnLeave", function() W:HideTips() end)
            f.slots[slotID] = b
            if QM.Enchants.SLOTS[slotID] then self:BuildEnchant(f, b, col) end
        end
    end
    self:BuildModel(f)
end

-- A round enchant socket on the outer edge of each enchantable gear slot,
-- in the game's round button art (gold ring, round icon): the planned
-- enchant (or what's on the gear now), click to choose.
-- The ring and its parts in the proportions of the game's 31-pixel round
-- buttons (as on the minimap): ring 50 at the corner, icon 17 at 7,-6.
local RING = "Interface\\Minimap\\MiniMap-TrackingBorder"
local function px(n) return ENCHANT * n / 31 end
function W:BuildEnchant(f, slot, col)
    local e = CreateFrame("Button", "QuartermasterEnchant" .. slot.slotID, f)
    e:SetSize(ENCHANT, ENCHANT)
    e:SetFrameLevel(slot:GetFrameLevel() + 5)          -- over the slot's frame
    if col == 1 then
        e:SetPoint("CENTER", slot, "LEFT", -1, 0)       -- outer edge
    elseif col == 2 then
        e:SetPoint("CENTER", slot, "RIGHT", 1, 0)
    else
        e:SetPoint("CENTER", slot, "TOP", 0, 1)           -- above the weapons (below is the frame)
    end
    e.back = e:CreateTexture(nil, "BACKGROUND")
    e.back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    e.back:SetVertexColor(0, 0, 0, 0.8)
    e.back:SetPoint("TOPLEFT", px(6), -px(5))
    e.back:SetSize(px(20), px(20))
    e.icon = e:CreateTexture(nil, "ARTWORK")
    e.icon:SetPoint("TOPLEFT", px(7), -px(6))
    e.icon:SetSize(px(17), px(17))
    e.icon:SetMask("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    e.border = e:CreateTexture(nil, "OVERLAY")
    e.border:SetTexture(RING)
    e.border:SetSize(px(50), px(50))
    e.border:SetPoint("TOPLEFT")
    e:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
    e.slotID = slot.slotID
    e:SetScript("OnClick", function(btn) W:SelectEnchant(btn.slotID) end)
    e:SetScript("OnEnter", function(btn) W:EnchantTooltip(btn) end)
    e:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.enchants = f.enchants or {}
    f.enchants[slot.slotID] = e
end

function W:EnchantTooltip(btn)
    local key, E, slotID = self.key, QM.Enchants, btn.slotID
    GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
    GameTooltip:SetText("Enchant: " .. QM.Slots:Name(slotID), 1, 0.82, 0)
    local now = E:CurrentText(key, slotID)
    GameTooltip:AddLine("Current: " .. (now or "none"), 1, 1, 1, true)
    local p = E:Planned(key, slotID)
    if p ~= nil then
        local summary = E:Summary(E:Stats(p))
        local ok, why = E:Valid(key, slotID, p)
        GameTooltip:AddLine("Planned: " .. E:Name(p) .. (summary ~= "" and (" (" .. summary .. ")") or ""),
            ok and 0.13 or 1, ok and 1 or 0.13, 0.13, true)
        if not ok then
            GameTooltip:AddLine("Can't be applied: " .. why .. ". Not counted in the stats.", 1, 0.13, 0.13, true)
        end
    end
    if #E:For(slotID) == 0 then
        local why = E.scanning and "The list of enchants is still loading." or "No enchants found for this slot."
        GameTooltip:AddLine(why, 0.5, 0.5, 0.5, true)
    end
    GameTooltip:AddLine("Click: search the enchants for this slot. The Stats tab counts the planned one.",
        0.5, 0.5, 0.5, true)
    GameTooltip:Show()
end

function W:DrawEnchants()
    local f = self.frame
    for slotID, e in pairs(f.enchants or {}) do
        local p = QM.Enchants:Planned(self.key, slotID)
        local now = QM.Enchants:CurrentText(self.key, slotID)
        if p and p ~= 0 then
            local ok = QM.Enchants:Valid(self.key, slotID, p)
            e.icon:SetTexture(QM.Enchants:Icon(p))           -- planned: its icon, gold ring
            e.icon:SetDesaturated(not ok)
            e.icon:SetShown(true)
            if ok then
                e.border:SetVertexColor(1, 1, 1)
            else
                e.border:SetVertexColor(1, 0.25, 0.25)        -- planned, but doesn't fit the item
            end
        elseif now and p == nil then
            e.icon:SetTexture(136244)                          -- an enchant on the gear now, kept
            e.icon:SetDesaturated(true)
            e.icon:SetShown(true)
            e.border:SetVertexColor(1, 1, 1)
        else
            e.icon:SetShown(false)                             -- empty socket
            e.border:SetVertexColor(0.55, 0.55, 0.55)
        end
    end
end

-- An item button's picture, quality border and tint (the game's helpers).
local function setSlotItem(b, texture, quality, itemID, red, grey)
    b.itemID = itemID
    if SetItemButtonTexture then
        SetItemButtonTexture(b, texture)
        SetItemButtonQuality(b, quality, itemID)
        SetItemButtonDesaturated(b, grey or false)
        local g = red and 0.25 or 1
        SetItemButtonTextureVertexColor(b, 1, g, g)
    end
end

function W:SlotTooltip(btn)
    local slotID = btn.slotID
    local planned = QM.Wishlist:Get(self.key, slotID)[1]
    if planned then
        local row
        for _, r in ipairs(QM.Wishlist:Rows(self.key)) do if r.slotID == slotID then row = r end end
        local status = row and QM.Wishlist:StatusText(row.status, row.from) or ""
        self:ItemTooltip(btn, planned, QM.Slots:Name(slotID) .. " · " .. status
            .. "\nClick: show the planned item and alternatives. Drag an item here to plan it.", slotID)
    else
        textTooltip(btn, QM.Slots:Name(slotID), "No item planned. Click to search, or drag an item here.")
    end
end

-- The character, wearing the plan (or what's worn now), in the game's own
-- character page scene: same camera, race background and turn/zoom
-- buttons. Only for the character you're logged in as: the game can't
-- show another one.
function W:BuildModel(f)
    local x1 = LEFT_X + SIDE + ICON + 8
    local w = DOLL_W - 2 * (SIDE + ICON + 8)
    local h = #self.COLUMNS[2] * ICON_STEP - 40
    local m = CreateFrame("ModelScene", "QuartermasterModel", f, "PanningModelSceneMixinTemplate")
    m:SetPoint("TOPLEFT", x1, SLOTS_Y)
    m:SetSize(w, h)
    -- The race background, cut like the character page's.
    local parts = {
        { "TOPLEFT", 0.171875, 1, 0.0392, 1 }, { "TOPRIGHT", 0, 0.296875, 0.0392, 1 },
        { "BOTTOMLEFT", 0.171875, 1, 0, 0.62 }, { "BOTTOMRIGHT", 0, 0.296875, 0, 0.62 },
    }
    m.bg = {}
    for i, p in ipairs(parts) do
        local t = m:CreateTexture(nil, "BACKGROUND")
        t:SetPoint(p[1])
        t:SetSize(i % 2 == 1 and w * 0.75 or w * 0.25 + 1, i <= 2 and h * 0.7 or h * 0.3 + 1)
        t:SetTexCoord(p[2], p[3], p[4], p[5])
        t:SetDesaturated(true)
        m.bg[i] = t
    end
    m.overlay = m:CreateTexture(nil, "BORDER")
    m.overlay:SetAtlas("UI-Character-Info-RaceBG-Overlay")
    m.overlay:SetAllPoints()
    -- Turn and zoom buttons, as on the character page (mouse users; the
    -- character page hides them for the gamepad too).
    local controls = CreateFrame("Frame", nil, m, "ModelSceneControlFrameTemplate")
    controls:SetPoint("TOP", 0, -6)
    if controls.SetModelScene then controls:SetModelScene(m) end
    f.modelControls = controls
    f.model = m
    f.modelNote = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.modelNote:SetPoint("CENTER", m, "CENTER", 0, 0)
    f.modelNote:SetWidth(w - 10)
    f.modelNote:SetText("The preview is only available for the character you are logged in as.")

    -- What the character is shown in: a caption on the scene, and a box to
    -- preview the plan's gear (off: what's equipped, as on the character page).
    f.modelCaption = m:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.modelCaption:SetPoint("BOTTOM", m, "BOTTOM", 0, 6)
    local preview = CreateFrame("CheckButton", "QuartermasterPreview", f, "UICheckButtonTemplate")
    preview:SetSize(22, 22)
    preview:SetPoint("TOPLEFT", m, "BOTTOMLEFT", 0, -3)
    preview.label = preview:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    preview.label:SetPoint("LEFT", preview, "RIGHT", 0, 1)
    preview.label:SetText("Preview this plan")
    preview:SetChecked(true)
    preview:SetScript("OnClick", function(b)
        W.showWorn = not b:GetChecked()
        W:DrawModel()
    end)
    preview:SetScript("OnEnter", function(b)
        textTooltip(b, "Preview this plan",
            "On: your character wears the plan's gear, like the dressing room. Off: what you have equipped.")
    end)
    preview:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.preview = preview
end

local function gamepad()
    return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() or false
end

-- Dress the model: what's worn, then each planned item on top.
local HANDS = { [16] = "MAINHANDSLOT", [17] = "SECONDARYHANDSLOT" }
function W:DrawModel()
    local f = self.frame
    local m = f.model
    local mine = self.key == QM.me
    m:SetShown(mine)
    f.modelNote:SetShown(not mine)
    f.modelControls:SetShown(mine and not gamepad())
    f.preview:SetShown(mine)
    f.preview:SetChecked(not self.showWorn)
    f.modelCaption:SetText(self.showWorn and gs("EQUIPPED", "Equipped")
        or ("Preview: " .. QM.Plans:Active(self.key).name))
    if not mine then return end
    -- Only re-dress when something changed (redraws happen often).
    local wear = {}
    if not self.showWorn then
        for _, row in ipairs(QM.Wishlist:Rows(self.key)) do
            if row.pick then wear[#wear + 1] = { row.slotID, row.pick } end
        end
    end
    local parts = {}
    for _, w in ipairs(wear) do parts[#parts + 1] = w[1] .. ":" .. w[2] end
    local sig = table.concat(parts, ",")
    if m.dressed == sig then return end
    m.dressed = sig
    if not m.ready then
        if ModelSceneUtil and ModelSceneUtil.SetUpCharacterSheetScene then
            ModelSceneUtil.SetUpCharacterSheetScene(m)
        end
        local _, race = UnitRace("player")
        if race and DressUpTexturePath then
            local tex = DressUpTexturePath(race)
            for i, t in ipairs(m.bg) do t:SetTexture(tex .. i) end
        end
        m.ready = true
    end
    local actor = m.GetPlayerActor and m:GetPlayerActor()
    if not actor then return end
    actor:Dress()
    for _, w in ipairs(wear) do
        actor:TryOn(QM.Stats:LinkFor(w[2], self.key, w[1]), HANDS[w[1]])
    end
end

-- --------------------------------------------------------------------------
-- Header: character, plan, progress
-- --------------------------------------------------------------------------

function W:BuildHeader(f)
    local who = button(f, "QuartermasterCharacter", "", 130)
    who:SetPoint("TOPLEFT", LEFT_X - 4, TOP_BAR_Y)
    QM.Choice.Attach(who, function(_, root)
        root:CreateTitle("Character")
        local keys = {}
        for key in pairs(QM.db.chars) do keys[#keys + 1] = key end
        table.sort(keys, function(a, b)
            if a == QM.me then return true end
            if b == QM.me then return false end
            return a < b
        end)
        for _, key in ipairs(keys) do
            root:CreateRadio(W:CharLabel(key), function(k) return k == W.key end,
                function(k) W:ShowChar(k) end, key)
        end
    end)
    f.who = who

    local plan = button(f, "QuartermasterPlan", "", 204)
    plan:SetPoint("LEFT", who, "RIGHT", 6, 0)
    QM.Choice.Attach(plan, function(_, root) W:PlanMenu(root) end)
    f.plan = plan

    -- Renaming a plan: a box over the plan button.
    local rename = CreateFrame("EditBox", "QuartermasterPlanName", f, "InputBoxTemplate")
    rename:SetSize(200, 20)
    rename:SetPoint("LEFT", plan, "LEFT", 6, 0)    -- in the button's place (the button hides)
    rename:SetAutoFocus(false)
    rename:SetMaxLetters(32)
    rename:Hide()
    rename:SetScript("OnEnterPressed", function(box)
        QM.Plans:Rename(W.key, QM.Plans:ActiveIndex(W.key), box:GetText())
        box:ClearFocus()
        W:Refresh()
    end)
    rename:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    -- Clicking away cancels the rename (Enter saves it).
    rename:SetScript("OnEditFocusLost", function(box)
        box:Hide()
        W.frame.plan:Show()
        W:Refresh()
    end)
    f.rename = rename

    -- Progress under the buttons, within the character page's width, so it
    -- never runs into the right side's headings.
    -- The progress bar in the experience bar's art: a notch between items,
    -- the count on the bar, green when every planned item is owned.
    f.bar = CreateFrame("StatusBar", "QuartermasterProgress", f)
    f.bar:SetSize(DOLL_W, 14)
    f.bar:SetPoint("TOPLEFT", LEFT_X, MAIN_Y + 2)
    f.bar:SetStatusBarTexture("UI-HUD-ExperienceBar-Fill-Reputation-Faction-Yellow")
    f.bar:SetMinMaxValues(0, 1)
    f.bar.bg = f.bar:CreateTexture(nil, "BACKGROUND")
    f.bar.bg:SetAtlas("UI-HUD-ExperienceBar-Background")
    f.bar.bg:SetAllPoints()
    f.bar.frame = f.bar:CreateTexture(nil, "OVERLAY", nil, 1)
    f.bar.frame:SetAtlas("UI-HUD-ExperienceBar-Frame")
    f.bar.frame:SetPoint("TOPLEFT", -3, 3)
    f.bar.frame:SetPoint("BOTTOMRIGHT", 3, -3)
    f.bar.pips = {}
    f.progress = f.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.progress:SetDrawLayer("OVERLAY", 3)
    f.progress:SetPoint("CENTER", f.bar, "CENTER", 0, 0)
    f.progress:SetWidth(DOLL_W - 10)
    f.progress:SetWordWrap(false)
end

function W:StartRename()
    local f = self.frame
    local plan = QM.Plans:Active(self.key)
    f.rename:SetText(plan.name)
    f.rename:SetWidth(math.max(140, f.plan:GetWidth() - 8))
    f.plan:Hide()                 -- the box takes the button's place
    f.rename:Show()
    f.rename:SetFocus()
end

function W:PlanMenu(root)
    local key = self.key
    root:CreateTitle("Plans of " .. QM:ColoredName(key))
    for i, p in ipairs(QM.Plans:List(key)) do
        root:CreateRadio(p.name, function(index) return index == QM.Plans:ActiveIndex(key) end,
            function(index) QM.Plans:SetActive(key, index) end, i)
    end
    root:CreateButton("New plan from equipped gear", function()
        QM.Plans:New(key, nil, "equipped")
        W:StartRename()
    end)
    root:CreateButton("New empty plan", function()
        QM.Plans:New(key)
        W:StartRename()
    end)
    root:CreateButton("Copy this plan", function()
        QM.Plans:New(key, nil, "copy")
        W:StartRename()
    end)
    root:CreateButton("Rename this plan", function() W:StartRename() end)
    local active = QM.Plans:Active(key)
    local delete = root:CreateButton("Delete this plan")
    delete:CreateButton("Yes, delete " .. active.name, function()
        QM.Plans:Delete(key, QM.Plans:ActiveIndex(key))
    end)
end

-- --------------------------------------------------------------------------
-- Right side: tabs
-- --------------------------------------------------------------------------

function W:BuildTabs(f)
    f.Tabs = {}
    for i, text in ipairs(self.TABS) do
        local tab = CreateFrame("Button", "QuartermasterFrameTab" .. i, f, "PanelTabButtonTemplate")
        tab:SetID(i)
        tab:SetText(text)
        if i == 1 then
            tab:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 12, 2)
        else
            tab:SetPoint("LEFT", f.Tabs[i - 1], "RIGHT", 4, 0)
        end
        tab:SetScript("OnClick", function(t) W:SelectTab(t:GetID()) end)
        f.Tabs[i] = tab
    end
    PanelTemplates_SetNumTabs(f, #f.Tabs)
end

function W:BuildList(f)
    f.heading = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.heading:SetJustifyH("LEFT")

    f.rows = {}
    for i = 1, MAX_ROWS do
        local b = newItemButton(f, "QuartermasterRow" .. i, RIGHT_W, ROW_H)
        b:SetScript("OnClick", function(btn, mouse)
            local item = btn.item
            if item and item.onClick then item.onClick(mouse) end
        end)
        b:SetScript("OnEnter", function(btn)
            local item = btn.item
            if item and item.itemID then
                W:ItemTooltip(btn, item.itemID, item.hint, item.slotID)
            elseif item and item.spellID then
                GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
                GameTooltip:SetSpellByID(item.spellID)
                GameTooltip:AddLine("Click: plan this enchant", 0.5, 0.5, 0.5)
                GameTooltip:Show()
            end
        end)
        f.rows[i] = b
    end
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta) W:Scroll(delta < 0 and 1 or -1) end)
    -- Paging, for the gamepad (and anyone without a wheel): bottom right.
    f.next = button(f, "QuartermasterNext", ">", 26, function() W:Scroll(W:RowCount() - 1) end)
    f.next:SetPoint("BOTTOMRIGHT", -14, 28)
    f.prev = button(f, "QuartermasterPrev", "<", 26, function() W:Scroll(-(W:RowCount() - 1)) end)
    f.prev:SetPoint("RIGHT", f.next, "LEFT", -2, 0)
    f.more = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.more:SetPoint("RIGHT", f.prev, "LEFT", -6, 0)

    f.info = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.info:SetJustifyH("LEFT")
    f.info:SetJustifyV("TOP")
    f.info:SetSpacing(2)
end

function W:BuildSlotTab(f)
    local box = CreateFrame("EditBox", "QuartermasterSearch", f, "SearchBoxTemplate")
    box:SetSize(RIGHT_W - 96, 20)
    box:SetPoint("TOPLEFT", RIGHT_X + 6, TOP_BAR_Y - 1)
    box:SetAutoFocus(false)
    box:HookScript("OnTextChanged", function() W:QueueSearch() end)
    box:HookScript("OnEnterPressed", function(b) b:ClearFocus() end)
    f.search = box

    local only = CreateFrame("CheckButton", "QuartermasterSlotOnly", f, "UICheckButtonTemplate")
    only:SetSize(22, 22)
    only:SetPoint("LEFT", box, "RIGHT", 6, 0)
    only:SetChecked(QM.db.settings.searchSlotOnly)
    only:SetScript("OnClick", function(b)
        QM.db.settings.searchSlotOnly = b:GetChecked() and true or false
        QM.Options.Refresh()
        W:QueueSearch()
    end)
    only.label = only:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    only.label:SetPoint("LEFT", only, "RIGHT", 0, 1)
    only.label:SetText("This slot")
    f.slotOnly = only

    -- A note per slot of the plan: the enchant, a reminder.
    f.noteLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.noteLabel:SetPoint("BOTTOMLEFT", RIGHT_X + 4, 56)
    f.noteLabel:SetText("Note for this slot (enchant, reminder)")
    local note = CreateFrame("EditBox", "QuartermasterNote", f, "InputBoxTemplate")
    note:SetSize(RIGHT_W - 130, 20)
    note:SetPoint("BOTTOMLEFT", RIGHT_X + 10, 30)
    note:SetAutoFocus(false)
    note:SetMaxLetters(80)
    -- The note belongs to the slot (and character) it was opened for: the
    -- box keeps keyboard focus when another slot is clicked.
    note:SetScript("OnEditFocusGained", function(b) b.key, b.slotID = W.key, W.slotID end)
    note:SetScript("OnEditFocusLost", function(b)
        if b.key and b.slotID then QM.Plans:SetNote(b.key, b.slotID, b:GetText()) end
        b.key, b.slotID = nil, nil
    end)
    note:SetScript("OnEnterPressed", function(b) b:ClearFocus() end)
    -- Where the planned item comes from, on the map.
    local map = button(f, "QuartermasterShowOnMap", "Show on map", 120, function() W:ShowOnMap() end)
    map:SetPoint("BOTTOMLEFT", RIGHT_X + 6, 76)
    map:SetMotionScriptsWhileDisabled(true)
    map:SetScript("OnEnter", function(b)
        local place = b.place
        if place and place.zoneOnly then
            textTooltip(b, "Show on map", place[4] .. "\nThe game's maps don't mark this entrance: opens the map of "
                .. place.zoneOnly .. ".")
        elseif place then
            textTooltip(b, "Show on map", place[4] .. "\nPlaces the game's map pin and tracks it.")
        else
            textTooltip(b, "Show on map", "No map location known for this source yet. Known: dungeon and raid "
                .. "entrances and their zones, and vendors, quest givers and creatures you have seen.")
        end
    end)
    map:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.mapButton = map
    -- Back to what's equipped: plan the worn item again (the planned one
    -- stays as an alternative).
    local worn = button(f, "QuartermasterUseEquipped", "Use equipped", 120, function() W:UseEquipped() end)
    worn:SetPoint("LEFT", map, "RIGHT", 6, 0)
    worn:SetScript("OnEnter", function(b)
        textTooltip(b, "Use equipped",
            "Plan the item you have equipped in this slot again. What's planned now stays as an alternative.")
    end)
    worn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.useEquipped = worn
    note:SetScript("OnEscapePressed", function(b)
        b.key, b.slotID = nil, nil      -- don't save
        b:ClearFocus()
        W:Refresh()
    end)
    f.note = note
end

-- The Stats tab looks like the character page's stats: category title
-- bars (UI-Character-Info-Title) and "Label: value" lines on the page's
-- line art, with the plan's value and the change next to today's.
local STAT_POOL, STAT_H, STAT_HEAD_H = 24, 19, 24
local STATS_TOP, STATS_BOTTOM = LIST_Y - 18, -505

local function newStatRow(parent, i)
    local r = CreateFrame("Button", "QuartermasterStat" .. i, parent)
    r:SetSize(RIGHT_W, STAT_H)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetPoint("TOPLEFT", 0, 0)
    r.bg:SetPoint("BOTTOMRIGHT", 0, 0)
    r.title = r:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    r.title:SetPoint("CENTER", 0, 1)
    r.mark = r:CreateTexture(nil, "ARTWORK")
    r.mark:SetAtlas("PetJournal-FavoritesIcon")
    r.mark:SetSize(12, 12)
    r.mark:SetPoint("LEFT", 4, 0)
    r.label = r:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    r.label:SetPoint("LEFT", 20, 0)
    r.label:SetWidth(RIGHT_W - 190)
    r.label:SetJustifyH("LEFT")
    r.label:SetWordWrap(false)
    local function col(x)
        local fs = r:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        fs:SetPoint("RIGHT", r, "RIGHT", x, 0)
        fs:SetWidth(58)
        fs:SetJustifyH("RIGHT")
        return fs
    end
    r.now, r.plan, r.delta = col(-128), col(-66), col(-8)
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    -- The hit row opens the hit menu; other rows toggle focus.
    function r.GenerateMenu() end
    function r.IsMenuOpen() return QM.Choice.owner == r and QM.Choice:IsOpen() end
    r:SetScript("OnClick", function(row)
        local stat = row.stat
        if not stat then return end
        if stat.key == "hit" then
            row.menuGen = function(_, root) W:HitMenu(root) end
            QM.Choice:Open(row)
        elseif not stat.header and stat.key ~= "expertise" then
            QM.Plans:ToggleFocus(W.key, stat.key)
        end
    end)
    r:SetScript("OnEnter", function(row) W:StatTooltip(row) end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return r
end

function W:StatTooltip(row)
    local stat = row.stat
    if not stat or stat.header then return end
    if stat.key == "hit" then return self:HitTooltip(row) end
    if stat.key == "expertise" then return self:ExpertiseTooltip(row) end
    local text = stat.focus and "Click: stop focusing on this stat"
        or "Click: focus on this stat. Focus stats are listed first and are what this plan is for."
    if stat.key == "sheet:weaponRanged" then
        text = "Weapon damage is the top stat for hunters (WoW Forever guides). Aimed Shot uses the "
            .. "weapon's damage per hit, not its speed, so a slower weapon can be better: compare the "
            .. "weapons' damage in their tooltips.\n\n" .. text
    elseif stat.key == "sheet:weaponMelee" then
        text = "Weapon damage is the top stat for physical damage (WoW Forever guides).\n\n" .. text
    end
    textTooltip(row, stat.label, text)
end

function W:ExpertiseTooltip(owner)
    local x = QM.Hit:Expertise(self.key)
    if not x then return end
    local P = QM.Hit.Percent
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText("Expertise")
    GameTooltip:AddLine("Lowers the chance your attacks are dodged or parried.", 1, 1, 1, true)
    GameTooltip:AddDoubleLine("Now", P(x.now), 1, 0.82, 0, 1, 1, 1)
    GameTooltip:AddDoubleLine("  from gear", P(x.fromRating), 1, 1, 1, 1, 1, 1)
    if x.other ~= 0 then GameTooltip:AddDoubleLine("  from talents and other", P(x.other), 1, 1, 1, 1, 1, 1) end
    GameTooltip:AddDoubleLine("With this plan", P(x.plan), 1, 0.82, 0, 1, 1, 1)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(string.format("Raid bosses, per the WoW Forever guides: %s removes their dodge (all that "
        .. "matters from behind); tanks in front also face parry, removed at %s.", P(x.dodge), P(x.parry)),
        0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end

function W:HitMenu(root)
    local key = self.key
    root:CreateTitle("Hit that matters for this plan")
    for _, name in ipairs(QM.Hit.ORDER) do
        root:CreateRadio(QM.Hit.TYPES[name].label, function(t) return QM.Hit:TypeFor(key) == t end,
            function(t) QM.Hit:SetType(key, t) end, name)
    end
    root:CreateTitle("Target")
    local hitType = QM.Hit:TypeFor(key)
    for i, t in ipairs(QM.Hit.TARGETS) do
        root:CreateRadio(QM.Hit:TargetText(t.id, hitType),
            function(index) return select(2, QM.Hit:TargetFor(key)) == QM.Hit.TARGETS[index].id end,
            function(index) QM.Hit:SetTarget(key, QM.Hit.TARGETS[index].id) end, i)
    end
end

function W:HitTooltip(owner)
    local key = self.key
    local s = QM.Hit:Summary(key)
    local P = QM.Hit.Percent
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if not s then
        GameTooltip:SetText("Hit chance")
        GameTooltip:AddLine("Not measured yet. It's read from the game (talents included) when "
            .. QM:ShortName(key) .. " is logged in and out of combat.", 1, 1, 1, true)
        GameTooltip:Show()
        return
    end
    GameTooltip:SetText(s.label .. " chance")
    GameTooltip:AddDoubleLine("Now", P(s.now), 1, 0.82, 0, 1, 1, 1)
    GameTooltip:AddDoubleLine("  from gear (Hit Rating " .. s.rating .. ")", P(s.fromRating), 1, 1, 1, 1, 1, 1)
    if s.gearOnly then
        GameTooltip:AddLine("  talents, race and buffs left out (setting)", 0.7, 0.7, 0.7)
    else
        GameTooltip:AddDoubleLine("  from talents, race, buffs and other", P(s.other), 1, 1, 1, 1, 1, 1)
    end
    GameTooltip:AddDoubleLine("With this plan", P(s.plan), 1, 0.82, 0, 1, 1, 1)
    GameTooltip:AddDoubleLine("  from gear" .. (s.planRating and (" (Hit Rating " .. s.planRating .. ")") or ""),
        P(s.planFromRating), 1, 1, 1, 1, 1, 1)
    if s.target then
        GameTooltip:AddDoubleLine("Target", P(s.target), 1, 0.82, 0, 1, 1, 1)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Measured from the game, the way the character sheet shows it. The plan changes only "
        .. "the Hit Rating on items; talents, race, buffs and \"Equip:\" hit effects stay as measured.",
        0.7, 0.7, 0.7, true)
    local note = QM.Hit:CapNote(key)
    if note then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(note, 1, 0.82, 0, true)
    end
    if s.type == "melee" then
        GameTooltip:AddLine("Dual wielding: special attacks use this cap; auto attacks with two weapons miss "
            .. "far more (about 24% / 27-29% per the WoW Forever guides) and aren't worth capping.",
            0.7, 0.7, 0.7, true)
    end
    local c = QM.db.chars[key]
    if c and (c.class == "HUNTER" or c.class == "WARLOCK") then
        GameTooltip:AddLine("Your pet inherits your hit chance.", 0.7, 0.7, 0.7, true)
    end
    GameTooltip:AddLine("Click: which hit and which target.", 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

function W:BuildStatsTab(f)
    -- Where the numbers come from, right where it acts.
    local talents = CreateFrame("CheckButton", "QuartermasterTalents", f, "UICheckButtonTemplate")
    talents:SetSize(22, 22)
    talents:SetPoint("TOPRIGHT", -112, TOP_BAR_Y + 2)
    talents.label = talents:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    talents.label:SetPoint("LEFT", talents, "RIGHT", 0, 1)
    talents.label:SetText("Character page")
    talents:SetScript("OnClick", function(b) QM.Options:Set("includeTalents", b:GetChecked() and true or false) end)
    talents:SetScript("OnEnter", function(b)
        textTooltip(b, "Numbers from the character page",
            "On: \"now\" is exactly what your character page shows (talents, race and buffs included), "
            .. "and the plan adds the gear change on top. Off: only what the gear itself adds up to. "
            .. "Also under Options > AddOns > Quartermaster.")
    end)
    talents:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.talents = talents
    -- Column titles over the values.
    local head = CreateFrame("Frame", nil, f)
    head:SetSize(RIGHT_W, 16)
    head:SetPoint("TOPLEFT", RIGHT_X, STATS_TOP + 18)
    local function col(text, x, justify)
        local fs = head:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        if justify == "LEFT" then
            fs:SetPoint("LEFT", x, 0)
        else
            fs:SetPoint("RIGHT", head, "RIGHT", x, 0)
            fs:SetWidth(58)
        end
        fs:SetJustifyH(justify)
        fs:SetText(text)
        return fs
    end
    f.statSource = col("", 4, "LEFT")
    col("Now", -128, "RIGHT")
    col("Plan", -66, "RIGHT")
    col("Change", -8, "RIGHT")
    f.statHead = head
    f.statRows = {}
    for i = 1, STAT_POOL do f.statRows[i] = newStatRow(f, i) end
end

function W:Build()
    if self.frame then return end
    local f = CreateFrame("Frame", "QuartermasterFrame", UIParent, "ButtonFrameTemplate")
    self.frame = f
    f:SetSize(WIDTH, HEIGHT)
    f:SetScale((QM.db.settings.scale or 110) / 100)
    local p = QM.db.window.point
    f:SetPoint(p[1], p[2], p[3], p[4], p[5])
    f:SetFrameStrata("MEDIUM")    -- like the game's own panels: the world map opens above it
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(frame) frame:StartMoving() end)
    f:SetScript("OnDragStop", function(frame)
        frame:StopMovingOrSizing()
        local point, _, relPoint, x, y = frame:GetPoint(1)
        QM.db.window.point = { point, "UIParent", relPoint, x, y }
    end)
    f:Hide()
    if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(f) end
    if f.SetTitle then f:SetTitle("Quartermaster") end
    -- No gold focus glow while the gamepad is on the window (as DeckHand).
    f.RefreshFocus = function(frame)
        local glow = frame.GetFocusFrameGlow and frame:GetFocusFrameGlow()
        if glow then glow:Hide() end
    end
    f:HookScript("OnShow", function(frame) W:GamepadFocus(frame, true) end)
    f:HookScript("OnHide", function(frame)
        W:GamepadFocus(frame, false)
        QM.Choice:Close()
        W:HideTips()
        frame.rename:Hide()
    end)
    -- Escape closes it, like the game's own windows.
    table.insert(UISpecialFrames, "QuartermasterFrame")

    self:BuildHeader(f)
    self:BuildSlots(f)
    self:BuildList(f)
    self:BuildSlotTab(f)
    self:BuildStatsTab(f)
    self:BuildTabs(f)
end

-- Hand the window to Forever's gamepad navigation: D-pad between slots and
-- rows, A presses, B closes. Blizzard wraps these in a taint barrier.
function W:GamepadFocus(frame, shown)
    local manager = GamepadMode and GamepadMode.FrameControlsManager -- qm:forever-only
    if not manager then return end
    if shown then
        manager:FrameShown(frame) -- qm:forever-only
    else
        manager:FrameHidden(frame) -- qm:forever-only
    end
end

-- --------------------------------------------------------------------------
-- State
-- --------------------------------------------------------------------------

W.tab = 1
W.offset = 0

function W:CharLabel(key)
    local c = QM.db.chars[key] or {}
    local label = QM:ColoredName(key)
    if c.level then label = label .. " (" .. c.level .. ")" end
    return label
end

function W:ShowChar(key)
    self:FinishEditing()
    self.key = key
    self.offset = 0
    if self.frame then self.frame.rename:Hide() end
    self:Refresh()
end

function W:SelectTab(id)
    self:FinishEditing()
    self.tab = id
    self.offset = 0
    QM.Choice:Close()
    self:Refresh()
end

-- Typing in a box and then clicking elsewhere keeps the box focused in
-- WoW; finish the note (saving it to its own slot) before moving on.
function W:FinishEditing()
    local f = self.frame
    if f and f.note:HasFocus() then f.note:ClearFocus() end
    if f and f.rename:HasFocus() then f.rename:ClearFocus() end
end

-- Search the enchants of a slot in the Slot tab (the same search box).
function W:SelectEnchant(slotID)
    self:FinishEditing()
    self.slotID, self.enchantSlot = slotID, slotID
    self.results, self.searching, self.searchOpts = nil, false, nil
    self.offset = 0
    self.tab = TAB_SLOT
    if self.frame then self.frame.search:SetText("") end
    self:Refresh()
end

-- The enchants of the slot being searched: keep / none first, then the
-- matches (name or what it gives), current one marked.
function W:EnchantItems()
    local key, E, slotID = self.key, QM.Enchants, self.enchantSlot
    local filter = (self.frame.search:GetText() or ""):lower()
    local planned = E:Planned(key, slotID)
    local now = E:CurrentText(key, slotID)
    local items = {
        { custom = true, icon = 136244, name = "Keep current enchant", picked = planned == nil,
          sub = now and ("On the gear now: " .. now) or "No enchant on the gear now",
          onClick = function() E:Set(key, slotID, nil) self:EndSearch() end },
        { custom = true, icon = 136244, grey = true, name = "No enchant", picked = planned == 0,
          sub = "Takes the current enchant off in the plan",
          onClick = function() E:Set(key, slotID, 0) self:EndSearch() end },
    }
    -- Like the gear search: results once you type.
    if #filter < 2 then return items end
    for _, spellID in ipairs(E:ForSlot(key, slotID)) do
        local name = E:Name(spellID)
        local summary = E:Summary(E:Stats(spellID))
        if name:lower():find(filter, 1, true) or summary:lower():find(filter, 1, true) then
            items[#items + 1] = {
                custom = true, spellID = spellID, icon = E:Icon(spellID), name = name, picked = planned == spellID,
                sub = summary ~= "" and ("|cff20ff20" .. summary .. "|r") or "Effect not counted in the stats",
                onClick = function() E:Set(key, slotID, spellID) self:EndSearch() end,
            }
        end
    end
    return items
end

-- The window's size from the settings (percent).
function W:ApplyScale()
    if self.frame then self.frame:SetScale((QM.db.settings.scale or 110) / 100) end
end

-- Close the search (gear or enchants) and show the slot.
function W:EndSearch()
    self.results, self.searching, self.searchOpts, self.enchantSlot = nil, false, nil, nil
    self.searchGen = (self.searchGen or 0) + 1         -- a search still running is dropped
    self.offset = 0
    if self.frame then self.frame.search:SetText("") end
    self:Refresh()
end

function W:Select(slotID)
    self:FinishEditing()
    if self.enchantSlot then
        self.enchantSlot = nil
        if self.frame then self.frame.search:SetText("") end    -- the enchant filter isn't a gear search
    end
    self.slotID = slotID
    self.offset = 0
    self.tab = TAB_SLOT
    if self.results and QM.db.settings.searchSlotOnly then
        self:RunSearch()
    else
        self:Refresh()
    end
end

function W:RowCount()
    if self.tab == TAB_SLOT and not self.results and not self.enchantSlot then return SLOT_ROWS end
    return self.tab == TAB_SLOT and MAX_ROWS - 1 or MAX_ROWS
end

function W:Scroll(step)
    local n = self.tab == TAB_STATS and #(self.statList or {}) or #(self.items or {})
    local shown = self.tab == TAB_STATS and (self.statShown or 1) or self:RowCount()
    self.offset = math.max(0, math.min(self.offset + step, n - shown))
    self:Refresh()
end

-- Search as you type, a moment after the last key.
function W:QueueSearch()
    self.searchGen = (self.searchGen or 0) + 1
    local gen = self.searchGen
    C_Timer.After(0.25, function()
        if gen == self.searchGen then self:RunSearch() end
    end)
end

-- Under the search results: why boss drops weren't searched, or how far
-- the item names are learned (search finds more as it goes).
function W:SearchInfo()
    if self.searchNote then
        return "|cff999999Boss drops not searched: " .. self.searchNote .. "|r"
    end
    if not QM.Index:Done() then
        local part, count = QM.Index:Progress()
        return string.format("|cff999999Item names are still loading: %d%% (%d items). More results will appear.|r",
            math.floor(part * 100), count)
    end
    return ""
end

function W:ShowPlace(place)
    local ok, why = QM.Map:Show(place)
    if ok and place.zoneOnly then
        QM:Print("%s: the game's maps don't mark the entrance; showing %s.", place[4], place.zoneOnly)
    elseif ok then
        QM:Print(why and "Map pin placed: %s" or "Map pin placed: %s. Open the world map to see it.", place[4])
    else
        QM:Print("Can't place a map pin: %s", why)
    end
end

function W:UseEquipped()
    local itemID, why = QM.Wishlist:UseEquipped(self.key, self.slotID)
    if not itemID then QM:Print("can't: %s", why) end
end

function W:ShowOnMap()
    local place = self.frame.mapButton.place
    if place then self:ShowPlace(place) end
end

function W:MergeLearned()
    if not self.results or not self.searchOpts then return self:Refresh() end
    local have = {}
    for _, r in ipairs(self.results) do have[r.itemID] = true end
    for _, r in ipairs(QM.Search:Local(self.searchText, self.searchOpts)) do
        if not have[r.itemID] then self.results[#self.results + 1] = r end
    end
    self:Refresh()
end

function W:RunSearch()
    local text = self.frame and self.frame.search:GetText() or ""
    if self.enchantSlot then           -- filtering the enchant list
        self.offset = 0
        return self:Refresh()
    end
    if #text < 2 and not QM.Search:ParseItem(text) then
        self.results, self.searching, self.searchOpts = nil, false, nil
        self:Refresh()
        return
    end
    self.tab = TAB_SLOT
    self.offset = 0
    self.searchNote = nil
    local c = QM.db.chars[self.key]
    local opts = { slotID = QM.db.settings.searchSlotOnly and self.slotID or nil, faction = c and c.faction }
    self.searchText, self.searchOpts = text, opts
    self.searchGen = (self.searchGen or 0) + 1
    local gen = self.searchGen
    self.results = {}
    self.searching = true
    QM.Search:Run(text, opts, function(results, done, note)
        if gen ~= self.searchGen then return end   -- an older search
        self.results = results
        if done then
            self.searching = false
            if note and note ~= "replaced by a newer search" then self.searchNote = note end
        end
        self:Refresh()
    end)
end

-- --------------------------------------------------------------------------
-- Content for each tab
-- --------------------------------------------------------------------------

local function sourceLine(itemID, drops)
    if drops and drops[1] then
        return (drops[1].boss or "?") .. ", " .. (drops[1].instance or "?")
    end
    local lines = QM.Sources:Get(itemID)
    if lines[1] then return lines[1].text end
    return nil
end

function W:SlotItems()
    local key, slotID = self.key, self.slotID
    local items = {}
    for i, itemID in ipairs(QM.Wishlist:Get(key, slotID)) do
        local status, from = QM.Wishlist:Status(key, itemID)
        local label = i == 1 and "Planned" or ("Alternative " .. (i - 1))
        items[#items + 1] = {
            itemID = itemID, slotID = slotID,
            sub = label .. " · " .. QM.Wishlist:StatusText(status, from),
            hint = i == 1 and "Right-click: remove" or "Click: plan this one instead. Right-click: remove",
            onClick = function(mouse)
                if mouse == "RightButton" then
                    QM.Wishlist:Remove(key, itemID, slotID)
                elseif i > 1 then
                    QM.Wishlist:Add(key, itemID, slotID)
                end
            end,
        }
    end
    return items
end

function W:SlotInfo()
    local bis = QM.Wishlist:Get(self.key, self.slotID)[1]
    if not bis then
        return "No item planned for this slot. Type a name above, shift-click an item into the search box, "
            .. "or drag an item onto the slot."
    end
    local lines = {}
    -- The planned enchant, when this slot takes one.
    local enchant = QM.Enchants.SLOTS[self.slotID] and QM.Enchants:Planned(self.key, self.slotID)
    if enchant ~= nil then
        local summary = QM.Enchants:Summary(QM.Enchants:Stats(enchant))
        local ok, why = QM.Enchants:Valid(self.key, self.slotID, enchant)
        lines[#lines + 1] = GOLD .. "Enchant:|r " .. QM.Enchants:Name(enchant)
            .. (summary ~= "" and (" (" .. summary .. ")") or "")
            .. (ok and "" or (" |cffff2020(can't be applied: " .. why .. ")|r"))
    end
    local sources = QM.Sources:Get(bis, self.key)
    if #sources > 0 then
        lines[#lines + 1] = GOLD .. "Where to get it|r"
        for _, l in ipairs(sources) do lines[#lines + 1] = l.text end
    else
        lines[#lines + 1] = GOLD .. "Source unknown.|r Sources come from QuestieDB's WoW Forever data, "
            .. "vendors, quests and loot you have seen, and AtlasLoot if installed. Use /qm note to add your own."
    end
    local _, _, _, link = self:ItemInfo(bis)
    for _, c in ipairs(QM.Compare:ForChar(self.key, link or ("item:" .. bis))) do
        if #c.delta > 0 then
            lines[#lines + 1] = GOLD .. "vs " .. QM.Slots:Name(c.slotID) .. "|r " .. QM.Compare:Format(c.delta, 6)
        end
    end
    local setID, setName = QM.Stats:SetOf(bis)
    if setID then
        for _, s in ipairs(QM.Stats:Sets(self.key)) do
            if s.setID == setID then
                lines[#lines + 1] = string.format("%sSet|r %s: %d in this plan, %d worn now", GOLD,
                    setName or s.name, s.plan, s.now)
            end
        end
    end
    return table.concat(lines, "\n")
end

function W:SearchItems()
    local key = self.key
    local items, later = {}, {}
    for _, r in ipairs(self.results or {}) do
        local fits = QM.Slots:ForItem(r.itemID) or {}
        local target = self.slotID
        local ok = false
        for _, s in ipairs(fits) do if s == target then ok = true end end
        if not ok then target = nil end      -- goes in its own slot instead
        local slotName = QM.Slots:Name(target or fits[1] or 0)
        local usable, whyNot = QM.Usable:Check(key, r.itemID)
        local level = QM.Usable:TooLow(key, r.itemID)
        local sub = sourceLine(r.itemID, r.drops) or slotName
        if not usable then
            sub = "|cffff4040Can't use: " .. whyNot .. "|r"
        elseif level then
            sub = "|cffffd100Level " .. level .. "|r · " .. sub
        end
        local list = usable and items or later
        list[#list + 1] = {
            itemID = r.itemID, unusable = not usable,
            sub = sub,
            hint = "Click: plan it for " .. slotName .. ". Right-click: add as an alternative",
            onClick = function(mouse)
                local alternative = mouse == "RightButton"
                local slot, why = QM.Wishlist:Add(key, r.itemID, target, alternative)
                if slot then
                    self.slotID = slot
                    -- Planned: the search is done, back to the slot. Adding an
                    -- alternative keeps the results, for adding more.
                    if not alternative then return self:EndSearch() end
                    self:Refresh()
                else
                    QM:Print("can't add %s: %s", QM:ItemText(r.itemID), why)
                end
            end,
        }
    end
    -- What this character can't use goes last.
    for _, it in ipairs(later) do items[#items + 1] = it end
    return items
end

-- The plan as a list, like the spreadsheet: what you still need first, then
-- what you've got (struck through, done). Slots with nothing planned
-- aren't listed.
function W:GearItems()
    local needed, done = {}, {}
    for _, row in ipairs(QM.Wishlist:Rows(self.key)) do
        if row.pick then
            local slotID = row.slotID
            local status = QM.Wishlist:StatusText(row.status, row.from)
            local source = sourceLine(row.pick)
            local item = {
                itemID = row.pick, slotID = slotID, hint = "Click: show this slot",
                onClick = function() self:Select(slotID) end,
            }
            if OWNED[row.status] then
                item.done = true
                item.sub = row.slot .. " · " .. status
                done[#done + 1] = item
            else
                item.sub = row.slot .. " · " .. status .. (source and (" · " .. source) or "")
                needed[#needed + 1] = item
            end
            local enchant = QM.Enchants.SLOTS[slotID] and QM.Enchants:Planned(self.key, slotID)
            if enchant and enchant ~= 0 then
                local ok = QM.Enchants:Valid(self.key, slotID, enchant)
                local name = QM.Enchants:Name(enchant)
                item.sub = item.sub .. " · " .. (ok and name or ("|cffff2020" .. name .. "|r"))
            end
        end
    end
    for _, it in ipairs(done) do needed[#needed + 1] = it end
    return needed
end

function W:FarmItems()
    local items = {}
    for _, g in ipairs(QM.Farm:Groups(self.key)) do
        local place = g.items[1] and QM.Map:For(g.items[1].itemID, self.key)
        items[#items + 1] = { header = g.title,
            sub = (#g.items == 1 and "1 item" or (#g.items .. " items")) .. (place and " · Click: show on map" or ""),
            onClick = place and function() W:ShowPlace(place) end or nil }
        for _, it in ipairs(g.items) do
            items[#items + 1] = {
                itemID = it.itemID, slotID = it.slotID,
                sub = QM.Slots:Name(it.slotID) .. (it.detail and (" · " .. it.detail) or ""),
                hint = "Click: show this slot",
                onClick = function() self:Select(it.slotID) end,
            }
        end
    end
    return items
end

function W:AltsItems()
    local items = {}
    for _, g in ipairs(QM.Alts:GiveAway(self.key)) do
        items[#items + 1] = {
            itemID = g.itemID,
            sub = string.format("For %s: %s (%s), by %s", QM:ColoredName(g.to), QM.Slots:Name(g.slotID),
                g.rank == 1 and "planned" or "alternative", g.route),
        }
    end
    for _, w in ipairs(QM.Alts:Waiting(self.key)) do
        items[#items + 1] = {
            itemID = w.itemID, slotID = w.slotID,
            sub = string.format("for %s: %s", QM.Slots:Name(w.slotID),
                w.from == "Warband bank" and "in the Warband bank" or ("on " .. QM:ColoredName(w.from))),
        }
    end
    return items
end

-- --------------------------------------------------------------------------
-- Drawing
-- --------------------------------------------------------------------------

function W:DrawBar(done, total)
    local bar = self.frame.bar
    bar:SetValue(total > 0 and done / total or 0)
    bar:SetStatusBarTexture(total > 0 and done == total and "UI-HUD-ExperienceBar-Fill-Reputation-Faction-Green"
        or "UI-HUD-ExperienceBar-Fill-Reputation-Faction-Yellow")
    -- A notch between items (as the experience bar has between its parts).
    for i = 1, math.max(#bar.pips, total - 1) do
        local pip = bar.pips[i]
        if not pip and i < total then
            pip = bar:CreateTexture(nil, "OVERLAY", nil, 2)
            pip:SetAtlas("UI-HUD-ExperienceBar-Frame-Pip")
            pip:SetSize(5, 16)
            bar.pips[i] = pip
        end
        if pip then
            pip:SetShown(i < total)
            pip:ClearAllPoints()
            pip:SetPoint("CENTER", bar, "LEFT", bar:GetWidth() * i / math.max(total, 1), 0)
        end
    end
end

function W:DrawHeader()
    local f = self.frame
    local plan = QM.Plans:Active(self.key)
    f.who:SetText(self:CharLabel(self.key))
    fitButton(f.who, 110, 170)
    if not f.rename:IsShown() then
        f.plan:SetText("Plan: " .. plan.name)
        fitButton(f.plan, 110, DOLL_W + 6 - f.who:GetWidth() - 6)
    end
    local total, done, pct = QM.Wishlist:Progress(self.key)
    f.progress:SetText(total > 0 and string.format("%d / %d planned items owned (%d%%)", done, total, pct)
        or "No items planned yet: select a slot to plan it")
    self:DrawBar(done, total)
end

-- The character page: each slot shows its planned item (empty-slot art
-- when nothing is planned), a check when it's owned, "+N" alternatives,
-- and a red tint when the character can't use it.
function W:DrawSlots()
    local f = self.frame
    for _, row in ipairs(QM.Wishlist:Rows(self.key)) do
        local b = f.slots[row.slotID]
        b.selected:SetShown(row.slotID == self.slotID)
        if row.pick then
            local _, quality, icon = self:ItemInfo(row.pick)
            local usable = QM.Usable:Check(self.key, row.pick)
            setSlotItem(b, icon, quality, row.pick, not usable, false)
            b.owned:SetShown(OWNED[row.status] == true)
            b.badge:SetText(#row.items > 1 and ("+" .. (#row.items - 1)) or "")
        else
            setSlotItem(b, emptyIcon(row.slotID), nil, nil, false, false)
            b.owned:Hide()
            b.badge:SetText("")
        end
    end
    self:DrawEnchants()
    self:DrawModel()
end

-- Fill the list rows from self.items, from y down.
function W:DrawList(y)
    local f = self.frame
    local items = self.items or {}
    local count = self:RowCount()
    for i, b in ipairs(f.rows) do
        local item = i <= count and items[i + self.offset] or nil
        b.item = item
        b:SetShown(item ~= nil)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", RIGHT_X, y - (i - 1) * ROW_H)
        b.strike:Hide()
        if item and item.header then
            showHeader(b, item.header, item.sub)
        elseif item and item.custom then
            b.icon:SetTexture(item.icon)
            b.icon:SetDesaturated(item.grey == true)
            b.icon:SetVertexColor(1, 1, 1)
            b.icon:Show()
            b.iconFrame:Show()
            b.name:SetText((item.picked and "|TInterface\\RaidFrame\\ReadyCheck-Ready:0|t " or "") .. item.name)
            b.name:SetTextColor(1, 0.82, 0)
            b.sub:SetText(item.sub or "")
        elseif item and item.empty then
            b.icon:SetTexture(emptyIcon(item.slotID))
            b.icon:SetDesaturated(true)
            b.icon:SetVertexColor(1, 1, 1)
            b.icon:Show()
            b.iconFrame:Show()
            b.name:SetText(item.empty)
            b.name:SetTextColor(0.5, 0.5, 0.5)
            b.sub:SetText(item.sub or "")
        elseif item then
            showItem(b, item.itemID)
            if item.done then
                b.name:SetTextColor(0.55, 0.55, 0.55)
                b.icon:SetDesaturated(true)
                local w = b.name.GetStringWidth and b.name:GetStringWidth()
                if w and w > 0 then b.strike:SetWidth(w) end
            end
            b.strike:SetShown(item.done == true)
            if item.unusable then b.icon:SetVertexColor(1, 0.25, 0.25) else b.icon:SetVertexColor(1, 1, 1) end
            b.sub:SetText(item.sub or "")
        end
    end
    local shown = math.max(0, math.min(count, #items - self.offset))
    -- More than fits: say so, and where we are (mouse wheel or the arrows).
    f.more:SetShown(#items > count)
    f.prev:SetShown(#items > count)
    f.next:SetShown(#items > count)
    if #items > count then
        f.more:SetText(string.format("%d-%d of %d", self.offset + 1, self.offset + shown, #items))
        f.prev:SetEnabled(self.offset > 0)
        f.next:SetEnabled(self.offset + count < #items)
    end
    f.info:ClearAllPoints()
    f.info:SetPoint("TOPLEFT", RIGHT_X + 4, y - shown * ROW_H - 8)
    f.info:SetPoint("RIGHT", -18, 0)
end

-- Stats as the character page groups them (its own category names).
local CATEGORY = {
    focus = "Focus",
    weapons = gs("STAT_CATEGORY_WEAPONS", "Weapons"),
    primary = gs("STAT_CATEGORY_PRIMARY_ATTRIBUTES", "Primary Attributes"),
    modifiers = gs("STAT_CATEGORY_MODIFIERS", "Modifiers"),
    defense = gs("STAT_CATEGORY_DEFENSE", "Defense"),
    other = "Other item stats",
}
local CATEGORY_ORDER = { "focus", "weapons", "primary", "modifiers", "defense", "other" }

local function categoryOf(key)
    local k = key:gsub("^sheet:", "")
    if k:find("^weapon") or k == "ap" or k == "rap" or k:find("DAMAGE_PER_SECOND") or k:find("ATTACK_POWER") then
        return "weapons"
    end
    if k == "str" or k == "agi" or k == "sta" or k == "int" or k == "spi"
        or k:find("STRENGTH") or k:find("AGILITY") or k:find("STAMINA") or k:find("INTELLECT")
        or k:find("SPIRIT") then
        return "primary"
    end
    if k:find("^crit") or k == "spellDamage" or k == "healing" or k == "hit" or k == "expertise"
        or k:find("CRIT") or k:find("HIT") or k:find("EXPERTISE") or k:find("SPELL") or k:find("HEAL") then
        return "modifiers"
    end
    if k == "armor" or k:find("ARMOR") or k:find("RESISTANCE0") or k:find("DEFENSE") or k:find("DODGE")
        or k:find("PARRY") or k:find("BLOCK") then
        return "defense"
    end
    return "other"
end

-- Header and stat entries for the Stats tab, in the character page's order.
function W:StatEntries()
    local rows, mode = QM.Stats:Rows(self.key)
    local groups = {}
    local function put(cat, r) groups[cat] = groups[cat] or {} table.insert(groups[cat], r) end
    for _, r in ipairs(rows) do put(r.focus and "focus" or categoryOf(r.key), r) end
    -- Hit and expertise, measured like the character page's, with targets.
    local s = QM.Hit:Summary(self.key)
    if s then
        put("modifiers", { key = "hit", label = s.label .. " chance", now = s.now, plan = s.plan,
            delta = s.plan - s.now, percent = true, short = s.short, target = s.target })
    end
    local x = QM.Hit:Expertise(self.key)
    if x then
        put("modifiers", { key = "expertise", label = "Expertise", now = x.now, plan = x.plan,
            delta = x.plan - x.now, percent = true, short = x.short, target = x.dodge })
    end
    local list = {}
    for _, cat in ipairs(CATEGORY_ORDER) do
        if groups[cat] then
            list[#list + 1] = { header = true, label = CATEGORY[cat] }
            for _, r in ipairs(groups[cat]) do list[#list + 1] = r end
        end
    end
    return list, mode
end

local function fmt(v, percent, signed)
    if percent then
        return (signed and v > 0 and "+" or "") .. string.format("%.1f%%", v)
    end
    return QM.Stats:Format(v, signed)
end

function W:DrawStats()
    local f = self.frame
    local mode
    self.statList, mode = self:StatEntries()
    f.talents:SetChecked(QM.Stats:IncludeTalents())
    f.statSource:SetText(mode == "sheet" and "From your character page" or "From the gear alone")
    local y, used = STATS_TOP, 0
    self.statShown = 0
    for i, r in ipairs(f.statRows) do
        local e = self.statList[i + self.offset]
        local h = e and (e.header and STAT_HEAD_H or STAT_H) or 0
        if e and y - h < STATS_BOTTOM then e = nil end
        r.stat = e
        r:SetShown(e ~= nil)
        if e then
            self.statShown = self.statShown + 1
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", RIGHT_X, y)
            r:SetHeight(h)
            y = y - h
            used = used + h
            r.title:SetShown(e.header == true)
            r.label:SetShown(not e.header)
            r.mark:SetShown(not e.header and e.key ~= "hit" and e.key ~= "expertise")
            r.now:SetShown(not e.header)
            r.plan:SetShown(not e.header)
            r.delta:SetShown(not e.header)
            if e.header then
                r.bg:SetAtlas("UI-Character-Info-Title")
                r.title:SetText(e.label)
            else
                r.bg:SetAtlas("UI-Character-Info-Line-Bounce2")
                r.label:SetText(string.format(gs("STAT_FORMAT", "%s:"), e.label))
                r.mark:SetDesaturated(not e.focus)
                r.mark:SetAlpha(e.focus and 1 or 0.25)
                r.now:SetText(fmt(e.now, e.percent))
                r.plan:SetText(fmt(e.plan, e.percent))
                -- Hit and expertise: the plan's value against the target.
                if e.target and e.short then
                    r.plan:SetTextColor(1, 0.5, 0.25)
                elseif e.target then
                    r.plan:SetTextColor(0.13, 1, 0.13)
                else
                    r.plan:SetTextColor(1, 1, 1)
                end
                local d = math.floor((e.delta or 0) * 10 + 0.5) / 10
                r.delta:SetText(d == 0 and "" or fmt(d, e.percent, true))
                if d > 0 then
                    r.delta:SetTextColor(0.13, 1, 0.13)
                elseif d < 0 then
                    r.delta:SetTextColor(1, 0.25, 0.25)
                end
            end
        end
    end
    local lines = {}
    if #self.statList == 0 then
        lines[#lines + 1] = "No stats yet: plan some gear, or log in on this character once."
    end
    local sets = QM.Stats:Sets(self.key)
    if #sets > 0 then
        lines[#lines + 1] = GOLD .. "Item sets|r (bonuses aren't in the numbers above)"
        for _, set in ipairs(sets) do
            lines[#lines + 1] = string.format("%s: %d in plan, %d now", set.name, set.plan, set.now)
        end
    end
    if mode == "unmeasured" then
        lines[#lines + 1] = "|cff999999Gear only until " .. QM:ShortName(self.key)
            .. " logs in once (out of combat) to read the character page.|r"
    end
    lines[#lines + 1] = "|cff999999Not counted: set bonuses, procs (also from enchants), and talents that raise a "
        .. "stat by a %.|r"
    f.info:ClearAllPoints()
    f.info:SetPoint("TOPLEFT", RIGHT_X + 4, STATS_TOP - used - 8)
    f.info:SetPoint("RIGHT", -18, 0)
    f.info:SetText(table.concat(lines, "\n"))
    -- More than fits: page through.
    local more = #self.statList > self.statShown
    f.more:SetShown(more or self.offset > 0)
    f.prev:SetShown(more or self.offset > 0)
    f.next:SetShown(more or self.offset > 0)
    f.more:SetText(string.format("%d-%d of %d", self.offset + 1, self.offset + self.statShown, #self.statList))
    f.prev:SetEnabled(self.offset > 0)
    f.next:SetEnabled(self.offset + self.statShown < #self.statList)
end

function W:Refresh()
    local f = self.frame
    if not f or not f:IsShown() then return end
    self.key = self.key or QM.me
    self.slotID = self.slotID or 1
    PanelTemplates_SetTab(f, self.tab)
    self:DrawHeader()
    self:DrawSlots()

    local slotTab, statsTab = self.tab == TAB_SLOT, self.tab == TAB_STATS
    local searching = slotTab and (self.results ~= nil or self.enchantSlot ~= nil)
    f.search:SetShown(slotTab)
    local hint = f.search.Instructions             -- SearchBoxTemplate's grey hint text
    if type(hint) == "table" and hint.SetText then
        hint:SetText(self.enchantSlot and "Search enchants" or gs("SEARCH", "Search"))
    end
    f.slotOnly:SetShown(slotTab)
    f.noteLabel:SetShown(slotTab and not searching)
    local planned = slotTab and not searching and QM.Wishlist:Get(self.key, self.slotID)[1]
    f.mapButton.place = planned and QM.Map:For(planned, self.key) or nil
    f.mapButton:SetShown(planned and #QM.Sources:Entries(planned, self.key) > 0 or false)
    f.mapButton:SetEnabled(f.mapButton.place ~= nil)
    -- "Use equipped" when something is equipped there that isn't planned.
    local c = QM.db.chars[self.key]
    local worn = c and c.equipped and c.equipped[self.slotID]
    f.useEquipped:SetShown(slotTab and not searching and worn ~= nil and worn ~= planned)
    f.useEquipped:ClearAllPoints()
    if f.mapButton:IsShown() then
        f.useEquipped:SetPoint("LEFT", f.mapButton, "RIGHT", 6, 0)
    else
        f.useEquipped:SetPoint("BOTTOMLEFT", RIGHT_X + 6, 76)
    end
    f.note:SetShown(slotTab and not searching)
    f.statHead:SetShown(statsTab)
    f.talents:SetShown(statsTab)
    f.slotOnly:SetChecked(QM.db.settings.searchSlotOnly)
    for _, r in ipairs(f.statRows) do r:SetShown(false) end
    f.heading:ClearAllPoints()
    f.heading:SetPoint("TOPLEFT", RIGHT_X + 4, MAIN_Y)
    f.heading:SetPoint("RIGHT", statsTab and -140 or -18, 0)   -- clear of the talents box
    f.heading:SetWordWrap(false)

    local slotName = QM.Slots:Name(self.slotID)
    local planName = QM.Plans:Active(self.key).name
    if statsTab then
        self.items = {}
        self:DrawList(LIST_Y)
        f.heading:SetText("Stats now and with the plan \"" .. planName .. "\"")
        self:DrawStats()
        return
    end
    if slotTab and self.enchantSlot then
        self.items = self:EnchantItems()
        f.heading:SetText("Enchant: " .. slotName)
        f.info:SetText(QM.Enchants.scanning and "|cff999999The list of enchants is still loading.|r"
            or ((#(f.search:GetText() or "") < 2)
                and "|cff999999Search by name or stat, for example \"Strength\" or \"Crusader\". "
                    .. "Select a gear slot to go back.|r"
                or "|cff999999Click an enchant to plan it. Select a gear slot to go back.|r"))
    elseif searching then
        self.items = self:SearchItems()
        local where = QM.db.settings.searchSlotOnly and (" for " .. slotName) or ""
        f.heading:SetText(#self.items .. " found" .. where .. (self.searching and "…" or ""))
        f.info:SetText(self:SearchInfo())
    elseif slotTab then
        self.items = self:SlotItems()
        f.heading:SetText(slotName)
        f.info:SetText(self:SlotInfo())
        if not f.note:HasFocus() then f.note:SetText(QM.Plans:Note(self.key, self.slotID) or "") end
    elseif self.tab == TAB_GEAR then
        self.items = self:GearItems()
        f.heading:SetText("Gear in the plan \"" .. planName .. "\"")
        f.info:SetText(#self.items == 0 and "No items planned yet. Select a slot on the character to plan it."
            or "|cff999999Struck through: owned. Click an item to open its slot.|r")
    elseif self.tab == TAB_FARM then
        self.items = self:FarmItems()
        f.heading:SetText("Still to get for the plan \"" .. planName .. "\"")
        f.info:SetText(#self.items == 0 and "You own every planned item." or "")
    else
        self.items = self:AltsItems()
        f.heading:SetText("Gear to pass between your characters")
        f.info:SetText(#self.items == 0
            and "None of your Bind on Equip items is planned by another of your characters."
            or "Only Bind on Equip items that have not been equipped can be passed on. Mail works between "
                .. "characters of the same ruleset and faction; otherwise use the Warband bank, if available.")
    end
    self.offset = math.max(0, math.min(self.offset, #self.items - self:RowCount()))
    self:DrawList(LIST_Y)
end

function W:SetShown(show)
    self:Build()
    self.frame:SetShown(show)
    if show then self:Refresh() end
end

function W:Toggle()
    self:Build()
    self:SetShown(not self.frame:IsShown())
end

-- --------------------------------------------------------------------------
-- Events
-- --------------------------------------------------------------------------

function W:OnLoad()
    QM.copyDefaults({ window = { point = { "CENTER", "UIParent", "CENTER", 0, 40 } },
        settings = { searchSlotOnly = true } }, QM.db)
end

function W:OnLogin()
    self.key = QM.me
    local function redraw() self:Refresh() end
    QM:Listen("WISHLIST_CHANGED", redraw)
    QM:Listen("INVENTORY_CHANGED", redraw)
    QM:Listen("STATS_CHANGED", redraw)
    QM:Listen("SOURCES_CHANGED", redraw)
    -- Gear changed: the model's "worn" look changed too.
    QM:Listen("INVENTORY_CHANGED", function()
        if self.frame then self.frame.model.dressed = nil end
    end)
    -- New item names learned: add matches to the open search, once a second.
    QM:Listen("INDEX_CHANGED", function()
        if self.indexQueued or not (self.frame and self.frame:IsShown()) then return end
        self.indexQueued = true
        C_Timer.After(1, function()
            self.indexQueued = false
            self:MergeLearned()
        end)
    end)
    -- Item names arrive one by one; redraw once after a burst.
    QM:On("GET_ITEM_INFO_RECEIVED", function()
        if self.redrawQueued or not (self.frame and self.frame:IsShown()) then return end
        self.redrawQueued = true
        C_Timer.After(0.2, function()
            self.redrawQueued = false
            self:Refresh()
        end)
    end)
    -- Shift-click an item anywhere while the search box has focus: search it.
    if ChatFrameUtil and ChatFrameUtil.InsertLink and hooksecurefunc then
        hooksecurefunc(ChatFrameUtil, "InsertLink", function(link)
            local box = self.frame and self.frame:IsShown() and self.frame.search
            if box and box:HasFocus() and type(link) == "string" and link:find("|Hitem:", 1, true) then
                box:SetText(link)
                self:RunSearch()
            end
        end)
    end
end
