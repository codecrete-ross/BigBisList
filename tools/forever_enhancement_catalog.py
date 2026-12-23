"""Compile Forever guide claims and exact enchant and consumable definitions."""

from __future__ import annotations

import argparse
from collections import defaultdict
import json
from pathlib import Path
import re

from tools.forever_enhancement_facts import FACTS
from tools.forever_enhancement_sources import MANIFEST, SNAPSHOT
from tools.forever_gear_effect_index import ENCHANT_APPLICATIONS
from tools.forever_guide_routes import BINDINGS
from tools.forever_published_gear import POSITIONS
from tools.forever_refresh_http import write_json
from tools.project import ROOT, load_json, write_text


CANONICAL = Path("data/canonical/forever/enhancements.json")
OUTPUT = Path("EnhancementsForever.lua")
REVIEW = CANONICAL.with_name("enhancement_review.json")
PROFESSIONS = {129: "First Aid", 164: "Blacksmithing", 165: "Leatherworking", 171: "Alchemy",
               185: "Cooking", 197: "Tailoring", 202: "Engineering", 333: "Enchanting"}
SLOTS = {
    "head": "Head", "helm": "Head", "neck": "Neck", "necklace": "Neck", "shoulders": "Shoulder",
    "shoulder": "Shoulder", "back": "Back", "cloak": "Back", "chest": "Chest", "body": "Chest",
    "bracer": "Wrist", "bracers": "Wrist", "wrist": "Wrist", "wrists": "Wrist", "hands": "Hands",
    "gloves": "Hands", "legs": "Legs", "boots": "Feet", "feet": "Feet", "ranged": "Ranged",
    "main hand": "Main Hand", "off hand": "Off Hand", "1h weapon": "Main Hand",
    "weapon (1h)": "Main Hand", "one handed weapons": "Main Hand", "2h weapon": "Two Hand",
    "weapon (2h)": "Two Hand", "two handed weapons": "Two Hand", "shield": "Off Hand",
    "offhand/shield": "Off Hand", "weapon": "Main Hand", "weapons": "Main Hand", "ring": "Ring",
}
PURPOSE_LABELS = {
    "defensive": "survival", "survivability": "survival", "tank": "survival",
    "offensive": "offense", "threat": "offense", "offensive & defensive": "all",
    "aoe": "area_damage", "utility": "utility", "hybrid": "hybrid",
}
COLUMN_ROLES = {
    "enchant": "recommended", "enchants": "recommended", "best": "recommended", "enchant name": "recommended",
    "enchant or armor kit": "recommended", "enchant/mod": "recommended", "enchant / mod": "recommended",
    "alternative": "alternative", "alternatives": "alternative", "alternative option": "alternative",
    "cheaper": "budget", "hybrid": "recommended", "deep ret enchant": "recommended",
    "spell shock enchant": "recommended",
}
BUILD_COLUMNS = {"hybrid": "hybrid", "deep ret enchant": "deep-ret", "spell shock enchant": "spell-shock"}
AURA_STATS = {13: "spell_damage", 22: "resistance", 31: "movement_speed", 34: "health", 35: "power",
              47: "parry", 49: "dodge", 51: "block", 52: "weapon_crit", 54: "hit", 57: "spell_crit",
              69: "absorb", 85: "power_regen", 99: "attack_power", 124: "ranged_attack_power",
              135: "healing_power", 189: "rating", 274: "block_value", 290: "crit"}
PRIMARY_STATS = ("strength", "agility", "stamina", "intellect", "spirit")
SCHOOL_MASKS = {1: "physical", 2: "holy", 4: "fire", 8: "nature", 16: "frost", 32: "shadow", 64: "arcane"}


def int_array(value: str | None) -> list[int]:
    return json.loads(value) if value else []


def spell_applications(spell_id: int, facts: dict) -> list[dict]:
    record = facts["spells"].get(str(spell_id), {})
    result = []
    for effect in record.get("effects", []):
        kind = ENCHANT_APPLICATIONS.get(effect.get("effect"))
        if kind not in {"permanent", "temporary", "held", "imbue"}:
            continue
        applied = int_array(effect.get("selectors"))
        if applied and str(applied[0]) in facts["applied"]:
            row = {"spell": spell_id, "effect_row": effect["row"], "applied": applied[0], "kind": kind,
                   "equipment": record.get("equipment", [])}
            if kind == "temporary" and effect.get("amount", 0) > 0:
                row["seconds"] = effect["amount"]
            result.append(row)
    return result


