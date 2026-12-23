from __future__ import annotations

import argparse
from hashlib import sha256
import json
import sys
from pathlib import Path

if __package__ is None or __package__ == "":
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from tools.project import ADDON_DIR, ROOT, add_flavor_argument, dataset_json, lua_value, write_text
from tools.validate_data import validate_dataset
from tools.sources import summarize_sources


OUTPUT_PATH = ADDON_DIR / "Data.lua"
FOREVER_OUTPUT_PATH = ADDON_DIR / "DataForever.lua"
PUBLISHED_GEAR_OUTPUT_PATH = ADDON_DIR / "PublishedGearForever.lua"

SOURCE_FILTER_BY_CONTENT_TYPE = {
    "raid": "raid_drop",
    "heroic_dungeon": "heroic_dungeon_drop",
    "dungeon": "dungeon_drop",
    "other": "other_drop",
}

SOURCE_FILTER_ORDER = {
    "raid_drop": 1,
    "heroic_dungeon_drop": 2,
    "dungeon_drop": 3,
    "other_drop": 4,
    "quest": 10,
    "vendor": 11,
    "crafted": 12,
    "trade": 13,
    "pvp": 14,
    "token_turnin": 15,
    "taught_by_item": 16,
    "world_drop": 17,
    "unknown": 99,
}

ITEM_SCHEMA = [
    "id",
    "name",
    "quality",
    "binding",
    "boe",
    "inventory_slot",
    "source_summary",
    "wowhead_url",
    "acquisition_phase",
    "primary_source",
    "sources",
    "requirements",
    "tradeable",
]

ITEM_FALLBACK_SCHEMA = [
    "id",
    "name",
    "quality",
    "source_summary",
    "wowhead_url",
    "acquisition_phase",
    "primary_source",
    "sources",
    "requirements",
]

SOURCE_SCHEMA = [
    "type",
    "entity_id",
    "entity_name",
    "source_url",
    "zone",
    "location_area",
    "location_note",
    "content_type",
    "confidence",
    "count",
    "out_of",
    "drop_percent",
    "vendor_id",
    "price_copper",
    "purchase_quantity",
    "costs",
    "token_sources",
    "quest_id",
    "spell_id",
    "profession",
    "requirements",
    "difficulty",
    "recipe_sources",
    "side",
    "world_drop",
    "item_id",
    "quest_starter_sources",
    "raw_source_text",
    "token_count",
    "token_item_id",
    "token_name",
    "token_source_url",
    "quest_starter_item_id",
    "quest_starter_name",
    "quest_starter_relationship",
    "quest_starter_source_url",
    "available_from_phase",
    "available_until_phase",
    "tradeable",
    "activity_zones",
    "quest_steps",
    "destination",
    "attribution",
]

FOREVER_SOURCE_SCHEMA = SOURCE_SCHEMA + ["eligibility", "recipe_name", "reward_type", "repeatable", "market_observation"]

REQUIREMENT_SCHEMA = [
    "type",
    "scope",
    "raw_text",
    "confidence",
    "source_url",
    "profession",
    "reputation",
    "standing",
    "standing_rank",
    "skill",
    "spell_id",
    "spell_name",
    "specialization",
    "choices",
]

COST_SCHEMA = ["amount", "name", "currency_id", "item_id"]

USE_SCHEMA = [
    "class",
    "spec",
    "phase",
    "slot",
    "source_url",
    "item_id",
    "rank",
    "rank_label",
    "rank_group",
    "context",
    "note",
    "requirements",
    "content_phase",
    "guide_evidence",
]

GUIDE_EVIDENCE_SCHEMA = [
    "table_id", "guide_phase", "rating_phase", "original_rating", "grade",
    "conditions", "source_url", "content_phase", "table_heading",
]

GEM_SCHEMA = [
    "class",
    "spec",
    "phase",
    "id",
    "name",
    "context",
    "meta",
    "socket_category",
    "socket_color",
    "source_summary",
    "source_url",
    "quality",
    "requirements",
]

ENCHANT_SCHEMA = [
    "class",
    "spec",
    "phase",
    "id",
    "name",
    "type",
    "slot",
    "context",
    "source_summary",
    "source_url",
    "requirements",
    "taught_by",
    "formula_item_ids",
    "source_spell_id",
]

CONSUMABLE_SCHEMA = [
    "class",
    "spec",
    "phase",
    "category",
    "category_label",
    "items",
    "item_names",
    "item_categories",
    "relationship",
    "source_summaries",
    "source_url",
    "text",
    "requirements",
]

LEVELING_GEAR_SCHEMA = [
    "class",
    "spec",
    "level_min",
    "level_max",
    "level_label",
    "slot",
    "item_id",
    "rank",
    "category_label",
    "section",
    "source_note",
    "source_url",
    "requirements",
]

LEVELING_RECOMMENDATION_SCHEMA = [
    "class",
    "spec",
    "race",
    "level_min",
    "level_max",
    "level_band",
    "slot",
    "item_id",
    "variant_id",
    "rank",
    "context",
    "source_bucket",
    "score",
    "score_delta_pct",
    "reason_tags",
    "source_summary",
    "source_url",
    "requirements",
]

