-- Exercise the actual Wishlist item and Ring Compare controls on the packaged addon.
io.stdout:setvbuf("line")
local runtime, origin, build, pin, dropdown, mouse, model, mode = unpack(arg)
assert(runtime and origin and pin and dropdown and mouse and model)
local H = dofile("tests/lua_ui_harness.lua")
local menu, _, dismiss, choice = dofile("tests/lua_dropdown_client.lua")(dropdown, mouse)
local gear = dofile("tests/fixtures/forever_ret59_gear.lua").equipment
local band, bandLink, bandName = 22334, "item:22334", "Band of Mending"
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
GetInventoryItemID = function(_, slot) return gear[slot] and gear[slot].id end
GetInventoryItemLink = function(_, slot) return gear[slot] and gear[slot].link end
local function bagCopy(bag, slot) return bag == 0 and slot == 1 end
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end,
    GetContainerItemID = function(bag, slot) if bagCopy(bag, slot) then return band end end,
    GetContainerItemLink = function(bag, slot) if bagCopy(bag, slot) then return bandLink end end,
    GetContainerItemInfo = function(bag, slot)
        if bagCopy(bag, slot) then return {itemID = band, hyperlink = bandLink, stackCount = 1} end
    end,
}
H.itemNames[band] = bandName
local ui = H.loadForeverPackage(runtime)
local addon = BigBiSList
H.usePaladinReferenceTalents("Protection")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Protection", "PR", "By Slot")
local filters = ui:GetFilters("By Slot")
filters.slots, filters.search, filters.searchText = {Ring = true}, tostring(band), tostring(band)
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 1280, 740, false
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
local chat = dofile("tests/forever_native_chat.lua")(pin)
chat("/bbl")
H.settle()

