"""Project collected routes independently of Guide rankings and live access."""
from tools.forever_discovery import safe_name
from tools.project import ROOT, load_json


def projected_routes(row):
    """The complete ordered route list seen by the player, including grant status."""
    if row["status"] not in ("verified", "provisional") or row["phase"] not in ("raid-1", "pre-raid"):
        return
    for route in row["routes"]:
        # Carry-forward must be supported for the selected tier explicitly.
        earlier = route["phase"] == "pre-raid" and "raid-1" in route.get("verified_through", [])
        if not (earlier or route["phase"] == "raid-1") or route["status"] not in ("verified", "provisional"):
            continue
        verified = row["status"] == route["status"] == "verified" and bool(route.get("sources"))
        if earlier and not verified:
            continue
        facts = {field: safe_name(str(route[field])) for field in
                 ("activity", "encounter", "method", "quest", "reputation", "recipe", "unlock", "requirement")
                 if route.get(field)}
        yield dict(facts, verified=verified, new=not earlier and row["phase"] == "raid-1")


def compile_progression(catalog, review):
    evidence = load_json(ROOT / review["client_file"])
    if evidence["phase"] != "raid-1" or evidence["unresolved"] or any(
        evidence["source"].get(k) != v for k, v in review["client"].items()
    ):
        raise ValueError("Stale or incomplete raid export")
    tier = catalog["progression"]["raid-1"]
    raids = [safe_name(name) for name in tier["activities"]]
    routes, confirmed, tokens, restrictions = {}, set(), {}, {}
    quarantine = review.get("quarantine", {})
    for key, row in sorted(catalog["items"].items()):
        if key.split(":")[0] in quarantine:
            continue
        if row["status"] not in ("verified", "provisional") or row["phase"] not in ("raid-1", "pre-raid"):
            continue
        item = evidence["items"].get(key)
        if item and item["name"] != row["name"]:
            raise ValueError(f"Conflicting raid identity {key}")
        restriction = review.get("restrictions", {}).get(key)
        if restriction and restriction["name"] == row["name"]:
            restrictions[key] = {k: v for k, v in restriction.items() if k != "name"}
        if item:
            requirements = restrictions.setdefault(key, {})
            for field in ("required_level", "starts_quest", "skill", "skill_rank", "faction_id", "standing"):
                if item.get(field):
                    requirements[field] = item[field]
        for projected in projected_routes(row):
            if projected["verified"]:
                confirmed.add(key)
            routes.setdefault(key, []).append(projected)
        if key in review["tokens"]:
            token = review["tokens"][key]
            tokens[key] = dict(classes=[safe_name(c) for c in token["classes"]], quest=safe_name(token["quest"]))
    sets = []
    for group in review["sets"]:
        if group["status"] != "verified" or not group.get("source"):
            continue
        for piece in group["pieces"]:
            item = evidence["items"].get(piece["key"])
            if item and group.get("id") and item.get("set_id") != group["id"]:
                raise ValueError("Set membership conflicts with the client")
        pieces = [p for p in group["pieces"] if p["key"] in confirmed and p["status"] == "verified"
                  and p["key"] not in tokens and p.get("name", catalog["items"][p["key"]]["name"])
                  == catalog["items"][p["key"]]["name"]]
        provisional = [p["key"] for p in group["pieces"] if p["key"] in routes and p not in pieces
                       and p.get("name") == catalog["items"][p["key"]]["name"]]
        if len({p["key"] for p in pieces}) != len(pieces):
            raise ValueError("Duplicate tier piece")
        bonuses = [b for b in group["bonuses"] if b["status"] == "verified" and b["count"] > 0]
        sets.append(dict(name=safe_name(group["name"]), classes=group.get("classes", []), pieces=pieces,
                         provisional=provisional,
                         bonuses=sorted(bonuses, key=lambda b: b["count"])))
    return dict(raids=raids, routes=routes, tokens=tokens, gaps=review["gaps"], sets=sets,
                restrictions=restrictions, quarantine=quarantine)
