local H = dofile("tests/lua_ui_harness.lua")
local liveBuild = tonumber((...)) or 71309
local build, level, class, spec, race, faction, raceID = 71139, 60, "Rogue", "Combat", "Human", "Alliance", 1
GetBuildInfo = function() return "1.60.1", tostring(build), nil, 16001 end
UnitLevel = function() return level end
UnitClass = function() return class, class:upper() end
UnitClassBase = function() return class:upper() end
UnitFactionGroup = function() return faction end
UnitRace = function() return race, race, raceID end
GetInventoryItemID = function() return nil end
GetInventoryItemLink = function() return nil end

local ui = H.load("forever", true)
local addon, model = BigBiSList, BigBiSListData.character_scoring
local scoring, rating = addon.ForeverScoring, addon.ForeverGearRating
addon.DetectPlayerSpec = function() return spec end
local trees = {}
for _, trait in pairs(model.traits) do trees[#trees + 1] = trait.tree_id end

local function character(key, actor, id, chosenLevel, chosenRanks)
    class, spec = key:match("([^/]+)/(.+)")
    race, faction, raceID = actor[1], actor[2], tonumber(id)
    level = chosenLevel
    H.useReferenceTalents(class, spec, chosenRanks)
    C_Traits.GetConfigInfo = function() return {treeIDs = trees} end
    scoring:Invalidate()
end

local buildOrder = {71139, 71309}
if liveBuild >= 71427 then buildOrder[#buildOrder + 1] = 71346 end
if liveBuild == 71619 then buildOrder[#buildOrder + 1] = 71427 end
if liveBuild ~= 71139 and liveBuild ~= 71309 then buildOrder[#buildOrder + 1] = liveBuild end
local testedBuilds = {unpack(buildOrder)}
testedBuilds[#testedBuilds + 1] = 79999
local contexts, purposes, fallback = 0, 0, 0
for _, version in ipairs(testedBuilds) do
    build = version
    for key, profile in pairs(model.profiles) do
        for _, mode in ipairs({"leveling", "pre_raid"}) do
            local actors = {}
            for id, actor in pairs(profile.scenarios[mode].personas) do
                if not actors[actor[2]] then
                    actors[actor[2]] = true
                    character(key, actor, id, mode == "leveling" and 59 or 60)
                    local context, why = scoring:GetContext(class, spec, mode, level, {live = true})
                    if build == 79999 or key == "Druid/Balance" then
                        assert(not context and why == "build", key .. " needs the qualified fallback")
                        fallback = fallback + 1
                    else
                        assert(context and not why, key .. " needs a live context")
                        assert(context == scoring:GetContext(class, spec, mode, level, {live = true}))
                        local rated = assert(rating:GetContext(class, spec, mode == "leveling" and "LEVELING" or "PR",
                            level, ui:GetOwnedSnapshot()))
                        local active = assert(rating:WithCharacterBuild(rated, true))
                        assert(active.activeBuild and active.activeBuild.profile.operations == context.profile.operations,
                            key .. " personal comparison ignored live talents")
                        for _, purpose in ipairs(rating:GetPurposeContexts(active)) do
                            assert(purpose.weights and purpose.activeBuild
                                and purpose.activeBuild.profile == active.activeBuild.profile)
                            purposes = purposes + 1
                        end
                        contexts = contexts + 1
                    end
                end
            end
        end
    end
end
assert(contexts == 108 * #buildOrder and fallback == 112 + 4 * #buildOrder and purposes > contexts)

build = liveBuild
for _, key in ipairs({"Paladin/Protection", "Paladin/Retribution"}) do
    for _, mode in ipairs({"leveling", "pre_raid"}) do
        character(key, {"Human", "Alliance"}, 1, mode == "leveling" and 59 or 60)
        local context, reason = scoring:GetContext(class, spec, mode, level, {live = true})
        assert(context and not reason,
            ("%s lost direct personal scoring on pinned Forever build %d (%s)"):format(key, build, tostring(reason)))
        local gear = assert(rating:GetContext(class, spec, mode == "leveling" and "LEVELING" or "PR",
            level, ui:GetOwnedSnapshot()))
        local active = assert(rating:WithCharacterBuild(gear, true))
        assert(active.activeBuild and active.activeBuild.profile.operations == context.profile.operations,
            key .. " personal gear comparison did not use its pinned live build")
    end
end

if liveBuild == 71346 or liveBuild == 71427 or liveBuild == 71619 then
    local removed = 129646
    local node = (model.traits[removed] or model.traits[tostring(removed)]).node_id
    for _, key in ipairs({"Hunter/Beast mastery", "Hunter/Marksmanship", "Hunter/Survival"}) do
        build = 71309
        local profile = model.profiles[key]
        local ranks = {}
        for _, entry in ipairs(profile.entries) do ranks[#ranks + 1] = 0 end
        local untrained = table.concat(ranks, ",")
        character(key, {"Orc", "Horde"}, 2, 60, untrained)
        local original = assert(scoring:GetContext(class, spec, "pre_raid", level, {live = true}))
        assert(original.ranks[removed] == 0, "The previous build must expose the original untrained tree node")
        local gear = {[11] = {stats = {agility = 40}}}
        local before = scoring.ScoreLoadout(gear, original.weights, original.profile.operations, original.ranks,
            original.scenario, original.race, level)
        build = liveBuild
        character(key, {"Orc", "Horde"}, 2, 60, untrained)
        local nativeNodeInfo, removedReads = C_Traits.GetNodeInfo, 0
        C_Traits.GetNodeInfo = function(config, id)
            if id == node then removedReads = removedReads + 1; return nil end
            return nativeNodeInfo(config, id)
        end
        local context, reason = scoring:GetContext(class, spec, "pre_raid", level, {live = true})
        assert(context and not reason, key .. " lost live advice after Lightning Reflexes was removed")
        assert(not context.ranks[removed], key .. " retained a rank in the retired talent")
        for _, rule in ipairs(context.profile.operations) do
            assert(rule.entry ~= removed, key .. " retained the retired talent's agility scaling")
        end
        local current = scoring.ScoreLoadout(gear, context.weights, context.profile.operations, context.ranks,
            context.scenario, context.race, level)
        assert(math.abs(current - before) < 0.00001, key .. " lost reference normalization for the retired talent")
        local signature = scoring:GetPlayerTalentSignature()
        assert(signature:sub(1, #key + 4) == key .. "/60/" and removedReads == 0,
            key .. " queried a retired talent or lost its retained talent signature")
    end
end

local function operation(context, entry, kind)
    for _, row in ipairs(context.profile.operations) do
        if row.entry == entry and row.kind == kind then return row end
    end
end

local function close(actual, wanted)
    assert(math.abs(actual - wanted) < 0.00001, tostring(actual) .. " expected " .. tostring(wanted))
end

for _, version in ipairs(buildOrder) do
    build = version
    character("Rogue/Combat", {"Human", "Alliance"}, 1, 60)
    local rogue = assert(scoring:GetContext(class, spec, "pre_raid", level, {live = true}))
    local dual = assert(operation(rogue, 141297, "offhand_damage"))
    assert(dual.factors[2] == (build >= 71309 and 1 or .5))
    local weapon = {[17] = {stats = {dps = 40}}}
    local referenceValue = 40 * rogue.scenario.offhand_dps_factor
    close(scoring.ScoreLoadout(weapon, {dps = 1}, {dual}, {[141297] = 2}, rogue.scenario, 1, 60),
        referenceValue * (build >= 71309 and 4 / 3 or 1))
    assert((rogue.scenario.health_per_stamina or 10) == (build >= 71309 and 15 or 10))

    local profile = model.profiles["Shaman/Enhancement"]
    local ranks = {}
    for _, entry in ipairs(profile.entries) do ranks[#ranks + 1] = entry == 129401 and 5 or 0 end
    character("Shaman/Enhancement", {"Orc", "Horde"}, 2, 60, table.concat(ranks, ","))
    local shaman = assert(scoring:GetContext(class, spec, "pre_raid", level, {live = true}))
    assert(shaman.ranks[129401] == 5 and shaman.profile.weapon_speed_proc.spell == 408498)
    local healing = model.profiles["Shaman/Restoration"]
    local healingRanks = {}
    for _, entry in ipairs(healing.entries) do healingRanks[#healingRanks + 1] = entry == 129389 and 5 or 0 end
    character("Shaman/Restoration", {"Orc", "Horde"}, 2, 60, table.concat(healingRanks, ","))
    local resto = assert(scoring:GetContext(class, spec, "pre_raid", level, {live = true}))
    local tidal = assert(operation(resto, 129389, "efficiency"))
    for rank = 1, 5 do
        close(tidal.factors[rank], -rank * (build == 71619 and 2 or 1) / 100)
    end
    rating.catalog = nil
    local blade = assert(rating:GetPublishedFacts("272452"))
    assert(blade.stats.stamina == (build == 71619 and 14 or 2))
    close(blade.stats.dps, build == 71619 and 49.66 or 47.24)
    local disputed = rating:GetCatalog(BigBiSListData.stat_rank).items["272520"]
    if build == 71619 then
        assert(disputed.stats_unavailable and not next(disputed.stats), "disputed Armor was priced")
    else
        assert(disputed.stats.armor, "the prior client lost its reviewed Armor")
    end
    local maelstrom = operation(shaman, 129401, "add")
    if build >= 71309 then
        assert(maelstrom and maelstrom.factors[1] == 1 and maelstrom.factors[5] == 9)
        assert(shaman.scenario.patch_uncertain_stats.nature_damage:find("Maelstrom", 1, true))
    else
        assert(not maelstrom and not shaman.scenario.patch_uncertain_stats)
    end
end

if liveBuild == 71346 or liveBuild == 71427 or liveBuild == 71619 then
    local oldReview, newReview
    for _, version in ipairs(testedBuilds) do
        build, rating.catalog = version, nil
        local buildKnown, patched = build ~= 79999, build == 71346 or build == 71427 or build == 71619
        if buildKnown then
            for _, id in ipairs({"226772", "226881"}) do
                local set = assert(rating:GetPublishedFacts(id).effect_set)
                local found = 0
                for _, bonus in ipairs(set.bonuses) do
                    if bonus.spell_id == 14049 or bonus.spell_id == 30772 then
                        assert(bonus.spell_id == ((build == 71427 or build == 71619) and 30772 or 14049))
                        assert(bonus.pieces == 6 and bonus.stats.attack_power == 40)
                        found = found + 1
                    end
                end
                assert(found == 1)
            end
        end
        local stats, uncertain = scoring:GetExactStats(13397, {armor = 52}, "item:13397:925")
        assert(stats.armor == 52 and stats.defense == (buildKnown and (patched and 5 or 2) or nil))
        assert(not not uncertain == not buildKnown)
        local enchantRevision = rating:SavedEffectKey(nil, "item:13397:925")
        assert((enchantRevision ~= nil) == patched, "Only the changed permanent enchant may invalidate this saved item")
        assert(rating:SavedEffectKey(nil, "item:13397:0") == nil)
        local ankh = assert(rating:GetPublishedFacts("1713"))
        local effect = assert(ankh.effect_rules[1])
        assert(effect.amounts.proc_hps == (patched and 900 or 720) and #ankh.effect_rules == 1)
        if patched then newReview = rating:SavedEffectKey(ankh, "item:1713:0")
        else oldReview = rating:SavedEffectKey(ankh, "item:1713:0") end
        assert(effect.cooldown == 300 and effect.shared_cooldown == 120)
        local gear = {[13] = scoring:ReferenceItem(ankh, ankh.stats or {})}
        local scenario = {effect_expectations = {[ankh.key] = {[effect.key] = {per_minute = .2, useful_fraction = 1}}}}
        local points, _, applied = scoring.ScoreLoadout(gear, {proc_hps = 1}, {}, {}, scenario, 1, 60)
        close(points, patched and 3 or 2.4)
        assert(applied[13][effect.label] and not scoring:HasUnresolvedEffects(gear[13], applied[13]))
        local cap = assert(rating:GetPublishedFacts("12752"))
        if patched then
            assert(cap.level == 0 and #cap.classes == 5)
            assert(not table.concat(cap.classes, "/"):find("Paladin", 1, true))
            assert(table.concat(cap.classes, "/") == "Druid/Mage/Priest/Shaman/Warlock")
        else
            assert(cap.classes == nil, "The new class restriction leaked into an unverified older catalog")
        end
    end
    assert(oldReview and newReview and newReview ~= oldReview, "Ankh of Life retained the previous build's advice key")
end

local activeID, location, subclass, seconds
Enum = Enum or {}
Enum.WeaponSlot = {MainHand = 0, OffHand = 1, Ranged = 2}
Enum.ItemEnchantType = {Temporary = 2, Permanent = 1, Imbue = 3}
C_Item = C_Item or {}
C_Item.GetItemInfoInstant = function() return 15806, nil, nil, location, nil, 2, subclass end
C_Item.GetWeaponEnchantInfo = function(hand)
    assert(hand == 0)
    return {{hasEnchant = true, enchantType = 1, enchantID = 1900, timeLeft = 0},
        {hasEnchant = true, enchantType = 2, enchantID = activeID, timeLeft = seconds * 1000}}
end
local link = "item:15806:1900"
local equipped = {MainHand = {item_id = 15806, item_link = link}}
local locations = {{13, "INVTYPE_WEAPON"}, {17, "INVTYPE_2HWEAPON"},
    {21, "INVTYPE_WEAPONMAINHAND"}, {22, "INVTYPE_WEAPONOFFHAND"}}
local function allows(mask, bit)
    return not mask or mask == 0 or math.floor(mask / 2 ^ bit) % 2 == 1
end

for _, version in ipairs(testedBuilds) do
    build = version
    local count = 0
    for id, rule in pairs(model.temporary_weapon_rules) do
        local scope = rule.temporary_weapon
        location, subclass = nil, nil
        for _, entry in ipairs(locations) do
            if allows(scope.inventory_mask, entry[1]) then location = entry[2]; break end
        end
        for id = 0, 20 do
            if allows(scope.subclass_mask, id) then subclass = id; break end
        end
        assert(location and subclass)
        activeID, seconds = tonumber(id), 180
        local active = rating:ReadTemporaryWeaponEnchants(equipped).MainHand
        assert(active and active.unreadable == (build == 79999), id)
        local selected = scoring:TemporaryWeaponEnchantRule(activeID)
        local expected = rule.build_overrides and (rule.build_overrides[build] or rule.build_overrides[tostring(build)]) or rule
        local available = selected == expected
        if build == 71619 and (activeID == 25 or activeID == 26) then
            assert(selected ~= rule and selected.temporary_weapon.spell_power_coefficient == 0)
        end
        assert(available == (build ~= 79999),
            ("Temporary weapon enchant %s eligibility changed on Forever build %d"):format(id, build))
        local _, uncertain, permanent = scoring:GetExactStats(15806, {dps = 40, weapon_speed = 2}, link)
        if build == 79999 then assert(uncertain and not permanent)
        else
            assert(not uncertain and permanent and permanent[1].spell_id == 20007)
            local item = scoring:ReferenceItem({id = 15806, slot = "Main Hand"}, {dps = 40, weapon_speed = 2}, permanent, active)
            assert(#item.effect_rules == 2 and item.temporaryEnchant == active)
        end
        seconds = 0
        assert(not rating:ReadTemporaryWeaponEnchants(equipped).MainHand, id .. " expired enchant still active")
        count = count + 1
    end
    assert(count == 19)
end
print(("Forever client compatibility · %d active contexts · %d purpose checks · %d fallback contexts · 19 temporary rules and Crusader")
    :format(contexts, purposes, fallback))
print(("Pinned Forever build %d · four Paladin live contexts · %d builds checked for temporary rules")
    :format(liveBuild, #testedBuilds))
