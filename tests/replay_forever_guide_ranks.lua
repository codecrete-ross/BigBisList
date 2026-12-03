-- Check the published helm examples through the real row, hover, inspector and Compare.
local H = dofile("tests/lua_ui_harness.lua")
local recorded = dofile("tests/fixtures/forever_ret59_gear.lua")
local density, scoreTest = arg[1] or "comfortable", arg[2]
local alt = false
UnitGUID = function() return "Player-1-GuideRanks" end
UnitLevel = function() return 60 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
GetBuildInfo = function() return "Forever", "71139" end
GetInventoryItemID = function(_, slot) return recorded.equipment[slot] and recorded.equipment[slot].id end
GetInventoryItemLink = function(_, slot) return recorded.equipment[slot] and recorded.equipment[slot].link end

local ui = H.load("forever", true)
local addon, rating, widgets = BigBiSList, BigBiSList.ForeverGearRating, BigBiSList.Widgets
IsAltKeyDown = function() return alt end
GetItemQualityColor = nil
addon.DetectPlayerSpec = function() return "Retribution" end
local settings = addon:GetAccountDB().profile
settings.window.width, settings.window.height = 1020, 790
settings.window.density, settings.window.inspectorVisible = density, true
settings.tooltips.compact, settings.tooltips.showAllOnAlt = true, true
local selection = addon:GetCharacterDB().selection
selection.class, selection.spec, selection.phase, selection.tab, selection.mode =
    "Paladin", "Retribution", "PR", "By Slot", "endgame"
ui:GetFilters("By Slot").slots = {Head = true}

if scoreTest == "unscored" then
    local get = rating.GetGuideEntry
    function rating:GetGuideEntry(context, slot, identity)
        if slot == "Head" and identity == "12640" then return nil end
        local result = get(self, context, slot, identity)
        if result and slot == "Head" and identity == "13404" then
            return setmetatable({tier = {label = "Low", quality = 1}, rank = 999}, {__index = result})
        end
        return result
    end
end

local function settle()
    H.settle()
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
end
ui:Open()
settle()
assert(ui:IsInspectorVisible() and ui.inspectorDocked, "The replay needs the docked inspector")
assert(ui.frame:GetWidth() == ui:GetResizeBounds(), "The replay needs the minimum window width")
assert(ui:GetSortDropdownText() == "Guide order")
assert(ui.stickyColumnHeader.columnLayout.stat_rank.label == "Guide rank")

local setBonus = "Soulforge 4- or 6-piece bonus"
local cases = {
    {"1:1", 12640, "BiS", {1, 128/255, 0}, "Single target"},
    {"1:2", 250599, "Near BiS", {163/255, 53/255, 238/255}, "Multiple targets"},
    {"1:3", 226976, "Great", {0, 112/255, 221/255}, setBonus},
    {"1:4", 252605, "Great", {0, 112/255, 221/255}},
    {"1:5", 13404, "Great", {0, 112/255, 221/255}, "When you need hit"},
    {"1:9", 12587, "Good", {30/255, 1, 0}},
    {"1:142", 12640, "Outfit piece", {.78, .81, .86}, nil, "6-set Soulforge"},
    {"1:158", 12640, "Outfit piece", {.78, .81, .86}, nil, "4-set Soulforge"},
}

local function includes(text, needle)
    assert(text:find(needle, 1, true), ("Missing %s in %s"):format(needle, text))
end
local function excludes(text, needle)
    assert(not text:find(needle, 1, true), ("Unexpected %s in %s"):format(needle, text))
end
local function byClaim(id)
    for index, entry in ipairs(ui.renderModel.entries) do
        if entry.data and entry.data.published_pick and entry.data.published_pick.id == id then return entry, index end
    end
    error("Missing guide row " .. id)
end
local function recommendation(id)
    for _, entry in ipairs(ui.renderModel.entries) do
        local row = entry.data
        for _, member in ipairs(row and row.published_claims or {}) do
            if member.id == id then
                local copy = {}
                for key, value in pairs(row) do copy[key] = value end
                copy.published_pick = member
                return copy
            end
        end
    end
    error("Missing original recommendation " .. id)
