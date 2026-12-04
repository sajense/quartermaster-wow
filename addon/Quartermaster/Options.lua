-- Quartermaster: settings page (Options -> AddOns -> Quartermaster).
-- Blizzard's own settings controls, so it also works with gamepad
-- navigation (as Stormglass's).

local _, QM = ...
local O = QM:RegisterModule("Options", {})

local VAR_PREFIX = "QUARTERMASTER_"
O.MIN_SCALE, O.MAX_SCALE = 70, 150
local function var(name) return VAR_PREFIX .. name end
local KEYS = {}

function O.Refresh()
    if not Settings or not Settings.NotifyUpdate then return end
    for _, k in ipairs(KEYS) do Settings.NotifyUpdate(var(k)) end
end

-- Change a setting from anywhere (window checkbox, slash command) and keep
-- the settings page in step.
function O:Set(name, value)
    QM.db.settings[name] = value
    if name == "scale" and QM.Window then QM.Window:ApplyScale() end
    QM:Fire("STATS_CHANGED")
    QM:Fire("WISHLIST_CHANGED")
    self.Refresh()
end

function O:Build()
    if self.category or not Settings or not Settings.RegisterVerticalLayoutCategory then return end
    local category = Settings.RegisterVerticalLayoutCategory("Quartermaster")
    self.category = category
    local s = QM.db.settings

    local function checkbox(key, field, label, tooltip)
        KEYS[#KEYS + 1] = key
        local setting = Settings.RegisterProxySetting(category, var(key), Settings.VarType.Boolean, label,
            true, function() return s[field] ~= false end, function(v) O:Set(field, v and true or false) end)
        Settings.CreateCheckbox(category, setting, tooltip)
    end

    checkbox("TALENTS", "includeTalents", "Stats from the character page",
        "On: the Stats tab starts from your character page (talents, race and buffs included), "
        .. "and plans add the gear change on top. Off: only what the gear itself adds up to, "
        .. "and hit from gear only.")
    checkbox("TOOLTIP", "tooltip", "Planned-by lines on item tooltips",
        "Shows \"Planned by <character>: <slot>\" on items that any of your characters has in a plan.")
    checkbox("TOOLTIP_SELF", "tooltipSelf", "Include your own character in those lines")
    checkbox("SLOT_ONLY", "searchSlotOnly", "Search only the selected slot",
        "Same as the \"This slot\" box by the search field.")
    checkbox("TOAST", "toast", "Toast when you get a planned item",
        "When an item planned by one of your characters arrives in your bags (looted, bought or received by mail).")
    checkbox("SLOT_CLICK", "slotClick", "Right-click character page slots to plan them",
        "Right-click a slot on the game's character page to open Quartermaster on that slot.")

    -- Window size, in percent.
    KEYS[#KEYS + 1] = "SCALE"
    local scale = Settings.RegisterProxySetting(category, var("SCALE"), Settings.VarType.Number, "Window size",
        110, function() return s.scale or 110 end, function(v) O:Set("scale", v) end)
    if Settings.CreateSliderOptions and Settings.CreateSlider then
        local options = Settings.CreateSliderOptions(O.MIN_SCALE, O.MAX_SCALE, 5)
        if MinimalSliderWithSteppersMixin then
            options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(v) return v .. "%" end)
        end
        Settings.CreateSlider(category, scale, options,
            "The size of the Quartermaster window. Also: /qm scale <percent>.")
    end

    Settings.RegisterAddOnCategory(category)
end

function O:Open()
    -- Opening the settings panel from add-on code is restricted in combat.
    if not self.category or InCombatLockdown() then return false end
    Settings.OpenToCategory(self.category:GetID())
    return true
end

function O:OnLogin()
    self:Build()
end
