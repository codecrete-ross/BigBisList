"""Purpose contracts: independent baselines and an auditable 140-context policy."""
import subprocess
import unittest

from tests.test_addon_runtime_lua import find_lua51
from tests.test_forever_tooltips import FIXTURE
from tools.forever_comparison import reference_profiles
from tools.forever_purposes import purpose_models, SURVIVAL
from tools.forever_stats import weight_review
from tools.forever_stats import hit_points
from tools.forever_scoring import read_model
from tools.generate_lua import lua_value
from tools.project import ADDON_DIR, dataset_json


class ForeverPurposeTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.lua = find_lua51()
        if not cls.lua:
            raise RuntimeError("Forever purpose checks require Lua 5.1")

    def test_every_profile_has_five_reviewed_contexts_and_bounded_projections(self):
        policy = dataset_json("forever", "purpose_review")
        review = weight_review()["profiles"]
        references = reference_profiles(dataset_json("forever", "leveling_rules"))
        self.assertEqual(set(policy["profiles"]), set(review))
        self.assertEqual(sum(len(row["contexts"]) for row in policy["profiles"].values()), 140)
        for name, reference in references.items():
            record = policy["profiles"][name]
            self.assertTrue(record["priority_url"].startswith("https://"))
            for mode in ("leveling", "pre_raid"):
                bands = reference[mode]["weights"] if mode == "leveling" else [[60, 60, reference[mode]["weights"]]]
                models = purpose_models(name, mode, bands, review[name])
                self.assertTrue(models, name)
                for model in models:
                    for low, high, weights in model["weights"]:
                        self.assertTrue(any(value > 0 for value in weights.values()), (name, mode, model["id"]))
                        if model["id"] == "threat":
                            self.assertIn("block_percent", weights)
                            self.assertTrue(all(weights.get(stat, 0) == 0 for stat in SURVIVAL - {"block_percent", "block_value"}))
                            self.assertTrue(all(value >= 0 for value in weights.values()))
                            if mode == "pre_raid":
                                for stat in ("block_percent", "block_value"):
                                    self.assertEqual(weights[stat], max(0, review[name]["alternative_weights"][0].get(stat, 0)))
                        if model["id"] == "survival":
                            self.assertEqual(weights.get("spell_power", 0), 0)
                            self.assertEqual(weights.get("dps", 0), 0)
                        if mode == "leveling" and model["id"] == "threat":
                            source = next(values for start, end, values in bands if start == low)
                            self.assertEqual(weights.get("spell_power"), source.get("spell_power"))

    def test_owned_items_each_keep_their_own_purpose_baseline(self):
        code = r'''
slots[#slots+1] = "Feet"
local function boots(id, name, stamina, power)
    gear(id, name, "Feet", stamina)
    rows[tostring(id)][5].spell_power = power
end
boots(901001, "Survival boots", 20, 0)
boots(901002, "Threat boots", 10, 20)
boots(901003, "Threat upgrade", 15, 30)
boots(901004, "Both upgrade", 30, 30)
boots(901005, "Neither upgrade", 5, 5)
local owned = {equippedSlots = {Feet = {item_id=901001, item_link="item:901001"}},
    gearStatLinks = {bag = {item_id=901002, item_link="item:901002", state="bag"}}}
local context = rating:GetContext("Paladin", "Protection", "LEVELING", 47, owned)
context.referenceScenario.purpose_models = {
    {id="survival", label="Survival", weights={{1,59,{stamina=1}}}, confidence="estimate"},
    {id="threat", label="Threat", weights={{1,59,{spell_power=1}}}, confidence="estimate"},
}
local function compare(id)
    local candidate = rating:GetTooltipItem(id, "item:"..id)
    return rating:CompareTooltipItem(context, candidate, false, nil, true, {})
end
local one = compare(901003)
assert(#one.purposes == 2)
assert(one.purposes[1].baseline[1].facts.id == 901001 and one.purposes[1].delta == -5)
assert(one.purposes[2].baseline[1].facts.id == 901002 and one.purposes[2].delta == 10)
assert(one.purpose.id == "threat" and one.purposeTradeoff and rating:ReliableGain(one))
assert(rating:PurposeAdvice(one):find("Threat upgrade over Threat boots",1,true))
local rowText=ui:GearRowText({today=rating:PurposeAdvice(one),swap=one,tone="gain"},{},240)
assert(rowText == "Threat upgrade" and not rowText:find("Survival boots",1,true),
    "a single-line row hid its threat upgrade behind the survival loss")
local both, neither = compare(901004), compare(901005)
assert(both.purposes[1].delta == 10 and both.purposes[2].delta == 10 and not both.purposeTradeoff)
assert(neither.purposes[1].delta == -15 and neither.purposes[2].delta == -15 and not rating:ReliableGain(neither))
local held = rating:GetHeldComparison(context, context.ownedFacts["901001"])
assert(held.purposes[1].relation == "best_owned" and held.purposes[2].relation == "downgrade")
assert(rating:PurposeAdvice(held):find("Best you own for survival",1,true))
local exact = context.ownedFacts["901001"].facts
rating:SaveOpportunity(context,exact,"exact-purpose-action",held)
local restored=assert(rating:ReadSavedOpportunity(context,exact,"exact-purpose-action"))
assert(#restored.purposes==2 and restored.purposes[1].baseline[1].facts.id==901001)
assert(restored.purposes[2].baseline[1].facts.id==901002 and restored.purposes[2].delta==held.purposes[2].delta)
-- An explicitly selected equipped comparison must retain that exact item in
-- every purpose, even though another owned item is better for threat.
local explicit=rating:CompareTooltipItem(context,rating:GetTooltipItem(901003,"item:901003"),true,nil,true,{physical="Feet",slot="Feet",live=false})
assert(explicit.purposes[1].baseline[1].facts.id==901001)
assert(explicit.purposes[2].baseline[1].facts.id==901001 and explicit.purposes[2].delta==30)
local survival={result=both}
local threat={result=one}
-- These two rewards have different winners. Cross-purpose points cannot pick
-- one universal reward, even when their scales differ by orders of magnitude.
survival.result.purposes[1].delta=1000; survival.result.purposes[1].result.delta=1000
survival.result.purposes[2].delta=2; survival.result.purposes[2].result.delta=2
assert(rating:RankPurposeRewards({survival,threat}))
assert(not survival.bestChoice and not threat.bestChoice)
assert(survival.bestPurposes[1]=="Survival" and threat.bestPurposes[1]=="Threat")
assert(#H.errors == 0, table.concat(H.errors,"\n"))
'''
        result = subprocess.run([self.lua, "-"], cwd=ADDON_DIR, input=FIXTURE + code,
                                encoding="utf-8", capture_output=True, timeout=60)
        self.assertEqual(result.returncode, 0, result.stderr or result.stdout)

    def test_healer_keeps_mana_and_throughput_baselines_separately(self):
        code = r'''
local function shoulders(id,name,stats)
    return {id=id,key=tostring(id),name=name,slot="Shoulder",level=50,armor_type="Cloth",stats=stats}
end
local mana=shoulders(901101,"Mana shoulders",{mp5=20})
local healing=shoulders(901102,"Healing shoulders",{healing_power=15})
local candidate=shoulders(901103,"Stronger healing shoulders",{healing_power=20})
local context=rating:GetContext("Priest","Holy","LEVELING",55,{})
context.equipmentFacts.Shoulder={key=tostring(mana.id),entry={item_id=mana.id},facts=mana,item_link="item:"..mana.id,state="equipped"}
context.ownedFacts[tostring(mana.id)]=context.equipmentFacts.Shoulder
context.ownedFacts[tostring(healing.id)]={key=tostring(healing.id),entry={item_id=healing.id},facts=healing,item_link="item:"..healing.id,state="bank"}
context.ownedCopies={context.ownedFacts[tostring(mana.id)],context.ownedFacts[tostring(healing.id)]}
local result=rating:GetOwnedOpportunity(context,candidate,"item:"..candidate.id,false)
assert(#result.purposes==2)
assert(result.purposes[1].id=="sustained" and result.purposes[1].baseline[1].facts.id==mana.id)
assert(result.purposes[2].id=="throughput" and result.purposes[2].baseline[1].facts.id==healing.id)
assert(result.purposes[1].delta<0 and result.purposes[2].delta>0)
assert(rating:PurposeAdvice(result):find("Throughput upgrade",1,true))
'''
        result = subprocess.run([self.lua, "-"], cwd=ADDON_DIR,
                                input="local fullCatalog=true\n" + FIXTURE + code,
                                encoding="utf-8", capture_output=True, timeout=60)
        self.assertEqual(result.returncode, 0, result.stderr or result.stdout)

    def test_all_140_contexts_follow_role_mechanics_after_talents_and_rating_conversion(self):
        # These are qualitative mechanic checks, not numerical calibration:
        # stamina improves tank survival; attack/spell power improves its attack
        # channel; healing power improves healing; armor is not direct output.
        # Sources are the per-profile priorities and client-table rating units
        # recorded in stat_weight_review, independent of our coefficient ratios.
        model, _ = read_model()
        review = weight_review()["profiles"]
        cases = []
        for name, source in review.items():
            for mode in ("leveling", "pre_raid"):
                fixtures = model["approvals"][name + "/" + mode]["validation"]["fixtures"]
                seen = set()
                for fixture in fixtures:
                    level = fixture["level"]
                    if level in seen:
                        continue
                    seen.add(level)
                    cases.append({"name": name, "mode": mode, "role": source["role"],
                                  "level": level, "ranks": fixture["ranks"], "race": fixture["race_id"]})
        self.assertEqual(len(cases), 140)
        script = r'''
local scoring=addon.ForeverScoring
for _,case in ipairs(cases) do
    local profile=BigBiSListData.character_scoring.profiles[case.name]
    local base=profile.scenarios[case.mode]
    local ranks={}
    for entry,rank in pairs(case.ranks) do ranks[tonumber(entry)]=rank end
    local checked=0
    for _,purpose in ipairs(base.purpose_models) do
        local weights
        for _,band in ipairs(purpose.weights) do
            if case.level>=band[1] and case.level<=band[2] then weights=band[3];break end
        end
        if weights then
            checked=checked+1
            local scenario={}
            for k,v in pairs(base) do scenario[k]=v end
            scenario.enemy_level_delta=purpose.enemy_level_delta
            scenario.shield_block=purpose.shield_block
            if purpose.expertise_curve then scenario.expertise_curve=purpose.expertise_curve end
            local function value(stats,selectedRanks)
                return scoring.ScoreLoadout({[1]={id=1,stats=stats},[17]={id=2,shield=true,stats={block_value=55}}},
                    weights,profile.operations,selectedRanks or ranks,scenario,case.race,case.level)
            end
            local empty=value({})
            local signal=purpose.id=='survival' and 'stamina'
                or case.role=='healer' and 'healing_power'
                or (case.role=='caster' or case.name=='Paladin/Protection'
                    or case.name=='Druid/Feral dps' and case.level<10) and 'spell_power'
                or case.role=='ranged' and 'ranged_attack_power' or 'attack_power'
            assert(value({[signal]=10})>empty,case.name..'/'..case.level..'/'..purpose.id..'/'..signal)
            if purpose.id~='survival' then
                assert(math.abs(value({armor=100})-empty)<.000001,'armor became direct output: '..case.name)
            end
            assert(math.abs(value({hit_rating=10})-value({hit_percent=1}))<.000001,'hit rating units: '..case.name)
            assert(math.abs(value({crit_rating=14})-value({crit_percent=1}))<.000001,'crit rating units: '..case.name)
            for _,talents in ipairs({ranks,{}}) do
                local without=value({},talents)
                for _,stat in ipairs({'stamina','strength','agility','intellect','spirit','armor','bonus_armor',
                    'attack_power','spell_power','healing_power','mp5','defense','block_value'}) do
                    assert(value({[stat]=10},talents)>=without-.000001,
                        'negative effective marginal: '..case.name..'/'..case.level..'/'..purpose.id..'/'..stat)
                end
            end
            if case.name=='Warrior/Protection' and case.mode=='pre_raid' and purpose.id=='threat' then
                assert(value({block_value=10})>empty,'Shield Slam lost its measured Block Value contribution')
            end
        end
    end
    assert(checked>0 or case.name=='Druid/Feral tank' and case.level<10,'missing purpose: '..case.name)
end
'''
        result = subprocess.run([self.lua, "-"], cwd=ADDON_DIR,
                                input="local fullCatalog=true\n" + FIXTURE + "\nlocal cases=" + lua_value(cases) + script,
                                encoding="utf-8", capture_output=True, timeout=60)
        self.assertEqual(result.returncode, 0, result.stderr or result.stdout)

    def test_each_purpose_respects_unique_pairs_and_two_hand_replacements(self):
        code = r'''
rows["900006"][5].spell_power=20
rows["900001"][5].spell_power=10
rows["900003"][5].spell_power=30
local owned={equippedSlots={Finger1={item_id=900006,item_link="item:900006"},
    Finger2={item_id=900001,item_link="item:900001"},MainHand={item_id=900007,item_link="item:900007"},
    OffHand={item_id=900008,item_link="item:900008"}},
    gearStatLinks={unique={item_id=900006,item_link="item:900006",state="bag"}}}
local context=rating:GetContext("Paladin","Protection","LEVELING",47,owned)
context.referenceScenario.purpose_models={
    {id="survival",label="Survival",weights={{1,59,{stamina=1}}}},
    {id="threat",label="Threat",weights={{1,59,{spell_power=1,stamina=.1}}}}}
local pair=rating:CompareTooltipItem(context,rating:GetTooltipItem(900003,"item:900003"),false,nil,true,{})
for _,purpose in ipairs(pair.purposes) do
    assert(#purpose.baseline==2)
    local unique=0
    for _,piece in ipairs(purpose.baseline) do if piece.facts.id==900006 then unique=unique+1 end end
    assert(unique==1,"the same unique item occupied both baseline slots")
end
local weapon=rating:CompareTooltipItem(context,rating:GetTooltipItem(900009,"item:900009"),true,nil,true,{live=false})
for _,purpose in ipairs(weapon.purposes) do
    assert(#purpose.replacements==2 and purpose.result.comparisonTrace.after.OffHand==nil)
    assert(purpose.delta<0,"a two-handed weapon failed to displace the off hand")
end
'''
        result = subprocess.run([self.lua,"-"],cwd=ADDON_DIR,input=FIXTURE+code,
                                encoding="utf-8",capture_output=True,timeout=60)
        self.assertEqual(result.returncode,0,result.stderr or result.stdout)

    def test_dungeon_hit_reference_and_raid_defense_guard_are_scoped(self):
        # Published attack-table equations: +2 levels gives 6% physical and
        # spell miss with trained weapon skill, versus 5%/4% at equal level.
        for channel, boss, ordinary in [("melee", 8, 5), ("spell", 17, 4)]:
            curve = [{"channel": channel, "segments": [[boss, 1]]}]
            self.assertEqual(hit_points({"hit_percent": 10}, curve, 56), ordinary)
            self.assertEqual(hit_points({"hit_percent": 10}, curve, 56, enemy_delta=2), 6)
        code = r'''
slots[#slots+1] = "Feet"
gear(901001,"Defense boots","Feet",20); rows["901001"][5].defense=140
gear(901002,"Threat boots","Feet",10); rows["901002"][5].defense=130; rows["901002"][5].spell_power=30
local owned={equippedSlots={Feet={item_id=901001,item_link="item:901001"}}}
local context=rating:GetContext("Paladin","Protection","PR",60,owned)
context.referenceScenario.purpose_models={{id="threat",label="Threat",confidence="estimate",
    weights={{1,60,{spell_power=1}}},defense_reference={skill=440,minimum_level=60,enemy_level=63}}}
local candidate=rating:GetTooltipItem(901002,"item:901002")
local result=rating:CompareTooltipItem(context,candidate,false,nil,true,{})
assert(result.delta == 30 and result.conditional and result.defenseWarning and not result.equipNow)
assert(not rating:ReliableGain(result))
local purpose=rating:GetPurposeContexts(context)[1]
purpose.level=56
assert(rating:DefenseReference(purpose,purpose.equipmentFacts)==nil,"leveling inherited the endgame target")
'''
        result = subprocess.run([self.lua, "-"], cwd=ADDON_DIR, input=FIXTURE + code,
                                encoding="utf-8", capture_output=True, timeout=60)
        self.assertEqual(result.returncode, 0, result.stderr or result.stdout)

    def test_defense_requirement_includes_permanent_sets_but_not_temporary_procs(self):
        code = r'''
local set={key="defense-fixture",name="Defense set",bonuses={{pieces=2,stats={defense=10}}}}
local old={id=901201,key="901201",name="Set boots",slot="Feet",level=60,armor_type="Plate",
    stats={armor=300,defense=130},effect_set=set}
local partner={id=901202,key="901202",name="Set chest",slot="Chest",level=60,armor_type="Plate",
    stats={armor=500},effect_set=set}
local candidate={id=901203,key="901203",name="Threat boots",slot="Feet",level=60,armor_type="Plate",
    stats={armor=300,defense=130,spell_power=30}}
local context=rating:GetContext("Paladin","Protection","PR",60,{})
for slot,facts in pairs({Feet=old,Chest=partner}) do
    local instance={key=facts.key,entry={item_id=facts.id},facts=facts,item_link="item:"..facts.id,state="equipped"}
    context.equipmentFacts[slot]=instance
    context.ownedFacts[facts.key]=instance
    context.ownedCopies[#context.ownedCopies+1]=instance
end
local purpose=rating:GetPurposeContexts(context)[2]
local safe,before=rating:DefenseReference(purpose,purpose.equipmentFacts)
assert(safe and before==440,"the active permanent set bonus must count toward Defense")
local result=rating:GetGuideSwap(context,candidate,"Feet","Feet","item:"..candidate.id)
assert(result.defenseWarning and result.conditional and not result.equipNow,"breaking the Defense set must qualify the upgrade")
local after={Feet={facts=candidate},Chest={facts=partner}}
candidate.effect_rules={{kind="timed_stats",trigger="use",stats={defense=100},duration=20}}
local safeAfter,total=rating:DefenseReference(purpose,after)
assert(not safeAfter and total==430,"temporary Defense cannot satisfy a permanent requirement")
-- The live skill already includes the equipped set. Subtract the same full
-- permanent equipment contribution before evaluating another outfit.
purpose.activeBuild={}
UnitDefense=function() return 300,140 end
safeAfter,total=rating:DefenseReference(purpose,after)
assert(not safeAfter and total==430,"live set Defense was counted twice")
'''
        result = subprocess.run([self.lua, "-"], cwd=ADDON_DIR,
                                input="local fullCatalog=true\n" + FIXTURE + code,
                                encoding="utf-8", capture_output=True, timeout=60)
        self.assertEqual(result.returncode, 0, result.stderr or result.stdout)

    def test_threat_does_not_inherit_the_survival_block_fallback(self):
        name = "Paladin/Protection"
        reference = reference_profiles(dataset_json("forever", "leveling_rules"))[name]
        models = purpose_models(name,"leveling",reference["leveling"]["weights"],weight_review()["profiles"][name])
        script = r'''
local context=rating:GetContext("Paladin","Protection","LEVELING",55,{equippedSlots={}})
context.referenceScenario.purpose_models=models
local survival,threat=unpack(rating:GetPurposeContexts(context))
assert(threat.weights.block_percent==0 and survival.referenceScenario.shield_block)
local scoring=addon.ForeverScoring
local before={[17]={id=1,shield=true,slot="Off Hand",stats={block_value=55}}}
local after={[17]={id=1,shield=true,slot="Off Hand",stats={block_value=55,block_percent=2}}}
local function gain(p)
 return scoring.ScoreLoadout(after,p.weights,{}, {},p.referenceScenario,1,55)
    - scoring.ScoreLoadout(before,p.weights,{}, {},p.referenceScenario,1,55)
end
assert(gain(survival)==10 and gain(threat)==0,"a physical survival term leaked into threat")
'''
        result=subprocess.run([self.lua,"-"],cwd=ADDON_DIR,
                              input="local fullCatalog=true\n"+FIXTURE+"\nlocal models="+lua_value(models)+script,
                              encoding="utf-8",capture_output=True,timeout=60)
        self.assertEqual(result.returncode,0,result.stderr or result.stdout)

    def test_exact_defender_boots_use_the_leveling_and_boss_models_separately(self):
        name = "Paladin/Protection"
        review = weight_review()["profiles"][name]
        reference = reference_profiles(dataset_json("forever", "leveling_rules"))[name]
        models = {"LEVELING": purpose_models(name, "leveling", reference["leveling"]["weights"], review),
                  "PR": purpose_models(name, "pre_raid", [[60,60,reference["pre_raid"]["weights"]]], review)}
        code = r'''
local link="item:10131::::::::56:1486::1:1:12754:1:28:5238:::::"
local defender=rating:GetTooltipItem(10131,link)
assert(defender.facts.stats.defense==4 and defender.facts.stats.spell_power==6 and defender.facts.stats.armor==330)
local shield=rating:GetTooltipItem(12021,"item:12021")
assert(shield.facts.stats.armor==390 and shield.facts.stats.stamina==15 and shield.facts.stats.strength==12)
local owned={equippedSlots={Feet={item_id=12021,item_link="item:12021"}},
    gearStatLinks={defender={item_id=10131,item_link=link,state="bag"}}}
for _,phase in ipairs({"LEVELING","PR"}) do
    local context=rating:GetContext("Paladin","Protection",phase,phase=="PR" and 60 or 56,owned)
    context.referenceScenario.purpose_models=models[phase]
    local result=rating:GetHeldComparison(context,context.ownedFacts[defender.key])
    assert(result.purposes[1].baseline[1].facts.id==12021)
    assert(result.purposes[1].delta < 0,"the six spell power must not count as survival")
    if phase=="PR" then
        assert(result.purposes[2].relation=="best_owned" and result.purposes[2].baseline[1].facts.id==10131)
    else
        assert(result.purposes[2].baseline[1].facts.id==12021 and result.purposes[2].delta < 0,
            "the documented leveling estimate must not silently import a level-60 threat derivative")
    end
end
-- The same boots become a constrained choice if the Defender suffix supplies
-- the four Defense needed to reach the documented raid reference.
local thresholdOwned={equippedSlots={Feet={item_id=10131,item_link=link}},
    gearStatLinks={sabatons={item_id=12021,item_link="item:12021",state="bag"}}}
local threshold=rating:GetContext("Paladin","Protection","PR",60,thresholdOwned)
threshold.referenceScenario.purpose_models=models.PR
threshold.equipmentFacts.Chest={entry={item_id=901900},facts={id=901900,stats={defense=136}}}
local constrained=rating:GetHeldComparison(threshold,threshold.ownedFacts["12021"])
assert(constrained.purposes[1].baseline[1].facts.id==10131,"the legal reference lost critical-strike protection")
assert(constrained.defenseWarning and constrained.conditional and not rating:ReliableGain(constrained))
assert(not constrained.equipNow,"raw survival points overrode the defensive requirement")
local selected = assert(rating:ForPurpose(threshold, "survival"))
local wornSwap = assert(rating:GetGuideSwap(selected, threshold.ownedFacts["12021"].facts, "Feet", "Feet", "item:12021"))
assert(wornSwap.conditional and wornSwap.defenseWarning, "selected-purpose comparison lost the equipped Defense threshold")
assert(wornSwap.purpose.id == "survival")
local exact = threshold.ownedFacts["12021"].facts
local threat = assert(rating:ForPurpose(selected, "threat"))
rating:SaveOpportunity(selected,exact,"view-swap",wornSwap)
assert(not rating:ReadSavedOpportunity(threat,exact,"view-swap"),"saved Survival result leaked into Threat")
local other = assert(rating:GetGuideSwap(threat,exact,"Feet","Feet","item:12021"))
rating:SaveOpportunity(threat,exact,"view-swap",other)
local back = assert(rating:ReadSavedOpportunity(selected,exact,"view-swap"))
assert(back.purpose.id == "survival" and back.comparisonTrace.context.endgameBase)
assert(rating:ReadSavedOpportunity(threat,exact,"view-swap").purpose.id == "threat")
'''
        result = subprocess.run([self.lua, "-"], cwd=ADDON_DIR,
                                input="local fullCatalog=true\n"+FIXTURE+"\nlocal models="+lua_value(models)+code,
                                encoding="utf-8",capture_output=True,timeout=60)
        self.assertEqual(result.returncode,0,result.stderr or result.stdout)


if __name__ == "__main__":
    unittest.main()
