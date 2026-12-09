-- Open two stock Head recommendations and follow their own route disclosures
-- through By Slot, the inspector, and the real Head Compare return control.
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
local states, actions = {}, {"lionheart", "stalwart", "routes", "compare", "close", "back"}
for _, mode in ipairs({"a", "b", "A", "B", "X", "Y"}) do
    for _, a in ipairs({"0", "1"}) do
        for _, b in ipairs({"0", "1"}) do states[#states + 1] = mode .. a .. b end
    end
end
local function expected(state, action)
    local mode, a, b = state:match("(.)(.)(.)")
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
local function observe()
    local memory = addon:GetCharacterDB().selection
    local filters = ui:GetFilters()
    assert(memory.tab == "By Slot" and memory.spec == "Retribution" and memory.phase == "PR"
        and filters.slots.Head and not ui:GetViewState().availableNow)
    local saved = ui.expandedSellerSections or {}
    local a = saved["item:12640:other-routes"] and "1" or "0"
    local b = saved["item:250599:other-routes"] and "1" or "0"
    local selected = ui.selectedItemId == facts.A.item and "A" or ui.selectedItemId == facts.B.item and "B"
    assert(selected, "The inspector lost its selected item")
    local mode
    if ui.slotComparison then
        mode = selected == "A" and "X" or "Y"
        checkCompare(mode, true)
    elseif ui:IsInspectorVisible() then
        mode = selected
        checkList(mode)
        checkDetails(mode, a, b)
    else
        mode = selected:lower()
        checkList(mode)
    end
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    return mode .. a .. b
end

local source, action, target, drawings, publications
publications = 0
local function record(phase, expectedPaint, observedPaint)
    publications = publications + 1
    print(table.concat({"publication", source, action, phase, expectedPaint, observedPaint}, "\t"))
end
local function publication(check, ...)
    drawings = drawings + 1
    record(drawings == 1 and "first" or "intervening", check(...))
end
local refreshDetails = ui.RefreshDetails
function ui:RefreshDetails(...)
    local previous = self.detailsRenderSignature
    refreshDetails(self, ...)
    if target and self.detailsRenderSignature and self.detailsRenderSignature ~= previous and self.details:IsVisible() then
        local mode, a, b = target:match("(.)(.)(.)")
        assert(mode == "A" or mode == "B", "An old details request appeared over a different surface")
        publication(checkDetails, mode, a, b)
    end
end
local renderCompare = ui.RenderSlotComparison
function ui:RenderSlotComparison(...)
    renderCompare(self, ...)
    if target and self.slotComparison and self.comparisonFrame and self.comparisonFrame:IsVisible() then
        local mode = target:sub(1, 1)
        assert(mode == "X" or mode == "Y", "An old comparison appeared after returning to details")
        publication(checkCompare, mode)
    end
end
local function clickRow(button)
    assert(button:GetScript("OnMouseUp"))(button, "LeftButton")
end
clickRow(assert(row(facts.A.item)))
H.settle()
assert(observe() == "A00", "First inspector draw inherited closed route state")

local function perform(state, control)
    assert(observe() == state)
    source, action, target, drawings = state, control, expected(state, control), 0
    local block = disclosure()
    local controls = {lionheart = row(facts.A.item), stalwart = row(facts.B.item), routes = block and block.header,
        compare = ui.detailsCompareButton, close = ui.detailsCloseButton, back = ui.comparisonBackButton}
    local button = controls[control]
    assert(ready(button) == (target ~= nil), state .. "/" .. control .. " control availability")
    if target then
        if control == "lionheart" or control == "stalwart" then clickRow(button)
        else button:Click() end
    end
    H.settle()
    local destination = target or state
    assert(observe() == destination, state .. "/" .. control .. " did not reach " .. destination)
    local mode, a, b = destination:match("(.)(.)(.)")
    if mode == "A" or mode == "B" then record("settled", checkDetails(mode, a, b))
    elseif mode == "X" or mode == "Y" then record("settled", checkCompare(mode))
    else record("settled", "bisList|phase", ui.renderModel.viewKey .. "|" .. ui.stickyHeaderMode) end
    local goal = target
    target = nil
    return destination, goal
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
local function follow(destination)
    local path = assert(routes(current)[destination])
    for _, control in ipairs(path) do current = perform(current, control) end
    assert(current == destination)
    return table.concat(path, ",")
end
for _, control in ipairs(actions) do
    follow(start)
    local goal
    current, goal = perform(start, control)
    print(table.concat({"model", "direct", start, control, goal or "unavailable", current}, "\t"))
end
for _, destination in ipairs(states) do
    follow(start)
    local sequence = follow(destination)
    print(table.concat({"model", "pair", start, sequence, destination, current}, "\t"))
end
print("Acquisition details publications", start, publications)
