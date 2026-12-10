-- Search publishes the committed query while the player edits a separate draft.
return function(H, ui, publications, columns, start, trackCombat)
    local name = "Grand Crusader's Helm"
    local texts = {["0"] = "", ["1"] = name}
    local membership = {["0"] = "18718,22334", ["1"] = "18718,228545"}
    local input, timers = assert(ui.searchBox), {}
    local nativeAfter = C_Timer.After
    C_Timer.After = function(seconds, callback)
        if seconds == 0.12 then timers[#timers + 1] = callback
        else nativeAfter(seconds, callback) end
    end

    local actions = {"focus", "blur", "typeMatch", "typeEmpty", "enter", "escape", "clear", "settings", "back", "wait"}
    local combatEvents = {enterCombat = "PLAYER_REGEN_DISABLED", leaveCombat = "PLAYER_REGEN_ENABLED"}
    if trackCombat then
        InCombatLockdown = function() return H.inCombat == true end
        actions[#actions + 1], actions[#actions + 2] = "enterCombat", "leaveCombat"
    end
    local function state(panel, query, draft, combat)
        return panel .. query .. draft .. (trackCombat and (combat and "1" or "0") or "")
    end
    local states = {}
    for _, query in ipairs({"0", "1"}) do
        for _, draft in ipairs({"0", "1"}) do
            for _, panel in ipairs({"L", "F", "S"}) do
                states[#states + 1] = state(panel, query, draft, false)
                if trackCombat then states[#states + 1] = state(panel, query, draft, true) end
            end
        end
    end
    table.sort(states)

    local function expected(source, action)
        local panel, query, draft = source:sub(1, 1), source:sub(2, 2), source:sub(3, 3)
        local combat = source:sub(4, 4) == "1"
        if action == "enterCombat" and not combat then return state(panel, query, draft, true) end
        if action == "leaveCombat" and combat then return state(panel, query, draft, false) end
        if action == "focus" and panel == "L" then return state("F", query, draft, combat) end
        if action == "blur" and panel == "F" then return state("L", query, draft, combat) end
        if action == "typeMatch" and panel == "F" and draft == "0" then return state("F", query, "1", combat) end
        if action == "typeEmpty" and panel == "F" and draft == "1" then return state("F", query, "0", combat) end
        if action == "enter" and panel == "F" then return state("L", draft, draft, combat) end
        if action == "escape" and panel == "F" then return state("L", "0", "0", combat) end
        if action == "clear" and (panel == "F" or (panel == "L" and draft == "1")) then return state("L", "0", "0", combat) end
        if action == "settings" then return state("S", query, draft, combat) end
        if action == "back" and panel == "S" then return state("L", query, draft, combat) end
        if action == "wait" then return panel == "S" and source or state(panel, draft, draft, combat) end
    end

    local function queryCode(text)
        assert(text == name or text == "" or text == nil, "Unexpected search input " .. tostring(text))
        return text == name and "1" or "0"
    end

    local function available(frame)
        return frame and frame:IsVisible() and frame:IsEnabled() or false
    end

    local function observe()
        assert(#H.errors == 0, table.concat(H.errors, "\n"))
        local filters = ui:GetFilters("By Slot")
        local query, draft = queryCode(filters.search), queryCode(filters.searchText)
        local combat = trackCombat and InCombatLockdown()
        if ui:GetSelection().tab == "Settings" then
            assert(ui.settingsPanel and ui.settingsPanel:IsVisible())
            assert(not input:IsVisible() and not input:HasFocus() and available(ui.settingsBackButton))
            return state("S", query, draft, combat)
        end
        assert(ui:GetSelection().tab == "By Slot" and input:IsVisible() and input:GetText() == texts[draft])
        assert(ui.stickyHeaderMode == "phase" and publications[#publications].columns == columns
            and publications[#publications].list == membership[query],
            "The visible rows did not match the committed query")
        return state(input:HasFocus() and "F" or "L", query, draft, combat)
    end

    local checked = 0
    local function verifyPublications(previous, query)
        local complete = false
        for index = previous + 1, #publications do
            local record = publications[index]
            local final = record.list == membership[query]
            local pendingCatalog = query == "1" and not complete and record.list == "18718" and record.status == "1 result"
            assert(record.mode == "phase" and record.columns == columns and (final or pendingCatalog),
                "A search publication used a previous draft or discarded the gear-table columns")
            complete = complete or final
            checked = checked + 1
        end
    end

    local function deliver(source, destination)
        -- The harness holds only the actual search debounce callbacks. Deliver
        -- them in submission order and inspect each superseded callback.
        local queued = timers
        timers = {}
        for index, callback in ipairs(queued) do
            local before = #publications
            nativeAfter(0, callback)
            H.settle()
            local state = index == #queued and destination or source
            assert(observe() == state, "An earlier search timer committed a superseded draft")
            verifyPublications(before, state:sub(2, 2))
        end
    end

    local function play(source, action, step, report)
        assert(observe() == source)
        local target = expected(source, action)
        local wanted, tick = target or source, H.tick
        local frameCount = 0
        local function printDraw(stage, allowed, seen)
            if not report then return end
            local fields = {"publication", source, action, stage, allowed, seen}
            if step then fields[#fields + 1] = step end
            print(table.concat(fields, "\t"))
        end
        H.tick = function(...)
            local work = tick(...)
            frameCount = frameCount + 1
            local filters = ui:GetFilters("By Slot")
            local query, draft = queryCode(filters.search), queryCode(filters.searchText)
            local inSettings = ui:GetSelection().tab == "Settings"
            local panel = inSettings and "S" or input:HasFocus() and "F" or "L"
            local seen = state(panel, query, draft, trackCombat and InCombatLockdown())
            local allowed = action == "wait" and source ~= wanted and "one of " .. source .. "|" .. wanted or wanted
            assert(seen == wanted or (action == "wait" and seen == source),
                source .. "/" .. action .. " visible search controls saw " .. seen .. " wanted " .. allowed)
            if inSettings then
                assert(ui.settingsPanel:IsVisible() and ui.settingsBackButton:IsVisible() and not input:IsVisible(),
                    "Search exposed its controls through Settings")
            else
                local ids, headings = {}, {}
                for _, row in ipairs(ui.activeRenderFrames or {}) do
                    if row:IsVisible() and row.boundData and row.boundData.item_id then
                        ids[#ids + 1] = row.boundData.item_id
                    end
                end
                for _, column in ipairs(ui.stickyColumnHeader.columnButtons or {}) do
                    if column:IsVisible() then headings[#headings + 1] = column.label:GetText() end
                end
                local membershipDraw = table.concat(ids, ",")
                local status = ui.resultCountText:GetText()
                assert(input:IsVisible() and ui.stickyHeaderMode == "phase" and table.concat(headings, "|") == columns,
                    source .. "/" .. action .. " visible search lost its gear-table header")
                local pending = query == "1" and membershipDraw == "18718" and status == "1 result"
                assert(membershipDraw == membership[query] or pending,
                    source .. "/" .. action .. " visible search drew " .. membershipDraw .. " for query " .. query .. " (" .. status .. ")")
            end
            printDraw(frameCount == 1 and "first" or "intervening", allowed, seen)
            return work
        end
        local before = #publications
        if action == "back" then assert(available(ui.settingsBackButton) == (target ~= nil)) end
        if action == "settings" then assert(available(ui.settingsButton)) end
        if action == "clear" then assert(available(input.clearButton) == (target ~= nil)) end
        if target then
            if action == "settings" then ui.settingsButton:Click()
            elseif action == "back" then ui.settingsBackButton:Click()
            elseif action == "focus" then input:SetFocus()
            elseif action == "blur" then input:ClearFocus()
            elseif action == "typeMatch" or action == "typeEmpty" then
                input:HighlightText()
                input:Insert(action == "typeMatch" and name or "")
                assert(#publications == before, "A user edit published before committing the search")
            elseif action == "enter" then input:GetScript("OnEnterPressed")(input)
            elseif action == "escape" then input:GetScript("OnEscapePressed")(input)
            elseif action == "clear" then
                local beforeSound = H.searchClearSounds and H.searchClearSounds()
                input.clearButton:Click()
                if beforeSound then
                    assert(H.searchClearSounds() == beforeSound + 1, "Clear missed Blizzard's native callback")
                end
            elseif combatEvents[action] then
                H.inCombat = action == "enterCombat"
                H.fireEvent(combatEvents[action])
            else deliver(source, target) end
        end
        H.now = H.now + 1 / 60
        H.settle()
        H.tick = tick
        assert(frameCount > 0, "The search action has no first visible draw")
        local actual = observe()
        printDraw("settled", wanted, actual)
        assert(actual == (target or source), ("%s/%s expected %s, saw %s"):format(source, action, target or source, actual))
        if action ~= "wait" then verifyPublications(before, actual:sub(2, 2)) end
        return actual, target
    end

    local function paths(source)
        local queue, routes, index = {source}, {[source] = {}}, 1
        while queue[index] do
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
    assert(current == state("L", "0", "0", false))
    local debounce = {"focus", "typeMatch", "typeEmpty", "typeMatch", "wait", "clear"}
    if trackCombat then
        -- Deliver the same superseded timers with the combat boundary before
        -- settlement and again with the boundary after settlement.
        debounce = {"focus", "typeMatch", "enterCombat", "typeEmpty", "typeMatch", "wait", "leaveCombat", "clear",
            "focus", "typeMatch", "wait", "enterCombat", "settings", "leaveCombat", "back", "clear"}
    end
    for _, action in ipairs(debounce) do current = play(current, action) end
    local function follow(goal)
        local path = assert(paths(current)[goal], "No search route to " .. goal)
        for _, action in ipairs(path) do current = play(current, action) end
        assert(current == goal)
        return table.concat(path, ",")
    end
    for execution, action in ipairs(actions) do
        follow(start)
        print(table.concat({"direct-start", start, action, execution}, "\t"))
        local destination
        current, destination = play(start, action, nil, true)
        print(table.concat({"model", "direct", start, action, destination or "unavailable", current}, "\t"))
    end
    follow(start)
    dofile("tests/forever_transition_walk.lua")(start, states, paths, function(source, action, step)
        return play(source, action, step, true)
    end)
    C_Timer.After = nativeAfter
    print("Search focus checked publications", checked)
end
