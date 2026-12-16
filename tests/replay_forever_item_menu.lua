-- Follow a stock Head row menu using the client-managed popup and buttons.
local root, start, build, dropdown, events, itemRef, mode = unpack(arg)
assert(root and start and build)
local H = dofile("tests/lua_ui_harness.lua")
local menu, options, mouseInput = dofile("tests/lua_dropdown_client.lua")(dropdown, events)
local lionheart, stalwart = 12640, 250599
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
ItemRefTooltip:Hide()
function ItemRefTooltip:ItemRefSetHyperlink(link) self.reference = link end
local function displayReference(link)
    ItemRefTooltip:Show()
    ItemRefTooltip:ItemRefSetHyperlink(link)
end
if itemRef and itemRef ~= "-" then
    local source = assert(io.open(itemRef, "r"))
    local content = source:read("*a")
    source:close()
    local first = assert(content:find("function SetItemRef(", 1, true))
    local after = assert(content:find("function GetFixedLink(", first, true))
    LinkProcessorResponse = {Handled = 1}
    LinkUtil = {ProcessLink = function(link, text, context)
        assert(link == text or text:find("|H" .. link .. "|h", 1, true))
        assert(context.button == "LeftButton")
    end}
    ShowUIPanel = function(panel) panel:Show() end
    IsModifiedClick = function() return false end
    assert(loadstring(content:sub(first, after - 1), "@" .. itemRef))()
else SetItemRef = displayReference end

local ui = H.loadForeverPackage(root)
local addon = BigBiSList
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
-- This archived route includes packaged alternatives.
addon:GetCharacterDB().recommendationSources = {PR="combined"}
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 1160, 740, false
ui:GetFilters("By Slot").slots = {Head = true}
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
SlashCmdList.BIGBISLIST("")
H.settle()

local function ready(frame) return frame and frame:IsVisible() and frame:IsEnabled() or false end
local function row(id)
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        if ready(frame) and ui:IsCurrentRenderFrame(frame) and frame.boundData and frame.boundData.item_id == id then return frame end
    end
end
local function choose(label)
    local button = options[label]
    assert(ready(button), "Missing visible native menu action " .. label)
    mouseInput("LeftButton", true)
    assert(menu:IsShown(), "A click inside dismissed the item menu before the client button could act")
    button:Click()
    assert(not menu:IsShown(), "Client item menu remained open after its action")
end
local function rightClick(frame)
    mouseInput("RightButton")
    assert(frame:GetScript("OnMouseUp"))(frame, "RightButton")
    assert(menu:IsVisible() and menu.dropdown == ui.itemActionMenu, "Right click did not open the native item menu")
end
local function saveOrHide(label)
    rightClick(assert(row(lionheart)))
    local request = ui.renderModel.endgameRequest
    choose(label)
    if label == "Hide item" and (mode == "hide-first" or mode == "hide-expiry") then
        H.now = H.now + 1 / 60
        H.tick()
        assert(not row(lionheart) and row(stalwart) and ui.stickyHeaderMode == "phase",
            "The first Hide item draw kept the retired row")
        assert(request and ui.renderModel.endgameRequest == request and not ui.failedRefresh and #H.errors == 0,
            "Hide item restarted the prepared list")
        print("Native Hide item first visible frame passed")
    end
    H.settle()
end
local function assertCollections(wished, hidden)
    local character = addon:GetCharacterDB()
    for _, collection in ipairs({character.wishlist, character.ignoredItems}) do
        for id in pairs(collection) do assert(id == tostring(lionheart), "Native item menu changed the wrong item") end
    end
    assert((character.wishlist[tostring(lionheart)] ~= nil) == wished and
        (character.ignoredItems[tostring(lionheart)] == true) == hidden, "Native item menu changed the wrong item or collection")
end

-- Controlled collection actions. The graph below then holds these bits fixed.
saveOrHide("Add to Wishlist")
assertCollections(true, false)
assert(row(lionheart).actionButton.selected, "The context menu did not update the visible Wishlist star")
saveOrHide("Remove from Wishlist")
assertCollections(false, false)
assert(not row(lionheart).actionButton.selected, "The Wishlist star stayed selected after menu removal")
saveOrHide("Hide item")
assertCollections(false, true)
if mode == "hide-expiry" then
    assert(not row(lionheart) and row(stalwart) and ready(ui.undoButton), "The successful Hide action did not expose Undo")
    local priorRequest = assert(ui.renderModel.endgameRequest)
    local expiry = assert(ui.undoAction).expiresAt
    assert(H.now < expiry)
    H.now = expiry + 1 / 1000
    assert(ready(ui.undoButton), "The scheduled expiry reached the button before the withheld notice")
    ui.undoButton:Click()
    assert(not ui.undoAction and not ready(ui.undoButton), "The expired Undo action remained available")
    assert(addon:GetCharacterDB().ignoredItems[tostring(lionheart)] == true,
        "An expired Undo click restored the hidden item before its timer delivered")
    for _ = 1, 5 do
        H.now = H.now + 1 / 60
        H.tick()
        assert(not row(lionheart) and row(stalwart) and ui.stickyHeaderMode == "phase"
            and ui.renderModel.endgameRequest == priorRequest and #H.errors == 0,
            "The withheld expiry lost the exact table after the click")
    end
    print("Native expired Undo kept the hidden item", lionheart)
    return
