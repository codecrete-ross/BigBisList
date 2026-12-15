from copy import deepcopy
import unittest
from unittest.mock import patch

from tools.generate_lua import render_spec_guides
from tools.project import dataset_json


class SpecGuideSourceTests(unittest.TestCase):
    def test_populated_leveling_priority_flows_from_wowhead_review_to_the_package(self):
        review = deepcopy(dataset_json("forever", "stat_advice_review"))
        priority = review["profiles"]["Shaman/Enhancement"]["leveling_priority"]["wowhead"]
        original = priority["priority"]
        self.assertIn(original, render_spec_guides())
        priority["priority"] = "Fixture wording for the revised Enhancement mana and talent guidance."

        def inputs(flavor, name):
            return review if name == "stat_advice_review" else dataset_json(flavor, name)

        with patch("tools.forever_spec_guides.dataset_json", side_effect=inputs):
            revised = render_spec_guides()
        self.assertIn(priority["priority"], revised)
        self.assertNotIn(original, revised)

    def test_compact_panel_preserves_context_and_leading_groups(self):
        from tools.forever_spec_guides import compact_priority, compile_spec_guides

        profiles = compile_spec_guides()
        self.assertEqual(len(profiles), 28)
        for name, profile in profiles.items():
            with self.subTest(spec=name):
                for rule in profile["panel"]["leveling"].values():
                    self.assertFalse(rule.get("ordered"))
                    self.assertTrue(rule["groups"][0])
                for purpose, row in profile["panel"]["pre_raid"].items():
                    text = " ".join(row["groups"] + row.get("extra", []))
                    for _, cap, *scope in profile["caps"]:
                        if not scope or purpose in scope:
                            self.assertIn(cap.split()[0], text)
                    if row.get("ordered"):
                        self.assertLessEqual(len(row["groups"]), 3)
        def panel(name):
            return profiles[name]["panel"]["pre_raid"]["default"]

        self.assertEqual(panel("Warrior/Fury")["groups"], ["Weapon Skill 305", "Hit 9%", "Crit"])
        self.assertIn("Poison Hit 17%", panel("Rogue/Combat")["extra"])
        self.assertIn("gear with 5–6% talents", panel("Mage/Frost")["groups"][0])
        self.assertIn("full Suppression", panel("Warlock/Affliction")["extra"][0])
        self.assertIn("14% front parry", panel("Paladin/Retribution")["groups"][1])
        self.assertFalse(panel("Warlock/Demonology").get("ordered"))
        tied = compact_priority("Mage/Fire", "damage", "Hit > Haste > Crit = Spirit > Intellect", [])
        self.assertEqual(tied["groups"], ["Hit", "Haste", "Crit + Spirit"])
