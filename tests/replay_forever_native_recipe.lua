-- Drive a packaged recipe through By Slot search and pinned client events.
local root, pin, build = assert(arg[1]), assert(arg[2]), assert(arg[3])
local settings = arg[4] == "settings"
local compatibility = arg[4] == "closed-compatibility"
local rep = arg[4] == "reputation"
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN", 2 end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
GetProfessions = function() return 1 end
GetProfessionInfo = function(index)
    assert(index == 1)
    return "Enchanting", nil, 300
end

local item, spell, name = 249442, 1249006, "Libram of Invocation"
local client = pin .. "/Interface/AddOns/"
if not compatibility then
    local caller = assert(io.open(client .. "Blizzard_CooldownBroadcaster/Blizzard_CooldownBroadcaster.lua", "r"))
    assert(caller:read("*a"):find("C_SpellBook.IsSpellKnown(racialSpellID)", 1, true))
    caller:close()
end
local spellRead
local documentation = {APIDocumentation = {AddDocumentationTable = function(_, doc)
    for _, entry in ipairs(doc.Functions or {}) do
        if doc.Namespace == "C_SpellBook" and entry.Name == "IsSpellKnown" then spellRead = entry end
    end
end}}
setfenv(assert(loadfile(client .. "Blizzard_APIDocumentationGenerated/SpellBookDocumentation.lua")), documentation)()
assert(spellRead and spellRead.Arguments[1].Name == "spellID" and spellRead.Arguments[1].Type == "number"
    and not spellRead.Arguments[1].Nilable and spellRead.Arguments[2].Default == "Player"
    and spellRead.Returns[1].Type == "bool" and not spellRead.Returns[1].Nilable)

