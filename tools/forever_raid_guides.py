"""Normalize raid guidance independently of Pre-Raid, progression and scores."""
from __future__ import annotations

import argparse
from collections import Counter, defaultdict
from hashlib import sha256
import json
from pathlib import Path
import re
import sqlite3

from bs4 import BeautifulSoup

from tools.forever_guide_sources import CANONICAL, publisher_directory, sources
from tools.forever_icy_browser_receipt import observed_links, read_article
from tools.forever_published_gear import (
    INVENTORY_SLOTS, POSITIONS, RELIC_SLOTS, acquisition_evidence, decode_planner, digest,
    gather_wowhead_items, item_link, item_links, normalize_slot, slot_positions, text,
    wowhead_markup, wowhead_outfits,
)
from tools.project import ROOT, load_json

SNAPSHOT = CANONICAL / "raid_guides.json"
TIER = "raid-1"
PRE = re.compile(r"\bpre[ -]?(?:raid|bis)\b", re.I)
RAID = re.compile(r"\b(?:phase\s*1|tier\s*1|raid (?:bis|best)|full raid)\b", re.I)
RAIDS = re.compile(r"hyjal summit|barrow deeps|onyxia['’]s lair", re.I)
SLOTS = set(POSITIONS.values()) | {"Two Hand", "Idol", "Libram", "Totem"}
IGNORED_TABS = {"Gear", "Enchants", ""}


def resolve_phase(page, section, tabs):
    scopes = [page, section, *tabs]
    if any(re.search(r"\b(?:phase|tier)\s*(?!1\b)\d+", part, re.I) for part in scopes):
        return None
    for part in reversed(scopes):
        if PRE.search(part):
            return "PR"
        if RAID.search(part):
            return TIER
    return None


def table_tabs(markup):
    """Associate nested tabs with every table, including non-gear tables."""
    stack, result = [], []
    for close, tag, args in re.findall(r"\[(/?)(tabs|tab|table)\b([^\]]*)\]", markup, re.I):
        if tag == "tabs":
            if close:
                if stack:
                    stack.pop()
            else:
                stack.append("")
        elif tag == "tab" and stack:
            title = re.search(r"""\bname=(?:"([^"]*)"|'([^']*)'|([^\s]+))""", args, re.I)
            stack[-1] = next((part for part in title.groups() if part), "") if title and not close else ""
        elif tag == "table" and not close:
            result.append([s for s in stack if s not in IGNORED_TABS])
    return result


def identity(item):
    return item_link(item["item"], item.get("bonuses", []), item.get("suffix"))


def compact(value):
    return {key: data for key, data in value.items() if data is not None and data != "" and data != []}


def record(page, item, slot, positions, *, section, grade, kind, tabs, order, outfit=None,
           route=None, token=None, qualifier=None):
    if not slot or slot not in SLOTS or not positions or item.get("suffix_name") and not item.get("suffix"):
        page["issues"].append([section, item["item"], "unresolved slot or variant"])
        return
    key, link = identity(item)
    conditions = list(tabs)
    if qualifier:
        conditions.append(qualifier)
    if kind == "ranked" and grade.lower() not in ("bis", "great", "good", "option", "optional"):
        conditions.append(grade)
    faction = re.search(r"\b(Alliance|Horde)(?: Only)?\b", " ".join(conditions), re.I)
    claim = compact(dict(item=item["item"], name=item.get("name"), identity=key, link=link,
                         url=item.get("item_url"), phase=TIER, slot=slot, positions=positions,
                         grade=grade, kind=kind, section=section, outfit=outfit, order=order,
                         faction=faction[1].title() if faction else None, route=route, token=token,
                         publisher=page["publisher"], conditions=list(dict.fromkeys(conditions))))
    page["claims"].append(claim)


def route_facts(cell, url):
    if not cell:
        return None
    value = acquisition_evidence(cell, url)
    from tools.forever_acquisition import cell as assertions, WEB
    links = [[a["kind"], a["id"], a["name"]] for a in value["links"]]
    facts = assertions(value["text"], links) if url.startswith(WEB + "guide/") else []
    return compact(dict(links=links, facts=facts,
                        activity=next(iter(RAIDS.findall(value["text"])), None),
                        digest=digest(value["text"]))) if value["text"] else None


