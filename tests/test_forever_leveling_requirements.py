"""An exact comparison is evidence for review only. Missing records never justify exclusions."""
from contextlib import closing
from pathlib import Path
import sqlite3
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

    def test_armor_scope_uses_only_real_cells_and_keeps_access_separate(self):
        def cell(spec, level, race=1):
            return "Paladin", spec, race, "Alliance", "Shoulder", level, "unreviewed_availability"

        gaps = {cell("Protection", 39): {1}, cell("Protection", 40): {1, 2},
                cell("Protection", 40, 3): {2}, cell("Holy", 41): {1}, cell("Protection", 42): set()}
        scope = requirements.armor_scopes(gaps)
        self.assertEqual(scope[1], {"Mail": 1, "Plate": 1, "any": 1})
        self.assertEqual(scope[2], {"Plate": 2})
        current = ("Shoulders", 3, 18, -1, 3, 4, 3)
        facts = [dict(kind="client_metadata", client_build="old", armor_type="Plate"),
                 dict(kind="item", armor_type="Mail")]
        resolve = requirements.armor_assessment
        self.assertEqual(resolve(scope[1], current, facts, "reviewed", "needs_access_or_equipment_review"),
                         "matches_some_scopes")
        self.assertEqual(resolve(scope[2], current, facts, "reviewed", "needs_access_or_equipment_review"),
                         "outside_recommended_armor")
        self.assertEqual(resolve({"Mail": 3}, current, facts, "reviewed", "needs_access_or_equipment_review"),
                         "matches_all_scopes")
        self.assertEqual(resolve(scope[2], current, facts, "old", "needs_access_or_equipment_review"),
                         "armor_conflict")
        for missing in (None, (*current[:5], 2, 3), (*current[:5], 4, 0)):
            self.assertEqual(resolve(scope[2], missing, facts, "reviewed", "needs_access_or_equipment_review"),
                             "unverified_armor")
        for status in ("slot_review", "identity_review", "no_current_requirement"):
            self.assertEqual(resolve(scope[2], current, facts, "reviewed", status), "unverified_armor")
        self.assertEqual(resolve({}, current, facts, "reviewed", "needs_access_or_equipment_review"),
                         "no_reopened_scope")

    def test_matching_equip_levels_do_not_hide_an_armor_disagreement(self):
        with TemporaryDirectory() as folder:
            root = Path(folder)
            pin = root / "pin.json"
            pin.write_text('{"inputs":{"client_export":{}}}', encoding="utf8")
            for name, subclass in (("first", 3), ("second", 4)):
                path = root / name
                path.mkdir()
                (path / "index.json").write_text('{"source":{}}', encoding="utf8")
                with closing(sqlite3.connect(path / "export.sqlite")) as db:
                    db.executescript("""
                        CREATE TABLE Item (ID, InventoryType, ClassID, SubclassID);
                        CREATE TABLE ItemSparse (ID, InventoryType, Display_lang, RequiredLevel, AllowableClass, AllowableRace,
                            RequiredSkill, RequiredSkillRank, RequiredAbility, RequiredHoliday, RequiredPVPMedal, RequiredPVPRank);
                        INSERT INTO ItemSparse VALUES (1, 3, 'Shoulders', 40, -1, '[-1,-1]', 0, 0, 0, 0, 0, 0);
                    """)
                    db.execute("INSERT INTO Item VALUES (1, 3, 4, ?)", (subclass,))
                    db.commit()
            with self.assertRaisesRegex(ValueError, "requirements differ"):
                requirements.reconcile(root / "first", root / "second", pin)

    def test_missing_slot_inventory_uses_only_exact_class_and_route_leads(self):
        cells = {("Paladin", "Protection", 1, "Alliance", "Feet", level, "unreviewed_availability"): set()
                 for level in (40, 41)}
        cells[("Warrior", "Protection", 2, "Horde", "Feet", 41, "unreviewed_availability")] = set()
        cells[("Warrior", "Protection", 2, "Horde", "Feet", 42, "unreviewed_availability")] = {15}
        guide = dict(fields=["id", "name", "slot", "level", "armor_type", "classes", "race_ids"],
                     items=[[i, "Boots", "Feet", 40, "Plate", None, None] for i in range(1, 6)])
        source = dict(type="drop", confidence="reviewed", side="Alliance", eligibility={"min_level":41})
        routes = {"routes":[dict(items=[1, 2, 3, 4], source=source)]}
        facts = {i: ("Boots", 8, 40, -1, 8, 4, 4) for i in (1, 5)}
        facts.update({2: ("Other", 8, 40, -1, 8, 4, 4), 3: ("Boots", 8, 40, -1, 8, 4, 3),
                      4: ("Boots", 8, 40, 1, 8, 4, 4)})
        facts = {key: (*row, "[-1,-1]", 0, 0, 0, 0, 0, 0) for key, row in facts.items()}
        names = {1:"Human", 2:"Orc"}
        result = requirements.missing_inventory_leads(cells, {}, guide, routes, facts, names)
        self.assertEqual(result["cells"], 3)
        self.assertEqual(result["cells_with_leads"], 1)
        self.assertEqual(result["lead_cells_by_item"], {1:1})
        self.assertEqual(result["without_leads"], {"Feet":2})
        self.assertEqual(requirements.missing_inventory_leads(
            cells, {"Feet":[40,41]}, guide, routes, facts, names)["cells"], 0)
        self.assertEqual(requirements.missing_inventory_leads(
            cells, {}, guide, routes, facts, {})["cells_with_leads"], 0)

    def test_reopened_candidates_need_a_matching_cell_mask_and_complete_access_path(self):
        cells = {("Warrior", "Protection", race, "Alliance", "Shoulder", level, "unreviewed_availability"): {1, 2, 3, 4, 5}
                 for race in (1, 95, 96) for level in (40, 41)}
        guide = dict(fields=["id", "name", "slot", "level", "armor_type", "classes", "race_ids"],
                     items=[[i, "Armor", "Shoulder", 40, "Plate", None, None] for i in range(1, 7)])
        base = dict(type="drop", confidence="reviewed", side="Both", eligibility={"min_level": 40})
        later = dict(base, eligibility={"min_level": 41})
        routes = {"routes": [dict(items=[1, 2, 3, 4, 6], source=later),
                             dict(items=[5], source=dict(base, side="Horde")),
                             dict(items=[5], source=dict(later, eligibility={"min_level": 42})),
                             dict(items=[1], source=dict(base, confidence="reported"))]}
        # Race 95 is in the high word. An unreadable mask and a skill gate cannot be ignored.
        fact = ("Armor", 3, 40, -1, 3, 4, 4)
        facts = {key: (*fact, "[0,1]", 0, 0, 0, 0, 0, 0) for key in range(1, 7)}
        facts[2] = (*fact, "[1]", 0, 0, 0, 0, 0, 0)
        facts[3] = (*fact, "[-1,-1]", 186, 100, 0, 0, 0, 0)
        facts[4] = (*fact, "[true,0]", 0, 0, 0, 0, 0, 0)
        result = requirements.armor_route_leads(cells, guide, routes, facts, {1: "Human", 95: "A", 96: "B"})
        self.assertEqual(result["cells"], 6)
        self.assertEqual(result["lead_cells_by_item"], {1: 1})
        matches = [r for r in result["review"] if r["leads"]]
        self.assertEqual(matches[0]["scope"][2:6], (95, "Alliance", "Shoulder", 41))
        self.assertEqual(matches[0]["route_indexes"], {1: [0]})
        self.assertEqual(result["without_leads"], {"Shoulder": 5})
        self.assertEqual(result["sources"], {0: later})
        self.assertEqual(result["equipment"], {1: dict(name="Armor", level=40, slot="Shoulder", armor_type="Plate")})
        self.assertIsNone(requirements.race_mask("[4294967296,0]"))
        self.assertIsNone(requirements.race_mask(None))
        self.assertEqual(requirements.race_mask("[-1,-1]"), (1 << 64) - 1)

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
