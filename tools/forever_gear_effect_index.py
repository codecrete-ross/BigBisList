"""Inventory gear effect dependencies from a hotfix-applied Forever DB2 export."""

from __future__ import annotations

import argparse
from collections import Counter, defaultdict
from hashlib import sha256
import json
from pathlib import Path
import re
import sqlite3
from urllib.request import urlopen

from tools.forever import digest
from tools.project import FOREVER_CANONICAL_DIR, ROOT, load_json, write_text


VERSION = 1
INDEX = FOREVER_CANONICAL_DIR / "gear_effect_index.json"
GAMEDATA_API = "https://api.github.com/repos/wowsims/gamedata/commits/main"
GAMEDATA_RAW = "https://raw.githubusercontent.com/wowsims/gamedata/"
DESCRIPTION_SPELL = re.compile(r"\$(?:@(?:spelldesc|spellname|spellaura))?(\d{3,})(?=[a-z]|\b)")
LOCKED_ROWS = re.compile(r"^\s+(\w+): (\d+) rows locked by TACT key ([0-9A-F]+)$", re.M)
ENCHANT_APPLICATIONS = {53: "permanent", 54: "temporary", 92: "held", 156: "socket", 360: "imbue"}
SPELL_ENCHANT_SLOTS = {1, 3, 7}  # Combat, equip and use spell. Other slots carry stats or other IDs.
SPELL_TABLES = {
    "SpellEffect": "effects",
    "SpellMisc": "misc",
    "SpellLevels": "levels",
    "SpellAuraOptions": "proc",
    "SpellAuraRestrictions": "aura_restrictions",
    "SpellCooldowns": "cooldowns",
    "SpellCategories": "categories",
    "SpellTargetRestrictions": "targets",
    "SpellClassOptions": "classes",
    "SpellEquippedItems": "equipment",
}


def selected(db: sqlite3.Connection, table: str, key: str, ids: set[int]) -> list[dict]:
    """Read the selected DB2 rows in batches without editing the source export."""
    ordered = sorted(ids)
    result = []
    for start in range(0, len(ordered), 500):
        batch = ordered[start:start + 500]
        where = ",".join("?" for _ in batch)
        result.extend(dict(row) for row in db.execute(
            f"SELECT * FROM {table} WHERE {key} IN ({where}) ORDER BY ID", batch))
    return result


def linked_spells(spell: dict) -> set[int]:
    links = set(spell.get("description_spells", []))
    links.update(row["EffectTriggerSpell"] for row in spell.get("effects", []))
    links.update(row[field] for row in spell.get("aura_restrictions", []) for field in (
        "CasterAuraSpell", "TargetAuraSpell", "ExcludeCasterAuraSpell", "ExcludeTargetAuraSpell"))
    return {link for link in links if link > 0}


def spell_graph(db: sqlite3.Connection, roots: set[int]) -> dict[int, dict]:
    resolved = {}
    pending = {spell for spell in roots if spell > 0}
    while pending:
        spells = {spell: {} for spell in pending}
        for row in selected(db, "SpellName", "ID", pending):
            spells[row["ID"]]["name"] = row["Name_lang"]
        for table, field in SPELL_TABLES.items():
            for row in selected(db, table, "SpellID", pending):
                spells[row.pop("SpellID")].setdefault(field, []).append(row)
        variables = selected(db, "SpellXDescriptionVariables", "SpellID", pending)
        by_variable = {row["ID"]: row["Variables"] for row in selected(
            db, "SpellDescriptionVariables", "ID", {row["SpellDescriptionVariablesID"] for row in variables})}
        for row in variables:
            if text := by_variable.get(row["SpellDescriptionVariablesID"]):
                spells[row["SpellID"]].setdefault("variables", []).append(text)
        for row in selected(db, "Spell", "ID", pending):
            spell = spells[row["ID"]]
            texts = [row["Description_lang"], row["AuraDescription_lang"], *spell.pop("variables", [])]
            if any(texts):
                spell["description_digest"] = digest(texts)
                refs = {int(ref) for text in texts if text for ref in DESCRIPTION_SPELL.findall(text)} - {row["ID"]}
                if refs:
                    spell["description_spells"] = sorted(refs)
        resolved.update(spells)
        pending = set().union(*(linked_spells(spell) for spell in spells.values())) - resolved.keys()
    return resolved


