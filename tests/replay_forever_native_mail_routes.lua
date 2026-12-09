-- Replay the pinned inbox selection, reused attachment and tooltip redraw.
-- The fixture supplies XML widgets, native item data and cursor movement.
local root, start, build = assert(arg[1]), assert(arg[2]), assert(arg[3])
local managerSource, mailSource, xmlSource = assert(arg[4]), assert(arg[5]), assert(arg[6])
local H = dofile("tests/lua_ui_harness.lua")
local function noop() end
local function zero() return 0 end
local function no() return false end

UnitClass = function() return "Paladin", "PALADIN", 2 end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
C_Container = {GetContainerNumSlots = zero, GetContainerItemID = noop, GetContainerItemLink = noop}
local native = dofile("tests/forever_native_tooltip.lua")(H)
GameTooltip:Hide()

-- Secure hooks execute after the real caller and preserve its return values.
function hooksecurefunc(object, method, hook)
    if type(object) == "string" then object, method, hook = _G, object, method end
    local original = assert(object[method], method)
    local function after(args, count, ...)
        hook(unpack(args, 1, count))
        return ...
    end
    object[method] = function(...) return after({...}, select("#", ...), original(...)) end
end

Enum.PlayerInteractionType = {MailInfo = 17}
local function mixin(object, source)
    for name, method in pairs(source) do object[name] = method end
    return object
end
Mixin = mixin
GenerateClosure = function(method, target) return function() return method(target) end end
assert(loadfile(managerSource))()
assert(loadfile(mailSource))()

local xml = assert(io.open(xmlSource, "r"))
local definitions = xml:read("*a")
xml:close()
local inboxScripts = assert(definitions:match('(<OnClick>%s*local modifiedClick = IsModifiedClick%("MAILAUTOLOOTTOGGLE"%).-</OnClick>)'))
local attachmentScripts = assert(definitions:match('<ItemButton name="OpenMailAttachment".-(<Scripts>.-</Scripts>)'))
local function xmlScript(scripts, tag)
    local body = assert(scripts:match("<" .. tag .. ">(.-)</" .. tag .. ">"))
    return assert(loadstring("return function(self, ...) " .. body .. " end", "Pinned mail " .. tag))()
end
local inboxClick = xmlScript(inboxScripts, "OnClick")
local onAttachmentUpdate, onAttachmentLoad = xmlScript(attachmentScripts, "OnUpdate"), xmlScript(attachmentScripts, "OnLoad")
local attachmentHandlers = {}
for _, event in ipairs({"OnEvent", "OnEnter", "OnLeave", "OnClick"}) do
    attachmentHandlers[event] = xmlScript(attachmentScripts, event)
end
local function nativeFrame(name, parent, methods)
    local frame = CreateFrame("Frame", name, parent)
    frame:SetSize(350, 200)
    if methods then mixin(frame, methods) end
    return frame
end

MailFrame = nativeFrame("MailFrame", UIParent, MailMixin)
MailFrame.SetTitle, MailFrame.SetPortraitToAsset = noop, noop
MailFrame:Hide()
InboxFrame = nativeFrame("InboxFrame", MailFrame, InboxMixin)
MailFrame.InboxFrame = InboxFrame
OpenMailFrame = nativeFrame("OpenMailFrame", UIParent, OpenMailMixin)
OpenMailFrame.SetPortraitToAsset = noop
OpenMailFrame:Hide()
SendMailFrame = nativeFrame("SendMailFrame", MailFrame)
SendMailFrame.SendMailAttachments = {}
for _, name in ipairs({"Money", "MoneyFrame", "BodyEditBox", "NameEditBox", "SubjectEditBox", "SendMoneyButton",
    "CODButton", "CODButtonText", "MoneyText", "ScrollFrame", "ScrollChildFrame", "HorizontalBarLeft2",
    "MailButton"}) do
    nativeFrame("SendMail" .. name, SendMailFrame)
end
for _, name in ipairs({"SendStationeryBackgroundLeft", "SendStationeryBackgroundRight", "SendMailFrameLockSendMail", "MailFrameTab2", "MailFrameInset",
    "InboxTooMuchMail"}) do nativeFrame(name, MailFrame) end
