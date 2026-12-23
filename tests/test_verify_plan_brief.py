"""Check the planning request before dispatch and against the returned recipient."""

import hashlib
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from tools import verify_plan_brief as brief


class PlanBriefTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.approved = self.root / "verbatim.md"
        self.approved.write_bytes(b"# Main\n\n[UI](page:page_abc)\n\n# UI\n\nShow equipped rank.\n")
        self.request = self.root / "request.txt"
        self.picture = self.root / "screen.png"
        self.picture.write_bytes(b"private example")
        self.request.write_bytes(f"See {self.picture}\n".encode() + self.approved.read_bytes())
        self.pages = self.root / "pages.json"
        self.snapshot = [
            {"title": "Main", "page_id": "page_main", "blocks": [{"markdown": "[UI](page:page_abc)"}]},
            {"title": "UI", "page_id": "page_abc", "blocks": [{"markdown": "Show equipped rank."}]},
        ]
        self.pages.write_text(json.dumps(self.snapshot), encoding="utf-8")

    def check(self, **kwargs):
        return brief.check(self.request, [self.approved], pages=self.pages, **kwargs)

    def test_full_text_and_readable_reference_without_copying_private_content(self):
        record = self.check(references=[self.picture])
        self.assertEqual(record["blocks"], 2)
        self.assertEqual(record["prompt_sha256"], hashlib.sha256(self.request.read_bytes()).hexdigest())
        self.assertEqual(record["references"], [hashlib.sha256(self.picture.read_bytes()).hexdigest()])
        self.assertNotIn("Show equipped", json.dumps(record))
        self.assertIsNone(record["recipient"])

    def test_summary_link_or_edited_requirement_cannot_replace_text(self):
        for value in (b"[UI](page:page_abc)", self.approved.read_bytes()[:-3],
                      self.approved.read_bytes().replace(b"rank", b"level")):
            self.request.write_bytes(value)
            with self.subTest(value=value), self.assertRaisesRegex(ValueError, "verbatim"):
                self.check()

    def test_missing_linked_page_even_if_prompt_matches_incomplete_archive(self):
        self.pages.write_text(json.dumps(self.snapshot[:1]), encoding="utf-8")
        self.approved.write_bytes(b"# Main\n\n[UI](page:page_abc)\n")
        with self.assertRaisesRegex(ValueError, "linked"):
            self.check()

    def test_line_endings_are_part_of_the_approved_document(self):
        self.request.write_bytes(self.request.read_bytes().replace(b"\n", b"\r\n"))
        with self.assertRaisesRegex(ValueError, "verbatim"):
            self.check()

    def test_snapshot_drift(self):
        self.snapshot[1]["blocks"][0]["markdown"] = "Show rating."
        self.pages.write_text(json.dumps(self.snapshot), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "snapshot"):
            self.check()

    def test_all_separate_specs_and_later_instructions_required(self):
        decision = self.root / "decision.md"
        decision.write_bytes(b"Wait for design approval.")
        with self.assertRaisesRegex(ValueError, "verbatim"):
            brief.check(self.request, [self.approved, decision])
        self.request.write_bytes(self.request.read_bytes() + decision.read_bytes())
        self.assertEqual(len(brief.check(self.request, [self.approved, decision])["documents"]), 2)
        decision.write_bytes(b" ")
        with self.assertRaises(ValueError):
            brief.check(self.request, [self.approved, decision])

    def test_missing_empty_and_unmentioned_reference(self):
        with self.assertRaises(OSError):
            self.check(references=[self.root / "missing.png"])
        self.picture.write_bytes(b"")
        with self.assertRaises(ValueError):
            self.check(references=[self.picture])
        self.picture.write_bytes(b"image")
        self.request.write_bytes(self.approved.read_bytes())
        with self.assertRaises(ValueError):
            self.check(references=[self.picture])

    @patch.object(brief, "owner", return_value="assigned")
    def test_recipient_must_match_index(self, lookup):
        with self.assertRaisesRegex(ValueError, "recipient"):
            self.check(plan="39", delivered_to="different")
        self.assertEqual(self.check(plan="39", delivered_to="assigned")["recipient"], "assigned")
        lookup.assert_called_with("39")
        with self.assertRaises(ValueError):
            self.check(plan="39")
