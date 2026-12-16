"""Check the packaged Forever BiS List against the independent publisher inventory."""
from __future__ import annotations

import argparse
from collections import Counter, defaultdict
import csv
from pathlib import Path
import re
import subprocess
from tempfile import TemporaryDirectory

from tools.forever_guide_sources import CANONICAL, PUBLISHED_GUIDE, PUBLISHERS, REVIEW, SNAPSHOT, sources
from tools.forever_published_gear import (PLANNER_EXTRAS, POSITIONS, bind_factions, digest, display_condition,
                                        faction_for, guide_grade, item_link, normalized_reviews, reviewed_advice,
                                        reviewed_variants, situation_ids)
from tools.forever_refresh_http import write_json
from tools.forever_scoring_checks import find_lua51
from tools.project import ROOT, load_json, lua_value, write_text


FACTIONS = ("Alliance", "Horde")
MUTATIONS = {"remove": "Mage/Arcane", "same-name": "Rogue/Combat", "situation": "Hunter/Beast mastery",
             "planner": "Druid/Balance", "outfit-condition": "Paladin/Retribution",
             "removed-source": "Paladin/Retribution", "duplicate": "Paladin/Retribution",
             "conditional-grade": "Mage/Fire", "merge-variants": "Druid/Feral tank",
             "duplicate-alternative": "Paladin/Retribution", "lost-location": "Paladin/Retribution", "lost-partial": "Druid/Balance",
             "lost-outfit-route": "Hunter/Beast mastery", "lost-dungeon-wing": "Paladin/Protection"}
GUIDE_COLORS = {
    "bis": (1, 128 / 255, 0), "near": tuple(value / 255 for value in (163, 53, 238)),
    "great": tuple(value / 255 for value in (0, 112, 221)),
    "good": tuple(value / 255 for value in (30, 255, 0)),
    "option": (1, 1, 1), "muted": (.78, .81, .86),
}


def source_errors(document: dict, review: dict, root: Path) -> list[str]:
    registry = sources(root)
    pages = Counter((row["profile"], row["publisher"], row["url"]) for row in document["sources"])
    expected = Counter((profile, publisher, url) for profile, urls in registry.items() for publisher, url in urls.items())
    errors = [f"Publisher inventory differs from its roster: missing {expected - pages}, extra {pages - expected}"] if pages != expected else []
    known_gaps = {(row["profile"], row["publisher"], row["gap"]) for row in review.get("gaps", [])}
    tails = {(row["profile"], tuple(row["tabs"]), tuple(row["values"])) for row in review.get("planner_trailing_values", [])}
    for row in document["sources"]:
        key = (row["profile"], row["publisher"])
        if row.get("gap"):
            if (*key, row["gap"]) not in known_gaps:
                errors.append(f"{key}: publisher gap needs review: {row['gap']}")
            continue
        if not row.get("author") or not row.get("revision") or not row.get("claims"):
            errors.append(f"{key}: author, revision or claims missing")
        if row["publisher"] != "Wowhead":
            continue
        for claim in row["claims"]:
            expected_acquisition = claim.get("acquisition_digest")
            cell = claim.get("acquisition")
            if expected_acquisition and expected_acquisition != digest("") and not cell:
                errors.append(f"{key} {claim['order']}: archived acquisition evidence is missing")
            elif cell and digest(cell["text"]) != expected_acquisition:
                errors.append(f"{key} {claim['order']}: acquisition text does not match the source snapshot")
        for index, outfit in enumerate(row["outfits"], 1):
            if outfit["trailing_values"] and (row["profile"], tuple(outfit["tabs"]), tuple(outfit["trailing_values"])) not in tails:
                errors.append(f"{key}: unreadable planner tail {outfit['url']}")
            expected_items = Counter((item["item"], tuple(item["bonuses"]), item["suffix"], (item["position"],))
                                     for item in outfit["items"] if item["position"] in POSITIONS)
            observed_items = Counter((item["item"], tuple(item["bonuses"]), item.get("suffix"), tuple(item["positions"]))
                                     for item in row["claims"] if item["kind"] == "planner" and item["outfit"] == index
                                     and item["positions"])
            expected_extras = Counter(item["item"] for item in outfit["items"]
                                      if PLANNER_EXTRAS.get(item["position"]) in ("Ammo", "Quiver"))
            observed_extras = Counter(item["item"] for item in row["claims"] if item["kind"] == "planner"
                                      and item["outfit"] == index and item["slot"] in ("Ammo", "Quiver"))
            if expected_items != observed_items or expected_extras != observed_extras:
                errors.append(f"{key}: decoded planner does not agree with its claims: {outfit['url']}")
    return errors


