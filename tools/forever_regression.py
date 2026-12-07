"""Collect independent, resumable regression evidence for the exact Forever archive."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile

from tools.forever_coverage_vm import build, digest
from tools.project import ROOT, write_text

TOC = "BigBiSList_Camelot.toc"
PACKAGE_ROOT = "BigBiSList"
PENDING_UI = (
    "Cross-view navigation, Compare, My Gear, Guide, Enhance, Wishlist, and Settings",
    "Bank, native bags, live and cached Baganator, tooltips, badge state, and context menus",
    "Saved selections, focus, scroll, combat, cache history, and interrupted or failed fact resolution",
    "Recycled controls and alternate event orderings across the full model",
)


def git(*args: str) -> bytes:
    return subprocess.check_output(["git", "-C", ROOT, *args])


def dump(path: Path, data) -> None:
    write_text(path, json.dumps(data, sort_keys=True, indent=2) + "\n")


def safe_path(value: str) -> str:
    name = value.replace("\\", "/")
    path = PurePosixPath(name)
    if path.is_absolute() or ".." in path.parts or path.as_posix() != name or ":" in name:
        raise ValueError(f"Invalid package path {value!r}")
    return name


def package_inventory(commit: str) -> tuple[list[str], list[str]]:
    toc = git("show", f"{commit}:{TOC}").decode("utf-8")
    entries = [safe_path(line) for raw in toc.splitlines() if (line := raw.strip()) and not line.startswith("#")]
    if not entries or len(set(entries)) != len(entries) or any(not path.endswith(".lua") for path in entries):
        raise ValueError("Review Forever TOC load order and support any new runtime entry types explicitly")
    icon = re.search(r"^## IconTexture:\s*Interface\\AddOns\\BigBiSList\\(.+)$", toc, re.MULTILINE)
    icon_paths = {safe_path(icon.group(1).strip())} if icon else set()
    asset_paths = git("ls-tree", "-r", "--name-only", "-z", commit, "--", "assets").decode().strip("\0").split("\0")
    return entries, sorted({TOC, *entries, *icon_paths, *(safe_path(path) for path in asset_paths if path)})


def create_archive(archive: Path, commit: str, files: list[str]) -> None:
    with tempfile.TemporaryDirectory(dir=archive.parent) as temp:
        temporary = Path(temp) / archive.name
        with zipfile.ZipFile(temporary, "w") as package:
            for name in files:
                info = zipfile.ZipInfo(f"{PACKAGE_ROOT}/{name}")
                info.compress_type = zipfile.ZIP_DEFLATED
                package.writestr(info, git("show", f"{commit}:{name}"))
        temporary.replace(archive)


def verified_package(out: Path, commit: str, provided: Path | None):
    order, files = package_inventory(commit)
    archive = provided if provided else out / "BigBiSList-forever.zip"
    if not archive.is_file():
        if provided:
            raise ValueError("The specified Forever archive does not exist")
        create_archive(archive, commit, files)
    package_sha256 = digest(archive)
    target = out / "archives" / package_sha256 / PACKAGE_ROOT
    meta_path = target.parent / "package.json"
    expected = {f"{PACKAGE_ROOT}/{name}" for name in files}
    if not meta_path.exists():
        target.mkdir(parents=True, exist_ok=True)
        member_hashes = {}
        with zipfile.ZipFile(archive) as package:
            if set(package.namelist()) != expected or len(package.namelist()) != len(files):
                raise ValueError("Archive membership differs from the Forever TOC and Git assets")
            for name in files:
                data = package.read(f"{PACKAGE_ROOT}/{name}")
                if data != git("show", f"{commit}:{name}"):
                    raise ValueError(f"The packaged {name} differs from the requested commit")
                member = target / name
                member.parent.mkdir(parents=True, exist_ok=True)
                member.write_bytes(data)
                member_hashes[name] = hashlib.sha256(data).hexdigest()
        dump(meta_path, {"commit": commit, "archive_sha256": package_sha256, "members": member_hashes, "toc_order": order})
    snapshot = json.loads(meta_path.read_text())
    if (snapshot["commit"] != commit or snapshot["archive_sha256"] != package_sha256
            or snapshot["toc_order"] != order or set(snapshot["members"]) != set(files)
            or set(p.relative_to(target).as_posix() for p in target.rglob("*") if p.is_file()) != set(files)
            or any(digest(target / name) != snapshot["members"][name] for name in files)):
        raise ValueError("The extracted package or its checkpoint differs from the selected archive")
    return target, snapshot


def run_once(out: Path, name: str, command, key, *, extra_env=None, files=(), timeout=600):
    receipt = out / f"{name}.json"
    output = out / f"{name}.log"
    if receipt.is_file():
        record = json.loads(receipt.read_text())
        if (record["inputs"] == key and record["exit"] == 0 and output.is_file()
                and record["output"] == digest(output) and all(p.is_file() and digest(p) == record["files"].get(p.name) for p in files)):
            return record, output
    for file in files:
        file.unlink(missing_ok=True)
    environment = {name: value for name, value in {**os.environ, **(extra_env or {})}.items() if value is not None}
    with output.open("wb") as stream:
        try:
            exit_code = subprocess.run(command, cwd=ROOT, stdout=stream, stderr=subprocess.STDOUT,
                                       env=environment, timeout=timeout).returncode
        except subprocess.TimeoutExpired:
            exit_code = 124
    record = {"inputs": key, "exit": exit_code, "output": digest(output),
              "files": {p.name: digest(p) for p in files if p.is_file()}}
    dump(receipt, record)
    return record, output


def sites(path: Path):
    lines = path.read_text(encoding="utf-8").splitlines()
    if not lines or lines.pop() != "end":
        raise ValueError(f"Coverage report is incomplete: {path.name}")
    modules = set()
    values = {}
    for row in lines:
        record = row.split("\t")
        if record[0] == "module" and len(record) == 2:
            modules.add(record[1])
        elif record[0] == "site" and len(record) == 8:
            _, module, proto, pc, source_line, opcode, const, observed = record
            key = (module, int(proto), int(pc), int(source_line), opcode, int(const))
            if key in values:
                raise ValueError(f"Duplicate coverage site {key}")
            values[key] = int(observed)
        else:
            raise ValueError(f"Unexpected coverage row in {path.name}")
    if any(key[0] not in modules for key in values):
        raise ValueError("Coverage site without a module")
    return modules, values


def verify_runner(out, binary, lua, inputs):
    directory = out / "self-test"
    directory.mkdir(exist_ok=True)
    original = ROOT / "tests" / "forever_coverage_fixture.lua"
    fixture = directory / original.name
    shutil.copyfile(original, fixture)
    probe = out / "runner-self-test.tsv"
    key = {**inputs, "runner": digest(binary), "fixture": digest(fixture)}
    stock, _ = run_once(out, "stock-self-test", [lua, fixture], key)
    traced, _ = run_once(out, "runner-self-test", [binary, fixture.as_posix()], key, files=(probe,),
                        extra_env={"BBL_COVERAGE_ROOT": directory.as_posix(), "BBL_COVERAGE_LOG": str(probe)})
    if stock["exit"] or traced["exit"]:
        raise ValueError("Stock Lua and the coverage runner must both pass the VM control")
    _, coverage = sites(probe)
    observed = {}
    for (_, proto, pc, line, opcode, const), hits in coverage.items():
        observed.setdefault(opcode, []).append((proto, pc, line, const, hits))
    def shows_both(opcode):
        return any(site[-1] == 3 for site in observed.get(opcode, []))
    same_line = [entry for entry in observed.get("BBLSTATEMENT", []) if entry[2] == 5 and entry[-1] == 1]
    after_yield = any(entry[2] == 11 and entry[-1] == 1 for entry in observed.get("BBLSTATEMENT", []))
    if (len(same_line) < 4 or not after_yield
            or not all(shows_both(opcode) for opcode in ("TEST", "TESTSET", "EQ", "FORLOOP", "TFORLOOP"))
            or (1, 2) not in {(entry[-2], entry[-1]) for entry in observed.get("BBLCONSTANT", [])}):
        raise ValueError("The VM coverage control missed same-line, loop, short-circuit, constant or resumed execution")


def code(out, runtime, inputs, archive, order, lua):
    binary = build(out / "runner", archive)
    verify_runner(out, binary, lua, inputs)
    exact_root = runtime.as_posix()
    build_number = inputs["client"]["build"].rsplit(".", 1)[-1]
    runs = [
        ("inventory", "forever_coverage_inventory.lua", [exact_root]),
        ("retribution", "replay_forever_available_now.lua", [exact_root, "Retribution"]),
        ("protection", "replay_forever_available_now.lua", [exact_root, "Protection"]),
        ("filter-transitions", "replay_forever_available_now.lua", [exact_root, "Retribution", "transitions"]),
    ]
    for name, view in (("cold-list", "By Slot"), ("cold-guide", "Gear Guide"), ("cold-my-gear", "Equipped")):
        runs.append((name, "replay_forever_preparation.lua",
                     ["60", view, "-", "-", "-", "180", build_number, "-", "default", "seed", exact_root]))
    # The Windows timing DLL is built for stock Lua and must not load in the coverage VM.
    env = {"BBL_COVERAGE_ROOT": exact_root, "BBL_REPLAY_CLOCK": None}
    ledgers = {}
    cases = []
    for name, script, extra in runs:
        probe = out / f"{name}.tsv"
        test = ROOT / "tests" / script
        key = {**inputs, "runner": digest(binary), "script": digest(test), "args": extra}
        record, _ = run_once(out, name, [binary, test, *extra], key,
                             extra_env={**env, "BBL_COVERAGE_LOG": str(probe)}, files=(probe,))
        cases.append({"name": name, "exit": record["exit"]})
        if probe.is_file():
            ledgers[name] = sites(probe)
    modules, inventory = ledgers["inventory"]
    if modules != set(order) or any(inventory.values()):
        raise ValueError("Compile-only inventory disagrees with the TOC or executed a statement")
    all_sites = dict(inventory)
    for name, (executed_modules, covered) in ledgers.items():
        if name == "inventory":
            continue
        if modules != {m for m in executed_modules if not m.startswith("$generated/")}:
            raise ValueError(f"Replay {name} did not load the exact TOC")
        if inventory.keys() != {site for site in covered if not site[0].startswith("$generated/")}:
            raise ValueError(f"Replay {name} changed the static coverage denominator")
        for site, hits in covered.items():
            all_sites[site] = all_sites.get(site, 0) | hits

    summary = {}
    ledger = ["module\tproto\tpc\tline\tkind\toutcome\thit\tproof"]
    for (module, proto, pc, line, opcode, const), hits in sorted(all_sites.items()):
        statement = opcode == "BBLSTATEMENT"
        fields = summary.setdefault(module, {k: dict(total=0, hit=0, proved_unreachable=0, unexplained=0)
           for k in ("statements", "branch_outcomes")})
        kind = fields["statements" if statement else "branch_outcomes"]
        for outcome in range(1 if statement else 2):
            proof = ""
            executed = bool(hits & (1 << outcome))
            if opcode == "BBLCONSTANT" and const != outcome:
                if executed:
                    raise ValueError("A compile-time constant produced both outcomes")
                proof = f"Lua compiler emitted a constant {const} decision"
            kind["total"] += 1
            if executed:
                kind["hit"] += 1
            elif proof:
                kind["proved_unreachable"] += 1
            else:
                kind["unexplained"] += 1
            ledger.append(f"{module}\t{proto}\t{pc}\t{line}\t{opcode}\t{outcome}\t{int(executed)}\t{proof}")
    write_text(out / "coverage.tsv", "\n".join(ledger) + "\n")
    totals = {kind: {field: sum(m[kind][field] for m in summary.values())
                    for field in ("total", "hit", "proved_unreachable", "unexplained")}
              for kind in ("statements", "branch_outcomes")}
    dynamic = []
    for name in order:
        if "loadstring(" in (runtime / name).read_text(encoding="utf-8"):
            dynamic.append(name)
    failed = any(case["exit"] for case in cases)
    blocked = any(row["unexplained"] for row in totals.values()) or dynamic
    return {"status": "failed" if failed else "blocked" if blocked else "passed",
            "totals": totals, "modules": summary, "cases": cases, "generated_callers_pending": dynamic}


def mutation_copy(runtime, out, name, before, after):
    destination = out / name
    destination.mkdir(exist_ok=True)
    for file in runtime.rglob("*"):
        if file.is_file():
            path = destination / file.relative_to(runtime)
            path.parent.mkdir(parents=True, exist_ok=True)
            if path.exists():
                path.unlink()
            if file.name == "ForeverBrowse.lua":
                text = file.read_text(encoding="utf-8")
                if text.count(before) != 1:
                    raise ValueError(f"Cannot apply {name} at its expected location")
                write_text(path, text.replace(before, after))
            else:
                try:
                    os.link(file, path)
                except OSError:
                    shutil.copyfile(file, path)
    return destination


def player_controls(out, lua, runtime, inputs):
    script = ROOT / "tests" / "replay_forever_available_now.lua"
    probes = [(spec.lower(), runtime, [spec], None) for spec in ("Retribution", "Protection")]
    probes.extend((case, runtime, ["Retribution", case], None) for case in ("pending-single", "pending-all"))
    for name, before, after, expected in [
        ("headerless", '    model.columnMode = "phase"\n    if checking then',
         '    if availability then model.columnMode = nil else model.columnMode = "phase" end\n    if checking then',
         "Available now replaced the gear table"),
        ("wrong-membership", "if (not available or available[identity]) and relevant",
         "if relevant", "Available now published the wrong item membership"),
    ]:
        target = mutation_copy(runtime, out, name, before, after)
        probes.append((name, target, ["Retribution"], expected))
    results = []
    for name, target, arguments, expected in probes:
        record, output = run_once(out, name, [lua, script, target.as_posix(), *arguments],
                                  {**inputs, "args": arguments, "fault": expected, "driver": digest(script)})
        confirmed = record["exit"] == 0 if expected is None else record["exit"] != 0 and expected in output.read_text()
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": confirmed})
    return {"status": "passed" if all(case["detected_as_expected"] for case in results) else "failed", "cases": results}


def transitions(out, lua, runtime, inputs):
    script = ROOT / "tests" / "replay_forever_available_now.lua"
    record, output = run_once(out, "transitions", [lua, script, runtime.as_posix(), "Retribution", "transitions"],
                              {**inputs, "driver": digest(script), "subset": "settled By Slot filter controls"})
    states = {f"{number:03b}" for number in range(8)}
    actions = {"available", "drawer", "worse", "clearWorse", "clearAll"}
    direct, pairs = {}, {}
    published = []
    for row in output.read_text().splitlines():
        if not row.startswith("model\t"):
            continue
        _, kind, source, sequence, expected, seen = row.split("\t")
        key = (source, sequence) if kind == "direct" else (source, expected)
        (direct if kind == "direct" else pairs)[key] = (expected, seen)
        published.append({"kind": kind, "start": source, "actions": sequence.split(",") if sequence else [],
                          "expected": expected, "observed": seen})
    dump(out / "transitions.json", published)
    all_direct = {(source, action) for source in states for action in actions}
    all_pairs = {(source, destination) for source in states for destination in states}
    return {"status": "failed" if record["exit"] or all_direct != direct.keys() or all_pairs != pairs.keys() else "blocked",
            "states": len(states), "direct_checked": len(direct), "direct_total": len(all_direct),
            "ordered_pairs_checked": len(pairs), "ordered_pairs_total": len(all_pairs),
            "open_obligations": PENDING_UI}


def captured_workflows(out, lua, runtime, inputs, capture):
    if capture is None:
        return {"status": "skipped" if os.getenv("GITHUB_ACTIONS") == "true" else "blocked",
                "open_obligations": ["The two private December 7 saves and their matching inventory have not been supplied."]}
    receipt = json.loads((capture / "capture.json").read_text(encoding="utf-8"))
    saved = {file["label"]: file["sha256"] for file in receipt["files"] if file["captured"]}
    driver = ROOT / "tests" / "replay_forever_preparation.lua"
    checks = ROOT / "tests" / "replay_forever_saved_filters.lua"
    results = []
    for spec, suffix in (("Retribution", ".bak"), ("Protection", "")):
        keys = {"BBL_SESSION_CHARACTER": "character.lua", "BBL_SESSION_ACCOUNT": "account.lua",
                "BBL_SESSION_SYNDICATOR": "syndicator.lua"}
        env, fixtures = {}, {}
        for variable, name in keys.items():
            label = name + suffix
            path = capture / label
            checksum = digest(path)
            if saved.get(label) != checksum:
                raise ValueError(f"{spec} saved bytes differ from the private capture receipt")
            env[variable], fixtures[label] = str(path), checksum
        env |= {"BBL_SESSION_KEEP_HISTORY": "1", "BBL_REPLAY_SAVED_FILTERS": "1"}
        evidence = {**inputs, "spec": spec, "fixtures": fixtures, "driver": digest(driver), "checks": digest(checks)}
        build_number = inputs["client"]["build"].rsplit(".", 1)[-1]
        seed = out / f"{spec.lower()}-prepared-save.lua"
        name = spec.lower()
        case = [lua, driver, "60", "By Slot"]
        common = ["-", "180", build_number, "-", "default"]
        seed_result, _ = run_once(out, name + "-seed", [*case, "-", seed, *common, "seed", runtime.as_posix()],
                                  evidence, extra_env=env, files=(seed,))
        if seed_result["exit"]:
            results.append({"spec": spec, "seed_exit": seed_result["exit"], "reload": "blocked by seed"})
            continue
        reload, output = run_once(out, name + "-reload", [*case, seed, "-", *common, "reload", runtime.as_posix()],
                                  {**evidence, "seed": digest(seed)}, extra_env=env)
        measured = output.read_text(encoding="utf-8")
        results.append({"spec": spec, "seed_exit": 0, "reload_exit": reload["exit"],
                        "unchanged_zero_scoring": "matched_reload observed_exact_scores=false\tscores=0" in measured,
                        "clear_controls_passed": f"captured-filters pass\t{spec}\t" in measured})
    success = all(case.get("reload_exit") == 0 and case["unchanged_zero_scoring"] and case["clear_controls_passed"]
                  for case in results)
    return {"status": "passed" if success else "failed", "cases": results}


def files_digest(root: Path, paths) -> str:
    manifest = {path.relative_to(root).as_posix(): digest(path) for path in sorted(paths)}
    return hashlib.sha256(json.dumps(manifest, sort_keys=True).encode()).hexdigest()


def host_performance(out, lua, runtime, inputs):
    required = ("BBL_HOST_ADDONS", "BBL_FOREVER_UI_SOURCE", "BBL_FOREVER_HOST_FIXTURE")
    missing = [variable for variable in required if not os.getenv(variable)]
    if missing:
        return {"status": "skipped" if os.getenv("GITHUB_ACTIONS") == "true" else "blocked",
                "open_obligations": [f"Private host performance inputs missing: {', '.join(missing)}"]}
    host_root, ui_source, fixture = (Path(os.environ[variable]).resolve(strict=True) for variable in required)
    hosts = {"Baganator": "870", "Syndicator": "293"}
    for host, version in hosts.items():
        toc = (host_root / host / f"{host}.toc").read_text(encoding="utf-8-sig")
        if not re.search(rf"^## Version:\s*{version}[ \t]*$", toc, re.MULTILINE):
            raise ValueError(f"Expected {host} {version}")
    if (ui_source / "version.txt").read_text().strip() != inputs["client"]["build"]:
        raise ValueError("The pinned Blizzard fixture does not match the client build")
    driver = ROOT / "tests" / "replay_forever_idle.lua"
    suite = ROOT / "tests"
    evidence = {
        **inputs, "host_sources": files_digest(host_root, (
            file for host in hosts for file in (host_root / host).rglob("*") if file.is_file())),
        "blizzard_sources": files_digest(ui_source, (
            file for source in ("Blizzard_SharedXMLGame/Tooltip", "Blizzard_UIPanels_Game/Mainline")
            for file in (ui_source / "Interface/AddOns" / source).rglob("*.lua"))),
        "fixture": files_digest(fixture, (path for path in fixture.iterdir() if path.is_file())),
        "replays": files_digest(suite, suite.glob("*.lua")),
    }
    env = {"BBL_FOREVER_RUNTIME_ROOT": runtime.as_posix(),
           "BBL_HOST_ADDONS": str(host_root), "BBL_FOREVER_UI_SOURCE": str(ui_source),
           "BBL_REPLAY_BUILD": inputs["client"]["build"].rsplit(".", 1)[-1]}
    cases = []
    for host in ("native", "baganator", "baganator-cached"):
        for window, cache in (("closed", "cached"), ("open", "cold"), ("combat", "invalidated")):
            for fps in (20, 60, 144):
                key = {"host": host, "window": window, "cache": cache, "fps": fps, "idle_seconds": 600}
                case_env = {**env, "BBL_HOVER_HOST": host, "BBL_HOVER_WINDOW": window, "BBL_HOVER_CACHE": cache}
                name = f"{host}-{window}-{cache}-{fps}"
                result, output = run_once(out, name, [lua, driver, "check", fixture, "-", "-", str(fps), "600"],
                                         {**evidence, **key}, extra_env=case_env, timeout=240)
                log = output.read_text(encoding="utf-8")
                stages = re.findall(r"frame_max_ms=([0-9.]+) frame_budget_ms=([0-9.]+) over_budget_frames=(\d+)", log)
                peak = max((float(ms) for ms, _, _ in stages), default=None)
                overruns = sum(int(over) for _, _, over in stages)
                idle = f"stationary-bracers/{fps}fps" in log
                cases.append({**key, "exit": result["exit"], "peak_ms": peak, "over_budget_samples": overruns,
                              "ten_minute_idle_passed": idle and result["exit"] == 0})
    if any(case["exit"] or not case["ten_minute_idle_passed"] or case["peak_ms"] is None for case in cases):
        status = "failed"
    else:
        status = "blocked"
    return {"status": status, "host_versions": hosts, "cases": cases,
            "all_measured_frames_within_budget": all(not case["over_budget_samples"] for case in cases),
            "qualification": "Behavior and timings are measured in the pinned offline hosts.",
            "outstanding": ["Whole-addon contention across hovered bags, live table filtering and background completion"]}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("check", choices=("code", "controls", "transitions", "captures", "hosts"))
    parser.add_argument("--lua", required=True)
    parser.add_argument("--lua-source", type=Path, default=os.getenv("BBL_LUA_515_ARCHIVE"))
    parser.add_argument("--archive", type=Path, default=os.getenv("BBL_FOREVER_REGRESSION_ARCHIVE"))
    parser.add_argument("--out", type=Path, default=os.getenv("BBL_FOREVER_REGRESSION_EVIDENCE"))
    parser.add_argument("--capture", type=Path, default=os.getenv("BBL_FOREVER_CAPTURED_WORKFLOWS"))
    args = parser.parse_args()
    commit = git("rev-parse", "HEAD").decode().strip()
    out = (args.out or ROOT / "build" / "forever-regression").resolve() / commit
    out.mkdir(parents=True, exist_ok=True)
    runtime, package = verified_package(out, commit, args.archive)
    lane = json.loads((ROOT / "docs/internal/forever-api-builds.json").read_text())["live"]
    inputs = {"commit": commit, "package": package["archive_sha256"], "client": lane,
              "runner_driver": digest(Path(__file__)), "stock_lua": digest(Path(args.lua)),
              "harness": digest(ROOT / "tests/lua_ui_harness.lua")}
    check = out / args.check
    check.mkdir(exist_ok=True)
    if args.check == "code":
        result = code(check, runtime, inputs, args.lua_source, package["toc_order"], args.lua)
    elif args.check == "controls":
        result = player_controls(check, args.lua, runtime, inputs)
    elif args.check == "transitions":
        result = transitions(check, args.lua, runtime, inputs)
    elif args.check == "captures":
        capture = args.capture.resolve() if args.capture else None
        result = captured_workflows(check, args.lua, runtime, inputs, capture)
    else:
        result = host_performance(check, args.lua, runtime, inputs)
    result |= {"inputs": inputs, "report": str(check / "report.json")}
    dump(check / "report.json", result)
    print(json.dumps({key: value for key, value in result.items() if key != "modules"}, sort_keys=True))
    return {"passed": 0, "failed": 1, "blocked": 2, "skipped": 3}[result["status"]]


if __name__ == "__main__":
    sys.exit(main())