SOURCE_RECORD_SCHEMA = [
    "id",
    "name",
    "type",
    "source_summary",
    "source_url",
    "primary_source",
    "sources",
    "requirements",
    "binding",
    "boe",
    "tradeable",
]

ENCHANT_EFFECT_SCHEMA = [
    "id",
    "type",
    "name",
    "slot",
    "source_spell_id",
    "effect_ids",
    "source_url",
]


LEVELING_AVAILABILITY_SCHEMA = ["class", "spec", "faction", "race_id", "slot", "level_min", "level_max", "state", "reason"]

SCHEMAS = {
    "guide_evidence": GUIDE_EVIDENCE_SCHEMA,
    "item": ITEM_SCHEMA,
    "item_fallback": ITEM_FALLBACK_SCHEMA,
    "source": SOURCE_SCHEMA,
    "requirement": REQUIREMENT_SCHEMA,
    "cost": COST_SCHEMA,
    "use": USE_SCHEMA,
    "gem": GEM_SCHEMA,
    "enchant": ENCHANT_SCHEMA,
    "consumable": CONSUMABLE_SCHEMA,
    "leveling_gear": LEVELING_GEAR_SCHEMA,
    "leveling_recommendation": LEVELING_RECOMMENDATION_SCHEMA,
    "source_record": SOURCE_RECORD_SCHEMA,
    "enchant_effect": ENCHANT_EFFECT_SCHEMA,
}


def compact_list(values: list[dict], schema_name: str) -> list[list]:
    return [compact_record(value, schema_name) for value in values]


def compact_source(source: dict | None) -> list | None:
    if not source:
        return None
    return compact_record(source, "source")


def compact_requirements(requirements: list[dict] | None) -> list[list] | None:
    if not requirements:
        return None
    return compact_list(requirements, "requirement")


def compact_value(schema_name: str, key: str, value):
    if schema_name == "use" and key == "guide_evidence":
        if value and isinstance(value[0], int):
            return value
        return compact_list(value, "guide_evidence") if value else None
    if schema_name in {"item", "item_fallback", "source_record"}:
        if key == "primary_source":
            return compact_source(value)
        if key == "sources":
            return compact_list(value, "source") if value else None
        if key == "requirements":
            return compact_requirements(value)

    if schema_name == "source":
        if key in {"token_sources", "quest_starter_sources", "recipe_sources"}:
            return compact_list(value, "source") if value else None
        if key == "requirements":
            return compact_requirements(value)
        if key == "costs":
            return compact_list(value, "cost") if value else None

    if schema_name in {"use", "gem", "enchant", "consumable", "leveling_gear", "leveling_recommendation"} and key == "requirements":
        return compact_requirements(value)

    return value


def compact_record(record: dict, schema_name: str) -> list:
    schema = LEVELING_AVAILABILITY_SCHEMA if schema_name == "leveling_availability" else SCHEMAS[schema_name]
    if schema_name == "cost" and "amount" not in record and "quantity" in record:
        record = {**record, "amount": record["quantity"]}
    if schema_name == "source" and any(field in record for field in ("eligibility", "reward_type", "repeatable", "market_observation")):
        schema = FOREVER_SOURCE_SCHEMA
    elif schema_name == "leveling_recommendation" and "faction" in record:
        schema = schema + ["faction", "race_id", "variant_name", "random_suffix_id"]
    elif schema_name == "leveling_gear" and "faction" in record:
        schema = schema + ["race", "faction", "race_id", "variant_id", "variant_name", "random_suffix_id"]
    compacted = [
        compact_value(schema_name, key, record[key]) if key in record else None
        for key in schema
    ]
    while compacted and compacted[-1] is None:
        compacted.pop()
    return compacted


def source_filter_key(item: dict) -> str:
    source = item.get("primary_source") or next(iter(item.get("sources") or []), None)
    if not source:
        return "unknown"

    source_type = source.get("type") or "unknown"
    content_type = source.get("content_type")
    if source_type == "drop" or content_type:
        return SOURCE_FILTER_BY_CONTENT_TYPE.get(content_type, "other_drop")
    return source_type


def add_zone(zones: set[str], zone: str | None) -> None:
    if zone:
        zones.add(zone)


def add_zones_from_source(zones: set[str], source: dict | None, include_drop_zone: bool) -> None:
    if not source:
        return
    if source.get("type") != "drop" or include_drop_zone:
        add_zone(zones, source.get("zone"))
        for zone in source.get("activity_zones", []):
            add_zone(zones, zone)
    if source.get("type") == "token_turnin":
        for token_source in source.get("token_sources") or []:
            add_zone(zones, token_source.get("zone"))
    if source.get("type") == "quest":
        for starter_source in source.get("quest_starter_sources") or []:
            add_zone(zones, starter_source.get("zone"))


