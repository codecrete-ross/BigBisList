-- Connect the remembered Guide route to endgame availability and Settings.
local root, start = assert(arg[1]), assert(arg[2])
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "1.60.1", arg[3] or "71309", nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
-- This actor can browse endgame recommendations but cannot use personal availability.
UnitLevel = function() return 56 end
local ui = H.loadForeverPackage(root)
local addon = BigBiSList
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
-- This archived route includes packaged alternatives.
addon:GetCharacterDB().recommendationSources = {PR="combined"}
addon:SetContentMode("leveling")
addon:SetSelection("Paladin", "Retribution", "LEVELING", "Gear Guide")
local account, character = addon:GetAccountDB(), addon:GetCharacterDB()
local window = account.profile.window
window.width, window.height, window.inspectorVisible = 1060, 790, false
character.viewState.gearGuide.groupBy = "activity"
character.viewState.bisList.availableNow = false
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
if start == "cold-settings" then
    assert(not ui.frame, "Expected the first window to be unconstructed")
    SlashCmdList.BIGBISLIST("config")
    H.settle()
    assert(ui.frame:IsVisible() and ui.settingsPanel and ui.settingsPanel:IsVisible() and ui.settingsBackButton:IsVisible(),
        "The config command did not open cold Settings")
    assert(not ui.tabBar:IsVisible() and not ui.renderModel, "Gear Guide published before cold Settings")
    ui.settingsBackButton:Click()
    H.settle()
    assert(ui.tabButtons["Gear Guide"].selected and ui.renderModel.viewKey == "gearGuide"
        and addon:GetCharacterDB().selection.tab == "Gear Guide" and #H.errors == 0)
    print("The config command opened cold Settings and Back returned to Gear Guide")
    return
end
SlashCmdList.BIGBISLIST("")
H.settle()

local states, actions = {}, {"endgame", "leveling", "settings", "back", "available",
    "maraudon", "depths", "overview", "guide"}
for _, page in ipairs({"E", "G", "S", "T"}) do
    for _, filter in ipairs({"0", "1"}) do
        for _, route in ipairs({"n", "m", "b"}) do states[#states + 1] = page .. filter .. route end
    end
end
local function expected(source, action)
    local page, filter, route = source:match("(.)(.)(.)")
    local after
    if action == "settings" then after = ({E = "S", G = "T"})[page] or page
    elseif action == "back" then after = ({S = "E", T = "G"})[page]
    elseif page == "E" or page == "G" then
        if action == "endgame" then after = "E"
        elseif action == "leveling" then after = "G"
        elseif page == "E" and action == "available" then after, filter = "E", filter == "0" and "1" or "0"
        elseif page == "G" and action == "guide" then after, route = "G", "n"
        elseif page == "G" and route ~= "n" and action == "overview" then after, route = "G", "n"
        elseif page == "G" and route == "n" and action == "maraudon" then after, route = "G", "m"
        elseif page == "G" and route == "n" and action == "depths" then after, route = "G", "b" end
    end
    return after and after .. filter .. route
end

local function ready(frame)
    return frame and frame:IsVisible() and frame:IsEnabled() or false
end
local function card(name)
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        local entry = frame.__bigBisBoundRenderEntry
        if entry and entry.activityName == name and ready(frame) then return frame end
    end
end

local routeId = {Maraudon = "m", ["Blackrock Depths"] = "b"}
local guideItem = {m = 17767, b = 270123}
local function checkModel(page, filter, route, settled)
    local model = assert(ui.renderModel)
    local cards, firstItem = {}, nil
    for _, entry in ipairs(model.entries) do
        if entry.activityName then cards[entry.activityName] = true end
    end
    ui:VisitListEntries(model, 0, math.huge, function(entry)
        if entry.kind == "row" and entry.data then firstItem = entry.data.item_id; return false end
    end)
    if page == "G" then
        assert(model.viewKey == "gearGuide", "A publication replaced Gear Guide with another view")
        if route == "n" then
            assert(ui.stickyHeaderMode == nil and not firstItem and cards.Maraudon and cards["Blackrock Depths"],
                "Guide overview lost an activity or inherited gear rows")
            return "gearGuide|nil|nil|2", table.concat({model.viewKey, tostring(ui.stickyHeaderMode),
                tostring(firstItem), tostring((cards.Maraudon and 1 or 0) + (cards["Blackrock Depths"] and 1 or 0))}, "|")
        else
            assert(ui.stickyHeaderMode == "leveling" and firstItem == guideItem[route] and not next(cards),
                ("Guide route %s showed item %s instead of %d"):format(route, tostring(firstItem), guideItem[route]))
            return "gearGuide|leveling|" .. guideItem[route], table.concat({model.viewKey, ui.stickyHeaderMode, firstItem}, "|")
        end
    elseif page == "E" then
        assert(model.viewKey == "bisList" and ui.stickyHeaderMode == "phase" and not next(cards),
            "Endgame inherited an activity publication or lost its phase header")
        local status = filter == "1" and ((settled or model.complete) and "Availability is unavailable for this character."
            or "Checking available upgrades…") or ""
        assert((model.resultText or "") == status, "The endgame table reported the wrong availability outcome")
        assert(firstItem == 12640 and model.rowCount == 163, "The endgame table changed its expected recommendations")
        return "bisList|phase|12640|163|" .. status,
            table.concat({model.viewKey, ui.stickyHeaderMode, firstItem, model.rowCount, model.resultText or ""}, "|")
    end
end

local function observe()
    local selection = addon:GetCharacterDB().selection
    local settings = ui.settingsSelection ~= nil
    local page = selection.mode == "endgame" and (settings and "S" or "E") or (settings and "T" or "G")
    local filter = character.viewState.bisList.availableNow and "1" or "0"
    local route = ui.levelingActivity and assert(routeId[ui.levelingActivity], "Unexpected Guide activity") or "n"
    assert(selection.lastTabs.endgame == "By Slot" and selection.lastTabs.leveling == "Gear Guide",
        "Mode switch overwrote the remembered tab")
    assert(selection.tab == ((page == "E" or page == "S") and "By Slot" or "Gear Guide"))
    assert((ui.settingsPanel and ui.settingsPanel:IsVisible() or false) == settings
        and ui.tabBar:IsVisible() == not settings)
    if not settings then
        if page == "G" then assert(ui.levelingActivityBar:IsVisible() == (route ~= "n")) end
        checkModel(page, filter, route, true)
    end
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    return page .. filter .. route
end

local target, from, control, drawings
local publications = 0
local render = ui.RenderListModel
function ui:RenderListModel(model)
    local previous = self.renderModelSerial
    render(self, model)
    if target and self.renderModelSerial ~= previous then
        local page, filter, route = target:match("(.)(.)(.)")
        assert(page == "E" or page == "G", "A gear table published over Settings")
        local expectedPaint, observedPaint = checkModel(page, filter, route, false)
        drawings = drawings + 1
        publications = publications + 1
        print(table.concat({"publication", from, control, drawings == 1 and "first" or "intervening",
            expectedPaint, observedPaint}, "\t"))
    end
end

local function perform(source, action)
    assert(observe() == source)
    local goal = expected(source, action)
    target, from, control, drawings = goal, source, action, 0
    local controls = {endgame = ui.endgameModeButton, leveling = ui.levelingModeButton, settings = ui.settingsButton,
        back = ui.settingsBackButton, available = ui.upgradesViewButton, guide = ui.tabButtons["Gear Guide"],
        maraudon = card("Maraudon"), depths = card("Blackrock Depths"), overview = ui.levelingActivityBar.back}
    local control = controls[action]
    assert(ready(control) == (goal ~= nil), source .. "/" .. action .. " control availability")
    if goal then control:Click() end
    H.settle()
    target = nil
    local seen = observe()
    assert(seen == (goal or source), ("%s/%s reached %s instead of %s"):format(source, action, seen, goal or source))
    return seen, goal
end

local function routes(source)
    local queue, paths, index = {source}, {[source] = {}}, 1
    while queue[index] do
        local state = queue[index]
        index = index + 1
        for _, action in ipairs(actions) do
            local to = expected(state, action)
            if to and not paths[to] then
                local path = {unpack(paths[state])}
                path[#path + 1] = action
                paths[to], queue[#queue + 1] = path, to
            end
        end
    end
    return paths
end
local current = observe()
local function follow(destination)
    local sequence = assert(routes(current)[destination])
    for _, action in ipairs(sequence) do current = perform(current, action) end
    assert(current == destination)
    return table.concat(sequence, ",")
end
for _, action in ipairs(actions) do
    follow(start)
    local goal
    current, goal = perform(start, action)
    print(table.concat({"model", "direct", start, action, goal or "unavailable", current}, "\t"))
end
for _, destination in ipairs(states) do
    follow(start)
    local sequence = follow(destination)
    print(table.concat({"model", "pair", start, sequence, destination, current}, "\t"))
end
print("Activity workspace publications", start, publications)
