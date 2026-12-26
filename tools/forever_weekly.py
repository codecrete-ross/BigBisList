"""Prepare and publish approved Forever data patches from a disposable worktree."""
from __future__ import annotations

import argparse
from datetime import date
import json
import os
from pathlib import Path
import re
from sqlite3 import Error as DatabaseError
import subprocess
import sys
import tempfile

from tools import forever_release as release
from tools.forever import FOREVER_MANIFEST
from tools.project import ROOT, load_json, write_text


MAIN = "refs/remotes/origin/main"
ORIGIN_MAIN = "refs/heads/main"
FOREVER_SOURCE = "refs/heads/codex/wow-forever"
DATA_BRANCH = "codex/forever-data-"
BUNDLE_REF = "refs/weekly/verified"
SHA = re.compile(r"[0-9a-f]{40}")
BOT = ("-c", "user.name=Big BiS List data", "-c", "user.email=bigbislist-data@users.noreply.github.com")
GIT_AUTH = ("-c", "credential.helper=", "-c", "credential.helper=!gh auth git-credential")


def command(root: Path, *args: str, log: Path | None = None) -> bytes:
    environment = os.environ.copy()
    if args[0] != "gh":
        environment.pop("GH_TOKEN", None)
        environment.pop("GITHUB_TOKEN", None)
    if log is None:
        return subprocess.check_output(args, cwd=root, env=environment, stderr=subprocess.PIPE)
    with log.open("ab") as handle:
        subprocess.run(args, cwd=root, env=environment, stdout=handle, stderr=subprocess.STDOUT, check=True)
    return b""


def json_file(path: Path, value: dict) -> None:
    write_text(path, json.dumps(value, indent=2, sort_keys=True) + "\n")


def git_text(root: Path, *args: str) -> str:
    return release.git(root, *args).decode().strip()


def fetch_main(root: Path) -> str:
    auth = GIT_AUTH if os.environ.get("GH_TOKEN") else ()
    release.git(root, *auth, "fetch", "--tags", "origin", f"+{ORIGIN_MAIN}:{MAIN}")
    return release.commit_id(root, MAIN)


def checkout(root: Path, directory: Path, commit: str) -> Path:
    directory.mkdir(parents=True, exist_ok=True)
    path = Path(tempfile.mkdtemp(prefix="worktree-", dir=directory))
    release.git(root, "-c", "core.longpaths=true", "worktree", "add", "--detach", str(path), commit)
    return path


def newest_tag(root: Path, commit: str) -> str | None:
    tags = git_text(root, "tag", "--merged", commit, "--list").splitlines()
    return max((tag for tag in tags if release.VERSION.fullmatch(tag)),
               key=lambda tag: tuple(map(int, tag.split("."))), default=None)


def preceding_version(version: str) -> str:
    if not release.VERSION.fullmatch(version):
        raise ValueError("Expected a numeric patch version")
    major, minor, patch = version.split(".")
    if int(patch) == 0:
        raise ValueError("The first minor release needs its own live acceptance")
    return f"{major}.{minor}.{int(patch) - 1}"


def validate_candidate(root: Path, commit: str, baseline: str) -> dict:
    version = release.config_version(release.blob(root, commit, "Config.lua").decode())
    previous = preceding_version(version)
    release.verify_patch(root, release.tag_commit(root, previous), commit, previous, version)
    acceptance = release.baseline_acceptance(baseline, root=root, revision=commit)
    if not acceptance["ok"]:
        raise ValueError("; ".join(acceptance["errors"]))
    return {**acceptance, "version": version, "previous": previous}


def run_gate(worktree: Path, version: str, baseline: str, log: Path) -> None:
    command(worktree, "pwsh", "-NoProfile", "-File", "scripts/check-release.ps1",
            "-Version", version, "-Flavor", "forever", "-FullData", "-BaselineTag", baseline,
            "-PythonPath", sys.executable, log=log)


def review_blocked(report: dict) -> bool:
    exception = report.get("release_exception", {})
    accepted = (exception.get("ok") is True and exception.get("uncovered") == report.get("uncovered_combinations")
                and exception.get("pending_items") == len(report.get("unresolved", [])))
    return bool(report.get("audit_errors") or report.get("conflicts") or any(report.get("review_issues", {}).values())
                or report.get("unclassified_discoveries") or report.get("disappeared_item_ids")
                or ((report.get("uncovered_combinations") or report.get("unresolved")) and not accepted))


def evaluate_leveling(report: dict, worktree: Path, base: str) -> dict:
    from tools import forever_prerelease

    if "gap_rows" in report and report.get("leveling_summary"):
        version = release.config_version(release.blob(worktree, base, "Config.lua").decode())
        exception = forever_prerelease.evaluate(version, report["gap_rows"], report["unresolved"],
                                               report["leveling_summary"], previous=base, root=worktree)
        return {**report, "release_exception": exception}
    return report


def regenerate(worktree: Path, log: Path) -> None:
    command(worktree, sys.executable, "-B", "-m", "tools.forever_guide_routes", "--write", log=log)
    command(worktree, sys.executable, "-B", "-m", "tools.generate_lua", "--flavor", "forever", log=log)


