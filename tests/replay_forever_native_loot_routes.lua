-- The pinned loot mixins own the panel, item click and native tooltip.
local root, start, build, panelSource, lootSource, lootXML = unpack(arg)
local H = dofile("tests/lua_ui_harness.lua")
local function noop() end
local function no() return false end
local function zero() return 0 end
local function mixin(frame, source)
    for key, value in pairs(source) do frame[key] = value end
    return frame
end
local function frame(kind, parent)
    return CreateFrame(kind or "Frame", nil, parent)
end
local function closure(method, ...)
    local args = {...}
    return function() return method(unpack(args)) end
end
local function after(args, count, hook, ...)
    hook(unpack(args, 1, count))
    return ...
end
function hooksecurefunc(object, method, hook)
    if type(object) == "string" then object, method, hook = _G, object, method end
    local original = assert(object[method], method)
    object[method] = function(...) return after({...}, select("#", ...), hook, original(...)) end
end

UnitClass = function() return "Paladin", "PALADIN", 2 end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
C_Container = {GetContainerNumSlots = zero, GetContainerItemID = noop, GetContainerItemLink = noop}
local native = dofile("tests/forever_native_tooltip.lua")(H)
GameTooltip:Hide()
local escape
GameMenuEscPriority = {AddOnPost2 = 80}
RegisterGameMenuEscHandler = function(_, dispatch) escape = dispatch end
CreateFromMixins = function(source) return mixin({}, source) end
GenerateClosure = closure
assert(loadfile(panelSource))()
assert(loadfile(lootSource))()
local xml = assert(io.open(lootXML))
local definitions = xml:read("*a")
xml:close()
local function bind(frame, template, wanted)
    local block = assert(definitions:match('<Frame name="' .. template .. '".-\n\t</Frame>'), template)
    for _, event in ipairs(wanted) do
        local method = assert(block:match("<" .. event .. ' method="([^"]+)"'))
        frame:SetScript(event, assert(frame[method]))
    end
end

FrameUtil = {
    RegisterFrameForEvents = function(owner, events)
        for _, event in ipairs(events) do owner:RegisterEvent(event) end
    end,
    UnregisterFrameForEvents = function(owner, events)
        for _, event in ipairs(events) do owner:UnregisterEvent(event) end
    end,
}
ScrollingFlatPanelMixin.Resize = noop
EditModeSystemMixin = {OnSystemLoad = noop}
GamepadMode = {FrameControlsManager = {ReturnToPlayerControl = noop, DisableReturnToPlayerControl = noop,
    FrameShown = noop, FrameHidden = noop}}
InputUtil = {IsGamepadUIEnabled = no, RegisterForInterfaceTransitions = noop, RegisterGamepadSetup = noop,
    RegisterGamepadInit = noop, RegisterGamepadUninit = noop}
