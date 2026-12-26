"""Data-only daily releases. The accepted main tree owns generation and policy."""
from __future__ import annotations

import json
from pathlib import Path
import re
import sys

from bs4 import BeautifulSoup

from tools import forever_release as release, forever_weekly as weekly
from tools import forever_guide_updates as updates
from tools.forever_discovery import CATALOG, Capture, save, search_index
from tools.forever_raid_progression import projected_routes
from tools.project import load_json, write_text

REPO = "codecrete-ross/BigBisList"
BASELINE = "FOREVER_LIVE_BASELINE_TAG"
SWITCH = "FOREVER_DATA_AUTO_RELEASE"
FILES = "https://www.curseforge.com/wow/addons/big-bis-list/files/all"


def controls(root):
    rows = weekly.gh_json(root, "variable", "list", "--repo", REPO, "--json", "name,value")
    return {r["name"]: r["value"] for r in rows if r["name"] in {BASELINE, SWITCH}}


def public_check(root, sha, event, ref):
    """Only the latest matching public workflow can authorize the next step."""
    runs = weekly.gh_json(root, "run", "list", "--repo", REPO, "--workflow", "release-check.yml",
                          "--event", event, "--commit", sha, "--json", "headSha,headBranch,conclusion")
    for row in runs:
        if row["headSha"] != sha or row["headBranch"] != ref:
            continue
        if not row["conclusion"]:
            return False
        if row["conclusion"] != "success":
            raise ValueError(f"Public release check for {ref} at {sha}: {row['conclusion']}")
        return True
    return False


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
    return public_check(root, sha, "push", tag)


def baseline(root, directory, main):
    # An operator records launch acceptance only after checking the live package,
    # public tag, merged commit and actual CurseForge ingestion.
    marker = directory / "activation.json"
    proof = directory / "first-launch.json"
    if not proof.is_file():
        return None
    accepted = load_json(proof)
    tag = accepted.get("tag")
    if (accepted.get("approved") is not True or not tag or not release.VERSION.fullmatch(tag)
            or accepted.get("commit") != release.tag_commit(root,tag)
            or accepted.get("digest") != release.artifact_digest(root,accepted["commit"])
            or accepted.get("curseforge") != "BigBiSList-" + tag + ".zip"
            or not re.fullmatch("[a-f0-9]{64}",accepted.get("ingestion_sha256",""))):
        return None
    current = controls(root)
    if current or marker.exists():
        if not marker.exists():
            save(marker, {"mode": "existing", "tag": tag, "commit": accepted["commit"]})
        activation = load_json(marker)
        # A crash after the second remote write still needs operator review.
        if (activation.get("mode") not in ("existing", "enabled")
                or activation.get("tag") != tag or activation.get("commit") != accepted["commit"]
                or current.get(BASELINE) != tag or current.get(SWITCH) != "true" or not qualified(root, main, tag)):
            return None
        return tag
    if weekly.newest_tag(root,main) != tag or not qualified(root, main, tag) or main != release.tag_commit(root, tag):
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


def catalog_value(field, key, row):
    """Compare the same player inputs across published, parent and proposed data."""
    if row is None:
        return None
    if field == "assertions":
        return row["name"], row.get("slot"), row.get("quality"), row["facts"]
    record = search_index({"items": {key: row}}).get(key)
    return row["name"], row["status"], row["phase"], record, list(projected_routes(row))


def acquisition_values(doc):
    assertions = {key: catalog_value("assertions", key, row) for key, row in doc.get("assertions", {}).items()}
    routes = {}
    for key, row in doc["items"].items():
        paths = list(projected_routes(row))
        if paths:
            routes[key] = paths
    return assertions, routes


def change_notes(before, after):
    left, right = search_index(before), search_index(after)
    changes = ["Updated Forever acquisition sources."] if acquisition_values(before) != acquisition_values(after) else []
    if left == right:
        return changes
    if set(left) - set(right):
        raise ValueError("Historical discovery removal requires review")
    notes = changes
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


