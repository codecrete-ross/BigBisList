-- Head Compare connects the By Slot and My Gear controls on a fixed worn outfit.
local archive, start, build = assert(arg[1]), assert(arg[2]), assert(arg[3])
local trackSort = arg[4] == "sort"
local walkSort = trackSort and arg[5] == "walk"
local expanded = walkSort and (arg[8] == "expanded" or arg[8] == "expanded-direct")
local H = dofile("tests/lua_ui_harness.lua")
local menu, outsideInput, menuButton
if walkSort then
    local _
    menu, _, outsideInput, menuButton = dofile("tests/lua_dropdown_client.lua")(arg[6], arg[7])
end
local worn = dofile("tests/fixtures/forever_ret59_gear.lua").equipment
local authoredHead, visibleHead = 12640, 226976

GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
GetInventoryItemID = function(_, slot) return worn[slot] and worn[slot].id end
GetInventoryItemLink = function(_, slot) return worn[slot] and worn[slot].link end
if expanded then
    local carriedLink = "item:" .. authoredHead
    local function carried(bag, slot) return bag == 0 and slot == 1 end
    C_Container = {
        GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end,
        GetContainerItemID = function(bag, slot) if carried(bag, slot) then return authoredHead end end,
        GetContainerItemLink = function(bag, slot) if carried(bag, slot) then return carriedLink end end,
        GetContainerItemInfo = function(bag, slot)
            if carried(bag, slot) then return {itemID = authoredHead, hyperlink = carriedLink, stackCount = 1} end
        end,
    }
end

local ui = H.loadForeverPackage(archive)
local addon = BigBiSList
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
ui:GetFilters("By Slot").slots = {Head = true}
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
SlashCmdList.BIGBISLIST("")
H.settle()

local pages = {L = "By Slot", G = "Equipped"}
local originLabels = {L = "BiS List", G = "My Gear"}
local scopes = {recommended = "R", owned = "O", all = "A"}
local scopeLabels = {R = "Guide picks", O = "Owned gear", A = "All candidates"}
local actions = {"list", "gear", "compare", "recommended", "owned", "all", "details", "back"}
local states = {"L", "G", "LR", "GR", "LO", "GO", "LA", "GA", "LRD", "GRD", "LAD", "GAD"}
local sortKeys = {guideOrder = "stat_rank", itemName = "item", change = "comparison"}
local headerKeys = {}
local sortCodes = {comparison = {asc = "1", desc = "2"}, stat_rank = {asc = "3", desc = "4"},
    item = {asc = "5", desc = "6"}}
