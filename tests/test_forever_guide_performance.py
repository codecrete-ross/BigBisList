"""Full-catalog acceptance for the packed Forever Gear Guide."""

import os
import subprocess
import unittest

from tests.test_addon_runtime_lua import find_lua51
from tools.project import ADDON_DIR


SETUP = r'''
local H = dofile("tests/lua_ui_harness.lua")
local level, worn = 49, 10090
local gothic = "item:10090::::::::50:1486::1:1:12723:1:28:5253:::::"
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return level end
GetInventoryItemID = function(_, slot) if slot == 1 then return worn end end
GetInventoryItemLink = function(_, slot) if slot == 1 then return worn == 10090 and gothic or "item:" .. worn end end
local ui = H.load("forever", true)
local addon, rating = BigBiSList, BigBiSList.ForeverGearRating
addon.DetectPlayerSpec = function() return "Retribution" end
addon:RefreshTooltipPlayerContext()
local selection = ui:GetSelection()
selection.class, selection.spec, selection.mode, selection.phase, selection.tab =
    "Paladin", "Retribution", "leveling", "LEVELING", "Gear Guide"
addon:SetSelectedLevelingLevel(49, true)
-- Exercise the comparison service explicitly, apart from reading the passive Guide.
local function compareGuideRow(row)
    local query = assert(ui.renderModel.targetQuery)
    local guide = query.context.packagedFrom or query.context
    return rating:GetGuideTargetVerdict(row, guide, addon:GetTooltipPlayerContext(), ui:GetOwnedSnapshot())
end
local function applyListUpdate()
    if ui.updateGuideButton and ui.updateGuideButton:IsVisible() then ui.updateGuideButton:Click(); H.settle() end
end
'''


class ForeverGuidePerformanceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.lua = find_lua51()
        if not cls.lua:
            raise unittest.SkipTest("Lua 5.1 is unavailable")

    def lua_run(self, code: str, setup=SETUP, *, guide_pack_fault=None):
        env = {**os.environ, "BBL_REPLAY_GUIDE_PACK_FAULT": guide_pack_fault} if guide_pack_fault else None
        result = subprocess.run([self.lua, "-"], cwd=ADDON_DIR, timeout=120, encoding="utf-8", env=env,
                                capture_output=True, input=setup + code + "\nassert(#H.errors == 0, table.concat(H.errors, '\\n'))")
        self.assertEqual(result.returncode, 0, result.stderr or result.stdout)

    def test_background_work_waits_for_a_new_frame_after_spending_its_budget(self):
        self.lua_run(r'''
local ran = false
debugprofilestop = function() return 10 end
local stats = ui:GetPerformanceStats()
stats.timingFrame, stats.frameTime = H.now, 2
rating:QueueWork(1, function() ran = true end, function() return true end)
H.tick(); H.tick()
assert(not ran, "A second callback reused the exhausted frame budget")
H.now = H.now + 1/60; H.tick()
assert(ran, "Background work did not resume on the next frame")
''')

    def test_guide_paint_waits_without_polling_the_same_frame(self):
        self.lua_run(r'''
ui:Open(); H.settle()
local calls, after = 0, C_Timer.After
C_Timer.After = function(delay, callback)
    after(delay, function() calls = calls + 1; callback() end)
end
local stats = ui:GetPerformanceStats()
stats.timingFrame, stats.frameTime = H.now, 2
ui:QueueGuidePage(ui.renderModel, true)
assert(ui.guideStage)
for i = 1, 100 do H.tick() end
assert(calls <= 1, 'Painting polled the exhausted frame '..calls..' times')
H.settle()
assert(not ui.guideStage and ui.guideDisplay)
''')

    def test_restored_viewport_defers_an_exhausted_paint_to_the_next_frame(self):
        self.lua_run(r'''
ui:Open(); H.settle()
ui:ReleaseRenderFrames()
ui.guideDisplay = nil
local model = ui:NewListRenderModel()
model.packed, model.endgame, model.complete, model.endgameDisplay = true, true, true, {}
model.columnMode, model.cachedOnly, model.validatedSearchRestore = "phase", true, true
for index = 1, 20 do
    ui:AddListRenderEntry(model, {kind = "note", text = "Saved row " .. index, height = 28})
end
local clock, frames = 0, {}
debugprofilestop = function() return clock end
local oldBind, oldPaint = ui.BindListEntry, ui.PaintGuideSlice
function ui:BindListEntry(...)
    clock = clock + .57
    return oldBind(self, ...)
end
function ui:PaintGuideSlice()
    frames[H.now] = (frames[H.now] or 0) + 1
    assert(frames[H.now] == 1, "The saved viewport retried an exhausted paint in the same frame")
    return oldPaint(self)
end
rating:QueueWork(0, function() ui:QueueGuidePage(model, true) end, function() return true end)
H.now = H.now + 1 / 60
H.tick()
assert(#H.errors == 0, table.concat(H.errors, "/"))
local staged = assert(ui.guideStage, "The staged viewport disappeared before its rescheduled paint")
assert(staged.index > 1 and staged.index < #staged.entries, "The control did not exhaust a partially drawn viewport")
assert(ui.packedPaintPending.notBeforeFrame == H.now, "The pending paint reused this frame")
H.settle()
assert(ui.guideDisplay.model == model and not ui.guideStage and not rating.workScheduled)
''')

    def test_guide_replacement_reserves_time_for_publication(self):
        self.lua_run(r'''
ui:Open(); H.settle()
local function page(text)
    local model = ui:NewListRenderModel()
    model.packed, model.endgame, model.complete, model.endgameDisplay = true, true, true, {}
    model.columnMode = "phase"
    ui:AddListRenderEntry(model, {kind = "note", text = text, height = 28})
    return model
end
local first, replacement = page("Existing viewport"), page("Replacement row")
ui:QueueGuidePage(first, true); H.settle()
assert(ui.guideDisplay.model == first)
local clock, publications = 0, 0
debugprofilestop = function() return clock end
local bind, publish = ui.BindListEntry, ui.PublishGuidePage
function ui:BindListEntry(...)
    clock = clock + .36
    return bind(self, ...)
end
function ui:PublishGuidePage(...)
    clock = clock + .45
    publications = publications + 1
    return publish(self, ...)
end
local stats = ui:GetPerformanceStats()
stats.timingFrame, stats.frameTime = H.now, 1.20
ui:QueueGuidePage(replacement, true)
assert(publications == 0 and ui.guideDisplay.model == first, "A replacement committed without room in the current frame")
assert(ui.guideStage and ui.guideStage.index > #ui.guideStage.entries, "The replacement rows should already be prepared")
assert(ui.packedPaintPending.notBeforeFrame == H.now)
H.settle()
assert(ui.guideDisplay.model == replacement and publications == 1, "The prepared replacement did not commit on a new frame")
local combatPage = page("Combat viewport")
InCombatLockdown = function() return true end
clock = 0
function ui:BindListEntry(...)
    clock = clock + .06
    return bind(self, ...)
end
function ui:PublishGuidePage(...)
    clock = clock + .18
    publications = publications + 1
    return publish(self, ...)
end
stats.timingFrame, stats.frameTime = H.now, .40
ui:QueueGuidePage(combatPage, true)
assert(ui.guideDisplay.model == replacement and publications == 1)
H.settle()
assert(ui.guideDisplay.model == combatPage and publications == 2, "The ordinary combat cap prevented a prepared view from settling")
''')

    def test_saved_viewport_text_measurements_preserve_exact_cell_layout(self):
        self.lua_run(r'''
local widgets = addon.Widgets
local cache = {}
for _, sample in ipairs({
    {"lineHeight", 86, 1, 13, 12},
    {"Narrow label with accents é", 48, 1, 13, 12},
    {"|cff33ff00Two lines|r\nwith uncommon wrapping", 94, 2, 13, 12},
    {"Narrow label with accents é", 91, 2, 13, 12},
    {"Narrow label with accents é", 48, 1, 13, 15},
    {"", 48, 1, 13, 12},
}) do
    local text, width, lines, lineHeight, size = unpack(sample)
    local uncached = widgets:CreateWrappedLabel(UIParent, "")
    local first = widgets:CreateWrappedLabel(UIParent, "")
    local restored = widgets:CreateWrappedLabel(UIParent, "")
    for _, label in ipairs({uncached, first, restored}) do label:SetFont("fixture", size, "OUTLINE") end
    local expected, truncated = widgets:SetCellText(uncached, text, lines, lineHeight, width)
    if lines == 1 then
        function first:GetWidth() error("A staged single-line label measured its own fixed width again") end
    end
    local painted, clippedFirst = widgets:SetCellText(first, text, lines, lineHeight, width, cache)
    assert(painted == expected and clippedFirst == truncated and first:GetText() == uncached:GetText())
    local measurements, original = 0, restored.GetStringHeight
    function restored:GetStringHeight()
        measurements = measurements + 1
        return original(self)
    end
    local shown, clipped = widgets:SetCellText(restored, text, lines, lineHeight, width, cache)
    assert(shown == expected and clipped == truncated and restored:GetText() == uncached:GetText()
        and restored:GetHeight() == uncached:GetHeight() and restored.lineHeight == uncached.lineHeight
        and restored.fullText == uncached.fullText, "Measurement reuse changed a displayed cell")
    assert(measurements == 0, "The viewport measured the same text and dimensions again")
end
''')

    def test_subpixel_native_layout_changes_do_not_restart_staged_rows(self):
        self.lua_run(r'''
ui:Open(); H.settle()
local width, reads = ui:GetTableViewportWidth(ui.contentListLayer), 0
function ui:GetTableViewportWidth()
    reads = reads + 1
    return width + (reads % 2) * 0.00006103515625
end
local stats = ui:GetPerformanceStats()
stats.timingFrame, stats.frameTime = H.now, 2
local before = stats.guidePaintRestarts or 0
ui:QueueGuidePage(ui.renderModel, true)
H.settle()
assert(not ui.guideStage and ui.guideDisplay and #ui.activeRenderFrames > 0)
assert((stats.guidePaintRestarts or 0) == before, 'Subpixel rounding restarted the page')
''')

    def test_login_resolves_inventory_without_unopened_personal_views(self):
        self.lua_run(r'''
local calls, prepare = 0, ui.PrepareGearAdvice
function ui:PrepareGearAdvice(...) calls = calls + 1; return prepare(self, ...) end
assert(ui:PrepareRememberedWorkspace())
assert(calls == 0 and not ui.currentOwned, 'Login did synchronous preparation')
H.settle()
assert(calls == 0 and not next(ui.workspaceTargets or {}) and not ui.frame)
assert(ui.currentOwned and not ui.currentOwned.equippedOnly)
ui:Open(); H.settle()
assert(ui.renderModel.targetQuery.done and #ui.activeRenderFrames > 0)
''')

    def test_cancelled_within_reach_query_restarts_when_the_guide_reopens(self):
        self.lua_run(r'''
ui:CreateMainFrame(true)
local filters = ui:BuildFilterPayload()
local context = rating:GetGuideContext('Paladin', 'Retribution', 'LEVELING', level, filters.race, filters.faction)
ui:RequestPackedReach(context, filters)
local cancelled = assert(ui.packedReach)
H.settle()
assert(not cancelled.job and not cancelled.done)
ui.frame:Show()
ui:RequestPackedReach(context, filters)
local restarted = ui.packedReach
assert(restarted ~= cancelled and restarted.job, 'A cleared handle was mistaken for a completed query')
H.settle()
assert(restarted.done and not restarted.job)
''')

    def test_cold_guide_publishes_finished_slots_before_the_last_comparison(self):
        self.lua_run(r'''
local comparingLaterSlot = false
local compare = rating.GetGuideTargetVerdict
function rating:GetGuideTargetVerdict(row, ...)
    if row.slot ~= 'Head' then
        local checkpoint = self:GetWorkCheckpoint()
        if checkpoint and not comparingLaterSlot then
            comparingLaterSlot = true
            for i = 1, 30 do coroutine.yield() end
        end
    end
    return compare(self, row, ...)
end
ui:Open()
local first
for frame = 1, 600 do
    H.now=H.now+1/60; H.tick()
    if ui.guideDisplay and ui.renderModel.targetQuery and not ui.renderModel.targetQuery.done then first=ui.renderModel; break end
end
assert(first and #ui.activeRenderFrames > 0, 'Cold Guide waited for every slot before publishing')
assert(not ui.openingGuide and ui.frame:IsVisible())
local loading = false
for _, entry in ipairs(first.entries) do
    if entry.text == 'Comparing remaining slots...' then loading = true end
end
assert(loading)
H.settle()
assert(ui.renderModel.targetQuery.done and not ui.openingGuide)
assert(not ui.updateGuideButton:IsVisible(), 'Completing initial slots required a manual update')
''')

    def test_real_open_controls_keep_the_request_through_equipment_invalidation(self):
        setup = SETUP[:SETUP.index('local ui = H.load')]
        for control in ("slash", "minimap"):
            with self.subTest(control=control):
                self.lua_run(f'local control = "{control}"\n' + r'''
level, worn = 55, 6686
GetBuildInfo = function() return "Forever", "71037" end
H.installMinimap()
SlashCmdList, strmatch = {}, string.match
local private = {}
for line in io.lines("BigBiSList_Camelot.toc") do
    local file = line:match("^%s*(.-%.lua)%s*$")
    if file then assert(loadfile((file:gsub("\\", "/"))))("BigBiSList", private) end
end
local addon, elapsed = BigBiSList, 0
local ui = addon.UI
H.usePaladinReferenceTalents("Protection")
addon.DetectPlayerSpec = function() return "Protection" end
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetSelection("Paladin", "Protection", "LEVELING", "Gear Guide")
addon:SetSelectedLevelingLevel(55, false)
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 1020, 790, true
H.fireEvent("PLAYER_LOGIN")
debugprofilestop = function() elapsed = elapsed + 0.02; return elapsed end
local function tick() H.now = H.now + 1/60; H.tick() end
local function open()
    if control == "slash" then
        assert(SLASH_BIGBISLIST1 == "/bigbis" and SLASH_BIGBISLIST2 == "/bbl")
        SlashCmdList.BIGBISLIST("")
    else
        assert(addon.minimapButton):Click("LeftButton")
    end
end
local publish = ui.PublishGuidePage
local snapshots = {}
function ui:PublishGuidePage(page)
    if page.model.targetQuery and not page.scrollOnly then
        snapshots[#snapshots + 1] = page.model.targetQuery.owned.equippedSlots.Head.item_id
    end
    return publish(self, page)
end
open()
tick()
local request = assert(ui.openingGuide)
assert(ui.frame:IsShown(), "The loading shell must open promptly")
worn = 9479
H.fireEvent("PLAYER_EQUIPMENT_CHANGED", 1)
ui:Open()
assert(ui.openingGuide == request, "A repeated open canceled the request")
-- Two independent tank purposes add scoring work within the same per-frame
-- budget. This synthetic clock checks progress; the timing replay uses os.clock.
for _ = 1, 600 do
    tick()
    if ui.guideDisplay and not ui.openingGuide and ui.renderModel.targetQuery.done then break end
end
H.settle()
assert(ui.frame:IsShown() and not ui.openingGuide and ui.renderModel.targetQuery.done)
assert(#snapshots > 0 and #snapshots <= #addon.slotOrder + 1, "Repeated initial Guide publication")
for _, snapshot in ipairs(snapshots) do assert(snapshot == worn, "Published obsolete gear") end
local publications = #snapshots
for _, row in ipairs(ui.activeRenderFrames) do
    if row.boundData and row.iconButton and row.iconButton:IsVisible() then
        row.iconButton:Click()
        assert(ui.selectedItemData.item_id == row.boundData.item_id)
        local selected = ui.selectedItemData
        H.fireEvent("PLAYER_EQUIPMENT_CHANGED", 1)
        H.fireEvent("BAG_UPDATE_DELAYED")
        for _ = 1, 15 do tick() end
        assert(#snapshots == publications and ui.selectedItemData == selected, "Duplicate events repainted the page")
        break
    end
end
assert(ui.selectedItemData, "The completed page had no item click target")
''', setup)

    def test_guide_open_timeout_error_retry_and_close(self):
        for failure in ("delay", "error", "closed"):
            with self.subTest(failure=failure):
                self.lua_run(f'local failure = "{failure}"\n' + r'''
local render = ui.RenderPackedGuide
function ui:RenderPackedGuide(...)
    if failure == "error" then error("first render failure") end
end
local function tick() H.now = H.now + 1/60; H.tick() end
if failure == "error" then
    assert(ui:PrepareRememberedWorkspace())
    ui.workspacePlan = {{"Gear Guide", "leveling"}}
    H.settle()
    assert(not ui.workspacePreparation)
    assert(#H.errors == 1 and H.errors[1]:find("first render failure", 1, true))
    table.remove(H.errors)
end
ui:Open()
assert(ui.openingGuide and ui.frame:IsShown())
tick()
if failure == "closed" then
    ui:Close()
    for _ = 1, 10 do tick() end
    assert(not ui.frame:IsShown() and not ui.openingGuide and not ui.guideStage)
    ui:Open()
end
for _ = 1, 60 do tick(); if ui.guideOpenNotice then break end end
local notice = assert(ui.guideOpenNotice)
assert(notice:IsVisible() and ui.frame:IsShown())
assert(notice.retry:IsVisible() == (failure == "error"), "Normal loading must not offer a retry")
assert(notice.retry.label:GetText() == "Retry Gear Guide")
assert(ui.settingsButton:IsVisible())
if failure == "error" then
    assert(notice.label:GetText() == "Couldn't open Gear Guide.")
    assert(#H.errors == 1 and H.errors[1]:find("first render failure", 1, true))
    table.remove(H.errors)
end
ui.RenderPackedGuide = render
if failure == "error" then notice.retry:Click() else ui:ScheduleRefresh(nil, "delayed data ready") end
for _ = 1, 300 do
    tick()
    if ui.guideDisplay and not ui.openingGuide then break end
end
assert(ui.frame:IsShown() and not ui.openingGuide and not notice:IsVisible())
assert(#ui.activeRenderFrames > 0)
H.settle()
assert(ui.renderModel.targetQuery.done and #ui.activeRenderFrames > 0)
''')

    def test_guide_restarts_when_snapshot_changes_before_publication(self):
        self.lua_run(r'''
local publish, stale, published = ui.PublishGuidePage, nil, 0
function ui:PublishGuidePage(page)
    local query = page.model.targetQuery
    if query and query.done and not stale then
        stale = query.owned
        local latest = {}
        for key, value in pairs(stale) do latest[key] = value end
        self.currentOwned = latest
        assert(self:OwnedLocationsMatch(latest, true), "The replacement snapshot must require no scan")
    end
    local before = self.guideDisplay
    publish(self, page)
    if query and self.guideDisplay ~= before then
        assert(query.owned == self.currentOwned, "Published a stale ownership snapshot")
        published = published + 1
    end
end
ui:Open(); H.settle()
assert(stale and stale ~= ui.currentOwned, "The fixture did not replace a completed query's snapshot")
assert(ui.guideDisplay and ui.renderModel.targetQuery.done and not ui.openingGuide, "The Guide did not recover from a rejected publication")
assert(ui.renderModel.targetQuery.owned == ui.currentOwned and published > 0)
assert(#ui.activeRenderFrames > 0 and not rating.workScheduled)
''')

    def test_remembered_workspace_keeps_snapshot_published_while_its_scan_yields(self):
        self.lua_run(r'''
local scan, pending, published = ui.BuildOwnedItems, nil, nil
function ui:BuildOwnedItems(...)
    local snapshot = scan(self, ...)
    if not pending then
        pending = snapshot
        while not published do coroutine.yield() end
    end
    return snapshot
end
assert(ui:PrepareRememberedWorkspace())
for _ = 1, 120 do
    H.now = H.now + 1/15; H.tick()
    if pending then break end
end
assert(pending and not ui.currentOwned, "The remembered scan must be suspended before publication")
published = ui:GetOwnedSnapshot()
assert(published ~= pending and ui:OwnedLocationsMatch(published, true))
H.settle()
assert(ui.currentOwned == published, "A late remembered scan replaced an already published snapshot")
assert(not ui.workspacePreparation and not rating.workScheduled)
''')

    def test_first_page_survives_client_patches_and_index_loss(self):
        for build, index in ((70959, "shipped"), (71037, "shipped"), (71037, "missing"), (71037, "incompatible"), (71037, "partial")):
            with self.subTest(build=build, index=index):
                loader = f'GetBuildInfo = function() return "Forever", "{build}" end\n'
                if index == "incompatible":
                    loader += r"""local originalCompile = loadfile
local injected = false
loadfile = function(file)
    local chunk, problem = originalCompile(file)
    if not chunk or file:gsub("\\", "/"):match("[^/]+$") ~= "GuideDataForever.lua" then
        return chunk, problem
    end
    return function(...)
        chunk(...)
        assert(BigBiSListData.guide_index.signature)
        BigBiSListData.guide_index.signature = "old data"
        injected = true
    end
end
"""
                loader += 'local ui = H.load("forever", ' + ("false" if index == "missing" else "true") + ')'
                if index == "incompatible":
                    loader += '\nloadfile = originalCompile\nassert(injected, "The incompatible Guide fixture did not reach the package loader")'
                if index in {"incompatible", "missing"}:
                    loader += '\nassert(not BigBiSListData.guide_index, "The Guide fault fixture retained a valid bundle")'
                else:
                    loader += '\nassert(BigBiSListData.guide_index.classes.Paladin, "The Guide fixture has no archived Paladin page")'
                    if index == "partial":
                        loader += '\nBigBiSListData.guide_index.classes.Paladin = nil'
                setup = SETUP.replace('local ui = H.load("forever", true)', loader)
                self.lua_run(r'''
function addon:GetLevelingRows() error("Opened the entire catalog") end
function rating:GetGuidePlacement() error("Rebuilt a full ranking") end
local inventory = ui.BuildOwnedItems
local scans = 0
function ui:BuildOwnedItems(equippedOnly)
    assert(not equippedOnly, "Built a partial inventory")
    scans = scans + 1
    return inventory(self, equippedOnly)
end
local function tick() H.now = H.now + 1/60; H.tick() end
local function visible()
    local count, row = 0
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        if frame:IsVisible() and frame.boundData and frame.boundData.stat_rank then
            count, row = count + 1, row or frame
        end
    end
    return count, row
end
addon:InitUIEvents()
H.usePaladinReferenceTalents("Retribution")
ui:PrepareRememberedWorkspace(); H.settle()
assert(scans == 1 and not ui.frame)
ui:Open()
for i = 1, 3 do tick() end
local count, first = visible()
assert(count >= 3 and ui.renderModel.rowCount >= count, "Cold page lacks actionable rows")
assert(scans == 1 and ui.renderModel.targetQuery.done)
assert(not ui.gearFrame, "Opening the Guide constructed the My Gear paper doll")
assert(ui:GetPerformanceStats().firstViewportMs and ui:GetPerformanceStats().firstViewportMs <= 50.01,
    "The visible page must bind within three 60 Hz frames")
assert(first.boundData.acquisition_display.status == "ready" and ui:GetSourceNextStep(first.boundData))
first.iconButton:Click(); tick()
assert(ui.selectedItemData and ui.selectedItemData.item_id == first.boundData.item_id)
assert(ui.selectedItemData.matched_access_option.source)
ui:SetInspectorVisible(false)
H.settle(); ui:Close(); ui:Open(); tick()
assert(visible() > 0)
local _, reopened = visible()
reopened.iconButton:GetScript("OnEnter")(reopened.iconButton); H.settle()
local help = H.tooltipText(GameTooltip):lower()
assert(help:find("upgrade", 1, true) or help:find("compare", 1, true) or help:find("guide pick", 1, true)
    or help:find("fills your empty", 1, true)
    or reopened.boundData.targetVerdict.kind == "utility" and #GameTooltip.lines >= 2, help)
if reopened.boundData.targetVerdict.reference then
    assert(help:find("guide pick for retribution", 1, true)
        and help:find("saved upgrade advice is unavailable.", 1, true), help)
end
reopened.iconButton:GetScript("OnLeave")(reopened.iconButton)
ui:SetFilter("search", "item:7719"); H.settle()
assert(ui.renderModel.exactSearch and ui.renderModel.rowCount == 1)
ui:SetFilter("search", ""); level = 51
ui:SetLevelingLevel(51); H.settle()
assert(visible() > 0 and ui.renderModel.guideContext.level == 51)
assert((rating.fullPoolRequests or 0) == 0 and (rating.unindexedSummaryRequests or 0) == 0)
''', setup, guide_pack_fault=index if index != "shipped" else None)

    def test_core_route_preparation_finishes_before_showing_click_targets(self):
        setup = SETUP.replace('H.load("forever", true)', 'H.load("forever", false)')
        self.lua_run(r'''
level = 51
addon.DetectPlayerSpec = function() return "Protection" end
addon:SetSelection("Paladin", "Protection", "LEVELING", "Gear Guide")
addon:RefreshTooltipPlayerContext(); addon:SetSelectedLevelingLevel(51, true)
local spent, prepare = 0, addon.GetRowAcquisitionDisplay
debugprofilestop = function() return H.now * 1000 + spent end
function addon:GetRowAcquisitionDisplay(...)
    if ui.openingGuide then spent = spent + 0.7 end
    return prepare(self, ...)
end
ui:PrepareRememberedWorkspace(); H.settle()
assert(not ui.frame)
ui:Open(); H.settle()
assert(ui.renderModel.targetQuery.done)
assert(ui.frame:IsVisible() and ui.guideDisplay and #ui.activeRenderFrames > 0)
assert(not ui.currentOwned.equippedOnly and ui:GetPerformanceStats().firstViewportMs <= 4)
''', setup)

    def test_collapsing_or_closing_the_first_page_finishes_the_inventory_snapshot(self):
        for opening in ("collapsed", "closed"):
            with self.subTest(opening=opening):
                self.lua_run('local opening = "' + opening + '"\n' + r'''
if opening == "collapsed" then
    local groups = {}
    ui:GetViewState().collapsedGroups = groups
    for _, slot in ipairs(addon.slotOrder) do groups["leveling:" .. slot] = true end
    groups["leveling:guide-market"] = true
end
addon:InitUIEvents()
ui:Open()
if opening == "closed" then
    H.now = H.now + 1/60; H.tick(); ui:Close(); H.settle(); ui:Open()
end
H.settle()
assert(ui.currentOwned and not ui.currentOwned.equippedOnly, "Guide never finished checking the bags")
assert(not ui.guideInventoryWaiting and ui.renderModel.targetQuery.done)
ui:SelectGrouping("collapse"); H.settle()
for _, frame in ipairs(ui.activeRenderFrames) do assert(not frame.boundData) end
ui:SelectGrouping("expand"); H.settle()
local gear = false
for _, frame in ipairs(ui.activeRenderFrames) do gear = gear or frame.boundData end
assert(gear, "Expanding the sections did not restore the clickable picks")
''')

    def test_first_open_and_bank_change_keep_the_item_under_the_pointer(self):
        self.lua_run(r'''
level = 51; addon:RefreshTooltipPlayerContext(); addon:SetSelectedLevelingLevel(51, true)
ui:GetFilters("Gear Guide").slots = {Head=true}
addon:InitUIEvents()
ui:PrepareRememberedWorkspace(); H.settle()
assert(not ui.frame)
ui:Open()
local first, picked, visible, bindings
for i=1,900 do
    H.now = H.now + 1/60; H.tick()
    if ui.frame:IsVisible() and not ui.framePreparing and ui.guideDisplay then
        local wanted = 0
        local viewport = ui.contentScroll:GetHeight()
        ui:VisitListEntries(ui.renderModel, 0, viewport, function(entry)
            if entry.top < viewport and entry.bottom > 0 then wanted = wanted + 1 end
        end)
        local visibleFrames = 0
        for _, frame in ipairs(ui.activeRenderFrames) do
            local entry = frame.__bigBisBoundRenderEntry
            if frame:IsVisible() and entry and entry.top < viewport and entry.bottom > 0 then
                visibleFrames = visibleFrames + 1
            end
        end
        assert(visibleFrames == wanted)
        if not first then
            first, visible, bindings = i, ui.guideDisplay, {}
            for index, f in ipairs(ui.activeRenderFrames) do
                bindings[index] = f.bindToken
                if f.boundData and not picked then picked = f end
            end
            assert(picked); picked:SetHovered(true)
        else
            assert(ui.guideDisplay == visible and ui.contentScroll:GetVerticalScroll() == 0)
            for index, f in ipairs(ui.activeRenderFrames) do assert(f.bindToken == bindings[index]) end
        end
    end
end
assert(first and first <= 3)
local key, token = picked.boundData.stat_identity, picked.bindToken
local opportunity = rating.GetOwnedOpportunity
function rating:GetOwnedOpportunity(context, item, ...)
    if item.slot == "Head" then return {slot="Head", delta=-2, replacements={}} end
    return opportunity(self, context, item, ...)
end
local bank = addon:GetCharacterDB().bankCache
bank.scanned, bank.links, bank.locations = true, {"item:9479"}, {"20:1"}
H.fireEvent("BAG_UPDATE_DELAYED"); H.settle()
assert(picked:IsVisible() and picked.hovered and picked.bindToken == token and ui:IsCurrentRenderFrame(picked),
    "An ownership update displaced the hovered reference row")
assert(picked.boundData.stat_identity == key and picked.boundData.targetVerdict.reference
    and not picked.boundData.targetVerdict.swap)
picked.iconButton:Click()
assert(ui.selectedItemData.stat_identity == key and ui:GetSourceNextStep(ui.selectedItemData))
applyListUpdate()
assert(not ui.updateGuideButton:IsShown() and ui.renderModel.targetQuery.done and ui.renderModel.rowCount > 0)
local head = ui.renderModel.guideSlots.Head
local embrace = assert(head.rows[head.positions["9479"]])
local held = compareGuideRow(embrace).swap
assert(held.status == "best_owned" and held.ownership == "bank")
assert(math.abs(held.ownedAlternative.delta - 17.06219) < .001)
''')

    def test_supported_client_uses_verified_gothic_roll_and_banked_upgrade(self):
        setup = SETUP.replace('local ui = H.load', 'GetBuildInfo = function() return "Forever", "71037" end\nlocal ui = H.load')
        self.lua_run(r'''
level = 51
local traits = BigBiSListData.character_scoring.traits
local nodes, definitions = {}, {}
for entry, trait in pairs(traits) do
    nodes[trait.node_id], definitions[trait.definition_id] = tonumber(entry), trait.spell_id
end
C_ClassTalents = {GetActiveConfigID = function() return 1 end}
C_Traits = {
    GetConfigInfo = function() return {treeIDs = {1100}} end,
    GetNodeInfo = function(_, node) return {entryIDs = {assert(nodes[node])}} end,
    GetDefinitionInfo = function(id) return {spellID = definitions[id]} end,
}
local info, instant = GetItemInfo, GetItemInfoInstant
local function gothicLink(value) return type(value) == "string" and value:find("item:10090:", 1, true) end
GetItemInfo = function(value)
    if gothicLink(value) then return "Gothic Plate Helmet of the Gorilla", gothic, 2, 47, 41, "Armor", "Plate", 1, "INVTYPE_HEAD", 1 end
    return info(value)
end
GetItemInfoInstant = function(value)
    if gothicLink(value) then return 10090, "Armor", "Plate", "INVTYPE_HEAD", 1, 4, 4 end
    return instant(value)
end
C_Item = {GetItemInfo = GetItemInfo, GetItemInfoInstant = GetItemInfoInstant, GetItemStats = function(link)
    if gothicLink(link) then return {RESISTANCE0_NAME=362, ITEM_MOD_STRENGTH_SHORT=13, ITEM_MOD_INTELLECT_SHORT=13} end
end}
C_TooltipInfo = {GetHyperlink = function(link)
    if gothicLink(link) then return {lines={{leftText="362 Armor"}}} end
end}
addon:RefreshTooltipPlayerContext()
addon:SetSelectedLevelingLevel(51, true)
ui:GetFilters("Gear Guide").slots = {Head=true}
addon:InitUIEvents(); ui:Open(); H.settle()
local function bucket() return ui.renderModel.guideSlots.Head end
local exact = rating:NormalizeLink(10090, gothic)
local seen = assert(rating:GetPublishedFacts(exact))
assert(seen.stats.strength == 13 and ui.renderModel.guideContext.catalog.rollBuildMatches)
local embrace = assert(bucket().rows[bucket().positions["9479"]], "A packaged helm disappeared")
for _, row in ipairs(bucket().rows) do
    assert(row.targetVerdict.reference and not row.targetVerdict.swap and addon:IsGuideTargetRoute(row.matched_access_option), row.name)
end
local verdict = compareGuideRow(embrace)
assert(verdict.gain and verdict.gain > 0 or verdict.kind == "situational" and verdict.purposeImprovement)
local bank = addon:GetCharacterDB().bankCache
bank.scanned, bank.links, bank.locations = true, {"item:9479"}, {"bank:1"}
local frame = addon.uiEventFrame
frame:GetScript("OnEvent")(frame, "BAG_UPDATE_DELAYED"); H.settle()
applyListUpdate()
local banked = assert(bucket().rows[bucket().positions["9479"]])
assert(ui:GetRowOwnershipState(banked) == "bank" and banked.targetVerdict.reference)
ui:SetFilter("search","item:7719"); H.settle()
local row = assert(bucket().rows[1])
assert(row.targetVerdict.reference and compareGuideRow(row).swap.replacements[1].state == "bank")
C_ClassTalents, C_Traits = nil, nil
-- This UI harness omits Core's talent event handler.
addon.ForeverScoring:Invalidate()
addon:RefreshTooltipPlayerContext()
addon:RefreshUI("query", "talents unavailable"); H.settle()
applyListUpdate()
row = assert(bucket().rows[1])
verdict = compareGuideRow(row)
assert(row.targetVerdict.reference and verdict.swap.buildUnavailable == "talents" and verdict.swap.conditional
    and not verdict.meaningful)
''', setup)

    def test_packed_pre_raid_scope_matches_every_published_item(self):
        self.lua_run(r"""
local bundle = BigBiSListData.guide_index
local scope = assert(bundle.preRaidScope)
local expected, phase = {}, addon:GetAvailabilityPhaseIndex("PR")
assert(scope.items == BigBiSListData.items and scope.phaseIndex == phase)
bundle.preRaidScope = nil
for key in pairs(BigBiSListData.runtime_indexes.items) do
    local id = assert(tonumber(key))
    expected[id] = addon:ComparisonItemInScope(id, "PR", phase)
end
assert(next(expected))
bundle.preRaidScope = scope
local lookup = addon.GetItemData
addon.GetItemData = function() error("The indexed Pre-Raid comparison rebuilt acquisition routes") end
for id, result in pairs(expected) do
    assert(addon:ComparisonItemInScope(id, "PR", phase) == result, id)
end
assert(addon:ComparisonItemInScope(9999999, "PR", phase))
addon.GetItemData = lookup
""")

    def test_retired_home_and_settings_preserve_workspace_and_saved_gear(self):
        self.lua_run(r'''
for _, mode in ipairs({"leveling","endgame"}) do
    local char = addon:GetCharacterDB()
    char.selection.mode, char.selection.tab, char.selectedTab = mode, "Home", "Home"
    char.selection.phase, char.selectedPhase = "PR","PR"
    char.selection.lastTabs = {endgame="Wishlist", leveling="Wishlist"}
    char.foreverModeSelected, char.foreverLevelingMigrated = true,true
    char.defaultsVersion = nil
    char.wishlist["9479"] = {item_id=9479}
    char.bankCache.links = {"item:6829"}
    ui:GetFilters("Gear Guide").search = "Lightforge"
    char = addon:GetCharacterDB()
    assert(char.selection.tab == (mode == "leveling" and "Gear Guide" or "By Slot"))
    assert(ui:GetWorkspaceLabel() == "BiS List")
    assert(char.selection.lastTabs[mode == "leveling" and "endgame" or "leveling"] == "Wishlist")
    assert(char.wishlist["9479"].item_id == 9479 and char.bankCache.links[1] == "item:6829")
    assert(ui:GetFilters("Gear Guide").search == "Lightforge")
    for _,tab in ipairs(ui:GetActiveTabNames()) do assert(tab ~= "Home") end
end
local char = addon:GetCharacterDB()
char.selection.mode, char.selection.phase, char.selection.tab = "endgame", "PR", "Wishlist"
char.selectedPhase, char.selectedTab = "PR", "Wishlist"
char.selection.lastTabs.leveling, char.defaultsVersion = "Home", nil
char = addon:GetCharacterDB()
assert(char.selection.tab == "Wishlist" and char.selection.lastTabs.leveling == "Gear Guide")
ui:Open(); H.settle(); ui:SetTab("Wishlist"); H.settle()
ui:OpenSettings(); H.settle()
assert(ui:GetSelection().tab == "Settings" and addon:GetCharacterDB().selection.tab == "Wishlist")
ui:ReturnFromSettings(); H.settle(); assert(ui:GetSelection().tab == "Wishlist")
''')

    def test_native_chrome_and_nested_comparison_returns(self):
        layouts = ((native, density, width, height)
                   for native in (True, False)
                   for density in ("comfortable", "compact")
                   for width, height in ((900, 500), (1020, 790)))
        for native, density, width, height in layouts:
            with self.subTest(native=native, density=density, width=width):
                self.lua_run(f'''
H.noPortraitTemplate = {str(not native).lower()}
UIParent:SetSize({width},{height})
local window = addon:GetAccountDB().profile.window
window.width,window.height,window.density = {width},{height},"{density}"
''' + r'''
ui:Open(); H.settle()
local frame = ui.frame
if frame.TitleContainer then
    assert(frame.TitleContainer.TitleText:GetText() == addon.displayName)
    assert(frame.CloseButton:GetParent() == frame and frame.TitleContainer:GetScript("OnDragStart"))
    assert(ui.settingsButton:GetTop() <= frame.TitleContainer:GetBottom())
    assert(ui.specDropdown:GetTop() <= frame.PortraitContainer.portrait:GetBottom())
else assert(ui.titleBar:GetScript("OnDragStart")) end
ui:SetFilter("slots",{Head=true}); H.settle()
ui.slotContextFrame.compareButton:Click(); H.settle()
local comp = assert(ui.slotComparison)
assert(ui.comparisonBackButton.label:GetText() == "Back to BiS List")
ui:SetComparisonSort("item"); H.settle()
local cmpScroll = math.min(120,ui.comparisonScroll:GetVerticalScrollRange())
assert(cmpScroll > 0)
ui.comparisonScroll:SetVerticalScroll(cmpScroll); H.settle()
local reference = comp.reference
local row = assert(comp.rows[2])
ui:ShowComparisonDetails(row); H.settle()
local viewport = ui.detailsScroll:GetHeight()
local scroll = math.min(50,ui.detailsScroll:GetVerticalScrollRange())
ui.detailsScroll:SetVerticalScroll(scroll)
ui.settingsButton:Click(); H.settle()
assert(ui.settingsPanel:IsVisible() and not ui.details:IsVisible() and ui.settingsBackButton.label:GetText()=="Back to Details")
assert(addon:GetCharacterDB().selection.lastTabs.leveling=="Gear Guide")
ui.settingsBackButton:Click(); H.settle()
assert(ui.slotComparison==comp and comp.sort=="item" and ui.selectedItemId==row.item_id and ui.details:IsVisible())
assert(ui.detailsScroll:GetHeight()==viewport and ui.detailsScroll:GetVerticalScroll()==scroll, "Settings changed comparison geometry")
ui.detailsBackButton:Click(); H.settle()
assert(not comp.detailsOpen and ui.comparisonFrame:IsVisible() and comp.reference == reference)
assert(ui.comparisonScroll:GetVerticalScroll() == cmpScroll)
ui.comparisonBackButton:Click(); H.settle()
assert(not ui.slotComparison and ui.contentRegion:IsVisible() and ui:GetFocusedBrowseSlot()=="Head")
ui.slotContextFrame.compareButton:Click(); H.settle(); assert(ui.slotComparison)
ui.tabButtons["Gear Guide"]:Click(); H.settle()
assert(not ui.slotComparison and ui.contentRegion:IsVisible() and ui:GetFocusedBrowseSlot()=="Head")
if frame.CloseButton then frame.CloseButton:Click(); assert(not frame:IsShown()) end
''')

    def test_item_details_and_endgame_back_restore_the_selected_row(self):
        self.lua_run(r"""
level = 60
addon:SetContentMode("endgame"); addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
ui:Open(); H.settle()
assert(ui.renderModel and ui.renderModel.endgame and ui.renderModel.complete)
local listOffset = math.min(240, ui.contentScroll:GetVerticalScrollRange())
assert(listOffset > 0)
ui.contentScroll:SetVerticalScroll(listOffset); H.settle()
local frame
for _, row in ipairs(ui.activeRenderFrames) do if row.boundData then frame = row; break end end
assert(frame and frame.iconButton.itemId == frame.boundData.item_id)
local id, scroll = frame.boundData.item_id, ui.contentScroll:GetVerticalScroll()
frame.iconButton:Click(); H.settle()
assert(ui.details:IsVisible() and ui.detailsCompareButton:IsVisible() and ui.selectedItemId == id)
ui.detailsCompareButton:Click(); H.settle()
assert(ui.comparisonBackButton:IsVisible() and ui.comparisonBackButton.label:GetText() == "Back to Details")
ui.comparisonBackButton:Click(); H.settle()
assert(ui.details:IsVisible() and ui.selectedItemId == id and ui.contentScroll:GetVerticalScroll() == scroll)
local compareAction, addMenuButton = nil, UIDropDownMenu_AddButton
UIDropDownMenu_AddButton = function(info) if info.text == "Compare slot" then compareAction = info.func end end
ui.detailsIdentity.menu:Click()
UIDropDownMenu_AddButton = addMenuButton
assert(compareAction)(); H.settle()
assert(ui.comparisonBackButton.label:GetText() == "Back to Details")
ui.comparisonBackButton:Click(); H.settle()
assert(ui.details:IsVisible() and ui.selectedItemId == id and ui.contentScroll:GetVerticalScroll() == scroll)
ui.tabButtons["By Slot"]:Click(); H.settle()
assert(not ui.slotComparison and ui.contentRegion:IsVisible())
ui:SetTab("Upgrades"); H.tick(); ui:SetTab("Wishlist"); H.settle()
assert(ui:GetViewKey() == "wishlist" and not (ui.renderModel and ui.renderModel.endgame))
ui:SetTab("Upgrades"); ui:SetFilter("search", "nosuchforeveritem"); H.settle()
assert(ui.renderModel.columnMode == "phase" and ui.renderModel.rowCount == 0 and not ui.guideStage)
local emptyMessage
for _, entry in ipairs(ui.renderModel.entries) do
    if entry.kind == "note" and (entry.text == "No available upgrades match your filters."
        or entry.text == "No matching equipment.") then emptyMessage = true end
end
assert(emptyMessage and ui.stickyColumnHeader:IsVisible(), "An empty search lost the gear table")
ui:SetTab("Equipped"); H.settle()
assert(ui:GetViewKey() == "myGear")
ui.settingsButton:Click(); H.settle(); ui.settingsBackButton:Click(); H.settle()
assert(ui:GetViewKey() == "myGear" and addon:GetCharacterDB().selection.tab == "Equipped")
""")

    def test_endgame_first_page_keeps_its_hovered_click_target_during_updates(self):
        self.lua_run(r"""
level = 60
addon:SetContentMode("endgame"); addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
addon:RefreshTooltipPlayerContext()
ui:Open()
local pointed
for i = 1, 120 do
    H.now = H.now + 1/60; H.tick()
    if ui.renderModel and ui.renderModel.endgame and not ui.renderModel.complete then
        for _, row in ipairs(ui.activeRenderFrames) do if row.boundData then pointed = row; break end end
        if pointed then pointed:SetHovered(true); break end
    end
end
assert(pointed)
local id, top, token = pointed.iconButton.itemId, pointed:GetTop(), pointed.bindToken
H.settle()
assert(ui.renderModel.complete or ui.updateGuideButton:IsVisible() and ui.pendingGuideModel.complete)
assert(pointed:IsVisible() and pointed.hovered and ui:IsCurrentRenderFrame(pointed))
assert(pointed.iconButton.itemId == id and pointed:GetTop() == top and pointed.bindToken == token)
pointed:SetHovered(false); applyListUpdate()
assert(ui.renderModel.complete and not ui.updateGuideButton:IsShown())
""")

    def test_saved_comparisons_survive_reload_and_change_with_the_bank(self):
        self.lua_run(r'''
level, worn = 51, 7719
local function profile(a)
    a.DetectPlayerSpec = function() return "Retribution" end
    a:RefreshTooltipPlayerContext()
    local bank = a:GetCharacterDB().bankCache
    bank.scanned = true
    bank.links, bank.locations = bank.links or {}, bank.locations or {}
    return bank
end
local function inspect(a)
    local service = a.ForeverGearRating
    local owned = a.UI:GetOwnedSnapshot()
    local context = service:GetContext("Paladin", "Retribution", "LEVELING", level, owned)
    local item = context.catalog.items["9479"]
    local result = service:GetOwnedOpportunity(context, item, "item:9479", false)
    assert(service:GetSwapExplanation(result))
    return result, a.Widgets:DecisionReason(item, result, context)
end
profile(addon)
addon:GetCharacterDB().guideComparisons = {version = 2, sets = {{signature = "old"}}}
local first, firstReason = inspect(addon)
assert(first and firstReason)
local cache = assert(addon:GetCharacterDB().guideComparisons)
assert(first.delta and cache.version == 12 and next(cache.comparisons))
BigBiSList, BigBiSListData = nil, nil
ui = H.load("forever", true)
addon, rating = BigBiSList, BigBiSList.ForeverGearRating
profile(addon)
local read, hits = rating.ReadSavedOpportunity, 0
function rating:ReadSavedOpportunity(...)
    local result = read(self, ...)
    if result then hits = hits + 1 end
    return result
end
local second, secondReason = inspect(addon)
assert(second.delta == first.delta and hits == 1 and second.replacements[1].key == first.replacements[1].key)
assert(second.status == first.status and secondReason == firstReason)
for _, key in ipairs({"name", "slot", "state", "item_link"}) do
    assert(second.replacements[1][key] == first.replacements[1][key], key)
end
local bank = addon:GetCharacterDB().bankCache
bank.links, bank.locations = {"item:9479"}, {"bank:1"}
ui:Invalidate("ownership", "bank visit")
local banked = assert(inspect(addon))
assert(hits == 1 and (banked.status == "best_owned" or banked.delta == 0))
local scopes = 0
for _ in pairs(addon:GetCharacterDB().guideComparisons.comparisons) do scopes = scopes + 1 end
assert(scopes == 2)
''')

    def test_defender_gloves_explain_the_same_swap_in_rows_hover_and_details(self):
        self.lua_run(r'''
level, worn = 51, 9640
addon.DetectPlayerSpec = function() return "Protection" end
addon:SetSelection("Paladin", "Protection", "LEVELING", "Gear Guide")
addon:SetSelectedLevelingLevel(level, true)
addon:RefreshTooltipPlayerContext()
local vice = assert(rating:GetPublishedFacts("9640:0:0:0:1:13027"))
local templar = assert(rating:GetPublishedFacts("10165:0:0:0:1:12754"))
local gloves = vice
GetInventoryItemID = function(_, slot) return slot == 10 and gloves.id or nil end
GetInventoryItemLink = function(_, slot) return slot == 10 and gloves.variant_link or nil end
local widgets = addon.Widgets
local function expect(text, part) assert(text:find(part, 1, true), text .. " missing " .. part) end
local function replay(from, to, survivalPoints, armor)
    local owned = {equippedSlots={Hands={item_id=from.id,item_link=from.variant_link}}}
    local ctx = rating:GetContext("Paladin", "Protection", "LEVELING", level, owned)
    for _, result in ipairs({assert(rating:GetGuideSwap(ctx, to, "Hands", "Hands", to.variant_link)),
        assert(rating:GetOwnedOpportunity(ctx, to, to.variant_link, false))}) do
        local survival,threat=result.purposes[1].result,result.purposes[2].result
        assert(math.abs(survival.delta-survivalPoints)<.000001)
        assert(math.abs(threat.delta-(armor>0 and -2 or survivalPoints>0 and -2 or 2))<.000001)
        local changes=assert(rating:GetSwapExplanation(survival))
        assert(changes.raw.armor==armor and changes.points.attack_power==0 and changes.points.spell_power==0)
        local detail=table.concat(widgets:SwapExplanationLines(survival,true,true),"\n")
        expect(detail,"vs Selected\n"..from.name)
        expect(detail,(armor<0 and "-" or "+")..math.abs(armor).." Armor")
        expect(rating:PurposeAdvice(result),survivalPoints>0 and "Survivability upgrade" or "Threat upgrade")
    end
end
replay(vice, templar, 6.05, 10)
replay(templar, vice, -6.05, -10)
ui:GetFilters("Gear Guide").slots = {Hands = true}
ui:GetFilters("Gear Guide").search = templar.variant_link
addon:InitUIEvents()
ui:Open(); H.settle(); applyListUpdate()
local function row()
    for _, frame in ipairs(ui.activeRenderFrames) do
        if frame.boundData and frame.boundData.stat_identity == templar.key then return frame end
    end
    error("The exact roll has no visible row")
end
local first = row()
expect(first.subText.fullText, "Guide pick for Protection")
assert(first.boundData.targetVerdict.reference and not first.boundData.targetVerdict.swap)
local window = addon:GetAccountDB().profile.window
for _, dimensions in ipairs({{900,500},{1020,790}}) do
    for _, density in ipairs({"comfortable","compact"}) do
        window.width, window.height, window.density = dimensions[1], dimensions[2], density
        UIParent:SetSize(dimensions[1], dimensions[2])
        ui.frame:SetSize(dimensions[1], dimensions[2])
        ui:Invalidate("layout", "test gear advice width")
        ui:ScheduleRefresh(nil, "test gear advice width"); H.settle(); applyListUpdate()
        first = row()
        expect(first.subText.fullText, "Guide pick for Protection")
        local readable = first.subText.displayedText
        assert(readable:find("Guide pick", 1, true), readable)
        H.expectBounded(first.subText, first, "Gear advice")
    end
end
first.iconButton:GetScript("OnEnter")(first.iconButton)
H.settle()
assert(not H.tooltipText(GameTooltip):find("Survivability upgrade", 1, true))
-- Publish the completed comparison into the same retained row.
local compared = {}
for key, value in pairs(first.boundData) do compared[key] = value end
compared.targetVerdict, compared.preparedGearView = compareGuideRow(compared), nil
ui:UpdateGuideRowAdvice(first, compared); H.settle()
local hover = H.tooltipText(GameTooltip)
expect(hover, "Survivability upgrade")
expect(hover, "Threat possible downgrade")
assert(not hover:find("points", 1, true))
local showBound, unchangedRefreshes = addon.Widgets.ShowBoundTooltip, 0
function addon.Widgets:ShowBoundTooltip(...)
    unchangedRefreshes = unchangedRefreshes + 1
    return showBound(self,...)
end
for i=1,5 do ui:UpdateGuideRowAdvice(first, first.boundData); H.settle() end
addon.Widgets.ShowBoundTooltip = showBound
assert(unchangedRefreshes == 0, "unchanged Guide advice reset its hovered tooltip")
assert(GameTooltip:GetOwner() == first.iconButton)
local oldRead = rating.ReadNative
function rating:ReadNative(id, key, link, base)
    if id == 9640 then
        return {id=id, name=vice.name, level=vice.level, slot="Hands", armor_type="Plate",
            stats={armor=330, stamina=11, spell_power=5, defense=4, attack_power=14}, effects={}}
    end
    return oldRead(self,id,key,link,base)
end
rating:InvalidateItem(9640)
replay(vice, templar, 5.09, -2)
-- Simulate the candidate and baseline being republished while the pointer stays
-- on the same row and its tooltip. Its item link and click target must survive.
local token, top = first.bindToken, first:GetTop()
local refreshed = {}
for key, value in pairs(first.boundData) do refreshed[key] = value end
local ctx = rating:GetContext("Paladin", "Protection", "LEVELING", level,
    {equippedSlots={Hands={item_id=vice.id,item_link=vice.variant_link}}})
refreshed.targetVerdict = {kind="upgrade", swap=rating:GetOwnedOpportunity(ctx, templar, templar.variant_link, false)}
refreshed.preparedGearView = nil
ui:UpdateGuideRowAdvice(first, refreshed); H.settle()
assert(first.bindToken == token and first:GetTop() == top and first.iconButton.itemId == templar.id)
assert(GameTooltip:GetOwner() == first.iconButton)
local refreshedHover = H.tooltipText(GameTooltip)
expect(refreshedHover, "Survivability possible upgrade")
expect(refreshedHover, "Leveling stat weights uncertain")
first.iconButton:GetScript("OnLeave")(first.iconButton)
first.iconButton:Click(); H.settle()
assert(ui.selectedItemId == templar.id and ui:IsInspectorVisible())
local function visibleDetails()
    local lines = {}
    for _, frame in ipairs({ui.detailsContent:GetChildren()}) do
        if frame:IsVisible() then
            for _, label in ipairs({frame:GetRegions()}) do
                if label.GetText and label:IsVisible() and label:GetText() then lines[#lines + 1] = label:GetText() end
            end
        end
    end
    return table.concat(lines, "\n")
end
assert(not visibleDetails():find("Survivability possible upgrade", 1, true), "Cold Details displayed unsaved advice")
local section
local getExpanded = ui.IsDetailsSectionExpanded
function ui:IsDetailsSectionExpanded(key, default)
    if key == section then return true end
    return getExpanded(self, key, default)
end
assert(ui:OpenSlotComparison(ui.selectedItemData, "leveling", true))
H.settle()
local selected
for _, candidate in ipairs(ui.slotComparison.rows) do
    if candidate.stat_swap and candidate.stat_swap.comparisonTrace and candidate.stat_swap.delta ~= 0 then
        selected = candidate
        break
    end
end
assert(selected and ui.slotComparison.reference.slotKey == "Hands")
assert(selected.stat_swap.comparisonTrace.before.Hands.facts.key == vice.key)
section = "calculation:" .. selected.stat_identity
local original = rating.GetGuideSwap
function rating:GetGuideSwap() error("Details must use the selected comparison's verdict") end
ui:ShowComparisonDetails(selected); H.settle()
rating.GetGuideSwap = original
local details = visibleDetails()
expect(details, "vs Equipped\nVice Grips of the Defender")
expect(details, " points)")
local explanation = rating:GetSwapExplanation(selected.stat_swap)
local armor = explanation.raw.armor
if armor and armor ~= 0 then expect(details, (armor > 0 and "+" or "") .. armor .. " Armor") end
''')

    def test_swap_explanations_identify_encounters_caps_sets_and_uncertain_effects(self):
        self.lua_run(r'''
local widgets = addon.Widgets
local function contains(text, part) assert(text:find(part, 1, true), text .. " missing " .. part) end
local shawl = assert(rating:GetPublishedFacts("19507"))
local mantle = assert(rating:GetPublishedFacts("16695"))
local function priest(before, after)
    local owned = {equippedSlots={Shoulder={item_id=before.id,item_link="item:"..before.id}}}
    local ctx = assert(rating:GetContext("Priest", "Discipline", "PR", 60, owned))
    local equipped = assert(rating:GetGuideSwap(ctx, after, "Shoulder", "Shoulder", "item:"..after.id))
    local best = assert(rating:GetOwnedOpportunity(ctx, after, "item:"..after.id, false))
    -- The old mixed score changed its verdict because it credited Stamina.
    -- Both healing purposes must exclude that survival budget.
    for i,purpose in ipairs(best.purposes) do
        assert(purpose.delta*equipped.purposes[i].delta>0)
        assert(purpose.result.attackUncertainty == "Pre-Raid stat weights uncertain")
        assert((purpose.delta>0)==(after.id==shawl.id))
    end
    contains(rating:PurposeAdvice(best):lower(), "sustain")
    contains(table.concat(widgets:SwapExplanationLines(best), "\n"), "Throughput")
end
priest(shawl, mantle)
priest(mantle, shawl)

local blackstone, painweaver = rating:GetPublishedFacts("17713"), rating:GetPublishedFacts("13098")
local hunter = rating:GetContext("Hunter", "Marksmanship", "PR", 60,
    {equippedSlots={Finger1={item_id=blackstone.id,item_link="item:17713"}}})
hunter.equipmentFacts.Head = {entry={item_id=90001},facts={id=90001,stats={hit_percent=8}}}
local ring = assert(rating:GetGuideSwap(hunter, painweaver, "Finger1", "Ring", "item:13098"))
local caps = assert(rating:GetSwapExplanation(ring))
assert(ring.delta > 0 and caps.raw.hit_percent == -1 and math.abs(caps.points.hit_percent) < .000001)
contains(widgets:DecisionReason(painweaver, ring), "ranged Hit cap")
contains(widgets:SwapDecisionSummary(painweaver, ring), "ranged Hit cap")
contains(table.concat(widgets:SwapExplanationLines(ring, true, true), "\n"), "-1 percentage point Hit (0 points)")
local partial = rating:GetContext("Hunter", "Marksmanship", "PR", 60,
    {equippedSlots={Finger1={item_id=blackstone.id,item_link="item:17713"}}})
partial.equipmentFacts.Head = {entry={item_id=90001},facts={id=90001,stats={hit_percent=7.5}}}
local partialSwap = assert(rating:GetGuideSwap(partial, painweaver, "Finger1", "Ring", "item:13098"))
assert(partialSwap.delta > 0 and rating:GetSwapExplanation(partialSwap))
contains(widgets:DecisionReason(painweaver, partialSwap), "The baseline reaches the ranged Hit cap")

local set = {key="tested",name="Practice Armor",bonuses={{pieces=2,stats={stamina=10}}}}
local function gloves(id, stats)
    stats.armor = 200
    return {id=id,key=tostring(id),name="Gloves " .. id,slot="Hands",level=41,armor_type="Plate",stats=stats}
end
local ordinary, matched = gloves(90004,{stamina=4}), gloves(90005,{stamina=1})
matched.effect_set, matched.effects = set, {"Set bonuses"}
local function swap(from,to)
    local context = rating:GetContext("Paladin", "Protection", "LEVELING", 51, {})
    context.equipmentFacts.Hands = {entry={item_id=from.id},facts=from,item_link="item:"..from.id}
    context.equipmentFacts.Chest = {entry={item_id=90006},facts={id=90006,stats={},effect_set=set}}
    local swap = assert(rating:GetGuideSwap(context, to, "Hands", "Hands"))
    assert(rating:GetSwapExplanation(swap))
    return swap
end
local gained, lost = swap(ordinary,matched), swap(matched,ordinary)
assert(gained.delta == 14 and lost.delta == -14)
assert(widgets:DecisionReason(matched,gained) == "Completes 2-piece Practice Armor bonus")
assert(rating:PurposeAdvice(gained):find("Survivability upgrade",1,true))
assert(widgets:DecisionReason(ordinary,lost) == "Breaks 2-piece Practice Armor bonus")
local unpriced = gloves(90007,{stamina=8})
unpriced.effects = {"Use: Ward off flame."}
local risk = swap(ordinary,unpriced)
assert(risk.conditional and not rating:ReliableGain(risk))
contains(widgets:DecisionReason(unpriced,risk), "Ward off flame")
contains(rating:PurposeAdvice(risk), "Possible Survivability upgrade")
local tie = swap(ordinary,gloves(90008,{stamina=4}))
assert(tie.delta == 0 and widgets:DecisionReason(nil,tie) == "same score")
assert(rating:PurposeAdvice(tie) == "Comparable for survivability; Comparable for threat")
local special = gloves(90009,{stamina=1})
special.effects = {"Equip: Stalwart."}
special.effect_rules = {{key="stalwart",label=special.effects[1],spell_name="Stalwart",kind="passive_stats",stats={stamina=8}}}
local priced = swap(ordinary,special)
assert(priced.delta == 8 and not priced.conditional)
assert(widgets:DecisionReason(special,priced) == "Gains Stalwart")
assert(rating:PurposeAdvice(priced):find("Survivability upgrade",1,true))
contains(table.concat(widgets:SwapExplanationLines(priced, true, true), "\n"), "Stalwart")
''')

    def test_banked_sword_and_exact_roll_agree_across_wishlist_details_and_scoring(self):
        self.lua_run(r'''
level, worn = 51, 7719
local bank = addon:GetCharacterDB().bankCache
bank.scanned, bank.links, bank.locations = true, {"item:6829", gothic}, {"20:1", "20:2"}
local owned = ui:GetOwnedSnapshot()
local ctx = rating:GetContext("Paladin", "Protection", "LEVELING", level, owned)
assert(ctx.ownedFacts["6829"].state == "bank")
local exact = rating:NormalizeLink(10090, gothic)
local stars = {["6829"]=true, [exact]={item_id=10090, variant_id=exact, item_link=gothic}}
local saved = addon:GetWishlistRows(stars, "Paladin", "Protection", "LEVELING", {ownedItems=owned})
assert(#saved == 2)
for _, row in ipairs(saved) do assert(row.owned and row.ownership_state == "bank" and ui:GetRowOwnershipState(row) == "bank") end
assert(ui:GetRowOwnershipState({item_id=10090, variant_id=exact.."9"}) == "missing")
assert(owned.bankScanned and ui:GetOwnershipState(6829) == "bank")
''')

    def test_equipped_aegis_keeps_its_banked_partner_and_verdict_after_reload(self):
        self.lua_run(r'''
level = 51
local weapons = {[16]=17705, [17]=1203}
GetInventoryItemID = function(_, slot) return weapons[slot] end
GetInventoryItemLink = function(_, slot) if weapons[slot] then return "item:" .. weapons[slot] end end
local bank = addon:GetCharacterDB().bankCache
bank.scanned, bank.links, bank.locations = true, {"item:6829"}, {"20:1"}
local function verify(a)
    a.DetectPlayerSpec = function() return "Protection" end
    a:RefreshTooltipPlayerContext()
    local service = a.ForeverGearRating
    local ctx = service:GetContext("Paladin", "Protection", "LEVELING", level, a.UI:GetOwnedSnapshot())
    local shield = assert(ctx.ownedFacts["1203"])
    local verdict = service:GetHeldComparison(ctx, shield)
    assert(verdict.status == "best_owned" and verdict.delta == 0 and verdict.ownership == "equipped")
    assert(a.Widgets:DecisionReason(shield.facts, verdict, ctx) == "Best shield you own")
    local main, off = unpack(verdict.weaponSetup)
    assert(main.name == "Sword of Serenity" and main.state == "bank")
    assert(off.name == "Aegis of Stormwind" and off.state == "equipped")
    local swap = assert(service:GetOwnedOpportunity(ctx, ctx.equipmentFacts.MainHand.facts, "item:17705", false))
    assert(swap.purposes[2].delta == 0 and swap.purposes[2].baseline[1].facts.id == 17705)
    local survival=swap.purposes[1].result
    local trace = assert(survival.comparisonTrace)
    assert(trace.before.MainHand.state == "bank" and trace.before.OffHand == trace.after.OffHand)
    assert(trace.before.OffHand.facts.id == 1203 and service:GetSwapExplanation(survival))
    assert(table.concat(a.Widgets:SwapExplanationLines(survival), "\n"):find("Sword of Serenity (bank)", 1, true))
end
verify(addon)
BigBiSList, BigBiSListData = nil, nil
H.load("forever", true)
verify(BigBiSList)
''')

    def test_rounded_zero_comparison_leaves_the_packaged_pick_visible(self):
        self.lua_run(r'''
level = 51; addon:RefreshTooltipPlayerContext(); addon:SetSelectedLevelingLevel(51, true)
ui:GetFilters("Gear Guide").slots = {Head=true}
local ordinal = BigBiSListData.guide_index.slots.Head.lookup["6686"]
function rating:GetGuideTargetPage() return {count=1, at=function() return ordinal end} end
function rating:GetOwnedOpportunity() return {delta=0.002} end
ui:Open(); H.settle()
local function head() return ui.renderModel.guideSlots.Head end
assert(#head().rows == 1 and head().rows[1].item_id == 6686)
assert(head().rows[1].targetVerdict.reference and not head().rows[1].targetVerdict.gain)
ui:SetFilter("zones", {["Razorfen Kraul"]=true}); H.settle()
assert(#head().rows == 1 and head().rows[1].matched_access_option.zone == "Razorfen Kraul")
ui:SetFilter("zones", {}); ui:SetFilter("search", "Tuske"); H.settle()
assert(#head().rows == 1 and head().rows[1].item_id == 6686)
ui:SetFilter("search", "item:6686"); H.settle()
local helm = head().rows[1]
assert(helm.exactLookup and helm.targetVerdict.reference and not helm.targetVerdict.gain)
local verdict = compareGuideRow(helm)
assert(verdict.gain == 0.002 and not verdict.meaningful)
''')

    def test_full_catalog_scroll_moves_visible_rows_with_a_spent_frame_budget(self):
        for fps in (20, 60):
            for mode, density in (("leveling", "comfortable"), ("endgame", "compact")):
                with self.subTest(fps=fps, mode=mode):
                    result = subprocess.run(
                        [self.lua, "tests/replay_forever_scrolling.lua", str(fps), mode, density, "controlled"],
                        cwd=ADDON_DIR, timeout=120, capture_output=True, encoding="utf-8",
                    )
                    self.assertEqual(result.returncode, 0, result.stderr or result.stdout)

    def test_forever_activity_actions_follow_scroll_and_restore_overview(self):
        self.lua_run(r'''
level = 51
addon:RefreshTooltipPlayerContext()
addon:SetSelectedLevelingLevel(51, true)
ui:GetViewState("Gear Guide").groupBy = "activity"
addon:GetAccountDB().profile.window.height = 560
ui:Open(); H.settle()
local scroll = ui.contentScroll
local offset = scroll:GetVerticalScrollRange()
assert(offset > 0, "Activity fixture needs overflow")
scroll:SetVerticalScroll(offset)
local action
ui:VisitListEntries(ui.renderModel, offset, offset + scroll:GetHeight(), function(entry)
    if entry.activityName then action = entry end
end)
local button = assert(action and ui.guideDisplay.byTop[action.top])
assert(button.label.fullText == action.title and ui:IsCurrentRenderFrame(button))
assert(math.abs(button:GetTop() - (scroll:GetTop() + offset - action.top)) < .01)
button:Click(); H.settle()
assert(ui.levelingActivity == action.activityName)
ui.levelingActivityBar.back:Click(); H.settle()
assert(not ui.levelingActivity and scroll:GetVerticalScroll() == offset)
''')

    def test_forever_wishlist_and_gear_list_ranges_follow_content(self):
        self.lua_run(r'''
level = 60
addon:RefreshTooltipPlayerContext()
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "Wishlist")
local wishlist = addon:GetCharacterDB().wishlist
wishlist["9479"] = true
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 1100, 660, false
ui:Open(); H.settle()
local scroll = ui.contentScroll
local function checkRange()
    local extent = ui.renderModel and ui.renderModel.cursor + 62 or 80
    assert(ui.contentChild:GetHeight() == extent)
    assert(scroll:GetVerticalScrollRange() == math.max(0, extent - scroll:GetHeight()))
    assert(scroll:GetVerticalScroll() <= scroll:GetVerticalScrollRange())
end
assert(ui.renderModel.rowCount == 1)
checkRange()
ui.frame:SetHeight(560); H.settle()
checkRange()
assert(scroll:GetVerticalScrollRange() == 0, "Fitting Wishlist retained its old scroll range")
local only
for _, row in ipairs(ui.activeRenderFrames) do if row.boundData then only = row; break end end
assert(only and only.actionButton:IsVisible())
only.actionButton:Click(); H.settle()
assert(not ui.renderModel and ui.emptyLabel:IsVisible())
checkRange()

ui:SetTab("By Slot"); H.settle()
local section
for _, entry in ipairs(ui.renderModel.entries) do
    if entry.kind == "section" and entry.count > 1 then section = entry; break end
end
assert(section)
scroll:SetVerticalScroll(math.min(section.top, scroll:GetVerticalScrollRange()))
local beforeCollapse = scroll:GetVerticalScrollRange()
ui.guideDisplay.byTop[section.top]:Click(); H.settle()
checkRange()
assert(scroll:GetVerticalScrollRange() < beforeCollapse)
ui.guideDisplay.byTop[section.top]:Click(); H.settle()
checkRange()
assert(scroll:GetVerticalScrollRange() == beforeCollapse)
ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
    if entry.data then wishlist[tostring(entry.data.item_id)] = true end
end)
ui:SetTab("Wishlist"); H.settle()
assert(ui.renderModel.rowCount > 20)
scroll:SetVerticalScroll(scroll:GetVerticalScrollRange())
ui.frame:SetHeight(660); H.settle()
checkRange()
assert(scroll:GetVerticalScroll() == scroll:GetVerticalScrollRange())
ui:SetInspectorVisible(true); H.settle()
assert(ui.inspectorDocked)
checkRange()
ui:OpenSettings("appearance"); H.settle()
for _, setting in ipairs(ui.settingsWidgetPools.action) do
    if setting.button.label:GetText() == "Comfortable" then setting.button:Click(); break end
end
H.settle()
assert(window.density == "compact")
ui:ReturnFromSettings(); H.settle()
checkRange()
for _, frame in ipairs(ui.activeRenderFrames) do
    if frame.boundData then assert(frame:GetHeight() == 40) end
end

ui:SetInspectorVisible(false); H.settle()
ui:SetTab("Upgrades"); H.settle()
assert(ui.renderModel and ui.renderModel.endgame)
local scope=assert(ui.currentWorkspaceTarget.request.upgradeScope)
assert(scope.totals.remaining==0 and not scope.job)
local seen=0
for _,entry in ipairs(ui.renderModel.entries) do
    if entry.kind=="row" then
        seen=seen+1
        assert(entry.availableAction and entry.availableAction.gain>0)
    end
end
assert(seen==ui.renderModel.rowCount)
assert(ui.checkUpgradesButton:IsVisible() and ui.adviceHint:IsVisible())
assert(ui.adviceHint:GetText():find(scope.totals.compared.." compared",1,true))
checkRange()
ui.upgradesViewButton:Click(); H.settle()
local filters = ui:GetFilters()
filters.searchText = "9479"
ui:ApplySearchDraft(filters); H.settle()
checkRange()
local filteredRange = scroll:GetVerticalScrollRange()
filters.searchText = ""
ui:ApplySearchDraft(filters); H.settle()
checkRange()
local maximum = scroll:GetVerticalScrollRange()
assert(maximum > filteredRange)
scroll:SetVerticalScroll(maximum)
assert(ui.guideDisplay.offset == maximum)
local tail
ui:VisitListEntries(ui.renderModel, maximum, maximum + scroll:GetHeight(), function(entry)
    if entry.data then tail = entry end
end)
assert(tail and ui.guideDisplay.byTop[tail.top].iconButton.itemId == tail.data.item_id)
''')

    def test_group_toggles_keep_ready_pages_and_skip_data_work(self):
        self.lua_run(r'''
level = 60
addon:RefreshTooltipPlayerContext()
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
for _, id in ipairs({12587, 12640, 15411, 226969}) do addon:GetCharacterDB().wishlist[tostring(id)] = true end
ui:GetViewState("Wishlist").groupBy = "activity"
ui.upgradesView = "list"
ui:Open(); H.settle()
local calls = {}
local function count(object, name)
    local original = assert(object[name], name)
    calls[name] = 0
    object[name] = function(self, ...)
        calls[name] = calls[name] + 1
        return original(self, ...)
    end
end
count(rating, "StartPreparation"); count(rating, "SavePreparedPage")
count(rating, "CompareTooltipItem"); count(rating, "GetGuideTargetPage")
count(addon, "GetPhaseRows"); count(addon, "GetWishlistRows"); count(addon, "GetPlannerRows")
count(addon.ForeverScoring, "ScoreLoadout"); count(ui, "GetItemInfo")
local function grouped()
    local display = assert(ui.renderModel)
    local model = assert(display.sourceModel, ui:GetViewKey() .. " must show a grouped page")
    local byTop = assert(ui.guideDisplay).byTop
    local section
    for _, entry in ipairs(display.entries) do
        if entry.kind == "section" and not entry.collapsed and entry.count > 0 and byTop[entry.top] then section = entry; break end
    end
    assert(section, ui:GetViewKey() .. " must have an open section")
    local previous = {}
    for name, n in pairs(calls) do previous[name] = n end
    local rowCount, cursor = display.rowCount, display.cursor
    local request = ui.currentWorkspaceTarget and ui.currentWorkspaceTarget.request
    local selected = ui.selectedRowKey
    local function verify()
        assert(ui.renderModel.sourceModel == model and ui.renderModel.rowCount == rowCount)
        assert(ui.selectedRowKey == selected)
        if request then assert(ui.currentWorkspaceTarget.request == request) end
    end
    byTop[section.top]:Click()
    verify()
    local header = ui.renderModel.visibleSections[section.sectionKey]
    assert(header.collapsed and ui.renderModel.cursor < cursor and header.count == section.count)
    local button = assert(ui.guideDisplay.byTop[header.top])
    assert(button.compareSlot == section.compareSlot and button.compareButton:IsShown() == (button.compareSlot ~= nil))
    button:Click()
    verify()
    assert(ui.renderModel.cursor == cursor)
    ui:SelectGrouping("collapse")
    verify()
    for _, entry in ipairs(ui.renderModel.entries) do
        if entry.kind == "section" then assert(entry.collapsed) end
    end
    ui:SelectGrouping("expand")
    verify()
    for _, entry in ipairs(ui.renderModel.entries) do
        if entry.kind == "section" then assert(not entry.collapsed) end
    end
    H.settle()
    for name, n in pairs(previous) do
        assert(calls[name] == n, ui:GetViewKey() .. " expanded/collapsed by calling " .. name)
    end
    print(ui:GetViewKey(), "retained model", rowCount, "zero data work across four toggles")
end
grouped()
ui:SetTab("Wishlist"); H.settle(); grouped()
level = 59
addon:SetSelectedLevelingLevel(level, true)
addon:RefreshTooltipPlayerContext()
ui:SetContentMode("leveling")
ui:SetTab("Gear Guide")
ui:SetFilter("search", "Eye of Rend")
H.settle()
grouped()
local model = ui.renderModel.sourceModel
local read, preparing, proceed = rating.GetSavedPreparedPage
function rating:GetSavedPreparedPage(...)
    local target = ui.currentWorkspaceTarget
    if self.work and self.work.owner == "equipment catalog search" and target.search.text == "Mark of Fordring" then
        preparing = target.search
        while not proceed do coroutine.yield() end
    end
    return read(self, ...)
end
ui:SetFilter("search", "Mark of Fordring")
for _ = 1, 24 do
    H.now = H.now + 1/60; H.tick()
    if preparing then break end
end
assert(preparing and preparing.job and not preparing.job.finished, "The real Guide build did not start")
local job, preparations = preparing.job, calls.StartPreparation
ui:SelectGrouping("collapse")
assert(preparing.job == job and not job.cancelled and calls.StartPreparation == preparations)
proceed = true
H.settle()
assert(ui.renderModel.sourceModel ~= model and ui.currentWorkspaceTarget.search.text == "Mark of Fordring")
''')

    def test_forever_comparison_recovers_and_returns_to_the_drawn_position(self):
        self.lua_run(r'''
level = 60
addon:RefreshTooltipPlayerContext()
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
UIParent:SetSize(900, 650)
ui:Open(); H.settle()
local stats, list = ui:GetPerformanceStats(), ui.contentScroll
stats.timingFrame, stats.frameTime = H.now, rating:GetFrameBudget()
ui:QueueGuidePage(ui.renderModel, true)
assert(ui.guideStage)
list:SetVerticalScroll(530)
local item
for _, frame in ipairs(ui.activeRenderFrames) do
    local entry = frame.__bigBisBoundRenderEntry
    if entry.data and entry.top >= 530 then item = frame; break end
end
local data = assert(item).boundData
item.iconButton:Click()
assert(ui.inspectorExclusive and ui.selectedItemId == data.item_id)
ui.detailsBackButton:Click()
assert(list:GetVerticalScroll() == 530 and ui.selectedItemId == data.item_id)
assert(ui:OpenSlotComparison({slot = "Head"}, "phase"))
H.settle()
ui:SetComparisonOwnership("all"); H.settle()
local comparison = ui.comparisonScroll
local range = comparison:GetVerticalScrollRange()
assert(range > 0)
local original, fail = ui.BindComparisonRow, true
function ui:BindComparisonRow(row, entry, pinned)
    original(self, row, entry, pinned)
    if fail and not pinned then fail = false; error("injected comparison row failure") end
end
local function inject(offset)
    local ok, message = pcall(comparison.SetVerticalScroll, comparison, offset)
    assert(not ok and message:find("injected comparison row failure", 1, true))
    assert(not ui.comparisonRenderActive and not ui.comparisonRenderPending)
    for _, row in ipairs(ui.comparisonActiveRows) do
        assert(not row:IsShown() and not row.comparisonData and not row.iconButton.itemId)
    end
end
inject(range)
comparison:SetVerticalScroll(range / 2)
local function checkRows()
    local active = 0
    for _, row in ipairs(ui.comparisonActiveRows) do
        if row:IsVisible() then
            active = active + 1
            assert(row.comparisonGeneration == ui.slotComparison.generation)
            if row.comparisonData then assert(row.iconButton.itemId == row.comparisonData.item_id) end
        end
    end
    assert(active > 0)
end
checkRows()
fail = true
inject(0)
ui.comparisonBackButton:Click(); H.settle()
assert(list:GetVerticalScroll() == 530 and ui.selectedItemId == data.item_id)
assert(ui:OpenSlotComparison({slot = "Head"}, "phase"))
checkRows()
''')

    def test_forever_native_selection_and_settings_wrap(self):
        self.lua_run(r'''
level = 60
addon:RefreshTooltipPlayerContext()
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
ui:Open(); H.settle()
local gold = {.88, .72, .24, 1}
local function underline(button, selected)
    local line = button.selectionUnderline
    assert(button.nativePanel and line and line:IsShown() == selected and line:GetHeight() == 2)
    assert(button.normalFontObject == GameFontHighlight)
    for i, component in ipairs(gold) do assert(line.colorTexture[i] == component) end
end
local function feedback(button)
    button:GetScript("OnEnter")(button)
    button:GetScript("OnMouseDown")(button, "LeftButton")
    assert(button.hovered and button.pressed and button.nativePressed)
    underline(button, true)
    button:GetScript("OnMouseUp")(button, "LeftButton")
    button:GetScript("OnLeave")(button)
    assert(not button.hovered and not button.pressed and not button.nativePressed)
end
assert(not ui.endgameModeButton and #ui.phaseSelector.buttons==3)
underline(ui.levelingModeButton, false)
underline(ui.tabButtons["By Slot"], true)
underline(ui.phaseButtons.PR, true)
assert(ui.phaseButtons.PR.label == ui.phaseButtons.PR:GetFontString())
feedback(ui.phaseButtons.PR)
local live = ui.phaseButtons[addon:GetCurrentPhaseKey()]
assert(not live.liveCaption:IsShown() and live.label:GetText():find("Live",1,true))
assert(not ui.phaseButtons.PR.caption:IsVisible() and ui.phaseButtons.PR.selectionUnderline:IsVisible())
local addMenuItem, checkedSort, checkedDirection = UIDropDownMenu_AddButton
UIDropDownMenu_AddButton = function(info)
    if info.checked and not info.notCheckable then
        if info.value == "__asc" or info.value == "__desc" then checkedDirection = info.value
        else checkedSort = info.value end
    end
end
ui.sortDropdown.clickCover:Click()
UIDropDownMenu_AddButton = addMenuItem
assert(checkedSort == (ui:GetViewState().sort or ui:GetSortOptions()[1]), "Native dropdown lost its selected checkmark")
assert(checkedDirection == "__" .. (ui:GetViewState().sortDirection or ui:GetDefaultSortDirection(checkedSort)))
ui:SetSlotPickerOpen(true); H.settle()
local popup = ui.slotPickerOverlay.popup
underline(popup.allButton, true)
popup.slots.Head:Click(); H.settle()
ui:SetSlotPickerOpen(false)
ui:SetSlotPickerOpen(true); H.settle()
underline(popup.slots.Head, true)
underline(popup.allButton, false)
ui:SetSlotPickerOpen(false)
ui.filterToggleButton:Click(); H.settle()
assert(ui.filterDrawer:IsVisible() and ui.filterToggleButton.selected)
ui.filterToggleButton:Click(); H.settle()
assert(not ui.filterDrawer:IsShown() and ui.filterToggleButton.selected)

ui:SetTab("Equipped"); H.settle()
local slot = ui.gearFrame.slots.Neck
slot:Click()
local emptyColor = table.concat(slot.label.textColor, ",")
assert(slot.label ~= slot:GetFontString() and slot.label:GetText() == "Empty")
feedback(slot)
assert(table.concat(slot.label.textColor, ",") == emptyColor)
for _, size in ipairs({{1160, 660}, {1020, 560}, {800, 450}}) do
    UIParent:SetSize(size[1] + 24, size[2] + 24)
    ui.frame:SetSize(size[1], size[2]); H.settle()
    underline(slot, true)
    assert(table.concat(slot.label.textColor, ",") == emptyColor)
    H.expectBounded(slot, ui.gearFrame, "My Gear slot")
end
slot:GetScript("OnEnter")(slot)
local inventoryId, inventoryLink = GetInventoryItemID, GetInventoryItemLink
function GetInventoryItemID(unit, index) return index == 2 and 7673 or inventoryId(unit, index) end
function GetInventoryItemLink(unit, index) return index == 2 and "item:7673" or inventoryLink(unit, index) end
ui:QueueOwnershipCheck("PLAYER_EQUIPMENT_CHANGED", 2); H.settle()
assert(slot.gearData.item_id == 7673 and not slot.hovered, "Recycled slot retained its hover")

ui:OpenSettings("gearhighlights"); H.settle()
local nav = ui.settingsWidgetPools.navigation[1]
local highlights = nav.buttons.gearhighlights
underline(highlights, true)
local wideTop = highlights:GetTop() - nav:GetTop()
UIParent:SetSize(550, 680)
ui.frame:SetSize(526, 630); H.settle()
assert(highlights:GetTop() - nav:GetTop() < wideTop - 20, "Settings buttons did not wrap")
for _, button in ipairs(nav.orderedButtons) do H.expectBounded(button, nav, "Wrapped Settings section") end
assert(nav.section:GetTop() < highlights:GetBottom())
feedback(highlights)
ui:ReturnFromSettings(); H.settle()
underline(slot, true)
''')

    def test_forever_prerequisite_card_after_waypoint_uses_pane_width(self):
        self.lua_run(r'''
ui:Open(); H.settle()
local pane = CreateFrame("Frame", nil, UIParent)
pane:SetSize(284, 400)
local title = CreateFrame("Frame", nil, pane)
title:SetPoint("TOPLEFT", pane, "TOPLEFT", 8, -8)
title:SetSize(268, 20)
C_Map = {CanSetUserWaypointOnMap = function() return true end, SetUserWaypoint = function() end}
UiMapPoint = {CreateFromCoordinates = function() end}
local option = {source = {destination = {map_id = 1, x = .4, y = .5}}}
function ui:GetDetailsSourceItems()
    return {{key = "token:9479", kind = "token", name = "Prerequisite item", item_id = 9479, count = 1, routes = {}}}
end
ui:BeginDetailsRender()
local waypoint = ui:CreateAcquisitionSteps(pane, title, option, "ready")
assert(waypoint:GetWidth() == 124)
local block = ui:CreateDetailsSourceItems(pane, waypoint, option, "item:example", {})
assert(block:GetWidth() == 268 and block.cards[1]:GetWidth() == 268)
H.expectBounded(block.cards[1], pane, "Prerequisite card")
''')

    def test_stoneslayer_proc_contributes_to_the_packed_rank_and_owned_upgrade(self):
        self.lua_run(r'''
GetItemInfo, GetItemStats, GetItemInfoInstant, C_Item, C_TooltipInfo = nil, nil, nil, nil, nil
local context = assert(rating:GetGuideContext("Paladin", "Retribution", "LEVELING", 51, "Human", "Alliance"))
local candidate = assert(rating:GetTooltipItem(9418, "item:9418"))
local sword = assert(candidate.facts)
assert(sword.level == 44 and sword.stats.dps == 42.69 and sword.stats.weapon_speed == 3.9)
assert(sword.stats.weapon_min_damage == 133 and sword.stats.weapon_max_damage == 200 and sword.stats.strength == nil)
assert(sword.effects[1]:find("196 Physical damage", 1, true))
local entry = rating:GetUnfilteredReferenceEntry(context, sword, "Two Hand")
local scorer = addon.ForeverScoring
local calculate = scorer.ScoreLoadout
scorer.ScoreLoadout = function() error("A packed reference lookup performed combat scoring") end
local packed = assert(rating:GetPackedGuideEntry(context, "Two Hand", "9418"))
local mace = assert(rating:GetPackedGuideEntry(context, "Two Hand", "7723"))
scorer.ScoreLoadout = calculate
assert(entry.score == packed.score and not entry.conditional and packed.rank < mace.rank)
local ordinaryEffectPoints = 196 * 1.95 * .85 * .70 * 5 / 60
assert(math.abs(packed.effectPoints - ordinaryEffectPoints) < 0.0001 and math.abs(mace.score - 207.5619) < 0.0001)
local withoutProc = {}
for field, value in pairs(sword) do withoutProc[field] = value end
withoutProc.effects, withoutProc.effect_rules = {}, nil
assert(rating:GetUnfilteredReferenceEntry(context, withoutProc, "Two Hand").score == 213.45)
level = 51
local owned = {equippedSlots = {MainHand = {item_id = 7723, item_link = "item:7723"}}}
local personal = rating:GetContext("Paladin", "Retribution", "LEVELING", level, owned)
local row = {item_id = 9418, item_link = "item:9418", slot = "Two Hand", stat_rank = packed}
local unknown = rating:GetGuideTargetVerdict(row, context, {class = "Paladin", level = 51}, owned)
assert(unknown.reference and not unknown.gain and unknown.detail=="Need Retribution gear")
local verdict = rating:GetGuideTargetVerdict(row, context, {class = "Paladin", spec = "Retribution", level = 51}, owned)
-- The general-purpose comparison estimates the proc and the personal weights.
assert(verdict.kind == "situational" and verdict.swap.conditional)
assert(math.abs(verdict.swap.delta - (213.45 + ordinaryEffectPoints - 207.5619)) < 0.0001)
local swap = rating:GetGuideSwap(personal, sword, "MainHand", "Two Hand", "item:9418")
assert(math.abs(swap.delta - verdict.swap.delta) < 0.0001 and swap.estimatedEffects)
local lines = rating:EffectComparisonLines(swap)
local text = table.concat(lines, "\n")
for _, term in ipairs({"Stoneslayer", "+18.95 points from item effects",
    "Strength of Stone", "1.66 procs/min", "3.79 expected DPS", "588 against Earth Elementals"}) do
    assert(text:find(term, 1, true), text)
end
assert(lines == rating:EffectComparisonLines(swap))
GetInventoryItemID = function(_, slot) if slot == 16 then return 7723 end end
GetInventoryItemLink = function(_, slot) if slot == 16 then return "item:7723" end end
scorer:Invalidate()
addon:RefreshTooltipPlayerContext()
addon:SetSelectedLevelingLevel(51, true)
ui:GetFilters("Gear Guide").slots = {["Two Hand"] = true}
ui:Open(); H.settle()
local bucket = ui.renderModel.guideSlots["Two Hand"]
ui:SetFilter("zones", {Uldaman=true}); H.settle()
bucket = ui.renderModel.guideSlots["Two Hand"]
local listed = assert(bucket.rows[bucket.positions["9418"]], "A useful pickup should appear when browsing its dungeon")
assert(listed.targetVerdict.reference and not listed.targetVerdict.swap)
assert(compareGuideRow(listed).kind == verdict.kind and listed.matched_access_option.source.entity_name == "Archaedas")
assert(listed.guideSpecialty:find("Earth Elementals", 1, true))
local tunic = assert(rating:GetTooltipItem(60, "item:60"))
assert(tunic.facts.stats.armor == 33)
''')

    def test_retribution_weapon_hover_uses_compact_purpose_rows_and_expanded_evidence(self):
        setup = SETUP.replace('local ui = H.load', 'GetBuildInfo = function() return "Forever", "71037" end\nlocal ui = H.load')
        self.lua_run(r'''
level = 55
UIParent:SetSize(900, 500)
addon:GetAccountDB().profile.window.width, addon:GetAccountDB().profile.window.height = 900, 500
GetInventoryItemID = function(_, slot) if slot == 16 then return 9372 end end
GetInventoryItemLink = function(_, slot) if slot == 16 then return "item:9372" end end
H.itemNames[9372] = "Sul'thraze the Lasher"
H.usePaladinReferenceTalents("Retribution")
addon:SetSelectedLevelingLevel(level, true)
addon:RefreshTooltipPlayerContext()
ui:GetFilters("Gear Guide").slots = {["Main Hand"] = true}
ui:Open(); H.settle()
local owned = ui.currentOwned
local guide = rating:GetGuideContext("Paladin", "Retribution", "LEVELING", level, "Human", "Alliance")
local player = addon:GetTooltipPlayerContext()
local expected = {[280056]="Flameslash Crescent", [18324]="Waveslicer", [276732]="Alcaz Willcrusher"}
local font = UIParent:CreateFontString(nil, "OVERLAY", "GameTooltipText")
local function wrappedLines(lines)
    local total = 0
    for index = 2, #lines do
        local line = ""
        total = total + 1
        for word in lines[index]:gmatch("%S+") do
            local nextLine = line == "" and word or (line .. " " .. word)
            font:SetText(nextLine)
            if line ~= "" and font:GetStringWidth() > 245 then
                total, line = total + 1, word
            else line = nextLine end
        end
    end
    return total
end
for id, name in pairs(expected) do
    local item = assert(rating:GetPublishedFacts(tostring(id)))
    local row = {item_id=id, item_link="item:" .. id, class="Paladin", spec="Retribution", name=name, slot="Two Hand",
        stat_rank=rating:GetPackedGuideEntry(guide, "Two Hand", tostring(id))}
    row.targetVerdict = rating:GetGuideTargetVerdict(row, guide, player, owned, true)
    local swap = assert(row.targetVerdict.swap)
    local expectedVerdict = id == 276732 and "Downgrade" or "Upgrade"
    local reference = next(swap.replacements or {}) and swap.replacements[1].name
    assert(reference == "Sul'thraze the Lasher", reference)
    assert(not swap.blocker)
    local owner = CreateFrame("Button", nil, UIParent)
    IsAltKeyDown = function() return false end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Blizzard's weapon tooltip")
    GameTooltip:Show()
    ui:AddLevelingGearTooltip(GameTooltip, row, "leveling")
    assert(#GameTooltip.lines <= 4 and GameTooltip.lines[1] == "Blizzard's weapon tooltip")
    local shown = H.tooltipText(GameTooltip)
    local relation = swap.conditional and "possible " or ""
    assert(shown:find("Damage " .. relation .. expectedVerdict:lower(), 1, true), shown)
    for _, internal in ipairs({"Unpriced", "points", "1294430", "description unavailable"}) do
        assert(not shown:find(internal, 1, true), shown)
    end
    IsAltKeyDown = function() return true end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    ui:AddLevelingGearTooltip(GameTooltip, row, "leveling"); GameTooltip:Show(); H.settle()
    GameTooltip.lines = {}; ui:AddLevelingGearTooltip(GameTooltip, row, "leveling")
    assert(H.tooltipText(GameTooltip):find("points", 1, true))
    ui:SetFilter("search", name); H.settle()
    local icon
    for _, frame in ipairs(ui.activeRenderFrames) do
        if frame.boundData and frame.boundData.item_id == id then icon = frame.iconButton; break end
    end
    assert(icon and icon:IsVisible(), name)
    IsAltKeyDown = function() return false end
    icon:GetScript("OnEnter")(icon)
    assert(GameTooltip:GetOwner() == icon and #GameTooltip.lines <= 4 and wrappedLines(GameTooltip.lines) <= 4,
        H.tooltipText(GameTooltip))
    local passive = H.tooltipText(GameTooltip)
    assert(not passive:find("Damage " .. relation .. expectedVerdict:lower(), 1, true), passive)
    IsAltKeyDown = function() return true end
    H.fireEvent("MODIFIER_STATE_CHANGED", "LALT", 1); H.settle()
    assert(not H.tooltipText(GameTooltip):find("points", 1, true))
    icon:GetScript("OnLeave")(icon)
    icon:Click(); H.settle()
    assert(ui.selectedItemData and ui.selectedItemData.item_id == id)
    local detail = ""
    for _, block in ipairs(ui.detailsWidgetPools.text or {}) do
        if block:IsVisible() then detail = detail .. block.body:GetText() end
    end
    assert(not detail:find("Damage " .. relation .. expectedVerdict:lower(), 1, true), detail)
    assert(ui:OpenSlotComparison(ui.selectedItemData, "leveling", true)); H.settle()
    assert(ui.slotComparison.reference.name == reference and ui.slotComparison.reference.item_id == 9372,
        ui:GetComparisonReferenceLabel(ui.slotComparison.reference))
    ui:CloseSlotComparison(); H.settle()
    assert(ui.selectedItemData and ui.selectedItemData.item_id == id)
    ui:SetInspectorVisible(false); H.settle()
    ui:SetFilter("search", ""); H.settle()
end

local bagged
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end,
    GetContainerItemID = function() return bagged end,
    GetContainerItemLink = function() return "item:" .. bagged end,
}
function GameTooltip:GetPrimaryTooltipInfo() return {getterName = "GetBagItem", getterArgs = {0, 1}} end
function GameTooltip:RefreshData() self:SetHyperlink("item:" .. bagged) end
local bagButton = CreateFrame("Button", nil, UIParent)
for id, name in pairs(expected) do
    bagged = id
    GameTooltip:Hide()
    ui:Invalidate("ownership", "bagged weapon")
    ui:GetOwnedSnapshot()
    IsAltKeyDown = function() return false end
    GameTooltip:SetOwner(bagButton, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. id)
    GameTooltip:Show()
    H.settle()
    local tip = H.tooltipText(GameTooltip)
    assert(tip:find("Retribution\n", 1, true) and tip:find("  Damage ", 1, true)
        and (tip:find("best owned", 1, true) or tip:find(id == 276732 and "downgrade" or "upgrade", 1, true)), tip)
    assert(not tip:find("points", 1, true) and not tip:find("Unpriced", 1, true), tip)
    IsAltKeyDown = function() return true end
    H.fireEvent("MODIFIER_STATE_CHANGED", "LALT", 1); H.settle()
    tip = H.tooltipText(GameTooltip)
    assert(tip:find("Sul'thraze the Lasher", 1, true) and tip:find("points", 1, true), tip)

end
''', setup=setup)

    def test_recovered_dungeon_gear_reaches_leveling_and_pre_raid_at_equip_level(self):
        self.lua_run(r'''
local function onPage(spec, mode, level, slot, id)
    local context = assert(rating:GetGuideContext("Paladin", spec, mode, level, "Human", "Alliance"))
    local data = rating:GetPackedGuide(context)[slot]
    local page = rating:GetGuideTargetPage(data, level)
    for index = 1, page and page.count or 0 do
        if data.indices.keys[page.at(index)] == tostring(id) then return true end
    end
    return false
end
local shield = assert(rating:GetTooltipItem(274652, "item:274652").facts)
assert(shield.stats.armor == 1676 and shield.stats.block_value == 27 and shield.stats.spell_power == 14)
assert(not onPage("Protection", "LEVELING", 42, "Off Hand", 274652))
assert(onPage("Protection", "LEVELING", 43, "Off Hand", 274652))
assert(onPage("Protection", "PR", 60, "Off Hand", 274652))
local _, options = addon:GetGuideRouteTransitions(274652)
local source = options[1].source
assert(source.entity_name == "Hydromancer Velratha" and source.zone == "Zul'Farrak")
assert(onPage("Holy", "LEVELING", 28, "Feet", 286987))
''')

    def test_cold_window_never_asks_for_full_pools_or_hidden_facets(self):
        self.lua_run(r'''
local queried = 0
local capture = addon.GetFilterAvailabilitySnapshot
function addon:GetFilterAvailabilitySnapshot(...)
    queried = queried + 1
    return capture(self, ...)
end
function addon:GetLevelingRows() error("Cold Guide must read the shipped pages") end
function rating:GetGuidePlacement() error("Cold Guide must use indexed rank lookups") end
function rating:VisitPackedGuideOrdinals() error("Filter menus must read target pages") end
addon:InitUIEvents()
ui:PrepareRememberedWorkspace(); H.settle()
ui:Open()
for tick = 1, 3 do H.now = H.now + 1/60; H.tick() end
local function rows()
    local result = 0
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        if frame:IsShown() and frame.boundData and frame.boundData.stat_rank then result = result + 1 end
    end
    return result
end
assert(rows() > 0 and queried == 0)
H.settle()
assert(ui.renderModel.rowCount > #ui.renderModel.entries and #ui.renderModel.entries < 100)
assert(#ui.activeRenderFrames <= 24, "Only the visible page should own row frames")
ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
    local row = entry.data
    if row then
        assert(addon:IsGuideTargetRoute(row.matched_access_option))
        assert(row.targetVerdict.reference and not row.targetVerdict.swap)
    end
end)
ui.contentScroll:SetVerticalScroll(1200)
H.settle()
local position = ui:CaptureNavigationState()
assert(position.anchorKey and position.anchorSpan)
local serial = ui.renderModelSerial
local refreshes = ui:GetPerformanceStats().executedRefreshes
local frame = addon.uiEventFrame
for _ = 1, 12 do
    frame:GetScript("OnEvent")(frame, "BAG_UPDATE_DELAYED")
    frame:GetScript("OnEvent")(frame, "QUEST_LOG_UPDATE")
end
H.settle()
H.now = H.now + 60
H.tick()
assert(ui.renderModelSerial == serial and ui:GetPerformanceStats().executedRefreshes == refreshes)
assert(queried == 0)
ui:SetFilterDrawerOpen(true)
local facetRequest = ui.facetPreparation
for _ = 1, 10 do ui:GetFilterAvailabilitySnapshot() end
assert(ui.facetPreparation == facetRequest, "Equivalent filter snapshots restarted preparation")
H.settle()
assert(queried == 1 and #(ui:GetFilterAvailabilitySnapshot().sourceTypes or {}) > 0)
for _, source in ipairs(ui:GetFilterAvailabilitySnapshot().sourceTypes) do assert(source ~= "trade") end
assert(ui.renderModelSerial == serial)
ui:SetFilterDrawerOpen(false)
worn = 7719
frame:GetScript("OnEvent")(frame, "PLAYER_EQUIPMENT_CHANGED", 1)
H.settle()
applyListUpdate()
assert(ui:CaptureNavigationState().anchorKey == position.anchorKey)
assert(ui:CaptureNavigationState().anchorOffset == position.anchorOffset)
''')

    def test_cold_native_tooltip_and_exact_search_share_the_same_helm_rank(self):
        self.lua_run(r'''
local referencePlacement = rating.GetGuidePlacement
function rating:GetGuidePlacement() error("A native hover must read its indexed rank") end
local tip = GameTooltip
H.modifiers.alt = true
tip:SetOwner(UIParent)
tip:SetHyperlink("item:7719")
tip:Show()
H.settle()
local lines = H.tooltipText(tip)
assert(lines:find("Damage upgrade", 1, true)
    and lines:find("Gothic Plate Helmet of the Gorilla\n    +6.4 points", 1, true), lines)

local filters = ui:GetFilters("Gear Guide")
filters.slots, filters.search = { Head = true }, "Gothic Plate Helmet of the Gorilla"
ui:Open()
H.settle()
local candidate
local key = "10090:0:0:0:1:12723"
ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
    if entry.data and entry.data.stat_identity == key then candidate = entry.data end
end)
local guide = rating:GetGuideContext("Paladin", "Retribution", "LEVELING", 49, "Human", "Alliance")
local expected = assert(referencePlacement(rating, guide, "Head").byVariant[key])
assert(candidate and candidate.stat_rank.rank == expected.rank and candidate.stat_rank.total == expected.total)
''')

    def test_my_gear_binds_both_level_51_outfits_with_finished_advice(self):
        for spec in ("Retribution", "Protection"):
            with self.subTest(spec=spec):
                self.lua_run("local spec = " + repr(spec) + "\n" + r'''
level = 51
local retribution = {10090, 276740, 9476, 0, 276739, 274653, 11882, 275003, 270102, 9640,
    270081, 11118, 280766, 17774, 274612, 7723}
local protection = {14919, 7673, 9476, 0, 10203, 276742, 10133, 10131, 14914, 9410,
    274642, 11118, 280766, 17774, 276737, 17705, 1203}
local outfit = spec == "Retribution" and retribution or protection
local bonuses = {[10090]=12723, [9640]=13023, [11118]=13099, [14919]=12754, [10203]=12754, [10133]=12754,
    [10131]=12754, [14914]=12752, [9410]=13182}
GetInventoryItemID = function(_, slot) return outfit[slot] ~= 0 and outfit[slot] or nil end
GetInventoryItemLink = function(unit, slot)
    local id = GetInventoryItemID(unit, slot)
    if id then return "item:" .. id .. (bonuses[id] and ("::::::::51:1486::1:1:" .. bonuses[id]) or "") end
end
local oldInstant = GetItemInfoInstant
GetItemInfoInstant = function(value)
    local id = tonumber(value) or tonumber(tostring(value):match("item:(%d+)"))
    if id == 7723 then return id, "Weapon", "Mace", "INVTYPE_2HWEAPON", nil, 2, 5 end
    if id == 1203 then return id, "Armor", "Shield", "INVTYPE_SHIELD", nil, 4, 6 end
    return oldInstant(value)
end
addon.DetectPlayerSpec = function() return spec end
addon:RefreshTooltipPlayerContext()
selection.spec = spec
addon:SetSelectedLevelingLevel(51, true)
ui:GetFilters("Gear Guide").slots = {Head = true}
local calls = 0
local build = rating.GetGearScore
function rating:GetGearScore(...)
    calls = calls + 1
    return build(self, ...)
end
function rating:GetPlacement() error("My Gear must not build a full slot pool") end
function rating:GetGuidePlacement() error("My Gear must use indexed ranks") end
addon:InitUIEvents()
ui:Open(); H.settle()
ui:SetTab("My Gear")
H.settle()
local gear = ui.gearFrame
assert(gear:IsVisible() and gear.slots.Head.gearData.item_id == outfit[1])
assert(gear.slots.MainHand.gearData.item_id == outfit[16] and gear.ratingRequest.ready and calls == 1)
assert((gear.slots.OffHand.gearData.disabledReason ~= nil) == (spec == "Retribution"))
H.settle()
assert(gear.score and gear.score.percent and gear.slots.Head.gearData.stat_rank.rank)
local completed, count = gear.ratingRequest, calls
ui:SetTab("Gear Guide"); H.settle()
ui:SetTab("My Gear"); H.settle()
assert(gear.ratingRequest == completed and calls == count)
local frame = addon.uiEventFrame
outfit[1], outfit[2] = 7719, 7722
frame:GetScript("OnEvent")(frame, "PLAYER_EQUIPMENT_CHANGED", 1)
H.settle()
assert(gear.ratingRequest ~= completed and gear.slots.Head.gearData.item_id == 7719)
local current = gear.ratingRequest
ui:SetSpec(spec == "Protection" and "Retribution" or "Protection")
H.settle()
local abandoned = gear.ratingRequest
assert(abandoned ~= current and abandoned.ready)
ui:SetSpec(spec); H.settle()
assert(gear.ratingRequest.ready and gear.slots.Head.gearData.stat_rank.spec == spec)
''')

    def test_my_gear_reuses_verified_equipped_verdicts_and_bank_swaps_after_reload(self):
        self.lua_run(r'''
level, worn = 55, 7673
GetBuildInfo = function() return "Forever", "71037" end
GetInventoryItemID = function(_, slot) return slot == 2 and worn or slot == 1 and 6686 or nil end
GetInventoryItemLink = function(_, slot)
    local id = GetInventoryItemID(_, slot)
    return id and "item:" .. id
end
H.usePaladinReferenceTalents("Protection")
local function setup(a)
    a.DetectPlayerSpec = function() return "Protection" end
    a:RefreshTooltipPlayerContext()
    a:SetSelection("Paladin", "Protection", "LEVELING", "Equipped")
    a:SetSelectedLevelingLevel(level, true)
end
setup(addon)
local bank = addon:GetCharacterDB().bankCache
bank.scanned, bank.links, bank.locations = true, {"item:18313"}, {"20:1"}
ui:PrepareRememberedWorkspace(); H.settle()
assert(not ui.gearFrame)
ui:Open(); H.settle()
local old = assert(ui.gearFrame.slots.Neck.gearData.gearAdvice.today)
assert(old == "Best owned")
local head = ui.gearFrame.slots.Head.gearData
assert(head.gearAdvice.today == "Bank upgrade", head.gearAdvice.today)
local gain = head.gearAction.delta
local function reload()
    BigBiSList, BigBiSListData = nil, nil
    ui = H.load("forever", true)
    addon, rating = BigBiSList, BigBiSList.ForeverGearRating
    setup(addon)
end
reload()
local compute, calls = rating.GetLiveLevelingSwap, 0
function rating:GetLiveLevelingSwap(...)
    if select(6, ...) then calls = calls + 1 end
    return compute(self, ...)
end
ui:PrepareRememberedWorkspace(); H.settle(); ui:Open(); H.settle()
assert(ui.gearFrame.slots.Neck.gearData.gearAdvice.today == old and calls == 0)
local restored = ui.gearFrame.slots.Head.gearData.gearAction
assert(restored.delta == gain and restored.incoming[1].state == "bank")
assert(restored.replacements[1].item_link == "item:6686" and rating:GetSwapExplanation(restored))
reload()
worn = 10711
compute = rating.GetLiveLevelingSwap
function rating:GetLiveLevelingSwap(...)
    if select(6, ...) then calls = calls + 1 end
    return compute(self, ...)
end
ui:PrepareRememberedWorkspace(); H.settle(); ui:Open(); H.settle()
assert(ui.gearFrame.slots.Neck.gearData.item_id == 10711 and calls == 2,
    "A different loadout must refresh only the visible mode")
ui:SetContentMode("endgame"); ui:SetTab("Equipped"); H.settle()
assert(ui.gearFrame.slots.Neck.gearData.item_id == 10711 and calls == 4,
    "Opening the other mode must refresh its own My Gear results")
''')

    def test_open_and_reopen_keep_the_prepared_level_preview(self):
        self.lua_run(r'''
addon:SetSelectedLevelingLevel(55, true)
ui:PrepareRememberedWorkspace(); H.settle()
assert(not ui.renderModel)
ui:Open(); H.settle(); ui:Close()
local model = assert(ui.renderModel)
assert(model.guideContext.level == 55)
for _ = 1, 2 do
    ui:Open()
    assert(ui.renderModel == model and addon:GetSelectedLevelingLevel() == 55)
    H.settle()
    assert(ui.renderModel == model)
    ui:Close()
end
''')

    def test_cyclopean_band_and_exact_name_lookup_for_the_equipped_id(self):
        self.lua_run(r'''
level = 51
addon:RefreshTooltipPlayerContext()
local links = {[3] = "item:9476::::::::51:1486::1::1:28:5255",
    [11] = "item:274642", [12] = "item:11118::::::::51:1486::1:1:13099", [16] = "item:7723"}
GetInventoryItemLink = function(_, slot) return links[slot] end
GetInventoryItemID = function(_, slot) return links[slot] and tonumber(links[slot]:match("item:(%d+)")) end
ui:GetFilters("Gear Guide").slots = {Ring = true}
selection.spec = "Protection"
addon:SetSelectedLevelingLevel(51, true)
ui:Open(); H.settle()
local query = ui.renderModel.targetQuery
local ring = query.slots.Ring.rows[query.slots.Ring.positions["11824"]]
assert(ring and ring.targetVerdict.reference and not ring.targetVerdict.swap)
local preview=compareGuideRow(ring)
assert(preview.reference and not preview.gain and preview.detail=="Need Protection gear")
addon.DetectPlayerSpec = function() return "Protection" end
addon:RefreshTooltipPlayerContext()
addon:RefreshUI("query","PLAYER_TALENT_UPDATE"); H.settle()
assert(compareGuideRow(ring).gain > 0 and ring.matched_access_option.source.entity_id == 9030)
assert(ring.matched_access_option.zone == "Blackrock Depths")
for _, exact in ipairs({{"Big Bad Pauldrons", "Shoulder", 9476}, {"Mograine's Might", "Two Hand", 7723}}) do
    ui:SetFilter("search", exact[1]); H.settle()
    local found = ui.renderModel.guideSlots[exact[2]].rows[1]
    assert(found.item_id == exact[3] and found.item_link == links[exact[3] == 9476 and 3 or 16])
end
''')

    def test_selected_gear_slot_names_the_item_and_next_action(self):
        self.lua_run(r'''
level, worn = 51, 6686
addon:RefreshTooltipPlayerContext()
addon:SetSelectedLevelingLevel(51, true)
ui:GetFilters("Gear Guide").slots = {Head = true}
local bank = addon:GetCharacterDB().bankCache
bank.scanned, bank.links, bank.locations = true, {"item:9479"}, {"bank:1"}
local bag
C_Container = {
    GetContainerNumSlots = function(id) return id == 0 and bag and 1 or 0 end,
    GetContainerItemID = function() return bag end,
    GetContainerItemLink = function() return bag and ("item:" .. bag) end,
}
addon:InitUIEvents()
ui:Open(); H.settle()
ui:SetTab("My Gear"); H.settle()
ui.gearFrame.slots.Head:Click(); H.settle()
local summary = ui.gearFrame.summary
assert(summary.rating:GetText():find("Bank upgrade\nEmbrace of the Lycan", 1, true))
local events = addon.uiEventFrame
bank.links, bag = {}, 9479
events:GetScript("OnEvent")(events, "BAG_UPDATE_DELAYED"); H.settle()
assert(summary.rating:GetText():find("Bag upgrade\nEmbrace of the Lycan", 1, true))
bag = nil
events:GetScript("OnEvent")(events, "BAG_UPDATE_DELAYED"); H.settle()
assert(summary.rating:GetText():find("Embrace of the Lycan\nDrops from Chief Ukorz Sandscalp", 1, true))
''')

    def test_open_equipped_details_follow_the_selected_slot_and_finished_rating(self):
        for width, height in ((900, 500), (1020, 790)):
            for density in ("compact", "comfortable"):
                with self.subTest(size=(width, height), density=density):
                    setup = SETUP.replace('local ui = H.load', 'GetBuildInfo = function() return "Forever", "71037" end\nlocal ui = H.load')
                    self.lua_run(f'local width, height, density = {width}, {height}, "{density}"\n' + r'''
level = 55
addon.DetectPlayerSpec = function() return "Protection" end
H.usePaladinReferenceTalents("Protection")
local vice = assert(rating:GetPublishedFacts("9640:0:0:0:1:13027"))
local templar = assert(rating:GetPublishedFacts("10165:0:0:0:1:12754"))
local slots = {[2]=7673, [10]=vice.id}
H.itemNames[7673], H.itemNames[vice.id] = "Talvash's Enhancing Necklace", vice.name
GetInventoryItemID = function(_, slot) return slots[slot] end
GetInventoryItemLink = function(_, slot) return slot == 10 and vice.variant_link or (slots[slot] and "item:" .. slots[slot]) end
local bank = addon:GetCharacterDB().bankCache
bank.scanned, bank.links, bank.locations = true, {templar.variant_link}, {"20:1"}
addon:RefreshTooltipPlayerContext()
addon:SetSelection("Paladin", "Protection", "LEVELING", "Equipped")
addon:SetSelectedLevelingLevel(level, true)
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.density = width, height, density
UIParent:SetSize(width, height)
addon:InitUIEvents(); ui:Open()
for i=1,3 do
    if ui.gearFrame and ui.gearFrame.slots.Neck.gearData then break end
    H.now = H.now + 1/60; H.tick()
end
local gear = assert(ui.gearFrame)
local neck, hands = gear.slots.Neck, gear.slots.Hands
local function visibleDetails()
    local lines = {}
    for _, frame in ipairs({ui.detailsContent:GetChildren()}) do
        if frame:IsVisible() then
            for _, label in ipairs({frame:GetRegions()}) do
                if label.GetText and label:IsVisible() and label:GetText() then lines[#lines+1]=label:GetText() end
            end
        end
    end
    return table.concat(lines, "\n")
end
local function has(text, part) assert(text:find(part,1,true), text .. " missing " .. part) end
local function lacks(text, part) assert(not text:find(part,1,true), text) end
H.settle()
neck:Click(); gear.summary.detailsButton:Click(); H.settle()
assert(neck.gearData.gearRated and ui.selectedItemData == neck.gearData)
local why = visibleDetails()
has(why,"Survivability best owned"); has(why,"Threat best owned")
has(why,"Level 55 Guide · Tied for 9th of 1086"); has(why,"67% of the top item's score")
lacks(why,"Pre-Raid"); lacks(why,"Not ranked"); lacks(why,"How to get it")
has(gear.summary.rating:GetText(),"Level 55 Guide · Tied for 9th")
has(neck.label.displayedText, "Best owned"); assert(not neck.label.isTruncated)
has(gear.preview.score:GetText(), "Guide reference · ")
local builds = ui:GetPerformanceStats().detailsBuilds
local prepared = gear.ratingRequest
H.fireEvent("PLAYER_EQUIPMENT_CHANGED", 2)
H.fireEvent("BAG_UPDATE_DELAYED")
for i=1,30 do
    H.now = H.now + 1/60; H.tick()
    assert(visibleDetails() == why and ui.selectedItemData == neck.gearData)
    assert(ui:GetPerformanceStats().detailsBuilds == builds)
end
local getInstant = GetItemInfoInstant
GetItemInfoInstant = function(item)
    if item == 117 or item == "item:117" then return 117, "Consumable", "Food", "" end
    return getInstant(item)
end
H.itemNames[117] = "Tough Jerky"
C_Container = {GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end,
    GetContainerItemID = function() return 117 end, GetContainerItemLink = function() return "item:117" end}
H.fireEvent("BAG_UPDATE_DELAYED"); H.settle()
assert(ui.currentOwned[117] == "bag" and gear.ratingRequest == prepared)
assert(ui:GetPerformanceStats().detailsBuilds == builds and visibleDetails() == why)
ui:SetInspectorVisible(false); H.settle()
hands:Click(); gear.summary.detailsButton:Click()
has(visibleDetails(),"Bank upgrade\nTemplar Gauntlets of the Defender")
has(visibleDetails(),"vs Equipped\nVice Grips of the Defender\n+6.1 points")
has(visibleDetails(),"Threat best owned")
assert(not hands.label.isTruncated and hands.label.displayedText == "Bank upgrade")
-- Select another slot while the new bank snapshot is prepared off screen.
ui:SetInspectorVisible(false); H.settle()
bank.links, bank.locations = {}, {}
H.fireEvent("BAG_UPDATE_DELAYED")
hands:Click(); gear.summary.detailsButton:Click()
ui:SetInspectorVisible(false); neck:Click(); gear.summary.detailsButton:Click()
H.settle()
assert(ui.selectedItemData == neck.gearData)
has(visibleDetails(),"Survivability best owned"); lacks(visibleDetails(),"Vice Grips"); lacks(visibleDetails(),"Templar")
''', setup=setup)

    def test_documented_auction_house_targets_follow_the_players_market(self):
        self.lua_run(r'''
level, worn = 51, 6686
addon:RefreshTooltipPlayerContext()
addon:SetSelectedLevelingLevel(51, true)
local region, faction = 3, "Alliance"
GetRealmName = function() return "Normal" end
GetCurrentRegion = function() return region end
UnitFactionGroup = function() return faction end
ui:GetFilters("Gear Guide").slots = {Head = true}
local score = rating.GetOwnedOpportunity
function rating:GetOwnedOpportunity(context, item, ...)
    if item.id == 10574 or item.id == 282049 then return {delta = 20, roleDelta = 20, roleDisplaced = 10} end
    return score(self, context, item, ...)
end
ui:Open(); H.settle()
local function head() return ui.renderModel.guideSlots.Head end
local function guise()
    local bucket = head().market
    return bucket and bucket.rows[bucket.positions["282049"]]
end
local row = assert(guise())
assert(not head().positions["282049"] and row.targetVerdict.reference and not row.targetVerdict.swap)
assert(compareGuideRow(row).gain > 0)
local shroud = assert(head().rows[head().positions["10574"]])
assert(shroud.matched_access_option.source.zone == "Razorfen Downs")
assert(not head().market.positions["10574"])
assert(ui:GetSourceNextStep(row) == "Check AH")
assert(row.matched_access_option.source.market_observation.market == "forever/normal/alliance/eu")
assert(not addon:IsGuideMarketRoute(row.matched_access_option, "forever/normal/horde/eu"))
assert(not addon:IsGuideMarketRoute({source_type = "trade", is_inferred_trade_option = true,
    source = row.matched_access_option.source}))
region = 1
ui:Invalidate("query", "market"); ui:ScheduleRefresh(); H.settle()
applyListUpdate()
assert(not guise())
ui:SetFilter("slots", {Back = true}); H.settle()
ui:SetFilter("search", "item:1930"); H.settle()
local back = ui.renderModel.guideSlots.Back
local cloak = assert(back.rows[back.positions["1930"]])
assert(cloak.matched_access_option.source_type == "drop")
assert(not back.market or not back.market.positions["1930"])
local buying
for _, evaluation in ipairs(ui:GetAccessEvaluation(cloak).options) do
    if evaluation.option.source_type == "trade" then buying = evaluation.option end
end
assert(addon:IsGuideMarketRoute(buying, "forever/normal/alliance/us"))
ui:SetFilter("search", ""); H.settle()
ui:SetFilter("sourceTypes", {trade = true}); H.settle()
local market = ui.renderModel.guideSlots.Back.market
assert(market and #market.rows > 0)
for _, pick in ipairs(market.rows) do assert(addon:IsGuideMarketRoute(pick.matched_access_option, "forever/normal/alliance/us")) end
ui:SetFilter("search", "item:1930"); H.settle()
local searched = ui.renderModel.guideSlots.Back.rows[1]
assert(searched.item_id == 1930 and addon:IsGuideMarketRoute(searched.matched_access_option, "forever/normal/alliance/us"))
''')

    def test_packed_benchmark_and_effect_language_cover_all_profiles(self):
        self.lua_run(r'''
local checked = 0
for key, profile in pairs(BigBiSListData.stat_rank.profiles) do
    local class, spec = key:match("^([^/]+)/(.+)$")
    local preset = addon.ForeverScoring:GetPreset(class, spec, "leveling")
    local _, actor = next(preset.personas)
    local context = assert(rating:GetGuideContext(class, spec, "LEVELING", 51, actor[1], actor[2]))
    local read = assert(rating:GetPackedScoredChoices(context, "Ring"))
    local previous = math.huge
    for _ = 1, 3 do
        local choice = assert(read())
        local entry = assert(rating:GetPackedGuideEntry(context, "Ring", choice.item.key))
        assert(choice.score == entry.score and choice.score <= previous and not choice.item.excluded)
        previous = choice.score
    end
    local aoe = {effects = {"Use: Deals Fire damage to all enemies in front of you."}}
    assert(rating:GetGearPurpose(context, aoe) == "AoE")
    local proc = {effects = {"Chance on hit: Grants an extra attack."}}
    assert(rating:GetGearPurpose(context, proc) == (profile.role == "tank" and "Threat" or "DPS"))
    checked = checked + 1
end
assert(checked == 28)
''')

    def test_waiting_on_an_equipped_or_banked_item_retries_that_item(self):
        self.lua_run(r'''
level = 51
addon:RefreshTooltipPlayerContext()
addon:SetSelectedLevelingLevel(51, true)
ui:GetFilters("Gear Guide").slots = {Head = true}
local id, name = 901077, "Late helm"
local ready, waiting, requested = false, nil, 0
local originalInfo, originalInstant = GetItemInfo, GetItemInfoInstant
local function itemID(value) return tonumber(value) or tonumber(tostring(value):match("item:(%d+)")) end
GetItemInfo = function(value)
    if itemID(value) ~= id then return originalInfo(value) end
    if ready then return name, "item:" .. id, 3, 51, 42, "Armor", "Plate", 1, "INVTYPE_HEAD", "icon" end
end
GetItemInfoInstant = function(value)
    if itemID(value) == id then return id, "Armor", "Plate", "INVTYPE_HEAD", "icon", 4, 4 end
    return originalInstant(value)
end
C_Item = {
    IsItemDataCachedByID = function(item) return item ~= id or ready end,
    GetItemStats = function(link) if itemID(link) == id and ready then return {ITEM_MOD_STRENGTH_SHORT = 1, RESISTANCE0_NAME = 300} end end,
}
Item = {CreateFromItemID = function(_, item)
    assert(item == id)
    requested = requested + 1
    return {ContinueOnItemLoad = function(_, callback) waiting = callback end}
end}
local bank = addon:GetCharacterDB().bankCache
bank.scanned, bank.links, bank.locations = true, {"item:" .. id}, {"bank:1"}
addon:InitUIEvents()
ui:Open(); H.settle()
local function head() return ui.renderModel.guideSlots.Head end
local function reference()
    local row = assert(head().rows[head().positions["9479"]], "Waiting gear hid the packaged helm")
    assert(row.targetVerdict.reference and not row.targetVerdict.swap)
    return row
end
assert(requested == 1)
local before = compareGuideRow(reference())
assert(before.pending[id] and before.detail:find("Can't compare ", 1, true))
ready = true; waiting(); H.fireEvent("ITEM_DATA_LOAD_RESULT", id, true); H.settle()
applyListUpdate()
local after = compareGuideRow(reference())
assert(not (after.pending and after.pending[id]), "A completed item event left its comparison pending")
bank.links, worn, id, ready = {}, 901078, 901078, false
local events = addon.uiEventFrame
events:GetScript("OnEvent")(events, "PLAYER_EQUIPMENT_CHANGED", 1); H.settle()
applyListUpdate()
assert(requested == 2)
before = compareGuideRow(reference())
assert(before.pending[id] and before.detail:find("Can't compare ", 1, true))
ready = true; waiting(); H.fireEvent("ITEM_DATA_LOAD_RESULT", id, true); H.settle()
applyListUpdate()
local after = compareGuideRow(reference())
assert(not (after.pending and after.pending[id]), "A completed item event left its comparison pending")
''')

    def test_level_51_targets_and_exact_lookup_use_best_owned_helm(self):
        self.lua_run(r'''
level = 51
addon:RefreshTooltipPlayerContext()
addon:SetSelectedLevelingLevel(level, true)
ui:GetFilters("Gear Guide").slots = {Head = true}
local bag
C_Container = {
    GetContainerNumSlots = function(id) return id == 0 and bag and 1 or 0 end,
    GetContainerItemID = function(id) return id == 0 and bag end,
    GetContainerItemLink = function(id) return id == 0 and bag and "item:" .. bag end,
}
addon:InitUIEvents()
ui:Open(); H.settle()
local function head() return assert(ui.renderModel.guideSlots.Head) end
local function find(id)
    local bucket = head()
    return bucket.rows[bucket.positions[tostring(id)]]
end
local function advice(row)
    local compared = {}
    for key, value in pairs(row) do compared[key] = value end
    compared.targetVerdict, compared.preparedGearView = compareGuideRow(row), nil
    return table.concat(rating:LevelingPresentationLines(ui:GetLevelingGearView(compared, "leveling")), "\n")
end
local function lookup(value)
    ui:SetFilter("search", value); H.settle()
end
local function bagsChanged()
    local f = addon.uiEventFrame
    f:GetScript("OnEvent")(f, "BAG_UPDATE_DELAYED"); H.settle()
    applyListUpdate()
end
assert(find(9479) and find(9479).targetVerdict.reference)
for _, row in ipairs(head().rows) do assert(addon:IsGuideTargetRoute(row.matched_access_option)) end
assert(find(6686) and find(10574))
ui:SetFilter("zones", {["Scarlet Monastery"] = true}); H.settle()
local herod = assert(find(7719))
assert(herod.stat_rank.rank and math.abs(compareGuideRow(herod).gain - 6.46219) < 0.001)
assert(advice(herod):find("+6.5 points vs Gothic Plate Helmet of the Gorilla", 1, true))
ui:SetFilter("zones", {}); H.settle()
lookup("Tusken Helm")
assert(#head().rows == 1 and advice(find(6686)):find("-0.5 points vs Gothic Plate Helmet of the Gorilla", 1, true))
lookup("Guise of Battle")
assert(find(287011).lookupReason:find("Auction House", 1, true))
lookup(gothic)
assert(head().rows[1].stat_identity == "10090:0:0:0:1:12723")
lookup("")
bag = 9479; bagsChanged()
assert(find(7719) and find(9479) and find(9479).targetVerdict.reference)
lookup("item:7719")
local swap = compareGuideRow(find(7719)).swap
assert(swap.delta < 0 and swap.replacements[1].name == "Embrace of the Lycan" and swap.replacements[1].state == "bag")
lookup("item:9479")
local winner = advice(find(9479))
assert(compareGuideRow(find(9479)).swap.status == "best_owned" and ui:GetRowOwnershipState(find(9479)) == "bag")
assert(not winner:find("points vs", 1, true), winner)
lookup("item:7719")
bag = nil
local bank = addon:GetCharacterDB().bankCache
bank.scanned, bank.links, bank.locations = true, {"item:9479"}, {"bank:1"}
bagsChanged()
swap = compareGuideRow(find(7719)).swap
assert(swap.delta < 0 and swap.replacements[1].name == "Embrace of the Lycan" and swap.replacements[1].state == "bank")
lookup("")
assert(find(7719).targetVerdict.reference)
ui:SetFilter("zones", {["Scarlet Monastery"] = true}); H.settle()
assert(find(7719).targetVerdict.reference)
ui:SetFilter("zones", {}); H.settle()
ui:GetViewState("Gear Guide").groupBy = "activity"
lookup("Tusken Helm")
swap = compareGuideRow(find(6686)).swap
assert(ui.renderModel.exactSearch and swap.delta < 0 and swap.replacements[1].name == "Embrace of the Lycan")
''')

    def test_random_drop_is_one_target_and_wishlist_keeps_its_roll(self):
        self.lua_run(r'''
level = 51
GetInventoryItemID = function() end
GetInventoryItemLink = function() end
addon:RefreshTooltipPlayerContext()
ui:GetFilters("Gear Guide").slots = {Head = true}
-- Give two known exact rolls the same named drop route and an empty head slot.
-- Both roll identities remain eligible when their Damage scores tie.
local keys = {}
local all = BigBiSListData.guide_index.slots.Head
local guide = rating:GetGuideContext("Paladin", "Retribution", "LEVELING", 51, "Human", "Alliance")
for ordinal, key in ipairs(all.keys) do
    local item = guide.catalog.items[key]
    if item.id == 10090 and (item.name:find("of the Gorilla", 1, true) or item.name:find("of the Bear", 1, true)) then
        keys[#keys+1] = ordinal
    end
end
assert(#keys == 2)
local page = rating.GetGuideTargetPage
function rating:GetGuideTargetPage(data, ...)
    if data.slot == "Head" then return {count = #keys, at = function(i) return keys[i] end} end
    return page(self, data, ...)
end
local get = addon.GetPackedGuideRow
function addon:GetPackedGuideRow(ctx, slot, ordinal, filters, match, at)
    if slot == "Head" and filters._guideTarget then
        local row = get(self, ctx, slot, ordinal, {}, false, at)
        local herod = get(self, ctx, slot, all.lookup["7719"], filters, true, at)
        row.acquisition_display, row.matched_access_option = herod.acquisition_display, herod.matched_access_option
        return row
    end
    return get(self, ctx, slot, ordinal, filters, match, at)
end
ui:Open(); H.settle()
local b = ui.renderModel.guideSlots.Head
assert(#b.rows == 1)
local row = b.rows[1]
assert(row.targetRoll and row.name:find(row.targetRoll, 1, true) and row.targetVerdict.reference)
assert(not row.targetVerdict.swap and compareGuideRow(row).gain > 0)
local other = all.keys[keys[1]] == row.stat_identity and all.keys[keys[2]] or all.keys[keys[1]]
ui:AddWishlist(row.item_id, row)
assert(ui:IsWishlisted(row) and not ui:IsWishlisted({item_id=10090, variant_id=other}))
ui:SetFilter("search", row.item_link); H.settle()
local exact = ui.renderModel.guideSlots.Head.rows[1]
assert(exact.stat_identity == row.stat_identity and exact.stat_rank.rank == row.stat_rank.rank and ui:IsWishlisted(exact))
''')

    def test_empty_results_tiny_gains_and_reviewed_utility_loss(self):
        self.lua_run(r'''
level = 51; addon:RefreshTooltipPlayerContext()
addon:SetSelectedLevelingLevel(level, true)
ui:GetFilters("Gear Guide").slots = {Head = true}
local helm = BigBiSListData.guide_index.slots.Head.lookup["6686"]
function rating:GetGuideTargetPage() return {count = 1, at = function() return helm end} end
ui:Open(); H.settle()
local model, query = ui.renderModel, ui.renderModel.targetQuery
local packed = assert(query.slots.Head.rows[1])
assert(#query.slots.Head.rows == 1 and packed.item_id == 6686 and not query.unknown)
assert(packed.targetVerdict.reference and not packed.targetVerdict.swap)
local guide, owned, player = query.context.packagedFrom or query.context, ui.currentOwned, addon:GetTooltipPlayerContext()
local row = addon:GetPackedGuideRow(guide, "Head", helm, {}, false, 51)
local swap = {delta = 0.002}
rating.GetOwnedOpportunity = function() return swap end
local function verdict() return rating:GetGuideTargetVerdict(row, guide, player, owned) end
assert(verdict().kind == "upgrade" and verdict().gain == 0.002)
ui.lastUnfilteredGuide = nil
local function coldSlotTarget() return ui:FindBestGearGuideTarget(guide, {"Head"}, player, owned, function() end) end
assert(not coldSlotTarget(), "My Gear recommended a trip for a rounded-zero gain")
swap = {delta = 5}; assert(coldSlotTarget().item_id == 6686)
swap = {delta = 0}; assert(verdict().kind == "hidden")
swap = {status = "loading", blocker = {name = "Bank helm"}, pending = {[901001] = true}}
local waiting = verdict()
assert(waiting.kind == "loading" and waiting.pending[901001] and waiting.detail == "Can't compare Bank helm yet")
swap = {delta = 0.3, conditional = true}
assert(verdict().kind == "situational" and not verdict().gain)
local index = BigBiSListData.guide_index.slots.Trinket.lookup["744"]
row = addon:GetPackedGuideRow(guide, "Trinket", index, {}, false, 51)
swap = {delta = -4, slot = "Trinket", replacements = {{name = "Owned trinket"}}, definition = {label = "Trinket"}}
row.targetVerdict = verdict()
assert(row.targetVerdict.kind == "utility" and not row.targetVerdict.gain)
local view = ui:GetLevelingGearView(row, "leveling")
assert(view.today == "AoE" and view.comparisonDetail:find("On-use fire damage", 1, true))
assert(view.evidence:find("-4.0 points vs Owned trinket", 1, true))
''')

    def test_leveling_routes_keep_packaged_membership_when_comparison_changes(self):
        self.lua_run(r'''
level = 51; addon:RefreshTooltipPlayerContext()
addon:SetSelectedLevelingLevel(51, true)
ui:GetFilters("Gear Guide").slots = {Head = true}
local examples = {[9479]={gain=12, gate=43}, [7719]={gain=11, gate=35}, [10763]={gain=11, gate=45}}
local ids = {9479, 7719, 10763}
local indices = BigBiSListData.guide_index.slots.Head.lookup
function rating:GetGuideTargetPage() return {count=#ids, at=function(i) return indices[tostring(ids[i])] end} end
local original, verdict = addon.GetPackedGuideRow, rating.GetGuideTargetVerdict
function addon:GetPackedGuideRow(...)
    local row = original(self, ...)
    local example = row and examples[row.item_id]
    if example then
        local option = row.matched_access_option
        row.acquisition_display.activity_zone = "Same dungeon"
        row.acquisition_display.testGate = example.gate
        assert(option.source_type == "drop")
    end
    return row
end
local gate = addon.GetLevelingSourceGate
function addon:GetLevelingSourceGate(display)
    if display and display.testGate then return display.testGate end
    return gate(self, display)
end
function rating:GetGuideTargetVerdict(row, ...)
    local value = verdict(self, row, ...)
    local example = examples[row.item_id]
    if example then value.gain, value.kind, value.purpose, value.meaningful = example.gain, "upgrade", nil, true end
    return value
end
ui:Open(); H.settle()
local function picks()
    local bucket = ui.renderModel.guideSlots.Head
    assert(#bucket.rows == #ids)
    for _, id in ipairs(ids) do
        local row = assert(bucket.rows[bucket.positions[tostring(id)]])
        assert(row.targetVerdict.reference and not row.targetVerdict.swap
            and row.acquisition_display.activity_zone == "Same dungeon"
            and addon:GetLevelingSourceGate(row.acquisition_display) == examples[id].gate)
    end
    return bucket.rows[bucket.positions["10763"]]
end
assert(compareGuideRow(picks()).gain == 11)
examples[10763].gain = 12
ui:Invalidate("query", "equal dungeon rewards"); ui:Refresh(); H.settle()
assert(compareGuideRow(picks()).gain == 12)
''')

    def test_packaged_leveling_rows_keep_both_purpose_winners(self):
        self.lua_run(r'''
level = 51; addon:RefreshTooltipPlayerContext()
addon:SetSelectedLevelingLevel(51, true)
ui:GetFilters("Gear Guide").slots = {Head = true}
local examples = {[9479]={100,1}, [7719]={1,100}, [10763]={1,1}}
local ids = {9479,7719,10763}
local indices = BigBiSListData.guide_index.slots.Head.lookup
function rating:GetGuideTargetPage() return {count=#ids,at=function(i) return indices[tostring(ids[i])] end} end
local original = addon.GetPackedGuideRow
function addon:GetPackedGuideRow(...)
    local row = original(self,...)
    if row and examples[row.item_id] then
        row.acquisition_display.activity_zone = "Same dungeon"
        row.acquisition_display.testGate = 40
        assert(row.matched_access_option.source_type == "drop")
    end
    return row
end
local gate = addon.GetLevelingSourceGate
function addon:GetLevelingSourceGate(display)
    if display and display.testGate then return display.testGate end
    return gate(self,display)
end
function rating:GetGuideTargetVerdict(row)
    local values = assert(examples[row.item_id])
    local purposes = {}
    for index,id in ipairs({"survival","threat"}) do
        purposes[index]={id=id,delta=values[index],result={delta=values[index],relation="upgrade"}}
    end
    return {gain=values[1],kind="upgrade",purpose="survival",meaningful=true,swap={purposes=purposes}}
end
ui:Open();H.settle()
local bucket = ui.renderModel.guideSlots.Head
for _, id in ipairs(ids) do
    local row = assert(bucket.rows[bucket.positions[tostring(id)]])
    assert(row.targetVerdict.reference and not row.targetVerdict.swap)
    local comparison = compareGuideRow(row)
    for index, purpose in ipairs(comparison.swap.purposes) do
        assert(purpose.delta == examples[id][index])
    end
end
''')

    def test_pre_raid_shortlist_compares_bonebreaker_with_the_owned_weapon(self):
        setup = SETUP.replace('local ui = H.load', 'GetBuildInfo = function() return "1.60.1", "71139" end\nlocal ui = H.load')
        self.lua_run(r'''
level = 60
local active = "Protection"
addon.DetectPlayerSpec = function() return active end
H.usePaladinReferenceTalents(active)
addon:RefreshTooltipPlayerContext()
local equipment = {[16] = 11902, [17] = 1203}
GetInventoryItemID = function(_, slot) return equipment[slot] end
GetInventoryItemLink = function(_, slot) return equipment[slot] and "item:" .. equipment[slot] end
selection.mode, selection.phase, selection.tab = "endgame", "PR", "By Slot"
ui.currentFilterPayload = {purpose = "damage", race = "Human", faction = "Alliance"}
ui.currentOwned = {equippedSlots = {MainHand = {item_id = 11902, item_link = "item:11902"},
    OffHand = {item_id = 1203, item_link = "item:1203"}}, gearCopies = {
    {item_id = 276403, item_link = "item:276403", sourceId = "0:1", state = "bag"},
    {item_id = 280056, item_link = "item:280056", sourceId = "0:2", state = "bag"},
}}
local guide = rating:GetGuideContext("Paladin", "Retribution", "PR", 60, "Human", "Alliance")
guide = assert(rating:ForPurpose(guide, "damage"))
local placement = assert(rating:GetGuideEntry(guide, "Two Hand", "276403"))
local row = {item_id = 276403, item_link = "item:276403", slot = "Two Hand", slotRank = 1, stat_rank = placement}
local preview = assert(ui:GetLevelingGearView(row, "phase"))
assert(preview.swap.referenceMissing=="Retribution" and not preview.swap.delta and preview.today=="Need Retribution gear")
assert(preview.comparisonDetail:find("No verified Retribution gear set",1,true))
-- A complete set still needs to fit the selected profile.
local original=ui.currentOwned
ui.currentOwned={equippedSlots={},gearCopies=original.gearCopies}
local suit={20521,12103,14552,false,278207,13142,11927,13402,13211,13162,278269,278311,270275,270276,17078,11902,1203,23203}
for _,def in ipairs(addon:GetEquipmentSlotDefinitions()) do
    local id=suit[def.inventorySlotId]
    equipment[def.inventorySlotId]=id
    ui.currentOwned.equippedSlots[def.key]={item_id=id,item_link="item:"..id,
        slotId=def.inventorySlotId,guid="worn-"..def.key}
end
GetServerTime=function() return 1800000000 end
addon.ForeverScoring:Invalidate()
local player=addon:GetTooltipPlayerContext()
local record=assert(ui:CaptureGearReference(ui.currentOwned,player,"Retribution"))
ui:ChangeGearReference(player,"Retribution",record)
-- A complete but incompatible reference still cannot authorize the change.
local rejected=ui:GetLevelingGearView(row,"phase")
assert(rejected.swap.referenceMissing=="Retribution" and not rejected.swap.delta)
-- Preserve the old reference-weight arithmetic as a hypothetical comparison
-- with the original two occupied hand positions. Never paint it as a live gain.
local context=rating:ForPurpose(rating:GetContext("Paladin","Retribution","PR",60,original),"damage",false)
local item=rating:GetRowItem(row)
local candidate={facts=item,key=item.key,item_link=row.item_link,entry={item_id=item.id}}
local simulated=rating:CompareTooltipItem(context,candidate,false,nil,false,{live=false,lookahead=true,skipPlacement=true})
local view={comparisonBasis="owned",swap=simulated}
local widgets, swap = addon.Widgets, view.swap
local _, _, primary = widgets:PurposeRows(swap, view)
assert(primary.result == swap and primary.verdict == "Possible downgrade",
    string.format("%s / %s / %s", tostring(primary.verdict), tostring(swap and swap.delta), tostring(swap and swap.attackUncertainty)))
assert(swap.ownership == "bag" and swap.replacements[1].name == "Flameslash Crescent")
local trace = swap.comparisonTrace
assert(trace.reference == "owned" and trace.context.purpose.id == "damage" and not trace.context.activeBuild)
assert(math.abs(swap.delta + 106.44384621) < .001, tostring(swap.delta))
assert(swap.equippedComparison.delta > 0 and #swap.equippedComparison.replacements == 2)
rating:GetSwapExplanation(swap)
local evidence = table.concat(widgets:PurposeExplanationLines(primary), "\n")
assert(evidence:find("vs Best owned\nFlameslash Crescent (bags)\n-106.4 points", 1, true), evidence)
local mainHand, offHand = rating:GetPublishedFacts("11902"), rating:GetPublishedFacts("1203")
assert(not evidence:find("vs Equipped", 1, true), evidence)
local equip = table.concat(widgets:SwapExplanationLines(swap.equippedComparison, "equipped", true), "\n")
assert(equip:find("vs Equipped\n" .. mainHand.name .. "\n" .. offHand.name .. "\n+135.3 points", 1, true), equip)
assert(row.stat_rank == placement and row.slotRank == 1)

active = "Retribution"
H.usePaladinReferenceTalents(active)
addon.ForeverScoring:Invalidate()
addon:RefreshTooltipPlayerContext()
local activeSwap = assert(ui:GetLevelingGearView(row, "phase").swap)
assert(activeSwap.basis == "active" and activeSwap.comparisonTrace.context.activeBuild,
    "The selected purpose skipped the active build")
assert(activeSwap.replacements[1].name == "Flameslash Crescent")

local pending = {equippedSlots = ui.currentOwned.equippedSlots, equippedOnly = true}
ui.currentOwned = pending
local waiting = ui:GetLevelingGearView(row, "phase")
assert(waiting.swap.status == "loading" and not waiting.swap.delta, "Only equipped facts were available")
''', setup=setup)

    def test_leveling_activities_count_guide_candidates_without_personal_recommendations(self):
        self.lua_run(r'''
level = 51; addon:RefreshTooltipPlayerContext()
addon:SetSelectedLevelingLevel(level, true)
ui:GetFilters("Gear Guide").slots = {Head = true}
ui:GetViewState("Gear Guide").groupBy = "activity"
ui:Open(); H.settle()
local function overview(sort)
    ui:SelectSort(sort); H.settle()
    local actions = {}
    for _, e in ipairs(ui.renderModel.entries) do
        if e.activityName then
            actions[#actions + 1] = e
        end
    end
    assert(#actions > 0)
    for _, action in ipairs(actions) do
        local route = assert(ui.renderModel.guideActivities.byName[action.activityName])
        assert(route.itemCount > 0 and #route.rows > 0)
        local total = ui.renderModel.guideActivities.batch.totals[route]
        assert(total.upgrades == 0 and total.bestGain == 0 and total.unconfirmed)
        assert(not action.detail:find("upgrade option", 1, true))
        for _, row in ipairs(route.rows) do
            assert(row.targetVerdict.reference and not row.targetVerdict.swap)
        end
    end
    return actions
end
local largest = overview("most_loot")[1]
local byName = ui.renderModel.guideActivities.byName
for _, activity in pairs(byName) do assert(activity.itemCount <= byName[largest.activityName].itemCount) end
local scarlet, zul = assert(byName["Scarlet Monastery"]), assert(byName["Zul'Farrak"])
local herod = assert(scarlet.rows[scarlet.positions["7719"]])
assert(math.abs(compareGuideRow(herod).gain - 6.46219) < .001)
local embrace = assert(zul.rows[zul.positions["9479"]])
local comparison = compareGuideRow(embrace)
assert(comparison.kind == "situational" and comparison.swap.delta > 0)
assert(#overview("best_upgrade") == #overview("most_upgrades"))
''')

    def test_preview_sources_and_conditional_outcomes(self):
        self.lua_run(r'''
level = 51; addon:RefreshTooltipPlayerContext()
ui:GetFilters("Gear Guide").slots = {Head = true}
ui:Open(); H.settle()
local function herod()
    local b = ui.renderModel.guideSlots.Head
    return assert(b.rows[b.positions["7719"]])
end
ui:SetLevelingLevel(55); H.settle()
ui:SetFilter("search", "item:7719"); H.settle()
local row = herod()
assert(row.stat_rank.level == 55 and row.targetVerdict.reference and not row.targetVerdict.swap)
local evaluated = {}
for field, value in pairs(row) do evaluated[field] = value end
evaluated.targetVerdict, evaluated.preparedGearView = compareGuideRow(row), nil
local text = table.concat(rating:LevelingPresentationLines(ui:GetLevelingGearView(evaluated, "leveling")), "\n")
assert(evaluated.targetVerdict.swap.forecast.level == 55 and text:find("Estimated at Level 55", 1, true))
assert(not text:find("Can equip at Level 55", 1, true))
ui:SetLevelingLevel(45); H.settle()
assert(compareGuideRow(herod()).level == 51 and herod().stat_rank.level == 45)
ui:SetFilter("search", "Earthen Silk Slippers"); H.settle()
local craft = assert(ui.renderModel.guideSlots.Feet.rows[1])
assert(craft.matched_access_option.source_type == "crafted" and ui:GetSourceNextStep(craft):find("Tailoring", 1, true))
ui:SetFilter("search", "Fine Longbow"); H.settle()
local bow = assert(ui.renderModel.guideSlots.Ranged.rows[1])
assert(bow.matched_access_option.source.entity_name == "Wallace the Blind")
ui:SetFilter("search", "Tenets of the Silver Hand"); H.settle()
local selfCraft = ui.renderModel.guideSlots.Libram.rows[1]
assert(ui:GetSourceNextStep(selfCraft) == "Craft it yourself · Enchanting")
assert(not ui:GetLevelingGearView(selfCraft, "leveling").evidence, "An unscored effect has no point estimate")
ui:SetFilter("search", "Gnomish Universal Remote"); H.settle()
local remote = ui.renderModel.guideSlots.Trinket.rows[1]
assert(ui:GetSourceNextStep(remote) == "Have it crafted · Engineering · Requires Engineering (125)")
ui:SetFilter("search", "Malignant Root"); H.settle()
local token = ui.renderModel.guideSlots.Ring.rows[1]
assert(token.matched_access_option.source_type == "token_turnin" and token.acquisition_display.source_label == "Token turn-ins")
assert(ui:GetSourceNextStep(token) == "Turn in to Rethiel the Greenwarden · 1 Rotheap Innards")
local evaluate = ui.GetAccessEvaluation
function ui:GetAccessEvaluation()
    return {status="blocked", blockingRequirement={type="reputation", reputation="The Silverwing Sentinels", standing="Honored"}}
end
assert(ui:GetSourceNextStep(token):find("Honored", 1, true) and ui:GetSourceNextStep(token):find("Silverwing", 1, true))
ui.GetAccessEvaluation = evaluate
for _, kind in ipairs({"drop", "vendor", "pvp", "token_turnin", "quest", "crafted"}) do
    local route = {source_type = kind, source = {type = kind, entity_id = 81, entity_name = "Named source",
        zone = "Dungeon", profession = "Tailoring", quest_id = 22}}
    assert(addon:IsGuideTargetRoute(route))
end
assert(not addon:IsGuideTargetRoute({source_type = "world_drop", source = {entity_name = "World drop"}}))
assert(not addon:IsGuideTargetRoute({source_type = "drop", source = {entity_name = "One observed mob", zone = "Wetlands", world_drop = true}}))
assert(not addon:IsGuideTargetRoute({source_type = "trade", source = {entity_name = "Auction House"}}))
ui:SetFilter("search", ""); H.settle()
ui:SetSpec("Protection"); H.settle()
assert(not ui.renderModel.targetQuery.reference and ui.renderModel.targetQuery.context.spec == "Protection")
''')

    def test_search_can_find_future_targets_and_completed_quest_rewards(self):
        self.lua_run(r'''
level = 51; addon:RefreshTooltipPlayerContext()
addon:SetSelectedLevelingLevel(level, true)
local done = {}
C_QuestLog = {IsQuestFlaggedCompleted = function(id) return done[id] == true end,
    IsOnQuest = function() return false end}
addon:InitUIEvents()
ui:GetFilters("Gear Guide").slots = {Head = true}
ui:Open(); H.settle()
assert(not ui.renderModel.guideSlots.Head.positions["16727"])
ui:SetFilter("search", "Lightforge"); H.settle()
local b = ui.renderModel.guideSlots.Head
local helm = b.rows[b.positions["16727"]]
assert(helm and helm.guide_route_level > level and helm.targetVerdict.reference and not helm.targetVerdict.swap)
assert(compareGuideRow(helm).swap.forecast.level == helm.guide_route_level)
ui:SetFilter("slots", {Feet=true}); ui:SetFilter("search", ""); H.settle()
b = ui.renderModel.guideSlots.Feet
local suggested = assert(b.rows[b.positions["10658"]])
assert(suggested.targetVerdict.reference and not suggested.targetVerdict.swap)
local comparison = compareGuideRow(suggested)
assert(comparison.swap.status == "empty" and comparison.gain < 1)
ui:SetFilter("search", "Quagmire Galoshes"); H.settle()
local available = ui.renderModel.guideSlots.Feet.rows[1]
assert(available.item_id == 10658 and not (available.lookupReason or ""):find("Quest already completed", 1, true))
done[3370] = true
local f = addon.uiEventFrame
f:GetScript("OnEvent")(f, "QUEST_LOG_UPDATE"); H.settle()
applyListUpdate()
local known = ui.renderModel.guideSlots.Feet.rows[1]
assert(known.lookupReason:find("Quest already completed", 1, true) and known.stat_rank.rank)
''')

    def test_packed_entry_matches_the_original_scorer_and_responds_to_new_stats(self):
        self.lua_run(r'''
for _, check in ipairs({
    {"Retribution", 22, "Head"}, {"Retribution", 31, "Head"}, {"Protection", 35, "Main Hand"},
    {"Retribution", 38, "Head"}, {"Retribution", 49, "Head"}, {"Protection", 49, "Chest"}, {"Protection", 60, "Head"},
}) do
    local spec, at, slot = unpack(check)
    local guide = rating:GetGuideContext("Paladin", spec, at == 60 and "PR" or "LEVELING", at, "Human", "Alliance")
    local original = rating:GetGuidePlacement(guide, slot)
    local data = assert(rating:GetPackedGuide(guide)[slot], spec .. " " .. at .. " " .. slot)
    local seen = {}
    for position = 1, data.count do
        local ordinal = rating:GetPackedBrowseOrdinal(data, at, position)
        assert(ordinal and not seen[ordinal], "packed view contains every variant once")
        seen[ordinal] = true
    end
    for _, old in ipairs(original.rows) do
        local entry = assert(rating:GetGuideEntry(guide, slot, old.item.key), old.item.name)
        for _, field in ipairs({"score", "rank", "total", "tied", "score_percent", "provisional", "source_unknown", "conditional"}) do
            assert(entry[field] == old[field], spec .. " " .. at .. " " .. old.item.name .. " " .. field
                .. " " .. tostring(entry[field]) .. " instead of " .. tostring(old[field]))
        end
    end
end
local guide = rating:GetGuideContext("Paladin", "Retribution", "LEVELING", 49, "Human", "Alliance")
local variant = "10090:0:0:0:1:12723"
local old = assert(rating:GetGuideEntry(guide, "Head", variant))
local peerRank = assert(rating:GetGuideEntry(guide, "Head", "9479").rank)
assert(old.rank > peerRank)
local new = {}
for field, value in pairs(old.item) do new[field] = value end
new.stats = {strength = 200}
guide.catalog.observed[variant] = new
guide.catalog.changedSlots, guide.catalog.observedVersion = {Head = true}, 1
local updated = assert(rating:GetGuideEntry(guide, "Head", variant))
assert(updated.rank == 1 and updated.total == old.total and updated.score > old.score)
assert(rating:GetGuideEntry(guide, "Head", "9479").rank == peerRank + 1)
''')
