-- A settled workspace graph with an independent expectation for which saved
-- choice each visible button changes. Mouse actions use the packaged frames.
local archive, requested = assert(arg[1]), arg[2]
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "1.60.1", arg[3] or "71309", nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
local ui = H.loadForeverPackage(archive)
local addon = BigBiSList
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", true, false)
SlashCmdList.BIGBISLIST("")
H.settle()

local tabs = {E = {"By Slot", "Equipped", "Enhance", "Wishlist"}, L = {"Gear Guide", "Equipped", "Wishlist"}}
local states, byKey = {}, {}
local function key(mode, endgame, leveling, settings)
    return ("%s%d%d%s"):format(mode, endgame, leveling, settings and "S" or "W")
end
for _, mode in ipairs({"E", "L"}) do
    for endgame = 1, #tabs.E do
        for leveling = 1, #tabs.L do
            for _, settings in ipairs({false, true}) do
                local id = key(mode, endgame, leveling, settings)
                local state = {id = id, mode = mode, E = endgame, L = leveling, settings = settings}
                states[#states + 1], byKey[id] = state, state
            end
        end
    end
end

local byTab = {}
for mode, group in pairs(tabs) do
    byTab[mode] = {}
    for value, tab in ipairs(group) do byTab[mode][tab] = value end
end
local function observe()
    assert(#H.errors == 0 and not ui.failedRefresh, tostring(ui.failedRefresh) .. "\n" .. table.concat(H.errors, "\n"))
    local saved = addon:GetCharacterDB().selection
    local mode = saved.mode == "endgame" and "E" or "L"
    local settings = ui.settingsPanel and ui.settingsPanel:IsVisible() == true or false
    local endgame = assert(byTab.E[saved.lastTabs.endgame])
    local leveling = assert(byTab.L[saved.lastTabs.leveling])
    local id = key(mode, endgame, leveling, settings)
    local active = mode == "E" and tabs.E[endgame] or tabs.L[leveling]
    assert(saved.tab == active and ui:GetSelection().tab == (settings and "Settings" or active),
        "The visible workspace did not match the remembered tab")
    assert(ui.settingsBackButton:IsVisible() == settings and ui.contextBar:IsVisible() == not settings
        and ui.tabBar:IsVisible() == not settings, "Settings navigation controls disagree with the visible panel")
    for name, button in pairs(ui.tabButtons) do
        local visible = not settings and byTab[mode][name] ~= nil
        assert(button:IsVisible() == visible, "Unexpected tab visibility for " .. name)
        if visible then assert(button.selected == (name == active), "Incorrect selected tab for " .. name) end
    end
    return assert(byKey[id])
end

local actions = {
    {name = "endgame", mode = "E", button = ui.endgameModeButton},
    {name = "leveling", mode = "L", button = ui.levelingModeButton},
    {name = "by-slot", tab = "By Slot", button = ui.tabButtons["By Slot"]},
    {name = "gear-guide", tab = "Gear Guide", button = ui.tabButtons["Gear Guide"]},
    {name = "my-gear", tab = "Equipped", button = ui.tabButtons.Equipped},
    {name = "enhancements", tab = "Enhance", button = ui.tabButtons.Enhance},
    {name = "wishlist", tab = "Wishlist", button = ui.tabButtons.Wishlist},
    {name = "open-settings", settings = true, button = ui.settingsButton},
    {name = "back-to-workspace", settings = false, button = ui.settingsBackButton},
}
local function destination(state, action)
    if action.settings ~= nil then
        if not action.settings and not state.settings then return end
        return byKey[key(state.mode, state.E, state.L, action.settings)]
    end
    if state.settings then return end
    if action.mode then return byKey[key(action.mode, state.E, state.L, false)] end
    local selected = byTab[state.mode][action.tab]
    if not selected then return end
    return byKey[key(state.mode, state.mode == "E" and selected or state.E,
        state.mode == "L" and selected or state.L, false)]
end
local published = 0
local publish = ui.PublishGuidePage
function ui:PublishGuidePage(page)
    local prior = self.guideDisplay
    publish(self, page)
    if prior ~= self.guideDisplay and self.guideDisplay == page then
        local active = self:GetSelection().tab
        if page.model.endgameRequest then
            assert(active == "By Slot" and self.stickyHeaderMode == "phase",
                "An endgame page published into the wrong workspace or lost its table header")
        elseif page.model.targetQuery then
            assert(active == "Gear Guide", "A leveling page published into the wrong workspace")
        end
        published = published + 1
    end
end
local paneLabels = { ["By Slot"] = "BiS List", ["Gear Guide"] = "BiS List", Equipped = "My Gear", Enhance = "Enhancements", Wishlist = "Wishlist" }
local function paneMatches(goal, settled)
    local pane = tabs[goal.mode][goal[goal.mode]]
    if goal.settings then
        assert(ui.settingsPanel:IsVisible() and not ui.contentRegion:IsVisible() and (not ui.gearFrame or not ui.gearFrame:IsVisible()),
            "Settings did not retire the background workspace")
        assert(ui.settingsBackButton.label:GetText() == "Back to " .. paneLabels[pane], "Settings lost the visible return label")
        return
    end
    assert(not ui.settingsPanel or not ui.settingsPanel:IsVisible(), "A closing Settings overlay still covered the next workspace")
    if pane == "Equipped" then
        assert(ui.gearFrame and ui.gearFrame:IsVisible() and not ui.contentScroll:IsVisible(), "My Gear did not own the visible workspace")
        return
    end
    assert(not ui.gearFrame or not ui.gearFrame:IsVisible(), "A gear table displayed over the previous My Gear body")
    if not ui.contentPanel:IsVisible() then
        assert(not settled, "The settled workspace hid its gear list")
        return
    end
    if pane == "Wishlist" and not next(addon:GetCharacterDB().wishlist) then
        assert(ui.emptyLabel:IsVisible() and ui.emptyLabel:GetText() == "No saved items yet. Select a star beside an item to save it here."
            and not ui.contentListLayer:IsVisible(), "The empty Wishlist exposed old rows or lost its empty state")
        return
    end
    local model = ui.renderModel
    local view = ({["By Slot"] = "bisList", ["Gear Guide"] = "gearGuide", Enhance = "enhancements", Wishlist = "wishlist"})[pane]
    assert(model and model.viewKey == view, "The first visible " .. pane .. " frame retained another workspace's list")
    if pane == "By Slot" then
        assert(ui.stickyHeaderMode == "phase" and ui.stickyColumnHeader:IsVisible(), "The first visible BiS List frame lost its gear header")
    elseif pane == "Gear Guide" then
        assert(ui.stickyHeaderMode == "leveling" and ui.stickyColumnHeader:IsVisible(), "The first visible Guide frame lost its gear header")
    end
end
local function click(source, action, step, reporting)
    local target = destination(source, action)
    local visible = action.button:IsVisible() and action.button:IsEnabled()
    assert(visible == (target ~= nil), "Wrong action availability for " .. source.id .. "/" .. action.name)
    local wanted = target or source
    local tick, frames = H.tick, 0
    local function publication(stage, seen)
        if not reporting then return end
        local fields = {"publication", source.id, action.name, stage, wanted.id, seen.id}
        if step then fields[#fields + 1] = step end
        print(table.concat(fields, "\t"))
    end
    if visible then action.button:Click() end
    H.tick = function(...)
        local work = tick(...)
        frames = frames + 1
        local first = observe()
        assert(first == wanted, source.id .. "/" .. action.name .. " visible workspace expected " .. wanted.id .. " saw " .. first.id)
        paneMatches(wanted, false)
        publication(frames == 1 and "first" or "intervening", first)
        return work
    end
    H.now = H.now + 1 / 60
    H.settle()
    H.tick = tick
    assert(frames > 0, "The workspace action did not reach a visible frame")
    local actual = observe()
    assert(actual == wanted,
        ("Wrong result for %s/%s expected %s observed %s"):format(source.id, action.name, wanted.id, actual.id))
    paneMatches(wanted, true)
    publication("settled", actual)
    return actual, target
end
local function routesFrom(source)
    local queue, routes, head = {source}, {[source.id] = {}}, 1
    while head <= #queue do
        local current = queue[head]
        head = head + 1
        for _, action in ipairs(actions) do
            local target = destination(current, action)
            if target and not routes[target.id] then
                local path = {unpack(routes[current.id])}
                path[#path + 1] = action
                routes[target.id], queue[#queue + 1] = path, target
            end
        end
    end
    return routes
end
local routes = {}
for _, state in ipairs(states) do routes[state.id] = routesFrom(state) end
local current = observe()
local function follow(path)
    local names = {}
    for _, action in ipairs(path) do
        current = click(current, action)
        names[#names + 1] = action.name
    end
    return table.concat(names, ",")
end
local from = assert(byKey[requested] or (not requested and current), "Unknown workspace start state")
local actionNames, stateNames = {}, {}
for _, action in ipairs(actions) do actionNames[action.name] = action end
for _, state in ipairs(states) do stateNames[#stateNames + 1] = state.id end
for execution, action in ipairs(actions) do
    follow(assert(routes[current.id][from.id]))
    print(table.concat({"direct-start", from.id, action.name, execution}, "\t"))
    local target
    current, target = click(from, action, nil, true)
    print(table.concat({"model", "direct", from.id, action.name, target and target.id or "unavailable", current.id}, "\t"))
end
follow(assert(routes[current.id][from.id]))
dofile("tests/forever_transition_walk.lua")(from.id, stateNames, function(source)
    local named = {}
    for goal, route in pairs(routes[source]) do
        named[goal] = {}
        for _, action in ipairs(route) do named[goal][#named[goal] + 1] = action.name end
    end
    return named
end, function(source, action, step)
    local observed, target = click(byKey[source], actionNames[action], step, true)
    return observed.id, target.id
end)
print(("workspace publications checked: %d"):format(published))
