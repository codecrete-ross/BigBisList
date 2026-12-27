"""Exact Forever acquisition assertions. A source never asserts that a player can use it."""
from collections import defaultdict, Counter
import json
from pathlib import Path
import re

from tools.forever_guide_routes import ZONE_NAMES as DUNGEON_NAMES
from tools.project import load_json

WEB = "https://www.wowhead.com/forever/"
ENDPOINT = "https://nether.wowhead.com/forever/tooltip/item/"
TYPES = {("npc","drops"):"drop", ("object","contains"):"container", ("item","contains"):"container",
         ("spell","creates"):"crafted", ("npc","sells"):"vendor", ("quest","rewards"):"quest",
         ("quest","reward_choice"):"quest", ("object","drops"):"container"}
DIRECT = {"wowhead_rendered_listview", "wowhead_rendered_quest", "wowhead_public_quest_reward",
          "public_quest_page", "tooltip_endpoint", "wowhead_database", "wowhead_tooltip"}
UNSAFE = re.compile(r"[\x00-\x1f\x7f|<>]")
DOUBT = re.compile(r"\b(?:unknown|unconfirmed|unverified|comments?|possibly|likely|rumou?red|removed|unavailable|"
                   r"not (?:yet|available|confirmed|a drop)|no longer|unsure|maybe|TBD|TBC)\b", re.I)
PROFESSION = re.compile(r"\b(Blacksmithing|Engineering|Leatherworking|Tailoring|Enchanting|Alchemy|"
                        r"First Aid|Cooking|Fishing|Mining|Herbalism|Skinning)\b(?:\s+(\d{1,3})\b)?", re.I)
STANDING = re.compile(r"\b(Friendly|Honored|Revered|Exalted)\b", re.I)
FACTIONS = (("Stormpike Guard", "Alliance"), ("Frostwolf Clan", "Horde"), ("Silverwing Sentinels", "Alliance"),
            ("Warsong Outriders", "Horde"), ("League of Arathor", "Alliance"), ("The Defilers", "Horde"),
            ("Theramore Expeditionary Force","Alliance"), ("Darkspear Raiders","Horde"))
ZONE_NAMES = {**DUNGEON_NAMES, "The Barrow Deeps": "Barrow Deeps"}
RAIDS = ("Hyjal Summit", "Barrow Deeps", "Onyxia's Lair")
DUNGEONS = ("Blackrock Spire", "Upper Blackrock Spire", "Lower Blackrock Spire", "Blackrock Depths",
            "Scholomance", "Dire Maul", "Stratholme", "Maraudon", "Zul'Farrak", "Sunken Temple",
            "The Temple of Atal'Hakkar", "The Deadmines", "Scarlet Monastery", "Uldaman", "Gnomeregan",
            "Razorfen Downs", "Razorfen Kraul", "Shadowfang Keep", "The Stockade", "Blackfathom Deeps",
            "Ragefire Chasm", "Wailing Caverns")
LABELS = {"encounter":"Encounter","npc":"Source", "drop":"Drop", "vendor":"Vendor", "quest":"Quest", "crafted":"Crafting",
          "world_drop":"World drop", "container":"Container", "pvp":"PvP", "reputation":"Reputation",
          "exchange":"Exchange", "trash":"Trash", "area":"Location"}


def name(value):
    return isinstance(value, str) and 0 < len(value.strip()) <= 128 and not UNSAFE.search(value)


def clean(**fields):
    return {k:v for k,v in fields.items() if v is not None and v != ""}


def database(edge, key):
    """Authenticate direction and endpoints. A related spell need not create this item."""
    kind, rel = edge.get("subject_type"), edge.get("relation")
    entity = edge.get("subject_id")
    method = TYPES.get((kind,rel))
    if (not method or type(entity) is not int or entity < 1 or edge.get("object_type") != "item"
            or type(edge.get("object_id")) is not int or str(edge["object_id"]) != key
            or edge.get("confidence") not in DIRECT or edge.get("status", "confirmed") not in ("confirmed","verified")
            or edge.get("availability") in {"retired_legacy_route","unconfirmed","phase_gated","pending_live_review"}
            or not re.fullmatch(re.escape(WEB) + f"(?:{kind}={entity}|item={key})(?:/[^/?#]+)?", edge.get("source_url",""))):
        return
    fact = dict(method=method, entity=entity)
    if name(edge.get("subject_name")):
        fact["name"] = edge["subject_name"]
    if method == "quest":
        fact["reward"] = "Choice" if rel == "reward_choice" else "Guaranteed"
    if method == "vendor" and type(edge.get("price_copper")) is int and edge["price_copper"] > 0:
        fact["cost"] = edge["price_copper"]
    return fact


