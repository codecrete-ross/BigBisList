-- Combine the pinned Auction House fixture with the player-owned addon window.
return function(H, addon, ui, auction, start, directOnly)
    local states, actions = {}, {"panel", "settings", "return"}
    for _, action in ipairs(auction.actions) do actions[#actions + 1] = action end
    for _, native in ipairs(auction.states) do
        for _, workspace in ipairs({"W", "L", "S", "H"}) do states[#states + 1] = native .. workspace end
    end

    local function settle()
        for _ = 1, 1200 do
            H.now = H.now + 1/60
            H.tick()
            assert(#H.errors == 0 and not ui.failedRefresh, tostring(ui.failedRefresh) .. "\n" .. table.concat(H.errors, "\n"))
            if auction.idle() then return end
        end
        error("Auction and addon work did not settle")
    end

    local function workspace()
        if not ui.frame or not ui.frame:IsVisible() then return ui.settingsSelection and "H" or "W" end
        if ui.settingsPanel and ui.settingsPanel:IsVisible() and ui.settingsBackButton:IsVisible() then return "S" end
        if ui.tabBar:IsVisible() and ui.tabButtons["By Slot"].selected and ui.stickyHeaderMode == "phase"
            and ui.contentPanel:IsVisible() then return "L" end
        return "P"
    end

    local function observe()
        return auction.observe() .. workspace()
    end

    local function inspectWorkspace(expected)
        local live = workspace()
        assert(live == expected, "Auction workspace should show " .. expected .. " and shows " .. live)
        local saved = addon:GetCharacterDB().selection
        assert(saved.mode == "endgame" and saved.phase == "PR" and saved.tab == "By Slot" and saved.spec == "Retribution",
            "The Auction House changed the remembered gear selection")
        if expected == "L" then
            assert(ui.stickyColumnHeader:IsVisible(), "The open gear table lost its visible header")
        elseif expected == "S" then
            assert(not ui.tabBar:IsVisible() and ui.settingsBackButton.label:GetText() == "Back to BiS List",
                "The Settings overlay lost its return target")
        end
    end

    local function parts(state)
        return state:sub(1, -2), state:sub(-1)
    end

    local toggled = {W="L", L="W", H="S", S="H"}
    local function target(state, action)
        local native, pane = parts(state)
        if action == "panel" then return native .. toggled[pane] end
        if action == "settings" then return native .. "S" end
        if action == "return" then
            if pane ~= "S" then return end
            -- Clicking a control moves the pointer off the native listing.
            return (native:sub(-1) == "1" and native:sub(1,1) .. "0" or native) .. "L"
        end
        local nextNative = auction.target(native, action)
        return nextNative and nextNative .. pane or nil
    end

    local recording = false
    local function play(state, action, execution)
        assert(observe() == state)
        local nextState = target(state, action)
        local native, pane = parts(state)
        local resultNative, resultPane = parts(nextState or state)
        local function publication(stage, wanted, actual)
            if recording then print(table.concat({"publication",state,action,stage,wanted,actual,execution} , "\t")) end
        end
        if action == "panel" or action == "settings" or action == "return" then
            local canReturn = ui.settingsBackButton:IsVisible() and ui.settingsBackButton:IsEnabled()
            if action == "return" then
                assert(canReturn == (nextState ~= nil), "The Settings Back control had the wrong availability")
            end
            if not nextState then
                inspectWorkspace(pane)
                auction.check(native)
                publication("first", state, state)
            else
                if action == "return" then
                    auction.leave()
                    ui.settingsBackButton:Click()
                else
                    SlashCmdList.BIGBISLIST(action == "settings" and "settings" or "")
                end
                local tick, first = H.tick, true
                local immediate = resultNative .. workspace()
                -- The Settings slash command opens the retained main frame before its Settings paint.
                local before = resultNative .. (action == "settings" and pane == "W" and "L" or pane)
                local pending = resultNative .. "P"
                local allowed = "one of " .. nextState .. "|" .. pending .. "|" .. before
                assert(immediate == nextState or immediate == pending or immediate == before,
                    state .. "/" .. action .. " synchronous callback showed the wrong workspace")
                publication("immediate", allowed, immediate)
                H.tick = function()
                    local activity = tick()
                    auction.check(resultNative)
                    local shown = workspace()
                    assert(shown == resultPane, state .. "/" .. action .. (first and " first" or " intervening")
                        .. " draw showed the wrong workspace")
                    if first then publication("first", nextState, resultNative .. shown) end
                    inspectWorkspace(shown)
                    first = false
                    return activity
                end
                settle()
                H.tick = tick
                assert(not first, "The addon action never reached an observed frame")
            end
            inspectWorkspace(resultPane)
            auction.check(resultNative)
            publication("settled", nextState or state, observe())
        else
            auction.play(native, action, execution, function() inspectWorkspace(pane) end,
                function(stage, wanted, observed) publication(stage, wanted .. pane, observed .. pane) end)
        end
        return observe(), nextState
    end

    local cache = {}
    local function paths(origin)
        if cache[origin] then return cache[origin] end
        local pending, routes = {origin}, {[origin] = {}}
        local index = 1
        while pending[index] do
            local from = pending[index]
            index = index + 1
            for _, action in ipairs(actions) do
                local destination = target(from, action)
                if destination and not routes[destination] then
                    routes[destination] = {unpack(routes[from])}
                    table.insert(routes[destination], action)
                    table.insert(pending, destination)
                end
            end
        end
        cache[origin] = routes
        return routes
    end

    SlashCmdList.BIGBISLIST("")
    settle()
    inspectWorkspace("L")
    SlashCmdList.BIGBISLIST("")
    settle()
    inspectWorkspace("W")
    local function reach(destination)
        local from = observe()
        for _, action in ipairs(assert(paths(from)[destination], destination)) do from = play(from, action) end
    end
    for _, action in ipairs(actions) do
        recording = false
        reach(start)
        recording = true
        local observed, expected = play(start, action)
        print(table.concat({"model","direct",start,action,expected or "unavailable",observed}, "\t"))
    end
    if not directOnly then
        recording = false
        reach(start)
        recording = true
        dofile("tests/forever_transition_walk.lua")(start, states, paths, play)
    end
end
