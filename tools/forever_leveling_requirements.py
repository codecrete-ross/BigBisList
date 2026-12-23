"""Reconcile remaining leveling evidence without accepting or rewriting the reviewed baseline."""
import argparse
from collections import Counter
from contextlib import closing
import json
from pathlib import Path
import sqlite3

from tools import forever_prerelease as gate, forever_release as release
from tools.project import ROOT, load_json


def observations(folder, source):
    if source != load_json(folder / "index.json")["source"]:
        raise ValueError("Client export does not match the compatibility evidence")
    db = (folder / "export.sqlite").resolve(strict=True)
    with closing(sqlite3.connect(db.as_uri() + "?mode=ro&immutable=1", uri=True)) as connection:
        return {key: (name, slot, level, classes, sparse) for key, name, slot, level, classes, sparse in connection.execute(
            """SELECT Item.ID, Display_lang, Item.InventoryType, RequiredLevel, AllowableClass, ItemSparse.InventoryType
               FROM Item LEFT JOIN ItemSparse USING (ID)""")}


def classify(candidate, pending, observation, reviewed):
    if not observation or observation[2] is None:
        return "no_current_requirement"
    name, slot, level, _, sparse = observation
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


def reconcile(first, second, pin):
    doc = load_json(ROOT / release.CANONICAL / "leveling_candidate_audit.json")
    source = load_json(pin)["inputs"]["client_export"]
    if (first / "export.sqlite").samefile(second / "export.sqlite"):
        raise ValueError("Supply two independent exports")
    one, two = (observations(folder, source) for folder in (first, second))
    if one != two:
        raise ValueError("Client equipment requirements differ")
    gaps = gate.cells(gate.gap_rows(load_json(ROOT / release.CANONICAL / "leveling_audit.json")["rows"]))
    baseline = gate.recorded(ROOT, gate.REVIEWED)
    pending = gate.reasons(doc["candidate_reviews"])
    changed = gate.compare((gaps, pending), baseline)
    ids = set(changed["new_or_changed_candidates"])
    candidates = {r["item_id"]: r for r in doc["candidates"]}
    rows = []
    for entry in doc["candidate_reviews"]:
        key = entry["item_id"]
        if key not in pending:
            continue
        fact = one.get(key)
        rows.append(dict(item=key, changed=key in ids, status=entry["status"],
                         assessment=classify(candidates[key], entry, fact, doc["client_build"]),
                         affected=entry["affected"], required_level=fact[2] if fact else None,
                         missing=entry["missing_fact"], retry=entry["next_evidence_trigger"]))
    above = {r["item"] for r in rows if r["assessment"] == "above_affected_levels"}
    reopened = {k: items for k, items in gaps.items() if k not in baseline[0] or not items <= baseline[0][k]}
    return dict(baseline=gate.REVIEWED, policy_build=doc["client_build"], observed_build=source["build"],
                highest_push=source["highest_push"], locked_rows=sum(v["rows"] for v in source["locked_rows"]),
                uncovered=len(gaps), reopened=len(reopened), pending=len(rows), changed=len(ids),
                changed_assessments=Counter(r["assessment"] for r in rows if r["changed"]),
                reopened_by_slot=Counter(k[4] for k in reopened),
                reopened_without_candidates=Counter(k[4] for k, items in reopened.items() if not items),
                reopened_with_other_unresolved_items=sum(bool(items-above) for items in reopened.values()),
                items=rows)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("first", "second", "pin"):
        parser.add_argument(name, type=Path)
    print(json.dumps(reconcile(**vars(parser.parse_args())), sort_keys=True, indent=2))