def parse_html(page, raw, tokens, slots):
    wow = page["publisher"] == "Wowhead"
    cls = page["profile"].split("/")[0]
    document = raw.decode()
    soup = BeautifulSoup(document, "html.parser")
    article = soup.select_one(".guide-content noscript" if wow else "article.guide-main-content")
    if not article or not re.search(r"WoW:? Forever", text(soup.title), re.I):
        raise ValueError("Missing Forever article")
    tabs, planners, equipment = [], [], {}
    if wow:
        metadata = [json.loads(n.string or n.get_text()) for n in soup.select('script[type="application/ld+json"]')]
        revision = next((m for m in metadata if isinstance(m, dict) and m.get("@type") == "Article"), {})
        page.update(revision=revision["dateModified"], author=revision["author"]["name"])
        markup = wowhead_markup(document)
        tabs = table_tabs(markup)
        planners, _ = wowhead_outfits(markup, page["url"])
        equipment = gather_wowhead_items(document)
        page["body"] = digest(markup)
    else:
        page.update(author=text(soup.select_one(".author-name")),
                    revision=text(soup.select_one(".guide-update-date")).removeprefix("Last Updated:").strip())
        page["body"] = digest([text(article), [a["href"] for a in article.select("a[href]") if not a["href"].startswith("#")]])
    if not page["revision"] or not page["author"]:
        raise ValueError("Missing guide revision")
    headings = [text(h) for h in article.select("h2")]
    context = next((h for h in headings if RAID.search(h) and not PRE.search(h)), "")
    # Balance and Warlock guides use an unnumbered current BiS heading. Require
    # the raid planner AND raid-specific acquisition evidence on the same page.
    if not context and wow and planners and RAIDS.search(text(article)) and any(
            RAID.search(t) or t == "Active BiS" for p in planners for t in p["tabs"]):
        context = "Raid BiS"
    for number, planner in enumerate(planners, 1):
        labels = planner["tabs"]
        phase = resolve_phase(context, "", labels)
        if phase != TIER or any(t in ("More Approachable", "Best for Budgeted Time") for t in labels):
            if phase is None:
                page["issues"].append(["planner", number, "ambiguous phase"])
            continue
        decoded = decode_planner(planner["url"])
        if decoded["class"] != cls.lower():
            raise ValueError("Planner class mismatch")
        title = " · ".join(labels) or context
        page["outfits"].append(dict(name=title, url=planner["url"], number=number))
        for piece in decoded["items"]:
            pos, key = piece["position"], piece["item"]
            if pos not in POSITIONS:
                continue
            actual = INVENTORY_SLOTS.get(equipment.get(key, {}).get("jsonequip", {}).get("slotbak")) or slots.get(key)
            slot = normalize_slot(POSITIONS[pos], cls, actual)
            record(page, dict(piece, name=equipment.get(key, {}).get("name_enus")), slot, [pos],
                   section=context, grade="Outfit", kind="outfit", tabs=labels, order=pos, outfit=number)
            if page["claims"] and page["claims"][-1]["item"] == key:
                for field in ("enchants", "gems"):
                    if piece.get(field):
                        page["claims"][-1][field] = piece[field]
    tables = article.select("table")
    if wow and len(tabs) != len(tables):
        # A broken unscoped trailing table cannot shift an earlier tab.
        if any(tabs) and [i for i, t in enumerate(tabs) if t] != [
                i for i, table in enumerate(tables) if table.tr and text(table.tr).startswith("Slot ")]:
            raise ValueError("Published table and tab positions disagree")
        tabs = (tabs + [[] for _ in tables])[:len(tables)]
    for number, table in enumerate(tables, 1):
        rows = table.find_all("tr")
        if len(rows) < 2:
            continue
        header = [text(cell).casefold() for cell in rows[0].find_all(["td", "th"], recursive=False)]
        if len(header) < 2 or header[0] not in ("rank", "ranking", "slot", "item", "name"):
            continue
        outfit = header[0] == "slot"
        alternative = header[:2] in (["item", "source"], ["name", "source"])
        if not alternative and header[1] not in ("item", "name", "alternative item"):
            continue
        section = text(table.find_previous(["h2", "h3", "h4"]))
        parent = text(table.find_previous("h2"))
        labels = tabs[number-1] if wow else []
        panel = table.find_parent(class_="tab-pane")
        if panel and panel.get("id"):
            labels = [text(soup.find("a", href="#" + panel["id"]))]
        local = resolve_phase(context, parent, [section, *labels])
        if not wow and not local and parent.casefold() == "bis gear" and RAIDS.search(text(table)):
            local = TIER
        if local != TIER:
            if local is None:
                page["issues"].append([section, number, "ambiguous phase"])
            continue
        if outfit and wow and planners:
            # The planner gives exact physical positions. Do not count its
            # corresponding readable table as another outfit or slot grade.
            continue
        if outfit:
            page["outfits"].append(dict(name=" · ".join([section, *labels]), number=number))
        counts = Counter()
        for order, row in enumerate(rows[1:], 1):
            cells = row.find_all(["td", "th"], recursive=False)
            column = 0 if alternative else 1
            if len(cells) <= column:
                continue
            label = text(cells[0])
            if not alternative and (PRE.search(label) or list(item_links(cells[0], page["url"]))):
                continue
            links = list(item_links(cells[column], page["url"]))
            costs = [x["item"] for x in links if str(x["item"]) in tokens]
            items = {identity(x)[0]: x for x in links if x["item"] not in costs}
            if not items:
                if text(cells[column]) not in ("", "None", "-"):
                    page["issues"].append([section, order, "unresolved link"])
                continue
            route = route_facts(cells[column+1], page["url"]) if len(cells) > column+1 else None
            if route and wow and (len(header)<=column+1 or header[column+1] != "source"):
                route = None
            if route and len(items)>1 and len(route.get("facts", [])) > 1:
                route.pop("facts",None)
                route["ambiguous"] = True
            for n, item in enumerate(items.values()):
                key = item["item"]
                actual = INVENTORY_SLOTS.get(equipment.get(key, {}).get("jsonequip", {}).get("slotbak")) or slots.get(key)
                heading = label if outfit else section
                slot = normalize_slot(heading, cls, actual)
                if outfit and not n:
                    counts[slot] += 1
                grade = "Outfit" if outfit else "Alternative" if alternative else label
                kind = "outfit" if outfit else "alternative" if alternative else "ranked"
                details = re.findall(r"\([^()]{1,64}\)", text(cells[column]))
                record(page, item, slot, slot_positions(slot, heading, counts if outfit else None),
                       section=section, grade=grade, kind=kind, tabs=labels, order=order,
                       outfit=number if outfit else None, route=route, token=costs,
                       qualifier=" ".join(details) if details else None)
    if wow:
        page["attributes"] = {str(r["item"]): equipment.get(r["item"], {}).get("jsonequip", {})
                              for r in page["claims"] if r["identity"] == str(r["item"])}
    if wow and not any(r["kind"] == "ranked" for r in page["claims"]):
        raise ValueError("No verified ranked table")


