-- This scope keeps one saved ring and one portable bank slot. The visible
-- ownership cell is the player-facing witness for a verified bank refresh.
return function(client, origin, mode)
    local H, ui, addon, nativeBank = client.harness, client.ui, client.addon, client.bank
    local savedRing, otherItem = client.primary, client.alternate
    local actions = {"settings", "back", "openBank", "closeBank", "changeSlot", "restrict", "recover", "duplicate"}
    local initial = "WCRAA"
    local function stateParts(state)
        return state:match("^(.)(.)(.)(.)(.)(.?)$")
    end
    local function destination(state, action)
        local pane, bank, readable, slot, saved, dirty = stateParts(state)
        local oldSaved = saved
        if action == "settings" then
            if pane == "W" then pane, dirty = "T", "0" end
        elseif action == "back" and pane == "T" then
            pane, dirty = "W", ""
        elseif action == "openBank" and bank == "C" then
            bank = "O"
        elseif action == "closeBank" and bank == "O" then
            bank = "C"
        elseif action == "changeSlot" and bank == "O" then
            slot = slot == "A" and "B" or "A"
        elseif action == "restrict" and bank == "O" and readable == "R" then
            readable = "F"
        elseif action == "recover" and bank == "O" and readable == "F" then
            readable = "R"
        elseif action ~= "duplicate" then
            return
        end
        if bank == "O" and readable == "R" then saved = slot end
        if pane == "T" and saved ~= oldSaved then dirty = "1" end
        return pane .. bank .. readable .. slot .. saved .. dirty
    end

    local function paths(start)
        local queue, routes, index = {start}, {[start] = {}}, 1
        while queue[index] do
            local from = queue[index]
            index = index + 1
            for _, action in ipairs(actions) do
                local to = destination(from, action)
                if to and not routes[to] then
                    local sequence = {unpack(routes[from])}
                    sequence[#sequence + 1] = action
                    queue[#queue + 1], routes[to] = to, sequence
                end
            end
        end
        return routes
    end

    local function click(button)
        assert(button and button:IsVisible() and button:IsEnabled(), "The native-bound workspace control is unavailable")
        button:Click()
    end

    local function key(id) return "item:" .. id end
    local function savedBank()
        local data = addon:GetCharacterDB().bankCache
        assert(data.scanned and #data.links == 1 and data.locations[1] == "20:1"
            and (data.links[1] == key(savedRing) or data.links[1] == key(otherItem)),
            "The verified personal bank snapshot changed its shape")
        return data.links[1] == key(savedRing) and "A" or "B"
    end

    local headers = "Item,Recommendation,Where to go,Owned"
    local function expectedDisplay(state)
        local pane, bank, _, _, saved = stateParts(state)
        if pane == "T" then return bank .. "/Settings/Back to Wishlist" end
        return bank .. "/Wishlist/" .. headers .. "/" .. (saved == "A" and "In bank · Last visit" or "Missing")
    end
    local function display()
        assert(#H.errors == 0 and not ui.failedRefresh, table.concat(H.errors, "\n"))
        local bank = nativeBank:IsVisible() and "O" or "C"
        assert(ui.personalBankOpen == (bank == "O"), "Wishlist changed the scope of the native bank")
        if ui.settingsPanel and ui.settingsPanel:IsVisible() then
            assert(not ui.contentPanel:IsVisible() and not ui.tabBar:IsVisible(), "Wishlist was visible through Settings")
            return bank .. "/Settings/" .. ui.settingsBackButton.label:GetText()
        end
        if not ui.contentPanel:IsVisible() then return bank .. "/Pending" end
        local header = ui.stickyColumnHeader
        if (not header or not header:IsVisible()) and ui.emptyLabel:IsVisible()
            and ui.emptyLabel:GetText() == "Loading" then return bank .. "/Pending" end
        assert(ui.stickyHeaderMode == "wishlist" and header:IsVisible(), "The bank event lost the Wishlist columns")
        local labels = {}
        for _, button in ipairs(header.columnButtons) do
            local label = button.label:GetText()
            if button:IsVisible() and label and label ~= "" then labels[#labels + 1] = label end
        end
        local count, status = 0, nil
        for _, frame in ipairs(ui.activeRenderFrames or {}) do
            if frame:IsVisible() and ui:IsCurrentRenderFrame(frame) and frame.boundData then
                count = count + 1
                assert(frame.boundData.item_id == savedRing and frame.nameText.fullText == "Band of Mending"
                    and frame.actionButton.selected, "The visible saved row changed its exact item or collection membership")
                local cell = frame.cells.owned
                assert(cell and cell:IsVisible(), "The saved row omitted its ownership cell")
                status = cell.fullText
            end
        end
        assert(count == 1, "The Wishlist did not realize exactly one saved row")
        return bank .. "/Wishlist/" .. table.concat(labels, ",") .. "/" .. tostring(status)
    end

    local function settle(expected)
        local actual, wanted = display(), expectedDisplay(expected)
        assert(actual == wanted, "Wrong settled Wishlist paint: " .. actual .. " expected " .. wanted)
        local _, _, _, _, saved = stateParts(expected)
        assert(savedBank() == saved and ui.currentOwned[savedRing] == (saved == "A" and "bank" or nil),
            "Wishlist ownership and the last verified personal bank copy disagreed")
        assert(addon:GetSelection().tab == "Wishlist" and addon:GetCharacterDB().wishlist[tostring(savedRing)],
            "The bank interaction changed the saved tab or collection")
    end

    local controls = {
        settings = function() click(ui.settingsButton) end,
        back = function() click(ui.settingsBackButton) end,
        openBank = client.open, closeBank = client.close,
        changeSlot = client.changeSlot, restrict = function() client.readable(false) end,
        recover = function() client.readable(true) end, duplicate = client.notify,
    }

    local function perform(from, action, run, record)
        settle(from)
        local to = destination(from, action)
        local target = to or from
        local final = expectedDisplay(target)
        local oldBank, oldHistory = from:sub(2, 2), from:sub(5, 5)
        local newBank, newHistory = target:sub(2, 2), target:sub(5, 5)
        local old = newBank .. display():sub(2)
        local dirtyReturn = action == "back" and from:sub(6) == "1"
        local allowPending = dirtyReturn or oldHistory ~= newHistory
        local before = ui.renderModelSerial
        if action == "settings" or action == "back" then
            local button = action == "settings" and ui.settingsButton or ui.settingsBackButton
            assert((button and button:IsVisible() and button:IsEnabled() or false) == (to ~= nil),
                "The actual workspace controls disagree with the route")
        end
        if to then controls[action]() end
        assert(savedBank() == oldHistory, "The bank committed its queued scan in the caller")
        local terminal = false
        local function sample(phase)
            local actual = display()
            local choices = {final}
            if phase ~= "settled" and not terminal and to and action ~= "back"
                and old ~= final and oldBank == newBank
                and (newHistory == oldHistory or ui.renderModelSerial == before) then
                choices[#choices + 1] = old
            end
            if phase ~= "settled" and not terminal and allowPending then choices[#choices + 1] = newBank .. "/Pending" end
            local match = false
            for _, choice in ipairs(choices) do match = match or actual == choice end
            assert(match, ("%s/%s %s saw %s, expected %s"):format(from, action, phase, actual, table.concat(choices, " | ")))
            terminal = terminal or actual == final
            if record then
                local fields = {"publication", from, action, phase,
                    #choices == 1 and final or "one of " .. table.concat(choices, "|"), actual}
                if run then fields[7] = run end
                print(table.concat(fields, "\t"))
            end
        end
        local tick, frames = H.tick, 0
        function H.tick(...)
            local activity = tick(...)
            frames = frames + 1
            sample(frames == 1 and "first" or "intervening")
            return activity
        end
        H.now = H.now + 1 / 60
        H.settle()
        H.tick = tick
        assert(frames > 0)
        sample("settled")
        settle(target)
        return target, to
    end

    local saved = addon:GetCharacterDB().wishlist
    saved[tostring(savedRing)] = true
    H.itemNames[savedRing] = "Band of Mending"
    SlashCmdList.BIGBISLIST("")
    H.settle()
    click(ui.tabButtons.Wishlist)
    H.settle()
    settle(initial)
    local current = initial
    local function visit(target)
        for _, action in ipairs(assert(paths(current)[target], target)) do current = perform(current, action) end
        assert(current == target)
    end

    if mode == "focused" then
        local sequence = {"settings", "openBank", "restrict", "changeSlot", "duplicate", "recover", "back",
            "settings", "changeSlot", "closeBank", "back", "openBank", "restrict", "changeSlot", "closeBank",
            "settings", "back", "openBank", "recover", "closeBank"}
        for index, action in ipairs(sequence) do
            local goal
            current, goal = perform(current, action, index, true)
            assert(goal)
        end
        print("Bank and Wishlist focused actions", #sequence, current)
        return
    end

    local states = {}
    for state in pairs(paths(initial)) do states[#states + 1] = state end
    table.sort(states)
    for index, action in ipairs(actions) do
        visit(origin)
        print(table.concat({"direct-start", origin, action, index}, "\t"))
        local goal
        current, goal = perform(origin, action, nil, true)
        print(table.concat({"model", "direct", origin, action, goal or "unavailable", current}, "\t"))
    end
    visit(origin)
    dofile("tests/forever_transition_walk.lua")(origin, states, paths, function(from, action, run)
        return perform(from, action, run, true)
    end)
    print("Bank and Wishlist model", #states, #actions, origin)
end