def expected_rows(document: dict, review: dict, factions: dict, equipment: dict, *, profile_only: str | None = None,
                  variants: dict | None = None) -> dict:
    rows = {}
    recognized = normalized_reviews(review)
    slot_index = equipment["fields"].index("slot")
    physical = {row[0]: row[slot_index] for row in equipment["items"]}
    armor_positions = {slot for pos, slot in POSITIONS.items() if pos < 16}
    group_index = equipment["fields"].index("group")
    groups = {item[0]: item[group_index] for item in equipment["items"] if len(item) > group_index}
    for source in document["sources"]:
        profile, publisher = source["profile"], source["publisher"]
        if publisher != PUBLISHED_GUIDE or (profile_only and profile != profile_only):
            continue
        provider = PUBLISHERS.index(publisher) + 1
        for claim in source["claims"]:
            evidence = recognized.get((publisher, profile, claim["name"]))
            reviewed = evidence and claim.get("item_url") == evidence.get("source_link")
            item, slot = (evidence["item"], evidence.get("slot", claim["slot"])) if reviewed else (claim["item"], claim["slot"])
            if not item or not slot:
                raise ValueError(f"Unresolved pick in {profile}, {publisher}, {claim['order']}: {claim['name']}")
            # Check the captured equipment positions independently of the
            # compiler's section label, preserving the original claim IDs.
            if claim["kind"] == "ranked" and physical.get(item) in armor_positions and claim["positions"]:
                if all(POSITIONS.get(pos) != physical[item] for pos in claim["positions"]):
                    continue
            identifier = f"{provider}:{claim['order']}"
            bonuses = claim["bonuses"]
            family = claim.get("suffix_name")
            group = groups.get(item)
            if family and not claim.get("family") and not bonuses and not claim.get("suffix") and group:
                matches = [roll for roll in equipment["groups"][group - 1]
                           if equipment["templates"][str(roll)][0].casefold() == family.casefold()]
                if len(matches) == 1:
                    bonuses = matches
            identity, _ = item_link(item, bonuses, claim.get("suffix"))
            if family and not bonuses and not claim.get("suffix"):
                identity += "/family/" + family.casefold()
            advice = reviewed_advice(review["advice"].get(profile, []), claim, publisher, item)
            situations = list(dict.fromkeys([*(case["situation"] for case in advice), *situation_ids(claim, review["situations"])]))
            label, tone, qualifier = guide_grade(claim)
            condition, labels = display_condition(qualifier, situations, advice, review["situations"])
            hover = []
            if claim["kind"] == "ranked" or advice:
                hover.append(f"Guide {label}" if claim["kind"] == "ranked" else label)
                displayed = {key: labels.get(key, review["situations"][key]["label"]) for key in situations}
                hover.extend(f"{key}={value}" for key, value in displayed.items())
                if condition and condition not in displayed.values():
                    hover.append(condition)
                if claim.get("tabs"):
                    hover.append("Outfit · " + " / ".join(claim["tabs"]))
            entry = (slot, item, tuple(claim["positions"]), tuple(bonuses), claim.get("suffix"),
                     family, claim["grade"], label, GUIDE_COLORS[tone], condition, hover, claim["kind"], identity)
            side = (variants or {}).get(item, {}).get("faction")
            if side not in FACTIONS:
                side = faction_for(claim, factions)
            for faction in ([side] if side else FACTIONS):
                cases = rows.setdefault(faction, {}).setdefault((profile, claim["phase"]), {})
                for situation in ("all", *situations):
                    cases.setdefault(situation, {})[identifier] = entry
    return rows


def row_groups(cases: dict) -> dict:
    """Build the expected visible representatives separately from the raw-claim inventory."""
    members = defaultdict(list)
    for claim, entry in cases["all"].items():
        members[entry[0], entry[-1]].append(claim)

    def authored_order(entry, situation):
        kind, condition = entry[-2], entry[9]
        if kind == "ranked":
            return 1 if situation == "all" and condition else 0
        return 2 if kind == "alternative" else 3

    visible = {}
    for situation, claims in cases.items():
        selected = {}
        for ids in members.values():
            applicable = [claim for claim in ids if claim in claims]
            if applicable:
                choice = min(applicable, key=lambda claim: authored_order(claims[claim], situation))
                selected[choice] = ids
        visible[situation] = selected
    return visible


