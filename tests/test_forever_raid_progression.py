"""Forever phase routing and independent evidence boundaries."""
import json
import os
import unittest
from unittest.mock import patch

from tests import test_forever_guide_performance as guide
from tools.forever_raid_progression import compile_progression
from tools.project import ROOT


class ProgressionTests(unittest.TestCase):
    def test_independent_acquisition_and_set_evidence(self):
        directory = ROOT / "data/canonical/forever"
        catalog = json.loads((directory / "discovery.json").read_text())
        review = json.loads((directory / "raid_progression.json").read_text())
        key = "17064"
        item = catalog["items"][key]
        item["status"] = "provisional"
        item["routes"] = [dict(status="verified", phase="raid-1", activity="Hyjal Summit",
                               method="quest", sources=["a"], quest="Quest", unlock="Unknown"),
                          dict(status="verified", phase="future", method="craft", sources=["b"])]
        review["sets"] = [dict(name="Test", status="verified", source="test", classes=["Paladin"],
                               pieces=[dict(key=key, status="verified")], bonuses=[])]
        result = compile_progression(catalog, review)
        self.assertEqual(len(result["routes"][key]), 1)
        self.assertFalse(result["routes"][key][0]["verified"])
        self.assertEqual(result["sets"][0]["pieces"], [])
        item["status"] = "verified"
        result = compile_progression(catalog, review)
        self.assertEqual(result["sets"][0]["pieces"][0]["key"], key)
        self.assertEqual(result["routes"][key][0]["quest"], "Quest")


class RaidReplay(unittest.TestCase):
    lua_run = guide.ForeverGuidePerformanceTests.lua_run

    @classmethod
    def setUpClass(cls):
        guide.ForeverGuidePerformanceTests.setUpClass()
        cls.lua = guide.ForeverGuidePerformanceTests.lua

    def test_phase_controls(self):
        with patch.dict(os.environ, BBL_FOREVER_RUNTIME_ROOT=str(ROOT), BBL_TEST_EXACT_TOC="1"):
            self.lua_run('dofile("tests/replay_forever_raid.lua")(H, ui, addon, rating)',
                         guide.SETUP.replace("level, worn = 49", "level, worn = 60"))
