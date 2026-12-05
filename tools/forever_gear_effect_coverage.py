"""Account for each declaration, published effect line, set threshold and enchant."""

from __future__ import annotations

import argparse
from collections import Counter, defaultdict
from hashlib import sha256
import json
from pathlib import Path
import re

from tools.forever_gear_effect_index import INDEX, enchant_roots, spell_dependencies
from tools.forever_item_effects import catalog_coverage, effect_lines, permanent_stat
from tools.forever_mechanics import flat_enchants, normalized_set_bonuses
from tools.forever_reviewed_gear_effects import item_reviews, ledger
from tools.forever_scoring import read_model
from tools.generate_lua import build_data
from tools.project import ROOT, dataset_json, load_json, write_text


# These are declaration families from the pinned simulator's DB2 enums.
# They establish which mechanic to review without establishing an amount.
TRIGGERS = {0: "on use", 1: "on equip", 2: "on hit", 4: "soulstone", 5: "use without equip cooldown",
            6: "learn spell"}
SPELL_EFFECTS = {2: "direct damage", 3: "scripted effect", 8: "resource drain", 10: "direct healing",
                 28: "summoned unit", 30: "resource gain", 53: "permanent enchant", 54: "temporary enchant",
                 64: "triggered spell", 77: "scripted effect", 92: "held-item enchant",
                 156: "socket enchant", 306: "interaction availability"}
AURAS = {3: "periodic damage", 4: "scripted aura", 8: "periodic healing", 12: "stun", 13: "spell damage",
         15: "damage shield", 22: "resistance", 23: "periodically triggered spell", 24: "periodic resource gain",
         28: "spell reflection", 29: "flat stat", 30: "skill modifier", 31: "movement speed", 42: "triggered spell",
         43: "triggered damage", 47: "parry chance", 49: "dodge chance", 50: "critical healing bonus",
         51: "block chance", 52: "weapon critical strike chance", 53: "periodic leech", 54: "physical hit chance",
         57: "spell critical strike chance", 64: "periodic mana leech", 65: "casting speed", 69: "damage absorb",
         77: "mechanic immunity", 85: "resource regeneration", 99: "melee attack power",
         107: "flat spell modifier", 108: "percentage spell modifier", 124: "ranged attack power",
         135: "healing bonus", 154: "stealth level", 156: "reputation gain", 184: "attacker melee hit chance",
         231: "triggered spell with a value", 274: "block value", 290: "critical strike modifier",
         360: "triggered spell copy"}
PROC_AURAS = {42, 43, 231, 360}
CLASS_MASK_FIELDS = {f"SpellClassMask_{part}" for part in range(4)}
PRIMARY = ("strength", "agility", "stamina", "intellect", "spirit")
RESISTANCES = ("armor", None, "fire_resistance", "nature_resistance", "frost_resistance",
               "shadow_resistance", "arcane_resistance")
OBSERVED = "bounded estimate"
VERIFIED = "verified value"
MISSING = "missing evidence"
SITUATIONAL = "situational"
DECLARED = "client declaration awaiting review"
RATE_INPUTS = ("rate_model", "chance", "chance_range", "direct_chance", "area_chance", "ppm", "ppm_range",
               "form_ppm", "form_ppm_range", "chance_target_family", "chance_target_multiplier", "cooldown",
               "min_cast_seconds", "cast_ppm_by_spell", "area_cast_seconds", "independent_landings",
               "proc_classes", "proc_positions")
BUILD_EVIDENCE = re.compile(r"(?m)^- Game build:.*(?:\n[ \t]+[^\n]+)*")
STUDY_HEADING = re.compile(r"(?m)^(#{1,6}) (.+)$")
COUNT_REFERENCE = re.compile(r"(?m)^- Count: (.+(?:\n[ \t]+[^\n]+)*)")
EXACT_ID = re.compile(r"\b\d{3,}\b")