def freeze_cycle(root, directory, base, commit, inputs, availability=None):
    """Write before the integration push. A losing candidate never becomes eligible."""
    proof = directory / "first-launch.json"
    if not proof.is_file():
        return
    base, commit = weekly.checked_sha(base), weekly.checked_sha(commit)
    folder = directory / "queue" / commit
    manifest = folder / "cycle.json"
    if weekly.git_text(root,"show","-s","--format=%P",commit) != base:
        raise ValueError("Collection parent changed")
    sources = sorted(inputs)
    if set(sources) - updates.NOTES.keys():
        raise ValueError("Unexpected collection input")
    # Parent and candidate are immutable. Fingerprint the actual approved
    # sections, not all the other pages present in a development worktree.
    record = dict(base=base,commit=commit,inputs=sources,tag=load_json(proof)["tag"],
                  facts=updates.digest(availability) if availability else None)
    if manifest.exists():
        if load_json(manifest) != record:
            raise ValueError("Collection evidence changed after qualification")
        return
    if availability:
        for entry in availability["staged_snapshots"]:
            location = Path(entry["file"])
            if (location.is_absolute() or ".." in location.parts or location.parts[:1]!=("snapshots",)
                    or not release.allowed_data(entry["target"])):
                raise ValueError("Unexpected frozen evidence location")
            # Read the normalized snapshot actually in the qualified commit.
            save(folder/location,json.loads(release.blob(root,commit,entry["target"])))
        save(folder/"integration.json",availability)
    save(manifest,record)


def pending_cycle(root, directory, revision, tag):
    if not revision:
        return
    eligible = []
    for path in (directory/"queue").glob("*/cycle.json"):
        if (path.parent/"complete.json").exists() or (path.parent/"review.json").exists():
            continue
        cycle = load_json(path)
        commit = weekly.checked_sha(cycle["commit"])
        if path.parent.name != commit or cycle["tag"] != tag or not release.is_ancestor(root,commit,revision):
            continue
        if weekly.git_text(root,"show","-s","--format=%P",commit) != cycle["base"]:
            raise ValueError("Invalid retained collection parent")
        if cycle["facts"] and updates.digest(load_json(path.parent/"integration.json")) != cycle["facts"]:
            raise ValueError("Availability bundle changed")
        eligible.append(cycle)
    # A release can still be waiting for ingestion when the next cycle qualifies.
    if eligible:
        return next(c for c in eligible if all(c is other or release.is_ancestor(
                    root,c["commit"],other["commit"]) for other in eligible))


def guide_changes(root, main, cycle, held):
    result = {}
    for path in cycle["inputs"]:
        if path not in updates.NOTES:
            raise ValueError("Unapproved guide input")
        current, before, after = (json.loads(release.blob(root,rev,path))
                                  for rev in (main,cycle["base"],cycle["commit"]))
        live = updates.semantic(path,current)
        updated = updates.publication_input(path,current,before,after,held)
        if live != updates.semantic(path,updated):
            result[path] = updated
    return result


def published_catalog(root, main, cycle, held):
    current, before, after = (json.loads(release.blob(root,rev,CATALOG))
                              for rev in (main,cycle["base"],cycle["commit"]))
    for field in ("items","assertions"):
        old = before.get(field,{})
        for identity, row in after.get(field,{}).items():
            if old.get(identity) == row:
                continue
            parent = catalog_value(field, identity, old.get(identity))
            proposed = catalog_value(field, identity, row)
            live = catalog_value(field, identity, current.setdefault(field, {}).get(identity))
            if parent == proposed or live == proposed:
                continue
            if live != parent:
                held.append(dict(identity=identity,reason="published discovery advanced",
                                 retry="next collection after reconciliation"))
                continue
            current[field][identity] = row
    return current


def snapshot_changes(root, folder, main, cycle, held):
    """Reapply only qualified changes whose target on main still matches the parent."""
    if not cycle["facts"]:
        return None
    report = load_json(folder / "integration.json")
    if updates.digest(report) != cycle["facts"]:
        raise ValueError("Availability bundle changed")
    changed = release.changed_paths(root, cycle["base"], cycle["commit"])
    advanced = release.changed_paths(root, cycle["base"], main)
    remaining = release.changed_paths(root, main, cycle["commit"])
    selected = []
    state = folder / "apply" / weekly.checked_sha(main)
    for entry in report["staged_snapshots"]:
        target, path = entry["target"], Path(entry["file"])
        if (not release.allowed_data(target) or path.is_absolute() or ".." in path.parts
                or path.parts[:1] != ("snapshots",)):
            raise ValueError("Unexpected frozen evidence location")
        if target not in changed or target not in remaining:
            continue
        if target in advanced:
            held.append(dict(target=target, reason="published snapshot advanced",
                             retry="next collection after reconciliation"))
            continue
        # apply_snapshots checks the original URL, content digest, build and destination again.
        save(state / path, load_json(folder / path))
        selected.append(entry)
    if selected:
        save(state / "integration.json", dict(report, staged_snapshots=selected))
        return state
    return None


