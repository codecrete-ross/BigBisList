-- Connect settled endgame surfaces using the two-row preparation fixture.
return function(H, addon, ui, publications, columnNames, requested)
    -- This route measures first draws between previously opened surfaces.
    -- Visit the leveling page explicitly now that login does not build it.
    ui:SetContentMode("leveling"); H.settle()
    ui:SetContentMode("endgame"); H.settle()
    local helm = 18718
    local menu, choices, mouse = dofile("tests/lua_dropdown_client.lua")(arg[5], arg[7])
    local tabs = {L = "By Slot", W = "Wishlist", G = "Equipped"}
    local sections = {appearance = "appearance", tooltips = "tooltips", hidden = "hidden", highlights = "gearhighlights"}
    local settingsActions = {"appearance", "tooltips", "hidden", "highlights", "back", "list"}
    local remembered = "appearance"
    local actions = {
        L = {"available", "wishlist", "gear", "leveling", "settings", "inspect", "compare", "focus", "star", "back"},
        W = {"list", "gear", "settings", "inspect", "compare", "star", "back"},
        Y = {"back", "compare"}, M = {"back"}, Z = {"back"},
        G = {"list", "wishlist", "back"}, D = {"endgame"},
        I = {"back", "compare", "star"}, X = {"back"}, C = {"back"}, F = {"back"}, S = settingsActions, T = settingsActions,
    }
    local states = {}
    local function key(surface, available, saved)
        return surface .. (available and "1" or "0") .. (saved and "1" or "0")
    end
    for surface in pairs(actions) do
        for _, available in ipairs({false, true}) do
            for _, saved in ipairs({false, true}) do
                if saved or (surface ~= "Y" and surface ~= "M" and surface ~= "Z") then
                    local id = key(surface, available, saved)
                    states[id] = {id = id, surface = surface, available = available, saved = saved}
                end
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
        mouse("RightButton")
        row:GetScript("OnMouseUp")(row, "RightButton")
        local pick = assert(choices["Compare slot"], "The native row did not offer Compare")
        assert(menu:IsVisible() and pick:IsVisible() and pick:IsEnabled())
        mouse("LeftButton", true)
        assert(menu:IsVisible())
        pick:Click()
        assert(not menu:IsVisible())
    end
    local function visibleSection()
        local pool = assert(ui.settingsWidgetPools)
        local nav, scroll = assert(pool.navigation[1]), assert(ui.settingsScroll)
        local selected
        for _, key in pairs(sections) do
            local button = assert(nav.buttons[key])
            assert(enabled(button) and button:GetTop() > scroll:GetBottom() and button:GetBottom() < scroll:GetTop(),
                "Settings section button was not reachable")
            if button.selected then
                assert(not selected, "Two Settings sections selected")
                selected = key
            end
        end
        assert(selected == remembered, "Settings selection did not persist across workspaces")
        local labels = {["Show minimap button"] = "appearance", ["Show Big BiS List info in item tooltips"] = "tooltips",
            ["Gear in bags"] = "gearhighlights"}
        local content
        local empty = pool["hidden-empty"] and pool["hidden-empty"][1]
        if empty and empty:IsVisible() and empty.label:GetText() == "No hidden items." then content = "hidden" end
        for _, row in ipairs(pool.toggle or {}) do
            local section = row:IsVisible() and labels[row.label:GetText()]
            if section then
                assert(not content and enabled(row.button), "Settings mixed sections or retained a disabled choice")
                content = section
            end
        end
        assert(selected == content, "Settings controls disagreed with the selected section")
        return selected
    end
    local function observe(undo)
        assert(#H.errors == 0 and not ui.failedRefresh, table.concat(H.errors, "\n"))
        local tab = ui:GetSelection().tab
        local surface, section
        if tab == "Settings" then
            section = visibleSection()
            assert(ui.settingsPanel:IsVisible() and ui.settingsBackButton:IsVisible() and not ui.tabBar:IsVisible()
                and not ui.contentPanel:IsVisible(), "The Settings overlay exposed the retired workspace")
            surface = assert(({["By Slot"] = "S", Wishlist = "T"})[addon:GetCharacterDB().selection.tab])
            local label = surface == "S" and "Back to BiS List" or "Back to Wishlist"
            assert(ui.settingsBackButton.label:GetText() == label, "Settings lost the actual workspace return")
        elseif ui:IsSlotComparisonOpen() then
            local comparison = ui.slotComparison
            local fromDetails = comparison.origin.inspectorVisible == true
            local wishlist = tab == tabs.W
            local origin = fromDetails and "Details" or wishlist and "Wishlist" or "BiS List"
            assert(comparison.origin.label == origin and (wishlist or tab == tabs.L)
                and comparison.slot == "Head" and comparison.reference.slotKey == "Head"
                and comparison.ownership == "recommended" and comparison.focusKey == tostring(helm)
                and ui.comparisonFrame:IsVisible() and ui.comparisonBackButton:IsVisible()
                and ui.comparisonBackButton.label:GetText() == "Back to " .. origin and not ui.contentPanel:IsVisible(),
                wishlist and "Wishlist Compare lost the saved item or its return"
                    or "Native Head Compare omitted the selected recommendation or its return")
            assert(not comparison.poolJob and #comparison.entries > 0, "The warmed Head Compare did not publish its rows")
            if wishlist then surface = fromDetails and "Z" or "M"
            else surface = fromDetails and "X" or "C" end
        elseif tab == "Gear Guide" then
            local identities = {}
            ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
                if entry.kind == "row" then
                    local row = entry.data
                    identities[#identities + 1] = row.slot .. "/" .. (row.stat_identity or tostring(row.item_id))
                end
            end)
            local ordered, first, second = table.concat(identities, ","), 0, 0
            for index = 1, #ordered do
                local byte = ordered:byte(index)
                first, second = (first * 131 + byte) % 2147483647, (second * 257 + byte) % 2147483629
            end
            assert((ui:GetSelection().mode == "leveling" or addon:GetCharacterDB().selection.mode == "leveling")
                and ui.contentPanel:IsVisible() and ui.contentScroll:IsVisible() and ui.renderModel.viewKey == "gearGuide"
                and ui.stickyHeaderMode == "leveling" and ui.resultCountText:GetText() == "401 results" and not rowButton()
                and #identities == 401 and first == 38655490 and second == 138561021,
                "Gear Guide did not draw its independent packaged leveling results")
            surface = "D"
        elseif tab == tabs.G then
            assert(ui.gearFrame:IsVisible() and ui.gearFrame.slots.Head:IsVisible() and not ui.contentScroll:IsVisible(),
                "My Gear did not draw its own slots")
            surface = "G"
        elseif ui:IsInspectorVisible() then
            assert((tab == tabs.L or tab == tabs.W) and ui.selectedItemId == helm and enabled(ui.detailsCloseButton)
                and ui.details:IsVisible(), "The selected item Details did not draw")
            surface = tab == tabs.W and "Y" or "I"
        elseif tab == tabs.W then surface = "W"
        elseif ui.searchBox:HasFocus() then
            assert(tab == tabs.L and ui.searchBox:IsVisible() and ui.searchBox:GetText() == "")
            surface = "F"
        else
            assert(tab == tabs.L)
            surface = "L"
        end
        local saved = addon:GetCharacterDB().wishlist[tostring(helm)] ~= nil
        local available = ui:GetViewState("By Slot").availableNow == true
        if surface == "I" or surface == "Y" then
            assert(enabled(ui.detailsCompareButton) and ui.detailsCompareButton.boundData.item_id == helm
                and enabled(ui.detailsSaveButton) and ui.detailsSaveButton.label:GetText() == (saved and "Remove" or "Save"),
                "Details actions retained an obsolete item or Wishlist state")
        end
        if surface == "W" or surface == "Y" then
            local row = rowButton()
            assert((row ~= nil) == saved and ui.resultCountText:GetText() == (saved and "1 result" or "0 results"),
                "Wishlist displayed the wrong saved membership")
            if saved then
                assert(ui.renderModel.viewKey == "wishlist" and enabled(row.iconButton) and row.boundMode == "wishlist"
                    and row.actionButton.selected and row.iconButton.icon:GetTexture() == 100000 + helm,
                    "Wishlist displayed a retired item, action or wrong artwork")
            else
                assert(ui.emptyLabel:IsVisible() and ui.emptyLabel:GetText() == "No saved items yet. Select a star beside an item to save it here.",
                    "The empty Wishlist omitted its available action")
            end
        end
        if surface == "L" or surface == "F" or surface == "I" then
            local row = assert(rowButton(), "The By Slot surface lost its visible helm")
            local names = {}
            for _, column in ipairs(ui.stickyColumnHeader.columnButtons) do
                if column:IsVisible() then names[#names + 1] = column.label:GetText() end
            end
            assert(row.actionButton.selected == saved, "The By Slot star disagreed with the Wishlist")
            assert(ui.stickyHeaderMode == "phase" and (row.availableAction ~= nil) == available
                and table.concat(names, "|") == columnNames and ui.resultCountText:GetText() == (available and "1 result" or "2 results"),
                "Leaving the connected surface changed the visible By Slot table")
        end
        assert(enabled(ui.undoButton) == (undo == true), "The connected displayed Undo disagreed with its timed interval")
        return assert(states[key(surface, available, saved)]), section
    end
    local destinations = {list = "L", endgame = "L", leveling = "D", wishlist = "W", gear = "G",
        inspect = "I", compare = "C", focus = "F"}
    local returns = {S = "L", T = "W", I = "L", X = "I", C = "L", F = "L", Y = "W", M = "W", Z = "Y"}
    local function predict(state, action)
        local surface, available, saved = state.surface, state.available, state.saved
        if action == "available" then available = not available
        elseif action == "star" then
            if surface == "W" and not saved then return end
            saved = not saved
        elseif sections[action] then return state
        elseif surface == "W" and (action == "inspect" or action == "compare") then
            if not saved then return end
            surface = action == "inspect" and "Y" or "M"
        elseif action == "compare" and surface == "Y" then surface = "Z"
        elseif action == "compare" and surface == "I" then surface = "X"
        elseif action == "settings" then surface = surface == "W" and "T" or "S"
        elseif action == "back" then
            surface = returns[surface]
            if not surface then return end
        elseif action == "list" and (surface == "S" or surface == "T") then return
        else surface = assert(destinations[action]) end
        return states[key(surface, available, saved)]
    end

    local expected, checked, wishlistPublications, painted = nil, 0, 0, 0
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
    local function play(source, action, execution, record)
        assert(observe() == source)
        expected = predict(source, action)
        local firstPublication = #publications
        local surface = source.surface
        local control = ({list = ui.tabButtons[tabs.L], wishlist = ui.tabButtons[tabs.W], gear = ui.tabButtons[tabs.G],
            settings = ui.settingsButton, available = ui.upgradesViewButton,
            endgame = ui.phaseButtons.PR, leveling = ui.levelingModeButton})[action]
        if surface == "W" and (action == "inspect" or action == "compare") and not expected then
            assert(not rowButton() and not menu:IsVisible(), "An empty Wishlist exposed the retired item")
        elseif surface == "W" and action == "inspect" then
            assert(rowButton()).iconButton:Click()
        elseif action == "inspect" then
            local cell = assert(rowButton()).cellHovers.acquisition or assert(rowButton()).cellHovers.source
            assert(cell and cell:IsVisible())
            cell:GetScript("OnMouseUp")(cell, "LeftButton")
        elseif action == "compare" and (surface == "I" or surface == "Y") then ui.detailsCompareButton:Click()
        elseif action == "compare" then compareMenu()
        elseif action == "focus" then
            assert(ui.searchBox:IsVisible())
            ui.searchBox:SetFocus()
        elseif action == "back" and surface == "F" then
            ui.searchBox:GetScript("OnEscapePressed")(ui.searchBox)
        else
            if sections[action] then
                remembered = sections[action]
                control = ui.settingsWidgetPools.navigation[1].buttons[remembered]
            elseif action == "back" then
                control = ({S = ui.settingsBackButton, T = ui.settingsBackButton,
                    I = ui.detailsCloseButton, Y = ui.detailsCloseButton, X = ui.comparisonBackButton,
                    C = ui.comparisonBackButton, Z = ui.comparisonBackButton, M = ui.comparisonBackButton})[surface] or ui.settingsBackButton
            elseif action == "star" then
                local row = rowButton()
                control = surface == "I" and ui.detailsSaveButton or row and row.actionButton
            end
            assert(enabled(control) == (expected ~= nil), "Wrong availability for " .. source.id .. "/" .. action)
            if expected then control:Click() end
        end
        local activeUndo = action == "star" and expected ~= nil
        local want = (expected or source).id
        local function sample(phase)
            local ok, actual, section = pcall(observe, activeUndo)
            local context = source.id .. "/" .. action .. " " .. phase .. " draw "
            assert(ok, context .. tostring(actual))
            assert(actual.id == want, context .. "expected " .. want .. ", saw " .. actual.id)
            if record then
                local values = {"publication", source.id, action, phase, want, actual.id}
                if execution then values[#values+1] = execution end
                print(table.concat(values, "\t"))
                if section then print(table.concat({"connected-section", actual.id, section}, "\t")) end
                if action == "star" and expected then
                    print(table.concat({"connected-undo", source.id, phase, activeUndo and "shown" or "expired"}, "\t"))
                end
                painted = painted + 1
            end
            return actual
        end
        local tick, first = H.tick, true
        function H.tick(...)
            local busy = tick(...)
            sample(first and "first" or "intervening")
            first = false
            return busy
        end
        H.now = H.now + 1 / 60
        H.settle()
        if activeUndo then
            assert(enabled(ui.undoButton), "The star skipped its Undo interval")
            activeUndo = false
            H.now = H.now + 8.01
            H.settle()
        end
        H.tick = tick
        local actual = sample("settled")
        for index = firstPublication + 1, #publications do
            local tableDraw = publications[index]
            assert(tableDraw.mode == "phase" and tableDraw.columns == columnNames
                and tableDraw.list == (actual.available and "18718" or "18718,22334"),
                "A connected transition published the wrong By Slot table")
            if record then
                print(table.concat({"connected-table", source.id, action, actual.id, tableDraw.mode, tableDraw.list, tableDraw.columns}, "\t"))
            end
            checked = checked + 1
        end
        local destination = expected
        expected = nil
        return actual, destination
    end
    local function paths(source)
        local queue, result, nextIndex = {source}, {[source.id] = {}}, 1
        while nextIndex <= #queue do
            local from = queue[nextIndex]
            nextIndex = nextIndex + 1
            for _, action in ipairs(actions[from.surface]) do
                local to = predict(from, action)
                if to and not result[to.id] then
                    local path = {unpack(result[from.id])}
                    path[#path + 1] = action
                    result[to.id], queue[#queue + 1] = path, to
                end
            end
        end
        return result
    end
    local current = observe()
    local function follow(destination)
        local path = assert(paths(current)[destination.id], "No connected route to " .. destination.id)
        for _, action in ipairs(path) do current = play(current, action) end
        assert(current == destination)
        return table.concat(path, ",")
    end
    local start = assert(states[requested or "L00"])
    local direct = actions[start.surface]
    if direct == settingsActions then
        -- Carry each possible remembered section into a full walk from both origins.
        direct = {unpack(settingsActions)}
        local offset = (start.available and 2 or 0) + (start.saved and 1 or 0)
        for index = 1, 4 do direct[index] = settingsActions[1 + (index - 1 + offset) % 4] end
    end
    for index, action in ipairs(direct) do
        follow(start)
        print(table.concat({"direct-start", start.id, action, index}, "\t"))
        local destination
        current, destination = play(start, action, nil, true)
        print(table.concat({"model", "direct", start.id, action, destination and destination.id or "unavailable", current.id}, "\t"))
    end
    local order = {}
    for id in pairs(states) do order[#order + 1] = id end
    table.sort(order)
    follow(start)
    dofile("tests/forever_transition_walk.lua")(start.id, order, function(source) return paths(states[source]) end,
        function(source, action, execution)
            local actual, destination = play(states[source], action, execution, true)
            return actual.id, destination and destination.id
        end)
    print("Connected publications", checked, wishlistPublications, painted)
end
