-- Quartermaster: what a plan does to your stats.
--
-- "Now" adds up the stats of what the character wears. "Plan" is the same
-- character wearing the plan's BiS item in every slot that has one, and
-- its current gear in the rest. Class-neutral: plain totals of the stats
-- items carry (Forever's unified Hit, Expertise, Agility, healing, ...),
-- labelled with the game's own names. Each plan picks the stats it cares
-- about (focus); those come first.
--
-- Not counted (the game doesn't expose them as item stats): set bonuses
-- (listed separately), on-use and on-hit effects, situational bonuses
-- ("against Undead", "in Westfall"), enchants.

local _, QM = ...
local Stats = QM:RegisterModule("Stats", {})

local function itemStats(link)
    if not link then return {} end
    local ok, s = pcall(C_Item.GetItemStats, link)
    return ok and type(s) == "table" and s or {}
end

-- A link for a planned item. The character's own copy first (worn in that
-- slot, worn elsewhere, in bags or bank): its link carries the random
-- suffix ("of the Tiger") and its stats, which the plain item doesn't.
function Stats:LinkFor(itemID, key, slotID)
    local c = key and QM.db.chars[key]
    if c then
        local links = c.links or {}
        local function idOf(link) return link and tonumber(link:match("item:(%d+)")) end
        if slotID and idOf(links[slotID]) == itemID then return links[slotID] end
        for _, link in pairs(links) do
            if idOf(link) == itemID then return link end
        end
        for _, where in ipairs({ c.bags, c.bank }) do
            local h = where and where[itemID]
            if h and h.link then return h.link end
        end
    end
    local _, link = C_Item.GetItemInfo(itemID)
    return link or ("item:" .. itemID)
end

-- What each slot holds now and in the plan: { [slotID] = { now, plan } } (links).
function Stats:Layout(key)
    local c = QM.db.chars[key]
    local out = {}
    for _, s in ipairs(QM.Slots.list) do
        local now = c and c.links and c.links[s.id]
        local bis = QM.Wishlist:Get(key, s.id)[1]
        out[s.id] = { now = now, plan = bis and self:LinkFor(bis, key, s.id) or now }
    end
    -- A two-hander in the plan's main hand leaves the off hand empty.
    local mh = QM.Wishlist:Get(key, 16)[1]
    if mh and not QM.Wishlist:Get(key, 17)[1] then
        local _, _, _, equipLoc = C_Item.GetItemInfoInstant(mh)
        if equipLoc == "INVTYPE_2HWEAPON" then out[17].plan = nil end
    end
    return out
end

local function add(total, link)
    for k, v in pairs(itemStats(link)) do
        if type(v) == "number" then total[k] = (total[k] or 0) + v end
    end
end

-- Item stats of the gear worn now and of the plan, enchants included
-- (worn ones now; planned ones, or else the worn ones, in the plan).
function Stats:Totals(key)
    local now, plan = {}, {}
    for _, slot in pairs(self:Layout(key)) do
        add(now, slot.now)
        add(plan, slot.plan)
    end
    local enchNow, enchPlan = QM.Enchants:Totals(key)
    for k, v in pairs(enchNow) do now[k] = (now[k] or 0) + v end
    for k, v in pairs(enchPlan) do plan[k] = (plan[k] or 0) + v end
    return now, plan
end

-- The game's name for a stat, starting with a capital ("damage per
-- second" -> "Damage per second").
local function label(key)
    local text = _G[key]
    if type(text) ~= "string" then
        text = key:gsub("^ITEM_MOD_", ""):gsub("_SHORT$", ""):gsub("_", " "):lower()
    end
    return (text:gsub("^%l", string.upper))
end
Stats.Label = label

local function round(v) return math.floor(v * 10 + 0.5) / 10 end

-- Item stats only: { { key, label, now, plan, delta, focus }, ... }, focus
-- stats first, then biggest change, then by name.
function Stats:ItemRows(key)
    local now, plan = self:Totals(key)
    local focus = QM.Plans:Focus(key)
    local keys = {}
    for k in pairs(now) do keys[k] = true end
    for k in pairs(plan) do keys[k] = true end
    for k in pairs(focus) do keys[k] = true end
    local rows = {}
    for k in pairs(keys) do
        local n, p = round(now[k] or 0), round(plan[k] or 0)
        rows[#rows + 1] = { key = k, label = label(k), now = n, plan = p, delta = round(p - n),
            focus = focus[k] and true or false }
    end
    table.sort(rows, function(a, b)
        if a.focus ~= b.focus then return a.focus end
        local da, db = math.abs(a.delta), math.abs(b.delta)
        if da ~= db then return da > db end
        return a.label < b.label
    end)
    return rows
end

-- Do items carry hit (crit, expertise) as rating or as a percentage? The
-- WoW Forever guides say gear shows them as % in 0.1 steps; the client
-- keeps ratings (GetCombatRating). Instead of assuming, compare what the
-- worn items add up to with the game's own numbers: equal to the rating
-- means rating, equal to the % from rating means percent. Remembered for
-- the account once any character shows it; "rating" until then.
-- Returns the units and whether they were confirmed.
function Stats:Units(kind, nowItems, rating, fromRating)
    local units = QM.db.units
    if nowItems and nowItems > 0 then
        if rating and math.abs(nowItems - rating) < 0.51 then
            units[kind] = "rating"
        elseif fromRating and math.abs(nowItems - fromRating) < 0.051 then
            units[kind] = "percent"
        end
    end
    return units[kind] or "rating", units[kind] ~= nil
end

-- Should the Stats tab show the character sheet (talents, race and buffs
-- included)? The "Include talents, race and buffs" setting, on by default.
function Stats:IncludeTalents()
    return QM.db.settings.includeTalents ~= false
end

-- The Stats tab's rows and where they come from:
--   "sheet"      character sheet values, talents included (Sheet.lua)
--   "items"      item stats only (setting off)
--   "unmeasured" setting on, but this character's sheet was never read
function Stats:Rows(key)
    if not self:IncludeTalents() then return self:ItemRows(key), "items" end
    local rows = QM.Sheet:Rows(key)
    if not rows then return self:ItemRows(key), "unmeasured" end
    local focus = QM.Plans:Focus(key)
    for i, r in ipairs(rows) do
        r.now, r.plan = round(r.now), round(r.plan)
        r.delta = round(r.plan - r.now)
        r.focus = focus[r.key] and true or false
        r.order = i
    end
    -- Focus stats first; otherwise the character sheet's order.
    table.sort(rows, function(a, b)
        if a.focus ~= b.focus then return a.focus end
        return a.order < b.order
    end)
    return rows, "sheet"
end

-- Item sets in the plan and on the character:
-- { { setID, name, plan = n, now = n }, ... }, most pieces planned first.
function Stats:Sets(key)
    local sets, order = {}, {}
    local function count(link, field)
        if not link then return end
        local setID = select(16, C_Item.GetItemInfo(link))
        if not setID or setID == 0 then return end
        local s = sets[setID]
        if not s then
            local ok, name = pcall(C_Item.GetItemSetInfo, setID)
            s = { setID = setID, name = ok and name or ("Set " .. setID), plan = 0, now = 0 }
            sets[setID] = s
            order[#order + 1] = s
        end
        s[field] = s[field] + 1
    end
    for _, slot in pairs(self:Layout(key)) do
        count(slot.now, "now")
        count(slot.plan, "plan")
    end
    table.sort(order, function(a, b)
        if a.plan ~= b.plan then return a.plan > b.plan end
        return a.name < b.name
    end)
    return order
end

-- The set an item belongs to, if any: setID, name.
function Stats:SetOf(itemID)
    local setID = select(16, C_Item.GetItemInfo(itemID))
    if not setID or setID == 0 then return nil end
    local ok, name = pcall(C_Item.GetItemSetInfo, setID)
    return setID, ok and name or nil
end

-- "12" / "-3" / "+4.5"
function Stats:Format(v, signed)
    local s = v % 1 == 0 and string.format("%d", v) or string.format("%.1f", v)
    if signed and v > 0 then s = "+" .. s end
    return s
end
