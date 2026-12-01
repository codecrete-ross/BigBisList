"""The independent winner intake must fail when required evidence is absent."""
import unittest

from tools.forever_guide_sources import SNAPSHOT
from tools.forever_item_winners import FIXTURES, QUALIFICATIONS, coverage, guide_evidence, matched_outfits
from tools.forever_stats import published_build_review
from tools.project import ROOT, dataset_json, load_json


class ForeverItemWinnersTests(unittest.TestCase):
    def test_removed_holdout_blocks_both_published_builds(self):
        fixture = load_json(ROOT / FIXTURES)
        fixture["guide_cases"] = [case for case in fixture["guide_cases"] if not case.get("holdout")]
        _, issues = coverage(fixture, load_json(ROOT / QUALIFICATIONS), published_build_review()["profiles"],
                             dataset_json("forever", "stat_arithmetic_review"))
        self.assertEqual(len(issues), 2)
        self.assertTrue(all("missing independent mixed-stat winner or holdout" in error for error in issues))

    def test_winner_evidence_reopens_changed_guide_revision(self):
        fixture = load_json(ROOT / FIXTURES)
        source = load_json(ROOT / SNAPSHOT)
        wowhead = next(row for row in source["sources"] if row["profile"] == "Warlock/Demonology"
                       and row["publisher"] == "Wowhead")
        wowhead["revision"] = "2026-12-01T12:00:00-08:00"
        issues = guide_evidence(fixture["guide_cases"], published_build_review()["profiles"], source)
        self.assertTrue(any("published build weights need review" in issue for issue in issues), issues)

    def test_swapping_case_order_cannot_disguise_a_reused_holdout(self):
        fixture = load_json(ROOT / FIXTURES)
        original = fixture["guide_cases"][0]
        fixture["guide_cases"] = [original, {**original, "id": "duplicate-pair", "holdout": True,
                                             "items": original["items"][::-1]}]
        _, issues = coverage(fixture, load_json(ROOT / QUALIFICATIONS), published_build_review()["profiles"],
                             dataset_json("forever", "stat_arithmetic_review"))
        self.assertTrue(any("holdout reused for calibration" in issue for issue in issues), issues)

    def test_source_outfit_replays_use_exact_link_modifier_ids(self):
        fixture = load_json(ROOT / FIXTURES)
        outfits = matched_outfits(load_json(ROOT / SNAPSHOT), published_build_review()["profiles"],
                                  fixture["planner_enchants"]["spell_to_modifier"])["Warlock/Demonology"]
        fire, shadow = outfits["fire-imp"], outfits["shadow-bolt"]
        self.assertEqual(fire[16], "item:280082:8211")
        self.assertEqual((fire[10], shadow[10]), ("item:18408:931", "item:18407:931"))
        self.assertNotEqual(fire[7], shadow[7])