def parse_icy(page, directory, inventory, observations):
    url = page["url"]
    index = inventory[url]
    article = read_article(directory, index, url)
    if article["missing_current_lines"] or article["current_conflicts"]:
        raise ValueError("Incomplete or inconsistent article capture")
    lines = {int(n): line for f in sorted(directory.glob(f"{index:02d}-*.web.txt"))
             for n, line in re.findall(r"^L(\d+): ?(.*)$", f.read_text(), re.M)}
    page["body"] = article["current_article_digest"]
    page["revision"] = next((v.split("Last Updated: ")[1].split(" (")[0] for v in lines.values()
                             if v.startswith("Last Updated: ")), "")
    headers = sorted(k for k, line in lines.items() if line == "### Full Raid Best in Slot")
    if not page["revision"] or not headers:
        raise ValueError("No dated Full Raid section")
    labels = next(([s.strip() for s in line.split("[Input]") if s.strip()] for k, line in sorted(lines.items())
                   if 230 < k < headers[0] and "[Input]" in line), [])
    if len(headers) > 1 and len(labels) != len(headers):
        raise ValueError("Ambiguous build tabs")
    cls = page["profile"].split("/")[0]
    for number, start in enumerate(headers, 1):
        label = labels[number-1] if len(headers) > 1 else "Full Raid Best in Slot"
        if cls == "Druid" and "Feral" in page["profile"] and ("Tank" in label) != page["profile"].endswith("tank"):
            continue
        page["outfits"].append(dict(name=label, number=number))
        counts = Counter()
        for k in range(start + 1, article["article_end"] + 1):
            line = lines[k]
            if line.startswith("#") or "Pre-Raid Affordable Raid" in line:
                break
            match = re.fullmatch(r"【(\d+)†([^†]+)†db\.icy-veins\.com】 ([A-Za-z0-9 ]+)", line)
            if not match:
                continue
            ref, name, heading = match.groups()
            slot = normalize_slot(heading, cls)
            if not slot:
                if heading in ("Quest", "Darkmoon Faire"):
                    continue
                page["issues"].append([label, k, "unknown position"])
                continue
            counts[slot] += 1
            obs = observations[url]
            if ref not in obs["links"]:
                page["issues"].append([label, k, "missing destination"])
                continue
            proof = observed_links(article, obs, {int(ref)})[0]
            target = proof["observed_target"]
            if not (proof["provenance_valid"] and proof["destination_status"] == "resolved" and proof["current_item_id"] and
                    re.fullmatch(r"https://db\.icy-veins\.com/wow-forever/items/\d+", target)):
                page["issues"].append([label, k, "unverified destination"])
                continue
            item = {"item": proof["current_item_id"], "item_url": target, "name": name}
            # Only the immediate source line in the same gear block may
            # corroborate a boss. Enchants and side links are not drops.
            origin = lines.get(k+1) or lines.get(k+2) or ""
            boss = re.match(r"【(\d+)†([^†]+)†db\.icy-veins\.com】 in 【\d+†([^†】]+)】", origin)
            route = None
            if boss and boss[1] in obs["links"] and RAIDS.fullmatch(boss[3]):
                source = observed_links(article, obs, {int(boss[1])})[0]
                npc = re.fullmatch(r"https://db\.icy-veins\.com/wow-forever/npcs/(\d+)", source["observed_target"])
                if source["provenance_valid"] and source["destination_status"] == "resolved" and npc:
                    route = dict(activity=boss[3], links=[["npc", int(npc[1]), boss[2]]])
            record(page, item, slot, slot_positions(slot, heading, counts), section="Full Raid Best in Slot", route=route,
                   grade="Outfit", kind="outfit", tabs=[label], order=k, outfit=number)
    if not page["claims"]:
        raise ValueError("No resolved Full Raid links")



