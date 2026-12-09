-- Ring Compare keeps purpose, owned scope and the chosen physical reference as inputs.
local runtime, start, build = assert(arg[1]), assert(arg[2]), assert(arg[3])
local H = dofile("tests/lua_ui_harness.lua")
local menu, _, outsideInput, matchingButton = dofile("tests/lua_dropdown_client.lua")(arg[4], arg[5])
local directOnly, walkControl = arg[6] == "direct", arg[6] == "walk-control"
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
local scopeLabels = {R = "Recommended", O = "Owned gear", A = "All candidates"}
local scopeCodes = {recommended = "R", owned = "O", all = "A"}
local menuFields = {V = "comparisonReference", P = "comparisonPurpose", F = "comparisonOwnership"}
local openActions = {referenceMenu = "V", purposeMenu = "P", ownershipMenu = "F"}
local menuChoices = {first = "V", second = "V", survival = "P", threat = "P", recommended = "F", owned = "F", all = "F"}
local actions = {"list", "gear", "compare", "referenceMenu", "purposeMenu", "ownershipMenu", "outside",
    "first", "second", "survival", "threat", "recommended", "owned", "all", "back"}
local states = {}
for page in ("LG"):gmatch(".") do
    for purpose in ("ST"):gmatch(".") do
        states[#states + 1] = page .. purpose
        for reference in ("AB"):gmatch(".") do
            for scope in ("ROA"):gmatch(".") do
                for open in ("-VPF"):gmatch(".") do
                    states[#states + 1] = page .. purpose .. reference .. scope .. (open == "-" and "" or open)
                end
            end
        end
    end
end
if walkControl then
    actions, states = {"compare", "list"}, {"LS", "LSAR"}
end
local function expected(source, action)
    local page, purpose, reference, scope, open = source:match("^(.)(.)(.?)(.?)(.?)$")
    if action == "list" then return "L" .. purpose end
    if action == "gear" then return "G" .. purpose end
    if reference == "" then
        if action == "compare" then return page .. purpose .. (page == "L" and "A" or "B") .. "R" end
        return
    end
    if action == "back" then return page .. purpose end
    local settled = page .. purpose .. reference .. scope
    local opened = openActions[action]
    if opened then return settled .. (open == opened and "" or opened) end
    if action == "outside" and open ~= "" then return settled end
    if menuChoices[action] ~= open then return end
    if action == "first" then return page .. purpose .. "A" .. scope end
    if action == "second" then return page .. purpose .. "B" .. scope end
    if action == "survival" then return page .. "S" .. reference .. scope end
    if action == "threat" then return page .. "T" .. reference .. scope end
    if scopeCodes[action] then return page .. purpose .. reference .. scopeCodes[action] end
end
local function available(frame) return frame and frame:IsVisible() and frame:IsEnabled() or false end
local function ringControl()
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        if frame:IsVisible() and frame.compareSlot == "Ring" then return frame.compareButton end
    end
end
local function actualCode()
    local selection, active = ui:GetSelection(), ui.slotComparison
    local page = selection.tab == tabs.L and "L" or selection.tab == tabs.G and "G"
    assert(page and selection.spec == "Protection")
    local preferences = ui:GetViewState(tabs.L).purposes or {}
    local saved = preferences["Paladin/Protection"]
    assert(not saved or saved == "survival" or saved == "threat")
    local purpose = saved == "threat" and "T" or "S"
    if not active then
        assert(not menu:IsVisible(), "The native menu survived leaving Ring Compare")
        return page .. purpose
    end
    local reference = active.reference and active.reference.slotKey
    local code = reference == references.A and "A" or reference == references.B and "B"
    local scope = scopeCodes[active.ownership]
    assert(active.origin.label == originLabels[page] and active.slot == "Ring" and code and scope
        and active.purpose == purposeIDs[purpose] and active.filters.purpose == purposeIDs[purpose]
        and active.purposeLabel == purposeLabels[purpose], "Ring Compare lost the selected inputs")
    local open
    if menu:IsVisible() then
        for key, field in pairs(menuFields) do
            if menu.dropdown == ui[field] then open = key; break end
        end
        assert(open, "Ring Compare published the wrong native menu")
    end
    return page .. purpose .. code .. scope .. (open or "")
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
    elseif code:sub(4, 4) == "A" then
        assert(rows > 1 and band, "All candidates lost the carried ring or the alternatives")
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
    print(table.concat({"publication", publishing.source, publishing.action, "intervening",
        publishing.target, actual, publishing.walkStep}, "\t"))
end
local function play(source, action, walkStep)
    assert(observe() == source)
    local target = expected(source, action)
    local page = source:sub(1, 1)
    publishing = target and {source = source, action = action, target = target, walkStep = walkStep}
    if action == "list" or action == "gear" then
        local tab = ui.tabButtons[tabs[action == "list" and "L" or "G"]]
        assert(available(tab))
        if menu:IsVisible() then outsideInput() end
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
        if target then
            if menu:IsVisible() then outsideInput() end
            ui.comparisonBackButton:Click()
        end
    elseif action == "outside" then
        assert(menu:IsVisible() == (target ~= nil))
        if target then outsideInput() end
    elseif openActions[action] then
        local dropdown = ui[menuFields[openActions[action]]]
        local cover = dropdown and dropdown.clickCover
        assert(available(cover) == (target ~= nil))
        if target then cover:Click() end
    else
        local ref = (action == "first" and references.A) or (action == "second" and references.B)
        local button = matchingButton(ui[menuFields[menuChoices[action]]], function(value)
            if ref then return type(value) == "table" and value.dataSlots and value.slotKey == ref end
            return value == action
        end)
        assert((button ~= nil) == (target ~= nil), source .. "/" .. action .. " native choice availability")
        if target then button:Click("LeftButton") end
    end
    local first = actualCode()
    assert(first == (target or source), source .. "/" .. action .. " showed " .. first .. " on first draw")
    if ui.slotComparison then checkEntries(ui.slotComparison, first) end
    print(table.concat({"publication", source, action, "first", target or source, first, walkStep}, "\t"))
    H.settle()
    local seen = observe()
    assert(seen == (target or source), source .. "/" .. action .. " reached " .. seen .. " instead of " .. (target or source))
    print(table.concat({"publication", source, action, "settled", target or source, seen, walkStep}, "\t"))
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
if not directOnly then
    follow(start)
    dofile("tests/forever_transition_walk.lua")(start, states, paths, play)
end
print("Ring Compare native menus", arg[4] and arg[4] ~= "-" and "pinned" or "contract", start, #states)
