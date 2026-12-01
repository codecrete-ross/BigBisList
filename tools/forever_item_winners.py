"""Replay exact-item winner expectations through the packaged Forever addon."""
from __future__ import annotations

import argparse
import csv
from hashlib import sha256
from math import isfinite
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

from tools.forever_guide_sources import PUBLISHED_GUIDE, SNAPSHOT
from tools.forever_published_bis import link_stats
from tools.forever_refresh_http import write_json
from tools.forever_scoring_checks import find_lua51
from tools.forever_stats import published_build_review, weight_review
from tools.project import ROOT, dataset_json, load_json, lua_value, write_text


FIXTURES = "tests/fixtures/forever_item_winners.json"
QUALIFICATIONS = "tests/fixtures/forever_item_winner_qualifications.json"
REPLAY = "tests/replay_forever_item_winners.lua"
TOC = "BigBiSList_Camelot.toc"
TOLERANCE = 0.000001
REVIEWED_BANDS = {("leveling", 1, 9), ("leveling", 10, 19), ("leveling", 20, 39),
                  ("leveling", 40, 59), ("pre_raid", 60, 60)}
MECHANICS = {"exact-copy-tie", "cross-spell-hit-cap", "necropile-set-threshold", "necropile-owned-setup",
             "enchanted-two-hand-reversal", "separate-owned-baselines", "bag-build-badge", "owned-rotation-baselines",
             "survival-agility-ap", "personal-outside-guide"}


def package_inputs(root: Path) -> list[str]:
    entries = (line.strip().replace("\\", "/") for line in (root / TOC).read_text(encoding="utf-8-sig").splitlines())
    return [TOC, *(entry for entry in entries if entry and not entry.startswith("#"))]


def file_digest(path: Path) -> str:
    digest = sha256()
    with path.open("rb") as source:
        for line in source:
            digest.update(line[:-2] + b"\n" if line.endswith(b"\r\n") else line)
    return digest.hexdigest()


def scope_label(profile: str, levels: list[int], purpose: str, build: str, mode: str | None = None) -> str:
    low, high = levels
    tier = f"{mode}/" if mode not in (None, "leveling", "pre_raid") else ""
    return f"{profile}/{tier}{low}-{high}/{purpose}/{build}"


def coverage(cases: dict, qualifications: list[dict], authored: dict, arithmetic: dict) -> tuple[dict, list[str]]:
    required, errors = {}, []
    for name, audit in arithmetic["profiles"].items():
        profile = authored.get(name)
        bands = [(row["mode"], *row["levels"]) for row in audit["contexts"]]
        if not REVIEWED_BANDS <= set(bands) or len(bands) != len(set(bands)):
            errors.append(f"{name}: the five starting bands must each be enrolled once")
        for row in audit["contexts"]:
            if not row["purpose_policies"].keys() - {"reference"}:
                errors.append(f"{name}/{row['levels']}: no supported purpose is enrolled")
            for purpose in row["purpose_policies"].keys() - {"reference"}:
                builds = profile["builds"] if profile and (profile["mode"], profile["purpose"]) == (row["mode"], purpose) else [{"id": "reference"}]
                for build in builds:
                    label = scope_label(name, row["levels"], purpose, build["id"], row["mode"])
                    required[label] = {"profile": name, "levels": row["levels"], "purpose": purpose,
                                       "build": build["id"], "mode": row["mode"]}
    training = {(case["profile"], frozenset(case["items"])) for case in cases["guide_cases"] if not case.get("holdout")}
    identifiers = set()
    for case in cases["guide_cases"]:
        if case["id"] in identifiers or case.get("holdout") and (case["profile"], frozenset(case["items"])) in training:
            errors.append(f"{case['id']}: duplicate case or holdout reused for calibration")
        identifiers.add(case["id"])
        for build in case["expected"]:
            profile = authored[case["profile"]]
            label = scope_label(case["profile"], case.get("levels", [60, 60]), profile["purpose"], build, profile["mode"])
            if label not in required:
                errors.append(f"{case['id']}: unexpected winner scope {label}")
                continue
            required[label].setdefault("winner_cases", []).append(case["id"])
            if case.get("holdout"):
                required[label].setdefault("holdouts", []).append(case["id"])
    for case in qualifications:
        for purpose in case["purposes"]:
            label = scope_label(case["profile"], case["levels"], purpose, "reference", case.get("mode"))
            if label not in required or "qualification_case" in required[label] or "winner_cases" in required[label]:
                errors.append(f"{case['id']}: unexpected or duplicate qualification scope {label}")
                continue
            required[label]["qualification_case"] = case["id"]
            required[label]["gap"] = cases["qualified_evidence"][purpose]
    for row in cases["no_mixed_pairs"]:
        label = scope_label(row["profile"], row["levels"], row["purpose"], "reference", row.get("mode"))
        if label not in required or required[label].get("gap") or required[label].get("winner_cases") or not row["reason"]:
            errors.append(f"{label}: invalid mixed-stat evidence gap")
            continue
        required[label]["gap"] = row["reason"]
        required[label]["no_mixed_pair"] = True
    for label, scope in sorted(required.items()):
        if scope["build"] != "reference" and not (scope.get("winner_cases") and scope.get("holdouts")):
            errors.append(f"{label}: missing independent mixed-stat winner or holdout")
        elif scope["build"] == "reference" and not (scope.get("winner_cases") or scope.get("qualification_case") or scope.get("no_mixed_pair")):
            errors.append(f"{label}: missing a winner case or exact qualification replay")
    return required, errors


