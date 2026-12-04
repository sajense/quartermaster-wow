-- Quartermaster: slash commands (/quartermaster or /qm). Until the window
-- lands (phase 2, see docs/plan.md), these are the way in.

local _, QM = ...

-- An item as chat text: its link when the game has it cached, otherwise
-- the bundled name, otherwise the ID.
function QM:ItemText(itemID)
    local _, link = C_Item.GetItemInfo(itemID)
    if link then return link end
    local e = QM.Search:Entry(itemID)
    return e and ("[" .. e.name .. "]") or ("item " .. itemID)
end

local function statusText(status, from) return QM.Wishlist:StatusText(status, from) end

local function showHelp()
    QM:Print("commands:")
    print("  /qm - open or close the window")
    print("  /qm list [name] - the active plan in chat (yours, or another character's)")
    print("  /qm plans - your plans; /qm plan <name or number> - switch plan")
    print("  /qm stats - what your plan changes")
    print("  /qm options - settings; /qm talents on|off - include talents, race and buffs in stats")
    print("  /qm add <item link or ID> [slot] - plan it for that slot")
    print("  /qm alternative <item link or ID> [slot] - add it as an alternative")
    print("  /qm remove <item link or ID>")
    print("  /qm search <name> - find items (shift-click a result into /qm add)")
    print("  /qm where <item> - where to get it; /qm note <item> <text> - your own note")
    print("  /qm sources - what's been learned about where gear comes from")
    print("  /qm map <item> - its source on the map (dungeon entrance, vendor, quest giver)")
    print("  /qm compare <item> - stats vs what you wear")
    print("  /qm alts - BoE gear for your other characters, and gear waiting on them")
    print("  /qm export | import <text> - share a list")
end

local commands = {}
commands.help = showHelp

local function findChar(name)
    if not name or name == "" then return QM.me end
    name = name:lower()
    for key in pairs(QM.db.chars) do
        if key:lower() == name or key:lower():match("^(.-)%-") == name then return key end
    end
    return nil
end

commands.toggle = function() QM.Window:Toggle() end
commands.show = function() QM.Window:SetShown(true) end
commands.hide = function() QM.Window:SetShown(false) end

commands.list = function(arg)
    local key = findChar(arg)
    if not key then QM:Print("no character called %s (log in on it once)", arg) return end
    local total, done, pct = QM.Wishlist:Progress(key)
    QM:Print("%s: %d of %d planned items owned (%d%%)", QM:ColoredName(key), done, total, pct)
    for _, row in ipairs(QM.Wishlist:Rows(key)) do
        if row.pick then
            local backups = #row.items > 1 and string.format(" +%d alternative%s", #row.items - 1,
                #row.items > 2 and "s" or "") or ""
            print(string.format("  %s: %s %s%s", row.slot, QM:ItemText(row.pick),
                statusText(row.status, row.from), backups))
        end
    end
    if total == 0 then print("  empty: /qm add <item> or /qm search <name>") end
end

local function addItem(arg, asBackup)
    local idText, slotText = arg:match("^(.-|h|r)%s*(.*)$")
    if not idText then idText, slotText = arg:match("^(%S+)%s*(.*)$") end
    local itemID = QM.Search:ParseItem(idText)
    if not itemID then QM:Print("usage: /qm add <item link or ID> [slot]") return end
    local slotID = QM.Slots:Parse(slotText)
    if slotText and slotText ~= "" and not slotID then QM:Print("unknown slot %s", slotText) return end
    local slot, at = QM.Wishlist:Add(QM.me, itemID, slotID, asBackup)
    if not slot then QM:Print("can't add %s: %s", QM:ItemText(itemID), at) return end
    QM:Print("%s: %s %s", QM.Slots:Name(slot), QM:ItemText(itemID),
        at == 1 and "is planned" or ("is alternative " .. (at - 1)))
end

commands.add = function(arg) addItem(arg, false) end
commands.alternative = function(arg) addItem(arg, true) end
commands.backup = commands.alternative

commands.remove = function(arg)
    local itemID = QM.Search:ParseItem(arg)
    if itemID and QM.Wishlist:Remove(QM.me, itemID) then
        QM:Print("removed %s", QM:ItemText(itemID))
    else
        QM:Print("not on your list: %s", arg)
    end
end