def enchant_roots(enchant: dict) -> set[int]:
    return {arg for kind, arg in zip(json.loads(enchant["Effect"]), json.loads(enchant["EffectArg"]), strict=True)
            if kind in SPELL_ENCHANT_SLOTS and arg > 0}


def spell_dependencies(index: dict, roots: set[int]) -> set[int]:
    seen = set()
    pending = list(roots)
    while pending:
        spell = pending.pop()
        if spell in seen or spell <= 0:
            continue
        seen.add(spell)
        pending.extend(linked_spells(index["spells"].get(str(spell), {})) - seen)
    return seen


def spell_payload(index: dict, roots: set[int]) -> dict:
    spells = {str(spell): index["spells"].get(str(spell)) for spell in spell_dependencies(index, roots)}
    durations = {row["DurationIndex"] for spell in spells.values() if spell for row in spell.get("misc", [])}
    ppm = {row["SpellProcsPerMinuteID"] for spell in spells.values() if spell for row in spell.get("proc", [])}
    return {"spells": spells, "durations": [row for row in index.get("durations", []) if row["ID"] in durations],
            "ppm": [row for row in index.get("ppm", []) if row["ID"] in ppm],
            "ppm_mods": [row for row in index.get("ppm_mods", []) if row["SpellProcsPerMinuteID"] in ppm]}


def item_payload(index: dict, item_id: str, effect_id: int) -> dict:
    item = index["items"].get(item_id, {})
    bindings = [row for row, effect in item.get("effects", []) if effect == effect_id]
    effect = index["item_effects"].get(str(effect_id))
    if not bindings or not effect or effect["SpellID"] <= 0:
        raise ValueError(f"Effect {effect_id} is not present on Forever item {item_id}")
    spell_id = effect["SpellID"]
    return {"item": item_id, "bindings": bindings, "effect": effect, **spell_payload(index, {spell_id})}


def enchant_payload(index: dict, enchant_id: str) -> dict:
    enchant = index["enchants"].get(enchant_id, {})
    if "Effect" not in enchant or not enchant.get("applications"):
        raise ValueError(f"Enchant {enchant_id} is absent from the Forever export")
    return {"enchant": enchant, **spell_payload(index, enchant_roots(enchant)
            | {spell for _, spell, _, _ in enchant["applications"]})}


def bonus_effects(db: sqlite3.Connection, items: dict[int, dict]) -> dict[int, list[dict]]:
    effects = defaultdict(list)
    for row in db.execute("SELECT * FROM ItemBonus WHERE Type=23 ORDER BY ID"):
        effects[row["ParentItemBonusListID"]].append(dict(row))
    nodes = defaultdict(list)
    for row in db.execute("SELECT * FROM ItemBonusTreeNode ORDER BY ID"):
        nodes[row["ParentItemBonusTreeID"]].append(row)
    trees = defaultdict(list)
    for row in db.execute("SELECT ItemID, ItemBonusTreeID FROM ItemXBonusTree ORDER BY ID"):
        if row["ItemID"] in items:
            trees[row["ItemID"]].append(row["ItemBonusTreeID"])
    for item_id, queue in trees.items():
        seen, bindings = set(), []
        while queue:
            tree = queue.pop()
            if tree in seen:
                continue
            seen.add(tree)
            for row in nodes[tree]:
                if row["ChildItemBonusTreeID"] > 0:
                    queue.append(row["ChildItemBonusTreeID"])
                bonus = row["ChildItemBonusListID"]
                if bonus in effects:
                    bindings.append([bonus, row["ID"], row["ItemContext"]])
        if bindings:
            items[item_id]["bonus_bindings"] = sorted(bindings)
    return dict(effects)


