"""Compile the reviewed candidate pools and evaluate Forever gear swaps."""
from __future__ import annotations

from collections import defaultdict
import math
import re
from pathlib import Path

from tools.forever import SOURCE_CHILDREN, digest, eligible, has_review, numeric, roster, scoring_profiles, valid_source
from tools.forever_comparison import normalized_item_stats, reference_profiles
from tools.forever_effect_benchmarks import policy as effect_policy, preset
from tools.forever_item_effects import VERSION as ITEM_EFFECT_VERSION, attach_rules, resolve_spell_leads, set_catalog, unresolved_lines
from tools.forever_leveling import eligibility_allows, eligible_item
from tools.forever_reviewed_gear_effects import reviewed_enchants, supported_effect_builds
from tools.forever_mechanics import snapshot_path
from tools.forever_sources import check_evidence_refs, evidence_index, evidence_ref, source_provider
from tools.project import FOREVER_CANONICAL_DIR, dataset_json, load_json
from tools.recommend_leveling import materialized_items, slot_matches
from tools.forever_stats import (SCHOOL_DAMAGE, hit_points, marginal_points, normalized_stats, profile_scenario,
                                 published_build_review, spell_rotation_weights, weight_review)
from tools.forever_compatibility import profile_build_tuning, supported_builds, supported_profile_builds


VERSION = "forever-character-scoring-2"
MODES = ("leveling", "pre_raid")
SCENARIO_FIELDS = {"weights", "caps", "conversions", "evidence", "terrain", "target_family",
                   "effect_expectations", "effect_state_observations"}
EFFECT_METRICS = {"per_minute", "uses", "seconds", "events_per_minute", "uptime", "useful_fraction",
                  "target_fraction", "mana_per_minute", "damage_factor", "weapon_slot", "cooldown_model",
                  "applicable", "evidence", "use_signature"}


def scenario_effect_inputs(settings: dict, items: dict, name: str) -> dict:
    expectations = settings.get("effect_expectations", {})
    exact_rules = set()
    for key, item_expectations in expectations.items():
        item = items.get(key)
        rules = {rule["key"]: rule for rule in attach_rules(item or {}).get("effect_rules", [])}
        for rule_id, observed in item_expectations.items():
            rule = rules.get(rule_id)
            if not rule or set(observed) - EFFECT_METRICS or not observed.get("evidence"):
                raise ValueError(f"Missing exact item effect or observation provenance for {name}/{key}/{rule_id}")
            if ("applicable" in observed and type(observed["applicable"]) is not bool
                    or observed.get("cooldown_model") not in {None, "poisson"}
                    or observed.get("weapon_slot", 16) not in {16, 17}
                    or ("uses" in observed and (not numeric(observed.get("seconds")) or observed["seconds"] <= 0))
                    or ("use_signature" in observed and not isinstance(observed["use_signature"], str))):
                raise ValueError(f"Invalid item effect observation for {name}/{key}/{rule_id}")
            for metric, value in observed.items():
                if metric not in {"cooldown_model", "applicable", "evidence", "use_signature"}:
                    if not numeric(value) or value < 0 or (metric in {"uptime", "useful_fraction", "target_fraction"} and value > 1):
                        raise ValueError(f"Invalid {metric} for {name}/{key}/{rule_id}")
            if rule["kind"] == "timed_stats":
                exact_rules.add((key, rule_id))

    states = settings.get("effect_state_observations", {})
    for signature, combinations in states.items():
        effects = signature.split("|")
        if effects != sorted(set(effects)) or len(effects) < 2 or not settings.get("evidence"):
            raise ValueError(f"Invalid joint item effect scope for {name}")
        if not all(re.fullmatch(r"(?:[1-9]|1[0-8]):[^|]+:[a-f0-9]{16}", key)
                   and tuple(key.partition(":")[2].rsplit(":", 1)) in exact_rules for key in effects):
            raise ValueError(f"Unknown timed effect in joint state for {name}")
        active_states = set()
        total = 0.0
        for state in combinations:
            active = tuple(sorted(state["active"]))
            fraction = state["fraction"]
            if not active or len(active) != len(set(active)) or not set(active) <= set(effects) or active in active_states:
                raise ValueError(f"Invalid or duplicate active effect state for {name}")
            if not numeric(fraction) or not 0 <= fraction <= 1:
                raise ValueError(f"Invalid effect state probability for {name}")
            active_states.add(active)
            total += fraction
        if not active_states or total > 1 + 1e-9:
            raise ValueError(f"Joint effect states exceed available combat time for {name}")
    fields = {key: settings[key] for key in SCENARIO_FIELDS - {"weights"} if key in settings}
    if expectations:
        fields["item_effect_version"] = ITEM_EFFECT_VERSION
    return fields


def validate_scenario(settings: dict, name: str) -> None:
    if set(settings) - SCENARIO_FIELDS:
        raise ValueError(f"Unknown scenario override for {name}")
    if not all(numeric(value) for value in settings.get("weights", {}).values()):
        raise ValueError(f"Invalid stat weight for {name}")
    if not all(numeric(value) and value >= 0 for value in settings.get("caps", {}).values()):
        raise ValueError(f"Invalid stat cap for {name}")
    if any(not entry.get("from_stat") or not entry.get("stat") or not numeric(entry.get("factor"))
           or entry.get("condition") not in {None, "shield"} for entry in settings.get("conversions", [])):
        raise ValueError(f"Invalid stat conversion for {name}")


def operation_applies(operation: dict, rank: int, level: int, shield: bool, two_hand: bool) -> bool:
    condition = operation.get("condition")
    return (rank > 0 and operation.get("min_level", 1) <= level <= operation.get("max_level", 60)
            and (not condition or condition == "shield" and shield or condition == "two_hand" and two_hand))


def add_agility(stats: dict, scenario: dict, level: int, amount: float) -> None:
    conversion = scenario["agility_conversion"]
    share = scenario["crit_shares"].get("physical", 0)
    cat_power = conversion.get("cat_attack_power", 0) if level >= conversion.get("cat_level", 61) else 0
    stats["crit_percent"] += amount * conversion["crit"][level - 1] / 10_000 * share
    melee_stat = "melee_attack_power" if conversion.get("separate_melee_ap") else "attack_power"
    stats[melee_stat] += amount * (conversion["attack_power"] + cat_power)
    stats["ranged_attack_power"] += amount * conversion["ranged_attack_power"]
    stats["armor"] += amount * conversion["armor"]


def scale_school_damage(coefficients: dict, schools: list[str], multiplier: float) -> None:
    """A school modifier also changes the generic damage spent on that school."""
    change = 0
    for school in schools:
        previous = coefficients.get(school, 0)
        if previous:
            coefficients[school] = previous * multiplier
            change += coefficients[school] - previous
    if change:
        for stat in ("spell_damage", "spell_power"):
            if coefficients.get(stat):
                coefficients[stat] += change


def resource_set_stats(rule: dict, scenario: dict, level: int, loadout: dict) -> dict:
    bench = scenario.get("effect_benchmark", {})
    all_events = scenario.get("gear_effect_events", {})
    events = all_events.get(rule["spell_id"], all_events.get(str(rule["spell_id"]), {}))
    if "mana_chance" in rule:
        if bench.get("class") != rule["class"]:
            return {}
        if rule["event"] == "paid_cast":
            count = (sum(cast["per_minute"] for cast in events["casts"]
                         if cast.get("costs_mana") and not cast.get("weapon_ability")) if "casts" in events
                     else bench.get("casts", 0) + bench.get("helpful_casts", 0))
        else:
            periods = (loadout.get(hand, {}).get("stats", {}).get("weapon_speed") for hand in (16, 17))
            melee = sum(60 * bench.get("melee", 0) / period for period in periods if period)
            ranged = loadout.get(18, {}).get("stats", {}).get("weapon_speed")
            count = (events.get("landed_white_swings", melee)
                     + events.get("auto_shots", 60 * bench.get("ranged", 0) / ranged if ranged else 0))
        useful = events.get("useful_mana", scenario.get("useful_mana", 1))
        return {"mp5": rule["mana"] * rule["mana_chance"] * count * useful / 12}
    period = events.get("paw_period")
    if period is None and level >= scenario.get("form_min_level", 10):
        period = scenario.get("form_attack_period")
    event_price = 0.0
    if "casts" in events:
        for cast in events["casts"]:
            if (cast["spell_id"] not in rule["excluded_casts"] and (cast.get("costs_mana") or cast.get("damaging"))
                    and not cast.get("weapon_ability")):
                seconds = max(rule["min_cast_seconds"], cast.get("seconds", 0))
                event_price += cast["per_minute"] * min(1, seconds * rule["mana_ppm"] / 60)
    elif bench.get("role") in {"caster", "healer"}:
        event_price = (bench["casts"] + bench.get("helpful_casts", 0)) * rule["min_cast_seconds"] * rule["mana_ppm"] / 60
    result = {"mp5": rule["mana"] * event_price * events.get("useful_mana", scenario.get("useful_mana", 1)) / 12}
    if period:
        swings = events.get("landed_white_swings", 60 * bench.get("melee", 0) / period)
        incoming = events.get("landed_incoming_white_swings", bench.get("struck", 0))
        seconds = scenario.get("fight_seconds", 0)
        ticks = sum(max(0, 1 - tick / seconds) if seconds > 0 else 1 for tick in range(1, rule["energy_tick_count"] + 1))
        result["energy_per_minute"] = (rule["energy_each_tick"] * ticks * swings * min(1, period * rule["energy_ppm"] / 60)
                                       * events.get("useful_energy", int(period <= 1)))
        result["rage_per_minute"] = rule["rage"] * incoming * rule["rage_chance"] * events.get("useful_rage", int(period > 1))
    return result


