-- Registered launcher clicks connect the closed window, two workspaces and Appearance.
return function(H, addon, ui, publications, columns, start)
    local launcher = assert(addon.minimapButton)
    local nav = {list = "L", gear = "G"}
    local tabs = {L = "By Slot", G = "Equipped"}
    local commands = {["settings-command"] = "settings", ["config-command"] = "config"}
    local actions = {"settings-command", "config-command", "slash", "left", "right", "list", "gear", "settings", "back", "icon"}
    local states = {}
    for _, tab in ipairs({"L", "G"}) do
        for _, pane in ipairs({"W", "S"}) do
            for _, shown in ipairs({"0", "1"}) do
                for _, icon in ipairs({"0", "1"}) do states[#states + 1] = tab .. pane .. shown .. icon end
            end
        end
    end
    table.sort(states)

    local function expected(source, action)
        local tab, pane, shown, icon = source:match("(.)(.)(.)(.)")
        if action == "slash" or action == "left" and icon == "1" then
            shown = shown == "1" and "0" or "1"
        elseif commands[action] or action == "right" and icon == "1" then
            pane, shown = "S", "1"
        elseif action == "settings" and shown == "1" then
            pane = "S"
        elseif action == "back" and shown == "1" and pane == "S" then
            pane = "W"
        elseif action == "icon" and shown == "1" and pane == "S" then
            icon = icon == "1" and "0" or "1"
        elseif nav[action] and shown == "1" and pane == "W" then
            tab = nav[action]
        else return end
        return tab .. pane .. shown .. icon
    end

    local function available(control)
        return control and control:IsVisible() and control:IsEnabled() or false
    end
    local function checkbox()
        for _, row in ipairs(ui.settingsWidgetPools and ui.settingsWidgetPools.toggle or {}) do
            if row:IsVisible() and row.label:GetText() == "Show minimap button" then return row.button end
        end
    end
    local function observe()
        assert(#H.errors == 0 and not ui.failedRefresh, table.concat(H.errors, "\n"))
        local tabName = addon:GetCharacterDB().selection.tab
        local tab = tabName == tabs.L and "L" or tabName == tabs.G and "G"
        assert(tab, "Launcher replaced the remembered workspace")
        local open = ui.frame:IsVisible()
        local settings = ui:GetSelection().tab == "Settings"
        local shown = launcher:IsVisible()
        assert(shown == (addon:GetAccountDB().profile.minimap.hide ~= true))
        if open and settings then
            local toggle = assert(checkbox(), "Appearance checkbox is missing")
            assert(ui.settingsPanel:IsVisible() and ui.settingsBackButton:IsVisible() and not ui.tabBar:IsVisible())
            assert(toggle:GetChecked() == shown, "The checkbox and minimap button disagree")
        elseif open then
            assert(ui.tabBar:IsVisible() and ui:GetSelection().tab == tabName)
            if tab == "G" then assert(ui.gearFrame:IsVisible()) end
            if tab == "L" then assert(ui.stickyHeaderMode == "phase" and ui:GetViewState(tabs.L).availableNow) end
        end
        return tab .. (settings and "S" or "W") .. (open and "1" or "0") .. (shown and "1" or "0")
    end

    local function perform(source, action)
        assert(observe() == source)
        local target = expected(source, action)
        local before = #publications
        if action == "slash" or commands[action] then
            if commands[action] then
                assert(SlashCmdList.BIGBISLIST and SLASH_BIGBISLIST1 == "/bigbis" and SLASH_BIGBISLIST2 == "/bbl")
            end
            SlashCmdList.BIGBISLIST(commands[action] or "")
        else
            local control = ({left = launcher, right = launcher, list = ui.tabButtons[tabs.L], gear = ui.tabButtons[tabs.G],
                settings = ui.settingsButton, back = ui.settingsBackButton, icon = checkbox()})[action]
            assert(available(control) == (target ~= nil), source .. "/" .. action .. " control availability")
            if target then control:Click(action == "right" and "RightButton" or "LeftButton") end
        end
        H.settle()
        local actual = observe()
        assert(actual == (target or source), ("%s/%s expected %s, saw %s"):format(source, action, target or source, actual))
        for index = before + 1, #publications do
            local page = publications[index]
            assert(page.list == "18718" and page.columns == columns and page.mode == "phase",
                "The launcher route published a different By Slot table")
            print(table.concat({"publication", source, action, index == before + 1 and "first" or "intervening",
                "phase|18718|" .. columns, page.mode .. "|" .. page.list .. "|" .. page.columns}, "\t"))
        end
        return actual, target
    end

    local function paths(source)
        local queue, routes, index = {source}, {[source] = {}}, 1
        while queue[index] do
            local from = queue[index]
            index = index + 1
            for _, action in ipairs(actions) do
                local to = expected(from, action)
                if to and not routes[to] then
                    local path = {unpack(routes[from])}
                    path[#path + 1] = action
                    routes[to], queue[#queue + 1] = path, to
                end
            end
        end
        return routes
    end

    local current = observe()
    local function route(destination)
        local sequence = assert(paths(current)[destination], "No launcher route from " .. current .. " to " .. destination)
        for _, action in ipairs(sequence) do current = perform(current, action) end
        assert(current == destination)
        return table.concat(sequence, ",")
    end
    for _, action in ipairs(actions) do
        route(start)
        local target
        current, target = perform(start, action)
        print(table.concat({"model", "direct", start, action, target or "unavailable", current}, "\t"))
    end
    for _, destination in ipairs(states) do
        route(start)
        local sequence = route(destination)
        print(table.concat({"model", "pair", start, sequence, destination, current}, "\t"))
    end
end
