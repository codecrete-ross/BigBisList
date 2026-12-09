return function(pinned, eventPath)
    -- The harness supplies the XML-created dropdown frames and display services.
    -- Local runs use Blizzard's Lua opening, click, refresh and dismiss handlers.
    local list = CreateFrame("Frame", "DropDownList1", UIParent)
    local submenu = CreateFrame("Frame", "DropDownList2", UIParent)
    list:SetSize(260, 230)
    list:Hide()
    submenu:Hide()
    CreateFrame("Frame", "DropDownList1Backdrop", list)
    CreateFrame("Frame", "DropDownList1MenuBackdrop", list)
    UIDropDownMenuDelegate = {SetAttribute = function(_, key, value)
        if key == "openmenu" then UIDROPDOWNMENU_OPEN_MENU = value end
    end}
    UIDropDownMenu_ClearCustomFrames = function() end
    UIDropDownMenu_GetSelectedName = function() end
    UIDropDownMenu_GetSelectedID = function() end
    UIDropDownMenu_GetSelectedValue = function() end
    UIDropDownMenu_RefreshDropDownSize = function() end
    UIDropDownMenu_GetButtonWidth = function(button) return button:GetWidth() end
    GetChild = function(parent, name, suffix)
        local child = _G[name .. suffix]
        if not child and suffix == "Icon" then child = parent:CreateTexture(name .. suffix, "ARTWORK") end
        return child
    end
    GetCVar = function() return "0" end
    SmartNavigation = {OnDropDownShown = function() end}
    SOUNDKIT = {U_CHAT_SCROLL_BUTTON = 1}
    PlaySound = function(sound) assert(sound == SOUNDKIT.U_CHAT_SCROLL_BUTTON) end
    list.IsMouseOver, submenu.IsMouseOver = function() return false end, function() return false end
    VIDEO_QUALITY_LABEL6 = ""
    UIDROPDOWNMENU_MAXBUTTONS = 0

    local menuButtons, options = {}, {}
    local inside = false
    list.IsMouseOver = function() return inside end
    UIDropDownMenu_Initialize = function(frame, callback, displayMode, level)
        frame.initialize, frame.displayMode = callback, displayMode or frame.displayMode
        list.dropdown, list.numButtons = frame, 0
        for value in pairs(options) do options[value] = nil end
        for _, button in ipairs(menuButtons) do button:Hide() end
        callback(frame, level)
    end
    UIDropDownMenu_AddButton = function(info, level)
        local value = info.value or info.text
        assert((level or 1) == 1 and not options[value])
        local index = list.numButtons + 1
        local button = menuButtons[index]
        if not button then
            local name = "DropDownList1Button" .. index
            button = CreateFrame("Button", name, list)
            button:SetSize(240, 18)
            button.LockHighlight, button.UnlockHighlight = function() end, function() end
            button.icon = button:CreateTexture(nil, "ARTWORK")
            button.check = button:CreateTexture(name .. "Check", "ARTWORK")
            button.uncheck = button:CreateTexture(name .. "UnCheck", "ARTWORK")
            button.NewFeature = button:CreateTexture(nil, "ARTWORK")
            button:CreateFontString(name .. "NormalText", "ARTWORK")
            button:SetScript("OnClick", UIDropDownMenuButton_OnClick)
            menuButtons[index], UIDROPDOWNMENU_MAXBUTTONS = button, index
        end
        button.value, button.func, button.checked = info.value, info.func, info.checked
        button.arg1, button.arg2 = info.arg1, info.arg2
        button.keepShownOnClick, button.notCheckable = info.keepShownOnClick, info.notCheckable
        button.ignoreAsMenuSelection = info.ignoreAsMenuSelection
        button:SetText(info.text)
        button:SetEnabled(not info.disabled)
        button:Show()
        list.numButtons, options[value] = index, button
    end

    local function showChecks()
        for _, button in pairs(options) do
            local checked = not button.notCheckable and
                (type(button.checked) == "function" and button.checked(button) == true or button.checked == true)
            button.check:SetShown(checked)
            button.uncheck:SetShown(not button.notCheckable and not checked)
        end
    end
    if pinned and pinned ~= "-" then
        local source = assert(io.open(pinned, "r"))
        local content = source:read("*a")
        source:close()
        local function section(first, after)
            local firstLine = assert(content:find(first, 1, true))
            return content:sub(firstLine, assert(content:find(after, firstLine + #first, true)) - 1)
        end
        local callers = {
            section("function UIDropDownMenu_Refresh(frame", "function UIDropDownMenu_RefreshAll("),
            section("function UIDropDownMenuButton_OnClick(", "function UIDropDownMenu_OnShow("),
        }
        assert(loadstring("local envTable = _G\n" .. table.concat(callers, "\n"), "@" .. pinned))()
    else
        -- Public runners can exercise the client contract without its XML export.
        UIDropDownMenu_Refresh = showChecks
        UIDropDownMenuButton_OnClick = function(button, mouse)
            local checked = button.checked
            if type(checked) == "function" then checked = checked(button) end
            if button.keepShownOnClick then
                if not button.notCheckable then checked = not checked end
            else
                button:GetParent():Hide()
            end
            if type(button.checked) ~= "function" then button.checked = checked end
            if button.func then button.func(button, button.arg1, button.arg2, checked, mouse) end
        end
        ToggleDropDownMenu = function(level, _, frame)
            assert(level == 1)
            local closes = list:IsShown() and list.dropdown == frame
            list:Hide()
            if closes then return end
            UIDROPDOWNMENU_OPEN_MENU = frame
            UIDropDownMenu_Initialize(frame, frame.initialize, nil, level)
            if list.numButtons > 0 then list:Show() end
        end
        CloseDropDownMenus = function() list:Hide(); submenu:Hide() end
        UIDropDownMenu_HandleGlobalMouseEvent = function(button, event)
            if not inside and event == "GLOBAL_MOUSE_DOWN" and (button == "LeftButton" or button == "RightButton") then
                CloseDropDownMenus()
            end
        end
    end
    list:HookScript("OnShow", showChecks)
    local mouseEvent = function(button, event) UIDropDownMenu_HandleGlobalMouseEvent(button, event) end
    if eventPath and eventPath ~= "-" then
        local source = assert(io.open(eventPath, "r"))
        local content = source:read("*a")
        source:close()
        local first = assert(content:find("local function ClearCurrentKeyboardFocus(", 1, true))
        local after = assert(content:find("function GameEvent.HandleScriptedAnimationsUpdate(", first, true))
        local globals = [[
local GameEvent = {}
local function IsMouseButton() return true end
local function GetConvertedKeyOrButton(button) return button end
local function GetBindingKey() return nil end
local function IsGlobalMouseEventHandled() return false end
local function IsModifierKeyDown() return false end
local function GetCurrentKeyBoardFocus() return nil end
]]
        local handler = assert(loadstring(globals .. content:sub(first, after - 1)
            .. "\nreturn GameEvent.HandleGlobalMouseEvent", "@" .. eventPath))()
        mouseEvent = function(button, event) handler(nil, event, button) end
    end
    local function outsideInput(button, overMenu, event)
        inside = overMenu == true
        mouseEvent(button or "LeftButton", event or "GLOBAL_MOUSE_DOWN")
        inside = false
    end
    local function matchingButton(frame, matches)
        if not list:IsVisible() or list.dropdown ~= frame then return end
        local found
        for _, button in pairs(options) do
            if button:IsVisible() and button:IsEnabled() and matches(button.value) then
                assert(not found, "The native menu duplicated an enabled choice")
                found = button
            end
        end
        return found
    end
    return list, options, outsideInput, matchingButton
end
