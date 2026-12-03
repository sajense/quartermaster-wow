-- Performance checks for Quartermaster, headless. Run from the repo root:
--   lua addon/tests/perf.lua
-- Builds a big account (12 characters, 3 plans each, full bags and banks)
-- and a full-size item index, then times the paths that run often: item
-- tooltips (every hover), bag scans (every loot), window redraws, search
-- (every keystroke). Budgets are per call, with plenty of headroom: the
-- point is to catch something becoming 10x slower, not to tune.

local realPrint = print
package.path = "addon/tests/?.lua;" .. package.path
local wow = require("wow_mock")

local ADDON_DIR = "addon/Quartermaster/"
local INDEX_SIZE = 20000          -- a little more than the game's equippable items
local CHARS, PLANS = 12, 3

local EQUIP = { "INVTYPE_HEAD", "INVTYPE_NECK", "INVTYPE_SHOULDER", "INVTYPE_CLOAK", "INVTYPE_CHEST",
    "INVTYPE_WRIST", "INVTYPE_HAND", "INVTYPE_WAIST", "INVTYPE_LEGS", "INVTYPE_FEET", "INVTYPE_FINGER",
    "INVTYPE_TRINKET", "INVTYPE_WEAPON", "INVTYPE_SHIELD", "INVTYPE_RANGEDRIGHT" }
local INVTYPE = { 1, 2, 3, 16, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 26 }
local WORDS = { "Helm", "Cloak", "Band", "Gauntlets", "Leggings", "Signet", "Bow", "Mantle", "Girdle", "Boots" }