def resolve_enchant(kind: str, identifier: int, facts: dict) -> list[dict]:
    if kind == "spell":
        if direct := spell_applications(identifier, facts):
            return direct
        recipe = facts["spells"].get(str(identifier), {})
        crafted = [row["item"] for row in recipe.get("effects", []) if row.get("effect") in (24, 157) and row.get("item")]
        return [row for item in crafted for row in item_applications(item, facts)]
    return item_applications(identifier, facts)


def item_applications(identifier: int, facts: dict) -> list[dict]:
    item = facts["items"].get(str(identifier), {})
    return [row for spell in [binding["spell"] for binding in item.get("uses", [])] + item.get("teaches", [])
            for row in spell_applications(spell, facts)]


def phrase(label: str) -> str:
    return " ".join(label.casefold().replace("-", " ").split())


def slots_from_label(label: str) -> list[str]:
    normalized = phrase(label)
    if normalized in SLOTS:
        return [SLOTS[normalized]]
    parts = re.split(r",\s*|\s+and\s+|\s+or\s+", normalized)
    return [SLOTS[part] for part in parts if part in SLOTS]


def spell_requirements(spell: dict, facts: dict) -> list[dict]:
    required = []
    for row in spell.get("skill_lines", []):
        if row["skill"] not in PROFESSIONS:
            continue
        formula_ranks = [facts["items"].get(str(recipe["item"]), {}).get("skill_rank", 0)
                         for recipe in spell.get("formula_items", [])]
        rank = max([row["rank"], *formula_ranks])
        required.append({"skill": row["skill"], "rank": rank, "profession": PROFESSIONS[row["skill"]]})
    return required


def item_routes(identifier: int, facts: dict, review: dict) -> list[dict]:
    item = facts["items"].get(str(identifier))
    routes = list(facts["routes"].get(str(identifier), [])) + review.get("item_routes", {}).get(str(identifier), [])
    if not item:
        return routes
    for create in item["creates"]:
        spell = facts["spells"].get(str(create["spell"]), {})
        skills = spell_requirements(spell, facts)
        if skills or create.get("quantity", 0) >= 1:
            routes.append({"type": "crafted" if skills else "creation_spell", "spell_id": create["spell"],
                           "profession": skills[0]["profession"] if skills else None,
                           "formula_items": [entry["item"] for entry in spell.get("formula_items", [])],
                           "requirements": skills, "reagents": facts["reagents"].get(str(create["spell"]), [])})
    if item.get("binding", 0) in (0, 2, 3) and not item.get("holiday") and any(
            route["type"] in {"crafted", "drop", "vendor"} for route in routes):
        routes.append({"type": "auction_house", "availability": "tradeable"})
    return routes


def permanent_definition(application: dict, facts: dict, review: dict, products: dict) -> dict:
    spell_id, effect_id = application["spell"], application["applied"]
    spell = facts["spells"][str(spell_id)]
    effect = facts["applied"][str(effect_id)]
    spell_name = spell["name"]
    formula = [entry["item"] for entry in spell.get("formula_items", [])]
    routes = []
    spell_products = products.get(spell_id, [])
    client_items = []
    for identifier in spell_products:
        item = facts["items"][str(identifier)]
        acquisition = item_routes(identifier, facts, review)
        eligible_routes = {"crafted", "auction_house", "vendor", "drop", "quest", "container"}
        live_routes = [row for row in acquisition if row["type"] in eligible_routes]
        if live_routes:
            routes.append({"type": "enhancement_item", "item_id": identifier,
                           "binding": BINDINGS.get(item.get("binding", 0), "unknown"), "routes": live_routes})
        else:
            client_items.append(identifier)
    schools = spell_requirements(spell, facts)
    if published := review.get("published_ranks", {}).get(str(spell_id)):
        for requirement in schools:
            if requirement["skill"] == 333:
                requirement["rank"] = max(requirement["rank"], published["rank"])
    if any(row["skill"] == 333 for row in schools) and spell_name.startswith(("Enchant ", "Enchanting ")):
        routes.append({"type": "enchanter", "spell_id": spell_id})
    for identifier in formula:
        routes.append({"type": "recipe", "item_id": identifier, "routes": item_routes(identifier, facts, review)})
    return {**application, "name": spell_name, "effect": effect, "formula_items": formula, "requirements": schools,
            "reagents": facts["reagents"].get(str(spell_id), []), "client_only_items": client_items,
            "notes": review.get("notes_by_spell", {}).get(str(spell_id)),
            "sources": routes + facts["routes"].get("spell:" + str(spell_id), []) + review.get("spell_routes", {}).get(str(spell_id), [])}


