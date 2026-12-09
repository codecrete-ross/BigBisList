-- The desktop MerchantFrame, native tooltip and interaction manager run from the pinned client.
local root, pin, start, build, mode = unpack(arg)
assert(root and pin and start and build)
local H = dofile("tests/lua_ui_harness.lua")
local function noop() end
local function no() return false end
local function yes() return true end
local function zero() return 0 end
ceil = math.ceil
function hooksecurefunc(object, method, hook)
    if type(object) == "string" then object, method, hook = _G, object, method end
    local original = assert(object[method], method)
    local function after(args, count, ...)
        hook(unpack(args, 1, count))
        return ...
    end
    object[method] = function(...) return after({...}, select("#", ...), original(...)) end
end
local function read(path)
    local file = assert(io.open(path, "rb"))
    local result = file:read("*a")
    file:close()
    return result
end
assert(read(pin .. "/version.txt"):match("^[^\r\n]+") == "1.60.1." .. build)
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN", 2 end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end

local client = pin .. "/Interface/AddOns/"
local events, methods, merchantFields = {}, {}, {}
Enum = {GameRule = {MerchantFilterDisabled = 1}}
APIDocumentation = {AddDocumentationTable = function(_, document)
    for _, functionRow in ipairs(document.Functions or {}) do methods[functionRow.Name] = functionRow end
    for _, event in ipairs(document.Events or {}) do
        if event.LiteralName then events[event.LiteralName] = event end
    end
    for _, specification in ipairs(document.Tables or {}) do
        if specification.Name == "MerchantItemInfo" then
            for _, field in ipairs(specification.Fields) do merchantFields[field.Name] = true end
        elseif specification.Type == "Enumeration" then
            local values = {}
            for _, value in ipairs(specification.Fields) do values[value.Name] = value.EnumValue end
            Enum[specification.Name] = values
        end
    end
end}
for _, name in ipairs({"PlayerInteractionManagerConstants", "PlayerInteractionManager", "MerchantFrame", "TooltipInfo"}) do
    dofile(client .. "Blizzard_APIDocumentationGenerated/" .. name .. "Documentation.lua")
end
assert(methods.GetMerchantItem and methods.GetBuybackItem)
local itemInfoAPI = assert(methods.GetItemInfo)
assert(itemInfoAPI.Returns[1].Type == "MerchantItemInfo")
for _, row in ipairs({"name", "texture", "stackCount", "numAvailable", "isPurchasable", "isUsable", "currencyID"}) do
    assert(merchantFields[row], row)
end
for _, name in ipairs({"MERCHANT_SHOW", "MERCHANT_CLOSED", "MERCHANT_UPDATE"}) do
    assert(events[name].SynchronousEvent and not events[name].Payload)
end

C_Container = {GetContainerNumSlots = zero, GetContainerItemID = noop, GetContainerItemLink = noop}
C_Item = C_Item or {}
C_GameRules = {IsGameRuleActive = yes}
C_Heirloom = {IsItemHeirloom = no}
StaticPopup_Hide, SetCursor, ResetCursor, PlaySound = noop, noop, noop, noop
ShowUIPanel = function(frame) frame:Show() end
HideUIPanel = function(frame) frame:Hide() end
function Mixin(target, source)
    for key, value in pairs(source) do target[key] = value end
    return target
end
InputUtil = {IsGamepadUIEnabled = no, RegisterForInterfaceTransitions = noop, RegisterGamepadSetup = noop,
    RegisterGamepadInit = noop, RegisterGamepadUninit = noop}
GenerateClosure = function(fn, ...)
    local args = {...}
    return function() return fn(unpack(args)) end