def set_buff_stats(rule: dict, scenario: dict, main_hand: dict) -> dict:
    bench = scenario.get("effect_benchmark", {})
    if bench.get("class") != rule["class"]:
        return {}
    spell = rule["spell_id"]
    bounds = scenario.get("proc_rate_bounds", {})
    bound = bounds.get(spell, bounds.get(str(spell), scenario.get("proc_rate_bound")))
    ppm = rule["ppm_range"][bound - 1] if bound else rule["ppm"]
    all_events = scenario.get("gear_effect_events", {})
    events = all_events.get(spell, all_events.get(str(spell), {}))
    period = main_hand.get("stats", {}).get("weapon_speed") or scenario.get("isolated_swing_seconds")
    rate = 0.0
    if period:
        swings = events.get("landed_main_hand_swings", 60 * bench.get("melee", 0) / period)
        rate = swings * min(1, ppm * period / 60)
    if "casts" in events:
        for cast in events["casts"]:
            if cast.get("costs_mana") and not cast.get("weapon_ability"):
                seconds = max(rule["min_cast_seconds"], cast.get("seconds", 0))
                rate += cast["per_minute"] * min(1, ppm * seconds / 60)
    else:
        rate += (bench.get("casts", 0) + bench.get("helpful_casts", 0)) * ppm * rule["min_cast_seconds"] / 60
    fight, hazard = scenario.get("fight_seconds", 0), rate / 60
    if hazard == 0:
        return {"spell_power": 0}
    window = min(fight, rule["duration"]) if fight > 0 else rule["duration"]
    uptime = -math.expm1(-hazard * window)
    if fight > 0:
        uptime = (window - uptime / hazard + (fight - window) * uptime) / fight
    return {"spell_power": rule["spell_power"] * uptime}


def base_loadout(loadout: dict[int, dict] | list[dict], weights: dict, operations: list[dict], ranks: dict,
                 scenario: dict, race_id: int | None, level: int, bonus_stats: dict,
                 breakdown: dict | None = None) -> tuple[float, dict]:
    stats, sets, procs = defaultdict(float), defaultdict(int), []
    tooltip_sets = {}
    gear = loadout if isinstance(loadout, dict) else {}
    items = gear.values() if isinstance(loadout, dict) else loadout
    shield = any(item.get("shield") for item in items)
    two_hand = gear.get(16, {}).get("slot") == "Two Hand"
    offhand_dps = gear.get(17, {}).get("stats", {}).get("dps", 0)
    offhand_factor = scenario.get("offhand_dps_factor", 1)
    for item in items:
        for key, value in normalized_stats(item["stats"]).items():
            stats[key] += value
        if item.get("set_id"):
            sets[item["set_id"]] += 1
        if group := item.get("effect_set"):
            sets[group["key"]] += 1
            tooltip_sets[group["key"]] = (group, item.get("set_id"))
        procs.extend(item.get("procs", []))
    stats["dps"] -= offhand_dps * (1 - offhand_factor)
    stats["weapon_speed"] = gear.get(16, {}).get("stats", {}).get("weapon_speed", 0)
    for key, value in bonus_stats.items():
        stats[key] += value
    for bonus in scenario.get("sets", []):
        if sets[bonus["set_id"]] >= bonus["pieces"]:
            for key, value in bonus["stats"].items():
                stats[key] += value
    for key, (group, legacy_id) in tooltip_sets.items():
        for bonus in group["bonuses"]:
            legacy = legacy_id and any(b["set_id"] == legacy_id and b["pieces"] == bonus["pieces"] for b in scenario.get("sets", []))
            if sets[key] >= bonus["pieces"] and not legacy:
                values = bonus.get("stats", {})
                if "resource_rule" in bonus:
                    values = resource_set_stats(bonus["resource_rule"], scenario, level, gear)
                elif "timed_rule" in bonus:
                    values = set_buff_stats(bonus["timed_rule"], scenario, gear.get(16, {}))
                for stat, value in values.items():
                    stats[stat] += value
    bonus_hit = bonus_stats.get("spell_hit_percent", 0)
    if bonus_hit and (bench := scenario.get("effect_benchmark")):
        outside = stats["spell_hit_percent"] - bonus_hit + stats["hit_percent"]
        stats["spell_hit_percent"] -= max(0, bonus_hit - max(0, bench["spell_hit_cap"] - outside))
    for proc in procs:
        events = scenario.get("events_per_minute", {}).get(proc["trigger"], 0)
        rate = min(events * proc["chance"], proc.get("max_per_minute", events))
        for key, value in proc["stats"].items():
            stats[key] += value * min(1, rate * proc["duration"] / 60)
    if scenario.get("form_attack_period") and level >= scenario.get("form_min_level", 10):
        stats["attack_power"] += stats["feral_attack_power"]
    flat_damage = stats["weapon_damage"]
    if flat_damage:
        main_speed = stats["weapon_speed"] or scenario.get("isolated_swing_seconds", 2.6)
        stats["dps"] += flat_damage / main_speed
        off_speed = gear.get(17, {}).get("stats", {}).get("weapon_speed", 0)
        if off_speed:
            stats["dps"] += flat_damage / off_speed * offhand_factor
        ranged = gear.get(18, {}).get("stats", {})
        if ranged.get("ranged_dps") or scenario.get("effect_benchmark", {}).get("role") == "ranged":
            stats["ranged_dps"] += flat_damage / (ranged.get("weapon_speed") or 2.8)
    for racial in scenario.get("racial_scaling", []):
        if racial["race_id"] == race_id:
            stats[racial["stat"]] *= racial["multiplier"]
    for conversion in scenario.get("conversions", []):
        if conversion.get("condition") != "shield" or shield:
            stats[conversion["stat"]] += stats[conversion["from_stat"]] * conversion["factor"]
    specific_crit = {"spell": "spell_crit_percent", "physical": "physical_crit_percent"}.get(scenario.get("crit_domain"))
    if not scenario.get("crit_shares") and scenario.get("effect_benchmark", {}).get("role") in {"melee", "tank"}:
        stats[specific_crit or "crit_percent"] += stats["melee_crit_percent"]
    if shares := scenario.get("crit_shares"):
        for channel, share in shares.items():
            stats["crit_percent"] += stats[channel + "_crit_percent"] * share
            stats["haste_percent"] += stats[channel + "_haste_percent"] * share
    elif specific_crit and specific_crit not in weights:
        stats["crit_percent"] += stats[specific_crit]
    converts_agility = "agility_conversion" in scenario
    agility_scale = 1.0
    intellect_crit = scenario.get("intellect_crit")
    intellect_crit_rate = intellect_crit[level - 1] / 10_000 * scenario["crit_shares"].get("spell", 0) if intellect_crit else 0
    if not scenario.get("hit_curves") and scenario.get("crit_domain") == "spell" and "spell_hit_percent" not in weights:
        stats["hit_percent"] += stats["spell_hit_percent"]

    caps = scenario.get("caps", {})
    talent_stats = defaultdict(float, scenario.get("reference_bonuses", {}))
    coefficients = dict(weights)
    for operation in operations:
        rank = scenario.get("reference_ranks", {}).get(str(operation["entry"]), 0)
        if not rank or not operation.get("min_level", 1) <= level <= operation.get("max_level", 60):
            continue
        factor = operation.get("reference_factors", operation["factors"])[rank - 1]
        if operation["kind"] == "convert":
            for stat in operation["stats"]:
                source = operation["from_stat"]
                coefficients[source] = coefficients.get(source, 0) - factor * coefficients.get(stat, 0)
        elif operation["kind"] in {"scale", "efficiency"}:
            if schools := operation.get("schools"):
                scale_school_damage(coefficients, schools, 1 / (1 + factor))
            for stat in operation["stats"]:
                value = coefficients.get(stat, 0)
                coefficients[stat] = value / (1 + factor) if operation["kind"] == "scale" else value * (1 + factor)
                if converts_agility and stat == "agility" and operation["kind"] == "scale":
                    agility_scale /= 1 + factor

    if converts_agility:
        coefficients["agility"] = 0
        if scenario["agility_conversion"].get("separate_melee_ap"):
            coefficients["melee_attack_power"] = (weights.get("attack_power", 0)
                                                   - weights.get("ranged_attack_power", 0))
        if stats["agility"]:
            add_agility(stats, scenario, level, stats["agility"] * agility_scale)

    def value(points: dict | None = None) -> float:
        total = 0.0
        for stat, weight in coefficients.items():
            contribution = 0.0
            if weight and not (scenario.get("shield_block") and stat == "block_percent"):
                cap = caps.get(stat, float("inf"))
                effective = stats[stat]
                if stat == "crit_percent" and intellect_crit_rate:
                    effective += stats["intellect"] * intellect_crit_rate
                amount = min(effective + talent_stats[stat], cap) - min(talent_stats[stat], cap)
                if stat == "hit_percent" and scenario.get("hit_curves"):
                    amount = hit_points(stats, scenario["hit_curves"], level, talent_stats, scenario.get("enemy_level_delta"))
                if stat == "expertise" and scenario.get("expertise_curve"):
                    amount = marginal_points(stats[stat], talent_stats[stat], scenario["expertise_curve"])
                contribution = amount * weight
            total += contribution
            if points is not None:
                points[stat] = contribution
        if scenario.get("shield_block"):
            contribution = 0.0
            if shield and not scenario.get("no_blocks"):
                chance = max(0, min(100, stats["block_percent"] + talent_stats["block_percent"]))
                block_value = max(0, stats["block_value"] + talent_stats["block_value"])
                contribution = chance * block_value / 55 * coefficients.get("block_percent", 5)
            total += contribution
            if points is not None:
                points["block_percent"] = contribution
        return total

    explanations = {}
    for operation in operations:
        rank = ranks.get(operation["entry"], 0)
        reference_rank = scenario.get("reference_ranks", {}).get(str(operation["entry"]), 0)
        active = operation_applies(operation, rank, level, shield, two_hand)
        referenced = reference_rank > 0 and operation.get("min_level", 1) <= level <= operation.get("max_level", 60)
        if not active and not referenced:
            continue
        factor = operation["factors"][rank - 1] if active else 0
        reference = operation.get("reference_factors", operation["factors"])[reference_rank - 1] if referenced else 0
        basis = value()
        if schools := operation.get("schools"):
            scale_school_damage(coefficients, schools, 1 + factor)
        for stat in operation["stats"]:
            if operation["kind"] == "convert":
                stats[stat] += stats[operation["from_stat"]] * factor
            elif operation["kind"] == "add":
                talent_stats[stat] += factor - reference
            elif operation["kind"] == "efficiency":
                stats[stat] /= 1 + factor
            elif operation["kind"] == "offhand_damage":
                stats[stat] += offhand_dps * offhand_factor * ((1 + factor) / (1 + reference) - 1)
            else:
                if converts_agility and stat == "agility":
                    add_agility(stats, scenario, level, stats[stat] * factor * agility_scale)
                stats[stat] *= 1 + factor
        explanations[operation["entry"]] = explanations.get(operation["entry"], 0) + value() - basis
    return value(breakdown), explanations


