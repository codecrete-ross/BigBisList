local H = dofile("tests/lua_ui_harness.lua")
local cases = {
    fire = {
        class = "Mage", spec = "Fire", equipment = {[16] = "item:13964", [17] = "item:11904"},
        candidate = 18534, slot = "Two Hand", physical = "MainHand",
    },
    holy = {
        class = "Priest", spec = "Holy", equipment = {[16] = "item:13360", [17] = "item:15805"},
        candidate = 22315, slot = "Main Hand", physical = "MainHand",
    },
    combat = {
        class = "Rogue", spec = "Combat", equipment = {[16] = "item:19104", [17] = "item:15806"},
        candidate = 19100, slot = "Off Hand", physical = "OffHand",
    },
}
local name = arg[1] or "fire"
local test = assert(cases[name])
local native = name == "fire" and arg[2] == "hosts" and dofile("tests/forever_native_tooltip.lua")(H)
local items = {
    [13964] = {"Witchblade", "INVTYPE_WEAPONMAINHAND", 2, 15, 58},
    [11904] = {"Spirit of Aquementas", "INVTYPE_HOLDABLE", 4, 0, 60},
    [18534] = {"Rod of the Ogre Magi", "INVTYPE_2HWEAPON", 2, 10, 58},
    [13360] = {"Gift of the Elven Magi", "INVTYPE_WEAPONMAINHAND", 2, 15, 58},
    [22315] = {"Hammer of Revitalization", "INVTYPE_WEAPONMAINHAND", 2, 4, 58},
    [15805] = {"Penelope's Rose", "INVTYPE_HOLDABLE", 4, 0, 58},
    [19104] = {"Stormstrike Hammer", "INVTYPE_WEAPON", 2, 4, 60},
    [15806] = {"Mirah's Song", "INVTYPE_WEAPON", 2, 7, 60},
    [19100] = {"Electrified Dagger", "INVTYPE_WEAPON", 2, 15, 60},
}
local worn, temporary, contents = test.equipment, {}, {}
local function id(link)
    return type(link) == "number" and link or type(link) == "string" and tonumber(link:match("item:(%d+)"))
end
local function close(actual, expected, label)
    assert(type(actual) == "number" and math.abs(actual - expected) < .00001,
        label .. " · " .. tostring(actual) .. " expected " .. tostring(expected))
end
local function itemInfo(link)
    local item = items[id(link)]
    if item then return item[1], link, 3, nil, item[5], nil, nil, nil, item[2] end
end
UnitLevel = function() return 60 end
UnitClass = function() return test.class, test.class:upper() end
UnitClassBase = function() return test.class:upper() end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitGUID = function() return "Player-1-AppliedStats" end
GetBuildInfo = function() return "1.60.1", arg[3] or "71139", nil, 16001 end
GetInventoryItemID = function(_, slot) return id(worn[slot]) end
GetInventoryItemLink = function(_, slot) return worn[slot] end
Enum = Enum or {}
Enum.WeaponSlot = {MainHand = 0, OffHand = 1}
Enum.ItemEnchantType = {Permanent = 1, Temporary = 2}
C_Timer.NewTimer = function(delay, callback)
    local handle = {Cancel = function(self) self.cancelled = true end}
    C_Timer.After(delay, function() if not handle.cancelled then callback() end end)
    return handle
end
C_Item = {
    IsItemDataCachedByID = function(item) return items[item] ~= nil end,
    GetItemInfo = itemInfo,
    GetItemInfoInstant = function(link)
        local item = items[id(link)]
        if item then return id(link), nil, nil, item[2], nil, item[3], item[4] end
    end,
    GetWeaponEnchantInfo = function(hand)
        local enchant = temporary[hand]
        if not enchant then return {} end
        return {{enchantType = 2, hasEnchant = true, enchantID = enchant.id,
            timeLeft = math.max(0, (enchant.expires - H.now) * 1000)}}
    end,
}
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and #contents or 0 end,
    GetContainerItemID = function(bag, slot) return bag == 0 and id(contents[slot]) or nil end,
    GetContainerItemLink = function(bag, slot) return bag == 0 and contents[slot] or nil end,
    GetContainerItemInfo = function(bag, slot)
        local link = bag == 0 and contents[slot]
        if link then return {itemID = id(link), hyperlink = link, stackCount = 1} end
    end,
}

