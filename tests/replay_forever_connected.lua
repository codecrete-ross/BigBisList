-- Connect settled endgame surfaces using the two-row preparation fixture.
return function(H, addon, ui, publications, columnNames, requested)
    local helm = 18718
    local tabs = {L = "By Slot", W = "Wishlist", G = "Equipped"}
    local actions = {
        L = {"available", "wishlist", "gear", "leveling", "settings", "inspect", "compare", "focus", "star", "back"},
        W = {"list", "gear", "settings", "star", "back"},
        G = {"list", "wishlist", "back"}, D = {"endgame"},
        I = {"back"}, C = {"back"}, F = {"back"}, S = {"back", "list"}, T = {"back", "list"},
    }
    local states = {}
    local function key(surface, available, saved)
        return surface .. (available and "1" or "0") .. (saved and "1" or "0")
    end
    for surface in pairs(actions) do
        for _, available in ipairs({false, true}) do
            for _, saved in ipairs({false, true}) do
                local id = key(surface, available, saved)
                states[id] = {id = id, surface = surface, available = available, saved = saved}
            end
        end
    end
    local function rowButton()
        for _, row in ipairs(ui.activeRenderFrames or {}) do
            if row:IsVisible() and ui:IsCurrentRenderFrame(row) and row.boundData and row.boundData.item_id == helm then
                return row
            end
        end
    end
    local function enabled(button)
        return button and button:IsVisible() and button:IsEnabled() or false
    end
    local function compareMenu()
        local row = assert(rowButton())
        local add, selected = UIDropDownMenu_AddButton, nil
        UIDropDownMenu_AddButton = function(info)
            if info.text == "Compare slot" and not info.disabled then selected = info.func end
            return add(info)
        end
        row:GetScript("OnMouseUp")(row, "RightButton")
        UIDropDownMenu_AddButton = add
        assert(selected, "The fixture row did not offer Compare")()
    end
    local function observe()
        assert(#H.errors == 0 and not ui.failedRefresh, table.concat(H.errors, "\n"))
        local tab = ui:GetSelection().tab
        local surface
        if tab == "Settings" then
            assert(ui.settingsPanel:IsVisible() and ui.settingsBackButton:IsVisible() and not ui.tabBar:IsVisible())
            surface = assert(({["By Slot"] = "S", Wishlist = "T"})[addon:GetCharacterDB().selection.tab])
        elseif ui:IsSlotComparisonOpen() then
            assert(tab == "By Slot" and ui.slotComparison.slot == "Head" and ui.comparisonBackButton:IsVisible())
            surface = "C"
        elseif tab == "Gear Guide" then
            assert(ui:GetSelection().mode == "leveling" or addon:GetCharacterDB().selection.mode == "leveling")
            surface = "D"
        elseif tab == tabs.G then
            assert(ui.gearFrame:IsVisible())
            surface = "G"
        elseif tab == tabs.W then surface = "W"
        elseif ui:IsInspectorVisible() then
            assert(tab == tabs.L and ui.selectedItemId == helm and ui.detailsCloseButton:IsVisible())
            surface = "I"
        elseif ui.searchBox:HasFocus() then
            assert(tab == tabs.L and ui.searchBox:IsVisible() and ui.searchBox:GetText() == "")
            surface = "F"
        else
            assert(tab == tabs.L)
            surface = "L"
        end
        local saved = addon:GetCharacterDB().wishlist[tostring(helm)] ~= nil
        local available = ui:GetViewState("By Slot").availableNow == true
        if surface == "W" then assert((rowButton() ~= nil) == saved, "Wishlist displayed the wrong saved membership") end
        if surface == "L" or surface == "F" then
            local row = assert(rowButton())
            assert(row.actionButton.selected == saved, "The By Slot star disagreed with the Wishlist")
            assert(ui.stickyHeaderMode == "phase" and (row.availableAction ~= nil) == available)
        end
        assert(not enabled(ui.undoButton), "The connected model requires the Undo interval to have settled")
        return assert(states[key(surface, available, saved)])
    end
    local destinations = {list = "L", endgame = "L", leveling = "D", wishlist = "W", gear = "G",
        inspect = "I", compare = "C", focus = "F"}
    local returns = {S = "L", T = "W", I = "L", C = "L", F = "L"}
    local function predict(state, action)
        local surface, available, saved = state.surface, state.available, state.saved
        if action == "available" then available = not available
        elseif action == "star" then
            if surface == "W" and not saved then return end
            saved = not saved
        elseif action == "settings" then surface = surface == "W" and "T" or "S"
        elseif action == "back" then
            surface = returns[surface]
            if not surface then return end
        elseif action == "list" and (surface == "S" or surface == "T") then return
        else surface = assert(destinations[action]) end
        return states[key(surface, available, saved)]
    end

    local expected, checked, wishlistPublications = nil, 0, 0
    local render = ui.RenderListModel
    function ui:RenderListModel(model)
        local prior = self.renderModelSerial
        render(self, model)
        if expected and self:GetSelection().tab == tabs.W and self.renderModelSerial ~= prior then
            local count = 0
            self:VisitListEntries(self.renderModel, 0, math.huge, function(entry)
                if entry.kind == "row" then
                    assert(entry.data.item_id == helm, "The wishlist published an unrelated item")
                    count = count + 1
                end
            end)
            assert(count == (expected.saved and 1 or 0), "An intervening Wishlist publication used stale membership")
            wishlistPublications = wishlistPublications + 1
        end
    end
    local function play(source, action)
        assert(observe() == source)
        expected = predict(source, action)
        local firstPublication = #publications
        local surface = source.surface
        local control = ({list = ui.tabButtons[tabs.L], wishlist = ui.tabButtons[tabs.W], gear = ui.tabButtons[tabs.G],
            settings = ui.settingsButton, available = ui.upgradesViewButton,
            endgame = ui.endgameModeButton, leveling = ui.levelingModeButton})[action]
        if action == "inspect" then
            local cell = assert(rowButton()).cellHovers.acquisition or assert(rowButton()).cellHovers.source
            assert(cell and cell:IsVisible())
            cell:GetScript("OnMouseUp")(cell, "LeftButton")
        elseif action == "compare" then compareMenu()
        elseif action == "focus" then
            assert(ui.searchBox:IsVisible())
            ui.searchBox:SetFocus()
        elseif action == "back" and surface == "F" then
            ui.searchBox:GetScript("OnEscapePressed")(ui.searchBox)
        else
            if action == "back" then
                control = ({S = ui.settingsBackButton, T = ui.settingsBackButton,
                    I = ui.detailsCloseButton, C = ui.comparisonBackButton})[surface] or ui.settingsBackButton
            elseif action == "star" then
                local row = rowButton()
                control = row and row.actionButton
            end
            assert(enabled(control) == (expected ~= nil), "Wrong availability for " .. source.id .. "/" .. action)
            if expected then control:Click() end
        end
        if action == "star" and expected then
            assert(enabled(ui.undoButton), "The star skipped its Undo interval")
            H.settle()
            H.now = H.now + 8.01
        end
        H.settle()
        local actual = observe()
        assert(actual == (expected or source), ("%s/%s expected %s, saw %s"):format(source.id, action,
            (expected or source).id, actual.id))
        for index = firstPublication + 1, #publications do
            local record = publications[index]
            assert(record.mode == "phase" and record.columns == columnNames
                and record.list == (actual.available and "18718" or "18718,22334"),
                "A connected transition published the wrong By Slot table")
            checked = checked + 1
        end
        local destination = expected
        expected = nil
        return actual, destination
    end
    local function paths(source)
        local queue, result, nextIndex = {source}, {[source] = {}}, 1
        while nextIndex <= #queue do
            local from = queue[nextIndex]
            nextIndex = nextIndex + 1
            for _, action in ipairs(actions[from.surface]) do
                local to = predict(from, action)
                if to and not result[to] then
                    local path = {unpack(result[from])}
                    path[#path + 1] = action
                    result[to], queue[#queue + 1] = path, to
                end
            end
        end
        return result
    end
    local current = observe()
    local function follow(destination)
        local path = assert(paths(current)[destination], "No connected route to " .. destination.id)
        for _, action in ipairs(path) do current = play(current, action) end
        assert(current == destination)
        return table.concat(path, ",")
    end
    local start = assert(states[requested or "L00"])
    for _, action in ipairs(actions[start.surface]) do
        follow(start)
        local destination
        current, destination = play(start, action)
        print(table.concat({"model", "direct", start.id, action, destination and destination.id or "unavailable", current.id}, "\t"))
    end
    local order = {}
    for id in pairs(states) do order[#order + 1] = id end
    table.sort(order)
    for _, id in ipairs(order) do
        follow(start)
        local sequence = follow(states[id])
        print(table.concat({"model", "pair", start.id, sequence, id, current.id}, "\t"))
    end
    print("Connected publications", checked, wishlistPublications)
end