def export_database(database: Path, source: dict, log: str) -> dict:
    """Keep DB2 declarations separate from observed rates and runtime rules."""
    if (source["product"] != "wowf" or not re.fullmatch(r"1\.60\.\d+\.\d+", source["build"])
            or any(not re.fullmatch(r"[a-f0-9]{40}", source[key]) for key in ("export_revision", "tool_revision"))
            or any(not re.fullmatch(r"[a-f0-9]{64}", source[key]) for key in ("cache_sha256", "push_list_sha256"))):
        raise ValueError("Expected a pinned Forever client and hotfix export")
    with sqlite3.connect(database.resolve().as_uri() + "?mode=ro", uri=True) as db:
        if db.execute("SELECT Version, Product, HotfixPush FROM BuildInfo").fetchall() != [
                (source["build"], source["product"], source["highest_push"])]:
            raise ValueError("DB2 export differs from the Forever build or hotfix pin")
        db.row_factory = sqlite3.Row
        items = {row["ID"]: {field: row[column] for field, column in (
            ("inventory_type", "InventoryType"), ("level", "RequiredLevel"), ("item_level", "ItemLevel"),
            ("class", "ClassID"), ("subclass", "SubclassID"), ("classes", "AllowableClass"),
            ("races", "AllowableRace"), ("set", "ItemSet")) if row[column] is not None}
            for row in db.execute("""SELECT s.ID, s.InventoryType, s.RequiredLevel, s.ItemLevel, s.AllowableClass,
                s.AllowableRace, s.ItemSet, i.ClassID, i.SubclassID FROM ItemSparse s
                LEFT JOIN Item i ON i.ID = s.ID WHERE s.InventoryType > 0 ORDER BY s.ID""")}
        for row in db.execute("SELECT * FROM ItemXItemEffect ORDER BY ID"):
            if row["ItemID"] in items:
                items[row["ItemID"]].setdefault("effects", []).append([row["ID"], row["ItemEffectID"]])
        bonuses = bonus_effects(db, items)
        effect_ids = {effect for item in items.values() for _, effect in item.get("effects", [])}
        effect_ids.update(json.loads(row["Value"])[0] for rows in bonuses.values() for row in rows)
        effects = {row["ID"]: row for row in selected(db, "ItemEffect", "ID", effect_ids)}
        sets = {row["ID"]: {**dict(row), "bonuses": []} for row in db.execute("SELECT * FROM ItemSet ORDER BY ID")}
        for row in db.execute("SELECT * FROM ItemSetSpell ORDER BY ID"):
            sets.setdefault(row["ItemSetID"], {"bonuses": []})["bonuses"].append(dict(row))
        enchants = {row["ID"]: dict(row) for row in db.execute("SELECT * FROM SpellItemEnchantment ORDER BY ID")}
        placeholders = ",".join("?" for _ in ENCHANT_APPLICATIONS)
        for row in db.execute(f"""SELECT ID, SpellID, Effect, EffectMiscValue, EffectBasePointsF
                FROM SpellEffect WHERE Effect IN ({placeholders}) ORDER BY ID""", tuple(ENCHANT_APPLICATIONS)):
            enchant = json.loads(row["EffectMiscValue"])[0]
            if enchant > 0:
                enchants.setdefault(enchant, {}).setdefault("applications", []).append([
                    row["ID"], row["SpellID"], ENCHANT_APPLICATIONS[row["Effect"]], row["EffectBasePointsF"]])
        roots = {effect["SpellID"] for effect in effects.values()}
        roots.update(row["SpellID"] for record in sets.values() for row in record["bonuses"])
        for enchant in enchants.values():
            if "Effect" in enchant:
                roots.update(enchant_roots(enchant))
            roots.update(spell for _, spell, _, _ in enchant.get("applications", []))
        spells = spell_graph(db, roots)
        durations = {row["DurationIndex"] for spell in spells.values() for row in spell.get("misc", [])}
        ppm = {row["SpellProcsPerMinuteID"] for spell in spells.values() for row in spell.get("proc", [])}
        extras = {group: rows for group, table, column, keys in (
            ("durations", "SpellDuration", "ID", durations),
            ("ppm", "SpellProcsPerMinute", "ID", ppm),
            ("ppm_mods", "SpellProcsPerMinuteMod", "SpellProcsPerMinuteID", ppm))
            if (rows := selected(db, table, column, keys - {0}))}
    locked = [{"table": table, "rows": int(count), "key": key} for table, count, key in LOCKED_ROWS.findall(log)]
    if "Processing completed." not in log or "skipping" in log.lower():
        raise ValueError("The client export did not complete all selected tables")
    return {"version": VERSION, "source": {**source, "locked_rows": sorted(locked, key=lambda r: (r["table"], r["key"]))},
            "items": items, "item_effects": effects, "bonus_effects": bonuses, "sets": sets,
            "enchants": enchants, "spells": spells, **extras}


