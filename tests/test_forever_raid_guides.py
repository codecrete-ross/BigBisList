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
        for field, value in (("phase", "PR"), ("publisher", "Method"), ("grade", "BiS"),
                             ("conditions", []), ("item", 279025), ("order", -1)):
            with self.subTest(field=field):
                bad = copy.deepcopy(evidence)
                page = bad["profiles"]["Paladin/Protection"]["Wowhead"]
                row = next(r for r in page["claims"] if r["item"] == 280941 and r["kind"] == "ranked")
                row[field] = value
                with self.assertRaises(ValueError):
                    compile_guides(bad)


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

    def test_raid_guide_controls(self):
        self.lua_run('dofile("tests/replay_forever_raid_guides.lua")(H, ui, addon, rating)',
                     guide.SETUP.replace("level, worn = 49", "level, worn = 60"))
