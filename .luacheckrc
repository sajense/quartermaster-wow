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
        "C_AddOns",
        "C_Container",
        "C_Item",
        "C_Timer",
        "CreateFrame",
        "EJ_ClearSearch",
        "EJ_GetEncounterInfo",
        "EJ_GetInstanceInfo",
        "EJ_GetNumSearchResults",
        "EJ_GetSearchResult",
        "EJ_IsSearchFinished",
        "EJ_SetSearch",
        "Enum",
        "GameTooltip",
        "GetInventoryItemID",
        "GetInventoryItemLink",
        "GetNormalizedRealmName",
        "GetServerTime",
        "InCombatLockdown",
        "TooltipDataProcessor",
        "UnitClass",
        "UnitFactionGroup",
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