for _, name in ipairs({"Sender", "Subject", "BodyText", "ReplyButton", "InvoiceFrame", "LetterButton", "MoneyButton",
    "AttachmentText", "ScrollFrame", "ScrollChildFrame", "HorizontalBarLeft"}) do
    nativeFrame("OpenMail" .. name, OpenMailFrame)
end
for _, name in ipairs({"OpenMailFrameInset", "OpenStationeryBackgroundLeft", "OpenStationeryBackgroundRight", "ConsortiumMailFrame"}) do
    nativeFrame(name, OpenMailFrame)
end
OpenMailSender.Name = nativeFrame(nil, OpenMailSender)
OpenMailFrame.ReportSpamButton, OpenMailFrame.DeleteButton = nativeFrame(nil, OpenMailFrame), nativeFrame(nil, OpenMailFrame)
MailFrame.trialError = nativeFrame(nil, MailFrame)
for _, name in ipairs({"PrevPageButton", "NextPageButton", "PageTurnIndicatorLeft", "PageTurnIndicatorRight"}) do
    InboxFrame[name] = nativeFrame(nil, InboxFrame)
end

for index = 1, ATTACHMENTS_MAX do
    local button = CreateFrame("Button", "SendMailAttachment" .. index, SendMailFrame)
    button:SetSize(32, 32)
    button.ClearNormalTexture = function(self) self.normalTexture = nil end
    SendMailFrame.SendMailAttachments[index] = button
end
local inboxButtons = {}
for index = 1, INBOXITEMS_TO_DISPLAY do
    local name = "MailItem" .. index
    local button = CreateFrame("CheckButton", name .. "Button", InboxFrame)
    inboxButtons[index] = button
    button:SetScript("OnClick", inboxClick)
    button.IconBorder, button.IconOverlay = nativeFrame(nil, button), nativeFrame(nil, button)
    for _, region in ipairs({"ButtonIcon", "ButtonSlot", "ButtonCOD", "ButtonCODBackground", "Sender", "Subject", "ExpireTime"}) do
        nativeFrame(name .. region, InboxFrame)
    end
end
OpenMailFrame.OpenMailAttachments = {}
for index = 1, ATTACHMENTS_MAX_RECEIVE do
    local button = CreateFrame("Button", "OpenMailAttachmentButton" .. index, OpenMailFrame)
    button:SetSize(32, 32)
    button.GetID = function() return index end
    for event, handler in pairs(attachmentHandlers) do button:SetScript(event, handler) end
    onAttachmentLoad(button)
    OpenMailFrame.OpenMailAttachments[index] = button
end
local row = OpenMailFrame.OpenMailAttachments[1]

GameLimitedMode_IsActive, IsInGuild, IsModifiedClick = no, no, no
InputUtil = {IsGamepadUIEnabled = no, RegisterForInterfaceTransitions = noop, RegisterGamepadSetup = noop,
    RegisterGamepadInit = noop, RegisterGamepadUninit = noop}
C_ChatInfo = {PerformEmote = noop, CancelEmote = noop}
SOUNDKIT, PlaySound = {}, noop
INBOX, AMOUNT_TO_SEND, DELETE, TAKE_ATTACHMENTS, NO_ATTACHMENTS = "Inbox", "Amount to send", "Delete", "Take", "None"
PanelTemplates_SetNumTabs, PanelTemplates_SetTab, ButtonFrameTemplate_HideButtonBar = noop, noop, noop
MoneyInputFrame_SetPreviousFocus, MoneyInputFrame_SetNextFocus, MoneyFrame_SetMaxDisplayWidth = noop, noop, noop
OpenAllBags, CloseAllBags, SetSendMailShowing, StaticPopup_Hide = noop, noop, noop, noop
GetSendMailPrice, GetMoney, HasSendMailItem, MoneyFrame_Update, SetMoneyFrameColor = zero, zero, no, noop, noop
ShowUIPanel = function(frame) frame:Show() end
HideUIPanel = function(frame) frame:Hide() end
GameTooltip_Hide = function() GameTooltip:Hide(); GameTooltip.owner = nil end
local color = {r = 1, g = 1, b = 1}
HIGHLIGHT_FONT_COLOR, NORMAL_FONT_COLOR, GRAY_FONT_COLOR = color, color, color
GREEN_FONT_COLOR_CODE, FONT_COLOR_CODE_CLOSE, DAYS_ABBR = "", "", "%d days"
tinsert, tremove, min, floor, format = table.insert, table.remove, math.min, math.floor, string.format
SetItemButtonTexture = function(button, texture) button.itemTexture = texture end
SetItemButtonCount, SetItemButtonQuality, SetItemButtonTextureVertexColor = noop, noop, noop
local contents = {{15411, "Mark of Fordring", 3, "INVTYPE_NECK"}, {2589, "Linen Cloth", 1, ""}}
local function metadata(link)
    local id = tonumber(link) or tonumber(link:match("item:(%d+)"))
    for _, item in ipairs(contents) do
        if id == item[1] then return id, item[2], item[3], item[4] end
    end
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