def link_stats(link: str) -> tuple[int, tuple[int, ...], int]:
    found = re.search(r"item:([:\d-]+)", link)
    if not found:
        raise ValueError(f"No exact item link: {link!r}")
    fields = found[1].split(":")
    field = lambda offset: int(fields[offset] or 0) if offset < len(fields) else 0
    return field(0), tuple(field(offset) for offset in range(13, 13 + field(12))), field(6)


def acquisition_cells(document: dict, expected: dict) -> dict:
    """Index independently captured cells for the displayed exact identities, including planner pieces."""
    cells = defaultdict(dict)
    pages = {source["profile"]: source for source in document["sources"] if source["publisher"] == PUBLISHED_GUIDE}
    for (profile, _), cases in expected.items():
        for identifier, facts in cases["all"].items():
            source = pages[profile]
            order = int(identifier.split(":")[1])
            claim = source["claims"][order - 1]
            assert claim["order"] == order
            cell = claim.get("acquisition") or {}
            wording = cell.get("text", "").strip()
            if claim["item"] != facts[1] or (not cell.get("links") and wording.casefold() in {"", "-", "—", "n/a", "unknown"}):
                continue
            cells[facts[-1]][digest(cell)] = {**cell, "profile": profile, "order": order, "url": source["url"]}
    return {identity: list(records.values()) for identity, records in cells.items()}


def committed_acquisition_evidence(root: Path, playable: dict, relevant: set[int], document: dict) -> dict:
    """Read route facts from the committed sources without the published compiler."""
    evidence = defaultdict(list)
    for item, routes in playable.items():
        for route in routes:
            if route.get("type") != "unknown":
                evidence[item].append({
                    "basis": "indexed route", "method": route["type"], "name": route.get("entity_name"),
                    "entity": route.get("quest_id") or route.get("spell_id") or route.get("entity_id"),
                    "zone": route.get("zone"), "faction": route.get("side"), "url": route.get("source_url"),
                })
    for file in sorted((root / "data/raw/wowhead/forever").glob("*-forever-item-*.json")):
        identity = int(re.search(r"-item-(\d+)-", file.name)[1])
        if identity not in relevant:
            continue
        archived = load_json(file)
        assert archived["item_id"] == identity
        for route in archived.get("normalized_sources", []):
            if route.get("entity_name") or route.get("zone") or route.get("world_drop"):
                evidence[identity].append({"basis": "item archive", "method": route["type"],
                                           "name": route.get("entity_name"), "zone": route.get("zone"), "url": archived["url"]})
    for file in sorted((root / "data/raw/forever/playfulls").glob("*.json")):
        archive = load_json(file)
        dungeon = archive.get("zone")
        for item in relevant.intersection(archive.get("equipment_ids", [])):
            if any(item in pool for pool in archive["groups"].values()):
                evidence[item].append({"basis": "dungeon loot table", "method": "drop", "zone": dungeon, "url": archive["url"]})
        for recipe in archive.get("recipes", []):
            if recipe["item"] in relevant:
                evidence[recipe["item"]].append({"basis": "recipe table", "method": "crafted", "entity": recipe["spell"],
                                                "profession": archive["profession"], "url": archive["url"]})
    questie = root / "data/raw/forever/questiedb"
    actors = {}
    for file in sorted(questie.glob("*gear-guide-route-context-*.json")):
        actors.update(load_json(file)["npcs"])
    for file in sorted(questie.glob("*foreveritemdb-*.json")):
        for record in load_json(file).get("relationships", []):
            item = record["object_id"]
            if item not in relevant or record["object_type"] != "item":
                continue
            actor = actors.get(str(record["subject_id"])) if record["subject_type"] == "npc" else None
            entry = {"basis": "game relationship", "name": actor and actor[0], "zone": actor and actor[1],
                     "faction": actor and {"A": "Alliance", "H": "Horde"}.get(actor[2]), "entity": record["subject_id"],
                     "method": record["relation"], "url": record["source_url"]}
            if entry not in evidence[item]:
                evidence[item].append(entry)
    linked_quests = {link["id"]: link["name"] for page in document["sources"] if page["publisher"] == PUBLISHED_GUIDE
                     for claim in page["claims"] for link in claim.get("acquisition", {}).get("links", [])
                     if link["kind"] == "quest" and link["name"]}
    for file in sorted((root / "data/raw/forever/ahledger").glob("*llms-full-txt*.json")):
        for record in load_json(file).get("records", []):
            if record.get("quest_id") and record.get("name"):
                linked_quests.setdefault(record["quest_id"], record["name"])
    personas = load_json(root / CANONICAL / "leveling_rules.json")["races"]
    for file in sorted((root / "data/raw/forever/eg_link").glob("*.json")):
        for record in load_json(file).get("relationships", []):
            item, identifier = record["object_id"], record["subject_id"]
            if item not in relevant or record.get("confidence") != "eg_link_observation" or record["object_type"] != "item":
                continue
            if record["relation"] == "sells" and (actor := actors.get(str(identifier))) and actor[1] and actor[2]:
                evidence[item].append({"basis": "recorded stock", "method": "vendor", "name": actor[0], "zone": actor[1],
                                       "faction": {"A": "Alliance", "H": "Horde"}.get(actor[2]),
                                       "entity": identifier, "url": record["source_url"]})
            if record["relation"] in {"rewards", "reward_choice"} and record.get("race_mask") and record.get("quest_min_level"):
                mask = int(record["race_mask"], 16)
                sides = {persona["faction"] for persona in personas
                         if mask & 1 << ({95: 32, 96: 33}.get(persona["id"], persona["id"] - 1))}
                for faction in sorted(sides):
                    evidence[item].append({"basis": "recorded quest reward", "method": "quest",
                                           "name": linked_quests.get(identifier), "faction": faction,
                                           "entity": identifier, "url": record["source_url"]})
    return evidence


