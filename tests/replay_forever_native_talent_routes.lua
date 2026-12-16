-- Drive the archived addon and Camelot PaperDoll through the same registered
-- talent events. The physical class and both talent profiles are fixed.
local root, start, build, paperSource = assert(arg[1]), assert(arg[2]), assert(arg[3]), assert(arg[4])
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN", 2 end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
local ui = H.loadForeverPackage(root)
local addon, scorer = BigBiSList, BigBiSList.ForeverScoring
local specs = {R = "Retribution", P = "Protection"}
local configs = {R = 11, P = 19}
local active = "R"
local function useTalents(which)
    H.usePaladinReferenceTalents(specs[which])
    C_ClassTalents.GetActiveConfigID = function() return configs[which] end
    active = which
end
useTalents(active)
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", true, false)
SlashCmdList.BIGBISLIST("")
H.settle()

if start == "spell-order" then
    for _, order in ipairs({"first", "last", "manual"}) do
        if order == "manual" then addon:MarkClassSpecSelectionManual() end
        useTalents(active == "R" and "P" or "R")
        if order ~= "last" then H.fireEvent("SPELLS_CHANGED") end
        H.fireEvent("ACTIVE_COMBAT_CONFIG_CHANGED", configs[active])
        H.fireEvent("PLAYER_TALENT_UPDATE")
        H.fireEvent("TRAIT_CONFIG_UPDATED", configs[active])
        if order == "last" then H.fireEvent("SPELLS_CHANGED") end
        H.settle()
        local selected = order == "manual" and "Retribution" or specs[active]
        assert(addon:GetTooltipPlayerContext().spec == specs[active], order)
        assert(addon:GetSelection().spec == selected, order)
        assert(ui.renderModel.contextKey:find(selected, 1, true), order)
        assert(#H.errors == 0, table.concat(H.errors, "\n"))
    end
    return
end

local native = {statUpdates = 0}
if paperSource ~= "-" then
    Enum = Enum or {}
    CreateFromMixins = function(...)
        local result = {}
        for index = 1, select("#", ...) do
            for key, value in pairs(select(index, ...)) do result[key] = value end
        end
        return result
    end
    APIDocumentation = {AddDocumentationTable = function(_, doc)
        for _, entry in ipairs(doc.Tables) do
            if entry.Name == "Profession" then
                Enum.Profession = {}
                for _, field in ipairs(entry.Fields) do Enum.Profession[field.Name] = field.EnumValue end
            end
        end
    end}
    assert(loadfile(assert(arg[5])))()
    ButtonStateBehaviorMixin, ColoredProgressBarMixin = {}, {}
    assert(loadfile(paperSource))()
    APIDocumentation = nil
    local xml = assert(io.open((paperSource:gsub("%.lua$", ".xml")), "r"))
    local wiring = xml:read("*a")
    xml:close()
    assert(wiring:find('<OnLoad function="PaperDollFrame_OnLoad"/>', 1, true)
        and wiring:find('<OnEvent function="PaperDollFrame_OnEvent"/>', 1, true), "The native Paper Doll bindings changed")
    PaperDollFrame = CreateFrame("Frame", nil, UIParent)
    PaperDollItemsFrame = {}
    PaperDollSidebarTab1, PaperDollSidebarTab3 = {Icon = PaperDollFrame:CreateTexture()}, {Icon = PaperDollFrame:CreateTexture()}
    PaperDollFrame.RegisterForInterfaceTransitions = function() end
    PaperDollFrame_UpdateStats = function() native.statUpdates = native.statUpdates + 1 end
    CharacterLevelText = PaperDollFrame:CreateFontString()
    CharacterLevelText.SetFormattedText = function(self, pattern, ...) self:SetText(pattern:format(...)) end
    RAID_CLASS_COLORS = {PALADIN = {colorStr = "fff48cba"}}
    PLAYER_LEVEL, PLAYER_LEVEL_NO_SPEC = "Level %d %s %s %s", "Level %d %s %s"
    UnitEffectiveLevel, UnitSex = UnitLevel, function() return 2 end
    C_SpecializationInfo = C_SpecializationInfo or {}
    C_SpecializationInfo.GetSpecialization = function() return active == "R" and 3 or 2 end
    C_SpecializationInfo.IsSpecSelectionEnabled = function(class) return class == 2 end
    C_SpecializationInfo.GetSpecializationInfo = function(index) return index, specs[active] end
    PaperDollFrame_OnLoad(PaperDollFrame)
    PaperDollFrame:SetScript("OnEvent", PaperDollFrame_OnEvent)
end
local nativeConfig = arg[7] and arg[7] ~= "-" and dofile("tests/forever_native_talent_config.lua")(arg[7])
local events = {
    talent = {name = "PLAYER_TALENT_UPDATE", changes = true}, sameTalent = {name = "PLAYER_TALENT_UPDATE"},
    points = {name = "CHARACTER_POINTS_CHANGED", changes = true}, samePoints = {name = "CHARACTER_POINTS_CHANGED"},
    config = {name = "ACTIVE_COMBAT_CONFIG_CHANGED", changes = true, config = true, native = "configUpdates"},
    sameConfig = {name = "ACTIVE_COMBAT_CONFIG_CHANGED", config = true, native = "configUpdates"},
    trait = {name = "TRAIT_CONFIG_UPDATED", changes = true, config = true, native = "sameConfigUpdates"},
    otherTrait = {name = "TRAIT_CONFIG_UPDATED", config = true},
}
local actions = {"list", "gear", "settings", "back", "talent", "points", "sameTalent", "samePoints"}
if nativeConfig then
    for _, action in ipairs({"config", "sameConfig", "trait", "otherTrait"}) do actions[#actions + 1] = action end
end
-- Settings remembers both the current role and the workspace it covered.
-- Its display can return immediately to a matching page or wait for a new one.
local states = {"RL", "RG", "RA0", "RA1", "RB0", "RB1", "PL", "PG", "PA0", "PA1", "PB0", "PB1"}
local function expected(source, action)
    local spec, page, obscured = source:sub(1, 1), source:sub(2, 2), source:sub(3)
    if events[action] and events[action].changes then
        local nextSpec = spec == "R" and "P" or "R"
        local nextObscured = obscured ~= "" and (obscured == "0" and "1" or "0") or ""
        return nextSpec .. page .. nextObscured
    end
    if events[action] then return source end
    if action == "back" then
        if page == "A" or page == "B" then return spec .. (page == "A" and "L" or "G") end
        return
    end
    if action == "settings" then
        if page == "A" or page == "B" then return source end
        return spec .. (page == "L" and "A" or "B") .. "0"
    end
    if page == "A" or page == "B" then return end
    return spec .. (action == "list" and "L" or "G")
end
local function logicalState()
    local selection = addon:GetSelection()
    local player = assert(addon:GetTooltipPlayerContext())
    local role = player.spec == "Protection" and "P" or "R"
    assert(player.spec == specs[role] and selection.spec == player.spec and selection.phase == "PR",
        "The remembered workspace did not follow the active talent profile")
    local isList = selection.tab == "By Slot"
    assert(isList or selection.tab == "Equipped")
    if ui.settingsSelection then
        local key = assert(ui.renderedContextKey, "Settings opened without a saved workspace")
        local obscured = key:find("\031" .. player.spec .. "\031", 1, true) and "0" or "1"
        return role .. (isList and "A" or "B") .. obscured
    end
    return role .. (isList and "L" or "G")
end

local function displayed()
    local listVisible = ui.contentScroll:IsVisible() and ui.contentListLayer:IsVisible() and ui.renderModel
    local gearVisible = ui.gearFrame and ui.gearFrame:IsVisible() and ui.gearFrame.renderedRows
    if ui.settingsPanel and ui.settingsPanel:IsVisible() then
        assert(not (listVisible or gearVisible), "The workspace appeared behind Settings")
        local context = logicalState()
        local remembered = context:sub(2, 2)
        assert(remembered == "A" or remembered == "B")
        local label = remembered == "A" and "BiS List" or "My Gear"
        assert(ui.settingsBackButton.label:GetText() == "Back to " .. label, "Settings displayed the wrong return label")
        return context
    end
    if not (listVisible or gearVisible) then return "-" end
    assert(not (listVisible and gearVisible), "Both workspaces became visible")
    local key = listVisible and ui.renderModel.contextKey or ui.renderedContextKey
    local view, spec = key:match("^([^%c]+)%cendgame%cPaladin%c([^%c]+)%cPR")
    if gearVisible and view ~= "myGear" then return "-" end -- Gear geometry before its first publication.
    local role = spec == "Protection" and "P" or "R"
    assert(spec == specs[role], "The visible workspace has an unrecognized profile")
    if listVisible then
        assert(view == "bisList" and ui.contentHeaderHost:IsVisible() and ui.stickyHeaderMode == "phase"
            and ui.renderModel.columnMode == "phase", "The visible BiS List lost its phase columns")
        local purpose = role == "R" and "damage" or "survival"
        assert(key:sub(-#purpose - 1) == "\031" .. purpose, "The phase columns came from a different purpose")
        return role .. "L"
    end
    return role .. "G"
end

local function play(action)
    local source = logicalState()
    assert(displayed() == source)
    local target = expected(source, action)
    local want = target or source
    local before = scorer.revision
    local signature = scorer.talentSignature
    local button = action == "list" and ui.tabButtons["By Slot"] or action == "gear" and ui.tabButtons.Equipped
        or action == "settings" and ui.settingsButton or action == "back" and ui.settingsBackButton
    local tick = H.tick
    local firstFrame, reached, lastSurface, lastModel = true
    local function sample(phase)
        local actual = displayed()
        assert(logicalState() == want, "A talent or Settings action changed the remembered destination")
        if actual == want then reached = true end
        local pending = actual == "-" and (action == "list" or action == "gear" or action == "back")
        local previous = actual == source and not reached
        assert(actual == want or not reached and (pending or previous),
            ("Wrong workspace visible during %s/%s %s: expected %s, saw %s"):format(source, action, phase, want, actual))
        local model = ui.renderModelSerial
        if phase ~= "intervening" or actual ~= lastSurface or model ~= lastModel then
            print(table.concat({"publication", source, action, phase, actual == want and want or pending and "-" or source, actual}, "\t"))
            lastSurface, lastModel = actual, model
        end
    end
    H.tick = function()
        local result = tick()
        sample(firstFrame and "first" or "intervening")
        firstFrame = false
        return result
    end
    local event, nativeCount
    if button then
        local clickable = button:IsVisible() and button:IsEnabled()
        assert(clickable == (target ~= nil), source .. "/" .. action .. " availability")
        if target then button:Click() end
    else
        useTalents(want:sub(1, 1))
        local expectedEvent = assert(events[action])
        event = expectedEvent.name
        nativeCount = native.statUpdates
        local nativeBefore = nativeConfig and (nativeConfig.configUpdates + nativeConfig.sameConfigUpdates)
        if expectedEvent.config then
            local other = active == "R" and "P" or "R"
            H.fireEvent(event, configs[action == "otherTrait" and other or active])
            local delta = expectedEvent.native and 1 or 0
            assert(nativeConfig.configUpdates + nativeConfig.sameConfigUpdates == nativeBefore + delta,
                "The pinned Camelot talent handler refreshed the wrong configuration")
        else
            H.fireEvent(event)
        end
        if paperSource ~= "-" and event == "PLAYER_TALENT_UPDATE" then
            assert(CharacterLevelText:GetText():find(specs[active], 1, true), "The pinned PaperDoll did not observe the new spec")
            assert(PaperDollFrame:GetScript("OnUpdate"), "The pinned PaperDoll did not queue its stat redraw")
        end
        if expectedEvent.changes then
            assert(scorer.revision == before + 1 and scorer.talentSignature ~= signature,
                "A changed native profile did not invalidate exactly once")
        else
            assert(scorer.revision == before and scorer.talentSignature == signature,
                "A duplicate native talent event invalidated current scoring")
        end
    end
    sample("immediate")
    H.settle()
    H.tick = tick
    if paperSource ~= "-" and event then
        local expectedUpdates = event == "PLAYER_TALENT_UPDATE" and 1 or 0
        assert(native.statUpdates == nativeCount + expectedUpdates, "Unexpected pinned PaperDoll redraw")
    end
    local actual = displayed()
    assert(actual == want and #H.errors == 0,
        source .. "/" .. action .. " reached " .. actual .. " instead of " .. want .. table.concat(H.errors, "\n"))
    sample("settled")
    return actual
end
local function visit(target)
    local current = logicalState()
    local queue, routes, index = {current}, {[current] = {}}, 1
    while queue[index] and not routes[target] do
        local source = queue[index]
        index = index + 1
        for _, action in ipairs(actions) do
            local nextState = expected(source, action)
            if nextState and not routes[nextState] then
                local path = {unpack(routes[source])}
                path[#path+1], routes[nextState] = action, path
                queue[#queue+1] = nextState
            end
        end
    end
    local steps = assert(routes[target], target)
    for _, name in ipairs(steps) do play(name) end
    return table.concat(steps, ",")
end
for _, action in ipairs(actions) do
    visit(start)
    local actual = play(action)
    print(table.concat({"model", "direct", start, action, expected(start, action) or "unavailable", actual}, "\t"))
end
if arg[6] == "direct" then return end
for _, target in ipairs(states) do
    visit(start)
    local path = visit(target)
    print(table.concat({"model", "pair", start, path, target, displayed()}, "\t"))
end
