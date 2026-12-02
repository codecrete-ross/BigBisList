"""Normalize exact gear claims from Forever publishers and compile the BiS List."""
from __future__ import annotations

import argparse
from collections import Counter, defaultdict, deque
from hashlib import sha256
import json
from pathlib import Path
import re
from urllib.parse import parse_qs, urljoin, urlsplit

from bs4 import BeautifulSoup

from tools.forever_guide_sources import CANONICAL, PUBLISHED_GUIDE, PUBLISHERS, REVIEW, SNAPSHOT, publisher_directory, sources
from tools.forever_refresh_http import RefreshHTTP, Unavailable, write_json
from tools.project import ROOT, load_json


ITEM_LINK = re.compile(r"(?:/item[=/]|/items/)(\d+)(?=\D|$)")
ACQUISITION_LINK = re.compile(r"/forever/(npc|quest|spell|item|zone|object|currency)=(\d+)(?:/|$)")
POSITIONS = {
    1: "Head", 2: "Neck", 3: "Shoulder", 5: "Chest", 6: "Waist", 7: "Legs",
    8: "Feet", 9: "Wrist", 10: "Hands", 11: "Ring", 12: "Ring", 13: "Trinket",
    14: "Trinket", 15: "Back", 16: "Main Hand", 17: "Off Hand", 18: "Ranged",
}
INVENTORY_SLOTS = dict(zip(
    (1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 20, 21, 22, 23, 26, 28),
    ("Head", "Neck", "Shoulder", "Chest", "Waist", "Legs", "Feet", "Wrist", "Hands",
     "Ring", "Trinket", "One Hand", "Off Hand", "Ranged", "Back", "Two Hand",
     "Chest", "Main Hand", "Off Hand", "Off Hand", "Ranged", "Relic"),
))
RELIC_SLOTS = {"Druid": "Idol", "Paladin": "Libram", "Shaman": "Totem"}
SLOT_WORDS = (
    ("Ranged", r"\branged\b|\bwands?\b"),
    ("Two Hand", r"\btwo.hand|\b2h\b|\bstaff\b|\bstaves\b"),
    ("Off Hand", r"\boff.hand|\boffhand|\boh\b|\bshields?\b"),
    ("Main Hand", r"\bone.hand|\bmain.hand|\bmainhand|\b1h\b"),
    ("Head", r"\bhead\b|\bhelms?\b|\bhelmets?\b"),
    ("Neck", r"\bneck\b|\bnecklaces?\b"),
    ("Shoulder", r"\bshoulders?\b"),
    ("Back", r"\bback\b|\bcloaks?\b"),
    ("Chest", r"\bchest"),
    ("Wrist", r"\bwrists?\b|\bbracers?\b"),
    ("Hands", r"\bhands?\b|\bgloves?\b"),
    ("Waist", r"\bwaist\b|\bbelts?\b"),
    ("Legs", r"\blegs?\b|\blegplates?\b"),
    ("Feet", r"\bfeet\b|\bboots?\b"),
    ("Ring", r"\brings?\b|\bfingers?\b"),
    ("Trinket", r"\btrinkets?\b"),
    ("Relic", r"\bidols?\b|\brelics?\b|\btotems?\b|\blibrams?\b"),
    ("Ammo", r"\bammo\b|\bammunition\b"),
    ("Quiver", r"\bquivers?\b|\bammo pouch"),
    ("Weapon", r"\bweapons?\b"),
)
RANK_GROUP = (
    ("ranked", r"near\s+bis|alternative\s+bis"),
    ("bis", r"\bbis|\bbest"),
    ("ranked", r"great|good"),
    ("situational", r"situational|heavy aoe"),
)
GUIDE_RANK = re.compile(r"alternative\s+bis|near\s+bis|\bbis|\bgreat|\bgood|\boption(?:al)?|\balternative", re.I)
GUIDE_GRADES = {
    "bis": ("BiS", "bis"), "near bis": ("Near BiS", "near"), "alternative bis": ("Alternative BiS", "near"),
    "great": ("Great", "great"), "good": ("Good", "good"), "option": ("Option", "option"),
    "optional": ("Optional", "option"), "alternative": ("Alternative", "option"),
}
PLANNER_ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
PLANNER_EXTRAS = {0: "Quiver", 4: "Shirt", 19: "Tabard", 24: "Ammo"}
PROFESSION = re.compile(r"\b(Blacksmithing|Leatherworking|Tailoring|Engineering|Enchanting|Alchemy|Jewelcrafting)\b", re.I)
RECIPE_ITEM = re.compile(r"^(Plans|Pattern|Recipe|Design|Schematic|Formula):", re.I)


def text(node) -> str:
    return " ".join(node.get_text(" ", strip=True).split()) if node else ""


def acquisition_evidence(cell, url: str) -> dict:
    links = {}
    for anchor in cell.find_all("a", href=True):
        target = urljoin(url, anchor["href"])
        parsed = urlsplit(target)
        match = ACQUISITION_LINK.match(parsed.path)
        if match and parsed.hostname in {"www.wowhead.com", "wowhead.com"}:
            kind, entity_id = match[1], int(match[2])
            links.setdefault((kind, entity_id), {"kind": kind, "id": entity_id, "name": text(anchor), "url": target})
    return {"text": text(cell), "links": list(links.values())}


def digest(value: object) -> str:
    return sha256(json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()).hexdigest()


def scoring_priority_input(html: bytes) -> dict:
    page = BeautifulSoup(html, "html.parser")
    article = page.select_one(".guide-content noscript")
    if not article or "WoW: Forever" not in text(page.title):
        raise ValueError("Expected an authored Forever stat guide")
    metadata = [json.loads(node.string or node.get_text()) for node in page.select('script[type="application/ld+json"]')]
    revision = next((row for row in metadata if isinstance(row, dict) and row.get("@type") == "Article"), None)
    heading = next((node for node in article.find_all("h2") if "Stat Priority" in text(node)), None)
    if revision is None or heading is None:
        raise ValueError("The authored stat priority section or revision is missing")
    section = [text(heading)]
    for node in heading.next_siblings:
        if getattr(node, "name", None) == "h2":
            break
        if getattr(node, "name", None):
            section.append(text(node))
        elif node.strip():
            section.append(" ".join(node.split()))
    if len(section) < 2:
        raise ValueError("The authored stat priority section is empty")
    return {"author": revision["author"]["name"], "revision": revision["dateModified"], "digest": digest(section)}


