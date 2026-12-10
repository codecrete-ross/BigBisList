-- Follow the native scroll callback and the normal workspace and Settings controls.
local root, start, client, build = assert(arg[1]), assert(arg[2]), arg[3], arg[4] or "71309"
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
-- XML creation and the engine's stable Slider value live outside Lua.
local function bindPinnedContentScroll(client)
    local stem = client .. "/Interface/AddOns/Blizzard_SharedXML/SecureScrollTemplates"
    local stream = assert(io.open(stem .. ".xml", "rb"))
    local xml = stream:read("*a")
    stream:close()
    for _, binding in ipairs({
        '<ScrollFrame name="UIPanelScrollFrameTemplate" virtual="true" inherits="UIPanelScrollFrameCodeTemplate">',
        '<Slider name="$parentScrollBar" inherits="UIPanelScrollBarTemplate" parentKey="ScrollBar">',
        '<OnLoad function="UIPanelScrollFrame_OnLoad"/>',
        '<OnScrollRangeChanged function="ScrollFrame_OnScrollRangeChanged"/>',
        '<OnVerticalScroll function="ScrollFrame_OnVerticalScroll"/>',
        '<OnValueChanged function="UIPanelScrollBar_OnValueChanged"/>',
    }) do assert(xml:find(binding, 1, true), "The pinned ScrollFrame template changed " .. binding) end
    local native = setmetatable({GetCurrentEnvironment = function() return _G end}, {__index = _G})
    setfenv(assert(loadfile(stem .. ".lua")), native)()
    local create = CreateFrame
    CreateFrame = function(kind, name, parent, template, ...)
        local frame = create(kind, name, parent, template, ...)
        if name ~= "BigBiSListContentScroll" then return frame end
        assert(kind == "ScrollFrame" and template == "UIPanelScrollFrameTemplate")
        local bar = create("Slider", name .. "ScrollBar", frame, "UIPanelScrollBarTemplate")
        frame.ScrollBar = bar
        bar.ScrollUpButton = create("Button", name .. "ScrollBarScrollUpButton", bar)
        bar.ScrollDownButton = create("Button", name .. "ScrollBarScrollDownButton", bar)
        bar.ThumbTexture = bar:CreateTexture()
        local setValue = bar.SetValue
        function bar:SetValue(value)
            local minimum, maximum = self:GetMinMaxValues()
            value = math.max(minimum, math.min(value, maximum))
            if value ~= self:GetValue() then setValue(self, value) end
        end
        local setScroll = frame.SetVerticalScroll
        function frame:SetVerticalScroll(offset)
            if offset ~= self:GetVerticalScroll() then setScroll(self, offset) end
        end
        frame:SetScript("OnScrollRangeChanged", native.ScrollFrame_OnScrollRangeChanged)
        frame:SetScript("OnVerticalScroll", native.ScrollFrame_OnVerticalScroll)
        bar:SetScript("OnValueChanged", native.UIPanelScrollBar_OnValueChanged)
        function frame:UpdateScrollChildRect()
            local range = self:GetVerticalScrollRange()
            if range ~= self.lastNativeRange then
                self.lastNativeRange = range
                self:GetScript("OnScrollRangeChanged")(self, 0, range)
            end
        end
        native.UIPanelScrollFrame_OnLoad(frame)
        return frame
    end
end

if client then bindPinnedContentScroll(client) end
local ui = H.loadForeverPackage(root)
local addon = BigBiSList
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 1060, 650, false
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
SlashCmdList.BIGBISLIST("")
H.settle()

local char = addon:GetCharacterDB()
local listContext, column = ui:GetNavigationContextKey(), ui.stickyHeaderMode
local offsets = {["0"] = 0, ["1"] = 512}
assert(ui.renderModel.rowCount > 20 and ui.contentScroll:GetVerticalScrollRange() > offsets["1"] and column == "phase")
local originalFilters = ui:GetFilters("By Slot")
local originalState = ui:GetViewState("By Slot")
local sort, direction, group, availability = originalState.sort, originalState.sortDirection, originalState.groupBy, originalState.availableNow
local source = ui.renderModel.sourceModel or ui.renderModel
local expectedRows = {}
for digit, offset in pairs(offsets) do
    ui:VisitListEntries(source, offset, offset + ui.contentScroll:GetHeight(), function(entry)
        if entry.kind == "row" and entry.data and entry.bottom > offset then
            expectedRows[digit] = {key = ui:GetRowKey(entry.data, "phase"), item = entry.data.item_id}
            return false
        end
    end)
    assert(expectedRows[digit], "The fixed list must have a distinct item at each viewport")
