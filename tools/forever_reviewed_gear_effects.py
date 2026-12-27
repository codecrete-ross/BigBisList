"""Bind reviewed effect rules to exact hotfix-applied Forever declarations."""

from __future__ import annotations

from copy import deepcopy
from functools import lru_cache
from hashlib import sha256
from math import ceil, floor, isclose
import re

from tools.forever import digest
from tools.forever_gear_effect_index import INDEX, VERSION, enchant_payload, item_payload, set_payload
from tools.project import FOREVER_CANONICAL_DIR, ROOT, load_json


LEDGER = FOREVER_CANONICAL_DIR / "gear_effect_rules.json"
TRIGGERS = {0: "use", 1: "equip", 2: "chance on hit"}
TARGET_FAMILY_MASK = {"undead": 32}
TARGET_STAT_AURAS = {102: "melee_attack_power", 131: "ranged_attack_power", 180: "spell_damage"}
RANGED_CONTAINER_WEAPONS = {2: (262148, ["Bow", "Crossbow"]), 3: (8, ["Gun"])}
TEMPORARY_STAT_AURAS = {(13, 126): "spell_damage", (135, 126): "healing_power",
                        (57, 0): "spell_crit_percent", (85, 0): "mp5"}


def item_reviews(entry: dict | None) -> tuple[dict, ...]:
    return (entry, *entry.get("additional_effects", ())) if entry else ()


def validate_temporary_weapon(entry: dict, payload: dict) -> None:
    enchant, spell = payload["enchant"], entry["rule"]["spell_id"]
    rule = entry["rule"]
    oil = rule["temporary_weapon"]
    application = payload["spells"][str(oil["application_spell_id"])]
    damage = payload["spells"][str(spell)]
    application_rows = [row for row in application["effects"]
                        if row["ID"] in entry["verified_applications"]]
    if (entry["rate_evidence"] != {"kind": "client_declaration", "product": "wowf", "source": "client"}
            or enchant["Effect_0"] != 1 or enchant["EffectArg_0"] != spell
            or not isclose(enchant["EffectPointsMin_0"], 100 * rule["chance"])
            or enchant["Duration"] != oil["duration_seconds"] or enchant["Charges"]
            or len(application_rows) != 1
            or [application_rows[0]["ID"], oil["application_spell_id"], "temporary",
                application_rows[0]["EffectBasePointsF"]] not in enchant["applications"]
            or not any(row["EquippedItemClass"] == 2 for row in application["equipment"])):
        raise ValueError("A temporary weapon enchant must match its Forever application and declared rate")
    declared, = application_rows
    row = next((row for row in damage["effects"] if row["ID"] == oil["damage_row"]), {})
    if (declared["Effect"] != 54 or declared["EffectMiscValue_0"] != enchant["ID"]
            or row.get("Effect") != 2 or row["EffectBasePointsF"] != oil["base_damage"]
            or row["Variance"] != oil["variance"] or row["EffectRealPointsPerLevel"] != oil["points_per_level"]
            or row["EffectBonusCoefficient"] != oil["spell_power_coefficient"]
            or not any(level["BaseLevel"] == 0 and level["MaxLevel"] == oil["max_level"] for level in damage["levels"])
            or not any(misc["SchoolMask"] == {"frost": 16, "shadow": 32}.get(rule["school"]) for misc in damage["misc"])
            or {declared["ID"], row["ID"]} != set(entry["verified_effect_rows"])
            or set(entry.get("situational_effect_rows", ())) - {effect["ID"] for effect in damage["effects"]}):
        raise ValueError("Temporary weapon damage must match the exact Forever damage and scaling rows")
    spread = oil["base_damage"] * oil["variance"] / 2
    scaling = oil["max_level"] * oil["points_per_level"]
    low = floor(floor(oil["base_damage"] - spread + 0.5) + scaling)
    high = ceil(floor(oil["base_damage"] + spread + 0.5) + scaling)
    if rule["amount"] != (low + high) / 2:
        raise ValueError("Temporary weapon damage differs from the capped Forever range")


