-- Exercise the By Slot filter drawer, native menus, and visible filter chips.
local root, start, build, pinned = assert(arg[1]), assert(arg[2]), assert(arg[3]), arg[4]
io.stdout:setvbuf("line")
local H = dofile("tests/lua_ui_harness.lua")
local facts = dofile("tests/fixtures/forever_ret_pre_raid_facets.lua")


-- These native XML and event declarations bind the two Lua callers in this replay.
if arg[6] and arg[6] ~= "-" then
    local template, declaration = arg[6], assert(arg[7])
    local file = assert(io.open(template))
    local xml = file:read("*a")
    file:close()
    assert(xml:match("<OnClick>%s*UIDropDownMenuButton_OnClick%(self, button, down%);%s*</OnClick>"),
        "The native facet button no longer uses the reviewed OnClick")
    local mouseDown
    local read = assert(loadfile(declaration))
    setfenv(read, {APIDocumentation = {AddDocumentationTable = function(_, system)
        for _, event in ipairs(system.Events) do
            if event.LiteralName == "GLOBAL_MOUSE_DOWN" then mouseDown = event end
        end
    end}, ipairs = ipairs})
    read()
    local payload = assert(mouseDown).Payload
    assert(mouseDown.SynchronousEvent and #payload == 1 and payload[1].Name == "button"
        and payload[1].Type == "cstring" and payload[1].Nilable == false,
        "The native facet dismiss event changed its declared button")
end
local list, options, mouseInput = dofile("tests/lua_dropdown_client.lua")(pinned, arg[5])
hooksecurefunc = function() end
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 56 end
local ui = H.loadForeverPackage(root)
local addon = BigBiSList
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
-- This archived route includes packaged alternatives.
addon:GetCharacterDB().recommendationSources = {PR="combined"}
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 1060, 790, false
local view = ui:GetViewState("By Slot")
view.groupBy, view.sort, view.sortDirection, view.availableNow = "slot", "stat_rank", "asc", false
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
SlashCmdList.BIGBISLIST("")
H.settle()

local actions = {"drawer", "source", "zone", "outside", "crafted", "dungeon", "spire",
    "clearSource", "clearZone", "removeCrafted", "removeDungeon", "removeZone", "clearAll", "drawerClear"}
local states, expectedItems, expectedRanks = {}, {}, {}
local function member(ids)
    local answer = {}
    for _, id in ipairs(ids) do answer[id] = true end
    return answer
