"""Account for each declaration, published effect line, set threshold and enchant."""

from __future__ import annotations

import argparse
from collections import Counter, defaultdict
from hashlib import sha256
import json
from pathlib import Path
import re

from tools.forever_gear_effect_index import INDEX, enchant_roots, spell_dependencies
from tools.forever_item_effects import catalog_coverage
from tools.forever_mechanics import flat_enchants, normalized_set_bonuses
from tools.forever_reviewed_gear_effects import ledger
from tools.forever_scoring import read_model
from tools.generate_lua import build_data
from tools.project import ROOT, load_json, write_text


TRIGGERS = {0: "on use", 1: "on equip", 2: "on hit"}
SPELL_EFFECTS = {2: "direct damage", 10: "direct healing", 30: "resource gain", 53: "permanent enchant",
                 54: "temporary enchant", 64: "triggered spell", 77: "scripted effect"}
AURAS = {4: "scripted aura", 13: "spell damage", 24: "periodic resource gain", 29: "flat stat",
         42: "triggered spell", 69: "damage absorb", 135: "healing bonus"}
PROC_AURAS = {42, 43, 231}
OBSERVED = "bounded estimate"
VERIFIED = "verified value"
MISSING = "missing evidence"
SITUATIONAL = "situational"
DECLARED = "client declaration awaiting review"
BUILD_EVIDENCE = re.compile(r"(?m)^- Game build:.*$")


def spell_clauses(index: dict, roots: set[int], verified_rows: set[int] | frozenset = frozenset()) -> list[dict]:
    clauses = []
    for spell in sorted(spell_dependencies(index, roots)):
        record = index["spells"].get(str(spell))
        if not record or not record.get("effects"):
            clauses.append({"spell": spell, "family": "linked spell", "status": MISSING,
                            "requirement": "Resolve the spell's outcome from a Forever source"})
            continue
        for row in record["effects"]:
            effect, aura = row["Effect"], row["EffectAura"]
            family = SPELL_EFFECTS.get(effect, AURAS.get(aura, f"effect {effect}, aura {aura}"))
            clauses.append({"spell": spell, "effect_row": row["ID"], "family": family,
                            "status": VERIFIED if row["ID"] in verified_rows else DECLARED,
                            "declared_amount": row["EffectBasePointsF"], "child": row["EffectTriggerSpell"] or None})
        for table in ("aura_restrictions", "targets", "classes", "equipment"):
            clauses.extend({"spell": spell, "record": row["ID"], "family": table, "status": DECLARED}
                           for row in record.get(table, []))
    return clauses


def item_clauses(index: dict, item: dict, review: dict | None) -> list[dict]:
    clauses = []
    effects = [(None, identifier) for _, identifier in item.get("effects", [])]
    effects.extend((bonus, row["Value_0"]) for bonus, _, _ in item.get("bonus_bindings", [])
                   for row in index["bonus_effects"][str(bonus)])
    for bonus, identifier in effects:
        declaration = index["item_effects"].get(str(identifier))
        if not declaration:
            clauses.append({"binding": identifier, "variant_bonus": bonus, "family": "item effect binding", "status": MISSING})
            continue
        checked = review and bonus is None and review["item_effect_id"] == identifier
        spell, trigger = declaration["SpellID"], declaration["TriggerType"]
        root = {"binding": identifier, "variant_bonus": bonus, "spell": spell}
        clauses.append({**root, "family": "activation", "trigger": TRIGGERS.get(trigger, trigger),
                        "status": VERIFIED if checked else DECLARED})
        if trigger == 0:
            for field, family in (("CoolDownMSec", "personal cooldown"), ("CategoryCoolDownMSec", "shared cooldown")):
                value = declaration[field]
                clauses.append({**root, "family": family, "declared_ms": value,
                                "status": VERIFIED if checked else DECLARED if value >= 0 else MISSING})
        spell_record = index["spells"].get(str(spell), {})
        proc = [row for row in spell_record.get("proc", [])
                if row["ProcTypeMask_0"] or row["ProcTypeMask_1"] or row["SpellProcsPerMinuteID"]]
        if trigger == 2 or proc or any(row["EffectAura"] in PROC_AURAS for row in spell_record.get("effects", [])):
            evidence = checked and review.get("rate_evidence")
            rate_status = OBSERVED if evidence and evidence["kind"] == "combat_log" else VERIFIED if evidence else MISSING
            clauses.append({**root, "family": "proc rate", "status": rate_status,
                            "proc_rows": [value["ID"] for value in proc]})
            clauses.append({**root, "family": "eligible events", "status": OBSERVED if evidence else MISSING})
        verified = set(review.get("verified_effect_rows", [])) if checked else set()
        linked = spell_clauses(index, {spell}, verified)
        clauses.extend({**clause, "binding": identifier, "variant_bonus": bonus} for clause in linked)
        if checked and review["rule"]["kind"] == "absorb":
            clauses.append({**root, "family": "effective absorption and targets in burst range", "status": SITUATIONAL})
    return clauses