def temporary_flat_stats(payload: dict, spell: int) -> tuple[dict, set[int]]:
    outcome = payload["spells"][str(spell)]
    durations = {row["ID"]: row["Duration"] for row in payload["durations"]}
    if (any(outcome.get(field) for field in ("targets", "classes", "aura_restrictions", "equipment"))
            or any(row["DurationIndex"] and durations.get(row["DurationIndex"]) != -1 for row in outcome.get("misc", []))
            or any(row["ProcTypeMask_0"] or row["ProcTypeMask_1"] or row["SpellProcsPerMinuteID"]
                   or row["ProcCharges"] or row["ProcCategoryRecovery"] for row in outcome.get("proc", []))):
        raise ValueError("Temporary enchant outcome has additional targeting, timing or trigger requirements")
    amounts, verified = {}, set()
    for row in outcome.get("effects", []):
        aura = row["EffectAura"]
        channel = TEMPORARY_STAT_AURAS.get((aura, row["EffectMiscValue_0"]))
        if (not channel or row["Effect"] != 6 or row["EffectBasePointsF"] <= 0
                or row["ImplicitTarget_0"] not in ({0, 1} if aura == 135 else {1})
                or row["EffectBonusCoefficient"] not in ({0, 1} if aura in {57, 135} else {0})
                or any(row[field] for field in ("ImplicitTarget_1", "EffectTriggerSpell", "EffectMiscValue_1",
                       "DifficultyID", "Variance", "EffectRealPointsPerLevel", "ScalingClass",
                       "EffectPointsPerResource", "BonusCoefficientFromAP",
                       *(f"EffectSpellClassMask_{part}" for part in range(4))))):
            raise ValueError("Temporary enchant aura is not a fixed Forever stat effect")
        amounts[channel] = amounts.get(channel, 0) + row["EffectBasePointsF"]
        verified.add(row["ID"])
    if "spell_damage" in amounts and amounts["spell_damage"] == amounts.get("healing_power"):
        amounts["spell_power"] = amounts.pop("spell_damage")
        del amounts["healing_power"]
    return amounts, verified