def prepare(root, directory, main, tag, cycle, day):
    previous = weekly.newest_tag(root, main)
    if not previous or main != release.tag_commit(root, previous) or not weekly.regular_release(weekly.published(root, previous)):
        raise ValueError("Main must be the current published release")
    # Only normalized inputs cross branches. Never copy a development Lua file or producer.
    before = json.loads(release.blob(root, main, CATALOG))
    held = []
    folder = directory / "queue" / cycle["commit"]
    facts = snapshot_changes(root, folder, main, cycle, held)
    catalog = published_catalog(root,main,cycle,held)
    notes = change_notes(before, catalog)
    changes = guide_changes(root,main,cycle,held)
    # Each prepare recomputes conflicts against the actual published tree.
    save(folder / "held.json", held)
    notes.extend(updates.NOTES[path] for path in changes)
    if not notes and not facts:
        return {"status": "unchanged"}
    directory.mkdir(parents=True, exist_ok=True)
    path = weekly.checkout(root, directory, main)
    log = directory / "release.log"
    save(path / CATALOG, catalog)
    updates.apply(path, changes, log)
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


def ingestion(directory, version, notes):
    """Require the project file and its actual changelog. Unknown markup stays pending."""
    if not release.VERSION.fullmatch(version):
        raise ValueError("Invalid published version")
    capture = Capture(directory, True)
    raw, listing = capture.get("curseforge", FILES)
    links = BeautifulSoup(raw, "html.parser").select("a[href]")
    filename = f"BigBiSList-{version}.zip"
    ids = set()
    for link in links:
        match = re.fullmatch(r"(?:https://www\.curseforge\.com)?/wow/addons/big-bis-list/files/([1-9]\d*)", link["href"])
        if match and (filename in link.stripped_strings or link.get("title") == filename):
            ids.add(match[1])
    if len(ids) != 1:
        return None
    identifier = ids.pop()
    raw, file = capture.get("file-" + identifier, FILES.removesuffix("all") + identifier)
    detail = BeautifulSoup(raw, "html.parser")
    if filename not in detail.stripped_strings:
        return None
    # Compare section dates and bullet text in order, excluding site navigation.
    def plain(text):
        return " ".join(text.replace("`", "").split())

    expected = []
    for line in notes.splitlines():
        if line.startswith("## "):
            expected.append((plain(line[3:]), []))
        elif expected and line.startswith("- "):
            expected[-1][1].append(plain(line[2:]))
    if not expected or not expected[0][0].startswith(version + " - "):
        return None
    actual = []
    section = None
    for tag in detail.find_all(["h1", "h2", "h3", "li"]):
        text = plain(tag.get_text())
        if tag.name == "li":
            if section is not None:
                section.append(text)
        elif re.fullmatch(r"\d+\.\d+\.\d+ - \d{4}-\d{2}-\d{2}", text):
            section = []
            actual.append((text, section))
        else:
            section = None
    if actual == expected and all(lines for _, lines in actual):
        return {"file_id": identifier, "listing": listing, "file": file}


