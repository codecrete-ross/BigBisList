"""Collect and compare attributed Forever enhancement guide observations."""

from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor
from hashlib import sha256
import json
from pathlib import Path
import re
from urllib.parse import urljoin, urlsplit

from bs4 import BeautifulSoup

from tools.forever_guide_sources import (
    CANONICAL, fetch_publisher, publisher_directory, sources as equipment_sources,
)
from tools.forever_published_gear import decode_planner, digest, text, wowhead_markup, wowhead_outfits
from tools.forever_refresh_http import RefreshHTTP, Unavailable, write_json
from tools.project import ROOT, load_json


SNAPSHOT = Path("data/raw/forever-guides/enhancement-guides.json")
MANIFEST = CANONICAL / "scrape_manifest.json"
PUBLISHERS = ("Wowhead", "Method")
NAVIGATION = re.compile(r"\[nav-item=(\S*enchants-consumables\S*)\s+[^\]]*\]", re.I)
ENTITY = re.compile(r"/forever/(item|spell)=(\d+)(?:/|$)")
CONTEXT = {
    "single_target": r"\bsingle.target\b",
    "area_damage": r"\b(?:aoe|cleave|area.of.effect)\b",
    "sustain": r"\b(?:sustain|longevity|mana management)\b",
    "throughput": r"\bthroughput\b",
    "budget": r"\b(?:cheaper|budget|affordable)\b",
    "situational": r"\b(?:situational|encounter.specific|niche|optional)\b",
    "emergency": r"\b(?:emergency|in a pinch)\b",
    "conditional_availability": r"\b(?:not (?:yet )?(?:available|obtainable)|unobtainable|datamined|upcoming)\b",
    "resistance": r"\bresistan(?:ce|t)\b",
    "faction": r"\b(?:alliance|horde)\b",
    "profession": r"\b(?:engineers? only|requires engineering|if you have engineering)\b",
    "missing_class_buff": r"\b(?:missing|without)\b.{0,45}\b(?:class )?buffs?\b",
    "main_hand": r"\b(?:main.hand|mh)\b",
    "off_hand": r"\b(?:off.hand|oh)\b",
    "beasts": r"\bbeasts?\b",
    "demons": r"\bdemons?\b",
    "elementals": r"\belementals?\b",
    "undead": r"\bundead\b",
}


def seed_from_equipment(cache: Path, root: Path = ROOT) -> tuple[dict, dict]:
    """Read the dedicated URLs and outfit evidence from the verified BiS archive."""
    client = RefreshHTTP(cache, online=False, user_agent="Mozilla/5.0")
    roster, crosscheck = {}, {}
    for profile, addresses in equipment_sources(root).items():
        url = addresses["Wowhead"]
        raw, receipt = client.get(url)
        markup = wowhead_markup(raw.decode("utf-8"))
        links = NAVIGATION.findall(markup)
        if len(links) != 1:
            raise ValueError(f"{profile}: expected one dedicated enhancement guide in the equipment navigation")
        guide = urljoin("https://www.wowhead.com/forever/", links[0].casefold())
        if not re.fullmatch(r"https://www\.wowhead\.com/forever/guide/classes/[-a-z0-9/]+", guide):
            raise ValueError(f"{profile}: dedicated guide is outside the Forever class guides")
        roster[profile] = {
            "Wowhead": guide,
            "Method": addresses["Method"].replace("/bis-gear-and-stats", "/enchants-and-consumables"),
            "Icy Veins": {
                "enchants": addresses["Icy Veins"],
                "consumables": addresses["Icy Veins"].replace("gear-best-in-slot", "consumables-consumables"),
            },
        }
        outfits, _ = wowhead_outfits(markup, url)
        crosscheck[profile] = {
            "url": url, "source_content_digest": receipt["source_content_digest"],
            "outfits": [
                {**outfit, "slots": [[item["position"], item["item"], item["enchants"]]
                                     for item in decode_planner(outfit["url"])["items"] if item["enchants"]]}
                for outfit in outfits
            ],
        }
    if len({row["Wowhead"] for row in roster.values()}) != len(roster):
        raise ValueError("Dedicated Wowhead guide URLs are duplicated in the Forever roster")
    return roster, crosscheck


