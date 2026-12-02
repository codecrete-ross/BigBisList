-- Export rows from the real BiS List after its cold and saved-page paths.
local H = dofile("tests/lua_ui_harness.lua")
local packaged = false
for line in io.lines("BigBiSList_Camelot.toc") do
    if line:match("^PublishedGearForever%.lua%s*$") then packaged = true; break end
end
assert(packaged, "Forever TOC omits the published picks")
local cases = dofile(assert(arg[1]))
local output = assert(io.open(assert(arg[2]), "w"))
local faction = assert(arg[3])
local race = faction == "Alliance" and "Human" or "Orc"
local activeClass, activeSpec = "Hunter", "Beast mastery"
UnitGUID = function() return "Player-1-PublishedBiS" end
UnitLevel = function() return 60 end
UnitClass = function() return activeClass, activeClass:upper() end
UnitClassBase = function() return activeClass:upper() end
UnitRace = function() return race, race, faction == "Alliance" and 1 or 2 end
UnitFactionGroup = function() return faction end
GetBuildInfo = function() return "1.60.1", "71139", "2026-11-30", 16001 end
local ui = H.load("forever", true)
local addon, rating = BigBiSList, BigBiSList.ForeverGearRating
local widgets = addon.Widgets
GetItemQualityColor = nil
addon.DetectPlayerSpec = function() return activeSpec end
local mutation = arg[4]
local gear = BigBiSListData.published_gear.profiles
if mutation == "remove" then
    for index, claim in ipairs(gear.Mage.Arcane.PR.Trinket) do
        if claim.item == 13968 and claim.kind == "ranked" then
            table.remove(gear.Mage.Arcane.PR.Trinket, index)
            break
        end
    end
elseif mutation == "same-name" then
    for _, claim in ipairs(gear.Rogue.Combat.PR.Head) do
        if claim.item == 226829 and claim.kind == "ranked" then
            claim.item, claim.identity, claim.link = 22005, "22005", "item:22005"
            break
        end
    end
elseif mutation == "situation" then
    local getRows = addon.GetPhaseRows
    function addon:GetPhaseRows(class, spec, phase, filters)
        local groups = getRows(self, class, spec, phase, filters)
        if class == "Hunter" and spec == "Beast mastery" and filters.situation == "multiple-targets" then
            for _, group in ipairs(groups) do
                for index = #group.items, 1, -1 do
                    local row = group.items[index]
                    if row.item_id == 19107 and row.published_pick and row.published_pick.kind == "ranked" then
                        table.remove(group.items, index)
                    end
                end
            end
        end
        return groups
    end
elseif mutation == "planner" then
    for _, claims in pairs(gear.Druid.Balance.PR) do
        for index = #claims, 1, -1 do
            if claims[index].kind == "planner" then table.remove(claims, index) end
        end
    end
elseif mutation == "outfit-condition" then
    for _, claim in ipairs(gear.Paladin.Retribution.PR.Head) do
        if claim.id == "1:142" then claim.situations = {"set-bonus"} end
    end
    local situations = rating.GetPublishedSituations
    function rating:GetPublishedSituations(class, spec, phase, item, link, result, recommendation, slot, position)
        if recommendation and recommendation.id == "1:1" and item == 12640 then recommendation = nil end
        return situations(self, class, spec, phase, item, link, result, recommendation, slot, position)
    end
elseif mutation == "removed-source" then
    local item = assert(addon:GetItemData(12587))
    item.sources, item.primary_source, item.source_summary = {}, nil, nil
    BigBiSListData.published_gear.acquisition["12587"] = nil
elseif mutation == "lost-location" or mutation == "lost-dungeon-wing" then
    local describe = ui.DescribeAcquisitionRoute
    function ui:DescribeAcquisitionRoute(row, option, access)
        local action, location = describe(self, row, option, access)
        local source = option and option.source
        if mutation == "lost-location" and row.item_id == 11726 and source and source.entity_id == 9027 then
            location = nil
        elseif mutation == "lost-dungeon-wing" and row.item_id == 18718 and source and source.entity_id == 10813 and location then
            location = location:gsub(" %(Live side%)", "")
        end
        return action, location
    end