def validate_temporary_stats(entry: dict, payload: dict) -> None:
    enchant, rule = payload["enchant"], entry["rule"]
    temporary = rule["temporary_weapon"]
    spell = temporary["application_spell_id"]
    application = payload["spells"][str(spell)]
    rows, equipment = application.get("effects", []), application.get("equipment", [])
    if (entry["status"] != "verified" or "client" not in entry["evidence"]
            or len(rows) != 1 or len(equipment) != 1 or enchant["Condition_ID"] or enchant["ScalingClass"]
            or enchant["Charges"] or enchant["Duration"] != temporary["duration_seconds"]
            or enchant["Effect_1"] or enchant["Effect_2"]
            or any(enchant[f"EffectScalingPoints_{part}"] for part in range(3))):
        raise ValueError("Temporary stat enchant must match a fixed and weapon-restricted Forever application")
    row, = rows
    scope, = equipment
    if (row["Effect"] != 54 or row["EffectMiscValue_0"] != enchant["ID"]
            or row["EffectBasePointsF"] != temporary["duration_seconds"]
            or [row["ID"], spell, "temporary", row["EffectBasePointsF"]] not in enchant["applications"]
            or entry["verified_applications"] != [row["ID"]]
            or entry["verified_records"] != {"equipment": [scope["ID"]]}
            or scope["EquippedItemClass"] != 2
            or scope["EquippedItemInvTypes"] != temporary["inventory_mask"]
            or scope["EquippedItemSubclass"] != temporary["subclass_mask"]
            or not (temporary["inventory_mask"] or temporary["subclass_mask"])):
        raise ValueError("Temporary stat enchant application or weapon mask differs from Forever")
    if enchant["Effect_0"] == 2 and enchant["EffectArg_0"] == 0 and rule["spell_id"] == spell:
        amounts, rows = {"weapon_damage": enchant["EffectPointsMin_0"]}, set()
    elif enchant["Effect_0"] == 3 and enchant["EffectArg_0"] == rule["spell_id"]:
        amounts, rows = temporary_flat_stats(payload, rule["spell_id"])
    else:
        raise ValueError("Temporary stat enchant effect differs from Forever")
    if not amounts or amounts != rule["stats"] or rows | {row["ID"]} != set(entry["verified_effect_rows"]):
        raise ValueError("Temporary stat enchant amounts differ from the exact Forever rows")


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
    if set(map(str, rule.get("guardian_spells", ()))) - payload["spells"].keys():
        raise ValueError("A guardian outcome must belong to the exact Forever guardian spell graph")
    for field, records in entry.get("verified_records", {}).items():
        if set(records) - {row["ID"] for spell in payload["spells"].values() for row in spell.get(field, [])}:
            raise ValueError("A verified restriction must belong to the exact Forever spell graph")
    if rule.get("kind") == "temporary_stats":
        validate_temporary_stats(entry, payload)
        return
    if rule.get("temporary_weapon"):
        validate_temporary_weapon(entry, payload)
        return
    if rule.get("kind") == "ranged_container_haste":
        rows, equipment = spell.get("effects", []), spell.get("equipment", [])
        if (entry["status"] != "verified" or payload["effect"]["TriggerType"] != 1
                or "client" not in entry["evidence"] or len(rows) != 1 or len(equipment) != 1
                or any(row["ProcTypeMask_0"] or row["ProcTypeMask_1"] or row["SpellProcsPerMinuteID"] for row in options)):
            raise ValueError("A ranged container must match a passive Forever equip aura")
        row, restriction = rows[0], equipment[0]
        if (row["Effect"] != 6 or row["EffectAura"] != 557 or row["EffectTriggerSpell"]
                or row["EffectBasePointsF"] != rule["haste_percent"] or not 0 < rule["haste_percent"] <= 100
                or entry["verified_effect_rows"] != [row["ID"]]
                or restriction["EquippedItemClass"] != 2 or restriction["EquippedItemInvTypes"]
                or restriction["EquippedItemSubclass"] != rule["weapon_mask"]
                or entry["verified_records"] != {"equipment": [restriction["ID"]]}):
            raise ValueError("Ranged container haste or weapon restriction differs from the Forever aura")
        return
    if rule.get("kind") == "passive_stats" and rule.get("target_family"):
        mask = TARGET_FAMILY_MASK.get(rule["target_family"])
        rows = spell.get("effects", [])
        if (entry["status"] != "verified" or payload["effect"]["TriggerType"] != 1 or options
                or "client" not in entry["evidence"] or not rows or mask is None
                or set(entry["verified_effect_rows"]) != {row["ID"] for row in rows}
                or any(row["Effect"] != 6 or row["EffectAura"] not in TARGET_STAT_AURAS
                       or row["EffectMiscValue_0"] != mask or row["EffectTriggerSpell"] for row in rows)):
            raise ValueError("A target-stat rule must match the exact Forever passive")
        stats = {TARGET_STAT_AURAS[row["EffectAura"]]: row["EffectBasePointsF"] for row in rows}
        # Generic attack power prices both attack channels once.
        if stats.get("melee_attack_power") == stats.get("ranged_attack_power") and "melee_attack_power" in stats:
            stats["attack_power"] = stats.pop("melee_attack_power")
            stats.pop("ranged_attack_power")
        if len(rows) != len({row["EffectAura"] for row in rows}) or stats != rule["stats"]:
            raise ValueError("A target-stat rule must match the exact Forever amounts")
        return
    if rule.get("kind") == "mana_restore":
        child = rule["child_spell_id"]
        if (not any(row["EffectTriggerSpell"] == child and row["ID"] in entry["verified_effect_rows"]
                    for row in spell.get("effects", []))
                or not any(row["Effect"] == 30 and row["EffectMiscValue_0"] == 0
                    and row["EffectBasePointsF"] == rule["mana_amount"] and row["ID"] in entry["verified_effect_rows"]
                    for row in payload["spells"][str(child)].get("effects", []))):
            raise ValueError("A Mana restore rule must match the exact Forever energize child")
    if entry["status"] == "unmeasured":
        hidden_aura_rate = options and all(row["ProcChance"] == 100 and not row["SpellProcsPerMinuteID"]
                                           for row in options)
        hidden_item_rate = not options and payload.get("effect", {}).get("TriggerType") == 2
        if (rule.get("rate_model") != "unknown_per_minute" or
                any(key in rule for key in ("chance", "ppm", "rates", "benchmark_chance", "nominal_ppm")) or
                "rate_evidence" in entry or "client" not in entry["evidence"] or
                not (hidden_aura_rate or hidden_item_rate)):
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