def tooltip(key, observed):
    """The endpoint for the base ID does not describe a specific random suffix."""
    proof = observed.get("evidence", {})
    if (not re.fullmatch(r"[1-9]\d{0,8}", key) or proof.get("url") != ENDPOINT + key
            or not re.fullmatch("[a-f0-9]{64}", proof.get("sha256","")) or not name(observed.get("name"))
            or (observed.get("item_stats") or {}).get("id",int(key)) != int(key)):
        return []
    return [dict(method="drop", name=r["entity_name"]) for r in observed.get("normalized_sources") or []
            if r.get("confidence") == "wowhead_tooltip" and r.get("source_url") == WEB + "item=" + key
            and r.get("type") == "drop" and name(r.get("entity_name")) and not DOUBT.search(r["entity_name"])
            and r.get("status", "confirmed") == "confirmed"]


def actor_details(text, actors, zones, zone):
    """Bind explicit qualifiers to link occurrences, even for two identical labels."""
    cursor, offsets = 0, []
    for _, label in actors:
        start = text.casefold().find(label.casefold(), cursor) if label else -1
        if start < 0:
            # No safe positional association. Leave the link itself available.
            return [clean(zone=zone) for _ in actors]
        cursor = start + len(label)
        offsets.append((start, cursor))
    details = []
    # "Seller A Seller B Area, Exalted" explicitly qualifies the shared
    # location. Do not extend an individual seller's requirement to a peer.
    shared = None
    if zone and len(actors) > 1 and not STANDING.search(text[:offsets[-1][1]]):
        suffix = text[offsets[-1][1]:]
        gate = re.fullmatch(r"\s*" + re.escape(zone) + r"\s*,\s*" + STANDING.pattern, suffix, re.I)
        if gate:
            shared = gate[1].title()
    for i, (_, end) in enumerate(offsets):
        next_start = offsets[i+1][0] if i+1 < len(offsets) else len(text)
        tail = text[end:next_start]
        branch = re.match(r"\s*\(\s*(Alliance|Horde)(?: Only)?\s*\)",tail,re.I)
        side = branch[1].title() if branch else None
        if len(actors) == 1:
            # The quest title itself may say "For The Horde!".
            outside = text[:offsets[i][0]] + " " + tail
            sides = set(re.findall(r"\b(?:Alliance|Horde)\b",outside))
            side = next(iter(sides)) if len(sides) == 1 else None
        locations = [z for z in zones if z.casefold() in tail.casefold()]
        area = locations[0] if len(locations)==1 else zone
        # In "Exalted with A Honored with B", the second prefix belongs
        # to the next link, even when no punctuation separates the two.
        prefix = STANDING.pattern + r"\s+with\s+(?:The\s+)?$"
        levels = {s.title() for s in STANDING.findall(re.sub(prefix, "", tail, flags=re.I))}
        before = re.search(prefix, text[:offsets[i][0]], re.I)
        if before:
            levels.add(before[1].title())
        details.append(clean(side=side, zone=area, standing=next(iter(levels)) if len(levels)==1 else shared))
    return details


def boss_group(text, zone):
    """A group in the matched Source cell asserts a drop, never an NPC ID."""
    if not zone or zone not in RAIDS + DUNGEONS:
        return False
    where = re.escape(zone)
    several = r"(?:multiple|several|various)"
    group = rf"{several} bosses"
    return re.fullmatch(
        rf"(?:(?:drops? from|dropped by|loot from) )?"
        rf"(?:{several} {where} bosses|{group} (?:(?:(?:in|of|from) )?{where}|\({where}\))"
        rf"|{where} *(?:[·:–-] *)?{group})\.?", text, re.I) is not None


