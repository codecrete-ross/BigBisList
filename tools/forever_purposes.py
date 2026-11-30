"""Compile explicit uses of the reviewed coefficients, without inventing new ratios.

The projections are estimates, not combat simulations. A marginal boss
benchmark is never transplanted into a leveling band. DPS Guide ranks use
the leveling Damage projection, and Solo retains the original leveling weights.
"""
from __future__ import annotations

from tools.project import dataset_json
from tools.forever_stats import agility_conversion, attribute_review

SURVIVAL = {"stamina", "armor", "bonus_armor", "defense", "dodge_percent", "parry_percent",
            "block_percent", "block_value", "hp5", "health", "proc_hps"}
RECOVERY = {"mp5", "spirit", "intellect"}
DEFENSIVE_RESISTANCES = {"arcane_resistance", "fire_resistance", "frost_resistance",
                         "nature_resistance", "shadow_resistance", "holy_resistance"}
HEALING = {"healing_power", "spell_power", "crit_percent", "haste_percent", "spell_crit_percent",
           "spell_haste_percent", "intellect", "mp5", "spirit", "proc_hps"}


def purpose_models(name: str, mode: str, bands: list, review: dict) -> list[dict]:
    policy = dataset_json("forever", "purpose_review")
    record = policy["profiles"][name]
    role = review["role"]
    definitions = policy["roles"][role]
    result = []
    for definition in definitions:
        kind = definition["id"]
        weights = []
        for low, high, original in bands:
            values = dict(original)
            alternatives = review.get("alternative_weights", []) if mode == "pre_raid" else []
            if kind == "survival":
                # Agility's original coefficient combines offense and avoidance;
                # retain it conservatively and disclose that limitation.
                values = {key: value if key in SURVIVAL or key == "agility" else 0
                          for key, value in values.items()}
            elif kind == "threat":
                if alternatives:
                    values.update(alternatives[0])
                values = {key: 0 if key in SURVIVAL or key in {"healing_power", "mp5", "spirit"}
                          else max(0, value) for key, value in values.items()}
                # An omitted Block Chance coefficient invokes the existing
                # physical-survival fallback. Threat must explicitly disable it.
                values.update(dict.fromkeys(SURVIVAL, 0))
                # Shield Slam and block-triggered attacks can give block stats
                # measured offensive value. Preserve those benchmark terms,
                # but never multiply them by the physical-survival formula.
                for stat in ("block_percent", "block_value"):
                    if alternatives:
                        values[stat] = max(0, alternatives[0].get(stat, 0))
                if mode == "leveling" and (conversion := record.get("leveling_threat_ap_per_strength")):
                    values["strength"] = conversion * values["attack_power"]
            elif kind == "throughput":
                if alternatives:
                    values.update(alternatives[0])
                else:
                    values = {key: 0 if key in RECOVERY or key in SURVIVAL else value
                              for key, value in values.items()}
            elif kind == "short_fight":
                if not alternatives:
                    continue
                values.update(alternatives[0])
            if kind in {"damage", "short_fight"}:
                values = {key: 0 if key in SURVIVAL else value for key, value in values.items()}
                if mode == "leveling":
                    # The leveling Intellect coefficient is a flat mana budget.
                    # The scorer still applies talent conversions to damage stats.
                    values.update(dict.fromkeys(RECOVERY | DEFENSIVE_RESISTANCES | {"healing_power"}, 0))
            elif kind in {"sustained", "throughput"}:
                values = {key: value if key in HEALING else 0 for key, value in values.items()}
            if low < 10 and name == "Druid/Feral tank":
                continue  # No bear form: do not claim a tanking baseline yet.
            if not any(value > 0 for value in values.values()):
                continue
            weights.append([low, high, values])
        if not weights:
            continue
        dungeon = mode == "leveling" and (role == "tank" or kind == "damage")
        result.append({**definition, "weights": weights, "version": policy["version"],
                       "confidence": "estimate", "source": record["priority_url"],
                       "scope": "dungeon" if dungeon else mode,
                       "qualification": record["qualification"]})
        if kind == "damage" and mode == "pre_raid":
            result[-1]["label"] = "Pre-Raid"
        if mode == "pre_raid" and record.get("defense_reference"):
            result[-1]["defense_reference"] = record["defense_reference"]
        if dungeon:
            result[-1]["enemy_level_delta"] = 2
            result[-1]["expertise_curve"] = [[6, 1]]
        if mode == "leveling" and kind in {"damage", "threat"}:
            result[-1]["unbounded_attack_tradeoffs"] = True
        if mode == "leveling" and kind in {"damage", "throughput"} and review["crit_shares"].get("spell", 0) > 0:
            # These projections remove the mana slope. The class table now
            # supplies the separate combat benefit without double counting.
            if all(values.get("intellect", 0) == 0 and values.get("crit_percent", 0) > 0 for _, _, values in weights):
                result[-1]["intellect_crit"] = attribute_review()["classes"][name.split("/")[0]]["spell_crit_per_intellect"]
        if kind == "threat":
            result[-1]["shield_block"] = False
            result[-1]["agility_conversion"] = agility_conversion(name)
            if name == "Paladin/Protection" or (name == "Warrior/Protection" and mode == "leveling"):
                result[-1]["block_threat_unmodeled"] = True
            if mode == "leveling":
                result[-1]["unpriced_crit"] = True
                if review["crit_shares"].get("spell"):
                    result[-1]["spell_crit_from_intellect"] = attribute_review()["classes"][name.split("/")[0]][
                        "spell_crit_per_intellect"]
    return result