def effect_review(worktree: Path, *, online: bool = False, archive: Path | None = None,
                  packages: tuple[Path, Path] | None = None) -> dict:
    from tools.forever_spell_evidence import audit

    from tools.forever_gear_effect_index import check_upstream, read_archived_check, replay_capture

    if not (worktree / release.CANONICAL / "spell_effect_review.json").is_file():
        return {}
    index = worktree / release.CANONICAL / "gear_effect_index.json"
    reviewed_index = None
    if index.is_file():
        if online:
            reviewed_index = check_upstream(load_json(index), archive=archive)
        elif archive:
            reviewed_index = read_archived_check(load_json(index), archive)
    if reviewed_index and reviewed_index["requires_export"]:
        review = {"gear_effect_index": reviewed_index}
        if archive is not None:
            capture = archive / reviewed_index["capture"]["directory"]
            database, log = capture / "export.sqlite", capture / "export.log"
            if database.is_file() and log.is_file():
                guides = load_json(worktree / "data/raw/forever-guides/recommendations.json")
                _, changes = replay_capture(capture, database, log, index, guides)
                if packages:
                    from tools.forever_effect_rankings import replay_rankings

                    changes = {**changes, "ranking_replay": replay_rankings(changes, guides, *packages)}
                review["changed_gear_effects"] = changes
            elif packages:
                raise ValueError("Package ranking replay requires the archived Forever export and log")
        return review
    return {**audit(worktree, online=online), **({"gear_effect_index": reviewed_index} if reviewed_index else {})}


def effect_review_blocked(report: dict) -> bool:
    return bool(report.get("gear_effect_index", {}).get("requires_export")
                or any(report.get(field) for field in ("new_references", "changed_associations", "changed_sources")))


def apply_snapshots(report: dict, state: Path, build: str, *, equipment_only: bool = False) -> int:
    """Promote validated receipts without creating item, route, or ranking approvals."""
    from tools import forever, forever_review_carry as carry, forever_sources as sources
    from tools.project import FOREVER_CANONICAL_DIR, FOREVER_RAW_DIR, dataset_json
    from tools.scrape_wowhead import snapshot_name

    manifest_path = FOREVER_CANONICAL_DIR / "scrape_manifest.json"
    reviews_path = FOREVER_CANONICAL_DIR / "leveling_reviews.json"
    original_manifest, reviews = load_json(manifest_path), load_json(reviews_path)
    manifest = {**original_manifest, "sources": list(original_manifest["sources"])}
    rules = dataset_json("forever", "leveling_rules")
    if build != rules["review"]["client_build"]:
        raise ValueError("Integration requires the exact reviewed Forever build")
    guide_build = dataset_json("forever", "guide_equipment")["client_build"]
    equipment = report.get("equipment", {})
    if equipment and (equipment["build"] != guide_build or equipment["fidelity_errors"]):
        raise ValueError("The equipment batch needs the current Guide build and a passing fidelity audit")
    original = forever.read_snapshots(FOREVER_RAW_DIR)
    registered = forever.registered_urls()
    current = dict(original)
    pending = []
    availability_changed = False
    for entry in report["staged_snapshots"]:
        url = entry["url"]
        address = (state / entry["file"]).resolve()
        if not address.is_relative_to(state / "snapshots"):
            raise ValueError("Staged snapshot path escaped its evidence directory")
        snapshot = load_json(address)
        guide = snapshot.get("page_type") in sources.GUIDE_EVIDENCE_TYPES
        if equipment_only and not guide:
            continue
        if guide and not equipment:
            raise ValueError("Guide evidence requires its equipment audit receipt")
        provider = sources.source_provider(url)
        if (snapshot.get("url") != url or snapshot.get("flavor") != "forever" or not provider
                or snapshot.get("provider", provider) != provider or snapshot.get("client_build") not in (None, guide_build if guide else build)
                or sources.content_digest(snapshot) != entry["digest"]):
            raise ValueError("Staged snapshot did not match its evidence receipt")
        location = FOREVER_RAW_DIR if sources.entity_key(url) else sources.PROVIDER_RAW_DIR / provider
        target = (location / snapshot_name(url)).resolve()
        path = target.relative_to(ROOT).as_posix()
        if path != entry["target"] or not release.allowed_data(path):
            raise ValueError("Staged snapshot did not match its Forever destination")
        current[url] = snapshot
        availability_changed |= not guide
        if url not in registered:
            manifest["sources"].append({"url": url, "provider": provider, "status": "pending_live_review",
                                        "data_family": "item_corpus" if snapshot.get("page_type") == "equipment_facts"
                                        else "acquisition" if guide or sources.entity_key(url) else "leveling_evidence"})
            registered.add(url)
        pending.append((target, snapshot))

    if availability_changed:
        scoped = carry.scoped_reviews(reviews, original, rules)
        updated = carry.carry_additive_catalogs(scoped, original, current)
        if updated != reviews:
            json_file(reviews_path, updated)
    if manifest != original_manifest:
        json_file(manifest_path, manifest)
    for target, snapshot in pending:
        target.parent.mkdir(parents=True, exist_ok=True)
        json_file(target, snapshot)
    return len(pending)


