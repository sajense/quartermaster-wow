-- Quartermaster: report blocked actions.
--
-- When WoW blocks an add-on, the popup doesn't say what was blocked. The
-- ADDON_ACTION_BLOCKED / ADDON_ACTION_FORBIDDEN events do: print it in chat
-- and keep the last few in the saved data, so problems can be pinned down.

local _, QM = ...

local function onBlocked(event, addon, func)
    if addon ~= "Quartermaster" then return end
    local list = QM.db and QM.db.blocked
    if list then
        table.insert(list, 1, {
            event = event,
            func = tostring(func),
            combat = InCombatLockdown() and true or false,
            editMode = false,
            version = QM.version,
        })
        while #list > 5 do table.remove(list) end
    end
    QM:Print("|cffff6060was blocked calling %s%s.|r Please report this.", tostring(func),
        InCombatLockdown() and " (in combat)" or "")
end

QM:On("ADDON_ACTION_BLOCKED", onBlocked)
QM:On("ADDON_ACTION_FORBIDDEN", onBlocked)