def effective_activations(rule: dict, observation: dict, loadout: dict, position: int) -> float | None:
    if "uses" in observation and observation.get("seconds", 0) > 0:
        return 60 * observation["uses"] / observation["seconds"]
    if "per_minute" in observation:
        return observation["per_minute"]
    if "events_per_minute" not in observation:
        return None
    chance = rule.get("chance")
    speed = loadout[position]["stats"].get("weapon_speed")
    if "ppm" in rule and speed:
        chance = min(1, rule["ppm"] * speed / 60)
    if chance is None:
        return None
    rate = observation["events_per_minute"] * chance
    cooldown = rule.get("cooldown", 0)
    if cooldown:
        if observation.get("cooldown_model") != "poisson":
            return None
        rate /= 1 + rate * cooldown / 60
    return rate


def attack_window_damage(rule: dict, observation: dict, position: int) -> float:
    expires, extra_damage = -math.inf, 0.0
    chance = min(1, observation["weapon_ppm"] * observation["weapon_period"] / 60)
    for attack in observation["attacks"]:
        original = outcome = attack["outcome"]
        if (attack["time"] < expires and rule["window_attacks"].get(attack["kind"]) and original in {"miss", "hit"}):
            outcome = "crit" if attack.get("can_crit", True) else "hit"
            multiplier = attack.get("crit_multiplier", 2) if outcome == "crit" else 1
            extra_damage += attack["damage"] * (multiplier - (original == "hit"))
        if (outcome in {"hit", "crit", "glance", "block"} and attack.get("position") == position
                and rule["window_triggers"].get(attack["kind"]) and attack.get("proc_roll", 1) < chance):
            expires = attack["time"] + rule["duration"]
    return extra_damage * observation.get("damage_factor", 1) / observation["seconds"]


def active_seconds(fight: float, delay: float, duration: float) -> float:
    if fight <= 0:
        return duration
    remaining = max(0, fight - delay)
    active = min(remaining, duration)
    return active * (remaining - active / 2) / fight


def summoned_effect(rule: dict, observation: dict, scenario: dict) -> dict:
    rate, fight = observation["per_minute"], scenario.get("fight_seconds", 0)
    if pet := rule.get("guardian"):
        level = observation["target_level"]
        glance = min(1, max(0, (level - 50) / 10))
        glance_share = pet["glance_damage"].get(str(level), pet["glance_damage"]["62"] if level >= 62 else .8)
        melee = pet["raw_swing"] * pet["swings"] * (1 - glance * (1 - glance_share)) * observation["physical"]
        acid = pet["raw_cast"] * pet["casts"] * observation["damage_factor"]
        fraction = active_seconds(fight, 0, pet["duration"]) / pet["duration"]
        return {"proc_dps": (melee + acid) * rate * fraction / 60}
    result = defaultdict(float)
    delay = rule["cast_delay"]
    finish = max(0, 1 - delay / fight) if fight > 0 else 1
    for outcome in rule["outcomes"]:
        activations = rate * outcome["share"]
        if "damage" in outcome:
            result["proc_dps"] += (outcome["damage"] * activations * finish * observation["damage_factor"]
                                   * scenario.get("effect_target_count", 1) / 60)
        elif "stats" in outcome:
            expected = active_seconds(fight, delay, outcome["duration"]) * activations / 60
            uptime = expected if outcome.get("stacks") else -math.expm1(-expected)
            for stat, amount in outcome["stats"].items():
                result[stat] += amount * uptime
        elif "amount_each_tick" in outcome:
            times = (delay + i * outcome["tick_period"] for i in range(1, outcome["tick_count"] + 1))
            ticks = sum(max(0, 1 - time / fight) if fight > 0 else 1 for time in times)
            restored = activations * outcome["amount_each_tick"] * ticks / 60
            result["mp5"] = restored * 5 * scenario.get("useful_mana", 1)
            result["proc_hps"] = restored * observation["useful_fraction"]
            party = max(0, min(outcome["max_party"], observation.get("party_size", 1)) - 1)
            result["party_mp5"] = result["mp5"] * party
            result["party_hps"] = result["proc_hps"] * party
    return dict(result)


