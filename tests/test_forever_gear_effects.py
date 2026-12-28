"""Qualify item mechanics independently of published pick order."""

from hashlib import sha256
from io import BytesIO
import json
import math
from pathlib import Path
from struct import pack
import subprocess
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

from tests.test_addon_runtime_lua import find_lua51
from tools.forever_effect_benchmarks import preset
from tools.forever_effect_rankings import published_comparisons
from tools.forever import digest
from tools.forever_gear_effect_coverage import already_priced, evidence_leads, flat_spell_stats, item_clauses
from tools.forever_gear_effect_index import (
    INDEX, capture_hotfix, check_upstream, compare_indexes, enchant_payload, item_payload, read_archived_check, set_payload, verify_capture,
)
from tools.forever_item_effects import attach_rules, catalog_coverage
from tools.forever_reviewed_gear_effects import LEDGER, reviewed_enchants, reviewed_item_rules, validate
from tools.forever_scoring import set_buff_stats, swap_score
from tools.forever_weekly import effect_review_blocked
from tools.generate_lua import lua_value
from tools.project import ADDON_DIR, ROOT, dataset_json, load_json


class GearEffectTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.items = {row["id"]: row for row in dataset_json("forever", "comparison_item_stats")["items"]}
        cls.index = load_json(INDEX)
        cls.ledger = load_json(LEDGER)

    def item(self, identifier):
        item = self.items[identifier]
        return {**item, **attach_rules(item)}

    def lua_run(self, code):
        lua = find_lua51()
        if not lua:
            self.skipTest("Lua 5.1 executable unavailable")
        result = subprocess.run([lua, "-"], input=code, cwd=ADDON_DIR, encoding="utf-8",
                                capture_output=True, timeout=120)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_deathbone_thresholds_are_exact_and_surge_is_not_permanent(self):
        payload = set_payload(self.index, "124")
        self.assertEqual(payload["members"], [14620, 14621, 14622, 14623, 14624])
        self.assertNotIn(228000, payload["members"])
        self.assertEqual({r["Threshold"]: r["SpellID"] for r in payload["definition"]["bonuses"]},
                         {2: 7516, 3: 1299743, 4: 18676, 5: 1213289})
        trigger = payload["spells"]["1299743"]
        self.assertEqual(trigger["effects"][0]["EffectTriggerSpell"], 1299746)
        proc, = trigger["proc"]
        self.assertEqual((proc["ProcTypeMask_0"], proc["ProcChance"], proc["ProcCategoryRecovery"]),
                         (40, 15, 60000))
        buff = payload["spells"]["1299746"]
        self.assertEqual({(v["EffectAura"], v["EffectBasePointsF"]) for v in buff["effects"]},
                         {(13, 70), (135, 70)})
        durations = {v["ID"]: v["Duration"] for v in payload["durations"]}
        self.assertEqual(durations[buff["misc"][0]["DurationIndex"]], 10000)
        for build in (71139, 71309, 71346, 71619):
            with self.subTest(build=build):
                self.lua_run(f'local build = {build}\n' + r"""
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "Forever", tostring(build) end
H.load("forever", false)
local scorer, rating = BigBiSList.ForeverScoring, BigBiSList.ForeverGearRating
local chest = assert(rating:GetPublishedFacts("14624"))
local set = assert(chest.effect_set)
assert(chest.armor_type=="Plate" and chest.level==56 and chest.stats.armor==637)
assert(chest.stats.stamina==16 and chest.stats.intellect==11 and chest.stats.defense==17)
local other = assert(rating:GetPublishedFacts("228000"))
assert(other.id ~= chest.id and other.effect_set ~= set and not (other.stats and other.stats.armor==637))
local slots = {6, 8, 10, 7, 5}
local gear = {}
-- Zero each item's own contribution to isolate the set in the normal scorer.
local weights = {defense=1, arcane_resistance=1, fire_resistance=1, frost_resistance=1,
    nature_resistance=1, shadow_resistance=1, expertise=1, spell_power=1, healing_power=1}
local function check(n)
    local expected = (n>=2 and 3 or 0) + (n>=4 and 25 or 0) + (n>=5 and build>=71346 and 2 or 0)
    local score = scorer.ScoreLoadout(gear, weights, {}, {}, {}, 1, 60)
    assert(score==expected, n.." pieces yielded "..tostring(score).." vs "..expected)
end
for index, slot in ipairs(slots) do
    local piece = assert(rating:GetPublishedFacts(tostring(14619+index)))
    assert(piece.effect_set == set)
    gear[slot] = scorer:ReferenceItem(piece, {})
    check(index)
end
local chestCopy = gear[5]
gear[5] = scorer:ReferenceItem(other, {})
check(4)
gear[5] = chestCopy
for index=5,2,-1 do gear[slots[index]]=nil; check(index-1) end
for _, bonus in ipairs(set.bonuses) do
    if bonus.pieces==3 then assert(not bonus.stats and bonus.reason:find("Deathbone Surge")) end
    if bonus.pieces==5 and build<71346 then assert(not bonus.stats and bonus.reason) end
end
""")

    def test_armor_supplement_preserves_known_facts_and_rejects_identity_drift(self):
        from tools.forever_comparison import supplement_armor
        review = dataset_json("forever", "guide_item_reviews")["armor_review"]
        proof = next(r for r in review["observations"] if r["id"] == 14624)
        subset = dict(review, observations=[proof])
        original = dict(id=14624, name="Deathbone Chestplate", level=56, slot="Chest",
                        armor_type="Plate", quality="rare", stats={"defense": 17})
        items = {"14624": original.copy(), "228000": dict(original, id=228000)}
        supplement_armor(items, subset, self.index)
        self.assertEqual(items["14624"]["stats"], {"defense": 17, "armor": 637})
        self.assertEqual(items["228000"]["stats"], {"defense": 17})
        for delta in (dict(variant_id="14624:12"), dict(id=228000), dict(has_random_stats=True),
                      dict(level=60), dict(stats={"armor": 1})):
            with self.subTest(delta=delta), self.assertRaisesRegex(ValueError, "Conflicting Forever armor"):
                supplement_armor({"14624": dict(original, **delta)}, subset, self.index)
        for change in (dict(push=-1), dict(build="1.60.1.71037"), dict(observations=[proof, proof]),
                       dict(observations=[dict(proof, tooltip=proof["tooltip"].replace("14624", "228000"))])):
            with self.subTest(fields=list(change)), self.assertRaises(ValueError):
                supplement_armor({}, dict(subset, **change), self.index)

    def test_loadout_totals_and_detailed_talent_evidence_agree(self):
        self.lua_run(r'''
local H = dofile("tests/lua_ui_harness.lua")
H.load("forever")
local scorer = BigBiSList.ForeverScoring
local gear = { [11] = {stats = {strength = 10, spell_power = 2}} }
local weights = {strength = 2, spell_power = 3}
local operations = {
    {entry = 1, kind = "scale", stats = {"strength"}, factors = {.5}},
    {entry = 2, kind = "add", stats = {"spell_power"}, factors = {100}, min_level = 55},
    {entry = 3, kind = "convert", from_stat = "strength", stats = {"spell_power"}, factors = {.1}},
}
local ranks, scenario = {[1] = 1, [2] = 1, [3] = 1}, {caps = {strength = 12}}
local plain, changes = scorer.ScoreLoadout(gear, weights, operations, ranks, scenario, nil, 54)
assert(plain == 34.5 and changes[1] == 4 and changes[2] == nil and changes[3] == 4.5)
local evidence = {caps = {}, derived = {}}
local detailed, details, _, _, contributions = scorer.ScoreLoadout(
    gear, weights, operations, ranks, scenario, nil, 54, true, evidence)
assert(detailed == plain and details[1] == 4 and details[2] == nil and details[3] == 4.5)
assert(contributions.strength == 24 and contributions.spell_power == 10.5)
assert(evidence.caps.strength.minimum == 15 and evidence.caps.strength.maximum == 15)
local conversion = assert(evidence.derived["strength/spell_power"])
assert(conversion.amount == 1.5 and conversion.points == 4.5)
local unchanged, unchangedDetails = scorer.ScoreLoadout(
    gear, weights, operations, {[2] = 1}, scenario, nil, 54)
assert(unchanged == 26 and next(unchangedDetails) == nil)
''')

    def test_packaged_quiver_swaps(self):
        for build in ("71139", "71309", "71346", "71427", "71619"):
            with self.subTest(build=build):
                self.lua_run(f'arg = {{"", "{build}"}}; dofile("tests/replay_forever_quivers.lua")')

    def test_packaged_temporary_weapon_enchants(self):
        for build in ("71139", "71309", "71346", "71427", "71619"):
            with self.subTest(build=build):
                self.lua_run(f'arg = {{"", "{build}"}}; dofile("tests/replay_forever_temporary_enchants.lua")')

    def test_packaged_applied_weapon_stats(self):
        for build in ("71139", "71309", "71346", "71427", "71619"):
            for spec in ("fire", "holy", "combat"):
                with self.subTest(build=build, spec=spec):
                    self.lua_run(f'arg = {{"{spec}", "", "{build}"}}; dofile("tests/replay_forever_applied_weapon_stats.lua")')

    def test_packaged_client_compatibility(self):
        version = load_json(ROOT / "docs/internal/forever-api-builds.json")["live"]["build"]
        build = int(version.rsplit(".", 1)[-1])
        self.lua_run(f'assert(loadfile("tests/replay_forever_client_compatibility.lua"))({build})')

    def test_hidden_or_additional_locked_rows_require_a_fresh_review(self):
        source = self.index["source"]
        for missing in ([], source["locked_rows"] + source["locked_rows"][:1]):
            with self.assertRaisesRegex(ValueError, "inaccessible Forever rows"):
                validate({**self.index, "source": {**source, "locked_rows": missing}}, self.ledger, self.ledger["build"])

    def test_live_oil_must_preserve_the_archived_graph_and_match_the_new_coefficient(self):
        from copy import deepcopy
        candidate = deepcopy(self.ledger)
        oil = candidate["enchants"]["25"]
        oil["build_overrides"]["1.60.1.71619"]["spell_power_coefficient"] = .56
        with self.assertRaisesRegex(ValueError, "damage and scaling rows"):
            validate(self.index, candidate, candidate["build"])
        oil["rule"]["temporary_weapon"]["spell_power_coefficient"] = 0
        with self.assertRaisesRegex(ValueError, "historical oil"):
            validate(self.index, candidate, candidate["build"])

    def test_live_set_binding_cannot_be_replaced_by_historical_spell(self):
        original = self.ledger["sets"]["1667"]
        wrong = {**original["previous_binding"], "builds": [71427]}
        sets = {**self.ledger["sets"], "1667": {**original, "previous_binding": wrong}}
        with self.assertRaisesRegex(ValueError, "historical set compatibility"):
            validate(self.index, {**self.ledger, "sets": sets}, self.ledger["build"])

    def test_older_effect_build_requires_the_unchanged_review_scope(self):
        older = "1.60.1.71139"
        compatibility = self.ledger["compatible_builds"]
        bad_proof = {**compatibility[older], "scope_sha256": "0" * 64}
        with self.assertRaisesRegex(ValueError, "compatibility for Forever"):
            validate(self.index, {**self.ledger, "compatible_builds": {**compatibility, older: bad_proof}},
                     self.ledger["build"])

    def test_temporary_stat_enchants_reject_other_amounts_masks_and_items(self):
        entries = reviewed_enchants()
        for enchant, item, stats in (
            ("2627", 20750, {"spell_power": 24}),
            ("2628", 20749, {"spell_power": 36, "spell_crit_percent": 1}),
            ("2629", 20748, {"mp5": 15, "healing_power": 30}),
            ("1643", 12404, {"weapon_damage": 8}),
            ("1703", 12643, {"weapon_damage": 8}),
        ):
            with self.subTest(enchant=enchant):
                self.assertEqual(entries[enchant]["stats"], stats)
                self.assertEqual(self.ledger["enchants"][enchant]["item_ids"], [item])
        oil = self.ledger["enchants"]["2628"]
        changed = self.ledger | {"enchants": self.ledger["enchants"] | {
            "2628": oil | {"rule": oil["rule"] | {"stats": {"spell_power": 36, "spell_crit_percent": 2}}},
        }}
        with self.assertRaisesRegex(ValueError, "amounts differ"):
            validate(self.index, changed, self.ledger["build"])
        stone = self.ledger["enchants"]["1703"]
        changed = self.ledger | {"enchants": self.ledger["enchants"] | {
            "1703": stone | {"rule": stone["rule"] | {"temporary_weapon":
                stone["rule"]["temporary_weapon"] | {"subclass_mask": 33219}}},
        }}
        with self.assertRaisesRegex(ValueError, "weapon mask differs"):
            validate(self.index, changed, self.ledger["build"])
        bindings = self.index["temporary_enchant_items"]
        alias, = bindings["2628"]
        changed = self.index | {"temporary_enchant_items": bindings | {"2628": [alias | {"item_id": 20750}]}}
        with self.assertRaisesRegex(ValueError, "Consumable application changed.*2628"):
            validate(changed, self.ledger, self.ledger["build"])

    def test_same_build_temporary_application_changes_reach_affected_rankings(self):
        applied = self.index["temporary_enchant_items"]
        binding, = applied["2627"]
        after = self.index | {"temporary_enchant_items": applied | {
            "2627": [binding | {"item_effect_id": binding["item_effect_id"] + 1}],
        }}
        guides = {"sources": [{"profile": "Mage/Fire", "publisher": "Wowhead",
                               "claims": [{"item": 18534, "enchants": [binding["application_spell_id"]]}], "outfits": []}]}
        report = compare_indexes(self.index, after, guides)
        self.assertEqual(report["affected_enchants"], ["2627"])
        self.assertEqual(report["affected_rankings"], [{"profile": "Mage/Fire", "publisher": "Wowhead", "items": ["18534"]}])
        before = {key: value for key, value in self.index.items() if key != "temporary_enchant_items"}
        self.assertEqual(compare_indexes(before, self.index, guides)["affected_enchants"], [])

    def test_temporary_oil_rejects_changed_client_amount_or_enchant(self):
        for identifier, spell, chance, amount in (("25", 350026, 0.15, 67.5), ("26", 350025, 0.10, 41.5)):
            rule = reviewed_enchants()[identifier]
            self.assertEqual((rule["spell_id"], rule["chance"], rule["amount"]), (spell, chance, amount))
            source = self.ledger["enchants"][identifier]
            for field, value, message in (("chance", 0.5, "declared rate"),
                                          ("amount", 100, "capped Forever range"),
                                          ("spell_id", 116, "child spell changed")):
                entry = {**source, "rule": {**source["rule"], field: value}}
                ledger = {**self.ledger, "enchants": {**self.ledger["enchants"], identifier: entry}}
                with self.subTest(enchant=identifier, field=field), self.assertRaisesRegex(ValueError, message):
                    validate(self.index, ledger, self.ledger["build"])

    def test_quiver_uses_the_bound_spell_and_weapon_mask(self):
        rule, = reviewed_item_rules({"id": 19319})
        self.assertEqual((rule["spell_id"], rule["haste_percent"], rule["weapon_types"]),
                         (29414, 15, ["Bow", "Crossbow"]))
        self.assertFalse(reviewed_item_rules({"id": 19319, "name": "Harpy Hide Quiver", "variant_id": "19319:1"}))
        self.assertFalse(reviewed_item_rules({"id": 12654, "name": "Harpy Hide Quiver"}))
        coverage = catalog_coverage({
            "item_fields": ["effects", "effect_rules"],
            "items": {"19319": [[rule["label"]], [rule]]},
            "effect_gaps": {},
        })
        self.assertEqual(coverage["by_mechanic"], {"ranged_container_haste": {"item_mechanics": 1}})
        self.assertNotIn("19319", coverage["items_requiring_context_or_evidence"])
        for field, value in (("weapon_mask", 8), ("weapon_types", ["Gun"]), ("haste_percent", 14)):
            replacement = self.ledger["items"]["19319"]
            ledger = {**self.ledger, "items": {**self.ledger["items"], "19319": {
                **replacement, "rule": {**replacement["rule"], field: value},
            }}}
            with self.subTest(field=field), self.assertRaisesRegex(ValueError, "[Rr]anged container"):
                validate(self.index, ledger, self.ledger["build"])

    def test_study_build_attaches_to_the_referenced_count(self):
        study = """# Proc sweep

- Game build: 1.60.1.70425 to 1.60.1.70938

## Felstriker (12590)
- Count: §Count of the late reports
- Proc: 16551

## Similar dagger (12591)
- Count: §Count of the early reports
- Proc: 16551

## Ambiguous dagger (12592)
- Proc: 16551

## Unavailable sample (12593)
- Count: §Count of the missing reports
- Proc: 16551

## Count of the late reports
- Game build: 1.60.1.70938 to 1.60.1.71139 by report date;
  hotfixes were not recorded for each player

## Count of the early reports
- Game build: 1.60.1.70938

## Duplicate count reference (12594)
- Count: §Count of the duplicate reports
- Proc: 16551

## Count of the duplicate reports
- Game build: 1.60.1.70938

## Count of the duplicate reports
- Game build: 1.60.1.71139
"""
        items = {str(id): {"declarations_needing_review": [{"spell": 16551}], "runtime_effect_gaps": [],
                           "client_set": None} for id in range(12590, 12595)}
        with TemporaryDirectory() as tmp:
            directory = Path(tmp)
            path = directory / "EV-test-sweep.md"
            for label, newline in (("LF", b"\n"), ("CRLF", b"\r\n")):
                with self.subTest(newline=label):
                    content = study.encode("utf-8").replace(b"\n", newline)
                    path.write_bytes(content)
                    result = evidence_leads(directory, items)["matches_requiring_clause_review"]
                    late, = result["12590"]
                    self.assertEqual(late["study"], path.name)
                    self.assertEqual((late["section_line"], late["build_line"]), (5, 21))
                    self.assertEqual(late["sample_section"], "Count of the late reports")
                    self.assertEqual(
                        late["build_note"],
                        "- Game build: 1.60.1.70938 to 1.60.1.71139 by report date; "
                        "hotfixes were not recorded for each player",
                    )
                    early, = result["12591"]
                    self.assertEqual((early["section_line"], early["build_line"]), (9, 25))
                    self.assertEqual(early["build_note"], "- Game build: 1.60.1.70938")
                    digests = {lead["digest"] for leads in result.values() for lead in leads}
                    self.assertEqual(digests, {sha256(content).hexdigest()})
                    for identifier in ("12592", "12593", "12594"):
                        unresolved, = result[identifier]
                        self.assertFalse({"build_note", "build_line", "sample_section"}.intersection(unresolved))

    def test_exact_build_variant_and_child_binding(self):
        valid = self.item(12583)["effect_rules"][0]
        self.assertEqual((valid["spell_id"], valid["review"] is not None), (16549, True))
        self.assertEqual(reviewed_item_rules({**self.items[12583], "variant_id": "12583:561"}), [])
        self.assertEqual(reviewed_item_rules({**self.items[12583], "id": 9425}), [])
        self.assertEqual(reviewed_item_rules({**self.items[12583], "effect_leads": ["chance on hit: 10373 Fatal Wound"]}), [])
        self.assertEqual(self.index["spells"]["10373"]["name"], self.index["spells"]["16549"]["name"])
        with self.assertRaisesRegex(ValueError, "absent from the Forever export"):
            # The Forever simulator registers a Felsteel spike from TBC. Its exact ID is absent in wowf.
            enchant_payload(self.index, "2714")
        with self.assertRaisesRegex(ValueError, "exact Forever client build"):
            validate({**self.index, "source": {**self.index["source"], "product": "wow_anniversary"}},
                     self.ledger, self.ledger["build"])
        with self.assertRaisesRegex(ValueError, "exact Forever client build"):
            validate(self.index, self.ledger, "1.60.1.79999")
        sources = self.ledger["sources"]
        incorrect = {**sources, "felstriker-rate": sources["felstriker-rate"].replace(
            "c8d9a05d12182fd242e508ae3cf77c05e05cfb4b", "80ce9523e3dc583d0b8c6ce7d1409f23b2ea07e1")}
        with self.assertRaisesRegex(ValueError, "registered Forever revision"):
            validate(self.index, {**self.ledger, "sources": incorrect}, self.ledger["build"])
        # The pinned Forever simulator prices 23686 at 1 PPM using a TBC carryover.
        # Its valid item and child spell declarations do not validate that rate.
        carried = {"item_effect_id": 101796, "trigger_type": 1, "status": "bounded",
                   "client_digest": digest(item_payload(self.index, "19289", 101796)), "evidence": ["client"],
                   "rule": {"label": "Equip: Lightning Strike", "spell_id": 23686, "child_spell_id": 23687, "ppm": 1},
                   "rate_evidence": {"product": "wow_burning_crusade", "kind": "tbc-carryover", "source": "client"}}
        wrong = {**self.ledger, "items": {**self.ledger["items"], "19289": carried}}
        with self.assertRaisesRegex(ValueError, "activation rule requires Forever"):
            validate(self.index, wrong, self.ledger["build"])
        carried["rate_evidence"] = {"product": "wowf", "kind": "client_declaration", "source": "client"}
        with self.assertRaisesRegex(ValueError, "does not declare the reviewed activation rate"):
            validate(self.index, wrong, self.ledger["build"])
        hidden = self.ledger["items"]["19289"]
        injected = {**hidden, "rule": {**hidden["rule"], "ppm": 1}}
        with self.assertRaisesRegex(ValueError, "requires an undisclosed Forever rate"):
            validate(self.index, {**self.ledger, "items": {**self.ledger["items"], "19289": injected}}, self.ledger["build"])
        child = self.index["spells"]["1318930"]
        changed = {**self.index, "spells": {**self.index["spells"], "1318930": {**child, "effects": []}}}
        with self.assertRaisesRegex(ValueError, "child spell changed.*22268"):
            validate(changed, self.ledger, self.ledger["build"])
        changed = {**changed, "source": {**changed["source"], "push_list_sha256": "1" * 64}}
        guides = {"sources": [{"profile": "Mage/Frost", "publisher": "Wowhead",
                               "claims": [{"item": 22268}], "outfits": []}]}
        report = compare_indexes(self.index, changed, guides)
        self.assertEqual(report["before"], report["after"])
        self.assertTrue(report["hotfixes_changed"])
        self.assertIn(1318931, report["changed_spells"])
        self.assertIn("22268", report["affected_items"])
        self.assertNotIn("11815", report["affected_items"])
        self.assertEqual(report["affected_rankings"], [{"profile": "Mage/Frost", "publisher": "Wowhead", "items": ["22268"]}])

    def test_weekly_flags_new_hotfix_content_at_the_same_build(self):
        outer = self.index["source"]
        newest = {"version": outer["build"], "forever": outer["tool_revision"]}
        with patch("tools.forever_gear_effect_index.urlopen", side_effect=[
            BytesIO(json.dumps({"sha": "a" * 40}).encode()), BytesIO(json.dumps(newest).encode()),
            BytesIO(b"114670 5\n114675 1\n"),
        ]):
            report = check_upstream(self.index)
        self.assertFalse(report["changed_build"])
        self.assertTrue(report["changed_hotfixes"])
        self.assertTrue(effect_review_blocked({"gear_effect_index": report}))

    def test_clause_audit_distinguishes_on_use_metadata_from_a_proc(self):
        def families(item):
            return {clause["family"]: clause for clause in item_clauses(
                self.index, self.index["items"][item], self.ledger["items"].get(item))}

        breath = families("13965")
        self.assertEqual(breath["personal cooldown"]["declared_ms"], 300000)
        self.assertEqual(breath["shared cooldown"]["declared_ms"], 20000)
        self.assertNotIn("proc rate", breath)
        self.assertEqual(families("19289")["proc rate"]["status"], "missing evidence")
        self.assertEqual(families("12590")["eligible events"]["status"], "bounded estimate")
        self.assertEqual(families("12590")["proc rate"]["rate_inputs"]["ppm"], 0.5)
        self.assertEqual(families("12590")["proc rate"]["rate_evidence"]["source"], "felstriker-rate")
        self.assertEqual(families("1728")["proc rate"]["status"], "missing evidence")
        self.assertEqual(families("1728")["proc rate"]["rate_inputs"], {"rate_model": "unknown_per_minute"})
        self.assertEqual(families("1728")["direct damage"]["status"], "verified value")

    def test_flat_stat_proof_requires_an_exact_witness_without_adding_points(self):
        stats, rows = flat_spell_stats(self.index, 14047)
        self.assertEqual(stats, {"spell_power": 23})
        self.assertEqual(rows, {691957, 691958})
        self.assertEqual(flat_spell_stats(self.index, 7511), ({"defense": 1}, {685629}))
        self.assertEqual(flat_spell_stats(self.index, 7597), ({"physical_crit_percent": 1}, {685822}))
        self.assertEqual(flat_spell_stats(self.index, 23570), ({}, set()))
        self.assertEqual(flat_spell_stats(self.index, 16551), ({}, set()))
        spell = self.index["spells"]["14047"]
        changed = {**self.index, "spells": {**self.index["spells"],
                   "14047": {**spell, "aura_restrictions": [{"ID": 1}]}}}
        self.assertEqual(flat_spell_stats(changed, 14047), ({}, set()))
        with_class_mask = [{**row, "EffectSpellClassMask_3": 1} for row in spell["effects"]]
        changed["spells"]["14047"] = {**spell, "effects": with_class_mask}
        self.assertEqual(flat_spell_stats(changed, 14047), ({}, set()))
        fake = {"ID": 1, "SpellID": 14047, "TriggerType": 1, "PlayerConditionID": 0, "ChrSpecializationID": 0}
        indexed = {**self.index, "item_effects": {"1": fake}}
        item = {"effects": [[100, 1]]}
        facts = {"effect_leads": ["equip: 14047 Increase Spell Dam 23"],
                 "effect_stats": [{"raw_text": "Equip: Increases magical damage and healing.",
                                   "spell_id": 14047, "stats": stats}]}
        self.assertEqual(already_priced(indexed, item, facts, stats), {1: rows})
        self.assertEqual(already_priced(indexed, item, facts, {"spell_power": 22}), {})
        self.assertEqual(already_priced(indexed, item, {**facts, "effect_leads": ["equip: 9344 Same name"]}, stats), {})

    def test_published_effect_gap_compares_exact_scored_picks_in_the_same_scope(self):
        guides = {"sources": [
            {"publisher": "Wowhead", "profile": "Rogue/Combat", "claims": [
                {"item": 1728, "phase": "PR", "slot": "Main Hand"},
                {"item": 2244, "phase": "PR", "slot": "Main Hand"},
                {"item": 12590, "phase": "PR", "slot": "Off Hand"},
            ]},
            {"publisher": "Wowhead", "profile": "Rogue/Subtlety", "claims": [
                {"item": 1728, "phase": "PR", "slot": "Main Hand"},
                {"item": 279259, "phase": "PR", "slot": "Main Hand"},
            ]},
        ]}

        def placements(runtime, cases, lua):
            return "pack", {f"{case['id']}/Alliance/Human": {
                "status": "ranked", "score": {1728: "100", 2244: "105", 279259: "110", 12590: "115"}[case["item"]],
                "rank": "2", "confidence": "conditional" if case["item"] == 1728 else ""
            } for case in cases}

        with patch("tools.forever_effect_rankings.replay_placements", side_effect=placements):
            result = published_comparisons({"1728", "12590"}, guides, Path("."))
        self.assertEqual(result["items_without_a_scored_authored_comparison"], ["12590"])
        self.assertEqual([(row["alternative"], row["signed_gap_to_alternative"]) for row in result["comparisons"]],
                         [(2244, 5), (279259, 10)])

    def test_packaged_felstriker_refresh_and_same_swing_order(self):
        self.lua_run(r'''
local H = dofile("tests/lua_ui_harness.lua")
H.load("forever", false)
local scorer, rating = BigBiSList.ForeverScoring, BigBiSList.ForeverGearRating
local facts = assert(rating:GetPublishedFacts("12590"))
local item = scorer:ReferenceItem(facts, facts.stats)
local rule = assert(item.effect_rules[1])
assert(rule.spell_id == 16551 and rule.ppm == .5 and rule.duration == 3)
local function hit(time, kind, position, outcome, damage, roll, canCrit)
    return {time=time, kind=kind, position=position, outcome=outcome, damage=damage, proc_roll=roll, can_crit=canCrit}
end
local events = {
    hit(0, "ranged", 17, "hit", 100, 0),
    hit(0, "white", 16, "hit", 100, 0),
    hit(0, "white", 17, "miss", 100, 0),
    hit(1, "white", 17, "hit", 100, .02),
    hit(1, "windfury", 16, "hit", 100),
    hit(1.5, "white", 17, "hit", 100, .013),
    hit(1.5, "windfury", 16, "miss", 20),
    hit(1.5, "extra_swing", 16, "hit", 30),
    hit(1.5, "periodic", 17, "hit", 100),
    hit(2, "special", 17, "hit", 30),
    hit(2, "white", 17, "miss", 15, nil, false),
    hit(2, "white", 17, "dodge", 100),
    hit(4.5, "white", 17, "miss", 100),
}
local scenario = {effect_benchmark={index=2, melee=1, physical=1},
    gear_effect_events={[16551]={attacks=events, seconds=5}}}
local function score()
    return scorer.ScoreLoadout({[17]=item}, {proc_dps=1}, {}, {}, scenario, 1, 60)
end
assert(math.abs(score() - 115 / 5) < 1e-9)
scenario.proc_rate_bound = 1
assert(score() == 0, "The 0.013 roll must miss the low normalized bound on a 1.70 weapon")
scenario.proc_rate_bound = nil
events[#events - 2].proc_roll = 0
assert(math.abs(score() - 315 / 5) < 1e-9, "A rescued landed hit may refresh the window")
''')

    def test_packaged_weapon_enchants_follow_the_wielding_hand_and_crusader_stacks(self):
        self.lua_run(r'''
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "1.60.1", "71139", nil, 16001 end
H.load("forever", false)
local scorer, rating = BigBiSList.ForeverScoring, BigBiSList.ForeverGearRating
local function weapon(id, enchant)
    local facts = assert(rating:GetPublishedFacts(tostring(id)))
    local link = ("item:%d:%d"):format(id, enchant)
    local stats, uncertain, rules = scorer:GetExactStats(id, facts.stats, link)
    assert(not uncertain and (enchant == 0 or rules and rules[1].review))
    return scorer:ReferenceItem(facts, stats, rules)
end
local main, off = weapon(279259, 0), weapon(15806, 803)
local bench = {index=2, melee=1, magic=1, physical=1, useful_healing=.5}
local events = {eligible_weapon_hits_by_slot={[16]=100, [17]=0}}
local scenario = {effect_benchmark=bench, gear_effect_events=events}
local function score(gear, weights)
    return scorer.ScoreLoadout(gear, weights, {}, {}, scenario, 1, 60)
end
assert(score({[16]=main, [17]=off}, {proc_dps=1}) == 0)
events.eligible_weapon_hits_by_slot[17] = 10
events.landed_white_weapon_procs_by_slot = {[17]=2, [16]=20}
local expectedRolls = 12 * off.stats.weapon_speed * 6 / 60
assert(math.abs(score({[16]=main, [17]=off}, {proc_dps=1}) - 40 * expectedRolls / 60) < 1e-9)
scenario.form_min_level, scenario.form_attack_period = 20, 1
assert(score({[16]=main, [17]=off}, {proc_dps=1}) == 0)
scenario.form_attack_period = nil

main, off = weapon(279259, 1900), weapon(15806, 1900)
local mainRate = 100 * .95 * main.stats.weapon_speed / 60
local offRate = 10 * .95 * off.stats.weapon_speed / 60
local strength = 100 * (2 - math.exp(-15 * mainRate / 60) - math.exp(-15 * offRate / 60))
local healing = 100 * .5 * (mainRate + offRate) / 60
local flat = (main.stats.strength or 0) + (off.stats.strength or 0)
assert(math.abs(score({[16]=main, [17]=off}, {strength=1, proc_hps=1}) - flat - strength - healing) < 1e-9)
off = weapon(15806, 1898)
local lifeRate = 10 * 4 * off.stats.weapon_speed / 60
assert(math.abs(score({[17]=off}, {proc_hps=1, proc_dps=1}) - 45 * lifeRate / 60) < 1e-9)
''')

    def test_packaged_druid_set_counts_exact_mixed_variants_and_scopes_resource_events(self):
        self.lua_run(r'''
local H = dofile("tests/lua_ui_harness.lua")
H.load("forever", false)
local scorer, rating = BigBiSList.ForeverScoring, BigBiSList.ForeverGearRating
local set
local function piece(id)
    local f = assert(rating:GetPublishedFacts(tostring(id)))
    return scorer:ReferenceItem(f, f.stats)
end
local gear = {[1]=piece(226773), [3]=piece(226785), [5]=piece(226795), [6]=piece(226797)}
set = assert(gear[1].effect_set)
assert(set.review and set == gear[3].effect_set and set == gear[5].effect_set and set == gear[6].effect_set)
local old = piece(22106)
assert(old.effect_set ~= set, "The legacy item set must keep its own membership")
local observation = {casts={
    {spell_id=8936, costs_mana=true, per_minute=20, seconds=2},
    {spell_id=768, costs_mana=true, per_minute=100},
    {spell_id=5221, damaging=true, weapon_ability=true, per_minute=100},
    {spell_id=5209, per_minute=100},
}, landed_white_swings=30, landed_incoming_white_swings=30}
local scenario = {effect_benchmark={index=2, melee=1, struck=1, role="melee"},
    form_min_level=20, form_attack_period=1, gear_effect_events={[450608]=observation}}
local function score()
    return scorer.ScoreLoadout(gear, {mp5=1, energy_per_minute=1, rage_per_minute=1}, {}, {}, scenario, 1, 60)
end
local starter = (gear[1].stats.mp5 or 0) + (gear[3].stats.mp5 or 0) + (gear[5].stats.mp5 or 0)
local legacy = gear[6]
gear[6] = old
assert(math.abs(score() - starter - (old.stats.mp5 or 0) - 8) < 1e-9)
gear[6] = legacy
local flat = starter + (legacy.stats.mp5 or 0) + 8
local mana = 200 * 20 * 2 / 60 / 12
assert(math.abs(score() - flat - mana - 10) < 1e-9)
scenario.form_attack_period = 2.5
assert(math.abs(score() - flat - mana - 10) < 1e-9)
observation.landed_incoming_white_swings = 0
assert(math.abs(score() - flat - mana) < 1e-9)
scenario.form_attack_period, scenario.fight_seconds = 1, 2
assert(math.abs(score() - flat - mana - 1) < 1e-9)
''')

    def test_packaged_linked_damage_guardian_and_charge_rules(self):
        self.lua_run(r'''
local H = dofile("tests/lua_ui_harness.lua")
H.load("forever", false)
local scorer, rating = BigBiSList.ForeverScoring, BigBiSList.ForeverGearRating
local function item(id)
    local facts = assert(rating:GetPublishedFacts(tostring(id)))
    return scorer:ReferenceItem(facts, facts.stats)
end
local bench = {index=2, role="melee", class="Warrior", melee=1, physical=1, magic=1, periodic_fraction=1, useful_healing=1}
local scenario = {effect_benchmark=bench, gear_effect_events={}}
local function score(gear, weights)
    return scorer.ScoreLoadout(gear, weights, {}, {}, scenario, 1, 60)
end
local ice = item(13952)
local frost = {}
for _, rule in ipairs(ice.effect_rules) do frost[rule.spell_id] = rule end
assert(frost[1298413].child_spell_id == 1298414 and frost[1298416].ppm == 2)
local speed = ice.stats.weapon_speed
scenario.gear_effect_events.eligible_weapon_hits_by_slot = {[16]=60 / speed}
scenario.gear_effect_events[1298413] = {melee_crit_fraction=.25}
assert(math.abs(score({[16]=ice}, {proc_dps=1}) - (40.7 * 1.25 / speed + 105 * 2 / 60)) < 1e-9)
local bolts = item(1728)
assert(bolts.effect_rules[1].spell_id == 1300753 and not bolts.effect_rules[1].ppm)

local fist = item(10804)
assert(fist.effect_rules[1].spell_id == 18084 and fist.effect_rules[1].leech and not next(fist.missing_effects or {}))
bench.useful_healing = .25
scenario.gear_effect_events.eligible_weapon_hits_by_slot = {[16]=0,[17]=60 / fist.stats.weapon_speed}
local drain = 56 * 3.05 / 60
assert(math.abs(score({[17]=fist}, {proc_dps=1, proc_hps=1}) - drain * 1.25) < 1e-9)
assert(score({[16]=fist}, {proc_dps=1, proc_hps=1}) == 0)
bench.useful_healing = 1

local girdle, shield = item(276742), item(1203)
assert(girdle.effect_rules[1].spell_id == 1308777 and not next(girdle.missing_effects or {}))
scenario.gear_effect_events.blocks, scenario.blockable_attackers = 10, 2
assert(math.abs(score({[6]=girdle, [17]=shield}, {proc_dps=1}) - 25 * 10 / 60) < 1e-9)
assert(score({[6]=girdle}, {proc_dps=1}) == 0)
scenario.no_blocks = true
assert(score({[6]=girdle, [17]=shield}, {proc_dps=1}) == 0)
scenario.no_blocks, scenario.gear_effect_events.blocks, scenario.blockable_attackers = nil, nil, nil

local dragon = item(10847)
local draconic = dragon.effect_rules[1]
assert(draconic.guardian_spells[1] == 9591 and draconic.cooldown == 45)
scenario.gear_effect_events.eligible_weapon_hits_by_slot[16] = 60 / dragon.stats.weapon_speed
scenario.enemy_level_delta = -3
local summoned = 4.5 / (1 + 4.5 * 45 / 60)
local dragonDps = (2.94 * 83 * (1 - .7 * (1 - .746)) + 249.7 * 2.31) * summoned / 60
assert(math.abs(score({[16]=dragon}, {proc_dps=1}) - dragonDps) < 1e-9)
scenario.fight_seconds = 15
assert(math.abs(score({[16]=dragon}, {proc_dps=1}) - dragonDps * .5) < 1e-9)

local shahram = item(12592)
assert(#shahram.effect_rules[1].guardian_spells == 6)
scenario.gear_effect_events.eligible_weapon_hits_by_slot[16] = 60 / shahram.stats.weapon_speed
scenario.gear_effect_events[16602] = {party_size=5}
scenario.fight_seconds, scenario.effect_target_count = nil, 4
assert(math.abs(score({[16]=shahram}, {proc_dps=1}) - 125 * .35 * 4 / 60) < 1e-9)
assert(math.abs(score({[16]=shahram}, {party_mp5=1}) - 50 * 4 * .1 * 4 / 12) < 1e-9)
scenario.gear_effect_events[16602].party_size = 1
assert(score({[16]=shahram}, {party_mp5=1}) == 0)
scenario.fight_seconds = 2
assert(score({[16]=shahram}, {proc_dps=1, party_mp5=1}) == 0)

local analyzer = item(272438)
local rule = assert(analyzer.effect_rules[1])
assert(rule.cooldown == 360 and rule.shared_cooldown == 20 and rule.duration == 20)
scenario.fight_seconds = nil
scenario.gear_effect_events[1291101] = {hits={
    {time=2, kind="dot", critical=true}, {time=3, kind="wave", critical=true},
    {time=4, kind="missile"}, {time=6, kind="missile", critical=true}, {time=7, kind="direct", critical=true},
}}
local flatCrit = analyzer.stats.crit_percent or 0
assert(math.abs(score({[13]=analyzer}, {crit_percent=1}) - flatCrit - rule.rates[2] * 6 * 5 / 60) < 1e-9)
scenario.gear_effect_events[1291101].hits[4].critical = false
assert(math.abs(score({[13]=analyzer}, {crit_percent=1}) - flatCrit - rule.rates[2] * 7 * 5 / 60) < 1e-9)

local darkness = item(17780)
assert(darkness.effect_rules[1].child_spell_id == 27860)
bench.magic = 0
scenario.gear_effect_events.landed_harmful_casts = {
    {kind="instant", per_minute=6}, {kind="direct", per_minute=4, seconds=3},
    {kind="area_channel", per_minute=3, targets=4}, {kind="missile", per_minute=7},
    {kind="channel_start", per_minute=1}, {kind="debuff", per_minute=5},
    {kind="periodic", per_minute=100}, {kind="proc", per_minute=100}, {kind="wand", per_minute=100},
}
local casts = 19 * .045 + 4 * .09 + 3 * (1 - .97 ^ 4)
local rate = casts / (1 + casts * .1 / 60)
assert(math.abs(score({[16]=darkness}, {proc_dps=1, mp5=1}) - 104 * rate / 12) < 1e-9)
scenario.useful_mana = 0
assert(score({[16]=darkness}, {proc_dps=1, mp5=1}) == 0)
''')

    def test_packaged_exact_cast_ranged_and_creature_effects(self):
        self.lua_run(r'''
local H = dofile("tests/lua_ui_harness.lua")
H.load("forever", false)
local scorer, rating = BigBiSList.ForeverScoring, BigBiSList.ForeverGearRating
local function item(id)
    local facts = assert(rating:GetPublishedFacts(tostring(id)))
    return scorer:ReferenceItem(facts, facts.stats)
end
local bench = {index=2, role="caster", class="Druid", melee=1, ranged=0, casts=20,
    physical=1, magic=1, periodic_fraction=1, useful_healing=0}
local function score(gear, weights, settings)
    settings.effect_benchmark = bench
    return scorer.ScoreLoadout(gear, weights, {}, {}, settings, 1, 60)
end
local rod = item(18321)
assert(rod.stats.intellect == 5 and rod.stats.weapon_speed == 2.3 and rod.stats.dps == 25.87)
assert(rod.stats.spell_power == 68 and rod.stats.weapon_min_damage == 41 and rod.stats.weapon_max_damage == 78)
assert(#rod.effect_rules == 1 and not next(rod.missing_effects or {}) and not rod.unreadable_effects)
assert(rod.effect_rules[1].spell_id == 1302190 and rod.effect_rules[1].child_spell_id == 1302191)
local gear, mana = {[16]=rod}, {mp5=1, proc_dps=1}
local casts = {landed_harmful_casts={
    {kind="instant", per_minute=10}, {kind="direct", per_minute=5, seconds=3},
    {kind="debuff", spell_id=9907, per_minute=10}, {kind="debuff", spell_id=24977, per_minute=10},
    {kind="area_channel", spell_id=16914, per_minute=3, targets=4},
    {kind="direct", per_minute=400, landed=false}, {kind="pulse", per_minute=600},
    {kind="missile", per_minute=400}, {kind="periodic", per_minute=200}, {kind="heal", per_minute=100},
    {kind="melee", per_minute=200}, {kind="proc", per_minute=400},
}}
local ppm = .5 + .5 + .0975 + .3825 + .4
assert(math.abs(score(gear, mana, {gear_effect_events=casts}) - 4 * ppm) < 1e-9)
assert(math.abs(score(gear, mana, {gear_effect_events=casts, useful_mana=.5}) - 2 * ppm) < 1e-9)
assert(score(gear, mana, {gear_effect_events=casts, useful_mana=0}) == 0)
assert(score(gear, mana, {gear_effect_events={landed_harmful_casts={casts.landed_harmful_casts[7]}}}) == 0)
assert(score(gear, mana, {gear_effect_events=casts, proc_rate_bound=1}) < 4 * ppm)
assert(score(gear, mana, {gear_effect_events=casts, proc_rate_bound=2}) > 4 * ppm)
bench.class = "Paladin"
local points, _, applied = score(gear, mana, {gear_effect_events=casts})
assert(points == 0 and scorer:HasUnresolvedEffects(rod, applied[16]))

local dagger = item(19100)
assert(#dagger.effect_rules == 1 and dagger.effect_rules[1].spell_id == 23592 and not next(dagger.missing_effects or {}))
bench.class = "Rogue"
local damage = {proc_dps=1}
local events = {gear_effect_events={eligible_weapon_hits_by_slot={[16]=30,[17]=41}}}
local expected = 45 * 1.35 * 1.8 * 41 / 3600
assert(math.abs(score({[17]=dagger}, damage, events) - expected) < 1e-9)
assert(math.abs(score({[16]=dagger}, damage, events) - expected * 30 / 41) < 1e-9)
events.proc_rate_bound = 1
assert(score({[17]=dagger}, damage, events) < expected)
events.proc_rate_bound = 2
assert(score({[17]=dagger}, damage, events) > expected)
local flurry = item(871)
local main = {stats={weapon_min_damage=80, weapon_max_damage=120, weapon_speed=2.8}}
local swings = {extra_attack_power=140, gear_effect_events={eligible_weapon_hits_by_slot={[16]=0,[17]=40}}}
assert(flurry.effect_rules[1].spell_id == 18797 and #flurry.effect_rules == 1)
assert(math.abs(score({[16]=main,[17]=flurry}, damage, swings) - 128 * 1.75 / 60) < 1e-9)
local noPoints, _, flurryApplied = score({[16]=flurry,[17]=main}, damage, swings)
assert(noPoints == 0 and scorer:HasUnresolvedEffects(flurry, flurryApplied[16]))
bench.class = "Paladin"
points, _, applied = score({[17]=dagger}, damage, events)
assert(points == 0 and scorer:HasUnresolvedEffects(dagger, applied[17]))

local gun, blade = item(2099), item(2163)
assert(gun.effect_rules[1].spell_id == 29639 and gun.effect_rules[1].amount == 49)
assert(blade.effect_rules[1].spell_id == 18138 and blade.effect_rules[1].amount == 125)
bench.class, bench.ranged = "Hunter", .9
events = {gear_effect_events={eligible_weapon_hits=1000, eligible_ranged_hits=30}}
assert(math.abs(score({[18]=gun}, damage, events) - 49 * 4 * gun.stats.weapon_speed * 30 / 3600) < 1e-9)
events.gear_effect_events.eligible_weapon_hits_by_slot = {[18]=0}
assert(score({[18]=gun}, damage, events) == 0)
assert(math.abs(score({[18]=gun}, damage, {}) - 49 * 4 * .9 / 60) < 1e-9)
assert(math.abs(score({[17]=blade}, damage, {gear_effect_events={eligible_weapon_hits_by_slot={[17]=30}}})
    - 125 * blade.stats.weapon_speed * 30 / 3600) < 1e-9)

local seal, rune = item(13209), item(19812)
assert(seal.effect_rules[1].spell_id == 23930 and rune.effect_rules[1].spell_id == 24198)
local undead = {target_family="undead"}
assert(score({[13]=seal}, {attack_power=1, ranged_attack_power=1}, undead) == 78)
assert(score({[13]=seal}, {attack_power=1}, {target_family="humanoid"}) == 0)
assert(score({[13]=rune}, {spell_damage=1, healing_power=1}, undead) == 46)
assert(score({[13]=rune}, {spell_damage=1}, {}) == 0)
local rival = {id=90, stats={attack_power=60}}
local before, after = {[13]=rival}, {[13]=seal}
assert(scorer:ProcReversal(before, after, {attack_power=1}, {}, {}, {effect_benchmark=bench}, 1, 60, -60)
    == "Against Undead, the other setup wins.")
''')

    def test_python_cast_ranged_and_creature_effect_parity(self):
        bench = {**preset("caster", "pre_raid"), "class": "Druid", "magic": 1}
        events = {"landed_harmful_casts": [
            {"kind": "direct", "per_minute": 5, "seconds": 3, "targets": 3},
            {"kind": "debuff", "per_minute": 10, "spell_id": 9907},
            {"kind": "area_channel", "per_minute": 3, "targets": 4},
            {"kind": "direct", "per_minute": 999, "landed": False},
            {"kind": "missile", "per_minute": 999},
        ]}
        gear = {16: self.item(18321)}
        scenario = {"effect_benchmark": bench, "gear_effect_events": events, "useful_mana": 0.5}
        self.assertAlmostEqual(swap_score(gear, {"mp5": 1}, [], {}, scenario)[0], 2 * (1.5 + .0975 + .4))
        bench.update({"class": "Hunter", "ranged": 0})
        scenario["gear_effect_events"] = {"eligible_weapon_hits": 999, "eligible_ranged_hits": 30}
        self.assertAlmostEqual(swap_score({18: self.item(2099)}, {"proc_dps": 1}, [], {}, scenario)[0],
                               49 * 4 * 2.9 * 30 / 3600)
        scenario["target_family"] = "undead"
        weights = {"attack_power": 1, "ranged_attack_power": 1, "spell_damage": 1, "healing_power": 1}
        self.assertEqual(swap_score({13: self.item(13209)}, weights, [], {}, scenario)[0], 78)
        self.assertEqual(swap_score({13: self.item(19812)}, weights, [], {}, scenario)[0], 46)
        scenario["target_family"] = "dragonkin"
        self.assertEqual(swap_score({13: self.item(13209)}, weights, [], {}, scenario)[0], 0)
        self.assertEqual(swap_score({13: self.item(19812)}, weights, [], {}, scenario)[0], 0)

    def test_new_rules_reject_wrong_item_child_and_event_family(self):
        self.assertEqual(reviewed_item_rules({**self.items[19100], "id": 19099}), [])
        rod = self.ledger["items"]["18321"]
        wrong_rod = {**rod, "rule": {**rod["rule"], "child_spell_id": 1302190}}
        with self.assertRaisesRegex(ValueError, "exact Forever energize child"):
            validate(self.index, {**self.ledger, "items": {**self.ledger["items"], "18321": wrong_rod}}, self.ledger["build"])
        timed = self.ledger["set_timed_rules"]
        wrong_buff = {**timed["450626"], "child_spell_id": 27499}
        with self.assertRaisesRegex(ValueError, "Invalid timed spell binding"):
            validate(self.index, {**self.ledger, "set_timed_rules": {**timed, "450626": wrong_buff}}, self.ledger["build"])
        resources = self.ledger["set_resource_rules"]
        wrong_events = {**resources["450577"], "event": "paid_cast"}
        with self.assertRaisesRegex(ValueError, "Invalid Mana chance binding"):
            validate(self.index, {**self.ledger, "set_resource_rules": {**resources, "450577": wrong_events}}, self.ledger["build"])

    def test_packaged_timed_sets_use_exact_threshold_and_distinct_events(self):
        self.lua_run(r'''
local H = dofile("tests/lua_ui_harness.lua")
H.load("forever", false)
local scorer, rating = BigBiSList.ForeverScoring, BigBiSList.ForeverGearRating
local function item(id)
    local facts = assert(rating:GetPublishedFacts(tostring(id)))
    return scorer:ReferenceItem(facts, facts.stats)
end
local gear = {[1]=item(227002), [3]=item(227003), [5]=item(227004), [9]=item(227001),
    [16]={id=500, stats={weapon_speed=2.5}}}
local bench = {index=2, class="Shaman", melee=0, casts=0, helpful_casts=0, magic=1}
local settings = {effect_benchmark=bench}
local shadow, weights = gear[5], {spell_power=1}
local function score()
    return scorer.ScoreLoadout(gear, weights, {}, {}, settings, 1, 60)
end
local effects = {}
for _, bonus in ipairs(shadow.effect_set.bonuses) do effects[bonus.spell_id] = bonus end
assert(effects[450626].pieces == 4 and effects[450626].timed_rule.child_spell_id == 27775)
assert(effects[1302718].pieces == 5 and effects[1302718].reason and not effects[1302718].timed_rule)
local base = score()
local events = {landed_main_hand_swings=24, casts={
    {per_minute=20, costs_mana=true}, {per_minute=4, costs_mana=true, seconds=3},
    {per_minute=100}, {per_minute=100, costs_mana=true, weapon_ability=true},
}, windfury_hits=100, landed_off_hand_swings=100}
settings.gear_effect_events = {[450626]=events}
local gain = 65 * (1 - math.exp(-1.7 / 6))
assert(math.abs(score() - base - gain) < 1e-9)
settings.fight_seconds = 5
local hazard = 1.7 / 60
assert(math.abs(score() - base - 65 * (5 - (1 - math.exp(-hazard * 5)) / hazard) / 5) < 1e-9)
settings.fight_seconds = nil
gear[5] = item(16666)
local mixed = score()
settings.gear_effect_events = nil
assert(score() == mixed, "Legacy pieces must not cross a reissued threshold")
gear[5] = shadow
settings.gear_effect_events = {[450626]=events}
local boosted = score()
local prior = {}
for pos, piece in pairs(gear) do prior[pos] = piece end
prior[5] = {id=9000, stats={spell_power=30}}
local priorPoints = scorer.ScoreLoadout(prior, weights, {}, {}, settings, 1, 60)
local rivalPoints = boosted - priorPoints
prior[5].stats.spell_power = prior[5].stats.spell_power + rivalPoints - .25
local reversal = scorer:ProcReversal(prior, gear, weights, {}, {}, settings, 1, 60, .25)
assert(reversal == "When The Furious Storm procs less often, the other setup wins.")
local legacyShaman, legacyPaladin, reissuedPaladin = item(16666), item(16727), item(226989)
for _, facts in ipairs({legacyShaman, legacyPaladin, reissuedPaladin}) do
    local want = facts == reissuedPaladin and 4 or 5
    local child = facts == legacyShaman and 27775 or 27499
    for _, bonus in ipairs(facts.effect_set.bonuses) do
        if bonus.timed_rule then
            assert(bonus.pieces == want and bonus.timed_rule.child_spell_id == child)
            want = nil
            break
        end
    end
    assert(not want)
end

local function manaControl(class, spell, members, observations, expected)
    local gear = {}
    for position, identifier in pairs(members) do gear[position] = item(identifier) end
    local empty = observations.casts and {casts={}} or {auto_shots=0, landed_white_swings=0}
    local settings = {effect_benchmark={class=class}, gear_effect_events={[spell]=empty}}
    local weights = {mp5=1}
    local function score()
        return scorer.ScoreLoadout(gear, weights, {}, {}, settings, 1, 60)
    end
    local baseline = score()
    settings.gear_effect_events[spell] = observations
    assert(math.abs(score() - baseline - expected) < 1e-9)
    settings.useful_mana = 0
    assert(score() == baseline)
end
local spellcasts = {casts={{per_minute=12, costs_mana=true}, {per_minute=200},
    {per_minute=100, costs_mana=true, weapon_ability=true}}}
manaControl("Priest", 450576, {[1]=226947,[3]=226951,[5]=226945,[9]=226949}, spellcasts, 10)
manaControl("Mage", 450527, {[1]=226935,[3]=226936,[6]=226934,[9]=226929}, spellcasts, 10)
manaControl("Hunter", 450577, {[1]=226887,[5]=226886,[7]=226882,[10]=226883},
    {auto_shots=24, landed_white_swings=6, ranged_specials=300}, 25)
''')
        rule = self.ledger["set_timed_rules"]["450626"]
        spells = {"landed_main_hand_swings": 24, "casts": [
            {"per_minute": 20, "costs_mana": True}, {"per_minute": 4, "costs_mana": True, "seconds": 3},
            {"per_minute": 100, "costs_mana": False},
            {"per_minute": 100, "costs_mana": True, "weapon_ability": True},
        ]}
        scenario = {"effect_benchmark": {"class": "Shaman"}, "gear_effect_events": {450626: spells}}
        main_hand = {"stats": {"weapon_speed": 2.5}}
        self.assertAlmostEqual(set_buff_stats(rule, scenario, main_hand)["spell_power"], 65 * (1 - math.exp(-1.7 / 6)))
        scenario["effect_benchmark"]["class"] = "Paladin"
        self.assertEqual(set_buff_stats(rule, scenario, main_hand), {})

    def test_target_and_set_reversals_reach_owned_comparison(self):
        cases = [
            {"class": "Mage", "spec": "Fire", "id": 19812, "physical": "Trinket0", "slot": "Trinket",
             "worn": {13: 12930, 14: 13968, 16: 13964, 17: 11904}, "setting": "creature", "choice": "undead",
             "reason": "Against Undead", "grade": "BiS against Undead", "first": -15, "second": 31},
            {"class": "Priest", "spec": "Holy", "id": 226945, "physical": "Chest", "slot": "Chest",
             "worn": {1: 226947, 3: 226951, 5: 14154, 9: 226949}, "setting": "mana", "choice": "ample",
             "reason": "With ample Mana", "grade": "Good", "first": 23.263873, "second": -8.9427933},
        ]
        for case in cases:
            with self.subTest(item=case["id"]):
                self.lua_run("local case = " + lua_value(case) + r'''
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "1.60.1", "71139", nil, 16001 end
UnitLevel = function() return 60 end
UnitRace = function() return "Human", "Human", 1 end
UnitClass = function() return case.class, case.class:upper() end
UnitClassBase = function() return case.class:upper() end
UnitFactionGroup = function() return "Alliance" end
UnitGUID = function() return "Player-Conditional-Swap" end
for pos, id in pairs(case.worn) do H.equipped[tonumber(pos)] = id end
local ui = H.load("forever", false)
local addon, link = BigBiSList, "item:" .. case.id
local rating = addon.ForeverGearRating
addon.DetectPlayerSpec = function() return case.spec end
H.useReferenceTalents(case.class, case.spec)
addon:SetContentMode("endgame")
addon:SetSelection(case.class, case.spec, "PR", "By Slot")
addon:RefreshTooltipPlayerContext()
local candidate = assert(rating:GetTooltipItem(case.id, link))
local published = assert(rating:GetPublishedSituations(case.class, case.spec, "PR", case.id, link, nil, nil, case.slot))
assert(published.recommendation.grade == case.grade)
local owned = ui:BuildOwnedItems()
local function context()
    return assert(rating:GetContext(case.class, case.spec, "PR", 60, owned))
end
local beforeContext = context()
local function compare(current)
    return assert(rating:GetGuideSwap(current, candidate.facts, case.physical, case.slot, link))
end
local before = compare(beforeContext)
assert(math.abs(before.delta - case.first) < .00001)
assert(before.conditional and table.concat(rating:EffectComparisonLines(before), "\n"):find(case.reason, 1, true))
local hover = assert(rating:CompareTooltipItem(beforeContext, candidate, false, nil, true, {live=true, lookahead=false}))
assert(not rating:IsMeaningfulOwnedUpgrade(hover))
local row = {item_id=case.id, item_link=link, class=case.class, spec=case.spec,
    slot=case.slot, published_pick=published.recommendation}
local verdict = rating:GetGuideTargetVerdict(row, beforeContext, addon:GetTooltipPlayerContext(), owned)
assert(verdict.swap and not rating:PreparedOwnedLoss(row, verdict).all)
addon:SetEncounterAssumption(case.setting, case.choice)
addon:RefreshTooltipPlayerContext()
local after = compare(context())
assert(math.abs(after.delta - case.second) < .00001)
assert(before.delta * after.delta < 0 and after.conditional)
''')

    def test_weekly_capture_retries_and_verifies_without_a_network(self):
        source = self.index["source"]
        state = {"version": source["build"], "forever": source["tool_revision"]}
        build = int(source["build"].rsplit(".", 1)[-1])
        revision = "a" * 40
        manifest = b"114675 1\n"
        url = "https://storage.googleapis.com/raidbots-static/captured.bin"
        listing = json.dumps({"data": [{"version": "forever", "verified": True, "build": build,
                                        "pushIds": 1, "created": "2026-12-04", "url": url}]}).encode()
        header = pack("<4sII32s", b"XFTH", 9, build, bytes(32))

        def cache(push):
            return header + pack("<4siiiIiiB3x", b"XFTH", 1, push, 1, 42, 1, 4, 1) + b"gear"

        def upstream(pin, pushes, binary=None):
            responses = [json.dumps({"sha": pin}).encode(), json.dumps(state).encode(), pushes]
            if binary is not None:
                responses.extend((listing, binary))
            return [BytesIO(response) for response in responses]

        with TemporaryDirectory() as directory:
            archive = Path(directory)
            unchanged = b"114670 1\n"
            baseline = {**self.index, "source": {**source, "push_list_sha256": sha256(unchanged).hexdigest()}}
            with patch("tools.forever_gear_effect_index.urlopen", side_effect=upstream(source["export_revision"], unchanged)):
                last = check_upstream(baseline, archive=archive)
            self.assertFalse(last["requires_export"])
            with patch("tools.forever_gear_effect_index.urlopen", side_effect=upstream(revision, manifest, cache(114670))):
                with self.assertRaisesRegex(ValueError, "matches the upstream"):
                    check_upstream(baseline, archive=archive)
            self.assertFalse((archive / revision).exists())
            self.assertEqual(read_archived_check(baseline, archive), last)
            with patch("tools.forever_gear_effect_index.urlopen", side_effect=upstream(revision, manifest, cache(114675))):
                changed = check_upstream(baseline, archive=archive)
            receipt = load_json(archive / revision / "source.json")
            with patch("tools.forever_gear_effect_index.urlopen", side_effect=AssertionError("offline replay requested a URL")):
                verify_capture(archive / revision, receipt)
                self.assertEqual(read_archived_check(baseline, archive), changed)
                self.assertIsNone(read_archived_check(self.index, archive))
                self.assertEqual(capture_hotfix(archive, revision, state, manifest), receipt)
                with self.assertRaisesRegex(ValueError, "differs from"):
                    capture_hotfix(archive, revision, state, b"114675 2\n")
                binary = archive / revision / "DBCache.bin"
                self.assertEqual(binary.read_bytes(), cache(114675))
                binary.write_bytes(cache(114670))
                with self.assertRaisesRegex(ValueError, "bytes differ from"):
                    read_archived_check(baseline, archive)

    def test_four_mechanics_against_independent_values_in_both_scorers(self):
        bench = {**preset("melee", "leveling"), "physical": 1, "magic": 1}
        cases = []

        def case(gear, context, weights, expected):
            scenario = {"effect_benchmark": bench, **context}
            self.assertAlmostEqual(swap_score(gear, weights, [], {}, scenario)[0], expected, places=7)
            cases.append([gear, scenario, weights, expected])

        doomsaw = self.item(12583)
        damage = {"proc_dps": 60}
        normalized = {"gear_effect_events": {"eligible_weapon_hits": 60 / 3.5}}
        for health, expected in ((0.251, 448), (0.25, 448), (0.249, 672)):
            case({16: doomsaw}, {**normalized, "target_health": health}, damage, expected)
        case({16: doomsaw}, {**normalized, "proc_rate_bound": 1}, damage, 448 * .87)
        case({16: doomsaw}, {**normalized, "proc_rate_bound": 2}, damage, 448 * 1.16)
        paws = {"form_min_level": 20, "form_attack_period": 1, "gear_effect_events": {"eligible_weapon_hits": 60}}
        case({16: doomsaw}, paws, damage, 448 * .94)

        crest = self.item(13375)
        self.assertEqual(crest["stats"]["block_percent"], 1.2)
        crest = {**crest, "shield": True, "stats": {**crest["stats"], "block_value": 55}}
        case({17: crest}, {"gear_effect_events": {"blocks": 10}}, damage, 225)
        case({17: crest}, {"gear_effect_events": {"blocks": 10}, "shield_block": True}, {"block_percent": 5}, 6)
        spiked = {**crest, "effect_rules": [*crest["effect_rules"], reviewed_enchants()["1704"]]}
        case({17: spiked}, {"gear_effect_events": {"blocks": 10}}, damage, 475)
        case({17: spiked}, {"gear_effect_events": {"blocks": 20}}, damage, 950)
        case({17: spiked}, {"gear_effect_events": {"blocks": 10}, "no_blocks": True}, damage, 0)
        case({17: spiked}, {"gear_effect_events": {"blocks": 10}, "no_blocks": True, "shield_block": True},
             {"block_percent": 5}, 0)

        emblem = self.item(22268)
        buffs = {"spell_damage": 1, "healing_power": 1}
        event = {"harmful_spell_hits": 0, "helpful_casts": 60, "periodic_ticks": 240}
        case({13: emblem}, {"gear_effect_events": event}, buffs, 0)
        for targets in (1, 4):
            rate = 10 * (1 - .928 ** targets)
            uptime = 1 - math.exp(-rate / 6)
            events = {**event, "periodic_area_casts": [{"spell_id": 26573, "targets": targets, "per_minute": 10}]}
            case({13: emblem}, {"gear_effect_events": events}, buffs, 70 * uptime)
            case({13: emblem}, {"gear_effect_events": events, "target_family": "dragonkin"}, buffs, 105 * uptime)
        case({13: emblem}, {"gear_effect_events": {"harmful_spell_hits": 20}}, buffs,
             70 * (1 - math.exp(-20 * (58762 / 735654) / 6)))
        for index, bound in enumerate((.065, .08), 1):
            rate = 10 * (1 - (1 - bound) ** 4)
            events = {**event, "periodic_area_casts": [{"spell_id": 26573, "targets": 4, "per_minute": 10}]}
            case({13: emblem}, {"gear_effect_events": events, "spell_proc_bound": index}, buffs,
                 70 * (1 - math.exp(-rate / 6)))
        for targets, observed in ((4, .246), (5, .306)):
            low, high = (1 - (1 - probability) ** targets for probability in (.065, .08))
            self.assertLessEqual(low, observed)
            self.assertLessEqual(observed, high)
            self.assertGreater(1 - .92 ** targets, observed)

        justice = self.item(11815)
        swing = {"id": 1, "stats": {"weapon_min_damage": 100, "weapon_max_damage": 200, "weapon_speed": 3.5}}
        for creature, chances in (("dragonkin", 1), ("dwarf", 3)):
            active_per_minute = chances / (1 + chances * 2 / 60)
            settings = {"target_family": creature, "gear_effect_events": {"eligible_melee_hits": 100}}
            case({13: justice, 16: swing}, settings, {**damage, "attack_power": 1}, 12 + 150 * active_per_minute)

        card = self.item(19289)
        case({13: card}, {}, damage, 0)
        case({13: card}, {"effective_proc_rates": {23686: .5}}, damage, 125)
        case({13: card}, {"effective_proc_rates": {23686: .5}, "target_family": "aquatic"}, damage, 250)

        useful = {**preset("melee", "pre_raid"), "useful_healing": .25, "magic": 1}
        ankh, eye, serenity = (self.item(item) for item in (1713, 13968, 272439))
        case({13: ankh}, {"effect_benchmark": useful}, {"proc_hps": 60}, 720 * .25 * (60 / 300))
        case({13: serenity}, {"effect_benchmark": useful}, {"spirit": 1}, 72 * .04166667)
        case({13: eye, 14: serenity}, {"effect_benchmark": useful}, {"spirit": 1, "spell_hit_percent": 1},
             72 * .04166667 + 7 * .06666667)

        absorb = self.item(272437)
        for amount, targets, expected in ((0, 3, 0), (300, 3, 60), (450, 0, 90), (450, 3, 150)):
            events = {1291097: {"absorbed_before_expiry": amount, "enemies_at_break": targets}}
            case({13: absorb}, {"effect_benchmark": useful, "gear_effect_events": events},
                 {"proc_hps": 60, "proc_dps": 60}, expected)
        case({13: absorb}, {"effect_benchmark": useful}, {"proc_hps": 60, "proc_dps": 60}, 0)
        self.lua_run("BigBiSList = {}\ndofile('ForeverScoring.lua')\nlocal cases = " + lua_value(cases) + r'''
local score = BigBiSList.ForeverScoring.ScoreLoadout
for index, case in ipairs(cases) do
    local gear = {}
    for position, item in pairs(case[1]) do gear[tonumber(position)] = item end
    local total = score(gear, case[3], {}, {}, case[2], nil, 60)
    assert(math.abs(total - case[4]) < 1e-7, index .. ": " .. total .. " expected " .. case[4])
end
''')

    def test_packaged_rules_have_the_reviewed_gates(self):
        self.lua_run(r'''
dofile("DataForever.lua")
local catalog = BigBiSListData.stat_rank
local rules = nil
for index, field in ipairs(catalog.item_fields) do if field == "effect_rules" then rules = index end end
local function exact(item, trigger, child)
    for _, rule in ipairs(catalog.items[tostring(item)][rules]) do
        if rule.spell_id == trigger then
            assert(rule.review and rule.child_spell_id == child, item)
            return rule
        end
    end
    error("Missing packaged trigger for " .. item)
end
local doom = exact(12583, 16549)
assert(doom.amount == 448 and doom.ppm_range[1] == .87 and doom.ppm_range[2] == 1.16)
assert(doom.target_health_threshold == .25 and doom.below_health_multiplier == 1.5)
local crest = exact(13375, 17495, 17496)
assert(crest.amount == 22.5 and crest.trigger == "block")
local emblem = exact(22268, 1318931, 1318930)
assert(math.abs(emblem.chance - 58762 / 735654) < 1e-12 and emblem.duration == 10 and emblem.damage_target_multiplier == 2)
assert(emblem.area_chance["26573"][1] == .072 and emblem.area_chance["26573"][2] == .065)
assert(emblem.area_chance["20924"] and not emblem.area_chance["27173"])
local justice = exact(11815, 15600, 15601)
assert(justice.chance == .01 and justice.chance_target_multiplier == 3 and justice.cooldown == 2)
local eye = exact(13968, 1287840)
assert(eye.duration == 20 and eye.cooldown == 300 and eye.shared_cooldown == 20 and eye.use_category == 1141)
local serenity = exact(272439, 1291103)
assert(serenity.duration == 15 and serenity.cooldown == 360 and serenity.shared_cooldown == 15)
assert(serenity.use_category == eye.use_category and serenity.uptimes[2] == .04166667)
local card = exact(19289, 23686, 23687)
assert(card.amount == 250 and card.bonus_multiplier == 2 and card.target_family == "aquatic")
assert(card.rate_model == "unknown_per_minute" and not (card.rates or card.ppm or card.chance))
local enchants = BigBiSListData.character_scoring.enchant_rules
assert(enchants["1704"].spell_id == 16624 and not enchants["2714"])
''')

    def test_native_item_details_keep_spell_bound_effects_separate(self):
        self.lua_run(r'''
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "1.60.1", "71139", nil, 16001 end
H.load("forever", true)
local rating, scorer = BigBiSList.ForeverGearRating, BigBiSList.ForeverScoring
local observations = {
    [10847] = {"Dragon's Call", 52, "INVTYPE_WEAPON", 7, {
        {leftText="72 - 135 Damage", rightText="Speed 2.50"},
        {leftText="(41.4 damage per second)"},
        {leftText="Chance on hit: Calls forth an Emerald Dragon Whelp to protect you in battle for a short period of time."},
    }},
    [10837] = {"Tooth of Eranikus", 51, "INVTYPE_WEAPONMAINHAND", 0, {
        {leftText="62 - 116 Damage", rightText="Speed 2.40"},
        {leftText="(37.08 damage per second)"},
        {leftText="Equip: Improves your chance to hit by 1%."},
    }},
}
local function observation(link)
    return observations[tonumber(link:match("item:(%d+)"))]
end
local loading, reads = false, 0
C_Item = {
    GetItemInfo = function(link)
        if loading then return end
        local item = observation(link)
        return item[1], nil, nil, nil, item[2]
    end,
    GetItemInfoInstant = function(link)
        local item = observation(link)
        return nil, nil, nil, item[3], nil, 2, item[4]
    end,
    GetItemStats = function(link)
        return observation(link)[1] == "Tooth of Eranikus" and {ITEM_MOD_STRENGTH_SHORT = 6} or {}
    end,
    IsItemDataCachedByID = function() return not loading end,
}
C_TooltipInfo = {GetHyperlink = function(link)
    reads = reads + 1
    return {lines = observation(link)[5]}
end}
local function inspect(id, missing)
    local packed = assert(rating:GetPublishedFacts(tostring(id)))
    assert(#packed.missing_effects == 1 and packed.missing_effects[1] == missing)
    local link = "item:" .. id
    local key, statLink = rating:NormalizeLink(id, link)
    local read = assert(rating:ReadNative(id, key, statLink, packed))
    assert(read.native and read.stats.weapon_speed > 0)
    local enriched = assert(rating:GetExactBaseFacts(id, link))
    local reference = scorer:ReferenceItem(enriched, enriched.stats)
    assert(reference.unreadable_effects and #reference.missing_effects == 1 and reference.missing_effects[1] == missing,
        "A native tooltip line removed the exact missing effect for " .. enriched.name)
    assert(rating:GetExactBaseFacts(id, link) == enriched and rating.native[id][statLink] == read)
    return reference, read, statLink
end
local dragon = inspect(10847, "equip: 1318108 Dragon's Call")
assert(#dragon.effect_rules == 1 and dragon.effect_rules[1].spell_id == 13049)
assert(#dragon.effects == 1 and dragon.effects[1] == dragon.effect_rules[1].label)
local tooth, toothRead, toothLink = inspect(10837, "equip: 1300001 Resist Sleep 03")
assert(tooth.stats.hit_percent == 1 and #tooth.effects == 0)
assert(reads == 2, "A completed native read repeated while its spell remains unresolved")

local stale = {}
for key, value in pairs(toothRead) do stale[key] = value end
stale.unreadable_effects, stale.missing_effects = nil, {}
local function revalidate(facts)
    local deps = {native = {[toothLink] = rating:SavedInputKey(facts, nil)}, exactFacts = {[toothLink] = facts}}
    local valid = rating:ValidateSavedNative(deps, nil, {
        current = function() return true end, usesObservation = function(key) return key == toothRead.key end,
    })
    return valid, deps.borrowed and deps.borrowed[toothLink]
end
assert(not revalidate(stale) and revalidate(toothRead))
-- A caller that has no item-specific dependency predicate must invalidate
-- on an untracked observation. It must not call a missing function.
local catalog=rating.catalog
local observed=catalog.observed
catalog.observed={unknown={statLink="item:991234"}}
assert(not rating:ValidateSavedNative({native={}},nil,{current=function() return true end}))
catalog.observed=observed
Item = {CreateFromItemID = function() end}
rating.native[10837], loading = nil, true
assert(not revalidate(stale), "A cold restore borrowed a snapshot that had erased the spell")
local valid, borrowed = revalidate(toothRead)
assert(valid and borrowed == toothRead, "Cold restore skipped a snapshot with the exact missing spell")
''')

    def test_maelstrom_break_even_uses_the_owned_trinket_pair(self):
        self.lua_run(r'''
local H = dofile("tests/lua_ui_harness.lua")
local fixture = dofile("tests/fixtures/forever_ret59_gear.lua")
GetBuildInfo = function() return "1.60.1", "71139", nil, 16001 end
UnitLevel = function() return 60 end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitGUID = function() return "Player-Gear-Effect-Ret" end
GetInventoryItemID = function(_, slot) return fixture.equipment[slot] and fixture.equipment[slot].id end
GetInventoryItemLink = function(_, slot) return fixture.equipment[slot] and fixture.equipment[slot].link end
NUM_TOTAL_EQUIPPED_BAG_SLOTS = 6
C_Container = {
    GetContainerNumSlots = function(bag)
        local n = 0
        for i in pairs(fixture.bags[bag] or {}) do n = math.max(n, i) end
        return n
    end,
    GetContainerItemID = function(bag, slot)
        local item = (fixture.bags[bag] or {})[slot]
        return item and item.id
    end,
    GetContainerItemLink = function(bag, slot)
        local item = (fixture.bags[bag] or {})[slot]
        return item and item.link
    end,
}
local ui = H.load("forever", false)
local addon = BigBiSList
local rating, scorer = addon.ForeverGearRating, addon.ForeverScoring
addon.DetectPlayerSpec = function() return "Retribution" end
H.usePaladinReferenceTalents("Retribution")
local readNative = rating.ReadNative
function rating:ReadNative(id, key, link, base)
    local facts = fixture.native[key]
    if facts and facts.id and facts.slot then return facts end
    return readNative(self, id, key, link, base)
end
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
addon:RefreshTooltipPlayerContext()
local candidate = assert(rating:GetTooltipItem(19289, "item:19289"))
local published = assert(rating:GetPublishedSituations("Paladin", "Retribution", "PR", 19289,
    "item:19289", nil, nil, "Trinket"))
assert(published.recommendation and published.recommendation.grade == "BiS")
for _, target in ipairs({"ordinary", "aquatic"}) do
    addon:SetEncounterAssumption("creature", target == "aquatic" and target or nil)
    local owned = ui:BuildOwnedItems()
    local context = assert(rating:GetContext("Paladin", "Retribution", "PR", 60, owned))
    local item = candidate.facts
    local row = {item_id = item.id, item_link = candidate.item_link, slot = "Trinket",
        class = "Paladin", spec = "Retribution", published_pick = published.recommendation}
    local verdict = rating:GetGuideTargetVerdict(row, context, addon:GetTooltipPlayerContext(), owned)
    assert(verdict.kind == "situational" and not rating:PreparedOwnedLoss(row, verdict).all)
    local result = verdict.swap
    local pair = assert(result.comparisonTrace)
    assert(pair.before.Trinket0.facts.id == 270275 and pair.before.Trinket1.facts.id == 11815)
    assert(pair.after.Trinket0.facts.id == 270275 and pair.after.Trinket1.facts.id == 19289)
    local expected = target == "ordinary" and .50687618061169 or .25343809030584
    assert(math.abs(result.procBreakEven.rate - expected) < 1e-9 and result.conditional)
    local hover = rating:CompareTooltipItem(context, candidate, false, nil, true, {live = true, lookahead = false})
    assert(hover.procReversal == result.procReversal and not rating:IsMeaningfulOwnedUpgrade(hover))
    local compare = rating:GetGuideSwap(context, item, "Trinket1", "Trinket", candidate.item_link)
    assert(compare.procReversal == result.procReversal)
    local short, detail = addon.Widgets:GearEffectCondition(result)
    assert(short:find("procs/min", 1, true) and detail == hover.procReversal)
    local compact, expanded = addon.Widgets:TooltipPresentation(), addon.Widgets:TooltipPresentation()
    addon.Widgets:AddPurposeRows(compact, hover, nil, false)
    addon.Widgets:AddPurposeRows(expanded, hover, nil, true)
    assert(compact:Signature():find(short, 1, true))
    assert(expanded:Signature():find(detail, 1, true))
    local function trial(rate)
        local before, after = {}, {}
        for _, definition in ipairs(addon:GetEquipmentSlotDefinitions()) do
            local id = definition.inventorySlotId
            for side, parsed in pairs({[pair.before] = before, [pair.after] = after}) do
                local piece = side[definition.key]
                if piece then parsed[id] = scorer:ReferenceItem(piece.facts, piece.facts.stats) end
            end
        end
        local active = pair.context.activeBuild
        local settings = {}
        for key, value in pairs(active.scenario) do settings[key] = value end
        settings.effective_proc_rates = {[23686] = rate}
        local function value(loadout)
            return scorer.ScoreLoadout(loadout, active.weights, active.profile.operations, active.ranks, settings, active.race, 60)
        end
        return value(after) - value(before)
    end
    assert(trial(expected * .9) < 0 and trial(expected * 1.1) > 0)
end
''')

    def test_teebu_retains_published_pick_and_uses_the_legal_owned_weapon_pair(self):
        self.lua_run(r'''
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "1.60.1", "71139", nil, 16001 end
UnitLevel = function() return 60 end
UnitRace = function() return "Human", "Human", 1 end
UnitClass = function() return "Rogue", "ROGUE" end
UnitClassBase = function() return "ROGUE" end
UnitGUID = function() return "Player-Teebu-Combat" end
H.equipped[16], H.equipped[17], H.equipped[13] = 279259, 15806, 19289
local ui = H.load("forever", false)
local addon = BigBiSList
local rating, scorer = addon.ForeverGearRating, addon.ForeverScoring
addon.DetectPlayerSpec = function() return "Combat" end
H.useReferenceTalents("Rogue", "Combat")
addon:SetContentMode("endgame")
addon:SetSelection("Rogue", "Combat", "PR", "By Slot")
addon:RefreshTooltipPlayerContext()
local candidate = assert(rating:GetTooltipItem(1728, "item:1728"))
local item = candidate.facts
assert(item.effect_rules[1].spell_id == 1300753 and item.effect_rules[1].amount == 140)
assert(not item.effect_rules[1].rates and not item.unreadable_effects)
local published = assert(rating:GetPublishedSituations("Rogue", "Combat", "PR", 1728,
    "item:1728", nil, nil, "Main Hand"))
assert(published.recommendation.grade == "BiS")
local owned = ui:BuildOwnedItems()
local context = assert(rating:GetContext("Rogue", "Combat", "PR", 60, owned))
local row = {item_id=1728, item_link="item:1728", slot="Main Hand", class="Rogue", spec="Combat",
    published_pick=published.recommendation}
local verdict = rating:GetGuideTargetVerdict(row, context, addon:GetTooltipPlayerContext(), owned)
local result = assert(verdict.swap)
assert(verdict.kind == "situational" and not rating:PreparedOwnedLoss(row, verdict).all)
local pair = assert(result.comparisonTrace)
assert(pair.before.MainHand.facts.id == 279259 and pair.after.MainHand.facts.id == 1728)
assert(pair.before.OffHand.facts.id == 15806 and pair.after.OffHand.facts.id == 279259)
local rate = assert(result.procBreakEven).rate
assert(math.abs(rate - .148) < .001 and result.procBreakEven.spell == 1300753 and result.conditional)
local hover = rating:CompareTooltipItem(context, candidate, false, nil, true, {live=true, lookahead=false})
assert(hover.procReversal == result.procReversal and not rating:IsMeaningfulOwnedUpgrade(hover))
local compared = rating:GetGuideSwap(context, item, "MainHand", "Main Hand", candidate.item_link)
assert(compared.procBreakEven.spell == 1300753 and math.abs(compared.procBreakEven.rate - 2.328) < .001
    and not rating:IsMeaningfulOwnedUpgrade(compared))
local short, detail = addon.Widgets:GearEffectCondition(result)
assert(short:find("procs/min", 1, true) and detail == hover.procReversal)
local compact, expanded = addon.Widgets:TooltipPresentation(), addon.Widgets:TooltipPresentation()
addon.Widgets:AddPurposeRows(compact, hover, nil, false)
addon.Widgets:AddPurposeRows(expanded, hover, nil, true)
assert(compact:Signature():find(short, 1, true) and expanded:Signature():find(detail, 1, true))

local function loadout(source)
    local parsed = {}
    for _, def in ipairs(addon:GetEquipmentSlotDefinitions()) do
        local piece = source[def.key]
        if piece then parsed[def.inventorySlotId] = scorer:ReferenceItem(piece.facts, piece.facts.stats) end
    end
    return parsed
end
local before, after = loadout(pair.before), loadout(pair.after)
local active = pair.active or pair.context.activeBuild
local function delta(gearBefore, gearAfter, scene, weights, operations, ranks, effectiveRate)
    local trial = {}
    for k, v in pairs(scene) do trial[k] = v end
    trial.effective_proc_rates = {[1300753]=effectiveRate}
    local function value(gear) return scorer.ScoreLoadout(gear, weights, operations, ranks, trial, 1, 60) end
    return value(gearAfter) - value(gearBefore)
end
local settings = active and active.scenario or pair.context.referenceScenario
local weights = pair.active and pair.active.weights or rating:ReferenceWeights(pair.context)
local operations, ranks = active and active.profile.operations or {}, active and active.ranks or {}
assert(delta(before, after, settings, weights, operations, ranks, rate * .9) < 0)
assert(delta(before, after, settings, weights, operations, ranks, rate * 1.1) > 0)
local reference = assert(rating:GetGuideContext("Rogue", "Combat", "PR", 60, "Human", "Alliance"))
local function plain(id)
    local f = assert(rating:GetPublishedFacts(tostring(id)))
    return scorer:ReferenceItem(f, f.stats)
end
local controlBefore, controlAfter = {[16]=plain(279259), [17]=plain(15806)}, {[16]=plain(1728), [17]=plain(15806)}
local function control(rate)
    return delta(controlBefore, controlAfter, reference.referenceScenario, reference.weights, {}, {}, rate)
end
assert(control(2.556) < 0 and control(2.558) > 0)
print(("Teebu breaks even at 2.557 in the reference, %.4f for the best owned pair, and %.4f for the fixed-slot comparison.")
    :format(rate, compared.procBreakEven.rate))
''')

    def test_felstriker_owned_offhand_switch_can_flip_at_the_supported_rate_bounds(self):
        self.lua_run(r'''
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "1.60.1", "71139", nil, 16001 end
UnitLevel = function() return 60 end
UnitRace = function() return "Human", "Human", 1 end
UnitClass = function() return "Rogue", "ROGUE" end
UnitClassBase = function() return "ROGUE" end
UnitGUID = function() return "Player-Felstriker-Combat" end
H.equipped[16], H.equipped[17] = 13368, 12783
local ui = H.load("forever", false)
local addon = BigBiSList
local rating, scorer = addon.ForeverGearRating, addon.ForeverScoring
addon.DetectPlayerSpec = function() return "Combat" end
addon:SetContentMode("endgame")
addon:SetSelection("Rogue", "Combat", "PR", "By Slot")
addon:RefreshTooltipPlayerContext()
local candidate = assert(rating:GetTooltipItem(12590, "item:12590"))
local context = assert(rating:GetContext("Rogue", "Combat", "PR", 60, ui:BuildOwnedItems()))
local comparison = assert(rating:GetGuideSwap(context, candidate.facts, "OffHand", "Off Hand", candidate.item_link))
local pair = comparison.comparisonTrace
assert(pair.before.MainHand.facts.id == 13368 and pair.after.MainHand.facts.id == 13368)
assert(pair.before.OffHand.facts.id == 12783 and pair.after.OffHand.facts.id == 12590)
assert(math.abs(comparison.delta - 15.9984) < .0001)
local weights = rating:ReferenceWeights(pair.context)
local function weapon(id)
    local facts = assert(rating:GetPublishedFacts(tostring(id)))
    return scorer:ReferenceItem(facts, facts.stats)
end
local main = weapon(13368)
local before, after = {[16]=main, [17]=weapon(12783)}, {[16]=main, [17]=weapon(12590)}
local scenario = {}
for key, value in pairs(pair.context.referenceScenario) do scenario[key] = value end
scenario.gear_effect_events = {eligible_weapon_hits_by_slot={[17]=14}}
local function delta(bound)
    scenario.proc_rate_bound = bound
    local function score(gear) return scorer.ScoreLoadout(gear, weights, {}, {}, scenario, 1, 60) end
    return score(after) - score(before)
end
assert(delta(1) < -1 and delta(2) > 1)
local ordinary = delta(nil)
local reason = scorer:ProcReversal(before, after, weights, {}, {}, scenario, 1, 60, ordinary)
assert(reason and reason:find("Felstriker procs more often", 1, true))
''')

    def test_revised_rule_invalidates_its_comparison_without_rescoring_other_candidates(self):
        self.lua_run(r'''
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "1.60.1", "71139", nil, 16001 end
UnitGUID = function() return "Player-Effect-Dependency-Test" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
H.load("forever", true)
local rating = BigBiSList.ForeverGearRating
local owned = {equippedSlots = {}, gearCopies = {}}
local context = assert(rating:GetContext("Paladin", "Retribution", "LEVELING", 59, owned))
local hand = assert(rating:GetPublishedFacts("11815"))
local plain = assert(rating:GetPublishedFacts("12548"))
local calls = 0
local function compare(item)
    return rating:CompareOnce(context, item, "item:" .. item.id, "effect dependency", nil, function()
        calls = calls + 1
        return {delta = calls}
    end)
end
assert(compare(hand).delta == 1 and compare(hand).delta == 1)
assert(compare(plain).delta == 2 and compare(plain).delta == 2)
local rule = assert(hand.effect_rules[1])
assert(rule.spell_id == 15600 and rule.review)
rule.review = "revised-reviewed-input"
assert(compare(hand).delta == 3 and compare(hand).delta == 3)
assert(compare(plain).delta == 2 and calls == 3)
''')

    def test_consecration_rate_range_can_change_an_emblem_verdict(self):
        emblem = self.item(22268)
        self.lua_run("BigBiSList = {}\ndofile('ForeverScoring.lua')\nlocal item = " + lua_value(emblem) + r'''
local scorer = BigBiSList.ForeverScoring
local scenario = scorer:WithGearEncounter({effect_benchmark = {index = 2, casts = 5, class = "Paladin", magic = 1}},
    {areaCasts = 4, areaTargets = 4, creature = "dragonkin"}, "Paladin", 60)
local events = scenario.gear_effect_events
assert(events.harmful_spell_hits == 1 and events.periodic_area_casts[1].targets == 4)
events.harmful_spell_hits = 0
events.periodic_area_casts[1].per_minute = 10
local weights = {spell_damage = 1}
local before = {[13] = {id = 1, stats = {spell_damage = 25}}}
local after = {[13] = item}
local function delta(settings)
    return scorer.ScoreLoadout(after, weights, {}, {}, settings, 1, 60)
        - scorer.ScoreLoadout(before, weights, {}, {}, settings, 1, 60)
end
local nominal = delta(scenario)
assert(nominal < 0)
local condition = scorer:ProcReversal(before, after, weights, {}, {}, scenario, 1, 60, nominal)
assert(condition and condition:find("2.84 procs/min", 1, true), condition)
scenario.spell_proc_bound = 2
assert(delta(scenario) > 0)
''')
