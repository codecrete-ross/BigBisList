-- Bind the relevant XML scripts to simulated frames. The host chooses its
-- template through Pools.lua and the client Lua controls hover and refresh.
return function(root, pinnedSource)
    local client = (pinnedSource or os.getenv("BBL_FOREVER_UI_SOURCE") or "vendor/reference/forever-ui-source") .. "/Interface/AddOns/"
    local function read(path)
        local file = assert(io.open(path, "r"))
        local text = file:read("*a"):gsub("\r\n", "\n")
        file:close()
        return text
    end
    local function loadFunctions(path, target, names)
        local code, chunks = read(client .. path), {}
        for _, name in ipairs(names) do
            chunks[#chunks + 1] = assert(code:match("(function " .. (target or "") .. name .. "%b().-\nend)\n"), name)
        end
        assert(loadstring(table.concat(chunks, "\n"), "@" .. client .. path))()
    end
    dofile(client .. "Blizzard_ProjectConstants/Camelot/ProjectConstants.lua")
    ContainerFrameItemButtonMixin, EnchantingItemButtonAnimMixin = {}, {}
    local containers = "Blizzard_UIPanels_Game/Mainline/ContainerFrame"
    loadFunctions(containers .. ".lua", "ContainerFrameItemButtonMixin:", {
        "GetBagID", "OnAttributeChanged", "OnLoad", "OnEnter", "OnUpdate", "OnLeave", "OnHide",
    })
    loadFunctions(containers .. ".lua", nil, {"ContainerFrameItemButton_OnEnter", "ContainerFrameItemButton_CalculateItemTooltipAnchors"})
    loadFunctions("Blizzard_ItemButton/Mainline/ItemButtonTemplate.lua", "EnchantingItemButtonAnimMixin:", {"OnLoad"})
    loadFunctions("Blizzard_GameTooltip/Mainline/GameTooltip.lua", nil, {"GameTooltip_Hide"})

    local function noop() end
    local function disabled() return false end
    local function enabled() return true end
    -- Editor-independent client primitives used by the imported scripts.
    ResetCursor, ShowInspectCursor, SetCursorHoveredItem, ClearCursorHoveredItem = noop, noop, noop, noop
    SpellIsTargeting, IsModifiedClick, CanSellItems, GetCVarBool = disabled, disabled, disabled, disabled
    InputUtil, C_NewItems, EventRegistry = {IsGamepadUIEnabled = disabled}, {RemoveNewItem = noop}, {TriggerEvent = noop}
    GetCVarBitfield, GetScreenWidth = enabled, function() return 1920 end
    dofile(client .. "Blizzard_ObjectAPI/Mainline/ItemLocation.lua")
    C_Item = C_Item or {}
    C_Item.DoesItemExist = C_Item.DoesItemExist or enabled
    EnchantingItemButtonAnimMixin.OnHide = noop -- Cosmetic event registrations outside the replay.
    GameTooltip.SetAnchorType = noop
    BattlePetTooltip = BattlePetTooltip or CreateFrame("Frame")
    GameTooltip_HideBattlePetTooltip = function() BattlePetTooltip:Hide() end
    Enum.ItemQuality = Enum.ItemQuality or {Poor = 0}

    local function afterCall(hook, args, count, ...)
        hook(unpack(args, 1, count))
        return ...
    end
    hooksecurefunc = function(object, method, hook)
        if type(object) == "string" then object, method, hook = _G, object, method end
        local original = assert(object[method], method)
        object[method] = function(...) return afterCall(hook, {...}, select("#", ...), original(...)) end
    end

    local originalCreate = CreateFrame
    local nativeXML = read(client .. containers .. ".xml")
    local hostXML = root and read(root .. "/Baganator/ItemViewCommon/ItemButton.xml")
    local nativeTemplate = "ContainerFrameItemButtonTemplate"
    local liveTemplate = "BaganatorRetailLiveContainerItemButtonTemplate"
    local cachedTemplate = "BaganatorRetailCachedItemButtonTemplate"
    local definitions = {}
    local templates = root and {nativeTemplate, liveTemplate, cachedTemplate} or {nativeTemplate}
    for _, name in ipairs(templates) do
        local xml = name == nativeTemplate and nativeXML or hostXML
        local attributes, body = xml:match('<ItemButton name="' .. name .. '"([^>]*)>(.-)</ItemButton>')
        assert(attributes and body, "Missing ItemButton XML for " .. name)
        local scripts = assert(body:match("<Scripts>(.-)</Scripts>"))
        local definition = {parent = attributes:match('inherits="([^"]+)"'), mixin = attributes:match('mixin="([^"]+)"')}
        for event, props in scripts:gmatch("<(On%w+)%s+([^<>]-)/>") do
            local method, fn = props:match('method="([^"]+)"'), props:match('function="([^"]+)"')
            definition[event] = fn and assert(_G[fn], fn) or function(self, ...) return self[method](self, ...) end
        end
        local load = scripts:match('<OnLoad inherit="prepend">(.-)</OnLoad>')
        if load then definition.prependLoad = assert(loadstring("return function(self) " .. load .. " end", "@" .. name .. ".xml"))() end
        definitions[name] = definition
    end
    assert(definitions[nativeTemplate].OnEnter == ContainerFrameItemButton_OnEnter)
    if root then
        assert(definitions[liveTemplate].parent == nativeTemplate and definitions[liveTemplate].prependLoad)
        assert(definitions[cachedTemplate].mixin == "BaganatorRetailCachedItemButtonMixin")
    end

    local function bind(frame, name)
        local definition = definitions[name]
        if definitions[definition.parent] then bind(frame, definition.parent) end
        if definition.mixin then Mixin(frame, assert(_G[definition.mixin])) end
        for event, script in pairs(definition) do
            if event:match("^On") then frame:SetScript(event, script) end
        end
        if definition.prependLoad then
            local parentLoad = assert(frame:GetScript("OnLoad"))
            frame:SetScript("OnLoad", function(self) definition.prependLoad(self); parentLoad(self) end)
        end
    end

    local fixture = {live = liveTemplate, cached = cachedTemplate, native = nativeTemplate}
    function fixture:Enter(frame, expected)
        assert(frame.replayTemplate == expected, "Wrong bag button family: " .. tostring(frame.replayTemplate))
        if self.mouse and self.mouse ~= frame then self:Leave() end
        self.mouse = frame
        assert(frame:GetScript("OnEnter"))(frame)
    end
    function fixture:Leave()
        local frame = self.mouse
        self.mouse = nil
        if frame then assert(frame:GetScript("OnLeave"))(frame) end
    end
    CreateFrame = function(kind, name, parent, template, ...)
        assert(not (template and template:match("^BaganatorClassic")), "Wrong bag button family selected by the Forever pool: " .. tostring(template))
        local frame = originalCreate(kind, name, parent, template, ...)
        if not definitions[template] then return frame end
        assert(kind == "ItemButton", "Unexpected frame type in the Forever pool")
        frame:Hide()
        frame.replayTemplate = template
        frame.GetID, frame.SetID = function(self) return self.id end, function(self, id) self.id = id end
        frame.IsMouseOver = function(self) return fixture.mouse == self end
        local createTexture = frame.CreateTexture
        function frame:CreateTexture(...)
            local texture = createTexture(self, ...)
            texture.SetAtlas = noop
            return texture
        end
        for _, key in ipairs({"icon", "NewItemTexture", "BattlepayItemTexture", "Highlight", "ItemContextOverlay"}) do
            frame[key] = frame:CreateTexture()
        end
        frame.Cooldown = originalCreate("Frame", nil, frame)
        frame.flashAnim, frame.newitemglowAnim = {IsPlaying = disabled}, {IsPlaying = disabled}
        frame.IsReadable, frame.SetItemLocationCallback, frame.SetHasItem = disabled, noop, noop
        frame.SetItemButtonQuality, frame.UpdateJunkItem, frame.SetReadable = noop, noop, noop
        frame.SetMatchesSearch, frame.UpdateQuestItem, frame.UpdateItemContextMatching = noop, noop, noop
        frame.UpdateItemContextOverlay, frame.OnItemContextChanged = noop, noop
        frame:SetSize(37, 37)
        bind(frame, template)
        assert(frame:GetScript("OnLoad"))(frame)
        return frame
    end
    local function pool(create, reset, setup)
        local active, inactive = {}, {}
        return {
            Acquire = function()
                local object = table.remove(inactive)
                if not object then
                    object = create()
                    if reset then reset(nil, object) end
                    if setup then setup(object) end
                end
                active[object] = true
                return object
            end,
            Release = function(self, object)
                assert(active[object], "Released a frame outside its pool")
                active[object] = nil
                if reset then reset(self, object) end
                inactive[#inactive + 1] = object
            end,
            ReleaseAll = function(self)
                for object in pairs(active) do self:Release(object) end
            end,
        }
    end
    FramePool_HideAndClearAnchors = function(_, frame) frame:Hide(); frame:ClearAllPoints() end
    CreateObjectPool = function(create, reset) return pool(create, reset) end
    CreateFramePool = function(kind, parent, template, reset, _, setup)
        return pool(function() return CreateFrame(kind, nil, parent, template) end, reset or FramePool_HideAndClearAnchors, setup)
    end
    return fixture
end
