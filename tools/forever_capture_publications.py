"""Independent visible-cell expectations for the captured Forever tables."""
from hashlib import sha256
import json
from pathlib import Path
import re


PHASES = ("unchanged reload", "clear one", "clear all")
DRAWS = ("publication", "first eligible draw")
# Digests from the verified 4d9b5e73 captured replays. The payload includes
# the visible header, status, and ordered item, name, rank, route and ownership.
EXPECTED = {'Protection': {'clear all': '53366611688d3a9e86fe360f380e787ce948e3f952314e10a0adcb91089d6cbd',
                'clear one': '146a0e89fff02a5e0f5654cfc5c8256b568429d9a261a36a7d7b834df5241614',
                'unchanged reload': '146a0e89fff02a5e0f5654cfc5c8256b568429d9a261a36a7d7b834df5241614'},
 'Retribution': {'clear all': 'a93694539700f4f367e5414ac641f321afafec0b2d75c0ee8f27c6570bee16dd',
                 'clear one': '375a581794444bee97a27fe44a599ac76d836a6881357e7f4ac636472df439e1',
                 'unchanged reload': '375a581794444bee97a27fe44a599ac76d836a6881357e7f4ac636472df439e1'}}


# The compact layout exposes an eighth intersecting row. Verify it
# independently against Wowhead Paladin Pre-Raid Head position 8 and
# preserve the original seven-row oracle for both draws.
EIGHTH = {
    "Protection": ["8", "10388", "Hyperion Helm of the Defender", "Option", "World drop", "Missing"],
    "Retribution": ["8", "22411", "Helm of the Executioner", "Great",
                    "Dungeon drops Drop: Baron Rivendare (Stratholme)", "Missing"],
}


