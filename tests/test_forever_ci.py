"""Integrity and exclusion controls for the hosted Forever fan-out."""
from copy import deepcopy
import io
from pathlib import Path
import re
from tempfile import TemporaryDirectory
import unittest
from zipfile import ZipFile

from tools import forever_ci as ci
from tools import forever_ci_artifacts as transport


def examples(profile="local-prerelease"):
    stamp = {"RELEASE_QUALIFICATION": profile, "commit": "e" * 40, "package": "3" * 64,
             "GITHUB_RUN_ID": "12", "GITHUB_RUN_ATTEMPT": "2", "FOREVER_BASELINE": ""}
    rows = {}
    for name, stages in ci.partitions(profile).items():
        rows[name] = {"worker": name, "identity": dict(stamp), "stages": [
            {"Name": title, "State": "passed", "Detail": ""} for title in stages]}
    rows["suite"]["suite"] = {"tests": 760, "skipped": 2, "blocking_failures": 0, "timing": []}
    return stamp, rows


class ForeverCITests(unittest.TestCase):
    def test_each_serial_stage_has_one_owner_and_only_exhaustive_checks_are_deferred(self):
        source = (ci.ROOT / "scripts/check-release.ps1").read_text()
        serial = re.findall(r'Invoke-ReleaseStage "(Forever [^"]+)"', source)
        public = sum(ci.partitions("public").values(), [])
        self.assertCountEqual(serial, public)
        self.assertEqual(len(set(public)), len(public))
        stamp, rows = examples("public")
        self.assertCountEqual(ci.combine(rows.values(), stamp)["stages"], public)
        self.assertEqual(set(public) - set(sum(ci.partitions("local-prerelease").values(), [])),
                         {"Forever executable statements and branches", "Forever UI transition coverage"})

    def test_missing_duplicate_and_cross_candidate_receipts_never_pass(self):
        stamp, rows = examples()
        with self.assertRaises(ValueError):
            ci.combine(list(rows.values())[1:], stamp)
        with self.assertRaises(ValueError):
            ci.combine([*rows.values(), rows["controls"]], stamp)
        for key in stamp:
            broken = deepcopy(rows)
            broken["controls"]["identity"][key] = "other"
            with self.subTest(key=key), self.assertRaises(ValueError):
                ci.combine(broken.values(), stamp)
        for state in ("skipped", "running", "diagnostic", "deferred"):
            broken = deepcopy(rows)
            broken["guide"]["stages"][0]["State"] = state
            with self.subTest(state=state), self.assertRaises(ValueError):
                ci.combine(broken.values(), stamp)

    def test_real_failures_and_numerical_exits_remain_distinct(self):
        stamp, rows = examples()
        rows["suite"]["suite"]["timing"].append({"test": "viewport", "measurement": "116.7 ms"})
        with self.assertRaises(ValueError):
            ci.combine(rows.values(), stamp)
        rows["suite"]["stages"][0]["State"] = "failed"
        rows["controls"]["stages"][0].update(State="failed", Detail="Deliberate stale badge")
        result = ci.combine(rows.values(), stamp)
        self.assertEqual(result["suite"]["blocking_failures"], 0)
        self.assertEqual(result["stages"]["Forever packaged player controls"]["State"], "failed")
        self.assertEqual(result["stages"]["Forever release suite"]["State"], "failed")
        rows["suite"]["suite"]["blocking_failures"] = 1
        self.assertEqual(ci.combine(rows.values(), stamp)["suite"]["blocking_failures"], 1)

    def test_partial_or_duplicate_timing_cases_fail(self):
        pin = ci.read(ci.ROOT / ci.PIN)["live"]["build"].split(".")[-1]
        names = [c.name for c in ci.cases_for(tuple(dict.fromkeys(("71139", pin))))]
        stamp, _ = examples()
        hosted = {"GITHUB_REPOSITORY": transport.REPO, "GITHUB_RUN_ID": "12", "GITHUB_EVENT_NAME": "workflow_dispatch"}
        stamp.update(hosted)
        measurement = {"commit": stamp["commit"], "package": stamp["package"], "inputs": {"hosted": hosted},
                       "attempt": 2, "expected": len(names), "attempted": len(names), "unattempted": [],
                       "incomplete": 0, "numerical": 0, "cases": [
                           dict(name=n, complete=True, exit=0, viewport_target_met=None, bag_target_met=None,
                                cold_draw_target_met=None) for n in names]}
        self.assertEqual(ci.check_timing(measurement, stamp), 0)
        measurement["cases"][1]["viewport_target_met"] = False
        with self.assertRaises(ValueError):
            ci.check_timing(measurement, stamp)
        measurement["numerical"] = 1
        self.assertEqual(ci.check_timing(measurement, stamp), 1)
        measurement["cases"][0]["name"] = names[1]
        with self.assertRaises(ValueError):
            ci.check_timing(measurement, stamp)

    def test_restore_only_same_candidate_scope_and_never_a_verdict(self):
        commit = "3" * 40
        with TemporaryDirectory() as tmp, ZipFile(io.BytesIO(), "w") as archive:
            archive.writestr(commit + "/timing/checkpoints/a.json", "case")
            archive.writestr(commit + "/partitions/suite.json", "old verdict")
            archive.writestr(commit + "/code/x", "unrelated")
            destination = Path(tmp) / "in"
            transport.unpack(archive, commit, destination, {"timing"})
            self.assertEqual([p.name for p in destination.rglob("*") if p.is_file()], ["a.json"])
            with self.assertRaises(ValueError):
                transport.unpack(archive, "2" * 40, destination)
            archive.writestr(commit + "/../escape", "bad")
            with self.assertRaises(ValueError):
                transport.unpack(archive, commit, Path(tmp) / "out")
            self.assertFalse((Path(tmp) / "escape").exists())

    def test_only_trusted_owner_dispatches_can_supply_guide_products(self):
        actor = {"login": transport.REPO.split("/")[0]}
        run = dict(id=11, event="workflow_dispatch", status="completed", path=transport.WORKFLOW,
                   head_repository={"full_name": transport.REPO}, repository={"full_name": transport.REPO},
                   actor=actor, triggering_actor=actor, head_branch="codex/forever-integration", head_sha="a"*40)
        self.assertTrue(transport.trusted_source(run, 12))
        for bad in ({"id": 12}, {"event": "pull_request"}, {"status": "in_progress"}, {"path": "other.yml"},
                    {"head_repository": {"full_name": "fork/repo"}}, {"triggering_actor": {"login": "other"}}):
            self.assertFalse(transport.trusted_source({**run, **bad}, 12))

    def test_standard_public_workers_only_and_serial_fallback(self):
        workflow = (ci.ROOT / transport.WORKFLOW).read_text()
        self.assertEqual(set(re.findall(r"\bruns-on: ([^\n]+)", workflow)), {"windows-latest"})
        self.assertEqual(workflow.count("github.event.repository.visibility == 'public'"), workflow.count("runs-on:"))
        self.assertIn("options: [parallel, serial]", workflow)
        self.assertIn("name: forever-regression-" + "$" + "{{ github.run_attempt }}", workflow)
        self.assertLessEqual(len(ci.JOBS), 20)
        self.assertIn("fail-fast: false", workflow)
        tools = (ci.ROOT / ".github/actions/forever-tools/action.yml").read_text()
        self.assertEqual(tools.count("'/Brepro'"), 2)
        self.assertIn("buildCache: " + "$" + "{{ inputs.flavor == 'forever' && 'false' || 'true' }}", tools)
