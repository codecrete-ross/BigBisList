"""Collect Forever evidence independently and qualify isolated development candidates."""
from __future__ import annotations

import argparse
from datetime import date, datetime, timedelta
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
from zoneinfo import ZoneInfo

from tools import forever_weekly as weekly, forever_release as release
from tools import forever_guide_updates as updates
from tools.forever_discovery import CATALOG, collect, save
from tools.forever_qualify import SOURCE_HOOKS, local_path
from tools.forever_refresh_http import workspace_lock
from tools.project import ROOT, load_json

REF = "refs/heads/codex/forever-integration"
ORIGIN = "https://github.com/codecrete-ross/BigBisList"


def destination(root):
    for flags in ([], ["--push"]):
        url = weekly.git_text(root, "remote", "get-url", *flags, "origin")
        if url.removesuffix(".git").lower() != ORIGIN.lower():
            raise ValueError("Unexpected repository")
    return weekly.checked_sha(weekly.git_text(root, "ls-remote", "--exit-code", "origin", REF).split()[0])


def cycle(day, prior):
    today = date.fromisoformat(day)
    if today.isoformat() != day:
        raise ValueError("Expected an ISO Pacific date")
    last = date.fromisoformat(prior["day"]) if prior else today - timedelta(days=1)
    if last > today:
        raise ValueError("Future checkpoint")
    wednesday = today - timedelta(days=(today.weekday() - 2) % 7)
    return {"missed": max(0, (today - last).days - 1),
            "full": not prior or last < wednesday or bool(prior.get("audit_due"))}


def settled(prior, day, base):
    result = prior.get("development", {})
    return (prior.get("day") == day and not prior.get("retry") and not prior.get("audit_due")
            and not prior.get("failures") and result.get("status") in ("integrated", "unchanged")
            and result.get("commit", result.get("base")) == base)


def stage(run, name, action):
    try:
        result = action()
        save(run / (name + ".json"), result)
        return result
    except Exception as exc:
        # A bad provider cannot skip another provider or suppress Wednesday winners.
        error = {"failed": True, "error": str(exc)[:400]}
        save(run / (name + ".error.json"), error)
        return error


def independent(root, state, run, day, online, full):
    cache, log = state / "cache", run / "prepare.log"
    cache.mkdir(exist_ok=True)
    results = {}
    if full:
        (run / "cache").mkdir(exist_ok=True)
        results["winners"] = stage(run, "winners", lambda: weekly.winner_gate(root, run, log, exact=True))
    results["effects"] = stage(run, "effects", lambda: weekly.effect_review(
        root, online=online, archive=cache / "gear-effects"))

    def availability():
        weekly.command(root, sys.executable, "-B", "-m", "tools.scrape_wowhead", "refresh-availability",
                       "--flavor", "forever", "--state-dir", str(cache), *(["--online"] if online else []), log=log)
        return load_json(cache / "report.json")

    results["availability"] = stage(run, "availability", availability)
    results["guides"] = stage(run, "guides", lambda: weekly.guide_intake(
        root, state, log, online=online, today=day, icy_proof=None))
    if (root / "data/canonical/forever/raid_guides.json").is_file():
        from tools.forever_raid_guides import audit_cycle
        results["raid_guides"] = stage(run, "raid-guides", lambda: audit_cycle(root, state, run, day, full))
    if (root / "tools/forever_enhancement_sources.py").is_file():
        def enhancements():
            from tools.forever_enhancement_sources import weekly_refresh
            return weekly_refresh(root, cache / "enhancements", online=online)
        results["enhancements"] = stage(run, "enhancements", enhancements)
    return results


def catalog_facts(catalog):
    # The run archives the complete catalog before integration. A new provider
    # receipt alone does not change discovery facts or the generated indexes.
    facts = {key: value for key, value in catalog.items() if key != "source_revisions"}
    facts["items"] = {identity: {key: value for key, value in row.items() if key != "evidence"}
                      for identity, row in catalog["items"].items()}
    return facts


