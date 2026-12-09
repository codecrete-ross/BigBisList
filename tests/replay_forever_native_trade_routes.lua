-- The pinned Trade Frame owns its callbacks and row reuse. Only the client
-- item data, rendering primitives and cursor movement are fixture inputs.
local root, start, build, tradeSource, xmlSource = assert(arg[1]), assert(arg[2]), assert(arg[3]), assert(arg[4]), assert(arg[5])
local H = dofile("tests/lua_ui_harness.lua")
local function noop() end

UnitClass = function() return "Paladin", "PALADIN", 2 end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
C_Container = {GetContainerNumSlots = function() return 0 end, GetContainerItemID = noop, GetContainerItemLink = noop}
local native = dofile("tests/forever_native_tooltip.lua")(H)
GameTooltip:Hide()

-- Native functions keep their return values. The addon hook runs after them.
function hooksecurefunc(object, method, hook)
    if type(object) == "string" then object, method, hook = _G, object, method end
    local original = assert(object[method], method)
    local function after(args, count, ...)
        hook(unpack(args, 1, count))
        return ...
    end
    object[method] = function(...) return after({...}, select("#", ...), original(...)) end
end
assert(loadfile(tradeSource))()
local xml = assert(io.open(xmlSource, "r"))
local definitions = xml:read("*a")
xml:close()
local bindings = assert(definitions:match('(<OnEvent function="TradeFrame_OnEvent"/>.-<OnLoad function="TradeFrame_OnLoad"/>)'))
local buttons = assert(definitions:match('<Frame name="RecipientTradeItemTemplate".-</Scripts>'))
local function xmlScript(scripts, tag)
    local body = assert(scripts:match("<" .. tag .. ">(.-)</" .. tag .. ">"))
    return assert(loadstring("return function(self) " .. body .. " end", "Pinned " .. tag))()
end
local onEnter, onLeave, onUpdate = xmlScript(buttons, "OnEnter"), xmlScript(buttons, "OnLeave"), xmlScript(buttons, "OnUpdate")

TradeFrame = CreateFrame("Frame", "TradeFrame", UIParent)
TradeFrame:Hide()
TradeFrame.SetPortraitToUnit = noop
TradeFrame.RecipientOverlay = {portrait = {}}
TradeFrameTradeButton = CreateFrame("Button", nil, TradeFrame)
TradeFrameTradeButton.WarningIcon = CreateFrame("Frame", nil, TradeFrameTradeButton)
TradePlayerInputMoneyFrame = {SetForbidden = noop}
for _, name in ipairs({"TradeRecipientItemsInset", "TradeRecipientMoneyInset", "TradeRecipientEnchantInset"}) do
    _G[name] = {Bg = CreateFrame("Frame", nil, TradeFrame)}
end
for _, name in ipairs({"TradeFramePlayerNameText", "TradeFrameRecipientNameText", "TradeRecipientMoneyBg",
    "TradeHighlightRecipient", "TradeHighlightPlayer", "TradeHighlightPlayerEnchant", "TradeHighlightRecipientEnchant"}) do
    _G[name] = CreateFrame("Frame", nil, TradeFrame)
end
local cancel = CreateFrame("Button", nil, TradeFrame)
assert(definitions:find('<OnClick function="TradeFrameCancelButton_OnClick"/>', 1, true))
cancel:SetScript("OnClick", TradeFrameCancelButton_OnClick)
local row
for _, side in ipairs({"Player", "Recipient"}) do
    for index = 1, MAX_TRADE_ITEMS do
        local parent = CreateFrame("Frame", "Trade" .. side .. "Item" .. index, TradeFrame)
        local button = CreateFrame("Button", parent:GetName() .. "ItemButton", parent)
        parent.GetID = function() return index end
        button.Alert = {ItemIconAlertAnim = {Restart = noop}}
        CreateFrame("Frame", parent:GetName() .. "Name", parent)
        if side == "Recipient" and index == 1 then
            row = button
            row:SetScript("OnEnter", onEnter)
            row:SetScript("OnLeave", onLeave)
        end
    end
end

