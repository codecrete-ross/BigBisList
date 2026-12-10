-- Pinned quest turn-in, pooled reward buttons, choice input, and native tooltip.
local root, pin, build, start, mode = unpack(arg)
io.stdout:setvbuf("no")
local H = dofile("tests/lua_ui_harness.lua")
local function noop() end
local function no() return false end
local function yes() return true end
local function zero() return 0 end
local function empty() return {} end
local function read(path)
    local file = assert(io.open(path, "rb"))
    local text = file:read("*a"):gsub("\r\n", "\n")
    file:close()
    return text
end
assert(read(pin .. "/version.txt"):match("^[^\n]+") == "1.60.1." .. build)
local client = pin .. "/Interface/AddOns/"
local panels = client .. "Blizzard_UIPanels_Game/Mainline/"
local declarations = client .. "Blizzard_APIDocumentationGenerated/"
local events, methods = {}, {}
Enum = {}
APIDocumentation = {AddDocumentationTable = function(_, document)
    for _, fn in ipairs(document.Functions or {}) do methods[fn.Name] = fn end
    for _, event in ipairs(document.Events or {}) do
        if event.LiteralName then events[event.LiteralName] = event end
    end
    for _, spec in ipairs(document.Tables or {}) do
        if spec.Type == "Enumeration" then
            Enum[spec.Name] = {}
            for _, row in ipairs(spec.Fields) do Enum[spec.Name][row.Name] = row.EnumValue end
        end
    end
end}
for _, file in ipairs({"QuestConstants", "QuestLog", "QuestOffer", "TooltipInfo"}) do
    dofile(declarations .. file .. "Documentation.lua")
end
for _, name in ipairs({"QUEST_COMPLETE", "QUEST_FINISHED", "QUEST_ITEM_UPDATE"}) do
    assert(events[name] and not events[name].Payload, name)
end
assert(methods.GetQuestItem.Arguments[1].Type == "cstring" and methods.GetQuestItem.Arguments[2].Type == "luaIndex")
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN", 2 end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
GetInventoryItemID, GetInventoryItemLink = noop, noop
C_Container = {GetContainerNumSlots = zero, GetContainerItemID = noop, GetContainerItemLink = noop}
C_Item = C_Item or {}
function CreateFromMixins(...)
    local into = {}
    for _, mixin in ipairs({...}) do for key, value in pairs(mixin) do into[key] = value end end
    return into
end
function hooksecurefunc(object, method, hook)
    if type(object) == "string" then object, method, hook = _G, object, method end
    local original = assert(object[method], method)
    local function after(args, count, ...)
        hook(unpack(args, 1, count))
        return ...
    end
    object[method] = function(...) return after({...}, select("#", ...), original(...)) end
end

local gear = {15411, "Mark of Fordring", 3, "INVTYPE_NECK", 133277, 2500}
local linen = {2589, "Linen Cloth", 1, "", 132889, 13}
local wool = {2592, "Wool Cloth", 1, "", 132911, 34}
local silk = {4306, "Silk Cloth", 1, "", 132905, 150}
local byItem, quests = {}, {A = {id = 1, gear, linen}, B = {id = 2, wool, silk}}
for _, item in ipairs({gear, linen, wool, silk}) do byItem[item[1]] = item end
local offer = quests.A
local function lookup(link)
    return byItem[tonumber(link) or tonumber(tostring(link):match("item:(%d+)"))] or linen
end
local function itemLink(item)
    if item then return "item:" .. item[1] end
end
local function itemInfo(link)
    local item = lookup(link)
    return item[2], itemLink(item), item[3], 60, 1, item == gear and "Armor" or "Trade Goods", "Miscellaneous",
        1, item[4], item[5], item[6]
end
C_Item.GetItemInfo, GetItemInfo = itemInfo, itemInfo
GetItemInfoInstant = function(link)
    local item = lookup(link)
    return item[1], nil, nil, item[4], item[5], item == gear and 4 or 7, 0
end
C_Item.GetItemInfoInstant = GetItemInfoInstant
C_Item.IsItemDataCachedByID = yes
GetQuestID = function() return offer.id end
GetQuestItemLink = function(kind, index) return kind == "choice" and itemLink(offer[index]) or nil end
GetQuestItemInfo = function(kind, index)
    local item = kind == "choice" and offer[index]
    if item then return item[2], item[5], 1, item[3], true, item[1] end
