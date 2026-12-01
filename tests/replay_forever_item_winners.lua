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
SlashCmdList = {}
strmatch = string.match
H.installMinimap()
local private = {}
for line in io.lines("BigBiSList_Camelot.toc") do
    local path = line:match("^%s*(.-%.lua)%s*$")
    if path then assert(loadfile(path:gsub("\\", "/")))("BigBiSList", private) end
end
if fixture.require_packed_guide then
    assert(BigBiSListData.guide_index, "the candidate's packed Guide did not load")
end
local addon = BigBiSList
local rating, scoring, widgets, ui = addon.ForeverGearRating, addon.ForeverScoring, addon.Widgets, addon.UI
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

local function exact(baseline, candidate, position, others, storage)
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
    local context = assert(rating:GetContext(current.class, current.spec, current.level == 60 and "PR" or "LEVELING",
        current.level, owned), "missing gear context")
    return context, assert(rating:GetTooltipItem(itemId(candidate), candidate), "missing exact candidate " .. candidate)
end

local function wornSwap(context, candidate, position, slot)
    return assert(rating:CompareTooltipItem(context, candidate, true, nil, true,
        {live=true, physical=positions[position], slot=slot, skipPlacement=true, breakdown=true}))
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
                local read, restored = rating.ReadSavedOpportunity
                if stage == "cached" then
                    context.lastTooltip = nil
                    rating.ReadSavedOpportunity = function(self, ...)
                        restored = read(self, ...)
                        return restored
                    end
                end
                local ok, result = pcall(wornSwap, context, offer, case.position, case.slot)
                rating.ReadSavedOpportunity = read
                assert(ok, result)
                if stage == "cached" then assert(restored == result, "the packaged replay did not restore its saved comparison") end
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
    highlights:Initialize()
    assert(widgetInit and widgetUpdate, "Baganator corner widget did not register")
    for _, build in ipairs({"fire-imp", "shadow-bolt", "unknown"}) do
        warlock(build)
        local context = exact("item:18407", "item:18408", 10, {}, {"item:18408"})
        scoring:PlayerTalentsChanged()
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
            assert(widget.visualKey and widget.visualKey:find("\031build\031", 1, true), "the named build cue did not render")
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

if mode == "broken-shadow" then
    local scenario = assert(scoring:GetPreset("Warlock", "Demonology", "pre_raid"))
    local fire, shadow = unpack(scenario.published_builds)
    shadow.points.fire_damage, shadow.points.shadow_damage = fire.points.fire_damage, fire.points.shadow_damage
    -- The old wrong winner could still be presented as possible.
    shadow.school_bounds = nil
end
local guideBefore = BigBiSListData.published_gear.signature
for _, case in ipairs(fixture.guide_cases) do
    if mode ~= "broken-shadow" or case.badge then run(case.id, guideCase, case) end
    if mode ~= "broken-shadow" then run(case.id .. "-matched-outfit", guideCase, case, true) end
end
if mode ~= "broken-shadow" then
    run("mechanics", mechanics)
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
