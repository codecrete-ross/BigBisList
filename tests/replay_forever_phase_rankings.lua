-- Use the stock Protection Ring list, Details disclosure, rank-cell hover
-- and Ring Compare. Expected text comes from the published Pre-Raid uses.
local runtime, start, build, mode = assert(arg[1]), assert(arg[2]), assert(arg[3]), arg[4]
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end

local ui = H.loadForeverPackage(runtime)
local addon = BigBiSList
local rankedRing, unlistedRing = 22339, 13098
local sectionKey = "item:22339:phase-matrix"
H.usePaladinReferenceTalents("Protection")
H.fireEvent("ADDON_LOADED", "BigBiSList")
-- This archived route includes packaged alternatives.
addon:GetCharacterDB().recommendationSources = {PR="combined"}
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Protection", "PR", "By Slot")
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 1160, 740, false
ui:GetFilters("By Slot").slots = {Ring = true}
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
SlashCmdList.BIGBISLIST("")
GameTooltip:Hide()
H.settle()

local labels = {"Spec", "Pre", "Protection", "Great", "Holy", "Not listed", "Retribution", "Great",
    "Selected: Pre-Raid   Live: Pre-Raid", "Guide ratings depend on their tier and setup."}
local tooltipFor = {[3]="Protection", [4]="Protection · Pre-Raid\nGreat · Ring",
    [5]="Holy", [6]="Holy · Pre-Raid\nNot listed",
    [7]="Retribution", [8]="Retribution · Pre-Raid\nGreat · Ring\nWhen you need hit"}
