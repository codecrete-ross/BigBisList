-- Cross the cached personal bank's verified history with the native tooltip and main window.
return function(H, addon, native, offer, current, updateHistory, start)
    local ui, tip = addon.UI, GameTooltip
    local item = offer.itemId
    assert(item == 901004 and offer.sourceId == "6:1")
    local tabs = {L = "By Slot", G = "Equipped"}
    local actions = {"open", "close", "list", "gear", "hover", "leave", "confirm", "withhold", "matchingFact", "otherFact",
        "confirmThenWithhold"}
    local states = {}
    for page in ("LGlg"):gmatch(".") do
        for flags = 0, 3 do states[#states + 1] = ("%s%d%d"):format(page, math.floor(flags / 2), flags % 2) end
    end

    local function expected(source, action)
        local view, history, hover = source:match("^(.)(.)(.)$")
        local open = view == view:upper()
        if action == "open" and not open then return view:upper() .. history .. hover end
        if action == "close" and open then return view:lower() .. history .. hover end
        if action == "list" and open then return "L" .. history .. hover end
        if action == "gear" and open then return "G" .. history .. hover end
        if action == "hover" and hover == "0" then return view .. history .. "1" end
        if action == "leave" and hover == "1" then return view .. history .. "0" end
        if action == "confirm" then return view .. "1" .. hover end
        if action == "withhold" then return view .. "0" .. hover end
        if action == "matchingFact" or action == "otherFact" then return source end
        if action == "confirmThenWithhold" and history == "0" and hover == "1" then return source end
    end

    local function checkBank(history, hover, allowPending)
        local row = assert(current(item), "The comparable cached bank row went missing")
        local widget = assert(row.cornerPlugins.big_bis_list)
        local marked = not not (widget:IsVisible() and widget.visualKey ~= nil)
        assert(marked == history or allowPending and history, "The cached bank badge disagreed with its verified history")
        local hovered = not not tip:IsShown()
        assert(hovered == hover, "A cached bank transition changed native tooltip visibility")
        if not hovered then return marked and "badge" or "unmarked" end
        assert(tip:GetOwner() == row, "A cached bank tooltip retained the original recycled owner")
        local info = assert(tip:GetPrimaryTooltipInfo())
        assert(info.getterName == "GetHyperlink" and info.tooltipData.id == item and info.getterArgs[1] == offer.link,
            "The cached bank tooltip lost its exact item")
        local state = tip.__bigBisListState
        local remote = state and state.offer and state.offer.remoteBank
        local verdict = H.tooltipText(tip):lower():find("best owned", 1, true)
        if remote then
            assert(history, "Unverified bank history left stale personal advice on the stationary tooltip")
            assert(state.offer.sourceId == "6:1", "The cached bank tooltip reported another physical copy")
            if not verdict and allowPending and (not state.settled or tip.__bigBisSectionRefresh or tip.__bigBisSectionBuild) then
                return (marked and "badge" or "unmarked") .. "|pending"
            end
            assert(verdict, "The cached bank tooltip lost its verified comparison (" .. tostring(state.adviceStage) .. ")")
        else
            assert(not history or allowPending, "Verified bank history did not restore the stationary personal advice")
            assert(history or not verdict, "The unverified bank tooltip retained the earlier verdict")
            if state and state.unverifiedBank then
                assert(H.tooltipText(tip):find("Bank copy could not be verified.", 1, true),
                    "The pending bank tooltip omitted the unverified copy outcome")
                return (marked and "badge" or "unmarked") .. "|unverified"
            end
            assert(allowPending, "The cached bank tooltip omitted the unverified copy outcome")
        end
        return (marked and "badge" or "unmarked") .. "|" .. (remote and "verified" or "native")
    end

    local function view()
        local tab = addon:GetCharacterDB().selection.tab
        local pane = tab == tabs.L and "L" or tab == tabs.G and "G"
        assert(pane, "Unexpected cached bank workspace " .. tostring(tab))
        if ui:IsWindowRequested() then
            assert(ui.tabButtons[tab]:IsVisible() and ui.tabButtons[tab].selected and ui.hasRenderedContent,
                "The cached bank route did not settle on its selected workspace")
            if pane == "L" then
                assert(not ui.gearFrame or not ui.gearFrame:IsVisible(),
                    "By Slot inherited the equipped gear panel")
            else
                local head = ui.gearFrame and ui.gearFrame.slots.Head
                assert(ui.gearFrame and ui.gearFrame:IsVisible() and head and head.gearData and head.gearData.item_id == 901001,
                    "The cached bank route changed the equipped Head item")
            end
            return pane
        end
        return pane:lower()
    end

    local function available(button)
        return button and button:IsVisible() and button:IsEnabled() or false
    end
    local function settle(observe)
        local tick = H.tick
        H.tick = function(...)
            local active = tick(...)
            observe()
            return active
        end
        H.settle()
        H.tick = tick
    end

    addon:SetContentMode("endgame")
    addon:SetSelection("Paladin", "Protection", "PR", "By Slot")
    addon:RefreshTooltipPlayerContext()
    addon.AcquisitionHighlights:WarmOwnedAdvice(ui.currentOwned)
    H.fireEvent("PLAYER_LOGIN")
    H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
    tip:Hide()
    SlashCmdList.BIGBISLIST("")
    H.settle()
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    assert(view() == "L" and checkBank(true, false) == "badge")

    local actual = "L10"
    local function play(action)
        local source = actual
        local target = expected(source, action)
        local selectTab = action == "list" or action == "gear"
        local tab = selectTab and ui.tabButtons[tabs[action == "list" and "L" or "G"]]
        if selectTab then assert(available(tab) == (target ~= nil), source .. "/" .. action .. " control availability") end
        if target then
            local history, hover = target:sub(2, 2) == "1", target:sub(3, 3) == "1"
            local mayPublish = action == "confirm" and source:sub(2, 2) == "0"
                or action == "withhold" and source:sub(2, 2) == "1" and hover
            local draws = native:Postcalls()
            if action == "open" or action == "close" then SlashCmdList.BIGBISLIST("")
            elseif tab then tab:Click()
            elseif action == "hover" or action == "leave" then
                local row = assert(current(item))
                assert(row:GetScript(action == "hover" and "OnEnter" or "OnLeave"))(row)
            elseif action == "confirmThenWithhold" then
                updateHistory(true)
                local published = checkBank(true, true, true)
                assert(published == "badge|unverified" or published == "unmarked|unverified",
                    "The first bank event published its queued tooltip inline")
                print(table.concat({"publication", source, action, "immediate", published, published}, "\t"))
                updateHistory(false)
            elseif action == "confirm" or action == "withhold" then updateHistory(history)
            else H.fireEvent("ITEM_DATA_LOAD_RESULT", action == "matchingFact" and item or 901009, true) end
            local expectedBank = (history and "badge" or "unmarked") .. (hover and (history and "|verified" or "|unverified") or "")
            local seenTarget = false
            local function observe(phase, pending)
                local between = pending and mayPublish and not seenTarget
                local seen = checkBank(history, hover, between)
                if between and seen ~= expectedBank then
                    local allowed = history and (hover and (seen == "badge|unverified" or seen == "unmarked|unverified"
                        or seen == "badge|pending" or seen == "unmarked|pending")
                        or not hover and seen == "unmarked")
                        or not history and seen == "unmarked|native"
                    assert(allowed, "Unexpected cached bank publication while history settles")
                else
                    assert(seen == expectedBank, "Unexpected settled cached bank publication")
                end
                if seen == expectedBank then seenTarget = true end
                local expectedDraws = draws + (action == "hover" and 1 or 0)
                assert(native:Postcalls() == expectedDraws, "A queued cached-bank callback rebuilt the native tooltip")
                print(table.concat({"publication", source, action, phase, between and not seenTarget and seen or expectedBank,
                    seen}, "\t"))
            end
            observe("first", true)
            settle(function() observe("intervening", true) end)
            observe("settled", false)
            local currentView = view()
            assert(currentView == target:sub(1, 1), source .. "/" .. action .. " landed on " .. currentView)
            actual = currentView .. target:sub(2)
        else
            local history, hover = source:sub(2, 2) == "1", source:sub(3, 3) == "1"
            assert(view() == source:sub(1, 1))
            checkBank(history, hover)
            print(table.concat({"publication", source, action, "immediate", source, source}, "\t"))
        end
        return target
    end

    local function route(destination)
        local queue, paths, index = {actual}, {[actual] = {}}, 1
        while queue[index] and not paths[destination] do
            local from = queue[index]
            index = index + 1
            for _, action in ipairs(actions) do
                local to = expected(from, action)
                if to and not paths[to] then
                    local path = {unpack(paths[from])}
                    path[#path + 1] = action
                    paths[to], queue[#queue + 1] = path, to
                end
            end
        end
        local path = assert(paths[destination], "Unreachable cached bank state " .. destination)
        for _, action in ipairs(path) do play(action) end
        assert(actual == destination and #H.errors == 0, table.concat(H.errors, "\n"))
        return table.concat(path, ",")
    end

    if start == "witness" then
        for _, action in ipairs({"hover", "withhold", "gear", "confirmThenWithhold", "confirm", "close", "open", "leave"}) do
            play(action)
        end
        return
    end
    for _, action in ipairs(actions) do
        route(start)
        local target = play(action)
        print(table.concat({"model", "direct", start, action, target or "unavailable", actual}, "\t"))
    end
    for _, destination in ipairs(states) do
        route(start)
        local path = route(destination)
        print(table.concat({"model", "pair", start, path, destination, actual}, "\t"))
    end
end
