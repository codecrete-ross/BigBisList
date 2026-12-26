"""Failure and recovery contracts for the shared Forever worker and item loader."""
import hashlib
import io
import json
import os
import subprocess
import sys
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

from tests.forever_release_suite import ForeverReleaseResult
from tests.test_addon_runtime_lua import find_lua51
from tests.test_forever_tooltips import FIXTURE
from tests.test_forever_guide_performance import SETUP
from tools.forever_regression import (
    TimingThresholdMiss, adaptive_frame_report, code_unit_ledgers, digest, host_replay_inputs, installed_viewport_delay,
    inherited_viewport_seed, inspected_viewport_installation, local_timing_disposition,
    reviewed_event_owner_exclusions, run_once, transition_ledger,
)
from tools.project import ADDON_DIR


class ForeverRecoveryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.lua = find_lua51()
        if not cls.lua:
            raise RuntimeError("Forever recovery checks require Lua 5.1")

    def test_inherited_viewport_uses_each_packages_own_cache_format(self):
        with TemporaryDirectory() as temp, patch("tools.forever_regression.repopulated_fixture") as write:
            root = Path(temp)
            seed = root / "archived.lua"
            seed.write_bytes(b"sealed")
            old = root / "installed"
            old.mkdir()
            guide = old / "ForeverGuide.lua"
            guide.write_text("local CACHE_VERSION = 11\n")
            args = (root, "lua", old, {"commit": "prior"}, seed, "71309")
            self.assertEqual(inherited_viewport_seed(*args, installed=True), (seed, None))
            with self.assertRaises(ValueError):
                inherited_viewport_seed(*args, installed=False)
            write.assert_not_called()
            guide.write_text("local CACHE_VERSION = 12\n")
            for installed in (True, False):
                write.reset_mock()
                self.assertIs(inherited_viewport_seed(*args, installed=installed), write.return_value)
                write.assert_called_once_with(*args[:-1], {"seed": digest(seed)}, args[-1])
            for invalid in ("", "local CACHE_VERSION = 13", "local CACHE_VERSION = 11\nlocal CACHE_VERSION = 12"):
                guide.write_text(invalid)
                with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                    inherited_viewport_seed(*args, installed=True)
            self.assertEqual(seed.read_bytes(), b"sealed")

    def test_patched_viewport_requires_matching_installed_inventory(self):
        files = {"sample": {"bytes": 123}}
        inventory = hashlib.sha256(json.dumps(files, separators=(",", ":")).encode()).hexdigest()
        player = {"sid": "player", "inventory_sha256": inventory, "standard_user": True,
                  "toc": "BigBiSList_Camelot.toc", "file_count": 1}
        installed = {"files": files, "player_access": player, "target": "original", "source_commit": "prior"}
        inspection = {**installed, "prior_source_commit": "prior", "matches_verified_install": True,
                      "file_count": 1, "client_build": {"build": "patched"}, "extra_files": [],
                      "mismatched_files": [], "missing_files": []}
        self.assertEqual(inspected_viewport_installation(installed, inspection), inspection["client_build"])
        for change in ({"prior_source_commit": "wrong"}, {"target": "elsewhere"}, {"files": {}},
                       {"player_access": {**player, "sid": "other"}}, {"extra_files": ["unexpected"]},
                       {"matches_verified_install": False}):
            with self.subTest(change=change), self.assertRaises(ValueError):
                inspected_viewport_installation(installed, {**inspection, **change})

    def run_lua(self, code):
        result = subprocess.run([self.lua, "-"], cwd=ADDON_DIR, input=FIXTURE + code,
                                encoding="utf-8", capture_output=True, timeout=60)
        self.assertEqual(result.returncode, 0, result.stderr or result.stdout)

    def test_reduced_fixture_hits_are_recorded_separately_from_package_coverage(self):
        ui = ("UI.lua", 2, 3, 4, "TEST", -1)
        guide = ("ForeverGuide.lua", 1, 17, 8, "TEST", -1)
        worker = ("ForeverGuide.lua", 2, 6, 22, "BBLSTATEMENT", -1)
        indexed = ("ForeverGuide.lua", 2, 9, 23, "TEST", -1)
        use = ("DataIndex.lua", 5, 9, 52, "TEST", -1)
        core = ("ForeverGuide.lua", 27, 46, 295, "BBLSTATEMENT", -1)
        inventory = dict.fromkeys((ui, guide, worker, indexed, use, core), 0)
        modules = {"UI.lua", "ForeverGuide.lua", "ForeverGearRating.lua", "GuideDataForever.lua", "GuideRanksForever.lua",
                   "DataIndex.lua"}
        reduced = {"UI.lua", "ForeverGuide.lua", "DataIndex.lua"}
        methods = ("test_reduced_site", "test_complete_site")

        with TemporaryDirectory() as temporary:
            root = Path(temporary)
            case = "unit-provenance"
            pending, check, published = [case], [], dict(inventory)

            def replay(out, name, command, key, files):
                directory = files[0].parent
                directory.mkdir()
                results = []
                inputs = (
                    (0, reduced, (2, 2, 1, 2, 0, 0), False, None),
                    (1, modules, (1, 1, 0, 1, 1, 1), False, None),
                    (1, modules, (0, 0, 0, 0, 2, 0), True, None),
                    (0, reduced, (0, 0, 0, 0, 2, 1), False, None),
                    (1, modules, (2, 0, 0, 0, 0, 1), False, "partial"),
                )
                for index, (method, members, bits, replaced_catalog, guide_pack_fault) in enumerate(inputs, 1):
                    ledger = directory / f"lua-{index:03}.tsv"
                    rows = [f"module\t{member}" for member in sorted(members)]
                    rows.extend("\t".join(map(str, ("site", *site, hits)))
                                for site, hits in zip(inventory, bits, strict=True))
                    ledger.write_text("\n".join((*rows, "end", "")), encoding="utf-8")
                    results.append({"method": key["methods"][method], "ledger": ledger.name, "sha256": digest(ledger),
                                    "replaced_catalog": replaced_catalog, "guide_pack_fault": guide_pack_fault})
                files[0].write_text(json.dumps({"traces": results}), encoding="utf-8")
                return {"exit": 0}, None

            groups = {"provenance": ("test_forever_recovery.ForeverRecoveryTests", methods)}
            with (patch("tools.forever_regression.UNIT_CODE_CONTRACTS", groups),
                  patch("tools.forever_regression.files_digest", return_value="fixture digest"),
                  patch("tools.forever_regression.run_once", side_effect=replay)):
                code_unit_ledgers(root, Path(self.lua), root, {}, modules, inventory, published, pending, check,
                                  indexed_masks={indexed: 2}, widget_masks={}, core_constructor=core)
            self.assertEqual(pending, [])
            self.assertTrue(check[0]["ledger_complete"])
            self.assertEqual(published, {ui: 1, guide: 1, worker: 1, indexed: 1, use: 1, core: 1})
            fixture, replaced, omitted, injected = check[0]["fixture_only_observations"]
            self.assertEqual(omitted["observations"], {
                "Unit fixture constructed core Guide rows after omitting the signed Guide pack": 2})
            self.assertEqual(injected["observations"], {"Injected Guide pack fault (partial)": 2})
            self.assertTrue(replaced["method"].endswith(methods[1]))
            self.assertEqual(replaced["observations"], {"Unit fixture replaces the packaged item and use tables": 1})
            self.assertTrue(fixture["method"].endswith(methods[0]))
            self.assertEqual(fixture["observations"], {
                "UI fixture omits the packaged scoring service": 1,
                "Guide initialization fixture omits a packaged Guide member": 1,
                "Unit fixture omits the signed Guide pack": 1,
            })

    def test_level_event_exclusion_requires_exact_code_and_native_delivery(self):
        fallback = ("Core.lua", "PLAYER_LEVEL_UP")
        replacement = {("Core.lua", "PLAYER_LEVEL_CHANGED")}
        with TemporaryDirectory() as temp:
            package = Path(temp)
            core = package / "Core.lua"
            core.write_text('if BigBiSList.isForever then\n'
                            '    frame:RegisterEvent("PLAYER_LEVEL_CHANGED")\n'
                            'else\n'
                            '    frame:RegisterEvent("PLAYER_LEVEL_UP")\n'
                            'end\n', encoding="utf-8")
            code = package / "code"
            code.mkdir()
            inputs = {"package": "matching"}
            (code / "report.json").write_text(json.dumps({"inputs": inputs}), encoding="utf-8")
            (code / "coverage.tsv").write_text(
                "module\tline\tkind\thit\tproof\n"
                "Core.lua\t1\tTEST\t0\tForever TOC metadata and Config fix isForever to true.\n"
                "Core.lua\t4\tBBLSTATEMENT\t0\tThe excluded guard is its only entry.\n", encoding="utf-8")
            declarations = {("Core.lua", 4, fallback[1])}
            self.assertIn(fallback, reviewed_event_owner_exclusions(package, code, inputs,
                                                                    declarations, replacement, replacement))
            for evidence, registered, delivered in (({"package": "other"}, replacement, replacement),
                                                      (inputs, replacement | {fallback}, replacement),
                                                      (inputs, replacement, replacement | {fallback}),
                                                      (inputs, replacement, set())):
                with self.subTest(evidence=evidence, registered=registered, delivered=delivered):
                    self.assertFalse(reviewed_event_owner_exclusions(package, code, evidence, declarations,
                                                                      registered, delivered))

    def test_qualification_host_timing_clears_inherited_diagnostics(self):
        diagnostic = ("BBL_HOVER_TRACE", "BBL_HOVER_PAUSE_GC", "BBL_HOVER_CONDITIONED_PICK", "BBL_ADAPTIVE_PROFILE",
                      "BBL_REPLAY_SUITE", "BBL_REPLAY_NO_BADGE_CORNER", "BBL_CAPTURE_CHARACTER")
        client = {"client": {"build": "1.60.1.71346"}}
        with TemporaryDirectory() as temp:
            root = Path(temp)
            for name, version in (("Baganator", "870"), ("Syndicator", "293")):
                (root / name).mkdir()
                (root / name / f"{name}.toc").write_text(f"## Version: {version}\n", encoding="utf-8")
            (root / "version.txt").write_text("1.60.1.71346\n", encoding="utf-8")
            supplied = dict.fromkeys(diagnostic, "1")
            supplied.update(dict.fromkeys(("BBL_HOST_ADDONS", "BBL_FOREVER_UI_SOURCE", "BBL_FOREVER_HOST_FIXTURE"), str(root)))
            with (patch.dict(os.environ, supplied),
                  patch("tools.forever_regression.files_digest", return_value="verified fixture"),
                  patch("tools.forever_regression.dropdown_mouse_fixtures", return_value=())):
                for stage in ("hosts", "adaptive"):
                    with self.subTest(stage=stage):
                        _, _, inputs, env, _ = host_replay_inputs(root, client, stage)
                        self.assertIn("timing_environment", inputs)
                        check = "import os, sys; assert not (set(sys.argv[1:]) & os.environ.keys())"
                        result, log = run_once(root, stage, [sys.executable, "-c", check, *diagnostic], inputs, extra_env=env)
                        self.assertEqual(result["exit"], 0, log.read_text(encoding="utf-8"))
                _, _, _, control_env, _ = host_replay_inputs(root, client, "host-controls")
                self.assertTrue(control_env.keys().isdisjoint(diagnostic))

    def test_local_timing_disposition_keeps_numerical_and_behavior_outcomes(self):
        cases = [{"spec": spec, "slot_api": api, "exit": 0, "matched_slot_api": True,
                  "viewport_ms": 100, "peak_ms": 1.98, "measured_frames": 6, "active_frames": 7, "over_budget_frames": 0}
                 for spec in ("Retribution", "Protection") for api in ("split", "container-info")]
        cases[-1].update(peak_ms=2.051, over_budget_frames=1)
        candidate = {"exit": 0, "repeat_scores": 0, "viewport_ms": 100, "useful_ms": 100, "peak_ms": 1.94}
        installed = {"exit": 0, "useful_ms": 50}
        inherited = {"complete": True, "matches_saved_viewport": True,
                     "episodes": {"installed": installed, "candidate": candidate},
                     "historical_comparison": {"verified": True, "demonstrated_stall": True}}

        def comparison(before, after):
            installed["useful_ms"] = before
            candidate.update(useful_ms=after, viewport_ms=after)
            inherited["installed_comparison"] = installed_viewport_delay(installed, candidate, 60)

        comparison(50, 100)
        report = {"status": "failed", "cases": cases, "inherited": inherited}
        local = local_timing_disposition("viewport", report)
        self.assertEqual(local["status"], "diagnostic")
        self.assertEqual(len(local["numerical_diagnostics"]), 1)
        self.assertFalse(local["blocking_assertions"])
        self.assertEqual(report["status"], "failed")
        cases[-1]["exit"] = 1
        local = local_timing_disposition("viewport", report)
        self.assertEqual(local["status"], "failed")
        self.assertEqual(len(local["blocking_assertions"]), 1)
        self.assertEqual(len(local["numerical_diagnostics"]), 1)
        cases[-1]["exit"] = 0
        comparison(50, 116.7)
        local = local_timing_disposition("viewport", report)
        self.assertEqual(local["status"], "diagnostic")
        self.assertEqual(len(local["numerical_diagnostics"]), 2)
        for before, after in ((500, 466.7), (500, 516.7)):
            with self.subTest(before=before, after=after):
                comparison(before, after)
                self.assertEqual(local_timing_disposition("viewport", report)["status"], "diagnostic")
        for before, after in ((50, 133.3), (500, 533.3)):
            with self.subTest(before=before, after=after):
                comparison(before, after)
                local = local_timing_disposition("viewport", report)
                self.assertEqual(local["status"], "failed")
                self.assertEqual([row["case"] for row in local["blocking_assertions"]], ["inherited By Slot save"])
                self.assertEqual(len(local["numerical_diagnostics"]), 2)
        comparison(500, 466.7)
        cases[0]["measured_frames"] = 0
        self.assertEqual(local_timing_disposition("viewport", report)["status"], "blocked")
        cases[0]["measured_frames"] = 6
        installed["exit"] = 124
        inherited.update(complete=False, matches_saved_viewport=None, installed_comparison=None)
        self.assertEqual(local_timing_disposition("viewport", report)["status"], "blocked")
        del report["inherited"]
        self.assertEqual(local_timing_disposition("viewport", report)["status"], "blocked")

    def test_local_adaptive_timing_keeps_behavior_reuse_and_policy_blocking(self):
        normal = {"status": "passed", "exit": 0, "frames": 8, "timings": {"visible_ms": "16.7"},
                  "policy_violations": [], "variant": "candidate", "whole_overruns": [], "ordinary_overruns": []}
        partial = {"host": "baganator", "viewport_ms": "116.667", "behavior_passed": True,
                   "latency_within_target": False, "ordinary_frames_within_target": False,
                   "restored": "1", "repeat_misses": "0", "nested_dispatches": "0", "synchronous_inputs": "0"}
        report = {"status": "failed", "cases": [{**normal, "name": f"sample-{index}"} for index in range(30)],
                  "partial_viewports": [{**partial, "host": "native", "latency_within_target": True,
                                         "ordinary_frames_within_target": True}, partial],
                  **{key: [{"name": f"{key}-{index}", "status": "passed"} for index in range(6)]
                     for key in ("partial_reloads", "first_complete_advice", "hover_priority")},
                  "cached_projection_fault": {"detected": True},
                  **{key: {"status": "passed"} for key in ("synchronous_host_control", "synchronous_host_fault", "pending_host_copy",
                                                          "pending_host_copy_fault", "badge_visual_fault")}}
        local = local_timing_disposition("adaptive", report)
        self.assertEqual(local["status"], "diagnostic")
        self.assertEqual(len(local["numerical_diagnostics"]), 2)
        partial["behavior_passed"] = False
        report["cases"][0]["policy_violations"] = [{"signal": "combat", "selected_ms": 4}]
        local = local_timing_disposition("adaptive", report)
        self.assertEqual(local["status"], "failed")
        self.assertEqual({row["category"] for row in local["blocking_assertions"]}, {"behavior", "policy"})
        self.assertEqual(len(local["numerical_diagnostics"]), 2)

    def test_local_adaptive_timing_requires_a_matching_cadence_witness(self):
        normal = {"name": "current", "variant": "candidate", "exit": 0, "frames": 8,
                  "timings": {"visible_ms": "16.7"}, "policy_violations": [], "whole_overruns": [],
                  "ordinary_overruns": [], "status": "passed"}
        partial = {"host": "native", "viewport_ms": "100.0", "behavior_passed": True,
                   "latency_within_target": True, "ordinary_frames_within_target": True,
                   "restored": "1", "repeat_misses": "0", "nested_dispatches": "0", "synchronous_inputs": "0"}
        report = {"status": "failed", "cases": [dict(normal) for _ in range(30)],
                  "partial_viewports": [{**partial, "host": host} for host in ("native", "baganator")],
                  **{key: [{"name": key, "status": "passed"} for _ in range(6)]
                     for key in ("partial_reloads", "first_complete_advice", "hover_priority")},
                  "cached_projection_fault": {"detected": True},
                  **{key: {"status": "passed"} for key in ("synchronous_host_control", "synchronous_host_fault",
                                                           "pending_host_copy", "pending_host_copy_fault", "badge_visual_fault")}}
        report["cases"][0].update(name="native-open", host="native", fps=60, window="open", extended_frames=2,
                                  spent_extended_frames=0,
                                  failures=["The cadence did not exercise the expected comparison allowance"])
        report["cases"][1].update(name="native-closed", host="native", fps=60, window="closed", spent_extended_frames=1)
        self.assertEqual(local_timing_disposition("adaptive", report)["status"], "diagnostic")
        self.assertEqual(report["status"], "failed")
        for host, fps, spent in (("baganator", 60, 1), ("native", 144, 1), ("native", 60, 0)):
            with self.subTest(host=host, fps=fps, spent=spent):
                report["cases"][1].update(host=host, fps=fps, spent_extended_frames=spent)
                local = local_timing_disposition("adaptive", report)
                self.assertEqual([(row["case"], row["category"]) for row in local["blocking_assertions"]],
                                 [("native-open", "required")])

    def test_local_release_suite_keeps_mixed_failures_blocking(self):
        class Replay(unittest.TestCase):
            def exercise(self):
                with self.subTest("settled measurement"):
                    raise TimingThresholdMiss("2.017 ms exceeded 2 ms after the correct draw")
                with self.subTest("stationary hover"):
                    self.fail("A verified tooltip lost its saved advice")

        for local_prerelease in (False, True):
            with self.subTest(local_prerelease=local_prerelease):
                stream = io.StringIO()
                result = unittest.TextTestRunner(stream=stream, resultclass=lambda *args:
                    ForeverReleaseResult(*args, local_prerelease=local_prerelease)).run(Replay("exercise"))
                self.assertFalse(result.wasSuccessful())
                self.assertEqual(len(result.timing), 1)
                self.assertEqual(len(result.failures), 1 if local_prerelease else 2)
                self.assertIn("A verified tooltip lost its saved advice", stream.getvalue())

    def test_exhausted_budget_does_not_spin_zero_delay_timers(self):
        self.run_lua(r'''
H.settle()
local calls, ran = 0, false
local after = C_Timer.After
C_Timer.After = function(delay, callback)
    after(delay, function() calls = calls + 1; callback() end)
end
debugprofilestop = function() return 10 end
local stats = ui:GetPerformanceStats()
stats.timingFrame, stats.frameTime = H.now, 2
rating:QueueWork(1, function() ran = true end, function() return true end)
-- A timer dispatcher may drain multiple ready callbacks before the next frame.
for i = 1, 100 do H.tick() end
assert(not ran)
assert(calls <= 1, 'Spent frame spun '..calls..' ready callbacks')
H.now = H.now + 1/60; H.tick()
assert(ran, 'Work did not resume with the next frame budget')
''')

    def test_refreshes_cannot_reschedule_forever_in_the_same_frame(self):
        self.run_lua(r'''
H.settle()
ui.frame = CreateFrame('Frame', nil, UIParent)
ui.currentFilterPayload = {}
ui.preparedInputs, ui.preparedControls = ui.currentFilterPayload, ui.currentFilterPayload
ui.dirtyDomains = {}
H.now=H.now+1/60
local calls = 0
function ui:Refresh()
    calls = calls + 1
    if calls < 3 then self:ScheduleRefresh(nil, 'repeat') end
end
ui:ScheduleRefresh(nil, 'first')
for i = 1, 100 do H.tick() end
assert(calls == 1, 'Refresh consumed the same frame '..calls..' times')
H.now = H.now + 1/60; H.tick()
assert(calls == 2)
H.now = H.now + 1/60; H.tick()
assert(calls == 3 and not ui.refreshScheduled)
''')

    def test_completion_callbacks_share_the_reserved_worker_dispatcher(self):
        self.run_lua(r'''
H.settle()
local completed, clock = 0, 0
debugprofilestop = function() return clock end
local function enqueue()
    rating:QueueWork(1, function() clock = clock + 1 end, function() return true end, function()
        completed = completed + 1
        if completed < 5 then enqueue() end
    end)
end
enqueue()
for i = 1, 100 do H.tick() end
assert(completed == 1, 'A completion callback bypassed the reserved dispatcher')
H.settle()
assert(completed == 5 and not rating.workScheduled and #rating.workQueue == 0)
''')

    def test_fresh_comparison_budget_yields_to_the_viewport_and_player_input(self):
        self.run_lua(r'''
addon:InitUIEvents()
H.settle()
local clock, pointer, button, combat, window = 0, 50, false, false, false
debugprofilestop = function() return clock end
GetCursorPosition = function() return pointer, 80 end
IsMouseButtonDown = function() return button end
InCombatLockdown = function() return combat end
ui.IsWindowRequested = function() return window end
rating.frameCadence, rating.comparisonSteadyFrames = nil, nil
local scored, cached, expectCached, yieldAfterScore = 0, 0, false, false
local fresh = rating:QueueWork(1, function(step)
    rating.work.comparisonPhase = "score"
    coroutine.yield()
    while true do
        assert(not expectCached, "The scheduler outbid an ordinary visible job")
        scored = scored + 1
        clock = clock + .02
        if yieldAfterScore then
            rating.work.notBeforeFrame = GetTime()
            coroutine.yield()
        end
        step()
    end
end, function() return true end)
fresh.stepReserveMs = .05

local function frame(seconds, cap, spend, input)
    H.now = H.now + seconds
    if input then input() end
    local stats = ui:GetPerformanceStats()
    if spend then stats.timingFrame, stats.frameTime = H.now, spend end
    H.tick()
    local sample = rating.comparisonFrame
    local whole = stats.timingFrame == H.now and stats.frameTime or 0
    assert(sample.frame == H.now and math.abs(sample.allowance - cap) < .00001,
        ("Expected %.3f ms at %.3f, got %.3f"):format(cap, H.now, sample.allowance))
    assert(whole <= cap + .001, "The entire frame exceeded the selected cap")
    assert(whole - sample.score - sample.save <= (combat and .5 or window and 2 or .5) + .001,
        "The work classified as ordinary exceeded its base cap")
    return whole
end

for _ = 1, 3 do frame(1/60, .5) end
assert(frame(1/60, 4) > 3, "A cold comparison cannot use healthy closed-window time")
local before = scored
window, ui.hasRenderedContent = true, false
frame(1/60, 2)
assert(scored > before)
ui.hasRenderedContent = true
expectCached = true
rating:QueueWork(0, function()
    cached = cached + 1
    clock = clock + .3
    expectCached = false
end, function() return true end)
frame(1/60, 4)
assert(cached == 1 and rating.comparisonFrame.score > 0)
window = false
frame(1/60, .5, nil, function() H.fireEvent("GLOBAL_MOUSE_DOWN", "LeftButton") end)
for _ = 1, 8 do frame(1/60, .5) end
frame(1/60, .5, nil, function() pointer = 51 end)
for _ = 1, 9 do frame(1/60, .5, nil, function() button = true end) end
button = false
frame(1/60, 4)
frame(1/60, .5, .45)
frame(.085, .5)
for _ = 1, 2 do frame(1/60, .5) end
frame(1/60, 4)
combat = true
frame(1/60, .5)
combat = false
for _ = 1, 2 do frame(1/60, .5) end
frame(1/60, 4)
yieldAfterScore = true
assert(frame(1/60, 4) < .5)
yieldAfterScore = false
ui:RunTimed("late storage callback", function() clock = clock + .6 end)
assert(ui:GetPerformanceStats().frameTime < 4)
for _ = 1, 2 do frame(1/60, .5) end
frame(1/60, 4)
fresh:Cancel()
local originalHide = rating.workFrame.Hide
function rating.workFrame:Hide()
    clock = clock + .05
    originalHide(self)
end
H.now = H.now + 1/60
H.tick()
assert(not rating.workScheduled, "A settled worker retained its frame callback")
local teardown = ui:GetPerformanceStats()
assert(teardown.timingFrame == H.now and math.abs(teardown.frameTime - .05) < .00001,
    "Frame accounting omitted dispatcher teardown")
assert(rating.comparisonFrame.score == 0 and rating.comparisonFrame.save == 0,
    "Dispatcher teardown counted as a fresh comparison")
''')

    def test_fresh_native_hover_extends_without_losing_passive_badge_turns(self):
        self.run_lua(r'''
H.settle()
local clock, passiveSlices, firstSlice = 0, 0, {}
debugprofilestop = function() return clock end
GetCursorPosition = function() return 50, 80 end
IsMouseButtonDown = function() return false end
InCombatLockdown = function() return false end
ui.IsWindowRequested = function() return false end
addon.AcquisitionHighlights.HasVisibleBindings = function() return true end
rating.frameCadence, rating.comparisonSteadyFrames = nil, nil

local hover = rating:QueueWork(-5, function(step)
    while true do
        firstSlice[H.now] = firstSlice[H.now] or (rating.work.extendedComparison and "extended" or "ordinary hover")
        clock = clock + .04
        step()
    end
end, function() return true end)
hover.badgePhase, hover.stepReserveMs, hover.comparisonPhase = "hover", .10, "score"

local badges = rating:QueueWork(-4, function(step)
    while true do
        assert(not rating.work.extendedComparison, "Passive badge work borrowed the comparison allowance")
        if firstSlice[H.now] == nil then firstSlice[H.now] = "passive badges" end
        passiveSlices = passiveSlices + 1
        clock = clock + .04
        step()
    end
end, function() return true end)
badges.badgePhase, badges.stepReserveMs = "inputs", .08

local function advance()
    H.now = H.now + 1 / 60
    H.tick()
end
for _ = 1, 3 do advance() end
rating.badgePriorityTurns = 0
advance()
assert(firstSlice[H.now] == "extended" and rating.comparisonFrame.score > .5,
    "Lower priority passive badge work prevented the stationary tooltip from using a healthy comparison frame")
local before = passiveSlices
for _ = 1, 6 do advance() end
assert(passiveSlices > before, "Adaptive tooltip scoring denied the passive badge its dispatch turn")
hover:Cancel()
badges:Cancel()
H.settle()
''')

    def test_reentrant_host_callbacks_keep_their_ordinary_frame_cost(self):
        self.run_lua(r'''
H.settle()
local clock, callbackFrame, resumed = 0
debugprofilestop = function() return clock end
GetCursorPosition = function() return 50, 80 end
IsMouseButtonDown = function() return false end
InCombatLockdown = function() return false end
ui.IsWindowRequested = function() return false end
rating.frameCadence, rating.comparisonSteadyFrames = nil, nil
local fresh = rating:QueueWork(1, function(step)
    local job = rating.work
    job.comparisonPhase = "score"
    coroutine.yield()
    while not job.extendedComparison do
        clock = clock + .02
        step()
    end
    callbackFrame = H.now
    clock = clock + .1
    ui:RunTimed("host row update", function()
        clock = clock + .15
        ui:RunTimed("native tooltip draw", function() clock = clock + .30 end)
    end)
    step()
    resumed = H.now
end, function() return true end)
fresh.stepReserveMs = .03
for _ = 1, 4 do H.now = H.now + 1 / 60; H.tick() end
local frame, totals = rating.comparisonFrame, ui:GetPerformanceStats()
assert(callbackFrame == H.now and frame.allowance == 4, "The control did not run in a longer comparison frame")
assert(math.abs(frame.score - .10) < .00001 and frame.save == 0, "Host callback time was attributed to scoring")
assert(math.abs(frame.callbacks - .45) < .00001, "Nested host callback evidence was lost or double-counted")
assert(math.abs(totals.frameTime - .55) < .00001 and
    math.abs(totals.frameTime - frame.score - .45) < .00001, "The whole frame lost or double-counted an ordinary callback")
assert(not resumed, "Comparison continued after ordinary callbacks reached the frame reserve")
H.now = H.now + 1 / 60
H.tick()
assert(resumed == H.now and fresh.state == "completed", "The extended job did not resume on the next frame")
''')

    def test_adaptive_timing_gate_rejects_protected_spending_and_charges_ordinary_work(self):
        base = {"signal": "steady", "combat": "0", "viewport_pending": "0", "mouse_held": "0", "input_age": "inf",
                "work_pending": "1", "dispatch": "1", "prior_ms": "0", "eligible_cap": "0", "allowance_ms": "0.5",
                "addon_ms": "0.4", "score_ms": "0", "save_ms": "0", "dispatch_frame_ms": "0.4", "ordinary_cap": "0.5",
                "ordinary_callback_ms": "0"}
        rows = [dict(base, seconds="0", elapsed="0", dispatch="0", dispatch_frame_ms="0")]
        rows.extend(dict(base, seconds=str(index / 60), elapsed=str(1 / 60)) for index in range(1, 6))
        extended = dict(rows[-1], eligible_cap="4", allowance_ms="4", addon_ms="3.7", score_ms="3.2", save_ms="0.1",
                        dispatch_frame_ms="3.7", ordinary_callback_ms="0.4")
        matched = adaptive_frame_report([*rows[:-1], extended], "closed")
        self.assertEqual(matched["spent_extended_frames"], 1)
        self.assertEqual(matched["extended_score_before_input_frames"], 1)
        self.assertEqual(matched["policy_violations"], [])
        self.assertEqual(matched["ordinary_overruns"], [])
        self.assertEqual(matched["ordinary_callback_peak_ms"], 0.4)
        input_frame = dict(base, seconds=str(6 / 60), elapsed=str(1 / 60), signal="input", input_age="0")
        unused = dict(extended, addon_ms="0.359", score_ms="0", save_ms="0.001", dispatch_frame_ms="0.359",
                      ordinary_callback_ms="0")
        early = adaptive_frame_report([*rows[:-1], unused, input_frame], "closed")
        self.assertEqual(early["extended_frames"], 1)
        self.assertEqual(early["extended_score_before_input_frames"], 0)
        interrupted = adaptive_frame_report([*rows[:-1], extended, input_frame], "closed")
        self.assertEqual(interrupted["extended_score_before_input_frames"], 1)
        self.assertEqual(interrupted["policy_violations"], [])
        relabeled = adaptive_frame_report([*rows[:-1], dict(extended, score_ms="3.55")], "closed")
        self.assertTrue(relabeled["policy_violations"][0]["invalid_accounting"])
        cases = {
            "combat": {"combat": "1"},
            "input": {"input_age": "0"},
            "saved viewport": {"viewport_pending": "1"},
            "slow or uncertain cadence": {"seconds": "0.152", "elapsed": str(0.152 - 4 / 60)},
            "ordinary work already spent": {"prior_ms": "0.45"},
        }
        for reason, mutation in cases.items():
            with self.subTest(reason=reason):
                failed = adaptive_frame_report([*rows[:-1], extended | mutation], "closed")
                self.assertIn(reason, failed["policy_violations"][0]["protected"])
        excessive_ordinary = adaptive_frame_report([*rows[:-1], dict(extended, score_ms="2.9")], "closed")
        self.assertEqual(excessive_ordinary["policy_violations"], [])
        self.assertEqual(excessive_ordinary["whole_overruns"], [])
        self.assertEqual(len(excessive_ordinary["ordinary_overruns"]), 1)
        after_overlap = dict(extended, seconds=str(6 / 60))
        backed_off = adaptive_frame_report([*rows[:-1], dict(extended, score_ms="2.9"), after_overlap], "closed")
        self.assertIn("slow or uncertain cadence", backed_off["policy_violations"][0]["protected"])
        recovered = [dict(base, seconds="0", elapsed="0", dispatch="0", dispatch_frame_ms="0")]
        recovered.extend(dict(base, seconds=str(index / 144), elapsed=str(1 / 144)) for index in range(1, 6))
        early_144 = dict(recovered[-1], eligible_cap="3.7", allowance_ms="3.7", addon_ms="2.1", score_ms="1.7",
                         dispatch_frame_ms="2.1")
        self.assertAlmostEqual(adaptive_frame_report([*recovered[:-1], early_144], "closed")["policy_violations"][0]
                               ["permitted_ms"], 320 / 144)
        for malformed in ({"elapsed": "0.007"}, {"ordinary_cap": "2"}, {"score_ms": "0.1"},
                          {"dispatch_frame_ms": "0.6"}, {"prior_ms": "0.41"}):
            with self.subTest(accounting=malformed):
                invalid = adaptive_frame_report([*rows[:-1], rows[-1] | malformed], "closed")
                self.assertTrue(invalid["policy_violations"][0]["invalid_accounting"])

    def test_availability_fixture_must_report_the_selected_build(self):
        with TemporaryDirectory() as scratch:
            out = Path(scratch)
            driver = out / "replay_forever_available_now.lua"
            key = {"client": {"build": "1.60.1.71346"}}
            driver.write_text('print("forever-replay-build", os.getenv("BBL_REPLAY_BUILD"))\n', encoding="utf-8")
            record, log = run_once(out, "matching", [self.lua, driver], key,
                                   extra_env={"BBL_REPLAY_BUILD": "71309"})
            self.assertEqual(record["exit"], 0)
            self.assertEqual(log.read_text(encoding="utf-8").strip(), "forever-replay-build\t71346")
            driver.write_text('print("forever-replay-build", "71309")\n', encoding="utf-8")
            record, log = run_once(out, "wrong-build", [self.lua, driver], key)
            self.assertEqual(record["exit"], 1)
            self.assertIn("Expected a single active replay build witness for 71346.", log.read_text(encoding="utf-8"))

    def test_replay_resumes_only_from_intact_matching_evidence(self):
        command = """from pathlib import Path
import sys
counter, witness = map(Path, sys.argv[1:])
count = int(counter.read_text()) + 1 if counter.exists() else 1
counter.write_text(str(count))
witness.write_text(str(count))
print(count)
"""
        with TemporaryDirectory() as scratch:
            out = Path(scratch)
            counter, witness, receipt = (out / name for name in ("calls", "witness", "replay.json"))
            args = [sys.executable, "-c", command, counter, witness]
            matching = {"commit": "abc", "archive": "def", "client": "71309", "fixture": "one",
                        "model": {"states": ("A", "B"), "actions": ("open", "close")}}

            def replay(inputs, expected, reused=False):
                record, output = run_once(out, "replay", args, inputs, files=(witness,))
                self.assertEqual(record["exit"], 0)
                self.assertEqual(record.get("checkpoint_reused", False), reused)
                self.assertEqual(witness.read_text(), str(expected))
                self.assertEqual(output.read_text().strip(), str(expected))
                self.assertEqual(counter.read_text(), str(expected))

            replay(matching, 1)
            replay(matching, 1, reused=True)
            receipt.write_text('{"inputs":')
            replay(matching, 2)
            receipt.write_bytes(bytes([0xFF]))
            replay(matching, 3)
            witness.write_text("changed")
            replay(matching, 4)
            replay({**matching, "fixture": "two"}, 5)

    def test_transition_ledger_requires_a_verified_direct_edge_for_each_path_step(self):
        for path_step in ("switch", "disabled"):
            with TemporaryDirectory() as scratch, self.subTest(path_step=path_step):
                out = Path(scratch)

                def replay(directory, receipt, source, _arguments, _inputs):
                    target = "B" if source == "A" else "A"
                    step = path_step if source == "A" else "switch"
                    log = directory / f"{receipt}.log"
                    log.write_text(f"model\tdirect\t{source}\tswitch\t{target}\t{target}\n"
                                   f"model\tdirect\t{source}\tdisabled\tunavailable\t{source}\n"
                                   f"model\tpair\t{source}\t\t{source}\t{source}\n"
                                   f"model\tpair\t{source}\t{step}\t{target}\t{target}\n", encoding="utf-8")
                    return {"exit": 0}, log

                report = transition_ledger(out, self.lua, out, {}, Path(__file__), ["A", "B"],
                                           ("switch", "disabled"), lambda _: [], replay=replay)
                valid = path_step == "switch"
                self.assertEqual(report["complete"], valid)
                self.assertEqual(report["ordered_pairs_recorded"], 4)
                self.assertEqual(report["ordered_pairs_checked"], 4 if valid else 3)
                self.assertEqual(report["invalid_ordered_pairs"], 0 if valid else 1)

    def test_connected_wishlist_compare_requires_the_saved_helm_and_returns_to_its_exact_origin(self):
        from tools.forever_regression import connected_destinations, connected_states

        states = connected_states()
        for filtered in "01":
            empty, saved = "W" + filtered + "0", "W" + filtered + "1"
            details, menu, compare = (pane + filtered + "1" for pane in "YMZ")
            for action, target in (("inspect", details), ("compare", menu)):
                self.assertIsNone(connected_destinations(empty)[action])
                self.assertEqual(connected_destinations(saved)[action], target)
            self.assertEqual(connected_destinations(details), {"back": saved, "compare": compare})
            self.assertEqual(connected_destinations(menu), {"back": saved})
            self.assertEqual(connected_destinations(compare), {"back": details})
            for panel in "YMZ":
                self.assertNotIn(panel + filtered + "0", states)
                self.assertIn(panel + filtered + "1", states)
        reached = {"L00"}
        while True:
            expanded = reached | {target for state in reached for target in connected_destinations(state).values() if target}
            if reached == expanded:
                break
            reached = expanded
        self.assertEqual(reached, set(states))

    def test_connected_settings_draws_keep_the_selected_section_across_workspaces(self):
        from tools.forever_regression import connected_destinations, verify_connected_sections

        draws = [
            "publication\tS10\thighlights\tfirst\tS10\tS10",
            "connected-section\tS10\tgearhighlights",
            "publication\tS10\thighlights\tsettled\tS10\tS10",
            "connected-section\tS10\tgearhighlights",
            "publication\tS10\tback\tsettled\tL10\tL10",
            "publication\tL10\twishlist\tsettled\tW10\tW10\t1",
            "publication\tW10\tsettings\tfirst\tT10\tT10\t2",
            "connected-section\tT10\tgearhighlights",
            "publication\tT10\thidden\tsettled\tT10\tT10",
            "connected-section\tT10\thidden",
        ]
        verify_connected_sections(draws)
        for origin in ("S10", "T10"):
            edges = connected_destinations(origin)
            self.assertIsNone(edges["list"])
            for action in ("tooltips", "appearance", "hidden", "highlights"):
                self.assertEqual(edges[action], origin)
        for change in (draws[:1] + draws[2:], draws[:-1], draws + draws[-1:],
                       draws[:7] + [draws[7].replace("T10", "S10")] + draws[8:],
                       draws[:7] + [draws[7].replace("gearhighlights", "appearance")] + draws[8:]):
            with self.assertRaises(ValueError):
                verify_connected_sections(change)

    def test_connected_pair_requires_first_and_matching_settled_draws_from_its_own_execution(self):
        faults = {
            None: "",
            "missing-first": "lacks a matching first publication",
            "missing-settled": "lacks a matching settled publication",
            "wrong-display": "Settled display disagrees with walk destination",
            "wrong-execution": "Publication belongs to a different walk execution",
            "unplayed-prefix": "executed walk prefix",
        }
        for fault, reason in faults.items():
            with TemporaryDirectory() as scratch, self.subTest(fault=fault):
                out = Path(scratch)

                def replay(directory, receipt, source, _arguments, _inputs):
                    target = "B" if source == "A" else "A"
                    change = fault if source == "A" else None
                    rows = [f"model\tdirect\t{source}\tswitch\t{target}\t{target}",
                            f"model\tpair\t{source}\t\t{source}\t{source}",
                            f"walk-start\t{source}\t{source}\tswitch\t1"]
                    if change != "missing-first":
                        token = 2 if change == "wrong-execution" else 1
                        rows.append(f"publication\t{source}\tswitch\tfirst\tone of opening|{target}/ready\topening\t{token}")
                    if change != "missing-settled":
                        display = (source if change == "wrong-display" else target) + "/ready"
                        rows.append(f"publication\t{source}\tswitch\tsettled\t{display}\t{display}\t1")
                    rows.append(f"walk\t{source}\t{source}\tswitch\t{target}\t{target}")
                    sequence = "switch,switch,switch" if change == "unplayed-prefix" else "switch"
                    rows.append(f"model\tpair\t{source}\t{sequence}\t{target}\t{target}")
                    log = directory / f"{receipt}.log"
                    log.write_text("\n".join(rows) + "\n", encoding="utf-8")
                    return {"exit": 0}, log

                report = transition_ledger(out, self.lua, out, {}, Path(__file__), ["A", "B"],
                                           ("switch",), lambda _: [], replay=replay,
                                           publications_required=True, walk_pairs=True,
                                           settled_display=lambda destination: destination + "/ready")
                self.assertEqual(report["complete"], fault is None)
                self.assertEqual(report["continuous_walk_steps"], 2 if fault is None else 1)
                self.assertEqual(report["ordered_pairs_checked"], 4 if fault is None else 2)
                if fault:
                    progress = json.loads((out / "outstanding.json").read_text())
                    self.assertEqual(progress["pairs"], [["A", "A"], ["A", "B"]])
                    self.assertIn(reason, progress["invalid_source_logs"]["A"]["reason"])

    def test_transition_ledger_checks_an_independently_specified_destination(self):
        outcomes = {"A": {"switch": "B", "stay": "A"}, "B": {"switch": "A", "stay": "B"}}
        for fault in (None, "direct", "walk"):
            with TemporaryDirectory() as scratch, self.subTest(fault=fault):
                out = Path(scratch)

                def replay(directory, receipt, source, _arguments, _inputs):
                    other = outcomes[source]["switch"]
                    stay = other if source == "A" and fault == "direct" else source
                    action = "stay" if source == "A" and fault == "walk" else "switch"
                    lines = [
                        f"model\tdirect\t{source}\tswitch\t{other}\t{other}",
                        f"model\tdirect\t{source}\tstay\t{stay}\t{stay}",
                        f"model\tpair\t{source}\t\t{source}\t{source}",
                        f"walk-start\t{source}\t{source}\t{action}\t1",
                        f"publication\t{source}\t{action}\tfirst\t{other}\t{other}\t1",
                        f"publication\t{source}\t{action}\tsettled\t{other}\t{other}\t1",
                        f"walk\t{source}\t{source}\t{action}\t{other}\t{other}",
                        f"model\tpair\t{source}\t{action}\t{other}\t{other}",
                    ]
                    log = directory / f"{receipt}.log"
                    log.write_text("\n".join(lines) + "\n", encoding="utf-8")
                    return {"exit": 0}, log

                report = transition_ledger(out, self.lua, out, {}, Path(__file__), tuple(outcomes),
                                           ("switch", "stay"), lambda _: [], replay=replay,
                                           publications_required=True, walk_pairs=True, destinations=outcomes)
                self.assertEqual(report["complete"], fault is None)
                self.assertEqual(report["ordered_pairs_checked"], 4 if fault is None else 2)
                if fault is not None:
                    progress = json.loads((out / "outstanding.json").read_text())
                    self.assertIn(f"{fault.capitalize()} action disagrees with the independent destination table",
                                  progress["invalid_source_logs"]["A"]["reason"])
                    self.assertEqual(progress["publication_sources"], ["A"])

    def test_direct_publications_are_bound_to_the_actual_action(self):
        destinations = {"A": {"switch": "B"}, "B": {"switch": "A"}}
        for fault in (None, "missing-first", "wrong-settled"):
            with TemporaryDirectory() as scratch, self.subTest(fault=fault):
                out = Path(scratch)

                def replay(directory, receipt, source, _arguments, _inputs):
                    target = destinations[source]["switch"]
                    observed = source if source == "A" and fault == "wrong-settled" else target
                    lines = [f"direct-start\t{source}\tswitch\t1"]
                    if source != "A" or fault != "missing-first":
                        lines.append(f"publication\t{source}\tswitch\tfirst\tone of {target}|pending\tpending")
                    lines.extend([
                        f"publication\t{source}\tswitch\tsettled\t{observed}\t{observed}",
                        f"model\tdirect\t{source}\tswitch\t{target}\t{target}",
                        f"model\tpair\t{source}\t\t{source}\t{source}",
                        f"walk-start\t{source}\t{source}\tswitch\t1",
                        f"publication\t{source}\tswitch\tfirst\t{target}\t{target}\t1",
                        f"publication\t{source}\tswitch\tsettled\t{target}\t{target}\t1",
                        f"walk\t{source}\t{source}\tswitch\t{target}\t{target}",
                        f"model\tpair\t{source}\tswitch\t{target}\t{target}",
                    ])
                    log = directory / f"{receipt}.log"
                    log.write_text("\n".join(lines) + "\n", encoding="utf-8")
                    return {"exit": 0}, log

                report = transition_ledger(out, self.lua, out, {}, Path(__file__), tuple(destinations),
                                           ("switch",), lambda _: [], replay=replay, publications_required=True,
                                           walk_pairs=True, destinations=destinations, direct_publications_required=True)
                self.assertEqual(report["complete"], fault is None)
                self.assertEqual(report["direct_checked"], 2 if fault is None else 1)
                self.assertEqual(report["ordered_pairs_recorded"], 4 if fault is None else 2)
                if fault:
                    progress = json.loads((out / "outstanding.json").read_text(encoding="utf-8"))
                    self.assertEqual(progress["direct"], [["A", "switch"]])
                    error = "first or settled" if fault == "missing-first" else "settled display disagrees"
                    self.assertIn(error, progress["invalid_source_logs"]["A"]["reason"])

    def test_invalid_source_log_preserves_other_replays_and_outstanding_cases(self):
        with TemporaryDirectory() as scratch:
            out = Path(scratch)

            def replay(directory, receipt, source, _arguments, _inputs):
                progress = json.loads((out / "outstanding.json").read_text())
                self.assertFalse(progress["aggregate_ready"])
                self.assertFalse((out / "publications.json").exists())
                target = "B" if source == "A" else "A"
                log = directory / f"{receipt}.log"
                log.write_text(f"model\tdirect\t{source}\tswitch\t{target}\t{target}\n"
                               f"publication\t{source}\tswitch\tfirst\tone of {target}|preparing\tpreparing\n"
                               f"model\tpair\t{source}\t\t{source}\t{source}\n"
                               f"model\tpair\t{source}\tswitch\t{target}\t{target}\n",
                               encoding="utf-8")
                if source == "A":
                    with log.open("a", encoding="utf-8") as stream:
                        stream.write("publication\tA\tswitch\tsettled\tone of B|preparing\tA\n")
                return {"exit": 0}, log

            report = transition_ledger(out, self.lua, out, {}, Path(__file__), ["A", "B"], ("switch",),
                                       lambda _: [], replay=replay, publications_required=True)
            self.assertFalse(report["complete"])
            self.assertEqual(report["invalid_source_logs"], 1)
            self.assertEqual(report["direct_checked"], 1)
            self.assertEqual(report["ordered_pairs_recorded"], 2)
            self.assertEqual(report["publications_checked"], 1)
            progress = json.loads((out / "outstanding.json").read_text())
            self.assertTrue(progress["aggregate_ready"])
            self.assertEqual(progress["direct"], [["A", "switch"]])
            self.assertEqual(progress["publication_sources"], ["A"])
            self.assertEqual(progress["invalid_source_logs"]["A"]["line"], 5)
            self.assertEqual(progress["invalid_source_logs"]["A"]["log"], "from-41.log")
            publication = json.loads((out / "publications.json").read_text())[0]
            self.assertEqual(publication["replay_start"], "B")
            self.assertEqual(publication["expected"], "one of A|preparing")
            self.assertEqual(publication["observed"], "preparing")

    def test_transition_resume_replays_only_invalidated_successful_origins(self):
        with TemporaryDirectory() as scratch:
            out = Path(scratch)
            driver = out / "fixture.lua"
            driver.write_text(r'''
local path, source = arg[1], arg[2]
local output = assert(io.open(path .. "/launches.txt", "a"))
output:write(source, string.char(10))
output:close()
local target = source == "A" and "B" or "A"
print("model", "direct", source, "switch", target, target)
print("publication", source, "switch", "first", target, target)
print("model", "pair", source, "", source, source)
print("model", "pair", source, "switch", target, target)
local repaired = io.open(path .. "/repaired.txt", "r")
if repaired then repaired:close() end
if source == "A" and not repaired then
    print("publication", source, "switch", "settled", target, source)
end
''', encoding="utf-8")

            def check():
                return transition_ledger(out, self.lua, out, {}, driver, ("B", "A"), ("switch",),
                                         lambda start: [start], publications_required=True)

            first = check()
            self.assertEqual(first["invalid_source_logs"], 1)
            self.assertEqual(first["direct_checked"], 1)
            (out / "repaired.txt").touch()

            def interrupt(directory, name, command, key, **kwargs):
                if key["state"] == "A":
                    raise InterruptedError("Before deciding the replacement origin")
                return run_once(directory, name, command, key, **kwargs)

            with patch("tools.forever_regression.run_once", side_effect=interrupt):
                with self.assertRaises(InterruptedError):
                    check()
            progress = json.loads((out / "outstanding.json").read_text(encoding="utf-8"))
            self.assertEqual(progress["pending_invalidated_origins"], ["A"])
            self.assertEqual(progress["checkpoint_reuses"], ["B"])
            self.assertEqual(len(list((out / "invalidated").rglob("from-41.log"))), 1)
            report = check()
            self.assertTrue(report["complete"])
            self.assertEqual(report["checkpoint_reuses"], 1)
            self.assertEqual((out / "launches.txt").read_text(encoding="utf-8").splitlines(), ["B", "A", "A"])

    def test_failed_transition_origin_does_not_credit_its_successful_prefix(self):
        with TemporaryDirectory() as scratch:
            out = Path(scratch)

            def replay(directory, receipt, source, _arguments, _inputs):
                target = "B" if source == "A" else "A"
                log = directory / f"{receipt}.log"
                log.write_text(f"model\tdirect\t{source}\tswitch\t{target}\t{target}\n"
                               f"model\tpair\t{source}\t\t{source}\t{source}\n"
                               f"model\tpair\t{source}\tswitch\t{target}\t{target}\n", encoding="utf-8")
                return {"exit": int(source == "A")}, log

            report = transition_ledger(out, self.lua, out, {}, Path(__file__), ("A", "B"), ("switch",),
                                       lambda _: [], replay=replay)
            self.assertFalse(report["complete"])
            self.assertEqual(report["direct_checked"], 1)
            self.assertEqual(report["ordered_pairs_checked"], 2)

    def test_native_load_completion_event_does_not_request_itself_again(self):
        for synchronous in (False, True):
            for event_first in (False, True):
                with self.subTest(synchronous=synchronous, event_first=event_first):
                    self.run_lua(f'local synchronous, eventFirst = {str(synchronous).lower()}, {str(event_first).lower()}\n' + r'''
addon:InitUIEvents()
local requests, callbacks = 0, 0
rating.ReadNative = function() return {id=900003, key='900003', stats={stamina=9}} end
Item = {CreateFromItemID=function(_, id) return {ContinueOnItemLoad=function(_, callback)
    requests = requests + 1
    -- Blizzard's ItemEventListener is registered before addon event frames.
    -- It fires the callback before the addon receives that same completion.
    local function complete()
        callbacks = callbacks + 1
        if eventFirst then H.fireEvent('ITEM_DATA_LOAD_RESULT', id, true) end
        callback()
        if not eventFirst then H.fireEvent('ITEM_DATA_LOAD_RESULT', id, true) end
    end
    if synchronous then complete() else C_Timer.After(0, complete) end
end} end}
ui:QueueStatLoads({[900003]=true})
for frame = 1, 120 do H.now = H.now + 1/60; H.tick() end
assert(#H.errors == 0)
assert(requests == 1 and callbacks == 1,
    'A completed item requested itself again: '..requests..' requests, '..callbacks..' callbacks')
assert(ui.statLoadStates[900003].ready)
''')

    def test_native_completion_cannot_rearm_exhausted_stats_and_later_facts_recover(self):
        self.run_lua(r'''
addon:InitUIEvents()
local requests, ready, invalidations = 0, false, 0
rating.ReadNative = function()
    if ready then return {id=900003,key='900003',stats={stamina=9}} end
    return nil, 'loading'
end
rating.InvalidateItem = function() invalidations = invalidations + 1 end
Item = {CreateFromItemID=function(_, id) return {ContinueOnItemLoad=function(_, callback)
    requests = requests + 1
    C_Timer.After(0, function() callback(); H.fireEvent('ITEM_DATA_LOAD_RESULT', id, true) end)
end} end}
ui:QueueStatLoads({[900003]=true})
for frame=1,600 do H.now=H.now+1/60; H.tick() end
assert(requests == 4 and ui.statLoadStates[900003].exhausted and invalidations == 1)
for i=1,20 do H.fireEvent('ITEM_DATA_LOAD_RESULT',900003,true) end
assert(requests == 4 and invalidations == 1, 'Unchanged completion events restarted exhausted requests')
ready = true
H.fireEvent('ITEM_DATA_LOAD_RESULT',900003,true)
assert(ui.statLoadStates[900003].ready and not ui.statLoadStates[900003].exhausted)
assert(requests == 4 and invalidations == 2, 'Late native facts failed to update without a new request')
for i=1,20 do H.fireEvent('ITEM_DATA_LOAD_RESULT',900003,true) end
assert(requests == 4 and invalidations == 2)
assert(#H.errors == 0)
''')

    def test_logout_diagnostics_are_bounded_and_preserve_settings(self):
        self.run_lua(r'''
H.settle()
GetBuildInfo = function() return 'Forever', '71091' end
local character, profile = addon:GetCharacterDB(), addon:GetAccountDB().profile
local bank = character.bankCache
local stats = ui:GetPerformanceStats()
stats.reasons = {}
for i = 1, 100 do stats.reasons['reason-'..i] = i end
ui:RecordRuntimeEvent('ui/BAG_UPDATE_DELAYED', 4)
ui:RecordRuntimeEvent('ui/BAG_UPDATE_DELAYED', 2)
rating:QueueWork(1, function() end, function() return true end)
SlashCmdList = {}; strmatch = string.match
assert(loadfile('Core.lua'))('BigBiSList', {})
H.fireEvent('PLAYER_LOGOUT')
local saved = character.runtimeDiagnostics
assert(saved.build == '71091' and saved.queuedJobs == 1 and #saved.jobs == 1)
assert(saved.stats.events['ui/BAG_UPDATE_DELAYED'].count == 2)
assert(saved.stats.events['ui/BAG_UPDATE_DELAYED'].totalMs == 6)
assert(saved.stats.events['ui/BAG_UPDATE_DELAYED'].maxMs == 4)
local count = 0; for _ in pairs(saved.stats.reasons) do count = count + 1 end
assert(count == 64)
assert(character.bankCache == bank and addon:GetAccountDB().profile == profile)
ui:RecordRuntimeEvent('ui/BAG_UPDATE_DELAYED', 1)
assert(saved.stats.events['ui/BAG_UPDATE_DELAYED'].count == 2, 'Saved snapshot changed with runtime state')
ui:SavePerformanceDiagnostics()
assert(character.runtimeDiagnostics ~= saved)
H.settle()
assert(#H.errors == 0)
''')

    def test_failed_ownership_worker_allows_next_equipment_event(self):
        self.run_lua(r'''
ui.frame = CreateFrame("Frame", nil, UIParent)
ui.frame:Hide()
local build, calls = ui.BuildOwnedItems, 0
ui.BuildOwnedItems = function() calls = calls + 1; error("one-time inventory failure") end
ui:QueueOwnershipCheck("first event"); H.settle()
assert(#H.errors == 1 and calls == 1)
assert(not ui.ownershipCheck, "failed ownership work remained pending")
ui.BuildOwnedItems = function(self) calls = calls + 1; return build(self) end
ui:QueueOwnershipCheck("next equipment event"); H.settle()
assert(calls == 2 and not ui.ownershipCheck and #H.errors == 1)
''')

    def test_failed_ownership_publication_reports_recovery_after_clearing_its_handle(self):
        self.run_lua(r'''
ui.frame=CreateFrame("Frame",nil,UIParent);ui.frame:Hide()
local invalidate,reported=ui.Invalidate,0
ui.Invalidate=function() error("one-time publication failure") end
ui.ReportGearWorkFailure=function() reported=reported+1 end
ui:QueueOwnershipCheck("equipment");H.settle()
assert(not ui.ownershipCheck and #H.errors==1)
assert(reported==1 and ui.ownershipError,"publication failure lost its recovery notice")
ui.Invalidate=invalidate
ui:QueueOwnershipCheck("next equipment");H.settle()
assert(not ui.ownershipCheck and ui.currentOwned and not ui.ownershipError)
''')

    def test_equipment_event_during_a_failed_ownership_scan_is_not_lost(self):
        self.run_lua(r'''
ui.frame=CreateFrame("Frame",nil,UIParent);ui.frame:Hide()
local build,calls=ui.BuildOwnedItems,0
function ui:BuildOwnedItems(...)
    calls=calls+1
    if calls==1 then
        self:QueueOwnershipCheck("newer equipment event")
        error("failed older scan")
    end
    return build(self,...)
end
ui:QueueOwnershipCheck("equipment");H.settle()
assert(calls==2 and not ui.ownershipCheck and ui.currentOwned,"the queued newer event was lost")
assert(#H.errors==1)
''')

    def test_defense_skill_changes_invalidate_personal_comparisons_once(self):
        self.run_lua(r'''
local base=295
UnitDefense = nil
UnitDefenseSkill = function(unit) assert(unit == "player"); return base, 140 end
level = 60
-- The shared tooltip fixture removes modeled purposes. Supply the live
-- Protection reference for the skill event exercised by this unit control.
local profile = BigBiSListData.character_scoring.profiles["Paladin/Protection"]
profile.scenarios.pre_raid.purpose_models = {{id = "survival", defense_reference = {minimum_level = 60}}}
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Protection", "PR", "By Slot")
addon:RefreshTooltipPlayerContext()
addon:InitUIEvents()
ui.defenseSignature=ui:GetDefenseSignature()
assert(ui.defenseSignature == "295/140", "The fixture did not get a live Defense reference")
local scoring=addon.ForeverScoring
local before=scoring.revision or 0
H.fireEvent("SKILL_LINES_CHANGED");H.settle()
assert((scoring.revision or 0)==before,"unchanged Defense invalidated comparisons")
base=300
H.fireEvent("SKILL_LINES_CHANGED");H.settle()
assert(scoring.revision>before,"trained Defense left the old requirement verdict cached")
local changed=scoring.revision
H.fireEvent("SKILL_LINES_CHANGED");H.settle()
assert(scoring.revision==changed)
''')

    def test_authored_runtime_strings_have_no_unsupported_math_or_arrow_glyphs(self):
        for path in Path(ADDON_DIR).glob("*.lua"):
            if not path.is_file() or path.name in {
                "Data.lua", "DataForever.lua", "GuideDataForever.lua", "GuideRanksForever.lua",
            }:
                continue
            text = path.read_text(encoding="utf-8")
            self.assertNotRegex(text, "[\u2190-\u21ff\u2212]", path.name)
            self.assertNotIn("score points", text, path.name)
            self.assertNotIn(" p" + "ts", text, path.name)

    def test_runtime_compiler_checks_syntax_without_executing_the_source(self):
        with TemporaryDirectory() as directory:
            source = Path(directory) / "check.lua"
            source.write_text('error("This must not execute")', encoding="utf-8")
            command = [self.lua, "tools/check_lua.lua", str(source)]
            result = subprocess.run(command, cwd=ADDON_DIR, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            source.write_text("local =", encoding="utf-8")
            result = subprocess.run(command, cwd=ADDON_DIR, capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("check.lua", result.stderr)

    def test_absent_item_api_has_a_stable_recoverable_state(self):
        self.run_lua(r'''
Item=nil
for i=1,20 do ui:QueueStatLoads({[900003]=true}) end
assert(ui.statLoadStates[900003].exhausted and not ui.pendingItemLoads[900003].requested)
assert(#H.errors==0)
local requests=0
Item={CreateFromItemID=function() return {ContinueOnItemLoad=function(_,callback) requests=requests+1;callback() end} end}
ui:RetryItemStats(900003)
assert(requests==1)
''')

    def test_repeated_item_data_events_compare_facts_before_invalidating(self):
        self.run_lua(r'''
local facts={id=900003,key="900003",name="Bag ring",slot="Ring",level=1,stats={stamina=9}}
rating.ReadNative=function() return facts end
Item={CreateFromItemID=function() return {ContinueOnItemLoad=function(_,callback) callback() end} end}
local invalidations=0
rating.InvalidateItem=function() invalidations=invalidations+1 end
ui:QueueStatLoads({[900003]=true})
assert(invalidations==1)
for i=1,20 do ui:RetryItemStats(900003) end
assert(invalidations==1,"identical item facts invalidated scoring")
facts.stats.stamina=10
ui:RetryItemStats(900003)
assert(invalidations==2,"a real stat change was ignored")
''')

    def test_stats_can_join_an_outstanding_metadata_request(self):
        self.run_lua(r'''
local requests,callback=0
Item={CreateFromItemID=function() return {ContinueOnItemLoad=function(_,done) requests=requests+1;callback=done end} end}
ui.pendingItemLoads={[900003]={subscribers={}}}
ui:RequestItemPresentation(900003)
assert(not ui.statLoadStates)
ui:QueueStatLoads({[900003]=true})
assert(requests==1 and ui.statLoadStates[900003].attempts==1)
rating.ReadNative=function() return {id=900003,key="900003",stats={stamina=9}} end
callback()
assert(ui.statLoadStates[900003].ready and not ui.pendingItemLoads[900003])
''')

    def test_native_failure_does_not_request_again_when_the_row_redraws(self):
        self.run_lua(r'''
addon:InitUIEvents()
local id, requests = 900003, 0
local button = CreateFrame("Button", nil, UIParent)
button.icon = button:CreateTexture(nil, "ARTWORK")
local label = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
label:SetWidth(200)
H.coldItems[id] = true
Item = {CreateFromItemID = function(_, requested)
    return {ContinueOnItemLoad = function(_, callback)
        requests = requests + 1
        callback(requested, false)
        H.fireEvent("ITEM_DATA_LOAD_RESULT", requested, false)
    end}
end}
for i = 1, 20 do ui:SetItemButton(button, id, label, "Fallback", 2) end
assert(requests == 1, "A failed load retried on redraw: " .. requests)
assert(ui.pendingItemLoads[id].failed and #H.errors == 0)
H.coldItems[id] = nil
H.fireEvent("ITEM_DATA_LOAD_RESULT", id, true)
assert(ui.itemPresentationCache[id].loaded and label:GetText() ~= "Fallback")
assert(not ui.pendingItemLoads[id] and requests == 1)
''')

    def test_native_sell_price_is_available_for_warm_and_cold_rows(self):
        self.run_lua(r'''
local warm, cold = 900003, 900004
local function getInfo(id)
    return "Price fixture", "item:" .. id, 2, 10, 1, "Armor", "Misc", 1, "INVTYPE_FINGER", 15, 9876
end
local button = CreateFrame("Button", nil, UIParent)
button.icon = button:CreateTexture(nil, "ARTWORK")
C_Item = {GetItemInfo = getInfo}
ui:SetItemButton(button, warm)
assert(ui.itemPresentationCache[warm].price == 9876, "Warm row lost sell price")
local loaded
C_Item.GetItemInfo = function(id) if loaded then return getInfo(id) end end
Item = {CreateFromItemID = function(_, id)
    return {ContinueOnItemLoad = function(_, callback)
        loaded = true
        callback(id, true)
    end}
end}
ui:SetItemButton(button, cold)
assert(ui.itemPresentationCache[cold].price == 9876, "Callback lost sell price")
''')

    def test_row_rebind_detaches_subscribers_and_timeout_cancels_native_callback(self):
        self.run_lua(r'''
local first, second, third = 900003, 900004, 900005
H.coldItems[first], H.coldItems[second], H.coldItems[third] = true, true, true
local callbacks, cancellations = {}, {}
Item = {CreateFromItemID = function(_, id)
    return {ContinueWithCancelOnItemLoad = function(_, callback)
        callbacks[id] = callback
        return function() cancellations[id] = (cancellations[id] or 0) + 1 end
    end}
end}
local button = CreateFrame("Button", nil, UIParent)
button.icon = button:CreateTexture(nil, "ARTWORK")
ui:SetItemButton(button, first)
local firstRequest = ui.pendingItemLoads[first]
ui:SetItemButton(button, second)
assert(firstRequest.subscribers[button] == nil, "Rebind retained the old subscriber")
local secondRequest = ui.pendingItemLoads[second]
ui:ResetEntityButton(button)
assert(secondRequest.subscribers[button] == nil, "Reset retained the old subscriber")
ui:SetItemButton(button, third)
local thirdRequest = ui.pendingItemLoads[third]
ui:SetSpellButton(button, 12345)
assert(thirdRequest.subscribers[button] == nil, "Spell retained the old subscriber")
H.now = H.now + 6
H.tick()
assert(cancellations[first] == 1 and cancellations[second] == 1 and cancellations[third] == 1)
H.coldItems[first] = nil
callbacks[first](first, true)
assert(firstRequest.failed and not ui.itemPresentationCache[first], "Late success overwrote a timed-out generation")
assert(button.entityType == "spell" and #H.errors == 0)
''')

    def test_failed_preparation_publication_retains_last_valid_result(self):
        self.run_lua(r'''
local request = {result = "prior valid result"}
rating:StartPreparation(request, "replace", function() return "unpublished" end,
    function() return true end, function() error("publication failed") end)
H.settle()
assert(request.state == "failed" and request.result == "prior valid result")
assert(request.lastValid == "prior valid result" and not request.job and #H.errors == 1)
''')

    def test_replaced_preparation_cannot_overwrite_new_request_state(self):
        self.run_lua(r'''
local request = {}
local states = {}
local previous = rating:StartPreparation(request, "old", function()
    while true do coroutine.yield() end
end, function() return true end, function() error("superseded publication") end, 0)
H.now = H.now + 1/60; H.tick()
assert(previous.state == "queued" and previous.slices > 0)
rating:StartPreparation(request, "new", function()
    states[#states + 1] = request.state
    return "ready"
end, function()
    states[#states + 1] = request.state
    return true
end, nil, 0)
H.settle()
assert(previous.state == "cancelled" and request.state == "ready" and request.result == "ready")
for _, state in ipairs(states) do assert(state ~= "cancelled", "Old cleanup overwrote replacement state") end
assert(not request.job and #H.errors == 0)
''')

    def test_missing_callback_times_out_and_old_callback_cannot_publish_after_retry(self):
        self.run_lua(r'''
addon:InitUIEvents()
local callbacks={}
Item={CreateFromItemID=function() return {ContinueOnItemLoad=function(_,done) callbacks[#callbacks+1]=done end} end}
rating.ReadNative=function() return nil,'loading' end
ui:QueueStatLoads({[900003]=true})
H.now=H.now+6;H.tick()
assert(ui.statLoadStates[900003].exhausted and not ui.pendingItemLoads[900003].requested)
ui:RetryItemStats(900003)
assert(#callbacks==2)
local state=ui.statLoadStates[900003]
callbacks[1]()
H.fireEvent("ITEM_DATA_LOAD_RESULT",900003,false)
callbacks[2](900004, true)
assert(ui.statLoadStates[900003]==state and ui.pendingItemLoads[900003].requested)
rating.ReadNative=function() return {id=900003,key='900003',stats={stamina=9}} end
callbacks[2]()
assert(ui.statLoadStates[900003].ready and not ui.pendingItemLoads[900003])
''')

    def test_terminal_cleanup_and_stale_publication(self):
        self.run_lua(r'''
local published, finished, current = 0, {}, true
local function done(job) finished[#finished + 1] = job.state end
local stale = rating:QueueWork(0, function() current = false; return "stale" end,
    function() return current end, function() published = published + 1 end, false, done)
H.settle()
assert(published == 0 and stale.state == "cancelled")
local failed = rating:QueueWork(0, function() return "ready" end, function() return true end,
    function() error("failed publication") end, false, done)
H.settle()
assert(failed.state == "failed" and #H.errors == 1)
local cancelled = rating:QueueWork(0, function() error("must not run") end,
    function() return true end, nil, false, done)
cancelled:Cancel(); cancelled:Cancel(); H.settle()
assert(cancelled.state == "cancelled")
assert(#finished == 3 and table.concat(finished, ",") == "cancelled,failed,cancelled")
assert(not rating.work and #rating.workQueue == 0)
''')

    def test_first_open_failure_shows_retry_and_recovers(self):
        script = r'''
local build, failed=ui.BuildOwnedItems,false
function ui:BuildOwnedItems(...)
    if not failed then failed=true; error("one-time first-open failure") end
    return build(self,...)
end
ui:Open();H.settle()
assert(failed and #H.errors==1 and ui.guideOpenNotice:IsVisible())
assert(ui.gearWorkError and ui.gearWorkError:find("one-time first-open failure",1,true))
assert(ui.guideOpenNotice.retry:IsVisible())
ui.guideOpenNotice.retry:Click();H.settle()
assert(ui.renderModel and ui.hasRenderedContent and not ui.openingGuide and #H.errors==1)
assert(not ui.guideOpenNotice:IsVisible())
'''
        result=subprocess.run([self.lua,"-"],cwd=ADDON_DIR,input=SETUP+script,
                              encoding="utf-8",capture_output=True,timeout=60)
        self.assertEqual(result.returncode,0,result.stderr or result.stdout)

    def test_failed_wishlist_refresh_keeps_prior_list_and_offers_explicit_retry(self):
        script = r'''
level=60;addon:RefreshTooltipPlayerContext()
addon:SetContentMode("endgame")
addon:SetSelection("Paladin","Retribution","PR","Wishlist")
addon:GetCharacterDB().wishlist["9479"]=true
ui:Open();H.settle()
local previous=assert(ui.renderModel)
assert(previous.rowCount>0 and not ui.retryGearWorkButton:IsShown())
local original,broken,attempts=addon.GetWishlistRows,true,0
function addon:GetWishlistRows(...)
    attempts=attempts+1
    if broken then error("one-time Wishlist preparation failure") end
    return original(self,...)
end
addon:GetCharacterDB().wishlist["7719"] = true
ui:Invalidate("query","fixture refresh")
ui:ScheduleRefresh(nil,"fixture refresh")
H.settle()
assert(ui.renderModel==previous and attempts==1 and #H.errors==1)
assert(ui.retryGearWorkButton:IsVisible() and not rating.workScheduled)
broken=false
ui.retryGearWorkButton:Click()
H.settle()
assert(ui.renderModel and ui.renderModel~=previous and ui.renderModel.rowCount>0)
assert(attempts==2 and not ui.retryGearWorkButton:IsShown() and #H.errors==1)
'''
        result = subprocess.run([self.lua, "-"], cwd=ADDON_DIR, input=SETUP + script,
                                encoding="utf-8", capture_output=True, timeout=60)
        self.assertEqual(result.returncode, 0, result.stderr or result.stdout)

    def test_failed_details_calculation_settles_until_explicit_retry(self):
        script = r'''
ui:Open();H.settle()
ui:SetFilter("slots",{Head=true});H.settle()
ui.slotContextFrame.compareButton:Click();H.settle()
local row=assert(ui.slotComparison.rows[2])
local attempts,broken,finished=0,true,false
function rating:SwapExplanationPending() return not finished end
function rating:QueueSwapExplanation(_,priority,current,ready)
    return self:QueueWork(priority, function()
        attempts=attempts+1
        if broken then error("Details calculation failed") end
        finished=true
    end,current,ready)
end
ui:ShowComparisonDetails(row)
H.settle()
assert(attempts==1 and ui.retryGearWorkButton:IsVisible() and #H.errors==1)
for i=1,3 do
    ui.detailsRenderSignature=nil
    ui:RefreshDetailsLayout()
    H.settle()
end
assert(attempts==1 and not rating.workScheduled)
broken=false
ui.retryGearWorkButton:Click();H.settle()
assert(finished and attempts==2 and not ui.retryGearWorkButton:IsShown() and #H.errors==1)
'''
        result = subprocess.run([self.lua, "-"], cwd=ADDON_DIR, input=SETUP + script,
                                encoding="utf-8", capture_output=True, timeout=60)
        self.assertEqual(result.returncode, 0, result.stderr or result.stdout)

    def test_unchanged_warm_tooltip_and_recommendation_colors(self):
        self.run_lua(r'''
addon:GetAccountDB().profile.tooltips.compact = true
H.equipped[11], H.equipped[12] = 900001, 900002
addon:RefreshTooltipPlayerContext()
showNative(GameTooltip, "item:900003"); H.settle()
local before = GameTooltip.rebuilds or 0
for i=1,5 do addon:ScheduleItemTooltipRefresh(); H.settle() end
assert((GameTooltip.rebuilds or 0) == before, "unchanged content was rebuilt")
for grade=2,5 do
    local expected = {GetItemQualityColor(grade)}
    local actual = {addon.Widgets:RecommendationColor({grade=grade,tone="gain"})}
    for i=1,3 do assert(expected[i] == actual[i]) end
end
local expected = {addon.Widgets:GearAdviceColor("loss")}
local actual = {addon.Widgets:RecommendationColor({grade=5,tone="loss"})}
for i=1,3 do assert(expected[i] == actual[i]) end
assert(#H.errors == 0, table.concat(H.errors,"\n"))
''')

    def test_queued_guide_refresh_cannot_reset_a_later_hover_of_the_same_row(self):
        self.run_lua(r'''
local widgets=addon.Widgets
GameTooltip.rowColors={}
local row=CreateFrame("Frame",nil,UIParent)
row.subText=row:CreateFontString(nil,"OVERLAY");row.subText:SetWidth(300)
row.iconButton=CreateFrame("Button",nil,row)
row.cells,row.cellHovers,row.__bigBisBoundRenderEntry={},{},{}
row.gearAdvice={today="Earlier advice"}
row.boundData={advice="Earlier advice"}
ui.GetLevelingGearView=function(_,data) return {today=data.advice} end
ui.UpdateRowOwnership=function() end
ui.QueueGearRowExplanation=function() end
ui.IsCurrentRenderFrame=function(_,frame) return frame==row end
widgets:BindTooltip(row.iconButton,function() GameTooltip:AddLine(row.boundData.advice) end)
row.iconButton:GetScript("OnEnter")(row.iconButton)
ui:UpdateGuideRowAdvice(row,{advice="New advice"})
row.iconButton:GetScript("OnLeave")(row.iconButton)
row.iconButton:GetScript("OnEnter")(row.iconButton)
local show,resets=widgets.ShowBoundTooltip,0
function widgets:ShowBoundTooltip(...) resets=resets+1;return show(self,...) end
H.settle()
assert(resets==0,"an earlier hover reset the later hover")
assert(GameTooltip:GetOwner()==row.iconButton and table.concat(GameTooltip.lines,"\n"):find("New advice",1,true))
assert(#H.errors==0,table.concat(H.errors,"\n"))
''')

    def test_item_actions_use_item_rows_and_rebind_the_icon(self):
        self.run_lua(r'''
local parent = CreateFrame("Frame", nil, UIParent); parent:SetSize(800,200)
local first = {kind="item-action",item={item_id=900001,name="Stronger ring"},title="Stronger ring",height=36,detail="Equipped"}
local row = ui:CreateVirtualListAction(parent,0,first)
assert(row.iconButton and row.iconButton.icon and not row.nativePanel)
assert(row.iconButton.itemId == 900001 and row.label:GetText() == "Stronger ring")
local second = {kind="item-action",item={item_id=900004,name="Bank ring"},title="Bank ring",height=36,detail="Bank"}
assert(ui:CreateVirtualListAction(parent,0,second,row) == row)
assert(row.iconButton.itemId == 900004 and row.label:GetText() == "Bank ring")
assert(row:GetScript("OnMouseUp"))
local control = ui:CreateVirtualListAction(parent,-40,{kind="action",title="Control",height=28})
assert(control.nativePanel and not control.iconButton)
assert(#H.errors == 0, table.concat(H.errors,"\n"))
''')

    def test_item_api_failure_can_recover_on_a_new_data_event(self):
        self.run_lua(r'''
addon:InitUIEvents()
Item = {CreateFromItemID = function() error("item API temporarily unavailable") end}
ui:QueueStatLoads({[900003]=true})
assert(ui.pendingItemLoads[900003].failed and not ui.pendingItemLoads[900003].requested)
ui:QueueStatLoads({[900003]=true})
assert(#H.errors == 1)
Item.CreateFromItemID = function() error('Loaded data must not be requested again') end
rating.ReadNative = function() return {id=900003,key='900003',stats={stamina=9}} end
H.fireEvent('ITEM_DATA_LOAD_RESULT',900003,true)
assert(ui.statLoadStates[900003].ready and #H.errors == 1)
assert(ui.itemPresentationCache[900003].loaded and not ui.pendingItemLoads[900003])
''')

    def test_metadata_without_stats_cannot_rebuild_forever_and_event_recovers(self):
        self.run_lua(r'''
addon:GetAccountDB().profile.tooltips.compact = true
H.equipped[11], H.equipped[12] = 900001, 900002
BigBiSListData.stat_rank.item_fields[8] = "stats_unavailable"
rows["900003"][8] = true
local read, ready, requests = rating.ReadNative, false, 0
rating.ReadNative = function(self, id, ...)
    if id == 900003 then
        if ready then return {id=id, key=tostring(id), name="Bag ring", slot="Ring", level=1, stats={stamina=9}} end
        return nil, "loading"
    end
    return read(self, id, ...)
end
Item = {CreateFromItemID = function(_, id)
    return {ContinueOnItemLoad = function(_, callback) requests = requests + 1; callback() end,
        GetItemName = function() return "Bag ring" end,
        GetItemLink = function() return "item:" .. id end,
        GetItemIcon = function() return 1 end}
end}
addon:RefreshTooltipPlayerContext()
showNative(GameTooltip, "item:900003")
for i=1,600 do H.tick(); H.now = H.now + 1/60 end
assert(requests <= 4, "unbounded metadata retries: " .. requests)
assert((GameTooltip.rebuilds or 0) <= 2, "unchanged stats repeatedly rebuilt tooltip")
local rebuilds, before = GameTooltip.rebuilds or 0, requests
for i=1,120 do H.tick(); H.now = H.now + 1/60 end
assert(requests == before and (GameTooltip.rebuilds or 0) == rebuilds)
ready = true
ui:RetryItemStats(900003)
H.settle()
excludes(GameTooltip, "Waiting for item stats")
assert(#H.errors == 0, table.concat(H.errors, "\n"))
''')


if __name__ == "__main__":
    unittest.main()
