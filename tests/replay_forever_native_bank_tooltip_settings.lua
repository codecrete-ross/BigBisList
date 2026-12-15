-- The native personal bank stays open across the addon's Settings overlay.
return function(client, origin)
    local H, ui, addon, bank = client.harness, client.ui, client.addon, client.bank
    local tip, row, native = GameTooltip, client.row, client.native
    local actions = {"settings", "back", "toggle", "hover", "leave", "replace", "unrelated"}
    local scope = {"W", "T"}
    local enabled = {"1", "0"}
    local items = {
        A = {id = 22334, name = "Band of Mending", survival = "Survivability best owned", values = {"Protection", "Threat best owned"}},
        B = {id = 18718, name = "Grand Crusader's Helm", survival = "Survivability stats unavailable", values = {"Protection", "Guide Option"}},
    }
    local function parts(state) return state:match("^(.)(.)(.)(.)$") end

    local function nextState(state, action)
        local panel, setting, position, item = parts(state)
        if action == "settings" then panel, position = "T", "L"
        elseif action == "back" and panel == "T" then panel, position = "W", "L"
        elseif action == "toggle" and panel == "T" then setting, position = setting == "1" and "0" or "1", "L"
        elseif action == "hover" and position == "L" then position = "H"
        elseif action == "leave" and position == "H" then position = "L"
        elseif action == "replace" then item = item == "A" and "B" or "A"
        elseif action ~= "unrelated" then return end
        return panel .. setting .. position .. item
    end

    local function routes(start)
        local queue, known, index = {start}, {[start] = {}}, 1
        while queue[index] do
            local from = queue[index]
            index = index + 1
            for _, action in ipairs(actions) do
                local to = nextState(from, action)
                if to and not known[to] then
                    local path = {unpack(known[from])}
                    path[#path + 1] = action
                    queue[#queue + 1], known[to] = to, path
                end
            end
        end
        return known
    end

    local function canClick(button)
        return button and button:IsVisible() and button:IsEnabled() or false
    end
    local function click(button)
        assert(canClick(button), "The visible Settings control is unavailable")
        button:Click()
    end
    local function checkbox()
        for _, field in ipairs(ui.settingsWidgetPools.toggle or {}) do
            if field:IsVisible() and field.label:GetText() == "Show Big BiS List info in item tooltips" then return field.button end
        end
    end

    local function bankItem()
        local saved = addon:GetCharacterDB().bankCache
        assert(saved.scanned and #saved.links == 1 and saved.locations[1] == "20:1",
            "Settings changed the saved personal bank shape")
        for key, item in pairs(items) do
            if saved.links[1] == "item:" .. item.id then return key end
        end
        error("The saved personal bank has an unexpected item")
    end

    local function expected(state)
        local panel, setting, position, item = parts(state)
        return panel .. (panel == "T" and setting or "-") .. "/" .. (position == "L" and "-"
            or item .. (setting == "1" and "advice" or "native"))
    end

    local function observe()
        assert(bank:IsVisible() and ui.personalBankOpen and #H.errors == 0, "The Settings route lost the native personal bank")
        local panel
        if ui.settingsPanel and ui.settingsPanel:IsVisible() then
            local toggle = assert(checkbox(), "The saved Tooltip Settings section lost its visible checkbox")
            assert(ui.settingsBackButton:IsVisible() and ui.settingsBackButton.label:GetText() == "Back to BiS List",
                "The bank hover changed the visible Settings return")
            assert(not ui.contentPanel:IsVisible(), "Settings exposed the old list below its controls")
            panel = toggle:GetChecked() and "T1" or "T0"
        elseif ui.contentPanel and ui.contentPanel:IsVisible() and ui.tabButtons["By Slot"].selected then
            panel = "W-"
        else
            panel = "P-"
        end
        if not tip:IsVisible() then
            assert(not row:GetScript("OnUpdate") and #H.tooltipSectionLines(tip) == 0, "A bank row without hover retained advice")
            return panel .. "/-"
        end
        assert(tip:IsOwned(row) and row:GetScript("OnUpdate"), "The native tooltip lost its actual bank owner")
        local name, link = tip:GetItem()
        local key
        for candidate, item in pairs(items) do
            if link == "item:" .. item.id and name == item.name then key = candidate end
        end
        assert(key and tip.lines[1] == name, "The native bank tooltip changed its visible item identity")
        local lines = H.tooltipSectionLines(tip)
        if #lines == 0 then return panel .. "/" .. key .. "native" end
        local labels = {}
        for _, line in ipairs(lines) do labels[line:match("^%s*(.-)%s*$")] = true end
        local item = items[key]
        local other = key == "A" and items.B or items.A
        assert(not labels[other.survival], "The bank hover drew another item's personal advice")
        for _, label in ipairs(item.values) do
            assert(labels[label], "The resumed bank hover lost expected authored or personal advice: "
                .. label .. " from " .. table.concat(lines, " | "))
        end
        if key == "B" and not labels[item.survival] and labels["Comparing your gear…"] then
            return panel .. "/Bpending"
        end
        assert(labels[item.survival], "The resumed bank hover lost its Survivability verdict")
        return panel .. "/" .. key .. "advice"
    end

    local function published(state)
        assert(observe() == expected(state), "The settled bank Settings display disagreed with its state: " .. state)
        local _, setting, _, item = parts(state)
        assert(bankItem() == item and addon:GetAccountDB().profile.tooltips.enabled == (setting == "1")
            and addon:GetSelection().tab == "By Slot", "Settings changed a saved item, setting or tab")
    end

    local function hover() row:GetScript("OnEnter")(row) end
    local function leave() row:GetScript("OnLeave")(row) end
    local function notice(instance) H.fireEvent("TOOLTIP_DATA_UPDATE", instance) end
    local function frame()
        H.now = H.now + 1 / 60
        H.tick()
    end

    local function perform(from, action, token, record)
        published(from)
        local to = nextState(from, action)
        local target = to or from
        local panel, _, position, item = parts(from)
        local _, _, finalPosition, finalItem = parts(target)
        local control = ({settings = ui.settingsButton, back = ui.settingsBackButton, toggle = checkbox()})[action]
        if action == "settings" or action == "back" or action == "toggle" then
            assert(canClick(control) == (to ~= nil), "Settings control availability disagreed with its visible panel")
        end
        local original = position == "H" and assert(tip:GetPrimaryTooltipData()).dataInstanceID
        local draws = native:Postcalls()
        if to then
            if position == "H" and finalPosition == "L" then leave() end
            if control then click(control)
            elseif action == "hover" then hover()
            elseif action == "replace" then client.changeSlot()
            elseif action == "unrelated" then notice((original or 1000) + 10000) end
        end
        local final = expected(target)
        local replacing = action == "replace" and original
        local previous = expected(from)
        local forgotten = previous:gsub("advice$", "native")
        local verified, matching, stabilized, stableFrames
        local function sample(stage, index)
            local actual = observe()
            local choices = {final}
            if replacing and not matching then
                choices = {forgotten}
                if not verified then choices[#choices + 1] = previous end
            elseif stage ~= "settled" and not stabilized then
                if to and action == "back" then choices[#choices + 1] = "P-/-" end
                if to and (action == "hover" or replacing) and final:match("Badvice$") then
                    choices[#choices + 1] = final:gsub("Badvice$", "Bpending")
                end
            end
            local valid = false
            for _, choice in ipairs(choices) do valid = valid or choice == actual end
            assert(valid, ("%s/%s %s saw %s, expected %s"):format(from, action, stage, actual, table.concat(choices, " | ")))
            if record then
                local wanted = #choices == 1 and choices[1] or "one of " .. table.concat(choices, "|")
                local fields = {"publication", from, action, stage, wanted, actual}
                if token then fields[#fields + 1] = token end
                print(table.concat(fields, "\t"))
            end
            stabilized = stabilized or actual == final
            stableFrames = actual == final and (stableFrames or 0) + 1 or 0
            if replacing and not verified and bankItem() == finalItem then verified = index end
        end

        local last
        for index = 1, 180 do
            last = index
            if replacing and verified and index >= verified + 2 and not matching then
                assert(native:Postcalls() == draws, "A withheld matching notice redrew the stationary native bank item")
                notice(original)
                matching = true
            end
            frame()
            sample(index == 1 and "first" or "intervening", index)
            if stableFrames >= 4 then break end
        end
        assert(stableFrames >= 4, "The exact bank item never reached stable displayed advice")
        if action == "hover" and to then
            assert(native:Postcalls() == draws + 1, "A new native bank hover did not draw exactly once")
        elseif replacing then
            assert(matching and native:Postcalls() == draws + 1
                and assert(tip:GetPrimaryTooltipData()).dataInstanceID ~= original,
                "The matching notice did not replace the reused native row exactly once")
        else
            assert(native:Postcalls() == draws, "A hidden or unrelated Settings action redrew the native item")
        end
        sample("settled", last)
        published(target)
        return target, to
    end

    SlashCmdList.BIGBISLIST("")
    H.settle()
    click(ui.tabButtons["By Slot"])
    H.settle()
    click(ui.settingsButton)
    H.settle()
    click(ui.settingsWidgetPools.navigation[1].buttons.tooltips)
    H.settle()
    click(ui.settingsBackButton)
    H.settle()
    client.open()
    H.settle()
    hover()
    for _ = 1, 180 do frame() end
    published("W1HA")
    leave()
    frame()
    local initial = "W1LA"
    published(initial)
    local current = initial
    local function startAt(target)
        for _, action in ipairs(assert(routes(current)[target])) do current = perform(current, action) end
        assert(current == target)
    end

    local states = {}
    for _, panel in ipairs(scope) do
        for _, setting in ipairs(enabled) do
            for _, position in ipairs({"H", "L"}) do
                for _, item in ipairs({"A", "B"}) do states[#states + 1] = panel .. setting .. position .. item end
            end
        end
    end
    if origin == "focused" then
        for index, action in ipairs({"hover", "replace", "settings", "toggle", "hover", "replace", "unrelated",
            "back", "hover", "settings", "toggle", "hover", "back", "hover"}) do
            local to
            current, to = perform(current, action, index, true)
            assert(to)
        end
        print("Native bank Tooltip Settings focused actions", current)
        return
    end
    for index, action in ipairs(actions) do
        startAt(origin)
        print(table.concat({"direct-start", origin, action, index}, "\t"))
        local to
        current, to = perform(current, action, nil, true)
        print(table.concat({"model", "direct", origin, action, to or "unavailable", current}, "\t"))
    end
    startAt(origin)
    dofile("tests/forever_transition_walk.lua")(origin, states, routes, function(from, action, token)
        return perform(from, action, token, true)
    end)
    print("Native bank Tooltip Settings model", #states, #actions, origin)
end