local empty = {}
GetInboxNumItems = function() return #contents, #contents end
HasInboxItem = function(mail, index) return index == 1 and contents[mail] and not empty[mail] end
GetInboxItemLink = function(mail, index)
    if HasInboxItem(mail, index) then return "item:" .. contents[mail][1] end
end
GetInboxItem = function(mail, index)
    if HasInboxItem(mail, index) then
        local item = contents[mail]
        return item[2], item[1], 134400, 1, item[3], true, false
    end
end
GetInboxHeaderInfo = function(mail)
    return 134400, 134402, "Sender", "Message " .. mail, 0, 0, 10, not empty[mail] and 1 or nil,
        true, false, false, false
end
GetInboxText = function() return "Message body", nil, nil, false, false, false end
CanComplainInboxItem, InboxItemCanDelete = no, function() return true end
C_Mail = {CanCheckInbox = function() return true end}
CheckInbox = function()
    C_Timer.After(0, function() H.fireEvent("MAIL_INBOX_UPDATE") end)
end
local closing, takes = 0, 0
CloseMail = function() closing = closing + 1 end
TakeInboxItem = function(mail, index)
    assert(HasInboxItem(mail, index), "The attachment take targeted an empty or recycled slot")
    takes = takes + 1
    C_Timer.After(0, function()
        empty[mail] = true
        H.fireEvent("MAIL_INBOX_UPDATE")
    end)
end

native:Configure(noop, function(link) return select(2, metadata(link)) end, GetInventoryItemLink, nil, GetInboxItemLink)
MailFrame:OnLoad()
assert(definitions:find('mixin="MailMixin"', 1, true) and definitions:find('<OnEvent method="OnEvent"/>', 1, true))
MailFrame:SetScript("OnEvent", MailMixin.OnEvent)
MailFrame:SetScript("OnHide", MailMixin.OnHide)
OpenMailFrame:SetScript("OnHide", OpenMailMixin.OnHide)
InboxFrame:SetScript("OnShow", InboxMixin.Update)
H.loadForeverPackage(root)
local addon = BigBiSList
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", true, false)
H.settle()

local states = {"C", "I", "G0", "G1", "G2", "L0", "L1"}
local actions = {"open", "close", "gear", "cloth", "hover", "leave", "update"}
local messages = {gear = 1, cloth = 2}
local hovered, warmed, reenter = false, false, false
local names = {G = contents[1][2], L = contents[2][2]}
local function expected(state, action)
    if state == "C" then return action == "open" and "I" or nil end
    if action == "close" then return "C" end
    if action == "update" then return state end
    local item, mouse = state:sub(1, 1), state:sub(2, 2)
    local selected = action == "gear" and "G" or action == "cloth" and "L"
    if selected then return selected == item and "I" or selected .. "0" end
    if state == "I" then return end
    if action == "hover" and mouse ~= "1" then return item .. "1" end
    if action == "leave" and mouse == "1" then return item .. (item == "G" and "2" or "0") end
end
local function current()
    if not MailFrame:IsVisible() then return "C" end
    if not OpenMailFrame:IsVisible() then return "I" end
    local item = row.name == names.G and "G" or row.name == names.L and "L"
    assert(item and row:IsVisible(), "Mail did not render the expected native attachment")
    return item .. (hovered and "1" or item == "G" and reenter and "2" or "0")
end
local function glyph()
    for _, child in ipairs({row:GetChildren()}) do
        if child.corner and child.corner.symbol and child:IsVisible() then
            assert(child.corner.symbol:GetTexture() == 135873, "The mail badge used the wrong artwork")
            return true
        end
    end
    return false
