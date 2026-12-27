local addon = BigBiSList
local rating = {}
addon.ForeverGearRating = rating

local VERSION = "forever-stat-ranks-1"
local SLOT_BY_LOCATION = {
    INVTYPE_HEAD = "Head", INVTYPE_NECK = "Neck", INVTYPE_SHOULDER = "Shoulder", INVTYPE_CLOAK = "Back",
    INVTYPE_CHEST = "Chest", INVTYPE_ROBE = "Chest", INVTYPE_WRIST = "Wrist", INVTYPE_HAND = "Hands",
    INVTYPE_WAIST = "Waist", INVTYPE_LEGS = "Legs", INVTYPE_FEET = "Feet", INVTYPE_FINGER = "Ring",
    INVTYPE_TRINKET = "Trinket", INVTYPE_WEAPON = "One Hand", INVTYPE_WEAPONMAINHAND = "Main Hand",
    INVTYPE_WEAPONOFFHAND = "Off Hand", INVTYPE_SHIELD = "Off Hand", INVTYPE_HOLDABLE = "Off Hand",
    INVTYPE_2HWEAPON = "Two Hand", INVTYPE_RANGED = "Ranged", INVTYPE_RANGEDRIGHT = "Ranged", INVTYPE_THROWN = "Ranged",
    INVTYPE_RELIC = "Relic", INVTYPE_QUIVER = "Quiver",
}
local ARMOR_TYPES = { [1] = "Cloth", [2] = "Leather", [3] = "Mail", [4] = "Plate", [6] = "Shield" }
local ARMOR_SLOTS = { Head = true, Shoulder = true, Chest = true, Wrist = true,
    Hands = true, Waist = true, Legs = true, Feet = true }
local WEAPON_TYPES = {
    [0] = "Axe", [1] = "Axe", [2] = "Bow", [3] = "Gun", [4] = "Mace", [5] = "Mace", [6] = "Polearm",
    [7] = "Sword", [8] = "Sword", [10] = "Staff", [13] = "Fist Weapon", [15] = "Dagger", [16] = "Thrown",
    [18] = "Crossbow", [19] = "Wand",
}
local RELIC_TYPES = { [7] = "Libram", [8] = "Idol", [9] = "Totem" }
local RELIC_SLOTS = { Libram = true, Idol = true, Totem = true, Relic = true }
local SHIELD_CLASSES = { Paladin = true, Shaman = true, Warrior = true }
local RANGED_WEAPONS = { Bow = true, Crossbow = true, Gun = true, Thrown = true }
local RANGED_BAG_KEYS = {"Quiver1", "Quiver2", "Quiver3", "Quiver4"}
local STATS = {
    ITEM_MOD_STRENGTH_SHORT = "strength", ITEM_MOD_AGILITY_SHORT = "agility", ITEM_MOD_STAMINA_SHORT = "stamina",
    ITEM_MOD_INTELLECT_SHORT = "intellect", ITEM_MOD_SPIRIT_SHORT = "spirit", ITEM_MOD_ATTACK_POWER_SHORT = "attack_power",
    ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "ranged_attack_power", ITEM_MOD_SPELL_POWER_SHORT = "spell_power",
    ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "spell_damage", ITEM_MOD_SPELL_HEALING_DONE_SHORT = "healing_power",
    ITEM_MOD_MANA_REGENERATION_SHORT = "mp5", ITEM_MOD_POWER_REGEN0_SHORT = "mp5", ITEM_MOD_HEALTH_REGEN_SHORT = "hp5",
    ITEM_MOD_ARMOR_SHORT = "armor", RESISTANCE0_NAME = "armor", ITEM_MOD_BLOCK_VALUE_SHORT = "block_value",
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "defense", ITEM_MOD_DAMAGE_PER_SECOND_SHORT = "dps",
    ITEM_MOD_HIT_RATING_SHORT = "hit_rating", ITEM_MOD_CRIT_RATING_SHORT = "crit_rating",
    ITEM_MOD_HASTE_RATING_SHORT = "haste_rating", ITEM_MOD_EXPERTISE_RATING_SHORT = "expertise_rating",
    ITEM_MOD_DODGE_RATING_SHORT = "dodge_rating", ITEM_MOD_PARRY_RATING_SHORT = "parry_rating",
    ITEM_MOD_BLOCK_RATING_SHORT = "block_rating",
    ITEM_MOD_HIT_MELEE_RATING_SHORT = "melee_hit_rating", ITEM_MOD_HIT_RANGED_RATING_SHORT = "ranged_hit_rating",
    ITEM_MOD_HIT_SPELL_RATING_SHORT = "spell_hit_rating", ITEM_MOD_CRIT_SPELL_RATING_SHORT = "spell_crit_rating",
    ITEM_MOD_CRIT_MELEE_RATING_SHORT = "melee_crit_rating", ITEM_MOD_CRIT_RANGED_RATING_SHORT = "ranged_crit_rating",
    ITEM_MOD_ARCANE_DAMAGE_DONE_SHORT = "arcane_damage", ITEM_MOD_FIRE_DAMAGE_DONE_SHORT = "fire_damage",
    ITEM_MOD_FROST_DAMAGE_DONE_SHORT = "frost_damage", ITEM_MOD_HOLY_DAMAGE_DONE_SHORT = "holy_damage",
    ITEM_MOD_NATURE_DAMAGE_DONE_SHORT = "nature_damage", ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT = "shadow_damage",
    RESISTANCE2_NAME = "fire_resistance", RESISTANCE3_NAME = "nature_resistance", RESISTANCE4_NAME = "frost_resistance",
    RESISTANCE5_NAME = "shadow_resistance", RESISTANCE6_NAME = "arcane_resistance",
}
local STATUS_LABELS = {
    loading = "Waiting for item stats", unavailable = "Stats unavailable", utility = "Utility", effect = "Effect only",
    incompatible = "No rank for this spec", blocked = "No legal swap",
}
local OWNED_ORDER = { equipped = 3, bag = 2, bank = 1 }
local DEFENSIVE_STATS = {
    stamina = true, armor = true, defense = true, block_value = true, block_percent = true,
    dodge = true, dodge_percent = true, parry = true, parry_percent = true, hp5 = true,
    arcane_resistance = true, fire_resistance = true, frost_resistance = true,
    nature_resistance = true, shadow_resistance = true,
}
local RANK_TIERS = {
    { minimum = 97, quality = 5, label = "Top tier" },
    { minimum = 85, quality = 4, label = "Near best" },
    { minimum = 70, quality = 3, label = "Strong" },
    { minimum = 50, quality = 2, label = "Solid" },
    { minimum = 25, quality = 1, label = "Modest" },
    { minimum = -math.huge, quality = 0, label = "Low" },
}

local function readable(value)
    return not addon.IsReadableValue or addon.IsReadableValue(value)
end

local function finite(value)
    return readable(value) and type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function checked(ok, ...)
    if ok then return ... end
end

local function call(api, ...)
    if type(api) == "function" then return checked(pcall(api, ...)) end
end

local function contains(values, wanted)
    for _, value in ipairs(values or {}) do
        if value == wanted then return true end
    end
    return false
end

local function itemSlot(location, class)
    if finite(class) and class == 11 then return "Quiver" end
    return readable(location) and SLOT_BY_LOCATION[location]
end

local scoringBagSlots
local function scoringSlots(gear)
    if not (gear.Quiver or gear.Quiver1 or gear.Quiver2 or gear.Quiver3 or gear.Quiver4) then
        return addon:GetEquipmentSlotDefinitions()
    end
    if not scoringBagSlots then
        scoringBagSlots = {unpack(addon:GetEquipmentSlotDefinitions(true))}
        for _, key in ipairs(RANGED_BAG_KEYS) do
            scoringBagSlots[#scoringBagSlots + 1] = {key = key, inventorySlotId = key}
        end
    end
    return scoringBagSlots
end

local function permitted(values, wanted)
    return not values or #values == 0 or contains(values, wanted)
end

local function copy(values)
    local result = {}
    for key, value in pairs(values or {}) do result[key] = value end
    return result
end

local function sameValues(left, right)
    for key, value in pairs(left or {}) do if not right or right[key] ~= value then return false end end
    for key in pairs(right or {}) do if not left or left[key] == nil then return false end end
    return true
end

local function model()
    local data = BigBiSListData and BigBiSListData.stat_rank
    return data and data.version == VERSION and data or nil
end

-- The client still receives the variant's full payload. Only the enchant and
-- socket fields are zeroed for base gear comparisons.
local function parseItemLink(link)
    local first, last, payload = link:find("item:([%d:%-]+)")
    if not payload then return end
    -- Common unrolled links have no sockets, random roll or bonus IDs.
    -- Source hints still go through current catalog resolution on every lookup.
    local plain, enchant, context, tail = payload:match("^([1-9]%d*):(%d*):::::::(%d*:%d*)(:.*)$")
    if plain and #plain < 10 then
        local source, modifier = tail:match("^::(%d*)::1:28:(%d+):*$")
        if not source then source = tail:match("^::(%d*):*$") end
        if source and #source < 10 and (not modifier or #modifier < 10 and tonumber(modifier) > 0) then
            local hint = tonumber(source) or 0
            local key = plain
            if hint ~= 0 or modifier then
                key = key .. ":0:0:" .. hint
                if modifier then key = key .. ":0:1:28:" .. tonumber(modifier) end
            end
            return {
                id = tonumber(plain), key = key, modifiers = {plain, enchant, "", "", "", ""}, exactRoll = false,
                sourceOnly = key ~= plain and (hint == 0 or hint == 1 or hint == 11 or hint == 14),
                statLink = link:sub(1, first - 1) .. "item:" .. plain .. ":0:0:0:0:0:::" .. context .. tail .. link:sub(last + 1),
            }
        end
    end
    local fields = {}
    for value in (payload .. ":"):gmatch("([^:]*):") do fields[#fields + 1] = value end
    local id = tonumber(fields[1])
    if not id then return end
    local modFields = { fields[1], fields[2], fields[3], fields[4], fields[5], fields[6] }
    for index = 2, math.min(6, #fields) do fields[index] = "0" end
    local suffix = tonumber(fields[7]) or 0
    local suffixParameter = suffix < 0 and (tonumber(fields[8]) or 0) or 0
    local bonusCount = tonumber(fields[13]) or 0
    if bonusCount < 0 or (bonusCount > 0 and #fields < 13 + bonusCount) then return nil end
    for index = 14, 13 + bonusCount do
        if (tonumber(fields[index]) or 0) <= 0 then return nil end
    end
    local extended = {}
    for index = 11, #fields do extended[#extended + 1] = tostring(tonumber(fields[index]) or 0) end
    while extended[#extended] == "0" do table.remove(extended) end
    local key = tostring(id)
    if suffix ~= 0 then key = key .. ":" .. suffix end
    if #extended > 0 or suffixParameter ~= 0 then
        key = key .. ":" .. suffixParameter .. ":" .. table.concat(extended, ":")
    end
    -- Source and roll hints are structural. Their meaning still depends on
    -- the current catalog and its native observations.
    local sourceContext = tonumber(fields[12]) or 0
    local sourceModifier = (tonumber(fields[14]) or 0) == 1 and tonumber(fields[15]) == 28 and (tonumber(fields[16]) or 0) > 0
    local sourceOnly = #extended > 0 and suffix == 0 and bonusCount == 0 and (tonumber(fields[11]) or 0) == 0
        and (sourceContext == 0 or sourceContext == 1 or sourceContext == 11 or sourceContext == 14)
        and (#extended <= 2 or (sourceModifier and #extended <= 6))
    local simple
    if suffix == 0 and bonusCount == 1 and (tonumber(fields[11]) or 0) == 0 then
        local modifiers = tonumber(fields[15]) or 0
        if modifiers == 0 or (modifiers == 1 and tonumber(fields[16]) == 28) then
            local lastField = modifiers == 0 and 15 or 17
            local plain = true
            for index = lastField + 1, #fields do
                if (tonumber(fields[index]) or 0) ~= 0 then plain = false; break end
            end
            if plain then simple = tostring(id) .. ":0:0:0:1:" .. fields[14] end
        end
    end
    return {
        id = id, key = key, modifiers = modFields, exactRoll = suffix ~= 0 or bonusCount > 0,
        sourceOnly = sourceOnly, simple = simple,
        statLink = link:sub(1, first - 1) .. "item:" .. table.concat(fields, ":") .. link:sub(last + 1),
    }
end

function rating:NormalizeLink(id, link)
    if not readable(link) or type(link) ~= "string" then return nil end
    local memo = self.itemLinkParts
    local parsed = memo and memo.links[link]
    if not parsed then
        parsed = parseItemLink(link)
        if not parsed then return nil end
        if not memo or memo.count >= 512 then
            memo = {links = {}, count = 0}
            self.itemLinkParts = memo
        end
        memo.links[link], memo.count = parsed, memo.count + 1
    end
    if parsed.id ~= id then return nil end
    local key = parsed.key
    if parsed.sourceOnly and not self:GetPublishedFacts(key) then
        local base = self:GetPublishedFacts(tostring(id))
        if base and not base.has_random_stats then key = base.key end
    end
    if parsed.simple and parsed.simple ~= key then
        local published = self:GetPublishedFacts(parsed.simple)
        if published and published.stats and not published.stats_unavailable then key = parsed.simple end
    end
    return key, parsed.statLink, {unpack(parsed.modifiers, 1, 6)}, parsed.exactRoll
end

local function exactLinkKey(self, id, link)
    local variant, _, fields = self:NormalizeLink(id, link)
    if not variant then return nil end
    local parsed = self.itemLinkParts and self.itemLinkParts.links[link]
    if parsed and parsed.copyVariant == variant then return parsed.copyKey end
    local parts = {}
    for value in (variant .. ":"):gmatch("([^:]*):") do parts[#parts + 1] = tonumber(value) or 0 end
    for index = 2, 6 do parts[#parts + 1] = tonumber(fields[index]) or 0 end
    local key = table.concat(parts, ":")
    if parsed then parsed.copyVariant, parsed.copyKey = variant, key end
    return key
end

function rating:SameExactItemLink(id, first, second)
    if not (id and readable(first) and type(first) == "string" and readable(second) and type(second) == "string") then
        return false
    end
    if first == second then return true end
    local key = exactLinkKey(self, id, first)
    return key ~= nil and key == exactLinkKey(self, id, second)
end

function rating:GetOwnedCopyKey(id, link)
    return link and (exactLinkKey(self, id, link) or link)
end

function rating:IsPotentialGear(id, link)
    local data = model()
    if data and data.items[tostring(id)] then return true end
    local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    local _, _, _, location, _, class = call(instant, link or id)
    return not readable(location) or type(location) ~= "string" or itemSlot(location, class) ~= nil
end

function rating:GetGearSnapshotKey(owned)
    if owned.gearSnapshotKey then return owned.gearSnapshotKey end
    local checkpoint = self:GetWorkCheckpoint()
    local equipment = {}
    local function fingerprint(entry, location)
        local id, link = entry.item_id, entry.item_link
        return table.concat({ location or "", id, exactLinkKey(self, id, link) or link or "", entry.guid or "" }, "\031")
    end
    for slot, entry in pairs(owned.equippedSlots or {}) do equipment[#equipment + 1] = fingerprint(entry, slot) end
    for slot in pairs(owned.unreadableEquipmentSlots or {}) do equipment[#equipment + 1] = slot .. "\031?" end
    table.sort(equipment)
    local parts = { tostring(owned.equippedTwoHand), tostring(owned.bagsIncomplete), table.concat(equipment, "\030") }
    if owned.gearReference then parts[#parts + 1] = "reference/" .. owned.gearReference.spec end
    if owned.rangedContainerSignature and owned.rangedContainerSignature ~= "" then
        parts[#parts + 1] = owned.rangedContainerSignature
    end
    if owned.temporaryWeaponSignature and owned.temporaryWeaponSignature ~= "" then
        parts[#parts + 1] = owned.temporaryWeaponSignature
    end
    for _, entry in ipairs(owned.gearCopies or {}) do
        if checkpoint then checkpoint() end
        if not entry.item_link or self:IsPotentialGear(entry.item_id, entry.item_link) then
            parts[#parts + 1] = fingerprint(entry, entry.state .. ":" .. (entry.sourceId or ""))
        end
    end
    owned.gearSnapshotKey = table.concat(parts, "\030")
    return owned.gearSnapshotKey
end

-- Use the active dispatcher clock even in an inner shared calculation.
-- Only the waiting owner can yield the dispatcher or advance a pending phase.
local function checkSharedStep(reserve)
    local job = rating.work
    if rating.sharedComparisonThread and job and job.comparisonPhase == "score"
        and job.sharedCheck and job.sharedCheck == job.checkpoint
        and job.sharedCheck(reserve, checkSharedStep) then return end
    return coroutine.yield(reserve)
end

function rating:GetWorkCheckpoint()
    -- UI commits run inside protected callbacks on Lua 5.1. All yielding data
    -- preparation must finish outside that C boundary.
    if addon.UI and (addon.UI.refreshInProgress or addon.UI.guidePainting) then return end
    if self.sharedLoadoutThread and coroutine.running() == self.sharedLoadoutThread then return checkSharedStep end
    if self.sharedComparisonThread and coroutine.running() == self.sharedComparisonThread then return checkSharedStep end
    if self.work and coroutine.running() == self.work.thread then return self.work.checkpoint end
    if self.guideWorker and coroutine.running() == self.guideWorker then return self.guideCheckpoint end
    if self.opportunityWorker and coroutine.running() == self.opportunityWorker then return self.opportunityCheckpoint end
    return addon.AcquisitionHighlights and addon.AcquisitionHighlights:GetCheckpoint()
end

local function finishWork(job, state, result)
    if job.finished then return end
    job.finished = true
    if state == "completed" and job.onReady then
        local ok, failure = pcall(job.onReady, result)
        if not ok then state, result = "failed", failure end
    end
    job.state, job.cancelled = state, state == "cancelled" or state == "failed"
    if state == "failed" then job.error = result end
    if job.onFinished then
        local ok, failure = pcall(job.onFinished, job)
        if not ok then job.state, job.cancelled, job.error = "failed", true, failure end
    end
    if addon.UI and addon.UI.CountPerformance then addon.UI:CountPerformance("work_" .. job.state) end
    if job.error and geterrorhandler then pcall(geterrorhandler(), job.error) end
    if job.owner then
        local history = rating.recentWork or {}
        if #history == 24 then table.remove(history, 1) end
        history[#history + 1] = rating:DescribeWork(job)
        rating.recentWork = history
    end
end

local function workCurrent(job)
    if job.finished then return false end
    if job.cancelled then finishWork(job, "cancelled"); return false end
    local ok, current = pcall(job.isCurrent)
    if not ok then finishWork(job, "failed", current); return false end
    if not current then
        job.endReason = "inputs changed or consumer closed"
        finishWork(job, "cancelled")
        return false
    end
    return true
end

local function runWorkSlice(self, job, start, frameBudget, badgeBudget, backgroundBudget, extendedComparison)
    if not workCurrent(job) then return end
    job.state = "running"
    job.slices = (job.slices or 0) + 1
    job.started, job.steps = start, 0
    local spent = start and self:GetFrameSpent()
    if start then
        local remaining = math.max(0, frameBudget - spent)
        job.frameDeadline = start + math.min(remaining, backgroundBudget or remaining)
        job.deadline = (job.restoringView or extendedComparison) and job.frameDeadline
            or math.min(start + 0.5, job.frameDeadline)
        if badgeBudget then
            local deadline = start + math.max(0, badgeBudget - spent)
            job.frameDeadline, job.deadline = math.max(job.frameDeadline, deadline), math.max(job.deadline, deadline)
        end
    end
    self.work, job.extendedComparison = job, extendedComparison
    local phase = job.comparisonPhase
    local phaseStart = start and extendedComparison and phase and debugprofilestop()
    local timing = self.comparisonFrame
    if phaseStart then
        job.comparisonCallbackMs = 0
        job.comparisonOrdinaryBefore = spent - timing.score - timing.save
    end
    local ok, result = coroutine.resume(job.thread, job.checkpoint)
    if phaseStart then
        -- Reentrant host callbacks count against ordinary time on the same frame.
        local callbacks = job.comparisonCallbackMs
        local comparisonMs = math.max(0, debugprofilestop() - phaseStart - callbacks)
        timing[phase] = timing[phase] + comparisonMs
        timing.callbacks = timing.callbacks + callbacks
        job.comparisonCallbackMs, job.comparisonOrdinaryBefore = nil, nil
    end
    job.extendedComparison = nil
    self.work = nil
    if start then
        local duration = debugprofilestop() - start
        job.cpuMs = (job.cpuMs or 0) + duration
        job.maxSliceMs = math.max(job.maxSliceMs or 0, duration)
    end
    if addon.UI and addon.UI.CountPerformance then addon.UI:CountPerformance("workSlices") end
    if not ok then
        finishWork(job, "failed", result)
    elseif coroutine.status(job.thread) == "dead" then
        if workCurrent(job) then finishWork(job, "completed", result) end
    elseif workCurrent(job) then
        local now = GetTime and GetTime()
        if job.progress ~= job.lastProgress or not job.progressAt then
            job.lastProgress, job.progressAt = job.progress, now
        elseif job.nextReserveMs then
            job.progressAt = now
        elseif now and now - job.progressAt >= 5 then
            job.endReason = "no useful progress"
            finishWork(job, "failed", "Preparation stopped making progress")
            return
        end
        job.state = "queued"
        return true
    end
end

-- One active dispatcher; timers only handle external retries and debounce.
function rating:GetFrameBudget()
    if InCombatLockdown and InCombatLockdown() then return 0.5 end
    return addon.UI and addon.UI:IsWindowRequested() and 2 or 0.5
end

function rating:GetFrameSpent()
    local ui = addon.UI
    local stats = ui and ui.performanceStats
    local spent = stats and stats.timingFrame == (GetTime and GetTime()) and stats.frameTime or 0
    local start = ui and ui.addonTimingStarted or self.dispatchStarted
    return spent + (start and debugprofilestop() - start or 0)
end

function rating:HasFrameBudget()
    return self:GetFrameSpent() < self:GetFrameBudget()
end

function rating:NotePlayerInput()
    self.comparisonInputAt = GetTime and GetTime()
end

local function comparisonAllowance(self, frame, elapsed, previous, combat, viewportPending, ordinary, spent)
    if combat or not frame or not debugprofilestop then
        self.comparisonSteadyFrames = 0
        return
    end
    local pointerX, pointerY = call(GetCursorPosition)
    local knownPointer = finite(pointerX) and finite(pointerY)
    if knownPointer then
        if self.comparisonPointerX and (pointerX ~= self.comparisonPointerX or pointerY ~= self.comparisonPointerY) then
            self.comparisonInputAt = frame
        end
        self.comparisonPointerX, self.comparisonPointerY = pointerX, pointerY
    end
    local timing = self.comparisonFrame
    local prior = timing and (timing.whole or timing.actual)
    if prior and (prior > timing.allowance or prior - timing.score - timing.save > timing.ordinary) then
        self.comparisonSteadyFrames = 0
    end
    local steady = knownPointer and elapsed and elapsed > 0 and elapsed <= .040
        and previous and elapsed <= previous * 1.25
    self.comparisonSteadyFrames = steady and math.min(3, (self.comparisonSteadyFrames or 0) + 1) or 0
    local inputAt = math.max(self.inputAt or -math.huge, self.comparisonInputAt or -math.huge)
    if not (self.comparisonSteadyFrames == 3 and not viewportPending
        and spent < ordinary - .08 and frame - inputAt >= .15) then return end
    local down = call(IsMouseButtonDown)
    if not readable(down) or down ~= false then return end
    local cap = math.min(4, math.min(previous, elapsed) * 320)
    if cap > ordinary then return cap end
end

function rating:DispatchWork(elapsed)
    local started = debugprofilestop and debugprofilestop()
    local frame = GetTime and GetTime()
    if self.dispatchedFrame == frame then return end
    self.dispatchedFrame = frame
    local beforeDispatch = self:GetFrameSpent()
    self.dispatchStarted, self.dispatching = started, true
    -- Checkpoints cannot interrupt a Lua call. Leave time for the queue walk,
    -- coroutine bookkeeping, and publication after the final checkpoint.
    local ordinaryCap = self:GetFrameBudget()
    local frameBudget, spent = ordinaryCap - .08, beforeDispatch
    local highlights = addon.AcquisitionHighlights
    local combat = InCombatLockdown and InCombatLockdown()
    local ui = addon.UI
    local viewportPending = ui and ui:IsWindowRequested() and not ui.hasRenderedContent
    local comparisonCap = comparisonAllowance(self, frame, elapsed, self.frameCadence, combat,
        viewportPending, ordinaryCap, beforeDispatch)
    local timing = self.comparisonFrame or {}
    self.comparisonFrame = timing
    timing.frame, timing.ordinary, timing.allowance, timing.eligible = frame, ordinaryCap, ordinaryCap, comparisonCap
    timing.before, timing.whole = beforeDispatch, nil
    timing.callbacks = 0
    timing.score, timing.save = 0, 0
    local slow = elapsed and self.frameCadence and elapsed > math.max(.022, self.frameCadence * 1.6)
    self.slowFrame = slow and frame or nil
    if elapsed and elapsed > 0 then
        local sample = math.min(.05, elapsed)
        self.frameCadence = (self.frameCadence or sample) * .85 + sample * .15
    end
    local spare = not combat and not slow and (not self.inputAt or not frame or frame - self.inputAt > .05)
    local badgeBudget = highlights and highlights:HasVisibleBindings() and not combat
        and math.min(frameBudget, highlights.visibleBudgetMs)
    local mayStart = beforeDispatch < frameBudget
    local mayStartBadge = badgeBudget and spent < badgeBudget
    -- Give time-sensitive visible decisions a share of a healthy frame.
    local badgeCeiling = badgeBudget and spare and frameBudget
    local queue, resumes, backgroundSpent = self.workQueue, 0, 0
    local restoreBudget = not combat and ui and ui:IsWindowRequested() and not ui.hasRenderedContent and frameBudget
    local function visibleRestore(job)
        return restoreBudget and not ui.hasRenderedContent and job.restoringView and (job.viewportBuild
            or job.workspaceTarget and (job.workspaceTarget.tab == "By Slot" or job.workspaceTarget.tab == "Gear Guide"))
    end
    local function background(job)
        return job.adviceBackground
            or job.workspaceBackground and not (ui:IsWindowRequested() and not ui.hasRenderedContent)
            or job.workspaceTarget
            and not (ui:IsWindowRequested() and ui:IsWorkspaceTargetActive(job.workspaceTarget))
    end
    local function boostFor(job)
        if not (badgeCeiling and job.badgeBoostMs) then return end
        local limit = math.min(badgeCeiling, job.badgeBoostMs)
        if limit > badgeBudget and (spent < limit or resumes == 0 and beforeDispatch < limit) then return limit end
    end
    while #queue > 0 and resumes < 8 do
        spent = self:GetFrameSpent()
        local ordinary = spent < frameBudget or resumes == 0 and mayStart
        local spareBudget = frameBudget - (resumes == 0 and beforeDispatch or spent)
        local badge = badgeBudget and (spent < badgeBudget or resumes == 0 and mayStartBadge)
        local boost = badgeCeiling and (spent < badgeCeiling or resumes == 0 and beforeDispatch < badgeCeiling)
        local restore = restoreBudget and spent < restoreBudget
        local ordinarySpent = spent - timing.score - timing.save
        local extra = comparisonCap and self.comparisonInputAt ~= frame and ordinarySpent < frameBudget
            and comparisonCap - .14 - spent
        -- A saturated frame can still give the oldest visible request one
        -- cooperative step at a bounded cadence. Charge its actual cost.
        local overdue = badgeBudget and ordinary and resumes == 0
            and (not self.lastBadgeSlice or frame - self.lastBadgeSlice >= 0.1)
        if not (ordinary or badge or boost or overdue or restore or extra and extra > 0) then break end
        local first, best, hiddenFirst, hiddenOrder, preferred, preferredOrder
        local badgeFirst, badgeOrder, oldestBadge, oldestAt, oldestOrder
        local comparisonFirst, comparisonOrder, visibleOrdinaryOrder, viewportFirst, viewportOrder
        for index = #queue, 1, -1 do
            if not workCurrent(queue[index]) then table.remove(queue, index) end
        end
        for index, job in ipairs(queue) do
            local age = frame and (frame - (job.lastRun or job.queuedAt or frame)) or 0
            local order = job.priority < 0 and job.priority or math.max(0, job.priority - age * 2)
            local hidden = background(job)
            local reserve = job.nextReserveMs or job.stepReserveMs
            local lane = hidden and (job.adviceBackground and "advice" or "workspace")
            local badgeLimit = job.badgePhase and (boostFor(job) or (badge or overdue) and badgeBudget)
            if job.notBeforeFrame ~= frame then
                if not hidden and visibleRestore(job) and (not reserve or restoreBudget - spent > reserve)
                    and (not viewportOrder or order < viewportOrder) then
                    viewportFirst, viewportOrder = index, order
                end
                if extra and job.comparisonPhase and extra > (reserve or 0)
                    and (not comparisonOrder or order < comparisonOrder) then
                    comparisonFirst, comparisonOrder = index, order
                end
                if badgeLimit and (not reserve or badgeLimit - spent > reserve) then
                    if not job.comparisonPhase and (not visibleOrdinaryOrder or order < visibleOrdinaryOrder) then
                        visibleOrdinaryOrder = order
                    end
                    local last = job.lastRun or job.queuedAt or frame
                    if not badgeOrder or order < badgeOrder then badgeFirst, badgeOrder = index, order end
                    if not oldestAt or last < oldestAt or last == oldestAt and order < oldestOrder then
                        oldestBadge, oldestAt, oldestOrder = index, last, order
                    end
                elseif not hidden and (ordinary or restore and visibleRestore(job))
                    and (not reserve or frameBudget - spent > reserve) then
                    if not job.comparisonPhase and (not visibleOrdinaryOrder or order < visibleOrdinaryOrder) then
                        visibleOrdinaryOrder = order
                    end
                    if not best or order < best then first, best = index, order end
                elseif ordinary and spare and backgroundSpent < 0.5
                    and (not reserve or math.min(spareBudget, 0.5 - backgroundSpent) > reserve) then
                    if not hiddenOrder or order < hiddenOrder then hiddenFirst, hiddenOrder = index, order end
                    if lane == (self.backgroundTurn or "workspace") and (not preferredOrder or order < preferredOrder) then
                        preferred, preferredOrder = index, order
                    end
                end
            end
        end
        hiddenFirst, hiddenOrder = preferred or hiddenFirst, preferredOrder or hiddenOrder
        first = first or hiddenFirst
        local firstOrder = best or hiddenOrder
        local turns = self.badgePriorityTurns or 0
        local takeOldest = badgeFirst and (not (badge or boost) or turns >= 3)
        if takeOldest then badgeFirst = oldestBadge end
        -- An explicit saved viewport is visible work. Passive bag badges can
        -- share the remaining allowance after its first publication.
        if viewportFirst then
            first, firstOrder, badgeFirst, takeOldest = viewportFirst, viewportOrder, nil, nil
        elseif badgeFirst then
            first, firstOrder = badgeFirst, takeOldest and oldestOrder or badgeOrder
        end
        -- Extend an already selected fresh comparison when any other visible
        -- work has lower priority. The ordinary selection also owns the badge
        -- fairness turn. Use spare time for other fresh work if nothing fits
        -- the ordinary allowance.
        local extendedComparison
        if first then
            local selected = queue[first]
            local reserve = selected.nextReserveMs or selected.stepReserveMs or 0
            extendedComparison = selected.comparisonPhase and extra and extra > reserve
                and (not visibleOrdinaryOrder or firstOrder < visibleOrdinaryOrder)
        elseif comparisonFirst then
            first, extendedComparison = comparisonFirst, true
        end
        if not first then break end
        local job = table.remove(queue, first)
        local start = debugprofilestop and debugprofilestop()
        local hidden = not badgeFirst and background(job)
        local budget = extendedComparison and comparisonCap - .14
            or not hidden and visibleRestore(job) and restoreBudget or frameBudget
        if extendedComparison then timing.allowance = comparisonCap end
        local badgeAllowance = badgeFirst and (boostFor(job) or badge and badgeBudget)
        local pending = runWorkSlice(self, job, start, budget, badgeAllowance,
            not extendedComparison and hidden and 0.5 - backgroundSpent or nil, extendedComparison)
        if job.steps > 0 or not pending then
            job.lastRun = frame
            if badgeFirst then
                -- A scheduler turn counts only when the job advanced or settled.
                self.badgePriorityTurns, self.lastBadgeSlice = takeOldest and 0 or turns + 1, frame
            end
        end
        if hidden and (job.adviceBackground or job.workspaceTarget) and self.lastBackgroundFrame ~= frame then
            self.lastBackgroundFrame = frame
            self.backgroundTurn = job.adviceBackground and "workspace" or "advice"
        end
        if hidden and start then backgroundSpent = backgroundSpent + debugprofilestop() - start end
        if pending then queue[#queue + 1] = job end
        resumes = resumes + 1
    end
    local pause = combat and #queue > 0
    if pause then
        for _, job in ipairs(queue) do
            if not background(job) then pause = false; break end
        end
    end
    if #queue == 0 or pause then
        self.workScheduled = nil
        self.comparisonSteadyFrames, self.comparisonPointerX, self.comparisonPointerY = nil, nil, nil
        self.workFrame:SetScript("OnUpdate", nil)
        self.workFrame:Hide()
    end
    -- Releasing the work frame also consumes this frame's ordinary allowance.
    local duration = started and debugprofilestop() - started
    self.dispatchStarted, self.dispatching = nil, nil
    timing.actual = duration and beforeDispatch + duration
    if duration and addon.UI then addon.UI:RecordAddonTime("dispatcher", duration) end
end

function rating:ResumeWork()
    if self.workScheduled or not (self.workQueue and #self.workQueue > 0) then return end
    if not self.workFrame then self.workFrame = CreateFrame("Frame") end
    self.workScheduled = true
    self.workFrame:SetScript("OnUpdate", function(_, elapsed) self:DispatchWork(elapsed) end)
    self.workFrame:Show()
end

function rating:QueueWork(priority, build, isCurrent, onReady, firstSlice, onFinished)
    local job = {priority = priority, thread = coroutine.create(build), isCurrent = isCurrent,
        onReady = onReady, onFinished = onFinished, state = "queued", queuedAt = GetTime and GetTime()}
    if addon.UI and addon.UI.CountPerformance then addon.UI:CountPerformance("workQueued") end
    function job:Cancel(reason)
        self.endReason = reason or "superseded"
        finishWork(self, "cancelled")
    end
    job.checkpoint = function(reserve, source)
        local nested = source == checkSharedStep
        if job.extendedComparison then
            local frame = GetTime()
            local callback = job.comparisonCallbackMs
            if self.comparisonInputAt == frame or callback and callback > 0
                and job.comparisonOrdinaryBefore + callback >= self.comparisonFrame.ordinary - .08 then
                if nested then return end
                job.notBeforeFrame = frame
                coroutine.yield()
            end
        end
        local now = job.started and debugprofilestop()
        local required = job.stepReserveMs and (reserve or job.stepReserveMs)
        if nested and (not now or job.steps >= 4095 or now + (required or 0) >= job.deadline) then return end
        while now and required and now + required >= job.deadline do
            -- Keep the dispatcher's fallback for a profiler whose first read
            -- already used a full slice. Work never stalls on that clock.
            if job.steps == 0 and now - job.started >= 0.5 then break end
            job.nextReserveMs = required
            if now + required >= job.frameDeadline then job.notBeforeFrame = GetTime() end
            coroutine.yield()
            now = job.started and debugprofilestop()
        end
        job.nextReserveMs = nil
        job.steps = job.steps + 1
        job.progress = (job.progress or 0) + 1
        if job.steps >= (now and 4096 or 128) or (now and now >= job.deadline) then coroutine.yield() end
        if nested then return true end
    end
    job.sharedCheck = job.checkpoint
    self.workQueue = self.workQueue or {}
    self.workQueue[#self.workQueue + 1] = job
    self:ResumeWork()
    return job
end

function rating:TagWork(job, owner, trigger, input)
    job.owner, job.trigger, job.input = owner, trigger, input
    return job
end

function rating:DescribeWork(job)
    local at = GetTime and GetTime()
    return {kind = job.owner, trigger = job.trigger, input = job.input, priority = job.priority,
        state = job.state, slices = job.slices or 0, progress = job.progress or 0,
        cpuMs = job.cpuMs or 0, maxSliceMs = job.maxSliceMs, reason = job.endReason,
        waitedFor = job.waitedFor, age = at and job.queuedAt and at - job.queuedAt}
end

-- All prepared views share progress, publication checks and terminal cleanup.
-- Waiting requests retain qualified content and resume through item-data events.
function rating:StartPreparation(request, signature, build, current, ready, priority)
    local previous = request.job
    local generation = (request.generation or 0) + 1
    request.generation = generation
    if previous then previous:Cancel() end
    request.signature, request.state, request.progress, request.error = signature, "queued", 0, nil
    if request.result ~= nil then request.lastValid = request.result end
    local job
    job = self:QueueWork(priority or 2, function(checkpoint)
        request.state = "running"
        return build(function()
            request.progress = request.progress + 1
            checkpoint()
        end, request)
    end, function() return request.generation == generation and request.job == job and current() end, function(result)
        local previousResult = request.result
        if ready then ready(result, request) end
        if request.generation ~= generation then return end
        if request.result == previousResult then request.result = result end
        request.state = "ready"
        if request.result ~= nil then request.lastValid = request.result end
        for id in pairs(request.waitingFor or {}) do
            local state = addon.UI and addon.UI.statLoadStates and addon.UI.statLoadStates[id]
            if not state or not (state.ready or state.exhausted) then
                request.state, job.waitedFor = "waiting", "client item facts"
                break
            end
        end
    end, false, function(job)
        if request.generation ~= generation then return end
        if request.job == job then request.job = nil end
        if job.state == "failed" or job.state == "cancelled" then
            request.result = request.lastValid
            request.state, request.error = job.state, job.error
            if job.state == "failed" and addon.UI then
                addon.UI:ReportGearWorkFailure(job.error)
                addon.UI:ScheduleRefresh(nil, "preparation failed")
            end
        end
        if request.workspaceTarget then addon.UI:WorkspaceRequestFinished(request.workspaceTarget, "view ready") end
    end)
    request.job = job
    job.workspaceTarget = request.workspaceTarget
    self:TagWork(job, request.owner or "prepared view",
        request.workspaceTarget and "workspace preparation" or "visible request",
        request.workspaceTarget and request.workspaceTarget.key)
    return job
end

-- Prepared requests are tied to immutable inputs, not window visibility.
function rating:RequestPreparation(owner, key, build, current, ready, priority)
    owner.preparations = owner.preparations or {}
    local request = owner.preparations[key]
    if request and request.state ~= "cancelled" then return request end
    request = {lastValid = request and request.lastValid}
    owner.preparations[key] = request
    self:StartPreparation(request, owner.signature or key, build,
        function() return owner.preparations[key] == request and current() end, ready, priority)
    return request
end

function rating:SortInWork(values, less, checkpoint)
    if #values <= 48 or not checkpoint then table.sort(values, less); return values end
    local ordered, width = {}, 48
    for first = 1, #values, width do
        local run = {}
        local last = math.min(first + width - 1, #values)
        for index = first, last do run[#run + 1] = values[index] end
        table.sort(run, less)
        for index, value in ipairs(run) do ordered[first + index - 1] = value end
        checkpoint()
    end
    local destination = values
    while width < #ordered do
        for start = 1, #ordered, width * 2 do
            local middle, finish = math.min(start + width, #ordered + 1), math.min(start + width * 2, #ordered + 1)
            local left, right = start, middle
            for index = start, finish - 1 do
                if left < middle and (right == finish or not less(ordered[right], ordered[left])) then
                    destination[index], left = ordered[left], left + 1
                else
                    destination[index], right = ordered[right], right + 1
                end
                checkpoint()
            end
        end
        ordered, destination, width = destination, ordered, width * 2
    end
    return ordered
end

function rating:GetCatalog(data)
    if self.catalog and self.catalog.data == data then return self.catalog end
    local checkpoint = rating:GetWorkCheckpoint()
    local _, build = call(GetBuildInfo)
    build = tonumber(build)
    local slotKeys = data.slot_key_items == data.items and data.slot_keys
    local updates = data.client_item_updates
    local clientItems = updates and (updates[build] or updates[tostring(build)])
    local catalog = { data = data, slots = slotKeys or {}, families = {}, observed = {},
        rollBuildMatches = not data.roll_build or build == data.roll_build or contains(data.roll_builds, build) }
    if not slotKeys then
        for key, row in pairs(data.items) do
            if checkpoint then checkpoint() end
            local slot = row[3]
            catalog.slots[slot] = catalog.slots[slot] or {}
            table.insert(catalog.slots[slot], key)
        end
    end
    catalog.items = setmetatable({}, { __index = function(items, key)
        local row = data.items[key]
        local item = { key = key }
        if row then
            for index, field in ipairs(data.item_fields) do item[field] = row[index] end
            local updated = clientItems and clientItems[key]
            if updated then for field, value in pairs(updated) do item[field] = value end end
            if item.effect_rules then addon.ForeverScoring:SelectItemEffectVersion(item, build) end
            item.effect_set = item.set_key and data.effect_sets and data.effect_sets[item.set_key]
            if item.effect_set and item.effect_set.previous and contains(item.effect_set.previous_builds, build) then
                item.effect_set = item.effect_set.previous
            end
            item.variant_link = data.variant_links and data.variant_links[key]
        else
            local id, suffix = key:match("^(%d+):0:0:0:1:(%d+)$")
            local base = id and items[id]
            local group = base and base.roll_group and data.roll_groups[base.roll_group]
            if not group or not contains(group, tonumber(suffix)) then return end
            local template = data.roll_templates[suffix]
            local physical = base.stats and (base.stats.dps or base.stats.ranged_dps or base.stats.wand_dps
                or (base.armor_type == "Shield" and base.stats.block_value))
            local stats = catalog.rollBuildMatches and base.roll_budget and template[2] and (base.roll_complete or physical) and copy(base.stats)
            if stats then
                stats.armor = stats.armor or base.roll_armor
                for stat, basis in pairs(template[2]) do
                    stats[stat] = (stats[stat] or 0) + math.floor(base.roll_budget * basis / 10000 + 0.5)
                end
            end
            item = copy(base)
            item.key, item.variant_id, item.has_random_stats = key, key, nil
            item.stats, item.stats_unavailable = stats, not stats or nil
            item.name = base.name .. " " .. template[1]
            item.variant_link = "item:" .. id .. "::::::::::::1:" .. suffix
        end
        rawset(items, key, item)
        return item
    end })
    if checkpoint then checkpoint() end
    if self.catalog and self.catalog.data == data then return self.catalog end
    self.catalog = catalog
    self.native = {}
    self.tooltipItem = nil
    return catalog
end

local function visitSlot(catalog, slot, eligibleFamily, visit, checkpoint)
    for _, key in ipairs(catalog.slots[slot] or {}) do
        if checkpoint then checkpoint() end
        local base = catalog.items[key]
        if not base.roll_group then
            visit(base)
        elseif eligibleFamily(base) then
            local family = catalog.families[key]
            if not family then
                family = {}
                for _, suffix in ipairs(catalog.data.roll_groups[base.roll_group]) do
                    local exact = key .. ":0:0:0:1:" .. suffix
                    -- Explicitly reviewed rolls also have their own inventory row.
                    if not catalog.data.items[exact] then family[#family + 1] = catalog.items[exact] end
                end
                catalog.families[key] = family
            end
            for _, variant in ipairs(family) do visit(variant) end
        end
    end
end

function rating:GetPublishedFacts(key)
    local data = model()
    local catalog = data and self:GetCatalog(data)
    return catalog and (catalog.observed[key] or catalog.items[key])
end

local WEAPON_INVENTORY_TYPES = {
    INVTYPE_WEAPON = 13, INVTYPE_2HWEAPON = 17, INVTYPE_WEAPONMAINHAND = 21, INVTYPE_WEAPONOFFHAND = 22,
}

local function matchesEquipmentMask(mask, index)
    return mask == 0 or (index and index >= 0 and index < 32 and math.floor(mask / 2 ^ index) % 2 == 1)
end

local function matchesTemporaryWeapon(worn, rule)
    local scope = rule.temporary_weapon
    if not scope.inventory_mask then return true end
    local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    local _, _, _, location, _, class, subclass = call(instant, worn.item_link or worn.link or worn.item_id or worn.id)
    return finite(class) and class == 2 and finite(subclass) and readable(location)
        and matchesEquipmentMask(scope.inventory_mask, WEAPON_INVENTORY_TYPES[location])
        and matchesEquipmentMask(scope.subclass_mask, subclass)
end

-- The inventory link carries the permanent enchant. The pinned API returns
-- temporary enchants separately, even when a second imbue is also present.
function rating:ReadTemporaryWeaponEnchants(equipment)
    local reader = C_Item and C_Item.GetWeaponEnchantInfo
    local slots, kinds = Enum and Enum.WeaponSlot, Enum and Enum.ItemEnchantType
    if not (reader and slots and kinds and finite(kinds.Temporary)) then return {}, "" end
    local result, signature, nextChange = {}, {}, nil
    for _, key in ipairs({"MainHand", "OffHand"}) do
        local worn = equipment[key]
        local slot = slots[key]
        if worn and finite(slot) then
            local rows = call(reader, slot)
            local observed
            if readable(rows) and type(rows) == "table" then
                for _, row in pairs(rows) do
                    if not readable(row) or type(row) ~= "table" or not readable(row.enchantType) then
                        observed = {unreadable = true}
                        break
                    elseif row.enchantType == kinds.Temporary then
                        if observed or not readable(row.hasEnchant) or type(row.hasEnchant) ~= "boolean" then
                            observed = {unreadable = true}
                            break
                        elseif row.hasEnchant then
                            if not (finite(row.timeLeft) and finite(row.enchantID)) then
                                observed = {unreadable = true}
                                break
                            elseif row.timeLeft > 0 then
                                local seconds = row.timeLeft / 1000
                                -- This is the longest fight the advice settings offer. Short
                                -- remaining windows are estimated at five-second midpoints.
                                local upper = math.ceil(seconds / 5) * 5
                                local full = seconds >= 120
                                local window = full and 120 or upper - 2.5
                                local untilChange = full and seconds - 120 or seconds - (upper - 5)
                                nextChange = math.min(nextChange or math.huge, untilChange + 0.02)
                                local rule = addon.ForeverScoring:TemporaryWeaponEnchantRule(row.enchantID)
                                observed = {id = row.enchantID, seconds = window, remaining = seconds,
                                    unreadable = not (rule and matchesTemporaryWeapon(worn, rule))}
                            end
                        end
                    end
                end
            else observed = {unreadable = true} end
            if observed then
                observed.key = table.concat({key, observed.id or "?", observed.seconds or "?", tostring(observed.unreadable)}, "/")
                result[key] = observed
                signature[#signature + 1] = observed.key
            end
        end
    end
    return result, table.concat(signature, "|"), nextChange
end

-- The inventory ID belongs to the equipped bag. The bag index also addresses
-- its contents, which have their own item identities.
function rating:ReadRangedContainers(ranged)
    local equipped, signature, primary, highest, incomplete = {}, {}, nil, -1, false
    local weaponFacts = ranged and self:GetPublishedFacts(tostring(ranged.item_id))
    local weapon = weaponFacts and weaponFacts.weapon_subtype
    local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    if ranged and not weapon then
        local _, _, _, _, _, class, subclass = call(instant, ranged.item_link or ranged.item_id)
        if finite(class) and class == 2 and finite(subclass) then weapon = WEAPON_TYPES[subclass] end
    end
    for bag, key in ipairs(RANGED_BAG_KEYS) do
        local position = call(C_Container and C_Container.ContainerIDToInventoryID, bag)
        if not finite(position) or position <= 0 then
            position = call(C_PaperDollInfo and C_PaperDollInfo.GetInventorySlotInfo, "BAG" .. (bag - 1) .. "SLOT")
        end
        if not finite(position) or position <= 0 then
            incomplete = true
            signature[#signature + 1] = key .. "/?"
        else
            local ok, id = false, nil
            if GetInventoryItemID then ok, id = pcall(GetInventoryItemID, "player", position) end
            local idReadable = ok and readable(id) and (id == nil or finite(id))
            id = idReadable and id and id > 0 and id or nil
            local link = (id or not idReadable) and call(GetInventoryItemLink, "player", position)
            link = readable(link) and type(link) == "string" and link or nil
            id = id or (link and tonumber(link:match("item:(%d+)")))
            local base = id and self:GetPublishedFacts(tostring(id))
            local location, class
            if id and not base then
                local _, _, _, loc, _, cls = call(instant, link or id)
                location, class = loc, cls
            end
            if id and ((base and base.slot == "Quiver") or itemSlot(location, class) == "Quiver") then
                local exact = link and self:NormalizeLink(id, link)
                local facts = exact and self:GetPublishedFacts(exact)
                local rule = facts and facts.effect_rules and facts.effect_rules[1]
                local verified = rule and rule.kind == "ranged_container_haste"
                local strength = verified and contains(rule.weapon_types, weapon) and rule.haste_percent or 0
                equipped[key] = {item_id = id, item_link = exact and link or nil, slotId = position, bagId = bag, slot = "Quiver"}
                signature[#signature + 1] = key .. "/" .. position .. "/" .. id .. "/" .. (exact or "?")
                if strength > highest then primary, highest = key, strength end
                if not verified then incomplete = true end
            elseif (not id and not idReadable) or (id and not base and not finite(class)) then
                incomplete = true
                signature[#signature + 1] = key .. "/?"
            end
        end
    end
    if primary then equipped.Quiver, equipped[primary] = equipped[primary], nil end
    return equipped, table.concat(signature, "\030"), incomplete
end

local function addEffect(effects, line)
    if not contains(effects, line) then effects[#effects + 1] = line end
end

local function restrictionNames(text)
    local names = {}
    for name in text:gmatch("[^,]+") do names[#names + 1] = name:match("^%s*(.-)%s*$") end
    return names
end

local TOOLTIP_CHANCES = { hit = "hit_percent", dodge = "dodge_percent", parry = "parry_percent",
    block = "block_percent", ["get a critical strike"] = "crit_percent", ["dodge an attack"] = "dodge_percent",
    ["parry an attack"] = "parry_percent", ["block an attack"] = "block_percent",
    ["block attacks with a shield"] = "block_percent",
    ["hit with spells"] = "spell_hit_percent",
    ["hit with melee attacks"] = "melee_hit_percent",
    ["hit with ranged attacks"] = "ranged_hit_percent",
    ["hit with melee and ranged attacks"] = "physical_hit_percent",
    ["get a critical strike with melee attacks"] = "melee_crit_percent",
    ["get a critical strike with ranged attacks"] = "ranged_crit_percent",
    ["get a critical strike with spells"] = "spell_crit_percent",
    ["get a critical strike with melee and ranged attacks"] = "physical_crit_percent" }
local TOOLTIP_SCHOOLS = { Arcane = "arcane_damage", Fire = "fire_damage", Frost = "frost_damage",
    Holy = "holy_damage", Nature = "nature_damage", Shadow = "shadow_damage" }
local TOOLTIP_REGENERATION = { mana = "mp5", health = "hp5" }

local function readFlatPassiveStat(text, rules)
    text = text:lower():match("^%s*(.-)%s*$"):gsub("%.$", "")
    for _, rule in ipairs(rules or {}) do
        local prefix, suffix, stat = unpack(rule)
        local last = #text - #suffix
        if text:sub(1, #prefix) == prefix and text:sub(last + 1) == suffix then
            local amount = text:sub(#prefix + 1, last):match("^%s*(%d+)%s*$")
            if amount then return stat, tonumber(amount) end
        end
    end
end

local function readPassiveStats(text, stats, flatRules)
    local expertise = text:match("^Equip: Reduces chance to be Dodged or Parried by ([%d.]+)%%%.?$")
    if expertise then stats.expertise = tonumber(expertise); return true end
    local flat, value = readFlatPassiveStat(text, flatRules)
    if flat then
        stats[flat] = (stats[flat] or 0) + value
        return true
    end
    local healing, damage = text:match("^Equip: Increases healing done by up to (%d+) and damage done by up to (%d+) for all magical spells and effects%.?$")
    if healing then
        stats.healing_power = (stats.healing_power or 0) + tonumber(healing)
        stats.spell_damage = (stats.spell_damage or 0) + tonumber(damage)
        return true
    end
    local chance, amount = text:match("^Equip: Improves your chance to (.+) by ([%d.]+)%%%.?$")
    if not chance then chance, amount = text:match("^Equip: Increases your chance to (.+) by ([%d.]+)%%%.?$") end
    local stat = chance and TOOLTIP_CHANCES[chance:lower()]
    if not stat then
        amount = text:match("^Equip: Increases damage and healing done by magical spells and effects by up to (%d+)%s*%.?$")
            or text:match("^Equip: Increases spell power by (%d+)%s*%.?$")
        stat = "spell_power"
    end
    if not amount then
        amount = text:match("^Equip: Increases healing done by magical spells and effects by up to (%d+)%s*%.?$")
        stat = "healing_power"
    end
    if not amount then
        local school, value = text:match("^Equip: Increases damage done by (%a+) spells and effects by up to (%d+)%s*%.?$")
        stat = TOOLTIP_SCHOOLS[school]
        amount = stat and value
    end
    if not amount then
        local value, resource = text:match("^Equip: Restores %+?(%d+) (%a+) per 5 sec%.?$")
        stat = TOOLTIP_REGENERATION[resource]
        amount = stat and value
    end
    amount = tonumber(amount)
    if not amount then return false end
    stats[stat] = (stats[stat] or 0) + amount
    return true
end

local function readTooltip(link, stats, facts)
    local tooltip = call(C_TooltipInfo and C_TooltipInfo.GetHyperlink, link)
    if not readable(tooltip) or type(tooltip) ~= "table" or not readable(tooltip.lines) or type(tooltip.lines) ~= "table" then return end
    local locale = GetLocale and GetLocale()
    local english = locale == nil or locale == "enUS" or locale == "enGB"
    local data = model()
    local flatRules = data and data.flat_passive_stats
    local passive, seenEffects, triggers = {}, {}, {}
    local baseArmor, bonusArmor = nil, 0
    for _, line in ipairs(tooltip.lines or {}) do
        if readable(line) and type(line) == "table" then
            for _, field in ipairs({ "leftText", "rightText" }) do
                local text = line[field]
                if readable(text) and type(text) == "string" and english then
                    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                    local label = text:lower()
                    if label == "random enchantment" or label == "<random enchantment>" then facts.has_random_stats = true end
                    local dps = tonumber(text:match("^%(([%d.]+) damage per second%)$"))
                    local speed = tonumber(text:match("^Speed%s+([%d.]+)$"))
                    local armor = tonumber(text:match("^(%d+) Armor$"))
                    local extraArmor = tonumber(text:match("^%+(%d+) Armor$"))
                    local block = tonumber(text:match("^(%d+) Block$") or text:match("^(%d+) Block Value$"))
                    local weaponLow, weaponHigh = text:match("^(%d+)%s*%-%s*(%d+) Damage$")
                    local weaponFlat = tonumber(text:match("^(%d+) Damage$"))
                    if weaponLow or weaponFlat then
                        stats.weapon_min_damage = tonumber(weaponLow) or weaponFlat
                        stats.weapon_max_damage = tonumber(weaponHigh) or weaponFlat
                    end
                    if dps and stats.dps == nil then stats.dps = dps end
                    if speed then stats.weapon_speed = speed end
                    if armor then baseArmor = armor end
                    if extraArmor then bonusArmor = bonusArmor + extraArmor end
                    if block and facts.armor_type == "Shield" and stats.block_value == nil then stats.block_value = block end
                    local classes, races = text:match("^Classes:%s*(.+)$"), text:match("^Races:%s*(.+)$")
                    if classes then facts.classes = restrictionNames(classes) end
                    if races then facts.races = restrictionNames(races) end
                    if not seenEffects[text] and (text:match("^Use:") or text:match("^Chance on hit:") or text:match("^Equip:")) then
                        seenEffects[text] = true
                        local trigger = label:match("^([^:]+):")
                        triggers[trigger] = (triggers[trigger] or 0) + 1
                        if not readPassiveStats(text, passive, flatRules) then addEffect(facts.effects, text) end
                    end
                end
            end
        end
    end
    -- The native item link excludes enchants. A separate green Armor line
    -- can already be included in GetItemStats, so use the tooltip total once.
    if baseArmor then stats.armor = baseArmor + bonusArmor
    elseif bonusArmor > 0 and not facts.armor_type and facts.slot ~= "Back" then
        stats.armor = bonusArmor
    end
    if passive.spell_damage and stats.spell_power == passive.spell_damage and not passive.spell_power then
        stats.spell_power = nil
    elseif stats.spell_damage ~= nil and stats.spell_power == nil and passive.spell_damage == nil then
        passive.spell_power = nil
    end
    for stat, value in pairs(passive) do
        if stats[stat] == nil or stat:match("_percent$") or stat == "expertise" then stats[stat] = value end
    end
    return true, triggers
end

function rating:IsArmorMissing(item)
    local armor = item and item.stats and item.stats.armor
    return item and not item.utility and (item.armor_type == "Shield" or item.slot == "Back"
        or (item.armor_type and ARMOR_SLOTS[item.slot])) and not (armor and armor > 0)
end

local function missingShieldValue(item)
    return item and item.armor_type == "Shield" and not (item.stats and item.stats.block_value)
end

function rating:ReadNative(id, key, link, base)
    local _, build = call(GetBuildInfo)
    build = readable(build) and build or nil
    if self.nativeBuild ~= build then self.native, self.nativeBuild = {}, build end
    local cache = self.native[id]
    if cache and cache[link] then return cache[link] end
    local api = C_Item or {}
    local name, _, _, _, level = call(api.GetItemInfo or GetItemInfo, link)
    local _, _, _, location, _, class, subclass = call(api.GetItemInfoInstant or GetItemInfoInstant, link)
    local slot = itemSlot(location, class)
    local cached = call(api.IsItemDataCachedByID, id)
    local pending = not (self.loadedItems and self.loadedItems[id]) and Item and Item.CreateFromItemID
        and readable(cached) and (cached == false or (cached == nil and readable(name) and name == nil))
    if slot == "Relic" and finite(subclass) then slot = RELIC_TYPES[subclass] or slot end
    if not slot or not readable(name) or type(name) ~= "string" or not finite(level) then
        return nil, pending and "loading" or "unavailable"
    end
    if not finite(class) or not finite(subclass) then return nil, "unavailable" end

    local stats = {}
    local native = call(api.GetItemStats or GetItemStats, link)
    if pending and (not readable(native) or type(native) ~= "table" or next(native) == nil) then
        return nil, "loading"
    end
    if readable(native) and type(native) == "table" then
        for stat, value in pairs(native) do
            local normalized = readable(stat) and STATS[stat]
            if normalized and finite(value) then stats[normalized] = math.max(stats[normalized] or value, value) end
        end
    end
    local facts = {
        id = id, key = key, name = name, slot = slot, level = level, stats = stats, effects = {},
        armor_type = class == 4 and ARMOR_TYPES[subclass] or nil,
        weapon_subtype = class == 2 and WEAPON_TYPES[subclass] or nil,
        native = true, statLink = link,
    }
    local read, nativeTriggers = readTooltip(link, stats, facts)
    if addon.ForeverScoring then stats = addon.ForeverScoring.NormalizeStats(stats); facts.stats = stats end
    if not read and C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        if pending then return nil, "loading" end
        facts.unreadable_effects = true
    end
    if facts.has_random_stats then return nil, "unavailable" end
    local weapon = facts.weapon_subtype
    if stats.dps and slot == "Ranged" then
        if weapon == "Wand" then stats.wand_dps, stats.dps = stats.dps, nil
        elseif RANGED_WEAPONS[weapon] then stats.ranged_dps, stats.dps = stats.dps, nil end
    end
    if base then
        facts.classes, facts.races = base.classes or facts.classes, base.races or facts.races
        facts.max_equipped, facts.unique_group, facts.unique_group_id = base.max_equipped, base.unique_group, base.unique_group_id
        facts.requires_dual_wield, facts.excluded = base.requires_dual_wield, base.excluded
        facts.utility = base.utility
        if key == base.key then
            facts.effect_rules, facts.effect_set = base.effect_rules, base.effect_set
        elseif base.effect_rules then
            for _, rule in ipairs(base.effect_rules) do
                if not rule.review and contains(facts.effects, rule.label) then
                    facts.effect_rules = facts.effect_rules or {}
                    facts.effect_rules[#facts.effect_rules + 1] = rule
                end
            end
        end
        -- A visible trigger line does not identify a separate spell-bound lead.
        facts.missing_effects = base.missing_effects or {}
        for _, rule in ipairs(facts.effect_rules or {}) do
            if rule.ppm_range and nativeTriggers and nativeTriggers["chance on hit"] == 1 then
                for i = #facts.effects, 1, -1 do
                    if facts.effects[i]:match("^Chance on hit:") then table.remove(facts.effects, i) end
                end
            end
        end
        for _, effect in ipairs(base.effects or {}) do addEffect(facts.effects, effect) end
        facts.unreadable_effects = facts.unreadable_effects or #facts.missing_effects > 0 or nil
    elseif #facts.effects == 0 then
        local spell = call(api.GetItemSpell or GetItemSpell, link)
        if readable(spell) and spell then addEffect(facts.effects, "Item spell") end
    end
    local unique, group, limit, groupId = call(api.GetItemUniquenessByID, id)
    -- ItemDocumentation.lua permits no result while item data is incomplete.
    -- Do not cache a missing restriction as an unrestricted item.
    if api.GetItemUniquenessByID and (not readable(unique) or type(unique) ~= "boolean") then
        self.pendingUniqueness = self.pendingUniqueness or {}
        self.pendingUniqueness[id] = true
        return nil, "loading"
    end
    if self.pendingUniqueness then self.pendingUniqueness[id] = nil end
    if readable(unique) and unique == true then facts.max_equipped = facts.max_equipped or 1 end
    if readable(group) and type(group) == "string" and group ~= "" then facts.unique_group = group end
    if finite(groupId) and groupId > 0 then facts.unique_group_id = groupId end
    if (facts.unique_group or facts.unique_group_id) and finite(limit) and limit > 0 then
        facts.max_equipped = limit
    end
    local incomplete = self:IsArmorMissing(facts) or missingShieldValue(facts)
    if not incomplete and (read or not facts.unreadable_effects) and (next(stats) or #facts.effects > 0) then
        self.native[id] = cache or {}
        self.native[id][link] = facts
    end
    return facts, incomplete and (pending and "loading" or "unavailable") or nil
end

function rating:InvalidateItem(id, keepNative)
    self.loadedItems = self.loadedItems or {}
    self.loadedItems[id] = true
    if not keepNative then
        if self.native then self.native[id] = nil end
        if addon.UI and addon.UI.statLoadStates then addon.UI.statLoadStates[id] = nil end
        if addon.UI and addon.UI.statFactSignatures then addon.UI.statFactSignatures[id] = nil end
    end
    if self.catalog and not BigBiSListData.guide_index then
        for key, facts in pairs(self.catalog.observed) do
            if facts.id == id then
                self.catalog.observed[key] = nil
                self.guideData, self.levelingSummaryData = nil, nil
            end
        end
    end
    self.contexts, self.inventory, self.inventoryRequests = nil, nil, nil
    if self.tooltipItem and self.tooltipItem.entry.item_id == id then self.tooltipItem = nil end
    if addon.ForeverScoring then addon.ForeverScoring:Invalidate() end
end

function rating:SetCatalogObservation(catalog, key, item)
    local previous = catalog.observed[key]
    catalog.observed[key] = item
    if not BigBiSListData.guide_index then
        self.guideData, self.levelingSummaryData = nil, nil
        return
    end
    local revision = (catalog.observedVersion or 0) + 1
    catalog.observedVersion = revision
    catalog.changedSlots = catalog.changedSlots or {}
    local function mark(facts)
        if not facts or not facts.slot then return end
        catalog.changedSlots[facts.slot] = revision
        if facts.slot == "One Hand" then
            catalog.changedSlots["Main Hand"], catalog.changedSlots["Off Hand"] = revision, revision
        end
    end
    mark(previous)
    mark(item)
end

local function resolveLink(self, context, entry)
    if not entry or not entry.item_id then return nil end
    local id, link = entry.item_id, entry.item_link
    local key, statLink, _, exactRoll = self:NormalizeLink(id, link)
    local base = context.catalog.items[tostring(id)]
    if base and base.has_random_stats and not exactRoll then return nil, "unavailable" end
    local facts = key and context.catalog.items[key] or (not link and base)
    if facts and facts.has_random_stats then facts = nil end
    local unavailable
    local checkRoll = facts and facts.roll_group and facts.variant_id
    local stats = facts and facts.stats
    local partialEquipment = self:IsArmorMissing(facts) or missingShieldValue(facts)
    local readEffects = facts and facts.unreadable_effects and C_TooltipInfo and C_TooltipInfo.GetHyperlink
    if statLink and (checkRoll or not facts or facts.stats_unavailable or not facts.level or partialEquipment or readEffects) then
        local native
        native, unavailable = self:ReadNative(id, key, statLink, base)
        if native and partialEquipment and facts and not checkRoll then
            -- A late read can supply a missing total, but it must describe
            -- the same base copy and cannot change an existing declaration.
            local conflict = native.name ~= facts.name or native.slot ~= facts.slot
                or facts.level and native.level ~= facts.level
                or facts.armor_type and facts.armor_type ~= native.armor_type
                or facts.weapon_subtype and facts.weapon_subtype ~= native.weapon_subtype
                or facts.max_equipped and native.max_equipped and facts.max_equipped ~= native.max_equipped
                or facts.unique_group and native.unique_group and facts.unique_group ~= native.unique_group
            for stat, value in pairs(stats or {}) do
                if native.stats[stat] ~= nil and native.stats[stat] ~= value then conflict = true end
            end
            if conflict then return nil, "unavailable" end
        end
        if self.TrackSavedNative then self:TrackSavedNative(context, statLink, native, unavailable) end
        if native and (checkRoll or not facts or facts.stats_unavailable or partialEquipment or readEffects)
            and (next(native.stats or {}) or readEffects and not native.unreadable_effects) then
            -- Keep the readable exact item in the same slot pool on the next
            -- refresh. A later unreadable link never erases observed facts.
            local seen = context.catalog.observed[key]
            local old = seen and seen.nativeFacts
            if not old or (old ~= native and (old.level ~= native.level or old.name ~= native.name
                or old.unreadable_effects ~= native.unreadable_effects or old.max_equipped ~= native.max_equipped
                or old.unique_group ~= native.unique_group or old.unique_group_id ~= native.unique_group_id
                or not sameValues(old.stats, native.stats)
                or not sameValues(old.effects, native.effects) or not sameValues(old.missing_effects, native.missing_effects)
                or not sameValues(old.classes, native.classes)
                or not sameValues(old.races, native.races))) then
                local observed = copy(facts)
                for field, value in pairs(native) do observed[field] = value end
                observed.stats = copy(partialEquipment and seen and seen.stats or stats)
                for stat, value in pairs(native.stats) do observed.stats[stat] = value end
                if readEffects then observed.unreadable_effects = native.unreadable_effects end
                observed.nativeFacts, observed.stats_unavailable = native, nil
                observed.variant_id = (facts and facts.variant_id) or (key ~= tostring(id) and key or nil)
                observed.variant_link = (facts and facts.variant_link) or link
                if BigBiSListData.guide_index and facts and not facts.stats_unavailable and
                    observed.level == facts.level and observed.slot == facts.slot and observed.name == facts.name
                    and observed.unreadable_effects == facts.unreadable_effects
                    and observed.max_equipped == facts.max_equipped and observed.unique_group == facts.unique_group
                    and observed.unique_group_id == facts.unique_group_id
                    and sameValues(facts.stats, observed.stats) and sameValues(facts.effects, observed.effects)
                    and sameValues(facts.missing_effects, observed.missing_effects)
                    and sameValues(facts.classes, observed.classes) and sameValues(facts.races, observed.races) then
                    return facts
                end
                self:SetCatalogObservation(context.catalog, key, observed)
                self.contexts, self.inventory = nil, nil
                local ui = addon.UI
                local handled = ui and ui.MarkGuideFactsChanged and ui:MarkGuideFactsChanged(id, key)
                if ui and ui.IsWindowRequested and ui:IsWindowRequested() and C_Timer and C_Timer.After then
                    if not handled then self.observedViewDirty = true end
                    if not self.observedRefresh then
                        self.observedRefresh = true
                        C_Timer.After(0, function()
                            self.observedRefresh = nil
                            if self.observedViewDirty then
                                self.observedViewDirty = nil
                                local guide = ui.activePackedGuide
                                if not (guide and guide.matches and guide.matches()) then
                                    addon:RefreshUI("query", "item stats available")
                                end
                            end
                            if addon.ScheduleItemTooltipRefresh then addon:ScheduleItemTooltipRefresh() end
                        end)
                    end
                end
            end
            facts = context.catalog.observed[key]
        elseif facts and facts.stats_unavailable then
            facts = nil
        elseif (partialEquipment or readEffects) and context.catalog.observed[key] then
            facts = context.catalog.observed[key]
        elseif facts and native then
            facts = copy(facts)
            facts.level = native.level
        elseif not facts then
            facts = native
        end
    end
    if unavailable == "loading" then
        local state = addon.UI and addon.UI.statLoadStates and addon.UI.statLoadStates[id]
        if state and state.exhausted then unavailable = "unavailable"
        else
            context.pending[id] = true
            self.pendingStatLinks = self.pendingStatLinks or {}
            self.pendingStatLinks[id] = self.pendingStatLinks[id] or {}
            if key and statLink then self.pendingStatLinks[id][key] = statLink end
        end
    end
    return facts or (key and context.catalog.observed[key]), unavailable
end

function rating:GetExactBaseFacts(id, link)
    local data = model()
    if data then return resolveLink(self, { catalog = self:GetCatalog(data), pending = {} }, { item_id = id, item_link = link }) end
end

local function unresolvedCopy(catalog, entry, status)
    local base = catalog.items[tostring(entry.item_id)]
    if base then return { item = base, status = status or "unavailable" } end
    local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    local _, _, _, location, _, class, subclass = call(instant, entry.item_link or entry.item_id)
    if readable(location) and type(location) == "string" then
        local slot = itemSlot(location, class)
        if not slot then return nil end
        if slot == "Relic" and finite(subclass) then slot = RELIC_TYPES[subclass] or slot end
        return { item = { slot = slot }, status = status or "unavailable" }
    end
    return { status = status or "unavailable" }
end

local function resolveInventory(self, catalog, owned, checkpoint)
    local inventory = { catalog = catalog, pending = {}, equipment = {}, byVariant = {}, bySource = {},
        copies = {}, bySlot = {}, unresolvedCopies = {} }
    local function read(entry, state)
        if checkpoint then checkpoint() end
        local facts, status = resolveLink(self, inventory, entry)
        local instance = { facts = facts, key = facts and facts.key, status = status,
            entry = entry, item_link = entry.item_link, state = state }
        if facts and instance.item_link then
            local other = inventory.byVariant[facts.key]
            if not other or (OWNED_ORDER[state] or 0) > (OWNED_ORDER[other.state] or 0) then
                inventory.byVariant[facts.key] = instance
            end
            inventory.copies[#inventory.copies + 1] = instance
            if facts.slot then
                local bucket = inventory.bySlot[facts.slot] or {}
                inventory.bySlot[facts.slot] = bucket
                bucket[#bucket + 1] = instance
                bucket[instance] = #inventory.copies
            end
            if entry.sourceId then inventory.bySource[entry.sourceId] = instance end
        end
        if state ~= "equipped" and (not facts or not instance.item_link or not facts.level) then
            local unresolved = facts and { item = facts, status = status } or unresolvedCopy(catalog, entry, status)
            if unresolved then
                unresolved.state, unresolved.entry = state, entry
                inventory.unresolvedCopies[#inventory.unresolvedCopies + 1] = unresolved
            end
        end
        return instance
    end
    for _, definition in ipairs(addon.GetEquipmentSlotDefinitions and addon:GetEquipmentSlotDefinitions() or {}) do
        local entry = owned.equippedSlots and owned.equippedSlots[definition.key]
        if entry then inventory.equipment[definition.key] = read(entry, "equipped") end
    end
    for key, entry in pairs(owned.equippedSlots or {}) do
        if not inventory.equipment[key] then inventory.equipment[key] = read(entry, "equipped") end
    end
    if owned.gearCopies then
        for _, entry in ipairs(owned.gearCopies) do
            if checkpoint then checkpoint() end
            if not entry.item_link or self:IsPotentialGear(entry.item_id, entry.item_link) then read(entry, entry.state) end
        end
    else
        for _, entry in pairs(owned.gearStatLinks or {}) do
            if entry.state ~= "equipped" then read(entry, entry.state) end
        end
    end
    inventory.indexedCopies = #inventory.copies
    return inventory
end

local function weightsAtLevel(bands, level)
    for _, band in ipairs(bands) do
        if level >= band[1] and level <= band[2] then return band[3] end
    end
end

local function purposeScenario(scenario, purpose)
    local projected = copy(scenario)
    projected.enemy_level_delta = purpose.enemy_level_delta
    if purpose.expertise_curve then projected.expertise_curve = purpose.expertise_curve end
    if purpose.shield_block ~= nil then projected.shield_block = purpose.shield_block end
    projected.block_threat_unmodeled = purpose.block_threat_unmodeled
    projected.unpriced_crit = purpose.unpriced_crit
    projected.spell_crit_from_intellect = purpose.spell_crit_from_intellect
    projected.crit_sensitivity = purpose.crit_sensitivity
    projected.spell_damage_sensitivity = purpose.spell_damage_sensitivity
    projected.intellect_crit = purpose.intellect_crit
    projected.unbounded_attack_tradeoffs = purpose.unbounded_attack_tradeoffs
    if purpose.agility_conversion then projected.agility_conversion = purpose.agility_conversion end
    return projected
end

local function scoringContext(data, profile, className, spec, phase, level, phaseIndex, race, faction)
    local leveling = phase == "LEVELING"
    local policy = leveling and profile.leveling or profile.pre_raid
    local weights = policy.weights
    local bandLevel = leveling and math.min(level, addon.maxLevelingLevel or 59)
    if leveling then weights = weightsAtLevel(policy.weights, bandLevel) end
    local scorer = addon.ForeverScoring
    local scenario = scorer and scorer.GetPreset
        and scorer:GetPreset(className, spec, leveling and "leveling" or "pre_raid")
    scenario = copy(scenario)
    scenario.crit_domain = (profile.role == "caster" or profile.role == "healer") and "spell"
        or (profile.role == "ranged" or profile.role == "melee") and "physical"
    local damage
    local soloWeights = leveling and #(scenario.purpose_models or {}) > 0 and weights or nil
    for _, purpose in ipairs(leveling and scenario.purpose_models or {}) do
        if purpose.id == "damage" and purpose.scope == "dungeon" then
            damage = purpose
            weights = weightsAtLevel(purpose.weights, bandLevel)
            scenario = purposeScenario(scenario, purpose)
            break
        end
    end
    local raceId
    for identifier, actor in pairs(scenario.personas or {}) do
        if actor[1] == race and actor[2] == faction then raceId = tonumber(identifier); break end
    end
    local isolated = copy(scenario)
    for _, reference in ipairs(scenario.reference_weapons or {}) do
        if reference[1] > level then break end
        isolated.isolated_swing_damage, isolated.isolated_swing_seconds = reference[2], reference[3]
    end
    return {
        class = className, spec = spec, phase = phase, level = level, race = race, faction = faction,
        leveling = leveling, policy = policy, weights = weights, equipment = data.equipment[className], role = profile.role,
        commonSlots = data.common_slots, feralPolicy = profile.leveling, feralDps = data.feral_uses_weapon_dps,
        phaseIndex = phaseIndex, inScope = {}, pools = {},
        referenceScenario = scorer and scorer.PersonalScenario and scorer:PersonalScenario(className, spec, scenario) or scenario,
        isolatedScenario = isolated, raceId = raceId, damage = damage, soloWeights = soloWeights,
    }
end

local function contextAtLevel(context, phase, level)
    local data = context.catalog.data
    local profile = data.profiles[context.class .. "/" .. context.spec]
    local samePhase = phase == context.phase
    local phaseIndex = samePhase and context.phaseIndex or addon:GetAvailabilityPhaseIndex(phase)
    local projected = scoringContext(data, profile, context.class, context.spec, phase, level, phaseIndex,
        context.race, context.faction)
    if context.effectEncounter then
        projected.effectEncounter, projected.effectEncounterKey = context.effectEncounter, context.effectEncounterKey
        projected.effectTarget = context.effectTarget
        projected.referenceScenario = addon.ForeverScoring:WithGearEncounter(projected.referenceScenario,
            projected.effectEncounter, context.class, level)
    end
    projected.catalog, projected.ownedFacts = context.catalog, context.ownedFacts
    projected.owned, projected.equipmentFacts, projected.guide = context.owned, context.equipmentFacts, context.guide
    projected.pending = context.pending
    projected.ownedCopies, projected.unresolvedCopies, projected.ownedLoadouts = context.ownedCopies, context.unresolvedCopies, {}
    -- Native source scope checks the content phase. Guide routes also depend on the level.
    if samePhase and not context.guide then projected.inScope = context.inScope end
    return projected
end

function rating:ResolveOwnedInventory(owned)
    local data = model()
    if not data or not owned then return nil end
    if self.snapshot == owned and self.contextData == data and self.inventory then return self.inventory end
    local checkpoint = self:GetWorkCheckpoint()
    local catalog = self:GetCatalog(data)
    local inventory
    repeat
        if self.snapshot == owned and self.contextData == data and self.inventory then return self.inventory end
        self.inventoryRequests = self.inventoryRequests or setmetatable({}, {__mode = "k"})
        local request = self.inventoryRequests[owned]
        if not request then
            request = coroutine.create(function()
                return resolveInventory(self, catalog, owned, coroutine.yield)
            end)
            self.inventoryRequests[owned] = request
        end
        local ok, result = coroutine.resume(request)
        if not ok then self.inventoryRequests[owned] = nil; error(result) end
        if coroutine.status(request) == "dead" then
            self.inventoryRequests[owned] = nil
            inventory = result
        elseif checkpoint then checkpoint() end
    until inventory
    if self.snapshot ~= owned or self.contextData ~= data or not self.inventory then
        self.snapshot, self.contextData, self.inventory, self.contexts = owned, data, inventory, {}
    end
    return self.inventory
end

function rating:GetContext(className, spec, phase, level, owned)
    local data = model()
    if not data or not owned then return nil end
    local profile = data.profiles[className .. "/" .. spec]
    if not profile then return nil end
    level = phase == "LEVELING" and level or 60
    local livePhase = addon:GetAvailabilityPhaseIndex(phase)
    local race = addon:GetPlayerRaceName()
    local faction = addon.GetPlayerFactionName and addon:GetPlayerFactionName()
    local assumptions = addon.GetEncounterAssumptions and addon:GetEncounterAssumptions() or {}
    local encounter = addon.GetEncounterSignature and addon:GetEncounterSignature() or "///"
    local key = table.concat({className, spec, phase, level, livePhase, race or "", faction or "", encounter}, "\031")
    local matches = self.snapshot == owned and self.contextData == data
    local cached = matches and self.contexts and self.contexts[key]
    if cached then
        if self.TrackSavedInventory then self:TrackSavedInventory(self.inventory) end
        return cached
    end
    local inventory = self:ResolveOwnedInventory(owned)
    if self.contexts[key] then return self.contexts[key] end
    local context = scoringContext(data, profile, className, spec, phase, level, livePhase, race, faction)
    context.effectTarget, context.effectEncounterKey = assumptions.creature, encounter
    local scorer = addon.ForeverScoring
    if scorer and scorer.WithGearEncounter then
        context.effectEncounter = copy(assumptions)
        context.referenceScenario = scorer:WithGearEncounter(context.referenceScenario, context.effectEncounter, className, level)
    end
    context.key = key
    context.owned, context.catalog, context.pending = owned, inventory.catalog, inventory.pending
    context.equipmentFacts, context.ownedFacts = inventory.equipment, inventory.byVariant
    context.wornDefenseFacts = inventory.equipment
    context.storageCopies = inventory.bySource
    context.ownedCopies, context.unresolvedCopies, context.ownedLoadouts = inventory.copies, inventory.unresolvedCopies, {}
    self.contexts[key] = context
    if self.TrackSavedInventory then self:TrackSavedInventory(inventory) end
    return context
end

function rating:GetGuideContext(className, spec, phase, level, race, faction)
    local data = model()
    local profile = data and data.profiles[className .. "/" .. spec]
    if not profile then return nil end
    level = phase == "LEVELING" and level or 60
    local phaseIndex = addon:GetAvailabilityPhaseIndex(phase)
    local key = table.concat({className, spec, phase, level, phaseIndex, race or "", faction or ""}, "\031")
    if self.guideData == data then
        for _, context in ipairs(self.guideContexts) do
            if context.key == key then return context end
        end
    end
    local catalog = self:GetCatalog(data)
    if self.guideData ~= data then
        self.guideData, self.guideContexts = data, {}
    else
        for _, context in ipairs(self.guideContexts) do
            if context.key == key then return context end
        end
    end
    local context = scoringContext(data, profile, className, spec, phase, level, phaseIndex, race, faction)
    context.key, context.catalog, context.guide = key, catalog, true
    context.ownedFacts = {}
    self.guideContexts[#self.guideContexts + 1] = context
    if #self.guideContexts > 8 then table.remove(self.guideContexts, 1) end
    return context
end

-- The browse views use the shipped ranking and share no live score caches.
function rating:PackagedGuideContext(context)
    if not context or context.packagedOnly then return context end
    local packaged = context.packagedContext
    if not packaged or packaged.packagedFrom ~= context then
        packaged = copy(context)
        packaged.packagedOnly, packaged.packagedFrom = true, context
        packaged.shortlist, packaged.phaseGuideIndex, packaged.guideChoices = nil, nil, nil
        packaged.packedGuide, packaged.coreGuide = nil, nil
        context.packagedContext = packaged
    end
    return packaged
end

local function fitsEquipment(context, item, slot, anyRace)
    if item.slot ~= slot and not (item.slot == "One Hand" and (slot == "Main Hand" or slot == "Off Hand")) then return false end
    if not permitted(item.classes, context.class) or (not anyRace and (not permitted(item.races, context.race)
        or not permitted(item.race_ids, context.raceId))) then return false end
    if slot == "Quiver" then return context.class == "Hunter" end
    local policy, weapon, armor = context.policy, item.weapon_subtype, item.armor_type
    if not permitted(policy.slot_weapon_types and policy.slot_weapon_types[slot], weapon) and weapon then return false end
    if not context.leveling then
        return contains(policy.slots, slot)
            and (not armor or contains(policy.armor_types, armor)
                or (armor == "Shield" and SHIELD_CLASSES[context.class]))
            and (not weapon or contains(policy.weapon_types, weapon))
            and (slot ~= "Two Hand" or not weapon or contains(policy.two_hand_weapon_types, weapon))
            and (slot ~= "Off Hand" or (not policy.require_shield or armor == "Shield")
                and (not weapon or item.requires_dual_wield == false or policy.dual_wield))
    end
    if not (contains(context.commonSlots, slot) or contains(policy.slots, slot)) then return false end
    if context.level < ((policy.slot_min_levels or {})[slot] or 1)
        or context.level > ((policy.slot_max_levels or {})[slot] or (context.soloAtCap and 60 or 59)) then return false end
    local equipment = context.equipment
    if armor then
        local allowed
        for _, tier in ipairs(equipment.armor_tiers or {}) do
            if context.level >= tier.level and contains(tier.types, armor) then allowed = true; break end
        end
        if not allowed then return false end
    end
    if weapon and not contains(equipment.weapon_types, weapon) then return false end
    if slot == "Two Hand" and weapon and not contains(equipment.two_hand_weapon_types, weapon) then return false end
    if RELIC_SLOTS[slot] then
        if not contains(equipment.special_slots, slot) then return false end
    end
    local locked = false
    for _, unlock in ipairs(equipment.weapon_unlocks or {}) do
        if unlock.weapon_subtype == weapon and contains(unlock.slots, item.slot) then
            locked = true
            if context.level >= unlock.min_level and permitted(unlock.specs, context.spec) then locked = false; break end
        end
    end
    if locked then return false end
    local style, dualLevel = policy.weapon_style, policy.dual_wield_level
    if slot == "Off Hand" and weapon and item.requires_dual_wield ~= false
        and (not dualLevel or context.level < dualLevel) then return false end
    if style == "shield" and (slot == "Two Hand" or (slot == "Off Hand" and armor ~= "Shield")) then return false end
    if style == "two_hand" and (slot == "Main Hand" or slot == "Off Hand") then return false end
    if style == "feral" and slot == "Off Hand" and weapon then return false end
    return not (style == "dual_wield" and slot == "Two Hand" and dualLevel and context.level >= dualLevel)
end

local function offHandType(item)
    return item.armor_type == "Shield" and "shield" or (item.weapon_subtype and "weapon" or "held")
end

local function sharesUniqueLimit(item, equipped)
    if item.id == equipped.id then return true end
    if item.unique_group_id and equipped.unique_group_id then return item.unique_group_id == equipped.unique_group_id end
    return item.unique_group and equipped.unique_group and string.lower(item.unique_group) == string.lower(equipped.unique_group)
end

function rating:GuideRankedItemFits(context, item, slot)
    return item and not item.excluded and (not item.level or item.level <= context.level)
        and fitsEquipment(context, item, slot)
end

function rating:GuideRankedPairFits(first, second)
    if not first or not second or not sharesUniqueLimit(first, second) then return true end
    local a = first.max_equipped or ((first.unique_group_id or first.unique_group) and 1) or math.huge
    local b = second.max_equipped or ((second.unique_group_id or second.unique_group) and 1) or math.huge
    return math.min(a, b) >= 2
end

local function swapCapacity(item, physical, slot, gear)
    local count, limit = 0, item.max_equipped or ((item.unique_group or item.unique_group_id) and 1)
    for key, other in pairs(gear) do
        if key ~= physical and not (slot == "Two Hand" and key == "OffHand") then
            local equipped = other.facts
            if item.id == other.entry.item_id or (equipped and sharesUniqueLimit(item, equipped)) then
                count = count + 1
                local otherLimit = equipped and equipped.max_equipped
                if otherLimit then limit = math.min(limit or otherLimit, otherLimit) end
            end
        end
    end
    return limit and limit - count or math.huge
end

local function hasTwoHander(context, gear)
    local main = gear.MainHand
    return (main and main.facts and main.facts.slot == "Two Hand")
        or (gear == context.equipmentFacts and context.owned.equippedTwoHand)
end

local function legalSwap(context, item, physical, slot, gear)
    return (slot ~= "Off Hand" or not hasTwoHander(context, gear))
        and swapCapacity(item, physical, slot, gear) > 0
end

local function isTank(context)
    return context.role == "tank" or context.spec == "Protection" or context.spec == "Feral tank"
end

local function missingArmorFor(context, item)
    return (context.weights.armor or 0) > 0 and rating:IsArmorMissing(item)
end

local function missingSwapStat(item, stat, status)
    return {status = status or "unavailable", blocker = {id = item.id, name = item.name, stat = stat},
        pending = status == "loading" and {[item.id] = true} or nil}
end

local function blockSwap(result, missing)
    result.delta, result.status, result.blocker, result.pending = nil, missing.status, missing.blocker, missing.pending
end

function rating:ReferenceWeights(context, roleOnly, guide)
    local weights, feral = context.weights, context.feralPolicy
    local ignoreDps = not context.feralDps and feral.weapon_style == "feral"
        and feral.form_level and context.level >= feral.form_level
    local ignoreDefense = roleOnly and not isTank(context)
    if not (ignoreDps or ignoreDefense) then return weights end
    local result = copy(weights)
    for stat in pairs(weights) do
        if (ignoreDps and stat == "dps") or (ignoreDefense and DEFENSIVE_STATS[stat]) then result[stat] = nil end
    end
    return result
end

local function referencePosition(slot)
    return (slot == "Main Hand" or slot == "One Hand" or slot == "Two Hand") and 16
        or slot == "Off Hand" and 17 or slot == "Ranged" and 18 or slot == "Trinket" and 13
        or slot == "Quiver" and "Quiver" or 1
end

local function score(context, item, roleOnly, guide, stats, slot)
    stats = stats or (item and item.stats)
    if not stats or item.stats_unavailable then return nil end
    local weights = rating:ReferenceWeights(context, roleOnly, guide)
    local scorer = addon.ForeverScoring
    slot = slot or item.slot
    if scorer and scorer.ReferenceItem then
        local position = referencePosition(slot)
        local scoringItem = scorer:ReferenceItem(item, stats)
        local points, _, applied = scorer.ScoreLoadout({[position] = scoringItem}, weights, {}, {},
            context.isolatedScenario or context.referenceScenario, context.raceId, context.level)
        local known = applied and applied[position]
        if not next(stats) then
            local numeric = false
            for _, rule in ipairs(item.effect_rules or {}) do
                if rule.rate_model == "unknown_per_minute" or (rule.kind ~= "situational" and known and known[rule.label]) then
                    numeric = true
                    break
                end
            end
            if not numeric then return nil end
        end
        return math.floor(points * 10000 + 0.5) / 10000, scorer:HasUnresolvedEffects(scoringItem, known)
    end
    if not next(stats) then return nil end
    local total = 0
    for stat, value in pairs(stats) do
        if not (stat == "weapon_speed" and (slot == "Ranged" or slot == "Off Hand")) then
            total = total + value * (weights[stat] or 0)
        end
    end
    return math.floor(total * 10000 + 0.5) / 10000
end

function rating:ReferenceEffectPoints(context, item, slot, total)
    if not item.effect_rules or not item.effect_rules[1] then return nil end
    local bare = copy(item)
    bare.effect_rules, bare.effects = nil, nil
    return total - (score(context, bare, nil, nil, nil, slot) or 0)
end

local function swapStats(item, link)
    if not item then return nil end
    local scoring = addon.ForeverScoring
    if scoring and link then return scoring:GetExactStats(item.id, item.stats, link) end
    return item.stats
end

local function hasUnscoredEffect(item)
    return item and not item.utility and (item.unreadable_effects or next(item.effects or {}) ~= nil)
end

local function linkEffect(instance)
    if not instance or not instance.item_link then return end
    local id = tonumber(instance.item_link:match("item:%d+:(%d+)"))
    local model = BigBiSListData.character_scoring
    local rules = model and model.enchant_rules
    local rule = rules and id and (rules[id] or rules[tostring(id)])
    return rule and not rule.temporary_weapon and rule or nil
end

local function conditionalSet(instance)
    local group = instance and instance.facts and instance.facts.effect_set
    return group and group.has_conditional_bonus
end

local function traceComparison(context, result, before, after, item, reference)
    local involved = hasUnscoredEffect(item)
    local function estimated(piece)
        local preset = context.referenceScenario and context.referenceScenario.effect_benchmark
        for _, rule in ipairs(piece and piece.effect_rules or {}) do
            if preset and rule.rates and rule.rates[preset.index] > 0 then return true end
        end
    end
    result.estimatedEffects = estimated(item)
    for _, old in ipairs(result.replacements) do
        involved = involved or hasUnscoredEffect(old.facts)
        result.estimatedEffects = result.estimatedEffects or estimated(old.facts)
    end
    for _, key in ipairs({"MainHand", "OffHand"}) do
        local previous, nextItem = before[key], after[key]
        if previous and previous.entry and previous.entry.temporaryEnchant
            or nextItem and nextItem.entry and nextItem.entry.temporaryEnchant then
            involved, result.estimatedEffects = true, true
            break
        end
    end
    if not involved then
        for _, key in ipairs({"MainHand", "OffHand"}) do
            if before[key] ~= after[key] and (linkEffect(before[key]) or linkEffect(after[key])) then
                involved, result.estimatedEffects = true, true
                break
            end
        end
    end
    if not involved and (before.MainHand ~= after.MainHand or before.OffHand ~= after.OffHand
        or before.Ranged ~= after.Ranged) then
        for _, instance in pairs(after) do
            if conditionalSet(instance) then involved = true; break end
        end
    end
    result.comparisonTrace = {context = context, before = before, after = after, reference = reference, hasEffects = involved}
end

local comparisonScore, comparisonLoadouts
local attackGroups = {
    strength = "melee_power", attack_power = "melee_power", ranged_attack_power = "ranged_power",
    crit_percent = "crit", physical_crit_percent = "crit", melee_crit_percent = "crit",
    ranged_crit_percent = "crit", spell_crit_percent = "crit",
    hit_percent = "hit", physical_hit_percent = "hit", melee_hit_percent = "hit",
    ranged_hit_percent = "hit", spell_hit_percent = "hit",
}

local function reviewedSchoolTradeoff(result, changes, weights, scenario)
    local bounds = scenario.school_bounds
    local trace = result.comparisonTrace
    local assumptions = addon:GetEncounterAssumptions()
    if not bounds or trace.hasEffects or result.estimatedEffects or assumptions.targets == "multiple" or assumptions.duration then return end
    local function changesSet(gear, other)
        for slot, item in pairs(gear) do
            if item ~= other[slot] and (item.facts.set_id or item.facts.effect_set) then return true end
        end
    end
    if changesSet(trace.before, trace.after) or changesSet(trace.after, trace.before) then return end
    local low, high, school = 0, 0, false
    for stat, amount in pairs(changes) do
        if math.abs(amount) > 0.000001 then
            local range = bounds[stat]
            if range then school = true
            elseif stat == "intellect" then range = {0, 0.6}
            elseif stat == "spell_damage" or stat == "spell_power" then range = {1, 1}
            elseif (weights[stat] or 0) ~= 0 or attackGroups[stat] then return end
            if range then
                low = low + amount * range[amount > 0 and 1 or 2]
                high = high + amount * range[amount > 0 and 2 or 1]
            end
        end
    end
    return school and (result.delta > 0 and low > 0 or result.delta < 0 and high < 0)
end

local function unboundedStatTradeoff(result, changes, weights, scenario, oldLoadout, newLoadout)
    if result.conditional or not finite(result.delta) then return end
    local trace = result.comparisonTrace
    local active = trace.active or trace.context.activeBuild
    local positive, negative = false, false
    for stat, amount in pairs(changes) do
        local relevant = attackGroups[stat] or stat == "agility" and scenario.agility_conversion
            or stat == "intellect" and scenario.intellect_crit
        if relevant or (weights[stat] or 0) ~= 0 or active and (stat == "intellect" or stat == "spirit") then
            positive, negative = positive or amount > 0, negative or amount < 0
        end
    end
    if not (positive and negative or trace.hasEffects or result.estimatedEffects) then return end

    local points = result.contributions
    if not points then
        local before, after = comparisonLoadouts(trace, oldLoadout, newLoadout)
        local score = comparisonScore(trace)
        local _, _, _, _, oldPoints = score(before, true)
        local _, _, _, _, newPoints = score(after, true)
        points = addon.ForeverScoring:StatDifferences(oldPoints, newPoints)
    end
    local groupPoints = {}
    local equivalentAttackPower = weights.attack_power and weights.strength == 2 * weights.attack_power
    local sameSpellPower = weights.spell_damage == weights.spell_power and (weights.spell_damage or 0) > 0
    local matchingSchool
    if sameSpellPower then
        for _, school in pairs(TOOLTIP_SCHOOLS) do
            if weights[school] == weights.spell_damage then matchingSchool = school; break end
        end
    end
    for stat, pointsForStat in pairs(points) do
        local group = equivalentAttackPower and stat == "strength" and "attack_power"
            or sameSpellPower and (stat == "spell_damage" or stat == matchingSchool) and "spell_power" or stat
        groupPoints[group] = (groupPoints[group] or 0) + pointsForStat
    end
    positive, negative = false, false
    for _, pointsForGroup in pairs(groupPoints) do
        positive = positive or pointsForGroup > 0.000001
        negative = negative or pointsForGroup < -0.000001
    end
    return positive and negative
end

local function rotationStatsChanged(changes, alternatives)
    for _, weights in ipairs(alternatives) do
        for stat in pairs(weights) do
            if math.abs(changes[stat] or 0) > 0.000001 then return true end
        end
    end
end

local function qualifyAttackStats(result, oldLoadout, newLoadout)
    local trace = result and result.comparisonTrace
    if not trace then return end
    local scenario = trace.active and trace.active.scenario or trace.context.referenceScenario
    local crit = scenario.unpriced_crit and scenario.crit_shares
    local weights, level = trace.active and trace.active.weights or trace.context.weights, trace.context.level
    local ranged = scenario.unpriced_ranged_hit and (weights.hit_percent or 0) > 0
    local agility, shares = scenario.agility_conversion, scenario.crit_shares
    local hybrid = agility and shares.physical and shares.spell
    local calibratedAgility = agility and level == 60 and scenario.reference_ranks and weights.agility
    local sensitivity = scenario.crit_sensitivity
    local spellDamageSensitivity = scenario.spell_damage_sensitivity
    local uncertainStats = scenario.uncertain_stats
    local patchUncertainty = scenario.patch_uncertain_stats
    local unbounded = scenario.provisional_weights or scenario.unbounded_attack_tradeoffs
    if not (crit or ranged or hybrid or calibratedAgility or sensitivity or spellDamageSensitivity
        or uncertainStats or unbounded or patchUncertainty) then return end
    local step = rating.work and rating.work.stepReserveMs and rating:GetWorkCheckpoint()
    if step then step(.16) end
    local changes = {}
    local function accumulate(gear, other, sign)
        for slot, instance in pairs(gear) do
            if instance ~= other[slot] then
                local stats = addon.ForeverScoring.NormalizeStats(swapStats(instance.facts, instance.item_link))
                for stat, value in pairs(stats) do changes[stat] = (changes[stat] or 0) + sign * value end
            end
        end
    end
    accumulate(trace.before, trace.after, -1)
    accumulate(trace.after, trace.before, 1)
    local general = changes.crit_percent or 0
    local agilityChange = changes.agility or 0
    local agilityCrit = agility and agility.crit[level] / 10000 or 0
    local physical = (changes.physical_crit_percent or 0) + agilityChange * agilityCrit
    local spell = changes.spell_crit_percent or 0
    local melee = changes.melee_crit_percent or 0
    local shots = changes.ranged_crit_percent or 0
    if scenario.spell_crit_from_intellect then
        spell = spell + (changes.intellect or 0) * scenario.spell_crit_from_intellect[level] / 10000
    end
    local unknownCrit = crit and ((crit.melee and math.abs(general + physical + melee) > 0.000001)
        or (crit.ranged and math.abs(general + physical + shots) > 0.000001)
        or (crit.physical and not (crit.melee or crit.ranged) and math.abs(general + physical) > 0.000001)
        or (crit.spell and math.abs(general + spell) > 0.000001))
    local function couldReverse(adjustment)
        return result.delta and result.delta ~= 0 and result.delta * (result.delta + adjustment) <= 0
    end
    local critWeight = weights.crit_percent or 0
    if unknownCrit then
        result.attackUncertainty = "Threat crit unmodeled"
    elseif ranged and math.abs(changes.ranged_hit_percent or 0) > 0.000001 then
        result.attackUncertainty = "Ranged hit unmodeled"
    elseif hybrid then
        local physicalChange = physical + melee
        local assumed = physicalChange * shares.physical + spell * shares.spell
        if couldReverse((physicalChange - assumed) * critWeight) or couldReverse((spell - assumed) * critWeight) then
            result.attackUncertainty = "Crit weighting varies"
        end
    end
    if not result.attackUncertainty and sensitivity then
        local change = general + physical * (shares.physical or 0) + spell * (shares.spell or 0)
            + melee * (shares.melee or 0) + shots * (shares.ranged or 0)
        if couldReverse(change * (sensitivity - critWeight)) then result.attackUncertainty = "Crit weighting varies" end
    end
    if not result.attackUncertainty and calibratedAgility and agilityChange ~= 0 then
        local meleePower = agility.attack_power + (agility.cat_level and level >= agility.cat_level and agility.cat_attack_power or 0)
        local meleeWeight = (weights.attack_power or 0) - (agility.separate_melee_ap and (weights.ranged_attack_power or 0) or 0)
        local converted = agilityCrit * (shares.physical or 0) * critWeight
            + meleePower * meleeWeight + agility.ranged_attack_power * (weights.ranged_attack_power or 0)
            + agility.armor * (weights.armor or 0)
        if couldReverse(agilityChange * (calibratedAgility - converted)) then
            result.attackUncertainty = "Agility weighting varies"
        end
    end
    if spellDamageSensitivity and trace.reference ~= "owned" and finite(result.delta)
        and rotationStatsChanged(changes, spellDamageSensitivity) then
        local before, after = comparisonLoadouts(trace, oldLoadout, newLoadout)
        local active = trace.active or trace.context.activeBuild
        local variants = copy(scenario)
        variants.weight_alternatives = spellDamageSensitivity
        local reversal, delta = addon.ForeverScoring:SwapDependsOnWeights(before, after, weights,
            active and active.profile.operations or {}, active and active.ranks or {}, variants,
            active and active.race or trace.context.raceId, level, result.delta)
        if reversal then
            result.attackUncertainty = "Spell damage value varies with rotation"
            result.alternativeGain = delta > 0 or nil
        end
    end
    for stat, reason in pairs(uncertainStats or {}) do
        if not result.attackUncertainty and math.abs(changes[stat] or 0) > 0.000001 then
            result.attackUncertainty = reason
        end
    end
    local patchReason
    if not result.attackUncertainty and patchUncertainty then
        for stat, reason in pairs(patchUncertainty) do
            if math.abs(changes[stat] or 0) > 0.000001 then
                patchReason = reason
                break
            end
        end
    end
    if not result.attackUncertainty and (patchReason or unbounded)
        and unboundedStatTradeoff(result, changes, weights, scenario, oldLoadout, newLoadout)
        and (patchReason or not reviewedSchoolTradeoff(result, changes, weights, scenario)) then
        result.attackUncertainty = patchReason
            or (trace.context.leveling and "Leveling stat weights uncertain" or "Pre-Raid stat weights uncertain")
    end
    if result.attackUncertainty then result.conditional = true end
end

local function applyMissingBuild(result, missing)
    if not result or not missing then return end
    result.buildUnavailable = missing
    if missing ~= "talents" or not result.estimatedEffects then
        result.conditional = true
        -- Keep the legal equipped comparison as qualified evidence. Losing it
        -- here hid every bag upgrade on a newer client, even with complete facts.
        result.equippedComparison = result.equipSwap or result.equippedComparison
        result.equipSwap, result.equipNow = nil, nil
        if result.equippedComparison then
            result.equippedComparison.conditional = true
            result.equippedComparison.buildUnavailable = missing
        end
    end
    for _, evaluation in ipairs(result.purposes or {}) do
        applyMissingBuild(evaluation.result, missing)
        evaluation.confidence = "conditional"
    end
end

local function loadoutItem(scorer, instance, step)
    local facts, link = instance.facts, instance.item_link
    local temporary = instance.entry and instance.entry.temporaryEnchant
    local known = instance.referenceItem
    if known and known.facts == facts and known.link == link and known.temporary == temporary
        and known.revision == scorer.revision then return known.item end
    if step then step(.08) end
    local stats, unknown, enchants = swapStats(facts, link)
    if not stats then return end
    local item = scorer:ReferenceItem(facts, stats, enchants, temporary)
    if not unknown then
        instance.referenceItem = {facts = facts, link = link, temporary = temporary, revision = scorer.revision, item = item}
    end
    return item, unknown
end

local function scoringLoadout(scorer, gear)
    local loadout, uncertain = {}, {}
    local step = rating.work and rating.work.stepReserveMs and rating:GetWorkCheckpoint()
    for _, definition in ipairs(scoringSlots(gear)) do
        local instance = gear[definition.key]
        if instance and instance.facts then
            local position = definition.inventorySlotId
            loadout[position], uncertain[position] = loadoutItem(scorer, instance, step)
        end
    end
    return loadout, uncertain
end

function rating:ReferenceLoadout(context, gear, roleOnly, includeBreakdown, prefix)
    local scorer = addon.ForeverScoring
    if not (scorer and scorer.ReferenceItem) then return nil end
    -- Tank role weights are identical to their full purpose weights. Reuse the
    -- same evaluation for contribution grading instead of scoring it twice.
    if roleOnly and isTank(context) then roleOnly = nil end
    local memo, memoKey, pair
    if not includeBreakdown then
        local observed = context.catalog and context.catalog.observedVersion or 0
        memo = context.loadoutMemo
        if not memo or memo.context ~= context or memo.revision ~= scorer.revision or memo.observed ~= observed or memo.serial >= 1024 then
            memo = {context = context, revision = scorer.revision, observed = observed, values = {}, order = {}, next = 1, pieces = {}, serial = 0}
            context.loadoutMemo = memo
        end
        -- A pair search owns its gear table. All but the two changing
        -- slots retain their identities for the lifetime of this memo.
        if prefix and prefix.gear == gear and not roleOnly then pair = prefix.pair end
        local reuse = pair and pair.memo == memo
        local pieces = reuse and pair.pieces or {roleOnly and "role" or "full"}
        local slots = reuse and pair.slots or scoringSlots(gear)
        for index, definition in ipairs(slots) do
            local instance = gear[definition.key]
            -- Stringify each identity once instead of once per ordered pair.
            local identity = "0"
            if instance and instance.facts then
                local variants = memo.pieces[instance.facts]
                if not variants then variants = {}; memo.pieces[instance.facts] = variants end
                local link = instance.item_link or ""
                if instance.entry and instance.entry.temporaryEnchant then
                    link = link .. "\031" .. instance.entry.temporaryEnchant.key
                end
                identity = variants[link]
                if not identity then memo.serial = memo.serial + 1; identity = tostring(memo.serial); variants[link] = identity end
            end
            pieces[reuse and pair.indices[index] or index + 1] = identity
        end
        if pair and not reuse then
            pair.memo, pair.pieces, pair.slots, pair.indices = memo, pieces, {}, {}
            pair.order = nil
            for index, definition in ipairs(slots) do
                if prefix[definition.inventorySlotId] then
                    pair.slots[#pair.slots + 1] = definition
                    pair.indices[#pair.indices + 1] = index + 1
                end
            end
        end
        memoKey = table.concat(pieces, "\031")
        local known = memo.values[memoKey]
        if known then return known[1], known[2], known[3] end
    end
    local loadout, uncertain
    if pair and pair.order then
        -- Build a fresh ordered table, including sparse slots. Pending
        -- stats and unknown enchants must still take the full path.
        local step = rating.work and rating.work.stepReserveMs and rating:GetWorkCheckpoint()
        loadout, uncertain = {}, {}
        for _, position in ipairs(pair.order) do
            local item = pair.fixed[position]
            if item then
                loadout[position], uncertain[position] = item, pair.flags[position]
            else
                local instance = gear[pair.keys[position]]
                if instance and instance.facts then
                    loadout[position], uncertain[position] = loadoutItem(scorer, instance, step)
                end
            end
        end
    else
        loadout, uncertain = scoringLoadout(scorer, gear)
        if pair then
            pair.order, pair.fixed, pair.flags, pair.keys = {}, {}, {}, {}
            for _, definition in ipairs(scoringSlots(gear)) do
                local position = definition.inventorySlotId
                if prefix[position] or gear[definition.key] then
                    pair.order[#pair.order + 1] = position
                    if not prefix[position] and loadout[position] and not uncertain[position] then
                        pair.fixed[position], pair.flags[position] = loadout[position], uncertain[position]
                    else
                        pair.keys[position] = definition.key
                    end
                end
            end
        end
    end
    local active = context.activeBuild
    local operations = active and active.profile.operations or {}
    local ranks = active and active.ranks or {}
    local total, _, applied, _, breakdown = scorer.ScoreLoadout(loadout, self:ReferenceWeights(context, roleOnly), operations,
        ranks, context.referenceScenario, context.raceId, context.level, includeBreakdown, nil, not includeBreakdown, prefix)
    for position, item in pairs(loadout) do
        uncertain[position] = uncertain[position] or scorer:HasUnresolvedEffects(item, applied and applied[position])
    end
    if memo then
        local prior = memo.order[memo.next]
        if prior then memo.values[prior] = nil end
        memo.order[memo.next], memo.next = memoKey, memo.next % 256 + 1
        memo.values[memoKey] = {total, uncertain, loadout}
    end
    return total, uncertain, loadout, breakdown
end

local function roleScore(context, gear)
    local total = rating:ReferenceLoadout(context, gear, true)
    if total then return total end
    total = 0
    for _, instance in pairs(gear) do
        if instance.facts then
            local stats = swapStats(instance.facts, instance.item_link)
            total = total + (score(context, instance.facts, true, nil, stats) or 0)
        end
    end
    return total
end

local function setRoleChange(context, result, previous, retained, proposed)
    local before = roleScore(context, previous)
    result.roleDelta = roleScore(context, proposed) - before
    result.roleDisplaced = math.max(0, before - roleScore(context, retained))
end

comparisonScore = function(trace, scenario)
    local context, active, scorer = trace.context, trace.active or trace.context.activeBuild, addon.ForeverScoring
    local weights = trace.active and trace.active.weights or rating:ReferenceWeights(context)
    -- Comparison explanations use the final stat breakdown, caps, sets
    -- and effects. No caller reads the marginal points for each talent.
    return function(gear, breakdown, evidence)
        return scorer.ScoreLoadout(gear, weights, active and active.profile.operations or {}, active and active.ranks or {},
            scenario or (active and active.scenario or context.referenceScenario), active and active.race or context.raceId,
            context.level, breakdown, evidence, true)
    end
end

comparisonLoadouts = function(trace, before, after)
    local scorer = addon.ForeverScoring
    return before or trace.scoredBefore or scoringLoadout(scorer, trace.before),
        after or trace.scoredAfter or scoringLoadout(scorer, trace.after)
end

local function blockStats(gear)
    local chance, value = 0, 0
    for _, piece in pairs(gear) do
        local stats = piece.facts and piece.facts.stats or {}
        chance = chance + (stats.block_percent or (stats.block_rating or 0) / 5)
        value = value + (stats.block_value or 0)
    end
    return chance, value
end

local function qualifyShieldBlock(result)
    local trace = result and result.comparisonTrace
    if not trace or not result.delta then return end
    local scenario = trace.active and trace.active.scenario or trace.context.referenceScenario
    if not scenario.shield_block and not scenario.block_threat_unmodeled then return end
    local oldOff, newOff = trace.before.OffHand, trace.after.OffHand
    local oldShield = oldOff and oldOff.facts and oldOff.facts.armor_type == "Shield" and oldOff
    local newShield = newOff and newOff.facts and newOff.facts.armor_type == "Shield" and newOff
    if not oldShield and not newShield then return end
    local oldChance, oldValue = blockStats(trace.before)
    local newChance, newValue = blockStats(trace.after)
    if oldShield == newShield and oldChance == newChance and oldValue == newValue then return end
    if scenario.block_threat_unmodeled then
        result.conditional = true
        result.purposeUncertainty = "Block-triggered threat and resource returns could change the result."
        return
    end
    local incomplete = oldShield and oldChance > 0 and missingShieldValue(oldShield.facts) and oldShield
        or newShield and newChance > 0 and missingShieldValue(newShield.facts) and newShield
    if incomplete then
        blockSwap(result, missingSwapStat(incomplete.facts, "Block Value", incomplete.status))
        return
    end
    local before, after = comparisonLoadouts(trace)
    local unblocked = copy(scenario)
    unblocked.no_blocks = true
    local score = comparisonScore(trace, unblocked)
    local context = trace.context
    local revision = addon.ForeverScoring.revision
    local cache = context.unblockedBaselines
    if not cache or cache.revision ~= revision then
        cache = {revision = revision, values = setmetatable({}, {__mode = "k"})}
        context.unblockedBaselines = cache
    end
    local baseline = cache.values[trace.before]
    if not baseline or baseline.active ~= trace.active then
        baseline = {active = trace.active, value = score(before)}
        cache.values[trace.before] = baseline
    end
    local withoutBlocks = score(after) - baseline.value
    -- Compare the usual number of blockable attacks with none and twice as many.
    -- The second case represents taking swings from multiple melee enemies.
    local moreBlocks = result.delta + (result.delta - withoutBlocks)
    if result.delta * withoutBlocks < -0.000001 then
        result.blockReversal = "Against attacks you can't block, the other setup wins."
    elseif result.delta * moreBlocks < -0.000001 then
        result.blockReversal = "When tanking several melee enemies, the other setup wins."
    end
    result.conditional = result.conditional or result.blockReversal ~= nil
end

local function qualifyUnknownRate(result, before, after, scenario)
    local rules, exclusive = {}, {}
    local function collect(loadout, sign)
        for position = 1, 18 do
            local item = loadout[position]
            for _, rule in ipairs(item and item.effect_rules or {}) do
                if rule.rate_model == "unknown_per_minute" then
                    local key = rule.review or rule.key or tostring(rule.spell_id)
                    local found = rules[key]
                    if found then found.sign = found.sign + sign
                    else rules[key] = {sign = sign, rule = rule, item = item} end
                end
            end
        end
    end
    collect(before, -1)
    collect(after, 1)
    for key, entry in pairs(rules) do
        if entry.sign ~= 0 then exclusive[#exclusive + 1] = key end
    end
    table.sort(exclusive)
    local target = scenario.target_family
    local label = target and (target:sub(1, 1):upper() .. target:sub(2)) or "ordinary"
    local reasons = {}
    for _, key in ipairs(exclusive) do
        local entry = rules[key]
        local rule, item, sign = entry.rule, entry.item, entry.sign
        local trial = copy(scenario)
        trial.effective_proc_rates = copy(scenario.effective_proc_rates or {})
        trial.effective_proc_rates[key] = 1
        local value = comparisonScore(result.comparisonTrace, trial)
        -- Damage per effective proc is additive in either legal setup.
        local slope = (value(after) - value(before) - result.delta) / sign
        if slope > 0.000001 then
            local needed = math.max(0, -result.delta / (sign * slope))
            if not result.procBreakEven or needed > 0 then
                result.procBreakEven = {spell = rule.spell_id, rate = needed, target = target,
                    pointsPerProcMinute = slope, incoming = sign > 0}
            end
            if needed > 0.000001 then
                reasons[#reasons + 1] = string.format("%s pulls ahead above %.3f effective procs/min against %s targets.",
                    item.name or rule.spell_name, needed, label)
            elseif math.abs(result.delta) <= 0.000001 then
                reasons[#reasons + 1] = string.format("Any positive proc rate favors %s against %s targets.",
                    item.name or rule.spell_name, label)
            end
        end
    end
    if #reasons > 0 then
        reasons[#reasons + 1] = #exclusive == 1 and "Forever rate unknown."
            or "Forever rates unknown. Each threshold assumes zero procs from the other item."
        result.procReversal = table.concat(reasons, " ")
        result.conditional = true
    end
end

local function qualifyProcSwap(result)
    local trace = result.comparisonTrace
    if not trace or not trace.hasEffects or not result.delta then return end
    local unknown, strikeWindow, temporaryWeapon, unreadableTemporary
    local function measured(instance)
        local result = conditionalSet(instance)
        for _, rule in ipairs(instance and instance.facts and instance.facts.effect_rules or {}) do
            if rule.ppm_range or rule.chance_range or rule.chance_target_family or rule.damage_target_family
                or rule.charge_actions or rule.rate_model == "unknown_per_minute"
                or rule.kind == "passive_stats" and rule.target_family then result = true end
            unknown = unknown or rule.rate_model == "unknown_per_minute"
            strikeWindow = strikeWindow or rule.kind == "attack_window"
        end
        local enchant = linkEffect(instance)
        local temporary = instance and instance.entry and instance.entry.temporaryEnchant
        temporaryWeapon = temporaryWeapon or temporary
        unreadableTemporary = unreadableTemporary or temporary and temporary.unreadable
        return result or enchant and enchant.ppm_range
    end
    local changed, weaponChange
    for _, definition in ipairs(addon.equipmentSlots) do
        local key = definition.key
        local before, after = trace.before[key], trace.after[key]
        if before ~= after then
            local previous, nextItem = measured(before), measured(after)
            changed = changed or previous or nextItem
            weaponChange = weaponChange or key == "MainHand" or key == "OffHand" or key == "Ranged"
        elseif key == "MainHand" or key == "OffHand" then measured(after) end
    end
    if weaponChange and not changed and not strikeWindow then
        for _, instance in pairs(trace.after) do
            if conditionalSet(instance) then changed = true; break end
        end
    end
    if not changed and not temporaryWeapon and not (weaponChange and strikeWindow) then return end
    if unreadableTemporary then
        result.conditional = true
        result.purposeUncertainty = result.purposeUncertainty or "Temporary weapon enchant contribution unavailable."
    end
    local context, active = trace.context, trace.active or trace.context.activeBuild
    local before, after = comparisonLoadouts(trace)
    local scenario = active and active.scenario or context.referenceScenario
    if unknown then qualifyUnknownRate(result, before, after, scenario) end
    if result.procReversal then return end
    result.procReversal = addon.ForeverScoring:ProcReversal(before, after,
        active and active.weights or rating:ReferenceWeights(context), active and active.profile.operations or {},
        active and active.ranks or {}, scenario,
        active and active.race or context.raceId, context.level, result.delta)
    result.conditional = result.conditional or result.procReversal ~= nil
end

local function weightReversal(trace, delta, baselines)
    local context = trace.context
    if not context.referenceScenario.weight_alternatives or delta == 0 then return end
    local before, after = comparisonLoadouts(trace)
    local active = context.activeBuild
    local _, alternative = addon.ForeverScoring:SwapDependsOnWeights(before, after, rating:ReferenceWeights(context),
        active and active.profile.operations or {}, active and active.ranks or {}, context.referenceScenario, context.raceId,
        context.level, delta, baselines)
    return alternative
end

local HIT_CAPS = {
    hit_percent = "Hit", melee_hit_percent = "melee Hit", ranged_hit_percent = "ranged Hit",
    spell_hit_percent = "spell Hit", offhand_hit_percent = "dual-wield Hit", expertise = "Expertise",
}

local function hitCapNotes(raw, before, after)
    local notes = {}
    for _, channel in ipairs({"ranged_hit_percent", "melee_hit_percent", "spell_hit_percent", "offhand_hit_percent",
        "hit_percent"}) do
        local old, new = before[channel], after[channel]
        local change = (raw[channel] or 0) + (channel ~= "hit_percent" and (raw.hit_percent or 0) or 0)
        if channel == "ranged_hit_percent" or channel == "melee_hit_percent" or channel == "offhand_hit_percent" then
            change = change + (raw.physical_hit_percent or 0)
        end
        if channel == "offhand_hit_percent" then change = change + (raw.melee_hit_percent or 0) end
        if old and new and (math.abs(change) > 0.000001 or math.abs(old.minimum - new.minimum) > 0.000001
            or math.abs(old.maximum - new.maximum) > 0.000001) then
            local label = HIT_CAPS[channel] .. " cap"
            local oldCapped = old.minimum >= old.cap - 0.000001
            local newCapped = new.minimum >= new.cap - 0.000001
            if oldCapped and newCapped then
                notes[#notes + 1] = "Both reach the " .. label
            elseif oldCapped then
                notes[#notes + 1] = "The baseline reaches the " .. label
            elseif newCapped then
                notes[#notes + 1] = "This swap reaches the " .. label
            elseif old.maximum > old.cap + 0.000001 or new.maximum > new.cap + 0.000001 then
                notes[#notes + 1] = "Some " .. HIT_CAPS[channel] .. " is above the cap"
            end
        end
    end
    return notes
end

local function expertiseCap(raw, points, before, after, delta)
    local old, new = before.expertise, after.expertise
    if not (old and new and (raw.expertise or 0) * delta < -0.000001) then return end
    if math.abs(points.expertise or 0) < 0.000001 and old.minimum >= old.cap - 0.000001
        and new.minimum >= new.cap - 0.000001 then return "Both reach the Expertise cap" end
    local losing = delta > 0 and old or new
    if losing.maximum > losing.cap + 0.000001 then return "Some Expertise is above the cap" end
end

local function derivedChanges(before, after)
    local changes, seen = {}, {}
    local function add(key, entry)
        if seen[key] then return end
        seen[key] = true
        local old, new = before[key], after[key]
        local amount = (new and new.amount or 0) - (old and old.amount or 0)
        local points = (new and new.points or 0) - (old and old.points or 0)
        if math.abs(amount) > 0.000001 or math.abs(points) > 0.000001 then
            changes[#changes + 1] = {source = entry.source, target = entry.target, stat = entry.stat,
                amount = amount, points = points}
        end
    end
    for key, entry in pairs(before) do add(key, entry) end
    for key, entry in pairs(after) do add(key, entry) end
    return changes
end

local function changedSets(before, after)
    local changes, ignore = {}, {}
    local function add(bonuses, other, gained)
        for key, bonus in pairs(bonuses) do
            if not other[key] then
                ignore[key] = true
                if bonus.name then
                    changes[#changes + 1] = {gained = gained, name = bonus.pieces .. "-piece " .. bonus.name .. " bonus"}
                end
            end
        end
    end
    add(after, before, true)
    add(before, after, false)
    table.sort(changes, function(a, b)
        if a.gained ~= b.gained then return a.gained end
        return a.name < b.name
    end)
    return changes, ignore
end

local function effectConcern(item, label)
    local kind = label and label:match("^([^:]+):")
    kind = kind and kind:lower()
    local effect = kind == "chance on hit" and "chance-on-hit effect" or kind == "use" and "on-use effect"
        or (kind == "set" or label == "Set bonuses") and "set bonus" or "equip effect"
    local name = label and label:match("^[^:]+:%s*([^%d].-)%.$")
    if name and #name <= 32 then effect = name end
    return (item.name or "This item") .. "'s " .. effect .. " could change the result."
end

local function effectChanges(before, after, beforeApplied, afterApplied)
    local changes, unknown, seen = {}, {}, {}
    local oldWithout, newWithout
    local function remove(gear, other, applied, otherApplied, gained)
        local without
        for position = 1, 18 do
            local item, partner = gear[position], other[position]
            local known = applied[position] or {}
            local otherKnown = otherApplied[position] or {}
            local worn = item and item ~= partner
            if worn and not item.utility then
                for _, label in ipairs(item.effects or {}) do
                    local concern = effectConcern(item, label)
                    if not known[label] and not seen[concern] then unknown[#unknown + 1], seen[concern] = concern, true end
                end
                for _, label in ipairs(item.missing_effects or {}) do
                    local concern = effectConcern(item, label)
                    if not seen[concern] then unknown[#unknown + 1], seen[concern] = concern, true end
                end
            end
            if item and item.effect_rules then
                local kept = {}
                local removed
                for _, rule in ipairs(item.effect_rules) do
                    local value, previous = known[rule.label], otherKnown[rule.label]
                    local weaponSlot = type(value) == "table" and (value.weapon_slot or position)
                    local revalued = type(value) == "table" and (type(previous) ~= "table"
                        or value.per_minute ~= previous.per_minute or value.uptime ~= previous.uptime
                        or (rule.kind == "extra_attack" and gear[weaponSlot] ~= other[weaponSlot]))
                    if value and rule.kind ~= "situational" and (worn or revalued) then
                        local name = rule.spell_name or rule.label
                        changes[#changes + 1] = {gained = gained, name = name, retained = not worn, rule = rule}
                        removed = true
                    else
                        kept[#kept + 1] = rule
                    end
                end
                if removed then
                    without = without or copy(gear)
                    without[position] = copy(item)
                    without[position].effect_rules = kept
                end
            end
        end
        return without
    end
    newWithout = remove(after, before, afterApplied, beforeApplied, true)
    oldWithout = remove(before, after, beforeApplied, afterApplied, false)
    return changes, unknown, oldWithout, newWithout
end

local function explainedResult(swap)
    local result = swap and (swap.forecast or swap)
    if not result then return end
    if result.status == "best_owned" then return result.ownedAlternative end
    if result.status ~= "equipped" then return result end
end

-- Prepare the traces used by the displayed verdicts.
function rating:GetSwapExplanation(swap, readyOnly)
    local evaluated = swap and (swap.forecast or swap)
    if evaluated and not readyOnly then
        for _, purpose in ipairs(evaluated.purposes or {}) do self:GetSwapExplanation(purpose.result) end
        for _, build in ipairs(evaluated.buildOutcomes or {}) do self:GetSwapExplanation(build.result) end
        if evaluated.threatAdvice then self:GetSwapExplanation(evaluated.threatAdvice) end
    end
    local result = explainedResult(swap)
    local trace = result and result.comparisonTrace
    if not trace or not finite(result.delta) then return end
    if trace.explanation ~= nil or readyOnly then return trace.explanation or nil end
    local before, after = comparisonLoadouts(trace)
    local scoreGear = comparisonScore(trace)
    local oldEvidence, newEvidence = {sets = {}, caps = {}, derived = {}}, {sets = {}, caps = {}, derived = {}}
    local checkpoint = self:GetWorkCheckpoint()
    if checkpoint then checkpoint() end
    local oldScore, _, oldApplied, _, oldPoints = scoreGear(before, true, oldEvidence)
    if checkpoint then checkpoint() end
    local newScore, _, newApplied, _, newPoints = scoreGear(after, true, newEvidence)
    if math.abs(newScore - oldScore - result.delta) > 0.000001 then
        trace.explanation = false
        return
    end
    local scorer = addon.ForeverScoring
    local points = scorer:StatDifferences(oldPoints, newPoints)
    local raw, oldStats, newStats = {}, {}, {}
    local function addChanges(gear, other, values, sign)
        for position, item in pairs(gear) do
            if item ~= other[position] then
                for stat, amount in pairs(scorer.NormalizeStats(item.stats)) do
                    values[stat] = (values[stat] or 0) + amount
                    raw[stat] = (raw[stat] or 0) + sign * amount
                end
            end
        end
    end
    addChanges(after, before, newStats, 1)
    addChanges(before, after, oldStats, -1)
    local sets, ignored = changedSets(oldEvidence.sets, newEvidence.sets)
    local effects, unknown, beforeWithout, afterWithout
    if trace.hasEffects or next(oldApplied) or next(newApplied) then
        effects, unknown, beforeWithout, afterWithout = effectChanges(before, after, oldApplied, newApplied)
    end
    local mechanic
    local function decides(deltaWithout)
        return math.abs(result.delta) > 0.000001 and result.delta * deltaWithout <= 0
    end
    if #sets > 0 and decides(scoreGear(after, false, {ignoreSets = ignored}) - scoreGear(before, false, {ignoreSets = ignored})) then
        mechanic = {kind = "set", changes = sets}
    elseif (beforeWithout or afterWithout)
        and decides(scoreGear(afterWithout or after) - scoreGear(beforeWithout or before)) then
        mechanic = {kind = "effect", changes = effects}
    end
    local caps = hitCapNotes(raw, oldEvidence.caps, newEvidence.caps)
    local expertise = expertiseCap(raw, points, oldEvidence.caps, newEvidence.caps, result.delta)
    if expertise then caps[#caps + 1] = expertise end
    trace.explanation = {raw = raw, before = oldStats, after = newStats, points = points, mechanic = mechanic,
        sets = sets, unknown = unknown, caps = caps, cap = caps[1], derived = derivedChanges(oldEvidence.derived, newEvidence.derived)}
    return trace.explanation
end

function rating:SwapExplanationPending(swap, effects)
    local evaluated = swap and (swap.forecast or swap)
    if evaluated then
        for _, purpose in ipairs(evaluated.purposes or {}) do
            if self:SwapExplanationPending(purpose.result, effects) then return true end
        end
        for _, build in ipairs(evaluated.buildOutcomes or {}) do
            if self:SwapExplanationPending(build.result, effects) then return true end
        end
        if self:SwapExplanationPending(evaluated.threatAdvice, effects) then return true end
    end
    local result = explainedResult(swap)
    local trace = result and result.comparisonTrace
    if not trace or not finite(result.delta) then return end
    return trace.explanation == nil or effects and trace.hasEffects and not trace.effectLines
end

function rating:QueueSwapExplanation(swap, priority, isCurrent, onReady, effects)
    if not self:SwapExplanationPending(swap, effects) then return end
    local revision = addon.ForeverScoring.revision
    local function current()
        return revision == addon.ForeverScoring.revision and isCurrent()
    end
    local job = self:QueueWork(priority, function()
        self:GetSwapExplanation(swap)
        if effects then self:EffectComparisonLines(swap) end
    end, current, function()
        if current() then onReady() end
    end)
    return self:TagWork(job, "comparison explanation", "hover or inspector", effects and "effects" or "stats")
end

function rating:WithCharacterBuild(context, live)
    if context.activeBuild or context.purpose or context.publishedBuild then return context, context.missingBuild end
    local scorer = addon.ForeverScoring
    if not (scorer and scorer.ReferenceItem and (context.leveling or context.phase == "PR")) then return context end
    local active, missing = scorer:GetContext(context.class, context.spec, context.leveling and "leveling" or "pre_raid",
        context.level, { live = live, race = context.race, faction = context.faction, effectTarget = context.effectTarget,
            effectEncounter = context.effectEncounter, effectEncounterKey = context.effectEncounterKey })
    if not active then return context, missing end
    local recorded = context.ownedBuild
    if recorded and recorded.sourceBuild == active then return recorded end
    local derived = copy(context)
    derived.loadoutMemo, derived.unblockedBaselines, derived.referenceScores = nil, nil, nil
    derived.activeBuild, derived.weights, derived.sourceBuild = active, active.weights, active
    derived.referenceScenario, derived.raceId = active.scenario, active.race
    if context.damage then
        derived.activeBuild = copy(active)
        derived.weights, derived.referenceScenario = context.weights, purposeScenario(active.scenario, context.damage)
        derived.activeBuild.weights, derived.activeBuild.scenario = derived.weights, derived.referenceScenario
    end
    derived.ownedLoadouts, derived.lastTooltip, derived.ownedBuild, derived.purposeContexts = {}, nil, nil, nil
    derived.publishedBuildContexts, derived.sensitivityContexts = nil, nil
    context.ownedBuild = derived
    return derived
end

local function scoringProjection(context, weights, reference, isolated, key, active)
    local derived = copy(context)
    derived.weights, derived.referenceScenario, derived.isolatedScenario = weights, reference, isolated
    derived.key = context.key and (context.key .. "\031" .. key)
    derived.loadoutMemo, derived.unblockedBaselines, derived.referenceScores = nil, nil, nil
    derived.packedGuide, derived.coreGuide, derived.guideChoices = nil, nil, nil
    derived.phaseGuideIndex, derived.phaseGuideCandidates, derived.shortlist = nil, nil, nil
    derived.gearScore, derived.advisoryResults = nil, nil
    derived.ownedLoadouts, derived.opportunities, derived.pools = {}, {}, {}
    derived.heldComparisons, derived.liveLevelingSwaps, derived.tooltipLookahead = nil, nil, nil
    derived.wornReference, derived.ownedBuild = nil, nil
    derived.purposeContexts, derived.lastTooltip, derived.savedOpportunities, derived.savedComparisonScope = nil, nil, nil, nil
    derived.publishedBuildContexts, derived.sensitivityContexts = nil, nil
    derived.activeBuild = nil
    if active then
        derived.activeBuild = { gear = active.gear, ranks = active.ranks, weights = weights, scenario = reference,
            race = active.race, level = active.level, items = active.items, profile = active.profile, slots = {},
            model = active.model, raceName = active.raceName, faction = active.faction, mode = active.mode,
            publishedBuild = active.publishedBuild }
    end
    return derived
end

local function buildWeights(weights, additions)
    local merged = copy(weights)
    for stat, value in pairs(additions) do merged[stat] = value end
    return merged
end

function rating:GetPublishedBuildContext(context, id)
    local scenario = context.referenceScenario
    if not scenario.published_builds then return end
    local cached = context.publishedBuildContexts
    if not cached then cached = {}; context.publishedBuildContexts = cached end
    if cached[id] then return cached[id] end
    for _, build in ipairs(scenario.published_builds) do
        if build.id == id then
            local reference, isolated = copy(scenario), copy(context.isolatedScenario)
            reference.published_builds, isolated.published_builds = nil, nil
            reference.weight_alternatives, isolated.weight_alternatives = nil, nil
            reference.crit_sensitivity, isolated.crit_sensitivity = nil, nil
            reference.school_bounds, isolated.school_bounds = build.school_bounds, build.school_bounds
            local purposes = {}
            for _, purpose in ipairs(scenario.purpose_models or {}) do
                if purpose.id == scenario.published_build_purpose then
                    purpose = copy(purpose)
                    purpose.crit_sensitivity = nil
                    local bands = {}
                    for index, band in ipairs(purpose.weights) do
                        bands[index] = {band[1], band[2], buildWeights(band[3], build.points)}
                    end
                    purpose.weights = bands
                end
                purposes[#purposes + 1] = purpose
            end
            reference.purpose_models, isolated.purpose_models = purposes, purposes
            local active = context.activeBuild
            local derived = scoringProjection(context.guaranteedBase or context, buildWeights(context.weights, build.points),
                reference, isolated, build.id, active and active.publishedBuild == id and active)
            derived.publishedBuild = id
            if context.guaranteedRewards then derived = self:WithGuaranteedRewards(derived, context.guaranteedRewards) end
            cached[id] = derived
            return derived
        end
    end
end

-- Compute marginal points only when a player opens the explanation. Keeping
-- the rest of the loadout fixed preserves caps, set thresholds and shared uses.
local function effectRateText(rule, estimate)
    local name = rule.spell_name or (rule.trigger == "use" and "On use" or "Item effect")
    local text = string.format("%s · %.2f %s/min", name, estimate.per_minute, rule.trigger == "use" and "uses" or "procs")
    if estimate.uptime then text = text .. string.format(" · %.1f%% uptime", 100 * estimate.uptime) end
    if rule.temporary_weapon then
        text = text .. string.format(" · %g%% declared chance per eligible hit", 100 * rule.chance)
        local cooldown = rule.temporary_weapon.provisional_cooldown
        if cooldown > 0 then text = text .. string.format(" · %g sec provisional cooldown", cooldown) end
    end
    if estimate.benchmark and rule.family then
        text = text .. " · " .. rule.family .. " estimate"
        if rule.nominal_ppm then text = text .. string.format(" (%g base PPM)", rule.nominal_ppm)
        elseif rule.benchmark_chance then text = text .. string.format(" (%g%% per eligible event)", 100 * rule.benchmark_chance) end
    end
    return text
end

function rating:EffectComparisonLines(result, readyOnly)
    local evaluated = result and (result.forecast or result)
    if evaluated and evaluated.purposes and #evaluated.purposes > 1 then
        local lines = {}
        for _, purpose in ipairs(evaluated.purposes) do
            local detail = self:EffectComparisonLines(purpose.result, readyOnly)
            if detail and #detail > 0 then
                lines[#lines + 1] = purpose.label .. " effects"
                for _, line in ipairs(detail) do lines[#lines + 1] = line end
            end
        end
        return lines
    end
    result = explainedResult(result)
    local trace = result and result.comparisonTrace
    if not trace or not trace.hasEffects then return end
    if trace.effectLines then return trace.effectLines end
    if readyOnly then return end
    local lines, context, active = {}, trace.context, trace.active or trace.context.activeBuild
    if result.buildUnavailable == "talents" then lines[#lines + 1] = "Default spec weights · Talent ranks unavailable" end
    if result.procReversal then lines[#lines + 1] = result.procReversal end
    local scorer = addon.ForeverScoring
    local weights = trace.active and trace.active.weights or self:ReferenceWeights(context)
    local value = comparisonScore(trace)
    local scenario = active and active.scenario or context.referenceScenario
    local before, after = comparisonLoadouts(trace)
    local definitions = addon:GetEquipmentSlotDefinitions(context.class == "Hunter")
    local temporaryUses = {}
    for _, gear in ipairs({before, after}) do
        for position = 16, 17 do
            local temporary = gear[position] and gear[position].temporaryEnchant
            if temporary then temporaryUses[temporary.id] = (temporaryUses[temporary.id] or 0) + 1 end
        end
    end
    local function describe(gear, position, instance, incoming)
        if not instance or not gear[position] then return end
        local item, facts = gear[position], instance.facts
        local total, _, applied = value(gear)
        local without = copy(gear)
        without[position] = nil
        local empty = value(without)
        local bare = copy(item)
        bare.effect_rules, bare.effect_set, bare.set_id = nil, nil, nil
        without[position] = bare
        local intrinsic = value(without)
        local points = total - intrinsic
        if math.abs(points) > 0.000001 then
            lines[#lines + 1] = string.format("%s · %+.2f points from item effects", facts.name, points)
        end
        local known = applied[position] or {}
        for _, rule in ipairs(item.effect_rules or {}) do
            local estimate = known[rule.label]
            local irrelevantDamage = rule.kind == "damage" and (weights.proc_dps or 0) == 0
            if rule.kind == "ranged_container_haste" then
                if estimate and estimate.ranged_container_haste and not estimate.superseded then
                    lines[#lines + 1] = string.format("Auto Shot · +%g%% firing frequency", estimate.ranged_container_haste)
                else
                    lines[#lines + 1] = "Auto Shot · " .. table.concat(rule.weapon_types, " or ")
                end
            elseif rule.kind == "temporary_stats" then
                lines[#lines + 1] = rule.label
                if estimate and estimate.uptime and estimate.uptime < 1 then
                    lines[#lines + 1] = string.format("%.0f%% of the fight remaining", estimate.uptime * 100)
                end
                if rule.stats.mp5 and scenario.useful_mana == 0 then
                    lines[#lines + 1] = "Mana is ample"
                end
            elseif not irrelevantDamage and type(estimate) == "table" and estimate.per_minute then
                local rate = estimate.per_minute
                lines[#lines + 1] = effectRateText(rule, estimate)
                local low, high = scorer:HarmfulSpellRateRange(rule, scenario)
                if low and low ~= high then lines[#lines + 1] = ("Supported estimate %.2f–%.2f procs/min"):format(low, high) end
                if rule.proc_classes and rule.ppm_range then
                    lines[#lines + 1] = ("Observed-rate sensitivity %.2f–%.2f normalized PPM"):format(unpack(rule.ppm_range))
                end
                if rule.kind == "damage" and estimate.damage_factor and weights.proc_dps then
                    local amount = estimate.damage_per_proc or rule.amount
                    local damage = amount * estimate.damage_factor + (estimate.periodic_damage or 0)
                    lines[#lines + 1] = string.format("%.2f expected DPS x %g points/DPS", damage * rate / 60, weights.proc_dps)
                elseif rule.kind == "mana_restore" then
                    local mp5 = rule.mana_amount * rate * (scenario.useful_mana or 1) / 12
                    lines[#lines + 1] = string.format("%g Mana per proc · %.2f useful Mana per 5 sec", rule.mana_amount, mp5)
                end
                if #item.effect_rules > 1 then
                    local reduced = copy(item)
                    reduced.effect_rules = {}
                    for _, other in ipairs(item.effect_rules) do
                        if other ~= rule then reduced.effect_rules[#reduced.effect_rules + 1] = other end
                    end
                    without[position] = reduced
                    lines[#lines + 1] = string.format("%+.2f points from this effect in this loadout", total - value(without))
                end
                if rule.kind == "damage" and rule.bonus_targets then
                    local base = rule.delayed_bonus_only and rule.periodic_amount or rule.amount
                    lines[#lines + 1] = string.format(rule.delayed_bonus_only and "Second hit deals %g damage, or %g against %s"
                        or "%g damage per proc, or %g against %s", base, base * rule.bonus_multiplier, rule.bonus_targets)
                end
                -- A one-sided threshold cannot describe an oil present in
                -- both loadouts or multiple hands sharing its cooldown.
                local temporary = item.temporaryEnchant
                local oneSided = (not rule.temporary_weapon and rule.family)
                    or (rule.temporary_weapon and temporary and temporaryUses[temporary.id] == 1)
                if result.delta and #item.effect_rules == 1 and oneSided
                    and (rule.kind == "damage" or rule.kind == "extra_attack") and points > 0 then
                    local procPoints = points
                    if item.effect_set or item.set_id then
                        local reduced = copy(item)
                        reduced.effect_rules = nil
                        without[position] = reduced
                        procPoints = total - value(without)
                    end
                    local threshold = procPoints > 0 and rate * (1 - (incoming and result.delta or -result.delta) / procPoints)
                    if threshold and threshold > 0 then
                        lines[#lines + 1] = string.format("%s pulls ahead above %.2f procs/min", facts.name, threshold)
                    end
                end
                if rule.secondary then lines[#lines + 1] = rule.label end
                if rule.situational_clause then lines[#lines + 1] = rule.situational_clause end
                if rule.kind == "attack_window" then
                    lines[#lines + 1] = string.format("%g sec melee window · %.2f–%.2f normalized procs/min",
                        rule.duration, rule.ppm_range[1], rule.ppm_range[2])
                    lines[#lines + 1] = "Windfury follow-ups can inherit the proc. Other same-swing follow-ups vary."
                end
            elseif rule.rate_model == "unknown_per_minute" or rule.kind == "absorb" or rule.temporary_weapon
                or rule.kind == "situational" or rule.kind == "passive_stats" then
                lines[#lines + 1] = rule.label
            end
        end
        for _, label in ipairs(facts.effects or {}) do
            if label == "Set bonuses" and item.effect_set then
                local count, nextBonus = 0, nil
                for _, piece in pairs(gear) do
                    if piece.effect_set and piece.effect_set.key == item.effect_set.key then count = count + 1 end
                end
                for _, bonus in ipairs(item.effect_set.bonuses) do
                    if count >= bonus.pieces then
                        lines[#lines + 1] = string.format("%d-piece %s · %s%s", bonus.pieces, item.effect_set.name,
                            bonus.text, bonus.reason and (" · " .. bonus.reason) or "")
                    elseif not nextBonus or nextBonus.pieces > bonus.pieces then nextBonus = bonus end
                end
                if nextBonus then
                    lines[#lines + 1] = string.format("%s · %d/%d pieces for %s", item.effect_set.name, count, nextBonus.pieces, nextBonus.text)
                end
            end
        end
    end
    for _, def in ipairs(definitions) do
        local old, new = trace.before[def.key], trace.after[def.key]
        local oldEnchant = old and old.entry and old.entry.temporaryEnchant
        local newEnchant = new and new.entry and new.entry.temporaryEnchant
        if old ~= new and (not old or not new or old.facts ~= new.facts or old.item_link ~= new.item_link
            or oldEnchant ~= newEnchant) then
            describe(after, def.inventorySlotId, new, true)
            describe(before, def.inventorySlotId, old, false)
        elseif newEnchant and not newEnchant.unreadable then
            describe(after, def.inventorySlotId, new, true)
        end
    end
    trace.effectLines = lines
    return lines
end

function rating:HasGuideRoleStats(context, item, slot)
    return (score(context, item, true, true, nil, slot) or 0) > 0
end

function rating:GetReviewedGuideEffect(context, item)
    local data = model()
    local review = data and (data.guide_effects or {})[item.key]
    if review and (contains(review.roles, context.role) or contains(review.specs, context.class .. "/" .. context.spec)) then
        return review.note
    end
end

function rating:ReferenceCritRates(context)
    local scenario = context.isolatedScenario or context.referenceScenario
    local conversion = scenario and scenario.agility_conversion
    if not scenario or (context.weights.crit_percent or 0) == 0 then return "" end
    local agility = conversion and (scenario.crit_shares.physical or 0) ~= 0 and conversion.crit[context.level] or 0
    local intellect = scenario.intellect_crit and scenario.intellect_crit[context.level] or 0
    return agility .. "/" .. intellect
end

local function resultFor(context, item, status, slot)
    -- Reference scores can share a band only when its weights and active
    -- attribute conversions match. Routes have their own level boundaries.
    local cache = context.referenceScores
    if not cache and context.catalog then
        local catalog = context.catalog
        catalog.scoreBands = catalog.scoreBands or {}
        local form = context.feralPolicy.form_level
        local key = table.concat({context.class, context.spec, context.phase, context.purpose and context.purpose.id or "",
            context.race or "", tostring(context.weights),
            tostring(form and context.level >= form), rating:ReferenceCritRates(context)}, "/")
        cache = catalog.scoreBands[key]
        if not cache then
            catalog.scoreBandOrder = catalog.scoreBandOrder or {}
            if #catalog.scoreBandOrder >= 12 then catalog.scoreBands[table.remove(catalog.scoreBandOrder, 1)] = nil end
            cache = {}
            catalog.scoreBands[key] = cache
            table.insert(catalog.scoreBandOrder, key)
        end
        context.referenceScores = cache
    end
    local points, conditional
    if item then
        local band = slot
        if slot == "Trinket" and context.isolatedScenario then
            band = slot .. tostring(context.isolatedScenario.isolated_swing_damage or 0)
        end
        local byItem = cache and cache[band]
        if cache and not byItem then byItem = {}; cache[band] = byItem end
        local known = byItem and byItem[item]
        if known then points, conditional = known[1], known[2]
        else
            points, conditional = score(context, item, nil, nil, nil, slot)
            if byItem then byItem[item] = { points, conditional } end
        end
    end
    if points == nil and not status then
        status = item and (item.utility and "utility" or (next(item.effects or {}) and "effect")) or "unavailable"
    end
    return { item = item, score = points, status = status, spec = context.spec, level = context.level, phase = context.phase,
        slot = slot, effectContext = item and item.effect_rules and context,
        conditional = conditional or (points == nil and hasUnscoredEffect(item)) }
end

local function scorePercent(score, bestScore)
    -- Allow for floating-point noise at an exact whole-percent boundary.
    return math.floor(score * 100 / bestScore + 1e-9)
end

local function scoreGapTier(percent)
    for _, tier in ipairs(RANK_TIERS) do
        if percent >= tier.minimum then return tier end
    end
end

local function placementTiers(rows, count, bestScore)
    if count < 2 or count > 12 or bestScore <= 0 then return nil end
    local minimumGap = math.max(0.1, bestScore * 0.01)
    local bands, bandByScore = {}, {}
    for index = 1, count do
        local points = rows[index].score
        local leader = bands[#bands]
        if not leader or leader - points + 1e-9 >= minimumGap then
            bands[#bands + 1] = points
            if #bands > #RANK_TIERS then return nil end
        end
        bandByScore[points] = #bands
    end

    local top = RANK_TIERS[1].quality
    local bottom = math.min(scoreGapTier(scorePercent(bands[#bands], bestScore)).quality, #RANK_TIERS - #bands)
    local tiers = {}
    for points, band in pairs(bandByScore) do
        local quality = top
        if #bands > 1 then quality = math.floor(top - (top - bottom) * (band - 1) / (#bands - 1) + 0.5) end
        tiers[points] = RANK_TIERS[top + 1 - quality]
    end
    return tiers
end

local function setRankTier(entry, bestScore, tiers)
    entry.score_percent = scorePercent(entry.score, bestScore)
    entry.tier = tiers and tiers[entry.score] or scoreGapTier(entry.score_percent)
    entry.placement_color = tiers ~= nil or nil
end

rating.GetPackedRankTiers = function(_, ...) return placementTiers(...) end

function rating:ApplyPackedRankTier(entry, bestScore, tiers)
    if entry.total > 1 and bestScore > 0 then setRankTier(entry, bestScore, tiers or nil) end
end

local function currentComparisonSlot(context, physical, slots)
    local equipped = context.equipmentFacts[physical]
    local reference = equipped and equipped.facts
    local slot = slots[1]
    if physical == "MainHand" and (context.owned.equippedTwoHand or (reference and reference.slot == "Two Hand")) then
        slot = "Two Hand"
    elseif physical == "Ranged" and reference and contains(slots, reference.slot) then
        slot = reference.slot
    end
    local handType = slot == "Off Hand" and reference and offHandType(reference)
    return slot, handType
end

local function guideAccess(context, id)
    if not addon.IsStatRankGuideItemAvailable then return "unverified_route" end
    context.guideAccess = context.guideAccess or {}
    local access = context.guideAccess[id]
    if access == nil then
        local available, reason, phase = addon:IsStatRankGuideItemAvailable(id, context)
        access = available and "verified" or reason or "unverified_route"
        context.guideAccess[id] = access
        if phase then
            context.futurePhases = context.futurePhases or {}
            context.futurePhases[id] = phase
        end
    end
    return access
end

local function inScope(context, item)
    local scoped = context.inScope[item.id]
    if scoped == nil then
        if context.guide then
            local access = guideAccess(context, item.id)
            scoped = access == "verified" or access == "unverified_route" or access == "missing_item_record"
        else
            scoped = not addon.ComparisonItemInScope or addon:ComparisonItemInScope(item.id, context.phase, context.phaseIndex)
        end
        context.inScope[item.id] = scoped
    end
    return scoped
end

local function usable(context, item, slot)
    return not item.excluded and not item.has_random_stats and item.level and item.level <= context.level
        and fitsEquipment(context, item, slot)
end

local function armorTiers(context, slot)
    local policy = context.catalog and context.catalog.data.recommendation_armor
    if policy and contains(policy.slots, slot) then return policy.specs[context.class .. "/" .. context.spec] end
end

local function armorRecommended(context, item, slot)
    local tiers = armorTiers(context, slot)
    if not tiers then return true end
    for index = #tiers, 1, -1 do
        if context.level >= tiers[index][1] then
            if not item.armor_type then return nil end
            return item.armor_type == tiers[index][2]
        end
    end
    return false
end

local function recommended(context, item, slot)
    return usable(context, item, slot) and armorRecommended(context, item, slot)
end

function rating:GetReferenceCandidate(context, item, slot)
    if recommended(context, item, slot) then return resultFor(context, item, nil, slot) end
end

-- The offline index uses the same score and compatibility rules as a live pool.
function rating:GetReferenceWindow(firstContext, lastContext, item, slot, contextAt, anyRace)
    local first = math.max(firstContext.level, item.level or 100)
    local last = lastContext.level
    if firstContext.leveling then
        local policy = firstContext.policy
        last = math.min(last, (policy.slot_max_levels or {})[slot] or last)
        if slot == "Two Hand" and policy.weapon_style == "dual_wield" and policy.dual_wield_level then
            last = math.min(last, policy.dual_wield_level - 1)
        end
    end
    local tiers = armorTiers(firstContext, slot)
    if tiers then
        for index, tier in ipairs(tiers) do
            if tier[2] == item.armor_type then
                first = math.max(first, tier[1])
                local later = tiers[index + 1]
                if later then last = math.min(last, later[1] - 1) end
                break
            end
        end
        if first > last or not armorRecommended(contextAt(last), item, slot) then return end
    end
    if item.excluded or first > last or not fitsEquipment(contextAt(last), item, slot, anyRace) then return end
    local low, high = first, last
    while low < high do
        local middle = math.floor((low + high) / 2)
        if fitsEquipment(contextAt(middle), item, slot, anyRace) then high = middle else low = middle + 1 end
    end
    return low, last
end

function rating:GetUnfilteredReferenceEntry(context, item, slot)
    if item.has_random_stats then
        return { status = "unavailable", item = item }
    end
    return resultFor(context, item, nil, slot)
end

local function slotPool(context, physical, slot, handType, gear, cacheKey, checkpoint)
    if context.pools[cacheKey] then return context.pools[cacheKey] end
    checkpoint = checkpoint or rating:GetWorkCheckpoint()
    local equipped = gear[physical]
    local reference = equipped and equipped.facts
    local candidates, rows, upcoming = {}, {}, {}
    local unresolved, eligible = false, {}
    local function add(item, ownership)
        if checkpoint then checkpoint() end
        item = context.catalog.observed[item.key] or item
        if handType and offHandType(item) ~= handType then return end
        local family = item.roll_group and item.id or item
        local fits = eligible[family]
        if fits == nil then
            fits = recommended(context, item, slot) and legalSwap(context, item, physical, slot, gear)
            eligible[family] = fits or false
        end
        if not fits then
            if item.has_random_stats and not item.roll_group and item.level and item.level <= context.level
                and armorRecommended(context, item, slot) and fitsEquipment(context, item, slot)
                and inScope(context, item) and not item.excluded then
                unresolved = true
                candidates[item.key] = { item = item, status = "unavailable", spec = context.spec, level = context.level,
                    phase = context.phase, slot = slot, source_unknown = guideAccess(context, item.id) ~= "verified" }
            end
            return
        end
        local access = guideAccess(context, item.id)
        if access == "future_phase" then
            if context.guide then
                upcoming[#upcoming + 1] = { item = item, level = context.level, spec = context.spec, slot = slot,
                    phase = context.phase, status = access, future_phase = context.futurePhases[item.id] }
            end
            return
        end
        if access == "character_restriction" or access == "route_out_of_scope" or not inScope(context, item) then return end
        local entry = resultFor(context, item, nil, slot)
        entry.source_unknown = access ~= "verified" or nil
        entry.setup_rank = not context.guide or nil
        entry.ownership = ownership
        if not item.utility and (not entry.score or entry.conditional) then unresolved = true end
        candidates[item.key] = entry
    end
    local function eligibleFamily(base)
        if base.excluded or not base.level or base.level > context.level or not armorRecommended(context, base, slot) or not fitsEquipment(context, base, slot)
            or (handType and offHandType(base) ~= handType) or not legalSwap(context, base, physical, slot, gear) then return false end
        local access = guideAccess(context, base.id)
        if access == "route_out_of_scope" or access == "character_restriction" then return false end
        eligible[base.id] = true
        return true
    end
    visitSlot(context.catalog, slot, eligibleFamily, add, checkpoint)
    if slot == "Main Hand" or slot == "Off Hand" then
        visitSlot(context.catalog, "One Hand", eligibleFamily, add, checkpoint)
    end
    for key, item in pairs(context.catalog.observed) do
        if not candidates[key] then add(item) end
    end
    for key, ownership in pairs(context.ownedFacts) do
        if candidates[key] then candidates[key].ownership = ownership else add(ownership.facts, ownership) end
    end
    for _, entry in pairs(candidates) do
        if checkpoint then checkpoint() end
        rows[#rows + 1] = entry
    end
    if checkpoint then checkpoint() end
    rows = rating:SortInWork(rows, function(a, b)
        if a.score ~= b.score then return (a.score or -math.huge) > (b.score or -math.huge) end
        if a.item.name ~= b.item.name then return a.item.name < b.item.name end
        return a.item.key < b.item.key
    end, checkpoint)
    local count, previous, rank = 0, nil, nil
    local ties, conditionalTies = {}, {}
    for _, entry in ipairs(rows) do
        if checkpoint then checkpoint() end
        if entry.score ~= nil then
            count = count + 1
            if entry.score ~= previous then previous, rank = entry.score, count end
            entry.rank = rank
            ties[rank] = (ties[rank] or 0) + 1
            if entry.conditional then conditionalTies[rank] = true end
        end
    end
    local bestScore = rows[1] and rows[1].score
    local tiers = placementTiers(rows, count, bestScore)
    for _, entry in ipairs(rows) do
        if checkpoint then checkpoint() end
        if entry.rank then
            entry.provisional = entry.rank == 1 and (unresolved or entry.source_unknown) or nil
            entry.total = count
            entry.tied = ties[entry.rank] > 1 or nil
            entry.conditional_tie = entry.tied and conditionalTies[entry.rank] or nil
            if count > 1 and bestScore > 0 then setRankTier(entry, bestScore, tiers) end
        end
    end
    local pool = { rows = rows, upcoming = upcoming, slot = slot, byVariant = candidates, count = count, bestScore = bestScore,
        scope = { context = context, key = cacheKey, physical = physical, slot = slot, handType = handType, gear = gear } }
    if equipped then
        local placement = resultFor(context, reference, equipped.status, slot)
        if placement.score ~= nil and reference and armorRecommended(context, reference, slot) then
            placement = rating:ProjectPlacement(reference, placement, pool)
        end
        pool.reference = placement
    end
    if checkpoint then checkpoint() end
    context.pools[cacheKey] = context.pools[cacheKey] or pool
    return context.pools[cacheKey]
end

function rating:GetPlacement(context, physical, slots)
    if not context then return nil end
    local slot, handType = currentComparisonSlot(context, physical, slots)
    return slotPool(context, physical, slot, handType, context.equipmentFacts, physical)
end

function rating:GetEquippedPlacement(context, physical, slots)
    local equipped = context.equipmentFacts[physical]
    if not equipped then return end
    local slot = currentComparisonSlot(context, physical, slots)
    local item = equipped.facts
    local guide = self:GetGuideContext(context.class, context.spec, context.phase, context.level, context.race, context.faction)
    if not (guide and self.GetPackedGuide and self:GetPackedGuide(guide)) then
        return self:GetPlacement(context, physical, slots).reference
    end
    if not item then return resultFor(context, nil, equipped.status, slot) end
    local ranked = self:GetPackedGuideEntry(guide, slot, item.key)
    if ranked then return ranked end
    if not usable(context, item, slot) then
        return resultFor(context, item, item.level and "incompatible" or equipped.status, slot)
    end
    local placement = resultFor(context, item, equipped.status, slot)
    if placement.score and not inScope(context, item) then placement.status = "out_of_scope" end
    return placement
end

function rating:GetGuideComparisonPool(context, guide, physical, slots, scope, slotName)
    if scope then
        local slot = slotName or currentComparisonSlot(context, physical, slots)
        if scope == "all" then
            local pool = slotPool(context, physical, slot, nil, context.equipmentFacts, physical .. "/" .. slot)
            if not pool.comparisonRows then
                local copies, rows = {}, {}
                for _, copy in ipairs(context.ownedCopies) do
                    local key = copy.facts.key
                    copies[key] = copies[key] or {}
                    copies[key][#copies[key]+1] = copy
                end
                local checkpoint = self:GetWorkCheckpoint()
                for _, entry in ipairs(pool.rows) do
                    if checkpoint then checkpoint() end
                    local instances = copies[entry.item.key]
                    if instances then
                        for _, instance in ipairs(instances) do
                            local row = copy(entry)
                            row.ownership = instance
                            rows[#rows+1] = row
                        end
                    else rows[#rows+1] = entry end
                end
                pool.comparisonRows = rows
            end
            return pool
        end
        local rows, byKey = {}, {}
        local function add(facts, owned)
            local checkpoint = self:GetWorkCheckpoint()
            if checkpoint then checkpoint() end
            if not (facts and recommended(context, facts, slot) and legalSwap(context, facts, physical, slot, context.equipmentFacts)) then return end
            local placement = self:GetPackedGuideEntry(guide, slot, facts.key) or resultFor(guide, facts, nil, slot)
            local row = copy(placement)
            row.ownership = owned
            rows[#rows+1], byKey[facts.key] = row, row
        end
        if scope == "owned" then
            for _, owned in ipairs(context.ownedCopies) do add(owned.facts, owned) end
        else
            for _, key in ipairs(scope) do
                local owned = context.ownedFacts[key]
                add(owned and owned.facts or context.catalog.items[key], owned)
            end
        end
        return {slot = slot, rows = rows, byVariant = byKey, comparisonRows = rows}
    end
    if not (self.GetBrowsePlacements and self:GetPackedGuide(guide)) then return self:GetPlacement(context, physical, slots) end
    local slot, hand = currentComparisonSlot(context, physical, slots)
    local rows, byKey = {}, {}
    local reference = self:GetEquippedPlacement(context, physical, slots)
    for _, placement in ipairs(self:GetBrowsePlacements(guide, slot, context.ownedFacts)) do
        local item = placement.item
        if (not hand or offHandType(item) == hand) and recommended(context, item, slot)
            and legalSwap(context, item, physical, slot, context.equipmentFacts) then
            local entry = copy(placement)
            entry.ownership = context.ownedFacts[item.key]
            rows[#rows + 1], byKey[item.key] = entry, entry
            if reference and reference.item and item.key == reference.item.key then reference = entry end
        end
    end
    if reference and reference.item and not byKey[reference.item.key] then
        rows[#rows + 1], byKey[reference.item.key] = reference, reference
    end
    return {slot = slot, reference = reference, comparisonRows = rows, rows = rows, byVariant = byKey}
end

function rating:GetComparisonCandidates(pool)
    if pool.comparisonRows then return pool.comparisonRows end
    local context = pool.scope.context
    local guide = context.leveling and self:GetGuideContext(context.class, context.spec, context.phase, context.level,
        context.race, context.faction)
    local summary = guide and self:GetLevelingSummary(guide)
    local ranges = summary and summary.slots[pool.slot]
    if not ranges then return pool.rows end
    local checkpoint = self:GetWorkCheckpoint()
    local rows = {}
    for _, entry in ipairs(pool.rows) do rows[#rows + 1] = entry end
    local function add(key, record)
        if checkpoint then checkpoint() end
        local item = record.item
        if not pool.byVariant[key] and recommended(context, item, pool.slot)
            and legalSwap(context, item, pool.scope.physical, pool.slot, pool.scope.gear) then
            local other = self:LevelingPlacementAt(record, context.level)
            if other and other.level ~= context.level then rows[#rows + 1] = other end
        end
    end
    if summary.packed then
        self:VisitPackedGuideOrdinals(ranges, context.level, nil, false, function(ordinal)
            local key = ranges.indices.keys[ordinal]
            if not pool.byVariant[key] then
                local record = self:GetPackedLevelingRecord(guide, pool.slot, key, true)
                if record then add(key, record) end
            end
        end, checkpoint)
    else
        for key, record in pairs(ranges.items) do add(key, record) end
    end
    pool.comparisonRows = rows
    return rows
end

function rating:GetGuidePlacement(context, slot, checkpoint)
    self.fullPoolRequests = (self.fullPoolRequests or 0) + 1
    return slotPool(context, slot, slot, nil, {}, slot, checkpoint)
end

function rating:GetGuideEntry(context, slot, key)
    local entry, indexed
    if self.GetPackedGuideEntry then
        entry, indexed = self:GetPackedGuideEntry(context, slot, key)
    end
    if indexed or context.packagedOnly then return entry, nil, true end
    local pool = self:GetGuidePlacement(context, slot)
    return pool.byVariant[key], pool
end

local function levelingGrade(entry)
    if not entry or not entry.rank or entry.score == nil then return nil end
    if entry.total == 1 then return 0 end
    local percent = entry.score_percent
    if not percent then return 0 end
    if percent >= 97 then return 5 end
    if percent >= 85 then return 4 end
    if percent >= 70 then return 3 end
    return 0
end

local function extendLevelRange(ranges, level, grade, estimated)
    local last = ranges[#ranges]
    if not last or last.lastLevel ~= level - 1 or last.grade ~= grade or last.estimated ~= estimated then
        last = { firstLevel = level, grade = grade, estimated = estimated }
        ranges[#ranges + 1] = last
    end
    last.lastLevel = level
    return last
end

local function summarizeGuideSlot(context, slot, summary, checkpoint)
    local pool = rating:GetGuidePlacement(context, slot, checkpoint)
    local choices = addon:GetStatRankGuideChoices(context, pool, checkpoint)
    local level = context.level
    local leader = pool.rows[1]
    for _, entry in ipairs(pool.upcoming) do
        summary.upcoming = summary.upcoming or {}
        if not summary.upcoming[entry.item.key] then summary.upcoming[entry.item.key] = entry end
    end
    if leader and leader.rank == 1 then summary.leaders[level] = leader end
    for _, entry in ipairs(pool.rows) do
        checkpoint()
        local key = entry.item.key
        local choice = choices[key]
        local record = summary.items[key]
        if not record then
            record = { ranked = {}, strength = {}, recommended = {}, leading = {}, item = entry.item, slot = slot }
            summary.items[key] = record
        end
        if entry.rank or choice then
            local ranked = extendLevelRange(record.ranked, level)
            ranked.firstEntry = ranked.firstEntry or entry
            ranked.lastEntry = entry
        end
        local grade = levelingGrade(entry)
        if grade and grade >= 3 then extendLevelRange(record.strength, level, grade, entry.conditional) end
        if entry.rank == 1 then extendLevelRange(record.leading, level) end
        if choice and choice.recommended then
            record.note = choice.effect or record.note
            extendLevelRange(record.recommended, level)
        end
    end
end

local function requestedSlots(summary)
    local slots = {}
    for owner, request in pairs(summary.watchers) do
        if not request.watcher.isCurrent() then
            summary.watchers[owner] = nil
        else
            for _, slot in ipairs(request.slots) do
                if not summary.slots[slot] then slots[slot] = true end
            end
        end
    end
    return slots
end

local function scheduleLevelingSummaries(self)
    local queue = self.levelingSummaryQueue
    if not queue or not queue[1] or self.levelingSummaryScheduled then return end
    self.levelingSummaryScheduled = true
    C_Timer.After(0, function()
        self.levelingSummaryScheduled = nil
        local summary = queue[1]
        if queue ~= self.levelingSummaryQueue or not summary then
            scheduleLevelingSummaries(self)
            return
        end
        if summary.context.catalog.data ~= model()
            or summary.context.phaseIndex ~= addon:GetAvailabilityPhaseIndex("LEVELING") then
            summary.watchers = {}
        end
        local slots = requestedSlots(summary)
        if not next(slots) then
            summary.queued, summary.worker = nil, nil
            table.remove(queue, 1)
            scheduleLevelingSummaries(self)
            return
        end
        if not summary.worker then
            local results = {}
            for slot in pairs(slots) do results[slot] = { items = {}, leaders = {} } end
            summary.worker = coroutine.create(function()
                local function checkpoint()
                    summary.steps = summary.steps + 1
                    if summary.steps >= 65536 or (summary.deadline and summary.steps % 16 == 0 and debugprofilestop() >= summary.deadline) then
                        coroutine.yield()
                    end
                end
                for level = 1, addon.maxLevelingLevel do
                    local context = level == summary.context.level and summary.context
                        or contextAtLevel(summary.context, "LEVELING", level)
                    for slot, result in pairs(results) do
                        summarizeGuideSlot(context, slot, result, checkpoint)
                    end
                end
                return results
            end)
        end

        summary.steps = 0
        summary.deadline = debugprofilestop and debugprofilestop() + 4
        local ok, results = coroutine.resume(summary.worker)
        if not ok or coroutine.status(summary.worker) == "dead" then
            summary.worker = nil
            if ok then
                for slot, result in pairs(results) do summary.slots[slot] = result end
                summary.revision = summary.revision + 1
                local ready = {}
                for owner, request in pairs(summary.watchers) do
                    local complete = true
                    for _, slot in ipairs(request.slots) do
                        if not summary.slots[slot] then complete = false; break end
                    end
                    if complete then
                        summary.watchers[owner] = nil
                        ready[#ready + 1] = request.watcher
                    end
                end
                for _, watcher in ipairs(ready) do
                    if watcher.isCurrent() then watcher.onReady() end
                end
            else
                summary.queued = nil
                table.remove(queue, 1)
                scheduleLevelingSummaries(self)
                error(results)
            end
        end
        scheduleLevelingSummaries(self)
    end)
end

function rating:GetLevelingSummary(context)
    if not context or not context.leveling then return nil end
    local packed = self.GetPackedGuide and self:GetPackedGuide(context)
    if packed then
        context.packedSummary = context.packedSummary or { context = context, slots = packed, revision = 1, packed = true }
        return context.packedSummary
    end
    self.unindexedSummaryRequests = (self.unindexedSummaryRequests or 0) + 1
    local data, phase = context.catalog.data, context.phaseIndex
    if self.levelingSummaryData ~= data or self.levelingSummaryPhase ~= phase then
        self.levelingSummaryData, self.levelingSummaryPhase = data, phase
        self.levelingSummaries, self.levelingSummaryQueue = {}, {}
    end
    local summaries = self.levelingSummaries
    for _, summary in ipairs(summaries) do
        local other = summary.context
        if other.class == context.class and other.spec == context.spec
            and other.race == context.race and other.faction == context.faction then return summary end
    end
    if #summaries >= 4 then
        for index, summary in ipairs(summaries) do
            if not summary.queued then table.remove(summaries, index); break end
        end
    end
    local summary = { context = context, slots = {}, watchers = {}, revision = 0 }
    summaries[#summaries + 1] = summary
    return summary
end

function rating:LevelingGuideSlots(context, order)
    local slots = {}
    for _, slot in ipairs(order) do
        if contains(context.commonSlots, slot) or contains(context.policy.slots, slot) then slots[#slots + 1] = slot end
    end
    return slots
end

function rating:RequestLevelingSummary(summary, slots, watcher)
    if not summary or summary.packed or not watcher or not (C_Timer and C_Timer.After) then return end
    for _, slot in ipairs(slots) do
        if not summary.slots[slot] then
            summary.watchers[watcher.owner] = { slots = slots, watcher = watcher }
            if not summary.queued then
                summary.queued = true
                local queue = self.levelingSummaryQueue
                queue[#queue + 1] = summary
            end
            scheduleLevelingSummaries(self)
            return
        end
    end
end

-- Select a current range, the next one, or the latest past one, in that order.
function rating:LevelingRangeAt(ranges, level)
    for _, range in ipairs(ranges or {}) do
        if range.lastLevel >= level then return range end
    end
    return ranges and ranges[#ranges]
end

function rating:LevelingPlacementAt(record, level, current)
    if current and (current.rank or not record) then return current end
    local range = record and self:LevelingRangeAt(record.ranked, level)
    if not range then return current end
    if record.data then
        local evaluated = math.min(range.lastLevel, math.max(range.firstLevel, level))
        return self:GetPackedGuideEntry(record.context, record.slot, record.item.key, evaluated)
    end
    if level > range.lastLevel then return range.lastEntry end
    if level < range.firstLevel or not current then return range.firstEntry end
    return current
end

function rating:GetLevelingRecord(summary, slot, key)
    if summary and summary.packed then return self:GetPackedLevelingRecord(summary.context, slot, key, true) end
    local data = summary and summary.slots[slot]
    return data and data.items[key]
end

function rating:GetLevelingSuccessor(summary, placement)
    if not placement or placement.rank ~= 1 or placement.phase ~= "LEVELING" then return nil end
    if summary and summary.packed then
        local record = self:GetLevelingRecord(summary, placement.slot, placement.item.key)
        return record and self:GetPackedLevelingSuccessor(record, placement) or nil
    end
    local data = summary and summary.slots[placement.slot]
    local record = data and data.items[placement.item.key]
    local leading = record and self:LevelingRangeAt(record.leading, placement.level)
    if not leading or placement.level < leading.firstLevel or placement.level > leading.lastLevel then return nil end
    for level = leading.lastLevel + 1, addon.maxLevelingLevel do
        local eligible = self:LevelingRangeAt(record.ranked, level)
        local nextLead = self:LevelingRangeAt(record.leading, level)
        local leader = data.leaders[level]
        if eligible and level >= eligible.firstLevel and level <= eligible.lastLevel and leader
            and (not nextLead or level < nextLead.firstLevel or level > nextLead.lastLevel) then
            return { level = level, name = leader.item.name, conditional = leader.conditional or placement.conditional }
        end
    end
end

local function benchmarkChoices(context, definition, slots, handType)
    local checkpoint = rating:GetWorkCheckpoint()
    local guide = rating.GetPackedScoredChoices and rating:GetGuideContext(context.class, context.spec,
        context.phase, context.level, context.race, context.faction)
    local readers, choices, heads = {}, {}, {}
    local function better(a, b)
        if a.score ~= b.score then return a.score > b.score end
        if a.item.name ~= b.item.name then return a.item.name < b.item.name end
        return a.item.key < b.item.key
    end
    for _, slot in ipairs(slots) do
        local packed = guide and rating:GetPackedScoredChoices(guide, slot)
        if packed == nil then
            local pool = slotPool(context, definition.key, slot, handType, {}, "outfit:" .. definition.key .. ":" .. slot)
            local index = 0
            readers[#readers + 1] = function()
                index = index + 1
                local entry = pool.rows[index]
                if entry and entry.score and entry.score > 0 then return entry end
            end
        else
            local seen = {}
            local function add(item)
                if checkpoint then checkpoint() end
                if seen[item.key] or not recommended(context, item, slot) or (handType and offHandType(item) ~= handType) then return end
                local access = guideAccess(context, item.id)
                if access == "future_phase" or access == "route_out_of_scope" or access == "character_restriction"
                    or not inScope(context, item) then return end
                local entry = resultFor(context, item, nil, slot)
                if entry.score and entry.score > 0 then choices[#choices + 1] = entry end
                seen[item.key] = true
            end
            for _, item in pairs(context.catalog.observed) do add(item) end
            for key, held in pairs(context.ownedFacts) do add(context.catalog.observed[key] or held.facts) end
            if packed then
                readers[#readers + 1] = function()
                    local entry = packed()
                    while entry do
                        if checkpoint then checkpoint() end
                        local item = entry.item
                        if not seen[item.key] and not context.catalog.observed[item.key]
                            and (not handType or offHandType(item) == handType) and inScope(context, item) then return entry end
                        entry = packed()
                    end
                end
            end
        end
    end
    choices = rating:SortInWork(choices, better, checkpoint)
    if #readers == 0 then return function(index) return choices[index] end end
    local nextExtra = 0
    readers[#readers + 1] = function()
        nextExtra = nextExtra + 1
        return choices[nextExtra]
    end
    for index, read in ipairs(readers) do heads[index] = read() end
    local entries = {}
    return function(index)
        while #entries < index do
            local best
            for i = 1, #readers do
                if heads[i] and (not best or better(heads[i], heads[best])) then best = i end
            end
            if not best then return end
            entries[#entries + 1], heads[best] = heads[best], readers[best]()
        end
        return entries[index]
    end
end

local function bestKnownOutfit(context, positions)
    local checkpoint = rating:GetWorkCheckpoint()
    local remaining, outfit, best, bestOutfit = {}, {}, 0, {}
    local function points(choice)
        return choice and math.floor(choice.score * 10000 + 0.5) or 0
    end
    remaining[#positions + 1] = 0
    for index = #positions, 1, -1 do
        local position, following = positions[index], positions[index + 1]
        local top = position.choiceAt(1)
        remaining[index] = points(top) + remaining[index + 1]
        if following then
            local nextTop = following.choiceAt(1)
            local one = {[position.key] = {facts = top.item, entry = {item_id = top.item.id}}}
            if not legalSwap(context, nextTop.item, following.key, nextTop.slot, one) then
                -- Unique rings and trinkets cannot lead both slots. Every legal
                -- pair gives up at least one first choice, even with empty slots.
                local paired = math.max(points(top) + points(following.choiceAt(2)),
                    points(position.choiceAt(2)) + points(nextTop))
                remaining[index] = math.min(remaining[index], paired + remaining[index + 2])
            end
        end
    end
    local function search(index, total)
        if total + remaining[index] <= best then return end
        local position = positions[index]
        if not position then best, bestOutfit = total, copy(outfit); return end
        local at = 1
        local choice = position.choiceAt(at)
        while choice do
            if checkpoint then checkpoint() end
            local withChoice = total + points(choice)
            if withChoice + remaining[index + 1] <= best then break end
            local item = choice.item
            if legalSwap(context, item, position.key, choice.slot, outfit) then
                outfit[position.key] = { facts = item, entry = { item_id = item.id } }
                search(index + 1, withChoice)
                outfit[position.key] = nil
            end
            at = at + 1
            choice = position.choiceAt(at)
        end
        search(index + 1, total)
    end
    search(1, 0)
    return best / 10000, bestOutfit
end

function rating:GetGearScore(context, definitions)
    if context.gearScore then return context.gearScore end
    local gear = context.equipmentFacts
    local unreadableSlots = context.owned.unreadableEquipmentSlots or {}
    local twoHand = hasTwoHander(context, gear) or (not gear.MainHand and not gear.OffHand
        and (context.policy.weapon_style == "two_hand"
            or (not contains(context.policy.slots, "Main Hand") and contains(context.policy.slots, "Two Hand"))))
    local positions, currentGear, current, partial = {}, {}, 0, 0
    local checkpoint = self:GetWorkCheckpoint()
    for _, definition in ipairs(definitions) do
        if checkpoint then checkpoint() end
        local key = definition.key
        if not (twoHand and key == "OffHand") then
            local worn = gear[key]
            local item = worn and worn.facts
            local slots = definition.slots
            if key == "MainHand" then slots = { twoHand and "Two Hand" or "Main Hand" } end
            if key == "Ranged" and item and contains(slots, item.slot) then slots = { item.slot } end
            local handType = key == "OffHand" and item and offHandType(item)
            local points = item and score(context, item, nil, nil, nil, slots[1])
            local unavailable = unreadableSlots[key] or (worn and not (points or (item and (item.utility or next(item.effects or {})))))
            if item and not unavailable then
                local wearSlot = item.slot
                if wearSlot == "One Hand" then wearSlot = key == "OffHand" and "Off Hand" or "Main Hand" end
                unavailable = not contains(slots, wearSlot) or not usable(context, item, wearSlot) or not inScope(context, item)
            end
            if unavailable then
                partial = partial + 1
            else
                local choiceAt = benchmarkChoices(context, definition, slots, handType)
                if choiceAt(1) then
                    positions[#positions + 1] = {key = key, choiceAt = choiceAt}
                    current = current + (points or 0)
                    currentGear[key] = worn
                end
            end
        end
    end
    local best, bestOutfit = bestKnownOutfit(context, positions)
    current = self:ReferenceLoadout(context, currentGear) or current
    best = self:ReferenceLoadout(context, bestOutfit) or best
    local percent = best > 0 and scorePercent(math.min(current, best), best) or nil
    local result = { score = current, best = best, percent = percent, tier = percent and scoreGapTier(percent),
        covered = #positions, partial = partial }
    context.gearScore = result
    return result
end

function rating:GetTooltipItem(itemId, link)
    local data = model()
    if not data then return nil end
    local catalog = self:GetCatalog(data)
    local previous = self.tooltipItem
    if previous and previous.item_link == link and previous.entry.item_id == itemId then return previous end
    local key = self:NormalizeLink(itemId, link)
    if not key then return nil end
    if not catalog.items[key] and not catalog.items[tostring(itemId)] then
        local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
        local _, _, _, location = call(instant, link)
        if not readable(location) or type(location) ~= "string" then
            local loaded = self.loadedItems and self.loadedItems[itemId]
            return nil, not loaded and Item and Item.CreateFromItemID and "loading" or "unavailable"
        end
        if not SLOT_BY_LOCATION[location] then return nil end
    end
    local entry = { item_id = itemId, item_link = link }
    local facts, status = resolveLink(self, { catalog = catalog, pending = {} }, entry)
    local candidate = { facts = facts, status = status, entry = entry, item_link = link, key = key }
    if status == "loading" or (facts and facts.level and not self:IsArmorMissing(facts) and not facts.unreadable_effects
        and (not facts.native or next(facts.stats) or #facts.effects > 0)) then
        self.tooltipItem = candidate
    else
        self.tooltipItem = nil
    end
    return candidate
end

function rating:IsUnresolvedVariant(itemId, key)
    local base = self:GetPublishedFacts(tostring(itemId))
    return base and base.has_random_stats and (not key or key == tostring(itemId))
end

local function targetSlot(item, definition)
    if item.slot == "One Hand" then
        if definition.key == "MainHand" then return "Main Hand" end
        if definition.key == "OffHand" then return "Off Hand" end
    elseif contains(definition.slots, item.slot) then
        return item.slot
    end
end

local equipmentGroups = {}
local function groupFor(item)
    local slot = item.slot
    local weapons = slot == "One Hand" or slot == "Main Hand" or slot == "Off Hand" or slot == "Two Hand"
    local key = weapons and "Weapons" or (RELIC_SLOTS[slot] and "Ranged" or slot)
    if not equipmentGroups[key] then
        local group = { key = key, definitions = {}, weapons = weapons }
        for _, definition in ipairs(addon:GetEquipmentSlotDefinitions(slot == "Quiver")) do
            if (weapons and (definition.key == "MainHand" or definition.key == "OffHand"))
                or (not weapons and targetSlot(item, definition)) then
                group.definitions[#group.definitions + 1] = definition
            end
        end
        equipmentGroups[key] = group
    end
    return equipmentGroups[key]
end

local function containerComparison(context, group, facts)
    if context.class ~= "Hunter" or (group.key ~= "Quiver" and group.key ~= "Ranged") then return end
    local definition = group.definitions[1]
    if context.owned.rangedContainersUnavailable then
        return {definition = definition, slot = facts.slot, status = "unavailable", replacements = {},
            blocker = {name = "equipped ammo bags"}}
    end
    if group.key ~= "Quiver" then return end
    local ranged = context.equipmentFacts.Ranged
    local weapon = ranged and ranged.facts
    if context.owned.unreadableEquipmentSlots and context.owned.unreadableEquipmentSlots.Ranged
        or (ranged and (not weapon or not weapon.weapon_subtype
            or (weapon.weapon_subtype ~= "Thrown" and weapon.weapon_subtype ~= "Wand"
                and not (weapon.stats and weapon.stats.ranged_dps)))) then
        return {definition = definition, slot = facts.slot, status = "unavailable", replacements = {},
            blocker = {name = "ranged weapon"}}
    end
    local rule = facts.effect_rules and facts.effect_rules[1]
    if rule and rule.kind == "ranged_container_haste" and not contains(rule.weapon_types, weapon and weapon.weapon_subtype) then
        return {definition = definition, slot = facts.slot, delta = 0, conditional = true, replacements = {},
            effectNote = "Auto Shot · Requires " .. table.concat(rule.weapon_types, " or ")}
    end
end

local function referenceItem(instance, slotLabel)
    local linkName = instance.item_link and instance.item_link:match("|h%[(.-)%]|h")
    return { name = linkName or instance.facts.name, slot = slotLabel, state = instance.state, key = instance.facts.key,
        facts = instance.facts, item_link = instance.item_link }
end

local function wornReplacement(context, result, key, label)
    local equipped = context.equipmentFacts[key]
    if not equipped then
        if context.owned.unreadableEquipmentSlots and context.owned.unreadableEquipmentSlots[key] then
            result.delta = nil
            result.status = "unavailable"
        end
        return
    end
    if missingArmorFor(context, equipped.facts) then
        blockSwap(result, missingSwapStat(equipped.facts, "Armor", equipped.status))
        return
    end
    local stats, uncertain = swapStats(equipped.facts, equipped.item_link)
    local points = equipped.item_link and score(context, equipped.facts, nil, nil, stats)
    if points == nil and equipped.item_link and equipped.facts
        and (equipped.facts.utility or hasUnscoredEffect(equipped.facts)) then points = 0 end
    if points == nil then
        result.delta = nil
        result.status = equipped.status == "loading" and "loading" or "unavailable"
        return
    end
    result.replacements[#result.replacements + 1] = referenceItem(equipped, label)
    if result.delta ~= nil then result.delta = result.delta - points end
    -- Tank profiles retain defensive stats for both questions.
    local rolePoints = points
    if not isTank(context) then rolePoints = score(context, equipped.facts, true, nil, stats) end
    result.roleDisplaced = result.roleDisplaced + (rolePoints or 0)
    result.conditional = result.conditional or uncertain or hasUnscoredEffect(equipped.facts)
end

local function markDefenseUnconfirmed(result)
    result.defenseUnconfirmed, result.conditional, result.equipNow, result.equipSwap = true, true, false, nil
end

local function evaluatePurposes(contexts, evaluate)
    local evaluations, primary, preference = {}, nil, -1
    for _, purposeContext in ipairs(contexts) do
        local swap, names = evaluate(purposeContext)
        if swap then
            local purpose = purposeContext.purpose
            local relation = swap.status == "best_owned" and "best_owned"
                or finite(swap.delta) and (swap.delta > 0.000001 and "upgrade" or swap.delta < -0.000001 and "downgrade" or "tie")
                or "unavailable"
            swap.purpose = purpose
            local evaluation = {id = purpose.id, label = purpose.label, baseline = names, replacements = swap.replacements,
                delta = swap.delta, relation = relation, confidence = swap.conditional and "conditional" or purpose.confidence or "estimate",
                reason = purpose.qualification, result = swap}
            evaluations[#evaluations + 1] = evaluation
            local priority = purpose.id == "damage" and 5 or rating:ReliableGain(swap) and 4 or relation == "best_owned" and 3
                or relation == "upgrade" and 2 or relation == "downgrade" and 1 or 0
            if priority > preference then primary, preference = swap, priority end
        end
    end
    if not primary then return end
    local result = copy(primary)
    result.purposes = evaluations
    for _, evaluation in ipairs(evaluations) do
        if evaluation.relation == "downgrade" and preference >= 2 then result.purposeTradeoff = true end
        if evaluation.result.defenseUnconfirmed then markDefenseUnconfirmed(result) end
        if evaluation.id == "survival" and evaluation.relation == "unavailable" then
            result.conditional, result.equipNow, result.equipSwap = true, nil, nil
            result.blocker = evaluation.result.blocker
        end
    end
    return result
end

local function buildOutcome(result, equipAdvice)
    local decision = equipAdvice and result and result.status == "best_owned"
        and (result.equipSwap or result.equippedComparison) or result
    local relation = decision and decision.status
    if decision and finite(decision.delta) and relation ~= "best_owned" then
        relation = decision.delta > 0.000001 and "upgrade" or decision.delta < -0.000001 and "downgrade" or "tie"
    end
    if relation == "equipped" then relation = "best_owned" end
    return (relation ~= "empty" and relation or "unavailable"), decision
end

function rating:ComparePublishedBuilds(context, compare, equipAdvice)
    local builds = context.referenceScenario.published_builds
    if not builds or context.purpose and context.purpose.id ~= context.referenceScenario.published_build_purpose then
        return compare(context)
    end
    local active = context.activeBuild and context.activeBuild.publishedBuild
    local outcomes, primary, estimated, activeResult, split, anyGain = {}, nil, nil, nil, false, false
    local firstEquip, equipSplit, equipGain
    for _, build in ipairs(builds) do
        local swap = compare(self:GetPublishedBuildContext(context, build.id))
        local relation, decision = buildOutcome(swap, equipAdvice)
        if not equipAdvice and swap and swap.ownership then
            local action = buildOutcome(swap, true)
            if #outcomes == 0 then firstEquip = action
            else equipSplit = equipSplit or action ~= firstEquip end
            equipGain = equipGain or action == "upgrade"
        end
        local conditional = decision and not not decision.conditional or false
        local first = outcomes[1]
        split = split or first and relation ~= first.relation or false
        anyGain = anyGain or relation == "upgrade"
        outcomes[#outcomes + 1] = {id = build.id, label = build.label, condition = build.condition, relation = relation,
            conditional = conditional, result = decision, swap = swap}
        if not primary then primary = swap end
        if conditional and not estimated then estimated = swap end
        if build.id == active then activeResult = swap end
    end
    if not primary then return end
    local result = copy(activeResult or (not split and estimated) or primary)
    result.namedBuildsCompared = true
    if not equipAdvice and result.ownership then
        result.equipBuildCue = equipSplit and (equipGain or not activeResult) or false
        result.equipBuildUnknownSplit = equipSplit and not activeResult or false
    end
    if split then
        result.buildOutcomes, result.activeGuideBuild = outcomes, activeResult and active
        result.buildCue, result.buildUnknownSplit = anyGain or not activeResult, not activeResult
    elseif not activeResult and estimated then
        result.conditional = true
    end
    return result
end


local function singleWornSwap(context, group, item, link, wornSlot, scope)
    local container = containerComparison(context, group, item)
    if container then return container end
    local gear = context.equipmentFacts
    local unreadableSlots = context.owned.unreadableEquipmentSlots or {}
    local stats, uncertain = swapStats(item, link)
    local points = score(context, item, nil, nil, stats)
    local rolePoints = points
    if not isTank(context) then rolePoints = score(context, item, true, nil, stats) end
    local scorer, live, missing = addon.ForeverScoring
    if context.purpose or scope.useContextBuild then
        live = context.activeBuild
    elseif scorer and (context.leveling or context.phase == "PR") then
        live, missing = scorer:GetContext(context.class, context.spec, context.leveling and "leveling" or "pre_raid",
            context.level, { live = scope.live, race = context.race, effectTarget = context.effectTarget,
                effectEncounter = context.effectEncounter, effectEncounterKey = context.effectEncounterKey })
    end
    if live and not live.comparisonRoleWeights then
        live.comparisonRoleWeights = copy(live.weights)
        if not isTank(context) then
            for stat in pairs(DEFENSIVE_STATS) do live.comparisonRoleWeights[stat] = nil end
        end
    end
    local best, bestLive, incompleteLive
    if not context.wornReference or (scope.breakdown and not context.wornReference.breakdown) then
        local baseline, conditional, _, breakdown = rating:ReferenceLoadout(context, gear, nil, scope.breakdown)
        context.wornReference = { total = baseline, conditional = conditional,
            role = baseline and rating:ReferenceLoadout(context, gear, true), breakdown = breakdown }
    end
    for _, definition in ipairs(group.definitions) do
        local slot = targetSlot(item, definition)
        local key = definition.key
        if (not scope.physical or scope.physical == key) and slot and (not scope.slot or scope.slot == slot)
            and (scope.threatMail or armorRecommended(context, item, slot))
            and usable(context, item, slot) and legalSwap(context, item, key, slot, gear) then
            local result = { definition = definition, slot = slot, gear = gear, delta = points, replacements = {},
                roleDisplaced = 0, basis = "reference", conditional = uncertain or hasUnscoredEffect(item) }
            local worn = gear[key]
            local position = worn and definition.key == "Quiver" and worn.entry.slotId or definition.inventorySlotId
            if position == wornSlot and worn and worn.facts and worn.facts.key == item.key then
                result.delta, result.status = nil, "equipped"
                return result
            end
            wornReplacement(context, result, key, definition.label)
            if slot == "Two Hand" then
                wornReplacement(context, result, "OffHand", "Off Hand")
            elseif slot == "Off Hand" and ((gear.MainHand and not gear.MainHand.facts)
                or unreadableSlots.MainHand) then
                result.delta, result.status = nil, gear.MainHand and gear.MainHand.status or "unavailable"
            end
            if (item.unique_group or item.unique_group_id) and next(unreadableSlots) then
                result.delta, result.status = nil, result.status or "unavailable"
            end
            if item.max_equipped and #group.definitions == 2 then
                local otherKey = group.definitions[1].key == key and group.definitions[2].key or group.definitions[1].key
                if unreadableSlots[otherKey] then result.delta, result.status = nil, result.status or "unavailable" end
            end
            if missingArmorFor(context, item) then
                local status = context.pending and context.pending[item.id] and "loading"
                blockSwap(result, missingSwapStat(item, "Armor", status))
            end
            if result.delta ~= nil and not result.replacements[1] then result.status = "empty" end
            if result.delta ~= nil then
                local proposal, without = copy(gear), copy(gear)
                proposal[key], without[key] = { facts = item, item_link = link }, nil
                if slot == "Two Hand" then proposal.OffHand, without.OffHand = nil, nil end
                traceComparison(context, result, gear, proposal, item, "equipped")
                local reference = context.wornReference
                local baseline, before = reference.total, reference.conditional
                if baseline then
                    local total, after, proposed, breakdown = rating:ReferenceLoadout(context, proposal, nil, scope.breakdown)
                    local roleBaseline = reference.role
                    result.delta = total - baseline
                    if scope.breakdown then result.contributions = scorer:StatDifferences(reference.breakdown, breakdown) end
                    result.roleDelta = rating:ReferenceLoadout(context, proposal, true) - roleBaseline
                    result.roleDisplaced = math.max(0, roleBaseline - rating:ReferenceLoadout(context, without, true))
                    local position = definition.inventorySlotId
                    result.conditional = before[position] or after[position]
                        or (group.weapons and (before[16] or before[17] or after[16] or after[17]))
                    result.comparisonTrace.scoredAfter = proposed
                    result.weightReversal = weightReversal(result.comparisonTrace, result.delta)
                    result.conditional = result.conditional or result.weightReversal ~= nil
                    if not live then qualifyProcSwap(result) end
                else
                    result.roleDelta = (rolePoints or 0) - result.roleDisplaced
                end
            end
            if not best or (result.delta ~= nil and (best.delta == nil or result.delta > best.delta)) then best = result end
            if live then
                local evaluation = not result.status or result.status == "empty"
                evaluation = evaluation and scorer:EvaluateSwap(live, item, link, definition.inventorySlotId, slot,
                    live.comparisonRoleWeights, scope.breakdown)
                if evaluation then
                    local active = copy(result)
                    active.basis = "active"
                    active.delta, active.effects = evaluation.delta, evaluation.effects
                    active.contributions = evaluation.contributions
                    active.roleDelta, active.roleDisplaced = evaluation.roleDelta, evaluation.roleDisplaced
                    active.conditional, active.weightReversal = evaluation.conditional, evaluation.weightReversal
                    if active.comparisonTrace then
                        local trace = copy(active.comparisonTrace)
                        trace.active, trace.scoredBefore, trace.scoredAfter = live, live.gear, evaluation.proposal
                        active.comparisonTrace = trace
                    end
                    qualifyProcSwap(active)
                    if not bestLive or active.delta > bestLive.delta then bestLive = active end
                else
                    incompleteLive = true
                end
            end
        end
    end
    if bestLive and not incompleteLive then
        qualifyShieldBlock(bestLive)
        qualifyAttackStats(bestLive)
        return bestLive
    end
    applyMissingBuild(best, missing)
    if best and incompleteLive then best.conditional = true end
    qualifyShieldBlock(best)
    qualifyAttackStats(best)
    return best
end

local function reuseComparison(context, item, link, key, held, compare, groups, readLegacy)
    if rating.CompareOnce then return rating:CompareOnce(context, item, link, key, held, compare, groups, readLegacy) end
    return compare()
end

local function qualifyDefenseSwap(context, before, after, result, uncertainBaseline)
    local protected, _, _, beforePoints = rating:DefenseReference(context, before)
    local safe, _, requirement, afterPoints = rating:DefenseReference(context, after)
    if uncertainBaseline or beforePoints and afterPoints and afterPoints < beforePoints then
        markDefenseUnconfirmed(result)
    elseif protected and safe == false then
        result.conditional = true
        result.defenseWarning = "Drops below the " .. requirement.skill .. " Defense reference for raid bosses"
    end
end

local function wornPurposeSwap(context, group, item, link, wornSlot, scope)
    local contexts = rating:GetPurposeContexts(context)
    local key = rating.SavedInputKey and rating:SavedInputKey("worn", wornSlot, scope.physical, scope.slot, scope.breakdown,
        scope.live, scope.useContextBuild, scope.threatMail)
    local function evaluate(purposeContext)
        local result = reuseComparison(purposeContext, item, link, key, nil, function()
            local swap = singleWornSwap(purposeContext, group, item, link, wornSlot, scope)
            if swap and swap.comparisonTrace and purposeContext.purpose then
                local trace = swap.comparisonTrace
                qualifyDefenseSwap(purposeContext, trace.before, trace.after, swap)
            end
            return swap
        end, {})
        local swap = result and copy(result)
        return swap, swap and swap.replacements or {}
    end
    if #contexts == 0 then return (evaluate(context)) end
    if context.purpose then
        local result = evaluate(context)
        if result then result.purpose = context.purpose end
        return result
    end
    return evaluatePurposes(contexts, evaluate)
end

local function wornSwap(context, group, item, link, wornSlot, scope)
    local build, missing = rating:WithCharacterBuild(context, scope.live)
    local result = rating:ComparePublishedBuilds(build, function(variant)
        return wornPurposeSwap(variant, group, item, link, wornSlot, scope)
    end)
    applyMissingBuild(result, missing)
    return result
end

local function explainBlockEffect(context, result, item)
    if not result or not result.conditional or result.unscoredHolyBlock ~= nil then return end
    local function unscored(piece)
        for _, rule in ipairs(piece and piece.effect_rules or {}) do
            if rule.trigger == "block" and rule.school == "holy" then
                local scorer, scenario = addon.ForeverScoring, context.referenceScenario
                if not scorer or not (scenario.effect_expectations or scenario.effect_benchmark) then return true end
                local shield = scorer:ReferenceItem(piece, piece.stats or {})
                local build = context.activeBuild
                local _, _, applied = scorer.ScoreLoadout({[17] = shield}, rating:ReferenceWeights(context),
                    build and build.profile.operations or {}, build and build.ranks or {}, scenario, context.raceId, context.level)
                if not (applied[17] and applied[17][rule.label]) then return true end
            end
        end
    end
    result.unscoredHolyBlock = unscored(item) or false
    for _, old in ipairs(result.replacements or {}) do
        if unscored(old.facts) then result.unscoredHolyBlock = true; break end
    end
end

function rating:GetGuideSwap(context, item, physical, slot, link, includeBreakdown)
    if not context or not item then return nil end
    local result = wornSwap(context, groupFor(item), item, link, nil, { physical = physical, slot = slot, breakdown = includeBreakdown })
    explainBlockEffect(context, result, item)
    return result
end

-- Re-evaluate against the legal loadout produced by the selected exact copy.
-- Rebuild its proposal from the current worn snapshot on every pool refresh.
function rating:GetComparisonBaseline(context, selected, physical)
    if not selected then return context end
    local facts = selected.stat_rank and selected.stat_rank.item
    local instance
    if selected.copyIdentity then
        for _, held in ipairs(context.ownedCopies) do
            local entry = held.entry or {}
            local identity = table.concat({held.item_link or "", entry.guid or "", entry.sourceId or ""}, "\031")
            if identity == selected.copyIdentity then instance, facts = held, held.facts; break end
        end
        if not instance or instance.state == "equipped" and instance ~= context.equipmentFacts[physical] then return end
    end
    if not facts or not recommended(context, facts, selected.slot)
        or not legalSwap(context, facts, physical, selected.slot, context.equipmentFacts) then return end
    -- Placement is independent of whether the previous item's stats could be
    -- read. An exact legal choice may be used even when its delta was unknown.
    local gear = copy(context.equipmentFacts)
    gear[physical] = instance or {facts = facts, key = facts.key, item_link = selected.item_link or ("item:" .. facts.id)}
    local ownership = copy(context.owned)
    ownership.unreadableEquipmentSlots = copy(ownership.unreadableEquipmentSlots or {})
    ownership.unreadableEquipmentSlots[physical] = nil
    if physical == "MainHand" then
        ownership.equippedTwoHand = selected.slot == "Two Hand"
        if ownership.equippedTwoHand then gear.OffHand, ownership.unreadableEquipmentSlots.OffHand = nil, nil end
    end
    local baseline = copy(context)
    baseline.owned, baseline.equipmentFacts, baseline.pools, baseline.ownedLoadouts = ownership, gear, {}, {}
    baseline.wornReference, baseline.loadoutMemo, baseline.unblockedBaselines = nil, nil, nil
    baseline.comparisonBase = context
    return baseline
end

function rating:ProjectPlacement(item, placement, pool)
    local known = pool.byVariant[item.key]
    if known then return known end
    local rank, tied, uncertain = 1, false, placement.conditional
    for _, peer in ipairs(pool.rows) do
        if peer.score == nil or peer.score < placement.score then break end
        if peer.score > placement.score then
            rank = rank + 1
        else
            tied, uncertain = true, uncertain or peer.conditional
        end
    end
    placement.rank, placement.total = rank, pool.count + 1
    placement.tied = tied or nil
    placement.conditional_tie = tied and uncertain or nil
    placement.projected = true
    placement.setup_rank = not pool.scope.context.guide or nil
    local best = math.max(pool.bestScore or -math.huge, placement.score)
    if placement.total > 1 and best > 0 then
        local tiers
        if placement.total <= 12 then
            local projected = {}
            for index = 1, pool.count do projected[index] = pool.rows[index] end
            table.insert(projected, rank, placement)
            tiers = placementTiers(projected, placement.total, best)
        end
        setRankTier(placement, best, tiers)
    end
    return placement
end

local function firstUsableSlot(context, group, item)
    for _, definition in ipairs(group.definitions) do
        local slot = targetSlot(item, definition)
        if slot and recommended(context, item, slot) then return slot end
    end
end

local function referencePlacement(context, item, slot)
    local reference = rating:GetGuideContext(context.class, context.spec, context.phase, context.level,
        context.race, context.faction)
    local known, pool, indexed = rating:GetGuideEntry(reference, slot, item.key)
    if known then return known, pool and pool.scope end
    local access = guideAccess(reference, item.id)
    if access == "future_phase" then
        return { item = item, slot = slot, phase = context.phase, level = context.level, status = access,
            future_phase = reference.futurePhases[item.id] }
    end
    if access == "route_out_of_scope" or access == "character_restriction" then
        if reference.leveling then
            local records = rating:GetLevelingSummary(reference)
            local entry = rating:LevelingPlacementAt(rating:GetLevelingRecord(records, slot, item.key), context.level)
            if entry then return entry end
            if indexed then return { item = item, slot = slot, phase = context.phase, level = context.level, status = "out_of_scope" } end
            local function at(level)
                local other = contextAtLevel(reference, "LEVELING", level)
                if recommended(other, item, slot) and inScope(other, item) then
                    local peers = rating:GetGuidePlacement(other, slot)
                    return peers.byVariant[item.key], peers.scope
                end
            end
            for level = math.max(context.level + 1, item.level), addon.maxLevelingLevel or 59 do
                local entry, scope = at(level)
                if entry then return entry, scope end
            end
            for level = context.level - 1, math.max(1, item.level), -1 do
                local entry, scope = at(level)
                if entry then return entry, scope end
            end
        end
        return { item = item, slot = slot, phase = context.phase, level = context.level, status = "out_of_scope" }
    end
    local placement = resultFor(context, item, nil, slot)
    if placement.score == nil then return placement end
    if indexed then return placement end
    return rating:ProjectPlacement(item, placement, pool), pool.scope
end

local function lookaheadPlacement(context, item)
    local cap = addon.maxLevelingLevel + 1
    if item.level > cap then return { status = "out_of_scope", phase = "PR" } end
    if item.excluded or item.has_random_stats or not permitted(item.classes, context.class)
        or not permitted(item.races, context.race) then return { status = "incompatible" } end

    local group = groupFor(item)
    local checkpoint = rating:GetWorkCheckpoint()
    -- Proficiency can unlock after the item's required level.
    for level = math.max(item.level, context.level + 1), cap do
        if checkpoint then checkpoint() end
        local phase = level == cap and "PR" or "LEVELING"
        local preview = context.tooltipLookahead
        if not preview or preview.level ~= level then
            preview = contextAtLevel(context, phase, level)
        end
        local slot = firstUsableSlot(preview, group, item)
        if slot then
            context.tooltipLookahead = preview
            if not inScope(preview, item) then return { status = "out_of_scope", phase = preview.phase }, nil, preview end
            local placement, scope = referencePlacement(preview, item, slot)
            return placement, scope, preview
        end
    end
    return { status = "incompatible" }
end

local EMPTY_CHOICE = { score = 0, order = math.huge }
local EMPTY_CHOICES = { EMPTY_CHOICE }

-- betterLoadout compares unrounded scores. An exchange can change the
-- last bit of (worn + left) + right even on stat-only rings. At most 22
-- pieces contribute. With 42 bits per scaled term every partial sum fits
-- in the 53-bit significand. The test never quantizes a player's stats.
local function exactRingTerm(value)
    return math.abs(value) <= 4294967296 and value * 1024 % 1 == 0
end

function rating:RingOrderRestrictions(loadout)
    local unsafe = {}
    for position, item in pairs(loadout) do
        if position ~= 11 and position ~= 12 then
            if not item.normalizedStats or item.procs or item.temporaryEnchant then return false end
            for _, rule in ipairs(item.effect_rules or {}) do
                if rule.temporary_weapon or rule.extra_weapon_slot == 11 or rule.extra_weapon_slot == 12 then return false end
            end
            for stat, value in pairs(item.normalizedStats) do
                if not exactRingTerm(value) then unsafe[stat] = true end
            end
        end
    end
    return unsafe
end

function rating:CanMirrorRing(instance, item, unsafe, eligible)
    if instance == EMPTY_CHOICE then return true end
    if not item or not instance.referenceItem or instance.referenceItem.item ~= item then return false end
    if eligible[item] ~= nil then return eligible[item] end
    eligible[item] = false
    if not item.normalizedStats or item.procs or item.shield or item.temporaryEnchant
        or item.effect_rules and next(item.effect_rules) or item.set_id or item.effect_set
        or item.set_bonuses and next(item.set_bonuses) or item.unreadable_effects or item.missing_effects then return false end
    for stat, value in pairs(item.normalizedStats) do
        if unsafe[stat] or not exactRingTerm(value) then return false end
    end
    eligible[item] = true
    return true
end

-- One copy in a higher priority wins a tie against two lower-priority copies.
local OWNED_PREFERENCE = { equipped = 9, bag = 3, bank = 1 }

local function ownedOption(context, outside, definition, instance, standalone)
    local item = instance.facts
    local slot = targetSlot(item, definition)
    if not slot or not (recommended(context, item, slot) or context.threatMail == instance and usable(context, item, slot)) then return nil end
    if slot == "Quiver" and instance.state == "equipped" and instance ~= context.equipmentFacts.Quiver then return nil end
    local capacity = swapCapacity(item, definition.key, slot, outside)
    if capacity < 1 then return nil end
    -- Two interchangeable positions use the same isolated item score.
    -- Capacity, movement preference and legal pairing remain positional.
    local known = standalone and standalone[instance]
    local points, conditional, uncertain
    if known and known.slot == slot then
        points, conditional, uncertain = known[1], known[2], known[3]
    else
        local stats
        stats, uncertain = swapStats(item, instance.item_link)
        points, conditional = score(context, item, nil, nil, stats, slot)
        if standalone then standalone[instance] = {points, conditional, uncertain, slot=slot} end
    end
    return { instance = instance, slot = slot, score = points, capacity = capacity,
        preference = instance == context.equipmentFacts[definition.key] and 27 or OWNED_PREFERENCE[instance.state],
        conditional = uncertain or conditional or (conditional == nil and hasUnscoredEffect(item)) }
end

local function compatiblePair(first, second)
    if not second.instance then return true end
    if not first.instance then
        local offHand = second.instance.facts
        return not offHand.weapon_subtype or offHand.requires_dual_wield == false
    end
    if first.slot == "Two Hand" or first.instance == second.instance then return false end
    return not sharesUniqueLimit(first.instance.facts, second.instance.facts)
        or (first.capacity >= 2 and second.capacity >= 2)
end

local function compareOwnedOptions(a, b)
    if a.score ~= b.score then return a.score > b.score end
    local first, second = a.preference or 0, b.preference or 0
    if first ~= second then return first > second end
    return a.order < b.order
end

function rating:UsesLiveDefenseReference(player)
    if not (player and player.spec and player.phase == "PR") then return end
    if player.usesDefenseReference ~= nil then return player.usesDefenseReference end
    local scenario = addon.ForeverScoring:GetPreset(player.class, player.spec, "pre_raid")
    for _, purpose in ipairs(scenario and scenario.purpose_models or {}) do
        if purpose.defense_reference then player.usesDefenseReference = true; return true end
    end
    player.usesDefenseReference = false
end

-- The pinned Camelot Skills panel and Paper Doll use the same live API.
function rating:ReadPlayerDefense()
    local api = UnitDefenseSkill or UnitDefense
    if not api then return end
    local skill, modifier = call(api, "player")
    if finite(skill) and finite(modifier) then return skill, modifier end
    return nil, nil, true
end

local function permanentDefense(context, items, evaluated, prefix)
    local scorer = addon.ForeverScoring
    if scorer and scorer.PermanentDefense then
        if prefix and scorer.PairDefense then
            return scorer:PairDefense(evaluated or scoringLoadout(scorer, items), context.referenceScenario, context.level, prefix)
        end
        return scorer:PermanentDefense(evaluated or scoringLoadout(scorer, items), context.referenceScenario, context.level)
    end
    local total = 0
    for _, instance in pairs(items or {}) do
        if instance.facts then total = total + (swapStats(instance.facts, instance.item_link).defense or 0) end
    end
    return total
end

function rating:DefenseReference(context, gear, evaluated, prefix)
    local reference = context.purpose and context.purpose.defense_reference
    if not reference or context.level < reference.minimum_level then return end
    local base = context.level * 5
    -- GetDetectedPlayerLevel is the capped leveling selector. The live
    -- reference also applies to the player's actual level at the cap.
    local actualLevel = context.activeBuild and call(UnitLevel, "player")
    if finite(actualLevel) and context.level == actualLevel then
        local captured = self.sharedComparisonDefense
        local skill, modifier, unavailable
        if captured then
            skill, modifier, unavailable = captured.skill, captured.modifier, captured.unavailable
        else
            skill, modifier, unavailable = self:ReadPlayerDefense()
        end
        if unavailable then
            -- Permanent contributions can still prove that a particular
            -- comparison is independent of the unreadable live total.
            return nil, nil, reference, permanentDefense(context, gear, evaluated, prefix)
        end
        if skill then
            -- A reward forecast can replace equipmentFacts with a projected
            -- outfit. Subtract the permanent contribution of the worn gear.
            local worn = context.wornDefenseFacts or context.equipmentFacts
            local live = skill + modifier
            if gear == worn then return live >= reference.skill, live, reference end
            local prior = context.defenseEquipment
            if not prior or prior.worn ~= worn or prior.scenario ~= context.referenceScenario then
                prior = {worn = worn, scenario = context.referenceScenario, value = permanentDefense(context, worn)}
                context.defenseEquipment = prior
            end
            base = live - prior.value
        end
    end
    local total = base + permanentDefense(context, gear, evaluated, prefix)
    return total >= reference.skill, total, reference
end

local function betterLoadout(proposal, best)
    if not best then return true end
    if proposal.protected ~= best.protected then return proposal.protected == true end
    return proposal.score > best.score or proposal.score == best.score and proposal.preference > best.preference
end

local function groupHas(choices, instance)
    return choices[1].instance == instance or choices[2].instance == instance
end

-- Each held copy can be requested later in either slot. Keep only the
-- winner for that position, in the same order as a constrained search.
local function rememberPlacement(byCopy, instance, proposal, ceiling)
    if not instance then return end
    local known = byCopy[instance]
    if not known then
        known = {}
        byCopy[instance] = known
    end
    if betterLoadout(proposal, known.best) then known.best = proposal end
    if ceiling then known.ceiling = math.max(known.ceiling or ceiling, ceiling) end
end

local function bestLoadout(firstChoices, secondChoices, value, trackAlternatives, without, placements)
    local checkpoint = rating:GetWorkCheckpoint()
    local best, alternatives = nil, trackAlternatives and {} or nil
    local defenseCeiling
    for _, first in ipairs(firstChoices) do
        if not value and best and first.score + secondChoices[1].score < best.score then break end
        for _, second in ipairs(secondChoices) do
            if checkpoint then checkpoint() end
            local total = first.score + second.score
            if not value and best and total < best.score then break end
            if (not without or first.instance ~= without and second.instance ~= without) and compatiblePair(first, second) then
                local conditional, protected, gear, defensePoints, ceiling
                if value then total, conditional, protected, gear, defensePoints, ceiling = value(first, second) end
                local preference = (first.preference or 0) + (second.preference or 0)
                if total then
                    if defensePoints then defenseCeiling = math.max(defenseCeiling or defensePoints, ceiling or defensePoints) end
                    local proposal = {first, second, score = total, conditional = conditional, preference = preference,
                        protected = protected, gear = gear, defensePoints = defensePoints}
                    if placements then
                        rememberPlacement(placements[1], first.instance, proposal, ceiling or defensePoints)
                        rememberPlacement(placements[2], second.instance, proposal, ceiling or defensePoints)
                    end
                    if betterLoadout(proposal, best) then
                        if alternatives then
                            -- Each current winner keeps the best pair it does not occupy.
                            -- A newly selected copy can use the previous winner immediately.
                            local previous = {}
                            for _, option in ipairs(proposal) do
                                local instance = option.instance
                                if instance and best then
                                    if groupHas(best, instance) then previous[instance] = alternatives[instance]
                                    else previous[instance] = best end
                                end
                            end
                            alternatives = previous
                        end
                        best = proposal
                    elseif alternatives then
                        for _, option in ipairs(best) do
                            local instance = option.instance
                            if instance and not groupHas(proposal, instance) and betterLoadout(proposal, alternatives[instance]) then
                                alternatives[instance] = proposal
                            end
                        end
                    end
                end
                if not value then break end
            end
        end
    end
    if best then best.defenseCeiling = defenseCeiling end
    return best, alternatives
end

local function gearSet(facts, sets)
    return facts.set_key or facts.effect_set and facts.effect_set.key or facts.set_id
        or sets[facts.id] or sets[tostring(facts.id)]
end

-- Set bonuses and shared unique limits can make the best choice depend on
-- other slots. Fit the connected groups together under each build's weights.
local function defenseSelectionUnconfirmed(proposal, ceiling)
    -- The score winner stays preferred for any live total if no competing
    -- legal setup can retain more permanent Defense.
    return proposal and ceiling and (not proposal.defensePoints or proposal.defensePoints < ceiling)
end

local function ownedPartners(context, group, offered)
    local catalog = BigBiSListData.character_scoring
    local sets = catalog and catalog.item_sets or {}
    local byGroup, byConstraint = {}, {}
    local function connect(grouped, key)
        byGroup[grouped.key] = byGroup[grouped.key] or {}
        byConstraint[key] = byConstraint[key] or {}
        byGroup[grouped.key][key], byConstraint[key][grouped.key] = true, grouped
    end
    local function register(facts)
        local set = gearSet(facts, sets)
        if not facts.slot or not (set or facts.unique_group_id or facts.unique_group) then return end
        local grouped = groupFor(facts)
        if #grouped.definitions == 0 then return end
        if set then connect(grouped, "set/" .. set) end
        if facts.unique_group_id then connect(grouped, "limit/id/" .. facts.unique_group_id) end
        if facts.unique_group then connect(grouped, "limit/name/" .. string.lower(facts.unique_group)) end
    end
    for _, item in ipairs(context.ownedCopies) do register(item.facts) end
    if offered then register(offered) end
    local linked, seen = {group}, {[group.key]=true}
    local index = 1
    while linked[index] do
        for key in pairs(byGroup[linked[index].key] or {}) do
            for name, partner in pairs(byConstraint[key]) do
                if not seen[name] then
                    seen[name] = true
                    linked[#linked + 1] = partner
                end
            end
        end
        index = index + 1
    end
    table.remove(linked, 1)
    table.sort(linked, function(a, b) return a.key < b.key end)
    return linked
end

local function buildOwnedLoadout(context, group, revision, checkpoint, offered, peer)
    local outside = copy(context.equipmentFacts)
    local partners = context.publishedBuild and not peer and ownedPartners(context, group, offered) or {}
    local options = {}
    local unresolved = context.owned.equippedOnly and "loading" or context.owned.bagsIncomplete and "unavailable" or nil
    local blocker = unresolved and { name = "bag contents" }
    local pending = {}
    local function markUnresolved(status, entry, item, stat)
        local id = entry and entry.item_id
        if id and status == "loading" then pending[id] = true end
        if not unresolved or status == "loading" and unresolved ~= "loading" then
            blocker = {id = id, name = item and item.name or entry and entry.name or id and ("Item " .. id), stat = stat}
        end
        if status == "loading" or not unresolved then unresolved = status or "unavailable" end
    end
    for _, definition in ipairs(group.definitions) do outside[definition.key] = nil end
    for _, partner in ipairs(partners) do
        for _, definition in ipairs(partner.definitions) do outside[definition.key] = nil end
    end
    local standalone = group.definitions[2] and {}
    for index, definition in ipairs(group.definitions) do
        -- Only a single-slot definition can use one bucket. Preserve
        -- inventory order, check unresolved copies below, and let partner
        -- discovery see every set and unique group in the complete snapshot.
        local choices, copies = {}, context.ownedCopies
        local inventory = rating.inventory
        if inventory and inventory.copies == copies and inventory.indexedCopies == #copies
            and #definition.slots == 1 and definition.key ~= "MainHand" and definition.key ~= "OffHand" then
            copies = inventory.bySlot[definition.slots[1]] or {}
        end
        for indexInPool, instance in ipairs(copies) do
            if checkpoint then checkpoint() end
            -- Keep ties with a later synthetic second copy in their original order.
            local order = copies[instance] or indexInPool
            local option = ownedOption(context, outside, definition, instance, standalone)
            if not option and instance.facts and targetSlot(instance.facts, definition)
                and armorRecommended(context, instance.facts, instance.facts.slot) == nil then
                markUnresolved(instance.status, instance.entry, instance.facts, "armor type")
            elseif option then
                option.hasPoints = option.score ~= nil
                if missingArmorFor(context, instance.facts) then
                    markUnresolved(instance.status, instance.entry, instance.facts, "Armor")
                elseif option.score ~= nil then
                    option.order = order
                    choices[#choices + 1] = option
                elseif instance.facts.utility or next(instance.facts.effects or {}) then
                    option.order, option.score = order, 0
                    choices[#choices + 1] = option
                else
                    markUnresolved(instance.status, instance.entry, instance.facts)
                end
            end
        end
        for _, copy in ipairs(context.unresolvedCopies) do
            if checkpoint then checkpoint() end
            local item = copy.item
            local slot = item and targetSlot(item, definition)
            if not item or (slot and not item.excluded
                and (not item.level or item.level <= context.level) and armorRecommended(context, item, slot) ~= false
                and fitsEquipment(context, item, slot)) then
                markUnresolved(copy.status, copy.entry, item)
            end
        end
        local worn = context.equipmentFacts[definition.key]
        if context.owned.unreadableEquipmentSlots and context.owned.unreadableEquipmentSlots[definition.key] then
            markUnresolved(nil, nil, {name = definition.label})
        elseif worn and (not worn.item_link or not worn.facts or not worn.facts.level) then
            local base = context.catalog.items[tostring(worn.entry.item_id)]
            markUnresolved(worn.status, worn.entry, worn.facts or base)
        end
        choices[#choices + 1] = EMPTY_CHOICE
        table.sort(choices, compareOwnedOptions)
        options[index] = choices
    end
    options[2] = options[2] or EMPTY_CHOICES
    local scenario, scorer = context.referenceScenario, addon.ForeverScoring
    local makeEvaluator
    if #partners > 0 then
        local partial = copy(context)
        partial.equipmentFacts = outside
        local layouts = {}
        for index, partner in ipairs(partners) do
            local pool = buildOwnedLoadout(partial, partner, revision, checkpoint, nil, true)
            layouts[index] = {group=partner, options=pool.options}
            if pool.unresolved then
                markUnresolved(pool.unresolved, nil, pool.blocker, pool.blocker and pool.blocker.stat)
                for id in pairs(pool.pending) do pending[id] = true end
            end
        end
        local function evaluatePartners(first, second)
            local yield = rating:GetWorkCheckpoint()
            local gear = copy(outside)
            gear[group.definitions[1].key] = first.instance
            if group.definitions[2] then gear[group.definitions[2].key] = second.instance end
            local best, defenseCeiling
            local function search(index, preference)
                if yield then yield() end
                local layout = layouts[index]
                if not layout then
                    local total, uncertainty = rating:ReferenceLoadout(context, gear)
                    local conditional
                    for _, definition in ipairs(group.definitions) do conditional = conditional or uncertainty[definition.inventorySlotId] end
                    for _, partner in ipairs(partners) do
                        for _, definition in ipairs(partner.definitions) do
                            conditional = conditional or uncertainty[definition.inventorySlotId]
                        end
                    end
                    local protected, _, _, defensePoints = rating:DefenseReference(context, gear)
                    if defensePoints then defenseCeiling = math.max(defenseCeiling or defensePoints, defensePoints) end
                    local proposal = {score=total, conditional=conditional, preference=preference,
                        protected=protected, defensePoints=defensePoints}
                    if betterLoadout(proposal, best) then
                        proposal.gear, best = copy(gear), proposal
                    end
                    return
                end
                local firstPos, secondPos = unpack(layout.group.definitions)
                local function legal(option, def)
                    return not option.instance or swapCapacity(option.instance.facts, def.key, option.slot, gear) > 0
                end
                for _, left in ipairs(layout.options[1]) do
                    if legal(left, firstPos) then
                        gear[firstPos.key] = left.instance
                        for _, right in ipairs(layout.options[2]) do
                            if compatiblePair(left, right) and (not secondPos or legal(right, secondPos)) then
                                if secondPos then gear[secondPos.key] = right.instance end
                                search(index + 1, preference + (left.preference or 0) + (right.preference or 0))
                                if secondPos then gear[secondPos.key] = nil end
                            end
                        end
                        gear[firstPos.key] = nil
                    end
                end
            end
            search(1, 0)
            if best then return best.score, best.conditional, best.protected, best.gear, best.defensePoints, defenseCeiling end
        end
        makeEvaluator = function() return evaluatePartners end
    elseif not peer and scorer and scorer.ReferenceItem
        and (context.activeBuild or scenario.sets or scenario.caps or scenario.conversions or scenario.effect_expectations
            or scenario.effect_benchmark) then
        -- Keep the two preferences separate even when the score is shared.
        -- A tooltip and a badge can resume different proposals against one
        -- owned baseline. Each search needs its own gear across yields.
        makeEvaluator = function()
            local gear = copy(outside)
            local mirrored = group.key == "Ring" and not (scenario and scenario.effect_expectations) and {}
            local unsafe, eligible, sameOrder
            -- A vacant finger changes sparse keys. Check the traversal of
            -- unchanged pieces once before reusing a one-ring result.
            local function emptyOrder(loadout)
                local alternate = copy(gear)
                alternate.Finger0, alternate.Finger1 = gear.Finger1, gear.Finger0
                local other = scoringLoadout(scorer, alternate)
                local previous
                for slot in pairs(loadout) do
                    if slot ~= 11 and slot ~= 12 then
                        repeat previous = next(other, previous) until previous ~= 11 and previous ~= 12
                        if slot ~= previous then return false end
                    end
                end
                return true
            end
            local prefix
            if (group.key == "Ring" or group.key == "Trinket") and #options[1] > 2 then
                prefix = {[group.definitions[1].inventorySlotId] = true, [group.definitions[2].inventorySlotId] = true,
                    gear = gear, pair = {}}
            end
            return function(first, second)
                local left, right = first.instance, second.instance
                gear[group.definitions[1].key] = left
                if group.definitions[2] then gear[group.definitions[2].key] = right end
                left, right = left or EMPTY_CHOICE, right or EMPTY_CHOICE
                local known = mirrored and mirrored[left] and mirrored[left][right]
                local total, conditional, evaluated
                if known then
                    total, conditional = known[1], known[2]
                else
                    local uncertain
                    total, uncertain, evaluated = rating:ReferenceLoadout(context, gear, nil, nil, prefix)
                    for _, definition in ipairs(group.definitions) do
                        conditional = conditional or uncertain[definition.inventorySlotId]
                    end
                    if mirrored and evaluated then
                        if unsafe == nil then
                            unsafe = rating:RingOrderRestrictions(evaluated)
                            eligible = {}
                        end
                        local empty = left == EMPTY_CHOICE or right == EMPTY_CHOICE
                        if empty and sameOrder == nil then sameOrder = emptyOrder(evaluated) end
                        if unsafe and (not empty or sameOrder) and rating:CanMirrorRing(left, evaluated[11], unsafe, eligible)
                            and rating:CanMirrorRing(right, evaluated[12], unsafe, eligible) then
                            mirrored[right] = mirrored[right] or {}
                            mirrored[right][left] = {total, uncertain[12] or uncertain[11]}
                        end
                    end
                end
                -- A mirrored hit has no ordered loadout for this placement.
                local protected, _, _, defensePoints = rating:DefenseReference(context, gear, evaluated, prefix)
                return total, conditional, protected, nil, defensePoints
            end
        end
    end
    local value = makeEvaluator and makeEvaluator()
    local placements = value and not peer and not offered and group.definitions[2] and #partners == 0 and {{}, {}}
    local baseline, alternatives = bestLoadout(options[1], options[2], value, value and not peer and not offered, nil, placements)
    local state = { outside = outside, options = options, placements = placements, unresolved = unresolved, makeEvaluator = makeEvaluator, revision = revision,
        blocker = blocker, pending = pending, alternatives = alternatives or {}, baseline = baseline }
    return state
end

local function ownedLoadout(context, group)
    local revision = addon.ForeverScoring and addon.ForeverScoring.revision
    local checkpoint = rating:GetWorkCheckpoint()
    while true do
        local request = context.ownedLoadouts[group.key]
        if not request or request.revision ~= revision then
            if not checkpoint then
                local state = buildOwnedLoadout(context, group, revision)
                context.ownedLoadouts[group.key] = state
                return state
            end
            request = {revision = revision, thread = coroutine.create(function()
                return buildOwnedLoadout(context, group, revision, coroutine.yield)
            end)}
            context.ownedLoadouts[group.key] = request
        elseif not request.thread then return request end
        -- The active consumer advances the same physical loadout, even if the first view was closed.
        local previous = rating.sharedLoadoutThread
        rating.sharedLoadoutThread = request.thread
        local ok, result = coroutine.resume(request.thread)
        rating.sharedLoadoutThread = previous
        if not ok then context.ownedLoadouts[group.key] = nil; error(result) end
        if coroutine.status(request.thread) == "dead" then
            context.ownedLoadouts[group.key] = result
            return result
        end
        if checkpoint then checkpoint(result) end
        revision = addon.ForeverScoring and addon.ForeverScoring.revision
    end
end

local function ownedProposal(context, group, state, instance, quantity, layouts)
    local best, chosen, chosenIndex, defenseCeiling
    local value
    local standalone = group.definitions[2] and {}
    for index, definition in ipairs(group.definitions) do
        local prior = state.placements and (not quantity or quantity == 1) and state.placements[index][instance]
        local option = prior and prior.best[index] or ownedOption(context, state.outside, definition, instance, standalone)
        if option then
            -- A reviewed effect-only item still needs a legal target slot.
            if not prior then
                option.hasPoints = option.score ~= nil
                option.score = option.score or 0
            end
            local complementary = state.options[3 - index]
            local other = group.definitions[3 - index]
            if other and quantity and quantity > 1 then
                local extra = ownedOption(context, state.outside, other, copy(instance))
                if extra and extra.score then
                    complementary = {}
                    for _, choice in ipairs(state.options[3 - index]) do complementary[#complementary + 1] = choice end
                    complementary[#complementary + 1] = extra
                    extra.order = #complementary
                    table.sort(complementary, compareOwnedOptions)
                end
            end
            local first = index == 1 and { option } or complementary
            local second = index == 2 and { option } or complementary
            local proposal
            if prior then
                -- The aggregate ceiling below belongs to this request only.
                proposal = copy(prior.best)
                proposal.defenseCeiling = prior.ceiling
            else
                value = value or state.makeEvaluator and state.makeEvaluator()
                proposal = bestLoadout(first, second, value)
            end
            if proposal and proposal.defenseCeiling then
                defenseCeiling = math.max(defenseCeiling or proposal.defenseCeiling, proposal.defenseCeiling)
            end
            if proposal and layouts then layouts[index] = proposal end
            if proposal and betterLoadout(proposal, best) then
                best, chosen, chosenIndex = proposal, option, index
            end
        end
    end
    if best then best.defenseCeiling = defenseCeiling end
    return best, chosen, chosenIndex
end

local function ownedWeightReversal(context, group, instance, quantity, delta, models)
    if not models or delta == 0 then return end
    local cache = context.sensitivityContexts
    if not cache then cache = {}; context.sensitivityContexts = cache end
    for index, points in ipairs(models) do
        local alternate = cache[points]
        if not alternate then
            alternate = scoringProjection(context, buildWeights(context.weights, points),
                context.referenceScenario, context.isolatedScenario, "sensitivity-" .. index, context.activeBuild)
            cache[points] = alternate
        end
        local baseline = ownedLoadout(alternate, group)
        if baseline.baseline and not baseline.unresolved then
            local proposed = ownedProposal(alternate, group, baseline, instance, quantity)
            if proposed then
                local alternative = proposed.score - baseline.baseline.score
                if delta * alternative < -0.000001 then return alternative end
            end
        end
    end
end

local function groupGear(group, state, choices)
    if choices.gear then return copy(choices.gear) end
    local gear = copy(state.outside)
    for index, definition in ipairs(group.definitions) do gear[definition.key] = choices[index].instance end
    return gear
end

local function ownedAlternative(context, group, state, held, winningGear)
    local alternative = state.alternatives[held]
    if alternative == nil then
        alternative = not state.makeEvaluator and bestLoadout(state.options[1], state.options[2], nil, nil, held) or false
        state.alternatives[held] = alternative
    end
    if not alternative then return end
    local before = groupGear(group, state, alternative)
    local result = {delta = state.baseline.score - alternative.score, replacements = {}, retained = {}, incoming = {},
        conditional = alternative.conditional, candidate = referenceItem(held)}
    local previous, current = {}, {}
    for key, piece in pairs(before) do previous[piece] = key end
    for key, piece in pairs(winningGear) do current[piece] = key end
    for _, definition in ipairs(addon.equipmentSlots) do
        local key = definition.key
        local old, new = before[key], winningGear[key]
        if old and not current[old] then result.replacements[#result.replacements + 1] = referenceItem(old, definition.label) end
        if new and not previous[new] then result.incoming[#result.incoming + 1] = referenceItem(new, definition.label) end
    end
    for index, definition in ipairs(group.definitions) do
        local winner, previousChoice = state.baseline[index], alternative[index]
        if not state.makeEvaluator then result.conditional = result.conditional or previousChoice.conditional end
        if winner.instance and previous[winner.instance] then
            result.retained[#result.retained + 1] = referenceItem(winner.instance, definition.label)
        end
    end
    traceComparison(context, result, before, winningGear, held.facts, "owned")
    qualifyProcSwap(result)
    qualifyShieldBlock(result)
    qualifyAttackStats(result)
    return result
end

local function findOwnedCopy(context, candidate)
    local preferred = context.ownedFacts[candidate.key]
    if not preferred or not candidate.item_link then return preferred end
    for _, instance in ipairs(context.ownedCopies) do
        if instance.key == candidate.key
            and rating:SameExactItemLink(candidate.entry.item_id, instance.item_link, candidate.item_link) then
            return instance
        end
    end
end

local function equipSwap(context, group, state, worn, proposal, index)
    local previous = context.equipmentFacts
    local proposed = copy(previous)
    for position, definition in ipairs(group.definitions) do
        proposed[definition.key] = proposal[position].instance
    end
    for position, definition in ipairs(group.definitions) do
        local choice = proposal[position]
        if choice.instance and not legalSwap(context, choice.instance.facts, definition.key, choice.slot, proposed) then return end
    end
    local oldValue, oldUncertain, oldLoadout = rating:ReferenceLoadout(context, previous)
    local newValue, newUncertain, newLoadout = rating:ReferenceLoadout(context, proposed)
    if oldValue == nil or newValue == nil or newValue <= oldValue then return nil end
    local result = { delta = newValue - oldValue, definition = group.definitions[index], incoming = {}, replacements = {}, retained = {},
        basis = context.activeBuild and "active" or "reference" }
    for position, definition in ipairs(group.definitions) do
        local old, new = worn[position].instance, proposal[position].instance
        if new then
            local target = groupHas(worn, new) and result.retained or result.incoming
            target[#target + 1] = referenceItem(new, definition.label)
        end
        if old and not groupHas(proposal, old) then
            result.replacements[#result.replacements + 1] = referenceItem(old, definition.label)
        end
        if old ~= new or group.weapons then
            local id = definition.inventorySlotId
            result.conditional = result.conditional or oldUncertain[id] or newUncertain[id]
            if new and context.activeBuild then
                result.conditional = result.conditional or addon.ForeverScoring:HasUnmodeledSwap(
                    context.activeBuild, new.facts, id, proposal[position].slot)
            end
        end
    end
    traceComparison(context, result, previous, proposed, proposal[index].instance.facts, "equipped")
    result.weightReversal = weightReversal(result.comparisonTrace, result.delta)
    result.conditional = result.conditional or result.weightReversal ~= nil
    local step = rating.work and rating.work.stepReserveMs and rating:GetWorkCheckpoint()
    if step then step(.10) end
    qualifyProcSwap(result)
    qualifyShieldBlock(result)
    qualifyAttackStats(result, oldLoadout, newLoadout)
    qualifyDefenseSwap(context, previous, proposed, result)
    if rating:ReliableGain(result) then
        local retained = copy(previous)
        for position, definition in ipairs(group.definitions) do
            local old = worn[position].instance
            if old and not groupHas(proposal, old) then retained[definition.key] = nil end
        end
        if not result.replacements[1] then result.status = "empty" end
        setRoleChange(context, result, previous, retained, proposed)
    end
    return result
end

local function getEquipActions(context, group, state)
    if state.actions then return state.actions end
    local worn, actions, changes = { EMPTY_CHOICE, EMPTY_CHOICE }, {}, {}
    for index, definition in ipairs(group.definitions) do
        local instance = context.equipmentFacts[definition.key]
        if instance and instance.facts then
            local slot = targetSlot(instance.facts, definition)
            worn[index] = { instance = instance, slot = slot,
                capacity = swapCapacity(instance.facts, definition.key, slot, state.outside) }
        end
    end
    local best = state.baseline
    for index, choice in ipairs(best) do
        if choice.instance and not groupHas(worn, choice.instance) then changes[#changes + 1] = index end
    end
    local first, second = { best[1], worn[2] }, { worn[1], best[2] }
    local independent = #changes == 2 and compatiblePair(first[1], first[2]) and compatiblePair(second[1], second[2])
    local combined
    for _, index in ipairs(changes) do
        local action = independent and equipSwap(context, group, state, worn, index == 1 and first or second, index)
        if not rating:ReliableGain(action) then
            if combined == nil then combined = equipSwap(context, group, state, worn, best, index) or false end
            if rating:ReliableGain(combined) or not action then action = combined or nil end
        end
        actions[best[index].instance] = action
    end
    state.actions = actions
    return actions
end

local badgeFields = {"status", "delta", "blocker", "pending", "conditional", "blockReversal",
    "purposeUncertainty", "attackUncertainty", "weightReversal", "equippedComparison"}

local function singlePurposeSwap(context, group, candidate, quantity, held)
    local container = containerComparison(context, group, candidate.facts)
    if container then return container end
    if missingArmorFor(context, candidate.facts) then
        local status = candidate.status or (context.pending and context.pending[candidate.facts.id] and "loading")
        local missing = missingSwapStat(candidate.facts, "Armor", status)
        missing.slot = firstUsableSlot(context, group, candidate.facts)
        return missing
    end
    local state = ownedLoadout(context, group)
    local instance = held or candidate
    local facts = candidate.facts
    local sets = BigBiSListData.character_scoring and BigBiSListData.character_scoring.item_sets or {}
    if context.publishedBuild and not held and (gearSet(facts, sets) or facts.unique_group_id or facts.unique_group) then
        -- A new piece can connect this slot to a group of owned alternatives.
        state = buildOwnedLoadout(context, group, addon.ForeverScoring.revision,
            rating:GetWorkCheckpoint(), candidate.facts)
    end
    local situations = #group.definitions == 2 and rating:GetPublishedSituations(context.class,
        context.spec, context.phase, candidate.facts.id, candidate.item_link)
    local alternatives = situations and #situations.rows > 0 and {} or nil
    local baseline = state.baseline
    local winner = held and groupHas(baseline, held)
    local best, chosen, chosenIndex
    if winner and not alternatives then
        best, chosenIndex = baseline, baseline[1].instance == held and 1 or 2
        chosen = baseline[chosenIndex]
    else
        best, chosen, chosenIndex = ownedProposal(context, group, state, instance, quantity, alternatives)
    end
    if not best then return nil end
    local previousGear = state.baselineGear
    if not previousGear then previousGear = groupGear(group, state, baseline); state.baselineGear = previousGear end
    local retained = copy(previousGear)
    local other = best[3 - chosenIndex].instance
    local gear = groupGear(group, state, best)
    local result = { definition = group.definitions[chosenIndex], slot = chosen.slot, gear = gear, replacements = {},
        delta = chosen.hasPoints and (best.score - baseline.score) or nil, basis = context.activeBuild and "active" or "reference",
        conditional = best.conditional or baseline.conditional, ownership = held and held.state or nil }
    for index, definition in ipairs(group.definitions) do
        local proposed = best[index].instance
        gear[definition.key] = proposed
        local previous = baseline[index].instance
        if not state.makeEvaluator then
            result.conditional = result.conditional or baseline[index].conditional or best[index].conditional
        end
        if (previous and previous.state == "bank") or (other and other.state == "bank") then result.bank = true end
        if #group.definitions == 2 and previous then
            result.ownedSetup = result.ownedSetup or {}
            result.ownedSetup[#result.ownedSetup + 1] = referenceItem(previous, definition.label)
            if group.weapons then result.weaponSetup = result.ownedSetup end
        end
        if previous and not groupHas(best, previous) then
            retained[definition.key] = nil
            result.replacements[#result.replacements + 1] = referenceItem(previous, definition.label)
        end
    end
    if best.gear then
        for _, definition in ipairs(addon.equipmentSlots) do
            local before, after = previousGear[definition.key], gear[definition.key]
            if before and before ~= after and not contains(group.definitions, definition) then
                retained[definition.key] = nil
                result.bank = result.bank or before.state == "bank" or after and after.state == "bank"
                result.replacements[#result.replacements + 1] = referenceItem(before, definition.label)
            end
        end
    end
    if result.delta and result.delta > 0 and not state.unresolved then setRoleChange(context, result, previousGear, retained, gear) end
    if finite(result.delta) and not state.unresolved then
        traceComparison(context, result, previousGear, gear, candidate.facts, "owned")
        result.comparisonTrace.definitions = group.definitions
        if context.referenceScenario.weight_alternatives then
            result.weightReversal = ownedWeightReversal(context, group, instance, quantity, result.delta,
                context.referenceScenario.weight_alternatives)
            result.conditional = result.conditional or result.weightReversal ~= nil
        end
        local spellAlternative = ownedWeightReversal(context, group, instance, quantity, result.delta,
            context.referenceScenario.spell_damage_sensitivity)
        if spellAlternative then
            result.attackUncertainty = "Spell damage value varies with rotation"
            result.alternativeGain = spellAlternative > 0 or nil
            result.conditional = true
        end
        qualifyProcSwap(result)
        qualifyShieldBlock(result)
        qualifyAttackStats(result)
    end
    if context.activeBuild and addon.ForeverScoring:HasUnmodeledSwap(context.activeBuild, candidate.facts,
        result.definition.inventorySlotId, result.slot) then result.conditional = true end
    local badge
    if state.unresolved then
        result.delta, result.status = nil, state.unresolved
        result.blocker, result.pending = state.blocker, state.pending
    elseif (candidate.facts.unique_group or candidate.facts.unique_group_id) and next(context.owned.unreadableEquipmentSlots or {}) then
        result.delta, result.status, result.comparisonTrace = nil, "unavailable", nil
    elseif not result.blocker and winner then
        result.status = "best_owned"
        result.hasOwnedAlternative = chosen.hasPoints
        if held.state == "bag" or held.state == "bank" then
            local action = getEquipActions(context, group, state)[held]
            if rating:ReliableGain(action) then
                result.equipSwap, result.equipNow = action, held.state == "bag"
                for _, partner in ipairs(action.incoming) do
                    if partner.state == "bank" then result.equipNow = false end
                end
            elseif action then
                result.equippedComparison = action
                badge = {}
                for _, field in ipairs(badgeFields) do badge[field] = result[field] end
                badge.equippedComparison, badge.conditional = action, true
                badge.blockReversal, badge.weightReversal = action.blockReversal, action.weightReversal
                badge.purposeUncertainty, badge.attackUncertainty = action.purposeUncertainty, action.attackUncertainty
                if action.blocker then blockSwap(badge, action) end
            end
        end
    elseif not result.blocker and not result.replacements[1] then
        result.status = "empty"
    end
    if alternatives and not state.unresolved and not result.blocker then
        result.situationLayouts = {}
        for index, proposal in pairs(alternatives) do
            if index ~= chosenIndex then
                result.situationLayouts[#result.situationLayouts + 1] = {
                    comparisonTrace = {before = previousGear, after = groupGear(group, state, proposal)},
                }
            end
        end
    end
    local alternate = winner and state.alternatives[held]
    local uncertainBaseline = defenseSelectionUnconfirmed(baseline, baseline.defenseCeiling)
        or defenseSelectionUnconfirmed(best, best.defenseCeiling)
        or defenseSelectionUnconfirmed(alternate, baseline.defenseCeiling)
        or result.equippedComparison and result.equippedComparison.defenseUnconfirmed
    qualifyDefenseSwap(context, previousGear, gear, result, uncertainBaseline)
    if result.defenseWarning then
        result.equipNow = false
        if badge then badge.conditional = true end
    end
    result.badgeEvidence = not result.defenseUnconfirmed and badge or nil
    return result
end

-- Each purpose owns its weights and its legal paired-slot baseline. Sharing the
-- default winner here silently compares threat gear with the wrong owned item.
function rating:GetPurposeContexts(context)
    if context.purpose then return {context} end
    local revision = addon.ForeverScoring and addon.ForeverScoring.revision
    if context.purposeContexts and context.purposeRevision == revision then return context.purposeContexts end
    local contexts = {}
    for _, purpose in ipairs(context.referenceScenario.purpose_models or {}) do
        local weights = weightsAtLevel(purpose.weights, context.level)
        if weights then
            local derived = copy(context)
            derived.loadoutMemo, derived.unblockedBaselines, derived.referenceScores = nil, nil, nil
            derived.purpose, derived.weights = purpose, weights
            derived.key = context.key and (context.key .. "\031" .. purpose.id)
            derived.packedGuide, derived.coreGuide, derived.guideChoices = nil, nil, nil
            derived.phaseGuideIndex, derived.phaseGuideCandidates, derived.shortlist = nil, nil, nil
            derived.gearScore, derived.advisoryResults = nil, nil
            derived.ownedLoadouts, derived.opportunities, derived.pools = {}, {}, {}
            derived.heldComparisons, derived.liveLevelingSwaps, derived.tooltipLookahead = nil, nil, nil
            derived.wornReference = nil
            derived.purposeContexts, derived.lastTooltip, derived.savedOpportunities, derived.savedComparisonScope = nil, nil, nil, nil
            derived.publishedBuildContexts, derived.sensitivityContexts = nil, nil
            derived.referenceScenario = purposeScenario(context.referenceScenario, purpose)
            derived.referenceScenario.weight_alternatives, derived.referenceScenario.purpose_models = nil, nil
            derived.isolatedScenario = purposeScenario(context.isolatedScenario, purpose)
            derived.isolatedScenario.weight_alternatives, derived.isolatedScenario.purpose_models = nil, nil
            if context.activeBuild then
                derived.activeBuild = copy(context.activeBuild)
                derived.activeBuild.weights, derived.activeBuild.scenario = weights, derived.referenceScenario
                for _, key in ipairs({"baseline", "baselineEffects", "baselineItemEffects", "baselineSets", "baselineBreakdown",
                    "roleBaseline", "alternativeBaselines", "comparisonRoleWeights", "slots"}) do derived.activeBuild[key] = nil end
                derived.activeBuild.slots = {}
            end
            if context.guaranteedRewards then
                derived = self:WithGuaranteedRewards(derived, context.guaranteedRewards)
            end
            contexts[#contexts + 1] = derived
        end
    end
    context.purposeContexts, context.purposeRevision = contexts, revision
    return contexts
end

local endgamePurposes = {
    damage = "Damage", survival = "Survivability", threat = "Threat", sustained = "Sustain", throughput = "Throughput",
}

function rating:GetEndgamePurpose(class, spec, requested)
    local data = model()
    local profile = data and data.profiles[class .. "/" .. spec]
    local role = profile and profile.role
    local id = role == "healer" and (requested == "throughput" and "throughput" or "sustained")
        or role == "tank" and (requested == "threat" and "threat" or "survival") or "damage"
    return id, endgamePurposes[id]
end

function rating:ForPurpose(context, requested, live)
    if not context or context.phase ~= "PR" then return context end
    local id, label = self:GetEndgamePurpose(context.class, context.spec, requested)
    context = context.endgameBase or context
    local missing
    if live ~= nil then context, missing = self:WithCharacterBuild(context, live) end
    for _, derived in ipairs(self:GetPurposeContexts(context)) do
        if derived.purpose.id == id then
            local key = missing and "qualifiedEndgameContext" or "endgameContext"
            local selected = derived[key]
            if not selected or selected.missingBuild ~= missing then
                -- Badge and tooltip projections retain their original presentation
                -- and combined reference pages. The list owns its selected page.
                selected = copy(derived)
                selected.purpose = copy(derived.purpose)
                selected.purpose.label = label
                selected.endgameBase = context
                selected.missingBuild = missing
                selected.packedGuide, selected.coreGuide, selected.guideChoices = nil, nil, nil
                selected.referenceScores, selected.pools = nil, {}
                derived[key] = selected
            end
            return selected
        end
    end
end

local function legacyPurposeResult(context, saved)
    if not saved then return end
    if context.publishedBuild and saved.namedBuildsCompared then
        local trace = saved.comparisonTrace
        local active = trace and trace.context and trace.context.publishedBuild
        if active ~= context.publishedBuild then
            local match
            for _, outcome in ipairs(saved.buildOutcomes or {}) do
                if outcome.id == context.publishedBuild then match = outcome.swap or outcome.result; break end
            end
            saved = match
        end
    end
    if not saved then return end
    if context.purpose and saved.purposes then
        for _, purpose in ipairs(saved.purposes) do
            if purpose.id == context.purpose.id then
                local result = copy(purpose.result)
                result.baselineNames = purpose.baseline
                return result
            end
        end
    elseif not saved.purposes and (not context.purpose or saved.purpose and saved.purpose.id == context.purpose.id) then
        return saved
    end
end

local function ownedPurposeSwap(context, group, candidate, quantity, held, readLegacy, badgeOnly)
    local contexts = rating:GetPurposeContexts(context)
    local key = quantity and quantity ~= 1 and ("owned/" .. quantity) or "owned"
    local function evaluate(purposeContext)
        local groups = {[group.key] = true}
        if purposeContext.publishedBuild then
            local sets = BigBiSListData.character_scoring.item_sets or {}
            local offered = not held and candidate.facts
            if not (offered and (gearSet(offered, sets) or offered.unique_group_id or offered.unique_group)) then offered = nil end
            local byGroup = purposeContext.comparisonGroups
            if not byGroup or byGroup.context ~= purposeContext then
                byGroup = {context = purposeContext, values = {}}
                purposeContext.comparisonGroups = byGroup
            end
            local peers = not offered and byGroup.values[group.key]
            if not peers then
                peers = ownedPartners(purposeContext, group, offered)
                if not offered then byGroup.values[group.key] = peers end
            end
            for _, peer in ipairs(peers) do groups[peer.key] = true end
        end
        local result = reuseComparison(purposeContext, candidate.facts, candidate.item_link, key, held, function()
            local swap = singlePurposeSwap(purposeContext, group, candidate, quantity, held)
            if swap and purposeContext.purpose and not swap.blocker then
                local names, state = {}, ownedLoadout(purposeContext, group)
                for index, definition in ipairs(group.definitions) do
                    local instance = state.baseline[index].instance
                    if instance then names[#names + 1] = referenceItem(instance, definition.label) end
                end
                swap.baselineNames = names
            end
            return swap
        end, groups, function()
            if readLegacy then return legacyPurposeResult(purposeContext, readLegacy()) end
        end)
        if not result then return end
        local swap = copy(result)
        local badge = badgeOnly and result.badgeEvidence
        if badge then
            for _, field in ipairs(badgeFields) do swap[field] = badge[field] end
            swap.ownedAlternative = nil
        elseif not badgeOnly and held and not swap.defenseUnconfirmed then
            if result.hasOwnedAlternative and not swap.ownedAlternative then
                local alternative = reuseComparison(purposeContext, candidate.facts, held.item_link, "owned alternative", held, function()
                    local state = ownedLoadout(purposeContext, group)
                    local previous = state.baselineGear or groupGear(group, state, state.baseline)
                    return ownedAlternative(purposeContext, group, state, held, previous)
                end, groups)
                if alternative then
                    swap.ownedAlternative = alternative
                    swap.conditional = swap.conditional or alternative.conditional
                    swap.blockReversal = swap.blockReversal or alternative.blockReversal
                    swap.purposeUncertainty = swap.purposeUncertainty or alternative.purposeUncertainty
                    swap.attackUncertainty = swap.attackUncertainty or alternative.attackUncertainty
                end
            end
            if (held.state == "bag" or held.state == "bank") and not swap.equipSwap and not swap.equippedComparison then
                swap.equippedComparison = reuseComparison(purposeContext, candidate.facts, held.item_link, "held against worn", nil,
                    function()
                        local worn = singleWornSwap(purposeContext, group, candidate.facts, held.item_link, nil, {useContextBuild = true})
                        local trace = worn and worn.comparisonTrace
                        if trace then qualifyDefenseSwap(purposeContext, trace.before, trace.after, worn) end
                        return worn
                    end, {})
            end
        end
        swap.badgeEvidence, swap.hasOwnedAlternative = nil, nil
        swap.purpose = purposeContext.purpose
        return swap, result.baselineNames or {}
    end
    if #contexts == 0 or context.purpose then return (evaluate(context)) end
    return evaluatePurposes(contexts, evaluate)
end

local function ownedSwap(context, group, candidate, quantity, held, legacy, badgeOnly)
    local attempted, restored
    local function readLegacy()
        if not attempted then attempted, restored = true, legacy() end
        return restored
    end
    return rating:ComparePublishedBuilds(context, function(variant)
        return ownedPurposeSwap(variant, group, candidate, quantity, held, legacy and readLegacy, badgeOnly)
    end)
end

-- Compare the Mail piece in the Threat model against the Plate-only
-- owned loadout, including banked gear.
function rating:GetTankMailThreat(context, candidate, live)
    local item = candidate.facts
    local tiers = armorTiers(context, item.slot)
    if not (tiers and tiers[2] and tiers[2][2] == "Plate" and context.level >= tiers[2][1]
        and item.armor_type == "Mail" and usable(context, item, item.slot)) then return end

    local build, missing = self:WithCharacterBuild(context, live)
    if missing then return nil, "unavailable" end
    local threat, defense
    for _, purpose in ipairs(self:GetPurposeContexts(build)) do
        if purpose.purpose.id == "threat" then threat = purpose end
        if purpose.purpose.id == "survival" then defense = purpose end
    end
    if not threat then return nil, "unavailable" end
    local group = groupFor(item)
    local state = ownedLoadout(threat, group)
    if state.unresolved then return nil, state.unresolved, state.pending end
    local plate = state.baseline[1].instance
    if not plate or plate.facts.armor_type ~= "Plate" then return end
    local exception = copy(threat)
    exception.threatMail = candidate
    local swap = singlePurposeSwap(exception, group, candidate)
    if not swap or swap.status == "empty" or self:GetUpgradeStrength(swap) ~= 5 then return end

    local worn = singleWornSwap(threat, group, item, candidate.item_link, nil, {threatMail = true})
    if worn and (worn.status == "loading" or worn.status == "unavailable" or worn.blocker) then
        return nil, worn.status or "unavailable", worn.pending
    end
    if not self:ReliableGain(worn) or worn.defenseWarning then return end
    if defense then
        local baselineSafe, _, _, baselinePoints = self:DefenseReference(defense, state.baselineGear)
        local currentSafe, _, _, currentPoints = self:DefenseReference(defense, threat.equipmentFacts)
        local proposedSafe, _, _, proposedPoints = self:DefenseReference(defense, swap.gear)
        if (baselineSafe or currentSafe) and proposedSafe == false then return end
        if proposedPoints and (baselinePoints and baselinePoints > proposedPoints or currentPoints and currentPoints > proposedPoints) then return end
    end
    return swap
end

function rating:PurposeAdvice(result)
    result = result and (result.forecast or result)
    if result and result.threatAdvice then return "Threat-only upgrade", true end
    if result and result.buildOutcomes then
        local lines, favorable = {}, false
        for _, build in ipairs(result.buildOutcomes) do
            local wording = build.relation == "upgrade" and (build.conditional and "possible upgrade" or "upgrade")
                or build.relation == "downgrade" and (build.conditional and "possible downgrade" or "downgrade")
                or build.relation == "best_owned" and "best owned" or build.relation == "tie" and "similar" or "unavailable"
            lines[#lines + 1] = build.label .. " " .. wording
            favorable = favorable or build.relation == "upgrade" and (not result.activeGuideBuild or result.activeGuideBuild == build.id)
        end
        return table.concat(lines, " · "), favorable, lines
    end
    if not result or not result.purposes then return end
    if #result.purposes == 1 and result.purposes[1].id == "damage" then return end
    local lines, favorable = {}, false
    for _, evaluation in ipairs(result.purposes) do
        local names = {}
        for _, item in ipairs(evaluation.baseline or {}) do names[#names + 1] = item.name end
        local baseline = table.concat(names, " + ")
        local label = evaluation.label
        local line
        if evaluation.result.defenseUnconfirmed then
            line = label .. " unconfirmed while current Defense is unavailable"
        elseif evaluation.relation == "upgrade" then
            line = (evaluation.confidence == "conditional" and "Possible " or "") .. label .. " upgrade"
                .. (baseline ~= "" and (" over " .. baseline) or " for an empty slot")
            favorable = true
        elseif evaluation.relation == "best_owned" then
            line, favorable = (evaluation.confidence == "conditional" and "May be best you own for " or "Best you own for ") .. label:lower(), true
        elseif evaluation.relation == "tie" then line = "Comparable for " .. label:lower()
        elseif evaluation.relation == "unavailable" then
            line = "Can't compare " .. label:lower() .. " yet"
            if evaluation.result.blocker then line = line .. " · " .. self:GuideItemDependency(evaluation.result) end
        elseif baseline ~= "" then
            line = baseline .. (evaluation.confidence == "conditional" and " may be better for " or " remains better for ") .. label:lower()
        end
        if line then lines[#lines + 1] = line end
    end
    if result.defenseWarning then lines[#lines + 1] = result.defenseWarning end
    if result.buildUnavailable then lines[#lines + 1] = self:ComparisonConcern(nil, result) end
    return table.concat(lines, "; "), favorable, lines
end

function rating:RankPurposeRewards(assessments)
    local purposes, used = {}, false
    for _, assessment in ipairs(assessments) do
        local result = assessment.result
        used = used or result.purposes and #result.purposes > 1
        assessment.bestChoice, assessment.tiedChoice, assessment.bestPurposes = nil, nil, nil
        if not result.buildUnknownSplit and not result.buildUnavailable and not result.blocker and not result.defenseWarning then
            for _, evaluation in ipairs(result.purposes or {}) do
                local gain = self:ReliableGain(evaluation.result)
                if gain then
                    local best = purposes[evaluation.id]
                    if not best or gain > best.gain then
                        best = {gain = gain, label = evaluation.label, winners = {}}
                        purposes[evaluation.id] = best
                    end
                    if gain == best.gain then best.winners[#best.winners + 1] = assessment end
                end
            end
        end
    end
    if not used then return false end
    local winners, count, purposeCount, wins = {}, 0, 0, {}
    local ids = {}
    for id in pairs(purposes) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local purpose = purposes[id]
        purposeCount = purposeCount + 1
        for _, assessment in ipairs(purpose.winners) do
            if not winners[assessment] then winners[assessment], count = true, count + 1 end
            wins[assessment] = (wins[assessment] or 0) + 1
            assessment.bestPurposes = assessment.bestPurposes or {}
            assessment.bestPurposes[#assessment.bestPurposes + 1] = purpose.label
        end
    end
    local allTie = count > 1
    for assessment in pairs(winners) do allTie = allTie and wins[assessment] == purposeCount end
    for assessment in pairs(winners) do
        assessment.bestChoice, assessment.tiedChoice = count == 1, allTie
    end
    return true
end

local function previewTooltipItem(context, candidate, quantity, held, scope)
    local item = candidate.facts
    local placement, rankScope, preview = lookaheadPlacement(context.guaranteedBase or context, item)
    local result = { placement = placement, rankScope = rankScope, preview = true }
    if preview then
        if context.guaranteedRewards then preview = rating:WithGuaranteedRewards(preview, context.guaranteedRewards) end
        local comparison = ownedSwap(preview, groupFor(item), candidate, quantity, held, nil, scope.badgeOnly)
        result.forecast = comparison or { status = "blocked" }
        result.forecast.level, result.forecast.phase = preview.level, preview.phase
        explainBlockEffect(preview, result.forecast, item)
    end
    return result
end

local function assessTooltipItem(context, candidate, useWorn, wornSlot, extraCopy, scope)
    local item = candidate.facts
    if not (item and item.level) then return { placement = { status = candidate.status or "unavailable" } } end
    local held = scope.ownedCopy or (not useWorn and not extraCopy and findOwnedCopy(context, candidate))
    local quantity = extraCopy and scope.quantity
    if item.level > context.level then
        if scope.lookahead then return previewTooltipItem(context, candidate, quantity, held, scope) end
        return { placement = { status = "level" } }
    end
    local inGuide = inScope(context, item)
    local outside = not inGuide and { status = "out_of_scope", phase = context.phase }
    local group = groupFor(item)
    local slot = firstUsableSlot(context, group, item)
    if not slot then
        local armor = armorRecommended(context, item, item.slot)
        if armor == nil then
            local state = addon.UI and addon.UI.statLoadStates and addon.UI.statLoadStates[item.id]
            local waiting = not (state and (state.ready or state.exhausted))
            -- A metadata callback carries the base ID. Validate the same
            -- variant and only retire comparisons when its facts change.
            local native = item.nativeFacts or item.native and item
            if waiting and native and native.key and native.statLink then
                rating.pendingStatLinks = rating.pendingStatLinks or {}
                local links = rating.pendingStatLinks[item.id] or {}
                rating.pendingStatLinks[item.id] = links
                if not links[native.key] then
                    links[native.key] = native.statLink
                    addon.UI:RememberItemStatFacts(item.id, {[native.key] = native}, true)
                end
            end
            return { placement = { status = waiting and "loading" or "unavailable" },
                pending = waiting and {[item.id] = true} or nil }
        end
        if armor == false then
            local threat, pending, items = rating:GetTankMailThreat(context, candidate, scope.live)
            return { placement = { status = pending or "incompatible" }, threatAdvice = threat, pending = items }
        end
        if scope.lookahead and context.leveling then
            return previewTooltipItem(context, candidate, quantity, held, scope)
        end
        return { placement = { status = "incompatible" } }
    end
    local result
    if useWorn then
        result = wornSwap(context, group, item, candidate.item_link, wornSlot, scope)
    elseif inGuide and not held and not scope.quest and (not quantity or quantity == 1) then
        local shared = rating:GetOwnedOpportunity(context, item, candidate.item_link, scope.live)
        if shared and shared.status ~= "blocked" then result = copy(shared) end
    else
        local build, missing = rating:WithCharacterBuild(context, scope.live)
        result = ownedSwap(build, group, candidate, quantity, held, nil, scope.badgeOnly)
        applyMissingBuild(result, missing)
    end
    local step = rating.work and rating.work.stepReserveMs and rating:GetWorkCheckpoint()
    if step then step(.11) end
    if not result then
        if scope.skipPlacement then return { placement = { status = "blocked" } } end
        if outside then return {placement = outside, status = "blocked"} end
        local placement, rankScope = referencePlacement(context, item, slot)
        return { placement = placement, rankScope = rankScope, status = "blocked" }
    end
    if outside then
        result.placement = outside
    elseif scope.skipPlacement then
        -- The request only needs a swap. Do not price an ordinary item
        -- again after restoring its result. Retain real blockers and effects.
        if next(item.stats or {}) and not item.stats_unavailable and not hasUnscoredEffect(item)
            and not item.unreadable_effects and not item.missing_effects and not item.effect_rules
            and not item.stats.spell_penetration and not item.stats.armor_penetration then
            result.placement = {item = item, slot = result.slot, spec = context.spec, level = context.level,
                phase = context.phase, conditional = false}
        else
            result.placement = resultFor(context, item, nil, result.slot)
        end
    else
        result.placement, result.rankScope = referencePlacement(context, item, result.slot)
    end
    if step then step(.11) end
    explainBlockEffect(context, result, item)
    result.effectNote = result.effectNote or rating:GetReviewedGuideEffect(context, item)
        or (result.conditional and not result.estimatedEffects and hasUnscoredEffect(item) and "Some item effects have an unverified value")
    if result.conditional and result.basis == "reference" and result.delta and result.delta < 0
        and (result.slot == "Main Hand" or result.slot == "Two Hand") and #(item.effect_rules or {}) == 1
        and item.effect_rules[1].kind == "extra_attack" and not item.effect_rules[1].rates then
        local low, high = item.stats.weapon_min_damage, item.stats.weapon_max_damage
        local weight = rating:ReferenceWeights(context).dps
        if low and high and low + high > 0 and weight and weight > 0 then
            result.effectBreakEven = -result.delta * 120 / ((low + high) * weight)
        end
    end
    return result
end

local function approvedBiS(context, candidate, slot)
    if not slot or context.phase == "LEVELING" or not addon.IsConfirmedGearBiS then return false end
    local id = candidate.entry.item_id
    local history = addon:GetRecommendationHistory(id, context.class, context.spec, context.phase, slot, candidate.key)
    return addon:IsConfirmedGearBiS(history, context.phase, id, candidate.key)
end

-- A reference describes exact owned copies. Resolve it again against each
-- inventory revision. Equipment sets can overlap, but one copy cannot fill two slots.
function rating:ResolveGearReference(context, record)
    if type(record) ~= "table" or type(record.slots) ~= "table" or record.spec ~= context.spec
        or record.class ~= context.class or type(record.observed) ~= "number" then return end
    local owned = context.owned
    if not owned or owned.inventoryIncomplete or owned.bagsIncomplete or owned.equippedOnly
        or next(owned.unreadableEquipmentSlots or {}) then return end
    local byGUID, used, equipment, slots = {}, {}, {}, {}
    for _, instance in ipairs(context.ownedCopies or {}) do
        local guid = instance.entry.guid
        if guid and guid ~= "" and instance.state ~= "bank" then
            if byGUID[guid] ~= nil then byGUID[guid] = false else byGUID[guid] = instance end
        end
    end
    for _, definition in ipairs(addon:GetEquipmentSlotDefinitions()) do
        local key = definition.key
        local entry = record.slots[key]
        local instance = type(entry) == "table" and byGUID[entry.guid]
        local item = instance and instance.facts
        if key == "OffHand" and equipment.MainHand and equipment.MainHand.facts.slot == "Two Hand" then
            if entry then return end
        else
            local slot = item and targetSlot(item, definition)
            if not slot or used[instance] or instance.status or instance.entry.item_id ~= entry.id
                or type(entry.link) ~= "string" or entry.link ~= self:GetOwnedCopyKey(entry.id, instance.item_link)
                or item.stats_unavailable or self:IsArmorMissing(item) or missingShieldValue(item)
                or not usable(context, item, slot) or not legalSwap(context, item, key, slot, equipment) then return end
            used[instance], equipment[key], slots[key] = true, instance, instance.entry
        end
    end
    local reference = copy(owned)
    reference.equippedSlots, reference.equippedTwoHand = slots, equipment.MainHand.facts.slot == "Two Hand"
    reference.gearSnapshotKey, reference.sessionGearKey = nil, nil
    reference.gearReference = record
    local derived = scoringProjection(context, context.weights, context.referenceScenario,
        context.isolatedScenario, "reference", context.activeBuild)
    derived.equipmentFacts, derived.wornDefenseFacts, derived.owned = equipment, equipment, reference
    derived.gearReference, derived.previewContext, derived.referenceContext = record, nil, nil
    derived.displayComparisons, derived.endgameBase = nil, nil
    return derived
end

function rating:GearReferenceContext(context, player)
    if not player or player.class ~= context.class or player.spec == context.spec then return context end
    if context.gearReference then return context end
    local references = player.character and player.character.gearReferences
    local records = type(references) == "table" and references[context.spec]
    if type(records) ~= "table" then return end
    local saved = context.referenceContext
    if saved and saved.explicit == records.explicit and saved.lastWorn == records.lastWorn then return saved.value end
    local value = self:ResolveGearReference(context, records.explicit)
        or self:ResolveGearReference(context, records.lastWorn)
    context.referenceContext = {explicit = records.explicit, lastWorn = records.lastWorn, value = value}
    return value
end

-- A known talent group establishes the spec, not the items worn with it.
-- An off-spec preview uses owned options and reference weights in isolation.
-- Never let the active outfit supply a delta, threshold or empty slot.
function rating:PreviewOwnedChoices(context, candidate, scope)
    local item = candidate.facts
    local group = item and groupFor(item)
    if not item or not item.level or item.level > context.level or not firstUsableSlot(context, group, item) then
        return {placement = {status = item and item.level and (item.level > context.level and "level" or "incompatible")
            or candidate.status or "unavailable"}}
    end
    local preview = {status = "preview", placement = {status = "preview"}, referenceMissing = context.spec,
        choices = {}, ownership = scope.ownedCopy and scope.ownedCopy.state}
    if scope.badgeOnly then return preview end
    local base = context.previewContext
    if not base or base.revision ~= addon.ForeverScoring.revision then
        base = copy(context)
        base.revision = addon.ForeverScoring.revision
        base.equipmentFacts, base.wornDefenseFacts, base.ownedLoadouts = {}, {}, {}
        base.owned = copy(context.owned)
        base.owned.equippedTwoHand = false
        base.purposeContexts, base.activeBuild, base.loadoutMemo, base.wornReference = nil, nil, nil, nil
        base.referenceScores, base.unblockedBaselines, base.previewContext = nil, nil, nil
        context.previewContext = base
    end
    local function pieces(layout)
        local list = {}
        for position, definition in ipairs(group.definitions) do
            local piece = layout and layout[position] and layout[position].instance
            if piece then list[#list+1] = referenceItem(piece, definition.label) end
        end
        return list
    end
    local purposes = self:GetPurposeContexts(base)
    for _, purpose in ipairs(#purposes > 0 and purposes or {base}) do
        local state = ownedLoadout(purpose, group)
        local held = scope.ownedCopy or candidate
        local selected = state.baseline and groupHas(state.baseline, held)
        local option = selected and state.baseline or ownedProposal(purpose, group, state, held, scope.quantity)
        local choice = {purpose = purpose.purpose and endgamePurposes[purpose.purpose.id] or "Gear",
            pieces = pieces(option), alternative = not selected and pieces(state.baseline) or nil,
            incomplete = state.unresolved, missing = state.blocker}
        if group.weapons and option and #choice.pieces == 1 and choice.pieces[1].facts.slot ~= "Two Hand" then
            choice.needs = option[1].instance and "Off hand" or "Main hand"
        end
        if state.unresolved then
            preview.pending = state.pending
            if state.unresolved == "loading" then preview.status = "loading" end
        end
        preview.choices[#preview.choices+1] = choice
    end
    return preview
end

function rating:CompareTooltipItem(context, candidate, useWorn, wornSlot, extraCopy, scope)
    scope = scope or {}
    local player = scope.live and addon:GetTooltipPlayerContext()
    if player and player.class == context.class and player.spec ~= context.spec and not context.comparisonBase then
        local verified = self:GearReferenceContext(context, player)
        if not verified then return self:PreviewOwnedChoices(context, candidate, scope) end
        context = verified
    end
    local scorer = addon.ForeverScoring
    local revision = scorer and scorer.revision
    local last = context.lastTooltip
    if last and not last.result.pending and last.candidate == candidate and last.useWorn == useWorn and last.wornSlot == wornSlot
        and last.extraCopy == extraCopy and last.revision == revision and last.live == scope.live
        and last.physical == scope.physical and last.slot == scope.slot
        and last.skipPlacement == scope.skipPlacement
        and last.quantity == scope.quantity and last.ownedCopy == scope.ownedCopy and last.quest == scope.quest
        and last.badgeOnly == scope.badgeOnly
        and (last.lookahead == scope.lookahead or last.result.slot) then
        return last.result
    end
    local result, savedContext, missing, key
    if self.ReadSavedOpportunity and not scope.badgeOnly and candidate.facts and candidate.status ~= "loading" then
        local held = scope.ownedCopy or (not useWorn and not extraCopy and findOwnedCopy(context, candidate))
        savedContext, missing = self:WithCharacterBuild(context, scope.live)
        key = self:SavedInputKey(held and "tooltip-withheld" or "tooltip", candidate.item_link, candidate.key, useWorn, wornSlot, extraCopy,
            scope.live, scope.physical, scope.slot, scope.lookahead, scope.skipPlacement, scope.quantity, scope.quest,
            held and held.state, held and held.entry and held.entry.sourceId)
        result = self:ReadSavedOpportunity(savedContext, candidate.facts, key, missing, nil, candidate.item_link)
    end
    if not result then
        result = assessTooltipItem(context, candidate, useWorn, wornSlot, extraCopy, scope)
        local step = self.work and self.work.stepReserveMs and self:GetWorkCheckpoint()
        if step then step(.14) end
        local owned = scope.ownedCopy or not extraCopy and not useWorn and findOwnedCopy(context, candidate)
        result.ownership = result.ownership or (owned and owned.state)
        result.bis = approvedBiS(context, candidate, result.slot)
    end
    -- Historical opportunity records could inherit the equipped state of
    -- another copy. Keep their score and correct only this display projection.
    if extraCopy and result.ownership then
        result = copy(result)
        result.ownership = nil
    end
    if context.gearReference then
        result = copy(result)
        result.gearReference = context.gearReference
    end
    context.lastTooltip = { candidate = candidate, useWorn = useWorn, wornSlot = wornSlot, extraCopy = extraCopy,
        result = result, revision = revision, live = scope.live, physical = scope.physical, slot = scope.slot,
        lookahead = scope.lookahead, skipPlacement = scope.skipPlacement, quantity = scope.quantity, ownedCopy = scope.ownedCopy,
        quest = scope.quest, badgeOnly = scope.badgeOnly }
    return result
end

function rating:GetStorageComparison(context, candidate, sourceId, guid, badgeOnly)
    local instance = context.storageCopies[sourceId]
    if not instance or (guid and instance.entry.guid and instance.entry.guid ~= guid)
        or not self:SameExactItemLink(candidate.entry.item_id, instance.item_link, candidate.item_link) then return nil end
    return self:GetHeldComparison(context, instance, badgeOnly)
end

function rating:GetHeldComparison(context, instance, badgeOnly)
    local revision = addon.ForeverScoring and addon.ForeverScoring.revision
    local player = addon:GetTooltipPlayerContext()
    local reference = addon:GetGearReferenceKey(player,context.spec)
    if not context.heldComparisons or context.heldRevision ~= revision or context.heldReference ~= reference then
        context.heldComparisons, context.heldRevision, context.heldReference = {}, revision, reference
    end
    local cache = context.heldComparisons
    local result = not badgeOnly and cache[instance]
    if not result then
        -- The badge uses the held and worn swaps. A current-level slot rank
        -- is only needed by the full tooltip, and the forecast still ranks
        -- items above the character's level.
        result = self:CompareTooltipItem(context, instance, false, nil, false,
            { live = true, lookahead = true, ownedCopy = instance, badgeOnly = badgeOnly, skipPlacement = badgeOnly })
        if not badgeOnly and not result.pending then cache[instance] = result end
    end
    return result
end

function rating:GetPublishedSituations(class, spec, phase, itemId, link, result, recommendation, slot, position)
    if phase == "raid-1" and addon.GetRaidPublisher and itemId and class and spec then
        local key = link and self:NormalizeLink(itemId, link) or tostring(itemId)
        if not key then return end
        local ui = addon.UI
        local selected = {class=class, spec=spec}
        local outfit = ui and ui.GetRaidOutfit and ui:GetRaidOutfit(selected)
        local purpose = addon:GetRaidPurpose(class, spec)
        local claim = addon:RaidGuidePick(class, spec, key, nil, outfit and outfit.number, purpose, addon:GetPlayerFactionName(), position)
        if not claim or slot and claim.slot ~= slot or recommendation and claim ~= recommendation then return end
        local confirmed = addon:RaidConfirmed(key)
        local standings = not outfit and addon:RaidStandings(class,spec,key,nil,purpose,addon:GetPlayerFactionName(),position)
        return {rows={}, recommendation=claim, raidLabel=addon:RaidGuideLabel(claim, confirmed),
            standings=standings, sourceConfirmed=confirmed,
            plausible=confirmed and claim.kind=="ranked" and not claim.conditional or false, identity=key}
    end
    local published = BigBiSListData.published_gear
    local slots = published and addon:GetPublishedGear(class, spec, phase == "LEVELING" and "PR" or phase)
    if not (slots and itemId) then return end
    self.publishedItems = self.publishedItems or {}
    local byItem = self.publishedItems[slots]
    if not byItem then
        byItem = {families = {}}
        for _, claims in pairs(slots) do
            for _, claim in ipairs(claims) do
                local entries = byItem[claim.item] or {}
                entries[#entries + 1], byItem[claim.item] = claim, entries
                if claim.family then byItem.families[#byItem.families + 1] = claim end
            end
        end
        self.publishedItems[slots] = byItem
    end
    local identity = self:NormalizeLink(itemId, link) or tostring(itemId)
    local claims = byItem[itemId] or byItem.families
    local comparison = result and (result.forecast or result)
    local buildOutcomes = comparison and comparison.buildOutcomes
    if #claims == 0 and not buildOutcomes then return end
    local selected
    if recommendation then
        for _, claim in ipairs(claims) do
            if claim.source == recommendation.source and claim.id == recommendation.id
                and claim.identity == recommendation.identity and claim.slot == recommendation.slot then
                selected = claim
                break
            end
        end
        if not selected then return end
    end
    local signature, faction = addon:GetEncounterSignature(), addon:GetPlayerFactionName()
    self.publishedDecisions = self.publishedDecisions or setmetatable({}, {__mode = "k"})
    local cached = result and self.publishedDecisions[result]
    if cached and cached.claims == claims and cached.identity == identity and cached.signature == signature
        and cached.selection == selected and cached.slot == slot and cached.position == position
        and cached.faction == faction then return cached end
    local decision = {claims = claims, identity = identity, signature = signature, selection = selected, faction = faction,
        slot = slot, position = position, rows = {}}
    local assumptions = addon:GetEncounterAssumptions()
    local seen = {}
    if buildOutcomes and not selected then
        local definition = published.situations.build
        local active = comparison.activeGuideBuild
        local reason = "The better item depends on your build."
        for _, outcome in ipairs(buildOutcomes) do
            if outcome.id == active then reason = "Active build: " .. outcome.label; break end
        end
        local row = {id = "build", label = definition.label, icon = definition.icon, publisher = "Wowhead",
            reason = reason, reviewed = true, index = 1}
        decision.rows[1], seen.build = row, row
        if comparison.buildCue then decision.cue = "build" end
    end
    local function matchesIdentity(claim)
        if claim.identity == identity then return true end
        local suffix = claim.identity:match("/family/(.+)$")
        if not suffix or identity == tostring(itemId) then return false end
        local facts = self:GetPublishedFacts(identity)
        if not facts or not facts.name or facts.name:lower():sub(-#suffix) ~= suffix then return false end
        if claim.item == itemId then return true end
        local minimum = claim.family and tonumber(claim.family:match("[Ll]evel (%d+)"))
        return minimum and (facts.level or 0) >= minimum and facts.quality == "uncommon" and facts.slot == claim.slot
    end
    local function countPieces(gear, pieces)
        local count = 0
        for _, piece in pairs(gear or {}) do
            if piece.facts and contains(pieces, piece.facts.id) then count = count + 1 end
        end
        return count
    end
    local function suitable(swap, claim, advice)
        if not swap or swap.blocker then return false end
        for _, purpose in ipairs(swap.purposes or {}) do
            if suitable(purpose.result, claim, advice) then return true end
        end
        for _, alternate in ipairs(swap.situationLayouts or {}) do
            if suitable(alternate, claim, advice) then return true end
        end
        local trace = swap.comparisonTrace
        local gear = trace and trace.after or swap.gear
        local placed = false
        for _, definition in ipairs(addon:GetEquipmentSlotDefinitions(claim.slot == "Quiver")) do
            local piece = gear and gear[definition.key]
            if piece and piece.facts and piece.facts.id == itemId
                and (piece.key or piece.facts.key or tostring(itemId)) == identity
                and (definition.key == "Quiver" or contains(claim.positions, definition.inventorySlotId)) then
                placed = true
                break
            end
        end
        if not placed then return false end
        if advice.partner then
            local partner = gear[advice.partner.position]
            if not partner or not partner.facts or partner.facts.id ~= advice.partner.item then return false end
        end
        if not advice.set_pieces then return true end
        local after = countPieces(gear, advice.set_pieces)
        local before = countPieces(trace and trace.before, advice.set_pieces)
        for _, threshold in ipairs(advice.set_counts) do
            if after >= threshold and before < threshold and trace and trace.before then return true end
        end
        return false
    end
    for _, claim in ipairs(claims) do
        if (not selected or claim == selected) and (not slot or claim.slot == slot)
            and (not position or (claim.slot == "Quiver" and position == "Quiver") or contains(claim.positions, position))
            and (matchesIdentity(claim) or claim == selected and claim.item == itemId and claim.link == link)
            and (not claim.faction or claim.faction == faction) then
            decision.plausible = true
            local prior = decision.recommendation
            if not prior or prior.kind ~= "ranked" and claim.kind == "ranked"
                or (prior.kind == "ranked") == (claim.kind == "ranked") and (claim.order or 0) < (prior.order or 0) then
                decision.recommendation = claim
            end
            local reviewed = {}
            for _, advice in ipairs(claim.advice or {}) do reviewed[advice.situation] = advice end
            for _, id in ipairs(claim.situations or {}) do
                local definition, advice = published.situations[id], reviewed[id]
                local prior = seen[id]
                if (selected or id ~= "build" or not (comparison and comparison.namedBuildsCompared))
                    and (not prior or advice and not prior.reviewed) then
                    local assumption = advice and advice.assumption or definition.assumption
                    local selected = assumption and assumptions[assumption]
                    local matches = not selected or selected == definition.value
                        or advice and contains(advice.values, selected)
                    local active = advice and not advice.display_only and matches and (suitable(result, claim, advice)
                        or suitable(result and (result.equipSwap or result.equippedComparison), claim, advice))
                    local source = published.sources[claim.source]
                    local row = {id = id, label = claim.situation_labels and claim.situation_labels[id] or definition.label,
                        icon = definition.icon, publisher = source.publisher,
                        reason = advice and advice.reason or claim.grade, reviewed = advice ~= nil, active = not not active}
                    if prior then decision.rows[prior.index] = row; row.index = prior.index
                    else decision.rows[#decision.rows + 1] = row; row.index = #decision.rows end
                    seen[id] = row
                    if active and not decision.cue then decision.cue = id end
                end
            end
        end
    end
    if not selected and not slot and not position and not decision.plausible and claims ~= byItem.families then
        for _, claim in ipairs(byItem.families) do
            if matchesIdentity(claim) then decision.plausible = true; break end
        end
    end
    if result then self.publishedDecisions[result] = decision end
    return decision
end

function rating:GetQualifyingUpgrade(context, candidate, owned, scope)
    local swap = self:CompareTooltipItem(context, candidate, owned, nil, not owned, scope)
    if self:ReliableGain(swap) then
        return swap
    end
end

function rating:WithGuaranteedRewards(context, rewards)
    if #rewards == 0 then return context end
    local combined = copy(context)
    combined.tooltipLookahead, combined.opportunities, combined.ownedBuild = nil, nil, nil
    combined.purposeContexts, combined.loadoutMemo, combined.unblockedBaselines = nil, nil, nil
    combined.publishedBuildContexts, combined.sensitivityContexts = nil, nil
    combined.guaranteedBase, combined.guaranteedRewards = context, rewards
    combined.ownedLoadouts, combined.lastTooltip, combined.pools = {}, nil, {}
    if not context.purpose and #(context.referenceScenario.purpose_models or {}) > 0 then
        -- A guaranteed piece may belong in one purpose's baseline but not another's.
        return combined
    end
    combined.ownedCopies, combined.equipmentFacts = {}, copy(context.equipmentFacts)
    for index, instance in ipairs(context.ownedCopies) do combined.ownedCopies[index] = instance end
    local groups, seen = {}, {}
    for _, reward in ipairs(rewards) do
        local candidate = reward.candidate
        local group = groupFor(candidate.facts)
        if #group.definitions > 0 and not seen[group.key] then
            groups[#groups + 1], seen[group.key] = group, true
        end
        for _ = 1, math.min(2, reward.quantity) do
            combined.ownedCopies[#combined.ownedCopies + 1] = {
                facts = candidate.facts, item_link = candidate.item_link, entry = candidate.entry, state = "reward",
            }
        end
    end
    table.sort(groups, function(a, b) return a.definitions[1].inventorySlotId < b.definitions[1].inventorySlotId end)
    for _, group in ipairs(groups) do
        local fitted = ownedLoadout(combined, group)
        for index, definition in ipairs(group.definitions) do
            combined.equipmentFacts[definition.key] = fitted.baseline[index].instance
        end
    end
    combined.ownedLoadouts = {}
    return combined
end

local SOLO = {id = "solo", label = "Solo", enemy_level_delta = 0, expertise_curve = {{5, 1}}}
local PRE_RAID_ESTIMATE = "Pre-Raid at 60 (est.)"

function rating:GetAdvisoryContexts(context, live, rewards, preRaid)
    local build, missing = self:WithCharacterBuild(context, live)
    local revision = addon.ForeverScoring.revision
    local cached = build.advisoryContexts
    if cached and cached.rewards == rewards and cached.preRaid == preRaid and cached.revision == revision
        and cached.missing == missing then return cached end
    local contexts = {rewards = rewards, preRaid = preRaid, revision = revision, missing = missing}
    local function prepare(projected)
        local active = build.activeBuild
        if active then
            -- Forecasts use the ranks the player has today. Do not invent future ranks.
            projected.activeBuild = {weights = projected.weights, scenario = projected.referenceScenario,
                gear = active.gear, profile = active.profile, ranks = active.ranks, race = active.race,
                level = projected.level, model = active.model, mode = projected.leveling and "leveling" or "pre_raid", slots = {},
                publishedBuild = active.level == projected.level and active.publishedBuild or nil}
        end
        return rewards and self:WithGuaranteedRewards(projected, rewards) or projected
    end
    if context.soloWeights or context.level == 60 then
        local leveling = contextAtLevel(context, "LEVELING", context.level)
        if leveling.soloWeights then
            local source = context.leveling and build.referenceScenario or leveling.referenceScenario
            -- Personal Solo advice at cap uses the leveling weights with the actual worn equipment.
            leveling.soloAtCap = context.level == 60
            leveling.weights, leveling.purpose = leveling.soloWeights, SOLO
            leveling.referenceScenario = purposeScenario(source, SOLO)
            leveling.referenceScenario.purpose_models, leveling.referenceScenario.weight_alternatives = nil, nil
            leveling.isolatedScenario = purposeScenario(leveling.isolatedScenario, SOLO)
            contexts.solo = prepare(leveling)
        end
    end
    if preRaid and context.leveling then contexts.pr = prepare(contextAtLevel(context, "PR", 60)) end
    build.advisoryContexts = contexts
    return contexts
end

function rating:GetAdvisoryComparisons(context, candidate, scope)
    local item = candidate and candidate.facts
    if not item or not item.level then return end
    local preRaid = context.leveling and (scope.quest or context.level >= 58)
    if not context.soloWeights and context.level ~= 60 and not preRaid then return end
    -- Identical owned/offered copies can share a projection only with the same baseline.
    local cache = context.advisoryResults
    local revision = addon.ForeverScoring.revision
    local reusable = not scope.rewards and not scope.wornGear and not next(context.pending or {})
    local key
    if reusable then
        key = table.concat({candidate.item_link or candidate.key or "", tostring(scope.live), tostring(scope.quest),
            tostring(scope.extraCopy), tostring(scope.quantity), tostring(scope.worn), tostring(scope.wornSlot),
            tostring(scope.slot), tostring(scope.physical), tostring(scope.ownedCopy)}, "\031")
        if not cache or cache.revision ~= revision then
            cache = {revision = revision, values = {}, order = {}, cursor = 1}
            context.advisoryResults = cache
        end
        local prior = cache.values[key]
        if prior and prior.facts == item then return prior.rows end
    end
    local step = self.work and self.work.stepReserveMs and self:GetWorkCheckpoint()
    if step then step(.12) end
    local contexts = self:GetAdvisoryContexts(context, scope.live, scope.rewards, not not preRaid)
    local held = scope.ownedCopy or (not scope.worn and not scope.extraCopy and findOwnedCopy(context, candidate))
    local group = groupFor(item)
    local advisory = {}
    local function compare(projected, id, label, worn)
        if not projected then return end
        local result
        if item.level <= projected.level and firstUsableSlot(projected, group, item) then
            if worn then
                if scope.wornGear then
                    projected = copy(projected)
                    projected.equipmentFacts = scope.wornGear
                    projected.publishedBuildContexts, projected.wornReference = nil, nil
                end
                if projected.referenceScenario.published_builds then
                    result = self:ComparePublishedBuilds(projected, function(variant)
                        return wornPurposeSwap(variant, group, item, candidate.item_link, scope.wornSlot, scope)
                    end)
                else result = singleWornSwap(projected, group, item, candidate.item_link, scope.wornSlot, scope) end
            else
                result = ownedSwap(projected, group, candidate, scope.extraCopy and scope.quantity, held)
            end
        end
        if step then step(.12) end
        if not result and item.level <= projected.level then
            if armorRecommended(projected, item, item.slot) == nil then
                result = {status = candidate.status or "unavailable"}
            else
                local threat, pending, items = self:GetTankMailThreat(projected, candidate, false)
                if threat or pending then result = {status = pending or "blocked", threatAdvice = threat, pending = items} end
            end
        end
        result = result or {status = "blocked"}
        applyMissingBuild(result, contexts.missing)
        advisory[#advisory + 1] = {id = id, label = label, result = result, comparisonBasis = worn and "equipped" or "owned"}
    end
    compare(contexts.solo, "solo", SOLO.label, scope.worn)
    compare(contexts.pr, "pre_raid", PRE_RAID_ESTIMATE, scope.worn)
    if key and not next(context.pending or {}) then
        for _, row in ipairs(advisory) do
            if row.result.status == "loading" or row.result.status == "unavailable"
                or next(row.result.pending or {}) then return advisory end
        end
        local old = cache.order[cache.cursor]
        if old then cache.values[old] = nil end
        cache.order[cache.cursor], cache.values[key] = key, {facts = item, rows = advisory}
        cache.cursor = cache.cursor % 128 + 1
    end
    return advisory
end

function rating:CanCompareAdvisory(context)
    if context.soloWeights or context.leveling and context.level >= 58 then return true end
    if context.level == 60 and addon.ForeverScoring and addon.ForeverScoring.GetPreset then
        local preset = addon.ForeverScoring:GetPreset(context.class, context.spec, "leveling")
        return preset and #(preset.purpose_models or {}) > 0
    end
end

function rating:RoundedGain(delta)
    if not finite(delta) then return nil end
    local points = math.floor(math.abs(delta) * 10 + 0.5) / 10
    return delta < 0 and -points or points
end

function rating:ReliableGain(swap)
    if swap and not swap.buildUnknownSplit and not swap.conditional and finite(swap.delta) and swap.delta > 0 then return swap.delta end
end

function rating:EstimateSwapPoints(delta)
    local points = self:RoundedGain(delta)
    if points == nil then return nil end
    if delta == 0 then return "0.0 points" end
    if math.abs(delta) >= 0.1 then return string.format("%+.1f points", points) end
    if math.abs(delta) < 0.001 then return delta > 0 and "+<0.001 points" or "-<0.001 points" end
    local precise = string.format("%+.3f", delta):gsub("0+$", "")
    return precise .. " points"
end

function rating:UpgradeSize(swap)
    if not self:ReliableGain(swap) then return nil end
    local strength = self:GetUpgradeStrength(swap)
    if strength and strength >= 4 then return "Major upgrade" end
    if strength == 3 then return "Upgrade" end
    return "Slight upgrade"
end

function rating:GetUpgradeStrength(swap)
    if not self:ReliableGain(swap) or swap.blocker or swap.defenseWarning or swap.buildUnavailable
        or swap.status == "loading" or swap.status == "unavailable" or swap.status == "blocked" then return end
    if swap.status == "empty" then return 2 end
    if not finite(swap.roleDelta) or not finite(swap.roleDisplaced) then return end
    local gain = math.min(swap.delta, swap.roleDelta)
    if gain >= math.max(12, swap.roleDisplaced * 0.30) then return 5 end
    if gain >= math.max(6, swap.roleDisplaced * 0.15) then return 4 end
    if gain >= math.max(2, swap.roleDisplaced * 0.05) then return 3 end
    return 2
end

function rating:IsMeaningfulOwnedUpgrade(result)
    if not self:ReliableGain(result) or not result.roleDelta then return false end
    if result.status == "empty" then return self:RoundedGain(result.roleDelta) >= 0.1 end
    return math.min(result.delta, result.roleDelta) >= math.max(2, (result.roleDisplaced or 0) * 0.05)
end

function rating:GetSwapBasisLabel(basis)
    return basis == "active" and "Your setup" or "Default spec weights"
end

function rating:WeightReversalReason(swap)
    if not swap or not swap.weightReversal then return end
    local trace = swap.comparisonTrace
    local context = trace and trace.context
    if context and context.role == "healer" then
        return "Short fights can reverse the pick", "Short fights favor healing output, while longer fights can favor mana."
    elseif context and context.role == "tank" then
        return "Threat can reverse the pick", "Prioritizing threat over survival reverses the pick."
    elseif context and context.spec == "Survival" then
        return "Melee weaving can reverse the pick", "Weaving melee attacks into the ranged rotation reverses the pick."
    elseif context and context.spec == "Destruction" then
        return "Spell mix can reverse the pick", "A rotation that relies more on Shadow spells reverses the pick."
    end
    return "The better choice depends on the fight."
end

function rating:ComparisonConcern(item, result, explanation)
    if result.defenseUnconfirmed then return "Current Defense unavailable" end
    if result.blocker and result.blocker.stat then return self:GuideItemDependency(result, item) end
    if result.purposeUncertainty then return result.purposeUncertainty end
    if result.blockReversal then return result.blockReversal end
    if result.procReversal then return result.procReversal end
    if result.attackUncertainty then return result.attackUncertainty end
    local reversal = self:WeightReversalReason(result)
    if reversal then return reversal end
    if result.unscoredHolyBlock then return "Holy damage on block could change the result." end
    if explanation and explanation.unknown and explanation.unknown[1] then return explanation.unknown[1] end
    if result.buildUnavailable == "talents" then return "Your talents could change the result." end
    for _, old in ipairs(result.replacements or {}) do
        local facts = old.facts
        if facts and facts.unreadable_effects then return effectConcern(facts, (facts.missing_effects or {})[1]) end
    end
    if item and item.unreadable_effects then return effectConcern(item, (item.missing_effects or {})[1]) end
    return "The better choice depends on the fight."
end

function rating:Label(entry, layout, showProjection)
    if not entry then return "Stats unavailable" end
    if entry.future_phase then return "Available with " .. addon:GetPhaseDisplayName(entry.future_phase) end
    local projected = showProjection and entry.projected
    if entry.rank and entry.total > 1 then
        local label = projected and "Projected" or (entry.tier and entry.tier.label or "Rank")
        local prefix = entry.conditional_tie and "Estimated tie " or (entry.tied and "Tied " or "")
        local position = prefix .. "#" .. entry.rank
        if layout == "compact" then return string.format("%s %s/%d", label, position, entry.total) end
        local separator = layout == "stacked" and "\n" or " · "
        return string.format("%s%s%s / %d", label, separator, position, entry.total)
    end
    if entry.score ~= nil then return string.format("%s%.1f points", projected and "Projected · " or "", entry.score) end
    if entry.status == "out_of_scope" then
        return entry.phase == "LEVELING" and "Outside Leveling rankings" or "Outside Pre-Raid rankings"
    end
    return STATUS_LABELS[entry.status] or STATUS_LABELS.unavailable
end

function rating:ScopeLabel(entry)
    return entry.phase == "LEVELING" and ("Level " .. entry.level) or addon:GetPhaseDisplayName(entry.phase)
end

function rating:ContextLabel(entry)
    return entry.spec .. " · " .. self:ScopeLabel(entry)
end

function rating:DescriptionLines(entry)
    local exact = self:Label(entry)
    if entry.phase == "LEVELING" and entry.rank then
        exact = (entry.tied and "Tied " or "") .. "Rank #" .. entry.rank .. " of " .. entry.total
    end
    local lines = { exact, self:ContextLabel(entry) }
    if entry.score_percent ~= nil then
        lines[3] = string.format("%d%% of the best known gear score", entry.score_percent)
    end
    if entry.placement_color and entry.phase ~= "LEVELING" then lines[#lines + 1] = "Color uses placement in this slot" end
    if entry.setup_rank then lines[#lines + 1] = "Rank in this equipped setup" end
    if entry.projected then lines[#lines + 1] = "Projected placement among known gear" end
    local item, context = entry.item, entry.effectContext
    if entry.effectPoints == nil and context and entry.score then
        entry.effectPoints = self:ReferenceEffectPoints(context, item, entry.slot, entry.score)
    end
    if entry.effectPoints and entry.effectPoints ~= 0 then
        lines[#lines + 1] = string.format("%+.2f points from item effects", entry.effectPoints)
    end
    if context and item.effect_rules then
        local scorer = addon.ForeverScoring
        local pos = referencePosition(entry.slot)
        local _, _, applied = scorer.ScoreLoadout({[pos] = scorer:ReferenceItem(item, item.stats or {})},
            self:ReferenceWeights(context), {}, {}, context.isolatedScenario or context.referenceScenario, context.raceId, entry.level)
        for _, rule in ipairs(item.effect_rules) do
            local estimate = applied[pos] and applied[pos][rule.label]
            if type(estimate) == "table" and estimate.per_minute then lines[#lines + 1] = effectRateText(rule, estimate) end
        end
    end
    if entry.conditional or entry.conditional_tie then
        local lead = item and item.missing_effects and item.missing_effects[1]
        lines[#lines + 1] = lead and effectConcern(item, lead) or "Item effects can change this rank."
    end
    return lines
end

function rating:GetRowItem(row)
    if not row then return nil end
    local item = row.stat_rank and row.stat_rank.item
    local readEffects = item and item.unreadable_effects and C_TooltipInfo and C_TooltipInfo.GetHyperlink
    local observed = item and self.catalog and self.catalog.observed[item.key]
    if observed then item = observed end
    if item and (item.stats_unavailable or readEffects or (row.item_link and self:IsArmorMissing(item))) and not item.has_random_stats then
        local exact = row.item_link or item.variant_link or ("item:" .. item.id)
        local loaded = self:GetTooltipItem(item.id, exact)
        if loaded and loaded.facts then return loaded.facts, loaded.status end
        if loaded and loaded.status == "loading" then
            return not item.stats_unavailable and item or nil, "loading"
        end
    end
    if item and (not item.has_random_stats or row.stat_rank.status == "unavailable") then return item end
    if not row.item_id then return nil end
    local key = row.variant_id or self:NormalizeLink(row.item_id, row.item_link) or tostring(row.item_id)
    local facts = self:GetPublishedFacts(key)
    if facts and not facts.has_random_stats then return facts end
    if row.item_link and not self:IsUnresolvedVariant(row.item_id, key) then
        local candidate, status = self:GetTooltipItem(row.item_id, row.item_link)
        return candidate and candidate.facts, candidate and candidate.status or status
    end
end

-- Activity totals compare an additional copy with the best legal gear already owned.
function rating:GetOwnedOpportunityKey(item, link, missing)
    local identity = exactLinkKey(self, item.id, link or item.variant_link or ("item:" .. item.id)) or item.key
    return identity .. "\031" .. (missing or "")
end

function rating:GetOwnedOpportunity(context, item, link, live)
    if not context or not item or not item.level then return nil, "unavailable" end
    if item.level > context.level then return nil, "blocked" end
    local group = groupFor(item)
    if not inScope(context, item) or not firstUsableSlot(context, group, item) then return nil, "blocked" end
    local build, missing = self:WithCharacterBuild(context, live)
    local revision = addon.ForeverScoring and addon.ForeverScoring.revision
    if build.opportunityRevision ~= revision then build.opportunities, build.opportunityRevision = nil, revision end
    build.opportunities = build.opportunities or {}
    local key = self:GetOwnedOpportunityKey(item, link, missing)
    local cached = build.opportunities[key]
    local result = cached and cached.facts == item and cached.result
    if not result then
        local candidate = {facts = item, key = item.key, entry = {item_id = item.id}, item_link = link}
        result = ownedSwap(build, group, candidate, nil, nil, function()
            return self:ReadSavedOpportunity(build, item, key, missing, nil, link)
        end) or {status = "blocked"}
        applyMissingBuild(result, missing)
        build.opportunities[key] = {facts = item, result = result}
    end
    return result, result.status
end

local function reviewedPurpose(context, effect)
    if not effect then return end
    local text = effect:lower()
    if text:find("mana cost", 1, true) or text:find("spells cost", 1, true) then return "Mana efficiency" end
    if text:find("restores mana", 1, true) or text:find("mana regen", 1, true) then return "Mana regen" end
    if text:find("all enemies", 1, true) or text:find("nearby enemies", 1, true) then return "AoE" end
    if text:find("maximum health", 1, true) then return "Survival" end
    if text:find("reduces damage taken", 1, true) then return "Mitigation" end
    if text:find("use:", 1, true) and text:find("increases", 1, true) and text:find("damage", 1, true) then
        return isTank(context) and "Threat" or "Burst"
    end
    if text:find("extra attack", 1, true) or text:find("fire damage", 1, true) or text:find("crit bonus", 1, true)
        or text:find("spell hit", 1, true) then return isTank(context) and "Threat" or "DPS" end
end

local function statPurpose(context, item, swap)
    if not item or not swap or not finite(swap.delta) or swap.delta <= 0 then return end
    local weights, largest, label = rating:ReferenceWeights(context), 0, nil
    for stat, amount in pairs(item.stats or {}) do
        for _, replaced in ipairs(swap.replacements or {}) do
            amount = amount - ((replaced.facts and replaced.facts.stats or {})[stat] or 0)
        end
        local points = amount * (weights[stat] or 0)
        if points > 0 then
            local purpose
            if stat == "stamina" or stat == "hp5" then purpose = "Survival"
            elseif DEFENSIVE_STATS[stat] then purpose = "Mitigation"
            elseif stat == "mp5" or stat == "spirit" then purpose = "Mana regen"
            elseif stat == "intellect" then purpose = "Mana"
            elseif context.role == "healer" then
                if stat == "healing_power" or stat == "spell_power" or stat == "crit_percent" then purpose = "Healing" end
            elseif isTank(context) then purpose = "Threat"
            else purpose = "DPS" end
            if purpose and (points > largest or (points == largest and purpose < label)) then largest, label = points, purpose end
        end
    end
    return label
end

function rating:GuideItemDependency(result, row)
    local blocker = result and result.blocker
    local name = blocker and blocker.name or row and (row.name or ("Item " .. tostring(row.item_id))) or "this item"
    if blocker and blocker.stat then return "Need " .. blocker.stat .. " for " .. name .. "." end
    return "Can't compare " .. name .. " yet"
end

function rating:GetGearPurpose(context, item, swap, note)
    if swap and swap.purpose then return swap.purpose.label end
    local effect, purpose
    for _, line in ipairs(item and item.effects or {}) do
        purpose = reviewedPurpose(context, line)
        if not effect or purpose then effect = line end
        if purpose then break end
    end
    return purpose or reviewedPurpose(context, note) or statPurpose(context, item, swap), effect
end

-- Membership, points, and the named comparison travel together into every Guide view.
function rating:GetGuideTargetVerdict(row, guide, player, owned)
    local evaluated = math.max(guide.level, row.guide_route_level or 0, player and player.level or 0)
    local item, pending = self:GetRowItem(row)
    local note = item and self:GetReviewedGuideEffect(guide, item)
    local purpose = note and reviewedPurpose(guide, note)
    if not player or player.class ~= guide.class then
        local entry = row.stat_rank or {}
        local pick = note or entry.rank == 1 or (entry.score_percent or 0) >= 70
        return {kind = pick and (note and "utility" or "reference") or "hidden", reference = true, note = note, purpose = purpose}
    end
    local personal = owned and self:GetContext(guide.class, guide.spec, evaluated >= 60 and "PR" or "LEVELING", evaluated, owned)
    if personal and guide.spec ~= player.spec then
        local verified = self:GearReferenceContext(personal, player)
        if not verified then
            local candidate = item and self:GetTooltipItem(row.item_id, row.item_link)
            return {kind="reference", reference=true, level=evaluated, note=note, purpose=purpose,
                detail="Need "..guide.spec.." gear", swap=candidate and self:PreviewOwnedChoices(personal,candidate,{})}
        end
        personal = verified
    end
    local swap, status
    if personal and item then
        local instance = findOwnedCopy(personal, { key = item.key, entry = {item_id = item.id},
            item_link = row.item_link })
        if instance then
            swap = self:GetHeldComparison(personal, instance)
            status = swap.status
        else
            swap, status = self:GetOwnedOpportunity(personal, item, row.item_link, evaluated == player.level)
        end
    end
    local gain = self:ReliableGain(swap)
    local held = personal and item and personal.ownedFacts[item.key]
    local result = swap or {status = pending or status or "unavailable"}
    purpose = result.purpose and result.purpose.label or purpose
    local kind, detail
    if result.blocker then kind, detail = result.status == "loading" and "loading" or "unavailable", self:GuideItemDependency(result, row)
    elseif gain then kind = "upgrade"
    elseif status == "blocked" then kind = "hidden"
    elseif result.buildCue then kind = "situational"
    elseif swap and swap.conditional and finite(swap.delta)
        and (swap.delta > 0 or swap.procReversal or swap.weightReversal or swap.blockReversal) then
        kind = "situational"
    elseif note and not held then kind = "utility"
    elseif result.status == "loading" or result.status == "unavailable" then
        kind, detail = result.status, self:GuideItemDependency(result, row)
    else kind = "hidden" end
    if kind == "utility" then detail = note end
    local loads = result.pending
    if pending == "loading" and row.item_id then loads = {[row.item_id] = true} end
    local proficiencyLevel
    if evaluated > player.level then
        if personal and item then
            local function atLevel(level)
                local at = self:GetContext(guide.class, guide.spec, level == 60 and "PR" or "LEVELING", level, owned)
                return at and self:GearReferenceContext(at, player)
            end
            local current = atLevel(player.level)
            if current then proficiencyLevel = self:GetReferenceWindow(current, personal, item, row.slot, atLevel) end
        end
        result = copy(result)
        result.level = evaluated
        result = {forecast = result}
    end
    return {kind = kind, swap = result, gain = gain, meaningful = self:IsMeaningfulOwnedUpgrade(swap), note = note, level = evaluated,
        purposeImprovement = swap and swap.purposes and swap.purpose and finite(swap.delta) and swap.delta > 0,
        proficiencyLevel = proficiencyLevel, owned = held, purpose = purpose, detail = detail, pending = loads}
end

function rating:GetGuideOwnedNames(context, slot, live)
    if not context then return end
    local build, missing = self:WithCharacterBuild(context, live)
    if missing then return end
    local authored = build.referenceScenario.published_builds
    if authored then
        local active = build.activeBuild and build.activeBuild.publishedBuild
        build = self:GetPublishedBuildContext(build, active or authored[1].id)
    end
    if not build.purpose then
        local purposes = self:GetPurposeContexts(build)
        if #purposes > 1 then
            local names = {}
            for _, purpose in ipairs(purposes) do
                local name = self:GetGuideOwnedNames(purpose, slot, live)
                if name and name ~= "" then names[#names + 1] = purpose.purpose.label .. ": " .. name end
            end
            return table.concat(names, "; ")
        end
    end
    local group = groupFor({slot = slot})
    if #group.definitions == 0 then return end
    local state = ownedLoadout(build, group)
    if state.unresolved then return end
    local names = {}
    for i, definition in ipairs(group.definitions) do
        local instance = state.baseline[i].instance
        if instance then names[#names + 1] = referenceItem(instance, definition.label).name end
    end
    return table.concat(names, " + ")
end

function rating:GetOwnedGearAction(context, physical, slots)
    local slot = currentComparisonSlot(context, physical, slots)
    local group = groupFor({slot = slot})
    local build, missing = self:WithCharacterBuild(context, true)
    if missing or #group.definitions == 0 then return end
    if build.referenceScenario.published_builds then
        local active = build.activeBuild and build.activeBuild.publishedBuild
        if not active then return end
        build = self:GetPublishedBuildContext(build, active)
    end
    if not build.purpose then
        local purposes = self:GetPurposeContexts(build)
        if #purposes > 0 then
            for _, purpose in ipairs(purposes) do
                if purpose.purpose.id == "survival" and ownedLoadout(purpose, group).unresolved then return end
            end
            for _, purpose in ipairs(purposes) do
                local action = self:GetOwnedGearAction(purpose, physical, slots)
                if action then return action end
            end
            return
        end
    end
    local state = ownedLoadout(build, group)
    if state.unresolved then return end
    local actions = getEquipActions(build, group, state)
    for _, definition in ipairs(group.definitions) do
        if definition.key == physical then
            -- A ring or weapon can move to the other position in the best
            -- pair. Follow what actually leaves the worn outfit.
            for _, choice in ipairs(state.baseline) do
                local action = actions[choice.instance]
                if action then action.purpose = build.purpose end
                if self:ReliableGain(action) then
                    for _, old in ipairs(action.replacements) do
                        if old.slot == definition.label then return action end
                    end
                    if not build.equipmentFacts[physical] then
                        for _, new in ipairs(action.incoming) do
                            if new.slot == definition.label then return action end
                        end
                    end
                end
            end
        end
    end
end

function rating:GetLiveLevelingSwap(item, link, owned, physical, player, equipped, exact)
    if not player or not player.spec or not item then return nil end
    if item.stats_unavailable or item.has_random_stats then return { status = "unavailable" } end
    local context = self:GetContext(player.class, player.spec, player.phase, player.level, owned)
    if not context then return nil end
    local revision = addon.ForeverScoring and addon.ForeverScoring.revision
    if context.liveLevelingRevision ~= revision then
        context.liveLevelingRevision, context.liveLevelingSwaps = revision, {}
    end
    context.liveLevelingSwaps = context.liveLevelingSwaps or {}
    local key = table.concat({ item.key, link or "", physical or "", tostring(equipped == true), tostring(exact == true) }, "\031")
    local result = context.liveLevelingSwaps[key]
    if result then return result end
    local candidate = { facts = item, key = item.key, item_link = link, entry = {item_id = item.id} }
    local held = equipped and physical and context.equipmentFacts[physical]
    if not held or held.key ~= item.key or (link and not self:SameExactItemLink(item.id, held.item_link, link)) then
        held = findOwnedCopy(context, candidate) or (not exact and context.ownedFacts[item.key])
    end
    result = held and self:GetHeldComparison(context, held) or self:CompareTooltipItem(context, candidate, false, nil, true,
        { live = true, lookahead = true, skipPlacement = true })
    context.liveLevelingSwaps[key] = result
    return result
end

local LEVELING_GRADES = { [5] = "Among the best", [4] = "Strong", [3] = "Good option" }
local COMPACT_GRADES = { [5] = "Top", [4] = "Strong", [3] = "Good", [0] = "Weaker" }
local SOURCE_GATES = { quest = "Quest available", dungeon = "Dungeon available", vendor = "Vendor available",
    crafting = "Craftable", drop = "Can drop" }

local function atLevels(first, last)
    if last and last > first then return " at Levels " .. first .. "–" .. last end
    return " at Level " .. first
end

function rating:GetLevelingCue(result)
    if not result then return nil end
    local placement, forecast = result.placement, result.forecast
    local grade
    if placement and placement.phase == "LEVELING" then grade = levelingGrade(placement) end
    if forecast and not result.conditional and forecast.level <= addon.maxLevelingLevel + 1
        and (forecast.equipSwap or self:ReliableGain(forecast)) then
        return grade, forecast.level
    end
    return grade
end

function rating:LevelingRangeText(range)
    local grade = LEVELING_GRADES[range.grade]
    return (range.estimated and "Estimated · " or "") .. grade .. atLevels(range.firstLevel, range.lastLevel)
end

local function levelingRankText(placement)
    if not placement then return nil end
    local grade = levelingGrade(placement)
    local level = placement.level
    if not grade then
        if placement.future_phase then return "Available with " .. addon:GetPhaseDisplayName(placement.future_phase) end
        if placement.status == "out_of_scope" then return "Outside Leveling rankings" end
        return STATUS_LABELS[placement.status] or "Gear comparison unavailable"
    end
    local label
    if placement.total == 1 then
        label = "Only ranked option"
    elseif placement.rank == 1 then
        if placement.provisional or placement.projected then
            label = placement.tied and "Tied for highest known score" or "Highest known score"
        else
            label = placement.tied and "Tied for best" or "Best in Slot"
        end
    else
        label = LEVELING_GRADES[grade] or "Better options"
    end
    if placement.conditional or placement.conditional_tie or placement.projected then label = "Estimated · " .. label end
    return label .. atLevels(level), grade
end

local function itemNames(items)
    local names = {}
    for _, item in ipairs(items or {}) do names[#names + 1] = item.name end
    return table.concat(names, " + ")
end

local function gearVerdict(self, input, view)
    local swap = input.swap or {}
    local forecast = swap.forecast
    local result = forecast or swap
    local ownership = input.ownership or swap.ownership
    local ownedBaseline = input.comparisonBasis == "owned"
    local names = itemNames(result.replacements)
    local slot = (result.slot or (result.definition and result.definition.label) or "gear"):lower()
    local delta = result.delta
    local suffix = forecast and atLevels(result.level) or ""
    local previewing = input.playerLevel and input.viewedLevel and input.playerLevel ~= input.viewedLevel
    local conditional = result.conditional or swap.conditional
    local status = result.status
    if status == "loading" or status == "unavailable" or status == "blocked" then
        view.today = (status == "blocked" and "Can't equip this with your gear"
            or self:GuideItemDependency(result, input.item)) .. suffix
        view.tone = "unknown"
        return
    end
    if result.defenseUnconfirmed then
        view.today, view.tone = "Current Defense unavailable" .. suffix, "uncertain"
        return
    end
    if status == "equipped" then
        view.today = result.definition and ("Equipped · " .. result.definition.label) or "Equipped"
        return
    end

    local winner = status == "best_owned"
    if not winner and not finite(delta) then return end
    local gain = self:ReliableGain(result)
    local points
    if not winner then
        points = self:EstimateSwapPoints(delta)
        local baseline = names ~= "" and names or (status == "empty" and ("an empty " .. slot .. " slot")
            or ownedBaseline and "your best owned gear" or "your equipped gear")
        view.evidence = (forecast and "Estimated " or "") .. points .. " vs " .. baseline .. suffix
    end
    if winner then
        view.today = (conditional and "Compare before equipping" or "Best you own for this slot") .. suffix
        if conditional then view.tone = "uncertain"
        elseif forecast then view.tone = "future"
        elseif result.equipNow and input.activeSpec ~= false then
            view.evidence, view.evidenceGain = "Equip now", true
            local partners = {}
            for _, piece in ipairs(result.equipSwap.incoming) do
                if piece.slot ~= result.equipSwap.definition.label then partners[#partners + 1] = piece.name end
            end
            if #partners > 0 then view.evidence = view.evidence .. " · With " .. table.concat(partners, " + ") end
        end
    elseif conditional then
        view.today, view.evidence = "Compare before equipping" .. suffix, nil
        view.tone = "uncertain"
    elseif forecast then
        view.tone = "future"
        if gain then
            view.futureLevel = result.level
            view.today = (ownership == "bag" or ownership == "bank") and ("Keep for Level " .. result.level)
                or ("Likely upgrade" .. suffix)
        else view.today = (delta < 0 and "Likely downgrade" or "Likely sidegrade") .. suffix end
    elseif gain then
        view.tone, view.gain = "gain", gain
        local label = self:UpgradeSize(result)
        if status == "empty" then label = "Fills your empty " .. slot .. " slot" end
        if input.chooseReward then label = "Choose this reward · " .. label end
        view.today = label
    elseif delta < 0 then
        view.today, view.tone = "Downgrade", "loss"
        for _, other in ipairs(result.replacements or {}) do
            if ownedBaseline and (other.state == "bag" or other.state == "bank") then
                if result.weaponSetup and (#result.replacements > 1 or other.facts and input.item
                    and (other.facts.slot == "Two Hand") ~= (input.item.slot == "Two Hand")) then
                    view.today = "Stronger weapon setup · " .. itemNames(result.weaponSetup)
                    break
                end
                local kind = result.slot == "Ring" and "ring" or result.slot == "Trinket" and "trinket" or "option"
                view.today = "You own a stronger " .. kind .. " · " .. other.name
                break
            end
        end
    else
        view.today = "Sidegrade"
    end
    if result.estimatedEffects and view.evidence and not conditional then view.evidence = view.evidence .. " · Estimated effects" end
    if not winner and input.activeSpec == false and input.spec then view.today = view.today .. " for " .. input.spec end
    if previewing and not forecast then view.today = view.today .. atLevels(input.playerLevel) end
    if forecast then
        view.forecast, view.forecastPoints, view.forecastLevel = view.today, points, result.level
    else
        view.todayPoints, view.todayLevel = points, input.playerLevel
    end
end

function rating:LevelingPresentation(input)
    local item, placement, swap, playerLevel = input.item, input.placement, input.swap, input.playerLevel
    local record = input.record
    local view = {sourceUnknown = placement and placement.source_unknown, comparisonBasis = input.comparisonBasis}
    if placement and placement.phase == "LEVELING" then
        view.rank, view.grade = levelingRankText(placement)
    end
    local evaluated = placement and placement.phase == "LEVELING" and placement.level or input.viewedLevel or playerLevel
    local range = evaluated and record and self:LevelingRangeAt(record.strength, evaluated)
    if range then
        view.range = self:LevelingRangeText(range)
        view.compactRange = "Lv " .. range.firstLevel
            .. (range.lastLevel > range.firstLevel and ("–" .. range.lastLevel) or "")
            .. " " .. (range.estimated and "Est. " or "") .. COMPACT_GRADES[range.grade]
        if view.range == view.rank then view.range = nil end
    end
    local minimum = item and item.level
    local forecast = swap and swap.forecast
    if minimum and playerLevel and minimum > playerLevel and not input.nativeRequirement then
        view.requirement = "Requires Level " .. minimum
    end
    local unlock = input.proficiencyLevel or (not input.guideForecast and forecast and forecast.level)
    if unlock and minimum and unlock > math.max(playerLevel or 0, minimum) then
        local proficiency = "Can equip at Level " .. unlock
        view.requirement = view.requirement and (view.requirement .. " · " .. proficiency) or proficiency
    end
    if input.sourceLevel and input.sourceLevel > (minimum or 0)
        and (input.sourceLevel > (playerLevel or 0) or input.sourceLevel > (input.viewedLevel or playerLevel or 0)) then
        view.acquisition = (SOURCE_GATES[input.sourceType] or "Source available") .. atLevels(input.sourceLevel)
    end
    gearVerdict(self, input, view)
    local purposeAdvice, favorable = self:PurposeAdvice(swap)
    if purposeAdvice then
        view.today, view.purposeAdvice, view.evidence, view.evidenceGain = purposeAdvice, true, nil, nil
        view.tone = swap.conditional and "uncertain" or favorable and "gain" or "loss"
        view.todayPoints, view.forecastPoints = nil, nil
    end
    if input.personalSpec and view.today then view.today = view.today .. " · " .. input.personalSpec end
    view.swap = swap
    view.action = view.today
    view.today = view.today or view.requirement
    if not view.today and playerLevel and not forecast and item and item.level and item.level <= playerLevel then
        local status = placement and placement.status
        view.today = item.stats_unavailable and "Stats unavailable" or status == "incompatible" and "No comparison for this spec" or "Gear comparison unavailable"
        if status == "out_of_scope" then view.today = nil end
    end
    if placement and placement.phase == "PR" then
        view.rank = self:Label(placement, nil, true)
        if placement.rank or placement.score then view.rank = view.rank .. " · Pre-Raid" end
        view.compact = self:Label(placement, "compact", true)
    end
    view.strength = view.rank or view.range
    if view.grade then
        local label = COMPACT_GRADES[view.grade]
        if placement.total == 1 then label = "Only option"
        elseif placement.rank == 1 then
            label = (placement.provisional or placement.projected) and (placement.tied and "Tied highest" or "Highest known")
                or (placement.tied and "Tied best" or "Best in Slot")
        end
        if placement.conditional or placement.conditional_tie or placement.projected then label = "Est. " .. label end
        view.compact = "Lv " .. placement.level .. " " .. label
    end
    if range and view.rank and placement and placement.rank ~= 1 and range.grade == view.grade
        and range.firstLevel <= evaluated and range.lastLevel >= evaluated and not input.explicitPreview
        and (not input.viewedLevel or input.viewedLevel == evaluated) then
        view.strength = self:LevelingRangeText(range)
        view.compact = view.compactRange
    end
    return view
end

function rating:LevelingPresentationLines(view, omitEffects)
    local lines = {}
    local function add(text)
        if text then lines[#lines + 1] = text end
    end
    local widgets = addon.Widgets
    add(widgets and widgets:GearAdviceText(view) or view.today)
    add(widgets and widgets:GearIconText(view.evidenceGain and "upgradeArrow", view.evidence) or view.evidence)
    if view.requirement ~= view.today then add(view.requirement) end
    if view.strength ~= view.today then add(view.strength) end
    if view.range ~= view.strength then add(view.range) end
    add(view.acquisition)
    add(view.comparisonDetail)
    if not omitEffects then
        for _, line in ipairs(self:EffectComparisonLines(view.swap) or {}) do add(line) end
    end
    add(view.lookupReason)
    if view.sourceUnknown then add("Source unknown") end
    return lines
end
