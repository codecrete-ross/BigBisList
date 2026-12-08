-- Head Compare connects the By Slot and My Gear controls on a fixed worn outfit.
local archive, start, build = assert(arg[1]), assert(arg[2]), assert(arg[3])
local H = dofile("tests/lua_ui_harness.lua")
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
local scopeLabels = {R = "Recommended", O = "Owned gear", A = "All candidates"}
local actions = {"list", "gear", "compare", "recommended", "owned", "all", "details", "back"}
local states = {"L", "G", "LR", "GR", "LO", "GO", "LA", "GA", "LRD", "GRD", "LAD", "GAD"}

local function destination(source, action)
    local page, scope, details = source:match("^(.)(.?)(.?)$")
    if action == "list" then return "L" end
    if action == "gear" then return "G" end
    if action == "back" and details == "D" then return page .. scope end
    if action == "back" and scope ~= "" then return page end
    if action == "compare" and scope == "" then return page .. "R" end
    if scopes[action] and scope ~= "" and details == "" then return page .. scopes[action] end
    if action == "details" and (scope == "R" or scope == "A") and details == "" then return page .. scope .. "D" end
end

local function available(frame) return frame and frame:IsVisible() and frame:IsEnabled() or false end

local function headControl()
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        if frame.compareSlot == "Head" and frame:IsVisible() then return frame end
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
    local authored, rows = false, 0
    for _, entry in ipairs(state.entries) do
        if entry.kind == "row" then
            local row = entry.data
            assert(row.slot == "Head" and not row.is_reference, "Compare showed an out-of-slot or duplicate reference row")
            if row.item_id == authoredHead then authored = true end
            rows = rows + 1
        end
    end
    if state.ownership == "owned" then
        assert(rows == 0 and state.entries[1].title == "No comparable gear on hand.",
            "The empty owned scope showed an unowned item or a pending outcome")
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
    return page .. scope
end

local function chooseScope(value)
    local add, choice = UIDropDownMenu_AddButton, nil
    UIDropDownMenu_AddButton = function(info)
        if info.value == value and not info.disabled then choice = info.func end
        return add(info)
    end
    ui.comparisonOwnership.clickCover:Click()
    UIDropDownMenu_AddButton = add
    assert(choice, "Missing candidate scope " .. value)()
end

local function play(source, action)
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
                local compare = ui.gearFrame.summary.statCompare
                assert(available(compare))
                compare:Click()
            end
        end
    elseif scopes[action] then
        assert(available(ui.comparisonOwnership) == (target ~= nil))
        if target then chooseScope(action) end
    elseif action == "details" then
        local row = candidate()
        assert(available(row) == (target ~= nil), "Wrong inspector availability from " .. source)
        if target then row:GetScript("OnMouseUp")(row, "LeftButton") end
    else
        local back = details == "D" and ui.detailsBackButton or ui.comparisonBackButton
        assert(available(back) == (target ~= nil))
        if target then back:Click() end
    end
    H.settle()
    local actual = observe()
    assert(actual == (target or source), source .. "/" .. action .. " reached " .. actual .. " instead of " .. (target or source))
    return actual, target
end

local function paths(source)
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
    current, target = play(start, action)
    print(table.concat({"model", "direct", start, action, target or "unavailable", current}, "\t"))
end
for _, goal in ipairs(states) do
    follow(start)
    local sequence = follow(goal)
    print(table.concat({"model", "pair", start, sequence, goal, current}, "\t"))
end
print("Head Compare checked publications", publications)