def run(root: Path, state: Path, day, *, revision=None):
    directory = state / "publication"
    main = weekly.fetch_main(root)
    tag = baseline(root, directory, main)
    if not tag:
        return {"status": "dormant"}
    active = directory / "active.json"
    receipt = load_json(active) if active.exists() else {}
    queue = directory / "queue"
    if receipt.get("status") == "ingested" and receipt.get("cycle"):
        save(queue / weekly.checked_sha(receipt["cycle"]) / "complete.json", receipt)
    if receipt.get("status") in (None, "ingested", "repin"):
        cycle = pending_cycle(root,directory,revision,tag)
        if not cycle:
            return {"status":"unchanged"}
        receipt = prepare(root,directory,main,tag,cycle,day)
        receipt["cycle"] = cycle["commit"]
        folder = queue / cycle["commit"]
        if (folder / "held.json").exists():
            receipt["held"] = load_json(folder / "held.json")
        if receipt["status"] == "unchanged":
            if receipt.get("held"):
                # Reconciliation needs a fresh observation. Retrying this
                # frozen delta can only hide later, independent corrections.
                receipt["status"] = "review"
                save(folder / "review.json", receipt)
            else:
                save(folder / "complete.json", receipt)
            if pending_cycle(root,directory,revision,tag):
                return dict(receipt,status="followup")
            return receipt
        save(directory / "weekly.json", receipt)
        save(active, receipt)
    cycle_id = receipt.get("cycle")
    held = receipt.get("held")

    def checkpoint(value):
        if cycle_id:
            value["cycle"] = cycle_id
            if held:
                value["held"] = held
        save(active, value)
        return value

    def enabled():
        # A lookup or full verification can outlive an operator's decision.
        # Leave the last durable checkpoint intact if a remote write is declined.
        return controls(root) == {BASELINE: tag, SWITCH: "true"}

    author = weekly.gh_json(root, "api", "user")["login"]
    if not enabled():
        return {"status": "disabled"}
    if receipt["status"] == "ready":
        journal = load_json(directory / "weekly.json")
        if (journal.get("status") not in ("ready", "submitted")
                or any(journal.get(key) != receipt.get(key) for key in ("cycle", "tree", "base", "version"))
                or journal["status"] == "ready" and journal.get("commit") != receipt["commit"]):
            raise ValueError("Publication journal disagrees with the qualified candidate")
        if journal["status"] == "submitted":
            receipt = checkpoint(journal)
    if receipt["status"] == "ready":
        current = weekly.fetch_main(root)
        if current != receipt["base"]:
            # Never submit a stale head or repin a submitted PR. The scheduler
            # must reproject the original immutable cycle and rerun FullData.
            checkpoint(dict(receipt, status="repin", advanced=current))
            return dict(receipt, status="followup", reason="Main moved before submission")
        receipt = weekly.submit(root, directory, tag, day, author, reprepare=False, enabled=enabled)
        if receipt["status"] == "disabled":
            return receipt
        checkpoint(receipt)
    if receipt["status"] == "submitted":
        pr = weekly.gh_json(root, "pr", "view", str(receipt["number"]), "--json",
                            "state,mergeCommit,headRefOid,headRefName,baseRefName,isCrossRepository,autoMergeRequest")
        if not enabled():
            return {"status": "disabled"}
        branch = weekly.DATA_BRANCH + receipt["version"] + "-" + receipt["tree"][:12]
        if (pr["headRefOid"] != receipt["commit"] or pr["state"] not in ("OPEN", "MERGED")
                or pr["baseRefName"] != "main" or pr["headRefName"] != branch or pr["isCrossRepository"]):
            raise ValueError("Public PR was changed or closed")
        if not public_check(root, receipt["commit"], "pull_request", branch):
            return receipt
        if pr["state"] != "MERGED":
            # A restart may occur after the PR checkpoint, before auto-merge was requested.
            if pr["state"] == "OPEN" and not pr.get("autoMergeRequest"):
                if weekly.fetch_main(root) != receipt["base"]:
                    raise ValueError("Main moved before auto-merge")
                if not enabled():
                    return {"status": "disabled"}
                weekly.command(root, "gh", "pr", "merge", str(receipt["number"]), "--auto",
                               "--squash","--match-head-commit",receipt["commit"])
            return receipt
        merge = pr["mergeCommit"]["oid"]
        weekly.fetch_main(root)
        if weekly.git_text(root, "rev-parse", merge + "^{tree}") != receipt["tree"]:
            raise ValueError("Merge tree differs from qualified data")
        receipt = weekly.verify_merge(root, directory, merge, tag, REPO, author, receipt["number"])
        if receipt["status"] != "verified":
            raise ValueError("Missing merge evidence")
        save(directory / "publish.json", receipt)
        checkpoint(receipt)
    if receipt["status"] == "verified":
        if not enabled():
            return {"status": "disabled"}
        # Only the queue owns cycle and held. All merge evidence, including the
        # exact PR and artifact digest, must agree with the journal read by publish.
        expected = {k: v for k, v in receipt.items() if k not in ("cycle", "held")}
        receipt = weekly.publish(root, directory, tag, expected=expected, enabled=enabled,
                                 tag_ready=lambda sha, version: public_check(root, sha, "push", version))
        if receipt["status"] == "disabled":
            return receipt
        checkpoint(receipt)
    if receipt["status"] == "published":
        from tempfile import mkdtemp
        capture = Path(mkdtemp(prefix="ingestion-",dir=directory))
        notes = release.blob(root, weekly.checked_sha(receipt["commit"]), "RELEASE_NOTES.md").decode()
        proof = ingestion(capture, receipt["version"], notes)
        if proof:
            receipt.update(status="ingested", ingestion=proof)
            checkpoint(receipt)
            if cycle_id:
                folder = queue / weekly.checked_sha(cycle_id)
                if held:
                    save(folder / "review.json", receipt)
                save(folder / "complete.json", receipt)
            if pending_cycle(root,directory,revision,tag):
                return dict(receipt,status="followup")
    return receipt
