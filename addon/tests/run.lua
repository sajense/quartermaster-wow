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
    [113] = { name = "Darkspear Epaulets", equipLoc = "INVTYPE_SHOULDER", quality = 4 },
    [114] = { name = "Theramore Epaulets", equipLoc = "INVTYPE_SHOULDER", quality = 4 },
    [140] = { name = "Eagle Eye Cap", equipLoc = "INVTYPE_HEAD", quality = 3,
              stats = { ITEM_MOD_AGILITY_SHORT = 10, ITEM_MOD_HIT_RATING_SHORT = 10 } },
    [141] = { name = "Marksman's Helm", equipLoc = "INVTYPE_HEAD", quality = 3,
              stats = { ITEM_MOD_AGILITY_SHORT = 12, ITEM_MOD_HIT_RATING_SHORT = 30, ITEM_MOD_CRIT_RATING_SHORT = 5 } },
    [142] = { name = "Spellweave Band", equipLoc = "INVTYPE_FINGER", quality = 3,
              stats = { ITEM_MOD_HIT_SPELL_RATING_SHORT = 20 } },
    [150] = { name = "Hawkeye Bow", equipLoc = "INVTYPE_RANGED", quality = 3,
              stats = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 30.5 } },
    [151] = { name = "Satyr's Bow", equipLoc = "INVTYPE_RANGED", quality = 3,
              stats = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 41.2, ITEM_MOD_INTELLECT_SHORT = 10 } },
    [152] = { name = "Bracers of Precision", equipLoc = "INVTYPE_WRIST", quality = 3,
              stats = { ITEM_MOD_HIT_RATING_SHORT = 1, ITEM_MOD_CRIT_RATING_SHORT = 1 } },
    [153] = { name = "Bracers of the Eagle", equipLoc = "INVTYPE_WRIST", quality = 3,
              stats = { ITEM_MOD_HIT_RATING_SHORT = 3, ITEM_MOD_CRIT_RATING_SHORT = 2 } },
    [154] = { name = "Edgemaster's Handguards", equipLoc = "INVTYPE_HAND", quality = 3,
              stats = { ITEM_MOD_EXPERTISE_RATING_SHORT = 10 } },
    [155] = { name = "Gloves of Holy Might", equipLoc = "INVTYPE_HAND", quality = 3,
              stats = { ITEM_MOD_STRENGTH_SHORT = 10 } },
    [111] = { name = "Libram of Fervor", equipLoc = "INVTYPE_RELIC", quality = 3 },
    [112] = { name = "Skul's Ghastly Touch", equipLoc = "INVTYPE_RANGEDRIGHT", quality = 3 },
}

