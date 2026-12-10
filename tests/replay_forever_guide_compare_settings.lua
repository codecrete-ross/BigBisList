-- Follow a level-59 Gear Guide row into its Head comparison and Settings.
local runtime, dropdown, mouse, build, origin = unpack(arg)
assert(runtime and dropdown and mouse and build and origin)
local H = dofile("tests/lua_ui_harness.lua")
local menu, choices, dismiss, menuChoice = dofile("tests/lua_dropdown_client.lua")(dropdown, mouse)
local worn = dofile("tests/fixtures/forever_ret59_gear.lua").equipment
local carried = 11746 -- Golem Skull Helm in the recorded level-59 inventory.
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 59 end
GetInventoryItemID = function(_, slot) return worn[slot] and worn[slot].id end
GetInventoryItemLink = function(_, slot) return worn[slot] and worn[slot].link end
local function carriedCopy(bag, slot) return bag == 2 and slot == 1 end
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 2 and 1 or 0 end,
    GetContainerItemID = function(bag, slot) return carriedCopy(bag, slot) and carried or nil end,
    GetContainerItemLink = function(bag, slot) return carriedCopy(bag, slot) and "item:" .. carried or nil end,
    GetContainerItemInfo = function(bag, slot)
        if carriedCopy(bag, slot) then return {itemID = carried, hyperlink = "item:" .. carried, stackCount = 1} end
    end,
}

local ui = H.loadForeverPackage(runtime)
local addon = BigBiSList
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("leveling")
addon:SetSelection("Paladin", "Retribution", "LEVELING", "Gear Guide")
addon:SetSelectedLevelingLevel(59, true)
ui:GetFilters("Gear Guide").slots = {Head = true}
ui:GetViewState("Gear Guide").groupBy = "slot"
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 1280, 740, false
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
SlashCmdList.BIGBISLIST("")
H.settle()

