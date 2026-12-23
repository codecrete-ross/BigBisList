-- Switch the real workspace tabs with the inspector open and a separate selection per tab.
io.stdout:setvbuf("line")
local runtime, build, pin, scenario, routes, origin, dropdown, mouse = unpack(arg)
assert(runtime and build and pin and scenario)
local H = dofile("tests/lua_ui_harness.lua")
local history = scenario == 'remembered-purposes'
local heldTabReturn = history and arg[9] == 'held-tab-return'
local tabReturn = history and (arg[9] == 'tab-return' or arg[9] == 'warm-tab-return' or heldTabReturn)
local menu, dismiss, menuChoice
if history then
    local _
    menu, _, dismiss, menuChoice = dofile('tests/lua_dropdown_client.lua')(dropdown, mouse)
end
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
-- This archived route includes packaged alternatives.
addon:GetCharacterDB().recommendationSources = {PR="combined"}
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

assert(scenario == 'memory' or history)
local scrollOffset = 24
local purposeCodes = {survival='S', threat='T'}
local purposeLabels = {S='Survivability', T='Threat'}
local scopes = {all='A', recommended='R'}
local scopeLabels = {A='All candidates', R='Guide picks'}
local references = {
    A={key='Finger0', id=12548, name="Magni's Will"},
    B={key='Finger1', id=22255, name='Magma Forged Band'},
}
local menuChoices = {first='A', second='B', survival='S', threat='T'}
local noSurvivalHistory = history and origin == 'unvisited'
local workspace = {
    list = {tab='By Slot', mode='phase', search='22334', titles='Item|Wowhead|For you|Where to go|Owned|', label='BiS List'},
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
local function choiceControl(action)
    local value = menuChoices[action]
    if references[value] then return ui.comparisonReference end
    if value then return ui.comparisonPurpose end
end

local function selectChoice(action)
    local value, field = menuChoices[action], choiceControl(action)
    local copy = references[value]
    click(field.clickCover)
    assert(menu:IsVisible() and menu.dropdown == field, 'The pinned dropdown did not open for ' .. action)
    click(assert(menuChoice(field, function(option)
        if copy then return type(option) == 'table' and option.dataSlots and option.slotKey == copy.key end
        return option == action
    end), 'The native dropdown does not offer ' .. action))
    if menu:IsVisible() then dismiss() end
end

local function rememberBand(offset)
    selectBand()
    H.settle()
    local bar = ui.detailsScroll.ScrollBar
    local _, maxOffset = bar:GetMinMaxValues()
    assert(maxOffset >= offset, 'The remembered Details fixture needs a scrollable item')
    bar:SetValue(offset)
    H.settle()
    assert(ui.detailsScroll:GetVerticalScroll() == offset)
end

click(bandRow().actionButton)
H.settle()
if not noSurvivalHistory then rememberBand(scrollOffset) end
click(ui.tabButtons.Wishlist)
H.settle()
selectBand()
H.settle()

local focused = history and (origin == 'return' or origin == 'delayed' or noSurvivalHistory)
local threatScroll = focused and 12 or scrollOffset
if history then
    -- Both purpose histories are earned through visible controls.
    click(ui.detailsCompareButton)
    H.settle()
    selectChoice('threat')
    H.settle()
    click(ui.tabButtons['By Slot'])
    H.settle()
    rememberBand(threatScroll)
    click(ui.tabButtons.Wishlist)
    H.settle()
end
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
local function comparisonState(tab, purpose)
    local comparison = assert(ui.slotComparison)
    local reference = comparison.reference.slotKey == 'Finger0' and 'A'
        or comparison.reference.slotKey == 'Finger1' and 'B'
    local scope = scopes[comparison.ownership]
    assert(comparison.compact and comparison.slot == 'Ring' and reference and scope
        and comparison.origin.label == 'Details' and comparison.focusKey == '22334',
        'Ring Compare used a different item, reference or scope')
    if history then
        assert(purposeCodes[comparison.purpose] == purpose and comparison.filters.purpose == comparison.purpose,
            'Ring Compare used a different purpose')
        return tab .. 'X' .. purpose .. reference .. scope, reference, scope
    end
    assert(reference == 'A' and scope == (tab == 'B' and 'A' or 'R'),
        'The remembered Band Compare used the wrong worn ring or scope')
    return tab .. 'X', reference, scope
end

local function verifyCompare(reference, scope, purpose)
    local comparison = ui.slotComparison
    assert(ui.comparisonFrame:IsVisible() and ui.comparisonHeader:IsVisible()
        and ui.comparisonBackButton.label:GetText() == 'Back to Details'
        and ui.comparisonOwnership.dropdownText == scopeLabels[scope]
        and not ui.contentRegion:IsVisible() and not ui.details:IsVisible(),
        'Compare drew over a different pane or retained old controls')
    if history then
        local copy, label = references[reference], ui.comparisonReference.dropdownText
        local waiting = comparison.poolJob and comparison.reference.item_id == nil
            and label == 'Baseline · Checking equipped gear…'
        assert((waiting or comparison.reference.item_id == copy.id and label:find(copy.name,1,true))
            and ui.comparisonPurpose.dropdownText == purposeLabels[purpose] and not menu:IsVisible(),
            'Ring Compare displayed a different worn baseline or purpose')
    end
    local candidates, pending = {}, false
    for _, frame in ipairs(ui.comparisonActiveRows or {}) do
        if frame:IsVisible() and frame.comparisonKind == 'row' then
            assert(frame.comparisonData.slot == 'Ring' and frame.nameText:IsVisible(), 'Compare drew a non-Ring result')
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
    if history then
        local bandPresent = false
        for _, entry in ipairs(comparison.entries) do
            if entry.kind == 'row' then
                assert(entry.data.slot == 'Ring' and not entry.data.is_reference, 'Compare crossed Ring groups')
                bandPresent = bandPresent or entry.data.item_id == band
            end
        end
        assert(scope == 'R' or bandPresent, 'The full Ring comparison lost the carried Band')
    end
    return ''
end

local function show()
    local memory = addon:GetCharacterDB().selection
    assert(memory.phase == 'PR' and memory.spec == 'Protection' and ui:GetFilters('By Slot').slots.Ring
        and #H.errors == 0, 'The action changed the fixed comparison inputs or threw an error')
    local tab = memory.tab == 'By Slot' and 'B' or memory.tab == 'Wishlist' and 'W'
    assert(tab, 'Unexpected workspace')
    local pane = ui.slotComparison and 'X' or addon:IsInspectorVisible() and 'D' or 'L'
    local purpose = history and assert(purposeCodes[(ui:GetViewState('By Slot').purposes or {})['Paladin/Protection'] or 'survival']) or ''
    local code, reference, scope = tab .. pane .. purpose
    if pane == 'X' then code, reference, scope = comparisonState(tab, purpose) end
    if enabled(ui.settingsBackButton) then
        local label = pane == 'X' and 'comparison' or ui.selectedItemId and addon:IsInspectorVisible() and 'Details'
            or tab == 'B' and 'BiS List' or 'Wishlist'
        assert(ui.settingsPanel:IsVisible() and ui.settingsBackButton.label:GetText() == 'Back to ' .. label
            and not ui.details:IsVisible() and not ui.contentRegion:IsVisible() and not enabled(ui.comparisonBackButton),
            'Settings did not cover the active origin')
        return code .. (history and 's' or 'S')
    end
    if pane == 'X' then return code .. verifyCompare(reference, scope, purpose) end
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
        return code .. '-pending'
    end
    if history then
        assert(ui.renderModel.contextKey == ui:GetNavigationContextKey(), 'Ring Compare Back displayed the earlier purpose table')
    end
    local row = rows[1]
    assert(#rows == 1 and row.boundMode == wanted.mode and row.boundData.item_id == band and row.actionButton.selected
        and row.nameText:GetText() == bandName, 'The workspace drew an obsolete row')
    assert(ui.details:IsVisible() == (pane == 'D'), 'The inspector visibility disagreed with the selected workspace')
    if pane == 'D' then
        local identity, compare = ui.detailsIdentity, ui.detailsCompareButton
        if noSurvivalHistory and code == 'BDS' then
            assert(not ui.selectedItemId and not row.selected and not identity:IsVisible() and not enabled(compare)
                and ui.detailsScroll:GetVerticalScroll() == 0, 'The unvisited purpose inherited the other Details')
            return code
        end
        assert(ui.selectedItemId == band and ui.selectedItemMode == wanted.mode and row.selected and identity:IsVisible()
            and identity.iconButton.itemId == band and enabled(compare) and compare.boundData.item_id == band and compare.boundMode == wanted.mode,
            'The selected workspace row had no corresponding visible Details for ' .. code)
        if history then
            local offset = tab == 'B' and (purpose == 'S' and scrollOffset or threatScroll) or 0
            assert(ui.detailsScroll:GetVerticalScroll() == offset and ui.detailsScroll.ScrollBar:GetValue() == offset,
                'The remembered Details scroll changed for ' .. code)
            local why, source, location
            for _, block in ipairs(ui.detailsWidgetPools.text or {}) do
                if block:IsVisible() and block.title:GetText() == 'Why this item' then why = block.body:GetText() end
            end
            for _, block in ipairs(ui.detailsWidgetPools.fields or {}) do
                if block:IsVisible() and block.title:GetText() == 'How to get it' then
                    for _, field in ipairs(block.fields) do
                        if field.value:IsVisible() then
                            local text = field.value:GetText()
                            source = source or text:find('Grand Crusader Dathrohan', 1, true)
                            location = location or text:find('Stratholme', 1, true)
                        end
                    end
                end
            end
            assert(why and why ~= '' and source and location, 'The selected Details lost the Band advice or acquisition')
        end
    end
    return code
end

local function perform(source, action, step, log)
    assert(show() == source, 'Wrong origin for ' .. source .. '/' .. action)
    local target = paths[source][action]
    local opportunity = not history and source:sub(2, 2) ~= 'X' and not source:match('S$')
    local opposite = source:sub(1,1) == 'B' and 'Wishlist' or 'By Slot'
    local choice = choiceControl(action)
    local control = ({biSList=ui.tabButtons['By Slot'], wishlist=ui.tabButtons.Wishlist, switch=ui.tabButtons[opposite],
        details=opportunity and bandRow().iconButton, close=ui.detailsCloseButton, compare=ui.detailsCompareButton,
        back=enabled(ui.settingsBackButton) and ui.settingsBackButton or ui.comparisonBackButton})[action]
        or choice and choice.clickCover
    if action == 'settings' then
        assert(target)
        chat('/bbl settings')
    else
        assert(enabled(control) == (target ~= nil), source .. '/' .. action .. ' control availability')
        if target then
            if choice then selectChoice(action) else click(control) end
        end
    end
    local wanted = target or source
    local ready, first
    local earlierPurpose = ({A='S',R='T'})[source:sub(5,5)]
    local returningNewPurpose = history and action == 'back' and source:sub(1,2) == 'BX' and not source:match('s$')
        and source:sub(3,3) ~= earlierPurpose
    local function observe(phase)
        local actual = show()
        local openingCompare = action == 'compare' and wanted:sub(2,2) == 'X'
        local switchingTab = wanted:sub(1,1) ~= source:sub(1,1)
        local allowedPending = target and target ~= source and (openingCompare or switchingTab or choice or returningNewPurpose)
            and not ready and phase ~= 'settled'
        if returningNewPurpose and actual:match('-pending$') then
            assert(not ui.detailsIdentity:IsVisible() and not enabled(ui.detailsCompareButton),
                'The changed purpose still exposes Details from the earlier table')
        end
        if tabReturn and action == 'switch' and actual == wanted .. '-pending' then
            assert(not ui.detailsIdentity:IsVisible() and not enabled(ui.detailsCompareButton),
                'Tab return retained the departed Details')
        end
        if phase == 'first' then first = actual end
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
    return wanted, target, first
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
if focused then
    local current = perform('WDT', 'switch')
    current = perform(current, 'compare')
    current = perform(current, 'survival')
    assert(current == 'BXSAR')
    local held = false
    if origin == 'delayed' then
        local schedule = ui.ScheduleRefresh
        function ui:ScheduleRefresh(delay, reason)
            if reason ~= 'comparison-return' then return schedule(self, delay, reason) end
            held = true
            C_Timer.After(2 / 60, function() schedule(self, delay, reason) end)
        end
    end
    local score = addon.ForeverScoring.ScoreLoadout
    local scores = 0
    function addon.ForeverScoring:ScoreLoadout(...)
        scores = scores + 1
        return score(self, ...)
    end
    local settled, _, first = perform(current, 'back', nil, true)
    if origin == 'delayed' then
        assert(held and first == 'BDS-pending', 'The held return did not exercise a pending player draw')
    else
        assert(first == 'BDS', 'The warm purpose return missed its first eligible draw')
    end
    assert(settled == 'BDS' and scores == 0, 'Back repeated scoring for the warmed comparison history')
    print('ring-purpose-return', origin, first, settled, scores)
    return
end

local current=assert(show())
local function reach(target)
    for _,action in ipairs(assert(pathsFrom(current)[target],target)) do current=perform(current,action) end
    assert(current==target)
end
local function checkTabReturn()
    assert(origin:sub(1,2) == 'WX')
    local purpose = origin:sub(3,3)
    local list = perform(current, 'switch', nil, true)
    assert(list == 'BD' .. purpose)
    local held = false
    if heldTabReturn then
        -- The combined browser can finish a prepared Wishlist in the same frame.
        -- Defer only its ready refresh to exercise the intervening header and row checks.
        local finished = ui.WorkspaceRequestFinished
        function ui:WorkspaceRequestFinished(target, reason)
            finished(self, target, reason)
            if not held and target.tab == 'Wishlist' and self.currentWorkspaceTarget == target and self.refreshJob then
                self.refreshJob.notBeforeFrame = GetTime()
                held = true
            end
        end
    end
    local wishlist, _, first = perform(list, 'switch', nil, true)
    assert(not heldTabReturn or held, 'The deferred Wishlist control missed its ready refresh')
    local destination = 'WD' .. purpose
    local expectedFirst = heldTabReturn and destination .. '-pending' or destination
    assert(wishlist == destination and first == expectedFirst, 'The returning Wishlist did not publish for its current preparation state')
    print('ring-wishlist-tab-return', origin, arg[9], first, wishlist)
end
if tabReturn and arg[9] == 'warm-tab-return' then
    reach(origin)
    checkTabReturn()
    return
end
for index,action in ipairs(actions[origin]) do
    reach(origin)
    print(table.concat({'direct-start',origin,action,index},'\t'))
    local target
    current,target=perform(origin,action,nil,true)
    print(table.concat({'model','direct',origin,action,target or 'unavailable',current},'\t'))
end
reach(origin)
if tabReturn then
    checkTabReturn()
    return
end
dofile('tests/forever_transition_walk.lua')(origin,states,pathsFrom,perform)