def _digest(snapshot):
    content = json.dumps(snapshot, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode()
    return sha256(content).hexdigest()


def original_view(snapshot, spec, phase):
    if phase != "clear all":
        return snapshot
    header, rows = snapshot["header"], snapshot["rows"]
    if header[3] != "8" or len(rows) != 8 or rows[7] != EIGHTH[spec]:
        return None
    original = [row.copy() for row in rows[:7]]
    if spec == "Protection":
        # The compact source no longer repeats the item name. Require
        # that exact change on these two crafts before reconstructing it.
        for row, item in zip(original, ("250599", "250597")):
            if row[1] != item or row[4] != "Have it crafted · Blacksmithing":
                return None
            row[4] += " " + row[2]
    return {"header": [*header[:3], "7", *header[4:]], "rows": original}



# Ordered Wowhead ranks come from the source document, before canonicalization.
# Only the non-published alternatives are covered by the old membership digest.
# Verify the current publisher prefix for every slot, then replace that prefix
# with the historical source fields before checking the original commitment.
BASE = Path(__file__).resolve().parents[1]
RAW = BASE / "data/raw/forever-guides/recommendations.json"
FROZEN = BASE / "tests/fixtures/forever_paladin_pr_4d9b5e73.json"
# Alliance fixture. Defiler's girdle and both Revantusk rewards are Horde only.
HORDE = {20177, 19120, 270225}


def published(spec, source=None):
    pages = (source if source is not None else json.loads(RAW.read_text(encoding="utf-8")))["sources"]
    page, = (p for p in pages if p["publisher"] == "Wowhead" and p["profile"] == "Paladin/" + spec)
    ranks = {}
    for row in page["claims"]:
        if row["kind"] != "ranked" or row["item"] in HORDE:
            continue
        if row["phase"] != "PR" or row.get("suffix") or row.get("bonuses"):
            raise ValueError("An unexpected edition or exact variant entered the recorded Pre-Raid case")
        ranks.setdefault(row["slot"], []).append(row)
    return ranks


def historical_membership(spec, items, ranks):
    historical = json.loads(FROZEN.read_text(encoding="utf-8"))[spec]
    slots = {}
    for token in items.split(","):
        item, slot = token.split(":")
        if slot != next(reversed(slots), None) and slot in slots:
            raise ValueError("Separated slot group")
        slots.setdefault(slot, []).append(int(item))
    if set(slots) != set(historical) or set(slots) != set(ranks):
        raise ValueError("Dropped or unexpected slot group")
    result = []
    for slot, ids in slots.items():
        primary = [row["item"] for row in ranks[slot]]
        if ids[:len(primary)] != primary:
            raise ValueError(f"Missing, misplaced or extra publisher choice in {slot}")
        extras = ids[len(primary):]
        if spec == "Protection":
            # Reviewed Armor recoveries from the 71619 client. Require the
            # complete new neighborhood, including displacement of 11910.
            corrections = {
                "Wrist": ([11767, 280010], [11767]),
                "Legs": ([16728, 280024, 22092, 7921], [16728, 22092, 11910, 7921]),
                "Feet": ([16734, 13259, 22087], [16734, 22087]),
                "Off Hand": ([9403, 14528, 11915], [9403, 11915]),
            }
            if slot in corrections:
                current, old = corrections[slot]
                start = extras.index(current[0])
                if extras[start:start + len(current)] != current:
                    raise ValueError("Recovered Armor changed the wrong neighbors in " + slot)
                extras[start:start + len(current)] = old
        original = [item for item in historical[slot] if item not in HORDE]
        result.extend(f"{item}:{slot}" for item in original + extras)
    return ",".join(result)

# Fixed client and route evidence for the two visible Pre-Raid Head sections.
# Labels and order still follow the incoming author, including changed grades.
ROUTES = {
    ("Protection", "Blacksmithing"): "Have it crafted · Blacksmithing",
    ("Retribution", "Blacksmithing"): "Crafted Craft: Blacksmithing",
    ("Retribution", "Warchief Rend Blackhand (Upper Blackrock Spire)"):
        "Drops from Warchief Rend Blackhand Upper Blackrock Spire",
    ("Retribution", "General Drakkisath (Upper Blackrock Spire)"):
        "Drops from General Drakkisath Upper Blackrock Spire",
    ("Retribution", "Leatherworking"): "Crafted Craft: Leatherworking",
    ("Protection", "Tier 0.5 Questline"): "Guide lists Tier 0.5 Questline",
    ("Protection", "9000 Honor Points & 15x Alterac Valley Mark of Honor"):
        "Guide lists 9000 Honor Points & 15x Alterac Valley Mark of Honor",
    ("Protection", "Marduk Blackpool (Scholomance)"): "Guide lists Marduk Blackpool Scholomance",
    ("Protection", "Gyth (UBRS)"): "Drops from Gyth Upper Blackrock Spire",
    ("Protection", "Balnazzar (Strat Live)"): "Drops from Balnazzar Stratholme (Live side)",
    ("Protection", "World Drop"): "World drop",
    ("Protection", "Direhorn Matriarch (Shaper's Terrace)"): "Drops from Direhorn Matriarch The Shaper's Terrace",
    ("Retribution", "Saving the Best for Last Saving the Best for Last"): "Quests Quest: Saving the Best for Last",
    ("Retribution", "The Unforgiven (Stratholme)"): "Dungeon drops Drop: The Unforgiven (Stratholme) 20.6%",
    ("Retribution", "Scarlet Executioner (Western Plaguelands)"): "Drop · Scarlet Executioner · Location unconfirmed Source: Scarlet Executioner",
    ("Retribution", "Baron Rivendare (Stratholme)"): "Dungeon drops Drop: Baron Rivendare (Stratholme)",
}


def expected_cell(spec, position, claim, worn):
    name = claim["name"]
    if claim["item"] == 10388:
        name += " of the Defender"
    label = claim["grade"].split(" - ", 1)[0]
    labels = ("Alternative BiS", "Near BiS", "BiS", "Great", "Good", "Optional", "Option", "Alternative")
    grade = next((g for g in labels if re.search(r"\b" + re.escape(g) + r"\b", label, re.I)), claim["grade"])
    source = ROUTES[spec, claim["acquisition"]["text"]]
    if claim["item"] == 279253 and claim["acquisition"]["text"] == "Leatherworking":
        source = "Have it crafted · Leatherworking 300 Pattern: Outlaw's Collar"
    return [str(position), str(claim["item"]), name, grade,
            source, "Equipped" if claim["item"] == worn else "Missing"]


def expected_view(spec, phase, ranks, evidence):
    total, compared, unknown, rows, worn = evidence
    if total != rows or compared + unknown != total:
        raise ValueError("Incomplete comparison ledger")
    if phase == "clear all":
        visible = ranks["Head"][:8]
        status = f"{total} results"
    elif spec == "Protection":
        # The ring is below the fold. Both exact identities are required in
        # the full membership test, separate from the intersecting frames.
        cloak, = [row for row in ranks["Back"] if row["item"] == 280045]
        visible = [cloak]
        status = f"{unknown} unverified · Turn off Available now to inspect"
    else:
        visible, status = [], "0 results"
    return {"header": ["true", "phase", "Item|Guide rank|Where to go|Owned|", str(len(visible)), status],
            "rows": [expected_cell(spec, j, row, worn) for j, row in enumerate(visible, 1)]}

def verify(log, spec, *, source=None, archived=False):
    table, evidence = {}, {}
    ranks = None if archived else published(spec, source)

    for line in log.splitlines():
        parts = line.split("\t")
        if parts[0] == "table-evidence":
            if len(parts) != 9 or parts[1] != spec or tuple(parts[2:4]) in evidence:
                return {"passed": False, "problem": "Bad or duplicate comparison ledger"}
            evidence[tuple(parts[2:4])] = tuple(map(int, parts[4:]))
            continue
        if parts[0] not in {"table-publication", "table-cell"}:
            continue
        kind, observed_spec, phase, draw, *fields = parts
        if observed_spec != spec:
            return {"passed": False, "problem": "The visible table changed the captured spec"}
        group = table.setdefault((phase, draw), {"rows": []})
        if kind == "table-publication":
            if len(fields) != 6 or "header" in group:
                return {"passed": False, "problem": "A captured table publication is malformed or repeated"}
            if fields[2] != "Item|Wowhead|For you|Where to go|Owned|":
                return {"passed": False, "problem": "The publisher, personal advice or route column changed"}
            # Check the new heading first. Compare the original cells under
            # their original labels against the unchanged 4d9b5e73 oracle.
            fields[2] = "Item|Guide rank|Where to go|Owned|"
            group["header"] = fields[:-1]
        else:
            if len(fields) != 8:
                return {"passed": False, "problem": "A visible row did not report all of its cells"}
            group["rows"].append(fields[:-2])
    required = [(phase, draw) for phase in PHASES for draw in DRAWS]
    if list(table) != required or any("header" not in state for state in table.values()):
        return {"passed": False, "problem": "A captured publication or its first eligible draw is missing or extra"}
    if not archived and list(evidence) != required:
        return {"passed": False, "problem": "Incomplete comparison ledger"}
    if not archived and spec == "Protection":
        # Fixed client/model inputs, independently calculated against the
        # best owned combination for EACH purpose. Two different baselines.
        # Cloak: -2 Sta -52 Armor, +3 SP +18 AP. Ring: -5 Def, +2 SP +3 Int.
        # The exact physical replacements stay in the local replay proof.
        cloak = "Survival -8.2 Threat +8.2"
        ring = "Survival -6.3 Threat +3.3"
        first = [line.split("\t")[1:] for line in log.splitlines() if line.startswith("first-advice\t")]
        scrolled = [line.split("\t")[1:] for line in log.splitlines() if line.startswith("scrolled-advice\t")]
        if first != [[spec, p, d, "280045", cloak] for p, d in required if p != "clear all"]:
            return {"passed": False, "problem": "The first visible tradeoff lost a purpose or changed value"}
        if sorted(scrolled) != sorted([["280045", cloak], ["17045", ring]]):
            return {"passed": False, "problem": "The scrolled ring or drape lost its tradeoff"}
    results = []
    for phase, draw in required:
        snapshot = table[phase, draw]
        actual = _digest(snapshot)
        if not archived:
            try:
                expected = expected_view(spec, phase, ranks, evidence[phase, draw])
            except (ValueError, KeyError) as exc:
                return {"passed": False, "problem": f"Unresolved first-paint fact in {phase}: {exc}"}
            results.append({"phase": phase, "draw": draw, "visible_rows": len(snapshot["rows"]),
                            "sha256": actual, "source_view_sha256": _digest(expected), "match": snapshot == expected})
            continue
        original = original_view(snapshot, spec, phase)
        comparable = _digest(original) if original is not None else None
        results.append({"phase": phase, "draw": draw, "visible_rows": len(snapshot["rows"]),
                        "sha256": actual, "original_sha256": comparable, "match": EXPECTED[spec][phase] == comparable})
    return {"passed": all(record["match"] for record in results), "records": results}
