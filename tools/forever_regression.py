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
    "Compare, item details, settings sections, and navigation inside My Gear, Gear Guide, and Wishlist",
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
        ("unavailable", "replay_forever_available_now.lua", [exact_root, "Retribution", "unavailable"]),
        ("no-input", "replay_forever_available_now.lua", [exact_root, "Retribution", "no-input"]),
        ("acquisition", "replay_forever_available_now.lua", [exact_root, "Retribution", "acquisition"]),
        ("hidden-items", "replay_forever_available_now.lua", [exact_root, "Retribution", "hidden-items"]),
        ("wishlist-actions", "replay_forever_available_now.lua", [exact_root, "Protection", "wishlist", "list--"]),
    ]
    for name, view in (("cold-list", "By Slot"), ("cold-guide", "Gear Guide"), ("cold-my-gear", "Equipped")):
        runs.append((name, "replay_forever_preparation.lua",
                     ["60", view, "-", "-", "-", "180", build_number, "-", "default", "seed", exact_root]))
    # The Windows timing DLL is built for stock Lua and must not load in the coverage VM.
    env = {"BBL_COVERAGE_ROOT": exact_root, "BBL_REPLAY_CLOCK": None}
    runs.append(("visible-artwork", "replay_forever_packaged_art.lua", [exact_root]))
    runs.append(("workspace-navigation", "replay_forever_workspace_states.lua", [exact_root, "E11W", build_number]))
    paired_host = host_replay_inputs(runtime, inputs, "host-controls")
    paired_environment, paired_inputs = {}, {}
    if not isinstance(paired_host, dict):
        driver, fixture, paired_inputs, paired_environment, _ = paired_host
        if fixture:
            runs.append(("cold-host-tooltip", driver.name, ["check", str(fixture), "-", "-", "60", "1"]))
            paired_environment |= {"BBL_HOVER_HOST": "baganator", "BBL_HOVER_CONTROL": "pending-host-binding"}
    ledgers = {}
    cases = []
    remaining = [name for name, _, _ in runs]
    dump(out / "progress.json", {"pending": remaining, "recorded": cases})
    for name, script, extra in runs:
        probe = out / f"{name}.tsv"
        test = ROOT / "tests" / script
        key = {**inputs, "runner": digest(binary), "script": digest(test), "args": extra}
        if name == "wishlist-actions":
            key["model"] = digest(ROOT / "tests/replay_forever_wishlist.lua")
        replay_env = {**env, "BBL_COVERAGE_LOG": str(probe)}
        if name == "cold-host-tooltip":
            key["host"] = paired_inputs
            replay_env.update(paired_environment)
        record, _ = run_once(out, name, [binary, test, *extra], key, extra_env=replay_env, files=(probe,))
        case = {"name": name, "exit": record["exit"], "ledger_complete": False}
        if probe.is_file():
            try:
                ledgers[name] = sites(probe)
                case["ledger_complete"] = True
            except ValueError as error:
                case["problem"] = str(error)
        cases.append(case)
        remaining.remove(name)
        dump(out / "progress.json", {"pending": remaining, "recorded": cases})
    if "inventory" not in ledgers:
        return {"status": "failed", "cases": cases, "problem": "The compile-only inventory is incomplete"}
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
    failed = any(case["exit"] or not case["ledger_complete"] for case in cases)
    blocked = any(row["unexplained"] for row in totals.values()) or dynamic
    return {"status": "failed" if failed else "blocked" if blocked else "passed",
            "totals": totals, "modules": summary, "cases": cases, "generated_callers_pending": dynamic}


def mutation_copy(runtime, out, name, module, changes):
    destination = out / name
    destination.mkdir(exist_ok=True)
    for file in runtime.rglob("*"):
        if file.is_file():
            path = destination / file.relative_to(runtime)
            path.parent.mkdir(parents=True, exist_ok=True)
            if path.exists():
                path.unlink()
            if file.relative_to(runtime).as_posix() == module:
                contents = file.read_text(encoding="utf-8")
                for before, after in changes:
                    if contents.count(before) != 1:
                        raise ValueError(f"Cannot apply {name} at its expected location")
                    contents = contents.replace(before, after)
                write_text(path, contents)
            else:
                try:
                    os.link(file, path)
                except OSError:
                    shutil.copyfile(file, path)
    return destination


