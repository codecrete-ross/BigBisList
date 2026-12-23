-- Outside equipment often contributes the same constant to every legal
-- loadout in a group, including the loadout with that group empty. Reuse
-- the verdict only when the scorer's deltas and tier denominators agree.
local addon = BigBiSList
local rating, scorer = addon.ForeverGearRating, addon.ForeverScoring
local deps = {}
addon.BadgeDependencies = deps
local linear = {stamina=true, spirit=true, intellect=true, strength=true, armor=true, agility=true,
    attack_power=true, spell_power=true, healing_power=true, mp5=true}
local function nonempty(t) return type(t) == "table" and next(t) ~= nil end

local function terms(instance, facts)
    if not instance or not instance.facts or instance.status then return end
    local f = facts or instance.facts
    local current = f == instance.facts
    if current and instance.badgeTerms then return instance.badgeTerms end
    local stats, uncertain, enchants = scorer:GetExactStats(f.id, f.stats, instance.item_link or instance.entry.item_link)
    if not stats or uncertain then return end
    local model = BigBiSListData.character_scoring or {}
    local sets = model.item_sets or {}
    local simple = not (sets[f.id] or sets[tostring(f.id)] or f.set_key or f.effect_set or f.unique_group or f.unique_group_id or f.max_equipped
        or nonempty(f.effects) or nonempty(f.effect_rules) or nonempty(f.procs) or nonempty(f.set_bonuses)
        or f.unreadable_effects or nonempty(f.missing_effects) or f.utility)
    local result = {stats=scorer.NormalizeStats(stats), simple=simple and not enchants, simpleWithoutEnchantEffect=simple}
    if current then instance.badgeTerms = result end
    return result
end

local function hit(stats, channel)
    local value = (stats.hit_percent or 0) + (stats[channel .. "_hit_percent"] or 0)
    if channel ~= "spell" then value = value + (stats.physical_hit_percent or 0) end
    if channel == "offhand" then value = value + (stats.melee_hit_percent or 0) end
    return value
end
local function addsHit(stats)
    for name, value in pairs(stats or {}) do
        if value ~= 0 and name:find("hit", 1, true) then return true end
    end
end

-- These additive inputs cancel even in a future or advisory comparison.
-- Keep any stat a supported profile caps or converts as an exact input.
function deps:WornProjection(inputs, previousFacts)
    local independent = {armor=true, stamina=true, spirit=true}
    local function review(s)
        if not s then return end
        for name in pairs(s.caps or {}) do independent[name] = nil end
        for _, rule in ipairs(s.conversions or {}) do independent[rule.from_stat] = nil end
        for _, purpose in ipairs(s.purpose_models or {}) do review(purpose) end
    end
    for _, spec in ipairs(inputs.player.specs) do
        for _, mode in ipairs({"leveling","pre_raid"}) do
            local scenario, profile = scorer:GetPreset(inputs.player.class, spec.name, mode)
            review(scenario)
            for _, op in ipairs(profile and profile.operations or {}) do
                if op.from_stat then independent[op.from_stat] = nil end
                if op.condition then
                    for _, key in ipairs(op.stats or {}) do independent[key] = nil end
                end
            end
        end
    end
    local outside, localWorn = {}, {}
    for slot, instance in pairs(inputs.inventory.equipment) do
        local group = inputs.wornGroups[slot]
        local t = terms(instance, previousFacts and previousFacts[slot])
        if group then
            localWorn[group] = localWorn[group] or {}
            localWorn[group][slot] = inputs.worn[slot]
        end
        local simple = t and (previousFacts and t.simpleWithoutEnchantEffect or t.simple)
        if simple and group and group ~= "Weapons" and group ~= "Ranged" then
            local stats = {}
            for key, value in pairs(t.stats) do if not independent[key] and value ~= 0 then stats[key] = value end end
            if next(stats) then outside[slot] = stats end
        else outside[slot] = inputs.worn[slot] end
    end
    inputs.outside, inputs.localWorn = rating:SavedInputKey(outside), localWorn
    inputs.wornRangedContainers = localWorn.Quiver and rating:SavedInputKey(localWorn.Quiver)
    inputs.wornTemporaryWeapons = inputs.owned and inputs.owned.temporaryWeaponSignature
end
local function extraHit(f)
    for _, effect in ipairs(f.effect_rules or {}) do
        if addsHit(effect.stats) or addsHit(effect.amounts) then return true end
    end
    for _, proc in ipairs(f.procs or {}) do if addsHit(proc.stats) then return true end end
    for _, bonus in ipairs(f.effect_set and f.effect_set.bonuses or {}) do if addsHit(bonus.stats) then return true end end
end