def prepare_evidence_patch(worktree: Path, state: Path, cache: Path, report: dict, log: Path, *, equipment_only: bool) -> dict:
    if release.git(worktree, "status", "--porcelain").strip():
        raise ValueError("An evidence patch needs a clean checkout")
    count = apply_snapshots(report, cache, report["build"], equipment_only=equipment_only)
    if not count:
        return {}
    command(worktree, sys.executable, "-B", "-m", "tools.scrape_wowhead", "import", "--flavor", "forever", log=log)
    reviewed_effects = effect_review(worktree)
    regenerate(worktree, log)
    winners = winner_gate(worktree, state, log, name="candidate-item-winners.json")
    if winners and not winners["ok"]:
        return {"status": "blocked", "reason": "Forever item winner verification failed", "candidate_winners": winners}
    command(worktree, sys.executable, "-B", "-m", "tools.scrape_wowhead", "coverage", "--flavor", "forever",
            "--family", "item_corpus", "--summary", "--strict", log=log)
    if not equipment_only:
        version = release.config_version((worktree / "Config.lua").read_text(encoding="utf-8"))
        for family in ("bis_lists", "leveling"):
            args = ["--release-version", version] if family == "leveling" else []
            command(worktree, sys.executable, "-B", "-m", "tools.scrape_wowhead", "coverage", "--flavor", "forever",
                    "--family", family, "--summary", "--strict", *args, log=log)
        command(worktree, sys.executable, "-B", "-m", "tools.scrape_wowhead", "scoring-audit", "--flavor", "forever",
                "--strict", log=log)
    patch = state / ("equipment.patch" if equipment_only else "verified.patch")
    with tempfile.TemporaryDirectory(dir=state) as directory:
        env = {**os.environ, "GIT_INDEX_FILE": str(Path(directory) / "index")}
        subprocess.run(["git", "read-tree", "HEAD"], cwd=worktree, env=env, check=True)
        subprocess.run(["git", "add", "-A", "--", "."], cwd=worktree, env=env, check=True)
        changed = subprocess.check_output(["git", "diff", "--cached", "--name-only", "-z", "HEAD"],
                                          cwd=worktree, env=env).decode().split("\0")
        if any(path and path not in release.PAYLOADS and not release.allowed_data(path) for path in changed):
            raise ValueError("The evidence patch contains changes outside approved Forever data")
        candidate = Path(directory) / patch.name
        with candidate.open("wb") as output:
            subprocess.run(["git", "diff", "--cached", "--binary", "HEAD"], cwd=worktree, env=env, stdout=output, check=True)
        candidate.replace(patch)
    return ({"equipment_patch": patch.name, "equipment_snapshots": count} if equipment_only
            else {"verified_patch": patch.name, "verified_snapshots": count}) | {
                "spell_effect_review": reviewed_effects, **({"candidate_winners": winners} if winners else {})}


def prepare_patch(worktree: Path, state: Path, report: dict, baseline: str, previous: str, today: str, log: Path) -> dict:
    from tools.forever_refresh_http import write_json

    write_json(state / "integration.json", report)
    command(worktree, sys.executable, "-B", "-m", "tools.forever_weekly", "apply",
            "--state-dir", str(state), log=log)
    command(worktree, sys.executable, "-B", "-m", "tools.scrape_wowhead", "import", "--flavor", "forever", log=log)
    reviewed_effects = effect_review(worktree)
    if effect_review_blocked(reviewed_effects):
        return {"status": "blocked", "reason": "Item effects need review", "spell_effect_review": reviewed_effects}
    regenerate(worktree, log)
    if not release.git(worktree, "diff", "--name-only", "HEAD", "--", *sorted(release.PAYLOADS)).strip():
        winners = winner_gate(worktree, state, log, name="candidate-item-winners.json")
        if winners and not winners["ok"]:
            return {"status": "blocked", "reason": "Forever item winner verification failed", "candidate_winners": winners}
        return {"status": "unchanged", "reason": "Generated player data is unchanged",
                **({"candidate_winners": winners} if winners else {})}

    version = release.patch_version(previous)
    config = worktree / "Config.lua"
    readme = worktree / "README.md"
    changelog = worktree / "CHANGELOG.md"
    write_text(config, release.with_config_version(config.read_text(encoding="utf-8"), version))
    write_text(readme, release.with_readme_version(readme.read_text(encoding="utf-8"), previous, version))
    history = changelog.read_text(encoding="utf-8")
    entry = f"## {version} - {today}\n\n- Updated WoW Forever gearing data.\n\n"
    write_text(changelog, "# Changelog\n\n" + entry + history.removeprefix("# Changelog\n\n"))
    command(worktree, sys.executable, "-B", "-m", "tools.generate_release_notes", "--version", version, log=log)
    base = release.commit_id(worktree, "HEAD")
    # This worktree was checked out detached at origin/main and is owned by this
    # run. Verify the finished commit before letting it reach the writer.
    release.git(worktree, "add", "-A", "--", ".")
    release.git(worktree, *BOT, "commit", "-m", f"Refresh Forever gear data for {version}")
    commit = release.commit_id(worktree, "HEAD")
    release.verify_patch(worktree, base, commit, previous, version)
    receipt = validate_candidate(worktree, commit, baseline)
    winners = winner_gate(worktree, state, log, name="candidate-item-winners.json", exact=True)
    if winners and not winners["ok"]:
        return {"status": "blocked", "reason": "Forever item winner verification failed", "candidate_winners": winners}
    run_gate(worktree, version, baseline, log)
    tree = git_text(worktree, "rev-parse", f"{commit}^{{tree}}")
    return {**receipt, "status": "ready", "base": base, "tree": tree,
            **({"candidate_winners": winners} if winners else {})}


