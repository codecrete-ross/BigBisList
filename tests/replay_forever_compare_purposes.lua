-- Ring Compare keeps purpose, owned scope and the chosen physical reference as inputs.
local runtime, start, build = assert(arg[1]), assert(arg[2]), assert(arg[3])
local H = dofile("tests/lua_ui_harness.lua")
local worn = dofile("tests/fixtures/forever_ret59_gear.lua").equipment
local bandID, bandLink = 22334, "item:22334"
local function band(bag, slot) return bag == 0 and slot == 1 end
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
GetInventoryItemID = function(_, slot) return worn[slot] and worn[slot].id end
GetInventoryItemLink = function(_, slot) return worn[slot] and worn[slot].link end
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end,
    GetContainerItemID = function(bag, slot) if band(bag, slot) then return bandID end end,
    GetContainerItemLink = function(bag, slot) if band(bag, slot) then return bandLink end end,
    GetContainerItemInfo = function(bag, slot)
        if band(bag, slot) then return {itemID = bandID, hyperlink = bandLink, stackCount = 1} end
    end,
}

local ui = H.loadForeverPackage(runtime)
local addon = BigBiSList
H.usePaladinReferenceTalents("Protection")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Protection", "PR", "By Slot")
ui:GetFilters("By Slot").slots = {Ring = true}
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
SlashCmdList.BIGBISLIST("")
H.settle()