def verify_scoring_sources(root: Path, directory: Path, *, online: bool) -> list[dict]:
    path = root / CANONICAL / "published_build_scoring.json"
    if not path.is_file():
        return []
    source = RefreshHTTP(directory, online=online, user_agent="Mozilla/5.0")
    reports = []
    for name, review in load_json(path)["profiles"].items():
        url = review["priority_evidence"]
        result = {"profile": name, "url": url}
        try:
            html, receipt = source.get(url)
            actual = scoring_priority_input(html)
            result.update(actual, status=receipt.get("status"))
            if (actual["author"], actual["revision"], actual["digest"]) != (
                    review["author"], review["priority_revision"], review["priority_digest"]):
                result["error"] = "The published stat weights need review for this article revision"
        except (Unavailable, OSError, ValueError, KeyError) as exc:
            result["error"] = str(exc)
        reports.append(result)
    return reports


def icy_article_text_digest(lines: dict[int, str]) -> str:
    return digest(sorted((number, re.sub(r" \(\d+[mhdw] ago\)$", "", line)
                          if line.startswith("Last Updated:") else line) for number, line in lines.items()))


def icy_article_matches(source: dict, page: dict) -> bool:
    text_digest = source.get("capture", {}).get("article_text_digest")
    return (page.get("current_article_digest") == source["article_digest"]
            or bool(text_digest and page.get("article_text_digest") == text_digest))


def normalize_slot(label: str, cls: str, actual: str | None = None) -> str | None:
    if re.search(r"off.hand.*wand|wand.*off.hand", label, re.I) and actual:
        return actual
    slot = next((slot for slot, pattern in SLOT_WORDS if re.search(pattern, label, re.I)), None)
    if slot in ("Weapon", "Main Hand") and actual == "Two Hand":
        return actual
    if slot == "Weapon":
        return "Main Hand" if actual == "One Hand" else actual
    if slot in ("Relic", "Ranged") and (slot == "Relic" or actual in ("Relic", "Idol", "Totem", "Libram")):
        return RELIC_SLOTS.get(cls, "Relic")
    return slot or ("Main Hand" if actual == "One Hand" else actual)


def slot_positions(slot: str, label: str, outfit_counts: Counter | None = None) -> list[int]:
    matches = [position for position, family in POSITIONS.items()
               if family == ("Main Hand" if slot == "Two Hand" else "Ranged" if slot in RELIC_SLOTS.values() or slot == "Relic" else slot)]
    explicit = re.search(r"\b(?:ring|finger|trinket)\s*([12])\b", label, re.I)
    if explicit and len(matches) == 2:
        return [matches[int(explicit[1]) - 1]]
    if outfit_counts is not None and len(matches) == 2:
        return matches[min(outfit_counts[slot] - 1, 1):][:1]
    return matches


def item_links(cell, url: str):
    for tag in cell.find_all("a", href=True):
        match = ITEM_LINK.search(tag["href"])
        if not match:
            continue
        identifier = int(match[1])
        destination = urljoin(url, tag["href"])
        arguments = parse_qs(urlsplit(destination).query)
        bonus = [int(value) for value in re.findall(r"\d+", arguments.get("bonus", [""])[0])]
        suffix = arguments.get("rand", [""])[0]
        tail = str(tag.next_sibling or "") if isinstance(tag.next_sibling, str) else ""
        return_name = text(tag)
        # A suffix may be written next to the hyperlink instead of being encoded in it.
        family = re.match(r'^\s*(?:randomly enchanted\s+)?(of (?:the\s+)?[\w ]+?)(?=\s*(?:["*/+,(]|\brandom suffix\b|\bor similar\b|$))', tail, re.I)
        example = re.search(r'["“](of [^"”]+)["”]\s+greens?\b', return_name, re.I)
        yield {"item": identifier, "name": return_name, "item_url": destination,
               "bonuses": bonus, "suffix": int(suffix) if suffix.lstrip("-").isdigit() else None,
               "suffix_name": example[1] if example else family[1].strip() if family else None,
               **({"family": text(cell)} if example else {})}


def gather_wowhead_items(html: str) -> dict[int, dict]:
    decoder = json.JSONDecoder()
    items = {}
    for match in re.finditer(r"WH\.Gatherer\.addData\(\s*3,\s*\d+,\s*", html):
        records, _ = decoder.raw_decode(html[match.end():])
        items.update((int(key), value) for key, value in records.items())
    return items


def wowhead_markup(html: str) -> str:
    for match in re.finditer(r'WH\.markup\.printHtml\(\s*(?=")', html):
        value, _ = json.JSONDecoder().raw_decode(html[match.end():])
        if re.search(r"\[h[23]\b", value) and "[item=" in value:
            return value
    raise ValueError("Wowhead guide markup was not found")


