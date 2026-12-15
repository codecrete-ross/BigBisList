"""Private outbox behavior with tiny source and installation fixtures."""
from __future__ import annotations

from copy import deepcopy
from hashlib import sha256
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from tools import forever_handoffs as handoffs


TIP = "a" * 40
LIVE = "b" * 40


def receipt(*extra_files):
    names = [handoffs.TOC, "ForeverEnhancements.lua", *extra_files]
    files = {name: {"bytes": 3, "sha256": sha256(b"lua").hexdigest()} for name in names}
    inventory = sha256(json.dumps(files, sort_keys=True, separators=(",", ":")).encode()).hexdigest()
    return {
        "action": "install", "source_commit": LIVE, "version": 2,
        "client_build": {"forever_rows": [{"Product": "wowf", "Active": "1", "Version": "1.60.1.71427"}]},
        "target": r"G:\Battle.net Games\World of Warcraft\_forever_\Interface\AddOns\BigBiSList",
        "player_access": {"standard_user": True, "sid": "fixture", "toc": handoffs.TOC,
                          "inventory_sha256": inventory, "file_count": len(files)},
        "files": files, "package": {"sha256": "0" * 64}, "file_count": len(files),
        "missing_files": [], "extra_files": [], "mismatched_files": [],
        "rollback_verified": True, "rollback_copy": "private",
    }


class HandoffTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.db = self.connect()
        self.events = {"P30-endgame-pr-v1": TIP}

    def connect(self):
        db = handoffs.open_queue(self.root / "db.sqlite3")
        self.addCleanup(db.close)
        return db

    def test_registered_owners(self):
        for plan, _ in handoffs.ROUTES.values():
            self.assertRegex(handoffs.owner(plan), "^[a-f0-9-]{36}$")
        self.assertNotEqual(handoffs.owner("28"), handoffs.owner("33"))

    def test_competing_workers_do_not_reassign_or_resend(self):
        other = self.connect()
        task, = handoffs.claim(self.db, self.events, 1)
        self.assertEqual([], handoffs.claim(other, self.events, 2))
        with self.assertRaises(ValueError):
            handoffs.acknowledge(other, task["token"], handoffs.owner("28"), 4)
        handoffs.acknowledge(self.db, task["token"], task["thread"], 5)
        handoffs.acknowledge(other, task["token"], task["thread"], 6)
        self.assertEqual([], handoffs.claim(self.connect(), {task["task"]: LIVE}, 10000))
        self.assertEqual(5, other.execute("SELECT delivered FROM notices").fetchone()[0])

    def test_interruption_recovers_only_still_eligible_work(self):
        old, = handoffs.claim(self.db, self.events, 1)
        other = self.connect()
        self.assertEqual([], handoffs.claim(other, {}, 2000))
        new, = handoffs.claim(other, self.events, 2100)
        self.assertEqual((old["task"], old["thread"]), (new["task"], new["thread"]))
        self.assertNotEqual(old["token"], new["token"])
        with self.assertRaises(ValueError):
            handoffs.acknowledge(self.db, old["token"], old["thread"], 2101)

    @patch.object(handoffs, "contains", return_value=True)
    @patch.object(handoffs, "package_inventory", return_value=([], [handoffs.TOC, "ForeverEnhancements.lua"]))
    @patch.object(handoffs, "git", return_value=b"lua")
    def test_verified_readback_and_stale_cache(self, git, _, contains):
        raw = json.dumps(receipt()).encode()
        path = self.root / "receipt.json"
        path.write_bytes(raw)
        with patch.object(handoffs, "source_events", return_value=[]):
            events, warnings = handoffs.discover(self.db, TIP, path)
            self.assertEqual({"P33-30-v1": LIVE, "P30-installed-v1": LIVE}, events)
            self.assertEqual([], warnings)
        self.assertEqual(2, git.call_count)
        handoffs.verified_receipt(self.connect(), raw, TIP)
        self.assertEqual(2, git.call_count)
        contains.return_value = False
        with self.assertRaises(ValueError):
            handoffs.verified_receipt(self.db, raw, TIP)
        contains.return_value = True
        bad = receipt()
        bad["player_access"]["standard_user"] = False
        with self.assertRaises(ValueError):
            handoffs.verified_receipt(self.db, json.dumps(bad).encode(), TIP)

    @patch.object(handoffs, "contains", return_value=True)
    @patch.object(handoffs, "package_inventory", return_value=([], [handoffs.TOC, "ForeverEnhancements.lua"]))
    def test_invalid_installations_never_release_live_work(self, *_):
        original = receipt()
        for key, value in (("rollback_verified", False), ("action", "rehearse"), ("missing_files", ["UI.lua"]),
                           ("file_count", 1), ("target", "D:/isolated"), ("client_build", {"forever_rows": []})):
            bad = deepcopy(original)
            bad[key] = value
            with self.subTest(key=key), self.assertRaises(ValueError):
                handoffs.checked_live(bad, TIP)
        with patch.object(handoffs, "git", return_value=b"bad"), self.assertRaisesRegex(ValueError, "differs"):
            handoffs.checked_live(original, TIP)

    def test_panel_delivery_resumes_raid_owner_once_using_live_ancestry(self):
        path = self.root / "private.json"
        path.write_text("{}", encoding="utf-8")
        current = receipt()
        current["files"]["ForeverBrowse.lua"] = {}
        with patch.object(handoffs, "source_events", return_value=[]), \
                patch.object(handoffs, "verified_receipt", return_value=current), \
                patch.object(handoffs, "contains", side_effect=lambda commit, tip: commit == handoffs.VENDORS):
            events, warnings = handoffs.discover(self.db, TIP, path)
            self.assertFalse(warnings)
            self.assertIn("P30-installed-v1", events)
            self.assertNotIn("P28-installed-v1", events)
        with patch.object(handoffs, "source_events", return_value=[]), \
                patch.object(handoffs, "verified_receipt", return_value=current), \
                patch.object(handoffs, "contains", return_value=True) as contains:
            events, warnings = handoffs.discover(self.db, TIP, path)
            contains.assert_any_call(handoffs.PANEL_AND_BUYBACK, LIVE)
            self.assertFalse(warnings)
            self.assertNotIn("P30-installed-v1", events)
            self.assertEqual(LIVE, events["P28-installed-v1"])
            event = {"P28-installed-v1": LIVE}
            job, = handoffs.claim(self.db, event, 0)
            self.assertEqual(handoffs.owner("33"), job["thread"])
            handoffs.acknowledge(self.db, job["token"], job["thread"], 1)
            self.assertEqual([], handoffs.claim(self.connect(), event, 9000))

    @patch.object(handoffs, "source_events", return_value=["P30-endgame-pr-v1"])
    def test_source_progress_survives_missing_receipt(self, _):
        events, warnings = handoffs.discover(self.db, TIP, self.root / "absent.json")
        self.assertEqual(events, self.events)
        self.assertEqual(len(warnings), 1)

    def test_plan34_resumes_from_source_once_before_windows_is_available(self):
        path = self.root / "absent.json"
        with patch.object(handoffs, "changed_paths", return_value=handoffs.RAID_PATHS), \
                patch.object(handoffs, "git", return_value=b"UI.lua"):
            events, warnings = handoffs.discover(self.db, TIP, path)
            self.assertTrue(warnings)
            self.assertNotIn("P33-installed-v1", events)
            task = "P33-source-v1"
            self.assertEqual(TIP, events[task])
            notice, = handoffs.claim(self.db, {task: events[task]}, 1)
            self.assertEqual(handoffs.owner("34"), notice["thread"])
            handoffs.acknowledge(self.db, notice["token"], notice["thread"], 2)
            self.assertEqual([], handoffs.claim(self.connect(), {task: "d" * 40}, 9000))

    def test_plan34_receives_verified_raid_install_once(self):
        path = self.root / "receipt.json"
        current = receipt("UI.lua", "PublishedGearForever.lua")
        event = "P33-installed-v1"
        previous = "c" * 40

        def paths(commit):
            return {TIP: handoffs.RAID_PATHS, LIVE: handoffs.RAID_PATHS, previous: handoffs.RAID_RUNTIME}[commit]

        with patch.object(handoffs, "contains", return_value=True), \
                patch.object(handoffs, "package_inventory", return_value=([], current["files"])), \
                patch.object(handoffs, "git", return_value=b"lua"), \
                patch.object(handoffs, "changed_paths", side_effect=paths):
            path.write_text(json.dumps(dict(current, source_commit=previous)), encoding="utf-8")
            events, warnings = handoffs.discover(self.db, TIP, path)
            self.assertFalse(warnings)
            self.assertIn("P33-external-v1", events)
            self.assertNotIn(event, events)
            path.write_text(json.dumps(dict(current, action="rehearse")), encoding="utf-8")
            events, warnings = handoffs.discover(self.db, TIP, path)
            self.assertTrue(warnings)
            self.assertNotIn(event, events)
            path.write_text(json.dumps(current), encoding="utf-8")
            events, warnings = handoffs.discover(self.db, TIP, path)
            self.assertFalse(warnings)
            self.assertEqual(LIVE, events[event])
            job, = handoffs.claim(self.db, {event: events[event]}, 1)
            self.assertEqual(handoffs.owner("34"), job["thread"])
            handoffs.acknowledge(self.db, job["token"], job["thread"], 2)
            self.assertEqual([], handoffs.claim(self.connect(), {event: TIP}, 9000))

    def test_catalog_checks_integrated_payload_and_semantics(self):
        diff = [handoffs.CATALOG]
        current = {"items": {}, "progression": {}, "revisions": 1}

        def read(command, *args):
            if command == "diff":
                return "\0".join(diff).encode()
            if args[0].endswith(handoffs.TOC):
                return b"UI.lua"
            if args[0].startswith(handoffs.BASE):
                return b'{"items": {}, "progression": {}, "revisions": 0}'
            return json.dumps(current).encode()

        with patch.object(handoffs, "git", side_effect=read):
            self.assertEqual([], list(handoffs.source_events(TIP)))
            diff.append("PublishedGearForever.lua")
            self.assertEqual([], list(handoffs.source_events(TIP)))
            current["items"]["10"] = {"status": "provisional"}
            self.assertEqual(["P31-discovery-v1"], list(handoffs.source_events(TIP)))

    def test_shared_feature_signals_are_independent_of_installation(self):
        paths = ["UI.lua", "data/canonical/forever/raid_progression.json", "PublishedGearForever.lua",
                 "tools/forever_raid_progression.py", "ForeverBrowse.lua",
                 "tools/forever_spec_guides.py", "tests/replay_forever_spec_priorities.lua"]
        with patch.object(handoffs, "git", side_effect=[
                "\0".join(paths).encode(), b"ForeverEnhancements.lua"]):
            self.assertEqual(["P30-endgame-pr-v1", "P28-priorities-v1", "P33-source-v1",
                              "P33-external-v1",
                              "P33-coverage-v1"], list(handoffs.source_events(TIP)))

    def test_plan35_requires_both_controls_in_the_shared_driver(self):
        paths = {"tests/replay_forever_hover.lua", "tests/forever_publication_probe.lua",
                 "tests/replay_forever_equipment_manager.lua"}
        listing = "\n".join(sorted(paths)).encode()
        probe = b'dofile("tests/forever_publication_probe.lua")'
        swaps = b'dofile("tests/replay_forever_equipment_manager.lua")'
        for path in paths:
            with self.subTest(missing=path), patch.object(handoffs, "changed_paths", return_value=paths - {path}), \
                    patch.object(handoffs, "git", return_value=b"UI.lua"):
                self.assertEqual([], list(handoffs.source_events(TIP)))
        for ls, driver in ((b"", probe + swaps), (listing, probe), (listing, swaps),
                           (listing, probe + b" -- " + swaps), (listing, b"-- " + probe + b"\n" + swaps)):
            with self.subTest(driver=driver), patch.object(handoffs, "changed_paths", return_value=paths), \
                    patch.object(handoffs, "git", side_effect=[b"UI.lua", ls, driver]):
                self.assertEqual([], list(handoffs.source_events(TIP)))
        with patch.object(handoffs, "changed_paths", return_value=paths), \
                patch.object(handoffs, "git", side_effect=[b"UI.lua", listing, probe + b"\n" + swaps]):
            events, warnings = handoffs.discover(self.db, TIP, self.root / "missing.json")
        self.assertTrue(warnings)
        self.assertEqual({"P34A-replay-v1": TIP}, events)
        first, = handoffs.claim(self.db, events, 0)
        self.assertEqual(handoffs.owner("35"), first["thread"])
        self.assertEqual([], handoffs.claim(self.connect(), {}, 2000))
        retry, = handoffs.claim(self.connect(), events, 2100)
        self.assertNotEqual(first["token"], retry["token"])
        self.assertEqual(first["thread"], retry["thread"])
        handoffs.acknowledge(self.db, retry["token"], retry["thread"], 2101)
        self.assertEqual([], handoffs.claim(self.connect(), {"P34A-replay-v1": "c" * 40}, 4400))

    def test_incomplete_raid_sources_do_not_dispatch(self):
        paths = {"UI.lua", "PublishedGearForever.lua", "data/canonical/forever/raid_progression.json",
                 "tools/forever_raid_progression.py"}
        for missing in paths:
            changes = paths.difference({missing}) | {"data/canonical/forever/phases.json"}
            with self.subTest(missing=missing), patch.object(handoffs, "git", side_effect=[
                    "\0".join(changes).encode(), b"UI.lua"]):
                self.assertEqual([], list(handoffs.source_events(TIP)))

    def test_audit_waits_for_complete_integrated_work(self):
        complete = {"34A": "1" * 40, "34B": "2" * 40, "34C": "3" * 40}
        previous = handoffs.AUDIT_BASES[0]
        for invalid in ({}, [], {"34A": complete["34A"], "34B": complete["34B"]},
                        dict(complete, **{"34C": TIP}), dict(complete, **{"34B": previous})):
            with patch.object(handoffs, "git", return_value=json.dumps(invalid).encode()), \
                    patch.object(handoffs, "contains", return_value=True), self.assertRaises(ValueError):
                handoffs.audit_ready(TIP)
        for missing in (*handoffs.AUDIT_BASES, *complete.values()):
            with patch.object(handoffs, "git", return_value=json.dumps(complete).encode()), \
                    patch.object(handoffs, "contains", side_effect=lambda ref, tip: ref != missing), \
                    self.assertRaises(ValueError):
                handoffs.audit_ready(TIP)

    def test_bad_audit_marker_does_not_block_independent_notices(self):
        with patch.object(handoffs, "changed_paths", return_value={handoffs.AUDIT_READY}), \
                patch.object(handoffs, "git", side_effect=[b"bad marker", b"ForeverEnhancements.lua"]):
            events, warnings = handoffs.discover(self.db, TIP, self.root / "missing.json")
        self.assertEqual(self.events, events)
        self.assertTrue(any("Audit withheld" in warning for warning in warnings))

    def test_audit_pins_one_source_without_windows_across_recovery(self):
        task = handoffs.AUDIT_TASK
        marker = json.dumps({"34A": "1" * 40, "34B": "2" * 40, "34C": "3" * 40}).encode()
        def read(command, path):
            return marker if path.endswith(handoffs.AUDIT_READY) else b"UI.lua"

        with patch.object(handoffs, "changed_paths", return_value={handoffs.AUDIT_READY}), \
                patch.object(handoffs, "git", side_effect=read), patch.object(handoffs, "contains", return_value=True):
            events, warnings = handoffs.discover(self.db, TIP, self.root / "missing.json")
            self.assertEqual({task: TIP}, events)
            self.assertEqual(len(warnings), 1)
            first, = handoffs.claim(self.db, events, 1)
            self.assertEqual(handoffs.owner("36"), first["thread"])
            self.assertEqual([], handoffs.claim(self.connect(), events, 2))
            advanced = {task: "d" * 40}
            retry, = handoffs.claim(self.connect(), advanced, 2000)
            self.assertEqual(first["message"], retry["message"])
            self.assertIn(TIP, retry["message"])
            handoffs.acknowledge(self.db, retry["token"], retry["thread"], 2001)
            self.assertEqual([], handoffs.claim(self.connect(), advanced, 5000))
