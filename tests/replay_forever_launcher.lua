-- The bundled minimap button and pinned chat Enter connect the closed window,
-- By Slot, My Gear and Settings > Appearance.
return function(H, addon, ui, publications, columns, start)
    local launcher = assert(addon.minimapButton)
    local pin = arg[5]
    local chat = pin and pin ~= "-" and dofile("tests/forever_native_chat.lua")(pin)
    local nav = {list = "L", gear = "G"}
    local tabs = {L = "By Slot", G = "Equipped"}
    local commands = {["settings-command"] = "settings", ["config-command"] = "config"}
    local trackPosition = #start == 5
    local positions = trackPosition and {"E", "W"} or {""}
    local dragTo = {dragEast = "E", dragWest = "W"}
    local actions = {"settings-command", "config-command", "slash", "left", "right", "list", "gear", "settings", "back", "icon"}
    if trackPosition then
        for _, action in ipairs({"dragEast", "dragWest", "hover"}) do actions[#actions + 1] = action end
    end
    local states = {}
    for _, tab in ipairs({"L", "G"}) do
        for _, pane in ipairs({"W", "S"}) do
            for _, shown in ipairs({"0", "1"}) do
                for _, icon in ipairs({"0", "1"}) do
                    for _, position in ipairs(positions) do states[#states + 1] = tab .. pane .. shown .. icon .. position end
                end
            end
        end
    end
    table.sort(states)

    local function expected(source, action)
        local tab, pane, shown, icon, position = source:match("^(.)(.)(.)(.)(.?)$")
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
        elseif dragTo[action] and icon == "1" then
            position = dragTo[action]
        elseif action ~= "hover" or icon ~= "1" then return end
        return tab .. pane .. shown .. icon .. position
    end

    local function visible(control)
        return control and control:IsVisible() or false
    end
    local function available(control)
        return visible(control) and control:IsEnabled() or false
    end
    local function checkbox()
        for _, row in ipairs(ui.settingsWidgetPools and ui.settingsWidgetPools.toggle or {}) do
            if row:IsVisible() and row.label:GetText() == "Show minimap button" then return row.button end
        end
    end
    local function emit(event)
        assert(launcher:GetScript(event), "Missing launcher " .. event)(launcher)
    end
    local function beginDrag(position)
        local previousCursor = GetCursorPosition
        local x, y = Minimap:GetCenter()
        local scale = Minimap:GetEffectiveScale()
        GetCursorPosition = function() return (x + (position == "E" and 20 or -20)) * scale, y * scale end
        emit("OnDragStart")
        return function()
            emit("OnDragStop")
            GetCursorPosition = previousCursor
            assert(not launcher:GetScript("OnUpdate") and not launcher.isMouseDown, "The stopped launcher kept consuming drag frames")
        end
    end

    if trackPosition then
        launcher.LockHighlight, launcher.UnlockHighlight = function() end, function() end
        local stop = beginDrag("E")
        emit("OnUpdate")
        stop()
    end

    local function checkGuide()
        local ids, labels = {}, {}
        for _, frame in ipairs(ui.activeRenderFrames or {}) do
            if frame:IsVisible() and frame.boundData and ui:IsCurrentRenderFrame(frame) then
                local data = frame.boundData
                ids[#ids + 1] = tostring(data.item_id)
                local color = frame.nameText.textColor
                assert(data.item_id == 18718 and frame.iconButton.icon:GetTexture() == 118718
                    and color and color[1] == 0xa3 / 255 and color[2] == 0x35 / 255 and color[3] == 0xee / 255,
                    "The launcher returned to a different By Slot item or artwork")
            end
        end
        for _, column in ipairs(ui.stickyColumnHeader.columnButtons) do
            if column:IsVisible() then labels[#labels + 1] = column.label:GetText() end
        end
        assert(table.concat(ids, ",") == "18718" and table.concat(labels, "|") == columns
            and ui.stickyHeaderMode == "phase" and ui.resultCountText:GetText() == "1 result",
            "The launcher did not draw the retained By Slot rows, header and result count")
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
            local returnLabel = tab == "L" and "Back to BiS List" or "Back to My Gear"
            assert(visible(ui.settingsPanel) and visible(ui.settingsBackButton) and not visible(ui.tabBar)
                and not visible(ui.contentPanel) and ui.settingsBackButton.label:GetText() == returnLabel,
                "Settings drew the workspace or lost its return control")
            assert(toggle:GetChecked() == shown, "The checkbox and minimap button disagree")
        elseif open then
            assert(visible(ui.tabBar) and visible(ui.contentPanel) and not visible(ui.settingsPanel)
                and ui:GetSelection().tab == tabName, "The launcher did not draw its remembered workspace")
            if tab == "G" then
                local gear = ui.gearFrame
                local head = gear and gear.slots.Head
                assert(visible(gear) and not visible(ui.contentScroll) and visible(head) and head.gearData
                    and head.gearData.item_id == 12640 and head.itemName:GetText() == "Lionheart Helm"
                    and head.iconButton.icon:GetTexture() == 112640,
                    "The launcher did not draw the equipped Lionheart Helm in My Gear")
            else
                assert(visible(ui.contentScroll) and not visible(ui.gearFrame), "The launcher mixed My Gear with By Slot")
                checkGuide()
            end
        else
            assert(not visible(ui.contentPanel) and not visible(ui.settingsPanel), "Closing the launcher left a workspace visible")
        end
        local filters, view = ui:GetFilters(tabs.L), ui:GetViewState(tabs.L)
        assert(view.availableNow and view.groupBy == "slot" and view.sort == "stat_rank" and view.sortDirection == "asc"
            and filters.ownedState == "missing" and filters.hideWorseThanOwned, "A launcher route changed the saved guide controls")
        local position = ""
        if trackPosition then
            local saved = addon:GetAccountDB().profile.minimap.minimapPos
            local _, _, _, x, y = launcher:GetPoint()
            position = saved == 0 and "E" or saved == 180 and "W"
            assert(position and math.abs(y) < .00001 and (position == "E" and x > 0 or position == "W" and x < 0),
                "The saved launcher position did not follow the visible anchor")
        end
        return tab .. (settings and "S" or "W") .. (open and "1" or "0") .. (shown and "1" or "0") .. position
    end

    local function checkTooltip(inside)
        local tooltip = LibDBIconTooltip
        if not inside then
            assert(not visible(tooltip), "The launcher tooltip remained after the pointer left")
            return
        end
        assert(visible(tooltip) and tooltip:GetOwner() == launcher, "The first hover lost the launcher tooltip")
        local text = H.tooltipText(tooltip)
        for _, instruction in ipairs({"Left-click: open or close", "Right-click: settings", "Drag: move button"}) do
            assert(text:find(instruction, 1, true), "The visible launcher hover omitted an available control: " .. instruction)
        end
    end

    local function play(source, action, execution, record)
        assert(observe() == source)
        local target = expected(source, action)
        local before, stopDrag, hovered, frames = #publications, nil, false, 0
        if action == "slash" or commands[action] then
            assert(SlashCmdList.BIGBISLIST and SLASH_BIGBISLIST1 == "/bigbis" and SLASH_BIGBISLIST2 == "/bbl")
            local command = commands[action]
            if chat then
                chat(command and ("/bbl " .. command) or "/bigbis")
            else
                SlashCmdList.BIGBISLIST(command or "")
            end
        elseif dragTo[action] or action == "hover" then
            assert(available(launcher) == (target ~= nil), source .. "/" .. action .. " launcher hit target")
            if target and dragTo[action] then stopDrag = beginDrag(dragTo[action])
            elseif target then emit("OnEnter"); hovered = true end
        else
            local control = ({left = launcher, right = launcher, list = ui.tabButtons[tabs.L], gear = ui.tabButtons[tabs.G],
                settings = ui.settingsButton, back = ui.settingsBackButton, icon = checkbox()})[action]
            assert(available(control) == (target ~= nil), source .. "/" .. action .. " control availability")
            if target then control:Click(action == "right" and "RightButton" or "LeftButton") end
        end

        local want = target or source
        local function sample(phase)
            local ok, actual = pcall(observe)
            local prefix = source .. "/" .. action .. " " .. phase .. " draw "
            assert(ok, prefix .. tostring(actual))
            assert(actual == want, prefix .. "expected " .. want .. ", saw " .. actual)
            if action == "hover" then checkTooltip(hovered and phase == "first") end
            if record then
                local fields = {"publication", source, action, phase, want, actual}
                if execution then fields[#fields + 1] = execution end
                print(table.concat(fields, "\t"))
                if action == "hover" and target then
                    print(table.concat({"launcher-tooltip", source, phase, hovered and "shown" or "hidden"}, "\t"))
                end
            end
            return actual
        end
        local tick = H.tick
        function H.tick(...)
            local busy = tick(...)
            frames = frames + 1
            sample(frames == 1 and "first" or "intervening")
            if stopDrag then stopDrag(); stopDrag = nil; return true end
            if hovered then emit("OnLeave"); hovered = false; return true end
            return busy
        end
        H.now = H.now + 1 / 60
        H.settle()
        H.tick = tick
        for index = before + 1, #publications do
            local page = publications[index]
            assert(page.list == "18718" and page.columns == columns and page.mode == "phase",
                "The launcher route published a different By Slot table")
            if record then
                print(table.concat({"launcher-table", source, action, page.mode, page.list, page.columns}, "\t"))
            end
        end
        return sample("settled"), target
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
    local function visit(destination)
        for _, action in ipairs(assert(paths(current)[destination], "No launcher route to " .. destination)) do
            current = play(current, action)
        end
        assert(observe() == destination)
    end
    for index, action in ipairs(actions) do
        visit(start)
        print(table.concat({"direct-start", start, action, index}, "\t"))
        local target
        current, target = play(start, action, nil, true)
        print(table.concat({"model", "direct", start, action, target or "unavailable", current}, "\t"))
    end
    visit(start)
    dofile("tests/forever_transition_walk.lua")(start, states, paths, function(source, action, execution)
        return play(source, action, execution, true)
    end)
    print("Launcher first and settled draws checked", chat and "pinned chat Enter" or "slash registration contract")
end
