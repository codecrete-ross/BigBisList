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

local tabs = {E = {"By Slot", "Equipped", "Wishlist"}, L = {"Gear Guide", "Equipped", "Wishlist"}}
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
local function click(source, action)
    local target = destination(source, action)
    local visible = action.button:IsVisible() and action.button:IsEnabled()
    assert(visible == (target ~= nil), "Wrong action availability for " .. source.id .. "/" .. action.name)
    if visible then
        action.button:Click()
        H.settle()
    end
    local actual = observe()
    assert(actual == (target or source),
        ("Wrong result for %s/%s expected %s observed %s"):format(source.id, action.name, (target or source).id, actual.id))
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
for _, action in ipairs(actions) do
    follow(assert(routes[current.id][from.id]))
    local target
    current, target = click(from, action)
    print(table.concat({"model", "direct", from.id, action.name, target and target.id or "unavailable", current.id}, "\t"))
end
for _, to in ipairs(states) do
    follow(assert(routes[current.id][from.id]))
    local sequence = follow(assert(routes[from.id][to.id]))
    assert(current == to)
    print(table.concat({"model", "pair", from.id, sequence, to.id, current.id}, "\t"))
end

print(("workspace publications checked: %d"):format(published))
