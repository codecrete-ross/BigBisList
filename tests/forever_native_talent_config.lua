-- Bind the registered native configuration paths, without the talent tree artwork.
return function(pin)
    local source = pin .. "/Interface/AddOns/"
    local function read(path)
        local file = assert(io.open(source .. path, "r"))
        local text = file:read("*a"):gsub("\r\n", "\n")
        file:close()
        return text
    end
    local prefix = "Blizzard_PlayerSpells/"
    local base = read("Blizzard_SharedTalentUI/Blizzard_SharedTalentFrame.lua")
    local shared = read(prefix .. "ClassTalents/Blizzard_ClassTalentsFrame.lua")
    local camelot = read(prefix .. "Camelot/ClassTalents/Blizzard_ClassTalentsFrame.lua")
    local baseXML = read("Blizzard_SharedTalentUI/Blizzard_SharedTalentFrame.xml")
    local camelotXML = read(prefix .. "Camelot/ClassTalents/Blizzard_ClassTalentsFrame.xml")
    assert(baseXML:find('<OnEvent method="OnEvent"/>', 1, true))
    assert(camelotXML:find('mixin="ClassTalentsFrameMixin" inherits="TalentFrameBaseTemplate, TabSystemOwnerTemplate"', 1, true))
    local declared = {}
    local originalDocs = APIDocumentation
    APIDocumentation = {AddDocumentationTable = function(_, doc)
        for _, event in ipairs(doc.Events or {}) do declared[event.LiteralName] = event end
    end}
    for _, part in ipairs({"ClassTalents", "SharedTraits"}) do
        dofile(source .. "Blizzard_APIDocumentationGenerated/" .. part .. "Documentation.lua")
    end
    APIDocumentation = originalDocs
    for _, name in ipairs({"ACTIVE_COMBAT_CONFIG_CHANGED", "TRAIT_CONFIG_UPDATED"}) do
        local event = assert(declared[name])
        assert(event.SynchronousEvent and #event.Payload == 1 and event.Payload[1].Name == "configID"
            and event.Payload[1].Type == "number" and event.Payload[1].Nilable == false)
    end
    local function method(text, name)
        return assert(text:match("(function " .. name .. "%b().-\nend)\n"), name)
    end
    local function noop() end
    local state = {configUpdates = 0, sameConfigUpdates = 0}
    local talentBase = {OnShow = noop, CommitUpdateReasons = {CommitSucceeded = 1}}
    local classTalents = {}
    local env = setmetatable({TalentFrameBaseMixin = talentBase, ClassTalentsFrameMixin = classTalents,
        PlayerSpellsFrame = {UpdateSize = noop},
        EventRegistry = {RegisterCallback = noop, TriggerEvent = noop},
        FrameUtil = {RegisterFrameForEvents = function(frame, events)
            for _, event in ipairs(events) do frame:RegisterEvent(event) end
        end, RegisterFrameForUnitEvents = noop}}, {__index = _G})
    local chunks = {
        method(base, "TalentFrameBaseMixin:OnEvent"),
        assert(shared:match("(local ClassTalentsFrameEvents = %b{})")),
        assert(shared:match("(local ClassTalentsFrameUnitEvents = %b{})")),
        method(shared, "ClassTalentsFrameMixin:OnShowBase"),
        method(shared, "ClassTalentsFrameMixin:OnEvent"),
        method(shared, "ClassTalentsFrameMixin:OnConfigChanged"),
        method(shared, "ClassTalentsFrameMixin:OnTraitConfigUpdated"),
        assert(camelot:match("(local BaseOnEvent = ClassTalentsFrameMixin%.OnEvent;)")),
        method(camelot, "ClassTalentsFrameMixin:OnEvent"),
        method(camelot, "ClassTalentsFrameMixin:OnShow"),
        "return function(self)",
        assert(base:match('(self:RegisterEvent%("TRAIT_CONFIG_UPDATED"%);)')),
        "end",
    }
    local registerBase = setfenv(assert(loadstring(table.concat(chunks, "\n"), "Pinned Camelot talent events")), env)()
    local panel = CreateFrame("Frame", nil, UIParent)
    for key, value in pairs(classTalents) do panel[key] = value end
    for _, name in ipairs({"UpdateSpecBackground", "RefreshConfigID", "CheckSetSelectedConfigID", "UpdateConfigButtonsState",
            "UpdateAllButtons", "UpdateStarterBuildHighlights", "SetBackgroundAnimationsPlaying", "CheckLoadSystemTutorials",
            "RefreshLoadoutOptions", "SetCommitStarted", "UpdateTreeCurrencyInfo"}) do panel[name] = noop end
    panel.HeroTalentsContainer = {UpdateHeroTalentInfo = noop}
    panel.GetAssociatedMicroButtons = function() return {} end
    panel.GetConfigID = function() return C_ClassTalents.GetActiveConfigID() end
    panel.SetConfigID = function(_, id, force)
        assert(id == C_ClassTalents.GetActiveConfigID(), "Blizzard applied the wrong active config")
        if force then state.sameConfigUpdates = state.sameConfigUpdates + 1
        else state.configUpdates = state.configUpdates + 1 end
    end
    registerBase(panel)
    panel:OnShow()
    panel:SetScript("OnEvent", panel.OnEvent)
    return state
end
