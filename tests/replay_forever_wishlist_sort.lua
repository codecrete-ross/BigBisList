-- Exercise Wishlist sort choices, headings and Settings through the pinned controls.
local runtime, pin, build, origin = assert(arg[1]), assert(arg[2]), assert(arg[3]), assert(arg[4])
io.stdout:setvbuf("line")
local H = dofile("tests/lua_ui_harness.lua")
local source = pin .. "/Interface/AddOns/"
local menu, options, mouse, menuChoice = dofile("tests/lua_dropdown_client.lua")(
    source .. "Blizzard_SharedXML/Mainline/UIDropDownMenu.lua",
    source .. "Blizzard_Game/Mainline/EventImplementation.lua")
local gear = dofile("tests/fixtures/forever_ret59_gear.lua")
local items = { [18718] = "Grand Crusader's Helm", [22334] = "Band of Mending", [22253] = "Tome of the Lost",
    [12640] = "Lionheart Helm" }
for id, text in pairs(items) do H.itemNames[id] = text end
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
GetInventoryItemID = function(_, slot) return gear.equipment[slot] and gear.equipment[slot].id end
GetInventoryItemLink = function(_, slot) return gear.equipment[slot] and gear.equipment[slot].link end
local function bagItem(bag, slot) if bag == 0 and slot == 1 then return 22334 end end
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end,
    GetContainerItemID = bagItem,
    GetContainerItemLink = function(bag, slot) if bagItem(bag, slot) then return "item:22334" end end,
    GetContainerItemInfo = function(bag, slot)
        if bagItem(bag, slot) then return {itemID = 22334, hyperlink = "item:22334", stackCount = 1} end
    end,
}
local ui = H.loadForeverPackage(runtime)
local addon = BigBiSList
H.usePaladinReferenceTalents("Protection")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Protection", "PR", "By Slot")
local char = addon:GetCharacterDB()
for id in pairs(items) do char.wishlist[tostring(id)] = true end
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 1260, 740, false
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
local chat = dofile("tests/forever_native_chat.lua")(pin)
chat("/bbl")
H.settle()
local function ready(control) return control and control:IsVisible() and control:IsEnabled() or false end
local function click(control, inside)
    assert(ready(control), "The player control is unavailable")
    mouse("LeftButton", inside == true)
    control:Click("LeftButton")
end
click(ui.tabButtons.Wishlist)
H.settle()
local view = ui:GetViewState("Wishlist")
local choices = {"priority", "item", "slot", "source", "location", "owned", "best_upgrade"}
local labels = {priority = "Pursuit priority", item = "Item name", slot = "Slot", source = "Source",
    location = "Location", owned = "Owned", best_upgrade = "Best upgrade"}
