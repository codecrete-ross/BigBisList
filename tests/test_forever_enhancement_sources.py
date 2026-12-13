from hashlib import sha256
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

from tools.forever_enhancement_sources import MANIFEST, SNAPSHOT, normalize_guide, review_changes, weekly_refresh
from tools.forever_refresh_http import write_json
from tools.project import load_json


URL = "https://www.wowhead.com/forever/guide/classes/paladin/protection/enchants-consumables-pve-tank"


def response(note: str, *, flavor: str = "Forever") -> bytes:
    return f"""<script type="application/ld+json">{{
      "@type":"Article","articleSection":"{flavor}","url":"{URL}","headline":"Protection Paladin",
      "author":{{"name":"Test Author"}},"dateModified":"2026-12-04"
    }}</script>
    <div class="guide-content"><noscript>
    <h2>Best Enchants</h2>
    <table>
      <tr><td>Slot</td><td>Type</td><td>Enchants</td><td>Alternatives</td></tr>
      <tr><td>Shield</td><td>Defensive</td>
        <td><a href="/forever/spell=20017">Greater Stamina</a></td><td></td></tr>
      <tr><td>Offensive</td><td><a href="/forever/item=12645">Thorium Shield Spike</a></td>
        <td><a href="/forever/item=7967">Mithril Shield Spike</a></td></tr>
    </table>
    <p>{note}</p>
    </noscript></div>""".encode()


def normalize(raw: bytes) -> dict:
    return normalize_guide(raw, {"source_content_digest": sha256(raw).hexdigest()}, "Wowhead", "Paladin/Protection", URL)


class EnhancementSourcesTest(unittest.TestCase):
    def test_records_offensive_and_defensive_claims_in_separate_rows(self):
        page = normalize(response("Shield spikes are useful on multiple targets."))
        table = page["sections"][1]["tables"][0]
        self.assertEqual(page["author"], "Test Author")
        self.assertEqual(table["columns"], ["Slot", "Type", "Enchants", "Alternatives"])
        defensive, offensive = table["rows"]
        self.assertEqual(defensive[1]["label"], "Defensive")
        self.assertEqual(defensive[2]["links"][0]["type"], "spell")
        self.assertEqual(offensive[0]["label"], "Offensive")
        self.assertEqual([cell["links"][0]["id"] for cell in offensive[1:]], [12645, 7967])

    def test_rejects_wrong_flavor_and_digest(self):
        raw = response("", flavor="Burning Crusade")
        with self.assertRaisesRegex(ValueError, "Forever"):
            normalize(raw)
        with self.assertRaisesRegex(ValueError, "SHA-256"):
            normalize_guide(raw, {"source_content_digest": "bad"}, "Wowhead", "Paladin/Protection", URL)

    def test_disclosure_change_requires_review_even_with_same_items(self):
        approved = normalize(response("Spend the charm while preparing for the encounter."))
        observed = normalize(response("Save the charm for the final phase of the encounter."))
        report = review_changes({"guides": [approved]}, {("Paladin/Protection", "Wowhead"): observed}, [])
        self.assertEqual(report["changed"][0]["fields"], ["article_digest"])

    def test_unavailable_source_retains_verified_revision(self):
        approved = normalize(response("Shield option."))
        gap = {"profile": "Paladin/Protection", "publisher": "Wowhead", "url": URL, "http_status": 503,
               "reason": "Unavailable"}
        report = review_changes({"guides": [approved]}, {}, [gap])
        self.assertEqual(report["retained"], [{**gap, "verified_revision": "2026-12-04"}])
        self.assertEqual(report["changed"], [])

    def test_weekly_candidate_keeps_previous_rows_for_a_failed_publisher(self):
        approved = normalize(response("Earlier guidance."))
        observed = normalize(response("Updated guidance."))
        method = {**approved, "publisher": "Method", "url": "https://www.method.gg/example"}
        gap = {"profile": "Paladin/Protection", "publisher": "Method", "url": method["url"],
               "http_status": 503, "reason": "Unavailable"}
        with TemporaryDirectory() as temporary:
            root = Path(temporary)
            work = root / "repository"
            (work / MANIFEST).parent.mkdir(parents=True)
            (work / SNAPSHOT).parent.mkdir(parents=True)
            write_json(work / MANIFEST, {"enhancement_guide_sources": {}})
            snapshot = {"guides": [approved, method], "equipment_crosscheck": {"equipment": {}}}
            write_json(work / SNAPSHOT, snapshot)
            with patch("tools.forever_enhancement_sources.collection",
                       return_value=({("Paladin/Protection", "Wowhead"): observed}, [gap])):
                report = weekly_refresh(work, root, online=True)
            candidate = load_json(root / "enhancement-candidate.json")
            self.assertEqual(len(report["changed"]), 1)
            self.assertEqual(candidate["guides"], [method, observed])
            self.assertEqual(candidate["equipment_crosscheck"], snapshot["equipment_crosscheck"])
            self.assertEqual(load_json(work / SNAPSHOT), snapshot)
