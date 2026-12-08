-- Connect the By Slot workspace, all Settings sections, and the native thumb.
return function(H, addon, ui, publications, columns, start)
    local profile = addon:GetAccountDB().profile.tooltips
    local sections = {A = "appearance", T = "tooltips", H = "hidden", G = "gearhighlights"}
    local sectionActions = {appearance = "A", tooltips = "T", hidden = "H", highlights = "G"}
    local actions = {"settings", "back", "appearance", "tooltips", "hidden", "highlights", "toggle", "bottom", "top"}
    local states = {}
    for section in pairs(sections) do
        for _, flag in ipairs({"0", "1"}) do
            states[#states + 1] = "W" .. section .. flag .. "0"
            states[#states + 1] = "S" .. section .. flag .. "0"
            if section == "T" or section == "G" then states[#states + 1] = "S" .. section .. flag .. "1" end
        end
    end
    table.sort(states)

    local function expected(source, action)
        local pane, section, enabled, scroll = source:match("^(.)(.)(.)(.)$")
        if action == "settings" then return "S" .. section .. enabled .. scroll end
        if action == "back" and pane == "S" then return "W" .. section .. enabled .. "0" end
        if sectionActions[action] and pane == "S" and (scroll == "0" or section == "T") then return "S" .. sectionActions[action] .. enabled .. "0" end
        if action == "toggle" and pane == "S" and section == "T" then
            return "ST" .. (enabled == "0" and "1" or "0") .. scroll
        end
        if pane == "S" and (section == "T" or section == "G") then
            if action == "bottom" then return "S" .. section .. enabled .. "1" end
            if action == "top" then return "S" .. section .. enabled .. "0" end
        end
    end

    local function available(frame)
        return frame and frame:IsVisible() and frame:IsEnabled() or false
    end

    local function settingsToggle(label)
        for _, row in ipairs(ui.settingsWidgetPools and ui.settingsWidgetPools.toggle or {}) do
            if row:IsVisible() and row.label:GetText() == label then return row.button end
        end
    end

    local function visibleInSettingsScroll(frame)
        if not available(frame) then return false end
        local scroll = assert(ui.settingsScroll)
        return frame:GetTop() > scroll:GetBottom() and frame:GetBottom() < scroll:GetTop()
    end

    local matched, slider
    local pin = os.getenv("BBL_FOREVER_UI_SOURCE")
    if pin then
        local env = setmetatable({GetCurrentEnvironment = function() return _G end}, {__index = _G})
        local source = pin .. "/Interface/AddOns/Blizzard_SharedXML/SecureScrollTemplates.lua"
        setfenv(assert(loadfile(source)), env)()
        matched = assert(env.UIPanelScrollBar_OnValueChanged)
    else
        matched = function(thumb, value) thumb:GetParent():SetVerticalScroll(value) end
    end

    local function model()
        local selected = ui:GetSelection().tab
        local section = "A"
        for key, name in pairs(sections) do if name == ui.settingsSection then section = key; break end end
        local shown = selected == "Settings"
        local flag = profile.enabled and "1" or "0"
        local scroll = shown and ui.settingsScroll:GetVerticalScroll() > 0 and "1" or "0"
        if shown then
            local pool = assert(ui.settingsWidgetPools)
            local nav = assert(pool.navigation[1])
            assert(ui.settingsPanel:IsVisible() and not ui.tabBar:IsVisible() and available(ui.settingsBackButton)
                and ui.settingsBackButton.label:GetText() == "Back to BiS List")
            for key, name in pairs(sections) do
                local button = assert(nav.buttons[name])
                assert(button:IsVisible() and (button.selected == true) == (section == key))
            end
            local checkbox = settingsToggle("Show Big BiS List info in item tooltips")
            assert((checkbox ~= nil) == (section == "T"))
            if checkbox then assert((checkbox:GetChecked() == true) == (flag == "1")) end
            if section == "A" then assert(settingsToggle("Show minimap button"))
            elseif section == "G" then assert(settingsToggle("Gear in bags"))
            elseif section == "H" then
                local note = assert(pool["hidden-empty"][1])
                assert(note:IsVisible() and note.label:GetText() == "No hidden items.")
            end
        else
            assert(selected == "By Slot" and ui.tabBar:IsVisible() and ui.stickyHeaderMode == "phase")
            assert(not (ui.settingsPanel and ui.settingsPanel:IsVisible()))
            assert(ui:GetViewState("By Slot").availableNow == true)
        end
        return (shown and "S" or "W") .. section .. flag .. scroll
    end

    local target, verifiedPanels = nil, 0
    local show = ui.RenderSettingsTab
    function ui:RenderSettingsTab(...)
        show(self, ...)
        if target and target:sub(1, 1) == "S" then
            assert(model() == target, "An intervening Settings draw showed a superseded section or choice")
            verifiedPanels = verifiedPanels + 1
        end
    end

    local function play(source, action)
        assert(model() == source and #H.errors == 0)
        target = expected(source, action)
        local before = #publications
        local scroll = ui.settingsScroll
        if action == "bottom" or action == "top" then
            local canScroll = scroll and scroll:IsVisible() and scroll:GetVerticalScrollRange() > 0 or false
            assert(canScroll == (target ~= nil), source .. "/" .. action .. " scrollbar availability")
            if target then
                if not slider then
                    slider = CreateFrame("Slider", nil, scroll)
                    slider:SetScript("OnValueChanged", matched)
                end
                slider:SetValue(action == "top" and 0 or scroll:GetVerticalScrollRange())
            end
        else
            local navigation = ui.settingsWidgetPools and ui.settingsWidgetPools.navigation[1]
            local control = ({settings = ui.settingsButton, back = ui.settingsBackButton,
                toggle = settingsToggle("Show Big BiS List info in item tooltips")})[action]
            if not control and navigation and sectionActions[action] then control = navigation.buttons[sections[sectionActions[action]]] end
            local canUse = (sectionActions[action] or action == "toggle") and visibleInSettingsScroll(control)
                or not (sectionActions[action] or action == "toggle") and available(control)
            assert(canUse == (target ~= nil), source .. "/" .. action .. " control availability")
            if target then control:Click() end
        end
        if target then H.settle() end
        local actual = model()
        assert(actual == (target or source), ("%s/%s saw %s, wanted %s"):format(source, action, actual, target or source))
        for index = before + 1, #publications do
            local record = publications[index]
            assert(record.mode == "phase" and record.columns == columns and record.list == "18718",
                "A Settings return changed the active By Slot table")
        end
        local destination = target
        target = nil
        return actual, destination
    end

    local function paths(source)
        local queue, routes, index = {source}, {[source] = {}}, 1
        while queue[index] do
            local from = queue[index]
            index = index + 1
            for _, action in ipairs(actions) do
                local to = expected(from, action)
                if to and not routes[to] then
                    local nextRoute = {unpack(routes[from])}
                    nextRoute[#nextRoute + 1] = action
                    routes[to], queue[#queue + 1] = nextRoute, to
                end
            end
        end
        return routes
    end

    local current = model()
    local function follow(goal)
        local route = assert(paths(current)[goal], "No Settings route to " .. goal)
        for _, action in ipairs(route) do current = play(current, action) end
        assert(current == goal)
        return table.concat(route, ",")
    end
    for _, action in ipairs(actions) do
        follow(start)
        local destination
        current, destination = play(start, action)
        print(table.concat({"model", "direct", start, action, destination or "unavailable", current}, "\t"))
    end
    for _, goal in ipairs(states) do
        follow(start)
        local route = follow(goal)
        print(table.concat({"model", "pair", start, route, goal, current}, "\t"))
    end
    print("Settings publications checked", verifiedPanels, pin and "pinned ScrollBar" or "ScrollBar contract")
end
