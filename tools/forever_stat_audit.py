"""Check Forever source arithmetic against the shipped scorer and ranks."""
from __future__ import annotations

from hashlib import sha256
import json
from math import isclose
import subprocess

from tools.forever_stats import SCHOOL_DAMAGE, attribute_review, published_build_review, school_damage_review, school_damage_weights, weight_review
from tools.project import FOREVER_CANONICAL_DIR, ROOT, dataset_json, load_json, lua_value

ATTACK_TERMS = ("strength", "attack_power", "ranged_attack_power", "crit_percent", "hit_percent")


def source_digest(value: dict) -> str:
    return sha256(json.dumps(value, sort_keys=True, separators=(",", ":")).encode()).hexdigest()


def primary_coefficient_issues(name: str, primary: dict, evidence: dict, columns: dict) -> list[str]:
    source = primary["source_weights"]
    actual = primary["weights"]
    trace = evidence["normalization"]
    issues = []
    numeric_source = {**source, "weights": {key: float(value) for key, value in source["weights"].items()}}
    if source_digest(numeric_source) != trace["source_sha256"]:
        issues.append(f"{name}: primary numeric inputs differ from the captured GearMatic scale")
    factor = trace["destination_anchor"] / source["weights"][trace["anchor"]]
    retained = trace["retained_or_omitted"]
    for field, amount in source["weights"].items():
        if field not in columns:
            continue
        target, units = columns[field]
        expected = amount * factor * units
        if target in retained:
            exception = retained[target]
            if (exception["source"] != field or not exception["reason"].strip()
                    or not isclose(exception["observed_source_projection"], expected, abs_tol=0.000001)
                    or actual.get(target) != exception["retained"]):
                issues.append(f"{name}/{target}: retained or omitted coefficient drifted")
        elif not isclose(actual.get(target, float("inf")), expected, abs_tol=0.00003):
            issues.append(f"{name}/{target}: source normalization gives {expected:.6f}, found {actual.get(target)}")
    return issues


def alternate_coefficient_issues(name: str, primary: dict, old_comparison: dict, key: str) -> list[str]:
    alternates = primary.get("alternative_weights")
    if not alternates:
        return []
    values = alternates[0]
    _, source = old_comparison[key]
    point = "### Per point~"
    percent = "### Per 1 %~"
    if primary["role"] == "healer":
        expected = {
            "crit_percent": source[percent + "Spell crit"], "haste_percent": source[percent + "Casting speed"],
            "intellect": source[point + "Intellect"], "spirit": max(0, source.get(point + "Spirit", 0)),
            "mp5": max(0, source.get(point + "Mana per 5 s", 0)),
        }
    elif primary["role"] == "tank":
        bear = name == "Druid/Feral tank"
        weapon = "### Per 1 weapon DPS~Main-hand weapon DPS"
        factor = 1.1 if bear else 2.5 / source[weapon]
        expected = {
            "agility": source[point + "Agility"] * factor, "strength": source.get(point + "Strength", 1) * factor,
            "attack_power": source[point + "Attack power"] * factor,
            "crit_percent": source[percent + "Crit"] * factor, "haste_percent": source[percent + "Attack speed"] * factor,
            "expertise": source[point + "Expertise"] * 10 * factor,
            "block_percent": source.get(point + "Block", 0) * 5 * factor,
            "block_value": source.get(point + "Block value", 0) * factor,
            "hit_percent": source[percent + "Hit"] * factor if bear else primary["weights"]["hit_percent"],
        }
        if not bear:
            expected["dps"] = 2.5
        if name == "Paladin/Protection":
            spell = source[point + "Spell damage"] * factor
            expected.update(spell_power=spell, spell_damage=spell,
                            holy_damage=source[point + "Holy damage"] * factor,
                            intellect=source[point + "Intellect"] * factor, mp5=source[point + "Mana per 5 s"] * factor)
    elif name == "Hunter/Survival":
        factor = 2.1
        ranged = source[point + "Ranged attack power"]
        expected = {
            "ranged_dps": source["### Per 1 weapon DPS~Ranged weapon DPS"] * factor,
            "strength": source[point + "Strength"] * factor, "intellect": source[point + "Intellect"] * factor,
            "crit_percent": source[percent + "Crit"] * factor,
            "expertise": source[point + "Expertise"] * 10 * factor, "haste_percent": source[percent + "Attack speed"] * factor,
            "attack_power": (source[point + "Attack power"] + ranged) * factor,
            "ranged_attack_power": ranged * factor,
        }
    else:
        return []  # Destruction's school split is an editorial variant.
    return [f"{name}/{stat}: pinned alternate normalization differs"
            for stat, expected_value in expected.items()
            if not isclose(values.get(stat, float("inf")), expected_value, abs_tol=0.00003)]