def item_zones(item: dict) -> set[str]:
    zones: set[str] = set()
    add_zones_from_source(zones, item.get("primary_source"), True)
    for source in item.get("sources") or []:
        add_zones_from_source(zones, source, False)
    return zones


def source_filter_sort_key(value: str) -> tuple[int, str]:
    return SOURCE_FILTER_ORDER.get(value, 50), value


def build_runtime_lookups(items: list[dict]) -> dict:
    source_types = sorted({source_filter_key(item) for item in items}, key=source_filter_sort_key)
    zones = sorted({zone for item in items for zone in item_zones(item)})
    tooltip_aliases = []

    for item in items:
        aliases = []
        seen = set()
        for source in item.get("sources") or []:
            for starter_source in source.get("quest_starter_sources") or []:
                starter_id = starter_source.get("quest_starter_item_id")
                if starter_id and starter_id not in seen:
                    seen.add(starter_id)
                    aliases.append(starter_id)
        if aliases:
            tooltip_aliases.append([item["id"], aliases])

    return {
        "source_types": source_types,
        "zones": zones,
        "tooltip_aliases": tooltip_aliases,
    }


def build_uses(bis_lists: list[dict], evidence_pool: list[list] | None = None) -> list[list]:
    uses = []
    evidence_ids = {}
    for row in bis_lists:
        for item in row["items"]:
            use = {
                "class": row["class"],
                "spec": row["spec"],
                "phase": row["phase"],
                "slot": row["slot"],
                "source_url": row["source_url"],
                "content_phase": row.get("content_phase"),
                **item,
            }
            if evidence_pool is not None and item.get("guide_evidence"):
                references = []
                for evidence in compact_list(item["guide_evidence"], "guide_evidence"):
                    key = json.dumps(evidence, ensure_ascii=False, separators=(",", ":"))
                    if key not in evidence_ids:
                        evidence_pool.append(evidence)
                        evidence_ids[key] = len(evidence_pool)
                    references.append(evidence_ids[key])
                use["guide_evidence"] = references
            uses.append(compact_record(use, "use"))
    return uses


def build_item_fallbacks(items: list[dict], item_stats: list[dict], leveling_recommendations: list[dict]) -> list[dict]:
    full_item_ids = {item["id"] for item in items}
    needed_ids = {
        row["item_id"]
        for row in leveling_recommendations
        if row.get("item_id") not in full_item_ids
    }
    stats_by_id = {item["id"]: item for item in item_stats}
    fallbacks = []

    for item_id in sorted(needed_ids):
        item = stats_by_id.get(item_id)
        if not item:
            continue
        fallbacks.append({
            "id": item_id,
            "name": item.get("name"),
            "quality": item.get("quality"),
            "source_summary": item.get("source_summary"),
            "wowhead_url": item.get("wowhead_url"),
            "acquisition_phase": item.get("acquisition_phase") or item.get("phase"),
            "primary_source": item.get("primary_source"),
            "sources": item.get("sources"),
            "requirements": item.get("requirements"),
        })

    return fallbacks