def read_options(values: str) -> list[dict]:
    fields = ("method", "entity", "name", "zone", "faction", "first_phase", "last_phase", "reason")
    return [dict(zip(fields, entry.split("\x1e"))) for entry in values.split("\x1f") if entry]


def check_acquisition(receipt: dict, cells: list[dict], expected_item: list[dict], faction: str) -> tuple[list[str], str]:
    """Compare independently captured evidence with rendered cells and inspector fields."""
    list_text = receipt["display"].casefold()
    details = receipt["details"].casefold()
    method, name, zone = receipt["method"], receipt["name"], receipt["zone"]
    if receipt["status"] == "missing":
        excluded = receipt["inapplicable"]
        blocked_ids = {option["entity"] for option in excluded if option["entity"] and option["reason"]}
        expected_links = {str(link["id"]) for cell in cells for link in cell["links"]
                          if link["name"] and link["kind"] in {"npc", "quest", "object", "spell"}}
        expected_playable = [route for route in expected_item if route.get("faction") in {None, "Both", faction}
                             and (route["basis"] != "game relationship" or route["name"] and route["zone"]
                                  and (route["method"] == "drops" or route["method"] == "sells" and route["faction"]))]
        if excluded and expected_links and expected_links <= blocked_ids and not any(
                route.get("entity") and str(route["entity"]) not in blocked_ids for route in expected_playable):
            return [], ", ".join(sorted({option["reason"] for option in excluded}))
        if cells or expected_playable:
            return ["supported acquisition evidence has no rendered route"], "Evidence needs reconciliation"
        if expected_item and all(route.get("faction") not in {None, "Both", faction} for route in expected_item):
            return [], f"Archived routes list the other faction's source for {faction}"
        if expected_item:
            return [], "Archived relationships lack a confirmed named source, location, or faction"
        if ":" in receipt["identity"] or "/family/" in receipt["identity"]:
            return [], "No acquisition evidence for this exact suffix or its base item"
        return [], "No exact guide cell or committed game route"

    problems = []
    if not list_text or "unverified acquisition" in list_text or not details:
        problems.append("selected acquisition evidence did not render")
    if method in {"drop", "world_drop", "container", "unknown", "vendor", "pvp", "token_turnin"}:
        for field, value in (("source name", name), ("location", zone)):
            if value and (value.casefold() not in list_text or value.casefold() not in details):
                problems.append(f"supported {field} absent from list or details: {value}")
    if method == "crafted":
        for field in ("profession", "recipe"):
            value = receipt[field]
            if value and (value.casefold() not in list_text or value.casefold() not in details):
                problems.append(f"supported {field} absent from list or details: {value}")
    if receipt["guide_reported"] and not any(term in details for term in ("unverified", "unconfirmed", "archived drop rate")):
        problems.append("guide-reported evidence lost its qualification")
    if method == "drop" and zone == "Stratholme" and name:
        linked_wings = {wing for cell in cells for wing in ("live", "undead")
                        if f"strat {wing})" in cell["text"].casefold()
                        and any(str(link["id"]) == receipt["entity"] and link["kind"] == "npc" for link in cell["links"])}
        if len(linked_wings) == 1:
            wing = next(iter(linked_wings)) + " side"
            if list_text.count(wing) != 1 or details.count(wing) != 1:
                problems.append(f"authored Stratholme wing absent or duplicated: {wing}")
    if receipt["guide_reported"] and method == "drop" and not (name or zone):
        known_drops = [route["name"] for route in expected_item if route["basis"] == "item archive"
                       and route["method"] == "drop" and route.get("name")]
        disclosed = " ".join([details, *receipt["alternates"]]).casefold()
        if known_drops and not any(boss.casefold() in disclosed for boss in known_drops):
            problems.append("exact item archive named a drop source that is absent from the rendered routes")
    known_areas = {link["name"] for cell in cells for link in cell["links"] if link["kind"] == "zone" and link["name"]
                   and name and any(other["name"].casefold() == name.casefold() and other["kind"] in {"npc", "object"}
                                    for other in cell["links"])}
    if receipt["guide_reported"] and not zone and len(known_areas) == 1:
        quoted_area = next(iter(known_areas))
        if quoted_area.casefold() not in list_text or quoted_area.casefold() not in details:
            problems.append(f"archived location missing from the selected named source: {quoted_area}")
    reason = receipt["eligibility"]
    if receipt["guide_reported"]:
        reason = "Method unconfirmed" if method == "unknown" else "Guide or archived exact-item route with incomplete availability details"
    return problems, reason


