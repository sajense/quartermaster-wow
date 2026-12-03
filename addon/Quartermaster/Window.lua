-- Quartermaster: the wishlist window.
--
--   +---------------------------------------------------------------+
--   | [Huntress v]   11 of 16 slots · 69%  [=========      ]         |
--   |  Head        Hands      | [search........] [x] This slot only |
--   |  Neck        Waist      |  results, or the selected slot's    |
--   |  Shoulder    Legs       |  BiS and alternatives, or alts' BoE     |
--   |  Back        Feet       |                                     |
--   |  Chest       Finger 1   |  where to get it / stat changes     |
--   |  Wrist       Finger 2   |                                     |
--   |  Main Hand   Trinket 1  |                                     |
--   |  Off Hand    Trinket 2  |                                     |
--   |  Ranged                 |              [BoE for alts (2)]     |
--   +---------------------------------------------------------------+
--
-- Slots: click to select (the right side follows), drop an item on one to
-- make it the BiS. Right side: type to search (shift-click an item into
-- the box), click a result to make it the BiS, right-click for a alternative.
-- With the box empty it shows the selected slot: click a alternative to make it
-- the BiS, right-click to remove it. Any character can be viewed and
-- edited from any other.
--
-- Plain frames on Blizzard's templates, handed to Forever's gamepad
-- navigation like DeckHand's window; the character list is a Choice.lua
-- list, since Blizzard's menus get blocked when add-ons open them in
-- gamepad mode.

local _, QM = ...
local W = QM:RegisterModule("Window", {})

local WIDTH, HEIGHT = 700, 500
local SLOT_W, SLOT_H, SLOT_GAP = 200, 40, 3
local LEFT_X, SLOTS_Y = 16, -76
local RIGHT_X = LEFT_X + 2 * SLOT_W + 24
local RIGHT_W = WIDTH - RIGHT_X - 16
local LIST_ROWS, ROW_H = 8, 36
local LIST_Y = -60

-- Paper-doll order: left column, then right column.
W.COLUMNS = {
    { 1, 2, 3, 15, 5, 9, 16, 17, 18 },
    { 10, 6, 7, 8, 11, 12, 13, 14 },
}

-- Empty-slot art, from the game's own paper doll.
local SLOT_NAMES = {
    [1] = "HeadSlot", [2] = "NeckSlot", [3] = "ShoulderSlot", [15] = "BackSlot", [5] = "ChestSlot",
    [9] = "WristSlot", [10] = "HandsSlot", [6] = "WaistSlot", [7] = "LegsSlot", [8] = "FeetSlot",
    [11] = "Finger0Slot", [12] = "Finger1Slot", [13] = "Trinket0Slot", [14] = "Trinket1Slot",
    [16] = "MainHandSlot", [17] = "SecondaryHandSlot", [18] = "RangedSlot",
}

local function emptyIcon(slotID)
    local ok, _, texture = pcall(GetInventorySlotInfo, SLOT_NAMES[slotID])
    return ok and texture or "Interface\\PaperDoll\\UI-Backpack-EmptySlot"
end

-- Name, quality and icon for an item, cached or not. The game loads item
-- names on demand; GET_ITEM_INFO_RECEIVED redraws when one arrives.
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
-- Building
-- --------------------------------------------------------------------------

local function newItemButton(parent, name, width, height)
    local b = CreateFrame("Button", name, parent)
    b:SetSize(width, height)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(height - 6, height - 6)
    b.icon:SetPoint("LEFT", 3, 0)
    b.border = b:CreateTexture(nil, "OVERLAY")
    b.border:SetTexture("Interface\\Common\\WhiteIconFrame")
    b.border:SetAllPoints(b.icon)
    b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 6, -2)
    b.name:SetPoint("RIGHT", -4, 0)
    b.name:SetJustifyH("LEFT")
    b.name:SetWordWrap(false)
    b.sub = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    b.sub:SetPoint("BOTTOMLEFT", b.icon, "BOTTOMRIGHT", 6, 2)
    b.sub:SetPoint("RIGHT", -4, 0)
    b.sub:SetJustifyH("LEFT")
    b.sub:SetWordWrap(false)
    b.selected = b:CreateTexture(nil, "BACKGROUND")
    b.selected:SetAllPoints()
    b.selected:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    b.selected:SetBlendMode("ADD")
    b.selected:SetAlpha(0.6)
    b.selected:Hide()
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

-- Show an item in a button: icon, quality border, coloured name.
local function showItem(b, itemID)
    local name, quality, icon = W:ItemInfo(itemID)
    b.icon:SetTexture(icon)
    b.icon:SetDesaturated(false)
    b.border:SetVertexColor(qualityColor(quality))
    b.border:Show()
    b.name:SetText(name)
    b.name:SetTextColor(qualityColor(quality))