def save_index(index: dict, output: Path) -> None:
    sections = []
    for key, value in index.items():
        if isinstance(value, dict) and all(isinstance(identifier, int) for identifier in value):
            rows = [f'    "{identifier}": ' + json.dumps(row, sort_keys=True, ensure_ascii=False)
                    for identifier, row in sorted(value.items())]
            rendered = "{\n" + ",\n".join(rows) + "\n  }"
        else:
            rendered = json.dumps(value, sort_keys=True, ensure_ascii=False)
        sections.append(f'  "{key}": {rendered}')
    write_text(output, "{\n" + ",\n".join(sections) + "\n}\n")


def coverage(index: dict, catalog: set[str]) -> dict:
    items = index["items"]
    addon_only = catalog - items.keys()
    return {"client_items": len(items), "addon_items": len(catalog), "shared": len(catalog & items.keys()),
            "absent_from_addon": sorted(items.keys() - catalog, key=int), "absent_from_export": sorted(addon_only, key=int),
            "slots": dict(sorted(Counter(item["inventory_type"] for item in items.values()).items())),
            "items_with_effect_links": sum(bool(item.get("effects")) for item in items.values()),
            "items_with_set_membership": sum(bool(item.get("set")) for item in items.values()),
            "set_thresholds": sum(len(row["bonuses"]) for row in index["sets"].values()),
            "enchant_applications": dict(Counter(kind for row in index["enchants"].values()
                for _, _, kind, _ in row.get("applications", []))),
            "unresolved_spell_ids": sorted((spell for spell, row in index["spells"].items() if not row), key=int),
            "set_ids": len(index["sets"]), "enchant_ids": len(index["enchants"]), "spell_ids": len(index["spells"]),
            "locked_rows": index["source"]["locked_rows"]}


def reviewed_scope(index: dict) -> None:
    if index["version"] != VERSION or index["source"]["product"] != "wowf":
        raise ValueError("Expected a Forever gear effect index")


def related_effects(index: dict, item: dict) -> set[str]:
    effects = {str(effect) for _, effect in item.get("effects", [])}
    for bonus, _, _ in item.get("bonus_bindings", []):
        effects.update(str(json.loads(row["Value"])[0]) for row in index["bonus_effects"].get(str(bonus), []))
    return effects


def guide_scope(guides: dict, items: set[str], enchants: set[str]) -> list[dict]:
    scopes = defaultdict(set)
    for page in guides["sources"]:
        claims = [*page["claims"], *(row for outfit in page["outfits"] for row in outfit["items"])]
        for row in claims:
            identifier = str(row["item"])
            if identifier in items or enchants.intersection(map(str, row.get("enchants", []))):
                scopes[page["profile"], page["publisher"]].add(identifier)
    return [{"profile": profile, "publisher": publisher, "items": sorted(ids, key=int)}
            for (profile, publisher), ids in sorted(scopes.items())]