def spell_clauses(index: dict, roots: set[int], verified_rows: set[int] | frozenset = frozenset(),
                  verified_records: dict | None = None, treatment: str | None = None) -> list[dict]:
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
            verified = row["ID"] in verified_rows
            clauses.append({"spell": spell, "effect_row": row["ID"], "family": family,
                            "status": VERIFIED if verified else DECLARED,
                            **({"treatment": treatment} if verified and treatment else {}),
                            "declared_amount": row["EffectBasePointsF"], "child": row["EffectTriggerSpell"] or None})
        for table in ("aura_restrictions", "targets", "classes", "equipment"):
            checked = set((verified_records or {}).get(table, []))
            for row in record.get(table, []):
                empty_mask = (table == "classes" and CLASS_MASK_FIELDS <= row.keys() and not row["ModalNextSpell"]
                              and not any(row[field] for field in CLASS_MASK_FIELDS))
                scope = ("No ability mask on this spell-family record" if empty_mask
                         else "Reviewed exact scope" if row["ID"] in checked else None)
                clauses.append({"spell": spell, "record": row["ID"], "family": table, "status": VERIFIED if scope else DECLARED,
                                **({"treatment": scope} if scope else {})})
    return clauses


def flat_spell_stats(index: dict, spell: int) -> tuple[dict, set[int]]:
    """Decode only unconditional, self-only, unscaled auras with understood selectors."""
    record = index["spells"].get(str(spell), {})
    effects = record.get("effects", [])
    if (not effects or any(record.get(key) for key in ("aura_restrictions", "targets", "equipment"))
            or spell_dependencies(index, {spell}) != {spell}
            or any(row["ProcTypeMask_0"] or row["ProcTypeMask_1"] or row["SpellProcsPerMinuteID"]
                   for row in record.get("proc", []))):
        return {}, set()
    if any(row["ModalNextSpell"] or any(row[field] for field in CLASS_MASK_FIELDS) for row in record.get("classes", [])):
        return {}, set()
    timings = {r["ID"]: r["Duration"] for r in index.get("durations", [])}
    if not all(row["DurationIndex"] == 0 or timings.get(row["DurationIndex"]) == -1 for row in record.get("misc", [])):
        return {}, set()
    if any(row["Effect"] != 6 or row["ImplicitTarget_0"] != 1 or row["ImplicitTarget_1"] or row["Variance"]
           or row["EffectMiscValue_1"] or any(row[f"Effect{field}"] for field in CLASS_MASK_FIELDS)
           or row["EffectRealPointsPerLevel"] or row["ScalingClass"] or row["DifficultyID"] or row["EffectPointsPerResource"]
           or row["EffectBonusCoefficient"] not in ({0, 1} if row["EffectAura"] == 135 else {0})
           or row["BonusCoefficientFromAP"] or row["EffectBasePointsF"] <= 0
           for row in effects):
        return {}, set()
    stats = defaultdict(float)
    selectors = {(30, 95): "defense", (47, 0): "parry_percent", (49, 0): "dodge_percent",
                 (51, 0): "block_percent", (52, 0): "physical_crit_percent", (54, 0): "physical_hit_percent",
                 (85, 0): "mp5", (274, 0): "block_value",
                 (13, 126): "spell_damage", (135, 126): "healing_power", (674, 1): "armor",
                 (99, 0): "melee_attack_power", (124, 0): "ranged_attack_power"}
    for row in effects:
        aura, selector, amount = row["EffectAura"], row["EffectMiscValue_0"], row["EffectBasePointsF"]
        if aura == 29 and -1 <= selector < len(PRIMARY):
            names = PRIMARY if selector == -1 else (PRIMARY[selector],)
        elif aura == 22 and 0 < selector < 128:
            names = tuple(name for bit, name in enumerate(RESISTANCES) if name and selector & (1 << bit))
        elif name := selectors.get((aura, selector)):
            names = (name,)
        else:
            return {}, set()
        for name in names:
            stats[name] += amount
    for first, second, combined in (
        ("spell_damage", "healing_power", "spell_power"), ("melee_attack_power", "ranged_attack_power", "attack_power")
    ):
        if stats.get(first) == stats.get(second) and first in stats:
            stats[combined] = stats.pop(first)
            del stats[second]
    return dict(stats), {row["ID"] for row in effects}


