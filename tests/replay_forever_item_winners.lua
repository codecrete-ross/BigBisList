local fixture, output, mode = dofile(arg[1]), assert(io.open(arg[2], "w")), arg[3]
local H = dofile("tests/lua_ui_harness.lua")
local current = {class = "Warlock", spec = "Demonology", race = "Orc", race_id = 2, faction = "Horde", level = 60}
local gear, bags, ranks = {}, {}, {}
local positions = {
    [1]="Head", [2]="Neck", [3]="Shoulder", [5]="Chest", [6]="Waist", [7]="Legs", [8]="Feet", [9]="Wrist",
    [10]="Hands", [11]="Finger0", [12]="Finger1", [13]="Trinket0", [14]="Trinket1",
    [15]="Back", [16]="MainHand", [17]="OffHand", [18]="Ranged",
}
local function itemId(link) return tonumber(link:match("item:(%d+)")) end
UnitLevel = function() return current.level end
UnitClass = function() return current.class, current.class:upper() end
UnitClassBase = function() return current.class:upper() end
UnitRace = function() return current.race, current.race, current.race_id end
UnitFactionGroup = function() return current.faction end
UnitGUID = function() return "Player-Winner-Replay" end
GetBuildInfo = function() return "1.60.1", current.client_build or fixture.client_build, nil, 16001 end
GetInventoryItemID = function(_, slot) return gear[slot] and itemId(gear[slot]) end
GetInventoryItemLink = function(_, slot) return gear[slot] end
GetInventorySlotInfo = function(name)
    name = name:gsub("Slot$", "")
    for id, key in pairs(positions) do if key == name then return id end end
end
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and #bags or 0 end,
    GetContainerItemID = function(bag, slot) return bag == 0 and bags[slot] and itemId(bags[slot]) end,
    GetContainerItemLink = function(bag, slot) return bag == 0 and bags[slot] end,
    GetContainerItemInfo = function(bag, slot)
        local link = bag == 0 and bags[slot]
        return link and {itemID = itemId(link), hyperlink = link, stackCount = 1}
    end,
}
local ui = H.loadForeverPackage(os.getenv("BBL_FOREVER_RUNTIME_ROOT") or ".")
if fixture.require_packed_guide then
    assert(BigBiSListData.guide_index, "the candidate's packed Guide did not load")
end
local addon = BigBiSList
local rating, scoring, widgets = addon.ForeverGearRating, addon.ForeverScoring, addon.Widgets
addon.DetectPlayerSpec = function() return current.spec, {{displayName=current.spec}} end
addon:EnsureDatabase()
addon:InitTooltip()
local data = BigBiSListData.character_scoring
local entries, definitions, trees = {}, {}, {}
for entry, trait in pairs(data.traits) do
    entry = tonumber(entry)
    entries[trait.node_id], definitions[trait.definition_id] = entry, trait.spell_id
    trees[trait.tree_id] = true