end
GetQuestItemInfoLootType, GetNumQuestRewards = zero, zero
GetNumQuestChoices = function() return #offer end
GetRewardMoney, GetRewardXP, GetRewardArtifactXP, GetRewardHonor = zero, zero, zero, zero
GetRewardSkillPoints, GetRewardTitle = noop, noop
C_QuestLog = {ShouldShowQuestRewards = yes, QuestCanHaveWarModeBonus = no, QuestHasQuestSessionBonus = no}
C_QuestInfoSystem = {GetQuestRewardCurrencies = empty, GetQuestRewardSpells = empty}
C_QuestOffer = {GetQuestOfferMajorFactionReputationRewards = noop}
Item = {CreateFromItemID = function() return {ContinueOnItemLoad = function(_, done) done() end} end}
SetItemButtonQuality = function(row, quality) row.itemQuality = quality end
SetItemButtonCount = function(row, count) row.itemCount = count end
SetItemButtonTexture = function(row, texture) row.Icon:SetTexture(texture) end
SetItemButtonTextureVertexColor, SetItemButtonNameFrameVertexColor = noop, noop
GetQuestPortraitTurnIn = zero
GetCVar = function() return "1" end
GameTooltip_ShowCompareItem, CursorUpdate, ResetCursor = noop, noop, noop
IsModifiedClick = no
InputUtil = {IsGamepadUIEnabled = no}
ShowUIPanel = function(frame) frame:Show() end
HideUIPanel = function(frame) frame:Hide() end
QuestTextContrast = {UseLightText = no}
QuestFrame_GetMaterial = function() return nil end
QuestFrame_SetMaterial, QuestFrame_HideQuestPortrait, QuestFrame_SetPortrait = noop, noop, noop
QuestFrame_RegisterForTransitions, CloseQuest = noop, noop
SOUNDKIT, PlaySound = {}, noop
REWARD_ITEMS_ONLY, REWARD_CHOOSE, REWARD_CHOICES = "Reward", "Choose", "Choices"

local native = dofile("tests/forever_native_tooltip.lua")(H, pin)
native:Configure(noop, function(link) return lookup(link)[2] end,
    GetInventoryItemLink, nil, nil, nil, nil, nil, nil, GetQuestItemLink)
GameTooltip:Hide()

dofile(panels .. "QuestInfo.lua")
local questFrameLua = read(panels .. "QuestFrame.lua")
for _, name in ipairs({"QuestFrame_OnLoad", "QuestFrame_OnEvent", "QuestFrame_OnHide", "QuestFrameRewardPanel_OnShow", "QuestRewardCompleteButton_OnClick"}) do
    local code = assert(questFrameLua:match("(function " .. name .. "%b().-\nend)\n"))
    assert(loadstring(code, "Native " .. name))()
end
local xml, infoXML = read(panels .. "QuestFrame.xml"), read(panels .. "QuestInfo.xml")
assert(xml:find('<OnShow function="QuestFrameRewardPanel_OnShow"/>', 1, true))
assert(xml:find('<OnEvent function="QuestFrame_OnEvent"/>', 1, true))
assert(infoXML:find('mixin="LargeQuestInfoRewardItemMixin"', 1, true)
    and infoXML:find('<OnClick method="OnClick"/>', 1, true) and infoXML:find('<OnEnter method="OnEnter"/>', 1, true))
local function panel(name, parent)
    local frame = CreateFrame("Frame", name, parent or UIParent)
    frame:Hide()
    return frame
end
panel("QuestFrame")
panel("QuestLogPopupDetailFrame")
panel("SplashFrame")
panel("QuestFrameGreetingPanel", QuestFrame)
panel("QuestFrameDetailPanel", QuestFrame)
panel("QuestFrameProgressPanel", QuestFrame)
panel("QuestFrameRewardPanel", QuestFrame)
QuestFrameCompleteQuestButton = CreateFrame("Button", nil, QuestFrameRewardPanel)
assert(xml:find('<OnClick function="QuestRewardCompleteButton_OnClick"/>', 1, true))
QuestFrameCompleteQuestButton:SetScript("OnClick", QuestRewardCompleteButton_OnClick)
local claimed, requiredChoice
GetQuestMoneyToGet = zero
QuestChooseRewardError = function() requiredChoice = true end
GetQuestReward = function(choice)
    claimed = choice
    H.fireEvent("QUEST_FINISHED")
