-- Follow the normal endgame Doomshot row and both real Compare reference menus.
local runtime, start, build, dropdown, events, mode = unpack(arg)
local H = dofile("tests/lua_ui_harness.lua")
local popup, options, mouseInput = dofile("tests/lua_dropdown_client.lua")(dropdown, events)
local doomshot, razor = 12654, 3030
local items = {
    {id = doomshot, link = "|cff0070dd|Hitem:12654::::::::60:::::|h[Doomshot]|h|r"},
    {id = razor, link = "|cffffffff|Hitem:3030::::::::60:::::|h[Razor Arrow]|h|r"},
}
local function bagItem(bag, slot)
    return bag == 0 and items[slot]
end
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and #items or 0 end,
    GetContainerItemID = function(bag, slot) local item = bagItem(bag, slot); return item and item.id end,
    GetContainerItemLink = function(bag, slot) local item = bagItem(bag, slot); return item and item.link end,
    GetContainerItemInfo = function(bag, slot)
        local item = bagItem(bag, slot)
        if item then return {itemID = item.id, hyperlink = item.link, stackCount = 1} end
    end,
}
local instant = GetItemInfoInstant
GetItemInfoInstant = function(item)
    local id = tonumber(item) or tonumber(tostring(item):match("item:(%d+)"))
    if id == doomshot or id == razor then return id, nil, nil, "INVTYPE_AMMO", 1, 6, 2 end
    return instant(item)
end

GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Hunter", "HUNTER" end
UnitClassBase = function() return "HUNTER" end
UnitRace = function() return "Night Elf", "NightElf", 4 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
local ui = H.loadForeverPackage(runtime)
local addon = BigBiSList
H.useReferenceTalents("Hunter", "Marksmanship")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Hunter", "Marksmanship", "PR", "By Slot")
addon:MarkClassSpecSelectionManual()
ui:GetFilters("By Slot").search = "item:12654"
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
SlashCmdList.BIGBISLIST("")
H.settle()

local preRaid = assert(ui.phaseButtons.PR)
local tier = assert(ui.phaseButtons["raid-1"])
assert(#ui.phaseSelector.buttons == 3 and ui.levelingModeButton:IsVisible() and not ui.levelingModeButton.selected and tier:IsVisible() and not tier.selected
    and tier.label:GetText() == "Tier 1" and preRaid:IsVisible() and preRaid.selected
    and preRaid.label:GetText() == "Pre-Raid · Live" and not preRaid.caption:IsVisible() and preRaid.selectionUnderline:IsVisible(),
    "Forever showed an unsupported phase or lost the live Pre-Raid choice")
preRaid:GetScript("OnEnter")(preRaid)
local phaseHelp = H.tooltipText(GameTooltip)
assert(phaseHelp:find("Pre-Raid recommendations follow live content.", 1, true)
    and phaseHelp:find("Selected for browsing.", 1, true) and phaseHelp:find("Live content.", 1, true),
    "The Pre-Raid control did not explain its selected live phase")
preRaid:GetScript("OnLeave")(preRaid)

local states = {"list", "details", "unselected", "razor", "doomshot"}
local actions = {"details", "close", "compare", "back", "previousPhase", "nextPhase",
    "dropdownRazor", "dropdownDoomshot", "menuRazor", "menuDoomshot"}
local chosen = {dropdownRazor = "razor", dropdownDoomshot = "doomshot", menuRazor = "razor", menuDoomshot = "doomshot"}
local references = {razor = razor, doomshot = doomshot}
local labels = {unselected = "Empty slot", razor = "Razor Arrow", doomshot = "Doomshot"}
local function destination(from, action)
    if from == "list" then return action == "details" and "details" or nil end
    if from == "details" then return action == "compare" and "unselected" or action == "close" and "list" or nil end
    if action == "back" then return "details" end
    return chosen[action]
end
local function available(control)
    return control and control:IsVisible() and control:IsEnabled() or false
end
local function click(control)
    assert(available(control))
    control:Click()
end
local function gearRow()
    for _, row in ipairs(ui.activeRenderFrames or {}) do
        if row:IsVisible() and ui:IsCurrentRenderFrame(row) and row.boundData and row.boundData.item_id == doomshot then return row end
    end
end
local function ammoRow(id)
    for _, row in ipairs(ui.comparisonActiveRows or {}) do
        if row:IsVisible() and row.comparisonData and row.comparisonData.item_id == id then return row end
    end
