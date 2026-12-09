-- Exercise the installed category assignment and widget arbitration. The WoW
-- frame/XML primitives are supplied by the harness; the host Lua is original.
return function(H, highlights, ui, root, variant)
    local exactButtons = type(variant) == "table" and variant.exactButtons
    GetTimePreciseSec = function() return H.now end
    local function file(path) return assert(io.open(root .. "/" .. path, "r")) end
    local function source(path, name, private)
        return assert(loadfile(root .. "/" .. path))(name, private)
    end
    local function noop() end
    LibStub = noop
    InCombatLockdown = function() return false end
    function Mixin(target, ...)
        for i = 1, select("#", ...) do
            for k, v in pairs(select(i, ...)) do target[k] = v end
        end
        return target
    end
    function CopyTable(t)
        local copy = {}
        for k, v in pairs(t) do copy[k] = type(v) == "table" and CopyTable(v) or v end
        return copy
    end
    function CreateFromMixins(...) return Mixin({}, ...) end
    function FindValueInTableIf(t, matches) for _, v in ipairs(t) do if matches(v) then return v end end end
    function tIndexOf(t, wanted) for i, v in ipairs(t) do if v == wanted then return i end end end
    local registry = {listeners = {}}
    function registry:RegisterCallback(event, callback, owner)
        self.listeners[event] = self.listeners[event] or {}
        table.insert(self.listeners[event], {callback, owner})
        if H.observeHostCallback then H.observeHostCallback(event, callback, false) end
    end
    function registry:UnregisterCallback(event, owner)
        local listeners = self.listeners[event] or {}
        for index = #listeners, 1, -1 do
            if listeners[index][2] == owner then table.remove(listeners, index) end
        end
    end
    function registry:TriggerEvent(event, ...)
        for _, pair in ipairs(self.listeners[event] or {}) do
            if H.observeHostCallback then H.observeHostCallback(event, pair[1], true) end
            pair[1](pair[2], ...)
        end
    end
    local function options() return setmetatable({}, {__index = function(_, key) return key end}) end
    local settings = {icon_top_left_corner_array = {}, icon_top_right_corner_array = {"first","big_bis_list","last"},
        icon_bottom_left_corner_array = {}, icon_bottom_right_corner_array = {}, icon_text_font_size = 14,
        CATEGORY_MODIFICATIONS = {}, CATEGORY_SECTIONS = {}, CATEGORY_HIDDEN = {}, CATEGORY_SECTION_TOGGLED = {},
        CATEGORY_HORIZONTAL_SPACING = 0, CURRENT_SKIN = "Test"}
    local host = {API = {}, CallbackRegistry = registry, Constants = {RefreshReason = options(), ContainerTypes = 0},
        Config = {Options = options(), Get = function(key) return settings[key] end}, ViewManagement = {},
        CategoryViews = {Utilities = {GetMinWidth = function() return 36 end}, Constants = {}},
        ItemViewCommon = {Utilities = {}, GetEquipmentSetInfo = noop}, Utilities = {}, Skins = {AddFrame = noop},
        Gamepad = {ResetAssociations = noop, LinkButtons = noop}, ReportEntry = noop, CheckTimeout = function() return false end}
    Baganator = {API = {Constants={}}, Constants = host.Constants, CallbackRegistry = registry}
    C_AddOns = {DoesAddOnExist = function() return false end}
    local buttons
    if exactButtons then
        buttons = dofile("tests/forever_bag_buttons.lua")(root)
        host.Locales, host.NewItems = options(), {IsNewItem = function() return false end, ClearNewItem = noop}
        local build, wrongFamily = GetBuildInfo, os.getenv("BBL_REPLAY_WRONG_FAMILY")
        if wrongFamily == "live" then
            GetBuildInfo = function() return "Classic", nil, nil, 11509 end
        end
        -- The locale/search constants are outside the storage fixture. The
        -- host evaluates its build predicates in the original module.
        source("Baganator/Core/Constants.lua", "Baganator", host)
        GetBuildInfo = build
        source("Baganator/ItemViewCommon/Pools.lua", "Baganator", host)
        if wrongFamily == "cached" then
            local selectCached = host.ItemViewCommon.GetCachedItemButtonPool
            function host.ItemViewCommon.GetCachedItemButtonPool(parent)
                host.Constants.IsForever = false
                local pool = selectCached(parent)
                host.Constants.IsForever = true
                return pool
            end
        end
    end
    Syndicator = {API = {GetCurrentCharacter = function() return "fixture" end}, Search = {},
        Constants = {MaxBagSize = 0}, CallbackRegistry = registry}
    source("Syndicator/Search/BaseInfo.lua", "Syndicator", Syndicator)
    for _, path in ipairs({"API/Main.lua", "ItemViewCommon/ItemButton.lua", "ItemViewCommon/Layouts.lua",
            "CategoryViews/BagLayout.lua", "CategoryViews/Packing.lua", "ItemViewCommon/BackpackView.lua"}) do
        source("Baganator/" .. path, "Baganator", host)
    end
    if H.observeHostCallback then
        local register = Baganator.API.RegisterCornerWidget
        local function witness(name, callback)
            H.observeHostCallback(name, callback, false, "corner")
            return function(...)
                H.observeHostCallback(name, callback, true, "corner")
                return callback(...)
            end
        end
        function Baganator.API.RegisterCornerWidget(label, id, update, init, ...)
            return register(label, id, witness("update/" .. id, update), witness("initialize/" .. id, init), ...)
        end
    end
    if variant == "bank" or type(variant) == "table" and variant.bankControl then
        local check = type(variant) == "table" and variant.bankControl
        local hostStart = type(variant) == "table" and variant.bankHostStart
        return dofile("tests/replay_forever_remote_bank.lua")(H, highlights, ui, host, registry, settings, root, check, hostStart)
    end
    local function pool(create) return {Acquire = create, ReleaseAll = noop, Release = function(_, v) v:Hide() end} end
    local function id(frame)
        frame.GetID = function(self) return self.id end
        frame.SetID = function(self, value) self.id = value end
        return frame
    end
    local contents = {{id=901002, link="item:901002"}, {id=901002, link="item:901002"}}
    C_Container = {GetContainerNumSlots = function(bag) return bag == 0 and #contents or 0 end,
        GetContainerItemID = function(bag, slot) return bag == 0 and contents[slot] and contents[slot].id or nil end,
        GetContainerItemLink = function(bag, slot) return bag == 0 and contents[slot] and contents[slot].link or nil end,
        GetContainerItemInfo = function(bag, slot) return {hyperlink = C_Container.GetContainerItemLink(bag, slot)} end,
        GetContainerItemQuestInfo = function() return {} end}
    C_Item.DoesItemExist = function(loc) return C_Container.GetContainerItemID(loc.bagID, loc.slotIndex) ~= nil end
    C_Item.GetItemGUID, C_Item.GetItemSpell, C_Item.IsLocked = noop, noop, noop
    SetItemButtonDesaturated, ClearItemButtonOverlay, SetItemButtonCount = noop, noop, noop
    if not exactButtons then
        host.ItemViewCommon.Utilities.GetCategoryDataKey = function(data) return data.key end
    end
    host.ItemButtonUtil.GetPaddingAndSize = function() return 0, 37 end
    local panel = CreateFrame("Frame", "Baganator_CategoryViewBackpackViewFrameTest", UIParent)
    panel:SetSize(360,280); panel:SetPoint("CENTER")
    panel.ScrollBox = CreateFrame("Frame",nil,panel); panel.ScrollBox:SetAllPoints()
    panel.Container = CreateFrame("Frame",nil,panel.ScrollBox); panel.Container:SetAllPoints()
    panel.Container.Layouts, panel.CachedLayouts, panel.LiveLayouts = {}, {}, {}
    panel.isGrouping, panel.isLive = true, true
    panel.Inset = CreateFrame("Frame", nil, panel)
    panel.RegisterForDrag, panel.SetUserPlaced = noop, noop
    ButtonFrameTemplate_HidePortrait, ButtonFrameTemplate_HideButtonBar = noop, noop
    host.Utilities.InitFrameWithMixin = function() return {AddButton = noop} end
    host.Utilities.AddBagSortManager, host.Utilities.AddBagTransferManager, host.Utilities.AddScrollBar = noop, noop, noop
    if not exactButtons then host.ItemViewCommon.GetLiveItemButtonPool = function() return pool(noop) end end
    host.ItemViewCommon.GetTabButtonPool, host.ItemViewCommon.GetAnchorSetter = noop, noop
    panel.SetLiveCharacter = BaganatorItemViewCommonBackpackViewMixin.SetLiveCharacter
    BaganatorItemViewCommonBackpackViewMixin.OnLoad(panel)
    if exactButtons then panel.refreshState = {} end -- The capture supplies the composed category.
    local originalCreate = CreateFrame
    local layouts = file("Baganator/ItemViewCommon/Layouts.xml")
    local xml = layouts:read("*a"); layouts:close()
    local manager = Mixin(CreateFrame("Frame",nil,panel),host.CategoryViews.BagLayoutMixin)
    local function label()
        local f = CreateFrame("Frame",nil,panel)
        f.Resize, f.SetText = noop, noop
        f.GetFontString = function() return {GetUnboundedStringWidth = function() return 70 end} end
        return f
    end
    manager.labelsPool, manager.dividerPool, manager.sectionButtonPool = pool(label),pool(label),pool(label)
    for _, name in ipairs({"SpecialisedSplitting","CategoryFilter","CategoryGrouping","CategorySort"}) do
        manager[name] = {Cancel = noop}
    end
    manager.RestoreGamepadFocus = noop
    local cache = {{key="hat", bagID=0, slotID=1, itemID=901002, itemLink="item:901002", itemCount=1},
        {key="hat", bagID=0, slotID=2, itemID=901002, itemLink="item:901002", itemCount=1}}
    manager.state = {composed={details={{type="category",source="gear",label="Gear",section={},results=cache}}},
        everything={},emptySlotsOrder={},emptySlotsByType={}}
    local buttonPool = pool(function()
        local b = id(CreateFrame("Button", nil, panel))
        b.GetBagID = function(self) return self:GetParent():GetID() end
        b.icon = b:CreateTexture()
        b.NewItemTexture, b.BattlepayItemTexture = b:CreateTexture(), b:CreateTexture()
        b.flashAnim, b.newitemglowAnim = {IsPlaying=noop}, {IsPlaying=noop}
        b.IsMouseOver = function() return false end
        host.NewItems = {IsNewItem = function() return false end}
        b.Cooldown = CreateFrame("Frame",nil,b)
        b.SetSize(b,37,37)
        b.SetHasItem,b.SetItemButtonQuality,b.UpdateJunkItem,b.SetReadable = noop,noop,noop,noop
        b.SetMatchesSearch,b.UpdateTooltip,b.BGRUpdateQuests,b.BGRUpdateCooldown = noop,noop,noop,noop
        b.UpdateItemContextMatching,b.ClearNewItem = noop,noop
        b.UpdateTextures = BaganatorRetailLiveContainerItemButtonMixin.UpdateTextures
        b.SetItemDetails = BaganatorRetailLiveContainerItemButtonMixin.SetItemDetails
        return b
    end)
    if not exactButtons then panel.liveItemButtonPool = buttonPool end
    CreateFrame = function(kind, name, parent, template)
        local frame = originalCreate(kind, name, parent, template)
        if template == "BaganatorLiveCategoryLayoutTemplate" or template == "BaganatorCachedCategoryLayoutTemplate" then
            local definition = assert(xml:match('<Frame name="'..template..'"[^>]+>'))
            local array = assert(definition:match('parentArray="([^"]+)"'))
            table.insert(parent[array],frame)
            Mixin(frame, _G[assert(definition:match('mixin="([^"]+)"'))])
            if exactButtons then
                frame:OnLoad()
                frame.indexFramesPool = pool(function() return id(originalCreate("Frame", nil, frame)) end)
                if template == "BaganatorCachedCategoryLayoutTemplate" then
                    local showGroup = frame.ShowGroup
                    function frame:ShowGroup(cacheList, ...)
                        showGroup(self, cacheList, ...)
                        for index, button in ipairs(self.buttons) do button.replayEntry = cacheList[index] end
                    end
                end
            else
                frame.refreshState,frame.buttons,frame.buttonsByKey,frame.indexFrames = {},{},{},{}
                frame.indexFramesPool = pool(function() return id(originalCreate("Frame",nil,frame)) end)
            end
            frame:SetSize(37,37)
        end
        return frame
    end
    local draws, high = 0, false
    local bagIDs = {0}
    function panel:UpdateForCharacter()
        draws = draws + 1
        manager:Layout({}, 8, {}, bagIDs, 0, 0, function() registry:TriggerEvent("ViewComplete") end)
        self.refreshState = {}
    end
    local function initCorner(b) return CreateFrame("Frame",nil,b) end
    Baganator.API.RegisterCornerWidget("Higher","first",function() return high end, initCorner, nil, true)
    Baganator.API.RegisterCornerWidget("Lower","last",function() return true end, initCorner, nil, true)
    host.Skins.allFrames = {{regionType = "ButtonFrame", region = panel}}
    host.Skins.skinListeners = {}
    local scene = {panel=panel, manager=manager, cache=cache, contents=contents, registry=registry, host=host,
        bagIDs=bagIDs, settings=settings, draws=function() return draws end, buttons=buttons}
    function scene:CornerCompetitor(enabled)
        if enabled ~= nil then high = enabled end
        return high
    end
    if variant and variant.before then variant.before(scene) end
    highlights:Initialize()
    host.ItemButtonUtil.UpdateSettings()
    assert(host.API.IconCornerPlugins.big_bis_list.isFast, "Big BiS List must participate when the host is over budget")
    if variant then return variant.run(scene) end
    panel:Hide(); H.settle(); panel:Show()
    local history = {}
    local ourPlugin = host.API.IconCornerPlugins.big_bis_list
    local update = ourPlugin.onUpdate
    local elapsed, charge = 0, false
    local timer = debugprofilestop
    debugprofilestop = function() return timer() + elapsed end
    local slotLink = C_Container.GetContainerItemLink
    C_Container.GetContainerItemLink = function(...)
        if charge then elapsed, charge = elapsed + 0.60, false end
        return slotLink(...)
    end
    ourPlugin.onUpdate = function(w, d)
        charge = true
        local result = update(w, d)
        charge = false
        history[#history+1] = H.now .. "=" .. tostring(result)
        return result
    end
    host.ItemButtonUtil.UpdateSettings()
    registry:TriggerEvent("RefreshStateChange", {ItemWidgets=true})
    local layout = assert(panel.activeLayouts[1])
    local button = assert(layout.buttons[1])
    assert(#panel.Container.Layouts == 2 and #layout.buttons == 1 and #manager.notShown == 1)
    assert(button.cornerPlugins.last:IsShown(), "the lower-priority provider must draw during the miss")
    assert(elapsed >= 0.60 and ui:GetPerformanceStats().frameTime >= 0.60)
    local initialDraws = draws
    H.settle()
    local widget = button.cornerPlugins.big_bis_list
    assert(draws <= initialDraws + 2 and widget:IsVisible() and not button.cornerPlugins.last:IsVisible(),
        "host never drew completed badge; draws="..draws.." callbacks="..table.concat(history,",").." visual="..tostring(widget.visualKey).." errors="..table.concat(H.errors,"/"))
    local observer = BigBiSList.BadgeDiagnostics
    local presented = assert(observer.rows[button], "the host exposed a button missing from diagnostics")
    assert(presented.data.shownMs and presented.panel.summary.shown == 1,
        "the grouped badge was not observed in its viewport: " .. tostring(presented.data.outcome))
    local readLeft = widget.GetLeft
    widget.GetLeft = function() error("restricted geometry") end
    observer:RequestProbe(button); observer:Schedule(); H.settle()
    assert(presented.data.outcome == "unobservable")
    widget.GetLeft = readLeft
    observer:RequestProbe(button); observer:Schedule(); H.settle()
    assert(presented.data.outcome == "shown")
    manager.state.composed.details[1].section = {"gear-section"}
    settings.CATEGORY_SECTION_TOGGLED["gear-section"] = true
    registry:TriggerEvent("RefreshStateChange", {ItemWidgets=true})
    H.settle()
    assert(layout.moveOffscreen and widget:IsVisible() and presented.data.outcome == "clipped",
        "collapsed category was counted onscreen: " .. tostring(presented.data.outcome))
    settings.CATEGORY_SECTION_TOGGLED["gear-section"] = nil
    registry:TriggerEvent("RefreshStateChange", {ItemWidgets=true})
    H.settle()
    assert(presented.data.outcome == "shown")
    high = true
    registry:TriggerEvent("RefreshStateChange", {ItemWidgets=true})
    assert(button.cornerPlugins.first:IsVisible() and not widget:IsVisible(), "higher-priority corner lost arbitration")
    H.settle()
    assert(presented.data.outcome == "otherCorner", tostring(presented.data.outcome))
    high = false
    cache[1], cache[2] = cache[2], cache[1]
    registry:TriggerEvent("RefreshStateChange", {Cosmetic=true})
    assert(button:GetID()==2 and button.BGR.itemLocation.slotIndex==2)
    H.settle()
    assert(not widget:IsVisible() and button.cornerPlugins.last:IsVisible(), "silently rebound duplicate kept former badge")
    local rebound = assert(observer.rows[button])
    assert(rebound ~= presented and rebound.data.outcome == "negative")
    panel:Hide()
    high = true
    cache[1], cache[2] = cache[2], cache[1]
    panel:Show()
    registry:TriggerEvent("RefreshStateChange", {ItemWidgets=true})
    H.settle()
    local blocked = assert(observer.rows[button])
    assert(blocked.data.earned and not blocked.data.shownMs and blocked.data.outcome == "otherCorner")
    panel:Hide()
    local character = {}
    observer:Save(character)
    local session = assert(character.badgeDiagnostics.sessions[1])
    assert(session.observedFrames > 0 and session.probes > 0)
    assert(session.totals.shown == 1 and session.totals.earnedUnshown == 1 and session.totals.rows >= 3)
end
