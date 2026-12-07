"""Player-facing contracts for the combined Forever gear browser."""

import unittest

from tests import test_forever_guide_performance as guide_tests


class ForeverBisListTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        guide_tests.ForeverGuidePerformanceTests.setUpClass()
        cls.lua = guide_tests.ForeverGuidePerformanceTests.lua

    lua_run = guide_tests.ForeverGuidePerformanceTests.lua_run

    def test_visible_item_art_completes_after_a_slot_change(self):
        setup = guide_tests.SETUP.replace("local level, worn = 49", "local level, worn = 60", 1)
        self.lua_run('dofile("tests/replay_forever_visible_rows.lua")(H, ui, addon, rating)', setup)

    def test_legacy_soulforge_has_exact_catalog_lookup_beside_the_reviewed_recommendation(self):
        setup = guide_tests.SETUP.replace("local level, worn = 49", "local level, worn = 60", 1)
        self.lua_run(r'''
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
ui:Open(); H.settle()
local function find(item)
    for _, entry in ipairs(ui.renderModel.entries) do
        if entry.data and entry.data.item_id == item then return entry.data end
    end
end
assert(not find(22093), "Unresolved old shoulders appeared with the authored recommendation")
local claim = assert(find(226969)).published_pick
assert(claim.grade == "BiS - Set" and claim.condition == "Set bonus")
ui.searchBox:SetFocus()
ui.searchBox:Insert("22093")
H.now = H.now + .2; H.settle()
local old = assert(find(22093), "Exact old item was removed from the catalog")
assert(old.catalogOnly and not old.published_pick and old.stat_identity == "22093")
assert(ui.searchBox:HasFocus())
''', setup)

    def test_legacy_gear_tabs_and_per_mode_preferences_migrate(self):
        setup = guide_tests.SETUP.split('local ui = H.load("forever", true)')[0] + '''
BigBiSListCharDB = {forever = {defaultsVersion = 19, foreverLevelingMigrated = true,
    selection = {class = "Paladin", spec = "Retribution", phase = "PR", mode = "endgame",
        tab = "Planner", lastTabs = {endgame = "Planner", leveling = "Gear Guide"}},
    viewState = {
        upgrades = {sort = "best_upgrade", groupBy = "activity", filters = {search = "Quest", slots = {Head = true}}},
        bisList = {sort = "stat_rank", groupBy = "slot", filters = {search = "Raid", binding = "BoE"}},
        gearGuide = {sort = "item", filters = {search = "Leveling"}},
    }}}
local ui = H.load("forever", false)
local addon = BigBiSList
'''
        self.lua_run(r'''
local saved = addon:GetCharacterDB()
assert(ui:GetSelection().tab == "By Slot" and not saved.viewState.upgrades)
assert(ui:GetViewState().sort == "best_upgrade" and ui:GetViewState().groupBy == "activity")
assert(ui:GetFilters().search == "Quest" and ui:GetFilters().slots.Head and ui:GetFilters().binding == "BoE")
assert(ui:GetFilters().hideWorseThanOwned == false)
assert(#ui:GetActiveTabNames() == 3 and ui:GetWorkspaceLabel() == "BiS List")
ui:SetContentMode("leveling")
assert(ui:GetSelection().tab == "Gear Guide" and ui:GetWorkspaceLabel() == "BiS List")
assert(ui:GetFilters().search == "Leveling" and ui:GetViewState().sort == "item")
ui:SetTab("Wishlist")
ui:SetTab("BiS List")
assert(ui:GetSelection().tab == "Gear Guide")
ui:SetContentMode("endgame")
ui:SetTab("My Gear")
ui:SetTab("Planner")
assert(ui:GetSelection().tab == "By Slot" and ui:GetFilters().search == "Quest")
''', setup)

    def test_search_and_display_filters_share_the_same_prepared_rows(self):
        self.lua_run(r'''
level = 60
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
addon:RefreshTooltipPlayerContext()
ui:Open(); H.settle()
local target = assert(ui.currentWorkspaceTarget)
local request = assert(target.request)
assert(request.state == "ready" and ui.renderModel.rowCount > 0)
local function rows()
    local result = {}
    ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
        if entry.data and entry.data.item_id then result[#result + 1] = entry.data end
    end)
    return result
end
local searches = 0
local search = ui.GetBrowseSearchRows
function ui:GetBrowseSearchRows(...)
    local before = target.search
    local catalog, exact = search(self, ...)
    if target.search and target.search ~= before then searches = searches + 1 end
    return catalog, exact
end
local edit = ui.searchBox
edit:SetFocus()
edit:Insert("misspelled")
H.now = H.now + .06; H.tick()
edit:HighlightText(); edit:Insert("12425")
H.now = H.now + .06; H.tick()
assert(searches == 0 and edit:HasFocus())
H.now = H.now + .061; H.tick()
H.settle()
local result = rows()
assert(searches == 1 and #result == 1 and result[1].item_id == 12425 and result[1].catalogOnly)
assert(not result[1].rank_label and not result[1].published_pick)
assert(result[1].name == "Imperial Plate Bracers" and edit:HasFocus())
ui:SetFilter("search", "")
H.settle()
local function unused() error("A settled display choice started data preparation") end
addon.GetPhaseRows = unused
rating.QueuePreparedPage = unused
ui.BuildOwnedItems = unused
addon.ForeverScoring.ScoreLoadout = unused
for _, slot in ipairs({"Head", "Wrist"}) do
    ui:SetFilter("slots", {[slot] = true})
    H.now = H.now + 1 / 60; H.tick()
    assert(ui.currentWorkspaceTarget == target and target.request == request)
    local selected = rows()
    assert(#selected > 0)
    for _, row in ipairs(selected) do assert(row.slot == slot, row.slot) end
end
ui:SelectGrouping("collapse"); H.settle()
assert(ui.currentWorkspaceTarget.request == request)
''')

    def test_worse_than_owned_keeps_mixed_purposes_builds_and_pending_results(self):
        self.lua_run(r'''
local function result(delta, status)
    return {delta = delta, status = status or "swap"}
end
local band = {ownedComparison = {purposes = {
    {id = "survival", result = result(-12.25)},
    {id = "threat", result = result(2.98)},
}}}
assert(not rating:IsWorseThanOwned(band, {purposes = {survival = true, threat = true}}))
assert(rating:IsWorseThanOwned(band, {purposes = {survival = true}}))
assert(not rating:IsWorseThanOwned(band, {purposes = {threat = true}}))
local function hidden(swap) return rating:IsWorseThanOwned({ownedComparison = swap}, {}) end
assert(hidden(result(-3)) and not hidden(result(0)) and not hidden(result(-.001)))
assert(not hidden(result(-3, "best_owned")))
assert(not hidden({delta = -1, pending = {[12425] = true}}))
assert(not hidden({delta = -3, conditional = true}))
assert(not hidden({buildOutcomes = {{result = result(-2)}, {result = result(1)}}}))
assert(hidden({buildOutcomes = {{result = result(-2)}, {result = result(-3)}}}))
assert(not rating:IsWorseThanOwned({ownedComparison = result(-3),
    published_pick = {situations = {"hit"}}}, {}))
''')

    def test_filters_follow_incoming_rows_without_replacing_preparation(self):
        self.lua_run(r'''
level = 60
addon:RefreshTooltipPlayerContext()
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
local release, reachedWrist, visits = false, false, {}
local get = addon.GetPhaseRows
function addon:GetPhaseRows(class, spec, phase, filters)
    if rating.work and rating.work.owner == "BiS List rows" then
        local slot = next(filters.slots)
        visits[slot] = (visits[slot] or 0) + 1
        if slot == "Wrist" then
            reachedWrist = true
            while not release do coroutine.yield() end
        end
    end
    return get(self, class, spec, phase, filters)
end
ui:Open()
for _ = 1, 180 do
    H.now = H.now + 1/60; H.tick()
    if reachedWrist then break end
end
assert(reachedWrist)
local target = ui.currentWorkspaceTarget
local request = target.request
assert(request.job and request.partial)
ui:SetFilter("slots", {Head = true})
H.now = H.now + 1/60; H.tick()
ui:SetFilter("slots", {Wrist = true})
H.now = H.now + 1/60; H.tick()
assert(ui.currentWorkspaceTarget == target and target.request == request)
release = true
H.settle()
assert(ui.currentWorkspaceTarget == target and target.request == request and request.state == "ready")
assert(visits.Head == 1 and visits.Wrist == 1)
assert(ui.renderModel.rowCount > 0)
ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
    if entry.data and entry.data.item_id then assert(entry.data.slot == "Wrist") end
end)
''')

    def test_slot_menu_keeps_its_native_list_through_checks_and_clear(self):
        self.lua_run(r'''
local list = CreateFrame("Frame", "DropDownList1", UIParent)
list:Hide()
local entries = {}
UIDropDownMenu_AddButton = function(info) entries[info.value] = info end
ToggleDropDownMenu = function(_, _, opener)
    if list:IsShown() and list.dropdown == opener then list:Hide(); return end
    entries = {}
    list.dropdown = opener
    UIDROPDOWNMENU_OPEN_MENU = opener
    opener.initialize(opener, 1)
    list:Show()
end
local refreshes = 0
UIDropDownMenu_Refresh = function(opener)
    assert(list:IsShown() and list.dropdown == opener)
    refreshes = refreshes + 1
end
ui:Open(); H.settle()
ui:SetFilterDrawerOpen(true); H.settle()
local menu = assert(ui.slotDropdown)
menu.clickCover:Click()
assert(list:IsShown() and entries.Head and entries.Wrist and entries.__clear)
local started = entries
local function choose(value)
    local option = assert(entries[value])
    if not option.keepShownOnClick then list:Hide() end
    option.func()
    H.settle()
    assert(list:IsShown() and entries == started and list.dropdown == menu)
end
choose("Head"); choose("Wrist")
assert(entries.Head.checked() and entries.Wrist.checked())
menu:RefreshOpenMenu()
assert(list:IsShown() and entries == started and entries.Head.checked() and entries.Wrist.checked())
choose("Head")
assert(not entries.Head.checked() and entries.Wrist.checked())
choose("__clear")
assert(not entries.Head.checked() and not entries.Wrist.checked() and refreshes >= 4)
menu.clickCover:Click()
assert(not list:IsShown())
local dismissPicker
GameMenuEscPriority = {Menu = 2}
RegisterGameMenuEscHandler = function(priority, handler)
    assert(priority == GameMenuEscPriority.Menu)
    dismissPicker = handler
end
ui.slotPickerButton:Click()
local overlay = assert(ui.slotPickerOverlay)
assert(overlay:IsShown() and overlay.popup.allButton.selected)
overlay.popup.IsMouseOver = function() return true end
H.fireEvent("GLOBAL_MOUSE_DOWN", "LeftButton")
assert(overlay:IsShown())
overlay.popup.IsMouseOver = function() return false end
H.fireEvent("GLOBAL_MOUSE_DOWN", "LeftButton")
assert(not overlay:IsShown() and not ui.slotPickerButton.selected)
ui.slotPickerButton:Click()
assert(dismissPicker() and not overlay:IsShown() and ui.frame:IsShown())
ui.slotPickerButton:Click()
ui:SetTab("Wishlist"); H.settle()
assert(not overlay:IsShown() and not dismissPicker())
''')
