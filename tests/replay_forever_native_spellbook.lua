-- Exercise a rank change within one spec through a genuine UI event subscriber.
local root, pin, build, start = assert(arg[1]), assert(arg[2]), assert(arg[3]), assert(arg[4])
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN", 2 end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
local native = dofile("tests/forever_native_spellbook.lua")(pin, build)
local ui = H.loadForeverPackage(root)
local addon, scorer = BigBiSList, BigBiSList.ForeverScoring
H.usePaladinReferenceTalents("Retribution")
local model = BigBiSListData.character_scoring
local profile = assert(model.profiles["Paladin/Retribution"])
local ranks = profile.scenarios.pre_raid.reference_ranks
local node, position, initial
for i, entry in ipairs(profile.entries) do
    local rank = ranks[tostring(entry)] or 0
    if rank > 1 then node, position, initial = model.traits[tostring(entry)].node_id, i, rank; break end
end
assert(node, "The model needs a rank change that keeps the active specialization")
local reduced = false
local readNode = C_Traits.GetNodeInfo
function C_Traits.GetNodeInfo(config, id)
    local info = readNode(config, id)
    if reduced and id == node then info.activeEntry.rank = initial - 1 end
    return info
end
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:GetCharacterDB().recommendationSources = {PR="combined"}
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", true, false)
SlashCmdList.BIGBISLIST("")
H.settle()

