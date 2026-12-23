"""Forever observations. Acquisition and scoring have distinct evidence."""
from __future__ import annotations

from collections import Counter, defaultdict
from datetime import datetime, timezone
from hashlib import sha256
import json
from pathlib import Path
import re
import subprocess
import time
from urllib.parse import urlsplit

from bs4 import BeautifulSoup

from tools.project import load_json

CATALOG = "data/canonical/forever/discovery.json"
TRACKER = "https://wowforeverraid.com/raid-loot"
ANNOUNCEMENT = "https://us.forums.blizzard.com/en/wow/t/wow-forever-raid-items-update-incoming/2447823/1"
TOOLTIP = "https://nether.wowhead.com/forever/tooltip/"
UNLOCK = "https://worldofwarcraft.blizzard.com/en-gb/news/24320506/world-of-warcraft-forever-raids-go-live-9-december"
PAGES = {"unlock": UNLOCK, "raid": TRACKER, "tier": "https://wowforeverraid.com/tier-tokens", "announcement": ANNOUNCEMENT,
         "builds": "https://wago.tools/api/builds",
         **{k: "https://www.wowhead.com/forever/" + k for k in
            ("items", "quests", "factions", "professions", "item-sets", "npcs", "objects")}}
ENTITIES = ("item", "quest", "spell", "npc", "object", "faction", "item-set")
IDENTITY = re.compile(r"[1-9][0-9]{0,8}(?::-?[0-9]{1,9})*")


def digest(raw):
    return sha256(raw).hexdigest()