def raid_claim_review(candidate, verified, raid_ids):
    """Block newly inferred Pre-Raid claims without removing approved alternate routes."""
    def key(page, claim):
        return (page["publisher"], page["profile"], str(claim["item"]), claim.get("slot"),
                tuple(claim.get("bonuses") or ()), claim.get("suffix"), claim.get("suffix_name"))
    approved = {key(page, claim) for page in verified["sources"] for claim in page.get("claims", [])
                if claim.get("phase") == "PR"}
    return [{"publisher": page["publisher"], "profile": page["profile"], "order": claim.get("order"),
             "item": claim["item"], "section": claim.get("section"), "url": page.get("url")}
            for page in candidate["sources"] for claim in page.get("claims", [])
            if claim.get("phase") == "PR" and str(claim["item"]) in raid_ids
            and key(page, claim) not in approved]


def guide_intake(worktree: Path, state: Path, log: Path, *, online: bool, today: str, icy_proof: Path | None) -> dict:
    from tools.forever_guide_sources import REVIEW, SNAPSHOT, fetch_guides
    from tools.forever_published_bis import source_errors
    from tools.forever_published_gear import normalize_sources, verify_scoring_sources

    cache = state / "cache" / "endgame-guides"
    receipts = fetch_guides(cache, online=online, root=worktree)
    candidate, errors = normalize_sources(cache, root=worktree, icy_proof=icy_proof, checked_day=today)
    verified = load_json(worktree / SNAPSHOT)
    review = load_json(worktree / REVIEW)
    approved = {(page["publisher"], page["profile"]): page for page in verified["sources"]}
    changed = []
    for page in candidate["sources"]:
        original = approved.get((page["publisher"], page["profile"]))
        stable = ("article_digest", "author", "revision", "claims", "outfits", "gap")
        fields = [field for field in stable if not original or page.get(field) != original.get(field)]
        if fields:
            changed.append({"publisher": page["publisher"], "profile": page["profile"], "fields": fields,
                            "revision": page.get("revision"), "previous": original and original.get("revision")})
    raid_ids = set()
    catalog = worktree / release.CANONICAL / "discovery.json"
    if catalog.is_file():
        raid_ids.update(k for k, row in load_json(catalog)["items"].items() if row["phase"] == "raid-1")
    for projection in (worktree / "data/raw/client/forever").glob("raid-*.json"):
        raid_ids.update(load_json(projection)["items"])
    leads = state / "leads.json"
    if leads.is_file():
        pending = load_json(leads)
        raid_ids.update(pending.get("routes", {}))
        raid_ids.update(pending.get("tier", {}))
    phase_review = raid_claim_review(candidate, verified, raid_ids)
    if phase_review:
        errors.append(f"{len(phase_review)} new Pre-Raid guide claims overlap raid leads and need phase review")
    if not errors:
        errors.extend(source_errors(candidate, review, worktree))
    stat_sources = verify_scoring_sources(worktree, cache / "stat-priorities", online=online)
    errors.extend(f"{row['profile']}: {row['error']}" for row in stat_sources if row.get("error"))
    json_file(state / "guide-candidate.json", candidate)
    coverage_error = None
    try:
        command(worktree, sys.executable, "-B", "-m", "tools.forever_published_bis",
                "--report", str(state / "guide-coverage.json"), log=log)
    except subprocess.CalledProcessError:
        coverage_error = "The pinned build failed its rendered BiS replay. See guide-coverage.json and prepare.log."
    report = {
        "source_commit": release.commit_id(worktree, "HEAD"),
        "checked_at": receipts["checked_at"], "online": online,
        "requests": {publisher: len(rows) for publisher, rows in receipts["publishers"].items()},
        "parsed": len(candidate["sources"]), "changed": changed, "errors": errors,
        "stat_sources": stat_sources, "phase_review": phase_review,
        "coverage_error": coverage_error, "icy_qualification": str(icy_proof) if icy_proof else None,
        "gaps": [{key: page[key] for key in ("profile", "publisher", "gap")} for page in candidate["sources"] if page.get("gap")],
    }
    # An origin outage can leave the browser receipt arriving after the daily
    # collector run. Reconcile its article and link proofs on this same retry.
    if icy_proof and (worktree / release.CANONICAL / "raid_guides.json").is_file():
        from tools.forever_raid_guides import audit_cycle
        from tools.forever_collector import stage
        directory = icy_proof.parent
        run = state / "raid-review" / today
        run.mkdir(parents=True, exist_ok=True)
        def browser_review():
            if load_json(icy_proof).get("checked_day") != today:
                raise ValueError("Stale browser capture")
            return audit_cycle(worktree, state, run, today, date.fromisoformat(today).weekday() == 2,
                               browser=directory)
        raid = stage(run, "raid-browser", browser_review)
        report["raid_review"] = {k: len(raid.get(k, [])) for k in ("changed", "unavailable")}
        if raid.get("failed"):
            report["raid_review"]["failed"] = True
    json_file(state / "guide-intake.json", report)
    return report


