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
        elif current:
            reason = "provisional path"
        else:
            reason = "no corroborated grant"
        rows[key] = dict(disposition=reason, prior=prior, current=current, claims=claims)
    summary = dict(claims=sum(map(len, occurrences.values())), identities=len(rows),
                   publishers_by_spec=sum(map(len, snapshot["profiles"].values())),
                   gaps=len(gaps), issues=len(issues), outfits=outfits, partial=partial,
                   earlier=len(occurrences.keys() & guides["routes"].keys()),
                   manual=len(occurrences.keys() & reviewed.keys() & guides["routes"].keys()),
                   current=sum(any(r["verified"] for r in row["current"]) for row in rows.values()),
                   dispositions=dict(Counter(row["disposition"] for row in rows.values())))
    return dict(summary=summary, identities=rows, gaps=gaps, issues=issues,
                outside_rankings={k: v for k, v in reviewed.items() if k not in rows})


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
