-- Follow stock Gear Guide searches, the vendor disclosures, and Settings.
io.stdout:setvbuf("line")
local root, build, clientSearch = assert(arg[1]), assert(arg[2]), assert(arg[3])
local H = dofile("tests/lua_ui_harness.lua")
local deferGeometry = arg[4] == "missing-geometry"
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 56 end

if clientSearch ~= "-" then
    dofile(clientSearch)
    local createFrame = CreateFrame
    CreateFrame = function(kind, name, parent, template, ...)
        local frame = createFrame(kind, name, parent, template, ...)
        if template == "SearchBoxTemplate" then
            frame.searchIcon = frame:CreateTexture()
            frame:SetScript("OnEditFocusGained", SearchBoxTemplate_OnEditFocusGained)
            frame:SetScript("OnEditFocusLost", SearchBoxTemplate_OnEditFocusLost)
            frame:SetScript("OnTextChanged", SearchBoxTemplate_OnTextChanged)
            frame:SetScript("OnEnterPressed", EditBox_ClearFocus)
        end
        return frame
    end
end

local ui = H.loadForeverPackage(root)
local addon = BigBiSList
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("leveling")
addon:SetSelection("Paladin", "Retribution", "LEVELING", "Gear Guide")
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 1060, 790, false
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
SlashCmdList.BIGBISLIST("")
H.settle()

local shoulders = {
    id = 4835, name = "Elite Shoulders", rows = "4835,227888", where = "Stonetalon Mountains",
    source = "Buy from Nizzik · 1g 5s 50c", disclosure = "Other sellers (1)",
    sellers = {"Vendor: Wenna Silkbeard\nArea: Wetlands - Price recorded at Friendly standing. Limited vendor stock."
        .. "\nCost: 1g 5s 50c\nFaction: Alliance"},
}
local sword = {
    id = 2529, name = "Zweihander", rows = "2529", where = "Winterspring",
    source = "Buy from Wixxrak · 6g 50s 31c", disclosure = "Other sellers (2)",
    sellers = {"Vendor: Gibbert\nArea: Un'Goro Crater\nCost: 6g 50s 31c",
        "Vendor: Jutak\nArea: Stranglethorn Vale\nCost: 6g 50s 31c"},
}

local function visibleDetails(kind)
    local found
    for _, widget in ipairs(ui.detailsWidgetPools[kind] or {}) do
        if widget:IsVisible() and (kind ~= "source-routes" or widget.sectionKey:match(":other%-sellers$")) then
            assert(not found, "More than one " .. kind .. " from different items is visible")
            found = widget
        end
    end
    return found
end

local function row(candidate)
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        if frame:IsVisible() and frame.boundData and frame.boundData.item_id == candidate.id then return frame end
    end
end