def duration(record: dict) -> int | None:
    timings = {row["ms"] for row in record.get("durations", []) if row["ms"] > 0 and row["per_level"] == 0}
    return int(next(iter(timings)) / 1000) if len(timings) == 1 else None


def stat_for(row: dict, selectors: list[int]) -> str | None:
    aura, selector = row.get("aura"), selectors[0] if selectors else 0
    if aura == 29:
        return PRIMARY_STATS[selector] if 0 <= selector < len(PRIMARY_STATS) else "all_stats" if selector == -1 else None
    if aura == 13 and selector in SCHOOL_MASKS:
        return SCHOOL_MASKS[selector] + "_damage"
    if aura == 22 and selector in SCHOOL_MASKS:
        return SCHOOL_MASKS[selector] + "_resistance"
    if aura in (84, 118) and selector == 0:
        return "health_regen"
    if aura == 85 and selector == 0:
        return "mana_regen"
    return AURA_STATS.get(aura)


def aura_records(spell_id: int, facts: dict, *, food: bool) -> list[dict]:
    """Record explicit player auras and the eventual Well Fed effect of eating."""
    spell = facts["spells"].get(str(spell_id), {})
    tracked = []

    def record(identifier: int, amounts: dict[int, float] | None = None) -> None:
        data = facts["spells"].get(str(identifier), {})
        effects = [row for row in data.get("effects", [])
                   if row.get("effect") == 6 and int_array(row.get("targets"))[:1] in ([1], [21])]
        if not effects or not (seconds := duration(data)):
            return
        stats = []
        for effect in effects:
            selectors = int_array(effect.get("selectors"))
            stat = stat_for(effect, selectors)
            if stat:
                stats.append({"stat": stat, "amount": (amounts or {}).get(effect["row"], effect.get("amount", 0)),
                              "selector": selectors[0] if selectors else 0, "row": effect["row"]})
        tracked.append({"spell": identifier, "seconds": seconds, "stats": stats})

    if food:
        for effect in spell.get("effects", []):
            trigger = effect.get("trigger_spell")
            child = facts["spells"].get(str(trigger), {})
            if not child.get("name", "").casefold().startswith("well fed"):
                continue
            child_rows = child.get("effects", [])
            # The food periodic trigger with a value supplies the Well Fed amount.
            values = {child_rows[0]["row"]: effect["amount"]} if (
                effect.get("aura") == 227 and effect.get("amount") is not None and len(child_rows) == 1) else None
            record(trigger, values)
    if not tracked:
        record(spell_id)
    return tracked


def consumable_category(item: dict, applications: list[dict], review: dict, identifier: int) -> str:
    explicit = review.get("consumable_categories", {}).get(str(identifier))
    if explicit:
        return explicit
    name = item["name"].casefold()
    if applications:
        return "class" if "poison" in name or "spellstone" in name or "firestone" in name else "weapon"
    if item["class"] == 6:
        return "ammo"
    if item["class"] == 0:
        category = {1: "potion", 2: "elixir", 3: "flask", 4: "scroll", 5: "food", 7: "utility"}.get(item["subclass"])
        if category:
            return category
    if any(word in name for word in ("mana agate", "mana ruby", "mana jade", "mana citrine", "healthstone", "thistle tea")):
        return "class"
    if name.startswith(("juju ", "elixir of ", "winterfall firewater", "distilled firewater")):
        return "elixir"
    return "utility"


