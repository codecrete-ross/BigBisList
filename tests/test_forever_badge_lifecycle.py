"""Corner widget redraws, semantic snapshots, and pooled texture state."""
import json
import os
from pathlib import Path
import re
import subprocess
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

from tests import test_forever_acquisition_highlights as acquisition
from tools.forever_regression import TimingThresholdMiss


BAGANATOR = r'''
local contents = {link(901002)}
GetContainerNumSlots = function(bag) return bag == 0 and #contents or 0 end
GetContainerItemLink = function(bag, slot) return bag == 0 and contents[slot] end
GetContainerItemID = function(bag, slot) return idOf(GetContainerItemLink(bag, slot)) end
local plugin, widget, redraws
local button = row(UIParent, 1); button:SetSize(36,36)
local function redraw()
    button.BGR = {itemLink=contents[1], itemLocation={bagID=0,slotIndex=1}}
    widget:Hide()
    local visible = plugin.update(widget, button.BGR)
    if visible then widget:Show() end
    return visible
end
Baganator={Constants={RefreshReason={ItemWidgets="widgets"}}, API={
    RegisterCornerWidget=function(_,_,update,init) plugin={update=update,init=init} end,
    IsCornerWidgetActive=function() return true end,
    RequestItemButtonsRefresh=function()
        redraws=(redraws or 0)+1
        if widget then C_Timer.After(0,redraw) end
    end,
}}
highlights:Initialize(); H.settle()
widget=plugin.init(button)
local container=CreateFrame("Frame",nil,button); container:SetAllPoints(button)
widget:SetParent(container); widget:SetPoint("TOPRIGHT",button,"TOPRIGHT",-2,-2)
redraw(); H.settle()
assert(widget:IsVisible() == (expectStorageBadge ~= false), "Unexpected storage badge decision")
'''


