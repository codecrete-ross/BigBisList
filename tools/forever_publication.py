"""Data-only daily releases. The accepted main tree owns generation and policy."""
from __future__ import annotations

import json
from pathlib import Path
import re
import sys

from tools import forever_release as release, forever_weekly as weekly
from tools.forever_discovery import CATALOG, Capture, save, search_index
from tools.project import load_json, write_text

REPO = "codecrete-ross/BigBisList"
BASELINE = "FOREVER_LIVE_BASELINE_TAG"
SWITCH = "FOREVER_DATA_AUTO_RELEASE"
FILES = "https://www.curseforge.com/wow/addons/big-bis-list/files/all"


def controls(root):
    rows = weekly.gh_json(root, "variable", "list", "--repo", REPO, "--limit", "1000", "--json", "name,value")
    return {r["name"]: r["value"] for r in rows if r["name"] in {BASELINE, SWITCH}}


def qualified(root, main, tag):
    if not tag or not release.VERSION.fullmatch(tag):
        return False
    acceptance = release.baseline_acceptance(tag, root=root, revision=main)
    if not acceptance["ok"]:
        return False
    sha = acceptance["baseline_commit"]
    info = weekly.published(root, tag)
    if not weekly.regular_release(info) or info["tagName"] != tag:
        return False
    if info["body"].strip() != release.blob(root, sha, "RELEASE_NOTES.md").decode().strip():
        return False
    # Tag pushes always select the public profile. A development dispatch cannot authorize this.
    runs = weekly.gh_json(root, "run", "list", "--repo", REPO, "--workflow", "release-check.yml",
                          "--event", "push", "--commit", sha, "--json", "headSha,headBranch,conclusion")
    return any(row["headSha"] == sha and row["headBranch"] == tag and row["conclusion"] == "success"
               for row in runs)


def baseline(root, directory, main):
    marker = directory / "activation.json"
    current = controls(root)
    if current or marker.exists():
        if not marker.exists():
            save(marker, {"mode": "existing"})

        tag = current.get(BASELINE)
        if current.get(SWITCH) != "true" or not qualified(root, main, tag):
            return None
        return tag
    tag = weekly.newest_tag(root, main)
    if not qualified(root, main, tag) or main != release.tag_commit(root, tag):
        return None
    if weekly.fetch_main(root) != main or controls(root):
        return None
    # Record intent before writes. Deletion, disablement or partial initialization never re-arms.
    save(marker, {"tag": tag, "mode": "initializing", "commit": main})
    for key, value in ((BASELINE, tag), (SWITCH, "true")):
        # Create only. A concurrent explicit setting wins, including false.
        weekly.command(root, "gh", "api", "--method", "POST", f"repos/{REPO}/actions/variables",
                       "-f", "name=" + key, "-f", "value=" + value)
    if controls(root) != {BASELINE: tag, SWITCH: "true"}:
        raise ValueError("Release controls changed during initialization")
    save(marker, {"tag": tag, "mode": "enabled", "commit": main})
    return tag


def change_notes(before, after):
    left, right = search_index(before), search_index(after)
    if left == right:
        return []
    if set(left) - set(right):
        raise ValueError("Historical discovery removal requires review")
    notes = []
    added = right.keys() - left.keys()
    provisional = sum(right[key][3] for key in added)
    if provisional:
        notes.append(f"Added {provisional} provisional discoveries to Forever search.")
    if len(added) > provisional:
        notes.append(f"Added {len(added) - provisional} verified items to Forever search.")
    if any(left[key][3] and not right[key][3] for key in left):
        notes.append("Confirmed acquisition sources for previously provisional items.")
    if any(left[key] != right[key] for key in left) and not notes:
        notes.append("Updated item identities and evidence labels in Forever search.")
    return notes


