"""Forever tank armor coverage and the separate Threat recommendation."""

import subprocess
import unittest

from tests.test_addon_runtime_lua import find_lua51
from tools.forever_armor import TANK_ARMOR, recommended_armor
from tools.project import ADDON_DIR, dataset_json


class ForeverTankArmorTests(unittest.TestCase):
    def test_reviewed_rankings_obey_the_armor_cutoff_and_cover_both_factions(self):
        stats = {row["id"]: row for row in dataset_json("forever", "item_stats")["item_stats"]}
        lists = dataset_json("forever", "bis_lists")["lists"]
        for row in lists:
            required = recommended_armor(row["class"], row["spec"], 60, row["slot"])
            if required:
                self.assertTrue(row["items"])
                self.assertTrue(all(stats[item["item_id"]]["armor_type"] == required for item in row["items"]))
            if row["spec"] == "Protection" and row["slot"] == "Waist":
                self.assertEqual({item["item_id"] for item in row["items"]}, {13142, 13502})
                for item in row["items"]:
                    self.assertEqual({source["side"] for source in stats[item["item_id"]]["sources"]}, {"Both"})
        self.assertEqual(set(TANK_ARMOR["specs"]), {"Druid/Feral tank", "Paladin/Protection", "Warrior/Protection"})

    def test_live_packed_rankings_and_threat_comparisons(self):
        lua = find_lua51()
        if not lua:
            self.skipTest("Lua 5.1 is unavailable")
        script = r'''
local H = dofile("tests/lua_ui_harness.lua")
local ui = H.load("forever", true)
local rating = BigBiSList.ForeverGearRating
assert(BigBiSListData.guide_index, "Expected the generated Guide index")
local function item(id, slot, armor, points, defense)
    return {id=id, key=tostring(id), name="Armor fixture "..id, slot=slot, level=1,
        armor_type=armor, stats={armor=200, attack_power=points, defense=defense}, effects={}}
end
local function get(class, spec, level)
    return assert(rating:GetGuideContext(class, spec, level==60 and "PR" or "LEVELING", level,
        class=="Druid" and "Night Elf" or "Human", "Alliance"))
end
for _, class in ipairs({"Warrior","Paladin","Druid"}) do
    local spec = class=="Druid" and "Feral tank" or "Protection"
    for _, level in ipairs({39,40,60}) do
        local context = get(class, spec, level)
        local wanted = class=="Druid" and "Leather" or level==39 and "Mail" or "Plate"
        local n = 0
        for _, slot in ipairs({"Head","Shoulder","Chest","Wrist","Hands","Waist","Legs","Feet"}) do
            for _, armor in ipairs({"Cloth","Leather","Mail","Plate"}) do
                assert((rating:GetReferenceCandidate(context, item(1,slot,armor,40),slot)~=nil)==(armor==wanted),
                    class.."/"..level.."/"..slot.."/"..armor)
            end
            rating:PackedLevelEntries(context, slot, level, function(entry)
                assert(entry.item.armor_type==wanted, class.."/"..level.."/"..entry.item.name)
                n = n + 1
            end)
        end
        assert(n > 0, "The packed tank profile has no tested ranks")
        for _, test in ipairs({{"Back","Cloth"},{"Ring",nil},{"Trinket",nil}}) do
            assert(rating:GetReferenceCandidate(context,item(2,test[1],test[2],4),test[1]))
        end
        local druid = class=="Druid"
        local weapon = item(3,druid and "Two Hand" or "One Hand",nil,4)
        weapon.weapon_subtype = druid and "Staff" or "Mace"
        assert(rating:GetReferenceCandidate(context,weapon,druid and "Two Hand" or "Main Hand"))
        if class~="Druid" then
            assert(rating:GetReferenceCandidate(context,item(4,"Off Hand","Shield",4),"Off Hand"))
        end
        local relic = class=="Druid" and "Idol" or class=="Paladin" and "Libram"
        if level==60 and relic then assert(rating:GetReferenceCandidate(context,item(7,relic,nil,4),relic)) end
    end
end
for _, class in ipairs({"Warrior","Paladin"}) do
    local function at(level) return get(class,"Protection",level) end
    local lo, hi = rating:GetReferenceWindow(at(35),at(59),item(4,"Waist","Mail",10),"Waist",at)
    assert(lo==35 and hi==39)
    for _, id in ipairs({13142,13502}) do
        assert(rating:GetPackedGuideEntry(at(60),"Waist",tostring(id)))
    end
end
assert(rating:GetReferenceCandidate(get("Paladin","Holy",60),item(5,"Waist","Cloth",10),"Waist"))
assert(rating:GetReferenceCandidate(get("Warrior","Arms",60),item(6,"Waist","Mail",10),"Waist"))
assert(rating:GetReferenceCandidate(get("Druid","Balance",60),item(7,"Waist","Cloth",10),"Waist"))

local function instance(facts, state)
    return {facts=facts, entry={item_id=facts.id}, item_link="item:"..facts.id, key=facts.key, state=state}
end
local function context(class, level, platePoints, wornMailPoints, unreadable, defense)
    local result = {}
    for k,v in pairs(get(class,"Protection",level)) do result[k]=v end
    result.guide = nil
    result.weights, result.referenceScenario = {attack_power=1}, {}
    result.purpose = {id="threat", label="Threat", defense_reference=defense and {skill=305,minimum_level=60}}
    result.inScope, result.ownedFacts, result.ownedLoadouts = {}, {}, {}
    result.owned = {unreadableEquipmentSlots=unreadable and {Waist=true} or {}}
    result.equipmentFacts, result.pending, result.ownedCopies, result.unresolvedCopies = {}, {}, {}, {}
    local plate = platePoints and instance(item(81,"Waist","Plate",platePoints,defense and 5 or nil),wornMailPoints and "bank" or "equipped")
    local worn = wornMailPoints and instance(item(82,"Waist","Mail",wornMailPoints),"equipped") or plate
    if plate then result.ownedCopies[#result.ownedCopies+1] = plate end
    if worn and worn~=plate then result.ownedCopies[#result.ownedCopies+1] = worn end
    result.equipmentFacts.Waist = worn
    return result
end

for _, class in ipairs({"Warrior","Paladin"}) do
    for _, level in ipairs({40,60}) do
        local function compare(points, plate, worn, unreadable, defense)
            local ctx = context(class,level,plate,worn,unreadable,defense)
            local mail = instance(item(91,"Waist","Mail",points))
            local advice, pending = rating:GetTankMailThreat(ctx,mail,false)
            return advice, pending, ctx, mail
        end
        assert(not compare(51.99,40))
        assert(not compare(72,60), "Twelve points did not also meet the relative cutoff")
        assert(not compare(52,nil,20), "An empty Plate slot qualified")
        assert(not compare(52,40,53), "Advice did not beat the currently worn Mail")
        local _, status = compare(52,40,nil,true)
        assert(status=="unavailable")
        if level==60 then assert(not compare(65,40,nil,false,true), "Defense loss qualified") end
        local advice, _, ctx, mail = compare(52,40,30)
        assert(advice and rating:GetUpgradeStrength(advice)==5 and advice.replacements[1].key=="81")
        local result = rating:CompareTooltipItem(ctx,mail,false,nil,true,{quest=true})
        assert(result.threatAdvice and not rating:ReliableGain(result) and not result.equipNow and not result.placement.rank)
        assert(rating:PurposeAdvice(result)=="Threat-only upgrade")
        assert(rating:GetEquippedPlacement(ctx,"Waist",{"Waist"}).item.armor_type=="Mail")
    end
end
local current = BigBiSList:GetCharacterDB()
current.guideComparisons = {version=6, views={old={}}, comparisons={}}
assert(not rating:HasSavedViews(), "Old-policy saved advice was accepted")
assert(#H.errors == 0, table.concat(H.errors, "\n"))
'''
        result = subprocess.run([lua, "-"], cwd=ADDON_DIR, input=script, capture_output=True, encoding="utf-8", timeout=120)
        self.assertEqual(result.returncode, 0, result.stderr or result.stdout)


if __name__ == "__main__":
    unittest.main()