def wowhead_outfits(markup: str, url: str) -> tuple[list[dict], list[list[str]]]:
    tabs = []
    outfits = []
    tables = []
    table_depth, table_body, table_tabs = 0, 0, []
    for match in re.finditer(r"\[(/?)(tabs|tab|table|gear-planner)\b([^\]]*)\]", markup, re.I):
        closing, tag, args = match.groups()
        visible_tabs = [tab for tab in tabs if tab not in ("", "Gear", "Enchants")]
        if tag == "tabs":
            if closing and tabs:
                tabs.pop()
            elif not closing:
                tabs.append("")
        elif tag == "tab" and tabs:
            title = re.search(r"""\bname=(?:"([^"]*)"|'([^']*)'|([^\s]+))""", args, re.I)
            tabs[-1] = next((value for value in title.groups() if value is not None), "") if title and not closing else ""
        elif tag == "gear-planner" and not closing:
            planner = urljoin(url, "/forever/gear-planner/" + args.lstrip("=").strip())
            outfits.append({"url": planner, "tabs": visible_tabs})
        elif tag == "table":
            if not closing:
                if table_depth == 0:
                    table_body, table_tabs = match.end(), visible_tabs
                table_depth += 1
            elif table_depth:
                table_depth -= 1
                if table_depth == 0:
                    first = re.search(r"\[tr[^\]]*\](.*?)\[/tr\]", markup[table_body:match.start()], re.S)
                    cells = re.findall(r"\[td[^\]]*\](.*?)\[/td\]", first[1], re.S) if first else []
                    labels = [re.sub(r"\[[^\]]+\]", "", cell).strip().casefold() for cell in cells]
                    if labels[:2] == ["slot", "name"]:
                        tables.append(table_tabs)
    return outfits, tables


def decode_planner(url: str) -> dict:
    """Read a version 5 Forever outfit, including its physical positions."""
    match = re.fullmatch(r"/forever/gear-planner/([\w-]+)/([\w-]+)/([\w-]+)", urlsplit(url).path)
    if not match:
        raise ValueError("Gear planner URL has no encoded outfit")
    cls, race, code = match.groups()
    if code[0] != "F":
        raise ValueError("Gear planner encoding version is unsupported")
    queue = deque(PLANNER_ALPHABET.index(char) for char in code[1:])

    def read_int():
        if not queue:
            raise ValueError("Truncated gear planner number")
        marker, width = queue[0], 1
        while marker & 32:
            width += 1
            marker <<= 1
        if width > 5 or len(queue) < width:
            raise ValueError("Invalid gear planner number")
        value = queue.popleft() & (63 >> width)
        for _ in range(width - 1):
            value = (value << 6) | queue.popleft()
        return value + sum(1 << (5 * size) for size in range(1, width))

    def read_text():
        length = read_int()
        if length > len(queue):
            raise ValueError("Truncated gear planner string")
        return "".join(PLANNER_ALPHABET[queue.popleft()] for _ in range(length))

    environment, gender, level = read_int(), read_int() - 1, read_int()
    if environment != 16 or level != 60:
        raise ValueError("Outfit must target level 60 in WoW Forever")
    trees = []
    for _ in range(3):
        remaining = read_int()
        tree = ""
        while remaining:
            count = min(remaining, 7)
            packed = read_int()
            tree += "".join(str((packed >> (3 * index)) & 7) for index in reversed(range(count)))
            remaining -= count
        trees.append(tree)
    extension, legacy = read_text(), read_text()
    items, seen = [], set()
    for _ in range(read_int()):
        flags, position, item = read_int(), read_int(), read_int()
        if flags > 255 or (position not in POSITIONS and position not in PLANNER_EXTRAS) or position in seen or not item:
            raise ValueError("Invalid or duplicate outfit position")
        seen.add(position)
        random_property = read_int() if flags & 128 else 0
        suffix = (random_property >> 1) * (-1 if random_property & 1 else 1)
        items.append({"item": item, "position": position,
                      "bonuses": [-suffix] if suffix < 0 else [], "suffix": suffix if suffix > 0 else None,
                      "upgrade": read_int() if flags & 64 else None, "reforge": read_int() if flags & 32 else None,
                      "gems": [read_int() for _ in range((flags >> 2) & 7)],
                      "enchants": [read_int() for _ in range(flags & 3)]})
    if not seen.intersection(POSITIONS):
        raise ValueError("Gear planner has no gear")
    shape = read_int() if queue else 0
    return {"class": cls, "race": race, "gender": gender, "level": level, "trees": trees,
            "talent_extension": extension, "legacy_talents": legacy, "shape": shape,
            "trailing_values": list(queue), "items": items}