FrameTemplate_SetAtticHeight, SetPortraitTexture = noop, noop
GetUnitName = function(unit) return unit == "NPC" and "Trader" or "Player" end
NORMAL_FONT_COLOR = {r = 1, g = 1, b = 1}
ColorManager = {GetColorDataForItemQuality = noop}
SetItemButtonTexture = function(button, texture) button.tradeTexture = texture end
SetItemButtonCount, SetItemButtonQuality = noop, noop
SetItemButtonTextureVertexColor, SetItemButtonNameFrameVertexColor, SetItemButtonSlotVertexColor = noop, noop, noop
ShowUIPanel = function(frame) frame:Show() end
HideUIPanel = function(frame) frame:Hide() end
StaticPopup_Hide, StaticPopup_Visible = noop, noop
SetCursorHoveredItemTradeItem, CursorUpdate, CursorOnUpdate, ResetCursor = noop, noop, noop, noop
GameTooltip_Hide = function() GameTooltip:Hide() end
MoneyInputFrame_GetCopper, GetMoney, GetCursorMoney = function() return 0 end, function() return 0 end, function() return 0 end
MoneyInputFrame_SetCopper = noop
C_TradeInfo = {ShouldShowTradeOfferWarning = function() return false end, SetTradeMoney = noop}
InputUtil = {IsGamepadUIEnabled = function() return false end}
tCompare = function(a, b)
    for key, value in pairs(a) do if b[key] ~= value then return false end end
    for key, value in pairs(b) do if a[key] ~= value then return false end end
    return true
end
local closing, offer = 0
CloseTrade = function()
    closing = closing + 1
    C_Timer.After(0, function() H.fireEvent("TRADE_CLOSED") end)
end
local choices = {gear = {15411, "Mark of Fordring", 3}, cloth = {2589, "Linen Cloth", 1}}
GetTradePlayerItemInfo = function() return nil, nil, nil, nil, nil, nil, nil, 0 end
GetTradePlayerItemLink = noop
GetTradeTargetItemLink = function(slot)
    if slot == 1 and offer then return "item:" .. choices[offer][1] end
end
GetTradeTargetItemInfo = function(slot)
    local item = slot == 1 and choices[offer]
    if item then return item[2], 134400, 1, item[3], true, nil, item[1] end
    return nil, nil, nil, nil, nil, nil, 0
end
TradeFrame_OnLoad(TradeFrame)
TradeFrame:SetScript("OnEvent", TradeFrame_OnEvent)
PlaySound, SOUNDKIT = noop, {}
TradeFrame:SetScript("OnShow", xmlScript(bindings, "OnShow"))
TradeFrame:SetScript("OnHide", xmlScript(bindings, "OnHide"))

H.loadForeverPackage(root)
local addon = BigBiSList
local function metadata(link)
    local id = tonumber(link) or tonumber(link:match("item:(%d+)"))
    if id == choices.gear[1] then return id, choices.gear[2], 3, "INVTYPE_NECK" end
    if id == choices.cloth[1] then return id, choices.cloth[2], 1, "" end
    return id, "Item " .. id, 1, ""
end
C_Item = {
    GetItemInfoInstant = function(link)
        local id, _, _, slot = metadata(link)
        return id, "", "", slot, 134400, slot == "" and 7 or 4, 0
    end,
    GetItemInfo = function(link)
        local id, name, rarity, slot = metadata(link)
        return name, "item:" .. id, rarity, 60, 40, "", "", 1, slot, 134400
    end,
    IsItemDataCachedByID = function() return true end,
}
GetItemInfo, GetItemInfoInstant = C_Item.GetItemInfo, C_Item.GetItemInfoInstant
native:Configure(noop, function(link) return select(2, metadata(link)) end, GetInventoryItemLink, GetTradeTargetItemLink)
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", true, false)
H.settle()