end
QuestRewardScrollFrame = {ScrollBar = {ScrollToBegin = noop}}
QuestRewardScrollChildFrame = CreateFrame("Frame", nil, QuestFrameRewardPanel)
QuestRewardScrollChildFrame.SetHyperlinksEnabled = noop
local rewards = panel("QuestInfoRewardsFrame", QuestRewardScrollChildFrame)
QuestInfoFrame = {rewardsFrame = rewards}
for _, field in ipairs({"Header", "ArtifactXPFrame", "ItemChooseText", "WarModeBonusFrame", "PlayerTitleText",
    "TitleFrame", "ItemReceiveText", "QuestSessionBonusReward", "MoneyFrame", "XPFrame", "SkillPointFrame",
    "HonorFrame", "ItemHighlight"}) do
    rewards[field] = rewards:CreateFontString()
end
for _, field in ipairs({"spellRewardPool", "followerRewardPool", "spellHeaderPool", "reputationRewardPool"}) do
    rewards[field] = {ReleaseAll = noop}
end
QuestInfoItemHighlight = rewards.ItemHighlight
rewards.RewardButtons = {}
for index = 1, 2 do
    local child = CreateFrame("Button", nil, rewards)
    for name, method in pairs(LargeQuestInfoRewardItemMixin) do child[name] = method end
    child.Name, child.Icon = child:CreateFontString(), child:CreateTexture()
    child.QuestRewardContextIcon = child:CreateTexture()
    child.QuestRewardContextIcon.SetAtlas = noop
    child.GetID = function(self) return self.id end
    child.SetID = function(self, id) self.id = id end
    for _, event in ipairs({"OnClick", "OnEnter", "OnLeave"}) do child:SetScript(event, child[event]) end
    child:SetSize(100, 38)
    child:Hide()
    rewards.RewardButtons[index] = child
end
-- Keep the actual rewards element and native display path. Text, portraits,
-- seal material and other quest panels are outside this reward-button fixture.
QUEST_TEMPLATE_REWARD = {chooseItems = true, elements = {QuestInfo_ShowRewards, 0, 0}}
QuestFrame:SetScript("OnEvent", QuestFrame_OnEvent)
QuestFrame:SetScript("OnHide", QuestFrame_OnHide)
QuestFrameRewardPanel:SetScript("OnShow", QuestFrameRewardPanel_OnShow)
QuestFrame_OnLoad(QuestFrame)

H.loadForeverPackage(root)
local addon = BigBiSList
H.usePaladinReferenceTalents("Retribution")
local checkFacts
if mode == "facts" then
    checkFacts = dofile("tests/forever_native_quest_facts.lua")(H, client, events, methods, read)
end
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
H.settle()
if checkFacts then return checkFacts(addon) end

local tooltips = read(client .. "Blizzard_GameTooltip/Mainline/GameTooltip.lua")
local updateRule = assert(tooltips:match("(function GameTooltip_IsUpdateNeeded%b().-\nend)\n"))
local nativeOnUpdate = updateRule .. "\n" .. assert(tooltips:match("(function GameTooltip_OnUpdate%b().-\nend)\n"))
local constants = read(client .. "Blizzard_SharedXML/SharedConstants.lua")
local period = assert(tonumber(constants:match("TOOLTIP_UPDATE_TIME = ([%d.]+)")))
local tooltipEnvironment = setmetatable({TOOLTIP_UPDATE_TIME = period}, {__index = _G})
setfenv(assert(loadstring(nativeOnUpdate, "Pinned native tooltip update")), tooltipEnvironment)()
local row = rewards.RewardButtons[1]

local states, actions = {"C00c", "C00o"},
    {"offerA", "offerB", "finish", "choose1", "choose2", "claim", "hover", "leave", "refresh", "list"}