def player_controls(out, lua, runtime, inputs):
    script = ROOT / "tests" / "replay_forever_available_now.lua"
    probes = [(spec.lower(), runtime, [spec], None) for spec in ("Retribution", "Protection")]
    probes.extend((case, runtime, ["Retribution", case], None)
                  for case in ("pending-single", "pending-all", "unavailable", "no-input", "acquisition", "hidden-items"))
    ignored_display = mutation_copy(runtime, out, "stale-hidden-item-display", "UI.lua", [(
        '    local changesBrowseDisplay = BigBiSList.isForever and collectionName == "ignoredItems"\n'
        '    if changesBrowseDisplay then self:MarkBrowseDisplayChanged() end\n',
        '    local changesBrowseDisplay = BigBiSList.isForever and collectionName == "ignoredItems"\n',
    )])
    probes.append(("hidden-items-fault", ignored_display, ["Retribution", "hidden-items"],
                   "Restoring an item in Settings left the gear table filtered"))
    wishlist = ["Protection", "wishlist", "list--"]
    stale_star = mutation_copy(runtime, out, "stale-wishlist-star", "UI.lua", [(
        "    if wishlistItemId then self:RefreshVisibleWishlistItem(wishlistItemId) end\n", "",
    )])
    probes.extend((("wishlist-actions", runtime, wishlist, None),
                   ("stale-wishlist-star", stale_star, wishlist, "The visible Wishlist star stayed stale after the action")))
    for name, before, after, expected in [
        ("headerless", '    model.columnMode = "phase"\n    model.resultText = status',
         '    if availability then model.columnMode = nil else model.columnMode = "phase" end\n    model.resultText = status',
         "Available now replaced the gear table when the same request completed"),
        ("membership", "if (not available or available[identity]) and relevant",
         "if relevant", "Available now published the wrong item membership"),
    ]:
        target = mutation_copy(runtime, out, name, "ForeverBrowse.lua", [(before, after)])
        probes.append((name, target, ["Retribution"], expected))
    results = []
    for name, target, arguments, expected in probes:
        key = {**inputs, "args": arguments, "fault": expected, "driver": digest(script)}
        if len(arguments) > 1 and arguments[1] == "wishlist":
            key["model"] = digest(ROOT / "tests/replay_forever_wishlist.lua")
        record, output = run_once(out, name, [lua, script, target.as_posix(), *arguments], key)
        confirmed = record["exit"] == 0 if expected is None else record["exit"] != 0 and expected in output.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": confirmed})
    driver = ROOT / "tests" / "replay_forever_packaged_art.lua"
    artwork = ROOT / "tests" / "replay_forever_visible_rows.lua"
    expected = "Stranded artwork for item 226969"
    stranded = mutation_copy(runtime, out, "stranded-icon", "UI.lua", [(
        "        local completed, problem = pcall(self.CompleteItemPresentation,",
        "        if itemId == 226969 then return end\n        local completed, problem = pcall(self.CompleteItemPresentation,",
    )])
    for name, target, fault in (("visible-artwork", runtime, None), ("stranded-icon", stranded, expected)):
        command = [lua, driver, target.as_posix()]
        record, output = run_once(out, name, command, {**inputs, "driver": digest(driver), "fixture": digest(artwork), "fault": fault})
        detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    return {"status": "passed" if all(case["detected_as_expected"] for case in results) else "failed", "cases": results}