def winner_gate(worktree: Path, state: Path, log: Path, *, name: str = "item-winners.json", exact: bool = False) -> dict:
    if not (worktree / "tools/forever_item_winners.py").is_file():
        if (worktree / "data/canonical/forever/published_build_scoring.json").is_file():
            return {"ok": False, "errors": ["The candidate is missing the exact-item winner gate."]}
        # The weekly driver can also check a historical commit predating Plan 18.
        return {}
    report = state / name
    report.unlink(missing_ok=True)
    status = {"ok": True, "report": name}
    try:
        command(worktree, sys.executable, "-B", "-m", "tools.forever_item_winners", "--report", str(report),
                *(["--require-commit", "--self-test"] if exact else []), log=log)
    except subprocess.CalledProcessError:
        status["ok"] = False
    if not report.is_file():
        return {**status, "ok": False, "errors": ["The winner replay did not produce its receipt. See prepare.log."]}
    try:
        receipt = load_json(report)
    except (OSError, ValueError) as exc:
        return {**status, "ok": False, "errors": [f"The winner receipt cannot be read: {exc}"]}
    errors = list(receipt.get("errors", []))
    if exact and receipt.get("ok") and (receipt.get("source_commit") != release.commit_id(worktree, "HEAD")
            or not receipt.get("exact_commit") or not receipt.get("mutation", {}).get("caught")):
        errors.append("The winner receipt lacks the exact candidate commit or the deliberate mutation result.")
    verified = status["ok"] and receipt.get("ok", False) and not errors
    if verified and exact:
        json_file(state / "cache" / "last-verified-item-winners.json", receipt)
    return {**status, "ok": verified,
            "source_commit": receipt.get("source_commit"), "comparisons": len(receipt.get("comparisons", [])),
            "scopes": len(receipt.get("scopes", {})), "errors": errors[:12]}


def prepare(root: Path, state: Path, baseline: str, today: str, *, online: bool, comparison: str | None,
            source_commit: str | None = None, icy_proof: Path | None = None,
            effect_packages: tuple[Path, Path] | None = None) -> dict:
    log = state / "prepare.log"
    if comparison and not re.fullmatch(r"1\.60\.\d+\.\d+", comparison):
        raise ValueError("Expected a Forever comparison build such as 1.60.1.70959")
    base = release.commit_id(root, checked_sha(source_commit)) if source_commit else fetch_main(root)
    worktree = checkout(root, state, base)
    cache = state / "cache"
    if not (worktree / FOREVER_MANIFEST).is_file():
        return {"base": base, "status": "blocked", "reason": "The selected commit lacks the reviewed Forever dataset"}
    checked_effects = {}
    if not comparison:
        try:
            checked_effects = effect_review(worktree, online=online, archive=cache / "gear-effects", packages=effect_packages)
        except (OSError, KeyError, TypeError, ValueError, DatabaseError, subprocess.SubprocessError) as exc:
            return {"base": base, "status": "blocked", "reason": "The reviewed Forever spell export could not be verified",
                    "detail": str(exc)}
        if effect_review_blocked(checked_effects):
            return {"base": base, "status": "blocked", "reason": "Item effects need review", "spell_effect_review": checked_effects}
    winners = {} if comparison else winner_gate(worktree, state, log, exact=True)
    seed = {"base": base, **({"item_winners": winners} if winners else {}),
            **({"spell_effect_review": checked_effects} if checked_effects else {})}
    if winners and not winners["ok"]:
        return {**seed, "status": "blocked", "reason": "Forever item winner verification failed"}
    if not comparison:
        from tools.forever_enhancement_sources import SNAPSHOT as ENHANCEMENT_GUIDES, weekly_refresh

        if (worktree / ENHANCEMENT_GUIDES).is_file():
            try:
                enhancement_report = weekly_refresh(worktree, state, online=online)
            except (OSError, KeyError, ValueError) as exc:
                return {**seed, "status": "blocked", "reason": "Enhancement guide verification failed",
                        "detail": str(exc)[:420]}
            seed["enhancement_intake"] = enhancement_report
            if enhancement_report["changed"]:
                return {**seed, "status": "blocked", "reason": "Enhancement guide changes require review"}
    guide_report = {}
    if (worktree / "tools/forever_published_bis.py").is_file() and not comparison:
        try:
            guide_report = guide_intake(worktree, state, log, online=online, today=today, icy_proof=icy_proof)
        except (ValueError, OSError, subprocess.CalledProcessError) as exc:
            return {**seed, "status": "blocked", "reason": "Published BiS verification failed", "detail": str(exc)[:420]}
        if guide_report["coverage_error"]:
            return {**seed, "status": "blocked", "reason": "Published BiS verification failed", "guide_intake": guide_report}
        if guide_report["errors"] or guide_report["changed"]:
            return {**seed, "status": "blocked", "reason": "Publisher intake requires review", "guide_intake": guide_report}
    report_dir = cache / "compare" / comparison if comparison else cache
    args = ["refresh-availability", "--flavor", "forever", "--state-dir", str(cache)]
    if online:
        args.append("--online")
    if comparison:
        args.extend(("--compare-build", comparison))
    try:
        command(worktree, sys.executable, "-B", "-m", "tools.scrape_wowhead", *args, log=log)
        report = load_json(report_dir / "report.json")
        summary = {**seed, "build": report["build"], "attempts": report["http_attempts"],
                   "new_snapshots": report["new_snapshot_count"], "uncovered": report["uncovered_combinations"],
                   "stage_seconds": report.get("stage_seconds", {}), "state_path": str(report_dir)}
    except (KeyError, OSError, ValueError, subprocess.CalledProcessError) as exc:
        return {**seed, "status": "blocked", "reason": "Forever availability refresh failed", "detail": str(exc)[:420]}
    if guide_report:
        summary["guide_intake"] = guide_report
    if comparison:
        return {**summary, "status": "comparison", "comparison": report["build_comparison"]["status"]}
    report = evaluate_leveling(report, worktree, base)
    summary["release_exception"] = report.get("release_exception")
    if review_blocked(report):
        equipment_patch = {}
        if report.get("equipment") and not report["equipment"]["fidelity_errors"]:
            # Use the checkout's paths even if this prepare call came from a
            # different clone. Never update the source checkout.
            try:
                output = command(worktree, sys.executable, "-B", "-m", "tools.forever_weekly", "apply",
                                 "--equipment-only", "--write-patch", str(state), "--state-dir", str(report_dir))
                equipment_patch = json.loads(output)
                if equipment_patch.get("status") == "blocked":
                    return {**summary, **equipment_patch}
            except (ValueError, subprocess.CalledProcessError) as exc:
                equipment_patch = {"equipment_error": str(exc)[:420]}
        return {**summary, "status": "blocked", "reason": "Evidence, approvals, or coverage need review",
                **equipment_patch,
                "review_groups": [{"fact": row["missing_fact"], "item_ids": row["item_ids"][:5]}
                                  for row in report.get("review_groups", [])[:5]]}
    if not report["staged_snapshots"]:
        return {**summary, "status": "unchanged", "reason": "No changed evidence"}
    previous = newest_tag(root, base)
    unmerged_source = source_commit and git_text(root, "rev-parse", "--verify", MAIN) != base
    if unmerged_source or not (baseline and previous and release.baseline_acceptance(baseline, root=root, revision=base)["ok"]):
        output = command(worktree, sys.executable, "-B", "-m", "tools.forever_weekly", "apply",
                         "--write-patch", str(state), "--state-dir", str(report_dir))
        return {**summary, "status": "review", "reason": "Verified evidence for the first live-tested release",
                **json.loads(output)}
    if release.config_version(release.blob(root, base, "Config.lua").decode()) != previous:
        return {**summary, "status": "blocked", "reason": "Main contains an unpublished release candidate"}
    try:
        return {**summary, **prepare_patch(worktree, cache, report, baseline, previous, today, log)}
    except (ValueError, subprocess.CalledProcessError) as exc:
        return {**summary, "status": "blocked", "reason": f"Production checks need review. See {log.name}.",
                "detail": str(exc)[:420]}