def consumable_definition(identifier: int, facts: dict, review: dict) -> dict | None:
    item = facts["items"].get(str(identifier))
    if not item or item.get("class") not in (0, 4, 6, 7, 12, 15):
        return None
    uses = item["uses"]
    applied = item_applications(identifier, facts)
    applications = [entry for entry in applied if entry["kind"] in {"temporary", "imbue"}]
    for application in applications:
        applied_effect = facts["applied"][str(application["applied"])]
        benefits = []
        for kind, spell, amount, scale in applied_effect["effects"]:
            if kind == 3:
                for row in facts["spells"].get(str(spell), {}).get("effects", []):
                    stat = stat_for(row, int_array(row.get("selectors")))
                    if stat and row.get("amount"):
                        benefits.append({"stat": stat, "amount": row["amount"]})
        application["benefits"] = benefits
        application["label"] = applied_effect.get("name_template")
    if applied and not applications:
        return None
    category = consumable_category(item, applications, review, identifier)
    reusable = bool(item.get("inventory_type") and category != "ammo")
    if (reusable and identifier not in review.get("reusable_items", [])) or (not uses and category != "ammo"):
        return None
    auras = [aura for use in uses for aura in aura_records(use["spell"], facts, food=category == "food")]
    effects = []
    for use in uses:
        for effect in facts["spells"][str(use["spell"])].get("effects", []):
            if effect.get("effect") in (10, 30):
                effects.append({key: effect[key] for key in ("row", "effect", "amount", "selectors", "variance") if key in effect})
    groups = review.get("item_groups", {}).get(str(identifier), {})
    slot_rules = review.get("weapon_rules", {}).get(str(identifier), {})
    default_exclusivity = {"flask": "flask", "drink": "alcohol"}
    if category == "food" and any(facts["spells"][str(aura["spell"])]["name"].casefold().startswith("well fed")
                                  for aura in auras):
        default_exclusivity["food"] = "well_fed"
    if applications:
        channels = {row["kind"] for row in applications}
        if len(channels) == 1:
            default_exclusivity[category] = "weapon:" + next(iter(channels))
    exclusivity = groups.get("exclusive", default_exclusivity.get(category))
    mode = groups.get("use", "maintenance" if category in {"flask", "elixir", "food", "drink", "weapon"} else "situational")
    return {"id": identifier, "name": item["name"], "category": category, "uses": uses, "auras": auras,
            "effects": effects, "weapon_effects": applications, "weapon_rules": slot_rules, "reusable": reusable,
            "exclusive": exclusivity, "bonuses": groups.get("bonuses", []), "use": mode,
            "condition": groups.get("condition"),
            "recipes": [{"spell": create["spell"], "reagents": facts["reagents"].get(str(create["spell"]), []),
                         "formula_items": [binding["item"] for binding in facts["spells"].get(
                             str(create["spell"]), {}).get("formula_items", [])]} for create in item["creates"]],
            "requirements": {key: item[key] for key in ("min_level", "skill", "skill_rank", "classes", "races", "zone", "holiday")
                             if key in item},
            "sources": item_routes(identifier, facts, review)}


def iter_table_rows(guide: dict):
    root_heading = ""
    for section_index, section in enumerate(guide["sections"], 1):
        if section["level"] == 2:
            root_heading = section["heading"]
        for table_index, table in enumerate(section.get("tables", []), 1):
            columns = [value.casefold() for value in table["columns"]]
            previous_label = ""
            for row_index, cells in enumerate(table["rows"], 1):
                if not cells or not columns:
                    continue
                path = [section_index, table_index, row_index]
                labels = [cell.get("label", "") for cell in cells]
                start = labels[0].strip()
                if columns[0] == "slot":
                    if slots_from_label(start) or start.casefold() == "other":
                        previous_label = start
                    elif len(cells) < len(columns):
                        cells = [{"label": previous_label}, *cells]
                    elif not start:
                        cells = [{"label": previous_label}, *cells[1:]]
                elif columns[0] == "category":
                    if start and (len(cells) == len(columns) or len(cells) == 1):
                        previous_label = start
                    elif len(cells) < len(columns):
                        cells = [{"label": previous_label}, *cells]
                yield root_heading, section["heading"], columns, cells, path


def row_kind(heading: str, columns: list[str]) -> str | None:
    if columns[0] == "slot":
        return "consume" if "consumable" in columns[1:] else "enchant"
    if "consum" in heading.casefold() or columns[0] in ("type", "category", "item", "consumable", "consumeable type", "rank"):
        return "consume"
    return None


def off_scope(heading: str) -> bool:
    return bool(re.search(r"\blevell?ing\b|\bby level\b", heading, re.I))


def purpose_applies_to_slot(label: str, application: dict) -> list[str]:
    slots = slots_from_label(label)
    if slots == ["Main Hand"] and "2h weapon" in phrase(application.get("name", "")):
        return ["Two Hand"]
    return slots