def expected_item_effect(rule: dict, observation: dict, loadout: dict, position: int, scenario: dict) -> tuple[dict, float | None]:
    if observation.get("applicable") is False:
        return {}, None
    kind = rule["kind"]
    if kind == "situational":
        return {}, None
    if kind == "passive_stats":
        worn = {} if rule.get("requires_form") or rule.get("target_family") else loadout[position]["stats"]
        return {key: max(0, amount - worn.get(key, 0)) for key, amount in rule["stats"].items()}, None
    if kind == "mana_cost" and "mana_per_minute" in observation:
        return {"mp5": observation["mana_per_minute"] * rule["fraction"] / 12}, None
    if kind == "summon":
        return summoned_effect(rule, observation, scenario), None
    if kind == "attack_window":
        if "attacks" in observation:
            return {"proc_dps": attack_window_damage(rule, observation, position)}, None
        return {"physical_hit_percent": rule["physical_hit_bonus"], "melee_crit_percent": rule["melee_crit_gain"]}, observation["uptime"]
    rate = effective_activations(rule, observation, loadout, position)
    if kind == "timed_stats":
        if rule.get("requires_target_fraction") and "target_fraction" not in observation:
            return {}, None
        uptime = observation.get("uptime")
        if uptime is None and rate is not None and rule.get("cooldown", 0) >= rule["duration"]:
            uptime = min(1, rate * rule["duration"] / 60)
        if uptime is None:
            return {}, None
        multiplier = (rule.get("terrain_multiplier", {}).get(scenario.get("terrain"), 1)
                      * rule.get("target_multiplier", {}).get(scenario.get("target_family"), 1))
        stats = {key: amount * multiplier for key, amount in rule["stats"].items()}
        if rule.get("damage_target_family") and scenario.get("target_family") == rule["damage_target_family"]:
            stats["spell_damage"] *= rule["damage_target_multiplier"]
        if observation.get("benchmark") and "health" in stats:
            stats["stamina"] = stats.get("stamina", 0) + stats.pop("health") / scenario.get("health_per_stamina", 10)
        return stats, uptime * observation.get("target_fraction", 1)
    if rate is None:
        return {}, None
    if kind == "mana_restore":
        return {"mp5": rule["mana_amount"] * rate * scenario.get("useful_mana", 1) / 12}, None
    if kind == "instant" and "useful_fraction" in observation:
        terrain = rule.get("terrain_multiplier", {}).get(scenario.get("terrain"), 1)
        scale = rate * terrain * observation["useful_fraction"] / 60
        stats = {key: amount * scale for key, amount in rule["amounts"].items()}
        if observation.get("benchmark") and "hp5" in stats:
            stats["proc_hps"] = stats.get("proc_hps", 0) + stats.pop("hp5") / 5
        return stats, None
    if kind == "extra_attack" and "damage_factor" in observation:
        stats = loadout.get(observation.get("weapon_slot", position), {}).get("stats", {})
        average = scenario.get("isolated_swing_damage") if observation.get("benchmark") else None
        if "weapon_min_damage" in stats and "weapon_max_damage" in stats:
            average = (stats["weapon_min_damage"] + stats["weapon_max_damage"]) / 2
            if observation.get("form_period") and stats.get("weapon_speed"):
                average *= observation["form_period"] / stats["weapon_speed"]
            if ((rule.get("rate_model") == "melee_extra_attack" or rule.get("extra_weapon_slot"))
                    and scenario.get("extra_attack_power") is not None):
                period = observation.get("form_period") or stats.get("weapon_speed")
                if period:
                    average += scenario["extra_attack_power"] * period / 14
        if average is not None:
            if observation.get("benchmark") and observation.get("weapon_slot", position) == 17:
                average *= scenario.get("offhand_dps_factor", 1)
            return {"proc_dps" if observation.get("benchmark") else "dps":
                    average * rate * rule["count"] * observation["damage_factor"] / 60}, None
    if kind == "damage" and "damage_factor" in observation:
        amount = effect_damage(rule, scenario) if rule.get("target_health_threshold") else rule["amount"]
        damage = (amount * observation["damage_factor"] + observation.get("periodic_damage", 0)) * rate / 60
        stats = {"proc_dps": damage}
        if rule.get("leech"):
            stats["proc_hps"] = damage * observation["useful_fraction"]
        elif rule.get("healing_tick_amount"):
            stats["proc_hps"] = (rule["healing_tick_amount"] * observation.get("periodic_ticks", 0)
                                 * observation["application_hit_fraction"] * rate / 60 * observation["useful_fraction"])
        if rule.get("mana_amount"):
            stats["mp5"] = rule["mana_amount"] * rate * scenario.get("useful_mana", 1) / 12
        return stats, None
    if kind == "absorb" and "absorbed_before_expiry" in observation:
        absorbed = min(rule["amount"], observation["absorbed_before_expiry"])
        result = {"proc_hps": absorbed * rate / 60}
        if absorbed == rule["amount"]:
            if "enemies_at_break" not in observation or "damage_factor" not in observation:
                return {}, None
            result["proc_dps"] = rule["burst_amount"] * observation["enemies_at_break"] * rate * observation["damage_factor"] / 60
        return result, None
    return {}, None


def normalized_ppm(rule: dict, bound: int | None, form: float | None) -> float | None:
    prefix = "form_" if form else ""
    values = rule.get(prefix + "ppm_range")
    return values[bound - 1] if bound and values else rule.get(prefix + "ppm")


def proc_rate_bound(rule: dict, scenario: dict) -> int | None:
    return scenario.get("proc_rate_bounds", {}).get(rule.get("review", rule.get("key")), scenario.get("proc_rate_bound"))


def contextual_item_rate(rule: dict, scenario: dict, preset: dict, period: float | None, form: float | None,
                         ordinary: float | None, position: int) -> float | None:
    kind = rule.get("rate_model")
    events = scenario.get("gear_effect_events", {})
    if kind in {"normalized_weapon", "landed_weapon"} and period:
        if form and rule.get("requires_weapon"):
            return 0
        if kind == "landed_weapon":
            if form:
                return None
            chance = rule["chance"]
        else:
            ppm = normalized_ppm(rule, proc_rate_bound(rule, scenario), form)
            if ppm is None:
                return None
            chance = min(1, ppm * period / 60)
        hands = events.get("eligible_weapon_hits_by_slot", {})
        ranged = rule["trigger"] == "ranged_hit"
        channel = "eligible_ranged_hits" if ranged else "eligible_weapon_hits"
        hits = hands.get(position, hands.get(str(position), events.get(channel, 60 * preset["ranged" if ranged else "melee"] / period)))
        if rule.get("white_proc_chain"):
            chain = events.get("landed_white_weapon_procs_by_slot", {})
            hits += chain.get(position, chain.get(str(position), 0))
        rate = hits * chance
        return rate / (1 + rate * rule.get("cooldown", 0) / 60)
    if kind == "harmful_spell_hits":
        bound = scenario.get("spell_proc_bound")
        direct = rule["chance_range"][bound - 1] if bound else rule.get("direct_chance", {}).get(preset.get("class"), rule["chance"])
        rate = events.get("harmful_spell_hits", preset["casts"]) * direct
        for cast in events.get("periodic_area_casts", []):
            scoped = rule.get("area_chance", {}).get(str(cast.get("spell_id")))
            chance = scoped[bound or 0] if scoped else direct
            rate += cast["per_minute"] * (1 - (1 - chance) ** cast["targets"])
        return rate
    if kind == "harmful_cast_time":
        bound = proc_rate_bound(rule, scenario)
        ppm = normalized_ppm(rule, bound, None)
        rate = 0.0
        if "landed_harmful_casts" in events:
            for cast in events["landed_harmful_casts"]:
                if cast.get("landed") is False:
                    continue
                if cast["kind"] == "area_channel":
                    seconds = rule.get("area_cast_seconds")
                elif rule["eligible_cast_actions"].get(cast["kind"]):
                    seconds = max(rule["min_cast_seconds"], cast.get("seconds", 0))
                else:
                    continue
                if seconds is None:
                    continue
                scoped = rule.get("cast_ppm_by_spell", {}).get(str(cast.get("spell_id")))
                chance = min(1, (scoped[bound or 0] if scoped else ppm) * seconds / 60)
                targets = cast.get("targets", 1)
                gains = targets * chance if rule.get("independent_landings") else 1 - (1 - chance) ** targets
                rate += cast["per_minute"] * gains
        else:
            seconds = rule["reference_cast_upper"] if bound == 2 else rule["min_cast_seconds"]
            rate = events.get("harmful_spell_hits", preset["casts"]) * ppm * seconds / 60
        return rate / (1 + rate * rule["cooldown"] / 60)
    if kind == "unknown_per_minute":
        rates = scenario.get("effective_proc_rates", {})
        return rates.get(rule.get("review", rule.get("key")), rates.get(rule["spell_id"], rates.get(str(rule["spell_id"]))))
    if kind == "melee_extra_attack" and period:
        chance = rule["chance"]
        if scenario.get("target_family") == rule["chance_target_family"]:
            chance *= rule["chance_target_multiplier"]
        hands = events.get("eligible_weapon_hits_by_slot", {}) if rule.get("weapon_rolls") else {}
        hits = hands.get(position, hands.get(str(position), events.get("eligible_melee_hits", 60 * preset["melee"] / period)))
        rate = hits * chance
        return rate / (1 + rate * rule["cooldown"] / 60)
    if kind == "actual_blocks":
        return events.get("blocks", ordinary * scenario.get("blockable_attackers", 1))
    return ordinary


def effect_damage(rule: dict, scenario: dict) -> float:
    threshold = rule["target_health_threshold"]
    health = scenario.get("target_health")
    fraction = float(health < threshold) if health is not None else scenario.get("fraction_below_target_health", 0)
    return rule["amount"] * (1 + fraction * (rule["below_health_multiplier"] - 1))


def charged_seconds(rule: dict, effect: dict, bench: dict, scenario: dict) -> float:
    duration = min(rule["duration"], scenario.get("fight_seconds", float("inf")))
    bounds = scenario.get("charge_duration_bounds", {})
    if bound := bounds.get(rule["spell_id"], bounds.get(str(rule["spell_id"]))):
        return 0 if bound == 1 else duration
    if "hits" in effect:
        return next((hit["time"] for hit in effect["hits"] if hit["time"] <= duration and hit.get("critical")
                     and rule["charge_actions"].get(hit["kind"])), duration)
    observed = rule["charge_expiry"].get(bench.get("class"))
    hazard = -math.log(observed) / rule["duration"] if observed else 0
    if "crit_fraction" in effect and "eligible_hits_per_minute" in effect:
        hazard = effect["eligible_hits_per_minute"] * min(1, effect["crit_fraction"] + rule["stats"]["crit_percent"] / 100) / 60
    return -math.expm1(-hazard * duration) / hazard if hazard else duration