def intake(cache, icy=None, *, root=ROOT, day=None):
    """Keep changes separate from the reviewed snapshot until reconciled."""
    roster = sources(root)
    try:
        fetch = load_json(cache / "fetch.json")["publishers"]
        if not isinstance(fetch, dict):
            fetch = {}
    except (OSError, ValueError, KeyError, TypeError):
        fetch = {}
    tokens = load_json(root / CANONICAL / "raid_progression.json")["tokens"]
    slots = {row[0]: row[2] for row in load_json(root / CANONICAL / "guide_equipment.json")["items"]}
    inventory, observations = {}, {}
    if icy and (icy / "link-observations.json").is_file():
        try:
            observations = load_json(icy / "link-observations.json")["pages"]
            inventory = {row["url"]: row["index"] for row in load_json(icy / "inventory.json")}
            if len(set(inventory.values())) != len(inventory):
                inventory = {}
        except (OSError, ValueError, TypeError, KeyError):
            inventory = {}
    result = {"phase": TIER, "profiles": {}}
    for profile, publishers in roster.items():
        pages = result["profiles"][profile] = {}
        for publisher, url in publishers.items():
            page = dict(profile=profile, publisher=publisher, url=url, claims=[], outfits=[], issues=[])
            try:
                receipt = fetch.get(publisher, {}).get(url, {})
                if publisher == "Icy Veins":
                    if url not in inventory or url not in observations:
                        raise ValueError("Browser capture unavailable")
                    parse_icy(page, icy, inventory, observations)
                else:
                    if day and (receipt.get("cycle") or receipt.get("collected_at", "")[:10]) != day:
                        raise ValueError("No current receipt")
                    if receipt.get("status") not in (200, 304) or receipt.get("response_url") != url or receipt.get("source_url") != url:
                        raise ValueError("Publisher page unavailable")
                    sha = receipt["source_content_digest"]
                    raw = (publisher_directory(cache, publisher) / "responses" / sha).read_bytes()
                    if sha256(raw).hexdigest() != sha:
                        raise ValueError("Response digest mismatch")
                    parse_html(page, raw, tokens, slots)
                if not page["claims"]:
                    page["gap"] = "No verified Raid Tier 1 entries"
            except (OSError, ValueError, KeyError, IndexError, TypeError, AttributeError) as exc:
                page.update(claims=[], outfits=[], unavailable=True, gap="Capture unavailable", issues=[str(exc)])
            page["sections"] = section_manifest(page)
            if "attributes" in page:
                page["sections"]["published item attributes"] = digest(page["attributes"])
            pages[publisher] = page
    return result


# Match source attributes to the client's existing stat reader. No numbers in
# this table are used for scoring. They guard against a partial native read.
ATTRIBUTES = {
    "str": "strength", "agi": "agility", "int": "intellect", "sta": "stamina", "spi": "spirit",
    "armor": "armor", "hitrtng": "hit_rating", "critstrkrtng": "crit_rating", "splpwr": "spell_power",
    "defrtng": "defense", "exprtng": "expertise_rating", "dodgertng": "dodge_rating",
    "splheal": "healing_power", "natres": "nature_resistance", "holsplpwr": "holy_damage",
    "firsplpwr": "fire_damage", "shasplpwr": "shadow_damage", "atkpwr": "attack_power",
    "blockamount": "block_value", "healthrgn": "hp5",
}
METADATA = {"appearances", "displayid", "dura", "itemSquishEraId", "reqlevel", "sellprice", "slotbak"}


def checked_native_stats(record, client, fields):
    if (not client or any(client.get(k) for k in ("set", "effects", "bonus_bindings"))
            or client.get("class") != 4 or client.get("classes") != -1 or client.get("races") != "[-1,-1]"
            or fields.get("reqlevel") != record["level"] or fields.get("slotbak") != client["inventory_type"]
            or fields.keys() - METADATA - ATTRIBUTES.keys()):
        return None
    stats = {ATTRIBUTES[k]: v for k, v in fields.items() if k in ATTRIBUTES}
    if stats and all(isinstance(v, (int, float)) and v > 0 for v in stats.values()):
        return stats
    return None