def base_leveling_weights(evidence: dict, defaults: dict) -> dict:
    weights = dict(defaults[evidence["role_default"]])
    for stage in ("band_overrides", "weight_revision", "character_model", "scenario_overrides"):
        weights.update(evidence[stage])
    return weights


def point_expectations(weights: dict, shares: dict, class_facts: dict, level: int,
                       name: str, converted: bool, armor_per_agility: float, cat_attack_power: float) -> dict:
    crit = weights.get("crit_percent", 0)
    typed = {channel: crit * shares.get(channel, 0) for channel in ("physical", "melee", "ranged", "spell")}
    result = {"crit": crit, "typed": typed, "agility": weights.get("agility", 0)}
    if converted:
        class_name, spec = name.split("/")
        attack = class_facts["attack_power_per_agility"]
        if class_name == "Hunter" and spec != "Survival":
            attack = 0
        if name == "Druid/Feral dps" and level >= 20:
            attack += cat_attack_power
        ranged = class_facts["ranged_attack_power_per_agility"] if class_name == "Hunter" else 0
        bonus = {"physical_crit_percent": class_facts["crit_per_agility"][level - 1] / 10_000,
                 "attack_power": attack, "ranged_attack_power": ranged, "armor": armor_per_agility}
        power = weights.get("attack_power", 0)
        if name == "Hunter/Survival":
            bonus["melee_attack_power"] = bonus.pop("attack_power")
            power -= weights.get("ranged_attack_power", 0)
        result.update(equivalent=bonus,
                      agility=typed["physical"] * bonus["physical_crit_percent"]
                      + power * attack + weights.get("ranged_attack_power", 0) * ranged
                      + weights.get("armor", 0) * armor_per_agility)
    return result


def cap_expectations(values: dict, scenario: dict, mode: str, policy: dict) -> dict:
    result = {}
    delta = policy.get("enemy_level_delta", 0)
    if coefficient := values.get("hit_percent"):
        samples = []
        typed = {}
        for amount in (1, 4, 5, 6, 7, 8, 16, 17, 18, 24, 25, 27, 28):
            points = 0
            for curve in scenario["hit_curves"]:
                channel = curve["channel"]
                spell = channel == "spell"
                reference = 17 if spell else 8
                primary = reference if mode == "pre_raid" else (4 + delta if spell else 5 + delta / 2)
                bonuses = scenario.get("reference_bonuses", {})
                bonus = bonuses.get("hit_percent", 0) + bonuses.get(f"{channel}_hit_percent", 0)
                if channel != "spell":
                    bonus += bonuses.get("physical_hit_percent", 0)
                if channel == "offhand":
                    bonus += bonuses.get("melee_hit_percent", 0)
                start = 0
                for cap, share in curve["segments"]:
                    end = primary + max(0, cap - reference)
                    credit = max(0, min(amount + bonus, end) - max(bonus, start)) * share * coefficient
                    points += credit
                    if amount == 1:
                        accepted = [channel]
                        if channel != "spell":
                            accepted.append("physical")
                        if channel == "offhand":
                            accepted.append("melee")
                        for kind in accepted:
                            typed[kind] = typed.get(kind, 0) + credit
                    start = end
            samples.append([amount, points])
        result["hit"] = samples
        result["typed_hit"] = {channel: typed.get(channel, 0) for channel in ("physical", "melee", "ranged", "spell")}
    if coefficient := values.get("expertise"):
        curve = policy.get("expertise_curve", scenario["expertise_curve"])
        bonus = scenario.get("reference_bonuses", {}).get("expertise", 0)
        result["expertise"] = [
            [amount, coefficient * sum(max(0, min(amount + bonus, cap) - max(start, bonus)) * share
                                       for start, (cap, share) in zip([0] + [step[0] for step in curve], curve))]
            for amount in (1, 5, 6, 6.5, 8, 14, 15)
        ]
    return result