end
local craftedItems, dungeonItems, zoneItems = member(facts.crafted), member(facts.dungeon), member(facts.spire)
for flag = 0, 7 do
    local c, d, z = flag >= 4, flag % 4 >= 2, flag % 2 == 1
    local flags = (c and "1" or "0") .. (d and "1" or "0") .. (z and "1" or "0")
    local rows = {}
    for _, item in ipairs(facts.ordered) do
        if ((not c and not d) or (c and craftedItems[item]) or (d and dungeonItems[item]))
            and (not z or zoneItems[item]) then rows[#rows + 1] = item end
    end
    expectedItems[flags], expectedRanks[flags] = table.concat(rows, ","), {}
    for rank, id in ipairs(rows) do
        assert(not expectedRanks[flags][id], "The independent fixture repeats an item identity")
        expectedRanks[flags][id] = rank
    end
    for _, panel in ipairs({"C", "D", "S", "Z"}) do states[#states + 1] = panel .. flags end
end

local function expected(state, action)
    local drawer, c, d, z = state:match("(.)(.)(.)(.)")
    if action == "drawer" then
        drawer = drawer == "C" and "D" or "C"
    elseif action == "source" and drawer ~= "C" then
        drawer = drawer == "S" and "D" or "S"
    elseif action == "zone" and drawer ~= "C" then
        drawer = drawer == "Z" and "D" or "Z"
    elseif action == "outside" and (drawer == "S" or drawer == "Z") then
        drawer = "D"
    elseif action == "crafted" and drawer == "S" then
        c = c == "1" and "0" or "1"
    elseif action == "dungeon" and drawer == "S" then
        d = d == "1" and "0" or "1"
    elseif action == "spire" and drawer == "Z" then
        z = z == "1" and "0" or "1"
    elseif action == "clearSource" and drawer == "S" then
        c, d = "0", "0"
    elseif action == "clearZone" and drawer == "Z" then
        z = "0"
    elseif action == "removeCrafted" and c == "1" then
        drawer, c = drawer == "C" and "C" or "D", "0"
    elseif action == "removeDungeon" and d == "1" then
        drawer, d = drawer == "C" and "C" or "D", "0"
    elseif action == "removeZone" and z == "1" then
        drawer, z = drawer == "C" and "C" or "D", "0"
    elseif (action == "clearAll" and state:sub(2) ~= "000") or (action == "drawerClear" and drawer ~= "C") then
        return "C000"
    else
        return
    end
    return drawer .. c .. d .. z
end

local function ready(frame) return frame and frame:IsVisible() and frame:IsEnabled() or false end
local function checkTable(flags)
    local model = assert(ui.renderModel, "By Slot has no table to publish")
    local rows, sections, columns = {}, {}, {}
    ui:VisitListEntries(model, 0, math.huge, function(entry)
        if entry.kind == "row" then rows[#rows + 1] = entry.data.item_id end
        if entry.kind == "section" then sections[#sections + 1] = entry.title end
    end)
    for _, button in ipairs(ui.stickyColumnHeader.columnButtons) do
        local label = button.label:GetText()
        if button:IsVisible() and label and label ~= "" then columns[#columns + 1] = label end
    end
    local wanted = table.concat({"bisList", "phase", "true", facts.columns, facts.headings, expectedItems[flags]}, "|")
    local observed = table.concat({model.viewKey, tostring(ui.stickyHeaderMode), tostring(model.complete),
        table.concat(columns, "|"), table.concat(sections, "|"), table.concat(rows, ",")}, "|")
    assert(observed == wanted, "Source and zone filters published wrong By Slot rows or columns: " .. flags
        .. "\nexpected " .. wanted .. "\nobserved " .. observed)
    assert(model.rowCount == #rows)
    return wanted, observed
end

local chipLabels = {removeCrafted = "Source: Crafted", removeDungeon = "Source: Dungeon drops",
    removeZone = "Zone: Blackrock Spire"}
local function chips()
    local buttons = {}
    for _, chip in pairs(ui.fixedActiveFilterBar and ui.fixedActiveFilterBar.chipButtons or {}) do
        if ready(chip.clear) then buttons[chip.chipLabel] = chip.clear end
    end
    return buttons
end
local function observe()
    local filters = ui:GetFilters()
    local selection = addon:GetCharacterDB().selection
    assert(selection.class == "Paladin" and selection.spec == "Retribution" and selection.tab == "By Slot" and selection.phase == "PR"
        and view.groupBy == "slot" and view.sort == "stat_rank" and view.sortDirection == "asc" and not view.availableNow)
    local crafted, dungeon, spire = filters.sourceTypes.crafted, filters.sourceTypes.dungeon_drop, filters.zones["Blackrock Spire"]
    local flags = (crafted and "1" or "0") .. (dungeon and "1" or "0") .. (spire and "1" or "0")
    local expectedSource = crafted and (dungeon and "Sources: 2" or "Sources: Crafted")
        or dungeon and "Sources: Dungeon drops" or "All sources"
    local expectedZone = spire and "Zones: Blackrock Spire" or "All zones"
    local open = ui.filterDrawer and ui.filterDrawer:IsVisible()
    if open then
        assert(ui.sourceDropdown.dropdownText == expectedSource and ui.zoneDropdown.dropdownText == expectedZone)
    end
    local panel = open and "D" or "C"
    if list:IsShown() then
        assert(open, "A dropdown stayed open after the drawer closed")
        panel = list.dropdown == ui.sourceDropdown and "S" or "Z"
        assert(panel == "S" or list.dropdown == ui.zoneDropdown)
        local function check(value, selected)
            local button = assert(options[value], "Missing menu option " .. value)
            assert(button.check:IsShown() == (selected == true) and button.uncheck:IsShown() ~= (selected == true),
                "A facet changed without redrawing its menu check " .. value)
        end
        if panel == "S" then check("crafted", crafted); check("dungeon_drop", dungeon)
        else check("Blackrock Spire", spire) end
    end
    local visibleChips = chips()
    assert((visibleChips[chipLabels.removeCrafted] ~= nil) == (crafted == true)
        and (visibleChips[chipLabels.removeDungeon] ~= nil) == (dungeon == true)
        and (visibleChips[chipLabels.removeZone] ~= nil) == (spire == true), "The visible facet chips do not match")
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    checkTable(flags)
    local ranks, visible = expectedRanks[flags], {}
    local top = ui.contentScroll:GetVerticalScroll()
    local bottom = top + ui.contentScroll:GetHeight()
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        local entry = frame.__bigBisBoundRenderEntry
        if frame:IsVisible() and frame.boundData and entry and entry.bottom > top and entry.top < bottom then
            local id = frame.boundData.item_id
            assert(ui:IsCurrentRenderFrame(frame) and ranks[id] and entry.data.item_id == id
                and frame.nameText.fullText == GetItemInfo(id), ("A painted facet row used a retired item or name (%s %s %s %s %s)"):format(
                    id, tostring(ui:IsCurrentRenderFrame(frame)), tostring(entry.data.item_id),
                    tostring(frame.nameText.fullText), tostring(frame.boundData.name)))
            visible[#visible + 1] = {top = entry.top, ordinal = ranks[id]}
        end
    end
    table.sort(visible, function(left, right) return left.top < right.top end)
    for index = 2, #visible do
        assert(visible[index - 1].ordinal < visible[index].ordinal, "Painted facet rows reversed the selected order")
    end
    assert(#visible > 0 or expectedItems[flags] == "", "The facet table has no visible item frames")
    return panel .. flags
end

local source, action, goal, reporter
local publications = 0
local render = ui.RenderListModel
function ui:RenderListModel(model)
    local old = self.renderModelSerial
    render(self, model)
    if goal and self.renderModelSerial ~= old then
        local wanted, seen = checkTable(goal:sub(2))
        if reporter then print(table.concat({"facet-table", source, action, wanted, seen}, "\t")) end
    end
end
local function dismiss()
    mouseInput("LeftButton")
end
local function perform(state, control, execution, record)
    assert(observe() == state)
    source, action, goal, reporter = state, control, expected(state, control), record
    local sourceMenu = list:IsVisible() and list.dropdown == ui.sourceDropdown
    local zoneMenu = list:IsVisible() and list.dropdown == ui.zoneDropdown
    local controls = {
        drawer = ui.filterToggleButton, source = ui.sourceDropdown and ui.sourceDropdown.clickCover,
        zone = ui.zoneDropdown and ui.zoneDropdown.clickCover, crafted = sourceMenu and options.crafted,
        dungeon = sourceMenu and options.dungeon_drop, spire = zoneMenu and options["Blackrock Spire"],
        clearSource = sourceMenu and options.__clear, clearZone = zoneMenu and options.__clear,
        drawerClear = ui.clearFiltersButton, clearAll = ui.fixedActiveFilterBar and ui.fixedActiveFilterBar.clearButton,
    }
    for actionName, label in pairs(chipLabels) do controls[actionName] = chips()[label] end
    if control == "outside" then
        assert(list:IsVisible() == (goal ~= nil))
        if goal then dismiss() end
    else
        local button = controls[control]
        assert(ready(button) == (goal ~= nil), state .. "/" .. control .. " control availability")
        if goal then
            if control == "drawer" or control == "clearAll" or control == "drawerClear" or chipLabels[control] then dismiss() end
            button:Click()
            if control == "crafted" or control == "dungeon" or control == "spire" or control == "clearSource" or control == "clearZone" then
                assert(list:IsShown(), "A facet choice closed its open menu")
            end
        end
    end
    local destination = goal or state
    local function sample(phase)
        local actual = observe()
        assert(actual == destination, state .. "/" .. control .. " " .. phase .. " saw " .. actual .. ", expected " .. destination)
        if record then
            local fields = {"publication", state, control, phase, destination, actual}
            if execution then fields[#fields + 1] = execution end
            print(table.concat(fields, "\t"))
            publications = publications + 1
        end
    end
    local tick, first = H.tick, true
    function H.tick(...)
        local active = tick(...)
        sample(first and "first" or "intervening")
        first = false
        return active
    end
    H.now = H.now + 1 / 60
    H.settle()
    H.tick = tick
    sample("settled")
    local result = goal
    goal, reporter = nil, nil
    return destination, result
end

local function routes(from)
    local queue, paths, index = {from}, {[from] = {}}, 1
    while queue[index] do
        local state = queue[index]
        index = index + 1
        for _, control in ipairs(actions) do
            local target = expected(state, control)
            if target and not paths[target] then
                local sequence = {unpack(paths[state])}
                sequence[#sequence + 1] = control
                paths[target], queue[#queue + 1] = sequence, target
            end
        end
    end
    return paths
end
local current = observe()
local function follow(target)
    local sequence = assert(routes(current)[target])
    for _, control in ipairs(sequence) do current = perform(current, control) end
    assert(current == target)
    return table.concat(sequence, ",")
end
assert(expectedItems[start:sub(2)] and start:match("^[CDSZ][01][01][01]$"))
for index, control in ipairs(actions) do
    follow(start)
    print(table.concat({"direct-start", start, control, index}, "\t"))
    local destination
    current, destination = perform(start, control, nil, true)
    print(table.concat({"model", "direct", start, control, destination or "unavailable", current}, "\t"))
end
follow(start)
dofile("tests/forever_transition_walk.lua")(start, states, routes, function(from, control, execution)
    return perform(from, control, execution, true)
end)
print("Source and zone facet publications", start, publications, pinned and pinned ~= "-" and "pinned" or "contract")
