"""Small synthetic controls for the Forever cache. Large histories run privately."""

import os
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
import unittest

from tests.test_addon_runtime_lua import find_lua51
from tools.project import ADDON_DIR


class ComparisonStorageTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.lua = find_lua51()
        if not cls.lua:
            raise RuntimeError("Storage controls require Lua 5.1")
        cls.package = os.environ.get("BBL_FOREVER_RUNTIME_ROOT", ".")

    def replay(self, script, *args):
        run = subprocess.run(
            [self.lua, f"tests/replay_forever_storage{script}.lua", self.package, *args],
            cwd=ADDON_DIR, capture_output=True, text=True, timeout=120,
        )
        self.assertEqual(run.returncode, 0, run.stderr or run.stdout)
        return run.stdout

    def test_interrupted_and_completed_writes_across_processes(self):
        with TemporaryDirectory() as folder:
            history = Path(folder) / "history.synthetic"
            for seed in ("interrupt", "seed"):
                with self.subTest(seed=seed):
                    self.replay("", seed, history, "300")
                    for mode in ("reload", "relog"):
                        result = self.replay("", mode, history, "300")
                        self.assertIn("scores\t0\n", result)
                        self.assertIn("idle_dispatches\t0\n", result)
                        self.assertNotIn("blocks\t0\n", result)

    def test_scoped_migration_and_repair(self):
        self.assertIn("local repair", self.replay("_controls"))

    def test_capture_is_data_only(self):
        with TemporaryDirectory() as folder:
            path = Path(folder) / "example.lua"
            path.write_text(r'''Saved = {
                ["a"] = {"line\n\001", false, -- [2]
                    [4] = -1.5e-3, [false] = 12},
            }''', encoding="utf-8")
            code = r'''
local read = dofile("tests/forever_saved_literals.lua")
local t = read(arg[1]).Saved.a
assert(t[1]=="line\n\001" and t[2]==false and t[3]==nil and t[4]==-.0015 and t[false]==12)
local bad = assert(io.open(arg[1],"wb"))
bad:write("Saved = {}\n_SAVED_EXECUTED = (function() return true end)()")
bad:close()
assert(not pcall(read,arg[1]) and not _SAVED_EXECUTED)
'''
            subprocess.run([self.lua, "-", path], cwd=ADDON_DIR, text=True, input=code,
                           capture_output=True, timeout=15, check=True)