def benchmark_observation(rule: dict, scenario: dict, position: int, use_scale: float = 1, level: int = 60,
                          loadout: dict | None = None) -> dict | None:
    bench = scenario.get("effect_benchmark")
    if not bench:
        return None
    if rule.get("proc_classes") and not rule["proc_classes"].get(bench.get("class")):
        return None
    if rule.get("proc_positions") and not rule["proc_positions"].get(str(position)):
        return None
    if rule["kind"] in {"situational", "passive_stats"}:
        target = rule.get("target_family")
        return {"benchmark": True, "applicable": (not target or target == scenario.get("target_family"))
                and (not rule.get("requires_form") or level >= scenario.get("form_min_level", 61))}
    if not rule.get("rates") and rule.get("rate_model") != "unknown_per_minute":
        return None
    index = bench["index"] - 1
    rate = rule["rates"][index] if rule.get("rates") else None
    form_period = scenario.get("form_attack_period") if level >= scenario.get("form_min_level", 61) else None
    weapon_slot = rule.get("extra_weapon_slot", position if rule["kind"] != "extra_attack" or position in (16, 17) else 16)
    trigger_slot = (weapon_slot if rule["kind"] == "extra_attack" and rule.get("rate_model") != "normalized_weapon"
                    and not rule.get("weapon_rolls") else position)
    weapon = (loadout or {}).get(trigger_slot, {}).get("stats", {})
    period = form_period or weapon.get("weapon_speed") or scenario.get("isolated_swing_seconds")
    if rule.get("rate_model"):
        rate = contextual_item_rate(rule, scenario, bench, period, form_period, rate, position)
    if rate is None:
        return None
    if rule["trigger"] == "block":
        off_hand = (loadout or {}).get(17, {})
        if scenario.get("no_blocks") or not (off_hand.get("shield") or off_hand.get("armor_type") == "Shield" or
                (scenario.get("isolated_swing_seconds") and not form_period)):
            rate = 0
    if rule["kind"] == "extra_attack" and not rule.get("rate_model") and rule.get("benchmark_chance") is not None and period:
        rate = 60 * bench["melee"] * rule["benchmark_chance"] / period
        rate /= 1 + rate * rule.get("cooldown", 0) / 60
    scale = use_scale if rule.get("use_lockout") else 1
    events = scenario.get("gear_effect_events", {})
    effect = events.get(rule.get("spell_id"), events.get(str(rule.get("spell_id")), {}))
    factor = bench["physical"] if rule.get("school") == "physical" or rule["kind"] == "extra_attack" else (
        1 if rule.get("school") == "bleed" else bench["magic"])
    if rule.get("melee_crit_multiplier"):
        chance = effect.get("melee_crit_fraction", rule["observed_melee_crit"])
        factor *= 1 + chance * (rule["melee_crit_multiplier"] - 1)
    periodic = bench["periodic_fraction"]
    if rule.get("delay_seconds") and scenario.get("fight_seconds"):
        periodic = max(0, 1 - rule["delay_seconds"] / scenario["fight_seconds"])
    target, family = scenario.get("target_family"), rule.get("target_family") or rule.get("bonus_targets")
    multiplier = (rule["bonus_multiplier"] if target and family and target.lower().removesuffix("s") ==
                  family.lower().removesuffix(" enemies").removesuffix("s") else 1)
    periodic_damage, ticks = 0, 0
    if rule.get("tick_count"):
        target_rate = rate / max(1, scenario.get("effect_target_count", 1))
        for tick in range(1, rule["tick_count"] + 1):
            delay = tick * rule["tick_period"]
            duration = scenario.get("fight_seconds", 0)
            fraction = max(0, 1 - delay / duration) if duration > 0 else periodic
            ticks += fraction * math.exp(-target_rate * delay / 60)
        received = 1 if rule["tick_school"] == "bleed" else bench["physical"] if rule["tick_school"] == "physical" else bench["magic"]
        periodic_damage = ticks * rule["tick_amount"] * received * multiplier
    if rule.get("periodic"):
        factor *= periodic * multiplier
    elif rule.get("periodic_amount"):
        factor *= (1 if rule.get("delayed_bonus_only") else multiplier) + rule["periodic_amount"] * periodic * multiplier / rule["amount"]
    else:
        factor *= multiplier
    bound = proc_rate_bound(rule, scenario)
    if not rule.get("rate_model") and bound and rule.get("ppm_range") and rule.get("nominal_ppm"):
        rate *= rule["ppm_range"][bound - 1] / rule["nominal_ppm"]
    observed = {"per_minute": rate * scale, "damage_factor": factor, "target_fraction": 1,
                "benchmark": True, "useful_fraction": bench["useful_healing"], "applicable": rate > 0,
                "periodic_damage": periodic_damage}
    if rule.get("target_health_threshold"):
        observed["damage_per_proc"] = effect_damage(rule, scenario)
    if (rule.get("rate_model") == "harmful_spell_hits" or rule["kind"] == "attack_window"
            or rule.get("rate_model") == "normalized_weapon" and rule["kind"] == "timed_stats"):
        observed["uptime"] = -math.expm1(-rate * rule["duration"] / 60)
    elif rule.get("uptimes"):
        observed["uptime"] = rule["uptimes"][index] * scale
    if rule.get("charge_actions"):
        observed["uptime"] = min(1, rate * scale * charged_seconds(rule, effect, bench, scenario) / 60)
    if rule["kind"] == "extra_attack":
        observed["weapon_slot"] = weapon_slot
        observed["form_period"] = form_period
    if rule.get("healing_tick_amount"):
        observed.update(periodic_ticks=ticks, application_hit_fraction=effect.get("application_hit_fraction", bench["magic"]))
    if rule["kind"] == "attack_window" and "attacks" in effect and effect.get("seconds", 0) > 0 and period:
        return {"benchmark": True, "attacks": effect["attacks"], "seconds": effect["seconds"],
                "weapon_period": period, "weapon_ppm": normalized_ppm(rule, bound, form_period),
                "damage_factor": factor}
    if rule["kind"] == "absorb":
        observed.update({key: effect[key] for key in ("absorbed_before_expiry", "enemies_at_break") if key in effect})
    if rule["kind"] == "summon":
        observed.update(physical=bench["physical"], target_level=level + scenario.get("enemy_level_delta", 0))
        if "party_size" in effect:
            observed["party_size"] = effect["party_size"]
    return observed


def modeled_states(timed: list) -> list[dict]:
    """Stagger shared uses, overlap independent buffs conservatively at stat caps."""
    windows, cursors = [], defaultdict(float)
    for key, _, fraction, _, _, shared, _, category in timed:
        start = cursors[category] if shared else 0
        end = min(1, start + fraction)
        windows.append((key, start, end))
        if shared:
            cursors[category] = end
    boundaries = sorted({v for _, lo, hi in windows for v in (lo, hi)})
    return [{"active": [key for key, lo, hi in windows if lo <= left < hi], "fraction": right - left}
            for left, right in zip(boundaries, boundaries[1:])]


def swap_score(loadout: dict[int, dict] | list[dict], weights: dict, operations: list[dict], ranks: dict, scenario: dict,
               *, race_id: int | None = None, level: int = 60, breakdown: dict | None = None) -> tuple[float, dict]:
    """Score a legal loadout over the encounter's reviewed effects and active states."""
    flat, timed = defaultdict(float), []
    expectations = scenario.get("effect_expectations", {})
    use_rules = []
    bench = scenario.get("effect_benchmark")
    if (expectations or bench) and isinstance(loadout, dict):
        use_rules = sorted(f"{position}:{identity(item)}:{rule['key']}" for position, item in loadout.items()
                           for rule in item.get("effect_rules", []) if rule.get("trigger") == "use")
        use_signature = "|".join(use_rules)
        budgets = defaultdict(float)
        for item in loadout.values():
            for rule in item.get("effect_rules", []):
                if bench and rule.get("rates") and rule.get("use_lockout"):
                    budgets[rule.get("use_category", 1141)] += rule["rates"][bench["index"]-1] * rule["use_lockout"] / 60
        for position, item in sorted(loadout.items()):
            for rule in item.get("effect_rules", []):
                observation = expectations.get(identity(item), {}).get(rule["key"])
                if observation is None:
                    budget = budgets[rule.get("use_category", 1141)]
                    observation = benchmark_observation(rule, scenario, position, 1 / max(1, budget), level, loadout)
                if observation is None:
                    continue
                stats, uptime = expected_item_effect(rule, observation, loadout, position, scenario)
                modeled = observation.get("benchmark", False)
                solo = modeled or rule.get("trigger") != "use" or len(use_rules) < 2 or observation.get("use_signature") == use_signature
                if uptime is not None:
                    if rule.get("heal_amount") and observation.get("useful_fraction") is not None:
                        rate = effective_activations(rule, observation, loadout, position)
                        if rate is not None:
                            flat["proc_hps"] += rule["heal_amount"] * rate * observation["useful_fraction"] / 60
                    timed.append((f"{position}:{identity(item)}:{rule['key']}", stats, uptime, solo, rule["trigger"],
                                  bool(rule.get("use_lockout")), modeled, rule.get("use_category", 1141)))
                elif solo:
                    for key, value in stats.items():
                        flat[key] += value

    total, explanations = base_loadout(loadout, weights, operations, ranks, scenario, race_id, level, flat, breakdown)
    states = []
    if len(timed) == 1:
        key, _, uptime, solo, *_ = timed[0]
        if solo:
            states = [{"active": [key], "fraction": uptime}]
    elif timed:
        scoped = sum(row[4] == "use" for row in timed) == len(use_rules)
        if scoped or all(row[3] for row in timed):
            signature = "|".join(sorted(key for key, *_ in timed))
            states = scenario.get("effect_state_observations", {}).get(signature, [])
            if not states and all(row[6] for row in timed):
                states = modeled_states(timed)
    if states:
        timed_stats = {key: stats for key, stats, *_ in timed}
        baseline, baseline_explanations = total, dict(explanations)
        baseline_breakdown = dict(breakdown) if breakdown is not None else None
        for state in states:
            stats = defaultdict(float, flat)
            for name in state["active"]:
                for key, value in timed_stats[name].items():
                    stats[key] += value
            active_breakdown = {} if breakdown is not None else None
            active, active_explanations = base_loadout(loadout, weights, operations, ranks, scenario, race_id, level, stats,
                                                       active_breakdown)
            fraction = state["fraction"]
            total += (active - baseline) * fraction
            for key, value in active_explanations.items():
                explanations[key] = explanations.get(key, 0) + (value - baseline_explanations.get(key, 0)) * fraction
            if breakdown is not None:
                for stat, points in active_breakdown.items():
                    breakdown[stat] += (points - baseline_breakdown[stat]) * fraction
    return total, explanations


