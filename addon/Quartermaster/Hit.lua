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

-- Hit caps by attack type, from the WoW Forever guides (Icy Veins, Method,
-- Conquest Capped agree; Blizzard doesn't publish them): spells need 4%
-- against same-level enemies and 17% against raid bosses, melee and ranged
-- 5% and 8%. A plan stores which of the two it aims for ("same" / "boss"),
-- so changing the hit type keeps the right number. The game's own hit cap
-- note is in the tooltip.
Hit.CAPS = {
    spell = { same = 4, boss = 17 },
    melee = { same = 5, boss = 8 },
    ranged = { same = 5, boss = 8 },
}
Hit.TARGETS = {
    { id = nil, text = "No target" },
    { id = "same", text = "Same-level enemies" },
    { id = "boss", text = "Raid bosses" },
}

-- Menu text for a target, with the number for this hit type.
function Hit:TargetText(id, hitType)
    for _, t in ipairs(self.TARGETS) do
        if t.id == id then
            if not id then return t.text end
            return string.format("%s: %d%% (WoW Forever guides)", t.text, self.CAPS[hitType][id])
        end
    end
    return "?"
end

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

-- The plan's target: its id ("same" / "boss") and the % for the plan's
-- hit type. Plans saved with a number (before targets followed the type)
-- are read as the nearest of the two.
function Hit:TargetFor(key)
    local plan = QM.Plans:Active(key, true)
    local id = plan and plan.hitTarget
    if type(id) == "number" then id = id >= 8 and "boss" or "same" end
    if id ~= "same" and id ~= "boss" then return nil, nil end
    return self.CAPS[self:TypeFor(key)][id], id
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
    -- Expertise: the sheet shows GetExpertise() (main hand) as a %
    -- (Camelot/PaperDollFrameStats.lua); the rating part is CR_EXPERTISE.
    local expertise = plain(select(2, pcall(GetExpertise)))
    if expertise then
        local index = _G.CR_EXPERTISE or 24
        local okR, rating = pcall(GetCombatRating, index)
        local okB, fromRating = pcall(GetCombatRatingBonus, index)
        rating, fromRating = plain(okR and rating) or 0, plain(okB and fromRating) or 0
        snap.expertise = { total = expertise, rating = rating, fromRating = fromRating,
            other = expertise - fromRating }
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
    local units, sure = QM.Stats:Units("hit", nowItems, s.rating, s.fromRating)
    local planRating, planFromRating
    if units == "percent" then
        -- Items carry hit as a %: swap the items' % directly.
        planFromRating = math.max(0, s.fromRating - nowItems + planItems)
    else
        planRating = math.max(0, s.rating - nowItems + planItems)
        planFromRating = ratingToPercent(s, t.cr(), planRating)
    end
    -- "Include talents, race and buffs" off: hit from gear only.
    local other = QM.Stats:IncludeTalents() and s.other or 0
    local out = {
        type = hitType, label = other == 0 and not QM.Stats:IncludeTalents() and (t.label .. " from gear") or t.label,
        now = s.fromRating + other, fromRating = s.fromRating, other = other, rating = s.rating,
        planRating = planRating, planFromRating = planFromRating,
        plan = planFromRating and (planFromRating + other) or nil,
        target = (self:TargetFor(key)), level = snap.level, at = snap.at, gearOnly = not QM.Stats:IncludeTalents(),
        units = units, unitsConfirmed = sure,
    }
    if out.target and out.plan then
        local gap = out.target - out.plan
        if gap > 0.05 then out.short = gap else out.over = -gap end
    end
    return out
end

local function pct(v) return v and string.format("%.1f%%", v) or "?" end
Hit.Percent = pct

-- Expertise caps against raid bosses, from the WoW Forever guides (Icy
-- Veins' Protection Warrior page and others): 6.5% removes the boss's
-- dodge, which is all that matters attacking from behind; tanks in front
-- also face parry, removed at 14%.
Hit.EXPERTISE = { dodge = 6.5, parry = 14 }

local function itemStat(link, match)
    if not link then return 0 end
    local ok, stats = pcall(C_Item.GetItemStats, link)
    if not ok or type(stats) ~= "table" then return 0 end
    local total = 0
    for k, v in pairs(stats) do
        if type(k) == "string" and type(v) == "number" and k:upper():find(match, 1, true) then total = total + v end
    end
    return total
end

-- Expertise now and with the plan (melee plans), or nil if not measured.
-- { now, fromRating, other, plan, short, dodge, parry }
function Hit:Expertise(key)
    local c = QM.db.chars[key]
    local e = c and c.hit and c.hit.expertise
    if not e or self:TypeFor(key) ~= "melee" then return nil end
    local nowItems, planItems = 0, 0
    for _, slot in pairs(QM.Stats:Layout(key)) do
        nowItems = nowItems + itemStat(slot.now, "EXPERTISE")
        planItems = planItems + itemStat(slot.plan, "EXPERTISE")
    end
    local units = QM.Stats:Units("expertise", nowItems, e.rating, e.fromRating)
    local planFrom
    if units == "percent" then
        planFrom = math.max(0, e.fromRating - nowItems + planItems)
    else
        local rating = math.max(0, e.rating - nowItems + planItems)
        planFrom = ratingToPercent({ rating = e.rating, fromRating = e.fromRating }, _G.CR_EXPERTISE or 24, rating)
    end
    local other = QM.Stats:IncludeTalents() and e.other or 0
    local out = { now = e.fromRating + other, fromRating = e.fromRating, other = other,
        plan = planFrom and (planFrom + other) or nil, dodge = self.EXPERTISE.dodge, parry = self.EXPERTISE.parry }
    if out.plan and out.plan < out.dodge - 0.05 then out.short = out.dodge - out.plan end
    return out
end

function Hit:ExpertiseLine(key)
    local x = self:Expertise(key)
    if not x then return nil end
    local line = string.format("Expertise %s now, %s with this plan", pct(x.now), pct(x.plan))
    if x.short then
        line = line .. string.format(" · |cffff8040%s short of %s (dodge)|r", pct(x.short), pct(x.dodge))
    else
        line = line .. string.format(" · |cff20ff20dodge cap %s reached|r", pct(x.dodge))
    end
    return line, x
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
