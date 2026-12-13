"""Collect disjoint FullData results for one GitHub run. PowerShell owns the verdict."""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import sys
import unittest

from tools.forever_regression import ROOT, digest, dump, git, verified_package
from tools.forever_hosted_timing import cases_for, PIN

BUILD = ROOT / "build"
EVIDENCE = BUILD / "forever-regression"
JOBS = json.loads((ROOT / "scripts/forever-jobs.json").read_text(encoding="utf-8"))
COVERAGE = {"code", "transitions"}
PRIVATE = set(JOBS["timing"][1:])
HOLDS = {
    "Forever leveling coverage": "Leveling coverage needs a reviewed release exception",
    "Forever gameplay acceptance": "Player gameplay acceptance is pending for this artifact",
}
PROFILE = ("public", "local-prerelease")
SMOKE = {
    "test_endgame_first_page_keeps_its_hovered_click_target_during_updates",
    "test_fresh_process_restores_each_remembered_view",
    "test_slot_first_endgame_keeps_reviewed_leaders_in_cold_and_restored_pages",
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def partitions(profile):
    require(profile in PROFILE, "Unknown release profile")
    return {k: v for k, v in JOBS.items() if profile == "public" or k not in COVERAGE}


def prepare():
    """Stop on invalid indexes or a repeat of a recent behavioral regression."""
    from tools.forever_guide_index import check_index
    from tests.forever_release_suite import cases, select, ForeverReleaseResult
    require(check_index(), "Guide payload or compiler signature is stale")
    os.environ["BBL_TEST_FLAVOR"] = "forever"
    selected, _ = select(ROOT / "tests")
    subset = [case for case in cases(selected) if case.id().rsplit(".", 1)[-1] in SMOKE]
    require({case.id().rsplit(".", 1)[-1] for case in subset} == SMOKE, "Review focused tests")
    # These small controls already caught a Windows-only dependency on
    # subprocess during platform detection. Run them before starting the matrix.
    from tests.test_forever_guide_reuse import GuideReuse
    subset.extend(unittest.defaultTestLoader.loadTestsFromTestCase(GuideReuse))
    # The authoritative suite still runs every test strictly on its own VM.
    result = unittest.TextTestRunner(verbosity=2, resultclass=lambda *args:
        ForeverReleaseResult(*args, local_prerelease=True)).run(unittest.TestSuite(subset))
    require(result.wasSuccessful(), "Early behavior check failed")
    workers = list(partitions(os.environ["RELEASE_QUALIFICATION"]))
    with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as stream:
        print("workers=" + json.dumps(workers), file=stream)


def context():
    commit = git("rev-parse", "HEAD").decode().strip()
    require(commit == os.environ["BBL_CHECKOUT_SHA"], "Unselected checkout")
    work = EVIDENCE / commit
    work.mkdir(parents=True, exist_ok=True)
    _, package = verified_package(work, commit, None)
    stamp = {k: os.environ[k] for k in (
        "GITHUB_REPOSITORY", "GITHUB_RUN_ID", "GITHUB_RUN_ATTEMPT", "GITHUB_EVENT_NAME",
        "RELEASE_QUALIFICATION", "GITHUB_REF")}
    stamp["FOREVER_BASELINE"] = os.getenv("FOREVER_BASELINE", "")
    return work, package, dict(stamp, commit=commit, package=package["archive_sha256"],
                               partition_map=digest(ROOT / "scripts/forever-jobs.json"),
                               python=list(sys.version_info[:3]))


def checked_stages(worker, rows):
    expected = JOBS[worker]
    require(isinstance(rows, list) and [row["Name"] for row in rows] == expected,
            f"{worker} produced different stages from the approved partition")
    for row in rows:
        name, state, detail = row["Name"], row["State"], row["Detail"]
        require(isinstance(detail, str), f"Invalid stage detail for {name}")
        if state == "skipped":
            require(name in PRIVATE and detail == "Private replay inputs are exercised on the Mac.",
                    f"Unexpected skipped check in {worker}")
        elif state == "blocked" and name in HOLDS:
            require(detail == HOLDS[name], f"Unexpected public hold for {name}")
        else:
            require(state in ("failed", "passed", "blocked"), f"Unfinished check in {worker}")
    return rows


def check_timing(report, stamp):
    pin = read(ROOT / PIN)["live"]["build"].split(".")[-1]
    names = [case.name for case in cases_for(tuple(dict.fromkeys(("71139", pin))))]
    require(report["commit"] == stamp["commit"] and report["package"] == stamp["package"]
            and report["attempt"] == int(stamp["GITHUB_RUN_ATTEMPT"])
            and report["inputs"]["hosted"] == {k: stamp[k] for k in
                ("GITHUB_REPOSITORY", "GITHUB_RUN_ID", "GITHUB_EVENT_NAME")},
            "Timing identity differs")
    rows = report["cases"]
    attempted = [case["name"] for case in rows]
    omitted = report["unattempted"]
    require(report["expected"] == len(names) and report["attempted"] == len(attempted)
            and not omitted and attempted == names, "Missing or duplicated timing case")
    incomplete = sum(not row["complete"] or row["exit"] != 0 for row in rows)
    misses = sum(any(row[key] is False for key in (
        "viewport_target_met", "cold_draw_target_met", "bag_target_met")) for row in rows)
    require(incomplete == report["incomplete"] and misses == report["numerical"], "Timing counters disagree")
    return int(bool(incomplete or misses))


def check_suite(report, state):
    require(type(report["tests"]) is int and report["tests"] > 0 and type(report["skipped"]) is int
            and 0 <= report["skipped"] <= report["tests"]
            and type(report["blocking_failures"]) is int and report["blocking_failures"] >= 0
            and isinstance(report["timing"], list) and all(item["test"] for item in report["timing"]),
            "Invalid suite receipt")
    failed = bool(report["blocking_failures"] or report["timing"])
    require(state == ("failed" if failed else "passed"), "Suite status conflicts with its timing receipt")


def record(worker, timing_exit):
    work, package, stamp = context()
    require(worker in partitions(stamp["RELEASE_QUALIFICATION"]), "Unexpected worker")
    rows = checked_stages(worker, read(BUILD / "worker-stages.json"))
    receipt = {"identity": stamp, "worker": worker, "stages": rows}
    if worker == "suite":
        receipt["suite"] = read(BUILD / "suite-timing.json")
        check_suite(receipt["suite"], rows[0]["State"])
    if worker == "timing":
        report = work / "timing/report.json"
        require(check_timing(read(report), stamp) == timing_exit, "Timing exit contradicts result")
        receipt["timing_sha256"] = digest(report)
    if worker == "controls":
        receipt["controls_sha256"] = digest(work / "controls/report.json")
    dump(work / "partitions" / f"{worker}.json", receipt)
    dump(work / "archive-members.json", package)
    print(f"Recorded {worker} for {stamp['commit']}. The combined release check decides the result.")


def combine(receipts, stamp):
    """Never carry a stage result across a commit, package, profile, run or attempt."""
    expected = partitions(stamp["RELEASE_QUALIFICATION"])
    stages, by_worker = {}, {}
    for row in receipts:
        worker = row["worker"]
        require(worker in expected and worker not in by_worker, f"Unexpected or duplicate worker {worker}")
        require(row["identity"] == stamp, f"Wrong candidate or run from {worker}")
        for stage in checked_stages(worker, row["stages"]):
            require(stage["Name"] not in stages, "Overlapping workers")
            stages[stage["Name"]] = stage
        by_worker[worker] = row
    require(by_worker.keys() == expected.keys(), f"Missing workers: {expected.keys()-by_worker.keys()}")
    suite = by_worker["suite"]["suite"]
    check_suite(suite, stages["Forever release suite"]["State"])
    return {"stages": stages, "suite": suite}


def assemble():
    work, package, stamp = context()
    attempt = stamp["GITHUB_RUN_ATTEMPT"]
    base = BUILD / "worker-results"
    paths = {p.name: p for p in base.iterdir()}
    expected = {f"forever-part-{attempt}-{name}": name for name in partitions(stamp["RELEASE_QUALIFICATION"])}
    require(paths.keys() == expected.keys(), "Missing or unexpected job artifacts")
    receipts = []
    for key, worker in expected.items():
        source = paths[key] / stamp["commit"]
        require(read(source / "archive-members.json") == package, f"Package differs in {worker}")
        proof = source / "partitions" / f"{worker}.json"
        require(list((source / "partitions").iterdir()) == [proof], f"Ambiguous worker {worker}")
        receipt = read(proof)
        require(receipt["worker"] == worker, f"Misrouted receipt from {worker}")
        receipts.append(receipt)
        if worker == "controls":
            report = source / "controls/report.json"
            control = read(report)
            require(digest(report) == receipt["controls_sha256"] and control["inputs"]["commit"] == stamp["commit"]
                    and control["inputs"]["package"] == stamp["package"]
                    and (control["status"] == "passed") == (receipt["stages"][0]["State"] == "passed"),
                    "Controls evidence conflicts with stage or archive")
        if worker == "timing":
            require(digest(source / "timing/report.json") == receipt["timing_sha256"], "Timing receipt changed")
        for child in source.iterdir():
            if child.name in ("archive-members.json", "partitions"):
                continue
            # The code VM and stock controls each build their own private copy.
            if child.name == "saved-guide-phase-fixture" and worker == "code":
                target = work / "vm-guide-phase-fixture"
            else:
                target = work / child.name
            require(not target.exists(), f"Overlapping results at {child.name}")
            child.replace(target)
    verified = combine(receipts, stamp)
    for row in receipts:
        dump(work / "partitions" / (row["worker"] + ".json"), row)
    dump(work / "archive-members.json", package)
    dump(BUILD / "verified-stages.json", verified)
    print(f"Verified {len(receipts)} workers for {len(package['members'])} exact package members.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("prepare", "record", "assemble", "timing"))
    parser.add_argument("--worker", choices=JOBS)
    parser.add_argument("--timing-exit", type=int)
    args = parser.parse_args()
    if args.action == "prepare":
        prepare()
    elif args.action == "record":
        record(args.worker, args.timing_exit)
    elif args.action == "assemble":
        assemble()
    else:
        work, _, stamp = context()
        report = read(work / "timing/report.json")
        status = check_timing(report, stamp)
        print("Forever hosted timing disposition " + json.dumps(report, separators=(",", ":")))
        return status
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
