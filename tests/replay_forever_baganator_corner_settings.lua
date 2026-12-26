-- Join the live host corner graph to the actual gear highlight checkbox.
return function(evidence, start, item, owner, hover, leave)
    local H, scene, fps = evidence.harness, evidence.scene, evidence.fps
    local addon, tooltip = BigBiSList, GameTooltip
    local ui, profile = addon.UI, addon:GetAccountDB().profile.gearHighlights
    local trackCombat = #start == 5
    local states, actions = {}, {"settings", "back", "toggle", "compete", "release", "hover", "leave", "redraw",
        "matchingFact", "otherFact", "disableAndFact"}
    local combatActions = {enterCombat = true, leaveCombat = false, enterThenFact = true, factThenEnter = true}
    if trackCombat then
        InCombatLockdown = function() return H.inCombat == true end
        for _, action in ipairs({"enterCombat", "leaveCombat", "enterThenFact", "factThenEnter"}) do
            actions[#actions + 1] = action
        end
    end
    for pane in ("LS"):gmatch(".") do
        for flags = 0, 7 do
            local state = ("%s%d%d%d"):format(pane, math.floor(flags / 4), math.floor(flags / 2) % 2, flags % 2)
            states[#states + 1] = state .. (trackCombat and "0" or "")
            if trackCombat then states[#states + 1] = state .. "1" end
        end
    end
    local function expected(source, action)
        local pane, enabled, higher, hovering, combat = source:match("^(%a)(%d)(%d)(%d)(%d?)$")
        local nextCombat = combatActions[action]
        if nextCombat ~= nil then
            local flag = nextCombat and "1" or "0"
            local needsHover = action == "enterThenFact" or action == "factThenEnter"
            if combat ~= flag and (not needsHover or hovering == "1") then return source:sub(1, 4) .. flag end
            return
        end
        if action == "settings" then return "S" .. enabled .. higher .. hovering .. combat end
        if action == "back" and pane == "S" then return "L" .. enabled .. higher .. hovering .. combat end
        if action == "toggle" and pane == "S" then return pane .. (enabled == "1" and "0" or "1") .. higher .. hovering .. combat end
        if action == "compete" then return pane .. enabled .. "1" .. hovering .. combat end
        if action == "release" then return pane .. enabled .. "0" .. hovering .. combat end
        if action == "hover" and hovering == "0" then return pane .. enabled .. higher .. "1" .. combat end
        if action == "leave" and hovering == "1" then return pane .. enabled .. higher .. "0" .. combat end
        if action == "disableAndFact" and pane == "S" and enabled == "1" and hovering == "1" then return "S0" .. higher .. "1" .. combat end
        if action == "redraw" or action == "matchingFact" or action == "otherFact" then return source end
    end
    local function available(button)
        return button and button:IsVisible() and button:IsEnabled() or false
    end
    local function click(button)
        assert(available(button), "The connected corner Settings action is unavailable")
        button:Click()
    end
    local function toggle()
        for _, row in ipairs(ui.settingsWidgetPools.toggle or {}) do
            if available(row.button) and row.label:GetText() == "Gear in bags" then return row.button end
        end
    end
    local function visibleCorner()
        local row = owner()
        assert(scene.panel:IsVisible() and row.BGR.itemID == item.itemID
            and row.BGR.itemLocation.bagID == item.bagID and row.BGR.itemLocation.slotIndex == item.slotID)
        local winner
        for _, id in ipairs({"first", "big_bis_list", "last"}) do
            if row.cornerPlugins[id]:IsVisible() then
                assert(not winner, "Two plugins displayed the same Baganator corner")
                winner = id
            end
        end
        return winner
    end
    local function expectedCorner(state)
        if state:sub(3, 3) == "1" then return "first" end
        return state:sub(2, 2) == "1" and "big_bis_list" or "last"
    end
    local function checkTooltip(want)
        assert((tooltip:IsShown() and "1" or "0") == want, "The corner Settings action changed the native hover")
        if want == "0" then return end
        local info = assert(tooltip:GetPrimaryTooltipInfo())
        local text = H.tooltipText(tooltip)
        assert(tooltip:GetOwner() == owner() and info.getterName == "GetBagItem" and info.tooltipData.id == item.itemID
            and text:find("When you need hit", 1, true) and text:find("Pre-Raid best owned", 1, true),
            "The storage checkbox displaced the Bracers tooltip advice")
    end
    local function redraw()
        Baganator.API.RequestItemButtonsRefresh({scene.host.Constants.RefreshReason.ItemWidgets})
    end

    tooltip:Hide()
    SlashCmdList.BIGBISLIST("")
    evidence.drain(fps)
    if ui:GetViewKey() ~= "bisList" then
        click(ui.tabButtons["By Slot"])
        evidence.drain(fps)
    end
    local availableNow = ui:GetViewState("By Slot").availableNow
    click(ui.settingsButton)
    evidence.drain(fps)
    click(ui.settingsWidgetPools.navigation[1].buttons.gearhighlights)
    evidence.drain(fps)
    click(ui.settingsBackButton)
    evidence.drain(fps)

    local function observe()
        assert(addon:GetCharacterDB().selection.tab == "By Slot" and ui:GetViewState("By Slot").availableNow == availableNow)
        local pane = ui.settingsPanel:IsVisible() and "S" or "L"
        if pane == "S" then
            assert(ui.settingsSection == "gearhighlights" and (assert(toggle()):GetChecked() == true) == profile.bags)
        else
            assert(ui.renderModel and ui.renderModel.columnMode == "phase" and ui.stickyHeaderMode == "phase")
        end
        return pane .. (profile.bags and "1" or "0") .. (scene:CornerCompetitor() and "1" or "0")
            .. (tooltip:IsShown() and "1" or "0") .. (trackCombat and (InCombatLockdown() and "1" or "0") or "")
    end
    local publishing
    local hostLayout, renderSettings, publishPage = scene.panel.UpdateForCharacter, ui.RenderSettingsTab, ui.PublishGuidePage
    function scene.panel:UpdateForCharacter(...)
        hostLayout(self, ...)
        if publishing then publishing("intervening", true) end
    end
    function ui:RenderSettingsTab(...)
        renderSettings(self, ...)
        if publishing and self.settingsPanel:IsVisible() then publishing("workspace", true) end
    end
    function ui:PublishGuidePage(page)
        local serial = self.renderModelSerial
        publishPage(self, page)
        if publishing and self.renderModelSerial ~= serial and page.model.endgameRequest then
            assert(self.renderModel.columnMode == "phase" and self.stickyHeaderMode == "phase")
            publishing("workspace", true)
        end
    end
    local function play(source, action, execution)
        assert(observe() == source and visibleCorner() == expectedCorner(source))
        local target = expected(source, action)
        local button = action == "settings" and ui.settingsButton or action == "back" and ui.settingsBackButton
            or (action == "toggle" or action == "disableAndFact") and toggle()
        if action == "settings" or action == "back" or action == "toggle" then
            assert(available(button) == (target ~= nil), source .. "/" .. action .. " Settings control availability")
        end
        local priorScores, priorDraws = evidence.read().scores, evidence.native:Postcalls()
        local previousRevision = addon.AcquisitionHighlights.switchRevision
        local expectedTarget = target or source
        local beforeCorner, afterCorner = expectedCorner(source), expectedCorner(expectedTarget)
        local cornerCommitted, stateCommitted = beforeCorner == afterCorner, source == expectedTarget
        local previous
        publishing = function(phase, record)
            local state, corner = observe(), visibleCorner()
            local allowedStates = phase == "settled" or stateCommitted
            local allowedCorners = phase == "settled" or cornerCommitted
            local stateOptions = allowedStates and {expectedTarget} or {source, expectedTarget}
            local cornerOptions = allowedCorners and {afterCorner} or {beforeCorner, afterCorner}
            local choices, accepts = {}, false
            local observed = state .. ":" .. (corner or "empty")
            for _, wantedState in ipairs(stateOptions) do
                for _, wantedCorner in ipairs(cornerOptions) do
                    local candidate = wantedState .. ":" .. wantedCorner
                    choices[#choices + 1] = candidate
                    if observed == candidate then accepts = true end
                end
            end
            assert(accepts, source .. "/" .. action .. " published an unexpected corner or Settings state " .. observed)
            cornerCommitted = cornerCommitted or corner == afterCorner
            stateCommitted = stateCommitted or state == expectedTarget
            checkTooltip(expectedTarget:sub(4, 4))
            if record or observed ~= previous then
                local wanted = #choices == 1 and choices[1] or "one of " .. table.concat(choices, "|")
                local publication = {"publication", source, action, phase, wanted, observed}
                publication[7] = execution
                print(table.concat(publication, "\t"))
                previous = observed
            end
        end
        if target then
            if action == "settings" or action == "back" or action == "toggle" then click(button)
            elseif action == "compete" or action == "release" then
                scene:CornerCompetitor(action == "compete")
                redraw()
            elseif action == "hover" then hover()
            elseif action == "leave" then leave()
            elseif action == "redraw" then redraw()
            elseif combatActions[action] ~= nil then
                if action == "factThenEnter" then H.fireEvent("GET_ITEM_INFO_RECEIVED", item.itemID, true) end
                H.inCombat = combatActions[action]
                H.fireEvent(H.inCombat and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
                if action == "enterThenFact" then H.fireEvent("GET_ITEM_INFO_RECEIVED", item.itemID, true) end
            else
                if action == "disableAndFact" then click(button) end
                H.fireEvent("GET_ITEM_INFO_RECEIVED", action == "otherFact" and 2901 or item.itemID, true)
            end
        end
        publishing("first", true)
        evidence.drain(fps, function() publishing("intervening") end)
        publishing("settled", true)
        publishing = nil
        assert(cornerCommitted and stateCommitted)
        local scores = evidence.read().scores - priorScores
        if target and action == "leaveCombat" then
            assert(addon.AcquisitionHighlights.switchRevision == previousRevision,
                source .. "/" .. action .. " invalidated unchanged storage")
        end
        assert(scores == 0, source .. "/" .. action .. " repeated saved scoring, additional calls " .. scores)
        assert(evidence.native:Postcalls() - priorDraws == (target and action == "hover" and 1 or 0),
            "A corner Settings action rebuilt the stationary native tooltip")
        return expectedTarget, target
    end
    local function paths(from)
        local queue, routes, index = {from}, {[from] = {}}, 1
        while queue[index] do
            local here = queue[index]
            index = index + 1
            for _, action in ipairs(actions) do
                local target = expected(here, action)
                if target and not routes[target] then
                    local steps = {unpack(routes[here])}
                    steps[#steps + 1] = action
                    queue[#queue + 1], routes[target] = target, steps
                end
            end
        end
        return routes
    end
    local current = observe()
    local function visit(target)
        local steps = assert(paths(current)[target])
        for _, action in ipairs(steps) do current = play(current, action) end
        assert(observe() == target)
    end
    for _, action in ipairs(actions) do
        visit(start)
        local target
        current, target = play(start, action)
        print(table.concat({"model", "direct", start, action, target or "unavailable", current}, "\t"))
    end
    visit(start)
    local walk = dofile("tests/forever_transition_walk.lua")
    walk(start, states, paths, play)
end
