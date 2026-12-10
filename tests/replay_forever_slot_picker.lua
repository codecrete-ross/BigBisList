-- Cross the visible slot menu and its saved choices with My Gear and availability.
return function(H, ui, publications, columns, start, escape)
    local tabs = {list = "By Slot", gear = "Equipped"}
    local actions = {"picker", "head", "ring", "all", "available", "gear", "list", "inside", "outside", "escape"}
    local states = {}
    for page in ("LPG"):gmatch(".") do
        for head in ("01"):gmatch(".") do
            for ring in ("01"):gmatch(".") do
                for available in ("01"):gmatch(".") do
                    states[#states + 1] = page .. head .. ring .. available
                end
            end
        end
    end
    local function choose(value) return value == "1" and "0" or "1" end
    local function predict(from, action)
        local page, head, ring, available = from:match("(.)(.)(.)(.)")
        if action == "picker" and page ~= "G" then page = page == "L" and "P" or "L"
        elseif action == "head" and page == "P" then head = choose(head)
        elseif action == "ring" and page == "P" then ring = choose(ring)
        elseif action == "all" and page == "P" then head, ring = "0", "0"
        elseif action == "available" and page ~= "G" then page, available = "L", choose(available)
        elseif action == "gear" then page = "G"
        elseif action == "list" then page = "L"
        elseif action == "inside" and page == "P" then return from
        elseif (action == "outside" or action == "escape") and page == "P" then page = "L"
        else return end
        return page .. head .. ring .. available
    end

    local function enabled(control) return not not (control and control:IsVisible() and control:IsEnabled()) end
    local function observe()
        local overlay = ui.slotPickerOverlay
        local shown = not not (overlay and overlay:IsVisible())
        local menuOpen = Menu.GetManager():IsAnyMenuOpen()
        assert(shown == menuOpen and (ui.slotPickerButton.selected == true) == shown,
            "The slot picker display and native menu ownership diverged")
        local filters = ui:GetFilters(tabs.list)
        for slot in pairs(filters.slots or {}) do assert(slot == "Head" or slot == "Rings", slot) end
        local head, ring = not not filters.slots.Head, not not filters.slots.Rings
        local available = ui:GetViewState(tabs.list).availableNow == true
        local tab = ui:GetSelection().tab
        local page
        if tab == tabs.gear then
            assert(not shown and ui.gearFrame:IsVisible())
            page = "G"
        else
            assert(tab == tabs.list)
            page = shown and "P" or "L"
        end
        if shown then
            local popup = overlay.popup
            assert(popup.slots.Head.filterKey == "Head" and popup.slots.Finger0.filterKey == "Rings")
            assert((popup.slots.Head.selected == true) == head and (popup.slots.Finger0.selected == true) == ring
                and (popup.allButton.selected == true) == (not head and not ring), "The slot marks disagreed with the saved choices")
        end
        assert(#H.errors == 0, table.concat(H.errors, "\n"))
        return page .. (head and "1" or "0") .. (ring and "1" or "0") .. (available and "1" or "0")
    end

    local selectors = {head = "Head", ring = "Finger0"}
    local function play(from, action, execution)
        assert(observe() == from)
        local first = #publications
        local target = predict(from, action)
        local popup = ui.slotPickerOverlay and ui.slotPickerOverlay.popup
        if action == "outside" or action == "inside" then
            escape.mouse(action, ui)
        elseif action == "escape" then
            escape.casting = true
            local previous = escape.attempts
            escape.press()
            assert(escape.attempts == previous + (target and 0 or 1) and escape.casting == (target ~= nil)
                and not GameMenuFrame:IsShown(), "Escape was captured by the wrong menu owner")
        else
            local control = ({picker = ui.slotPickerButton, available = ui.upgradesViewButton,
                gear = ui.tabButtons[tabs.gear], list = ui.tabButtons[tabs.list],
                all = popup and popup.allButton})[action]
            if selectors[action] then control = popup and popup.slots[selectors[action]] end
            assert(enabled(control) == (target ~= nil), from .. "/" .. action .. " availability")
            if target then
                escape.mouse(action == "picker" and "opener" or (selectors[action] or action == "all") and "inside" or "outside", ui)
                control:Click()
            end
        end
        if action == "picker" or action == "inside" or action == "outside" or action == "escape" then
            assert(observe() == (target or from), from .. "/" .. action .. " missed its first picker publication")
        end
        local expectedState = target or from
        local function checkFrame()
            local actual = observe()
            assert(actual == expectedState, from .. "/" .. action .. " published " .. actual .. " instead of " .. expectedState)
            return actual
        end
        local function publication(stage)
            local fields = {"publication", from, action, stage, expectedState, checkFrame()}
            fields[7] = execution
            print(table.concat(fields, "\t"))
        end
        H.now = H.now + 1 / 60
        H.tick()
        publication("first")
        local tick = H.tick
        function H.tick(...)
            local active = tick(...)
            checkFrame()
            return active
        end
        H.settle()
        H.tick = tick
        publication("settled")
        local actual = checkFrame()
        local page, head, ring, available = actual:match("(.)(.)(.)(.)")
        local items = {}
        if head == "1" or ring == "0" then items[#items + 1] = "18718" end
        if available == "0" and (ring == "1" or head == "0") then items[#items + 1] = "22334" end
        local expected = table.concat(items, ",")
        if page == "G" then
            assert(#publications == first, "My Gear published a hidden slot-picker list")
        else
            for index = math.min(first + 1, #publications), #publications do
                local event = publications[index]
                assert(event.list == expected and event.mode == "phase" and event.columns == columns,
                    from .. "/" .. action .. " published incorrect slot list " .. event.list)
            end
        end
        return actual, target
    end

    local function paths(from)
        local queue, routes, nextIndex = {from}, {[from] = {}}, 1
        while nextIndex <= #queue do
            local current = queue[nextIndex]
            nextIndex = nextIndex + 1
            for _, action in ipairs(actions) do
                local target = predict(current, action)
                if target and not routes[target] then
                    local path = {unpack(routes[current])}
                    path[#path + 1] = action
                    queue[#queue + 1], routes[target] = target, path
                end
            end
        end
        return routes
    end
    local current = observe()
    local function visit(target)
        local route = assert(paths(current)[target], "Unreachable slot-picker state " .. target)
        for _, move in ipairs(route) do current = play(current, move) end
        assert(current == target)
    end
    for _, action in ipairs(actions) do
        visit(start)
        local destination
        current, destination = play(start, action)
        print(table.concat({"model", "direct", start, action, destination or "unavailable", current}, "\t"))
    end
    visit(start)
    local suites = (os.getenv("BBL_REPLAY_SUITE") or "tests") .. "/"
    dofile(suites .. "forever_transition_walk.lua")(start, states, paths, play)
end