def merge_forever_leveling_rows(base: list[dict], supplemental: list[dict]) -> list[dict]:
    """Shared items retain reviewed routes from both independently audited families."""
    merged = {row["id"]: dict(row) for row in base}
    fact_fields = ("name", "slot", "inventory_slot", "required_level", "item_level", "armor_type", "weapon_subtype",
                   "weapon_speed", "dps", "armor", "stats", "restrictions", "effect_stats", "equip_effects",
                   "use_effects", "set_bonuses", "sockets", "max_equipped")
    def route_base_identity(source):
        if source.get("type") == "trade":
            # Alliance and Horde price tables are distinct trade venues, not
            # conflicting faction claims about a single drop or vendor.
            market = source.get("market_observation", {}).get("market")
            return ("trade", source.get("item_id"), market or source.get("source_url"))
        keys = ("quest_id", "entity_id", "vendor_id", "spell_id", "item_id")
        if not any(source.get(key) for key in keys):
            return None
        return tuple(source.get(key) for key in ("type", *keys, "zone", "content_type", "difficulty", "profession"))
    def quest_branch(source):
        return tuple(sorted({step["quest_id"] for step in source.get("quest_steps", [])
                             if step.get("kind") == "prerequisite"}))
    def recipe_branch(source):
        # A shared craft can be learned from different faction vendors. Keep
        # their access paths separate; faction eligibility is still compared
        # for observations about the same named recipe supplier.
        return tuple(sorted(json.dumps(route_base_identity(child), separators=(",", ":"))
                            for child in source.get("recipe_sources", [])))
    def route_identity(source):
        identity = route_base_identity(source)
        if identity is not None and source.get("type") == "quest":
            # The same reward quest can have separately reviewed faction
            # entry chains, with different acquisition minimums.
            return (*identity, quest_branch(source))
        if identity is not None and source.get("type") == "crafted":
            return (*identity, recipe_branch(source))
        return identity
    def check_route_eligibility(left, right, item_id):
        def eligibility(rule):
            return {key: sorted(value) if isinstance(value, list) else value
                    for key, value in rule.items() if key != "basis"}
        if (left.get("side") != right.get("side") or
                (left.get("eligibility") and right.get("eligibility")
                 and eligibility(left["eligibility"]) != eligibility(right["eligibility"]))):
            raise ValueError(f"Conflicting approved Forever route eligibility for item {item_id}")
        def requirement_gates(source):
            keys = ("type", "scope", "profession", "skill", "reputation", "standing", "standing_rank",
                    "spell_id", "specialization", "choices")
            return sorted(json.dumps({key: sorted(row[key]) if isinstance(row[key], list) else row[key]
                                      for key in keys if key in row}, sort_keys=True, separators=(",", ":"))
                          for row in source.get("requirements", [])
                          if row.get("type") in {"profession", "profession_specialization", "recipe_known",
                                                 "reputation", "faction_choice"})
        if requirement_gates(left) != requirement_gates(right):
            raise ValueError(f"Conflicting approved Forever route requirements for item {item_id}")
        for family in ("recipe_sources", "token_sources", "quest_starter_sources"):
            for child in right.get(family, []):
                identity = route_identity(child)
                match = next((row for row in left.get(family, [])
                              if identity is not None and route_identity(row) == identity), None)
                if match is not None:
                    check_route_eligibility(match, child, item_id)
    for row in supplemental:
        previous = merged.get(row["id"])
        if previous is None:
            merged[row["id"]] = dict(row)
            continue
        for key in fact_fields:
            if previous.get(key) is not None and row.get(key) is not None and previous[key] != row[key]:
                raise ValueError(f"Conflicting approved Forever {key} for item {row['id']}")
        combined = {**previous, **row}
        sources = []
        for source in row.get("sources", []) + previous.get("sources", []):
            identity = route_identity(source)
            existing = next((candidate for candidate in sources if identity is not None and route_identity(candidate)==identity),None)
            if existing is None and source.get("type") == "quest" and identity is not None:
                for candidate in sources:
                    if (route_base_identity(candidate) == route_base_identity(source)
                            and (not quest_branch(candidate) or not quest_branch(source))):
                        # An older route without its prerequisite chain cannot
                        # become an unrestricted alternative to a reviewed one.
                        raise ValueError(f"Ambiguous approved Forever quest branch for item {row['id']}")
            if existing is None and source.get("type") == "crafted" and identity is not None:
                for candidate in sources:
                    if (route_base_identity(candidate) == route_base_identity(source)
                            and (not recipe_branch(candidate) or not recipe_branch(source))):
                        raise ValueError(f"Ambiguous approved Forever recipe access for item {row['id']}")
            if existing is not None:
                check_route_eligibility(existing, source, row["id"])
                # Prefer the leveling route's explicit eligibility over an
                # older representation of that same acquisition route.
                continue
            if source not in sources:
                sources.append(source)
        if sources:
            combined["sources"] = sources
            combined["primary_source"] = sources[0]
            combined["source_summary"] = summarize_sources(sources)
        merged[row["id"]] = combined
    return [merged[key] for key in sorted(merged)]


def forever_items(items: list[dict], item_stats: list[dict], *, include_route_catalog=True) -> tuple[list[dict], list[dict]]:
    from tools.forever_comparison import reviewed_guide_items, reviewed_source_items
    from tools.project import FOREVER_CANONICAL_DIR

    for name, key in (("leveling_items", "items"), ("leveling_item_stats", "item_stats")):
        if (FOREVER_CANONICAL_DIR / (name + ".json")).is_file():
            rows = dataset_json("forever", name)[key]
            if key == "items":
                items = merge_forever_leveling_rows(items, rows)
            else:
                item_stats = merge_forever_leveling_rows(item_stats, rows)
    if (FOREVER_CANONICAL_DIR / "guide_item_reviews.json").is_file():
        extra_items, extra_stats = reviewed_guide_items(dataset_json("forever", "guide_item_reviews")["items"])
        existing = {item["id"] for item in items}
        items = sorted([*items, *(item for item in extra_items if item["id"] not in existing)], key=lambda item: item["id"])
        item_stats = sorted([*item_stats, *(item for item in extra_stats if item["id"] not in existing)], key=lambda item: item["id"])
    if (FOREVER_CANONICAL_DIR / "guide_source_reviews.json").is_file():
        source_items = reviewed_source_items(dataset_json("forever", "guide_source_reviews"), dataset_json("forever", "guide_equipment"))
        items = merge_forever_leveling_rows(items, source_items)
    if include_route_catalog and (FOREVER_CANONICAL_DIR / "guide_routes.json").is_file():
        from tools.forever_guide_routes import add_catalog_routes
        items = add_catalog_routes(items, dataset_json("forever", "guide_routes"), dataset_json("forever", "guide_equipment"))
    return items, item_stats