def project_items(snapshot, capture, *, root=ROOT):
    from tools.forever_gear_effect_index import verify_capture, export_database
    source = load_json(capture / "source.json")
    verify_capture(capture, source)
    pin = load_json(root / CANONICAL / "raid_progression.json")["client"]
    if any(source[k] != v for k, v in pin.items()):
        raise ValueError("Unreviewed build or hotfix")
    database = capture / "export.sqlite"
    index = export_database(database, source, (capture / "export.log").read_text())
    if index["source"]["locked_rows"]:
        raise ValueError("Incomplete export")
    snapshot["client"] = pin
    facts = snapshot["items"] = {}
    claims = [row for pages in snapshot["profiles"].values() for page in pages.values() for row in page["claims"]]
    ids = {r["item"] for r in claims}
    with sqlite3.connect(database.resolve().as_uri() + "?mode=ro", uri=True) as db:
        for key in sorted(ids):
            record = db.execute("SELECT Display_lang,InventoryType,OverallQualityID,ItemSet,RequiredLevel "
                                "FROM ItemSparse WHERE ID=?", (key,)).fetchone()
            if record and record[1] in INVENTORY_SLOTS:
                name, slot, quality, group, level = record
                facts[str(key)] = compact(dict(name=name, slot=INVENTORY_SLOTS[slot], quality=quality,
                                               set_id=group or None, level=level))
    # Require agreement across every linked publisher attribute observation,
    # exact item identity, build and hotfix declarations. Sets always need
    # their own reviewed threshold model before admitting these new items.
    observations = defaultdict(list)
    for pages in snapshot["profiles"].values():
        for key, fields in pages["Wowhead"].pop("attributes", {}).items():
            if key in facts and facts[key]["level"] == 60:
                observations[key].append(checked_native_stats(facts[key], index["items"].get(int(key)), fields))
    for key, checks in observations.items():
        if checks[0] and all(value == checks[0] for value in checks):
            facts[key]["native_check"] = checks[0]
    quarantine = load_json(root / CANONICAL / "raid_progression.json")["quarantine"]
    # Missing export rows can be shown as publisher-only references if
    # linked names and positions agree. Never feed these into scoring or sets.
    references = defaultdict(set)
    for row in claims:
        if row.get("url") and row.get("name"):
            references[str(row["item"])].add((row["name"], row["slot"]))
    for key, names in references.items():
        if key not in facts and key not in quarantine and len(names) == 1:
            name, slot = next(iter(names))
            facts[key] = dict(name=name, slot=slot, reference=True)
    for profile, pages in snapshot["profiles"].items():
        cls = profile.split("/")[0]
        for page in pages.values():
            valid = []
            for row in page["claims"]:
                item = facts.get(str(row["item"]))
                name = row.get("name")
                if str(row["item"]) in quarantine or not item or name and name.casefold().replace("’", "'") != item["name"].casefold().replace("’", "'"):
                    page["issues"].append([row["section"], row["item"], "client identity mismatch"])
                    continue
                actual = item["slot"]
                if actual == "One Hand" and row["slot"] in ("Main Hand", "Off Hand"):
                    actual = row["slot"]
                if actual == "Two Hand" and row["slot"] == "Main Hand":
                    row["slot"] = actual
                if actual == "Relic":
                    actual = RELIC_SLOTS.get(cls)
                    if row["positions"] == [18]:
                        row["slot"] = actual
                if actual != row["slot"]:
                    page["issues"].append([row["section"], row["item"], "client slot mismatch"])
                    continue
                row.pop("name", None)
                valid.append(row)
            page["claims"] = valid
            if not valid:
                page.setdefault("gap", "No matching client identities")
            page["review"] = digest(page)
    snapshot["item_review"] = digest([snapshot["client"], facts])
    return snapshot


def read_snapshot(root=ROOT):
    return load_json(root / SNAPSHOT)


def earlier_routes(evidence, root):
    """Require either an exact current link or a separately rechecked earlier grant."""
    linked = defaultdict(set)
    for pages in evidence["profiles"].values():
        for page in pages.values():
            for row in page["claims"]:
                if row.get("token") or row.get("route",{}).get("ambiguous"):
                    continue
                for kind, entity, _ in row.get("route", {}).get("links", []):
                    linked[row["identity"]].add((kind, entity))
    routes = defaultdict(list)
    catalog = load_json(root / CANONICAL / "guide_routes.json")
    manual = load_json(root / CANONICAL / "guide_source_reviews.json")
    reviews = load_json(root / CANONICAL / "acquisition_reviews.json")
    pin = load_json(root / "docs/internal/forever-api-builds.json")["live"]["build"]
    build = pin.rsplit(".", 1)[-1]
    proof = load_json(root / f"data/raw/client/forever/runtime-compatibility-{build}.json")
    export = proof["inputs"]["client_export"]
    if (reviews["build"] != pin or export["build"] != pin or reviews["highest_push"] != export["highest_push"]):
        raise ValueError("Recheck prior acquisitions against the live build and hotfixes")
    remaining = {(key, grant["type"], grant["id"], grant["url"])
                 for key, item in reviews["items"].items() for grant in item["grants"]}
    from tools.forever_acquisition import matches_source
    facts = defaultdict(list)
    for pages in evidence["profiles"].values():
        for row in pages["Wowhead"]["claims"]:
            if not row.get("token"):
                facts[row["identity"]].extend(row.get("route", {}).get("facts", []))
    extra = []
    for filename in ("items.json", "leveling_items.json"):
        for item in load_json(root / CANONICAL / filename)["items"]:
            key = str(item["id"])
            client = evidence["items"].get(key)
            if not client or client.get("reference") or client["name"] != item["name"]:
                continue
            for source in item["sources"]:
                if source.get("type") in ("drop","quest","vendor","crafted"):
                    extra.append(dict(items=[key], source=source))
    for group in [*catalog["routes"], *manual["routes"], *extra]:
        source = group["source"]
        if source.get("confidence") != "reviewed" or source.get("available_from_phase") != "PR":
            continue
        method = source["type"]
        kind = {"drop": "npc", "quest": "quest", "vendor": "npc", "crafted": "spell"}.get(method)
        entity = source.get({"crafted": "spell_id", "quest": "quest_id"}.get(method, "entity_id"))
        for key in map(str, group.get("items", group.get("item_ids", []))):
            source = group["source"]
            grant = key, method, entity, group.get("corroboration_url")
            if "item_ids" in group:
                if grant not in remaining:
                    continue
                remaining.remove(grant)
                reviewed = reviews["items"][key]
                client = evidence["items"].get(key)
                if client and (client.get("reference") or client["name"] != reviewed["name"]
                               or (client.get("set_id") or 0) != reviewed["set_id"]):
                    raise ValueError(f"Earlier grant has conflicting identity for {key}")
                source = dict(source, corroboration_url=grant[3], reviewed_at=reviews["reviewed_at"],
                              reviewed_build=pin)
            elif (not entity or (kind, entity) not in linked.get(key, ()) and not any(
                    matches_source(f,source) for f in facts[key])):
                continue
            def branch(s):
                return {field:s.get(field) for field in ("type","entity_id","quest_id","spell_id","entity_name",
                    "zone","side","eligibility","requirements","costs","price_copper","reward_type","location_note")}
            if any(branch(path["source"]["primary_source"]) == branch(source) for path in routes[key]):
                continue
            routes[key].append(dict(verified=True, new=False, method=source.get("content_type") == "dungeon"
                                    and "dungeon" or method, activity=source.get("zone") or method.title(),
                                    encounter=source.get("entity_name") or source.get("recipe_name"),
                                    requirement=source.get("location_note"),
                                    source={"primary_source": source}))
    if remaining:
        raise ValueError(f"Earlier grant no longer matches its review: {sorted(remaining)}")
    return dict(routes)


