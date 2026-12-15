"""Resume approved Forever dependencies from shared Git and the private live receipt.

The caller delivers claimed notices through Codex and acknowledges the returned
thread ID. This tool never creates chats, installs an addon or publishes a release.
"""
from __future__ import annotations

import argparse
from functools import lru_cache
import hashlib
import json
from pathlib import Path, PureWindowsPath
import re
import secrets
import sqlite3
import subprocess
import time

from tools.forever_regression import TOC, git, package_inventory
from tools.project import ROOT


SHARED = "refs/heads/codex/forever-integration"
BASE = "6500562e5a44f9ed281cce1b807c5f059bcfabbc"
VENDORS = "79427ec90a7aba101980b8caa90e2142274164cb"
PANEL_AND_BUYBACK = "f179fda53fe1fddb374c0303574321e7218d3abd"
CATALOG = "data/canonical/forever/discovery.json"
RAID_RUNTIME = {"UI.lua", "PublishedGearForever.lua"}
RAID_PATHS = RAID_RUNTIME | {"data/canonical/forever/raid_progression.json", "tools/forever_raid_progression.py"}
HOVER_DRIVER = "tests/replay_forever_hover.lua"
ADVICE_PROBES = ("tests/forever_publication_probe.lua", "tests/replay_forever_equipment_manager.lua")
AUDIT_READY = "docs/internal/approved-plans/36-ready.json"
AUDIT_TASK = "P36-audit-v1"
AUDIT_BASES = (
    "9419be1cca33440a505629bbdeb3e7f76e45b365",  # cumulative Plan 31–33 and 35 source
    "230944aeb74756b3871008622ae98bbf085ddfbf",  # outstanding raid filter fixes
)
STATE = Path.home() / "Library/Application Support/BigBiSList/handoffs"
RECEIPT = Path.home() / "Documents/Big BiS List/.migration/receipts/current-forever-install.json"
INDEX = ROOT / "docs/internal/approved-plans/index.md"
LEASE = 1800

# Evidence changes never choose the recipient or supply any instructions.
ROUTES = {
    AUDIT_TASK: ("36", "Freeze the cited shared commit for the approved one-time Plan 36 audit. "
                 "Verify the completed phases and combined code before four independent read-only reviews. "
                 "Compare with prior evidence only after collecting initial findings. Return one consolidated "
                 "report to Planning. No installation, release or runtime changes."),
    "P33-30-v1": ("30", "Refresh the historical Plan 29 baseline for Enhancements. Keep any newer delivery intact."),
    "P30-endgame-pr-v1": ("33", "Reconcile the shared Enhancements tab. Preserve its PR-only placement, history and scoring."),
    "P30-installed-v1": ("28", "Refresh the prior-install receipt for the stat panel delivery. Keep any later installation intact."),
    "P28-installed-v1": ("33", "Refresh the installed baseline for the raid work with Enhancements, "
                         "the stat panel and Buyback. Preserve newer qualified and installed changes."),
    "P28-priorities-v1": ("33", "Reconcile the updated stat component with the phase selector and endgame purposes."),
    "P31-discovery-v1": ("33", "Adopt the changed discovery catalog and verify ongoing automatic ingestion and provisional isolation."),
    "P33-source-v1": ("34", "Dec 15 user override. Proceed now with Plan 34A qualification and integration "
                      "on the shared progression source. Advance B and C in parallel in isolation. Do not wait "
                      "for installation, verification of a prior plan, player acceptance or PC availability. "
                      "Use pinned inputs, label live checks pending and preserve exact delivery requirements. "
                      "Use forever_qualify --defer-windows for source checks when available. "
                      "Coordinate one cumulative install with Plan 33 using the latest compatible qualified build."),
    "P33-installed-v1": ("34", "Refresh only the installed baseline for the next Windows delivery. "
                         "This receipt has no effect on development scheduling. Do not reinstall or downgrade."),
    "P34A-replay-v1": ("35", "The shared hover driver now connects the publication and equipment swap replays. "
                       "Use the matching controls in Plan 35 and distinguish first display, calculation readiness "
                       "and current visible advice. Retain historical gaps. No install or extra FullData run."),
    "P33-external-v1": ("29", "Recheck external comparisons and provisional badge exclusions with the new phase inputs."),
    "P33-coverage-v1": ("27", "Include progression controls in the continuing nonblocking coverage work."),
}


@lru_cache(maxsize=None)
def owner(plan):
    rows = [line for line in INDEX.read_text(encoding="utf-8").splitlines()
            if line.startswith("| 20") and f"]({plan}-" in line]
    if len(rows) != 1:
        raise ValueError(f"Expected one approved Plan {plan} owner")
    return re.search(r"thread://([a-f0-9-]{36})\?hostId=local", rows[0])[1]


def contains(commit, tip):
    if not re.fullmatch("[0-9a-f]{40}", commit):
        raise ValueError("Expected a full commit")
    result = subprocess.run(["git", "-C", str(ROOT), "merge-base", "--is-ancestor", commit, tip])
    if result.returncode not in (0, 1):
        result.check_returncode()
    return result.returncode == 0


