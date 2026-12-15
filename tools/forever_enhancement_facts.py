"""Extract scoped enhancement identities from the verified Forever client export."""

from __future__ import annotations

import argparse
from collections import defaultdict
import csv
from hashlib import file_digest
import io
import json
from pathlib import Path
import sqlite3
from struct import Struct

from tools import forever_eg_link
from tools.forever_enhancement_sources import SNAPSHOT
from tools.forever_gear_effect_index import (
    ENCHANT_APPLICATIONS, ON_DEMAND_PUSH, enchant_roots, selected, spell_graph, verify_capture,
)
from tools.forever_hotfix import decode_row, latest_rows
from tools.forever_refresh_http import RefreshHTTP, write_json
from tools.project import ROOT, load_json


FACTS = Path("data/raw/forever-guides/enhancement-client-facts.json")
PLAYABLE_ENCHANTS = {"permanent", "temporary", "held", "imbue"}
# The three columns are physical class, subclass and inventory-type masks.
EQUIPMENT_FIELDS = {
    "EquippedItemClass": "class", "EquippedItemSubclass": "subclasses", "EquippedItemInvTypes": "inventory_types",
}
ITEM_FIELDS = {
    "Display_lang": "name", "ClassID": "class", "SubclassID": "subclass",
    "InventoryType": "inventory_type", "RequiredLevel": "min_level", "RequiredSkill": "skill",
    "RequiredSkillRank": "skill_rank", "AllowableClass": "classes", "AllowableRace": "races", "Bonding": "binding",
    "RequiredHoliday": "holiday", "ZoneBound": "zone", "RequiredAbility": "ability", "MinFactionID": "faction",
    "MinReputation": "reputation", "BuyPrice": "buy_price", "Flags": "flags",
}
ENCHANT_FIELDS = {
    "Name_lang": "name_template", "Duration": "duration", "Charges": "charges", "Condition_ID": "condition",
    "RequiredSkillID": "skill", "RequiredSkillRank": "skill_rank", "MinLevel": "min_level",
    "MaxLevel": "max_level", "ItemLevelMin": "min_item_level", "ItemLevelMax": "max_item_level",
}
EFFECT_FIELDS = {
    "Effect": "effect", "EffectAura": "aura", "EffectBasePointsF": "amount", "EffectMiscValue": "selectors",
    "EffectTriggerSpell": "trigger_spell", "EffectItemType": "item", "EffectAuraPeriod": "period_ms",
    "EffectAmplitude": "amplitude", "ImplicitTarget": "targets", "EffectRealPointsPerLevel": "amount_per_level",
    "Variance": "variance", "DifficultyID": "difficulty", "ScalingClass": "scaling_class",
    "Coefficient": "coefficient",
}


def article_identities(sources: dict) -> tuple[set[int], set[int], set[int]]:
    items, spells = set(), set()

    def add_links(cell: dict) -> None:
        for link in cell.get("links", []):
            (items if link["type"] == "item" else spells).add(link["id"])

    for guide in sources["guides"]:
        for section in guide["sections"]:
            for table in section.get("tables", []):
                for row in table["rows"]:
                    for cell in row:
                        add_links(cell)
            for entry in section.get("lists", []) + section.get("notes", []):
                add_links(entry)
    planner = {identifier for profile in sources["equipment_crosscheck"].values()
               for outfit in profile["outfits"] for _, _, enchantments in outfit["slots"] for identifier in enchantments}
    return items, spells, planner


def summarize_fields(row: dict, names: dict) -> dict:
    return {label: row[column] for column, label in names.items() if row[column] not in (None, "", 0, "0")}


