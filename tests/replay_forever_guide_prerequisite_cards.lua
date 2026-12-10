-- Recycle a Gear Guide prerequisite card and deliver its pinned item callbacks.
local root, build, source, scenario = unpack(arg)
assert(root and build and source and scenario)
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 56 end
local pin = source .. "/Interface/AddOns/"
local clientSearch = pin .. "Blizzard_SharedXML/Shared/InputBox/InputBoxTemplates.lua"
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
local shard, formula = 10441, 249494
H.coldItems[shard], H.coldItems[formula] = true, true
H.itemNames[shard], H.itemNames[formula] = "Glowing Shard", "Formula: Libram of Invocation"
local requests = {}
C_QuestLog, C_Spell = C_QuestLog or {}, C_Spell or {}
C_Item = {
    GetItemInfo = GetItemInfo, GetItemInfoInstant = GetItemInfoInstant,
    DoesItemExistByID = function(id) return type(id) == "number" and id > 0 end,
    IsItemDataCachedByID = function(id) return not H.coldItems[id] end,
    GetItemNameByID = function(id) return (GetItemInfo(id)) end,
    GetItemIconByID = function(id) return (select(10, GetItemInfo(id))) end,
    RequestLoadItemDataByID = function(id)
        requests[id] = (requests[id] or 0) + 1
        if not H.coldItems[id] then H.fireEvent("ITEM_DATA_LOAD_RESULT", id, true) end
    end,
}
Mixin = function(destination, source)
    for name, value in pairs(source) do destination[name] = value end
    return destination
end
CreateFromMixins = function(source) return Mixin({}, source) end
CallErrorHandler = geterrorhandler()
local protectedCall = xpcall
xpcall = function(callback, handler, ...)
    local args = {...}
    return protectedCall(function() return callback(unpack(args)) end, handler)
end
local itemAPI = pin .. "Blizzard_ObjectAPI/Mainline/"
assert(loadfile(itemAPI .. "AsyncCallbackSystem.lua"))()
assert(loadfile(itemAPI .. "Item.lua"))()
local itemRef = setmetatable({
    LinkProcessorResponse = {Handled = 1},
    LinkUtil = {ProcessLink = function(link, text, context)
        assert(text == link and context.button == "LeftButton" and context.frame == nil)
    end},
    IsModifiedClick = function() return false end,
    ShowUIPanel = function(panel) panel:Show() end,
}, {__index = _G})
setfenv(assert(loadfile(pin .. "Blizzard_UIPanels_Game/Mainline/ItemRef.lua")), itemRef)()
SetItemRef = itemRef.SetItemRef
ItemRefTooltip:Hide()
ItemRefTooltip.ItemRefSetHyperlink = itemRef.ItemRefTooltipMixin.ItemRefSetHyperlink
function ItemRefTooltip:SetPadding() end
function ItemRefTooltip:GetLeftLine() end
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

local function search(name, id)
    local box=assert(ui.searchBox)
    assert(box:IsVisible())
    box:SetFocus()
    box:GetScript("OnEditFocusGained")(box)
    box:SetText(name)
    box:GetScript("OnTextChanged")(box,true)
    box:GetScript("OnEnterPressed")(box)
    box:GetScript("OnEditFocusLost")(box)
    H.settle()
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        if frame:IsVisible() and frame.boundData and frame.boundData.item_id == id then return frame end
    end
    error("Missing search row "..id)
end
local function findCard(id)
    for _, pane in ipairs(ui.detailsWidgetPools["source-items"] or {}) do
        for _, card in ipairs(pane.cards) do
            if card:IsVisible() and card.identity.itemId == id then return card end
        end
    end
end
local function inspect(frame)
    frame:GetScript("OnMouseUp")(frame,"LeftButton")
    H.now=H.now+1/60
    H.tick()
    H.settle()
end
local function snapshot(stage, id, selected)
    local card=assert(findCard(id),"Missing source card "..id)
    assert(ui.selectedItemId==selected and ui.details:IsVisible())
    local origin=assert(card.originRows[1])
    print("prerequisite", stage, id, selected, card.name:GetText(), card.role:GetText(),
        origin.name:GetText(), origin.rate:GetText(), tostring(card.identity.itemLink),
        card.identity.icon:GetTexture(), requests[id] or 0)
    assert(#H.errors==0,table.concat(H.errors,"\n"))
    return card
end
inspect(search("Talbar Mantle",10657))
local old=snapshot("before replacement",shard,10657)
old.identity:GetScript("OnEnter")(old.identity)
assert(GameTooltip:GetOwner()==old.identity and GameTooltip.hyperlink=="item:"..shard)
-- The test frame does not deliver native OnHide to still-shown children
-- when a pooled ancestor hides. Deliver the old identity's callback when
-- the search first retires its source block.
local tick, retired = H.tick, false
function H.tick()
    local visible = old.identity:IsVisible()
    local ran = tick()
    if visible and not old.identity:IsVisible() then
        assert(not retired)
        retired = true
        old.identity:GetScript("OnHide")(old.identity)
    end
    return ran
end
local second=search("Libram of Invocation",249442)
H.tick=tick
assert(retired)
print("retirement", tostring((findCard(shard))), tostring(old.identity.itemId), GameTooltip:IsVisible())
assert(not findCard(shard) and not old.identity.itemId and not GameTooltip:IsVisible(),
    "A filtered-out source retained its identity or tooltip")
inspect(second)
local newer=snapshot("new source pending",formula,249442)
assert(newer==old and newer.identity.itemId==formula,"The fixture did not recycle the source widget")
H.coldItems[shard]=nil
H.fireEvent("ITEM_DATA_LOAD_RESULT",shard,true)
H.now=H.now+1/60
H.tick()
snapshot("old callback drained",formula,249442)
assert(newer.name:GetText()~="Glowing Shard" and not newer.identity.itemLink,
    "A late prerequisite event rewrote the recycled recipe card")
if scenario == "failed" or scenario == "withheld" or scenario == "never" then
    local request=assert(ui.pendingItemLoads[formula])
    assert(request.requested and not request.failed and requests[formula]==1)
    if scenario == "failed" then
        H.fireEvent("ITEM_DATA_LOAD_RESULT",formula,false)
    else
        H.now=math.max(H.now,request.requestedAt+5.1)
        H.tick()
    end
    H.settle()
    assert(request.failed and not request.requested and requests[formula]==1)
    snapshot("settled fallback "..scenario,formula,249442)
    assert(newer.name:GetText()=="Item "..formula and not newer.identity.itemLink)
    if scenario == "never" then
        H.now=H.now+10
        H.settle()
        snapshot("long withheld",formula,249442)
        assert(newer.name:GetText()=="Item "..formula and not newer.identity.itemLink and requests[formula]==1)
        return
    end
end
H.coldItems[formula]=nil
H.fireEvent("ITEM_DATA_LOAD_RESULT",formula,true)
H.now=H.now+1/60
H.tick()
snapshot("matching first draw",formula,249442)
assert(newer.name:GetText()=="Formula: Libram of Invocation" and newer.identity.itemLink=="item:"..formula,
    "The matching native result did not restore the current prerequisite artwork and identity")
assert(newer.identity.icon:GetTexture()==100000+formula)
newer.identity:Click()
assert(ItemRefTooltip:IsVisible() and ItemRefTooltip.hyperlink=="item:"..formula and ui.selectedItemId==249442)
H.fireEvent("ITEM_DATA_LOAD_RESULT",formula,true)
H.settle()
snapshot("duplicate settled",formula,249442)
assert(not ui.pendingItemLoads[formula] and requests[formula]==1)
