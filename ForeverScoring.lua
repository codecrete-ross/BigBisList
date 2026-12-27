local BigBiSList = _G.BigBiSList
local Scoring = {adviceModelRevision = 3}
BigBiSList.ForeverScoring = Scoring

local EMPTY = {}
local VERSION = "forever-character-scoring-2"
local SLOTS = {
    Head = {1}, Neck = {2}, Shoulder = {3}, Chest = {5}, Waist = {6},
    Legs = {7}, Feet = {8}, Wrist = {9}, Hands = {10}, Ring = {11, 12},
    Trinket = {13, 14}, Back = {15}, ["Main Hand"] = {16}, ["Two Hand"] = {16},
    ["Off Hand"] = {17}, Ranged = {18}, Idol = {18}, Libram = {18}, Totem = {18}, Relic = {18}, Quiver = {"Quiver"},
}

local function readable(value)
    return not BigBiSList.IsReadableValue or BigBiSList.IsReadableValue(value)
end

local function contains(values, target)
    for _, value in ipairs(values or {}) do
        if value == target then return true end
    end
    return false
end

local function copy(values)
    local result = {}
    for key, value in pairs(values) do result[key] = value end
    return result
end

local RATING_UNITS = {
    hit_rating = {"hit_percent", 10}, crit_rating = {"crit_percent", 14},
    haste_rating = {"haste_percent", 10}, expertise_rating = {"expertise", 10},
    defense_rating = {"defense", 1}, dodge_rating = {"dodge_percent", 12},
    parry_rating = {"parry_percent", 15}, block_rating = {"block_percent", 5},
    spell_hit_rating = {"spell_hit_percent", 10}, spell_crit_rating = {"spell_crit_percent", 14},
    spell_haste_rating = {"spell_haste_percent", 10},
    melee_hit_rating = {"melee_hit_percent", 10}, ranged_hit_rating = {"ranged_hit_percent", 10},
    melee_crit_rating = {"melee_crit_percent", 14}, ranged_crit_rating = {"ranged_crit_percent", 14},
    melee_haste_rating = {"melee_haste_percent", 10}, ranged_haste_rating = {"ranged_haste_percent", 10},
}

function Scoring.NormalizeStats(stats)
    local result = copy(stats or {})
    for rating, rule in pairs(RATING_UNITS) do
        if result[rating] then
            if result[rule[1]] == nil then result[rule[1]] = result[rating] / rule[2] end
            result[rating] = nil
        end
    end
    return result
end

function Scoring:IsBuildSupported(model, build, profile)
    if not model or not readable(build) then return false end
    build = tonumber(build)
    if not build then return false end
    if build == model.build or contains(model.supported_builds, build) then return true end
    local profiles = model.supported_profiles and model.supported_profiles[tostring(build)]
    -- Modifier stat lookups only need the shared, build-verified equipment data.
    return profiles ~= nil and (profile == nil or profiles[profile] == true)
end

local function marginalPoints(amount, bonus, curve)
    local total, previous = 0, 0
    for _, segment in ipairs(curve) do
        local cap = segment[1]
        total = total + (math.max(0, math.min(amount + bonus, cap) - previous)
            - math.max(0, math.min(bonus, cap) - previous)) * segment[2]
        previous = cap
    end
    return total
end

local function recordCap(evidence, channel, amount, cap)
    local prior = evidence.caps[channel]
    if prior then
        prior.minimum = math.min(prior.minimum, amount)
        prior.maximum = math.max(prior.maximum, amount)
    else
        evidence.caps[channel] = {cap = cap, minimum = amount, maximum = amount}
    end
end

local function hitPoints(stats, curves, level, talents, evidence, enemyDelta)
    local total = 0
    for _, curve in ipairs(curves) do
        local amount = (stats.hit_percent or 0) + (stats[curve.channel .. "_hit_percent"] or 0)
        local bonus = (talents.hit_percent or 0) + (talents[curve.channel .. "_hit_percent"] or 0)
        if curve.channel ~= "spell" then
            amount, bonus = amount + (stats.physical_hit_percent or 0), bonus + (talents.physical_hit_percent or 0)
        end
        if curve.channel == "offhand" then
            amount, bonus = amount + (stats.melee_hit_percent or 0), bonus + (talents.melee_hit_percent or 0)
        end
        local previous = 0
        for _, segment in ipairs(curve.segments) do
            local cap = segment[1]
            if level < 60 or enemyDelta then
                local spell = curve.channel == "spell"
                local delta = enemyDelta or 0
                local base = delta >= 3 and (spell and 17 or 8) or (spell and (4 + delta) or (5 + delta * 0.5))
                cap = base + math.max(0, cap - (spell and 17 or 8))
            end
            total = total + (math.max(0, math.min(amount + bonus, cap) - previous)
                - math.max(0, math.min(bonus, cap) - previous)) * segment[2]
            previous = cap
        end
        if evidence and previous > 0 then recordCap(evidence, curve.channel .. "_hit_percent", amount + bonus, previous) end
    end
    return total
end

local function byId(values, identifier)
    return values and (values[identifier] or values[tostring(identifier)] or values[tonumber(identifier)])
end

local function addStats(total, stats, multiplier)
    for key, value in pairs(stats or {}) do
        total[key] = (total[key] or 0) + value * (multiplier or 1)
    end
end

local function addNormalizedStats(total, stats)
    for stat, value in pairs(stats or {}) do
        local rule = RATING_UNITS[stat]
        if not rule then
            total[stat] = (total[stat] or 0) + value
        elseif stats[rule[1]] == nil then
            total[rule[1]] = (total[rule[1]] or 0) + value / rule[2]
        end
    end
end

local function operationApplies(operation, rank, level, shield, twoHand)
    return rank > 0 and level >= (operation.min_level or 1) and level <= (operation.max_level or 60)
        and (not operation.condition or (operation.condition == "shield" and shield)
            or (operation.condition == "two_hand" and twoHand))
end

