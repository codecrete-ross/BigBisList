"""Print the reviewed Forever coefficient provenance as CSV."""
from __future__ import annotations

import csv
import sys
from pathlib import Path

if __name__ == "__main__":
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from tools.forever_scoring import compile_model, read_model
from tools.project import dataset_json


def coefficient_rows(runtime: dict):
    arithmetic = dataset_json("forever", "stat_arithmetic_review")
    review = dataset_json("forever", "stat_advice_review")
    primary = dataset_json("forever", "stat_weight_review")["profiles"]
    raw_names = {target: source for source, (target, _) in arithmetic["normalization_columns"].items()}
    for name, profile in runtime["profiles"].items():
        record = arithmetic["profiles"][name]
        source_review = review["profiles"][name]
        normalized = primary[name]["weights"]
        for mode, scenario in profile["scenarios"].items():
            for low, high, base in scenario["weights"]:
                purposes = {"reference": ({}, base)}
                if mode == "leveling":
                    purposes["solo"] = {}, base
                for purpose in scenario["purpose_models"]:
                    for start, _, values in purpose["weights"]:
                        if start == low:
                            purposes[purpose["id"]] = purpose, values
                            break
                context = next(row for row in record["contexts"] if row["mode"] == mode and row["levels"] == [low, high])
                for purpose, (policy, values) in purposes.items():
                    kind = context["purpose_policies"][purpose]
                    for stat, value in sorted(values.items()):
                        if stat in {"proc_dps", "proc_hps"} and value:
                            source = "spell_effect_review.json and effect benchmark"
                            reason = "Role points for reviewed effect output"
                        elif mode == "leveling":
                            source = "leveling_scoring_profiles.json role default"
                            inputs = context["canonical_inputs"]
                            for layer in ("band_overrides", "weight_revision", "character_model", "scenario_overrides"):
                                if stat in inputs[layer]:
                                    source = "stat_arithmetic_review.json " + layer
                            if value != base.get(stat):
                                source = "purpose_review.json " + kind
                            reason = "Retained editorial projection. Equal-level solo weights do not price group combat"
                            if not value:
                                reason = "This projection credits zero points for the stat"
                        elif stat in record["normalization"]["retained_or_omitted"] and base.get(stat) == value:
                            source = "stat_arithmetic_review.json retained_or_omitted"
                            reason = record["normalization"]["retained_or_omitted"][stat]["reason"]
                        elif purpose in {"threat", "throughput", "short_fight"} and stat in (
                            primary[name].get("alternative_weights") or [{}]
                        )[0] and value == primary[name]["alternative_weights"][0][stat]:
                            source = "stat_weight_review.json alternative_weights"
                            reason = "Retained older encounter/rotation comparison"
                        elif stat in normalized and normalized[stat] == value and raw_names.get(stat) in primary[name]["source_weights"]["weights"]:
                            source = "GearMatic 6.7.1 " + raw_names[stat]
                            reason = "Retained normalized scale with incomplete generating settings"
                        else:
                            source = "stat_arithmetic_review.json and purpose_review.json " + kind
                            reason = "Retained reference or editorial projection term"
                        if stat in source_review.get("uncertain_stats", {}):
                            source, reason = "stat_advice_review.json", source_review["notes"]
                        mechanical = (source_review.get("leveling_threat_strength")
                                      if mode == "leveling" and purpose == "threat" and stat == "strength" else None)
                        if mechanical:
                            yield name, mode, low, high, purpose, stat, mechanical["previous"], value, mechanical["source"], mechanical["rule"]
                        else:
                            yield name, mode, low, high, purpose, stat, value, value, source, reason
                    if "crit_sensitivity" in policy:
                        benchmark = source_review["pre_raid_benchmarks"][0]
                        yield (name, mode, low, high, purpose, "crit_percent sensitivity", benchmark["crit_comparison"]["previous"],
                               policy["crit_sensitivity"], source_review["pre_raid_source"]["asset"]["url"],
                               "One-minute benchmark sensitivity in rating per percentage point")
                    for index, sensitivity in enumerate(policy.get("spell_damage_sensitivity", [])):
                        for stat, value in sensitivity.items():
                            yield (name, mode, low, high, purpose, stat + " sensitivity", "", value,
                                   source_review["pre_raid_source"]["asset"]["url"],
                                   source_review["pre_raid_benchmarks"][index]["variant"] + " Strength-normalized check")


if __name__ == "__main__":
    runtime, _ = compile_model(*read_model())
    writer = csv.writer(sys.stdout, lineterminator="\n")
    writer.writerow(("specialization", "mode", "minimum_level", "maximum_level", "purpose", "coefficient",
                     "previous", "shipped", "source", "reason"))
    writer.writerows(coefficient_rows(runtime))
