-- Exercise the pinned Camelot profession host, its output row and the packaged badge.
local runtime, client, build = assert(arg[1]), assert(arg[2]), assert(arg[3])
local H = dofile("tests/lua_ui_harness.lua")
local function read(path)
    local file = assert(io.open(client .. "/Interface/AddOns/" .. path, "rb"))
    local contents = file:read("*a"):gsub("\r\n", "\n")
    file:close()
    return contents
end

local function loadFunction(contents, declaration)
    local first = assert(contents:find(declaration, 1, true), declaration)
    local last = assert(contents:find("\nend\n", first, true), declaration)
    assert(loadstring(contents:sub(first, last + 3), declaration))()
end

local function noop() end
local function empty() return {} end

local events, methods = {}, {}
APIDocumentation = {AddDocumentationTable = function(_, documentation)
    for _, event in ipairs(documentation.Events or {}) do events[event.LiteralName] = event end
    for _, method in ipairs(documentation.Functions or {}) do methods[method.Name] = method end
end}
assert(loadstring(read("Blizzard_APIDocumentationGenerated/TradeSkillUIDocumentation.lua")))()
for _, event in ipairs({"TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE"}) do
    assert(events[event].SynchronousEvent and not events[event].Payload)
end
local outputMethod = methods.GetRecipeOutputItemData
assert(outputMethod.Arguments[1].Name == "recipeSpellID" and outputMethod.Arguments[2].InnerType == "CraftingReagentInfo"
    and outputMethod.Returns[1].Type == "CraftingRecipeOutputInfo" and not outputMethod.Returns[1].Nilable)

local routing = read("Blizzard_Game/Mainline/EventRouting.lua")
local showRoute = assert(routing:match('(%["TRADE_SKILL_SHOW"%]%s*=%s*function[^\n]+)'))
local gameRoutes = assert(loadstring("return {" .. showRoute .. "}"))()
GameEvent = {}
loadFunction(read("Blizzard_Game/Mainline/EventImplementation.lua"), "function GameEvent.HandleTradeSkillShow(")
local gameFrame = CreateFrame("Frame", nil, UIParent)
gameFrame:SetScript("OnEvent", function(_, event, ...) gameRoutes[event](...) end)
gameFrame:RegisterEvent("TRADE_SKILL_SHOW")
LoadAddOnWithErrorHandling = function(name) return name == "Blizzard_Professions" end
ShowUIPanel = function(frame) frame:Show() end
HideUIPanel = function(frame) frame:Hide() end
assert(loadstring(read("Blizzard_Professions/Blizzard_Professions_Bootstrap.lua")))("Blizzard_Professions")

ProfessionsMixin, ProfessionsLargeRightTabMixin, ProfessionsBookRightTabMixin, ProfessionsFrameRightTabMixin = {}, {}, {}, {}
local host = read("Blizzard_Professions/Blizzard_ProfessionsFrame.lua")
for _, method in ipairs({"OnEvent", "CheckConfirmClose", "OnHide"}) do
    loadFunction(host, "function ProfessionsMixin:" .. method .. "(")
end
assert(host:find('self.CloseButton:SetScript("OnClick", GenerateClosure(self.CheckConfirmClose, self));', 1, true))
for _, event in ipairs({"TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE"}) do assert(host:find('"' .. event .. '"', 1, true)) end
local camelot = read("Blizzard_Professions/Camelot/Blizzard_ProfessionsFrame.lua")
loadFunction(camelot, "function ProfessionsMixin:OnTradeSkillClosed(")
loadFunction(camelot, "function ProfessionsMixin:SelectBookPage(")
local tabs = read("Blizzard_ProfessionsTemplates/Blizzard_ProfessionsTemplates.lua")
loadFunction(tabs, "function ProfessionsBookRightTabMixin:OnClick(")
loadFunction(tabs, "function ProfessionsFrameRightTabMixin:OnClick(")
loadFunction(tabs, "function ProfessionsLargeRightTabMixin:CastProfessionSpell(")
local xml = read("Blizzard_Professions/Camelot/Blizzard_ProfessionsFrame.xml")
assert(xml:find('parentKey="CraftingPage"', 1, true) and xml:find('parentKey="ProfessionsOverviewTab"', 1, true)
    and xml:find('mixin="ProfessionsBookRightTabMixin"', 1, true) and xml:find('parentKey="Professions1Tab"', 1, true))
