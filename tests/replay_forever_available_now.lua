-- Exercise /bbl, toolbar and filter controls against a two-item result delivered
-- in stages. Substitute inputs at the data-query boundary, then let the shipped
-- preparation and rendering jobs publish their own models.
local runtime = assert(arg[1], "Pass the extracted Forever addon directory")
local suite = (os.getenv("BBL_REPLAY_SUITE") or "tests") .. "/"
local H = dofile(suite .. "lua_ui_harness.lua")
local spec = arg[2] or "Retribution"
local case = arg[3]
if case == "launcher" then H.equipped[1] = 12640 end
local searchModel = case == "search-focus" or case == "search-combat" or case == "connected"
if searchModel then
    local pinned = arg[6] and arg[6] ~= "-"
    local createFrame = CreateFrame
    if pinned then
        dofile(arg[6])
        local sounds = 0
        SOUNDKIT = {IG_MAINMENU_OPTION_CHECKBOX_ON = 1}
        PlaySound = function(sound)
            assert(sound == SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            sounds = sounds + 1
        end
        H.searchClearSounds = function() return sounds end
    end
    CreateFrame = function(kind, name, parent, template, ...)
        local frame = createFrame(kind, name, parent, template, ...)
        if template ~= "SearchBoxTemplate" then return frame end
        if pinned then
            frame.searchIcon = frame:CreateTexture()
            frame:SetScript("OnEditFocusGained", SearchBoxTemplate_OnEditFocusGained)
            frame:SetScript("OnEditFocusLost", SearchBoxTemplate_OnEditFocusLost)
            frame:SetScript("OnTextChanged", SearchBoxTemplate_OnTextChanged)
            frame:SetScript("OnEnterPressed", EditBox_ClearFocus)
            frame:SetScript("OnEscapePressed", EditBox_ClearFocus)
            frame.clearButton:SetScript("OnClick", ClearButtonMixin.OnClick)
        else
            frame:SetScript("OnEditFocusGained", function(edit) edit.clearButton:Show() end)
            frame:SetScript("OnEditFocusLost", function(edit) edit.clearButton:SetShown(edit:GetText() ~= "") end)
            frame:SetScript("OnEnterPressed", function(edit) edit:ClearFocus() end)
            frame:SetScript("OnEscapePressed", function(edit) edit:ClearFocus() end)
            frame:HookScript("OnTextChanged", function(edit)
                if edit:HasFocus() then edit.clearButton:Show() end
            end)
        end
        local focus, clearFocus = frame.SetFocus, frame.ClearFocus
        function frame:SetFocus()
            local focused = self:HasFocus()
            focus(self)
            if not focused then self:GetScript("OnEditFocusGained")(self) end
        end
        function frame:ClearFocus()
            local focused = self:HasFocus()
            clearFocus(self)
            if focused then self:GetScript("OnEditFocusLost")(self) end
        end
        return frame
    end
end
local overlays = case == "availability-overlays"
local lifecycle = case == "availability-lifecycle" or overlays
local equippedVariant, serviceResult = 1, nil
if lifecycle then
    GetInventoryItemID = function(_, slot) if slot == 11 then return 20505 end end
    GetInventoryItemLink = function(_, slot) if slot == 11 then return "item:20505:" .. equippedVariant end end
end
local expectedFailure = ({
    unavailable = "Fixture availability lookup failed",
    ["no-input"] = "Preparation stopped making progress",
})[case]

if case == "slot-events" then C_Item = {GetWeaponEnchantInfo = function() end} end
local escape
if case == "slot-picker" or case == "slot-picker-escape" then
    escape = dofile(suite .. "forever_native_escape.lua")(H,
        assert(os.getenv("BBL_FOREVER_UI_SOURCE"), "Pinned Forever source is required for the slot picker binding"))
end
local wishlistMenu, wishlistOptions, wishlistMouse
if case == "wishlist" then
    wishlistMenu, wishlistOptions, wishlistMouse = dofile(suite .. "lua_dropdown_client.lua")(arg[6], arg[7])
end
local overlayMenu, overlayOptions, overlayMouse
if overlays then
    overlayMenu, overlayOptions, overlayMouse = dofile(suite .. "lua_dropdown_client.lua")(arg[7], arg[8])
end
local replayBuild = escape and escape.build or case == "wishlist" and arg[5] or lifecycle and arg[6]
    or os.getenv("BBL_REPLAY_BUILD") or "71309"
GetBuildInfo = function() return "1.60.1", replayBuild, nil, 16001 end
local _, activeReplayBuild = GetBuildInfo()
print("forever-replay-build", activeReplayBuild)
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
SlashCmdList = {}
strmatch = string.match
H.installMinimap()

local private = {}
for entry in io.lines(runtime .. "/BigBiSList_Camelot.toc") do
    local path = entry:match("^%s*(.-%.lua)%s*$")
    if path then assert(loadfile(runtime .. "/" .. path:gsub("\\", "/")))("BigBiSList", private) end
end
local addon, ui = BigBiSList, BigBiSList.UI
H.usePaladinReferenceTalents(spec)
local band, helm = 22334, 18718
local lateHead = case == "late-head"
local ringSlot = "Ring"
local function gear(id, slot, name, state, route)
    local access = {source_type = "drop", source_summary = route, acquisition_phase = "PR", acquisitionPhaseIndex = 1,
        is_primary = true, source = {type = "drop", entity_name = route, zone = "Fixture location", phase = "PR"}}
    return {item_id = id, stat_identity = tostring(id), name = name, slot = slot, class = "Paladin",
        spec = spec, rank_label = "BiS", quality = 4, item_link = "item:" .. id,
        ownership_state = state, access_options = {access},
        acquisition_display = {source_label = route, location_label = "Fixture location", status = "ready", option = access}}
end
local ready = gear(helm, "Head", "Grand Crusader's Helm", "missing", "Ready Helm Route")
local pending = gear(band, ringSlot, "Band of Mending", "missing", "Conditional Band Route")
local unranked = gear(7048, "Head", "Crimson Silk Hood", "missing", "Ordinary Head Route")
ready.slotRank, pending.slotRank = 1, 1
local readyToEquip = false
local plannerEntered
local getPhaseRows = addon.GetPhaseRows
local rating = addon.ForeverGearRating
function addon:GetPhaseRows(class, chosen, phase, filters)
    if not (rating.work and rating.work.owner == "BiS List rows") then
        return getPhaseRows(self, class, chosen, phase, filters)
    end
    local slot = next(filters.slots)
    local row = slot == "Head" and ready or slot == ringSlot and pending
    if lateHead and slot == "Head" and not filters.shortlist then row = unranked end
    return row and {{slot = slot, items = {row}}} or {}
end
local getSavedPage = rating.GetSavedPreparedPage
function rating:GetSavedPreparedPage(owned, key, checkpoint, options, kind)
    if kind ~= "bis-list-rows" then return getSavedPage(self, owned, key, checkpoint, options, kind) end
    -- The older page contains valid action evidence. Its two shortlist rows
    -- need repair before the slower action field becomes visible again.
    local legacy = {rows = {{slot = "Head", item_id = helm}, {slot = ringSlot, item_id = band}}}
    function legacy:readPreparedField(field)
        if field == "rows" then return self.rows end
        if field ~= "actions" then return {} end
        plannerEntered = true
        if lifecycle then
            while not serviceResult do coroutine.yield() end
            if serviceResult == "fail" then error("Fixture availability lookup failed") end
        else
            while not readyToEquip do coroutine.yield() end
        end
        if case == "unavailable" then error(expectedFailure) end
        local action = gear(helm, "Head", ready.name, "missing", "Ready Helm Route")
        action.hasCurrent = true
        action.planner_swap = {equipNow = true, equipSwap = {delta = 2}}
        return ui:GetNextUpgradeActions({action})
    end
    return legacy, nil, {}
end

H.fireEvent("ADDON_LOADED", "BigBiSList")
-- This archived route includes packaged alternatives.
addon:GetCharacterDB().recommendationSources = {PR="combined"}
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", spec, "PR", "By Slot")
ui:GetFilters().ownedState, ui:GetFilters().hideWorseThanOwned = "missing", true
if lifecycle then ui:GetFilters().ownedState, ui:GetFilters().hideWorseThanOwned = "all", false end
local state = ui:GetViewState()
state.availableNow, state.groupBy, state.sort, state.sortDirection = true, "slot", "stat_rank", "asc"
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
local before = GetItemInfo
GetItemQualityColor = nil
GetItemInfo = function(query)
    local id = tonumber(query) or tonumber(tostring(query):match("item:(%d+)"))
    if not id then return end
    local name, link, quality, itemLevel, required, kind, subtype, count, slot, _, price = before(query)
    if case == "launcher" and id == 12640 then name = "Lionheart Helm" end
    return name, link, (id == band or id == helm) and 4 or quality, itemLevel, required, kind, subtype, count, slot,
        100000 + id, price
end
if lifecycle or case == "hidden-filters" then
    C_Item = C_Item or {}
    function C_Item.GetItemIconByID(item)
        return select(10, GetItemInfo(item))
    end
    function C_Item.GetItemQualityByID(item)
        return select(3, GetItemInfo(item))
    end
end

local events = {}
local function ids(rows)
    local values = {}
    for index, row in ipairs(rows) do values[index] = tostring(row) end
    return table.concat(values, ",")
end
local function observe()
    local rows, columns, painted, grouping = {}, {}, {}, {}
    local model = ui.renderModel
    if model then
        ui:VisitListEntries(model, 0, math.huge, function(entry)
            if entry.kind == "row" then rows[#rows + 1] = entry.data.item_id end
            if entry.kind == "section" then grouping[#grouping + 1] = entry.title end
        end)
    end
    for _, button in ipairs(ui.stickyColumnHeader and ui.stickyColumnHeader.columnButtons or {}) do
        if button:IsVisible() then columns[#columns + 1] = button.label:GetText() end
    end
    local r, g, b = 0xa3 / 255, 0x35 / 255, 0xee / 255
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        local entry = frame.__bigBisBoundRenderEntry
        if entry and entry.kind == "row" and frame:IsVisible() then
            local id = entry.data.item_id
            if id == band or id == helm then
                local color = frame.nameText.textColor
                local correctColor = color and color[1] == r and color[2] == g and color[3] == b
                local acquisition = frame.cells and (frame.cells.acquisition or frame.cells.source)
                local grade = frame.cells and frame.cells.stat_rank
                painted[id] = {texture = frame.iconButton.icon.texture, color = correctColor,
                    source = acquisition and acquisition.fullText or "", grade = grade and grade.fullText or ""}
            end
        end
    end
    return {list = ids(rows), columns = table.concat(columns, "|"),
        mode = ui.stickyHeaderMode, complete = model and model.complete, painted = painted,
        request = model and model.endgameRequest,
        group = table.concat(grouping, "|"),
        status = ui.resultCountText and ui.resultCountText:GetText()}
end
local publish = ui.PublishGuidePage
function ui:PublishGuidePage(page)
    local prior = self.renderModelSerial
    publish(self, page)
    if self.renderModelSerial ~= prior and page.model.endgameRequest then
        local display = observe()
        events[#events + 1] = display
        print(("publication %d mode=%s complete=%s rows=%s columns=%s status=%s"):format(
            #events, tostring(display.mode), tostring(display.complete), display.list, display.columns, tostring(display.status)))
    end
end

SlashCmdList.BIGBISLIST("")
local function framesUntil(predicate)
    for _ = 1, case == "no-input" and 660 or 300 do
        H.now = H.now + 1/60
        H.tick()
        if expectedFailure and H.errors[1] then
            assert(#H.errors == 1 and H.errors[1]:find(expectedFailure, 1, true), table.concat(H.errors, "\n"))
        else assert(#H.errors == 0, table.concat(H.errors, "\n")) end
        if predicate() then return end
    end
    error("The controlled publication did not arrive")
end
framesUntil(function() return events[#events] and events[#events].list == "18718,22334" end)
local tableBefore = events[#events]
assert(tableBefore.mode == "phase" and tableBefore.columns ~= "", "Missing pending gear-table columns")

if lifecycle then
    return dofile(suite .. "replay_forever_available_lifecycle.lua")(H, addon, ui, events, {
        display = observe,
        result = function(id, success)
            assert(id == helm and type(success) == "boolean")
            serviceResult = success and "match" or "fail"
        end,
        equip = function()
            serviceResult = nil
            equippedVariant = equippedVariant + 1
        end,
    }, assert(arg[4]), arg[5] == "direct" or arg[5] == "delayed-back", overlays and {
        menu = overlayMenu, options = overlayOptions, mouse = overlayMouse, holdReturn = arg[5] == "delayed-back",
        replay = dofile(suite .. "replay_forever_availability_overlays.lua"),
    })
end

if lateHead then
    local request = ui.currentWorkspaceTarget.request
    framesUntil(function() return plannerEntered end)
    local head, ring = request.buckets.Head, request.buckets.Ring
    local first, facts = #events, request.factsRevision or 0
    ui.fixedActiveFilterBar.clearButton:Click()
    framesUntil(function() return #events > first and not ui.guideStage end)
    assert(ui.currentWorkspaceTarget.request == request and not events[#events].complete,
        "Clear All replaced the parked availability request")
    C_Item = {GetItemInfoInstant = function(link)
            local id = tonumber(link) or tonumber(tostring(link):match("item:(%d+)"))
            return id, "Armor", "Plate", "INVTYPE_HEAD", nil, 4, 4
        end,
        GetItemStats = function() return {ITEM_MOD_STRENGTH_SHORT = 24, RESISTANCE0_NAME = 300} end}
    local pinned, clientCallbacks = os.getenv("BBL_FOREVER_UI_SOURCE"), 0
    local protectedCall = xpcall
    if pinned then
        C_QuestLog, C_Spell = C_QuestLog or {}, C_Spell or {}
        C_Item.DoesItemExistByID = function(id) return id == helm end
        C_Item.RequestLoadItemDataByID = function(id) assert(id == helm) end
        Mixin = function(destination, source)
            for name, value in pairs(source) do destination[name] = value end
            return destination
        end
        CreateFromMixins = function(source) return Mixin({}, source) end
        CallErrorHandler = geterrorhandler()
        -- WoW forwards arguments to xpcall; stock Lua 5.1 does not.
        xpcall = function(callback, handler, ...)
            local args = {...}
            return protectedCall(function() return callback(unpack(args)) end, handler)
        end
        local itemAPI = pinned .. "/Interface/AddOns/Blizzard_ObjectAPI/Mainline/"
        assert(loadfile(itemAPI .. "AsyncCallbackSystem.lua"))()
        assert(loadfile(itemAPI .. "Item.lua"))()
        Item:CreateFromItemID(helm):ContinueOnItemLoad(function(id, success)
            assert(id == helm and success)
            clientCallbacks = clientCallbacks + 1
        end)
    end
    -- Model the request that was waiting for Head stats. Delivery goes
    -- through the installed event frame and its native fact reader.
    ui.statLoadStates = {[helm] = {attempts = 1}}
    H.fireEvent("ITEM_DATA_LOAD_RESULT", band, true)
    assert((request.factsRevision or 0) == facts, "Unrelated completion dirtied the parked shortlist")
    H.fireEvent("ITEM_DATA_LOAD_RESULT", helm, true)
    assert(request.factsRevision == facts + 1 and request.dirtySlots.Head and not request.dirtySlots.Ring,
        "The matching completion did not dirty only Head")
    H.fireEvent("ITEM_DATA_LOAD_RESULT", helm, true)
    assert(request.factsRevision == facts + 1, "The repeated completion dirtied the same slot again")
    xpcall = protectedCall
    if pinned then assert(clientCallbacks == 1, "Pinned item listener did not consume the matching event once") end
    readyToEquip = true
    framesUntil(function() return events[#events].complete end)
    assert(ui.currentWorkspaceTarget.request == request and request.buckets.Head ~= head and request.buckets.Ring == ring,
        "The late Head fact restarted the request or built an unrelated slot")
    for index = first + 1, #events do
        local event = events[index]
        assert(event.list == "18718,22334", "A late Head item event replaced the curated shortlist")
        assert(event.mode == "phase" and event.columns == tableBefore.columns, "Head repair replaced the table columns")
    end
    print("pass late Head event kept the curated shortlist", #events - first)
    return
end

if expectedFailure then
    readyToEquip = case == "unavailable"
    framesUntil(function() return events[#events].status == "Availability could not be checked." end)
    for _, event in ipairs(events) do
        assert(event.mode == "phase" and event.columns == tableBefore.columns and event.list == "18718,22334",
            "A failed availability request removed usable gear rows")
    end
    local publications = #events
    for _ = 1, 60 do H.now = H.now + 1/60; H.tick() end
    assert(#H.errors == 1, "The injected lookup failure was not handled")
    assert(#events == publications, "A failed availability request republished while idle")
    print("pass failed availability keeps the gear table", case)
    return
end

local duringPreparation = arg[3] == "pending-single" or arg[3] == "pending-all"
if duringPreparation then
    local request = ui.currentWorkspaceTarget.request
    local initial = #events
    local bar = ui.fixedActiveFilterBar
    if arg[3] == "pending-all" then
        assert(bar.clearButton:IsVisible())
        bar.clearButton:Click()
    else
        local clicked
        for _, card in ipairs(bar.chipButtons) do
            if card:IsVisible() and card.clear.chip.label == "Hide worse than owned" then
                card.clear:Click()
                clicked = true
                break
            end
        end
        assert(clicked)
    end
    framesUntil(function() return #events > initial and not ui.guideStage end)
    assert(ui.currentWorkspaceTarget.request == request and not ui:GetFilters().hideWorseThanOwned,
        "Clearing a filter restarted unfinished availability")
    assert(events[#events].list == "18718,22334" and not events[#events].complete)
    readyToEquip = true
    framesUntil(function() return events[#events].complete end)
    local clearedAll = arg[3] == "pending-all"
    assert((ui:GetViewState().availableNow == true) ~= clearedAll
        and ui:GetFilters().ownedState == (clearedAll and "all" or "missing"))
    assert(events[#events].list == (clearedAll and "18718,22334" or "18718"),
        "The finished request published membership from its previous filters")
    for _, event in ipairs(events) do
        assert(event.mode == "phase" and event.columns == tableBefore.columns,
            "A pending filter transition dropped a table publication")
    end
    print("pass filters cleared during availability preparation", arg[3])
    return
end

if case == "presentation" or case == "yielding-presentation" then
    local request = assert(ui.currentWorkspaceTarget.request)
    local function choose(dropdown, value)
        local selected, add = nil, UIDropDownMenu_AddButton
        UIDropDownMenu_AddButton = function(info)
            if info.value == value and not info.disabled then selected = info.func end
            return add(info)
        end
        assert(dropdown:IsVisible())
        dropdown.clickCover:Click()
        UIDropDownMenu_AddButton = add
        assert(selected, "The toolbar menu did not expose " .. value)()
    end
    local interrupted = case == "yielding-presentation"
    local apply, parked, first = ui.ApplyBodyLayout, false, #events
    if interrupted then
        function ui:ApplyBodyLayout(...)
            if rating.work and rating.work.owner == "list display" and not parked then
                parked = true
                rating.work.notBeforeFrame = GetTime()
                coroutine.yield()
            end
            return apply(self, ...)
        end
    end
    choose(ui.groupDropdown, "none")
    if interrupted then framesUntil(function() return parked end)
    else framesUntil(function() return events[#events].group == "" end) end
    choose(ui.sortDropdown, "item")
    framesUntil(function() return events[#events].list == "22334,18718" end)
    if interrupted then
        assert(not ui.gearWorkError, "The cooperative filter layout failed at its yield")
        for index = first + 1, #events do
            assert(events[index].list == "22334,18718" and events[index].group == "",
                "A suspended layout published the superseded filter revision")
        end
    end
    local ascending = events[#events]
    assert(not ascending.complete and ui.currentWorkspaceTarget.request == request)
    assert(state.groupBy == "none" and state.sort == "item" and state.sortDirection == "asc")
    local beforeCompletion = #events
    readyToEquip = true
    framesUntil(function() return events[#events] and events[#events].complete end)
    for index = beforeCompletion + 1, #events do
        local record = events[index]
        assert(record.list == (record.complete and "18718" or "22334,18718") and record.group == ""
            and record.mode == "phase" and record.columns == tableBefore.columns,
            "A publication replaced the selected list presentation")
    end
    assert(ui.currentWorkspaceTarget.request == request and state.groupBy == "none" and state.sort == "item"
        and state.sortDirection == "asc", "Completing availability changed the selected presentation")
    print("pass pending availability uses the selected grouping and sort")
    return
end

readyToEquip = true
framesUntil(function() return events[#events] and events[#events].complete end)
local settled = events[#events]
assert(settled.mode == "phase" and settled.columns == tableBefore.columns,
    "Available now replaced the gear table when the same request completed")
assert(settled.list == "18718", "Available now published the wrong item membership")
assert(tableBefore.status == "Checking available upgrades…", "Pending acquisition work was not visible")
for _, event in ipairs(events) do
    assert(event.mode == "phase" and event.columns == tableBefore.columns, "An intervening publication lost its header")
    for id, paint in pairs(event.painted) do
        assert(paint.texture == 100000 + id, "Published row has wrong artwork")
        assert(paint.color, "Published row lost its rarity color")
        assert(paint.grade ~= "", "The gear grade was not painted")
        assert(paint.source ~= "", "Acquisition details were not painted")
    end
end
assert(settled.painted[helm], "The available item was absent from the painted viewport")
assert(ui.upgradesViewButton:IsVisible() and ui.sortDropdown:IsVisible() and ui.groupDropdown:IsVisible(),
    "The availability filter hid the toolbar's sort or grouping")

if case == "settings-routes" then
    return dofile(suite .. "replay_forever_settings_routes.lua")(H, addon, ui, events, tableBefore.columns, arg[4])
end
if case == "launcher" then
    return dofile(suite .. "replay_forever_launcher.lua")(H, addon, ui, events, tableBefore.columns, arg[4])
end

if case == "yielding-controls" then
    return dofile(suite .. "replay_forever_refresh_controls.lua")(H, addon, ui)
end

if case == "acquisition" then
    local request = assert(ui.currentWorkspaceTarget.request)
    local function currentRow()
        for _, frame in ipairs(ui.activeRenderFrames or {}) do
            if frame:IsVisible() and frame.boundData and frame.boundData.item_id == helm then return frame end
        end
        error("The confirmed gear row was absent")
    end
    local row = currentRow()
    assert(row.availableAction and row.availableAction.priority == 1)
    local cell = assert(row.cellHovers.acquisition)
    local function includesAction(text)
        return text:find("Equip now", 1, true) and text:find("In your bags", 1, true)
    end
    assert(cell:IsVisible() and includesAction(cell.label.fullText), cell.label.fullText)
    cell:GetScript("OnEnter")(cell)
    local tooltip = H.tooltipText(GameTooltip)
    assert(includesAction(tooltip), tooltip)
    cell:GetScript("OnLeave")(cell)
    cell:GetScript("OnMouseUp")(cell, "LeftButton")
    H.settle()
    assert(ui:IsInspectorVisible() and ui.selectedItemId == helm
        and ui.selectedItemData.stat_identity == tostring(helm) and ui.selectedItemMode == "phase")
    assert(ui.detailsCloseButton:IsVisible())
    ui.detailsCloseButton:Click()
    H.settle()
    assert(not ui:IsInspectorVisible() and ui.currentWorkspaceTarget.request == request)
    assert(ui:GetViewState().availableNow and ui.stickyHeaderMode == "phase" and currentRow().availableAction)
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    print("pass available row acquisition and item inspector")
    return
end

local request = ui.currentWorkspaceTarget.request
local filters, state = ui:GetFilters(), ui:GetViewState()
local bar = ui.fixedActiveFilterBar
local removed
for _, card in ipairs(bar.chipButtons) do
    if card:IsVisible() and card.clear.chip.label == "Hide worse than owned" then
        card.clear:Click()
        removed = true
        break
    end
end
assert(removed, "The saved hide-worse filter chip was unavailable")
framesUntil(function() return not ui.browseDisplayPending and ui.guideStage == nil end)
assert(filters.hideWorseThanOwned == false and filters.ownedState == "missing" and state.availableNow == true,
    "Clearing one filter changed another choice")
assert(events[#events].list == "18718" and events[#events].mode == "phase")
assert(bar.clearButton:IsVisible(), "The Clear all control was unavailable")
bar.clearButton:Click()
framesUntil(function() return not ui.browseDisplayPending and ui.guideStage == nil end)
assert(filters.ownedState == "all" and not state.availableNow, "Clear all did not clear the availability filter")
assert(state.sort == "stat_rank" and state.sortDirection == "asc" and state.groupBy == "slot"
    and ui:GetSelection().tab == "By Slot", "Clear all changed view, sort or grouping")
assert(ui.currentWorkspaceTarget.request == request, "Clearing display filters restarted preparation")
assert(events[#events].list == "18718,22334" and events[#events].columns == tableBefore.columns)
local publication = #events
for _ = 1, 60 do H.now = H.now + 1/60; H.tick() end
assert(#events == publication, "Leaving the settled window untouched unexpectedly republished the table")
assert(#H.errors == 0, table.concat(H.errors, "\n"))
print("pass Available now, one-filter clear and Clear all")

if case == "hidden-items" then
    return dofile(suite .. "replay_forever_hidden_items.lua")(H, addon, ui)
end
if case == "hidden-filters" then
    return dofile(suite .. "replay_forever_hidden_filters.lua")(H, addon, ui, events, tableBefore.columns, arg[4])
end
if case == "wishlist" then
    return dofile(suite .. "replay_forever_wishlist.lua")(H, addon, ui, assert(arg[4]), wishlistMenu, wishlistOptions, wishlistMouse, arg[8])
end
if case == "slot-events" then
    return dofile(suite .. "replay_forever_slot_events.lua")(H, addon, ui, events, tableBefore.columns)
end
if case == "slot-picker" then
    return dofile(suite .. "replay_forever_slot_picker.lua")(H, ui, events, tableBefore.columns, arg[4], escape)
end
if case == "slot-picker-escape" then
    return dofile(suite .. "replay_forever_slot_escape.lua")(H, ui, escape)
end
if case == "search-focus" or case == "search-combat" then
    return dofile(suite .. "replay_forever_search_focus.lua")(H, ui, events, tableBefore.columns, arg[4], case == "search-combat")
end
if case == "connected" then
    return dofile(suite .. "replay_forever_connected.lua")(H, addon, ui, events, tableBefore.columns, arg[4])
end
local trackCombat = case == "combat-transitions"
if case ~= "transitions" and not trackCombat then return end
if trackCombat then InCombatLockdown = function() return H.inCombat == true end end

-- Each dimension remains persistent across the direct actions below. This is
-- the settled two-item view. Cold preparation and other views are separate
-- obligations, so these pairs cannot stand in for the full addon model.
local function key(available, worse, drawer)
    return (available and "1" or "0") .. (worse and "1" or "0") .. (drawer and "1" or "0")
end
local function observed()
    local state = ui:GetViewState()
    local filterState = key(state.availableNow, ui:GetFilters().hideWorseThanOwned, ui.filterDrawerOpen)
    if trackCombat then return filterState .. (InCombatLockdown() and "1" or "0") end
    return filterState
end
local function chip(label)
    for _, card in ipairs(ui.fixedActiveFilterBar.chipButtons) do
        if card:IsVisible() and card.clear.chip.label == label then return card.clear end
    end
end
local actions = {
    {name = "available", control = function() return ui.upgradesViewButton end,
        predict = function(a, w, d) return key(not a, w, d) end},
    {name = "drawer", control = function() return ui.filterToggleButton end,
        predict = function(a, w, d) return key(a, w, not d) end},
    {name = "worse", control = function() return ui.hideWorseCheckbox end,
        predict = function(a, w, d) if d then return key(a, not w, d) end end},
    {name = "clearWorse", control = function() return chip("Hide worse than owned") end,
        predict = function(a, w, d) if w then return key(a, false, d) end end},
    {name = "clearAll", control = function() return ui.fixedActiveFilterBar.clearButton end,
        predict = function(a, w) if a or w then return "000" end end},
}
local states = {"000", "001", "010", "011", "100", "101", "110", "111"}
if trackCombat then
    actions[#actions + 1] = {name = "enterCombat", combat = true, event = "PLAYER_REGEN_DISABLED"}
    actions[#actions + 1] = {name = "leaveCombat", combat = false, event = "PLAYER_REGEN_ENABLED"}
    local combinations = {}
    for _, filters in ipairs(states) do
        combinations[#combinations + 1] = filters .. "0"
        combinations[#combinations + 1] = filters .. "1"
    end
    states = combinations
end
local function expected(state, action)
    if action.event then
        if (state:sub(4, 4) == "1") ~= action.combat then
            return state:sub(1, 3) .. (action.combat and "1" or "0")
        end
        return
    end
    local filters = action.predict(state:sub(1, 1) == "1", state:sub(2, 2) == "1", state:sub(3, 3) == "1")
    return filters and filters .. state:sub(4)
end
local function click(action, from)
    assert(observed() == from, "The action started from the wrong UI state")
    local destination = expected(from, action)
    local before = #events
    if action.event then
        if destination then
            H.inCombat = action.combat
            H.fireEvent(action.event)
        end
    else
        local control = action.control()
        local visible = control and control:IsVisible() and control:IsEnabled()
        assert(not not visible == (destination ~= nil), "Control availability disagrees with the model: " .. action.name)
        if visible then control:Click() end
    end
    framesUntil(function()
        local projection = request.displayProjection
        return not ui.browseDisplayPending and ui.guideStage == nil and not ui.layoutScheduled
            and not (projection and projection.job)
    end)
    local actual = observed()
    assert(actual == (destination or from), "Observed transition " .. from .. " " .. action.name .. " " .. actual)
    local expectedRows = actual:sub(1, 1) == "1" and "18718" or "18718,22334"
    for index = before + 1, #events do
        local event = events[index]
        assert(event.list == expectedRows and event.mode == "phase" and event.columns == tableBefore.columns,
            "A filter transition published a different table before settling")
    end
    assert(events[#events].list == expectedRows and events[#events].mode == "phase",
        "A filter transition settled on the wrong table")
    return actual
end
local function pathsFrom(from)
    local queue, paths = {from}, {[from] = {}}
    local nextIndex = 1
    while nextIndex <= #queue do
        local start = queue[nextIndex]
        nextIndex = nextIndex + 1
        for _, action in ipairs(actions) do
            local finish = expected(start, action)
            if finish and not paths[finish] then
                local path = {unpack(paths[start])}
                path[#path + 1], paths[finish] = action, path
                queue[#queue + 1] = finish
            end
        end
    end
    return paths
end
local function follow(path)
    local names = {}
    for _, action in ipairs(path) do
        click(action, observed())
        names[#names + 1] = action.name
    end
    return table.concat(names, ",")
end
local routes = {}
for _, from in ipairs(states) do routes[from] = pathsFrom(from) end
local requested = arg[4]
assert(not requested or routes[requested], "Unknown transition source state")
for _, from in ipairs(requested and {requested} or states) do
    for _, action in ipairs(actions) do
        follow(assert(routes[observed()][from]))
        local finish = click(action, from)
        print(table.concat({"model", "direct", from, action.name, expected(from, action) or "unavailable", finish}, "\t"))
    end
    for _, to in ipairs(states) do
        follow(assert(routes[observed()][from]))
        local path = follow(assert(routes[from][to]))
        assert(observed() == to)
        print(table.concat({"model", "pair", from, path, to, observed()}, "\t"))
    end
end