local function rememberAddition(later, stat, amount)
    local steps = later[stat]
    if not steps then steps = {}; later[stat] = steps end
    steps[#steps + 1] = amount
end

local function addGearStats(stats, values, multiplier, later)
    addStats(stats, values, multiplier)
    if later and values then
        for key, value in pairs(values) do rememberAddition(later, key, value * (multiplier or 1)) end
    end
end

local function addSetBonus(stats, bonus, key, name, evidence, values, later)
    if not evidence then addGearStats(stats, values or bonus.stats, nil, later); return end
    local identity = key .. ":" .. bonus.pieces
    if evidence.ignoreSets and evidence.ignoreSets[identity] then return end
    if evidence.sets then evidence.sets[identity] = {name = name, pieces = bonus.pieces} end
    addStats(stats, values or bonus.stats)
end

function Scoring:PersonalScenario(className, specName, preset)
    if className ~= "Paladin" or specName ~= "Protection" or not preset.effect_benchmark then return preset end
    local scenario = copy(preset)
    scenario.shield_block = true
    return scenario
end

function Scoring:WithTargetFamily(scenario, family)
    if not family or scenario.target_family == family then return scenario end
    local projected = copy(scenario)
    projected.target_family = family
    return projected
end

function Scoring:WithGearEncounter(scenario, assumptions, className, level)
    if not assumptions then return scenario end
    local projected = self:WithTargetFamily(scenario, assumptions.creature)
    if assumptions.duration or assumptions.targets or assumptions.mana then
        if projected == scenario then projected = copy(projected) end
        projected.fight_seconds = assumptions.duration == "short" and 15 or assumptions.duration == "long" and 120 or nil
        projected.effect_target_count = assumptions.targets == "multiple" and 4 or 1
        if assumptions.mana == "ample" then projected.useful_mana = 0 end
    end
    local bench = projected.effect_benchmark
    local casts = assumptions.areaCasts
    if bench and className == "Paladin" and level >= 20 and type(casts) == "number" and casts > 0 then
        if projected == scenario then projected = copy(scenario) end
        local events = copy(projected.gear_effect_events or {})
        local targets = assumptions.targets == "single" and 1 or assumptions.areaTargets or
            (assumptions.targets == "multiple" and 4 or 1)
        -- The benchmark counts harmful casts. Replace those cast opportunities
        -- before supplying the separately observed per-target rolls.
        events.harmful_spell_hits = math.max(0, (events.harmful_spell_hits or bench.casts) - casts)
        events.periodic_area_casts = {{spell_id = 26573, per_minute = casts, targets = targets}}
        projected.gear_effect_events = events
    end
    return projected
end

local function recordDerived(evidence, source, target, amount, scoredStat, share)
    if not evidence or amount == 0 then return end
    local key = source .. "/" .. target
    local entry = evidence[key]
    if not entry then
        entry = {source = source, target = target, stat = scoredStat or target, amount = 0, priced = 0}
        evidence[key] = entry
    end
    entry.amount = entry.amount + amount
    entry.priced = entry.priced + amount * (share or 1)
end

local function addAgility(stats, scenario, level, amount, evidence)
    local conversion = scenario.agility_conversion
    local share = scenario.crit_shares.physical or 0
    local catPower = conversion.cat_level and level >= conversion.cat_level and conversion.cat_attack_power or 0
    local crit = amount * conversion.crit[level] / 10000
    stats.crit_percent = (stats.crit_percent or 0) + crit * share
    local meleeStat = conversion.separate_melee_ap and "melee_attack_power" or "attack_power"
    stats[meleeStat] = (stats[meleeStat] or 0) + amount * (conversion.attack_power + catPower)
    stats.ranged_attack_power = (stats.ranged_attack_power or 0) + amount * conversion.ranged_attack_power
    stats.armor = (stats.armor or 0) + amount * conversion.armor
    if evidence then
        recordDerived(evidence, "agility", "physical_crit_percent", crit, "crit_percent", share)
        recordDerived(evidence, "agility", meleeStat, amount * (conversion.attack_power + catPower))
        recordDerived(evidence, "agility", "ranged_attack_power", amount * conversion.ranged_attack_power)
        recordDerived(evidence, "agility", "armor", amount * conversion.armor)
    end
end

local function scaleSchoolDamage(coefficients, schools, multiplier)
    local change = 0
    for _, school in ipairs(schools) do
        local previous = coefficients[school]
        if previous and previous ~= 0 then
            coefficients[school] = previous * multiplier
            change = change + coefficients[school] - previous
        end
    end
    if change == 0 then return end
    if (coefficients.spell_damage or 0) ~= 0 then coefficients.spell_damage = coefficients.spell_damage + change end
    if (coefficients.spell_power or 0) ~= 0 then coefficients.spell_power = coefficients.spell_power + change end
end

function Scoring:ResourceSetStats(rule, scenario, level, loadout)
    local bench = scenario.effect_benchmark
    local events = byId(scenario.gear_effect_events, rule.spell_id)
    if not (events or bench) then return end
    if rule.mana_chance then
        if not bench or bench.class ~= rule.class then return end
        local count = 0
        if rule.event == "paid_cast" then
            if events and events.casts then
                for _, cast in ipairs(events.casts) do
                    if cast.costs_mana and not cast.weapon_ability then count = count + cast.per_minute end
                end
            else
                count = (bench.casts or 0) + (bench.helpful_casts or 0)
            end
        else
            local landed = events and events.landed_white_swings
            local shots = events and events.auto_shots
            local mainHand, offHand, ranged = loadout[16], loadout[17], loadout[18]
            local melee = 60 * (bench.melee or 0)
            local mainPeriod, offPeriod = mainHand and mainHand.stats.weapon_speed, offHand and offHand.stats.weapon_speed
            local rangedPeriod = ranged and ranged.stats.weapon_speed
            count = (landed or (mainPeriod and melee / mainPeriod or 0) + (offPeriod and melee / offPeriod or 0))
                + (shots or (rangedPeriod and 60 * (bench.ranged or 0) / rangedPeriod) or 0)
        end
        return {mp5 = rule.mana * rule.mana_chance * count * (events and events.useful_mana or scenario.useful_mana or 1) / 12}
    end
    local form = scenario.form_attack_period and level >= (scenario.form_min_level or 10)
    local period = events and events.paw_period or form and scenario.form_attack_period
    local eventPrice = 0
    if events and events.casts then
        for _, cast in ipairs(events.casts) do
            if not contains(rule.excluded_casts, cast.spell_id) and (cast.costs_mana or cast.damaging)
                and not cast.weapon_ability then
                local seconds = math.max(rule.min_cast_seconds, cast.seconds or 0)
                eventPrice = eventPrice + cast.per_minute * math.min(1, seconds * rule.mana_ppm / 60)
            end
        end
    elseif bench and (bench.role == "caster" or bench.role == "healer") then
        eventPrice = (bench.casts + (bench.helpful_casts or 0)) * rule.min_cast_seconds * rule.mana_ppm / 60
    end
    local result = {mp5 = rule.mana * eventPrice * (events and events.useful_mana or scenario.useful_mana or 1) / 12}
    if period then
        local swings = events and events.landed_white_swings or bench and 60 * bench.melee / period or 0
        local incoming = events and events.landed_incoming_white_swings or bench and bench.struck or 0
        local ticks, seconds = 0, scenario.fight_seconds
        for tick = 1, rule.energy_tick_count do
            ticks = ticks + (seconds and seconds > 0 and math.max(0, 1 - tick / seconds) or 1)
        end
        result.energy_per_minute = rule.energy_each_tick * ticks * swings * math.min(1, period * rule.energy_ppm / 60)
            * (events and events.useful_energy or (period <= 1 and 1 or 0))
        result.rage_per_minute = rule.rage * incoming * rule.rage_chance
            * (events and events.useful_rage or (period > 1 and 1 or 0))
    end
    return result
end

local function setBuffStats(rule, scenario, mainHand)
    local bench = scenario.effect_benchmark
    if not bench or bench.class ~= rule.class then return end
    local bound = byId(scenario.proc_rate_bounds, rule.spell_id) or scenario.proc_rate_bound
    local ppm = bound and rule.ppm_range[bound] or rule.ppm
    local events = byId(scenario.gear_effect_events, rule.spell_id)
    local period = mainHand and mainHand.stats.weapon_speed or scenario.isolated_swing_seconds
    local rate = 0
    if period then
        local swings = events and events.landed_main_hand_swings or 60 * (bench.melee or 0) / period
        rate = swings * math.min(1, ppm * period / 60)
    end
    if events and events.casts then
        for _, cast in ipairs(events.casts) do
            if cast.costs_mana and not cast.weapon_ability then
                local seconds = math.max(rule.min_cast_seconds, cast.seconds or 0)
                rate = rate + cast.per_minute * math.min(1, ppm * seconds / 60)
            end
        end
    else
        rate = rate + ((bench.casts or 0) + (bench.helpful_casts or 0)) * ppm * rule.min_cast_seconds / 60
    end
    local fight, hazard = scenario.fight_seconds, rate / 60
    if hazard == 0 then return {spell_power = 0} end
    local window = fight and fight > 0 and math.min(fight, rule.duration) or rule.duration
    local uptime = 1 - math.exp(-hazard * window)
    if fight and fight > 0 then
        -- A fight begins without the buff. After one full window, uptime is stationary.
        uptime = (window - uptime / hazard + (fight - window) * uptime) / fight
    end
    return {spell_power = rule.spell_power * uptime}
end

-- A single search may visit the same unchanged slots hundreds of times.
-- Reuse only a verified prefix of the original traversal. Empty slots and
-- sparse tables can change that order, including the order of float sums.
local function prefixEnd(prefix, loadout, scenario)
    if prefix.scenario ~= scenario then return end
    local previous
    for index, expected in ipairs(prefix.positions) do
        local position, item = next(loadout, previous)
        if position ~= expected or item ~= prefix.items[index] then return end
        previous = position
    end
    return previous
end

local function referencePricing(weights, operations, scenario, level)
    local agilityScale, convertsAgility = 1, scenario.agility_conversion ~= nil
    local coefficients = weights
    local referenceOperations = scenario.reference_operations or operations
    if scenario.reference_ranks and #referenceOperations > 0 then
        coefficients = copy(weights)
        -- Published gear weights include the reference talent pipeline.
        -- Invert it on the coefficients, then apply the active pipeline to
        -- stats. This preserves interactions such as Intellect scaling before
        -- converting Intellect to spell power.
        for _, operation in ipairs(referenceOperations) do
            local rank = byId(scenario.reference_ranks, operation.entry) or 0
            if rank > 0 and level >= (operation.min_level or 1) and level <= (operation.max_level or 60) then
                local factor = (operation.reference_factors or operation.factors)[rank] or 0
                if operation.kind == "convert" then
                    for _, stat in ipairs(operation.stats) do
                        coefficients[operation.from_stat] = (coefficients[operation.from_stat] or 0)
                            - factor * (coefficients[stat] or 0)
                    end
                elseif operation.kind == "scale" or operation.kind == "efficiency" then
                    if operation.schools then scaleSchoolDamage(coefficients, operation.schools, 1 / (1 + factor)) end
                    for _, stat in ipairs(operation.stats) do
                        local value = coefficients[stat] or 0
                        coefficients[stat] = operation.kind == "scale" and value / (1 + factor) or value * (1 + factor)
                        if convertsAgility and stat == "agility" and operation.kind == "scale" then
                            agilityScale = agilityScale / (1 + factor)
                        end
                    end
                end
            end
        end
    end
    if convertsAgility then
        if coefficients == weights then coefficients = copy(weights) end
        coefficients.agility = 0
        if scenario.agility_conversion.separate_melee_ap then
            coefficients.melee_attack_power = (weights.attack_power or 0) - (weights.ranged_attack_power or 0)
        end
    end
    return coefficients, agilityScale
end

local function operationFactors(operation, ranks, scenario, level, shield, twoHand)
    local rank = byId(ranks, operation.entry) or 0
    local referenceRank = byId(scenario.reference_ranks, operation.entry) or 0
    local active = operationApplies(operation, rank, level, shield, twoHand)
    local referenced = referenceRank > 0 and level >= (operation.min_level or 1)
        and level <= (operation.max_level or 60)
    if active or referenced then
        local factor = active and operation.factors[rank] or 0
        local reference = referenced and (operation.reference_factors or operation.factors)[referenceRank] or 0
        return factor, reference, active
    end
end

-- Rank, level and equipment conditions stay fixed in an independent pair
-- search. Keep the operations in order. Their inputs, caps and final totals
-- are evaluated again for every legal pair and every timed state.
local function pairPricing(prefix, weights, operations, ranks, scenario, level, shield, twoHand)
    local plan = prefix.pricing
    if plan and plan.weights == weights and plan.operations == operations and plan.ranks == ranks
        and plan.scenario == scenario and plan.level == level and plan.shield == shield and plan.twoHand == twoHand then
        return plan
    end
    local entries = {}
    for _, operation in ipairs(operations) do
        local factor, reference, active = operationFactors(operation, ranks, scenario, level, shield, twoHand)
        if factor then
            -- School coefficients are modified in place during the active pass.
            if active and operation.schools then return end
            entries[#entries + 1] = {operation = operation, factor = factor, reference = reference}
        end
    end
    local coefficients, agilityScale = referencePricing(weights, operations, scenario, level)
    plan = {weights = weights, operations = operations, ranks = ranks, scenario = scenario, level = level,
        shield = shield, twoHand = twoHand, entries = entries, coefficients = coefficients, agilityScale = agilityScale}
    prefix.pricing = plan
    return plan
end

-- An independent ring pair changes a limited set of raw stats. Record the
-- other contributions during the first full score for each effect state.
-- Reapply the two pieces, later additions and final prices in their original
-- order. Even a fractional change in addition order can change a tie.
local RING_INPUTS = {
    stamina = true, defense = true, dodge_percent = true, agility = true, intellect = true, strength = true,
    crit_percent = true, spell_damage = true, healing_power = true, spirit = true,
    fire_resistance = true, frost_resistance = true, nature_resistance = true,
}

local function ringPlan(prefix, loadout, weights, operations, ranks, scenario, raceId, level)
    if not scenario.crit_shares or scenario.conversions or scenario.reference_operations then return false end
    local conversion = scenario.agility_conversion
    if conversion and (conversion.cat_level or conversion.attack_power ~= 0 or conversion.ranged_attack_power ~= 0) then
        return false
    end
    for _, racial in ipairs(scenario.racial_scaling or EMPTY) do
        if racial.race_id == raceId and RING_INPUTS[racial.stat] and racial.stat ~= "spirit" then return false end
    end
    local shield, setKey, order = false, nil, {}
    for position, item in pairs(loadout) do
        if not item.normalizedStats then return false end
        if item.effect_set then
            if setKey and setKey ~= item.effect_set.key then return false end
            setKey = item.effect_set.key
        end
        order[#order + 1] = position
        shield = shield or item.shield
    end
    if next(loadout, 11) ~= 12 then return false end
    local twoHand = loadout[16] and loadout[16].slot == "Two Hand"
    local pricing = pairPricing(prefix, weights, operations, ranks, scenario, level, shield, twoHand)
    if not pricing or (pricing.coefficients.spirit or 0) ~= 0
        or conversion and (pricing.coefficients.armor or 0) ~= 0 then return false end

    -- Additive talent bonuses are already present at final pricing. Only
    -- independent Intellect and Strength multipliers can vary with the pair.
    local plan = {order = order, raceId = raceId, agilityScale = pricing.agilityScale}
    for _, entry in ipairs(pricing.entries) do
        local operation = entry.operation
        if operation.kind == "convert" then return false end
        for _, stat in ipairs(operation.stats) do
            if RING_INPUTS[stat] and operation.kind ~= "add" then
                if (stat ~= "strength" and stat ~= "intellect") or operation.kind ~= "scale" or plan[stat] then
                    return false
                end
                plan[stat] = 1 + entry.factor
            end
        end
    end
    return plan
end

local function independentRings(prefix, loadout, weights, operations, ranks, scenario, raceId, level)
    -- ringEffects already checked the fixed items, build, rules and scenario.
    local left, right = loadout[11], loadout[12]
    if not left or not right or left.procs or right.procs or not left.normalizedStats or not right.normalizedStats then return end
    if prefix.ringPlan == nil then
        prefix.ringPlan = ringPlan(prefix, loadout, weights, operations, ranks, scenario, raceId, level)
    end
    local plan = prefix.ringPlan
    if not plan or plan.raceId ~= raceId then return end
    local previous
    for index = 1, #plan.order do
        local position = next(loadout, previous)
        if position ~= plan.order[index] then return end
        previous = position
    end
    if next(loadout, previous) then return end
    for key in pairs(left.normalizedStats) do if not RING_INPUTS[key] then return end end
    for key in pairs(right.normalizedStats) do if not RING_INPUTS[key] then return end end
    return plan
end

local function ringStat(state, left, right, stat)
    local amount = state.before[stat] or 0
    if left[stat] then amount = amount + left[stat] end
    if right[stat] then amount = amount + right[stat] end
    local additions = state.later[stat]
    if additions then
        for i = 1, #additions do amount = amount + additions[i] end
    end
    return amount
end

local function priceRingState(state, plan, left, right)
    local total = 0
    for _, term in ipairs(state.terms) do
        local stat, points = term.stat, term.points
        if stat then
            local value = ringStat(state, left, right, stat)
            if plan[stat] then value = value * plan[stat] end
            if stat == "crit_percent" then
                if state.agilityCrit then
                    local agility = ringStat(state, left, right, "agility") * plan.agilityScale
                    value = value + agility * state.agilityCrit / 10000 * state.physicalShare
                end
                if state.intellectCrit ~= 0 then
                    local intellect = ringStat(state, left, right, "intellect")
                    if plan.intellect then intellect = intellect * plan.intellect end
                    value = value + intellect * state.intellectCrit * state.spellShare
                end
            end
            points = (math.min(value + term.bonus, term.cap) - term.initial) * term.weight
        end
        total = total + points
    end
    return total
end

local function baseLoadout(loadout, weights, operations, ranks, scenario, raceId, level, bonusStats, breakdown, evidence, step, skipTalentDeltas, permanent, prefix, capture)
    local later
    local stats, sets, explanations = {}, {}, {}
    local derived = evidence and evidence.derived and {}
    local tooltipSets
    local shield = false
    local mainHand, offHand = loadout[16], loadout[17]
    local twoHand = mainHand and mainHand.slot == "Two Hand"
    local offhandDps = offHand and offHand.stats.dps or 0
    local offhandFactor = scenario.offhand_dps_factor or 1
    level = level or 60
    local intellectCritRate = scenario.intellect_crit and scenario.intellect_crit[level] / 10000 or 0
    local spellShare = intellectCritRate ~= 0 and (scenario.crit_shares.spell or 0) or 0
    if step then step(.08) end
    local last = prefix and prefix.stats and prefixEnd(prefix, loadout, scenario)
    local building = prefix and not prefix.positions
    if last then
        stats, sets, shield = copy(prefix.stats), copy(prefix.sets), prefix.shield
        tooltipSets = prefix.tooltipSets and copy(prefix.tooltipSets)
    elseif building then
        prefix.positions, prefix.items, prefix.scenario = {}, {}, scenario
    end
    for position, item in next, loadout, last do
        if building then
            if prefix[position] then
                -- Multiple tooltip sets can have order-sensitive fractional
                -- bonuses. Leave those layouts on the full path.
                local firstSet = tooltipSets and next(tooltipSets)
                if not firstSet or not next(tooltipSets, firstSet) then
                    prefix.stats, prefix.sets, prefix.shield = copy(stats), copy(sets), shield
                    prefix.tooltipSets = tooltipSets and copy(tooltipSets)
                end
                building = false
            else
                prefix.positions[#prefix.positions+1] = position
                prefix.items[#prefix.items+1] = item
            end
        end
        if capture and position == 11 then capture.before = copy(stats) end
        if permanent then
            local values = item.normalizedStats or item.stats or EMPTY
            local points = values.defense
            if points == nil and not item.normalizedStats and values.defense_rating then
                points = values.defense_rating / RATING_UNITS.defense_rating[2]
            end
            stats.defense = (stats.defense or 0) + (points or 0)
        elseif item.normalizedStats then addGearStats(stats, item.normalizedStats, nil, later)
        else addNormalizedStats(stats, item.stats) end
        if capture and position == 12 then
            later = {}
            capture.later = later
        end
        shield = shield or item.shield
        if item.set_id then sets[item.set_id] = (sets[item.set_id] or 0) + 1 end
        if item.effect_set then
            local key = item.effect_set.key
            tooltipSets = tooltipSets or {}
            tooltipSets[key] = item
            sets[key] = (sets[key] or 0) + 1
        end
        for _, proc in ipairs(not permanent and item.procs or EMPTY) do
            local events = (scenario.events_per_minute or EMPTY)[proc.trigger] or 0
            local rate = math.min(events * proc.chance, proc.max_per_minute or events)
            addGearStats(stats, proc.stats, math.min(1, rate * proc.duration / 60), later)
        end
    end
    if step then step(.08) end
    stats.dps = (stats.dps or 0) - offhandDps * (1 - offhandFactor)
    stats.weapon_speed = mainHand and mainHand.stats.weapon_speed or 0
    addGearStats(stats, bonusStats, nil, later)
    for _, bonus in ipairs(scenario.sets or EMPTY) do
        if (sets[bonus.set_id] or 0) >= bonus.pieces then
            local model = evidence and BigBiSListData and BigBiSListData.character_scoring
            addSetBonus(stats, bonus, bonus.set_id, model and byId(model.set_names, bonus.set_id), evidence, nil, later)
        end
    end
    if tooltipSets then
        for key, item in pairs(tooltipSets) do
            for _, bonus in ipairs(item.effect_set.bonuses) do
                if (bonus.stats or bonus.resource_rule or bonus.timed_rule) and sets[key] >= bonus.pieces then
                    local credited
                    if item.set_id then
                        for _, legacy in ipairs(scenario.sets or EMPTY) do
                            if legacy.set_id == item.set_id and legacy.pieces == bonus.pieces then credited = true; break end
                        end
                    end
                    if not credited then
                        local values = bonus.resource_rule and Scoring:ResourceSetStats(bonus.resource_rule, scenario, level, loadout)
                            or bonus.timed_rule and setBuffStats(bonus.timed_rule, scenario, mainHand)
                        if bonus.stats or values then addSetBonus(stats, bonus, key, item.effect_set.name, evidence, values, later) end
                    end
                end
            end
        end
    end
    if permanent then return stats.defense or 0, explanations, sets end
    if scenario.form_attack_period and level >= (scenario.form_min_level or 10) then
        stats.attack_power = (stats.attack_power or 0) + (stats.feral_attack_power or 0)
    end
    if stats.weapon_damage then
        local speed = stats.weapon_speed > 0 and stats.weapon_speed or scenario.isolated_swing_seconds or 2.6
        stats.dps = (stats.dps or 0) + stats.weapon_damage / speed
        local offSpeed = offHand and offHand.stats.weapon_speed
        if offSpeed and offSpeed > 0 then stats.dps = stats.dps + stats.weapon_damage / offSpeed * offhandFactor end
        local ranged = loadout[18]
        local benchmark = scenario.effect_benchmark
        if (ranged and ranged.stats.ranged_dps) or (benchmark and benchmark.role == "ranged") then
            local rangedSpeed = ranged and ranged.stats.weapon_speed or 2.8
            stats.ranged_dps = (stats.ranged_dps or 0) + stats.weapon_damage / rangedSpeed
        end
    end
    local bonusHit = bonusStats and bonusStats.spell_hit_percent
    if bonusHit and scenario.effect_benchmark then
        local outside = (stats.spell_hit_percent or 0) - bonusHit + (stats.hit_percent or 0)
        stats.spell_hit_percent = stats.spell_hit_percent - math.max(0, bonusHit - math.max(0, scenario.effect_benchmark.spell_hit_cap - outside))
    end
    for _, racial in ipairs(scenario.racial_scaling or EMPTY) do
        if racial.race_id == raceId then
            stats[racial.stat] = (stats[racial.stat] or 0) * racial.multiplier
        end
    end
    for _, conversion in ipairs(scenario.conversions or EMPTY) do
        if conversion.condition ~= "shield" or shield then
            local amount = (stats[conversion.from_stat] or 0) * conversion.factor
            stats[conversion.stat] = (stats[conversion.stat] or 0) + amount
            recordDerived(derived, conversion.from_stat, conversion.stat, amount)
        end
    end
    local specificCrit = scenario.crit_domain == "spell" and "spell_crit_percent"
        or scenario.crit_domain == "physical" and "physical_crit_percent"
    local role = scenario.effect_benchmark and scenario.effect_benchmark.role
    if not scenario.crit_shares and stats.melee_crit_percent and (role == "melee" or role == "tank") then
        local stat = specificCrit or "crit_percent"
        stats[stat] = (stats[stat] or 0) + stats.melee_crit_percent
    end
    if scenario.crit_shares then
        for channel, share in pairs(scenario.crit_shares) do
            local crit = (stats[channel .. "_crit_percent"] or 0) * share
            if later then rememberAddition(later, "crit_percent", crit) end
            stats.crit_percent = (stats.crit_percent or 0) + crit
            stats.haste_percent = (stats.haste_percent or 0) + (stats[channel .. "_haste_percent"] or 0) * share
        end
    elseif specificCrit and not weights[specificCrit] then
        stats.crit_percent = (stats.crit_percent or 0) + (stats[specificCrit] or 0)
    end
    local convertsAgility = scenario.agility_conversion ~= nil
    local agilityScale = 1
    if not scenario.hit_curves and scenario.crit_domain == "spell" and not weights.spell_hit_percent then
        stats.hit_percent = (stats.hit_percent or 0) + (stats.spell_hit_percent or 0)
    end
    local talents = copy(scenario.reference_bonuses or {})
    local plan = prefix and skipTalentDeltas and not breakdown and not evidence
        and pairPricing(prefix, weights, operations, ranks, scenario, level, shield, twoHand)
    local coefficients
    if plan then coefficients, agilityScale = plan.coefficients, plan.agilityScale
    else coefficients, agilityScale = referencePricing(weights, operations, scenario, level) end
    if convertsAgility then
        if stats.agility then addAgility(stats, scenario, level, stats.agility * agilityScale, derived) end
    end
    if capture then
        capture.terms = {}
        capture.intellectCrit, capture.spellShare = intellectCritRate, spellShare
        capture.agilityCrit = convertsAgility and scenario.agility_conversion.crit[level]
        capture.physicalShare = scenario.crit_shares.physical or 0
    end
    local function value(points)
        local total, caps = 0, points and evidence and evidence.caps and evidence
        for stat, weight in pairs(coefficients) do
            local contribution = 0
            if weight ~= 0 and not (scenario.shield_block and stat == "block_percent") then
                local cap, bonus = (scenario.caps or EMPTY)[stat] or math.huge, talents[stat] or 0
                local effective = stats[stat] or 0
                if stat == "crit_percent" and intellectCritRate ~= 0 then
                    effective = effective + (stats.intellect or 0) * intellectCritRate * spellShare
                end
                local amount = math.min(effective + bonus, cap) - math.min(bonus, cap)
                if stat == "hit_percent" and scenario.hit_curves then
                    amount = hitPoints(stats, scenario.hit_curves, level, talents, caps, scenario.enemy_level_delta)
                elseif caps and cap < math.huge then
                    recordCap(caps, stat, effective + bonus, cap)
                end
                if stat == "expertise" and scenario.expertise_curve then
                    amount = marginalPoints(stats[stat] or 0, bonus, scenario.expertise_curve)
                    if caps then recordCap(caps, stat, (stats[stat] or 0) + bonus, scenario.expertise_curve[#scenario.expertise_curve][1]) end
                end
                contribution = amount * weight
            end
            if capture and weight ~= 0 then
                local term = {points = contribution}
                if RING_INPUTS[stat] then
                    term.stat, term.weight = stat, weight
                    term.cap = (scenario.caps or EMPTY)[stat] or math.huge
                    term.bonus = talents[stat] or 0
                    term.initial = math.min(term.bonus, term.cap)
                end
                capture.terms[#capture.terms + 1] = term
            end
            total = total + contribution
            if points then points[stat] = contribution end
        end
        if scenario.shield_block then
            local contribution = 0
            if shield and not scenario.no_blocks then
                -- Scale the reviewed five points per percentage point at 55
                -- Block Value by the damage this setup blocks per hit.
                local chance = math.max(0, math.min(100, (stats.block_percent or 0) + (talents.block_percent or 0)))
                local blockValue = math.max(0, (stats.block_value or 0) + (talents.block_value or 0))
                contribution = chance * blockValue / 55 * (coefficients.block_percent or 5)
            end
            total = total + contribution
            if capture then capture.terms[#capture.terms + 1] = {points = contribution} end
            if points then points.block_percent = contribution end
        end
        return total
    end
    -- Reference comparisons can discard per-talent points. Still apply every
    -- operation in order and price the final stats, including active effects.
    local lastValue
    for _, entry in ipairs(plan and plan.entries or operations) do
        local operation, factor, reference, active
        if plan then
            operation, factor, reference = entry.operation, entry.factor, entry.reference
        else
            operation = entry
            factor, reference, active = operationFactors(operation, ranks, scenario, level, shield, twoHand)
        end
        if factor then
            if step then step(.075) end
            local before = not skipTalentDeltas and (lastValue or value())
            if active and operation.schools then
                if coefficients == weights then coefficients = copy(weights) end
                scaleSchoolDamage(coefficients, operation.schools, 1 + factor)
            end
            for _, stat in ipairs(operation.stats) do
                local amount = stats[stat] or 0
                if operation.kind == "convert" then
                    local added = (stats[operation.from_stat] or 0) * factor
                    stats[stat] = amount + added
                    recordDerived(derived, operation.from_stat, stat, added)
                elseif operation.kind == "add" then
                    talents[stat] = (talents[stat] or 0) + factor - reference
                elseif operation.kind == "efficiency" then
                    stats[stat] = amount / (1 + factor)
                elseif operation.kind == "offhand_damage" then
                    stats[stat] = amount + offhandDps * offhandFactor * ((1 + factor) / (1 + reference) - 1)
                else
                    stats[stat] = amount * (1 + factor)
                    if convertsAgility and stat == "agility" then
                        addAgility(stats, scenario, level, amount * factor * agilityScale, derived)
                    end
                end
                if derived and (operation.kind == "scale" or operation.kind == "efficiency") then
                    local multiplier = operation.kind == "scale" and 1 + factor or 1 / (1 + factor)
                    for _, entry in pairs(derived) do
                        if entry.stat == stat then entry.priced = entry.priced * multiplier end
                    end
                end
            end
            if not skipTalentDeltas then
                lastValue = value()
                explanations[operation.entry] = (explanations[operation.entry] or 0) + lastValue - before
            end
        end
    end
    if derived then
        if intellectCritRate ~= 0 then
            recordDerived(derived, "intellect", "spell_crit_percent", (stats.intellect or 0) * intellectCritRate,
                "crit_percent", spellShare)
        end
        for key, entry in pairs(derived) do
            local weight = coefficients[entry.stat] or 0
            if weight == 0 or (scenario.caps or EMPTY)[entry.stat] then derived[key] = nil
            else entry.points = entry.priced * weight end
        end
    end
    if step then step(.065) end
    -- The detailed pass still records individual contributions and caps.
    local total = breakdown and value(breakdown) or lastValue or value()
    return total, explanations, sets, derived
end

-- Critical-strike protection requires permanent Defense, not an averaged proc
-- or on-use uptime. Reuse the ordinary set and rating aggregation so a set
-- appearing in both the client table and tooltip is still credited once.
function Scoring:PermanentDefense(loadout, scenario, level)
    local permanent, flat = {}, {}
    for position, item in pairs(loadout) do
        -- Preserve the original sparse slot traversal and duplicate set
        -- credit rules. This pass never mutates an item or averages procs.
        permanent[position] = item
        for _, rule in ipairs(item.effect_rules or EMPTY) do
            if rule.kind == "passive_stats" then addStats(flat, rule.stats) end
        end
    end
    return baseLoadout(permanent, EMPTY, EMPTY, EMPTY, {sets = scenario.sets}, nil, level, flat, nil, nil, nil, nil, true)
end

-- One nonzero permanent contribution can be reused in the same position
-- against zero. Keep the ordered fixed gear and the exact amount as inputs.
-- Two nonzero items, sets and passive bonuses use the complete calculation.
-- The live skill, threshold and unreadable-skill behavior stay in the caller.
function Scoring:PairDefense(loadout, scenario, level, prefix)
    local left = prefix[11] and 11 or 13
    local varying, value = left, 0
    for position = left, left + 1 do
        local item = loadout[position]
        if not item or item.set_id or item.effect_set or not item.normalizedStats then
            return self:PermanentDefense(loadout, scenario, level)
        end
        local points = item.normalizedStats.defense or 0
        if points ~= 0 then
            if value ~= 0 or type(points) ~= "number" or not (points > 0 and points < math.huge) then
                return self:PermanentDefense(loadout, scenario, level)
            end
            varying, value = position, points
        end
        for _, rule in ipairs(item.effect_rules or EMPTY) do
            if rule.kind == "passive_stats" then return self:PermanentDefense(loadout, scenario, level) end
        end
    end
    local cache = prefix.defense
    if cache and cache.scenario == scenario and cache.level == level then
        local index = 0
        for position, piece in pairs(loadout) do
            index = index + 1
            if cache.order[index] ~= position
                or position ~= left and position ~= left + 1 and cache.items[index] ~= piece then
                return self:PermanentDefense(loadout, scenario, level)
            end
        end
        if index ~= #cache.order then return self:PermanentDefense(loadout, scenario, level) end
        local total = cache[varying][value]
        if total ~= nil then return total end
    else
        local order, items = {}, {}
        for position, piece in pairs(loadout) do order[#order+1], items[#items+1] = position, piece end
        cache = {scenario = scenario, level = level, order = order, items = items, [left]={}, [left+1]={}}
        prefix.defense = cache
    end
    local total = self:PermanentDefense(loadout, scenario, level)
    cache[varying][value] = total
    return total
end

-- Follow the same conversions in reverse to identify which effect outputs can
-- affect the final score. A cap can legitimately reduce a modeled gain to zero.
local function scoredChannels(loadout, weights, operations, ranks, scenario, level)
    local channels, shield = {}, false
    for stat, weight in pairs(weights) do if weight ~= 0 then channels[stat] = true end end
    for _, item in pairs(loadout) do shield = shield or item.shield end
    if scenario.shield_block and shield and not scenario.no_blocks then
        channels.block_percent = (weights.block_percent or 5) ~= 0
        channels.block_value = channels.block_value or channels.block_percent
    end
    local twoHand = loadout[16] and loadout[16].slot == "Two Hand"
    for index = #operations, 1, -1 do
        local rule = operations[index]
        if rule.kind == "convert" and operationApplies(rule, byId(ranks, rule.entry) or 0, level or 60, shield, twoHand) then
            for _, stat in ipairs(rule.stats) do
                if channels[stat] then channels[rule.from_stat] = true; break end
            end
        end
    end
    local crit = scenario.crit_domain == "spell" and "spell_crit_percent"
        or scenario.crit_domain == "physical" and "physical_crit_percent"
    if crit and not weights[crit] then channels[crit] = channels.crit_percent end
    if scenario.crit_domain == "spell" and not weights.spell_hit_percent then channels.spell_hit_percent = channels.hit_percent end
    for channel, share in pairs(scenario.crit_shares or EMPTY) do
        if share > 0 then
            channels[channel .. "_crit_percent"] = channels.crit_percent
            channels[channel .. "_haste_percent"] = channels.haste_percent
        end
    end
    local agility = scenario.agility_conversion
    if agility then
        channels.agility = channels.physical_crit_percent or channels.armor and agility.armor > 0
            or channels.attack_power and (agility.attack_power > 0 or agility.cat_level and level >= agility.cat_level)
            or channels.ranged_attack_power and agility.ranged_attack_power > 0
    end
    if scenario.intellect_crit and channels.spell_crit_percent then channels.intellect = true end
    for _, curve in ipairs(scenario.hit_curves or {}) do
        channels[curve.channel .. "_hit_percent"] = channels.hit_percent
        if curve.channel ~= "spell" then channels.physical_hit_percent = channels.hit_percent end
        if curve.channel == "offhand" then channels.melee_hit_percent = channels.hit_percent end
    end
    if channels.dps or channels.ranged_dps then channels.weapon_damage = true end
    if scenario.form_attack_period and channels.attack_power then channels.feral_attack_power = true end
    local conversions = scenario.conversions or EMPTY
    for index = #conversions, 1, -1 do
        local rule = conversions[index]
        if channels[rule.stat] and (rule.condition ~= "shield" or shield) then channels[rule.from_stat] = true end
    end
    return channels
end

local function hasScoredChannel(stats, channels)
    for stat in pairs(stats) do if channels[stat] then return true end end
    return false
end

local function expectedActivations(rule, observation, loadout, position)
    local rate = observation.per_minute
    if observation.uses and observation.seconds and observation.seconds > 0 then
        rate = 60 * observation.uses / observation.seconds
    elseif not rate and observation.events_per_minute then
        local chance = rule.chance
        local weapon = loadout[position]
        local speed = weapon and weapon.stats.weapon_speed
        if rule.ppm and speed then chance = math.min(1, rule.ppm * speed / 60) end
        if chance then
            rate = observation.events_per_minute * chance
            if (rule.cooldown or 0) > 0 then
                if observation.cooldown_model ~= "poisson" then return nil end
                rate = rate / (1 + rate * rule.cooldown / 60)
            end
        end
    end
    return rate
end

local function effectDamage(rule, scenario)
    if not rule.target_health_threshold then return rule.amount end
    local fraction = scenario.fraction_below_target_health or 0
    if scenario.target_health ~= nil then fraction = scenario.target_health < rule.target_health_threshold and 1 or 0 end
    return rule.amount * (1 + fraction * (rule.below_health_multiplier - 1))
end

local function attackWindowDamage(rule, observation, position)
    local expires, extraDamage = -math.huge, 0
    local chance = math.min(1, observation.weapon_ppm * observation.weapon_period / 60)
    for _, attack in ipairs(observation.attacks) do
        local original = attack.outcome
        local outcome = original
        if attack.time < expires and rule.window_attacks[attack.kind] and (original == "miss" or original == "hit") then
            outcome = attack.can_crit == false and "hit" or "crit"
            local modifier = outcome == "crit" and (attack.crit_multiplier or 2) or 1
            extraDamage = extraDamage + attack.damage * (modifier - (original == "hit" and 1 or 0))
        end
        -- Apply after this strike's outcome. Later events with the same
        -- timestamp (including inherited swings) see the new aura.
        local landed = outcome == "hit" or outcome == "crit" or outcome == "glance" or outcome == "block"
        if landed and attack.position == position and rule.window_triggers[attack.kind]
            and attack.proc_roll and attack.proc_roll < chance then
            expires = attack.time + rule.duration
        end
    end
    return extraDamage / observation.seconds * (observation.damage_factor or 1)
end

local function activeSeconds(fight, delay, duration)
    if not fight or fight <= 0 then return duration end
    local remaining = math.max(0, fight - delay)
    local active = math.min(remaining, duration)
    return active * (remaining - active / 2) / fight
end

local function summonedEffect(rule, observation, scenario)
    local rate = observation.per_minute
    local fight = scenario.fight_seconds
    if rule.guardian then
        local pet = rule.guardian
        local level = observation.target_level
        local glance = math.min(1, math.max(0, (level - 50) / 10))
        local glanceShare = pet.glance_damage[tostring(level)] or (level >= 62 and pet.glance_damage["62"] or .8)
        local melee = pet.raw_swing * pet.swings * (1 - glance * (1 - glanceShare)) * observation.physical
        local acid = pet.raw_cast * pet.casts * observation.damage_factor
        local fraction = activeSeconds(fight, 0, pet.duration) / pet.duration
        return {proc_dps = (melee + acid) * rate * fraction / 60}
    end
    local result = {}
    local delay = rule.cast_delay
    local complete = fight and fight > 0 and math.max(0, 1 - delay / fight) or 1
    for _, outcome in ipairs(rule.outcomes) do
        local activations = rate * outcome.share
        if outcome.damage then
            result.proc_dps = (result.proc_dps or 0) + outcome.damage * activations * complete * observation.damage_factor
                * (scenario.effect_target_count or 1) / 60
        elseif outcome.stats then
            local expected = activeSeconds(fight, delay, outcome.duration) * activations / 60
            addStats(result, outcome.stats, outcome.stacks and expected or 1 - math.exp(-expected))
        elseif outcome.amount_each_tick then
            local ticks = 0
            for tick = 1, outcome.tick_count do
                local time = delay + tick * outcome.tick_period
                ticks = ticks + (fight and fight > 0 and math.max(0, 1 - time / fight) or 1)
            end
            local restored = activations * outcome.amount_each_tick * ticks / 60
            local mana, healing = restored * 5 * (scenario.useful_mana or 1), restored * observation.useful_fraction
            result.mp5 = (result.mp5 or 0) + mana
            result.proc_hps = (result.proc_hps or 0) + healing
            local party = math.max(0, math.min(outcome.max_party, observation.party_size or 1) - 1)
            result.party_mp5 = (result.party_mp5 or 0) + mana * party
            result.party_hps = (result.party_hps or 0) + healing * party
        end
    end
    return result
end

local function itemEffect(rule, observation, loadout, position, scenario)
    if not observation then return nil end
    if observation.applicable == false then return {} end
    if rule.kind == "situational" then return {} end
    if rule.kind == "passive_stats" then
        local stats = {}
        for key, value in pairs(rule.stats) do
            stats[key] = (rule.requires_form or rule.target_family) and value
                or math.max(0, value - (loadout[position].stats[key] or 0))
        end
        return stats
    end
    if rule.kind == "summon" then
        return summonedEffect(rule, observation, scenario)
    elseif rule.kind == "attack_window" then
        if observation.attacks then return {proc_dps = attackWindowDamage(rule, observation, position)} end
        return {physical_hit_percent = rule.physical_hit_bonus, melee_crit_percent = rule.melee_crit_gain}, observation.uptime
    elseif rule.kind == "timed_stats" then
        if rule.requires_target_fraction and observation.target_fraction == nil then return nil end
        local uptime = observation.uptime
        if uptime == nil and (rule.cooldown or 0) >= rule.duration then
            local rate = expectedActivations(rule, observation, loadout, position)
            uptime = rate and math.min(1, rate * rule.duration / 60)
        end
        if uptime ~= nil then
            local multiplier = ((rule.terrain_multiplier or {})[scenario.terrain] or 1)
                * ((rule.target_multiplier or {})[scenario.target_family] or 1)
            local stats = {}
            addStats(stats, rule.stats, multiplier)
            if rule.damage_target_family and scenario.target_family == rule.damage_target_family then
                stats.spell_damage = stats.spell_damage * rule.damage_target_multiplier
            end
            if observation.benchmark and stats.health then
                stats.stamina, stats.health = (stats.stamina or 0) + stats.health / (scenario.health_per_stamina or 10), nil
            end
            return stats, uptime * (observation.target_fraction or 1)
        end
    elseif rule.kind == "mana_cost" then
        if observation.mana_per_minute then return { mp5 = observation.mana_per_minute * rule.fraction / 12 } end
    else
        local rate = expectedActivations(rule, observation, loadout, position)
        if rate == nil then return nil end
        if rule.kind == "mana_restore" then
            return { mp5 = rule.mana_amount * rate * (scenario.useful_mana or 1) / 12 }
        elseif rule.kind == "instant" then
            if observation.useful_fraction == nil then return nil end
            local scale = (rule.terrain_multiplier or {})[scenario.terrain] or 1
            local stats = {}
            addStats(stats, rule.amounts, rate * scale * observation.useful_fraction / 60)
            if observation.benchmark and stats.hp5 then
                stats.proc_hps, stats.hp5 = (stats.proc_hps or 0) + stats.hp5 / 5, nil
            end
            return stats
        elseif rule.kind == "extra_attack" then
            local weapon = loadout[observation.weapon_slot or position]
            local stats = weapon and weapon.stats
            local average = observation.benchmark and scenario.isolated_swing_damage or nil
            if stats and stats.weapon_min_damage and stats.weapon_max_damage then
                average = (stats.weapon_min_damage + stats.weapon_max_damage) / 2
                if observation.form_period and stats.weapon_speed then average = average * observation.form_period / stats.weapon_speed end
                local period = observation.form_period or stats.weapon_speed
                if (rule.rate_model == "melee_extra_attack" or rule.extra_weapon_slot) and scenario.extra_attack_power and period then
                    average = average + scenario.extra_attack_power * period / 14
                end
            end
            if not average or observation.damage_factor == nil then return nil end
            if observation.benchmark then
                if (observation.weapon_slot or position) == 17 then average = average * (scenario.offhand_dps_factor or 1) end
                return { proc_dps = average * rate * rule.count * observation.damage_factor / 60 }
            end
            return { dps = average * rate * rule.count * observation.damage_factor / 60 }
        elseif rule.kind == "damage" and observation.damage_factor ~= nil then
            local amount = observation.damage_per_proc or effectDamage(rule, scenario)
            local effective = amount * observation.damage_factor + (observation.periodic_damage or 0)
            local damage = effective * rate / 60
            local healing = rule.leech and damage or rule.healing_tick_amount
                and rule.healing_tick_amount * (observation.periodic_ticks or 0) * observation.application_hit_fraction * rate / 60
            return { proc_dps = damage, proc_hps = healing and healing * observation.useful_fraction or nil,
                mp5 = rule.mana_amount and rule.mana_amount * rate * (scenario.useful_mana or 1) / 12 or nil }
        elseif rule.kind == "absorb" and observation.absorbed_before_expiry ~= nil then
            local absorbed = math.min(rule.amount, observation.absorbed_before_expiry)
            local targets = absorbed == rule.amount and observation.enemies_at_break
            if absorbed == rule.amount and (targets == nil or observation.damage_factor == nil) then return end
            return { proc_hps = absorbed * rate / 60,
                proc_dps = targets and rule.burst_amount * targets * rate * observation.damage_factor / 60 or nil }
        end
    end
end

local function harmfulSpellRate(rule, scenario, preset, bound)
    local events = scenario.gear_effect_events
    local direct = bound and rule.chance_range[bound]
        or (rule.direct_chance or {})[preset.class] or rule.chance
    local rate = (events and events.harmful_spell_hits or preset.casts) * direct
    for _, cast in ipairs(events and events.periodic_area_casts or {}) do
        local scoped = byId(rule.area_chance, cast.spell_id)
        local chance = scoped and scoped[bound and bound + 1 or 1] or direct
        rate = rate + cast.per_minute * (1 - (1 - chance) ^ cast.targets)
    end
    return rate
end

function Scoring:HarmfulSpellRateRange(rule, scenario)
    local bench = scenario.effect_benchmark
    if not bench or rule.rate_model ~= "harmful_spell_hits" or not rule.chance_range then return end
    return harmfulSpellRate(rule, scenario, bench, 1), harmfulSpellRate(rule, scenario, bench, 2)
end

local function procRateBound(rule, scenario)
    return byId(scenario.proc_rate_bounds, rule.review or rule.key) or scenario.proc_rate_bound
end

local function effectBuildMatches(model, build)
    return not GetBuildInfo or readable(build) and contains(model.effect_client_builds, tonumber(build))
end

function Scoring:TemporaryWeaponEnchantRule(id)
    if not id then return end
    local model = BigBiSListData and BigBiSListData.character_scoring
    local rule = model and byId(model.temporary_weapon_rules, id)
    if not rule or not rule.temporary_weapon then return end
    local _, build
    if GetBuildInfo then _, build = GetBuildInfo() end
    if effectBuildMatches(model, build) then return byId(rule.build_overrides, tonumber(build)) or rule end
end

function Scoring:TemporaryWeaponDamageRange(rule, level)
    local oil = rule.temporary_weapon
    local spread = oil.base_damage * oil.variance / 2
    local scaling = math.min(math.max(0, level), oil.max_level) * oil.points_per_level
    return math.floor(math.floor(oil.base_damage - spread + 0.5) + scaling),
        math.ceil(math.floor(oil.base_damage + spread + 0.5) + scaling)
end

local function oilHitRate(loadout, position, scenario, bench)
    local weapon = loadout[position]
    local period = weapon and weapon.stats.weapon_speed
    if not period or period <= 0 then return 0 end
    local events = scenario.gear_effect_events
    local hits = events and byId(events.eligible_weapon_hits_by_slot, position) or 60 * bench.melee / period
    return hits
end

local function oilObservation(rule, scenario, bench, loadout, position, level)
    local weapon = loadout[position]
    if (position ~= 16 and position ~= 17) or not weapon.temporaryEnchant then return end
    if scenario.form_attack_period and level >= (scenario.form_min_level or 61) then
        return {benchmark = true, applicable = false}
    end
    local oil = rule.temporary_weapon
    local bound = procRateBound(rule, scenario)
    local cooldown = (bound == 2 or bound == 3) and 0 or oil.provisional_cooldown
    local chance = bound == 1 and 0 or bound == 2 and 1 or rule.chance
    local duration = scenario.fight_seconds or 60
    local window = math.min(duration, weapon.temporaryEnchant.seconds + (bound == 2 and 2.5 or 0))
    local rate = chance * oilHitRate(loadout, position, scenario, bench)
    local both, shared = 0, 0
    if cooldown > 0 then
        local otherPosition = position == 16 and 17 or 16
        local otherWeapon = loadout[otherPosition]
        local other = otherWeapon and otherWeapon.temporaryEnchant
        if other and other.id == weapon.temporaryEnchant.id and contains(otherWeapon.effect_rules, rule) then
            both = math.min(window, other.seconds)
            local otherRate = chance * oilHitRate(loadout, otherPosition, scenario, bench)
            shared = both * rate / (1 + (rate + otherRate) * cooldown / 60)
        end
    end
    local procs = ((window - both) * rate / (1 + rate * cooldown / 60) + shared) / duration
    local low, high = Scoring:TemporaryWeaponDamageRange(rule, level)
    local power = 0
    for _, item in pairs(loadout) do
        local stats = item.stats
        power = power + (stats.spell_power or 0) + (stats.spell_damage or 0) + (stats[rule.school .. "_damage"] or 0)
        local bonus = item.temporarySpellBonus
        if bonus and window > 0 then
            -- A spell-power enchant and a damage oil are both active from
            -- the start. Use their overlap for the oil's damage per proc.
            power = power + bonus.amount * (math.min(window, bonus.window) / window - bonus.uptime)
        end
    end
    return {benchmark = true, applicable = procs > 0, per_minute = procs, damage_factor = bench.magic,
        damage_per_proc = (low + high) / 2 + oil.spell_power_coefficient * power}
end

local function normalizedPPM(rule, bound, form)
    local estimate = form and rule.form_ppm or not form and rule.ppm or nil
    local bounds = form and rule.form_ppm_range or not form and rule.ppm_range or nil
    return bound and bounds and bounds[bound] or estimate
end

local function contextualItemRate(rule, scenario, preset, period, form, ordinary, position)
    local kind = rule.rate_model
    local events = scenario.gear_effect_events
    if (kind == "normalized_weapon" or kind == "landed_weapon") and period then
        if form and rule.requires_weapon then return 0 end
        local chance = not form and kind == "landed_weapon" and rule.chance
        if kind == "normalized_weapon" then
            local ppm = normalizedPPM(rule, procRateBound(rule, scenario), form)
            if ppm then chance = math.min(1, ppm * period / 60) end
        end
        if not chance then return end
        local hits = events and byId(events.eligible_weapon_hits_by_slot, position)
        if rule.trigger == "ranged_hit" then
            hits = hits or (events and events.eligible_ranged_hits) or 60 * preset.ranged / period
        else
            hits = hits or (events and events.eligible_weapon_hits) or 60 * preset.melee / period
        end
        if rule.white_proc_chain and events then
            hits = hits + (byId(events.landed_white_weapon_procs_by_slot, position) or 0)
        end
        if rule.cooldown and rule.cooldown > 0 then
            local rate = hits * chance
            return rate / (1 + rate * rule.cooldown / 60)
        end
        return hits * chance
    elseif kind == "harmful_spell_hits" then
        return harmfulSpellRate(rule, scenario, preset, scenario.spell_proc_bound)
    elseif kind == "harmful_cast_time" then
        local bound = procRateBound(rule, scenario)
        local ppm = normalizedPPM(rule, bound)
        local casts = events and events.landed_harmful_casts
        local rate = 0
        if casts then
            for _, cast in ipairs(casts) do
                local seconds = cast.kind == "area_channel" and rule.area_cast_seconds
                    or rule.eligible_cast_actions[cast.kind] and math.max(rule.min_cast_seconds, cast.seconds or 0)
                if seconds and cast.landed ~= false then
                    local scoped = byId(rule.cast_ppm_by_spell, cast.spell_id)
                    local chance = math.min(1, (scoped and scoped[bound and bound + 1 or 1] or ppm) * seconds / 60)
                    local targets = cast.targets or 1
                    -- With no internal cooldown, simultaneous landings can each pay out.
                    local gains = rule.independent_landings and targets * chance or 1 - (1 - chance) ^ targets
                    rate = rate + cast.per_minute * gains
                end
            end
        else
            local seconds = bound == 2 and rule.reference_cast_upper or rule.min_cast_seconds
            rate = (events and events.harmful_spell_hits or preset.casts) * ppm * seconds / 60
        end
        return rate / (1 + rate * rule.cooldown / 60)
    elseif kind == "unknown_per_minute" then
        return byId(scenario.effective_proc_rates, rule.review or rule.key)
            or byId(scenario.effective_proc_rates, rule.spell_id)
    elseif kind == "melee_extra_attack" and period then
        local chance = rule.chance
        if scenario.target_family == rule.chance_target_family then chance = chance * rule.chance_target_multiplier end
        local hits = events and (rule.weapon_rolls and byId(events.eligible_weapon_hits_by_slot, position)
            or events.eligible_melee_hits) or 60 * preset.melee / period
        local rate = hits * chance
        return rate / (1 + rate * rule.cooldown / 60)
    elseif kind == "actual_blocks" then
        return events and events.blocks or ordinary * (scenario.blockable_attackers or 1)
    end
    return ordinary
end

local function chargedSeconds(rule, events, preset, scenario)
    local duration = math.min(rule.duration, scenario.fight_seconds or math.huge)
    local bound = byId(scenario.charge_duration_bounds, rule.spell_id)
    if bound then return bound == 1 and 0 or duration end
    if events and events.hits then
        for _, hit in ipairs(events.hits) do
            if hit.time > duration then break end
            if hit.critical and rule.charge_actions[hit.kind] then return hit.time end
        end
        return duration
    end
    local observed = rule.charge_expiry[preset.class]
    local hazard
    if events and events.crit_fraction and events.eligible_hits_per_minute then
        hazard = events.eligible_hits_per_minute * math.min(1, events.crit_fraction + rule.stats.crit_percent / 100) / 60
    elseif observed then
        hazard = -math.log(observed) / rule.duration
    end
    return hazard and hazard > 0 and (1 - math.exp(-hazard * duration)) / hazard or duration
end

local function benchmarkObservation(rule, scenario, position, useScale, level, loadout)
    local preset = scenario.effect_benchmark
    if not preset then return nil end
    if rule.temporary_weapon then
        if rule.kind == "damage" then return oilObservation(rule, scenario, preset, loadout, position, level or 60) end
        return
    end
    if rule.proc_classes and not rule.proc_classes[preset.class] then return end
    if rule.proc_positions and not byId(rule.proc_positions, position) then return end
    if rule.kind == "situational" or rule.kind == "passive_stats" then
        return { benchmark = true, applicable = (not rule.target_family or rule.target_family == scenario.target_family)
            and (not rule.requires_form or (level or 60) >= (scenario.form_min_level or 61)) }
    end
    if not rule.rates and rule.rate_model ~= "unknown_per_minute" then return end
    local rate = rule.rates and rule.rates[preset.index]
    local form = (level or 60) >= (scenario.form_min_level or 61) and scenario.form_attack_period
    local weaponSlot, period
    if rule.rate_model or rule.kind == "extra_attack" then
        weaponSlot = rule.extra_weapon_slot or (rule.kind == "extra_attack" and position ~= 17 and 16 or position)
        local triggerSlot = rule.kind == "extra_attack" and rule.rate_model ~= "normalized_weapon"
            and not rule.weapon_rolls and weaponSlot or position
        local weapon = loadout[triggerSlot]
        period = form or (weapon and weapon.stats.weapon_speed) or scenario.isolated_swing_seconds
    end
    if rule.rate_model then rate = contextualItemRate(rule, scenario, preset, period, form, rate, position) end
    if rate == nil then return end
    if rule.trigger == "block" then
        local shield = loadout[17]
        if scenario.no_blocks or not ((shield and (shield.shield or shield.armor_type == "Shield"))
            or (scenario.isolated_swing_seconds and not form)) then rate = 0 end
    end
    if rule.kind == "extra_attack" and not rule.rate_model and rule.benchmark_chance and period then
        rate = 60 * preset.melee * rule.benchmark_chance / period
        rate = rate / (1 + rate * (rule.cooldown or 0) / 60)
    end
    local scale = rule.use_lockout and useScale or 1
    local events = byId(scenario.gear_effect_events, rule.spell_id)
    local factor = (rule.school == "physical" or rule.kind == "extra_attack") and preset.physical
        or rule.school == "bleed" and 1 or preset.magic
    if rule.melee_crit_multiplier then
        local chance = events and events.melee_crit_fraction or rule.observed_melee_crit
        factor = factor * (1 + chance * (rule.melee_crit_multiplier - 1))
    end
    local periodic = preset.periodic_fraction
    if rule.delay_seconds and scenario.fight_seconds then
        periodic = math.max(0, 1 - rule.delay_seconds / scenario.fight_seconds)
    end
    local target, family = scenario.target_family, rule.target_family or rule.bonus_targets
    if target and family then
        target = target:lower():gsub("s$", "")
        family = family:lower():gsub(" enemies$", ""):gsub("s$", "")
    end
    local multiplier = target and target == family and rule.bonus_multiplier or 1
    local periodicDamage, effectiveTicks
    if rule.tick_count then
        local targetRate = rate / math.max(1, scenario.effect_target_count or 1)
        local ticks = 0
        for tick = 1, rule.tick_count do
            local delay = tick * rule.tick_period
            local fraction = scenario.fight_seconds and scenario.fight_seconds > 0
                and math.max(0, 1 - delay / scenario.fight_seconds) or periodic
            -- A refresh clips the pending ticks when the target is the same.
            ticks = ticks + fraction * math.exp(-targetRate * delay / 60)
        end
        local received = rule.tick_school == "bleed" and 1 or rule.tick_school == "physical" and preset.physical or preset.magic
        periodicDamage = ticks * rule.tick_amount * received * multiplier
        effectiveTicks = ticks
    end
    if rule.periodic then
        factor = factor * periodic * multiplier
    elseif rule.periodic_amount then
        factor = factor * ((rule.delayed_bonus_only and 1 or multiplier)
            + rule.periodic_amount * periodic * multiplier / rule.amount)
    else
        factor = factor * multiplier
    end
    local bound = procRateBound(rule, scenario)
    if not rule.rate_model and bound and rule.ppm_range and rule.nominal_ppm then
        rate = rate * rule.ppm_range[bound] / rule.nominal_ppm
    end
    local uptime = rule.uptimes and rule.uptimes[preset.index] * scale
    if rule.charge_actions then
        uptime = math.min(1, rate * scale * chargedSeconds(rule, events, preset, scenario) / 60)
    end
    if rule.rate_model == "harmful_spell_hits" or rule.kind == "attack_window"
        or rule.rate_model == "normalized_weapon" and rule.kind == "timed_stats" then
        uptime = 1 - math.exp(-rate * rule.duration / 60)
    end
    if rule.kind == "attack_window" and events and events.attacks and (events.seconds or 0) > 0 and period then
        return {benchmark = true, attacks = events.attacks, seconds = events.seconds, weapon_period = period,
            weapon_ppm = normalizedPPM(rule, bound, form), damage_factor = factor}
    end
    local absorb = rule.kind == "absorb" and events
    return { benchmark = true, applicable = rate > 0, per_minute = rate * scale, damage_factor = factor,
        useful_fraction = preset.useful_healing, target_fraction = 1,
        physical = rule.kind == "summon" and preset.physical or nil,
        target_level = rule.kind == "summon" and ((level or 60) + (scenario.enemy_level_delta or 0)) or nil,
        party_size = rule.kind == "summon" and events and events.party_size or nil,
        damage_per_proc = rule.target_health_threshold and effectDamage(rule, scenario) or nil,
        periodic_damage = periodicDamage,
        periodic_ticks = effectiveTicks, application_hit_fraction = rule.healing_tick_amount
            and (events and events.application_hit_fraction or preset.magic) or nil,
        uptime = uptime, weapon_slot = rule.kind == "extra_attack" and weaponSlot or nil, form_period = form,
        absorbed_before_expiry = absorb and absorb.absorbed_before_expiry or nil,
        enemies_at_break = absorb and absorb.enemies_at_break or nil }
end

local function modeledStates(keys, timed)
    local edges, cursor = {}, {}
    for _, key in ipairs(keys) do
        local effect = timed[key]
        if not effect.estimated then return end
        local category = effect.rule.use_category or 1141
        effect.start = effect.rule.use_lockout and (cursor[category] or 0) or 0
        effect.finish = math.min(1, effect.start + effect.uptime)
        if effect.rule.use_lockout then cursor[category] = effect.finish end
        edges[#edges + 1] = effect.start
        edges[#edges + 1] = effect.finish
    end
    table.sort(edges)
    local states = {}
    for index = 2, #edges do
        local left, right = edges[index - 1], edges[index]
        if right > left then
            local active = {}
            for _, key in ipairs(keys) do
                if timed[key].start <= left and left < timed[key].finish then active[#active + 1] = key end
            end
            states[#states + 1] = { active = active, fraction = right - left }
        end
    end
    return states
end

local function markEffect(applied, position, rule, observation)
    local row = applied[position] or {}
    applied[position] = row
    row[rule.label] = observation or true
    for _, alias in ipairs(rule.aliases or {}) do row[alias] = row[rule.label] end
end

local function temporaryStatWeapon(item, rule, scenario, level, uptime)
    local stats = copy(item.stats)
    local damage = rule.stats.weapon_damage
    if damage then
        if scenario.form_attack_period and (level or 60) >= (scenario.form_min_level or 10) then return false end
        local speed = stats.weapon_speed
        if not speed or speed <= 0 or not stats.dps then return end
        local localDamage = damage * uptime
        stats.dps = stats.dps + localDamage / speed
        if stats.weapon_min_damage and stats.weapon_max_damage then
            stats.weapon_min_damage = stats.weapon_min_damage + localDamage
            stats.weapon_max_damage = stats.weapon_max_damage + localDamage
        end
    else
        local normalized = item.normalizedStats or Scoring.NormalizeStats(item.stats)
        for stat, amount in pairs(rule.stats) do
            local scale = stat == "mp5" and (scenario.useful_mana or 1) or 1
            stats[stat] = (normalized[stat] or 0) + amount * uptime * scale
        end
    end
    local weapon = copy(item)
    weapon.stats, weapon.normalizedStats = stats, Scoring.NormalizeStats(stats)
    return weapon
end

local function projectTemporaryWeaponStats(loadout, scenario, level, applied)
    local projected
    local duration = scenario.fight_seconds or 60
    for position = 16, 17 do
        local item = loadout[position]
        local temporary = item and item.temporaryEnchant
        if temporary then
            for _, rule in ipairs(item.effect_rules or EMPTY) do
                if rule.kind == "temporary_stats" then
                    local window = math.min(duration, temporary.seconds)
                    local uptime = window / duration
                    local weapon = temporaryStatWeapon(item, rule, scenario, level, uptime)
                    if weapon then
                        local spellPower = (rule.stats.spell_power or 0) + (rule.stats.spell_damage or 0)
                        if spellPower > 0 and uptime < 1 then
                            weapon.temporarySpellBonus = {amount = spellPower, window = window, uptime = uptime}
                        end
                        projected = projected or copy(loadout)
                        projected[position] = weapon
                        markEffect(applied, position, rule, {applicable = true, uptime = uptime})
                    elseif weapon == false then
                        markEffect(applied, position, rule, {applicable = false})
                    end
                end
            end
        end
    end
    return projected or loadout
end

local function rangedContainerStats(loadout, scenario, applied)
    local benchmark = scenario.effect_benchmark
    if not benchmark or benchmark.class ~= "Hunter" then return end
    if not (loadout.Quiver or loadout.Quiver1 or loadout.Quiver2 or loadout.Quiver3 or loadout.Quiver4) then return end
    local ranged = loadout[18]
    local weapon = ranged and ranged.weapon_subtype
    local base = ranged and ranged.stats.ranged_dps
    local highest, matching = 0, {}
    for position, item in pairs(loadout) do
        if item.slot == "Quiver" then
            for _, rule in ipairs(item.effect_rules or EMPTY) do
                if rule.kind == "ranged_container_haste" then
                    if base and base > 0 and contains(rule.weapon_types, weapon) then
                        highest = math.max(highest, rule.haste_percent)
                        matching[#matching + 1] = {position, rule}
                    elseif not ranged or (weapon and not contains(rule.weapon_types, weapon)) then
                        markEffect(applied, position, rule, {applicable = false})
                    end
                end
            end
        end
    end
    if highest == 0 then return end
    for _, entry in ipairs(matching) do
        local position, rule = entry[1], entry[2]
        markEffect(applied, position, rule, {ranged_container_haste = rule.haste_percent, applicable = true,
            superseded = rule.haste_percent < highest})
    end
    -- Charge the strongest matching bonus once on the weapon's base Auto
    -- Shot contribution. Casts, pets, ammo and general haste stay separate.
    return {ranged_dps = base * highest / 100}
end

local function setCoverage(loadout, scenario, weights, level)
    local applied = {}
    local equipped = {}
    for _, item in pairs(loadout) do
        if item.set_id then equipped[item.set_id] = (equipped[item.set_id] or 0) + 1 end
        if item.effect_set then
            local key = item.effect_set.key
            equipped[key] = (equipped[key] or 0) + 1
        end
    end
    for position, item in pairs(loadout) do
        if item.effect_set then
            local covered = true
            for _, bonus in ipairs(item.effect_set.bonuses) do
                if bonus.pieces <= equipped[item.effect_set.key] and not (bonus.stats or bonus.situational) then
                    local resource = bonus.resource_rule and Scoring:ResourceSetStats(bonus.resource_rule, scenario, level or 60, loadout)
                    local timed = bonus.timed_rule and scenario.effect_benchmark
                        and scenario.effect_benchmark.class == bonus.timed_rule.class
                    if not timed and (not resource or (resource.energy_per_minute or 0) > 0 and not weights.energy_per_minute
                        or (resource.rage_per_minute or 0) > 0 and not weights.rage_per_minute) then
                        covered = false
                        break
                    end
                end
            end
            if covered then applied[position] = { ["Set bonuses"] = true } end
        elseif item.set_id and item.set_bonuses and scenario.set_effect_spells then
            local covered = true
            for _, bonus in ipairs(item.set_bonuses) do
                if bonus.pieces <= equipped[item.set_id] and not byId(scenario.set_effect_spells, bonus.spell_id) then
                    covered = false
                    break
                end
            end
            if covered then applied[position] = { ["Set bonuses"] = true } end
        end
    end
    return applied
end

local function blendDerived(target, derived, fraction)
    for key, entry in pairs(derived) do
        local row = target[key]
        if not row then
            row = {source = entry.source, target = entry.target, stat = entry.stat, amount = 0, points = 0}
            target[key] = row
        end
        row.amount = row.amount + entry.amount * fraction
        row.points = row.points + entry.points * fraction
    end
end

-- The pair search supplies immutable item and build records. Effect setup can
-- read either weapon, block eligibility, set counts or which slot has a proc.
-- Oils also read spell power on every item, and custom observations can name
-- another slot. Keep those cases on the complete evaluator.
local function ringEffectKey(item)
    if not item then return false end
    if item.set_id or item.effect_set or item.shield or item.temporaryEnchant
        or item.unreadable_effects or item.missing_effects then return end
    if not item.effect_rules or not next(item.effect_rules) then return false end
    for _, rule in ipairs(item.effect_rules) do
        if rule.temporary_weapon or rule.use_lockout or rule.extra_weapon_slot == 11 or rule.extra_weapon_slot == 12 then return end
    end
    return item
end

local function ringEffects(prefix, loadout, weights, operations, ranks, scenario, level)
    if not (prefix[11] and prefix[12]) or scenario.effect_expectations or prefix.effects == false then return end
    local left, right = ringEffectKey(loadout[11]), ringEffectKey(loadout[12])
    -- Only one varying effect source. Never retain the Cartesian product.
    if left == nil or right == nil or left and right then return end
    local cache = prefix.effects
    if cache then
        if cache.scenario ~= scenario or cache.weights ~= weights or cache.operations ~= operations
            or cache.ranks ~= ranks or cache.level ~= level then return end
        local count = 0
        for position, item in pairs(loadout) do
            if position ~= 11 and position ~= 12 then
                if cache.fixed[position] ~= item then return end
                count = count + 1
            end
        end
        if count ~= cache.count then return end
    else
        local fixed, count, lockout = {}, 0
        for position, item in pairs(loadout) do
            if position ~= 11 and position ~= 12 then
                if item.temporaryEnchant then prefix.effects = false; return end
                for _, rule in ipairs(item.effect_rules or EMPTY) do
                    -- More than one lockout can make the sum sensitive to traversal order.
                    if rule.temporary_weapon or rule.extra_weapon_slot == 11 or rule.extra_weapon_slot == 12
                        or rule.use_lockout and lockout then prefix.effects = false; return end
                    if rule.use_lockout then lockout = true end
                end
                fixed[position], count = item, count + 1
            end
        end
        cache = {scenario = scenario, weights = weights, operations = operations, ranks = ranks, level = level,
            fixed = fixed, count = count, left = {}, right = {}}
        prefix.effects = cache
    end
    if right then return cache.right, right end
    return cache.left, left
end

local function prepareEffects(loadout, weights, operations, ranks, scenario, level, step)
    local applied = setCoverage(loadout, scenario, weights, level)
    loadout = projectTemporaryWeaponStats(loadout, scenario, level, applied)
    local containerStats = rangedContainerStats(loadout, scenario, applied)
    local hasRules, budget = false
    for _, item in pairs(loadout) do
        for _, rule in ipairs(item.effect_rules or EMPTY) do
            hasRules = hasRules or (rule.kind ~= "ranged_container_haste" and rule.kind ~= "temporary_stats")
            if rule.use_lockout and rule.rates and scenario.effect_benchmark then
                local category = rule.use_category or 1141
                budget = budget or {}
                budget[category] = (budget[category] or 0) + rule.rates[scenario.effect_benchmark.index] * rule.use_lockout / 60
            end
        end
    end
    if not hasRules or not (scenario.effect_expectations or scenario.effect_benchmark) then
        return loadout, applied, containerStats
    end
    local flat, timed, timedKeys = containerStats or {}, {}, {}
    local channels = scoredChannels(loadout, weights, operations, ranks, scenario, level)
    local useRules = {}
    for position, item in pairs(loadout) do
        for _, rule in ipairs(item.effect_rules or EMPTY) do
            if rule.trigger == "use" then
                useRules[#useRules + 1] = position .. ":" .. (item.key or item.variant_id or item.id) .. ":" .. rule.key
            end
        end
    end
    table.sort(useRules)
    local useSignature, timedUses, allScoped = table.concat(useRules, "|"), 0, true
    for position = 1, 18 do
        local item = loadout[position]
        local expectations = item and byId(scenario.effect_expectations, item.key or item.variant_id or item.id)
        for _, rule in ipairs(item and item.effect_rules or EMPTY) do
            if step then step(.08) end
            local useScale = rule.use_lockout and budget and 1 / math.max(1, budget[rule.use_category or 1141] or 0) or 1
            local observation = expectations and expectations[rule.key]
                or benchmarkObservation(rule, scenario, position, useScale, level, loadout)
            local stats, uptime = itemEffect(rule, observation, loadout, position, scenario)
            if observation and observation.applicable == false then
                markEffect(applied, position, rule, observation)
            elseif stats then
                local modeled = hasScoredChannel(stats, channels) or observation.benchmark
                local use = rule.trigger == "use"
                local scoped = observation.benchmark or not use or #useRules < 2 or observation.use_signature == useSignature
                if uptime then
                    if rule.heal_amount and observation.useful_fraction ~= nil then
                        local rate = expectedActivations(rule, observation, loadout, position)
                        if rate then
                            flat.proc_hps = (flat.proc_hps or 0) + rule.heal_amount * rate * observation.useful_fraction / 60
                        end
                    end
                    local key = position .. ":" .. (item.key or item.variant_id or item.id) .. ":" .. rule.key
                    timedKeys[#timedKeys + 1] = key
                    timed[key] = { rule = rule, stats = stats, uptime = uptime, position = position, modeled = modeled,
                        estimated = observation.benchmark, observation = observation }
                    if use then timedUses = timedUses + 1 end
                    allScoped = allScoped and scoped
                elseif scoped then
                    addStats(flat, stats)
                    if modeled then
                        markEffect(applied, position, rule, observation)
                    end
                end
            end
        end
    end
    local states
    if #timedKeys == 1 and allScoped then
        states = { { active = timedKeys, fraction = timed[timedKeys[1]].uptime } }
    elseif #timedKeys > 1 and (allScoped or timedUses == #useRules) then
        table.sort(timedKeys)
        states = (scenario.effect_state_observations or {})[table.concat(timedKeys, "|")]
            or modeledStates(timedKeys, timed)
    end
    if states then
        for _, effect in pairs(timed) do
            if effect.modeled then
                markEffect(applied, effect.position, effect.rule, effect.observation)
            end
        end
    end
    return loadout, applied, flat, timed, states
end

function Scoring.ScoreLoadout(loadout, weights, operations, ranks, scenario, raceId, level, includeBreakdown, evidence, skipTalentDeltas, prefix)
    local rating = BigBiSList.ForeverGearRating
    local checkpoint = rating and rating:GetWorkCheckpoint()
    local step = rating and rating.work and rating.work.stepReserveMs and checkpoint
    if checkpoint then checkpoint() end
    local records, key
    if prefix and skipTalentDeltas and not includeBreakdown and not evidence then
        records, key = ringEffects(prefix, loadout, weights, operations, ranks, scenario, level)
    end
    local saved = records and records[key]
    local applied, flat, timed, states
    if saved then
        applied, flat, timed, states = saved.applied, saved.flat, saved.timed, saved.states
    else
        loadout, applied, flat, timed, states = prepareEffects(loadout, weights, operations, ranks, scenario, level, step)
        if records then
            -- ReferenceLoadout only reads these markers to check uncertainty.
            records[key] = {applied = applied, flat = flat, timed = timed, states = states}
        end
    end
    -- Keep one ordered price per effect state, never a table of pairs.
    -- Requests for talent explanations, cap evidence or a full breakdown
    -- continue through the ordinary loadout calculation.
    local record = records and records[key]
    local plan = record and independentRings(prefix, loadout, weights, operations, ranks, scenario, raceId, level)
    local capture
    if plan then
        local prices = record.prices
        if prices then
            local left, right = loadout[11].normalizedStats, loadout[12].normalizedStats
            if step then step(.09) end
            local baseline = priceRingState(prices[1], plan, left, right)
            local total = baseline
            for i, state in ipairs(states or EMPTY) do
                if checkpoint then checkpoint() end
                local active = priceRingState(prices[i + 1], plan, left, right)
                total = total + (active - baseline) * state.fraction
            end
            if step then step(.09) end
            return total, {}, applied, copy(prices.sets), nil
        end
        capture = {{}}
    end
    local breakdown = includeBreakdown and {} or nil
    local total, explanations, sets, derived = baseLoadout(loadout, weights, operations, ranks, scenario, raceId, level,
        flat, breakdown, evidence, step, skipTalentDeltas, nil, prefix, capture and capture[1])
    if derived then
        if timed then blendDerived(evidence.derived, derived, 1)
        else evidence.derived = derived end
    end
    if states then
        local baseline, baselineExplanations = total, copy(explanations)
        local baselineBreakdown = breakdown and copy(breakdown)
        for _, state in ipairs(states) do
            if checkpoint then checkpoint() end
            local stats = copy(flat)
            for _, key in ipairs(state.active) do addStats(stats, timed[key].stats) end
            local activeBreakdown = breakdown and {}
            if capture then capture[#capture + 1] = {} end
            local active, activeExplanations, _, activeDerived = baseLoadout(loadout, weights, operations, ranks, scenario, raceId, level, stats,
                activeBreakdown, evidence, step, skipTalentDeltas, nil, prefix, capture and capture[#capture])
            total = total + (active - baseline) * state.fraction
            for id, value in pairs(activeExplanations) do
                explanations[id] = (explanations[id] or 0) + (value - (baselineExplanations[id] or 0)) * state.fraction
            end
            if breakdown then
                for stat, points in pairs(activeBreakdown) do
                    breakdown[stat] = breakdown[stat] + (points - baselineBreakdown[stat]) * state.fraction
                end
            end
            if activeDerived then
                blendDerived(evidence.derived, derived, -state.fraction)
                blendDerived(evidence.derived, activeDerived, state.fraction)
            end
        end
    end
    if step then step(.09) end
    if capture then
        capture.sets = copy(sets)
        record.prices = capture
    end
    return total, explanations, applied, sets, breakdown
end

function Scoring:StatDifferences(before, after)
    if not before or not after then return nil end
    local changes = {}
    for stat, points in pairs(after) do changes[stat] = points - (before[stat] or 0) end
    return changes
end

local function applyEnchantmentEffects(item, rules)
    if not rules then return item end
    local effects, combined = {}, {}
    for _, label in ipairs(item.effects or {}) do effects[#effects + 1] = label end
    for _, rule in ipairs(item.effect_rules or EMPTY) do combined[#combined + 1] = rule end
    for _, rule in ipairs(rules) do
        effects[#effects + 1] = rule.label
        combined[#combined + 1] = rule
    end
    item.effects, item.effect_rules = effects, combined
    return item
end

local function applyTemporaryWeaponEnchant(item, temporary)
    if not temporary then return end
    local rule = Scoring:TemporaryWeaponEnchantRule(temporary.id)
    if rule and not temporary.unreadable then
        item.temporaryEnchant = temporary
        applyEnchantmentEffects(item, {rule})
    elseif temporary.unreadable then
        item.unreadable_effects = true
    end
end

function Scoring:ReferenceItem(facts, stats, enchants, temporary)
    local model = BigBiSListData and BigBiSListData.character_scoring
    local item = { id = facts.id, name = facts.name, key = facts.key or facts.variant_id, stats = stats, normalizedStats = Scoring.NormalizeStats(stats), slot = facts.slot,
        weapon_subtype = facts.weapon_subtype, shield = facts.armor_type == "Shield", effect_rules = facts.effect_rules, effects = facts.effects,
        unreadable_effects = facts.unreadable_effects, missing_effects = facts.missing_effects, utility = facts.utility,
        set_id = model and byId(model.item_sets, facts.id), set_bonuses = facts.set_bonuses, effect_set = facts.effect_set }
    applyEnchantmentEffects(item, enchants)
    applyTemporaryWeaponEnchant(item, temporary)
    return item
end

function Scoring:ProcReversal(before, after, weights, operations, ranks, scenario, race, level, ordinary)
    if not scenario.effect_benchmark then return end
    local tests, seen, affectedSets, oils = {}, {}
    local function countSet(group, side)
        affectedSets = affectedSets or {}
        local counts = affectedSets[group.key]
        if not counts then
            counts = {group=group, before=0, after=0}
            affectedSets[group.key] = counts
        end
        counts[side] = counts[side] + 1
    end
    local function consider(item)
        for _, rule in ipairs(item and item.effect_rules or EMPTY) do
            local procOil = rule.kind == "damage" and rule.temporary_weapon
            local onlyUsefulMana = rule.kind == "temporary_stats" and rule.stats.mp5
            if (rule.ppm_range or rule.chance_range or rule.chance_target_family or rule.damage_target_family
                or procOil or onlyUsefulMana
                or rule.charge_actions or rule.kind == "passive_stats" and rule.target_family)
                and not seen[rule.key] then
                seen[rule.key] = true
                local family = rule.chance_target_family or rule.damage_target_family
                if family then
                    local label = family == "dwarf" and "Dwarves" or family == "orc" and "Orcs" or "Dragonkin"
                    if scenario.target_family == family then
                        tests[#tests + 1] = {target_family = false, reason = "Against other creatures"}
                    else
                        tests[#tests + 1] = {target_family = family, reason = "Against " .. label}
                    end
                end
                if rule.target_family then
                    local target = scenario.target_family ~= rule.target_family and rule.target_family or false
                    tests[#tests + 1] = {target_family = target, reason = target and "Against " .. rule.bonus_targets or "Against other creatures"}
                end
                if rule.delay_seconds then tests[#tests + 1] = {fight_seconds = rule.delay_seconds, reason = "In fights lasting 5 seconds or less"} end
                local rateKey = rule.review or rule.key
                if rule.ppm_range then
                    tests[#tests + 1] = {proc_rate_bounds = {[rateKey] = 1}, reason = "When " .. rule.spell_name .. " procs less often"}
                    tests[#tests + 1] = {proc_rate_bounds = {[rateKey] = 2}, reason = "When " .. rule.spell_name .. " procs more often"}
                end
                if procOil then
                    oils = oils or {}
                    oils[#oils + 1] = rateKey
                    tests[#tests + 1] = {proc_rate_bounds = {[rateKey] = 1}, can_tie = true,
                        reason = "If " .. rule.spell_name .. " gives no proc damage"}
                    tests[#tests + 1] = {proc_rate_bounds = {[rateKey] = 2}, can_tie = true,
                        reason = "If " .. rule.spell_name .. " triggers on every eligible hit"}
                    if procOil.provisional_cooldown > 0 then
                        tests[#tests + 1] = {proc_rate_bounds = {[rateKey] = 3},
                            can_tie = true, reason = "If " .. rule.spell_name .. " has no internal cooldown"}
                    end
                end
                if rule.kind == "mana_restore" and scenario.useful_mana ~= 0 then
                    tests[#tests + 1] = {useful_mana = 0, reason = "With ample Mana"}
                end
                if onlyUsefulMana then
                    local ample = scenario.useful_mana == 0
                    tests[#tests + 1] = {useful_mana = ample and 1 or 0,
                        reason = ample and "When Mana is limited" or "With ample Mana"}
                end
                if rule.charge_actions then
                    tests[#tests + 1] = {charge_duration_bounds = {[rule.spell_id] = 1},
                        reason = "When a direct critical hit spends the charge immediately"}
                    tests[#tests + 1] = {charge_duration_bounds = {[rule.spell_id] = 2},
                        reason = "When the critical-strike charge lasts the whole window"}
                end
                local low, high = self:HarmfulSpellRateRange(rule, scenario)
                if low and low ~= high then
                    local function condition(rate)
                        return ("At %.2f procs/min for %s"):format(rate, rule.spell_name)
                    end
                    tests[#tests + 1] = {spell_proc_bound = 1, reason = condition(low)}
                    tests[#tests + 1] = {spell_proc_bound = 2, reason = condition(high)}
                end
                if rule.target_health_threshold then
                    local threshold = rule.target_health_threshold
                    local label = string.format("%g%% target health", 100 * threshold)
                    tests[#tests + 1] = {target_health = threshold, proc_rate_bounds = {[rateKey] = 1},
                        reason = "At or above " .. label .. " with a lower proc rate"}
                    tests[#tests + 1] = {target_health = threshold - 0.001, proc_rate_bounds = {[rateKey] = 2},
                        reason = "Below " .. label .. " with a higher proc rate"}
                end
            end
        end
    end
    for position = 1, 18 do
        local old, new = before[position], after[position]
        if old and old.effect_set and old.effect_set.has_conditional_bonus then countSet(old.effect_set, "before") end
        if new and new.effect_set and new.effect_set.has_conditional_bonus then countSet(new.effect_set, "after") end
        if old ~= new then consider(old); consider(new)
        elseif old then
            for _, rule in ipairs(old.effect_rules or {}) do
                if rule.kind == "attack_window" or rule.temporary_weapon then consider(old); break end
            end
        end
    end
    if oils and #oils == 2 then
        for low = 1, 2 do
            for high = 1, 2 do
                tests[#tests + 1] = {proc_rate_bounds = {[oils[1]] = low, [oils[2]] = high}, can_tie = true,
                    reason = "At the limits of the weapon oil estimates"}
            end
        end
    end
    if affectedSets then
        local setKeys = {}
        for key in pairs(affectedSets) do setKeys[#setKeys + 1] = key end
        table.sort(setKeys)
        for _, key in ipairs(setKeys) do
            local counts = affectedSets[key]
            for _, bonus in ipairs(counts.group.bonuses) do
                local rule = bonus.timed_rule or bonus.resource_rule
                local wasActive, willBeActive = counts.before >= bonus.pieces, counts.after >= bonus.pieces
                local weaponsChanged = before[16] ~= after[16] or rule and rule.event == "white_attack"
                    and (before[17] ~= after[17] or before[18] ~= after[18])
                if rule and scenario.effect_benchmark.class == rule.class and
                    (wasActive ~= willBeActive or wasActive and weaponsChanged) then
                    if bonus.timed_rule then
                        tests[#tests + 1] = {proc_rate_bounds = {[rule.spell_id] = 1},
                            reason = "When " .. rule.name .. " procs less often"}
                        tests[#tests + 1] = {proc_rate_bounds = {[rule.spell_id] = 2},
                            reason = "When " .. rule.name .. " procs more often"}
                    elseif rule.mana_chance then
                        local ample = scenario.useful_mana == 0
                        tests[#tests + 1] = {useful_mana = ample and 1 or 0,
                            reason = ample and "When Mana is limited" or "With ample Mana"}
                    end
                end
            end
        end
    end
    for _, changes in ipairs(tests) do
        local alternative = copy(scenario)
        for key, value in pairs(changes) do
            if key ~= "reason" and key ~= "can_tie" then alternative[key] = value or nil end
        end
        local delta = Scoring.ScoreLoadout(after, weights, operations, ranks, alternative, race, level)
            - Scoring.ScoreLoadout(before, weights, operations, ranks, alternative, race, level)
        if ordinary * delta < -0.000001 then return changes.reason .. ", the other setup wins." end
        if changes.can_tie and math.abs(ordinary) > 0.000001 and math.abs(delta) <= 0.000001 then
            return changes.reason .. ", the setups tie."
        end
        if ordinary == 0 and math.abs(delta) > 0.000001 then
            return changes.reason .. (delta > 0 and ", this setup pulls ahead." or ", the other setup pulls ahead.")
        end
    end
end

function Scoring:HasUnresolvedEffects(item, applied)
    if item and item.stats and ((item.stats.spell_penetration or 0) > 0 or (item.stats.armor_penetration or 0) > 0) then return true end
    if not item or item.utility then return false end
    if item.unreadable_effects then return true end
    for _, label in ipairs(item.effects or {}) do
        if not (applied and applied[label]) then return true end
    end
    return false
end

function Scoring:SelectItemEffectVersion(item, build)
    local base = item.effect_rules
    if not (build and base) then return end
    local resolved
    for index, rule in ipairs(base) do
        local variant = byId(rule.build_overrides, build)
        if variant then
            resolved = resolved or copy(base)
            local changed = copy(rule)
            for key, value in pairs(variant) do changed[key] = value end
            changed.build_overrides = nil
            changed.aliases = copy(rule.aliases or EMPTY)
            changed.aliases[#changed.aliases + 1] = rule.label
            resolved[index] = changed
        end
    end
    if resolved then item.effect_rules = resolved end
end

function Scoring:PermanentEnchantCatalog(build)
    local catalog = BigBiSListData.foreverEnhancements
    if not (catalog and build and readable(build)) then return end
    local version = tostring(build)
    if version == catalog.client_build:match("(%d+)$") then return catalog end
    local review = catalog.permanent_builds and catalog.permanent_builds[version]
    if review then return catalog, review end
end

function Scoring:GetFlatEnchantTuning(id, build)
    local model = BigBiSListData and BigBiSListData.character_scoring
    local version = byId(model and model.build_tuning, build)
    return version and byId(version.flat_enchants, id)
end

local function itemIdentity(itemId, link)
    if not link then return tostring(itemId), nil end
    if not readable(link) or type(link) ~= "string" then return nil end
    local rating = BigBiSList.ForeverGearRating
    if rating then
        local key, _, fields = rating:NormalizeLink(itemId, link)
        return key, fields
    end
    local payload = link:match("item:([%-:%d]+)")
    if not payload then return nil end
    local fields = {}
    for field in (payload .. ":"):gmatch("(.-):") do fields[#fields + 1] = field end
    if tonumber(fields[1]) ~= itemId then return nil end
    local suffix = tonumber(fields[7]) or 0
    return suffix ~= 0 and (itemId .. ":" .. suffix) or tostring(itemId), fields
end

local function itemKey(item)
    return item.key or item.variant_id or tostring(item.id)
end

function Scoring:GetExactStats(itemId, stats, link)
    if not link then return stats end
    local identity, fields = itemIdentity(itemId, link)
    if not fields then return stats, true end
    local hasModifiers = false
    for index = 2, 6 do
        if (tonumber(fields[index]) or 0) ~= 0 then hasModifiers = true; break end
    end
    if not hasModifiers then return stats end
    local model = BigBiSListData and BigBiSListData.character_scoring
    local _, build
    if GetBuildInfo then _, build = GetBuildInfo() end
    if not model or (GetBuildInfo and not self:IsBuildSupported(model, build)) then return stats, true end

    local total, uncertain, socketed = copy(stats or {}), false, false
    local enchants
    for index = 2, 6 do
        local id = tonumber(fields[index]) or 0
        if id ~= 0 then
            local adjustment = index == 2 and self:GetFlatEnchantTuning(id, tonumber(build))
            local modifier = adjustment and adjustment.stats or byId(index == 2 and model.enchants or model.gems, id)
            if not modifier and index == 2 then
                local catalog = self:PermanentEnchantCatalog(build)
                modifier = catalog and catalog.flat[tostring(id)]
            end
            local rule = index == 2 and effectBuildMatches(model, build)
                and byId(model.enchant_rules, id)
            if index == 2 and byId(model.temporary_weapon_rules, id) then modifier, rule = nil, nil end
            if modifier then addStats(total, modifier)
            elseif not rule then uncertain = true end
            if rule then enchants = {rule} end
            if index > 2 then socketed = true end
        end
    end
    if socketed then
        local signature = identity .. ":" .. string.format("%d:%d:%d:%d", tonumber(fields[3]) or 0,
            tonumber(fields[4]) or 0, tonumber(fields[5]) or 0, tonumber(fields[6]) or 0)
        local bonus = byId(model.socket_bonuses, signature)
        if bonus then addStats(total, bonus)
        else uncertain = true end
    end
    return total, uncertain, enchants
end

local function readRanks(model, profile, level, entries)
    if level < 10 then return {} end
    if not C_ClassTalents or not C_ClassTalents.GetActiveConfigID or not C_Traits
        or not C_Traits.GetConfigInfo or not C_Traits.GetNodeInfo or not C_Traits.GetDefinitionInfo then return nil end
    local configId = C_ClassTalents.GetActiveConfigID()
    if not readable(configId) or type(configId) ~= "number" or configId <= 0 then return nil end
    local config = C_Traits.GetConfigInfo(configId)
    if not readable(config) or type(config) ~= "table" or type(config.treeIDs) ~= "table" then return nil end
    local ranks = {}
    for _, entry in ipairs(entries or profile.entries) do
        local trait = byId(model.traits, entry)
        if not contains(config.treeIDs, trait.tree_id) then return nil end
        local node = C_Traits.GetNodeInfo(configId, trait.node_id)
        local definition = C_Traits.GetDefinitionInfo(trait.definition_id)
        if not readable(node) or type(node) ~= "table" or not contains(node.entryIDs, entry)
            or not readable(definition) or type(definition) ~= "table" or not readable(definition.spellID)
            or definition.spellID ~= trait.spell_id then return nil end
        local active = node.activeEntry
        if not readable(active) then return nil end
        if active and (not readable(active.entryID) or not readable(active.rank)) then return nil end
        local rank = active and active.entryID == entry and active.rank
        if rank == nil or rank == false then
            if active and active.entryID == entry then return nil end
            rank = 0
        end
        if not readable(rank) or type(rank) ~= "number" or rank ~= math.floor(rank) or rank < 0 or rank > trait.max_rank then return nil end
        ranks[entry] = rank
    end
    return ranks
end

local function readPublishedBuild(model, profile, scenario, level)
    if not scenario.published_build_selectors then return end
    local ok, ranks = pcall(readRanks, model, profile, level, scenario.published_build_selectors)
    if not ok or not ranks then return end
    for _, build in ipairs(scenario.published_builds) do
        local matches = true
        for entry, rank in pairs(build.selector_ranks) do
            if byId(ranks, tonumber(entry)) ~= rank then matches = false; break end
        end
        if matches then return build.id end
    end
end

local function swapItem(model, mode, id, link, facts)
    local key = link and itemIdentity(id, link) or facts and itemKey(facts)
    if not key or (facts and itemKey(facts) ~= key) then return nil end
    local otherMode = mode == "leveling" and "pre_raid" or "leveling"
    local known = model.items[mode][key] or model.items[otherMode][key]
    local rating = BigBiSList.ForeverGearRating
    if not facts and rating then facts = rating:GetExactBaseFacts(id, link) end
    if not facts and not known then return nil end
    local item = copy(known or facts or {})
    for field, value in pairs(facts or {}) do item[field] = value end
    item.key, item.link = key, link
    if not facts and item.effect_rules and GetBuildInfo then
        local _, build = GetBuildInfo()
        if readable(build) then Scoring:SelectItemEffectVersion(item, tonumber(build)) end
    end
    item.shield = item.armor_type == "Shield" or item.shield
    item.set_id = item.set_id or byId(model.item_sets, id)
    local stats, uncertain, enchants = Scoring:GetExactStats(id, item.stats, link)
    item.stats, item.uncertain = stats, uncertain
    applyEnchantmentEffects(item, enchants)
    item.uncertain = item.uncertain or item.unreadable_effects
    if not item.stats or (item.weapon_subtype and (item.slot == "Main Hand" or item.slot == "Two Hand"
        or item.slot == "One Hand") and not item.stats.dps) then return nil end
    return item
end

local function readEquipment(model, mode, scenario)
    if not GetInventoryItemID or not GetInventoryItemLink then return nil end
    local gear = {}
    local ranged
    for slot = 1, 18 do
        if slot ~= 4 then
            local itemId = GetInventoryItemID("player", slot)
            if not readable(itemId) then return nil end
            if itemId then
                local link = GetInventoryItemLink("player", slot)
                if not readable(link) or type(link) ~= "string" then return nil end
                local item = swapItem(model, mode, itemId, link)
                if not item then return nil end
                gear[slot] = item
                if slot == 18 then ranged = {item_id = itemId, item_link = link} end
            end
        end
    end
    local unavailable
    local rating = BigBiSList.ForeverGearRating
    if rating and (gear[16] or gear[17]) then
        local temporary = rating:ReadTemporaryWeaponEnchants({MainHand = gear[16], OffHand = gear[17]})
        if gear[16] then applyTemporaryWeaponEnchant(gear[16], temporary.MainHand) end
        if gear[17] then applyTemporaryWeaponEnchant(gear[17], temporary.OffHand) end
    end
    if scenario.effect_benchmark and scenario.effect_benchmark.class == "Hunter" then
        local equipped, _, incomplete = rating:ReadRangedContainers(ranged)
        unavailable = incomplete
        for key, entry in pairs(equipped) do
            if entry.item_link then gear[key] = swapItem(model, mode, entry.item_id, entry.item_link) end
            if not gear[key] then unavailable = true end
        end
    end
    return gear, unavailable
end

local function acquireContext(model, profile, scenario, mode, level, raceId)
    local weights
    for _, band in ipairs(scenario.weights) do
        if level >= band[1] and level <= band[2] then weights = band[3] break end
    end
    if not weights then return nil end
    local ranks = readRanks(model, profile, level)
    local gear, containersUnavailable
    if ranks then gear, containersUnavailable = readEquipment(model, mode, scenario) end
    if not gear then return nil, ranks and "equipment" or "talents" end
    local scenarioForScore = scenario
    if profile.ability and ranks[profile.ability.entry] > 0 and scenario.judgement_per_minute then
        local ability = model.triggers[tostring(profile.ability.spell)]
        if ability then
            scenarioForScore = copy(scenarioForScore)
            scenarioForScore.events_per_minute = copy(scenario.events_per_minute or EMPTY)
            for _, trigger in ipairs(ability.activates) do
                scenarioForScore.events_per_minute[trigger] = (scenarioForScore.events_per_minute[trigger] or 0) + scenario.judgement_per_minute
            end
        end
    end
    return { gear = gear, ranks = ranks, weights = weights, scenario = scenarioForScore, race = raceId, level = level,
        containersUnavailable = containersUnavailable,
        publishedBuild = readPublishedBuild(model, profile, scenario, level),
        items = model.items[mode], profile = profile, slots = {}, model = model }
end

function Scoring:GetPreset(className, specName, mode)
    local model = BigBiSListData and BigBiSListData.character_scoring
    local profile = model and model.version == VERSION and model.profiles[className .. "/" .. specName]
    if not profile then return end
    return profile.scenarios[mode], profile
end

function Scoring:Invalidate()
    self.live = nil
    self.revision = (self.revision or 0) + 1
end

local function profileTuning(model, build, key)
    local tuning = byId(model.build_tuning, tonumber(build))
    return tuning and tuning.profiles[key], tuning
end

function Scoring:GetPlayerTalentSignature()
    local class = BigBiSList:DetectPlayerClass()
    local spec = class and BigBiSList:DetectPlayerSpec(class)
    local level = BigBiSList:GetDetectedPlayerLevel()
    if level and level == BigBiSList.maxLevelingLevel and UnitLevel then
        local ok, actual = pcall(UnitLevel, "player")
        if ok and readable(actual) and actual == level + 1 then level = actual end
    end
    local model = BigBiSListData and BigBiSListData.character_scoring
    local _, build
    if GetBuildInfo then _, build = GetBuildInfo() end
    local profileKey = tostring(class) .. "/" .. tostring(spec)
    local key = profileKey .. "/" .. tostring(level)
    local profile = model and model.profiles and model.profiles[profileKey]
    if profile and self:IsBuildSupported(model, build, profileKey) and level then
        local scope = profileTuning(model, build, profileKey)
        local entries = scope and scope.entries or profile.entries
        local ok, ranks = pcall(readRanks, model, profile, level, entries)
        if ok and ranks then
            local values = {}
            for _, id in ipairs(entries) do values[#values + 1] = ranks[id] or 0 end
            key = key .. "/" .. table.concat(values, ",")
            local scenario = profile.scenarios[level >= 60 and "pre_raid" or "leveling"]
            if scenario and scenario.published_build_selectors then
                key = key .. "/" .. (readPublishedBuild(model, profile, scenario, level) or "unknown")
            end
        end
    end
    return key
end

function Scoring:PlayerTalentsChanged()
    local key = self:GetPlayerTalentSignature()
    local changed = key ~= self.talentSignature
    self.talentSignature = key
    return changed
end

local function clientTuning(model, build, key, profile, scenario)
    local scope, tuning = profileTuning(model, build, key)
    if not tuning then return profile, scenario end
    if scope and (scope.operations or scope.entries) then
        profile = copy(profile)
        profile.operations = scope.operations or profile.operations
        profile.entries = scope.entries or profile.entries
    end
    scenario = copy(scenario)
    scenario.health_per_stamina = tuning.health_per_stamina
    scenario.patch_uncertain_stats = scope and scope.uncertain_stats
    scenario.reference_operations = scope and scope.reference_operations
    return profile, scenario
end

function Scoring:GetContext(className, specName, mode, level, filters)
    local model = BigBiSListData and BigBiSListData.character_scoring
    if not model or model.version ~= VERSION then return nil, "build" end
    if mode == "leveling" and not (filters and filters.live) and BigBiSList.GetCharacterDB then
        local character = BigBiSList:GetCharacterDB()
        if character and character.leveling and character.leveling.manualLevel then return nil end
    end
    local key = className .. "/" .. specName
    local scenario, profile = self:GetPreset(className, specName, mode)
    if not profile or not GetBuildInfo or not UnitRace or not UnitLevel then return nil end
    if not scenario then return nil end
    local ok, result, status = pcall(function()
        local _, build = GetBuildInfo()
        local playerLevel = UnitLevel("player")
        local _, _, race = UnitRace("player")
        if not readable(race) or not readable(playerLevel)
            or playerLevel ~= level or BigBiSList:DetectPlayerClass() ~= className then return nil end
        if not self:IsBuildSupported(model, build, key) then return nil, "build" end
        local actor = byId(scenario.personas, race)
        if not actor or actor[2] ~= BigBiSList:GetPlayerFactionName()
            or (filters and ((filters.race and filters.race ~= actor[1]) or (filters.faction and filters.faction ~= actor[2]))) then return nil end
        local target = filters and filters.effectTarget
        local encounter = filters and filters.effectEncounter
        local stateKey = table.concat({build, key, mode, level, race, filters and filters.effectEncounterKey or target or ""}, ":")
        if BigBiSList:DetectPlayerSpec(className) ~= specName then
            return nil
        end
        local rating = BigBiSList.ForeverGearRating
        local factsVersion = rating and rating.catalog and rating.catalog.observedVersion or 0
        if self.liveFactsVersion ~= factsVersion then self.live, self.liveFactsVersion = nil, factsVersion end
        self.live = self.live or {}
        if self.live[stateKey] then return self.live[stateKey] end
        local personal = self:WithGearEncounter(self:PersonalScenario(className, specName, scenario), encounter, className, level)
        if not encounter then personal = self:WithTargetFamily(personal, target) end
        local activeProfile, activeScenario = clientTuning(model, build, key, profile, personal)
        local context, missing = acquireContext(model, activeProfile, activeScenario, mode, level, race)
        if context then
            context.raceName, context.faction, context.mode = actor[1], actor[2], mode
            self.live = self.live or {}
            self.live[stateKey] = context
        end
        return context, missing
    end)
    if ok then return result, status end
end

local function score(state, gear, weights, includeBreakdown, totalOnly)
    return Scoring.ScoreLoadout(gear, weights or state.weights, state.profile.operations, state.ranks,
        state.scenario, state.race, state.level, includeBreakdown, nil, totalOnly)
end

function Scoring:SwapDependsOnWeights(before, after, weights, operations, ranks, scenario, race, level, ordinary, baselines)
    if not scenario.weight_alternatives then return false end
    ordinary = ordinary or Scoring.ScoreLoadout(after, weights, operations, ranks, scenario, race, level)
        - Scoring.ScoreLoadout(before, weights, operations, ranks, scenario, race, level)
    if ordinary == 0 then return false end
    for index, changes in ipairs(scenario.weight_alternatives) do
        local alternative = copy(weights)
        for stat, value in pairs(changes) do alternative[stat] = value end
        local baseline = baselines and baselines[index]
        if baseline == nil then
            baseline = Scoring.ScoreLoadout(before, alternative, operations, ranks, scenario, race, level)
            if baselines then baselines[index] = baseline end
        end
        local delta = Scoring.ScoreLoadout(after, alternative, operations, ranks, scenario, race, level) - baseline
        if ordinary * delta < -0.000001 then return true, delta end
    end
    return false
end

local function withSwap(gear, target, item, slot)
    local result = copy(gear)
    result[target] = item
    if slot == "Two Hand" then result[17] = nil end
    return result
end

local function replace(state, gear, target, item, slot)
    if item.required_level and item.required_level > state.level then return nil end
    local limit, copies = item.max_equipped, 0
    for index, worn in pairs(gear) do
        if index ~= target and not (slot == "Two Hand" and index == 17)
            and (worn.id == item.id or (item.unique_group and worn.unique_group == item.unique_group)) then
            copies = copies + 1
            if worn.max_equipped then limit = math.min(limit or worn.max_equipped, worn.max_equipped) end
        end
    end
    limit = limit or (item.unique_group and 1)
    if limit and copies >= limit then return nil end
    if slot == "Off Hand" then
        if gear[16] and gear[16].slot == "Two Hand" then return nil end
        if item.weapon_subtype and item.requires_dual_wield ~= false
            and (not state.scenario.dual_wield_level or state.level < state.scenario.dual_wield_level) then return nil end
    end
    return withSwap(gear, target, item, slot)
end

local function swapEffects(state, effects, baselineEffects, sets, baselineSets)
    local explanation, seen = {}, {}
    for _, effect in ipairs(state.profile.operations) do
        local difference = (effects[effect.entry] or 0) - (baselineEffects[effect.entry] or 0)
        if not seen[effect.entry] and math.abs(difference) >= 0.0001 then
            explanation[#explanation + 1] = effect.name .. " (" .. string.format("%+.2f", difference) .. ")"
            seen[effect.entry] = true
        end
    end
    local names = state.model and state.model.set_names
    for _, bonus in ipairs(names and state.scenario.sets or EMPTY) do
        local name = byId(names, bonus.set_id)
        local before = (baselineSets[bonus.set_id] or 0) >= bonus.pieces
        local after = (sets[bonus.set_id] or 0) >= bonus.pieces
        if name and before ~= after then
            explanation[#explanation + 1] = string.format("%d-piece %s bonus %s", bonus.pieces, name, after and "gained" or "lost")
        end
    end
    return explanation
end

-- Nominal chance on a qualified attack. Effective stacks and casts depend on the encounter.
function Scoring.WeaponProcChance(trigger, rank, weapon)
    local ppm = trigger and trigger.ppm[rank]
    local speed = weapon and weapon.stats.weapon_speed
    if ppm and speed then return math.min(1, ppm * speed / 60) end
end

local function dependsOnUnmodeledCombat(state, incoming, target, slot)
    local first = state.gear[target]
    local offHand = slot == "Two Hand" and state.gear[17]
    local hit = incoming.stats.hit_percent or 0
    local wornHit = (first and first.stats.hit_percent or 0) + (offHand and offHand.stats.hit_percent or 0)
    if hit ~= wornHit and (state.weights.hit_percent or 0) > 0
        and not state.scenario.hit_curves and not (state.scenario.caps and state.scenario.caps.hit_percent) then return true end
    local proc = state.profile.weapon_speed_proc
    local rank = proc and byId(state.ranks, proc.entry)
    local trigger = rank and rank > 0 and byId(state.model.triggers, proc.spell)
    if trigger and target == trigger.speed_slot
        and Scoring.WeaponProcChance(trigger, rank, incoming) ~= Scoring.WeaponProcChance(trigger, rank, first) then return true end
    for _, rule in ipairs(state.profile.uncertainty or {}) do
        local applies = not rule.entries
        for _, entry in ipairs(rule.entries or {}) do
            if (byId(state.ranks, entry) or 0) > 0 then applies = true; break end
        end
        if applies then
            for _, stat in ipairs(rule.stats) do
                if stat == "weapon_subtype" and incoming.weapon_subtype ~= (first and first.weapon_subtype) then return true end
                local gain = (incoming.stats[stat] or 0) - (first and first.stats[stat] or 0)
                    - (offHand and offHand.stats[stat] or 0)
                if math.abs(gain) > 0.0001 then return true end
            end
        end
    end
    if (target == 16 or target == 17) and not (state.scenario.form_attack_period and state.level >= (state.scenario.form_min_level or 10))
        and (state.weights.dps or 0) > 0 and #(state.profile.unresolved or {}) > 0 then
        -- An ordinary proc estimate already uses the affected weapon's swing
        -- period. Specific active talent interactions are checked above.
        local preset = state.scenario.effect_benchmark
        if preset then
            for _, piece in pairs({incoming, first, offHand}) do
                for _, rule in ipairs(piece and piece.effect_rules or {}) do
                    if rule.trigger == "weapon_hit" and rule.rates and rule.rates[preset.index] > 0 then return false end
                end
            end
        end
        return incoming.stats.weapon_speed ~= (first and first.stats.weapon_speed or nil)
            or (offHand and offHand.stats.weapon_speed ~= nil)
    end
    return false
end

-- The rating service has already checked equipment and physical copy legality.
function Scoring:HasUnmodeledSwap(state, facts, target, slot)
    -- A published variant can have no usable stats. Its unresolved verdict
    -- cannot identify a change in any of the active build's stat inputs.
    return type(facts.stats) == "table" and dependsOnUnmodeledCombat(state, facts, target, slot)
end

function Scoring:PermanentEnchantDelta(state, position, facts, link)
    local worn = state.gear[position]
    local incoming = swapItem(state.model, state.mode, facts.id, link, facts)
    if not incoming or incoming.key ~= worn.key or incoming.uncertain or worn.unreadable_effects then return end
    applyTemporaryWeaponEnchant(incoming, worn.temporaryEnchant)
    local proposal = copy(state.gear)
    proposal[position] = incoming
    local before, _, old = score(state, state.gear)
    local after, _, new = score(state, proposal)
    for slot, item in pairs(state.gear) do
        if item.uncertain or item.unreadable_effects or self:HasUnresolvedEffects(item, old and old[slot])
            or self:HasUnresolvedEffects(proposal[slot], new and new[slot]) then return end
    end
    if dependsOnUnmodeledCombat(state, incoming, position, facts.slot) then return end
    local delta = after - before
    local _, reversal = self:SwapDependsOnWeights(state.gear, proposal, state.weights,
        state.profile.operations, state.ranks, state.scenario, state.race, state.level, delta)
    if not reversal then return delta end
end

function Scoring:EvaluateSwap(state, facts, link, target, slot, roleWeights, includeBreakdown)
    local incoming = swapItem(state.model, state.mode, facts.id, link, facts)
    if not incoming or not contains(SLOTS[slot], target) then return nil end
    local proposal = replace(state, state.gear, target, incoming, slot)
    if not proposal then return nil end
    if state.baseline == nil or (includeBreakdown and not state.baselineBreakdown) then
        local baseline, effects, applied, sets, breakdown = score(state, state.gear, nil, includeBreakdown)
        -- Only the primary score supplies per-talent explanations. Price
        -- the role loadouts with the same operations and final weights.
        local roleBaseline = score(state, state.gear, roleWeights, nil, true)
        -- A yielding score can overlap another reader of this setup. Publish
        -- the complete baseline together and preserve any completed breakdown.
        if state.baseline == nil or (includeBreakdown and not state.baselineBreakdown) then
            state.baseline, state.baselineEffects, state.baselineItemEffects = baseline, effects, applied
            state.baselineSets, state.baselineBreakdown, state.roleBaseline = sets, breakdown, roleBaseline
            if state.scenario.weight_alternatives then state.alternativeBaselines = {} end
            for _, worn in pairs(state.gear) do
                if worn.uncertain then state.uncertain = true; break end
            end
        end
    end
    local total, effects, applied, sets, breakdown = score(state, proposal, nil, includeBreakdown)
    local conditional = (slot == "Quiver" or slot == "Ranged") and state.containersUnavailable or false
    for position = 1, 18 do
        local before, after = state.gear[position], proposal[position]
        local old = state.baselineItemEffects and state.baselineItemEffects[position]
        local new = applied and applied[position]
        if (before ~= after or position == 16 or position == 17)
            and (self:HasUnresolvedEffects(before, old) or self:HasUnresolvedEffects(after, new)) then
            conditional = true
        end
    end
    local without = withSwap(state.gear, target, nil, slot)
    local delta = total - state.baseline
    local _, weightReversal = self:SwapDependsOnWeights(state.gear, proposal, state.weights,
        state.profile.operations, state.ranks, state.scenario, state.race, state.level, delta, state.alternativeBaselines)
    return {
        delta = delta,
        roleDelta = score(state, proposal, roleWeights, nil, true) - state.roleBaseline,
        roleDisplaced = math.max(0, state.roleBaseline - score(state, without, roleWeights, nil, true)),
        effects = swapEffects(state, effects, state.baselineEffects, sets, state.baselineSets),
        contributions = self:StatDifferences(state.baselineBreakdown, breakdown),
        conditional = conditional or weightReversal ~= nil or state.uncertain or incoming.uncertain
            or dependsOnUnmodeledCombat(state, incoming, target, slot),
        weightReversal = weightReversal,
        proposal = proposal,
    }
end

function Scoring:RankSlot(state, slot)
    if not slot then return { all = {}, selected = {}, byIdentity = {} } end
    if state.slots[slot] then return state.slots[slot] end
    local result = { all = {}, selected = {}, byIdentity = {} }
    state.slots[slot] = result
    local slots = SLOTS[slot]
    if not slots then return result end
    -- Compare every candidate to the same legal baseline, even when two rings
    -- or trinkets can be replaced in different inventory slots.
    local base, baseEffects
    for _, target in ipairs(slots) do
        local outside = copy(state.gear)
        outside[target] = nil
        if slot == "Two Hand" then outside[17] = nil end
        local total, effects = score(state, outside)
        if base == nil or total > base then base, baseEffects = total, effects end
    end
    for _, row in ipairs(state.scenario.pools[slot] or {}) do
        local item = state.items[row[1]]
        local access = type(row[2]) == "table" and row[2] or byId(state.model and state.model.access_windows, row[2])
        for _, window in ipairs(byId(access, state.race) or {}) do
            if window[1] <= state.level and state.level <= window[2] then
                local target, total, effects
                for _, inventorySlot in ipairs(slots) do
                    local loadout = replace(state, state.gear, inventorySlot, item, slot)
                    if loadout then
                        local value, contributions = score(state, loadout)
                        if total == nil or value > total then
                            target, total, effects = inventorySlot, value, contributions
                        end
                    end
                end
                if target then
                    local difference = {}
                    for _, operation in ipairs(state.profile.operations) do
                        local entry = operation.entry
                        local delta = (effects[entry] or 0) - (baseEffects[entry] or 0)
                        if math.abs(delta) >= 0.0001 then difference[entry] = delta end
                    end
                    result.all[#result.all + 1] = { item = item, score = math.floor((total - base) * 10000 + 0.5) / 10000,
                        effects = difference, target = target, total = total }
                end
                break
            end
        end
    end
    table.sort(result.all, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        if a.item.item_level ~= b.item.item_level then return a.item.item_level > b.item.item_level end
        if a.item.name ~= b.item.name then return a.item.name < b.item.name end
        if a.item.id ~= b.item.id then return a.item.id < b.item.id end
        return (a.item.variant_id or "") < (b.item.variant_id or "")
    end)
    local best = result.all[1] and result.all[1].score or 0
    for rank, row in ipairs(result.all) do
        row.rank = rank
        result.byIdentity[itemKey(row.item)] = row
        if rank <= 3 or (best > 0 and row.score > 0 and row.score >= best * 0.95) then
            result.selected[#result.selected + 1] = row
        end
    end
    return result
end

function Scoring:Compare(state, slot, candidateId, referenceId, options)
    local scores = self:RankSlot(state, slot)
    local candidateKey = options and options.candidateVariant or tostring(candidateId)
    local candidate = scores.byIdentity[candidateKey]
    if not candidate then return nil end
    local equippedSlot = options and options.inventorySlotId
    local target = equippedSlot or candidate.target
    if not contains(SLOTS[slot], target) then return nil end
    local referenceLink = options and options.item_link
    local referenceKey = itemIdentity(referenceId, referenceLink)
    if not referenceKey then return nil end
    local worn = state.gear[target]
    local referenceItem
    if worn and worn.id == referenceId and (not referenceLink or itemKey(worn) == referenceKey) then
        if itemKey(worn) == candidateKey then return 0, {} end
        referenceItem = worn
    elseif not equippedSlot then
        local reference = scores.byIdentity[referenceKey]
        referenceItem = reference and reference.item
    end
    if not referenceItem then return nil end
    local referenceSlot = slot
    if target == 16 then
        referenceSlot = referenceItem.slot == "Two Hand" and "Two Hand" or "Main Hand"
    end
    local other = replace(state, state.gear, target, referenceItem, referenceSlot)
    if not other then return nil end
    local replacement = replace(state, state.gear, target, candidate.item, slot)
    if not replacement then return nil, nil, "illegal_swap" end
    local baseline, baselineEffects, _, baselineSets = score(state, other)
    local overall, effects, _, sets = score(state, replacement)
    return overall - baseline, swapEffects(state, effects, baselineEffects, sets, baselineSets)
end
