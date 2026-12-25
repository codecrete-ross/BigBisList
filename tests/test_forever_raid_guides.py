"""Publisher evidence, tier separation and exact runtime projections."""
import copy
from collections import Counter
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from tools.forever_raid_guides import compile_guides, read_snapshot, resolve_phase, compare_sections, intake
from tools.forever_guide_sources import sources
from tests import test_forever_guide_performance as guide, test_forever_preparation as preparation


class RaidGuideEvidence(unittest.TestCase):
    def test_reviewed_earlier_grants_are_not_lost_with_a_missing_guide_link(self):
        guides = compile_guides(read_snapshot())
        expected = {"17713", "22002", "22008", "22013", "22060", "22061", "22069", "22077", "22089"}
        self.assertFalse(expected - guides["routes"].keys())
        for key in expected:
            paths = guides["routes"][key]
            self.assertTrue(all(path["verified"] and not path["new"] for path in paths))
        self.assertEqual({route["source"]["primary_source"]["quest_id"] for route in guides["routes"]["22013"]},
                         {9000, 9008})
        self.assertEqual(guides["routes"]["17713"][0]["encounter"], "Princess Theradras")
        self.assertNotIn("226997", guides["routes"])
        self.assertNotIn("22091", guides["items"])
        self.assertNotIn("226997", guides["items"])

    def test_scoped_phase(self):
        self.assertEqual(resolve_phase("Phase 1", "Chest", ["Pre-BiS"]), "PR")
        self.assertEqual(resolve_phase("Phase 1", "Chest", ["Defensive"]), "raid-1")
        self.assertIsNone(resolve_phase("Unknown", "Chest", []))
        self.assertIsNone(resolve_phase("Phase 2", "Tier 1", []))

    def test_publisher_output_and_mutations(self):
        evidence = read_snapshot()
        result = compile_guides(evidence)
        self.assertEqual(set(result["profiles"]), set(sources()))
        for profile, publishers in result["profiles"].items():
            self.assertEqual(set(publishers), set(sources()[profile]))
            for publisher, page in publishers.items():
                self.assertTrue(page["claims"] or page["gap"])
                self.assertTrue(page["coverage"])
        pal = result["profiles"]["Paladin/Protection"]
        rows = pal["Wowhead"]["claims"]
        picks = [(row["item"], row["grade"]) for row in rows if row["slot"] == "Chest" and row["kind"] == "ranked"]
        self.assertEqual(picks[:2], [(280941, "BiS Defensive"), (280928, "BiS Offensive")])
        for publisher in ("Icy Veins", "Method"):
            self.assertTrue(any(r["item"] == 280928 and r["kind"] == "outfit" for r in pal[publisher]["claims"]))
            self.assertFalse(any(r["item"] == 279025 for r in pal[publisher]["claims"]))
        bad = copy.deepcopy(evidence)
        bad["items"]["280941"]["native_check"] = {"armor": 1}
        with self.assertRaises(ValueError):
            compile_guides(bad)
        for field, value in (("phase", "PR"), ("publisher", "Method"), ("grade", "BiS"),
                             ("conditions", []), ("item", 279025), ("order", -1)):
            with self.subTest(field=field):
                bad = copy.deepcopy(evidence)
                page = bad["profiles"]["Paladin/Protection"]["Wowhead"]
                row = next(r for r in page["claims"] if r["item"] == 280941 and r["kind"] == "ranked")
                row[field] = value
                with self.assertRaises(ValueError):
                    compile_guides(bad)


    def test_native_extension_is_bound_to_the_reviewed_rows(self):
        from tools.forever_published_gear import digest
        evidence = read_snapshot()
        self.assertTrue(compile_guides(evidence)["nativeBuilds"]["71619"])
        evidence["items"]["278500"]["native_check"]["armor"] += 1
        evidence["item_review"] = digest([evidence["client"], evidence["items"]])
        with self.assertRaisesRegex(ValueError, "Recheck exact native"):
            compile_guides(evidence)

    def test_independent_section_recovery(self):
        baseline = read_snapshot()
        with TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "link-observations.json").write_text("{")
            incoming = intake(root, root)
        key = "Paladin/Protection"
        original = baseline["profiles"][key]["Wowhead"]
        current = copy.deepcopy(original)
        changed = next(iter(current["sections"]))
        current["sections"].pop(changed)
        incoming["profiles"][key]["Wowhead"] = current
        report = compare_sections(baseline, incoming)
        self.assertEqual(len(report["unavailable"]), 83)
        self.assertEqual(report["changed"][0]["sections"], [changed])
        self.assertTrue(any(row["retained"].get(changed) == original["sections"][changed]
                            and row["status"] == "review" for row in report["pages"]))
        self.assertIn("item/280941", report["links"])

    def test_partial_and_paired_outfits(self):
        pages = compile_guides(read_snapshot())["profiles"]
        self.assertTrue(pages["Mage/Frost"]["Icy Veins"]["outfits"][0]["partial"])
        for page in pages["Paladin/Protection"].values():
            for outfit in page["outfits"]:
                pieces = [c for c in page["claims"] if c.get("outfit") == outfit["number"]]
                self.assertEqual(sorted(c["positions"][0] for c in pieces if c["slot"] == "Ring"), [11, 12])
                self.assertEqual(sorted(c["positions"][0] for c in pieces if c["slot"] == "Trinket"), [13, 14])
        self.assertTrue(any(c.get("choice") for c in pages["Priest/Holy"]["Method"]["claims"]))


