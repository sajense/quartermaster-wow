-- Headless tests for Quartermaster. Run from the repo root:
--   lua addon/tests/run.lua
-- Written for Lua 5.1 (what WoW embeds); also runs on 5.3.

local realPrint = print
package.path = "addon/tests/?.lua;" .. package.path
local wow = require("wow_mock")

local ADDON_DIR = "addon/Quartermaster/"

local function tocFiles()
    local files = {}
    for line in io.lines(ADDON_DIR .. "Quartermaster.toc") do
        if line:match("%.lua%s*$") and not line:match("^#") then
            files[#files + 1] = (line:gsub("%s+$", ""):gsub("\\", "/"))
        end
    end
    return files
end

local ITEMS = {
    [101] = { name = "Backwood Helm", equipLoc = "INVTYPE_HEAD", quality = 3,
              stats = { ITEM_MOD_AGILITY_SHORT = 20, ITEM_MOD_STAMINA_SHORT = 10 } },
    [102] = { name = "Old Cap", equipLoc = "INVTYPE_HEAD", quality = 2,
              stats = { ITEM_MOD_AGILITY_SHORT = 5, ITEM_MOD_STAMINA_SHORT = 12 } },
    [103] = { name = "Cutthroat's Signet", equipLoc = "INVTYPE_FINGER", quality = 3 },
    [104] = { name = "Tarnished Elven Ring", equipLoc = "INVTYPE_FINGER", quality = 3 },
    [105] = { name = "Cape of the Black Baron", equipLoc = "INVTYPE_CLOAK", quality = 3 },
    [106] = { name = "Robe of the Void", equipLoc = "INVTYPE_ROBE", quality = 3 },
    [107] = { name = "Ancient Bone Bow", equipLoc = "INVTYPE_RANGEDRIGHT", quality = 4 },
    [108] = { name = "Blackhand's Breadth", equipLoc = "INVTYPE_TRINKET", quality = 3 },
    [109] = { name = "Linen Cloth", equipLoc = "" },
    [110] = { name = "Black Baron's Belt", equipLoc = "INVTYPE_WAIST", quality = 2 },
}

-- Bundled index entries: { name, inventoryType, quality, itemLevel, requiredLevel, classMask }
local INDEX = {
    [101] = { "Backwood Helm", 1, 3, 63, 58, 0 },
    [102] = { "Old Cap", 1, 2, 30, 25, 0 },
    [105] = { "Cape of the Black Baron", 16, 3, 63, 58, 0 },
    [110] = { "Black Baron's Belt", 6, 2, 50, 45, 1 },       -- warriors only
    [106] = { "Robe of the Void", 20, 3, 60, 55, 256 },      -- warlocks only (classID 9)
}

-- Load the add-on fresh, as a new game session would. savedDB simulates
-- SavedVariables carried over from a previous session.
local function boot(savedDB, setup)
    local db = savedDB
    wow.reset()
    wow.items = ITEMS
    wow.install(_G)
    if setup then setup() end
    _G.QuartermasterDB = db
    _G.Quartermaster = nil
    _G.SLASH_QUARTERMASTER1, _G.SLASH_QUARTERMASTER2 = nil, nil
    local ns = {}
    for _, file in ipairs(tocFiles()) do
        local chunk = assert(loadfile(ADDON_DIR .. file))
        chunk("Quartermaster", ns)
    end
    _G.QuartermasterItems = INDEX
    wow.fire("ADDON_LOADED", "Quartermaster")
    wow.fire("PLAYER_LOGIN")
    return ns
end

-- Log in as another character on the same account.
local function relog(QM, player, setup)
    local db = QM.db
    return boot(db, function()
        for k, v in pairs(player) do wow.player[k] = v end
        if setup then setup() end
    end)
end

local function slash(msg) _G.SlashCmdList.QUARTERMASTER(msg) end
-- Chat output with colours and links reduced to plain text ("[Name]").
local function printed()
    return (table.concat(wow.printed, "\n"):gsub("|H.-|h(.-)|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
local function has(text, part)
    assert(text:find(part, 1, true), "expected to find '" .. part .. "' in:\n" .. text)
end

local tests = {}

tests["loads with defaults, records the character and registers /qm"] = function()
    local QM = boot()
    assert(QM.me == "Huntress-Stormwind")
    local c = _G.QuartermasterDB.chars[QM.me]
    assert(c and c.class == "HUNTER" and c.faction == "Alliance")
    assert(_G.QuartermasterDB.settings.tooltip == true)
    assert(_G.SLASH_QUARTERMASTER2 == "/qm")
end

tests["add makes a pick, backup goes after, re-adding promotes"] = function()
    local QM = boot()
    local W = QM.Wishlist
    assert(W:Add(QM.me, 101) == 1)
    local slot, at = W:Add(QM.me, 102, nil, true)
    assert(slot == 1 and at == 2, "backup is second")
    slot, at = W:Add(QM.me, 102)
    assert(slot == 1 and at == 1, "re-added as pick moves to the front")
    assert(W:Get(QM.me, 1)[2] == 101)
    assert(#W:Get(QM.me, 1) == 2, "no duplicates")
end

tests["rings fill both finger slots, robes go in chest, bows in main hand"] = function()
    local QM = boot()
    local W = QM.Wishlist
    assert(W:Add(QM.me, 103) == 11)
    assert(W:Add(QM.me, 104) == 12, "second ring goes to the free finger slot")
    assert(W:Add(QM.me, 106) == 5)
    assert(W:Add(QM.me, 107) == 16)
    assert(W:Add(QM.me, 108, 14) == 14, "explicit slot")
end

tests["add refuses non-gear and the wrong slot"] = function()
    local QM = boot()
    local slot, why = QM.Wishlist:Add(QM.me, 109)
    assert(not slot and why == "not gear")
    slot, why = QM.Wishlist:Add(QM.me, 101, 15)
    assert(not slot and why:find("Back"))
    assert(not QM.Wishlist:Add(QM.me, 99999), "unknown item")
end

tests["status: worn, bags, bank, and progress like the sheet"] = function()
    local QM = boot(nil, function()
        wow.equipped[1] = 101
        wow.bags[0] = { [1] = { itemID = 103, isBound = true } }
        wow.bags[6] = { [1] = { itemID = 104, isBound = true } }   -- character bank tab
    end)
    local W = QM.Wishlist
    W:Add(QM.me, 101)
    W:Add(QM.me, 103)
    W:Add(QM.me, 104)
    W:Add(QM.me, 105)
    assert(W:Status(QM.me, 101) == "equipped")
    assert(W:Status(QM.me, 103) == "bags")
    assert(W:Status(QM.me, 104) == "missing", "bank unknown until visited")
    wow.fire("BANKFRAME_OPENED")
    assert(W:Status(QM.me, 104) == "bank")
    local total, done, pct = W:Progress(QM.me)
    assert(total == 4 and done == 3 and pct == 75, ("%d %d %d"):format(total, done, pct))
end

tests["equipment and bag changes are picked up"] = function()
    local QM = boot()
    QM.Wishlist:Add(QM.me, 105)
    assert(QM.Wishlist:Status(QM.me, 105) == "missing")
    wow.bags[0] = { [3] = { itemID = 105 } }
    wow.fire("BAG_UPDATE_DELAYED")
    assert(QM.Wishlist:Status(QM.me, 105) == "bags")
    wow.bags[0] = {}
    wow.equipped[15] = 105
    wow.fire("BAG_UPDATE_DELAYED")
    wow.fire("PLAYER_EQUIPMENT_CHANGED", 15)
    assert(QM.Wishlist:Status(QM.me, 105) == "equipped")
end

tests["only gear is saved from bags"] = function()
    local QM = boot(nil, function()
        wow.bags[0] = { [1] = { itemID = 109, stackCount = 20 }, [2] = { itemID = 105 } }
    end)
    local bags = QM:Char().bags
    assert(bags[105] and not bags[109])
end

tests["remove takes an item off every slot"] = function()
    local QM = boot()
    QM.Wishlist:Add(QM.me, 103, 11)
    QM.Wishlist:Add(QM.me, 103, 12)
    assert(QM.Wishlist:Remove(QM.me, 103))
    assert(#QM.Wishlist:Get(QM.me, 11) == 0 and #QM.Wishlist:Get(QM.me, 12) == 0)
    assert(not QM.Wishlist:Remove(QM.me, 103))
end

tests["BoE in an alt's bags: give-away list and waiting on the hunter"] = function()
    local QM = boot()
    QM.Wishlist:Add(QM.me, 105)                 -- hunter wants the cape
    local hunter = QM.me
    QM = relog(QM, { name = "Tank", class = "WARRIOR" }, function()
        wow.bags[0] = {
            [1] = { itemID = 105, isBound = false },   -- BoE, unbound
            [2] = { itemID = 101, isBound = true },    -- bound: can't pass
        }
    end)
    assert(QM.me == "Tank-Stormwind")
    QM.Wishlist:Add(hunter, 101)               -- hunter also wants the helm
    local give = QM.Alts:GiveAway(QM.me)
    assert(#give == 1, "only the unbound item")
    assert(give[1].itemID == 105 and give[1].to == hunter and give[1].route == "mail")
    local status, from = QM.Wishlist:Status(hunter, 105)
    assert(status == "alt" and from == QM.me)
    local waiting = QM.Alts:Waiting(hunter)
    assert(#waiting == 1 and waiting[1].itemID == 105)
end

tests["no give-away when the alt already owns it; other realm goes by account bank"] = function()
    local QM = boot(nil, function() wow.equipped[15] = 105 end)
    QM.Wishlist:Add(QM.me, 105)
    QM = relog(QM, { name = "Tank" }, function() wow.bags[0] = { [1] = { itemID = 105 } } end)
    assert(#QM.Alts:GiveAway(QM.me) == 0, "hunter wears it already")
    assert(QM.Alts:Route("Tank-Stormwind", "Mage-Elsewhere") == "account bank")
    QM.db.chars["Tank-Stormwind"].faction = "Alliance"
    QM.db.chars["Rogue-Stormwind"] = { faction = "Horde", wish = {} }
    assert(QM.Alts:Route("Tank-Stormwind", "Rogue-Stormwind") == "account bank")
end

tests["account bank items count as waiting"] = function()
    local QM = boot(nil, function() wow.bags[15] = { [1] = { itemID = 108 } } end)
    QM.Wishlist:Add(QM.me, 108)
    wow.fire("BANKFRAME_OPENED")
    local status, from = QM.Wishlist:Status(QM.me, 108)
    assert(status == "alt" and from == "account bank")
end

tests["tooltip says who wants it"] = function()
    local QM = boot()
    QM.Wishlist:Add(QM.me, 101)
    QM = relog(QM, { name = "Tank" })
    QM.Wishlist:Add(QM.me, 102)
    QM.Wishlist:Add(QM.me, 101, nil, true)
    local lines = wow.tooltip(_G, 101)
    assert(#lines == 2, #lines)
    has(table.concat(lines, "\n"), "Wanted by Huntress: Head, pick")
    has(table.concat(lines, "\n"), "Wanted by You: Head, backup 1")
    QM.db.settings.tooltipSelf = false
    assert(#wow.tooltip(_G, 101) == 1)
    QM.db.settings.tooltip = false
    assert(#wow.tooltip(_G, 101) == 0)
end

tests["local search: words in any order, prefix first, slot and class filters"] = function()
    local QM = boot()
    local r = QM.Search:Local("baron")
    assert(#r == 2)
    assert(r[1].itemID == 105, "rare cape before the uncommon belt")
    r = QM.Search:Local("black baron")
    assert(r[1].itemID == 110, "name starting with the text ranks first")
    r = QM.Search:Local("baron cape")
    assert(#r == 1 and r[1].itemID == 105)
    r = QM.Search:Local("baron", { slotID = 6 })
    assert(#r == 1 and r[1].itemID == 110)
    r = QM.Search:Local("baron", { classID = 3 })
    assert(#r == 1 and r[1].itemID == 105, "belt is warrior-only")
    assert(#QM.Search:Local("robe", { classID = 9 }) == 1)
    assert(#QM.Search:Local("robe", { classID = 3 }) == 0)
    assert(#QM.Search:Local("") == 0)
end

tests["search parses links and IDs"] = function()
    local QM = boot()
    assert(QM.Search:ParseItem(wow.link(101)) == 101)
    assert(QM.Search:ParseItem(" 105 ") == 105)
    assert(QM.Search:ParseItem("item:103:0") == 103)
    assert(QM.Search:ParseItem("helm") == nil)
    local got
    QM.Search:Run(wow.link(103), nil, function(results, done) got = { results, done } end)
    assert(got[2] and got[1][1].itemID == 103)
end

tests["journal search returns drops, merges with the index and remembers"] = function()
    local QM = boot()
    wow.journal = {
        { id = 105, instanceID = 1, encounterID = 10 },
        { id = 107, instanceID = 1, encounterID = 11 },
    }
    wow.journalNames.instances[1] = "Stratholme"
    wow.journalNames.encounters[10] = "Baron Rivendare"
    wow.journalNames.encounters[11] = "Ramstein"
    local calls = {}
    QM.Search:Run("baron", nil, function(results, done)
        calls[#calls + 1] = { n = #results, done = done }
    end)
    assert(#calls == 1 and not calls[1].done and calls[1].n == 2, "index answers first")
    wow.runTimers()
    assert(#calls == 2 and calls[2].done and calls[2].n == 2, "journal hit merged, not duplicated")
    assert(wow.search == nil, "search cleared afterwards")
    local lines = QM.Sources:Get(105)
    assert(#lines == 1 and lines[1].text == "Drop: Baron Rivendare, Stratholme", lines[1] and lines[1].text)

    -- An item only the journal knows about still shows up.
    local found
    QM.Search:Run("bone bow", nil, function(results, done) if done then found = results end end)
    wow.runTimers()
    assert(found and #found == 1 and found[1].itemID == 107 and found[1].drops[1].boss == "Ramstein")
    assert(#QM.db.drops[105] == 1, "not stored twice")
end

tests["journal search waits for a closed Adventure Guide"] = function()
    local QM = boot()
    wow.guideOpen = true
    local err
    QM.Journal:Search("baron", function(r, why) err = why assert(r == nil) end)
    assert(err and err:find("close"))
    wow.guideOpen = false
    QM.Journal:Search("ba", function(_, why) err = why end)
    assert(err:find("3 letters"))
end

tests["a newer journal search replaces the older one"] = function()
    local QM = boot()
    wow.journal = { { id = 105, instanceID = 1, encounterID = 10 } }
    local first, second
    QM.Journal:Search("cape", function(r, why) first = r or why end)
    QM.Journal:Search("baron", function(r) second = r end)
    wow.runTimers()
    assert(first == "replaced by a newer search")
    assert(type(second) == "table" and #second == 1)
end

tests["sources: note, then journal, then bundled table"] = function()
    local QM = boot()
    _G.QuartermasterSources = {
        [101] = { { "quest", "The Treasure of the Shen'dralar", "Shen'dralar Ancient", "Dire Maul" },
                  { "vendor", "Pix Xizzix", "100 Tarnished Undermine Real", "Booty Bay" } },
    }
    QM.Sources:SetNote(101, "Ask the guild")
    local lines = QM.Sources:Get(101)
    assert(#lines == 3)
    assert(lines[1].kind == "note")
    assert(lines[2].text == "Quest: The Treasure of the Shen'dralar, from Shen'dralar Ancient, Dire Maul")
    assert(lines[3].text == "Vendor: Pix Xizzix, 100 Tarnished Undermine Real, Booty Bay")
    QM.Sources:SetNote(101, "  ")
    assert(#QM.Sources:Get(101) == 2)
    _G.QuartermasterSources = {}
end

tests["compare shows stat changes against what is worn"] = function()
    local QM = boot(nil, function() wow.equipped[1] = 102 end)
    local res = QM.Compare:ForChar(QM.me, wow.link(101))
    assert(#res == 1 and res[1].slotID == 1)
    local d = res[1].delta
    assert(d[1].key == "ITEM_MOD_AGILITY_SHORT" and d[1].delta == 15 and d[1].label == "Agility")
    assert(d[2].delta == -2)
    assert(QM.Compare:Format(d):find("+15 Agility", 1, true))
    local rings = QM.Compare:ForChar(QM.me, wow.link(103))
    assert(#rings == 2, "both finger slots")
end

tests["share: export and import round trip"] = function()
    local QM = boot()
    QM.Wishlist:Add(QM.me, 101)
    QM.Wishlist:Add(QM.me, 102, nil, true)
    QM.Wishlist:Add(QM.me, 103)
    local text = QM.Share:Export(QM.me)
    assert(text == "QM1;1:101,102;11:103", text)
    QM = relog(QM, { name = "Friend" })
    assert(QM.Share:Import(QM.me, text) == 3)
    assert(QM.Wishlist:Get(QM.me, 1)[2] == 102)
    local n, err = QM.Share:Import(QM.me, "hello")
    assert(not n and err)
end

tests["slash commands run end to end"] = function()
    boot(nil, function()
        wow.equipped[1] = 102
        wow.bags[0] = { [1] = { itemID = 105 } }
    end)
    slash("add " .. wow.link(101))
    has(printed(), "Head: [Backwood Helm]")
    has(printed(), "is your pick")
    slash("backup 102 head")
    has(printed(), "is backup 1")
    slash("add 103 ring2")
    has(printed(), "Finger 2")
    slash("add 101 back")
    has(printed(), "can't add")
    slash("add 105")
    slash("")
    has(printed(), "3 slots")
    has(printed(), "in bags")
    slash("compare " .. wow.link(101))
    has(printed(), "+15 Agility")
    slash("note 101 Quest in Dire Maul")
    slash("where 101")
    has(printed(), "Quest in Dire Maul")
    slash("where 104")
    has(printed(), "no source known")
    slash("export")
    has(printed(), "QM1;")
    slash("import QM1;11:104")
    has(printed(), "imported 1 items")
    slash("remove 104")
    has(printed(), "removed")
    slash("search backwood")
    wow.runTimers()
    has(printed(), "[Backwood Helm]")
    slash("search zzzz")
    wow.runTimers()
    has(printed(), "nothing found")
    slash("alts")
    has(printed(), "nothing to pass")
    slash("list nobody")
    has(printed(), "no character called nobody")
    slash("bogus")
    has(printed(), "commands:")
    _G.Quartermaster_OnCompartmentClick()
    _G.Quartermaster_OnCompartmentEnter(nil, {})
end

tests["alts command lists a BoE for another character"] = function()
    local QM = boot()
    QM.Wishlist:Add(QM.me, 105)
    relog(QM, { name = "Tank" }, function() wow.bags[0] = { [1] = { itemID = 105 } } end)
    slash("alts")
    has(printed(), "→ Huntress (Back, pick) by mail")
    slash("list huntress")
    has(printed(), "on Tank")
end

-- Bug sweep regressions ----------------------------------------------------

tests["same ring picked for both slots needs two copies"] = function()
    local QM = boot(nil, function() wow.equipped[11] = 103 end)
    QM.Wishlist:Add(QM.me, 103, 11)
    QM.Wishlist:Add(QM.me, 103, 12)
    local total, done = QM.Wishlist:Progress(QM.me)
    assert(total == 2 and done == 1, "one copy covers one slot")
    wow.bags[0] = { [1] = { itemID = 103, isBound = true } }
    wow.fire("BAG_UPDATE_DELAYED")
    total, done = QM.Wishlist:Progress(QM.me)
    assert(total == 2)
    assert(done == 2, "second copy in bags")
    assert(QM.Inventory:Count(QM.me, 103) == 2)
end

tests["rows survive a character record without gear"] = function()
    local QM = boot()
    QM.db.chars["Old-Stormwind"] = { wish = { [1] = { 101 } } }
    local rows = QM.Wishlist:Rows("Old-Stormwind")
    assert(rows[1].pick == 101 and rows[1].equipped == nil)
end

tests["BoE the holder wants itself is not offered to alts"] = function()
    local QM = boot()
    QM.Wishlist:Add(QM.me, 105)
    QM = relog(QM, { name = "Tank" }, function() wow.bags[0] = { [1] = { itemID = 105 } } end)
    QM.Wishlist:Add(QM.me, 105)
    assert(#QM.Alts:GiveAway(QM.me) == 0)
end

tests["journal drops are listed once per boss, not per difficulty"] = function()
    local QM = boot()
    wow.journal = {
        { id = 105, instanceID = 1, encounterID = 10, difficultyID = 1 },
        { id = 105, instanceID = 1, encounterID = 10, difficultyID = 2 },
    }
    wow.journalNames.instances[1] = "Stratholme"
    wow.journalNames.encounters[10] = "Baron Rivendare"
    local found
    QM.Journal:Search("cape", function(r) found = r end)
    wow.runTimers()
    assert(#found == 1 and #found[1].drops == 1 and found[1].where == nil)
end

tests["search says why boss drops weren't searched"] = function()
    local QM = boot()
    wow.guideOpen = true
    local note
    QM.Search:Run("baron", nil, function(_, done, why) if done then note = why end end)
    assert(note and note:find("close"))
    slash("search baron")
    has(printed(), "boss drops not searched: close the Adventure Guide")
end

tests["two-hander compares against main hand and off hand together"] = function()
    -- Extra fixtures, removed at the end so other tests keep the usual set.
    ITEMS[120] = { name = "Big Axe", equipLoc = "INVTYPE_2HWEAPON",
                       stats = { ITEM_MOD_AGILITY_SHORT = 30, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 50.3 } }
    ITEMS[121] = { name = "Dagger", equipLoc = "INVTYPE_WEAPON",
                       stats = { ITEM_MOD_AGILITY_SHORT = 10, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 40.1 } }
    ITEMS[122] = { name = "Shield", equipLoc = "INVTYPE_SHIELD", stats = { ITEM_MOD_AGILITY_SHORT = 12 } }
    local QM = boot(nil, function() wow.equipped[16], wow.equipped[17] = 121, 122 end)
    local res = QM.Compare:ForChar(QM.me, wow.link(120))
    assert(#res == 1)
    local byKey = {}
    for _, d in ipairs(res[1].delta) do byKey[d.key] = d.delta end
    assert(byKey.ITEM_MOD_AGILITY_SHORT == 8, "30 vs 10 + 12")
    assert(byKey.ITEM_MOD_DAMAGE_PER_SECOND_SHORT == 10.2, "rounded, no float noise")
    assert(QM.Compare:Format(res[1].delta):find("+10.2", 1, true))
    assert(QM.Compare:Format(res[1].delta):find("+8 Agility", 1, true))
    ITEMS[120], ITEMS[121], ITEMS[122] = nil, nil, nil
end

tests["compare reads your gear live when the saved link is missing"] = function()
    local QM = boot()
    wow.equipped[1] = 102           -- put on after login, no event seen
    local res = QM.Compare:ForChar(QM.me, wow.link(101))
    assert(res[1].equippedLink and res[1].equippedLink:find("Old Cap", 1, true))
end

tests["compare ignores text after the link"] = function()
    boot(nil, function() wow.equipped[1] = 102 end)
    slash("compare " .. wow.link(101) .. " please")
    has(printed(), "+15 Agility")
end

tests["level is updated on level-up"] = function()
    local QM = boot()
    wow.fire("PLAYER_LEVEL_UP", 61)
    assert(QM:Char().level == 61)
end

tests["import skips items in the wrong slot and repeats"] = function()
    local QM = boot()
    local n, skipped = QM.Share:Import(QM.me, "QM1;1:101,101,103;11:103;2:109")
    assert(n == 2 and skipped == 3, n .. " " .. tostring(skipped))
    assert(#QM.Wishlist:Get(QM.me, 1) == 1 and QM.Wishlist:Get(QM.me, 2)[1] == nil)
    slash("import QM1;1:103")
    has(printed(), "imported 0 items (1 skipped")
end

-- Run
local names = {}
for name in pairs(tests) do names[#names + 1] = name end
table.sort(names)
local failed = 0
for _, name in ipairs(names) do
    local ok, err = pcall(tests[name])
    if ok then
        realPrint("ok   " .. name)
    else
        failed = failed + 1
        realPrint("FAIL " .. name .. "\n     " .. tostring(err))
    end
end
realPrint(string.format("\n%d tests, %d failed", #names, failed))
if failed > 0 then os.exit(1) end
