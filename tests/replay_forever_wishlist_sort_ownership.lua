-- Walk Wishlist sort, confirmed bag changes, and return from Settings through native controls.
local root, pin = assert(arg[1]), assert(arg[2])
io.stdout:setvbuf("line")
local H = dofile("tests/lua_ui_harness.lua")
local build, origin = assert(arg[3]), assert(arg[4])
local client = pin .. "/Interface/AddOns/"
local menu, options, mouseInput, menuChoice = dofile("tests/lua_dropdown_client.lua")(
    client .. "Blizzard_SharedXML/Mainline/UIDropDownMenu.lua",
    client .. "Blizzard_Game/Mainline/EventImplementation.lua")
local band, tome, helm = 22334, 22253, 18718
H.itemNames[helm] = "Grand Crusader's Helm"
local worn = dofile("tests/fixtures/forever_ret59_gear.lua").equipment
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
GetInventoryItemID = function(_, slot) return worn[slot] and worn[slot].id end
GetInventoryItemLink = function(_, slot) return worn[slot] and worn[slot].link end
local carriedBag = dofile("tests/forever_wishlist_native_bag.lua")(pin, build, H, band)

local ui = H.loadForeverPackage(root)
local addon = BigBiSList
H.usePaladinReferenceTalents("Protection")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Protection", "PR", "By Slot")
ui:GetFilters("By Slot").slots = { Rings = true }
local wishlist = addon:GetCharacterDB().wishlist
for _, id in ipairs({band, tome, helm}) do wishlist[tostring(id)] = true end
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 1260, 740, false
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
local chat = dofile("tests/forever_native_chat.lua")(pin)
chat("/bbl")
H.settle()

local function clickable(control) return control and control:IsVisible() and control:IsEnabled() or false end
local function click(control, mouse)
    assert(clickable(control), "The choice is not visible and enabled")
    mouseInput("LeftButton", mouse == "inside")
    control:Click()