def reviewed_acquisitions(guides, root=ROOT):
    """Keep source-only records out of publisher ranks, set credit and numerical inputs."""
    reviews = load_json(root / CANONICAL / "acquisition_reviews.json")
    stats = {str(item["id"]): item for item in load_json(root / CANONICAL / "comparison_item_stats.json")["items"]}
    results = {}
    for key, review in reviews["items"].items():
        item = stats[key]
        if review["name"] != item["name"] or bool(review.get("held")) == bool(review["grants"]):
            raise ValueError(f"Invalid grant disposition for {key}")
        row = dict(name=item["name"], slot=item["slot"], quality=item["quality"], set_id=review["set_id"])
        if review.get("held"):
            row["held"] = review["held"]
        results[key] = row
    for quest, turn_in in reviews["turn_ins"].items():
        rewards = turn_in["rewards"]
        if len(rewards) != len(set(rewards)) or not rewards or not turn_in["consumes"]:
            raise ValueError(f"Incomplete turn-in {quest}")
        for key in map(str, rewards):
            paths = guides["routes"].get(key, [])
            matches = [path["source"]["primary_source"] for path in paths
                       if path["source"]["primary_source"].get("quest_id") == int(quest)]
            if len(matches) != 1 or matches[0].get("reward_type") != "guaranteed" or (
                    matches[0].get("corroboration_url") != turn_in["url"]):
                raise ValueError(f"Invalid turn-in for {key}")
            results[key]["turn_in"] = dict(quest=int(quest), npc=turn_in["npc"], zone=turn_in["zone"],
                x=turn_in["x"], y=turn_in["y"], consumes=[stats[str(i)]["name"] for i in turn_in["consumes"]],
                rewards=[stats[str(i)]["name"] for i in rewards])
    return results


# Unmatched build, race, set, target or biome requirements remain visible
# references. Only unconditional labels and supported purpose choices may rank.
ORDINARY_GRADE = re.compile(
    r"(?:bis|great|good|optional?|option|okay|near bis|alternative bis|good alternative|"
    r"amazing|bare minimum|bis raid bis|(?:bis|great) *(?:defensive|offensive)|"
    r"(?:defensive|offensive) *(?:bis|great)|raid best in slot|raid bis \w+|"
    r"(?:alliance|horde)(?: only)?)", re.I)


# The labels are publisher tabs, not synonyms for talent builds. Never
# interpret an arbitrary grade, creature modifier or enchant as a build.
RANKING_TABS = {
    ("Wowhead", "Paladin/Retribution"): ("Unsealed Wrath", "Shockadin"),
    ("Wowhead", "Hunter/Survival"): ("Full Melee", "Melee Weaving"),
    **{("Wowhead", f"Mage/{spec}"): ("General DPS", "Target or Zone specific DPS")
       for spec in ("Arcane", "Fire", "Frost")},
}


def ranking_tab(profile, publisher, claim):
    if claim["kind"] != "ranked":
        return None
    tabs = RANKING_TABS.get((publisher, profile), ())
    matched = [label for label in claim.get("conditions", []) if label in tabs]
    if len(matched) > 1:
        raise ValueError("Conflicting build tabs on one ranking")
    return matched[0] if matched else None