def transition_ledger(out, lua, runtime, inputs, script, states, actions, args, model=None):
    out.mkdir(exist_ok=True)
    all_direct = {(source, action) for source in states for action in actions}
    all_pairs = {(source, destination) for source in states for destination in states}
    direct, pairs, published, runs = {}, {}, [], {}
    def checkpoint():
        dump(out / "transitions.json", published)
        dump(out / "outstanding.json", {"source_replays": {source: runs.get(source, "pending") for source in states},
                                       "direct": sorted(all_direct - direct.keys()), "pairs": sorted(all_pairs - pairs.keys())})
    checkpoint()
    for start in states:
        driver_args = args(start)
        key = {**inputs, "driver": digest(script), "state": start, "states": states,
               "actions": list(actions), "args": driver_args}
        if model is not None:
            key["model"] = digest(model)
        record, output = run_once(out, f"from-{start}", [lua, script, runtime.as_posix(), *driver_args], key)
        runs[start] = record["exit"]
        for row in output.read_text(encoding="utf-8").splitlines():
            if not row.startswith("model\t"):
                continue
            _, kind, source, sequence, expected, seen = row.split("\t")
            ledger, key = (direct, (source, sequence)) if kind == "direct" else (pairs, (source, expected))
            if source != start or key in ledger or seen != (source if expected == "unavailable" else expected):
                raise ValueError(f"Invalid observed transition {row}")
            ledger[key] = (expected, seen)
            published.append({"kind": kind, "start": source, "actions": sequence.split(",") if sequence else [],
                              "expected": expected, "observed": seen})
        checkpoint()
    return {"complete": not any(runs.values()) and all_direct == direct.keys() and all_pairs == pairs.keys(),
            "states": len(states), "direct_checked": len(direct), "direct_total": len(all_direct),
            "ordered_pairs_checked": len(pairs), "ordered_pairs_total": len(all_pairs)}


def transitions(out, lua, runtime, inputs):
    tests = ROOT / "tests"
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    filters = transition_ledger(
        out / "by-slot", lua, runtime, inputs, tests / "replay_forever_available_now.lua",
        [f"{number:03b}" for number in range(8)], ("available", "drawer", "worse", "clearWorse", "clearAll"),
        lambda start: ["Retribution", "transitions", start])
    workspace = transition_ledger(
        out / "workspace", lua, runtime, inputs, tests / "replay_forever_workspace_states.lua",
        [f"{mode}{endgame}{leveling}{settings}" for mode in "EL"
         for endgame in "123" for leveling in "123" for settings in "WS"],
        ("endgame", "leveling", "by-slot", "gear-guide", "my-gear", "wishlist", "open-settings", "back-to-workspace"),
        lambda start: [start, build])
    wishlist = transition_ledger(
        out / "wishlist", lua, runtime, inputs, tests / "replay_forever_available_now.lua",
        [f"{view}{saved}{undo}" for view in ("list", "wishlist") for saved in "-+" for undo in "-u"],
        ("list", "wishlist", "star", "menu", "undo", "expire"), lambda start: ["Protection", "wishlist", start],
        model=tests / "replay_forever_wishlist.lua")
    models = {"by-slot": filters, "workspace": workspace, "wishlist": wishlist}
    return {"status": "blocked" if all(model["complete"] for model in models.values()) else "failed",
            "models": models, "open_obligations": PENDING_UI}


def captured_files(capture, keys, suffix=""):
    receipt = json.loads((capture / "capture.json").read_text(encoding="utf-8"))
    saved = {file["label"]: file["sha256"] for file in receipt["files"] if file["captured"]}
    env, fixtures = {}, {}
    for variable, name in keys.items():
        label = name + suffix
        path = capture / label
        checksum = digest(path)
        if saved.get(label) != checksum:
            raise ValueError(f"{label} differs from the private capture receipt")
        env[variable], fixtures[label] = str(path), checksum
    return env, fixtures


