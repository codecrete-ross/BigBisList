-- The native frames supply observations. The transition and presentation
-- expectations come from a separately specified table.
return function(scene, start, path, directOnly)
    local H, ui, addon = scene.harness, scene.ui, scene.addon
    local house, auctions, buy = scene.house, scene.auctions, scene.buy
    local row, other, listing = scene.row, scene.otherRow, scene.listing
    local tabs, controls = scene.modeTabs, {}
    local states, routes, displays = {}, {}, {}
    for line in io.lines(path) do
        local state, action, target, display = line:match("^([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)$")
        assert(state and action and target and display)
        if not routes[state] then
            states[#states + 1] = state
            routes[state], displays[state] = {}, {}
        end
        assert(not routes[state][action])
        routes[state][action], displays[state][action] = target, display
        if state == states[1] then controls[#controls + 1] = action end
    end

    local countChanges = routes[start].ownedEmpty ~= nil
    local function enabled(button)
        return button:IsVisible() and button:IsEnabled()
    end

    local function observe()
        local pane = "L"
        if ui.settingsPanel and ui.settingsPanel:IsVisible() then
            assert(ui.settingsBackButton:IsVisible() and ui.settingsBackButton.label:GetText() == "Back to BiS List")
            assert(not ui.contentPanel:IsVisible() and not ui.tabBar:IsVisible())
            pane = "S"
        else
            assert(ui.contentPanel:IsVisible() and ui.tabBar:IsVisible() and ui.tabButtons["By Slot"].selected
                and ui.stickyColumnHeader:IsVisible(), "The auction action lost the addon workspace")
        end
        local selection = addon:GetCharacterDB().selection
        assert(selection.mode == "endgame" and selection.phase == "PR" and selection.tab == "By Slot"
            and selection.spec == "Retribution", "The native auction controls changed saved addon navigation")
        local mode, glyphs, seller, count = "C", "--", "-", "-"
        local isAuction = house:IsVisible() and auctions:IsVisible()
        if isAuction then
            assert(house.selectedTab == 3 and not buy:IsVisible())
            local bids = auctions:GetTab() == 2
            assert(auctions.BidsList:IsVisible() == bids and auctions.AllAuctionsList:IsVisible() ~= bids)
            assert(auctions.CancelAuctionButton:IsVisible() ~= bids and auctions.BidFrame:IsVisible() == bids
                and auctions.BuyoutFrame:IsVisible() == bids, "The selected native subtab exposed the other tab's actions")
            mode, count = "A", tostring(scene.range())
        elseif house:IsVisible() and scene.sell:IsVisible() then
            assert(house.selectedTab == 2 and not buy:IsVisible())
            mode = "S"
        elseif house:IsVisible() and scene.browseButton:IsVisible() then
            assert(house.selectedTab == 1 and not buy:IsVisible())
            mode = "B"
        elseif house:IsVisible() and buy:IsVisible() then
            assert(not scene.browseButton:IsVisible())
            if listing.LoadingSpinner:IsVisible() then
                assert(not row:IsVisible() and not other:IsVisible(), "Pending search exposed an old listing")
                mode = "P"
            else
                assert(row:IsVisible() and other:IsVisible() and row.rowData.auctionID == 301 and other.rowData.auctionID == 302,
                    "The native Buy list exposed the wrong physical listings")
                local function glyph(button)
                    local icon = scene.glyph(button)
                    assert(not icon or icon == 135873, "The listing drew the wrong badge")
                    return icon and "1" or "0"
                end
                glyphs = glyph(row) .. glyph(other)
                mode = "L0"
                if GameTooltip:IsVisible() then
                    local owner, text = GameTooltip:GetOwner(), H.tooltipText(GameTooltip)
                    local info = assert(GameTooltip:GetPrimaryTooltipInfo())
                    assert(info.getterName == "GetHyperlink" and info.tooltipData.id == 12640)
                    seller = assert(text:match("Seller: (%a+)"), text)
                    assert((owner == row and seller == "Lira") or (owner == other and seller == "Tess"))
                    assert(text:find("Lionheart Helm", 1, true), text)
                    mode = owner == row and "L1" or "L2"
                end
            end
        else
            assert(not house:IsVisible(), "The pinned Auction House selected an unmodeled display")
        end
        if mode:sub(1, 1) ~= "L" then
            assert(not scene.glyph(row) and not scene.glyph(other) and not GameTooltip:IsVisible(),
                "The former Buy listings or hover remained visible")
        end
        local identity = pane .. "/" .. mode .. auctions:GetTab()
        if countChanges then
            assert(isAuction, "An update hid the player's auctions")
            identity = identity .. C_AuctionHouse.GetNumOwnedAuctionTypes() .. C_AuctionHouse.GetNumBidTypes()
        end
        return identity, table.concat({identity, glyphs, seller, count}, "/")
    end

    local function selectTab(tab)
        scene.movePointer(nil)
        tab:Click()
    end

    local function showListings()
        local results = {}
        for index, seller in ipairs({"Lira", "Tess"}) do
            results[index] = {auctionID = 300 + index, itemKey = buy.itemKey, itemLink = "item:12640",
                quantity = 1, owners = {seller}, totalNumberOfOwners = 1, timeLeft = 3,
                containsOwnerItem = false, containsAccountItem = false, containsSocketedItem = false}
        end
        scene.results(results)
        scene.event("ITEM_SEARCH_RESULTS_ADDED", buy.itemKey)
    end

    local function event(which, ownDelta, bidDelta, ...)
        local resets, dirty = scene.receivers()
        local shown = auctions:IsVisible()
        scene.event(which, ...)
        local nextResets, nextDirty = scene.receivers()
        assert(nextResets - resets == (shown and ownDelta or 0) and nextDirty - dirty == (shown and bidDelta or 0),
            "Native Auction House event reached the wrong receiver: " .. which)
    end

    local steps = {
        open = scene.open, close = scene.close,
        buy = function() selectTab(tabs.Buy) end,
        sell = function() selectTab(tabs.ItemSell) end,
        auctions = function() selectTab(tabs.Auctions) end,
        browse = function() scene.browseButton:Click(); scene.pending() end,
        listings = showListings,
        hoverFirst = function() scene.movePointer(1) end, hoverSecond = function() scene.movePointer(2) end,
        leave = function() scene.movePointer(nil) end,
        myAuctions = function() scene.allTab:Click() end, myBids = function() scene.bidsTab:Click() end,
        ownedEmpty = function() scene.counts(0); event("OWNED_AUCTIONS_UPDATED", 1, 0) end,
        ownedRefill = function() scene.counts(2); event("OWNED_AUCTIONS_UPDATED", 1, 0) end,
        bidsEmpty = function() scene.counts(nil, 0); event("BIDS_UPDATED", 0, 1) end,
        bidAdded = function() scene.counts(nil, 1); event("BID_ADDED", 0, 1, 301) end,
        ownedEvent = function() event("OWNED_AUCTIONS_UPDATED", 1, 0) end,
        bidsEvent = function() event("BIDS_UPDATED", 0, 1) end,
        settings = function() SlashCmdList.BIGBISLIST("settings") end,
        ["return"] = function() scene.movePointer(nil); ui.settingsBackButton:Click() end,
    }

    local function available(action)
        if action == "open" then return not house:IsVisible() end
        if action == "close" then return house:IsVisible() end
        if action == "buy" then return enabled(tabs.Buy) end
        if action == "sell" then return enabled(tabs.ItemSell) end
        if action == "auctions" then return enabled(tabs.Auctions) end
        if action == "browse" then return enabled(scene.browseButton) end
        if action == "listings" then return buy:IsVisible() end
        if action == "hoverFirst" then return row:IsVisible() and (not GameTooltip:IsVisible() or GameTooltip:GetOwner() ~= row) end
        if action == "hoverSecond" then return other:IsVisible() and (not GameTooltip:IsVisible() or GameTooltip:GetOwner() ~= other) end
        if action == "leave" then return GameTooltip:IsVisible() end
        if action == "myAuctions" then return enabled(scene.allTab) end
        if action == "myBids" then return enabled(scene.bidsTab) end
        if action == "return" then return enabled(ui.settingsBackButton) end
        return true
    end

    local recording
    local function play(state, action, execution)
        assert(observe() == state)
        local destination, expected = routes[state][action], displays[state][action]
        local legal = destination ~= "-"
        assert(available(action) == legal, state .. "/" .. action .. " has the wrong control availability")
        if legal then steps[action]() end
        local function publication(when)
            local _, observed = observe()
            assert(observed == expected, state .. "/" .. action .. " " .. when .. " expected " .. expected .. " and drew " .. observed)
            if recording then
                local fields = {"publication", state, action, when, expected, observed}
                if execution then fields[#fields + 1] = execution end
                print(table.concat(fields, "\t"))
            end
        end
        for frame = 1, 240 do
            H.now = H.now + 1 / 60
            H.tick()
            assert(#H.errors == 0, table.concat(H.errors, "\n"))
            publication(frame == 1 and "first" or "intervening")
            if frame >= 2 and not addon.ForeverGearRating.workScheduled and #H.timers == 0
                and (not buy:IsVisible() or not listing.scrollFrameDirty) then
                publication("settled")
                return observe(), legal and destination or nil
            end
        end
        error("The native Auction House tab or addon workspace failed to settle")
    end

    local cached = {}
    local function paths(origin)
        if cached[origin] then return cached[origin] end
        local pending, reached = {origin}, {[origin] = {}}
        for _, current in ipairs(pending) do
            for _, action in ipairs(controls) do
                local destination = routes[current][action]
                if destination ~= "-" and not reached[destination] then
                    reached[destination] = {unpack(reached[current])}
                    table.insert(reached[destination], action)
                    table.insert(pending, destination)
                end
            end
        end
        cached[origin] = reached
        return reached
    end

    local function establish(goal)
        recording = false
        local source = observe()
        for _, action in ipairs(assert(paths(source)[goal], goal)) do source = play(source, action) end
        recording = true
    end

    SlashCmdList.BIGBISLIST("")
    H.settle()
    if countChanges then
        scene.open()
        selectTab(tabs.Auctions)
        H.settle()
    end
    for index, action in ipairs(controls) do
        establish(start)
        print(table.concat({"direct-start", start, action, index}, "\t"))
        local observed, expected = play(start, action)
        print(table.concat({"model", "direct", start, action, expected or "unavailable", observed}, "\t"))
    end
    if not directOnly then
        establish(start)
        dofile("tests/forever_transition_walk.lua")(start, states, paths, play)
    end
end