end
local function tooltip()
    local text = GameTooltip:IsShown() and H.tooltipText(GameTooltip) or ""
    local title = text:match("^[^\n]+") or "-"
    if title ~= names.G then
        assert(not text:find("Big BiS List", 1, true), "Gear advice remained on another native attachment")
    end
    return title, text:find("Pre%-Raid upgrade") ~= nil
end
local function pointAtAttachment(enter)
    hovered = enter
    row:GetScript(enter and "OnEnter" or "OnLeave")(row)
end

local function step(action)
    local from = current()
    local destination = expected(from, action) or from
    local legal = expected(from, action) ~= nil
    local oldTitle, oldAdvice = tooltip()
    local oldPostcalls, oldClose = native:Postcalls(), closing
    if not legal then
        if action == "hover" then assert(not row:IsVisible() or hovered) end
        if action == "leave" then assert(not hovered) end
        if messages[action] then assert(not inboxButtons[messages[action]]:IsVisible()) end
    elseif action == "open" then
        H.fireEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", Enum.PlayerInteractionType.MailInfo)
        H.fireEvent("MAIL_SHOW")
    elseif action == "close" then
        if hovered then pointAtAttachment(false) end
        reenter = false
        H.fireEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", Enum.PlayerInteractionType.MailInfo)
        H.fireEvent("MAIL_CLOSED")
        assert(closing == oldClose + 1, "The interaction manager did not close the native inbox")
    elseif messages[action] then
        if hovered then pointAtAttachment(false) end
        reenter = false
        inboxButtons[messages[action]]:Click()
    elseif action == "hover" or action == "leave" then
        pointAtAttachment(action == "hover")
    elseif action == "update" then
        H.fireEvent("MAIL_INBOX_UPDATE")
    end
    assert(current() == destination, from .. "/" .. action .. " published the wrong native mail state")
    local item = destination:sub(1, 1)
    local wantTitle = destination:sub(2, 2) == "1" and names[item] or "-"
    local publishedAdvice = oldTitle == wantTitle and oldAdvice
    local function sample(phase)
        local title, advice = tooltip()
        local mark = glyph()
        local final = phase == "settled"
        local wantedMark = item == "G"
        if wantedMark and not warmed and from:sub(1, 1) ~= "G" and not final then
            if phase == "immediate" then wantedMark = false else wantedMark = nil end
        end
        local wantedAdvice = false
        if wantTitle == names.G then
            if final or publishedAdvice then wantedAdvice = true
            elseif phase ~= "immediate" then wantedAdvice = nil end
        end
        local message = from .. "/" .. action .. " " .. phase
        assert(title == wantTitle, message .. " exposed an old native attachment title: " .. title)
        assert(wantedMark == nil or wantedMark == mark, message .. " showed the wrong mail badge")
        assert(wantedAdvice == nil or wantedAdvice == advice, message .. " showed the wrong mail advice")
        if advice then publishedAdvice = true end
        local function fields(text, badge, advise)
            return table.concat({destination, text, tostring(badge), tostring(advise)}, "|")
        end
        if wantedMark == nil or wantedAdvice == nil then
            print(table.concat({"mail-observed", from, action, phase, fields(title, mark, advice)}, "\t"))
        end
        if wantedMark == nil then mark = nil end
        if wantedAdvice == nil then advice = nil end
        print(table.concat({warmed and "publication" or "setup-publication", from, action, phase,
            fields(wantTitle, wantedMark, wantedAdvice), fields(title, mark, advice)}, "\t"))
    end
    sample("immediate")
    if hovered and row:IsVisible() then
        onAttachmentUpdate(row)
        sample("first")
    end
    local tick, last = H.tick, nil
    H.tick = function()
        local result = tick()
        local title, advice = tooltip()
        local visible = tostring(glyph()) .. "|" .. title .. "|" .. tostring(advice)
        if visible ~= last then
            sample("intervening")
            last = visible
        end
        return result
    end
    H.settle()
    H.tick = tick
    sample("settled")
    if destination == "G1" then reenter = true end
    if hovered and row:IsVisible() then
        H.fireEvent("MAIL_INBOX_UPDATE")
        sample("settled")
    end
    if action == "hover" and legal then
        assert(native:Postcalls() > oldPostcalls, "The pinned inbox item did not reach TooltipDataProcessor")
    end
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    return current()
end