end

-- The item tooltip plus where to get it and what it would change.
function W:ItemTooltip(owner, itemID, extra)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(itemID)
    for _, l in ipairs(QM.Sources:Get(itemID)) do
        GameTooltip:AddLine(l.text, 0.6, 0.8, 1, true)
    end
    local _, _, _, link = self:ItemInfo(itemID)
    if link then
        for _, c in ipairs(QM.Compare:ForChar(self.key, link)) do
            if #c.delta > 0 then
                GameTooltip:AddLine("vs " .. QM.Slots:Name(c.slotID) .. ": " .. QM.Compare:Format(c.delta, 4), 1, 1, 1)
            end
        end
    end
    if extra then GameTooltip:AddLine(extra, 0.5, 0.5, 0.5, true) end
    GameTooltip:Show()
end

-- The item on the cursor, if any (dragged from bags, the character
-- sheet, a loot window, ...).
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

function W:BuildSlots(f)
    f.slots = {}
    for col, ids in ipairs(self.COLUMNS) do
        for row, slotID in ipairs(ids) do
            local b = newItemButton(f, "QuartermasterSlot" .. slotID, SLOT_W, SLOT_H)
            b:SetPoint("TOPLEFT", LEFT_X + (col - 1) * (SLOT_W + 8), SLOTS_Y - (row - 1) * (SLOT_H + SLOT_GAP))
            b.slotID = slotID
            b.backups = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            b.backups:SetPoint("TOPRIGHT", -4, -3)
            b:SetScript("OnClick", function(btn)
                if W:DropOnSlot(btn.slotID) then return end
                W:Select(btn.slotID)
            end)
            b:SetScript("OnReceiveDrag", function(btn) W:DropOnSlot(btn.slotID) end)
            b:SetScript("OnEnter", function(btn)
                local pick = QM.Wishlist:Get(W.key, btn.slotID)[1]
                if pick then
                    W:ItemTooltip(btn, pick, "Click: show BiS and alternatives. Drop an item here to make it the BiS.")
                else
                    GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
                    GameTooltip:SetText(QM.Slots:Name(btn.slotID))
                    GameTooltip:AddLine("Empty. Search on the right, or drop an item here.", 1, 1, 1, true)
                    GameTooltip:Show()
                end
            end)
            f.slots[slotID] = b
        end
    end
end

function W:BuildHeader(f)
    local who = CreateFrame("Button", "QuartermasterCharacter", f, "UIPanelButtonTemplate")
    who:SetSize(170, 22)
    who:SetPoint("TOPLEFT", LEFT_X, -30)
    QM.Choice.Attach(who, function(_, root)
        root:CreateTitle("Show the wishlist of")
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

    f.progress = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.progress:SetPoint("LEFT", who, "RIGHT", 14, 0)
    f.bar = CreateFrame("StatusBar", nil, f)
    f.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    f.bar:SetStatusBarColor(0.83, 0.63, 0.09)
    f.bar:SetMinMaxValues(0, 1)
    f.bar:SetSize(2 * SLOT_W + 8, 6)
    f.bar:SetPoint("TOPLEFT", LEFT_X, -58)
    f.bar.bg = f.bar:CreateTexture(nil, "BACKGROUND")
    f.bar.bg:SetAllPoints()
    f.bar.bg:SetColorTexture(0, 0, 0, 0.5)
end

function W:BuildRight(f)
    local box = CreateFrame("EditBox", "QuartermasterSearch", f, "SearchBoxTemplate")
    box:SetSize(RIGHT_W - 110, 20)
    box:SetPoint("TOPLEFT", RIGHT_X + 6, -32)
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
        W:QueueSearch()
    end)
    only.label = only:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    only.label:SetPoint("LEFT", only, "RIGHT", 0, 1)
    only.label:SetText("This slot")
    f.slotOnly = only

    f.heading = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.heading:SetPoint("TOPLEFT", RIGHT_X + 4, LIST_Y + 2)
    f.heading:SetPoint("RIGHT", -16, 0)
    f.heading:SetJustifyH("LEFT")

    f.rows = {}
    for i = 1, LIST_ROWS do
        local b = newItemButton(f, "QuartermasterRow" .. i, RIGHT_W, ROW_H)
        b:SetPoint("TOPLEFT", RIGHT_X, LIST_Y - 16 - (i - 1) * ROW_H)
        b:SetScript("OnClick", function(btn, mouse)
            local item = btn.item
            if item and item.onClick then item.onClick(mouse) end
        end)
        b:SetScript("OnEnter", function(btn)
            local item = btn.item
            if item then W:ItemTooltip(btn, item.itemID, item.hint) end
        end)
        f.rows[i] = b
    end
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta) W:Scroll(delta < 0 and 1 or -1) end)

    f.info = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.info:SetPoint("LEFT", RIGHT_X + 4, 0)
    f.info:SetPoint("RIGHT", -16, 0)
    f.info:SetJustifyH("LEFT")
    f.info:SetJustifyV("TOP")
    f.info:SetSpacing(2)

    f.altsButton = CreateFrame("Button", "QuartermasterAltsButton", f, "UIPanelButtonTemplate")
    f.altsButton:SetSize(RIGHT_W - 8, 22)
    f.altsButton:SetPoint("BOTTOMLEFT", RIGHT_X + 4, 14)
    f.altsButton:SetScript("OnClick", function() W:SetMode(W.mode == "alts" and "slot" or "alts") end)