def captured_workflows(out, lua, runtime, inputs, capture):
    if capture is None:
        return {"status": "skipped" if os.getenv("GITHUB_ACTIONS") == "true" else "blocked",
                "open_obligations": ["The two private December 7 saves and their matching inventory have not been supplied."]}
    driver = ROOT / "tests" / "replay_forever_preparation.lua"
    checks = ROOT / "tests" / "replay_forever_saved_filters.lua"
    results = []
    for spec, suffix in (("Retribution", ".bak"), ("Protection", "")):
        keys = {"BBL_SESSION_CHARACTER": "character.lua", "BBL_SESSION_ACCOUNT": "account.lua",
                "BBL_SESSION_SYNDICATOR": "syndicator.lua"}
        env, fixtures = captured_files(capture, keys, suffix)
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
        result = {"spec": spec, "seed_exit": 0, "reload_exit": reload["exit"],
                  "unchanged_zero_scoring": "matched_reload observed_exact_scores=false\tscores=0" in measured,
                  "clear_controls_passed": f"captured-filters pass\t{spec}\t" in measured}
        if spec == "Retribution" and not reload["exit"]:
            result_key = {**evidence, "seed": digest(seed)}
            cycle, cycle_log = run_once(out, "retribution-protection-cycle",
                [*case, seed, "-", *common, "reload", runtime.as_posix(), "-", "session-cycle"],
                result_key, extra_env=env)
            result["spec_cycle"] = {"exit": cycle["exit"], "unchanged_return_zero_scoring":
                                    "scores_after_restoring_original_spec=0" in cycle_log.read_text(encoding="utf-8")}
            duplicate = mutation_copy(runtime, out, "duplicate-scoring", "ForeverGuide.lua", [
                ('function rating:GetSavedPreparedPage(owned, key, checkpoint, options, page)\n',
                 'function rating:GetSavedPreparedPage(owned, key, checkpoint, options, page)\n    if key then return end\n'),
                ('function rating:ReadSavedOpportunity(context, item, key, missing, shared)\n',
                 'function rating:ReadSavedOpportunity(context, item, key, missing, shared)\n    if key then return end\n'),
            ])
            duplicate_run, duplicate_log = run_once(out, "duplicate-scoring-reload",
                [*case, seed, "-", *common, "reload", duplicate.as_posix()], result_key, extra_env=env)
            contents = duplicate_log.read_text(encoding="utf-8")
            calls = re.search(r"candidate_scans=\d+ score_calls=(\d+)", contents)
            result["duplicate_scoring"] = {"exit": duplicate_run["exit"], "score_calls": int(calls[1]) if calls else None,
                "detected": bool(duplicate_run["exit"] and calls and int(calls[1]) > 0
                                 and "A validated result repeated preparation work" in contents)}
        results.append(result)
    success = all(case.get("reload_exit") == 0 and case["unchanged_zero_scoring"] and case["clear_controls_passed"]
                  for case in results)
    ret = results[0]
    cycle = ret.get("spec_cycle", {})
    success = success and cycle.get("exit") == 0 and cycle.get("unchanged_return_zero_scoring") is True
    success = success and ret.get("duplicate_scoring", {}).get("detected") is True
    return {"status": "passed" if success else "failed", "cases": results}


def files_digest(root: Path, paths) -> str:
    manifest = {path.relative_to(root).as_posix(): digest(path) for path in sorted(paths)}
    return hashlib.sha256(json.dumps(manifest, sort_keys=True).encode()).hexdigest()