local actions = {"item-menu", "compare", "ownership-menu", "all", "owned", "outside", "settings", "return", "guide"}
local states = {"G", "GM", "GS", "A", "AM", "AS", "O", "OM", "OS"}
local expected = {
    G = {"GM", false, false, false, false, false, "GS", false, false},
    GM = {"GM", "A", false, false, false, "G", "GS", false, false},
    GS = {false, false, false, false, false, false, "GS", "G", false},
    A = {false, false, "AM", false, false, false, "AS", false, "G"},
    AM = {false, false, "A", "A", "O", "A", "AS", false, "G"},
    AS = {false, false, false, false, false, false, "AS", "A", false},
    O = {false, false, "OM", false, false, false, "OS", false, "G"},
    OM = {false, false, "O", "A", "O", "O", "OS", false, "G"},
    OS = {false, false, false, false, false, false, "OS", "O", false},
}
local actionIndex = {}
for i, action in ipairs(actions) do actionIndex[action] = i end
local function destination(state, action) return expected[state][actionIndex[action]] or nil end
local function available(widget) return widget and widget:IsVisible() and widget:IsEnabled() or false end
local function visibleGuideRows()
    local visible, first = {}, nil
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        local row = frame.boundData
        if frame:IsVisible() and ui:IsCurrentRenderFrame(frame) and row and row.item_id then
            assert(frame.boundMode == "leveling" and row.slot == "Head")
            visible[#visible + 1] = ui:GetRowKey(row, frame.boundMode)
            first = first or frame
        end
    end
    return table.concat(visible, ","), first
end
local initialRows, guideRow = visibleGuideRows()
assert(guideRow and guideRow.boundData.item_id == 22091, "Missing independently identified Gear Guide source row")
local initialScroll = ui.contentScroll:GetVerticalScroll()

local function signature()
    local comparison = ui.slotComparison
    local page = comparison and ({all = "A", owned = "O"})[comparison.ownership] or "G"
    if available(ui.settingsBackButton) then
        assert(not menu:IsVisible() and not available(ui.comparisonBackButton), "Settings retained an actionable background surface")
        assert(ui.settingsBackButton.label:GetText() == (page == "G" and "Back to BiS List" or "Back to comparison"),
            "Settings lost its visible return label")
        return page .. "S"
    end
    if available(ui.comparisonBackButton) then
        assert(page ~= "G" and ui.comparisonFrame:IsVisible() and ui.comparisonHeader:IsVisible(), "Comparison lost its visible frame")
        assert(not ui.contentRegion:IsVisible() and ui.comparisonBackButton.label:GetText() == "Back to BiS List",
            "Comparison lost its Gear Guide origin")
        if menu:IsVisible() then assert(menu.dropdown == ui.comparisonOwnership, "Wrong dropdown over Comparison") end
    else
        assert(page == "G" and ui.contentRegion:IsVisible() and ui.tabButtons["Gear Guide"].selected,
            "The retained Gear Guide is unavailable")
        if menu:IsVisible() then assert(available(choices["Compare slot"]), "The item menu lost Compare slot") end
    end
    return page .. (menu:IsVisible() and "M" or "")
end

local function checkDraw(wanted, settled)
    local drawn = signature()
    assert(wanted == drawn, "Visible Gear Guide comparison state wanted " .. wanted .. " and drew " .. drawn)
    local selection = addon:GetCharacterDB().selection
    assert(selection.mode == "leveling" and selection.spec == "Retribution" and selection.tab == "Gear Guide"
        and addon:GetSelectedLevelingLevel() == 59 and ui:GetViewState("Gear Guide").groupBy == "slot"
        and ui:GetFilters("Gear Guide").slots.Head, "A comparison action changed the saved Guide inputs")
    if drawn == "G" or drawn == "GM" then
        assert(visibleGuideRows() == initialRows and ui.contentScroll:GetVerticalScroll() == initialScroll,
            "The first Gear Guide frame did not retain its exact visible rows and scroll")
    elseif drawn:sub(-1) ~= "S" then
        local state = ui.slotComparison
        local scope = drawn:sub(1, 1)
        assert(state.statRank and state.level == 59 and state.slot == "Head" and state.reference.slotKey == "Head",
            "The comparison used another level or equipment slot")
        local label = scope == "A" and "All candidates" or "Owned gear"
        assert(ui.comparisonScope:IsVisible() and ui.comparisonScope:GetText():find(label, 1, true),
            "The comparison caption showed the obsolete ownership scope")
        if state.poolJob then
            assert(not settled, "The comparison request failed to settle")
            local message
            for _, row in ipairs(ui.comparisonActiveRows) do
                assert(not row:IsVisible() or not row.comparisonData, "Pending comparison displayed a stale candidate")
                if row:IsVisible() and row.sectionText:IsVisible() then message = row.sectionText:GetText() end
            end
            assert(message == "Comparing gear for this slot…", "The first comparison draw lost its pending status")
        else
            local pinned = ui.comparisonPinnedRows[1]
            assert(pinned:IsVisible() and pinned.comparisonData.item_id == 22223, "Wrong equipped reference displayed")
            local rows, sawCarried = 0, false
            for _, row in ipairs(ui.comparisonActiveRows) do
                local data = row:IsVisible() and row.comparisonData
                if data and data.item_id then
                    rows = rows + 1
                    assert(row.nameText:IsVisible() and row.nameText:GetText() ~= "", "A comparison row lost its visible item name")
                    assert(scope == "A" or data.item_id == carried or data.item_id == 22223,
                        "Owned scope drew an unowned candidate")
                    if data.item_id == carried then sawCarried = true end
                end
            end
            assert(rows > 0 and (scope == "A" or sawCarried), "The comparison lost its owned example or all candidate rows")
        end
    end
    return drawn
end

local function blizzardButton(action)
    if action == "compare" then return available(choices["Compare slot"]) and choices["Compare slot"] end
    if action == "ownership-menu" then return ui.comparisonOwnership and ui.comparisonOwnership.clickCover end
    if action == "guide" then return ui.comparisonBackButton end
    if action == "return" then return ui.settingsBackButton end
    return menuChoice(ui.comparisonOwnership, function(value) return value == action end)
end

local function play(before, action, step, recording)
    checkDraw(before, true)
    local target = destination(before, action)
    if action == "settings" then
        assert(target and SlashCmdList.BIGBISLIST)
        SlashCmdList.BIGBISLIST("settings")
    elseif action == "outside" then
        assert(menu:IsVisible() == (target ~= nil))
        if target then dismiss() end
    elseif action == "item-menu" then
        local _, row = visibleGuideRows()
        assert((row ~= nil) == (target ~= nil), "Wrong Gear Guide row control availability")
        if row then
            if menu:IsVisible() then dismiss("RightButton") end
            row:GetScript("OnMouseUp")(row, "RightButton")
        end
    else
        local control = blizzardButton(action)
        assert(available(control) == (target ~= nil), before .. "/" .. action .. " had the wrong control availability")
        if target then
            if action == "guide" and menu:IsVisible() then dismiss() end
            control:Click("LeftButton")
        end
    end
    local wanted = target or before
    local function publication(stage, observed)
        if recording then
            local values = {"publication", before, action, stage, wanted, observed}
            if step then values[#values + 1] = step end
            print(table.concat(values, "\t"))
        end
    end
    local tick, frame = H.tick, 0
    H.tick = function()
        local work = tick()
        frame = frame + 1
        local observed = checkDraw(wanted, false)
        publication(frame == 1 and "first" or "intervening", observed)
        assert(#H.errors == 0, table.concat(H.errors, "\n"))
        return work
    end
    H.now = H.now + 1 / 60
    H.settle()
    H.tick = tick
    assert(frame >= 1, "An action was credited before a visible frame")
    local observed = checkDraw(wanted, true)
    publication("settled", observed)
    return observed, target
end

local function paths(start)
    local route, queue = {[start] = {}}, {start}
    local i = 1
    while queue[i] do
        local state = queue[i]
        for _, action in ipairs(actions) do
            local target = destination(state, action)
            if target and not route[target] then
                route[target] = {unpack(route[state])}
                table.insert(route[target], action)
                queue[#queue + 1] = target
            end
        end
        i = i + 1
    end
    return route
end

local function go(target)
    local from = signature()
    for _, action in ipairs(assert(paths(from)[target])) do from = play(from, action) end
end
for execution, action in ipairs(actions) do
    go(origin)
    print(table.concat({"direct-start", origin, action, execution}, "\t"))
    local seen, wanted = play(origin, action, nil, true)
    print(table.concat({"model", "direct", origin, action, wanted or "unavailable", seen}, "\t"))
end
go(origin)
dofile("tests/forever_transition_walk.lua")(origin, states, paths, function(from, action, step)
    return play(from, action, step, true)
end)