end
assert(not row(lionheart) and row(stalwart) and ui.stickyHeaderMode == "phase", "The item menu hid the wrong row")
ui.settingsButton:Click()
H.settle()
ui.settingsWidgetPools.navigation[1].buttons.hidden:Click()
H.settle()
local restore
for _, block in ipairs(ui.settingsWidgetPools.action or {}) do
    if ready(block.button) and block.button.label:GetText() == "Restore" then restore = block.button end
end
assert(restore, "Hidden Items omitted the item hidden from the native menu"):Click()
H.settle()
ui.settingsBackButton:Click()
H.settle()
assertCollections(false, false)
assert(row(lionheart) and row(stalwart), "Restoring the hidden item changed the Head membership")
saveOrHide("Add to Wishlist")
assertCollections(true, false)
rightClick(assert(row(stalwart)))
choose("Open item reference")
assert(ItemRefTooltip:IsVisible() and ItemRefTooltip.reference:match("^item:250599%f[%D]"),
    "Pinned item reference displayed the wrong right-clicked item")
ItemRefTooltip:Hide()

local states = {"L", "A", "B", "W", "M", "X", "Y", "Z"}
local actions = {"list", "wishlist", "lionheart", "stalwart", "outside", "buttonUp", "compare", "back"}
local menuItems = {A = lionheart, B = stalwart, M = lionheart}
local compareItems = {X = lionheart, Y = stalwart, Z = lionheart}
local compareTo = {A = "X", B = "Y", M = "Z"}
local backTo = {X = "L", Y = "L", Z = "W"}
local function workspace(state)
    return (state == "W" or state == "M" or state == "Z") and "Wishlist" or "By Slot"
end
local function destination(state, action)
    if action == "list" then return "L" end
    if action == "wishlist" then return "W" end
    if compareItems[state] then
        if action == "back" then return backTo[state] end
        return
    end
    local current = workspace(state) == "Wishlist" and "W" or "L"
    if action == "lionheart" then return current == "W" and "M" or "A" end
    if action == "stalwart" and current == "L" then return "B" end
    if menuItems[state] then
        if action == "outside" then return current end
        if action == "buttonUp" then return state end
        if action == "compare" then return compareTo[state] end
    end
end
local function checkTable(expectedView, settled)
    local model = assert(ui.renderModel)
    local expectedKey = expectedView == "Wishlist" and "wishlist" or "bisList"
    local expectedMode = expectedView == "Wishlist" and "wishlist" or "phase"
    local observed = model.viewKey .. "|" .. tostring(ui.stickyHeaderMode)
    local expected = expectedKey .. "|" .. expectedMode
    assert(observed == expected, "The context menu returned a different table or column mode: " .. observed .. " expected " .. expected)
    local member = {}
    ui:VisitListEntries(model, 0, math.huge, function(entry)
        if entry.kind == "row" then member[entry.data.item_id] = true end
    end)
    local expectedRows = expectedView == "By Slot" and "12640,250599" or "12640"
    local observedRows = member[lionheart] and (member[stalwart] and "12640,250599" or "12640") or "missing"
    assert(expectedRows == observedRows, "The menu published the wrong saved row membership")
    if settled then
        local a, b = row(lionheart), row(stalwart)
        assert(a and a.actionButton.selected and ((b ~= nil) == (expectedView == "By Slot")),
            "The context menu returned with the wrong painted row or star in " .. expectedView)
    end
    return expected .. "|" .. expectedRows, observed .. "|" .. observedRows
end
local function checkComparison(state, settled)
    local comparison = assert(ui.slotComparison, "The context menu did not open the expected comparison")
    local expectedId = compareItems[state]
    assert(ui.comparisonFrame:IsVisible() and comparison.compact and comparison.slot == "Head"
        and comparison.focusKey == tostring(expectedId) and comparison.ownership == "recommended",
        "The context menu compared a different item or slot")
    local origin = state == "Z" and "Wishlist" or "BiS List"
    assert(ui.comparisonBackButton.label:GetText() == "Back to " .. origin, "Context Compare lost its origin label")
    if comparison.poolJob then
        assert(not settled and #comparison.entries == 1 and comparison.entries[1].kind == "empty"
            and comparison.entries[1].title == "Comparing gear for this slot…", "Context Compare showed an invalid pending view")
    else
        local sawItem = false
        for _, entry in ipairs(comparison.entries) do
            if entry.kind == "row" then
                assert(entry.data.slot == "Head")
                sawItem = sawItem or entry.data.item_id == expectedId
            end
        end
        assert(sawItem, "Context Compare excluded the right-clicked recommendation")
    end
    local status = comparison.poolJob and "pending" or "ready"
    return state .. "|Head|" .. expectedId .. "|" .. status,
        state .. "|" .. comparison.slot .. "|" .. comparison.focusKey .. "|" .. status
