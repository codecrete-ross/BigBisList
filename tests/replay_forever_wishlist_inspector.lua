-- Switch the real workspace tabs with the inspector open and a separate selection per tab.
io.stdout:setvbuf("line")
local runtime, build, pin, scenario = unpack(arg)
assert(runtime and build and pin and scenario)
local H = dofile("tests/lua_ui_harness.lua")
local nativeMenu, dismissMenu, menuChoice
if arg[5] then
    local template = assert(io.open(assert(arg[11])))
    local source = template:read('*a')
    template:close()
    assert(source:match("<OnClick>%s*UIDropDownMenuButton_OnClick%(self, button, down%);%s*</OnClick>"),
        "The native Ring Compare menu button changed its click handler")
    local mouseDown
    local declarations = assert(loadfile(assert(arg[12])))
    setfenv(declarations, {APIDocumentation = {AddDocumentationTable = function(_, system)
        for _, event in ipairs(system.Events) do
            if event.LiteralName == "GLOBAL_MOUSE_DOWN" then mouseDown = event end
        end
    end}, ipairs = ipairs})
    declarations()
    local payload = assert(mouseDown).Payload
    assert(mouseDown.SynchronousEvent and #payload == 1 and payload[1].Name == "button"
        and payload[1].Type == "cstring" and payload[1].Nilable == false,
        "The native menu dismissal event changed its button payload")
    local _
    nativeMenu, _, dismissMenu, menuChoice = dofile("tests/lua_dropdown_client.lua")(arg[5], assert(arg[6]))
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

assert(scenario == 'empty' or scenario == 'memory')
local scrollOffset = 24
local emptyPrompt = 'Select an item to see why it’s a pick and where to get it.'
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

local scores, observed = 0, 0
local scoreLoadout = addon.ForeverScoring.ScoreLoadout
function addon.ForeverScoring:ScoreLoadout(...)
    scores = scores + 1
    return scoreLoadout(self, ...)
