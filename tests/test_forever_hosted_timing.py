import contextlib
import io
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

from tools import forever_hosted_timing as timing


class ForeverHostedTimingTests(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.directory = Path(temp.name)
        builds = ("71139", "71346")
        self.matrix = tuple(timing.cases_for(builds))
        self.cases = tuple(case for case in self.matrix if case.name.startswith("By Slot") or case.name in (
            "71139 bag seed", "71139 bag reload", "71346 bag seed", "71346 bag reload"))
        self.inputs = {"commit": "a" * 40, "package": "b" * 64, "hosted": {"GITHUB_RUN_ID": "100"},
                       "runner": {"RUNNER_ARCH": "X64"}}
        self.calls, self.interrupt, self.bad_seed = [], False, False

    def replay(self, command, **_):
        label = command[11], command[8], command[10], len(command) > 13
        self.calls.append(label)
        if self.interrupt and label == ("reload", "71139", "default", True):
            raise subprocess.TimeoutExpired(command, timeout=600)
        output = (f"client_build={label[1]} clock=Windows QueryPerformanceCounter render_clock=simulated_fps"
                  f" variant={label[2]} entry={label[0]}\n")
        if label[0] == "seed":
            if self.bad_seed and label[1] == "71346":
                return subprocess.CompletedProcess(command, 1, (output + "A required badge never drew\n").encode())
            Path(command[5]).write_text("return {character = {}}\n", encoding="utf-8")
            if label[3]:
                output += "bag_seed_target_met=false\n"
        elif not label[3]:
            output += "cached_viewport_target_met=true\n"
        return subprocess.CompletedProcess(command, 0, output.encode())

    def run_attempt(self, attempt, cases=None):
        self.calls.clear()
        with patch.object(timing.subprocess, "run", side_effect=self.replay), contextlib.redirect_stdout(io.StringIO()):
            return timing.run_matrix(self.directory, "lua", "archive", cases or self.cases, self.inputs, attempt, {})

    def test_stock_matrix_retains_both_builds_all_modes_and_cadences(self):
        self.assertEqual(len(self.matrix), 26)
        self.assertEqual(len({case.name for case in self.matrix}), 26)
        self.assertEqual(len(tuple(timing.cases_for(("71139",)))), 18)
        self.assertEqual([case.fps for case in self.matrix if case.mode == "chest-change"], [20, 60, 144])
        self.assertEqual([case.name for case in self.matrix if case.cadence == "variable"],
                         ["71139 vendor-change 144", "71139 mixed 144", "71139 chest-change 144"])
        self.assertFalse(any(case.environment().get("BBL_BAG_REPLAY_REPORT_ONLY") for case in self.matrix if not case.bags))

    def test_reuses_finished_hosted_cases_and_runs_only_interrupted_case(self):
        self.interrupt = True
        first = self.run_attempt(1)
        self.assertEqual((first["attempted"], first["incomplete"], first["numerical"]), (6, 1, 2))
        self.interrupt = False
        second = self.run_attempt(2)
        self.assertEqual(second["executed_this_attempt"], ["71139 bag reload"])
        self.assertEqual(len(second["restored"]), 5)
        self.assertEqual((second["attempted"], second["incomplete"], second["numerical"]), (6, 0, 2))

    def test_rejects_changed_checkpoint_log_and_host_identity(self):
        self.run_attempt(1)
        log = self.directory / "checkpoints/by-slot-reload.log"
        log.write_bytes(b"\xff")
        second = self.run_attempt(2)
        self.assertEqual(second["executed_this_attempt"], ["By Slot reload"])
        self.inputs["hosted"] = {"GITHUB_RUN_ID": "101"}
        third = self.run_attempt(3)
        self.assertEqual(third["executed_this_attempt"], [case.name for case in self.cases])
        self.assertEqual(third["restored"], [])

    def test_failed_seed_retains_its_behavior_failure_and_blocks_only_dependents(self):
        self.bad_seed = True
        first = self.run_attempt(1)
        self.assertEqual(first["unattempted"], [{"name": "71346 bag reload", "requires_seed": "71346 bag seed"}])
        self.assertEqual((first["attempted"], first["incomplete"], first["numerical"]), (5, 1, 1))
        second = self.run_attempt(2)
        self.assertEqual(second["cases"], first["cases"])
        self.assertEqual(second["unattempted"], first["unattempted"])
        self.assertEqual(second["executed_this_attempt"], [])

    def test_late_seed_can_support_warm_run_and_keeps_mixed_failure(self):
        case = next(case for case in self.cases if case.name == "71139 bag seed")
        output = ("client_build=71139 clock=Windows QueryPerformanceCounter render_clock=simulated_fps"
                  " variant=default entry=seed\nbag_seed_target_met=false\n")
        result, seed_valid = timing.replay_result(case, output, 1, "c" * 64)
        self.assertTrue(seed_valid)
        self.assertFalse(result["complete"])
        self.assertFalse(result["cold_draw_target_met"])

    def test_changed_seed_invalidates_its_exact_dependents(self):
        self.run_attempt(1)
        seed = self.directory / "checkpoints/71139-bag-seed-saved.lua"
        seed.write_text("return {}\n", encoding="utf-8")
        original = self.replay

        def different_seed(command, **kwargs):
            result = original(command, **kwargs)
            if (command[11], command[8], len(command) > 13) == ("seed", "71139", True):
                Path(command[5]).write_text("return {character = {generation = 2}}\n", encoding="utf-8")
            return result

        self.replay = different_seed
        second = self.run_attempt(2)
        self.assertEqual(second["executed_this_attempt"], ["71139 bag seed", "71139 bag reload"])


if __name__ == "__main__":
    unittest.main()
