-- Model a screen whose constrained viewport displays only the smaller filter chip.
local root = assert(arg[1])
local H = dofile("tests/lua_ui_harness.lua")
UIParent:SetSize(396, 900)
GetBuildInfo = function() return "1.60.1", "71309", nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
local ui = H.loadForeverPackage(root)
local addon = BigBiSList
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
local filters = ui:GetFilters("By Slot")
filters.ownedState = "all"
filters.hideWorseThanOwned = false
filters.includeEarlier = false
ui:GetViewState("By Slot").availableNow = false
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
SlashCmdList.BIGBISLIST("")
H.settle()

local query = string.rep("long search", 12)
local search = ui.searchBox
search:SetFocus()
search:SetText(query)
search:GetScript("OnTextChanged")(search, true)
search:GetScript("OnEnterPressed")(search)
H.settle()
local bar = assert(ui.fixedActiveFilterBar)
assert(bar:IsVisible() and bar.overflow:IsVisible() and not bar.chipButtons[1],
    "The narrow search should appear in overflow without allocating chip 1")
assert(ui.upgradesViewButton:IsVisible() and not ui.upgradesViewButton:IsEnabled())
assert(not ui.upgradesViewButton.selected and filters.search == query)
ui:SetFilter("ownedState","missing")
H.settle()
local second = assert(bar.chipButtons[2], "Missing the smaller ownership chip")
assert(second:IsVisible() and not bar.chipButtons[1])
ui:SetFilter("ownedState","all")
H.settle()
assert(not second:IsVisible() and not second.clear.chip, "An inactive filter stayed visible")
search.clearButton:Click()
H.settle()
assert(ui.upgradesViewButton:IsEnabled())
ui.upgradesViewButton:Click()
H.settle()
assert(ui:GetViewState("By Slot").availableNow)
ui:SetFilter("search",query)
H.settle()
assert(not ui.upgradesViewButton:IsEnabled() and not ui.upgradesViewButton.selected)
assert(ui:GetViewState("By Slot").availableNow and #H.errors == 0)
print("narrow filter chip suspends Available now during search")

local requested = arg[2]
if not requested then return end
local actions = {"narrow", "wide", "search", "removeSearch", "toggleAvailable", "removeAvailable", "clearAll"}
local states = {"N00", "N01", "N10", "N11", "W00", "W01", "W10", "W11"}
local digits = {["0"] = "1", ["1"] = "0"}
local function expect(source, action)
    local width, query, availability = source:match("^(.)(.)(.)$")
    if action == "narrow" then return "N" .. query .. availability end
    if action == "wide" then return "W" .. query .. availability end
    if action == "search" and query == "0" then return width .. "1" .. availability end
    if action == "removeSearch" and query == "1" then return width .. "0" .. availability end
    if action == "toggleAvailable" and query=="0" then return width .. query .. digits[availability] end
    if action == "removeAvailable" and query=="0" and availability == "1" then return width .. query .. "0" end
    if action == "clearAll" and (query == "1" or availability == "1") then return width .. "00" end
end
local function visible(frame)
    return frame and frame:IsVisible() and frame:IsEnabled() or false
end
local function activeChip(name)
    local bar = ui.fixedActiveFilterBar
    for _, frame in pairs(bar and bar.chipButtons or {}) do
        if frame:IsVisible() and frame.clear.chip and frame.clear.chip.label == name then return frame.clear end
    end
end
local function checkStrip(width, hasQuery, isAvailable)
    isAvailable = isAvailable and not hasQuery
    local searchChip = false
    for _, frame in pairs(bar.chipButtons) do
        if frame:IsVisible() then
            local label = frame.clear.chip and frame.clear.chip.label
            assert(label == "Available now" and isAvailable or label and label:find("Search: ", 1, true) == 1 and hasQuery,
                "An inactive filter remained in the displayed strip")
            searchChip = searchChip or label:find("Search: ", 1, true) == 1
        end
    end
    assert((activeChip("Available now") ~= nil) == isAvailable)
    assert(searchChip == (hasQuery and width == "W"))
    assert((bar.overflow:IsVisible() == true) == (hasQuery and width == "N"))
    assert(visible(bar.clearButton) == (hasQuery or isAvailable))
end
local function observe()
    local width = ui.frame:GetWidth() < 600 and "N" or "W"
    local hasQuery = filters.search == query
    assert(hasQuery or not filters.search or filters.search == "", "Unexpected committed search text")
    local isAvailable = ui:GetViewState("By Slot").availableNow == true
    checkStrip(width, hasQuery, isAvailable)
    assert(ui.stickyHeaderMode == "phase" and ui:GetSelection().tab == "By Slot" and #H.errors == 0)
    return width .. (hasQuery and "1" or "0") .. (isAvailable and "1" or "0")
end
local expectedPublication, publications
local refreshStrip = ui.RefreshFixedActiveFilterBar
function ui:RefreshFixedActiveFilterBar()
    local height = refreshStrip(self)
    if expectedPublication then
        local width, query, available = expectedPublication:match("^(.)(.)(.)$")
        checkStrip(width, query == "1", available == "1")
        publications = (publications or 0) + 1
    end
    return height
end
local function play(source, action)
    assert(observe() == source)
    local goal = expect(source, action)
    expectedPublication = goal or source
    local control = ({clearAll = bar.clearButton, toggleAvailable = ui.upgradesViewButton,
        removeAvailable = activeChip("Available now"), removeSearch = search.clearButton})[action]
    if control or action == "removeAvailable" then
        assert(visible(control) == (goal ~= nil), "Wrong control availability for " .. source .. "/" .. action)
        if goal then control:Click() end
    elseif goal and action == "search" then
        search:SetFocus()
        search:SetText(query)
        search:GetScript("OnTextChanged")(search, true)
        search:GetScript("OnEnterPressed")(search)
    elseif goal then
        local narrow = action == "narrow"
        UIParent:SetSize(narrow and 396 or 1440, 900)
        ui.frame:SetSize(narrow and 372 or 1060, 650)
    end
    H.settle()
    expectedPublication = nil
    local saw = observe()
    assert(saw == (goal or source), source .. "/" .. action .. " reached " .. saw .. " instead of " .. (goal or source))
    return saw, goal
end
local function paths(from)
    local queue, route, cursor = {from}, {[from] = {}}, 1
    while queue[cursor] do
        local state = queue[cursor]
        cursor = cursor + 1
        for _, action in ipairs(actions) do
            local target = expect(state, action)
            if target and not route[target] then
                local nextRoute = {unpack(route[state])}
                nextRoute[#nextRoute + 1] = action
                route[target], queue[#queue + 1] = nextRoute, target
            end
        end
    end
    return route
end
local current = observe()
local function follow(state)
    local route = assert(paths(current)[state])
    for _, action in ipairs(route) do current = play(current, action) end
    assert(current == state)
    return table.concat(route, ",")
end
for _, action in ipairs(actions) do
    follow(requested)
    local expected
    current, expected = play(requested, action)
    print(table.concat({"model", "direct", requested, action, expected or "unavailable", current}, "\t"))
end
for _, state in ipairs(states) do
    follow(requested)
    local route = follow(state)
    print(table.concat({"model", "pair", requested, route, state, current}, "\t"))
end
print('filter strip publications', publications or 0)
