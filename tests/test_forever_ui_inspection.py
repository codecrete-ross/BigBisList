"""Interaction checks, mutation controls and simulated toolbar previews."""
import ast
import html
import json
import os
import subprocess
import unittest
from pathlib import Path

from tests.test_addon_runtime_lua import find_lua51
from tests.test_forever_guide_performance import SETUP
from tools.project import ADDON_DIR


def crowded(mode="candidate"):
    lua = find_lua51()
    if not lua:
        raise unittest.SkipTest("Lua 5.1 required")
    code = SETUP.replace("level, worn = 49", "level, worn = 60") + """
dofile("tests/replay_forever_crowded.lua")(H, ui, addon, rating, %r)
""" % mode
    return subprocess.run([lua, "-"], input=code, cwd=ADDON_DIR, text=True, capture_output=True,
                          env={**os.environ, "BBL_TEST_EXACT_TOC": "1",
                               "BBL_FOREVER_RUNTIME_ROOT": os.environ.get("BBL_FOREVER_RUNTIME_ROOT") or str(ADDON_DIR)},
                          timeout=150)


def inspect(fault=""):
    lua = find_lua51()
    if not lua:
        raise unittest.SkipTest("Lua 5.1 required")
    code = SETUP + """
level=60
dofile("tests/replay_forever_ui_inspection.lua")(H,ui,addon,rating,selection,%r)
""" % fault
    return subprocess.run([lua, "-"], input=code, cwd=ADDON_DIR, text=True, capture_output=True,
                          env={**os.environ, "BBL_TEST_EXACT_TOC": "1",
                               "BBL_FOREVER_RUNTIME_ROOT": os.environ.get("BBL_FOREVER_RUNTIME_ROOT") or str(ADDON_DIR)},
                          timeout=150)


def preview(destination: Path, run=None):
    run = run or inspect()
    if run.returncode:
        raise RuntimeError(run.stderr)
    panels = {}
    for line in run.stdout.splitlines():
        if line.startswith("rect\t"):
            _, view, name, x, y, width, height, label = line.split("\t")
            panels.setdefault(view, []).append(
                f'<div style="left:{float(x)}px;top:{float(y)}px;width:{float(width)}px;height:{float(height)}px">'
                f'{html.escape(label or name)}</div>')
    destination.write_text('<meta charset="utf-8"><title>Offline inspection</title><style>'
                           'body{background:#171719;color:#eee;font:13px sans-serif}section{position:relative;height:150px}'
                           'div{position:absolute;border:1px solid #b99b58;box-sizing:border-box;text-align:center}</style>'
                           '<h1>Simulated toolbar geometry</h1>Font metrics and game rendering require player review.' +
                           ''.join(f'<h2>{html.escape(view)}</h2><section>{"".join(rows)}</section>'
                                   for view, rows in panels.items()), encoding="utf-8")


FAULTS = ("overlap", "missing", "child", "wrong-click", "inactive", "selection", "filter",
          "contradiction", "stale-hover")


def record(destination: Path):
    """Create a private inventory and keep failures distinguishable from missing runs."""
    destination.mkdir(mode=0o700, parents=True, exist_ok=False)
    outcomes = {}
    for fault in ("", *FAULTS):
        run = inspect(fault)
        key = fault or "controls"
        (destination / (key + ".log")).write_text(run.stdout + run.stderr, encoding="utf-8")
        matches = (run.returncode != 0 and "inspection/" + fault in run.stderr if fault else
                   run.returncode == 0 and "inspection-passed" in run.stdout)
        outcomes[key] = {"exit": run.returncode, "expected": matches}
        if not fault and matches:
            preview(destination / "toolbar.html", run)
            rows = [line for line in run.stdout.splitlines() if line.startswith("control"+chr(9))]
            (destination / "inventory.tsv").write_text(chr(10).join(rows) + chr(10), encoding="utf-8")
    commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ADDON_DIR, text=True).strip()
    dirty = subprocess.check_output(["git", "status", "--porcelain"], cwd=ADDON_DIR, text=True)
    report = {"schema": "forever-ui-inspection-v1", "commit": commit, "dirty": bool(dirty),
              "simulated": True, "outcomes": outcomes}
    (destination / "inspection.json").write_text(json.dumps(report, indent=2)+chr(10), encoding="utf-8")
    if not all(row["expected"] for row in outcomes.values()):
        raise AssertionError(outcomes)


class InspectionTests(unittest.TestCase):
    def test_literal_package_faults_still_apply_once(self):
        """Catch stale injections before the slower package replays run."""
        source = ADDON_DIR / "tools/forever_regression.py"
        modules, inspected = {}, set()
        for node in ast.walk(ast.parse(source.read_text(encoding="utf-8"))):
            if not isinstance(node, ast.Call):
                continue
            helper = getattr(node.func, "id", None)
            if helper not in ("mutation_copy", "stage_fault"):
                continue
            try:
                # stage_fault supplies runtime and output for the host replays.
                args = node.args[2:] if helper == "mutation_copy" else node.args
                name, module, changes = map(ast.literal_eval, args)
            except (TypeError, ValueError):
                # Dynamic changes need their actual fixture and package.
                continue
            inspected.add(name)
            with self.subTest(control=name, module=module):
                if module not in modules:
                    modules[module] = (ADDON_DIR / module).read_text(encoding="utf-8")
                text = modules[module]
                for original, fault in changes:
                    self.assertEqual(text.count(original), 1, f"{name} at {source.name} line {node.lineno}")
                    text = text.replace(original, fault)
        self.assertIn("stale-ammo-reference", inspected)
        self.assertIn("ignore-saved-opportunities", inspected)
        self.assertIn("band-saved-comparison-miss", inspected)
        self.assertIn("pending-redraw-without-binding", inspected)
        self.assertIn("synchronous-pending-badge-lookup", inspected)

    def test_crowded_window(self):
        run = crowded()
        self.assertEqual(run.returncode, 0, run.stderr + run.stdout[-1000:])

    def test_phase_hover_and_focus(self):
        run = crowded("phase")
        self.assertEqual(run.returncode, 0, run.stderr)

    def test_controls(self):
        run = inspect()
        self.assertEqual(run.returncode, 0, run.stderr + run.stdout[-1000:])
        self.assertIn("inspection-passed", run.stdout)

    def test_faults(self):
        for fault in FAULTS:
            with self.subTest(fault=fault):
                run = inspect(fault)
                self.assertNotEqual(run.returncode, 0)
                self.assertIn("inspection/" + fault, run.stderr)
