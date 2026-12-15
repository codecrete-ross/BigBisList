"""Independent checks on recorded controls, including intermediate draws."""
from itertools import combinations


def best_pair(items, cap, bonus):
    """Bounded fixture model. Inputs are explicit reviewed point values."""
    legal = []
    for left, right in combinations(items, 2):
        if left["guid"] == right["guid"] or left.get("unique") and left["unique"] == right.get("unique"):
            continue
        if not all(i["eligible"] and i["owned"] for i in (left,right)):
            continue
        value = left["points"] + right["points"] + min(cap, left["hit"]+right["hit"])
        if left.get("set") and left["set"] == right.get("set"):
            value += bonus[left["set"]]
        legal.append((value, tuple(sorted((left["guid"],right["guid"])))))
    highest = max((v for v,_ in legal),default=None)
    return {pair for v,pair in legal if v == highest}


def watch(trace):
    """Compare external expectations to observations, never treating unknown as zero."""
    seen = {}
    for n, event in enumerate(trace):
        kind = event["type"]
        if kind == "draw":
            if event["expected"] != event["displayed"]:
                yield n, "wrong-"+event["control"]
            if event.get("published") and event["bound"] != event["requested"]:
                yield n, "stale-publication"
            if event.get("validated_saved") and not event["published"] and event.get("eligible"):
                yield n, "saved-first-draw"
            if event.get("eligible") and event.get("ready_before_frame") and not event["published"]:
                yield n, "late-publication"
            if event.get("published") and "semantic" in event:
                key = tuple(event["bound"])
                if seen.setdefault(key,event["semantic"]) != event["semantic"]:
                    yield n, "inconsistent-verdict"
        elif kind == "swap":
            if event["intermediate_scans"] or event["scans"] != 1:
                yield n, "swap-reconciliation"
        elif kind == "work":
            if event.get("passive") and event["personal_jobs"]:
                yield n, "passive-calculation"
            if event.get("closed") and event["consumer_jobs"]:
                yield n, "missing-cancellation"
            if event.get("validated") and event["scores"]:
                yield n, "repeat-score"
            if event.get("idle_seconds",0) >= 600 and event["recurring"]:
                yield n, "idle-work"
            if event.get("dispatch_count",0)>1 and event.get("one_shot"):
                yield n, "duplicate-dispatch"
        else:
            raise ValueError(f"Unknown observation {kind}")