def cell(text, links):
    """Only call on the Source column of a matched Forever item. Never parse surrounding article links."""
    text = " ".join(text.split())
    if not text or UNSAFE.search(text) or DOUBT.search(text) or re.search(r"\b(?:unobtainable|unreleased|not confirmed)\b",text,re.I):
        return []
    tags = defaultdict(list)
    for kind, entity, label in links:
        if type(entity) is int and entity > 0 and (not label or name(label)):
            tags[kind].append((entity, label))
    zones = [z for _,z in tags["zone"] if z] or [z for z in RAIDS + DUNGEONS if z.casefold() in text.casefold()]
    zone = zones[0] if len(zones) == 1 else None
    side_text = text
    for kind in ("quest","npc","object","item","spell"):
        for _,label in tags[kind]:
            if label:
                side_text = re.sub(re.escape(label), " ", side_text, flags=re.I)
    side = re.findall(r"\b(Alliance|Horde)\b", side_text)
    side = side[0] if len(set(side)) == 1 else None
    levels = {s.title() for s in STANDING.findall(text)}
    reputation = next(iter(levels)) if len(levels)==1 else None
    job = PROFESSION.search(text)
    rank = re.search(r"\b(?:pvp\s+)?(?:vendor\s+)?rank\s*(\d{1,2})\b",text,re.I)
    boe = "BoE" if re.search(r"\b(?:boe|bind on equip)\b",text,re.I) else None
    price = re.fullmatch(r"(\d+)x?\s+(Tarnished Undermine Real|Honor Points|Arathi Basin Mark of Honor)"
                         r"(?:\s*&\s*(\d+)x?\s+(Honor Points))?",text,re.I)
    if price:
        cost = f"{price[1]} {price[2]}"
        if price[3]:
            cost += f" + {price[3]} {price[4]}"
        return [dict(method="vendor",price=cost)]
    if re.search(r"\b(?:exchange|redeem|turn[- ]?in|token)\b",text,re.I) and tags["item"]:
        return [clean(method="exchange", entity=i, name=n, side=side) for i,n in tags["item"]]
    for kind, method in (("quest","quest"), ("object","container")):
        actors = tags[kind]
        if actors:
            details = actor_details(text,actors,zones,zone)
            return [clean(method=method, entity=i, name=n, **extra) for (i,n),extra in zip(actors,details)]
    if job or (tags["spell"] and not tags["npc"] and re.search(r"\b(craft|recipe|create)",text,re.I)):
        fields = clean(method="crafted", profession=job[1].title() if job else None,
                       skill=int(job[2]) if job and job[2] else None, binding=boe)
        if len(tags["spell"]) == 1 and (job or re.search(r"\b(craft|recipe|create)",text,re.I)):
            i,n = tags["spell"][0]
            fields.update(clean(entity=i, name=n if n and not PROFESSION.fullmatch(n) else None))
        return [fields] if len(fields) > 1 else []
    vendor = re.search(r"\b(?:vendor|sold by|purchase[ds]? from|buy from)\b",text,re.I)
    if tags["npc"]:
        routes = []
        details = actor_details(text,tags["npc"],zones,zone)
        for (i,n),extra in zip(tags["npc"],details):
            if n and n.casefold() not in text.casefold():
                continue
            if vendor:
                kind = "vendor"
            elif re.search(r"\b(?:drops?|dropped by|loot from)\b",text,re.I):
                kind = "drop"
            else:
                kind = "npc"
            routes.append(clean(method=kind, entity=i, name=n, **extra))
        if routes:
            return routes
    if vendor:
        plain = re.fullmatch(r"(?:sold by|buy from|purchase from)\s+([A-Za-z.' -]{2,72})",text,re.I)
        return [clean(method="vendor",name=plain[1] if plain else None, rank=int(rank[1]) if rank else None,
                      zone=zone,side=side,standing=reputation)]
    if re.search(r"\bworld (?:drop|boe|loot)", text,re.I):
        return [clean(method="world_drop",binding=boe)]
    if re.search(r"\b(?:tier\s*|t)0\.5\b.*quest",text,re.I):
        return [dict(method="quest", chain="Tier 0.5 quest chain")]
    if reputation or any(f.casefold() in text.casefold() for f,_ in FACTIONS):
        actors = sorted(((s,f) for f,s in FACTIONS if f.casefold() in text.casefold()),
                        key=lambda pair: text.casefold().find(pair[1].casefold()))
        details = actor_details(text,actors,zones,zone)
        # A leading "Exalted with A / B" or joint "A B Exalted" applies
        # to both factions. A single named branch never fills its neighbor.
        shared = reputation if len(actors) == 1 else None
        if len(actors) > 1 and reputation:
            group = r"(?:The )?" + r"(?:\s*(?:/|and|or|-)?\s+(?:The )?)".join(
                re.escape(label) for _,label in actors)
            level = re.escape(reputation)
            if re.fullmatch(rf"(?:{level}\s+with\s+{group}|{group}\s+(?:{level}|\({level}\)))(?:\s+\(.*\)|\s+Vendor:)?",text,re.I):
                shared = reputation
        factions = [clean(method="reputation", faction=f, standing=extra.get("standing") or shared, side=s)
                    for (s,f),extra in zip(actors,details)]
        return factions or [clean(method="reputation", standing=reputation, zone=zone, side=side)]
    if re.search(r"\bpvp\b", text,re.I):
        return [clean(method="pvp", rank=int(rank[1]) if rank else None, side=side)]
    if re.search(r"\btrash\b", text,re.I):
        return [clean(method="trash",zone=z,binding=boe) for z in zones or [None]]
    if re.search(r"\b(?:multiple|several|various)\b.*\bbosses\b", text, re.I):
        if boss_group(text, zone):
            return [dict(method="drop", zone=zone, group="Multiple bosses")]
        # Do not let a qualifier, ambiguous area or denial fall through to
        # the generic named-drop pattern as a fictitious creature.
        return [dict(method="area", zone=zone)] if zone else []
    plain = re.fullmatch(r"(?:drop(?:ped)? (?:by|from)|drops? from)\s+([A-Za-z.' -]{2,72})",text,re.I)
    if plain:
        return [dict(method="drop",name=plain[1])]
    if re.search(r"\bdrop\b",text,re.I):
        return [clean(method="drop", zone=zone, binding=boe)]
    if zone:
        return [dict(method="area",zone=zone)]
    return []