def verify_rows(path: Path, expected: dict, templates: dict, faction: str, cells: dict,
                item_routes: dict) -> tuple[list[str], int, dict, set]:
    errors, seen, order = [], set(), {}
    last_slot, visited_slots = {}, set()
    visible = {key: row_groups(cases) for key, cases in expected.items()}
    acquisition, cold_routes = defaultdict(dict), {}
    rendered_items = set()
    top_picks = set()
    with path.open(encoding="utf-8", newline="") as stream:
        for values in csv.reader(stream, delimiter="\t"):
            (cls, spec, phase, stage, situation, slot, _, claim, item, link, identity, positions, grade,
             label, color, condition, hover, available_claims, acquisition_status, route_kind, route_id, displayed_source,
             details, other_routes, unavailable, eligibility, name, zone, profession, recipe, guide_reported, guide_text) = values
            profile = f"{cls}/{spec}"
            key = ((profile, phase), situation)
            case = expected.get(key[0], {}).get(situation, {})
            ref = (*key, stage, claim)
            group = visible.get(key[0], {}).get(situation, {})
            rendered_key = (*key, stage, slot, identity)
            if rendered_key in rendered_items or ref in seen:
                errors.append(f"{profile} {stage} {situation} {claim}: duplicate item row")
                continue
            rendered_items.add(rendered_key)
            if claim not in group:
                errors.append(f"{profile} {stage} {situation} {claim}: duplicate or unexpected pick")
                continue
            seen.add(ref)
            (resolved_slot, resolved, places, bonuses, suffix, family, source_grade,
             expected_label, expected_color, expected_condition, expected_hover, _, expected_identity) = case[claim]
            linked, actual_bonuses, actual_suffix = link_stats(link)
            if int(item) != resolved or linked != resolved or slot != resolved_slot or grade != source_grade:
                errors.append(f"{profile} {stage} {situation} {claim}: expected {resolved} {resolved_slot} {source_grade}, saw {item} {slot} {grade}")
            if actual_suffix != (suffix or 0) or (not family or bonuses) and bonuses != actual_bonuses:
                errors.append(f"{profile} {stage} {situation} {claim}: exact variant differs: {link}")
            if identity != expected_identity:
                errors.append(f"{profile} {stage} {situation} {claim}: displayed identity differs: {identity}")
            if family and not bonuses and not suffix:
                exact_family = len(actual_bonuses) == 1 and templates.get(str(actual_bonuses[0]), ("",))[0].casefold() == family.casefold()
                named_family = not actual_bonuses and identity.endswith("/family/" + family.casefold())
                if not (exact_family or named_family):
                    errors.append(f"{profile} {stage} {situation} {claim}: incorrect suffix family {family}")
            if tuple(int(value) for value in positions.split(",") if value) != places:
                errors.append(f"{profile} {stage} {situation} {claim}: equipment position differs")
            expected_members = []
            for member in group[claim]:
                facts = expected[key[0]]["all"][member]
                hex_color = "".join(f"{int(channel * 255 + .5):02x}" for channel in facts[8])
                label_color = f"|cff{hex_color}{facts[7]}|r"
                if facts[7] == "BiS":
                    top_picks.add((profile, phase, member))
                expected_members.append(f"{member}={','.join(map(str, facts[2]))}={facts[-1]}={label_color}={facts[9] or ''}")
            if available_claims.split("\x1f") != expected_members:
                errors.append(f"{profile} {phase} {stage} {situation} {claim}: original recommendations, conditions, or positions inaccessible")
            rgb = tuple(map(float, color.split(",")))
            if label != expected_label or len(rgb) != 3 or any(abs(a - b) > .0001 for a, b in zip(rgb, expected_color)):
                errors.append(f"{profile} {stage} {situation} {claim}: visible guide rank or color differs: {label} {color}")
            if condition != expected_condition:
                errors.append(f"{profile} {stage} {situation} {claim}: visible condition differs: {condition}")
            if stage == "cold" and Counter(filter(None, hover.split("\x1f"))) != Counter(expected_hover):
                errors.append(f"{profile} {stage} {situation} {claim}: hover conditions differ: {hover.replace(chr(31), ' · ')}")
            receipt = {"identity": identity, "slot": slot, "status": acquisition_status, "method": route_kind,
                       "entity": route_id, "display": displayed_source, "details": details, "name": name,
                       "zone": zone, "profession": profession, "recipe": recipe, "guide_reported": bool(guide_reported),
                       "eligibility": eligibility, "guide_text": guide_text,
                       "alternates": list(filter(None, other_routes.split("\x1f"))),
                       "inapplicable": read_options(unavailable)}
            evidence = cells.get(identity, [])
            issues, receipt["reason"] = check_acquisition(receipt, evidence, item_routes.get(resolved, []), faction)
            route_key = (profile, phase, slot, identity)
            visible_route = (route_kind, route_id, displayed_source, details, other_routes)
            if stage == "cold":
                cold_routes[route_key] = visible_route
            elif stage in {"cached", "saved"} and cold_routes.get(route_key) != visible_route:
                issues.append("acquisition differs from the cold view")
            if profile == "Paladin/Protection" and phase == "PR" and identity == "18718":
                if receipt["display"] != "Drops from Balnazzar / Stratholme (Live side)" or receipt["entity"] != "10813":
                    issues.append("Grand Crusader's Helm lost its exact boss or two-line dungeon directions")
                for subject in ("Balnazzar", "Stratholme", "Live side"):
                    if receipt["details"].count(subject) != 1:
                        issues.append(f"Grand Crusader's Helm details omitted or repeated {subject}")
            errors.extend(f"{profile} {phase} {stage} {claim} item {identity}: {issue}" for issue in issues)
            if stage == "cold" and situation == "all":
                if receipt["status"] != "ready":
                    receipt["source_cells"] = evidence
                    receipt["archive_evidence"] = item_routes.get(resolved, [])
                acquisition[profile].setdefault(phase, []).append(receipt)
                if profile == "Paladin/Retribution" and phase == "PR":
                    source = {
                        12587: ("drop", "10429", "Drops from Warchief Rend Blackhand / Upper Blackrock Spire"),
                        12640: ("crafted", "16729", "Have it crafted · Blacksmithing 300 / Plans: Lionheart Helm"),
                        15411: ("quest", "5944", "In Dreams"),
                        226969: ("quest", "84182" if faction == "Alliance" else "97413", "Anthion's Parting Words"),
                    }.get(resolved)
                    if source and ((route_kind, route_id) != source[:2] or source[2] not in displayed_source):
                        errors.append(f"{profile} {claim}: known acquisition route missing or changed: {displayed_source}")
            view_key = (*key, stage)
            if last_slot.get(view_key) != slot:
                slot_key = (*view_key, slot)
                if slot_key in visited_slots:
                    errors.append(f"{profile} {stage} {situation} {claim}: {slot} reappears outside its slot group")
                visited_slots.add(slot_key)
                last_slot[view_key] = slot
            publisher, publication_order = map(int, claim.split(":"))
            order_key = (*key, stage, slot, publisher)
            if order.get(order_key, 0) >= publication_order:
                errors.append(f"{profile} {stage} {situation} {claim}: out of publisher order")
            order[order_key] = publication_order
    for (profile, phase), situations in visible.items():
        for situation, claims in situations.items():
            stages = ["cold", "cached", "saved"] if situation == "all" else ["filtered"]
            for stage in stages:
                for claim in claims:
                    if ((profile, phase), situation, stage, claim) not in seen:
                        errors.append(f"{profile} {phase} {stage} {situation} {claim}: published pick absent")
    return errors, len(seen), acquisition, top_picks


