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
from tools.forever import digest
from tools.forever_gear_effect_coverage import item_clauses
from tools.forever_gear_effect_index import (
    INDEX, capture_hotfix, check_upstream, compare_indexes, enchant_payload, item_payload, read_archived_check, verify_capture,
)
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
        hidden = self.ledger["items"]["19289"]
        injected = {**hidden, "rule": {**hidden["rule"], "ppm": 1}}
        with self.assertRaisesRegex(ValueError, "requires an undisclosed Forever rate"):
            validate(self.index, {**self.ledger, "items": {**self.ledger["items"], "19289": injected}}, "1.60.1.71139")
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

    def test_clause_audit_distinguishes_on_use_metadata_from_a_proc(self):
        def families(item):
            return {clause["family"]: clause for clause in item_clauses(
                self.index, self.index["items"][item], self.ledger["items"].get(item))}

        breath = families("13965")
        self.assertEqual(breath["personal cooldown"]["declared_ms"], 300000)
        self.assertEqual(breath["shared cooldown"]["declared_ms"], 20000)
        self.assertNotIn("proc rate", breath)
        self.assertEqual(families("19289")["proc rate"]["status"], "missing evidence")
        self.assertEqual(families("12590")["eligible events"]["status"], "missing evidence")

    def test_weekly_capture_retries_and_verifies_without_a_network(self):
        source = self.index["source"]
        state = {"version": source["build"], "forever": source["tool_revision"]}
        revision = "a" * 40
        manifest = b"114675 1\n"
        url = "https://storage.googleapis.com/raidbots-static/captured.bin"
        listing = json.dumps({"data": [{"version": "forever", "verified": True, "build": 71139,
                                        "pushIds": 1, "created": "2026-12-04", "url": url}]}).encode()
        header = pack("<4sII32s", b"XFTH", 9, 71139, bytes(32))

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
