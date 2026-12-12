-- Replay exact Wishlist and By Slot controls against a separately provided oracle.
local runtime, pin, build, model, origin, pilot = arg[1], arg[2], arg[3], arg[4], arg[5], arg[6]
local simulateFailure = arg[7] == "failed-request"
assert(runtime and pin and build and model and origin)
io.stdout:setvbuf("line")
local H = dofile("tests/lua_ui_harness.lua")
local src = pin .. "/Interface/AddOns/"
local template = assert(io.open(src .. "Blizzard_SharedXML/Mainline/UIDropDownMenuTemplates.xml"))
assert(template:read("*a"):match("<OnClick>%s*UIDropDownMenuButton_OnClick%(self, button, down%);%s*</OnClick>"))
template:close()
local mouseEvent
local declaration = assert(loadfile(src .. "Blizzard_APIDocumentationGenerated/SystemDocumentation.lua"))
setfenv(declaration, {APIDocumentation = {AddDocumentationTable = function(_, system)
    for _, event in ipairs(system.Events) do
        if event.LiteralName == "GLOBAL_MOUSE_DOWN" then mouseEvent = event end
    end
end}, ipairs = ipairs})
declaration()
assert(mouseEvent and mouseEvent.SynchronousEvent and #mouseEvent.Payload == 1
    and mouseEvent.Payload[1].Name == "button" and mouseEvent.Payload[1].Type == "cstring"
    and mouseEvent.Payload[1].Nilable == false, "The pinned native mouse event changed")
local itemApi
local itemDeclaration = assert(loadfile(src .. "Blizzard_APIDocumentationGenerated/ItemDocumentation.lua"))
setfenv(itemDeclaration, {APIDocumentation = {AddDocumentationTable = function(_, system) itemApi = system end}})
itemDeclaration()
local expectedReturns = { GetItemIconByID = "fileID", GetItemQualityByID = "ItemQuality" }
for _, declaration in ipairs(itemApi.Functions) do
    local expected = expectedReturns[declaration.Name]
    if expected then
        assert(#declaration.Arguments == 1 and declaration.Arguments[1].Type == "ItemInfo"
            and declaration.Arguments[1].Nilable == false and declaration.SecretArguments == "AllowedWhenUntainted"
            and #declaration.Returns == 1 and declaration.Returns[1].Type == expected
            and declaration.Returns[1].Nilable, "The pinned item appearance declaration changed")
        expectedReturns[declaration.Name] = nil
    end
end
assert(not next(expectedReturns), "Missing pinned item appearance declaration")
local dropMenu, options, mouse = dofile("tests/lua_dropdown_client.lua")(
    src .. "Blizzard_SharedXML/Mainline/UIDropDownMenu.lua", src .. "Blizzard_Game/Mainline/EventImplementation.lua")
local gear = dofile("tests/fixtures/forever_ret59_gear.lua")
local itemNames = {[22334] = "Band of Mending", [12640] = "Lionheart Helm", [22253] = "Tome of the Lost"}
local acquisition = {[22334] = {"Grand Crusader Dathrohan", "Stratholme"},
    [12640] = {"Blacksmithing 300", "Plans: Lionheart Helm"},
    [22253] = {"General Drakkisath", "Upper Blackrock Spire"}}
local itemQualities = {[22334] = 3, [12640] = 4, [22253] = 3}
local colors = {[3] = {0, .44, .87}, [4] = {.64, .21, .93}}
for id, name in pairs(itemNames) do H.itemNames[id] = name end
local baseItemInfo = GetItemInfo
local function itemId(query) return tonumber(query) or tonumber(tostring(query):match("item:(%d+)")) end
GetItemInfo = function(query)
    local name, link, quality, level, required, family, subfamily, count, slot, icon, price = baseItemInfo(query)
    return name, link, itemQualities[itemId(query)] or quality, level, required, family, subfamily, count, slot, icon, price
end
GetItemQualityColor = function(quality) return unpack(colors[quality] or {.9, .9, .9}) end
C_Item = {
    GetItemIconByID = function(query) local id = itemId(query); if id then return 100000 + id end end,
    GetItemQualityByID = function(query) return itemQualities[itemId(query)] end,
}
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
for id in pairs(itemNames) do char.wishlist[tostring(id)] = true end
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 1260, 740, false
local listView = ui:GetViewState("By Slot")
listView.groupBy, listView.sort, listView.sortDirection, listView.availableNow = "slot", "stat_rank", "asc", false
local listFilters = ui:GetFilters("By Slot")
listFilters.search, listFilters.searchText = "Band of Mending", "Band of Mending"
local wishlistView = ui:GetViewState("Wishlist")
wishlistView.groupBy, wishlistView.sort, wishlistView.sortDirection = "none", "item", "asc"
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
local chat = dofile("tests/forever_native_chat.lua")(pin)
local function ready(control) return control and control:IsVisible() and control:IsEnabled() or false end
local function click(control, withinMenu)
    assert(ready(control), "The actual player control is unavailable")
    mouse("LeftButton", withinMenu == true)
    control:Click("LeftButton")