def crosscheck_sources(document: dict) -> dict:
    profiles = {}
    for source in document["sources"]:
        profiles.setdefault(source["profile"], {})[source["publisher"]] = source
    comparisons = {}
    def identity(claim):
        return (claim["slot"], claim["item"], tuple(claim["bonuses"]), claim.get("suffix"), claim.get("suffix_name"))
    def show(claim):
        return {field: claim[field] for field in ("item", "name", "slot", "grade", "positions", "order", "tabs", "item_url")
                if field in claim}
    for profile, publishers in profiles.items():
        baseline = publishers[PUBLISHED_GUIDE]
        primary = {}
        for claim in baseline["claims"]:
            if claim["kind"] == "ranked":
                primary.setdefault(identity(claim), set()).add(claim["grade"])
            else:
                primary.setdefault(identity(claim), set())
        result = {}
        for publisher, source in publishers.items():
            metadata = {key: source[key] for key in ("url", "author", "revision", "gap") if key in source}
            report = {**metadata, "claims": len(source["claims"]),
                      "outfits": len(source["outfits"]), "claim_types": dict(Counter(claim["kind"] for claim in source["claims"]))}
            if publisher != PUBLISHED_GUIDE:
                matches = [claim for claim in source["claims"] if identity(claim) in primary]
                report["agreements"] = len(matches)
                report["additional_picks"] = [show(claim) for claim in source["claims"] if identity(claim) not in primary]
                report["authored_contexts"] = sorted({tab for claim in source["claims"] for tab in claim.get("tabs") or []})
                report["shared_author"] = bool(source.get("author") and source["author"].casefold() == baseline.get("author", "").casefold())
                report["different_rank_labels"] = [{**show(claim), "wowhead_grades": sorted(primary[identity(claim)])}
                                                   for claim in matches if claim["kind"] == "ranked" and primary[identity(claim)]
                                                   and claim["grade"] not in primary[identity(claim)]]
            result[publisher] = report
        comparisons[profile] = result
    return comparisons