def gh_json(root: Path, *args: str):
    return json.loads(command(root, "gh", *args))


def published(root: Path, tag: str) -> dict | None:
    result = subprocess.run(["gh", "release", "view", tag, "--json", "tagName,isDraft,isPrerelease,body"],
                            cwd=root, capture_output=True, check=False)
    if result.returncode == 0:
        return json.loads(result.stdout)
    if b"release not found" in result.stderr.lower() or b"http 404" in result.stderr.lower():
        return None
    raise subprocess.CalledProcessError(result.returncode, result.args, stderr=result.stderr)


def regular_release(info: dict | None) -> bool:
    return bool(info and not info["isDraft"] and not info.get("isPrerelease"))


def author_login(login: str) -> str:
    # gh pr list reports GitHub App authors as app/slug. REST uses slug[bot].
    return login[4:] + "[bot]" if login.startswith("app/") else login


def transfer_candidate(root: Path, state: Path, *, restore: bool) -> None:
    receipt = load_json(state / "weekly.json")
    if receipt["status"] != "ready":
        raise ValueError("A checked data candidate is required for transfer")
    sha, base = checked_sha(receipt["commit"]), checked_sha(receipt["base"])
    bundle = str(state / "candidate.bundle")
    if restore:
        release.git(root, "fetch", bundle, BUNDLE_REF)
        if release.commit_id(root, "FETCH_HEAD") != sha:
            raise ValueError("The bundle does not contain the checked commit")
    if git_text(root, "rev-parse", sha + "^") != base or git_text(root, "rev-parse", sha + "^{tree}") != receipt["tree"]:
        raise ValueError("The candidate differs from its verification receipt")
    if not restore:
        release.git(root, "update-ref", BUNDLE_REF, sha)
        release.git(root, "bundle", "create", bundle, BUNDLE_REF, "^" + base)


