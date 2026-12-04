"""Bind reviewed effect rules to exact hotfix-applied Forever declarations."""

from __future__ import annotations

from functools import lru_cache
from hashlib import sha256
from math import isclose
import re

from tools.forever import digest
from tools.forever_gear_effect_index import INDEX, VERSION, enchant_payload, item_payload
from tools.project import FOREVER_CANONICAL_DIR, ROOT, load_json


LEDGER = FOREVER_CANONICAL_DIR / "gear_effect_rules.json"
TRIGGERS = {0: "use", 1: "equip", 2: "chance on hit"}


def validate_evidence(entry: dict, sources: dict, payload: dict) -> None:
    if (entry["status"] not in {"verified", "bounded", "unmeasured"} or not entry["evidence"]
            or any(source not in sources for source in entry["evidence"])):
        raise ValueError("A reviewed gear effect lacks evidence")
    rule = entry["rule"]
    spell = payload["spells"][str(rule["spell_id"])]
    options = spell.get("proc", [])
    allowed_rows = {row["ID"] for record in payload["spells"].values() for row in record.get("effects", [])}
    if set(entry.get("verified_effect_rows", [])) - allowed_rows:
        raise ValueError("A verified effect row must belong to the exact Forever spell graph")
    if entry["status"] == "unmeasured":
        if (rule.get("rate_model") != "unknown_per_minute" or
                any(key in rule for key in ("chance", "ppm", "rates", "benchmark_chance", "nominal_ppm")) or
                "rate_evidence" in entry or "client" not in entry["evidence"] or not options or
                any(row["ProcChance"] != 100 or row["SpellProcsPerMinuteID"] for row in options)):
            raise ValueError("An unmeasured effect requires an undisclosed Forever rate")
        return
    rate = entry.get("rate_evidence", {})
    if (rate.get("product") != "wowf" or rate.get("kind") not in {"combat_log", "client_declaration"}
            or rate.get("source") not in entry["evidence"]):
        raise ValueError("An activation rule requires Forever combat observations or a client declaration")
    if rate["kind"] == "combat_log":
        return
    if rule.get("trigger") == "use":
        effect = payload["effect"]
        if (effect["CoolDownMSec"] == 1000 * rule["cooldown"]
                and effect["CategoryCoolDownMSec"] == 1000 * rule["shared_cooldown"]
                and effect["SpellCategoryID"] == rule.get("use_category", effect["SpellCategoryID"])):
            return
    elif "ppm" in rule:
        ppm_ids = {row["SpellProcsPerMinuteID"] for row in options}
        if any(row["ID"] in ppm_ids and isclose(row["BaseProcRate"], rule["ppm"]) for row in payload["ppm"]):
            return
    elif "chance" in rule:
        maximum = 100 * rule["chance"] * rule.get("chance_target_multiplier", 1)
        if (maximum < 100 or rule["trigger"] == "block") and any(isclose(row["ProcChance"], maximum) for row in options):
            return
    raise ValueError("The Forever client does not declare the reviewed activation rate")


def validate(index: dict, ledger: dict, client: str) -> None:
    if (index["version"] != VERSION or ledger["version"] != VERSION or index["source"]["product"] != "wowf"
            or ledger["product"] != "wowf" or index["source"]["build"] != client or ledger["build"] != client):
        raise ValueError("Reviewed gear effects require the exact Forever client build")
    for item, entry in ledger["items"].items():
        payload = item_payload(index, item, entry["item_effect_id"])
        effect = payload["effect"]
        rule = entry["rule"]
        if (effect["SpellID"] != rule["spell_id"] or effect["TriggerType"] != entry["trigger_type"]
                or not rule["label"].lower().startswith(TRIGGERS[entry["trigger_type"]] + ":")
                or str(rule.get("child_spell_id", rule["spell_id"])) not in payload["spells"]
                or not all(payload["spells"].values()) or digest(payload) != entry["client_digest"]):
            raise ValueError(f"Client effect or child spell changed for Forever item {item}")
        validate_evidence(entry, ledger["sources"], payload)
    for enchant, entry in ledger["enchants"].items():
        payload = enchant_payload(index, enchant)
        if (str(entry["rule"]["spell_id"]) not in payload["spells"] or not all(payload["spells"].values())
                or digest(payload) != entry["client_digest"]):
            raise ValueError(f"Client effect or child spell changed for Forever enchant {enchant}")
        validate_evidence(entry, ledger["sources"], payload)


@lru_cache(maxsize=1)
def ledger() -> dict:
    result = load_json(LEDGER)
    client = load_json(ROOT / "docs/internal/forever-api-builds.json")["live"]["build"]
    validate(load_json(INDEX), result, client)
    return result


def reviewed_item_rule(item: dict) -> dict | None:
    item_id = str(item.get("id"))
    if item.get("variant_id") not in {None, item_id}:
        return None
    entry = ledger()["items"].get(item_id)
    if not entry:
        return None
    rule = entry["rule"]
    trigger = TRIGGERS[entry["trigger_type"]]
    spell_ids = {int(match[1]) for lead in item.get("effect_leads", [])
                 if (match := re.match(rf"{trigger}: (\d+)\b", lead, re.I))}
    if spell_ids and rule["spell_id"] not in spell_ids:
        return None
    return {**rule, "key": sha256(rule["label"].encode()).hexdigest()[:16],
            "review": digest([entry["client_digest"], rule, entry["evidence"]])}


def reviewed_enchants() -> dict:
    from tools.forever_effect_benchmarks import compile_rule

    return {enchant: compile_rule({**entry["rule"], "key": sha256(str(enchant).encode()).hexdigest()[:16],
                                  "review": digest([entry["client_digest"], entry["rule"], entry["evidence"]])}, {})
            for enchant, entry in ledger()["enchants"].items()}