def already_priced(index: dict, item: dict, facts: dict, packed_stats: dict) -> dict:
    """Prove that an exact spell's complete passive payload is already counted."""
    declared = [index["item_effects"].get(str(identifier), {}) for _, identifier in item.get("effects", [])]
    equips = [row for row in declared if row.get("TriggerType") == 1]
    lines = effect_lines(facts)
    found = {}
    for binding in equips:
        spell = binding["SpellID"]
        if binding["PlayerConditionID"] or binding["ChrSpecializationID"] or not any(
            lead.lower().startswith(f"equip: {spell} ") for lead in facts.get("effect_leads", [])
        ):
            continue
        values, rows = flat_spell_stats(index, spell)
        witnessed = {}
        for label, line in lines.items():
            if line.get("spell_id") == spell:
                witnessed.update(line.get("stats", {}))
            if (line.get("spell_id") == spell or len(equips) == 1) and (stat := permanent_stat(label)):
                witnessed[stat[0]] = stat[1]
        if values and values == witnessed and all(packed_stats.get(key) == value for key, value in values.items()):
            found[binding["ID"]] = rows
    return found


def item_clauses(index: dict, item: dict, primary: dict | None, priced: dict | None = None) -> list[dict]:
    clauses = []
    reviews = {entry["item_effect_id"]: entry for entry in item_reviews(primary)}
    effects = [(None, identifier) for _, identifier in item.get("effects", [])]
    effects.extend((bonus, row["Value_0"]) for bonus, _, _ in item.get("bonus_bindings", [])
                   for row in index["bonus_effects"][str(bonus)])
    for bonus, identifier in effects:
        declaration = index["item_effects"].get(str(identifier))
        if not declaration:
            clauses.append({"binding": identifier, "variant_bonus": bonus, "family": "item effect binding", "status": MISSING})
            continue
        review = reviews.get(identifier) if bonus is None else None
        credited = (priced or {}).get(identifier) if bonus is None else None
        spell, trigger = declaration["SpellID"], declaration["TriggerType"]
        root = {"binding": identifier, "variant_bonus": bonus, "spell": spell}
        clauses.append({**root, "family": "activation", "trigger": TRIGGERS.get(trigger, trigger),
                        "status": VERIFIED if trigger in TRIGGERS else DECLARED,
                        "treatment": "Forever item effect binding"})
        for field in ("PlayerConditionID", "ChrSpecializationID"):
            if declaration[field]:
                clauses.append({**root, "family": "item effect eligibility", "field": field,
                                "record": declaration[field], "status": DECLARED})
        if trigger in {0, 5}:
            for field, family in (("CoolDownMSec", "personal cooldown"), ("CategoryCoolDownMSec", "shared cooldown")):
                value = declaration[field]
                clauses.append({**root, "family": family, "declared_ms": value,
                                "status": VERIFIED if review else DECLARED if value >= 0 else MISSING})
        spell_record = index["spells"].get(str(spell), {})
        proc = [row for row in spell_record.get("proc", [])
                if row["ProcTypeMask_0"] or row["ProcTypeMask_1"] or row["SpellProcsPerMinuteID"]]
        if review and review["rule"].get("charge_actions"):
            clauses.append({**root, "family": "charge consumption events", "status": OBSERVED,
                            "actions": review["rule"]["charge_actions"], "evidence": review["evidence"],
                            "proc_rows": [value["ID"] for value in proc]})
        elif trigger == 2 or proc or any(row["EffectAura"] in PROC_AURAS for row in spell_record.get("effects", [])):
            evidence = review and review.get("rate_evidence")
            rate_status = OBSERVED if evidence and evidence["kind"] == "combat_log" else VERIFIED if evidence else MISSING
            clauses.append({**root, "family": "proc rate", "status": rate_status,
                            **({"rate_evidence": evidence} if evidence else {}),
                            **({"rate_inputs": {field: review["rule"][field] for field in RATE_INPUTS
                                               if field in review["rule"]}} if review else {}),
                            "proc_rows": [value["ID"] for value in proc]})
            clauses.append({**root, "family": "eligible events", "status": OBSERVED if evidence else MISSING,
                            **({"evidence": review["evidence"],
                                **{field: review["rule"][field] for field in ("proc_classes", "proc_positions",
                                     "eligible_cast_actions") if field in review["rule"]}} if review else {})})
            if evidence and (review["rule"].get("proc_classes") or review["rule"].get("proc_positions")):
                clauses.append({**root, "family": "eligible events outside the sampled classes or slots",
                                "status": MISSING, "requirement": "An exact Forever observation for the applicable loadout"})
        verified = set(review.get("verified_effect_rows", [])) if review else credited or set()
        linked = spell_clauses(index, {spell}, verified, review.get("verified_records") if review else None,
                               "Reviewed item rule" if review else "Already included in the packed flat stats" if credited else None)
        clauses.extend({**clause, "binding": identifier, "variant_bonus": bonus,
                        **({"evidence": review["evidence"]} if review and clause["status"] == VERIFIED else {})}
                       for clause in linked)
        if review and review["rule"]["kind"] == "absorb":
            clauses.append({**root, "family": "effective absorption and targets in burst range", "status": SITUATIONAL})
        if review and review["rule"]["kind"] == "passive_stats" and review["rule"].get("target_family"):
            clauses.append({**root, "family": "restricted target family", "status": VERIFIED,
                            "target_family": review["rule"]["target_family"], "evidence": review["evidence"]})
        if review and review["rule"].get("situational_clause"):
            clauses.append({**root, "family": "conditional secondary effect", "status": SITUATIONAL,
                            "requirement": review["rule"]["situational_clause"]})
    return clauses