commands.search = function(arg)
    if not arg or #arg < 2 then QM:Print("usage: /qm search <name>") return end
    local shown = {}
    QM.Search:Run(arg, { faction = QM:Char().faction }, function(results, done, note)
        for _, r in ipairs(results) do
            if not shown[r.itemID] then
                shown[r.itemID] = true
                local where = ""
                if r.drops and r.drops[1] then
                    where = " - " .. (r.drops[1].boss or "?") .. ", " .. (r.drops[1].instance or "?")
                end
                print(string.format("  %s%s", r.link or QM:ItemText(r.itemID), where))
            end
        end
        if not done then return end
        if next(shown) == nil then QM:Print("nothing found for %s", arg) end
        if not QM.Index:Done() then
            local part, count = QM.Index:Progress()
            QM:Print("(item names are still loading: %d%%, %d items so far)", math.floor(part * 100), count)
        end
        if note and note ~= "replaced by a newer search" then QM:Print("(boss drops not searched: %s)", note) end
    end)
end

commands.where = function(arg)
    local itemID = QM.Search:ParseItem(arg)
    if not itemID then QM:Print("usage: /qm where <item link or ID>") return end
    local lines = QM.Sources:Get(itemID)
    if #lines == 0 then
        QM:Print("%s: source unknown. Sources come from AtlasLoot (if installed), the Adventure Guide, and "
            .. "vendors, quests and loot you have seen. Use /qm note to add your own.", QM:ItemText(itemID))
        return
    end
    QM:Print("%s:", QM:ItemText(itemID))
    for _, l in ipairs(lines) do print("  " .. l.text) end
end

commands.map = function(arg)
    local itemID = QM.Search:ParseItem(arg)
    if not itemID then QM:Print("usage: /qm map <item link or ID>") return end
    local place = QM.Map:For(itemID)
    if not place then
        QM:Print("%s: no map location known yet (known: dungeon entrances, and sources you have seen)",
            QM:ItemText(itemID))
        return
    end
    local ok, why = QM.Map:Show(place)
    if ok and place.zoneOnly then
        QM:Print("%s: the game's maps don't mark the entrance; showing %s.", place[4], place.zoneOnly)
    elseif ok then
        QM:Print(why and "Map pin placed: %s" or "Map pin placed: %s. Open the world map to see it.", place[4])
    else
        QM:Print("Can't place a map pin: %s", why)
    end
end

commands.sources = function()
    QM:Print(QM.AtlasLoot:Status())
    print("  " .. QM.Journal:WalkStatus())
    local n, items = 0, 0
    for _, list in pairs(QM.db.found) do n, items = n + #list, items + 1 end
    print(string.format("  seen in game: %d sources for %d items (vendors, quest rewards, loot)", n, items))
    local part, count = QM.Index:Progress()
    print(string.format("  item names: %d known, %d%% looked through", count, math.floor(part * 100)))
    local guide = 0
    for _ in pairs(QM.Map:JournalIDs()) do guide = guide + 1 end
    print(string.format("  map: %d dungeon and raid entrances marked on the game's maps; %d instances in the "
        .. "Adventure Guide; %d dungeon maps in the game (their zones are used when the entrance isn't marked)",
        QM.Map:Entrances().count, guide, QM.Map:DungeonMaps().count))
end

commands.note = function(arg)
    local idText, text = arg:match("^(.-|h|r)%s*(.*)$")
    if not idText then idText, text = arg:match("^(%S+)%s*(.*)$") end
    local itemID = QM.Search:ParseItem(idText)
    if not itemID then QM:Print("usage: /qm note <item> <text>") return end
    QM.Sources:SetNote(itemID, text)
    QM:Print("%s %s", text ~= "" and "noted" or "note cleared for", QM:ItemText(itemID))
end

commands.compare = function(arg)
    local itemID = QM.Search:ParseItem(arg)
    if not itemID then QM:Print("usage: /qm compare <item link>") return end
    -- Just the link: text after it would break the stat lookup.
    local link = arg:match("|c[^|]*|H.-|h.-|h|r") or arg:match("|H.-|h.-|h")
        or select(2, C_Item.GetItemInfo(itemID))
    if not link then QM:Print("The item is still loading. Try again in a moment.") return end
    for _, c in ipairs(QM.Compare:ForChar(QM.me, link)) do
        local text = #c.delta > 0 and QM.Compare:Format(c.delta) or "no stat change"
        QM:Print("%s vs %s: %s", QM.Slots:Name(c.slotID), c.equippedLink or "empty", text)
    end
end

