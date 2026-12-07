"""Collect the publisher inputs for Forever endgame BiS coverage."""
from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
from pathlib import Path

from tools.forever_refresh_http import RefreshHTTP, Unavailable, write_json
from tools.project import ROOT, load_json


CANONICAL = Path("data/canonical/forever")
SNAPSHOT = Path("data/raw/forever-guides/recommendations.json")
REVIEW = CANONICAL / "published_gear.json"
PUBLISHED_GUIDE = "Wowhead"
PUBLISHERS = (PUBLISHED_GUIDE, "Icy Veins", "Method")


def sources(root: Path = ROOT) -> dict[str, dict[str, str]]:
    directory = root / CANONICAL
    roster = {f"{cls['name']}/{spec['name']}" for cls in load_json(directory / "classes.json")["classes"]
              for spec in cls["specs"]}
    manifest = load_json(directory / "scrape_manifest.json")
    wowhead = {f"{row['class']}/{row['spec']}": row["url"] for row in manifest["sources"]
               if row.get("data_family") == "bis_lists" and "/guide/classes/" in row["url"]
               and "/bis-gear" in row["url"]}
    profiles = load_json(directory / "stat_advice_review.json")["profiles"]
    if wowhead.keys() != roster or not roster <= profiles.keys():
        raise ValueError("Endgame guide sources do not cover the Forever roster")
    result = {}
    for key in sorted(roster):
        cls, spec = key.split("/")
        priority = profiles[key]["priority"]
        slug = f"{spec.replace(' ', '-')}-{cls}".lower()
        result[key] = {
            "Wowhead": wowhead[key],
            "Icy Veins": priority["icy_veins"]["url"].replace("stat-priority", "gear-best-in-slot"),
            "Method": priority.get("method", {}).get(
                "url", f"https://www.method.gg/wow-forever/class-guides/{slug}/bis-gear-and-stats"),
        }
    return result


def publisher_directory(directory: Path, publisher: str) -> Path:
    return directory / publisher.lower().replace(" ", "-")


def fetch_publisher(directory: Path, publisher: str, urls: list[str], online: bool,
                    previous: dict) -> dict:
    client = RefreshHTTP(publisher_directory(directory, publisher), online=online, user_agent="Mozilla/5.0")
    fetched = {}
    for url in urls:
        try:
            _, receipt = client.get(url)
            fetched[url] = dict(receipt)
        except Unavailable as exc:
            # A genuine publisher 404 is a candidate coverage gap. The review
            # still needs to approve it, and a later recovery reopens the review.
            if not online and previous.get(url, {}).get("status") == 404:
                fetched[url] = previous[url]
            else:
                fetched[url] = {"source_url": url, "status": exc.status, "error": str(exc),
                                "retry_at": exc.retry_at}
    return fetched


def fetch_guides(directory: Path, *, online: bool, root: Path = ROOT) -> dict:
    directory.mkdir(parents=True, exist_ok=True)
    path = directory / "fetch.json"
    previous = load_json(path).get("publishers", {}) if path.is_file() else {}
    roster = sources(root)
    results = {}
    with ThreadPoolExecutor(max_workers=len(PUBLISHERS)) as pool:
        pending = {
            publisher: pool.submit(fetch_publisher, directory, publisher,
                                   sorted({row[publisher] for row in roster.values()}),
                                   online, previous.get(publisher, {}))
            for publisher in PUBLISHERS
        }
        for publisher, job in pending.items():
            results[publisher] = job.result()
    report = {"online": online, "checked_at": datetime.now(timezone.utc).isoformat(), "publishers": results}
    write_json(path, report)
    return report


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--state-dir", type=Path, required=True)
    parser.add_argument("--online", action="store_true")
    args = parser.parse_args()
    results = fetch_guides(args.state_dir, online=args.online)
    failed = False
    for publisher, records in results["publishers"].items():
        good = sum(record["status"] in (200, 304, 404) for record in records.values())
        print(f"{publisher}: {good}/{len(records)} publisher responses")
        failed |= good != len(records)
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
