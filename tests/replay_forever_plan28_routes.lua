-- Walk each Browse state through the real controls and check the published view.
return function(scene, start, directOnly)
    local H, ui, mode = scene.harness, scene.ui, scene.mode
    local menu, options, noComparisons = scene.menu, scene.options, scene.noComparisons
    local fixture, crossMode = scene.fixture, scene.crossMode
    local workspaces = {
        endgame = {slot = "Ring", filter = "Rings", slotButton = "Finger0", view = "By Slot", columns = "phase"},
        leveling = {slot = "Head", filter = "Head", slotButton = "Head", view = "Gear Guide", columns = "leveling"},
    }
    local dungeon = "Scholomance"
    local backTitle = "Back to dungeons"
    local states, stateById = {}, {}
    local function stateId(state)
        if crossMode then
            return ("%s%d%d"):format(state.mode == "endgame" and "E" or "L",
                state.preRaidTop and 1 or 0, state.levelingTop and 1 or 0)
        end
        return ("%s%d%d%d"):format(state.pane, state.topThree and 1 or 0, state.guide and 1 or 0, state.filtered and 1 or 0)
    end

    local function addState(state)
        local id = stateId(state)
        states[#states + 1], stateById[id] = id, state
    end

    local function modeState(active, preRaidTop, levelingTop)
        local topThree = active == "endgame" and preRaidTop or active == "leveling" and levelingTop
        return {mode = active, pane = "S", topThree = topThree, guide = true, filtered = true,
            preRaidTop = preRaidTop, levelingTop = levelingTop}
    end

    local flags = {false, true}
    local actions
    if crossMode then
        actions = {"endgame", "leveling", "top-three"}
        for _, active in ipairs({"endgame", "leveling"}) do
            for _, preRaidTop in ipairs(flags) do
                for _, levelingTop in ipairs(flags) do addState(modeState(active, preRaidTop, levelingTop)) end
            end
        end
    else
        actions = {"top-three", "spec-guide", "slot-filter", "clear-filter"}
        if mode == "endgame" then
            for _, action in ipairs({"by-slot", "dungeons", "dungeon-details", "back"}) do actions[#actions + 1] = action end
        end
        for pane in (mode == "endgame" and "SDR" or "S"):gmatch(".") do
            for _, topThree in ipairs(flags) do
                for _, guide in ipairs(flags) do
                    for _, filtered in ipairs(flags) do
                        addState({mode = mode, pane = pane, topThree = topThree, guide = guide, filtered = filtered})
                    end
                end
            end
        end
    end
    assert(stateById[start], "Unknown Plan 28 state " .. start)

    local function destination(from, action)
        local source = stateById[from]
        if crossMode then
            local active, preRaidTop, levelingTop = source.mode, source.preRaidTop, source.levelingTop
            if action == "endgame" or action == "leveling" then active = action
            elseif active == "endgame" then preRaidTop = not preRaidTop
            else levelingTop = not levelingTop end
            return stateId(modeState(active, preRaidTop, levelingTop))
        end
        local pane, topThree, guide, filtered = source.pane, source.topThree, source.guide, source.filtered
        if action == "top-three" and pane == "S" then topThree = not topThree
        elseif action == "spec-guide" then guide = not guide
        elseif action == "slot-filter" then filtered = not filtered
        elseif action == "clear-filter" and filtered then filtered = false
        elseif action == "by-slot" then pane = "S"
        elseif action == "dungeons" then pane = "D"
        elseif action == "dungeon-details" and pane == "D" then pane = "R"
        elseif action == "back" and pane == "R" then pane = "D"
        else return end
        return stateId({pane = pane, topThree = topThree, guide = guide, filtered = filtered})
    end

    local function ready(control)
        return not not (control and control:IsVisible() and control:IsEnabled())
    end

    local function filterChip(filter)
        local bar = ui.fixedActiveFilterBar
        if not bar or not bar:IsVisible() then return end
        for _, button in ipairs(bar.chipButtons) do
            if button:IsVisible() and button.clear.chip.label == "Slot: " .. filter then return button.clear end
        end
    end

    local function identity(row)
        return tostring(row.stat_identity or row.variant_id or row.item_id)
    end

    local function itemToken(row)
        return row.slot:gsub(" ", "_") .. "/" .. identity(row)
    end

    local function groupToken(group)
        local targets = {}
        for index, target in ipairs(group.routes) do
            targets[index] = itemToken(target.row) .. "/" .. target.status
        end
        return group.name:gsub(" ", "_") .. "/" .. group.count .. "=" .. table.concat(targets, ",")
    end

    local function expectedRows(state)
        if state.pane == "D" then return {} end
        if state.pane == "R" then return fixture.rows[state.filtered and "scholomanceRings" or "scholomance"] end
        local key
        if state.mode == "endgame" then key = "preRaid" .. (state.filtered and "Rings" or "")
        else key = (crossMode and "level60" or "level36") .. (state.filtered and "Head" or "") end
        return assert(fixture.rows[key .. (state.topThree and "Top" or "Full")])
    end

    local function checkOrder(actual, expected, complete, label)
        if complete then
            for index = 1, math.max(#actual, #expected) do
                if actual[index] ~= expected[index] then
                    error(("%s expected %s at position %d, got %s")
                        :format(label, expected[index] or "end of list", index, actual[index] or "end of list"))
                end
            end
            return
        end
        -- A preview may publish only slots that are ready, in the final order.
        local index = 1
        for _, observed in ipairs(actual) do
            while expected[index] and expected[index] ~= observed do index = index + 1 end
            assert(expected[index], label .. " preview drew an unexpected or out-of-order " .. observed)
            index = index + 1
        end
    end

    local function checkPaint(model, rowEntries, label)
        local scroll = ui.contentScroll
        assert(scroll:IsVisible(), label .. " hid the published list")
        local low = scroll:GetVerticalScroll()
        local high = low + scroll:GetHeight()
        local function inViewport(entry) return entry.bottom > low and entry.top < high end
        local wanted = {}
        for _, entry in ipairs(rowEntries) do
            if inViewport(entry) then wanted[entry.top] = entry.data end
        end
        for _, frame in ipairs(ui.activeRenderFrames) do
            local entry = frame.__bigBisBoundRenderEntry
            if frame:IsVisible() and entry and entry.kind == "row" and inViewport(entry) then
                local row = assert(wanted[entry.top], label .. " painted an extra row " .. itemToken(entry.data))
                local expected = itemToken(row)
                local icon = assert(frame.iconButton)
                assert(frame.__bigBisBoundRenderModel == model and itemToken(entry.data) == expected
                    and itemToken(frame.boundData) == expected and itemToken(icon.detailData) == expected
                    and icon.itemId == row.item_id, label .. " painted the wrong item for " .. expected)
                local name = fixture.names[identity(row)]
                local rendered, full = frame.nameText:GetText(), frame.nameText.fullText
                assert(frame.nameText:IsVisible() and rendered and rendered ~= ""
                    and (rendered == full or frame.nameText.isTruncated and rendered == frame.nameText.displayedText),
                    label .. " did not draw the item name for " .. expected)
                assert(full == (name or icon.boundFallbackName)
                    or not name and not row.variant_id and full == "Fixture item " .. row.item_id,
                    label .. " drew the wrong name for " .. expected .. ": " .. tostring(full))
                wanted[entry.top] = nil
            end
        end
        local _, missing = next(wanted)
        if missing then error(label .. " left " .. itemToken(missing) .. " unpainted in the viewport") end
    end

    local function visitMainEntry(entry, state, results, label)
        if entry.dungeon then
            assert(state.pane == "D", label .. " mixed the dungeon summary into another view")
            results.groups[#results.groups + 1] = groupToken(entry.dungeon)
        elseif entry.kind == "action" and entry.title == backTitle then
            assert(state.pane == "R", label .. " published the dungeon Back action outside details")
            results.back = true
        elseif entry.kind == "row" then
            assert(state.pane ~= "D", label .. " mixed item rows into the dungeon summary")
            local data = assert(entry.data)
            assert(not state.filtered or data.slot == workspaces[state.mode].slot, label .. " published an unfiltered gear row")
            results.rows[#results.rows + 1] = itemToken(data)
            results.rowEntries[#results.rowEntries + 1] = entry
        elseif entry.kind == "section" and state.pane == "S" then
            local worn = entry.title and (entry.displayTitle or entry.title):find(" · Worn ", 1, true) ~= nil
            assert(not worn or state.topThree or state.mode == "endgame", label .. " mixed heading modes")
            results.worn = results.worn or worn
        elseif entry.kind == "note" and state.pane == "R" then
            if entry.text == dungeon then results.dungeon = true end
            if entry.text and entry.text:find("Darkmaster Gandling", 1, true) then results.boss = true end
        end
    end

    local function checkModel(id, settled, label)
        local state, model = stateById[id], assert(ui.renderModel, label .. " lost the gear view")
        local complete = model.complete or model.guideComplete
        local results = {rows = {}, rowEntries = {}, groups = {}}
        ui:VisitListEntries(model, 0, math.huge, function(entry)
            visitMainEntry(entry, state, results, label)
        end)
        if settled then assert(complete, label .. " left the view pending") end
        checkOrder(results.rows, expectedRows(state), complete, label)
        if state.pane == "D" then
            checkOrder(results.groups, fixture.dungeons[state.filtered and "dungeonsRings" or "dungeons"], complete, label)
        end
        checkPaint(model, results.rowEntries, label)
        if not complete then return end
        if state.pane == "D" then
            assert(not model.columnMode and not ui.contentHeaderHost:IsVisible(),
                label .. " drew gear columns on the dungeon summary")
        else
            local columns = workspaces[state.mode].columns
            assert(model.columnMode == columns and ui.stickyHeaderMode == columns
                and ui.contentHeaderHost:IsVisible(), label .. " lost the gear columns")
            if state.pane == "R" then
                assert(results.back and results.dungeon and results.boss, label .. " lost the Scholomance routes or Back")
            elseif state.topThree or state.mode == "endgame" then
                assert(results.worn, label .. " lost the worn slot headings")
            end
        end
    end

    local function checkGuide(state, label)
        local guide = ui.statPriority
        local expanded = state.guide
        assert(scene.priorityLine():find("Protection", 1, true), label .. " lost the selected priority line")
        local visible = guide.details and guide.details:IsVisible() == true or false
        assert(visible == expanded and (guide.expanded == true) == expanded and (guide.button.selected == true) == expanded,
            label .. " lost the Spec guide disclosure state")
        if expanded then
            local body = guide.details.body:GetText()
            local section = state.mode == "leveling" and "Class leveling context from Method" or "440 Defense"
            assert(body:find("Wowhead", 1, true) and body:find(section, 1, true),
                label .. " omitted the selected mode's guide reference")
        end
    end

    local function observe(label)
        assert(#H.errors == 0 and not ui.failedRefresh, label .. " " .. table.concat(H.errors, "\n"))
        local selection = ui:GetSelection()
        local active = selection.mode
        local workspace = workspaces[active]
        assert(workspace and selection.tab == workspace.view and (crossMode or active == mode), label .. " switched workspace")
        local filter = workspace.filter
        local filters, saved = ui:GetFilters().slots or {}, ui:GetViewState()
        local filtered, topThree = filters[filter] == true, saved.topThree == true
        for key in pairs(filters) do assert(key == filter, label .. " selected an unrelated slot filter") end
        assert(saved.groupBy == "slot" or active == "endgame" and saved.groupBy == "dungeons", label .. " lost the saved grouping")
        local focus = ui:GetDungeonFocus()
        assert(not focus or saved.groupBy == "dungeons" and focus == dungeon, label .. " kept the wrong dungeon selected")
        local pane = saved.groupBy == "slot" and "S" or focus and "R" or "D"
        local guide = ui.statPriority
        local expanded = guide.details and guide.details:IsVisible() == true or false
        local state = {mode = active, pane = pane, topThree = topThree, guide = expanded, filtered = filtered}
        checkGuide(state, label)
        assert(ready(ui.topThreeButton) == (pane == "S") and (pane ~= "S" or (ui.topThreeButton.selected == true) == topThree),
            label .. " lost the saved Top 3 selection")
        assert(ready(filterChip(filter)) == filtered and ui.slotPickerButton.label:GetText() == (filtered and filter or "All slots"),
            label .. " lost the saved slot-filter presentation")
        if crossMode then
            assert(pane == "S" and expanded and filtered, label .. " lost the filtered table or open guide across modes")
            assert((ui.endgameModeButton.selected == true) == (active == "endgame")
                and (ui.levelingModeButton.selected == true) == (active == "leveling"), label .. " marked the wrong mode button")
            for _, other in pairs(workspaces) do
                local slotFilters = ui:GetFilters(other.view).slots
                assert(slotFilters and next(slotFilters) == other.filter and slotFilters[other.filter] == true
                    and next(slotFilters, other.filter) == nil, label .. " lost the remembered " .. other.filter .. " filter")
            end
            state.preRaidTop = ui:GetViewState(workspaces.endgame.view).topThree == true
            state.levelingTop = ui:GetViewState(workspaces.leveling.view).topThree == true
        end
        local id = stateId(state)
        checkModel(id, true, label)
        return id
    end

    local function actionButton(title, isDungeon)
        local found
        ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
            if entry.kind == "action" and (isDungeon and entry.activityName == title or not isDungeon and entry.title == title) then
                found = entry
                return false
            end
        end)
        if not found then return end
        local scroll = ui.contentScroll
        local offset = scroll:GetVerticalScroll()
        if found.top < offset or found.bottom > offset + scroll:GetHeight() then
            scroll:SetVerticalScroll(math.min(found.top, scroll:GetVerticalScrollRange()))
            H.settle()
        end
        for _, frame in ipairs(ui.activeRenderFrames) do
            local entry = frame.__bigBisBoundRenderEntry
            if ready(frame) and entry and entry.kind == "action" and entry.title == found.title then
                assert(frame.label.fullText == found.title, "The displayed dungeon action title changed")
                if isDungeon then
                    assert(frame.detail.fullText:find("Darkmaster Gandling", 1, true), "The displayed dungeon lost its leading boss")
                end
                return frame
            end
        end
    end

    local controls = { ["top-three"] = ui.topThreeButton, ["spec-guide"] = ui.statPriority.button,
        ["slot-filter"] = ui.slotPickerButton, ["by-slot"] = ui.groupDropdown.clickCover, dungeons = ui.groupDropdown.clickCover,
        endgame = ui.endgameModeButton, leveling = ui.levelingModeButton }
    local function controlFor(action)
        if action == "clear-filter" then return filterChip(workspaces[ui:GetSelection().mode].filter) end
        if action == "dungeon-details" then return actionButton(dungeon, true) end
        if action == "back" then return actionButton(backTitle, false) end
        return controls[action]
    end

    local function invoke(action, control)
        control:Click()
        if action == "by-slot" or action == "dungeons" then
            assert(menu:IsVisible() and menu.dropdown == ui.groupDropdown, "The native view menu did not open")
            local choice = options[action == "by-slot" and "slot" or "dungeons"]
            assert(ready(choice), "The native menu lost its view choice")
            choice:Click("LeftButton")
        elseif action == "slot-filter" then
            local overlay = assert(ui.slotPickerOverlay)
            local workspace = workspaces[ui:GetSelection().mode]
            local choice = overlay.popup.slots[workspace.slotButton]
            assert(ready(choice) and choice.filterKey == workspace.filter, "The slot picker lost its filter choice")
            choice:Click("LeftButton")
            if overlay:IsVisible() then control:Click() end
        end
    end

    local reporting, publishing
    local function record(phase, code)
        noComparisons(publishing.label .. " " .. phase)
        if reporting then
            print(table.concat({"publication", publishing.source, publishing.action, phase,
                code, code, publishing.execution}, "\t"))
        end
    end

    local publish = ui.PublishGuidePage
    function ui:PublishGuidePage(page)
        local previous = self.guideDisplay
        publish(self, page)
        if publishing and self.guideDisplay ~= previous and self.guideDisplay == page and not page.scrollOnly then
            local phase = publishing.first and "intervening" or "first"
            local label = publishing.label .. " " .. phase .. " " .. publishing.target
            checkModel(publishing.target, false, label)
            checkGuide(stateById[publishing.target], label)
            record(phase, publishing.target)
            publishing.first = true
        end
    end

    local function play(from, action, execution)
        local label = from .. "/" .. action
        assert(observe(label) == from, label .. " started in the wrong state")
        local to = destination(from, action)
        local control = controlFor(action)
        assert(ready(control) == (to ~= nil), label .. " has the wrong control availability")
        if not to then return from end
        local previous = ui.renderModel
        local source, target = stateById[from], stateById[to]
        publishing = {source = from, target = to, action = action, label = label, execution = execution}
        invoke(action, control)
        if not publishing.first then
            local changesTable = source.mode ~= target.mode or source.pane ~= target.pane or source.topThree ~= target.topThree
                or source.filtered ~= target.filtered
            if changesTable and ui.renderModel == previous then
                -- The last published rows stay visible while a new projection is prepared.
                assert(ui.contentPanel:IsVisible(), label .. " hid the previous table while preparing")
                checkGuide(source.mode ~= target.mode and source or target, label .. " held")
                checkModel(from, true, label .. " held")
                record("first", from .. "/held")
            else
                checkModel(to, false, label .. " first")
                checkGuide(target, label .. " first")
                record("first", to)
            end
            publishing.first = true
        end
        H.settle()
        local actual = observe(label .. " settled")
        assert(actual == to, label .. " settled as " .. actual .. " instead of " .. to)
        record("settled", actual)
        publishing = nil
        return actual, to
    end

    local routes = {}
    local function paths(source)
        if routes[source] then return routes[source] end
        local queue, found, index = {source}, {[source] = {}}, 1
        while queue[index] do
            local from = queue[index]
            index = index + 1
            for _, action in ipairs(actions) do
                local to = destination(from, action)
                if to and not found[to] then
                    local path = {unpack(found[from])}
                    path[#path + 1] = action
                    found[to], queue[#queue + 1] = path, to
                end
            end
        end
        routes[source] = found
        return found
    end

    if crossMode then
        -- Seed each workspace's filter through the same mode and slot buttons the walk uses.
        for _, action in ipairs({"leveling", "slot-filter", "endgame", "slot-filter", "spec-guide"}) do
            local control = controlFor(action)
            assert(ready(control), "Cross-mode setup lost " .. action)
            invoke(action, control)
            H.settle()
            noComparisons("setting up cross-mode filters and guide")
        end
    end
    local current = observe("opening Plan 28 routes")
    assert(current == (crossMode and "E00" or "S000"), "The ordered fixture started with unexpected preferences")
    local function reachOrigin()
        reporting = false
        for _, action in ipairs(assert(paths(current)[start], "No route to " .. start)) do
            current = play(current, action)
        end
        reporting = true
    end
    for _, action in ipairs(actions) do
        reachOrigin()
        local expected
        current, expected = play(start, action)
        print(table.concat({"model", "direct", start, action, expected or "unavailable", current}, "\t"))
    end
    if not directOnly then
        reachOrigin()
        dofile("tests/forever_transition_walk.lua")(start, states, paths, play)
    end
    noComparisons("all Plan 28 routes from " .. start)
end