def compare_indexes(before: dict, after: dict, guides: dict) -> dict:
    """Find changes in equipment, linked spells, proc options, sets and enchants offline."""
    for index in (before, after):
        reviewed_scope(index)
    spell_changes = set(before["spells"]) | set(after["spells"])
    spell_changes = {int(spell) for spell in spell_changes if
                     spell_payload(before, {int(spell)}) != spell_payload(after, {int(spell)})}
    affected_items, affected_sets, affected_enchants = set(), set(), set()
    for identifier in before["sets"].keys() | after["sets"].keys():
        old, new = before["sets"].get(identifier, {}), after["sets"].get(identifier, {})
        if old != new or any(row["SpellID"] in spell_changes for row in new.get("bonuses", [])):
            affected_sets.add(identifier)
    for identifier in before["enchants"].keys() | after["enchants"].keys():
        old, new = before["enchants"].get(identifier, {}), after["enchants"].get(identifier, {})
        if old != new or ("Effect" in new and enchant_roots(new) & spell_changes
                          or any(spell in spell_changes for _, spell, _, _ in new.get("applications", []))):
            affected_enchants.add(identifier)
    for identifier in before["items"].keys() | after["items"].keys():
        old, new = before["items"].get(identifier, {}), after["items"].get(identifier, {})
        if old != new or str(new.get("set")) in affected_sets:
            affected_items.add(identifier)
            continue
        old_ids, new_ids = related_effects(before, old), related_effects(after, new)
        if old_ids != new_ids or any(before["item_effects"].get(effect) != after["item_effects"].get(effect)
            or (after["item_effects"].get(effect) or {}).get("SpellID") in spell_changes for effect in new_ids):
            affected_items.add(identifier)
    return {"before": before["source"]["build"], "after": after["source"]["build"],
            "hotfixes_changed": before["source"]["push_list_sha256"] != after["source"]["push_list_sha256"],
            "changed_spells": sorted(spell_changes), "affected_items": sorted(affected_items, key=int),
            "affected_sets": sorted(affected_sets, key=int), "affected_enchants": sorted(affected_enchants, key=int),
            "affected_rankings": guide_scope(guides, affected_items, affected_enchants),
            "locked_rows_changed": before["source"]["locked_rows"] != after["source"]["locked_rows"]}


def check_upstream(index: dict) -> dict:
    """Identify a stale export even if the CDN build number has not moved."""
    reviewed_scope(index)
    with urlopen(GAMEDATA_API, timeout=25) as response:
        revision = json.load(response)["sha"]
    if not re.fullmatch(r"[a-f0-9]{40}", revision):
        raise ValueError("Invalid Forever export revision")
    with urlopen(f"{GAMEDATA_RAW}{revision}/state.json", timeout=25) as response:
        state = json.load(response)
    with urlopen(f"{GAMEDATA_RAW}{revision}/hotfix-pushes.txt", timeout=25) as response:
        pushes = sha256(response.read()).hexdigest()
    before = index["source"]
    changed_build = state["version"] != before["build"]
    changed_hotfixes = pushes != before["push_list_sha256"]
    changed_exporter = state["forever"] != before["tool_revision"]
    return {"index_build": before["build"], "export_build": state["version"], "export_revision": revision,
            "pushes_sha256": pushes, "changed_build": changed_build, "changed_hotfixes": changed_hotfixes,
            "changed_exporter": changed_exporter, "requires_export": changed_build or changed_hotfixes or changed_exporter}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    build = sub.add_parser("build")
    for flag in ("database", "source", "log"):
        build.add_argument(f"--{flag}", required=True, type=Path)
    build.add_argument("--output", type=Path, default=INDEX)
    audit = sub.add_parser("coverage")
    audit.add_argument("--index", type=Path, default=INDEX)
    compare = sub.add_parser("compare")
    compare.add_argument("candidate", type=Path)
    compare.add_argument("--baseline", type=Path, default=INDEX)
    args = parser.parse_args()
    if args.command == "build":
        save_index(export_database(args.database, load_json(args.source), args.log.read_text()), args.output)
    elif args.command == "coverage":
        raw = load_json(FOREVER_CANONICAL_DIR / "guide_equipment.json")
        catalog = {str(row[0]) for row in raw["items"]}
        catalog.update(str(row["id"]) for row in load_json(FOREVER_CANONICAL_DIR / "comparison_item_stats.json")["items"])
        print(json.dumps(coverage(load_json(args.index), catalog), indent=2))
    else:
        guides = load_json(ROOT / "data/raw/forever-guides/recommendations.json")
        print(json.dumps(compare_indexes(load_json(args.baseline), load_json(args.candidate), guides), indent=2))


if __name__ == "__main__":
    main()