def wowhead_profile(html: bytes, profile: str, url: str, item_slots: dict[int, str], phases: dict) -> dict:
    cls = profile.split("/")[0]
    document = html.decode("utf-8")
    page = BeautifulSoup(document, "html.parser")
    article = page.select_one(".guide-content noscript")
    if not article or "WoW: Forever" not in text(page.title):
        raise ValueError("Expected the authored Forever guide body")
    metadata = [json.loads(node.string or node.get_text()) for node in page.select('script[type="application/ld+json"]')]
    revision = next((row for row in metadata if isinstance(row, dict) and row.get("@type") == "Article"), {})
    if not revision.get("dateModified") or not revision.get("author", {}).get("name"):
        raise ValueError("Wowhead author or revision missing")
    markup = wowhead_markup(document)
    items = gather_wowhead_items(document)
    def inventory_slot(item_id):
        return item_slots.get(item_id) or INVENTORY_SLOTS.get(items.get(item_id, {}).get("jsonequip", {}).get("slotbak"))
    claims, sections, section, section_text = [], {}, "", []
    gear_section = ""
    table_types, outfit_counts, table_numbers = {}, Counter(), {}
    for node in article.find_all(["h2", "h3", "h4", "tr", "a"]):
        if node.name in ("h2", "h3", "h4"):
            if section:
                sections[section] = digest(section_text)
            section, section_text = text(node), []
            if node.name == "h2":
                gear_section = section
            continue
        if node.name == "a":
            if not node.find_parent("tr") and section:
                section_text.append((text(node), node.get("href")))
            continue
        cells = node.find_all(["td", "th"], recursive=False)
        if len(cells) < 2:
            continue
        label = text(cells[0])
        table = node.find_parent("table")
        table_key = id(table) if table is not None else section
        next_label = text(cells[1]).casefold()
        if label.casefold() in ("rank", "ranking", "slot") and next_label in ("item", "name"):
            table_types[table_key] = "outfit" if label.casefold() == "slot" else "ranked"
            if table_types[table_key] == "outfit":
                table_numbers[table_key] = len(table_numbers) + 1
            continue
        if label.casefold() in ("item", "name") and next_label == "source":
            table_types[table_key] = "ranked" if re.match(r"^rank\s", text(node), re.I) else "alternative"
            continue
        kind = table_types.get(table_key, "ranked")
        # Set and recipe tables also occur under armor headings. An item in
        # the first cell of a non-gear table never makes its recipe a pick.
        if kind == "ranked" and list(item_links(cells[0], url)):
            continue
        if kind == "outfit" and not normalize_slot(label, cls):
            continue
        heading = label if kind == "outfit" else section
        phase = phase_for_heading(gear_section, phases, default="PR")
        if phase is None:
            continue
        taken = set()
        item_column = 0 if kind == "alternative" else 1
        acquisition = acquisition_evidence(cells[item_column + 1], url) if len(cells) > item_column + 1 else None
        for item in item_links(cells[item_column], url):
            identity = (item["item"], tuple(item["bonuses"]), item["suffix"], item["suffix_name"])
            if identity in taken:
                continue
            taken.add(identity)
            actual = inventory_slot(item["item"])
            slot = normalize_slot(heading, cls, actual)
            if not slot or (not slot_positions(slot, heading) and slot not in ("Ammo", "Quiver")):
                continue
            if kind == "outfit" and len(taken) == 1:
                outfit_counts[table_key, slot] += 1
            positions = slot_positions(slot, heading, {slot: outfit_counts[table_key, slot]} if kind == "outfit" else None)
            claims.append({**item, "phase": phase, "slot": slot, "positions": positions, "kind": kind,
                           "grade": label if kind == "ranked" else "Alternative" if kind == "alternative" else "Outfit",
                           "section": section, "outfit": table_numbers.get(table_key),
                           "acquisition_digest": digest(acquisition["text"]) if acquisition is not None else None})
            if acquisition and acquisition["text"]:
                claims[-1]["acquisition"] = acquisition
    if section:
        sections[section] = digest(section_text)
    if not any(row["kind"] == "ranked" for row in claims):
        raise ValueError("Wowhead source contained no ranked gear")
    outfits, outfit_tabs = wowhead_outfits(markup, url)
    if len(outfit_tabs) != len(table_numbers):
        raise ValueError("Wowhead outfit tables are inconsistent between markup and readable content")
    for claim in claims:
        if claim["kind"] == "outfit":
            claim["tabs"] = outfit_tabs[claim["outfit"] - 1]
    for number, outfit in enumerate(outfits, 1):
        decoded = decode_planner(outfit["url"])
        if decoded["class"] != cls.lower():
            raise ValueError("Gear planner class disagrees with its guide")
        outfit.update(decoded)
        for item in decoded["items"]:
            position = item["position"]
            slot = POSITIONS.get(position) or PLANNER_EXTRAS.get(position)
            if slot in ("Shirt", "Tabard"):
                continue
            if not slot:
                continue
            actual = inventory_slot(item["item"])
            slot = normalize_slot(slot, cls, actual)
            name = items.get(item["item"], {}).get("name_enus")
            claims.append({"item": item["item"], "name": name, "phase": "PR", "slot": slot,
                           "positions": [position] if position in POSITIONS else [],
                           "bonuses": item["bonuses"], "suffix": item["suffix"], "kind": "planner",
                           "grade": "Outfit", "outfit": number, "tabs": outfit["tabs"]})
    return {"author": revision["author"]["name"], "revision": revision["dateModified"], "claims": claims,
            "article_digest": digest(markup), "sections": sections, "outfits": outfits}


def phase_for_heading(heading: str, phases: dict, *, default: str | None = None) -> str | None:
    if re.search(r"\bpre[ -]?raid\b", heading, re.I):
        return "PR" if "PR" in phases else None
    for key, name in phases.items():
        if key != "PR" and re.search(r"\b" + re.escape(name) + r"\b", heading, re.I):
            return key
    return default


def method_profile(html: bytes, profile: str, url: str, item_slots: dict[int, str], phases: dict) -> dict:
    cls = profile.split("/")[0]
    page = BeautifulSoup(html, "html.parser")
    article = page.select_one("article.guide-main-content")
    author, revision = (text(page.select_one(selector)) for selector in (".author-name", ".guide-update-date"))
    if not article or "WoW Forever" not in text(page.title) or not author or not revision:
        raise ValueError("Expected a Forever gear guide with a Method author and revision")
    claims = []
    for number, table in enumerate(article.find_all("table"), 1):
        rows = table.find_all("tr")
        if not rows:
            continue
        header = [text(cell).casefold() for cell in rows[0].find_all(["td", "th"], recursive=False)]
        item_column = next((index for index, cell in enumerate(header) if cell in ("item", "alternative item", "name")), None)
        if item_column is None or not any(cell in ("slot", "rank", "ranking") for cell in header):
            continue
        section = text(table.find_previous(["h2", "h3", "h4"]))
        phase = phase_for_heading(section + " " + text(table.find_previous("h2")), phases)
        if not phase:
            continue
        ranked = "rank" in header or "ranking" in header
        tab = table.find_parent(class_="tab-pane")
        tab_label = text(page.find("a", href="#" + tab["id"])) if tab and tab.get("id") else ""
        counts = Counter()
        for row in rows[1:]:
            cells = row.find_all(["td", "th"], recursive=False)
            if len(cells) <= item_column:
                continue
            label = section if ranked else text(cells[header.index("slot")])
            cell = cells[item_column]
            linked = list(item_links(cell, url))
            if not linked and text(cell).casefold() not in ("", "none", "-"):
                linked.append({"item": None, "name": text(cell), "bonuses": []})
            if not linked:
                continue
            row_slot = normalize_slot(label, cls, item_slots.get(linked[0]["item"]))
            counts[row_slot] += 1
            for item in linked:
                slot = normalize_slot(label, cls, item_slots.get(item["item"]))
                grade = text(cells[0]) if ranked else "Alternative" if header[item_column] == "alternative item" else "Outfit"
                claims.append({**item, "phase": phase, "slot": slot,
                               "positions": slot_positions(slot, label, counts if not ranked else None),
                               "kind": "ranked" if ranked else "outfit", "grade": grade, "section": section,
                               "outfit": number if not ranked else None, "tabs": [tab_label] if tab_label else []})
    # Method assigns new tokens to tab panels between responses. Keep the
    # actual panel destination and retain all authored text and external links.
    panels = {"#" + panel["id"]: ["tab", index] for index, panel in enumerate(article.select(".tab-pane[id]"), 1)
              if re.fullmatch(r"tabs-[A-Za-z0-9]{8}-\d+", panel["id"])}
    links = [panels.get(node["href"], node["href"]) for node in article.select("a[href]")]
    return {"author": author, "revision": revision.removeprefix("Last Updated:").strip(), "claims": claims,
            "article_digest": digest([text(article), links]),
            "sections": {}, "outfits": [],
            "gap": "No completed Pre-Raid gear list" if not claims else None}


