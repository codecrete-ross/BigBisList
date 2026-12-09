-- The package observes the actual Baganator 870 theme and frame-group
-- callbacks. The fixture supplies frame templates and two controlled skins.
local runtime, root, menuSource = assert(arg[1]), assert(arg[2]), assert(arg[3])
local build, start = assert(arg[4]), assert(arg[5])
local H = dofile("tests/lua_ui_harness.lua")
local function noop() end
local function source(member, host)
    local env = setmetatable({xpcall = function(fn, onError, ...)
        local arguments, count = {...}, select("#", ...)
        return xpcall(function() return fn(unpack(arguments, 1, count)) end, onError)
    end}, {__index = _G, __newindex = _G})
    local chunk = assert(loadfile(root .. "/Baganator/" .. member))
    return setfenv(chunk, env)("Baganator", host)
end
local combat = false
InCombatLockdown = function() return combat end
GetTimePreciseSec = function() return H.now end
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN", 2 end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
CallErrorHandler = function(message) H.errors[#H.errors + 1] = message end
strsplit = function(separator, value)
    assert(separator == ".")
    local parts = {}
    for token in value:gmatch("[^.]+") do parts[#parts + 1] = token end
    return unpack(parts)
end
CopyTable = function(value)
    local copy = {}
    for key, entry in pairs(value) do copy[key] = type(entry) == "table" and CopyTable(entry) or entry end
    return copy
end
tIndexOf = function(list, needle)
    for index, entry in ipairs(list) do if entry == needle then return index end end
end
local registry = {listeners = {}}
local diagnosticCalls = 0
local addonSource = "@" .. runtime .. "/AcquisitionHighlights.lua"
function registry:RegisterCallback(event, callback, owner)
    local list = self.listeners[event] or {}
    self.listeners[event] = list
    list[#list + 1] = {callback, owner}
    if H.observeHostCallback then H.observeHostCallback(event, callback, false) end
end
function registry:TriggerEvent(event, ...)
    for _, listener in ipairs(self.listeners[event] or {}) do
        if H.observeHostCallback then H.observeHostCallback(event, listener[1], true) end
        if event == "FrameGroupSwapped" and debug.getinfo(listener[1], "S").source == addonSource then
            diagnosticCalls = diagnosticCalls + 1
        end
        listener[1](listener[2], ...)
    end
end
local options = setmetatable({}, {__index=function(_, key) return key end})
local host = {Constants = {IsForever = true, IsRetail = true, ButtonFrameOffset = 0, RefreshReason = options,
    RefreshZone = options}, ViewManagement = {}, Skins = {}, API = {}, CallbackRegistry = registry,
    Utilities = {OnAddonLoaded = noop}, ItemViewCommon = {}, CustomiseDialog = {Components = {}}, Locales = options}
Baganator = {API = {Constants = {}}, Constants = host.Constants, CallbackRegistry = registry}
Syndicator = {API = {GetCurrentCharacter = function() return "fixture" end}, CallbackRegistry = {RegisterCallback = noop}}
C_AddOns = {DoesAddOnExist = function() return false end}
H.loadForeverPackage(runtime)
H.usePaladinReferenceTalents("Retribution")
local wrappers = {}
local create = CreateFrame
function CreateFrame(kind, name, parent, template)
    local frame = create(kind, name, parent, template)
    if name and name:match("^Baganator_") then
        frame:Hide()
        frame.HideInfoDialogs, frame.SetUserPlaced = noop, noop
        frame.isLive = true
        frame.ScrollBox = create("Frame", nil, frame)
        frame.ScrollBox:SetSize(200,200)
        frame.UpdateForCharacter = function(self, character)
            self.lastCharacter = character
        end
        if name:find("BackpackViewFrame", 1, true) then
            host.Skins.AddFrame("ButtonFrame", frame)
        end
    elseif kind == "DropdownButton" then
        function frame:SetupMenu(generator) self.menuGenerator = generator end
        function frame:GenerateMenu()
            local choices = {}
            self.menuGenerator(self, {Insert = function(_, element) choices[#choices+1] = element end})
            self.choices = choices
        end
    end
    return frame
end
MenuTemplates = {CreateRadio = function(text, selected, set, value)
    local item = {text = text, value = value, AddInitializer = noop}
    function item:IsSelected() return selected(value) end
    function item:Click() set(value) end
    return item
end, CreateDivider = noop, CreateSpacer = noop}
assert(loadfile(menuSource))()
FrameUtil = {
    RegisterFrameForEvents = function(frame, events) for _, event in ipairs(events) do frame:RegisterEvent(event) end end,
    UnregisterFrameForEvents = function(frame, events) for _, event in ipairs(events) do frame:UnregisterEvent(event) end end,
}
UISpecialFrames = {}
C_XMLUtil = {GetTemplateInfo = noop}
for index = 1, 6 do CreateFrame("Frame", "ContainerFrame" .. index, UIParent) end
ContainerFrameCombinedBags = CreateFrame("Frame", "ContainerFrameCombinedBags", UIParent)
BackpackTokenFrame = CreateFrame("Frame", "BackpackTokenFrame", UIParent)
MainMenuBarBackpackButton = CreateFrame("Button", nil, UIParent)
MainMenuBarBackpackButton.SlotHighlightTexture = MainMenuBarBackpackButton:CreateTexture()
for index = 0, 3 do
    local slot = CreateFrame("Button", "CharacterBag" .. index .. "Slot", UIParent)
    slot.SlotHighlightTexture = slot:CreateTexture()
end
host.ItemViewCommon.GetCurrencyPanel = function(name) return CreateFrame("Frame", name, UIParent) end
source("Core/Config.lua", host)
BAGANATOR_CONFIG = {Profiles = {DEFAULT = {current_skin = "A", bag_view_type = "category"}}, CharacterSpecific = {}}
BAGANATOR_CURRENT_PROFILE = "DEFAULT"
host.Config.InitializeData()
source("API/Main.lua", host)
source("ViewManagement/Initialize.lua", host)
host.ViewManagement.Initialize()
source("Skins/Initialize.lua", host)
source("CustomiseDialog/Components.lua", host)
GUILD_BANK, TRADE = "Guild Bank", "Trade"
source("CustomiseDialog/Main.lua", host)
for _, skin in ipairs({"A","B"}) do
    host.Skins.RegisterSkin(skin, skin, noop, noop, noop)
end
local dialog = CreateFrame("Frame", nil, UIParent)
dialog.Tabs, dialog.Views, dialog.lowestFrames = {}, {}, {}
host.CustomiseDialog.IsDialogOpen = function() return dialog:IsShown() end
host.CustomiseDialog.Components.GetTab = function(parent) return CreateFrame("Button", nil, parent) end
local function openTheme()
    BaganatorCustomiseDialogMixin.SetupTheme(dialog)
    local wrapper = dialog.Views[#dialog.Views]
    wrappers[#wrappers + 1] = wrapper
    wrapper:Show()
    dialog:Show()
    return assert(dialog.lowestFrames[#dialog.lowestFrames].DropDown)
end
local dropdown
registry:RegisterCallback("HideCustomise", function()
    for _, wrapper in ipairs(wrappers) do wrapper:Hide() end
    dialog:Hide()
end)
registry:RegisterCallback("ShowCustomise", function(_, tab)
    assert(tab == 3, "The Theme switch did not reopen customization")
    dropdown = openTheme()
end)
host.Skins.Initialize()
H.fireEvent("ADDON_LOADED", "BigBiSList")
local received = 0
registry:RegisterCallback("FrameGroupSwapped", function() received = received + 1 end)
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", true, false)
H.settle()
dropdown = openTheme()

local function stateNow()
    local skin = host.Config.Get(host.Config.Options.CURRENT_SKIN)
    local name = "Baganator_CategoryViewBackpackViewFrame"
    local active = assert(host.ViewManagement.GetBackpackFrame())
    local otherSkin = skin == "A" and "B" or "A"
    local inactive = _G[name .. otherSkin]
    assert(active:GetName() == name .. skin and not (inactive and inactive:IsVisible()),
        "The obsolete Baganator frame group remained visible")
    assert(dropdown:IsVisible() and dropdown:IsEnabled() ~= combat, "The Theme menu has the wrong combat availability")
    assert(dropdown.choices[1]:IsSelected() == (skin == "A") and dropdown.choices[2]:IsSelected() == (skin == "B"),
        "The Theme menu selection differs from the visible frame group")
    return skin .. (active:IsShown() and "1" or "0") .. (combat and "1" or "0")
end

local states = {"A00", "A01", "A10", "A11", "B00", "B01", "B10", "B11"}
local actions = {"skinA", "skinB", "bags", "combat", "peace"}
local function expected(state, action)
    local mode, bags, fighting = state:sub(1, 1), state:sub(2, 2), state:sub(3)
    if action == "combat" then return fighting == "0" and mode .. bags .. "1" or nil end
    if action == "peace" then return fighting == "1" and mode .. bags .. "0" or nil end
    if action == "bags" then return mode .. (bags == "1" and "0" or "1") .. fighting end
    if fighting == "0" then return action:sub(-1) .. bags .. fighting end
end
local function step(action)
    local from = stateNow()
    local target = expected(from, action)
    local want = target or from
    local swap = from:sub(1, 1) ~= want:sub(1, 1) and 1 or 0
    local oldSwaps, oldCalls = received, diagnosticCalls
    H.now = H.now + 1 / 60
    if action == "bags" then
        MainMenuBarBackpackButton:Click()
    elseif action == "combat" or action == "peace" then
        if target then
            combat = action == "combat"
            H.fireEvent(combat and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
        end
    else
        assert(dropdown:IsEnabled() == not not target)
        if target then dropdown.choices[action == "skinA" and 1 or 2]:Click() end
    end
    local function publication(phase)
        local actual = stateNow()
        assert(actual == want, from .. "/" .. action .. " selected the wrong frame group during " .. phase)
        assert(received == oldSwaps + swap, "The host generated the wrong number of frame swap events")
        assert(diagnosticCalls == oldCalls + swap, "The packaged observer lost a genuine Baganator frame swap")
        assert(#H.errors == 0, table.concat(H.errors, "/"))
        print(table.concat({"publication", from, action, phase, want, actual}, "\t"))
    end
    publication("first")
    local tick = H.tick
    function H.tick()
        local active = tick()
        publication("intervening")
        return active
    end
    H.settle()
    H.tick = tick
    publication("settled")
    return stateNow()
end
local function visit(target)
    local current, path = stateNow(), {}
    local function action(name)
        path[#path + 1] = name
        current = step(name)
    end
    if current:sub(1, 1) ~= target:sub(1, 1) then
        if current:sub(3) == "1" then action("peace") end
        action("skin" .. target:sub(1, 1))
    end
    if current:sub(2, 2) ~= target:sub(2, 2) then action("bags") end
    if current:sub(3) ~= target:sub(3) then action(target:sub(3) == "1" and "combat" or "peace") end
    assert(current == target)
    return table.concat(path, ",")
end
assert(stateNow() == "A00" and received == 1, "The pinned Baganator login did not create the default frame group")
assert(diagnosticCalls == 1, "The packaged observer lost a genuine Baganator frame swap")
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