def item_bindings(db: sqlite3.Connection, items: set[int], spell_ids: set[int]) -> tuple[dict, dict]:
    # TriggerType 0 is the usable item effect, whereas 6 teaches a spell.
    # Formulas commonly also have a generic on-use "Learning" spell.
    pairs = selected(db, "ItemXItemEffect", "ItemID", items)
    existing = selected(db, "ItemEffect", "ID", {row["ItemEffectID"] for row in pairs})
    teaching = [row for row in selected(db, "ItemEffect", "SpellID", spell_ids) if row["TriggerType"] == 6]
    effects = {row["ID"]: row for row in existing + teaching}
    pairs = {row["ID"]: row for row in pairs + selected(db, "ItemXItemEffect", "ItemEffectID", {
        row["ID"] for row in teaching})}
    uses, formulas = defaultdict(list), defaultdict(list)
    for _, pair in sorted(pairs.items()):
        detail = effects.get(pair["ItemEffectID"])
        if not detail or not detail["SpellID"]:
            continue
        spell = detail["SpellID"]
        binding = {"binding_row": pair["ID"], "item_effect_row": detail["ID"], "spell": spell,
                   **summarize_fields(detail, {"Charges": "charges", "CoolDownMSec": "cooldown_ms",
                                               "CategoryCoolDownMSec": "category_ms", "SpellCategoryID": "category",
                                               "PlayerConditionID": "condition"})}
        if detail["TriggerType"] == 0:
            uses[pair["ItemID"]].append(binding)
        elif detail["TriggerType"] == 6:
            formulas[spell].append({"item": pair["ItemID"], **binding})
    return uses, formulas


def item_records(db: sqlite3.Connection, identifiers: set[int], uses: dict, formulas: dict) -> dict:
    classification = {row["ID"]: row for row in selected(db, "Item", "ID", identifiers)}
    taught = defaultdict(list)
    for spell, bindings in formulas.items():
        for binding in bindings:
            taught[binding["item"]].append(spell)
    creations = defaultdict(list)
    for row in selected(db, "SpellEffect", "EffectItemType", identifiers):
        if row["Effect"] in (24, 157):
            creations[row["EffectItemType"]].append({"spell": row["SpellID"], "row": row["ID"],
                                                       "quantity": row["EffectBasePointsF"]})
    records = {}
    for row in selected(db, "ItemSparse", "ID", identifiers):
        item = row["ID"]
        class_row = classification.get(item, {})
        detail = summarize_fields({**row, **class_row, "ClassID": class_row.get("ClassID"),
                                   "SubclassID": class_row.get("SubclassID")}, ITEM_FIELDS)
        if class_row:
            detail["class"] = class_row["ClassID"]
            detail["subclass"] = class_row["SubclassID"]
        records[str(item)] = {
            **detail, "uses": uses.get(item, []), "teaches": taught.get(item, []), "creates": creations.get(item, []),
        }
    return records


def spell_records(db: sqlite3.Connection, spells: dict, formulas: dict) -> dict:
    skills = defaultdict(list)
    for row in selected(db, "SkillLineAbility", "Spell", set(spells)):
        skills[row["Spell"]].append({"row": row["ID"], "skill": row["SkillLine"], "rank": row["MinSkillLineRank"],
                                     "method": row["AcquireMethod"], "class_mask": row["ClassMask"],
                                     "race_mask": row["RaceMasks"]})
    durations = {row["ID"]: row for row in selected(db, "SpellDuration", "ID", {
        row["DurationIndex"] for spell in spells.values() for row in spell.get("misc", [])} - {0})}
    records = {}
    for identifier, spell in sorted(spells.items()):
        row = {"name": spell.get("name", "")}
        if results := spell.get("effects"):
            row["effects"] = [{"row": effect["ID"], **summarize_fields(effect, EFFECT_FIELDS)} for effect in results]
        if equipment := spell.get("equipment"):
            row["equipment"] = [{"row": record["ID"], **{label: record[column] for column, label in EQUIPMENT_FIELDS.items()}}
                                for record in equipment]
        if timing := [durations[misc["DurationIndex"]] for misc in spell.get("misc", []) if misc["DurationIndex"] in durations]:
            row["durations"] = [{"row": duration["ID"], "ms": duration["Duration"],
                                 "max_ms": duration["MaxDuration"], "per_level": duration["DurationPerLevel"]} for duration in timing]
        for source, fields in (("cooldowns", {"CategoryRecoveryTime": "category_ms", "RecoveryTime": "cooldown_ms"}),
                               ("categories", {"Category": "category", "DispelType": "dispel"}),
                               ("aura_restrictions", {"CasterAuraSpell": "caster_aura", "TargetAuraSpell": "target_aura",
                                   "ExcludeCasterAuraSpell": "exclude_caster_aura", "ExcludeTargetAuraSpell": "exclude_target_aura"}),
                               ("levels", {"SpellLevel": "spell_level", "BaseLevel": "base_level", "MaxLevel": "max_level"})):
            details = [(record["ID"], summarize_fields(record, fields)) for record in spell.get(source, [])]
            if rows := [{"row": key, **values} for key, values in details if values]:
                row[source] = rows
        if identifier in skills:
            row["skill_lines"] = skills[identifier]
        if identifier in formulas:
            row["formula_items"] = formulas[identifier]
        records[str(identifier)] = row
    return records