-- Bundled index entries: { name, inventoryType, quality, itemLevel, requiredLevel, classMask }
local INDEX = {
    [101] = { "Backwood Helm", 1, 3, 63, 58, 0 },
    [102] = { "Old Cap", 1, 2, 30, 25, 0 },
    [105] = { "Cape of the Black Baron", 16, 3, 63, 58, 0 },
    [110] = { "Black Baron's Belt", 6, 2, 50, 45, 1 },       -- warriors only
    [106] = { "Robe of the Void", 20, 3, 60, 55, 256 },      -- warlocks only (classID 9)
    [113] = { "Darkspear Epaulets", 3, 4, 63, 60, 0, 1 },     -- Horde only
    [114] = { "Theramore Epaulets", 3, 4, 63, 60, 0, 2 },     -- Alliance only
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
        -- The bundled QuestieDB data is big and its item IDs are real ones,
        -- which the test items would clash with: tested on its own below.
        if file:find("Questie.lua", 1, true) then
            _G.QuartermasterQuestie, _G.QuartermasterEntrances = {}, {}
        else
            local chunk = assert(loadfile(ADDON_DIR .. file))
            chunk("Quartermaster", ns)
        end
    end
    _G.QuartermasterItems = INDEX
    ns.Index.MAX_ID = 1000               -- the test items' IDs are all below this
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

tests["rings fill both finger slots, robes go in chest, bows in the ranged slot"] = function()
    local QM = boot()
    local W = QM.Wishlist
    assert(W:Add(QM.me, 103) == 11)
    assert(W:Add(QM.me, 104) == 12, "second ring goes to the free finger slot")
    assert(W:Add(QM.me, 106) == 5)
    assert(W:Add(QM.me, 107) == 18, "Forever keeps the Classic ranged slot")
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
    assert(QM.Alts:Route("Tank-Stormwind", "Mage-Elsewhere") == "Warband bank")
    QM.db.chars["Tank-Stormwind"].faction = "Alliance"
    QM.db.chars["Rogue-Stormwind"] = { faction = "Horde", wish = {} }
    assert(QM.Alts:Route("Tank-Stormwind", "Rogue-Stormwind") == "Warband bank")
end

tests["account bank items count as waiting"] = function()
    local QM = boot(nil, function() wow.bags[15] = { [1] = { itemID = 108 } } end)
    QM.Wishlist:Add(QM.me, 108)
    wow.fire("BANKFRAME_OPENED")
    local status, from = QM.Wishlist:Status(QM.me, 108)
    assert(status == "alt" and from == "Warband bank")
end

tests["tooltip says who wants it"] = function()
    local QM = boot()
    QM.Wishlist:Add(QM.me, 101)
    QM = relog(QM, { name = "Tank" })
    QM.Wishlist:Add(QM.me, 102)
    QM.Wishlist:Add(QM.me, 101, nil, true)
    local lines = wow.tooltip(_G, 101)
    assert(#lines == 2, #lines)
    has(table.concat(lines, "\n"), "Planned by Huntress: Head")
    has(table.concat(lines, "\n"), "Planned by You: Head, alternative 1")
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
    has(printed(), "is planned")
    slash("backup 102 head")
    has(printed(), "is alternative 1")
    slash("add 103 ring2")
    has(printed(), "Finger 2")
    slash("add 101 back")
    has(printed(), "can't add")
    slash("add 105")
    slash("list")
    has(printed(), "of 3 planned items owned")
    has(printed(), "in bags")
    slash("compare " .. wow.link(101))
    has(printed(), "+15 Agility")
    slash("note 101 Quest in Dire Maul")
    slash("where 101")
    has(printed(), "Quest in Dire Maul")
    slash("where 104")
    has(printed(), "source unknown")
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
    has(printed(), "for Huntress (Back, planned) by mail")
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

-- Window ----------------------------------------------------------------------

local function win() return wow.named.QuartermasterFrame end
local function slotButton(id) return wow.named["QuartermasterSlot" .. id] end
local function row(i) return wow.named["QuartermasterRow" .. i] end
local function shownRows()
    local out = {}
    for i = 1, 11 do
        local r = row(i)
        if r and r.shown then out[#out + 1] = r end
    end
    return out
end

-- Type into the search box and let the debounce and journal finish.
-- The item a slot of the character page shows (by its icon), or nil.
local function slotItem(slotID)
    return slotButton(slotID).itemID
end

-- The Stats tab's shown line for a stat (or a category title), by its text.
local function statRow(text)
    for i = 1, 24 do
        local r = wow.named["QuartermasterStat" .. i]
        if r and r.shown and r.stat
            and ((r.stat.header and r.title.text == text) or r.label.text == text .. ":") then
            return r, i
        end
    end
    return nil
end

local function typeSearch(text)
    wow.named.QuartermasterSearch:SetText(text)
    wow.runTimers()
end

tests["window: /qm and the minimap button open and close it"] = function()
    boot()
    assert(win() == nil, "built on first open")
    slash("")
    assert(win() and win().shown)
    slash("")
    assert(not win().shown)
    _G.Quartermaster_OnCompartmentClick()
    assert(win().shown)
    local found = false
    for _, name in ipairs(_G.UISpecialFrames) do if name == "QuartermasterFrame" then found = true end end
    assert(found, "Escape closes it")
end

tests["window: slots show pick, status, backups and progress"] = function()
    local QM = boot(nil, function()
        wow.equipped[1] = 101
        wow.bags[0] = { [1] = { itemID = 105 } }
    end)
    QM.Wishlist:Add(QM.me, 101)
    QM.Wishlist:Add(QM.me, 102, nil, true)
    QM.Wishlist:Add(QM.me, 105)
    QM.Wishlist:Add(QM.me, 103)
    slash("")
    local head = slotButton(1)
    assert(slotItem(1) == 101 and head.owned.shown, "planned, owned (equipped)")
    assert(head.badge.text == "+1")
    assert(slotButton(15).owned.shown, "in bags counts as owned")
    assert(slotItem(11) == 103 and not slotButton(11).owned.shown, "needed")
    local legs = slotButton(7)
    assert(slotItem(7) == nil and legs.iconTexture:find("LegsSlot"))
    wow.runScript(slotButton(11), "OnEnter")
    has(table.concat(wow.tip.lines, "\n"), "needed")
    assert(win().progress.text == "2 / 3 planned items owned (67%)", win().progress.text)
    assert(win().bar.pips[1].shown and win().bar.pips[2].shown and not win().bar.pips[3], "a notch between items")
    assert(math.abs(win().bar.value - 2 / 3) < 0.01)
end

tests["window: selecting a slot shows pick and backups; click promotes, right-click removes"] = function()
    local QM = boot()
    QM.Wishlist:Add(QM.me, 101)
    QM.Wishlist:Add(QM.me, 102, nil, true)
    slash("")
    wow.click(slotButton(1))
    assert(win().heading.text == "Head")
    local rows = shownRows()
    assert(#rows == 2)
    assert(rows[1].name.text == "Backwood Helm" and rows[1].sub.text:find("^Planned"))
    assert(rows[2].sub.text:find("^Alternative 1"))
    wow.click(rows[2])                              -- make the backup the pick
    assert(QM.Wishlist:Get(QM.me, 1)[1] == 102)
    assert(slotItem(1) == 102, "slot redrawn")
    wow.click(row(2), "RightButton")                -- remove Backwood Helm
    assert(#QM.Wishlist:Get(QM.me, 1) == 1)
    assert(#shownRows() == 1)
end

tests["window: slot info shows where to get it and stat changes"] = function()
    local QM = boot(nil, function() wow.equipped[1] = 102 end)
    QM.Wishlist:Add(QM.me, 101)
    QM.Sources:SetNote(101, "Quest in Dire Maul")
    slash("")
    wow.click(slotButton(1))
    local info = win().info.text
    assert(info:find("Quest in Dire Maul", 1, true))
    assert(info:find("+15 Agility", 1, true), info)
    wow.click(slotButton(7))
    assert(win().info.text:find("No item planned for this slot", 1, true))
end

tests["window: search fills the list; click adds the pick, right-click a backup"] = function()
    local QM = boot()
    wow.journal = { { id = 101, instanceID = 1, encounterID = 10 } }
    wow.journalNames.instances[1] = "Dire Maul"
    wow.journalNames.encounters[10] = "Tendris"
    slash("")
    wow.click(slotButton(1))
    typeSearch("old cap")
    assert(win().heading.text == "1 found for Head", win().heading.text)
    wow.click(row(1))
    assert(QM.Wishlist:Get(QM.me, 1)[1] == 102)
    assert(win().heading.text == "Head" and win().search:GetText() == "", "planned: the search closes")
    typeSearch("helm")
    assert(row(1).sub.text == "Tendris, Dire Maul", row(1).sub.text)
    wow.click(row(1), "RightButton")
    assert(QM.Wishlist:Get(QM.me, 1)[2] == 101, "added as backup")
    has(win().heading.text, "found", "an alternative keeps the results")
    typeSearch("")
    assert(win().heading.text == "Head", win().heading.text)
end

tests["window: 'this slot' filter, and results going to their own slot"] = function()
    local QM = boot()
    slash("")
    wow.click(slotButton(1))                        -- Head selected
    typeSearch("baron")
    assert(#shownRows() == 0, "no head items called baron")
    wow.click(wow.named.QuartermasterSlotOnly)      -- untick: all slots
    assert(QM.db.settings.searchSlotOnly == false)
    wow.runTimers()
    assert(#shownRows() == 2)
    local cape
    for _, r in ipairs(shownRows()) do if r.item.itemID == 105 then cape = r end end
    wow.click(cape)
    assert(QM.Wishlist:Get(QM.me, 15)[1] == 105, "went to Back, not Head")
    assert(QM.Window.slotID == 15, "selection follows")
end

tests["window: shift-clicking an item into the search box searches it"] = function()
    boot()
    slash("")
    local box = wow.named.QuartermasterSearch
    box:SetFocus()
    _G.ChatFrameUtil.InsertLink(wow.link(105))
    wow.runTimers()
    assert(box.text == wow.link(105))
    assert(row(1).shown and row(1).item.itemID == 105)
    box:ClearFocus()
    _G.ChatFrameUtil.InsertLink(wow.link(101))
    assert(box.text == wow.link(105), "only while the box has focus")
end

tests["window: dropping an item on a slot makes it the pick"] = function()
    local QM = boot()
    slash("")
    wow.cursor = 101
    wow.runScript(slotButton(1), "OnReceiveDrag")
    assert(QM.Wishlist:Get(QM.me, 1)[1] == 101 and wow.cursor == nil)
    wow.cursor = 105                                -- a cloak dropped on Head
    wow.click(slotButton(1))
    assert(QM.Wishlist:Get(QM.me, 15)[1] == 105, "put in Back instead")
    assert(QM.Window.slotID == 15)
    wow.cursor = 109                                -- not gear
    wow.click(slotButton(1))
    has(printed(), "can't add")
end

tests["window: character list switches to an alt, whose list can be edited"] = function()
    local QM = boot()
    QM.Wishlist:Add(QM.me, 101)
    QM = relog(QM, { name = "Tank", level = 42 })
    slash("")
    assert(win().who.text == "Tank (42)")
    wow.click(win().who)                            -- open the list
    local list = wow.named.QuartermasterChoiceList
    assert(list and list.shown)
    local hunterRow
    for i = 1, 14 do
        local r = wow.named["QuartermasterChoiceRow" .. i]
        if r and r.shown and r.text.text and r.text.text:find("Huntress", 1, true) then hunterRow = r end
    end
    assert(hunterRow, "Huntress listed")
    wow.click(hunterRow)
    assert(not list.shown, "list closes")
    assert(win().who.text == "Huntress (60)")
    assert(slotItem(1) == 101)
    wow.click(slotButton(1))
    wow.click(row(1), "RightButton")
    assert(#QM.Wishlist:Get("Huntress-Stormwind", 1) == 0, "edited the hunter's list from the tank")
end

tests["window: alts view lists BoE gear and redraws when bags change"] = function()
    local QM = boot()
    QM.Wishlist:Add(QM.me, 105)
    relog(QM, { name = "Tank" })
    slash("")
    wow.click(wow.named.QuartermasterFrameTab5)
    assert(win().heading.text == "Gear to pass between your characters")
    assert(not row(1).shown)
    wow.bags[0] = { [1] = { itemID = 105 } }
    wow.fire("BAG_UPDATE_DELAYED")
    assert(row(1).shown and row(1).sub.text:find("For Huntress: Back (planned), by mail", 1, true))
    wow.click(wow.named.QuartermasterFrameTab2)
    assert(win().heading.text == "Head")
end

tests["window: hovering a slot shows the item, where to get it and wanted-by"] = function()
    local QM = boot(nil, function() wow.equipped[1] = 102 end)
    QM.Wishlist:Add(QM.me, 101)
    QM.Sources:SetNote(101, "Quest in Dire Maul")
    slash("")
    wow.runScript(slotButton(1), "OnEnter")
    local text = table.concat(wow.tip.lines, "\n")
    assert(wow.tip.itemID == 101)
    has(text, "Planned by You: Head")
    has(text, "Quest in Dire Maul")
    has(text, "+15 Agility")
    wow.runScript(slotButton(7), "OnEnter")
    has(table.concat(wow.tip.lines, "\n"), "No item planned")
end

tests["window: scrolls long lists with the mouse wheel"] = function()
    local QM = boot()
    for id = 200, 211 do
        ITEMS[id] = { name = "Helm " .. id, equipLoc = "INVTYPE_HEAD", quality = 2 }
        QM.Wishlist:Add(QM.me, id, nil, true)
    end
    slash("")
    wow.click(slotButton(1))
    assert(#shownRows() == 5, "five rows on the Slot tab")
    assert(win().more.shown and win().more.text == "1-5 of 12", win().more.text)
    local first = row(1).item.itemID
    wow.runScript(win(), "OnMouseWheel", -1)
    assert(row(1).item.itemID ~= first)
    for _ = 1, 20 do wow.runScript(win(), "OnMouseWheel", -1) end
    assert(row(5).item.itemID == 211, "stops at the end")
    assert(not win().next:IsEnabled() and win().prev:IsEnabled())
    wow.click(win().prev)
    assert(win().more.text == "4-8 of 12", win().more.text)
    for id = 200, 211 do ITEMS[id] = nil end
end

tests["window: remembers where it was dragged"] = function()
    local QM = boot()
    slash("")
    win().points = { { "TOPLEFT", "UIParent", "TOPLEFT", 100, -50 } }
    wow.runScript(win(), "OnDragStop")
    local p = QM.db.window.point
    assert(p[1] == "TOPLEFT" and p[4] == 100 and p[5] == -50)
end

-- Plans -----------------------------------------------------------------------

tests["plans: an old wishlist becomes the first plan"] = function()
    local QM = boot({ chars = { ["Huntress-Stormwind"] = { wish = { [1] = { 101, 102 } } } } })
    local plans = QM.Plans:List(QM.me)
    assert(#plans == 1 and plans[1].name == "Huntress")
    assert(QM.Wishlist:Get(QM.me, 1)[2] == 102)
    assert(QM.db.chars[QM.me].wish == nil)
end

tests["plans: new from equipped, copy, switch, rename, delete"] = function()
    local QM = boot(nil, function() wow.equipped[1], wow.equipped[15] = 102, 105 end)
    QM.Wishlist:Add(QM.me, 101)                    -- "Main": Backwood Helm
    local P = QM.Plans
    local i = P:New(QM.me, "Current gear", "equipped")
    assert(i == 2 and P:ActiveIndex(QM.me) == 2)
    assert(QM.Wishlist:Get(QM.me, 1)[1] == 102 and QM.Wishlist:Get(QM.me, 15)[1] == 105)
    P:New(QM.me, nil, "copy")
    assert(P:Active(QM.me).name == "Current gear 2", "copies get a unique name")
    QM.Wishlist:Add(QM.me, 101)                    -- change the copy only
    P:SetActive(QM.me, 2)
    assert(QM.Wishlist:Get(QM.me, 1)[1] == 102, "the original is untouched")
    assert(P:Rename(QM.me, 2, "  Now  ") and P:Active(QM.me).name == "Now")
    assert(not P:Rename(QM.me, 2, "   "))
    P:Rename(QM.me, 3, "Now")
    assert(P:List(QM.me)[3].name == "Now 2")
    P:Delete(QM.me, 2)
    assert(#P:List(QM.me) == 2 and P:ActiveIndex(QM.me) == 1)
    P:Delete(QM.me, 1)
    P:Delete(QM.me, 1)
    assert(#P:List(QM.me) == 1 and P:Active(QM.me).name == "Huntress",
        "always one plan left, named after the character")
end

tests["plans: tooltips and BoE matching look at every plan"] = function()
    local QM = boot()
    QM.Wishlist:Add(QM.me, 101)
    QM.Plans:New(QM.me, "Tank")
    QM.Wishlist:Add(QM.me, 105)                    -- only in the second plan
    QM.Plans:SetActive(QM.me, 1)
    local lines = table.concat(wow.tooltip(_G, 105), "\n")
    has(lines, "Planned by You (Tank): Back")
    QM = relog(QM, { name = "Mule" }, function() wow.bags[0] = { [1] = { itemID = 105 } } end)
    local give = QM.Alts:GiveAway(QM.me)
    assert(#give == 1 and give[1].to == "Huntress-Stormwind")
end

tests["plans: notes and focus stats belong to the plan"] = function()
    local QM = boot()
    QM.Plans:SetNote(QM.me, 1, "Lesser Arcanum of Voracity")
    QM.Plans:ToggleFocus(QM.me, "ITEM_MOD_AGILITY_SHORT")
    assert(QM.Plans:Note(QM.me, 1) == "Lesser Arcanum of Voracity")
    assert(QM.Plans:Focus(QM.me).ITEM_MOD_AGILITY_SHORT)
    QM.Plans:New(QM.me, "Other")
    assert(QM.Plans:Note(QM.me, 1) == nil and next(QM.Plans:Focus(QM.me)) == nil)
    QM.Plans:SetActive(QM.me, 1)
    QM.Plans:ToggleFocus(QM.me, "ITEM_MOD_AGILITY_SHORT")
    assert(QM.Plans:Focus(QM.me).ITEM_MOD_AGILITY_SHORT == nil)
end

-- Stats, sets, farm -------------------------------------------------------------

tests["stats: now vs plan, focus first, biggest change next"] = function()
    local QM = boot(nil, function() wow.equipped[1] = 102 end)
    QM.Wishlist:Add(QM.me, 101)
    local now, plan = QM.Stats:Totals(QM.me)
    assert(now.ITEM_MOD_AGILITY_SHORT == 5 and plan.ITEM_MOD_AGILITY_SHORT == 20)
    local rows = QM.Stats:Rows(QM.me)
    assert(rows[1].key == "ITEM_MOD_AGILITY_SHORT" and rows[1].delta == 15, "biggest change first")
    QM.Plans:ToggleFocus(QM.me, "ITEM_MOD_STAMINA_SHORT")
    rows = QM.Stats:Rows(QM.me)
    assert(rows[1].key == "ITEM_MOD_STAMINA_SHORT" and rows[1].focus and rows[1].delta == -2)
end

tests["stats: a two-hander in the plan drops the off hand"] = function()
    ITEMS[120] = { name = "Big Axe", equipLoc = "INVTYPE_2HWEAPON", stats = { ITEM_MOD_AGILITY_SHORT = 30 } }
    ITEMS[121] = { name = "Dagger", equipLoc = "INVTYPE_WEAPON", stats = { ITEM_MOD_AGILITY_SHORT = 10 } }
    ITEMS[122] = { name = "Shield", equipLoc = "INVTYPE_SHIELD", stats = { ITEM_MOD_AGILITY_SHORT = 12 } }
    local QM = boot(nil, function() wow.equipped[16], wow.equipped[17] = 121, 122 end)
    QM.Wishlist:Add(QM.me, 120)
    local now, plan = QM.Stats:Totals(QM.me)
    assert(now.ITEM_MOD_AGILITY_SHORT == 22 and plan.ITEM_MOD_AGILITY_SHORT == 30)
    ITEMS[120], ITEMS[121], ITEMS[122] = nil, nil, nil
end

tests["stats: item sets counted in the plan and worn now"] = function()
    ITEMS[130] = { name = "Devilsaur Gauntlets", equipLoc = "INVTYPE_HAND", setID = 7 }
    ITEMS[131] = { name = "Devilsaur Leggings", equipLoc = "INVTYPE_LEGS", setID = 7 }
    local QM = boot(nil, function()
        wow.sets[7] = "Devilsaur Armor"
        wow.equipped[10] = 130
    end)
    QM.Wishlist:Add(QM.me, 130)
    QM.Wishlist:Add(QM.me, 131)
    local sets = QM.Stats:Sets(QM.me)
    assert(#sets == 1 and sets[1].name == "Devilsaur Armor" and sets[1].plan == 2 and sets[1].now == 1)
    slash("")
    wow.click(slotButton(7))
    has(win().info.text, "Devilsaur Armor: 2 in this plan, 1 worn now")
    ITEMS[130], ITEMS[131] = nil, nil
end

tests["farm: missing planned gear grouped by where it drops, alts and unknown last"] = function()
    local QM = boot()
    QM.db.drops[101] = { { instance = "Dire Maul", boss = "Tendris" } }
    QM.db.drops[103] = { { instance = "Dire Maul", boss = "Immol'thar" } }
    QM.db.drops[105] = { { instance = "Stratholme", boss = "Baron Rivendare" } }
    QM.Sources:SetNote(108, "UBRS quest")
    for _, id in ipairs({ 101, 103, 105, 108, 104 }) do QM.Wishlist:Add(QM.me, id) end
    QM.db.chars["Mule-X"] = { realm = "Normal", faction = "Alliance", bags = { [104] = { n = 1, free = 1 } } }
    local groups = QM.Farm:Groups(QM.me)
    assert(groups[1].title == "Dire Maul" and #groups[1].items == 2, groups[1].title)
    assert(groups[2].title == "Stratholme" or groups[2].title == "Your notes")
    assert(groups[#groups].title == "On your other characters")
    for _, g in ipairs(groups) do assert(g.title ~= "Source not known yet") end
end

-- Window: plans, stats, farm, notes ------------------------------------------------

local function choiceRow(text, exact)
    for i = 1, 14 do
        local r = wow.named["QuartermasterChoiceRow" .. i]
        local t = r and r.shown and r.text.text
        if t and ((exact and t == text) or (not exact and t:find(text, 1, true))) then return r end
    end
    error("no menu row " .. text)
end

tests["window: plan menu makes a plan from equipped gear and renames it"] = function()
    local QM = boot(nil, function() wow.equipped[1] = 102 end)
    QM.Wishlist:Add(QM.me, 101)
    slash("")
    assert(win().plan.text == "Plan: Huntress", "the first plan is named after the character")
    wow.click(win().plan)
    wow.click(choiceRow("New plan from equipped gear"))
    local box = wow.named.QuartermasterPlanName
    assert(box.text == "Huntress 2" and not win().plan.shown, "the name box takes the button's place")
    assert(slotItem(1) == 102)
    assert(box.shown and box:HasFocus(), "asks for a name")
    box:SetText("Today")
    wow.runScript(box, "OnEnterPressed")
    assert(win().plan.text == "Plan: Today" and not box.shown and win().plan.shown)
    wow.click(win().plan)
    wow.click(choiceRow("Huntress", true))
    assert(slotItem(1) == 101)
    wow.click(win().plan)
    wow.click(choiceRow("Delete this plan"))
    wow.click(choiceRow("Yes, delete Huntress"))
    assert(win().plan.text == "Plan: Today" and #QM.Plans:List(QM.me) == 1)
end

tests["window: stats tab lists stats, click focuses one"] = function()
    local QM = boot(nil, function() wow.equipped[1] = 102 end)
    QM.Wishlist:Add(QM.me, 101)
    slash("")
    wow.click(wow.named.QuartermasterFrameTab3)
    local primary, at = statRow("Primary Attributes")
    assert(primary and primary.bg.atlas == "UI-Character-Info-Title", "the character page's category bar")
    local agility = statRow("Agility")
    assert(agility and agility.now.text == "5" and agility.plan.text == "20" and agility.delta.text == "+15")
    assert(agility.bg.atlas == "UI-Character-Info-Line-Bounce2")
    local stamina = statRow("Stamina")
    assert(stamina.delta.text == "-2")
    wow.click(stamina)
    assert(QM.Plans:Focus(QM.me).ITEM_MOD_STAMINA_SHORT)
    local focus, fi = statRow("Focus")
    assert(focus and fi == 1 and wow.named.QuartermasterStat2.label.text == "Stamina:", "focus stats come first")
    assert(at, "categories")
    has(win().statSource.text, "From the gear alone")
end

tests["window: farm tab groups by dungeon; clicking an item opens its slot"] = function()
    local QM = boot()
    QM.db.drops[105] = { { instance = "Stratholme", boss = "Baron Rivendare" } }
    QM.Wishlist:Add(QM.me, 105)
    slash("")
    wow.click(wow.named.QuartermasterFrameTab4)
    assert(row(1).item.header == "Stratholme" and not row(1).icon.shown)
    assert(row(2).item.itemID == 105 and row(2).sub.text == "Back · Baron Rivendare")
    wow.click(row(2))
    assert(QM.Window.tab == QM.Window.TAB_SLOT and QM.Window.slotID == 15 and win().heading.text == "Back")
end

tests["window: slot note is saved per plan"] = function()
    local QM = boot()
    slash("")
    wow.click(slotButton(10))
    local note = wow.named.QuartermasterNote
    assert(note.shown)
    note:SetFocus()
    note:SetText("Enchant Gloves - Greater Agility")
    wow.runScript(note, "OnEnterPressed")
    assert(QM.Plans:Note(QM.me, 10) == "Enchant Gloves - Greater Agility")
    wow.runScript(slotButton(10), "OnEnter")
    has(table.concat(wow.tip.lines, "\n"), "Hands")
    wow.click(slotButton(1))
    assert(note.text == "")
    wow.click(slotButton(10))
    assert(note.text == "Enchant Gloves - Greater Agility")
end

tests["commands: plans, plan, stats"] = function()
    local QM = boot(nil, function() wow.equipped[1] = 102 end)
    QM.Wishlist:Add(QM.me, 101)
    QM.Plans:New(QM.me, "Tank")
    slash("plans")
    has(printed(), "2. Tank (active)")
    slash("plan huntress")
    assert(QM.Plans:ActiveIndex(QM.me) == 1)
    slash("plan 9")
    has(printed(), "no plan 9")
    slash("stats")
    has(printed(), "Agility: 5 -> 20 (+15)")
end

tests["faction: Alliance characters don't get Horde-only items"] = function()
    local QM = boot()                               -- Huntress is Alliance
    local names = {}
    for _, r in ipairs(QM.Search:Local("epaulets", { faction = "Alliance" })) do names[#names + 1] = r.name end
    assert(#names == 1 and names[1] == "Theramore Epaulets")
    assert(#QM.Search:Local("epaulets") == 2, "no faction given: both")
    local slot, why = QM.Wishlist:Add(QM.me, 113)
    assert(not slot and why == "Horde only")
    assert(QM.Wishlist:Add(QM.me, 114) == 3)
    slash("")
    wow.click(slotButton(3))
    typeSearch("epaulets")
    assert(#shownRows() == 1 and row(1).name.text == "Theramore Epaulets")
    QM = relog(QM, { name = "Grunt", faction = "Horde" })
    assert(QM.Wishlist:Add(QM.me, 113) == 3)
end

-- Bug sweep 2 ----------------------------------------------------------------

tests["note typed, then another slot clicked: saved to its own slot"] = function()
    local QM = boot()
    slash("")
    wow.click(slotButton(10))
    local note = wow.named.QuartermasterNote
    note:SetFocus()
    note:SetText("Greater Agility")
    wow.click(slotButton(1))                      -- the box still had focus in game
    assert(QM.Plans:Note(QM.me, 10) == "Greater Agility", "saved to Hands")
    assert(QM.Plans:Note(QM.me, 1) == nil, "not to Head")
    assert(not note:HasFocus() and note.text == "")
end

tests["note: Escape throws the edit away"] = function()
    local QM = boot()
    QM.Plans:SetNote(QM.me, 10, "Old")
    slash("")
    wow.click(slotButton(10))
    local note = wow.named.QuartermasterNote
    note:SetFocus()
    note:SetText("New")
    wow.runScript(note, "OnEscapePressed")
    assert(QM.Plans:Note(QM.me, 10) == "Old" and note.text == "Old")
end

tests["rename: clicking away cancels, Enter saves"] = function()
    local QM = boot()
    slash("")
    QM.Window:StartRename()
    local box = wow.named.QuartermasterPlanName
    box:SetText("Nope")
    wow.click(slotButton(1))
    assert(not box.shown and QM.Plans:Active(QM.me).name == "Huntress")
end

tests["tooltips follow plan changes (who-wants cache)"] = function()
    local QM = boot()
    assert(#wow.tooltip(_G, 101) == 0)
    QM.Wishlist:Add(QM.me, 101)
    assert(#wow.tooltip(_G, 101) == 1)
    QM.Plans:New(QM.me, "Second")
    QM.Wishlist:Add(QM.me, 102)
    QM.Wishlist:Add(QM.me, 101, nil, true)
    has(table.concat(wow.tooltip(_G, 101), "\n"), "Head", "best rank wins")
    QM.Plans:Delete(QM.me, 1)
    has(table.concat(wow.tooltip(_G, 101), "\n"), "alternative 1")
    QM.Wishlist:Remove(QM.me, 101)
    assert(#wow.tooltip(_G, 101) == 0)
    QM.Share:Import(QM.me, "QM1;1:101")
    assert(#wow.tooltip(_G, 101) == 1)
end

tests["a character saved before its surname was known is moved, not duplicated"] = function()
    local QM = boot({ chars = { ["Huntress-Normal"] = { plans = { { name = "Old", slots = { [1] = { 101 } } } } } } })
    assert(QM.me == "Huntress-Stormwind")
    assert(QM.db.chars["Huntress-Normal"] == nil)
    assert(QM.Plans:Active(QM.me).name == "Old" and QM.Wishlist:Get(QM.me, 1)[1] == 101)
end

-- Hit -----------------------------------------------------------------------------

-- A hunter wearing Eagle Eye Cap (10 Hit Rating), 20 rating in all, 3% from
-- talents; the plan has Marksman's Helm (30 Hit Rating).
local function hunterWithHit()
    local QM = boot(nil, function()
        wow.equipped[1] = 140
        wow.combat.rating[7] = 20
        wow.combat.other.ranged = 3
    end)
    QM.Wishlist:Add(QM.me, 141)
    return QM
end

tests["hit: measured like the character sheet; plan swaps only item rating"] = function()
    local QM = hunterWithHit()
    local s = QM.Hit:Summary(QM.me)
    assert(s.type == "ranged", "hunters default to ranged hit")
    assert(s.fromRating == 2 and s.other == 3 and s.now == 5)
    assert(s.planRating == 40, "20 - 10 worn + 30 planned")
    assert(s.planFromRating == 4 and s.plan == 7, tostring(s.plan))
    assert(s.short == nil and s.over == nil, "no target yet")
    QM.Hit:SetTarget(QM.me, "boss")
    s = QM.Hit:Summary(QM.me)
    assert(s.target == 8 and math.abs(s.short - 1) < 1e-9)
    QM.Hit:SetTarget(QM.me, "same")
    assert(QM.Hit:Summary(QM.me).over == 2)
end

tests["hit: type-specific item ratings, crit not counted"] = function()
    local QM = boot()
    assert(QM.Hit:ItemRating(wow.link(141), "ranged") == 30, "crit rating isn't hit")
    assert(QM.Hit:ItemRating(wow.link(142), "spell") == 20)
    assert(QM.Hit:ItemRating(wow.link(142), "ranged") == 0, "spell hit only for spells")
    QM.Hit:SetType(QM.me, "spell")
    assert(QM.Hit:TypeFor(QM.me) == "spell" and QM.Hit:Summary(QM.me).type == "spell")
    QM.Hit:SetType(QM.me, "nonsense")
    assert(QM.Hit:TypeFor(QM.me) == "spell")
end

tests["hit: not read in combat or when stats are secret; last value kept"] = function()
    local QM = hunterWithHit()
    wow.combat.other.ranged = 9
    wow.inCombat = true
    assert(not QM.Hit:Measure())
    wow.inCombat = false
    wow.combat.secret = true
    wow.fire("COMBAT_RATING_UPDATE")
    assert(QM.Hit:Summary(QM.me).other == 3, "kept")
    wow.combat.secret = false
    wow.fire("COMBAT_RATING_UPDATE")
    assert(QM.Hit:Summary(QM.me).other == 9, "measured again")
end

tests["hit: each plan keeps its own hit type and target; alts show their last measurement"] = function()
    local QM = hunterWithHit()
    QM.Hit:SetTarget(QM.me, "boss")
    QM.Plans:New(QM.me, "Leveling")
    assert(QM.Hit:TargetFor(QM.me) == nil)
    QM = relog(QM, { name = "Tank", class = "WARRIOR" }, function() wow.combat.rating[7] = 0 end)
    local s = QM.Hit:Summary("Huntress-Stormwind")
    assert(s and s.now == 5, "the hunter's saved measurement")
    assert(QM.Hit:TypeFor(QM.me) == "melee")
    QM.db.chars["New-Alt"] = { class = "MAGE" }
    assert(QM.Hit:Summary("New-Alt") == nil)
    has(QM.Hit:Line("New-Alt"), "not measured yet")
end

tests["window: hit line, menu and tooltip in the Stats tab"] = function()
    local QM = hunterWithHit()
    slash("")
    wow.click(wow.named.QuartermasterFrameTab3)
    local hit = statRow("Ranged hit chance")
    assert(hit and hit.now.text == "5.0%" and hit.plan.text == "7.0%" and hit.delta.text == "+2.0%")
    assert(statRow(QM.Hit.TYPES and "Modifiers" or "Modifiers"), "under Modifiers, as on the character page")
    wow.click(hit)
    wow.click(choiceRow("Raid bosses: 8% (WoW Forever guides)"))
    assert(QM.Hit:TargetFor(QM.me) == 8)
    hit = statRow("Ranged hit chance")
    assert(hit.plan.color[2] < 1 and hit.plan.color[1] == 1, "short of the target: orange")
    wow.runScript(hit, "OnEnter")
    local tip = table.concat(wow.tip.lines, "\n")
    has(tip, "Hunter hit cap note for level 60.")
    has(tip, "Your pet inherits your hit chance.")
    wow.click(wow.named.QuartermasterFrameTab2)
    assert(not hit.shown)
    slash("stats")
    has(printed(), "Ranged hit 5.0% now")
end

-- Character sheet stats (talents included) ---------------------------------------

-- The hunter from hunterWithHit, now with a character sheet: 100 Agility
-- (talents included), 500 ranged attack power, 5% ranged crit, 1000 armor.
local function hunterWithSheet()
    return (function()
        local QM = boot(nil, function()
            wow.equipped[1] = 140
            wow.combat.rating[7] = 20
            wow.combat.other.ranged = 3
            wow.sheet = { primary = { 30, 100, 80, 40, 50 }, ap = 200, rap = 500,
                crit = { melee = 4, ranged = 5, spell = 2 }, spell = 0, heal = 0, armor = 1000 }
        end)
        QM.Wishlist:Add(QM.me, 141)      -- +2 Agility, +20 Hit Rating, +5 crit rating
        return QM
    end)()
end

local function rowByKey(rows, key)
    for _, r in ipairs(rows) do if r.key == key then return r end end
end

tests["sheet: now from the character sheet, plan adds the gear change via the game's conversions"] = function()
    local QM = hunterWithSheet()
    local rows, mode = QM.Stats:Rows(QM.me)
    assert(mode == "sheet")
    local agi = rowByKey(rows, "sheet:agi")
    assert(agi.now == 100 and agi.plan == 102, "talents are in now; +2 from the helm")
    local rap = rowByKey(rows, "sheet:rap")
    assert(rap.now == 500 and rap.plan == 504, "2 ranged AP per Agility (the game's rate)")
    local crit = rowByKey(rows, "sheet:critRanged")
    assert(crit.now == 5 and math.abs(crit.plan - 5.6) < 1e-9, tostring(crit.plan))
    assert(rowByKey(rows, "sheet:armor").plan == 1004, "2 armor per Agility")
    assert(rowByKey(rows, "sheet:ap") == nil and rowByKey(rows, "sheet:spellDamage") == nil, "ranged rows for a hunter")
    assert(rows[1].key == "sheet:str", "character sheet order")
    for _, r in ipairs(rows) do assert(not r.key:find("HIT"), "hit has its own line") end
end

tests["sheet: hit type picks the rows; focus moves a row up"] = function()
    local QM = hunterWithSheet()
    QM.Hit:SetType(QM.me, "spell")
    local rows = QM.Stats:Rows(QM.me)
    assert(rowByKey(rows, "sheet:critSpell") and not rowByKey(rows, "sheet:rap"))
    QM.Hit:SetType(QM.me, "ranged")
    QM.Plans:ToggleFocus(QM.me, "sheet:critRanged")
    rows = QM.Stats:Rows(QM.me)
    assert(rows[1].key == "sheet:critRanged" and rows[1].focus)
end

tests["sheet: setting off shows item stats only, and hit from gear only"] = function()
    local QM = hunterWithSheet()
    QM.Options:Set("includeTalents", false)
    local rows, mode = QM.Stats:Rows(QM.me)
    assert(mode == "items" and rowByKey(rows, "ITEM_MOD_AGILITY_SHORT").now == 10)
    local s = QM.Hit:Summary(QM.me)
    assert(s.gearOnly and s.now == 2 and s.plan == 4, "no talents: 2% now, 4% with the plan")
    has(QM.Hit:Line(QM.me), "Ranged hit from gear 2.0% now")
    QM.Options:Set("includeTalents", true)
    assert(select(2, QM.Stats:Rows(QM.me)) == "sheet" and QM.Hit:Summary(QM.me).now == 5)
end

tests["sheet: not read in combat or while stats are secret; alts unmeasured fall back"] = function()
    local QM = hunterWithSheet()
    wow.sheet.primary[2] = 150
    wow.inCombat = true
    wow.fire("UNIT_STATS", "player")
    assert(rowByKey(QM.Stats:Rows(QM.me), "sheet:agi").now == 100)
    wow.inCombat = false
    wow.fire("UNIT_STATS", "target")
    assert(rowByKey(QM.Stats:Rows(QM.me), "sheet:agi").now == 100, "other units ignored")
    wow.fire("UNIT_STATS", "player")
    assert(rowByKey(QM.Stats:Rows(QM.me), "sheet:agi").now == 150)
    QM.db.chars["Alt-X"] = { class = "MAGE" }
    assert(select(2, QM.Stats:Rows("Alt-X")) == "unmeasured")
end

tests["options page, window checkbox and /qm talents share one setting"] = function()
    local QM = hunterWithSheet()
    local setting = wow.settings.QUARTERMASTER_TALENTS
    assert(setting and setting.get() == true)
    setting.set(false)
    assert(QM.db.settings.includeTalents == false)
    slash("")
    wow.click(wow.named.QuartermasterFrameTab3)
    local box = wow.named.QuartermasterTalents
    assert(box.shown and box.checked == false)
    has(win().statSource.text, "From the gear alone")
    wow.click(box)
    assert(QM.db.settings.includeTalents == true and setting.get() == true)
    has(win().statSource.text, "From your character page")
    assert(statRow("Strength"))
    slash("talents off")
    assert(not QM.Stats:IncludeTalents() and box.checked == false)
    slash("options")
    assert(wow.openedSettings == 7)
    wow.openedSettings = nil
    _G.Quartermaster_OnCompartmentClick(nil, "RightButton")
    assert(wow.openedSettings == 7)
end

-- Item names learned in game ---------------------------------------------------

tests["index: learns gear names in the background, including from the server"] = function()
    local QM = boot(nil, function()
        wow.uncached[140] = true                -- not in the client's cache yet
        wow.items[900] = { name = "Gloves of the Future", equipLoc = "INVTYPE_HAND", quality = 4 }
    end)
    for _ = 1, 5 do table.remove(wow.timers, 1)() end
    local known = QM.Index:Items()
    assert(known[102] and known[102][1] == "Old Cap" and known[102][2] == "INVTYPE_HEAD")
    assert(known[140] == nil and wow.loadRequests[1] == 140, "asked the server for it")
    assert(not QM.Index:Done(), "waiting for the server")
    wow.fire("ITEM_DATA_LOAD_RESULT", 140, true)
    wow.runTimers()
    assert(QM.Index:Items()[140][1] == "Eagle Eye Cap")
    assert(QM.Index:Done())
    local found = QM.Search:Local("eagle eye", {})
    assert(#found == 1 and found[1].itemID == 140 and found[1].equipLoc == "INVTYPE_HEAD")
    assert(QM.Search:Local("cap", { slotID = 1 })[1].itemID == 140, "slot filter works on learned items")
end

tests["index: leaves out gear above the level cap"] = function()
    local QM = boot()
    wow.items[900] = { name = "Gloves of the Future", equipLoc = "INVTYPE_HAND", quality = 4 }
    local info = _G.C_Item.GetItemInfo
    _G.C_Item.GetItemInfo = function(id)
        local name, link, quality, ilvl, req, t, st, stack, loc = info(id)
        if id == 900 then req = 70 end
        return name, link, quality, ilvl, req, t, st, stack, loc
    end
    wow.runTimers()
    assert(QM.Index:Items()[900] == nil and QM.Index:Items()[102] ~= nil)
end

tests["index: kept for the account; a game update looks again"] = function()
    local QM = boot()
    wow.runTimers()
    local db = QM.db
    assert(db.index.cursor == 1000 and db.index.count > 0)
    QM = boot(db)
    assert(QM.Index:Done() and QM.Search:Local("eagle", {})[1], "known straight away")
    QM = boot(db, function() wow.build = "71500" end)
    assert(db.index.cursor == 0 and QM.Search:Local("eagle", {})[1], "rescans, keeps names")
end

tests["index: an item the server never sends is given up on"] = function()
    local QM = boot(nil, function() wow.uncached[140] = true end)
    wow.runTimers()
    assert(QM.Index:Done() and QM.Index:Items()[140] == nil)
end

tests["window: search shows how far item names are learned"] = function()
    local QM = boot()
    slash("")
    wow.click(slotButton(1))
    QM.db.index.cursor = 250
    QM.Index.MAX_ID = 1000
    local text = QM.Window:SearchInfo()
    assert(text:find("Item names are still loading: 25%", 1, true), text)
    QM.db.index.cursor = 1000
    assert(QM.Window:SearchInfo() == "")
end

tests["journal: waits for the search to start before reading it"] = function()
    local QM = boot(nil, function() wow.searchSize = 0 end)
    wow.journal = { { id = 101, instanceID = 1, encounterID = 10 } }
    local got
    QM.Journal:Search("helm", function(r) got = r end)
    assert(got == nil, "nothing read in the same frame")
    for _ = 1, 3 do table.remove(wow.timers, 1)() end
    assert(got == nil, "guide data still loading")
    wow.searchSize = 500
    wow.runTimers()
    assert(got and got[1].itemID == 101)
end

tests["stats: a planned copy you own keeps its random suffix stats"] = function()
    local QM = boot(nil, function()
        wow.equipped[1] = 101
        -- Worn with a suffix: its link carries extra stats.
        wow.suffix = { [101] = { ITEM_MOD_STRENGTH_SHORT = 2 } }
    end)
    QM.Plans:New(QM.me, "Current gear", "equipped")
    local _, plan = QM.Stats:Totals(QM.me)
    local now = QM.Stats:Totals(QM.me)
    assert(now.ITEM_MOD_STRENGTH_SHORT == 2 and plan.ITEM_MOD_STRENGTH_SHORT == 2, "same copy, same stats")
    for _, r in ipairs(QM.Stats:ItemRows(QM.me)) do assert(r.delta == 0, r.label) end
    wow.suffix = nil
end

-- Sources: the Adventure Guide's loot tables, and what's seen in game -----------

-- A small Adventure Guide: one tier, a dungeon with two bosses and a raid.
local function fakeGuide(state)
    local tiers = { { dungeons = { { id = 1, name = "Dire Maul", bosses = {
        { id = 10, name = "Tendris", loot = { 101 } }, { id = 11, name = "Immol'thar", loot = { 105, 106 } } } } },
        raids = { { id = 2, name = "Molten Core", bosses = { { id = 20, name = "Lucifron", loot = { 140 } } } } } } }
    state.tier, state.filter, state.slot = 1, { 1, 0 }, 3
    _G.EJ_GetNumTiers = function() return #tiers end
    _G.EJ_SelectTier = function(t) state.tier = t end
    _G.EJ_GetCurrentTier = function() return state.tier end
    _G.EJ_GetLootFilter = function() return state.filter[1], state.filter[2] end
    _G.EJ_SetLootFilter = function(c, sp) state.filter = { c, sp } end
    _G.EJ_GetInstanceByIndex = function(i, raid)
        local list = tiers[state.tier][raid and "raids" or "dungeons"]
        local inst = list[i]
        if inst then return inst.id, inst.name end
    end
    local function instance(id)
        for _, t in ipairs(tiers) do
            for _, k in ipairs({ "dungeons", "raids" }) do
                for _, inst in ipairs(t[k]) do if inst.id == id then return inst end end
            end
        end
    end
    _G.EJ_SelectInstance = function(id) state.instance, state.boss = instance(id), nil end
    _G.EJ_GetEncounterInfoByIndex = function(i, id)
        local b = instance(id).bosses[i]
        if b then return b.name, "", b.id end
    end
    _G.EJ_SelectEncounter = function(id)
        for _, b in ipairs(state.instance.bosses) do if b.id == id then state.boss = b end end
    end
    _G.EJ_GetNumLoot = function() return state.boss and #state.boss.loot or 0 end
    _G.EJ_GetEncounterInfo = function(id)
        for _, t in ipairs(tiers) do
            for _, k in ipairs({ "dungeons", "raids" }) do
                for _, inst in ipairs(t[k]) do
                    for _, b in ipairs(inst.bosses) do if b.id == id then return b.name end end
                end
            end
        end
    end
    _G.C_EncounterJournal = {
        GetLootInfoByIndex = function(i) return { itemID = state.boss.loot[i], encounterID = state.boss.id } end,
        GetSlotFilter = function() return state.slot end,
        SetSlotFilter = function(f) state.slot = f end,
        ResetSlotFilter = function() state.slot = 0 end,
    }
end

tests["sources: reads the Adventure Guide's loot tables once, and puts its filters back"] = function()
    local state = {}
    local QM = boot(nil, function() fakeGuide(state) end)
    wow.runTimers()
    assert(QM.Journal:WalkDone())
    has(QM.Journal:WalkStatus(), "2 dungeons and raids, 4 drops read")
    has(QM.Sources:Get(106)[1].text, "Immol'thar, Dire Maul")
    has(QM.Sources:Get(140)[1].text, "Lucifron, Molten Core")
    assert(state.filter[1] == 1 and state.slot == 3 and state.tier == 1, "the guide's filters are back")
    -- Not again on the next login, until a game update.
    state.instance = nil
    boot(QM.db, function() fakeGuide(state) end)
    wow.runTimers()
    assert(state.instance == nil, "not read again")
end

tests["sources: waits while the Adventure Guide is open"] = function()
    local state = {}
    local QM = boot(nil, function() fakeGuide(state) wow.guideOpen = true end)
    for _ = 1, 50 do local t = table.remove(wow.timers, 1) if t then t() end end
    assert(not QM.Journal:WalkDone())
    wow.guideOpen = false
    wow.runTimers()
    assert(QM.Journal:WalkDone())
end

tests["sources: says why when the guide is off in this game mode"] = function()
    local QM = boot(nil, function()
        fakeGuide({})
        _G.GameRulesUtil = { EJIsDisabled = function() return true end }
    end)
    wow.runTimers()
    has(QM.Journal:WalkStatus(), "turned off in this game mode")
    _G.GameRulesUtil = nil
end

tests["sources: vendors, quest rewards and loot are learned as you play"] = function()
    local QM = boot(nil, function()
        _G.UnitName = function(unit)
            if unit == "npc" or unit == "questnpc" then return "Quartermaster Lawson" end
            if unit == "target" then return "Defias Pillager" end
            return wow.player.name
        end
        _G.GetRealZoneText = function() return "Westfall" end
        _G.GetMerchantNumItems = function() return 2 end
        _G.GetMerchantItemID = function(i) return ({ 101, 999 })[i] end
        _G.C_MerchantFrame = { GetItemInfo = function() return { price = 12500 } end }
        _G.GetMoneyString = function(c) return c .. "c" end
        _G.GetTitleText = function() return "The Defias Brotherhood" end
        _G.GetNumQuestChoices = function() return 1 end
        _G.GetNumQuestRewards = function() return 0 end
        _G.GetQuestItemLink = function() return wow.link(105) end
        _G.UnitExists = function() return true end
        _G.UnitIsDead = function() return true end
        _G.UnitIsPlayer = function() return false end
        _G.GetNumLootItems = function() return 1 end
        _G.GetLootSlotLink = function() return wow.link(140) end
    end)
    wow.fire("MERCHANT_SHOW")
    wow.fire("QUEST_DETAIL")
    wow.fire("QUEST_COMPLETE")             -- the same quest again: kept once
    wow.fire("LOOT_OPENED")
    has(QM.Sources:Get(101)[1].text, "Vendor: Quartermaster Lawson, 12500c, Westfall")
    assert(QM.db.found[999] == nil, "not gear")
    local quest = QM.Sources:Get(105)
    assert(#quest == 1)
    has(quest[1].text, "Quest: The Defias Brotherhood, from Quartermaster Lawson, Westfall")
    has(QM.Sources:Get(140)[1].text, "Drop: Defias Pillager, Westfall")
end

-- AtlasLoot, as AtlasLootClassic keeps its tables (ItemDB.Storage).
local function fakeAtlasLoot()
    local loaded = false
    local content = { __index = {
        GetName = function(self) return self.name end,
        GetNameForItemTable = function(self, i) return self.items[i].name end,
    } }
    local storage = {}
    _G.AtlasLoot = { ItemDB = { Storage = storage },
        -- Crafting tables list recipe spells; 20500 makes item 105.
        Data = { Profession = {
            IsProfessionSpell = function(id) return id >= 20000 end,
            GetCreatedItemID = function(id) return ({ [20500] = 105 })[id] end,
        } },
        Loader = {
        LoadAllModules = function()
            if loaded then return end
            loaded = true
            storage.AtlasLootClassic_DungeonsAndRaids = {
                TheDeadmines = setmetatable({ name = "The Deadmines", items = {
                    { name = "Edwin VanCleef", [1] = { { 1, 140 }, { 2, 101 } } },
                    { name = "Linked", link = { "x", "y", 1 } },
                } }, content),
            }
            storage.AtlasLootClassic_Crafting = {
                Blacksmithing = setmetatable({ name = "Blacksmithing", items = {
                    { name = "Armor", [1] = { { 1, 20500 }, { 2, "ac123" }, { 3, 20999 } } },
                } }, content),
            }
        end } }
end

tests["atlasloot: sources from AtlasLoot's loot tables when it's installed"] = function()
    local QM = boot(nil, function() fakeAtlasLoot() end)
    has(QM.AtlasLoot:Status(), "0 sources")
    wow.runTimers()                               -- loads AtlasLoot's modules after login
    has(QM.AtlasLoot:Status(), "3 sources from 2 loot tables")
    has(QM.Sources:Get(140)[1].text, "Drop: Edwin VanCleef, The Deadmines")
    has(QM.Sources:Get(105)[1].text, "Crafted: Blacksmithing, Armor")
    -- Forever's own knowledge comes first.
    QM.db.found[101] = { { "quest", "The Defias Brotherhood", "Gryan Stoutmantle", "Westfall" } }
    local lines = QM.Sources:Get(101)
    has(lines[1].text, "Quest: The Defias Brotherhood")
    has(lines[2].text, "Drop: Edwin VanCleef")
    -- And the farm list groups by it.
    QM.Wishlist:Add(QM.me, 140)
    local groups = QM.Farm:Groups(QM.me)
    assert(groups[1].title == "The Deadmines" and groups[1].items[1].detail == "Edwin VanCleef")
    _G.AtlasLoot = nil
end

tests["atlasloot: not installed, or changed beyond recognition: no errors"] = function()
    local QM = boot()
    has(QM.AtlasLoot:Status(), "not installed")
    assert(#QM.Sources:Get(140) == 0)
    _G.AtlasLoot = { ItemDB = { Storage = { Weird = { Thing = { items = { "nope", { [1] = "bad" } } } } } } }
    assert(#QM.AtlasLoot:Entries(140) == 0)
    _G.AtlasLoot = nil
end

tests["window: the Gear tab lists the plan, needed first, with sources; click opens the slot"] = function()
    local QM = boot(nil, function() wow.equipped[1] = 101 end)
    QM.Wishlist:Add(QM.me, 101)                       -- owned (worn)
    QM.Wishlist:Add(QM.me, 105)                       -- needed
    QM.db.drops[105] = { { instance = "Stratholme", boss = "Baron Rivendare" } }
    slash("")
    assert(QM.Window.tab == QM.Window.TAB_GEAR, "opens on the Gear tab")
    has(win().heading.text, "Gear in the plan")
    assert(row(1).item.itemID == 105, "needed first")
    has(row(1).sub.text, "Back · ")
    has(row(1).sub.text, "Baron Rivendare, Stratholme")
    assert(row(2).item.itemID == 101 and row(2).strike.shown and not row(1).strike.shown, "got it: struck through")
    assert(#shownRows() == 2, "slots with nothing planned aren't listed")
    wow.click(row(1))
    assert(QM.Window.tab == QM.Window.TAB_SLOT and win().heading.text == "Back")
end

tests["use equipped: a slot goes back to what's worn, the plan kept as an alternative"] = function()
    local QM = boot(nil, function() wow.equipped[1] = 102 end)
    QM.Wishlist:Add(QM.me, 101)                      -- planned: Backwood Helm; worn: Old Cap
    slash("")
    wow.click(slotButton(1))
    local b = wow.named.QuartermasterUseEquipped
    assert(b.shown)
    wow.click(b)
    local list = QM.Wishlist:Get(QM.me, 1)
    assert(list[1] == 102 and list[2] == 101, "worn first, the old plan an alternative")
    assert(not b.shown, "nothing to go back to now")
    wow.click(slotButton(7))
    assert(not b.shown, "nothing equipped on the legs")
    assert(QM.Wishlist:UseEquipped(QM.me, 7) == nil)
end

tests["enchants: read from the game's texts; planned ones replace the worn ones in the stats"] = function()
    local E
    local QM = boot(nil, function()
        wow.equipped[10] = 101
        _G.C_TooltipInfo = { GetInventoryItem = function(_, slot)
            if slot == 10 then return { lines = { { type = 15, leftText = "Enchanted: +5 Agility" } } } end
            return { lines = {} }
        end }
        -- The game's spells: the reference ones and two glove enchants; a
        -- modern enchant above the range, and a test spell.
        local names = { [13815] = "Enchant Gloves - Agility", [7867] = "Enchant Boots - Minor Agility",
            [20012] = "Enchant Gloves - Greater Agility", [20013] = "Enchant Gloves - Greater Strength",
            [21000] = "Enchant Gloves - Greater Agility DND", [90000] = "Enchant Gloves - Crafter's Focus" }
        _G.C_Spell = {
            GetSpellName = function(id) return names[id] end,
            GetSpellDescription = function(id) return ({
                [20012] = "Permanently enchant gloves to increase Agility by 7.",
                [20013] = "Permanently enchant gloves to increase Strength by 7." })[id] end,
            GetSpellTexture = function() return 135913 end,
        }
    end)
    QM.Enchants.MAX_SPELL = 30000
    E = QM.Enchants
    -- The text reader.
    local t = E:Parse("Permanently enchant a cloak to give 70 additional armor.")
    assert(t.RESISTANCE0_NAME == 70)
    t = E:Parse("Permanently enchant chest armor to increase all stats by 3.")
    assert(t.ITEM_MOD_STRENGTH_SHORT == 3 and t.ITEM_MOD_SPIRIT_SHORT == 3)
    assert(E:Parse("+5 Agility").ITEM_MOD_AGILITY_SHORT == 5)
    -- Worn now, and planned.
    assert(E:CurrentText(QM.me, 10) == "+5 Agility")
    local now, plan = QM.Stats:Totals(QM.me)
    local agiNow = now.ITEM_MOD_AGILITY_SHORT
    assert(plan.ITEM_MOD_AGILITY_SHORT == agiNow, "keep current: no change")
    QM.Wishlist:Add(QM.me, 155, 10)                   -- other gloves planned: the enchant stays on the old ones
    local _, other = QM.Stats:Totals(QM.me)
    assert((other.ITEM_MOD_AGILITY_SHORT or 0) == agiNow - 5 + (wow.items[155].stats.ITEM_MOD_AGILITY_SHORT or 0)
        - (wow.items[101].stats.ITEM_MOD_AGILITY_SHORT or 0), "a new item comes without the old enchant")
    QM.Wishlist:Remove(QM.me, 155)
    E:Set(QM.me, 10, 20013)
    plan = select(2, QM.Stats:Totals(QM.me))
    assert(plan.ITEM_MOD_AGILITY_SHORT == agiNow - 5 and plan.ITEM_MOD_STRENGTH_SHORT == 7, "replaced")
    local change = QM.Sheet:GearChange(QM.me)
    assert(change.agi == -5 and change.str == 7, "and on top of the character page")
    E:Set(QM.me, 10, 0)
    plan = select(2, QM.Stats:Totals(QM.me))
    assert(plan.ITEM_MOD_AGILITY_SHORT == agiNow - 5, "no enchant: the worn one comes off")
    -- The game's glove enchants, looked up in the background (no other add-on).
    wow.runTimers()
    local gloves = E:For(10)
    assert(#gloves == 3, "Agility, Greater Agility, Greater Strength; not the test or modern spell")
    assert(E:For(8)[1] == 7867)
    slash("")
    local b = wow.named.QuartermasterEnchant10
    assert(b and b.shown)
    wow.click(b)                                      -- searches this slot's enchants, like gear
    assert(win().heading.text == "Enchant: Hands")
    assert(row(1).item.name == "Keep current enchant")
    assert(row(2).item.name == "No enchant" and row(2).item.picked, "set above")
    assert(#shownRows() == 2, "like the gear search: nothing listed until you type")
    typeSearch("agi")
    assert(#shownRows() == 4)
    -- Weapon enchants follow the weapon: no 2H enchant on a one-hander.
    local more = {
        [7745] = { "Enchant 2H Weapon - Minor Impact", "+2 damage." },
        [7786] = { "Enchant Weapon - Minor Beastslayer", "+2 damage to beasts." },
        [7790] = { "Enchant 2H Weapon - Lesser Strength",
                   "Permanently enchant a two-handed melee weapon to increase Strength by 15." },
        [20034] = { "Enchant Weapon - Crusader", "Permanently enchant a melee weapon so that often when attacking "
                   .. "in melee it heals for 75 to 125 and increases Strength by 100 for 15 sec." },
    }
    local getName, getDesc = _G.C_Spell.GetSpellName, _G.C_Spell.GetSpellDescription
    _G.C_Spell.GetSpellName = function(id) return more[id] and more[id][1] or getName(id) end
    _G.C_Spell.GetSpellDescription = function(id) return more[id] and more[id][2] or getDesc(id) end
    E.scanned, E.byslot = false, nil
    E:Scan()
    wow.runTimers()
    ITEMS[130] = { name = "Short Sword", equipLoc = "INVTYPE_WEAPON", stats = {} }
    ITEMS[131] = { name = "Greataxe", equipLoc = "INVTYPE_2HWEAPON", stats = {} }
    QM.Wishlist:Add(QM.me, 130, 16)
    local function ids(list) local set = {} for _, id in ipairs(list) do set[id] = true end return set end
    local mh = ids(E:ForSlot(QM.me, 16))
    assert(mh[20034] and not mh[7790], "one-hander: weapon enchants only")
    assert(not E:Set(QM.me, 16, 7790), "can't plan a 2H enchant on a one-hander")
    assert(next(E:Stats(20034)) == nil, "Crusader is a proc: not counted")
    QM.Wishlist:Add(QM.me, 131, 16)
    assert(ids(E:ForSlot(QM.me, 16))[7790], "two-hander: 2H enchants too")
    assert(E:Set(QM.me, 16, 7790))
    local ok = E:Valid(QM.me, 17, 7786)
    assert(not ok, "a two-hander leaves nothing to enchant in the off hand")
    QM.Wishlist:Add(QM.me, 130, 16)               -- back to the one-hander: the 2H enchant no longer counts
    local okNow, why = E:Valid(QM.me, 16, 7790)
    assert(not okNow and why == "needs a two-handed weapon")
    local _, p = QM.Stats:Totals(QM.me)
    assert((p.ITEM_MOD_STRENGTH_SHORT or 0) < 15, "not counted while it doesn't fit")
    -- The game's own check, read at the professions window, wins over the rule.
    wow.equipped[16] = 130
    QM.Inventory:ScanEquipped()
    _G.ItemLocation = { CreateFromEquipmentSlot = function(_, slot) return { slot = slot } end,
                        CreateFromBagAndSlot = function(_, bag, i) return { bag = bag, i = i } end }
    _G.C_Item.GetItemGUID = function(loc) return "Item-" .. tostring(loc.slot or loc.i) end
    _G.C_SpellBook = { IsSpellKnown = function(id) return id == 20034 or id == 7786 end }
    local asked = {}
    _G.C_TradeSkillUI = { IsEnchantTargetValid = function(id, guid)
        asked[#asked + 1] = id .. "@" .. guid
        return id ~= 20034                                 -- say the game refuses Crusader here
    end, GetRecipeInfo = function() return nil end }
    wow.fire("TRADE_SKILL_SHOW")
    wow.runTimers()
    assert(#asked == 2, "only recipes the character knows, on the item it owns")
    local okC, whyC = E:Valid(QM.me, 16, 20034)
    assert(not okC and whyC == "the game doesn't allow it on this item")
    assert(not ids(E:ForSlot(QM.me, 16))[20034] and ids(E:ForSlot(QM.me, 16))[7786])
    _G.C_TradeSkillUI, _G.C_SpellBook, _G.ItemLocation, _G.C_Item.GetItemGUID = nil, nil, nil, nil
    wow.equipped[16] = nil
    QM.Inventory:ScanEquipped()
    QM.Wishlist:Remove(QM.me, 130); QM.Wishlist:Remove(QM.me, 131)
    E:Set(QM.me, 16, nil)
    ITEMS[130], ITEMS[131] = nil, nil
    typeSearch("strength")                            -- by name or stat
    assert(#shownRows() == 3 and row(3).item.name == "Enchant Gloves - Greater Strength")
    has(row(3).sub.text, "+7 Strength")
    typeSearch("greater agility")
    wow.click(row(3))
    assert(E:Planned(QM.me, 10) == 20012)
    assert(win().heading.text == "Hands" and win().search:GetText() == "", "picked: back to the slot")
    wow.click(slotButton(10))
    assert(win().heading.text == "Hands", "a gear slot goes back to the gear")
    wow.runScript(b, "OnEnter")
    has(table.concat(wow.tip.lines, "\n"), "Planned: Enchant Gloves - Greater Agility (+7 Agility)")
    assert(wow.named.QuartermasterEnchant1 == nil, "no enchant slot on the head")
    _G.C_TooltipInfo, _G.C_Spell = nil, nil
end

tests["names: other characters in their class colour"] = function()
    local QM = boot(nil, function()
        _G.C_ClassColor = { GetClassColor = function(class)
            return { WrapTextInColorCode = function(_, text) return "|c" .. class .. "|" .. text .. "|r" end }
        end }
    end)
    QM.Wishlist:Add(QM.me, 105)
    relog(QM, { name = "Tank", class = "WARRIOR" })
    has(table.concat(wow.tooltip(_G, 105), "\n"), "Planned by |cHUNTER|Huntress|r: Back")
    _G.C_ClassColor = nil
end

-- Right-click on the game's character page, toasts, map ------------------------

tests["character page: right-click a slot opens Quartermaster on it; tooltip says so"] = function()
    local QM = boot(nil, function()
        _G.CharacterBackSlot = wow.widget("ItemButton", "CharacterBackSlot")
        _G.IsModifierKeyDown = function() return false end
    end)
    QM.Wishlist:Add(QM.me, 105)
    wow.runScript(_G.CharacterBackSlot, "OnClick", "LeftButton")
    assert(win() == nil or not win().shown, "left-click is the game's")
    wow.runScript(_G.CharacterBackSlot, "OnClick", "RightButton")
    assert(win().shown and QM.Window.slotID == 15 and win().heading.text == "Back")
    _G.GameTooltip:SetOwner()
    _G.GameTooltip.IsShown = function() return true end
    wow.runScript(_G.CharacterBackSlot, "OnEnter")
    local text = table.concat(wow.tip.lines, "\n")
    has(text, "Planned: ")
    has(text, "Cape of the Black Baron")
    has(text, "Right-click: Plan this slot")
    QM.db.settings.slotClick = false
    win():Hide()
    wow.runScript(_G.CharacterBackSlot, "OnClick", "RightButton")
    assert(not win().shown, "setting off")
    _G.CharacterBackSlot = nil
end

tests["toast: getting a planned item, for you or an alt; not when equipping"] = function()
    local QM = boot(nil, function() wow.equipped[1] = 102 end)
    QM.Wishlist:Add(QM.me, 101)
    QM.Wishlist:Add(QM.me, 102, nil, true)
    relog(QM, { name = "Tank" })
    QM = relog(QM, { name = "Huntress" })
    QM.Wishlist:Get("Tank-Stormwind", 15)              -- the tank has a plan too
    wow.runTimers()                                    -- first bag scan of the session: no toast
    local toast = wow.named.QuartermasterToast
    assert(toast == nil or not toast.shown)
    -- Loot the planned helm.
    wow.bags[0] = { [1] = { itemID = 101 } }
    wow.fire("BAG_UPDATE_DELAYED")
    wow.runTimers()
    toast = wow.named.QuartermasterToast
    assert(toast and toast.name.text == "Backwood Helm")
    assert(toast.text.text == "Head", toast.text.text)
    has(printed(), "Backwood Helm")
    -- A second Backwood Helm: you already have the one you planned.
    toast:Hide()
    wow.bags[0][4] = { itemID = 101 }
    wow.fire("BAG_UPDATE_DELAYED")
    wow.runTimers()
    assert(not toast.shown, "not for a copy you didn't need")
    wow.bags[0][4] = nil
    wow.fire("BAG_UPDATE_DELAYED")
    wow.runTimers()
    -- Take off the worn cap into the bags: not gained.
    toast:Hide()
    wow.equipped[1] = nil
    wow.fire("PLAYER_EQUIPMENT_CHANGED", 1)
    wow.bags[0][2] = { itemID = 102 }
    wow.fire("BAG_UPDATE_DELAYED")
    wow.runTimers()
    assert(not toast.shown, "taking gear off isn't getting it")
    -- Something only the tank planned.
    QM.Wishlist:Add("Tank-Stormwind", 105)
    wow.bags[0][3] = { itemID = 105 }
    wow.fire("BAG_UPDATE_DELAYED")
    wow.runTimers()
    has(toast.text.text, "Planned by Tank: Back")
    assert(not toast.shown, "gone after a few seconds")
    QM.Toast:Show(105)
    wow.click(toast)
    assert(win().shown and QM.Window.key == "Tank-Stormwind" and QM.Window.slotID == 15, "click opens it")
end

tests["map: dungeon entrances and places seen in game; the game's own map pin"] = function()
    local pin, tracked, opened
    local QM = boot(nil, function()
        local function vec(x, y) return { GetXY = function() return x, y end } end
        _G.C_Map = {
            GetFallbackWorldMapID = function() return 947 end,
            GetMapChildrenInfo = function() return { { mapID = 1415 } } end,
            GetBestMapForUnit = function() return 1436 end,
            GetPlayerMapPosition = function() return vec(0.5612, 0.3123) end,
            CanSetUserWaypointOnMap = function() return true end,
            SetUserWaypoint = function(p) pin = p end,
        }
        _G.C_EncounterJournal = { GetDungeonEntrancesForMap = function()
            return { { name = "The Deadmines", position = vec(0.42, 0.71), journalInstanceID = 63 } }
        end }
        _G.UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { m, x, y } end }
        _G.C_SuperTrack = { SetSuperTrackedUserWaypoint = function(v) tracked = v end }
        _G.OpenWorldMap = function(m) opened = m end
    end)
    _G.QuartermasterQuestie, _G.QuartermasterEntrances = {}, {}     -- the game's data only here
    QM.db.drops[140] = { { instance = "Deadmines", boss = "Edwin VanCleef" } }
    local place = QM.Map:For(140)
    assert(place[1] == 1415 and place[2] == 0.42 and place[4] == "Deadmines (entrance)", "matched without 'The'")
    QM.Learn:Add(101, { "vendor", "Gryan", nil, "Westfall" })
    place = QM.Map:For(101)
    assert(place[1] == 1436 and place[2] == 0.5612 and place[4]:find("Vendor: Gryan", 1, true))
    -- In the window: the slot's button pins it.
    QM.Wishlist:Add(QM.me, 140)
    slash("")
    wow.click(slotButton(1))
    local button = wow.named.QuartermasterShowOnMap
    assert(button.shown)
    wow.click(button)
    assert(pin[1] == 1415 and tracked == true and opened == 1415, "pin, track, open the map")
    _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    opened = nil
    wow.click(button)
    assert(opened == nil, "gamepad mode: the player opens the map")
    has(printed(), "Open the world map to see it")
    _G.InputUtil = nil
    has(printed(), "Map pin placed: Deadmines (entrance)")
    wow.click(slotButton(7))
    assert(not button.shown, "nothing planned there")
    -- A different name, but the same instance (map ID 36, from the Adventure Guide).
    _G.EJ_GetInstanceInfo = function() return "The Deadmines", nil, nil, nil, nil, nil, nil, nil, nil, 36 end
    QM.Map.entrances = nil
    QM.db.drops[140] = nil
    QM.db.found[140] = { { "drop", "Edwin VanCleef", "Deadmines (Westfall)", 36 } }
    assert(QM.Map:For(140)[1] == 1415, "matched by the instance's map ID")
    -- A source without a known place: the button is there, but greyed out.
    QM.db.found[140] = { { "drop", "Somebody", "Nowhere Keep" } }
    wow.click(slotButton(1))
    assert(button.shown and button.disabled)
    _G.EJ_GetInstanceInfo = nil
    _G.C_Map, _G.C_EncounterJournal, _G.UiMapPoint, _G.C_SuperTrack, _G.OpenWorldMap = nil, nil, nil, nil, nil
end

tests["map: entrance not marked on the game's maps: the instance's zone from the guide"] = function()
    local opened
    local QM = boot(nil, function()
        _G.C_Map = {
            GetMapChildrenInfo = function() return {} end,
            GetMapInfo = function(id)
                return ({ [291] = { name = "The Deadmines", mapType = 4, parentMapID = 52 },
                          [52] = { name = "Westfall", mapType = 3, parentMapID = 1415 },
                          [1415] = { name = "Eastern Kingdoms", mapType = 2, parentMapID = 947 } })[id]
            end,
        }
        _G.C_EncounterJournal = { GetDungeonEntrancesForMap = function() return {} end }
        _G.EJ_GetNumTiers = function() return 1 end
        _G.EJ_SelectTier = function() end
        _G.EJ_GetInstanceByIndex = function(i, raid)
            if i == 1 and not raid then return 63, "Deadmines" end
        end
        _G.EJ_GetInstanceInfo = function() return "Deadmines", nil, nil, nil, nil, nil, 291, nil, nil, 36 end
        _G.OpenWorldMap = function(m) opened = m end
    end)
    _G.QuartermasterQuestie, _G.QuartermasterEntrances = {}, {}     -- the game's data only here
    QM.db.drops[140] = { { instance = "The Deadmines", boss = "Edwin VanCleef" } }
    local place = QM.Map:For(140)
    assert(place and place[1] == 52 and place.zoneOnly == "Westfall", "the zone the guide puts it in")
    QM.Map:Show(place)
    assert(opened == 52, "opens Westfall's map")
    slash("map 140")
    has(printed(), "showing Westfall")
    slash("mapinfo")
    has(printed(), "map info: 3 maps")
    _G.C_Map, _G.C_EncounterJournal, _G.OpenWorldMap = nil, nil, nil
    _G.EJ_GetNumTiers, _G.EJ_SelectTier, _G.EJ_GetInstanceByIndex, _G.EJ_GetInstanceInfo = nil, nil, nil, nil
end

tests["map: no guide: zone from AtlasLoot's instance map, entrance from the zone's map link"] = function()
    local QM = boot(nil, function()
        _G.C_Map = {
            GetMapChildrenInfo = function() return {} end,
            GetMapInfo = function(id)
                return ({ [1581] = { name = "The Deadmines", mapType = 4, parentMapID = 1436 },
                          [1436] = { name = "Westfall", mapType = 3, parentMapID = 1415 } })[id]
            end,
        }
        _G.C_EncounterJournal = { GetDungeonEntrancesForMap = function() return {} end }
    end)
    _G.QuartermasterQuestie, _G.QuartermasterEntrances = {}, {}     -- the game's data only here
    -- Classic Era's map ID from AtlasLoot names another place here: not used;
    -- the game's own dungeon map of that name is.
    local getInfo = _G.C_Map.GetMapInfo
    _G.C_Map.GetMapInfo = function(id)
        if id == 1581 then return { name = "Somewhere Else", mapType = 4, parentMapID = 1 } end
        if id == 291 then return { name = "The Deadmines", mapType = 4, parentMapID = 1436 } end
        return getInfo(id)
    end
    _G.C_Map.GetMapLinksForMap = function(zone)
        local at = { GetXY = function() return 0.4, 0.7 end }
        if zone == 1436 then return { { linkedUiMapID = 291, position = at } } end
        return {}
    end
    QM.db.drops[141] = { { instance = "The Deadmines", boss = "Rhahk'Zor" } }
    QM.AtlasLoot.Entries = function() return { { "drop", "Rhahk'Zor", "The Deadmines", 36, 1581 } } end
    local own = QM.Map:For(141)
    assert(own and own[1] == 1436 and own[2] == 0.4, "the game's own Deadmines map, by name")
    _G.C_Map.GetMapInfo = getInfo
    QM.Map.dungeonMaps = nil
    -- The guide found the drop (no IDs); AtlasLoot knows the same drop with its maps.
    QM.db.drops[140] = { { instance = "The Deadmines", boss = "Edwin VanCleef" } }
    QM.AtlasLoot.Entries = function() return { { "drop", "Edwin VanCleef", "The Deadmines", 36, 1581 } } end
    _G.C_Map.GetMapLinksForMap = function(zone)
        local at = { GetXY = function() return 0.42, 0.72 end }
        if zone == 1436 then return { { linkedUiMapID = 1581, position = at } } end
        return {}
    end
    local place = QM.Map:For(140)
    assert(place and place[1] == 1436 and place[2] == 0.42 and not place.zoneOnly, "the map link into the dungeon")
    _G.C_Map.GetMapLinksForMap = function() return {} end
    place = QM.Map:For(140)
    assert(place.zoneOnly == "Westfall", "no link: the zone")
    _G.C_Map, _G.C_EncounterJournal = nil, nil
end

tests["window size: a setting, 110% by default, /qm scale"] = function()
    local QM = boot()
    slash("")
    assert(win().scale == 1.1, tostring(win().scale))
    slash("scale 130")
    assert(win().scale == 1.3 and QM.db.settings.scale == 130)
    slash("scale 500")
    assert(QM.db.settings.scale == 150, "kept within 70-150%")
end

tests["questie: the bundled data file loads, Cruel Barb drops in The Deadmines"] = function()
    local file = assert(loadfile(ADDON_DIR .. "Data/Questie.lua"))
    file()
    local barb = _G.QuartermasterQuestie[5191][1]
    assert(barb[1] == "drop" and barb[2] == "Edwin VanCleef" and barb[3] == "The Deadmines" and barb.entrance == 1)
    assert(_G.QuartermasterEntrances["The Deadmines"][1][1] == barb.map[1])
    _G.QuartermasterQuestie, _G.QuartermasterEntrances = nil, nil
end

tests["questie: sources and places from QuestieDB's Forever data, your side only"] = function()
    local pin
    local QM = boot(nil, function()
        _G.C_Map = { CanSetUserWaypointOnMap = function() return true end, SetUserWaypoint = function(p) pin = p end,
            GetMapInfo = function(id) return ({ [1453] = { name = "Stormwind City" },
                [1436] = { name = "Westfall" }, [1420] = { name = "Tirisfal Glades" } })[id] end }
        _G.UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { m, x, y } end }
    end)
    _G.QuartermasterQuestie = {
        [150] = { { "vendor", "Archibald Kava", nil, nil, map = { 1420, 0.324, 0.657 }, faction = "H" },
                  { "vendor", "Smith Argus", nil, nil, map = { 1453, 0.5, 0.5 }, faction = "A" } },
        [151] = { { "drop", "Edwin VanCleef", "The Deadmines", nil, map = { 1436, 0.425, 0.717 }, entrance = 1 } },
        [153] = { { "quest", "The Defias Brotherhood", "Gryan Stoutmantle", nil, map = { 1436, 0.56, 0.47 },
                    level = 22, faction = "A" },
                  { "quest", "Horde Only", "Somebody", nil, map = { 1420, 0.1, 0.1 }, faction = "H" } },
        [154] = { { "drop", "World drop" } },
        [156] = { { "object", "Battered Chest", nil, nil, map = { 1436, 0.3, 0.3 } } },
    }
    _G.QuartermasterEntrances = { ["The Deadmines"] = { { 1436, 42.5, 71.7 } } }
    -- What it says: the zone from the map, the quest's level, your side only.
    local function texts(id)
        local out = {}
        for _, l in ipairs(QM.Sources:Get(id)) do out[#out + 1] = l.text end
        return table.concat(out, "\n")
    end
    assert(texts(150) == "Vendor: Smith Argus, Stormwind City", texts(150))
    assert(texts(153) == "Quest: The Defias Brotherhood (level 22), from Gryan Stoutmantle, Westfall", texts(153))
    assert(texts(154) == "World drop")
    assert(texts(156) == "Container: Battered Chest, Westfall")
    assert(texts(151) == "Drop: Edwin VanCleef, The Deadmines")
    -- On the map.
    local place = QM.Map:For(150)
    assert(place[1] == 1453 and place[2] == 0.5 and place[4] == "Vendor: Smith Argus, Stormwind City")
    place = QM.Map:For(151)
    assert(place[1] == 1436 and place[2] == 0.425, "inside a dungeon: its entrance")
    assert(place[4] == "Drop: Edwin VanCleef, The Deadmines (dungeon entrance)")
    assert(QM.Map:For(154) == nil, "a world drop has no single place")
    -- A drop known only by its dungeon's name (the Adventure Guide or AtlasLoot): the entrance by name.
    QM.db.drops[152] = { { instance = "Deadmines", boss = "Rhahk'Zor" } }
    place = QM.Map:For(152)
    assert(place[1] == 1436 and place[4] == "Deadmines (entrance)", "matched without 'The'")
    QM.Map:Show(place)
    assert(pin[1] == 1436)
    -- Farm groups by the zone or dungeon.
    assert(QM.Farm:Place(153) == "Westfall" and QM.Farm:Place(154) == "World drops")
    _G.C_Map, _G.UiMapPoint = nil, nil
end

-- Can this character use it? ----------------------------------------------------

tests["usable: class armor and weapon types, the game's answer, and level"] = function()
    local QM = boot(nil, function()
        wow.player.class = "WARRIOR"
        wow.items[160] = { name = "Robust Shortbow", equipLoc = "INVTYPE_RANGED", class = 2, subclass = 2 }
        wow.items[161] = { name = "Apprentice Wand", equipLoc = "INVTYPE_RANGEDRIGHT", class = 2, subclass = 19 }
        wow.items[162] = { name = "Hefty Gun", equipLoc = "INVTYPE_RANGEDRIGHT", class = 2, subclass = 3 }
        wow.items[163] = { name = "Lionheart Helm", equipLoc = "INVTYPE_HEAD", class = 4, subclass = 4,
            reqLevel = 65 }
        _G.C_PlayerInfo = { CanUseItem = function(id) return id ~= 162 and id ~= 161 and id ~= 163 end }
        _G.C_Item.GetItemSubClassInfo = function(_, sub) return ({ [3] = "Guns", [19] = "Wands" })[sub] end
    end)
    assert(QM.Usable:Check(QM.me, 160), "warriors use bows")
    local ok, why = QM.Usable:Check(QM.me, 161)
    assert(not ok and why == "Wands", "warriors can't use wands")
    ok, why = QM.Usable:Check(QM.me, 162)
    assert(not ok and why == "Guns: skill not learned", "the game says not yet")
    assert(QM.Usable:Check(QM.me, 163) and QM.Usable:TooLow(QM.me, 163) == 65, "too low isn't can't-use")
    -- In the window: red, last, and said why.
    slash("")
    wow.click(slotButton(18))
    typeSearch("hefty")
    local rows, seenUnusable = shownRows(), false
    for _, r in ipairs(rows) do
        if r.item.unusable then
            seenUnusable = true
            has(r.sub.text, "Can't use")
        else
            assert(not seenUnusable, "can't-use items go last")
        end
    end
    assert(seenUnusable)
    for id = 160, 163 do wow.items[id] = nil end
    _G.C_PlayerInfo = nil
end

tests["window: the model wears the plan, or what's worn; not for alts"] = function()
    local QM = boot(nil, function() wow.equipped[1] = 102 end)
    QM.Wishlist:Add(QM.me, 101)
    QM.Wishlist:Add(QM.me, 140, nil, true)
    slash("")
    local model = wow.named.QuartermasterModel
    local tried = {}
    local actor = { Dress = function() end, TryOn = function(_, link, hand) tried[#tried + 1] = { link, hand } end }
    model.GetPlayerActor = function() return actor end
    model.dressed = nil
    QM.Window:Refresh()
    assert(#tried == 1 and tried[1][1]:find("item:101", 1, true), "the planned item, not alternatives")
    wow.click(wow.named.QuartermasterPreview)          -- untick: what's equipped
    has(model.caption or win().modelCaption.text, "Equipped")
    assert(#tried == 1, "worn: nothing tried on")
    QM.Window:Refresh()
    assert(#tried == 1, "no re-dressing when nothing changed")
    QM.Window:ShowChar("Huntress-Stormwind")
    QM = relog(QM, { name = "Tank" })
    slash("")
    QM.Window:ShowChar("Huntress-Stormwind")
    assert(not wow.named.QuartermasterModel.shown and not wow.named.QuartermasterPreview.shown,
        "another character: no model")
end

-- WoW Forever consensus: caps, units, conversions, weapon, expertise ------------

tests["targets follow the hit type: spells 4% / 17%, melee and ranged 5% / 8%"] = function()
    local QM = hunterWithHit()
    QM.Hit:SetTarget(QM.me, "boss")
    assert(QM.Hit:TargetFor(QM.me) == 8)
    QM.Hit:SetType(QM.me, "spell")
    assert(QM.Hit:TargetFor(QM.me) == 17)
    QM.Hit:SetTarget(QM.me, "same")
    assert(QM.Hit:TargetFor(QM.me) == 4)
    assert(QM.Hit:TargetText("boss", "spell") == "Raid bosses: 17% (WoW Forever guides)")
    QM.Plans:Active(QM.me).hitTarget = 8       -- saved by an earlier version
    QM.Hit:SetType(QM.me, "ranged")
    assert(QM.Hit:TargetFor(QM.me) == 8)
end

tests["units: items carrying hit and crit as % are detected and swapped as %"] = function()
    local QM = boot(nil, function()
        wow.equipped[9] = 152                    -- worn: 1% hit, 1% crit as item stats
        wow.combat.rating[7] = 10                -- the game: 10 rating = 1.0%
        wow.combat.rating[10] = 10
        wow.combat.other.ranged = 3
        wow.sheet = { primary = { 30, 100, 80, 40, 50 }, ap = 200, rap = 500,
            crit = { melee = 4, ranged = 5, spell = 2 }, spell = 0, heal = 0, armor = 1000 }
    end)
    QM.Wishlist:Add(QM.me, 153)                  -- plan: 3% hit, 2% crit
    local s = QM.Hit:Summary(QM.me)
    assert(s.units == "percent" and s.unitsConfirmed)
    assert(s.planFromRating == 3 and s.plan == 6, "1% swapped for 3%, plus 3% talents")
    assert(QM.db.units.hit == "percent", "remembered for the account")
    local crit = rowByKey(QM.Stats:Rows(QM.me), "sheet:critRanged")
    assert(crit.now == 5 and crit.plan == 6, "crit: +1% as items carry it, not x0.1")
end

tests["units: rating detected when items add up to the game's rating"] = function()
    local QM = boot(nil, function()
        wow.equipped[1] = 140                    -- 10 Hit Rating
        wow.combat.rating[7] = 10
    end)
    local s = QM.Hit:Summary(QM.me)
    assert(s.units == "rating" and s.unitsConfirmed and QM.db.units.hit == "rating")
end

tests["conversions: any primary stat the game converts counts (Careful Aim: Int -> AP)"] = function()
    local QM = hunterWithSheet()
    wow.convert.rap[4] = 1                       -- this hunter's talents: 1 ranged AP per Int
    wow.fire("UNIT_STATS", "player")
    QM.Wishlist:Add(QM.me, 151)                  -- +10 Intellect on the bow
    local rap = rowByKey(QM.Stats:Rows(QM.me), "sheet:rap")
    assert(rap.plan == 504 + 10, tostring(rap.plan))
end

tests["weapon DPS comes first for melee and ranged plans"] = function()
    local QM = hunterWithSheet()
    wow.equipped[18] = 150
    wow.fire("PLAYER_EQUIPMENT_CHANGED", 18)
    QM.Wishlist:Add(QM.me, 151)
    local rows = QM.Stats:Rows(QM.me)
    assert(rows[1].key == "sheet:weaponRanged" and rows[1].now == 30.5 and rows[1].plan == 41.2)
    for _, r in ipairs(rows) do assert(r.key ~= "ITEM_MOD_DAMAGE_PER_SECOND_SHORT", "not listed twice") end
    QM.Hit:SetType(QM.me, "spell")
    assert(rowByKey(QM.Stats:Rows(QM.me), "sheet:weaponRanged") == nil)
end

tests["expertise: melee plans against the 6.5% dodge cap"] = function()
    local QM = boot(nil, function()
        wow.player.class = "WARRIOR"
        wow.combat.expertise = 2
        wow.combat.rating[24] = 0
    end)
    QM.Wishlist:Add(QM.me, 154)                  -- +10 expertise rating -> +1%
    local x = QM.Hit:Expertise(QM.me)
    assert(x.now == 2 and x.plan == 3 and math.abs(x.short - 3.5) < 1e-9)
    slash("")
    wow.click(wow.named.QuartermasterFrameTab3)
    local line = statRow("Expertise")
    assert(line and line.now.text == "2.0%" and line.plan.text == "3.0%")
    assert(line.plan.color[2] < 1, "short of the dodge cap")
    wow.runScript(line, "OnEnter")
    has(table.concat(wow.tip.lines, "\n"), "6.5%")
    QM.Hit:SetType(QM.me, "ranged")
    assert(QM.Hit:Expertise(QM.me) == nil and not statRow("Expertise"))
end

-- Forever specifics -----------------------------------------------------------

tests["relics and wands go in the ranged slot; slot names parse"] = function()
    local QM = boot()
    assert(QM.Wishlist:Add(QM.me, 111) == 18)
    assert(QM.Wishlist:Add(QM.me, 112, nil, true) == 18)
    assert(QM.Slots:Parse("libram") == 18 and QM.Slots:Parse("ranged") == 18 and QM.Slots:Parse("bow") == 18)
    slash("")
    assert(slotItem(18) == 111)
    assert(#QM.Slots.list == 17)
end

tests["characters with the same first name are kept apart by surname"] = function()
    local QM = boot()
    assert(QM.me == "Huntress-Stormwind")
    local c = QM:Char()
    assert(c.name == "Huntress" and c.surname == "Stormwind" and c.realm == "Normal")
    QM.Wishlist:Add(QM.me, 101)
    QM = relog(QM, { surname = "Ironwood", class = "ROGUE" })
    assert(QM.me == "Huntress-Ironwood", QM.me)
    assert(#QM.Wishlist:Get(QM.me, 1) == 0, "not the other Huntress's list")
    assert(QM.Wishlist:Get("Huntress-Stormwind", 1)[1] == 101)
    assert(QM:ShortName("Huntress-Stormwind") == "Huntress Stormwind", "surname shown when first names clash")
    QM = relog(QM, { name = "Tank", surname = "Stone" })
    assert(QM:ShortName("Tank-Stone") == "Tank")
end

tests["mail only within the same ruleset and faction"] = function()
    local QM = boot()
    QM.db.chars["A-One"] = { realm = "Normal", faction = "Alliance", wish = {} }
    QM.db.chars["B-Two"] = { realm = "Normal", faction = "Alliance", wish = {} }
    QM.db.chars["C-Three"] = { realm = "PvP", faction = "Alliance", wish = {} }
    QM.db.chars["D-Four"] = { realm = "Normal", faction = "Horde", wish = {} }
    assert(QM.Alts:Route("A-One", "B-Two") == "mail")
    assert(QM.Alts:Route("A-One", "C-Three") == "Warband bank", "another ruleset")
    assert(QM.Alts:Route("A-One", "D-Four") == "Warband bank", "another faction")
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