def indexed_records(index: dict, reviews: dict, mechanics: dict, stats: dict, catalog: dict) -> tuple[dict, dict, dict]:
    unpacked = {identifier: dict(zip(stats["item_fields"], row)) for identifier, row in stats["items"].items()}
    items = {
        identifier: item_clauses(index, item, reviews["items"].get(identifier), already_priced(
            index, item, catalog.get(identifier, {}), unpacked.get(identifier, {}).get("stats") or {}))
        for identifier, item in index["items"].items()
    }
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
    packed_bonuses = defaultdict(set)
    for identifier, packed_item in unpacked.items():
        actual_set = index["items"].get(identifier, {}).get("set")
        group = stats["effect_sets"].get(packed_item.get("set_key"), {})
        for row in group.get("bonuses", []):
            if row.get("stats") and actual_set:
                packed_bonuses[(str(actual_set), row["pieces"], row["spell_id"])].add(tuple(sorted(row["stats"].items())))
    for identifier, record in index["sets"].items():
        clauses = []
        reviewed = reviews.get("sets", {}).get(identifier, {}).get("bonuses", {})
        for bonus in record["bonuses"]:
            spell, pieces = bonus["SpellID"], bonus["Threshold"]
            root = {"pieces": pieces, "set_root": spell, "threshold_record": bonus["ID"]}
            checked = reviewed.get(str(bonus["ID"]))
            values, verified = flat_spell_stats(index, spell)
            treatment = None
            owned = packed_bonuses[(identifier, pieces, spell)]
            if bonus["ID"] in verified_bonuses or (values and owned == {tuple(sorted(values.items()))}
                    and not any(bonus[field] for field in ("ChrSpecID", "TraitSubTreeID"))
                    and not any(record[field] for field in ("RequiredSkill", "RequiredSkillRank", "SetFlags"))):
                treatment = "Already included in the packed set stats"
            if checked:
                treatment = "Reviewed exact set threshold"
                checked_spells = spell_dependencies(index, {spell}) if not checked.get("unpriced") else set()
                if timed := checked.get("timed"):
                    checked_spells = {spell, reviews["set_timed_rules"][timed]["child_spell_id"]}
                verified = {row["ID"] for child in checked_spells
                            for row in index["spells"][str(child)].get("effects", [])}
            clauses.append({**root, "family": "set threshold", "status": VERIFIED if treatment else DECLARED,
                            "spell": spell, "record": bonus["ID"], **({"treatment": treatment} if treatment else {})})
            clauses.extend({**clause, **root} for clause in spell_clauses(index, {spell}, verified if treatment else set(),
                                                                        treatment=treatment))
            if checked and checked.get("resource"):
                rule = reviews["set_resource_rules"][checked["resource"]]
                if "mana_chance" in rule:
                    event = "eligible Mana-paid casts" if rule["event"] == "paid_cast" else "auto shots and landed white swings"
                    clauses.append({**root, "family": event, "spell": spell, "status": VERIFIED,
                                    "chance": rule["mana_chance"], "evidence": reviews["sets"][identifier]["evidence"]})
                else:
                    for family in ("eligible mana casts", "eligible energy swings and ticks", "eligible incoming rage swings"):
                        clauses.append({**root, "family": family, "spell": spell, "status": OBSERVED,
                                        "evidence": reviews["sets"][identifier]["evidence"]})
                clauses.append({**root, "family": "useful resources after cap and fight length", "spell": spell, "status": SITUATIONAL})
            if checked and checked.get("situational"):
                clauses.append({**root, "family": "situational movement speed", "spell": spell, "status": SITUATIONAL})
            if checked and checked.get("unpriced"):
                clauses.append({**root, "family": "situational utility", "spell": spell, "status": SITUATIONAL,
                                "requirement": checked["unpriced"]})
            if checked and (timed := checked.get("timed")):
                rule = reviews["set_timed_rules"][timed]
                clauses.append({**root, "family": "eligible main-hand white swings and Mana-paid casts", "spell": spell,
                                "status": OBSERVED, "rate_evidence": rule["rate_evidence"], "ppm_range": rule["ppm_range"],
                                "class": rule["class"]})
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
        if checked:
            for clause in clauses:
                if clause.get("record") in checked.get("verified_applications", []) or "field" in clause:
                    clause.update(status=VERIFIED, treatment="Reviewed enchant application or outcome binding")
        flat = current_enchants.get(identifier)
        if flat and flat == mechanics.get("enchants", {}).get(identifier):
            verified.update(flat["spell_effect_ids"])
            for clause in clauses:
                if "field" in clause:
                    clause["status"] = VERIFIED
        enchant_clauses = spell_clauses(index, roots, verified, checked.get("verified_records"))
        if checked and checked["rule"]["kind"] == "temporary_stats":
            rule = checked["rule"]
            enchant_clauses.extend({
                "family": "consumable application binding", "status": VERIFIED, "spell": binding["application_spell_id"],
                "item": binding["item_id"], "binding": binding["item_binding"],
                "item_effect": binding["item_effect_id"], "evidence": "client",
            } for binding in index.get("temporary_enchant_items", {}).get(identifier, []))
            enchant_clauses.append({
                "family": "fixed active weapon modifier", "status": VERIFIED, "spell": rule["spell_id"],
                "stats": rule["stats"], "evidence": checked["evidence"],
                "treatment": "Each legally enchanted equipped copy contributes once for its remaining window",
            })
            if rule["stats"].get("mp5"):
                enchant_clauses.append({"family": "useful Mana regeneration", "status": SITUATIONAL,
                                        "spell": rule["spell_id"], "treatment": "Depends on available and useful Mana"})
        elif checked and (oil := checked["rule"].get("temporary_weapon")):
            spell = checked["rule"]["spell_id"]
            for clause in enchant_clauses:
                if clause.get("effect_row") in checked.get("situational_effect_rows", ()):
                    clause.update(status=SITUATIONAL, treatment="Movement control depends on target susceptibility and need")
            enchant_clauses.extend([
                {"spell": spell, "family": "declared proc chance", "status": VERIFIED,
                 "amount": checked["rule"]["chance"], "evidence": "client"},
                {"spell": spell, "family": "live proc rate", "status": MISSING,
                 "treatment": "No build-qualified count of eligible weapon hits"},
                {"spell": spell, "family": "eligible enchanted-hand hits", "status": OBSERVED,
                 "evidence": "temporary-enchant-simulator"},
                {"spell": spell, "family": "capped normal-hit range", "status": OBSERVED,
                 "evidence": "oil-capped-damage"},
                {"spell": spell, "family": "internal cooldown",
                 "status": OBSERVED if oil["provisional_cooldown"] else MISSING,
                 "treatment": "Unrecorded-build observation" if oil["provisional_cooldown"] else "No cooldown declared"},
            ])
        elif checked:
            rule = checked["rule"]
            rate = checked["rate_evidence"]
            qualification = VERIFIED if rate["kind"] == "client_declaration" else OBSERVED
            for family in ("proc rate", "eligible events"):
                enchant_clauses.append({"spell": rule["spell_id"], "family": family, "status": qualification,
                                        "evidence": rate["source"]})
        enchants[identifier] = clauses + enchant_clauses
    return items, sets, enchants