def source_receipt(database: Path, receipt: dict, pin: dict) -> dict:
    with database.open("rb") as stream:
        fingerprint = file_digest(stream, "sha256").hexdigest()
    build, product, push = receipt["build_info"]
    source = receipt["upstream"]
    if (not receipt["source_pin_and_cache_verified"] or fingerprint != receipt["database_sha256"]
            or (build, product, push) != (pin["build"], "wowf", source["highest_push"]) or source["build"] != build):
        raise ValueError("Client evidence does not match the verified Forever build and hotfix export")
    return {**source, "database_sha256": fingerprint}


def patch_rows(database: sqlite3.Connection, table: str, changes: dict) -> None:
    columns = [column["name"] for column in database.execute(f"PRAGMA table_info({table})")]
    for identifier, row in changes.items():
        if row is None:
            database.execute(f'DELETE FROM "{table}" WHERE ID = ?', (identifier,))
            continue
        values = {"ID": identifier}
        for column in columns[1:]:
            if column in row:
                values[column] = row[column]
                continue
            array = [value for field, value in row.items()
                     if field.startswith(column + "_") and field.removeprefix(column + "_").isdigit()]
            if not array:
                raise ValueError(f"Unmapped {table}.{column} in the exact hotfix layout")
            values[column] = json.dumps(array, separators=(",", ":"))
        keys = ", ".join(f'"{column}"' for column in values)
        params = ", ".join("?" for _ in values)
        updates = ", ".join(f'"{column}" = excluded."{column}"' for column in values if column != "ID")
        statement = f'INSERT INTO "{table}" ({keys}) VALUES ({params}) ON CONFLICT(ID) DO UPDATE SET {updates}'
        database.execute(statement, tuple(values.values()))


def apply_latest_cache(db: sqlite3.Connection, capture: Path, layouts: dict, source: dict) -> tuple[dict, dict]:
    newer = load_json(capture / "source.json")
    verify_capture(capture, newer)
    if newer["build"] != source["build"] or newer["highest_push"] < source["highest_push"]:
        raise ValueError("The latest capture does not match or supersede the export pin")
    hashes = {name: int(layout["table_hash"], 16) for name, layout in layouts.items()}
    rows = latest_rows((capture / "DBCache.bin").read_bytes(), newer["build"], set(hashes.values()))
    recipe_rows, evidence = {}, {}
    for name, table in hashes.items():
        fields = [(field, Struct(fmt) if fmt else None) for field, fmt in layouts[name]["fields"]]
        changes = {}
        affected = []
        for identifier, (version, state, raw) in sorted(rows[table].items()):
            # The reagent CSV is a base table, outside the hotfixed SQLite export.
            floor = 0 if name == "SpellReagents" else source["highest_push"]
            if not floor < version[0] < ON_DEMAND_PUSH:
                continue
            affected.append([identifier, version[0], state])
            if state == 1 and raw:
                changes[identifier] = decode_row(raw, fields)
            elif state == 2:
                changes[identifier] = None
        if name == "SpellReagents":
            recipe_rows = changes
        else:
            patch_rows(db, name, changes)
        evidence[name] = {**{key: value for key, value in layouts[name].items() if key != "fields"},
                          "rows": affected}
    return recipe_rows, {**newer, "tables": evidence}


def reagent_rows(cache: Path, build: str, hotfix: dict, spells: set[int]) -> tuple[dict, dict]:
    http = RefreshHTTP(cache, online=False, user_agent="Mozilla/5.0")
    url = f"https://wago.tools/db2/SpellReagents/csv?build={build}"
    raw, receipt = http.get(url)
    rows = {int(row["ID"]): row for row in csv.DictReader(io.StringIO(raw.decode("utf-8-sig")))}
    for identifier, row in hotfix.items():
        if row is None:
            rows.pop(identifier, None)
        else:
            rows[identifier] = row
    recipes = defaultdict(list)
    for identifier, row in sorted(rows.items()):
        spell = int(row["SpellID"])
        if spell not in spells:
            continue
        reagents = [[int(row[f"Reagent_{column}"]), int(row[f"ReagentCount_{column}"])] for column in range(8)
                    if int(row[f"Reagent_{column}"]) > 0 and int(row[f"ReagentCount_{column}"]) > 0]
        if reagents:
            recipes[str(spell)].append({"row": identifier, "reagents": reagents,
                                       "basis": "client_hotfix" if identifier in hotfix else "client_build"})
    return dict(recipes), {"url": url, "source_content_digest": receipt["source_content_digest"]}


