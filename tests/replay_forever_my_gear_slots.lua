-- Select the physical My Gear tiles with the recorded two-handed Paladin outfit.
local runtime, build, start, mode = assert(arg[1]), assert(arg[2]), arg[3], arg[4]
local H = dofile("tests/lua_ui_harness.lua")
local worn = dofile("tests/fixtures/forever_ret59_gear.lua").equipment
local slots = {
    {"Head", "Head", 1, "Head", true},
    {"Neck", "Neck", 2, "Neck", true},
    {"Shoulder", "Shoulder", 3, "Shoulder", true},
    {"Back", "Back", 15, "Back", true},
    {"Chest", "Chest", 5, "Chest", true},
    {"Wrist", "Wrist", 9, "Wrist", true},
    {"Hands", "Hands", 10, "Hands", true},
    {"Waist", "Waist", 6, "Waist", true},
    {"Legs", "Legs", 7, "Legs", true},
    {"Feet", "Feet", 8, "Feet", true},
    {"Finger0", "Finger 1", 11, "Rings", true},
    {"Finger1", "Finger 2", 12, "Rings", true},
    {"Trinket0", "Trinket 1", 13, "Trinkets", true},
    {"Trinket1", "Trinket 2", 14, "Trinkets", true},
    {"MainHand", "Main Hand", 16, "Main Hand", true},
    {"OffHand", "Off Hand", 17, nil, false, "Two-handed weapon equipped"},
    {"Ranged", "Ranged/Relic", 18, "Ranged/Relic", false, "Empty slot"},
}

GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
GetInventoryItemID = function(_, slot) return worn[slot] and worn[slot].id end
GetInventoryItemLink = function(_, slot) return worn[slot] and worn[slot].link end
local itemInfoInstant = GetItemInfoInstant
GetItemInfoInstant = function(item)
    if tonumber(item) == 280056 or tostring(item):find("item:280056:", 1, true) then
        return 280056, "Weapon", "Two-Handed Axes", "INVTYPE_2HWEAPON", 1, 2, 1
    end
    return itemInfoInstant(item)
end

local ui = H.loadForeverPackage(runtime)
local addon = BigBiSList
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 1280, 740, false
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
SlashCmdList.BIGBISLIST("")
H.settle()

local function available(control)
    return control and control:IsVisible() and control:IsEnabled() or false
end
local function fullText(label)
    return label.fullText or label:GetText()
end
local function click(control)
    assert(available(control), "Expected a visible, enabled control")
    control:Click()
end
local function itemName(piece)
    return piece.link:match("|h%[(.-)%]|h")
end

local publications, actions = 0, 0
local report = start == nil
local function transition(from, action, control, expected, pending, observe, execution)
    local function record(phase, allowed, actual)
        if report then
            local fields = {"publication", from, action, phase, allowed, actual}
            fields[7] = execution
            print(table.concat(fields, "\t"))
        end
        publications = publications + 1
    end
    local wanted = pending and "one of " .. pending .. "|" .. expected or expected
    actions = actions + 1
    click(control)
    local first = observe(false)
    assert(first == expected or first == pending, from .. "/" .. action .. " published an unexpected first draw")
    record("first", wanted, first)
    local last = first
    local tick = H.tick
    function H.tick(...)
        local busy = tick(...)
        local actual = observe(false)
        assert(actual == expected or actual == pending and last == pending,
            from .. "/" .. action .. " returned to a pending or different surface")
        if last ~= actual then
            record("intervening", expected, actual)
            last = actual
        end
        return busy
    end
    H.settle()
    H.tick = tick
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    local settled = observe(true)
    assert(settled == expected, from .. "/" .. action .. " settled at a different surface")
    record("settled", expected, settled)
    return settled
end

transition("list", "gear", ui.tabButtons.Equipped, "gear", "gear/pending", function(settled)
    assert(ui:GetSelection().tab == "Equipped" and not ui.slotComparison)
    if ui.gearFrame and ui.gearFrame:IsVisible() then return "gear" end
    assert(not settled, "My Gear did not publish the physical slots")
    return "gear/pending"
end)
local gear = ui.gearFrame
local summary = gear.summary
local function checkTiles()
    for _, slot in ipairs(slots) do
        local key, label, id = unpack(slot, 1, 3)
        local tile, piece = gear.slots[key], worn[id]
        assert(available(tile), "Missing physical tile " .. label)
        assert(tile.stateIcon:IsVisible() == (key == "OffHand"), "Wrong state icon on physical tile " .. label)
        assert(tile.iconButton.itemId == (piece and piece.id or nil), "Wrong item on physical tile " .. label)
        assert(fullText(tile.itemName) == (piece and itemName(piece) or label),
            ("Wrong visible tile name for %s: %s"):format(key, tostring(fullText(tile.itemName))))
    end
