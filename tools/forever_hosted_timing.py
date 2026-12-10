"""Run the stock Forever timing matrix and resume verified cases in the same hosted run."""
from dataclasses import asdict, dataclass
import json
import os
from pathlib import Path
import shutil
import subprocess

from tools.forever_regression import ROOT, digest, dump, git, verified_package


REPLAY = "tests/replay_forever_preparation.lua"
PIN = "docs/internal/forever-api-builds.json"
SOURCES = (
    PIN, REPLAY, "tests/replay_forever_bags.lua", "tests/lua_ui_harness.lua", "tests/forever_badge_timing.lua", "tests/replay_clock.c",
    "tests/fixtures/forever_level56_gear.lua", "tests/fixtures/forever_ret59_gear.lua",
    "tools/forever_hosted_timing.py", ".github/workflows/release-check.yml",
)
MARKERS = {
    "viewport_target_met": "cached_viewport_target_met",
    "cold_draw_target_met": "bag_seed_target_met",
    "bag_target_met": "bag_replay_target_met",
}


@dataclass(frozen=True)
class Case:
    name: str
    build: str
    mode: str
    view: str = "Gear Guide"
    variant: str = "default"
    fps: int = 60
    bags: bool = False
    cadence: str = "fixed"
    previous: str = ""
    target: str = ""

    def arguments(self, runtime, seed, saved):
        args = [str(self.fps), self.view, str(saved or "-"), str(seed or "-"), "-",
                "180" if self.view == "By Slot" else "300", self.build, "-", self.variant, self.mode, str(runtime)]
        if self.bags:
            args += ["-", "bags", "-", self.cadence]
        return args

    def environment(self):
        if self.bags:
            return {"BBL_BAG_SEED_REPORT_ONLY": "1", "BBL_BAG_REPLAY_REPORT_ONLY": "1"}
        env = {"BBL_REMEMBER_SCROLL": "1", "BBL_SAVED_VIEWPORT_REPORT_ONLY": "1"}
        if self.view == "Gear Guide":
            env["BBL_TRACE_RESTORED_ADVICE"] = "1"
        return env


def cases_for(builds):
    yield Case("By Slot seed", "71139", "seed", view="By Slot")
    yield Case("By Slot reload", "71139", "reload", view="By Slot", previous="By Slot seed", target="viewport_target_met")
    for build in builds:
        for variant in ("large", "search", "activity"):
            seed = f"{build} {variant} seed"
            yield Case(seed, build, "seed", variant=variant)
            yield Case(f"{build} {variant} relog", build, "relog", variant=variant, previous=seed, target="viewport_target_met")
    for build in builds:
        seed = f"{build} bag seed"
        yield Case(seed, build, "seed", bags=True, target="cold_draw_target_met")
        yield Case(f"{build} bag reload", build, "reload", bags=True, previous=seed)
        if build != "71139":
            continue
        for mode, rate in (("vendor-change", 60), ("vendor-change", 144), ("mixed", 144),
                           ("chest-change", 20), ("chest-change", 60), ("chest-change", 144),
                           ("chest-after", 60), ("chest-overlap", 60)):
            label = f"{build} {mode}" + (f" {rate}" if mode not in ("chest-after", "chest-overlap") else "")
            yield Case(label, build, mode, fps=rate, bags=True, cadence="variable" if rate == 144 else "fixed",
                       previous=seed, target="bag_target_met")


def replay_result(case, output, code, seed_hash):
    lines = output.splitlines()
    caller = (f"client_build={case.build} clock=Windows QueryPerformanceCounter render_clock=simulated_fps"
              f" variant={case.variant} entry={case.mode}")
    caller_verified = lines.count(caller) == 1
    marker = MARKERS.get(case.target)
    targets = [line.removeprefix(marker + "=") for line in lines if marker and line.startswith(marker + "=")]
    target_valid = not marker or targets in (["true"], ["false"])
    bag_misses = [line for line in lines if line.startswith("bag_timing_miss\t")]
    if case.target == "bag_target_met" and target_valid:
        target_valid = (targets == ["false"]) == bool(bag_misses)
    # The cold bag replay emits its target after serializing the behavior-checked seed.
    # List seeds have no separate marker, so they also require a clean process exit.
    seed_valid = bool(seed_hash) and caller_verified and target_valid and (code == 0 or case.target == "cold_draw_target_met")
    complete = caller_verified and code == 0 and target_valid and (case.mode != "seed" or seed_valid)
    result = {"name": case.name, "exit": code, "complete": complete, "caller_verified": caller_verified,
              "bag_timing_assertions": bag_misses if case.target == "bag_target_met" else [],
              **dict.fromkeys(MARKERS)}
    if case.target and caller_verified and target_valid:
        result[case.target] = targets == ["true"]
    elif case.target == "bag_target_met" and bag_misses:
        result[case.target] = False
    return result, seed_valid


def nonempty_digest(path):
    return digest(path) if path and path.is_file() and path.stat().st_size else None


def restored_case(path, log, case_inputs, attempt, seed_hash, output):
    try:
        record = json.loads(path.read_text(encoding="utf-8"))
        producing_attempt = record["attempt"]
        code = record["exit"]
        if (record["inputs"] == case_inputs and type(producing_attempt) is int and 0 < producing_attempt < attempt
                and type(code) is int and code >= 0 and record["seed"] == seed_hash
                and output and record["log"] == digest(log)):
            return producing_attempt, code
    except (FileNotFoundError, KeyError, TypeError, ValueError):
        pass
    return None