def canonical_location(fact):
    # Keep the observed spelling in the snapshot. Only these known area
    # aliases may share a location during comparison or raid classification.
    zone = fact.get("zone")
    return dict(fact, zone=ZONE_NAMES[zone]) if zone in ZONE_NAMES else fact


def resolve(facts):
    """Merge sparse observations of one relation without joining gates across branches."""
    def namespace(fact):
        method = fact["method"]
        return "npc" if method in ("npc","encounter","vendor","drop") else method

    # Numeric IDs and display names can recur across NPCs, quests and spells.
    by_actor = defaultdict(set)
    for f in facts:
        if f.get("name") and f.get("entity"):
            by_actor[namespace(f), f["name"]].add(f["entity"])
    roles = defaultdict(set)
    for f in facts:
        if f["method"] in ("vendor","drop"):
            roles[f.get("entity") or f.get("name")].add(f["method"])
    sides = defaultdict(set)
    for f in facts:
        if f.get("side") and f.get("entity"):
            sides[namespace(f), f["entity"]].add(f["side"])
    groups = defaultdict(list)
    for fact in facts:
        row = dict(canonical_location(fact))
        actors = by_actor[namespace(row), row.get("name")]
        if row.get("name") and not row.get("entity") and len(actors) == 1:
            row["entity"] = next(iter(actors))
        if row["method"] in ("npc","encounter"):
            known = roles[row.get("entity")] | roles[row.get("name")]
            if len(known) == 1 and (row["method"]=="npc" or "drop" in known):
                row["method"] = next(iter(known))
        affiliations = sides[namespace(row), row.get("entity")]
        if row.get("entity") and "side" not in row and len(affiliations) == 1:
            row["side"] = next(iter(affiliations))
        group = (row["method"],row.get("entity") or row.get("name"),row.get("side"),row.get("phase"),
                 row.get("faction"),row.get("profession"),row.get("zone") if not row.get("entity") else None)
        groups[group].append(row)
    result, held = [], []
    for group, rows in groups.items():
        out = {}
        for field in sorted(set().union(*rows)):
            options = sorted({r[field] for r in rows if field in r})
            if len(options) == 1:
                out[field] = options[0]
            else:
                held.append(dict(method=group[0],entity=group[1],field=field,values=options,side=group[2]))
        result.append(out)
    return sorted(result, key=lambda f: json.dumps(f, sort_keys=True)), held


