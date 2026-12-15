"""Build a review-only raid projection from a hotfix-verified Forever export."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import sqlite3

from tools.forever_discovery import CATALOG, save
from tools.forever_gear_effect_index import export_database, verify_capture
from tools.project import ROOT, load_json


def project(capture, database, log, catalog):
    source = load_json(capture / "source.json")
    verify_capture(capture, source)
    if source["build"] != load_json(ROOT / "docs/internal/forever-api-builds.json")["live"]["build"]:
        raise ValueError("Expected the current Forever pin")
    index = export_database(database, source, log.read_text(encoding="utf8"))
    if index["source"]["locked_rows"]:
        raise ValueError("Incomplete client export")
    result = {"source": source, "phase": "raid-1", "items": {}, "unresolved": []}
    with sqlite3.connect(database.resolve().as_uri() + "?mode=ro", uri=True) as db:
        db.row_factory = sqlite3.Row
        for number, item in sorted(catalog["items"].items()):
            if item["phase"] != "raid-1" or not number.isdecimal():
                continue
            row = db.execute("SELECT * FROM ItemSparse WHERE ID=?", (int(number),)).fetchone()
            if not row or row["Display_lang"] != item["name"]:
                result["unresolved"].append(number)
                continue
            # These are client declarations. No inferred boss, availability,
            # recommendation, or conversion of stat budgets into final stats.
            facts = {"name": row["Display_lang"], "item_level": row["ItemLevel"],
                     "required_level": row["RequiredLevel"], "inventory_type": row["InventoryType"]}
            for column, key in (("StartQuestID", "starts_quest"), ("ItemSet", "set_id"),
                                ("MinFactionID", "faction_id"), ("MinReputation", "standing"),
                                ("RequiredSkill", "skill"), ("RequiredSkillRank", "skill_rank")):
                if row[column]:
                    facts[key] = row[column]
            result["items"][number] = facts
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--capture", type=Path, required=True)
    parser.add_argument("--catalog", type=Path, default=ROOT / CATALOG)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    path = args.capture
    evidence = project(path, path / "export.sqlite", path / "export.log", load_json(args.catalog))
    if evidence["unresolved"] or not evidence["items"]:
        raise ValueError("Resolve client identity differences before replacing the reviewed projection")
    save(args.output, evidence)
    print(json.dumps({"matched": len(evidence["items"]), "push": evidence["source"]["highest_push"]}))


if __name__ == "__main__":
    main()
