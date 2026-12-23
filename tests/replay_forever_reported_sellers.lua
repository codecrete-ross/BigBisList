-- Follow reported vendor leads through the selected item's actual Details controls.
io.stdout:setvbuf("line")
local runtime, build, pin, inputLua, inputXml = unpack(arg)
assert(inputXml)
local H = dofile("tests/lua_ui_harness.lua")
local xmlFile = assert(io.open(inputXml))
local xml = xmlFile:read("*a")
xmlFile:close()
local template = assert(xml:match('<EditBox name="SearchBoxTemplate".-</EditBox>'))
for _, binding in ipairs({
    'mixin="ClearButtonMixin"',
    '<OnEnterPressed function="EditBox_ClearFocus"/>',
    '<OnEditFocusGained function="SearchBoxTemplate_OnEditFocusGained"/>',
    '<OnEditFocusLost function="SearchBoxTemplate_OnEditFocusLost"/>',
    '<OnTextChanged function="SearchBoxTemplate_OnTextChanged"/>',
}) do assert(template:find(binding, 1, true), "Pinned SearchBox scripts changed " .. binding) end
dofile(inputLua)
local createFrame = CreateFrame
local searchClears = 0
SOUNDKIT = SOUNDKIT or {}
SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON = 2
PlaySound = function(sound)
    if sound == SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then searchClears = searchClears + 1 end
end
function CreateFrame(kind, name, parent, template, ...)
    local frame = createFrame(kind, name, parent, template, ...)
    if template ~= "SearchBoxTemplate" then return frame end
    frame.searchIcon = frame:CreateTexture()
    frame:SetScript("OnEditFocusGained", SearchBoxTemplate_OnEditFocusGained)
    frame:SetScript("OnEditFocusLost", SearchBoxTemplate_OnEditFocusLost)
    frame:SetScript("OnTextChanged", SearchBoxTemplate_OnTextChanged)
    frame:SetScript("OnEnterPressed", EditBox_ClearFocus)
    frame.clearButton:SetScript("OnClick", ClearButtonMixin.OnClick)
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
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
H.itemNames[226969] = "Soulforge Spaulders"
H.itemNames[19325] = "Don Julio's Band"
H.itemNames[19323] = "The Unstoppable Force"
dofile("tests/forever_native_scroll.lua")(pin, "BigBiSListDetailsScroll")
local ui = H.loadForeverPackage(runtime)
local addon = BigBiSList
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 1160, 540, false
local view = ui:GetViewState("By Slot")
view.groupBy, view.sort, view.sortDirection, view.availableNow = "slot", "stat_rank", "asc", false
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
dofile("tests/forever_native_chat.lua")(pin)("/bbl")
H.settle()

local function ready(frame)
    return frame and frame:IsVisible() and frame:IsEnabled()
end
local function click(frame)
    assert(ready(frame), "The required player control is unavailable")
    frame:Click("LeftButton")
end
local function search(id)
    local box = ui.searchBox
    assert(ready(box))
    if box:GetText() ~= "" then
        local clears = searchClears
        click(box.clearButton)
        assert(searchClears == clears + 1, "Native search clear was not called")
    end
    box:SetFocus()
    box:Insert(tostring(id))
    box:GetScript("OnEnterPressed")(box)
    assert(not box:HasFocus(), "Native Enter lost the search focus reset")
end
local function row(id)
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        if ready(frame) and ui:IsCurrentRenderFrame(frame) and frame.boundData and frame.boundData.item_id == id then
            return frame
        end
    end
end
local function disclosure()
    for _, block in ipairs(ui.detailsWidgetPools["source-routes"] or {}) do
        if block:IsVisible() and block.sectionKey and block.sectionKey:match(":reported%-sellers$") then return block end
    end