local known, reads = false, 0
C_SpellBook = {IsSpellKnown = function(id, bank)
    assert(type(id) == "number" and bank == nil, "The recipe check left the default player spell bank")
    if id ~= spell then return false end
    reads = reads + 1
    return known
end}
local legacy = setmetatable({GetCVarBool = function(key)
    assert(key == "loadDeprecationFallbacks")
    return false
end}, {__index = _G})
local fallback = loadfile(client .. "Blizzard_DeprecatedSpellBook/Deprecated_SpellBook.lua")
if fallback then setfenv(fallback, legacy)()
else assert(build == "71139", "The pinned spellbook fallback source is missing") end
assert(not legacy.IsPlayerSpell and not legacy.IsSpellKnown, "The pinned client should leave its fallback globals absent")
local factionFrame, nativeReputation, rank, reputationReads, nativeScroll
local faction = "Azeroth Commerce Authority"
if rep then
    local function read(file)
        local stream = assert(io.open(client .. file, "r"))
        local body = stream:read("*a"):gsub("\r\n", "\n")
        stream:close()
        return body
    end
    local paperDoll, repAPI, structure
    local declarations = {APIDocumentation = {AddDocumentationTable = function(_, doc)
        for _, event in ipairs(doc.Events or {}) do
            if event.LiteralName == "UPDATE_FACTION" then paperDoll = event end
        end
        for _, entry in ipairs(doc.Functions or {}) do
            if entry.Name == "GetFactionDataByIndex" then repAPI = entry end
        end
        for _, entry in ipairs(doc.Tables or {}) do
            if entry.Name == "FactionData" then structure = entry end
        end
    end}}
    for _, file in ipairs({"PaperDollInfoDocumentation.lua", "ReputationInfoDocumentation.lua"}) do
        setfenv(assert(loadfile(client .. "Blizzard_APIDocumentationGenerated/" .. file)), declarations)()
    end
    assert(paperDoll and paperDoll.SynchronousEvent and not paperDoll.Payload
        and repAPI and repAPI.Arguments[1].Type == "luaIndex" and repAPI.Returns[1].Nilable
        and repAPI.Returns[1].Type == "FactionData")
    local found
    for _, field in ipairs(assert(structure).Fields) do
        if field.Name == "reaction" and field.Type == "luaIndex" then found = true end
    end
    assert(found, "Missing the pinned faction reaction contract")
    local stem = "Blizzard_UIPanels_Game/Camelot/ReputationFrame"
    local xml, nativeSource = read(stem .. ".xml"), read(stem .. ".lua")
    assert(xml:find('mixin="ReputationFrameMixin"', 1, true) and xml:find('<OnEvent method="OnEvent"/>', 1, true))
    GetNumFactions, GetFactionInfo, GetFactionInfoByName = nil, nil, nil
    nativeReputation, rank, reputationReads = {}, 4, 0
    C_Reputation = {
        GetNumFactions = function() return 1 end,
        GetFactionDataByIndex = function(index)
            assert(index == 1)
            reputationReads = reputationReads + 1
            return rank and {name = faction, reaction = rank, factionID = 77} or nil
        end,
    }
    local mixin = {}
    local env = setmetatable({ReputationFrameMixin = mixin, FrameUtil = {}, tinsert = table.insert,
        CreateDataProvider = function(value) return value end, ScrollBoxConstants = {RetainScrollPosition = true},
        HelpTip = {IsShowing = function() return false end}}, {__index = _G})
    local chunks = {assert(nativeSource:match("(local ReputationFrameEvents = %b{})"))}
    local utilities = read("Blizzard_SharedXMLBase/FrameUtil.lua")
    for _, method in ipairs({"RegisterFrameForEvents", "UnregisterFrameForEvents"}) do
        chunks[#chunks + 1] = assert(utilities:match("(function FrameUtil%." .. method .. "%b().-\nend)\n"))
    end
    for _, method in ipairs({"OnShow", "OnHide", "OnEvent", "Update"}) do
        chunks[#chunks + 1] = assert(nativeSource:match("(function ReputationFrameMixin:" .. method .. "%b().-\nend)\n"))
    end
    setfenv(assert(loadstring(table.concat(chunks, "\n"), "Pinned Camelot Reputation panel")), env)()
    factionFrame = CreateFrame("Frame", nil, UIParent)
    factionFrame:Hide()
    for method, fn in pairs(mixin) do factionFrame[method] = fn end
    factionFrame.filterDropdown = {SetupMenu = function() end}
    factionFrame.ReputationDetailFrame = {Refresh = function() end}
    factionFrame.SelectFirstFactionIfNoneSelected = function() end
    factionFrame.ScrollBox = {SetDataProvider = function(_, rows)
        assert(#rows == 0 or #rows == 1 and rows[1].factionIndex == 1 and rows[1].name == faction)
        nativeReputation[#nativeReputation + 1] = rows[1] and rows[1].reaction or "unavailable"
    end}
    for _, script in ipairs({"OnShow", "OnHide", "OnEvent"}) do factionFrame:SetScript(script, factionFrame[script]) end

    local scrollStem = "Blizzard_SharedXML/SecureScrollTemplates"
    local scrollXML = read(scrollStem .. ".xml")
    assert(scrollXML:find('<ScrollFrame name="UIPanelScrollFrameTemplate" virtual="true" inherits="UIPanelScrollFrameCodeTemplate">', 1, true)
        and scrollXML:find('<OnMouseWheel function="ScrollFrameTemplate_OnMouseWheel"/>', 1, true)
        and scrollXML:find('<OnValueChanged function="UIPanelScrollBar_OnValueChanged"/>', 1, true))
    nativeScroll = setmetatable({GetCurrentEnvironment = function() return _G end}, {__index = _G})
    setfenv(assert(loadfile(client .. scrollStem .. ".lua")), nativeScroll)()

    local itemRef = setmetatable({LinkProcessorResponse = {Handled = 1},
        LinkUtil = {ProcessLink = function(link, text, context)
            assert(text == link and context.button == "LeftButton" and context.frame == nil)
        end},
        IsModifiedClick = function() return false end,
        ShowUIPanel = function(panel) panel:Show() end,
    }, {__index = _G})
    setfenv(assert(loadfile(client .. "Blizzard_UIPanels_Game/Mainline/ItemRef.lua")), itemRef)()
    SetItemRef = itemRef.SetItemRef
    ItemRefTooltip:Hide()
    ItemRefTooltip.ItemRefSetHyperlink = itemRef.ItemRefTooltipMixin.ItemRefSetHyperlink
    function ItemRefTooltip:SetPadding() end
    function ItemRefTooltip:GetLeftLine() end
end
local nativeBook
if not compatibility and not rep then nativeBook = dofile("tests/forever_native_spellbook.lua")(pin, build) end
local ui = H.loadForeverPackage(root)
local addon, scorer = BigBiSList, BigBiSList.ForeverScoring
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 1160, 740, false
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", true, false)
SlashCmdList.BIGBISLIST("")
H.settle()
local function search(text)
    local box = assert(ui.searchBox)
    assert(box:IsVisible())
    box:SetText(text)
    box:GetScript("OnTextChanged")(box, true)
    box:GetScript("OnEnterPressed")(box)
    H.settle()
end
local function row()
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        if frame:IsVisible() and frame.boundData and frame.boundData.item_id == item then return frame end
    end
end
local function compareButton()
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        if frame:IsVisible() and frame.compareSlot == "Libram" then return frame.compareButton end
    end
end
local function visibleFields()
    local fields, controls = {}, {}
    for _, pane in ipairs(ui.detailsWidgetPools.fields or {}) do
        if pane:IsVisible() then
            for _, field in ipairs(pane.fields or {}) do
                if field.label:IsVisible() and field.value:IsVisible() then
                    local label = field.label:GetText()
                    fields[label], controls[label] = field.value:GetText(), field
                end
            end
        end
    end
    return fields, controls
end
local function recipe()
    for _, entry in ipairs(ui.renderModel.entries) do
        if entry.kind == "section" then
            assert(entry.compareSlot == "Libram", "The exact Libram search added unrelated slot headings")
        end
    end
    assert(ui.contentScroll:IsVisible() and ui.contentListLayer:IsVisible() and ui.contentHeaderHost:IsVisible()
        and ui.stickyHeaderMode == "phase" and ui.renderModel.rowCount == 1 and row(),
        "The same search lost its Libram row while catalog work was pending")
    local compare = assert(compareButton(), "The matching Libram section lost its Compare control")
    assert(compare:IsVisible() and compare:IsEnabled())
    assert(ui.details:IsVisible() and ui.selectedItemId == item and ui.selectedItemMode == "phase",
        "The same search lost its selected Libram")
    local fields = visibleFields()
    assert(fields.Source == "Craft it yourself · Enchanting" and fields.Recipe == name and fields.Requires,
        "The selected Libram lost its authored acquisition details")
    local toolRequirement = "Requirements - Carry a Runed Silver Rod and the reagents listed by the current crafting spell."
        .. " Rod recipe comes from Enchanting trainers and is available by skill 130."
    assert(("\n" .. fields.Requires .. "\n"):find("\n" .. toolRequirement .. "\n", 1, true),
        "The Libram Details lost the independent Runed Silver Rod and reagents requirement")
    assert(fields.Requires:find("Available now - Enchanting 210", 1, true),
        "The Libram Details lost the independent Enchanting 210 requirement")
    if fields.Requires:find("Recipe required - Known recipe: " .. name, 1, true) then
        assert(fields.Access == "Recipe")
        return "unlearned"
    end
    assert(fields.Requires:find("Available now - Known recipe: " .. name, 1, true) and fields.Access == "Requirements",
        "The learned recipe was conflated with the remaining crafting requirements")
    return "learned"
end

search(name)
local button = assert(row(), "By Slot did not find the stock Libram")
button:GetScript("OnMouseUp")(button, "LeftButton")
H.settle()
assert(recipe() == "unlearned")
if rep then
    local recipeId, vendorId, vendorName = 249494, 256732, "Alynsia"
    local requirementText = "Friendly with Azeroth Commerce Authority"
    local vendorText, priceText = "Alynsia (Redridge Mountains)", "120 Merchant's Favor"
    local function sourceControls()
        for _, pane in ipairs(ui.detailsWidgetPools["source-items"] or {}) do
            for _, card in ipairs(pane.cards) do
                if card:IsVisible() and card.role:GetText() == "Recipe" and card.identity.itemId == recipeId then
                    for _, origin in ipairs(card.originRows) do
                        if origin:IsVisible() and origin.name:GetText() == vendorName then return card, origin end
                    end
                end
            end
        end
        error("The selected Libram lost the Alynsia recipe source card", 0)
    end

    local scroll = ui.detailsScroll
    local slider = CreateFrame("Slider", nil, scroll)
    slider.scrollStep = 72
    slider:SetScript("OnValueChanged", nativeScroll.UIPanelScrollBar_OnValueChanged)
    scroll.ScrollBar = slider
    scroll:SetScript("OnMouseWheel", nativeScroll.ScrollFrameTemplate_OnMouseWheel)
    scroll:GetScript("OnMouseWheel")(scroll, -1)
    assert(scroll:GetVerticalScroll() == 72, "The native Details wheel did not expose the recipe vendor")
    local function inViewport(widget)
        return widget:IsVisible() and widget:GetTop() <= scroll:GetTop() and widget:GetBottom() >= scroll:GetBottom()
    end

    local card, origin = sourceControls()
    local route = origin.origin.source
    assert(route.item_id == recipeId and route.vendor_id == vendorId and route.side == "Alliance"
        and origin.origin.zone == "Redridge Mountains")
    local requirement
    for _, candidate in ipairs(origin.origin.requirements) do
        if candidate.type == "reputation" and candidate.reputation == faction then requirement = candidate; break end
    end
    assert(requirement and requirement.standing == "Friendly" and requirement.standing_rank == 5,
        "The displayed recipe card lost its packaged Alliance vendor requirement")

    local function advice() return ui:EvaluateRequirement(requirement, ui.currentAccess) end
    local phase, publications = "neutral", 0
    local function sample()
        assert(recipe() == "unlearned", "The vendor standing changed the separate learned recipe or crafting requirements")
        local fields, controls = visibleFields()
        if fields["Recipe reputation"] ~= requirementText then
            print("vendor-evaluator", phase, advice())
            error("The Libram Details lost Alynsia's Friendly requirement during " .. phase, 0)
        end
        local visibleCard, visibleOrigin = sourceControls()
        assert(visibleCard.identity.itemId == recipeId and visibleOrigin.origin.source.vendor_id == vendorId
            and fields["How to get the recipe"] == vendorText and fields["Recipe cost"] == priceText,
            "The selected Libram changed vendor identity, location, or authored price")
        local field = controls["Recipe reputation"]
        assert(inViewport(field.value) and inViewport(visibleOrigin) and inViewport(visibleCard.identity),
            "The selected Libram moved the vendor requirement or controls out of the Details viewport")
        publications = publications + 1
        print("vendor-publication", phase, fields["Recipe reputation"], visibleCard.identity.itemId,
            visibleOrigin.name:GetText(), fields["Recipe cost"], fields.Access)
    end

    sample()
    assert(inViewport(card.identity) and inViewport(origin))
    origin:GetScript("OnEnter")(origin)
    local sourceTooltip = H.tooltipText(GameTooltip)
    assert(GameTooltip:IsVisible() and GameTooltip:IsOwned(origin)
        and sourceTooltip:find(vendorName, 1, true) and sourceTooltip:find("Redridge Mountains", 1, true),
        "Hovering the in-view recipe source did not show Alynsia and her location")
    origin:GetScript("OnLeave")(origin)
    card.identity:Click()
    assert(ItemRefTooltip:IsVisible() and ItemRefTooltip.hyperlink:match("item:(%d+)") == tostring(recipeId),
        "The recipe card did not open the native item reference for the formula")
    ItemRefTooltip:Hide()
    print("vendor-controls", recipeId, vendorId, scroll:GetVerticalScroll())

    local tick = H.tick
    function H.tick()
        local active = tick()
        sample()
        return active
    end
    factionFrame:Show()
    assert(nativeReputation[1] == 4 and advice() == "needs_rep",
        "The addon missed the reputation standing shown by the pinned client")
    local function accessVersion() return ui.domainVersions.access or 0 end
    local revision, access = scorer.revision, accessVersion()
    phase = "duplicate"
    H.fireEvent("UPDATE_FACTION")
    H.settle()
    assert(#nativeReputation == 2 and advice() == "needs_rep" and accessVersion() == access,
        "An unchanged faction event refreshed the addon")

    phase, rank = "withheld", 5
    for _ = 1, 8 do H.now = H.now + 1 / 60; H.tick() end
    assert(advice() == "needs_rep" and accessVersion() == access, "The withheld reputation event changed advice")
    phase = "friendly"
    H.fireEvent("UPDATE_FACTION")
    H.settle()
    assert(nativeReputation[3] == 5 and advice() == "ready" and accessVersion() == access + 1,
        "The addon did not find the Friendly vendor after the matching event")
    assert(scorer.revision == revision and reputationReads > 0, "Reputation invalidated the scoring state")

    factionFrame:Hide()
    phase, rank = "hidden-neutral", 4
    H.fireEvent("UPDATE_FACTION")
    H.settle()
    assert(#nativeReputation == 3 and advice() == "needs_rep" and accessVersion() == access + 2
        and scorer.revision == revision, "The hidden native panel lost the matching addon event")
    factionFrame:Show()
    phase, rank = "unavailable", nil
    H.fireEvent("UPDATE_FACTION")
    H.settle()
    assert(nativeReputation[5] == "unavailable" and advice() == "unknown" and accessVersion() == access + 3,
        "A missing faction entry kept a definitive standing")

    H.tick = tick
    compareButton():Click()
    H.settle()
    assert(ui.slotComparison and ui.slotComparison.slot == "Libram" and ui.comparisonFrame:IsVisible(),
        "The recipe vendor replay opened the wrong Compare tab")
    ui.comparisonBackButton:Click()
    H.settle()
    assert(not ui.slotComparison and recipe() == "unlearned", "Compare return lost the selected Libram and recipe")
    phase = "compare-return"
    if scroll:GetVerticalScroll() == 0 then
        slider:SetValue(0)
        scroll:GetScript("OnMouseWheel")(scroll, -1)
    end
    sample()
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    print("native-reputation", build, nativeReputation[1], nativeReputation[3], nativeReputation[5],
        accessVersion() - access, reputationReads, publications)
    return
end
local revision, serial = scorer.revision, ui.renderModelSerial
if nativeBook then nativeBook.toggle(); assert(nativeBook.frame:IsVisible()) end
local draws = nativeBook and nativeBook.updates or 0
H.fireEvent("SPELLS_CHANGED")
H.settle()
assert(recipe() == "unlearned" and ui.renderModelSerial == serial and scorer.revision == revision
    and (not nativeBook or nativeBook.updates == draws + 1), "An unchanged notification must only redraw the open SpellBook")
if settings then
    ui.settingsButton:Click()
    H.settle()
    assert(ui.settingsPanel:IsVisible() and ui.settingsBackButton.label:GetText() == "Back to Details"
        and not ui.details:IsVisible(), "Settings did not remember the selected acquisition details")
elseif nativeBook then
    nativeBook.toggle()
    assert(not nativeBook.frame:IsVisible())
end

local beforeRead, beforeModel = reads, ui.renderModelSerial
known = true
for _ = 1, 8 do H.tick() end
assert(reads == beforeRead and ui.renderModelSerial == beforeModel and scorer.revision == revision,
    "A withheld spell notification changed the settled addon")
if settings then assert(ui.settingsPanel:IsVisible()) else assert(recipe() == "unlearned") end
draws = nativeBook and nativeBook.updates or 0
H.fireEvent("SPELLS_CHANGED")
assert(not nativeBook or nativeBook.updates == draws + (settings and 1 or 0),
    "The native spell event reached the wrong SpellBook visibility")
if settings then
    H.settle()
    assert(ui.settingsPanel:IsVisible() and not ui.details:IsVisible())
    ui.settingsBackButton:Click()
end
local learned, last, lastSerial, publications = false, nil, nil, 0
local firstDraw, firstLearned, eligibleDraws = nil, nil, 0
local function sample(phase)
    local pending = settings and not ui.contentScroll:IsVisible()
    assert(not pending or not learned and ui.selectedItemId == item and not ui.details:IsVisible(),
        "The Settings return lost its selected Libram before showing its workspace")
    local value = pending and "returning" or recipe()
    -- The visible pre-event inspector can still be on screen before the next frame.
    -- A visible Settings return or a synchronous learned draw is already eligible.
    if not pending and phase ~= "settled" and (phase ~= "immediate" or settings or value == "learned") then
        eligibleDraws = eligibleDraws + 1
        firstDraw = firstDraw or value
        if value == "learned" and not firstLearned then
            firstLearned = eligibleDraws
            print("recipe-first-learned", firstLearned)
        end
    end
    assert(not learned or value == "learned", "The Libram reverted after displaying the learned recipe")
    learned = learned or value == "learned"
    if last ~= value or lastSerial ~= ui.renderModelSerial or phase == "first" or phase == "settled" then
        print("recipe-publication", phase, value, ui.renderModelSerial, item, eligibleDraws)
        publications = publications + 1
        last, lastSerial = value, ui.renderModelSerial
    end
end
sample("immediate")
local tick = H.tick
local first = true
H.tick = function()
    local activity = tick()
    sample(first and "first" or "intervening")
    first = false
    return activity
end
H.settle()
H.tick = tick
sample("settled")
assert(learned and reads > beforeRead, "The learned recipe never updated from the pinned spell notification")
assert(firstDraw == "learned" and firstLearned == 1, "The first eligible visible Libram Details draw did not show the learned recipe")
assert(scorer.revision == revision, "A recipe-only notification invalidated talent scoring")
serial = ui.renderModelSerial
H.fireEvent("SPELLS_CHANGED")
H.settle()
assert(recipe() == "learned" and ui.renderModelSerial == serial and scorer.revision == revision,
    "A duplicate learned-recipe notification rebuilt the selected table")
compareButton():Click()
H.settle()
assert(ui.slotComparison and ui.slotComparison.slot == "Libram" and ui.comparisonFrame:IsVisible(),
    "The exact Libram result opened the wrong comparison")
ui.comparisonBackButton:Click()
H.settle()
assert(not ui.slotComparison and recipe() == "learned", "Returning from Libram Compare lost the learned recipe")
search("unmatchedexamplebb25")
assert(not row() and ui.selectedItemId == nil, "A settled different search retained obsolete item details")
assert(#H.errors == 0, table.concat(H.errors, "\n"))
print("native-recipe-pass", arg[4] or "list", build, reads, publications)