end

function W:Build()
    if self.frame then return end
    local f = CreateFrame("Frame", "QuartermasterFrame", UIParent, "ButtonFrameTemplate")
    self.frame = f
    f:SetSize(WIDTH, HEIGHT)
    local p = QM.db.window.point
    f:SetPoint(p[1], p[2], p[3], p[4], p[5])
    f:SetFrameStrata("HIGH")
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
        GameTooltip:Hide()
    end)
    -- Escape closes it, like the game's own windows.
    table.insert(UISpecialFrames, "QuartermasterFrame")

    self:BuildHeader(f)
    self:BuildSlots(f)
    self:BuildRight(f)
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

W.mode = "slot"    -- "slot" (selected slot), "search" (results), "alts"
W.offset = 0

function W:CharLabel(key)
    local c = QM.db.chars[key] or {}
    local label = QM:ShortName(key)
    if c.level then label = label .. " (" .. c.level .. ")" end
    return label
end

function W:ShowChar(key)
    self.key = key
    self.offset = 0
    self:Refresh()
end

function W:Select(slotID)
    self.slotID = slotID
    self.offset = 0
    if self.mode == "alts" then self.mode = "slot" end
    if self.mode == "search" and QM.db.settings.searchSlotOnly then
        self:RunSearch()
    else
        self:Refresh()
    end
end

function W:SetMode(mode)
    self.mode = mode
    self.offset = 0
    self:Refresh()
end

function W:Scroll(step)
    local n = #(self.items or {})
    self.offset = math.max(0, math.min(self.offset + step, n - LIST_ROWS))
    self:DrawList()
end

-- Search as you type, a moment after the last key.
function W:QueueSearch()
    self.searchGen = (self.searchGen or 0) + 1
    local gen = self.searchGen
    C_Timer.After(0.25, function()
        if gen == self.searchGen then self:RunSearch() end
    end)
end

function W:RunSearch()
    local f = self.frame
    local text = f and f.search:GetText() or ""
    if #text < 2 and not QM.Search:ParseItem(text) then
        self.results = nil
        if self.mode == "search" then self.mode = "slot" end
        self:Refresh()
        return
    end
    self.mode = "search"
    self.offset = 0
    self.searchNote = nil
    local opts = { slotID = QM.db.settings.searchSlotOnly and self.slotID or nil }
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
-- Drawing
-- --------------------------------------------------------------------------

