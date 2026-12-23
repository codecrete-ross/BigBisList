-- The saved Lionheart Helm enters the same Head comparison through three
-- different Wishlist controls. Each origin keeps its own visible return.
io.stdout:setvbuf("line")
local runtime, build, pin, dropdown, mouse, origin = unpack(arg)
assert(runtime and build and pin and dropdown and mouse and origin)
local H = dofile("tests/lua_ui_harness.lua")
local menu, options, dismiss = dofile("tests/lua_dropdown_client.lua")(dropdown, mouse)
local outfit = dofile("tests/fixtures/forever_ret59_gear.lua").equipment
local helm, helmName = 12640, "Lionheart Helm"
H.itemNames[helm] = helmName
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
GetInventoryItemID = function(_, slot) return outfit[slot] and outfit[slot].id end
GetInventoryItemLink = function(_, slot) return outfit[slot] and outfit[slot].link end

dofile("tests/forever_native_scroll.lua")(pin, "BigBiSListComparisonScroll")
local ui = H.loadForeverPackage(runtime)
local addon = BigBiSList
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
-- This archived route includes packaged alternatives.
addon:GetCharacterDB().recommendationSources = {PR="combined"}
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
ui:GetFilters("By Slot").slots = {Head = true}
local legacy = addon:GetAccountDB().profile.window
legacy.width, legacy.height, legacy.inspectorVisible = 1160, 740, false
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
local chat = dofile("tests/forever_native_chat.lua")(pin)
chat("/bbl")
H.settle()

local function ready(widget) return widget and widget:IsVisible() and widget:IsEnabled() or false end
local function row()
    for _, widget in ipairs(ui.activeRenderFrames or {}) do
        if ready(widget) and ui:IsCurrentRenderFrame(widget) and widget.boundData and widget.boundData.item_id == helm then
            return widget
        end
    end
end
local function click(widget)
    assert(ready(widget), "The player control is unavailable")
    widget:Click("LeftButton")
end
local function rowMenu()
    local widget = assert(row(), "No displayed Lionheart Helm")
    widget:GetScript("OnMouseUp")(widget, "RightButton")
end

local guideRow = assert(row(), "The published Lionheart Helm was unavailable in By Slot")
click(guideRow.actionButton)
H.settle()
click(ui.tabButtons.Wishlist)
H.settle()
assert(addon:GetCharacterDB().wishlist[tostring(helm)], "The real row star did not save Lionheart Helm")
local wish = assert(row(), "The saved Lionheart Helm never drew on Wishlist")
assert(wish.boundMode == "wishlist")
click(wish.iconButton)
H.settle()
click(ui.detailsCloseButton)
H.settle()

local states = {"W", "D", "WM", "DM", "X", "Y", "Z", "WS", "DS", "XS", "YS", "ZS"}
local actions = {"details", "close", "menu", "dismiss", "compareDetails", "compareMenu", "settings", "back"}
local paths = {
    W = {details = "D", menu = "WM", settings = "WS"},
    D = {details = "D", close = "W", menu = "DM", compareDetails = "Y", settings = "DS"},
    WM = {dismiss = "W", compareMenu = "X", settings = "WS"},
    DM = {dismiss = "D", compareMenu = "Z", settings = "DS"},
    X = {back = "W", settings = "XS"},
    Y = {back = "D", settings = "YS"},
    Z = {back = "D", settings = "ZS"},
    WS = {back = "W", settings = "WS"},
    DS = {back = "D", settings = "DS"},
    XS = {back = "X", settings = "XS"},
    YS = {back = "Y", settings = "YS"},
    ZS = {back = "Z", settings = "ZS"},
}
local compareLabels = {X = "Back to Wishlist", Y = "Back to Details", Z = "Back to Wishlist"}
local settingsLabels = {WS = "Back to Wishlist", DS = "Back to Details",
    XS = "Back to comparison", YS = "Back to comparison", ZS = "Back to comparison"}
local expectedComparisonRows = "12587,22411,12640,13404,279253,284086,22267,250599"
-- Moving the tabs into the header gives the comparison 60 more pixels.
-- Keep the exact older viewport when this walk targets the archived package.
local headerTabs = ui.tabBar.inHeader
local expectedComparisonOffset = headerTabs and 146 or 206
if headerTabs then expectedComparisonRows = "252604," .. expectedComparisonRows end