assert(read("Blizzard_Professions/Blizzard_ProfessionsCrafting.xml"):find('parentKey="SchematicForm"', 1, true))
local formPath = "Blizzard_ProfessionsTemplates/Blizzard_ProfessionsRecipeSchematicForm"
local formTemplate = read(formPath .. ".xml")
assert(formTemplate:find('parentKey="OutputIcon"', 1, true))
ProfessionsRecipeSchematicFormMixin = {}
local formSource = read(formPath .. ".lua")
loadFunction(formSource, "function ProfessionsRecipeSchematicFormMixin:UpdateOutputItem(")
Professions = {}
local art = read("Blizzard_ProfessionsTemplates/Blizzard_Professions.lua")
loadFunction(art, "function Professions.SetupOutputIcon(")
loadFunction(art, "function Professions.SetupOutputIconCommon(")

local recipe, item, title, icon = 16729, 12640, "Lionheart Helm", 133127
local itemLink = "item:" .. item
local hasOutput, skillOpen, nativeClose, casts = true, false, 0, 0
ProfessionsFrame = CreateFrame("Frame", "ProfessionsFrame", UIParent)
local frame = ProfessionsFrame
local page = CreateFrame("Frame", nil, frame)
local book = CreateFrame("Frame", nil, frame)
local form = CreateFrame("Frame", nil, page)
local output = CreateFrame("Button", nil, form)
local bookTab = CreateFrame("Button", nil, frame)
local skillTab = CreateFrame("Button", nil, frame)
local close = CreateFrame("Button", nil, frame)
frame.CraftingPage, frame.BookPage, page.SchematicForm = page, book, form
frame.ProfessionsOverviewTab, frame.Professions1Tab, frame.CloseButton = bookTab, skillTab, close
frame.RefreshRightTabs, frame.SetPortraitToAsset, frame.SetTitleFormatted, frame.RightTabSelected = noop, noop, noop, noop
frame.OnTradeSkillClosed, frame.SelectBookPage = ProfessionsMixin.OnTradeSkillClosed, ProfessionsMixin.SelectBookPage
frame:SetScript("OnEvent", ProfessionsMixin.OnEvent)
for _, event in ipairs({"TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE"}) do frame:RegisterEvent(event) end
bookTab:SetScript("OnClick", ProfessionsBookRightTabMixin.OnClick)
skillTab:SetScript("OnClick", ProfessionsFrameRightTabMixin.OnClick)
skillTab.CastProfessionSpell = ProfessionsLargeRightTabMixin.CastProfessionSpell
skillTab.spellOffsetIndex, skillTab.skillLine = 1, 164
close:SetScript("OnClick", function() return ProfessionsMixin.CheckConfirmClose(frame) end)
form.OutputIcon, form.OutputText = output, form:CreateFontString()
output.Icon, output.Count, output.CountShadow = output:CreateTexture(), output:CreateFontString(), output:CreateTexture()
form.UpdateOutputItem = ProfessionsRecipeSchematicFormMixin.UpdateOutputItem
form.GetOutputItemMaxWidth = function() return 230 end
form.ShouldAllowMultiline = function() return false end
form.recipeSchematic = {name = title, quantityMin = 1, quantityMax = 1}
form.transaction = {GetRecipeID = function() return recipe end, CreateCraftingReagentInfoTbl = empty,
    GetAllocationItemGUID = noop, GetRecipeSchematic = function() return form.recipeSchematic end,
    IsRecipeType = function() return false end}
page.Reset = noop
Professions.IsSelectedProfession = function(skillLine) return skillLine == skillTab.skillLine and skillOpen end
C_TradeSkillUI = {
    GetRecipeInfo = function(id) assert(id == recipe); return {learned = true} end,
    IsTradeSkillLinked = function() return false end,
    GetRecipeOutputItemData = function(id, reagents, guid)
        assert(id == recipe and type(reagents) == "table" and not guid)
        return {hyperlink = hasOutput and itemLink or nil, icon = icon}
    end,
    CloseTradeSkill = function()
        if not skillOpen then return end
        skillOpen = false
        nativeClose = nativeClose + 1
        H.fireEvent("TRADE_SKILL_CLOSE")
    end,
}
C_PlayerInteractionManager, C_Garrison = {ClearInteraction = noop}, {CloseGarrisonTradeskillNPC = noop}
C_CraftingOrders, C_WowSurvey = {CloseCrafterCraftingOrders = noop}, {TriggerSurveyServe = noop}
InputUtil = {IsGamepadUIEnabled = noop}
StaticPopup_Hide, PlaySound = noop, noop
SOUNDKIT = {}
EventRegistry = {TriggerEvent = noop}
Enum = {TradeskillRecipeType = {Salvage = 1, Gathering = 2}, SpellBookSpellBank = {Player = 0},
    PlayerInteractionType = {}, SurveyDeliveryMoment = {}}