def shared_head():
    if git("remote", "get-url", "origin").strip() != b"https://github.com/codecrete-ross/BigBisList.git":
        raise ValueError("Unexpected planning remote")
    tip, ref = git("ls-remote", "--exit-code", "--heads", "origin", SHARED).decode().split()
    if not re.fullmatch("[0-9a-f]{40}", tip):
        raise ValueError("Malformed shared commit")
    if subprocess.run(["git", "-C", str(ROOT), "cat-file", "-e", tip]).returncode:
        git("fetch", "--no-tags", "--no-write-fetch-head", "origin", SHARED)
    if ref != SHARED or not contains(BASE, tip):
        raise ValueError("Shared branch lost its installed baseline")
    return tip


def checked_live(receipt, tip):
    commit = receipt["source_commit"]
    files = receipt["files"]
    access = receipt["player_access"]
    inventory = hashlib.sha256(json.dumps(files, sort_keys=True, separators=(",", ":")).encode()).hexdigest()
    active = [row["Version"] for row in receipt["client_build"]["forever_rows"]
              if row["Product"] == "wowf" and row["Active"] == "1"]
    if (receipt["version"] != 2 or receipt["action"] != "install" or receipt["rollback_verified"] is not True
            or not receipt["rollback_copy"] or len(active) != 1 or not active[0]
            or PureWindowsPath(receipt["target"]) != PureWindowsPath(
                r"G:\Battle.net Games\World of Warcraft\_forever_\Interface\AddOns\BigBiSList")
            or any(receipt[key] != [] for key in ("missing_files", "extra_files", "mismatched_files"))
            or not re.fullmatch("[0-9a-f]{64}", receipt["package"]["sha256"])
            or access["standard_user"] is not True or not access["sid"] or access["toc"] != TOC
            or access["inventory_sha256"] != inventory or access["file_count"] != len(files)
            or receipt["file_count"] != len(files) or not contains(commit, tip)):
        raise ValueError("Unverified live receipt")
    _, expected = package_inventory(commit)
    if set(files) != set(expected):
        raise ValueError("Incomplete live tree")
    for name in expected:
        content = git("show", f"{commit}:{name}")
        if files[name] != {"bytes": len(content), "sha256": hashlib.sha256(content).hexdigest()}:
            raise ValueError(f"Live file differs from Git: {name}")
    return commit


def changed_paths(commit):
    return set(git("diff", "--name-only", "-z", BASE, commit).decode().split("\0"))


def source_events(tip, warnings=None):
    changed = changed_paths(tip)
    if AUDIT_READY in changed:
        try:
            if audit_ready(tip):
                yield AUDIT_TASK
        except (ValueError, subprocess.CalledProcessError) as error:
            if warnings is None:
                raise
            warnings.append(f"Audit withheld: {error}")
    if "ForeverEnhancements.lua" in git("show", f"{tip}:{TOC}").decode().splitlines():
        yield "P30-endgame-pr-v1"
    if {"tools/forever_spec_guides.py", "ForeverBrowse.lua",
            "tests/replay_forever_spec_priorities.lua"} <= changed:
        yield "P28-priorities-v1"
    if {CATALOG, "PublishedGearForever.lua"} <= changed:
        before, after = [json.loads(git("show", f"{ref}:{CATALOG}")) for ref in (BASE, tip)]
        if any(before[key] != after[key] for key in ("items", "progression")):
            yield "P31-discovery-v1"
    # The raid browser uses its own progression projection. The legacy
    # phase list stays PR-only so it cannot silently admit unverified ranks.
    if RAID_PATHS <= changed:
        yield "P33-source-v1"
        yield "P33-external-v1"
        yield "P33-coverage-v1"
    # The first Plan 34A measurement handoff requires both probes in the same driver.
    required = {HOVER_DRIVER, *ADVICE_PROBES}
    if required <= changed:
        present = git("ls-tree", "--name-only", tip, "--", *sorted(required)).decode().splitlines()
        if required == set(present):
            driver = git("show", f"{tip}:{HOVER_DRIVER}").decode()
            code = "\n".join(line.split("--", 1)[0] for line in driver.splitlines())
            calls = re.findall(r"""\bdofile\s*\(\s*["']([^"']+)["']\s*\)""", code)
            if set(ADVICE_PROBES) <= set(calls):
                yield "P34A-replay-v1"


def verified_receipt(db, raw, tip):
    # Reuse the expensive member comparison only for identical private receipt bytes.
    digest = hashlib.sha256(raw).hexdigest()
    cached = db.execute("SELECT source FROM verified WHERE digest=?", (digest,)).fetchone()
    current = json.loads(raw)
    if cached is None:
        commit = checked_live(current, tip)
        with db:
            db.execute("INSERT OR IGNORE INTO verified VALUES (?, ?)", (digest, commit))
    elif cached["source"] != current["source_commit"] or not contains(cached["source"], tip):
        raise ValueError("Live installation diverged from integration")
    return current