def build_data(flavor: str) -> dict:
    def document(name: str) -> dict:
        return dataset_json(flavor, name)

    def optional_rows(name: str) -> list:
        if flavor == "forever" and name not in {"leveling_gear", "leveling_recommendations"}:
            return []
        return document(name)[name]

    classes = document("classes")["classes"]
    phase_document = document("phases")
    phases = phase_document["phases"]
    items = document("items")["items"]
    item_stats = document("item_stats")["item_stats"]
    if flavor == "forever":
        items, item_stats = forever_items(items, item_stats)
    bis_lists = document("bis_lists")["lists"]
    gems = optional_rows("gems")
    gem_sources = optional_rows("gem_sources")
    enchants = optional_rows("enchants")
    enchant_sources = optional_rows("enchant_sources")
    enchant_effects = optional_rows("enchant_effects")
    consumables = optional_rows("consumables")
    leveling_gear = optional_rows("leveling_gear")
    leveling_recommendations = optional_rows("leveling_recommendations")
    availability_data = {}
    if flavor == "forever":
        from tools.forever_comparison import compile_comparison_data
        from tools.forever_scoring import reviewed_runtime_model
        from tools.project import FOREVER_CANONICAL_DIR
        availability_rows = (document("leveling_availability")["leveling_availability"]
                             if (FOREVER_CANONICAL_DIR / "leveling_availability.json").is_file() else [])
        rules = document("leveling_rules")
        comparisons = compile_comparison_data(item_stats)
        availability_data = {
            "stat_rank": comparisons,
            "leveling_availability": compact_list(availability_rows, "leveling_availability"),
            "leveling_availability_rules": {
                "common_slots": rules["common_slots"], "races": rules["races"],
                "spec_policies": {key: {field: value[field] for field in ("slots", "slot_min_levels", "slot_max_levels") if field in value}
                                  for key, value in rules["spec_policies"].items()},
            },
        }
        character_scoring = reviewed_runtime_model()
        if character_scoring:
            availability_data["character_scoring"] = character_scoring
        from tools.forever_published_gear import REVIEW, SNAPSHOT, compile_published_gear
        if (ROOT / REVIEW).is_file() and (ROOT / SNAPSHOT).is_file():
            availability_data["published_gear"] = compile_published_gear(ROOT, comparisons, items)
    overrides = document("overrides")["overrides"]
    manifest = document("scrape_manifest")
    lookups = build_runtime_lookups(items)
    item_fallbacks = build_item_fallbacks(items, item_stats, leveling_recommendations)
    guide_evidence = []
    uses = build_uses(bis_lists, guide_evidence)

    data = {
        "format": 2,
        "schemas": ({**SCHEMAS, "source": FOREVER_SOURCE_SCHEMA,
                     "leveling_availability": LEVELING_AVAILABILITY_SCHEMA,
                     "leveling_gear": LEVELING_GEAR_SCHEMA + ["race", "faction", "race_id", "variant_id", "variant_name", "random_suffix_id"],
                     "leveling_recommendation": LEVELING_RECOMMENDATION_SCHEMA + ["faction", "race_id", "variant_name", "random_suffix_id"]}
                    if flavor == "forever" else SCHEMAS),
        "meta": {
            "addon": "Big BiS List",
            "data_version": "seed-0.1.0",
            "parser_version": manifest["parser_version"],
            "item_count": len(items),
            "slot_list_count": len(bis_lists),
            "use_count": sum(len(row["items"]) for row in bis_lists),
            "gem_count": len(gems),
            "enchant_count": len(enchants),
            "consumable_count": len(consumables),
            "leveling_gear_count": len(leveling_gear),
            "leveling_recommendation_count": len(leveling_recommendations),
            "item_fallback_count": len(item_fallbacks),
            "override_count": len(overrides),
            **({"flavor": flavor, "level_cap": 60, "supports_leveling": True} if flavor == "forever" else {}),
        },
        "classes": classes,
        "phases": phases,
        "active_schedule": phase_document.get("active_schedule"),
        "phase_schedules": phase_document.get("schedules", {}),
        "items": compact_list(items, "item"),
        "item_fallbacks": compact_list(item_fallbacks, "item_fallback"),
        "item_class_restrictions": {
            item["id"]: sorted(set(item["restrictions"]["classes"]))
            for item in item_stats if item.get("restrictions", {}).get("classes")
        },
        **({"item_eligibility": {item["id"]: {"min_level": item.get("required_level"),
                "classes": item.get("restrictions", {}).get("classes", []),
                "races": item.get("restrictions", {}).get("races", [])} for item in item_stats}}
           if flavor == "forever" else {}),
        "uses": uses,
        "guide_evidence": guide_evidence,
        "gems": compact_list(gems, "gem"),
        "gem_sources": compact_list(gem_sources, "source_record"),
        "enchants": compact_list(enchants, "enchant"),
        "enchant_sources": compact_list(enchant_sources, "source_record"),
        "enchant_effects": compact_list(enchant_effects, "enchant_effect"),
        "consumables": compact_list(consumables, "consumable"),
        "leveling_gear": compact_list(leveling_gear, "leveling_gear"),
        "leveling_recommendations": compact_list(leveling_recommendations, "leveling_recommendation"),
        **availability_data,
        "source_types": lookups["source_types"],
        "zones": lookups["zones"],
        "tooltip_aliases": lookups["tooltip_aliases"],
    }
    if flavor == "forever":
        by_item, by_profile = {}, {}
        for offset, row in enumerate(leveling_recommendations, 1):
            by_item.setdefault(row["item_id"], []).append(offset)
            by_profile.setdefault(row["class"], {}).setdefault(row["spec"], []).append(offset)
        alias_ids = dict(lookups["tooltip_aliases"])
        use_positions = {field: offset for offset, field in enumerate(SCHEMAS["use"])}
        uses_by_phase = {}
        for phase in phases:
            phase_key = phase["key"]
            all_uses, tooltip_uses, by_spec, by_list = {}, {}, {}, {}
            for offset, row in enumerate(uses, 1):
                def field(name):
                    position = use_positions[name]
                    return row[position] if position < len(row) else None
                list_key, content = field("phase"), field("content_phase")
                if list_key == "PR" and content and content != phase_key:
                    continue
                item, class_name, spec = field("item_id"), field("class"), field("spec")
                all_uses.setdefault(item, []).append(offset)
                for key in [item, *alias_ids.get(item, [])]:
                    tooltip_uses.setdefault(key, []).append(offset)
                by_spec.setdefault(class_name, {}).setdefault(spec, []).append(offset)
                by_list.setdefault(class_name, {}).setdefault(spec, {}).setdefault(list_key, []).append(offset)
            uses_by_phase[phase_key] = [all_uses, tooltip_uses, by_spec, by_list]
        data["runtime_indexes"] = {
            "guide_core": core_guide_pages(leveling_recommendations, comparisons, character_scoring),
            "items": {row["id"]: offset for offset, row in enumerate(items, 1)},
            "item_fallbacks": {row["id"]: offset for offset, row in enumerate(item_fallbacks, 1)},
            "leveling_by_item": by_item,
            "leveling_by_profile": by_profile,
            "uses_by_phase": uses_by_phase,
        }
    return data


