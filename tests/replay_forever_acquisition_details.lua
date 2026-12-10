-- Open two stock Head recommendations and follow their separate route disclosures
-- through By Slot, Details, Compare, and the Settings return from each surface.
io.stdout:setvbuf("line")
local root, start, build = assert(arg[1]), assert(arg[2]), assert(arg[3])
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
local ui = H.loadForeverPackage(root)
local addon = BigBiSList
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 1160, 740, false
ui:GetFilters("By Slot").slots = {Head = true}
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
SlashCmdList.BIGBISLIST("")
H.settle()

local facts = {
    A = {item = 12640, section = "Other routes (1)", routes = {"Trade or Auction House"}},
    B = {item = 250599, section = "Other routes (2)",
        routes = {"Have it crafted · Blacksmithing 300\nStalwart Helm", "Trade or Auction House"}},
}
local settingsOf = {a = "p", b = "q", A = "P", B = "Q", X = "U", Y = "V"}
local settingsReturn = {}
for page, overlay in pairs(settingsOf) do settingsReturn[overlay] = page end
local settingsLabel = {a = "BiS List", b = "BiS List", A = "Details", B = "Details", X = "comparison", Y = "comparison"}
local states, actions = {}, {"lionheart", "stalwart", "routes", "compare", "close", "settings", "back"}
for _, mode in ipairs({"a", "b", "A", "B", "X", "Y", "p", "q", "P", "Q", "U", "V"}) do
    for _, a in ipairs({"0", "1"}) do
        for _, b in ipairs({"0", "1"}) do states[#states + 1] = mode .. a .. b end
    end
end
local function expected(state, action)
    local mode, a, b = state:match("(.)(.)(.)")
    if action == "settings" then return (settingsOf[mode] or mode) .. a .. b end
    if settingsReturn[mode] then
        if action == "back" then return settingsReturn[mode] .. a .. b end
        return
    end
    if mode == "X" or mode == "Y" then
        if action == "back" then return (mode == "X" and "A" or "B") .. a .. b end
        return
    end
    if action == "lionheart" then return "A" .. a .. b end
    if action == "stalwart" then return "B" .. a .. b end
    if mode == "A" or mode == "B" then
        if action == "close" then return mode:lower() .. a .. b end
        if action == "compare" then return (mode == "A" and "X" or "Y") .. a .. b end
        if action == "routes" then
            if mode == "A" then a = a == "0" and "1" or "0"
            else b = b == "0" and "1" or "0" end
            return mode .. a .. b
        end
    end
end

local function ready(frame) return frame and frame:IsVisible() and frame:IsEnabled() or false end
local function row(id)
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        if frame:IsVisible() and frame.boundData and frame.boundData.item_id == id then return frame end
    end
end
local function disclosure()
    for _, block in ipairs(ui.detailsWidgetPools["source-routes"] or {}) do
        if block:IsVisible() and block.sectionKey and block.sectionKey:match(":other%-routes$") then return block end
    end
end
local function checkDetails(mode, a, b)
    assert(ui.selectedItemMode == "phase" and ui.selectedItemId == facts[mode].item and ui.details:IsVisible())
    local choice = assert(disclosure(), "The selected item has no alternate acquisition routes")
    local wanted = facts[mode]
    local open = (mode == "A" and a or b) == "1"
    assert(choice.sectionKey == "item:" .. wanted.item .. ":other-routes"
        and choice.header.label.fullText == wanted.section,
        "A reused acquisition disclosure showed the wrong item")
    local routes = {}
    for _, text in ipairs(choice.routeTexts) do
        if text:IsVisible() then routes[#routes + 1] = text:GetText() end
    end
    local function format(values) return table.concat(values, " / "):gsub("\n", " | ") end
    local prefix = mode .. "|" .. wanted.item .. "|" .. wanted.section .. "|"
    local correct, actual = prefix .. format(open and wanted.routes or {}), prefix .. format(routes)
    assert(correct == actual, "Other routes leaked across item details or were lost on return: " .. correct .. " versus " .. actual)
    return correct, actual
end
local function checkCompare(mode, settled)
    local state = assert(ui.slotComparison)
    local selected = facts[mode == "X" and "A" or "B"].item
    assert(ui.comparisonFrame:IsVisible() and not ui.details:IsVisible() and state.compact and state.slot == "Head"
        and state.reference.slotKey == "Head" and state.ownership == "recommended" and state.focusKey == tostring(selected)
        and ui.comparisonBackButton.label:GetText() == "Back to Details")
    if state.poolJob then
        assert(not settled, "The Head comparison never settled")
        assert(#state.entries == 1 and state.entries[1].kind == "empty"
            and state.entries[1].title == "Comparing gear for this slot…", "Pending Compare showed a different result")
        return mode .. "|Head|" .. selected .. "|pending", mode .. "|" .. state.slot .. "|" .. state.focusKey .. "|pending"
    end
    local count = 0
    for _, entry in ipairs(state.entries) do
        if entry.kind == "row" then
            assert(entry.data.slot == "Head")
            count = count + 1
        end
    end
    assert(count > 0, "The Head comparison lost its recommendations")
    return mode .. "|Head|" .. selected .. "|ready", mode .. "|" .. state.slot .. "|" .. state.focusKey .. "|ready"
end
local function checkList(mode)
    assert(ui.contentRegion:IsVisible() and ui.stickyHeaderMode == "phase" and ui.renderModel.viewKey == "bisList")
    assert(row(facts.A.item) and row(facts.B.item))
    if mode == "a" or mode == "b" then assert(not ui.details:IsVisible() and not ui:IsInspectorVisible()) end
end
local function observe(allowPending)
    local memory = addon:GetCharacterDB().selection
    local filters = ui:GetFilters("By Slot")
    assert(memory.tab == "By Slot" and memory.spec == "Retribution" and memory.phase == "PR"
        and filters.slots.Head and not ui:GetViewState("By Slot").availableNow)
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    local saved = ui.expandedSellerSections or {}
    local a = saved["item:12640:other-routes"] and "1" or "0"
    local b = saved["item:250599:other-routes"] and "1" or "0"
    local selected = ui.selectedItemId == facts.A.item and "A" or ui.selectedItemId == facts.B.item and "B"
    assert(selected, "The inspector lost its selected item")
    local mode = ui.slotComparison and (selected == "A" and "X" or "Y")
        or addon:IsInspectorVisible() and selected or selected:lower()
    if ui.settingsSelection then
        local state = settingsOf[mode] .. a .. b
        if not (ui.settingsPanel and ui.settingsPanel:IsVisible()) then
            assert(allowPending, "Settings never drew its acquisition return")
            return state .. "-pending"
        end
        assert(ready(ui.settingsBackButton) and ui.settingsBackButton.label:GetText() == "Back to " .. settingsLabel[mode]
            and not ui.tabBar:IsVisible() and not ui.details:IsVisible()
            and not (ui.comparisonFrame and ui.comparisonFrame:IsVisible()),
            "Settings obscured the wrong acquisition surface")
        return state
    end
    assert(not (ui.settingsPanel and ui.settingsPanel:IsVisible()), "Settings stayed visible over the acquisition surface")
    local state = mode .. a .. b
    if ui.slotComparison then
        if not (ui.comparisonFrame and ui.comparisonFrame:IsVisible()) then
            assert(allowPending, "Compare never drew after returning")
            return state .. "-pending"
        end
        checkCompare(mode, not allowPending)
        if ui.slotComparison.poolJob then return state .. "-pending" end
    else
        if not ui.contentRegion:IsVisible() then
            assert(allowPending, "By Slot did not return from its acquisition surface")
            return state .. "-pending"
        end
        checkList(mode)
        if mode == "A" or mode == "B" then checkDetails(mode, a, b) end
    end
    return state
end

local target
local refreshDetails = ui.RefreshDetails
function ui:RefreshDetails(...)
    local previous = self.detailsRenderSignature
    refreshDetails(self, ...)
    if target and self.detailsRenderSignature and self.detailsRenderSignature ~= previous and self.details:IsVisible() then
        local mode, a, b = target:match("(.)(.)(.)")
        assert(mode == "A" or mode == "B", "An old details request appeared over a different surface")
        local _, paint = checkDetails(mode, a, b)
        print("acquisition-display", target, paint)
    end
end
local renderCompare = ui.RenderSlotComparison
function ui:RenderSlotComparison(...)
    renderCompare(self, ...)
    if target and self.slotComparison and self.comparisonFrame and self.comparisonFrame:IsVisible() then
        local mode = target:sub(1, 1)
        assert(mode == "X" or mode == "Y", "An old comparison appeared after returning to details")
        local _, paint = checkCompare(mode)
        print("acquisition-display", target, paint)
    end
end
local function clickRow(button)
    assert(button:GetScript("OnMouseUp"))(button, "LeftButton")
end
clickRow(assert(row(facts.A.item)))
H.settle()
assert(observe() == "A00", "First inspector draw inherited closed route state")

local function perform(state, control, execution)
    assert(observe() == state)
    local goal = expected(state, control)
    target = goal or state
    local block = disclosure()
    local controls = {lionheart = row(facts.A.item), stalwart = row(facts.B.item), routes = block and block.header,
        compare = ui.detailsCompareButton, close = ui.detailsCloseButton, settings = ui.settingsButton,
        back = ui.settingsSelection and ui.settingsBackButton or ui.comparisonBackButton}
    local button = controls[control]
    assert(ready(button) == (goal ~= nil), state .. "/" .. control .. " control availability")
    if goal then
        if control == "lionheart" or control == "stalwart" then clickRow(button)
        else button:Click() end
    end
    local function sample(phase, allowPending)
        local actual = observe(allowPending)
        local pending = allowPending and target .. "-pending"
        assert(actual == target or actual == pending,
            ("%s/%s %s expected %s, saw %s"):format(state, control, phase, target, actual))
        local fields = {"publication", state, control, phase, pending and ("one of " .. pending .. "|" .. target) or target, actual}
        fields[7] = execution
        print(table.concat(fields, "\t"))
        return actual
    end
    H.now = H.now + 1 / 60
    H.tick()
    local cachedReturn = control == "back" and settingsReturn[state:sub(1, 1)]
    sample("first", not cachedReturn)
    local tick = H.tick
    function H.tick(...)
        local active = tick(...)
        sample("intervening", true)
        return active
    end
    H.now = H.now + 1 / 60
    H.settle()
    H.tick = tick
    local actual = sample("settled")
    target = nil
    return actual, goal
end
local function routes(from)
    local queue, paths, index = {from}, {[from] = {}}, 1
    while queue[index] do
        local state = queue[index]
        index = index + 1
        for _, control in ipairs(actions) do
            local destination = expected(state, control)
            if destination and not paths[destination] then
                local path = {unpack(paths[state])}
                path[#path + 1] = control
                paths[destination], queue[#queue + 1] = path, destination
            end
        end
    end
    return paths
end
local current = observe()
if arg[4] == "settings-disclosure" then
    for _, control in ipairs({"routes", "settings", "back"}) do current = perform(current, control) end
    assert(current == "A10")
    return
end
local function follow(destination)
    for _, control in ipairs(assert(routes(current)[destination])) do current = perform(current, control) end
    assert(current == destination)
end
for _, control in ipairs(actions) do
    follow(start)
    local goal
    current, goal = perform(start, control)
    print(table.concat({"model", "direct", start, control, goal or "unavailable", current}, "\t"))
end
follow(start)
dofile("tests/forever_transition_walk.lua")(start, states, routes, perform)