def versioned_heal(entry: dict, version: dict, payload: dict) -> dict:
    changes = version["rule"]
    amount = changes["amounts"]["proc_hps"]
    spell = payload["spells"][str(entry["rule"]["spell_id"])]
    rows = [row for row in spell["effects"] if row["ID"] in entry["verified_effect_rows"]]
    if (entry["rule"]["kind"] != "instant" or entry["rule"]["trigger"] != "use"
            or set(changes) != {"amounts", "label"} or set(changes["amounts"]) != {"proc_hps"}
            or len(rows) != 1 or rows[0]["Effect"] != 10 or amount != rows[0]["EffectBasePointsF"]
            or rows[0]["EffectBonusCoefficient"] or rows[0]["EffectRealPointsPerLevel"]):
        raise ValueError("A build-specific healing amount must match the reviewed client spell")
    spread = amount * rows[0]["Variance"] / 2
    label = (f"Use: Heal your target for {round(amount - spread)} to {round(amount + spread)}."
             f" ({entry['rule']['cooldown'] // 60} Min Cooldown)")
    if changes["label"] != label:
        raise ValueError("A build-specific healing range must match the client spell variance")
    return {**entry, "client_digest": version["client_digest"], "rule": {**entry["rule"], **changes}}


def validate(index: dict, ledger: dict, client: str) -> None:
    if (index["version"] != VERSION or ledger["version"] != VERSION or index["source"]["product"] != "wowf"
            or ledger["product"] != "wowf" or index["source"]["build"] != client or ledger["build"] != client):
        raise ValueError("Reviewed gear effects require the exact Forever client build")
    prefix = "https://github.com/wowsims/forever/blob/"
    revisions = set(ledger.get("simulator_revisions", ()))
    if any(url.startswith(prefix) and (url[len(prefix):].partition("/")[0] not in revisions
                                      or not re.match(r"[0-9a-f]{40}/", url[len(prefix):]))
           for url in ledger["sources"].values()):
        raise ValueError("A simulator evidence link must use a registered Forever revision")
    for item, primary in ledger["items"].items():
        entries = item_reviews(primary)
        if len({entry["item_effect_id"] for entry in entries}) != len(entries):
            raise ValueError(f"Duplicate reviewed effect on Forever item {item}")
        for entry in entries:
            payload = item_payload(index, item, entry["item_effect_id"])
            versions = entry.get("build_overrides", {})
            if versions.keys() - {client, *ledger.get("compatible_builds", {})}:
                raise ValueError(f"An item effect version requires a reviewed Forever build for item {item}")
            if client in versions:
                entry = versioned_heal(entry, versions[client], payload)
            effect = payload["effect"]
            rule = entry["rule"]
            if (effect["SpellID"] != rule["spell_id"] or effect["TriggerType"] != entry["trigger_type"]
                    or not rule["label"].lower().startswith(TRIGGERS[entry["trigger_type"]] + ":")
                    or str(rule.get("child_spell_id", rule["spell_id"])) not in payload["spells"]
                    or not all(payload["spells"].values()) or digest(payload) != entry["client_digest"]):
                raise ValueError(f"Client effect or child spell changed for Forever item {item}")
            validate_evidence(entry, ledger["sources"], payload)
            if rule.get("kind") == "ranged_container_haste":
                container = index["items"][item]
                if (container["class"] != 11 or container["inventory_type"] != 18
                        or RANGED_CONTAINER_WEAPONS.get(container["subclass"]) != (rule["weapon_mask"], rule["weapon_types"])
                        or container["classes"] not in {-1, 4} or not entry.get("name")):
                    raise ValueError(f"Ranged container {item} lacks an exact Forever bag classification")
    for enchant, entry in ledger["enchants"].items():
        payload = enchant_payload(index, enchant)
        if version := entry.get("build_overrides", {}).get(client):
            rule = entry["rule"]
            if (not rule.get("temporary_weapon") or rule["kind"] != "damage"
                    or set(version) != {"client_digest", "spell_power_coefficient"}):
                raise ValueError(f"Invalid temporary enchant version for {enchant}")
            # Only the declared scaling changes. The entire live spell graph
            # and the previous coefficient must still match their reviews.
            oil = rule["temporary_weapon"]
            previous = deepcopy(payload)
            rows = [row for row in previous["spells"].get(str(rule["spell_id"]), {}).get("effects", [])
                    if row["ID"] == oil["damage_row"]]
            if len(rows) != 1:
                raise ValueError(f"Client effect or child spell changed for Forever enchant {enchant}")
            rows[0]["EffectBonusCoefficient"] = oil["spell_power_coefficient"]
            if digest(previous) != entry["client_digest"]:
                raise ValueError(f"Recheck historical oil effect for {enchant}")
            oil = {**oil, "spell_power_coefficient": version["spell_power_coefficient"]}
            entry = {**entry, "client_digest": version["client_digest"], "rule": {**rule, "temporary_weapon": oil}}
        bound = payload
        if entry["rule"].get("kind") == "temporary_stats":
            items = index.get("temporary_enchant_items", {}).get(enchant, [])
            application = entry["rule"]["temporary_weapon"]["application_spell_id"]
            if (not items or any(item["application_spell_id"] != application
                                or item["application_row"] not in entry["verified_applications"] for item in items)
                    or sorted({item["item_id"] for item in items}) != entry["item_ids"]):
                raise ValueError(f"Consumable application changed for Forever enchant {enchant}")
            bound = [payload, items]
        if (str(entry["rule"]["spell_id"]) not in payload["spells"] or not all(payload["spells"].values())
                or set(entry.get("verified_applications", [])) - {row[0] for row in payload["enchant"]["applications"]}
                or digest(bound) != entry["client_digest"]):
            raise ValueError(f"Client effect or child spell changed for Forever enchant {enchant}")
        validate_evidence(entry, ledger["sources"], payload)
    for identifier, entry in ledger.get("sets", {}).items():
        payload = set_payload(index, identifier)
        rows = {str(row["ID"]): row for row in payload["definition"]["bonuses"]}
        if (digest(payload) != entry["client_digest"] or not payload["members"] or set(entry["bonuses"]) != rows.keys()
                or set(entry["evidence"]) - ledger["sources"].keys()
                or not all(payload["spells"].values())):
            raise ValueError(f"Client threshold or spell graph changed for Forever set {identifier}")
        if prior := entry.get("previous_binding"):
            current = rows.get(str(prior["replacement"]))
            eligible = {int(build.rsplit(".", 1)[1]) for build in ledger.get("compatible_builds", {})}
            if (not current or current["Threshold"] != 6 or current["SpellID"] != 30772
                    or prior["spell_id"] != 14049 or str(prior["row"]) in rows
                    or not re.fullmatch(r"[a-f0-9]{64}", prior["client_digest"])
                    or not set(prior["builds"]) <= eligible or any(n >= 71427 for n in prior["builds"])):
                raise ValueError(f"Recheck historical set compatibility for Forever {identifier}")
        if earlier := entry.get("unpriced_previous"):
            eligible = {int(build.rsplit(".", 1)[1]) for build in ledger.get("compatible_builds", {})}
            if (entry.get("previous_binding") or earlier["bonus"] not in rows
                    or not re.fullmatch(r"[a-f0-9]{64}", earlier["client_digest"])
                    or earlier["client_digest"] == entry["client_digest"]
                    or not earlier["reason"] or not earlier["builds"] or not set(earlier["builds"]) <= eligible):
                raise ValueError(f"Invalid historical bonus for Forever set {identifier}")
        for bonus, review in entry["bonuses"].items():
            spell = rows[bonus]["SpellID"]
            if spell != review["spell_id"] or not any(key in review for key in ("stats", "resource", "timed", "situational", "unpriced")):
                raise ValueError(f"Invalid reviewed threshold {bonus} on Forever set {identifier}")
            if name := review.get("resource"):
                rule = ledger["set_resource_rules"][name]
                if rule["spell_id"] != spell or set(rule["child_spells"]) - {int(spell) for spell in payload["spells"]}:
                    raise ValueError(f"Invalid resource spell binding on Forever set {identifier}")
                if "mana_chance" in rule:
                    child, = rule["child_spells"]
                    options = payload["spells"][str(spell)]["proc"]
                    parent = payload["spells"][str(spell)]["effects"]
                    effects = payload["spells"][str(child)]["effects"]
                    mask = {"paid_cast": 81920, "white_attack": 68}.get(rule["event"])
                    if (mask is None or not any(row["ProcTypeMask_0"] == mask and not row["ProcTypeMask_1"]
                            and row["ProcChance"] == rule["mana_chance"] * 100 and not row["SpellProcsPerMinuteID"]
                            for row in options) or not any(row["EffectTriggerSpell"] == child for row in parent)
                            or not any(row["Effect"] == 30 and row["EffectMiscValue_0"] == 0
                                       and row["EffectBasePointsF"] == rule["mana"] for row in effects)):
                        raise ValueError(f"Invalid Mana chance binding on Forever set {identifier}")
            if name := review.get("timed"):
                rule = ledger["set_timed_rules"][name]
                child = rule["child_spell_id"]
                parent = payload["spells"][str(spell)]["effects"]
                buff = payload["spells"].get(str(child), {})
                effects = buff.get("effects", [])
                durations = {row["ID"]: row["Duration"] for row in payload["durations"]}
                measured = rule["rate_evidence"]
                if (rule["spell_id"] != spell or not any(row["EffectTriggerSpell"] == child for row in parent)
                        or {row["EffectAura"] for row in effects} != {13, 135} or len(effects) != 2
                        or any(row["EffectBasePointsF"] != rule["spell_power"] for row in effects)
                        or {durations[row["DurationIndex"]] for row in buff["misc"]} != {1000 * rule["duration"]}
                        or measured["product"] != "wowf" or measured["kind"] != "combat_log"
                        or measured["source"] not in entry["evidence"]):
                    raise ValueError(f"Invalid timed spell binding on Forever set {identifier}")


    scope = client_effect_scope(ledger)
    for build, proof in ledger.get("compatible_builds", {}).items():
        if (build == client or not re.fullmatch(r"1\.60\.\d+\.\d+", build)
                or proof["scope_sha256"] != scope
                or proof["target_export_revision"] != index["source"]["export_revision"]
                or proof["target_push_list_sha256"] != index["source"]["push_list_sha256"]
                or not re.fullmatch(r"[a-f0-9]{40}", proof["source_export_revision"])
                or not re.fullmatch(r"[a-f0-9]{64}", proof["source_push_list_sha256"])):
            raise ValueError(f"Recheck reviewed gear effect compatibility for Forever {build}")
    # An incomplete export can attest only the reviewed bindings. An
    # additional missing row or a different manifest requires another review.
    if index["source"].get("locked_rows") or ledger.get("partial_export_review"):
        review = ledger.get("partial_export_review", {})
        if (review.get("source_sha256") != digest(index["source"])
                or review.get("scope_sha256") != scope):
            raise ValueError("Recheck the scoped review of inaccessible Forever rows")


