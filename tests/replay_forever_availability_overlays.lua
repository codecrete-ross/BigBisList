-- Keep the selected By Slot view and filter fixed while its item request
-- finishes under Compare, Settings, or Settings over Compare.
return function(H, addon, ui, publications, display, verify, reply, changeEquipment, menu, options, mouse, start, directOnly, holdReturn)
    local states, attempts = {}, {}
    local settings = {L = "S", C = "T", S = "S", T = "T"}
    local back = {C = "L", S = "L", T = "C"}
    local labels = {S = "Back to BiS List", T = "Back to comparison"}
    local finishing, columns = "Finishing display", "Item|Wowhead|For you|Where to go|Owned|"
    local status = {P = "18718,22334/Checking available upgrades…", R = "18718/1 result",
        F = "18718,22334/Availability could not be checked."}
    for pane in ("LCST"):gmatch(".") do
        for phase in ("PRF"):gmatch(".") do
            local state = pane .. phase
            states[#states + 1] = state
            attempts[state] = {"compare", "settings", "back", "match", "fail", "timeout", "other", "duplicate"}
            if pane == "L" then attempts[state][#attempts[state] + 1] = "equip" end
        end
    end

    local function predict(source, action)
        local pane, phase = source:sub(1, 1), source:sub(2, 2)
        if action == "settings" then return settings[pane] .. phase end
        if action == "back" and back[pane] then return back[pane] .. phase end
        if action == "compare" and pane == "L" then return "C" .. phase end
        if action == "equip" then return pane .. "P" end
        if phase == "P" then
            if action == "match" then return pane .. "R" end
            if action == "fail" or action == "timeout" then return pane .. "F" end
        end
        if action == "other" or action == "duplicate" and phase ~= "P" then return source end
    end

    local function ready(frame) return frame and frame:IsVisible() and frame:IsEnabled() or false end
    local function headRow()
        for _, frame in ipairs(ui.activeRenderFrames or {}) do
            if ready(frame) and ui:IsCurrentRenderFrame(frame) and frame.boundData and frame.boundData.item_id == 18718 then
                return frame
            end
        end
    end
    local function request()
        local workspace = ui.workspaceTargets["endgame/By Slot"]
        return workspace and workspace.request
    end
    local function phase()
        local active = request()
        return active and (active.error and "F" or active.data and "R" or "P")
    end
    local function observe(pane)
        local saved, view = addon:GetCharacterDB().selection, ui:GetViewState("By Slot")
        assert(saved.tab == "By Slot" and saved.spec == "Retribution" and saved.phase == "PR"
            and view.availableNow and view.groupBy == "slot" and view.sort == "stat_rank" and view.sortDirection == "asc")
        local listed = ui.contentRegion:IsVisible() and ui.contentPanel:IsVisible()
        local settingsShown = ui.settingsPanel and ui.settingsPanel:IsVisible()
        local comparisonShown = ui.comparisonFrame and ui.comparisonFrame:IsVisible()
        assert(not ui.details:IsVisible(), "The availability transition opened the item inspector")
        if pane == "L" then
            assert(listed and not settingsShown and not comparisonShown, "By Slot was absent on its visible frame")
            local visible = display()
            if not ui.contentListLayer:IsVisible() then
                assert(not next(visible.painted) and ui.contentHeaderHost:IsVisible() and visible.columns == columns
                    and ui.resultCountText:IsVisible() and visible.status == finishing,
                    "The deferred return lost its normal header or finishing notice")
                return finishing
            end
            visible = verify(visible)
            assert((assert(headRow()).availableAction ~= nil) == (visible == status.R),
                "The availability action did not follow the painted Head row")
            return visible
        elseif pane == "C" then
            local comparison = assert(ui.slotComparison)
            assert(comparisonShown and not listed and not settingsShown and ready(ui.comparisonBackButton)
                and comparison.slot == "Head" and comparison.focusKey == "18718"
                and comparison.reference.slotKey == "Head" and ui.comparisonBackButton.label:GetText() == "Back to BiS List",
                "Head Compare lost its row, equipment reference or origin during availability")
            if comparison.poolJob then
                assert(#comparison.entries == 1 and comparison.entries[1].title == "Comparing gear for this slot…")
                return "Head/18718/pending"
            end
            assert(#comparison.entries > 0, "The Head comparison lost its entries")
            return "Head/18718"
        end
        assert(settingsShown and not listed and not comparisonShown and ready(ui.settingsBackButton)
            and not ui.tabBar:IsVisible() and (ui.slotComparison ~= nil) == (pane == "T"),
            "Settings showed the wrong origin during availability")
        return ui.settingsBackButton.label:GetText()
    end
    local function want(pane, result)
        return pane == "L" and status[result] or pane == "C" and "Head/18718" or labels[pane]
    end

    local delayedReturn
    local function play(source, action, execution)
        local origin, oldPhase = source:sub(1, 1), source:sub(2, 2)
        assert(phase() == oldPhase and observe(origin) == want(origin, oldPhase), "The prior action was not settled")
        local target = predict(source, action)
        local destination = target or source
        local pane, result = destination:sub(1, 1), destination:sub(2, 2)
        local oldRequest, last, knownErrors = request(), #publications, #H.errors
        local complete = want(pane, result)
        local checkFirstReturn = action == "back" and pane == "L" and target
        local priorDisplay = origin == pane and want(origin, oldPhase)
        local wasStale = checkFirstReturn and origin == "C" and result ~= "P"
            and verify(publications[last]) ~= complete
        local waitOneDraw = holdReturn and wasStale and not delayedReturn
        local reachedDisplay, final
        local function emit(kind, expected, actual)
            local fields = {"publication", source, action, kind, expected, actual}
            fields[7] = execution
            print(table.concat(fields, "\t"))
        end
        local function inspectList(value, kind)
            if value == complete then reachedDisplay = true end
            local expected = (reachedDisplay or checkFirstReturn) and complete or priorDisplay or complete
            assert(value == expected, source .. "/" .. action .. " showed stale availability on the " .. kind
                .. " draw: " .. value .. " expected " .. expected)
            return expected
        end

        local control = action == "settings" and ui.settingsButton
            or action == "back" and (origin == "C" and ui.comparisonBackButton or ui.settingsBackButton)
        if action == "settings" or action == "back" then
            assert(ready(control) == (target ~= nil), source .. "/" .. action .. " control availability")
            if target then
                mouse("LeftButton")
                control:Click()
            end
        elseif action == "compare" then
            local row = headRow()
            assert((row ~= nil) == (target ~= nil), source .. "/compare row availability")
            if target then
                mouse("RightButton")
                row:GetScript("OnMouseUp")(row, "RightButton")
                assert(menu:IsVisible() and menu.dropdown == ui.itemActionMenu)
                mouse("LeftButton", true)
                local choose = options["Compare slot"]
                assert(ready(choose), "The Head row omitted the native Compare choice")
                choose:Click()
                assert(not menu:IsVisible())
            end
        elseif action == "equip" then
            changeEquipment()
        elseif target and (action == "match" or action == "fail") then
            assert(reply(18718, action == "match") == 1, "The matching native item result did not reach its listener")
        elseif action == "other" then
            assert(reply(2901, true) == 0, "A different item reached the availability listener")
        elseif target and action == "duplicate" then
            assert(reply(18718, true) <= 1, "A duplicate item result reached multiple listeners")
        end

        if checkFirstReturn then
            local callback = display()
            local physical = {}
            for item in pairs(callback.painted) do physical[#physical + 1] = item end
            table.sort(physical)
            print(table.concat({"callback", source, action, table.concat(physical, ","), callback.columns, callback.status}, "\t"))
        end
        if waitOneDraw then
            local queued = assert(ui.refreshJob, "Compare Back did not queue the resolved availability projection")
            queued.notBeforeFrame = H.now + 1 / 60
            delayedReturn = true
        end

        local quiet = action == "other" or action == "duplicate"
        for frame = 1, action == "timeout" and target and 630 or 120 do
            H.now = H.now + 1 / 60
            H.tick()
            for index = knownErrors + 1, #H.errors do
                local message = H.errors[index]
                assert(action == "fail" and message:find("Fixture availability lookup failed", 1, true)
                    or action == "timeout" and message:find("Preparation stopped making progress", 1, true), message)
            end
            assert((pane == "L" and not quiet) or last == #publications,
                "An inactive list or unrelated event published a table")
            while last < #publications do
                last = last + 1
                local value = verify(publications[last])
                emit("intervening", inspectList(value, frame == 1 and "first" or "intervening"), value)
            end
            local seen = observe(pane)
            local expected = complete
            if pane == "L" then
                if wasStale and not reachedDisplay and seen == finishing then
                    expected = finishing
                else
                    expected = inspectList(seen, frame == 1 and "first" or "intervening")
                end
            elseif pane == "C" and seen == "Head/18718/pending" then
                expected = seen
            end
            assert(seen == expected, "The overlay displayed a different surface or return action")
            if frame == 1 then emit("first", expected, seen) end
            if waitOneDraw then
                if frame == 1 then assert(seen == finishing, "The delayed return skipped its protected first frame") end
                if frame == 2 then
                    assert(seen == complete, "The resolved availability was missing on the first eligible table draw")
                    print(table.concat({"eligible-table-draw", source, action, frame, seen}, "\t"))
                end
            end
            local active = request()
            local projection = active and active.displayProjection
            if seen == complete and phase() == result and (not quiet or frame >= 3)
                and not (pane == "L" and (ui.guideStage or ui.browseDisplayPending or projection and projection.job)) then
                final = seen
                break
            end
        end
        assert(final, source .. "/" .. action .. " did not settle at " .. destination)
        assert(action == "equip" and request() ~= oldRequest or action ~= "equip" and request() == oldRequest,
            "An overlay, item completion or equipment change used the wrong availability request")
        local current = pane .. phase()
        emit("settled", destination .. ":" .. complete, current .. ":" .. final)
        return current, target
    end

    local function paths(source)
        local queue, routes, index = {source}, {[source] = {}}, 1
        while queue[index] do
            local origin = queue[index]
            index = index + 1
            for _, action in ipairs(attempts[origin]) do
                local destination = predict(origin, action)
                if destination and not routes[destination] then
                    local steps = {unpack(routes[origin])}
                    steps[#steps + 1] = action
                    queue[#queue + 1], routes[destination] = destination, steps
                end
            end
        end
        return routes
    end

    local current = "L" .. phase()
    assert(current == "LP" and observe("L") == status.P)
    local function visit(destination)
        for _, action in ipairs(assert(paths(current)[destination])) do current = play(current, action) end
    end
    for _, action in ipairs(assert(attempts[start])) do
        visit(start)
        local target
        current, target = play(start, action)
        print(table.concat({"model", "direct", start, action, target or "unavailable", current}, "\t"))
    end
    assert(not holdReturn or delayedReturn, "The delayed return control never held a frame")
    if directOnly then return end
    visit(start)
    dofile("tests/forever_transition_walk.lua")(start, states, paths, play)
end
