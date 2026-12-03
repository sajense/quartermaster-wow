std = "lua51"
max_line_length = 120
self = false  -- methods often ignore self

files["addon/Quartermaster"] = {
    globals = {
        "Quartermaster",
        "QuartermasterDB",
        "QuartermasterItems",
        "QuartermasterSources",
        "Quartermaster_OnCompartmentClick",
        "Quartermaster_OnCompartmentEnter",
        "Quartermaster_OnCompartmentLeave",
        "SLASH_QUARTERMASTER1",
        "SLASH_QUARTERMASTER2",
        "SlashCmdList",
    },
    read_globals = {
        "ButtonFrameTemplate_HidePortrait",
        "C_AddOns",
        "C_Container",
        "C_Item",
        "C_Secrets",
        "C_Timer",
        "ChatFrameUtil",
        "ClearCursor",
        "CR_HIT_MELEE",
        "CR_HIT_RANGED",
        "CR_HIT_SPELL",
        "CreateFrame",
        "EJ_ClearSearch",
        "EJ_GetEncounterInfo",
        "EJ_GetInstanceInfo",
        "EJ_GetNumSearchResults",
        "EJ_GetSearchResult",
        "EJ_IsSearchFinished",
        "EJ_SetSearch",
        "Enum",
        "GamepadMode", -- qm:forever-only
        "GameTooltip",
        "GetCombatRating",
        "GetCombatRatingBonus",
        "GetCombatRatingBonusForCombatRatingValue",
        "GetCursorInfo",
        "GetHitModifier",
        "GetInventoryItemID",
        "GetInventoryItemLink",
        "GetInventorySlotInfo",
        "GetNormalizedRealmName",
        "GetRangedHitModifier",
        "GetServerTime",
        "GetSpellHitModifier",
        "hooksecurefunc",
        "InCombatLockdown",
        "issecretvalue",
        "PanelTemplates_SetNumTabs",
        "PanelTemplates_SetTab",
        "TooltipDataProcessor",
        "UIParent",
        "UISpecialFrames",
        "UnitClass",
        "UnitFactionGroup",
        "UnitFullName",
        "UnitLevel",
        "UnitName",
        "wipe",
    },
}

files["addon/Quartermaster/Data"] = {
    max_line_length = false,
}

files["addon/tests"] = {
    globals = { "_G" },
}