def catalog_enchants(guide: dict, facts: dict, definitions: dict, report: list, *, qualified_leveling: bool,
                     corrections: dict) -> list[dict]:
    recommendations = []
    for heading, subheading, columns, cells, path in iter_table_rows(guide):
        if row_kind(heading, columns) != "enchant" or off_scope(heading) and not qualified_leveling:
            continue
        label = cells[0].get("label", "")
        purpose = next((cell.get("label", "").casefold() for col, cell in zip(columns, cells)
                        if col in ("type", "use case")), "")
        state = PURPOSE_LABELS.get(purpose, "all")
        for column, cell in zip(columns, cells):
            rank = COLUMN_ROLES.get(column)
            if not rank and column not in ("explanation", "notes"):
                continue
            for link in cell.get("links", []):
                correction = corrections.get(f'{guide["profile"]}/{link["type"]}/{link["id"]}')
                kind, identifier = correction["replacement"] if correction else (link["type"], link["id"])
                candidates = [application for application in resolve_enchant(kind, identifier, facts)
                              if application["kind"] in {"permanent", "held"}]
                if not candidates:
                    if rank and not (link["type"] == "spell" and link["name"] in ("Pursuit of Justice",)):
                        report.append({"path": path, "reason": "no_permanent_effect", "link": link})
                    continue
                for application in candidates:
                    key = str(application["spell"])
                    if key not in definitions:
                        report.append({"path": path, "reason": "ambiguous_application", "link": link})
                        continue
                    definition = definitions[key]
                    applicable = purpose_applies_to_slot(label, definition)
                    if not applicable and label.casefold() == "other" and "necklace" in definition["name"].casefold():
                        applicable = ["Neck"]
                    if not applicable:
                        report.append({"path": path, "reason": "unknown_slot", "slot": label, "link": link})
                        continue
                    for slot in applicable:
                        row = {"slot": slot, "id": application["spell"], "applied": application["applied"],
                               "rank": rank or "alternative", "purpose": state, "claim": path,
                               "reference": [link["type"], link["id"]]}
                        if column in BUILD_COLUMNS:
                            row["build"] = BUILD_COLUMNS[column]
                        if tags := cell.get("qualifiers"):
                            row["qualifiers"] = tags
                        if purpose and purpose not in PURPOSE_LABELS:
                            row["condition"] = purpose
                        if correction:
                            row["correction"] = correction["reason"]
                        if subheading != heading:
                            row["section"] = subheading
                        recommendations.append(row)
    return recommendations


def recommendation_group(definition: dict, label: str, review: dict) -> str:
    identifier = definition["id"]
    item_policy = review.get("item_groups", {}).get(str(identifier), {})
    direct = item_policy.get("groups_by_label", {}).get(label.casefold(), item_policy.get("group"))
    if direct:
        return direct
    category = definition["category"]
    if category in ("flask", "drink", "ammo", "weapon") or category == "food" and definition["exclusive"] == "well_fed":
        return category
    if category == "elixir":
        stats = [detail["stat"] for aura in definition["auras"] for detail in aura["stats"]
                 if detail["stat"] not in ("crit", "spell_crit", "weapon_crit")]
        if stats:
            return "elixir:" + "+".join(sorted(set(stats)))
    return f"item:{identifier}"


def catalog_consumables(guide: dict, facts: dict, definitions: dict, review: dict, report: list, *,
                        qualified_leveling: bool) -> list[dict]:
    options = []
    for heading, subheading, columns, cells, path in iter_table_rows(guide):
        if row_kind(heading, columns) != "consume" or off_scope(heading) and not qualified_leveling:
            continue
        label = cells[0].get("label", "")
        if columns[0] == "category" and len(cells) > 1:
            label = cells[1].get("label", "") or label
        for column, cell in zip(columns, cells):
            if column in ("notes", "source", "explanation", "category", "level"):
                continue
            for link in cell.get("links", []):
                if link["type"] != "item":
                    continue
                definition = definitions.get(str(link["id"]))
                if not definition:
                    report.append({"path": path, "reason": "no_consumable_item_use", "link": link})
                    continue
                options.append({"id": link["id"], "rank": "alternative" if "alternative" in column else "recommended",
                                "group": recommendation_group(definition, label, review), "claim": path,
                                "label": label, "section": subheading, "qualifiers": cell.get("qualifiers", [])})
    return options