def icy_capture(directory: Path, roster: dict, items: dict[int, list]) -> dict:
    """Read the independent original-page captures and their resolved link inventory."""
    rows = load_json(directory / "independent-icy-items.json")
    captured = {}
    for source in load_json(directory / "independent-icy-sources.json"):
        profile = f"{source['class']}/{source['spec']}"
        url = roster[profile]["Icy Veins"]
        if source["url"] != url or not source.get("author") or not source.get("last_updated"):
            raise ValueError(f"Incomplete Icy Veins capture for {profile}")
        files = source["retrieval"]["cache_files"]
        lines = {}
        for file in files:
            raw = (directory / "independent-cache" / Path(file["path"]).name).read_bytes()
            if sha256(raw).hexdigest() != file["sha256"]:
                raise ValueError(f"Damaged Icy Veins capture for {profile}")
            lines.update((int(number), line) for number, line in re.findall(r"^L(\d+): ?(.*)$",
                         raw.decode().replace("\r\n", "\n"), re.M) if int(number) >= 198)
        if not lines or not any("Best in Slot" in line for line in lines.values()):
            raise ValueError(f"Missing Icy Veins gear text for {profile}")
        counts, counted, claims = Counter(), set(), []
        occurrences = [row for row in rows if f"{row['class']}/{row['spec']}" == profile]
        if len(occurrences) != source["recommendation_count"]:
            raise ValueError(f"Incomplete Icy Veins recommendation inventory for {profile}")
        for row in occurrences:
            label, item = row["native_slot"], row["item_id"]
            actual = items[item][2] if item in items else None
            slot = normalize_slot(label, source["class"], actual)
            is_outfit = row["set_kind"] not in ("ranked_slot_options", "other_options") and "Other Options" not in row["set_label"]
            tabs = [name for name in row["set_id"].split(" | ") if name != "default"] if is_outfit else []
            source_row = (row["set_id"], row["source_line"], slot)
            if source_row not in counted:
                counted.add(source_row)
                counts[row["set_id"], slot] += 1
            claims.append({"item": item, "name": row["native_name"], "item_url": row.get("item_url") or row.get("hyperlink_target_url"),
                           "bonuses": [], "phase": row["phase"], "slot": slot,
                           "positions": slot_positions(slot, label, {slot: counts[row["set_id"], slot]} if is_outfit else None),
                           "kind": "outfit" if is_outfit else "alternative", "grade": row["priority_label"],
                           "section": row["set_label"], "tabs": tabs,
                           "outfit": row["set_id"] if is_outfit else None, "source_line": row["source_line"],
                           "source_link_id": row["source_link_id"]})
        captured[profile] = {
            "author": source["author"], "revision": re.sub(r" \(\d+d ago\)$", "", source["last_updated"]),
            "claims": claims, "article_digest": digest(sorted(lines.items())), "outfits": [],
            "sections": {}, "capture": {"method": source["retrieval"]["method"], "date": source["retrieval"]["checked_date"],
                                         "article_text_digest": icy_article_text_digest(lines),
                                         "sha256": [file["sha256"] for file in files]},
        }
    return captured


def qualify_icy_source(source: dict, proof: dict, checked_day: str) -> dict:
    if proof.get("format") != 1 or proof.get("checked_day") != checked_day:
        raise ValueError("Icy Veins browser qualification has the wrong date or format")
    page = proof.get("pages", {}).get(source["url"], {})
    if (not icy_article_matches(source, page) or page.get("article_status") != "identical"
            or any(page.get(key) for key in ("missing_current_lines", "changed_lines", "current_conflicts"))):
        raise ValueError("Icy Veins browser article changed or its capture is incomplete")
    links = {row["source_link_id"]: row for row in page.get("link_results", [])}
    for claim in source["claims"]:
        link = links.get(claim["source_link_id"], {})
        target = link.get("observed_target")
        if not target or not link.get("provenance_valid"):
            raise ValueError(f"Icy Veins browser evidence lacks the originating hyperlink for {claim['source_link_id']}")
        if claim["item"] is not None:
            match = ITEM_LINK.search(target)
            if not match or int(match[1]) != claim["item"] or link.get("current_item_id") != claim["item"]:
                raise ValueError(f"Icy Veins hyperlink changed for {claim['source_link_id']}")
            query = parse_qs(urlsplit(target).query)
            if "rand" in query or "bonus" in query:
                raise ValueError(f"Icy Veins hyperlink variant needs review for {claim['source_link_id']}")
        elif target != claim["item_url"]:
            raise ValueError(f"Previously reviewed Icy Veins hyperlink changed for {claim['source_link_id']}")
    capture = {"method": "Public browser article and originating hyperlinks", "date": proof["checked_at"],
               "sha256": [entry["sha256"] for entry in page.get("current_files", [])],
               "article_text_digest": page.get("article_text_digest") or source.get("capture", {}).get("article_text_digest"),
               "qualification_digest": digest(page), "optional_item_pages_unavailable": page.get("destination_fetches_unresolved", 0)}
    return {**source, "capture": capture}