end
local function frameFor(entry)
    local scroll = ui.contentScroll
    scroll:SetVerticalScroll(math.min(entry.top, scroll:GetVerticalScrollRange()))
    settle()
    for _, frame in ipairs(ui.activeRenderFrames) do
        if frame:IsVisible() and frame.__bigBisBoundRenderEntry == entry then return frame end
    end
    error("Guide row failed to bind")
end
local function checkColor(label, expected)
    for index = 1, 3 do
        assert(math.abs(label.textColor[index] - expected[index]) < .001, "Incorrect guide grade color")
    end
end
local function hover(owner)
    owner:GetScript("OnEnter")(owner)
    settle()
    local text = H.tooltipText(GameTooltip)
    owner:GetScript("OnLeave")(owner)
    return text
end
local function checkHover(text, case)
    includes(text, case[3])
    for _, condition in ipairs({"Single target", "Multiple targets", setBonus, "When you need hit"}) do
        if condition == case[5] then includes(text, condition) else excludes(text, condition) end
    end
    excludes(text, "Build or rotation")
    excludes(text, "Set bonus")
    excludes(text, "of the top")
    excludes(text, "Guide rank #")
    excludes(text, "Great - Hit")
    if case[6] then includes(text, "Outfit · " .. case[6]) end
end