def submit(root: Path, state: Path, baseline: str, today: str, author: str, *,
           reprepare=True, enabled=None) -> dict:
    receipt_path = state / "weekly.json"
    result = load_json(receipt_path)
    if result["status"] != "ready":
        return result
    main = fetch_main(root)
    if main != result["base"]:
        if not reprepare:
            raise ValueError("Main advanced before submission")
        # Reuse collected responses. A changed main must never acquire another
        # worktree's files or continue under the old release receipt.
        result = prepare(root, state, baseline, today, online=False, comparison=None)
        json_file(receipt_path, result)
        main = fetch_main(root)
        if result["status"] != "ready" or main != result["base"]:
            return {**result, "status": "blocked", "reason": "Main advanced during data integration"}
    commit = checked_sha(result["commit"])
    version, previous = result["version"], result["previous"]
    release.verify_patch(root, main, commit, previous, version)
    validate_candidate(root, commit, baseline)
    last = published(root, previous)
    live = published(root, baseline)
    if not regular_release(last) or not regular_release(live) or newest_tag(root, main) != previous:
        raise ValueError("The preceding release must be published and current")
    tree = git_text(root, "rev-parse", f"{commit}^{{tree}}")
    branch = DATA_BRANCH + version + "-" + tree[:12]
    if not author:
        raise ValueError("The weekly PR needs the authenticated workspace account")
    pulls = gh_json(root, "pr", "list", "--base", "main", "--state", "open", "--limit", "100",
                    "--json", "number,url,headRefOid,headRefName,author,isCrossRepository")
    existing = [row for row in pulls if row["headRefName"] == branch and not row["isCrossRepository"]]
    if existing:
        pr = existing[0]
        if author_login(pr["author"]["login"]) != author:
            raise ValueError("The existing release PR belongs to another author")
        remote = checked_sha(pr["headRefOid"])
        release.git(root, *GIT_AUTH, "fetch", "origin", f"refs/heads/{branch}")
        if (git_text(root, "rev-parse", f"{remote}^{{tree}}") != tree
                or git_text(root, "rev-parse", f"{remote}^") != main):
            raise ValueError("An existing data branch does not match the verified candidate")
        commit = remote
    else:
        remote_ref = f"refs/heads/{branch}"
        if git_text(root, *GIT_AUTH, "ls-remote", "--heads", "origin", remote_ref):
            release.git(root, *GIT_AUTH, "fetch", "origin", remote_ref)
            remote = release.commit_id(root, "FETCH_HEAD")
            if git_text(root, "rev-parse", f"{remote}^{{tree}}") != tree or git_text(root, "rev-parse", f"{remote}^") != main:
                raise ValueError("The existing data branch differs from the verified patch")
            commit = remote
        else:
            if enabled is not None and not enabled():
                return {"status": "disabled"}
            release.git(root, *GIT_AUTH, "push", "origin", f"{commit}:{remote_ref}")
        body = state / "pr.md"
        write_text(body, f"Scripted Forever data refresh for {version}.\n\nVerified from {main} against live-tested {baseline}.\n")
        if enabled is not None and not enabled():
            return {"status": "disabled"}
        command(root, "gh", "pr", "create", "--base", "main", "--head", branch, "--title",
                f"Refresh Forever gear data for {version}", "--body-file", str(body))
        pr = gh_json(root, "pr", "view", branch, "--json", "number,url,headRefOid")
    if pr["headRefOid"] != commit:
        raise ValueError("The PR head changed after verification")
    for row in pulls if reprepare else ():
        if (row["number"] != pr["number"] and not row["isCrossRepository"]
                and author_login(row["author"]["login"]) == author and row["headRefName"].startswith(DATA_BRANCH + version + "-")):
            command(root, "gh", "pr", "close", str(row["number"]))
    submitted = {**result, "status": "submitted", "commit": commit, "pr": pr["url"], "number": pr["number"]}
    if not reprepare:
        json_file(receipt_path, submitted)
    if enabled is not None and not enabled():
        return {"status": "disabled"}
    if not reprepare:
        # The collector journals the head before checking the matching public
        # workflow. Its resume path owns the single auto-merge request.
        return submitted
    command(root, "gh", "pr", "merge", str(pr["number"]), "--auto", "--squash", "--match-head-commit", commit)
    return submitted


def checked_sha(value: str) -> str:
    if not SHA.fullmatch(value):
        raise ValueError("Expected an exact Git commit SHA")
    return value


def associated_pr(root: Path, repository: str, commit: str, author: str, number: int | None) -> dict | None:
    if not re.fullmatch(r"[\w.-]+/[\w.-]+", repository) or not author:
        raise ValueError("The repository and authenticated workspace account are required")
    pulls = ([gh_json(root, "api", f"repos/{repository}/pulls/{number}")] if number
             else gh_json(root, "api", f"repos/{repository}/commits/{commit}/pulls"))
    for pull in pulls:
        if (pull.get("merged_at") and pull.get("merge_commit_sha") == commit
                and pull["base"]["ref"] == "main" and pull["head"]["ref"].startswith(DATA_BRANCH)
                and (pull["head"].get("repo") or {}).get("full_name") == repository
                and pull["user"]["login"] == author):
            return pull
    return None


def verify_merge(root: Path, state: Path, commit: str, baseline: str, repository: str, author: str,
                 number: int | None = None) -> dict:
    commit = checked_sha(commit)
    main = fetch_main(root)
    if not release.is_ancestor(root, commit, main):
        raise ValueError("The publishing commit must be on origin/main")
    pull = associated_pr(root, repository, commit, author, number)
    if not pull:
        return {"status": "ignored", "commit": commit}
    result = validate_candidate(root, commit, baseline)
    if newest_tag(root, main) not in {result["previous"], result["version"]}:
        raise ValueError("A different release superseded this patch")
    worktree = checkout(root, state, commit)
    run_gate(worktree, result["version"], baseline, state / "publish.log")
    return {**result, "status": "verified", "pr": pull["number"]}


