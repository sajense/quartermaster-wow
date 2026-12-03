-- Quartermaster: the character sheet's numbers, talents included.
--
-- Hit.lua does this for hit; this does it for the rest of the sheet. All
-- of it reads the game the way Forever's character sheet does
-- (Blizzard_UIPanels_Game/Camelot/PaperDollFrame*.lua):
--
--   primary stats      UnitStat("player", i) -> effectiveStat
--   attack power       UnitAttackPower / UnitRangedAttackPower (base + buffs)
--   crit               GetCritChance / GetRangedCritChance / GetSpellCritChance
--   spell damage       highest GetSpellBonusDamage(school) over schools 2-7
--   healing            GetSpellBonusHealing
--   armor              UnitArmor -> effective
--
-- These totals include talents, race and buffs. For the plan, the gear
-- change is added on top, converted with the game's own functions:
-- Agility/Strength -> attack power (GetAttackPowerForStat,
-- GetRangedAttackPowerForStat), Agility -> crit (GetCritChanceFromStat),
-- Intellect -> spell crit (GetSpellCritChanceFromStat), crit rating -> %
-- (GetCombatRatingBonusForCombatRatingValue). Those rates are measured
-- with the sheet and saved, so alts can be planned from any character.
--
-- Not covered: talents that raise a stat by a percentage are in "now" but
-- aren't applied to the gear change, and effects the game doesn't add to
-- the sheet (procs, set bonuses, situational bonuses).
--
-- The "Include talents, race and buffs" setting turns this off; the Stats
-- tab then adds up item stats only.

local _, QM = ...
local Sheet = QM:RegisterModule("Sheet", {})

-- Stat indices (UnitStat) and rating indices, as Forever's UI uses them.
local STR, AGI, STA, INT, SPI = 1, 2, 3, 4, 5
local function cr(name, fallback) return _G[name] or fallback end
local ARMOR_PER_AGILITY = 2    -- Camelot/PaperDollFrameStats.lua

local function plain(v)
    if v == nil or type(v) ~= "number" then return nil end
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

local function call(fn, ...)
    if not fn then return nil end
    local ok, a, b, c, d = pcall(fn, ...)
    if not ok then return nil end
    return a, b, c, d
end

local function hidden()
    if InCombatLockdown() then return true end
    return C_Secrets and C_Secrets.ShouldUnitStatsBeSecret and C_Secrets.ShouldUnitStatsBeSecret() or false
end

-- Per-point rate of a converter, measured over 100 points.
local function rate(fn, stat, scale)
    local v = plain(call(fn, stat, 100))
    return v and v * (scale or 1) / 100 or 0
end

local function ratingRate(index)
    local v = plain(call(GetCombatRatingBonusForCombatRatingValue, index, 100))
    return v and v / 100 or 0
end

-- Read the logged-in character's sheet. True if it was measured.
function Sheet:Measure()
    if not QM.me or hidden() then return false end
    local s = { primary = {} }
    for i = STR, SPI do
        local _, effective = call(UnitStat, "player", i)
        effective = plain(effective)
        if effective == nil then return false end
        s.primary[i] = effective
    end
    local base, pos, neg = call(UnitAttackPower, "player")
    s.ap = (plain(base) or 0) + (plain(pos) or 0) + (plain(neg) or 0)
    base, pos, neg = call(UnitRangedAttackPower, "player")
    s.rap = (plain(base) or 0) + (plain(pos) or 0) + (plain(neg) or 0)
    s.crit = {
        melee = plain(call(GetCritChance)) or 0,
        ranged = plain(call(GetRangedCritChance)) or 0,
        spell = plain(call(GetSpellCritChance)) or 0,
    }
    local spell
    for school = 2, (_G.MAX_SPELL_SCHOOLS or 7) do
        local v = plain(call(GetSpellBonusDamage, school))
        if v and (not spell or v > spell) then spell = v end
    end
    s.spellDamage = spell or 0
    s.healing = plain(call(GetSpellBonusHealing)) or 0
    local _, armor = call(UnitArmor, "player")
    s.armor = plain(armor) or 0
    s.rates = {
        apPerStr = rate(GetAttackPowerForStat, STR), apPerAgi = rate(GetAttackPowerForStat, AGI),
        rapPerStr = rate(GetRangedAttackPowerForStat, STR), rapPerAgi = rate(GetRangedAttackPowerForStat, AGI),
        critPerAgi = rate(GetCritChanceFromStat, AGI, 100),
        spellCritPerInt = rate(GetSpellCritChanceFromStat, INT, 100),
        critPerRating = {
            melee = ratingRate(cr("CR_CRIT_MELEE", 9)),
            ranged = ratingRate(cr("CR_CRIT_RANGED", 10)),
            spell = ratingRate(cr("CR_CRIT_SPELL", 11)),
        },
    }
    s.level = UnitLevel("player")
    s.at = GetServerTime()
    QM:Char().sheet = s
    QM:Fire("STATS_CHANGED", QM.me)
    return true
end

