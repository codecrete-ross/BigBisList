"""Independent visible-cell expectations for the captured Forever tables."""
from hashlib import sha256
import json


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


def verify(log, spec):
    table = {}
    for line in log.splitlines():
        parts = line.split("\t")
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
    results = []
    for phase, draw in required:
        snapshot = table[phase, draw]
        content = json.dumps(snapshot, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode()
        actual = sha256(content).hexdigest()
        results.append({"phase": phase, "draw": draw, "visible_rows": len(snapshot["rows"]),
                        "sha256": actual, "match": EXPECTED[spec][phase] == actual})
    return {"passed": all(record["match"] for record in results), "records": results}