elseif mutation == "lost-partial" then
    BigBiSListData.published_gear.acquisition["23197"] = nil
elseif mutation == "lost-outfit-route" then
    BigBiSListData.published_gear.acquisition["12654"] = nil
elseif mutation == "conditional-grade" then
    for _, claim in ipairs(gear.Mage.Fire.PR.Trinket) do
        if claim.item == 12930 and claim.guide_rank == "BiS" then
            claim.guide_rank, claim.guide_rank_tone = "Good", "good"
        end
    end
elseif mutation == "duplicate" or mutation == "merge-variants" then
    local getRows = addon.GetPhaseRows
    function addon:GetPhaseRows(...)
        local groups = getRows(self, ...)
        for _, group in ipairs(groups) do
            if mutation == "duplicate" then
                for _, row in ipairs(group.items) do
                    if row.item_id == 12640 and row.published_pick then
                        group.items[#group.items + 1] = row
                        return groups
                    end
                end
            else
                local seen
                for index = #group.items, 1, -1 do
                    local row = group.items[index]
                    if row.item_id == 13258 and row.published_pick then
                        if seen then table.remove(group.items, index) else seen = true end
                    end
                end
            end
        end
        return groups
    end
end
local restored, getSaved = 0, rating.GetSavedPreparedPage
function rating:GetSavedPreparedPage(...)
    local page, inputs = getSaved(self, ...)
    if page and page.endgame then restored = restored + 1 end
    return page, inputs
end

-- Exercise the bound rank-cell callback with scoring unavailable. Published
-- evidence must be complete even for an item the model cannot compare.
local probing
local gearView = ui.GetLevelingGearView
function ui:GetLevelingGearView(...)
    if not probing then return gearView(self, ...) end
end
local situationIcons = {}
for id, definition in pairs(BigBiSListData.published_gear.situations) do
    situationIcons[definition.icon] = id
end

local function observeHover(frame)
    local owner = assert(frame.cellHovers.stat_rank)
    probing = true
    owner:GetScript("OnEnter")(owner)
    local section = assert(GameTooltip.__bigBisSection, "The rank cell did not publish guide evidence")
    assert(section:IsShown(), "The rank cell tooltip's guide evidence is hidden")
    local shown = {}
    for index = 3, #section.lines do
        local line = section.lines[index]
        local row = assert(section.rows[index])
        assert(row:IsShown(), "A guide rank or condition is hidden")
        local label = row:GetText():gsub("^ +", "")
        if line.style and line.style.kind == "situation" then
            label = assert(situationIcons[line.style.icon], "Unknown situation icon") .. "=" .. label
        end
        shown[#shown + 1] = label
    end
    owner:GetScript("OnLeave")(owner)
    probing = false
    return table.concat(shown, "\031")
end

local function settle()
    H.settle()
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    assert(ui.renderModel and ui.renderModel.endgame and ui.renderModel.complete, "BiS List never finished")
end

local function acquisitionEvidence(row, option, access, class, phase)
    local source = option and option.source or {}
    local function entityId(facts) return facts.quest_id or facts.spell_id or facts.entity_id or "" end
    local function record(part)
        local fields = {}
        for _, field in ipairs(ui:GetAcquisitionRouteFields(row, part, part == option and access or nil)) do
            fields[#fields + 1] = field.value
        end
        return table.concat(fields, " / "):gsub("[\t\n\r]", " ")
    end
    local alternatives, unavailable, available = {}, {}, {}
    for _, evaluation in ipairs(access.options or {}) do
        available[evaluation.option] = true
        if evaluation.option ~= option then alternatives[#alternatives + 1] = record(evaluation.option) end
    end
    for _, candidate in ipairs(addon:GetRowAccessOptions(row) or {}) do
        if not available[candidate] then
            local facts = candidate.source or {}
            local reason = "outside the current source context"
            if not addon:AccessOptionMatchesCharacter(candidate, {faction=faction, race=race, class=class}) then
                reason = (facts.side == "Alliance" or facts.side == "Horde") and facts.side ~= faction
                    and "other faction" or "class, race or dependency eligibility"
            elseif not addon:IsAccessOptionPhaseAvailable(candidate, addon:GetAvailabilityPhaseIndex(phase)) then
                reason = "outside the current phase"
            elseif phase == "PR" and candidate.source_type ~= "unknown"
                and not addon:IsPreRaidAccessOption(candidate, addon:GetAvailabilityPhaseIndex(phase)) then
                reason = "outside Pre-Raid"
            end
            unavailable[#unavailable + 1] = table.concat({facts.type or "", entityId(facts), facts.entity_name or "",
                candidate.zone or "", facts.side or "", facts.available_from_phase or "", facts.available_until_phase or "",
                reason}, "\030")
        end
    end
    return {record(option), table.concat(alternatives, "\031"), table.concat(unavailable, "\031"), access.status or "",
        source.entity_name or "", option and option.zone or "", source.profession or "", source.recipe_name or "",
        source.guide_reported and "yes" or "", source.guide_text or ""}
end

local function exported(case, stage, situation, selectedSlot)
    local class, spec, phase = unpack(case)
    local model, scroll = ui.renderModel, ui.contentScroll
    local originalOffset, limit, height = scroll:GetVerticalScroll(), scroll:GetVerticalScrollRange(), scroll:GetHeight()
    local observed = {}
    local function capture(offset)
        scroll:SetVerticalScroll(offset)
        if ui.guideDisplay and ui.guideDisplay.fill then H.settle() end
        for _, frame in ipairs(ui.activeRenderFrames) do
            local entry, row = frame.__bigBisBoundRenderEntry, frame.boundData
            if entry and entry.kind == "row" and row and row.published_pick and frame:IsVisible()
                and entry.bottom > offset and entry.top < offset + height then
                assert(ui:IsCurrentRenderFrame(frame), "An obsolete BiS row was visible")
                local button, grade = frame.iconButton, frame.cells.stat_rank
                assert(button.itemId == row.item_id and button.itemLink == row.item_link,
                    "The visible item button disagrees with its published item")
                if not observed[entry] then
                    assert(grade and grade:IsVisible(), "The guide rank was missing on a visible item")
                    local r, g, b = unpack(grade.textColor)
                    local route = frame.cells.acquisition
                    local option, access = ui:GetSelectedAcquisitionRoute(row)
                    local source = option and option.source or {}
                    observed[entry] = {row = row, item = button.itemId, link = button.itemLink, grade = grade:GetText(),
                        color = ("%f,%f,%f"):format(r, g, b),
                        condition = frame.subText:IsShown() and frame.subText.fullText or "",
                        acquisitionStatus = option and ((access.status == "ready" or access.status == "ready_alternate")
                            and "ready" or "unknown") or "missing",
                        routeKind = source.type or "", routeID = source.quest_id or source.spell_id or source.entity_id or "",
                        acquisition = route and (route.fullText or route:GetText()):gsub("\n", " / ") or "",
                        sourceEvidence = acquisitionEvidence(row, option, access, class, phase),
                        hover = stage == "cold" and (row.published_pick.kind == "ranked" or row.published_pick.advice)
                            and observeHover(frame) or ""}
                end
            end
        end
    end
    capture(0)
    local rankBySlot, identities = {}, {}
    for _, entry in ipairs(model.entries) do
        local data = entry.kind == "row" and entry.data
        if data and data.item_id and not mutation then
            local key = data.slot .. "/" .. (data.stat_identity or data.variant_id or tostring(data.item_id))
            assert(not identities[key], "The visible list contains duplicate item " .. key)
            identities[key] = true
        end
        if data and data.published_pick and (not selectedSlot or data.slot == selectedSlot) then
            if not observed[entry] then capture(math.min(limit, entry.top)) end
            local rendered = assert(observed[entry], "Published item was unreachable in the BiS List: " .. entry.data.published_pick.id)
            local row, claim = rendered.row, rendered.row.published_pick
            local alternatives = {}
            for _, member in ipairs(row.published_claims or {}) do
                local rank, r, g, b = widgets:PublishedGuideRank(member)
                alternatives[#alternatives + 1] = table.concat({member.id, table.concat(member.positions or {}, ","),
                    member.identity, widgets:ColorText(rank, r, g, b), member.condition or ""}, "=")
            end
            local index = (rankBySlot[row.slot] or 0) + 1
            rankBySlot[row.slot] = index
            local columns = {class, spec, phase, stage, situation, row.slot, index,
                claim.id, rendered.item, rendered.link, row.stat_identity, table.concat(claim.positions or {}, ","),
                row.rank_label, rendered.grade, rendered.color, rendered.condition, rendered.hover,
                table.concat(alternatives, "\031"), rendered.acquisitionStatus, rendered.routeKind, rendered.routeID, rendered.acquisition}
            for _, fact in ipairs(rendered.sourceEvidence) do columns[#columns + 1] = fact end
            output:write(table.concat(columns, "\t"), "\n")
        end
    end
    if scroll:GetVerticalScroll() ~= originalOffset then scroll:SetVerticalScroll(originalOffset) end
    assert(ui.renderModel == model, "Scrolling rebuilt the BiS List")
end

local selection = addon:GetCharacterDB().selection
selection.class, selection.spec, selection.phase, selection.tab, selection.mode = activeClass, activeSpec, "PR", "By Slot", "endgame"
ui:Open()
settle()
for _, case in ipairs(cases) do
    local class, spec, phase, situations = unpack(case)
    activeClass, activeSpec = class, spec
    addon.tooltipPlayerContext = nil
    ui:SetClass(class)
    ui:SetSpec(spec)
    ui:SetPhase(phase)
    ui:SetFilter("situation", "all")
    settle()
    exported(case, "cold", "all")
    local current = ui.renderModel
    ui:ScheduleRefresh(nil, "published replay")
    settle()
    assert(ui.renderModel == current, "The unchanged BiS List did not use its cached page")
    exported(case, "cached", "all")
    local before = restored
    ui:Invalidate("query", "published saved replay")
    ui:ScheduleRefresh(nil, "published saved replay")
    settle()
    if restored > before then
        exported(case, "saved", "all")
    else
        -- The bounded cache can reject a page with thousands of generated
        -- alternatives. Verify every published row using savable slot views.
        for _, slot in ipairs(addon.slotOrder) do
            if gear[class][spec][phase][slot] then
                ui:SetFilter("slots", {[slot] = true})
                settle()
                before = restored
                ui:Invalidate("query", "published saved slot replay")
                ui:ScheduleRefresh(nil, "published saved slot replay")
                settle()
                assert(restored > before, "BiS List did not restore its saved view for " .. class .. "/" .. spec .. "/" .. slot)
                exported(case, "saved", "all", slot)
            end
        end
        ui:SetFilter("slots", {})
    end
    for _, situation in ipairs(situations) do
        ui:SetFilter("situation", situation)
        settle()
        exported(case, "filtered", situation)
    end
    output:flush()
end

if not mutation or mutation == "" then
    local function selectProfile(class, spec)
        local covered
        for _, case in ipairs(cases) do
            if case[1] == class and case[2] == spec and case[3] == "PR" then covered = true; break end
        end
        if not covered then return false end
        activeClass, activeSpec = class, spec
        addon.tooltipPlayerContext = nil
        ui:SetClass(activeClass)
        ui:SetSpec(activeSpec)
        ui:SetPhase("PR")
        ui:SetFilter("situation", "all")
        return true
    end
    local function findItem(item)
        for _, entry in ipairs(ui.renderModel.entries) do
            if entry.data and entry.data.item_id == item and entry.data.published_pick then return entry.data end
        end
    end
    local function searchFor(value)
        local input = ui.searchBox
        input:SetFocus()
        input:SetText(value)
        input:GetScript("OnTextChanged")(input, true)
        H.now = H.now + 0.13
        settle()
    end

    if selectProfile("Paladin", "Protection") then
        for _, query in ipairs({"Balnazzar", "Stratholme"}) do
            searchFor(query)
            local row = assert(findItem(18718), "The boss or dungeon search lost Grand Crusader's Helm")
            assert(row.stat_identity == "18718")
            local route = assert(ui:GetSelectedAcquisitionRoute(row))
            assert(route.source.entity_id == 10813 and route.source.type == "drop")
            local action, place = ui:GetSourceNextStep(row)
            assert(action == "Drops from Balnazzar" and place == "Stratholme (Live side)")
        end
        local how, createFields = nil, ui.CreateDetailsFields
        function ui:CreateDetailsFields(parent, anchor, heading, fields)
            if heading == "How to get it" then how = fields end
            return createFields(self, parent, anchor, heading, fields)
        end
        ui:ShowInspectorFor(18718, assert(findItem(18718)), "phase")
        settle()
        ui.CreateDetailsFields = createFields
        local body = {}
        for _, field in ipairs(assert(how)) do body[#body + 1] = field.value end
        body = table.concat(body, "\n")
        assert(body:find("Drops from Balnazzar\nStratholme (Live side)\nDrop rate unverified.", 1, true))
        for _, term in ipairs({"Balnazzar", "Stratholme", "Live side"}) do
            local _, count = body:gsub(term, "")
            assert(count == 1, "The helm inspector omitted or repeated " .. term)
        end
        local ordinary = {item_id = 18718, stat_identity = "18718"}
        for _, route in ipairs(addon:GetRowAccessOptions(ordinary) or {}) do
            assert(not route.source or not route.source.guide_reported, "Published evidence leaked into an ordinary item")
        end
        local other = {item_id = 228545, stat_identity = "228545", name = "Grand Crusader's Helm"}
        for _, route in ipairs(addon:GetRowAccessOptions(other) or {}) do
            local source = route.source
            assert(not source or source.entity_id ~= 10813 and source.entity_name ~= "Balnazzar",
                "A same-name item inherited Balnazzar")
        end
    end

    if selectProfile("Druid", "Balance") then
        local reporter = faction == "Alliance" and "Deliana" or "Mokvar"
        local opposing = faction == "Alliance" and "Mokvar" or "Deliana"
        searchFor(reporter)
        local setPiece = assert(findItem(226773), "The applicable faction source did not match")
        local reported = assert(ui:GetSelectedAcquisitionRoute(setPiece))
        assert(reported.source.entity_name == reporter and reported.source.side == faction)
        searchFor(opposing)
        assert(not findItem(226773), "An opposite-faction source matched a published row")
        searchFor("Dire Maul")
        ui:SetFilter("sourceTypes", {unknown = true})
        ui:SetFilter("zones", {["Dire Maul"] = true})
        settle()
        local zoneOnly = assert(findItem(23197), "An eligible location-only route was filtered out")
        local zoneRoute, verdict = ui:GetSelectedAcquisitionRoute(zoneOnly)
        assert(zoneRoute and zoneRoute.zone == "Dire Maul" and verdict.status == "unknown")
        ui:SetFilter("sourceTypes", {drop = true})
        settle()
        assert(not findItem(23197), "A location-only route appeared as a verified drop")
    end
end
output:close()
print(faction .. " published BiS saved view restorations: " .. restored)