local sortLabels = {"Sort: Change", "Sort: Change", "Sort: Guide order", "Sort: Guide order", "Sort: Item", "Sort: Item"}
if trackSort then
    actions = {"list", "gear", "compare", "recommended", "owned", "all", "guideOrder", "itemName", "change", "back"}
    if expanded then
        sortKeys.sourceName, sortKeys.ownedState = "source", "owned"
        sortCodes.source, sortCodes.owned = {asc = "7", desc = "8"}, {asc = "9", desc = "0"}
        sortLabels[7], sortLabels[8], sortLabels[9], sortLabels[10] = "Sort: Source", "Sort: Source", "Sort: Owned", "Sort: Owned"
        headerKeys = {guideHeading = "stat_rank", itemHeading = "item", changeHeading = "comparison",
                      sourceHeading = "source", ownedHeading = "owned"}
        for _, action in ipairs({"sourceName", "ownedState", "guideHeading", "itemHeading",
                                "changeHeading", "sourceHeading", "ownedHeading"}) do
            actions[#actions + 1] = action
        end
    end
    states = {"L", "G"}
    for _, page in ipairs({"L", "G"}) do
        for _, scope in ipairs({"R", "O", "A"}) do
            for order = 1, #sortLabels do states[#states + 1] = page .. scope .. (order % 10) end
        end
    end
end

local function destination(source, action)
    local page, scope, details = source:match("^(.)(.?)(.?)$")
    if action == "list" then return "L" end
    if action == "gear" then return "G" end
    if trackSort then
        if action == "compare" and scope == "" then return page .. "R1" end
        if scope == "" then return end
        if action == "back" then return page end
        if scopes[action] then return page .. scopes[action] .. details end
        local sort = sortCodes[sortKeys[action] or headerKeys[action]]
        if sort then return page .. scope .. (details == sort.asc and sort.desc or sort.asc) end
        return
    end
    if action == "back" and details == "D" then return page .. scope end
    if action == "back" and scope ~= "" then return page end
    if action == "compare" and scope == "" then return page .. "R" end
    if scopes[action] and scope ~= "" and details == "" then return page .. scopes[action] end
    if action == "details" and (scope == "R" or scope == "A") and details == "" then return page .. scope .. "D" end
end

local function available(frame) return frame and frame:IsVisible() and frame:IsEnabled() or false end

local function headControl()
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        if frame.compareSlot == "Head" and frame:IsVisible() then return walkSort and frame.compareButton or frame end
    end
end

local function candidate()
    for _, frame in ipairs(ui.comparisonActiveRows or {}) do
        if frame:IsVisible() and frame.comparisonData and frame.comparisonData.item_id == visibleHead then return frame end
    end
end

local function checkEntries(state)
    if state.poolJob then
        assert(#state.entries == 1 and state.entries[1].kind == "empty"
            and state.entries[1].title == "Comparing gear for this slot…",
            "A pending Compare showed a result from a different scope")
        return
    end
    local authored, rows, previousName = false, 0, nil
    local pastAuthored, previousGuideOrder
    for _, entry in ipairs(state.entries) do
        if entry.kind == "row" then
            local row = entry.data
            assert(row.slot == "Head" and not row.is_reference, "Compare showed an out-of-slot or duplicate reference row")
            if trackSort and state.sort == "item" then
                local name = assert(row.name):lower()
                assert(not previousName or state.sortDirection == "asc" and previousName <= name
                    or state.sortDirection == "desc" and previousName >= name, "Compare published items out of name order")
                previousName = name
            elseif trackSort and state.sort == "stat_rank" then
                if row.published_pick then
                    local order = row.published_pick.order
                    assert(not pastAuthored and (not previousGuideOrder or state.sortDirection == "asc"
                        and previousGuideOrder <= order or state.sortDirection == "desc" and previousGuideOrder >= order),
                        "Compare published authored guidance out of order")
                    previousGuideOrder = order
                else
                    pastAuthored = true
                end
            end
            if row.item_id == authoredHead then authored = true end
            rows = rows + 1
        elseif trackSort and state.sort == "item" then
            assert(entry.kind ~= "section", "Name order kept a rank section in Compare")
        end
    end
    if state.ownership == "owned" then
        if expanded then
            assert(authored and rows == 1, "The ownership scope did not contain exactly the carried helm")
        else
            assert(rows == 0 and state.entries[1].title == "No comparable gear on hand.",
                "The empty owned scope showed an unowned item or a pending outcome")
        end
    else
        assert(authored, "The authored Head pick was missing from its compare scope")
    end
end

local publications = 0
local rebuild = ui.RebuildComparisonEntries
function ui:RebuildComparisonEntries()
    rebuild(self)
    if self.slotComparison then
        checkEntries(self.slotComparison)
        publications = publications + 1
    end
end

local function observe()
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    local page = assert(({["By Slot"] = "L", Equipped = "G"})[ui:GetSelection().tab])
    local state = ui.slotComparison
    if not state then
        assert(not available(ui.comparisonBackButton))
        if page == "L" then assert(available(headControl()) and ui.stickyHeaderMode == "phase")
        else assert(ui.gearFrame:IsVisible()) end
        return page
    end
    assert(state.origin.label == originLabels[page] and state.slot == "Head" and state.reference.item_id == worn[1].id)
    assert(state.purposeLabel == "Damage" and not state.poolJob)
    local scope = assert(scopes[state.ownership])
    checkEntries(state)
    if state.detailsOpen then
        assert(available(ui.detailsBackButton) and ui.detailsBackButton.label:GetText() == "Back to comparison"
            and not available(ui.comparisonBackButton) and ui.selectedItemId == visibleHead)
        return page .. scope .. "D"
    end
    assert(available(ui.comparisonBackButton) and ui.comparisonOwnership.dropdownText == scopeLabels[scope])
    if trackSort then
        local order = assert(sortCodes[state.sort] and sortCodes[state.sort][state.sortDirection],
            "Compare exposed an unmodeled sort " .. tostring(state.sort))
        assert(available(ui.comparisonSort) and ui.comparisonSort.dropdownText == sortLabels[order == "0" and 10 or tonumber(order)],
            "Compare's sort label disagreed with the displayed order")
        return page .. scope .. order
    end
    return page .. scope
end

local sortHeadings = {comparison = {1, "Change"}, stat_rank = {3, "Guide rank"}, item = {5, "Item"}}
if expanded then sortHeadings.source, sortHeadings.owned = {7, "Source"}, {9, "Owned"} end
local ownershipOrder = {equipped = 1, bag = 2, bags = 2, bank = 3}
local ownershipText = {equipped = "Equipped", bag = "Bags", bank = "Bank"}
local function sourceLabel(data)
    local display = data.acquisition_display or {}
    return display.location_label or display.source_summary or display.source_label
end

local function visibleSortValue(data, order)
    if order < 9 then return string.lower(sourceLabel(data) or "") end
    return ownershipOrder[data.owned_state] or 4
end

-- Input rows describe the available copies before the presentation sort.
-- Check the first visible row against the whole set, including offscreen items.
local function leadingSortValue(state, order)
    local first, ascending = nil, order % 2 == 1
    for _, row in ipairs(state.rows) do
        if not row.is_reference and (state.ownership ~= "owned" or row.item_id == authoredHead) then
            local value = visibleSortValue(row, order)
            if first == nil or ascending and value < first or not ascending and value > first then first = value end
        end
    end
    return first
end

local function paint()
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    local state = ui.slotComparison
    if not state then return observe(), "workspace" end
    local page = assert(({["By Slot"] = "L", Equipped = "G"})[ui:GetSelection().tab])
    assert(available(ui.comparisonBackButton) and ui.comparisonFrame:IsVisible()
        and ui.comparisonTitle:IsVisible() and ui.comparisonTitle:GetText() == "Compare Head"
        and ui.comparisonBackButton.label:GetText() == "Back to " .. originLabels[page],
        "Head Compare lost its visible title or original workspace")
    assert(state.reference.item_id == worn[1].id and state.purposeLabel == "Damage"
        and ui.comparisonReference:IsVisible() and ui.comparisonPurpose.dropdownText == "Damage",
        "Head Compare lost the worn reference or Damage purpose")
    local scope
    for code, label in pairs(scopeLabels) do
        if ui.comparisonOwnership.dropdownText == label then scope = code end
    end
    assert(scope and ui.comparisonOwnership:IsVisible(), "Head Compare lost its ownership control")

    local order
    for key, button in pairs(ui.comparisonHeader.buttons) do
        if button:IsVisible() and button.sortIcon:IsVisible() then
            local heading = assert(sortHeadings[key], "Unmodeled Head Compare sort")
            assert(not order and button.text:IsVisible() and button.text:GetText() == heading[2],
                "Head Compare painted inconsistent sort headings")
            local coordinate = button.sortIcon.texCoord and button.sortIcon.texCoord[1]
            assert(coordinate == 4/8 or coordinate == 5/8, "Head Compare painted the wrong sort arrow")
            order = heading[1] + (coordinate == 5/8 and 1 or 0)
        end
    end
    assert(order and ui.comparisonSort:IsVisible() and ui.comparisonSort.dropdownText == sortLabels[order],
        "Head Compare sort dropdown disagreed with the visible arrow")
    local code = page .. scope .. (order % 10)
    local rows, previous, allKnown, hadUnorderedGuide = {}, nil, true, false
    local pending, empty = state.poolJob ~= nil, 0
    local expectEmpty = pending or scope == "O" and not expanded
    local leading = not expectEmpty and order >= 7 and leadingSortValue(state, order)
    for _, row in ipairs(ui.comparisonActiveRows or {}) do
        if row:IsVisible() then
            assert(row.comparisonGeneration == state.generation, "Head Compare displayed a stale row binding")
            if row.comparisonKind == "empty" then
                local message = pending and "Comparing gear for this slot…" or "No comparable gear on hand."
                assert(expectEmpty and row.sectionText:IsVisible()
                    and row.sectionText:GetText() == message, "Head Compare painted the wrong empty or pending result")
                empty = empty + 1
            else
                local data = row.comparisonData
                assert(not expectEmpty and row.comparisonKind == "row" and data.slot == "Head"
                    and (scope ~= "O" or data.item_id == authoredHead and data.owned_state == "bag")
                    and not data.is_reference and row.iconButton:IsVisible() and row.nameText:IsVisible()
                    and row.nameText:GetText() ~= "", "Head Compare painted an item from another scope")
                local value
                if order < 3 then
                    local swap = data.stat_swap
                    value = swap and swap.basis == state.swapBasis and not swap.conditional and swap.delta
                    if value ~= nil and value ~= false then value = -value else value = nil end
                    if value == nil then allKnown = false else assert(allKnown, "Change showed an unranked item before a scored item") end
                elseif order < 5 then
                    if data.published_pick then
                        assert(not hadUnorderedGuide, "Guide order put a non-authored item ahead of an authored item")
                        value = data.published_pick.order
                    else hadUnorderedGuide, previous = true, nil end
                elseif order < 7 then
                    value = string.lower(assert(data.name))
                else
                    value = visibleSortValue(data, order)
                    if order < 9 then
                        assert(row.sourceText:IsVisible() and row.sourceText.fullText == (sourceLabel(data) or "Source not recorded"),
                            "The Source sort painted the wrong acquisition column")
                    else
                        assert(row.ownedText:IsVisible() and row.ownedText.fullText == (ownershipText[data.owned_state] or "Not owned"),
                            "The Owned sort painted the wrong ownership column")
                    end
                    if #rows == 0 then
                        local label = order < 9 and "Source" or "Owned"
                        assert(leading == value, "The first visible Head row did not follow " .. label .. " order")
                    end
                end
                if value ~= nil then
                    assert(previous == nil or order % 2 == 1 and previous <= value or order % 2 == 0 and previous >= value,
                        "Head Compare visibly painted items in the wrong order")
                    previous = value
                end
                rows[#rows + 1] = data.item_id
            end
        end
    end
    assert(expectEmpty and empty == 1 and #rows == 0 or not expectEmpty and #rows > 0 and empty == 0,
        "Head Compare omitted its visible result")
    return pending and (code .. ":pending") or code, pending and "pending" or table.concat(rows, ",")
end

local function chooseOption(dropdown, value, source)
    if walkSort then
        outsideInput("LeftButton", false)
        dropdown.clickCover:Click("LeftButton")
        local button = assert(menuButton(dropdown, function(option) return option == value end),
            "Missing enabled native Head Compare menu option " .. value)
        assert(menu:IsVisible() and paint() == source, "Opening the native menu changed the comparison before selection")
        outsideInput("LeftButton", true)
        button:Click("LeftButton")
        assert(not menu:IsVisible(), "The selected Head Compare option did not dismiss its native menu")
        return
    end
    local add, choice = UIDropDownMenu_AddButton, nil
    UIDropDownMenu_AddButton = function(info)
        if info.value == value and not info.disabled then choice = info.func end
        return add(info)
    end
    dropdown.clickCover:Click()
    UIDropDownMenu_AddButton = add
    assert(choice, "Missing comparison menu option " .. value)()
end

local function watchPaint(source, action, expected, step, record)
    local tick, rendered, previous = H.tick, false, nil
    local compare = #expected == 3
    local function sample(phase, settled)
        local ok, actual, rows = pcall(paint)
        assert(ok, source .. "/" .. action .. " " .. phase .. ": " .. tostring(actual))
        local accepted = not settled and compare and (expected .. ":pending") or nil
        assert(actual == expected or accepted and actual == accepted,
            source .. "/" .. action .. " " .. phase .. " painted " .. actual .. " instead of " .. expected)
        local signature = actual .. "@" .. rows
        if record and (phase ~= "intervening" or previous ~= signature) then
            local wanted = accepted and ("one of " .. expected .. "|" .. accepted) or expected
            print(table.concat({"publication", source, action, phase, wanted, actual, step}, "\t"))
            print(table.concat({"head-compare-paint", source, action, phase, actual, rows, step}, "\t"))
        end
        previous = signature
    end
    H.now = H.now + 1/60
    H.tick = function()
        local activity = tick()
        sample(rendered and "intervening" or "first")
        rendered = true
        return activity
    end
    H.settle()
    H.tick = tick
    assert(rendered, "Head Compare did not observe a visible frame")
    sample("settled", true)
end

local function play(source, action, step, record)
    assert(observe() == source)
    local target = destination(source, action)
    local page, scope, details = source:match("^(.)(.?)(.?)$")
    if action == "list" or action == "gear" then
        local tab = ui.tabButtons[pages[action == "list" and "L" or "G"]]
        assert(available(tab))
        tab:Click()
    elseif action == "compare" then
        local control = page == "L" and headControl() or ui.gearFrame and ui.gearFrame.slots.Head
        assert(available(control) == (target ~= nil))
        if target then
            control:Click()
            if page == "G" then
                H.settle()
                if walkSort then assert(paint() == "G", "My Gear left before its Compare button was clicked") end
                local compare = ui.gearFrame.summary.statCompare
                assert(available(compare))
                compare:Click()
            end
        end
    elseif scopes[action] then
        assert(available(ui.comparisonOwnership) == (target ~= nil))
        if target then chooseOption(ui.comparisonOwnership, action, source) end
    elseif sortKeys[action] then
        assert(available(ui.comparisonSort) == (target ~= nil))
        if target then chooseOption(ui.comparisonSort, sortKeys[action], source) end
    elseif headerKeys[action] then
        local heading = ui.comparisonHeader and ui.comparisonHeader.buttons[headerKeys[action]]
        assert(available(heading) == (target ~= nil), "Incorrect Head Compare heading availability for " .. action)
        if target then heading.compareButton:Click("LeftButton") end
    elseif action == "details" then
        local row = candidate()
        assert(available(row) == (target ~= nil), "Wrong inspector availability from " .. source)
        if target then row:GetScript("OnMouseUp")(row, "LeftButton") end
    else
        local back = details == "D" and ui.detailsBackButton or ui.comparisonBackButton
        assert(available(back) == (target ~= nil))
        if target then back:Click() end
    end
    if walkSort then watchPaint(source, action, target or source, step, step ~= nil or record)
    else H.settle() end
    local actual = observe()
    assert(actual == (target or source), source .. "/" .. action .. " reached " .. actual .. " instead of " .. (target or source))
    return actual, target
end

local routesBySource = {}
local function paths(source)
    if routesBySource[source] then return routesBySource[source] end
    local queue, routes, step = {source}, {[source] = {}}, 1
    while queue[step] do
        local from = queue[step]
        step = step + 1
        for _, action in ipairs(actions) do
            local to = destination(from, action)
            if to and not routes[to] then
                local path = {unpack(routes[from])}
                path[#path + 1] = action
                routes[to], queue[#queue + 1] = path, to
            end
        end
    end
    routesBySource[source] = routes
    return routes
end

local current = observe()
local function follow(goal)
    local path = assert(paths(current)[goal], "No route to " .. goal)
    for _, action in ipairs(path) do current = play(current, action) end
    assert(current == goal)
    return table.concat(path, ",")
end
for _, action in ipairs(actions) do
    follow(start)
    local target
    current, target = play(start, action, nil, true)
    print(table.concat({"model", "direct", start, action, target or "unavailable", current}, "\t"))
end
if expanded and arg[8] == "expanded-direct" then
    print("Head Compare additional direct controls", start)
elseif walkSort then
    follow(start)
    dofile("tests/forever_transition_walk.lua")(start, states, paths, play)
else
    for _, goal in ipairs(states) do
        follow(start)
        local sequence = follow(goal)
        print(table.concat({"model", "pair", start, sequence, goal, current}, "\t"))
    end
end
print("Head Compare checked publications", publications)