def candidate(root, state, run, base, catalog):
    old = load_json(root / CATALOG)
    patch = run / "verified.patch"
    apply_patch = patch.exists() and base == load_json(run / "started.json")["base"]
    changes = updates.read_delta(run, base)
    if not changes and not apply_patch and catalog_facts(old) == catalog_facts(catalog):
        return {"status": "unchanged", "base": base}
    hooks = state / "hooks"
    if not all((hooks / (name + ".sh")).is_file() for name in SOURCE_HOOKS):
        return {"status": "qualification adapters required", "base": base}
    path = weekly.checkout(root, run, base)
    log = run / "candidate.log"
    if apply_patch:
        release.git(path, "apply", "--index", str(patch))
    save(path / CATALOG, catalog)
    updates.apply(path, changes, log)
    for args in (("tools.generate_lua", "--flavor", "forever"),
                 ("tools.generate_lua", "--flavor", "forever", "--check"),
                 ("unittest", "tests.test_forever_discovery")):
        weekly.command(path, sys.executable, "-B", "-m", *args, log=log)
    if not release.git(path, "diff", "--name-only", "HEAD", "--").strip():
        return {"status": "unchanged", "base": base}
    produced = set(changes)
    if updates.ENHANCE in changes:
        produced.add(release.CANONICAL + "enhancements.json")
    if updates.PRE in changes:
        produced.add(release.CANONICAL + "guide_routes.json")
    release.git(path, "add", "--", CATALOG, *sorted(release.PAYLOADS | produced))
    # Recover the exact commit after an interrupted push or qualification. Never
    # borrow a receipt for another parent or even a one-byte change to the tree.
    tree = weekly.git_text(path, "write-tree")
    checkpoint = state / "candidates" / base / (tree + ".json")
    if checkpoint.exists():
        commit = weekly.checked_sha(load_json(checkpoint)["commit"])
        if (weekly.git_text(path, "show", "-s", "--format=%P %T", commit) != base + " " + tree):
            raise ValueError("Candidate checkpoint mismatch")
        release.git(path, "switch", "--detach", commit)
    else:
        release.git(path, *weekly.BOT, "commit", "-m", "Refresh Forever discovery search")
        commit = release.commit_id(path, "HEAD")
        save(checkpoint, {"commit": commit})
    if any(not release.allowed_data(name) for name in release.changed_paths(path, base, commit) - release.PAYLOADS):
        raise ValueError("Unexpected development delta")
    branch = "codex/forever-collection-" + commit[:16]
    # Never reattach or move a branch owned by a retained worktree.
    if not weekly.git_text(path, "branch", "--list", branch):
        release.git(path, "switch", "-c", branch)
    else:
        if release.commit_id(path, "refs/heads/" + branch) != commit:
            raise ValueError("Candidate branch changed")
        owner = weekly.git_text(path, "for-each-ref", "--format=%(worktreepath)", "refs/heads/" + branch)
        if not owner:
            release.git(path, "switch", branch)
        else:
            path = Path(owner).resolve()
            if (not path.is_relative_to(state / "runs") or release.commit_id(path, "HEAD") != commit
                    or weekly.git_text(path, "status", "--porcelain")
                    or weekly.git_text(path, "branch", "--show-current") != branch):
                raise ValueError("Retained candidate is no longer clean and pinned")
    release.git(path, "push", "origin", commit + ":refs/heads/" + branch)
    save(run / "candidate.json", {"base": base, "commit": commit, "branch": branch})
    scratch = state / "qualification"
    exports = sorted(scratch.glob("*/guide-export/manifest.json"), key=lambda f: f.stat().st_mtime)
    reuse = ["--guide-import", str(exports[-1].parent)] if exports else []
    qualification = subprocess.run(
        [sys.executable, "-B", "-m", "tools.forever_qualify", "--commit", commit, *reuse,
         "--defer-windows", "--integration-base", base, "--scratch", str(scratch),
         "--hooks", str(hooks), "--guide-workers", "4"],
        cwd=path, env=dict(os.environ, BBL_CHECKOUT=str(path)))
    if destination(root) != base:
        return {"status": "advanced", "candidate": commit}
    qualification.check_returncode()
    from tools.forever_publication import freeze_cycle
    freeze_cycle(path, state/"publication", base, commit, changes,
                 load_json(run/"availability.json") if apply_patch else None)
    # Ordinary fast-forward push also rejects a race after the remote check.
    try:
        release.git(path, "push", "origin", commit + ":" + REF)
    except subprocess.CalledProcessError:
        if destination(root) != base:
            return {"status": "advanced", "candidate": commit}
        raise
    return {"status": "integrated", "commit": commit, "base": base}