local states, actions = {}, {"rankedRing", "unlistedRing", "toggle", "compare", "back", "close", "leave"}
for cache in ("xy"):gmatch(".") do
    for pane in ("pbPB" .. cache:upper()):gmatch(".") do
        for flag in ("01"):gmatch(".") do states[#states + 1] = pane .. flag .. cache end
    end
    for cell = 3, 8 do states[#states + 1] = "P1" .. cell .. cache end
end
for cell = 3, 8 do
    actions[#actions + 1] = "hover" .. cell
end

local function split(state) return state:match("^(.)(.)(%d?)(.)$") end
local function nextState(from, action)
    local pane, flag, cell, cache = split(from)
    if pane == "X" or pane == "Y" then
        if action == "back" then return (pane == "X" and "P" or "B") .. flag .. cache end
        return
    end
    if action == "rankedRing" then return "P" .. flag .. cache end
    if action == "unlistedRing" then return "B" .. flag .. cache end
    if pane == "p" or pane == "b" then return end
    if action == "close" then return pane:lower() .. flag .. cache end
    if action == "compare" then
        local comparison = pane == "P" and "X" or "Y"
        return comparison .. flag .. comparison:lower()
    end
    if pane ~= "P" then return end
    if action == "toggle" then return "P" .. (flag == "0" and "1" or "0") .. cache end
    if action == "leave" and cell ~= "" then return "P1" .. cache end
    local target = action:match("^hover(%d)$")
    if flag == "1" and target and target ~= cell then return "P1" .. target .. cache end
end

local function ready(button) return button and button:IsVisible() and button:IsEnabled() or false end
local function row(id)
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        if frame:IsVisible() and ui:IsCurrentRenderFrame(frame) and frame.boundData and frame.boundData.item_id == id then
            return frame
        end
    end
end
local function section()
    for _, block in ipairs(ui.detailsWidgetPools.collapsible or {}) do
        if block:IsVisible() and block.sectionKey == sectionKey then return block end
    end
end
local function colors(actual, r, g, b, a)
    return actual and actual[1] == r and actual[2] == g and actual[3] == b and actual[4] == a
end
local witnessedCaches = setmetatable({}, {__mode = "k"})
local function displayed()
    local item = ui.selectedItemId
    local pane = item == rankedRing and "P" or item == unlistedRing and "B"
    assert(pane, "The Ring inspector published an unrelated item")
    local comparison, cache = ui.slotComparison, ui.lastRecommendedComparison
    if comparison then pane = pane == "P" and "X" or "Y"
    elseif not ui.details:IsVisible() then pane = pane:lower() end
    local pending = comparison and comparison.poolJob
    if cache and comparison and not pending and comparison.poolSignature == cache.signature then
        witnessedCaches[cache] = pane:lower()
    end
    local scope = pending and pane:lower() or cache and assert(witnessedCaches[cache], "Unexpected saved Ring Compare scope") or "n"
    local code = pane .. (ui:IsDetailsSectionExpanded(sectionKey, false) and "1" or "0")
    if GameTooltip:IsShown() then
        local block, owner = section(), GameTooltip:GetOwner()
        for index, target in pairs(block and block.matrixTargets or {}) do
            if target == owner and target:IsVisible() then return code .. index .. scope end
        end
        error("Phase rankings kept a stale tooltip after leaving its cell")
    end
    return code .. scope
end
local function check(want, settled)
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    local selected, filters = ui:GetSelection(), ui:GetFilters("By Slot")
    assert(selected.spec == "Protection" and selected.phase == "PR" and selected.tab == "By Slot" and filters.slots.Ring)
    local pane, flag, cell = split(want)
    local item = (pane:upper() == "P" or pane == "X") and rankedRing or unlistedRing
    local expanded = flag == "1"
    assert(ui.selectedItemId == item and ui:IsDetailsSectionExpanded(sectionKey, false) == expanded,
        "The Ring inspector lost its selection or disclosure")
    local spot, expectedSpot = ui.slotComparison, pane == "X" or pane == "Y"
    local details = pane == "P" or pane == "B"
    assert(ui.details:IsVisible() == details and (spot ~= nil) == expectedSpot,
        "The Ring inspector published a different surface")
    local active = section()
    assert((active ~= nil) == (pane == "P"),
        "The Ring inspector dropped published rankings or offered them for a different item")
    for _, block in ipairs(ui.detailsWidgetPools.collapsible or {}) do
        local showCells = block == active and expanded
        for index, cell in ipairs(block.matrixLabels or {}) do
            assert(cell:IsVisible() == showCells, "Phase rankings left stale cells in a closed or recycled disclosure")
            if showCells then
                assert((cell.fullText or cell:GetText()) == labels[index], "Phase rankings published a different cell "..index.." "..tostring(cell.fullText or cell:GetText()))
            end
        end
        for index, target in pairs(block.matrixTargets or {}) do
            assert(target:IsVisible() == (showCells and tooltipFor[index] ~= nil),
                "Phase rankings left a stale rank hover target")
        end
        for index, marker in pairs(block.matrixMarks or {}) do
            assert(marker:IsVisible() == (showCells and (index == 1 or index == 2)),
                "Phase rankings published the wrong set of markers")
        end
    end
    if active then
        assert(active.title:GetText() == "Phase rankings (3)" and ready(active.header)
            and ready(ui.detailsCompareButton), "The ranked ring Details controls were unavailable")
        if expanded then
            assert(#active.matrixLabels == #labels and active.matrixLabels[3]:IsVisible()
                and active.matrixTargets[8]:IsVisible(), "Phase rankings lost a published spec")
            local selectedMark, liveMark = active.matrixMarks[1], active.matrixMarks[2]
            assert(selectedMark and selectedMark:IsVisible() and selectedMark:GetHeight() == 90
                and colors(selectedMark.colorTexture, 1, .72, .22, .12)
                and liveMark and liveMark:IsVisible() and liveMark:GetHeight() == 2
                and colors(liveMark.colorTexture, .3, .75, 1, .9)
                and colors(active.matrixLabels[3].textColor, 1, .84, .4, 1)
                and colors(active.matrixLabels[5].textColor, .76, .8, .88, 1),
                "Phase rankings lost the selected or live marker")
        end
    end
    local hovered = tonumber(cell)
    if hovered then
        assert(GameTooltip:IsShown() and GameTooltip:GetOwner() == active.matrixTargets[hovered]
            and H.tooltipText(GameTooltip) == tooltipFor[hovered],
            "Phase rankings showed a different spec or authored rank tooltip "..H.tooltipText(GameTooltip))
    else
        assert(not GameTooltip:IsShown(), "Phase rankings kept a stale tooltip after leaving its cell")
    end
    local actual = displayed()
    assert(actual == want, "The Ring inspector published " .. actual .. " instead of " .. want)
    if spot then
        assert(ui.comparisonFrame:IsVisible() and spot.slot == "Ring" and spot.focusKey == tostring(item)
            and ui.comparisonBackButton.label:GetText() == "Back to Details",
            "Ring Compare left the selected item or lost its Details return")
        if spot.poolJob then
            assert(not settled and #spot.entries == 1 and spot.entries[1].kind == "empty"
                and spot.entries[1].title == "Comparing gear for this slot…",
                "Pending Ring Compare showed a stale recommendation")
            return actual .. "/pending"
        end
        local count = 0
        for _, entry in ipairs(spot.entries) do
            if entry.kind == "row" then
                assert(entry.data.slot == "Ring")
                count = count + 1
            end
        end
        assert(count > 0, "Ring Compare lost its recommendations")
    else
        assert(ui.contentRegion:IsVisible() and ui.stickyHeaderMode == "phase" and row(rankedRing) and row(unlistedRing))
    end
    return actual
end

local function clickRow(frame) frame:GetScript("OnMouseUp")(frame, "LeftButton") end
clickRow(assert(row(rankedRing), "The stock Ring viewport lost ranked ring"))
H.settle()
local current, reporting = "P0n", false
check(current, true)

local onPublication
local refreshDetails, renderCompare = ui.RefreshDetails, ui.RenderSlotComparison
function ui:RefreshDetails(...)
    local before = self.detailsRenderSignature
    refreshDetails(self, ...)
    if onPublication and self.details:IsVisible() and self.detailsRenderSignature
        and self.detailsRenderSignature ~= before then onPublication() end
end
function ui:RenderSlotComparison(...)
    local before = self.slotComparison and self.slotComparison.entries
    renderCompare(self, ...)
    if onPublication and self.comparisonFrame:IsVisible() and self.slotComparison
        and self.slotComparison.entries ~= before then onPublication() end
end

local function play(from, action, execution)
    check(from, true)
    local destination = nextState(from, action)
    local active = section()
    local _, _, pointer, cache = split(from)
    local hovered = tonumber(pointer)
    local index = tonumber(action:match("^hover(%d)$"))
    local controls = {rankedRing=row(rankedRing), unlistedRing=row(unlistedRing), toggle=active and active.header, compare=ui.detailsCompareButton,
        close=ui.detailsCloseButton, back=ui.comparisonBackButton,
        leave=hovered and active.matrixTargets[hovered]}
    local button = index and index ~= hovered and active and active.matrixTargets and active.matrixTargets[index]
        or controls[action]
    assert(ready(button) == (destination ~= nil), from .. "/" .. action .. " control availability")
    if not destination then return from end
    if hovered then
        local previous = active.matrixTargets[hovered]
        previous:GetScript("OnLeave")(previous)
        assert(not GameTooltip:IsShown(), "Phase rankings kept a stale tooltip after leaving its cell")
    end
    local compare = action == "compare" and destination:sub(-1)
    local first = compare and compare ~= cache and destination .. "/pending" or destination
    local immediate = {}
    onPublication = function() immediate[#immediate + 1] = check(destination, false) end
    if action == "rankedRing" or action == "unlistedRing" then clickRow(button)
    elseif index then
        local scroll = ui.detailsScroll
        if button:GetTop() > scroll:GetTop() or button:GetBottom() < scroll:GetBottom() then
            local _, center = scroll:GetCenter()
            local _, target = button:GetCenter()
            scroll:SetVerticalScroll(math.max(0, math.min(scroll:GetVerticalScrollRange(),
                scroll:GetVerticalScroll() + center - target)))
        end
        assert(button:GetTop() <= ui.detailsScroll:GetTop() and button:GetBottom() >= ui.detailsScroll:GetBottom(),
            "The expected phase cell is clipped in this fixture")
        button:GetScript("OnEnter")(button)
    elseif action ~= "leave" then button:Click() end

    local function record(phase, expected, result)
        if reporting then print(table.concat({"publication", from, action, phase, expected, result, execution}, "\t")) end
    end
    local last = check(destination, false)
    assert((immediate[1] or last) == first, "Ring Compare did not publish its expected first draw")
    record("first", first, immediate[1] or last)
    local published = first
    local function intervening(result)
        assert(published == result or published == destination .. "/pending",
            "Settled Ring Compare returned to a pending publication")
        record("intervening", result == destination .. "/pending" and first or destination, result)
        published = result
    end
    for index = 2, #immediate do intervening(immediate[index]) end
    if published ~= last then intervening(last) end
    onPublication = function() intervening(check(destination, false)) end
    local tick = H.tick
    function H.tick(...)
        local busy = tick(...)
        local result = check(destination, false)
        if published ~= result then intervening(result) end
        return busy
    end
    H.settle()
    H.tick = tick
    onPublication = nil
    record("settled", destination, check(destination, true))
    return destination, destination
end

local pathsFor = {}
local function paths(from)
    if pathsFor[from] then return pathsFor[from] end
    local queue, routes, index = {from}, {[from]={}}, 1
    while queue[index] do
        local here = queue[index]
        for _, action in ipairs(actions) do
            local destination = nextState(here, action)
            if destination and not routes[destination] then
                local route = {unpack(routes[here])}
                route[#route + 1] = action
                routes[destination], queue[#queue + 1] = route, destination
            end
        end
        index = index + 1
    end
    pathsFor[from] = routes
    return routes
end
local function reach(destination)
    for _, action in ipairs(assert(paths(current)[destination], destination)) do current = play(current, action) end
end
if mode == "cold" then
    reporting = true
    reach("X1x")
    reach("Y1y")
    reach("P0y")
    return
end
reach("P0x")
reporting = true
for _, action in ipairs(actions) do
    reach(start)
    local destination
    current, destination = play(start, action)
    print(table.concat({"model", "direct", start, action, destination or "unavailable", current}, "\t"))
end
if mode ~= "direct" then
    reach(start)
    dofile("tests/forever_transition_walk.lua")(start, states, paths, play)
end
