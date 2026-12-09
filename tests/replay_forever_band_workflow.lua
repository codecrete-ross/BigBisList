-- Follow the exact saved Band of Mending copy through the pinned live host
-- and both entry points to ring Compare. The harness supplies the item facts.
return function(evidence, item, row, bag, phase, repeatMode)
    local H, rate = evidence.harness, evidence.fps
    local addon, tooltip = BigBiSList, GameTooltip
    local ui, rating = addon.UI, addon.ForeverGearRating
    assert(item.itemID == 22334 and item.key == "1:8")
    local observer = addon.BadgeDiagnostics
    local function badgeResult(label)
        local record = observer.rows[row]
        local widget = row.cornerPlugins and row.cornerPlugins.big_bis_list
        if evidence.host == "native" then
            for _, frame in ipairs(H.frames) do
                if frame.parent == row and frame.visualKey and frame.icon and frame.background then widget = frame; break end
            end
        end
        local rendered = widget and widget:IsVisible() and record and record.data.outcome == "shown"
        assert(rendered, "Band of Mending lost its settled badge")
        print(label, "visible", rendered, "outcome", record.data.outcome)
    end
    local calls = {requests = 0, compute = 0, scores = 0, comparisonHits = 0, adviceRequests = 0, adviceHits = 0}
    local mainThread, scoringThreads = {}, setmetatable({}, {__mode = "k"})
    local calculate, score = rating.CompareOnce, addon.ForeverScoring.ScoreLoadout
    function rating:CompareOnce(context, facts, link, question, held, compare, groups, migrate)
        if facts.id ~= item.itemID then return calculate(self, context, facts, link, question, held, compare, groups, migrate) end
        calls.requests = calls.requests + 1
        return calculate(self, context, facts, link, question, held, function()
            calls.compute = calls.compute + 1
            local thread = coroutine.running() or mainThread
            local prior = scoringThreads[thread]
            scoringThreads[thread] = true
            local function finish(...)
                scoringThreads[thread] = prior
                return ...
            end
            return finish(compare())
        end, groups, migrate)
    end
    function addon.ForeverScoring.ScoreLoadout(...)
        if scoringThreads[coroutine.running() or mainThread] then calls.scores = calls.scores + 1 end
        return score(...)
    end
    local look = rating.ReadSavedOpportunity
    function rating:ReadSavedOpportunity(context, facts, ...)
        local value, damaged = look(self, context, facts, ...)
        if facts.id == item.itemID and value then calls.comparisonHits = calls.comparisonHits + 1 end
        return value, damaged
    end
    local readAdvice = rating.ReadAdvice
    function rating:ReadAdvice(owned, scope, key, ...)
        local selected = type(key) == "string" and key:find("item:22334", 1, true)
        if selected then calls.adviceRequests = calls.adviceRequests + 1 end
        local value, dependencies = readAdvice(self, owned, scope, key, ...)
        if selected and value and value.tooltip then calls.adviceHits = calls.adviceHits + 1 end
        return value, dependencies
    end
    local publications = {list = 0, gear = 0, compare = 0}
    local list, gear, compare = ui.PublishGuidePage, ui.RenderGearTab, ui.RenderSlotComparison
    function ui:PublishGuidePage(page)
        local serial = self.renderModelSerial
        list(self, page)
        if self.renderModelSerial ~= serial and self:GetSelection().tab == "By Slot" then publications.list = publications.list + 1 end
    end
    function ui:RenderGearTab(...)
        local result = gear(self, ...)
        if self.gearFrame and self.gearFrame:IsVisible() then publications.gear = publications.gear + 1 end
        return result
    end
    function ui:RenderSlotComparison(...)
        local result = compare(self, ...)
        if self.comparisonFrame and self.comparisonFrame:IsVisible() then publications.compare = publications.compare + 1 end
        return result
    end
    local previous = {}
    local function record(label)
        local counters = {nativeDraws = evidence.native:Postcalls(), listPublications = publications.list,
            gearDraws = publications.gear, compareDraws = publications.compare}
        for name, value in pairs(calls) do counters[name] = value end
        local report = {}
        for name, value in pairs(counters) do report[#report + 1] = name .. "=" .. (value - (previous[name] or 0)) end
        table.sort(report)
        print("band-surface-counters", label, table.concat(report, " "))
        previous = counters
    end
    previous.nativeDraws = evidence.native:Postcalls()
    badgeResult("band-badge-first")
    phase("band-paired-bag", bag, true)
    evidence.drain(rate)
    badgeResult("band-badge-settled")
    local advice = H.tooltipText(tooltip)
    assert(advice:find("Survivability downgrade", 1, true) and advice:find("-12.2 points", 1, true), advice)
    assert(advice:find("Threat best owned", 1, true) and advice:find("+3 estimated points", 1, true)
        and advice:find("Band of Mending replaces Chivalrous Signet", 1, true), advice)
    print("band-tip-settled", advice)
    local priorScores = evidence.read().scores
    phase("band-unchanged-bag-redraw", function()
        for _ = 1, 20 do bag(); evidence.tick(rate) end
    end, true, true)
    local repeated = evidence.read().scores - priorScores
    assert(repeated == 0, "Unchanged Band of Mending hover repeated scoring")
    print("band-repeated-scores", repeated, "saved-advice-hits", calls.adviceHits)
    record("badge and tooltip")
    tooltip:Hide()

    SlashCmdList.BIGBISLIST("")
    evidence.drain(rate)
    if ui.fixedActiveFilterBar.clearButton:IsVisible() then
        ui.fixedActiveFilterBar.clearButton:Click()
        evidence.drain(rate)
    end
    ui.searchBox:SetText("Band of Mending")
    ui.searchBox:GetScript("OnTextChanged")(ui.searchBox, true)
    ui.searchBox:GetScript("OnEnterPressed")(ui.searchBox)
    evidence.drain(rate)
    local band
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        if frame.boundData and frame.boundData.item_id == 22334 then band = frame; break end
    end
    assert(band and band:IsVisible(), "The captured Band of Mending search did not show its table row")
    assert(rating:SameExactItemLink(item.itemID, item.itemLink, band.boundData.item_link))
    print("band-bis-list", band.boundData.stat_identity, band.subText:GetText())
    record("By Slot")
    local before = UIDropDownMenu_AddButton
    local selectCompare
    UIDropDownMenu_AddButton = function(info)
        if info.text == "Compare slot" then selectCompare = info.func end
        return before(info)
    end
    band:GetScript("OnMouseUp")(band, "RightButton")
    UIDropDownMenu_AddButton = before
    assert(selectCompare, "The list row did not offer Compare")
    selectCompare()
    evidence.drain(rate)
    local function pick(dropdown, choose)
        local selected, add = nil, UIDropDownMenu_AddButton
        UIDropDownMenu_AddButton = function(info)
            if choose(info.value) then selected = info.func end
            return add(info)
        end
        assert(dropdown:IsVisible())
        dropdown.clickCover:Click()
        UIDropDownMenu_AddButton = add
        assert(selected, "The expected control choice was missing")
        selected()
        evidence.drain(rate)
    end
    local function compareBand(label)
        local compare = assert(ui.slotComparison)
        print(label, compare.origin.label, compare.slot, compare.focusKey, compare.purpose,
            compare.reference and compare.reference.slotKey, #compare.rows)
        for _, row in ipairs(compare.rows) do
            if row.item_id == 22334 then
                assert(rating:SameExactItemLink(item.itemID, item.itemLink, row.item_link))
                local swap = row.stat_swap or {}
                print(label .. "-row", row.stat_identity, row.slotKey, swap.delta, swap.basis, swap.conditional)
                for _, old in ipairs(swap.replacements or {}) do print("compare-replaced", old.key, old.name) end
                return swap
            end
        end
        error("The ring comparison did not include the captured Band of Mending")
    end
    local survival = compareBand("band-bis-list-compare-survival")
    -- Compare defaults to worn gear. The tooltip's -12.2 uses the best owned pair.
    assert(survival.delta == -2 and survival.replacements[1].name == "Magni's Will")
    pick(ui.comparisonPurpose, function(value) return value == "threat" end)
    pick(ui.comparisonReference, function(value) return type(value) == "table" and value.slotKey == "Finger1" end)
    local fromList = compareBand("band-bis-list-compare-threat")
    assert(math.abs(fromList.delta - 2.983115) < 0.000001
        and fromList.replacements[1].name == "Chivalrous Signet" and fromList.conditional)
    record("By Slot Compare")
    assert(ui.tabButtons.Equipped:IsVisible())
    ui.tabButtons.Equipped:Click()
    evidence.drain(rate)
    local slot = assert(ui.gearFrame.slots.Finger1)
    assert(slot:IsVisible())
    slot:Click()
    evidence.drain(rate)
    local data = assert(slot.gearData)
    local nextStep = data.gearAction
    print("band-my-gear", ui:GetSelection().tab, data.item_id, data.name,
        nextStep and nextStep.delta, ui.gearFrame.summary.rating:GetText())
    record("My Gear")
    local comparisonWork, comparisonScores = calls.compute, calls.scores
    local open = ui.gearFrame.summary.statCompare
    assert(open:IsVisible())
    open:Click()
    evidence.drain(rate)
    if ui.slotComparison.ownership == "recommended" then
        pick(ui.comparisonOwnership, function(value) return value == "owned" end)
    end
    local fromGear = compareBand("band-my-gear-compare-threat")
    assert(fromGear.delta == fromList.delta and fromGear.basis == fromList.basis
        and fromGear.replacements[1].key == fromList.replacements[1].key)
    assert(calls.compute == comparisonWork and calls.scores == comparisonScores,
        "Opening the identical ring comparison from My Gear repeated scoring")
    record("My Gear Compare")
    print("band-workflow-passed", fromGear.delta)
    if repeatMode then
        print("band-compare-session", repeatMode, calls.requests, calls.comparisonHits, calls.compute, calls.scores)
        assert(calls.requests >= 3, "The repeat session did not open the same Band comparisons")
        if repeatMode == "reload" then
            assert(calls.compute == 0 and calls.scores == 0, "The same saved Band comparisons repeated scoring after reload")
        else
            pick(ui.comparisonPurpose, function(value) return value == "survival" end)
            ui.tabButtons["By Slot"]:Click()
            evidence.drain(rate)
            assert(ui:GetSelection().tab == "By Slot" and not ui.slotComparison)
        end
    end
end