C_SpellBook = {CastSpellBookItem = function(index, bank)
    assert(index == 2 and bank == Enum.SpellBookSpellBank.Player)
    skillOpen = true
    casts = casts + 1
    H.fireEvent("TRADE_SKILL_SHOW")
end}
form.GetRecipeInfo = function() return C_TradeSkillUI.GetRecipeInfo(recipe) end
Item = {CreateFromItemLink = function(_, link)
    assert(link == itemLink)
    return {IsItemDataCached = function() return true end, GetItemName = function() return title end,
        GetItemQualityColor = function() return {color = {}} end, GetItemQuality = function() return 4 end}
end}
WrapTextInColor = function(text) return text end
SetTextToFit = function(label, text) label:SetText(text) end
SetItemButtonQuality = function(button, quality, link) button.quality, button.link = quality, link end
function hooksecurefunc(object, method, hook)
    if type(object) == "string" then object, method, hook = _G, object, method end
    local original = assert(object[method], method)
    local function after(args, count, ...)
        hook(unpack(args, 1, count))
        return ...
    end
    object[method] = function(...) return after({...}, select("#", ...), original(...)) end
end
frame:Hide()
book:Hide()
frame:SetScript("OnHide", ProfessionsMixin.OnHide)

GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN", 2 end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
GetInventoryItemID, GetInventoryItemLink = noop, noop
C_Container = {GetContainerNumSlots = function() return 0 end, GetContainerItemID = noop, GetContainerItemLink = noop}
local function itemId(link) return tonumber(link) or tonumber(tostring(link):match("item:(%d+)")) end
C_Item = {
    GetItemInfoInstant = function(link) return itemId(link), "Armor", "Plate", "INVTYPE_HEAD", icon, 4, 4 end,
    GetItemInfo = function(link)
        local id = itemId(link)
        if id == item then return title, itemLink, 4, 60, 60, "Armor", "Plate", 1, "INVTYPE_HEAD", icon end
    end,
    IsItemDataCachedByID = function() return true end,
}
GetItemInfo, GetItemInfoInstant = C_Item.GetItemInfo, C_Item.GetItemInfoInstant

local origin = arg[4] ~= "tooltip" and arg[4]
if origin then
    assert(formTemplate:find('<OnShow method="OnShow"/>', 1, true)
        and formTemplate:find('<OnHide method="OnHide"/>', 1, true))
    loadFunction(formSource, "function ProfessionsRecipeSchematicFormMixin:OnShow(")
    loadFunction(formSource, "function ProfessionsRecipeSchematicFormMixin:OnHide(")
    ProfessionsRecipeFormEvents = assert(loadstring("return " ..
        assert(formSource:match("local ProfessionsRecipeFormEvents%s*=%s*(%b{})"))))()
    FrameUtil = FrameUtil or {}
    FrameUtil.RegisterFrameForEvents = function(widget, events)
        for _, event in ipairs(events) do widget:RegisterEvent(event) end
    end
    FrameUtil.UnregisterFrameForEvents = function(widget, events)
        for _, event in ipairs(events) do widget:UnregisterEvent(event) end
    end
    FrameUtil.RegisterUpdateFunction, FrameUtil.UnregisterUpdateFunction = noop, noop
    GenerateClosure = function(callback, widget) return function() callback(widget) end end
    ItemButtonUtil = {TriggerEvent = noop, Event = {ItemContextChanged = "ItemContextChanged"}}
    form.Init, form.UpdateDetailsStats, form.Update, form.QualityDialog = noop, noop, noop, {Close = noop}
    local function visibleOnParent(script)
        return function()
            if frame:IsVisible() and form:IsShown() then form:GetScript(script)(form) end
        end
    end
    -- The harness dispatches direct Show/Hide only. The native template
    -- receives both callbacks when its shown child's parent changes visibility.
    form:SetScript("OnShow", ProfessionsRecipeSchematicFormMixin.OnShow)
    form:SetScript("OnHide", ProfessionsRecipeSchematicFormMixin.OnHide)
    page:HookScript("OnShow", visibleOnParent("OnShow"))
    page:HookScript("OnHide", visibleOnParent("OnHide"))
    local showForm = visibleOnParent("OnShow")
    frame:HookScript("OnShow", function() if page:IsShown() then showForm() end end)