end
chat("/bbl")
H.settle()
click(ui.tabButtons.Wishlist)
H.settle()

local edges, states, actions, knownActions, settled = {}, {}, {}, {}, {}
for line in io.lines(model) do
    local source, action, target, display, pending = line:match("^([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)$")
    assert(source and action and target and display and pending, "Incomplete facet oracle")
    if not edges[source] then
        states[#states + 1] = source
        edges[source] = {}
    end
    if not knownActions[action] then
        actions[#actions + 1], knownActions[action] = action, true
    end
    local destination = target == "-" and source or target
    edges[source][action] = {target = target ~= "-" and target or nil, display = display, pending = pending ~= "-" and pending or nil}
    assert(not settled[destination] or settled[destination] == display)
    settled[destination] = display
end

local labels = {removeCrafted = "Source: Crafted", removeZone = "Zone: Stratholme"}
local function chips()
    local buttons = {}
    for _, chip in pairs(ui.fixedActiveFilterBar and ui.fixedActiveFilterBar.chipButtons or {}) do
        if ready(chip.clear) then buttons[chip.chipLabel] = chip.clear end
    end
    return buttons
end
local function emptyAction(label)
    for _, button in ipairs(ui.emptyActions or {}) do
        if ready(button) and button.label:GetText() == label then return button end
    end
end
local function shownRows(mode)
    local ordered = {}
    for _, row in ipairs(ui.activeRenderFrames or {}) do
        local data, entry = row.boundData, row.__bigBisBoundRenderEntry
        if row:IsVisible() and data then
            local name, id = row.nameText.fullText or row.nameText:GetText(), data.item_id
            local expectedColor, actualColor = colors[itemQualities[id]], row.nameText.textColor or {}
            assert(ui:IsCurrentRenderFrame(row) and entry and entry.data.item_id == id and itemNames[id] == name
                and row.boundMode == mode and ready(row.iconButton) and row.iconButton.icon:GetTexture() == 100000 + id
                and expectedColor and actualColor[1] == expectedColor[1] and actualColor[2] == expectedColor[2]
                and actualColor[3] == expectedColor[3],
                "The displayed list has a retired, unidentified or missing-icon row: " .. tostring(id))
            if mode == "wishlist" then
                local cell = row.cells.acquisition or row.cells.source
                assert(cell and cell:IsVisible() and type(cell.fullText) == "string" and cell.fullText ~= "",
                    "Wishlist lost the acquisition cell")
                for _, term in ipairs(acquisition[id]) do
                    assert(cell.fullText:find(term, 1, true), "Wishlist acquisition lost " .. term .. " in " .. cell.fullText)
                end
                assert(row.actionButton.selected and row.cells.owned.fullText == (id == 22334 and "Bags" or "Missing"),
                    "Wishlist changed a saved row's star or ownership")
            end
            ordered[#ordered + 1] = {id = id, top = entry.top}
        end
    end
    table.sort(ordered, function(left, right) return left.top < right.top end)
    local ids = {}
    for _, row in ipairs(ordered) do ids[#ids + 1] = row.id end
    return table.concat(ids, ",")
end

local function observe()
    local simulatedError = simulateFailure and #H.errors == 1 and H.errors[1]:find("Controlled Wishlist request failure", 1, true)
    assert(#H.errors == 0 or simulatedError, table.concat(H.errors, "\n"))
    local filters, selection = ui:GetFilters("Wishlist"), addon:GetSelection()
    local crafted, strath = filters.sourceTypes.crafted == true, filters.zones.Stratholme == true
    local flags = (crafted and "1" or "0") .. (strath and "1" or "0")
    assert(selection.class == "Paladin" and selection.spec == "Protection" and selection.phase == "PR"
        and wishlistView.groupBy == "none" and wishlistView.sort == "item" and wishlistView.sortDirection == "asc"
        and listView.groupBy == "slot" and listView.sort == "stat_rank" and listView.sortDirection == "asc"
        and listFilters.searchText == "Band of Mending" and not next(listFilters.sourceTypes) and not next(listFilters.zones),
        "Wishlist changed the saved sort, grouping or independent By Slot filters")
    local starred = 0
    for key in pairs(char.wishlist) do
        assert(itemNames[tonumber(key)], "Unexpected saved item")
        starred = starred + 1
    end
    assert(starred == 3, "A temporary filter changed the starred collection")
    local wishlist, drawer = selection.tab == "Wishlist", ui.filterDrawerOpen == true
    assert(wishlist or selection.tab == "By Slot", "Unexpected persisted workspace tab")
    if ui.settingsPanel and ui.settingsPanel:IsVisible() then
        local pane = wishlist and (drawer and "D" or "A") or (drawer and "U" or "T")
        assert(not dropMenu:IsVisible() and not ui.contentRegion:IsVisible() and not ui.tabBar:IsVisible(),
            "Settings retained a visible workspace control or menu")
        assert(ready(ui.settingsBackButton), "Settings does not expose its return")
        return pane .. flags .. ":Settings:" .. ui.settingsBackButton.label:GetText()
    end
    local visibleDrawer = ui.filterDrawer and ui.filterDrawer:IsVisible() or false
    assert(visibleDrawer == drawer and ui.contentRegion:IsVisible(), "An active workspace has the wrong drawer visibility")
    local pane = wishlist and (drawer and "F" or "W") or (drawer and "K" or "B")
    if dropMenu:IsVisible() then
        assert(wishlist and drawer, "A native Wishlist menu survived outside its drawer")
        if dropMenu.dropdown == ui.sourceDropdown then
            pane = "S"
            assert(ready(options.crafted) ~= strath and (not options.crafted or options.crafted.check:IsShown() == crafted),
                "The native source chooser has the wrong Crafted availability or check")
        else
            pane = "Z"
            assert(dropMenu.dropdown == ui.zoneDropdown and ready(options.Stratholme) ~= crafted
                and (not options.Stratholme or options.Stratholme.check:IsShown() == strath),
                "The native zone chooser has the wrong Stratholme availability or check")
        end
    end
    local state = pane .. flags
    local chip = chips()
    assert(ready(chip[labels.removeCrafted]) == (wishlist and crafted)
        and ready(chip[labels.removeZone]) == (wishlist and strath), "Visible chips do not match the active facets")
    if wishlist and drawer then
        assert(ui.sourceDropdown.dropdownText == (crafted and "Sources: Crafted" or "All sources")
            and ui.zoneDropdown.dropdownText == (strath and "Zones: Stratholme" or "All zones"),
            "The Wishlist controls show previous facets")
    end
    local mode = wishlist and "wishlist" or "phase"
    local status = ui.resultCountText:GetText()
    if wishlist and ui.emptyLabel:IsVisible() then
        assert(ui.stickyHeaderMode == nil and not ui.stickyColumnHeader:IsVisible() and shownRows(mode) == ""
            and ready(emptyAction("Browse items")) and ready(emptyAction("Clear filters")) and status == "0 results",
            "The visible Wishlist empty state lost its correct actions")
        return state .. ":empty:" .. ui.emptyLabel:GetText()
    end
    assert(ui.stickyHeaderMode == mode and ui.stickyColumnHeader:IsVisible(), "The list lost its active workspace header")
    local ids = shownRows(mode)
    if status == "Finishing display" then
        assert(ids == "", "Finishing display exposed rows from the previous filter")
        return state .. ":" .. mode .. ":" .. status
    end
    if wishlist then
        local columns = {}
        for _, control in ipairs(ui.stickyColumnHeader.columnButtons) do
            if control:IsVisible() then columns[#columns + 1] = control.columnKey end
        end
        local _, commas = ids:gsub(",", "")
        local count = commas + 1
        assert(table.concat(columns, ",") == "item,priority,source,owned"
            and status == count .. (count == 1 and " result" or " results"),
            "The Wishlist display lost its columns or result count")
    end
    return state .. ":" .. mode .. ":" .. ids
end

local function controlFor(state, action)
    local pane = state:sub(1, 1)
    if action == "back" then return ui.settingsBackButton end
    if action == "drawer" then return ui.filterToggleButton end
    if action == "otherTab" then return ui.tabButtons[(pane == "B" or pane == "K") and "Wishlist" or "By Slot"] end
    if pane == "B" or pane == "K" then return end -- Only Wishlist's facet controls are modeled.
    if action == "source" then return ui.sourceDropdown and ui.sourceDropdown.clickCover end
    if action == "zone" then return ui.zoneDropdown and ui.zoneDropdown.clickCover end
    if action == "clearAll" then return ui.fixedActiveFilterBar and ui.fixedActiveFilterBar.clearButton end
    if action == "emptyClear" then return emptyAction("Clear filters") end
    if action == "browse" then return emptyAction("Browse items") end
    if labels[action] then return chips()[labels[action]] end
    if dropMenu:IsVisible() and dropMenu.dropdown == ui.sourceDropdown then
        if action == "crafted" then return options.crafted end
        if action == "clearSource" then return options.__clear end
    elseif dropMenu:IsVisible() and dropMenu.dropdown == ui.zoneDropdown then
        if action == "stratholme" then return options.Stratholme end
        if action == "clearZone" then return options.__clear end
    end
end

local onPublication
local publishGuidePage, renderEmpty = ui.PublishGuidePage, ui.RenderEmpty
function ui:PublishGuidePage(page)
    publishGuidePage(self, page)
    if onPublication and self.guideDisplay == page then onPublication() end
end
function ui:RenderEmpty(message)
    renderEmpty(self, message)
    if onPublication and self.contentRegion:IsVisible() then onPublication() end
end

local function perform(before, action, step, recording)
    assert(observe() == settled[before], "Starting display differs from the model at " .. before)
    local edge = assert(edges[before][action])
    local pending = edge.target ~= before and edge.target and edge.pending or nil
    local failure = simulateFailure and before == "S00" and action == "crafted"
    local display = failure and "S10:empty:Unavailable" or edge.display
    local published = false
    local function emit(stage, allowPending)
        local actual = observe()
        allowPending = allowPending and not published
        local expected = allowPending and pending and "one of " .. display .. "|" .. pending or display
        assert(actual == display or allowPending and actual == pending,
            before .. " " .. action .. " " .. stage .. " expected " .. expected .. ", observed " .. actual)
        if recording then
            local fields = {"publication", before, action, stage, expected, actual}
            if step then fields[#fields + 1] = step end
            print(table.concat(fields, "\t"))
        end
        published = actual == display
    end
    onPublication = function() emit("workspace", false) end
    if action == "settings" then
        chat("/bbl settings")
    elseif action == "outside" then
        assert(dropMenu:IsVisible() == (edge.target ~= nil))
        if edge.target then mouse("LeftButton", false) end
    else
        local control = controlFor(before, action)
        assert(ready(control) == (edge.target ~= nil), before .. " " .. action .. " has unexpected availability")
        if edge.target then
            local withinMenu = action == "crafted" or action == "stratholme" or action == "clearSource" or action == "clearZone"
                or action == "source" or action == "zone"
            click(control, withinMenu and dropMenu:IsVisible())
        end
    end
    local frame, tick = 0, H.tick
    H.tick = function()
        local active = tick()
        frame = frame + 1
        emit(frame == 1 and "first" or "intervening", true)
        return active
    end
    H.now = H.now + 1/60
    H.settle()
    H.tick = tick
    onPublication = nil
    emit("settled", false)
    if failure then
        assert(#H.errors == 1 and ui.statusText:GetText() == "Gear could not be refreshed.",
            "The failed Wishlist request lost its status")
        settled[edge.target] = display
    elseif simulateFailure and action == "clearSource" then
        assert(ui.statusText:GetText() ~= "Gear could not be refreshed.", "The new Wishlist request inherited the prior failure")
    end
    return edge.target or before, edge.target
end

local function paths(from)
    local found, queue, index = {[from] = {}}, {from}, 1
    while queue[index] do
        local state = queue[index]
        for _, action in ipairs(actions) do
            local target = edges[state][action].target
            if target and not found[target] then
                local path = {unpack(found[state])}
                path[#path + 1] = action
                found[target], queue[#queue + 1] = path, target
            end
        end
        index = index + 1
    end
    return found
end

local current = "W00"
local function go(target)
    for _, action in ipairs(assert(paths(current)[target], "Origin is unreachable: " .. target)) do
        current = perform(current, action)
    end
end
if pilot then
    go(origin)
    for action in pilot:gmatch("[^,]+") do current = perform(current, action, nil, true) end
    return
end
for number, action in ipairs(actions) do
    go(origin)
    print(table.concat({"direct-start", origin, action, number}, "\t"))
    local shown, target = perform(origin, action, nil, true)
    print(table.concat({"model", "direct", origin, action, target or "unavailable", shown}, "\t"))
    current = shown
end
go(origin)
dofile("tests/forever_transition_walk.lua")(origin, states, paths, function(before, action, step)
    return perform(before, action, step, true)
end)