def source_levels(source: dict) -> set[int]:
    rule = source.get("eligibility", {})
    points = {rule.get("min_level", 1), rule.get("max_level", 59) + 1}
    for key in SOURCE_CHILDREN:
        for child in source.get(key, []):
            points.update(source_levels(child))
    return points


def source_identity(source: dict) -> dict:
    """Bind the reviewed path, including prerequisite identities and requirements."""
    keys = ("type", "side", "entity_id", "item_id", "quest_id", "quest_starter_item_id", "eligibility",
            "requirements", "price_copper", "currency", "available_from_phase", "available_until_phase", "content_type")
    return {**{key: source[key] for key in keys if key in source},
            **{key: [source_identity(child) for child in source[key]] for key in SOURCE_CHILDREN if source.get(key)}}


def leveling_windows(item: dict, profile: dict, persona: dict, slot: str, rules: dict) -> list[list[int]]:
    class_name = profile["class"]
    equipment = rules["class_equipment"][class_name]
    policy = rules["spec_policies"][f"{class_name}/{profile['spec']}"]
    points = {1, 60, item["required_level"], policy.get("dual_wield_level") or 1,
              policy.get("slot_min_levels", {}).get(slot, 1), policy.get("slot_max_levels", {}).get(slot, 59) + 1}
    points.update(tier["level"] for tier in equipment.get("armor_tiers", []))
    points.update(unlock["min_level"] for unlock in equipment.get("weapon_unlocks", []))
    for source in item.get("sources", []):
        points.update(source_levels(source))
    boundaries = sorted(point for point in points if 1 <= point <= 60)
    windows: list[list[int]] = []
    for start, end in zip(boundaries, boundaries[1:]):
        if eligible_item(item, profile, persona, start, slot, rules):
            if windows and windows[-1][1] + 1 == start:
                windows[-1][1] = end - 1
            else:
                windows.append([start, end - 1])
    return windows


def pre_raid_route_allows(source: dict, persona: dict, class_name: str) -> bool:
    rule = source.get("eligibility", {"min_level": 1})
    return (source["side"] in {persona["faction"], "Both"}
            and eligibility_allows(rule, persona["faction"], persona["name"], class_name, 60)
            and all(not source.get(key) or any(pre_raid_route_allows(child, persona, class_name)
                                              for child in source[key]) for key in SOURCE_CHILDREN))


def pack_item(item: dict) -> dict:
    return {"id": item["id"], "name": item["name"], "item_level": item.get("item_level") or 0,
            "slot": item["slot"], "required_level": item.get("required_level") or 1,
            "stats": normalized_item_stats(item), "shield": item.get("armor_type") == "Shield",
            **{key: item[key] for key in ("variant_id", "random_suffix_id", "max_equipped", "unique_group",
                                         "weapon_subtype", "armor_type", "requires_dual_wield")
                if key in item}}


def identity(item: dict) -> str:
    return item.get("variant_id") or str(item["id"])


def model_url(model: dict) -> str:
    build = model["client_build"]
    if not re.fullmatch(r"1\.60\.\d+\.\d+", build):
        raise ValueError("Expected an exact Forever client build")
    url = model.get("source_url")
    if url:
        if source_provider(url) != "raidbots" or f"wow%2F{build.rsplit('.', 1)[1]}%2FenUS%2F" not in url:
            raise ValueError("Expected a build-pinned Forever Raidbots source")
        return url
    revision = model["source_revision"]
    if not re.fullmatch(r"[a-f0-9]{40}", revision):
        raise ValueError("Expected a pinned Forever EG Link revision")
    return (f"https://raw.githubusercontent.com/JIVESCORP/eg-link-output-wowf/{revision}/"
            f"data/wowf/{build}/hotfixes.enUS.json")


def equipment_scope_digest(rules: dict, items: dict) -> str:
    return digest({"rules": rules, "items": items})


def published_builds(review: dict, name: str, mode: str) -> list[dict]:
    rows, seen = [], set()
    for row in review["builds"]:
        key = tuple(sorted(row["selector_ranks"].items()))
        valid = (set(row["selector_ranks"]) == review["selectors"].keys() and key not in seen
                 and all(type(rank) is int and 0 <= rank <= review["selectors"][entry]["max_rank"] for entry, rank in key)
                 and all(numeric(value) and value >= 0 for value in row["points"].values())
                 and all(0 <= bounds[0] <= row["points"][stat] <= bounds[1] <= 1
                         for stat, bounds in row["school_bounds"].items()))
        if not valid:
            raise ValueError(f"Invalid published build for {name}/{mode}/{row['id']}")
        seen.add(key)
        rows.append({key: row[key] for key in ("id", "label", "condition", "selector_ranks", "points", "school_bounds")})
    if len(rows) < 2 or len({row["id"] for row in rows}) != len(rows):
        raise ValueError(f"Published builds need distinct outcomes for {name}/{mode}")
    return rows


