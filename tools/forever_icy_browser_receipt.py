"""Qualify Icy Veins article and link captures when direct HTTPS is unavailable."""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
from hashlib import sha256
import json
from pathlib import Path
import re

from tools.forever_guide_sources import SNAPSHOT
from tools.forever_published_gear import ITEM_LINK, digest, icy_article_matches, icy_article_text_digest, qualify_icy_source
from tools.forever_refresh_http import write_json
from tools.project import ROOT, load_json


ARTICLE_START = 198


def read_article(directory: Path, index: int, url: str) -> dict:
    lines, refs, conflicts, totals, urls, crawl_labels = {}, set(), set(), set(), set(), set()
    receipts = []
    for path in sorted(directory.glob(f"{index:02d}-*.web.txt")):
        raw = path.read_bytes()
        body = raw.decode("utf-8").replace("\r\n", "\n")
        receipts.append({"path": path.name, "sha256": sha256(raw).hexdigest()})
        urls.update(json.loads(match[1])["ref_id"] for match in re.finditer(r"Source: open\((\{[^\n]*?\})\);", body))
        refs.update(re.findall(r"\ue200cite\ue202([^\ue201]+)\ue201", body))
        totals.update(int(value) for value in re.findall(r"Total lines: (\d+)", body))
        crawl_labels.update(re.findall(r"Crawled: ([^;]+);", body))
        for match in re.finditer(r"^L(\d+): ?(.*)$", body, re.M):
            number, line = int(match[1]), match[2]
            if number in lines and lines[number] != line:
                conflicts.add(number)
            lines[number] = line
    if len(totals) != 1 or urls != {url} or not refs:
        raise ValueError(f"Icy Veins capture does not establish the original page {url}")
    end = next(iter(totals))
    wanted = range(ARTICLE_START, end)
    article = {number: lines[number] for number in wanted if number in lines}
    return {"article_start": ARTICLE_START, "article_end": end - 1,
            "current_article_digest": digest(sorted(article.items())),
            "article_text_digest": icy_article_text_digest(article),
            "current_files": receipts, "current_source_refs": sorted(refs), "crawl_labels": sorted(crawl_labels),
            "missing_current_lines": [number for number in wanted if number not in lines],
            "current_conflicts": sorted(conflicts)}


def observed_links(page: dict, observations: dict, identifiers: set[int]) -> list[dict]:
    if observations.get("article_digest") != page["current_article_digest"]:
        raise ValueError("Link observations reference a different article")
    records = []
    for identifier in sorted(identifiers):
        observed = observations["links"][str(identifier)]
        if observed.get("source_ref") not in page["current_source_refs"]:
            raise ValueError(f"Link {identifier} has no matching original page reference")
        target = observed.get("final_url") or observed["requested_url"]
        header = observed["header"]
        request = re.search(r"Source: click\((\{[^\n]*?\})\)", header)
        if request:
            provenance = json.loads(request[1]) == {"ref_id": observed["source_ref"], "id": identifier} and target in header
        else:
            provenance = observed.get("fetch_status") != "resolved" and f"Failed to fetch {target}:" in header
        match = ITEM_LINK.search(target)
        records.append({"source_link_id": identifier, "observed_target": target, "current_item_id": int(match[1]) if match else None,
                        "final_url": observed.get("final_url"), "provenance_valid": provenance,
                        "destination_status": observed.get("fetch_status")})
    return records


def qualify(directory: Path, checked_day: str, *, root: Path = ROOT) -> dict:
    expected = {}
    for source in load_json(root / SNAPSHOT)["sources"]:
        if source["publisher"] == "Icy Veins":
            expected.setdefault(source["url"], []).append(source)
    inventory = {row["url"]: row["index"] for row in load_json(directory / "inventory.json")}
    if inventory.keys() != expected.keys() or len(set(inventory.values())) != len(inventory):
        raise ValueError("The browser capture does not cover the complete Icy Veins roster")
    links = load_json(directory / "link-observations.json")
    result = {"format": 1, "checked_at": datetime.now(timezone.utc).isoformat(), "checked_day": checked_day,
              "method": "public_web_tool_open_and_click", "origin_http_verified": False, "pages": {}}
    for url, sources in expected.items():
        page = read_article(directory, inventory[url], url)
        page["article_status"] = "identical" if all(icy_article_matches(row, page) for row in sources) else "changed"
        ids = {claim["source_link_id"] for row in sources for claim in row["claims"]}
        records = observed_links(page, links["pages"][url], ids)
        page["link_results"] = records
        page["destination_fetches_unresolved"] = sum(not row["final_url"] for row in records)
        result["pages"][url] = page
        for source in sources:
            qualify_icy_source(source, result, checked_day)
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--capture-dir", required=True, type=Path)
    parser.add_argument("--date", required=True)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    result = qualify(args.capture_dir, args.date)
    write_json(args.output, result)
    print(f"Verified {len(result['pages'])} Icy Veins articles and their originating recommendations.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