def host_replay_inputs(runtime, inputs, check):
    required = ["BBL_HOST_ADDONS", "BBL_FOREVER_UI_SOURCE"]
    if check == "hosts" or os.getenv("BBL_FOREVER_HOST_FIXTURE"):
        required.append("BBL_FOREVER_HOST_FIXTURE")
    missing = [variable for variable in required if not os.getenv(variable)]
    if missing:
        return {"status": "skipped" if os.getenv("GITHUB_ACTIONS") == "true" else "blocked",
                "open_obligations": [f"Private host performance inputs missing: {', '.join(missing)}"]}
    locations = [Path(os.environ[variable]).resolve(strict=True) for variable in required]
    host_root, ui_source = locations[:2]
    fixture = locations[2] if len(locations) == 3 else None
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
            file for source in ("Blizzard_SharedXMLGame/Tooltip", "Blizzard_UIPanels_Game/Mainline", "Blizzard_ProjectConstants/Camelot",
                           "Blizzard_ItemButton/Mainline", "Blizzard_GameTooltip/Mainline")
            for file in (ui_source / "Interface/AddOns" / source).rglob("*") if file.suffix in {".lua", ".xml"})),
        "fixture": files_digest(fixture, (path for path in fixture.iterdir() if path.is_file())) if fixture else "bundled test inventory",
        "replays": files_digest(suite, suite.glob("*.lua")),
    }
    env = {"BBL_FOREVER_EXACT_HOST_PACKAGE": runtime.as_posix(),
           "BBL_HOST_ADDONS": str(host_root), "BBL_FOREVER_UI_SOURCE": str(ui_source),
           "BBL_REPLAY_BUILD": inputs["client"]["build"].rsplit(".", 1)[-1]}
    return driver, fixture, evidence, env, hosts


