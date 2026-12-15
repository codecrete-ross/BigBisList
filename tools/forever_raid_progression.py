"""Project collected routes independently of Guide rankings and live access."""
from tools.forever_discovery import safe_name


def compile_progression(catalog, review):
    tier = catalog["progression"]["raid-1"]
    raids = [safe_name(name) for name in tier["activities"]]
    routes, confirmed, tokens = {}, set(), {}
    for key, row in sorted(catalog["items"].items()):
        if row["status"] not in ("verified", "provisional") or row["phase"] not in ("raid-1", "pre-raid"):
            continue
        for route in row["routes"]:
            if route["phase"] != "raid-1" or route["status"] not in ("verified", "provisional"):
                continue
            verified = row["status"] == route["status"] == "verified" and bool(route.get("sources"))
            if verified:
                confirmed.add(key)
            facts = {field: safe_name(str(route[field])) for field in
                     ("activity", "encounter", "method", "quest", "reputation", "recipe", "unlock", "requirement")
                     if route.get(field)}
            routes.setdefault(key, []).append(dict(facts, verified=verified, new=row["phase"] == "raid-1"))
        if key in review["tokens"]:
            token = review["tokens"][key]
            tokens[key] = dict(classes=[safe_name(c) for c in token["classes"]], quest=safe_name(token["quest"]))
    sets = []
    for group in review["sets"]:
        if group["status"] != "verified" or not group.get("source"):
            continue
        pieces = [p for p in group["pieces"] if p["key"] in confirmed and p["status"] == "verified"
                  and p["key"] not in tokens]
        if len({p["key"] for p in pieces}) != len(pieces):
            raise ValueError("Duplicate tier piece")
        bonuses = [b for b in group["bonuses"] if b["status"] == "verified" and b["count"] > 0]
        sets.append(dict(name=safe_name(group["name"]), classes=group["classes"], pieces=pieces,
                         bonuses=sorted(bonuses, key=lambda b: b["count"])))
    return dict(raids=raids, routes=routes, tokens=tokens, gaps=review["gaps"], sets=sets)
