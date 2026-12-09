-- The same saved Band advice crosses By Slot, My Gear, Compare and Tooltips.
-- Exact archived 08840a1e observations on both hosts, with the Protection
-- capture's other filters held fixed. These counts and two ordered fingerprints
-- represent only item and slot data from the two tables.
local expectedRows = {
    ["0"] = "146/675286009/686481317",
    ["1"] = "1/2133171318/1899203562",
}

return function(evidence, item, owner, enter, leave, start)
    local H, addon, tooltip = evidence.harness, BigBiSList, GameTooltip
    local ui, native = addon.UI, evidence.native
    local profile = addon:GetAccountDB().profile.tooltips
    local settingsFor, returnTo = {L = "S", G = "T", C = "U"}, {S = "L", T = "G", U = "C"}
    local tabs = {L = "By Slot", G = "Equipped"}
    local actions = {"list", "gear", "compare", "settings", "back", "tooltip", "hover", "leave",
        "matchingFact", "otherFact", "enableAndLeave", "availability"}
    local states = {}
    for pane in ("LGCSTU"):gmatch(".") do
        for flags = 0, 7 do
            local enabled, hover, available = math.floor(flags / 4), math.floor(flags / 2) % 2, flags % 2
            states[#states + 1] = pane .. enabled .. hover .. available
        end
    end
    local function expected(source, action)
        local pane, enabled, hover, available = source:match("^(.)(.)(.)(.)$")
        local to = action == "settings" and (settingsFor[pane] or pane)
            or action == "back" and (returnTo[pane] or pane == "C" and "G")
            or not returnTo[pane] and (action == "list" and "L" or action == "gear" and "G"
                or action == "compare" and pane == "G" and "C")
        if to then return to .. enabled .. hover .. available end
        if action == "tooltip" and returnTo[pane] then
            return pane .. (enabled == "1" and "0" or "1") .. hover .. available
        end
        if action == "hover" and hover == "0" then return pane .. enabled .. "1" .. available end
        if action == "leave" and hover == "1" then return pane .. enabled .. "0" .. available end
        if action == "enableAndLeave" and returnTo[pane] and enabled == "0" and hover == "1" then
            return pane .. "10" .. available
        end
        if action == "availability" and pane == "L" then
            return pane .. enabled .. hover .. (available == "1" and "0" or "1")
        end
        if action == "matchingFact" or action == "otherFact" then return source end
    end
    local function available(control)
        return control and control:IsVisible() and control:IsEnabled() or false
    end
    local function click(control)
        assert(available(control), "The connected workspace control is unavailable")
        control:Click()
    end
    local function checkbox()
        for _, field in ipairs(ui.settingsWidgetPools.toggle or {}) do
            if available(field.button) and field.label:GetText() == "Show Big BiS List info in item tooltips" then
                return field.button
            end
        end
    end
    local badge = owner.cornerPlugins and owner.cornerPlugins.big_bis_list
    if evidence.host == "native" then
        for _, frame in ipairs(H.frames) do
            if frame.parent == owner and frame.visualKey and frame.icon and frame.background then badge = frame; break end
        end
    end
    assert(badge and badge:IsVisible(), "The storage and Settings replay needs an already-badged Band")
    local glyph, tone = badge.icon.texture, badge.background.colorTexture
    local function advice()
        local color = badge.background.colorTexture
        assert(badge:IsVisible() and badge.icon.texture == glyph and color[1] == tone[1] and color[2] == tone[2]
            and color[3] == tone[3], "The Band badge changed during a connected Settings transition")
        assert(#H.errors == 0, table.concat(H.errors, "\n"))
        if not tooltip:IsShown() then return "hidden" end
        assert(tooltip:GetOwner() == owner, "The connected workspace replaced the native tooltip owner")
        local info, text = tooltip:GetPrimaryTooltipInfo(), H.tooltipText(tooltip)
        assert(info and info.tooltipData.id == item.itemID and text:find("Band of Mending", 1, true))
        if #H.tooltipSectionLines(tooltip) == 0 then return "native" end
        local state = tooltip.__bigBisListState
        assert(state and state.itemId == item.itemID and state.settled
            and text:find("Threat best owned", 1, true) and text:find("Survivability downgrade", 1, true),
            "A connected Settings publication lost the exact Band comparison")
        return "ready"
    end
    local function expectedAdvice(state)
        if state:sub(3, 3) == "0" then return "hidden" end
        return state:sub(2, 2) == "1" and "ready" or "native"
    end
    local function tooltipSection()
        assert(ui.settingsPanel:IsVisible())
        click(ui.settingsWidgetPools.navigation[1].buttons.tooltips)
    end

    assert(item.itemID == 22334 and advice() == "ready")
    SlashCmdList.BIGBISLIST("")
    evidence.drain(evidence.fps, function() assert(advice() == "ready") end)
    local function availability()
        local view, filters = ui:GetViewState(tabs.L), ui:GetFilters(tabs.L)
        assert(view.sort == "stat_rank" and view.sortDirection == "asc" and view.groupBy == "slot"
            and filters.ownedState == "missing" and filters.hideWorseThanOwned,
            "The connected route changed a companion filter, group, or sort")
        return view.availableNow and "1" or "0"
    end
    local tableSerial, tableRows
    local function verifyTable(choice)
        local model = ui.renderModel
        assert(model and model.columnMode == "phase" and model.complete and ui.stickyHeaderMode == "phase"
            and ui.contentHeaderHost:IsVisible(), "A connected By Slot publication lost its ordinary gear table")
        local columns = {}
        for _, button in ipairs(ui.stickyColumnHeader.columnButtons) do
            if button:IsVisible() then columns[#columns + 1] = button.label:GetText() end
        end
        assert(table.concat(columns, "|") == "Item|Guide rank|Where to go|Owned|",
            "A connected By Slot publication changed its visible columns")
        if tableSerial ~= ui.renderModelSerial then
            local rows = {}
            ui:VisitListEntries(model, 0, math.huge, function(entry)
                assert(entry.kind ~= "action" and entry.kind ~= "item-action", "An action replaced the connected gear table")
                if entry.kind == "row" then
                    assert(entry.mode == "phase" and entry.data, "A connected gear row lost its ordinary columns")
                    rows[#rows + 1] = entry.data.item_id .. ":" .. entry.data.slot
                end
            end)
            local ordered, first, second = table.concat(rows, ","), 0, 0
            for index = 1, #ordered do
                local byte = ordered:byte(index)
                first, second = (first * 131 + byte) % 2147483647, (second * 257 + byte) % 2147483629
            end
            tableSerial, tableRows = ui.renderModelSerial, table.concat({#rows, first, second}, "/")
        end
        assert(tableRows == expectedRows[choice], "A connected By Slot publication has the wrong ordered rows for " .. choice
            .. ": expected " .. expectedRows[choice] .. ", observed " .. tableRows)
    end
    local function observe()
        assert(ui:IsWindowRequested())
        local tab = addon:GetCharacterDB().selection.tab
        local pane = tab == tabs.L and "L" or tab == tabs.G and "G"
        assert(pane, "The connected Settings route opened an unexpected workspace")
        if ui:IsSlotComparisonOpen() then
            local comparison = ui.slotComparison
            assert(pane == "G" and comparison.slot == "Ring" and comparison.origin.label == "My Gear"
                and comparison.reference and comparison.reference.slotKey == "Finger1")
            pane = "C"
        end
        if ui.settingsSelection then
            assert(ui.settingsPanel:IsVisible() and ui.settingsSection == "tooltips")
            local button = assert(checkbox(), "No tooltip setting in the connected overlay")
            assert((button:GetChecked() == true) == profile.enabled)
            pane = settingsFor[pane]
        elseif pane == "C" then assert(available(ui.comparisonBackButton))
        elseif pane == "G" then assert(ui.gearFrame:IsVisible())
        else verifyTable(availability()) end
        local shown = advice()
        local observed = pane .. (profile.enabled and "1" or "0") .. (shown == "hidden" and "0" or "1") .. availability()
        assert(shown == expectedAdvice(observed), "The settled Settings choice and exact tooltip disagree")
        return observed
    end
    local activeInspect, publications = nil, 0
    local publish = ui.PublishGuidePage
    function ui:PublishGuidePage(page)
        local serial = self.renderModelSerial
        publish(self, page)
        if self.renderModelSerial ~= serial and page.model.endgameRequest then
            verifyTable(availability())
            publications = publications + 1
            if activeInspect then activeInspect("workspace", true, true) end
        end
    end
    local renderSettings, renderCompare = ui.RenderSettingsTab, ui.RenderSlotComparison
    function ui:RenderSettingsTab(...)
        local result = renderSettings(self, ...)
        if activeInspect and self.settingsPanel:IsVisible() then activeInspect("workspace", true) end
        return result
    end
    function ui:RenderSlotComparison(...)
        local result = renderCompare(self, ...)
        if activeInspect and self:IsSlotComparisonOpen() and not self.settingsSelection then
            activeInspect("workspace", true)
        end
        return result
    end
    local function play(source, action)
        assert(observe() == source)
        local target = expected(source, action)
        local pane = source:sub(1, 1)
        local control = action == "list" and ui.tabButtons[tabs.L] or action == "gear" and ui.tabButtons[tabs.G]
            or action == "settings" and ui.settingsButton
            or action == "back" and (ui.settingsSelection and ui.settingsBackButton or ui.comparisonBackButton)
            or action == "tooltip" and checkbox()
            or action == "availability" and ui.upgradesViewButton
            or action == "compare" and ui.gearFrame and ui.gearFrame.slots.Finger1
        if action == "list" or action == "gear" or action == "settings" or action == "back" or action == "tooltip"
            or action == "compare" or action == "availability" then
            assert(available(control) == (target ~= nil), source .. "/" .. action .. " control availability")
        end
        if target then
            local fromAdvice, toAdvice = expectedAdvice(source), expectedAdvice(target)
            local previous, published = nil, false
            local settingChanges = action == "tooltip"
            local choiceBefore, choiceAfter = source:sub(4), target:sub(4)
            local serialBefore = ui.renderModelSerial
            local draws, scores = native:Postcalls(), evidence.read().scores
            local function inspect(phase, record, tablePublication)
                local actual = advice()
                if actual == toAdvice then published = true
                else
                    assert(settingChanges and not published and actual == fromAdvice,
                        source .. "/" .. action .. " reached unexpected tooltip state " .. actual)
                end
                local accepted = settingChanges and not published and fromAdvice or toAdvice
                local shownTable = ui:GetSelection().tab == tabs.L and not ui.settingsSelection
                    and ui.contentScroll:IsVisible() and ui.renderModel and ui.renderModel.columnMode == "phase"
                if shownTable or tablePublication then
                    local canRetain = not tablePublication and phase ~= "settled" and ui.renderModelSerial == serialBefore
                    local choice = canRetain and choiceBefore or choiceAfter
                    verifyTable(choice)
                    actual, accepted = actual .. "/" .. tableRows, accepted .. "/" .. expectedRows[choice]
                end
                if record or actual ~= previous then
                    print(table.concat({"publication", source, action, phase, accepted, actual}, "\t"))
                    previous = actual
                end
            end
            activeInspect = inspect
            if action == "compare" then
                click(control)
                evidence.drain(evidence.fps, function() inspect("intervening") end)
                click(ui.gearFrame.summary.statCompare)
            elseif action == "settings" then
                click(control)
                if not returnTo[pane] then
                    evidence.drain(evidence.fps, function() inspect("intervening") end)
                    tooltipSection()
                end
            elseif action == "hover" then enter()
            elseif action == "leave" then leave()
            elseif action == "enableAndLeave" then click(checkbox()); leave()
            elseif action == "matchingFact" or action == "otherFact" then
                H.fireEvent("ITEM_DATA_LOAD_RESULT", action == "matchingFact" and item.itemID or 2901, true)
            else click(control) end
            inspect("first", true)
            evidence.drain(evidence.fps, function() inspect("intervening") end)
            inspect("settled", true)
            activeInspect = nil
            assert(published, "A connected Settings publication omitted the selected tooltip advice")
            assert(native:Postcalls() - draws == (action == "hover" and 1 or 0),
                "The connected Settings action redrew the stationary native tooltip")
            if action == "hover" or action == "tooltip" or action == "enableAndLeave" or action == "availability" then
                assert(evidence.read().scores == scores, "The connected Settings action repeated settled scoring")
            end
        end
        local seen = observe()
        assert(seen == (target or source), source .. "/" .. action .. " reached " .. seen .. " instead of " .. (target or source))
        return seen, target
    end

    local function paths(source)
        local queue, routes, index = {source}, {[source] = {}}, 1
        while index <= #queue do
            local from = queue[index]
            index = index + 1
            for _, action in ipairs(actions) do
                local target = expected(from, action)
                if target and not routes[target] then
                    local path = {unpack(routes[from])}
                    path[#path + 1] = action
                    routes[target], queue[#queue + 1] = path, target
                end
            end
        end
        return routes
    end
    local current = observe()
    local function reach(target)
        local sequence = assert(paths(current)[target], "No path from " .. current .. " to " .. target)
        for _, action in ipairs(sequence) do current = play(current, action) end
        assert(current == target)
        return table.concat(sequence, ",")
    end
    for _, action in ipairs(actions) do
        reach(start)
        local target
        current, target = play(start, action)
        print(table.concat({"model", "direct", start, action, target or "unavailable", current}, "\t"))
    end
    for _, target in ipairs(states) do
        reach(start)
        local sequence = reach(target)
        print(table.concat({"model", "pair", start, sequence, target, current}, "\t"))
    end
    print("connected storage Settings passed", evidence.host, start, "By Slot publications", publications)
end