def host_controls(out, lua, runtime, inputs, saved_capture):
    setup = host_replay_inputs(runtime, inputs, "host-controls")
    if isinstance(setup, dict):
        return setup
    driver, fixture, evidence, env, host_versions = setup
    cases = []
    def run(name, host, extra_env, *, saved=None, fps=60, fault=None, variant=None, files=(), capture=None):
        case_env = {**env, "BBL_HOVER_HOST": host, **extra_env}
        if variant:
            case_env["BBL_FOREVER_EXACT_HOST_PACKAGE"] = variant.as_posix()
        result, output = run_once(out, name, [lua, driver, "check", capture or "-", saved or "-", "-", str(fps), "1"],
                                  {**evidence, "host": host, "controls": extra_env, "saved": digest(saved) if saved else None,
                                   "fps": fps, "fault": fault, "captured_inventory": capture is not None}, extra_env=case_env, files=files)
        detected = result["exit"] == 0 if fault is None else result["exit"] != 0 and fault in output.read_text(encoding="utf-8")
        cases.append({"case": name, "host": host, "exit": result["exit"], "detected_as_expected": detected})
        return result["exit"] == 0

    seed = out / "saved-advice.lua"
    seeded = run("seed", "baganator", {"BBL_HOVER_FIRST_SAVED": "seed", "BBL_HOVER_FIRST_SAVE_PATH": str(seed)}, files=(seed,))
    if seeded:
        for host in ("native", "baganator"):
            for fps in (20, 60, 144):
                run(f"{host}-first-draw-{fps}", host, {"BBL_HOVER_FIRST_SAVED": "reload"}, saved=seed, fps=fps)

    missing = mutation_copy(runtime, out, "missing-tooltip", "Tooltip.lua", [(
        '        readable(info.getterName), readable(info.getterArgs)) then return end\n    addTooltipInfoSafely(tooltip)',
        '        readable(info.getterName), readable(info.getterArgs)) then return end',
    )])
    stale = mutation_copy(runtime, out, "stale-callback", "Tooltip.lua", [(
        '            if tooltip.__bigBisListState == state then\n                local matches, info',
        '            do\n                local matches, info',
    )])
    for host in ("native", "baganator"):
        if host == "native":
            before = '            if not managed and previous.mark and overlays[row] then overlays[row]:Show() end'
            after = '            if not managed and previous.mark and overlays[row] then overlays[row]:Hide() end'
        else:
            before = '        local result = bindButton(row, state, details, true)\n        -- Baganator retries'
            after = ('        local priorVisual = widget.visualKey\n        local result = bindButton(row, state, details, true)\n'
                     '        if priorVisual and priorVisual == widget.visualKey then result = false end\n        -- Baganator retries')
        flicker = mutation_copy(runtime, out, f"{host}-flicker", "AcquisitionHighlights.lua", [(before, after)])
        for control, flags, variant, fault in (
            ("identity-wake", {"BBL_GUID_ONLY_REPLAY": "1"}, missing, "Matching item events left the stationary bracers tooltip unannotated"),
            ("queued-recycle", {"BBL_HOVER_CONTROL": "stale-callback", "BBL_HOVER_CACHE": "cached"}, stale,
             "A queued tooltip callback cleared the recycled button's current advice"),
            ("badge-stability", {"BBL_HOVER_CONTROL": "badge-stability", "BBL_HOVER_CACHE": "cached"}, flicker,
             "An unchanged settled badge disappeared"),
        ):
            run(f"{host}-{control}", host, flags)
            run(f"{host}-{control}-fault", host, flags, fault=fault, variant=variant)
    from tests.test_forever_acquisition_highlights import FIXTURE

    bank_driver = out / "cached-bank-driver.lua"
    before = 'local ui = H.load("forever")'
    if FIXTURE.count(before) != 1:
        raise ValueError("Review the cached-bank driver's acquisition startup")
    setup_bank = FIXTURE.replace(before, """local mode, save = arg[1], arg[2]
if mode == "reload" then BigBiSListCharDB = dofile(save) end
local ui = H.loadForeverPackage(assert(os.getenv("BBL_FOREVER_EXACT_HOST_PACKAGE")))
BigBiSList:EnsureDatabase()""")
    write_text(bank_driver, setup_bank + r"""
local native = dofile("tests/forever_native_tooltip.lua")(H)
local checkFirstDraw = dofile("tests/replay_forever_cached_bank_restore.lua")(H, addon, native, mode, save)
dofile("tests/replay_forever_category.lua")(H, highlights, ui, assert(os.getenv("BBL_HOST_ADDONS")),
    {bankControl = checkFirstDraw})
assert(#H.errors == 0, table.concat(H.errors, "\n"))
""")
    bank_key = {**evidence, "fixture_driver": digest(bank_driver)}
    bank_save = out / "cached-bank-saved-advice.lua"
    for mode in ("seed", "reload"):
        if mode == "reload" and not bank_save.is_file():
            break
        name = f"baganator-cached-bank-{mode}"
        saved_key = digest(bank_save) if mode == "reload" else None
        result, _ = run_once(out, name, [lua, bank_driver, mode, bank_save], {**bank_key, "saved": saved_key},
                             extra_env=env, files=(bank_save,) if mode == "seed" else ())
        cases.append({"case": name, "host": "baganator-cached", "exit": result["exit"],
                      "detected_as_expected": result["exit"] == 0})
        if result["exit"]:
            break

    name = "baganator-cached-bank-settings"
    bank_settings, output = run_once(out, name, [lua, bank_driver, "settings", bank_save], bank_key, extra_env=env)
    cases.append({"case": name, "host": "baganator-cached", "exit": bank_settings["exit"],
                  "detected_as_expected": bank_settings["exit"] == 0
                  and "storage-settings-passed" in output.read_text(encoding="utf-8")})

    open_cases = []
    if fixture and saved_capture:
        capture_env, hashes = captured_files(saved_capture, {
            "BBL_CAPTURE_ACCOUNT": "account.lua", "BBL_CAPTURE_CHARACTER": "character.lua",
            "BBL_CAPTURE_SYNDICATOR": "syndicator.lua",
        })
        stale_settings = mutation_copy(runtime, out, "stale-storage-settings", "UI.lua", [(
            "                highlights:SettingsChanged(key)",
            "                highlights:ScheduleRefresh()",
        )])
        host_scenarios = [("band-of-mending", "baganator", "band-workflow", runtime, None)]
        for host in ("native", "baganator"):
            host_scenarios.append((f"{host}-storage-settings", host, "storage-settings", runtime, None))
            host_scenarios.append((f"{host}-storage-settings-fault", host, "storage-settings", stale_settings,
                                   "Storage badge did not settle on the selected setting"))
        for name, host, control, package, fault in host_scenarios:
            control_env = {**env, **capture_env, "BBL_HOVER_CONTROL": control, "BBL_HOVER_HOST": host,
                           "BBL_HOVER_CACHE": "cached", "BBL_FOREVER_EXACT_HOST_PACKAGE": package.as_posix()}
            result, output = run_once(out, name, [lua, driver, "check", fixture, "-", "-", "60", "1"],
                                      {**evidence, "fixtures": hashes, "host": host, "control": control, "fault": fault},
                                      extra_env=control_env)
            log = output.read_text(encoding="utf-8")
            detected = result["exit"] != 0 and fault in log if fault else (
                result["exit"] == 0 and ("band-workflow-passed" in log or "storage-settings-passed" in log))
            cases.append({"case": name, "host": host, "exit": result["exit"], "detected_as_expected": detected})
    else:
        open_cases.append("Band of Mending and storage Settings require the saved Protection inventory and host fixture")
    if fixture:
        for host in ("native", "baganator"):
            run(f"{host}-identity-timeout", host, {"BBL_HOVER_IDENTITY_TIMEOUT": "1"}, capture=fixture)
        cold = {"BBL_HOVER_CONTROL": "pending-host-binding"}
        for fps in (20, 60, 144):
            run(f"baganator-cold-pending-binding-{fps}", "baganator", cold, fps=fps, capture=fixture)
        lost = mutation_copy(runtime, out, "pending-binding-loss", "Tooltip.lua", [(
            '    return allowPendingBinding and state.managedBinding and state.nativeGUID and state.bag ~= nil and state.bagSlot ~= nil\n'
            '        and readable(call(owner.GetBagID, owner)) == state.bag\n'
            '        and readable(call(owner.GetID, owner)) == state.bagSlot',
            '    return false',
        )])
        run("baganator-cold-pending-binding-fault", "baganator", cold, variant=lost, capture=fixture,
            fault="A temporary host redraw discarded the pending tooltip")
    else:
        open_cases.append("Cold Baganator binding requires the captured host inventory")
    success = all(case["detected_as_expected"] for case in cases)
    return {"status": ("blocked" if open_cases else "passed") if success else "failed",
            "cases": cases, "host_versions": host_versions, "open_obligations": open_cases,
            "player_verification": "The historical missing-tooltip trigger remains open."}