def guide_body(raw: bytes, publisher: str, url: str):
    page = BeautifulSoup(raw, "html.parser")
    if publisher == "Wowhead":
        metadata = [json.loads(node.string) for node in page.select('script[type="application/ld+json"]')
                    if node.string]
        article = next((row for row in metadata if isinstance(row, dict) and row.get("@type") == "Article"), {})
        body = page.select_one(".guide-content noscript")
        title, author, revision = (article.get("headline", ""), article.get("author", {}).get("name"),
                                   article.get("dateModified"))
        valid = article.get("articleSection") == "Forever" and article.get("url", "").casefold() == url.casefold()
    else:
        body = page.select_one("article.guide-main-content")
        title, author, revision = (text(page.title), text(page.select_one(".author-name")),
                                   text(page.select_one(".guide-update-date")).removeprefix("Last Updated:").strip())
        valid = "WoW Forever" in title and text(page.select_one(".guide-patch")).startswith("Patch 1.60.")
    if not (valid and body and title and author and revision):
        raise ValueError("Expected the dedicated Forever guide body, author and revision")
    return body, author, revision


def entity_links(node, url: str) -> list[dict]:
    rows = []
    for anchor in node.select("a[href]"):
        parsed = urlsplit(urljoin(url, anchor["href"]))
        match = ENTITY.match(parsed.path)
        if parsed.hostname in {"wowhead.com", "www.wowhead.com"} and match:
            row = {"type": match[1], "id": int(match[2]), "name": text(anchor)}
            # The text and URL can disagree. Keep the URL identity for review.
            slug = parsed.path[match.end():]
            if slug:
                row["slug"] = slug
            if row not in rows:
                rows.append(row)
    return rows


def tags(value: str) -> list[str]:
    return [key for key, pattern in CONTEXT.items() if re.search(pattern, value, re.I)]


def guide_table(table, url: str) -> dict | None:
    nodes = [row for row in table.find_all("tr") if row.find_parent("table") is table]
    cells = [row.find_all(["td", "th"], recursive=False) for row in nodes]
    if not cells or not cells[0]:
        return None
    columns = [text(cell) for cell in cells[0]]
    if any(entity_links(cell, url) for cell in cells[0]):
        columns = []
    results = []
    for row in cells[1:] if columns else cells:
        result = []
        for cell in row:
            links, content = entity_links(cell, url), text(cell)
            if links:
                reference = {"links": links, "text_digest": digest(content)}
            elif len(content) <= 64 and not re.search(r"[.!?]\s", content):
                reference = {"label": content}
            else:
                reference = {"text_digest": digest(content)}
            if qualifiers := tags(content):
                reference["qualifiers"] = qualifiers
            if cell.get("rowspan"):
                reference["rowspan"] = int(cell["rowspan"])
            result.append(reference)
        if result:
            results.append(result)
    return {"columns": columns, "rows": results} if results else None


def normalize_guide(raw: bytes, receipt: dict, publisher: str, profile: str, url: str) -> dict:
    fingerprint = sha256(raw).hexdigest()
    if fingerprint != receipt.get("source_content_digest"):
        raise ValueError("Publisher response differs from its recorded SHA-256")
    article, author, revision = guide_body(raw, publisher, url)
    sections = [{"heading": "", "level": 0}]
    for node in article.find_all(["h2", "h3", "h4", "table", "li", "p"]):
        if node.name.startswith("h"):
            if not node.find_parent("table"):
                sections.append({"heading": text(node), "level": int(node.name[1])})
        elif node.name == "table":
            if not node.find_parent("table") and (table := guide_table(node, url)):
                sections[-1].setdefault("tables", []).append(table)
        elif not node.find_parent(["table", "li"]) and (links := entity_links(node, url)):
            sections[-1].setdefault("lists" if node.name == "li" else "notes", []).append(
                {"links": links, "qualifiers": tags(text(node)), "text_digest": digest(text(node))})
    if not any(section.get("tables") or section.get("lists") for section in sections):
        raise ValueError("No enhancement recommendations were found in the authored guide")
    # Include stand-alone prose and the order of links in the change detector.
    # Store digests and mapped guide facts, not the source article.
    return {
        "profile": profile, "publisher": publisher, "url": url, "author": author, "revision": revision,
        "source_content_digest": fingerprint, "article_digest": digest([text(article), entity_links(article, url)]),
        "sections": sections,
    }


def cached_not_found(directory: Path, publisher: str) -> dict:
    client = RefreshHTTP(publisher_directory(directory, publisher), online=False, user_agent="Mozilla/5.0")
    latest = {attempt["source_url"]: attempt for attempt in client.state["attempts"]}
    return {url: {"source_url": url, "status": 404, "error": "HTTP 404"}
            for url, attempt in latest.items() if attempt["status"] == 404}


