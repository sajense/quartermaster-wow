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
local STR, SPI = 1, 5          -- Strength .. Spirit (UnitStat indices 1-5)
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
    -- What one point of each primary stat is worth, for every stat: talents
    -- can turn any of them into attack power or crit (Careful Aim gives
    -- Marksmanship hunters attack power from Intellect, per the WoW Forever
    -- guides), so nothing is assumed about which stat converts.
    s.rates = { ap = {}, rap = {}, crit = {}, spellCrit = {}, critPerRating = {} }
    for i = STR, SPI do
        s.rates.ap[i] = rate(GetAttackPowerForStat, i)
        s.rates.rap[i] = rate(GetRangedAttackPowerForStat, i)
        s.rates.crit[i] = rate(GetCritChanceFromStat, i, 100)
        s.rates.spellCrit[i] = rate(GetSpellCritChanceFromStat, i, 100)
    end
    s.critRating, s.critFromRating = {}, {}
    for kind, index in pairs({ melee = cr("CR_CRIT_MELEE", 9), ranged = cr("CR_CRIT_RANGED", 10),
        spell = cr("CR_CRIT_SPELL", 11) }) do
        s.rates.critPerRating[kind] = ratingRate(index)
        s.critRating[kind] = plain(call(GetCombatRating, index)) or 0
        s.critFromRating[kind] = plain(call(GetCombatRatingBonus, index)) or 0
    end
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
    if has("EXPERTISE") then return "expertise" end   -- Hit.lua
    if has("DAMAGE_PER_SECOND") or K:find("_DPS", 1, true) then return "dps" end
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
-- doesn't cover: change[field], others[statKey] = { now, plan }, and what
-- the worn items add up to per field (worn[field]).
function Sheet:GearChange(key)
    local change, others, worn = {}, {}, {}
    local function add(link, sign)
        if not link then return end
        local ok, stats = pcall(C_Item.GetItemStats, link)
        if not ok or type(stats) ~= "table" then return end
        for k, v in pairs(stats) do
            if type(k) == "string" and type(v) == "number" then
                local field = sheetField(k)
                if field then
                    change[field] = (change[field] or 0) + sign * v
                    if sign < 0 then worn[field] = (worn[field] or 0) + v end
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
    -- Planned enchants replace the worn ones.
    local enchNow, enchPlan = QM.Enchants:Totals(key)
    local function addStats(stats, sign)
        for k, v in pairs(stats) do
            local field = sheetField(k)
            if field then change[field] = (change[field] or 0) + sign * v end
        end
    end
    addStats(enchNow, -1)
    addStats(enchPlan, 1)
    return change, others, worn
end

-- Weapon damage per second of the weapon in a slot (item stat), or 0.
function Sheet:WeaponDPS(link)
    if not link then return 0 end
    local ok, stats = pcall(C_Item.GetItemStats, link)
    if not ok or type(stats) ~= "table" then return 0 end
    for k, v in pairs(stats) do
        if type(k) == "string" and type(v) == "number" and sheetField(k) == "dps" then return v end
    end
    return 0
end

local LABELS = {
    str = "Strength", agi = "Agility", sta = "Stamina", int = "Intellect", spi = "Spirit",
    ap = "Attack Power", rap = "Ranged Attack Power", spellDamage = "Spell Damage", healing = "Healing",
    critMelee = "Crit chance", critRanged = "Ranged crit chance", critSpell = "Spell crit chance",
    armor = "Armor", weaponMelee = "Weapon DPS (main hand)", weaponRanged = "Weapon DPS (ranged)",
}
Sheet.LABELS = LABELS

-- Sheet rows for a character's active plan, or nil if never measured:
-- { { key, label, now, plan, percent, weapon }, ... } in character sheet
-- order, the attack/crit rows for the plan's hit type (Hit.lua): melee,
-- ranged or spell. For melee and ranged the weapon comes first: the WoW
-- Forever guides agree weapon damage is the top stat for physical damage.
-- Then the item stats the sheet doesn't show.
local FIELDS = { "str", "agi", "sta", "int", "spi" }

function Sheet:Rows(key)
    local c = QM.db.chars[key]
    local s = c and c.sheet
    if not s then return nil end
    local d, others, worn = self:GearChange(key)
    local r = s.rates or {}
    local function g(f) return d[f] or 0 end
    -- What the primary stat change converts to, by the game's own rates.
    local function converted(rates)
        local total = 0
        for i, f in ipairs(FIELDS) do total = total + g(f) * ((rates or {})[i] or 0) end
        return total
    end
    -- Crit from items: rating or %, whichever the items carry (Stats:Units).
    local function critChange(kind, field)
        local change = g(field) + g("critAll")
        local now = (worn[field] or 0) + (worn.critAll or 0)
        local units = QM.Stats:Units("crit", now, (s.critRating or {})[kind], (s.critFromRating or {})[kind])
        if units == "percent" then return change end
        return change * ((r.critPerRating or {})[kind] or 0)
    end
    local rows = {}
    local function row(id, now, plan, extra)
        if now == 0 and plan == 0 then return end
        local out = { key = "sheet:" .. id, label = LABELS[id], now = now, plan = plan }
        for k, v in pairs(extra or {}) do out[k] = v end
        rows[#rows + 1] = out
    end
    local hitType = QM.Hit:TypeFor(key)
    local layout = QM.Stats:Layout(key)
    if hitType == "ranged" then
        row("weaponRanged", self:WeaponDPS(layout[18].now), self:WeaponDPS(layout[18].plan), { weapon = true })
    elseif hitType == "melee" then
        row("weaponMelee", self:WeaponDPS(layout[16].now), self:WeaponDPS(layout[16].plan), { weapon = true })
    end
    local p = s.primary
    for i, f in ipairs(FIELDS) do row(f, p[i], p[i] + g(f)) end
    if hitType == "melee" then
        row("ap", s.ap, s.ap + g("ap") + converted(r.ap))
        row("critMelee", s.crit.melee, s.crit.melee + critChange("melee", "critMelee") + converted(r.crit),
            { percent = true })
    elseif hitType == "ranged" then
        row("rap", s.rap, s.rap + g("rap") + g("ap") + converted(r.rap))
        row("critRanged", s.crit.ranged, s.crit.ranged + critChange("ranged", "critRanged") + converted(r.crit),
            { percent = true })
    else
        row("spellDamage", s.spellDamage, s.spellDamage + g("spellDamage"))
        row("healing", s.healing, s.healing + g("healing"))
        row("critSpell", s.crit.spell, s.crit.spell + critChange("spell", "critSpell") + converted(r.spellCrit),
            { percent = true })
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