def compile_model(model: dict, snapshot: dict, documents: dict | None = None) -> tuple[dict, dict]:
    if model["version"] != VERSION or snapshot["client_build"] != model["client_build"] or snapshot["url"] != model_url(model):
        raise ValueError("Wrong build, source revision or version for Forever character scoring")

    def document(name: str) -> dict:
        return (documents or {}).get(name) or dataset_json("forever", name)

    rules = document("leveling_rules")
    pre_raid = scoring_profiles()
    leveling = document("leveling_scoring_profiles")
    advice_review = document("stat_advice_review")
    published_review = published_build_review()
    supported_runtime = supported_builds(snapshot=snapshot)
    supported_scopes = supported_profile_builds(snapshot, model)
    reviewed_build = int(published_review["client_build"].rsplit(".", 1)[1])
    if (published_review["version"] != "forever-published-build-scoring-1"
            or not published_review["profiles"].keys() <= model["profiles"].keys()
            or published_review["client_build"] != model["client_build"]
            and not published_review["profiles"].keys() <= supported_scopes.get(reviewed_build, {}).keys()):
        raise ValueError("Recheck the published-build review for the scoring roster and client build")
    references = reference_profiles(rules, leveling=leveling, model=model)
    variants = document("item_variants")["item_variants"]
    source_items = {
        "leveling": materialized_items(document("leveling_item_stats")["item_stats"], variants),
        "pre_raid": materialized_items(document("item_stats")["item_stats"], variants),
    }
    rules_build = rules["review"]["client_build"]
    compatibility = snapshot.get("equipment_compatibility", {})
    scope_digest = equipment_scope_digest(rules, source_items) if rules_build != model["client_build"] else None
    if rules_build != model["client_build"] and (
        compatibility.get("from_build") != rules_build
        or compatibility.get("to_build") != model["client_build"]
        or compatibility.get("scope_digest") != scope_digest
    ):
        raise ValueError(f"Forever scoring needs a current equipment comparison for both reviewed builds "
                         f"({rules_build} to {model['client_build']}, scope digest {scope_digest})")
    sets = snapshot.get("flat_sets", [])
    item_sets = {item_id: row["set_id"] for row in sets for item_id in row["item_ids"]}
    set_names = {row["set_id"]: row["name"] for row in sets if row.get("name")}
    if len(item_sets) != sum(len(row["item_ids"]) for row in sets):
        raise ValueError("Reviewed item sets have overlapping membership")
    comparison = document("comparison_item_stats")
    effect_sets, set_members = set_catalog(comparison)
    catalog_effects = resolve_spell_leads(comparison["items"], set_members)

    reference_weapons = []
    for low, identifier in effect_policy()["reference_weapons"]:
        weapon = catalog_effects[str(identifier)]["stats"]
        reference_weapons.append([low, (weapon["weapon_min_damage"] + weapon["weapon_max_damage"]) / 2,
                                  weapon["weapon_speed"]])

    def effect_facts(item):
        return {**catalog_effects.get(identity(item), {}), **item}
    items = {mode: {identity(item): {**pack_item(item), **attach_rules(effect_facts(item)),
                                    **({"effects": lines} if (lines := unresolved_lines(effect_facts(item))) else {}),
                                    **({"effect_set": effect_sets[set_members[item["id"]]]} if item["id"] in set_members else {}),
                                    **({"set_id": item_sets[item["id"]]} if item["id"] in item_sets else {})}
                    for item in source_items[mode]} for mode in MODES}
    effect_items = {**catalog_effects, **{identity(item): effect_facts(item) for pool in source_items.values() for item in pool}}
    effect_items.update({identity(item): item for item in document("guide_item_reviews")["items"]})
    all_profiles = {f"{row['class']}/{row['spec']}": row for row in pre_raid["profiles"]}
    traits, profiles, bindings = {}, {}, {}
    enchants = {int(key): value["stats"] for key, value in snapshot["enchants"].items()}
    all_enchant_rules = reviewed_enchants()
    # Authored scoring approvals bind item-link modifiers. Temporary enchants
    # are observed from the worn weapon and never enter a reference loadout.
    enchant_rules = {key: rule for key, rule in all_enchant_rules.items() if not rule.get("temporary_weapon")}
    temporary_weapon_rules = {key: rule for key, rule in all_enchant_rules.items() if rule.get("temporary_weapon")}
    for name, settings in sorted(model["profiles"].items()):
        if "dungeon" in settings:
            raise ValueError(f"Dungeon scoring presets have been retired for {name}")
        profile = all_profiles[name]
        class_name, spec = profile["class"], profile["spec"]
        shared = model.get("class_mechanics", {}).get(class_name, {})
        authored = published_review["profiles"].get(name)
        if authored and authored["mode"] not in MODES:
            raise ValueError(f"Unsupported published-build mode for {name}")
        rules_for_spec = [*shared.get("operations", []), *settings["operations"]]
        if not rules_for_spec or not settings.get("unresolved"):
            raise ValueError(f"Scoring profile must describe its reviewed and unresolved effects: {name}")
        operations = []
        for rule in rules_for_spec:
            trait = snapshot["traits"][str(rule["entry"])]
            effect = next(row for row in trait["effects"] if row["effect_index"] == rule["effect"])
            factors = [point["value"] / (1 if rule["kind"] == "add" else 100) for point in effect["ranks"]]
            schools = rule.get("schools", [])
            if (rule["kind"] not in {"add", "scale", "convert", "efficiency", "offhand_damage"}
                    or not (rule["stats"] or schools)
                    or schools and (rule["kind"] != "scale" or not set(schools) <= set(SCHOOL_DAMAGE)
                                    or len(schools) != len(set(schools))
                                    or set(rule["stats"]) & (set(SCHOOL_DAMAGE) | {"spell_damage", "spell_power"}))
                    or (rule["kind"] == "convert" and (not rule.get("from_stat") or rule["from_stat"] in rule["stats"]))
                    or (rule["kind"] == "offhand_damage" and rule["stats"] != ["dps"])
                    or rule.get("condition") not in {None, "shield", "two_hand"}
                    or not 1 <= rule.get("min_level", 1) <= rule.get("max_level", 60) <= 60
                    or not all(numeric(value) and value > -1 for value in factors)):
                raise ValueError(f"Invalid rank operation for {name}")
            operations.append({**rule, "factors": factors, "name": trait["name"]})
        ability = settings.get("ability")
        speed_proc = settings.get("weapon_speed_proc")
        proc_rule = snapshot["ability_triggers"][str(speed_proc["spell"])] if speed_proc else None
        uncertainty = [*shared.get("uncertainty", []), *settings.get("uncertainty", [])]
        if any(not rule.get("reason") or not rule.get("stats") or not set(rule.get("entries", [])) <= {
                int(key) for key in snapshot["traits"]} for rule in uncertainty):
            raise ValueError(f"Invalid uncertainty rule for {name}")
        entry_ids = sorted({rule["entry"] for rule in operations} | ({ability["entry"]} if ability else set())
                           | ({speed_proc["entry"]} if speed_proc else set())
                           | {entry for rule in uncertainty for entry in rule.get("entries", [])})
        selected_traits = {identifier: snapshot["traits"][str(identifier)] for identifier in entry_ids}
        for identifier, trait in selected_traits.items():
            traits[identifier] = {key: trait[key] for key in ("node_id", "definition_id", "spell_id", "tree_id", "max_rank", "name")}
        selectors = sorted(map(int, authored["selectors"])) if authored else []
        for identifier in selectors:
            traits[identifier] = authored["selectors"][str(identifier)]
        scenarios = {}
        crit_domain = {"caster": "spell", "healer": "spell", "melee": "physical", "ranged": "physical"}.get(profile["role"])
        personas = [row for row in rules["races"] if class_name in row["classes"]]
        allowed_personas = {row["id"]: [row["name"], row["faction"]] for row in personas}
        for mode in MODES:
            scenario_settings = settings.get("scenario_overrides", {}).get(mode, {})
            validate_scenario(scenario_settings, f"{name}/{mode}")
            if mode == "leveling":
                policy = rules["spec_policies"][name]
                slots = rules["common_slots"] + policy["slots"]
                weights = references[name][mode]["weights"]
                policies = {"dual_wield_level": policy.get("dual_wield_level"), "weapon_style": policy.get("weapon_style")}
            else:
                slots = profile["slots"]
                weights = [[60, 60, references[name][mode]["weights"]]]
                policies = {"dual_wield_level": 1 if profile.get("dual_wield") else None,
                            "weapon_style": "shield" if profile.get("require_shield") else "any"}
            pools = {}
            for slot in slots:
                pool = []
                for item in source_items[mode]:
                    if item.get("recommendation_excluded") or not slot_matches(item["slot"], slot):
                        continue
                    restricted = item.get("restrictions", {}).get("races", [])
                    access = {}
                    if mode == "leveling" and type(item.get("required_level")) is int:
                        access = {persona["id"]: windows for persona in personas
                                  if (windows := leveling_windows(item, profile, persona, slot, rules))}
                    elif mode == "pre_raid" and (item.get("required_level") or 1) <= 60 and eligible(item, profile, slot, require_source=False):
                        access = {persona["id"]: [[60, 60]] for persona in personas
                                  if (not restricted or persona["name"] in restricted)
                                  and any(valid_source(route) and pre_raid_route_allows(route, persona, class_name)
                                          for route in item["sources"])}
                    if access:
                        pool.append([identity(item), access])
                if pool:
                    pools[slot] = pool
            scenario = {**model["scenarios"][mode], "weights": weights, "pools": pools,
                        "personas": allowed_personas, **{k: v for k, v in policies.items() if v is not None},
                        **scenario_effect_inputs(scenario_settings, effect_items, f"{name}/{mode}")}
            if effect_policy()["client_build"] != model["client_build"]:
                raise ValueError("Recheck Forever item effect benchmarks for the new client build")
            scenario["item_effect_version"] = ITEM_EFFECT_VERSION
            scenario["effect_benchmark"] = {**preset(profile["role"], mode, name), "version": effect_policy()["version"]}
            scenario["reference_weapons"] = reference_weapons
            offhand_factor = settings.get("offhand_dps_factor", shared.get("offhand_dps_factor"))
            if offhand_factor is not None:
                if not numeric(offhand_factor) or not 0 < offhand_factor <= 1:
                    raise ValueError(f"Invalid off-hand weapon contribution for {name}/{mode}")
                scenario["offhand_dps_factor"] = offhand_factor
            calibrated = profile_scenario(name, mode)
            calibrated["caps"] = {**scenario.get("caps", {}), **calibrated["caps"]}
            if calibrated.get("reference_ranks"):
                bonuses = defaultdict(float)
                for operation in operations:
                    rank = calibrated["reference_ranks"].get(str(operation["entry"]), 0)
                    if rank and operation["kind"] == "add":
                        for stat in operation["stats"]:
                            bonuses[stat] += operation["factors"][rank - 1]
                if dict(bonuses) != calibrated.get("reference_bonuses", {}):
                    raise ValueError(f"Recheck reference talent bonuses for {name}")
                calibrated["reference_bonuses"] = dict(bonuses)
            scenario.update(calibrated)
            scenario["provisional_weights"] = advice_review["exchange_rates"] == "provisional"
            evidence = advice_review["profiles"][name]
            if uncertain := evidence.get("uncertain_stats"):
                scenario["uncertain_stats"] = uncertain
            if name in {"Paladin/Protection", "Paladin/Retribution"}:
                # Judgements can also use a ranged attack table. The reviewed
                # hybrid model does not establish a ranged marginal share.
                scenario["unpriced_ranged_hit"] = True
            from tools.forever_purposes import purpose_models
            scenario["purpose_models"] = purpose_models(name, mode, weights, weight_review()["profiles"][name])
            if authored and mode == authored["mode"]:
                if not any(purpose["id"] == authored["purpose"] for purpose in scenario["purpose_models"]):
                    raise ValueError(f"Unknown published-build purpose for {name}/{mode}")
                scenario["published_builds"] = published_builds(authored, name, mode)
                scenario["published_build_purpose"] = authored["purpose"]
                scenario["published_build_selectors"] = selectors
            if mode == "pre_raid":
                benchmark = evidence["pre_raid_benchmarks"][0]
                comparison = benchmark["crit_comparison"]
                ep = benchmark["ep"]
                sensitivity = round(ep["StatCritRating"] * 14 * comparison["destination_anchor"]
                                    / ep[comparison["source_anchor"]], 6)
                for purpose in scenario["purpose_models"]:
                    if purpose["id"] in {"damage", "threat", "throughput"}:
                        purpose["crit_sensitivity"] = sensitivity
                    if purpose["id"] == "damage" and evidence.get("compare_spell_rotations"):
                        purpose["spell_damage_sensitivity"] = spell_rotation_weights(evidence, weights[0][2]["strength"])
            if settings.get("form_attack_period"):
                scenario["form_attack_period"] = settings["form_attack_period"]
                scenario["form_min_level"] = rules["spec_policies"][name]["form_level"]
            if sets:
                scenario["sets"] = [{key: row[key] for key in ("set_id", "pieces", "stats")} for row in sets]
            if racials := [row for row in snapshot.get("racial_scaling", []) if row["race_id"] in allowed_personas]:
                scenario["racial_scaling"] = racials
            scenarios[mode] = scenario
            pool_items = {key: items[mode][key] for pool in pools.values() for key, _ in pool}
            routes = {identity(item): [source_identity(route) for route in item["sources"]]
                      for item in source_items[mode] if identity(item) in pool_items}
            bindings[f"{name}/{mode}"] = digest({"model_version": VERSION, "client_build": model["client_build"],
                "profile_version": (leveling if mode == "leveling" else pre_raid)["version"], "rules_version": rules["version"],
                "operations": operations, "ability": ability and snapshot["ability_triggers"][str(ability["spell"])],
                "traits": selected_traits, "scenario": scenario, "candidate_facts": pool_items,
                "unresolved": settings["unresolved"], "uncertainty": uncertainty, "weapon_speed_proc": proc_rule,
                "routes": routes, "enchants": enchants, "reviewed_enchants": enchant_rules,
                "weight_review": weight_review()["profiles"][name],
                **({"published_build_review": authored} if authored and mode == authored["mode"] else {}),
                **({"equipment_compatibility": compatibility} if compatibility else {})})
            # The exact gear-effect ledger supplies class-scoped observations.
            scenario["effect_benchmark"]["class"] = class_name
            if crit_domain:
                scenario["crit_domain"] = crit_domain
            if sets:
                scenario["set_effect_spells"] = {row["spell_id"]: True for row in sets}
        profiles[name] = {"entries": entry_ids, "operations": operations, "scenarios": scenarios,
                          "unresolved": settings["unresolved"], "uncertainty": uncertainty, "ability": ability,
                          "weapon_speed_proc": speed_proc}
    return {"version": VERSION, "build": int(model["client_build"].rsplit(".", 1)[-1]),
            "supported_builds": supported_runtime,
            "supported_profiles": supported_scopes, "profiles": profiles,
            "build_tuning": profile_build_tuning(snapshot, profiles),
            "traits": traits, "items": items, "enchants": enchants, "triggers": snapshot["ability_triggers"],
            "enchant_rules": enchant_rules, "temporary_weapon_rules": temporary_weapon_rules,
            "effect_client_builds": supported_effect_builds(),
            **({"item_sets": item_sets} if item_sets else {}), **({"set_names": set_names} if set_names else {})}, bindings


