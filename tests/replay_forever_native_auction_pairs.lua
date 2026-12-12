-- Check two native listing rows while the addon keeps its current workspace.
return function(client, start, sourceModel, directOnly)
    local H, addon, ui = client.harness, client.addon, client.ui
    local row, otherRow, buy, listing = client.row, client.otherRow, client.buy, client.listing
    local browseButton, showEvent, shownGlyph = client.browseButton, client.showEvent, client.glyph
    local movePointer = client.movePointer
    local routes, statuses, states, controls = {}, {}, {}, {}
    for line in io.lines(sourceModel) do
        local state, action, target, display = line:match("^([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)$")
        assert(state, "Malformed independent Auction House model")
        if not routes[state] then
            routes[state], statuses[state] = {}, {}
            states[#states + 1] = state
        end
        if state == states[1] then controls[#controls + 1] = action end
        routes[state][action], statuses[state][action] = target, display
    end

    local function observe()
        assert(ui.frame:IsVisible(), "The Auction House lost the addon window")
        local pane
        if ui.settingsPanel and ui.settingsPanel:IsVisible() then
            assert(not ui.contentPanel:IsVisible() and ui.settingsBackButton.label:GetText() == "Back to BiS List")
            pane = "S"
        elseif ui.contentPanel:IsVisible() and ui.tabButtons["By Slot"].selected and ui.stickyHeaderMode == "phase" then
            assert(ui.stickyColumnHeader:IsVisible(), "The visible gear table lost its header")
            pane = "L"
        else pane = "?" end
        local nativeState, marks, seller = "C", "--", "-"
        if AuctionHouseFrame:IsVisible() then
            if browseButton:IsVisible() then nativeState = "B"
            elseif not row:IsVisible() then
                assert(buy:IsVisible() and not otherRow:IsVisible())
                nativeState = listing.LoadingSpinner:IsVisible() and "P" or "E"
            else
                assert(buy:IsVisible() and otherRow:IsVisible() and row.rowData.auctionID == 201,
                    "The retained first auction changed or the second row is missing")
                local tag = ({[202]="A",[203]="O"})[otherRow.rowData.auctionID]
                assert(tag, "The second auction has the wrong identity")
                local location = "0"
                if GameTooltip:IsVisible() then
                    local owner = GameTooltip:GetOwner()
                    location = owner == row and "1" or owner == otherRow and "2"
                    assert(location, "The native tooltip lost its current row owner")
                    local info = assert(GameTooltip:GetPrimaryTooltipInfo())
                    local tooltip = H.tooltipText(GameTooltip)
                    assert(info.getterName == "GetHyperlink" and info.tooltipData.id == 12640
                        and tooltip:find("Lionheart Helm", 1, true), "The native tooltip changed its item identity")
                    seller = assert(tooltip:match("Seller: ([^\r\n]+)"), "The native tooltip lost its seller")
                end
                nativeState = tag .. location
                local one, two = shownGlyph(row), shownGlyph(otherRow)
                assert((not one or one == 135873) and (not two or two == 135873), "A visible auction has the wrong badge art")
                marks = (one and "1" or "0") .. (two and "1" or "0")
            end
        end
        if #nativeState == 1 then
            assert(not GameTooltip:IsVisible() and not shownGlyph(row) and not shownGlyph(otherRow),
                "A hidden auction retained its badge or tooltip")
        end
        local state = pane .. "/" .. nativeState
        return state, state .. "/" .. marks .. "/" .. seller
    end

    local function resultListing(id, name, isOwned)
        return {auctionID=id, itemKey=buy.itemKey, itemLink="item:12640", quantity=1, containsOwnerItem=isOwned,
                owners={name}, totalNumberOfOwners=1, timeLeft=3, containsAccountItem=false, containsSocketedItem=false}
    end

    local function updateResults(action)
        if action == "pending" or action == "empty" then
            client.results({}, action == "empty")
            showEvent("ITEM_SEARCH_RESULTS_UPDATED", buy.itemKey)
        else
            local own = action == "owned"
            client.results({resultListing(201, "Lira", false),
                resultListing(own and 203 or 202, own and "player" or "Tess", own)}, true)
            showEvent(own and "BIDS_UPDATED" or "ITEM_SEARCH_RESULTS_ADDED", buy.itemKey)
        end
    end

    local function canClick(button) return button:IsVisible() and button:IsEnabled() or false end
    local inputs = {
        open = function()
            showEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", Enum.PlayerInteractionType.Auctioneer)
            showEvent("AUCTION_HOUSE_SHOW")
        end,
        close = function() showEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", Enum.PlayerInteractionType.Auctioneer) end,
        browse = function() browseButton:Click("LeftButton"); updateResults("pending") end,
        back = function() movePointer(false); buy.BackButton:Click("LeftButton") end,
        hoverFirst = function() movePointer(true) end,
        hoverSecond = function() movePointer(2) end,
        leave = function() movePointer(false) end,
        duplicate = function() showEvent("ITEM_SEARCH_RESULTS_UPDATED", buy.itemKey or {itemID=12640}) end,
        settings = function() SlashCmdList.BIGBISLIST("settings") end,
        ["return"] = function() movePointer(false); ui.settingsBackButton:Click() end,
    }
    local buttons = {browse = browseButton, back = buy.BackButton}
    local recording = false
    local function play(state, action, execution)
        assert(observe() == state, "Unexpected source before " .. state .. "/" .. action)
        local nextState = routes[state][action]
        local legal = nextState ~= "-"
        local expected = statuses[state][action]
        local control = action == "return" and ui.settingsBackButton or buttons[action]
        if control then assert(canClick(control) == legal, "The pinned control has the wrong availability for " .. action) end
        if action == "hoverFirst" or action == "hoverSecond" then
            local frame = action == "hoverFirst" and row or otherRow
            assert(frame:IsVisible() and frame ~= client.pointer() or not legal,
                "An available hover has no visible target")
        end
        if legal then (inputs[action] or updateResults)(action) end
        local function publication(stage)
            local _, actual = observe()
            assert(actual == expected, ("%s %s %s expected %s and observed %s"):format(state, action, stage, expected, actual))
            assert(#H.errors == 0, table.concat(H.errors, "\n"))
            if recording then
                local fields = {"publication", state, action, stage, expected, actual}
                if execution then fields[#fields + 1] = execution end
                print(table.concat(fields, "\t"))
            end
        end
        for frame = 1, 240 do
            H.now = H.now + 1/60
            H.tick()
            publication(frame == 1 and "first" or "intervening")
            if frame >= 2 and not addon.ForeverGearRating.workScheduled and #H.timers == 0
                and (not buy:IsVisible() or not listing.scrollFrameDirty) then
                publication("settled")
                return observe(), legal and nextState or nil
            end
        end
        error("The Auction House workspace did not settle")
    end

    local known = {}
    local function paths(origin)
        if known[origin] then return known[origin] end
        local pending, found, at = {origin}, {[origin]={}}, 1
        while at <= #pending do
            local current = pending[at]
            at = at + 1
            for _, action in ipairs(controls) do
                local goal = routes[current][action]
                if goal ~= "-" and not found[goal] then
                    found[goal] = {unpack(found[current])}
                    table.insert(found[goal], action)
                    pending[#pending + 1] = goal
                end
            end
        end
        known[origin] = found
        return found
    end
    local function establish(goal)
        local state = observe()
        for _, action in ipairs(assert(paths(state)[goal], goal)) do state = play(state, action) end
    end
    SlashCmdList.BIGBISLIST("")
    H.settle()
    for i, action in ipairs(controls) do
        recording = false
        establish(start)
        recording = true
        print(table.concat({"direct-start", start, action, i}, "\t"))
        local observed, expected = play(start, action)
        print(table.concat({"model", "direct", start, action, expected or "unavailable", observed}, "\t"))
    end
    if not directOnly then
        recording = false
        establish(start)
        recording = true
        dofile("tests/forever_transition_walk.lua")(start, states, paths, play)
    end
end