local actions = {"list", "gear", "settings", "back", "spellbook", "rank", "duplicate"}
local states = {}
for surface in ("LGAB"):gmatch(".") do
    for visibility in ("ch"):gmatch(".") do
        for rank = 0, 1 do
            local state = surface .. visibility .. rank
            if surface == "A" or surface == "B" then
                states[#states + 1], states[#states + 2] = state .. "0", state .. "1"
            else states[#states + 1] = state end
        end
    end
end
local function expected(state, action)
    local surface, panel, rank = state:sub(1, 1), state:sub(2, 2), state:sub(3, 3)
    local remembered = state:sub(4)
    local settings = surface == "A" or surface == "B"
    if action == "spellbook" then panel = panel == "c" and "h" or "c"
    elseif action == "rank" then rank = rank == "0" and "1" or "0"
    elseif action == "settings" and not settings then
        surface, remembered = surface == "L" and "A" or "B", rank
    elseif action == "back" then
        if not settings then return end
        surface, remembered = surface == "A" and "L" or "G", ""
    elseif action == "list" or action == "gear" then
        if settings then return end
        surface = action == "list" and "L" or "G"
    end
    return surface .. panel .. rank .. remembered
end

local signatures = {}
local function observedRank()
    local values = assert(scorer.talentSignature:match("^Paladin/Retribution/60/([^/]+)"),
        "The rank change did not preserve Retribution")
    local index = 0
    for rank in values:gmatch("%d+") do
        index = index + 1
        if index == position then
            rank = tonumber(rank)
            assert(rank == initial or rank == initial - 1, "The observed rank left the modeled values")
            local observed = rank == initial and "0" or "1"
            signatures[scorer.talentSignature] = observed
            return observed
        end
    end
    error("The observed talent signature omitted the changing rank")
end

local function publishedRank(request)
    local target = request and request.workspaceTarget
    if target then
        for signature, rank in pairs(signatures) do
            if target.signature:find(signature, 1, true) then return rank end
        end
    end
end

local rememberedItem
local function view()
    local selection = addon:GetSelection()
    assert(selection.class == "Paladin" and selection.spec == "Retribution" and selection.phase == "PR"
        and addon:GetTooltipPlayerContext().spec == "Retribution")
    assert(selection.tab == "By Slot" or selection.tab == "Equipped")
    local surface = selection.tab == "By Slot" and "L" or "G"
    local panel = native.frame:IsVisible() and "h" or "c"
    assert((panel == "h") == not not (native.frame.events and native.frame.events.SPELLS_CHANGED))
    local rank = observedRank()
    local remembered = ""
    if ui.settingsSelection then
        if surface == "L" then
            surface, remembered = "A", assert(publishedRank(ui.renderModel and ui.renderModel.endgameRequest))
        else
            surface, remembered = "B", assert(publishedRank(ui.gearFrame and ui.gearFrame.ratingRequest))
        end
    end
    local logical = surface .. panel .. rank .. remembered
    local list = ui.contentScroll:IsVisible() and ui.contentListLayer:IsVisible() and ui.renderModel
    local gear = ui.gearFrame and ui.gearFrame:IsVisible() and ui.gearFrame.renderedRows
    local visible, displayRank = "-", rank
    if ui.settingsPanel and ui.settingsPanel:IsVisible() then
        assert(not list and not gear, "Settings exposed its remembered table")
        local label = surface == "A" and (rememberedItem and "Details" or "BiS List") or "My Gear"
        assert(ui.settingsBackButton.label:GetText() == "Back to " .. label, "Settings changed the remembered surface")
        visible = surface
    elseif list then
        assert(not gear and ui.stickyHeaderMode == "phase" and ui.contentHeaderHost:IsVisible()
            and list.columnMode == "phase", "The spell event removed the normal By Slot columns")
        visible = "L"
        displayRank = publishedRank(list.endgameRequest)
    elseif gear and ui.renderedContextKey and ui.renderedContextKey:match("^myGear%c") then
        visible = "G"
        displayRank = publishedRank(ui.gearFrame.ratingRequest)
    end
    if rememberedItem then
        assert(ui.selectedRowKey == rememberedItem.key and ui.selectedItemId == rememberedItem.itemId
            and ui.selectedItemData and ui.selectedItemData.item_link == rememberedItem.link,
            "A same-spec rank change lost the selected item")
        if visible == "L" then
            assert(ui.details:IsVisible() and ui.detailsCompareButton:IsVisible(), "The remembered details or Compare did not reopen")
        end
    end
    local hiddenRank = (visible == "A" or visible == "B") and remembered or ""
    return logical, visible ~= "-" and displayRank and (visible .. panel .. displayRank .. hiddenRank) or "-"
end

local function play(action)
    local source, published = view()
    assert(source == published)
    local target = expected(source, action)
    local wanted = target or source
    local rankChanged = action == "rank"
    local event = rankChanged or action == "duplicate"
    local previousRevision, previousNative = scorer.revision, native.updates
    local previousModel, previousTarget = ui.renderModelSerial, ui.currentWorkspaceTarget
    local button = action == "list" and ui.tabButtons["By Slot"] or action == "gear" and ui.tabButtons.Equipped
        or action == "settings" and ui.settingsButton or action == "back" and ui.settingsBackButton
    if button then
        assert((button:IsVisible() and button:IsEnabled()) == (target ~= nil), source .. "/" .. action .. " availability")
        if target then button:Click() end
    elseif action == "spellbook" then
        native.toggle()
    elseif event then
        if rankChanged then reduced = not reduced end
        H.fireEvent("SPELLS_CHANGED")
        local delta = rankChanged and 1 or 0
        assert(scorer.revision == previousRevision + delta and observedRank() == wanted:sub(3, 3),
            "A native spell notification invalidated the wrong talent rank")
        assert(native.updates == previousNative + (source:sub(2, 2) == "h" and 1 or 0),
            "The pinned SpellBook refreshed outside its registered visibility")
    end
    local reached, lastSeen, lastModel
    local function sample(phase)
        local logical, observed = view()
        assert(logical == wanted, source .. "/" .. action .. " changed the selected inputs")
        local pending = not reached and (action == "list" or action == "gear" or action == "back") and observed == "-"
        local previous = not reached and observed == source
        assert(observed == wanted or previous or pending, source .. "/" .. action .. " published " .. observed)
        reached = reached or observed == wanted
        if phase ~= "intervening" or lastSeen ~= observed or lastModel ~= ui.renderModelSerial then
            print("publication", source, action, phase, pending and "-" or previous and source or wanted, observed)
            lastSeen, lastModel = observed, ui.renderModelSerial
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
    local actual, observed = view()
    assert(actual == wanted and observed == wanted and #H.errors == 0, table.concat(H.errors, "\n"))
    if action == "duplicate" then
        assert(ui.renderModelSerial == previousModel and ui.currentWorkspaceTarget == previousTarget,
            "A duplicate spell notification rebuilt the workspace")
    elseif rankChanged and (wanted:sub(1, 1) == "L" or wanted:sub(1, 1) == "G") then
        assert(ui.currentWorkspaceTarget ~= previousTarget and ui.currentWorkspaceTarget.signature:find(scorer.talentSignature, 1, true),
            "The visible workspace reused the previous talent scope")
    end
    sample("settled")
    return actual
end

local function visit(destination)
    local source = view()
    local queue, paths, index = {source}, {[source] = {}}, 1
    while queue[index] and not paths[destination] do
        local state = queue[index]
        index = index + 1
        for _, action in ipairs(actions) do
            local nextState = expected(state, action)
            if nextState and not paths[nextState] then
                local path = {unpack(paths[state])}
                path[#path + 1], paths[nextState] = action, path
                queue[#queue + 1] = nextState
            end
        end
    end
    local path = assert(paths[destination], destination)
    for _, action in ipairs(path) do play(action) end
    return table.concat(path, ",")
end
if arg[5] == "scroll" or arg[5] == "selected-scroll" then
    visit(start)
    local offset = 140
    ui.contentScroll:SetVerticalScroll(offset)
    H.settle()
    assert(ui.contentScroll:GetVerticalScroll() == offset)
    if arg[5] == "selected-scroll" then
        local chosen
        for _, frame in ipairs(ui.activeRenderFrames or {}) do
            local entry = frame.__bigBisBoundRenderEntry
            if frame:IsVisible() and frame.boundData and frame.boundData.item_link and entry.top >= offset
                and entry.bottom <= offset + ui.contentScroll:GetHeight() then chosen = frame; break end
        end
        assert(chosen, "The remembered viewport has no real item row")
        local selected = chosen.boundData
        chosen:GetScript("OnMouseUp")(chosen, "LeftButton")
        H.settle()
        assert(ui.details:IsVisible() and ui.selectedItemId == selected.item_id
            and ui.selectedItemData.item_link == selected.item_link)
        rememberedItem = {key = ui.selectedRowKey, itemId = selected.item_id, link = selected.item_link}
        print("spellbook-selected-item", rememberedItem.itemId, ui.contentScroll:GetVerticalScroll())
        assert(ui.contentScroll:GetVerticalScroll() == offset)
    end
    play("settings")
    play("rank")
    play("back")
    assert(ui.contentScroll:GetVerticalScroll() == offset, "The rank invalidation lost the remembered table scroll")
    return
end
if arg[5] == "witness" then
    visit(start)
    play("rank")
    play("duplicate")
    return
end
for _, action in ipairs(actions) do
    visit(start)
    local actual = play(action)
    print("model", "direct", start, action, expected(start, action) or "unavailable", actual)
end
for _, target in ipairs(states) do
    visit(start)
    local path = visit(target)
    print("model", "pair", start, path, target, (view()))
end