commands.alts = function()
    local give = QM.Alts:GiveAway(QM.me)
    local waiting = QM.Alts:Waiting(QM.me)
    if #give == 0 and #waiting == 0 then QM:Print("nothing to pass between your characters") return end
    for _, g in ipairs(give) do
        QM:Print("%s for %s (%s, %s) by %s", QM:ItemText(g.itemID), QM:ColoredName(g.to),
            QM.Slots:Name(g.slotID), g.rank == 1 and "planned" or "alternative", g.route)
    end
    for _, w in ipairs(waiting) do
        QM:Print("%s for your %s is %s", QM:ItemText(w.itemID), QM.Slots:Name(w.slotID),
            w.from == "Warband bank" and "in the Warband bank" or ("on " .. QM:ColoredName(w.from)))
    end
end

commands.plans = function()
    local active = QM.Plans:ActiveIndex(QM.me)
    for i, p in ipairs(QM.Plans:List(QM.me)) do
        print(string.format("  %d. %s%s", i, p.name, i == active and " (active)" or ""))
    end
end

commands.plan = function(arg)
    local plans = QM.Plans:List(QM.me)
    local index = tonumber(arg)
    if not index then
        for i, p in ipairs(plans) do
            if p.name:lower() == (arg or ""):lower() then index = i end
        end
    end
    if not index or not plans[index] then QM:Print("no plan %s, see /qm plans", arg or "") return end
    QM.Plans:SetActive(QM.me, index)
    QM:Print("plan: %s", plans[index].name)
end

commands.stats = function()
    local rows = QM.Stats:Rows(QM.me)
    if #rows == 0 then QM:Print("no item stats yet") return end
    QM:Print("%s: now -> plan", QM.Plans:Active(QM.me).name)
    print("  " .. (QM.Hit:Line(QM.me)))
    local xline = QM.Hit:ExpertiseLine(QM.me)
    if xline then print("  " .. xline) end
    for _, r in ipairs(rows) do
        print(string.format("  %s%s: %s -> %s%s", r.focus and "* " or "", r.label, QM.Stats:Format(r.now),
            QM.Stats:Format(r.plan), r.delta ~= 0 and (" (" .. QM.Stats:Format(r.delta, true) .. ")") or ""))
    end
end

commands.options = function()
    if not QM.Options:Open() then QM:Print("open Options > AddOns > Quartermaster (not available in combat)") end
end

commands.talents = function(arg)
    arg = (arg or ""):lower()
    if arg ~= "on" and arg ~= "off" then
        QM:Print("talents, race and buffs in stats: %s (/qm talents on|off)",
            QM.Stats:IncludeTalents() and "on" or "off")
        return
    end
    QM.Options:Set("includeTalents", arg == "on")
    QM:Print("talents, race and buffs in stats: %s", arg)
end

commands.export = function()
    QM:Print("copy this: %s", QM.Share:Export(QM.me))
end

commands.import = function(arg)
    local n, skipped = QM.Share:Import(QM.me, arg)
    if not n then QM:Print("import failed: %s", skipped) return end
    local extra = skipped > 0 and string.format(" (%d skipped: wrong slot or repeated)", skipped) or ""
    QM:Print("imported %d items%s", n, extra)
end

function Quartermaster_OnCompartmentClick(_, button)
    if button == "RightButton" then commands.options() else commands.toggle() end
end

function Quartermaster_OnCompartmentEnter(_, frame)
    GameTooltip:SetOwner(frame, "ANCHOR_LEFT")
    GameTooltip:SetText("Quartermaster")
    local total, done, pct = QM.Wishlist:Progress(QM.me)
    GameTooltip:AddLine(string.format("%d of %d planned items owned (%d%%)", done, total, pct), 1, 1, 1)
    GameTooltip:AddLine("Click: open or close", 0.7, 0.7, 0.7)
    GameTooltip:AddLine("Right-click: settings", 0.7, 0.7, 0.7)
    GameTooltip:Show()
end

function Quartermaster_OnCompartmentLeave()
    GameTooltip:Hide()
end

SLASH_QUARTERMASTER1 = "/quartermaster"
SLASH_QUARTERMASTER2 = "/qm"
SlashCmdList.QUARTERMASTER = function(msg)
    local cmd, arg = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()
    if cmd == "" then cmd = "toggle" end
    local fn = commands[cmd]
    if fn then fn(arg) else showHelp() end
end
QM.commands = commands