def guide_evidence(cases: list[dict], authored: dict, inventory: dict) -> list[str]:
    sources = {source["profile"]: source for source in inventory["sources"] if source["publisher"] == PUBLISHED_GUIDE}
    errors = []
    for case in cases:
        profile = case["profile"]
        review, source = authored[profile], sources[profile]
        outfits = {tab: outfit for outfit in source["outfits"] for tab in outfit["tabs"]}
        if (review["revision"], review["article_digest"], review["author"]) != (
                source["revision"], source["article_digest"], source["author"]):
            errors.append(f"{profile}: published build weights need review for {source['url']} ({source['revision']})")
        claims = {(claim["item"], claim["grade"]) for claim in source["claims"]
                  if claim.get("section") == case["section"] and claim["slot"] == case["slot"] and claim["kind"] == "ranked"}
        grades = {(int(item), grade) for item, grade in case["expected_grades"].items()}
        if len(set(case["items"])) != 2 or {item for item, _ in grades} != set(case["items"]) or not grades <= claims or not case.get("evidence"):
            errors.append(f"{profile}/{case['id']}: exact guide evidence is missing")
        if set(case["expected"]) != {build["id"] for build in review["builds"]} or not set(case["expected"].values()) <= set(case["items"]):
            errors.append(f"{profile}/{case['id']}: missing a build winner")
        for build in review["builds"]:
            if outfits.get(build["outfit"], {}).get("trees") != build["talents"]:
                errors.append(f"{profile}/{build['id']}: guide talents changed")
    return errors


def matched_outfits(inventory: dict, authored: dict, modifiers: dict) -> dict:
    """Turn independently decoded planner slots into exact links for the replay."""
    results = {}
    for page in inventory["sources"]:
        name = page["profile"]
        if page["publisher"] != PUBLISHED_GUIDE or name not in authored:
            continue
        outfits = {tab: outfit for outfit in page["outfits"] for tab in outfit["tabs"]}
        results[name] = builds = {}
        for build in authored[name]["builds"]:
            outfit = outfits[build["outfit"]]
            if outfit["level"] != 60 or outfit["race"] != "orc" or outfit["trees"] != build["talents"]:
                raise ValueError(f"{name}/{build['id']}: the matched replay needs review for the changed outfit")
            gear = {}
            for item in outfit["items"]:
                if any(item.get(key) for key in ("bonuses", "gems", "suffix", "upgrade", "reforge")) or len(item["enchants"]) > 1:
                    raise ValueError(f"{name}/{build['id']}: unreviewed exact outfit modifier on item {item['item']}")
                modifier = modifiers[str(item["enchants"][0])] if item["enchants"] else None
                gear[item["position"]] = f"item:{item['item']}" + (f":{modifier}" if modifier else "")
            builds[build["id"]] = gear
    return results


