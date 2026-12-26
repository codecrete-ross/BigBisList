"""Reconcile remaining leveling evidence without accepting or rewriting the reviewed baseline."""
import argparse
from collections import Counter, defaultdict
from contextlib import closing
import json
from pathlib import Path
import sqlite3

from tools import forever_prerelease as gate, forever_release as release
from tools.forever_armor import recommended_armor
from tools.forever_availability import ARMOR_TYPES
from tools.project import ROOT, load_json


def observations(folder, source):
    if source != load_json(folder / "index.json")["source"]:
        raise ValueError("Client export does not match the compatibility evidence")
    db = (folder / "export.sqlite").resolve(strict=True)
    with closing(sqlite3.connect(db.as_uri() + "?mode=ro&immutable=1", uri=True)) as connection:
        return {key: tuple(values) for key, *values in connection.execute(
            """SELECT Item.ID, Display_lang, Item.InventoryType, RequiredLevel, AllowableClass, ItemSparse.InventoryType,
                      Item.ClassID, Item.SubclassID
               FROM Item LEFT JOIN ItemSparse USING (ID)""")}


def classify(candidate, pending, observation, reviewed):
    if not observation or observation[2] is None:
        return "no_current_requirement"
    name, slot, level, _, sparse = observation[:5]
    if sparse != slot or slot not in (1, 3):
        return "slot_review"
    if pending["affected"]["slots"] != [{1: "Head", 3: "Shoulder"}[slot]]:
        return "slot_review"
    if pending.get("name") and (pending["name"].casefold().replace("’", "'") !=
                                (name or "").casefold().replace("’", "'")):
        return "identity_review"
    prior = {o["required_level"] for o in candidate["observations"]
             if o.get("client_build") in (reviewed, None) and isinstance(o.get("required_level"), int)
             and o["required_level"] >= 0}
    if prior - {level}:
        return "requirement_review"
    if level > max(pending["affected"]["levels"]):
        return "above_affected_levels"
    return "no_positive_minimum" if level <= 0 else "needs_access_or_equipment_review"


def armor_scopes(reopened):
    """Count actual affected cells per item, without crossing races, levels or roles."""
    scopes = defaultdict(Counter)
    for (kind, spec, _, _, slot, level, _), identifiers in reopened.items():
        armor = recommended_armor(kind, spec, level, slot) or "any"
        for key in identifiers:
            scopes[key][armor] += 1
    return scopes


def armor_assessment(scope, fact, observations, reviewed, assessment):
    """Recommendation policy alone cannot grant an item, settle a gap or restrict equipment."""
    if not scope:
        return "no_reopened_scope"
    if not fact or assessment in {"slot_review", "identity_review", "no_current_requirement"}:
        return "unverified_armor"
    item_class, subclass = fact[5:]
    if item_class != 4 or subclass not in (1, 2, 3, 4):
        return "unverified_armor"
    armor = ARMOR_TYPES[subclass]
    prior = {row["armor_type"] for row in observations if row.get("armor_type")
             and row.get("kind") in {"item", "client_metadata", "client_hotfix"}
             and row.get("client_build") in (None, reviewed)}
    if prior - {armor}:
        return "armor_conflict"
    if not set(scope) & {armor, "any"}:
        return "outside_recommended_armor"
    return "matches_some_scopes" if set(scope) - {armor, "any"} else "matches_all_scopes"


def missing_inventory_leads(reopened, complete, guide, routes, facts, races):
    """Route leads for missing inventory coverage. Never infer an empty slot or promote a recommendation."""
    from tools.forever_availability import CLASS_BITS
    from tools.forever_leveling import route_allows, valid_eligibility

    inventory_types = {"Waist": 6, "Legs": 7, "Feet": 8, "Wrist": 9, "Hands": 10}
    gaps = [cell for cell, items in reopened.items()
            if not items and cell[4] in inventory_types and cell[5] not in complete.get(cell[4], [])]
    options = defaultdict(list)
    for route in routes["routes"]:
        source = route["source"]
        if (source.get("confidence") == "reviewed" and source.get("available_from_phase", "PR") == "PR"
                and source.get("available_until_phase") != "PR" and valid_eligibility(source)):
            for number in route["items"]:
                options[number].append(source)
    candidates = defaultdict(list)
    for fields in guide["items"]:
        item = dict(zip(guide["fields"], fields))
        key, slot = item["id"], item["slot"]
        observed = facts.get(key)
        if not observed or slot not in inventory_types or key not in options:
            continue
        name, inventory, level, classes, sparse, kind, subclass = observed
        if (inventory == sparse == inventory_types[slot] and kind == 4 and ARMOR_TYPES.get(subclass)
                and ARMOR_TYPES[subclass] == item.get("armor_type") and name == item["name"]
                and level == item["level"] and type(level) is int and level >= 1 and type(classes) is int):
            candidates[slot].append((item, classes))
    counts, missing, cells = Counter(), Counter(), []
    for cell in sorted(gaps):
        kind, spec, race_id, faction, slot, level, _ = cell
        leads = set()
        for item, mask in candidates[slot]:
            if (kind not in CLASS_BITS or race_id not in races or item["level"] > level
                    or (mask != -1 and (mask <= 0 or not mask & (1 << CLASS_BITS[kind])))
                    or (item.get("classes") and kind not in item["classes"])
                    or (item.get("race_ids") and race_id not in item["race_ids"])
                    or recommended_armor(kind, spec, level, slot) != item["armor_type"]):
                continue
            if any(route_allows(route, faction, races[race_id], kind, level) for route in options[item["id"]]):
                leads.add(item["id"])
        if not leads:
            missing[slot] += 1
        counts.update(leads)
        cells.append({"scope": cell, "leads": sorted(leads)})
    return dict(cells=len(gaps), cells_with_leads=len(gaps)-sum(missing.values()),
                lead_cells_by_item=counts, without_leads=missing, review=cells)