end
local function assertDisplay(action, frame, target, selection, offset, settings, allowPending)
    local where = action .. ' ' .. frame
    local memory = addon:GetCharacterDB().selection
    local wanted = workspace[target]
    assert(memory.tab == wanted.tab and memory.class == 'Paladin' and memory.spec == 'Protection' and memory.phase == 'PR'
        and ui:GetFilters('By Slot').slots.Ring and ui:GetFilters('By Slot').search == '22334', where .. ' changed the saved workspace')
    assert(#H.errors == 0, table.concat(H.errors, '\n'))
    if settings then
        local label = 'Back to ' .. (selection and 'Details' or wanted.label)
        assert(enabled(ui.settingsBackButton) and ui.settingsBackButton.label:GetText() == label
            and ui.settingsPanel:IsVisible() and not ui.details:IsVisible() and not ui.contentRegion:IsVisible(),
            where .. ' hid the wrong controls or changed the Settings return')
        print('publication', action, frame, 'settings', label)
        observed = observed + 1
        return
    end
    assert(not enabled(ui.settingsBackButton) and ui.details:IsVisible() and ui.contentRegion:IsVisible(),
        where .. ' lost the open inspector or retained Settings')
    local titles, rows = {}, {}
    local note
    for _, button in ipairs(ui.stickyColumnHeader.columnButtons) do
        if button:IsVisible() then titles[#titles + 1] = button.label:GetText() end
    end
    for _, row in ipairs(ui.activeRenderFrames or {}) do
        if row:IsVisible() and row.boundData then rows[#rows + 1] = row end
        local entry = allowPending and row.__bigBisBoundRenderEntry
        if row:IsVisible() and entry and entry.kind == 'note' and row.label:IsVisible() then note = row.label:GetText() end
    end
    local identity = ui.detailsIdentity
    local prompt
    for _, body in ipairs(ui.detailsWidgetPools.empty or {}) do
        if body:IsVisible() then prompt = body.label:GetText() end
    end
    local compare = ui.detailsCompareButton
    local tableMatches = ui.tabButtons[wanted.tab].selected and ui.stickyHeaderMode == wanted.mode
        and table.concat(titles, '|') == wanted.titles and ui.searchBox:GetText() == wanted.search
    if allowPending and frame ~= 'settled' and tableMatches and #rows == 0 and ui.resultCountText:GetText() == 'Finishing display' then
        local visibleIdentity = identity and identity:IsVisible() and identity.iconButton.itemId
        assert(not visibleIdentity or selection and visibleIdentity == band, where .. ' retained another inspector')
        assert(not enabled(compare) or selection and compare.boundData.item_id == band and compare.boundMode == wanted.mode,
            where .. ' retained an unrelated Compare control')
        assert(not note or note == 'Finishing display', where .. ' claimed terminal empty results while catalog search was pending')
        print('inspector-pending-search', action, frame, wanted.mode, ui.resultCountText:GetText(), note or '-')
        return
    end
    assert(tableMatches and #rows == 1 and rows[1].boundMode == wanted.mode
        and rows[1].boundData.item_id == band and rows[1].nameText:GetText() == bandName and rows[1].actionButton.selected,
        where .. ' drew the wrong table, item or saved star')
    if selection then
        assert(ui.selectedItemId == band and ui.selectedItemMode == wanted.mode and rows[1].selected
            and identity and identity:IsVisible() and identity.iconButton.itemId == band and identity.name:GetText() == bandName
            and enabled(compare) and compare.boundData.item_id == band and compare.boundMode == wanted.mode and not prompt,
            where .. ' drew a selected Band row without the remembered Details and Compare')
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
        assert(why and why ~= '' and source and location, where .. ' did not draw the Band recommendation and acquisition fields')
        assert(ui.detailsScroll:GetVerticalScroll() == offset and ui.detailsScroll.ScrollBar:GetValue() == offset,
            where .. ' drew Details with the wrong native scroll offset')
    else
        assert(ui.selectedItemId == nil and not rows[1].selected and not (identity and identity:IsVisible())
            and not enabled(compare) and prompt == emptyPrompt and ui.detailsScroll:GetVerticalScroll() == 0,
            where .. ' did not show the empty inspector for a tab with no remembered selection')
    end
    print('publication', action, frame, wanted.mode, band, selection and 'selected' or 'empty', offset)
    observed = observed + 1
    return true
end

local function play(action, callback, target, selection, offset, settings, customObserver)
    local observe = customObserver or function(name, frame) assertDisplay(name, frame, target, selection, offset, settings) end
    callback()
    local tick, index = H.tick, 0
    H.tick = function()
        local activity = tick()
        index = index + 1
        observe(action, index)
        return activity
    end
    H.now = H.now + 1/60
    H.settle()
    H.tick = tick
    assert(index > 0, action .. ' had no eligible draw')
    observe(action, 'settled')
end

local remembered = scenario == 'memory'
if nativeMenu then
    dofile('tests/forever_ring_inspector_bridge.lua')({
        H = H, ui = ui, addon = addon, band = band, workspace = workspace, scrollOffset = scrollOffset,
        remembered = remembered, nativeMenu = nativeMenu, dismissMenu = dismissMenu, menuChoice = menuChoice,
        enabled = enabled, click = click, selectBand = selectBand, play = play, assertDisplay = assertDisplay,
        chat = chat, countScores = function() return scores end,
    }, build, scenario, arg[7], arg[8], arg[9], arg[10] ~= '-' and arg[10] or nil)
    return
end
play('settings from Wishlist', function() chat('/bbl settings') end, 'wishlist', true, 0, true)
play('return to Wishlist Details', function() click(ui.settingsBackButton) end, 'wishlist', true, 0)
play('switch to By Slot', function() click(ui.tabButtons['By Slot']) end, 'list', remembered, remembered and scrollOffset or 0)
play('settings from By Slot', function() chat('/bbl settings') end, 'list', remembered, remembered and scrollOffset or 0, true)
play('return to By Slot', function() click(ui.settingsBackButton) end, 'list', remembered, remembered and scrollOffset or 0)
play('switch back to Wishlist', function() click(ui.tabButtons.Wishlist) end, 'wishlist', true, 0)
assert(scores == 0, 'Returning to known Details repeated ' .. scores .. ' loadout scores')
print('result', scenario, build, observed, 'loadout scores', scores)