end
local function bindRows()
    local rows = {}
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        if frame:IsVisible() and ui:IsCurrentRenderFrame(frame) and frame.boundData then
            rows[#rows + 1] = {id = frame.boundData.item_id, top = -select(5, frame:GetPoint()),
                name = frame.nameText.fullText, owned = frame.cells.owned and frame.cells.owned.fullText,
                wished = frame.actionButton.selected}
        end
    end
    table.sort(rows, function(left, right)
        if left.top ~= right.top then return left.top < right.top end
        return left.id < right.id
    end)
    local text = {}
    for _, row in ipairs(rows) do text[#text + 1] = row.id .. ":" .. tostring(row.owned) end
    return table.concat(text, ","), rows
end

local orderNames = {I = "Item name", O = "Owned"}
local optionKeys = {I = "item", O = "owned"}
local sorts = {item = "I", owned = "O"}
local directionKeys = {a = "asc", d = "desc"}
local directions = {asc = "a", desc = "d"}
local defaults = {I = "a", O = "d"}
local inverse = {a = "d", d = "a"}
local names = {[band] = "Band of Mending", [helm] = "Grand Crusader's Helm", [tome] = "Tome of the Lost"}
local actions = {"menu", "dismiss", "item", "owned", "direction", "settings", "back", "take", "remove", "duplicate"}
local function state(pane, sort, direction, owned, dirty)
    return table.concat({pane, sort, direction, owned, dirty}, "/")
end
local function parts(value) return value:match("^(%u)/(%u)/(%l)/(%d)/(%d)$") end
local states = {}
for _, pane in ipairs({"W", "M", "S"}) do
    for _, sort in ipairs({"I", "O"}) do
        for _, direction in ipairs({"a", "d"}) do
            for _, owned in ipairs({"0", "1"}) do
                states[#states + 1] = state(pane, sort, direction, owned, "0")
                if pane == "S" then states[#states + 1] = state(pane, sort, direction, owned, "1") end
            end
        end
    end
end

local function destination(value, action)
    local pane, order, direction, owned, dirty = parts(value)
    if action == "settings" then return state("S", order, direction, owned, dirty) end
    if action == "back" and pane == "S" then return state("W", order, direction, owned, "0") end
    if action == "take" and owned == "0" or action == "remove" and owned == "1" then
        return state(pane, order, direction, owned == "0" and "1" or "0", pane == "S" and "1" or "0")
    end
    if action == "duplicate" then return value end
    if action == "menu" and pane ~= "S" then return state(pane == "M" and "W" or "M", order, direction, owned, dirty) end
    if pane ~= "M" then return end
    if action == "dismiss" then return state("W", order, direction, owned, dirty) end
    if action == "direction" then return state("W", order, inverse[direction], owned, dirty) end
    local nextSort = sorts[action]
    if nextSort then
        return state("W", nextSort, nextSort == order and direction or defaults[nextSort], owned, dirty)
    end
end

local function rowOrder(order, direction, owned)
    if order == "I" and direction == "d" then return {tome, helm, band} end
    if order == "O" and direction == "a" and owned == "1" then return {helm, tome, band} end
    return {band, helm, tome}
end
local function rowContent(order, direction, owned)
    local rows = {}
    for _, id in ipairs(rowOrder(order, direction, owned)) do
        rows[#rows + 1] = id .. ":" .. (id == band and owned == "1" and "Bags" or "Missing")
    end
    return table.concat(rows, ",")
end
local function expected(value)
    local pane, order, direction, owned = parts(value)
    if pane == "S" then return "Settings/Back to Wishlist/" .. order .. "/" .. direction end
    return pane .. "/" .. order .. "/" .. direction .. "/" .. rowContent(order, direction, owned)
end

local function displayed()
    assert(#H.errors == 0 and not ui.failedRefresh, table.concat(H.errors, "\n"))
    assert(addon:GetSelection().tab == "Wishlist" and ui:GetFilters("By Slot").slots.Rings,
        "A Wishlist action changed the selected workspace or other saved filter")
    local view = ui:GetViewState("Wishlist")
    local order, direction = assert(sorts[view.sort]), assert(directions[view.sortDirection])
    if ui.settingsPanel and ui.settingsPanel:IsVisible() then
        assert(not ui.contentPanel:IsVisible() and not clickable(ui.sortDropdown.clickCover) and not menu:IsVisible())
        return "Settings/" .. ui.settingsBackButton.label:GetText() .. "/" .. order .. "/" .. direction
    end
    if not ui.contentPanel:IsVisible() then return "loading" end
    local header = ui.stickyColumnHeader
    if not header:IsVisible() and not ui.stickyHeaderMode and ui.emptyLabel:IsVisible()
        and ui.emptyLabel:GetText() == "Loading" then
        return "loading"
    end
    assert(header:IsVisible() and ui.stickyHeaderMode == "wishlist", "The visible Wishlist lost its header")
    local keys = {}
    for _, control in ipairs(header.columnButtons) do
        if control:IsVisible() then keys[#keys + 1] = control.columnKey end
    end
    assert(table.concat(keys, ",") == "item,priority,source,owned" and ui.resultCountText:GetText() == "3 results",
        "The visible Wishlist lost a column or saved row")
    assert(ui.sortDropdown.dropdownText == orderNames[order], "The displayed sort label disagreed with the selected sort")
    local rows, contents = bindRows()
    assert(#contents == 3)
    for _, row in ipairs(contents) do
        assert(row.wished and row.name == names[row.id] and wishlist[tostring(row.id)], "A row lost its identity")
    end
    local pane = "W"
    if menu:IsVisible() then
        pane = "M"
        assert(menu.dropdown == ui.sortDropdown and menu.numButtons == 9, "The displayed menu lost the Wishlist sort choices")
        for key, caption in pairs(orderNames) do
            local button = assert(options[optionKeys[key]])
            assert(clickable(button) and button:GetText() == caption and button.check:IsShown() == (order == key),
                "The sort menu did not identify the active choice")
        end
        assert(options.__asc.check:IsShown() == (direction == "a") and options.__desc.check:IsShown() == (direction ~= "a"))
    end
    return pane .. "/" .. order .. "/" .. direction .. "/" .. rows
end

local function verifySettled(value)
    local pane, _, _, owned, dirty = parts(value)
    assert(carriedBag.owner() == (owned == "1" and band or nil) and ui.currentOwned[band] == (owned == "1" and "bag" or nil),
        "The addon and the native bag did not confirm the same item")
    if pane == "S" then
        assert(ui.renderModel and (ui.renderModel.preparedOwned ~= ui.currentOwned) == (dirty == "1"),
            "The Settings snapshot disagreed with the known change in inventory")
    end
end

local function playerAction(before, action, target)
    if action == "settings" then
        chat("/bbl settings")
    elseif action == "dismiss" then
        assert(menu:IsVisible() == (target ~= nil))
        if target then mouseInput("LeftButton", false) end
    elseif action == "take" or action == "remove" or action == "duplicate" then
        if target then
            local _, _, _, owned = parts(target)
            carriedBag.set(owned == "1")
        end
    else
        local control
        if action == "menu" then control = ui.sortDropdown.clickCover
        elseif action == "back" then control = ui.settingsBackButton
        elseif menu:IsVisible() then
            control = menuChoice(ui.sortDropdown, function(key) return key == (action == "direction" and (ui:GetViewState().sortDirection == "asc" and "__desc" or "__asc") or action) end)
        end
        assert(clickable(control) == (target ~= nil), before .. "/" .. action .. " changed control availability")
        if target then click(control, menu:IsVisible() and "inside" or nil) end
    end
end

local function play(before, action, step, recording)
    assert(displayed() == expected(before), "The action began from the wrong visible state")
    verifySettled(before)
    local target = destination(before, action)
    local wanted = target or before
    local final = expected(wanted)
    local previousPane, previousSort, previousDirection, previousOwned, dirty = parts(before)
    local nextPane, nextSort, nextDirection = parts(wanted)
    local retained, allowPriorModel
    if target and previousPane == "S" and action == "back" and dirty == "1" then
        retained = "loading"
        allowPriorModel = true
    elseif target and (action == "take" or action == "remove") and previousPane ~= "S" then
        retained = expected(before)
        allowPriorModel = true
    elseif nextPane == "W" and (sorts[action] or action == "direction") and target then
        retained = "W/" .. nextSort .. "/" .. nextDirection .. "/"
            .. rowContent(previousSort, previousDirection, previousOwned)
        allowPriorModel = true
    end
    local originalModel, finalSeen = ui.renderModelSerial, false
    playerAction(before, action, target)
    local function sample(phase, first)
        local actual = displayed()
        local waiting = allowPriorModel and phase ~= "settled" and ui.renderModelSerial == originalModel
        local alternative = not finalSeen and (first or waiting) and retained
        assert(actual == final or actual == alternative,
            "Wishlist sort and ownership publication diverged at " .. before .. "/" .. action .. " "
                .. phase .. ": expected " .. final .. ", got " .. actual)
        finalSeen = finalSeen or actual == final
        if recording then
            local fields = {"publication", before, action, phase,
                alternative and alternative ~= final and ("one of " .. final .. "|" .. alternative) or final, actual}
            if step then fields[#fields + 1] = step end
            print(table.concat(fields, "\t"))
        end
    end
    H.now = H.now + 1 / 60
    H.tick()
    sample("first", true)
    local tick = H.tick
    H.tick = function()
        local active = tick()
        sample("intervening")
        return active
    end
    H.settle()
    H.tick = tick
    sample("settled")
    verifySettled(wanted)
    return wanted, target
end

local function routes(from)
    local found, queue, index = {[from] = {}}, {from}, 1
    while queue[index] do
        local source = queue[index]
        for _, action in ipairs(actions) do
            local target = destination(source, action)
            if target and not found[target] then
                found[target] = {unpack(found[source])}
                table.insert(found[target], action)
                queue[#queue + 1] = target
            end
        end
        index = index + 1
    end
    return found
end

click(ui.tabButtons.Wishlist)
H.settle()
click(ui.sortDropdown.clickCover, "inside")
click(assert(menuChoice(ui.sortDropdown, function(key) return key == "item" end)), "inside")
H.settle()
local current = state("W", "I", "a", "0", "0")
local function visit(target)
    for _, action in ipairs(assert(routes(current)[target])) do current = play(current, action) end
end
if origin == "focused" then
    -- Seed the owned draw before Settings hides it so the return can reject that stale row.
    for number, action in ipairs({"menu", "owned", "menu", "direction", "take", "settings", "remove", "back",
                              "settings", "take", "back", "duplicate", "settings", "back"}) do
        print(table.concat({"direct-start", current, action, number}, "\t"))
        current = play(current, action, nil, true)
    end
    print("Native Wishlist ownership and sort controls passed", build, current)
    return
end
for count, action in ipairs(actions) do
    visit(origin)
    print(table.concat({"direct-start", origin, action, count}, "\t"))
    local shown, target = play(origin, action, nil, true)
    print(table.concat({"model", "direct", origin, action, target or "unavailable", shown}, "\t"))
    current = shown
end
visit(origin)
dofile("tests/forever_transition_walk.lua")(origin, states, routes, function(before, action, step)
    return play(before, action, step, true)
end)
