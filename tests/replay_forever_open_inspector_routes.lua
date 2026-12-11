-- Switch the real workspace tabs with the inspector open and a separate selection per tab.
io.stdout:setvbuf("line")
local runtime, build, pin, scenario, routes, origin = unpack(arg)
assert(runtime and build and pin and scenario)
local H = dofile("tests/lua_ui_harness.lua")
dofile("tests/forever_native_scroll.lua")(pin, "BigBiSListDetailsScroll")
local gear = dofile("tests/fixtures/forever_ret59_gear.lua").equipment
local band, bandLink, bandName = 22334, "item:22334", "Band of Mending"
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
GetInventoryItemID = function(_, slot) return gear[slot] and gear[slot].id end
GetInventoryItemLink = function(_, slot) return gear[slot] and gear[slot].link end
local function bagCopy(bag, slot) return bag == 0 and slot == 1 end
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end,
    GetContainerItemID = function(bag, slot) if bagCopy(bag, slot) then return band end end,
    GetContainerItemLink = function(bag, slot) if bagCopy(bag, slot) then return bandLink end end,
    GetContainerItemInfo = function(bag, slot)
        if bagCopy(bag, slot) then return {itemID = band, hyperlink = bandLink, stackCount = 1} end
    end,
}
H.itemNames[band] = bandName
local ui = H.loadForeverPackage(runtime)
local addon = BigBiSList
H.usePaladinReferenceTalents("Protection")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Protection", "PR", "By Slot")
local filters = ui:GetFilters("By Slot")
filters.slots, filters.search, filters.searchText = {Ring = true}, tostring(band), tostring(band)
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 1280, 560, false
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
local chat = dofile("tests/forever_native_chat.lua")(pin)
chat("/bbl")
H.settle()

assert(scenario == 'empty' or scenario == 'memory')
local scrollOffset = 24
local emptyPrompt = 'Select an item to see why it’s a pick and where to get it.'
local workspace = {
    list = {tab='By Slot', mode='phase', search='22334', titles='Item|Guide rank|Where to go|Owned|', label='BiS List'},
    wishlist = {tab='Wishlist', mode='wishlist', search='', titles='Item|Recommendation|Where to go|Owned|', label='Wishlist'},
}
local function enabled(control)
    return control and control:IsVisible() and control:IsEnabled() or false
end
local function click(control)
    assert(enabled(control), 'The player control is unavailable')
    control:Click('LeftButton')
end
local function bandRow()
    for _, widget in ipairs(ui.activeRenderFrames or {}) do
        if widget:IsVisible() and ui:IsCurrentRenderFrame(widget) and widget.boundData and widget.boundData.item_id == band then
            return widget
        end
    end
    error('The Band of Mending row is missing')
end
local function selectBand() click(bandRow().iconButton) end
click(bandRow().actionButton)
H.settle()
if scenario == 'memory' then
    selectBand()
    H.settle()
    local bar = ui.detailsScroll.ScrollBar
    local _, maxOffset = bar:GetMinMaxValues()
    assert(maxOffset >= scrollOffset, 'The remembered Details fixture needs a scrollable item')
    bar:SetValue(scrollOffset)
    H.settle()
    assert(ui.detailsScroll:GetVerticalScroll() == scrollOffset)
end
click(ui.tabButtons.Wishlist)
H.settle()
selectBand()
H.settle()

