"""An exact comparison is evidence for review only. Missing records never justify exclusions."""
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from tools import forever_leveling_requirements as requirements


class LevelingRequirements(unittest.TestCase):
    def test_above_scope_requires_compatible_evidence(self):
        def read(observation, *facts):
            entry = dict(name="Shoulders", affected=dict(slots=["Shoulder"], levels=[40, 41, 42]))
            return requirements.classify(dict(observations=facts), entry, observation, "old")

        match = ("Shoulders", 3, 43, -1, 3)
        self.assertEqual(read(match), "above_affected_levels")
        self.assertEqual(read(match, dict(client_build="superseded", required_level=1)), "above_affected_levels")
        self.assertEqual(read(match, dict(required_level=41)), "requirement_review")
        self.assertEqual(read(match, dict(client_build="old", required_level=0)), "requirement_review")
        self.assertEqual(read(("Shoulders", 3, 42, -1, 3)), "needs_access_or_equipment_review")
        self.assertEqual(read(("Shoulders", 3, 0, -1, 3)), "no_positive_minimum")
        self.assertEqual(read(("Shoulders", 3, 43, -1, 1)), "slot_review")
        self.assertEqual(read(("Other", 3, 43, -1, 3)), "identity_review")
        self.assertEqual(read(None), "no_current_requirement")

    def test_one_export_cannot_be_counted_twice(self):
        with TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "export.sqlite").touch()
            (root / "pin.json").write_text('{"inputs":{"client_export":{}}}', encoding="utf8")
            with self.assertRaisesRegex(ValueError, "two independent"):
                requirements.reconcile(root, root, root / "pin.json")
            (root / "index.json").write_text('{"source":{"build":"other"}}', encoding="utf8")
            with self.assertRaisesRegex(ValueError, "does not match"):
                requirements.observations(root, dict(build="pin"))