local paths, states, actions = {}, {}, {}
for line in io.lines(model) do
    local source, action, destination = line:match("^([^\t]+)\t([^\t]+)\t([^\t]+)$")
    assert(source, line)
    if not paths[source] then
        paths[source] = {}
        actions[source] = {}
        states[#states + 1] = source
    end
    actions[source][#actions[source] + 1] = action
    paths[source][action] = destination ~= "-" and destination or nil
end

local functions = {refMenu = "V", purposeMenu = "P", scopeMenu = "F"}
local fields = {V = "comparisonReference", P = "comparisonPurpose", F = "comparisonOwnership"}
local references = {A = {"Finger0", 12548}, B = {"Finger1", 22255}}
local purposeCodes = {survival = "S", threat = "T"}
local purposeLabels = {S = "Survivability", T = "Threat"}
local scopeCodes = {recommended = "R", owned = "O", all = "A"}
local scopeLabels = {R = "Guide picks", O = "Owned gear", A = "All candidates"}
local settingsLabels = {B = "Back to BiS List", W = "Back to Wishlist", D = "Back to Details", X = "Back to comparison"}
local options = {first = "V", second = "V", survival = "P", threat = "P", recommended = "F", owned = "F", all = "F"}
local function enabled(control) return control and control:IsVisible() and control:IsEnabled() or false end
local function row()
    for _, widget in ipairs(ui.activeRenderFrames or {}) do
        local data = widget.boundData
        if enabled(widget) and ui:IsCurrentRenderFrame(widget) and data and data.item_id == band then return widget end
    end
end
local function click(button) assert(enabled(button), "The player button is unavailable"); button:Click("LeftButton") end
click(assert(row(), "Band of Mending must be visible on By Slot").actionButton)
H.settle()

local function verifyRows(comparison, scope, reference)
    local baseline = ui.comparisonReference.dropdownText
    assert(comparison.reference.item_id == references[reference][2]
        and baseline:find("Magni's Will", 1, true) and baseline:find("Magma Forged Band", 1, true),
        ("The compact Ring Compare controls displayed the wrong worn pair: %s, item %s, pending %s"):format(
            baseline, tostring(comparison.reference.item_id), tostring(comparison.poolJob ~= nil)))
    if comparison.poolJob then
        local pending
        for _, widget in ipairs(ui.comparisonActiveRows) do
            if widget:IsVisible() then
                assert(not widget.comparisonData, "Pending Ring Compare drew stale rows")
                if widget.sectionText:IsVisible() then pending = widget.sectionText:GetText() end
            end
        end
        assert(pending == "Comparing gear for this slot…", "The Ring Compare work lost its pending statement")
        return false
    end
    local bandPresent, entryCount, drawnCount, unique = false, 0, 0, {}
    local peerID = references[reference == "A" and "B" or "A"][2]
    for _, entry in ipairs(comparison.entries) do
        if entry.kind == "row" then
            local candidate = entry.data
            assert(candidate.slot == "Ring" and not candidate.is_reference, "Ring Compare lost its slot restriction")
            entryCount = entryCount + 1
            if scope == "O" then
                assert(not unique[candidate.item_id] and (candidate.item_id == band or candidate.item_id == peerID),
                    "The owned scope admitted an unrelated or duplicated copy")
                if candidate.item_id == peerID then
                    assert(not candidate.baselineEligible and not candidate.stat_swap,
                        "The other worn ring was scored as a free copy")
                end
                unique[candidate.item_id] = true
            end
            bandPresent = bandPresent or candidate.item_id == band
        end
    end
    for _, widget in ipairs(ui.comparisonActiveRows) do
        local data = widget:IsVisible() and widget.comparisonData
        if data then
            drawnCount = drawnCount + 1
            assert(data.slot == "Ring" and widget.nameText:IsVisible() and widget.nameText:GetText() ~= "",
                "A visible candidate lost its Ring identity or item name")
            if scope == "O" then assert(unique[data.item_id], "A differently scoped row survived") end
        end
    end
    assert(entryCount > 0 and drawnCount > 0 and (scope == "R" or bandPresent), "The correct scope did not publish candidates")
    return true
end

local function read()
    local selection, state = addon:GetCharacterDB().selection, ui.slotComparison
    local wished = addon:GetCharacterDB().wishlist
    assert(selection.phase == "PR" and selection.spec == "Protection" and ui:GetFilters("By Slot").slots.Ring,
        "Navigation changed the saved phase, slot, or specialization")
    local key = tostring(band)
    assert(next(wished) == key and wished[key] and next(wished, key) == nil, "The Wishlist lost its saved ring")
    local purposes = ui:GetViewState("By Slot").purposes or {}
    local purpose = purposeCodes[purposes["Paladin/Protection"] or "survival"]
    assert(purpose and #H.errors == 0, table.concat(H.errors, "\n"))
    local settings = enabled(ui.settingsBackButton)
    if state then
        assert(selection.tab == "Wishlist" and state.compact and state.slot == "Ring" and state.origin.inspectorVisible
            and state.origin.label == "Details" and state.focusKey == tostring(band),
            "Ring Compare lost its selected Wishlist detail or exact Band identity")
        local reference = state.reference.slotKey == references.A[1] and "A" or state.reference.slotKey == references.B[1] and "B"
        local scope = scopeCodes[state.ownership]
        assert(reference and scope and state.purposeLabel == purposeLabels[purpose] and purposeCodes[state.purpose] == purpose
            and state.filters.purpose == state.purpose,
            "Ring Compare showed a different reference, scope or purpose")
        local code = "X" .. purpose .. reference .. scope
        if settings then
            assert(not enabled(ui.comparisonBackButton) and not ui.details:IsVisible() and not menu:IsVisible()
                and ui.settingsBackButton.label:GetText() == settingsLabels.X,
                "Settings did not hide Ring Compare or retain its return")
            return code .. "s"
        end
        assert(ui.comparisonFrame:IsVisible() and ui.comparisonHeader:IsVisible() and not ui.details:IsVisible()
            and ui.comparisonBackButton.label:GetText() == "Back to Details"
            and ui.comparisonPurpose.dropdownText == purposeLabels[purpose]
            and ui.comparisonOwnership.dropdownText == scopeLabels[scope],
            "The visible Ring Compare header or button used the wrong inputs")
        if menu:IsVisible() then
            local decoration
            for id, field in pairs(fields) do
                if menu.dropdown == ui[field] then decoration = id; break end
            end
            if decoration == "V" then
                for key, copy in pairs(references) do
                    local button = assert(choice(ui.comparisonReference, function(value)
                        return type(value) == "table" and value.dataSlots and value.slotKey == copy[1]
                    end))
                    assert(button.check:IsVisible() == (key == reference), "The native menu checked the wrong worn ring")
                end
            end
            code = code .. assert(decoration, "The wrong native menu stayed open")
        end
        return code .. (verifyRows(state, scope, reference) and "" or "-pending")
    end
    assert(not menu:IsVisible() and not enabled(ui.comparisonBackButton), "A retired comparison left visible widgets")
    local page = selection.tab == "By Slot" and "B" or selection.tab == "Wishlist" and "W"
    local inspector = addon:IsInspectorVisible()
    assert(page and (selection.tab ~= "By Slot" or not inspector), "The closed-inspector routes changed their origin")
    if page == "W" and inspector then page = "D" end
    local code = page .. purpose
    if settings then
        assert(not ui.details:IsVisible() and not ui.contentRegion:IsVisible() and ui.settingsPanel:IsVisible()
            and ui.settingsBackButton.label:GetText() == settingsLabels[page], "Settings lost its list or Details return")
        return code .. "s"
    end
    local shown = row()
    if not shown then
        local ids, columns = {}, {}
        for _, widget in ipairs(ui.activeRenderFrames or {}) do
            if widget:IsVisible() and widget.boundData then ids[#ids + 1] = widget.boundData.item_id or "?" end
        end
        for _, widget in ipairs(ui.stickyColumnHeader.columnButtons) do
            if widget:IsVisible() then columns[#columns + 1] = widget.label:GetText() end
        end
        print(table.concat({"missing-band", code, tostring(ui.stickyHeaderMode), tostring(ui.resultCountText:GetText()),
            table.concat(ids, ","), tostring(H.now), tostring(ui.tabButtons["By Slot"].selected),
            tostring(ui.tabButtons.Wishlist.selected), tostring(ui.searchBox:GetText()), tostring(ui.contentRegion:IsVisible()),
            tostring(ui.contentHeaderHost:IsVisible()), table.concat(columns, "|")}, "\t"))
        local bySlot = page == "B" and ui.tabButtons["By Slot"].selected and not ui.tabButtons.Wishlist.selected
            and ui.stickyHeaderMode == "phase" and ui.searchBox:GetText() == tostring(band)
            and table.concat(columns, "|") == "Item|Wowhead|For you|Where to go|Owned|"
        local wishlist = page == "W" and ui.tabButtons.Wishlist.selected and not ui.tabButtons["By Slot"].selected
            and ui.stickyHeaderMode == "wishlist" and ui.searchBox:GetText() == ""
            and table.concat(columns, "|") == "Item|Recommendation|Where to go|Owned|"
        if (bySlot or wishlist) and #ids == 0 and ui.contentHeaderHost:IsVisible()
            and ui.resultCountText:GetText() == "Finishing display" then
            return code .. "-pending"
        end
        return code .. "-stale"
    end
    assert(shown.nameText:GetText() == bandName and shown.actionButton.selected
        and shown.boundMode == (page == "B" and "phase" or "wishlist"),
        "The visible Band row lost its name or saved star")
    assert(ui.stickyHeaderMode == (page == "B" and "phase" or "wishlist"), "The table lost its original columns")
    assert(ui.details:IsVisible() == (page == "D"))
    if page == "D" then
        assert(enabled(ui.detailsCompareButton) and ui.detailsCompareButton.boundData.item_id == band
            and ui.selectedItemId == band, "The Wishlist Detail did not retain the selected Band and Compare action")
    end
    return code
end

local observedAllPending
local function play(source, action, step, direct)
    assert(read() == source, "Wrong initial display: " .. read() .. ", wanted " .. source)
    local destination = paths[source][action]
    local current = destination or source
    local button
    if action == "list" or action == "wishlist" then
        button = ui.tabButtons[action == "list" and "By Slot" or "Wishlist"]
    elseif action == "wishDetails" then
        local item = row()
        button = source:sub(1, 1) ~= "B" and item and item.iconButton
    elseif action == "close" then button = ui.detailsCloseButton
    elseif action == "compare" then button = ui.detailsCompareButton
    elseif action == "back" then button = enabled(ui.settingsBackButton) and ui.settingsBackButton or ui.comparisonBackButton
    elseif functions[action] then
        local field = ui[fields[functions[action]]]
        button = field and field.clickCover
    elseif options[action] then
        button = choice(ui[fields[options[action]]], function(value)
            if action == "first" or action == "second" then
                return type(value) == "table" and value.dataSlots and value.slotKey == references[action == "first" and "A" or "B"][1]
            end
            return action == value
        end)
    end
    if action == "settings" then
        assert(destination, "The native Settings binding is unavailable")
        chat("/bbl settings")
    elseif action == "dismiss" then
        assert(menu:IsVisible() == (destination ~= nil))
        if destination then dismiss() end
    else
        assert(enabled(button) == (destination ~= nil), source .. "/" .. action .. " control availability")
        if destination then
            if (action == "back" or action == "wishlist" or action == "list") and menu:IsVisible() then dismiss() end
            click(button)
        end
    end
    local function emit(phase, actual)
        if direct or step then
            local series = {"publication", source, action, phase, actual, actual}
            series[7] = step
            print(table.concat(series, "\t"))
        end
    end
    local tick, first = H.tick
    H.tick = function()
        local active = tick()
        local discovered = read()
        if action == "all" and discovered:sub(-8) == "-pending" then observedAllPending = true end
        assert(discovered == current or discovered == current .. "-pending",
            source .. "/" .. action .. " frame displayed " .. discovered .. " instead of " .. current)
        emit(first and "intervening" or "first", discovered)
        first = true
        return active
    end
    H.now = H.now + 1 / 60
    H.settle()
    H.tick = tick
    assert(first and read() == current, source .. "/" .. action .. " did not settle on " .. current)
    emit("settled", current)
    return current, destination
end

local routes = {}
local function pathsFrom(source)
    if routes[source] then return routes[source] end
    local queue, prefixes, index = {source}, {[source] = {}}, 1
    while queue[index] do
        local from = queue[index]
        index = index + 1
        for _, action in ipairs(actions[from]) do
            local target = paths[from][action]
            if target and not prefixes[target] then
                local via = {unpack(prefixes[from])}
                via[#via + 1] = action
                prefixes[target], queue[#queue + 1] = via, target
            end
        end
    end
    routes[source] = prefixes
    return prefixes
end

local current = read()
local function reach(destination)
    for _, action in ipairs(assert(pathsFrom(current)[destination], destination)) do current = play(current, action) end
    assert(current == destination)
end
local ringReturn = {"wishlist", "wishDetails", "compare", "refMenu", "second", "purposeMenu", "threat",
    "scopeMenu", "owned", "settings", "back", "back", "close"}
if mode == "pool" then
    for _, action in ipairs(ringReturn) do current = play(current, action) end
    for index, action in ipairs({"wishDetails", "compare", "scopeMenu", "owned", "scopeMenu", "all"}) do
        local source = current
        print(table.concat({"direct-start", source, action, index}, "\t"))
        current = play(source, action, nil, true)
        print(table.concat({"model", "direct", source, action, current, current}, "\t"))
    end
    assert(current == "XTAA" and observedAllPending, "The scope control needs a first pending All candidates draw")
    print("Pinned Wishlist Ring control passed", mode)
    return
end
if mode == "rapid" then
    for _, action in ipairs(ringReturn) do current = play(current, action) end
    assert(current == "WT")
    click(ui.tabButtons["By Slot"])
    H.now = H.now + 1 / 60
    H.tick()
    local outgoing = read()
    assert(outgoing == "BT-pending", "The cancellation control requires an unfinished new table")
    print("rapid-outgoing", outgoing)
    click(ui.tabButtons.Wishlist)
    local tick = H.tick
    H.tick = function()
        local active = tick()
        local present = read()
        assert(present == "WT" or present == "WT-pending", "The cancelled By Slot request displayed " .. present)
        print("rapid-return-frame", H.now, present)
        return active
    end
    H.now = H.now + 1 / 60
    H.settle()
    H.tick = tick
    assert(read() == "WT", "The unchanged Wishlist did not return after its target was cancelled")
    print("Pinned Wishlist Ring control passed", "rapid")
    return
end
if mode == "ring" or mode == "warm" then
    local pilot = mode == "ring" and {unpack(ringReturn)}
        or {"wishlist", "wishDetails", "compare", "back", "close", "list", "wishlist", "list"}
    if mode == "ring" then pilot[#pilot + 1] = "list" end
    for index, action in ipairs(pilot) do
        local source = current
        print(table.concat({"direct-start", source, action, index}, "\t"))
        current = play(source, action, nil, true)
        print(table.concat({"model", "direct", source, action, current, current}, "\t"))
    end
    assert(current == (mode == "ring" and "BT" or "BS"))
    print("Pinned Wishlist Ring control passed", mode)
    return
end
for index, action in ipairs(actions[origin]) do
    reach(origin)
    print(table.concat({"direct-start", origin, action, index}, "\t"))
    local to
    current, to = play(origin, action, nil, true)
    print(table.concat({"model", "direct", origin, action, to or "unavailable", current}, "\t"))
end
reach(origin)
dofile("tests/forever_transition_walk.lua")(origin, states, pathsFrom, play)