def read_model(snapshots: dict | None = None) -> tuple[dict, dict] | None:
    path = FOREVER_CANONICAL_DIR / "scoring_model.json"
    if not path.is_file():
        return None
    model = load_json(path)
    url = model_url(model)
    snapshot = (snapshots or {}).get(url) if snapshots is not None else load_json(snapshot_path(url))
    if not snapshot or snapshot["page_type"] != "mechanics":
        raise ValueError("Missing registered Forever scoring snapshot")
    return model, snapshot


def review_issues(model: dict, snapshot: dict, bindings: dict) -> list[str]:
    records = evidence_index({snapshot["url"]: snapshot})
    issues = []
    for key, current in bindings.items():
        try:
            approval = model["approvals"][key]
            if (not has_review(approval) or approval.get("client_build") != model["client_build"]
                    or approval["input_digest"] != current):
                raise ValueError("scoring inputs changed or review is missing")
            check_evidence_refs(approval, records)
        except (KeyError, TypeError, ValueError) as exc:
            issues.append(f"{key}: {exc}")
    for key in sorted(model["approvals"].keys() - bindings.keys()):
        issues.append(f"{key}: no matching scoring context")
    return issues


def reviewed_runtime_model(snapshots: dict | None = None, documents: dict | None = None) -> dict:
    source = read_model(snapshots)
    if source is None:
        return {}
    model, snapshot = source
    runtime, bindings = compile_model(model, snapshot, documents)
    issues = review_issues(model, snapshot, bindings)
    if issues:
        raise ValueError("Stale or missing Forever scoring approvals: " + "; ".join(issues))
    access_ids, access_windows = {}, []
    for profile in runtime["profiles"].values():
        for scenario in profile["scenarios"].values():
            for slot, pool in scenario["pools"].items():
                packed = []
                for key, access in pool:
                    signature = tuple((race, tuple(map(tuple, windows))) for race, windows in sorted(access.items()))
                    if signature not in access_ids:
                        access_windows.append(access)
                        access_ids[signature] = len(access_windows)
                    packed.append([key, access_ids[signature]])
                scenario["pools"][slot] = packed
    runtime["access_windows"] = access_windows
    return runtime


def refresh_review_scope(changed_items: set[int], newer_builds: list[int]) -> dict:
    result = {"changed_item_ids": sorted(changed_items), "newer_client_builds": sorted(newer_builds),
              "existing_contexts_to_recheck": {}}
    if not changed_items and not newer_builds:
        return result
    try:
        model, snapshot = read_model()
        runtime, _ = compile_model(model, snapshot)
        for name, profile in sorted(runtime["profiles"].items()):
            for mode, scenario in sorted(profile["scenarios"].items()):
                items = runtime["items"][mode]
                affected = {items[key]["id"] for pool in scenario["pools"].values() for key, _ in pool
                            if items[key]["id"] in changed_items}
                if affected or newer_builds:
                    result["existing_contexts_to_recheck"][f"{name}/{mode}"] = sorted(affected)
    except (OSError, KeyError, TypeError, ValueError) as exc:
        result["scoring_input_error"] = str(exc)
    return result


def scoring_audit(*, strict: bool = False, lua: str | None = None, input_dir: Path | None = None,
                  include_breakdowns: bool = False) -> dict:
    try:
        snapshots, documents = None, None
        if input_dir is not None:
            from tools.forever import derive, read_snapshots
            from tools.forever_leveling import documents as leveling_documents

            snapshots = read_snapshots(input_dir)
            documents = {**derive(snapshots, include_leveling=False), **leveling_documents(snapshots)}
        model, snapshot = read_model(snapshots)
        runtime, bindings = compile_model(model, snapshot, documents)
        issues = review_issues(model, snapshot, bindings)
        required = {f"{class_name}/{spec}/{mode}" for class_name, spec in roster() for mode in MODES}
        missing = sorted(required - bindings.keys())
        validation = {}
        if strict:
            from tools.forever_scoring_checks import reference_issues, reference_ranking_issues, validation_issues
            from tools.forever_stat_audit import stat_arithmetic_issues

            issues.extend(reference_issues())
            fixture_issues, verified, breakdowns = validation_issues(model, runtime, bindings, lua)
            issues.extend(fixture_issues)
            validation = {"required_contexts": len(required), "validated_contexts": verified,
                          "missing_contexts": missing}
            arithmetic_issues, arithmetic_summary = stat_arithmetic_issues(model, runtime, lua, packaged=input_dir is None)
            issues.extend(arithmetic_issues)
            validation["stat_arithmetic"] = arithmetic_summary
            if input_dir is None:
                ranking_issues, ranking_summary = reference_ranking_issues(lua)
                issues.extend(ranking_issues)
                validation["reference_rankings"] = ranking_summary
            if include_breakdowns:
                validation["swap_breakdowns"] = breakdowns
        return {"ok": not issues and (not strict or not missing), "issues": issues,
                "client_build": model["client_build"], **validation,
                "mechanics": evidence_ref(snapshot["url"], {snapshot["url"]: snapshot}),
                "scoring_profiles": sorted(runtime["profiles"]),
                "reference_profiles": [key for key in sorted("/".join(row) for row in roster()) if key not in runtime["profiles"]],
                "candidate_counts": {key: {mode: sum(len(pool) for pool in value["scenarios"][mode]["pools"].values())
                                           for mode in MODES} for key, value in runtime["profiles"].items()},
                "bindings": bindings}
    except (OSError, KeyError, TypeError, ValueError) as exc:
        return {"ok": False, "issues": [str(exc)]}
