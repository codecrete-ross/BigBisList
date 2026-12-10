-- Keep one learned recipe selected while the pinned native tabs and the
-- shipped By Slot / Gear Highlights controls change visibility.
return function(H, client, host, bookTab, skillTab, item, visibleBadge, start, mode)
    local ui = BigBiSList.UI
    local profile = BigBiSList:GetAccountDB().profile.gearHighlights
    local submit = dofile("tests/forever_native_chat.lua")(client)
    local actions = {"overview", "craft", "settings", "settingsCommand", "back", "toggle"}
    local states = {"CL0", "CL1", "CS0", "CS1", "BL0", "BL1", "BS0", "BS1"}

    local function expected(source, action)
        local native, addon, enabled = source:match("^(%a)(%a)(%d)$")
        if action == "overview" then return "B" .. addon .. enabled end
        if action == "craft" then return "C" .. addon .. enabled end
        if action == "settings" or action == "settingsCommand" then return native .. "S" .. enabled end
        if action == "back" and addon == "S" then return native .. "L" .. enabled end
        if action == "toggle" and addon == "S" then return native .. "S" .. (enabled == "1" and "0" or "1") end
    end

    local function available(button) return button and button:IsVisible() and button:IsEnabled() or false end
    local function toggle()
        for _, row in ipairs(ui.settingsWidgetPools and ui.settingsWidgetPools.toggle or {}) do
            if available(row.button) and row.label:GetText() == "Crafting outputs" then return row.button end
        end
    end
    local function click(button)
        assert(available(button), "The crafting Settings control is unavailable")
        button:Click()
    end
    local function control(action)
        if action == "overview" then return bookTab end
        if action == "craft" then return skillTab end
        if action == "settings" then return ui.settingsButton end
        if action == "back" then return ui.settingsBackButton end
        if action == "toggle" then return toggle() end
    end

    submit("/bigbis")
    H.settle()
    local search = ui.searchBox
    assert(available(search))
    search:SetText("item:" .. item)
    search:GetScript("OnTextChanged")(search, true)
    search:GetScript("OnEnterPressed")(search)
    H.settle()
    click(ui.settingsButton)
    H.settle()
    click(ui.settingsWidgetPools.navigation[1].buttons.gearhighlights)
    H.settle()
    click(ui.settingsBackButton)
    H.settle()

    local function observe(label)
        assert(host:IsVisible() and ui.frame:IsVisible() and BigBiSList:GetCharacterDB().selection.tab == "By Slot")
        local native = host.CraftingPage:IsVisible() and "C" or "B"
        assert(host.BookPage:IsVisible() == (native == "B"), "The two native Professions pages overlapped")
        local settings = ui.settingsPanel and ui.settingsPanel:IsVisible()
        if settings then
            assert(ui.settingsSection == "gearhighlights" and (assert(toggle()):GetChecked() == true) == profile.crafting,
                "Gear Highlights showed an out-of-date Crafting outputs choice")
        else
            assert(ui:GetViewKey() == "bisList" and ui.stickyHeaderMode == "phase", "By Slot lost its phase columns")
            local rows = {}
            for _, row in ipairs(ui.activeRenderFrames or {}) do
                if row:IsVisible() and row.boundData then rows[#rows + 1] = row.boundData.item_id end
            end
            assert(#rows == 1 and rows[1] == item, "By Slot lost the filtered Lionheart Helm row")
        end
        local badge = visibleBadge()
        assert(badge == (native == "C" and profile.crafting and 135873 or nil),
            (label or "model setup") .. " showed a crafting badge inconsistent with the selected setting")
        return native .. (settings and "S" or "L") .. (profile.crafting and "1" or "0")
    end

    local function play(source, action, execution, record)
        assert(observe() == source)
        local target = expected(source, action)
        if action == "settingsCommand" then
            submit("/bigbis settings")
        else
            local button = control(action)
            assert(available(button) == (target ~= nil), source .. "/" .. action .. " unexpected control availability")
            if target then click(button) end
        end
        local wanted = target or source
        local function sample(phase)
            local seen = observe(source .. "/" .. action .. " " .. phase)
            assert(seen == wanted, source .. "/" .. action .. " " .. phase .. " expected " .. wanted .. ", saw " .. seen)
            if record then print(table.concat({"publication", source, action, phase, wanted, seen, execution}, "\t")) end
        end
        local tick = H.tick
        H.now = H.now + 1/60
        tick()
        sample("first")
        H.tick = function()
            local pending = tick()
            sample("intervening")
            return pending
        end
        H.settle()
        H.tick = tick
        sample("settled")
        return wanted, target
    end

    local function paths(origin)
        local route, queue = {[origin] = {}}, {origin}
        for _, source in ipairs(queue) do
            for _, action in ipairs(actions) do
                local target = expected(source, action)
                if target and not route[target] then
                    local path = {unpack(route[source])}
                    path[#path + 1] = action
                    route[target] = path
                    queue[#queue + 1] = target
                end
            end
        end
        assert(#queue == #states, "A modeled profession state is disconnected")
        return route
    end

    local current = observe()
    local function position()
        for _, action in ipairs(assert(paths(current)[start])) do current = play(current, action) end
    end
    position()
    if mode ~= "walk" then
        for _, action in ipairs(actions) do
            position()
            local target
            current, target = play(start, action, nil, true)
            print(table.concat({"model", "direct", start, action, target or "unavailable",
                current}, "\t"))
        end
    end
    if mode ~= "direct" then
        position()
        dofile("tests/forever_transition_walk.lua")(start, states, paths, function(source, action, execution)
            return play(source, action, execution, true)
        end)
    end
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
end