def run_matrix(directory, lua, runtime, cases, inputs, attempt, environment):
    checkpoint = directory / "checkpoints"
    checkpoint.mkdir(parents=True, exist_ok=True)
    results, unattempted, restored, executed = [], [], [], []
    seeds = {}
    for case in cases:
        prior_seed = seeds.get(case.previous)
        if case.previous and prior_seed is None:
            unattempted.append({"name": case.name, "requires_seed": case.previous})
            continue
        label = case.name.lower().replace(" ", "-")
        seed = checkpoint / f"{label}-saved.lua" if case.mode == "seed" else None
        log, receipt = (checkpoint / f"{label}.{suffix}" for suffix in ("log", "json"))
        case_inputs = {"suite": inputs, "case": asdict(case), "previous_seed_sha256": nonempty_digest(prior_seed)}
        seed_hash = nonempty_digest(seed)
        try:
            output = log.read_bytes().decode("utf-8", errors="replace")
        except FileNotFoundError:
            output = ""
        reuse = restored_case(receipt, log, case_inputs, attempt, seed_hash, output)
        if reuse:
            producing_attempt, code = reuse
            result, seed_valid = replay_result(case, output, code, seed_hash)
            if result["caller_verified"]:
                restored.append({"name": case.name, "attempt": producing_attempt})
                print(f"Restored {case.name} from hosted attempt {producing_attempt}", flush=True)
            else:
                reuse = None
        if not reuse:
            receipt.unlink(missing_ok=True)
            if seed:
                seed.unlink(missing_ok=True)
            print(f"Running {case.name}", flush=True)
            try:
                process = subprocess.run([str(lua), REPLAY, *case.arguments(runtime, seed, prior_seed)], cwd=ROOT,
                                         env={**environment, **case.environment()}, stdout=subprocess.PIPE,
                                         stderr=subprocess.STDOUT, timeout=600, check=False)
            except subprocess.TimeoutExpired as error:
                raw_output = (error.stdout or b"") + b"\nHosted timing replay timed out\n"
                code = 124
            else:
                raw_output = process.stdout
                code = process.returncode
            output = raw_output.decode("utf-8", errors="replace")
            pending = log.with_suffix(".pending")
            pending.write_bytes(raw_output)
            pending.replace(log)
            seed_hash = nonempty_digest(seed)
            result, seed_valid = replay_result(case, output, code, seed_hash)
            if code != 124:
                dump(receipt, {"inputs": case_inputs, "attempt": attempt, "exit": code, "log": digest(log), "seed": seed_hash})
            executed.append(case.name)
        if seed_valid:
            seeds[case.name] = seed
        print(output, end="" if output.endswith("\n") else "\n", flush=True)
        results.append(result)

    return {"commit": inputs["commit"], "package": inputs["package"], "inputs": inputs, "attempt": attempt,
            "expected": len(cases), "attempted": len(results), "incomplete": sum(not row["complete"] for row in results),
            "numerical": sum(any(row[field] is False for field in MARKERS) for row in results), "cases": results,
            "unattempted": unattempted, "restored": restored, "executed_this_attempt": executed}


def main():
    if os.environ.get("GITHUB_ACTIONS") != "true" or os.name != "nt":
        raise SystemExit("Hosted timing receipts require the GitHub Windows runner")
    hosted_keys = ("GITHUB_REPOSITORY", "GITHUB_RUN_ID", "GITHUB_EVENT_NAME")
    runner_keys = ("ImageOS", "ImageVersion", "RUNNER_ARCH", "PROCESSOR_IDENTIFIER", "NUMBER_OF_PROCESSORS")
    context = {name: os.environ[name] for name in hosted_keys}
    runner = {name: os.environ.get(name) for name in runner_keys}
    attempt = int(os.environ["GITHUB_RUN_ATTEMPT"])
    if not all(runner.values()):
        # Run the full timing step when the host identity cannot be matched.
        runner["attempt_scope"] = attempt
    lua_command = shutil.which("lua")
    if not lua_command:
        raise SystemExit("The stock Lua runtime could not be found")
    lua = Path(lua_command).resolve(strict=True)
    clock = Path(os.environ["BBL_REPLAY_CLOCK"]).resolve(strict=True)
    commit = git("rev-parse", "HEAD").decode().strip()
    evidence = ROOT / "build" / "forever-regression" / commit
    evidence.mkdir(parents=True, exist_ok=True)
    runtime, package = verified_package(evidence, commit, None)
    dump(evidence / "archive-members.json", package)
    inputs = {"format": 1, "commit": commit, "package": package["archive_sha256"], "hosted": context, "runner": runner,
              "files": {name: digest(ROOT / name) for name in SOURCES}, "lua": digest(lua), "clock": digest(clock),
              "lua_library": nonempty_digest(lua.with_name("lua51.dll"))}
    pin = json.loads((ROOT / PIN).read_text(encoding="utf-8"))["live"]["build"].rsplit(".", 1)[-1]
    builds = tuple(dict.fromkeys(("71139", pin)))
    cases = tuple(cases_for(builds))
    env = {name: value for name, value in os.environ.items() if not name.startswith("BBL_")}
    env["BBL_REPLAY_CLOCK"] = str(clock)
    report = run_matrix(evidence / "timing", lua, runtime, cases, inputs, attempt, env)
    dump(evidence / "timing" / "report.json", report)
    print("Forever hosted timing disposition " + json.dumps(report, separators=(",", ":")), flush=True)
    return int(bool(report["unattempted"] or report["incomplete"] or report["numerical"]))


if __name__ == "__main__":
    raise SystemExit(main())