end
local function checkSummary(slot, details)
    local key, label, id, filter, canCompare, empty = unpack(slot, 1, 6)
    local tile, piece = gear.slots[key], worn[id]
    assert(ui:GetSelection().tab == "Equipped" and gear:IsVisible() and not ui.slotComparison,
        "My Gear left its workspace")
    assert(summary:IsVisible() and summary.slot:GetText() == label and tile.selected,
        "My Gear showed another slot's summary for " .. key)
    for _, other in pairs(gear.slots) do
        assert(other.selected == (other == tile), "My Gear lit two different physical tiles")
    end
    assert(available(summary.findButton) == (filter ~= nil) and available(summary.detailsButton) == (piece ~= nil)
        and available(summary.statCompare) == canCompare, "Wrong summary control availability for " .. label)
    assert(summary.itemButton.itemId == (piece and piece.id or nil)
        and fullText(summary.itemName) == (piece and itemName(piece) or empty),
        ("Wrong summary item for %s: %s"):format(key, tostring(fullText(summary.itemName))))
    if details then
        local header = ui.detailsIdentity
        assert(piece and ui.details:IsVisible() and ui.selectedItemId == piece.id and header and header:IsVisible()
            and header.iconButton.itemId == piece.id and fullText(header.name) == itemName(piece),
            "Details showed a different worn item for " .. label)
    else
        assert(not ui.details:IsVisible(), "A hidden Details panel reappeared in My Gear")
    end
    return key .. (details and "/details" or "/summary")
