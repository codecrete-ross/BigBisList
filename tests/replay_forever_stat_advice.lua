-- The fixture directions were selected from item deltas and game mechanics.
-- Use the published item facts and the same worn and held paths as the UI.
local cases, replayReport = ...
local H = dofile("tests/lua_ui_harness.lua")
local current
UnitClass = function() return current.class, current.class:upper() end
UnitClassBase = function() return current.class:upper() end
UnitLevel = function() return current.level end
UnitRace = function() return current.race, current.race, current.race_id end
UnitFactionGroup = function() return current.faction end
current = cases[1]
local ui = H.load("forever", true)
local addon, rating = BigBiSList, BigBiSList.ForeverGearRating
addon.DetectPlayerSpec = function() return current.spec end
local function selected(result, purpose)
    if purpose == "solo" then return result end
    for _, evaluation in ipairs(result.purposes or {}) do
        if evaluation.id == purpose then return evaluation.result end
    end
end

local function replay(case)
    current = case
    addon.ForeverScoring:Invalidate()
    local worn, candidate = case.baseline[1], case.offer[1]
    local wornLink, heldLink = "item:" .. worn, "item:" .. candidate
    local owned = {
        [worn] = 1, [candidate] = 1,
        equippedSlots = {[case.physical] = {item_id = worn, item_link = wornLink}},
        gearCopies = {{item_id = candidate, item_link = heldLink, sourceId = "0:1", state = "bag"}},
    }
    if case.partner then
        owned.equippedSlots.Finger1 = {item_id = case.partner, item_link = "item:" .. case.partner}
    end
    local context = assert(rating:GetContext(case.class, case.spec, case.phase, case.level, owned))
    local facts = assert(rating:GetPublishedFacts(tostring(candidate)))
    local copy = assert(context.storageCopies["0:1"])
    assert(facts.name == case.offer[2] and copy.facts.key == tostring(candidate))
    local wornResult = assert(rating:CompareTooltipItem(context, copy, true, nil, true,
        {physical = case.physical, slot = case.slot, breakdown = true, skipPlacement = true}))
    local decision = assert(selected(wornResult, case.purpose), "purpose missing")
    assert(decision.replacements[1] and decision.replacements[1].key == tostring(worn), "wrong equipped item")
    assert(decision.delta and decision.delta > 0, "mechanical gain did not improve the score: " .. tostring(decision.delta))
    local held = assert(rating:CompareTooltipItem(context, copy, false, nil, false, {ownedCopy = copy, skipPlacement = true}))
    local membership = assert(selected(held, case.purpose))
    local action = membership.equipSwap or membership.equippedComparison
    assert(action and math.abs(decision.delta - action.delta) < .00001, "held comparison lost the fitted change")
    assert(action.replacements[1] and action.replacements[1].key == tostring(worn), "held comparison changed the baseline")
    local rows = addon.Widgets:PurposeRows(held)
    local visible
    for _, row in ipairs(rows) do
        if row.result == action then visible = row; break end
    end
    assert(visible and (visible.verdict == "Upgrade" or visible.verdict == "Possible upgrade"),
        "visible advice lost the warranted direction")
    if case.qualification then
        assert(membership.status == "best_owned" and action == membership.equippedComparison and not membership.equipNow)
        assert(visible.verdict == "Possible upgrade" and action.attackUncertainty == case.qualification)
    end
    local lines = addon.Widgets:SwapExplanationLines(held, nil, true)
    assert(table.concat(lines, "\n"):find(case.baseline[2], 1, true), "Alt lost the worn item")
    return decision.delta, visible.verdict
end

local issues = {}
for _, case in ipairs(cases) do
    local ok, delta, verdict = pcall(replay, case)
    local label = string.format("%s/%s/%d/%s %d -> %d", case.class, case.spec, case.level, case.purpose,
        case.baseline[1], case.offer[1])
    if not ok then issues[#issues + 1] = label .. " " .. delta
    elseif replayReport then print(label, delta, verdict) end
end
assert(#issues == 0, table.concat(issues, "\n"))
assert(#H.errors == 0, table.concat(H.errors, "\n"))