def core_guide_pages(recommendations, model, character_scoring=None):
    """Small, independently usable pages of reviewed, fixed-stat leveling rewards."""
    from functools import lru_cache
    from math import floor

    from tools.forever_scoring import swap_score

    profiles, pages, interned = {}, [], {}

    @lru_cache(maxsize=None)
    def reference_context(name, level):
        scenario = character_scoring["profiles"][name]["scenarios"]["leveling"]
        weights = scenario["weights"]
        for purpose in scenario["purpose_models"]:
            if purpose["id"] == "damage" and purpose["scope"] == "dungeon":
                weights = purpose["weights"]
                scenario = {**scenario, **{key: purpose[key] for key in ("enemy_level_delta", "expertise_curve")}}
                if "intellect_crit" in purpose:
                    scenario["intellect_crit"] = purpose["intellect_crit"]
                break
        weights = next(values for low, high, values in weights if low <= level <= high)
        policy = model["profiles"][name]["leveling"]
        if (not model.get("feral_uses_weapon_dps") and policy.get("weapon_style") == "feral"
                and level >= policy.get("form_level", 60)):
            weights = {key: value for key, value in weights.items() if key != "dps"}
        for start, damage, speed in reversed(scenario["reference_weapons"]):
            if start <= level:
                scenario = {**scenario, "isolated_swing_damage": damage, "isolated_swing_seconds": speed}
                break
        return weights, scenario

    @lru_cache(maxsize=None)
    def reference_score(name, level, slot, item_id, actor):
        weights, scenario = reference_context(name, level)
        item = character_scoring["items"]["leveling"][str(item_id)]
        position = {"Main Hand": 16, "One Hand": 16, "Two Hand": 16,
                    "Off Hand": 17, "Ranged": 18, "Trinket": 13}.get(slot, 1)
        points, _ = swap_score({position: item}, weights, [], {}, scenario, race_id=actor, level=level)
        return floor(points * 10000 + .5) / 10000

    for offset, row in enumerate(recommendations, 1):
        if row.get("variant_id") or row["source_bucket"] not in {
            "dungeon_drop", "other_drop", "quest", "vendor", "crafted", "token_turnin"
        }:
            continue
        profile = "/".join(row[field] for field in ("class", "spec", "race", "faction"))
        name = row["class"] + "/" + row["spec"]
        actor = None
        if character_scoring and str(row["item_id"]) in character_scoring["items"]["leveling"]:
            _, scenario = reference_context(name, max(1, row["level_min"]))
            actor = next((int(key) for key, names in scenario["personas"].items()
                          if names == [row["race"], row["faction"]]), None)
            if not any(rule["race_id"] == actor for rule in scenario.get("racial_scaling", [])):
                actor = 0
        levels = profiles.setdefault(profile, {})
        for level in range(row["level_min"], row["level_max"] + 1):
            points = (reference_score(name, level, row["slot"], row["item_id"], actor)
                      if actor is not None else row.get("score", 0))
            if points <= 0:
                continue
            by_route = levels.setdefault(level, {})
            key = (row["slot"], row["source_bucket"])
            candidate = (points, -row["item_id"], -offset)
            if key not in by_route or candidate > by_route[key]:
                by_route[key] = candidate
    directory = {}
    for profile, levels in sorted(profiles.items()):
        refs = []
        for level in range(1, 60):
            page = tuple(-entry[2] for _, entry in sorted(levels.get(level, {}).items()))
            if page not in interned:
                pages.append(list(page))
                interned[page] = len(pages)
            refs.append(interned[page])
        directory[profile] = refs
    name_field = model["item_fields"].index("name")
    names = sorted(model["items"], key=lambda key: (model["items"][key][name_field].lower(), key))
    return {"pages": pages, "profiles": directory, "names": names}