end
local function observe(expected)
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    local selection = ui:GetSelection()
    assert(selection.class == "Hunter" and selection.spec == "Marksmanship" and selection.phase == "PR" and selection.tab == "By Slot")
    local state = ui.slotComparison
    if state then
        assert(labels[expected] and state.slot == "Ammo" and state.phase == "PR" and not state.statRank
            and state.origin.label == "Details" and ui.comparisonTitle:GetText() == "Compare Ammo"
            and ui.comparisonBackButton.label:GetText() == "Back to Details", "Ammo Compare lost its workspace or item")
        assert(#ui.comparisonColumns.phases == 1 and ui.comparisonColumns.phases[1].phase == "PR",
            "Ammo Compare mixed raid and Pre-Raid evidence")
        assert(ui.comparisonColumns.pages == 1 and state.page == 1
            and not ui.comparisonPrev:IsVisible() and not ui.comparisonNext:IsVisible()
            and not ui.comparisonPrev:IsEnabled() and not ui.comparisonNext:IsEnabled(),
            "Ammo Compare exposed a phase pager for its single Pre-Raid column")
        local observed = ui.comparisonReference.dropdownText
        assert(state.reference == references[expected] and observed == "Compare with " .. labels[expected],
            "Ammo Compare ignored the selected reference on the first eligible display")
        assert(#state.rows == 2 and ammoRow(doomshot) and ammoRow(razor), "Ammo Compare did not show both carried items")
        for _, item in ipairs(state.rows) do
            local reference = state.reference == item.item_id
            assert((item.item_id == doomshot or item.item_id == razor) and item.slot == "Ammo" and item.is_reference == reference)
            local verdict = item.comparison
            assert(verdict and verdict.relation == (reference and "same_rating" or "unranked"))
            if reference then assert(verdict.explanation == "Same item.") end
        end
        return expected
    end
    local row = assert(gearRow(), "Ammo Details returned to a different By Slot selection")
    assert(row.boundData.slot == "Ammo" and ui.stickyHeaderMode == "phase")
    local details = ui.details:IsVisible()
    if details then
        assert(ui.selectedItemId == doomshot and ui.detailsIdentity.iconButton.itemId == doomshot
            and available(ui.detailsCompareButton), "Doomshot Details lost its item or Compare")
    end
    return details and "details" or "list"
end
local report, publications = false, 0
local function play(from, action, execution)
    local expected = destination(from, action)
    assert(observe(from) == from)
    local option = chosen[action]
    local dropdownAction = option and action:match("^dropdown")
    local body = ({
        details = from == "list" and gearRow(),
        close = ui.detailsCloseButton, compare = ui.detailsCompareButton, back = ui.comparisonBackButton,
        previousPhase = ui.comparisonPrev, nextPhase = ui.comparisonNext,
    })[action]
    if option then
        if dropdownAction then body = ui.comparisonReference and ui.comparisonReference.clickCover
        else body = ammoRow(references[option]) end
    end
    assert(available(body) == (expected ~= nil), from .. "/" .. action .. " control availability")
    if not expected then return from end
    if action == "details" then
        body:GetScript("OnMouseUp")(body, "LeftButton")
    elseif option then
        local choice
        if dropdownAction then
            click(body)
            choice = options[references[option]]
        else
            mouseInput("RightButton")
            body:GetScript("OnMouseUp")(body, "RightButton")
            assert(popup.dropdown == ui.itemActionMenu)
            choice = options["Compare to this"]
        end
        assert(popup:IsVisible())
        mouseInput("LeftButton", true)
        click(choice)
        assert(not popup:IsVisible())
    else
        click(body)
    end
    local function record(phase)
        local seen = observe(expected)
        assert(seen == expected, from .. "/" .. action .. " did not reach " .. expected .. " on " .. phase)
        if not report then return end
        local fields = {"publication", from, action, phase, expected, seen}
        fields[7] = execution
        print(table.concat(fields, "\t"))
        publications = publications + 1
    end
    record("first")
    local tick = H.tick
    function H.tick(...)
        local busy = tick(...)
        assert(observe(expected) == expected, from .. "/" .. action .. " changed during a queued frame")
        return busy
    end
    H.settle()
    H.tick = tick
    record("settled")
    return expected, expected
end
local function paths(from)
    local queue, known, index = {from}, {[from] = {}}, 1
    while queue[index] do
        local source = queue[index]
        index = index + 1
        for _, action in ipairs(actions) do
            local target = destination(source, action)
            if target and not known[target] then
                local path = {unpack(known[source])}
                path[#path + 1] = action
                known[target], queue[#queue + 1] = path, target
            end
        end
    end
    return known
end

local current = assert(observe("list"))
local function follow(goal)
    local path = assert(paths(current)[goal], "No Ammo Compare route to " .. goal)
    for _, action in ipairs(path) do current = play(current, action) end
    assert(current == goal)
end
if mode == "control" then
    report = true
    for _, action in ipairs({"details","compare","dropdownRazor","menuDoomshot","menuRazor","back","close"}) do
        current = play(current, action)
    end
else
    for _, action in ipairs(actions) do
        report = false
        follow(start)
        report = true
        local expected
        current, expected = play(start, action)
        print(table.concat({"model","direct",start,action,expected or "unavailable",current}, "\t"))
    end
    if mode ~= "direct" then
        report = false
        follow(start)
        report = true
        dofile("tests/forever_transition_walk.lua")(start, states, paths, play)
    end
end
print("Ammo Compare publications", publications)
