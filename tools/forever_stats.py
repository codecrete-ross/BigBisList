"""Forever combat-rating units and marginal reference-stat calculations."""
from __future__ import annotations

from functools import lru_cache

from tools.project import dataset_json

# Forever's level-independent client gametable units. Keep source ratings until
# the scoring boundary, where tooltip percentages can take precedence once.
RATING_UNITS = {
    "hit_rating": ("hit_percent", 10), "crit_rating": ("crit_percent", 14),
    "haste_rating": ("haste_percent", 10), "expertise_rating": ("expertise", 10),
    "defense_rating": ("defense", 1), "dodge_rating": ("dodge_percent", 12),
    "parry_rating": ("parry_percent", 15), "block_rating": ("block_percent", 5),
    "spell_hit_rating": ("spell_hit_percent", 10), "spell_crit_rating": ("spell_crit_percent", 14),
    "spell_haste_rating": ("spell_haste_percent", 10),
    "melee_hit_rating": ("melee_hit_percent", 10), "ranged_hit_rating": ("ranged_hit_percent", 10),
    "melee_crit_rating": ("melee_crit_percent", 14), "ranged_crit_rating": ("ranged_crit_percent", 14),
    "melee_haste_rating": ("melee_haste_percent", 10), "ranged_haste_rating": ("ranged_haste_percent", 10),
}
SCHOOL_DAMAGE = ("arcane_damage", "fire_damage", "frost_damage", "holy_damage", "nature_damage", "shadow_damage")


def normalized_stats(stats: dict) -> dict:
    result = dict(stats)
    for rating, (stat, divisor) in RATING_UNITS.items():
        if rating in result:
            result.setdefault(stat, result.pop(rating) / divisor)
    return result


def marginal_points(amount: float, bonus: float, curve: list) -> float:
    total, previous = 0.0, 0.0
    for cap, share in curve:
        total += (max(0, min(amount + bonus, cap) - previous)
                  - max(0, min(bonus, cap) - previous)) * share
        previous = cap
    return total


def hit_segments(curve: dict, level: int, enemy_delta: int | None) -> list:
    if level >= 60 and enemy_delta is None:
        return curve["segments"]
    spell = curve["channel"] == "spell"
    delta = enemy_delta or 0
    boss_cap = 17 if spell else 8
    base = boss_cap if delta >= 3 else (4 + delta if spell else 5 + delta * .5)
    return [(base + max(0, cap - boss_cap), share) for cap, share in curve["segments"]]


def hit_points(stats: dict, curves: list, level: int, talents: dict | None = None,
               enemy_delta: int | None = None) -> float:
    talents = talents or {}
    total = 0.0
    for curve in curves:
        general = stats.get("hit_percent", 0)
        channel = curve["channel"]
        amount = general + stats.get(channel + "_hit_percent", 0)
        if channel == "offhand":
            amount += stats.get("melee_hit_percent", 0)
        bonus = talents.get("hit_percent", 0) + talents.get(channel + "_hit_percent", 0)
        if channel != "spell":
            amount += stats.get("physical_hit_percent", 0)
            bonus += talents.get("physical_hit_percent", 0)
        if channel == "offhand":
            bonus += talents.get("melee_hit_percent", 0)
        total += marginal_points(amount, bonus, hit_segments(curve, level, enemy_delta))
    return total


def weight_review() -> dict:
    return dataset_json("forever", "stat_weight_review")


@lru_cache(maxsize=1)
def published_build_review() -> dict:
    return dataset_json("forever", "published_build_scoring")


@lru_cache(maxsize=1)
def school_damage_review() -> dict:
    return dataset_json("forever", "school_damage_review")


@lru_cache(maxsize=1)
def stat_advice_review() -> dict:
    return dataset_json("forever", "stat_advice_review")


def school_damage_weights(name: str, mode: str, low: int, weights: dict) -> dict:
    """Allocate the generic damage weight over the spells in the reviewed workload."""
    review = school_damage_review()
    profile = review["profiles"][name]
    result = dict(weights)
    if mode == "leveling":
        bands = profile["leveling"]
        shares = bands[0 if len(bands) == 1 else review["leveling_bands"].index(low)]
    else:
        source = profile["pre_raid"]
        if source.get("published_builds"):
            return weights
        schools = source.get("schools", [])
        if not source.get("benchmark"):
            for stat in SCHOOL_DAMAGE:
                if result.get(stat) and stat.removesuffix("_damage") not in schools:
                    result[stat] = 0
            return result
        bench = next(row for row in stat_advice_review()["profiles"][name]["pre_raid_benchmarks"]
                     if row["variant"] == source["benchmark"])["ep"]
        shares = {school: bench[f"Stat{school.title()}Damage"] / bench["StatSpellDamage"] for school in schools}
    generic = weights.get("spell_damage", 0)
    total = sum(shares.values())
    if shares and (not generic or any(f"{school}_damage" not in SCHOOL_DAMAGE for school in shares)
                   or not all(0 < share <= 1 for share in shares.values()) or total > 1.00015):
        raise ValueError(f"Invalid school damage allocation for {name}/{mode}/{low}")
    for stat in SCHOOL_DAMAGE:
        if result.get(stat):
            result[stat] = 0
    for school, share in shares.items():
        result[f"{school}_damage"] = round(generic * share / max(1, total), 6)
    return result