def archived(state, previous):
    """Replay each receipt from its retained body before using non-seed observations."""
    from tools.forever_discovery import digest, observe
    baseline = dict(previous)
    stats = Counter()
    paths = defaultdict(list)
    for path in sorted((state / "captures").glob("*/*")):
        if path.is_dir():
            for meta in path.glob("*.meta"):
                if meta.stem.isdecimal():
                    paths[meta.stem].append(meta)
        elif path.suffix == ".meta" and path.stem.isdecimal():
            paths[path.stem].append(path)
    for latest in sorted((state / "observations/item").glob("*/latest.json")):
        key = latest.parent.name
        if not re.fullmatch(r"[1-9]\d{0,8}", key):
            continue
        try:
            row = load_json(latest)
            proof = row["evidence"]
            facts = tooltip(key,row)
            if not facts:
                stats["no_assertion"] += 1
                continue
            if row != load_json(latest.with_name(proof["sha256"]+".json")):
                raise ValueError("Mismatched observation history")
            meta = next((p for p in reversed(paths[key]) if load_json(p) == proof),None)
            if not meta:
                raise ValueError("Missing receipt")
            body = meta.with_suffix("").read_bytes()
            if digest(body) != proof["sha256"] or observe("item/"+key,body,proof) != row:
                raise ValueError("Changed observation")
            entry = dict(name=row["name"], slot=row.get("inventory_slot") or "Acquisition",
                         quality=row.get("quality") or "unknown", sha256=proof["sha256"],
                         url=proof["url"], facts=facts)
            prior = baseline.get(key)
            if prior and prior["name"] != row["name"]:
                stats["identity_hold"] += 1
                continue
            if prior and prior["facts"] != facts:
                # A new source is not proof that the old one disappeared.
                entry["facts"] = prior["facts"] + [f for f in facts if f not in prior["facts"]]
                entry["history"] = prior.get("history",[]) + [dict(sha256=prior["sha256"],facts=prior["facts"])]
            if not prior or prior["facts"] != entry["facts"]:
                baseline[key] = entry
            stats["verified"] += 1
        except (OSError, ValueError, TypeError, KeyError, AttributeError):
            stats["receipt_hold"] += 1
    return baseline, dict(stats)



def database_facts(snapshots):
    """Accept normalized Forever records only from the page that supplied the asserted relation."""
    for url, page in snapshots.items():
        if not url.startswith(WEB) or page.get("flavor") != "forever" or page.get("url") != url:
            continue
        if page.get("page_type") == "item":
            key = str(page["item_id"])
            if url == WEB + "item=" + key and page.get("tooltip_url") == ENDPOINT + key:
                for r in page.get("normalized_sources", []):
                    if (r.get("confidence") == "wowhead_tooltip" and r.get("type") == "drop"
                            and r.get("source_url") == url and name(r.get("entity_name"))
                            and not DOUBT.search(r["entity_name"]) and r.get("status","confirmed") == "confirmed"):
                        yield key, page["name"], dict(method="drop",name=r["entity_name"])
        for edge in page.get("relationships",[]):
            key = str(edge.get("object_id"))
            fact = database(edge, key)
            if fact and edge["source_url"] == url:
                if url.startswith(WEB+edge["subject_type"]+"=") and name(page.get("name")):
                    fact["name"] = page["name"]
                yield key, edge.get("object_name"), fact


def ambiguous_cells(page):
    # The older Pre-Raid format repeated a shared source cell on each item.
    # A slash-separated pair cannot safely be assigned to either by position.
    groups = defaultdict(set)
    for row in page["claims"]:
        value = row.get("acquisition") or {}
        if " / " in value.get("text","") or len({l["id"] for l in value.get("links",[])
                                                 if l["kind"] in ("quest","npc","spell")}) > 1:
            group = (row.get("section"),row.get("slot"),row.get("grade"),row.get("acquisition_digest"))
            groups[group].add(row["item"])
    # A faction pair can share the same standing across several rewards.
    # Keep that requirement, but do not treat it as an exact seller on its own.
    shared = {r.get("acquisition_digest") for r in page["claims"]
              if STANDING.search(r.get("acquisition",{}).get("text",""))
              and not any(v["kind"] in ("quest","spell","object") for v in r.get("acquisition",{}).get("links",[]))}
    return {k for k,items in groups.items() if len(items)>1 and k[-1] not in shared}


