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
    {"1:1", 12640, "BiS", {1, .82, .32}, "Single target"},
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
for _, case in ipairs(cases) do
    local entry, index = byClaim(case[1])
    assert(index > previous and entry.data.item_id == case[2], "The author's item order changed")
    previous = index
    local frame = frameFor(entry)
    local grade = assert(frame.cells.stat_rank)
    assert(grade:GetText() == case[3] and grade.fullText == case[3])
    checkColor(grade, case[4])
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
local outfit = byClaim("1:142").data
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
alt = true
widgets:RefreshTooltipSection(GameTooltip, true)
settle()
assert(GameTooltip:GetOwner() == owner, "The stationary tooltip changed its owner")
checkHover(H.tooltipText(GameTooltip), cases[7])
alt = false
GameTooltip:Hide()

local why
local showDetails = ui.CreateDetailsText
function ui:CreateDetailsText(parent, anchor, title, body, ...)
    if title == "Why this item" then why = body end
    return showDetails(self, parent, anchor, title, body, ...)
end
ui:HandleEntityGesture(ranked, "phase", "LeftButton")
settle()
includes(assert(why), "|cffffd152BiS|r")
includes(why, "Single target")
excludes(why, "Rank and calculation")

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
includes(why, "Outfit · 6-set Soulforge")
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
    local secondRing = byClaim("1:152").data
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
assert(#H.errors == 0, table.concat(H.errors, "\n"))
print(("Verified guide ranks, exact hovers, inspector and Compare in %s density (%s)"):format(density, scoreTest or "normal"))
