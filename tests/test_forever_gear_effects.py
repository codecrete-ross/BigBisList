"""Qualify item mechanics independently of published pick order."""

from io import BytesIO
import json
import math
import subprocess
import unittest
from unittest.mock import patch

from tests.test_addon_runtime_lua import find_lua51
from tools.forever_effect_benchmarks import preset
from tools.forever import digest
from tools.forever_gear_effect_index import INDEX, check_upstream, compare_indexes, enchant_payload, item_payload
from tools.forever_item_effects import attach_rules
from tools.forever_reviewed_gear_effects import LEDGER, reviewed_enchants, reviewed_item_rule, validate
from tools.forever_scoring import swap_score
from tools.forever_weekly import effect_review_blocked
from tools.generate_lua import lua_value
from tools.project import ADDON_DIR, dataset_json, load_json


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

    def test_exact_build_variant_and_child_binding(self):
        valid = self.item(12583)["effect_rules"][0]
        self.assertEqual((valid["spell_id"], valid["review"] is not None), (16549, True))
        self.assertIsNone(reviewed_item_rule({**self.items[12583], "variant_id": "12583:561"}))
        self.assertIsNone(reviewed_item_rule({**self.items[12583], "id": 9425}))
        self.assertIsNone(reviewed_item_rule({**self.items[12583], "effect_leads": ["chance on hit: 10373 Fatal Wound"]}))
        self.assertEqual(self.index["spells"]["10373"]["name"], self.index["spells"]["16549"]["name"])
        with self.assertRaisesRegex(ValueError, "absent from the Forever export"):
            # The Forever simulator registers a Felsteel spike from TBC. Its exact ID is absent in wowf.
            enchant_payload(self.index, "2714")
        with self.assertRaisesRegex(ValueError, "exact Forever client build"):
            validate({**self.index, "source": {**self.index["source"], "product": "wow_anniversary"}},
                     self.ledger, "1.60.1.71139")
        # The pinned Forever simulator prices 23686 at 1 PPM using a TBC carryover.
        # Its valid item and child spell declarations do not validate that rate.
        carried = {"item_effect_id": 101796, "trigger_type": 1, "status": "bounded",
                   "client_digest": digest(item_payload(self.index, "19289", 101796)), "evidence": ["client"],
                   "rule": {"label": "Equip: Lightning Strike", "spell_id": 23686, "child_spell_id": 23687, "ppm": 1},
                   "rate_evidence": {"product": "wow_burning_crusade", "kind": "tbc-carryover", "source": "client"}}
        wrong = {**self.ledger, "items": {**self.ledger["items"], "19289": carried}}
        with self.assertRaisesRegex(ValueError, "activation rule requires Forever"):
            validate(self.index, wrong, "1.60.1.71139")
        carried["rate_evidence"] = {"product": "wowf", "kind": "client_declaration", "source": "client"}
        with self.assertRaisesRegex(ValueError, "does not declare the reviewed activation rate"):
            validate(self.index, wrong, "1.60.1.71139")
        child = self.index["spells"]["1318930"]
        changed = {**self.index, "spells": {**self.index["spells"], "1318930": {**child, "effects": []}}}
        with self.assertRaisesRegex(ValueError, "child spell changed.*22268"):
            validate(changed, self.ledger, "1.60.1.71139")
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
            rate = 10 * (1 - .92 ** targets)
            uptime = 1 - math.exp(-rate / 6)
            events = {**event, "periodic_area_casts": [{"spell_id": 26573, "targets": targets, "per_minute": 10}]}
            case({13: emblem}, {"gear_effect_events": events}, buffs, 70 * uptime)
            case({13: emblem}, {"gear_effect_events": events, "target_family": "dragonkin"}, buffs, 105 * uptime)
        case({13: emblem}, {"gear_effect_events": {"harmful_spell_hits": 20}}, buffs,
             70 * (1 - math.exp(-1.6 / 6)))

        justice = self.item(11815)
        swing = {"id": 1, "stats": {"weapon_min_damage": 100, "weapon_max_damage": 200, "weapon_speed": 3.5}}
        for creature, chances in (("dragonkin", 1), ("dwarf", 3)):
            active_per_minute = chances / (1 + chances * 2 / 60)
            settings = {"target_family": creature, "gear_effect_events": {"eligible_melee_hits": 100}}
            case({13: justice, 16: swing}, settings, {**damage, "attack_power": 1}, 12 + 150 * active_per_minute)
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
assert(emblem.chance == .08 and emblem.duration == 10 and emblem.damage_target_multiplier == 2)
local justice = exact(11815, 15600, 15601)
assert(justice.chance == .01 and justice.chance_target_multiplier == 3 and justice.cooldown == 2)
local eye = exact(13968, 1287840)
assert(eye.duration == 20 and eye.cooldown == 300 and eye.shared_cooldown == 20)
local enchants = BigBiSListData.character_scoring.enchant_rules
assert(enchants["1704"].spell_id == 16624 and not enchants["2714"])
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