class RaidPlayerReplay(unittest.TestCase):
    lua_run = guide.ForeverGuidePerformanceTests.lua_run

    @classmethod
    def setUpClass(cls):
        guide.ForeverGuidePerformanceTests.setUpClass()
        cls.lua = guide.ForeverGuidePerformanceTests.lua

    def test_pre_raid_claim_ids_select_exact_planner_rows(self):
        self.lua_run("""
local seen, checked = {}, {}
for class, specs in pairs(BigBiSListData.published_gear.profiles) do
    for spec, phases in pairs(specs) do
        for slot, rows in pairs(phases.PR or {}) do
            for _, row in ipairs(rows) do
                local key = row.source .. "/" .. row.id
                assert(not seen[key], "duplicate published claim " .. key)
                seen[key] = true
                if row.kind == "planner" and not row.faction then
                    local result = rating:GetPublishedSituations(class, spec, "PR", row.item,
                        row.link, nil, row, slot, row.positions and row.positions[1])
                    assert(result and result.selection == row, "wrong planner selection " .. key)
                    checked[row.item] = true
                end
            end
        end
    end
end
assert(checked[19321] and checked[22334], "Missing planner and ranked overlap controls")
""")

    def test_earlier_path_survives_provisional_alternative(self):
        self.lua_run(r"""
local tier = BigBiSListData.runtime_indexes.raid
local earlier = assert(tier.guides.routes["17713"])
tier.routes["17713"] = {{verified=false, new=true, method="drop", activity="Unverified raid"}}
assert(addon:RaidConfirmed("17713"), "earlier grant masked by tentative alternative")
local paths = addon:RaidAcquisitionPaths("17713")
assert(#paths==2 and paths[1]==earlier[1] and not paths[2].verified)
assert(not addon:RaidConfirmed("17713:9") and not addon:RaidConfirmed("228166"))
assert(not addon:RaidConfirmed("279025"))
""")

    def test_wowhead_assertions_and_token_distinction(self):
        self.lua_run(r"""
local tier = BigBiSListData.runtime_indexes.raid
local function brief(key)
    return assert(ui:AcquisitionBrief(key,"item:" .. key), tostring(key))
end
assert(brief(19325):find("Gaelden Hammersmith",1,true))
assert(brief(19325):find("Grunnda Wolfheart",1,true))
assert(brief(19325):find("Exalted",1,true))
local faction=addon.GetPlayerFactionName
for side,npc in pairs({Alliance="Gaelden Hammersmith",Horde="Grunnda Wolfheart"}) do
    addon.GetPlayerFactionName=function() return side end
    local compact=ui:AcquisitionBrief(19325,"item:19325",true)
    assert(compact:find(npc,1,true) and compact:find("Exalted",1,true))
    assert(brief(19325):match("^[^\n]+")==compact)
    local quest=ui:AcquisitionBrief(13965,"item:13965",true)
    local expected=side=="Horde" and "For The Horde!" or "General Drakkisath's Demise"
    assert(quest:find(expected,1,true) and quest:find(" · "..side,1,true),quest)
    assert(not brief(13965):find("General Drakkisath's Demise · Blackrock Spire · Horde",1,true))
    local paired=ui:AcquisitionBrief(226882,"item:226882",true)
    assert(paired:find(side=="Alliance" and "Ironforge" or "Orgrimmar",1,true),paired)
end
addon.GetPlayerFactionName=faction
assert(brief(12462):find("Sunken Temple",1,true) and not brief(12462):find("Conflicting"))
assert(brief(278607):find("Barrow Deeps",1,true) and not brief(278607):find("Conflicting"))
local mixed=ui:AcquisitionBrief(278435,"item:278435",true)
assert(mixed:find("Conflicting zone",1,true) and mixed:find("\n",1,true))
assert(brief(272407):find("Pix Xizzix",1,true) and not brief(272407):find("In Dreams",1,true))
assert(brief(10009):find("Tailoring",1,true))
assert(brief(280928):find("Conflicting token or direct drop",1,true))
assert(brief(280941):find("Valdrus Blackthorne",1,true))
assert(not addon:RaidConfirmed("280928") and not addon:RaidConfirmed("279025"))
assert(not addon:RaidConfirmed("228166"))
assert(not ui:AcquisitionBrief(11662,"item:11662::::::1"))
for key, actor in pairs({[11662]="Ok'thor the Breaker",[11735]="Hurley Blackbreath",
    [11669]="Golem Lord Argelmach",[11726]="Gorosh the Dervish"}) do
    assert(brief(key):find(actor,1,true))
    assert(addon:RaidConfirmed(tostring(key)))
    local path = addon:RaidAcquisitionPaths(tostring(key))[1]
    assert(path.verified and not path.new)
    if path.wowhead then assert(not addon:RaidAccessOptions(path)) end
end
""")

    def test_raid_sources_follow_the_player_after_route_filters(self):
        for faction in ("Alliance", "Horde"):
            setup = guide.SETUP.replace("level, worn = 49", "level, worn = 60")
            setup = setup.replace("Paladin", "Warrior").replace("PALADIN", "WARRIOR").replace("Retribution", "Fury")
            if faction == "Horde":
                setup = setup.replace("Alliance","Horde").replace("Human","Orc").replace("HUMAN","ORC")
            self.lua_run(r"""
local side=addon:GetPlayerFactionName()
assert(side=="%s" and side==UnitFactionGroup("player"))
addon:SetContentMode("endgame")
addon:SetSelection("Warrior","Fury","raid-1","By Slot")
ui:Open(); H.settle()
ui:ChooseRaidGuide("Wowhead","slots")
local function lookup(key,query)
    ui:ClearFilters()
    ui:SetFilter("search",query or key); H.settle()
    for _,entry in ipairs((ui.renderModel.sourceModel or ui.renderModel).entries) do
        if entry.data and entry.data.stat_identity==key then return entry.data end
    end
    error("Missing Tier 1 identity "..key)
end
do
    local expected = side=="Alliance" and "General Drakkisath's Demise" or "For The Horde!"
    local seller = side=="Alliance" and "Gaelden Hammersmith" or "Grunnda Wolfheart"
    for key,name in pairs({["13965"]=expected,["19325"]=seller}) do
        local row=lookup(key)
        local source=ui:GetRowAcquisitionDisplay(row)
        assert(source:find(name,1,true),"List showed "..source.." for "..side)
        assert(row.discoveryRoute:match("^[^\n]+"):find(name,1,true),row.discoveryRoute)
        local saved={item_id=tonumber(key),item_link="item:"..key}
        ui:ApplyRaidWishlist({saved},ui:GetSelection())
        assert(saved.discoveryRoute:match("^[^\n]+"):find(name,1,true),saved.discoveryRoute)
        assert(not addon:RaidAccessOptions(row.raidRoute))
    end
    local other = side=="Alliance" and "Grunnda Wolfheart" or "Gaelden Hammersmith"
    local row=lookup("19325",other)
    assert(row.raidRoute.encounter==other, "Explicit source filter was ignored: "..tostring(ui:GetFilters().search).." / "..row.discoveryRoute)
end
""" % faction, setup)

    def test_soulforge_tooltip_recycled_across_identities(self):
        from tests.test_forever_tooltips import ForeverTooltipTests
        ForeverTooltipTests.setUpClass()
        ForeverTooltipTests().lua_run("""
level=60
addon:RefreshTooltipPlayerContext()
for _, tip in ipairs({GameTooltip, ItemRefTooltip}) do
    showNative(tip, "item:22091"); H.settle()
    includes(tip,"Deliana"); includes(tip,"Lightforge Breastplate"); oneSection(tip)
    showNative(tip, "item:226997"); H.settle()
    includes(tip,"No verified Forever grant"); excludes(tip,"Deliana"); oneSection(tip)
    showNative(tip, "item:10090"); H.settle()
    excludes(tip,"Deliana"); excludes(tip,"No verified Forever grant")
end
""", full_catalog=True)

    def test_soulforge_search_and_progress(self):
        self.lua_run(r"""
level = 60
addon:RefreshTooltipPlayerContext()
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "raid-1", "By Slot")
ui:Open(); H.settle()
local function search(query)
    ui:SetFilter("search",query); H.settle()
    local rows = {}
    for _,entry in ipairs((ui.renderModel.sourceModel or ui.renderModel).entries) do
        if entry.data then rows[entry.data.item_id] = entry.data end
    end
    return rows
end
local rows = search("Soulforge Helm")
local helm, other = assert(rows[22091], "missing reviewed helm"), assert(rows[226997], "missing second helm")
assert(not helm.raidClaim and not other.raidClaim and not helm.published_pick and not other.published_pick)
assert(helm.raidRoute.source.primary_source.quest_id==9002 and not helm.raidRoute.new)
assert(other.discoveryPending and not other.raidRoute and not other.discoveryRoute:find("9002"))
assert(not search("item:226997")[22091] and not search("22091")[226997])
local function read()
    return assert(ui:AcquisitionBrief(22091, "item:22091"))
end
C_QuestLog = {}
assert(read():find("Back to the Beginning") and not read():find("Take Lightforge"))
C_QuestLog.IsQuestFlaggedCompleted = function() return false end
C_QuestLog.IsOnQuest = function() return false end
assert(read():find("Back to the Beginning"))
C_QuestLog.IsOnQuest = function(id) return id==9002 end
C_QuestLog.IsComplete = function(id) return id==9002 end
assert(read():find("Take Lightforge Helm and Lightforge Breastplate to Deliana in Ironforge (43.5, 52.6). Both pieces will be consumed.",1,true))
assert(read():find("Soulforge Breastplate") and read():find("Soulforge Helm"))
assert(not ui:AcquisitionBrief(226997, "item:226997"):find("Deliana"))
assert(not ui:AcquisitionBrief(22091, "item:226997"))
local source
for _,frame in ipairs(ui.activeRenderFrames) do
    if frame.boundData and frame.boundData.item_id==22091 then
        source=frame.cellHovers.acquisition or frame.cellHovers.source
    end
end
assert(source and source:IsVisible(),"Soulforge Helm has no clickable source")
source:GetScript("OnMouseUp")(source,"LeftButton"); H.settle()
assert(ui:IsInspectorVisible() and ui.detailsCompareButton.boundData.item_id==22091)
assert(ui.detailsOffsets.route==0 and ui.detailsScroll:GetVerticalScroll()==0,
    "source shortcut skipped the selected acquisition")
assert(ui.detailsWidgetPools.text[1].title:GetText()=="Acquisition")
ui.detailsBackButton:Click(); H.settle()
rows = search("Soulforge Helm")
for _,id in ipairs({22091,226997}) do
    ui:ShowInspectorFor(id,rows[id],"phase"); H.settle()
    ui.detailsCompareButton:Click(); H.settle()
    local found = {}
    for _,row in ipairs(ui.slotComparison.rows) do found[row.item_id]=row end
    assert(found[22091] and found[226997] and not found[226997].published_pick)
    ui:CloseSlotComparison(); H.settle()
    assert(ui.selectedItemId==id)
    ui.detailsSaveButton:Click(); H.settle()
    assert(ui:IsWishlisted(rows[id]))
    ui.detailsBackButton:Click(); H.settle()
end
ui:SetTab("Wishlist"); H.settle()
local found = {}
for _,e in ipairs(ui.renderModel.entries) do if e.data then found[e.data.item_id]=e.data end end
assert(found[22091] and found[22091].raidRoute.source.primary_source.quest_id==9002)
assert(found[226997] and found[226997].discoveryPending and not found[226997].raidRoute)
level=57; addon:RefreshTooltipPlayerContext()
assert(read():find("58") and not read():find("Take Lightforge"))
level=60; addon:RefreshTooltipPlayerContext()
UnitFactionGroup=function() return "Horde" end
assert(read():find("Alliance") and not read():find("Take Lightforge"))
""")

    def test_all_packaged_claims(self):
        expected = Counter()
        for profile, pages in read_snapshot()["profiles"].items():
            for publisher, page in pages.items():
                prefix = [profile, publisher, page["url"], page["revision"]]
                expected[tuple(prefix)] += 1
                for index, row in enumerate(page["claims"], 1):
                    expected[tuple(prefix + [str(index), row["identity"], row["link"], row["slot"], row["grade"],
                        row["kind"], str(row["order"]), str(row.get("outfit", "")), row.get("faction", ""),
                        ",".join(map(str, row["positions"])), "|".join(row.get("conditions", [])),
                        ",".join(map(str, row.get("token", [])))])] += 1
        actual = preparation.ForeverPreparationTests.lua_run(self, r"""
for profile,pages in pairs(BigBiSListData.runtime_indexes.raid.guides.profiles) do
    local class, spec = profile:match("^([^/]+)/(.+)$")
    for publisher,page in pairs(pages) do
        local prefix = table.concat({profile,publisher,page.url,page.revision},"\t")
        print(prefix)
        for key,entries in pairs(addon:RaidGuideClaims(class,spec,publisher)) do
            for _,entry in ipairs(entries) do
                assert(entry.phase == "raid-1" and entry.publisher == publisher and entry.identity == key)
                print(table.concat({prefix,entry.id,key,entry.link,entry.slot,entry.grade,entry.kind,entry.order,
                    entry.outfit or "", entry.faction or "", table.concat(entry.positions,","),
                    table.concat(entry.conditions or {},"|"), table.concat(entry.token or {},",")},"\t"))
            end
        end
    end
end
""")
        found = Counter(tuple(row.split("\t")) for row in actual.splitlines())
        self.assertFalse(expected - found, list((expected - found).items())[:2])
        self.assertFalse(found - expected, list((found - expected).items())[:2])

    def test_fresh_raid_save(self):
        setup = guide.SETUP.replace("level, worn = 49", "level, worn = 60")
        open_view = """
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Protection", "raid-1", "By Slot")
ui:Open(); H.settle()
local scope = assert(ui.currentWorkspaceTarget.request.upgradeScope)
"""
        run = preparation.ForeverPreparationTests.lua_run
        saved = run(self, open_view + """
ui.checkUpgradesButton:Click(); H.settle()
assert(scope.results["13177"].delta > 0)
assert(addon:GetCharacterDB().guideComparisons.views[scope.key])
""" + preparation.SERIALIZE, setup)
        for publisher in ("Wowhead", "Method"):
            with self.subTest(publisher=publisher):
                run(self, "addon:GetCharacterDB().guideComparisons = " + saved
                    + '\naddon:GetCharacterDB().raidPublishers = {["raid-1"]="' + publisher + '"}\n'
                    + open_view + """
assert(scope.results["13177"] and scope.results["13177"].delta > 0, "lost saved raid result")
local compare = rating.CompareTooltipItem
rating.CompareTooltipItem = function(self, context, candidate, ...)
    assert(candidate.key ~= "13177", "repeated an already saved score")
    return compare(self, context, candidate, ...)
end
ui.checkUpgradesButton:Click(); H.settle()
assert(not scope.job)
""", setup)

    def test_raid_scores_survive_presentation_and_route_revision(self):
        # Hold the loaded recommendations fixed across the route revision.
        # A new publication rebuilds views even if it can reuse numbers.
        setup = guide.SETUP.replace("level, worn = 49", "level, worn = 60")
        setup += """
GetBuildInfo = function() return "1.60.1", "71619" end
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Protection", "raid-1", "By Slot")
local function show()
    ui:Open(); H.settle()
    return assert(ui.currentWorkspaceTarget.request.upgradeScope)
end
"""
        run = preparation.ForeverPreparationTests.lua_run
        saved = run(self, """
BigBiSListData.guide_index.generation = "acf1c8d077237cf6afab422a7a164168d11ffadd1b2bfd45aef38121523e5e0e"
BigBiSListData.runtime_indexes.discovery_revision = "b2c4f630530a8ef657b39b22cc9d7b8abe36f85c256067816d433b0c01c2b2cf"
assert(#BigBiSListData.published_gear.comparison_signature == 64)
local scope = show()
ui.checkUpgradesButton:Click(); H.settle()
assert(scope.results["13177"].delta > 0)
assert(addon:GetCharacterDB().guideComparisons.views[scope.key])
""" + preparation.SERIALIZE, setup)
        restore = "addon:GetCharacterDB().guideComparisons = " + saved + chr(10)
        run(self, restore + """
local compare = rating.CompareTooltipItem
rating.CompareTooltipItem = function(self, context, candidate, ...)
    assert(candidate.key ~= "13177", "already checked this item")
    return compare(self, context, candidate, ...)
end
local scope = show()
assert(scope.results["13177"] and scope.results["13177"].delta > 0, "lost source-only result")
assert(scope.facts == BigBiSListData.runtime_indexes.discovery_revision)
ui.checkUpgradesButton:Click(); H.settle()
assert(not scope.job)
""", setup)
        for change in ('BigBiSListData.guide_index.generation = "unrecognized"',
                       'BigBiSListData.published_gear.signature = string.rep("b", 64); '
                       'BigBiSListData.published_gear.comparison_signature = string.rep("a", 64)',
                       'GetBuildInfo = function() return "1.60.1", "71427" end',
                       'addon.ForeverScoring.adviceModelRevision = "changed"'):
            with self.subTest(change=change):
                run(self, restore + change + """
assert(not show().results["13177"], "restored an incompatible verdict")
""", setup)

    def test_dual_raid_results_survive_reload_without_borrowing_the_other_role(self):
        run = preparation.ForeverPreparationTests.lua_run
        setup = guide.SETUP.replace("level, worn = 49", "level, worn = 60")
        start = """
addon:SetContentMode("endgame")
addon:SetSelection("Paladin","Protection","raid-1","By Slot")
ui:Open(); H.settle()
ui:SetBrowsePurpose("threat"); H.settle()
ui:SetBrowsePurpose("survival"); H.settle()
local scope=ui.currentWorkspaceTarget.request.upgradeScope
assert(ui.currentWorkspaceTarget.filters.purpose=="both")
"""
        saved = run(self, start + """
ui.checkUpgradesButton:Click(); H.settle()
local result=assert(scope.results["13177"])
assert(not result.delta and result.purposes.survival>0 and result.purposes.threat>0
    and result.purposes.survival~=result.purposes.threat)
local partial=assert(scope.results["19321"]).purposes
assert(partial.survival>0 and not partial.threat)
assert(addon:GetCharacterDB().guideComparisons.views[scope.key])
""" + preparation.SERIALIZE, setup)
        run(self, "addon:GetCharacterDB().guideComparisons = " + saved + "\n" + start + """
local result=assert(scope.results["13177"],"missing saved dual result")
assert(not result.delta and result.purposes.survival>0 and result.purposes.threat>0
    and result.purposes.survival~=result.purposes.threat)
local partial=assert(scope.results["19321"]).purposes
assert(partial.survival>0 and not partial.threat)
local original=rating.CompareTooltipItem
function rating:CompareTooltipItem(context,item,...)
    assert(item.key~="13177" and item.key~="19321","dual result was rescored")
    return original(self,context,item,...)
end
ui.checkUpgradesButton:Click(); H.settle()
assert(not scope.job and scope.results["13177"]==result)
ui:SetBrowsePurpose("survival"); H.settle()
local other=ui.currentWorkspaceTarget.request.upgradeScope
assert(other.key~=scope.key and not other.results["13177"],"dual result leaked to Threat")
""", setup)

    def test_resume_partial_results_in_a_fresh_process(self):
        run = preparation.ForeverPreparationTests.lua_run
        setup = guide.SETUP.replace("level, worn = 49", "level, worn = 60")
        start = """
addon:SetContentMode("endgame")
addon:SetSelection("Paladin","Protection","raid-1","By Slot")
ui:Open(); H.settle()
local scope = assert(ui.currentWorkspaceTarget.request.upgradeScope)
"""
        saved = run(self, start + """
local clock, elapsed = debugprofilestop, 0
debugprofilestop = function() elapsed = elapsed + .002; return elapsed end
ui.checkUpgradesButton:Click()
for n=1,300 do
    H.now=H.now+1/60; H.tick()
    if next(scope.results) then break end
end
assert(scope.job and next(scope.results) and scope.done < #scope.rows)
ui.checkUpgradesButton:Click()
debugprofilestop = clock
H.settle()
assert(not scope.job and addon:GetCharacterDB().guideComparisons.views[scope.key])
""" + preparation.SERIALIZE, setup)
        run(self, "addon:GetCharacterDB().guideComparisons = " + saved + "\n" + start + """
local done, resumed = {}, 0
for key in pairs(scope.results) do done[key]=true end
assert(next(done), "partial scores missing at first restored publication")
local compare = rating.CompareTooltipItem
rating.CompareTooltipItem = function(self, context, item, ...)
    assert(not done[item.key], "repeated a retained score")
    resumed = resumed + 1
    return compare(self, context, item, ...)
end
ui.checkUpgradesButton:Click(); H.settle()
assert(resumed>0 and not scope.job and scope.done==#scope.rows)
""", setup)

    def test_live_stat_agreement_required(self):
        self.lua_run(r"""
addon:SetContentMode("endgame")
addon:SetSelection("Paladin","Protection","raid-1","By Slot")
local tier = BigBiSListData.runtime_indexes.raid
local checked = tier.guides.native
assert(not checked["280941"] and not checked["280928"] and not checked["279025"])
assert(checked["278500"] and checked["278500"].armor==846)
local current, unique = "71427", false
GetBuildInfo = function() return "1.60.1", current end
local attributes = {ITEM_MOD_STRENGTH_SHORT=26, ITEM_MOD_STAMINA_SHORT=23, ITEM_MOD_INTELLECT_SHORT=16,
    ITEM_MOD_ARMOR_SHORT=846, ITEM_MOD_EXPERTISE_RATING_SHORT=12, ITEM_MOD_HOLY_DAMAGE_DONE_SHORT=24}
C_Item = {
    GetItemInfo = function() return "Convergence Plate", "item:278500", 4, 75, 60 end,
    GetItemInfoInstant = function() return 278500, "Armor", "Plate", "INVTYPE_CHEST", 1, 4, 4 end,
    GetItemStats = function() return attributes end,
    GetItemUniquenessByID = function() return unique end,
}
C_TooltipInfo = {GetHyperlink=function() return {lines={}} end}
local function observe()
    rating.native = {}
    return addon.ForeverItemDisplays:ReviewedComparisonFacts(278500, "item:278500")
end
local facts = assert(observe(), "complete native stats rejected")
assert(facts.native and facts.stats.strength==26 and facts.stats.armor==846)
local row = {class="Paladin",spec="Protection",slot="Chest",item_id=278500,stat_identity="278500",
    item_link="item:278500",phase="raid-1"}
local swap = assert(ui:RaidSwap(row,ui:GetOwnedSnapshot(),true), "legal native swap omitted")
assert(type(swap.delta)=="number")
attributes.ITEM_MOD_HOLY_DAMAGE_DONE_SHORT=nil
assert(not observe(), "partial stats reached the scorer")
attributes.ITEM_MOD_HOLY_DAMAGE_DONE_SHORT=24
current="71619"
assert(observe(), "unchanged exact native item lost on verified build")
current="71542"
assert(not observe(), "unsupported export accepted")
current="71427"
unique=nil
local waiting, status=observe()
assert(not waiting and status=="loading")
unique=false
C_TooltipInfo.GetHyperlink=function() return {lines={{leftText="Use: Unknown power"}}} end
assert(not observe(), "an unknown effect reached the scorer")
""", guide.SETUP.replace("level, worn = 49", "level, worn = 60"))

    def test_raid_guide_controls(self):
        self.lua_run('dofile("tests/replay_forever_raid_guides.lua")(H, ui, addon, rating)',
                     guide.SETUP.replace("level, worn = 49", "level, worn = 60"))