def check_packaged_points(lua: str | None, cases: list[dict], pairs: list[dict]) -> tuple[list[str], int, int]:
    from tools.forever_scoring_checks import find_lua51

    executable = find_lua51(lua)
    if not executable:
        return ["Lua 5.1 is required to audit shipped stat arithmetic"], 0, 0
    script = r'''
for _, file in ipairs({"DataForever", "GuideDataForever", "GuideRanksForever", "Config",
        "ForeverScoring", "ForeverGearRating", "DataIndex", "ForeverGuide"}) do dofile(file .. ".lua") end
assert(BigBiSListData.guide_index, "The packed Guide was discarded")
GetBuildInfo = function() return "Forever", BigBiSListData.stat_rank.roll_build end
local rating, scoring = BigBiSList.ForeverGearRating, BigBiSList.ForeverScoring
local cases, pairsToCheck = ''' + lua_value(cases) + ", " + lua_value(pairs) + r'''
local function number(actual, expected, label)
    assert(type(actual) == "number" and math.abs(actual - expected) <= .00011,
        label .. ": expected " .. expected .. ", observed " .. tostring(actual))
end
local function weightsAt(bands, level)
    for _, band in ipairs(bands) do if band[1] <= level and level <= band[2] then return band[3] end end
end
local function checkLevelingOrder(context, label)
    local packed = assert(rating:GetPackedGuide(context))
    local uncached = {}
    for key, value in pairs(context) do uncached[key] = value end
    uncached.catalog, uncached.referenceScores = nil, nil
    for _, slot in ipairs(BigBiSList.slotOrder) do
        local read = packed[slot] and not packed[slot].core and rating:GetPackedScoredChoices(context, slot)
        local first, second
        if read then first, second = read(), read() end
        if first and second then
            for _, choice in ipairs({first, second}) do
                local live = assert(rating:GetReferenceCandidate(context, choice.item, slot))
                local fresh = rating:GetUnfilteredReferenceEntry(uncached, choice.item, slot)
                local itemLabel = label .. " for " .. choice.item.key
                number(choice.score, fresh.score, itemLabel .. " in packed Guide")
                number(live.score, fresh.score, itemLabel .. " in reference cache")
            end
            assert(first.score >= second.score, label .. " packed leveling order")
            return
        end
    end
    error(label .. " has no real packed leveling pair")
end
local packedBands = 0
for _, case in ipairs(cases) do
    local class, spec = case.class, case.spec
    local preset = assert(scoring:GetPreset(class, spec, case.mode))
    local phase = case.mode == "pre_raid" and "PR" or "LEVELING"
    local actor = preset.personas[case.race] or preset.personas[tostring(case.race)]
    local context = assert(rating:GetGuideContext(class, spec, phase, case.level, actor[1], actor[2]))
    local purposes = {}
    for _, candidate in ipairs(rating:GetPurposeContexts(context)) do purposes[candidate.purpose.id] = candidate end
    for id, expected in pairs(case.purposes) do
        local selected = id == "reference" and {referenceScenario=preset, weights=weightsAt(preset.weights, case.level)}
            or id == "solo" and {referenceScenario=preset, weights=context.soloWeights}
            or assert(purposes[id], case.name .. " missing " .. id)
        local function score(stats)
            local gear = {[1]={stats=stats}}
            return scoring.ScoreLoadout(gear, selected.weights, {}, {}, selected.referenceScenario, nil, case.level)
        end
        local label = case.name .. "/" .. id
        for stat, coefficient in pairs(expected.coefficients) do
            number(selected.weights[stat], coefficient, label .. " coefficient for " .. stat)
        end
        number(score({crit_percent=1, crit_rating=14}), expected.crit, label .. " unified crit")
        number(score({crit_rating=14}), expected.crit, label .. " crit rating")
        number(score({agility=1}), expected.agility, label .. " Agility")
        if expected.equivalent then number(score(expected.equivalent), expected.agility, label .. " direct equivalence") end
        for channel, value in pairs(expected.typed) do number(score({[channel.."_crit_percent"]=1}), value, label .. " " .. channel) end
        for stat, points in pairs(expected.power) do number(score({[stat]=1}), points, label .. " " .. stat) end
        for stat, points in pairs(expected.spell_damage) do
            number(score({[stat]=1}), points, label .. " points for " .. stat)
        end
        number(score({intellect=1}), expected.intellect, label .. " Intellect")
        if expected.intellect_rate then
            local direct = score({spell_crit_percent=expected.intellect_rate})
            number(score({intellect=1}), direct, label .. " Intellect and direct spell crit")
            number(score({intellect=1, spell_crit_percent=expected.intellect_rate}), 2 * direct, label .. " independent crit inputs")
        end
        assert((selected.referenceScenario.unbounded_attack_tradeoffs or false) == expected.uncertain,
            label .. " leveling confidence scope")
        assert(selected.referenceScenario.provisional_weights == true, label .. " provisional exchange rates")
        for stat, reason in pairs(expected.uncertain_stats or {}) do
            assert(selected.referenceScenario.uncertain_stats[stat] == reason, label .. " confidence for " .. stat)
        end
        if expected.hit then
            number(score({hit_percent=1, hit_rating=10}), score({hit_rating=10}), label .. " hit unit")
            for _, sample in ipairs(expected.hit) do
                number(score({hit_percent=sample[1]}), sample[2], label .. " hit cap at " .. sample[1])
            end
            for channel, points in pairs(expected.typed_hit) do
                number(score({[channel.."_hit_percent"]=1}), points, label .. " " .. channel .. " Hit")
                if channel ~= "physical" then
                    number(score({[channel.."_hit_rating"]=10}), points, label .. " " .. channel .. " Hit Rating")
                end
            end
        end
        if expected.expertise then
            for _, sample in ipairs(expected.expertise) do
                number(score({expertise=sample[1]}), sample[2], label .. " expertise cap at " .. sample[1])
            end
        end
        if expected.crit_sensitivity then
            number(selected.referenceScenario.crit_sensitivity, expected.crit_sensitivity, label .. " alternative crit")
        end
        if expected.spell_damage_sensitivity then
            local alternatives = selected.referenceScenario.spell_damage_sensitivity
            assert(#alternatives == #expected.spell_damage_sensitivity, label .. " rotation alternatives")
            for index, weights in ipairs(expected.spell_damage_sensitivity) do
                for stat, points in pairs(weights) do
                    number(alternatives[index][stat], points, label .. " alternative " .. stat)
                end
            end
        end
    end
    for _, id in ipairs(case.unsupported) do assert(not purposes[id], case.name .. " unexpectedly supports " .. id) end
    if phase == "LEVELING" then
        for _, level in ipairs(case.packed_levels) do
            local atLevel = assert(rating:GetGuideContext(class, spec, phase, level, actor[1], actor[2]))
            checkLevelingOrder(atLevel, case.name .. " at " .. level)
        end
        packedBands = packedBands + 1
    end
end
local ranked = 0
for _, case in ipairs(pairsToCheck) do
    local context = assert(rating:GetGuideContext(case.class, case.spec, "PR", 60, case.race, case.faction))
    local won
    for _, pool in ipairs(case.pools) do
        local data = assert(rating:GetPackedGuide(context))[pool.slot]
        if data and not data.core then
            local first
            for _, entry in ipairs(pool.items) do
                local packed = rating:GetPackedGuideEntry(context, pool.slot, tostring(entry[1]), 60)
                if packed and packed.score then
                    number(packed.score, entry[2], case.spec .. "/" .. pool.slot .. " packed score")
                    if first and first.score > packed.score then
                        assert(first.rank < packed.rank, case.spec .. "/" .. pool.slot .. " packed order")
                        ranked = ranked + 1
                        won = true
                        break
                    end
                    first = first or packed
                end
            end
        end
        if won then break end
    end
    assert(won, case.class .. "/" .. case.spec .. " has no real packed pair")
end
print(ranked, packedBands)
'''
    try:
        result = subprocess.run([executable, "-"], input=script, cwd=ROOT, encoding="utf-8",
                                capture_output=True, timeout=120)
    except (OSError, subprocess.TimeoutExpired) as exc:
        return [f"Shipped stat arithmetic failed to run: {exc}"], 0, 0
    if result.returncode:
        return [result.stderr.strip() or "Shipped stat arithmetic failed"], 0, 0
    ranked, bands = map(int, result.stdout.split())
    return [], ranked, bands