local items, index = {}, {}
for id = 1, INDEX_SIZE do
    local k = id % #EQUIP + 1
    local name = WORDS[id % #WORDS + 1] .. " of the " .. ({ "Bear", "Eagle", "Monkey", "Tiger", "Wolf" })[id % 5 + 1]
        .. " " .. id
    items[id] = { name = name, equipLoc = EQUIP[k], quality = id % 4 + 1,
        stats = { ITEM_MOD_AGILITY_SHORT = id % 20, ITEM_MOD_STAMINA_SHORT = id % 15,
            ITEM_MOD_HIT_RATING_SHORT = id % 3 },
        setID = (id % 50 == 0) and (id % 7 + 1) or nil }
    index[id] = { name, INVTYPE[k], id % 4 + 1, 40 + id % 30, 40 + id % 20, 0, id % 97 == 0 and 1 or 0 }
end

local function tocFiles()
    local files = {}
    for line in io.lines(ADDON_DIR .. "Quartermaster.toc") do
        if line:match("%.lua%s*$") and not line:match("^#") then
            files[#files + 1] = (line:gsub("%s+$", ""):gsub("\\", "/"))
        end
    end
    return files
end

local function boot(db, player)
    wow.reset()
    wow.items = items
    wow.install(_G)
    for k, v in pairs(player or {}) do wow.player[k] = v end
    -- Full bags (4 x 20) and a full bank, all gear.
    for bag = 0, 4 do
        wow.bags[bag] = {}
        for slot = 1, 16 do
            wow.bags[bag][slot] = { itemID = (bag * 16 + slot) * 37 % INDEX_SIZE + 1, isBound = slot % 2 == 0 }
        end
    end
    for bag = 6, 7 do
        wow.bags[bag] = {}
        for slot = 1, 16 do wow.bags[bag][slot] = { itemID = (bag * 16 + slot) * 53 % INDEX_SIZE + 1 } end
    end
    for slot = 1, 18 do if slot ~= 4 then wow.equipped[slot] = slot * 101 % INDEX_SIZE + 1 end end
    wow.sheet = { primary = { 80, 200, 150, 60, 70 }, ap = 400, rap = 600,
        crit = { melee = 6, ranged = 7, spell = 3 }, spell = 0, heal = 0, armor = 2400 }
    _G.QuartermasterDB = db
    _G.Quartermaster = nil
    local ns = {}
    for _, file in ipairs(tocFiles()) do assert(loadfile(ADDON_DIR .. file))("Quartermaster", ns) end
    _G.QuartermasterItems = index
    wow.fire("ADDON_LOADED", "Quartermaster")
    wow.fire("PLAYER_LOGIN")
    wow.fire("BANKFRAME_OPENED")
    return ns
end

-- Build the account: each character logs in once and fills three plans.
local db
local QM
for c = 1, CHARS do
    QM = boot(db, { name = "Char" .. c, surname = "S" .. c, faction = c % 3 == 0 and "Horde" or "Alliance" })
    db = QM.db
    for p = 1, PLANS do
        if p > 1 then QM.Plans:New(QM.me, "Plan " .. p) end
        for k = 1, #EQUIP do
            for alt = 0, 2 do
                local id = (c * 1000 + p * 100 + k + alt * #EQUIP) % INDEX_SIZE + 1
                id = id - (id - 1) % #EQUIP + (k - 1)   -- keep it the right equip type
                if items[id] then QM.Wishlist:Add(QM.me, id, nil, alt > 0) end
            end
        end
    end
end

local clock = os.clock
local results, failed = {}, 0
local function bench(name, n, budgetMs, fn)
    fn()                                       -- warm up
    local t = clock()
    for i = 1, n do fn(i) end
    local per = (clock() - t) * 1000 / n
    local ok = per <= budgetMs
    if not ok then failed = failed + 1 end
    results[#results + 1] = string.format("%s %-44s %8.3f ms  (budget %g)",
        ok and "ok  " or "SLOW", name, per, budgetMs)
end

-- Something every character wants, and something nobody wants.
local wanted = QM.Plans:List(QM.me)[1].slots[1][1]

bench("tooltip, wanted item", 2000, 0.5, function() QM.Tooltip:Lines(wanted) end)
bench("tooltip, item nobody wants", 2000, 0.5, function(i) QM.Tooltip:Lines(i) end)
bench("bag scan (5 bags)", 200, 2, function() QM.Inventory:ScanBags() end)
bench("equipment scan", 500, 1, function() QM.Inventory:ScanEquipped() end)
bench("wishlist rows (17 slots)", 500, 1, function() QM.Wishlist:Rows(QM.me) end)
bench("progress", 500, 1, function() QM.Wishlist:Progress(QM.me) end)
bench("stats rows (character sheet + plan)", 300, 2, function() QM.Stats:Rows(QM.me) end)
bench("stats rows (item stats only)", 300, 2, function() QM.Stats:ItemRows(QM.me) end)
bench("hit summary", 300, 2, function() QM.Hit:Summary(QM.me) end)
bench("item sets", 300, 2, function() QM.Stats:Sets(QM.me) end)
bench("farm groups", 300, 2, function() QM.Farm:Groups(QM.me) end)
bench("BoE give-away scan", 200, 5, function() QM.Alts:GiveAway(QM.me) end)
bench("search 'band' in 20k items", 20, 40, function() QM.Search:Local("band") end)
bench("search 'band of the eagle', slot filter", 20, 40, function()
    QM.Search:Local("band of the eagle", { slotID = 11, faction = "Alliance" })
end)
-- The same 20k items learned in game instead of bundled (as on Forever today).
bench("item index step (4000 IDs)", 50, 8, function()
    QM.db.index.cursor = 0
    QM.Index:Step()
end)
do
    _G.QuartermasterItems = {}
    for id, e in pairs(index) do
        QM.db.index.items[id] = { e[1], QM.Slots.invTypeToEquipLoc[e[2]], e[3], e[4], e[5] }
        QM.Index.lowered[id] = e[1]:lower()
    end
    bench("search 'band', learned names", 20, 40, function() QM.Search:Local("band") end)
    _G.QuartermasterItems = index
end

QM.Window:SetShown(true)
for tab = 1, 4 do
    QM.Window:SelectTab(tab)
    bench("window redraw, tab " .. QM.Window.TABS[tab], 100, 8, function() QM.Window:Refresh() end)
end

realPrint(string.format("%d characters x %d plans, %d items in the index", CHARS, PLANS, INDEX_SIZE))
for _, line in ipairs(results) do realPrint(line) end
realPrint(string.format("\n%d checks, %d over budget", #results, failed))
if failed > 0 then os.exit(1) end