def normalize_sources(directory: Path, *, root: Path = ROOT, capture: Path | None = None,
                      icy_proof: Path | None = None, checked_day: str | None = None) -> tuple[dict, list[str]]:
    """Parse each requested page independently of the Lua generator and UI."""
    roster = sources(root)
    phases = {row["key"]: row["name"] for row in load_json(root / CANONICAL / "phases.json")["phases"]}
    catalog = {row[0]: row for row in load_json(root / CANONICAL / "guide_equipment.json")["items"]}
    item_slots = {key: row[2] for key, row in catalog.items()}
    fetch = load_json(directory / "fetch.json")["publishers"]
    prior = icy_capture(capture, roster, catalog) if capture else {}
    proof = load_json(icy_proof) if icy_proof else None
    if proof and not capture:
        prior = {row["profile"]: row for row in load_json(root / SNAPSHOT)["sources"] if row["publisher"] == "Icy Veins"}
    results, errors = [], []
    for profile, urls in roster.items():
        for publisher in PUBLISHERS:
            url = urls[publisher]
            receipt = fetch.get(publisher, {}).get(url, {})
            try:
                if publisher == "Icy Veins" and profile in prior:
                    result = prior[profile]
                    if proof:
                        result = qualify_icy_source({**result, "url": url}, proof, checked_day or "")
                elif publisher == "Method" and receipt.get("status") == 404:
                    result = {"claims": [], "outfits": [], "gap": "Guide returned HTTP 404"}
                elif receipt.get("status") not in (200, 304):
                    raise ValueError(receipt.get("error", "No successful fetch"))
                else:
                    sha = receipt["source_content_digest"]
                    raw = (publisher_directory(directory, publisher) / "responses" / sha).read_bytes()
                    if sha256(raw).hexdigest() != sha:
                        raise ValueError("Source response digest mismatch")
                    if publisher == "Icy Veins":
                        raise ValueError("A full Icy Veins parse has not been verified for this format")
                    parser = wowhead_profile if publisher == "Wowhead" else method_profile
                    result = parser(raw, profile, url, item_slots, phases)
                    result["capture"] = {"sha256": [sha], "date": receipt["collected_at"], "method": "HTTPS"}
                for ordinal, claim in enumerate(result["claims"], 1):
                    claim["order"] = ordinal
                    if not claim["name"] and claim["item"] in catalog:
                        claim["name"] = catalog[claim["item"]][1]
                results.append({"publisher": publisher, "profile": profile, "url": url, **result})
            except (OSError, ValueError, KeyError, IndexError) as exc:
                errors.append(f"{publisher} {profile}: {exc}")
    return {"schema": 1, "phases": list(phases), "sources": results}, errors


def faction_for(claim: dict, faction_by_item: dict[int, str]) -> str | None:
    grade = claim["grade"]
    if re.search(r"\bAlliance\b", grade):
        return "Alliance"
    if re.search(r"\bHorde\b", grade):
        return "Horde"
    return faction_by_item.get(claim["item"])


def bind_factions(items: list[dict], review: dict) -> dict[int, str]:
    factions = {}
    for item in items:
        if item.get("binding") != "bind_on_pickup":
            continue
        sides = {source.get("side") for source in item.get("sources", [])}
        primary = item.get("primary_source")
        if primary:
            sides.add(primary.get("side"))
        if len(sides) == 1 and sides <= {"Alliance", "Horde"}:
            factions[item["id"]] = next(iter(sides))
    factions.update((int(item), side) for item, side in review.get("factions", {}).items())
    return factions


def item_link(item: int, bonuses: list[int], suffix: int | None) -> tuple[str, str]:
    key = str(item)
    fields = [key, "", "", "", "", "", str(suffix or ""), "", "", "", "", "", str(len(bonuses))]
    if suffix:
        key += f":{suffix}"
    if bonuses:
        key += ":0:0:0:" + ":".join(map(str, [len(bonuses), *bonuses]))
    return key, "item:" + ":".join([*fields, *map(str, bonuses)]) if bonuses or suffix else "item:" + str(item)


def situation_ids(claim: dict, situations: dict) -> list[str]:
    # A planner's title is a property of the complete outfit. Only a label
    # attached to an individual recommendation can describe that item.
    if claim["kind"] != "ranked":
        return []
    grade_and_qualifier = f"{claim['grade']} {guide_grade(claim)[2]}"
    return [key for key, situation in situations.items() if re.search(situation["matches"], grade_and_qualifier, re.I)]


def guide_grade(claim: dict) -> tuple[str, str, str]:
    if claim["kind"] in ("outfit", "planner"):
        return "Outfit piece", "muted", ""
    grade = claim["grade"]
    match = GUIDE_RANK.search(grade)
    if not match:
        return grade, "muted", ""
    label, tone = GUIDE_GRADES[" ".join(match[0].lower().split())]
    qualifier = " ".join(part.strip(" -:()[]") for part in (grade[:match.start()], grade[match.end():]) if part.strip(" -:()[]"))
    return label, tone, qualifier


def display_condition(qualifier: str, keys: list[str], advice: list[dict], situations: dict) -> tuple[str, dict]:
    labels = {row["situation"]: row["label"] for row in advice if row.get("label")}
    if len(keys) == 1 and keys[0] not in labels:
        key = keys[0]
        if key == "stat-cap" and re.search(r"\bhit\b", qualifier, re.I):
            extra = re.sub(r"^hit\b[ ,:-]*", "", qualifier, flags=re.I)
            labels[key] = "When you need hit" + (" · " + extra if extra else "")
        elif key == "set-bonus" and re.fullmatch(r"(?:with\s+)?2[- ]set", qualifier, re.I):
            labels[key] = "With two set pieces"
        elif key == "creature-type" and qualifier:
            label = re.sub(r"^(?:vs\.?|agaisnt|against)\s+", "", qualifier, flags=re.I)
            labels[key] = "Against " + label
        elif key == "multiple-targets" and re.search(r"\btanking\b", qualifier, re.I):
            labels[key] = "Tanking multiple targets"
        elif key not in ("single-target", "multiple-targets", "set-bonus") and qualifier:
            labels[key] = qualifier
    if keys:
        names = [labels.get(key, situations[key]["label"]) for key in keys]
        return " · ".join(names), labels
    return ("" if qualifier.lower() == "again" else qualifier), labels


