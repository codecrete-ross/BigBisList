-- Execute the pinned binding, dispatcher, casting consumer and menu input
-- functions. The frame pool and C APIs are fixtures. Lua 5.1 has no WoW taint.
return function(H, pin)
    local function read(path)
        local file = assert(io.open(pin .. "/" .. path, "rb"))
        local text = file:read("*a")
        file:close()
        return text:gsub("\r\n", "\n")
    end
    local function member(path)
        return read("Interface/AddOns/" .. path)
    end
    local function fragment(text, first, boundary)
        local start = assert(text:find(first, 1, true), first)
        local finish = assert(text:find(boundary, start + #first, true), boundary)
        return text:sub(start, finish - 1)
    end
    local function nativeFunction(text, first)
        return fragment(text, first, "\nend\n") .. "\nend\n"
    end

    local host = {build = assert(read("version.txt"):match("(%d+)%s*$")), attempts = 0, targetAttempts = 0}
    securecallfunction = function(callback, ...) return callback(...) end
    securecall = function(callback, ...)
        return (type(callback) == "function" and callback or _G[callback])(...)
    end
    SpellStopCasting = function()
        host.attempts = host.attempts + 1
        local casting = host.casting
        host.casting = false
        return casting
    end
    SpellStopTargeting = function()
        host.targetAttempts = host.targetAttempts + 1
        local targeting = host.targeting
        host.targeting = false
        return targeting
    end
    CanAutoSetGamePadCursorControl = function() return false end

    local manager, mouseZone, mouseFocus = {}, nil, nil
    local menus = {}
    manager.menus = {
        HasValues = function() return #menus > 0 end,
        Enumerate = function() return ipairs(menus) end,
        EnumerateReverse = function()
            local index = #menus + 1
            return function()
                index = index - 1
                if index > 0 then return index, menus[index] end
            end
        end,
    }
    function manager:RemoveMenu(menu)
        assert(menus[1] == menu)
        table.remove(menus, 1)
        if menu.closed then menu.closed(menu) end
        menu:Hide()
    end
    function manager:OpenMenuInternal(params)
        self:CloseMenus()
        local description = params.menuDescription
        local menu = CreateFrame("Frame", nil, UIParent)
        local element = CreateFrame("Frame", nil, menu)
        function menu:ToProxy() return self end
        function menu:IsMouseOver() return mouseZone == "inside" end
        function menu:ReinitializeAll()
            local width, height = assert(description.element.initializer)(element)
            assert(width and height and width > 0 and height > 0, "Menu initializer did not supply real bounds")
            self:SetSize(width, height)
            element:SetAllPoints(self)
        end
        function menu:SetClosedCallback(callback) self.closed = callback end
        function menu:Close() manager:CloseMenu(self) end
        params.menuPositionFunc(menu)
        menu:ReinitializeAll()
        menus[1] = menu
        return menu
    end

    local mouseDown
    EventRegistry = {
        RegisterCallback = function() end,
        RegisterFrameEventAndCallback = function(_, event, callback)
            assert(event == "GLOBAL_MOUSE_DOWN")
            mouseDown = callback
        end,
    }
    GetMouseFoci = function() return {mouseFocus} end
    Menu = {
        GetManager = function() return manager end,
        CreateRootMenuDescription = function(style)
            return {style = style, Insert = function(self, element) self.element = element; return element end}
        end,
    }
    MenuTemplates = {CreateFrame = function()
        return {AddInitializer = function(self, initializer) self.initializer = initializer end}
    end}
    CreateFromMixins = function(source)
        local mixin = {}
        for key, value in pairs(source) do mixin[key] = value end
        return mixin
    end
    CreateAndInitFromMixin = function(mixin, ...)
        local instance = CreateFromMixins(mixin)
        instance:Init(...)
        return instance
    end

    local menusSource = member("Blizzard_Menu/Menu.lua")
    local snippets = {"local MenuManagerMixin = ...; local MenuCloseReason = {CloseAll = 1, Unspecified = 2}"}
    snippets[#snippets + 1] = fragment(menusSource, 'do\n\t-- Handles closing dropdowns', "\n--[[")
    for _, name in ipairs({"HandleESC", "HandleGlobalMouseEvent", "ContainsCursor", "CloseMenu", "CloseMenus",
                          "IsAnyMenuOpen", "OpenMenu(ownerRegion"}) do
        local start = "function MenuManagerMixin:" .. name
        if name ~= "OpenMenu(ownerRegion" then start = start .. "(" end
        snippets[#snippets + 1] = nativeFunction(menusSource, start)
    end
    assert(loadstring(table.concat(snippets, "\n"), "@pinned Blizzard_Menu/Menu.lua"))(manager)
    local style = member("Blizzard_Menu/MenuTemplates.lua")
    assert(loadstring(fragment(style, "MenuStyleMixin = {};", "-- Test purposes only."), "@pinned MenuTemplates.lua"))()
    local anchor = member("Blizzard_SharedXMLBase/AnchorUtil.lua")
    assert(loadstring(fragment(anchor, "AnchorMixin = {};", "GridLayoutMixin = {};"), "@pinned AnchorUtil.lua"))()
    assert(loadstring(member("Blizzard_Menu/MenuUtil.lua"), "@pinned MenuUtil.lua"))()

    assert(loadfile(pin .. "/Interface/AddOns/Blizzard_GameMenuEsc/Blizzard_GameMenuEsc.lua"))()
    assert(loadfile(pin .. "/Interface/AddOns/Blizzard_Game/Shared/Game.lua"))()
    local panels = member("Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua")
    assert(loadstring(nativeFunction(panels, "function CloseSpecialWindows("), "@pinned panel manager"))()
    RegisterGameMenuEscHandler(GameMenuEscPriority.AddOnPost, function() return securecall("CloseSpecialWindows") end)

    local gameMenu = member("Blizzard_GameMenu/Shared/GameMenuFrame.lua")
    GameMenuFrame = CreateFrame("Frame", "GameMenuFrame", UIParent)
    GameMenuFrame:Hide()
    PlaySound = function() end
    SOUNDKIT = {IG_MAINMENU_OPEN = 1, IG_MAINMENU_QUIT = 2}
    ShowUIPanel = function(frame) frame:Show() end
    HideUIPanel = function(frame) frame:Hide() end
    assert(loadstring(fragment(gameMenu, "function GameMenuFrame_IsShown()", "local GameMenuFrameEvents"),
        "@pinned GameMenuFrame.lua"))()

    local binding = member("Blizzard_FrameXML/Bindings_Camelot.xml")
    local code = assert(binding:match('<Binding%s+name="TOGGLEGAMEMENU"[^>]*>(.-)</Binding>'))
    host.press = assert(loadstring(code, "@pinned TOGGLEGAMEMENU"))

    local function dispatcherEntries()
        for index = 1, 12 do
            local name, value = debug.getupvalue(RegisterGameMenuEscHandler, index)
            if name == "handlers" then return value end
        end
        error("The pinned Escape dispatcher no longer exposes the audited handler array")
    end
    function host.snapshot()
        local priorities, castingIndex = {}, nil
        for index, entry in ipairs(dispatcherEntries()) do
            priorities[index] = entry.priority
            if entry.priority == GameMenuEscPriority.Casting then castingIndex = index end
        end
        return table.concat(priorities, ","), assert(castingIndex)
    end
    function host.mouse(zone, ui, button)
        mouseZone = zone
        mouseFocus = zone == "opener" and ui.slotPickerButton or
            (zone == "inside" and ui.slotPickerOverlay and ui.slotPickerOverlay.popup or nil)
        mouseDown(1, button or "LeftButton")
        H.fireEvent("GLOBAL_MOUSE_DOWN", button or "LeftButton")
    end
    return host
end
