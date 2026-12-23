from copy import deepcopy
import os
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
import unittest

from tools.forever_scoring_checks import find_lua51

from tools.forever_enhancement_catalog import (
    CANONICAL, OUTPUT, compatible, render_lua, resolve_enchant, runtime_payload, verify_catalog,
)
from tools.forever_enhancement_facts import FACTS
from tools.forever_enhancement_sources import MANIFEST, SNAPSHOT, review_changes
from tools.project import ROOT, load_json


class ForeverEnhancementCatalogTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.catalog = load_json(ROOT / CANONICAL)
        cls.facts = load_json(ROOT / FACTS)
        cls.roster = load_json(ROOT / MANIFEST)["enhancement_guide_sources"]
        cls.guides = load_json(ROOT / SNAPSHOT)

    def test_packaged_runtime_and_saved_enchant_choices(self):
        lua = find_lua51(None)
        if not lua:
            self.skipTest("Lua 5.1 executable unavailable")
        runtime = os.environ.get("BBL_FOREVER_RUNTIME_ROOT") or str(ROOT)
        for build in ("71427", "71619"):
            with self.subTest(build=build), TemporaryDirectory() as directory:
                self.check_enchant_choices(lua, runtime, directory, build)

    def check_enchant_choices(self, lua, runtime, directory, build):
        for mode in ("seed", "reload", "relog", "controls"):
            run = subprocess.run(
                [lua, "tests/replay_forever_enhancements.lua", runtime, mode, str(Path(directory) / "saved.lua"), "", build],
                cwd=ROOT, capture_output=True, encoding="utf-8", timeout=180,
            )
            self.assertEqual(run.returncode, 0, run.stdout + run.stderr)

    def test_exact_roster_and_equipment_crosscheck(self):
        self.assertEqual(len(self.roster), 28)
        self.assertEqual(len({profile.split("/")[0] for profile in self.roster}), 9)
        self.assertEqual(verify_catalog(self.catalog, self.roster), [])
        self.assertEqual(len(self.catalog["publisher_comparison"]), 27)
        self.assertEqual(self.catalog["equipment_crosscheck"]["matched_codes"], 486)
        self.assertEqual(self.catalog["equipment_crosscheck"]["gaps"], [])
        self.assertEqual(len(self.guides["equipment_crosscheck"]), 28)
        self.assertEqual(sum(len(row["outfits"]) for row in self.guides["equipment_crosscheck"].values()), 51)
        self.assertEqual(self.catalog["unresolved_claims"], [])

    def test_enchant_formula_scroll_service_and_effect_have_independent_identities(self):
        crusader = self.catalog["enchants"]["20034"]
        self.assertEqual(crusader["applied"], 1900)
        self.assertEqual(crusader["formula_items"], [16252])
        self.assertIn(273566, crusader["client_only_items"])
        self.assertEqual([r["type"] for r in crusader["sources"]], ["enchanter", "recipe"])
        self.assertEqual(resolve_enchant("item", 16252, self.facts), [resolve_enchant("spell", 20034, self.facts)[0]])
        self.assertEqual(resolve_enchant("item", 273566, self.facts), [resolve_enchant("spell", 20034, self.facts)[0]])
        self.assertEqual(resolve_enchant("spell", 20004, self.facts), [])
        self.assertEqual(resolve_enchant("spell", 20032, self.facts)[0]["applied"], 1898)

    def test_paladin_defensive_and_offensive_choices_are_independent(self):
        options = self.catalog["profiles"]["Paladin/Protection"]["enchants"]
        major = {(row["slot"], row["purpose"]): row["id"] for row in options if row["rank"] == "recommended"}
        for slot, defensive, offensive in (("Wrist", 1248665, 1220624), ("Main Hand", 23800, 20034),
                                            ("Off Hand", 20017, 16623), ("Neck", 1249060, 1249057)):
            self.assertEqual(major[slot, "survival"], defensive)
            self.assertEqual(major[slot, "offense"], offensive)
        shield = self.catalog["enchants"]["20017"]
        self.assertTrue(compatible(shield, {"class": 4, "subclass": 6, "inventory_type": 14}))
        self.assertFalse(compatible(shield, {"class": 2, "subclass": 7, "inventory_type": 22}))
        staff = self.catalog["enchants"]["1219580"]
        self.assertTrue(compatible(staff, {"class": 2, "subclass": 10, "inventory_type": 17}))
        self.assertFalse(compatible(staff, {"class": 2, "subclass": 7, "inventory_type": 21}))

    def test_newer_same_build_hotfix_updates_duration_and_reagents(self):
        self.assertEqual(self.catalog["client_build"], "1.60.1.71427")
        self.assertEqual(self.catalog["source_hotfix"], 115062)
        items = self.catalog["consumables"]
        self.assertEqual(items["13452"]["auras"][0]["seconds"], 3600)
        self.assertEqual(items["12820"]["auras"][0]["seconds"], 1800)
        titan_reagents = items["13510"]["recipes"][0]["reagents"][0]
        self.assertEqual(titan_reagents["basis"], "client_hotfix")
        self.assertEqual(dict(titan_reagents["reagents"])[8846], 20)
        self.assertEqual(dict(titan_reagents["reagents"])[13423], 6)

    def test_independent_buff_groups_and_reverse_indexes(self):
        items = self.catalog["consumables"]
        self.assertEqual(items["20750"]["exclusive"], "weapon:temporary")
        self.assertEqual(items["8928"]["exclusive"], "weapon:imbue")
        self.assertEqual(items["20750"]["weapon_rules"]["hands"], ["main_hand"])
        self.assertEqual(items["13603"]["exclusive"], "weapon:imbue")
        self.assertEqual(items["250081"]["exclusive"], "well_fed")
        self.assertFalse(items["12217"]["exclusive"])
        self.assertEqual(items["250329"]["bonuses"], ["health", "armor"])
        self.assertIn("elixir_crit", items["250337"]["bonuses"])
        indexes = runtime_payload(self.catalog)["indexes"]
        self.assertIn(20034, indexes["applied"]["1900"])
        self.assertIn(20750, indexes["weapon_effects"]["2627"])
        self.assertEqual(sorted(indexes["auras"]["17038"]), [12820, 246948])

    def test_verification_rejects_mutated_enchant_identity_and_stacking(self):
        changed = deepcopy(self.catalog)
        changed["profiles"]["Paladin/Protection"]["enchants"][0]["applied"] += 1
        changed["consumables"]["8928"]["exclusive"] = "weapon:temporary"
        errors = verify_catalog(changed, self.roster)
        self.assertTrue(any("incorrect applied enchant" in error for error in errors))
        self.assertTrue(any("wrong weapon replacement channel" in error for error in errors))

    def test_generated_lua_contains_only_published_runtime_data(self):
        payload = runtime_payload(self.catalog)
        self.assertNotIn("equipment_crosscheck", payload)
        self.assertEqual((ROOT / OUTPUT).read_text(encoding="utf-8"), render_lua(self.catalog))

    def test_publisher_failure_can_keep_the_previous_catalog(self):
        prior = next(row for row in self.guides["guides"] if row["profile"] == "Paladin/Protection"
                     and row["publisher"] == "Wowhead")
        gap = {"profile": prior["profile"], "publisher": prior["publisher"], "url": prior["url"],
               "http_status": 503, "reason": "Unavailable"}
        report = review_changes(self.guides, {}, [gap])
        self.assertEqual(report["changed"], [])
        self.assertEqual(report["retained"][0]["verified_revision"], prior["revision"])


if __name__ == "__main__":
    unittest.main()