def prepare(root, directory, main, tag, catalog, day, facts=None):
    previous = weekly.newest_tag(root, main)
    if not previous or main != release.tag_commit(root, previous) or not weekly.regular_release(weekly.published(root, previous)):
        raise ValueError("Main must be the current published release")
    # Only normalized inputs cross branches. Never copy a development Lua file or producer.
    before = json.loads(release.blob(root, main, CATALOG))
    notes = change_notes(before, catalog)
    if not notes and not facts:
        return {"status": "unchanged"}
    directory.mkdir(parents=True, exist_ok=True)
    path = weekly.checkout(root, directory, main)
    log = directory / "release.log"
    save(path / CATALOG, catalog)
    if facts:
        weekly.command(path, sys.executable, "-B", "-m", "tools.forever_weekly", "apply",
                       "--state-dir", str(facts), log=log)
        weekly.command(path, sys.executable, "-B", "-m", "tools.scrape_wowhead", "import", "--flavor", "forever", log=log)
        if weekly.effect_review_blocked(weekly.effect_review(path)):
            raise ValueError("Review changed mechanics before publishing")
        weekly.regenerate(path, log)
        changed = set(weekly.git_text(path, "diff", "--name-only", "HEAD").splitlines())
        for files, note in (
            ({"item_stats", "comparison_item_stats", "leveling_item_stats"}, "Updated verified equipment statistics."),
            ({"guide_routes", "leveling_availability"}, "Updated verified acquisition routes."),
            ({"bis_lists", "leveling_recommendations"}, "Updated Forever gearing recommendations."),
        ):
            if any(release.CANONICAL + name + ".json" in changed for name in files):
                notes.append(note)
        if not notes:
            notes.append("Updated Forever equipment data.")
    else:
        weekly.command(path, sys.executable, "-B", "-m", "tools.generate_lua", "--flavor", "forever", log=log)
    if not release.git(path, "diff", "--name-only", "HEAD", "--", *sorted(release.PAYLOADS)).strip():
        return {"status": "unchanged"}
    version = release.patch_version(previous)
    config = path / "Config.lua"
    readme = path / "README.md"
    history = path / "CHANGELOG.md"
    write_text(config, release.with_config_version(config.read_text(encoding="utf8"), version))
    write_text(readme, release.with_readme_version(readme.read_text(encoding="utf8"), previous, version))
    entry = f"## {version} - {day}\n\n" + "".join("- " + line + "\n" for line in notes)
    write_text(history, "# Changelog\n\n" + entry + "\n" + history.read_text(encoding="utf8").removeprefix("# Changelog\n\n"))
    weekly.command(path, sys.executable, "-B", "-m", "tools.generate_release_notes", "--version", version, log=log)
    release.git(path, "add", "-A", "--", ".")
    release.git(path, *weekly.BOT, "commit", "-m", f"Refresh Forever discoveries for {version}")
    commit = release.commit_id(path, "HEAD")
    receipt = weekly.validate_candidate(path, commit, tag)
    (directory / "cache").mkdir(exist_ok=True)
    if not weekly.winner_gate(path, directory, log, exact=True).get("ok"):
        raise ValueError("Candidate winner verification failed")
    weekly.run_gate(path, version, tag, log)
    return {**receipt, "base": main, "status": "ready", "tree": weekly.git_text(path, "rev-parse", "HEAD^{tree}")}


def run(root: Path, state: Path, catalog, day, facts=None):
    directory = state / "publication"
    main = weekly.fetch_main(root)
    tag = baseline(root, directory, main)
    if not tag:
        return {"status": "dormant"}
    active = directory / "active.json"
    receipt = load_json(active) if active.exists() else {}
    if receipt.get("status") in (None, "ingested"):
        receipt = prepare(root, directory, main, tag, catalog, day, facts)
        if receipt["status"] == "unchanged":
            return receipt
        save(directory / "weekly.json", receipt)
        save(active, receipt)
    author = weekly.gh_json(root, "api", "user")["login"]
    if controls(root) != {BASELINE: tag, SWITCH: "true"}:
        return {"status": "disabled"}
    if receipt["status"] == "ready":
        if weekly.fetch_main(root) != receipt["base"]:
            raise ValueError("Main moved before submission")
        receipt = weekly.submit(root, directory, tag, day, author, reprepare=False)
        save(active, receipt)
    if receipt["status"] == "submitted":
        pr = weekly.gh_json(root, "pr", "view", str(receipt["number"]), "--json", "state,mergeCommit,headRefOid")
        if pr["headRefOid"] != receipt["commit"] or pr["state"] == "CLOSED":
            raise ValueError("Public PR was changed or closed")
        if pr["state"] != "MERGED":
            return receipt
        merge = pr["mergeCommit"]["oid"]
        weekly.fetch_main(root)
        if weekly.git_text(root, "rev-parse", merge + "^{tree}") != receipt["tree"]:
            raise ValueError("Merge tree differs from qualified data")
        receipt = weekly.verify_merge(root, directory, merge, tag, REPO, author, receipt["number"])
        if receipt["status"] != "verified":
            raise ValueError("Missing merge evidence")
        save(directory / "publish.json", receipt)
        save(active, receipt)
    if receipt["status"] == "verified":
        if controls(root) != {BASELINE: tag, SWITCH: "true"}:
            return {"status": "disabled"}
        receipt = weekly.publish(root, directory, tag)
        save(active, receipt)
    if receipt["status"] == "published":
        raw, proof = Capture(directory / day, True).get("curseforge", FILES)
        if re.search(rb'BigBiSList[-_ ]' + re.escape(receipt["version"].encode()) + rb'\.zip', raw):
            receipt.update(status="ingested", ingestion=proof)
            save(active, receipt)
    return receipt
