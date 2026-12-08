-- Revisit two packaged Gear Guide activities through grouping, Wishlist and Settings.
local root, start = assert(arg[1]), assert(arg[2])
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "1.60.1", arg[3] or "71309", nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 56 end
local ui = H.loadForeverPackage(root)
local addon = BigBiSList
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("leveling")
addon:SetSelection("Paladin", "Retribution", "LEVELING", "Gear Guide")
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 1060, 790, false
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
SlashCmdList.BIGBISLIST("")
H.settle()

local destinations = {Maraudon = "m", ["Blackrock Depths"] = "b"}
local names = {m = "Maraudon", b = "Blackrock Depths"}
local firstItems = {n = 9479, m = 17767, b = 270123}
local actions = {"guide", "wishlist", "settings", "return", "bySlot", "byActivity", "maraudon", "depths", "overview"}
local states = {}
for _, pane in ipairs({"G", "W", "S", "T"}) do
    for _, grouping in ipairs({"0", "1"}) do
        for _, selection in ipairs({"n", "m", "b"}) do states[#states + 1] = pane .. grouping .. selection end
    end
end

local function expected(source, action)
    local pane, grouping, selection = source:match("(.)(.)(.)")
    if action == "settings" then
        return (pane == "G" and "S" or pane == "W" and "T" or pane) .. grouping .. selection
    end
    if action == "return" and (pane == "S" or pane == "T") then
        return (pane == "S" and "G" or "W") .. grouping .. selection
    end
    if action == "guide" then
        if pane == "G" then return "G" .. grouping .. (grouping == "1" and "n" or selection) end
        if pane == "W" then return "G" .. grouping .. selection end
    end
    if action == "wishlist" and (pane == "G" or pane == "W") then return "W" .. grouping .. selection end
    if pane ~= "G" then return end
    if action == "bySlot" then return "G0" .. selection end
    if action == "byActivity" then return "G1" .. selection end
    if grouping == "1" then
        if selection == "n" and action == "maraudon" then return "G1m" end
        if selection == "n" and action == "depths" then return "G1b" end
        if selection ~= "n" and action == "overview" then return "G1n" end
    end
end

local function checkModel(grouping, selection)
    local model = assert(ui.renderModel)
    assert(model.viewKey == "gearGuide", "A publication replaced Gear Guide with another view")
    local actionsBeforeRows, startItem = {}, nil
    for _, entry in ipairs(model.entries) do
        if entry.activityName then actionsBeforeRows[entry.activityName] = true end
    end
    ui:VisitListEntries(model, 0, math.huge, function(entry)
        if entry.kind == "row" and entry.data then startItem = entry.data.item_id; return false end
    end)
    if grouping == "1" and selection == "n" then
        assert(ui.stickyHeaderMode == nil and startItem == nil and actionsBeforeRows.Maraudon
            and actionsBeforeRows["Blackrock Depths"], "Activity overview lost a destination or inherited item rows")
    else
        local expectedItem = firstItems[grouping == "1" and selection or "n"]
        assert(ui.stickyHeaderMode == "leveling" and startItem == expectedItem and not next(actionsBeforeRows),
            ("Activity table expected leading item %s and saw %s"):format(expectedItem, tostring(startItem)))
    end
end

local function observe()
    local tab = addon:GetCharacterDB().selection.tab
    assert(tab == "Gear Guide" or tab == "Wishlist")
    local settings = ui.settingsSelection ~= nil
    local pane = settings and (tab == "Gear Guide" and "S" or "T") or (tab == "Gear Guide" and "G" or "W")
    local grouping = ui:GetViewState("Gear Guide").groupBy == "activity" and "1" or "0"
    local selection = ui.levelingActivity and assert(destinations[ui.levelingActivity], "Unexpected activity") or "n"
    if settings then assert(ui.settingsPanel:IsVisible() and not ui.tabBar:IsVisible()) end
    if pane == "G" then
        checkModel(grouping, selection)
        local bar = ui.levelingActivityBar
        assert(bar:IsVisible() == (grouping == "1" and selection ~= "n"))
        if bar:IsVisible() then assert(bar.title:GetText() == names[selection] and bar.back:IsVisible()) end
    end
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    return pane .. grouping .. selection
end

local target, publications = nil, 0
local render = ui.RenderListModel
function ui:RenderListModel(model)
    local before = self.renderModelSerial
    render(self, model)
    if self.renderModelSerial ~= before and target and target:sub(1, 1) == "G" and self:GetViewKey() == "gearGuide" then
        checkModel(target:sub(2, 2), target:sub(3, 3))
        publications = publications + 1
    end
end
local function available(frame)
    return frame and frame:IsVisible() and frame:IsEnabled() or false
end
local function card(name)
    for _, frame in ipairs(ui.activeRenderFrames) do
        local entry = frame.__bigBisBoundRenderEntry
        if entry and entry.activityName == name and available(frame) then return frame end
    end
end
local function choose(value)
    local add, callback = UIDropDownMenu_AddButton, nil
    UIDropDownMenu_AddButton = function(info)
        if info.value == value and not info.disabled then callback = info.func end
        return add(info)
    end
    ui.groupDropdown.clickCover:Click()
    UIDropDownMenu_AddButton = add
    assert(callback, "Expected grouping menu choice " .. value)()
end
local function perform(source, action)
    assert(observe() == source)
    local goal = expected(source, action)
    target = goal
    local controls = {guide = ui.tabButtons["Gear Guide"], wishlist = ui.tabButtons.Wishlist, settings = ui.settingsButton,
        ["return"] = ui.settingsBackButton, maraudon = card("Maraudon"), depths = card("Blackrock Depths"),
        overview = ui.levelingActivityBar.back}
    if action == "bySlot" or action == "byActivity" then
        if goal then
            assert(available(ui.groupDropdown.clickCover))
            choose(action == "bySlot" and "slot" or "activity")
        else assert(ui:GetViewKey() ~= "gearGuide") end
    else
        local control = controls[action]
        assert(available(control) == (goal ~= nil), source .. "/" .. action .. " control availability")
        if goal then control:Click() end
    end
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
print("Activity publications", start, publications)
