-- Follow an exact native bag tooltip and settled badge through the Settings control.
return function(evidence, item, row, enter, leave)
    local H, addon, tooltip = evidence.harness, BigBiSList, GameTooltip
    local ui, native = addon.UI, evidence.native
    local settings = addon:GetAccountDB().profile.tooltips
    local states, actions = {"00", "01", "10", "11"}, {"toggle", "hover", "leave", "otherFact", "enableAndLeave"}
    local function settledAdvice()
        local text = H.tooltipText(tooltip)
        return not not (text:find("Threat best owned", 1, true) and text:find("Survivability downgrade", 1, true))
    end
    local function checkbox()
        for _, field in ipairs(ui.settingsWidgetPools.toggle or {}) do
            if field:IsVisible() and field.label:GetText() == "Show Big BiS List info in item tooltips" then
                return field.button
            end
        end
    end
    local badge = row.cornerPlugins and row.cornerPlugins.big_bis_list
    if not badge then
        for _, frame in ipairs(H.frames) do
            if frame.parent == row and frame.visualKey and frame.icon and frame.background then badge = frame; break end
        end
    end
    local function present(hover)
        assert(badge and badge:IsVisible(), "The Band badge disappeared while changing tooltip settings")
        if hover then
            assert(tooltip:IsShown() and tooltip:GetOwner() == row
                and H.tooltipText(tooltip):find("Band of Mending", 1, true),
                "Settings changed the native tooltip owner or item")
        else assert(not tooltip:IsShown(), "The native bag tooltip stayed open after leaving the item") end
        assert(#H.errors == 0, table.concat(H.errors, "\n"))
    end

    assert(item.itemID == 22334 and settledAdvice())
    SlashCmdList.BIGBISLIST("")
    evidence.drain(evidence.fps, function() present(true) end)
    local workspace = ui:GetSelection().tab
    local availableNow = ui:GetViewState("By Slot").availableNow
    ui.settingsButton:Click()
    evidence.drain(evidence.fps, function() present(true) end)
    ui.settingsWidgetPools.navigation[1].buttons.tooltips:Click()
    evidence.drain(evidence.fps, function() present(true) end)

    local function observe()
        local button = assert(checkbox(), "The tooltip Settings checkbox is unavailable")
        local shown = tooltip:IsShown()
        present(shown)
        assert((button:GetChecked() == true) == settings.enabled)
        if shown and settings.enabled then
            assert(settledAdvice(), "Re-enabling tooltip advice left the stationary native item unannotated")
        else assert(not settledAdvice(), "A disabled or hidden tooltip published personal advice") end
        return (settings.enabled and "1" or "0") .. (shown and "1" or "0")
    end

    local function play(from, action)
        assert(observe() == from)
        local flag, hover = from:sub(1, 1), from:sub(2, 2)
        local target
        if action == "toggle" then target = (flag == "1" and "0" or "1") .. hover
        elseif action == "hover" and hover == "0" then target = flag .. "1"
        elseif action == "leave" and hover == "1" then target = flag .. "0"
        elseif action == "otherFact" then target = from
        elseif action == "enableAndLeave" and from == "01" then target = "10" end
        if target then
            local draws, scores = native:Postcalls(), evidence.read().scores
            if action == "toggle" then assert(checkbox()):Click()
            elseif action == "hover" then enter()
            elseif action == "leave" then leave()
            elseif action == "enableAndLeave" then
                assert(checkbox()):Click()
                leave()
            else H.fireEvent("ITEM_DATA_LOAD_RESULT", 2901, true) end
            local visible, ready = target:sub(2, 2) == "1", target == "11"
            local published = false
            local function inspect()
                present(visible)
                if visible then
                    local complete = settledAdvice()
                    if complete == ready then published = true end
                    assert(not published or complete == ready, "A later publication reversed the tooltip setting")
                    if not complete then
                        assert(#H.tooltipSectionLines(tooltip) == 0, "An unchanged Band published incomplete advice")
                    end
                end
            end
            inspect()
            evidence.drain(evidence.fps, inspect)
            assert(native:Postcalls() - draws == (action == "hover" and 1 or 0), "Settings redrew the native tooltip")
            assert(evidence.read().scores == scores, "Tooltip Settings repeated a settled comparison")
        end
        local actual = observe()
        assert(actual == (target or from))
        return actual, target
    end

    local current = observe()
    local function reach(target)
        local path = {}
        if current:sub(1, 1) ~= target:sub(1, 1) then
            path[#path + 1] = "toggle"
            current = play(current, "toggle")
        end
        if current:sub(2, 2) ~= target:sub(2, 2) then
            local action = target:sub(2, 2) == "1" and "hover" or "leave"
            path[#path + 1] = action
            current = play(current, action)
        end
        assert(current == target)
        return table.concat(path, ",")
    end
    for _, from in ipairs(states) do
        for _, action in ipairs(actions) do
            reach(from)
            local target
            current, target = play(from, action)
            print(table.concat({"tooltip-settings", "direct", from, action, target or "unavailable", current}, "\t"))
        end
        for _, to in ipairs(states) do
            reach(from)
            local sequence = reach(to)
            print(table.concat({"tooltip-settings", "pair", from, sequence, to, current}, "\t"))
        end
    end

    reach("11")
    ui.settingsBackButton:Click()
    evidence.drain(evidence.fps, function() present(true); assert(settledAdvice()) end)
    assert(ui:GetSelection().tab == workspace and ui:GetViewState("By Slot").availableNow == availableNow)
    print("tooltip-settings-while-hovered", evidence.host, #states, #actions * #states, #states * #states)
end
