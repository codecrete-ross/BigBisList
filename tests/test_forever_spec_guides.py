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