def reviewed_sources(inventory: dict) -> dict:
    """Point each scoring profile and evidence gap at its reviewed conditions."""
    advice = dataset_json("forever", "stat_advice_review")["profiles"]
    results = {}
    for page in inventory["sources"]:
        if page["publisher"] != PUBLISHED_GUIDE:
            continue
        name = page["profile"]
        profile = advice[name]
        sources = profile["pre_raid_source"]
        benchmarks = profile["pre_raid_benchmarks"]
        results[name] = {
            "gear_guide": {field: page[field] for field in ("url", "author", "revision", "article_digest")},
            "priority_guides": profile["priority"], "leveling_guides": profile["leveling_priority"],
            "available_solo_levels": sorted(level for levels in profile["leveling_checkpoints"].values() for level in levels),
            "pre_raid_source": sources,
            "benchmarks": [{key: row[key] for key in ("variant", "race", "talents", "rotation", "gear", "duration_seconds",
                                                       "metric", "cap_state", "ep_anchor") if key in row}
                           for row in benchmarks],
        }
    return results


def parse_replay(path: Path, fixture: dict, qualifications: list[dict], outfits: dict, *, mutation: bool = False) -> tuple[list[dict], list[str]]:
    wrong_winners, errors, observations, verified = [], [], [], set()
    guides = {case["id"]: case for case in fixture["guide_cases"]}
    qualified = {case["id"]: case for case in qualifications}
    for tag, identifier, build, baseline, candidate, value, verdict, stage, details in csv.reader(
            path.read_text(encoding="utf-8").splitlines(), delimiter="\t"):
        if tag == "error":
            errors.append(f"{identifier}/{stage}: {details}")
            continue
        if tag == "gap":
            verified.add((tag, identifier))
            if verdict != "provisional":
                errors.append(f"{identifier}: missing-pair scope issues confident advice")
            continue
        delta = float(value)
        if not isfinite(delta):
            errors.append(f"{identifier}/{build}/{stage}: score is not finite")
            continue
        outcome = "upgrade" if delta > TOLERANCE else "downgrade" if delta < -TOLERANCE else "tie"
        row = {"id": identifier, "build": build, "baseline": baseline, "candidate": candidate,
               "delta": delta, "actual": outcome, "visible": verdict, "stage": stage, "details": details}
        key = tag, identifier, build, stage, baseline, candidate
        if key in verified:
            errors.append(f"{identifier}/{build}/{stage}: duplicate replay")
        verified.add(key)
        if tag in {"guide", "guide-outfit"}:
            case = guides[identifier]
            row["profile"] = case["profile"]
            row["guide_evidence"] = case["evidence"]
            row["expected_item"] = case["expected"][build]
            row["expected"] = "upgrade" if row["expected_item"] == link_stats(candidate)[0] else "downgrade"
            row["loadout"] = "published outfit" if tag == "guide-outfit" else "isolated swap"
            if row["expected"] != outcome:
                wrong_winners.append(f"{case['profile']}/{build}/{identifier}/{stage}: {baseline} -> {candidate}, "
                                     f"expected {row['expected']}, got {outcome} ({delta:+.4f}; {verdict})")
            elif verdict.lower() not in {row["expected"], "possible " + row["expected"]}:
                errors.append(f"{case['profile']}/{build}/{identifier}/{stage}: visible verdict is {verdict}")
        elif tag == "qualification":
            row["profile"] = qualified[identifier]["profile"]
            row["expected"] = "qualified"
            if verdict != "qualified":
                errors.append(f"{row['profile']}/{build}/{identifier}: uncovered tradeoff rendered {verdict}")
        elif tag != "mechanic":
            errors.append(f"{identifier}: unknown replay record {tag}")
        observations.append(row)
    for case in guides.values():
        if mutation and case["id"] != "demonology-crafts":
            continue
        for build in case["expected"]:
            for stage in ("cold", "cached"):
                for old, new in (case["items"], reversed(case["items"])):
                    if ("guide", case["id"], build, stage, f"item:{old}", f"item:{new}") not in verified:
                        errors.append(f"{case['profile']}/{build}/{case['id']}/{stage}: missing {old} -> {new}")
                    if not mutation:
                        source = outfits[case["profile"]][build][case["position"]].split(":", 2)
                        suffix = ":" + source[2] if len(source) > 2 else ""
                        if ("guide-outfit", case["id"], build, stage, f"item:{old}{suffix}", f"item:{new}{suffix}") not in verified:
                            errors.append(f"{case['profile']}/{build}/{case['id']}/{stage}: missing outfit swap {old} -> {new}")
    if not mutation:
        missing = MECHANICS - {identifier for tag, identifier, *_ in verified if tag == "mechanic"}
        errors.extend(f"Missing packaged check: {name}" for name in sorted(missing))
        for case in qualified.values():
            for purpose in case["purposes"]:
                checked = ("qualification", case["id"], purpose, "cold", *case["items"])
                if checked not in verified:
                    errors.append(f"{case['profile']}/{purpose}/{case['id']}: missing qualification replay")
        for row in fixture["no_mixed_pairs"]:
            key = scope_label(row["profile"], row["levels"], row["purpose"], "reference", row.get("mode"))
            if ("gap", key) not in verified:
                errors.append(f"{key}: missing the provisional model check")
    return observations, wrong_winners + errors


