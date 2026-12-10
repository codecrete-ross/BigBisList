-- Use the real leveling row, pinned dropdown click and the Compare Back control.
local runtime, dropdown, event, build = assert(arg[1]), assert(arg[2]), assert(arg[3]), assert(arg[4])
local H = dofile("tests/lua_ui_harness.lua")
local menu, choices = dofile("tests/lua_dropdown_client.lua")(dropdown, event)
local worn = dofile("tests/fixtures/forever_ret59_gear.lua").equipment

GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 59 end
GetInventoryItemID = function(_, slot) return worn[slot] and worn[slot].id end
GetInventoryItemLink = function(_, slot) return worn[slot] and worn[slot].link end

local ui = H.loadForeverPackage(runtime)
local addon = BigBiSList
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("leveling")
addon:SetSelection("Paladin", "Retribution", "LEVELING", "Gear Guide")
addon:SetSelectedLevelingLevel(59, true)
ui:GetFilters("Gear Guide").slots = {Head = true}
ui:GetViewState("Gear Guide").groupBy = "slot"
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 1280, 740, false
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)

local function visibleRows()
    local rows, candidate = {}, nil
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        local row = frame.boundData
        if frame:IsVisible() and ui:IsCurrentRenderFrame(frame) and row and row.item_id then
            assert(frame.boundMode == "leveling" and row.slot == "Head", "The Guide exposed an unexpected gear row")
            rows[#rows + 1] = ui:GetRowKey(row, frame.boundMode)
            candidate = candidate or frame
        end
    end
    return table.concat(rows, ","), candidate
end

local function nextFrame()
    H.now = H.now + 1 / 60
    H.tick()
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
end

SlashCmdList.BIGBISLIST("")
H.settle()
local expected, row = visibleRows()
assert(row and expected ~= "", "The fixture requires a realized leveling Head row")
local id = row.boundData.item_id
assert(id == 22091, "The level-59 Head fixture lost its known row")
local scroll = ui.contentScroll:GetVerticalScroll()
print("guide", expected, scroll, id)
row:GetScript("OnMouseUp")(row, "RightButton")
if arg[5] == "hide-first" then
    local query = assert(ui.currentWorkspaceTarget.request)
    local hide = assert(choices["Hide item"])
    assert(menu:IsVisible() and hide:IsVisible() and hide:IsEnabled(), "The Guide menu omitted Hide item")
    hide:Click("LeftButton")
    local function visible()
        for _, frame in ipairs(ui.activeRenderFrames) do
            if frame:IsVisible() and ui:IsCurrentRenderFrame(frame) and frame.boundData and frame.boundData.item_id == id then
                return true
            end
        end
        return false
    end
    nextFrame()
    assert(addon:GetCharacterDB().ignoredItems[tostring(id)] and not visible() and ui.undoButton:IsVisible()
        and ui.currentWorkspaceTarget.request == query, "The Guide first Hide item draw lost its prepared page")
    H.settle()
    ui.undoButton:Click()
    nextFrame()
    assert(not addon:GetCharacterDB().ignoredItems[tostring(id)] and visible()
        and ui.currentWorkspaceTarget.request == query and ui.contentScroll:GetVerticalScroll() == scroll,
        "The Guide first Undo draw lost its restored row, request or scroll")
    print("Gear Guide Hide and Undo first visible draws passed", id)
    return
end
local compare = choices["Compare slot"]
assert(menu:IsVisible() and compare and compare:IsVisible() and compare:IsEnabled(),
    "The pinned leveling row menu omitted Compare slot")
compare:Click("LeftButton")

local function compareDraw(when)
    local state = ui.slotComparison
    assert(state and state.statRank and state.slot == "Head" and state.reference.slotKey == "Head",
        "The Guide menu lost its exact Head comparison")
    assert(ui.comparisonFrame:IsVisible() and ui.comparisonBackButton:IsVisible()
        and not menu:IsVisible(), "The first available Compare draw did not take ownership")
    if state.poolJob then
        local message
        for _, frame in ipairs(ui.comparisonActiveRows or {}) do
            if frame:IsVisible() and frame.sectionText:IsVisible() then message = frame.sectionText:GetText(); break end
        end
        assert(#state.rows == 0 and message == "Comparing gear for this slot…", "Pending Compare lost its visible status")
    else
        assert(#state.rows == 49, "The settled level-59 Head comparison changed membership")
    end
    if when then print("compare", when, state.poolJob and "pending" or "ready", #state.rows) end
end

nextFrame()
compareDraw("first")
local tick = H.tick
H.tick = function()
    local activity = tick()
    compareDraw()
    return activity
end
H.settle()
H.tick = tick
compareDraw("settled")
assert(not ui.slotComparison.poolJob and #ui.slotComparison.rows > 0, "The Head comparison never produced rows")
ui.comparisonBackButton:Click("LeftButton")

local function returnDraw(when)
    local observed = visibleRows()
    assert(not ui.slotComparison and ui.tabButtons["Gear Guide"].selected and observed == expected,
        "The Guide return missed its retained rows at " .. (when or "an intervening draw"))
    assert(ui.contentScroll:GetVerticalScroll() == scroll and ui:GetFilters("Gear Guide").slots.Head,
        "The Guide return lost its selected slot or scroll")
    if when then print("guide-return", when, observed, scroll) end
end

nextFrame()
returnDraw("first")
H.tick = function()
    local activity = tick()
    returnDraw()
    return activity
end
H.settle()
H.tick = tick
returnDraw("settled")
print("passed", "pinned Gear Guide item menu and Compare Back", build)