end
local treeIds = {}
for tree in pairs(trees) do treeIds[#treeIds + 1] = tree end
C_ClassTalents = {GetActiveConfigID = function() return 1 end}
C_Traits = {
    GetConfigInfo = function() return {treeIDs=treeIds} end,
    GetNodeInfo = function(_, id)
        local entry = entries[id]
        local rank = ranks[entry] or 0
        return {entryIDs={entry}, activeEntry=rank > 0 and {entryID=entry, rank=rank} or nil}
    end,
    GetDefinitionInfo = function(id) return {spellID=definitions[id]} end,
}
local replayClassTalents, replayTraits = C_ClassTalents, C_Traits
local rankBuild = {
    ["fire-imp"] = {[130655]=1, [130638]=3},
    ["shadow-bolt"] = {[130655]=1, [130619]=5},
    unknown = {[130655]=1},
}
local function warlock(build)
    current = {class="Warlock", spec="Demonology", race="Orc", race_id=2, faction="Horde", level=60}
    ranks = rankBuild[build]
end

local function atPreRaidReference(class, spec, race, raceId, faction)
    current = {class=class, spec=spec, race=race, race_id=raceId, faction=faction, level=60}
    ranks = {}
    local preset = assert(scoring:GetPreset(class, spec, "pre_raid"))
    for entry, rank in pairs(preset.reference_ranks or {}) do ranks[tonumber(entry)] = rank end
end

local function log(...)
    local fields = {...}
    for i, value in ipairs(fields) do fields[i] = tostring(value):gsub("[\r\n\t]+", " ") end
    output:write(table.concat(fields, "\t") .. "\n")
end

local function exact(baseline, candidate, position, others, storage, bank)
    gear, bags = {}, storage or {}
    for key, value in pairs(others or {}) do gear[tonumber(key)] = value end
    gear[position] = baseline
    scoring:Invalidate()
    local owned = {equippedSlots={}, gearCopies={}}
    for key, item in pairs(gear) do
        local id = itemId(item)
        owned[id] = (owned[id] or 0) + 1
        owned.equippedSlots[positions[key]] = {item_id=id, item_link=item}
    end
    for index, item in ipairs(bags) do
        local id = itemId(item)
        owned[id] = (owned[id] or 0) + 1
        owned.gearCopies[index] = {item_id=id, item_link=item, sourceId="0:" .. index, state="bag"}
    end
    for index, item in ipairs(bank or {}) do
        local id = itemId(item)
        owned[id] = (owned[id] or 0) + 1
        owned.gearCopies[#owned.gearCopies + 1] = {item_id=id, item_link=item, sourceId="6:" .. index, state="bank"}
    end
    local context = assert(rating:GetContext(current.class, current.spec, current.level == 60 and "PR" or "LEVELING",
        current.level, owned), "missing gear context")
    return context, assert(rating:GetTooltipItem(itemId(candidate), candidate), "missing exact candidate " .. candidate)
end

local function wornSwap(context, candidate, position, slot)
    return assert(rating:CompareTooltipItem(context, candidate, true, nil, true,
        {live=true, physical=positions[position], slot=slot, skipPlacement=true, breakdown=true}))
end

local function reopenComparison(context)
    rating.savedResults, rating.contexts = nil, {}
    return assert(rating:GetContext(context.class, context.spec, context.phase, context.level, context.owned))
end

local function comparisonMisses()
    local count = 0
    for key, value in pairs(addon.UI:GetPerformanceStats()) do
        if key:match("^comparisonMiss_") then count = count + value end
    end
    return count
end

local function visible(result, key)
    local rows, qualification, primary = widgets:PurposeRows(result, nil, nil, true)
    for _, row in ipairs(rows) do if row.id == key then return row, qualification, rows end end
    if not key then return primary, qualification, rows end
    error("missing visible purpose " .. key)
end

local function checkGuidePresentation(case, build, candidate, result, rows)
    if case.badge then
        assert(result.activeGuideBuild == build and #rows == 2, "both named verdicts must show for an identified build")
        assert(rows[1].id == "fire-imp" and rows[2].id == "shadow-bolt", "wrong named verdicts")
        local published = assert(rating:GetPublishedSituations("Warlock", "Demonology", "PR", itemId(candidate), candidate, result))
        assert(published.cue == "build", "reversal lost its build cue")
        local claim = published.recommendation
        if claim and claim.guide_rank then
            local scoped = assert(rating:GetPublishedSituations("Warlock", "Demonology", "PR",
                itemId(candidate), candidate, result, claim, claim.slot))
            assert(scoped.recommendation == claim and #scoped.rows == #(claim.situations or {}),
                "personal build comparison changed the author's item conditions")
            for index, situation in ipairs(claim.situations or {}) do
                assert(scoped.rows[index].id == situation, "the selected recommendation lost an authored situation")
            end
        end
        local expanded = widgets:TooltipPresentation()
        widgets:AddPurposeRows(expanded, result, nil, true)
        local text = {}
        for _, line in ipairs(expanded.lines) do text[#text + 1] = line.values[1] end
        text = table.concat(text, "\n")
        assert(text:find("Searing Pain", 1, true) and text:find("Shadow Bolt and the Sayaad", 1, true),
            "Alt lost the deciding conditions")
    else
        assert(#rows == 1 and not result.buildOutcomes, "both published builds agree on this item")
    end
end

local function guideCase(case, matched)
    for build in pairs(case.expected) do
        local outfit = matched and fixture.outfits[case.profile][build]
        local suffix = outfit and assert(outfit[tostring(case.position)]):match("^item:%d+(.*)$") or ""
        for direction = 1, 2 do
            warlock(build)
            local baseline, candidate = "item:" .. case.items[direction] .. suffix, "item:" .. case.items[3 - direction] .. suffix
            local context, offer = exact(baseline, candidate, case.position, outfit)
            local cold
            for _, stage in ipairs({"cold", "cached"}) do
                local before, misses = addon.UI:GetPerformanceStats().comparisonRestored or 0, comparisonMisses()
                if stage == "cached" then
                    context = reopenComparison(context)
                end
                local ok, result = pcall(wornSwap, context, offer, case.position, case.slot)
                assert(ok, result)
                if stage == "cached" then
                    assert((addon.UI:GetPerformanceStats().comparisonRestored or 0) > before
                        and comparisonMisses() == misses, "the packaged replay repeated a saved comparison")
                end
                assert(result.delta, "the exact guide swap lacks a score")
                local row, qualification, rows = visible(result, result.buildOutcomes and build)
                log(matched and "guide-outfit" or "guide", case.id, build, baseline, candidate, string.format("%.8f", result.delta),
                    row.verdict, stage, qualification or "")
                if mode ~= "broken-shadow" then
                    local shown, issue = pcall(checkGuidePresentation, case, build, candidate, result, rows)
                    if not shown then
                        log("error", case.id .. "/" .. build .. "/" .. candidate, build, baseline, candidate, 0, "", stage, issue)
                    end
                end
                if stage == "cold" then
                    cold = {delta=result.delta, verdict=row.verdict, active=result.activeGuideBuild}
                else
                    assert(result.delta == cold.delta and row.verdict == cold.verdict and result.activeGuideBuild == cold.active,
                        "the saved comparison changed the active build verdict")
                end
            end
        end
    end
end

local function qualificationCase(case)
    current = {class=case.profile:match("^(.-)/"), spec=case.profile:match("/(.+)$"), level=case.level,
        race=case.race, race_id=case.race_id, faction=case.faction, client_build=fixture.client_build}
    ranks = {}
    local context, offer = exact(case.items[1], case.items[2], case.position)
    local result = wornSwap(context, offer, case.position, case.slot)
    if case.profile == "Druid/Balance" then
        assert(result.buildUnavailable == "build" and result.conditional, "Balance needs a qualified 71139 fallback")
        -- The reference projections can still be checked on the last client
        -- with verified Balance talent facts.
        current.client_build = "71037"
        context, offer = exact(case.items[1], case.items[2], case.position)
        result = wornSwap(context, offer, case.position, case.slot)
    end
    for _, purpose in ipairs(case.purposes) do
        local row, reason
        if purpose == "solo" then
            local projections = rating:GetAdvisoryComparisons(context, offer,
                {live=true, worn=true, physical=positions[case.position], slot=case.slot})
            assert(projections[1].id == "solo")
            row, reason = visible(projections[1].result)
        else
            row, reason = visible(result, purpose)
        end
        local decision = row.result
        local qualified = not decision.buildUnavailable and row.uncertain
            and row.verdict:find("^Possible")
        log("qualification", case.id, purpose, case.items[1], case.items[2], decision.delta or 0,
            qualified and "qualified" or row.verdict, "cold", current.client_build .. " " .. (reason or ""))
    end
end

local function schoolPresentation(case, result, row, candidate)
    local decision = row.result
    local sign = itemId(candidate) == case.items[2] and 1 or -1
    local evidence = assert(rating:GetSwapExplanation(decision), "missing school swap explanation")
    local schoolPoints = evidence.points[case.school] or 0
    if case.purpose == "survival" then
        assert(schoolPoints == 0 and evidence.raw.armor == sign * 65 and evidence.raw.stamina == sign * 2,
            "Survivability must isolate the armor and Stamina difference")
    else
        local generic = case.school == "holy_damage" and "spell_power" or "nature_damage"
        assert(schoolPoints * sign > 0 and evidence.points[generic] * sign < 0,
            "the school swap lost its opposing damage contributions")
        if case.school == "holy_damage" then
            assert(evidence.raw.holy_damage == sign * 17 and evidence.raw.spell_power == -sign * 14
                and evidence.raw.intellect == -sign * 11, "the exact helm stats changed")
        end
    end
    for _, expanded in ipairs({false, true}) do
        local tooltip = widgets:TooltipPresentation()
        widgets:AddPurposeRows(tooltip, result, nil, expanded)
        local lines = {}
        for _, line in ipairs(tooltip.lines) do lines[#lines + 1] = line.values[1] end
        local text = table.concat(lines, "\n")
        assert(text:find(row.purpose .. " " .. row.verdict:lower(), 1, true), "tooltip lost the school verdict")
        if expanded and case.school == "holy_damage" and case.purpose ~= "survival" then
            assert(text:find("Holy Damage", 1, true) and text:find("Spell Power", 1, true)
                and text:find("Intellect", 1, true), "Alt lost the deciding helm tradeoff")
        end
    end
end

local function schoolCase(case)
    local class, spec = case.profile:match("^([^/]+)/(.+)$")
    local race, raceId = class == "Druid" and "Night Elf" or "Human", class == "Druid" and 4 or 1
    for build in pairs(case.expected) do
        for direction = 1, 2 do
            atPreRaidReference(class, spec, race, raceId, "Alliance")
            current.level = case.level
            local live = build == "active"
            C_ClassTalents, C_Traits = live and replayClassTalents or nil, live and replayTraits or nil
            if not live then ranks = {} end
            local baseline, candidate = "item:" .. case.items[direction], "item:" .. case.items[3 - direction]
            local context, offer = exact(baseline, candidate, case.position)
            assert(GetInventoryItemLink("player", case.position) == baseline, "the active build needs the real worn slot")
            local scope = {live=live, physical=positions[case.position], slot=case.slot, skipPlacement=true, breakdown=true}
            for _, comparison in ipairs({"worn", "owned"}) do
                local useWorn = comparison == "worn"
                local function compare()
                    return rating:CompareTooltipItem(context, offer, useWorn, nil, true, scope)
                end
                local cold
                for _, stage in ipairs({"cold", "cached"}) do
                    local before, misses = addon.UI:GetPerformanceStats().comparisonRestored or 0, comparisonMisses()
                    if stage == "cached" and fixture.require_packed_guide then
                        context = reopenComparison(context)
                    end
                    local ok, result = pcall(compare)
                    assert(ok, result)
                    local row, qualification = visible(result, case.purpose)
                    local decision = row.result
                    local delta = assert(decision.delta, "school comparison lacks a numeric score")
                    log("school-" .. comparison, case.id, build, baseline, candidate, string.format("%.8f", delta),
                        row.verdict, stage, qualification or "")
                    if mode == "normal" then
                        local shown, issue = pcall(schoolPresentation, case, result, row, candidate)
                        if not shown then log("error", case.id .. "/" .. build, "", baseline, candidate, 0, "", stage, issue) end
                    end
                    if stage == "cached" then
                        assert(cold.delta == delta and cold.verdict == row.verdict,
                            "the saved school comparison changed its visible verdict")
                        if fixture.require_packed_guide then
                            assert((addon.UI:GetPerformanceStats().comparisonRestored or 0) > before
                                and comparisonMisses() == misses, "school comparison repeated a saved result")
                        end
                    else
                        cold = {delta=delta, verdict=row.verdict}
                        if live then assert(decision.basis == "active", "the modeled talent setup was not used") end
                    end
                end
            end
        end
    end
end

local function useHelmTooltips()
    local helms = {
        [18718]={name="Grand Crusader's Helm", level=58, armor=534, stats={
            ITEM_MOD_HOLY_DAMAGE_DONE_SHORT=17, ITEM_MOD_STRENGTH_SHORT=16, ITEM_MOD_STAMINA_SHORT=16,
            ITEM_MOD_SPIRIT_SHORT=10, RESISTANCE5_NAME=10},
            text="Equip: Increases damage done by Holy spells and effects by up to 17."},
        [22223]={name="Foreman's Head Protector", level=50, armor=469, stats={
            ITEM_MOD_SPELL_POWER_SHORT=14, ITEM_MOD_INTELLECT_SHORT=11, ITEM_MOD_STRENGTH_SHORT=15,
            ITEM_MOD_STAMINA_SHORT=14}, text="Equip: Increases damage and healing done by magical spells and effects by up to 14."},
    }
    local item, tooltip = C_Item, C_TooltipInfo
    C_Item = {
        GetItemInfo=function(link)
            local helm = helms[tonumber(link) or itemId(link)]
            if helm then return helm.name, link, 3, 0, helm.level end
            if item and item.GetItemInfo then return item.GetItemInfo(link) end
        end,
        GetItemInfoInstant=function(link)
            local id = tonumber(link) or itemId(link)
            if helms[id] then return id, "Armor", "Plate", "INVTYPE_HEAD", 0, 4, 4 end
            if item and item.GetItemInfoInstant then return item.GetItemInfoInstant(link) end
        end,
        GetItemStats=function(link)
            local helm = helms[tonumber(link) or itemId(link)]
            if helm then return helm.stats end
            if item and item.GetItemStats then return item.GetItemStats(link) end
        end,
        IsItemDataCachedByID=function(id)
            if helms[id] then return true end
            if item and item.IsItemDataCachedByID then return item.IsItemDataCachedByID(id) end
        end,
    }
    C_TooltipInfo = {GetHyperlink=function(link)
        local helm = helms[tonumber(link) or itemId(link)]
        if helm then return {lines={{leftText=helm.armor .. " Armor"}, {leftText=helm.text}}} end
        if tooltip and tooltip.GetHyperlink then return tooltip.GetHyperlink(link) end
    end}
    for id, helm in pairs(helms) do
        local link = "item:" .. id
        local facts = assert(rating:ReadNative(id, tostring(id), link))
        local stat = id == 18718 and "holy_damage" or "spell_power"
        assert(facts.stats.armor == helm.armor and facts.stats[stat] == (id == 18718 and 17 or 14),
            "the client API and tooltip must agree without duplicating a spell stat")
        local candidate = assert(rating:GetTooltipItem(id, link))
        assert(candidate.facts.stats.armor == helm.armor, "the catalog lost the verified helm armor")
    end
    return function() C_Item, C_TooltipInfo = item, tooltip end
end

local function schoolMechanics()
    local function contextFor(class, spec, level, purpose)
        local context = assert(rating:GetGuideContext(class, spec, level == 60 and "PR" or "LEVELING", level,
            "Human", "Alliance"))
        for _, selected in ipairs(rating:GetPurposeContexts(context)) do
            if selected.purpose.id == purpose then return selected end
        end
        error("missing purpose " .. purpose)
    end
    local function points(context, stat, roster, active, twoHand)
        local worn = twoHand and {[16]={stats={weapon_speed=3.6}, slot="Two Hand"}} or {}
        local baseline = scoring.ScoreLoadout(worn, context.weights, roster, active, context.referenceScenario, 1, context.level)
        worn[1] = {stats={[stat]=1}}
        return scoring.ScoreLoadout(worn, context.weights, roster, active, context.referenceScenario, 1, context.level) - baseline
    end
    local function check(actual, expected)
        assert(math.abs(actual - expected) < .000001, "school contribution expected " .. expected .. ", got " .. actual)
    end
    local context = contextFor("Paladin", "Retribution", 59, "damage")
    local profile = data.profiles["Paladin/Retribution"]
    local active = {[130426]=3}
    check(points(context, "holy_damage", profile.operations, active, true), .65 * 1.06)
    check(points(context, "spell_damage", profile.operations, active, true), .65 * 1.06)
    check(points(context, "spell_power", profile.operations, active, true), .65 * 1.06)
    check(points(context, "healing_power", profile.operations, active, true), 0)
    check(points(context, "fire_damage", profile.operations, active, true), 0)

    local elemental = assert(rating:GetGuideContext("Shaman", "Elemental", "LEVELING", 59, "Orc", "Horde"))
    for _, selected in ipairs(rating:GetPurposeContexts(elemental)) do
        if selected.purpose.id == "damage" then elemental = selected; break end
    end
    profile, active = data.profiles["Shaman/Elemental"], {[129432]=5}
    check(points(elemental, "fire_damage", profile.operations, active), .25)
    check(points(elemental, "nature_damage", profile.operations, active), .75 * 1.05)
    check(points(elemental, "spell_damage", profile.operations, active), .25 + .75 * 1.05)

    context = contextFor("Paladin", "Holy", 59, "throughput")
    check(points(context, "holy_damage", {}, {}), 0)
    assert(points(context, "spell_power", {}, {}) > 0, "healing must still use Spell Power")
    log("mechanic", "matching-school-talent", "modeled", "item:22223", "item:18718", 0, "verified", "cold",
        "Two-hand Holy, Elemental Nature and Healing channels")

    if fixture.require_packed_guide then
        local revision = scoring.adviceModelRevision
        scoring.adviceModelRevision, rating.savedResults = 2, nil
        local prior = assert(rating:PrepareBadgeCache())
        rating:SaveBadge("badge/prior", "old-score", false)
        assert(rating:ReadBadge("badge/prior", "old-score") == false, "legacy saved-result fixture was not seeded")
        scoring.adviceModelRevision, rating.savedResults = revision, nil
        local fresh = assert(rating:PrepareBadgeCache())
        assert(fresh.root ~= prior.root and rating:ReadBadge("badge/prior", "old-score") == nil,
            "old saved school scores survived the model change")
    end
    log("mechanic", "school-score-generation", "reference", "", "", 0, "verified", "cached", "previous model revision expires")
end

local function schoolItemFacts()
    local item, tooltip = C_Item, C_TooltipInfo
    local native, school
    C_Item = {
        GetItemInfo=function(link) return "School stat fixture", link, 3, 0, 1 end,
        GetItemInfoInstant=function(link) return itemId(link), "Armor", "Cloth", "INVTYPE_HEAD", 0, 4, 1 end,
        GetItemStats=function() return native end,
    }
    C_TooltipInfo = {GetHyperlink=function()
        return {lines={{leftText="1 Armor"}, {leftText="Equip: Increases damage done by " .. school .. " spells and effects by up to 11."},
            {leftText="Use: Temporarily increase spell damage by 30."}}}
    end}
    for index, name in ipairs({"Arcane", "Fire", "Frost", "Holy", "Nature", "Shadow"}) do
        school = name
        local canonical = name:lower() .. "_damage"
        for source = 1, 2 do
            native = source == 1 and {["ITEM_MOD_" .. name:upper() .. "_DAMAGE_DONE_SHORT"]=11} or {}
            local id = 950000 + index * 2 + source
            local facts = assert(rating:ReadNative(id, tostring(id), "item:" .. id))
            assert(facts.stats[canonical] == 11 and not facts.stats.spell_power and not facts.stats.spell_damage
                and #facts.effects > 0, "item parsing lost or duplicated " .. name)
        end
    end
    C_Item, C_TooltipInfo = item, tooltip
    log("mechanic", "school-item-paths", "native/tooltip", "", "", 0, "verified", "cold", "all six schools and the unscored use effect")
end

local function schoolOwnedBaseline()
    local restore = useHelmTooltips()
    atPreRaidReference("Paladin", "Retribution", "Human", 1, "Alliance")
    current.level = 59
    local worn, bag = "item:18718", "item:22223"
    local context, offer = exact(worn, bag, 1, nil, {bag})
    local scope = {live=true, physical="Head", slot="Head", skipPlacement=true}
    local equipped = visible(rating:CompareTooltipItem(context, offer, true, nil, true, scope), "damage").result
    local bestOwned = visible(rating:CompareTooltipItem(context, offer, false, nil, true, scope), "damage").result
    restore()
    assert(equipped.basis == "active" and equipped.delta > 0, "one owned helm really is better than the worn helm")
    assert(bestOwned.basis == "active" and bestOwned.delta and math.abs(bestOwned.delta) < .000001,
        "another copy was compared to the worn helm instead of the higher-scoring owned helm")
    log("mechanic", "school-best-owned-baseline", "active", worn, bag, bestOwned.delta, "verified", "cold",
        "the extra Foreman's copy ties the bag copy and beats the worn helm")
end

local function holyOnlyRotation()
    local case = fixture.school_rotation_case
    for direction = 1, 2 do
        atPreRaidReference("Paladin", "Retribution", "Human", 1, "Alliance")
        ranks = {}
        local baseline, candidate = "item:" .. case.items[direction], "item:" .. case.items[3 - direction]
        local context, offer = exact(baseline, candidate, 15)
        local scope = {live=false, physical="Back", slot="Back", skipPlacement=true, breakdown=true}
        for _, comparison in ipairs({"worn", "owned"}) do
            local result = rating:CompareTooltipItem(context, offer, comparison == "worn", nil, true, scope)
            local row = visible(result, "damage")
            local decision = row.result
            assert(decision.delta * (direction == 1 and -1 or 1) > 0
                and decision.attackUncertainty == "Spell damage value varies with rotation" and row.uncertain,
                "the Holy-only swap did not test both rotations against " .. comparison)
            assert(row.verdict == "Possible upgrade", "the uncertain school swap lost its upgrade cue")
            log("mechanic", case.id, comparison, baseline, candidate, decision.delta, row.verdict, "cold", case.evidence)
        end
    end
end

local function mechanics()
    warlock("unknown")
    local agreementContext, agreementOffer = exact("item:18727", "item:22267", 1)
    local agreement = wornSwap(agreementContext, agreementOffer, 1, "Head")
    local _, _, agreementRows = visible(agreement)
    assert(agreement.namedBuildsCompared and #agreementRows == 1 and not agreement.buildCue,
        "an unknown build must not get a situation cue when both builds agree")

    warlock("fire-imp")
    local context, offer = exact("item:18408", "item:18408", 10)
    local tied = wornSwap(context, offer, 10, "Hands")
    assert(math.abs(tied.delta) < .000001 and visible(tied).verdict == "Similar", "exact same-texture copies must tie")
    log("mechanic", "exact-copy-tie", "fire-imp", "item:18408", "item:18408", tied.delta, "Similar", "cold", "")

    ranks = {[130655]=5, [130638]=3}
    local capped = {
        [2]="item:22403", [3]="item:14633", [5]="item:19682", [7]="item:19683", [8]="item:19684",
        [9]="item:14629", [10]="item:22077", [11]="item:22339", [12]="item:272406", [15]="item:272411", [16]="item:280082",
    }
    context, offer = exact("item:18727", "item:19999", 1, capped)
    local cap = wornSwap(context, offer, 1, "Head")
    assert(math.abs(cap.contributions.hit_percent - 10) < .00001, "only one of the two additional Hit points can count")
    log("mechanic", "cross-spell-hit-cap", "fire-imp", "item:18727", "item:19999", cap.delta, visible(cap).verdict,
        "cold", "+2% Hit, 1% credited at the 17% cap")

    warlock("fire-imp")
    context, offer = exact("item:18497", "item:14629", 9, {[3]="item:14633"})
    local set = wornSwap(context, offer, 9, "Wrist")
    assert(math.abs(set.contributions.hit_percent - 5) < .00001, "the second Necropile piece should add 0.5% Hit")
    log("mechanic", "necropile-set-threshold", "fire-imp", "item:18497", "item:14629", set.delta, visible(set).verdict,
        "cold", "Necropile Raiment 2-piece bonus")

    context, offer = exact("item:11962", "item:14629", 9, {[3]="item:14139"}, {"item:14633"})
    local fitted = rating:CompareTooltipItem(context, offer, false, nil, true, {live=true, skipPlacement=true})
    local single = wornSwap(context, offer, 9, "Wrist")
    assert(fitted.delta > 0 and single.delta < 0 and fitted.comparisonTrace.before.Shoulder.facts.id == 14139
        and fitted.comparisonTrace.after.Shoulder.facts.id == 14633, "the owned setup must fit both linked set slots")
    log("mechanic", "necropile-owned-setup", "fire-imp", "item:11962", "item:14629", fitted.delta,
        visible(fitted).verdict, "cold", "Switches Mooncloth Shoulders to Necropile Mantle. Worn delta " .. single.delta)

    local pair = {[17]="item:18316"}
    context, offer = exact("item:13964", "item:280082", 16, pair)
    local staff = wornSwap(context, offer, 16, "Two Hand")
    assert(staff.delta < 0 and staff.replacements[2].key == "18316" and not staff.comparisonTrace.after.OffHand,
        "an unenchanted staff must replace and trail the two-piece setup")
    context, offer = exact("item:13964", "item:280082:8211", 16, pair)
    local enchanted = wornSwap(context, offer, 16, "Two Hand")
    assert(enchanted.delta > 0 and math.abs(enchanted.delta - staff.delta - 55) < .00001,
        "the weapon enchant should reverse the legal swap")
    log("mechanic", "enchanted-two-hand-reversal", "fire-imp", "item:13964", "item:280082:8211", enchanted.delta,
        visible(enchanted).verdict, "cold", "Witchblade with Obsidian Bauble displaced. Unenchanted delta " .. staff.delta)

    local choices = {["fire-imp"]="18408", ["shadow-bolt"]="18407"}
    for build, expected in pairs(choices) do
        warlock(build)
        context, offer = exact("item:13253", "item:22077", 10, {}, {"item:18407", "item:18408"})
        local result = rating:CompareTooltipItem(context, offer, false, nil, true, {live=true, skipPlacement=true})
        assert(result.comparisonTrace.before.Hands.facts.key == expected, "the build chose the other build's owned gloves")
        local worn = wornSwap(context, offer, 10, "Hands")
        assert(worn.comparisonTrace.before.Hands.facts.key == "13253", "the worn comparison lost the equipped gloves")
        log("mechanic", "separate-owned-baselines", build, "item:" .. expected, "item:22077", result.delta,
            visible(result).verdict, "cold", "Worn comparison uses Hands of Power")
    end

    atPreRaidReference("Paladin", "Retribution", "Human", 1, "Alliance")
    local bloodlust, silken, gracious = "item:14801", "item:4326", "item:18743"
    local function compareCapes(storage)
        local capeContext, capeOffer = exact(bloodlust, gracious, 15, nil, storage)
        return rating:CompareTooltipItem(capeContext, capeOffer, false, nil, true, {live=true, skipPlacement=true})
    end
    local singleOwner, twoChoices = compareCapes(), compareCapes({silken})
    assert(singleOwner.delta < 0 and singleOwner.alternativeGain, "the high spell-power rotation must favor Gracious over Bloodlust")
    assert(twoChoices.delta < 0 and not twoChoices.alternativeGain,
        "the high spell-power rotation already owns Long Silken Cloak")
    log("mechanic", "owned-rotation-baselines", "reference", bloodlust, gracious, twoChoices.delta,
        visible(twoChoices).verdict, "cold", "Long Silken Cloak wins on the higher spell-power rotation")

    atPreRaidReference("Hunter", "Survival", "Human", 1, "Alliance")
    context, offer = exact("item:2278", "item:13358", 3)
    local agility = visible(wornSwap(context, offer, 3, "Shoulder"), "damage").result
    assert(math.abs(agility.contributions.melee_attack_power - 12 * .357) < .00001,
        "12 Agility must credit 12 melee attack power at the melee-only rate")
    assert(math.abs(agility.contributions.ranged_attack_power - 24 * .632765) < .00001,
        "12 Agility must credit 24 ranged attack power at the ranged-only rate")
    log("mechanic", "survival-agility-ap", "reference", "item:2278", "item:13358", agility.delta, visible(agility).verdict,
        "cold", "12 Agility contributes one melee and two ranged attack power per point")

    warlock("fire-imp")
    context, offer = exact("item:22339", "item:19147", 11, {[12]="item:272406"})
    context.inScope[19147] = false
    local personal = rating:CompareTooltipItem(context, offer, false, nil, true, {live=true})
    assert(personal.placement.status == "out_of_scope" and personal.delta and personal.delta ~= 0,
        "a legal raid ring still needs its personal comparison outside the Pre-Raid Guide")
    log("mechanic", "personal-outside-guide", "fire-imp", "item:22339", "item:19147", personal.delta,
        visible(personal).verdict, "cold", "Exercise the Ring of Spell Power with a phase exclusion in the Guide")
end

local function ownedRingTooltip()
    atPreRaidReference("Paladin", "Protection", "Human", 1, "Alliance")
    local link = "item:22334"
    local context, candidate = exact("item:11669", link, 12, {[11]="item:274642"},
        {"item:20505", "item:12548"}, {link})
    local held = assert(context.storageCopies["6:1"])
    local result = assert(rating:GetHeldComparison(context, held))
    local threat = visible(result, "threat")
    local survival = visible(result, "survival")
    local margin = assert(threat.result.ownedAlternative, "Best owned needs a withheld-copy comparison")
    assert(not rating:IsWorseThanOwned({ownedComparison = result}, {purposes = {threat = true, survival = true}}),
        "The Band must remain in the list when Protection has both purposes selected")
    assert(threat.verdict == "Best owned" and threat.comparisonBasis == "owned")
    assert(margin.retained[1].facts.id == 12548 and margin.replacements[1].facts.id == 20505)
    local function greatest(model, without, requireBand)
        local choices = {false}
        for _, piece in ipairs(model.ownedCopies) do
            if piece ~= without and piece.facts.slot == "Ring" then choices[#choices + 1] = piece end
        end
        local gear, best = {}, -math.huge
        for key, piece in pairs(model.equipmentFacts) do gear[key] = piece end
        for _, left in ipairs(choices) do
            for _, right in ipairs(choices) do
                if (not left or left ~= right) and (not requireBand or left == held or right == held) then
                    gear.Finger0, gear.Finger1 = left or nil, right or nil
                    best = math.max(best, (rating:ReferenceLoadout(model, gear)))
                end
            end
        end
        return best
    end
    local model = margin.comparisonTrace.context
    assert(math.abs(margin.delta - (greatest(model) - greatest(model, held))) < 0.000001 and margin.delta > 0)
    local defense = survival.result.comparisonTrace.context
    assert(math.abs(survival.result.delta - (greatest(defense, nil, true) - greatest(defense))) < 0.000001)
    local worn = wornSwap(context, candidate, 12, "Ring")
    local wornThreat = visible(worn, "threat")
    assert(wornThreat.result.replacements[1].facts.id == 11669 and wornThreat.comparisonBasis == "equipped")
    assert(math.abs(wornThreat.result.delta - margin.delta) > 1, "The test must distinguish the two references")
    rating:GetSwapExplanation(result)
    local alt = table.concat(widgets:PurposeExplanationLines(threat), "\n")
    assert(alt:find("Keep Magni's Will", 1, true) and alt:find("Band of Mending replaces Chivalrous Signet", 1, true), alt)
    assert(not alt:find("vs Equipped", 1, true) and not alt:find("Naglering", 1, true), alt)
    assert(not alt:find("+12.04", 1, true), alt)
    local defensiveAlt = table.concat(widgets:PurposeExplanationLines(survival), "\n")
    assert(defensiveAlt:find("Blood Ritual Ring", 1, true) and defensiveAlt:find("Naglering", 1, true), defensiveAlt)
    local offer = rating:CompareTooltipItem(context, candidate, false, nil, true, {live=true, skipPlacement=true})
    local offered = visible(offer, "threat")
    assert(offered.verdict ~= "Best owned", "A new reward must not remove the banked copy from the baseline")
    log("mechanic", "best-owned-ring-tooltip", "threat", "item:20505", link, margin.delta, threat.verdict, "cold",
        alt .. " | Worn delta " .. wornThreat.result.delta .. " | " .. defensiveAlt)
end

local function badges()
    local widgetUpdate, widgetInit
    Baganator = {Constants={RefreshReason={ItemWidgets="widgets"}}, API={
        RegisterCornerWidget=function(_, _, update, init) widgetUpdate, widgetInit = update, init end,
        IsCornerWidgetActive=function() return true end,
        RequestItemButtonsRefresh=function() end,
    }}
    GetNumSpecGroups = function() return 1 end
    C_SpecializationInfo = {GetActiveSpecGroup=function() return 1 end}
    BigBiSListCharDB.forever.tooltipTalentSpecs = {[1]="Demonology"}
    local highlights = addon.AcquisitionHighlights
    -- The preceding comparisons reuse this process with other classes.
    -- Enter the Warlock fixture through the same player lifecycle as the bag hooks.
    warlock("fire-imp")
    H.fireEvent("ADDON_LOADED", "BigBiSList")
    assert(widgetInit and widgetUpdate, "Baganator corner widget did not register")
    for _, build in ipairs({"fire-imp", "shadow-bolt", "unknown"}) do
        warlock(build)
        local context = exact("item:18407", "item:18408", 10, {}, {"item:18408"})
        H.fireEvent("TRAIT_CONFIG_UPDATED", 1)
        local player = assert(addon:GetTooltipPlayerContext())
        assert(player.class == "Warlock" and player.spec == "Demonology", "The bag replay did not enter its Warlock fixture")
        ui.currentOwned = context.owned
        highlights:OwnershipChanged()
        H.settle()
        local button = CreateFrame("Button", nil, UIParent)
        button.BGR = {itemID=18408, itemLink="item:18408", itemLocation={bagID=0, slotIndex=1}}
        local widget = widgetInit(button)
        for _, stage in ipairs({"cold", "cached"}) do
            if not widgetUpdate(widget, button.BGR) then
                H.settle()
                assert(widgetUpdate(widget, button.BGR), "the bag item lost its situation badge (" .. build .. ")")
            end
            assert(widget.visualKey and widget.visualKey:find("\031build\031", 1, true),
                "the named build cue did not render for " .. build .. " " .. stage .. ": " .. tostring(widget.visualKey))
            local ungraded = widget.visualKey:sub(-4) == "true"
            if ungraded ~= (build ~= "fire-imp") then
                local held = rating:GetHeldComparison(context, context.storageCopies["0:1"])
                error("incorrect build-badge tier for " .. build .. ", active " .. tostring(held.activeGuideBuild)
                    .. ", score " .. tostring(held.delta) .. ", talents " .. tostring(scoring.talentSignature)
                    .. ", visual " .. widget.visualKey)
            end
            assert(widget.situationArt and widget.situationArt:GetTexture() == 133739, "the situation artwork is missing")
            log("mechanic", "bag-build-badge", build, "item:18407", "item:18408",
                0, ungraded and "Ungraded situation" or "Tier and situation", stage, widget.visualKey)
        end
        if fixture.require_packed_guide then
            local inputs = assert(rating:BuildBadgeInputs(context.owned, addon:GetTooltipPlayerContext()))
            local position = assert(inputs.positions["0:1"])
            rating.savedResults = nil -- Reopen the persisted cache through the normal saved-variable reader.
            local saved = rating:ReadBadge(rating:GetBadgeScope(inputs, position.group), position.key, not position.guid)
            assert(saved and saved.situation == "build" and saved.situationOnly == (build ~= "fire-imp"),
                "the saved build badge changed its tier or situation after restore")
        end
        button:Hide()
    end
end

local function run(id, check, ...)
    local ok, errorText = pcall(check, ...)
    if not ok then log("error", id, "", "", "", 0, "", "replay", errorText) end
end

if mode == "school-compare" or mode == "school-host" then
    local restore = useHelmTooltips()
    dofile("tests/replay_forever_school_presentation.lua")({
        harness=H, setPlayer=atPreRaidReference, setLevel=function(level) current.level = level end,
        exact=exact, visible=visible, log=log,
    }, mode, arg[4], arg[5], tonumber(arg[6]), tonumber(arg[7]))
    restore()
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    return
end

if mode == "broken-shadow" then
    local scenario = assert(scoring:GetPreset("Warlock", "Demonology", "pre_raid"))
    local fire, shadow = unpack(scenario.published_builds)
    shadow.points.fire_damage, shadow.points.shadow_damage = fire.points.fire_damage, fire.points.shadow_damage
    -- The old wrong winner could still be presented as possible.
    shadow.school_bounds = nil
elseif mode == "broken-holy" then
    local scenario = assert(scoring:GetPreset("Paladin", "Retribution", "leveling"))
    local function erase(bands)
        for _, band in ipairs(bands) do band[3].holy_damage = 0 end
    end
    erase(scenario.weights)
    for _, purpose in ipairs(scenario.purpose_models) do erase(purpose.weights) end
    local reference = BigBiSListData.stat_rank.profiles["Paladin/Retribution"].leveling
    erase(reference.weights)
end
local guideBefore = BigBiSListData.published_gear.signature
if mode ~= "broken-holy" then
    for _, case in ipairs(fixture.guide_cases) do
        if mode ~= "broken-shadow" or case.badge then run(case.id, guideCase, case) end
        if mode ~= "broken-shadow" then run(case.id .. "-matched-outfit", guideCase, case, true) end
    end
end
if mode ~= "broken-shadow" then
    local restore = useHelmTooltips()
    for _, case in ipairs(fixture.school_cases) do
        if mode == "normal" or case.id == "retribution-holy-59" then run(case.id, schoolCase, case) end
    end
    restore()
    C_ClassTalents, C_Traits = replayClassTalents, replayTraits
end
if mode == "normal" then
    run("mechanics", mechanics)
    run("school-mechanics", schoolMechanics)
    run("school-item-paths", schoolItemFacts)
    run("school-owned-baseline", schoolOwnedBaseline)
    run("holy-only-rotation", holyOnlyRotation)
    run("best-owned-ring-tooltip", ownedRingTooltip)
    run("badges", badges)
    for _, case in ipairs(fixture.qualifications) do run(case.id, qualificationCase, case) end
    for _, gap in ipairs(fixture.no_mixed_pairs or {}) do
        local class, spec = gap.profile:match("^(.+)/(.+)$")
        local preset = assert(scoring:GetPreset(class, spec, "leveling"))
        local key = string.format("%s/%d-%d/%s/reference", gap.profile, gap.levels[1], gap.levels[2], gap.purpose)
        log("gap", key, "reference", "", "", 0, preset.provisional_weights and "provisional" or "confident", "cold", "")
    end
end
assert(BigBiSListData.published_gear.signature == guideBefore, "replay changed the published BiS list")
assert(#H.errors == 0, table.concat(H.errors, "\n"))
output:close()