-- What an item stat adds to the sheet. Item stat names come from the
-- game's global strings (ITEM_MOD_..._SHORT), which aren't in Blizzard's
-- published source, so they're matched by name. Returns a field of the
-- gear change, or nil for stats the sheet doesn't show (they stay as item
-- stats).
local function sheetField(key)
    local K = key:upper()
    local function has(s) return K:find(s, 1, true) ~= nil end
    if has("CRIT") then
        if has("SPELL") then return "critSpell" end
        if has("RANGED") then return "critRanged" end
        if has("MELEE") then return "critMelee" end
        return "critAll"
    end
    if has("HIT") then return "hit" end               -- Hit.lua
    if has("ATTACK_POWER") then return has("RANGED") and "rap" or "ap" end
    if has("STRENGTH") then return "str" end
    if has("AGILITY") then return "agi" end
    if has("STAMINA") then return "sta" end
    if has("INTELLECT") then return "int" end
    if has("SPIRIT") then return "spi" end
    if has("HEAL") then return "healing" end
    if has("SPELL_DAMAGE") or has("SPELL_POWER") or has("DAMAGE_DONE") then return "spellDamage" end
    if has("ARMOR") or K == "RESISTANCE0_NAME" then return "armor" end
    return nil
end
Sheet.Field = sheetField

-- Gear change of the plan, per sheet field, plus item stats the sheet
-- doesn't cover: change[field], others[statKey] = { now, plan }.
function Sheet:GearChange(key)
    local change, others = {}, {}
    local function add(link, sign)
        if not link then return end
        local ok, stats = pcall(C_Item.GetItemStats, link)
        if not ok or type(stats) ~= "table" then return end
        for k, v in pairs(stats) do
            if type(k) == "string" and type(v) == "number" then
                local field = sheetField(k)
                if field then
                    change[field] = (change[field] or 0) + sign * v
                else
                    local o = others[k] or { now = 0, plan = 0 }
                    others[k] = o
                    if sign < 0 then o.now = o.now + v else o.plan = o.plan + v end
                end
            end
        end
    end
    for _, slot in pairs(QM.Stats:Layout(key)) do
        add(slot.now, -1)
        add(slot.plan, 1)
    end
    return change, others
end

local LABELS = {
    str = "Strength", agi = "Agility", sta = "Stamina", int = "Intellect", spi = "Spirit",
    ap = "Attack Power", rap = "Ranged Attack Power", spellDamage = "Spell Damage", healing = "Healing",
    critMelee = "Crit chance", critRanged = "Ranged crit chance", critSpell = "Spell crit chance",
    armor = "Armor",
}
Sheet.LABELS = LABELS

-- Sheet rows for a character's active plan, or nil if never measured:
-- { { key, label, now, plan, delta, percent, focus }, ... } in character
-- sheet order, the attack/crit rows for the plan's hit type (Hit.lua):
-- melee, ranged or spell. Plus the item stats the sheet doesn't show.
function Sheet:Rows(key)
    local c = QM.db.chars[key]
    local s = c and c.sheet
    if not s then return nil end
    local d, others = self:GearChange(key)
    local r = s.rates or {}
    local cpr = r.critPerRating or {}
    local function g(f) return d[f] or 0 end
    local rows = {}
    local function row(id, now, plan, percent)
        if now == 0 and plan == 0 then return end
        rows[#rows + 1] = { key = "sheet:" .. id, label = LABELS[id], now = now, plan = plan, percent = percent }
    end
    local p = s.primary
    row("str", p[STR], p[STR] + g("str"))
    row("agi", p[AGI], p[AGI] + g("agi"))
    row("sta", p[STA], p[STA] + g("sta"))
    row("int", p[INT], p[INT] + g("int"))
    row("spi", p[SPI], p[SPI] + g("spi"))
    local hitType = QM.Hit:TypeFor(key)
    if hitType == "melee" then
        row("ap", s.ap, s.ap + g("ap") + g("str") * (r.apPerStr or 0) + g("agi") * (r.apPerAgi or 0))
        row("critMelee", s.crit.melee, s.crit.melee + (g("critMelee") + g("critAll")) * (cpr.melee or 0)
            + g("agi") * (r.critPerAgi or 0), true)
    elseif hitType == "ranged" then
        row("rap", s.rap, s.rap + g("rap") + g("ap") + g("str") * (r.rapPerStr or 0) + g("agi") * (r.rapPerAgi or 0))
        row("critRanged", s.crit.ranged, s.crit.ranged + (g("critRanged") + g("critAll")) * (cpr.ranged or 0)
            + g("agi") * (r.critPerAgi or 0), true)
    else
        row("spellDamage", s.spellDamage, s.spellDamage + g("spellDamage"))
        row("healing", s.healing, s.healing + g("healing"))
        row("critSpell", s.crit.spell, s.crit.spell + (g("critSpell") + g("critAll")) * (cpr.spell or 0)
            + g("int") * (r.spellCritPerInt or 0), true)
    end
    row("armor", s.armor, s.armor + g("armor") + g("agi") * ARMOR_PER_AGILITY)
    for k, o in pairs(others) do
        rows[#rows + 1] = { key = k, label = QM.Stats.Label(k), now = o.now, plan = o.plan, item = true }
    end
    return rows
end

function Sheet:OnLogin()
    self:Measure()
    local function again() self:Measure() end
    QM:On("COMBAT_RATING_UPDATE", again)
    QM:On("CHARACTER_POINTS_CHANGED", again)
    QM:On("PLAYER_EQUIPMENT_CHANGED", again)
    QM:On("PLAYER_REGEN_ENABLED", again)
    QM:On("UNIT_STATS", function(_, unit) if unit == "player" then again() end end)
end
