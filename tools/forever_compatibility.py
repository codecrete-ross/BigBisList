"""Verify the exact mechanics and random-property scopes shared by client builds."""
from __future__ import annotations

from tools.project import ROOT, dataset_json, load_json


MECHANICS_FIELDS = ("traits", "enchants", "flat_sets", "racial_scaling", "ability_triggers")


def mechanics_digest(value) -> str:
    """Compare scoring facts independently of the hotfix push that supplied them."""
    from tools.forever import digest

    def facts(node):
        if isinstance(node, dict):
            return {key: facts(value) for key, value in node.items() if not key.endswith("push_id")}
        if isinstance(node, list):
            return [facts(value) for value in node]
        return node

    return digest(facts(value))


def profile_traits(model: dict, name: str) -> set[str]:
    profile = model["profiles"][name]
    shared = model.get("class_mechanics", {}).get(name.split("/")[0], {})
    entries = {rule["entry"] for section in (profile, shared) for rule in section.get("operations", [])}
    entries.update(entry for section in (profile, shared)
                   for rule in section.get("uncertainty", []) for entry in rule.get("entries", []))
    entries.update(profile[key]["entry"] for key in ("ability", "weapon_speed_proc") if profile.get(key))
    return {str(entry) for entry in entries}


def scoped_targets(proof: dict) -> list[dict]:
    targets = []
    for build, path in sorted(proof.get("scoped_targets", {}).items()):
        target = load_json(ROOT / path)
        if (target["client_build"] != build or target["mechanics_source_build"] != proof["mechanics_source_build"]
                or target["roll_source_build"] != proof["roll_source_build"]):
            raise ValueError("Recheck scoped Forever client compatibility")
        if equipment := target.get("inputs", {}).get("equipment"):
            from tools.forever import digest
            updates = target["client_item_updates"]
            held = sorted(int(k) for k, v in updates.items() if v.get("stats_unavailable"))
            if (digest(updates) != equipment["updates_sha256"] or held != equipment["require_native"]
                    or any(updates[str(k)].get("stats") for k in held)):
                raise ValueError("Recheck build-specific equipment and native holds")
        targets.append(target)
    return targets


def supported_profile_builds(snapshot: dict, model: dict) -> dict[int, dict[str, bool]]:
    proof = dataset_json("forever", "runtime_compatibility")
    accepted = {}
    for target in scoped_targets(proof):
        shared = {key: snapshot.get(key) for key in MECHANICS_FIELDS if key != "traits"}
        if (target["mechanics_source_build"] != snapshot["client_build"]
                or target["shared_mechanics_digest"] != mechanics_digest(shared)):
            raise ValueError(f"Recheck shared mechanics for Forever {target['client_build']}")
        reviewed = target["profile_traits"]
        excluded = target["unverified_profiles"]
        if reviewed.keys() & excluded.keys() or reviewed.keys() | excluded.keys() != model["profiles"].keys():
            raise ValueError(f"Incomplete profile review for Forever {target['client_build']}")
        for name, expected in reviewed.items():
            traits = {entry: snapshot["traits"][entry] for entry in profile_traits(model, name)}
            if mechanics_digest(traits) != expected:
                raise ValueError(f"Recheck {name} mechanics for Forever {target['client_build']}")
        accepted[int(target["client_build"].rsplit(".", 1)[1])] = dict.fromkeys(reviewed, True)
    return accepted