def publish(root: Path, state: Path, baseline: str, *, expected=None, enabled=None, tag_ready=None) -> dict:
    receipt = load_json(state / "publish.json")
    if expected is not None and receipt != expected:
        raise ValueError("Publication journal disagrees with the verified merge")
    if receipt["status"] != "verified":
        raise ValueError("Publishing requires a clean-commit full verification receipt")
    sha = checked_sha(receipt["commit"])
    main = fetch_main(root)
    result = validate_candidate(root, sha, baseline)
    version, previous = result["version"], result["previous"]
    if (not release.is_ancestor(root, sha, main) or receipt != {**result, "status": "verified", "pr": receipt["pr"]}
            or newest_tag(root, main) not in {previous, version}):
        raise ValueError("The release receipt no longer matches main and its tag history")
    last = published(root, previous)
    live = published(root, baseline)
    if not regular_release(last) or not regular_release(live):
        raise ValueError("The preceding release must be published")
    ref = f"refs/tags/{version}"
    if git_text(root, *GIT_AUTH, "ls-remote", "--tags", "origin", ref):
        if release.tag_commit(root, version) != sha:
            raise ValueError("The release tag names a different commit")
    else:
        # Push an exact commit with a normal, non-forced tag update. A competing
        # tag cannot be replaced, even if it arrives after the remote check.
        try:
            local = release.tag_commit(root, version)
        except subprocess.CalledProcessError:
            if enabled is not None and not enabled():
                return {"status": "disabled"}
            release.git(root, *BOT, "tag", "-a", version, sha, "-m", f"Big BiS List {version}")
        else:
            if local != sha:
                raise ValueError("A local release tag names a different commit")
        if enabled is not None and not enabled():
            return {"status": "disabled"}
        release.git(root, *GIT_AUTH, "push", "origin", f"{ref}:{ref}")
    if tag_ready is not None and not tag_ready(sha, version):
        # Keep the verified journal while the public tag workflow is running.
        return receipt
    notes = release.blob(root, sha, "RELEASE_NOTES.md").decode()
    existing = published(root, version)
    if existing is None:
        note_path = state / "release-notes.md"
        write_text(note_path, notes)
        if enabled is not None and not enabled():
            return {"status": "disabled"}
        command(root, "gh", "release", "create", version, "--verify-tag", "--title", version,
                "--notes-file", str(note_path))
        existing = published(root, version)
    if not regular_release(existing) or existing["tagName"] != version or existing["body"].strip() != notes.strip():
        raise ValueError("GitHub release must be regular and match the verified tag and notes")
    return {**receipt, "status": "published"}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("prepare", "apply", "bundle", "restore", "submit", "eligible", "verify-merge", "publish"))
    parser.add_argument("--state-dir", type=Path)
    parser.add_argument("--baseline-tag", default="")
    parser.add_argument("--compare-build")
    parser.add_argument("--source-commit", help="Exact Forever source commit for collection")
    parser.add_argument("--icy-qualification", type=Path, help="Current public-browser article and hyperlink qualification")
    parser.add_argument("--effect-packages", nargs=2, type=Path, metavar=("BEFORE", "AFTER"),
                        help="Replay changed Forever rankings with two staged addon packages during prepare")
    parser.add_argument("--online", action="store_true")
    parser.add_argument("--equipment-only", action="store_true", help="Apply verified Guide evidence independently of leveling approvals.")
    parser.add_argument("--write-patch", type=Path, help=argparse.SUPPRESS)
    parser.add_argument("--date", type=date.fromisoformat)
    parser.add_argument("--commit", default="HEAD")
    parser.add_argument("--repository", default=os.environ.get("GITHUB_REPOSITORY", "codecrete-ross/BigBisList"))
    parser.add_argument("--pr-number", type=int)
    args = parser.parse_args(argv)
    try:
        if args.action == "eligible":
            print(json.dumps(validate_candidate(ROOT, release.commit_id(ROOT, args.commit), args.baseline_tag)))
            return 0
        if not args.state_dir:
            raise ValueError("--state-dir is required")
        state = args.state_dir.resolve()
        state.mkdir(parents=True, exist_ok=True)
        today = (args.date or date.today()).isoformat()
        if args.action in ("bundle", "restore"):
            transfer_candidate(ROOT, state, restore=args.action == "restore")
            return 0
        if args.action == "apply":
            report = load_json(state / ("report.json" if args.write_patch or args.equipment_only else "integration.json"))
            if not args.equipment_only:
                report = evaluate_leveling(report, ROOT, release.commit_id(ROOT, "HEAD"))
            if report.get("build_comparison") or (not args.equipment_only and review_blocked(report)):
                raise ValueError("Only complete reviewed-build batches can be integrated")
            if args.write_patch:
                out = args.write_patch.resolve()
                result = prepare_evidence_patch(ROOT, out, state, report, out / "prepare.log", equipment_only=args.equipment_only)
                print(json.dumps(result, sort_keys=True))
            else:
                print(json.dumps({"applied": apply_snapshots(report, state, report["build"], equipment_only=args.equipment_only)}))
            return 0
        if args.action in {"submit", "verify-merge"}:
            author = command(ROOT, "gh", "api", "user", "--jq", ".login").decode().strip()
        if args.action == "prepare":
            source_commit = args.source_commit
            if source_commit is None and not args.baseline_tag:
                try:
                    source_commit = release.commit_id(ROOT, FOREVER_SOURCE)
                except (ValueError, subprocess.CalledProcessError):
                    pass
            packages = args.effect_packages
            result = prepare(ROOT, state, args.baseline_tag, today, online=args.online, comparison=args.compare_build,
                             source_commit=source_commit, icy_proof=args.icy_qualification and args.icy_qualification.resolve(),
                             effect_packages=(packages[0].resolve(), packages[1].resolve()) if packages else None)
        elif args.action == "submit":
            result = submit(ROOT, state, args.baseline_tag, today, author)
        elif args.action == "verify-merge":
            result = verify_merge(ROOT, state, args.commit, args.baseline_tag, args.repository, author,
                                  args.pr_number)
            json_file(state / "publish.json", result)
        else:
            result = publish(ROOT, state, args.baseline_tag)
            json_file(state / "released.json", result)
        if args.action == "prepare":
            json_file(state / "weekly.json", result)
        elif args.action == "submit":
            json_file(state / "submitted.json", result)
        print(json.dumps(result, indent=2, sort_keys=True))
        if args.action == "prepare" and result.get("reason") in {
            "Forever item winner verification failed", "Publisher intake requires review", "Published BiS verification failed",
            "Forever availability refresh failed", "The reviewed Forever spell export could not be verified",
        }:
            return 1
        return 0
    except (OSError, ValueError, KeyError, TypeError, subprocess.CalledProcessError) as exc:
        print(f"Forever weekly release: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
