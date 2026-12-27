"""Exact-copy, interrupted hover and permanent stat controls for Plan 40."""

import subprocess
import unittest

from tests.test_addon_runtime_lua import find_lua51
from tests.test_forever_tooltips import FIXTURE
from tools.project import ADDON_DIR


class ForeverDecisionTests(unittest.TestCase):
    def replay(self, code, setup=FIXTURE):
        lua = find_lua51()
        self.assertTrue(lua)
        process = subprocess.run([lua, "-"], cwd=ADDON_DIR, text=True, capture_output=True,
                                 input=setup + code + '\nassert(#H.errors == 0, table.concat(H.errors, "\\n"))',
                                 timeout=60)
        self.assertEqual(process.returncode, 0, process.stderr or process.stdout)

    def test_details_measure_the_current_viewport_once_per_render(self):
        self.replay(r'''
ui:Open()
H.settle()
ui.IsInspectorVisible = function() return true end
local data = {item_id=22334, name="Band of Mending", slot="Ring", notes="Notes", source_summary="Dungeon boss"}
local acquire = ui.AcquireDetailsWidget
function ui:AcquireDetailsWidget(kind, ...)
    local widget = acquire(self, kind, ...)
    if kind == "title" or kind == "text" or kind == "collapsible" then
        widget.GetHeight = function() error("redundant block measurement") end
    end
    return widget
end
ui.detailsContent.GetWidth = function() error("redundant scroll child measurement") end
for _, width in ipairs({284, 420, 284}) do
    ui.detailsScroll.GetWidth = function() return width end
    ui:RefreshDetails(data.item_id, data, "phase")
    assert(not ui.pendingDetailsRequest and ui.detailsRenderSignature)
    local text = ui.detailsWidgetPools.text[1]
    assert(text.body:GetWidth() == width - 16, "body used a previous viewport")
    assert(text.contentHeight == text.height + 12)
end
local other = CreateFrame("Frame", nil, UIParent)
other:SetWidth(216)
ui:BeginDetailsRender()
local title = ui:CreateDetailsTitle(other, "Alternate parent")
assert(title.label:GetWidth() == 200 and title.contentHeight == title.height + 8)
''', setup='local H = dofile("tests/lua_ui_harness.lua")\nlocal ui = H.load("forever")\n')

    def test_details_gesture_charges_the_current_frame_once(self):
        self.replay(r'''
local ui = BigBiSList.UI
local clock, calls = 1000, 0
debugprofilestop = function() return clock end
ui:ResetPerformanceStats()
ui:RecordAddonTime("prior", 0.625)
local data = {item_id = 900003, item_link = "item:900003"}
function ui:ShowInspectorFor(id, received, mode)
    assert(id == data.item_id and received == data and mode == "phase")
    assert(self.detailsDestination == "route")
    calls = calls + 1
    clock = clock + 0.25
    self:RunTimed("nested", function() clock = clock + 0.5 end)
end
local function click() ui:HandleEntityGesture(data, "phase", "LeftButton", nil, "route") end
click()
local stats = ui:GetPerformanceStats()
assert(calls == 1 and stats.frameTime == 1.375, "the entire click must be charged once")
ui:RunTimed("parent", click)
assert(calls == 2 and stats.frameTime == 2.125, "an enclosing callback already pays for this click")
ui.ShowInspectorFor = function() clock = clock + 0.125; error("render failure") end
local ok, message = pcall(click)
assert(not ok and message:find("render failure", 1, true))
assert(stats.frameTime == 2.25 and not ui.addonTimingStarted)
''')

    def test_matching_gear_fact_recovers_before_secondary_and_survives_alt_release(self):
        self.check_gear_fact(False)

    def test_rebinding_the_badge_during_recovered_paint_restarts_the_selected_row(self):
        self.check_gear_fact(True)

    def check_gear_fact(self, rebind):
        self.replay("local rebind = " + str(rebind).lower() + "\n" + r'''
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end,
    GetContainerItemID = function() return 900003 end,
    GetContainerItemLink = function() return "item:900003" end,
}
H.equipped[11], H.equipped[12] = 900001, 900002
addon:GetAccountDB().profile.tooltips.compact = true
addon:GetCharacterDB().tooltipTalentSpecs[2] = "Retribution"
addon:RefreshTooltipPlayerContext()
ui:GetOwnedSnapshot()
local function frames(n)
    for i = 1, n do H.now = H.now + 1/20; H.tick() end
end
local function alt(down)
    H.modifiers.alt = down
    H.fireEvent("MODIFIER_STATE_CHANGED", "LALT", down and 1 or 0)
end
local pending, parked, secondary, primary = true, false, false, 0
-- Hold the native fact request open until the matching callback below.
local queue = ui.QueueStatLoads
function ui:QueueStatLoads(items)
    if pending and items and items[900002] then return end
    return queue(self, items)
end
local original = rating.GetStorageComparison
function rating:UnresolvedEquippedAdvice()
    if pending then return {[900002] = true} end
end
function rating:GetStorageComparison(context, ...)
    while pending do coroutine.yield() end
    if context.spec == "Protection" then primary = primary + 1
    else
        while not secondary do parked = true; coroutine.yield() end
    end
    return original(self, context, ...)
end
local tip = GameTooltip
H.modifiers.alt = true
showNative(tip, "item:900003", "GetBagItem", {0, 1})
frames(5)
includes(tip, "Waiting for item data")
excludes(tip, "best owned")
local paint, interrupted = addon.Widgets.PaintTooltipSection
function addon.Widgets:PaintTooltipSection(tooltip, lines, signature, expanded, ...)
    if rebind and expanded and not interrupted then
        interrupted = assert(tip.__bigBisListState.job)
        while not secondary do coroutine.yield() end
    end
    return paint(self, tooltip, lines, signature, expanded, ...)
end
pending = false
addon:ScheduleItemTooltipRefresh(900002)
if rebind then
    frames(5)
    assert(interrupted and primary == 1)
    includes(tip, "Waiting for item data")
    excludes(tip, "Damage best owned")
    local offer = {owned=true, kind="bags", sourceId="0:1", itemId=900003, link="item:900003"}
    function addon.AcquisitionHighlights:GetTooltipOffer() return offer end
    addon:ScheduleItemTooltipRefresh(900003)
    frames(3)
    assert(interrupted.cancelled and tip.__bigBisListState.offer == offer)
end
frames(10)
assert(parked and not tip.__bigBisListState.settled)
includes(tip, "Damage best owned")
includes(tip, "Blood Ritual Ring")
alt(false)
frames(4)
includes(tip, "Damage best owned")
excludes(tip, "Waiting for item data")
excludes(tip, "Blood Ritual Ring")
alt(true)
frames(5)
includes(tip, "Blood Ritual Ring")
assert(primary == (rebind and 2 or 1))
secondary = true
H.settle()
oneSection(tip)
includes(tip, "Retribution")
''')

    def test_later_alt_uses_completed_primary_while_second_spec_is_parked(self):
        self.check_parked_secondary(explanation=False)

    def test_alt_during_secondary_explanation_uses_the_completed_primary(self):
        self.check_parked_secondary(explanation=True)

    def check_parked_secondary(self, *, explanation):
        setup = FIXTURE + f"\nlocal parkExplanation = {str(explanation).lower()}\n"
        self.replay(r'''
H.equipped[11], H.equipped[12] = 900001, 900002
addon:GetAccountDB().profile.tooltips.compact = true
addon:GetCharacterDB().tooltipTalentSpecs[2] = "Retribution"
addon:RefreshTooltipPlayerContext()
ui:GetOwnedSnapshot()

local compare, primary, waiting, parked = rating.CompareTooltipItem, 0, true
local secondary
function rating:CompareTooltipItem(context, ...)
    if not parkExplanation and context.spec ~= "Protection" then
        while waiting do parked = true; coroutine.yield() end
    end
    local result = compare(self, context, ...)
    if context.spec == "Protection" then primary = primary + 1
    else secondary = result end
    return result
end
local explain = rating.GetSwapExplanation
function rating:GetSwapExplanation(result, readyOnly)
    if parkExplanation and secondary and result == secondary and not readyOnly then
        while waiting do parked = true; coroutine.yield() end
    end
    return explain(self, result, readyOnly)
end
local function frames(n)
    for i = 1, n do H.now = H.now + 1/20; H.tick() end
end
local function alt(down)
    H.modifiers.alt = down
    H.fireEvent("MODIFIER_STATE_CHANGED", "LALT", down and 1 or 0)
end
local tip = GameTooltip
showNative(tip, "item:900003")
frames(5)
assert(parked and primary == 1)
includes(tip, "Protection")
if parkExplanation then includes(tip, "Retribution") end
excludes(tip, "Blood Ritual Ring")
alt(true)
frames(10)
includes(tip, "Blood Ritual Ring")
includes(tip, "+5 points")
assert(primary == 1 and not tip.__bigBisListState.settled)
alt(false)
frames(3)
excludes(tip, "Blood Ritual Ring")
alt(true)
waiting = false
H.settle()
includes(tip, "Retribution")
includes(tip, "Blood Ritual Ring")
oneSection(tip)
assert(primary == 1)
''', setup=setup)

    def test_storage_offer_rebind_before_alt_paint_restarts_the_selected_row(self):
        self.replay(r'''
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end,
    GetContainerItemID = function() return 900003 end,
    GetContainerItemLink = function() return "item:900003" end,
}
H.equipped[11], H.equipped[12] = 900001, 900002
addon:GetAccountDB().profile.tooltips.compact = true
addon:GetCharacterDB().tooltipTalentSpecs[2] = "Retribution"
addon:RefreshTooltipPlayerContext()
ui:GetOwnedSnapshot()
local compare, primary, waiting = rating.CompareTooltipItem, 0, true
function rating:CompareTooltipItem(context, ...)
    if context.spec == "Protection" then primary = primary + 1
    else while waiting do coroutine.yield() end end
    return compare(self, context, ...)
end
local paint, blocked = addon.Widgets.PaintTooltipSection
function addon.Widgets:PaintTooltipSection(tip, lines, signature, expanded, ...)
    if expanded and not blocked then
        blocked = true
        while waiting do coroutine.yield() end
    end
    return paint(self, tip, lines, signature, expanded, ...)
end
local function frames(n)
    for i = 1, n do H.now = H.now + 1/20; H.tick() end
end
local tip = GameTooltip
showNative(tip, "item:900003", "GetBagItem", {0, 1})
frames(5)
includes(tip, "Damage best owned")
H.modifiers.alt = true
H.fireEvent("MODIFIER_STATE_CHANGED", "LALT", 1)
frames(2)
assert(blocked and primary == 1)
excludes(tip, "Blood Ritual Ring")
-- The badge resolves between preparing and painting the selected row.
local offer = {owned=true, kind="bags", sourceId="0:1", itemId=900003, link="item:900003"}
function addon.AcquisitionHighlights:GetTooltipOffer() return offer end
addon:ScheduleItemTooltipRefresh(900003)
frames(8)
assert(tip.__bigBisListState.offer == offer and not tip.__bigBisListState.settled)
includes(tip, "Blood Ritual Ring")
assert(primary == 1)
H.modifiers.alt = false
H.fireEvent("MODIFIER_STATE_CHANGED", "LALT", 0)
frames(3)
includes(tip, "Damage best owned")
excludes(tip, "Blood Ritual Ring")
waiting = false
H.settle()
oneSection(tip)
includes(tip, "Retribution")
assert(primary == 1)
''')

    def test_pair_defense_uses_only_identical_permanent_inputs(self):
        self.replay(r'''
level = 60
local scorer = addon.ForeverScoring
local full, calls = scorer.PermanentDefense, 0
function scorer:PermanentDefense(...)
    calls = calls + 1
    return full(self, ...)
end
local set = {key="fixed", bonuses={{pieces=2, stats={defense=7}}}}
local scenario = {sets={{set_id=12, pieces=2, stats={defense=7}}}}
local a = {stats={defense_rating=6}, set_id=12, effect_set=set}
local b = {stats={defense=2}, set_id=12, effect_set=set,
    effect_rules={{kind="passive_stats", stats={defense=1}}}}
local plain = {stats={}, normalizedStats={stamina=3}}
local timed = {stats={}, normalizedStats={}, effect_rules={{kind="timed_stats", stats={defense=200}}}}
for _, pos in ipairs({11, 13}) do
    local cache = {[pos]=true, [pos+1]=true}
    local loadout = {[1]=a, [9]=b, [pos]=plain, [pos+1]=timed}
    local function check()
        local expected = full(scorer, loadout, scenario, 60)
        local value = scorer:PairDefense(loadout, scenario, 60, cache)
        assert(expected == value, tostring(expected).." vs "..tostring(value))
    end
    check()
    local before = calls
    loadout[pos], loadout[pos+1] = timed, plain
    check()
    assert(before == calls, "recomputed identical ordered permanent contributions")
    -- Reuse only the exact amount in the same slot, including fractional
    -- fixed gear. A timed effect has no permanent contribution.
    local fixed = {stats={defense=.1}}
    local x = {stats={defense_rating=5}, normalizedStats={defense=5}}
    local y = {stats={defense=5, defense_rating=9}, normalizedStats={defense=5},
        effect_rules={{kind="timed_stats", stats={defense=100}}}}
    local c = {[pos]=true, [pos+1]=true}
    local gear = {[1]=fixed, [9]=b}
    local function ordered(left, right, reuse)
        gear[pos], gear[pos+1] = left, right
        local initial = calls
        local total = scorer:PairDefense(gear, scenario, 60, c)
        assert(total == full(scorer, gear, scenario, 60))
        assert(calls == initial + (reuse and 0 or 1), "unexpected ordered Defense evaluation")
    end
    ordered(x, plain, false)
    ordered(y, timed, true)
    ordered(plain, x, false)
    ordered(timed, y, true)
    ordered(y, x, false)
    ordered({stats={}, normalizedStats={defense=5.0000001}}, timed, false)
    ordered({stats={}, normalizedStats={defense=5}, effect_rules={{kind="passive_stats",stats={defense=2}}}}, plain, false)
    gear[1] = {stats={defense=.2}}
    ordered(y, timed, false)

    for _, other in ipairs({
        {stats={defense=1, defense_rating=8}},
        {stats={defense_rating=7}, normalizedStats={defense=7}},
        {stats={}, normalizedStats={}, effect_rules={{kind="passive_stats", stats={defense=3}}}},
        {stats={}, normalizedStats={}, set_id=12, effect_set=set},
    }) do
        loadout[pos] = other
        check()
    end
    loadout[pos] = nil
    check()
    loadout[pos], loadout[9] = plain, {stats={defense=4.75}}
    check()
    loadout[9] = b
    check()
    local ctx = {activeBuild={}, equipmentFacts={}, level=60, referenceScenario=scenario,
        purpose={defense_reference={minimum_level=60, skill=440}}}
    for _, bonus in ipairs({124, 123, 125}) do
        rating.sharedComparisonDefense = {skill=300, modifier=bonus}
        local safe, total = rating:DefenseReference(ctx, {}, loadout, cache)
        assert(safe == (bonus >= 124) and total == 316 + bonus)
    end
    rating.sharedComparisonDefense = {unavailable=true}
    local safe, total, ref, points = rating:DefenseReference(ctx, {}, loadout, cache)
    assert(safe == nil and total == nil and ref.skill == 440 and points == 16)
    rating.sharedComparisonDefense = nil
end
''')

    def test_comparison_explanation_needs_final_evidence_without_intermediate_talent_totals(self):
        from tests.test_forever_guide_performance import SETUP
        self.replay(r'''
local old = rating:GetPublishedFacts("17713")
local new = rating:GetPublishedFacts("13098")
local hunter = rating:GetContext("Hunter", "Marksmanship", "PR", 60,
    {equippedSlots={Finger1={item_id=old.id,item_link="item:17713"}}})
hunter.equipmentFacts.Head = {entry={item_id=90001},facts={id=90001,stats={hit_percent=8}}}
local result = assert(rating:GetGuideSwap(hunter, new, "Finger1", "Ring", "item:13098"))
local scorer, checked = addon.ForeverScoring, 0
local full = scorer.ScoreLoadout
local function equal(a, b)
    if type(a) ~= "table" then assert(a == b); return end
    assert(type(b) == "table")
    for k, v in pairs(a) do equal(v, b[k]) end
    for k in pairs(b) do assert(a[k] ~= nil) end
end
function scorer.ScoreLoadout(gear, weights, ops, ranks, scenario, race, level, breakdown, evidence, skip, ...)
    if breakdown and evidence and evidence.derived then
        assert(skip, "computed unused per-talent points")
        local expected = {sets={}, caps={}, derived={}}
        local a = {full(gear, weights, ops, ranks, scenario, race, level, true, expected)}
        local b = {full(gear, weights, ops, ranks, scenario, race, level, true, evidence, skip, ...)}
        equal(expected, evidence)
        for _, index in ipairs({1, 3, 4, 5}) do equal(a[index], b[index]) end
        checked = checked + 1
        return unpack(b, 1, 5)
    end
    return full(gear, weights, ops, ranks, scenario, race, level, breakdown, evidence, skip, ...)
end
local why = assert(rating:GetSwapExplanation(result))
assert(checked >= 2 and why.raw.hit_percent == -1 and math.abs(why.points.hit_percent) < .000001)
assert(addon.Widgets:DecisionReason(new, result):find("ranged Hit cap", 1, true))
''', setup=SETUP)

    def test_role_totals_keep_the_full_loadout_calculation(self):
        self.replay(r'''
local s = BigBiSList.ForeverScoring
local scenario, profile = s:GetPreset("Paladin", "Retribution", "leveling")
local state = {model=BigBiSListData.character_scoring, mode="leveling", weights=scenario.weights[4][3],
    gear={[11]={id=20505,stats={stamina=4, spell_damage=6}}}, scenario=scenario,
    profile=profile, ranks=scenario.reference_ranks or {}, level=59, race=1}
local role = {strength=1, spell_damage=1, crit_percent=3}
local offer = {id=12548, key="12548", stats={strength=7, crit_percent=1}}
local original, seen = s.ScoreLoadout, 0
s.ScoreLoadout = function(gear, weights, ops, ranks, model, race, at, breakdown, evidence, skip, ...)
    if weights == role then
        seen = seen + 1
        assert(skip and not breakdown and not evidence, "discarded role explanation was still computed")
        local expected = original(gear, weights, ops, ranks, model, race, at)
        assert(expected == original(gear, weights, ops, ranks, model, race, at, nil, nil, true))
    end
    return original(gear, weights, ops, ranks, model, race, at, breakdown, evidence, skip, ...)
end
local answer = assert(s:EvaluateSwap(state, offer, "item:12548", 11, "Ring", role, true))
assert(seen == 3 and answer.contributions and answer.effects)
''', setup='local H = dofile("tests/lua_ui_harness.lua")\nH.load("forever")\n')

    def test_permanent_defense_raw_normalized_passives_sets_and_procs(self):
        self.replay(r'''
local scorer = addon.ForeverScoring
local set = {key="test", bonuses={{pieces=2, stats={defense=10}}}}
local scenario = {sets={{set_id=17,pieces=2,stats={defense=10}}}}
local item = {stats={}, set_id=17, effect_set=set,
    effect_rules={{kind="passive_stats", stats={defense=4}}, {kind="timed_stats", stats={defense=100}}},
    procs={{trigger="swing",chance=1,duration=60,stats={defense=50}}}}
local ring = {set_id=17, effect_set=set}
for _, case in ipairs({
    {{defense_rating=7}, nil, 7},
    {{defense=3,defense_rating=7}, nil, 3},
    {{defense=0,defense_rating=7}, nil, 0},
    {{defense=100,defense_rating=17}, {defense=8}, 8},
    {{defense=100}, {}, 0},
}) do
    ring.stats, ring.normalizedStats = case[1], case[2]
    local gear = {[11]=ring,[18]=item}
    local total, _, sets = scorer:PermanentDefense(gear, scenario, 60)
    assert(total == case[3]+14 and sets[17]==2 and sets.test==2)
    assert(gear[18]==item and item.procs[1].stats.defense==50)
    assert(scorer:PermanentDefense({[11]=ring}, scenario, 60)==case[3])
end
''')

    def test_exact_key_tracks_reinterpreted_roll_and_immutable_modifiers(self):
        self.replay(r'''
local link = "item:900001:12:13:14:15:16:0:0:0:0:0:1"
local read, observed = rating.GetPublishedFacts
function rating:GetPublishedFacts(key)
    if key == "900001" then return {key=key, has_random_stats=observed} end
    if key:match("^900001:") then return nil end
    return read(self, key)
end
local before = rating:GetOwnedCopyKey(900001, link)
assert(before == "900001:12:13:14:15:16", before)
local _,_,fields = rating:NormalizeLink(900001, link)
fields[2] = "900"
local _,_,nextFields = rating:NormalizeLink(900001, link)
assert(nextFields[2]=="12")
observed = true
assert(rating:GetOwnedCopyKey(900001, link)~=before, "roll hint remained collapsed")
observed = false
assert(rating:GetOwnedCopyKey(900001, link)==before)
assert(rating:GetOwnedCopyKey(900001, link:gsub(":12:",":100:"))~=before)
assert(not rating:SameExactItemLink(900001, link, "item:900002"))
''')

    def test_shared_prefix_matches_full_result_for_each_placement_and_invalidation(self):
        self.replay(r'''
local scorer, weights = addon.ForeverScoring, {stamina=1.25, defense=2, hit_percent=9, block_value=0.5, block_percent=3}
local operations = {{kind="scale", entry=77, stats={"stamina"}, factors={.15}},
    {kind="convert", entry=78, from_stat="stamina", stats={"defense"}, factors={.13}}}
local scenario = {shield_block=true, events_per_minute={swing=44}, caps={hit_percent=6},
    sets={{set_id=5,pieces=3,stats={stamina=17,defense=7}}}, reference_ranks={[77]=1}}
local ranks = {[77]=1, [78]=1}
local function check(a,b)
    assert(type(a)==type(b))
    if type(a)~="table" then assert(a==b,tostring(a).." ~= "..tostring(b)); return end
    for k,v in pairs(a) do check(v,b[k]) end
    for k,v in pairs(b) do assert(a[k]~=nil) end
end
local prefix = {[11]=true, [12]=true}
local pieces = {}
for i=1,18 do
    pieces[i] = {id=500+i, stats={stamina=i/3, hit_rating=i, block_value=i*2}, shield=i==17,
        set_id=(i==1 or i==7 or i==11) and 5 or nil}
end
pieces[2].procs={{trigger="swing",chance=.1,duration=7,stats={stamina=3}}}
pieces[3].normalizedStats={defense=11,block_percent=7}
local function compare(gear, model)
    local function evaluate(cache)
        return {scorer.ScoreLoadout(gear,weights,operations,ranks,model,1,60,true,nil,false,cache)}
    end
    check(evaluate(prefix),evaluate(nil))
end
local gear={}
for i=1,18 do gear[i]=pieces[i] end
compare(gear,scenario)
assert(prefix.stats and #prefix.positions > 0)
for left=0,5 do
    for right=0,5 do
        gear[11], gear[12] = pieces[10+left], pieces[10+right]
        if left==0 then gear[11]=nil end
        if right==0 then gear[12]=nil end
        compare(gear,scenario)
        compare(gear,{sets={},caps={hit_percent=3}})
    end
end
gear[1]={id=999, stats={defense=21,hit_percent=8}}
compare(gear,scenario)
gear[1],gear[17]=nil,nil
compare(gear,scenario)
assert(pieces[1].stats.stamina==1/3 and pieces[3].normalizedStats.defense==11)
''')

    def test_common_link_fields_and_variant_fallbacks_are_exact(self):
        self.replay(r'''
local original = rating.GetPublishedFacts
function rating:GetPublishedFacts(key)
    if key=="900001" then return {key=key} end
    if key:match("^900001:") then return nil end
    return original(self,key)
end
for _, enchant in ipairs({"", "132", "00123"}) do
    for _, suffix in ipairs({":::::::::", "::1:::::::", "::11::1:28:99:::::", "::14::1:28:07:"}) do
        local link="|Hitem:900001:"..enchant..":::::::60:1"..suffix.."|h[Ring]|h|r"
        local key, stat, modifiers, rolled=rating:NormalizeLink(900001,link)
        assert(key=="900001" and rolled==false, key)
        assert(stat=="|Hitem:900001:0:0:0:0:0:::60:1"..suffix.."|h[Ring]|h|r",stat)
        assert(#modifiers==6 and modifiers[2]==enchant and modifiers[6]=="")
        assert(rating:GetOwnedCopyKey(900001,link)=="900001:"..(tonumber(enchant) or 0)..":0:0:0:0")
    end
end
local function read(suffix) return rating:NormalizeLink(900001, "item:900001::::::::60:1"..suffix) end
assert(read("::2:::::::")=="900001:0:0:2")
assert(read("::11::1:28:0:::::")=="900001:0:0:11:0:1:28")
assert(read("::1:1:14:::")=="900001:0:0:1:1:14")
assert(read("::1:2:14")==nil)
assert(rating:GetOwnedCopyKey(900001,"item:900001:100:23:34:45:56:-31:77")=="900001:-31:77:0:100:23:34:45:56")
''')

    def test_shared_steps_preserve_reserve_input_and_interrupted_consumer(self):
        self.replay(r'''
local job = rating:QueueWork(0,function() end)
local clock, now = debugprofilestop, 10
debugprofilestop=function() return now end
job.comparisonPhase, job.started, job.stepReserveMs = "score", 10, .08
job.deadline, job.frameDeadline, job.steps = 10.42, 10.42, 0
local function nextStep()
    local checkpoint = rating:GetWorkCheckpoint()
    checkpoint(.09)
    now=10.35
    checkpoint(.10)
    checkpoint(.11)
    checkpoint(.12)
    checkpoint(.13)
    return "complete"
end
local owner = coroutine.create(nextStep)
rating.work, rating.sharedComparisonThread = job, owner
local function advance(want)
    local ok, got = coroutine.resume(owner)
    assert(ok and got==want,tostring(got))
end
-- The first check fits. The next request must yield with its original reserve.
advance(.10)
assert(job.steps==1 and job.progress==1)
now, job.extendedComparison = 10, true
rating.comparisonInputAt=GetTime()
advance(.11)
rating.comparisonInputAt=nil
job.comparisonCallbackMs, job.comparisonOrdinaryBefore = .05, .38
rating.comparisonFrame={ordinary=.5}
advance(.12)
-- A different owner resuming a shared calculation must see its own budget.
local other=rating:QueueWork(0,function() end)
other.comparisonPhase, other.started, other.stepReserveMs = "score", 10, .08
other.deadline, other.frameDeadline, other.steps = 10.1, 10.1, 0
rating.work=other
advance(.13)
assert(other.steps==0 and job.steps==1)
advance("complete")
rating.work, rating.sharedComparisonThread, debugprofilestop=nil,nil,clock
''')

    def test_ordered_pair_preserves_sparse_loadouts_and_rebuilds_after_memo_rollover(self):
        self.replay(r'''
local scorer = addon.ForeverScoring
local context = rating:GetContext("Paladin", "Protection", "LEVELING", level, ui:GetOwnedSnapshot())
local function piece(id, amount, unknown)
    local facts = {id=id, stats={stamina=amount,haste_rating=amount}}
    return {facts=facts, item_link="item:"..id..(unknown and ":99999999" or "")}
end
local head, wrist = piece(990000, .125), piece(990001, 1, true)
local a,b,c = piece(990002, 7), piece(990003, 9), piece(990004, 14)
local n = 0
for _, slots in ipairs({{"Finger0","Finger1",11,12},{"Trinket0","Trinket1",13,14}}) do
    local gear = {Head=head, Wrist=wrist, Ranged=piece(990005, .2), Quiver2=piece(990006, .3)}
    local prefix = {[slots[3]]=true, [slots[4]]=true, gear=gear, pair={}}
    for _, pair in ipairs({{a,b},{b,a},{nil,c},{a},{c,b},{},{a,b}}) do
        gear[slots[1]],gear[slots[2]] = pair[1],pair[2]
        local total, uncertain, actual = rating:ReferenceLoadout(context, gear, nil, nil, prefix)
        local check, flags, cached = rating:ReferenceLoadout(context, gear)
        assert(check == total and cached == actual and flags == uncertain, "different ordered memo identity")
        -- Compare each result to the same request with a fresh memo and
        -- no prefix, including a sparse tail and an unrecognized enchant.
        local fresh = setmetatable({}, {__index=context})
        local full, expected, items = rating:ReferenceLoadout(fresh, gear)
        assert(total == full and uncertain[9] and actual.Quiver2 and actual[18])
        for slot, item in pairs(items) do
            assert(actual[slot] and item.id == actual[slot].id and expected[slot] == uncertain[slot])
        end
        for slot in pairs(actual) do assert(items[slot]) end
        n = n + 1
        if n % 7 == 4 then context.loadoutMemo.serial = 1024 end
    end
    assert(prefix.pair.memo == context.loadoutMemo and prefix.pair.fixed[1])
    assert(not prefix.pair.fixed[9] and not prefix.pair.fixed[slots[3]])
end
assert(n==14)
''')

    def test_prepared_pair_matches_full_effects_talents_sets_caps_and_fallbacks(self):
        self.replay(r'''
local s = addon.ForeverScoring
local full = s.ScoreLoadout
local function same(a,b)
    if type(a) ~= "table" then assert(a==b, tostring(a).." vs "..tostring(b)); return end
    assert(type(b) == "table")
    for k,v in pairs(a) do same(v,b[k]) end
    for k in pairs(b) do assert(a[k] ~= nil) end
end
local weights = {stamina=1.25, defense=2, hit_percent=9, armor=1, block_percent=3, frost_damage=7}
local operations = {
    {kind="scale",entry=1,stats={"stamina"},factors={.15}},
    {kind="convert",entry=2,from_stat="stamina",stats={"defense"},factors={.13}},
    {kind="add",entry=3,stats={"hit_percent"},factors={1},condition="shield"},
    {kind="efficiency",entry=4,stats={"armor"},factors={.1},min_level=55},
}
local model = {shield_block=true, caps={hit_percent=6}, reference_ranks={[1]=1,[2]=1,[3]=1},
    sets={{set_id=20,pieces=3,stats={stamina=17,defense=7}}},
    effect_benchmark={index=1,magic=1,physical=1,role="tank"}}
local ranks = {[1]=1,[2]=1,[3]=1,[4]=1}
local function timed(id, lock)
    return {kind="timed_stats", key="a"..id, label="test"..id, stats={defense=9, hit_percent=5},
        rates={1}, uptimes={.2}, trigger=lock and "use" or "struck", use_lockout=lock}
end
local gear, rings, n = {}, {}, 0
for i=1,18 do
    gear[i]={id=i,stats={stamina=i/3,armor=i,hit_rating=i,block_value=i*2},shield=i==17,
        set_id=(i==1 or i==7) and 20 or nil}
end
gear[13].effect_rules = {timed(13,20)}
for i=1,6 do rings[i]={id=100+i,stats={stamina=9/i,hit_rating=11*i,defense_rating=i}} end
rings[3].effect_rules={timed(3)}
rings[4].set_id=20
rings[5].unreadable_effects=true
rings[6].effect_rules={timed(6,20)}
local prefix = {[11]=true,[12]=true}
local function compare(level, build, scenario, ops, currentWeights, breakdown)
    local function run(fn,shared)
        return {fn(gear,currentWeights or weights,ops or operations,build or ranks,scenario or model,1,level,
            breakdown,nil,not breakdown,shared)}
    end
    same(run(s.ScoreLoadout,prefix),run(full,nil))
    n=n+1
end
gear[11],gear[12]=rings[1],rings[2]
compare(60)
local records=assert(prefix.effects)
local base=assert(records.left[false])
assert(base.states and #base.states==1 and base.applied[13].test13)
local pricing=assert(prefix.pricing)
for left=0,#rings do
    for right=0,#rings do
        gear[11],gear[12]=rings[left],rings[right]
        compare(60)
        compare(60,nil,nil,nil,nil,true)
    end
end
assert(prefix.pricing==pricing and prefix.effects==records and records.left[false]==base)
assert(records.left[rings[3]] and records.right[rings[3]] and not records.left[rings[6]])
gear[11],gear[12]=rings[1],rings[2]
compare(53)
compare(60,{[1]=1})
compare(60,nil,{caps={hit_percent=2}})
compare(60,nil,nil,nil,{defense=.5, armor=1})
compare(60,nil,nil,{{kind="scale",entry=1,schools={"frost_damage"},stats={},factors={.2}}})
assert(weights.frost_damage==7)
local slot=gear[13]
gear[13]=nil
compare(60)
gear[13]={id=33,stats={},effect_rules={timed(33)}}
compare(60)
gear[13],gear[17]=slot,nil
compare(60)
gear[16]={id=16,slot="Two Hand",stats={stamina=7},temporaryEnchant={seconds=3}}
compare(60)
prefix={[11]=true,[12]=true}
compare(60)
assert(prefix.effects==false)
gear[16]={id=16,slot="Two Hand",stats={stamina=7}}
gear[14]={id=14,stats={},effect_rules={timed(14,20)}}
prefix={[11]=true,[12]=true}
compare(60)
assert(prefix.effects==false)
assert(n==110)
''')

    def test_ordered_ring_prices_match_full_timed_scores_and_reject_couplings(self):
        self.replay(r'''
local scorer = addon.ForeverScoring
local function item(id, stats)
    return {id=id, stats=stats, normalizedStats=scorer.NormalizeStats(stats)}
end
local function same(a, b)
    if type(a) ~= "table" then assert(a == b, tostring(a).." vs "..tostring(b)); return end
    assert(type(b) == "table")
    for k, v in pairs(a) do same(v, b[k]) end
    for k in pairs(b) do assert(a[k] ~= nil) end
end
local weights = {stamina=2, defense=1.25, spell_damage=.71, agility=.65, crit_percent=11,
    strength=.41, intellect=.05, block_percent=5, block_value=.69, hit_percent=5}
local operations = {
    {entry=1, kind="scale", stats={"strength"}, factors={.1}},
    {entry=2, kind="scale", stats={"intellect"}, factors={.1}},
    {entry=3, kind="add", stats={"hit_percent"}, factors={1}, condition="shield"},
}
local ranks = {[1]=1, [2]=1, [3]=1}
local scenario = {shield_block=true, crit_shares={physical=.7, spell=.3}, intellect_crit={[60]=104},
    reference_ranks=ranks, reference_bonuses={defense=3}, caps={hit_percent=6, defense=9.5},
    agility_conversion={crit={[60]=540}, armor=2, attack_power=0, ranged_attack_power=0},
    sets={{set_id=10, pieces=2, stats={stamina=1.7, defense=.3, intellect=2.1}}},
    effect_benchmark={index=1, magic=1, physical=1, role="tank"}}
local gear, rings = {}, {}
for i=1,18 do
    gear[i] = item(i, {hit_rating=i, stamina=i/7, crit_percent=1/i, agility=i/10, block_value=2*i})
end
gear[1].set_id, gear[4].set_id, gear[17].shield = 10, 10, true
gear[13].effect_rules = {{kind="timed_stats", key="special", label="temporary", trigger="struck",
    rates={1}, uptimes={.23}, stats={stamina=.1, defense=2.9, crit_percent=.3, agility=1.2}}}
for i=1,6 do
    rings[i] = item(100+i, {stamina=1/i, strength=i/3, intellect=i/9, crit_percent=i/7, defense_rating=i})
end
rings[5] = item(105, {stamina=1e16, defense=5})
rings[6] = item(106, {agility=3.1, spell_damage=5.2})
local prefix = {[11]=true, [12]=true}
local function check(a, b, model, build, evidence)
    gear[11], gear[12] = a, b
    local function calculate(shared)
        local proof = evidence and {derived={}, sets={}, caps={}} or nil
        local result = {scorer.ScoreLoadout(gear, weights, build or operations, ranks, model or scenario,
            1, 60, evidence, proof, not evidence, shared)}
        return {result, proof}
    end
    same(calculate(prefix), calculate(nil))
end
for _, a in ipairs(rings) do
    for _, b in ipairs(rings) do check(a, b) end
end
local record = assert(prefix.effects.left[false])
local prices = assert(record.prices)
assert(#prices == 2 and prices[1].later.stamina and prices[2].later.crit_percent)
-- Unsupported changes and requests for explanation evidence must bypass
-- these stored contributions even when the effect cache still matches.
record.prices = setmetatable({}, {__index=function() error("reused an ineligible ring price") end})
check(rings[1], rings[2], nil, nil, true)
check(item(107, {hit_percent=1}), rings[2])
check(nil, rings[2])
check(rings[1], nil)
local coupled = item(108, {strength=4})
coupled.set_id = 10
check(coupled, rings[4])
gear[4] = item(24, {stamina=8})
check(rings[1], rings[2])
prefix = {[11]=true, [12]=true}
local convert = {{entry=1, kind="convert", from_stat="strength", stats={"defense"}, factors={.1}}}
check(rings[1], rings[2], nil, convert)
assert(not prefix.effects.left[false].prices)
''')

    def test_simultaneous_consumers_and_distinct_questions(self):
        from tests.test_forever_guide_performance import SETUP
        for owner, joiner in (("badge", "tooltip"), ("tooltip", "badge")):
            with self.subTest(owner=owner):
                self.replay(f'local owner, joiner = "{owner}", "{joiner}"\n' + r'''
GetBuildInfo = function() return "1.60.1", "71619" end
local context = rating:GetContext("Paladin","Retribution","LEVELING",49,ui:GetOwnedSnapshot())
local item = context.catalog.items["9479"]
local calls, parked, values = {}, false, {}
local scorer, scores = addon.ForeverScoring, 0
local score = scorer.ScoreLoadout
function scorer.ScoreLoadout(...)
    scores = scores + 1
    return score(...)
end
local function knownScore()
    return scorer.ScoreLoadout({[11]={stats={stamina=4}}}, {stamina=1}, {}, {}, {}, 1, 49)
end
local function verifyScores()
    assert(scores == 1, "expected one real loadout calculation")
end
local function ask(key)
    return rating:CompareOnce(context,item,"item:9479",key,nil,function()
        calls[key] = (calls[key] or 0) + 1
        if key=="owned" then
            parked = true
            coroutine.yield()
            return {delta=knownScore()}
        elseif key=="worn" then return {delta=-2}
        elseif key=="selected" then return {delta=-6} end
    end)
end
local function start(name)
    local job = {steps=0, checkpoint=coroutine.yield, badgePhase=name=="tooltip" and "hover" or nil,
        visibleBadge=name=="badge"}
    job.thread=coroutine.create(function() values[name]=ask("owned") end)
    return job
end
local function step(job)
    rating.work=job
    local ok, result=coroutine.resume(job.thread)
    rating.work=nil
    assert(ok,tostring(result))
end
local first=start(owner)
for i=1,10000 do
    step(first)
    if parked then break end
end
assert(parked and not values[owner])
local other=start(joiner)
for i=1,10000 do
    step(other)
    if values[joiner] then break end
end
assert(values[joiner].delta==4 and calls.owned==1)
for i=1,10000 do
    step(first)
    if values[owner] then break end
end
assert(values[owner]==values[joiner])
assert(ask("worn").delta==-2 and ask("selected").delta==-6)
assert(ask("absent")==nil and ask("absent")==nil and calls.absent==1)
rating:FlushCompletedComparisons()
assert(ask("owned")==values[owner] and calls.owned==1)
assert(ask("selected").delta==-6 and calls.selected==1 and calls.worn==1)
verifyScores()
assert(knownScore()==4)
local ok, reason = pcall(verifyScores)
assert(not ok and scores==2 and reason:find("expected one real loadout calculation",1,true))
''', setup=SETUP)

    def test_later_alt_detaches_on_reuse_and_hide(self):
        self.replay(r'''
H.equipped[11], H.equipped[12] = 900001, 900002
addon:GetAccountDB().profile.tooltips.compact = true
addon:GetCharacterDB().tooltipTalentSpecs[2] = "Retribution"
addon:RefreshTooltipPlayerContext()
ui:GetOwnedSnapshot()
local original, block, waiting = rating.CompareTooltipItem, true
function rating:CompareTooltipItem(context, item, ...)
    if item.facts.id==900003 and context.spec=="Retribution" then
        while block do waiting=true; coroutine.yield() end
    end
    return original(self, context, item, ...)
end
local tip = GameTooltip
showNative(tip,"item:900003")
for i=1,5 do H.now=H.now+1/20; H.tick() end
assert(waiting)
local state=assert(tip.__bigBisListState)
H.modifiers.alt=true
H.fireEvent("MODIFIER_STATE_CHANGED","LALT",1)
local detail=assert(state.primaryJob)
tip:Hide()
tip:Hide()
assert(detail.cancelled and not state.primaryJob and not state.expandPrimary)
showNative(tip,"item:900013")
block=false
H.settle()
assert(tip.__bigBisListState.itemId==900013 and tip.__bigBisListState.settled)
excludes(tip,"+5 points")
excludes(tip,"Bag ring replaces")
includes(tip,"Protection")
oneSection(tip)
''')

    def test_unreadable_defense_uses_permanent_evidence_only(self):
        self.replay(r'''
level=60
local set={set_id=4,pieces=2,stats={defense=5}}
local context={level=level,activeBuild={},referenceScenario={sets={set}},
    purpose={defense_reference={minimum_level=60,skill=440}}}
local ring={stats={defense_rating=13},set_id=4,procs={{stats={defense=170},chance=1,duration=10}}}
local loadout={[11]=ring,[12]={stats={defense=17},set_id=4}}
rating.sharedComparisonDefense={unavailable=true}
local protected,total,reference,permanent=rating:DefenseReference(context,{},loadout)
assert(not protected and not total and reference.skill==440 and permanent==35)
rating.sharedComparisonDefense={skill=300,modifier=105}
context.equipmentFacts={}
protected,total=rating:DefenseReference(context,{},loadout)
assert(protected and total==440)
loadout[12]=nil
protected,total=rating:DefenseReference(context,{},loadout)
assert(not protected and total==418 and ring.procs[1].stats.defense==170)
rating.sharedComparisonDefense=nil
''')