def normalized_reviews(review: dict) -> dict:
    return {(row["publisher"], row["profile"], row["name"]): row for row in review.get("identities", [])}


def reviewed_advice(cases: list[dict], claim: dict, publisher: str, item: int) -> list[dict]:
    return [case for case in cases if case["item"] == item and case.get("publisher", PUBLISHED_GUIDE) == publisher
            and case.get("kind", "ranked") == claim["kind"] and case.get("grade", claim["grade"]) == claim["grade"]]


def acquisition_routes(cell: dict, item_name: str, npc_kinds: dict, guide_url: str) -> list[dict]:
    """Extract only what the publisher's cell supports. Item facts remain separate."""
    wording = cell["text"]
    if wording.casefold() in {"-", "—", "drop", "vendor:", "quest", "n/a"}:
        return []
    links = defaultdict(list)
    for link in cell["links"]:
        if link["name"]:
            links[link["kind"]].append(link)
    zones = links["zone"]
    zone = zones[0]["name"] if len(zones) == 1 else None
    common = {"guide_text": wording, "guide_reported": True, "side": "Both", "source_url": guide_url}
    if zone:
        common.update(zone=zone, zone_id=zones[0]["id"])

    def route(kind, entity=None, **fields):
        result = {**common, "type": kind, **fields}
        if entity:
            result.update(entity_name=entity["name"], entity_id=entity["id"], source_url=entity["url"])
        return result

    profession = PROFESSION.search(wording)
    if profession:
        craft = route("crafted", profession=profession[0].title(), entity_name=item_name)
        if len(links["spell"]) == 1:
            spell = links["spell"][0]
            craft.update(spell_id=spell["id"], source_url=spell["url"])
        recipe = next((link for link in links["item"] if RECIPE_ITEM.match(link["name"])), None)
        if recipe:
            craft.update(recipe_name=recipe["name"], recipe_item_id=recipe["id"], recipe_url=recipe["url"])
        return [craft]

    results = []
    for quest in links["quest"]:
        # A spelling match alone cannot establish eligibility for a same-name quest.
        side = re.search(re.escape(quest["name"]) + r"\s*\((Alliance|Horde)\)", wording, re.I)
        results.append(route("quest", quest, quest_id=quest["id"], side=side[1].title() if side else "Both"))
    for obj in links["object"]:
        results.append(route("container", obj, entity_type="object"))
    vendor_wording = re.search(r"\b(?:vendor|sold by|buy from|exalted|revered|honored)\b", wording, re.I)
    reputation = re.match(r"^(Exalted|Revered|Honored|Friendly) with ([^(:]+)", wording, re.I)
    vendor_fields = {}
    if reputation:
        standing, faction = reputation[1].title(), reputation[2].strip()
        factions = re.split(r"\s+(?:/|or)\s+", faction)
        requirement = {"type": "faction_choice", "choices": factions} if len(factions) > 1 else {
            "type": "reputation", "reputation": faction}
        vendor_fields["requirements"] = [{**requirement, "standing": standing}]
    costs = []
    for link in links["currency"] + links["item"]:
        pattern = re.escape(link["name"])
        amount = re.search(r"\b(\d+)\s*(?:x\s*)?" + pattern, wording, re.I)
        if amount and int(amount[1]) > 0:
            costs.append({"amount": int(amount[1]), "name": link["name"], link["kind"] + "_id": link["id"]})
    if costs:
        vendor_fields["costs"] = costs
    for npc in links["npc"]:
        kinds = npc_kinds.get(npc["id"], set())
        kind = ("vendor" if vendor_wording or costs or kinds == {"vendor"} else
                "drop" if kinds == {"drop"} or re.search(r"\bdrops?\s+from\b", wording, re.I) else "unknown")
        if kind == "unknown" and results:
            continue
        fields = vendor_fields.copy() if kind == "vendor" else {}
        if not zone and len(links["npc"]) == 1:
            parenthetical = re.search(re.escape(npc["name"]) + r"\s*\(\s*([^()]\S.*?[^()]|[^()])\s*\)", wording, re.I)
            if parenthetical and parenthetical[1].strip() not in {"Alliance", "Horde"} and not links["quest"]:
                fields["zone"] = parenthetical[1].strip()
        results.append(route(kind, npc, **fields))
    if results:
        return results
    if re.search(r"\bworld (?:boe|drops?)\b|\bworld drop\b", wording, re.I):
        return [route("drop", world_drop=True, entity_name="World drop")]
    if re.search(r"\bzone drop\b", wording, re.I) and zone:
        return [route("drop")]
    if vendor_fields or vendor_wording:
        return [route("vendor", **vendor_fields)]
    return [route("unknown")]