def save(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    temp = path.with_suffix(".partial")
    temp.write_text(json.dumps(value, sort_keys=True, ensure_ascii=False, indent=2) + "\n", encoding="utf8")
    temp.replace(path)


def tracker(raw):
    raids = {"barrow-h": "Barrow Deeps", "hyjal-h": "Hyjal Summit", "onyxia-h": "Onyxia's Lair"}
    rows, gaps = defaultdict(list), []
    raid = boss = None
    for node in BeautifulSoup(raw, "html.parser").select("h2,h3,tr[data-id]"):
        if node.name == "h2":
            raid, boss = raids.get(node.get("id")), None
        elif raid and node.name == "h3":
            boss = node.get_text(" ", strip=True).split(" 0 items")[0]
            boss = re.sub(r"\s+\d+ items?$", "", boss)
            if node.small and node.small.get_text(strip=True).startswith("0 "):
                gaps.append([raid, boss])
        elif raid and boss and node.name == "tr":
            key = node["data-id"]
            if key.isdecimal() and len(key) <= 9:
                rows[key].append(dict(activity=raid, encounter=boss, method="trash" if boss == "Trash mobs" else "drop",
                                      phase="raid-1", source=TRACKER, family="wowhead", status="provisional",
                                      name=node.select_one(".lf-name").get_text(strip=True)))
    if not rows:
        raise ValueError("No raid rows")
    return rows, gaps


def relationships(html):
    # Never follow arbitrary links supplied by an external document.
    return sorted({f"{kind}/{number}" for kind, number in re.findall(
        r'/forever/(' + "|".join(ENTITIES) + r')=([1-9]\d{0,8})(?!\d)', html)})


def safe_name(name):
    if not isinstance(name, str) or not name.strip() or not 1 <= len(name) <= 128 or re.search(r'[|<>\x00-\x1f\x7f]', name):
        raise ValueError("Invalid display name")
    return name


def observe(key, raw, receipt):
    from tools.scrape_wowhead import parse_item_tooltip_endpoint

    document = json.loads(raw)
    if not isinstance(document, dict):
        raise ValueError("Expected an entity object")
    name = safe_name(document["name"])
    html = document["tooltip"]
    if not isinstance(html, str) or not html or len(html) > 500000:
        raise ValueError("Invalid tooltip")
    links = relationships(html)
    row = dict(name=name, links=links, evidence=receipt)
    if key.startswith("item/"):
        number = key.split("/")[1]
        parsed = parse_item_tooltip_endpoint("https://www.wowhead.com/forever/item=" + number, raw.decode("utf8"))
        row.update({field: parsed.get(field) for field in ("inventory_slot", "binding", "item_stats",
                   "normalized_sources", "normalized_requirements", "item_kind", "quality")})
        # The general scraper defaults missing routes to PR. A discovery has no such default.
        if row["item_stats"]:
            row["item_stats"].pop("phase", None)
        row["unique_equipped"] = "Unique-Equipped" in parsed["description"]
        row["detail_digest"] = digest(parsed["description"].encode())
    return row


def follow_pages(cache, label, url, *, limit=12, start=1):
    """Only use numbered offsets on the same registered listing. Persist the next page."""
    found, proof = set(), []
    for page in range(start, start + limit):
        address = url if page == 1 else f"{url}?page={page}"
        raw, receipt = cache.get(label if page == 1 else f"{label}-{page}", address)
        html = raw.decode("utf8", "replace")
        found.update(relationships(html))
        proof.append(receipt)
        yield found, proof, page
        if not re.search(r'[?&]page=' + str(page + 1) + r'(?![0-9])', html):
            yield found, proof, 0
            return


def resolve_routes(claims):
    """Count independent origins per exact route, including gates and progression."""
    groups = defaultdict(list)
    for claim in claims:
        key = json.dumps({k: v for k, v in claim.items() if k not in
                          ("source", "family", "authority", "status", "revision", "name")}, sort_keys=True)
        groups[key].append(claim)
    return [{**json.loads(key), "status": "verified" if any(c.get("authority") == "forever" for c in group)
             or len({c["family"] for c in group}) >= 2 else "provisional",
             "sources": sorted({c["source"] for c in group})} for key, group in sorted(groups.items())]


def preserve_routes(previous, incoming):
    """Retain compatible alternatives, withholding only disputed details on the same grant."""
    result = [dict(route) for route in incoming]
    for old in (previous or {}).get("routes", []):
        if old["status"] == "verified" and old not in result:
            result.append(dict(old))
    # Separate sellers, phases and factions may legitimately have different prices.
    grouped = defaultdict(list)
    for route in result:
        if route["status"] == "verified" and (route.get("entity") or route.get("encounter")):
            details = ("cost","price","price_copper","standing","min_level","reward")
            key = json.dumps({k:v for k,v in route.items() if k not in (*details,"sources","disputes")}, sort_keys=True)
            grouped[key].append(route)
    for rows in grouped.values():
        if len(rows) == 1:
            continue
        merged = rows[0]
        disputes = {}
        for field in details:
            values = [v for r in rows for v in r.get("disputes",{}).get(field,[])]
            values.extend(r[field] for r in rows if field in r)
            unique = {json.dumps(v,sort_keys=True):v for v in values}
            if len(unique) == 1:
                merged[field] = next(iter(unique.values()))
            elif unique:
                merged.pop(field,None)
                disputes[field] = [unique[k] for k in sorted(unique)]
        if disputes:
            merged["disputes"] = disputes
        merged["sources"] = sorted({url for r in rows for url in r["sources"]})
        for row in rows[1:]:
            result.remove(row)
    return result


def reconcile(previous, observed, claims, existing, *, identity=None, phase=None):
    # Preserve verified facts across missing responses. A changed identity needs review.
    if not observed:
        if not previous or not claims or previous.get("identity") != "verified":
            return previous, "missing"
        if existing and previous["name"] != existing or any(
                c.get("name",previous["name"]) != previous["name"] for c in claims):
            return previous, "conflicting"
        additions = [r for r in resolve_routes(claims) if r["status"]=="verified" and r not in previous["routes"]]
        if not additions or previous["status"] not in ("provisional","verified"):
            return previous, "missing"
        return dict(previous,routes=preserve_routes(previous, previous["routes"]+additions),status="verified"),"verified"
    name = observed["name"]
    if any(value and value != name for value in
           [existing, (previous or {}).get("name"), *(c.get("name") for c in claims)]):
        return previous, "conflicting"
    from tools.forever_acquisition import tooltip
    phase = phase or (previous or {}).get("phase") or next((c["phase"] for c in claims if c.get("phase")), "raid-1")
    explicit = [dict(method="drop", encounter=f["name"], phase=phase, family="wowhead", authority="forever",
                     source=observed["evidence"]["url"]) for f in tooltip(identity, observed)] if identity else []
    routes = resolve_routes([*claims, *explicit]) if claims or explicit else list((previous or {}).get("routes", []))
    row = dict(identity="verified", name=name, slot=observed["inventory_slot"] or "Acquisition",
               quality=observed["quality"], routes=routes, phase=phase,
               statistics="unreviewed", effects="unreviewed", recommendation=False,
               availability="unconfirmed", status="provisional", evidence=observed["evidence"])
    if previous:
        # Source disappearance never revokes a confirmed route.
        routes = row["routes"] = preserve_routes(previous, routes)
        if previous.get("status") in ("unavailable", "retired", "verified"):
            if previous["evidence"]["sha256"] != row["evidence"]["sha256"]:
                if previous["status"] == "verified" and explicit and previous.get("identity")=="verified":
                    return dict(previous, routes=routes, evidence=row["evidence"]), "verified"
                return previous, "review"
            if previous["status"] != "verified":
                return previous, previous["status"]
            return dict(previous, routes=routes), "verified"
        if previous["evidence"]["sha256"] == row["evidence"]["sha256"] and previous["routes"] == routes:
            return previous, previous["status"]
    if any(route["status"] == "verified" for route in routes):
        row["status"] = "verified"
    return row, row["status"]


def search_index(catalog):
    result = {}
    for key, row in sorted(catalog["items"].items()):
        if row.get("identity") != "verified" or row.get("recommendation") is not False:
            raise ValueError("Discovery search requires a verified identity outside recommendations")
        if not IDENTITY.fullmatch(key) or row["phase"] not in ("leveling", "pre-raid", "raid-1", "future", "unknown"):
            raise ValueError("Invalid discovery identity or phase")
        if row["status"] not in ("provisional", "verified"):
            continue
        if row["status"] == "verified" and not any(r["status"] == "verified" for r in row["routes"]):
            raise ValueError("Missing verified acquisition")
        record = [safe_name(row["name"]), safe_name(row["slot"]), safe_name(row["quality"] or "unknown"),
                  row["status"] == "provisional"]
        if ":" in key:
            payload = row.get("item_link", "")
            if not re.fullmatch(r"item:" + key.split(":")[0] + r"[:0-9-]{1,220}", payload):
                raise ValueError("An exact variant needs a full item link")
            record.append(payload)
        if row["status"] == "verified":
            if len(record) == 4:
                record.append("item:" + key)
            route = next(r for r in row["routes"] if r["status"] == "verified")
            record.append(" · ".join(safe_name(field) for field in
                          (route.get("activity"),route.get("encounter") or route["method"]) if field))
        result[key] = record
    return result


class Capture:
    def __init__(self, directory, online):
        self.directory, self.online = directory, online
        self.next_request = {}

    def get(self, key, url):
        path = self.directory / key
        meta = path.with_suffix(".meta")
        if meta.exists() and path.exists():
            try:
                raw, receipt = path.read_bytes(), load_json(meta)
            except ValueError:
                raw, receipt = b"", {}
            if receipt.get("url") == url and digest(raw) == receipt.get("sha256"):
                return raw, receipt
        if not self.online:
            raise FileNotFoundError(key)
        host = urlsplit(url).hostname
        path.parent.mkdir(parents=True, exist_ok=True)
        for attempt in range(3):
            delay = self.next_request.get(host, 0) - time.monotonic()
            if delay > 2:
                raise ValueError("Provider cooling down")
            time.sleep(max(0, delay))
            result = subprocess.run(["curl", "--disable", "--proto", "=https", "--max-time", "18",
                                     "--max-filesize", "10000000", "--silent", "--show-error",
                                     "--write-out", "%{http_code}", "--", url], capture_output=True)
            raw, status = result.stdout[:-3], result.stdout[-3:]
            self.next_request[host] = time.monotonic() + .7
            if not result.returncode and status == b"200" and raw:
                receipt = dict(url=url, sha256=digest(raw), utc=datetime.now(timezone.utc).isoformat())
                path.write_bytes(raw)
                save(meta, receipt)
                return raw, receipt
            if status in (b"403", b"404", b"429"):
                if status == b"429":
                    self.next_request[host] = time.monotonic() + 60
                break
            time.sleep(2 ** attempt)
        raise ValueError(f"HTTP {status!r}, curl {result.returncode}")


def inventory(state, guide, dispositions):
    """Account for all IDs from the larger availability audit, including unclassified leads."""
    available = state / "cache" / "report.json"
    report = load_json(available) if available.is_file() else {}
    equipment = report.get("equipment", {}).get("items", {})
    for key, row in equipment.items():
        dispositions.setdefault("item/" + key, "equipment-" + row["acquisition"])
    for number in report.get("new_item_ids", []):
        dispositions.setdefault(f"item/{number}", "review")
    for number in guide:
        dispositions.setdefault("item/" + number, "guide-catalog")
    return {"items": sum(k.startswith("item/") for k in dispositions),
            "availability_build": report.get("build"),
            "provider_status": dict(Counter(row.get("status", "unknown") for row in report.get("providers", {}).values())),
            "acquisition": report.get("equipment", {}).get("after", {})}


def guide_leads(state):
    """Recover entity references independently of the seven general listings."""
    pages = state / "cache/endgame-guides"
    index = pages / "fetch.json"
    found = set()
    raid_links = state / "raid-guide-links.json"
    if raid_links.is_file():
        for key in load_json(raid_links):
            if isinstance(key, str) and re.fullmatch(r"(?:item|npc|spell|quest|object)/[1-9][0-9]{0,8}", key):
                found.add(key)
    if index.exists():
        for receipt in load_json(index)["publishers"].get("Wowhead", {}).values():
            sha = receipt.get("source_content_digest", "")
            if not re.fullmatch("[a-f0-9]{64}", sha):
                continue
            path = pages / "wowhead/responses" / sha
            if path.is_file() and path.stat().st_size <= 10000000:
                raw = path.read_bytes()
                if digest(raw) == sha:
                    found.update(relationships(raw.decode("utf8", "replace")))
    return sorted(found)


def acquisition_queue(root, state, pending, quarantine):
    """Use some existing discovery capacity for unobserved base-item tooltips in all catalogs."""
    data = root / "data/canonical/forever"

    def read(name):
        path = data / (name + ".json")
        return load_json(path) if path.is_file() else {}

    wanted = {}
    def add(key):
        number = str(key).split(":", 1)[0]
        if re.fullmatch("[1-9][0-9]{0,8}", number) and number not in quarantine:
            wanted.setdefault(number, None)

    # No inference from equip requirements to a grant. Mail is not a
    # valid substitute for the five uncovered Protection slots at 40.
    for row in read("guide_equipment").get("items", []):
        if (len(row) >= 5 and row[2] in {"Shoulder", "Feet", "Hands", "Legs", "Waist", "Wrist"}
                and type(row[3]) is int and 0 < row[3] <= 40 and row[4] == "Plate"):
            add(row[0])
    enhancements = read("enhancements")
    for key in enhancements.get("materials", {}):
        add(key)
    for key, item in enhancements.get("consumables", {}).items():
        add(key)
        for recipe in item.get("recipes", []):
            for formula in recipe.get("formula_items", []):
                add(formula)
    for enchant in enhancements.get("enchants", {}).values():
        for formula in enchant.get("formula_items", []):
            add(formula)
    for key in read("raid_guides").get("items", {}):
        add(key)
    for key in read("raid_progression").get("tokens", {}):
        add(key)
    pre = root / "data/raw/forever-guides/recommendations.json"
    if pre.is_file():
        for page in load_json(pre)["sources"]:
            for claim in page.get("claims", []):
                add(claim.get("item"))
    for item in read("leveling_items").get("items", []):
        add(item.get("id"))
    for item in read("leveling_candidate_audit").get("candidate_reviews", []):
        if item["status"].startswith(("pending_", "missing_")):
            add(item["item_id"])
    # Manifest snapshots already have a dedicated refresh/retry path.
    # Do not add a parallel request for the same canonical item.
    from tools.scrape_wowhead import snapshot_name
    raw = root / "data/raw/wowhead/forever"
    manifest = read("scrape_manifest")
    registered = {row.get("url") for row in manifest.get("sources", [])}
    registered.update(manifest.get("item_seeds", []))
    fresh = []
    for number in wanted:
        key = "item/" + number
        url = "https://www.wowhead.com/forever/item=" + number
        if (pending.get(key) or (state / "observations/item" / number / "latest.json").is_file()
                or url in registered and (raw / snapshot_name(url)).is_file()):
            continue
        pending.setdefault(key, "")
        fresh.append(key)
    return fresh


def collect(root, state, day, online, targets=(), budget=350):
    folder = state / "captures" / day
    # Keep older captures immutable when a client patch lands mid-day.
    pin = root / "docs/internal/forever-api-builds.json"
    if pin.exists():
        build = load_json(pin)["live"]["build"]
        if not re.fullmatch(r"[0-9]+(?:[.][0-9]+){3}", build):
            raise ValueError("Malformed client pin")
        if online or (folder / build).exists() or not (folder / "builds").exists():
            folder /= build
    cache = Capture(folder, online)
    prior = root / CATALOG
    baseline = load_json(prior) if prior.exists() else {}
    items = baseline.get("items", {})
    guide = {str(row[0]): row[1] for row in load_json(root / "data/canonical/forever/guide_equipment.json")["items"]}
    leads = state / "leads.json"
    sources = load_json(leads) if leads.exists() else {"routes": {}, "gaps": []}
    queue = state / "queue.json"
    pending = load_json(queue) if queue.exists() else {}
    report = {"errors": {}, "sources": {}, "changes": {}, "dispositions": {}}
    seeds = set(items)
    progression_path = root / "data/canonical/forever/raid_progression.json"
    excluded = set(load_json(progression_path)["quarantine"]) if progression_path.exists() else set()
    claims_path = root / "data/canonical/forever/raid_guides.json"
    if claims_path.exists():
        from tools.forever_acquisition import encounter_conflicts
        excluded.update(encounter_conflicts(load_json(claims_path)))
    for bootstrap in (state / "bootstrap").glob("raid-ids-*.json"):
        seeds.update(str(i) for i in load_json(bootstrap)["item_ids"] if type(i) is int and 0 < i < 10**9)
    cursors = state / "pages.json"
    offsets = load_json(cursors) if cursors.is_file() else {}
    if not targets:
        registered = load_json(root / "data/canonical/forever/scrape_manifest.json")["discovery_sources"]
        if registered != {**PAGES, "entity_tooltip": TOOLTIP}:
            raise ValueError("Discovery sources require an exact policy match")
        for label, url in PAGES.items():
            try:
                if url.startswith("https://www.wowhead.com/forever/"):
                    for links, proof, page in follow_pages(cache, label, url, start=offsets.get(label, 1)):
                        for key in links:
                            pending.setdefault(key, "")
                        save(queue, pending)
                        report["sources"][label] = proof[-1]
                        offsets[label] = page + 1
                        save(cursors, offsets)
                    continue
                raw, receipt = cache.get(label, url)
                if label == "builds":
                    report["wowf_build"] = json.loads(raw)["wowf"][0]["version"]
                elif label == "raid":
                    routes, gaps = tracker(raw)
                    sources = dict(tier=sources.get("tier", {}), routes={**sources["routes"], **routes}, gaps=gaps, evidence=receipt)
                    save(leads, sources)
                elif label == "tier":
                    tokens = {node["data-id"]: safe_name(node["data-name"]) for node in
                              BeautifulSoup(raw, "html.parser").select("td.tt-col[data-id][data-name]")
                              if re.fullmatch("[1-9][0-9]{0,8}", node["data-id"])}
                    if not tokens:
                        raise ValueError("Missing tier identities")
                    sources["tier"] = tokens
                    save(leads, sources)
                else:
                    for key in relationships(raw.decode("utf8", "replace")):
                        pending.setdefault(key, "")
                report["sources"][label] = receipt
            except (OSError, ValueError, KeyError, AttributeError, IndexError, TypeError) as exc:
                report["errors"][label] = str(exc)[:180]
        try:
            links = guide_leads(state)
        except (OSError, ValueError, KeyError, TypeError, AttributeError) as exc:
            report["errors"]["guide_links"] = str(exc)[:180]
            links = []
        report["guide_links"] = dict(Counter(k.split("/")[0] for k in links))
        for key in links:
            pending.setdefault(key, "")
    seeds.update(sources["routes"])
    seeds.update(sources.get("tier", {}))
    report["tokens_without_route"] = sorted(set(sources.get("tier", {})) - set(sources["routes"]))
    for number in seeds:
        if number.isdigit():
            pending.setdefault("item/" + number, "")
    available = state / "cache" / "report.json"
    if available.is_file() and not targets:
        for number in load_json(available).get("new_item_ids", []):
            if type(number) is int and 0 < number < 10**9:
                pending.setdefault(f"item/{number}", "")
    missing = [] if targets else acquisition_queue(root, state, pending, excluded)
    report["unobserved_acquisitions"] = len(missing)
    for number in targets:
        pending["item/" + str(number)] = ""
    save(queue, pending)
    # Newly enqueued entities and the oldest attempted ones each retain a share.
    fresh = sorted(k for k, last in pending.items() if not last)
    retry = sorted((k for k in pending if pending[k]), key=lambda k: (pending[k], k))
    share = max(1, budget // 8)
    work = fresh[:share] + retry[:share] + fresh[share:] + retry[share:]
    raid = sorted(("item/" + n for n in seeds if n.isdigit()), key=lambda k: (pending[k], k))
    work = (["item/" + str(n) for n in targets] if targets else
            list(dict.fromkeys(raid[:budget * 3 // 4] + work)))
    # Reconcile every available raid observation before spending network budget.
    # Missing introductions take priority over rechecking already shipped rows.
    if not targets:
        cached = [k for k in raid if (folder / k.split("/")[1]).is_file()]
        new = [k for k in raid if k.split("/")[1] not in items]
        work = list(dict.fromkeys(cached + missing[:budget // 8] + new[:budget * 3 // 4] + work))
    seen = set(work)
    for key in work:
        kind, number = key.split("/")
        if kind not in ENTITIES or not re.fullmatch("[1-9][0-9]{0,8}", number):
            raise ValueError("Invalid queued entity")
        name = number if kind == "item" else key.replace("/", "-")
        if not online and not (folder / name).exists() and not targets:
            continue
        if online and budget <= 0:
            cache.online = False
        if not (folder / name).is_file() or not (folder / (name + ".meta")).is_file():
            if budget <= 0:
                continue
            budget -= 1
        try:
            raw, receipt = cache.get(name, TOOLTIP + key)
            observed = observe(key, raw, receipt)
            history = state / "observations" / key
            latest = history / "latest.json"
            old = load_json(latest) if latest.exists() else None
            if old and old.get("detail_digest") != observed.get("detail_digest"):
                report["changes"][key] = [old["evidence"], receipt]
            save(history / (receipt["sha256"] + ".json"), observed)
            save(latest, observed)
            for link in observed["links"]:
                if link not in seen:
                    work.append(link)
                    seen.add(link)
                pending.setdefault(link, "")
            if kind == "item" and number in seeds:
                row, status = reconcile(items.get(number), observed, sources["routes"].get(number, []),
                                        guide.get(number) or sources.get("tier", {}).get(number),
                                        identity=number if number not in excluded else None)
                if row and status not in ("review", "conflicting"):
                    # These are observations, never an independent second vote for
                    # the community tracker or an input to ranking.
                    edges = [k for k in observed["links"] if k.startswith(("quest/", "item-set/", "spell/"))]
                    if edges:
                        row["related"] = edges
                    else:
                        row.pop("related", None)
                    items[number] = row
            else:
                status = "observed"
            report["dispositions"][key] = status
        except (OSError, ValueError, KeyError, TypeError, AttributeError) as exc:
            report["errors"][key] = str(exc)[:180]
            report["dispositions"][key] = "unresolved"
        pending[key] = day
        if len(report["dispositions"]) % 25 == 0:
            save(queue, pending)
    save(queue, pending)
    for key in pending:
        report["dispositions"].setdefault(key, "queued")
    report["known"] = inventory(state, guide, report["dispositions"])
    report["unknown_loot"] = sources["gaps"]
    report["source_counts"] = dict(Counter(url for row in items.values() for route in row["routes"]
                                           for url in route["sources"]))
    report["coverage"] = {field: dict(Counter(route.get(field,"unknown") for row in items.values() for route in row["routes"]))
                          for field in ("phase", "activity", "method", "status")}
    report["counts"] = dict(Counter(report["dispositions"].values()))
    revisions = dict(baseline.get("source_revisions", {}))
    for label, receipt in report["sources"].items():
        if isinstance(receipt, dict) and receipt["sha256"] != revisions.get(label, {}).get("sha256"):
            revisions[label] = receipt
    catalog = {**baseline, "version": 1, "items": items, "source_revisions": revisions}
    from tools.forever_acquisition import archived
    assertions, report["acquisition_replay"] = archived(state, baseline.get("assertions",{}))
    if assertions:
        catalog["assertions"] = assertions
    search_index(catalog)
    return catalog, report
