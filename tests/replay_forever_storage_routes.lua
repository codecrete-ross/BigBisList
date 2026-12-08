-- An unchanged, exact Band of Mending remains visible beside four workspaces and the availability filter.
return function(evidence, item, row, enter, leave, start)
    local H, addon, tip = evidence.harness, BigBiSList, GameTooltip
    local ui = addon.UI
    local tabs = {L = "By Slot", W = "Wishlist", G = "Equipped"}
    local actions = {"open", "close", "hover", "leave", "list", "wishlist", "gear", "compare", "back",
        "availability", "otherFact", "matchingFact"}
    local tabActions = {list = "L", wishlist = "W", gear = "G"}
    local states = {}
    for _, page in ipairs({"L", "W", "G", "C"}) do
        for _, workspace in ipairs({page, page:lower()}) do
            for _, hover in ipairs({"0", "1"}) do
                for _, available in ipairs({"0", "1"}) do states[#states + 1] = workspace .. hover .. available end
            end
        end
    end
    table.sort(states)

    local function expected(source, action)
        local workspace, hover, available = source:match("^(.)(.)(.)$")
        local page = workspace:upper()
        local open = workspace == page
        if action == "open" and not open then return page .. hover .. available end
        if action == "close" and open then return page:lower() .. hover .. available end
        if action == "hover" and hover == "0" then return workspace .. "1" .. available end
        if action == "leave" and hover == "1" then return workspace .. "0" .. available end
        if open and tabActions[action] then return tabActions[action] .. hover .. available end
        if open and page == "G" and action == "compare" then return "C" .. hover .. available end
        if open and page == "C" and action == "back" then return "G" .. hover .. available end
        if open and page == "L" and action == "availability" then return "L" .. hover .. (available == "0" and "1" or "0") end
        if action == "otherFact" or action == "matchingFact" then return source end
    end

    local function observeBag()
        local visible = tip:IsShown() and tip:GetOwner() == row
        local widget = row.cornerPlugins and row.cornerPlugins.big_bis_list
        if evidence.host == "native" then
            for _, frame in ipairs(H.frames) do
                if frame.parent == row and frame.visualKey and frame.icon and frame.background then widget = frame; break end
            end
        end
        assert(widget and widget:IsVisible(), "The Band badge flickered during a workspace and hover transition")
        if visible then
            local state, text = assert(tip.__bigBisListState), H.tooltipText(tip)
            assert(state.itemId == item.itemID and state.settled and text:find("Threat best owned", 1, true)
                and text:find("Survivability downgrade", 1, true), "The connected hover lost the exact saved comparison")
        end
        assert(#H.errors == 0, table.concat(H.errors, "\n"))
        return visible and "1" or "0"
    end

    local publications = 0
    local targetAvailability
    local function availability()
        return ui:GetViewState(tabs.L).availableNow == true and "1" or "0"
    end
    local render = ui.RenderListModel
    function ui:RenderListModel(model)
        local serial = self.renderModelSerial
        render(self, model)
        if self.renderModelSerial ~= serial and self:GetSelection().tab == tabs.L and self:IsWindowRequested() then
            assert(self.stickyHeaderMode == "phase", "The connected storage route published a headerless gear table")
            assert(not targetAvailability or availability() == targetAvailability,
                "A gear-table publication changed the availability selection")
            for _, entry in ipairs(self.renderModel.entries) do
                assert(entry.kind ~= "row" or entry.mode == "phase", "An action-only row replaced a storage route's gear row")
            end
            publications = publications + 1
        end
    end

    local function observe()
        local tab, page = ui:GetSelection().tab
        for key, name in pairs(tabs) do if tab == name then page = key; break end end
        local open = ui:IsWindowRequested()
        if ui:IsSlotComparisonOpen() then
            local comparison = ui.slotComparison
            assert(page == "G" and comparison.origin.label == "My Gear" and comparison.slot == "Ring"
                and comparison.reference and comparison.reference.slotKey == "Finger1")
            if open then assert(ui.comparisonBackButton:IsVisible()) end
            page = "C"
        elseif open and page == "G" then assert(ui.gearFrame:IsVisible()) end
        page = assert(page, "Unexpected workspace " .. tostring(tab))
        return (open and page or page:lower()) .. observeBag() .. availability()
    end

    local function available(control)
        return control and control:IsVisible() and control:IsEnabled() or false
    end

    local function play(source, action)
        assert(observe() == source)
        local target = expected(source, action)
        local tab = tabActions[action] and ui.tabButtons and ui.tabButtons[tabs[tabActions[action]]]
        if tabActions[action] then assert(available(tab) == (target ~= nil), source .. "/" .. action .. " control availability") end
        if action == "back" then
            assert(available(ui.comparisonBackButton) == (target ~= nil), source .. " Compare back control availability")
        elseif action == "availability" then
            assert(available(ui.upgradesViewButton) == (target ~= nil), source .. " Available now control availability")
        end
        if target then
            targetAvailability = target:sub(3, 3)
            local before = evidence.read().scores
            if action == "open" or action == "close" then SlashCmdList.BIGBISLIST("")
            elseif action == "hover" then enter()
            elseif action == "leave" then leave()
            elseif tab then tab:Click()
            elseif action == "compare" then
                local slot = ui.gearFrame.slots.Finger1
                assert(available(slot))
                slot:Click()
                evidence.drain(evidence.fps, observeBag)
                local compare = ui.gearFrame.summary.statCompare
                assert(available(compare))
                compare:Click()
            elseif action == "back" then ui.comparisonBackButton:Click()
            elseif action == "availability" then ui.upgradesViewButton:Click()
            else H.fireEvent("ITEM_DATA_LOAD_RESULT", action == "matchingFact" and item.itemID or 2901, true) end
            local hover = target:sub(2, 2)
            assert(observeBag() == hover, source .. "/" .. action .. " changed the bag's first publication")
            if action == "hover" then
                assert(evidence.read().scores == before, "The first connected hover repeated the saved comparison")
            end
            evidence.drain(evidence.fps, function()
                assert(observeBag() == hover, source .. "/" .. action .. " changed an intervening bag publication")
            end)
            targetAvailability = nil
        end
        local actual = observe()
        assert(actual == (target or source), source .. "/" .. action .. " reached " .. actual .. " instead of " .. (target or source))
        return actual, target
    end

    local function paths(source)
        local queue, routes, index = {source}, {[source] = {}}, 1
        while index <= #queue do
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
        local sequence = assert(paths(current)[destination], "No route from " .. current .. " to " .. destination)
        for _, action in ipairs(sequence) do current = play(current, action) end
        assert(current == destination)
        return table.concat(sequence, ",")
    end
    for _, action in ipairs(actions) do
        route(start)
        local destination
        current, destination = play(start, action)
        print(table.concat({"model", "direct", start, action, destination or "unavailable", current}, "\t"))
    end
    for _, destination in ipairs(states) do
        route(start)
        local sequence = route(destination)
        print(table.concat({"model", "pair", start, sequence, destination, current}, "\t"))
    end
    print("storage routes passed", evidence.host, start, "gear-table publications", publications)
end