def qualification(index: dict, reviews: dict, stats: dict, guides: dict, mechanics: dict) -> dict:
    source_items = {str(row["id"]): row for row in dataset_json("forever", "comparison_item_stats")["items"]}
    inventory, sets, enchants = indexed_records(index, reviews, mechanics, stats, source_items)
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
        gaps = pending.get(item, [])
        raw[item] = {"scopes": sorted(scopes), "client_set": set_id, "clauses": len(own_clauses),
                     "declarations_needing_review": needs_review,
                     "runtime_effect_gaps": [clause for clause in gaps if clause.get("status") != SITUATIONAL],
                     "runtime_situations": [clause for clause in gaps if clause.get("status") == SITUATIONAL]}
    exact_variants = sorted(key for key in stats["items"] if ":" in key)
    absent_ids = sorted((key for key in stats["items"] if ":" not in key and key not in index["items"]), key=int)
    return {"source": index["source"], "review_sources": reviews["sources"],
            "client_items": inventory, "sets": sets, "enchants": enchants,
            "catalog_item_ids_absent_from_export": absent_ids,
            "catalog_variants_requiring_exact_bonus_or_suffix_review": exact_variants,
            "family_counts": dict(family), "runtime_catalog": catalog, "published_items": raw,
            "reviewed_items": len(reviews["items"]),
            "reviewed_item_rules": sum(len(item_reviews(value)) for value in reviews["items"].values()),
            "reviewed_enchant_rules": len(reviews["enchants"]),
            "published_with_open_clauses": sum(bool(row["declarations_needing_review"] or row["runtime_effect_gaps"])
                                              for row in raw.values())}