def reconcile(first, second, pin):
    doc = load_json(ROOT / release.CANONICAL / "leveling_candidate_audit.json")
    source = load_json(pin)["inputs"]["client_export"]
    if (first / "export.sqlite").samefile(second / "export.sqlite"):
        raise ValueError("Supply two independent exports")
    one, two = (observations(folder, source) for folder in (first, second))
    if one != two:
        raise ValueError("Client equipment requirements differ")
    audit = load_json(ROOT / release.CANONICAL / "leveling_audit.json")["rows"]
    gaps = gate.cells(gate.gap_rows(audit))
    baseline = gate.recorded(ROOT, gate.REVIEWED)
    pending = gate.reasons(doc["candidate_reviews"])
    changed = gate.compare((gaps, pending), baseline)
    ids = set(changed["new_or_changed_candidates"])
    candidates = {r["item_id"]: r for r in doc["candidates"]}
    reopened = {k: items for k, items in gaps.items() if k not in baseline[0] or not items <= baseline[0][k]}
    scopes = armor_scopes(reopened)
    leads = missing_inventory_leads(reopened, doc["complete_levels"],
        load_json(ROOT / release.CANONICAL / "guide_equipment.json"),
        load_json(ROOT / release.CANONICAL / "guide_routes.json"), one, {row["race_id"]: row["race"] for row in audit})
    prior_doc = json.loads(release.blob(ROOT, gate.REVIEWED, release.CANONICAL + "leveling_candidate_audit.json"))
    prior = {r["item_id"]: r for r in prior_doc["candidate_reviews"]}
    rows = []
    for entry in doc["candidate_reviews"]:
        key = entry["item_id"]
        if key not in pending:
            continue
        fact = one.get(key)
        candidate = candidates[key]
        assessment = classify(candidate, entry, fact, doc["client_build"])
        scope = scopes.get(key, {})
        armor = armor_assessment(scope, fact, candidate["observations"], doc["client_build"], assessment)
        before = prior.get(key, {})
        rows.append(dict(item=key, changed=key in ids, status=entry["status"], assessment=assessment,
                         previous=before.get("status", "not_in_inventory"),
                         same_candidate=before.get("candidate_digest") == candidate["candidate_digest"],
                         recommended_armor_cells=scope, armor_assessment=armor,
                         affected=entry["affected"], required_level=fact[2] if fact else None,
                         missing=entry["missing_fact"], retry=entry["next_evidence_trigger"]))
    above = {r["item"] for r in rows if r["assessment"] == "above_affected_levels"}
    return dict(baseline=gate.REVIEWED, policy_build=doc["client_build"], observed_build=source["build"],
                highest_push=source["highest_push"], locked_rows=sum(v["rows"] for v in source["locked_rows"]),
                uncovered=len(gaps), reopened=len(reopened), pending=len(rows), changed=len(ids),
                changed_assessments=Counter(r["assessment"] for r in rows if r["changed"]),
                changed_previous_status=Counter(r["previous"] for r in rows if r["changed"]),
                changed_same_candidate=sum(r["same_candidate"] for r in rows if r["changed"]),
                changed_armor_assessments=Counter(r["armor_assessment"] for r in rows if r["changed"]),
                reopened_by_slot=Counter(k[4] for k in reopened),
                reopened_without_candidates=Counter(k[4] for k, items in reopened.items() if not items),
                reopened_with_other_unresolved_items=sum(bool(items-above) for items in reopened.values()),
                missing_inventory_leads=leads, items=rows)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("first", "second", "pin"):
        parser.add_argument(name, type=Path)
    print(json.dumps(reconcile(**vars(parser.parse_args())), sort_keys=True, indent=2))
