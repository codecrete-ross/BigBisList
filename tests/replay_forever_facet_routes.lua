-- Exercise the By Slot filter drawer, native menus, and visible filter chips.
local root, start, build, pinned = assert(arg[1]), assert(arg[2]), assert(arg[3]), arg[4]
local H = dofile("tests/lua_ui_harness.lua")
local facts = dofile("tests/fixtures/forever_ret_pre_raid_facets.lua")

local list, options, mouseInput = dofile("tests/lua_dropdown_client.lua")(pinned)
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
local states, expectedItems = {}, {}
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
    expectedItems[flags] = table.concat(rows, ",")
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
    return panel .. flags
end

local source, action, goal, drawings, publications
publications = 0
local function record(phase, target)
    local wanted, seen = checkTable(target:sub(2))
    print(table.concat({"publication", source, action, phase, wanted, seen}, "\t"))
    publications = publications + 1
end
local render = ui.RenderListModel
function ui:RenderListModel(model)
    local old = self.renderModelSerial
    render(self, model)
    if goal and self.renderModelSerial ~= old then
        drawings = drawings + 1
        record(drawings == 1 and "first" or "intervening", goal)
    end
end
local function dismiss()
    mouseInput("LeftButton")
end
local function perform(state, control)
    assert(observe() == state)
    source, action, goal, drawings = state, control, expected(state, control), 0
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
    if goal then record("immediate", drawings > 0 and goal or state) end
    H.settle()
    local destination = goal or state
    assert(observe() == destination, state .. "/" .. control .. " did not reach " .. destination)
    record("settled", destination)
    local result = goal
    goal = nil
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
for _, control in ipairs(actions) do
    follow(start)
    local destination
    current, destination = perform(start, control)
    print(table.concat({"model", "direct", start, control, destination or "unavailable", current}, "\t"))
end
for _, target in ipairs(states) do
    follow(start)
    local sequence = follow(target)
    print(table.concat({"model", "pair", start, sequence, target, current}, "\t"))
end
print("Source and zone facet publications", start, publications, pinned and pinned ~= "-" and "pinned" or "contract")