def stat_arithmetic_issues(model: dict, runtime: dict, lua: str | None, *, packaged: bool) -> tuple[list[str], dict]:
    from tools.forever import scoring_profiles
    from tools.forever_scoring import base_loadout
    from tools.forever_scoring_checks import checked_fixture

    audit = dataset_json("forever", "stat_arithmetic_review")
    weights = weight_review()
    attributes = attribute_review()
    leveling = dataset_json("forever", "leveling_scoring_profiles")
    purpose_roles = dataset_json("forever", "purpose_review")["roles"]
    advice = dataset_json("forever", "stat_advice_review")
    raid = scoring_profiles()
    roster = runtime["profiles"]
    evidence = audit["profiles"]
    issues = []
    target = load_json(FOREVER_CANONICAL_DIR / "reviewed_builds.json")["target_client"]
    if set(evidence) != set(roster) or audit["target_client"] != target:
        return ["Stat arithmetic review does not cover the current client and roster"], {}
    if (set(advice["profiles"]) != set(roster) or advice["client_build"] != audit["replay_client"]
            or advice["exchange_rates"] != "provisional"):
        return ["Stat advice evidence is missing its current Forever roster or confidence policy"], {}
    schools = school_damage_review()
    if (set(schools["profiles"]) != set(roster) or schools["client_build"] != advice["client_build"]
            or schools["leveling_bands"] != [1, 10, 20, 40]
            or any(len(row["leveling"]) not in (1, 4) for row in schools["profiles"].values())):
        return ["School damage review is missing a current client, spec or level band"], {}
    if source_digest(leveling["role_defaults"]) != audit["editorial_defaults_sha256"]:
        issues.append("The inherited leveling defaults differ from the reviewed editorial weights")
    if any(value != source_digest(attributes["classes"]) for value in attributes["scope_sha256_by_build"].values()):
        issues.append("The per-level attribute facts differ from the reviewed client-table scope")
    columns = audit["normalization_columns"]
    if [columns[key][1] for key in ("critrating", "hitrating", "hasterating", "expertiserating")] != [14, 10, 10, 10]:
        issues.append("The primary scale uses incorrect unit conversions")
    sheet = attributes["character_sheet"]
    rules = dataset_json("forever", "leveling_rules")
    cases, pairs = [], []
    available_purposes, intellect_purposes, uncertain_purposes = 0, 0, 0
    rank_rows = dataset_json("forever", "recommendation_audit")["rows"]
    actors = {row["id"]: row for row in rules["races"]}
    for raid_profile in raid["profiles"]:
        class_name, spec = raid_profile["class"], raid_profile["spec"]
        name = class_name + "/" + spec
        facts, profile, report = attributes["classes"][class_name], roster[name], evidence[name]
        primary = weights["profiles"][name]
        issues.extend(primary_coefficient_issues(name, primary, report, columns))
        slug = report["pinned_raid"]["url"].split("guides/")[1].removesuffix("/stats/")
        issues.extend(alternate_coefficient_issues(name, primary, weights["comparison"], slug))
        advice_profile = advice["profiles"][name]
        current = advice_profile["pre_raid_benchmarks"][0]
        comparison = current["crit_comparison"]
        ep = current["ep"]
        sensitivity = ep[comparison["source_stat"]] * 14 * comparison["destination_anchor"] / ep[comparison["source_anchor"]]
        if not isclose(sensitivity, comparison["weight"], abs_tol=0.000001):
            issues.append(f"{name}: current raid crit comparison failed normalization")
        for guide in advice_profile["priority"].values():
            if not guide.get("status") and not all(guide.get(key) for key in ("url", "author", "revision", "priority")):
                issues.append(f"{name}: a priority source is missing its author, date or advice")
        contexts = {(case["mode"], *case["levels"]): case for case in report["contexts"]}
        expected_contexts = {(mode, low, high) for mode, scenario in profile["scenarios"].items()
                             for low, high, _ in scenario["weights"]}
        if len(contexts) != len(report["contexts"]) or contexts.keys() != expected_contexts:
            issues.append(f"{name}: source review contexts do not match the supported level bands")
            continue
        for (mode, low, high), case in contexts.items():
            scenario = profile["scenarios"][mode]
            if not scenario.get("provisional_weights") or scenario.get("uncertain_stats") != advice_profile.get("uncertain_stats"):
                issues.append(f"{name}/{mode}: source confidence differs from the reviewed scope")
            base = next(values for start, _, values in scenario["weights"] if start == low)
            packed_levels = []
            if mode == "leveling":
                packed_levels = [low, high]
                if low < 58 < high:
                    packed_levels.insert(1, 58)
                required = base_leveling_weights(case["canonical_inputs"], leveling["role_defaults"])
                sample = case["sample"]
                if (case["sample_level"] < low or case["sample_level"] > high or
                        sample and bool(sample["raw_weights"]) != (case["sample_level"] in case["weights_available_at"])):
                    issues.append(f"{name}/{low}-{high}: malformed leveling evidence")
            else:
                settings = model["profiles"][name]
                required = (raid["role_weights"][primary["role"]] | raid_profile.get("weights", {})
                            | settings.get("weights", {}) | settings.get("scenario_overrides", {}).get(mode, {}).get("weights", {})
                            | primary["weights"])
                authored = published_build_review()["profiles"].get(name)
                if authored and authored["mode"] == mode:
                    required.update(authored["builds"][0]["points"])
                if name == "Druid/Feral tank":
                    required["parry_percent"] = 0
            required = school_damage_weights(name, mode, low, required)
            if any(base.get(stat) != value for stat, value in required.items() if stat not in {"proc_dps", "proc_hps"}):
                issues.append(f"{name}/{low}-{high}: coefficient precedence differs from the reviewed inputs")
            if any(base.get(stat, 0) != required.get(stat, 0) for stat in SCHOOL_DAMAGE):
                issues.append(f"{name}/{low}-{high}: the reference school weights differ from the reviewed allocation")
            inputs = {"reference": (base, {})}
            if mode == "leveling":
                inputs["solo"] = base, {"enemy_level_delta": 0}
            for purpose in scenario["purpose_models"]:
                band = next((values for start, _, values in purpose["weights"] if start == low), None)
                if band is not None:
                    inputs[purpose["id"]] = band, purpose
            if inputs.keys() != case["purpose_policies"].keys():
                issues.append(f"{name}/{low}-{high}: supported purposes differ from the evidence record")
            unsupported = {purpose["id"] for purpose in purpose_roles[primary["role"]]} - inputs.keys()
            if unsupported != set(case["unsupported"]):
                issues.append(f"{name}/{low}-{high}: unsupported purposes differ from the evidence record")
            if source_digest({purpose: values for purpose, (values, _) in inputs.items()}) != case["effective_weights_sha256"]:
                issues.append(f"{name}/{low}-{high}: effective coefficients differ from the reviewed projections")
            attack = {purpose: {term: values.get(term, 0) for term in ATTACK_TERMS}
                      for purpose, (values, _) in inputs.items()}
            if attack != case["attack_coefficients"]:
                issues.append(f"{name}/{low}-{high}: AP, Strength, Crit or Hit changed since the review")
            available_purposes += len(inputs)
            expectations = {}
            physical = primary["role"] in {"ranged", "melee"}
            for purpose, (values, policy) in inputs.items():
                expected = point_expectations(values, primary["crit_shares"], facts, high, name,
                                              physical or purpose == "threat", sheet["armor_per_agility"],
                                              sheet["cat_attack_power_per_agility"])
                expected["coefficients"] = values
                expected["power"] = {stat: values.get(stat, 0) for stat in ATTACK_TERMS[:3]}
                expected["spell_damage"] = {stat: values.get(stat, 0)
                                            for stat in (*SCHOOL_DAMAGE, "spell_damage", "spell_power", "healing_power")}
                school_total = sum(expected["spell_damage"][stat] for stat in SCHOOL_DAMAGE)
                if (school_total > values.get("spell_damage", 0) + 0.000011
                        or school_total and purpose in {"survival", "sustained", "throughput"}):
                    issues.append(f"{name}/{low}-{high}/{purpose}: damage school points exceed their spell channel")
                expected["intellect"] = values.get("intellect", 0)
                has_conversion = purpose in case["intellect_crit_purposes"]
                conversion = policy.get("intellect_crit")
                if has_conversion != bool(conversion) or has_conversion and (
                        conversion != facts["spell_crit_per_intellect"] or expected["intellect"] != 0):
                    issues.append(f"{name}/{low}-{high}/{purpose}: spell crit conversion differs from the reviewed scope")
                if has_conversion:
                    rate = facts["spell_crit_per_intellect"][high - 1] / 10_000
                    expected["intellect_rate"] = rate
                    expected["intellect"] = rate * expected["typed"]["spell"]
                    intellect_purposes += 1
                    python_points, _ = base_loadout({1: {"stats": {"intellect": 1}}}, values, [], {},
                                                   {**scenario, "intellect_crit": conversion}, None, high, {})
                    if not isclose(python_points, expected["intellect"], abs_tol=0.000001):
                        issues.append(f"{name}/{low}-{high}/{purpose}: Python spell crit from Intellect differs")
                expected["uncertain"] = purpose in case["unbounded_attack_purposes"]
                expected["uncertain_stats"] = advice_profile.get("uncertain_stats")
                if expected["uncertain"] != bool(policy.get("unbounded_attack_tradeoffs")):
                    issues.append(f"{name}/{low}-{high}/{purpose}: leveling confidence differs from the review")
                uncertain_purposes += expected["uncertain"]
                expected.update(cap_expectations(values, scenario, mode, policy))
                if mode == "pre_raid" and purpose in {"damage", "threat", "throughput"}:
                    expected["crit_sensitivity"] = sensitivity
                    if not isclose(policy.get("crit_sensitivity", float("inf")), sensitivity, abs_tol=0.000001):
                        issues.append(f"{name}/{purpose}: sensitivity was dropped or changed before generation")
                if mode == "pre_raid" and purpose == "damage" and advice_profile.get("compare_spell_rotations"):
                    expected["spell_damage_sensitivity"] = []
                    for benchmark in advice_profile["pre_raid_benchmarks"]:
                        source = benchmark["ep"]
                        weights_by_stat = {
                            stat: round(values["strength"] * source[source_stat] / source["StatStrength"], 6)
                            for stat, source_stat in (("holy_damage", "StatHolyDamage"), ("spell_damage", "StatSpellDamage"),
                                                      ("spell_power", "StatSpellDamage"), ("intellect", "StatIntellect"))
                        }
                        expected["spell_damage_sensitivity"].append(weights_by_stat)
                    if policy.get("spell_damage_sensitivity") != expected["spell_damage_sensitivity"]:
                        issues.append(f"{name}/{purpose}: rotation sensitivity differs from the published ratios")
                expectations[purpose] = expected
            cases.append({"class": class_name, "spec": spec, "name": f"{name}/{low}-{high}", "mode": mode,
                          "level": high, "race": next(iter(scenario["personas"])), "purposes": expectations,
                          "unsupported": case["unsupported"], "packed_levels": packed_levels})
        swap = report["comparison"]
        validation = model["approvals"][swap["scope"]]["validation"]["fixtures"]
        exact = [fixture for fixture in validation if fixture["level"] == swap["level"]
                 and fixture["target"] == swap["position"] and fixture["gear"].get(str(swap["position"])) == swap["worn"]
                 and any(offer["variant"] == swap["offer"] and offer["delta"] == swap["expected"] for offer in fixture["offers"])]
        if not exact:
            issues.append(f"{name}: missing named exact gear comparison")
        else:
            checked_fixture(runtime, name, "pre_raid", exact[0])
        pools = [row for row in rank_rows if (row["class"], row["spec"]) == (class_name, spec) and len(row["candidates"]) >= 2]
        actor = actors[pools[0]["reference_race_id"]]
        pairs.append({"class": class_name, "spec": spec, "race": actor["name"], "faction": actor["faction"],
                      "pools": [{"slot": row["slot"], "items": [[entry["item_id"], entry["score"]]
                                 for entry in row["candidates"]]} for row in pools]})
    checked = packed_bands = 0
    if packaged and not issues:
        lua_issues, checked, packed_bands = check_packaged_points(lua, cases, pairs)
        issues.extend(lua_issues)
    return issues, {"classes": len(attributes["classes"]), "specs": len(roster), "level_contexts": len(cases),
                    "purpose_contexts": available_purposes, "school_damage_contexts": available_purposes,
                    "intellect_crit_contexts": intellect_purposes,
                    "unbounded_attack_contexts": uncertain_purposes, "packed_spec_comparisons": checked,
                    "packed_leveling_bands": packed_bands}