def acquisition_observations(cache: Path, build: str, items: dict, spells: dict) -> tuple[dict, list[dict]]:
    client = RefreshHTTP(cache, online=False, user_agent="Mozilla/5.0")
    head, _ = client.get(forever_eg_link.HEAD_URL)
    revision = json.loads(head)[0]["sha"]
    routes = defaultdict(list)
    sources = []
    ids = forever_eg_link.acquisition_ids({int(identifier): {} for identifier in items})
    ids["spell"].update(map(int, spells))
    for name in ("vendors", "loot", "quests.enUS", "trainers"):
        url = f"{forever_eg_link.ROOT}/{revision}/data/wowf/{build}/{name}.json"
        raw, receipt = client.get(url)
        payload = json.loads(raw)
        snapshot = forever_eg_link.normalize(url, name, payload, build, ids, collected_at=receipt["collected_at"],
                                            digest=receipt["source_content_digest"])
        sources.append({key: snapshot[key] for key in ("url", "source_content_digest", "attribution")})
        for row in snapshot["relationships"]:
            kind, relation, entity = row["subject_type"], row["relation"], row["subject_id"]
            records = payload.get("vendors", {}) if relation == "sells" else payload.get("quests", {}) if kind == "quest" else {}
            exact = records.get(str(entity), {})
            route = {"type": {"sells": "vendor", "drops": "drop", "contains": "container", "rewards": "quest",
                              "reward_choice": "quest"}[relation], "entity_type": kind, "entity_id": entity,
                     "source_url": url, "confidence": "observed"}
            if label := exact.get("title") or exact.get("name"):
                if label.isascii():
                    route["name"] = label
            if relation == "sells":
                route.update(stock={key: val for key, val in row["stock"].items()
                                    if key in ("stack", "costs", "extendedCostId", "stock")})
            if kind == "quest":
                route.update({key: row[key] for key in ("quest_min_level", "race_mask") if row.get(key)})
            if route not in routes[str(row["object_id"])]:
                routes[str(row["object_id"])].append(route)
        if name == "trainers":
            for row in snapshot["availability_dependencies"]:
                route = {"type": "trainer", "npc_id": row["npc_id"], "source_url": url,
                         "rank": row["service"].get("skillRank"), "costs": row["service"].get("costs", {})}
                routes["spell:" + str(row["entity_id"])].append(route)
    return dict(routes), sources


