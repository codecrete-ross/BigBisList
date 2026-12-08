-- Hidden items, filter chips and Undo share the same saved By Slot view.
return function(H, addon, ui, events, columns, start)
    local helm, band = 18718, 22334
    local actions = {"settings", "back", "available", "clear", "hide", "restore", "undo", "expire", "matchingFact", "otherFact"}
    local states = {}
    for pane in ("LH"):gmatch(".") do
        for flags = 0, 7 do
            states[#states + 1] = ("%s%d%d%d"):format(pane, math.floor(flags / 4), math.floor(flags / 2) % 2, flags % 2)
        end
    end
    local function expected(source, action)
        local pane, filtered, hidden, undo = source:match("^(%a)(%d)(%d)(%d)$")
        if action == "settings" then return "H" .. filtered .. hidden .. undo end
        if action == "back" and pane == "H" then return "L" .. filtered .. hidden .. undo end
        if action == "available" and pane == "L" then return pane .. (filtered == "1" and "0" or "1") .. hidden .. undo end
        if action == "clear" and pane == "L" and filtered == "1" then return "L0" .. hidden .. undo end
        if action == "hide" and pane == "L" and filtered == "0" and hidden == "0" then return "L011" end
        if action == "restore" and pane == "H" and hidden == "1" then return "H" .. filtered .. "01" end
        if action == "undo" and undo == "1" then return pane .. filtered .. (hidden == "1" and "0" or "1") .. "0" end
        if action == "expire" and undo == "1" then return pane .. filtered .. hidden .. "0" end
        if action == "matchingFact" or action == "otherFact" then return source end
    end
    local function membership(state)
        return state:sub(2, 3) == "00" and "18718,22334" or "18718"
    end
    local function available(button)
        return button and button:IsVisible() and button:IsEnabled() or false
    end
    local function click(button)
        assert(available(button))
        button:Click()
    end
    local function visibleRow(id)
        for _, frame in ipairs(ui.activeRenderFrames or {}) do
            if frame:IsVisible() and ui:IsCurrentRenderFrame(frame) and frame.boundData and frame.boundData.item_id == id then
                return frame
            end
        end
    end
    local function restoreButton()
        for _, row in ipairs(ui.settingsWidgetPools.action or {}) do
            if available(row.button) and row.button.label:GetText() == "Restore" then return row.button end
        end
    end
    local function hideRow(row)
        local add, hide = UIDropDownMenu_AddButton
        UIDropDownMenu_AddButton = function(info)
            if info.text == "Hide item" and not info.disabled then hide = info.func end
            return add(info)
        end
        row:GetScript("OnMouseUp")(row, "RightButton")
        UIDropDownMenu_AddButton = add
        assert(hide, "The visible Band row omitted the Hide item action")()
    end
    local function checkTable(state)
        local row = assert(visibleRow(helm))
        assert(ui.stickyHeaderMode == "phase" and ui.renderModel.columnMode == "phase"
            and (row.availableAction ~= nil) == (state:sub(2, 2) == "1")
            and (visibleRow(band) ~= nil) == (membership(state) == "18718,22334"),
            "Hidden Items and Available now published different By Slot rows or columns")
    end
    local function observe()
        assert(#H.errors == 0 and not ui.failedRefresh, table.concat(H.errors, "\n"))
        assert(addon:GetCharacterDB().selection.tab == "By Slot")
        local state = ui:GetViewState("By Slot")
        assert(state.sort == "stat_rank" and state.sortDirection == "asc" and state.groupBy == "slot")
        local pane = ui.settingsPanel:IsVisible() and "H" or "L"
        local collection = addon:GetCharacterDB().ignoredItems
        for id in pairs(collection) do assert(id == tostring(band), "The Band action changed another hidden item") end
        local hidden = collection[tostring(band)] == true
        local actual = pane .. (state.availableNow and "1" or "0") .. (hidden and "1" or "0")
            .. (available(ui.undoButton) and "1" or "0")
        if pane == "H" then assert(ui.settingsSection == "hidden" and available(restoreButton()) == hidden)
        else checkTable(actual) end
        return actual
    end

    click(ui.settingsButton)
    H.settle()
    click(ui.settingsWidgetPools.navigation[1].buttons.hidden)
    H.settle()
    click(ui.settingsBackButton)
    H.settle()
    assert(observe() == "L000")
    local function play(source, action)
        assert(observe() == source)
        local target = expected(source, action)
        local button = action == "settings" and ui.settingsButton or action == "back" and ui.settingsBackButton
            or action == "available" and ui.upgradesViewButton or action == "clear" and ui.fixedActiveFilterBar.clearButton
            or action == "restore" and restoreButton() or action == "undo" and ui.undoButton
        if action == "settings" or action == "back" or action == "available" or action == "clear"
            or action == "restore" or action == "undo" then
            assert(available(button) == (target ~= nil), source .. "/" .. action .. " control availability")
        elseif action == "hide" then assert((visibleRow(band) ~= nil and source:sub(1, 1) == "L") == (target ~= nil)) end
        local first = #events + 1
        if target then
            if button then click(button)
            elseif action == "hide" then hideRow(assert(visibleRow(band)))
            elseif action == "expire" then H.now = H.now + 8.01
            else H.fireEvent("ITEM_DATA_LOAD_RESULT", action == "matchingFact" and band or 2901, true) end
            H.settle()
        end
        local want = target or source
        local settled, prior, seen = membership(want), membership(source), false
        for index = first, #events do
            local event = events[index]
            assert(event.mode == "phase" and event.columns == columns, "A Hidden Items publication dropped the normal gear columns")
            if event.list == settled then seen = true end
            local accepted = seen and settled or prior
            assert(event.list == accepted, source .. "/" .. action .. " published unexpected rows " .. event.list)
            for id, appearance in pairs(event.painted) do
                assert(appearance.texture == 100000 + id and appearance.color, "A connected filter publication lost available item art")
            end
            print(table.concat({"publication", source, action, "intervening", accepted, event.list}, "\t"))
        end
        local actual = observe()
        assert(actual == want, source .. "/" .. action .. " reached " .. actual .. " instead of " .. want)
        print(table.concat({"publication", source, action, "settled", want, actual}, "\t"))
        return actual, target
    end
    local function path(from, to)
        local queue, routes, index = {from}, {[from] = {}}, 1
        while queue[index] and not routes[to] do
            local current = queue[index]
            index = index + 1
            for _, action in ipairs(actions) do
                local target = expected(current, action)
                if target and not routes[target] then
                    local steps = {unpack(routes[current])}
                    steps[#steps + 1] = action
                    queue[#queue + 1], routes[target] = target, steps
                end
            end
        end
        return assert(routes[to])
    end
    local current = observe()
    local function visit(target)
        local steps = path(current, target)
        for _, action in ipairs(steps) do current = play(current, action) end
        assert(observe() == target)
        return table.concat(steps, ",")
    end
    for _, action in ipairs(actions) do
        visit(start)
        local target
        current, target = play(start, action)
        print(table.concat({"model", "direct", start, action, target or "unavailable", current}, "\t"))
    end
    for _, target in ipairs(states) do
        visit(start)
        local steps = visit(target)
        print(table.concat({"model", "pair", start, steps, target, current}, "\t"))
    end
end
