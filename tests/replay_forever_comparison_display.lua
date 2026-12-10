-- Code contracts for the user-visible headlines. The fixture supplies only
-- already-calculated comparison evidence. No simulated UI transition earns credit.
local H = dofile("tests/lua_ui_harness.lua")
H.loadForeverPackage(assert(arg[1]))
local widgets = BigBiSList.Widgets
local failures, count = {}, 0
local function check(label, method, item, candidate, expected, short)
    count = count + 1
    local ok, actual, compact = pcall(widgets[method], widgets, item, candidate)
    if not ok or actual ~= expected or compact ~= short then
        failures[#failures + 1] = label
        print("fail", label, tostring(actual), tostring(compact), tostring(expected), tostring(short))
    else print("pass", label) end
end

local function reason(label, swap, expected, item, short)
    check(label, "DecisionReason", item, swap, expected, short)
end
local function summary(label, swap, expected, item)
    check(label, "SwapDecisionSummary", item, swap, expected)
end
local function evidence(delta, raw, points, added)
    local explanation = {raw = raw, points = points}
    for key, value in pairs(added or {}) do explanation[key] = value end
    return {delta = delta, comparisonTrace = {before = {}, after = {}, explanation = explanation}}
end
local function proc(school)
    return {effect_rules = {{school = school, ppm_range = {0.6, 1.2}}}}
end
local function mechanic(delta, kind, changes)
    return evidence(delta, {}, {}, {mechanic = {kind = kind, changes = changes}})
end

summary("unresolved-swap", {}, nil)
summary("multiple-purposes", {delta = 5, purposes = {{}, {}}}, nil)
summary("no-ready-explanation", {delta = 5}, nil)
reason("no-comparison", nil, nil)
reason("loading-without-description", {status = "loading"}, nil)
reason("loading-copy", {status = "loading", blocker = {name = "Painweaver Band"}}, "Painweaver Band")
reason("unavailable-fact", {status = "unavailable", blocker = {name = "Drillborer Disk", stat = "Block Value"}},
    "Need Block Value for Drillborer Disk.")
reason("empty", {status = "empty"}, "fills an empty slot")
reason("owned-shield", {status = "best_owned"}, "Best shield you own", {armor_type = "Shield"})
reason("owned-other", {status = "best_owned"}, "Best you own for this slot")
summary("summary-uses-owned-status", {status = "best_owned"}, "Best you own for this slot")
reason("owned-fills", {status = "best_owned", equipSwap = {}}, "fills an empty slot")
reason("owned-replaces-two", {status = "best_owned", equipSwap = {replacements = {{name="First"}, {name="Second"}}}},
    "replaces First + Second")
reason("unprepared-tie", {delta=0}, "same score")
summary("ready-tie", evidence(0, {}, {}), "Both setups score equally.")
summary("forecast-tie", {delta=2, forecast=evidence(0, {}, {})}, "Both setups score equally.")
reason("conditional-defense", {conditional=true, defenseUnconfirmed=true}, "Current Defense unavailable")
summary("conditional-unverified-talents", {conditional=true, delta=1, buildUnavailable="talents"},
    "Your talents could change the result.")
local cap = evidence(1, {}, {}, {cap = "Ranged Hit cap"})
cap.conditional, cap.attackUncertainty = true, "Weights uncertain"
reason("conditional-reports-cap", cap, "Ranged Hit cap · Weights uncertain")
local block = evidence(1, {}, {})
block.blockReversal, block.conditional = "Shield blocking could reverse the pick", true
summary("blocking-can-reverse", block, "Shield blocking could reverse the pick")

reason("single-set-gain", mechanic(2, "set", {{name="Practice Armor", gained=true}}),
    "Completes Practice Armor", nil, "Set bonus tips the swap")
reason("single-set-loss", mechanic(-2, "set", {{name="Practice Armor", gained=false}}),
    "Breaks Practice Armor", nil, "Set bonus tips the swap")
summary("two-set-gains", mechanic(2, "set", {{name="Practice Armor", gained=true}, {name="Swift Armor", gained=true}}),
    "Set bonuses tip the swap")
summary("two-effect-gains", mechanic(2, "effect", {{name="Leap", gained=true}, {name="Spark", gained=true}}),
    "Item effects tip the swap")
summary("retained-effect", mechanic(2, "effect", {{name="Leap", gained=true, retained=true}}), "Leap tips the swap")
reason("lost-weapon-effect", mechanic(-2, "effect", {{name="Leap", gained=false}}), "Loses Leap", nil, "Item effect tips the swap")
summary("incoming-main-hand-proc", mechanic(2, "effect", {{gained=true, rule={school="fire",ppm_range={1,2}}}}),
    "Gains Fire damage on hit")
summary("outgoing-main-hand-proc", mechanic(-2, "effect", {{gained=false, rule={school="fire",ppm_range={1,2}}}}),
    "You'd lose Fire damage on hit")
summary("mechanic-opposite-sign", mechanic(1, "effect", {{name="Leap", gained=false}}), nil)

reason("banked-baseline", {delta=-1, replacements={{state="bank", name="Band of Mending"}}},
    "Band of Mending in your bank")
reason("carried-baseline", {delta=-1, replacements={{state="bag", name="Band of Mending"}}},
    "Band of Mending in your bags")
reason("uncertain-missing-explanation", {delta=-1, estimatedEffects=true}, "includes an estimated effect")
reason("missing-explanation-worn-reference", {delta=-1, replacements={{state="equipped",name="Band of Mending"}}},
    "Band of Mending is stronger")
reason("weapon-pair-reference", {delta=-1, weaponSetup={{name="Left"}, {name="Right"}},
    replacements={{facts={slot="One Hand"}},{facts={slot="Off Hand"}}}}, "your setup uses Left + Right")
reason("weapon-type-reference", {delta=-1, weaponSetup={{name="Big Weapon"}},
    replacements={{facts={slot="Two Hand"}}}}, "your setup uses Big Weapon", {slot="One Hand"})

local switch = evidence(2, {strength=3}, {strength=2})
switch.replacements = {{facts=proc("frost")}}
summary("proc-switch-with-stat-gain", switch, "3 Strength. Trades Frost for Fire damage on hit.", proc("fire"))
local loss = evidence(-2, {}, {})
loss.replacements = switch.replacements
summary("proc-switch-without-stat-gain", loss, "Trades Frost for Fire damage on hit.", proc("fire"))
local hitCrit = evidence(2, {hit_percent=1, crit_percent=2}, {hit_percent=1, crit_percent=1})
hitCrit.replacements = switch.replacements
summary("proc-removed-and-two-caps-change", hitCrit, "Gains 1% Hit and 2% Crit. Gives up Frost damage on hit.")

summary("armor-block-trade", evidence(2, {armor=100, block_percent=-2}, {armor=4, block_percent=-2}),
    "You gain 100 Armor. You lose 2% chance to Block with a shield.")
local missing = evidence(1, {armor=100, block_percent=2}, {armor=2, block_percent=1})
missing.comparisonTrace.before.Head = {facts={slot="Head", armor_type="Plate", stats={}}}
summary("missing-armor-excluded-from-explanation", missing, "Gains 2 percentage points Block Chance.")
assert(missing.comparisonTrace.explanation.armorComplete == false)

summary("only-incoming-stats", evidence(2, {strength=3}, {strength=2}), "Gains 3 Strength.")
summary("only-outgoing-stats", evidence(-2, {strength=-3}, {strength=-2}), "Gives up 3 Strength.")
summary("unreported-explanation", evidence(1, {}, {}), nil)
summary("compensated-opposing-stats", evidence(3, {strength=6, stamina=3,agility=-5},
    {strength=8,stamina=5,agility=-10}),
    "6 Strength nearly offsets losing 5 Agility. The extra 3 Stamina puts the swap ahead.")
summary("compensated-secondary-armor", evidence(2, {strength=6, stamina=3,agility=-5,armor=-40},
    {strength=8,stamina=5,agility=-10,armor=-1}),
    "6 Strength nearly offsets losing 5 Agility. The extra 3 Stamina puts the swap ahead, even with 40 less Armor.")
summary("compensated-secondary-stat", evidence(2, {strength=6, stamina=3,agility=-5,spirit=-1},
    {strength=8,stamina=5,agility=-10,spirit=-1}),
    "6 Strength nearly offsets losing 5 Agility. The extra 3 Stamina puts the swap ahead, even with 1 Spirit lost.")
summary("two-compensating-stats", evidence(3, {strength=6, stamina=3,intellect=2,agility=-5},
    {strength=8,stamina=4,intellect=1,agility=-10}),
    "6 Strength nearly offsets losing 5 Agility. The extra 3 Stamina and 2 Intellect put the swap ahead.")
summary("less-important-loss", evidence(2, {strength=6, agility=-2}, {strength=4,agility=-2}),
    "Gaining 6 Strength outweighs losing 2 Agility.")
summary("more-important-loss", evidence(-2, {strength=2, agility=-6}, {strength=2,agility=-4}),
    "Losing 6 Agility outweighs gaining 2 Strength.")
summary("more-changes-than-headline", evidence(4, {strength=6,agility=4,stamina=3,intellect=1,spirit=-4},
    {strength=4,agility=3,stamina=2,intellect=1,spirit=-6}),
    "Gains include 6 Strength, 4 Agility and 3 Stamina. Losses include 4 Spirit.")
reason("single-tiny-stat", evidence(1, {strength=0.01}, {strength=1}), "+<0.1 Strength", nil, "+Str")
reason("points-improve-on-raw-loss", evidence(1, {strength=-1}, {strength=1}), "More strength", nil, "+Str")
reason("fewer-losses", evidence(-1, {strength=-3}, {strength=-1}), "Less strength", nil, "-Str")
reason("mixed-wider-loss", evidence(-2, {strength=6,agility=-4,stamina=-3},{strength=4,agility=-4,stamina=-2}),
    "More strength, less agility and health", nil, "+Str / -Agi -Stam")

print("complete", count - #failures, count)
assert(#failures == 0, table.concat(failures, ","))