def collection(roster: dict, cache: Path, *, online: bool) -> tuple[dict, list[dict]]:
    # Use the existing publisher pacing, response hashes and cooldowns. Keep this
    # cache independent from the equipment guide cache.
    with ThreadPoolExecutor(max_workers=len(PUBLISHERS)) as pool:
        pending = {
            publisher: pool.submit(fetch_publisher, cache, publisher, sorted({row[publisher] for row in roster.values()}),
                                   online, cached_not_found(cache, publisher) if not online else {})
            for publisher in PUBLISHERS
        }
        fetched = {publisher: job.result() for publisher, job in pending.items()}
    clients = {publisher: RefreshHTTP(publisher_directory(cache, publisher), online=False, user_agent="Mozilla/5.0")
               for publisher in PUBLISHERS}
    observed, gaps = {}, []
    for profile, addresses in sorted(roster.items()):
        for publisher in PUBLISHERS:
            url = addresses[publisher]
            response = fetched[publisher][url]
            key = (profile, publisher)
            try:
                if response.get("error"):
                    raise Unavailable(response["error"], status=response["status"])
                raw, receipt = clients[publisher].get(url)
                observed[key] = normalize_guide(raw, receipt, publisher, profile, url)
            except (OSError, ValueError, Unavailable) as exc:
                gaps.append({"profile": profile, "publisher": publisher, "url": url,
                             "http_status": response["status"], "reason": str(exc)})
    return observed, gaps


def review_changes(verified: dict, observed: dict, gaps: list[dict]) -> dict:
    prior = {(page["profile"], page["publisher"]): page for page in verified["guides"]}
    known_gaps = {(row["profile"], row["publisher"], row["url"], row["http_status"])
                  for row in verified.get("gaps", [])}
    changed, retained = [], []
    for key, guide in observed.items():
        before = prior.get(key, {})
        changes = [field for field in ("url", "author", "revision", "article_digest") if before.get(field) != guide[field]]
        if changes:
            changed.append({"profile": key[0], "publisher": key[1], "url": guide["url"], "fields": changes,
                            "previous_revision": before.get("revision"), "revision": guide["revision"]})
    for gap in gaps:
        key = (gap["profile"], gap["publisher"])
        if key in prior:
            retained.append({**gap, "verified_revision": prior[key]["revision"]})
        elif (*key, gap["url"], gap["http_status"]) not in known_gaps:
            retained.append(gap)
    return {"parsed": len(observed), "changed": changed, "retained": retained,
            "verified": len(prior), "gaps": gaps}


def weekly_refresh(root: Path, directory: Path, *, online: bool) -> dict:
    roster = load_json(root / MANIFEST)["enhancement_guide_sources"]
    verified = load_json(root / SNAPSHOT)
    observed, gaps = collection(roster, directory / "cache" / "enhancement-guides", online=online)
    report = review_changes(verified, observed, gaps)
    write_json(directory / "enhancement-intake.json", report)
    if report["changed"]:
        candidate = {(page["profile"], page["publisher"]): page for page in verified["guides"]}
        candidate.update(observed)
        write_json(directory / "enhancement-candidate.json", {
            **verified, "guides": [candidate[key] for key in sorted(candidate)], "gaps": gaps,
        })
    return report


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bis-cache", type=Path, help="Archived Forever Wowhead equipment guide responses")
    parser.add_argument("--state-dir", required=True, type=Path)
    parser.add_argument("--online", action="store_true")
    args = parser.parse_args(argv)
    if args.bis_cache:
        roster, crosscheck = seed_from_equipment(args.bis_cache)
        args.state_dir.mkdir(parents=True, exist_ok=True)
        observed, gaps = collection(roster, args.state_dir, online=args.online)
        write_json(args.state_dir / "normalized-enhancement-guides.json", {
            "version": 1, "guides": list(observed.values()), "equipment_crosscheck": crosscheck, "gaps": gaps,
        })
        write_json(args.state_dir / "enhancement-roster.json", roster)
        print(f"{len(observed)} normalized guides, {len(gaps)} unresolved responses.")
        return int(any(gap["publisher"] == "Wowhead" for gap in gaps))
    report = weekly_refresh(ROOT, args.state_dir, online=args.online)
    print(f"{report['parsed']} normalized guides, {len(report['changed'])} changed, "
          f"{len(report['retained'])} retained dispositions.")
    return int(bool(report["changed"]))


if __name__ == "__main__":
    raise SystemExit(main())