def integrate(state, run, base, catalog, day):
    for attempt in range(3):
        tip = destination(ROOT)
        if tip != base:
            release.git(ROOT, "fetch", "origin", REF)
            if not release.is_ancestor(ROOT, base, tip):
                raise ValueError("Non-descendant integration tip")
            root = weekly.checkout(ROOT, run, tip)
            # Do not interpret evidence with a stale collector.
            if release.changed_paths(root, base, tip, "tools/forever_collector.py", "tools/forever_discovery.py",
                                     "tools/forever_acquisition.py", "tools/forever_raid_guides.py",
                                     "tools/forever_guide_updates.py"):
                return {"status": "collector changed, repin required"}
            if (run / "verified.patch").exists() or (run / "guide-delta.json").exists() or release.changed_paths(
                    root, base, tip, "docs/internal/forever-api-builds.json",
                    "data/canonical/forever/scrape_manifest.json"):
                return {"status": "inputs changed, repin required"}
            catalog, report = collect(root, state, day, False, budget=10000)
            save(run / f"rebased-{attempt}.json", report)
            base = tip
        else:
            root = ROOT if release.commit_id(ROOT, "HEAD") == base else weekly.checkout(ROOT, run, base)
        result = candidate(root, state, run, base, catalog)
        if result["status"] != "advanced":
            return result
    return {"status": "destination busy"}