end
assert(expectedRows["0"].key ~= expectedRows["1"].key)
if client then
    -- The unfiltered Retribution table in the verified 71346 reference
    -- starts with these items at the two selected scroll positions.
    local fixed = {
        ["0"] = {item = 12640, key = "published\031Paladin/Retribution/1\0311:1"},
        ["1"] = {item = 12587, key = "published\031Paladin/Retribution/1\0311:9"},
    }
    for position, row in pairs(fixed) do
        assert(expectedRows[position].key == row.key and expectedRows[position].item == row.item,
            "The settled By Slot rows differ from the archived viewport reference")
    end
    expectedRows = fixed
end

local function checkViewport(position, pending)
    local scroll = ui.contentScroll
    local offset = offsets[position]
    local drawnOffset, first = scroll:GetVerticalScroll()
    for _, frame in ipairs(ui.activeRenderFrames) do
        local entry = frame.__bigBisBoundRenderEntry
        if frame:IsVisible() and entry and entry.kind == "row" and entry.data and entry.bottom > drawnOffset
            and entry.top < drawnOffset + scroll:GetHeight() and (not first or entry.top < first.__bigBisBoundRenderEntry.top) then
            first = frame
        end
    end
    if not first and pending then return false end
    assert(math.abs(drawnOffset - offset) < 1,
        ("By Slot scroll returned to %.1f instead of %.1f"):format(drawnOffset, offset))
    assert(ui.renderModel.contextKey == listContext and ui.stickyHeaderMode == column and scroll:IsVisible()
        and ui.contentHeaderHost:IsVisible(), "The viewport lost its gear table headers")
    assert(first and ui:IsCurrentRenderFrame(first) and first.iconButton.itemId == expectedRows[position].item
        and ui:GetRowKey(first.boundData, "phase") == expectedRows[position].key, "The visible row did not follow the retained scroll")
    return true
end

