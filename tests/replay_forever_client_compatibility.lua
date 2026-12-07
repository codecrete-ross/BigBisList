local H = dofile("tests/lua_ui_harness.lua")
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

local contexts, purposes, fallback = 0, 0, 0
for _, version in ipairs({71139, 71309, 79999}) do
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
assert(contexts == 216 and fallback == 120 and purposes > 216)

local function operation(context, entry, kind)
    for _, row in ipairs(context.profile.operations) do
        if row.entry == entry and row.kind == kind then return row end
    end
end

local function close(actual, wanted)
    assert(math.abs(actual - wanted) < 0.00001, tostring(actual) .. " expected " .. tostring(wanted))
end

for _, version in ipairs({71139, 71309}) do
    build = version
    character("Rogue/Combat", {"Human", "Alliance"}, 1, 60)
    local rogue = assert(scoring:GetContext(class, spec, "pre_raid", level, {live = true}))
    local dual = assert(operation(rogue, 141297, "offhand_damage"))
    assert(dual.factors[2] == (build == 71309 and 1 or .5))
    local weapon = {[17] = {stats = {dps = 40}}}
    local referenceValue = 40 * rogue.scenario.offhand_dps_factor
    close(scoring.ScoreLoadout(weapon, {dps = 1}, {dual}, {[141297] = 2}, rogue.scenario, 1, 60),
        referenceValue * (build == 71309 and 4 / 3 or 1))
    assert((rogue.scenario.health_per_stamina or 10) == (build == 71309 and 15 or 10))

    local profile = model.profiles["Shaman/Enhancement"]
    local ranks = {}
    for _, entry in ipairs(profile.entries) do ranks[#ranks + 1] = entry == 129401 and 5 or 0 end
    character("Shaman/Enhancement", {"Orc", "Horde"}, 2, 60, table.concat(ranks, ","))
    local shaman = assert(scoring:GetContext(class, spec, "pre_raid", level, {live = true}))
    assert(shaman.ranks[129401] == 5 and shaman.profile.weapon_speed_proc.spell == 408498)
    local maelstrom = operation(shaman, 129401, "add")
    if build == 71309 then
        assert(maelstrom and maelstrom.factors[1] == 1 and maelstrom.factors[5] == 9)
        assert(shaman.scenario.patch_uncertain_stats.nature_damage:find("Maelstrom", 1, true))
    else
        assert(not maelstrom and not shaman.scenario.patch_uncertain_stats)
    end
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

for _, version in ipairs({71139, 71309, 79999}) do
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
        assert((scoring:TemporaryWeaponEnchantRule(activeID) == rule) == (build ~= 79999), id)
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