def compact_lua(value) -> str:
    from tools.project import lua_string

    if isinstance(value, list):
        return "{" + ",".join(map(compact_lua, value)) + "}"
    if isinstance(value, dict):
        return "{" + ",".join(f"[{lua_string(str(key))}]={compact_lua(value[key])}" for key in sorted(value)) + "}"
    return lua_value(value)


def pack_leveling_recommendations(data: dict) -> None:
    """Keep archive history accessible by item without allocating a table per row."""
    rows = data["leveling_recommendations"]
    names = data["schemas"]["leveling_recommendation"]
    columns = {}
    for index, key in enumerate(names):
        dictionary, ids, positions = [], {}, []
        for row in rows:
            value = row[index] if len(row) > index else None
            if value is None:
                positions.append(0)
                continue
            identity = compact_lua(value)
            if identity not in ids:
                dictionary.append(value)
                ids[identity] = len(dictionary)
            positions.append(ids[identity])
        if not dictionary:
            continue
        width = max(1, (len(dictionary).bit_length() + 5) // 6)
        digits = "".join(chr(48 + ((value >> shift) & 63)) for value in positions
                         for shift in range(6 * (width - 1), -1, -6))
        columns[key] = [width, digits, dictionary]
    data["runtime_indexes"]["recommendation_columns"] = columns
    data["leveling_recommendations"] = []


def render_spec_guides() -> str:
    from tools.forever_spec_guides import compile_spec_guides

    guides = compile_spec_guides()
    rows = [f"    [{compact_lua(name)}] = {compact_lua(guide)}," for name, guide in sorted(guides.items())]
    return "\n".join(["BigBiSListData.forever_spec_guides = {", *rows, "}", ""])


def render_published_gear(gear: dict) -> str:
    lines = ["-- Generated by tools/generate_lua.py; do not edit by hand.", "BigBiSListData.published_gear = {"]
    for key, value in sorted(gear.items()):
        if key == "profiles":
            lines.append('    ["profiles"] = {')
            lines.extend(f"        [{compact_lua(cls)}] = {compact_lua(specs)}," for cls, specs in sorted(value.items()))
            lines.append("    },")
        else:
            lines.append(f"    [{compact_lua(key)}] = {compact_lua(value)},")
    lines.extend(("}", ""))
    # Discovery feeds search and raid browsing. Keep Guide compiler inputs and published
    # recommendation signatures stable across independent catalog refreshes.
    from tools.forever_discovery import CATALOG, search_index
    from tools.forever_raid_progression import compile_progression
    catalog = json.loads((ROOT / CATALOG).read_text(encoding="utf8"))
    review = json.loads((ROOT / CATALOG).with_name("raid_progression.json").read_text(encoding="utf8"))
    records = search_index(catalog)
    from tools.forever_raid_guides import compile_guides, corroborate_drops, read_snapshot
    snapshot = read_snapshot()
    guides = compile_guides(snapshot)
    from tools.forever_raid_guides import reviewed_acquisitions
    tier = compile_progression(catalog, review)
    tier["acquisitions"] = reviewed_acquisitions(guides)
    corroborate_drops(snapshot, catalog, tier, records)
    from tools.forever_acquisition import build as acquisition_index
    acquisition_index(ROOT, snapshot, catalog, tier, guides, records)
    discovery = compact_lua({key: row for key, row in records.items()
                             if key.split(":")[0] not in review.get("quarantine", {})})
    tier["guides"] = guides
    progression = compact_lua(tier)
    revision = sha256((discovery + progression).encode()).hexdigest()
    return ("\n".join(lines) + render_spec_guides()
            + f"BigBiSListData.runtime_indexes.raid = {progression}\n"
            + f"BigBiSListData.runtime_indexes.discovery = {discovery}\n"
            + f'BigBiSListData.runtime_indexes.discovery_revision = "{revision}"\n')


def render_lua(flavor: str, data: dict | None = None) -> str:
    data = data if data is not None else build_data(flavor)
    if flavor == "forever":
        pack_leveling_recommendations(data)
        encoded = json.dumps({key: data[key] for key in ("stat_rank", "items", "item_fallbacks", "item_eligibility",
                                                          "phases", "phase_schedules", "leveling_availability_rules")},
                             ensure_ascii=False, separators=(",", ":"), sort_keys=True).encode("utf-8")
        data["runtime_indexes"]["guide_signature"] = sha256(encoded).hexdigest()
        lines = ["-- Generated by tools/generate_lua.py; do not edit by hand.", "BigBiSListData = {"]
        for key, value in sorted(data.items()):
            if key == "published_gear":
                continue
            if isinstance(value, list):
                lines.append(f'    ["{key}"] = {{')
                lines.extend("        " + compact_lua(row) + "," for row in value)
                lines.append("    },")
            else:
                if key == "runtime_indexes":
                    lines.append(f'    ["{key}"] = {compact_lua(value)},')
                else:
                    lines.append(f'    ["{key}"] = {lua_value(value, 4)},')
        lines.extend(("}", "local index = BigBiSListData.runtime_indexes",
                      "index.item_records = BigBiSListData.items",
                      "index.fallback_records = BigBiSListData.item_fallbacks",
                      "index.leveling_records = BigBiSListData.leveling_recommendations",
                      "index.use_records = BigBiSListData.uses",
                      "index.guide_core.data = BigBiSListData.stat_rank",
                      "index.guide_core.items = BigBiSListData.stat_rank.items",
                      "BigBiSListData.stat_rank.slot_key_items = BigBiSListData.stat_rank.items", ""))
        return "\n".join(lines)
    return "\n".join(
        [
            "-- Generated by tools/generate_lua.py; do not edit by hand.",
            "BigBiSListData = " + lua_value(data),
            "",
        ]
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Generate deterministic BigBiSListData Lua.")
    add_flavor_argument(parser)
    parser.add_argument("--check", action="store_true", help="Fail if the generated output differs from Data.lua.")
    parser.add_argument("--lua", help="Lua 5.1 executable for compiling the Forever Guide index")
    args = parser.parse_args(argv)

    result = validate_dataset(args.flavor)
    if not result.ok:
        for error in result.errors:
            print(f"validation error: {error}", file=sys.stderr)
        return 1

    output_path = FOREVER_OUTPUT_PATH if args.flavor == "forever" else OUTPUT_PATH
    data = build_data(args.flavor)
    published = render_published_gear(data["published_gear"]) if "published_gear" in data else None
    enhancements = None
    if args.flavor == "forever":
        from tools.forever_enhancement_catalog import (
            CANONICAL, FACTS, MANIFEST, OUTPUT as ENHANCEMENT_OUTPUT, REVIEW,
            render as compile_enhancements, render_lua as render_enhancements, verify_catalog,
        )
        from tools.project import load_json

        if (ROOT / CANONICAL).is_file():
            catalog = compile_enhancements(ROOT, ROOT / FACTS, ROOT / REVIEW)
            errors = verify_catalog(catalog, load_json(ROOT / MANIFEST)["enhancement_guide_sources"])
            if errors or catalog != load_json(ROOT / CANONICAL):
                for error in errors:
                    print(f"validation error: {error}", file=sys.stderr)
                print(f"{ROOT / CANONICAL} needs regeneration", file=sys.stderr)
                return 1
            enhancements = render_enhancements(catalog)
    rendered = render_lua(args.flavor, data)
    if args.check:
        if not output_path.is_file():
            print(f"{output_path} does not exist", file=sys.stderr)
            return 1
        existing = output_path.read_text(encoding="utf-8").replace("\r\n", "\n")
        if existing != rendered:
            print(f"{output_path} is not up to date", file=sys.stderr)
            return 1
        if published is not None and (not PUBLISHED_GEAR_OUTPUT_PATH.is_file()
                or PUBLISHED_GEAR_OUTPUT_PATH.read_text(encoding="utf-8") != published):
            print(f"{PUBLISHED_GEAR_OUTPUT_PATH} is not up to date", file=sys.stderr)
            return 1
        if enhancements is not None and (not (ROOT / ENHANCEMENT_OUTPUT).is_file()
                or (ROOT / ENHANCEMENT_OUTPUT).read_text(encoding="utf-8") != enhancements):
            print(f"{ROOT / ENHANCEMENT_OUTPUT} is not up to date", file=sys.stderr)
            return 1
        if args.flavor == "forever":
            from tools.forever_guide_index import OUTPUT, check_index

            if not check_index():
                print(f"{OUTPUT} is not up to date.", file=sys.stderr)
                return 1
        print(f"{output_path} is up to date.")
        return 0

    write_text(output_path, rendered)
    print(f"Wrote {output_path}")
    if published is not None:
        write_text(PUBLISHED_GEAR_OUTPUT_PATH, published)
        print(f"Wrote {PUBLISHED_GEAR_OUTPUT_PATH}")
    if enhancements is not None:
        write_text(ROOT / ENHANCEMENT_OUTPUT, enhancements)
        print(f"Wrote {ROOT / ENHANCEMENT_OUTPUT}")
    if args.flavor == "forever":
        from tools.forever_guide_index import check_index, compile_index, find_lua51

        if not check_index():
            lua = find_lua51(args.lua)
            if not lua:
                parser.error("A working Lua 5.1 executable is required for the Forever Guide index")
            compile_index(lua)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
