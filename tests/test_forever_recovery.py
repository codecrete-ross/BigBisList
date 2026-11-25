"""Failure and recovery contracts for the shared Forever worker and item loader."""
import subprocess
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

from tests.test_addon_runtime_lua import find_lua51
from tests.test_forever_tooltips import FIXTURE
from tests.test_forever_guide_performance import SETUP
from tools.project import ADDON_DIR


class ForeverRecoveryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.lua = find_lua51()
        if not cls.lua:
            raise RuntimeError("Forever recovery checks require Lua 5.1")

    def run_lua(self, code):
        result = subprocess.run([self.lua, "-"], cwd=ADDON_DIR, input=FIXTURE + code,
                                encoding="utf-8", capture_output=True, timeout=60)
        self.assertEqual(result.returncode, 0, result.stderr or result.stdout)

    def test_failed_ownership_worker_allows_next_equipment_event(self):
        self.run_lua(r'''
ui.frame = CreateFrame("Frame", nil, UIParent)
ui.frame:Hide()
local build, calls = ui.BuildOwnedItems, 0
ui.BuildOwnedItems = function() calls = calls + 1; error("one-time inventory failure") end
ui:QueueOwnershipCheck("first event"); H.settle()
assert(#H.errors == 1 and calls == 1)
assert(not ui.ownershipCheck, "failed ownership work remained pending")
ui.BuildOwnedItems = function(self) calls = calls + 1; return build(self) end
ui:QueueOwnershipCheck("next equipment event"); H.settle()
assert(calls == 2 and not ui.ownershipCheck and #H.errors == 1)
''')

    def test_failed_ownership_publication_reports_recovery_after_clearing_its_handle(self):
        self.run_lua(r'''
ui.frame=CreateFrame("Frame",nil,UIParent);ui.frame:Hide()
local invalidate,reported=ui.Invalidate,0
ui.Invalidate=function() error("one-time publication failure") end
ui.ReportGearWorkFailure=function() reported=reported+1 end
ui:QueueOwnershipCheck("equipment");H.settle()
assert(not ui.ownershipCheck and #H.errors==1)
assert(reported==1 and ui.ownershipError,"publication failure lost its recovery notice")
ui.Invalidate=invalidate
ui:QueueOwnershipCheck("next equipment");H.settle()
assert(not ui.ownershipCheck and ui.currentOwned and not ui.ownershipError)
''')

    def test_equipment_event_during_a_failed_ownership_scan_is_not_lost(self):
        self.run_lua(r'''
ui.frame=CreateFrame("Frame",nil,UIParent);ui.frame:Hide()
local build,calls=ui.BuildOwnedItems,0
function ui:BuildOwnedItems(...)
    calls=calls+1
    if calls==1 then
        self:QueueOwnershipCheck("newer equipment event")
        error("failed older scan")
    end
    return build(self,...)
end
ui:QueueOwnershipCheck("equipment");H.settle()
assert(calls==2 and not ui.ownershipCheck and ui.currentOwned,"the queued newer event was lost")
assert(#H.errors==1)
''')

    def test_defense_skill_changes_invalidate_personal_comparisons_once(self):
        self.run_lua(r'''
local base=295
UnitDefense=function() return base,140 end
addon:InitUIEvents()
ui.defenseSignature=ui:GetDefenseSignature()
local scoring=addon.ForeverScoring
local before=scoring.revision or 0
H.fireEvent("SKILL_LINES_CHANGED");H.settle()
assert((scoring.revision or 0)==before,"unchanged Defense invalidated comparisons")
base=300
H.fireEvent("SKILL_LINES_CHANGED");H.settle()
assert(scoring.revision>before,"trained Defense left the old requirement verdict cached")
local changed=scoring.revision
H.fireEvent("SKILL_LINES_CHANGED");H.settle()
assert(scoring.revision==changed)
''')

    def test_authored_runtime_strings_have_no_unsupported_math_or_arrow_glyphs(self):
        for path in Path(ADDON_DIR).glob("*.lua"):
            if path.name in {"Data.lua", "DataForever.lua", "GuideDataForever.lua", "GuideRanksForever.lua"}:
                continue
            text = path.read_text(encoding="utf-8")
            self.assertNotRegex(text, "[\u2190-\u21ff\u2212]", path.name)
            self.assertNotIn("score points", text, path.name)
            self.assertNotIn(" p" + "ts", text, path.name)

    def test_runtime_compiler_checks_syntax_without_executing_the_source(self):
        with TemporaryDirectory() as directory:
            source = Path(directory) / "check.lua"
            source.write_text('error("This must not execute")', encoding="utf-8")
            command = [self.lua, "tools/check_lua.lua", str(source)]
            result = subprocess.run(command, cwd=ADDON_DIR, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            source.write_text("local =", encoding="utf-8")
            result = subprocess.run(command, cwd=ADDON_DIR, capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("check.lua", result.stderr)

    def test_absent_item_api_has_a_stable_recoverable_state(self):
        self.run_lua(r'''
Item=nil
for i=1,20 do ui:QueueStatLoads({[900003]=true}) end
assert(ui.statLoadStates[900003].exhausted and not ui.pendingItemLoads[900003].requested)
assert(#H.errors==0)
local requests=0
Item={CreateFromItemID=function() return {ContinueOnItemLoad=function(_,callback) requests=requests+1;callback() end} end}
ui:RetryItemStats(900003)
assert(requests==1)
''')

    def test_repeated_item_data_events_compare_facts_before_invalidating(self):
        self.run_lua(r'''
local facts={id=900003,key="900003",name="Bag ring",slot="Ring",level=1,stats={stamina=9}}
rating.ReadNative=function() return facts end
Item={CreateFromItemID=function() return {ContinueOnItemLoad=function(_,callback) callback() end} end}
local invalidations=0
rating.InvalidateItem=function() invalidations=invalidations+1 end
ui:QueueStatLoads({[900003]=true})
assert(invalidations==1)
for i=1,20 do ui:RetryItemStats(900003) end
assert(invalidations==1,"identical item facts invalidated scoring")
facts.stats.stamina=10
ui:RetryItemStats(900003)
assert(invalidations==2,"a real stat change was ignored")
''')

    def test_stats_can_join_an_outstanding_metadata_request(self):
        self.run_lua(r'''
local requests,callback=0
Item={CreateFromItemID=function() return {ContinueOnItemLoad=function(_,done) requests=requests+1;callback=done end} end}
ui.pendingItemLoads={[900003]={subscribers={}}}
ui:RequestItemPresentation(900003)
assert(not ui.statLoadStates)
ui:QueueStatLoads({[900003]=true})
assert(requests==1 and ui.statLoadStates[900003].attempts==1)
rating.ReadNative=function() return {id=900003,key="900003",stats={stamina=9}} end
callback()
assert(ui.statLoadStates[900003].ready and not ui.pendingItemLoads[900003])
''')

    def test_missing_callback_times_out_and_old_callback_cannot_publish_after_retry(self):
        self.run_lua(r'''
local callbacks={}
Item={CreateFromItemID=function() return {ContinueOnItemLoad=function(_,done) callbacks[#callbacks+1]=done end} end}
rating.ReadNative=function() return nil,'loading' end
ui:QueueStatLoads({[900003]=true})
H.now=H.now+6;H.tick()
assert(ui.statLoadStates[900003].exhausted and not ui.pendingItemLoads[900003].requested)
ui:RetryItemStats(900003)
assert(#callbacks==2)
local state=ui.statLoadStates[900003]
callbacks[1]()
assert(ui.statLoadStates[900003]==state and ui.pendingItemLoads[900003].requested)
rating.ReadNative=function() return {id=900003,key='900003',stats={stamina=9}} end
callbacks[2]()
assert(ui.statLoadStates[900003].ready and not ui.pendingItemLoads[900003])
''')

    def test_terminal_cleanup_and_stale_publication(self):
        self.run_lua(r'''
local published, finished, current = 0, {}, true
local function done(job) finished[#finished + 1] = job.state end
local stale = rating:QueueWork(0, function() current = false; return "stale" end,
    function() return current end, function() published = published + 1 end, false, done)
H.settle()
assert(published == 0 and stale.state == "cancelled")
local failed = rating:QueueWork(0, function() return "ready" end, function() return true end,
    function() error("failed publication") end, false, done)
H.settle()
assert(failed.state == "failed" and #H.errors == 1)
local cancelled = rating:QueueWork(0, function() error("must not run") end,
    function() return true end, nil, false, done)
cancelled:Cancel(); cancelled:Cancel(); H.settle()
assert(cancelled.state == "cancelled")
assert(#finished == 3 and table.concat(finished, ",") == "cancelled,failed,cancelled")
assert(not rating.work and #rating.workQueue == 0)
''')

    def test_first_open_failure_shows_retry_and_recovers(self):
        script = r'''
local build, failed=ui.BuildOwnedItems,false
function ui:BuildOwnedItems(...)
    if not failed then failed=true; error("one-time first-open failure") end
    return build(self,...)
end
ui:Open();H.settle()
assert(failed and #H.errors==1 and ui.guideOpenNotice:IsVisible())
assert(ui.guideOpenNotice.label:GetText()=="Couldn't open Gear Guide.")
assert(ui.guideOpenNotice.retry:IsVisible())
ui.guideOpenNotice.retry:Click();H.settle()
assert(ui.renderModel and ui.hasRenderedContent and not ui.openingGuide and #H.errors==1)
assert(not ui.guideOpenNotice:IsVisible())
'''
        result=subprocess.run([self.lua,"-"],cwd=ADDON_DIR,input=SETUP+script,
                              encoding="utf-8",capture_output=True,timeout=60)
        self.assertEqual(result.returncode,0,result.stderr or result.stdout)

    def test_unchanged_warm_tooltip_and_recommendation_colors(self):
        self.run_lua(r'''
addon:GetAccountDB().profile.tooltips.compact = true
H.equipped[11], H.equipped[12] = 900001, 900002
addon:RefreshTooltipPlayerContext()
showNative(GameTooltip, "item:900003"); H.settle()
local before = GameTooltip.rebuilds or 0
for i=1,5 do addon:ScheduleItemTooltipRefresh(); H.settle() end
assert((GameTooltip.rebuilds or 0) == before, "unchanged content was rebuilt")
for grade=2,5 do
    local expected = {GetItemQualityColor(grade)}
    local actual = {addon.Widgets:RecommendationColor({grade=grade,tone="gain"})}
    for i=1,3 do assert(expected[i] == actual[i]) end
end
local expected = {addon.Widgets:GearAdviceColor("loss")}
local actual = {addon.Widgets:RecommendationColor({grade=5,tone="loss"})}
for i=1,3 do assert(expected[i] == actual[i]) end
assert(#H.errors == 0, table.concat(H.errors,"\n"))
''')

    def test_queued_guide_refresh_cannot_reset_a_later_hover_of_the_same_row(self):
        self.run_lua(r'''
local widgets=addon.Widgets
GameTooltip.rowColors={}
local row=CreateFrame("Frame",nil,UIParent)
row.subText=row:CreateFontString(nil,"OVERLAY");row.subText:SetWidth(300)
row.iconButton=CreateFrame("Button",nil,row)
row.cells,row.cellHovers,row.__bigBisBoundRenderEntry={},{},{}
row.gearAdvice={today="Earlier advice"}
row.boundData={advice="Earlier advice"}
ui.GetLevelingGearView=function(_,data) return {today=data.advice} end
ui.UpdateRowOwnership=function() end
ui.QueueGearRowExplanation=function() end
ui.IsCurrentRenderFrame=function(_,frame) return frame==row end
widgets:BindTooltip(row.iconButton,function() GameTooltip:AddLine(row.boundData.advice) end)
row.iconButton:GetScript("OnEnter")(row.iconButton)
ui:UpdateGuideRowAdvice(row,{advice="New advice"})
row.iconButton:GetScript("OnLeave")(row.iconButton)
row.iconButton:GetScript("OnEnter")(row.iconButton)
local show,resets=widgets.ShowBoundTooltip,0
function widgets:ShowBoundTooltip(...) resets=resets+1;return show(self,...) end
H.settle()
assert(resets==0,"an earlier hover reset the later hover")
assert(GameTooltip:GetOwner()==row.iconButton and table.concat(GameTooltip.lines,"\n"):find("New advice",1,true))
assert(#H.errors==0,table.concat(H.errors,"\n"))
''')

    def test_item_actions_use_item_rows_and_rebind_the_icon(self):
        self.run_lua(r'''
local parent = CreateFrame("Frame", nil, UIParent); parent:SetSize(800,200)
local first = {kind="item-action",item={item_id=900001,name="Stronger ring"},title="Stronger ring",height=36,detail="Equipped"}
local row = ui:CreateVirtualListAction(parent,0,first)
assert(row.iconButton and row.iconButton.icon and not row.nativePanel)
assert(row.iconButton.itemId == 900001 and row.label:GetText() == "Stronger ring")
local second = {kind="item-action",item={item_id=900004,name="Bank ring"},title="Bank ring",height=36,detail="Bank"}
assert(ui:CreateVirtualListAction(parent,0,second,row) == row)
assert(row.iconButton.itemId == 900004 and row.label:GetText() == "Bank ring")
assert(row:GetScript("OnMouseUp"))
local control = ui:CreateVirtualListAction(parent,-40,{kind="action",title="Control",height=28})
assert(control.nativePanel and not control.iconButton)
assert(#H.errors == 0, table.concat(H.errors,"\n"))
''')

    def test_item_api_failure_can_recover_on_a_new_data_event(self):
        self.run_lua(r'''
Item = {CreateFromItemID = function() error("item API temporarily unavailable") end}
ui:QueueStatLoads({[900003]=true})
assert(ui.pendingItemLoads[900003].failed and not ui.pendingItemLoads[900003].requested)
ui:QueueStatLoads({[900003]=true})
assert(#H.errors == 1)
local requests = 0
Item.CreateFromItemID = function()
    return {ContinueOnItemLoad=function(_,callback) requests=requests+1; callback() end}
end
ui:RetryItemStats(900003)
assert(requests == 1 and #H.errors == 1)
''')

    def test_metadata_without_stats_cannot_rebuild_forever_and_event_recovers(self):
        self.run_lua(r'''
addon:GetAccountDB().profile.tooltips.compact = true
H.equipped[11], H.equipped[12] = 900001, 900002
BigBiSListData.stat_rank.item_fields[8] = "stats_unavailable"
rows["900003"][8] = true
local read, ready, requests = rating.ReadNative, false, 0
rating.ReadNative = function(self, id, ...)
    if id == 900003 then
        if ready then return {id=id, key=tostring(id), name="Bag ring", slot="Ring", level=1, stats={stamina=9}} end
        return nil, "loading"
    end
    return read(self, id, ...)
end
Item = {CreateFromItemID = function(_, id)
    return {ContinueOnItemLoad = function(_, callback) requests = requests + 1; callback() end,
        GetItemName = function() return "Bag ring" end,
        GetItemLink = function() return "item:" .. id end,
        GetItemIcon = function() return 1 end}
end}
addon:RefreshTooltipPlayerContext()
showNative(GameTooltip, "item:900003")
for i=1,600 do H.tick(); H.now = H.now + 1/60 end
assert(requests <= 4, "unbounded metadata retries: " .. requests)
assert((GameTooltip.rebuilds or 0) <= 2, "unchanged stats repeatedly rebuilt tooltip")
local rebuilds, before = GameTooltip.rebuilds or 0, requests
for i=1,120 do H.tick(); H.now = H.now + 1/60 end
assert(requests == before and (GameTooltip.rebuilds or 0) == rebuilds)
ready = true
ui:RetryItemStats(900003)
H.settle()
excludes(GameTooltip, "Waiting for item stats")
assert(#H.errors == 0, table.concat(H.errors, "\n"))
''')


if __name__ == "__main__":
    unittest.main()