local actions = {"slash", "list", "wishlist", "settings", "back", "top", "down"}
local states = {}
for _, pane in ipairs({"L", "W", "S", "T", "l", "w", "s", "t"}) do
    for _, scroll in ipairs({"0", "1"}) do states[#states + 1] = pane .. scroll end
end
local function expected(state, action)
    local pane, scroll = state:match("(.)(.)")
    local open = pane:upper() == pane
    if action == "slash" then return (open and pane:lower() or pane:upper()) .. scroll end
    if not open then return end
    if action == "settings" then return (pane == "L" and "S" or pane == "W" and "T" or pane) .. scroll end
    if action == "back" and (pane == "S" or pane == "T") then return (pane == "S" and "L" or "W") .. scroll end
    if (pane == "L" or pane == "W") and (action == "list" or action == "wishlist") then
        return (action == "list" and "L" or "W") .. scroll
    end
    if pane == "L" and (action == "top" or action == "down") then return "L" .. (action == "top" and "0" or "1") end
end

local function observe()
    local list = char.selection.tab == "By Slot"
    assert(list or char.selection.tab == "Wishlist")
    local settings, open = ui.settingsSelection ~= nil, ui:IsWindowRequested()
    local pane = settings and (list and "S" or "T") or (list and "L" or "W")
    local memory = ui.navigationStates and ui.navigationStates[listContext]
    local offset = list and ui.contentScroll:GetVerticalScroll() or memory and memory.scroll or 0
    local position = math.abs(offset - offsets["1"]) < 1 and "1" or "0"
    assert(math.abs(offset - offsets[position]) < 1, "Unexpected stored list offset " .. tostring(offset))
    if open and settings then assert(ui.settingsPanel:IsVisible() and ui.settingsBackButton:IsVisible()) end
    if open and pane == "L" then checkViewport(position) end
    assert(ui:GetFilters("By Slot") == originalFilters and originalState.sort == sort and originalState.sortDirection == direction
        and originalState.groupBy == group and originalState.availableNow == availability)
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    return (open and pane or pane:lower()) .. position
end

local wanted, publications = nil, 0
local publish = ui.PublishGuidePage
function ui:PublishGuidePage(page)
    local previous = self.renderModelSerial
    publish(self, page)
    if self.renderModelSerial ~= previous and wanted and wanted:sub(1, 1) == "L" and self:GetSelection().tab == "By Slot" then
        if not client then checkViewport(wanted:sub(2, 2)) end
        publications = publications + 1
    end
end
local function available(control)
    return control and control:IsVisible() and control:IsEnabled() or false
end
local function sample(target, settled)
    local display = target
    local pane, position = target:sub(1, 1), target:sub(2, 2)
    local visible = ui.frame and ui.frame:IsVisible()
    local pending = false
    if pane == "L" then
        pending = not visible or not ui.contentScroll:IsVisible() or not checkViewport(position, not settled)
    elseif pane == "S" or pane == "T" then
        assert(visible and ui.settingsPanel:IsVisible() and available(ui.settingsBackButton),
            "The first visible Settings draw lost its body or Back control")
    elseif pane == "W" then
        assert(visible and ui:GetSelection().tab == "Wishlist"
            and (not ui.settingsPanel or not ui.settingsPanel:IsVisible()),
            "The first visible Wishlist draw showed another workspace")
        for _, frame in ipairs(ui.activeRenderFrames) do
            local entry = frame.__bigBisBoundRenderEntry
            assert(not (frame:IsVisible() and entry and entry.kind == "row" and entry.data),
                "The empty Wishlist displayed a retained gear row")
        end
    else
        assert(not visible, "Closing the workspace left the window visible")
    end
    assert(not pending or not settled, "By Slot never republished the expected viewport")
    if pending then display = "pending " .. target end
    local allowed = not settled and pane == "L" and ("one of " .. target .. "|pending " .. target) or target
    return display, allowed
end

local function perform(state, action, step, direct)
    local function record(phase, allowed, display)
        if not (step or direct) then return end
        print(table.concat({"publication", state, action, phase, allowed, display, step}, "\t"))
    end
    assert(observe() == state)
    local goal = expected(state, action)
    local control = ({list = ui.tabButtons["By Slot"], wishlist = ui.tabButtons.Wishlist,
        settings = ui.settingsButton, back = ui.settingsBackButton})[action]
    wanted = goal
    if control then
        assert(available(control) == (goal ~= nil), state .. "/" .. action .. " control availability")
        if goal then control:Click() end
    elseif action == "slash" then
        SlashCmdList.BIGBISLIST("")
        if state:sub(1, 1) == "L" then
            local saved = assert(char.preparedViewport)
            assert(saved.context == listContext and math.abs(saved.scroll - offsets[state:sub(2, 2)]) < 1,
                "Closing By Slot did not save the current viewport")
        end
    else
        local scroll = ui.contentScroll
        local scrollable = scroll:IsVisible() and scroll:GetVerticalScrollRange() >= offsets["1"]
        assert(scrollable == (goal ~= nil), state .. "/" .. action .. " scroll availability")
        if goal then
            local offset = offsets[goal:sub(2, 2)]
            if client then
                local bar = assert(scroll.ScrollBar)
                local minimum, maximum = bar:GetMinMaxValues()
                assert(bar:IsVisible() and minimum == 0 and maximum >= offsets["1"])
                assert(bar:GetScript("OnValueChanged"))
                bar:SetValue(offset)
            else scroll:SetVerticalScroll(offset) end
            checkViewport(goal:sub(2, 2))
        end
    end
    local originalTick = H.tick
    local target = goal or state
    if client then
        local painted, revision
        H.tick = function()
            local work = originalTick()
            local nextRevision = ui.renderModelSerial
            local display, allowed = sample(target, false)
            if display ~= painted or revision ~= nextRevision then
                record(not painted and "first" or "intervening", allowed, display)
                painted, revision = display, nextRevision
            end
            return work
        end
    end
    local settled, problem = pcall(H.settle)
    H.tick = originalTick
    assert(settled, problem)
    wanted = nil
    local resulting = observe()
    if client then
        local display, allowed = sample(target, true)
        record("settled", allowed, display)
    end
    assert(resulting == (goal or state), ("%s/%s expected %s, saw %s"):format(state, action, goal or state, resulting))
    return resulting, goal
end

local function routes(sourceState)
    local queue, paths, index = {sourceState}, {[sourceState] = {}}, 1
    while queue[index] do
        local state = queue[index]
        index = index + 1
        for _, action in ipairs(actions) do
            local destination = expected(state, action)
            if destination and not paths[destination] then
                local nextRoute = {unpack(paths[state])}
                nextRoute[#nextRoute + 1] = action
                paths[destination], queue[#queue + 1] = nextRoute, destination
            end
        end
    end
    return paths
end
local current = observe()
local function follow(destination)
    local sequence = assert(routes(current)[destination])
    for _, action in ipairs(sequence) do current = perform(current, action) end
    assert(current == destination)
    return table.concat(sequence, ",")
end
for _, action in ipairs(actions) do
    follow(start)
    local goal
    current, goal = perform(start, action, nil, true)
    print(table.concat({"model", "direct", start, action, goal or "unavailable", current}, "\t"))
end
if client then
    follow(start)
    dofile("tests/forever_transition_walk.lua")(start, states, routes, perform)
else
    for _, target in ipairs(states) do
        follow(start)
        local sequence = follow(target)
        print(table.concat({"model", "pair", start, sequence, target, current}, "\t"))
    end
end
print("Retained viewport publications", start, publications)
