-- Walk each Browse state through the real controls and check the published view.
return function(scene, start, directOnly)
    local H, ui, mode = scene.harness, scene.ui, scene.mode
    local menu, options, noComparisons = scene.menu, scene.options, scene.noComparisons
    local endgame = mode == "endgame"
    local slot, slotButton, filter = endgame and "Ring" or "Head", endgame and "Finger0" or "Head",
        endgame and "Rings" or "Head"
    local view, normalColumns = endgame and "By Slot" or "Gear Guide", endgame and "phase" or "leveling"
    local dungeon, dungeonRing, dungeonWeapon = "Scholomance", 22433, 22332
    local backTitle = "Back to dungeons"
    local states, stateById = {}, {}
    local actions = {"top-three", "spec-guide", "slot-filter", "clear-filter"}
    if endgame then
        for _, action in ipairs({"by-slot", "dungeons", "dungeon-details", "back"}) do
            actions[#actions + 1] = action
        end
    end

    local function stateId(pane, topThree, guide, filtered)
        return ("%s%d%d%d"):format(pane, topThree and 1 or 0, guide and 1 or 0, filtered and 1 or 0)
    end

    for pane in (endgame and "SDR" or "S"):gmatch(".") do
        for _, topThree in ipairs({false, true}) do
            for _, guide in ipairs({false, true}) do
                for _, filtered in ipairs({false, true}) do
                    local id = stateId(pane, topThree, guide, filtered)
                    states[#states + 1] = id
                    stateById[id] = {pane = pane, topThree = topThree, guide = guide, filtered = filtered}
                end
            end
        end
    end
    assert(stateById[start], "Unknown Plan 28 state " .. start)

    local function destination(from, action)
        local source = stateById[from]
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
        return stateId(pane, topThree, guide, filtered)
    end

    local function ready(control)
        return not not (control and control:IsVisible() and control:IsEnabled())
    end

    local function filterChip()
        local bar = ui.fixedActiveFilterBar
        if not bar or not bar:IsVisible() then return end
        for _, button in ipairs(bar.chipButtons) do
            if button:IsVisible() and button.clear.chip.label == "Slot: " .. filter then return button.clear end
        end
    end

    local function visitMainEntry(entry, state, results, label)
        if entry.dungeon then
            assert(state.pane == "D", label .. " mixed the dungeon summary into another view")
            local group = entry.dungeon
            if group.name == dungeon then
                results.group = group
                assert(group.count == (state.filtered and 1 or 3), label .. " published the wrong Scholomance slot count")
            end
            if state.filtered then
                for _, result in ipairs(group.routes) do
                    assert(result.row.slot == slot, label .. " put an unfiltered target into the dungeon summary")
                end
            end
        elseif entry.kind == "action" and entry.title == backTitle then
            assert(state.pane == "R", label .. " published the dungeon Back action outside details")
            results.back = true
        elseif entry.kind == "row" then
            assert(state.pane ~= "D", label .. " mixed item rows into the dungeon summary")
            local data = assert(entry.data)
            assert(not state.filtered or data.slot == slot, label .. " published an unfiltered gear row")
            results.rows[data.item_id] = true
            results.slots[data.slot] = (results.slots[data.slot] or 0) + 1
            if state.pane == "S" and state.topThree then
                assert(results.slots[data.slot] <= 3, label .. " exceeded Top 3")
            end
        elseif entry.kind == "section" and state.pane == "S" then
            local worn = entry.title and entry.title:find(" · Worn ", 1, true) ~= nil
            assert(not worn or state.topThree, label .. " left a Top 3 heading on the full table")
            results.worn = results.worn or worn
        elseif entry.kind == "note" and state.pane == "R" then
            if entry.text == dungeon then results.dungeon = true end
            if entry.text and entry.text:find("Darkmaster Gandling", 1, true) then results.boss = true end
        end
    end

    local function checkModel(id, settled, label)
        local state, model = stateById[id], assert(ui.renderModel, label .. " lost the gear view")
        local complete = model.complete or model.guideComplete
        local results = {rows = {}, slots = {}}
        ui:VisitListEntries(model, 0, math.huge, function(entry)
            visitMainEntry(entry, state, results, label)
        end)
        if settled then assert(complete, label .. " left the view pending") end
        if not complete then return end
        if state.pane == "D" then
            local group = assert(results.group, label .. " lost the leading Scholomance target")
            local ring, weapon
            for _, target in ipairs(group.routes) do
                ring = ring or target.row.item_id == dungeonRing and target.status == "better"
                weapon = weapon or target.row.item_id == dungeonWeapon and target.status == "better"
            end
            assert(ring and (not not weapon) == not state.filtered, label .. " changed the eligible Scholomance targets")
            assert(not model.columnMode and not ui.contentHeaderHost:IsVisible(),
                label .. " drew gear columns on the dungeon summary")
        else
            assert(model.columnMode == normalColumns and ui.stickyHeaderMode == normalColumns
                and ui.contentHeaderHost:IsVisible(), label .. " lost the gear columns")
            if state.pane == "R" then
                assert(results.back and results.dungeon and results.boss and results.rows[dungeonRing]
                    and (results.rows[dungeonWeapon] == true) == not state.filtered,
                    label .. " published the wrong dungeon items or routes")
            else
                if state.topThree then assert(results.worn, label .. " lost the worn slot headings")
                else assert((results.slots[slot] or 0) > 3, label .. " shortened the full table") end
                assert(next(results.rows), label .. " drew an empty gear table")
            end
        end
    end

    local function checkGuide(expanded, label)
        local guide = ui.statPriority
        assert(scene.priorityLine():find("Protection", 1, true), label .. " lost the selected priority line")
        local visible = guide.details and guide.details:IsVisible() == true or false
        assert(visible == expanded and (guide.expanded == true) == expanded and (guide.button.selected == true) == expanded,
            label .. " lost the Spec guide disclosure state")
        if expanded then
            assert(guide.details.body:GetText():find("Wowhead", 1, true), label .. " omitted the guide reference")
        end
    end

    local function observe(label)
        assert(#H.errors == 0 and not ui.failedRefresh, label .. " " .. table.concat(H.errors, "\n"))
        assert(ui:GetSelection().tab == view and ui:GetSelection().mode == mode, label .. " switched workspace")
        local filters, saved = ui:GetFilters().slots or {}, ui:GetViewState()
        local filtered, topThree = filters[filter] == true, saved.topThree == true
        for key in pairs(filters) do assert(key == filter, label .. " selected an unrelated slot filter") end
        assert(saved.groupBy == "slot" or endgame and saved.groupBy == "dungeons", label .. " lost the saved grouping")
        local focus = ui:GetDungeonFocus()
        assert(not focus or saved.groupBy == "dungeons" and focus == dungeon, label .. " kept the wrong dungeon selected")
        local pane = saved.groupBy == "slot" and "S" or focus and "R" or "D"
        local guide = ui.statPriority
        local expanded = guide.details and guide.details:IsVisible() == true or false
        checkGuide(expanded, label)
        assert(ready(ui.topThreeButton) == (pane == "S") and (pane ~= "S" or (ui.topThreeButton.selected == true) == topThree),
            label .. " lost the saved Top 3 selection")
        assert(ready(filterChip()) == filtered and ui.slotPickerButton.label:GetText() == (filtered and filter or "All slots"),
            label .. " lost the saved slot-filter presentation")
        local id = stateId(pane, topThree, expanded, filtered)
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
        ["slot-filter"] = ui.slotPickerButton, ["by-slot"] = ui.groupDropdown.clickCover, dungeons = ui.groupDropdown.clickCover }
    local function controlFor(action)
        if action == "clear-filter" then return filterChip() end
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
            local choice = overlay.popup.slots[slotButton]
            assert(ready(choice) and choice.filterKey == filter, "The slot picker lost its filter choice")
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
            checkModel(publishing.target, false, publishing.label)
            checkGuide(stateById[publishing.target].guide, publishing.label)
            record(publishing.first and "intervening" or "first", publishing.target)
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
        checkGuide(target.guide, label .. " first")
        if not publishing.first then
            local changesTable = source.pane ~= target.pane or source.topThree ~= target.topThree
                or source.filtered ~= target.filtered
            if changesTable and ui.renderModel == previous then
                -- The last published rows stay visible while a new projection is prepared.
                assert(ui.contentPanel:IsVisible(), label .. " hid the previous table while preparing")
                checkModel(from, false, label .. " held")
                record("first", from .. "/held")
            else
                checkModel(to, false, label .. " first")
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

    local current = observe("opening Plan 28 routes")
    assert(current == "S000", "The ordered fixture must start with the full unfiltered table")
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