local function rowIDs()
    local ids = {}
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        if frame:IsVisible() and frame.boundData and frame.boundData.item_id then
            ids[#ids + 1] = frame.boundData.item_id
        end
    end
    return table.concat(ids, ",")
end

local function setSearch(value)
    local box = assert(ui.searchBox)
    assert(box:IsVisible())
    box:SetFocus()
    if clientSearch ~= "-" then box:GetScript("OnEditFocusGained")(box) end
    box:SetText(value)
    box:GetScript("OnTextChanged")(box, true)
    box:GetScript("OnEnterPressed")(box)
    if clientSearch ~= "-" then box:GetScript("OnEditFocusLost")(box) end
    assert(not box:HasFocus(), "The search Enter callback left the field focused")
end

local function inspect(candidate)
    local frame = assert(row(candidate), "The exact Guide row is not visible")
    frame:GetScript("OnMouseUp")(frame, "LeftButton")
end

local function checkTable(candidate)
    local actual = rowIDs()
    assert(ui.contentHeaderHost:IsVisible() and ui.stickyHeaderMode == "leveling" and actual == candidate.rows,
        "The matching Gear Guide search changed its rows or header: " .. actual)
end

local function checkDetails(candidate, expanded)
    local identity = assert(visibleDetails("identity"), "The selected seller lost its visible identity")
    local group = assert(visibleDetails("source-routes"), "The selected seller lost its disclosure")
    local compare = ui.detailsCompareButton
    assert(ui.details:IsVisible() and ui.selectedItemId == candidate.id and identity.name:GetText() == candidate.name
        and compare:IsVisible() and compare.boundData.item_id == candidate.id and compare:IsEnabled(), "Wrong item or Compare")
    assert(group.sectionKey == "item:" .. candidate.id .. ":other-sellers" and group.header.label.fullText == candidate.disclosure)
    local fields = {}
    for _, pane in ipairs(ui.detailsWidgetPools.fields or {}) do
        if pane:IsVisible() then
            for _, field in ipairs(pane.fields or {}) do
                if field.label:IsVisible() and field.value:IsVisible() then
                    fields[field.label:GetText()] = field.value:GetText()
                end
            end
        end
    end
    assert(fields.Source == candidate.source and fields["Where to go"] == candidate.where, "Wrong primary seller or area")
    local sellers = {}
    for _, text in ipairs(group.routeTexts) do
        if text:IsVisible() then sellers[#sellers + 1] = text:GetText() end
    end
    assert(table.concat(sellers, "\n") == table.concat(expanded and candidate.sellers or {}, "\n"),
        "The selected item's vendor route disclosure is missing, stale, or out of order")
    return group
end

local function checkEmptyDetails(geometryPending)
    assert(ui.details:IsVisible() and ui.selectedItemId == nil, "The new query should leave the inspector open without an item")
    assert(not visibleDetails("identity") and not visibleDetails("source-routes")
        and not ui.detailsCompareButton:IsVisible() and ui.detailsCompareButton.boundData == nil,
        "A retired Guide selection left its item, sellers or Compare visible")
    if not geometryPending then
        assert(visibleDetails("empty"), "A visible empty inspector lost the existing selection prompt")
    end
end

local function draw(stage, check)
    local tick, draws = H.tick, 0
    function H.tick(...)
        local active = tick(...)
        draws = draws + 1
        check(draws == 1 and "first" or "intervening")
        return active
    end
    H.now = H.now + 1 / 60
    H.tick()
    H.settle()
    H.tick = tick
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    check("settled")
    print("seller-search", stage, draws)
end

setSearch(shoulders.name)
H.settle()
checkTable(shoulders)
inspect(shoulders)
draw("shoulders", function() checkTable(shoulders); checkDetails(shoulders, false) end)
checkDetails(shoulders, false).header:Click()
draw("shoulders-sellers", function() checkDetails(shoulders, true) end)
setSearch(shoulders.name)
draw("unchanged search", function() checkTable(shoulders); checkDetails(shoulders, true) end)

local scroll, width = ui.detailsScroll, ui.detailsScroll.GetWidth
if deferGeometry then
    function scroll:GetWidth() return 0 end
end
setSearch(sword.name)
local publishedSword = false
draw("different search", function(phase)
    local matching = rowIDs() == sword.rows
    if matching then
        checkTable(sword)
        checkEmptyDetails(deferGeometry)
        if not publishedSword then print("seller-search-first-matching", phase, sword.rows) end
        publishedSword = true
    else
        assert(not publishedSword and phase ~= "settled", "The new Guide projection did not remain visible")
        checkTable(shoulders)
        checkDetails(shoulders, true)
    end
end)
assert(publishedSword, "The Guide search never published its requested item")
if deferGeometry then
    scroll.GetWidth = width
    scroll:GetScript("OnSizeChanged")(scroll, scroll:GetWidth(), scroll:GetHeight())
    draw("restored geometry", function() checkTable(sword); checkEmptyDetails() end)
end

inspect(sword)
draw("sword", function() checkTable(sword); checkDetails(sword, false) end)
checkDetails(sword, false).header:Click()
draw("sword-sellers", function() checkDetails(sword, true) end)
ui.settingsButton:Click()
draw("settings", function()
    assert(ui.settingsPanel:IsVisible() and ui.settingsBackButton.label:GetText() == "Back to Details"
        and not ui.details:IsVisible() and not ui.detailsCompareButton:IsVisible())
end)
ui.settingsBackButton:Click()
draw("settings return", function() checkTable(sword); checkDetails(sword, true) end)

setSearch("No such Guide item 839214")
local publishedEmpty = false
draw("empty search", function(phase)
    if (ui.emptyLabel and ui.emptyLabel:IsVisible()) or (ui.renderModel and ui.renderModel.rowCount == 0) then
        assert(rowIDs() == "" and not ui.contentHeaderHost:IsVisible() and ui.resultCountText:GetText() == "0 results")
        checkEmptyDetails()
        if not publishedEmpty then print("seller-search-first-matching", phase, "empty") end
        publishedEmpty = true
    else
        assert(not publishedEmpty and phase ~= "settled", "The empty search did not remain visible")
        checkTable(sword)
        checkDetails(sword, true)
    end
end)
assert(publishedEmpty, "The Guide search never published its empty result")

setSearch(shoulders.name)
H.settle()
checkTable(shoulders)
checkEmptyDetails()
inspect(shoulders)
draw("reselect shoulders", function() checkTable(shoulders); checkDetails(shoulders, true) end)