end
local function sellerText(block)
    local lines = {}
    for _, label in ipairs(block.routeTexts) do
        if label:IsVisible() then lines[#lines + 1] = label:GetText() end
    end
    return lines
end
local function inspect(id, name)
    assert(ui.details:IsVisible() and ui.selectedItemMode == "phase" and ui.selectedItemId == id
        and ui.stickyHeaderMode == "phase" and row(id), "Details or the By Slot row uses the wrong item")
    local identity = assert(ui.detailsIdentity)
    assert(identity:IsVisible() and identity.name:GetText():gsub("%s+", " ") == name
        and identity.name.fullText == name and identity.menu.itemId == id,
        ("The visible Details header is for another item: %s/%s/%s"):format(
            tostring(identity.name:GetText()), tostring(identity.name.fullText), tostring(identity.menu.itemId)))
    local block = assert(disclosure(), "The selected item has no reported seller disclosure")
    assert(block.sectionKey == "item:" .. id .. ":reported-sellers", "A recycled vendor disclosure has the wrong item")
    return block
end
local unknown = "Unavailable in committed source data"
local function seller(vendor, area, faction)
    return "Vendor: " .. vendor .. "\nArea: " .. area .. "\nCost: " .. unknown .. (faction and "\nFaction: " .. faction or "")
end
local stormpike = seller("Thanthaldis Snowgleam", "Alterac Mountains", "Alliance")
local facts = {
    { id = 226969, name = "Soulforge Spaulders", slot = "Shoulder", sellers = { seller("Deliana", "Ironforge", "Alliance") } },
    { id = 19325, name = "Don Julio's Band", slot = "Ring", sellers = { seller(unknown, unknown), stormpike } },
    { id = 19323, name = "The Unstoppable Force", slot = "Two Hand", sellers = { stormpike } },
}
local function printPaint(id, action, phase, expected, observed)
    print("reported-display", id, action, phase, (tostring(expected):gsub("\n", "\\n")),
        (tostring(observed):gsub("\n", "\\n")))
    -- Windows can interleave the assertion on stderr with a buffered row.
    io.stdout:flush()
end
local function sampleTransition(id, action, observation)
    local tick = H.tick
    local frames = 0
    function H.tick(...)
        local didWork = tick(...)
        frames = frames + 1
        local expected, observed = observation(false)
        printPaint(id, action, frames == 1 and "first" or "intervening", expected, observed)
        assert(expected == observed, "Wrong reported seller publication in " .. action)
        return didWork
    end
    H.now = H.now + 1 / 60
    H.settle()
    H.tick = tick
    assert(frames > 0, "No visible-frame check for " .. action)
    local expected, observed = observation(true)
    printPaint(id, action, "settled", expected, observed)
    assert(expected == observed, "Wrong reported seller publication in " .. action)
end
for _, item in ipairs(facts) do
    local id = item.id
    local heading = "Additional reported sellers (" .. #item.sellers .. ")"
    local offset = 0
    local function details(expanded)
        return function()
            local block = inspect(id, item.name)
            assert(ready(ui.detailsCompareButton), "The selected item lost its Compare control")
            local expected = {heading}
            if expanded then
                for _, route in ipairs(item.sellers) do expected[#expected + 1] = route end
            end
            local observed = {block.header.label.fullText}
            for _, route in ipairs(sellerText(block)) do observed[#observed + 1] = route end
            return table.concat(expected, "\n/\n") .. "\nscroll=" .. offset,
                table.concat(observed, "\n/\n") .. "\nscroll=" .. ui.detailsScroll:GetVerticalScroll()
        end
    end
    local function settings()
        assert(not ui.details:IsVisible() and not disclosure() and ui.settingsPanel:IsVisible())
        assert(not ready(ui.detailsCompareButton), "A hidden Compare control remained actionable")
        return "Back to Details", ui.settingsBackButton.label:GetText()
    end
    local function comparison(settled)
        assert(not ui.details:IsVisible() and not disclosure() and ui.comparisonFrame:IsVisible())
        assert(not ready(ui.detailsCompareButton), "A hidden Details control remained actionable over Compare")
        local state = assert(ui.slotComparison)
        assert(state.compact and state.slot == item.slot and state.focusKey == tostring(id), "Compare opened for a different item or slot")
        local expected = "Compare " .. item.slot .. " | Back to Details"
        local observed = ui.comparisonTitle:GetText() .. " | " .. ui.comparisonBackButton.label:GetText()
        if state.poolJob then
            assert(not settled and #state.entries == 1 and state.entries[1].title == "Comparing gear for this slot…",
                "Pending Compare used the wrong placeholder or did not settle")
        else
            local candidates = 0
            for _, entry in ipairs(state.entries) do
                if entry.kind == "row" then candidates = candidates + 1 end
            end
            assert(candidates > 0, "Compare did not publish gear rows")
        end
        return expected, observed
    end
    search(id)
    H.settle()
    click(assert(row(id), "Exact search did not show the required row").iconButton)
    sampleTransition(id, "openDetails", details(false))
    click(inspect(id, item.name).header)
    sampleTransition(id, "expandSellers", details(true))
    local scroll = ui.detailsScroll
    offset = 45
    assert(scroll:GetVerticalScrollRange() >= offset and ready(scroll.ScrollBar))
    scroll.ScrollBar:SetValue(offset)
    sampleTransition(id, "scroll", details(true))
    click(ui.detailsCompareButton)
    sampleTransition(id, "openCompare", comparison)
    click(ui.comparisonBackButton)
    sampleTransition(id, "returnCompare", details(true))
    click(ui.settingsButton)
    sampleTransition(id, "openSettings", settings)
    click(ui.settingsBackButton)
    sampleTransition(id, "returnSettings", details(true))
    click(inspect(id, item.name).header)
    sampleTransition(id, "collapseSellers", details(false))
    click(ui.detailsCloseButton)
    sampleTransition(id, "closeDetails", function()
        assert(not ui.details:IsVisible() and not disclosure() and not ready(ui.detailsCompareButton))
        return item.id, assert(row(id)).boundData.item_id
    end)
end
assert(#H.errors == 0, table.concat(H.errors, "\n"))
print("reported-sellers-pass", #facts * 9)
