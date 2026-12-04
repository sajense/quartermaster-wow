-- Quartermaster: gear plans.
--
-- A plan is one set of gear you are working towards: "Pre-raid", "Tank",
-- "Leveling 50-60". Each character has one or more; one is active, and
-- that is the one the window, progress and stats show. Every plan of every
-- character counts for tooltips and for passing BoE gear between
-- characters.
--
-- plan = {
--     name  = "Pre-raid",
--     slots = { [slotID] = { itemID, ... } },  -- first is the BiS, then alternatives
--     notes = { [slotID] = "Enchant: +7 Agility" },
--     focus = { [statKey] = true },            -- stats this plan cares about
--     hitType = "ranged", hitTarget = "boss",  -- see Hit.lua (nil: class default / none)
-- }

local _, QM = ...
local Plans = QM:RegisterModule("Plans", {})

-- A character's first plan is named after it ("Agas"); more plans get a
-- number ("Agas 2"). Plans named before that keep their names.
local DEFAULT_NAME = "Plan"

local function newPlan(name)
    return { name = name or DEFAULT_NAME, slots = {}, notes = {}, focus = {} }
end
Plans.newPlan = newPlan

-- The plan list of a record, made (and moved over from 0.1's single
-- wishlist) on first use.
local function plansOf(c, key)
    local first = key and QM:ShortName(key) or nil
    if not c.plans then
        c.plans = { newPlan(first) }
        if c.wish then c.plans[1].slots = c.wish end
    end
    c.wish = nil
    if #c.plans == 0 then c.plans[1] = newPlan(first) end
    c.plans[1].name = c.plans[1].name or first
    for _, p in ipairs(c.plans) do
        p.slots, p.notes, p.focus = p.slots or {}, p.notes or {}, p.focus or {}
    end
    if not c.activePlan or not c.plans[c.activePlan] then c.activePlan = 1 end
    return c.plans
end

-- All plans of a character ({} for one never seen).
function Plans:List(key)
    local c = QM.db.chars[key]
    if not c then return {} end
    return plansOf(c, key)
end

function Plans:ActiveIndex(key)
    local c = QM.db.chars[key]
    if not c then return 1 end
    plansOf(c, key)
    return c.activePlan
end

-- The active plan. Creates the character's record unless noCreate.
function Plans:Active(key, noCreate)
    local c = QM.db.chars[key]
    if not c then
        if noCreate then return nil end
        c = QM:Char(key)
    end
    return plansOf(c, key)[c.activePlan]
end

function Plans:Slots(key)
    return self:Active(key).slots
end

local function changed(key) QM:Fire("WISHLIST_CHANGED", key) end

function Plans:SetActive(key, index)
    local c = QM:Char(key)
    if plansOf(c, key)[index] then
        c.activePlan = index
        changed(key)
    end
end

-- A name not used by another plan of this character: "Name", "Name 2", ...
local function uniqueName(plans, name)
    local taken = {}
    for _, p in ipairs(plans) do taken[p.name] = true end
    if not taken[name] then return name end
    local n = 2
    while taken[name .. " " .. n] do n = n + 1 end
    return name .. " " .. n
end

local function copyTable(t)
    local out = {}
    for k, v in pairs(t) do out[k] = type(v) == "table" and copyTable(v) or v end
    return out
end

-- New plan, made active. from = "empty", "equipped" (BiS = what you wear
-- now, a starting point to change) or "copy" (of the active plan).
function Plans:New(key, name, from)
    local c = QM:Char(key)
    local plans = plansOf(c, key)
    local plan
    if from == "copy" then
        local active = plans[c.activePlan]
        plan = copyTable(active)
        name = name or active.name
    else
        plan = newPlan()
    end
    plan.name = uniqueName(plans, name or QM:ShortName(key))
    if from == "equipped" then
        for _, s in ipairs(QM.Slots.list) do
            local id = c.equipped and c.equipped[s.id]
            if id then plan.slots[s.id] = { id } end
        end
    end
    plans[#plans + 1] = plan
    c.activePlan = #plans
    changed(key)
    return #plans, plan
end

function Plans:Rename(key, index, name)
    local plans = plansOf(QM:Char(key), key)
    name = name and name:match("^%s*(.-)%s*$")
    if not plans[index] or not name or name == "" then return false end
    if plans[index].name == name then return true end
    local others = {}
    for i, p in ipairs(plans) do if i ~= index then others[#others + 1] = p end end
    plans[index].name = uniqueName(others, name)
    changed(key)
    return true
end

-- Delete a plan; a character always keeps one.
function Plans:Delete(key, index)
    local c = QM:Char(key)
    local plans = plansOf(c, key)
    if not plans[index] then return false end
    table.remove(plans, index)
    if #plans == 0 then plans[1] = newPlan(QM:ShortName(key)) end
    if c.activePlan >= index then c.activePlan = math.max(1, c.activePlan - 1) end
    changed(key)
    return true
end

-- Note for a slot of the active plan (enchant, reminders).
function Plans:Note(key, slotID)
    local p = self:Active(key, true)
    return p and p.notes[slotID] or nil
end

function Plans:SetNote(key, slotID, text)
    local p = self:Active(key)
    if text and text:match("%S") then p.notes[slotID] = text else p.notes[slotID] = nil end
    changed(key)
end

function Plans:Focus(key)
    local p = self:Active(key, true)
    return p and p.focus or {}
end

function Plans:ToggleFocus(key, statKey)
    local focus = self:Active(key).focus
    focus[statKey] = not focus[statKey] or nil
    changed(key)
end
