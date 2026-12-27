"""Player-reported opening list, including the physical gear and model lifecycle."""
import os
import subprocess
import unittest

from tests.test_addon_runtime_lua import find_lua51
from tests.test_forever_guide_performance import SETUP
from tools.project import ADDON_DIR


def opening(mode="candidate"):
    lua = find_lua51()
    if not lua:
        raise unittest.SkipTest("Lua 5.1 required")
    code = SETUP.replace("49, 10090", "60, 22091").replace('"Retribution"', '"Protection"')
    return subprocess.run([lua, "-"], cwd=ADDON_DIR, text=True, capture_output=True, timeout=100,
                          input=code + f'dofile("tests/replay_forever_opening.lua")(H,ui,addon,rating,"{mode}")',
                          env={**os.environ, "BBL_TEST_EXACT_TOC": "1",
                               "BBL_FOREVER_RUNTIME_ROOT": os.environ.get("BBL_FOREVER_RUNTIME_ROOT") or str(ADDON_DIR)})


class OpeningTests(unittest.TestCase):
    def test_filter_slots_and_find_enchants_from_either_tier(self):
        runtime = os.environ.get("BBL_FOREVER_RUNTIME_ROOT") or str(ADDON_DIR)
        for spec in ("Retribution", "Protection"):
            with self.subTest(spec=spec):
                run = subprocess.run([find_lua51(), "tests/replay_forever_player_tasks.lua", runtime, spec, "71619"],
                                     cwd=ADDON_DIR, text=True, capture_output=True, timeout=120)
                self.assertEqual(run.returncode, 0, run.stdout + run.stderr)

    def test_default_protection_list_and_worn_grades(self):
        result = opening()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_full_gear_pair_prices_and_keyboard(self):
        result = opening("full")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_unavailable_model_keeps_equipment(self):
        result = opening("failure")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
