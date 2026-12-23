-- The pinned client owns the Auctioneer interaction and result callbacks.
-- The harness supplies one reusable row and a controlled server listing.
local packageRoot, pin, build = assert(arg[1]), assert(arg[2]), assert(arg[3])
local H = dofile("tests/lua_ui_harness.lua")
local native = dofile("tests/forever_native_tooltip.lua")(H, pin)
local source = pin .. "/Interface/AddOns/"
local directory = source .. "Blizzard_AuctionHouseUI/"
local shared = directory .. "Shared/"
local function noop() end
local function read(path)
    local file = assert(io.open(path, "r"))
    local text = file:read("*a"):gsub("\r\n", "\n")
    file:close()
    return text
end
local manifest = read(directory .. "Blizzard_AuctionHouseUI.toc")
assert(manifest:match("## AllowLoadGameType:[^\n]*mainline"))
assert(manifest:match("%[Game%]\\Blizzard_AuctionData%.lua %[%s*AllowLoadGameType camelot%]"))
assert(read(pin .. "/version.txt"):match("^1%.60%.1%." .. build .. "[\r\n]"))
local declaration = read(source .. "Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua")
for _, event in ipairs({"AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "BIDS_UPDATED", "ITEM_SEARCH_RESULTS_ADDED",
    "ITEM_SEARCH_RESULTS_UPDATED"}) do
    assert(declaration:find('LiteralName = "' .. event .. '"', 1, true), event)
end

UnitClass = function() return "Paladin", "PALADIN", 2 end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
C_Container = {GetContainerNumSlots = function() return 0 end, GetContainerItemID = noop, GetContainerItemLink = noop}
local choices = {[12640] = {"Lionheart Helm", "INVTYPE_HEAD", 4}}
local function metadata(link)
    local id = tonumber(link) or tonumber(link:match("item:(%d+)"))
    return id, choices[id] or {"Item " .. id, "", 1}
end
C_Item = {
    GetItemInfo = function(link)
        local id, data = metadata(link)
        return data[1], "item:" .. id, data[3], 61, 56, "", "", 1, data[2], 134400
    end,
    GetItemInfoInstant = function(link)
        local id, data = metadata(link)
        return id, "", "", data[2], 134400, data[2] == "" and 7 or 4, 0
    end,
    IsItemDataCachedByID = function() return true end,
}
GetItemInfo, GetItemInfoInstant = C_Item.GetItemInfo, C_Item.GetItemInfoInstant
native:Configure(noop, function(link) return select(2, metadata(link))[1] end, GetInventoryItemLink)
GameTooltip:Hide()
local function mixin(target, ...)
    for index = 1, select("#", ...) do
        for key, value in pairs(select(index, ...)) do target[key] = value end
    end
    return target
end
Mixin, CreateFromMixins = mixin, function(...) return mixin({}, ...) end
function hooksecurefunc(object, method, hook)
    if type(object) == "string" then object, method, hook = _G, object, method end
    local original = assert(object[method], method)
    local function after(args, count, ...)
        hook(unpack(args, 1, count))
        return ...
    end
    object[method] = function(...) return after({...}, select("#", ...), original(...)) end
end
FrameUtil = {
    RegisterFrameForEvents = function(frame, events) for _, event in ipairs(events) do frame:RegisterEvent(event) end end,
    UnregisterFrameForEvents = function(frame, events) for _, event in ipairs(events) do frame:UnregisterEvent(event) end end,
}
local interactionConstants = read(source .. "Blizzard_APIDocumentationGenerated/PlayerInteractionManagerConstantsDocumentation.lua")
Enum.PlayerInteractionType = {Auctioneer = assert(tonumber(interactionConstants:match(
    '{ Name = "Auctioneer", Type = "PlayerInteractionType", EnumValue = (%d+) }')))}
GameLimitedMode_IsActive = function() return false end
ShowUIPanel, HideUIPanel = function(frame) frame:Show() end, function(frame) frame:Hide() end
assert(loadfile(source .. "Blizzard_UIPanels_Game/Shared/PlayerInteractionFrameManager.lua"))()
assert(loadfile(shared .. "Blizzard_AuctionHouseUI_Bootstrap.lua"))("Blizzard_AuctionHouseUI")

local results, full, loads = {}, false, 0
local row, otherRow, listing, buy, browseButton, mouseOnRow
local function pointerRow() return mouseOnRow == 2 and otherRow or row end
local closeCount, releasedCount = 0, 0
local refreshes = 0
local requiredEvents = {AUCTION_HOUSE_SHOW=true, AUCTION_HOUSE_CLOSED=true,
    ITEM_SEARCH_RESULTS_ADDED=true, ITEM_SEARCH_RESULTS_UPDATED=true, BIDS_UPDATED=true}
