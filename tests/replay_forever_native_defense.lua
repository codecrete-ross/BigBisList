-- Deliver the Skills panel's client event while a native or Baganator bag tooltip stays open.
local root, pin, build = assert(arg[1]), assert(arg[2]), assert(arg[3])
local H = dofile("tests/lua_ui_harness.lua")
local mode, savedPath = arg[4] or "transition", arg[5]
local budgetMode, budgetSave = arg[6], arg[7]
assert(not budgetMode or mode == "reload")
assert(mode == "transition" or mode == "scope" or mode == "irrelevant"
    or (mode == "seed" or mode == "reload" or mode == "model" or mode == "workspace-model") and savedPath)
local function noop() end
local function read(path)
    local file = assert(io.open(path, "r"))
    local body = file:read("*a"):gsub("\r\n", "\n")
    file:close()
    return body
end
assert(read(pin .. "/version.txt"):match("^[^\n]+") == "1.60.1." .. build)
local source = pin .. "/Interface/AddOns/"
local skillFiles = source .. "Blizzard_UIPanels_Game/Camelot/SkillsFrame"
local xml, skills = read(skillFiles .. ".xml"), read(skillFiles .. ".lua")
assert(xml:find('mixin="SkillsFrameMixin"', 1, true) and xml:find('<OnShow method="OnShow"/>', 1, true)
    and xml:find('<OnEvent method="OnEvent"/>', 1, true) and xml:find('<OnHide method="OnHide"/>', 1, true))
local contracts = {}
APIDocumentation = {AddDocumentationTable = function(_, doc)
    for _, event in ipairs(doc.Events or {}) do contracts[event.LiteralName] = event end
    for _, fn in ipairs(doc.Functions or {}) do contracts[fn.Name] = fn end
end}
dofile(source .. "Blizzard_APIDocumentationGenerated/SkillInfoDocumentation.lua")
dofile(source .. "Blizzard_APIDocumentationGenerated/UnitDocumentation.lua")
APIDocumentation = nil
local defenseAPI = assert(contracts.UnitDefenseSkill)
assert(defenseAPI.SecretWhenUnitStatsRestricted and defenseAPI.Arguments[1].Type == "UnitToken"
    and defenseAPI.Returns[1].Name == "base" and defenseAPI.Returns[2].Name == "modifier"
    and defenseAPI.Returns[1].Type == "number" and defenseAPI.Returns[2].Type == "number")
assert(contracts.SKILL_LINES_CHANGED.SynchronousEvent and not contracts.SKILL_LINES_CHANGED.Payload)

local base, modifier = 300, mode == "reload" and 99140 or 139
local function restrict()
    modifier = 99140
    issecretvalue = function(value) return value == 99140 end
end
if mode == "reload" then restrict() end
UnitDefense = nil
UnitDefenseSkill = function(unit) assert(unit == "player"); return base, modifier end
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN", 2 end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
UnitGUID = function(unit) return unit == "player" and "Player-Defense-Replay" end
GetNumSpecGroups = function() return 1 end
local function mixin(target, ...)
    for i = 1, select("#", ...) do
        for key, value in pairs(select(i, ...)) do target[key] = value end
    end
    return target
end
Mixin, CreateFromMixins = mixin, function(...) return mixin({}, ...) end

local natives, reported = {}, {}
local env = setmetatable({SkillsFrameMixin = natives, tinsert = table.insert,
    C_SkillInfo = {GetNumSkillLines=function() return 1 end, GetSelectedSkill=function() return 1 end,
        GetSkillLineInfo=function() return {skillID=95, parentSkillLineID=0, skillLineCategoryID=2, rank=base} end},
    CreateDataProvider = function(rows) return rows end, ScrollBoxConstants = {RetainScrollPosition = true}},
    {__index = _G})
local function part(name)
    local part = assert(skills:match("(function SkillsFrameMixin:" .. name .. "%b().-\nend)\n"), name)
    return part
end
local chunks = {assert(skills:match("(local HIDDEN_SKILL_LINE_CATEGORIES = %b{};)")),
    assert(skills:match("(local DEFENSE_SKILL_ID = %d+;)")),
    assert(skills:match("(local function ShouldShowSkillLine%b().-\nend)\n")),
    part("OnShow"), part("OnHide"), part("OnEvent"), part("SelectFirstSkillIfNoneSelected"), part("Update")}