@lru_cache(maxsize=1)
def ledger() -> dict:
    result = load_json(LEDGER)
    client = load_json(ROOT / "docs/internal/forever-api-builds.json")["live"]["build"]
    validate(load_json(INDEX), result, client)
    return result


def client_effect_scope(rules: dict) -> str:
    evidence = {source: url for source, url in rules["sources"].items() if source != "client"}
    return digest({
        **{family: rules.get(family, {})
           for family in ("items", "sets", "enchants", "set_resource_rules", "set_timed_rules")},
        "evidence": evidence,
    })


def supported_effect_builds() -> list[int]:
    rules = ledger()
    return sorted(int(build.rsplit(".", 1)[-1]) for build in [rules["build"], *rules.get("compatible_builds", {})])


def reviewed_item_rules(item: dict) -> list[dict]:
    item_id = str(item.get("id"))
    if item.get("variant_id") not in {None, item_id}:
        return []
    result = []
    for entry in item_reviews(ledger()["items"].get(item_id)):
        rule = entry["rule"]
        trigger = TRIGGERS[entry["trigger_type"]]
        spell_ids = {int(match[1]) for lead in item.get("effect_leads", [])
                     if (match := re.match(rf"{trigger}: (\d+)\b", lead, re.I))}
        if not spell_ids or rule["spell_id"] in spell_ids:
            prepared = {**rule, "key": sha256(rule["label"].encode()).hexdigest()[:16],
                        "review": digest([entry["client_digest"], rule, entry["evidence"]])}
            if versions := entry.get("build_overrides"):
                prepared["build_overrides"] = {}
                for build, version in versions.items():
                    changes = version["rule"]
                    prepared["build_overrides"][int(build.rsplit(".", 1)[1])] = {
                        **changes, "key": sha256(changes["label"].encode()).hexdigest()[:16],
                        "review": digest([version["client_digest"], {**rule, **changes}, entry["evidence"]]),
                    }
            result.append(prepared)
    return result