def profile_build_tuning(snapshot: dict, profiles: dict) -> dict:
    """Keep patched talent operations separate from the calibrated reference build."""
    from tools.forever import numeric

    tuning_by_build = {}
    for target in scoped_targets(dataset_json("forever", "runtime_compatibility")):
        tuning = target.get("tuning")
        if not tuning:
            continue
        health_per_stamina = tuning["health_per_stamina"]
        if not numeric(health_per_stamina) or health_per_stamina <= 0:
            raise ValueError("Invalid Forever health-per-Stamina observation")
        changed_profiles = {}
        for name, stats in tuning.get("uncertain_stats", {}).items():
            if name not in target["profile_traits"] or not stats:
                raise ValueError(f"Invalid Forever tuning scope for {name}")
            changed_profiles[name] = {"uncertain_stats": stats}
        for update in tuning.get("operations", ()):
            entry, effect = update["entry"], update["effect"]
            base = snapshot["traits"][str(entry)]
            if mechanics_digest(base) != update["source_trait_sha256"]:
                raise ValueError(f"Recheck Forever tuning for talent entry {entry}")
            factors = update["ranks"]
            efficiency = (entry, effect) == (129389, 0) and update.get("profiles") == ["Shaman/Restoration"]
            if (len(factors) != base["max_rank"]
                    or not all(numeric(rank) and (-100 < rank < 0 if efficiency else 0 <= rank <= 100)
                               for rank in factors)):
                raise ValueError(f"Invalid patched ranks for talent entry {entry}")
            for name in update["profiles"]:
                profile = profiles[name]
                if name not in target["profile_traits"] or entry not in profile["entries"]:
                    raise ValueError(f"Unbound Forever tuning for {name}/{entry}")
                scoped = changed_profiles.setdefault(name, {})
                operations = scoped.setdefault("operations", list(profile["operations"]))
                index = next((i for i, operation in enumerate(operations)
                              if (operation["entry"], operation["effect"]) == (entry, effect)), None)
                if index is None and update.get("stat") == "spell_hit_percent":
                    operations.append({"entry": entry, "effect": effect, "kind": "add",
                                       "stats": [update["stat"]], "name": base["name"], "factors": factors,
                                       "reference_factors": [0] * len(factors)})
                elif (index is not None and "stat" not in update
                      and operations[index]["kind"] == ("efficiency" if efficiency else "offhand_damage")):
                    operation = operations[index]
                    operations[index] = {**operation, "reference_factors": operation["factors"],
                                         "factors": [rank / 100 for rank in factors]}
                else:
                    raise ValueError(f"No supported Forever tuning operation for {name}/{entry}/{effect}")
        for removed in tuning.get("removed_traits", ()):
            entry = removed["entry"]
            base = snapshot["traits"][str(entry)]
            if mechanics_digest(base) != removed["source_trait_sha256"]:
                raise ValueError(f"Recheck the removed Forever talent entry {entry}")
            for name in removed["profiles"]:
                profile = profiles[name]
                scoped = changed_profiles.setdefault(name, {})
                entries = scoped.get("entries", profile["entries"])
                operations = scoped.get("operations", profile["operations"])
                selectors = {identifier for scenario in profile["scenarios"].values()
                             for identifier in scenario.get("published_build_selectors", ())}
                dependencies = {rule["entry"] for key in ("ability", "weapon_speed_proc") if (rule := profile[key])}
                dependencies.update(identifier for rule in profile["uncertainty"] for identifier in rule.get("entries", ()))
                if (name not in target["profile_traits"] or entry not in entries or entry in selectors | dependencies
                        or not any(rule["entry"] == entry for rule in operations)
                        or any(rule["entry"] == entry for rule in tuning.get("operations", ()) if name in rule["profiles"])):
                    raise ValueError(f"Recheck the removed Forever talent dependencies for {name}/{entry}")
                scoped.setdefault("reference_operations", operations)
                scoped["entries"] = [identifier for identifier in entries if identifier != entry]
                scoped["operations"] = [rule for rule in operations if rule["entry"] != entry]
        flat_enchants = {}
        for update in tuning.get("flat_enchants", ()):
            identifier, facts = update["id"], update["client_facts"]
            source = snapshot["enchants"][str(identifier)]
            if (type(identifier) is not int or identifier in flat_enchants
                    or mechanics_digest(source) != update["source_enchant_sha256"]
                    or facts.keys() != source.keys()
                    or facts["spell_effect_ids"] != source["spell_effect_ids"]
                    or facts["name"] != source["name"]
                    or facts["stats"].keys() != source["stats"].keys()
                    or not all(numeric(value) and value > 0 for value in facts["stats"].values())
                    or facts["stats"] == source["stats"]):
                raise ValueError(f"Recheck Forever enchant {identifier} for {target['client_build']}")
            flat_enchants[identifier] = {"stats": facts["stats"], "review": mechanics_digest(facts)}
        tuning_by_build[int(target["client_build"].rsplit(".", 1)[1])] = {
            "health_per_stamina": health_per_stamina, "profiles": changed_profiles,
            **({"flat_enchants": flat_enchants} if flat_enchants else {}),
        }
    return tuning_by_build