def pre_facts(doc):
    from tools.forever_published_gear import item_link
    for page in doc["sources"]:
        if page["publisher"] != "Wowhead" or not page["url"].startswith(WEB + "guide/"):
            continue
        ambiguous = ambiguous_cells(page)
        for row in page["claims"]:
            if (row.get("section"),row.get("slot"),row.get("grade"),row.get("acquisition_digest")) in ambiguous:
                continue
            value = row.get("acquisition")
            if (not value or not row.get("item") or row.get("suffix_name") and not row.get("suffix")
                    or not re.match(re.escape(WEB+"item="+str(row["item"]))+r"(?:[/?#]|$)",row.get("item_url") or "")):
                continue
            key,_ = item_link(row["item"],row.get("bonuses",[]),row.get("suffix"))
            links = [[v["kind"], v["id"], v["name"]] for v in value["links"]
                     if v["url"].startswith(WEB)]
            for fact in cell(value["text"],links):
                yield key, row.get("name"), fact


def checked_assertions(catalog):
    """The archive is an allowlist of literal drop assertions, never executable content or player access."""
    for key, row in catalog.get("assertions",{}).items():
        if (not re.fullmatch(r"[1-9]\d{0,8}",key) or row.get("url") != ENDPOINT+key
                or not re.fullmatch("[a-f0-9]{64}",row.get("sha256",""))
                or not all(name(row.get(f)) for f in ("name","slot","quality"))):
            raise ValueError("Invalid Forever item evidence")
        for f in row["facts"]:
            if (set(f) != {"method","name"} or f["method"] != "drop" or not name(f["name"])
                    or DOUBT.search(f["name"])):
                raise ValueError("Invalid Forever drop evidence")
            yield key,row["name"],f


def label(f):
    kind = f["method"]
    if kind == "drop" and f.get("zone") and f.get("group"):
        return f["zone"] + " · " + f["group"]
    parts = [LABELS[kind]]
    for field in ("profession","chain","name","zone","side","faction","standing","reward","binding","price"):
        if field in f and f[field] not in parts:
            parts.append(f[field])
    if "entity" in f and "name" not in f:
        parts.append("#"+str(f["entity"]))
    if "rank" in f:
        parts.append(f"Rank {f['rank']}")
    if "skill" in f:
        parts.append(f"Skill {f['skill']}")
    if "cost" in f:
        parts.append(f"{f['cost']} copper")
    return " · ".join(parts)


def missing(f):
    if f["method"] in ("npc","encounter"):
        return "Method unconfirmed"
    if f["method"] == "area":
        return "Source unconfirmed"
    if f["method"] == "vendor":
        if not f.get("name") and not f.get("entity"):
            return "Vendor unconfirmed"
        if "cost" not in f and not f.get("price"):
            return "Price unconfirmed"
    if f["method"] == "quest" and not f.get("entity"):
        return "Quest step unconfirmed"
    if f["method"] == "crafted" and not f.get("entity"):
        return "Recipe unconfirmed"
    if f["method"] == "drop" and not any(f.get(k) for k in ("name", "entity", "group")):
        return "Encounter unconfirmed"
    if f["method"] in ("pvp","reputation") and not f.get("entity"):
        return "Vendor unconfirmed"
    if f["method"] in ("drop","vendor","container") and not f.get("zone"):
        return "Location unconfirmed"


def grant(f):
    if f["method"] in ("npc","area","reputation","pvp"):
        return False
    return f["method"] == "world_drop" or any(f.get(k) for k in ("entity","name","zone","profession","chain"))


def encounter_conflicts(snapshot):
    """A localized or shortened boss name is not a second encounter."""
    actors, tokens = defaultdict(set), set()
    for publishers in snapshot["profiles"].values():
        for page in publishers.values():
            for row in page["claims"]:
                key = row["identity"]
                if row.get("token"):
                    tokens.add(key)
                    continue
                route = row.get("route") or {}
                activity = route.get("activity")
                if ZONE_NAMES.get(activity, activity) in RAIDS:
                    actors[key].update(n for t,n,_ in route.get("links",[]) if t == "npc")
    return tokens | {k for k, ids in actors.items() if len(ids)>1}