def compile_guides(evidence, root=ROOT):
    roster = sources(root)
    review = load_json(root / CANONICAL / "raid_progression.json")
    if (evidence["phase"] != TIER or evidence["client"] != review["client"]
            or evidence["profiles"].keys() != roster.keys()
            or evidence.get("item_review") != digest([evidence["client"], evidence["items"]])):
        raise ValueError("Stale raid evidence")
    result = {"profiles": {}, "items": {}, "routes": earlier_routes(evidence, root),
              "build": review["client"]["build"].rsplit(".", 1)[-1], "native": {}}
    # A positive recheck of existing exact rows can extend the native
    # equality test. Only a complete export can introduce new raid facts.
    from tools.forever_compatibility import scoped_targets
    for target in scoped_targets(load_json(root / CANONICAL / "runtime_compatibility.json")):
        check = target.get("inputs", {}).get("raid_native_recheck")
        if check:
            native = {key: row for key, row in evidence["items"].items() if row.get("native_check")}
            if (check["review"] != digest([review["client"], native])
                    or check["count"] != len(native)
                    or check["export_revision"] != target["inputs"]["client_export"]["export_revision"]):
                raise ValueError("Recheck exact native raid comparisons")
            result.setdefault("nativeBuilds", {})[target["client_build"].rsplit(".", 1)[-1]] = True
    for profile, pages in evidence["profiles"].items():
        if pages.keys() != roster[profile].keys():
            raise ValueError("Missing publisher disposition")
        by_publisher = result["profiles"][profile] = {}
        for publisher, page in pages.items():
            if (page["profile"] != profile or page["publisher"] != publisher or page["url"] != roster[profile][publisher]
                    or digest({k: v for k, v in page.items() if k != "review"}) != page["review"] or not (page["claims"] or page.get("gap"))):
                raise ValueError("Unreviewed publisher, condition or claim")
            coverage = {slot: "missing" for slot in SLOTS}
            output = dict(url=page["url"], revision=page.get("revision"), gap=page.get("gap"), claims=[],
                          outfits=[], coverage=coverage, gaps=len(page["issues"]),
                          hasRanks=any(c["kind"] == "ranked" for c in page["claims"]))
            alternatives = set()
            for outfit in page["outfits"]:
                pieces = [c for c in page["claims"] if c.get("outfit") == outfit["number"]]
                positions = Counter(p for c in pieces for p in c["positions"])
                missing = set(POSITIONS) - positions.keys()
                if any(c["slot"] == "Two Hand" for c in pieces):
                    missing.discard(17)
                alternatives.update((outfit["number"], p) for p, count in positions.items() if count > 1)
                output["outfits"].append(dict(outfit, partial=bool(missing), missing=sorted(missing)))
            by_publisher[publisher] = output
            for idx, claim in enumerate(page["claims"], 1):
                key = str(claim["item"])
                if (claim["publisher"] != publisher or claim["phase"] != TIER or not claim["positions"]
                        or claim["order"] <= 0 or key in review["tokens"] or key in review["quarantine"]
                        or claim["identity"].split(":")[0] != key):
                    raise ValueError(f"Invalid raid identity or phase {claim}")
                item = evidence["items"][key]
                if item.get("native_check") and not item.get("set_id") and not item.get("reference") and claim["identity"] == key:
                    result["native"][key] = item["native_check"]
                slot = claim["slot"]
                if coverage.get(slot) != "ranked":
                    coverage[slot] = claim["kind"]
                route = claim.get("route", {})
                reported = [v[2] for v in route.get("links", []) if v[0] in ("quest", "npc", "spell", "zone") and v[2]]
                if route.get("activity"):
                    reported.append(route["activity"])
                row = {k: v for k, v in claim.items() if k not in ("route", "url", "section", "publisher", "phase")}
                row.update(id=idx)
                if (claim.get("outfit"), claim["positions"][0]) in alternatives:
                    row["choice"] = True
                tab = ranking_tab(profile, publisher, claim)
                if tab:
                    row["build"] = tab
                    # The first tab is the publisher's opening section. Keep
                    # this order independent of each item's place in the list.
                    builds = output.setdefault("builds", [])
                    if tab not in builds:
                        builds.append(tab)
                if claim["kind"] == "ranked" and any(v != tab and not ORDINARY_GRADE.fullmatch(v)
                                                     for v in claim.get("conditions", [])):
                    row["conditional"] = True
                if reported:
                    row["reported"] = " · ".join(dict.fromkeys(reported))[:160]
                output["claims"].append(row)
                result["items"][claim["identity"]] = [item["name"], slot, item.get("quality", 0), claim["link"], bool(item.get("reference"))]
    return result



def section_manifest(page):
    sections = defaultdict(list)
    for row in page["claims"]:
        key = (row["section"], row["kind"], row["slot"], str(row.get("outfit", "")))
        sections["/".join(key)].append(row)
    return {key: digest(rows) for key, rows in sorted(sections.items())}


