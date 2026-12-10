-- The pinned native Hide item and Undo controls interrupt an extended comparison.
local root, source, build, phase, entry, events = unpack(arg)
assert(phase == "score" or phase == "save")
assert(entry == "hide" or entry == "undo")
local H = dofile("tests/lua_ui_harness.lua")
local list, choices, mouse = dofile("tests/lua_dropdown_client.lua")(source, events)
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
local view = ui:GetViewState("By Slot")
view.sort, view.sortDirection, view.availableNow = "stat_rank", "asc", false
ui:GetFilters("By Slot").slots = {Head = true}
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
SlashCmdList.BIGBISLIST("")
H.settle()
local interested = "12640"
local function row()
    for _, frame in ipairs(ui.activeRenderFrames) do
        if frame:IsVisible() and ui:IsCurrentRenderFrame(frame) and frame.boundData
            and tostring(frame.boundData.item_id) == interested then return frame end
    end
end
local function hide()
    mouse("RightButton")
    local target = assert(row(), "The actual Lionheart row was not available")
    target:GetScript("OnMouseUp")(target, "RightButton")
    local button = assert(choices["Hide item"])
    assert(list:IsVisible() and button:IsVisible() and button:IsEnabled())
    button:Click()
    assert(not list:IsVisible())
end
if entry == "undo" then hide(); H.settle() end
local hidden = addon:GetCharacterDB().ignoredItems
assert((hidden[interested] == true) == (entry == "undo"))
local request = assert(ui.renderModel.endgameRequest)

local clock, clicked, continued, afterInputExtended = 0
debugprofilestop = function() return clock end
GetCursorPosition = function() return 50, 80 end
IsMouseButtonDown = function() return false end
InCombatLockdown = function() return false end
local function choose()
    clock = clock + .15
    if entry == "hide" then hide()
    else assert(ui.undoButton:IsVisible()); ui.undoButton:Click() end
    assert((hidden[interested] == true) == (entry == "hide"), "The native collection input changed the wrong item")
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
    ui:RunTimed("hidden collection callback", choose)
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
print("protected hidden item input", entry, phase, "input frame", clicked, "next step", continued, "extended", afterInputExtended)
assert(continued > clicked and not afterInputExtended, "The comparison spent extended time after a hidden collection input")
assert(work.finished and work.state == "completed", "The comparison did not resume")
H.settle()
assert(ui.stickyHeaderMode == "phase" and ui.renderModel.endgameRequest == request,
    "Changing Hidden Items while scoring restarted the prepared table")
assert((row() ~= nil) == (entry == "undo"), "The final gear table disagreed with the native action")
