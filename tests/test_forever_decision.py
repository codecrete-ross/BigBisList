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

    def test_later_alt_uses_completed_primary_while_second_spec_is_parked(self):
        self.replay(r'''
H.equipped[11], H.equipped[12] = 900001, 900002
addon:GetAccountDB().profile.tooltips.compact = true
addon:GetCharacterDB().tooltipTalentSpecs[2] = "Retribution"
addon:RefreshTooltipPlayerContext()
ui:GetOwnedSnapshot()
local compare, primary, waiting, parked = rating.CompareTooltipItem, 0, true
function rating:CompareTooltipItem(context, ...)
    if context.spec == "Protection" then primary = primary + 1
    else
        while waiting do parked = true; coroutine.yield() end
    end
    return compare(self, context, ...)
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
''')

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