def execute(args):
    day, base, state = args.date, weekly.checked_sha(args.source_commit), local_path(args.state_dir)
    if state.is_relative_to(ROOT):
        raise ValueError("Keep private state outside the checkout")
    scheduled = args.mode == "scheduled"
    if release.commit_id(ROOT, "HEAD") != base or weekly.git_text(ROOT, "status", "--porcelain"):
        raise ValueError("Expected a clean pinned commit")
    if scheduled:
        if day != datetime.now(ZoneInfo("America/Los_Angeles")).date().isoformat():
            raise ValueError("Scheduled runs must use today's Pacific date")
        local_path(ROOT)
        if not args.online or destination(ROOT) != base or weekly.git_text(ROOT, "branch", "--show-current"):
            raise ValueError("Expected a detached current integration checkout and --online")
    with workspace_lock(state):
        marker = state / "scheduled.json"
        prior = load_json(marker) if marker.exists() else {}
        plan = cycle(day, prior)
        if scheduled and settled(prior, day, base):
            return {"status": "already collected", "day": day}
        parent = state / "runs" / day / base / args.mode
        parent.mkdir(parents=True, exist_ok=True)
        run = Path(tempfile.mkdtemp(dir=parent, prefix="attempt-"))
        full = args.mode == "full" or plan["full"] and args.mode != "targeted"
        report = {"day": day, "base": base, **plan, "full": full}
        save(run / "started.json", report)
        if scheduled:
            # A crash must never leave an older success suppressing this attempt.
            save(marker, {**report, "retry": True, "audit_due": full,
                          "source_failures": prior.get("source_failures", {})})
        stages = {} if args.mode == "targeted" else independent(ROOT, state, run, day, args.online, full)
        report["failures"] = [k for k, v in stages.items() if v.get("failed")]
        report["audit_due"] = full and not stages.get("winners", {}).get("ok")
        guides = stages.get("guides", {})
        report["review"] = {"effects": weekly.effect_review_blocked(stages.get("effects", {})),
                            "enhancement_changes": len(stages.get("enhancements", {}).get("changed", [])),
                            "guide_changes": len(guides.get("changed", [])), "guide_errors": len(guides.get("errors", []))}
        raid = stages.get("raid_guides", {})
        report["review"].update(raid_changes=len(raid.get("changed", [])),
                                raid_unavailable=len(raid.get("unavailable", [])))
        report["guide_projection"] = stage(run, "guide-projection", lambda: updates.stage(ROOT, state, run, stages, base))
        if report["guide_projection"].get("failed"):
            report["failures"].append("guide-projection")
        catalog, evidence = collect(ROOT, state, day, args.online, args.item, 1500 if full else 380)
        save(run / "discovery.json", evidence)
        save(run / "catalog.json", catalog)
        report.update(counts=evidence["counts"], source_errors=len(evidence["errors"]))
        report["source_failures"] = {key: prior.get("source_failures", {}).get(key, 0) + 1
                                     for key in evidence["errors"]}
        report["persistent"] = sorted(key for key, count in report["source_failures"].items() if count >= 3)
        if scheduled:
            availability = stages.get("availability", {})
            if (availability.get("staged_snapshots") and not weekly.review_blocked(availability)
                    and not report["review"]["effects"] and "effects" not in report["failures"]):
                def verify_facts():
                    path = weekly.checkout(ROOT, run, base)
                    # Each attempt has its own patch. Never reuse a stale successful patch on retry.
                    output = weekly.command(path, sys.executable, "-B", "-m", "tools.forever_weekly", "apply",
                                            "--write-patch", str(run), "--state-dir", str(state / "cache"))
                    return json.loads(output)
                report["facts"] = stage(run, "facts", verify_facts)
                if report["facts"].get("failed"):
                    report["failures"].append("facts")
            result = ({"status": "winner audit pending"} if report["audit_due"] else
                      stage(run, "development", lambda: integrate(state, run, base, catalog, day)))
            if result.get("failed"):
                result["status"] = "qualification or integration failed"
            report["development"] = result
            if result["status"] in ("integrated", "unchanged"):
                from tools.forever_publication import run as publish
                # Use only the exact qualified development projection, including after a rebase.
                revision = result.get("commit", result["base"])
                report["publication"] = stage(run, "publication", lambda: publish(ROOT, state, day, revision=revision))
                if report["publication"].get("failed"):
                    report["failures"].append("publication")
            report["retry"] = (result["status"] not in ("integrated", "unchanged") or report["audit_due"]
                               or bool(report["failures"]) or report.get("publication",{}).get("status")
                               in ("ready","submitted","verified","published","followup"))
        save(run / "result.json", report)
        if scheduled:
            save(marker, report)
        return report


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["scheduled", "full", "targeted", "recover"])
    parser.add_argument("--date", required=True)
    parser.add_argument("--source-commit", required=True)
    parser.add_argument("--state-dir", type=Path, required=True)
    parser.add_argument("--online", action="store_true")
    parser.add_argument("--item", type=int, action="append", default=[])
    args = parser.parse_args(argv)
    if bool(args.item) != (args.mode == "targeted") or any(not 0 < n < 10**9 for n in args.item):
        parser.error("Only targeted runs require one or more positive --item IDs")
    os.umask(0o077)
    os.environ["BBL_GUIDE_WORKERS"] = "4"
    result = execute(args)
    print(json.dumps(result, sort_keys=True))
    return int(bool(result.get("retry") or result.get("failures") or result.get("audit_due")
                    or args.mode == "targeted" and result.get("source_errors")))


if __name__ == "__main__":
    raise SystemExit(main())
