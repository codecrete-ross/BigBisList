-- Keep the two December 7 character selections independent. Captured saves
-- and native observations are supplied by the caller outside this checkout.
return function(H, addon, spec, fps, repairShortlist)
    local ui = addon.UI
    local state, filters = ui:GetViewState(), ui:GetFilters()
    assert((spec == "Retribution" or spec == "Protection") and ui:GetSelection().spec == spec
        and ui:GetSelection().tab == "By Slot" and ui:GetSelection().phase == "PR" and not ui:IsLevelingMode())
    assert(state.availableNow and state.sort == "stat_rank" and state.sortDirection == "asc" and state.groupBy == "slot"
        and filters.ownedState == "missing" and filters.hideWorseThanOwned)
    local zone = filters.zones and filters.zones["Blackrock Spire"]
    assert(not not zone == (spec == "Retribution"), "The time-matched captured zone facet changed")

    local phase, publications = "unchanged reload", {}
    local r, g, b = addon.Widgets:GetRankColor(3)
    local prior = ui.PublishGuidePage
    local slots = {}
    for index, slot in ipairs(addon.slotOrder) do slots[slot] = index end
    local function visible(entry, frame)
        local top = ui.contentScroll:GetVerticalScroll()
        return entry and entry.kind == "row" and frame:IsVisible()
            and entry.bottom > top and entry.top < top + ui.contentScroll:GetHeight()
    end
    local function measure(model)
        assert(model.columnMode == "phase" and ui.stickyHeaderMode == "phase"
            and ui.contentHeaderHost:IsVisible(), "A captured filter publication changed the gear table layout")
        if repairShortlist and phase == "unchanged reload" and not model.complete then
            assert(model.resultText == "Checking available upgrades…", "The pending shortlist repair lost its availability status")
        end
        local columns = {}
        for _, button in ipairs(ui.stickyColumnHeader.columnButtons) do
            if button:IsVisible() then columns[#columns + 1] = button.label:GetText() end
        end
        local labels = table.concat(columns, "|")
        local acquisition = labels == "Item|Wowhead|For you|Where to go|Owned|"
        assert(acquisition or labels == "Item|Wowhead|Owned|", "The captured gear table published the wrong columns")
        local actual, last, count = {}, 0, 0
        ui:VisitListEntries(model, 0, math.huge, function(entry)
            if entry.data and entry.kind == "row" then
                local row = entry.data
                assert(entry.mode == "phase" and not entry.nextAction, "A planner card replaced a captured gear row")
                local slot = assert(slots[row.slot], "An unrecognized slot entered By Slot")
                assert(slot >= last, "Background publication reordered the selected slot grouping")
                last = slot
                count = count + 1
                actual[count] = tostring(row.item_id) .. ":" .. row.slot
            end
        end)
        local painted = {}
        for _, frame in ipairs(ui.activeRenderFrames) do
            local entry = frame.__bigBisBoundRenderEntry
            if visible(entry, frame) then
                local id = entry.data.item_id
                local icon = frame.iconButton.icon.texture
                assert(frame.iconButton.itemId == id, "A captured filter painted a recycled item's identity")
                assert(frame.cells.stat_rank and frame.cells.stat_rank:IsShown() and frame.cells.stat_rank.fullText ~= "",
                    "A captured row lost its visible guide-grade column")
                assert(frame.cells.owned and frame.cells.owned:IsShown() and frame.cells.owned.fullText ~= "",
                    "A captured row lost its ownership column")
                if acquisition then
                    local personal = frame.cells.personal
                    assert(personal and personal:IsShown() and personal.fullText and personal.fullText ~= "",
                        "A captured row lost its separate personal advice")
                    local source = frame.cells.acquisition
                    assert(source and source:IsShown() and source.fullText ~= "", "A captured row lost its acquisition text")
                end
                if phase ~= "clear all" then
                    assert(frame.cells.owned.fullText == "Missing", "A Missing result published the wrong ownership")
                end
                assert(icon == 100000 + id, "A captured row omitted or replaced available artwork for item " .. id)
                local color = frame.nameText.textColor or {}
                assert(color[1] == r and color[2] == g and color[3] == b, "A captured row omitted its available rarity")
                painted[#painted + 1] = table.concat({id, tostring(icon), tostring(color[1]), tostring(color[2]), tostring(color[3])}, ":")
            end
        end
        publications[#publications + 1] = {phase = phase, serial = ui.renderModelSerial, complete = model.complete, ids = actual}
        local tag=phase:match("^purpose/") and "purpose-publication" or "captured-publication"
        print(tag, spec, phase, tostring(model.complete), count, table.concat(actual, ","), table.concat(painted, ","))
    end
    function ui:PublishGuidePage(page)
        local serial = self.renderModelSerial
        prior(self, page)
        if page.model.endgameRequest and serial ~= self.renderModelSerial then measure(self.renderModel) end
    end
    local function settle(after)
        for _ = 1, 300 do
            H.now = H.now + 1/fps
            H.tick()
            assert(#H.errors == 0, table.concat(H.errors, "\n"))
            if #publications > after and not ui.guideStage and not ui.browseDisplayPending
                and not ui.layoutScheduled then return end
        end
        error("The captured filter did not publish after " .. phase)
    end
    return function(exercisePurposes)
        assert(#publications > 0 and ui.renderModel.complete, "No complete saved table was published")
        local request = ui.currentWorkspaceTarget.request
        if exercisePurposes then
            local score = addon.ForeverScoring.ScoreLoadout
            local calls=0
            function addon.ForeverScoring:ScoreLoadout(...)
                calls=calls+1
                return score(self,...)
            end
            local function choose(label, value, expected)
                phase="purpose/"..label
                local before=#publications
                ui:SetBrowsePurpose(value)
                settle(before)
                for j=before+1,#publications do
                    assert(publications[j].complete and table.concat(publications[j].ids,",")==expected,
                        "Available now included an unsupported purpose or dropped a verified gain on "..label)
                end
            end
            local threat="280045:Back,17045:Ring"
            choose("survival","survival","")
            choose("both","threat",threat)
            choose("threat","survival",threat)
            choose("default","__clear",threat)
            addon.ForeverScoring.ScoreLoadout=score
            assert(calls==0,"Changing comparison purposes rescored a retained choice")
        end
        local start = #publications
        phase = "clear one"
        local clearWorse
        for _, chip in ipairs(ui.fixedActiveFilterBar.chipButtons) do
            if chip:IsVisible() and chip.clear.chip.label == "Hide worse than owned" then
                clearWorse = chip.clear
                break
            end
        end
        assert(clearWorse, "The captured active filter had no clear control"):Click()
        settle(start)
        assert(not filters.hideWorseThanOwned and filters.ownedState == "missing"
            and state.availableNow and (filters.zones and filters.zones["Blackrock Spire"]) == zone,
            "Clearing the captured chip changed another active filter")
        phase = "clear all"
        start = #publications
        assert(ui.fixedActiveFilterBar.clearButton:IsVisible())
        ui.fixedActiveFilterBar.clearButton:Click()
        settle(start)
        assert(not state.availableNow and filters.ownedState == "all" and not next(filters.zones)
            and state.groupBy == "slot" and state.sort == "stat_rank" and state.sortDirection == "asc"
            and ui:GetSelection().tab == "By Slot" and ui.currentWorkspaceTarget.request == request,
            "Clear all changed the selected view or its prepared request")
        -- Clearing the scope can reveal additional candidates. Observe the
        -- active automatic check all the way through its final publication.
        local order=table.concat(publications[#publications].ids,",")
        for _ = 1, fps*180 do
            local check=request.upgradeScope
            if not (check and (check.queued or check.job) or ui.guideStage or ui.browseDisplayPending
                or ui.layoutScheduled or request.displayProjection and request.displayProjection.job) then break end
            H.now=H.now+1/fps
            H.tick()
            assert(#H.errors==0,table.concat(H.errors,"\n"))
        end
        assert(not request.upgradeScope or not (request.upgradeScope.queued or request.upgradeScope.job),
            "Automatic comparisons did not settle")
        for index=start+1,#publications do
            assert(table.concat(publications[index].ids,",")==order,"Automatic comparisons moved rows")
        end
        assert(#publications==start+1,"Automatic comparisons republished the whole unfiltered table")
        local before = #publications
        for _ = 1, fps * 2 do H.now = H.now + 1/fps; H.tick() end
        assert(#publications == before, "The untouched captured table changed after settlement")
        for _, frame in ipairs(ui.activeRenderFrames) do
            local entry = frame.__bigBisBoundRenderEntry
            if visible(entry, frame) then
                local id, color = entry.data.item_id, frame.nameText.textColor
                assert(frame.iconButton.icon.texture == 100000 + id,
                    "Newly revealed artwork did not settle on item " .. id .. ": " .. tostring(frame.iconButton.icon.texture))
                assert(color[1] == r and color[2] == g and color[3] == b, "A captured item settled with the wrong rarity")
            end
        end
        print("captured-filters pass", spec, #publications)
    end
end
