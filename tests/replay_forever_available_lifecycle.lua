-- The dependency boundary delays the planner's result. Player controls,
-- equipment events and every list publication still use the archived runtime.
return function(H, addon, ui, events, dependency, start, directOnly, overlay)
    io.stdout:setvbuf("line")
    local function subscribe()
        local client = os.getenv("BBL_FOREVER_UI_SOURCE")
        if client then
            C_Item = C_Item or {}
            C_QuestLog, C_Spell = C_QuestLog or {}, C_Spell or {}
            C_Item.DoesItemExistByID = function(id) return id == 18718 end
            C_Item.GetItemInfoInstant = C_Item.GetItemInfoInstant or function(id) return id end
            C_Item.IsItemDataCachedByID = function() return false end
            C_Item.RequestLoadItemDataByID = function(id) assert(id == 18718) end
            Mixin = function(destination, source)
                for key, value in pairs(source) do destination[key] = value end
                return destination
            end
            CreateFromMixins = function(source) return Mixin({}, source) end
            CallErrorHandler = geterrorhandler()
            local xpcall51 = xpcall
            xpcall = function(callback, handler, ...)
                local arguments = {...}
                return xpcall51(function() return callback(unpack(arguments)) end, handler)
            end
            local object = client .. "/Interface/AddOns/Blizzard_ObjectAPI/Mainline/"
            assert(loadfile(object .. "AsyncCallbackSystem.lua"))()
            assert(loadfile(object .. "Item.lua"))()
            return function(callback) return Item:CreateFromItemID(18718):ContinueWithCancelOnItemLoad(callback) end
        end
        return function(callback)
            local frame = CreateFrame("Frame")
            frame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
            frame:SetScript("OnEvent", function(_, _, id, success)
                if id ~= 18718 then return end
                frame:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
                callback(id, success)
            end)
            return function() frame:UnregisterEvent("ITEM_DATA_LOAD_RESULT") end
        end
    end
    local listen = subscribe()
    local replied, cancel
    local function arm()
        if cancel then cancel() end
        replied = 0
        cancel = listen(function(id, success)
            replied = replied + 1
            dependency.result(id, success)
        end)
    end
    arm()
    local pending = "Checking available upgrades…"
    local failed = "Availability could not be checked."
    local columns = "Item|Guide rank|Where to go|Owned|"
    local pendingSections = "Head|Neck|Shoulder|Back|Chest|Wrist|Hands|Waist|Legs|Feet|Ring"
    local completeSections = pendingSections .. "|Trinket|Two Hand|Libram"
    local actions = {"available", "drawer", "worse", "clearWorse", "clearAll", "match", "fail", "timeout", "other", "late", "equip"}
    local states = {}
    for phase in ("PRF"):gmatch(".") do
        for flags = 0, 7 do
            states[#states + 1] = ("%s%d%d%d"):format(phase, math.floor(flags / 4), math.floor(flags / 2) % 2, flags % 2)
        end
    end
    local function toggle(flag) return flag == "1" and "0" or "1" end
    local function expected(source, action)
        local phase, availability, worse, drawer = source:match("^(%a)(%d)(%d)(%d)$")
        local flags = availability .. worse .. drawer
        if action == "available" then return phase .. toggle(availability) .. worse .. drawer end
        if action == "drawer" then return phase .. availability .. worse .. toggle(drawer) end
        if action == "worse" and drawer == "1" then return phase .. availability .. toggle(worse) .. drawer end
        if action == "clearWorse" and worse == "1" then return phase .. availability .. "0" .. drawer end
        if action == "clearAll" and (availability == "1" or worse == "1") then return phase .. "000" end
        if action == "match" and phase == "P" then return "R" .. flags end
        if (action == "fail" or action == "timeout") and phase == "P" then return "F" .. flags end
        if action == "other" or action == "late" and phase == "F" then return source end
        if action == "equip" then return "P" .. flags end
    end
    local function affordance(button)
        return button and button:IsVisible() and button:IsEnabled() or false
    end
    local function chip(label)
        for _, card in ipairs(ui.fixedActiveFilterBar.chipButtons) do
            if card:IsVisible() and card.clear.chip.label == label then return card.clear end
        end
    end
    local function control(action)
        if action == "available" then return ui.upgradesViewButton end
        if action == "drawer" then return ui.filterToggleButton end
        if action == "worse" then return ui.hideWorseCheckbox end
        if action == "clearWorse" then return chip("Hide worse than owned") end
        if action == "clearAll" then return ui.fixedActiveFilterBar.clearButton end
    end
    local function request()
        return ui.currentWorkspaceTarget and ui.currentWorkspaceTarget.request
    end
    local function observe()
        local view, filters = ui:GetViewState(), ui:GetFilters()
        local active = request()
        if not active then return "unbound" end
        local phase = active.error and "F" or active.data and "R" or "P"
        assert(view.groupBy == "slot" and view.sort == "stat_rank" and view.sortDirection == "asc"
            and addon:GetCharacterDB().selection.tab == "By Slot" and filters.ownedState == "all")
        return phase .. (view.availableNow and "1" or "0") .. (filters.hideWorseThanOwned and "1" or "0")
            .. (ui.filterDrawerOpen and "1" or "0")
    end
    local function wantPublication(state)
        local phase, selected = state:sub(1, 1), state:sub(2, 2) == "1"
        local status = (selected and phase == "P") and pending or (selected and phase == "F") and failed
        local filtered = selected and phase == "R"
        return (filtered and "18718" or "18718,22334") .. "/" .. (status or (filtered and "1 result" or "2 results"))
    end
    local function verify(event)
        assert(event.mode == "phase" and event.columns == columns, "Availability lifecycle replaced the gear-table columns")
        assert(event.group == (event.complete and completeSections or pendingSections),
            "Availability lifecycle changed slot grouping: " .. event.group)
        assert(event.painted[18718], "The visible Head row was not painted")
        for id, item in pairs(event.painted) do
            assert(item.texture == 100000 + id and item.color and item.source ~= "" and item.grade ~= "",
                "Availability lifecycle lost item art, color, acquisition or rank for " .. id)
        end
        return event.list .. "/" .. event.status
    end
    local function changeEquipment()
        arm()
        dependency.equip()
        H.fireEvent("PLAYER_EQUIPMENT_CHANGED", 11, true)
    end

    if overlay then
        local function reply(id, success)
            local before = replied
            H.fireEvent("ITEM_DATA_LOAD_RESULT", id, success)
            return replied - before
        end
        return overlay.replay(H, addon, ui, events, dependency.display, verify, reply, changeEquipment,
            overlay.menu, overlay.options, overlay.mouse, start, directOnly, overlay.holdReturn)
    end
    local function waitFor(predicate, timeout, checkFrame)
        local errors = #H.errors
        for frame = 1, timeout and 630 or 120 do
            H.now = H.now + 1 / 60
            H.tick()
            for index = errors + 1, #H.errors do
                local message = H.errors[index]
                assert(message:find("Fixture availability lookup failed", 1, true)
                    or message:find("Preparation stopped making progress", 1, true), message)
            end
            local display = checkFrame(frame)
            if predicate(frame, display) then return display end
        end
        error("Availability lifecycle did not publish its expected state: " .. observe()
            .. " / " .. verify(events[#events]))
    end

    local function play(source, action, execution)
        assert(observe() == source)
        local target = expected(source, action)
        local destination = target or source
        local previous, nextPublication = request(), #events + 1
        local want, old = wantPublication(destination), wantPublication(source)
        local noPublication = action == "other" or action == "late"
        local function emit(phase, expectedDisplay, actual)
            local fields = {"publication", source, action, phase, expectedDisplay, actual}
            fields[7] = execution
            print(table.concat(fields, "\t"))
        end
        local displayedTarget = false
        local function checkDisplay(actual)
            if actual == want then displayedTarget = true end
            local accepted = displayedTarget and want or old
            assert(actual == accepted, source .. "/" .. action .. " published " .. actual .. ", expected " .. accepted)
            return accepted
        end
        local function checkPublications(phase)
            assert(not noPublication or #events < nextPublication, "An unrelated or late event republished the table")
            while nextPublication <= #events do
                local actual = verify(events[nextPublication])
                emit(phase, checkDisplay(actual), actual)
                nextPublication = nextPublication + 1
            end
        end
        local button = control(action)
        if action == "available" or action == "drawer" or action == "worse" or action == "clearWorse" or action == "clearAll" then
            assert(affordance(button) == (target ~= nil), source .. "/" .. action .. " availability")
            if target then button:Click() end
        elseif target then
            if action == "equip" then
                changeEquipment()
            elseif action == "match" or action == "fail" then
                H.fireEvent("ITEM_DATA_LOAD_RESULT", 18718, action == "match")
                assert(replied == 1, "The matching native item callback did not arrive once")
            elseif noPublication then
                local count = replied
                H.fireEvent("ITEM_DATA_LOAD_RESULT", action == "other" and 2901 or 18718, true)
                assert(replied == count + (action == "late" and count == 0 and 1 or 0),
                    "The item response resolved the wrong request or resolved it twice")
            end
        end
        checkPublications("immediate")
        local settled = waitFor(function(frame, display)
            local active = request()
            local projection = active and active.displayProjection
            local latest = events[#events]
            return (not noPublication or frame >= 3) and observe() == destination and (action ~= "equip" or active ~= previous)
                and latest.request == active and latest.complete == (destination:sub(1, 1) == "R")
                and not not (ui.filterDrawer and ui.filterDrawer:IsVisible()) == (destination:sub(4, 4) == "1")
                and not ui.guideStage and not ui.browseDisplayPending and not ui.layoutScheduled
                and not (projection and projection.job) and display == want
        end, action == "timeout" and target, function(frame)
            checkPublications(frame == 1 and "immediate" or "intervening")
            local display = verify(dependency.display())
            local accepted = checkDisplay(display)
            if frame == 1 then emit("first", accepted, display) end
            return display
        end)
        assert(action == "equip" or request() == previous, "A filter or item event restarted the availability request")
        local actual = observe()
        emit("settled", destination .. ":" .. want, actual .. ":" .. settled)
        return actual, target
    end
    local function paths(source)
        local queue, routes, index = {source}, {[source] = {}}, 1
        while queue[index] do
            local origin = queue[index]
            index = index + 1
            for _, action in ipairs(actions) do
                local nextState = expected(origin, action)
                if nextState and not routes[nextState] then
                    local steps = {unpack(routes[origin])}
                    steps[#steps + 1] = action
                    queue[#queue + 1], routes[nextState] = nextState, steps
                end
            end
        end
        return routes
    end
    local current = observe()
    assert(current == "P10" .. (ui.filterDrawerOpen and "1" or "0"))
    assert(verify(events[1]) == wantPublication(current), "The initial pending publication changed")
    local function visit(target)
        for _, action in ipairs(assert(paths(current)[target], current .. " cannot reach " .. target)) do
            current = play(current, action)
        end
        assert(observe() == target)
    end
    for _, action in ipairs(actions) do
        visit(start)
        local target
        current, target = play(start, action)
        print(table.concat({"model", "direct", start, action, target or "unavailable", current}, "\t"))
    end
    if directOnly then return end
    visit(start)
    dofile("tests/forever_transition_walk.lua")(start, states, paths, play)
end