setfenv(assert(loadstring(table.concat(chunks, "\n"), "Pinned Forever Skills panel")), env)()
local panel = CreateFrame("Frame", nil, UIParent)
panel:Hide()
mixin(panel, natives)
panel.SkillDetailFrame = {Refresh = noop}
panel.ScrollBox = {SetDataProvider = function(_, rows)
    assert(#rows == 1 and rows[1].skillID == 95)
    reported[#reported + 1] = rows[1]
end}
panel:SetScript("OnShow", panel.OnShow)
panel:SetScript("OnHide", panel.OnHide)
panel:SetScript("OnEvent", panel.OnEvent)

local item = {itemID = 22334, itemLink = "item:22334"}
local old = {[11] = 12985, [12] = 21601}
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end,
    GetContainerItemLink = function(bag, slot) if bag == 0 and slot == 1 then return item.itemLink end end,
    GetContainerItemID = function(bag, slot) if bag == 0 and slot == 1 then return item.itemID end end,
}
local testItems = {[22334] = "Band of Mending", [12985] = "Ring of Defense", [21601] = "Ring of Emperor Vek'lor"}
local function idFrom(link) return tonumber(link) or tonumber(tostring(link):match("item:(%d+)")) end
C_Item = {}
C_Item.IsItemDataCachedByID = function() return true end
C_Item.GetItemInfo = function(link)
    local id = idFrom(link)
    if testItems[id] then return testItems[id], "item:" .. id, 3, 60, 1, "Armor", "Miscellaneous", 1, "INVTYPE_FINGER", 136243, 100 end
end
C_Item.GetItemInfoInstant = function(link)
    local id = idFrom(link)
    if testItems[id] then return id, "Armor", "Miscellaneous", "INVTYPE_FINGER", 136243, 4, 0 end
end
GetItemInfo, GetItemInfoInstant = C_Item.GetItemInfo, C_Item.GetItemInfoInstant
GetInventoryItemID = function(_, slot) return old[slot] end
GetInventoryItemLink = function(_, slot) return old[slot] and "item:" .. old[slot] end
Enum = {}
local buttons = dofile("tests/forever_bag_buttons.lua")(nil, pin)
local native = dofile("tests/forever_native_tooltip.lua")(H, pin)
native:Configure(function(bag, slot) if bag == 0 and slot == 1 then return item end end,
    function(link) return assert(testItems[idFrom(link)]) end, GetInventoryItemLink)
-- The shipped open and item-update paths own the bag row and its hooks.
local containers = read(source .. "Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua")
local generated = {
    assert(containers:match("(local function OpenBag_Individual%b().-\nend)\n")),
    assert(containers:match("(function OpenBag%b().-\nend)\n")),
    assert(containers:match("(do\n\tlocal function iterator%(container, index%).-\nend)\n")),
    assert(containers:match("(function ContainerFrameMixin:UpdateItems%b().-\nend)\n")),
}
BaseContainerFrameMixin, ContainerFrameMixin = {}, {}
assert(loadstring(table.concat(generated, "\n"), "Pinned native bag open and update"))()
local bag = CreateFrame("Frame", nil, UIParent)
bag:Hide()
bag.GetID = function() return 0 end
bag.GetBagSize = function() return 1 end
bag.EnumerateValidItems = BaseContainerFrameMixin.EnumerateValidItems
bag.UpdateItems = ContainerFrameMixin.UpdateItems
local owner = CreateFrame("ItemButton", nil, bag, buttons.native)
owner:SetID(1)
owner:SetSize(37, 37)
owner:Show()
bag.Items = {owner}
for _, method in ipairs({"SyncAppearanceWithHasItem", "UpdateExtended", "UpdateNewItem", "UpdateCooldown",
        "SetItemButtonTexture", "CheckForTutorials", "CheckUpdateTooltip"}) do owner[method] = noop end
ContainerFrame_AllowedToOpenBags = function() return true end
ContainerFrameSettingsManager = {IsUsingCombinedBags = function() return false end}
ContainerFrame_GetContainerNumSlots = C_Container.GetContainerNumSlots
ContainerFrame_GetOpenFrame = function() return bag end
ContainerFrameUtil_GetShownFrameForID = function() return bag, bag:IsShown() end
function ContainerFrameUtil_EnumerateContainerFrames() return ipairs({bag}) end
function ContainerFrame_GenerateFrame(_, size, id)
    assert(size == 1 and id == 0)
    bag:Show()
    bag:UpdateItems()
end
ContainerFrame_ShouldDoTutorialChecks = function() return false end
C_Container.GetContainerItemInfo = function(bagID, slot)
    if bagID == 0 and slot == 1 then
        return {itemID = item.itemID, hyperlink = item.itemLink, stackCount = 1, iconFileID = 136243, quality = 3}
    end
end
C_Container.GetContainerItemQuestInfo = function() return {} end
SetItemButtonQuality, SetItemButtonCount, SetItemButtonDesaturated, ClearItemButtonOverlay = noop, noop, noop, noop

local ui = H.loadForeverPackage(root)
local addon, scorer, rating = BigBiSList, BigBiSList.ForeverScoring, BigBiSList.ForeverGearRating
if mode == "reload" then BigBiSListCharDB = assert(dofile(savedPath)) end
local budgetScore, verifyBudget, budgetReady
if budgetMode then
    budgetScore, verifyBudget, budgetReady = dofile("tests/forever_defense_budget.lua")(H, addon, budgetMode)
end
local exactRequests, exactComputes, unavailableBadgeWrites, unavailableAdviceWrites = 0, 0, 0, 0
local soloComputes, scopedVerdict = 0, nil
local compareOnce, saveBadge, saveAdvice = rating.CompareOnce, rating.SaveBadge, rating.SaveAdvice
function rating:CompareOnce(ctx, candidate, link, question, held, compare, ...)
    if candidate.id ~= 22334 then return compareOnce(self, ctx, candidate, link, question, held, compare, ...) end
    exactRequests = exactRequests + 1
    local function score()
        exactComputes = exactComputes + 1
        if ctx.purpose and ctx.purpose.id == "solo" then soloComputes = soloComputes + 1 end
        if mode == "scope" and not scopedVerdict and question == "owned"
            and ctx.activeBuild and ctx.purpose and ctx.purpose.id == "threat" and ui.defenseSignature == "300/139" then
            -- The exact scope is already established. Readable client data
            -- can change before its event catches up with this worker.
            modifier = 140
            scopedVerdict = "running"
            local result = compare()
            modifier = 139
            scopedVerdict = result and result.status == "best_owned"
                and not result.defenseWarning and not result.defenseUnconfirmed and "confirmed" or "changed"
            return result
        end
        if budgetScore then return budgetScore(ctx, question, compare) end
        return compare()
    end
    return compareOnce(self, ctx, candidate, link, question, held, score, ...)
end
function rating:SaveBadge(scope, key, mark, storage)
    if ui.defenseSignature == "unavailable" and key:find("22334", 1, true) then
        unavailableBadgeWrites = unavailableBadgeWrites + 1
    end
    return saveBadge(self, scope, key, mark, storage)
end
function rating:SaveAdvice(owned, scope, key, value, ...)
    if ui.defenseSignature == "unavailable" and key:find("item:22334", 1, true) then
        unavailableAdviceWrites = unavailableAdviceWrites + 1
    end
    return saveAdvice(self, owned, scope, key, value, ...)
end
local spec = mode == "irrelevant" and "Retribution" or "Protection"
H.usePaladinReferenceTalents(spec)
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", spec, "PR", "By Slot")
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", true, false)
if mode ~= "reload" then
    panel:Show()
    assert(#reported == 1 and reported[1].rank == 300 and reported[1].modifier == 139)
end
local hostRoot = os.getenv("BBL_BAGANATOR_DEFENSE_HOST")
local hoverButtons, hoverTemplate = buttons, buttons.native
if hostRoot then
    assert(not budgetMode)
    local storage = C_Container
    owner, hoverButtons = dofile("tests/replay_forever_category.lua")(H, addon.AcquisitionHighlights, ui, hostRoot, {
        exactButtons = true,
        before = function(scene)
            scene.panel:Hide()
            scene.host.Utilities.LoadItemData = function(_, done) C_Timer.After(0, done) end
            C_Container = storage
            for index = #scene.cache, 1, -1 do scene.cache[index] = nil end
            scene.cache[1] = {key = "0:1", keyLink = item.itemLink, bagID = 0, slotID = 1,
                itemID = item.itemID, itemLink = item.itemLink, itemCount = 1, quality = 3, iconTexture = 136243}
            H.fireEvent("ADDON_LOADED", "Baganator")
        end,
        run = function(scene)
            assert(scene.host.Constants.IsForever and not scene.host.Constants.IsClassic)
            scene.panel:Show()
            scene.registry:TriggerEvent("RefreshStateChange", {[scene.host.Constants.RefreshReason.ItemWidgets] = true})
            for _, layout in ipairs(scene.panel.activeLayouts or {}) do
                for _, row in ipairs(layout.buttons) do
                    local location = row.BGR and row.BGR.itemLocation
                    if location and location.bagID == 0 and location.slotIndex == 1 then return row, scene.buttons end
                end
            end
            error("The pinned Baganator scene did not bind its live Band")
        end,
    })
    assert(not bag:IsShown())
    hoverTemplate = hoverButtons.live
else
    OpenBag(0)
end
if not budgetMode then H.settle() end
local function publication(label, expected)
    local tooltip = GameTooltip
    local info = assert(tooltip:GetPrimaryTooltipInfo())
    local text = H.tooltipText(tooltip)
    assert(tooltip:IsVisible() and tooltip:IsOwned(owner) and info.getterName == "GetBagItem"
        and info.tooltipData.id == 22334 and tooltip.lines[1] == "Band of Mending",
        "The exact bag tooltip left its owner")
    local warning = text:find("Defense below 440", 1, true) ~= nil
    local unreadable = text:find("Current Defense unavailable", 1, true) ~= nil
    local verdict = text:find("Threat possible upgrade", 1, true) and "conditional"
        or text:find("Threat best owned", 1, true) and "best"
        or text:find("Threat unconfirmed", 1, true) and "unconfirmed"
        or "pending"
    assert(not warning or verdict == "conditional", "The Defense warning has a contradictory Threat verdict")
    assert(not text:find("BiS: %s*\n"), "Empty Guide verdict")
    local authored = text:find("Holy\n  Guide BiS", 1, true) ~= nil
    if expected then
        if not label:find("withheld", 1, true) and label ~= "fresh-unchanged" then
            print("defense-publication", label, issecretvalue and "-" or base + modifier,
                ui.defenseSignature, verdict, tostring(warning), tostring(authored))
        end
        assert(verdict == expected and warning == (expected == "conditional") and unreadable == (expected == "unconfirmed")
            and authored, "The standing bag tooltip did not qualify the exact swap against live Defense: " .. label .. "\n" .. text)
        if expected == "unconfirmed" then
            assert(text:find("Survivability unconfirmed", 1, true) and text:find("Solo best owned", 1, true),
                "The restricted tooltip failed to keep its unaffected Solo result or qualify Survivability")
        end
    end
    return verdict, unreadable, authored,
        text:find("Updating Defense comparison", 1, true) ~= nil, text
end
local function shownBadge()
    if hostRoot then
        local badge = owner.cornerPlugins.big_bis_list
        return badge:IsVisible() and badge.icon:GetTexture() or nil
    end
    for _, child in ipairs({owner:GetChildren()}) do
        if child:IsVisible() and child.icon and child.background and child.background:IsVisible() and child.visualKey then
            return child.icon:GetTexture()
        end
    end
    return nil
end

local function settle(label, expected, witness)
    local tick = H.tick
    local frame, prior = 0, nil
    H.tick = function()
        local worked = tick()
        frame = frame + 1
        local verdict, unavailable, authored, updating, text = publication("intervening")
        local art = shownBadge()
        local state = table.concat({verdict, tostring(art), tostring(unavailable), tostring(authored), tostring(updating)}, "/")
        if state ~= prior then print("defense-frame", label, frame, state) end
        if witness then witness(frame, verdict, art, unavailable, authored, updating, text) end
        if expected == "unconfirmed" then
            assert(unavailable and (verdict == "pending" or verdict == "unconfirmed") and not art,
                "The tooltip or badge displayed a definitive answer while Defense was unreadable: " .. label)
            assert(authored, "The stationary tooltip lost its authored recommendation: " .. label)
        elseif expected then
            assert(expected ~= "conditional" or not art,
                "The previously positive badge stayed visible after the checked Defense change: " .. label)
            assert(authored and (verdict == expected or verdict == "pending" and updating),
                "The stationary tooltip retained the previous Defense verdict after the matching event: " .. label)
        end
        prior = state
        return worked
    end
    if budgetReady and label == "fresh-restricted" then
        -- The primary verdict may paint before the independent Solo
        -- projection. Keep checking every frame until both are visible.
        local function complete()
            local verdict, _, _, _, text = publication("settling")
            return verdict == expected and text:find("Solo best owned", 1, true) and budgetReady()
        end
        for _ = 1, 600 do
            H.tick()
            if complete() then break end
            H.now = H.now + 1/60
        end
        assert(complete(), "The measured native tooltip did not settle")
    else
        H.settle()
    end
    H.tick = tick
end
local function idleForFrames(label, count)
    local calls, revision = exactComputes, scorer.revision
    for _ = 1, count do H.now = H.now + 1/60; H.tick(); publication(label, "unconfirmed") end
    assert(exactComputes == calls and scorer.revision == revision and native:Postcalls() == 1 and not shownBadge(),
        "An unchanged restricted interval scheduled repeat work or displayed the previous glyph")
end
local function changed(label, expected, delta, witness)
    local revision, requests, scores, solo = scorer.revision, exactRequests, exactComputes, soloComputes
    H.fireEvent("SKILL_LINES_CHANGED")
    if delta ~= 0 and expected ~= "best" then
        assert(not shownBadge(), "The Defense event left the prior positive storage badge visible: " .. label)
    end
    settle(label, expected, witness)
    local verdict = publication(label, expected)
    print("defense-badge", label, tostring(shownBadge()), exactRequests, exactComputes)
    assert(scorer.revision == revision + delta, "A Defense input change invalidated the wrong number of times")
    assert(solo == soloComputes, "A Defense input change recomputed the independent Solo advice")
    if delta == 0 then
        assert(requests == exactRequests and scores == exactComputes, "A duplicate skill notification requested another comparison")
    end
    return verdict
end
local function confirmedPurposes(text)
    return text:find("Threat best owned", 1, true) and text:find("Survivability best owned", 1, true)
        and text:find("Solo best owned", 1, true) and text:find("Holy\n  Guide BiS", 1, true)
        and not text:find("Updating Defense comparison", 1, true)
end

local function checkSavedRecovery()
    local readAdvice, validate = rating.ReadAdvice, ui.ValidatePreparedPageDependencies
    local activeReads, mainThread = {}, {}
    local start = GetTime()
    local validationFrame, adviceFrame, drawFrame
    local function frameNumber() return math.floor((GetTime() - start) * 60 + .5) + 1 end
    function ui:ValidatePreparedPageDependencies(...)
        local attempt = activeReads[coroutine.running() or mainThread]
        local valid, pending = validate(self, ...)
        if attempt and valid then attempt.validated = frameNumber() end
        return valid, pending
    end
    function rating:ReadAdvice(owned, scope, key, ...)
        if not key or not key:find("item:22334", 1, true) then return readAdvice(self, owned, scope, key, ...) end
        local thread, attempt = coroutine.running() or mainThread, {}
        activeReads[thread] = attempt
        local saved, dependencies = readAdvice(self, owned, scope, key, ...)
        activeReads[thread] = nil
        local expanded = saved and saved.tooltip and saved.tooltip.expanded
        if expanded and not adviceFrame then
            local text = {}
            for _, line in ipairs(expanded.lines) do
                for _, value in ipairs(line.values) do
                    if type(value) == "string" then text[#text + 1] = value end
                end
            end
            if confirmedPurposes(table.concat(text, "\n")) then
                validationFrame = assert(attempt.validated, "The saved Defense advice bypassed dependency validation")
                adviceFrame = frameNumber()
            end
        end
        return saved, dependencies
    end
    local before = exactComputes
    changed("fresh-confirmed-439", "best", 1, function(frame, _, _, _, _, _, text)
        if frame == 1 then
            assert(validationFrame == 1 and adviceFrame == 1,
                "The matching Defense event did not validate complete saved advice on its first eligible draw")
        end
        if frame >= adviceFrame then
            assert(confirmedPurposes(text), "Complete saved Defense advice missed its first eligible draw or disappeared")
            drawFrame = drawFrame or frame
        end
    end)
    rating.ReadAdvice, ui.ValidatePreparedPageDependencies = readAdvice, validate
    assert(drawFrame == adviceFrame and exactComputes == before,
        "The verified 439 answers could not be reused after the matching event")
    print("defense-saved-recovery", build, hostRoot and "baganator" or "native",
        validationFrame, adviceFrame, drawFrame, exactComputes - before)
end

local function assertNoRestrictedWrites()
    assert(unavailableBadgeWrites == 0 and unavailableAdviceWrites == 0,
        "An unresolved Defense outcome entered the durable advice or badge store")
    local cache = assert(addon:GetCharacterDB().guideComparisons)
    local readable = {}
    for scope, records in pairs(cache.comparisons) do
        local index = tonumber(scope:match("^result/3/(%d+)$"))
        local inputs = index and cache.shared.inputs[index]
        for key in pairs(records) do
            if inputs and key:find("22334", 1, true) and key:find("10:Protection", 1, true) and key:find("2:PR", 1, true) then
                local threat = inputs.purpose:match("number:1=%d+:threat")
                local survival = inputs.purpose:match("number:1=%d+:survival")
                if threat or survival then
                    assert(inputs.defense ~= "unavailable", "An unresolved Defense comparison was persisted for " .. key)
                    readable[inputs.defense] = (readable[inputs.defense] or 0) + 1
                end
            end
        end
    end
    assert(readable["300/139"] and readable["300/140"], "The seed lost otherwise valid comparisons for the two known totals")
end
local function export(value)
    if type(value) == "string" then return ("%q"):format(value) end
    if type(value) ~= "table" then return tostring(value) end
    local fields = {}
    for key, child in pairs(value) do fields[#fields + 1] = "[" .. export(key) .. "]=" .. export(child) end
    table.sort(fields)
    return "{" .. table.concat(fields, ",") .. "}"
end

-- In this model the cursor stays on the same native bag row. The hidden
-- raw outcomes can be distinguished by what the next skill event publishes.
local states = {"L", "H", "U", "UL", "UH"}
local actions = {"apply439", "apply440", "restrict", "stage439", "stage440", "skills", "wait"}
local verdicts = {L = "best", H = "conditional", U = "unconfirmed", UL = "unconfirmed", UH = "unconfirmed"}
local function expectedDefense(start, action)
    if action == "restrict" then return "U" end
    if action == "apply439" then return "L" end
    if action == "apply440" then return "H" end
    if action == "stage439" or action == "stage440" then
        if start == "L" or start == "H" then return end
        return action == "stage439" and "UL" or "UH"
    end
    if action == "skills" then return start == "UL" and "L" or start == "UH" and "H" or start end
    return start
end

local function rawDefense(total)
    modifier, issecretvalue = total - base, nil
end

local function notifySkills()
    if issecretvalue then panel:Hide() else panel:Show() end
    H.fireEvent("SKILL_LINES_CHANGED")
end

local function displayState()
    local verdict, unavailable, authored = publication("model")
    assert(authored and (shownBadge() == 135893) == (verdict == "best"),
        "The visible tooltip projection and badge disagree")
    if verdict == "best" then return "L" end
    if verdict == "conditional" then return "H" end
    assert(verdict == "unconfirmed" and unavailable, "The checked tooltip did not settle")
    if issecretvalue then return "U" end
    return modifier == 139 and "UL" or "UH"
end

local function model()
    local workspace = mode == "workspace-model"
    local origins, offered = states, actions
    local windowTargets = {c = "l", l = "c", s = "x", x = "s"}
    local workspaceActions = {window = true, settings = true, back = true, skillsBack = true, backSkills = true}
    if workspace then
        origins, offered = {}, {unpack(actions)}
        for _, pane in ipairs({"c", "l", "s", "x"}) do
            for _, defense in ipairs(states) do origins[#origins + 1] = pane .. defense end
        end
        for _, action in ipairs({"window", "settings", "back", "skillsBack", "backSkills"}) do
            offered[#offered + 1] = action
        end
    end
    local function defenseOf(state) return workspace and state:sub(2) or state end
    local function expectedState(start, action)
        if not workspace then return expectedDefense(start, action) end
        local pane, defense = start:sub(1, 1), defenseOf(start)
        if action == "window" then return windowTargets[pane] .. defense end
        if action == "settings" then return "s" .. defense end
        if action == "back" then return pane == "s" and "l" .. defense or nil end
        if action == "skillsBack" or action == "backSkills" then
            return pane == "s" and "l" .. expectedDefense(defense, "skills") or nil
        end
        local target = expectedDefense(defense, action)
        return target and pane .. target
    end
    local savedChoice = ui:GetViewState("By Slot").availableNow
    local function workspaceDraw()
        local settings = ui.settingsSelection ~= nil
        local selection = addon:GetCharacterDB().selection
        assert(selection.tab == "By Slot" and selection.spec == "Protection" and selection.phase == "PR"
            and ui:GetViewState("By Slot").availableNow == savedChoice,
            "The Defense route changed the saved By Slot selection")
        if not ui:IsWindowRequested() then
            assert(not (ui.settingsPanel and ui.settingsPanel:IsVisible())
                and not (ui.contentScroll and ui.contentScroll:IsVisible()), "A closed workspace left controls visible")
            return settings and "x" or "c"
        end
        if ui.settingsPanel and ui.settingsPanel:IsVisible() and ui.settingsBackButton:IsVisible() then
            assert(ui.settingsReturnTab == "By Slot" and not ui.contentScroll:IsVisible(),
                "Settings showed the By Slot table or lost its return destination")
            return "s"
        end
        if ui.contentScroll and ui.contentScroll:IsVisible() and ui.renderModel and ui.renderModel.columnMode then
            assert(ui.renderModel.columnMode == "phase" and ui.stickyHeaderMode == "phase"
                and ui.contentHeaderHost:IsVisible(), "A visible By Slot publication switched to a different table")
            local columns = {}
            for _, button in ipairs(ui.stickyColumnHeader.columnButtons) do
                if button:IsVisible() then columns[#columns + 1] = button.label:GetText() end
            end
            assert(table.concat(columns, "|") == "Item|Wowhead|For you|Where to go|Owned|",
                "A visible By Slot publication changed its column headings")
            return "l"
        end
        return "preparing"
    end
    local function observe() return (workspace and workspaceDraw() or "") .. displayState() end
    local inspectWorkspace
    if workspace then
        local guide, settings = ui.PublishGuidePage, ui.RenderSettingsTab
        function ui:PublishGuidePage(page)
            local before = self.renderModelSerial
            local result = guide(self, page)
            if inspectWorkspace and before ~= self.renderModelSerial then inspectWorkspace() end
            return result
        end
        function ui:RenderSettingsTab(...)
            local result = settings(self, ...)
            if inspectWorkspace then inspectWorkspace() end
            return result
        end
    end
    H.settle()
    assert(observe() == (workspace and "cL" or "L"))
    local function play(action, execution)
        local start = observe()
        local target = expectedState(start, action)
        local revision, requests, scores, hovers = scorer.revision, exactRequests, exactComputes, native:Postcalls()
        local expected = verdicts[defenseOf(target or start)]
        local function publish(phase, desired, observed, alternatives)
            local allowed = observed == desired
            for _, alternative in ipairs(alternatives or {}) do allowed = allowed or observed == alternative end
            assert(allowed, ("Wrong publication during %s/%s at %s: got %s, expected %s"):format(
                start, action, phase, tostring(observed), desired))
            local expectation = alternatives and ("one of " .. desired .. "|" .. table.concat(alternatives, "|")) or desired
            if execution == true then
                print("publication", start, action, phase, expectation, observed)
            elseif execution then
                print("publication", start, action, phase, expectation, observed, execution)
            end
        end
        local changing, published = verdicts[defenseOf(start)] ~= expected, false
        local desiredPane = workspace and (target or start):sub(1, 1)
        local originalPane = workspace and start:sub(1, 1)
        local panePublished = originalPane == desiredPane
        if workspace then
            inspectWorkspace = function()
                local pane = workspaceDraw()
                publish("workspace", desiredPane, pane, not panePublished and {originalPane, "preparing"} or nil)
                panePublished = panePublished or pane == desiredPane
            end
        end
        if workspaceActions[action] then
            if action == "window" then SlashCmdList.BIGBISLIST("")
            elseif action == "settings" then SlashCmdList.BIGBISLIST("settings")
            else
                local back = ui.settingsBackButton
                assert((back and back:IsVisible() or false) == not not target, "Unexpected Settings Back availability")
                if target then
                    if action == "skillsBack" then notifySkills() end
                    back:Click()
                    if action == "backSkills" then notifySkills() end
                end
            end
        elseif action == "restrict" then
            panel:Hide()
            restrict()
            notifySkills()
        elseif action == "skills" then
            notifySkills()
        elseif action == "apply439" or action == "apply440" then
            rawDefense(action == "apply439" and 439 or 440)
            notifySkills()
        elseif target and (action == "stage439" or action == "stage440") then
            rawDefense(action == "stage439" and 439 or 440)
        end
        if changing and expected ~= "best" then
            publish("immediate", "no dependent badge", shownBadge() and "previous badge" or "no dependent badge")
        end
        settle(action, expected, function(frame, verdict, art, unavailable, authored, updating)
            local observed = authored and (verdict ~= "pending" and verdict
                or (expected == "unconfirmed" and unavailable or updating) and "authored preview")
            local phase = frame == 1 and "first" or "intervening"
            publish(phase, expected, observed, changing and not published and {"authored preview"} or nil)
            published = published or observed == expected
            assert(expected == "best" or not art, "An unresolved or conditional Defense result showed a positive badge")
            if inspectWorkspace then inspectWorkspace() end
        end)
        inspectWorkspace = nil
        local actual = observe()
        publish("settled", target or start, actual)
        assert(scorer.revision == revision + (changing and 1 or 0), "The modeled Skill event invalidated at the wrong boundary")
        assert(native:Postcalls() == hovers, "A workspace action or Skill event redrew the native item")
        if not changing and not workspaceActions[action] then
            assert(exactRequests == requests and exactComputes == scores, "An unchanged observed input repeated a comparison")
        end
        return actual
    end
    local function paths(start)
        local queue, routes = {start}, {[start] = {}}
        local position = 1
        while queue[position] do
            local source = queue[position]
            position = position + 1
            for _, action in ipairs(offered) do
                local nextState = expectedState(source, action)
                if nextState and not routes[nextState] then
                    local steps = {unpack(routes[source])}
                    steps[#steps + 1], routes[nextState] = action, steps
                    queue[#queue + 1] = nextState
                end
            end
        end
        return routes
    end
    local start = savedPath
    local function reset()
        for _, action in ipairs(assert(paths(observe())[start], start)) do play(action) end
        assert(observe() == start, "The Defense replay did not reach its configured origin")
    end
    for index, action in ipairs(offered) do
        reset()
        print("direct-start", start, action, index)
        local actual = play(action, true)
        print("model", "direct", start, action, expectedState(start, action) or "unavailable", actual)
    end
    reset()
    dofile("tests/forever_transition_walk.lua")(start, origins, paths, function(source, action, step)
        return play(action, step), expectedState(source, action)
    end)
end

-- Hold Alt through the pinned bag hover to show the exact selected purposes.
H.modifiers.alt = true
hoverButtons:Enter(owner, hoverTemplate)
if mode == "irrelevant" then
    H.settle()
    local tooltip = H.tooltipText(GameTooltip)
    local revision, requests, computes, badge = scorer.revision, exactRequests, exactComputes, shownBadge()
    assert(tooltip:find("Retribution", 1, true) and native:Postcalls() == 1)
    rawDefense(440)
    notifySkills()
    H.settle()
    panel:Hide()
    restrict()
    notifySkills()
    H.settle()
    assert(ui.defenseSignature == "" and scorer.revision == revision and exactRequests == requests
        and exactComputes == computes and shownBadge() == badge and H.tooltipText(GameTooltip) == tooltip,
        "Changing unrelated Defense invalidated the standing Retribution advice")
    print("irrelevant-defense", build, exactRequests - requests, exactComputes - computes, native:Postcalls())
elseif mode == "scope" then
    H.settle()
    assert(scopedVerdict, "Could not reach an exact pending Threat comparison")
    assert(scopedVerdict == "confirmed", "A resumed comparison used Defense from outside its exact input scope")
    publication("scoped-439", "best")
    assert(shownBadge() == 135893, "The scoped comparison lost the valid 439 Protection badge")
elseif mode == "model" or mode == "workspace-model" then
    model()
elseif mode == "reload" then
    local verdict, unavailable, authored = publication("fresh-first-draw")
    print("defense-first-draw", build, verdict, tostring(unavailable), tostring(authored), tostring(shownBadge()))
    assert((verdict == "pending" or verdict == "unconfirmed") and unavailable and authored and not shownBadge(),
        "The fresh first draw showed or obscured information while Defense was unreadable")
    settle("fresh-restricted", "unconfirmed")
    publication("fresh-restricted", "unconfirmed")
    assert(not shownBadge(), "A fresh restricted session restored a positive badge")
    assertNoRestrictedWrites()
    if verifyBudget then
        verifyBudget()
        budgetScore = nil
        if budgetSave and budgetSave ~= "" then
            assert(budgetMode == "cold")
            local file = assert(io.open(budgetSave, "w"))
            file:write("return ", export(BigBiSListCharDB), "\n")
            assert(file:close())
        end
    end
    idleForFrames("fresh-unchanged", 4)
    modifier, issecretvalue = 139, nil
    idleForFrames("fresh-withheld", 6)
    checkSavedRecovery()
    assert(shownBadge() == 135893, "The matching fresh-process event did not restore the valid saved badge")
    assertNoRestrictedWrites()
else
    H.settle()
    publication("initial-439", "best")
    assert(shownBadge() == 135893, "The verified 439 Defense seed did not earn the Protection badge")
    print("defense-badge", "initial-439", tostring(shownBadge()), exactRequests, exactComputes)
    modifier = 140
    changed("applied-440", "conditional", 1)
    changed("duplicate-440", "conditional", 0)

    panel:Hide()
    restrict()
    changed("restricted-from-440", "unconfirmed", 1)
    changed("duplicate-restriction", "unconfirmed", 0)
    assert(not shownBadge(), "An unresolved Defense result retained a dependent badge")
    assertNoRestrictedWrites()
    modifier, issecretvalue = 139, nil
    idleForFrames("withheld-439", 6)
    panel:Show()
    changed("recovered-439", "best", 1)
    assert(shownBadge() == 135893, "The confirmed 439 Defense answer did not restore its badge")
    assert(reported[#reported].modifier == 139, "Blizzard did not publish the recovered Defense skill")
    changed("duplicate-439", "best", 0)

    panel:Hide()
    restrict()
    changed("restricted-from-439", "unconfirmed", 1)
    assert(not shownBadge(), "An unresolved Defense result retained a dependent badge")
    assertNoRestrictedWrites()
    modifier, issecretvalue = 140, nil
    idleForFrames("withheld-440", 6)
    panel:Show()
    changed("recovered-440", "conditional", 1)
    assert(reported[#reported].modifier == 140)
    changed("duplicate-recovered-440", "conditional", 0)

    if mode == "seed" then
        panel:Hide()
        restrict()
        changed("save-while-unreadable", "unconfirmed", 1)
        H.fireEvent("PLAYER_LOGOUT")
        assertNoRestrictedWrites()
        local file = assert(io.open(savedPath, "w"))
        file:write("return ", export(BigBiSListCharDB), "\n")
        assert(file:close())
    end
end
assert(native:Postcalls() == 1 and #H.errors == 0, table.concat(H.errors, "\n"))
print("defense-verification", build, mode, native:Postcalls(), exactRequests, exactComputes,
    unavailableBadgeWrites, unavailableAdviceWrites, tostring(shownBadge()))