def audit_ready(tip):
    milestones = json.loads(git("show", f"{tip}:{AUDIT_READY}"))
    if not isinstance(milestones, dict) or set(milestones) != {"34A", "34B", "34C"}:
        raise ValueError("Expected completed Plan 34A, B and C commits")
    for commit in (*AUDIT_BASES, *milestones.values()):
        if not isinstance(commit, str) or commit == tip or not contains(commit, tip):
            raise ValueError("Missing required source ancestry")
    # Reject a marker that points at pre-redesign history for a phase.
    for commit in set(milestones.values()):
        if commit in AUDIT_BASES or not all(contains(base, commit) for base in AUDIT_BASES):
            raise ValueError("Stale Plan 34 milestone")
    return True


def discover(db, tip, receipt):
    warnings = []
    events = dict.fromkeys(source_events(tip, warnings), tip)
    try:
        current = verified_receipt(db, receipt.read_bytes(), tip)
        live = current["source_commit"]
        if contains(VENDORS, live):
            events["P33-30-v1"] = live
        if "ForeverEnhancements.lua" in current["files"]:
            # If a combined install arrived between passes, skip the obsolete
            # instruction to deliver the panel. A shared source merge is insufficient.
            if "ForeverBrowse.lua" in current["files"] and contains(PANEL_AND_BUYBACK, live):
                events["P28-installed-v1"] = live
            else:
                events["P30-installed-v1"] = live
        # The shared tip can already have raid data while the player still has Pre-Raid only.
        if RAID_RUNTIME <= current["files"].keys() and RAID_PATHS <= changed_paths(live):
            events["P33-installed-v1"] = live
    except (ValueError, OSError, KeyError, TypeError, subprocess.CalledProcessError) as error:
        # Incomplete Windows evidence cannot stop independent source notifications.
        warnings.append(f"Live events withheld: {error}")
    return events, warnings


def open_queue(path):
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    db = sqlite3.connect(path, timeout=10)
    db.row_factory = sqlite3.Row
    db.execute("""CREATE TABLE IF NOT EXISTS notices (
        task TEXT PRIMARY KEY, recipient TEXT NOT NULL, evidence TEXT NOT NULL,
        token TEXT UNIQUE, claimed INTEGER NOT NULL, delivered INTEGER)""")
    db.execute("CREATE TABLE IF NOT EXISTS verified (digest TEXT PRIMARY KEY, source TEXT NOT NULL)")
    return db


def claim(db, events, now):
    # Recompute readiness on retry so a reverted change cannot generate stale mail.
    notices = []
    with db:
        db.execute("BEGIN IMMEDIATE")
        for task, evidence in events.items():
            if task == AUDIT_TASK:
                prior = db.execute("SELECT evidence, delivered FROM notices WHERE task=?", (task,)).fetchone()
                if prior:
                    if prior["delivered"] is not None:
                        continue
                    if prior["evidence"] != evidence and contains(prior["evidence"], evidence):
                        if git("show", f"{prior['evidence']}:{AUDIT_READY}") == git("show", f"{evidence}:{AUDIT_READY}"):
                            evidence = prior["evidence"]
            plan, message = ROUTES[task]
            recipient = owner(plan)
            token = secrets.token_hex(16)
            updated = db.execute("""INSERT INTO notices VALUES (?, ?, ?, ?, ?, NULL)
                ON CONFLICT(task) DO UPDATE SET token=excluded.token, claimed=excluded.claimed,
                evidence=excluded.evidence WHERE delivered IS NULL AND claimed <= ?
                AND recipient=excluded.recipient""",
                (task, recipient, evidence, token, now, now - LEASE))
            if updated.rowcount:
                notices.append({"task": task, "thread": recipient, "token": token,
                                "message": f"{task} at {evidence}. {message} Start independent work now and reconcile "
                                           "in-flight checks at a safe checkpoint. "
                                           "Reuse this assignment if already received. Preserve frozen work and "
                                           "all qualification gates. No duplicate jobs."})
    return notices


def acknowledge(db, token, thread, now):
    with db:
        updated = db.execute("""UPDATE notices SET delivered=COALESCE(delivered, ?)
            WHERE token=? AND recipient=?""", (now, token, thread))
        if not updated.rowcount:
            raise ValueError("Unknown, superseded or misdirected handoff")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("claim")
    commands.add_parser("status")
    ack = commands.add_parser("ack")
    ack.add_argument("token")
    ack.add_argument("thread")
    args = parser.parse_args()
    db = open_queue(STATE / "dispatch.sqlite3")
    try:
        if args.command == "claim":
            tip = shared_head()
            events, warnings = discover(db, tip, RECEIPT)
            print(json.dumps(dict(tip=tip, notices=claim(db, events, int(time.time())), warnings=warnings)))
        elif args.command == "ack":
            acknowledge(db, args.token, args.thread, int(time.time()))
        else:
            print(json.dumps([dict(r) for r in db.execute(
                "SELECT task,recipient,evidence,claimed,delivered FROM notices ORDER BY task")]))
    finally:
        db.close()


if __name__ == "__main__":
    main()
