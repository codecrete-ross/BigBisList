"""Run selected existing Lua contracts against the verified package in the coverage VM."""

from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import subprocess
import unittest
from unittest.mock import patch

from tests import test_addon_runtime_lua
from tools.forever_coverage_vm import digest
from tools.project import ROOT, lua_value, write_text


def archive_loader(runtime: Path, out: Path) -> Path:
    files = {}
    for line in (runtime / "BigBiSList_Camelot.toc").read_text().splitlines():
        name = line.strip().replace("\\", "/")
        if name.endswith(".lua") and not name.startswith("#"):
            files[name] = (runtime / name).as_posix()
    init = out / "use-archive.lua"
    write_text(init, "local members = " + lua_value(files) + "\n"
        + "local checkout = " + lua_value(ROOT.as_posix() + "/") + "\n" + r'''
local function archived(path)
    if type(path) ~= "string" then return path end
    local name = path:gsub("\\", "/"):gsub("^%./", "")
    if name:sub(1, #checkout) == checkout then name = name:sub(#checkout + 1) end
    if name == "Data.lua" then error("Anniversary data cannot enter the exact Forever coverage runner", 2) end
    return members[name] or path
end

local originalLoad, originalDo = loadfile, dofile
function loadfile(path) return originalLoad(archived(path)) end
function dofile(path) return originalDo(archived(path)) end
''')
    return init


def run(binary: Path, runtime: Path, out: Path, methods: list[str]) -> bool:
    out.mkdir(parents=True, exist_ok=True)
    init = archive_loader(runtime, out)
    traces, current = [], None
    original = subprocess.run

    class Result(unittest.TextTestResult):
        def startTest(self, test):
            nonlocal current
            current = test.id()
            super().startTest(test)

    def trace(arguments, *args, **kwargs):
        if not isinstance(arguments, (tuple, list)) or Path(arguments[0]).resolve() != binary:
            return original(arguments, *args, **kwargs)
        log = out / f"lua-{len(traces) + 1:03}.tsv"
        environment = dict(kwargs.get("env") or os.environ)
        environment.update(BBL_COVERAGE_ROOT=runtime.as_posix(), BBL_COVERAGE_LOG=str(log),
                           BBL_FOREVER_RUNTIME_ROOT=runtime.as_posix(), BBL_TEST_EXACT_TOC="1",
                           LUA_INIT="@" + init.as_posix())
        for key in ("BBL_COVERAGE_FLOW", "BBL_REPLAY_CLOCK"):
            environment.pop(key, None)
        traced = {"method": current, "ledger": log.name}
        fixture_env = kwargs.get("env") or {}
        if fixture_env.get("BBL_REPLAY_REPLACES_CATALOG") == "1":
            traced["replaced_catalog"] = True
        if guide_pack_fault := fixture_env.get("BBL_REPLAY_GUIDE_PACK_FAULT"):
            traced["guide_pack_fault"] = guide_pack_fault
        traces.append(traced)
        try:
            return original(arguments, *args, **{**kwargs, "env": environment})
        finally:
            traced["sha256"] = digest(log) if log.is_file() else None

    with (
        patch.dict(os.environ, {"BBL_TEST_FLAVOR": "forever"}),
        patch.object(test_addon_runtime_lua, "find_lua51", return_value=str(binary)),
        patch.object(subprocess, "run", trace),
    ):
        suite = unittest.defaultTestLoader.loadTestsFromNames(methods)
        result = unittest.TextTestRunner(verbosity=2, resultclass=Result).run(suite)
    observed = {entry["method"] for entry in traces if entry["sha256"]}
    report = {"methods": methods, "ran": result.testsRun, "skipped": len(result.skipped),
              "failures": len(result.failures), "errors": len(result.errors),
              "without_lua_ledger": sorted(set(methods) - observed), "traces": traces}
    write_text(out / "ledgers.json", json.dumps(report, indent=2, sort_keys=True) + "\n")
    return result.wasSuccessful() and not report["without_lua_ledger"] and not result.skipped


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", type=Path)
    parser.add_argument("runtime", type=Path)
    parser.add_argument("out", type=Path)
    parser.add_argument("methods", nargs="+")
    args = parser.parse_args()
    return 0 if run(args.binary.resolve(), args.runtime.resolve(), args.out.resolve(), args.methods) else 1


if __name__ == "__main__":
    raise SystemExit(main())