def host_performance(out, lua, runtime, inputs):
    setup = host_replay_inputs(runtime, inputs, "hosts")
    if isinstance(setup, dict):
        return setup
    driver, fixture, evidence, env, hosts = setup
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
                              "ten_minute_idle_passed": idle and result["exit"] == 0,
                              "contention_exercised": "simultaneous hover, filter and inventory publication" in log})
    if any(case["exit"] or not case["ten_minute_idle_passed"] or case["peak_ms"] is None for case in cases):
        status = "failed"
    elif any(case["over_budget_samples"] for case in cases):
        status = "failed"
    elif any(case["window"] == "open" and not case["contention_exercised"] for case in cases):
        status = "blocked"
    else:
        status = "passed"
    return {"status": status, "host_versions": hosts, "cases": cases,
            "all_measured_frames_within_budget": all(not case["over_budget_samples"] for case in cases),
            "qualification": "Behavior and timings are measured in the pinned offline hosts.",
            "open_window_contention_cases": sum(case["contention_exercised"] for case in cases)}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("check", choices=("code", "controls", "transitions", "captures", "host-controls", "hosts"))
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
    elif args.check == "host-controls":
        result = host_controls(check, args.lua, runtime, inputs, args.capture.resolve() if args.capture else None)
    else:
        result = host_performance(check, args.lua, runtime, inputs)
    result |= {"inputs": inputs, "report": str(check / "report.json")}
    dump(check / "report.json", result)
    print(json.dumps({key: value for key, value in result.items() if key != "modules"}, sort_keys=True))
    return {"passed": 0, "failed": 1, "blocked": 2, "skipped": 3}[result["status"]]


if __name__ == "__main__":
    sys.exit(main())