local previous = 0
for number = 1, 6 do
    local case = cases[number]
    local entry, index = byClaim(case[1])
    assert(index > previous and entry.data.item_id == case[2], "The author's item order changed")
    previous = index
    local frame = frameFor(entry)
    local grade = assert(frame.cells.stat_rank)
    assert(grade:GetText() == case[3] and grade.fullText == case[3])
    checkColor(grade, case[4])
    if case[2] == 12640 then
        checkColor(frame.nameText, {163/255, 53/255, 238/255})
        assert(#entry.data.published_claims >= 3)
    end
    assert(frame.subText:IsShown() == (case[5] ~= nil))
    if case[5] then assert(frame.subText:GetText() == case[5]) end
    H.expectBounded(grade, frame, "Guide rank")
    alt = false
    checkHover(hover(frame.cellHovers.stat_rank), case)
    alt = true
    local exact = hover(frame.iconButton)
    checkHover(exact, case)
    includes(exact, "Native: " .. entry.data.item_link)
    alt = false
end

-- A deferred callback must read the current recommendation even when the
-- owner and exact item link stay the same.
local ranked = byClaim("1:1").data
local outfit = recommendation("1:142")
local owner = CreateFrame("Frame", nil, UIParent)
owner.detailData = ranked
GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
GameTooltip:SetHyperlink(ranked.item_link)
GameTooltip:Show()
ui:AddLevelingGearTooltip(GameTooltip, ranked, "phase", false, true)
local stale = assert(GameTooltip.__bigBisGearAdvice)
owner.detailData = outfit
assert(not widgets:IsTooltipAdviceCurrent(GameTooltip, stale), "Same-item rebind retained the previous recommendation")
ui:AddLevelingGearTooltip(GameTooltip, outfit, "phase", false, true)
settle()
checkHover(H.tooltipText(GameTooltip), cases[7])
owner.detailData = recommendation("1:158")
ui:AddLevelingGearTooltip(GameTooltip, owner.detailData, "phase", false, true)
settle()
checkHover(H.tooltipText(GameTooltip), cases[8])
alt = true
widgets:RefreshTooltipSection(GameTooltip, true)
settle()
assert(GameTooltip:GetOwner() == owner, "The stationary tooltip changed its owner")
checkHover(H.tooltipText(GameTooltip), cases[8])
alt = false
GameTooltip:Hide()

local why, other
local showDetails = ui.CreateDetailsText
function ui:CreateDetailsText(parent, anchor, title, body, ...)
    if title == "Why this item" then why = body end
    return showDetails(self, parent, anchor, title, body, ...)
end
local showGroup = ui.CreateDetailsCollapsibleText
function ui:CreateDetailsCollapsibleText(parent, anchor, key, title, body, ...)
    if title == "Other guide recommendations" then other = body end
    return showGroup(self, parent, anchor, key, title, body, ...)
end
ui:HandleEntityGesture(ranked, "phase", "LeftButton")
settle()
includes(assert(why), "|cffff8000BiS|r")
includes(why, "Single target")
excludes(why, "Rank and calculation")
includes(assert(other), "Outfit piece")
includes(other, "4-set Soulforge")
includes(other, "6-set Soulforge")

assert(ui:OpenSlotComparison(outfit, "phase"))
settle()
local opening = assert(ui.slotComparison)
local choice
for _, row in ipairs(opening.rows) do if row.item_id == 12640 then choice = row; break end end
assert(choice and choice.published_pick.id == "1:142", "Compare discarded the selected outfit")
local displayed
for _, frame in ipairs(ui.comparisonActiveRows) do
    if frame:IsVisible() and frame.comparisonData == choice then displayed = frame; break end
end
assert(displayed and displayed.rankText.fullText == "Outfit piece", "Compare did not display the selected grade")
checkColor(displayed.rankText, cases[7][4])
checkHover(hover(displayed), cases[7])
alt = true
checkHover(hover(displayed.iconButton), cases[7])
alt = false
ui:ShowComparisonDetails(choice)
settle()
includes(why, "6-set Soulforge")
excludes(why, "Single target")
assert(ui:BackToSlotComparison())
ui:CloseSlotComparison()
settle()
assert(ui:OpenSlotComparison({slot = "Head"}, "phase"))
settle()
for _, row in ipairs(ui.slotComparison.rows) do
    if row.item_id == 12640 then
        assert(row.published_pick.id == "1:1", "Slot comparison did not use the authored item rank")
        choice = row
        break
    end
end
assert(choice.published_pick.id == "1:1")
if not scoreTest then
    assert(choice.baselineEligible and ui:SetComparisonReference(choice), "A compared item could not become the baseline")
    settle()
    assert(ui.slotComparison.selectedBaseline == choice, "The chosen baseline was discarded")
    assert(ui:GetRowKey({published_pick = choice.published_pick, slotKey = "Head", copyIdentity = "first"}, "comparison")
        ~= ui:GetRowKey({published_pick = choice.published_pick, slotKey = "Head", copyIdentity = "second"}, "comparison"),
        "The selection key collapsed distinct copies of a published item")
    ui:CloseSlotComparison()
    settle()
    ui:SetFilter("slots", {Ring = true})
    settle()
    local secondRing = recommendation("1:152")
    assert(ui:OpenSlotComparison(secondRing, "phase"))
    settle()
    assert(ui.slotComparison.reference.slotKey == "Finger1", "An outfit's second ring opened the first slot")
    local function ringClaim()
        for _, row in ipairs(ui.slotComparison.rows) do
            if row.item_id == secondRing.item_id then return assert(row.published_pick).id end
        end
        error("The ring was absent in Compare")
    end
    assert(ringClaim() == "1:152", "Compare discarded the second ring's selected outfit")
    ui:SetComparisonReference({slotKey = "Finger0"})
    settle()
    assert(ui.slotComparison.reference.slotKey == "Finger0" and ringClaim() == "1:107",
        "The second-ring outfit was used for the first ring")
    ui:CloseSlotComparison()
    settle()
end

-- A native item tooltip has no selected row. It uses the applicable ranked
-- claim even if the client cannot provide a modeled item.
local getTooltipItem = rating.GetTooltipItem
function rating:GetTooltipItem(id, ...)
    if id ~= 12640 then return getTooltipItem(self, id, ...) end
end
local native = CreateFrame("Frame", nil, UIParent)
GameTooltip:SetOwner(native, "ANCHOR_RIGHT")
GameTooltip:SetHyperlink("item:12640")
GameTooltip:Show()
addon:AddTooltipInfo(GameTooltip)
settle()
checkHover(H.tooltipText(GameTooltip), cases[1])
rating.GetTooltipItem = getTooltipItem
GameTooltip:Hide()

local worn = {[3] = 226969, [6] = 226971, [9] = 226970}
GetInventoryItemID = function(_, slot) return worn[slot] end
GetInventoryItemLink = function(_, slot) return worn[slot] and ("item:" .. worn[slot]) end
local function helmSwap(equipped, candidate)
    worn[1] = equipped
    local context = assert(rating:GetContext("Paladin", "Retribution", "PR", 60, ui:BuildOwnedItems()))
    local item = assert(rating:GetTooltipItem(candidate, "item:" .. candidate))
    return assert(rating:GetGuideSwap(context, item.facts, "Head", "Head", item.item_link))
end
for _, threshold in ipairs({4, 6}) do
    if threshold == 6 then worn[5], worn[7] = 226973, 226972 end
    local forge = helmSwap(12640, 226976)
    local situation = rating:GetPublishedSituations("Paladin", "Retribution", "PR", 226976, "item:226976", forge)
    assert(situation and situation.cue == "set-bonus")
    local ordinary = helmSwap(226976, 12640)
    local explanation = table.concat(widgets:SwapExplanationLines(ordinary, "equipped", true), "\n")
    includes(explanation, "Loses " .. threshold .. "-piece Soulforge Armor bonus")
    if threshold == 6 then excludes(explanation, "Loses 4-piece") end
end

local saved = addon:GetCharacterDB().guideComparisons
assert(saved and saved.version == 11, "The stored guide still uses the previous format")
saved.version = 10
assert(not rating:HasSavedViews(), "Presentation from the old format remained eligible")

-- Exercise the live editor, including a stale refresh and a real inspection.
if not scoreTest then
    ui:ClearFilters()
    settle()
    local input = ui.searchBox
    assert(input:IsVisible() and input.clearButton and input.Instructions)
    local resets, reset = 0, ui.ResetGuidePublication
    function ui:ResetGuidePublication(...)
        resets = resets + 1
        return reset(self, ...)
    end
    local function replace(text)
        input:HighlightText()
        input:Insert(text)
    end
    local function waitForSearch(text, cursor, selection)
        H.now = H.now + 0.13
        settle()
        assert(input:GetText() == text and input:HasFocus() and input:GetCursorPosition() == (cursor or #text)
            and input.selection == selection, "Refresh changed the draft editor state")
    end
    local function typeSlowly(text)
        input:SetFocus()
        input:HighlightText()
        local before, applied = resets, ui:GetFilters().search
        for count = 1, #text do
            local draft = text:sub(1, count)
            local key = text:sub(count, count)
            input:Insert(key)
            assert(resets == before and ui:GetFilters().search == applied, "An edit rebuilt the list before the search delay")
            if key == " " or count == #text then
                local query = ui:GetSearchQuery(draft)
                waitForSearch(draft)
                assert(resets == before + (query ~= applied and 1 or 0), "The editor did not apply exactly one query")
                before, applied = resets, query
            end
        end
    end
    local function findItem(id)
        local found
        ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
            local item = entry.data
            if item and item.item_id == id then
                assert(not found, "Search returned the same gear item twice")
                found = item
            end
        end)
        return found
    end
    typeSlowly("Eye of Rend")
    assert(findItem(12587))
    input:SetCursorPosition(8)
    input:HighlightText(7, 11)
    input:Insert("Rned")
    input:SetCursorPosition(8)
    input:HighlightText(7, 11)
    local selected = input.selection
    waitForSearch("Eye of Rned", 8, selected)
    input:Insert("Rend")
    waitForSearch("Eye of Rend", 11)
    input:GetScript("OnEnterPressed")(input)
    assert(not input:HasFocus() and input:GetText() == "Eye of Rend")
    typeSlowly("Mark of Fordring")
    assert(findItem(15411))
    input:GetScript("OnEscapePressed")(input)
    settle()
    assert(input:GetText() == "" and not input:HasFocus())

    typeSlowly("Warchief Rend Blackhand")
    local eye = assert(findItem(12587))
    local routeFields
    local createFields = ui.CreateDetailsFields
    function ui:CreateDetailsFields(parent, anchor, title, fields, ...)
        if title == "How to get it" then routeFields = fields end
        return createFields(self, parent, anchor, title, fields, ...)
    end
    ui:ShowInspectorFor(12587, eye, "phase")
    settle()
    local body = {}
    for _, field in ipairs(assert(routeFields)) do body[#body + 1] = field.value end
    body = table.concat(body, "\n")
    local _, boss = body:gsub("Warchief Rend Blackhand", "")
    local _, zone = body:gsub("Upper Blackrock Spire", "")
    assert(boss == 1 and zone == 1, "Eye of Rend route repeats or omits the boss or dungeon")

    for _, example in ipairs({
        {13404, 10516, "The Unforgiven", "Stratholme", "The Unforgiven"},
        {11726, 9027, "Gorosh the Dervish", "Blackrock Depths", "Blackrock Depths"},
        {23125, 14684, "Balzaphon", "Stratholme", "Balzaphon"},
    }) do
        local id, npc, name, location, search = unpack(example)
        typeSlowly(search)
        local item = assert(findItem(id), "A supported acquisition search did not find " .. id)
        local route, access = ui:GetSelectedAcquisitionRoute(item)
        assert(route and route.source.type == "drop" and route.source.entity_id == npc)
        assert(access.status == "unknown", "Archived route availability must remain qualified")
        local ordinary, where = ui:GetSourceNextStep(item)
        assert(ordinary == "Drops from " .. name and where == location)
        routeFields = nil
        ui:ShowInspectorFor(id, item, "phase")
        settle()
        local fields = {}
        for _, field in ipairs(assert(routeFields)) do fields[field.label] = field.value end
        assert(fields.Source == ordinary and fields["Where to go"] == where and fields["Source evidence"])
    end

    input:SetFocus()
    replace("|cff0070dd|Hitem:12587|h[Eye of Rend]|h|r")
    waitForSearch(input:GetText())
    assert(findItem(12587))
    replace("Eye of Rend")
    input:Backspace()
    input:Insert("d")
    waitForSearch("Eye of Rend")
    assert(findItem(12587))
    replace("Mark of ")
    ui:SetContentMode("leveling")
    ui:SetTab("Gear Guide")
    settle()
    assert(input:GetText() == "", "A queued BiS search replaced the Gear Guide's search")
    typeSlowly("Eye of Rend")
    assert(findItem(12587), "Gear Guide did not match the multiword item name")
    typeSlowly("Mark of Fordring")
    assert(findItem(15411), "Gear Guide did not match the quest reward name")
    typeSlowly("Warchief Rend Blackhand")
    local target = ui.currentWorkspaceTarget
    assert(target.request.done and target.search.text == "Warchief Rend Blackhand" and not target.search.job)
    assert(not findItem(12587), "The level-59 Gear Guide offered the level-60 boss route")
    ui:SetContentMode("endgame")
    ui:SetTab("By Slot")
    settle()
    assert(input:GetText() == "Mark of ", "Returning to BiS List lost the in-progress text")
    input:SetFocus()
    input:SetCursorPosition(#input:GetText())
    local before = resets
    local owner = CreateFrame("Frame", nil, UIParent)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:12587"); GameTooltip:Show()
    input:Insert("Fordring")
    ui:SelectGrouping("collapse"); ui:SelectGrouping("expand")
    assert(resets == before and input:HasFocus() and input:GetCursorPosition() == #"Mark of Fordring")
    waitForSearch("Mark of Fordring")
    assert(findItem(15411) and resets == before + 1)
    GameTooltip:Hide()
    typeSlowly("Mark of Fordring")
    local cleared
    for _, chip in ipairs(ui:GetActiveFilterChips()) do
        if chip.label:find("Mark of Fordring", 1, true) then chip.clear(); cleared = true; break end
    end
    assert(cleared and input:GetText() == "")
    typeSlowly("Eye of Rend")
    input.clearButton:Click()
    assert(input:GetText() == "")
    typeSlowly("Eye of Rend")
    ui:ClearFilters()
    assert(input:GetText() == "")
    ui:SetFilter("sourceTypes", {drop = true})
    settle()
    assert(findItem(12587) and not findItem(15411), "The source filter selected the wrong route")
    ui:ClearFilters()
    settle()
    local shoulders = assert(findItem(226969))
    local acquisition = assert(ui:GetSelectedAcquisitionRoute(shoulders))
    assert(acquisition.source.quest_id == 84182 and acquisition.source.quest_steps[2].quest_id == 8954)
    local questState = ui.GetAcquisitionQuestState
    function ui:GetAcquisitionQuestState(id)
        if id == 84182 then return "Completed" end
        return questState(self, id)
    end
    ui.currentAccessEvaluationCache = nil
    acquisition = assert(ui:GetSelectedAcquisitionRoute(shoulders))
    assert(acquisition.source.type == "vendor" and acquisition.source.entity_name == "Deliana")
    ui.GetAcquisitionQuestState = questState
    ui:Close()
    settle()
    assert(not rating.workScheduled and not ui:IsWindowRequested(), "Closing the BiS List left work active")
end

local function sampleOption(kind, name, zone, attributes)
    local source = {type = kind, entity_name = name, zone = zone}
    for key, value in pairs(attributes or {}) do source[key] = value end
    return {source_type = kind, source = source, zone = zone, vendor_label = name,
        cost_summary = source.cost_summary, acquisition_phase = "PR", acquisitionPhaseIndex = 1}
end
for _, sample in ipairs({
    {"drop", "Dungeon boss", "Dungeon", "Drops from Dungeon boss"},
    {"world_drop", nil, "Continent", "World drop"},
    {"container", "Reward chest", "Dungeon", "Open Reward chest"},
    {"quest", "Reward quest", "Town", "Quest reward · Reward quest"},
    {"vendor", "Vendor", "Town", "Buy from Vendor · 3 Gold", {cost_summary = "3 Gold"}},
    {"pvp", "Quartermaster", "City", "Buy from Quartermaster"},
    {"token_turnin", "Token keeper", "City", "Turn in to Token keeper"},
    {"trade", "Auction House", nil, "Check Auction House"},
    {"crafted", "Forged item", "Plans: Forged Item", "Have it crafted · Blacksmithing 250",
        {profession = "Blacksmithing", recipe_skill = 250, recipe_name = "Plans: Forged Item"}},
    {"unknown", "Named source", "Area", "Guide lists Named source", {guide_reported = true, guide_text = "Named source in Area"}},
}) do
    local kind, name, zone, action, fields = unpack(sample, 1, 5)
    local option = sampleOption(kind, name, zone, fields)
    local text, where = ui:DescribeAcquisitionRoute({}, option)
    assert(text == action and where == zone, "Unexpected wording for " .. kind)
    assert(ui:GetAcquisitionRouteFields({}, option)[1].value == text)
end
local partial = sampleOption("unknown", "Named source", "Area", {guide_reported = true, guide_text = "Named source in Area"})
local gateRow = {class = "Paladin", item_id = 13404, published_pick = true, access_options = {partial}}
local function scoped(filters) return addon:GetRowAcquisitionDisplay(gateRow, filters, "PR", false, true).option end
assert(scoped({faction = "Alliance", zone = "Area"}) == partial)
assert(scoped({faction = "Alliance", sourceTypes = {unknown = true}}) == partial)
assert(not scoped({faction = "Alliance", sourceTypes = {drop = true}}))
partial.source.side = "Horde"
assert(not scoped({faction = "Alliance"}))
partial.source.side, partial.source.available_until_phase = "Both", "PR"
assert(not scoped({faction = "Alliance"}))
partial.source.available_until_phase, partial.source.zone = nil, "Molten Core"
assert(not scoped({faction = "Alliance"}))
assert(#H.errors == 0, table.concat(H.errors, "\n"))
print(("Verified guide ranks, exact hovers, inspector and Compare in %s density (%s)"):format(density, scoreTest or "normal"))