def compile_facts(database: Path, receipt: dict, pin: dict, observations: dict, extra: dict, *,
                  capture: Path | None = None, layouts: dict | None = None, reagent_cache: Path | None = None,
                  route_cache: Path | None = None) -> dict:
    source = source_receipt(database, receipt, pin)
    items, spells, planner = article_identities(observations)
    items.update(extra.get("items", []))
    spells.update(extra.get("spells", []))
    with sqlite3.connect(database.resolve().as_uri() + "?mode=ro", uri=True) as original:
        if original.execute("SELECT Version, Product, HotfixPush FROM BuildInfo").fetchall() != [
                (source["build"], "wowf", source["highest_push"])]:
            raise ValueError("BuildInfo does not match the exact Forever export receipt")
        if capture:
            db = sqlite3.connect(":memory:")
            original.backup(db)
        else:
            db = original
        db.row_factory = sqlite3.Row
        recipe_overlay = {}
        if capture:
            recipe_overlay, source["hotfix_overlay"] = apply_latest_cache(db, capture, layouts, source)
        # Planner codes have no namespace on the wire. Retain exact candidates
        # from all three tables for a later comparison by position and identity.
        uses, formulas = item_bindings(db, items | planner, spells | planner)
        spells.update(row["spell"] for bindings in uses.values() for row in bindings)
        spells.update(spell for spell, bindings in formulas.items() if any(row["item"] in items for row in bindings))
        uses, formulas = item_bindings(db, items | planner, spells | planner)
        items.update(row["item"] for bindings in formulas.values() for row in bindings)
        # Match marketed enchant items by their exact on-use spell, independently
        # of a linked formula or the name shown in a publisher's table.
        services = {row["SpellID"] for row in selected(db, "SpellEffect", "SpellID", spells | planner)
                    if row["Effect"] == 53}
        spell_uses = [row for row in selected(db, "ItemEffect", "SpellID", services) if row["TriggerType"] == 0]
        for pair in selected(db, "ItemXItemEffect", "ItemEffectID", {row["ID"] for row in spell_uses}):
            items.add(pair["ItemID"])
        uses, formulas = item_bindings(db, items | planner, spells | planner)
        item_facts = item_records(db, items | planner, uses, formulas)
        outfit_items = {item for profile in observations["equipment_crosscheck"].values()
                        for outfit in profile["outfits"] for _, item, _ in outfit["slots"]}
        equipped = {str(row["ID"]): {"class": row["ClassID"], "subclass": row["SubclassID"],
                                     "inventory_type": row["InventoryType"]}
                    for row in selected(db, "Item", "ID", outfit_items)}
        spells.update(row["spell"] for item in item_facts.values() for row in item["creates"])
        graph = spell_graph(db, spells | planner)
        applied = {effect["EffectMiscValue_0"] for spell in graph.values() for effect in spell.get("effects", [])
                   if ENCHANT_APPLICATIONS.get(effect["Effect"]) in PLAYABLE_ENCHANTS and effect["EffectMiscValue_0"] > 0}
        enchant_rows = selected(db, "SpellItemEnchantment", "ID", applied | planner)
        graph.update(spell_graph(db, set().union(*(enchant_roots(row) for row in enchant_rows)) - graph.keys()))
        enchants = {str(row["ID"]): {"effects": [list(parts) for parts in zip(
            *(json.loads(row[field]) for field in ("Effect", "EffectArg", "EffectPointsMin", "EffectScalingPoints")), strict=True)],
            **summarize_fields(row, ENCHANT_FIELDS)} for row in enchant_rows}
        recipes = {}
        if reagent_cache:
            recipes, source["reagents"] = reagent_rows(reagent_cache, source["build"], recipe_overlay, set(graph))
        reagent_ids = {item for rows in recipes.values() for row in rows for item, _ in row["reagents"]}
        materials = {str(row["ID"]): row["Display_lang"] for row in selected(db, "ItemSparse", "ID", reagent_ids)}
        spell_facts = spell_records(db, graph, formulas)
        if capture:
            db.close()
        routes = {}
        if route_cache:
            routes, source["observed_routes"] = acquisition_observations(route_cache, source["build"], item_facts, spell_facts)
        return {"version": 1, "source": source, "items": item_facts, "spells": spell_facts, "applied": enchants,
                "reagents": recipes, "materials": materials, "routes": routes, "outfit_items": equipped}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--database", type=Path, required=True)
    parser.add_argument("--receipt", type=Path, required=True)
    parser.add_argument("--extra", type=Path)
    parser.add_argument("--hotfix-capture", type=Path)
    parser.add_argument("--layouts", type=Path)
    parser.add_argument("--reagent-cache", type=Path)
    parser.add_argument("--route-cache", type=Path)
    parser.add_argument("--output", type=Path, default=ROOT / FACTS)
    args = parser.parse_args()
    if bool(args.hotfix_capture) != bool(args.layouts):
        parser.error("Supply both --hotfix-capture and --layouts")
    doc = compile_facts(args.database, load_json(args.receipt), load_json(ROOT / "docs/internal/forever-api-builds.json")["live"],
                        load_json(ROOT / SNAPSHOT), load_json(args.extra) if args.extra else {},
                        capture=args.hotfix_capture, layouts=load_json(args.layouts) if args.layouts else None,
                        reagent_cache=args.reagent_cache, route_cache=args.route_cache)
    write_json(args.output, doc)
    print(f"{len(doc['items'])} item identities, {len(doc['spells'])} spells, {len(doc['applied'])} applied effects.")


if __name__ == "__main__":
    main()
