-- Quartermaster: right-click a slot on the game's character page to plan it.
--
-- Hooks (after Blizzard's own handlers, changing nothing of theirs) the
-- character page's slot buttons: right-click opens Quartermaster on that
-- slot for the character you're playing, and the slot's tooltip says so.
-- Setting: Options > AddOns > Quartermaster.

local _, QM = ...
local Page = QM:RegisterModule("CharacterPage", {})

local SLOT_BUTTONS = {
    [1] = "CharacterHeadSlot", [2] = "CharacterNeckSlot", [3] = "CharacterShoulderSlot",
    [15] = "CharacterBackSlot", [5] = "CharacterChestSlot", [9] = "CharacterWristSlot",
    [10] = "CharacterHandsSlot", [6] = "CharacterWaistSlot", [7] = "CharacterLegsSlot",
    [8] = "CharacterFeetSlot", [11] = "CharacterFinger0Slot", [12] = "CharacterFinger1Slot",
    [13] = "CharacterTrinket0Slot", [14] = "CharacterTrinket1Slot", [16] = "CharacterMainHandSlot",
    [17] = "CharacterSecondaryHandSlot", [18] = "CharacterRangedSlot",
}
Page.SLOT_BUTTONS = SLOT_BUTTONS

local function on() return QM.db.settings.slotClick ~= false end

function Page:Open(slotID)
    QM.Window:SetShown(true)
    QM.Window:ShowChar(QM.me)
    QM.Window:Select(slotID)
end

function Page:Hook()
    for slotID, name in pairs(SLOT_BUTTONS) do
        local b = _G[name]
        if b and b.HookScript and not b.quartermasterHooked then
            b.quartermasterHooked = true
            b:HookScript("OnClick", function(_, mouse)
                if mouse == "RightButton" and on() and not IsModifierKeyDown() and not InCombatLockdown() then
                    Page:Open(slotID)
                end
            end)
            b:HookScript("OnEnter", function()
                if not on() or not GameTooltip:IsShown() then return end
                local planned = QM.Wishlist:Get(QM.me, slotID)[1]
                if planned then
                    GameTooltip:AddLine("Planned: " .. QM:ItemText(planned), 0.83, 0.63, 0.09)
                end
                GameTooltip:AddLine("Right-click: plan this slot (Quartermaster)", 0.5, 0.5, 0.5)
                GameTooltip:Show()
            end)
        end
    end
end

function Page:OnLogin()
    self:Hook()
end