local function showEvent(event, ...)
    local function deliveries()
        local stats = BigBiSList.UI:GetPerformanceStats()
        local record = stats.events and stats.events["highlights/" .. event]
        return record and record.count or 0
    end
    local before = requiredEvents[event] and deliveries()
    H.fireEvent(event, ...)
    if before then assert(deliveries() == before + 1, "The addon did not receive " .. event) end
end
C_AuctionHouse = {
    CloseAuctionHouse = function()
        closeCount = closeCount + 1
        showEvent("AUCTION_HOUSE_CLOSED")
    end,
    GetItemKeyInfo = function(key) assert(key.itemID == 12640); return {isCommodity = false} end,
    GetItemKeySampleLink = function(key) assert(key.itemID == 12640); return "item:12640" end,
    GetNumItemSearchResults = function() return #results end,
    GetItemSearchResultInfo = function(_, index) return results[index] end,
    HasFullItemSearchResults = function() return full end,
    RequestMoreItemSearchResults = function() return full end,
    HasFavorites = function() return false end,
    GetNumBids = function() return 0 end,
}

local function extract(text, opener)
    return assert(text:match("(" .. opener .. ".-\nend)\n?"), opener)
end
local function from(path, methods)
    local text = read(path)
    local chunks = {}
    for _, method in ipairs(methods) do chunks[#chunks + 1] = extract(text, method) end
    return table.concat(chunks, "\n")
end

local function loadNative()
    loads = loads + 1
    local parentCode = read(shared .. "Blizzard_AuctionHouseFrame.lua")
    local parentPrelude = assert(parentCode:match("(local AUCTION_HOUSE_FRAME_EVENTS = %b{};)"))
        .. "\n" .. assert(parentCode:match("(AuctionHouseFrameDisplayMode = %b{};)"))
        .. "\n" .. assert(parentCode:match("(AuctionHouseFrameDialogs = %b{};)"))
        .. "\n" .. assert(parentCode:match("(AuctionHouseFramePopups = %b{};)"))
    AuctionHouseFrameMixin = {}
    assert(loadstring(parentPrelude .. "\n" .. from(shared .. "Blizzard_AuctionHouseFrame.lua", {
        "function AuctionHouseFrameMixin:OnShow%b()", "function AuctionHouseFrameMixin:OnHide%b()",
        "function AuctionHouseFrameMixin:SetDisplayMode%b()", "function AuctionHouseFrameMixin:SelectBrowseResult%b()",
    }), "Pinned Auction House display"))()
    AuctionHouseFrame = CreateFrame("Frame", "AuctionHouseFrame", UIParent)
    AuctionHouseFrame:Hide()
    mixin(AuctionHouseFrame, AuctionHouseFrameMixin)
    for _, mode in pairs(AuctionHouseFrameDisplayMode) do
        for _, name in ipairs(mode) do
            AuctionHouseFrame[name] = AuctionHouseFrame[name] or CreateFrame("Frame", nil, AuctionHouseFrame)
        end
    end
    AuctionHouseFrame.BuyDialog = CreateFrame("Frame", nil, AuctionHouseFrame)
    AuctionHouseFrame.tabsForDisplayMode = {}
    AuctionHouseFrame.BrowseResultsFrame.Reset = noop
    AuctionHouseFrame.GetCategoriesList = function(self) return self.CategoriesList end
    AuctionHouseFrame.CategoriesList.IsWoWTokenCategorySelected = function() return false end
    AuctionHouseFrame.UpdateMoneyFrame, AuctionHouseFrame.SetPortraitToUnit = noop, noop
    AuctionHouseFrame.SetDialogOverlayShown, AuctionHouseFrame.ClearPostItem, AuctionHouseFrame.CloseStaticPopups = noop, noop, noop
    AuctionHouseFrame:SetScript("OnShow", AuctionHouseFrame.OnShow)
    AuctionHouseFrame:SetScript("OnHide", AuctionHouseFrame.OnHide)

    CreateFramePoolCollection = function() return {} end
    assert(loadfile(source .. "Blizzard_SharedXML/TableBuilder.lua"))()
    assert(loadfile(shared .. "Blizzard_AuctionHouseItemList.lua"))()
    AuctionHouseBuySystemMixin, AuctionHouseSortOrderSystemMixin, AuctionHouseItemDisplayMixin = {OnLoad=noop}, {OnLoad=noop}, {}
    AuctionHouseSearchContext = {BuyItems=1, BuyCommodities=2}
    AuctionHouseUtil = {GenerateRowSelectedCallbackWithInspect = function() return function() return true end end}
    AuctionHouseTableBuilder = {GetItemBuyListLayout = function() return noop end}
    local familyTooltip = read(directory .. "Mainline/Blizzard_AuctionHouseUtil.lua")
    local tooltipCode = assert(familyTooltip:match("(local AuctionHouseTooltipType = %b{};)"))
        .. "\n" .. extract(familyTooltip, "local function GetAuctionHouseTooltipType%b()")
        .. "\n" .. extract(familyTooltip, "function AuctionHouseUtil.SetAuctionHouseTooltip%b()")
        .. "\n" .. from(shared .. "Blizzard_AuctionHouseUtil.lua", {"function AuctionHouseUtil.LineOnUpdate%b()",
            "function AuctionHouseUtil.LineOnEnterCallback%b()", "function AuctionHouseUtil.LineOnLeaveCallback%b()"})
    assert(loadstring(tooltipCode .. "\n" .. from(shared .. "Blizzard_AuctionHouseUtil.lua", {
        "function AuctionHouseUtil.AddSellersToTooltip%b()", "function AuctionHouseUtil.AddAuctionHouseTooltipInfo%b()",
    }), "Pinned auction tooltips"))()
    AuctionHouseUtil.GetTooltipTimeLeftBandText = function() return "Long" end
    AuctionHouseFrame.GetBidStatus = noop
    assert(loadfile(shared .. "Blizzard_AuctionHouseItemBuyFrame.lua"))()
    assert(loadfile(shared .. "Blizzard_AuctionHouseBrowseResultsFrame.lua"))()

    buy = AuctionHouseFrame.ItemBuyFrame
    buy:Hide()
    mixin(buy, AuctionHouseItemBuyFrameMixin)
    buy.SetSearchContext, buy.ResetPrice, buy.SetAuction = noop, noop, noop
    buy.GetAuctionHouseFrame = function() return AuctionHouseFrame end
    buy.ItemDisplay = {SetAuctionHouseFrame=noop,SetItemKey=noop}
    listing = mixin(CreateFrame("Frame", nil, buy), AuctionHouseItemListMixin)
    buy.ItemList = listing
    listing.isInitialized = true
    listing.ResultsText = listing:CreateFontString()
    listing.LoadingSpinner = CreateFrame("Frame", nil, listing)
    listing.RefreshFrame = {SetRefreshCallback=noop}
    listing.UpdateRefreshFrame, listing.SetTableBuilderLayout = noop, noop

    local box = CreateFrame("Frame", nil, listing)
    listing.ScrollBox = box
    local boxCallbacks = {}
    function box:RegisterCallback(event, callback, owner)
        local callbacks = boxCallbacks[event] or {}
        boxCallbacks[event] = callbacks
        callbacks[#callbacks + 1] = {callback, owner}
    end
    local function emit(event, index, frame)
        for _, callback in ipairs(boxCallbacks[event] or {}) do callback[1](callback[2], frame, index) end
    end
    ScrollBoxListMixin = {Event = {OnInitializedFrame="init",OnReleasedFrame="release"}}
    ScrollUtil = {}
    local scroll = source .. "Blizzard_SharedXML/Shared/Scroll/ScrollUtil.lua"
    assert(loadstring(from(scroll, {"function ScrollUtil.AddInitializedFrameCallback%b()",
        "function ScrollUtil.AddReleasedFrameCallback%b()", "function ScrollUtil.RegisterTableBuilder%b()"}),
        "Pinned list registration"))()
    function tDeleteItem(list, value)
        for index, entry in ipairs(list) do
            if entry == value then table.remove(list, index); return 1 end
        end
        return 0
    end
    local tableBuilder = mixin({rows={},columns={}}, TableBuilderMixin)
    listing.tableBuilder = tableBuilder
    ScrollUtil.RegisterTableBuilder(box, tableBuilder, function(index) return index end)
    local holder = CreateFrame("Frame", nil, box)
    local rowXml = read(directory .. "Mainline/Blizzard_AuctionHouseItemList.xml")
    local template = assert(rowXml:match('(<Button name="AuctionHouseItemListLineTemplate".-</Scripts>)'))
    assert(template:find('<OnEnter method="OnEnter"/>', 1, true) and template:find('<OnLeave method="OnLeave"/>', 1, true)
        and template:find('<OnClick method="OnClick"/>', 1, true))
    local function createRow()
        local frame = mixin(CreateFrame("Button", nil, holder), AuctionHouseItemListLineMixin)
        frame.HighlightTexture = frame:CreateTexture()
        frame.cells = {}
        frame:SetSize(360, 24)
        frame:SetScript("OnEnter", frame.OnEnter)
        frame:SetScript("OnLeave", frame.OnLeave)
        frame:Hide()
        return frame
    end
    row = createRow()
    local twoRowModes = { ["paired-walk"] = true, ["paired-direct"] = true,
        ["auction-tabs-walk"] = true, ["auction-tabs-direct"] = true }
    if twoRowModes[arg[5]] then otherRow = createRow() end
    local frames = {row, otherRow}
    function box:RemoveDataProvider(keepPointer)
        local pointed = pointerRow()
        if mouseOnRow and pointed.rowData then pointed:GetScript("OnLeave")(pointed) end
        for index, frame in ipairs(frames) do
            if frame.rowData then
                emit("release", index, frame)
                releasedCount = releasedCount + 1
            end
            frame:Hide()
        end
        if not keepPointer then mouseOnRow = false end
    end
    function box:SetDataProvider(count)
        assert(count <= #frames, "The fixture model needs another visible native row")
        self:RemoveDataProvider(true)
        refreshes = refreshes + 1
        for index = 1, count do
            local frame = frames[index]
            frame:Show()
            emit("init", index, frame)
        end
        local pointed = pointerRow()
        if mouseOnRow and pointed:IsShown() then pointed:GetScript("OnEnter")(pointed)
        elseif mouseOnRow then mouseOnRow = false end
    end
    function box:ForEachFrame(fn)
        for _, frame in ipairs(frames) do if frame:IsShown() then fn(frame) end end
    end
    function box:GetDataIndexEnd() return #results end
    CreateIndexRangeDataProvider = function(count) return count end
    ScrollBoxConstants = {RetainScrollPosition=1}
    listing:SetScript("OnUpdate", listing.OnUpdate)
    AuctionHouseFrame:HookScript("OnHide", function()
        if mouseOnRow then
            local pointed = pointerRow()
            pointed:GetScript("OnLeave")(pointed)
            mouseOnRow = false
        end
        buy:Hide()
    end)
    buy:SetScript("OnShow", buy.OnShow)
    buy:SetScript("OnHide", buy.OnHide)
    buy:SetScript("OnEvent", buy.OnEvent)
    buy:OnLoad()

    local buyXml = read(shared .. "Blizzard_AuctionHouseItemBuyFrame.xml")
    local backXml = assert(buyXml:match('(<Button parentKey="BackButton".-</Button>)'))
    assert(backXml:find('mixin="AuctionHouseCommoditiesBackButtonMixin"',1,true) and backXml:find('<OnClick method="OnClick"/>',1,true))
    AuctionHouseCommoditiesBackButtonMixin = {}
    assert(loadstring(from(shared .. "Blizzard_AuctionHouseCommoditiesBuyFrame.lua", {
        "function AuctionHouseCommoditiesBackButtonMixin:OnClick%b()"}), "Pinned auction Back button"))()
    buy.BackButton = CreateFrame("Button", nil, buy)
    buy.BackButton:SetScript("OnClick", AuctionHouseCommoditiesBackButtonMixin.OnClick)

    local browse = mixin(AuctionHouseFrame.BrowseResultsFrame, AuctionHouseBrowseResultsFrameMixin)
    browse.GetAuctionHouseFrame = function() return AuctionHouseFrame end
    browse.Reset = noop
    browse.ItemList = mixin(CreateFrame("Frame", nil, browse), AuctionHouseItemListMixin)
    browse.ItemList.SetLineTemplate, browse.ItemList.SetTableBuilderLayout = noop, noop
    AuctionHouseTableBuilder.GetBrowseListLayout = function() return noop end
    browse:OnLoad()
    local browseBox = CreateFrame("Frame", nil, browse.ItemList)
    local browseHolder = CreateFrame("Frame", nil, browseBox)
    browseButton = mixin(CreateFrame("Button", nil, browseHolder), AuctionHouseItemListLineMixin)
    browseButton.rowData = {itemKey={itemID=12640}}
    browseButton:SetScript("OnClick", browseButton.OnClick)
    return true
end

LinkUtil = {ExtractLink = function(link) return link:match("^(%w+):") end}
GameTooltip_Hide = function() GameTooltip:Hide() end
GameTooltip_AddBlankLineToTooltip = function(tooltip) tooltip:AddLine(" ") end
GameTooltip_AddNormalLine = function(tooltip,text) tooltip:AddLine(text) end
CallMethodOnNearestAncestor = function() return true, AuctionHouseFrame end
GREEN_FONT_COLOR = {WrapTextInColorCode=function(_,text) return text end}
AUCTION_HOUSE_SELLER_YOU = "You"
AUCTION_HOUSE_TOOLTIP_SELLER_FORMAT, AUCTION_HOUSE_TOOLTIP_DURATION_FORMAT = "Seller: %s", "Time left: %s"
BROWSE_NO_RESULTS = "No results"
IsModifiedClick = function() return false end
ResetCursor, StaticPopup_Hide, OpenAllBags, CloseAllBags, PlaySound = noop, noop, noop, noop, noop
SOUNDKIT = {}
AuctionHouseMultisellProgressFrame = {Hide=noop}
C_AddOns = {IsAddOnLoaded=function(name) return name == "Blizzard_AuctionHouseUI" and loads > 0 end}
LoadAddOnWithErrorHandling = function(name)
    assert(name == "Blizzard_AuctionHouseUI")
    if loads == 0 then
        assert(loadNative())
        H.fireEvent("ADDON_LOADED", name)
    end
    return true
end

local ui = H.loadForeverPackage(packageRoot)
local addon = BigBiSList
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", true, false)
H.settle()
local function shownGlyph(frame)
    frame = frame or row
    if frame then
        for _, child in ipairs({frame:GetChildren()}) do
            if child.corner and child.corner.symbol and child:IsVisible() then return child.corner.symbol:GetTexture() end
        end
    end
end
local idFor = {A=101, S=102, U=103}
local nameFor = {[101]="A",[102]="S",[103]="U"}
local function stateNow()
    if not AuctionHouseFrame or not AuctionHouseFrame:IsVisible() then return "C" end
    if browseButton:IsVisible() then return "B" end
    assert(buy:IsVisible())
    if not row:IsVisible() then return listing.LoadingSpinner:IsVisible() and "P" or "E" end
    local item = assert(nameFor[row.rowData.auctionID], "Unexpected listing in the native row")
    return item .. (GameTooltip:IsShown() and "1" or "0")
end
local function check(state, allowUnbadged)
    local actual = stateNow()
    assert(actual == state, "Expected native Auction House display " .. state .. ", saw " .. actual)
    local tag = state:sub(1,1)
    if tag == "A" or tag == "S" then
        local glyph = shownGlyph()
        local description = tag == "S" and "The self-owned Lionheart Helm has no correct badge"
            or "The available Lionheart Helm has no correct badge"
        assert(glyph == 135873 or allowUnbadged and glyph == nil, description)
    else
        assert(not shownGlyph(), "An auction with no verified link kept a badge")
    end
    if state:sub(2) == "1" then
        local info, text = assert(GameTooltip:GetPrimaryTooltipInfo()), H.tooltipText(GameTooltip)
        local seller = tag == "S" and "You" or "Lira"
        assert(GameTooltip:GetOwner() == row and info.getterName == "GetHyperlink" and info.tooltipData.id == 12640
            and text:find("Lionheart Helm",1,true) and text:find("Seller: " .. seller,1,true),
            "The stationary auction tooltip retained the prior listing or owner")
    else
        assert(not GameTooltip:IsShown(), "An invisible auction kept its native tooltip")
    end
end
local function announce(event, label)
    if label == "P" or label == "E" then
        results, full = {}, label == "E"
    else
        local id = assert(idFor[label])
        local link
        if label ~= "U" then link = "item:12640" end
        results = {{auctionID=id, itemKey=buy.itemKey, itemLink=link, quantity=1, containsOwnerItem=label == "S",
                    owners={label == "S" and "player" or "Lira"}, totalNumberOfOwners=1, timeLeft=3,
                    containsAccountItem=false, containsSocketedItem=false}}
        full = true
    end
    showEvent(event, buy.itemKey)
end
local start, mode = arg[4] or "C", arg[5]
local states = {"C","B","P","E","A0","A1","S0","S1","U0","U1"}
local actions = {"open","close","browse","back","pending","empty","add","owned","unreadable","hover","leave","duplicate"}
local resultAction = {pending={"P","ITEM_SEARCH_RESULTS_UPDATED"},empty={"E","ITEM_SEARCH_RESULTS_UPDATED"},
    add={"A","ITEM_SEARCH_RESULTS_ADDED"},owned={"S","BIDS_UPDATED"},unreadable={"U","ITEM_SEARCH_RESULTS_UPDATED"}}
local function target(state, action)
    if state == "C" then return action == "open" and "B" or nil end
    if action == "close" then return "C" end
    if state == "B" then return action == "browse" and "P" or nil end
    if action == "back" then return "B" end
    local label, pointer = state:sub(1,1), state:sub(2)
    if resultAction[action] then
        local result = resultAction[action][1]
        return idFor[result] and result .. (pointer ~= "" and pointer or "0") or result
    end
    if action == "duplicate" then return state end
    if action == "hover" and pointer == "0" then return label .. "1" end
    if action == "leave" and pointer == "1" then return label .. "0" end
end
local qualified, checkedFrames = false, 0
local function play(from, action, execution, inspectWorkspace, recordPublication)
    local before = stateNow()
    assert(before == from)
    local expected = target(from, action)
    if not expected then
        if action == "browse" then assert(not (browseButton and browseButton:IsVisible())) end
        if action == "back" then assert(not (buy and buy.BackButton:IsVisible())) end
        if action == "hover" then assert(not (row and row:IsVisible()) or GameTooltip:IsShown()) end
        check(from)
        if inspectWorkspace then inspectWorkspace() end
        if recordPublication then
            recordPublication("first", from, from)
            recordPublication("settled", from, from)
        end
        return before
    end
    local oldDraws, oldCloses, priorGlyph = native:Postcalls(), closeCount, shownGlyph()
    if action == "open" then
        showEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", Enum.PlayerInteractionType.Auctioneer)
        showEvent("AUCTION_HOUSE_SHOW")
        assert(loads == 1 and browseButton:IsVisible() and not buy:IsVisible())
    elseif action == "close" then
        showEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", Enum.PlayerInteractionType.Auctioneer)
        assert(closeCount == oldCloses + 1)
    elseif action == "browse" then
        assert(browseButton:IsVisible())
        browseButton:Click("LeftButton")
        assert(buy:IsVisible() and buy.itemKey.itemID == 12640)
        announce("ITEM_SEARCH_RESULTS_UPDATED", "P")
    elseif action == "back" then
        if mouseOnRow then row:GetScript("OnLeave")(row); mouseOnRow = false end
        buy.BackButton:Click("LeftButton")
    elseif action == "hover" or action == "leave" then
        mouseOnRow = action == "hover"
        row:GetScript(mouseOnRow and "OnEnter" or "OnLeave")(row)
    elseif action == "duplicate" then
        showEvent("ITEM_SEARCH_RESULTS_UPDATED", buy.itemKey)
    else
        local change = resultAction[action]
        announce(change[2], change[1])
    end
    local deferred = action == "browse" or resultAction[action] or action == "duplicate"
    local immediate = deferred and action ~= "browse" and from or expected
    if action == "browse" then
        assert(buy:IsVisible() and not browseButton:IsVisible(), "The real listing view did not open")
    else
        check(immediate, false)
    end
    local function publication(phase, expectedDisplay, actualDisplay)
        if inspectWorkspace then inspectWorkspace() end
        if recordPublication then recordPublication(phase, expectedDisplay, actualDisplay)
        elseif qualified then print(table.concat({"publication",from,action,phase,expectedDisplay,actualDisplay,execution},"\t")) end
    end
    if action == "browse" then publication("immediate","buy-open", buy:IsVisible() and "buy-open" or "browse")
    else publication("immediate",immediate,stateNow()) end
    local sawBadge, settled
    local stableGlyph = priorGlyph and from:sub(1, 1) == "A" and expected:sub(1, 1) == "A"
    for frame = 1, 1200 do
        H.now = H.now + 1/60
        H.tick()
        assert(#H.errors == 0, table.concat(H.errors, "\n"))
        check(expected, not sawBadge and not stableGlyph)
        if inspectWorkspace then inspectWorkspace() end
        checkedFrames = checkedFrames + 1
        local glyph = shownGlyph()
        if frame == 1 then publication("first", expected, stateNow())
        elseif glyph and not sawBadge then publication("intervening", expected, stateNow()) end
        sawBadge = sawBadge or glyph
        if not addon.ForeverGearRating.workScheduled and #H.timers == 0 and (not listing.scrollFrameDirty or not buy:IsVisible()) then
            settled = true
            break
        end
    end
    assert(settled, "The auction result did not settle")
    check(expected)
    publication("settled",expected,stateNow())
    assert(action ~= "hover" or native:Postcalls() > oldDraws, "The pinned auction hover did not reach TooltipDataProcessor")
    return stateNow(), expected
end

local pathCache = {}
local function paths(sourceState)
    if pathCache[sourceState] then return pathCache[sourceState] end
    local pending, routes, index = {sourceState}, {[sourceState]={}}, 1
    repeat
        local from = pending[index]
        index = index + 1
        for _, action in ipairs(actions) do
            local destination = target(from, action)
            if destination and not routes[destination] then
                local nextPath = {unpack(routes[from])}
                nextPath[#nextPath+1] = action
                routes[destination], pending[#pending+1] = nextPath, destination
            end
        end
    until index > #pending
    pathCache[sourceState]=routes
    return routes
end
local function reach(destination)
    local from = stateNow()
    for _, action in ipairs(assert(paths(from)[destination],destination)) do from = play(from,action) end
end

reach("A1")
reach("C")
if mode == "auction-tabs-walk" or mode == "auction-tabs-direct" then
    local root = AuctionHouseFrame
    local frames = root.AuctionsFrame
    local xml = read(shared .. "Blizzard_AuctionHouseFrame.xml")
    local auctionXml = read(directory .. "Mainline/Blizzard_AuctionHouseAuctionsFrame.xml")
    local tabsXml = read(directory .. "Mainline/Blizzard_AuctionHouseTab.xml")
    assert(manifest:find("Shared\\Blizzard_AuctionHouseTab.lua", 1, true))
    assert(tabsXml:find('<OnClick method="OnClick"/>', 1, true))
    assert(auctionXml:find('parentKey="AuctionsTab" id="1" inherits="AuctionHouseAuctionsFrameTabTemplate"', 1, true))
    assert(auctionXml:find('parentKey="BidsTab" id="2" inherits="AuctionHouseAuctionsFrameTabTemplate"', 1, true))
    assert(declaration:find('LiteralName = "OWNED_AUCTIONS_UPDATED"', 1, true)
        and declaration:find('LiteralName = "BIDS_UPDATED"', 1, true))
    assert(loadfile(shared .. "Blizzard_AuctionHouseTab.lua"))()
    local auctions = shared .. "Blizzard_AuctionHouseAuctionsFrame.lua"
    local prelude = read(auctions)
    AuctionHouseAuctionsFrameTabMixin, AuctionHouseAuctionsFrameMixin, AuctionHouseAuctionsSummaryListMixin = {}, {}, {}
    assert(loadstring("local " .. assert(prelude:match("(BIDS_TAB_ID = %d+;)")) .. "\nlocal "
        .. assert(prelude:match("(AUCTIONS_FRAME_EVENTS = %b{};)")) .. "\nlocal "
        .. assert(prelude:match("(AuctionsFrameDisplayMode = %b{};)")) .. "\n" .. from(auctions, {
        "function AuctionHouseAuctionsFrameTabMixin:OnClick%b()",
        "function AuctionHouseAuctionsSummaryListMixin:RefreshListDisplay%b()",
        "function AuctionHouseAuctionsFrameMixin:GetTab%b()", "function AuctionHouseAuctionsFrameMixin:SetTab%b()",
        "function AuctionHouseAuctionsFrameMixin:OnShow%b()", "function AuctionHouseAuctionsFrameMixin:OnHide%b()",
        "function AuctionHouseAuctionsFrameMixin:OnEvent%b()", "function AuctionHouseAuctionsFrameMixin:GetDisplayMode%b()",
        "function AuctionHouseAuctionsFrameMixin:SetDisplayMode%b()", "function AuctionHouseAuctionsFrameMixin:IsDisplayingBids%b()",
    }), "Pinned auction tabs and events"))()
    PanelTemplates_SetTab = function(frame, id) frame.selectedTab = id end
    PanelTemplates_GetSelectedTab = function(frame) return frame.selectedTab end
    function CallMethodOnNearestAncestor(frame, method, ...)
        local parent = frame:GetParent()
        while parent and not parent[method] do parent = parent:GetParent() end
        if parent then return true, parent[method](parent, ...) end
    end
    root.UpdateTitle = noop
    for _, name in ipairs({"ItemSellFrame", "CommoditiesSellFrame", "WoWTokenSellFrame"}) do root[name].GetItem = noop end
    local function tab(parent, method, id, display)
        local button = CreateFrame("Button", nil, parent)
        button:SetScript("OnClick", method)
        button.displayMode = display
        button.GetID = function() return id end
        return button
    end
    local modeTabs = {}
    for id, mode in ipairs({"Buy", "ItemSell", "Auctions"}) do
        local label = mode == "ItemSell" and "Sell" or mode
        local definition = assert(xml:match('(<Button name="[^"]+" parentKey="' .. label .. 'Tab".-</Button>)'))
        assert(definition:find('value="AuctionHouseFrameDisplayMode.' .. mode .. '"', 1, true))
        local display = assert(AuctionHouseFrameDisplayMode[mode])
        root.tabsForDisplayMode[display] = id
        modeTabs[mode] = tab(root, AuctionHouseFrameDisplayModeTabMixin.OnClick, id, display)
    end
    mixin(frames, AuctionHouseAuctionsFrameMixin)
    frames.SummaryList = mixin({}, AuctionHouseAuctionsSummaryListMixin)
    frames.ValidateDisplayMode = noop
    local dirty, resets, range = 0, 0, 0
    frames.SetDataProviderIndexRange = function(_, count) range = count end
    for _, name in ipairs({"AllAuctionsList", "BidsList", "ItemList", "CommoditiesList", "ItemDisplay",
        "CancelAuctionButton", "BidFrame", "BuyoutFrame"}) do
        frames[name] = CreateFrame("Frame", nil, frames)
        frames[name].SetSelectedEntry = noop
        frames[name].DirtyScrollFrame = function() dirty = dirty + 1 end
        frames[name].Reset = function() resets = resets + 1 end
    end
    frames:SetScript("OnShow", frames.OnShow)
    frames:SetScript("OnHide", frames.OnHide)
    frames:SetScript("OnEvent", frames.OnEvent)
    assert(declaration:find('LiteralName = "BID_ADDED"', 1, true))
    local owners, bids = 2, 1
    C_AuctionHouse.GetNumOwnedAuctionTypes = function() return owners end
    C_AuctionHouse.GetNumBidTypes = function() return bids end
    frames:SetTab(1)
    local allTab = tab(frames, AuctionHouseAuctionsFrameTabMixin.OnClick, 1)
    local bidsTab = tab(frames, AuctionHouseAuctionsFrameTabMixin.OnClick, 2)

    local function movePointer(position)
        if mouseOnRow then
            local last = pointerRow()
            last:GetScript("OnLeave")(last)
        end
        mouseOnRow = position
        if mouseOnRow then
            local nextRow = pointerRow()
            nextRow:GetScript("OnEnter")(nextRow)
        end
    end
    return dofile(assert(arg[6]))({
        harness = H, ui = ui, addon = addon, house = root, auctions = frames, buy = buy,
        counts = function(owned, activeBids)
            if owned ~= nil then owners = owned end
            if activeBids ~= nil then bids = activeBids end
        end,
        modeTabs = modeTabs, sell = root.ItemSellFrame, allTab = allTab, bidsTab = bidsTab, listing = listing,
        browseButton = browseButton, row = row, otherRow = otherRow, glyph = shownGlyph,
        movePointer = movePointer, range = function() return range end, receivers = function() return resets, dirty end,
        open = function()
            showEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", Enum.PlayerInteractionType.Auctioneer)
            showEvent("AUCTION_HOUSE_SHOW")
        end,
        close = function() showEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", Enum.PlayerInteractionType.Auctioneer) end,
        results = function(values) results, full = values, true end,
        pending = function() announce("ITEM_SEARCH_RESULTS_UPDATED", "P") end,
        event = showEvent,
    }, start, assert(arg[7]), mode == "auction-tabs-direct")
end

if mode == "paired-walk" or mode == "paired-direct" then
    local function movePointer(position)
        if mouseOnRow then
            local frame = pointerRow()
            frame:GetScript("OnLeave")(frame)
        end
        mouseOnRow = position
        if mouseOnRow then
            local frame = pointerRow()
            frame:GetScript("OnEnter")(frame)
        end
    end
    return dofile(assert(arg[6]))({
        harness = H, addon = addon, ui = ui, row = row, otherRow = otherRow,
        listing = listing, buy = buy, browseButton = browseButton, showEvent = showEvent, glyph = shownGlyph,
        pointer = function() return mouseOnRow and pointerRow() end,
        movePointer = movePointer,
        results = function(values, complete) results, full = values, complete end,
    }, start, assert(arg[7]), mode == "paired-direct")
end

if mode == "workspaces" or mode == "workspaces-direct" then
    local function leaveAuctionRow()
        if not mouseOnRow then return end
        mouseOnRow = false
        row:GetScript("OnLeave")(row)
    end
    return dofile(assert(arg[6]))(H, addon, ui, {
        states = states, actions = actions, target = target, check = check, play = play,
        observe = stateNow, leave = leaveAuctionRow,
        idle = function()
            return not addon.ForeverGearRating.workScheduled and #H.timers == 0
                and (not listing or not listing.scrollFrameDirty or not buy:IsVisible())
        end,
    }, start, mode == "workspaces-direct")
end
qualified = true
if mode == "cold" then return end
for _, action in ipairs(actions) do
    reach(start)
    local actual, expected = play(start,action)
    print(table.concat({"model","direct",start,action,expected or "unavailable",actual},"\t"))
end
if mode ~= "direct" then
    reach(start)
    dofile("tests/forever_transition_walk.lua")(start,states,paths,play)
end
print("auction-covered",build,start,loads,refreshes,releasedCount,native:Postcalls(),closeCount,checkedFrames)