-- G0 has fresh tooltip presentation. G2 follows a completed hover on the
-- same binding and must restore the advice on entry.
local states = {"C", "E0", "E1", "G0", "G1", "G2", "L0", "L1"}
local actions = {"open", "close", "cancel", "gear", "cloth", "remove", "hover", "leave", "update"}
local items = {G = "Mark of Fordring", L = "Linen Cloth", E = "-"}
local offered = {gear = "G", cloth = "L", remove = "E"}
local function expected(state, action)
    if state == "C" then return action == "open" and "E0" or nil end
    local item, mouse = state:sub(1, 1), state:sub(2, 2)
    if action == "close" or action == "cancel" then return "C" end
    if offered[action] then
        if offered[action] == item then return state end
        return offered[action] .. (mouse == "1" and "1" or "0")
    end
    if action == "hover" then return mouse ~= "1" and item .. "1" or nil end
    if action == "leave" then
        if mouse ~= "1" then return end
        return item .. (item == "G" and "2" or "0")
    end
    if action == "update" then return state end
end

local hovered, boundHovered, warmed = false, false, false
local itemLabel = TradeRecipientItem1Name
local function placedItem()
    local label = itemLabel:GetText()
    return (label == items.G and "G") or (label == items.L and "L") or "E"
end
local function stateNow()
    if not TradeFrame:IsVisible() then return "C" end
    local item = placedItem()
    return item .. (hovered and "1" or item == "G" and boundHovered and "2" or "0")
end
local function badge()
    for _, child in ipairs({row:GetChildren()}) do
        if child.corner and child.corner.symbol and child:IsVisible() then
            local art = child.corner.symbol:GetTexture()
            assert(art == 135873, "The visible offer used the wrong badge artwork")
            return true
        end
    end
    return false
end
local function draw()
    local text = GameTooltip:IsShown() and H.tooltipText(GameTooltip) or ""
    local title = text:match("^[^\n]+") or "-"
    local advice = text:find("Pre%-Raid upgrade") ~= nil
    if title ~= items.G then
        assert(not text:find("Big BiS List", 1, true), "The upgrade advice appeared on another native offer")
    end
    return title, advice
end
local function tooltipName(state)
    return state:sub(2, 2) == "1" and items[state:sub(1, 1)] or "-"
end
local function printPublication(from, action, phase, state, expectedTitle, title, expectBadge, hasBadge, expectedAdvice, advice)
    local function values(titleText, hasMark, hasAdvice)
        return table.concat({state, titleText, tostring(hasMark), tostring(hasAdvice)}, "|")
    end
    local observed = values(title, hasBadge, advice)
    if expectBadge == nil or expectedAdvice == nil then
        print(table.concat({"trade-observed", from, action, phase, observed}, "\t"))
    end
    if expectBadge == nil then hasBadge = nil end
    if expectedAdvice == nil then advice = nil end
    print(table.concat({warmed and "publication" or "setup-publication", from, action, phase,
        values(expectedTitle, expectBadge, expectedAdvice), values(title, hasBadge, advice)}, "\t"))