end

local function visibleBadge()
    local found
    for _, child in ipairs({output:GetChildren()}) do
        if child:IsVisible() and child.corner and child.corner.symbol then
            assert(not found, "The same crafting row drew duplicate badges")
            found = child.corner.symbol:GetTexture()
        end
    end
    return found
end

local hover
if arg[4] == "tooltip" then
    hover = dofile("tests/forever_native_crafted_tooltip.lua")(H, client, read, form, formSource, {
        recipe = recipe, item = item, title = title, link = itemLink,
        setAvailable = function(available) hasOutput = available end,
        visibleBadge = visibleBadge,
    })
end
H.loadForeverPackage(runtime)
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
BigBiSList:SetContentMode("endgame")
BigBiSList:SetSelection("Paladin", "Retribution", "PR", "By Slot")
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", true, false)
H.settle()

local function sample(action, stage, panel, badge)
    local visible = not frame:IsVisible() and "closed" or page:IsVisible() and "crafting" or book:IsVisible() and "book"
    assert(visible == panel, action .. " drew the wrong native profession panel")
    if panel == "crafting" then
        assert(output:IsVisible() and output.Icon:GetTexture() == icon and form.OutputText:GetText() == title
            and output.link == (hasOutput and itemLink or nil) and output.quality == (hasOutput and 4 or 0),
            action .. " lost the native output identity")
    else
        assert(not output:IsVisible(), action .. " exposed the hidden output")
    end
    local observed = visibleBadge()
    if badge then
        assert(observed == 135873, action .. " omitted the Lionheart Helm crafting badge")
    else
        assert(not observed, action .. " left a visible stale crafting badge")
    end
    print("profession-draw", action, stage, panel, visible, output.link or "-", observed or "-", nativeClose, casts)
end

local function first(action, panel, badge)
    H.now = H.now + 1/60
    H.tick()
    sample(action, "first", panel, badge)
end
local function settled(action, panel, badge)
    local tick = H.tick
    H.tick = function()
        local pending = tick()
        sample(action, "intervening", panel, badge)
        return pending
    end
    H.settle()
    H.tick = tick
    sample(action, "settled", panel, badge)
end

if hover or origin then
    form:UpdateOutputItem()
    skillOpen = true
    H.fireEvent("TRADE_SKILL_SHOW")
    H.settle()
    if hover then return hover() end
    return dofile("tests/forever_native_profession_settings.lua")(H, client, frame, bookTab, skillTab, item, visibleBadge, origin, arg[5])
end

sample("initial", "settled", "closed")
-- The selected recipe can produce its output before the enclosing panel appears.
-- The event itself is the first visible refresh consumer in this ordering.
form:UpdateOutputItem()
skillOpen = true
H.fireEvent("TRADE_SKILL_SHOW")
first("open", "crafting", true)
settled("open", "crafting", true)

hasOutput = false
form:UpdateOutputItem()
first("withheld", "crafting")
settled("withheld", "crafting")
first("still-withheld", "crafting")
hasOutput = true
form:UpdateOutputItem()
first("matched-output", "crafting", true)
settled("matched-output", "crafting", true)

bookTab:Click()
first("overview", "book")
settled("overview", "book")
C_TradeSkillUI.CloseTradeSkill()
first("close-behind-book", "book")
settled("close-behind-book", "book")
assert(nativeClose == 1 and not skillOpen, "Native close did not retire the open trade skill")

skillTab:Click()
first("profession-tab", "crafting", true)
settled("profession-tab", "crafting", true)
assert(casts == 1 and skillOpen, "The pinned profession tab did not cast its native skill")
close:Click()
first("close-button", "closed")
settled("close-button", "closed")
assert(nativeClose == 2 and not skillOpen, "The pinned Close button did not close its trade skill")
assert(#H.errors == 0, table.concat(H.errors, "\n"))