end
local function checkCompare(slot, settled, origin)
    origin = origin or "My Gear"
    local key, label, id, filter = unpack(slot, 1, 4)
    local title = ({Rings = "Ring", Trinkets = "Trinket"})[filter] or label
    local weaponSlots = {["Main Hand"] = true, ["Two Hand"] = true, ["Dual Wield"] = true, ["One Hand"] = true}
    local state, piece = ui.slotComparison, worn[id]
    assert(state and ui.comparisonFrame:IsVisible() and state.origin.label == origin and ui.comparisonBackButton:IsVisible()
        and ui.comparisonBackButton.label:GetText() == "Back to " .. origin, "Missing My Gear comparison or return")
    local reference, heading = state.reference, ui.comparisonTitle:GetText()
    assert(reference.slotKey == key and (reference.item_id == piece.id or state.poolJob and reference.item_id == nil)
        and heading == "Compare " .. title,
        ("Compare used a different physical reference for %s: %s, %s, %s"):format(
            key, tostring(reference.slotKey), tostring(reference.item_id), tostring(heading)))
    assert(state.ownership == "recommended" and state.purposeLabel == "Damage", "Compare opened in the wrong scope")
    if state.poolJob then
        assert(not settled and #state.entries == 1 and state.entries[1].title == "Comparing gear for this slot…",
            "Pending Compare kept results for a different physical reference")
        return key .. "/compare-pending"
    end
    assert(#state.entries > 0, "Compare lost its settled recommendation display")
    for _, entry in ipairs(state.entries) do
        if entry.kind == "row" then
            local row = entry.data
            assert(row.item_id and (row.slot == title or key == "MainHand" and weaponSlots[row.slot]),
                "Compare displayed a candidate for a different physical slot")
        end
    end
    return key .. "/compare"
end

checkTiles()
if start == "calculation" then
    local head, neck = slots[1], slots[2]
    local lines = {
        Head = {"Use Foreman's Head Protector", "+15 Strength (+24 points)", "55.8 points"},
        Neck = {"Use Sentimental Locket", "+1 percentage point Hit (+45.1 points)", "56.3 points"},
    }
    local function disclosure(key)
        for _, block in ipairs(ui.detailsWidgetPools.collapsible or {}) do
            if block:IsVisible() and block.title:GetText() == "Rank and calculation" then
                assert(block.sectionKey == key, "A recycled Details disclosure kept the previous item")
                return block
            end
        end
        error("The selected item's rank calculation was missing")
    end
    local function detailsWithCalculation(slot, open)
        checkSummary(slot, true)
        local key, id = slot[1], worn[slot[3]].id
        local block = disclosure("calculation:" .. id)
        assert(block.body:IsVisible() == open, "Rank calculation disclosure appeared on the wrong draw for " .. key)
        if open then
            local text = fullText(block.body)
            local other = key == "Head" and "Neck" or "Head"
            assert(text:find("Default spec weights · Retribution · Pre-Raid", 1, true)
                and not text:find(lines[other][1], 1, true), "Rank calculation changed its item or scoring basis")
            for _, line in ipairs(lines[key]) do
                assert(text:find(line, 1, true), "Rank calculation lost verified evidence for " .. key .. ": " .. line)
            end
        end
        return key .. (open and "/expanded" or "/collapsed")
    end

    report = true
    local from = transition("gear", "head", gear.slots.Head, "Head/summary", nil,
        function() return checkSummary(head, false) end)
    from = transition(from, "details", summary.detailsButton, "Head/collapsed", nil,
        function() return detailsWithCalculation(head, false) end)
    from = transition(from, "expand", disclosure("calculation:22223").header, "Head/expanded", nil,
        function() return detailsWithCalculation(head, true) end)
    from = transition(from, "neck", gear.slots.Neck, "Neck/collapsed", nil,
        function() return detailsWithCalculation(neck, false) end)
    from = transition(from, "expand", disclosure("calculation:276740").header, "Neck/expanded", nil,
        function() return detailsWithCalculation(neck, true) end)
    from = transition(from, "head", gear.slots.Head, "Head/expanded", nil,
        function() return detailsWithCalculation(head, true) end)
    from = transition(from, "settings", ui.settingsButton, "Head/settings", "Head/settings-pending", function(settled)
        if ui.settingsPanel and ui.settingsPanel:IsVisible() then
            assert(ui.settingsBackButton:IsVisible() and ui.settingsBackButton.label:GetText() == "Back to Details"
                and not ui.details:IsVisible() and addon:GetSelection().tab == "Equipped",
                "Settings lost the selected calculation return")
            return "Head/settings"
        end
        assert(not settled)
        return "Head/settings-pending"
    end)
    from = transition(from, "back", ui.settingsBackButton, "Head/expanded", "Head/details-pending", function(settled)
        if ui.details:IsVisible() and ui.detailsIdentity and ui.detailsIdentity:IsVisible() then
            return detailsWithCalculation(head, true)
        end
        assert(not settled)
        return "Head/details-pending"
    end)
    from = transition(from, "compare", ui.detailsCompareButton, "Head/compare", "Head/compare-pending",
        function(settled) return checkCompare(head, settled, "Details") end)
    from = transition(from, "back", ui.comparisonBackButton, "Head/expanded", nil,
        function() return detailsWithCalculation(head, true) end)
    from = transition(from, "collapse", disclosure("calculation:22223").header, "Head/collapsed", nil,
        function() return detailsWithCalculation(head, false) end)
    transition(from, "neck", gear.slots.Neck, "Neck/expanded", nil,
        function() return detailsWithCalculation(neck, true) end)
    print("My Gear rank calculation", actions, "actions", publications, "publications")
    return
end
if start then
    local slotsByKey, states, choices = {}, {}, {}
    for _, slot in ipairs(slots) do
        local key = slot[1]
        slotsByKey[key] = slot
        for _, pane in ipairs({"G", "S"}) do states[#states + 1] = pane .. key end
        choices[#choices + 1] = "select-" .. key
    end
    choices[#choices + 1] = "settings"
    choices[#choices + 1] = "back"

    local function destination(source, action)
        local pane, key = source:sub(1, 1), source:sub(2)
        if action == "settings" then return "S" .. key end
        if action == "back" and pane == "S" then return "G" .. key end
        local select = action:match("^select%-(.+)$")
        if pane == "G" and select then return "G" .. select end
    end
    local function observe(state, settled)
        local pane, key = state:sub(1, 1), state:sub(2)
        local slot = assert(slotsByKey[key])
        local inSettings = ui.settingsPanel and ui.settingsPanel:IsVisible()
        assert(addon:GetSelection().tab == "Equipped" and not ui.slotComparison and not ui.details:IsVisible(),
            "Settings changed the selected My Gear workspace")
        if pane == "S" then
            if inSettings then
                assert(ui:GetSelection().tab == "Settings" and not gear:IsVisible() and ui.settingsBackButton:IsVisible()
                    and ui.settingsBackButton.label:GetText() == "Back to My Gear",
                    "Settings lost the My Gear return")
                assert(summary.slot:GetText() == slot[2] and gear.slots[key].selected,
                    "Settings forgot the selected physical tile")
                return state
            end
        elseif not inSettings and gear:IsVisible() and summary:IsVisible() then
            checkSummary(slot, false)
            return state
        end
        assert(not settled, "The My Gear or Settings destination was never published")
        return state .. "/pending"
    end
    local function perform(source, action, execution)
        assert(observe(source, true) == source)
        local key = action:match("^select%-(.+)$")
        local button = key and gear.slots[key] or action == "back" and ui.settingsBackButton or ui.settingsButton
        local target = destination(source, action)
        assert(available(button) == (target ~= nil), source .. "/" .. action .. " control availability")
        if not target then return source end
        local pending = not key and target .. "/pending" or nil
        transition(source, action, button, target, pending, function(settled) return observe(target, settled) end, execution)
        return target, target
    end
    local function paths(source)
        local routes, queue, cursor = {[source] = {}}, {source}, 1
        while queue[cursor] do
            local from = queue[cursor]
            cursor = cursor + 1
            for _, action in ipairs(choices) do
                local to = destination(from, action)
                if to and not routes[to] then
                    local route = {unpack(routes[from])}
                    route[#route + 1] = action
                    routes[to], queue[#queue + 1] = route, to
                end
            end
        end
        return routes
    end

    local current
    local startingKey = start:sub(2)
    click(gear.slots[startingKey])
    H.settle()
    current = "G" .. startingKey
    local function follow(goal)
        for _, action in ipairs(assert(paths(current)[goal])) do current = perform(current, action) end
        assert(current == goal)
    end
    follow(start)
    for _, action in ipairs(choices) do
        report = false
        follow(start)
        report = true
        local expected
        current, expected = perform(start, action)
        print(table.concat({"model", "direct", start, action, expected or "unavailable", current}, "\t"))
    end
    if mode ~= "direct" then
        report = false
        follow(start)
        report = true
        dofile("tests/forever_transition_walk.lua")(start, states, paths, perform)
    end
    print("My Gear selection and Settings", start, "publications", publications)
    return
end

local from = "gear"
for _, slot in ipairs(slots) do
    local key, _, id, filter, canCompare = unpack(slot, 1, 5)
    local piece = worn[id]
    local tile = gear.slots[key]
    local summaryState, detailsState = key .. "/summary", key .. "/details"
    from = transition(from, "select-" .. key, tile, summaryState, nil,
        function() return checkSummary(slot, false) end)
    if piece then
        from = transition(from, "details", summary.detailsButton, detailsState, nil,
            function() return checkSummary(slot, true) end)
        from = transition(from, "close-details", ui.detailsCloseButton, summaryState, nil,
            function() return checkSummary(slot, false) end)
    end
    if canCompare then
        local compareState = key .. "/compare"
        from = transition(from, "compare", summary.statCompare, compareState, compareState .. "-pending",
            function(settled) return checkCompare(slot, settled) end)
        from = transition(from, "back", ui.comparisonBackButton, summaryState, nil,
            function() return checkSummary(slot, false) end)
    end
    if key == "Finger1" or key == "Ranged" then
        assert(filter)
        local list = key .. "/list"
        from = transition(from, "find", summary.findButton, list, list .. "-pending", function(settled)
            assert(ui:GetSelection().tab == "By Slot" and ui:GetFilters("By Slot").slots[filter] == true
                and not ui:GetViewState("By Slot").availableNow, "Find upgrades chose a different slot")
            local model = ui.renderModel
            if model and model.columnMode == "phase" and model.complete and ui.contentScroll:IsVisible() then return list end
            assert(not settled, "Find upgrades did not publish the normal By Slot table")
            return list .. "-pending"
        end)
        from = transition(from, "gear", ui.tabButtons.Equipped, summaryState, summaryState .. "-pending", function(settled)
            assert(ui:GetSelection().tab == "Equipped")
            if gear:IsVisible() and summary:IsVisible() then return checkSummary(slot, false) end
            assert(not settled, "My Gear did not restore the selected physical slot")
            return summaryState .. "-pending"
        end)
    end
end
checkTiles()
print("My Gear physical slots", #slots, "actions", actions, "publications", publications)
