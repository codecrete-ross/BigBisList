"""Replay verified item facts through Forever's public comparison paths."""

import json
import subprocess
import unittest

from tests.test_addon_runtime_lua import find_lua51
from tests.test_forever_guide_performance import SETUP
from tools.project import ADDON_DIR, lua_value


class ForeverStatArithmeticTests(unittest.TestCase):
    def lua_run(self, body=None, fixture="-"):
        lua = find_lua51()
        self.assertIsNotNone(lua, "The Forever comparison replay needs Lua 5.1")
        result = subprocess.run([lua, fixture], cwd=ADDON_DIR, input=body,
                                capture_output=True, encoding="utf-8", timeout=120)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_derived_explanations_and_leveling_attack_tradeoffs(self):
        self.lua_run(fixture="tests/fixtures/forever_stat_explanations.lua")

    def test_held_out_mechanical_swaps_reach_the_ui_in_all_140_contexts(self):
        cases = json.loads((ADDON_DIR / "tests/fixtures/forever_stat_advice_swaps.json").read_bytes())
        self.assertEqual(len({(case["class"], case["spec"], tuple(case["band"])) for case in cases}), 140)
        self.assertTrue(all(case["raw_gain"] and min(case["raw_gain"].values()) > 0 for case in cases))
        self.lua_run("local cases = " + lua_value(cases) +
                     "\nassert(loadfile('tests/replay_forever_stat_advice.lua'))(cases)\n")

    def test_best_owned_keeps_qualified_equipped_advice(self):
        cases = [
            {"class": "Mage", "spec": "Fire", "phase": "LEVELING", "level": 59, "purpose": "damage",
             "race": "Human", "faction": "Alliance", "race_id": 1, "slot": "Back", "physical": "Back",
             "baseline": [18496, "Heliotrope Cloak"], "offer": [12110, "Raincaster Drape"],
             "qualification": "Leveling stat weights uncertain"},
            {"class": "Warrior", "spec": "Protection", "phase": "LEVELING", "level": 59, "purpose": "threat",
             "race": "Human", "faction": "Alliance", "race_id": 1, "slot": "Ring", "physical": "Finger0",
             "baseline": [9533, "Masons Fraternity Ring"], "offer": [12548, "Magni's Will"],
             "partner": 13098, "qualification": "Threat crit unmodeled"},
        ]
        self.lua_run("local cases = " + lua_value(cases) +
                     "\nassert(loadfile('tests/replay_forever_stat_advice.lua'))(cases)\n")

    def test_packed_intellect_conversion_follows_character_level(self):
        body = r'''
local rates = {[56]=.0181, [58]=.0172, [59]=.0170}
for _, lv in ipairs({56, 58, 59, 56}) do
    local context = rating:GetGuideContext("Paladin", "Retribution", "LEVELING", lv, "Human", "Alliance")
    assert(not rating:GetPackedGuide(context).Feet.core)
    local packed = assert(rating:GetPackedGuideEntry(context, "Feet", "275003"))
    local item = rating:GetPublishedFacts("275003")
    local live = assert(rating:GetReferenceCandidate(context, item, "Feet"))
    -- The reference scores +10 Strength and +15 Intellect before active talents.
    local points = 16 + 15 * rates[lv] * .3 * 7
    assert(math.abs(packed.score - points) < .00011 and packed.score == live.score,
        "Worgbinder's Treads use the wrong spell crit rate at " .. lv)
end
'''
        self.lua_run(SETUP + body)

    def test_compact_guide_fallback_uses_the_leveling_damage_reference(self):
        setup = SETUP.replace('H.load("forever", true)', 'H.load("forever", false)')
        self.lua_run(setup + r'''
local context = rating:GetGuideContext("Paladin", "Retribution", "LEVELING", 18, "Human", "Alliance")
local capes = assert(rating:GetPackedGuide(context).Back)
assert(capes.core and #capes.members == 1 and capes.members[1] == "14149")
local selected = rating:GetPackedGuideEntry(context, "Back", capes.members[1])
local previous = rating:GetReferenceCandidate(context, rating:GetPublishedFacts("6449"), "Back")
-- Subterranean Cape's three Strength lead the old Agility cloak once
-- Glowing Lizardscale Cloak's defensive budget is removed for Damage.
assert(math.abs(selected.score - 3 * 1.6) < .00001 and selected.score > previous.score)
''')

    def test_ursa_and_magnis_will_use_their_applicable_crit_channels(self):
        body = r'''
local slotIds, equipped, spec = {Legs=7, Finger0=11}, {}, "Retribution"
addon.DetectPlayerSpec = function() return spec end
GetBuildInfo = function() return "1.60.1", "71139" end
GetInventoryItemID = function(_, slot) return equipped[slot] end
GetInventoryItemLink = function(_, slot) return equipped[slot] and "item:" .. equipped[slot] end
local keys = {agility="ITEM_MOD_AGILITY_SHORT", strength="ITEM_MOD_STRENGTH_SHORT",
    armor="RESISTANCE0_NAME", stamina="ITEM_MOD_STAMINA_SHORT", attack_power="ITEM_MOD_ATTACK_POWER_SHORT"}
local function facts(link)
    local id = tonumber(link) or tonumber(tostring(link):match("item:(%d+)"))
    return id and rating:GetPublishedFacts(tostring(id))
end
local function location(item) return item.slot == "Legs" and "INVTYPE_LEGS" or "INVTYPE_FINGER" end
C_Item = {
    GetItemInfo = function(link)
        local item = facts(link)
        if item then return item.name, "item:" .. item.id, 3, 60, item.level, "Armor", "Plate", 1, location(item) end
    end,
    GetItemInfoInstant = function(link)
        local item = facts(link)
        if item then return item.id, "Armor", "Plate", location(item), nil, 4, item.slot == "Legs" and 4 or 0 end
    end,
    GetItemStats = function(link)
        local item, stats = facts(link), {}
        for stat, value in pairs(item and item.stats or {}) do if keys[stat] then stats[keys[stat]] = value end end
        return stats
    end,
}
C_TooltipInfo = {GetHyperlink=function(link)
    local item = facts(link)
    local line = item and item.stats.crit_percent and "Equip: Improves your chance to get a critical strike by 1%."
        or item and item.name or ""
    return {lines={{leftText=line}}}
end}
GetItemInfo, GetItemInfoInstant, GetItemStats = C_Item.GetItemInfo, C_Item.GetItemInfoInstant, C_Item.GetItemStats
local function check(a, b, label) assert(math.abs(a - b) < .00001, label .. ": " .. a .. " vs " .. b) end
local function comparison(lv, chosen, verified, key, offer, reference)
    level, spec = lv, chosen
    local phase = level == 60 and "PR" or "LEVELING"
    selection.spec, selection.phase, selection.mode = spec, phase, phase == "PR" and "endgame" or "leveling"
    if verified then H.usePaladinReferenceTalents(spec) else C_ClassTalents, C_Traits = nil, nil end
    addon:SetSelectedLevelingLevel(lv, false)
    addon:RefreshTooltipPlayerContext()
    addon.ForeverScoring:Invalidate()
    local wornLink, offerLink = "item:" .. reference, "item:" .. offer
    equipped = {[slotIds[key]]=reference}
    local owned = {equippedSlots={[key]={item_id=reference, item_link=wornLink}}}
    local context = assert(rating:GetContext("Paladin", spec, phase, level, owned))
    local candidate = assert(rating:GetTooltipItem(offer, offerLink))
    local swap = assert(rating:CompareTooltipItem(context, candidate, true, nil, true,
        {physical=key, breakdown=true, live=true}))
    local byPurpose = {}
    for _, entry in ipairs(swap.purposes) do
        assert(entry.baseline[1].name == facts(reference).name and entry.baseline[1].key == tostring(reference))
        byPurpose[entry.id] = entry.result
    end
    if verified then
        local slot = key == "Legs" and "Legs" or "Ring"
        local fromGuide = assert(rating:GetGuideSwap(context, candidate.facts, key, slot, offerLink))
        check(fromGuide.delta, swap.delta, "Guide and tooltip")
        if phase == "PR" then
            local details = addon:CompareRecommendationItems(offer, reference, "Paladin", spec, phase, slot,
                {ownedSnapshot=owned,slotKey=key,item_link=wornLink}, {item_link=offerLink})
            check(details.score_delta, swap.delta, "Compare Slot and tooltip")
        end
    end
    return byPurpose
end

for _, lv in ipairs({58,59,60}) do
    local rate = ({[58]=.0524, [59]=.0518, [60]=.0506})[lv]
    local critWeight = lv == 60 and 23.147787 or 7
    for _, verified in ipairs({false, true}) do
        local damage = comparison(lv, "Retribution", verified, "Legs", 10740, 21316).damage
        local strength = not verified and -3.2 or lv < 60 and -3.52 or -3.2 / 1.06
        local crit = (15 * rate * .7 - 1) * critWeight
        check(damage.delta, strength + crit, "Ursa Damage")
        check(damage.contributions.strength, strength, "Strength contribution")
        check(damage.contributions.crit_percent, crit, "physical and unified crit contribution")
        check(damage.contributions.agility or 0, 0, "standalone Agility")
        assert(damage.delta < 0 and not rating:ReliableGain(damage))
        assert(damage.basis == (verified and "active" or "reference"))

        local prot = comparison(lv, "Protection", verified, "Legs", 10740, 21316)
        local survival, threat = prot.survival, prot.threat
        assert(survival.contributions.armor < 0 and survival.contributions.agility > 0)
        if lv < 60 then
            check(threat.delta, verified and -1.32 or -1.2, "Protection Threat without a crit marginal")
            assert(threat.attackUncertainty == "Threat crit unmodeled" and threat.conditional)
            check(threat.contributions.agility or 0, 0, "Agility Threat")
        else
            check(threat.contributions.crit_percent, (15 * rate * .7 - 1) * 16.322702, "60 Threat crit")
        end
        assert(not rating:ReliableGain(threat))
    end
end

local ret = comparison(58, "Retribution", true, "Finger0", 12548, 9533).damage
check(ret.contributions.crit_percent, (1 - 14 * .0524 * .7) * 7, "Magni's Will crit")
check(ret.contributions.strength, 7 * 1.6 * 1.1, "Magni's Will Strength")
assert(rating:ReliableGain(ret))
local threat = comparison(58, "Protection", true, "Finger0", 12548, 9533).threat
assert(threat.delta > 0 and threat.conditional and threat.attackUncertainty == "Threat crit unmodeled")
assert(not rating:ReliableGain(threat), "An uncertain Threat estimate received a reliable upgrade cue")
local purePower = comparison(58, "Protection", true, "Finger0", 12548, 13098).threat
assert(purePower.contributions.attack_power < 0 and purePower.contributions.strength > 0)
check(purePower.delta, (7 * 2 * 1.1 - 12) * .3, "Equal crit leaves the verified AP conversion")
assert(not purePower.attackUncertainty and rating:ReliableGain(purePower))

local centurion = facts(10740)
local function referenceScore(chosen, lv, item)
    local context = rating:GetGuideContext("Paladin", chosen, "LEVELING", lv, "Human", "Alliance")
    return rating:GetReferenceCandidate(context, item, "Legs").score, context
end
for _, lv in ipairs({58, 59, 58}) do
    local points = referenceScore("Retribution", lv, centurion)
    local rate = lv == 58 and .0524 or .0518
    check(points, 15 * 1.6 + 15 * rate * .7 * 7, "level-specific reference cache")
end
local combined, protection = referenceScore("Protection", 58, centurion)
local threatOnly
for _, purpose in ipairs(rating:GetPurposeContexts(protection)) do
    if purpose.purpose.id == "threat" then
        threatOnly = rating:GetReferenceCandidate(purpose, centurion, "Legs").score
    end
end
assert(threatOnly and combined > threatOnly, "Threat inherited the combined reference score")
check(threatOnly, 15 * 2 * .3, "purpose-specific reference cache")
assert(#H.errors == 0, table.concat(H.errors, "\n"))
'''
        self.lua_run(SETUP + body)