local tabs = {L = "By Slot", G = "Equipped"}
local originLabels = {L = "BiS List", G = "My Gear"}
local purposeIDs = {S = "survival", T = "threat"}
local purposeLabels = {S = "Survivability", T = "Threat"}
local references = {A = "Finger0", B = "Finger1"}
local referenceIDs = {A = 12548, B = 22255}
local scopes = {R = "recommended", O = "owned"}
local scopeLabels = {R = "Recommended", O = "Owned gear"}
local actions = {"list", "gear", "compare", "first", "second", "survival", "threat", "recommended", "owned", "back"}
local states = {}
for page in ("LG"):gmatch(".") do
    for purpose in ("ST"):gmatch(".") do
        states[#states + 1] = page .. purpose
        for reference in ("AB"):gmatch(".") do
            for scope in ("RO"):gmatch(".") do states[#states + 1] = page .. purpose .. reference .. scope end
        end
    end
end
local function expected(source, action)
    local page, purpose, reference, scope = source:match("^(.)(.)(.?)(.?)$")
    if action == "list" then return "L" .. purpose end
    if action == "gear" then return "G" .. purpose end
    if reference == "" then
        if action == "compare" then return page .. purpose .. (page == "L" and "A" or "B") .. "R" end
        return
    end
    if action == "first" then return page .. purpose .. "A" .. scope end
    if action == "second" then return page .. purpose .. "B" .. scope end
    if action == "survival" then return page .. "S" .. reference .. scope end
    if action == "threat" then return page .. "T" .. reference .. scope end
    if action == "recommended" then return page .. purpose .. reference .. "R" end
    if action == "owned" then return page .. purpose .. reference .. "O" end
    if action == "back" then return page .. purpose end
end
local function available(frame) return frame and frame:IsVisible() and frame:IsEnabled() or false end
local function ringControl()
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        if frame:IsVisible() and frame.compareSlot == "Ring" then return frame.compareButton end
    end
end
local function selectOption(dropdown, matches)
    local add, selected = UIDropDownMenu_AddButton
    UIDropDownMenu_AddButton = function(option)
        if not option.disabled and matches(option.value) then
            assert(not selected, "The reference or purpose menu duplicated a valid option")
            selected = option.func
        end
        return add(option)
    end
    dropdown.clickCover:Click()
    UIDropDownMenu_AddButton = add
    assert(selected, "Missing enabled Ring Compare choice")()
end
local function actualCode()
    local selection, active = ui:GetSelection(), ui.slotComparison
    local page = selection.tab == tabs.L and "L" or selection.tab == tabs.G and "G"
    assert(page and selection.spec == "Protection")
    local preferences = ui:GetViewState(tabs.L).purposes or {}
    local saved = preferences["Paladin/Protection"]
    assert(not saved or saved == "survival" or saved == "threat")
    local purpose = saved == "threat" and "T" or "S"
    if not active then return page .. purpose end
    local reference = active.reference and active.reference.slotKey
    local code = reference == references.A and "A" or reference == references.B and "B"
    local scope = active.ownership == "owned" and "O" or active.ownership == "recommended" and "R"
    assert(active.origin.label == originLabels[page] and active.slot == "Ring" and code and scope
        and active.purpose == purposeIDs[purpose] and active.filters.purpose == purposeIDs[purpose]
        and active.purposeLabel == purposeLabels[purpose], "Ring Compare lost the selected inputs")
    return page .. purpose .. code .. scope
end
local function checkEntries(state, code)
    if state.poolJob then
        assert(#state.entries == 1 and state.entries[1].kind == "empty"
            and state.entries[1].title == "Comparing gear for this slot…", "Pending Ring Compare published a stale candidate")
        return
    end
    assert(state.reference.item_id == referenceIDs[code:sub(3, 3)], "Compare changed the selected worn ring")
    local rows, band, shown = 0, false, {}
    local peerID = referenceIDs[code:sub(3, 3) == "A" and "B" or "A"]
    for _, entry in ipairs(state.entries) do
        if entry.kind == "row" then
            local row = entry.data
            assert(row.slot == "Ring" and not row.is_reference, "Compare published a duplicate reference or another slot")
            rows, band = rows + 1, band or row.item_id == bandID
            if code:sub(4, 4) == "O" then
                assert(not shown[row.item_id] and (row.item_id == bandID or row.item_id == peerID),
                    "Ring Compare owned scope admitted a copy outside the captured pair and bag")
                if row.item_id == peerID then
                    assert(not row.baselineEligible and not row.stat_swap, "The other worn ring was scored as an available copy")
                end
                shown[row.item_id] = true
            end
        end
    end
    if code:sub(4, 4) == "O" then
        assert(band, "Ring Compare's owned scope lost the one eligible carried ring")
    else assert(rows > 0, "The completed Ring Compare lost the reviewed recommendations") end
end
local function observe()
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    local code, active = actualCode(), ui.slotComparison
    if active then
        assert(not active.poolJob and available(ui.comparisonBackButton)
            and ui.comparisonPurpose.dropdownText == purposeLabels[code:sub(2, 2)]
            and ui.comparisonOwnership.dropdownText == scopeLabels[code:sub(4, 4)])
        checkEntries(active, code)
    elseif code:sub(1, 1) == "L" then
        assert(available(ringControl()) and ui.stickyHeaderMode == "phase")
    else assert(ui.gearFrame:IsVisible()) end
    return code
end

local publishing
local rebuild = ui.RebuildComparisonEntries
function ui:RebuildComparisonEntries()
    rebuild(self)
    if not publishing or not self.slotComparison then return end
    local actual = actualCode()
    assert(actual == publishing.target, "A Ring Compare publication used a superseded reference, scope or purpose")
    checkEntries(self.slotComparison, actual)
    print(table.concat({"publication", publishing.source, publishing.action, "intervening", publishing.target, actual}, "\t"))
end
local menus = {first = "comparisonReference", second = "comparisonReference", survival = "comparisonPurpose",
    threat = "comparisonPurpose", recommended = "comparisonOwnership", owned = "comparisonOwnership"}
local function play(source, action)
    assert(observe() == source)
    local target = expected(source, action)
    local page = source:sub(1, 1)
    publishing = target and {source = source, action = action, target = target}
    if action == "list" or action == "gear" then
        local tab = ui.tabButtons[tabs[action == "list" and "L" or "G"]]
        assert(available(tab))
        tab:Click()
    elseif action == "compare" then
        local button = page == "L" and ringControl() or page == "G" and ui.gearFrame.slots.Finger1
        assert(available(button) == (target ~= nil))
        if target then
            button:Click()
            if page == "G" then
                H.settle()
                local compare = ui.gearFrame.summary.statCompare
                assert(available(compare))
                compare:Click()
            end
        end
    elseif action == "back" then
        assert(available(ui.comparisonBackButton) == (target ~= nil))
        if target then ui.comparisonBackButton:Click() end
    else
        local dropdown = ui[menus[action]]
        assert(available(dropdown) == (target ~= nil))
        if target then
            selectOption(dropdown, function(value)
                if action == "first" or action == "second" then
                    return type(value) == "table" and value.dataSlots and value.slotKey == references[target:sub(3, 3)]
                end
                return value == action
            end)
        end
    end
    H.settle()
    local seen = observe()
    assert(seen == (target or source), source .. "/" .. action .. " reached " .. seen .. " instead of " .. (target or source))
    print(table.concat({"publication", source, action, "settled", target or source, seen}, "\t"))
    publishing = nil
    return seen, target
end
local routes = {}
local function paths(source)
    if routes[source] then return routes[source] end
    local queue, found, step = {source}, {[source] = {}}, 1
    while queue[step] do
        local from = queue[step]
        step = step + 1
        for _, action in ipairs(actions) do
            local to = expected(from, action)
            if to and not found[to] then
                local path = {unpack(found[from])}
                path[#path + 1] = action
                found[to], queue[#queue + 1] = path, to
            end
        end
    end
    routes[source] = found
    return found
end
local current = observe()
local function follow(target)
    local steps = assert(paths(current)[target], "Ring Compare has no route to " .. target)
    for _, action in ipairs(steps) do current = play(current, action) end
    assert(current == target)
    return table.concat(steps, ",")
end
for _, action in ipairs(actions) do
    follow(start)
    local target
    current, target = play(start, action)
    print(table.concat({"model", "direct", start, action, target or "unavailable", current}, "\t"))
end
for _, target in ipairs(states) do
    follow(start)
    local route = follow(target)
    print(table.concat({"model", "pair", start, route, target, current}, "\t"))
end
