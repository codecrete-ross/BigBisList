"""Recompute exact affected Forever placements from two staged addon packages."""

from __future__ import annotations

from hashlib import sha256
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

from tools.forever_item_winners import file_digest, package_inputs
from tools.forever_published_gear import item_link
from tools.forever_scoring_checks import find_lua51
from tools.project import ROOT, lua_value


def affected_cases(change: dict, guides: dict) -> list[dict]:
    items = set(change["affected_items"])
    cases = set()
    for source in guides["sources"]:
        if source["publisher"] != "Wowhead":
            continue
        for claim in source["claims"]:
            if not claim.get("item") or not claim.get("phase") or not claim.get("slot"):
                continue
            if str(claim["item"]) not in items:
                continue
            _, link = item_link(claim["item"], claim.get("bonuses", []), claim.get("suffix"))
            # Prepared Guides rank gear at level 60. Leveling claims can name a
            # level explicitly; a range is replayed at each covered level.
            phase = claim["phase"]
            levels = (range(claim.get("level_min") or 1, (claim.get("level_max") or 59) + 1)
                      if phase == "LEVELING" else [60])
            for level in levels:
                cases.add((source["profile"], phase, level, claim["slot"], claim["item"], link))
    fields = ("profile", "phase", "level", "slot", "item", "link")
    return [{"id": number, **dict(zip(fields, values))} for number, values in enumerate(sorted(cases), 1)]


def replay_placements(runtime: Path, cases: list[dict], lua: str | None = None) -> tuple[str, dict]:
    executable = find_lua51(lua)
    if not executable:
        raise ValueError("Lua 5.1 is required to replay affected Forever rankings")
    fingerprints = {name: file_digest(runtime / name) for name in package_inputs(runtime)}
    digest = sha256("".join(f"{key}\0{value}\n" for key, value in sorted(fingerprints.items())).encode()).hexdigest()
    with TemporaryDirectory(prefix="forever-effect-rankings-") as temporary:
        fixture = Path(temporary) / "affected.lua"
        fixture.write_text("return " + lua_value(cases), encoding="utf-8")
        result = subprocess.run([executable, str(ROOT / "tools/replay_forever_effect_rankings.lua"),
                                 str(runtime), str(fixture)], check=True, capture_output=True, encoding="utf-8", timeout=300)
    fieldnames = ("status", "rank", "score", "effect_points", "confidence")
    rows = {}
    for line in result.stdout.splitlines():
        identity, *values = line.split("\t")
        if identity in rows or len(values) != len(fieldnames):
            raise ValueError("Invalid or duplicate Forever ranking result")
        rows[identity] = dict(zip(fieldnames, values))
    if {int(key.split("/")[0]) for key in rows} != {case["id"] for case in cases}:
        raise ValueError("The staged package did not reproduce every affected ranking case")
    return digest, rows


def published_comparisons(open_items: set[str], guides: dict, runtime: Path, lua: str | None = None) -> dict:
    """Compare each unresolved placement with another exact authored pick in its scope."""
    items = {str(claim["item"]) for source in guides["sources"] if source["publisher"] == "Wowhead"
             for claim in source["claims"] if claim.get("item")}
    cases = affected_cases({"affected_items": items}, guides)
    package, placements = replay_placements(runtime, cases, lua)
    by_id = {case["id"]: case for case in cases}
    groups = {}
    for identity, result in placements.items():
        number, persona = identity.split("/", 1)
        item = by_id[int(number)]
        scope = (item["profile"], item["phase"], item["level"], item["slot"], persona)
        groups.setdefault(scope, []).append((item, result))
    comparisons, without = [], []
    for scope, ranked in sorted(groups.items()):
        legal = [(item, result, float(result["score"])) for item, result in ranked
                 if result["status"] == "ranked" and result["score"] and result["rank"]]
        for item, result in ranked:
            if str(item["item"]) not in open_items:
                continue
            candidate = {"item": item["item"], "link": item["link"], "scope": scope, "status": result["status"]}
            alternatives = [(other, value, score) for other, value, score in legal if other["link"] != item["link"]]
            if result["status"] != "ranked" or not (result["score"] and result["rank"] and alternatives):
                without.append(candidate)
                continue
            baseline = float(result["score"])
            other, value, score = min(alternatives, key=lambda entry: (abs(entry[2] - baseline), entry[0]["link"]))
            comparisons.append({**candidate, "alternative": other["item"], "alternative_link": other["link"],
                                "signed_gap_to_alternative": round(score - baseline, 6),
                                "rank": int(result["rank"]), "alternative_rank": int(value["rank"]),
                                "conditional": bool(result["confidence"]), "alternative_conditional": bool(value["confidence"])})
    paired = {str(row["item"]) for row in comparisons}
    return {"package": package, "metric": "Packaged single-slot reference points for exact authored variants",
            "comparison_count": len(comparisons), "without_scored_alternative_count": len(without),
            "items_without_a_scored_authored_comparison": sorted(open_items - paired, key=int),
            "comparisons": comparisons, "without_scored_alternative": without}


def replay_rankings(change: dict, guides: dict, before: Path, after: Path, lua: str | None = None) -> dict:
    cases = affected_cases(change, guides)
    enchant_spells = set(change.get("affected_enchant_references", []))
    outfit_checks = [{"profile": source["profile"], "publisher": source["publisher"], "outfit": outfit["url"]}
                    for source in guides["sources"] for outfit in source["outfits"]
                    if any(enchant_spells.intersection(map(str, row.get("enchants", []))) for row in outfit["items"])]
    if not cases:
        return {"status": "no affected Wowhead placements", "attempted_cases": 0, "placements": [],
                "outfits_needing_enchant_review": outfit_checks}
    baseline, old_rows = replay_placements(before, cases, lua)
    candidate, new_rows = replay_placements(after, cases, lua)
    rows = [{"scope": key, "before": old_rows.get(key), "after": new_rows.get(key)}
            for key in sorted(old_rows.keys() | new_rows.keys())]
    return {"status": "replayed", "baseline_package": baseline, "candidate_package": candidate, "attempted_cases": len(cases),
            "cases": cases, "placements": rows, "changed": sum(row["before"] != row["after"] for row in rows),
            "outfits_needing_enchant_review": outfit_checks}
