"""Forever phase routing and independent evidence boundaries."""
import json
import os
import unittest
from unittest.mock import patch

from tests import test_forever_guide_performance as guide
from tools.forever_raid_progression import compile_progression
from tools.project import ROOT


class ProgressionTests(unittest.TestCase):
    def test_prior_tier_and_quarantine(self):
        directory = ROOT / "data/canonical/forever"
        review = json.loads((directory / "raid_progression.json").read_text())
        catalog = json.loads((directory / "discovery.json").read_text())
        earlier = dict(phase="pre-raid", method="crafted", recipe="Plan", status="verified", sources=["a"])
        item = dict(phase="pre-raid", status="verified", name="Older", routes=[earlier])
        catalog["items"] = {"1": item, "228166": item, "228166:2": item}
        self.assertEqual(compile_progression(catalog, review)["routes"], {})
        earlier["verified_through"] = ["raid-1"]
        routes = compile_progression(catalog, review)["routes"]
        self.assertEqual(list(routes), ["1"])
        self.assertFalse(routes["1"][0]["new"])
        self.assertTrue(routes["1"][0]["verified"])
        review["client"]["highest_push"] -= 1
        with self.assertRaises(ValueError):
            compile_progression(catalog, review)

    def test_independent_acquisition_and_set_evidence(self):
        directory = ROOT / "data/canonical/forever"
        catalog = json.loads((directory / "discovery.json").read_text())
        review = json.loads((directory / "raid_progression.json").read_text())
        key = "17064"
        item = catalog["items"][key]
        item["status"] = "provisional"
        item["routes"] = [dict(status="verified", phase="raid-1", activity="Hyjal Summit",
                               method="quest", sources=["a"], quest="Quest", unlock="Unknown"),
                          dict(status="verified", phase="future", method="craft", sources=["b"])]
        review["sets"] = [dict(name="Test", status="verified", source="test", classes=["Paladin"],
                               pieces=[dict(key=key, status="verified")], bonuses=[])]
        result = compile_progression(catalog, review)
        self.assertEqual(len(result["routes"][key]), 1)
        self.assertFalse(result["routes"][key][0]["verified"])
        self.assertEqual(result["sets"][0]["pieces"], [])
        item["status"] = "verified"
        result = compile_progression(catalog, review)
        self.assertEqual(result["sets"][0]["pieces"][0]["key"], key)
        self.assertEqual(result["routes"][key][0]["quest"], "Quest")


class RaidReplay(unittest.TestCase):
    lua_run = guide.ForeverGuidePerformanceTests.lua_run

    @classmethod
    def setUpClass(cls):
        guide.ForeverGuidePerformanceTests.setUpClass()
        cls.lua = guide.ForeverGuidePerformanceTests.lua

    def test_reviewed_live_phase_clock_and_open_session(self):
        self.lua_run(r'''
local H=dofile("tests/lua_ui_harness.lua")
local ui=H.load("forever",false)
local addon=BigBiSList
-- UTC 2026-12-09 23:00, independently of the compiled timestamp.
local opening=1796857200
for _,region in ipairs({"US","EU","KR","TW"}) do
    assert(addon:GetLivePhaseKey(opening-1,region)=="PR")
    assert(addon:GetLivePhaseKey(opening,region)=="raid-1")
    assert(addon:GetLivePhaseKey(opening+7*86400,region)=="raid-1")
end
assert(not addon:GetLivePhaseKey(opening,"XX"))
local now,region=opening-1,"US"
GetServerTime=function() return now end
GetCurrentRegionName=function() return region end
local timer
C_Timer=C_Timer or {}
C_Timer.NewTimer=function(delay,callback)
    timer={delay=delay,fire=callback,Cancel=function(t) t.cancelled=true end}
    return timer
end
addon:SetContentMode("endgame")
addon:SetSelection("Paladin","Retribution","PR","By Slot")
ui:CreatePhaseBar(CreateFrame("Frame",nil,UIParent))
local function live(phase)
    for name,button in pairs(ui.phaseButtons) do
        assert((button.label:GetText():find("Live",1,true)~=nil)==(name==phase),name)
    end
end
live("PR")
assert(timer and timer.delay==1 and not timer.cancelled)
now=opening
timer.fire()
live("raid-1")
assert(ui:GetSelection().phase=="PR" and addon:GetAvailabilityPhaseIndex("PR")==2)
addon:SetSelection("Paladin","Retribution","raid-1","By Slot")
ui.phaseSelector:Refresh()
live("raid-1")
region="XX"
ui.phaseSelector:Refresh()
live(nil)
region,now="EU",nil
time=function() return opening+1 end
ui.phaseSelector:Refresh()
live(nil)
assert(ui:GetSelection().phase=="raid-1")
GetServerTime=function() error("clock unavailable") end
ui.phaseSelector:Refresh()
live(nil)
''')

    def test_stale_phase_and_raid_restore(self):
        setup = guide.SETUP.split('local ui = H.load("forever", true)')[0]
        for phase, expected, tab in (("retired", "PR", "Enhance"), ("raid-1", "raid-1", "Enhance")):
            with self.subTest(phase=phase):
                self.lua_run("""
BigBiSListCharDB = {forever = {defaultsVersion = 20, foreverLevelingMigrated = true,
    selection = {class = "Paladin", spec = "Retribution", mode = "endgame", phase = "%s",
        tab = "Enhance", lastTabs = {endgame = "Enhance", leveling = "Gear Guide"}},
    raidViews = {bisList = {groupBy = "raids", newOnly = true}}}}
local ui = H.load("forever", true)
local selection = ui:GetSelection()
assert(selection.phase == "%s" and selection.tab == "%s", selection.phase .. "/" .. selection.tab)
if ui:IsRaidTier() then
    assert(ui:GetViewState("By Slot").newOnly and ui:GetViewState("By Slot").groupBy == "raids")
end
""" % (phase, expected, tab), setup)

    def test_ironfeather_cross_links_do_not_confer_ranks_or_recipes(self):
        self.lua_run("""
local published = BigBiSListData.published_gear
local expected = {[15066] = {"Chest", 5, "Good", 19086}, [15067] = {"Shoulder", 3, "Option", 19062}}
for item, facts in pairs(expected) do
    local count, spells = 0, 0
    for slot, claims in pairs(published.profiles.Druid.Balance.PR) do
        for _, claim in ipairs(claims) do
            if claim.item == item then
                assert(slot == facts[1] and claim.positions[1] == facts[2] and claim.grade == facts[3],
                    "Ironfeather cross-link promoted to " .. slot .. " for " .. item)
                count = count + 1
            end
        end
    end
    for _, route in ipairs(published.acquisition[tostring(item)]) do
        if route.spell_id then
            assert(route.spell_id == facts[4], "Wrong crafting spell for " .. item)
            spells = spells + 1
        end
    end
    assert(count == 1 and spells > 0, "Lost supported Ironfeather evidence")
end
""")

    def test_phase_controls(self):
        with patch.dict(os.environ, BBL_FOREVER_RUNTIME_ROOT=os.environ.get("BBL_FOREVER_RUNTIME_ROOT") or str(ROOT), BBL_TEST_EXACT_TOC="1"):
            self.lua_run('dofile("tests/replay_forever_raid.lua")(H, ui, addon, rating)',
                         guide.SETUP.replace("level, worn = 49", "level, worn = 60"))