def evidence_leads(directory: Path, items: dict) -> dict:
    """Find exact paired IDs and retain the sample used by their own section."""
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
        text = content.decode("utf-8").replace("\r\n", "\n")
        if not BUILD_EVIDENCE.search(text):
            continue
        study = {"study": path.name, "digest": sha256(content).hexdigest()}
        for section, mentioned, samples in study_sections(text):
            for subjects, report in ((tokens, matches), (sets, set_matches)):
                for identifier in sorted(mentioned.intersection(subjects), key=int):
                    if related := sorted(subjects[identifier].intersection(mentioned), key=int):
                        report[identifier].extend({**study, **section, **sample, "related_ids": related}
                                                  for sample in samples or [{}])
    return {"study_files_searched": len(files), "matches_requiring_clause_review": dict(matches),
            "set_matches_requiring_clause_review": dict(set_matches),
            "open_published_items_without_direct_item_match": sorted(tokens.keys() - matches.keys(), key=int)}


def study_sections(text: str):
    """Resolve count references within the same evidence revision."""
    headings = list(STUDY_HEADING.finditer(text))
    if not headings:
        return
    rows = []
    for index, heading in enumerate(headings):
        end = headings[index + 1].start() if index + 1 < len(headings) else len(text)
        body = text[heading.end():end]
        line = text.count("\n", 0, heading.start()) + 1
        notes = list(BUILD_EVIDENCE.finditer(body))
        rows.append({
            "title": heading[2], "line": line, "depth": len(heading[1]), "body": text[heading.start():end],
            "notes": [(" ".join(note[0].split()), line + body.count("\n", 0, note.start())) for note in notes],
        })
    by_title = defaultdict(list)
    for row in rows:
        by_title[row["title"]].append(row)
    standalone = sum(len(row["notes"]) for row in rows) == 1 and len(rows[0]["notes"]) == 1
    if standalone and not any(COUNT_REFERENCE.search(row["body"]) for row in rows):
        note, line = rows[0]["notes"][0]
        title = rows[0]["title"]
        yield {"section": title, "section_line": rows[0]["line"]}, set(EXACT_ID.findall(text)), [{
            "sample_section": title, "build_note": note, "build_line": line,
        }]
        return
    parents = []
    for row in rows:
        while parents and parents[-1]["depth"] >= row["depth"]:
            parents.pop()
        # A count's own table contains item IDs incidentally. An item lead
        # must come from the subject section that used the count.
        if not row["title"].startswith("Count of "):
            references = list(COUNT_REFERENCE.finditer(row["body"]))
            addressed = [row] if row["notes"] else []
            if references:
                titles = [" ".join(reference[1].split()) for reference in references]
                addressed = [entries[0] for title, entries in by_title.items() if len(entries) == 1
                             and any(ref == title or re.search(rf"§{re.escape(title)}(?=$|[ ,.;()])", ref) for ref in titles)]
            samples = [{"sample_section": entry["title"], "build_note": note, "build_line": line}
                       for entry in addressed if len(entry["notes"]) == 1 for note, line in entry["notes"]]
            if not samples and not references and not row["notes"]:
                samples = next((parent["samples"] for parent in reversed(parents) if parent.get("samples")), [])
            if row["depth"] > 1:
                row["samples"] = samples
            yield {"section": row["title"], "section_line": row["line"]}, set(EXACT_ID.findall(row["body"])), samples
        parents.append(row)


