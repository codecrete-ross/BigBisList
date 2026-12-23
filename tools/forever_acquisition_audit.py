"""Trace each Tier 1 claim to evidence independently of character eligibility or scoring."""
from collections import Counter, defaultdict
import json

from tools.forever_discovery import CATALOG, search_index
from tools.forever_guide_sources import CANONICAL, SNAPSHOT
from tools.forever_raid_guides import compile_guides, corroborate_drops, read_snapshot, reviewed_acquisitions
from tools.forever_raid_progression import compile_progression
from tools.project import ROOT, load_json


def audit():
    snapshot = read_snapshot()
    guides = compile_guides(snapshot)
    catalog = load_json(ROOT / CATALOG)
    tier = compile_progression(catalog, load_json(ROOT / CANONICAL / "raid_progression.json"))
    records = search_index(catalog)
    corroborate_drops(snapshot, catalog, tier, records)
    reviewed = reviewed_acquisitions(guides)
    from tools.forever_acquisition import build
    assessment = build(ROOT, snapshot, catalog, tier, guides, records)
    occurrences, issues, gaps = defaultdict(list), [], []
    outfits = partial = 0
    for profile, pages in snapshot["profiles"].items():
        for publisher, page in pages.items():
            source = dict(profile=profile, publisher=publisher, url=page["url"])
            if page.get("gap"):
                gaps.append(dict(source, reason=page["gap"]))
            for issue in page["issues"]:
                issues.append(dict(source, issue=issue))
            for i, row in enumerate(page["claims"], 1):
                occurrences[row["identity"]].append(dict(source, index=i, slot=row["slot"], link=row["link"],
                                                         grade=row["grade"], reported=row.get("route")))
            for outfit in guides["profiles"][profile][publisher]["outfits"]:
                outfits += 1
                partial += int(outfit["partial"])
    if occurrences.keys() != guides["items"].keys():
        raise ValueError("Claim inventory differs from the compiled set")
    rows = {}
    for key, claims in sorted(occurrences.items()):
        prior = guides["routes"].get(key, [])
        current = tier["routes"].get(key, [])
        confirmed = [path for path in prior + current if path["verified"]]
        if key.split(":")[0] in tier["quarantine"]:
            reason = "quarantined identity"
        elif key in tier["tokens"]:
            reason = "token requires a separate reward"
        elif guides["items"][key][4]:
            reason = "publisher identity only"
        elif confirmed:
            reason = "verified grant"
        elif key in assessment["holds"]:
            reason = "disputed fact"
        elif key in tier["sourceFacts"]:
            reason = "partial source"
        elif current:
            reason = "provisional path"
        else:
            reason = "no explicit grant"
        rows[key] = dict(disposition=reason, prior=prior, current=current, claims=claims)
    summary = dict(claims=sum(map(len, occurrences.values())), identities=len(rows),
                   publishers_by_spec=sum(map(len, snapshot["profiles"].values())),
                   gaps=len(gaps), issues=len(issues), outfits=outfits, partial=partial,
                   earlier=sum(any(path.get("source") for path in row["prior"]) for row in rows.values()),
                   manual=len(occurrences.keys() & reviewed.keys() & guides["routes"].keys()),
                   current=sum(any(r["verified"] for r in row["current"]) for row in rows.values()),
                   dispositions=dict(Counter(row["disposition"] for row in rows.values())))
    return dict(summary=summary, identities=rows, gaps=gaps, issues=issues, assessment=assessment, scopes=scope_breakdown(assessment),
                outside_rankings={k: v for k, v in reviewed.items() if k not in rows})


def scope_breakdown(assessment):
    """Count exact keys. Scopes overlap. Existing access routes stay distinct from assertion detail."""
    from tools.forever_acquisition import grant, missing
    from tools.forever_published_gear import item_link
    from collections import defaultdict
    scopes, prior = defaultdict(set), set()
    for filename in ("items", "leveling_items"):
        for item in load_json(ROOT / CANONICAL / (filename+".json"))["items"]:
            if any(s.get("confidence") == "reviewed" and s.get("type") != "unknown" for s in item["sources"]):
                prior.add(str(item["id"]))
    for filename in ("guide_routes", "guide_source_reviews"):
        for row in load_json(ROOT / CANONICAL / (filename+".json"))["routes"]:
            if row["source"].get("confidence") == "reviewed":
                prior.update(map(str,row.get("items",row.get("item_ids",[]))))
    for row in load_json(ROOT / CANONICAL / "leveling_recommendations.json")["leveling_recommendations"]:
        scopes["leveling"].add(str(row["item_id"]))
    for page in load_json(ROOT / SNAPSHOT)["sources"]:
        for row in page["claims"]:
            if row.get("item") and not (row.get("suffix_name") and not row.get("suffix")):
                scopes["pre_raid"].add(item_link(row["item"],row.get("bonuses",[]),row.get("suffix"))[0])
    enhancements = load_json(ROOT / CANONICAL / "enhancements.json")
    scopes["materials"].update(enhancements["materials"])
    scopes["consumables"].update(enhancements["consumables"])
    for key,row in enhancements["consumables"].items():
        if row.get("sources") or row.get("recipes"):
            prior.add(key)
        for recipe in row.get("recipes",[]):
            scopes["recipes"].update(map(str,recipe.get("formula_items",[])))
    for row in enhancements["enchants"].values():
        scopes["enchant_formulas"].update(map(str,row.get("formula_items",[])))
        for recipe in row.get("sources",[]):
            if recipe.get("routes") and recipe.get("item_id"):
                prior.add(str(recipe["item_id"]))
    scopes["tokens"].update(load_json(ROOT / CANONICAL / "raid_progression.json")["tokens"])
    scopes["collector_drops"].update(load_json(ROOT / CATALOG).get("assertions",{}))
    result = {}
    for scope,keys in scopes.items():
        before = keys & prior
        confirmed = {k for k in keys if any(grant(f) for f in assessment["facts"].get(k,[]))}
        partial = {k for k in keys if assessment["facts"].get(k)} - confirmed
        incomplete = {k for k in confirmed if all(missing(f) for f in assessment["facts"][k] if grant(f))}
        result[scope] = dict(identities=len(keys),prior_catalog_routes=len(before),
            wowhead_grants=len(confirmed), grants_missing_details=len(incomplete), partial_only=len(partial),
            combined_catalog_routes=len(before|confirmed), conflicts=sorted(keys & assessment["holds"].keys()),
            missing=sorted(keys - (before | confirmed | partial)))
    return result


def inventory():
    """Enumerate other catalogs without transferring trust between phases."""
    sources = load_json(ROOT / SNAPSHOT)["sources"]
    enhancements = load_json(ROOT / CANONICAL / "enhancements.json")
    leveling = load_json(ROOT / CANONICAL / "leveling_recommendations.json")["leveling_recommendations"]
    candidates = load_json(ROOT / CANONICAL / "leveling_candidate_audit.json")["candidate_reviews"]
    return dict(pre_raid=[dict(publisher=p["publisher"], profile=p["profile"], claims=len(p["claims"]),
                               outfits=len(p["outfits"]), gap=p.get("gap")) for p in sources],
                leveling=dict(rows=len(leveling), items=len({r["item_id"] for r in leveling}),
                              decisions=dict(Counter(r["status"] for r in candidates))),
                enhancements={k: len(enhancements[k]) for k in (
                    "profiles", "consumables", "enchants", "unresolved_claims", "unresolved_routes", "publisher_gaps")})


if __name__ == "__main__":
    print(json.dumps(dict(audit(), inventory=inventory()), sort_keys=True, indent=2))