def stock_offer(edge, names, currencies, vendors):
    """Historical seller evidence for an exact current price, never current access."""
    key = str(edge.get("object_id"))
    stock = edge.get("stock") or {}
    seller = vendors.get(edge.get("subject_id"), {})
    if (edge.get("confidence") != "eg_link_observation" or edge.get("subject_type") != "npc"
            or edge.get("object_type") != "item" or edge.get("relation") != "sells"
            or not re.fullmatch(r"https://raw\.githubusercontent\.com/JIVESCORP/eg-link-output-wowf/"
                                r"[a-f0-9]{40}/data/wowf/[0-9.]+/vendors\.json(?:#gear-guide)?",edge.get("source_url",""))
            or key not in names or stock.get("itemId") != edge.get("object_id")
            or stock.get("name") != names[key] or stock.get("stack") != 1
            or not name(seller.get("name")) or seller.get("flavor") != "forever"):
        return
    parts = []
    for cost in stock.get("costItems",[]):
        amount, currency = cost.get("amount"), cost.get("currencyId")
        if (not currency or cost.get("itemId") or type(amount) is not int or amount<=0
                or (currency,cost.get("name")) not in currencies.get(key,set())):
            return
        parts.append(f"{amount} {cost['name']}")
    if parts:
        return key, " + ".join(parts), seller["name"]