def replay(root: Path, lua: str, fixture: dict, qualifications: list[dict], outfits: dict, *,
           mutation: bool = False, require_packed_guide: bool = False) -> tuple[list[dict], list[str]]:
    with TemporaryDirectory(dir=root / "build") as directory:
        stage = Path(directory)
        inputs, output = stage / "cases.lua", stage / "outcomes.tsv"
        write_text(inputs, "return " + lua_value({"guide_cases": fixture["guide_cases"], "qualifications": qualifications,
                                                  "no_mixed_pairs": fixture["no_mixed_pairs"],
                                                  "outfits": outfits,
                                                  "require_packed_guide": require_packed_guide,
                                                  "client_build": fixture["client_build"]}) + "\n")
        run = subprocess.run([lua, REPLAY, str(inputs), str(output), "broken-shadow" if mutation else "normal"],
                             cwd=root, encoding="utf-8", capture_output=True, timeout=180)
        if run.returncode or not output.is_file():
            return [], [f"Packaged replay failed: {run.stderr or run.stdout}"]
        return parse_replay(output, fixture, qualifications, outfits, mutation=mutation)


def audit(root: Path, lua: str, *, self_test: bool = False, require_commit: bool = False) -> dict:
    fixture, qualifications = load_json(root / FIXTURES), load_json(root / QUALIFICATIONS)
    changes = published_build_review()["profiles"]
    paths = [*package_inputs(root), FIXTURES, QUALIFICATIONS, REPLAY, "tests/lua_ui_harness.lua",
             "data/canonical/forever/published_build_scoring.json", "data/canonical/forever/stat_weight_review.json",
             "data/canonical/forever/stat_arithmetic_review.json", "data/canonical/forever/stat_advice_review.json",
             "data/canonical/forever/reviewed_builds.json", SNAPSHOT.as_posix(), "tools/forever_item_winners.py"]
    commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip()
    exact = not subprocess.run(["git", "diff", "--quiet", "HEAD", "--"], cwd=root).returncode
    registered = subprocess.check_output(["git", "ls-files", "--", *paths], cwd=root, text=True).splitlines()
    exact = exact and set(paths) <= set(registered)
    arithmetic = dataset_json("forever", "stat_arithmetic_review")
    required, errors = coverage(fixture, qualifications, changes, arithmetic)
    inventory = load_json(root / SNAPSHOT)
    roster = {page["profile"] for page in inventory["sources"] if page["publisher"] == PUBLISHED_GUIDE}
    if arithmetic["profiles"].keys() != roster:
        errors.append("The enrolled scoring roster differs from the published profile roster")
    errors.extend(guide_evidence(fixture["guide_cases"], changes, inventory))
    if require_commit and not exact:
        errors.append("The Forever package or winner inputs differ from the candidate commit")
    reference_client = load_json(root / "data/canonical/forever/reviewed_builds.json")["target_client"]
    replay_client = dataset_json("forever", "stat_advice_review")["client_build"]
    if fixture["client_build"] != replay_client.rsplit(".", 1)[1] or replay_client != published_build_review()["client_build"]:
        errors.append("The winner fixture and the reviewed builds target different client builds")
    observed = []
    outfits = {}
    if not errors:
        outfits = matched_outfits(inventory, changes, fixture["planner_enchants"]["spell_to_modifier"])
        observed, errors = replay(root, lua, fixture, qualifications, outfits, require_packed_guide=require_commit)
    weights = {name: {build["id"]: build["points"] for build in profile["builds"]}
               for name, profile in changes.items()}
    references = weight_review()["profiles"]
    survival = references["Hunter/Survival"]["weights"]
    old_weights = {name: {stat: references[name]["weights"].get(stat, 0) for stat in profile["builds"][0]["points"]}
                   for name, profile in changes.items()}
    result = {"ok": not errors, "source_commit": commit, "exact_commit": exact, "client_build": fixture["client_build"],
              "scoring_reference_client": reference_client,
              "files": {name: file_digest(root / name) for name in paths},
              "scopes": required, "weights": weights, "prior_reference_weights": old_weights,
              "survival_agility": {"old_melee_ap_coefficient": survival["attack_power"],
                                   "melee_ap_coefficient": round(survival["attack_power"] - survival["ranged_attack_power"], 6),
                                   "ranged_ap_coefficient": survival["ranged_attack_power"]},
              "build_sources": {name: {field: profile[field] for field in ("author", "revision", "gear_evidence", "article_digest",
                                                                          "priority_evidence", "priority_revision", "priority_digest",
                                                                          "talent_evidence", "target", "cap", "units", "builds")}
                                for name, profile in changes.items()},
              "roster_sources": reviewed_sources(inventory),
              "matched_outfits": outfits, "outfit_modifiers": fixture["planner_enchants"],
              "comparisons": observed, "errors": errors}
    if self_test and result["ok"]:
        _, failures = replay(root, lua, fixture, qualifications, outfits, mutation=True, require_packed_guide=require_commit)
        caught = [failure for failure in failures if "shadow-bolt/demonology-crafts/" in failure and "expected" in failure]
        result["mutation"] = {"caught": bool(caught), "errors": failures}
        if not caught:
            errors.append("The winner gate accepted the intentionally broken Shadow Bolt scale")
            result["ok"] = False
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--lua")
    parser.add_argument("--report", type=Path)
    parser.add_argument("--require-commit", action="store_true")
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    (ROOT / "build").mkdir(exist_ok=True)
    try:
        lua = find_lua51(args.lua)
        if not lua:
            raise ValueError("Lua 5.1 is required for the Forever item winners")
        report = audit(ROOT, lua, self_test=args.self_test, require_commit=args.require_commit)
    except (ValueError, OSError, KeyError, TypeError, subprocess.SubprocessError) as exc:
        report = {"ok": False, "errors": [str(exc)]}
    if args.report:
        write_json(args.report, report)
    for error in report["errors"][:24]:
        print(error)
    print(f"Forever item winners {'passed' if report['ok'] else 'failed'}: "
          f"{len(report.get('comparisons', []))} comparisons across {len(report.get('scopes', {}))} scopes")
    return int(not report["ok"])


if __name__ == "__main__":
    raise SystemExit(main())
