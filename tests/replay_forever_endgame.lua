-- Exercise both entry points, comparisons and Back with the addon frames.
-- Pass 58 or 60 to evaluate the same recorded equipment at either level.
local H = dofile("tests/lua_ui_harness.lua")
local recorded = dofile("tests/fixtures/forever_ret59_gear.lua")
local level, focused = assert(tonumber(arg[1])), arg[2] == "filtered-compare"
local clientSearch, clientBuild = arg[3], arg[4]
if clientBuild then
    GetBuildInfo = function() return "1.60.1", clientBuild, nil, 16001 end
end
if clientSearch and clientSearch ~= "-" then
    dofile(clientSearch)
    local createFrame = CreateFrame
    CreateFrame = function(kind, name, parent, template, ...)
        local frame = createFrame(kind, name, parent, template, ...)
        if template == "SearchBoxTemplate" then
            frame.searchIcon = frame:CreateTexture()
            frame:SetScript("OnEditFocusGained", SearchBoxTemplate_OnEditFocusGained)
            frame:SetScript("OnEditFocusLost", SearchBoxTemplate_OnEditFocusLost)
            frame:SetScript("OnTextChanged", SearchBoxTemplate_OnTextChanged)
            frame:SetScript("OnEnterPressed", EditBox_ClearFocus)
        end
        return frame
    end
end
UnitLevel = function() return level end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
GetInventoryItemID = function(_, slot) return recorded.equipment[slot] and recorded.equipment[slot].id end
GetInventoryItemLink = function(_, slot) return recorded.equipment[slot] and recorded.equipment[slot].link end
local ui = H.load("forever", true)
local addon, rating = BigBiSList, BigBiSList.ForeverGearRating
addon.DetectPlayerSpec = function() return "Retribution" end
local function settle()
    H.settle()
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
end

local function choose(dropdown, wanted)
    local add, selected = UIDropDownMenu_AddButton, nil
    UIDropDownMenu_AddButton = function(info)
        if info.value == wanted and not info.disabled then selected = info.func end
        return add(info)
    end
    assert(dropdown:IsVisible())
    dropdown.clickCover:Click()
    UIDropDownMenu_AddButton = add
    assert(selected, "Comparison menu is missing " .. wanted)()
    settle()
end
local state = addon:GetCharacterDB().selection
-- This archived route includes packaged alternatives.
addon:GetCharacterDB().recommendationSources = {PR="combined"}
state.class, state.spec, state.phase, state.tab, state.mode = "Paladin", "Retribution", "PR", "By Slot", "endgame"
ui:GetFilters("By Slot").slots = {Head = true}
ui:Open()
settle()
ui:SetContentMode("endgame")
ui:SetTab("By Slot")
settle()
local function headEntries(catalogSearch)
    local picks, header = {}, nil
    local published = {}
    for _, entry in ipairs(ui.renderModel.entries) do
        assert(not entry.equippedComparison, "worn gear injected into shortlist")
        if entry.compareSlot == "Head" then header = entry end
        if entry.kind == "row" then
            local row = entry.data
            assert(row.slot == "Head")
            local claim = row.published_pick
            if not catalogSearch then assert(row.slotRank and row.purposeLabel == "Damage") end
            if claim then
                assert(not published[claim.id], "duplicate authored occurrence")
                assert(row.item_id == claim.item and row.rank_label == claim.grade)
                published[claim.id] = true
            elseif not catalogSearch then
                assert(row.stat_rank.tier.quality >= 1)
            else
                assert(not row.guide_bis, "A catalog result acquired a published grade")
            end
            picks[row.stat_identity] = picks[row.stat_identity] or row
        end
    end
    return picks, assert(header, "missing Head comparison entry point")
end
local picks, header = headEntries()
local function visibleFrame(entry)
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        if frame.__bigBisBoundRenderEntry == entry then return frame end
    end
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        if frame.compareSlot == entry.compareSlot and frame:IsVisible() then return frame end
    end