-- Include empty, worn and every alternative. Multiplying the greatest and
-- least single contribution by the number of legal positions is conservative.
local function envelope(inputs, group, channel)
    local key = group .. "/" .. channel
    inputs.envelopes = inputs.envelopes or {}
    local prior = inputs.envelopes[key]
    if prior ~= nil then return prior end
    local outside, low, high = 0, 0, 0
    local capacity = (group == "Ring" or group == "Trinket" or group == "Weapons") and 2 or 1
    for _, instance in ipairs(inputs.inventory.copies) do
        local f = instance.facts
        local localGroup = f and rating:GetComparisonGroup(f) == group
        if localGroup or instance.state == "equipped" then
            local t = terms(instance)
            if not t or extraHit(f) then inputs.envelopes[key] = false; return false end
            local value = hit(t.stats, channel)
            if localGroup then low, high = math.min(low, value), math.max(high, value)
            else outside = outside + value end
        end
    end
    local result = {outside + capacity * low, outside + capacity * high}
    inputs.envelopes[key] = result
    return result
end

local function safeScenario(inputs, group, scenario, active, changes, hitShift, weights)
    if scenario.published_builds then return false end
    local sensitive = {block_percent=true, block_value=true, expertise=true, weapon_damage=true}
    for key in pairs(scenario.caps or {}) do sensitive[key] = true end
    local routes = {}
    local offhand = inputs.inventory.equipment.OffHand
    local shield = offhand and offhand.facts and offhand.facts.armor_type == "Shield"
    local hitBonus = {}
    for k, v in pairs(scenario.reference_bonuses or {}) do hitBonus[k] = v end
    for _, route in ipairs(scenario.conversions or {}) do
        if route.condition ~= "shield" or shield then
            if hitShift and route.stat:find("hit", 1, true) then return false end
            routes[#routes+1] = {route.from_stat, route.stat}
        end
    end
    for _, op in ipairs(active and active.profile.operations or {}) do
        local rank = active.ranks[op.entry] or active.ranks[tostring(op.entry)] or 0
        local refs = scenario.reference_ranks or {}
        local ref = refs[op.entry] or refs[tostring(op.entry)] or 0
        local applies = not op.condition or op.condition == "shield" and shield or op.condition == "two_hand" and inputs.owned.equippedTwoHand
        for _, key in ipairs(op.stats or {}) do
            if applies and rank > 0 and op.kind == "convert" then routes[#routes+1] = {op.from_stat, key} end
            if hitShift and key:find("hit", 1, true) and inputs.player.level >= (op.min_level or 1)
                and inputs.player.level <= (op.max_level or 60) then
                if op.kind == "add" then
                    hitBonus[key] = (hitBonus[key] or 0) + (applies and op.factors[rank] or 0) - (op.factors[ref] or 0)
                elseif applies and rank > 0 then return false end
            end
        end
    end
    -- A shield or weapon swap can activate a different stat multiplier.
    if group == "Weapons" or group == "Ranged" then return false end
    if scenario.intellect_crit and sensitive.crit_percent then sensitive.intellect = true end
    if scenario.agility_conversion and (sensitive.crit_percent or sensitive.attack_power or sensitive.armor
        or sensitive.ranged_attack_power) then sensitive.agility = true end
    for _ = 1, #routes do
        for _, route in ipairs(routes) do
            if sensitive[route[2]] or route[2]:find("hit", 1, true) then sensitive[route[1]] = true end
        end
    end
    for key in pairs(changes) do
        if key ~= "hit_percent" and sensitive[key] then return false end
    end
    if not hitShift then return true end
    for _, set in ipairs(scenario.sets or {}) do
        if addsHit(set.stats) then
            local count, ids = 0, BigBiSListData.character_scoring.item_sets or {}
            for _, instance in ipairs(inputs.inventory.copies) do
                local f = instance.facts
                if f and (instance.state == "equipped" or rating:GetComparisonGroup(f) == group)
                    and (ids[f.id] or ids[tostring(f.id)]) == set.set_id then count = count + 1 end
            end
            if count >= set.pieces then return false end
        end
    end
    local function inSegment(channel, caps)
        local span = envelope(inputs, group, channel)
        if not span then return false end
        local bonus = hit(hitBonus, channel)
        local low, high = span[1] + bonus, span[2] + bonus
        if low == high then return true end
        local bottom, top = math.min(low, low + hitShift), math.max(high, high + hitShift)
        if bottom < 0 then return false end
        for _, cap in ipairs(caps) do if bottom < cap and top > cap then return false end end
        return true
    end
    for key in pairs(scenario.caps or {}) do
        if key:find("hit", 1, true) and key ~= "hit_percent" then return false end
        if key == "hit_percent" and not scenario.hit_curves then return false end
    end
    -- Timed spell hit is clipped against the benchmark before coefficients
    -- are applied. Even a zero generic hit weight can affect that channel.
    if scenario.effect_benchmark and weights and (weights.spell_hit_percent or 0) ~= 0
        and not envelope(inputs, group, "spell") then return false end
    if weights and (weights.hit_percent or 0) == 0 and not scenario.weight_alternatives then return true end
    for _, curve in ipairs(scenario.hit_curves or {}) do
        local caps = {}
        for i, segment in ipairs(curve.segments) do
            local cap = segment[1]
            if inputs.player.level < 60 or scenario.enemy_level_delta then
                local spell, delta = curve.channel == "spell", scenario.enemy_level_delta or 0
                local base = delta >= 3 and (spell and 17 or 8) or (spell and 4 + delta or 5 + delta * 0.5)
                cap = base + math.max(0, cap - (spell and 17 or 8))
            end
            caps[i] = cap
        end
        if not inSegment(curve.channel, caps) then return false end
    end
    return true
end

function deps:Changes(before, after)
    if before.characterKey ~= after.characterKey or next(before.waiting) or next(after.waiting) then return end
    -- Ammo bag haste depends on the ranged weapon and other equipped bags.
    if before.wornRangedContainers ~= after.wornRangedContainers then return end
    if (before.wornTemporaryWeapons or "") ~= "" or (after.wornTemporaryWeapons or "") ~= "" then return end
    local changed, stats = {}, {}
    for _, def in ipairs(addon:GetEquipmentSlotDefinitions()) do
        local slot = def.key
        if before.worn[slot] ~= after.worn[slot] then
            local group = before.wornGroups[slot] or after.wornGroups[slot]
            if not group or group == "Weapons" or group == "Ranged" then return end
            changed[group] = true
            local function accumulate(instance, sign)
                if not instance then return true end
                local t = terms(instance)
                if not t or not t.simple then return false end
                for stat, value in pairs(t.stats) do stats[stat] = (stats[stat] or 0) + sign * value end
                return true
            end
            if not accumulate(before.inventory.equipment[slot], -1) or not accumulate(after.inventory.equipment[slot], 1) then return end
        end
    end
    for stat, value in pairs(stats) do
        if value == 0 then stats[stat] = nil
        elseif not linear[stat] and stat ~= "hit_percent" then return end
    end
    return {groups=changed, stats=stats, tested={}}
end

-- A host may redraw before the queued dependency comparison. Each
-- SetCatalogObservation increments the version once, including replacements.
-- Only additions of known, unowned IDs can leave a current owned badge intact.
-- Share the proof across the buttons in that draw, never across revisions.
function deps:OnlyUnownedAdditions(inputs)
    local catalog, prior = inputs.inventory.catalog, inputs.originalObservations
    local revision = catalog.observedVersion
    if not prior or not revision then return false end
    if revision == inputs.checkedObservation then return inputs.onlyAdditions end
    inputs.checkedObservation, inputs.onlyAdditions = revision, false
    local delta = revision - (inputs.observed or 0)
    if delta < 1 then return false end
    local additions = 0
    for key, item in pairs(catalog.observed) do
        if prior[key] then
            if prior[key] ~= item then return false end
        else
            if type(item.id) ~= "number" or item.id <= 0 or inputs.owned[item.id] then return false end
            additions = additions + 1
        end
    end
    if delta ~= additions then return false end
    for key in pairs(prior) do
        if not catalog.observed[key] then return false end
    end
    inputs.onlyAdditions = true
    return true
end

function deps:Retains(changes, before, after, group, mark, itemId)
    if not changes or changes.groups[group] then return false end
    if before.groups[group] ~= after.groups[group] then
        -- Earned current badges skip the reference shortlist. A discovered
        -- unowned option leaves their exact worn and competing copies intact.
        local owned = before.ownedGroups and before.ownedGroups[group]
        if not (mark and mark.currentOwnedComparison and type(owned) == "string"
            and after.ownedGroups and owned == after.ownedGroups[group]
            and before.owned == after.owned and before.outside == after.outside
            and before.ownedObservationKey and before.ownedObservationKey == after.ownedObservationKey) then return false end
    end
    if before.player and after.player and (before.player.guidePhase ~= after.player.guidePhase or before.player.raidPresentation ~= after.player.raidPresentation) then return false end
    if before.encounter ~= after.encounter or mark and mark.situation then return false end
    if itemId and BigBiSListData.published_gear then
        local player = after.player
        for _, spec in ipairs(player.specs) do
            if spec.role == "active" or spec.role == "dual" then
                local evidence = rating:GetPublishedSituations(player.class, spec.name, player.guidePhase or player.phase, itemId)
                if evidence and #evidence.rows > 0 then return false end
            end
        end
    end
    if not next(changes.stats) then return true end
    -- A positive current verdict needs only its earlier active/tracked specs.
    -- Future and negative results can depend on later level and advisory models.
    if not mark or not mark.spec or not mark.appearance or mark.appearance.futureLevel then return false end
    local key = group .. "/" .. mark.spec.name
    if changes.tested[key] ~= nil then return changes.tested[key] end
    changes.tested[key] = false
    local player = after.player
    for _, spec in ipairs(player.specs) do
        if spec.role == "active" or spec.role == "dual" then
            local ctx = rating:GetContext(player.class, spec.name, player.phase, player.level, after.owned)
            if not ctx then return false end
            ctx = rating:WithCharacterBuild(ctx, true)
            local purposes = rating:GetPurposeContexts(ctx)
            if #purposes == 0 then purposes = {ctx} end
            for _, p in ipairs(purposes) do
                local scenario = p.referenceScenario
                if not scenario or not safeScenario(before, group, scenario, p.activeBuild,
                    changes.stats, changes.stats.hit_percent, p.weights) then return false end
            end
            if spec.name == mark.spec.name then changes.tested[key] = true; return true end
        end
    end
    return false
end