def compile_published_gear(root: Path, rank: dict, items: list[dict]) -> dict:
    """Pack each reviewed or directly identified claim. Model availability is independent."""
    document = load_json(root / SNAPSHOT)
    review = load_json(root / REVIEW)
    situations = review["situations"]
    identities = normalized_reviews(review)
    names = {row[0]: row[1] for row in load_json(root / CANONICAL / "guide_equipment.json")["items"]}
    names.update((int(item), name) for item, name in review.get("item_names", {}).items())
    factions = bind_factions(items, review)
    known = {row["id"]: row.get("sources", []) for row in items}
    npc_kinds = defaultdict(set)
    for routes in known.values():
        for route in routes:
            if route["type"] in {"drop", "vendor"} and route.get("entity_id") and route.get("entity_type") not in {"object", "gameobject"}:
                npc_kinds[route["entity_id"]].add(route["type"])
    reviewed_routes = review.get("acquisition_routes", {})
    acquisition = {}
    profiles = {}
    evidence = {}
    for source in document["sources"]:
        publisher, profile = source["publisher"], source["profile"]
        if publisher != PUBLISHED_GUIDE:
            continue
        cls, spec = profile.split("/")
        provider_key = PUBLISHERS.index(publisher) + 1
        source_key = f"{profile}/{provider_key}"
        evidence[source_key] = {field: source[field] for field in ("publisher", "url", "author", "revision") if field in source}
        cases = review.get("advice", {}).get(profile, [])
        for claim in source["claims"]:
            item, slot = claim["item"], claim["slot"]
            override = identities.get((publisher, profile, claim["name"]))
            if override and claim.get("item_url") == override.get("source_link"):
                item, slot = override["item"], override.get("slot", slot)
            if not item or not slot:
                continue
            bonuses = claim["bonuses"]
            suffix_name = claim.get("suffix_name")
            if suffix_name and not bonuses and not claim.get("suffix"):
                # Only resolve the name when the supported client has one
                # exact matching roll for the cited base item.
                base = rank.get("items", {}).get(str(item), ())
                index = rank.get("item_fields", []).index("roll_group")
                group = base[index] if len(base) > index else None
                groups = rank["roll_groups"]
                rolls = groups[group - 1] if isinstance(group, int) and 0 < group <= len(groups) else []
                matches = [roll for roll in rolls if rank["roll_templates"][str(roll)][0].casefold() == suffix_name.casefold()]
                if len(matches) == 1 and not claim.get("family"):
                    bonuses = matches
            key, link = item_link(item, bonuses, claim.get("suffix"))
            if suffix_name and not bonuses and not claim.get("suffix"):
                key += "/family/" + suffix_name.casefold()
            label = claim.get("name") or names.get(item) or f"Item {item}"
            if suffix_name and not claim.get("family") and suffix_name.casefold() not in label.casefold():
                label += " " + suffix_name
            matched = reviewed_advice(cases, claim, publisher, item)
            if claim["kind"] == "ranked":
                creature = review.get("creature_grades", {}).get(claim["grade"])
                if creature:
                    matched.append({"situation": "creature-type", "reason": "The guide applies this pick against " + " or ".join(creature) + ".",
                                    "assumption": "creature", "values": creature})
                if re.fullmatch(r"(?:BiS|Great|Optional)\s*-\s*MP5", claim["grade"]):
                    matched.append({"situation": "mana", "reason": "The guide lists this among its mana regeneration options.",
                                    "assumption": "mana", "values": ["limited"]})
            situation_keys = list(dict.fromkeys([*(case["situation"] for case in matched), *situation_ids(claim, situations)]))
            rank_label, rank_tone, qualifier = guide_grade(claim)
            condition, situation_labels = display_condition(qualifier, situation_keys, matched, situations)
            grade = claim["grade"]
            rank_group = next((name for name, pattern in RANK_GROUP if re.search(pattern, grade, re.I)), "option")
            outfit = source["outfits"][claim["outfit"] - 1] if claim["kind"] == "planner" else {}
            if item_review := reviewed_routes.get(str(item)):
                acquisition.setdefault(key, item_review)
            elif cell := claim.get("acquisition"):
                for route in acquisition_routes(cell, label, npc_kinds, source["url"]):
                    kind = route["type"]
                    entity_id = route.get("quest_id") or route.get("spell_id") or route.get("entity_id")
                    if entity_id and any(origin["type"] == kind and entity_id ==
                            (origin.get("quest_id") or origin.get("spell_id") or origin.get("entity_id"))
                            for origin in known.get(item, [])):
                        continue
                    routes = acquisition.setdefault(key, [])
                    identity = (kind, entity_id, route.get("side"), route.get("zone"), route.get("profession"))
                    if not any(identity == (other["type"], other.get("quest_id") or other.get("spell_id")
                               or other.get("entity_id"), other.get("side"), other.get("zone"), other.get("profession"))
                               for other in routes):
                        routes.append(route)
            row = {"id": f"{provider_key}:{claim['order']}", "item": item, "slot": slot, "name": label,
                   "identity": key, "link": link, "positions": claim["positions"] or slot_positions(slot, slot),
                   "source": source_key,
                   "order": claim["order"], "grade": grade, "rank_group": rank_group, "kind": claim["kind"],
                   "guide_rank": rank_label, "guide_rank_tone": rank_tone, "condition": condition or None,
                   "situations": situation_keys, "situation_labels": situation_labels or None,
                   "advice": matched, "tabs": claim.get("tabs", []),
                   "outfit": claim.get("outfit"), "outfit_url": outfit.get("url"), "outfit_race": outfit.get("race"),
                   "family": claim.get("family"), "faction": faction_for(claim, factions)}
            phase = profiles.setdefault(cls, {}).setdefault(spec, {}).setdefault(claim["phase"], {})
            phase.setdefault(slot, []).append({key: value for key, value in row.items() if value is not None and value != []})
    set_bonuses = {case["set_name"]: {"members": case["set_pieces"], "thresholds": case["set_counts"]}
                   for cases in review["advice"].values() for case in cases
                   if case.get("set_name") and case.get("publisher", PUBLISHED_GUIDE) == PUBLISHED_GUIDE}
    packed = {"profiles": profiles, "sources": evidence, "set_bonuses": set_bonuses,
              "acquisition": acquisition,
              "situations": {key: {name: value for name, value in row.items() if name != "matches"}
                             for key, row in situations.items()}}
    return {"signature": digest(packed), **packed}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--state-dir", type=Path, required=True)
    parser.add_argument("--browser-capture", type=Path)
    parser.add_argument("--icy-qualification", type=Path)
    parser.add_argument("--date")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    document, errors = normalize_sources(args.state_dir, capture=args.browser_capture,
                                         icy_proof=args.icy_qualification, checked_day=args.date)
    for error in errors:
        print(error)
    if errors:
        return 1
    write_json(args.output, document)
    print(f"{len(document['sources'])} profiles, {sum(len(source['claims']) for source in document['sources'])} claims")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