end
local function checkMenu(state)
    assert(menu:IsVisible() == (menuItems[state] ~= nil), "The native item popup was visible in the wrong state")
    if not menuItems[state] then return end
    local star = state == "B" and "Add to Wishlist" or "Remove from Wishlist"
    local labels = {"Open item reference", "Compare slot", star, "Hide item"}
    assert(menu.dropdown == ui.itemActionMenu and menu.dropdown.displayMode == "MENU" and menu.numButtons == #labels)
    for _, label in ipairs(labels) do assert(ready(options[label]), "Native item menu used stale action " .. label) end
    local _, owner = menu:GetPoint()
    assert(not dropdown or dropdown == "-" or owner == row(menuItems[state]), "Native item menu anchored to the wrong pooled row")
end
local function observe(state)
    assert(#H.errors == 0 and not ui.failedRefresh, table.concat(H.errors, "\n"))
    assertCollections(true, false)
    assert(ui:GetSelection().tab == workspace(state))
    checkMenu(state)
    if compareItems[state] then return checkComparison(state, true) end
    assert(not ui.slotComparison)
    return checkTable(workspace(state), true)
end
local source, action, target, publications, renders = nil, nil, nil, 0, 0
local function report(phase, expected, observed)
    assert(expected == observed)
    publications = publications + 1
    print(table.concat({"publication", source, action, phase, expected, observed}, "\t"))
end
local function presented(check, ...)
    renders = renders + 1
    report(renders == 1 and "first" or "intervening", check(...))
end
local renderList = ui.RenderListModel
function ui:RenderListModel(model)
    local previous = self.renderModelSerial
    renderList(self, model)
    if target and previous ~= self.renderModelSerial and self.renderModel then
        assert(not compareItems[target], "The source table redrew over the active context comparison")
        presented(checkTable, workspace(target))
    end
end
local renderComparison = ui.RenderSlotComparison
function ui:RenderSlotComparison(...)
    renderComparison(self, ...)
    if target and self.comparisonFrame and self.comparisonFrame:IsVisible() then
        assert(compareItems[target], "An old context comparison republished after going back")
        presented(checkComparison, target)
    end
end
local function perform(state, control)
    observe(state)
    source, action, target, renders = state, control, destination(state, control), 0
    local buttons = {list = ui.tabButtons["By Slot"], wishlist = ui.tabButtons.Wishlist,
        lionheart = row(lionheart), stalwart = row(stalwart), back = ui.comparisonBackButton}
    if control == "compare" then
        assert((menu:IsVisible() and ready(options["Compare slot"])) == (target ~= nil))
        if target then choose("Compare slot") end
    elseif control == "outside" or control == "buttonUp" then
        assert(menu:IsVisible() == (target ~= nil))
        if target then mouseInput("LeftButton", false, control == "buttonUp" and "GLOBAL_MOUSE_UP" or "GLOBAL_MOUSE_DOWN") end
    else
        local button = buttons[control]
        assert(ready(button) == (target ~= nil), state .. "/" .. control .. " availability")
        if target then
            if control == "lionheart" or control == "stalwart" then rightClick(button)
            else mouseInput("LeftButton"); button:Click() end
        end
    end
    H.settle()
    report("settled", observe(target or state))
    local expected = target
    target = nil
    return expected or state, expected
end
local paths = {}
for _, from in ipairs(states) do
    local queue, routes, index = {from}, {[from] = {}}, 1
    while queue[index] do
        local current = queue[index]
        index = index + 1
        for _, control in ipairs(actions) do
            local goal = destination(current, control)
            if goal and not routes[goal] then
                local path = {unpack(routes[current])}
                path[#path + 1] = control
                routes[goal], queue[#queue + 1] = path, goal
            end
        end
    end
    assert(#queue == #states)
    paths[from] = routes
end
local current = "L"
observe(current)
local function follow(goal)
    local path = paths[current][goal]
    for _, control in ipairs(path) do current = perform(current, control) end
    assert(current == goal)
    return table.concat(path, ",")
end
for _, control in ipairs(actions) do
    follow(start)
    local expected
    current, expected = perform(start, control)
    print(table.concat({"model", "direct", start, control, expected or "unavailable", current}, "\t"))
end
for _, goal in ipairs(states) do
    follow(start)
    local sequence = follow(goal)
    print(table.concat({"model", "pair", start, sequence, goal, current}, "\t"))
end
print("Native item menu publications", start, publications)