def indexed_records(index: dict, reviews: dict, mechanics: dict) -> tuple[dict, dict, dict]:
    items = {identifier: item_clauses(index, item, reviews["items"].get(identifier))
             for identifier, item in index["items"].items()}
    client = {
        "SpellEffect": {row["ID"]: {**row, "SpellID": spell} for spell, record in index["spells"].items()
                        for row in record.get("effects", [])},
        "ItemSet": {int(identifier): record for identifier, record in index["sets"].items()},
        "ItemSetSpell": {row["ID"]: row for record in index["sets"].values() for row in record["bonuses"]},
        "SpellItemEnchantment": {int(identifier): row for identifier, row in index["enchants"].items() if "Effect" in row},
    }

    def read_row(table, identifier):
        return client[table][identifier], None

    verified_bonuses = set()
    for row in mechanics.get("flat_sets", []):
        try:
            checked, = normalized_set_bonuses([row], client, read_row)
        except (KeyError, ValueError):
            continue
        if checked == row:
            verified_bonuses.add(row["set_bonus_id"])
    sets = {}
    for identifier, record in index["sets"].items():
        clauses = []
        for bonus in record["bonuses"]:
            spell, pieces = bonus["SpellID"], bonus["Threshold"]
            rows = index["spells"].get(str(spell), {}).get("effects", [])
            verified = bonus["ID"] in verified_bonuses
            clauses.append({"family": "set threshold", "status": VERIFIED if verified else DECLARED,
                            "pieces": pieces, "spell": spell, "record": bonus["ID"]})
            clauses.extend({**clause, "pieces": pieces, "set_root": spell}
                           for clause in spell_clauses(index, {spell}, {row["ID"] for row in rows} if verified else set()))
        sets[identifier] = clauses
    current_enchants = flat_enchants(client, {})
    enchants = {}
    for identifier, record in index["enchants"].items():
        applications = record.get("applications", [])
        roots = {spell for _, spell, _, _ in applications}
        clauses = [{"spell": spell, "record": effect, "family": kind, "status": DECLARED}
                   for effect, spell, kind, _ in applications]
        if "Effect" in record:
            effect_fields = zip(json.loads(record["Effect"]), json.loads(record["EffectArg"]), strict=True)
            clauses.extend({"field": slot, "family": f"enchant effect {method}", "argument": arg, "status": DECLARED}
                           for slot, (method, arg) in enumerate(effect_fields) if method)
            roots |= enchant_roots(record)
        checked = reviews["enchants"].get(identifier, {})
        verified = set(checked.get("verified_effect_rows", []))
        flat = current_enchants.get(identifier)
        if flat and flat == mechanics.get("enchants", {}).get(identifier):
            verified.update(flat["spell_effect_ids"])
            for clause in clauses:
                if "field" in clause:
                    clause["status"] = VERIFIED
        enchants[identifier] = clauses + spell_clauses(index, roots, verified)
    return items, sets, enchants