def verify_combined(path: Path, variants: dict[int, dict], faction: str) -> tuple[int, int, list[str]]:
    rows, errors = 0, []
    groups = defaultdict(list)
    with path.open(encoding="utf-8", newline="") as stream:
        for cls, spec, phase, stage, slot, name, item, identity, origin, detail in csv.reader(stream, delimiter="\t"):
            rows += 1
            item = int(item)
            version = variants.get(item, {})
            scope = f"{cls}/{spec} {phase} {stage} {slot}"
            if version.get("catalog_only") and origin == "addon":
                errors.append(f"{scope}: catalog-only item {item} shown as an addon recommendation")
            if version.get("faction") not in (None, "Both", faction):
                errors.append(f"{scope}: item {item} shown to the wrong faction")
            if level := version.get("level"):
                if not detail.startswith(f"Level {level}"):
                    errors.append(f"{scope}: exact bracket missing on visible item {item}")
            groups[scope, name.casefold()].append((origin, item, identity, version, detail))
    mixed = 0
    for (scope, name), competitors in groups.items():
        if not (any(row[0] == "addon" for row in competitors) and any(row[0] != "addon" for row in competitors)):
            continue
        mixed += 1
        identities = {row[2] for row in competitors}
        labels = {row[4] for row in competitors}
        attributes = {(row[3].get("level"), row[3].get("faction")) for row in competitors}
        if (len(identities) != len(competitors) or len(labels) != len(competitors)
                or len(attributes) != len(competitors) or not all(row[3].get("level") for row in competitors)):
            errors.append(f"{scope}: unresolved competing versions of {name}: {sorted(identities)}")
    return rows, mixed, errors


