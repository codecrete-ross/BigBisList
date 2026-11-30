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
end
local restored, getSaved = 0, rating.GetSavedPreparedPage
function rating:GetSavedPreparedPage(...)
    local page, inputs = getSaved(self, ...)
    if page and page.endgame then restored = restored + 1 end
    return page, inputs
end

local function settle()
    H.settle()
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    assert(ui.renderModel and ui.renderModel.endgame and ui.renderModel.complete, "BiS List never finished")
end

local function exported(case, stage, situation)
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
                local ratingLabel = row.stat_rank and row.stat_rank.tier and row.stat_rank.tier.label or "Unrated"
                if frame.columnLayout.stat_rank then
                    local publisher = BigBiSListData.published_gear.sources[row.published_pick.source].publisher
                    assert(grade and grade:IsVisible()
                        and grade.fullText == row.published_pick.grade .. " · " .. publisher .. "\n" .. ratingLabel,
                        ("Published row %s expected %s · %s / %s, got %s (bound %s, shown %s)")
                        :format(row.published_pick.id, row.published_pick.grade, publisher, ratingLabel,
                            tostring(grade and grade.fullText), tostring(not frame.guideIdentityOnly),
                            tostring(grade and grade:IsVisible())))
                end
                observed[entry] = {row = row, item = button.itemId, link = button.itemLink, rating = ratingLabel}
            end
        end
    end
    capture(0)
    local rankBySlot = {}
    for _, entry in ipairs(model.entries) do
        if entry.kind == "row" and entry.data and entry.data.published_pick then
            if not observed[entry] then capture(math.min(limit, entry.top)) end
            local rendered = assert(observed[entry], "Published item was unreachable in the BiS List: " .. entry.data.published_pick.id)
            local row, claim = rendered.row, rendered.row.published_pick
            local index = (rankBySlot[row.slot] or 0) + 1
            rankBySlot[row.slot] = index
            local columns = {class, spec, phase, stage, situation, row.slot, index,
                claim.id, rendered.item, rendered.link, row.stat_identity, table.concat(claim.positions or {}, ","),
                row.rank_label, rendered.rating}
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
    if spec == "Balance" or spec == "Arcane" or spec == "Beast mastery" then
        ui:Invalidate("query", "published saved replay")
        ui:ScheduleRefresh(nil, "published saved replay")
        settle()
        assert(restored > before, "BiS List did not restore its saved view for " .. class .. "/" .. spec)
        exported(case, "saved", "all")
    end
    for _, situation in ipairs(situations) do
        ui:SetFilter("situation", situation)
        settle()
        exported(case, "filtered", situation)
    end
    output:flush()
end
output:close()
print(faction .. " published BiS saved view restorations: " .. restored)