end
CanAffordMerchantItem, CanMerchantRepair, IsModifiedClick = yes, no, no
InRepairMode = no
GetRepairAllCost = function() return 0, false end
OpenAllBags, CloseAllBags, CloseMerchant, ResetSetMerchantFilter = noop, noop, noop, noop
GameTooltip_ShowCompareItem, ShowBuybackSellCursor = noop, noop
SOUNDKIT = {}
EventRegistry = {TriggerEvent = noop}
ColorManager = {GetColorDataForItemQuality = function() return {r = 1, g = 1, b = 1} end}
NORMAL_FONT_COLOR = {r = 1, g = 1, b = 1}
PanelTemplates_SetNumTabs = function(frame, count) frame.numTabs = count end
GetAppropriateTooltip = function() return GameTooltip end
local tabTemplates = read(client .. "Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.lua")
local tabCode = {assert(tabTemplates:match("(local function GetTabByIndex%b().-\nend)\n"))}
for _, name in ipairs({"SetTab", "UpdateTabs", "SelectTab", "DeselectTab"}) do
    tabCode[#tabCode + 1] = assert(tabTemplates:match("(function PanelTemplates_" .. name .. "%b().-\nend)\n"))
end
assert(loadstring(table.concat(tabCode, "\n"), "Pinned merchant tabs"))()
MoneyFrame_SetMaxDisplayWidth, MoneyFrame_Update, SetMoneyFrameColor = noop, noop, noop
SetItemButtonDesaturated, SetItemButtonNameFrameVertexColor = noop, noop
SetItemButtonStock = function(button, amount) button.stock = amount end
SetItemButtonSlotVertexColor, SetItemButtonTextureVertexColor, SetItemButtonNormalTextureVertexColor = noop, noop, noop
SetItemButtonCount = function(button, count) button.count = count end
SetItemButtonTexture = function(button, file) button.artwork = file end
MERCHANT_PAGE_NUMBER, MERCHANT_BUYBACK = "%d / %d", "Buyback"

local gear, cloth, wool = {15411, "Mark of Fordring", 3, "INVTYPE_NECK", 135960},
    {2589, "Linen Cloth", 1, "", 132889}, {2592, "Wool Cloth", 1, "", 132911}
local function merchant(index) return index == 1 and gear or index == 11 and cloth or nil end
local function buyback(index) return index == 1 and wool or nil end
local function itemLink(item) return item and "item:" .. item[1] end
local function metadata(link)
    local id = tonumber(link) or tonumber(link:match("item:(%d+)"))
    return id == gear[1] and gear or id == cloth[1] and cloth or id == wool[1] and wool or {id, "Item " .. id, 1, "", 136243}
end
local function itemInfo(link)
    local item = metadata(link)
    return item[2], itemLink(item), item[3], 60, 1, item == gear and "Armor" or "Trade Goods", "Miscellaneous",
        1, item[4], item[5], 0
end
GetItemInfo, C_Item.GetItemInfo = itemInfo, itemInfo
GetItemInfoInstant = function(link)
    local item = metadata(link)
    return item[1], nil, nil, item[4], item[5], item == gear and 4 or 7, 0
end
C_Item.GetItemInfoInstant = GetItemInfoInstant
GetMerchantNumItems, GetNumBuybackItems = function() return 11 end, function() return 1 end
GetMerchantItemLink = function(index) return itemLink(merchant(index)) end
GetMerchantItemID = function(index) local item = merchant(index); return item and item[1] end
GetBuybackItemLink = function(index) return itemLink(buyback(index)) end
GetBuybackItemInfo = function(index)
    local item = buyback(index)
    if item then return item[2], item[5], 50, 1, 1, true, false end
end
local exhausted = false
C_MerchantFrame = {GetMerchantCurrencies = function() return {} end, GetNumJunkItems = zero,
    IsSellAllJunkEnabled = no, IsMerchantItemRefundable = yes, GetItemInfo = function(index)
        local item = merchant(index)
        if not item then return end
        return {name = item[2], texture = item[5], price = 100, stackCount = 1, isPurchasable = true,
            isUsable = true, numAvailable = index == 1 and exhausted and 0 or -1}
    end}
GetInventoryItemID, GetInventoryItemLink = noop, noop

local native = dofile("tests/forever_native_tooltip.lua")(H, pin)
native:Configure(noop, function(link) return metadata(link)[2] end,
    GetInventoryItemLink, nil, nil, nil, nil, GetMerchantItemLink, GetBuybackItemLink)
GameTooltip:Hide()
local source = client .. "Blizzard_UIPanels_Game/"
dofile(source .. "Shared/PlayerInteractionFrameManager.lua")
dofile(source .. "Mainline/MerchantFrame.lua")
local xml = read(source .. "Mainline/MerchantFrame.xml")
local tooltipSource = read(client .. "Blizzard_GameTooltip/Mainline/GameTooltip.lua")
local update = assert(tooltipSource:match("(function GameTooltip_OnUpdate%b().-\nend)\n"))
local tooltipEnvironment = setmetatable({
    GameTooltip_IsUpdateNeeded = yes,
}, {__index = _G})
setfenv(assert(loadstring(update, "Pinned Merchant tooltip update")), tooltipEnvironment)()

local panel = CreateFrame("Frame", "MerchantFrame", UIParent)
panel:Hide()
panel.SetTitle, panel.SetPortraitToUnit, panel.SetPortraitToAsset = noop, noop, noop
panel.FilterDropdown = CreateFrame("Button", nil, panel)
panel.FilterDropdown.SetSelectionTranslator, panel.FilterDropdown.SetupMenu, panel.FilterDropdown.Update = noop, noop, noop
local function named(name, kind, owner)
    local frame = CreateFrame(kind or "Frame", name, owner or panel)
    if kind == "Button" then
        frame.SetID = function(self, id) self.id = id end
        frame.GetID = function(self) return self.id end
    end
    return frame
end
for _, name in ipairs({"MerchantMoneyFrame", "MerchantExtraCurrencyInset", "MerchantExtraCurrencyBg",
    "MerchantFrameBottomLeftBorder", "BuybackBG", "StackSplitFrame"}) do named(name) end
StackSplitFrame:Hide()
for _, name in ipairs({"MerchantSellAllJunkButton", "MerchantRepairAllButton", "MerchantRepairItemButton",
    "MerchantGuildBankRepairButton", "MerchantPrevPageButton", "MerchantNextPageButton",
    "MerchantPageTurnIndicatorLeft", "MerchantPageTurnIndicatorRight", "MerchantFrameTab1", "MerchantFrameTab2"}) do
    named(name, "Button")
end
MerchantPageTurnIndicatorLeft:Hide()
MerchantPageTurnIndicatorRight:Hide()
MerchantSellAllJunkButton.Icon, MerchantGuildBankRepairButton.Icon = panel:CreateTexture(), panel:CreateTexture()
MerchantSellAllJunkButton.Icon.SetDesaturated, MerchantGuildBankRepairButton.Icon.SetDesaturated = noop, noop
local pageText = panel:CreateFontString()
MerchantPageText = pageText
pageText.SetFormattedText = function(self, fmt, ...) self:SetText(fmt:format(...)) end
GameTooltip.IsOwned = function(self, owner) return self:GetOwner() == owner end
for _, name in ipairs((function()
    local names = {"MerchantBuyBackItem"}
    for index = 1, 12 do names[#names + 1] = "MerchantItem" .. index end
    return names
end)()) do
    local frame = named(name)
    frame.Name = frame:CreateFontString(nil, nil)
    _G[name .. "Name"] = frame.Name
    frame.ItemButton = named(name .. "ItemButton", "Button", frame)
    frame.ItemButton.IconQuestTexture = frame.ItemButton:CreateTexture()
    frame.ItemButton.SetItemButtonQuality = noop
    named(name .. "MoneyFrame", "Frame", frame)
    named(name .. "AltCurrencyFrame", "Frame", frame)
end
local function invoke(frame, script, func)
    assert(xml:find("<" .. script .. ' function="' .. func .. '"/>', 1, true))
    frame:SetScript(script, assert(_G[func]))
end
for _, script in ipairs({"OnEvent", "OnShow", "OnHide", "OnLoad", "OnUpdate"}) do
    invoke(panel, script, "MerchantFrame_" .. script)
end
invoke(MerchantPrevPageButton, "OnClick", "MerchantPrevPageButton_OnClick")
invoke(MerchantNextPageButton, "OnClick", "MerchantNextPageButton_OnClick")
local row, itemFrame = MerchantItem1ItemButton, MerchantItem1
local itemScript = assert(xml:match('<ItemButton parentKey="ItemButton".-(<Scripts>.-</Scripts>)'))
local function body(frame, script, block)
    local code = assert(block:match("<" .. script .. ">(.-)</" .. script .. ">"), script)
    frame:SetScript(script, assert(loadstring("return function(self, motion) " .. code .. " end", script))())
end
for _, script in ipairs({"OnEnter", "OnLeave", "OnLoad"}) do body(row, script, itemScript) end
panel.Tabs = {MerchantFrameTab1, MerchantFrameTab2}
for index, frame in ipairs(panel.Tabs) do
    frame:SetID(index)
    frame.SetDisabledFontObject = noop
    for _, region in ipairs({"Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive"}) do
        frame[region] = frame:CreateTexture()
    end
    frame.Text = frame:CreateFontString()
    local block = assert(xml:match('<Button name="MerchantFrameTab' .. index .. '".-(<Scripts>.-</Scripts>)'))
    body(frame, "OnClick", block)
end
row:GetScript("OnLoad")(row)
panel:GetScript("OnLoad")(panel)
-- Drive native OnUpdate on the explicitly delivered merchant event. It would
-- otherwise keep a harness frame alive after the addon has settled.
local updateMerchant = panel:GetScript("OnUpdate")
panel:SetScript("OnUpdate", nil)

H.loadForeverPackage(root)
local addon = BigBiSList
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
H.settle()

local ui = addon.UI
local merchandiseStates = {"C", "P0", "P1", "Q0", "Q1", "A0", "A1", "B0", "B1"}
local states = {}
for _, state in ipairs(merchandiseStates) do
    states[#states + 1] = state .. "c"
    states[#states + 1] = state .. "o"
end
local actions = {"open", "close", "prev", "next", "offers", "buyback", "hover", "leave", "refresh", "list"}

local function merchantTransition(from, action)
    local page, hover = from:sub(1, 1), from:sub(2, 2)
    if page == "C" then return action == "open" and "P0" or nil end
    if action == "close" then return "C" end
    if action == "prev" and page == "Q" then return "P0" end
    if action == "next" and page == "P" then return "Q0" end
    if action == "buyback" and (page == "P" or page == "Q") then return page == "P" and "A0" or "B0" end
    if action == "offers" and (page == "A" or page == "B") then return page == "A" and "P0" or "Q0" end
    if action == "hover" and hover == "0" then return page .. "1" end
    if action == "leave" and hover == "1" then return page .. "0" end
    if action == "refresh" then return from end
end

local function expected(from, action)
    local merchant, window = from:sub(1, -2), from:sub(-1)
    if action == "list" then return merchant .. (window == "c" and "o" or "c") end
    local target = merchantTransition(merchant, action)
    if target then return target .. window end
end

local function observed()
    local window = ui.frame and ui.frame:IsVisible() and "o" or "c"
    if not panel:IsVisible() then return "C" .. window end
    local page = panel.selectedTab == 1 and (panel.page == 1 and "P" or "Q") or (panel.page == 1 and "A" or "B")
    return page .. (GameTooltip:IsVisible() and "1" or "0") .. window
end

local function mark()
    for _, anchor in ipairs({row, itemFrame}) do
        for _, child in ipairs({anchor:GetChildren()}) do
            if child.corner and child.corner.symbol and child:IsVisible() then return child.corner.symbol:GetTexture() end
        end
    end
    return "-"
end

local function pointer(entered)
    row:GetScript(entered and "OnEnter" or "OnLeave")(row)
end

local function updateOffer()
    H.fireEvent("MERCHANT_UPDATE")
    updateMerchant(panel, 1 / 60)
    if GameTooltip:IsVisible() then tooltipEnvironment.GameTooltip_OnUpdate(GameTooltip, 1 / 60) end
end

local function snapshot()
    local title = GameTooltip:IsVisible() and H.tooltipText(GameTooltip):match("^[^\n]+") or "-"
    local advice = GameTooltip:IsVisible() and H.tooltipText(GameTooltip):find("Pre%-Raid upgrade") ~= nil
    local label, icon, stock = "-", "-", "-"
    if panel:IsVisible() then label, icon, stock = itemFrame.Name:GetText(), row.artwork, row.stock end
    return table.concat({observed(), title, label, icon, stock, mark(), tostring(advice)}, "|")
end

local function assertPublication(from, action, phase, current, keepBadge, keepAdvice)
    local page, hover = current:sub(1, 1), current:sub(2, 2) == "1"
    local item = page == "P" and gear or page == "Q" and cloth or page ~= "C" and wool
    local eligible = page == "P" and not exhausted
    local title = hover and item[2] or "-"
    local stock = page == "P" and (exhausted and 0 or -1) or page == "Q" and -1 or page ~= "C" and 1 or "-"
    local observedBadge = mark()
    local observedAdvice = GameTooltip:IsVisible() and H.tooltipText(GameTooltip):find("Pre%-Raid upgrade") ~= nil
    local mustBadge = eligible and (keepBadge or phase == "settled")
    -- The retired offer is absent on the first draw. A later generic
    -- comparison can describe the same item with no available offer.
    local comparesItem = page == "P" and hover and not (action == "soldOut" and phase == "first")
    local mustAdvice = comparesItem and (keepAdvice and action ~= "restocked" or phase == "settled")
    -- First publication may show unscored equipment. Once visible, its
    -- badge and verdict are stable while the offer and inputs stay fixed.
    local badge = eligible and (mustBadge or observedBadge ~= "-") and 135873 or "-"
    local advice = comparesItem and (mustAdvice or observedAdvice)
    local seen = snapshot()
    local wanted = table.concat({current, title, item and item[2] or "-", item and item[5] or "-",
        stock, badge, tostring(advice)}, "|")
    assert(seen == wanted, ("%s/%s %s expected %s observed %s"):format(from, action, phase, wanted, seen))
    print(table.concat({"publication", from, action, phase, wanted, seen}, "\t"))
    return observedBadge ~= "-", observedAdvice
end

local function finish(from, action, current, keepBadge, keepAdvice)
    keepBadge, keepAdvice = assertPublication(from, action, "first", current, keepBadge, keepAdvice)
    local tick = H.tick
    H.tick = function()
        local worked = tick()
        keepBadge, keepAdvice = assertPublication(from, action, "intervening", current, keepBadge, keepAdvice)
        return worked
    end
    H.settle()
    H.tick = tick
    assertPublication(from, action, "settled", current, keepBadge, keepAdvice)
    if current:sub(-1) == "o" then
        assert(ui.hasRenderedContent and ui:GetSelection().tab == "By Slot" and ui.stickyHeaderMode == "phase", "Opening the list changed its view")
    end
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
end

local function follow(from, action)
    assert(observed() == from)
    local target = expected(from, action)
    local current = target or from
    local previousPage, nextPage = from:sub(1, 1), current:sub(1, 1)
    local previousHover, nextHover = from:sub(2, 2) == "1", current:sub(2, 2) == "1"
    local keepBadge = previousPage == nextPage and mark() ~= "-"
    local keepAdvice = previousPage == nextPage and previousHover and nextHover
        and H.tooltipText(GameTooltip):find("Pre%-Raid upgrade") ~= nil
    if target and previousHover and not nextHover then pointer(false) end
    if action == "open" and target then
        H.fireEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", Enum.PlayerInteractionType.Merchant)
        H.fireEvent("MERCHANT_SHOW")
    elseif action == "close" and target then
        H.fireEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", Enum.PlayerInteractionType.Merchant)
        H.fireEvent("MERCHANT_CLOSED")
    elseif action == "hover" and target then pointer(true)
    elseif action == "refresh" and target then updateOffer()
    elseif action == "list" then SlashCmdList.BIGBISLIST("")
    elseif action == "prev" or action == "next" then
        local button = action == "prev" and MerchantPrevPageButton or MerchantNextPageButton
        if button:IsVisible() then button:Click() end
    elseif action == "offers" or action == "buyback" then
        local button = action == "offers" and MerchantFrameTab1 or MerchantFrameTab2
        assert((button:IsVisible() and button:IsEnabled()) == (target ~= nil), "Wrong merchant tab availability")
        if target then button:Click() end
    end
    finish(from, action, current, keepBadge, keepAdvice)
    return current, target
end

local current = "Cc"
local function visit(wanted)
    local queue, routes, head = {current}, {[current] = {}}, 1
    while queue[head] and not routes[wanted] do
        local from = queue[head]
        head = head + 1
        for _, action in ipairs(actions) do
            local target = expected(from, action)
            if target and not routes[target] then
                local path = {unpack(routes[from])}
                path[#path + 1] = action
                routes[target], queue[#queue + 1] = path, target
            end
        end
    end
    local path = assert(routes[wanted])
    for _, action in ipairs(path) do current = follow(current, action) end
    return table.concat(path, ",")
end

if mode == "stock" then
    visit("P1c")
    exhausted = true
    updateOffer()
    finish("P1c", "soldOut", "P1c", false, false)
    local advice = GameTooltip.__bigBisListState
    assert(advice and advice.settled and not advice.offer, "Sold-out advice retained the merchant offer")
    exhausted = false
    updateOffer()
    finish("P1c", "restocked", "P1c", false, false)
    return
end
for _, action in ipairs(actions) do
    visit(start)
    local legal
    current, legal = follow(start, action)
    print(table.concat({"model", "direct", start, action, legal or "unavailable", current}, "\t"))
end
if mode == "direct" then return end
for _, wanted in ipairs(states) do
    visit(start)
    local route = visit(wanted)
    print(table.concat({"model", "pair", start, route, wanted, current}, "\t"))
end