def audit(root: Path, lua: str, *, mutation: str = "", profile: str | None = None) -> dict:
    document, review = load_json(root / SNAPSHOT), load_json(root / REVIEW)
    errors = source_errors(document, review, root)
    from tools.generate_lua import forever_items
    items, _ = forever_items(load_json(root / CANONICAL / "items.json")["items"], [])
    equipment = load_json(root / CANONICAL / "guide_equipment.json")
    variants = reviewed_variants(root)
    by_faction = expected_rows(document, review, bind_factions(items, review), equipment, variants=variants)
    item_routes = committed_acquisition_evidence(root, {item["id"]: item.get("sources", []) for item in items},
                                                {entry[1] for expected in by_faction.values() for cases in expected.values()
                                                 for entry in cases["all"].values()}, document)
    selected_profile = profile or MUTATIONS.get(mutation)
    receipts, total, acquisition, top_picks = [], 0, {}, set()
    combined_count, mixed_count = 0, 0
    build = load_json(root / "docs/internal/forever-api-builds.json")["live"]["build"].split(".")[-1]
    with TemporaryDirectory(dir=root / "build") as directory:
        stage = Path(directory)
        for faction, expected in by_faction.items():
            cells = acquisition_cells(document, expected)
            if selected_profile:
                expected = {key: value for key, value in expected.items() if key[0] == selected_profile}
            cases = [[*key[0].split("/"), key[1], sorted(set(value) - {"all"})] for key, value in sorted(expected.items())]
            case_file, export, combined = stage / "cases.lua", stage / "rendered.tsv", stage / "combined.tsv"
            write_text(case_file, "return " + lua_value(cases) + "\n")
            run = subprocess.run([lua, "tests/replay_forever_published_bis.lua", str(case_file), str(export), faction,
                                  mutation, str(combined), build],
                                 cwd=root, capture_output=True, encoding="utf-8")
            if run.returncode:
                errors.append(f"{faction}: render replay failed: {run.stdout}{run.stderr}")
                continue
            receipts.append(run.stdout.strip())
            differences, row_count, acquisition[faction], top = verify_rows(export, expected, equipment["templates"], faction,
                                                                              cells, item_routes)
            total += row_count
            top_picks.update(top)
            errors.extend(f"{faction}: {error}" for error in differences)
            scanned, mixed, differences = verify_combined(combined, variants, faction)
            combined_count += scanned
            mixed_count += mixed
            errors.extend(f"{faction}: {error}" for error in differences)
    return {"ok": not errors, "rows_verified": total, "top_picks_verified": len(top_picks), "source_inventory": digest(document),
            "combined_rows": combined_count, "distinguished_groups": mixed_count,
            "replays": receipts, "errors": errors, "acquisition": acquisition, "publisher_crosscheck": crosscheck_sources(document)}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--lua")
    parser.add_argument("--report", type=Path)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--profile")
    args = parser.parse_args()
    lua = find_lua51(args.lua)
    (ROOT / "build").mkdir(exist_ok=True)
    report = audit(ROOT, lua, profile=args.profile)
    if args.self_test:
        report["mutations"] = {}
        witnesses = {
            "remove": r"Mage/Arcane PR cold all 1:\d+: published pick absent",
            "same-name": r"Rogue/Combat cold all 1:\d+: expected 226829 Head BiS, saw 22005",
            "situation": r"Hunter/Beast mastery PR filtered multiple-targets 1:\d+: published pick absent",
            "planner": r"Druid/Balance PR cold all 1:\d+: (?:published pick absent|original recommendations)",
            "outfit-condition": r"Paladin/Retribution cold all 1:1: hover conditions differ: .*set-bonus",
            "removed-source": r"Paladin/Retribution 1:\d+: known acquisition route missing",
            "duplicate": r"Paladin/Retribution cold all 1:\d+: duplicate item row",
            "duplicate-alternative": r"Paladin/Retribution PR cold Shoulder: catalog-only item 22093 shown as an? addon recommendation",
            "conditional-grade": r"Mage/Fire filtered .*visible guide rank or color differs",
            "merge-variants": r"Druid/Feral tank PR cold all 1:\d+: published pick absent",
            "lost-location": r"Paladin/Retribution PR cold 1:\d+ item 11726: supported location absent",
            "lost-partial": r"Druid/Balance PR cold 1:\d+ item 23197: supported acquisition evidence has no rendered route",
            "lost-outfit-route": r"Hunter/Beast mastery PR cold 1:\d+ item 12654: supported acquisition evidence has no rendered route",
            "lost-dungeon-wing": r"Paladin/Protection PR cold 1:\d+ item 18718: authored Stratholme wing absent",
        }
        for mutation in MUTATIONS:
            result = audit(ROOT, lua, mutation=mutation)
            evidence = [error for error in result["errors"] if re.search(witnesses[mutation], error)]
            report["mutations"][mutation] = {"caught": bool(evidence), "example": (evidence or result["errors"])[:3]}
        report["ok"] = report["ok"] and all(result["caught"] for result in report["mutations"].values())
    if args.report:
        write_json(args.report, report)
    for error in report["errors"][:20]:
        print(error)
    print(f"Published Forever BiS {'passed' if report['ok'] else 'failed'}: {report['rows_verified']} visible recommendation rows")
    print(f"Combined BiS List: {report['combined_rows']} cold and restored rows, {report['distinguished_groups']} mixed-version groups")
    return int(not report["ok"])


if __name__ == "__main__":
    raise SystemExit(main())