local function visibleComparisonRows()
    local ids, selectedItem = {}, nil
    for _, item in ipairs(ui.comparisonActiveRows) do
        if item:IsVisible() and item.comparisonData then
            local data = item.comparisonData
            ids[#ids + 1] = data.item_id
            if data.item_id == helm then selectedItem = item end
        end
    end
    return table.concat(ids, ","), selectedItem
end

local function checkComparison(state, hidden)
    local compare = assert(ui.slotComparison, "The Head comparison lost its state")
    assert(compare.origin.inspectorVisible == (state ~= "X") and compare.focusKey == tostring(helm)
        and compare.reference and compare.reference.slotKey == "Head" and compare.slot == "Head"
        and compare.ownership == "recommended", "Wishlist sent the wrong identity, slot, scope, or origin to comparison")
    if hidden then return end
    assert(not compare.poolJob and ui.comparisonOwnership.dropdownText == "Guide picks"
        and ui.comparisonTitle:GetText() == "Compare Head", "The prepared Head comparison first drew the wrong scope")
    local names, selectedItem = visibleComparisonRows()
    assert(ui.comparisonScroll:GetVerticalScroll() == expectedComparisonOffset and names == expectedComparisonRows,
        ("The Head comparison lost its viewport on the visible draw: %s / %s"):format(
            ui.comparisonScroll:GetVerticalScroll(), names))
    assert(selectedItem and selectedItem.selected and selectedItem.selection:IsVisible()
        and selectedItem.nameText:IsVisible() and selectedItem.nameText:GetText() == helmName,
        "The Head comparison lost the selected Lionheart Helm row")
end

local function observe(state)
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    local character = addon:GetCharacterDB()
    assert(character.selection.tab == "Wishlist" and character.selection.spec == "Retribution" and character.selection.phase == "PR")
    assert(character.wishlist[tostring(helm)], "The route removed the saved Lionheart Helm")
    for key in pairs(character.wishlist) do
        assert(key == tostring(helm), "The route changed the saved Wishlist")
    end
    local settings = ready(ui.settingsBackButton)
    if settingsLabels[state] then
        assert(settings and ui.settingsPanel:IsVisible() and not ready(ui.comparisonBackButton)
            and not menu:IsVisible() and not ui.contentRegion:IsVisible() and not ui.details:IsVisible()
            and ui.settingsBackButton.label:GetText() == settingsLabels[state],
            "Settings lost its visible Wishlist, Details, or comparison return")
        local original = state:sub(1, 1)
        if compareLabels[original] then checkComparison(original, true)
        else assert(not ui.slotComparison, "Settings retained the wrong origin") end
        return state
    end
    assert(not settings and not (ui.settingsPanel and ui.settingsPanel:IsVisible()), "Settings stayed drawn after returning")
    local compare = ui.slotComparison
    if compareLabels[state] then
        assert(compare and ready(ui.comparisonBackButton) and ui.comparisonFrame:IsVisible() and ui.comparisonHeader:IsVisible()
            and not ui.details:IsVisible() and not ui.contentRegion:IsVisible() and not menu:IsVisible()
            and ui.comparisonBackButton.label:GetText() == compareLabels[state],
            "The first Head comparison draw lost its frame, header, or exact Wishlist return")
        checkComparison(state, false)
        return state
    end
    assert(not compare and not ready(ui.comparisonBackButton) and ui.contentRegion:IsVisible(), "The Wishlist table did not return")
    local item = assert(row(), "The first Wishlist draw lost its saved item")
    assert(item.boundMode == "wishlist" and item.nameText:GetText() == helmName and ui.stickyHeaderMode == "wishlist"
        and item.actionButton.selected, ("Wishlist repainted the wrong item, columns, or star: %s | %s (%s) | %s | %s"):format(
            tostring(item.boundMode), tostring(item.nameText:GetText()), tostring(item.nameText.fullText),
            tostring(ui.stickyHeaderMode), tostring(item.actionButton.selected)))
    local details, showingMenu = state:sub(1, 1) == "D", state:sub(-1) == "M"
    assert(ui.details:IsVisible() == details and menu:IsVisible() == showingMenu, "Wishlist changed its Details or menu state")
    if details then
        assert(ready(ui.detailsCloseButton) and ready(ui.detailsCompareButton) and ui.selectedItemId == helm
            and ui.detailsCompareButton.boundData.item_id == helm,
            "The first Wishlist Details draw lost the item or its Compare action")
    end
    if showingMenu then
        assert(menu.dropdown == ui.itemActionMenu and ready(options["Compare slot"]) and ready(options["Remove from Wishlist"]),
            "The pinned Wishlist row menu lost its item actions")
    end
    return state
end

local function perform(before, action, step, recording)
    observe(before)
    local target = paths[before][action]
    local control
    if action == "details" or action == "menu" then
        control = not menu:IsVisible() and row()
        if action == "details" then control = control and control.iconButton end
    elseif action == "close" then control = not menu:IsVisible() and ui.detailsCloseButton
    elseif action == "compareDetails" then control = not menu:IsVisible() and ui.detailsCompareButton
    elseif action == "compareMenu" then control = menu:IsVisible() and options["Compare slot"]
    elseif action == "back" then
        control = ready(ui.settingsBackButton) and ui.settingsBackButton or ui.comparisonBackButton
    end
    if action == "settings" then
        assert(target)
        chat("/bbl settings")
    elseif action == "dismiss" then
        assert(menu:IsVisible() == (target ~= nil))
        if target then dismiss() end
    else
        assert(ready(control) == (target ~= nil), before .. "/" .. action .. " had the wrong player control availability")
        if target then
            if action == "menu" then rowMenu() else click(control) end
        end
    end
    local wanted = target or before
    local frame, tick = 0, H.tick
    local function publication(kind, observed)
        if not recording then return end
        local fields = {"publication", before, action, kind, wanted, observed}
        if step then fields[#fields + 1] = step end
        print(table.concat(fields, "\t"))
    end
    H.tick = function()
        local work = tick()
        if ui.settingsSelection and ui.slotComparison and ui.settingsPanel and ui.settingsPanel:IsVisible() then
            -- The native engine reports a resized ScrollFrame even while its comparison is hidden.
            ui.comparisonScroll:UpdateScrollChildRect()
        end
        frame = frame + 1
        publication(frame == 1 and "first" or "intervening", observe(wanted))
        return work
    end
    H.now = H.now + 1 / 60
    H.settle()
    H.tick = tick
    assert(frame >= 1)
    publication("settled", observe(wanted))
    return wanted, target
end

if origin == "queued" then
    rowMenu()
    click(options["Compare slot"])
    local comparison = assert(ui.slotComparison)
    assert(comparison.poolJob and not comparison.focusApplied, "The cold Wishlist comparison did not hold its queued state")
    chat("/bbl settings")
    H.settle()
    observe("XS")
    assert(ui.slotComparison == comparison and not comparison.poolJob and not comparison.focusApplied,
        "The Head comparison consumed its ready focus under Settings")
    perform("XS", "back", nil, true)
    print("queued-wishlist-comparison\tpass")
    return
elseif origin == "slider" then
    rowMenu()
    click(options["Compare slot"])
    H.settle()
    observe("X")
    local scroll = ui.comparisonScroll
    -- A manual offset must differ from the focused position and exceed
    -- the hidden range, so Settings really does force a native clamp.
    local manual = headerTabs and 130 or 153
    assert(scroll:GetVerticalScroll() ~= manual and manual < scroll:GetVerticalScrollRange())
    scroll.ScrollBar:SetValue(manual)
    assert(scroll:GetVerticalScroll() == manual, "The pinned scrollbar did not deliver the written viewport")
    expectedComparisonOffset, expectedComparisonRows = manual, visibleComparisonRows()
    perform("X", "settings", nil, true)
    local hiddenRange = scroll:GetVerticalScrollRange()
    assert(hiddenRange < manual and scroll:GetVerticalScroll() == hiddenRange,
        "The native range event did not clamp the hidden comparison viewport")
    perform("XS", "back", nil, true)
    print("manual-wishlist-comparison-scroll\tpass")
    return
end

local function routes(start)
    local found, queue = {[start] = {}}, {start}
    local i = 1
    while queue[i] do
        local state = queue[i]
        for _, action in ipairs(actions) do
            local target = paths[state][action]
            if target and not found[target] then
                found[target] = {unpack(found[state])}
                table.insert(found[target], action)
                queue[#queue + 1] = target
            end
        end
        i = i + 1
    end
    return found
end

local current = "W"
local function go(target)
    for _, action in ipairs(assert(routes(current)[target])) do current = perform(current, action) end
end
for execution, action in ipairs(actions) do
    go(origin)
    print(table.concat({"direct-start", origin, action, execution}, "\t"))
    local display, target = perform(origin, action, nil, true)
    print(table.concat({"model", "direct", origin, action, target or "unavailable", display}, "\t"))
    current = display
end
go(origin)
dofile("tests/forever_transition_walk.lua")(origin, states, routes, function(before, action, step)
    return perform(before, action, step, true)
end)
