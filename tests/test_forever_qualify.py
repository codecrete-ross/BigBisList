"""The coordinator never installs an addon or grants a release verdict."""
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
from threading import Barrier, Event
import unittest
from unittest.mock import patch

from tools import forever_qualify as q


class ForeverSchedulingTests(unittest.TestCase):
    @unittest.skipUnless(shutil.which("pwsh"), "Requires the release PowerShell runtime")
    def test_mac_runner_uses_the_gate_result_instead_of_a_native_subcheck(self):
        with TemporaryDirectory() as temp:
            entry = shutil.copy(q.ROOT / "scripts/verify-forever-mac.ps1", temp)
            gate = Path(temp) / "check-release.ps1"
            header = """param($Version,$PythonPath,$Flavor,[switch]$FullData,[switch]$LocalForeverPrerelease)
if (-not ($FullData -and $LocalForeverPrerelease -and $Flavor -eq 'forever')) { throw 'wrong profile' }
"""
            for action, ok in (("& $PythonPath -c 'raise SystemExit(1)'\nWrite-Host 'Public hold recorded'", True),
                               ("throw 'Blocking behavior failure'", False), ("exit 2", False)):
                with self.subTest(action=action):
                    gate.write_text(header + action + "\n", encoding="utf-8")
                    result = subprocess.run([shutil.which("pwsh"), "-NoProfile", "-NonInteractive", "-File",
                                             entry, "-Version", "0.15.0", "-PythonPath", sys.executable,
                                             "-LocalForeverPrerelease"], capture_output=True, timeout=60)
                    self.assertEqual(result.returncode == 0, ok, result.stderr)

    def test_residency_checks_files_and_ignores_gitlinks(self):
        index = "100644 a 0\tname with spaces\x00160000 b 0\tvendor/pin\x00"
        with patch.object(q, "output", return_value=index), patch.object(q, "resident") as check:
            q.check_inputs()
            check.assert_called_once_with(q.ROOT / "name with spaces")

    def test_three_concurrent_resources_and_exclusive_mac(self):
        overlap = Barrier(3, timeout=5)
        local_done = Event()
        seen = []

        def run(name):
            seen.append(name)
            if name in ("local", "hosted", "rehearse"):
                overlap.wait()
            if name == "local":
                local_done.set()
            if name == "after-mac":
                self.assertTrue(local_done.is_set())
            return 0

        self.assertTrue(q.schedule(run))
        self.assertEqual(seen[0], "stage")
        self.assertCountEqual(seen, q.HOOKS)

    def test_build_failure_stops_dispatch_and_failed_mac_never_skips_peer_receipts(self):
        for failure in q.HOOKS:
            seen = []
            self.assertFalse(q.schedule(lambda name: seen.append(name) or int(name == failure)))
            expected = ["stage"] if failure == "stage" else list(q.HOOKS)
            if failure == "local":
                expected.remove("after-mac")
            self.assertCountEqual(seen, expected)

    def test_recovery_is_serial(self):
        seen = []
        self.assertTrue(q.schedule(lambda name: seen.append(name) or 0, serial=True))
        self.assertEqual(seen, list(q.HOOKS))

    def test_private_and_moved_candidates_refused_before_hosted_dispatch(self):
        for answers in (["codex/forever-new", "private"], ["codex/forever-new", "public", "moved"]):
            with patch.object(q, "output", side_effect=answers), self.assertRaises(ValueError):
                q.public_branch("e" * 40)

    def test_queued_collector_rechecks_remote_before_dispatch(self):
        base, tip = "a" * 40, "b" * 40
        for remote in (base, tip):
            with patch.object(q, "output", side_effect=[base, remote + "\trefs/heads/codex/forever-integration"]):
                self.assertEqual(q.current_parent(base), remote == base)
        with patch.object(q, "output", return_value=tip), self.assertRaises(ValueError):
            q.current_parent(base)

    def test_synced_checkout_and_evidence_rejected(self):
        for location in ("Documents", "Desktop", "Library/Mobile Documents", "Library/CloudStorage"):
            with self.assertRaises(ValueError):
                q.local_path(Path.home() / location / "checkout")