def reviewed_ranged_containers() -> dict:
    entries = {item: entry for item, entry in ledger()["items"].items()
               if entry["rule"].get("kind") == "ranged_container_haste"}
    client = load_json(INDEX)["items"]
    return {item: {"id": int(item), "name": entry["name"], "slot": "Quiver", "level": client[item]["level"],
                   "stats": {}, "effects": [entry["rule"]["label"]],
                   **({"classes": ["Hunter"]} if client[item]["classes"] == 4 else {})}
            for item, entry in entries.items()}


def reviewed_enchants() -> dict:
    from tools.forever_effect_benchmarks import compile_rule

    def compile_enchant(enchant, entry, rule, binding):
        return compile_rule({**rule, "key": sha256(str(enchant).encode()).hexdigest()[:16],
                             "review": digest([binding, rule, entry["evidence"]])}, {})

    result = {}
    for enchant, entry in ledger()["enchants"].items():
        rule = entry["rule"]
        result[enchant] = compile_enchant(enchant, entry, rule, entry["client_digest"])
        for build, override in entry.get("build_overrides", {}).items():
            if build != ledger()["build"]:
                raise ValueError(f"Unverified temporary enchant version for {enchant}")
            oil = {**rule["temporary_weapon"], "spell_power_coefficient": override["spell_power_coefficient"]}
            result[enchant].setdefault("build_overrides", {})[int(build.rsplit(".", 1)[1])] = compile_enchant(
                enchant, entry, {**rule, "temporary_weapon": oil}, override["client_digest"])
    return result