local defaults = {priority = "asc", item = "asc", slot = "asc", source = "asc", location = "asc", owned = "desc", best_upgrade = "desc"}
local opposite = {asc = "desc", desc = "asc"}
local heading = {itemHeading = "item", sourceHeading = "source", ownedHeading = "owned"}
local actions = {"menu", "dismiss", "settings", "back", "direction", "itemHeading", "sourceHeading", "ownedHeading", unpack(choices)}
local states = {}
local function state(pane, sort, direction) return pane .. "/" .. sort .. "/" .. direction end
local function parts(value) return value:match("^(%u)/([%l_]+)/(%l+)$") end
for _, pane in ipairs({"W", "M", "S"}) do
    for _, sort in ipairs(choices) do
        for _, direction in ipairs({"asc", "desc"}) do states[#states + 1] = state(pane, sort, direction) end
    end
end

-- Name, slot, source and acquisition location come from the four item records.
-- Tied slot, source and ownership values keep alphabetical order. The saved
-- Protection collection's pursuit order lists missing items before the owned
-- Band. Protection lists the Grand Crusader's Helm, Retribution lists
-- Lionheart and no Paladin Guide lists the Tome. No confirmed upgrades.
local listed = {}
for spec, phases in pairs(BigBiSListData.published_gear.profiles.Paladin) do
    for _, claims in pairs(phases.PR) do
        for _, claim in ipairs(claims) do
            if items[claim.item] then listed[spec .. claim.item] = true end
            assert(claim.item ~= 22253, "Review the Tome's newly published relevance")
        end
    end
end
assert(listed.Protection18718 and listed.Retribution12640 and not listed.Protection12640)
local orders = {
    priority = {asc = "18718,12640,22253,22334", desc = "22334,22253,12640,18718"},
    item = {asc = "22334,18718,12640,22253", desc = "22253,12640,18718,22334"},
    slot = {asc = "18718,12640,22334,22253", desc = "22253,22334,18718,12640"},
    source = {asc = "12640,22334,18718,22253", desc = "22334,18718,22253,12640"},
    location = {asc = "12640,18718,22253,22334", desc = "22334,22253,18718,12640"},
    owned = {asc = "18718,12640,22253,22334", desc = "22334,18718,12640,22253"},
    best_upgrade = {asc = "18718,12640,22253,22334", desc = "18718,12640,22253,22334"},
}
local function destination(before, action)
    local pane, sort, direction = parts(before)
    if action == "settings" then return state("S", sort, direction) end
    if action == "back" and pane == "S" then return state("W", sort, direction) end
    if pane == "S" then return end
    if action == "menu" then return state(pane == "M" and "W" or "M", sort, direction) end
    if heading[action] then
        local key = heading[action]
        return state("W", key, sort == key and opposite[direction] or defaults[key])
    end
    if pane ~= "M" then return end
    if action == "dismiss" then return state("W", sort, direction) end
    if action == "direction" then return state("W", sort, opposite[direction]) end
    if labels[action] then return state("W", action, sort == action and direction or defaults[action]) end
end

local function publication(value, firstOrder)
    local pane, sort, direction = parts(value)
    local settings = pane == "S"
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    assert(addon:GetSelection().tab == "Wishlist", "Sort and Settings changed the saved selection")
    assert(view.sort == sort and view.sortDirection == direction and not view.availableNow,
        "Wishlist sort did not retain its selected value and direction")
    for marker in pairs(char.wishlist) do assert(items[tonumber(marker)], "Wishlist sort changed saved membership") end
    local settingsDrawn = ui.settingsPanel and ui.settingsPanel:IsVisible() or false
    assert(settingsDrawn == settings and ui.contentRegion:IsVisible() ~= settings
        and menu:IsVisible() == (pane == "M"), "Wishlist drew the wrong pane")
    if settings then
        assert(ui.settingsBackButton.label:GetText() == "Back to Wishlist" and not ready(ui.sortDropdown.clickCover),
            "Settings lost the named Wishlist return")
        return "Settings/Back to Wishlist/" .. sort .. "/" .. direction
    end
    assert(ui.sortDropdown.dropdownText == labels[sort] and ui.resultCountText:GetText() == "4 results"
        and ui.stickyHeaderMode == "wishlist" and ui.stickyColumnHeader:IsVisible(),
        "A Wishlist sort publication lost its label, count, or columns")
    local rows, headers = {}, {}
    for _, control in ipairs(ui.stickyColumnHeader.columnButtons) do
        if control:IsVisible() then headers[#headers + 1] = control.columnKey end
    end
    assert(table.concat(headers, ",") == "item,priority,source,owned", "A Wishlist sort changed the drawn columns")
    for _, row in ipairs(ui.activeRenderFrames or {}) do
        local data = row.boundData
        if row:IsVisible() and data and ui:IsCurrentRenderFrame(row) then
            local expected = items[data.item_id]
            assert(expected and row.boundMode == "wishlist" and row.actionButton.selected and char.wishlist[tostring(data.item_id)]
                and (row.nameText.fullText or row.nameText:GetText()) == expected and ready(row.iconButton),
                "A Wishlist sort lost the identified saved row")
            local owned = row.cells.owned and row.cells.owned.fullText
            assert(owned == (data.item_id == 22334 and "Bags" or "Missing"), "Wishlist sort changed a row's ownership display")
            rows[#rows + 1] = {id = data.item_id, top = -select(5, row:GetPoint())}
        end
    end
    table.sort(rows, function(left, right) return left.top < right.top end)
    local ids = {}
    for _, row in ipairs(rows) do ids[#ids + 1] = row.id end
    local displayed = table.concat(ids, ",")
    local wanted = orders[sort][direction]
    assert(displayed == wanted or displayed == firstOrder,
        ("Wishlist sorted rows disagree with the chosen order: %s expected %s or %s, observed %s"):format(
            value, wanted, tostring(firstOrder), displayed))
    if pane == "M" then
        assert(menu.dropdown == ui.sortDropdown and menu.numButtons == #choices + 2,
            "The displayed native menu is missing a Wishlist sort choice")
        for _, choice in ipairs(choices) do
            local button = assert(options[choice])
            assert(ready(button) and button:GetText() == labels[choice] and button.check:IsShown() == (sort == choice),
                "The native menu lost the checked sort choice")
        end
        assert(options.__asc.check:IsShown() == (direction == "asc") and options.__desc.check:IsShown() == (direction ~= "asc"),
            "The native menu lost the direction choice")
    end
    return value .. ":" .. displayed
end

local function expectedDisplay(value)
    local pane, sort, direction = parts(value)
    if pane == "S" then return "Settings/Back to Wishlist/" .. sort .. "/" .. direction end
    return value .. ":" .. orders[sort][direction]
end

local function controlFor(action)
    if action == "menu" then return ui.sortDropdown.clickCover end
    if action == "back" then return ui.settingsBackButton end
    local key = heading[action]
    if key then
        for _, button in ipairs(ui.stickyColumnHeader.columnButtons) do
            if button.columnKey == key and button.sortable then return button end
        end
        return
    end
    if not menu:IsVisible() then return end
    return menuChoice(ui.sortDropdown, function(value) return value == (action == "direction" and (ui:GetViewState().sortDirection == "asc" and "__desc" or "__asc") or action) end)
end

local function perform(before, action, step, recording)
    publication(before)
    local target = destination(before, action)
    if action == "settings" then
        chat("/bbl settings")
    elseif action == "dismiss" then
        assert(menu:IsVisible() == (target ~= nil))
        if target then mouse("LeftButton", false) end
    else
        local control = controlFor(action)
        assert(ready(control) == (target ~= nil), before .. "/" .. action .. " changed player control availability")
        if target then click(control, menu:IsVisible() and not heading[action]) end
    end
    local wanted = target or before
    local expected = expectedDisplay(wanted)
    local previousPane, previousSort, previousDirection = parts(before)
    local nextPane, nextSort, nextDirection = parts(wanted)
    local previousOrder = orders[previousSort][previousDirection]
    local mayRetain = previousPane ~= "S" and nextPane ~= "S" and previousOrder ~= orders[nextSort][nextDirection]
    local function emit(phase, acceptable, observed)
        if not recording then return end
        local fields = {"publication", before, action, phase, acceptable, observed}
        if step then fields[#fields + 1] = step end
        print(table.concat(fields, "\t"))
    end
    local frame, tick = 0, H.tick
    H.tick = function()
        local active = tick()
        frame = frame + 1
        local allowRetained = frame == 1 and mayRetain
        local acceptable = allowRetained and "one of " .. expected .. "|" .. wanted .. ":" .. previousOrder or expected
        emit(frame == 1 and "first" or "intervening", acceptable, publication(wanted, allowRetained and previousOrder or nil))
        return active
    end
    H.now = H.now + 1/60
    H.settle()
    H.tick = tick
    assert(frame >= 1)
    emit("settled", expected, publication(wanted))
    return wanted, target
end

local function routes(start)
    local found, queue = {[start] = {}}, {start}
    local index = 1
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

local current = state("W", "priority", "asc")
local function go(target)
    for _, action in ipairs(assert(routes(current)[target])) do current = perform(current, action) end
end
for number, action in ipairs(actions) do
    go(origin)
    print(table.concat({"direct-start", origin, action, number}, "\t"))
    local shown, target = perform(origin, action, nil, true)
    print(table.concat({"model", "direct", origin, action, target or "unavailable", shown}, "\t"))
    current = shown
end
go(origin)
dofile("tests/forever_transition_walk.lua")(origin, states, routes, function(before, action, step)
    return perform(before, action, step, true)
end)
