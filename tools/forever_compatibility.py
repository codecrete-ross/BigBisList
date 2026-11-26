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


def target_item_updates() -> dict:
    updates = {}
    for target in scoped_targets(dataset_json("forever", "runtime_compatibility")):
        updates.update(target.get("item_updates", {}))
    return updates