def spell_rotation_weights(profile: dict, strength: float) -> list[dict]:
    """Use the generic, Holy and Intellect slopes measured in each Retribution run."""
    rotations = []
    for benchmark in profile["pre_raid_benchmarks"]:
        ep = benchmark["ep"]
        factor = strength / ep["StatStrength"]
        spell = round(ep["StatSpellDamage"] * factor, 6)
        rotations.append({"spell_damage": spell, "spell_power": spell,
                          "holy_damage": round(ep["StatHolyDamage"] * factor, 6),
                          "intellect": round(ep["StatIntellect"] * factor, 6)})
    return rotations


@lru_cache(maxsize=1)
def attribute_review() -> dict:
    return dataset_json("forever", "attribute_conversions")


def agility_conversion(name: str) -> dict:
    class_name, spec = name.split("/")
    review = attribute_review()
    facts = review["classes"][class_name]
    sheet = review["character_sheet"]
    cat = name == "Druid/Feral dps"
    # Generic AP includes ranged output. Agility's additional melee AP needs
    # the part of that coefficient left after removing the ranged value.
    melee = facts["attack_power_per_agility"] if class_name != "Hunter" or spec == "Survival" else 0
    ranged = facts["ranged_attack_power_per_agility"] if class_name == "Hunter" else 0
    return {"crit": facts["crit_per_agility"], "attack_power": melee, "ranged_attack_power": ranged,
            "armor": sheet["armor_per_agility"],
            **({"separate_melee_ap": True} if name == "Hunter/Survival" else {}),
            **({"cat_attack_power": sheet["cat_attack_power_per_agility"], "cat_level": 20} if cat else {})}


def profile_scenario(name: str, mode: str) -> dict:
    review = weight_review()["profiles"][name]
    scenario = {"hit_curves": review["hit_curves"], "caps": {"expertise": review["expertise_cap"]}}
    scenario["expertise_curve"] = review["expertise_curve"] if mode == "pre_raid" else [[5, 1]]
    scenario["crit_shares"] = review["crit_shares"]
    if review["role"] in {"melee", "ranged"}:
        scenario["agility_conversion"] = agility_conversion(name)
    if mode == "pre_raid":
        published = published_build_review()["profiles"].get(name)
        reference = published if published and published["mode"] == mode else review
        scenario["reference_ranks"] = reference["reference_ranks"]
        scenario["reference_bonuses"] = reference.get("reference_bonuses", {})
        # A published marginal hit coefficient already includes the reference
        # talents. Normalize the curve's initial slope at those passive ranks.
        # Fury's off-hand hit talent can already be beyond the specials cap.
        slope = round(hit_points({"hit_percent": .0001}, review["hit_curves"], 60,
                                 scenario["reference_bonuses"]) / .0001, 6)
        if slope <= 0:
            raise ValueError(f"No marginal hit channel remains in {name}'s reference")
        scenario["hit_curves"] = [{**curve, "segments": [[cap, share / slope] for cap, share in curve["segments"]]}
                                  for curve in review["hit_curves"]]
        if review.get("offhand_dps_factor"):
            scenario["offhand_dps_factor"] = review["offhand_dps_factor"]
        if review.get("alternative_weights"):
            scenario["weight_alternatives"] = review["alternative_weights"]
    return scenario


def reference_score(item: dict, weights: dict, scenario: dict, level: int = 60, *, slot: str | None = None) -> float:
    """Use the loadout scorer for editorial pools as well as the shipped Guide."""
    from tools.forever_scoring import swap_score
    from tools.forever_item_effects import attach_rules

    position = {"Main Hand": 16, "One Hand": 16, "Two Hand": 16, "Off Hand": 17,
                "Ranged": 18, "Trinket": 13}.get(slot or item.get("slot"), 1)
    facts = {**item, "stats": normalized_stats(item.get("stats", {})), "shield": item.get("armor_type") == "Shield"}
    if "effect_rules" not in facts:
        facts.update(attach_rules(item))
    for key in ("dps", "armor", "weapon_speed", "weapon_min_damage", "weapon_max_damage"):
        if isinstance(item.get(key), (int, float)):
            facts["stats"][key] = item[key]
    from tools.recommend_leveling import separate_weapon_dps
    separate_weapon_dps(item, facts["stats"])
    return round(swap_score({position: facts}, weights, [], {}, scenario,
                            race_id=scenario.get("reference_race_id"), level=level)[0], 6)


def reference_scenario(name: str, role: str, mode: str, catalog: dict, level: int = 60) -> dict:
    from tools.forever_effect_benchmarks import policy, preset
    from tools.forever_scoring import read_model
    from tools.project import dataset_json

    model, snapshot = read_model()
    settings = model["profiles"][name]
    actor = next(row for row in dataset_json("forever", "leveling_rules")["races"] if name.split("/")[0] in row["classes"])
    scenario = {**model["scenarios"][mode], **settings.get("scenario_overrides", {}).get(mode, {}), **profile_scenario(name, mode),
                "effect_benchmark": preset(role, mode, name),
                "racial_scaling": snapshot.get("racial_scaling", []), "reference_race_id": actor["id"],
                "crit_domain": "spell" if role in {"caster", "healer"} else "physical"}
    for low, identifier in policy()["reference_weapons"]:
        if low > level:
            break
        stats = catalog[str(identifier)]["stats"]
        scenario["isolated_swing_damage"] = (stats["weapon_min_damage"] + stats["weapon_max_damage"]) / 2
        scenario["isolated_swing_seconds"] = stats["weapon_speed"]
    return scenario