function W:DrawSlots()
    local f = self.frame
    for _, row in ipairs(QM.Wishlist:Rows(self.key)) do
        local b = f.slots[row.slotID]
        b.selected:SetShown(row.slotID == self.slotID)
        if row.pick then
            showItem(b, row.pick)
            b.sub:SetText(row.slot .. " · " .. QM.Wishlist:StatusText(row.status, row.from))
            b.backups:SetText(#row.items > 1 and ("+" .. (#row.items - 1)) or "")
        else
            b.icon:SetTexture(emptyIcon(row.slotID))
            b.icon:SetDesaturated(true)
            b.border:Hide()
            b.name:SetText(row.slot)
            b.name:SetTextColor(0.5, 0.5, 0.5)
            b.sub:SetText("")
            b.backups:SetText("")
        end
    end
    local total, done, pct = QM.Wishlist:Progress(self.key)
    f.who:SetText(self:CharLabel(self.key))
    f.progress:SetText(total > 0 and string.format("%d of %d BiS farmed · %d%%", done, total, pct)
        or "No BiS chosen yet")
    f.bar:SetValue(total > 0 and done / total or 0)
end

-- Fill the right side's rows from self.items:
-- { { itemID, sub, onClick(mouseButton), hint } }
function W:DrawList()
    local f = self.frame
    local items = self.items or {}
    for i, b in ipairs(f.rows) do
        local item = items[i + self.offset]
        b.item = item
        b:SetShown(item ~= nil)
        if item then
            showItem(b, item.itemID)
            b.sub:SetText(item.sub or "")
        end
    end
    local shown = math.min(LIST_ROWS, #items)
    f.info:ClearAllPoints()
    f.info:SetPoint("TOPLEFT", RIGHT_X + 4, LIST_Y - 24 - shown * ROW_H)
    f.info:SetPoint("RIGHT", -16, 0)
end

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
        local label = i == 1 and "BiS" or ("Alternative " .. (i - 1))
        items[#items + 1] = {
            itemID = itemID,
            sub = label .. " · " .. QM.Wishlist:StatusText(status, from),
            hint = i == 1 and "Right-click: remove" or "Click: make it the BiS. Right-click: remove",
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
    local list = QM.Wishlist:Get(self.key, self.slotID)
    local pick = list[1]
    if not pick then
        return "No BiS for this slot yet. Type a name above, shift-click an item into the box, "
            .. "or drop an item on the slot."
    end
    local lines = {}
    local sources = QM.Sources:Get(pick)
    if #sources > 0 then
        lines[#lines + 1] = "|cffffd100Where to get it|r"
        for _, l in ipairs(sources) do lines[#lines + 1] = l.text end
    else
        lines[#lines + 1] = "|cffffd100Where to get it|r unknown yet: search its name to ask the Adventure Guide."
    end
    local _, _, _, link = self:ItemInfo(pick)
    for _, c in ipairs(link and QM.Compare:ForChar(self.key, link) or {}) do
        if #c.delta > 0 then
            lines[#lines + 1] = "|cffffd100vs " .. QM.Slots:Name(c.slotID) .. "|r " .. QM.Compare:Format(c.delta, 6)
        end
    end
    return table.concat(lines, "\n")
end

function W:SearchItems()
    local key = self.key
    local items = {}
    for _, r in ipairs(self.results or {}) do
        local fits = QM.Slots:ForItem(r.itemID) or {}
        local target = self.slotID
        local ok = false
        for _, s in ipairs(fits) do if s == target then ok = true end end
        if not ok then target = nil end      -- goes in its own slot instead
        local slotName = QM.Slots:Name(target or fits[1] or 0)
        items[#items + 1] = {
            itemID = r.itemID,
            sub = sourceLine(r.itemID, r.drops) or slotName,
            hint = "Click: make it the BiS for " .. slotName .. ". Right-click: add as an alternative",
            onClick = function(mouse)
                local slot, why = QM.Wishlist:Add(key, r.itemID, target, mouse == "RightButton")
                if slot then
                    self.slotID = slot
                    self:Refresh()
                else
                    QM:Print("can't add %s: %s", QM:ItemText(r.itemID), why)
                end
            end,
        }
    end
    return items
end

function W:AltsItems()
    local items = {}
    for _, g in ipairs(QM.Alts:GiveAway(self.key)) do
        items[#items + 1] = {
            itemID = g.itemID,
            sub = string.format("→ %s, %s (%s) by %s", QM:ShortName(g.to), QM.Slots:Name(g.slotID),
                g.rank == 1 and "BiS" or "alternative", g.route),
        }
    end
    for _, w in ipairs(QM.Alts:Waiting(self.key)) do
        items[#items + 1] = {
            itemID = w.itemID,
            sub = string.format("for %s: %s", QM.Slots:Name(w.slotID),
                w.from == "Warband bank" and "in the Warband bank" or ("on " .. QM:ShortName(w.from))),
        }
    end
    return items
end

function W:Refresh()
    local f = self.frame
    if not f or not f:IsShown() then return end
    self.key = self.key or QM.me
    self.slotID = self.slotID or 1
    self:DrawSlots()

    local giveCount = #QM.Alts:GiveAway(self.key)
    f.altsButton:SetText(self.mode == "alts" and "Back to the slot"
        or giveCount > 0 and string.format("BoE for your other characters (%d)", giveCount)
        or "Gear between your characters")

    local slotName = QM.Slots:Name(self.slotID)
    if self.mode == "search" then
        self.items = self:SearchItems()
        local where = QM.db.settings.searchSlotOnly and (" for " .. slotName) or ""
        f.heading:SetText(#self.items .. " found" .. where .. (self.searching and "…" or ""))
        f.info:SetText(self.searchNote and ("|cff999999Boss drops not searched: " .. self.searchNote .. "|r") or "")
    elseif self.mode == "alts" then
        self.items = self:AltsItems()
        f.heading:SetText("Gear to pass between characters")
        f.info:SetText(#self.items == 0 and "Nothing to pass on: no unbound (BoE) gear that another character wants."
            or "Unbound gear only (BoE not yet equipped). Mail works within the same ruleset and faction; "
                .. "otherwise only the Warband bank, if your account has one.")
    else
        self.items = self:SlotItems()
        f.heading:SetText(slotName)
        f.info:SetText(self:SlotInfo())
    end
    self.offset = math.max(0, math.min(self.offset, #self.items - LIST_ROWS))
    self:DrawList()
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