def ordered_unique(rows: list[dict], identity: tuple[str, ...]) -> list[dict]:
    result, seen = [], set()
    for row in rows:
        key = tuple(row.get(field) for field in identity)
        if key not in seen:
            result.append(row)
            seen.add(key)
    return result


def compatible(application: dict, item: dict) -> bool:
    def allows(mask: int, value: int) -> bool:
        return mask == 0 or value >= 0 and bool(mask & (1 << value))

    return not application["equipment"] or any(
        constraint["class"] in (-1, item["class"]) and allows(constraint["subclasses"], item["subclass"])
        and allows(constraint["inventory_types"], item["inventory_type"]) for constraint in application["equipment"])


def equipment_crosscheck(guides: dict, facts: dict, profiles: dict) -> dict:
    matches, gaps, differences = 0, [], []
    purposes = {"Defensive": "survival", "Offensive": "offense"}
    for profile, record in guides["equipment_crosscheck"].items():
        for outfit in record["outfits"]:
            for position, identifier, codes in outfit["slots"]:
                item = facts["outfit_items"].get(str(identifier))
                slot = POSITIONS.get(position)
                context = next((purposes[tab] for tab in outfit["tabs"] if tab in purposes), "all")
                declared = {row["applied"] for row in profiles[profile]["enchants"]
                            if (row["slot"] == slot or row["slot"] == "Two Hand" and position == 16)
                            and row["purpose"] in ("all", context) and row["rank"] == "recommended"}
                for code in codes:
                    candidates = [row for kind in ("spell", "item") for row in resolve_enchant(kind, code, facts)
                                  if row["kind"] in ("permanent", "held")]
                    applications = {row["applied"] for row in candidates}
                    eligible = {row["applied"] for row in candidates if item and compatible(row, item)}
                    detail = {"profile": profile, "tabs": outfit["tabs"], "slot": slot, "item": identifier,
                              "planner_id": code, "candidate_effects": sorted(applications)}
                    if len(applications) != 1:
                        gaps.append({**detail, "reason": "ambiguous_identity"})
                    elif eligible != applications:
                        matches += 1
                        gaps.append({**detail, "reason": "outfit_position_restriction"})
                    else:
                        matches += 1
                        if declared and applications.isdisjoint(declared):
                            differences.append({**detail, "dedicated_guide_effects": sorted(declared)})
    return {"matched_codes": matches, "gaps": gaps, "different_outfit_choices": differences}


def compare_method(guides: dict, profiles: dict, facts: dict, enchants: dict, consumables: dict, review: dict) -> dict:
    report = {}
    for guide in guides["guides"]:
        if guide["publisher"] != "Method":
            continue
        profile = guide["profile"]
        differences = {}
        reference = profiles[profile]
        for key, rows in (
            ("enchants", catalog_enchants(guide, facts, enchants, [], qualified_leveling=False, corrections={})),
            ("consumables", catalog_consumables(guide, facts, consumables, review, [], qualified_leveling=False)),
        ):
            main_ids = {row["id"] for row in reference[key] if row["guide"].endswith("/Wowhead")}
            independent_ids = {row["id"] for row in rows}
            differences[key] = {"agree": len(main_ids & independent_ids),
                                "secondary_only": sorted(independent_ids - main_ids),
                                "primary_only": sorted(main_ids - independent_ids)}
        report[profile] = differences
    return report


