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
                      Item.ClassID, Item.SubclassID, AllowableRace, RequiredSkill, RequiredSkillRank,
                      RequiredAbility, RequiredHoliday, RequiredPVPMedal, RequiredPVPRank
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
    item_class, subclass = fact[5:7]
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


ARMOR_SLOTS = {"Head": 1, "Shoulder": 3, "Waist": 6, "Legs": 7, "Feet": 8, "Wrist": 9, "Hands": 10}


def race_mask(value):
    """ItemSparse stores two signed 32-bit words, low first."""
    try:
        words = json.loads(value)
    except (TypeError, ValueError):
        return None
    if (not isinstance(words, list) or len(words) != 2
            or any(type(x) is not int or not -(1 << 31) <= x < (1 << 31) for x in words)):
        return None
    return (words[0] & 0xffffffff) | ((words[1] & 0xffffffff) << 32)


def missing_inventory_leads(reopened, complete, guide, routes, facts, races):
    gaps = {cell: items for cell, items in reopened.items()
            if not items and cell[4] in ARMOR_SLOTS and cell[5] not in complete.get(cell[4], [])}
    return armor_route_leads(gaps, guide, routes, facts, races)


def armor_route_leads(gaps, guide, routes, facts, races):
    """Surface exact Guide routes for review. Never approve, exclude or extrapolate from another scope."""
    from tools.forever_availability import CLASS_BITS
    from tools.forever_leveling import route_allows, valid_eligibility

    options = defaultdict(list)
    for index, route in enumerate(routes["routes"]):
        source = route["source"]
        if (source.get("confidence") == "reviewed" and source.get("available_from_phase", "PR") == "PR"
                and source.get("available_until_phase") != "PR" and valid_eligibility(source)):
            for number in route["items"]:
                options[number].append(index)
    candidates = defaultdict(list)
    for fields in guide["items"]:
        item = dict(zip(guide["fields"], fields))
        key, slot = item["id"], item["slot"]
        observed = facts.get(key)
        if not observed or slot not in ARMOR_SLOTS or key not in options:
            continue
        name, inventory, level, classes, sparse, kind, subclass, race_words, *gates = observed
        # A profession, spell, holiday or PvP gate needs its own access evidence.
        if any(type(requirement) is not int or requirement != 0 for requirement in gates):
            continue
        mask = race_mask(race_words)
        if (inventory == sparse == ARMOR_SLOTS[slot] and kind == 4 and subclass in (1, 2, 3, 4)
                and ARMOR_TYPES[subclass] == item.get("armor_type") and name == item["name"]
                and level == item["level"] and type(level) is int and level >= 1 and type(classes) is int
                and mask and len(gates) == 6):
            candidates[slot].append((item, classes, mask))
    counts, missing, cells, sources, equipment = Counter(), Counter(), [], {}, {}
    for cell, pending in sorted(gaps.items()):
        kind, spec, race_id, faction, slot, level, _ = cell
        leads = {}
        race_bit = {95: 32, 96: 33}.get(race_id, race_id - 1)
        for item, mask, allowed_races in candidates[slot]:
            number = item["id"]
            if ((pending and number not in pending) or kind not in CLASS_BITS or race_id not in races
                    or item["level"] > level or not 0 <= race_bit < 64 or not allowed_races & (1 << race_bit)
                    or (mask != -1 and (mask <= 0 or not mask & (1 << CLASS_BITS[kind])))
                    or (item.get("classes") and kind not in item["classes"])
                    or (item.get("race_ids") and race_id not in item["race_ids"])
                    or recommended_armor(kind, spec, level, slot) != item["armor_type"]):
                continue
            for index in options[number]:
                source = routes["routes"][index]["source"]
                if route_allows(source, faction, races[race_id], kind, level):
                    equipment[number] = {key: item[key] for key in ("name", "level", "slot", "armor_type")}
                    sources[index] = source
                    leads.setdefault(number, []).append(index)
        if not leads:
            missing[slot] += 1
        counts.update(leads.keys())
        cells.append({"scope": cell, "leads": sorted(leads), "route_indexes": leads})
    return dict(cells=len(gaps), cells_with_leads=len(gaps)-sum(missing.values()),
                lead_cells_by_item=counts, without_leads=missing, review=cells, equipment=equipment, sources=sources)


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
    guide = load_json(ROOT / release.CANONICAL / "guide_equipment.json")
    routes = load_json(ROOT / release.CANONICAL / "guide_routes.json")
    races = {row["race_id"]: row["race"] for row in audit}
    leads = missing_inventory_leads(reopened, doc["complete_levels"], guide, routes, one, races)
    unresolved = {cell: items for cell, items in reopened.items() if items and cell[4] in ARMOR_SLOTS}
    candidate_leads = armor_route_leads(unresolved, guide, routes, one, races)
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
                guide_build=guide["client_build"], missing_inventory_leads=leads,
                reopened_candidate_leads=candidate_leads, items=rows)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("first", "second", "pin"):
        parser.add_argument(name, type=Path)
    print(json.dumps(reconcile(**vars(parser.parse_args())), sort_keys=True, indent=2))
