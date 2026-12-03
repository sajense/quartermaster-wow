-- Quartermaster: hit chance, now and with the plan, talents included.
--
-- Hit is the stat most plans fill first: up to a target, then other stats.
-- Talents, race and buffs give hit too, so item stats alone don't tell you
-- where you stand. Instead of guessing per class, this reads what the game
-- itself shows, the way Forever's character sheet computes it
-- (Blizzard_UIPanels_Game/Camelot/PaperDollFrameStats.lua):
--
--   hit = GetCombatRatingBonus(CR_HIT_x)   from Hit Rating (gear)
--       + Get<x>HitModifier()              everything else: talents, race,
--                                          buffs, "Equip:" hit effects
--
-- for melee, ranged and spell hit. That's measured on each character out of
-- combat (stats can be secret otherwise, see C_Secrets.ShouldUnitStatsBeSecret)
-- and saved, so alts show their last measurement.
--
-- With the plan, only the Hit Rating on items changes: the measured rating,
-- minus the Hit Rating of the items worn, plus that of the plan's items,
-- converted to % by the game (GetCombatRatingBonusForCombatRatingValue).
-- The rest ("talents & other") stays as measured. Each plan says which hit
-- matters (melee, ranged, spell) and, optionally, a target to reach.

local _, QM = ...
local Hit = QM:RegisterModule("Hit", {})

-- Rating indices, as Forever's PaperDollFrame.lua defines them.
local TYPES = {
    melee = { cr = function() return CR_HIT_MELEE or 6 end, modifier = function() return GetHitModifier() end,
        label = "Melee hit" },
    ranged = { cr = function() return CR_HIT_RANGED or 7 end, modifier = function() return GetRangedHitModifier() end,
        label = "Ranged hit" },
    spell = { cr = function() return CR_HIT_SPELL or 8 end, modifier = function() return GetSpellHitModifier() end,
        label = "Spell hit" },
}
Hit.TYPES = TYPES
Hit.ORDER = { "melee", "ranged", "spell" }

-- Targets offered in the menu. The numbers come from player guides
-- (Forever: 5% against same-level enemies, 8% against raid bosses), not
-- from Blizzard, so the menu says so; the game's own hit cap note is in
-- the tooltip.
Hit.TARGETS = {
    { value = nil, text = "No target" },
    { value = 5, text = "5% (same-level enemies, per guides)" },
    { value = 8, text = "8% (raid bosses, per guides)" },
}

-- Which hit a class usually needs; a plan can change it.
local DEFAULT_TYPE = { HUNTER = "ranged", MAGE = "spell", PRIEST = "spell", WARLOCK = "spell" }

function Hit:DefaultType(key)
    local c = QM.db.chars[key]
    return DEFAULT_TYPE[c and c.class or ""] or "melee"
end

function Hit:TypeFor(key)
    local plan = QM.Plans:Active(key, true)
    return plan and plan.hitType or self:DefaultType(key)
end

function Hit:TargetFor(key)
    local plan = QM.Plans:Active(key, true)
    return plan and plan.hitTarget or nil
end

function Hit:SetType(key, hitType)
    if not TYPES[hitType] then return end
    QM.Plans:Active(key).hitType = hitType
    QM:Fire("WISHLIST_CHANGED", key)
end

function Hit:SetTarget(key, target)
    QM.Plans:Active(key).hitTarget = target
    QM:Fire("WISHLIST_CHANGED", key)
end

-- A number we may use, or nil if the game hid it (secret) or didn't give one.
local function plain(v)
    if v == nil then return nil end
    if issecretvalue and issecretvalue(v) then return nil end
    if type(v) ~= "number" then return nil end
    return v
end

local function statsHidden()
    if InCombatLockdown() then return true end
    return C_Secrets and C_Secrets.ShouldUnitStatsBeSecret and C_Secrets.ShouldUnitStatsBeSecret() or false
end

-- Read the logged-in character's hit. Returns true if it was measured.
function Hit:Measure()
    if not QM.me or statsHidden() then return false end
    local snap = {}
    for name, t in pairs(TYPES) do
        local cr = t.cr()
        local okR, rating = pcall(GetCombatRating, cr)
        local okB, fromRating = pcall(GetCombatRatingBonus, cr)
        local okM, other = pcall(t.modifier)
        rating, fromRating, other = plain(okR and rating), plain(okB and fromRating), plain(okM and other)
        if other == nil then return false end      -- hidden: keep the last measurement
        snap[name] = { rating = rating or 0, fromRating = fromRating or 0, other = other }
    end
    snap.level = UnitLevel("player")
    snap.at = GetServerTime()
    QM:Char().hit = snap
    QM:Fire("STATS_CHANGED", QM.me)
    return true
end