SmartNavigation_AddJumpNavigationOverride, SmartNavigation_RegisterOutgoingDirNavCallback = noop, noop
SmartNavigation_MarkFrameNonCollapsingScrollBoxElement = noop
SMART_NAV_INPUT_DIRECTION = {UP = 1, DOWN = 2}
ShowUIPanel = function(owner) owner:Show() end
HideUIPanel = function(owner) owner:Hide() end
GetCVarBool, IsFishingLoot, IsModifiedClick = no, no, no
PlaySound, StaticPopup_Hide, CursorUpdate, CursorOnUpdate, ResetCursor = noop, noop, noop, noop, noop
SOUNDKIT, EventRegistry = {}, {TriggerEvent = noop}
ColorManager = {GetColorDataForItemQuality = noop}
SetItemButtonTextureVertexColor, SetItemButtonNormalTextureVertexColor, SetItemButtonQuality = noop, noop, noop
Enum.LootSlotType, Enum.ItemQuality = {Item = 1, Currency = 2, Money = 3, None = 0}, {Common = 1}
ITEM_QUALITY1_DESC, ITEM_QUALITY3_DESC = "Common", "Rare"
CreateDataProvider = function()
    return {Insert = function(self, data) self[#self + 1] = data end, IsEmpty = function(self) return #self == 0 end}
end
CreateScrollBoxListLinearView = function()
    return {SetElementFactory = function(self, callback) self.factory = callback end}
end
ScrollUtil = {InitScrollBoxWithScrollBar = function(owner, _, view) owner.view = view end}
ScrollBoxListMixin = {Event = {OnInitializedFrame = "OnInitializedFrame"}}

LootFrame = mixin(mixin(frame("Frame", UIParent), ScrollingFlatPanelMixin), LootFrameMixin)
local panel = LootFrame
panel:Hide()
panel.SetTitle, panel.ApplySystemAnchor = noop, noop
panel.ShowAnim = {Play = noop, Stop = noop}
panel.HideAnim = frame("Frame", panel)
panel.HideAnim.Stop = noop
function panel.HideAnim:Play()
    C_Timer.After(0, function() self:GetScript("OnFinished")(self) end)
end
local box = frame("Frame", panel)
panel.ScrollBox, panel.ScrollBar, box.ScrollTarget = box, frame("Frame", panel), frame("Frame", box)
local shadow = box:CreateTexture()
shadow.SetTexCoord = noop
box.SetShadowsFrameLevel, box.SetShadowsScale = noop, noop
box.GetUpperShadowTexture, box.GetLowerShadowTexture = function() return shadow end, function() return shadow end
local row = mixin(frame("Frame", box), LootFrameItemElementMixin)
row.Item = frame("Button", row)
row.Item.icon, row.Item.Count = row.Item:CreateTexture(), row.Item:CreateFontString()
row.Text, row.QualityText = row:CreateFontString(), row:CreateFontString()
row.IconQuestTexture, row.HighlightNameFrame, row.PushedNameFrame = row:CreateTexture(), row:CreateTexture(), row:CreateTexture()
row.ShowAnim, row.SlideOutRightAnim = {Play = noop}, {Stop = noop}
row.HighlightNameFrame:Hide()
function row:GetElementData() return self.elementData end
function box:GetDataProvider() return self.provider end
function box:RemoveDataProvider() self.provider = nil; row:Hide() end
function box:FindFrameByPredicate(predicate)
    if self.provider and row.elementData and predicate(row) then return row end
end
function box:ForEachFrame(visit)
    if self.provider and row.elementData then visit(row) end
end
function box:RegisterCallback(_, callback, owner) self.initCallback, self.initOwner = callback, owner end
function box:SetDataProvider(provider)
    self.provider = provider
    row.elementData = provider[1]
    assert(row.elementData)
    self.view.factory(function(template, initialize)
        assert(template == "LootFrameItemElementTemplate")
        initialize(row, row.elementData)
    end, row.elementData)
    row:Show()
    if self.initCallback then self.initCallback(self.initOwner, row) end
end

local gear, cloth = {15411, "Mark of Fordring", 3, "INVTYPE_NECK"}, {2589, "Linen Cloth", 1, ""}
local item, taken = gear, false
local function linkFor(index)
    if index == 1 then return "item:" .. item[1] end
end
local function metadata(link)
    local id = tonumber(link) or tonumber(link:match("item:(%d+)"))
    if gear[1] == id then return gear end
    if cloth[1] == id then return cloth end
    return {id, "Item " .. id, 1, ""}
end
GetNumLootItems = function() return 1 end
GetLootSlotType = function(index) return index == 1 and Enum.LootSlotType.Item or Enum.LootSlotType.None end
GetLootSlotLink = linkFor
GetLootSlotInfo = function(index)
    assert(index == 1)
    return 134400, item[2], 1, nil, item[3], false, false, nil, false, false
end
C_Item = {
    GetItemInfoInstant = function(link)
        local data = metadata(link)
        return data[1], "", "", data[4], 134400, data[4] == "" and 7 or 4, 0
    end,
    GetItemInfo = function(link)
        local data = metadata(link)
        return data[2], "item:" .. data[1], data[3], 60, 40, "", "", 1, data[4], 134400
    end,
    IsItemDataCachedByID = function() return true end,
}
GetItemInfo, GetItemInfoInstant = C_Item.GetItemInfo, C_Item.GetItemInfoInstant
local closes, takes = 0, 0
CloseLoot = function()
    closes = closes + 1
    C_Timer.After(0, function() H.fireEvent("LOOT_CLOSED") end)
end
LootSlot = function(slot)
    assert(slot == 1 and not taken, "Loot click targeted a cleared slot")
    takes = takes + 1
    C_Timer.After(0, function()
        taken = true
        H.fireEvent("LOOT_SLOT_CLEARED", slot)
    end)
end
native:Configure(noop, function(link) return metadata(link)[2] end, GetInventoryItemLink, nil, nil, linkFor)
bind(panel, "LootFrame", {"OnLoad", "OnEvent", "OnShow", "OnHide"})
bind(row, "LootFrameElementTemplate", {"OnLoad"})
panel:GetScript("OnLoad")(panel)
row:GetScript("OnLoad")(row)
-- The real row OnUpdate only redraws a tooltip that is still owned. The
-- harness dispatches this callback on the explicit hover and replacement.
local rowUpdate = row.Item:GetScript("OnUpdate")
row.Item:SetScript("OnUpdate", nil)
H.loadForeverPackage(root)
local addon = BigBiSList
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, false)
H.settle()

local states = {"C", "G0", "G1", "L0", "L1", "E"}
local actions = {"open", "escape", "gear", "cloth", "hover", "leave", "take"}
local function expected(source, action)
    local page, hover = source:sub(1, 1), source:sub(2, 2)
    if action == "open" and page == "C" then return "G0" end
    if action == "escape" and page ~= "C" then return "C" end
    if page ~= "G" and page ~= "L" then return end
    if action == "gear" and page == "L" then return "G" .. hover end
    if action == "cloth" and page == "G" then return "L" .. hover end
    if action == "hover" and hover == "0" then return page .. "1" end
    if action == "leave" and hover == "1" then return page .. "0" end
    if action == "take" then return "E" end
end

local function observedState()
    if not panel:IsVisible() then return "C" end
    if not row:IsVisible() then return "E" end
    local title = row.Text:GetText()
    local page = title == gear[2] and "G" or title == cloth[2] and "L"
    return assert(page, title) .. (GameTooltip:IsVisible() and "1" or "0")
end
local function badge()
    for _, anchor in ipairs({row, row.Item}) do
        for _, child in ipairs({anchor:GetChildren()}) do
            if child.corner and child.corner.symbol and child:IsVisible() then
                assert(child.corner.symbol:GetTexture() == 135873, "The loot badge used the wrong artwork")
                return true
            end
        end
    end
    return false
end
local function readPresentation()
    local title = GameTooltip:IsVisible() and H.tooltipText(GameTooltip):match("^[^\n]+") or "-"
    local advice = GameTooltip:IsVisible() and H.tooltipText(GameTooltip):find("Pre%-Raid upgrade") ~= nil
    return title, badge(), advice
end
local function pointer(enters)
    row.Item:GetScript(enters and "OnEnter" or "OnLeave")(row.Item)
end
local function fields(title, marked, advice)
    return table.concat({title, tostring(marked), tostring(advice)}, "|")
end
local function perform(source, action)
    assert(observedState() == source)
    local target = expected(source, action)
    local destination = target or source
    local oldCloses, oldTakes = closes, takes
    local oldTitle, oldMark, oldAdvice = readPresentation()
    local oldOpen = source:sub(1, 1)
    local alreadyHovered = source:sub(2, 2) == "1"
    local replacedWhileHovered = alreadyHovered and (action == "gear" or action == "cloth") and target
    if not target then
        if action == "take" then assert(not row.Item:IsVisible()) end
        if action == "hover" then assert(not row.Item:IsVisible() or alreadyHovered) end
        if action == "escape" then assert(not escape()) end
        if action == "leave" then assert(not GameTooltip:IsVisible()) end
    elseif action == "open" then
        item, taken = gear, false
        H.fireEvent("LOOT_OPENED", false, false)
    elseif action == "escape" then
        if alreadyHovered then pointer(false) end
        assert(escape())
    elseif action == "gear" or action == "cloth" then
        item = action == "gear" and gear or cloth
        H.fireEvent("LOOT_SLOT_CHANGED", 1)
    elseif action == "hover" or action == "leave" then
        pointer(action == "hover")
    elseif action == "take" then
        if alreadyHovered then pointer(false) end
        row.Item:Click("LeftButton")
    end
    local markedOnce = oldOpen == "G" and oldMark
    local advisedOnce = oldOpen == "G" and oldAdvice
    local function sample(phase, final)
        local page = destination:sub(1, 1)
        local expectedTitle = destination:sub(2, 2) == "1" and (page == "G" and gear[2] or cloth[2]) or "-"
        local title, marked, advice = readPresentation()
        local expectedMark = page == "G" and (final or markedOnce)
        if action == "take" and not final and row:IsVisible() then expectedMark = oldMark end
        local expectedAdvice = expectedTitle == gear[2] and (final or advisedOnce)
        assert(title == expectedTitle, source .. "/" .. action .. " published a stale native loot title")
        local markPending = not final and page == "G" and not markedOnce
        local advicePending = not final and expectedTitle == gear[2] and not advisedOnce
        if markPending or advicePending then
            print(table.concat({"loot-observed", source, action, phase, fields(title, marked, advice)}, "\t"))
        end
        if not markPending then
            assert(marked == expectedMark, source .. "/" .. action .. " " .. phase .. " showed the wrong loot badge")
        else
            markedOnce = marked
            expectedMark, marked = nil, nil
        end
        if not advicePending then
            assert(advice == expectedAdvice, source .. "/" .. action .. " " .. phase .. " showed the wrong loot advice")
        else
            advisedOnce = advice
            expectedAdvice, advice = nil, nil
        end
        print(table.concat({"publication", source, action, phase, fields(expectedTitle, expectedMark, expectedAdvice),
                            fields(title, marked, advice)}, "\t"))
    end
    if replacedWhileHovered then
        local title, marked, advice = readPresentation()
        assert(title == oldTitle and not marked and advice == oldAdvice,
            source .. "/" .. action .. " did not clear the replaced loot badge before the next hover draw")
        print(table.concat({"publication", source, action, "immediate", fields(oldTitle, false, oldAdvice),
                            fields(title, marked, advice)}, "\t"))
        rowUpdate(row.Item)
        sample("first", false)
    else
        sample("immediate", false)
    end
    local tick = H.tick
    H.tick = function()
        local worked = tick()
        sample("intervening", false)
        return worked
    end
    H.settle()
    H.tick = tick
    sample("settled", true)
    assert(observedState() == destination, source .. "/" .. action .. " published the wrong loot state")
    assert(closes == oldCloses + (target and action == "escape" and 1 or 0))
    assert(takes == oldTakes + (target and action == "take" and 1 or 0))
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    return destination, target
end

local function routes(source)
    local queue, paths = {source}, {[source] = {}}
    local index = 1
    while queue[index] do
        local from = queue[index]
        index = index + 1
        for _, action in ipairs(actions) do
            local target = expected(from, action)
            if target and not paths[target] then
                local path = {unpack(paths[from])}
                path[#path + 1] = action
                paths[target], queue[#queue + 1] = path, target
            end
        end
    end
    return paths
end
local current = "C"
local function visit(target)
    local path = assert(routes(current)[target])
    for _, action in ipairs(path) do current = perform(current, action) end
    return table.concat(path, ",")
end
for _, action in ipairs(actions) do
    visit(start)
    local destination
    current, destination = perform(start, action)
    print(table.concat({"model", "direct", start, action, destination or "unavailable", current}, "\t"))
end
for _, target in ipairs(states) do
    visit(start)
    local path = visit(target)
    print(table.concat({"model", "pair", start, path, target, current}, "\t"))
end