@lru_cache(maxsize=1)
def reviewed_sets() -> dict:
    rules = ledger()
    index = load_json(INDEX)
    result = {}
    for identifier, entry in rules.get("sets", {}).items():
        payload = set_payload(index, identifier)
        name = payload["definition"]["Name_lang"]
        bonuses = []
        for row in sorted(payload["definition"]["bonuses"], key=lambda row: (row["Threshold"], row["ID"])):
            review = entry["bonuses"][str(row["ID"])]
            bonus = {key: review[key] for key in ("spell_id", "text", "stats", "situational") if key in review}
            if resource := review.get("resource"):
                bonus["resource_rule"] = rules["set_resource_rules"][resource]
                bonus["reason"] = ("Value depends on eligible actions and useful Mana"
                                   if "mana_chance" in bonus["resource_rule"]
                                   else "Value depends on useful Mana, Energy, and Rage restored")
            if timed := review.get("timed"):
                bonus["timed_rule"] = rules["set_timed_rules"][timed]
                bonus["reason"] = "Buff uptime depends on landed swings and Mana-paid casts"
            if unpriced := review.get("unpriced"):
                bonus["reason"] = unpriced
            bonus["pieces"] = row["Threshold"]
            bonuses.append(bonus)
        key = ",".join(map(str, payload["members"]))
        result[key] = {"key": key, "name": name, "members": payload["members"], "bonuses": bonuses,
                       "review": digest([entry, bonuses]),
                       **({"has_conditional_bonus": True} if any(
                           "timed_rule" in bonus or "mana_chance" in bonus.get("resource_rule", {})
                           for bonus in bonuses) else {})}
        # A spell can keep its ID while its aura changes. Preserve unaffected
        # thresholds and withhold the disputed effect only on the older builds.
        if prior := entry.get("unpriced_previous"):
            threshold = next(row["Threshold"] for row in payload["definition"]["bonuses"]
                             if str(row["ID"]) == prior["bonus"])
            earlier = [dict(pieces=threshold, spell_id=bonus["spell_id"], text=bonus["text"], reason=prior["reason"])
                       if bonus["pieces"] == threshold and bonus["spell_id"] == entry["bonuses"][prior["bonus"]]["spell_id"]
                       else bonus for bonus in bonuses]
            result[key]["previous"] = {**result[key], "bonuses": earlier, "review": digest([prior, earlier])}
            result[key]["previous_builds"] = prior["builds"]
        # The two reissued six-piece effects changed record IDs only.
        # Keep the old spell, display order and dependency digest on prior clients.
        if prior := entry.get("previous_binding"):
            version = dict(entry)
            del version["previous_binding"]
            version["client_digest"] = prior["client_digest"]
            version["bonuses"] = dict(entry["bonuses"])
            replacement = version["bonuses"].pop(str(prior["replacement"]))
            version["bonuses"][str(prior["row"])] = {**replacement, "spell_id": prior["spell_id"]}
            records = sorted(payload["definition"]["bonuses"], key=lambda row: (row["Threshold"], row["ID"]))
            original = [(prior["row"] if row["ID"] == prior["replacement"] else row["ID"], bonus)
                        for row, bonus in zip(records, bonuses, strict=True)]
            earlier = [{**bonus, "spell_id": prior["spell_id"]} if row == prior["row"] else bonus
                       for row, bonus in sorted(original, key=lambda pair: (pair[1]["pieces"], pair[0]))]
            result[key]["previous"] = {**result[key], "bonuses": earlier, "review": digest([version, earlier])}
            result[key]["previous_builds"] = prior["builds"]
    return result