-- Hit Rating an item carries for one hit type. The item stat names for
-- hit come from the game's global strings (ITEM_MOD_..._SHORT), which
-- aren't in Blizzard's published source, so this matches by name: any
-- hit stat that isn't crit, avoidance or "taken"; a melee/ranged/spell
-- specific one counts only for that type, a plain one for all.
local function isHitKey(k)
    return k:find("HIT", 1, true) and not k:find("CRIT", 1, true)
        and not k:find("TAKEN", 1, true) and not k:find("AVOID", 1, true)
end

function Hit:ItemRating(link, hitType)
    if not link then return 0 end
    local ok, stats = pcall(C_Item.GetItemStats, link)
    if not ok or type(stats) ~= "table" then return 0 end
    local total = 0
    for k, v in pairs(stats) do
        local K = type(k) == "string" and k:upper() or ""
        if type(v) == "number" and isHitKey(K) then
            local melee, ranged, spell = K:find("MELEE", 1, true), K:find("RANGED", 1, true), K:find("SPELL", 1, true)
            if not (melee or ranged or spell) or (melee and hitType == "melee")
                or (ranged and hitType == "ranged") or (spell and hitType == "spell") then
                total = total + v
            end
        end
    end
    return total
end

-- Rating -> % the way the game converts it (depends on level). Falls back
-- to the measured ratio; nil if neither is known.
local function ratingToPercent(snapType, cr, rating)
    if rating == 0 then return 0 end
    local ok, pct = pcall(GetCombatRatingBonusForCombatRatingValue, cr, rating)
    pct = ok and plain(pct) or nil
    if pct then return pct end
    if snapType.rating > 0 then return snapType.fromRating / snapType.rating * rating end
    return nil
end

-- Everything the Stats tab shows about hit for a character's active plan,
-- or nil if this character's hit was never measured.
-- { type, label, now, fromRating, other, rating, plan, planFromRating,
--   planRating, target, short, over, level, at }
function Hit:Summary(key)
    local c = QM.db.chars[key]
    local snap = c and c.hit
    local hitType = self:TypeFor(key)
    local s = snap and snap[hitType]
    if not s then return nil end
    local t = TYPES[hitType]
    local nowItems, planItems = 0, 0
    for _, slot in pairs(QM.Stats:Layout(key)) do
        nowItems = nowItems + self:ItemRating(slot.now, hitType)
        planItems = planItems + self:ItemRating(slot.plan, hitType)
    end
    local planRating = math.max(0, s.rating - nowItems + planItems)
    local planFromRating = ratingToPercent(s, t.cr(), planRating)
    -- "Include talents, race and buffs" off: hit from gear only.
    local other = QM.Stats:IncludeTalents() and s.other or 0
    local out = {
        type = hitType, label = other == 0 and not QM.Stats:IncludeTalents() and (t.label .. " from gear") or t.label,
        now = s.fromRating + other, fromRating = s.fromRating, other = other, rating = s.rating,
        planRating = planRating, planFromRating = planFromRating,
        plan = planFromRating and (planFromRating + other) or nil,
        target = self:TargetFor(key), level = snap.level, at = snap.at, gearOnly = not QM.Stats:IncludeTalents(),
    }
    if out.target and out.plan then
        local gap = out.target - out.plan
        if gap > 0.05 then out.short = gap else out.over = -gap end
    end
    return out
end

-- Blizzard's own hit cap note for a class, as the character sheet shows it.
function Hit:CapNote(key)
    local c = QM.db.chars[key]
    local class = c and c.class or ""
    local text = _G["CR_" .. class .. "_HIT_CAP_TOOLTIP"] or _G.CR_DEFAULT_HIT_CAP_TOOLTIP
    if type(text) ~= "string" then return nil end
    local ok, note = pcall(string.format, text, (c and c.level) or 60)
    return ok and note or nil
end

local function pct(v) return v and string.format("%.1f%%", v) or "?" end
Hit.Percent = pct

-- One line for the window and /qm stats.
function Hit:Line(key)
    local s = self:Summary(key)
    if not s then
        return "Hit: not measured yet; log in on " .. QM:ShortName(key) .. " once (out of combat)", nil
    end
    local line = string.format("%s %s now, %s with this plan", s.label, pct(s.now), pct(s.plan))
    if s.short then
        line = line .. string.format(" · |cffff8040%s short of %s|r", pct(s.short), pct(s.target))
    elseif s.over then
        line = line .. string.format(" · |cff20ff20target %s reached|r", pct(s.target))
    end
    return line, s
end

function Hit:OnLogin()
    self:Measure()
    local function again() self:Measure() end
    QM:On("COMBAT_RATING_UPDATE", again)
    QM:On("CHARACTER_POINTS_CHANGED", again)
    QM:On("PLAYER_EQUIPMENT_CHANGED", again)
    QM:On("PLAYER_REGEN_ENABLED", again)
end