def linked_item_rates(index: dict, reviews: dict, simulator: dict, published: dict) -> dict:
    """Record the disposition of each previously identified simulator lead."""
    rows = []
    for lead in simulator["rates"]:
        item = lead.get("item")
        if item not in published or lead["status"] != "linked_evidence_review_required":
            continue
        spell = lead["spell"]
        bindings = [binding for _, binding in index["items"].get(item, {}).get("effects", [])
                    if index["item_effects"].get(str(binding), {}).get("SpellID") == spell]
        checked = [entry for entry in item_reviews(reviews["items"].get(item)) if entry["item_effect_id"] in bindings]
        rows.append({**lead, "exact_live_bindings": bindings,
                     "disposition": "covered by exact reviewed rule" if checked else
                     "exact live binding with a source lead" if bindings else "live binding still missing",
                     "review_sources": [entry["evidence"] for entry in checked]})
    return {"items": len({row["item"] for row in rows}), "rates": rows}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--report", type=Path, required=True)
    parser.add_argument("--combat-evidence", type=Path, help="An archived WoWSims Forever docs/evidence directory.")
    parser.add_argument("--simulator-intake", type=Path, help="The pinned simulator rate intake for this review.")
    parser.add_argument("--runtime", type=Path, help="The verified package to use for open published comparisons.")
    parser.add_argument("--lua")
    args = parser.parse_args()
    guides = load_json(ROOT / "data/raw/forever-guides/recommendations.json")
    _, mechanics = read_model()
    index, reviews = load_json(INDEX), ledger()
    result = qualification(index, reviews, build_data("forever")["stat_rank"], guides, mechanics)
    if args.combat_evidence:
        result["combat_evidence_search"] = evidence_leads(args.combat_evidence, result["published_items"])
    if args.simulator_intake:
        result["linked_item_rates"] = linked_item_rates(index, reviews, load_json(args.simulator_intake), result["published_items"])
    if args.runtime:
        from tools.forever_effect_rankings import published_comparisons

        open_items = {item for item, row in result["published_items"].items()
                      if row["declarations_needing_review"] or row["runtime_effect_gaps"]}
        result["open_published_comparisons"] = published_comparisons(open_items, guides, args.runtime, args.lua)
    write_text(args.report, json.dumps(result, ensure_ascii=False, sort_keys=True) + "\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