end
local heading = assert(visibleFrame(header), "Head heading not bound")
-- The candidate comes from the local shortlist even when another addon has
-- populated a global of the same name.
local priorRanked = _G.ranked
_G.ranked = {published_pick={source="unrelated", id=-1}}
heading.compareButton:Click()
settle()
_G.ranked = priorRanked
local comparison = assert(ui.slotComparison)
assert(comparison.compact and comparison.ownership == "recommended" and comparison.sort == "comparison")
assert(comparison.reference.item_id == 22223, "wrong worn Head baseline")
assert(comparison.purposeLabel == "Damage" and #comparison.pinned == 0)
assert(ui.comparisonScope.fullText:find(level == 58 and "estimate" or "Level 60", 1, true))
local checked = 0
for _, row in ipairs(comparison.rows) do
    local pick = row.published_pick
    if pick and row.stat_identity == pick.identity then
        local claim = row.bestUse and row.bestUse.published_pick
        assert(claim and claim.source == pick.source and claim.id == pick.id and claim.identity == pick.identity,
            "Compare lost its selected Guide source for " .. row.item_id)
        checked = checked + 1
    end
end
assert(checked > 0, "No published comparison claim was exercised")
local counts = {recommended = #comparison.rows}
local function deltaOrder()
    local prev, tail = math.huge, false
    for _, entry in ipairs(comparison.entries) do
        local swap = entry.data and entry.data.stat_swap
        local delta = swap and not swap.conditional and swap.basis == comparison.swapBasis and swap.delta
        if delta then assert(not tail and delta <= prev, "signed deltas out of order"); prev = delta
        else tail = true end
    end
end
deltaOrder()
choose(ui.comparisonOwnership, "all")
counts.all = #comparison.rows
local turban
for _, row in ipairs(comparison.rows) do if row.item_id == 22267 then turban = row end end
assert(turban and counts.all >= counts.recommended, "missing full-pool Head candidate")
assert(turban.stat_rank.tier and turban.stat_rank.tier.label == "Modest" and turban.stat_swap and turban.stat_swap.delta,
    "wrong rating or missing change for Spellweaver's Turban (22267)")
local selectable = turban
deltaOrder()
choose(ui.comparisonSort, "stat_rank")
assert(ui.comparisonSort.dropdownText == "Sort: Guide order")
local previousPick, previousShortlist, previousName = 0, nil, nil
for _, entry in ipairs(comparison.entries) do
    local row = entry.data
    if row.published_pick then
        assert(not previousShortlist and not previousName and row.published_pick.order >= previousPick,
            "Guide picks lost their authored order")
        previousPick = row.published_pick.order
    elseif row.slotRank then
        assert(not previousName and (not previousShortlist or row.slotRank >= previousShortlist),
            "Ranked alternatives lost their shortlist order")
        previousShortlist = row.slotRank
    else
        local name = row.name:lower()
        assert(not previousName or name >= previousName, "Unlisted alternatives lost their alphabetical order")
        previousName = name
    end
end
ui:ShowComparisonDetails(turban)
assert(ui.selectedItemData == turban and ui.selectedItemId == turban.item_id)
assert(ui:BackToSlotComparison())
ui:SetComparisonReference(selectable)
settle()
assert(comparison.selectedBaseline == selectable)
local displaced
for _, row in ipairs(comparison.rows) do
    if row.item_id == 22223 and row.owned_state == "equipped" then displaced = row end
end
assert(displaced and displaced.stat_swap and displaced.stat_swap.delta < 0, "displaced worn copy lost its comparison")
ui:SetComparisonReference(comparison.contexts[1])
settle()
choose(ui.comparisonOwnership, "owned")
for _, row in ipairs(comparison.rows) do assert(row.owned, "missing item in owned scope") end
ui:CloseSlotComparison()
settle()
local first
for _, row in pairs(picks) do if not first or row.slotRank < first.slotRank then first = row end end
assert(first)
ui:HandleEntityGesture(first, "phase", "LeftButton")
settle()
assert(ui.selectedItemId == first.item_id and ui.selectedItemData.stat_identity == first.stat_identity)
local selected, scroll = ui.selectedRowKey, ui.contentScroll:GetVerticalScroll()
ui.detailsCompareButton:Click()
settle()
assert(ui.slotComparison.compact and ui.slotComparison.candidateSlot == "Head")
for _, density in ipairs({"compact", "comfortable"}) do
    addon:GetAccountDB().profile.window.density = density
    for _, width in ipairs({620, 1160}) do
        ui.frame:SetSize(width, 650)
        settle()
        local cols = ui.comparisonColumns
        assert(cols.evidence.x >= cols.item.x + cols.item.width)
        assert(cols.rank.x >= cols.evidence.x + cols.evidence.width)
        assert(cols.action.x + cols.action.width <= cols.width)
        assert(cols.source.stacked == (cols.width < 660))
    end
end
ui:CloseSlotComparison()
settle()
assert(ui.selectedRowKey == selected and ui:GetFilters().slots.Head)
assert(math.abs(ui.contentScroll:GetVerticalScroll() - scroll) < 1)
local function submitSearch(text)
    local input = ui.searchBox
    assert(input:IsVisible() and input:IsEnabled())
    input:SetFocus()
    local gained = input:GetScript("OnEditFocusGained")
    if gained then gained(input) end
    input:SetText(text)
    input:GetScript("OnTextChanged")(input, true)
    input:GetScript("OnEnterPressed")(input)
    local lost = input:GetScript("OnEditFocusLost")
    if lost then lost(input) end
    settle()
    assert(ui:GetFilters("By Slot").search == text, "The search control did not commit the draft")
end
local noMatch, emptyPublications = "no-such-head-item-zz", 0
local publishPage = ui.PublishGuidePage
function ui:PublishGuidePage(page)
    local prior = self.renderModelSerial
    publishPage(self, page)
    local model = self.renderModel
    if prior == self.renderModelSerial or not model or not model.endgameDisplay
        or model.endgameDisplay.search ~= noMatch or model.rowCount ~= 0 then return end
    emptyPublications = emptyPublications + 1
    local compare
    for _, entry in ipairs(model.entries) do
        if entry.compareSlot == "Head" and entry.openComparison then compare = visibleFrame(entry); break end
    end
    assert(model.columnMode == "phase" and self.stickyHeaderMode == "phase" and compare and compare:IsVisible(),
        "An empty Head search publication lost its available Compare control")
end
submitSearch(noMatch)
local empty, emptyHeader = headEntries()
assert(not next(empty) and emptyPublications > 0, "The exact empty Head search was never published")
assert(visibleFrame(emptyHeader)).compareButton:Click()
settle()
assert(ui.slotComparison.candidateSlot == "Head" and #ui.slotComparison.rows > 0,
    "The filtered shortlist lost its Head comparison peers")
if focused then
    print("empty-head-compare", level, clientBuild or "default", emptyPublications, #ui.slotComparison.rows)
    return
end
if level == 60 then
    choose(ui.comparisonSpec, "Protection")
    assert(ui.slotComparison.purposeLabel == "Survivability")
    choose(ui.comparisonPurpose, "threat")
    assert(ui.slotComparison.purposeLabel == "Threat")
    choose(ui.comparisonSpec, "Retribution")
    assert(ui.slotComparison.purposeLabel == "Damage")
    choose(ui.comparisonSpec, "Protection")
    assert(ui.slotComparison.purposeLabel == "Threat", "selected purpose was lost across specs")
end
ui:CloseSlotComparison(); settle()
submitSearch("Spellweaver's Turban")
local filtered = assert(headEntries(true)["22267"])
ui:HandleEntityGesture(filtered, "phase", "LeftButton"); settle()
ui.detailsCompareButton:Click(); settle()
assert(ui.slotComparison.focusKey == filtered.stat_identity and ui.slotComparison.focusApplied)
assert(#ui.slotComparison.entries > 1, "the search match lost its comparison peers")
ui:CloseSlotComparison(); settle()
assert(ui.selectedItemId == 22267 and ui:GetFilters().search == "Spellweaver's Turban")
submitSearch("")
local _, expanded = headEntries()
assert(visibleFrame(expanded)):Click(); settle()
local _, collapsed = headEntries()
assert(collapsed.collapsed)
assert(not ui.slotComparison)
visibleFrame(collapsed).compareButton:Click(); settle()
ui:CloseSlotComparison(); settle()
local _, returned = headEntries()
assert(returned.collapsed, "Back expanded the collapsed slot")
visibleFrame(returned):Click(); settle()
local worn = recorded.equipment[1]
recorded.equipment[1] = {id=22267, link="item:22267"}
ui:Invalidate("ownership", "equipment-swap"); ui:Refresh(); settle()
local qualified = assert(headEntries()["22267"], "qualifying equipped item disappeared")
assert(ui:GetRowOwnershipState(qualified) == "equipped")
recorded.equipment[1] = worn
if level == 60 then
    local ring = recorded.bags[0][6]
    assert(ring.id == 274642)
    local held = {ring, ring}
    C_Container = {
        GetContainerNumSlots = function(bag) return bag == 0 and #held or 0 end,
        GetContainerItemID = function(bag, slot) return bag == 0 and held[slot] and held[slot].id or nil end,
        GetContainerItemLink = function(bag, slot) return bag == 0 and held[slot] and held[slot].link or nil end,
    }
    ItemLocation = {CreateFromBagAndSlot = function(_, bag, slot) return {bag=bag, slot=slot} end}
    C_Item = C_Item or {}
    C_Item.GetItemGUID = function(location) return "ring-copy-" .. location.slot end
    ui:Invalidate("ownership", "bags-changed"); ui:Refresh(); settle()
    assert(ui:OpenSlotComparison({slot="Ring", slotKey="Finger0"}, "gear")); settle()
    ui:SetComparisonOwnership("owned"); settle()
    local copies, peer = {}, nil
    for _, row in ipairs(ui.slotComparison.rows) do
        if row.item_id == ring.id then copies[#copies+1] = row end
        if row.item_link == recorded.equipment[12].link then peer = row end
    end
    assert(#copies == 2 and copies[1].copyIdentity ~= copies[2].copyIdentity)
    assert(copies[1].item_link == copies[2].item_link and copies[1].stat_swap.delta == copies[2].stat_swap.delta)
    assert(ui.slotComparison.contexts[2].item_link == recorded.equipment[12].link)
    assert(not peer or not peer.baselineEligible and not peer.stat_swap, "the worn partner was reused in both slots")
    assert(ui:SetComparisonReference(copies[2])); settle()
    local baseline, other
    for _, row in ipairs(ui.slotComparison.rows) do
        if row.copyIdentity == copies[2].copyIdentity then baseline = row end
        if row.copyIdentity == copies[1].copyIdentity then other = row end
    end
    assert(baseline.is_reference and not other.is_reference)
    held[1], held[2] = nil, nil
    ui:Invalidate("ownership", "bags-changed"); ui:Refresh(); settle()
    assert(not ui.slotComparison.selectedBaseline and ui.slotComparison.reference.item_id == recorded.equipment[11].id,
        "the removed physical baseline survived")
    local inventoryId, inventoryLink = GetInventoryItemID, GetInventoryItemLink
    GetInventoryItemID = function(unit, slot)
        if slot == 11 then error("unreadable equipped ring") end
        return inventoryId(unit, slot)
    end
    GetInventoryItemLink = function(unit, slot) if slot ~= 11 then return inventoryLink(unit, slot) end end
    held[1] = ring
    ui:Invalidate("ownership", "equipment-swap"); ui:Refresh(); settle()
    assert(ui.comparisonReference.dropdownText:find("Item data unavailable", 1, true))
    local alternate
    for _, row in ipairs(ui.slotComparison.rows) do if row.item_id == ring.id then alternate = row end end
    assert(alternate and (not alternate.stat_swap or alternate.stat_swap.delta == nil), "unreadable worn ring received a delta")
    assert(ui:SetComparisonReference(alternate)); settle()
    assert(ui.slotComparison.selectedBaseline and ui.comparisonReference.dropdownText:find(ring.link:match("|h%[(.-)%]|h"), 1, true))
end
print(string.format("Ret %d Head: %d recommended, %d candidates; Foreman 22223 vs %s %s; both entry points and Back passed",
    level, counts.recommended, counts.all, turban.name, turban.stat_swap and rating:EstimateSwapPoints(turban.stat_swap.delta) or "unavailable"))