def compile_catalog(guides: dict, facts: dict, review: dict, roster: dict) -> dict:
    profiles = {profile: {} for profile in roster}
    definitions, consumable_items, products = {}, {}, defaultdict(list)
    for key, item in facts["items"].items():
        identifier = int(key)
        for application in resolve_enchant("item", identifier, facts):
            if application["kind"] == "permanent" and not item["teaches"] and identifier not in products[application["spell"]]:
                products[application["spell"]].append(identifier)
        if definition := consumable_definition(identifier, facts, review):
            consumable_items[key] = definition
    for key in facts["spells"]:
        applications = [row for row in spell_applications(int(key), facts) if row["kind"] in ("permanent", "held")]
        if len(applications) == 1:
            definitions[key] = permanent_definition(applications[0], facts, review, products)

    source_receipts, gaps = {}, []
    for guide in guides["guides"] + review.get("reviewed_guides", []):
        profile, publisher = guide["profile"], guide["publisher"]
        policy = review.get("profiles", {}).get(profile, {})
        primary = publisher == "Wowhead"
        if not primary and publisher not in policy.get("supplement", []):
            continue
        source_id = guide.get("source_id", profile + "/" + publisher)
        source_receipts[source_id] = {key: guide[key] for key in ("url", "publisher", "author", "revision", "article_digest")}
        errors = []
        eligible = primary and policy.get("qualify_leveling_heading", False)
        enchants = catalog_enchants(guide, facts, definitions, errors, qualified_leveling=eligible,
                                    corrections=review.get("claim_corrections", {}))
        consumables = catalog_consumables(guide, facts, consumable_items, review, errors, qualified_leveling=eligible)
        for error in errors:
            gaps.append({"guide": source_id, **error})
        record = profiles[profile]
        for category, rows in (("enchants", enchants), ("consumables", consumables)):
            for row in rows:
                row["guide"] = source_id
                if not primary and record.get(category) and not row.get("build"):
                    row["rank"] = "alternative"
                record.setdefault(category, []).append(row)

    used_spells, used_items = set(), set()
    for record in profiles.values():
        record["enchants"] = ordered_unique(record.get("enchants", []), ("slot", "id", "purpose", "build"))
        record["consumables"] = ordered_unique(record.get("consumables", []), ("group", "id"))
        used_spells.update(str(row["id"]) for row in record["enchants"])
        used_items.update(str(row["id"]) for row in record["consumables"])
    return {"version": 1, "client_build": facts["source"]["build"], "source_hotfix": facts["source"].get("hotfix_overlay", {}).get(
        "highest_push", facts["source"]["highest_push"]), "profiles": profiles, "guides": source_receipts,
        "reference_sources": review.get("sources", {}), "publisher_gaps": guides.get("gaps", []),
        "enchants": {key: row for key, row in definitions.items() if key in used_spells},
        "consumables": {key: row for key, row in consumable_items.items() if key in used_items},
        "materials": facts["materials"], "equipment_crosscheck": equipment_crosscheck(guides, facts, profiles),
        "publisher_comparison": compare_method(guides, profiles, facts, definitions, consumable_items, review),
        "unresolved_claims": gaps,
        "unresolved_routes": {
            "enchants": [int(key) for key in sorted(used_spells) if not definitions[key]["sources"]],
            "consumables": [int(key) for key in sorted(used_items) if not consumable_items[key]["sources"]],
        },
        "rules": review.get("rules", {})}


def verify_catalog(catalog: dict, roster: dict) -> list[str]:
    errors = []
    if catalog["profiles"].keys() != roster.keys():
        errors.append("The catalog does not bind the exact Forever roster")
    for name, profile in catalog["profiles"].items():
        if not profile["enchants"] or not profile["consumables"]:
            errors.append(f"{name}: no published enchant or consumable recommendations")
        for row in profile["enchants"]:
            if row["applied"] != catalog["enchants"].get(str(row["id"]), {}).get("applied"):
                errors.append(f"{name}: incorrect applied enchant {row['id']}/{row['applied']}")
            if row["guide"] not in catalog["guides"]:
                errors.append(f"{name}: missing enchant publisher for {row['id']}")
        for row in profile["consumables"]:
            if not row.get("group") or str(row["id"]) not in catalog["consumables"] or row["guide"] not in catalog["guides"]:
                errors.append(f"{name}: incomplete consumable option for {row['id']}")
    for item in catalog["consumables"].values():
        applications = item["weapon_effects"]
        if applications:
            channels = {row["kind"] for row in applications}
            if len(channels) != 1 or item["exclusive"] != "weapon:" + next(iter(channels)):
                errors.append(f"{item['name']}: wrong weapon replacement channel")
        if any(not 0 < aura["seconds"] or not aura["spell"] for aura in item["auras"]):
            errors.append(f"{item['name']}: invalid aura timing or identity")
    if catalog["equipment_crosscheck"]["matched_codes"] == 0:
        errors.append("The equipment cross-check did not resolve any planner codes")
    return errors


def render(root: Path, facts_path: Path, review_path: Path) -> dict:
    return compile_catalog(load_json(root / SNAPSHOT), load_json(facts_path), load_json(review_path),
                           load_json(root / MANIFEST)["enhancement_guide_sources"])