for _, page in ipairs({"A", "B"}) do
    for choice = 0, 2 do
        for hover = 0, 1 do
            for _, panel in ipairs({"c", "o"}) do
                states[#states + 1] = page .. choice .. hover .. panel
            end
        end
    end
end

local function destination(from, action)
    local page, choice, hover, list = from:match("^(%a)(%d)(%d)(%a)$")
    if action == "list" then return page .. choice .. hover .. (list == "c" and "o" or "c") end
    if action == "offerA" or action == "offerB" then return action:sub(-1) .. "0" .. hover .. list end
    if page == "C" then return end
    if action == "finish" or action == "claim" and choice ~= "0" then return "C00" .. list end
    if action == "claim" then return end
    if action == "choose1" or action == "choose2" then return page .. action:sub(-1) .. hover .. list end
    if action == "hover" and hover == "0" then return page .. choice .. "1" .. list end
    if action == "leave" and hover == "1" then return page .. choice .. "0" .. list end
    if action == "refresh" then return page .. "0" .. hover .. list end
end

local function title()
    return GameTooltip:IsVisible() and H.tooltipText(GameTooltip):match("^[^\n]+") or "-"
end
local function bestReward()
    return GameTooltip:IsVisible() and H.tooltipText(GameTooltip):find("Best reward", 1, true) ~= nil
end
local function badge(button)
    for _, child in ipairs({button:GetChildren()}) do
        if child:IsVisible() and child.corner and child.corner.symbol then return child.corner.symbol:GetTexture() end
    end
    return "-"
end
local function observed()
    local list = addon.UI.frame and addon.UI.frame:IsVisible() and "o" or "c"
    if not QuestFrame:IsVisible() then return "C00" .. list end
    local page = row.questID == quests.A.id and "A" or row.questID == quests.B.id and "B" or "?"
    return page .. QuestInfoFrame.itemChoice .. (GameTooltip:IsVisible() and "1" or "0") .. list
end
local function pointer(enter)
    assert(not enter or row:IsVisible())
    row:GetScript(enter and "OnEnter" or "OnLeave")(row)
end
local function publish(from, action, phase, final, priorTitle, beforeNative)
    local page, hover = final:sub(1, 1), final:sub(3, 3) == "1"
    local items = page ~= "C" and quests[page]
    local waitingForNative = beforeNative and native:Postcalls() == beforeNative
    local expectedTitle = hover and (waitingForNative and priorTitle or items[1][2]) or "-"
    assert(observed() == final and title() == expectedTitle,
        ("%s/%s %s expected %s %s observed %s %s"):format(from, action, phase, final, expectedTitle, observed(), title()))
    assert(not hover or GameTooltip:GetOwner() == row, "A quest publication left the original owner")
    local expectedFirst, expectedSecond = page == "A" and 135873 or "-",
        page == "B" and [[Interface\MoneyFrame\UI-GoldIcon]] or "-"
    local expected, found = {}, {}
    local list = final:sub(-1)
    if phase == "settled" and list == "o" then
        local ui = addon.UI
        assert(ui:GetViewKey() == "bisList" and ui.renderModel and ui.stickyHeaderMode == "phase",
            "The settled By Slot viewport is missing")
    end
    for index, button in ipairs(rewards.RewardButtons) do
        local item = items and items[index]
        local icon = badge(button)
        local expectedIcon = index == 1 and expectedFirst or expectedSecond
        assert(button:IsVisible() == not not item, "Wrong native quest reward visibility")
        if item then
            assert(button.questID == items.id and button:GetID() == index and button.Name:GetText() == item[2]
                    and button.Icon:GetTexture() == item[5] and button.itemQuality == item[3] and button.itemCount == 1,
                "Wrong native quest reward identity, count or art")
        end
        assert(icon == expectedIcon or phase ~= "settled" and icon == "-",
            ("%s/%s %s has the wrong quest reward badge %s"):format(from, action, phase, tostring(icon)))
        -- During preparation a valid glyph or a blank is permitted. The
        -- independent settled oracle always requires the exact reward glyph.
        local expectedArt = phase ~= "settled" and icon == "-" and "-" or expectedIcon
        expected[index] = table.concat({item and item[2] or "-", item and item[5] or "-", expectedArt}, "/")
        found[index] = table.concat({button:IsVisible() and button.Name:GetText() or "-",
            button:IsVisible() and button.Icon:GetTexture() or "-", icon}, "/")
    end
    local advice = bestReward()
    assert(not advice or page == "A" and hover and not waitingForNative,
        "The recycled native quest row retained the retired reward advice")
    if phase == "settled" and hover and page == "A" then assert(advice, "The settled quest lost its best reward advice") end
    local expectedAdvice = page == "A" and hover and not waitingForNative and (phase == "settled" or advice)
    local wanted = table.concat({final, expectedTitle, table.concat(expected, ","), tostring(expectedAdvice)}, "|")
    local seen = table.concat({observed(), title(), table.concat(found, ","), tostring(advice)}, "|")
    print(table.concat({"publication", from, action, phase, wanted, seen}, "\t"))
end

local function apply(from, action)
    local to = destination(from, action)
    local page, hovering = from:sub(1, 1), from:sub(3, 3) == "1"
    local priorTitle, beforeNative
    if action == "list" then
        SlashCmdList.BIGBISLIST("")
    elseif action == "offerA" or action == "offerB" then
        local replacement = quests[action:sub(-1)]
        if hovering and replacement ~= offer then
            -- The frame that just drew the tooltip had a full native time interval.
            GameTooltip.updateTooltipTimer = period
            priorTitle, beforeNative = title(), native:Postcalls()
        end
        if page == "C" then H.fireEvent("QUEST_PROGRESS") end
        offer = replacement
        H.fireEvent("QUEST_COMPLETE")
    elseif action == "finish" and to then
        H.fireEvent("QUEST_FINISHED")
        if hovering then pointer(false) end
    elseif action == "claim" and page ~= "C" then
        claimed, requiredChoice = nil, nil
        assert(QuestFrameCompleteQuestButton:IsVisible() and QuestFrameCompleteQuestButton:IsEnabled())
        QuestFrameCompleteQuestButton:GetScript("OnClick")(QuestFrameCompleteQuestButton)
        local selection = tonumber(from:sub(2, 2))
        if to then
            assert(claimed == selection and not requiredChoice, "The native hand-in sent a different choice")
            if hovering then pointer(false) end
        else
            assert(requiredChoice and not claimed, "A native hand-in without a choice should be unavailable")
        end
    elseif to and (action == "choose1" or action == "choose2") then
        local button = rewards.RewardButtons[tonumber(action:sub(-1))]
        assert(button:IsVisible())
        button:GetScript("OnClick")(button, "LeftButton")
    elseif action == "hover" and to then
        pointer(true)
    elseif action == "leave" and to then
        pointer(false)
    elseif action == "refresh" and to then
        H.fireEvent("QUEST_ITEM_UPDATE")
    end
    local final = to or from
    publish(from, action, "first", final, priorTitle, beforeNative)
    local tick = H.tick
    H.tick = function()
        local worked = tick()
        local waiting = beforeNative and native:Postcalls() == beforeNative
        if waiting then
            tooltipEnvironment.GameTooltip_OnUpdate(GameTooltip, 1 / 60)
        end
        publish(from, action, "intervening", final, priorTitle, beforeNative)
        return worked or waiting
    end
    H.settle()
    H.tick = tick
    assert(not beforeNative or native:Postcalls() > beforeNative, "The stationary native quest tooltip never redrew")
    publish(from, action, "settled", final)
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    return observed()
end

local function route(from, wanted)
    local queue, ways = {from}, {[from] = {}}
    local index = 1
    while index <= #queue do
        local state = queue[index]
        if state == wanted then return ways[state] end
        index = index + 1
        for _, action in ipairs(actions) do
            local nextState = destination(state, action)
            if nextState and not ways[nextState] then
                local path = {unpack(ways[state])}
                path[#path + 1] = action
                ways[nextState] = path
                queue[#queue + 1] = nextState
            end
        end
    end
    error("No native quest route to " .. wanted)
end

local current = observed()
local function visit(wanted)
    local path = route(current, wanted)
    for _, action in ipairs(path) do current = apply(current, action) end
    return table.concat(path, ",")
end
if mode == "recycle" then
    visit("A11c")
    assert(bestReward() and badge(row) == 135873, "The native quest control has no earned advice")
    current = apply(current, "offerB")
    assert(current == "B01c" and title() == "Wool Cloth" and not bestReward())

    visit("A11c")
    local count = native:Postcalls()
    GameTooltip.updateTooltipTimer = period
    -- Same quest and row, but the reply now describes a different reward.
    offer = {id = quests.A.id, wool, silk}
    H.fireEvent("QUEST_ITEM_UPDATE")
    assert(row.questID == quests.A.id and row.Name:GetText() == "Wool Cloth" and badge(row) == "-",
        "The native reward update retained the old row")
    assert(title() == "Mark of Fordring" and not bestReward(),
        "The updated native quest row retained the retired reward advice")
    for _ = 1, 60 do
        H.now = H.now + 1 / 60
        H.tick()
        tooltipEnvironment.GameTooltip_OnUpdate(GameTooltip, 1 / 60)
        assert(not bestReward(), "Retired quest advice returned during the matching native update")
        if native:Postcalls() > count then break end
    end
    assert(native:Postcalls() == count + 1 and title() == "Wool Cloth" and GameTooltip:GetOwner() == row,
        "The pinned tooltip did not draw the replacement reward for the stationary pointer")
    H.settle()
    assert(badge(row) == "-" and badge(rewards.RewardButtons[2]) == [[Interface\MoneyFrame\UI-GoldIcon]])
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    return
end
assert(start and destination(start, "list"), "Expected a starting state")
for _, action in ipairs(actions) do
    visit(start)
    local to = apply(current, action)
    current = to
    local wanted = destination(start, action)
    print(table.concat({"model", "direct", start, action, wanted or "unavailable", to}, "\t"))
end
if mode == "direct" then return end
for _, wanted in ipairs(states) do
    visit(start)
    local path = visit(wanted)
    print(table.concat({"model", "pair", start, path, wanted, current}, "\t"))
end