end
local function step(action)
    local from = stateNow()
    local target = expected(from, action)
    local wants = target or from
    local oldTitle, oldAdvice = draw()
    local oldPostcalls, oldClosing = native:Postcalls(), closing
    if not target then
        if action == "cancel" then assert(not cancel:IsVisible(), "Cancel remained visible when unavailable") end
        if action == "hover" or action == "leave" then
            assert((not row:IsVisible() or hovered == (action == "hover")), "Unavailable mouse edge was possible")
        end
    elseif action == "open" then
        offer = nil
        H.fireEvent("TRADE_SHOW")
    elseif action == "close" or action == "cancel" then
        -- The game dispatches the native mouse leave when the panel disappears.
        if hovered then row:GetScript("OnLeave")(row); hovered = false end
        boundHovered = false
        if action == "close" then H.fireEvent("TRADE_CLOSED") else cancel:Click() end
    elseif action == "hover" or action == "leave" then
        hovered = action == "hover"
        row:GetScript(hovered and "OnEnter" or "OnLeave")(row)
    elseif offered[action] then
        if offered[action] ~= from:sub(1, 1) then boundHovered = false end
        offer = action ~= "remove" and action or nil
        H.fireEvent("TRADE_TARGET_ITEM_CHANGED", 1)
    elseif action == "update" then
        H.fireEvent("TRADE_UPDATE")
    end
    assert(stateNow() == wants, from .. "/" .. action .. " did not update the native trade slot")
    local wantedTitle = tooltipName(wants)
    local sameItem = from:sub(1, 1) == wants:sub(1, 1)
    local wantsGear = wants:sub(1, 1) == "G"
    local replaced = target and offered[action] and not sameItem and wantedTitle ~= "-"
    local publishedAdvice = oldTitle == items.G and sameItem and oldAdvice or false
    local function sample(phase)
        local title, advice = draw()
        local hasBadge = badge()
        local first = phase == "immediate"
        local final = phase == "settled" or phase == "repeat"
        -- Blizzard changes the slot in its event handler and rebuilds the
        -- owned tooltip on the row's next OnUpdate.
        local expectedTitle = first and replaced and oldTitle or wantedTitle
        local wantedAdvice
        if expectedTitle ~= items.G then wantedAdvice = false
        elseif final or sameItem and (oldTitle == items.G or from == "G2") then wantedAdvice = true
        elseif first and replaced then wantedAdvice = oldAdvice
        elseif first or phase == "first" then wantedAdvice = false end
        local expectedBadge = wantsGear
        if not warmed and wantsGear and not final then
            expectedBadge = nil
            if first then expectedBadge = false end
        end
        local message = from .. "/" .. action .. " " .. phase
        assert(title == expectedTitle, message .. " left an old native tooltip title: " .. title)
        assert(expectedBadge == nil or expectedBadge == hasBadge, message .. (wantsGear
            and " has the wrong trade upgrade badge visibility" or " retained a badge for an old offer"))
        if title == items.G and not first then
            if publishedAdvice then wantedAdvice = true end
            if advice then publishedAdvice = true end
        end
        assert(wantedAdvice == nil or advice == wantedAdvice, message .. " did not publish the expected trade upgrade advice")
        printPublication(from, action, phase, wants, expectedTitle, title,
            expectedBadge, hasBadge, wantedAdvice, advice)
    end
    sample("immediate")
    if target and hovered and row:IsVisible() then onUpdate(row) end
    sample("first")
    local tick = H.tick
    local last
    H.tick = function()
        local result = tick()
        local title, advice = draw()
        local visible = tostring(badge()) .. "|" .. title .. "|" .. tostring(advice)
        if visible ~= last then
            sample("intervening")
            last = visible
        end
        return result
    end
    H.settle()
    H.tick = tick
    sample("settled")
    if wants == "G1" then boundHovered = true end
    if target and hovered and row:IsVisible() then
        onUpdate(row)
        sample("settled")
    end
    if target and action == "cancel" then
        assert(closing == oldClosing + 1, "The native Cancel did not close its trade")
    end
    if target and action == "hover" and wantedTitle ~= "-" then
        assert(native:Postcalls() > oldPostcalls, "The pinned trade item did not reach TooltipDataProcessor")
    end
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    return stateNow()
end

local function visit(want)
    local initial = stateNow()
    local queue, paths, index = {initial}, {[initial] = {}}, 1
    while queue[index] and not paths[want] do
        local from = queue[index]
        index = index + 1
        for _, action in ipairs(actions) do
            local destination = expected(from, action)
            if destination and not paths[destination] then
                local path = {unpack(paths[from])}
                path[#path + 1] = action
                paths[destination] = path
                queue[#queue + 1] = destination
            end
        end
    end
    local route = assert(paths[want], want)
    for _, action in ipairs(route) do step(action) end
    return table.concat(route, ",")
end

-- Seed the prospective comparison through the actual cold trade row once.
-- This singles out the cold publication before the warm transition graph.
step("open")
step("gear")
step("cancel")
warmed = true
if arg[6] == "cold" then return end
for _, action in ipairs(actions) do
    visit(start)
    local actual = step(action)
    print(table.concat({"model", "direct", start, action, expected(start, action) or "unavailable", actual}, "\t"))
end
if arg[6] ~= "direct" then
    for _, target in ipairs(states) do
        visit(start)
        print(table.concat({"model", "pair", start, visit(target), target, stateNow()}, "\t"))
    end
end