def compare_sections(baseline, incoming):
    """A changed or absent section is a review item, never an implicit deletion."""
    report = {"pages": [], "changed": [], "unavailable": [], "links": []}
    links = set()
    for profile, pages in baseline["profiles"].items():
        for publisher, verified in pages.items():
            page = incoming["profiles"].get(profile, {}).get(publisher)
            key = [publisher, profile, TIER]
            if not page or page.get("unavailable"):
                report["unavailable"].append(key)
                report["pages"].append(dict(key=key, status="unavailable", retained=verified["sections"]))
                continue
            old, new = verified["sections"], page["sections"]
            changed = sorted(k for k in set(old) | set(new) if old.get(k) != new.get(k))
            if verified.get("outfits") != page.get("outfits"):
                changed.append("outfits")
            review = changed or verified.get("revision") != page.get("revision") or verified.get("body") != page.get("body")
            if review:
                report["changed"].append(dict(key=key, sections=changed, revision=page["revision"]))
            report["pages"].append(dict(key=key, status="review" if review else "gap" if page.get("gap") else "checked",
                                        retained={k: old[k] for k in changed if k in old}, current=new,
                                        issues=page["issues"]))
            for claim in page["claims"]:
                links.add("item/" + str(claim["item"]))
                for token in claim.get("token", []):
                    links.add("item/" + str(token))
                for kind, entity, _ in claim.get("route", {}).get("links", []):
                    if kind in ("npc", "item", "spell", "quest", "object"):
                        links.add(f"{kind}/{entity}")
    report["links"] = sorted(links)
    return report


def audit_cycle(root, state, run, day, full, *, browser=None):
    """Use the same daily receipts. Browser capture may finish after HTTP."""
    baseline = read_snapshot(root)
    browser = browser or run / "icy"
    if not (browser / "link-observations.json").exists():
        candidates = sorted((state / "runs" / day).glob("*/*/*/icy/link-observations.json"),
                            key=lambda p: p.stat().st_mtime)
        if candidates:
            browser = candidates[-1].parent
    incoming = intake(state / "cache/endgame-guides", browser, root=root, day=day)
    report = compare_sections(baseline, incoming)
    report.update(day=day, full=full)
    if full:
        compiled = compile_guides(baseline, root)
        report["coverage"] = {profile: {pub: page["coverage"] for pub, page in pages.items()}
                              for profile, pages in compiled["profiles"].items()}
    from tools.forever_discovery import save
    save(run / "raid-candidate.json", incoming)
    queue = state / "raid-guide-links.json"
    if queue.is_file() and report["unavailable"]:
        report["links"] = sorted(set(load_json(queue)) | set(report["links"]))
    save(queue, report["links"])
    return report


def corroborate_drops(evidence, catalog, tier, records):
    """Annotate existing matched encounters. Independent source assertions are compiled separately."""
    claims = defaultdict(lambda: defaultdict(set))
    for pages in evidence["profiles"].values():
        for publisher, page in pages.items():
            for row in page["claims"]:
                key = row["identity"]
                route = row.get("route", {})
                if row.get("token") or not route.get("activity"):
                    continue
                for kind, entity, name in route.get("links", []):
                    if kind == "npc":
                        claims[key][(entity, name, route["activity"])].add(publisher)
    costs = {row["identity"] for pages in evidence["profiles"].values() for page in pages.values()
             for row in page["claims"] if row.get("token")}
    for key, reports in claims.items():
        item = evidence["items"].get(key)
        catalog_item = catalog["items"].get(key)
        if (not item or item.get("reference") or item.get("set_id") or len(reports) != 1
                or not catalog_item or catalog_item["name"] != item["name"] or key in tier["tokens"]
                or key in tier["quarantine"] or key not in records):
            continue
        (_, boss, raid), publishers = next(iter(reports.items()))
        if key in costs or "Wowhead" not in publishers:
            continue
        if not any(f.get("method") in ("npc", "drop") and f.get("name") == boss and f.get("zone") == raid
                   for pages in evidence["profiles"].values() for row in pages["Wowhead"]["claims"]
                   if row["identity"] == key for f in row.get("route",{}).get("facts",[])):
            continue
        for route in tier["routes"].get(key, []):
            if route.get("method") == "drop" and route.get("encounter") == boss and route.get("activity") == raid and route["new"]:
                route.update(verified=True, requirement="Encounter access unconfirmed")
                record = records[key]
                record[3] = False
                if len(record) == 4:
                    record.append("item:" + key)
                if len(record) == 5:
                    record.append(raid + " · " + boss)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", type=Path, required=True)
    parser.add_argument("--icy", type=Path, required=True)
    parser.add_argument("--capture", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    incoming = intake(args.cache, args.icy)
    if not args.capture:
        from tools.forever_discovery import save
        save(args.output, compare_sections(read_snapshot(), incoming))
        return
    snapshot = project_items(incoming, args.capture)
    payload = compile_guides(snapshot)
    body = json.dumps(snapshot, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
    args.output.write_text(body.replace('},{"', '},\n{"') + "\n")
    print(len(payload["items"]), "exact items,", len(payload["routes"]), "earlier grants")
    for profile, pages in snapshot["profiles"].items():
        print(profile, *[(pub, len(p["claims"]), len(p["issues"]), p.get("gap", ""), p["issues"][:1] if p.get("unavailable") else "")
                         for pub, p in pages.items()])


if __name__ == "__main__":
    main()