assert(scenario == 'memory', 'The model requires a remembered item in both workspaces')
local states, actions, paths = {}, {}, {}
for line in io.lines(routes) do
    local from, action, to = line:match('^(%S+)\t(%S+)\t(%S+)$')
    if not paths[from] then
        states[#states + 1] = from
        actions[from], paths[from] = {}, {}
    end
    actions[from][#actions[from] + 1] = action
    paths[from][action] = to ~= '-' and to or nil
end
local function verifyCompare()
    local comparison = assert(ui.slotComparison)
    local browseOrigin = addon:GetCharacterDB().selection.tab == 'By Slot'
    local scope = browseOrigin and 'all' or 'recommended'
    assert(comparison.compact and comparison.slot == 'Ring' and comparison.reference.slotKey == 'Finger0'
        and comparison.origin.label == 'Details' and comparison.focusKey == '22334' and comparison.ownership == scope,
        ('The remembered Band Compare used %s/%s/%s/%s instead of the %s comparison for its origin'):format(
            tostring(comparison.slot), tostring(comparison.reference.slotKey), tostring(comparison.focusKey),
            tostring(comparison.ownership), scope))
    assert(ui.comparisonFrame:IsVisible() and ui.comparisonHeader:IsVisible() and ui.comparisonBackButton.label:GetText() == 'Back to Details'
        and ui.comparisonOwnership.dropdownText == (browseOrigin and 'All candidates' or 'Recommended')
        and not ui.contentRegion:IsVisible() and not ui.details:IsVisible(), 'Compare drew over a different visible pane')
    local candidates, pending = {}, false
    for _, frame in ipairs(ui.comparisonActiveRows or {}) do
        if frame:IsVisible() and frame.comparisonKind == 'row' then
            assert(frame.comparisonData.slot == 'Ring' and frame.nameText:IsVisible(), 'The comparison drew a non-Ring result')
            candidates[#candidates + 1] = frame.comparisonData.item_id
        elseif frame:IsVisible() and frame.sectionText:IsVisible() and frame.sectionText:GetText() == 'Comparing gear for this slot…' then
            pending = true
        end
    end
    if comparison.poolJob then
        assert(pending and #candidates == 0, 'The pending comparison retained an old candidate')
        return '-pending'
    end
    assert(#candidates > 0, 'The wearable comparison candidates were not drawn')
    return ''
end
local function show()
    local memory = addon:GetCharacterDB().selection
    assert(memory.phase == 'PR' and memory.spec == 'Protection' and ui:GetFilters('By Slot').slots.Ring
        and #H.errors == 0, 'The action changed the fixed comparison inputs or threw an error')
    local tab = memory.tab == 'By Slot' and 'B' or memory.tab == 'Wishlist' and 'W'
    assert(tab, 'Unexpected workspace')
    local pane = ui.slotComparison and 'X' or addon:IsInspectorVisible() and 'D' or 'L'
    if enabled(ui.settingsBackButton) then
        local label = pane == 'X' and 'comparison' or ui.selectedItemId and addon:IsInspectorVisible() and 'Details'
            or tab == 'B' and 'BiS List' or 'Wishlist'
        assert(ui.settingsPanel:IsVisible() and ui.settingsBackButton.label:GetText() == 'Back to ' .. label
            and not ui.details:IsVisible() and not ui.contentRegion:IsVisible() and not enabled(ui.comparisonBackButton),
            'Settings did not cover the active origin')
        return tab .. pane .. 'S'
    end
    if pane == 'X' then return tab .. pane .. verifyCompare() end
    local wanted = tab == 'B' and workspace.list or workspace.wishlist
    local rows, titles = {}, {}
    for _, row in ipairs(ui.activeRenderFrames or {}) do
        if row:IsVisible() and row.boundData then rows[#rows + 1] = row end
    end
    for _, button in ipairs(ui.stickyColumnHeader.columnButtons) do
        if button:IsVisible() then titles[#titles + 1] = button.label:GetText() end
    end
    assert(ui.tabButtons[wanted.tab].selected and ui.stickyHeaderMode == wanted.mode and table.concat(titles, '|') == wanted.titles
        and ui.searchBox:GetText() == wanted.search and ui.contentRegion:IsVisible(), 'The selected workspace drew an obsolete header')
    if #rows == 0 then
        assert(ui.resultCountText:GetText() == 'Finishing display', 'A workspace waits without its pending status')
        return tab .. pane .. '-pending'
    end
    local row = rows[1]
    assert(#rows == 1 and row.boundMode == wanted.mode and row.boundData.item_id == band and row.actionButton.selected
        and row.nameText:GetText() == bandName, 'The workspace drew an obsolete row')
    assert(ui.details:IsVisible() == (pane == 'D'), 'The inspector visibility disagreed with the selected workspace')
    if pane == 'D' then
        local identity, compare = ui.detailsIdentity, ui.detailsCompareButton
        assert(ui.selectedItemId == band and ui.selectedItemMode == wanted.mode and row.selected and identity:IsVisible()
            and identity.iconButton.itemId == band and enabled(compare) and compare.boundData.item_id == band and compare.boundMode == wanted.mode,
            'The selected workspace row had no corresponding visible Details')
    end
    return tab .. pane
end

local function perform(source, action, step, log)
    assert(show() == source, 'Wrong origin for ' .. source .. '/' .. action)
    local target = paths[source][action]
    local opportunity = source:sub(2, 2) ~= 'X' and not source:match('S$')
    local control = ({biSList=ui.tabButtons['By Slot'], wishlist=ui.tabButtons.Wishlist,
        details=opportunity and bandRow().iconButton, close=ui.detailsCloseButton, compare=ui.detailsCompareButton,
        back=enabled(ui.settingsBackButton) and ui.settingsBackButton or ui.comparisonBackButton})[action]
    if action == 'settings' then
        assert(target)
        chat('/bbl settings')
    else
        assert(enabled(control) == (target ~= nil), source .. '/' .. action .. ' control availability')
        if target then click(control) end
    end
    local wanted = target or source
    local ready
    local function observe(phase)
        local actual = show()
        local openingCompare = action == 'compare' and wanted:sub(-1) == 'X' and target ~= nil
        local switchingTab = (action == 'biSList' or action == 'wishlist') and wanted:sub(1, 1) ~= source:sub(1, 1)
        local allowedPending = not ready and (openingCompare or switchingTab) and phase ~= 'settled'
        assert(actual == wanted or allowedPending and actual == wanted .. '-pending',
            source .. '/' .. action .. ' frame observed ' .. actual .. ' expected ' .. wanted)
        ready = actual == wanted
        if log or step then
            local expected = allowedPending and ('one of ' .. wanted .. '|' .. wanted .. '-pending') or wanted
            local fields = {'publication',source,action,phase,expected,actual}
            fields[7] = step
            print(table.concat(fields, '\t'))
        end
    end
    local tick, frame = H.tick, 0
    H.tick = function()
        local active = tick()
        frame=frame+1
        observe(frame==1 and 'first' or 'intervening')
        return active
    end
    H.now = H.now + 1/60
    H.settle()
    H.tick = tick
    assert(frame > 0)
    observe('settled')
    return wanted, target
end
local function pathsFrom(origin)
    local queue, visited, index = {origin},{[origin]={}},1
    while queue[index] do
        local source=queue[index]
        index=index+1
        for _, action in ipairs(actions[source]) do
            local target = paths[source][action]
            if target and not visited[target] then
                local path = {unpack(visited[source])}
                path[#path+1]=action
                visited[target]=path
                queue[#queue+1]=target
            end
        end
    end
    return visited
end
local current=assert(show())
local function reach(target)
    for _,action in ipairs(assert(pathsFrom(current)[target],target)) do current=perform(current,action) end
    assert(current==target)
end
for index,action in ipairs(actions[origin]) do
    reach(origin)
    print(table.concat({'direct-start',origin,action,index},'\t'))
    local target
    current,target=perform(origin,action,nil,true)
    print(table.concat({'model','direct',origin,action,target or 'unavailable',current},'\t'))
end
reach(origin)
dofile('tests/forever_transition_walk.lua')(origin,states,pathsFrom,perform)