def build(root, snapshot, catalog, tier, guides, records):
    """Project source facts across item families without passing them through the numerical Guide."""
    from tools import forever
    from tools.forever_guide_sources import CANONICAL, SNAPSHOT
    facts, holds, names = defaultdict(list), defaultdict(list), {}
    disputed = encounter_conflicts(snapshot)
    tokens, encounters = defaultdict(set), defaultdict(set)
    currencies, offers = defaultdict(set), defaultdict(set)
    for key,item in snapshot["items"].items():
        names[key] = item["name"]
    for key,item in catalog["items"].items():
        names.setdefault(key,item["name"])
    for number,item_name,*_ in load_json(root / CANONICAL / "guide_equipment.json")["items"]:
        names.setdefault(str(number),item_name)
    for group in ("items","leveling_items"):
        for item in load_json(root / CANONICAL / (group+".json"))["items"]:
            names.setdefault(str(item["id"]),item["name"])
    for pages in snapshot["profiles"].values():
        for publisher,page in pages.items():
            for row in page["claims"]:
                key = row["identity"]
                if row.get("token"):
                    tokens[key].update(row["token"])
                    continue
                route = row.get("route") or {}
                for kind,identifier,n in route.get("links",[]):
                    if kind == "npc" and route.get("activity"):
                        encounters[key].add(n)
                if publisher == "Wowhead" and page["url"].startswith(WEB+"guide/"):
                    facts[key].extend(route.get("facts",[]))
                    for kind,identifier,title in route.get("links",[]):
                        if kind=="currency":
                            currencies[key].add((identifier,title))
    snapshots = forever.read_snapshots(root / "data/raw/wowhead/forever")
    vendors = {s["entity_id"]:s for url,s in snapshots.items() if url.startswith(WEB+"npc=")
               and s.get("entity_id") and re.search(r"\b(?:Supply Officer|Trader|Vendor|Quartermaster|Merchant)\b",
                                                   s.get("description") or "",re.I)}
    for path in sorted((root / "data/raw/forever/eg_link").glob("*-vendors-*.json")):
        for edge in load_json(path).get("relationships",[]):
            offer = stock_offer(edge,names,currencies,vendors)
            if offer:
                key,price,actor = offer
                offers[key,price].add(actor)
    sources = Counter()
    for origin,stream in (("archive",checked_assertions(catalog)),("database",forever.acquisition_facts(snapshots)),
                          ("pre_raid",pre_facts(load_json(root / SNAPSHOT)))):
        for key,stated,f in stream:
            if key.split(":")[0] in tier["quarantine"]:
                continue
            if stated and names.get(key,stated).casefold().replace("’","'") != stated.casefold().replace("’","'"):
                holds[key].append(dict(field="identity",values=[names[key],stated]))
                continue
            sources[origin] += 1
            facts[key].append(f)
            if origin == "archive" and key not in records and key not in guides["items"]:
                row = catalog["assertions"][key]
                records[key] = [row["name"],row["slot"],row["quality"],False,"item:"+key,label(f)]
    index, checked, preferred = {}, {}, {}
    for key,rows in sorted(facts.items()):
        if not rows or key.split(":")[0] in tier["quarantine"]:
            continue
        # A boss credited alongside a token may drop only the token. Keep the
        # conflict local to that grant. Never infer redemption or set credit.
        kept = []
        for raw in rows:
            f = canonical_location(raw)
            if (key in disputed and f["method"] in ("npc","drop")
                    and (f.get("zone") in RAIDS or not f.get("zone"))
                    and (tokens[key] or f.get("name") in encounters[key])):
                holds[key].append(dict(field="token or direct drop" if tokens[key] else "encounter",
                                      values=sorted(encounters[key] | {f.get("name","Unknown")})))
                continue
            if f["method"] == "npc":
                npc = vendors.get(f.get("entity"),{})
                if npc and npc.get("name") == f.get("name"):
                    f = dict(f,method="vendor")
                    for faction,side in FACTIONS:
                        if faction in npc["description"] and f.get("side",side) == side:
                            f.update(faction=faction, side=side)
                elif f.get("zone") in RAIDS:
                    # The source column attributes this item to the encounter.
                    # Direct drop versus redemption is a separate question.
                    f = dict(f,method="encounter")
            kept.append(f)
        resolved, disputes = resolve(kept)
        checked[key] = resolved
        holds[key].extend(disputes)
        holds[key] = [json.loads(s) for s in sorted({json.dumps(h,sort_keys=True) for h in holds[key]})]
        # Only use an exact previously verified actor to refine a generic NPC.
        prior = guides["routes"].get(key, [])
        lines, paths, affiliations = [], [], {}
        for f in sorted(resolved,key=lambda x:(not grant(x),bool(missing(x)),not x.get("name"))):
            if any(isinstance(v,str) and not name(v) for v in f.values()):
                raise ValueError("Invalid source field")
            detail = missing(f)
            text = label(f)
            lines.append(text + (" · " + detail if detail else ""))
            if f.get("side"):
                affiliations[lines[-1]] = f["side"]
            if key not in guides["items"] and key not in catalog["items"]:
                continue
            if any(matches_source(f,p["source"]["primary_source"]) for p in prior):
                continue
            if any(p.get("verified") and p.get("encounter") == f.get("name") and
                   p.get("activity") == f.get("zone") for p in tier["routes"].get(key,[])):
                continue
            is_raid = f.get("zone") in RAIDS
            kind = "dungeon" if f["method"] == "drop" and f.get("zone") in DUNGEONS else f["method"]
            confirmed = grant(f)
            sellers = offers.get((key,f.get("price")),set())
            historical = next(iter(sellers)) if len(sellers)==1 and not confirmed and kind=="vendor" else None
            paths.append(clean(verified=confirmed, new=is_raid and confirmed, method=kind,
                               price=f.get("price"),standing=f.get("standing"),reportedSeller=historical,
                               encounter=f.get("name") or f.get("group") or f.get("profession") or LABELS[f["method"]],
                               activity=f.get("zone") or LABELS[f["method"]], reputation=f.get("faction"),
                               description=lines[-1], side=f.get("side"), wowhead=True))
        paths.sort(key=lambda p:not p["verified"])
        if paths:
            guides["routes"].setdefault(key,[]).extend(paths)
        if holds[key]:
            for field in sorted({h["field"] for h in holds[key]}):
                lines.append("Conflicting " + field + " · Check source")
        if lines:
            index[key] = list(dict.fromkeys(lines))
            first = affiliations.get(index[key][0])
            if first:
                for position, line in enumerate(index[key], 1):
                    side = affiliations.get(line)
                    if side and side != first:
                        preferred[key] = {side:position}
                        break
    tier["sourceFacts"] = index
    tier["sourcePreference"] = preferred
    for key, paths in guides["routes"].items():
        # Acquisition status is not access. Keep the independent set ledger untouched.
        if key in records and key not in tier["tokens"] and key not in tier["quarantine"] and any(
                p.get("wowhead") and p["verified"] for p in paths):
            records[key][3] = False
            if len(records[key]) == 4:
                records[key].append("item:" + key)
            if len(records[key]) == 5:
                records[key].append(index[key][0])
    return dict(inputs=dict(sources), holds={k:v for k,v in holds.items() if v},
                identities=len(index), facts=checked)


def matches_source(f,s):
    method = s.get("type")
    if not (method == f["method"] or f["method"] == "npc" and method in ("drop","vendor")):
        return False
    entity = s.get({"quest":"quest_id","crafted":"spell_id"}.get(method,"entity_id"))
    if f.get("entity"):
        return f["entity"] == entity
    return bool(f.get("name") and f["name"] == s.get("entity_name") or
                method == "crafted" and f.get("profession") and f["profession"] == s.get("profession"))
