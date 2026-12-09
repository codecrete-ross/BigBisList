-- The pinned native sort menu receives input while a fresh comparison is active.
local root, source, build, phase, entry = unpack(arg)
assert(phase == "score" or phase == "save")
assert(entry == "menu" or entry == "heading")
local H = dofile("tests/lua_ui_harness.lua")
local list, _, _, menuChoice = dofile("tests/lua_dropdown_client.lua")(source)
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 56 end
local ui = H.loadForeverPackage(root)
local addon, rating = BigBiSList, BigBiSList.ForeverGearRating
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 1060, 790, false
local tab = entry == "menu" and "By Slot" or "Wishlist"
local view = ui:GetViewState(tab)
view.sort, view.sortDirection, view.availableNow = entry == "menu" and "stat_rank" or "priority", "asc", false
if entry == "heading" then addon:GetCharacterDB().wishlist["22334"] = true end
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
SlashCmdList.BIGBISLIST("")
H.settle()
if entry == "heading" then
    assert(ui.tabButtons.Wishlist:IsVisible())
    ui.tabButtons.Wishlist:Click()
    H.settle()
end
assert(ui.hasRenderedContent and ui.sortDropdown:IsVisible() and ui:GetSelection().tab == tab,
    "The named table did not expose its sort controls")

local clock, clicked, continued, afterInputExtended = 0
debugprofilestop = function() return clock end
GetCursorPosition = function() return 50, 80 end
IsMouseButtonDown = function() return false end
InCombatLockdown = function() return false end
local function chooseSort()
    clock = clock + .15
    if entry == "menu" then
        ui.sortDropdown.clickCover:Click()
        assert(list:IsVisible())
        local choice = assert(menuChoice(ui.sortDropdown, function(value) return value == "item" end))
        choice:Click()
    else
        local heading
        for _, button in ipairs(ui.stickyColumnHeader.columnButtons) do
            if button:IsVisible() and button:IsEnabled() and button.columnKey == "item" and button.sortable then
                heading = button
                break
            end
        end
        assert(heading, "Wishlist did not expose a sortable item heading"):Click()
    end
    assert(view.sort == "item" and view.sortDirection == "asc", "The selected sort was not applied")
end

local work = rating:QueueWork(1, function(step)
    local current = rating.work
    current.comparisonPhase = phase
    coroutine.yield()
    while not current.extendedComparison do
        clock = clock + .03
        step()
    end
    clock = clock + .12
    clicked = H.now
    ui:RunTimed("list sort callback", chooseSort)
    step()
    continued, afterInputExtended = H.now, current.extendedComparison == true
    clock = clock + .05
end, function() return true end)
work.stepReserveMs = .04
for _ = 1, 64 do
    H.now = H.now + 1 / 60
    H.tick()
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    if continued then break end
end
assert(clicked and continued, "The comparison never reached the controlled input")
print("protected sort", entry, phase, "input frame", clicked, "next step", continued, "extended", afterInputExtended)
assert(continued > clicked and not afterInputExtended, "The comparison spent extended time after a list sort choice")
assert(work.finished and work.state == "completed", "The comparison did not resume")
H.settle()
local display = entry == "menu" and "phase" or "wishlist"
assert(ui.stickyHeaderMode == display and view.sort == "item" and view.sortDirection == "asc")