class BadgeLifecycleTests(unittest.TestCase):
    def test_paper_doll_positive_cue_clears_before_work_runs(self):
        self.run_lua(r'''
-- A controlled, reviewed cue for the exact worn helmet. Use the real held
-- comparison, decision subscription, PaperDoll hook and native badge painter.
local gear = BigBiSListData.published_gear
gear.sources["fixture/1"] = {publisher="Fixture", url="https://example.invalid/"}
gear.profiles.Paladin.Protection.PR.Head = {{
    id="fixture", item=901001, identity="901001", slot="Head", positions={1}, source="fixture/1",
    situations={"multiple-targets"},
    advice={{situation="multiple-targets", reason="Fixture value against several targets."}},
}}
addon:GetCharacterDB().encounterAssumptions = {targets="multiple"}
addon:GetAccountDB().profile.gearHighlights.equipment = true
PaperDollFrame = CreateFrame("Frame", nil, UIParent)
local head = row(PaperDollFrame, 1, "CharacterHeadSlot")
head:SetSize(36,36)
local native = 0
PaperDollItemSlotButton_Update = function(button) assert(button==head); native=native+1 end
highlights:Initialize()
H.settle()
PaperDollItemSlotButton_Update(head)
H.settle()
local function visible()
    local cue = assert(mark(head, 901001), "Expected a situational helmet mark")
    assert(cue.situation=="multiple-targets")
    for _, frame in ipairs(H.frames) do
        if frame.parent==head and frame.corner and frame.bis and frame:IsVisible() then
            assert(frame.corner:IsVisible())
            return frame
        end
    end
    error("No visible equipped helmet glyph")
end
local glyph=visible()
H.equipped[1]=nil
PaperDollItemSlotButton_Update(head)
assert(not glyph:IsShown() and not highlights:GetDisplayOffer(head) and not mark(head,901001))
H.equipped[1]=901001
PaperDollItemSlotButton_Update(head)
H.settle()
visible()
assert(native==3 and #H.errors==0,table.concat(H.errors,"\\n"))
''')

    def test_native_equipment_display_controls(self):
        runtime = Path(os.environ.get("BBL_FOREVER_RUNTIME_ROOT", acquisition.ADDON_DIR))
        result = subprocess.run(
            [self.lua, "tests/replay_forever_item_displays.lua", str(runtime / "ForeverItemDisplays.lua")],
            cwd=acquisition.ADDON_DIR, capture_output=True, text=True, timeout=15,
        )
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("Passed 16 native equipment adapters", result.stdout)

    setUpClass = classmethod(acquisition.AcquisitionHighlightTests.setUpClass.__func__)
    run_lua = acquisition.AcquisitionHighlightTests.run_lua

    def test_visible_badge_work_shares_the_active_frame_budget(self):
        self.run_lua(r'''
local elapsed, visible, combat, window = 0, true, false, false
debugprofilestop = function() return elapsed end
InCombatLockdown = function() return combat end
ui.IsWindowRequested = function() return window end
highlights.HasVisibleBindings = function() return visible end
local function oneFrame(phase, alreadySpent)
    H.now = H.now + 1/60
    ui:RecordAddonTime("host callback", alreadySpent)
    local job = rating:QueueWork(-3, function(step)
        for _ = 1, 100 do step(); elapsed = elapsed + 0.125 end
    end, function() return true end)
    if phase then highlights:ConfigureBadgeJob(job, phase) end
    local before = elapsed
    rating:DispatchWork()
    job:Cancel()
    return elapsed - before
end
assert(oneFrame("comparison", 0.25) == 0.125, "Closed-window badges missed their remaining slice")
assert(oneFrame("comparison", 0.625) == 0 and oneFrame("ownership", 0.625) == 0,
    "Badge work ran after a closed-window callback exhausted the frame")
assert(oneFrame(nil, 0) <= 0.5)
window = true
for _, phase in ipairs({"comparison", "ownership"}) do
    local spent = oneFrame(phase, 0.625)
    assert(spent >= highlights.visibleBudgetMs - 0.625 and spent + 0.625 <= 2,
        "Open-window badges did not share the active frame")
end
window, visible = false, false
assert(oneFrame("ownership", 0) == 0.375)
visible, combat = true, true
assert(oneFrame("quest", 0) == 0.375, "Combat left no headroom for dispatcher overhead")
''')

    def test_saved_viewport_precedes_passive_badges_with_an_open_window(self):
        self.run_lua(r'''
local elapsed, combat = 0, false
debugprofilestop = function() return elapsed end
InCombatLockdown = function() return combat end
ui.IsWindowRequested = function() return true end
highlights.HasVisibleBindings = function() return true end
local function firstWork(saved)
    H.now = H.now + 1/60
    ui.hasRenderedContent = nil
    local order = {}
    local badge = rating:QueueWork(-4, function()
        order[#order + 1] = "badge"
        elapsed = elapsed + 0.125
    end, function() return true end)
    highlights:ConfigureBadgeJob(badge, "inputs")
    local viewport = rating:QueueWork(0, function()
        order[#order + 1] = "viewport"
        ui.hasRenderedContent = true
        elapsed = elapsed + 0.125
    end, function() return true end)
    viewport.restoringView, viewport.viewportBuild = saved, saved
    rating:DispatchWork()
    assert(#order == 2, "An eligible job was starved")
    assert(ui:GetPerformanceStats().frameTime <= rating:GetFrameBudget(), "Visible work exceeded the frame budget")
    return order[1]
end
assert(firstWork(true) == "viewport", "A passive badge delayed the remembered table")
assert(firstWork(false) == "badge", "A new table preempted the visible badge lane")
combat = true
assert(firstWork(true) == "badge", "Combat used the out-of-combat viewport priority")
''')

    def test_oldest_visible_job_advances_while_higher_priorities_keep_arriving(self):
        self.run_lua(r'''
local elapsed, window = 0, false
debugprofilestop = function() return elapsed end
ui.IsWindowRequested = function() return window end
highlights.HasVisibleBindings = function() return true end
local function underPressure(priorCost)
    local completed = false
    local job = rating:QueueWork(-3, function(step)
        for _ = 1, 16 do step(); elapsed = elapsed + 0.125 end
        completed = true
    end, function() return true end)
    highlights:ConfigureBadgeJob(job, "comparison")
    local arrivals = {}
    for _ = 1, 80 do
        H.now = H.now + 1/60
        ui:RecordAddonTime("earlier callback", priorCost)
        local prerequisite = rating:QueueWork(-5, function(step)
            for _ = 1, 2 do step(); elapsed = elapsed + 0.125 end
        end, function() return true end)
        highlights:ConfigureBadgeJob(prerequisite, "ownership")
        arrivals[#arrivals + 1] = prerequisite
        rating:DispatchWork()
        assert(ui:GetPerformanceStats().frameTime <= rating:GetFrameBudget(), "Visible work exceeded the frame budget")
        if completed then break end
    end
    assert(completed, "Higher-priority arrivals starved the oldest visible comparison")
    for _, arrival in ipairs(arrivals) do if not arrival.finished then arrival:Cancel() end end
end
underPressure(0.125)
window = true
underPressure(0.625)
''')

    def test_exact_tooltip_and_waiting_badges_share_dispatcher_work(self):
        script = acquisition.FIXTURE.replace('H.load("forever")', 'H.load("forever", true)') + r'''
local contents = {link(901002), link(901006), link(901007)}
local panel, native = bagView(contents)
panel:Hide()
local source = BigBiSListData.guide_index
source.data, source.classes = BigBiSListData.stat_rank, {}
GetBuildInfo = function() return "Forever", "71139" end
UnitGUID = function(unit) return unit == "player" and "fixture" end
GetTimePreciseSec = function() return H.now end
local plugin
Baganator = {API = {RegisterCornerWidget = function(_, _, update, init)
    plugin = {update = update, init = init}
end}}
local button = row(UIParent, 1)
button.GetBagID = function() return 0 end
button.BGR = {itemID = 901002, itemLink = contents[1], itemLocation = {bagID = 0, slotIndex = 1}}
function GameTooltip:GetPrimaryTooltipInfo() return self.fixtureInfo end
function GameTooltip:SetBagItem(bag, slot)
    self.fixtureInfo = {getterName = "GetBagItem", getterArgs = {bag, slot}}
    self:SetHyperlink(contents[slot]); self:Show()
end
addon:InitUIEvents()
highlights:Initialize()
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
local badge = plugin.init(button)
assert(plugin.update(badge, button.BGR) == false, "Baganator must park a pending decision until the addon publishes it")
panel:Show()
assert(not mark(native[1], 901002) and not badge:IsShown())
local compare, repeated = rating.GetStorageComparison, 0
function rating:GetStorageComparison(context, candidate, position, guid, verdictOnly)
    if verdictOnly and position == "0:1" then repeated = repeated + 1 end
    return compare(self, context, candidate, position, guid, verdictOnly)
end
GameTooltip:SetOwner(button, "ANCHOR_RIGHT"); GameTooltip:SetBagItem(0, 1)
assert(repeated == 0 and not mark(native[1], 901002), "The cold tooltip scored a copy in the native callback")
H.settle()
assert(mark(native[1], 901002), "Ready tooltip left the same native copy pending")
assert(plugin.update(badge, button.BGR) == true and badge.icon:GetTexture() == 135893)
assert(repeated <= 1)
local completed = repeated
GameTooltip:Hide()
for frame = 1, 90 do
    H.now = H.now + 1/60
    ui:RecordAddonTime("earlier callback", frame % 3 == 0 and 0.6 or 0.125)
    H.tick()
end
assert(not ui:IsWindowRequested() and mark(native[3], 901007), "Unhovered visible work stalled under pressure")
assert(repeated == completed, "Visible job rescored the tooltip's completed copy")
assert(#H.errors == 0, table.concat(H.errors, "\n"))
'''
        run = subprocess.run([self.lua, "-"], input=script, cwd=acquisition.ADDON_DIR,
                             encoding="utf-8", capture_output=True, timeout=120)
        self.assertEqual(run.returncode, 0, run.stderr or run.stdout)

    def test_current_owned_badges_retain_only_independent_catalog_changes(self):
        self.run_lua(r"""
local dependencies = addon.BadgeDependencies
local owned = {[1203] = "bag", [10804] = "bag"}
local before = {owned = owned, outside = "worn", groups = {Weapons = "held"}, ownedGroups = {Weapons = "held"},
    ownedObservationKey = "shield"}
local after = {owned = owned, outside = "worn", groups = {Weapons = "held plus reference"},
    ownedGroups = {Weapons = "held"}, ownedObservationKey = "shield"}
local mark = {currentOwnedComparison = true}
local function retains(value)
    return dependencies:Retains({groups = {}, stats = {}}, before, after, "Weapons", value)
end
assert(retains(mark), "An unowned reference item displaced a proved current badge")
local initial = {id=1203}
local function onlyAdditions(delta, old, new)
    local catalog = {observedVersion=4+delta, observed={first=old, second=new}}
    local inputs = {owned=owned, observed=4, originalObservations={first=initial}, inventory={catalog=catalog}}
    return dependencies:OnlyUnownedAdditions(inputs)
end
assert(onlyAdditions(1,initial,{id=12602}))
assert(not onlyAdditions(1,initial,{id=10804}))
assert(not onlyAdditions(1,initial,{}))
assert(not onlyAdditions(1,{id=1203},{id=12602}))
assert(not onlyAdditions(2,initial,{id=12602}))
assert(not onlyAdditions(1,initial,nil))
assert(not retains({appearance = {futureLevel = 60}}), "A future badge reused an older comparison pool")
after.ownedObservationKey = "changed shield"
assert(not retains(mark), "Changed facts for an owned item reused the current badge")
after.ownedObservationKey = before.ownedObservationKey
after.ownedGroups.Weapons = "changed held copy"
assert(not retains(mark), "A changed physical group reused the current badge")
after.ownedGroups.Weapons = before.ownedGroups.Weapons
after.outside = "changed worn inputs"
assert(not retains(mark), "A changed worn scope reused the current badge")
after.outside = before.outside
mark.situation = "build"
assert(not retains(mark), "A situation-only cue inherited the current owned shortcut")
""")

    def replay_recorded_bags(self, fps, mode, source, target="-", *, build="71139", cadence="fixed"):
        measures_reopened_badges = mode in {"mixed", "partial", "vendor-change", "chest-change", "chest-after", "chest-overlap"}
        env = {**os.environ, "BBL_BAG_SEED_REPORT_ONLY": "1", "BBL_BAG_REPLAY_REPORT_ONLY": "1"}
        run = subprocess.run(
            [self.lua, "tests/replay_forever_preparation.lua", str(fps), "Gear Guide", source, target,
             "-", "300", build, "-", "default", mode, "-", "-", "bags", "-", cadence],
            cwd=acquisition.ADDON_DIR, capture_output=True, encoding="utf-8", timeout=150, env=env,
        )
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        lines = run.stdout.splitlines()
        if mode == "seed":
            target_result = [line for line in lines if line.startswith("bag_seed_target_met=")]
            times = [line for line in lines if line.startswith("bag_seed_draw_frames=")]
            self.assertIn(target_result, (["bag_seed_target_met=true"], ["bag_seed_target_met=false"]), run.stdout)
            self.assertEqual(len(times), 1, run.stdout)
            self.assertTrue(Path(target).is_file() and Path(target).stat().st_size, run.stdout)
            if target_result[0].endswith("false"):
                return f"Forever {build} cold bag badge draws exceeded their frame deadline. {times[0]}"

        if measures_reopened_badges:
            outcomes = [line for line in lines if line.startswith("bag_replay_target_met=")]
            misses = [line for line in lines if line.startswith("bag_timing_miss\t")]
            self.assertEqual(outcomes, [f"bag_replay_target_met={str(not misses).lower()}"], run.stdout)
            for line in misses:
                match = re.fullmatch(r"bag_timing_miss\t[^\t]+\tobserved=(\d+)\tlimit=(\d+)", line)
                self.assertIsNotNone(match, run.stdout)
                self.assertGreater(int(match[1]), int(match[2]), run.stdout)
            if misses:
                measurements = "\n".join(misses)
                raise TimingThresholdMiss(f"Forever {build} {mode} at {fps} FPS exceeded the badge timing target.\n{measurements}")

    def test_bag_timing_requires_a_successful_replay_and_consistent_receipt(self):
        miss = "bag_timing_miss\tchanged badge settlement\tobserved=221\tlimit=180\n"
        late = miss + "bag_replay_target_met=false\n"
        with patch.object(subprocess, "run", return_value=subprocess.CompletedProcess([], 0, late, "")):
            with self.assertRaisesRegex(TimingThresholdMiss, "observed=221") as result:
                self.replay_recorded_bags(60, "chest-after", "character.lua")
            self.assertIn("limit=180", str(result.exception))
        for exit_code, output, error in (
            (1, late, "final chest verdict on 0:5"),
            (0, "bag_replay_target_met=false\n", ""),
            (0, late.replace("observed=221", "observed=170"), ""),
        ):
            with self.subTest(exit_code=exit_code, output=output):
                with patch.object(subprocess, "run", return_value=subprocess.CompletedProcess([], exit_code, output, error)):
                    with self.assertRaises(AssertionError) as result:
                        self.replay_recorded_bags(60, "chest-after", "character.lua")
                    self.assertIs(type(result.exception), AssertionError)

    def test_original_bag_exclusions_and_independent_equipped_gains(self):
        pin = acquisition.ADDON_DIR / "docs/internal/forever-api-builds.json"
        build = json.loads(pin.read_text(encoding="utf-8"))["live"]["build"].rsplit(".", 1)[1]
        for client in ("71139", build):
            for mode in ("historical", "proof", "proof-empty"):
                with self.subTest(client=client, mode=mode):
                    self.replay_recorded_bags(60, mode, "-", build=client)

    def test_recorded_inventory_draw_deadlines(self):
        with TemporaryDirectory() as directory:
            cache = str(Path(directory) / "character.lua")
            late = self.replay_recorded_bags(60, "seed", "-", cache)
            for fps, mode in ((60, "login"), (60, "reload"), (20, "relog"), (144, "variable"),
                              (60, "chest-control"), (20, "chest-change"), (60, "chest-change"), (60, "chest-after"),
                              (60, "chest-overlap"), (60, "vendor-change"),
                              (60, "mixed"), (60, "partial"), (60, "damaged-badges"), (144, "chest-change"),
                              (144, "mixed"), (144, "vendor-change")):
                with self.subTest(fps=fps, mode=mode):
                    self.replay_recorded_bags(fps, mode, cache, cadence="variable" if fps == 144 else "fixed")
            if late:
                raise TimingThresholdMiss(late)

    def test_live_build_first_draw_of_recorded_inventory(self):
        pin = acquisition.ADDON_DIR / "docs/internal/forever-api-builds.json"
        build = json.loads(pin.read_text(encoding="utf-8"))["live"]["build"].rsplit(".", 1)[1]
        with TemporaryDirectory() as directory:
            saved = str(Path(directory) / f"character-{build}.lua")
            late = self.replay_recorded_bags(60, "seed", "-", saved, build=build)
            with self.subTest(build=build, mode="reload"):
                self.replay_recorded_bags(60, "reload", saved, build=build)
            if late:
                raise TimingThresholdMiss(late)

    def test_installed_category_layout_assigns_and_arbitrates_grouped_slots(self):
        root = Path(os.environ.get("BBL_HOST_ADDONS", "G:/Battle.net Games/World of Warcraft/_forever_/Interface/AddOns"))
        if not (root / "Baganator/CategoryViews/BagLayout.lua").is_file():
            self.skipTest("Set BBL_HOST_ADDONS to the Baganator 870 / Syndicator 293 AddOns directory")
        self.run_lua("dofile('tests/replay_forever_category.lua')(H, highlights, ui, [=[" + root.as_posix() + "]=])")

        def hover(host, wrong_family="", without_corner=False):
            window = "open" if host == "baganator-cached" else "closed"
            return subprocess.run(
                [self.lua, "tests/replay_forever_idle.lua", "check", "-", "-", "-", "60", "0"],
                env={**os.environ, "BBL_HOST_ADDONS": str(root), "BBL_HOVER_HOST": host,
                     "BBL_HOVER_CACHE": "cold", "BBL_HOVER_WINDOW": window, "BBL_GUID_ONLY_REPLAY": "1",
                     "BBL_CLASSIFY_BAGS": "", "BBL_REPLAY_WRONG_FAMILY": wrong_family,
                     "BBL_REPLAY_NO_BADGE_CORNER": "1" if without_corner else "0"},
                cwd=acquisition.ADDON_DIR, capture_output=True, encoding="utf-8", timeout=120,
            )

        for host, template, getter in (
            ("native", "ContainerFrameItemButtonTemplate", "GetBagItem"),
            ("baganator", "BaganatorRetailLiveContainerItemButtonTemplate", "GetBagItem"),
            ("baganator-cached", "BaganatorRetailCachedItemButtonTemplate", "GetHyperlink"),
        ):
            with self.subTest(host=host):
                run = hover(host)
                self.assertEqual(run.returncode, 0, run.stderr + run.stdout)
                self.assertIn(f"bag-button-template\t{host}\t{template}\t{getter}", run.stdout)
        with self.subTest(host="baganator-cached without the badge corner"):
            run = hover("baganator-cached", without_corner=True)
            self.assertEqual(run.returncode, 0, run.stderr + run.stdout)
        for family, template in (("live", "LiveContainerItemButton"), ("cached", "CachedItemButton")):
            with self.subTest(family=family):
                run = hover("baganator" if family == "live" else "baganator-cached", family)
                self.assertNotEqual(run.returncode, 0)
                self.assertIn(f"Wrong bag button family selected by the Forever pool: BaganatorClassic{template}Template",
                              run.stderr)

    def test_away_bank_cached_category_and_owner_reconciliation(self):
        root = Path(os.environ.get("BBL_HOST_ADDONS", "G:/Battle.net Games/World of Warcraft/_forever_/Interface/AddOns"))
        if not (root / "Baganator/CategoryViews/BankViewCharacterTabsAsBagsView.lua").is_file():
            self.skipTest("Set BBL_HOST_ADDONS to the installed Baganator and Syndicator directory")
        self.run_lua("dofile('tests/replay_forever_category.lua')(H, highlights, ui, [=[" + root.as_posix() + "]=], 'bank')")

    def test_fresh_session_category_first_draw_and_reopen(self):
        self.check_first_draw()

    def test_fresh_session_situation_first_draw_and_reopen(self):
        self.check_first_draw(with_situation=True)

    def check_first_draw(self, with_situation=False):
        root = Path(os.environ.get("BBL_HOST_ADDONS", "G:/Battle.net Games/World of Warcraft/_forever_/Interface/AddOns"))
        if not (root / "Baganator/ItemViewCommon/Layouts.lua").is_file():
            self.skipTest("Set BBL_HOST_ADDONS to the installed Baganator and Syndicator directory")
        with TemporaryDirectory() as directory:
            path = Path(directory, "character.lua").as_posix()
            for mode in ("seed", "visible", "after"):
                fixture = acquisition.FIXTURE.replace('H.load("forever")', 'H.load("forever",true)')
                if mode != "seed":
                    fixture = fixture.replace("local ui = H.load", "BigBiSListCharDB = dofile([=[" + path + "]=])\nlocal ui = H.load")
                call = ("dofile('tests/replay_forever_category_restore.lua')(H,addon,[=[" + root.as_posix() +
                        "]=],'" + mode + "',[=[" + path + "]=]," + ("true" if with_situation else "false") + ")")
                result = subprocess.run([self.lua, "-"], input=fixture + call, cwd=acquisition.ADDON_DIR,
                                        encoding="utf-8", capture_output=True, timeout=120)
                self.assertEqual(result.returncode, 0, mode + " " + result.stderr + result.stdout)

    def test_logout_keeps_three_sessions_and_counts_unobserved_rows(self):
        self.run_lua(r'''
GetTimePreciseSec = function() return H.now end
local character = {badgeDiagnostics = {version=1, sessions=false}}
for session = 1, 4 do
    dofile("BadgeDiagnostics.lua")
    local observer = addon.BadgeDiagnostics
    local panel = CreateFrame("Frame", nil, UIParent)
    for id = 1, session + 35 do
        local button = row(panel, id)
        observer:Present(panel, "vendor", button, id, link(901004))
        if id % 2 == 0 then observer:Stage(button, "verdict", true) end
    end
    observer:RecordFrameCost(H.now, 0.4)
    observer:RecordFrameCost(H.now, 0.8)
    H.now = H.now + 1/60
    observer:RecordFrameCost(H.now, 0)
    observer:Save(character)
end
local sessions = character.badgeDiagnostics.sessions
assert(#sessions == 3)
for index, snapshot in ipairs(sessions) do
    local count = index + 36
    assert(snapshot.totals.rows == count and snapshot.totals.earnedUnshown == math.floor(count / 2))
    assert(snapshot.totals.unresolved == count - math.floor(count / 2))
    assert(#snapshot.openings[1].details == 30)
    local cost = snapshot.openings[1].summary.frameCpu
    assert(cost.frames == 2 and math.abs(cost.peakMs - 1.2) < 0.001)
    assert(cost.histogram[1] == 1 and cost.histogram[4] == 1)
end
''')

    def test_live_category_rebind_and_pending_location_recover_without_hover(self):
        self.run_lua(r'''
local contents = {link(901002), link(901006)}
local nativePanel, native = bagView(contents)
local readable, reads = false, 0
GetContainerItemID = function(_, slot) return idOf(contents[slot]) end
GetContainerItemLink = function(_, slot) reads = reads + 1; if slot ~= 1 or readable then return contents[slot] end end
local location, old = {bagID=0,slotIndex=1}, nil
local button = row(UIParent,1)
button.SetID = function(self, index) self.slotIndex=index end
local plugin, widget, refreshes, repair
local function draw()
    widget:Hide()
    local answer = plugin.update(widget, button.BGR)
    if answer then widget:Show() end
    return answer
end
Baganator={API={
    RegisterCornerWidget=function(_,_,update,init) plugin={update=update,init=init} end,
    IsCornerWidgetActive=function() return true end,
    RequestItemButtonsRefresh=function()
        refreshes=(refreshes or 0)+1
        if widget then C_Timer.After(0,function()
            if repair then button.BGR.itemLink=contents[1];repair=false end
            draw()
        end) end
    end,
}}
addon:InitUIEvents()
highlights:Initialize(); H.settle()
widget=plugin.init(button)
button.BGR={itemID=901002}
assert(draw()==false,"a subscribed location must yield the corner without requesting a host retry")
button.BGR.itemLocation=location
assert(draw()==false,"an occupied slot must park until its link is available")
local before = reads
for _ = 1, 20 do assert(draw() == false) end
assert(reads == before, "Pending host retries kept querying the unreadable physical link")
local owned=ui:GetOwnedSnapshot()
assert(owned.bagsIncomplete and not owned.locationReadability["0:1"],"partial ownership was marked complete")
button:Hide();button:Show()
button.BGR.itemLink=contents[1]
readable=true
H.fireEvent("BAG_UPDATE_DELAYED")
for i=1,150 do H.now=H.now+1/60;H.tick() end
assert(not ui.currentOwned.bagsIncomplete and ui.currentOwned.carriedSlots[0][1].item_link==contents[1])
assert(mark(native[1],901002) and widget:IsVisible() and mark(button,901002),"stationary publication did not recover")
old=button.BGR
button.BGR={itemID=901006,itemLink=contents[2],itemLocation={bagID=0,slotIndex=2}}
button:SetID(2)
assert(not mark(button,901002),"old category binding survived a silent SetID reuse")
H.settle()
assert(not widget:IsVisible() and draw()==false,"completed negative must settle")
assert(plugin.update(widget,old)==false and not mark(button,901002),"stale callback republished old slot")
button.BGR={itemID=901002,itemLink=contents[1],itemLocation={bagID=0,slotIndex=1}}
button:SetID(1);H.settle()
assert(widget:IsVisible() and mark(button,901002),"silently restored slot should paint")
button.BGR={itemLocation={bagID=0,slotIndex=3}}
assert(draw()==false,"readable empty slots should settle")
button.GetBagID=function() return 0 end
button.BGR={itemID=901002}
readable=false
assert(draw()==false)
readable,repair=true,true
H.fireEvent("BAG_UPDATE_DELAYED")
for i=1,50 do H.now=H.now+1/60;H.tick() end
assert(widget:IsVisible() and mark(button,901002),"erased BGR location and link did not rehydrate")
''')

    def test_baganator_badge_uses_actual_gain_tier_around_the_glyph(self):
        self.run_lua(r'''
local deltas={1,3,7,15}
for i,delta in ipairs(deltas) do item(901001+i,"Head",6+delta,0) end
''' + BAGANATOR + r'''
local colors={{30,255,0},{0,112,221},{163,53,238},{255,128,0}}
for i,c in ipairs(colors) do
    contents[1]=link(901001+i)
    ui.currentOwned=ui:BuildOwnedItems()
    rating:GetGearSnapshotKey(ui.currentOwned)
    highlights:InvalidateStorage();redraw();H.settle()
    H.expectBadgeArt(widget, widget.icon, 135893, {c[1]/255, c[2]/255, c[3]/255})
end
''')

    def test_failed_baganator_registration_is_isolated_and_recovers_once(self):
        self.run_lua(r'''
local attempts=0
Baganator={API={RegisterCornerWidget=function()
    attempts=attempts+1
    if attempts==1 then error("Baganator not ready") end
end}}
assert(pcall(highlights.Initialize,highlights),"Optional integration aborted initialization")
for i=1,5 do H.fireEvent("ADDON_LOADED","UnrelatedAddon");H.settle() end
assert(attempts==1,"Unrelated load events retried optional integration")
H.fireEvent("PLAYER_ENTERING_WORLD");H.settle()
assert(attempts==2,"Integration did not recover when the client was ready")
H.fireEvent("ADDON_LOADED","Baganator");H.settle()
assert(attempts==2,"Successful integration was registered twice")
''')

    def test_bag_badge_uses_strongest_purpose_instead_of_the_first_gain(self):
        self.run_lua(r'''
item(901002,"Head",7,15)
local getContext=rating.GetContext
function rating:GetContext(class,spec,...)
    local context=getContext(self,class,spec,...)
    if context and spec=="Protection" and not context.purpose then
        context.referenceScenario.purpose_models={
            {id="survival",label="Survival",weights={{1,60,{stamina=1}}}},
            {id="threat",label="Threat",weights={{1,60,{intellect=1}}}},
        }
    end
    return context
end
''' + BAGANATOR + r'''
local compared=assert(mark(button,901002))
local rows=addon.Widgets:PurposeRows(compared.result)
assert(#rows==2 and rows[1].verdict=="Best owned" and rows[2].verdict=="Best owned")
assert(compared.storageAction==rows[2].result.equipSwap,"Bag badge chose the first purpose instead of the strongest")
H.expectBadgeArt(widget, widget.icon, 135893, {1, 128/255, 0})
''')

    def test_unverified_effect_in_the_actual_storage_swap_prevents_an_upgrade_badge(self):
        self.run_lua(r'''
local expectStorageBadge = false
local fields = BigBiSListData.stat_rank.item_fields
fields[6], fields[7] = "unreadable_effects", "missing_effects"
items["901002"][6], items["901002"][7] = true, {"equip: 900052 Unknown charge"}
''' + BAGANATOR + r'''
local item = assert(rating:GetTooltipItem(901002, contents[1]))
local context = assert(rating:GetContext("Paladin", "Protection", "LEVELING", level, ui:BuildOwnedItems()))
local result = assert(rating:GetStorageComparison(context, item, "0:1"))
assert(result.status == "best_owned" and result.conditional and result.equippedComparison.delta > 0)
assert(not mark(button, 901002))
''')

    def test_same_gear_snapshot_does_not_hide_or_rescore_a_warm_badge(self):
        self.run_lua(BAGANATOR + r'''
local comparisons=0
local compare=rating.GetStorageComparison
rating.GetStorageComparison=function(self,...)
    comparisons=comparisons+1;return compare(self,...)
end
local previous=assert(mark(button,901002)).result
local refreshes=redraws
for i=1,20 do
    -- A non-gear bag change produces a new snapshot, with identical gear.
    local owned=ui:BuildOwnedItems()
    rating:GetGearSnapshotKey(owned)
    ui.currentOwned=owned
    assert(redraw(), "An unchanged physical item lost its badge before refresh")
    highlights:ScheduleRefresh();H.settle()
    assert(widget:IsVisible() and mark(button,901002).result==previous)
end
assert(comparisons==0 and redraws==refreshes, "Warm bag redraws must reuse completed advice")
-- A real equipment change must discard the old comparison.
H.equipped[1]=901004
ui.currentOwned=ui:BuildOwnedItems();rating:GetGearSnapshotKey(ui.currentOwned)
assert(not redraw(), "A genuinely stale upgrade survived an equipment change")
H.settle();assert(not widget:IsVisible() and not mark(button,901002))
''')

    def test_same_player_context_refresh_does_not_blank_a_badge(self):
        self.run_lua(BAGANATOR + r'''
local result=mark(button,901002).result
addon:RefreshTooltipPlayerContext()
assert(redraw(), "An unchanged spec refresh hid a completed badge")
H.settle();assert(widget:IsVisible() and mark(button,901002).result==result)
level=48;addon:RefreshTooltipPlayerContext()
assert(not redraw(), "Changed level must revalidate the badge")
H.settle();assert(widget:IsVisible())
''')

    def test_badge_recycling_restores_geometry_and_crop_for_clock_spec_and_empty(self):
        self.run_lua(BAGANATOR + r'''
H.expectBadgeArt(widget, widget.icon, 135893, {0, 112/255, 221/255})
local cue=rating.GetLevelingCue
rating.GetLevelingCue=function() return nil,49 end
level=48;addon:RefreshTooltipPlayerContext()
highlights:InvalidateStorage();H.settle()
H.expectBadgeArt(widget, widget.icon, "clock", {.72, .77, .84})
rating.GetLevelingCue=cue
level=47;addon:RefreshTooltipPlayerContext()
highlights:InvalidateStorage();H.settle()
H.expectBadgeArt(widget, widget.icon, 135893, {0, 112/255, 221/255})
contents[1]=nil
GetContainerNumSlots=function(bag) return bag == 0 and 1 or 0 end
assert(not redraw())
assert(not widget:IsVisible() and not widget.background:IsVisible() and not mark(button,901002))
contents[1]=link(901002)
addon.DetectPlayerSpec=function() return "Protection",{} end
addon:RefreshTooltipPlayerContext()
ui.currentOwned=ui:BuildOwnedItems();rating:GetGearSnapshotKey(ui.currentOwned)
highlights:InvalidateStorage();redraw();H.settle()
H.expectBadgeArt(widget, widget.icon, 135893, {0, 112/255, 221/255})
''')

    def test_reward_recycling_restores_sell_coin_and_upgrade_paint(self):
        self.run_lua(r'''
local panel=CreateFrame("Frame",nil,UIParent)
local a,b=row(panel,1),row(panel,2)
a.type,b.type="choice","choice";a.objectType,b.objectType="item","item"
a.Icon=a:CreateTexture();a.Icon:SetSize(36,36);a.Icon:SetPoint("LEFT")
b.Icon=b:CreateTexture();b.Icon:SetSize(36,36);b.Icon:SetPoint("LEFT")
panel.RewardButtons={a,b};QuestInfoFrame={rewardsFrame=panel}
local ids={901010,901011}
GetQuestItemLink=function(_,i) return link(ids[i]) end
GetQuestItemInfo=function(_,i) return "Reward",0,1,2,true,ids[i] end
QuestInfo_Display=function() end
highlights:Initialize();H.settle()
local overlay=b:GetChildren()
local coin="Interface\\MoneyFrame\\UI-GoldIcon"
assert(mark(b,901011).sellValue==50)
H.expectBadgeArt(overlay.corner, overlay.corner.symbol, coin, {.05, .05, .06})
ids[2]=901004;QuestInfo_Display();H.settle()
local upgrade=assert(mark(b,901004))
H.expectBadgeArt(overlay.corner, overlay.corner.symbol, 135893, {upgrade.appearance.r, upgrade.appearance.g, upgrade.appearance.b})
ids[2]=901011;QuestInfo_Display();H.settle()
assert(mark(b,901011).sellValue==50)
H.expectBadgeArt(overlay.corner, overlay.corner.symbol, coin, {.05, .05, .06})
''')


if __name__ == "__main__":
    unittest.main()