def roll_scope(catalog: dict) -> dict:
    families = []
    for row in catalog["items"]:
        item = dict(zip(catalog["fields"], row))
        group = item.pop("group", None)
        if group:
            families.append([item, sorted(catalog["groups"][group - 1])])
    return {"templates": catalog["templates"], "families": families}


def supported_builds(snapshot: dict | None = None, catalog: dict | None = None) -> list[int]:
    """Return builds shared by the requested data scopes."""
    from tools.forever import digest
    from tools.forever_mechanics import snapshot_path

    proof = dataset_json("forever", "runtime_compatibility")
    builds = [int(proof["target_client"].rsplit(".", 1)[1])]
    if snapshot is not None:
        source = {key: snapshot.get(key) for key in MECHANICS_FIELDS}
        if snapshot["client_build"] != proof["mechanics_source_build"] or digest(source) != proof["mechanics_digest"]:
            raise ValueError("Recheck target-client compatibility after changing scoring mechanics")
        target = load_json(snapshot_path(proof["target_mechanics_url"]))
        if target["client_build"] != proof["target_client"] or source != {key: target.get(key) for key in MECHANICS_FIELDS}:
            raise ValueError("Target client has different talent, enchant, set or racial mechanics")
    if catalog is not None:
        target = load_json(ROOT / proof["target_roll_snapshot"])
        scope = roll_scope(catalog)
        scope_digest = digest(scope)
        original = {row[0]: dict(zip(catalog["fields"], row)).get("classes") for row in catalog["items"]}
        restrictions = {str(row[0]): item["classes"] for row in target["items"]
                        if (item := dict(zip(target["fields"], row))).get("classes")
                        and item["classes"] != original.get(row[0])}
        if (digest(target) != proof["target_catalog_digest"]
                or catalog["client_build"] != proof["roll_source_build"] or scope_digest != proof["roll_digest"]
                or scope != roll_scope(target) or target["client_build"] != proof["target_client"]
                or restrictions != proof["class_restrictions"]):
            raise ValueError("Recheck target-client random-property compatibility")
        restrictions_digest = digest(restrictions)
        for scoped in scoped_targets(proof):
            if (scoped["roll_scope_digest"] != scope_digest
                    or scoped["class_restrictions_digest"] != restrictions_digest):
                raise ValueError(f"Recheck equipment compatibility for Forever {scoped['client_build']}")
            if snapshot is None:
                builds.append(int(scoped["client_build"].rsplit(".", 1)[1]))
    return builds


def target_class_restrictions() -> dict:
    return dataset_json("forever", "runtime_compatibility")["class_restrictions"]


def client_item_updates() -> dict:
    return {int(target["client_build"].rsplit(".", 1)[1]): target["client_item_updates"]
            for target in scoped_targets(dataset_json("forever", "runtime_compatibility"))
            if target.get("client_item_updates")}


def target_item_updates() -> dict:
    updates = {}
    for target in scoped_targets(dataset_json("forever", "runtime_compatibility")):
        updates.update(target.get("item_updates", {}))
    return updates