def qualification(index: dict, reviews: dict, stats: dict, guides: dict, mechanics: dict) -> dict:
    inventory, sets, enchants = indexed_records(index, reviews, mechanics)
    family = defaultdict(Counter)
    for section in (inventory, sets, enchants):
        for clauses in section.values():
            for row in clauses:
                family[row["family"]][row["status"]] += 1
    catalog = catalog_coverage(stats)
    pending = catalog["items_requiring_context_or_evidence"]
    published = defaultdict(set)
    for source in guides["sources"]:
        if source["publisher"] == "Wowhead":
            for claim in source["claims"]:
                if claim["item"]:
                    published[str(claim["item"])].add((source["profile"], claim["phase"], claim["slot"] or "", claim.get("grade") or ""))
    raw = {}
    for item, scopes in sorted(published.items(), key=lambda entry: int(entry[0])):
        binding = index["items"].get(item, {})
        set_id = str(binding["set"]) if binding.get("set") else None
        own_clauses = inventory.get(item, [])
        needs_review = [clause for clause in (*own_clauses, *sets.get(set_id, [])) if clause["status"] in {DECLARED, MISSING}]
        raw[item] = {"scopes": sorted(scopes), "client_set": set_id, "clauses": len(own_clauses),
                     "declarations_needing_review": needs_review, "runtime_effect_gaps": pending.get(item, [])}
    return {"source": index["source"], "client_items": inventory, "sets": sets, "enchants": enchants,
            "family_counts": dict(family), "runtime_catalog": catalog, "published_items": raw,
            "reviewed_item_rules": len(reviews["items"]), "reviewed_enchant_rules": len(reviews["enchants"]),
            "published_with_open_clauses": sum(bool(row["declarations_needing_review"] or row["runtime_effect_gaps"])
                                              for row in raw.values())}


def evidence_leads(directory: Path, items: dict) -> dict:
    """Find corpus references by item and associated spell or set ID."""
    tokens, sets = {}, defaultdict(set)
    for item, row in items.items():
        if row["declarations_needing_review"] or row["runtime_effect_gaps"]:
            related = {str(clause["spell"]) for clause in row["declarations_needing_review"] if clause.get("spell")}
            if row["client_set"]:
                related.add(row["client_set"])
                sets[row["client_set"]].update(str(clause["spell"]) for clause in row["declarations_needing_review"]
                                               if clause.get("pieces") and clause.get("spell"))
            tokens[item] = related
    matches, set_matches = defaultdict(list), defaultdict(list)
    files = sorted(directory.glob("EV-*.md"))
    if not files:
        raise ValueError("No Forever combat study evidence in the given directory")
    for path in files:
        content = path.read_bytes()
        text = content.decode("utf-8")
        builds = BUILD_EVIDENCE.search(text)
        if not builds or "1.60." not in text:
            continue
        mentioned = set(re.findall(r"(?<![\d.])\d{3,}(?![\d.])", text))
        study = {"study": path.name, "digest": sha256(content).hexdigest(), "build_note": builds[0]}
        for subjects, report in ((tokens, matches), (sets, set_matches)):
            for identifier in mentioned.intersection(subjects):
                if related := sorted(subjects[identifier].intersection(mentioned), key=int):
                    report[identifier].append({**study, "related_ids": related})
    return {"study_files_searched": len(files), "matches_requiring_clause_review": dict(matches),
            "set_matches_requiring_clause_review": dict(set_matches),
            "open_published_items_without_direct_item_match": sorted(tokens.keys() - matches.keys(), key=int)}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--report", type=Path, required=True)
    parser.add_argument("--combat-evidence", type=Path, help="An archived WoWSims Forever docs/evidence directory.")
    args = parser.parse_args()
    guides = load_json(ROOT / "data/raw/forever-guides/recommendations.json")
    _, mechanics = read_model()
    result = qualification(load_json(INDEX), ledger(), build_data("forever")["stat_rank"], guides, mechanics)
    if args.combat_evidence:
        result["combat_evidence_search"] = evidence_leads(args.combat_evidence, result["published_items"])
    write_text(args.report, json.dumps(result, ensure_ascii=False, sort_keys=True) + "\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
