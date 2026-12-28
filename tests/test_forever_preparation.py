"""Integrated regressions for background preparation and compact advice."""

import json
import os
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
import unittest

from tests.test_addon_runtime_lua import find_lua51
from tests.test_forever_guide_performance import SETUP
from tools.forever_regression import TimingThresholdMiss
from tools.project import ADDON_DIR

CHECK_AVAILABLE = r"""
local function checkAvailable(ui, onlySlot)
    local check=assert(ui.currentWorkspaceTarget.request.upgradeScope)
    assert(check.totals.remaining==0 and not check.job, "Availability was not checked")
    local expected,seen={},{}
    for _,row in ipairs(check.rows) do
        local key=row.stat_identity or row.variant_id or tostring(row.item_id)
        local assessed=check.results[key]
        if assessed and assessed.action then
            assert(check.states[key]=="compared" and assessed.action.gain>0)
            expected[key]=true
        end
    end
    local model=ui.renderModel
    for _,entry in ipairs(model.entries) do
        if entry.kind=="row" then
            local row=entry.data
            local key=row.stat_identity or row.variant_id or tostring(row.item_id)
            assert(expected[key] and entry.availableAction and entry.availableAction.gain>0,
                "Available now included unverified gear")
            assert(not onlySlot or row.slot==onlySlot)
            seen[key]=true
        end
    end
    for key in pairs(expected) do assert(seen[key],"A verified action was hidden") end
    if check.totals.held>0 then
        local function notice(text) return text and text:find("unverified",1,true) end
        local found=notice(model.resultText)
        for _,entry in ipairs(model.entries) do
            if entry.kind=="note" and notice(entry.text) then found=true end
        end
        assert(found,"No visible explanation for held items")
    end
end
"""

SERIALIZE = r'''
local function literal(value)
    if type(value)=='string' then return string.format('%q',value) end
    if type(value)~='table' then return tostring(value) end
    local keys, parts={},{}
    for key in pairs(value) do keys[#keys+1]=key end
    table.sort(keys,function(a,b) return tostring(a)<tostring(b) end)
    for _,key in ipairs(keys) do parts[#parts+1]='['..literal(key)..']='..literal(value[key]) end
    return '{'..table.concat(parts,',')..'}'
end
io.write(literal(addon:GetCharacterDB().guideComparisons))
'''

QUEST_GUIDE = r'''
level = 51; addon:SetSelectedLevelingLevel(level, true); addon:RefreshTooltipPlayerContext()
local questId, bootsId, completed = 628, 4109, false
C_QuestLog = {IsQuestFlaggedCompleted=function(id) return id==questId and completed end,
    IsOnQuest=function() return false end}
addon:InitUIEvents()
ui:GetFilters().slots = {Head=true, Feet=true}
'''


class ForeverPreparationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.lua = find_lua51()
        if not cls.lua:
            raise RuntimeError("These regressions require an executable Lua 5.1 interpreter")

    def lua_run(self, body, setup=SETUP):
        result = subprocess.run(
            [self.lua, "-"], cwd=ADDON_DIR, input=setup + body +
            "\nassert(#H.errors == 0, table.concat(H.errors, '\\n'))",
            capture_output=True, encoding="utf-8", timeout=120,
        )
        self.assertEqual(result.returncode, 0, result.stderr or result.stdout)
        return result.stdout

    def test_personal_solo_at_sixty_preserves_guide_and_tank_limits(self):
        self.lua_run(r'''
level = 60
H.usePaladinReferenceTalents("Protection")
local owned = ui:GetOwnedSnapshot()
local context = assert(rating:GetContext("Paladin", "Protection", "PR", 60, owned))
local item = assert(rating:GetTooltipItem(12021, "item:12021"))
local projections = assert(rating:GetAdvisoryComparisons(context, item, {live=true, extraCopy=true}))
local solo = assert(projections[1])
assert(solo.id == "solo" and solo.result.delta and solo.result.delta > 0,
    "Level-60 Solo advice rejected eligible Plate boots")
local guide = assert(rating:GetGuideContext("Paladin", "Protection", "LEVELING", 60, "Human", "Alliance"))
assert(not rating:GetReferenceCandidate(guide, item.facts, "Feet"), "Leveling Guide extended beyond 59")
local personal = assert(rating:GetAdvisoryContexts(context, true, nil, false).solo)
local mail = {id=1, key="1", slot="Feet", level=1, armor_type="Mail", stats={armor=200}, effects={}}
assert(not rating:GetReferenceCandidate(personal, mail, "Feet"), "Solo bypassed tank armor policy")
''')

    def test_single_line_advice_fits_actual_font_height(self):
        self.lua_run(r'''
local label = CreateFrame('Frame', nil, UIParent):CreateFontString(nil, 'OVERLAY', 'GameFontNormalSmall')
for _, size in ipairs({12, 14, 16}) do
    label:SetFont('Fonts\\FRIZQT__.TTF', size)
    for _, scale in ipairs({0.8, 1, 1.25}) do
        label:SetScale(scale)
        BigBiSList.Widgets:SetCellText(label, 'Threat upgrade', 1, 12, 220)
        assert(label:GetText() == 'Threat upgrade', 'Valid advice became '..label:GetText())
        assert(label:GetHeight() >= label:GetStringHeight(), 'Font exceeds its row')
        assert(label.wordWrap == false, 'Single-line advice can wrap')
    end
end
''')

    def test_unchanged_inventory_events_cannot_starve_publication(self):
        self.lua_run(r'''
addon:InitUIEvents()
local build, scans = ui.BuildOwnedItems, 0
function ui:BuildOwnedItems(...)
    local checkpoint = rating:GetWorkCheckpoint()
    if checkpoint then
        scans = scans + 1
        for i = 1, 5 do coroutine.yield() end
    end
    return build(self, ...)
end
ui:Open()
for frame = 1, 600 do
    if frame % 2 == 0 then H.fireEvent('BAG_UPDATE_DELAYED') end
    H.now = H.now + 1/60; H.tick()
end
assert(ui.guideDisplay and not ui.openingGuide, 'Unchanged inventory events blocked publication')
assert(#ui.activeRenderFrames > 0)
H.settle()
assert(not ui.ownershipCheck)
''')

    def test_hidden_equipment_change_updates_inventory_then_prepares_when_opened(self):
        self.lua_run(r'''
addon:InitUIEvents()
ui:PrepareRememberedWorkspace(); H.settle()
assert(not ui.frame or not ui.frame:IsShown())
local previous = ui.currentOwned
assert(not next(ui.workspaceTargets or {}), 'Hidden guide was prepared')
worn = 9479
H.fireEvent('PLAYER_EQUIPMENT_CHANGED', 1)
H.settle()
assert(ui.currentOwned ~= previous and ui.currentOwned.equippedSlots.Head.item_id == worn)
assert(not next(ui.workspaceTargets or {}) and not rating.workScheduled)
assert(not ui.frame or not ui.frame:IsShown())
ui:Open(); H.settle()
local replacement = ui.renderModel.targetQuery
assert(replacement.done and replacement.owned == ui.currentOwned)
''')

    def test_direct_refresh_only_queues_expensive_preparation(self):
        self.lua_run(r'''
ui:Open();H.settle()
local scans, build = 0, ui.BuildOwnedItems
function ui:BuildOwnedItems(...) scans=scans+1;return build(self,...)end
worn=9479;ui:Invalidate('ownership','fixture change')
ui:Refresh()
assert(scans==0,'Direct refresh rebuilt ownership synchronously')
H.settle()
assert(ui.currentOwned.equippedSlots.Head.item_id==worn and ui.renderModel.targetQuery.done)
''')

    def test_wishlist_row_binding_uses_prepared_personal_advice(self):
        self.lua_run(r'''
addon:GetCharacterDB().wishlist['9479']=true
ui:GetSelection().tab='Wishlist'
local binding, comparisons=false,0
local compare=rating.GetLiveLevelingSwap
function rating:GetLiveLevelingSwap(...)
 assert(not binding,'Wishlist scored an item while binding its row')
 assert(self:GetWorkCheckpoint(),'Wishlist comparison escaped budgeted preparation')
 comparisons=comparisons+1
 return compare(self,...)
end
local bind=ui.CreateDataRow
function ui:CreateDataRow(...)
 binding=true
 local row,height=bind(self,...)
 binding=false
 return row,height
end
ui:Open();H.settle()
assert(#H.errors==0,table.concat(H.errors,'\n'))
assert(comparisons>0,'The replay did not evaluate a personal comparison')
local found
for _,frame in ipairs(ui.activeRenderFrames or {}) do
 if frame.boundData and frame.boundData.item_id==9479 then
  found=frame
  assert(frame.gearAdvice and frame.gearAdvice.today,'The row lost its evaluated advice')
 end
end
assert(found,'The saved item was not displayed')
local before=comparisons
ui:Refresh();H.settle()
assert(comparisons==before,'An unchanged refresh recomputed the comparison')
''')

    def test_changed_snapshot_retains_rows_but_suppresses_old_advice(self):
        self.lua_run(r'''
addon:InitUIEvents();ui:Open();H.settle();ui:SetTab('Equipped');H.settle()
local prior=ui.gearFrame.slots.Head.gearData
local build=ui.BuildOwnedItems
function ui:BuildOwnedItems(...)
 for i=1,20 do coroutine.yield() end
 return build(self,...)
end
worn=9479;H.fireEvent('PLAYER_EQUIPMENT_CHANGED',1)
H.now=H.now+1/60;H.tick()
assert(ui.ownershipUpdating and ui.gearFrame.slots.Head.label:GetText()=='Updating')
assert(ui.statusText:GetText():find('Checking inventory',1,true) and ui.statusText:GetText():find('elapsed',1,true),
    ui.statusText:GetText())
assert(ui:GetLevelingGearView(prior,'gear').updating)
H.settle()
assert(not ui.ownershipUpdating and ui.gearFrame.slots.Head.gearData.item_id==worn)
assert(ui.statusText:GetText()==ui:GetBankStatusText() and not ui.statusBar:GetScript('OnUpdate'))
assert(ui:GetLevelingGearView(prior,'gear').updating,'Old rows regained an equip claim after the snapshot changed')
''')

    def test_non_gear_inventory_changes_restore_existing_advice(self):
        self.lua_run(r'''
local consumable=858
C_Container={GetContainerNumSlots=function(bag)return bag==0 and 1 or 0 end,
 GetContainerItemID=function()return consumable end,
 GetContainerItemLink=function()return 'item:'..consumable end}
addon:InitUIEvents();ui:Open();H.settle();ui:SetTab('Equipped');H.settle()
local tile=ui.gearFrame.slots.Head
local label=tile.label:GetText()
assert(label~='' and label~='Loading' and label~='Updating')
local build=ui.BuildOwnedItems
function ui:BuildOwnedItems(...)
 for i=1,20 do coroutine.yield() end
 return build(self,...)
end
consumable=929;H.fireEvent('BAG_UPDATE_DELAYED')
H.now=H.now+1/60;H.tick()
assert(ui.ownershipUpdating and tile.label:GetText()=='Updating')
H.settle()
assert(not ui.ownershipUpdating and tile.label:GetText()==label,tile.label:GetText())
assert(not ui:GetLevelingGearView(tile.gearData,'gear').updating)
assert(not rating.workScheduled)
''')

    def test_guide_publishes_each_completed_group_without_waiting_for_the_catalog(self):
        self.lua_run(r'''
local packedRow, lastSlot = addon.GetPackedGuideRow, nil
function addon:GetPackedGuideRow(context, slot, ...)
    if slot ~= lastSlot and rating.work and rating.work.owner == 'BiS List leveling rows' then
        lastSlot = slot
        for i=1,8 do coroutine.yield() end
    end
    return packedRow(self, context, slot, ...)
end
local publish, counts = ui.PublishGuidePage, {}
function ui:PublishGuidePage(page)
    local query = page.model.targetQuery
    if query and not query.done and not page.scrollOnly then
        counts[#counts+1] = page.model.completedGroups or 0
    end
    return publish(self, page)
end
ui:Open(); H.settle()
assert(#counts >= 3, 'Only the first group appeared before the full catalog completed')
for i=2,#counts do assert(counts[i] > counts[i-1], 'Unchanged partial groups were republished') end
assert(ui.renderModel.targetQuery.done and not ui.guideStage)
assert(not ui.updateGuideButton:IsVisible(), 'Initial groups require a manual update')
''')

    def test_preparation_failure_is_terminal_and_new_inputs_recover(self):
        self.lua_run(r'''
local owner, calls = {}, 0
local function broken() calls = calls + 1; error('fixture failure') end
local first = rating:RequestPreparation(owner, 'old', broken, function() return true end)
H.settle()
assert(first.state == 'failed' and not first.job and calls == 1)
assert(rating:RequestPreparation(owner, 'old', broken, function() return true end) == first)
H.settle(); assert(calls == 1 and #H.errors == 1)
H.errors = {}
local fresh = rating:RequestPreparation(owner, 'new', function() return 'ready' end, function() return true end)
H.settle()
assert(fresh.state == 'ready' and fresh.result == 'ready' and not fresh.job)
assert(not rating.workScheduled and not rating.workFrame:GetScript('OnUpdate'))
''')

    def test_waiting_preparation_keeps_content_and_failure_keeps_last_valid_result(self):
        self.lua_run(r'''
local request={waitingFor={[42]=true}}
ui.statLoadStates={[42]={attempts=1,scheduled=true}}
rating:StartPreparation(request,'facts-1',function() return {'Qualified row'} end,function()return true end)
H.settle()
assert(request.state=='waiting' and not request.job and request.lastValid[1]=='Qualified row')
ui.statLoadStates[42]={exhausted=true}
rating:StartPreparation(request,'facts-2',function() return {'Stats unavailable'} end,function()return true end)
H.settle()
assert(request.state=='ready' and request.result[1]=='Stats unavailable')
rating:StartPreparation(request,'facts-3',function() error('failure after a valid view') end,function()return true end)
H.settle()
assert(request.state=='failed' and not request.job and request.lastValid[1]=='Stats unavailable')
assert(#H.errors==1);H.errors={}
''')

    def test_first_window_construction_failure_can_be_reopened(self):
        self.lua_run(r'''
local body, failed = ui.CreateBody, false
function ui:CreateBody(...)
    if not failed then failed=true;error('body construction failed') end
    return body(self,...)
end
ui:Open();H.settle()
assert(ui.gearWorkError and not ui.framePreparation and not ui.framePreparing)
assert(#H.errors==1);H.errors={}
ui:Close();ui:Open();H.settle()
assert(ui.guideDisplay and #ui.activeRenderFrames>0 and not ui.gearWorkError)
''')

    def test_reopening_my_gear_recovers_failed_advice(self):
        self.lua_run(r'''
selection.tab='Equipped'
local prepare,broken=ui.PrepareGearAdvice,true
function ui:PrepareGearAdvice(...)
 if broken then error('fixture advice failure') end
 return prepare(self,...)
end
ui:Open();H.settle()
assert(ui.gearPreparation.preparations.gear.state=='failed')
assert(not ui.gearPreparation.preparations.gear.job and #H.errors==1)
H.errors={};broken=false
ui:Close();ui:Open();H.settle()
assert(ui.gearPreparation.preparations.gear.ready,'Reopening My Gear did not retry failed advice')
assert(not ui.gearWorkError and not rating.workScheduled)
''')

    def test_reopening_other_views_recovers_failed_preparation(self):
        self.lua_run(CHECK_AVAILABLE + r'''
level=60;addon:RefreshTooltipPlayerContext()
addon:SetContentMode('endgame');addon:SetSelection('Paladin','Retribution','PR','Upgrades')
addon:GetCharacterDB().wishlist['9479']=true
ui:Open();H.settle()
for _,entry in ipairs({{'By Slot','GetPhaseRows'},{'Wishlist','GetWishlistRows'},{'Upgrades','GetPhaseRows'}}) do
 local tab,name=entry[1],entry[2]
 local build,broken=addon[name],true
 addon[name]=function(self,...)
  if broken then error('fixture '..tab..' failure') end
  return build(self,...)
 end
 local canonical = addon:NormalizeWorkspaceTab(tab, 'endgame')
 local target = ui.workspaceTargets["endgame/" .. canonical]
 if target then target.stale = true end
 local read = rating.GetSavedPreparedPage
 function rating:GetSavedPreparedPage(...) if not broken then return read(self, ...) end end
 ui:Invalidate('query', 'fixture ' .. tab)
 ui:SetTab(tab);ui:Refresh();H.settle()
 assert(ui.gearWorkError and #H.errors==1,tab)
 assert(not rating.workScheduled,tab..' retried a failed job without input')
 H.errors={};broken=false
 ui:Close();ui:Open();H.settle()
 assert(not ui.gearWorkError and ui.renderModel,tab..' did not recover')
 if tab=='Upgrades' then
  assert(ui:GetViewState('By Slot').availableNow and ui.renderModel.rowCount>0)
  checkAvailable(ui)
 else
  assert(ui.renderModel.rowCount>0,tab..' lost its rows during recovery')
 end
 assert(not rating.workScheduled)
 addon[name], rating.GetSavedPreparedPage = build, read
end
''')

    def test_late_facts_recheck_completed_guide_slots_in_place(self):
        for total, trigger in ((14, 11), (15, 12)):
            with self.subTest(total=total):
                self.lua_run(f"local total, trigger = {total}, {trigger}\n" + r'''
level = 56
selection.spec = 'Protection'
addon.DetectPlayerSpec = function() return 'Protection' end
H.usePaladinReferenceTalents('Protection')
addon:SetSelectedLevelingLevel(level, true)
addon:RefreshTooltipPlayerContext()
local context = rating:GetGuideContext('Paladin', 'Protection', 'LEVELING', level, 'Human', 'Alliance')
if total == 14 then
    local picked, count = {}, 0
    for _, slot in ipairs(addon.slotOrder) do
        if slot ~= 'Libram' and rating:GetPackedGuide(context)[slot] then
            picked[slot], count = true, count + 1
        end
    end
    assert(count == total, count)
    ui:GetFilters().slots = picked
end
local packedRow, native = addon.GetPackedGuideRow, rating.ReadNative
local counts, changedItem, changedRow, observed, lastSlot = {}
function addon:GetPackedGuideRow(context, slot, ...)
    if not (rating.work and rating.work.owner == 'BiS List leveling rows') then
        return packedRow(self, context, slot, ...)
    end
    if slot ~= lastSlot then
        lastSlot = slot
        for _ = 1, 6 do coroutine.yield() end
    end
    local row = packedRow(self, context, slot, ...)
    if row then
        counts[slot] = (counts[slot] or 0) + 1
        if row.item_id == changedItem and observed then changedRow = row end
    end
    return row
end
function rating:ReadNative(id, ...)
    if id == 999909 then
        return {id=id, name='Unrelated observation', slot='Back', level=49, stats={stamina=4}}
    end
    if id == changedItem and observed then return observed end
    return native(self, id, ...)
end
addon:InitUIEvents(); ui:Open()
local active, started, unaffected, unaffectedCount, affected, firstSeen, recheckSeen, preparedTotal
for _ = 1, 2400 do
    H.now = H.now + 1/60; H.tick()
    local query = ui.statusRequest or ui.renderModel and ui.renderModel.targetQuery
    if query and not active and query.completedCount == trigger then
        preparedTotal = query.updateProgress.total
        assert(preparedTotal >= total, preparedTotal)
        active, started = query, query.updateProgress.startedAt
        unaffected, unaffectedCount = query.completedSlots.Head, counts.Head
        local feet = assert(query.completedSlots.Feet)
        affected = feet
        local row = feet.rows[1] or assert(feet.market and feet.market.rows[1], 'Expected a packaged boot candidate')
        changedItem = row.item_id
        assert(not query.owned[changedItem], 'Expected a candidate-only update')
        feet.pending = {[changedItem]=true}
        ui.statLoadStates = ui.statLoadStates or {}
        ui.statLoadStates[changedItem] = {attempts=1}
        local key, link = rating:NormalizeLink(changedItem, row.item_link or ('item:'..changedItem))
        rating.pendingStatLinks = rating.pendingStatLinks or {}
        rating.pendingStatLinks[changedItem] = {[key]=link}
        observed = {id=changedItem, name=row.name, slot='Feet', level=49, stats={strength=11,stamina=12}}
        ui:UpdateStatusBar()
        firstSeen = ui.statusText:GetText():find(trigger..'/'..preparedTotal..' slots',1,true)
        local revision = query.factRevision
        rating:GetExactBaseFacts(999909, 'item:999909')
        assert(query.factRevision == revision, 'An unrelated native observation dirtied the Guide')
        H.fireEvent('ITEM_DATA_LOAD_RESULT', changedItem, true)
        H.fireEvent('ITEM_DATA_LOAD_RESULT', changedItem, true)
        assert(query.factRevision == revision+1, 'Expected one fact revision, got '..(query.factRevision-revision))
        assert(ui:GetLevelingGearView(row, 'leveling').updating, 'The previous slot retained stale advice')
    elseif active then
        assert(query == active, 'Late item evidence replaced the active Guide request')
        assert(active.updateProgress.startedAt == started and active.completedCount >= trigger,
            'Late item evidence reset Guide progress')
        assert(active.completedSlots.Head == unaffected and counts.Head == unaffectedCount,
            'Unrelated item evidence discarded Head results')
        local text = ui.statusText:GetText()
        recheckSeen = recheckSeen or text:find('Rechecking',1,true)
        if active.done and not rating.workScheduled then break end
    end
end
assert(active and active.done and changedRow, 'Guide did not correct the affected slot and settle')
assert(active.completedSlots.Feet ~= affected and not active.completedSlots.Feet.guideFreshness.stale,
    'Guide published obsolete evidence for the affected slot')
assert(firstSeen and recheckSeen, 'Footer omitted first-pass or recheck progress')
assert(active.completedCount == preparedTotal and ui.renderModel.targetQuery == active)
assert(not rating.workScheduled and not ui.statusBar:GetScript('OnUpdate'))
''')

    def test_personal_guide_finishes_comparisons_after_closing(self):
        self.lua_run(r'''
addon.AcquisitionHighlights:Initialize()
addon:InitUIEvents()
ui:PrepareRememberedWorkspace()
ui:Open()
local query
for _ = 1, 900 do
    H.now = H.now + 1/60; H.tick()
    local target = ui.currentWorkspaceTarget
    query = target and target.request
    if query and query.job and query.completedCount and query.completedCount > 1 then break end
end
assert(query and query.job and query.completedCount > 1 and not query.done, 'Expected an in-flight personal Guide')
local progress = query.updateProgress
local slot, bucket = next(query.completedSlots)
ui:Close()
local slices = query.job.slices
rating.inputAt = H.now
H.now = H.now + 1/60; H.tick()
assert(query.job.slices == slices, 'Recent input did not pause background work')
H.now = H.now + .12; H.tick()
assert(query.job.slices == slices, 'A slow frame did not pause background work')
local combat = true
InCombatLockdown = function() return combat end
for _ = 1, 8 do H.now = H.now + 1/60; H.tick() end
assert(query.job.slices == slices, 'The closed Guide ran comparisons in combat')
combat = false
H.fireEvent('PLAYER_REGEN_ENABLED')
for _ = 1, 18000 do
    H.now = H.now + 1/60; H.tick()
    if not rating.workScheduled and not query.job then break end
end
assert(query.state == 'ready' and query.done and query.completedCount == progress.total,
    'Closing the Guide discarded unfinished comparisons')
assert(query.updateProgress == progress and query.completedSlots[slot] == bucket,
    'Closing the Guide replaced completed work')
assert(not rating.workScheduled and #rating.workQueue == 0, 'Closed Guide kept scheduling work')
''')

    def test_guide_footer_reports_completed_work_and_time(self):
        self.lua_run(r'''
local packedRow, lastSlot = addon.GetPackedGuideRow, nil
function addon:GetPackedGuideRow(context, slot, ...)
    if slot ~= lastSlot and rating.work and rating.work.owner == 'BiS List leveling rows' then
        lastSlot = slot
        for _ = 1, 24 do coroutine.yield() end
    end
    return packedRow(self, context, slot, ...)
end
ui:Open()
local progress, elapsed, estimate = 0, 0, false
for _ = 1, 1200 do
    H.now = H.now + 1/30; H.tick()
    local text = ui.statusText and ui.statusText:GetText() or ''
    local done, total = text:match('(%d+)/(%d+) slots')
    if done then
        done, total = tonumber(done), tonumber(total)
        assert(total > 1 and done >= progress and done <= total, text)
        progress = done
        elapsed = math.max(elapsed, tonumber(text:match('(%d+)s elapsed')) or 0)
        estimate = estimate or text:match('~%d+s left') ~= nil
    end
    if not rating.workScheduled and ui.guideDisplay then break end
end
assert(progress > 1 and elapsed > 0 and estimate, 'Footer did not report progress, elapsed time and ETA')
assert(ui.renderModel.targetQuery.done and ui.statusText:GetText() == ui:GetBankStatusText())
assert(not ui.statusBar:GetScript('OnUpdate'), 'The settled footer still ticks')
''')

    def test_late_guide_quest_event_discards_inflight_slot_results(self):
        saved = self.lua_run(QUEST_GUIDE + r'''
local packedRow, paused, obsolete = addon.GetPackedGuideRow
local bootsBuilt, headBuilt = 0, 0
function addon:GetPackedGuideRow(context, slot, ...)
    local row = packedRow(self, context, slot, ...)
    if row and rating.work and rating.work.owner == 'BiS List leveling rows' then
        local access = row.acquisition_display
        if access and access.status == 'ready' and access.source_match then
            if slot=='Head' then headBuilt = headBuilt + 1 end
            if row.item_id==bootsId then
                bootsBuilt = bootsBuilt + 1
                if not paused then
                    paused, obsolete = true, row
                    while not completed do coroutine.yield() end
                end
            end
        end
    end
    return row
end
ui:Open()
for _=1,600 do if paused then break end; H.now=H.now+1/60; H.tick() end
local query = assert(ui.activePackedGuide)
assert(paused and query.scoringSlot=='Feet' and query.completedSlots.Head and not query.done)
local head, headCount = query.completedSlots.Head, headBuilt
completed = true
H.fireEvent('QUEST_LOG_UPDATE')
assert(query.dirtySlots.Feet and not query.dirtySlots.Head)
H.settle()
assert(ui.activePackedGuide==query and query.done and query.completedCount==query.updateProgress.total and not next(query.dirtySlots))
assert(query.completedSlots.Head==head and headBuilt==headCount, 'Quest update rebuilt unrelated Head picks')
assert(bootsBuilt==1 and not query.slots.Feet.positions[tostring(bootsId)], 'Obsolete quest pick reached the final slot')
assert(obsolete.guideFreshness.stale and not ui.statusBar:GetScript('OnUpdate'))
assert(next(addon:GetCharacterDB().guideComparisons.views), 'The repaired Guide did not save')
''' + SERIALIZE)
        self.lua_run(QUEST_GUIDE + '\naddon:GetCharacterDB().guideComparisons = ' + saved + r'''
completed = true
local function unexpected() error('A matching repaired Guide recalculated candidates') end
rating.GetGuideTargetPage, rating.GetGuideTargetVerdict, addon.ForeverScoring.ScoreLoadout = unexpected, unexpected, unexpected
ui:Open(); H.settle()
local query = ui.renderModel.targetQuery
assert(query.done and query.validatedRestore and query.completedCount==query.updateProgress.total)
assert(not query.slots.Feet.positions[tostring(bootsId)] and not rating.workScheduled)
''')

    def test_saved_guide_replaces_obsolete_results_during_validation_and_first_paint(self):
        saved = self.lua_run(QUEST_GUIDE + r'''
ui:Open(); H.settle()
assert(ui.activePackedGuide.done and next(addon:GetCharacterDB().guideComparisons.views))
''' + SERIALIZE)
        for pause in ("validation", "paint"):
            with self.subTest(pause=pause):
                self.lua_run(QUEST_GUIDE + "\naddon:GetCharacterDB().guideComparisons = " + saved
                             + f"\nlocal point = '{pause}'\n" + r'''
local cache = addon:GetCharacterDB().guideComparisons
local key, previous = next(cache.views)
assert(previous)
local paused, staged, presentations = false, nil, 0
local read, publish = ui.GetAcquisitionQuestState, ui.PublishGuidePage
function ui:GetAcquisitionQuestState(id)
    local state, ready = read(self, id)
    if point=='validation' and id==questId and self.activePackedGuide.restoring and not paused then
        paused = true
        -- Keep the validation paused until the harness can fire the quest event.
        rating.work.notBeforeFrame = GetTime()
        coroutine.yield()
    end
    return state, ready
end
function ui:PublishGuidePage(page)
    local query = page.model.targetQuery
    if point=='paint' and query and query.validatedRestore and not completed then
        paused, staged = true, page
        return
    end
    if query and page.model.guideComplete then
        assert(not query.validatedRestore, 'The obsolete saved page reached the viewport')
        presentations = presentations + 1
    end
    return publish(self, page)
end
ui:Open()
for _=1,600 do if paused then break end; H.now=H.now+1/60; H.tick() end
local query = assert(ui.activePackedGuide)
assert(paused and (query.restoring or query.awaitingPaint), 'The replay missed the saved-view boundary')
local started, head = query.updateProgress.startedAt, query.completedSlots.Head
completed = true
H.fireEvent('QUEST_LOG_UPDATE')
local revision = query.factRevision
H.fireEvent('QUEST_LOG_UPDATE')
assert(query.factRevision==revision, 'A duplicate quest event invalidated the same view')
assert(cache.views[key]==previous, 'Unfinished repair removed the previous complete record')
if staged then
    publish(ui, staged)
    assert(ui.renderModel~=staged.model, 'An obsolete staged page was published')
end
H.settle()
assert(ui.activePackedGuide==query and query.done and query.updateProgress.startedAt==started)
assert(query.completedCount==query.updateProgress.total and presentations==1 and not query.validatedRestore)
assert(not head or query.completedSlots.Head==head, 'First-paint repair discarded a valid slot')
assert(cache.views[key] and cache.views[key]~=previous, 'The finished replacement was not saved')
assert(not rating.workScheduled and not ui.statusBar:GetScript('OnUpdate'))
''')

    def test_deferred_exact_item_mismatch_repairs_a_restored_slot(self):
        native = QUEST_GUIDE + r'''
local base = rating:GetPublishedFacts(tostring(bootsId))
base.stats_unavailable = true
local exactLink, nativeState, callback = 'item:'..bootsId, 'fresh', nil
local read = rating.ReadNative
function rating:ReadNative(id, key, link, ...)
    if id~=bootsId then return read(self,id,key,link,...) end
    local cached = self.native[id] and self.native[id][link]
    if cached then return cached end
    if nativeState=='loading' then return nil, 'loading' end
    local facts = {id=id, key=key, statLink=link, name=base.name, slot=base.slot, level=base.level,
        armor_type=base.armor_type, stats={armor=120, strength=nativeState=='changed' and 30 or 15}, effects={}, native=true}
    self.native[id] = self.native[id] or {}
    self.native[id][link] = facts
    return facts
end
Item = Item or {}
local create = Item.CreateFromItemID
function Item:CreateFromItemID(id)
    if id~=bootsId then return create and create(self,id) end
    return {ContinueOnItemLoad=function(_, cb) callback=cb end}
end
'''
        saved = self.lua_run(native + r'''
assert(rating:GetExactBaseFacts(bootsId, exactLink))
local queue = rating.QueuePreparedPage
function rating:QueuePreparedPage(owned, key, value, inputs, ...)
    if value.slots and value.completedCount then
        -- Seed a legacy page whose saved advice used the exact boot facts.
        local item = assert(self.catalog.observed[tostring(bootsId)])
        local previous = assert(self.work).savedInputs
        self.work.savedInputs = inputs
        self:TrackSavedNative({}, item.statLink, item.nativeFacts)
        self.work.savedInputs = previous
        value.packagedRowsOnly, inputs.packagedRowsOnly = nil, nil
    end
    return queue(self, owned, key, value, inputs, ...)
end
ui:Open(); H.settle()
assert(next(addon:GetCharacterDB().guideComparisons.views))
''' + SERIALIZE)
        repaired = self.lua_run(native + "\naddon:GetCharacterDB().guideComparisons = " + saved + r'''
nativeState = 'loading'
local packedRow, headScans, feetScans = addon.GetPackedGuideRow, 0, 0
function addon:GetPackedGuideRow(context, slot, ...)
    if rating.work and rating.work.owner == 'BiS List leveling rows' then
        if slot=='Head' then headScans=headScans+1 end
        if slot=='Feet' then feetScans=feetScans+1 end
    end
    return packedRow(self, context, slot, ...)
end
ui:Open(); H.settle()
local query = ui.renderModel.targetQuery
assert(query.validatedRestore and query.done and callback and headScans==0 and feetScans==0)
local head, feet, started = query.slots.Head, query.slots.Feet, query.updateProgress.startedAt
local model = ui.renderModel
local hovered
for _, frame in ipairs(ui.activeRenderFrames) do
    if frame.boundData and frame.boundData.slot=='Head' then hovered=frame; break end
end
assert(hovered, 'The first viewport needs a Head row to hover')
local top = hovered:GetTop()
hovered.hovered = true
GameTooltip:SetOwner(hovered.iconButton, 'ANCHOR_RIGHT')
nativeState = 'changed'
callback()
local revision = query.factRevision
H.fireEvent('ITEM_DATA_LOAD_RESULT', bootsId, true)
assert(query.factRevision==revision and query.dirtySlots.Feet and not query.dirtySlots.Head)
assert(ui.renderModel==model and feet.guideFreshness.stale)
assert(hovered:GetTop()==top and GameTooltip:GetOwner()==hovered.iconButton)
H.settle()
assert(ui.activePackedGuide==query and query.done and query.updateProgress.startedAt==started)
assert(query.slots.Head==head and headScans==0, 'Native disagreement recalculated Head')
assert(query.slots.Feet~=feet and feetScans>0 and not query.slots.Feet.guideFreshness.stale)
local verified = rating.native[bootsId] and rating.native[bootsId][exactLink]
assert(verified and verified.stats.strength==30 and not rating.workScheduled)
assert(hovered:GetTop()==top and GameTooltip:GetOwner()==hovered.iconButton)
''' + SERIALIZE)
        self.lua_run(native + "\naddon:GetCharacterDB().guideComparisons = " + repaired + r'''
nativeState = 'changed'
local function unexpected() error('The corrected item facts were omitted from the saved Guide') end
rating.GetGuideTargetPage, rating.GetGuideTargetVerdict, addon.ForeverScoring.ScoreLoadout = unexpected, unexpected, unexpected
ui:Open(); H.settle()
assert(ui.renderModel.targetQuery.validatedRestore and not callback and not rating.workScheduled)
''')
        self.lua_run(native + "\naddon:GetCharacterDB().guideComparisons = " + saved + r'''
nativeState='loading'
ui:Open(); H.settle()
local query=assert(ui.renderModel.targetQuery)
assert(query.validatedRestore and callback)
local head,feet=query.slots.Head,query.slots.Feet
local revision=addon.ForeverScoring.revision
nativeState='fresh'
callback()
H.fireEvent('ITEM_DATA_LOAD_RESULT',bootsId,true)
H.settle()
assert(query.slots.Head==head and query.slots.Feet==feet and addon.ForeverScoring.revision==revision,
    'A callback confirming the borrowed exact facts repeated slot repair')
''')

    def test_exact_weapon_fact_rechecks_linked_slots_only(self):
        self.lua_run(QUEST_GUIDE + r'''
selection.spec = 'Protection'
addon.DetectPlayerSpec = function() return 'Protection' end
addon:RefreshTooltipPlayerContext()
ui:GetFilters().slots = {Head=true, ["Main Hand"]=true, ["Off Hand"]=true}
ui:Open(); H.settle()
local query = ui.activePackedGuide
local id, key
for identity in pairs(query.scopeSlots["Main Hand"].lookup) do
    local itemId = tonumber(identity)
    if itemId and not query.owned[itemId] and not query.scopeSlots["Off Hand"].lookup[identity]
        and not query.scopeSlots.Head.lookup[identity] then
        id, key = itemId, identity
        break
    end
end
assert(id, 'Expected an unowned main hand weapon candidate')
local head = query.slots.Head
ui:PublishItemStatChanges(id, {[key]=true}, 'gear-stats')
assert(query.dirtySlots["Main Hand"] and query.dirtySlots["Off Hand"])
assert(not query.dirtySlots.Head)
H.settle()
assert(query.done and query.slots.Head==head and not rating.workScheduled)
''')

    def test_equipment_events_replace_the_guide_for_the_latest_confirmed_setup(self):
        self.lua_run(QUEST_GUIDE + r'''
ui:Open(); H.settle()
local first, page = ui.activePackedGuide, ui.renderModel
local build, request = ui.BuildOwnedItems, ui.RequestPackedGuideRows
local held, release, replacement, count = false, false, nil, 0
function ui:BuildOwnedItems(equippedOnly, progress)
    if progress and not held then
        held = true
        while not release do coroutine.yield() end
    end
    return build(self, equippedOnly, progress)
end
function ui:RequestPackedGuideRows(...)
    local query = request(self, ...)
    if query~=first and query~=replacement then
        count, replacement = count+1, query
    end
    return query
end
worn = 7719
H.fireEvent('PLAYER_EQUIPMENT_CHANGED',1)
for _=1,120 do if held then break end; H.now=H.now+1/60; H.tick() end
assert(held and ui.renderModel==page and not replacement)
worn = 9479
H.fireEvent('PLAYER_EQUIPMENT_CHANGED',1)
H.fireEvent('PLAYER_EQUIPMENT_CHANGED',1)
release = true
H.settle()
assert(count==1 and replacement.done)
if ui.renderModel.targetQuery~=replacement then
    assert(ui.pendingGuideModel.targetQuery==replacement)
    applyListUpdate()
end
assert(ui.renderModel.targetQuery==replacement)
assert(replacement.owned.equippedSlots.Head.item_id==9479)
assert(replacement.slots.Head~=first.slots.Head and replacement.slots.Feet~=first.slots.Feet)
assert(not rating.workScheduled and not ui.ownershipCheck and not ui.statusBar:GetScript('OnUpdate'))
''')

    def test_filtered_footer_shows_item_progress_and_releases_stale_status(self):
        self.lua_run(r'''
ui:GetFilters().slots = {Feet=true}
local packedRow, hold = addon.GetPackedGuideRow, true
function addon:GetPackedGuideRow(context, slot, ...)
    if slot == 'Feet' and rating.work and rating.work.owner == 'BiS List leveling rows' then
        while hold do coroutine.yield() end
    end
    return packedRow(self, context, slot, ...)
end
ui:Open()
local text
for _ = 1, 120 do
    H.now = H.now + 1/60; H.tick()
    text = ui.statusText and ui.statusText:GetText() or ''
    if text:match('%d+/%d+ slots.*Feet %d+/%d+') then break end
end
assert(text:match('%d+/%d+ slots.*Feet %d+/[1-9]%d*') and not ui.statusText.wordWrap, text)
assert(ui.activePackedGuide.scopeSlots.Head and ui.activePackedGuide.scopeSlots.Feet)
ui:Close()
assert(not ui.statusBar:GetScript('OnUpdate'), 'Hidden footer still ticks')
ui:Open()
ui:SetStatusMessage('Selection saved')
ui:SetTab('Equipped')
hold = false
H.settle()
assert(ui.statusText:GetText() == 'Selection saved' and not ui.statusBar:GetScript('OnUpdate'))
H.now = H.now + 3.25; H.tick()
assert(ui.statusText:GetText() == ui:GetBankStatusText(), ui.statusText:GetText())
assert(not ui.statusBar:GetScript('OnUpdate'), 'Old Guide progress outlived the tab change')
''')

    def test_guide_keeps_activities_visible_during_a_slot_recheck(self):
        self.lua_run(QUEST_GUIDE + r'''
ui:GetViewState().groupBy = 'activity'
ui:Open(); H.settle()
local page, query = ui.renderModel, ui.activePackedGuide
assert(query.done and query.activities and #query.activities.ordered>0)
local packedRow, hold, preparing = addon.GetPackedGuideRow, true, false
function addon:GetPackedGuideRow(context, slot, ...)
    if slot=='Feet' and rating.work and rating.work.owner == 'BiS List leveling rows' then
        preparing = true
        while hold do coroutine.yield() end
    end
    return packedRow(self, context, slot, ...)
end
completed = true
H.fireEvent('QUEST_LOG_UPDATE')
for _=1,15 do H.now=H.now+1/60; H.tick() end
assert(preparing and query.dirtySlots.Feet and ui.renderModel==page, 'The recheck replaced the usable activity page')
hold = false
H.settle()
assert(query.done and ui.renderModel.targetQuery==query and not next(query.dirtySlots))
assert(not query.slots.Feet.positions[tostring(bootsId)] and not ui.statusBar:GetScript('OnUpdate'))
''')

    def test_stale_completion_and_failed_publication_clean_up_once(self):
        self.lua_run(r'''
local revision, finished, published = 1, 0, 0
local job = rating:QueueWork(1, function() coroutine.yield(); return 17 end,
    function() return revision == 1 end, function() published = published + 1 end, false,
    function() finished = finished + 1 end)
revision = 2; H.settle(); job:Cancel()
assert(job.state == 'cancelled' and finished == 1 and published == 0)
local failed = rating:QueueWork(1, function() return true end, function() return true end,
    function() error('publication failed') end, false, function() finished = finished + 1 end)
H.settle(); failed:Cancel()
assert(failed.state == 'failed' and finished == 2 and #H.errors == 1)
H.errors = {}
''')

    def test_frame_budgets_fairness_and_idle_at_different_frame_rates(self):
        for fps in (15, 30, 60, 144):
            with self.subTest(fps=fps):
                self.lua_run(f"local fps = {fps}\n" + r'''
local elapsed, combat, progress = 0, false, {0,0,0}
debugprofilestop = function() return elapsed end
InCombatLockdown = function() return combat end
ui.frame = CreateFrame('Frame', nil, UIParent)
for priority = 1, 3 do
    rating:QueueWork(priority, function(checkpoint)
        for i = 1, 30 do elapsed = elapsed + 0.125; progress[priority] = i; checkpoint() end
    end, function() return true end)
end
for frame = 1, fps * 5 do
    combat = frame % 2 == 0
    local before = elapsed
    H.now = H.now + 1/fps; H.tick()
    assert(elapsed - before <= (combat and 0.5 or 2) + 0.001, 'Shared budget exceeded')
end
for _, count in ipairs(progress) do assert(count == 30, 'A priority starved') end
assert(#rating.workQueue == 0 and not rating.workScheduled)
local before = elapsed
for i = 1, 100 do H.now=H.now+1/fps; H.tick() end
assert(elapsed == before and not rating.workFrame:IsShown())
''')

    def test_dispatcher_overhead_cannot_permanently_starve_a_background_job(self):
        self.lua_run(r'''
local elapsed, finished = 0, false
debugprofilestop = function() elapsed=elapsed+0.75; return elapsed end
rating:QueueWork(1, function(checkpoint)
    for i=1,8 do checkpoint() end
    finished=true
end, function() return true end)
H.settle()
assert(finished and not rating.workScheduled, 'Clock/dispatcher overhead consumed every frame before work could start')
''')

    def test_background_budget_wait_keeps_the_next_step_queued(self):
        self.lua_run(r'''
local ready = false
debugprofilestop = function() return 0 end
local stats = ui:GetPerformanceStats()
local job = rating:QueueWork(5, function(checkpoint)
    checkpoint(.22)
    ready = true
end, function() return true end)
job.adviceBackground, job.stepReserveMs = true, .08
for frame=1,360 do
    H.now = H.now + 1/60
    stats.timingFrame, stats.frameTime = H.now, .24
    H.tick()
end
assert(not ready and job.state == 'queued' and job.slices == 1, 'The pending step should wait for a frame with room')
H.now = H.now + 1/60
H.settle()
assert(ready and job.state == 'completed' and not rating.workScheduled, 'The background step did not resume and settle')
''')

    def test_row_paint_includes_preparation_already_spent_in_the_same_frame(self):
        self.lua_run(r'''
ui:Open();H.settle()
local model=ui.renderModel
ui:ReleaseRenderFrames();ui.guideDisplay=nil
local elapsed,bound=0,0
debugprofilestop=function()return elapsed end
local bind=ui.BindListEntry
function ui:BindListEntry(...)
 bound=bound+1
 elapsed=elapsed+0.25
 return bind(self,...)
end
rating:QueueWork(0,function()
 elapsed=elapsed+1.75
 ui:QueueGuidePage(model,true)
end,function()return true end)
H.now=H.now+1/60;H.tick()
assert(bound>0,'The replay did not bind a row')
assert(elapsed<=2,'Painting ignored preparation already spent this frame: '..elapsed)
H.settle()
assert(ui.guideDisplay and not ui.guideStage and not rating.workScheduled)
''')

    def test_purpose_rows_are_short_and_keep_requirements(self):
        self.lua_run(r'''
local widgets = addon.Widgets
local rows, warning = widgets:PurposeRows({purposes={
    {id='survival', relation='best_owned', result={status='best_owned', delta=0}},
    {id='threat', relation='upgrade', confidence='conditional',
        result={delta=8, conditional=true, defenseWarning='Drops below the 300 Defense reference for raid bosses'}},
}})
assert(rows[1].purpose == 'Survivability' and rows[1].verdict == 'Best owned')
assert(rows[2].purpose == 'Threat' and rows[2].verdict == 'Possible upgrade')
assert(warning == 'Defense below 300')
rows,warning=widgets:PurposeRows({purposes={
 {id='survival',result={delta=1,defenseWarning='Defense below 300'}},
 {id='threat',result={delta=1,procReversal=true}},
}})
assert(warning=='Defense below 300','A secondary qualification hid the defensive requirement')
for _,delta in ipairs({0.00000001,-0.00000001}) do
 local tied=widgets:PurposeRows({purposes={{id='threat',relation='tie',result={delta=delta}}}})
 assert(tied[1].verdict=='Similar','The formatter overruled the evaluated tie')
end
local calls = {}
local tooltip = {AddDoubleLine=function() error('Purpose verdicts must stay beside their labels') end,
 AddLine=function(_, text) calls[#calls+1]={(text:gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r',''))} end}
widgets:AddPurposeRows(tooltip, {purposes={{id='threat',relation='downgrade',result={delta=-6}}}})
assert(#calls == 1 and calls[1][1] == '  Threat downgrade')
for _, row in ipairs(calls) do for _, text in ipairs(row) do assert(#text <= 20 and not text:find('\n')) end end
''')

    def test_row_signatures_only_follow_the_displayed_purpose_content(self):
        self.lua_run(r'''
local widgets=addon.Widgets
local view={today='old internal description',swap={purposes={{id='threat',relation='upgrade',result={delta=1}}}}}
local first=widgets:GearAdviceSignature(view)
view.today='another internal description';view.evidence='hidden trace'
assert(widgets:GearAdviceSignature(view)==first)
view.swap.purposes[1].relation='downgrade';view.swap.purposes[1].result.delta=-1
assert(widgets:GearAdviceSignature(view)~=first)
''')

    def test_qualified_cache_survives_a_fresh_process_without_claiming_certainty(self):
        setup = SETUP.replace('local ui = H.load', 'GetBuildInfo=function() return "Forever", "71091" end\nlocal ui = H.load')
        common = r'''
worn = 7719
local context = rating:GetContext('Paladin','Retribution','LEVELING',49,ui:GetOwnedSnapshot())
local item = context.catalog.items['9479']
local result = rating:GetOwnedOpportunity(context,item,'item:9479',true)
assert(result and result.conditional and result.buildUnavailable)
local cache = addon:GetCharacterDB().guideComparisons
assert(cache and cache.version == 12 and next(cache.comparisons))
'''
        first = subprocess.run([self.lua, '-'], cwd=ADDON_DIR, input=setup + common + SERIALIZE,
                               capture_output=True, encoding='utf-8', timeout=120)
        self.assertEqual(first.returncode, 0, first.stderr)
        restore = '\naddon:GetCharacterDB().guideComparisons = ' + first.stdout + r'''
local calls, read = 0, rating.ReadSavedOpportunity
function rating:ReadSavedOpportunity(...)
    local value=read(self,...); if value then calls=calls+1 end; return value
end
'''
        second = subprocess.run([self.lua, '-'], cwd=ADDON_DIR,
                                input=setup + restore + common + "\nassert(calls == 1, 'Cache was not restored')\n",
                                capture_output=True, encoding='utf-8', timeout=120)
        self.assertEqual(second.returncode, 0, second.stderr or second.stdout)
        # Every replay starts a new Lua VM and reads the serialized derived data.
        variants = {
            "client": ('GetBuildInfo=function() return "Forever", "71037" end\n', common),
            "model": ('BigBiSListData.runtime_indexes.guide_signature=BigBiSListData.runtime_indexes.guide_signature.."/changed"\n', common),
            "scoring_version": ('BigBiSListData.character_scoring.version="new model"\n', common),
            "code_only": ('addon.ForeverScoring.adviceModelRevision=addon.ForeverScoring.adviceModelRevision+1\n', common),
            "level": ('level=55\n', common.replace("'LEVELING',49,", "'LEVELING',55,")),
            "equipment": ('', common.replace('worn = 7719', 'worn = 6686')),
            "bank": ('local bank=addon:GetCharacterDB().bankCache; bank.scanned=true;bank.links={"item:9479"};bank.locations={"20:1"}\n', common),
            "unrelated_observation": ('', common.replace("local item = context.catalog.items['9479']", "context.catalog.observed['non-owned-fixture']={level=1,stats={stamina=1}}; context.catalog.observedVersion=1\nlocal item = context.catalog.items['9479']")),
        }
        for name, (mutation, body) in variants.items():
            with self.subTest(changed=name):
                body = body.replace('assert(result and result.conditional and result.buildUnavailable)', 'assert(result and result.conditional)')
                body = body.replace('assert(cache and cache.version == 12 and next(cache.comparisons))', 'assert(cache and cache.version == 12)')
                expected = int(name == "unrelated_observation")
                changed = subprocess.run([self.lua, '-'], cwd=ADDON_DIR,
                    input=setup + restore + mutation + body + f"\nassert(calls == {expected}, 'Incorrect comparison reuse')\n",
                    capture_output=True, encoding='utf-8', timeout=120)
                self.assertEqual(changed.returncode, 0, changed.stderr or changed.stdout)

    def test_equipment_return_reuses_only_an_identical_session_badge(self):
        self.lua_run(r'''
local highlights = addon.AcquisitionHighlights
local data = {}
local function inputs(gear)
    return {
        owned={gearSnapshotKey=gear, bankRecordsKey="bank", fromSetSwitch=true},
        data=data, observed=1, legacyCommon=gear, characterKey="Retribution",
        scopes={Weapons="scope/"..gear}, groups={Weapons="exact", Ring="pair"}, waiting={Weapons=true},
        inventory={pending={}, unresolvedCopies={{status="unavailable",entry={item_id=2901,item_link="item:2901"}}}},
    }
end
local first, other = inputs("original"), inputs("changed")
local mark = {spec={name="Retribution"}, appearance={r=1,g=0,b=0}, result={delta=3}, entry={}}
local prior = {inputs=first,mark=mark}
local held = {["scope/original"]={
    copy=prior, pending={inputs=first,mark=mark,pending={}}, partial={inputs=first,mark=mark,dispatched=true},
    defense={inputs=first,mark=mark,defenseUnconfirmed=true}, stale={inputs=other,mark=mark},
    negative={inputs=first,mark=false},
}}
rating.SaveBadge=function() error("Unresolved equipment was persisted") end
local function step() end
local function current() return true end
highlights:ReconcileSwitchBadges(first,other,held,step,current)
assert(not other.returnedMarks and other.previousSwitch)
local function returned(change)
    local back=inputs("original")
    if change then change(back) end
    highlights:ReconcileSwitchBadges(other,back,{},step,current)
    return back.returnedMarks
end
local batch=assert(returned())["scope/original"]
assert(batch.copy and batch.copy.result.delta==3 and not batch.copy.entry and not batch.copy.assessments)
assert(not batch.partial and not batch.defense and not batch.negative and not batch.pending and not batch.stale)
for _, mutate in ipairs({
    function(i) i.owned.fromSetSwitch=false end, function(i) i.stale=true end,
    function(i) i.owned.gearSnapshotKey="different copy" end, function(i) i.owned.bankRecordsKey="new" end,
    function(i) i.data={} end, function(i) i.observed=2 end, function(i) i.characterKey="Holy" end,
    function(i) i.legacyCommon="other" end, function(i) i.groups.Weapons="new" end,
    function(i) i.groups.Ring=nil end, function(i) i.groups.Trinket="new" end,
    function(i) i.inventory.pending[2901]=true end, function(i) i.inventory.unresolvedCopies={} end,
    function(i) i.inventory.unresolvedCopies[1].status="loading" end,
    function(i) i.inventory.unresolvedCopies[1].entry.item_link="item:2901:1" end,
    function(i) i.waiting.all=true end, function(i) i.waiting={} end, function(i) i.waiting.Ring=true end,
    function(i) i.owned.unreadableEquipmentSlots={[1]=true} end, function(i) i.owned.bagsIncomplete=true end,
}) do assert(not returned(mutate),"A changed or incomplete set reused a prior icon") end
local large, destination = inputs("first"), inputs("next")
local batch = {}
for index=1,160 do
    batch[index]={inputs=large,mark=mark}
    large.inventory.unresolvedCopies[index]={status="unavailable",entry={item_id=index,item_link="item:"..index}}
end
local function interrupted(at)
    local checks, current = 0, true
    local thread=coroutine.create(function()
        highlights:ReconcileSwitchBadges(large,destination,{["scope/first"]=batch},
            function()
                checks=checks+1
                if checks==at then coroutine.yield() end
            end,function() return current end)
    end)
    assert(coroutine.resume(thread) and coroutine.status(thread)=="suspended")
    assert(not destination.previousSwitch and not destination.returnedMarks)
    current=false
    assert(coroutine.resume(thread) and coroutine.status(thread)=="dead")
    assert(not destination.previousSwitch and not destination.returnedMarks)
end
interrupted(80)
interrupted(240)
''')

    def test_code_revision_expires_confirmed_positive_and_negative_badges(self):
        self.lua_run(r'''
local scope = "badge/2/articles"
local mark = {spec={name="Retribution",icon=135873,role="active"},
    appearance={r=0,g=.4,b=.8},result={status="best_owned", delta=0, placement={}}}
rating:SaveBadge(scope, "gain", mark)
rating:SaveBadge(scope, "negative", false)
assert(rating:ReadBadge(scope, "gain") and rating:ReadBadge(scope, "negative") == false)
local before = addon:GetCharacterDB().guideComparisons.generation
addon.ForeverScoring.adviceModelRevision = addon.ForeverScoring.adviceModelRevision + 1
assert(rating:ReadBadge(scope, "gain") == nil and rating:ReadBadge(scope, "negative") == nil)
assert(addon:GetCharacterDB().guideComparisons.generation ~= before)
''')

    def test_storage_badge_rechecks_only_legacy_conditional_positive_decisions(self):
        self.lua_run(r'''
local scope = "badge/2/storage"
local function positive(conditional)
    return {spec={name="Retribution",icon=135873,role="active"}, appearance={r=0,g=.4,b=.8},
        result={status="best_owned", delta=2, conditional=conditional, placement={}}}
end
rating:SaveBadge(scope, "legacy-conditional", positive(true))
rating:SaveBadge(scope, "legacy-definite", positive(false))
rating:SaveBadge(scope, "legacy-negative", false)
rating:SaveBadge(scope, "checked-situational", positive(true), true)
assert(rating:ReadBadge(scope, "legacy-conditional") and not rating:ReadBadge(scope, "legacy-conditional", nil, nil, true))
assert(rating:ReadBadge(scope, "legacy-definite", nil, nil, true))
assert(rating:ReadBadge(scope, "legacy-negative", nil, nil, true) == false)
assert(rating:ReadBadge(scope, "checked-situational", nil, nil, true))
''')

    def test_unrelated_item_observation_keeps_completed_storage_tooltip_on_rehover(self):
        self.lua_run(r'''
level, worn = 59, 12640
addon:SetSelectedLevelingLevel(level, false)
H.usePaladinReferenceTalents("Retribution")
local leggings, other = "item:21316", "item:12110"
GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end
GetContainerItemLink = function(bag, slot) if bag == 0 and slot == 1 then return leggings end end
GetContainerItemID = function(bag, slot) if bag == 0 and slot == 1 then return 21316 end end
addon:RefreshTooltipPlayerContext()
local highlights = addon.AcquisitionHighlights
addon:InitUIEvents()
ui:PrepareRememberedWorkspace()
H.settle()
assert(highlights.warm and not next(ui.workspaceTargets or {}), "Owned advice should not open a workspace")
local container = {getterName="GetBagItem", getterArgs={0, 1}}
local prepared = assert(highlights:GetWarmTooltip(21316, leggings, UIParent, container), "first bag advice never warmed")
assert(prepared.normal, "prepared bag tooltip has no compact rows")
assert(not highlights:GetWarmTooltip(12110, other, UIParent, {getterName="GetLootItem",getterArgs={1}}))
rating:InvalidateItem(12110, true)
highlights:InvalidateStorage(12110, true)
assert(highlights:GetWarmTooltip(21316, leggings, UIParent, container) == prepared, "unrelated observation made the rehover cold")
rating:InvalidateItem(21316, true)
highlights:InvalidateStorage(21316, true)
assert(not highlights:GetWarmTooltip(21316, leggings, UIParent, container), "changed item retained its old advice")
H.settle()
local refreshed = assert(highlights:GetWarmTooltip(21316, leggings, UIParent, container))
assert(refreshed ~= prepared)
''')

    def test_unreadable_inventory_settles_and_recovers_on_an_event(self):
        self.lua_run(r'''
addon:InitUIEvents()
local itemId,itemLink=GetInventoryItemID,GetInventoryItemLink
ui:Open();H.settle()
GetInventoryItemID=function() error('native unreadable') end
GetInventoryItemLink=function() return nil end
ui:Open()
for i=1,300 do H.now=H.now+1/60;H.tick()end
H.fireEvent('PLAYER_EQUIPMENT_CHANGED',1)
for i=1,300 do H.now=H.now+1/60;H.tick()end
assert(not ui.ownershipCheck and not rating.workScheduled,'Unreadable gear caused endless rescans')
assert(ui.currentOwned.inventoryIncomplete)
GetInventoryItemID,GetInventoryItemLink=itemId,itemLink
H.fireEvent('PLAYER_EQUIPMENT_CHANGED',1);H.settle()
assert(not ui.currentOwned.inventoryIncomplete and ui.currentOwned.equippedSlots.Head.item_id==worn)
''')

    def test_fresh_process_cache_checks_active_talents_and_exact_owned_links(self):
        setup = SETUP + r'''
level=60;worn=7719
GetBuildInfo=function()return 'Forever','71037' end
H.usePaladinReferenceTalents('Retribution')
'''
        compare = r'''
local context=rating:GetContext('Paladin','Retribution','PR',60,ui:GetOwnedSnapshot())
local active=rating:WithCharacterBuild(context,true)
assert(active.activeBuild,'Talent fixture did not activate')
local item=context.catalog.items['9479']
local result=rating:GetOwnedOpportunity(context,item,'item:9479',true)
assert(result and result.delta)
'''
        first = subprocess.run([self.lua, '-'], cwd=ADDON_DIR, input=setup+compare+SERIALIZE,
                               capture_output=True, encoding='utf-8', timeout=120)
        self.assertEqual(first.returncode, 0, first.stderr)
        variants = {
            'matching': '',
            'talents': r'''
local original=C_Traits.GetNodeInfo
C_Traits.GetNodeInfo=function(...)
 local node=original(...)
 if node.activeEntry then node.activeEntry.rank=math.max(0,node.activeEntry.rank-1) end
 return node
end
''',
            'provenance_only': r'''
GetInventoryItemLink=function(_,slot) if slot==1 then return 'item:7719:0:0:0:0:0:0:123:60' end end
''',
            'enchant': r'''
GetInventoryItemLink=function(_,slot) if slot==1 then return 'item:7719:1503:0:0:0:0:0:123:60' end end
''',
        }
        for name, mutation in variants.items():
            with self.subTest(input=name):
                restored = '\naddon:GetCharacterDB().guideComparisons='+first.stdout+r'''
local calls,read=0,rating.ReadSavedOpportunity
function rating:ReadSavedOpportunity(...)
 local result=read(self,...);if result then calls=calls+1 end;return result
end
'''
                expected = int(name in {"matching", "provenance_only"})
                result = subprocess.run([self.lua, '-'], cwd=ADDON_DIR,
                    input=setup+restored+mutation+compare+f'\nassert(calls=={expected},"Incorrect cache reuse")',
                    capture_output=True, encoding='utf-8', timeout=120)
                self.assertEqual(result.returncode, 0, result.stderr or result.stdout)

    def test_saved_page_checks_quest_recipe_and_progression_dependencies(self):
        self.lua_run(r'''
local page={progression=ui:GetProgressionCacheKey(), quests={[42]='Not started/nil'}, recipes={}, standings={}, native={}}
local completed=false
C_QuestLog={IsQuestFlaggedCompleted=function() return completed end, IsOnQuest=function()return false end}
assert(ui:ValidatePreparedPageDependencies(page,function()end))
completed=true
assert(not ui:ValidatePreparedPageDependencies(page,function()end), 'Completed quest reused a stale page')
page.quests={};page.progression='old'
assert(not ui:ValidatePreparedPageDependencies(page,function()end))
''')

    def test_saved_comparisons_and_badges_survive_past_the_former_cutoff(self):
        setup = SETUP.replace('local ui = H.load', 'GetBuildInfo=function() return "Forever", "71091" end\nlocal ui = H.load')
        common = r'''
worn=7719
local function compare()
 local context=rating:GetContext('Paladin','Retribution','LEVELING',level,ui:GetOwnedSnapshot())
 local item=context.catalog.items['9479']
 return rating:GetOwnedOpportunity(context,item,'item:9479',true), context, item
end
local first,context,item=compare()
assert(first and first.delta)
local cache=assert(addon:GetCharacterDB().guideComparisons)
for index=1,1024 do rating:SaveOpportunity(context,item,'fixture-'..index,{status='blocked'},'build') end
assert(rating:ReadSavedOpportunity(context,item,'fixture-1','build').status=='blocked')
rating:SaveOpportunity(context,item,'new',{status='blocked'},'build')
assert(rating:ReadSavedOpportunity(context,item,'fixture-1','build'))
assert(rating:ReadSavedOpportunity(context,item,'fixture-2','build').status=='blocked')
addon:GetCharacterDB().guideComparisons.views = nil
rating.savedResults = nil
assert(rating:ReadSavedOpportunity(context,item,'fixture-1','build'), 'An incomplete view store discarded comparisons')
local count=0
for _, records in pairs(cache.comparisons) do for _ in pairs(records) do count=count+1 end end
assert(count==1026, "A valid historical comparison was dropped")
local badgeScope = "badge/2/inventory"
local winner = rating:SavedInputKey("bags", "winner", "Item-fixture-1", 1, 1)
local loser = rating:SavedInputKey("bags", "loser", "Item-fixture-2", 1, 1)
rating:SaveBadge(badgeScope, winner, {spec={name="Retribution", icon=135873},
    appearance={r=0,g=.4,b=.8}, result={status="best_owned", placement={}}})
rating:SaveBadge(badgeScope, loser, false)
for index=1,80 do rating:SaveOpportunity(context,item,'churn-'..index,{status='blocked'},'build') end
rating.savedResults = nil
assert(rating:ReadBadge(badgeScope, winner).spec.icon == 135873 and rating:ReadBadge(badgeScope, loser) == false)
assert(rating:ReadSavedOpportunity(context,item,'fixture-1','build').status == 'blocked')
assert(rating.savedResults.counts.comparisons == 1106 and rating.savedResults.counts.badges == 2,
    "Reopening the saved store dropped valid comparisons or exact badges")
'''
        result = subprocess.run([self.lua, '-'], cwd=ADDON_DIR, input=setup + common,
                                capture_output=True, encoding='utf-8', timeout=120)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_view_writes_are_atomic_without_an_age_cutoff(self):
        self.lua_run(r'''
local owned=ui:GetOwnedSnapshot()
local inputs={progression=ui:GetProgressionCacheKey(),quests={},recipes={},standings={},native={},observed={}}
local function current() return true end
local char=addon:GetCharacterDB()
char.guideComparisons={version=5,sets={{page={incomplete=true}}}}
char.wishlist['9479']=true
local bank=char.bankCache
assert(not rating:GetSavedPreparedPage(owned,'old'))
assert(char.wishlist['9479'] and char.bankCache==bank)
local function save(key, value)
    rating:SavePreparedPage(owned,key,{rows={value}},inputs,current)
end
for i=1,32 do save('view-'..i,i) end
assert(rating:GetSavedPreparedPage(owned,'view-1').rows[1]==1)
save('view-new',33)
assert(rating:GetSavedPreparedPage(owned,'view-2').rows[1]==2)
assert(rating:GetSavedPreparedPage(owned,'view-1').rows[1]==1)
local writing, valid = nil, true
writing=coroutine.create(function()
    rating:SavePreparedPage(owned,'view-1',{rows={100}},inputs,function() return valid end,coroutine.yield)
end)
assert(coroutine.resume(writing))
assert(coroutine.status(writing)=='suspended')
assert(rating:GetSavedPreparedPage(owned,'view-1').rows[1]==1)
valid=false
while coroutine.status(writing)~='dead' do assert(coroutine.resume(writing)) end
assert(rating:GetSavedPreparedPage(owned,'view-1').rows[1]==1)
char.guideComparisons.views['view-1'].root='invalid'
assert(not rating:GetSavedPreparedPage(owned,'view-1'))
assert(not char.guideComparisons.views['view-1'])
assert(char.wishlist['9479'] and char.bankCache==bank)
''')

    def test_targeted_rebuild_reuses_unchanged_physical_locations(self):
        self.lua_run(r'''
local bagIds = {[0]=7719, [1]=9479}
local reads = {}
C_Container = {
    GetContainerNumSlots=function(bag) return bagIds[bag] and 1 or 0 end,
    GetContainerItemInfo=function(bag, slot)
        reads[bag]=(reads[bag] or 0)+1
        return {itemID=bagIds[bag],hyperlink='item:'..bagIds[bag]}
    end,
}
local previous = ui:BuildOwnedItems()
reads = {}
bagIds[0]=12021
local changed = ui:BuildOwnedItems(false, nil, previous, {bags={[0]=true}})
assert(reads[0]==1 and not reads[1], 'A targeted rebuild reread the unrelated bag')
assert(changed.carriedSlots[0][1].item_id==12021 and changed.carriedSlots[1][1].item_id==9479)
assert(previous.carriedSlots[0][1].item_id==7719, 'Partial rebuild overwrote its verified base')
assert(ui:OwnedLocationsMatch(changed,true))
bagIds[1]=18313
assert(not ui:OwnedLocationsMatch(changed,true), 'Full publication check accepted a concurrent unrelated change')
reads = {}
ui:BuildOwnedItems(false, nil, previous, {bags=true})
assert(reads[0]==1 and reads[1]==1, 'Ambiguous events require complete observations')
local combined, split = 0, 0
C_Container.GetContainerNumSlots=function(bag) return bag==0 and 8 or 0 end
C_Container.GetContainerItemInfo=function() combined=combined+1 end
C_Container.GetContainerItemID=function() split=split+1 end
C_Container.GetContainerItemLink=function() split=split+1 end
ui:BuildOwnedItems()
assert(combined==1 and split==16, 'A sparse bag kept probing the same ambiguous combined API')
''')

    def test_inventory_keeps_exact_links_and_reads_applied_enchant_and_last_socket(self):
        self.lua_run(r'''
local inventory = {
    "item:7719",
    "item:9479::::::10:0:0",
    "|cff0070dd|Hitem:12021:0:0:0:0:0:11:0|h[Fixture boots]|h|r",
    "|cff0070dd|Hitem:16886:1887:0:0:0:23095:10:0|h[Fixture weapon]|h|r",
    "item:18313:::::23096",
}
GetInventoryItemID = function() end
GetInventoryItemLink = function() end
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and #inventory or 0 end,
    GetContainerItemInfo = function(bag, slot)
        local link = inventory[slot]
        return link and {itemID = tonumber(link:match("item:(%d+)")), hyperlink = link}
    end,
}
local owned = ui:BuildOwnedItems()
for slot, link in ipairs(inventory) do
    assert(owned.carriedSlots[0][slot].item_link == link, "An exact carried link was lost")
end
local applied = owned.enhancementItems
assert(#applied == 2 and applied[1].item_id == 16886 and applied[1].enchant_id == 1887
    and #applied[1].gem_ids == 1 and applied[1].gem_ids[1] == 23095,
    "An enchant and a gem in the last socket did not survive the physical inventory scan")
assert(applied[2].item_id == 18313 and not applied[2].enchant_id
    and #applied[2].gem_ids == 1 and applied[2].gem_ids[1] == 23096,
    "A shorter exact link lost its applied gem")
''')

    def test_saved_tooltip_lines_preserve_method_arguments_and_style(self):
        self.lua_run(r'''
local owned, scope = ui:GetOwnedSnapshot(), 'advice/lines'
local inputs = {progression=ui:GetProgressionCacheKey(), quests={}, recipes={}, standings={}, native={}, observed={}}
local function current() return true end
local line = {method='AddDoubleLine', values={'Left', 'Right', 1, .75, .5, 0, .25, 1, false},
    style={kind='purpose', indent=12, group=1, purpose='Solo', color={.1,.2,.3}}}
rating:SaveAdvice(owned, scope, 'roundtrip', {normal={line}}, inputs, current)
line.values[1], line.style.purpose = 'changed', 'changed'
local first = assert(rating:ReadAdvice(owned, scope, 'roundtrip', current)).normal[1]
assert(first.method=='AddDoubleLine' and #first.values==9 and first.values[1]=='Left' and first.values[2]=='Right')
assert(first.values[8]==1 and first.values[9]==false and first.style.purpose=='Solo' and first.style.color[2]==.2)
first.values[1]='later draw'
assert(rating:ReadAdvice(owned, scope, 'roundtrip', current).normal[1].values[1]=='Left')
''')

    def test_equivalent_guide_generation_keeps_saved_results(self):
        self.lua_run(r'''
GetBuildInfo = function() return "1.60.1", "71309" end
local bundle = assert(BigBiSListData.guide_index)
local owned = ui:GetOwnedSnapshot()
local inputs = {progression=ui:GetProgressionCacheKey(), quests={}, recipes={}, standings={}, native={}, observed={}}
local function current() return true end
bundle.generation = "f02749873e3dd469363b28b80b9074671ba33a1e0479a03e4b6159dac11b9c05"
assert(rating:SavePreparedPage(owned, "inherited-view", {rows={{item_id=12640, name="Lionheart Helm"}}}, inputs, current))
rating:SaveAdvice(owned, "item-advice", "band", {notice="saved answer"}, inputs, current)
local persisted = addon:GetCharacterDB().guideComparisons

bundle.generation = "6612236f7f7832770f73414d9419da6d4305a65dde208fc3627e1dccee704c20"
rating.savedResults, rating.savedGeneration = nil, nil
local page = rating:GetSavedPreparedPage(owned, "inherited-view")
assert(page and page.rows[1].item_id == 12640, "Equivalent Guide generation discarded the saved view")
assert(rating:ReadAdvice(owned, "item-advice", "band", current).notice == "saved answer")
assert(addon:GetCharacterDB().guideComparisons == persisted)

bundle.generation = string.rep("0", 64)
rating.savedResults, rating.savedGeneration = nil, nil
assert(not rating:GetSavedPreparedPage(owned, "inherited-view"), "Unreviewed Guide generation restored stale data")
''')

    def test_equivalent_scheduler_guide_rebuild_keeps_saved_results(self):
        self.lua_run(r'''
GetBuildInfo = function() return "1.60.1", "71346" end
local bundle = assert(BigBiSListData.guide_index)
local old = "b636171e96cc2d28aed69803a74a13281dd4ec0e4c290d31e1664c7adda33cd3"
local rebuilt = "5391d248e8a5737d897da70953eebc3bf0a6b875e886a04c1e54dcde44e85b3a"
local owned = ui:GetOwnedSnapshot()
local inputs = {progression=ui:GetProgressionCacheKey(), quests={}, recipes={}, standings={}, native={}, observed={}}
local function current() return true end
bundle.generation = old
assert(rating:SavePreparedPage(owned, "scheduler-producer-rebuild", {rows={{item_id=12640, name="Lionheart Helm"}}}, inputs, current))
rating:SaveAdvice(owned, "item-advice", "band", {notice="saved comparison"}, inputs, current)
local retained = addon:GetCharacterDB().guideComparisons
assert(rating:ReadAdvice(owned, "item-advice", "band", current).notice == "saved comparison")

for _, generation in ipairs({rebuilt, "3bafdd3c76c9785fe4c656848c413e0bd6281ca12734c1c118b237a5e9453b2f"}) do
    bundle.generation = generation
    rating.savedResults, rating.savedGeneration = nil, nil
    local page = rating:GetSavedPreparedPage(owned, "scheduler-producer-rebuild")
    assert(page and page.rows[1].item_id == 12640, "The equivalent Guide rebuild discarded the saved page")
    assert(rating:ReadAdvice(owned, "item-advice", "band", current).notice == "saved comparison")
    assert(addon:GetCharacterDB().guideComparisons == retained, "The equivalent Guide rebuild replaced valid saved advice")
end
''')

    def test_isolated_proposals_rebuild_keeps_71619_saved_results(self):
        self.lua_run(r"""
GetBuildInfo = function() return "1.60.1", "71619" end
local bundle = assert(BigBiSListData.guide_index)
local owned = ui:GetOwnedSnapshot()
local inputs = {progression=ui:GetProgressionCacheKey(), quests={}, recipes={}, standings={}, native={}, observed={}}
local function current() return true end
bundle.generation = "77f9856807b9d56962f3ed1c19eb144aac7e962250921ba5908c160c07a97d4a"
assert(rating:SavePreparedPage(owned, "offers", {rows={{item_id=272409, name="Ring of Awareness"}}}, inputs, current))
rating:SaveAdvice(owned, "item-advice", "ring", {notice="retained comparison"}, inputs, current)
local stored = assert(addon:GetCharacterDB().guideComparisons)
for _, rebuilt in ipairs({
    "3b63f56d59660cfae2cd634e79bb5a452e3921f033e198967bcbfb066bc0e13c",
    "4b7a76af122cb7bb0d0946e85f1df2c57afb8df645538449b7785c538581d086",
    "9582ce79bd5174e864959d9e8f056fb6740a1f3c3ce8087470567f4b5b184fc7",
    "dec12566aa9854f0fce3c1870c0e427426dba8bbfac3094e8138ac7968788859",
    "1b0b099dc4f8b5516e9b69c9a486b0644118f4ac3e871db5805f8b1ded41e6c5",
    "39a72ab438de82452afa9cfb9c84f54b7b5593a15a52e3a1ec0aec766dbdbc46",
    "f778792b84b0521deef86c137a854be1d52b19f6c888c79b080d4b19ed9a7291",
    "29d5b144edf6b4fdb331a43ddf7676c914d11c279fc3a40653ee9a8d06a8cab1",
}) do
    bundle.generation = rebuilt
    rating.savedResults, rating.savedGeneration, rating.savedResultsBuild = nil, nil, nil
    local page = rating:GetSavedPreparedPage(owned, "offers")
    assert(page and page.rows[1].item_id==272409, "Lost reviewed page during proposal rebuild")
    assert(rating:ReadAdvice(owned, "item-advice", "ring", current).notice=="retained comparison")
    assert(addon:GetCharacterDB().guideComparisons==stored)
end
bundle.generation = string.rep("0",64)
rating.savedResults, rating.savedGeneration, rating.savedResultsBuild = nil, nil, nil
assert(not rating:GetSavedPreparedPage(owned, "offers"))
assert(not rating:ReadAdvice(owned, "item-advice", "ring", current))
""")

    def test_previous_writer_rebinds_saved_positive_and_negative_in_fresh_processes(self):
        setup = r'''
dofile("tests/fixtures/forever_cache_generation_52729d5a.lua")
GetBuildInfo = function() return "1.60.1", "71619" end
local bundle=assert(BigBiSListData.guide_index)
local calls=0
local function check()
    local context=rating:GetContext("Paladin","Retribution","LEVELING",49,ui:GetOwnedSnapshot())
    local item=context.catalog.items["9479"]
    local function ask(key, delta)
        return rating:CompareOnce(context,item,"item:9479",key,nil,function()
            calls=calls+1
            if delta then return {delta=delta} end
        end)
    end
    assert(ask("owned",34).delta==34)
    assert(ask("negative")==nil)
end
'''
        seed = self.lua_run(setup + r'''
bundle.generation="4b7a76af122cb7bb0d0946e85f1df2c57afb8df645538449b7785c538581d086"
rating.work={badgePhase="hover"}
check()
rating.work=nil
assert(calls==2 and next(rating.comparisonWrites))
rating:FlushCompletedComparisons()
''' + SERIALIZE)
        for session in ("reload", "relog"):
            with self.subTest(session=session):
                seed = self.lua_run(setup + "addon:GetCharacterDB().guideComparisons=" + seed + r'''
local saved=addon:GetCharacterDB().guideComparisons
check()
assert(calls==0 and addon:GetCharacterDB().guideComparisons==saved)
''' + SERIALIZE)
        self.lua_run(setup + "addon:GetCharacterDB().guideComparisons=" + seed + r'''
bundle.generation=string.rep("0",64)
check()
assert(calls==2, "Unknown compiler generation borrowed either answer")
''')

    def test_equivalent_ring_rebuild_keeps_71427_comparisons(self):
        self.lua_run(r"""
dofile("tests/fixtures/forever_cache_generation_52729d5a.lua")
GetBuildInfo = function() return "1.60.1", "71427" end
local bundle = assert(BigBiSListData.guide_index)
local current = bundle.generation
bundle.generation = "99bbf262c39705d4bdbf06c87f749fe916cc2662a95677a1c468008fdea784af"
local owned = ui:GetOwnedSnapshot()
local context = rating:GetContext("Paladin", "Retribution", "LEVELING", 49, owned)
local item = context.catalog.items["9479"]
local calls = 0
local function compare()
    calls = calls + 1
    return {delta = 34}
end
assert(rating:CompareOnce(context,item,"item:9479","ring-update",nil,compare).delta==34)
H.settle()
local stored = assert(addon:GetCharacterDB().guideComparisons)
bundle.generation = "00b40fbee31d0dda465e3eb8f57630219e149cbbb17000e22d58a58748d08efc"
rating.savedResults, rating.savedGeneration, rating.savedResultsBuild = nil, nil, nil
assert(rating:CompareOnce(context,item,"item:9479","ring-update",nil,compare).delta==34 and calls==1)
bundle.generation = current
rating.savedResults, rating.savedGeneration, rating.savedResultsBuild = nil, nil, nil
assert(rating:CompareOnce(context,item,"item:9479","ring-update",nil,compare).delta==34)
assert(calls==1 and addon:GetCharacterDB().guideComparisons==stored, "Guide rebuild discarded valid numerical advice")
bundle.generation = string.rep("0",64)
rating.savedResults, rating.savedGeneration, rating.savedResultsBuild = nil, nil, nil
assert(rating:CompareOnce(context,item,"item:9479","ring-update",nil,compare).delta==34)
assert(calls==2, "An unknown generation reused a stale calculation")
""")

    def test_hover_result_survives_partial_writer_and_logout(self):
        setup = r'''
local owned=ui:GetOwnedSnapshot()
local context=rating:GetContext("Paladin","Retribution","LEVELING",49,owned)
local item=context.catalog.items["9479"]
local calls=0
local function ask()
    local value=rating:CompareOnce(context,item,"item:9479","held-hover",nil,function()
        calls=calls+1
        return {delta=34,comparisonTrace={before={},after={},hasEffects=false}}
    end)
    assert(value.delta==34 and value.comparisonTrace.before and value.comparisonTrace.after)
    return value
end
'''
        seed = self.lua_run(setup + r'''
rating.work={badgePhase="hover"}
local answer=ask()
rating.work=nil
local _,write=next(assert(rating.comparisonWrites))
assert(write and write.thread)
local midTrace=false
for i=1,40 do
    assert(coroutine.resume(write.thread))
    assert(coroutine.status(write.thread)=="suspended","no yield inside trace")
    for level=1,30 do
        if not debug.getinfo(write.thread,level,"f") then break end
        local locals={}
        for n=1,80 do
            local key,val=debug.getlocal(write.thread,level,n)
            if not key then break end
            locals[key]=val
        end
        if locals.value==answer.comparisonTrace and locals.field and locals.data and locals.sourceFields then
            assert(locals.sourceFields~=locals.value and locals.sourceFields[locals.field]==locals.data)
            midTrace=true
            break
        end
    end
    if midTrace then break end
end
assert(midTrace,"trace writer never yielded after starting iteration")
answer.comparisonTrace.explanation={raw={strength=7}}
assert(ask()==answer and calls==1)
rating:FlushCompletedComparisons()
assert(not next(rating.comparisonWrites))
''' + SERIALIZE)
        self.lua_run(setup+"addon:GetCharacterDB().guideComparisons = "+seed+r'''
local restored=ask()
assert(calls==0)
local explanation=restored.comparisonTrace.explanation
assert(not explanation,"later hover detail leaked into the earlier snapshot")
''')

    def test_browse_projection_rebuilds_paths_without_changing_the_selected_route(self):
        self.lua_run(r'''
local owned = ui:GetOwnedSnapshot()
local input = {progression=ui:GetProgressionCacheKey(), quests={}, recipes={}, standings={}, native={}, observed={}}
local function current() return true end
local option = {source_type="vendor", source={type="vendor", vendor_id=22, token_sources={
    {type="dungeon_drop", zone="Blackrock Spire", token_item_id=9101},
    {type="dungeon_drop", zone="Scholomance", token_item_id=9102},
}}}
local filters = {zone="Blackrock Spire"}
local chosen=assert(addon:GetAccessOptionFilterMatch(option,filters,"PR"))
assert(chosen.dependency.token_item_id==9101 and chosen.option==option)
local route={option=option,source_match=chosen,source_label="Vendor",location_label="Blackrock Spire"}
local rows={{1,"10090",route,{source="Vendor",location="Blackrock Spire"}}}
local page = {workspaceKey="endgame/By Slot",rows={{item_id=10090,name="Gothic Plate Helmet",access_options={option}}},actions={}}
local record = assert(rating:SavePreparedPage(owned,"filtered",page,input,current))
rating:QueueSavedBrowseProjection(record,"filtered","blackrock",owned,rows,current)
H.settle()
local stored=assert(record.browseProjection)
assert(option._source_paths and option._path_context,"Saving a projection mutated its source")
assert(not rating:GetSavedBrowseProjection(record,"elsewhere",owned))
local steps=0
local saved=assert(rating:GetSavedBrowseProjection(record,"blackrock",owned,function() steps=steps+1 end))
local copy=saved[1][3]
assert(not copy.option._source_paths and not copy.option._path_context,"Derived path tables duplicated on disk")
assert(copy.source_match.option==copy.option and copy.source_match.dependency==copy.option.source.token_sources[1])
assert(copy.source_match.dependency.token_item_id==9101 and saved[1][4].location=="Blackrock Spire")
for _, test in ipairs({{"Blackrock Spire",9101},{"Scholomance",9102},{"Molten Core",false}}) do
    local result=addon:GetAccessOptionFilterMatch(copy.option,{zone=test[1]},"PR")
    assert((result and result.dependency.token_item_id or false)==test[2],"Rebuilt path crossed dependencies")
end
assert(steps>0 and copy.option._source_paths and copy.option._path_context)
-- Structural corruption in the copied graph still invalidates the projection.
local root=stored.nodes[tonumber(stored.root:sub(2))]
root[2][1]="\0019999999"
assert(not rating:GetSavedBrowseProjection(record,"blackrock",owned))
assert(rating:GetSavedPreparedPage(owned,"filtered"),"A broken projection removed the validated underlying page")
''')

    def test_packed_zone_pruning_preserves_fallback_and_original_ordinals(self):
        self.lua_run(r'''
local owned = ui:GetOwnedSnapshot()
local inputs = {progression=ui:GetProgressionCacheKey(), quests={}, recipes={}, standings={}, native={}, observed={}}
local function row(id,paths)
    local options = paths and {{_path_context={phase=1,paths=paths}}} or {}
    return {item_id=id,name="Case "..id,access_options=options,zone="Target",slot="Head"}
end
local target = {candidate={zone="Other",zones={"Target"}}}
local other = {candidate={zone="Other",zones={"Other"}}}
local empty, missing = row(2), row(3,{})
local rows = {row(1,{other}), empty, missing, row(4,{target}), row(5,{other})}
rows[5].catalogOnly=true
rows[6] = row(6,{{candidate={zones={}}}})
rows[7] = row(7,{{candidate={zones={}}},target})
rows[8] = row(8,{{candidate={}}})
local function option(side, sides)
    return {side=side, source={side=side, sides=sides}}
end
local trade = {is_trade_option=true, _source_paths={}, _path_context={phase=1,paths={{candidate={is_trade_option=true}}}}}
local function routes(id, ...)
    rows[id]=row(id)
    rows[id].access_options={...}
end
routes(9,option("Horde"))
routes(10,option("Horde",{"Alliance"}))
routes(11,option("Horde"),rows[4].access_options[1])
routes(12,trade)
routes(13,trade,rows[4].access_options[1])
routes(14,{is_trade_option=true,_source_paths={},_path_context={phase=1,paths={target}}})
routes(15,option("Alliance"))
local page = {workspaceKey="endgame/By Slot",rows=rows,actions={}}
local record = assert(rating:SavePreparedPage(owned,"zones",page,inputs,function() return true end))
local function read(side,many)
    local restored = assert(rating:GetSavedPreparedPage(owned,"zones"))
    local single, multiple = "Target",nil
    if many then single,multiple=nil,{Target=true, Elsewhere=true} end
    local visible,positions = restored.readZoneRows(single,multiple,1,nil,side)
    assert(visible and positions)
    for i,r in ipairs(visible) do
        assert(r==restored.readPreparedRow(positions[i]) and r.item_id==positions[i])
    end
    return table.concat(positions,",")
end
assert(read()=="2,3,4,5,7,8,9,10,11,13,14,15",read())
assert(read("Alliance")=="2,3,4,5,7,8,10,11,13,14,15",read("Alliance"))
assert(read("Horde")=="2,3,4,5,7,8,9,10,11,13,14",read("Horde"))
assert(read("Alliance",true)==read("Alliance"))
-- A malformed pair cannot prove a negative. A complete-looking flag
-- embedded in a broken number must never stitch its fragments together.
local first
for index, view in pairs(record.viewport) do
    if view.item_id == 1 then first = index; break end
end
local intact = assert(record.nodes[first])
local key = "s" .. (#record.strings + 1) .. ";"
record.strings[#record.strings + 1] = "filterTest"
local function withExtra(encoded)
    record.nodes[first] = intact:sub(1,1) .. key .. encoded .. intact:sub(2)
    local kept = read("Alliance", true)
    record.nodes[first] = intact
    return kept
end
local stable = read("Alliance", true)
for _, token in ipairs({"n0;", "t", "f", "n-0.75;", "n3e-5;"}) do
    assert(withExtra(token) == stable, "A valid field changed the zone projection")
end
for _, token in ipairs({"n1s1;t;", "n1s1;r2;;", "n--1;", "n1e999;", "n1|;", "s-5;",
                         "n" .. string.rep("9", 309) .. ";"}) do
    assert(withExtra(token) == "1," .. stable, "Zone pruning hid a malformed row with " .. token)
end
-- Relocate a string so its former dictionary entry is unused, then damage
-- the old entry. No negative projection may trust an incomplete token scan.
local old
for i,name in ipairs(record.strings) do if name=="Case 1" then old=i end end
local spare=#record.strings+1
record.strings[spare],record.strings[old]="Case 1",false
for i,n in ipairs(record.nodes) do
    if type(n)=="string" then record.nodes[i]=n:gsub("s"..old..";","s"..spare..";") end
end
assert(read("Alliance",true)=="1,2,3,4,5,6,7,8,9,10,11,12,13,14,15","Unsafe negative projection")
record.strings[old]="unused"
local token
for i,name in ipairs(record.strings) do if name=="zones" then token="s"..i..";r%d+;" end end
assert(token)
for i,n in ipairs(record.nodes) do
    if type(n)=="string" then record.nodes[i]=n:gsub(token,function(v) return v:gsub("r%d+;","r99999;") end) end
end
assert(read()=="1,2,3,4,5,6,7,8,9,10,11,13,14,15","Corrupt zones incorrectly rejected a possible match")
''')

    def test_current_publication_reuses_only_proven_inputs(self):
        # Do not substitute the vintage generation here. Exercise the actual
        # writer, its lossless checked results and an unseen publication.
        setup = """
GetBuildInfo = function() return "1.60.1", "71619" end
local page = BigBiSListData.published_gear
local function change(value)
    return (value:sub(1,1) == "a" and "b" or "a") .. value:sub(2)
end
local owned = ui:GetOwnedSnapshot()
local context = rating:GetContext("Paladin", "Retribution", "LEVELING", 49, owned)
local item = context.catalog.items["9479"]
local inputs = {progression=ui:GetProgressionCacheKey(), quests={}, recipes={}, standings={}, native={}, observed={}}
local function current() return true end
local calls = 0
local function ask(miss)
    local result = rating:CompareOnce(context, item, "item:9479", "changing-guide", nil, miss)
    H.settle()
    return result
end
local function score()
    calls = calls + 1
    return {delta=0.1+0.2}
end
"""
        old = self.lua_run(setup + """
assert(ask(nil)==nil)
assert(ask(score).delta==0.1+0.2 and calls==1)
assert(rating:SavePreparedPage(owned, "changing-list",
    {assessments={ring={gain=0.1+0.2, loss=-8.2457759999999212}}}, inputs, current))
""" + SERIALIZE)
        for case, change, rescored in (
                ("unchanged", "", False),
                ("route", "page.signature=change(page.signature)", False),
                ("numerical", "page.signature=change(page.signature); "
                 "page.comparison_signature=change(page.comparison_signature)", True),
                ("unproven", "page.signature=change(page.signature); page.comparison_signature=nil", True)):
            with self.subTest(case=case):
                self.lua_run(setup + change + "\naddon:GetCharacterDB().guideComparisons=" + old + f"""
local restored = rating:GetSavedPreparedPage(owned, "changing-list")
if {str(case == "unchanged").lower()} then
    local ring = assert(restored).assessments.ring
    assert(ring.gain==0.1+0.2 and ring.loss==-8.2457759999999212)
else
    assert(not restored, "stale list survived a publication change")
end
local cached = ask(nil)
assert((cached==nil)=={str(rescored).lower()})
assert(ask(score).delta==0.1+0.2)
assert(ask(score).delta==0.1+0.2 and calls=={int(rescored)})
""")

    def test_prior_acquisition_revision_keeps_comparisons(self):
        setup = """
dofile("tests/fixtures/forever_cache_generation_52729d5a.lua")
GetBuildInfo = function() return "1.60.1", "71619" end
local owned = ui:GetOwnedSnapshot()
local context = rating:GetContext("Paladin", "Retribution", "LEVELING", 49, owned)
local item = context.catalog.items["9479"]
local calls = 0
local function ask()
    local value = rating:CompareOnce(context,item,"item:9479","source-only",nil,function()
        calls = calls + 1
        return {delta=34}
    end)
    assert(value.delta == 34)
    H.settle()
end
"""
        old = self.lua_run(setup + """
BigBiSListData.guide_index.generation = "e09c7a4aaa94eb43f1adf9482e03a7629fd114af8a9b19cf3b552f4b632f271a"
BigBiSListData.published_gear.signature = "b073df148ac415a4ec1c6eaf75b3959e793f9c3c0ef810a8b227512336a0a5ab"
BigBiSListData.published_gear.comparison_signature = nil
ask()
assert(calls==1)
""" + SERIALIZE)
        # Only this historical publication was proven equivalent to the
        # unsigned predecessor. The live pack can contain new rankings.
        equivalent = """
BigBiSListData.published_gear.signature = "2855d5a6c399e1d9198193f872e88636ab029cee20bca7f27731275d920cff2d"
BigBiSListData.published_gear.comparison_signature = "52db78698cb63a714074ae9f55bc9ddf6629bac880c8bb93860c6ddb8ed418e2"
"""
        # Dec 25 Holy and Discipline grade/order changes after stabilizing claim IDs.
        changed = """
BigBiSListData.published_gear.signature = "6a72014b208b6486337a9f4f552d97a8332fc72fa019dee45d4920b2a75c2405"
BigBiSListData.published_gear.comparison_signature = "8c062645ac657846bdc410d0ca88917c9b2ab62c6d11ecf380949b7cf6bc7b0f"
"""
        restore = "addon:GetCharacterDB().guideComparisons = "
        for migration in ("legacy", "migrated"):
            with self.subTest(migration=migration):
                self.lua_run(setup + changed + restore + old + """
ask()
assert(calls==1, "Changed publisher inputs reused an incompatible comparison")
ask()
assert(calls==1, "The replacement comparison was not retained")
""")
                old = self.lua_run(setup + equivalent + restore + old + """
ask()
assert(calls==0, "A source-only edit invalidated a saved comparison")
""" + SERIALIZE)
        # A different publication with identical comparison inputs must keep
        # the numbers even as its presentation and saved views are rebuilt.
        self.lua_run(setup + equivalent + restore + old + """
BigBiSListData.published_gear.signature = string.rep("c", 64)
ask()
assert(calls==0, "Changing only the publication discarded valid numbers")
""")
        self.lua_run(setup + equivalent + restore + old + """
BigBiSListData.guide_index.generation = "unrecognized"
ask()
assert(calls==1, "Unexpected compiler identity reused a comparison")
""")

    def test_ironfeather_transition_reuses_numbers_but_refreshes_presentation(self):
        setup = SETUP + """
dofile("tests/fixtures/forever_cache_generation_52729d5a.lua")
GetBuildInfo = function() return "1.60.1", "71427" end
local catalog = BigBiSListData.published_gear
local owned = ui:GetOwnedSnapshot()
local context = rating:GetContext("Paladin", "Retribution", "LEVELING", 49, owned)
local item = context.catalog.items["9479"]
local calls = 0
local function ask()
    local value = rating:CompareOnce(context,item,"item:9479","publication",nil,function()
        calls = calls + 1
        return {delta=34}
    end)
    assert(value.delta == 34)
    H.settle()
    assert(#H.errors == 0,table.concat(H.errors))
end
local function current() return true end
"""
        seed = setup + """
BigBiSListData.guide_index.generation = "8cd72ff1eba46eec77009b66b376f17f94451e90038ad09dca8eff6f2a773f67"
catalog.signature = "e9e4716ca49a1c7fd9e5fbbd55e1e40a92334693f4b5d07658fc28e1983d2b8a"
ask()
assert(calls == 1)
local inputs = {progression=ui:GetProgressionCacheKey(), quests={}, recipes={}, standings={}, native={}, observed={}}
assert(rating:SavePreparedPage(owned,"routes",{rows={{item_id=15066}}},inputs,current))
assert(rating:SaveAdvice(owned,"advice/routes","old",{notice="wrong slot"},inputs,current))
rating:SaveBadge("badge/2/routes", "old", false)
assert(rating:ReadBadge("badge/2/routes", "old") == false)
"""
        def replay(script):
            run = subprocess.run([self.lua, "-"], cwd=ADDON_DIR, input=script + SERIALIZE,
                                 capture_output=True, encoding="utf-8", timeout=120)
            self.assertEqual(run.returncode, 0, run.stderr)
            return "addon:GetCharacterDB().guideComparisons = " + run.stdout + chr(10)

        previous = replay(seed)
        transition = """
ask()
assert(calls == 0, "A publication-only change caused rescoring")
assert(not rating:GetSavedPreparedPage(owned,"routes"))
assert(not rating:ReadAdvice(owned,"advice/routes","old",current))
assert(rating:ReadBadge("badge/2/routes","old") == nil)
"""
        restored = replay(setup + previous + transition)
        replay(setup + restored + transition)
        replay(setup + previous + 'catalog.signature="unknown"\nask()\nassert(calls==1)\n')

    def test_build_scoped_guide_generation_preserves_historical_advice(self):
        self.lua_run(r'''
dofile("tests/fixtures/forever_cache_generation_52729d5a.lua")
local source = BigBiSListData.runtime_indexes
local bundle = assert(BigBiSListData.guide_index)
local newSource, newCompiler = source.guide_signature, bundle.generation
local oldSource = "b90d5cb7297f49a3b90f484a94c0ba9b7a116b40e5137e7f4a565395b6169c26"
local oldCompiler = "f02749873e3dd469363b28b80b9074671ba33a1e0479a03e4b6159dac11b9c05"
local owned = ui:GetOwnedSnapshot()
local inputs = {progression=ui:GetProgressionCacheKey(), quests={}, recipes={}, standings={}, native={}, observed={}}
local function current() return true end
local function use(build, signature, compiler)
    GetBuildInfo = function() return "1.60.1", build end
    source.guide_signature, bundle.signature, bundle.generation = signature, signature, compiler
    rating.savedResults, rating.savedGeneration, rating.savedResultsBuild = nil, nil, nil
end
for _, build in ipairs({"71139", "71309", "71346", "71427", "999999"}) do
    addon:GetCharacterDB().guideComparisons = nil
    use(build, oldSource, oldCompiler)
    assert(rating:SaveAdvice(owned, "advice/transition", "band", {notice=build}, inputs, current))
    use(build, newSource, newCompiler)
    local restored = rating:ReadAdvice(owned, "advice/transition", "band", current)
    if build == "71139" or build == "71309" then
        assert(restored and restored.notice == build, "Equivalent historical advice was lost")
    else
        assert(not restored, "Changed or unknown client retained pre-update advice")
    end
end

addon:GetCharacterDB().guideComparisons = nil
use("71346", "3365c4bedb3cbaeeb1dde76c18168d96c2df56081480fb1b855881d09b59fdae",
    "3bafdd3c76c9785fe4c656848c413e0bd6281ca12734c1c118b237a5e9453b2f")
assert(rating:SaveAdvice(owned, "advice/transition", "band", {notice="active Guide"}, inputs, current))
use("71346", newSource, newCompiler)
local restored = rating:ReadAdvice(owned, "advice/transition", "band", current)
assert(restored and restored.notice == "active Guide", "A byte-identical active Guide rebuild discarded advice")
use("71427", newSource, newCompiler)
assert(not rating:ReadAdvice(owned, "advice/transition", "band", current), "New client reused an old build identity")
local priorSource = "254a31db4b54cda91e6306688f9cacd871109d015e7991970ad20369f0750b3f"
local priorCompiler = "4110593d1c272a4b3cc73ae2e27c0608ed3553961d849d6a3bab5f00923fcfc5"
use("71427", priorSource, priorCompiler)
assert(rating:SaveAdvice(owned, "advice/transition", "band", {notice="before patch"}, inputs, current))
use("71427", newSource, newCompiler)
assert(rating:ReadAdvice(owned, "advice/transition", "band", current).notice == "before patch")
use("71619", newSource, newCompiler)
assert(not rating:ReadAdvice(owned, "advice/transition", "band", current), "Crossed client build")
''')

    def test_saved_table_can_restore_before_the_advice_index_finishes(self):
        self.lua_run(r'''
local owned = ui:GetOwnedSnapshot()
local inputs = {progression=ui:GetProgressionCacheKey(), quests={}, recipes={}, standings={}, native={}, observed={}}
local function current() return true end
assert(rating:SavePreparedPage(owned, 'saved-table', {rows={{item_id=10,name='Prepared row'}}}, inputs, current))
for index=1,80 do
    rating:SaveAdvice(owned, 'expected-advice', tostring(index), {mark=index % 2 == 0}, inputs, current)
end
local persisted = addon:GetCharacterDB().guideComparisons
local bytes = persisted.bytes
rating.savedResults = nil
assert(rating:GetSavedPreparedPage(owned, 'saved-table').rows[1].name == 'Prepared row')
assert(rating.savedResults == nil and rating.savedResultsBuild.views, 'A saved table indexed all advice before opening')
assert(rating:ReadAdvice(owned, 'expected-advice', '1', current).mark == false)
assert(rating:ReadAdvice(owned, 'expected-advice', '80', current).mark == true)
assert(not rating.savedResultsBuild and rating.savedResults.root == persisted
    and rating.savedResults.counts.comparisons == 80 and persisted.bytes == bytes,
    'Completing the shared index dropped or double-counted stored advice')
''')

    def test_saved_badge_read_does_not_need_the_full_advice_index(self):
        self.lua_run(r'''
local owned, scope = ui:GetOwnedSnapshot(), 'badge/2/index-test'
local inputs = {progression=ui:GetProgressionCacheKey(), quests={}, recipes={}, standings={}, native={}, observed={}}
local function current() return true end
local key = rating:SavedInputKey('bags', 'ordinary', 'Item-history-copy', 1, 1)
local alias = rating:SavedInputKey('bags', 'ordinary', false, 1, 1)
rating:SaveBadge(scope, key, false, true)
for index=1,80 do
    rating:SaveAdvice(owned, 'expected-advice', tostring(index), {mark=index % 2 == 0}, inputs, current)
end
local persisted = addon:GetCharacterDB().guideComparisons
local bytes = persisted.bytes
rating.savedResults = nil
local mark, witness = rating:ReadBadge(scope, alias, true)
assert(mark == false and witness == 'Item-history-copy', 'The compact badge did not keep its singleton witness')
assert(not rating.savedResults and rating.savedResultsBuild.badges, 'A badge indexed the full advice ledger on first use')
assert(persisted.bytes == bytes, 'A partial index reset the saved ledger byte count')
assert(rating:ReadBadge(scope, key) == false)
assert(rating:ReadAdvice(owned, 'expected-advice', '80', current).mark == true)
assert(not rating.savedResultsBuild and persisted.bytes == bytes and rating.savedResults.counts.badges == 1)
assert(rating.savedResults.counts.comparisons == 80 and rating:ReadBadge(scope, key) == false)
''')

    def test_positional_saved_keys_keep_existing_bytes(self):
        self.lua_run(r'''
local function previous(value)
    local kind = type(value)
    if kind == "string" then return #value .. ":" .. value end
    if kind ~= "table" then return kind .. ":" .. tostring(value) end
    local fields = {}
    for key, field in pairs(value) do
        if key ~= "ownedItems" and type(field) ~= "function" then
            fields[#fields + 1] = previous(key) .. "=" .. previous(field)
        end
    end
    table.sort(fields)
    return "{" .. table.concat(fields, ";") .. "}"
end
local function compare(...)
    assert(rating:SavedInputKey(...) == previous({...}), "Existing saved key changed")
end
compare()
compare("bags", "item:12", false, nil, 1)
compare({x = "a;b", z = false, [42] = 1.5, ownedItems = {stale = true}}, function() end)
local values = {[1] = {ring = {16, 18}}, [2] = false, [8] = 8, [10] = ":", [11] = 0, [21] = "last"}
for count = 1, 24 do compare(unpack(values, 1, count)) end
''')

    def test_early_saved_badge_checks_current_root_and_singleton_witness(self):
        self.lua_run(r'''
local build, player = "71309", "Player-fixture"
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitGUID = function() return player end
local owned, scope = ui:GetOwnedSnapshot(), "badge/2/first-draw"
local dependencies = {progression=ui:GetProgressionCacheKey(), quests={}, recipes={}, standings={}, native={}, observed={}}
local function current() return true end
local exact = rating:SavedInputKey("bags", "copy", "Item-active-a", 1, 1)
local alias = rating:SavedInputKey("bags", "copy", false, 1, 1)
local alternative = rating:SavedInputKey("bags", "copy", "Item-active-b", 1, 1)
local conditional = {appearance={r=1,g=.5,b=0}, spec={name="Retribution"},
    result={status="best_owned", conditional=true, placement={}}}
for index = 1, 80 do
    assert(rating:SaveAdvice(owned, "advice/other-copies", tostring(index), {mark=false}, dependencies, current))
end
rating:SaveBadge(scope, exact, false, true)
local character = addon:GetCharacterDB()
local root = character.guideComparisons
local persistedBytes = root.bytes
rating.savedResults = nil
assert(rating:CurrentBadgeStore() == root)
local mark, witness = rating:ReadBadgeFromStore(root, scope, alias, true)
assert(mark == false and witness == "Item-active-a")
assert(rating:ReadBadgeFromStore(root, scope, alias, false) == nil)
assert(rating:ReadBadgeFromStore(root, scope, exact) == false)
assert(not rating.savedResultsBuild and root.bytes == persistedBytes, "First draw indexed or rewrote unrelated records")

local store = root.comparisons[scope]
local original = store[exact]
store[exact] = {badgeVersion=1, mark=false}
assert(rating:ReadBadgeFromStore(root, scope, exact) == nil and rating:ReadBadgeFromStore(root, scope, alias, true) == nil)
store[exact] = original
mark, witness = rating:ReadBadgeFromStore(root, scope, alias, true)
assert(mark == false and witness == "Item-active-a")
rating:SaveBadge(scope, alternative, false, true)
assert(rating:ReadBadgeFromStore(root, scope, alias, true) == nil, "A saved competing copy did not retire the live proof")

-- Install each persisted history before the direct reader sees its scope.
local function restoredRoot(entries)
    local restored, histories = {}, {}
    for key, value in pairs(root) do restored[key] = value end
    for key, value in pairs(root.comparisons) do histories[key] = value end
    histories[scope], restored.comparisons = entries, histories
    character.guideComparisons = restored
    return restored
end
local ambiguous = restoredRoot({[exact] = original, [alternative] = original})
assert(rating:ReadBadgeFromStore(ambiguous, scope, alias, true) == nil, "Ambiguous history claimed this copy")
local crowded = {[exact] = original}
for index = 1, 17 do
    crowded[rating:SavedInputKey("bags", "other"..index, "Item-history-"..index, 1, 1)] = original
end
local partial = restoredRoot(crowded)
assert(rating:ReadBadgeFromStore(partial, scope, alias, true) == nil, "A partial scan accepted a singleton")
assert(rating:ReadBadgeFromStore(partial, scope, exact) == false)
character.guideComparisons = root

build = "71139"
assert(rating:ReadBadgeFromStore(root, scope, exact) == nil)
build, player = "71309", "Player-other"
assert(rating:ReadBadgeFromStore(root, scope, exact) == nil)
player = "Player-fixture"
character.guideComparisons = {}
assert(rating:ReadBadgeFromStore(root, scope, exact) == nil)
character.guideComparisons = root
root.effectUpgrade = "unreconciled"
assert(rating:ReadBadgeFromStore(root, scope, exact) == nil)
root.effectUpgrade = nil

rating:SaveBadge(scope, exact, conditional)
assert(rating:ReadBadgeFromStore(root, scope, exact))
assert(rating:ReadBadgeFromStore(root, scope, exact, nil, true) == nil)
rating:SaveBadge(scope, exact, conditional, true)
assert(rating:ReadBadgeFromStore(root, scope, exact, nil, true).result.conditional)
''')

    def test_saved_advice_is_atomic_and_survives_past_the_former_byte_limit(self):
        self.lua_run(r'''
local owned, scope = ui:GetOwnedSnapshot(), 'advice/test'
local inputs = {progression=ui:GetProgressionCacheKey(), quests={}, recipes={}, standings={}, native={}, observed={}}
local function current() return true end
rating:SavePreparedPage(owned,'workspace',{rows={{item_id=10,name='row',gearAdvisory={player={invalid=function() end}}}}},inputs,current)
local page=assert(rating:GetSavedPreparedPage(owned,'workspace'))
assert(page.rows[1].gearAdvisory==nil)
rating:SaveAdvice(owned,scope,'same',{mark=false},inputs,current)
local active=true
local job=coroutine.create(function()
    rating:SaveAdvice(owned,scope,'same',{mark=true},inputs,function() return active end,coroutine.yield)
end)
assert(coroutine.resume(job) and coroutine.status(job)=='suspended')
active=false
while coroutine.status(job)~='dead' do assert(coroutine.resume(job)) end
assert(rating:ReadAdvice(owned,scope,'same',current).mark==false)
local payload=string.rep('a',600000)
for i=1,9 do rating:SaveAdvice(owned,scope,'entry'..i,{tooltip=payload},inputs,current) end
assert(rating:ReadAdvice(owned,scope,'entry1',current).tooltip==payload)
assert(rating:ReadAdvice(owned,scope,'entry9',current).tooltip==payload)
assert(rating:GetSavedPreparedPage(owned,'workspace').rows[1].name=='row')
local cache=rating.savedResults
assert(cache.bytes.comparisons > 4*1024*1024)
''')

    def test_advice_revalidates_inputs_after_yielding_before_commit(self):
        self.lua_run(r'''
local owned, scope = ui:GetOwnedSnapshot(), 'advice/' .. string.rep('A', 34023)
local inputs = {progression=ui:GetProgressionCacheKey(), quests={}, recipes={}, standings={}, native={}, observed={}}
local function current() return true end
local function save(mark, step)
    return rating:SaveAdvice(owned, scope, 'copy', {mark=mark}, inputs, current, step)
end
assert(save(false))
local stopped = false
local function interrupt(reserve)
    if reserve and not stopped then
        stopped = true
        coroutine.yield()
    end
end
local job = coroutine.create(function() assert(not save(true, interrupt)) end)
assert(coroutine.resume(job) and stopped and coroutine.status(job) == 'suspended')
inputs.changed = true
assert(coroutine.resume(job) and coroutine.status(job) == 'dead')
assert(rating:ReadAdvice(owned, scope, 'copy', current).mark == false)
inputs.changed = nil
assert(save(true, interrupt))
assert(rating:ReadAdvice(owned, scope, 'copy', current).mark == true)
''')

    def test_first_saved_advice_draw_reads_one_current_record(self):
        self.lua_run(r'''
local owned, scope = ui:GetOwnedSnapshot(), 'advice/first-draw'
local inputs = {progression=ui:GetProgressionCacheKey(), quests={}, recipes={}, standings={}, native={}, observed={}}
local function current() return true end
for index=1,80 do
    assert(rating:SaveAdvice(owned, 'advice/other-items', tostring(index), {mark=false}, inputs, current))
end
assert(rating:SaveAdvice(owned, scope, 'copy', {mark=true}, inputs, current))
local persisted = addon:GetCharacterDB().guideComparisons
local bytes = persisted.bytes
rating.savedResults = nil
assert(rating:ReadAdvice(owned, scope, 'copy', current).mark == true)
assert(not rating.savedResults and rating.savedResultsBuild.header and not rating.savedResultsBuild.views,
    'First advice draw indexed unrelated saved records')
assert(persisted.bytes == bytes and rating:ReadAdvice(owned, scope, 'absent', current) == nil)
local replaced
local function superseded()
    if not replaced then
        replaced = true
        assert(rating:SaveAdvice(owned, scope, 'copy', {mark=false}, inputs, current))
    end
    return true
end
assert(rating:ReadAdvice(owned, scope, 'copy', superseded) == nil, 'An older read published after its record changed')
assert(rating:ReadAdvice(owned, scope, 'copy', current).mark == false)
assert(rating.savedResults.root == persisted and rating.savedResults.counts.comparisons == 81)
''')

    def test_retained_advice_finishes_a_save_interrupted_by_another_item(self):
        setup = SETUP.replace('local ui = H.load', 'GetBuildInfo=function() return "Forever", "71139" end\nlocal ui = H.load')
        self.lua_run(r'''
worn=7719
H.usePaladinReferenceTalents('Retribution')
addon:RefreshTooltipPlayerContext()
C_Container={
 GetContainerNumSlots=function(bag) return bag==0 and 1 or 0 end,
 GetContainerItemInfo=function(bag,slot)
  if bag==0 and slot==1 then return {itemID=9479,hyperlink='item:9479'} end
 end,
 GetContainerItemID=function(bag,slot) if bag==0 and slot==1 then return 9479 end end,
 GetContainerItemLink=function(bag,slot) if bag==0 and slot==1 then return 'item:9479' end end
}
local highlights=addon.AcquisitionHighlights
local save=rating.SaveAdvice
local disrupted, originalWarm, formats = nil, nil, {}
addon.PrepareAdviceTooltip=function(_,entry)
 formats[entry.sourceId]=(formats[entry.sourceId] or 0)+1
 return {normal={lines={},signature='prepared '..entry.itemId}}
end
function rating:SaveAdvice(owned,scope,key,data,inputs,current,checkpoint)
 if scope and not disrupted and not inputs.changed then
  disrupted={scope=scope,key=key,tooltip=data.tooltip}
  originalWarm=highlights.warm
  C_Timer.After(0,function()
   addon.ForeverScoring:Invalidate()
   highlights:InvalidateStorage(999990,true)
  end)
  self.work.notBeforeFrame=GetTime()
  coroutine.yield()
 end
 return save(self,owned,scope,key,data,inputs,current,checkpoint)
end
addon:InitUIEvents();ui:PrepareRememberedWorkspace();H.settle()
assert(disrupted,'did not reach the advice encoder')
local latest=assert(highlights.warm)
assert(latest~=originalWarm,'The old advice job remained current')
local saved=assert(rating:ReadAdvice(latest.owned,disrupted.scope,disrupted.key,function() return true end),
 'Completed advice disappeared when an unrelated item update interrupted its write')
assert(saved.tooltip.normal.signature==disrupted.tooltip.normal.signature)
for source,entry in pairs(latest.entries) do
 if rating:SavedInputKey(entry.kind,entry.sourceId,entry.link,entry.guid)==disrupted.key then
  assert(formats[source]==1,'Retained advice was formatted again')
  return
 end
end
error('The retained advice did not settle')
''', setup)

    def test_compact_endgame_page_preserves_exact_values_and_rejects_damage(self):
        self.lua_run(r'''
local owned, key = ui:GetOwnedSnapshot(), 'compact-endgame'
local inputs = {progression=ui:GetProgressionCacheKey(), quests={}, recipes={}, standings={}, native={}, observed={}}
local shared = {delta=0.12345678901234567, [false]=true, upper=math.huge}
shared.self = shared
local name = '\001item;"\n'
local placement = {tier={label='Great', quality=3, ceiling=math.huge}, score=-math.huge}
local pick = {id=1, source='fixture', guide_rank='BiS', guide_rank_tone='bis'}
local value = {workspaceKey='endgame/By Slot',
 rows={{item_id=10, name=name, stat_rank=placement, published_pick=pick, shared=shared}}, actions={shared}}
rating:SavePreparedPage(owned,key,value,inputs,function() return true end)
local record = assert(addon:GetCharacterDB().guideComparisons.views[key])
local restored = assert(rating:GetSavedPreparedPage(owned,key))
local presentation = assert(rating:GetSavedPhasePresentation(restored.rows[1]))
assert(presentation.name==name and presentation.savedPhasePaint.source and rawget(restored.rows[1], 'shared')==nil)
assert(presentation.stat_rank.tier.label=='Great' and presentation.stat_rank.tier.ceiling==nil and presentation.stat_rank.score==nil)
local label,r,g,b=addon.Widgets:PublishedGuideRank(presentation.published_pick)
local expected,red,green,blue=addon.Widgets:PublishedGuideRank(pick)
assert(label==expected and r==red and g==green and b==blue,'Saved paint lost the authored Guide rank')
local row = assert(rating:HydrateSavedRow(restored.rows[1]))
assert(row.name==name and row.shared==restored.actions[1] and row.shared.self==row.shared)
assert(row.shared.delta==shared.delta and row.shared.upper==math.huge and row.shared[false]==true)
local root = tonumber(record.root:sub(2))
assert(type(record.strings)=='table' and type(record.nodes[root])=='string')
record.nodes[root] = 'ts0;f'
assert(not rating:GetSavedPreparedPage(owned,key) and not addon:GetCharacterDB().guideComparisons.views[key])
''')

    def test_formatted_advice_and_wishlist_keys_advance_independently(self):
        self.lua_run(r'''
worn = 7719
local owned, player = ui:GetOwnedSnapshot(), addon:GetTooltipPlayerContext()
local filters = {ownedItems = owned}
local function pageKey(kind) return assert(ui:PreparedViewKey(kind, selection, "LEVELING", level, filters, owned)) end
local currentVersion = rating.adviceFormatVersion
rating.adviceFormatVersion = nil
local priorWishlist, priorRanks = pageKey("wishlist"), pageKey("phase")
rating.adviceFormatVersion = 2
local priorAdvice = assert(rating:AdviceScope(owned, player))
rating.adviceFormatVersion = currentVersion
local currentAdvice = assert(rating:AdviceScope(owned, player))
assert(currentAdvice ~= priorAdvice and pageKey("wishlist") == priorWishlist)
rating.wishlistFormatVersion = rating.wishlistFormatVersion + 1
assert(pageKey("wishlist") ~= priorWishlist)
assert(rating:AdviceScope(owned, player) == currentAdvice)
assert(pageKey("phase") == priorRanks, "A formatting revision invalidated the shortlist")
''')

    def test_wishlist_can_publish_while_its_saved_page_is_encoding(self):
        self.lua_run(r'''
addon:GetCharacterDB().wishlist['9479'] = true
addon:SetSelection('Paladin', 'Retribution', 'LEVELING', 'Wishlist')
local model, owned, key, record, paused
local save, readable = rating.SavePreparedPage, addon.IsReadableValue
function rating:SavePreparedPage(snapshot, pageKey, value, inputs, current, checkpoint)
    if model or value.workspaceKey ~= 'leveling/Wishlist' then
        return save(self, snapshot, pageKey, value, inputs, current, checkpoint)
    end
    model, owned, key = value, snapshot, pageKey
    assert(not model.contextKey and not model.viewKey, 'Wishlist already published')
    local thread, job = coroutine.running(), self.work
    local reachedOwned
    function addon.IsReadableValue(field)
        if coroutine.running() == thread and field == snapshot then reachedOwned = true end
        return readable(field)
    end
    record = save(self, snapshot, pageKey, value, inputs, current, function()
        if reachedOwned and not paused then
            paused = true
            while not model.contextKey do
                job.notBeforeFrame = GetTime()
                coroutine.yield()
            end
        end
        checkpoint()
    end)
    addon.IsReadableValue = readable
    return record
end
local function advanceUntil(predicate, message)
    for _ = 1, 600 do
        if predicate() then return end
        H.now = H.now + 1/60
        H.tick()
    end
    error(message)
end
addon:InitUIEvents()
ui:PrepareRememberedWorkspace()
assert(not ui.workspaceTargets or not ui.workspaceTargets['leveling/Wishlist'])
-- Explicitly start an interleaved save to exercise the same writer race.
ui.workspacePlan = {{'Wishlist','leveling'}}
advanceUntil(function() return paused end, 'The hidden Wishlist save did not pause during encoding')
assert(not model.contextKey, 'The hidden Wishlist published before opening')
ui:Open()
advanceUntil(function() return record end, 'The interleaved save did not finish')
assert(model.contextKey and model.viewKey == 'wishlist', 'The Wishlist did not publish before the save resumed')
local restored = assert(rating:GetSavedPreparedPage(owned, key, nil, nil, 'wishlist'),
    'The interleaved save lost its Wishlist entries')
assert(type(restored.entries) == 'table', 'The interleaved save lost its Wishlist entries')
assert(restored.rowCount == 1 and restored.entries[1].data.item_id == 9479)

local function republish()
    ui:Invalidate('query', 'Wishlist fixture reload')
    ui:Refresh()
    H.settle()
    local request = assert(ui.currentWorkspaceTarget.request)
    assert(request.state == 'ready' and request.result.entries[1].data.item_id == 9479,
        'Wishlist recovery failed to prepare the saved item')
    for _, frame in ipairs(ui.activeRenderFrames) do
        if frame:IsVisible() and frame.boundData and frame.boundData.item_id == 9479 then return request end
    end
    error('The prepared Wishlist row did not appear')
end
assert(republish().validatedRestore, 'A complete saved Wishlist was rebuilt')
local records = addon:GetCharacterDB().guideComparisons.views
local damaged = assert(records[key])
damaged.nodes[tonumber(damaged.root:sub(2))][2].entries = nil
assert(not republish().validatedRestore, 'A saved Wishlist without entries was treated as complete')
assert(records[key] and records[key] ~= damaged, 'The unreadable saved page was not replaced')
''')

    def test_fresh_process_restores_each_remembered_view(self):
        build = ADDON_DIR / "build"
        build.mkdir(exist_ok=True)
        with TemporaryDirectory(dir=build) as directory:
            def replay(view, source, target, variant="default", mode="seed", fps=60, delay_search=False, control="-"):
                result = subprocess.run(
                    [self.lua, "tests/replay_forever_preparation.lua", str(fps), view,
                     str(source), str(target), "-", "300", "71139", "-", variant, mode, "-", "-", control],
                    cwd=ADDON_DIR, capture_output=True, encoding="utf-8", timeout=150,
                    env={**os.environ, "BBL_REMEMBER_SCROLL": "1", "BBL_SAVED_VIEWPORT_REPORT_ONLY": "1",
                         "BBL_DELAY_EXACT_SEARCH": "1" if delay_search else "0"},
                )
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                return result.stdout

            cache = directory + "/saved.lua"
            for view, variant in (("Gear Guide", "default"), ("Equipped", "default"), ("Upgrades", "default"),
                                  ("By Slot", "default"), ("Wishlist", "default"), ("Gear Guide", "large"),
                                  ("Gear Guide", "search"), ("Gear Guide", "activity"), ("Gear Guide", "reference"),
                                  ("Wishlist", "empty")):
                with self.subTest(view=view, variant=variant):
                    replay(view, "-", cache, variant)
                    for mode in ("reload", "relog") if variant == "default" else ("relog",):
                        with self.subTest(mode=mode):
                            output = replay(view, cache, "-", variant, mode)
                            self.assertIn("candidate_scans=0 score_calls=0", output)
                            if view == "By Slot" and variant == "default":
                                self.assertRegex(output, r"cached_viewport_target_met=(true|false)")
                                if "cached_viewport_target_met=false" in output:
                                    timings = [line for line in output.splitlines() if "validated_cached_viewport_ms="
                                               in line or line.startswith("active_addon_p95_ms=")]
                                    raise TimingThresholdMiss("Cached BiS List missed the 100 ms viewport target. " + " ".join(timings))
                    if view == "Gear Guide" and variant == "search":
                        delayed = replay(view, cache, "-", variant, "relog", delay_search=True)
                        self.assertIn("delayed_exact_search=true", delayed)
                        self.assertIn("candidate_scans=0 score_calls=0", delayed)
                        held = replay(view, cache, "-", variant, "relog", control="guide-before-exact")
                        self.assertIn("held_lazy_exact=true", held)
                        self.assertIn("candidate_scans=0 score_calls=0 view_hits=2", held)
                    if view == "Gear Guide" and variant == "default":
                        replay(view, cache, "-", variant, "reload", fps=20)
                        for change in ("gear", "bank", "native", "character", "damaged"):
                            replay(view, cache, "-", variant, change)

    def test_saved_guide_validates_after_initial_owned_facts(self):
        runtime = os.getenv("BBL_FOREVER_RUNTIME_ROOT", "-")
        with TemporaryDirectory() as directory:
            save = str(Path(directory) / "guide.lua")
            for mode, source, output, control in (("seed", "-", save, "-"),
                                                  ("reload", save, "-", "guide-restore-inventory")):
                with self.subTest(mode=mode):
                    result = subprocess.run(
                        [self.lua, "tests/replay_forever_preparation.lua", "60", "Gear Guide", source,
                         output, "-", "300", "71139", "-", "default", mode, runtime, "-", control],
                        cwd=ADDON_DIR, capture_output=True, encoding="utf-8", timeout=150,
                    )
                    self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("guide-inventory-before-validation\ttrue\tquery-current\ttrue", result.stdout)
            self.assertIn("candidate_scans=0 score_calls=0", result.stdout)

    def test_endgame_views_publish_populated_content_and_recover_when_hidden(self):
        self.lua_run(CHECK_AVAILABLE + r'''
level=60
addon:RefreshTooltipPlayerContext()
addon:SetContentMode('endgame');addon:SetSelection('Paladin','Retribution','PR','By Slot')
addon:GetCharacterDB().wishlist['9479']=true
addon:InitUIEvents();ui:Open();H.settle()
for _,tab in ipairs({'Planner','By Slot','Wishlist'}) do
 ui:SetTab(tab);H.settle()
 assert(ui:GetSelection().tab==(tab=='Planner' and 'By Slot' or tab),tab..' was not selected')
 local function checkModel()
  local model = assert(ui.renderModel,tab..' has no model')
  if tab=='Planner' then
   assert(ui:GetViewState().availableNow and ui:GetWorkspaceLabel()=='BiS List')
   assert(model.rowCount>0)
   checkAvailable(ui)
  else assert(model.rowCount>0,tab..' has no populated model') end
  assert(#ui.activeRenderFrames>0,tab..' has no rendered rows')
 end
 checkModel()
 ui:Close();worn=worn==7719 and 9479 or 7719
 H.fireEvent('PLAYER_EQUIPMENT_CHANGED',1);H.settle()
 ui:Open();H.settle()
 assert(ui.currentOwned.equippedSlots.Head.item_id==worn,tab)
 checkModel()
 assert(not rating.workScheduled and not ui.ownershipCheck,tab..' did not settle')
end
''')

    def test_endgame_item_result_keeps_the_clock_and_completed_slots(self):
        self.lua_run(r'''
level=60
addon.DetectPlayerSpec=function() return 'Protection' end
H.usePaladinReferenceTalents('Protection')
addon:RefreshTooltipPlayerContext()
addon:SetContentMode('endgame');addon:SetSelection('Paladin','Protection','PR','By Slot')
addon:InitUIEvents();ui:Open()
local request
for frame=1,600 do
 H.now=H.now+1/60;H.tick()
 local target=ui.currentWorkspaceTarget
 request=target and target.request
 if request and request.job and request.partial and #request.partial.rows>0 and request.updateProgress.completed>2 then break end
end
assert(request and request.job and request.partial, 'No endgame slot was published while preparing')
local progress=request.updateProgress
assert(progress.unit=='slots' and progress.completed>2 and progress.completed<progress.total,
 'Endgame footer did not count completed slots')
local first=request.partial.rows[1]
local other
for slot, bucket in pairs(request.buckets) do
 if slot~=first.slot and #bucket.rows>0 then other=slot;break end
end
assert(other, 'The test needs an unrelated completed slot')
local retained=request.buckets[other]
local started,completed=progress.startedAt,progress.completed
ui:PublishItemStatChanges(first.item_id,{[first.stat_identity]=true},'item stats available')
assert(ui.currentWorkspaceTarget.request==request and request.dirtySlots[first.slot],
 'A late item result discarded the active endgame request')
assert(progress.startedAt==started and progress.completed>=completed)
ui:Close()
for frame=1,24000 do
 H.now=H.now+1/60;H.tick()
 if not rating.workScheduled and not request.job then break end
end
assert(request.state=='ready' and request.data and request.buckets[other]==retained,
 'The closed window lost completed work or failed to repair its affected slot')
assert(progress.startedAt==started and progress.completed==progress.total)
assert(not rating.workScheduled and #rating.workQueue==0)
ui:Open();H.settle()
assert(ui.currentWorkspaceTarget.request==request and not ui.statusBar:GetScript('OnUpdate'),
 'The settled endgame footer kept ticking')
''')

    def test_list_badge_and_tooltip_share_the_held_answer_across_a_bag_move(self):
        self.lua_run(r'''
level=60
addon.DetectPlayerSpec=function() return 'Protection' end
H.usePaladinReferenceTalents('Protection')
addon:RefreshTooltipPlayerContext()
local bagSlot=1
local itemId=250599
C_Container={
 GetContainerNumSlots=function(bag) return bag==0 and 2 or 0 end,
 GetContainerItemInfo=function(bag,slot)
  if bag==0 and slot==bagSlot then return {itemID=itemId,hyperlink='item:'..itemId} end
 end,
 GetContainerItemID=function(bag,slot) if bag==0 and slot==bagSlot then return itemId end end,
 GetContainerItemLink=function(bag,slot) if bag==0 and slot==bagSlot then return 'item:'..itemId end end
}
local item = assert(rating:GetTooltipItem(itemId,'item:'..itemId))
local guide = assert(rating:GetGuideContext('Paladin','Protection','PR',60,'Human','Alliance'))
local function context()
 return assert(rating:GetContext('Paladin','Protection','PR',60,ui:GetOwnedSnapshot()))
end
local first = context()
local row = {item_id=itemId,item_link=item.item_link,stat_rank={item=item.facts},slot=item.facts.slot}
local results = {}
local function work(build)
 local job = rating:QueueWork(1,build,function() return true end)
 job.stepReserveMs=.15
end
work(function()
 results.list=rating:GetGuideTargetVerdict(row,guide,addon:GetTooltipPlayerContext(),first.owned).swap
end)
work(function() results.badge=rating:GetStorageComparison(first,item,'0:1',nil,true) end)
work(function() results.tooltip=rating:CompareTooltipItem(first,item,false,nil,false,{live=true,lookahead=true}) end)
H.settle()
assert(results.list and results.badge and results.tooltip)
assert(results.list.delta==results.badge.delta and results.badge.delta==results.tooltip.delta)
local stats=ui:GetPerformanceStats()
local completed=assert(stats.comparisonSaved)
local misses=0
for key,value in pairs(stats) do if key:match('^comparisonMiss_') then misses=misses+value end end
assert(completed==misses,'Concurrent consumers evaluated the same comparison more than once')
bagSlot=2
ui.currentOwned=nil
local moved=context()
assert(moved.storageCopies['0:2'] and not moved.storageCopies['0:1'])
local recovered=assert(rating:GetStorageComparison(moved,item,'0:2',nil,true))
assert(recovered.delta==results.badge.delta and recovered.status==results.badge.status)
assert(ui:GetPerformanceStats().comparisonSaved==completed and ui:GetPerformanceStats().comparisonRestored>0,
 'Moving the same copy between bag slots discarded its result')
''')

    def test_published_guide_ranks_and_exact_helm_hovers(self):
        for density in ("comfortable", "compact"):
            with self.subTest(density=density):
                arguments = [self.lua, "tests/replay_forever_guide_ranks.lua", density]
                if density == "compact":
                    arguments.append("unscored")
                result = subprocess.run(arguments, cwd=ADDON_DIR, capture_output=True, encoding="utf-8", timeout=120)
                self.assertEqual(result.returncode, 0, result.stderr or result.stdout)

    def test_slot_first_endgame_keeps_reviewed_leaders_in_cold_and_restored_pages(self):
        for level in (58, 60):
            with self.subTest(level=level), TemporaryDirectory() as directory:
                saved = Path(directory) / "selection.lua"
                spec = "Protection" if level == 58 else "Retribution"
                # First authored head and leg picks in the two Wowhead guides.
                head, legs = (250599, 22753) if level == 58 else (12640, 252606)
                verified = f'''
local spec = "{spec}"
level = {level}
addon.DetectPlayerSpec = function() return spec end
addon:SetSelectedLevelingLevel(level, false)
addon:RefreshTooltipPlayerContext()
'''
                model_checks = CHECK_AVAILABLE + f"local reviewed = {{Head = {head}, Legs = {legs}}}\n" + r'''
local function checkSlots(model, leaders, onlySlot)
    local heading, seen = nil, {}
    for _, row in ipairs(model.entries) do
        if row.kind == "section" then
            heading = assert(row.compareSlot, "Expected a slot heading")
            assert(not onlySlot or heading == onlySlot, "Unexpected slot " .. heading)
        elseif row.kind == "row" then
            assert(heading == row.data.slot, row.data.name .. " is outside its slot")
            if leaders and not seen[heading] and leaders[heading] then
                assert(row.data.item_id == leaders[heading] and row.data.slotRank == 1,
                    "Default-purpose pick lost its slot rank in " .. heading)
            end
            if not row.data.published_pick then
                assert(not row.data.guide_bis, "A generated alternative earned a publisher's BiS grade")
            end
            seen[heading] = true
        end
    end
    assert(next(seen), "The slot view rendered no item rows")
    return seen
end
'''
                seeded = self.lua_run(verified + model_checks + r'''
addon:SetContentMode("leveling")
addon:SetSelection("Paladin", spec, "PR", "Gear Guide")
addon:GetCharacterDB().selection.lastTabs.endgame = "Upgrades"
local leaders = {}
local publish = ui.RenderListModel
local cold, complete
function ui:RenderListModel(model)
    if self.publishingGuide and model.endgame and self:GetSelection().tab == "By Slot" and model.rowCount > 0
        and not (cold and complete) then
        local filters = self.currentWorkspaceTarget.filters
        if not next(leaders) then
            for _, group in ipairs(addon:GetPhasePreviewRows("Paladin", spec, "PR", filters, function() end)) do
                leaders[group.slot] = group.items[1].item_id
            end
            assert(leaders.Head == reviewed.Head and leaders.Legs == reviewed.Legs, "Reviewed shortlist order changed")
        end
        checkSlots(model, leaders)
        if model.complete then
            assert(cold, "Completed cold page was published before its slot preview")
            complete = true
        else
            cold = true
        end
    end
    return publish(self, model)
end
ui:SetContentMode("endgame")
assert(addon:GetSelection().tab == "By Slot", "Endgame did not open By Slot")
ui:Open(); H.settle()
assert(cold and complete, "Cold entry must publish a slot preview and a complete page")
assert(checkSlots(ui.renderModel, leaders).Legs)
local function checkGrouping(expected)
    local groups, rows = 0, 0
    for _, entry in ipairs(ui.renderModel.entries) do
        if entry.kind == "section" then
            assert(not entry.compareSlot, "A display grouping kept the slot headings")
            groups = groups + 1
        elseif entry.kind == "row" then rows = rows + 1 end
    end
    assert(rows > 0 and (expected == "activity" and groups > 0 or expected == "none" and groups <= 1))
end
ui:SelectGrouping("none"); H.settle()
checkGrouping("none")
ui:SelectGrouping("activity"); H.settle()
checkGrouping("activity")
ui:SelectGrouping("slot"); H.settle()
ui:SetFilter("slots", {Legs=true}); H.settle()
assert(checkSlots(ui.renderModel, leaders, "Legs").Legs)
ui:SetTab("Upgrades"); H.settle()
assert(ui:GetSelection().tab == "By Slot" and ui:GetViewState().availableNow and ui.renderModel.complete)
if level == 60 then
    checkAvailable(ui,"Legs")
else
    assert(ui.renderModel.resultText == "Availability is unavailable for this character.")
    assert(checkSlots(ui.renderModel, leaders, "Legs").Legs)
end
assert(next(addon:GetCharacterDB().guideComparisons.views), "The completed views were not saved")
addon:GetCharacterDB().viewState.bisList.groupBy = "invalid save"
''' + SERIALIZE.replace("addon:GetCharacterDB().guideComparisons", "BigBiSListCharDB"))
                saved.write_text("return " + seeded, encoding="utf-8")
                # Configure the persisted character before Config initializes it in a fresh Lua process.
                restored_setup = SETUP.split("local selection = ui:GetSelection()", 1)[0]
                restored_setup = restored_setup.replace("local level, worn = 49", f"local level, worn = {level}")
                restored_setup = restored_setup.replace('return "Retribution" end', f'return "{spec}" end')
                restored_setup = restored_setup.replace('local ui = H.load("forever", true)',
                    f'BigBiSListCharDB = dofile({json.dumps(saved.as_posix())})\nlocal ui = H.load("forever", true)')
                self.lua_run(model_checks + r'''
assert(addon:GetContentMode() == "endgame" and addon:GetSelection().tab == "By Slot" and ui:GetViewState().availableNow)
assert(ui:GetViewState("By Slot").groupBy == "slot", "Invalid saved grouping was retained")
local cacheHits = {}
local restore = rating.GetSavedPreparedPage
function rating:GetSavedPreparedPage(...)
    local page, inputs = restore(self, ...)
    if page and page.workspaceKey then cacheHits[page.workspaceKey] = true end
    return page, inputs
end
ui:PrepareRememberedWorkspace(); H.settle()
assert(not next(ui.workspaceTargets or {}) and not next(cacheHits), "Unopened pages were restored")
ui:Open(); H.settle()
assert(not ui.workspaceTargets["endgame/Upgrades"] and ui.workspaceTargets["endgame/By Slot"].request.state == "ready")
assert(not ui.workspaceTargets["leveling/Gear Guide"])
assert(cacheHits["endgame/By Slot"], "Opening rebuilt the saved By Slot page")
assert(ui:GetSelection().tab == "By Slot" and ui.renderModel.complete)
ui:SetTab("By Slot"); H.settle()
assert(checkSlots(ui.renderModel, reviewed, "Legs").Legs)
ui:SetContentMode("leveling"); H.settle()
addon:GetSelection().lastTabs.endgame = "Upgrades"
ui:SetContentMode("endgame"); H.settle()
assert(ui:GetSelection().tab == "By Slot" and checkSlots(ui.renderModel, nil, "Legs").Legs)
''', setup=restored_setup)

    def test_all_views_finish_after_rapid_navigation_and_hidden_updates(self):
        self.lua_run(r'''
addon:InitUIEvents();ui:Open();H.settle()
for _,tab in ipairs({'Equipped','Gear Guide','Planner','By Slot','Wishlist'}) do
 local endgame=tab=='Planner' or tab=='By Slot'
 level=endgame and 60 or 49;addon:RefreshTooltipPlayerContext()
 ui:SetContentMode(endgame and 'endgame' or 'leveling')
 ui:SetTab(tab);H.now=H.now+1/60;H.tick()
 assert(ui:GetSelection().tab==(tab=='Planner' and 'By Slot' or tab),tab..' was not selected')
 ui:Close();worn=worn==7719 and 9479 or 7719
 H.fireEvent('PLAYER_EQUIPMENT_CHANGED',1);H.settle()
 assert(not ui.frame:IsShown())
 ui:Open();H.settle()
 assert(ui.frame:IsShown() and ui.currentOwned.equippedSlots.Head.item_id==worn,tab)
 if tab=='Equipped' then
  local request=assert(ui.gearPreparation.preparations.gear)
  assert(request.ready and request.rows[1].gearAdvice.today~='...',tab)
 else
  assert(ui.renderModel or ui.emptyLabel:IsVisible(),tab..' has no content')
 end
 assert(not rating.workScheduled and not ui.ownershipCheck,tab..' did not settle')
end
''')


if __name__ == "__main__":
    unittest.main()