local ui = H.load("forever", true)
local addon, rating, scoring = BigBiSList, BigBiSList.ForeverGearRating, BigBiSList.ForeverScoring
addon.DetectPlayerSpec = function() return test.spec, {{displayName = test.spec}} end
H.useReferenceTalents(test.class, test.spec)
local trees, seen = {}, {}
for _, trait in pairs(BigBiSListData.character_scoring.traits) do
    if not seen[trait.tree_id] then trees[#trees + 1], seen[trait.tree_id] = trait.tree_id, true end
end
C_Traits.GetConfigInfo = function() return {treeIDs = trees} end
addon:InitUIEvents()
addon:SetContentMode("endgame")
addon:SetSelection(test.class, test.spec, "PR", "By Slot")
ui:GetFilters("By Slot").slots = {[test.slot] = true}
ui:GetFilters("By Slot").search = items[test.candidate][1]
ui:Open()
local function settle()
    H.settle()
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
end
settle()

local function currentContext()
    local owned = ui:GetOwnedSnapshot()
    local context = assert(rating:GetContext(test.class, test.spec, "PR", 60, owned))
    if name == "holy" then context = rating:ForPurpose(context, "sustained", false) end
    return context, owned
end

local function compare()
    local context, owned = currentContext()
    local candidate = assert(rating:GetTooltipItem(test.candidate, "item:" .. test.candidate))
    local result = assert(rating:CompareTooltipItem(context, candidate, true, nil, false,
        {physical = test.physical, slot = test.slot, skipPlacement = true, useContextBuild = true}))
    local swap = result.equipSwap or result.equippedComparison or result
    assert(swap.delta and swap.comparisonTrace, "the equipped comparison did not complete · "
        .. tostring(result.placement and result.placement.status))
    return swap, owned, context
end

local function apply(hand, enchant, seconds)
    temporary[hand] = enchant and {id = enchant, expires = H.now + (seconds or 300)}
    H.fireEvent("UNIT_INVENTORY_CHANGED", "player")
    settle()
end

local function expire(hand)
    H.now = temporary[hand].expires + .04
    settle()
    local result, owned = compare()
    assert(not owned.equippedSlots[hand == 0 and "MainHand" or "OffHand"].temporaryEnchant)
    return result
end

local function lines(result)
    return table.concat(rating:EffectComparisonLines(result) or {}, "\n")
end

local function visibleComparison()
    local pick
    for _, entry in ipairs(ui.renderModel.entries) do
        if entry.kind == "row" and entry.data.item_id == test.candidate and entry.data.published_pick then
            pick = entry.data
        end
    end
    assert(pick and ui:OpenSlotComparison(pick, "phase"), "the authored item lost its Compare entry")
    settle()
    local result
    for _, row in ipairs(ui.slotComparison.rows) do
        if row.item_id == test.candidate and row.published_pick then result = row; break end
    end
    assert(result and result.published_pick.id == pick.published_pick.id and result.stat_swap,
        "Compare lost the authored grade or gear verdict")
    ui:CloseSlotComparison()
    settle()
    return result.stat_swap
end

local function ratedOwned(context, gear)
    local _, _, loadout = rating:ReferenceLoadout(context, gear)
    local active = context.activeBuild
    return scoring.ScoreLoadout(loadout, rating:ReferenceWeights(context),
        active and active.profile.operations or {}, active and active.ranks or {},
        context.referenceScenario, context.raceId, context.level, true)
end

local function testLocalStats()
    local function weapon(object, temp, seconds)
        return scoring:ReferenceItem({id = 13964, key = "13964", name = "Witchblade", slot = "Main Hand"},
            object, nil, temp and {id = temp, seconds = seconds or 60})
    end
    local scenario = {fight_seconds = 60, offhand_dps_factor = .5}
    local stats = {dps = 30, weapon_speed = 2, weapon_min_damage = 50, weapon_max_damage = 70}
    local bare, stone = weapon(stats), weapon(stats, 1643)
    local weights = {dps = 1, ranged_dps = 1, spell_damage = 1}
    local function score(main, off)
        return scoring.ScoreLoadout({[16] = main, [17] = off}, weights, {}, {}, scenario, 1, 60, true)
    end
    close(score(stone, bare) - score(bare, bare), 4, "+8 per 2 seconds on the main hand")
    close(score(bare, stone) - score(bare, bare), 2, "+8 per 2 seconds times the off-hand factor")
    close(score(weapon(stats, 1643, 30), bare) - score(bare, bare), 2, "half a fight with a stone")
    scenario.form_attack_period = 1
    close(score(stone, bare), score(bare, bare), "the stone adds no weapon damage in a Feral form")
    scenario.form_attack_period = nil
    local oilStats = {spell_crit_rating = 14, dps = 30, weapon_speed = 2}
    local unoiled, oiled = weapon(oilStats), weapon(oilStats, 2628)
    scenario.crit_domain, weights = "spell", {crit_percent = 1, spell_power = 1}
    close(score(oiled, unoiled) - score(unoiled, unoiled), 37, "Brilliant Wizard Oil beside existing spell crit")
    close(score(oiled, oiled) - score(unoiled, unoiled), 74, "two exact active copies contribute independently")
    assert(stats.dps == 30 and stats.weapon_min_damage == 50 and stats.weapon_max_damage == 70
        and oilStats.spell_crit_percent == nil, "the scorer mutated shared item stats")
    local _, unknown, temporaryInLink = scoring:GetExactStats(13964, stats, "item:13964:2628")
    assert(unknown and not temporaryInLink, "an item link's permanent field cannot supply the active oil")
    scenario.effect_benchmark = {class = "Rogue", magic = 1, melee = 1}
    local frost = assert(scoring:TemporaryWeaponEnchantRule(26))
    local _, _, applied = score(weapon(stats, 26, 15), weapon(stats, 2627, 30))
    local coefficient = arg[3] == "71619" and 0 or .269
    close(applied[16][frost.label].damage_per_proc, 41.5 + coefficient * 24,
        "a shorter Frost Oil window applies the build coefficient to the full overlap")
    local _, _, partial = score(weapon(stats, 26, 30), weapon(stats, 2627, 15))
    close(partial[16][frost.label].damage_per_proc, 41.5 + coefficient * 12,
        "a longer Frost Oil window applies the build coefficient only during overlap")
end

if name == "fire" then testLocalStats() end
local baseline, _, zero = compare()
local baseScore = ratedOwned(zero, zero.equipmentFacts)
local brilliantDelta
if name == "fire" then
    apply(0, 2627)
    local wizard, owned, context = compare()
    assert(owned.equippedSlots.MainHand.temporaryEnchant.id == 2627)
    assert(wizard.delta < baseline.delta and lines(wizard):find("Wizard Oil: +24 spell damage and healing", 1, true))
    local ratingWithOil, _, _, _, breakdown = ratedOwned(context, context.equipmentFacts)
    local _, _, _, _, baseBreakdown = ratedOwned(zero, zero.equipmentFacts)
    assert(ratingWithOil > baseScore and (breakdown.spell_power or 0) > (baseBreakdown.spell_power or 0))
    apply(0, 2628)
    local brilliant, _, stronger = compare()
    brilliantDelta = brilliant.delta - baseline.delta
    assert(brilliant.delta < wizard.delta and lines(brilliant):find("+1% spell critical strike chance", 1, true))
    local _, _, _, _, critBreakdown = ratedOwned(stronger, stronger.equipmentFacts)
    assert((critBreakdown.crit_percent or critBreakdown.spell_crit_percent or 0) > (breakdown.crit_percent or breakdown.spell_crit_percent or 0))
    local displayed = visibleComparison()
    assert(displayed.delta and displayed.delta < baseline.delta, "Compare omitted the active Wizard Oil")
    local bareStats = assert(rating:GetExactBaseFacts(13964, "item:13964")).stats
    local permanent = assert(scoring:GetExactStats(13964, bareStats, "item:13964:2504"))
    close((permanent.spell_damage or 0) - (bareStats.spell_damage or 0), 30, "permanent spell damage")
    close((permanent.healing_power or 0) - (bareStats.healing_power or 0), 30, "permanent healing power")
    worn[16] = "item:13964:2504"
    H.fireEvent("PLAYER_EQUIPMENT_CHANGED", 16)
    settle()
    local _, _, permanentWithOil = compare()
    local both = ratedOwned(permanentWithOil, permanentWithOil.equipmentFacts)
    apply(0, nil)
    local permanentOnly, _, unbuffed = compare()
    close(both - ratedOwned(unbuffed, unbuffed.equipmentFacts),
        ratedOwned(stronger, stronger.equipmentFacts) - baseScore, "temporary oil beside permanent enchant")
    apply(0, 2627)
    local bothAgain = compare()
    close(bothAgain.delta - permanentOnly.delta, wizard.delta - baseline.delta, "no double counting on exact link")
    close(expire(0).delta, permanentOnly.delta, "expiration preserves the permanent enchant")
    print(("Fire Mage · bare %+.4f · Wizard %+.4f · Brilliant %+.4f"):format(baseline.delta, wizard.delta, brilliant.delta))
elseif name == "holy" then
    apply(0, 2629)
    local scarce, _, context = compare()
    local scarceScore, _, _, _, scarceStats = ratedOwned(context, context.equipmentFacts)
    assert(scarce.delta < baseline.delta and scarceScore > baseScore)
    assert((scarceStats.mp5 or 0) > 0 and lines(scarce):find("Brilliant Mana Oil: +15 Mana per 5 sec, +30 healing", 1, true))
    ui.tabButtons.Equipped:Click()
    settle()
    local previous = ui.gearFrame.ratingRequest.score.percent
    addon:SetEncounterAssumption("mana", "ample")
    settle()
    local request = ui.gearFrame.ratingRequest
    local live = rating:GetContext(test.class, test.spec, "PR", 60, ui:GetOwnedSnapshot())
    local fresh = rating:GetGearScore(live, addon:GetEquipmentSlotDefinitions())
    assert(request.context.effectEncounterKey == addon:GetEncounterSignature(), "My Gear retained the old encounter")
    assert(request.score.percent == fresh.percent and previous ~= fresh.percent, "My Gear retained the old Mana score")
    ui:SetTab("By Slot")
    settle()
    local ample = compare()
    assert(ample.delta > scarce.delta, "MP5 should count for less with ample Mana")
    assert(lines(ample):find("Mana is ample", 1, true))
    local displayed = visibleComparison()
    assert(displayed.delta, "the healer lost the best owned comparison")
    local ampleBaseline = expire(0)
    assert(ample.delta < ampleBaseline.delta, "ample Mana must preserve the active healing bonus")
    addon:SetEncounterAssumption("mana", "scarce")
    settle()
    close(compare().delta, baseline.delta, "Mana Oil expiry returns to the original scarce-Mana answer")
    print(("Holy Priest · bare %+.4f · scarce %+.4f · ample %+.4f"):format(baseline.delta, scarce.delta, ample.delta))
else
    apply(1, 1643)
    local sharpened, oiledOwned, sharpContext = compare()
    assert(baseline.delta > 0 and sharpened.delta < 0
        and lines(sharpened):find("Dense Sharpening Stone: +8 weapon damage", 1, true))
    assert(visibleComparison().delta < 0, "Compare used the unsharpened off-hand result")
    local sharpScore = ratedOwned(sharpContext, sharpContext.equipmentFacts)
    assert(sharpScore > baseScore and oiledOwned.equippedSlots.OffHand.temporaryEnchant.id == 1643)
    contents[1] = worn[17]
    H.fireEvent("BAG_UPDATE_DELAYED")
    settle()
    local duplicate = currentContext()
    local duplicateCopy = assert(duplicate.storageCopies["0:1"])
    assert(duplicateCopy.item_link == worn[17] and not duplicateCopy.entry.temporaryEnchant,
        "the unenchanted carried copy inherited the active stone")
    contents[1] = nil
    H.fireEvent("BAG_UPDATE_DELAYED")
    settle()
    local sword = worn[17]
    worn[17], temporary[1] = "item:19100", nil
    H.fireEvent("PLAYER_EQUIPMENT_CHANGED", 17)
    settle()
    local _, currentOwned = currentContext()
    assert(not currentOwned.equippedSlots.OffHand.temporaryEnchant, "the replacement acquired the old stone")
    worn[17], temporary[1] = sword, {id = 1643, expires = H.now + 300}
    H.fireEvent("PLAYER_EQUIPMENT_CHANGED", 17)
    settle()
    close(compare().delta, sharpened.delta, "re-equipping the same sharpened copy restores the comparison")
    apply(1, 1703)
    local bluntOnSword, wrong = compare()
    assert(wrong.equippedSlots.OffHand.temporaryEnchant.unreadable and bluntOnSword.conditional)
    close(bluntOnSword.delta, baseline.delta, "the sword rejects Weightstone credit")
    apply(1, nil)
    apply(0, 1643)
    local sharpOnMace, otherWrong, invalidMain = compare()
    assert(otherWrong.equippedSlots.MainHand.temporaryEnchant.unreadable and sharpOnMace.conditional)
    close(ratedOwned(invalidMain, invalidMain.equipmentFacts), baseScore, "the mace rejects Sharpening Stone credit")
    apply(0, 1703)
    local weighted, valid, weightContext = compare()
    assert(valid.equippedSlots.MainHand.temporaryEnchant.id == 1703)
    close(weighted.delta, baseline.delta, "the unchanged weighted main hand cannot improve an off-hand swap")
    assert(ratedOwned(weightContext, weightContext.equipmentFacts) > baseScore)
    assert(lines(weighted):find("Dense Weightstone: +8 weapon damage", 1, true))
    apply(0, nil)
    apply(1, 1643, 42)
    local expiring = compare()
    assert(expiring.delta > sharpened.delta and expiring.delta < baseline.delta)
    close(expire(1).delta, baseline.delta, "Dense Sharpening Stone expiry")
    print(("Combat Rogue · bare %+.4f · sharpened off hand %+.4f · retained weighted main hand %+.4f")
        :format(baseline.delta, sharpened.delta, weighted.delta))
end

if native then
    contents[1] = "item:" .. test.candidate
    H.fireEvent("BAG_UPDATE_DELAYED")
    settle()
    local storageItem = {itemID = test.candidate, itemLink = contents[1]}
    native:Configure(function(bag, slot) if bag == 0 and slot == 1 then return storageItem end end,
        function(link) return items[id(link)][1] end, GetInventoryItemLink)
    H.modifiers.alt = true
    addon:RefreshTooltipPlayerContext()
    local function tooltipPoints()
        GameTooltip:SetOwner(UIParent, "ANCHOR_RIGHT")
        GameTooltip:SetBagItem(0, 1)
        settle()
        assert(GameTooltip:GetPrimaryTooltipInfo().getterName == "GetBagItem")
        assert(GameTooltip.__bigBisListState.itemId == test.candidate)
        local text = H.tooltipText(GameTooltip)
        assert(text:find("vs Best owned", 1, true) and text:find("Witchblade", 1, true), text)
        GameTooltip:Hide()
        return assert(tonumber(text:match("Fire\n.-([%+%-][%d.]+) points")), text)
    end
    local bareTooltip = tooltipPoints()
    apply(0, 2628)
    local oiledTooltip = tooltipPoints()
    assert(math.abs(oiledTooltip - bareTooltip - brilliantDelta) < .16,
        ("Native Fire tooltip · permanent only %+.1f · with oil %+.1f"):format(bareTooltip, oiledTooltip))
    print(("Native Fire tooltip · permanent only %+.1f · with oil %+.1f"):format(bareTooltip, oiledTooltip))
end