def runtime_payload(catalog: dict) -> dict:
    keys = ("version", "client_build", "source_hotfix", "profiles", "guides", "enchants", "consumables", "materials", "rules")
    payload = {key: catalog[key] for key in keys}
    from tools.forever_guide_catalog import STATS
    flat = {}
    for enchant in catalog["enchants"].values():
        effects = [parts for parts in enchant["effect"]["effects"] if parts[0]]
        if effects and all(kind == 5 and stat in STATS and not scale for kind, stat, _, scale in effects):
            flat[str(enchant["applied"])] = {STATS[stat]: amount for _, stat, amount, _ in effects}
    payload["flat"] = flat
    # Extend only independently checked permanent applications. Keep all
    # original consumable and publisher evidence on its own source build.
    from tools.forever import digest
    from tools.forever_compatibility import scoped_targets
    from tools.project import dataset_json
    for target in scoped_targets(dataset_json("forever", "runtime_compatibility")):
        review = target["inputs"].get("permanent_enchants")
        if not review:
            continue
        source = target["inputs"]["client_export"]
        identity = digest([catalog["client_build"], catalog["source_hotfix"], catalog["enchants"]])
        if (identity != review["catalog_sha256"] or review["application_rows"] != len(catalog["enchants"])
                or source["build"] != target["client_build"]):
            raise ValueError("Recheck the permanent enchant applications")
        build = target["client_build"].rsplit(".", 1)[-1]
        payload.setdefault("permanent_builds", {})[build] = {
            "push": source["highest_push"], "labels": review["labels"],
            "unpriced": {str(i): True for i in review["unpriced"]},
        }
    slots, groups = {}, {}
    applied, auras, weapon_effects = defaultdict(list), defaultdict(list), defaultdict(list)
    for profile, rows in catalog["profiles"].items():
        by_slot, by_group = defaultdict(list), defaultdict(list)
        for index, row in enumerate(rows["enchants"], 1):
            by_slot[row["slot"]].append(index)
        for index, row in enumerate(rows["consumables"], 1):
            by_group[row["group"]].append(index)
        slots[profile], groups[profile] = dict(by_slot), dict(by_group)
    for spell_id, enchant in catalog["enchants"].items():
        applied[str(enchant["applied"])].append(int(spell_id))
    for item_id, item in catalog["consumables"].items():
        for aura in item["auras"]:
            auras[str(aura["spell"])].append(int(item_id))
        for effect in item["weapon_effects"]:
            weapon_effects[str(effect["applied"])].append(int(item_id))
    payload["indexes"] = {"slots": slots, "groups": groups, "applied": dict(applied),
                          "auras": dict(auras), "weapon_effects": dict(weapon_effects)}
    return payload


def render_lua(catalog: dict) -> str:
    from tools.generate_lua import compact_lua

    lines = ["-- Generated by tools.forever_enhancement_catalog, do not edit.",
             "BigBiSListData = BigBiSListData or {}", "BigBiSListData.foreverEnhancements = {"]
    for key, value in sorted(runtime_payload(catalog).items()):
        if key in ("profiles", "enchants", "consumables"):
            lines.append(f"    [{compact_lua(key)}] = {{")
            lines.extend(f"        [{compact_lua(identifier)}] = {compact_lua(row)},"
                         for identifier, row in sorted(value.items()))
            lines.append("    },")
        else:
            lines.append(f"    [{compact_lua(key)}] = {compact_lua(value)},")
    return "\n".join([*lines, "}", ""])


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--facts", type=Path, default=ROOT / FACTS)
    parser.add_argument("--review", type=Path, default=ROOT / REVIEW)
    parser.add_argument("--output", type=Path, default=ROOT / CANONICAL)
    parser.add_argument("--lua-output", type=Path, default=ROOT / OUTPUT)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    result = render(ROOT, args.facts, args.review)
    errors = verify_catalog(result, load_json(ROOT / MANIFEST)["enhancement_guide_sources"])
    for error in errors:
        print(error)
    if errors:
        return 1
    lua = render_lua(result)
    if args.check:
        if result != load_json(args.output) or lua != args.lua_output.read_text(encoding="utf-8"):
            print("The compiled Forever enhancement catalog differs from its inputs.")
            return 1
    else:
        write_json(args.output, result)
        write_text(args.lua_output, lua)
    rows = {key: sum(len(profile[key]) for profile in result["profiles"].values()) for key in ("enchants", "consumables")}
    print(f"{len(result['profiles'])} profiles, {rows}, {len(result['unresolved_claims'])} unresolved links.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