if arg[7] == "timing" then
    step("open")
    step("gear")
    local profile = debugprofilestop
    local calls = 0
    debugprofilestop = function()
        calls = calls + 1
        return H.now * 1000 + calls * .01
    end
    local timings = addon.UI:GetPerformanceStats()
    local before = timings.totalTimes and timings.totalTimes["acquisition panel update"] or 0
    H.fireEvent("MAIL_INBOX_UPDATE")
    debugprofilestop = profile
    local after = timings.totalTimes and timings.totalTimes["acquisition panel update"] or 0
    assert(after > before, "The native mail update callback escaped whole-addon frame accounting")
    print(("mail timing callback %.3f ms"):format(after - before))
    return
end

local function visit(target)
    local initial = current()
    local queue, paths, index = {initial}, {[initial] = {}}, 1
    while queue[index] and not paths[target] do
        local state = queue[index]
        index = index + 1
        for _, action in ipairs(actions) do
            local destination = expected(state, action)
            if destination and not paths[destination] then
                local path = {unpack(paths[state])}
                path[#path + 1] = action
                paths[destination] = path
                queue[#queue + 1] = destination
            end
        end
    end
    local route = assert(paths[target], target)
    for _, action in ipairs(route) do step(action) end
    return table.concat(route, ",")
end

-- Prime the exact comparison through a real attachment and witness both
-- initial presentation and subsequent reuse on the same native button.
step("open")
step("gear")
step("hover")
step("close")
warmed = true
if arg[7] == "take" then
    visit("G1")
    row:Click()
    assert(takes == 1 and not empty[1] and tooltip() == names.G, "The attachment vanished before the server event")
    H.settle()
    assert(empty[1] and not row:IsVisible() and not glyph(), "The server event stranded the taken attachment")
    pointAtAttachment(false)
    inboxButtons[2]:Click()
    pointAtAttachment(true)
    assert(tooltip() == names.L and not glyph(), "The reused attachment exposed a stale mail badge or tooltip")
    return
end
if arg[7] == "settings" then
    visit("G1")
    assert(glyph() and select(2, tooltip()), "The initial mail attachment lacked its settled advice")
    pointAtAttachment(false)
    SlashCmdList.BIGBISLIST("")
    H.settle()
    local ui = addon.UI
    assert(ui:GetSelection().tab == "By Slot" and ui.stickyHeaderMode == "phase")
    assert(ui.settingsButton:IsVisible())
    ui.settingsButton:Click()
    H.settle()
    local nav = assert(ui.settingsWidgetPools.navigation[1].buttons.gearhighlights)
    assert(nav:IsVisible())
    nav:Click()
    H.settle()
    local toggle
    for _, widget in ipairs(ui.settingsWidgetPools.toggle) do
        if widget:IsVisible() and widget.label:GetText() == "Mail attachments" then toggle = widget.button; break end
    end
    assert(toggle and toggle:IsVisible() and toggle:IsEnabled() and toggle:GetChecked())
    toggle:Click()
    H.fireEvent("MAIL_INBOX_UPDATE")
    H.settle()
    assert(not glyph() and not toggle:GetChecked(), "The mail Settings control left its old glyph visible")
    pointAtAttachment(true)
    H.settle()
    assert(tooltip() == names.G, "Turning off mail glyphs replaced Blizzard's attachment tooltip")
    pointAtAttachment(false)
    toggle:Click()
    H.fireEvent("MAIL_INBOX_UPDATE")
    H.settle()
    assert(glyph() and toggle:GetChecked(), "The mail Settings control did not restore the live attachment badge")
    ui.settingsBackButton:Click()
    H.settle()
    assert(ui:GetSelection().tab == "By Slot" and ui.stickyHeaderMode == "phase" and glyph())
    print("mail-settings retained the native item, restored the visible badge and returned to By Slot")
    return
end
if arg[7] == "cold" then return end
for _, action in ipairs(actions) do
    visit(start)
    local destination = step(action)
    print(table.concat({"model", "direct", start, action, expected(start, action) or "unavailable", destination}, "\t"))
end
if arg[7] ~= "direct" then
    for _, target in ipairs(states) do
        visit(start)
        print(table.concat({"model", "pair", start, visit(target), target, current()}, "\t"))
    end
end
