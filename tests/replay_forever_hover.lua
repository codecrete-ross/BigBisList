-- Measure from the native input callback through the last advice job.
return function(evidence)
    local H, scene, rate = evidence.harness, evidence.scene, evidence.fps
    local addon, tooltip = BigBiSList, GameTooltip
    local ui = addon.UI
    local rating, clock = addon.ForeverGearRating, os.clock
    local counts = {compares = 0, explanations = 0, builds = 0, callbacks = 0}
    local peak, inputCpu = 0, 0
    local window = os.getenv("BBL_HOVER_WINDOW") or "closed"
    local pauseGC = os.getenv("BBL_HOVER_PAUSE_GC") == "1"
    local compare, explain, add = rating.CompareTooltipItem, rating.GetSwapExplanation, addon.AddTooltipInfo
    function rating:CompareTooltipItem(...)
        counts.compares = counts.compares + 1
        return compare(self, ...)
    end
    function rating:GetSwapExplanation(swap, readyOnly)
        counts.explanations = counts.explanations + 1
        local result = swap and (swap.forecast or swap)
        result = result and (result.ownedAlternative or result)
        if result and not readyOnly and type(result.delta) == "number" and result.comparisonTrace
            and result.comparisonTrace.explanation == nil and result.status ~= "equipped" and result.status ~= "best_owned" then
            counts.builds = counts.builds + 1
        end
        return explain(self, swap, readyOnly)
    end
    function addon:AddTooltipInfo(...)
        local start = clock()
        add(self, ...)
        local cpu = (clock() - start) * 1000
        peak, inputCpu = math.max(peak, cpu), inputCpu + cpu
        counts.callbacks = counts.callbacks + 1
    end

    function tooltip:GetPrimaryTooltipInfo() return self.replayInfo end
    function tooltip:GetPrimaryTooltipData() return self.replayData end
    local function show(owner, link, getter, args)
        tooltip.replayInfo = {getterName = getter, getterArgs = args}
        tooltip.replayData = {hyperlink = link}
        tooltip:SetOwner(owner, "ANCHOR_RIGHT")
        tooltip:SetHyperlink(link)
        tooltip:Show()
        ui:RunTimed("tooltip", addon.AddTooltipInfo, addon, tooltip, tooltip.replayData)
    end
    local function visible()
        local text = H.tooltipText(tooltip):lower()
        return text:find(" upgrade", 1, true) or text:find(" downgrade", 1, true)
            or text:find(" best owned", 1, true) or text:find(" similar", 1, true)
    end
    local frames
    local function recordFrame()
        local stats = ui:GetPerformanceStats()
        if stats.timingFrame == H.now then frames[H.now] = stats.frameTime end
    end
    local tick = evidence.tick
    evidence.tick = function(rate)
        if frames then recordFrame() end
        tick(rate)
        if frames then recordFrame() end
    end
    local function phase(label, input, settle, unchanged)
        if pauseGC then
            collectgarbage("collect")
            collectgarbage("stop")
        end
        local before, work = evidence.read(), evidence.work()
        local start, cpu, inputStarted = H.now, evidence.cpu(), inputCpu
        local compares, explanations, builds, callbacks = counts.compares, counts.explanations, counts.builds, counts.callbacks
        peak, frames = 0, {}
        input()
        local first = visible() and 0
        if settle then
            for _ = 1, 15 * rate do
                evidence.tick(rate)
                if not first and visible() then first = (H.now - start) * 1000 end
                local state = tooltip.__bigBisListState
                if first and not (state and state.job or tooltip.__bigBisSectionRefresh or rating.workScheduled) then break end
            end
        end
        recordFrame()
        local framePeak, overBudget = 0, 0
        local budget = rating:GetFrameBudget()
        for _, ms in pairs(frames) do
            framePeak = math.max(framePeak, ms)
            if ms > budget then overBudget = overBudget + 1 end
        end
        frames = nil
        local after = evidence.read()
        print(('%s/%s/%s/%dfps %s first_ms=%s callback_max_ms=%.3f total_addon_cpu_ms=%.3f callbacks=%d compares=%d explanations=%d builds=%d scores=%d scans=%d'):format(
            evidence.host, evidence.cache, window, rate, label, first and ('%.2f'):format(first) or '-',
            peak, evidence.cpu() - cpu + inputCpu - inputStarted, counts.callbacks-callbacks, counts.compares-compares,
            counts.explanations-explanations, counts.builds-builds, after.scores-before.scores, after.scans-before.scans))
        print(("%s frame_max_ms=%.3f frame_budget_ms=%.3f over_budget_frames=%d"):format(label, framePeak, budget, overBudget))
        evidence.printWork(label .. "-work", work)
        if unchanged and not evidence.baseline then
            assert(counts.compares == compares and counts.explanations == explanations and after.scans == before.scans,
                label .. " restarted settled tooltip work")
        end
        if pauseGC then collectgarbage("restart") end
        return first
    end

    local owner = CreateFrame("Frame", nil, UIParent)
    local item
    for _, candidate in ipairs(scene.cache) do
        if candidate.itemID == 12548 or candidate.itemID == 20505 then item = candidate; break end
        if not item and rating:IsPotentialGear(candidate.itemID, candidate.itemLink) then item = candidate end
    end
    assert(item, "No exact storage item for hover replay")
    if evidence.host == "baganator" then
        scene.panel:Show()
        scene.registry:TriggerEvent("RefreshStateChange", {ItemWidgets = true})
        for _, layout in ipairs(scene.panel.activeLayouts or {}) do
            for _, row in ipairs(layout.buttons or {}) do
                local location = row.BGR and row.BGR.itemLocation
                if location and location.bagID == item.bagID and location.slotIndex == item.slotID then owner = row; break end
            end
        end
        assert(owner.BGR, "The paired Baganator did not expose the measured copy")
    end
    if evidence.cache == "cached" then
        H.fireEvent("PLAYER_LOGIN")
        addon.UI:PrepareRememberedWorkspace()
        evidence.drain(rate)
    end
    if window == "open" then addon.UI:Open(); evidence.drain(rate)
    elseif window == "combat" then InCombatLockdown = function() return true end end
    H.modifiers.alt = true
    local function bag()
        show(owner, item.itemLink, "GetBagItem", {item.bagID, item.slotID})
    end
    local linkOwner = evidence.host == "baganator" and CreateFrame("Frame", nil, UIParent) or owner
    local function link(id)
        local exact = "item:" .. id
        show(linkOwner, exact, "GetHyperlink", {exact})
    end
    if os.getenv("BBL_HOVER_BAND_FIRST") == "1" then
        assert(phase("band-only-first-hover", function() link(22334) end, true), "No useful Band advice")
        evidence.drain(rate)
        return
    end
    local first = phase("storage-first-hover", bag, true, evidence.cache == "cached")
    assert(first, "No useful gear advice")
    if evidence.cache == "cached" and not evidence.baseline then assert(first == 0, "Prepared advice missed first draw") end
    evidence.drain(rate)
    phase("stationary", function() for _ = 1, 2 * rate do evidence.tick(rate) end end, false, true)
    phase("unchanged-double-clear", function() for _ = 1, 60 do bag(); evidence.tick(rate) end end, false, true)
    phase("alt-down-up", function()
        for _, down in ipairs({false, true, false, true}) do
            H.modifiers.alt = down
            local start = clock()
            H.fireEvent("MODIFIER_STATE_CHANGED", "LALT", down and 1 or 0)
            local cpu = (clock() - start) * 1000
            peak, inputCpu = math.max(peak, cpu), inputCpu + cpu
            evidence.tick(rate)
        end
    end, false, true)
    tooltip:Hide()
    assert(phase("band-link-first-hover", function() link(22334) end, true), "No useful Band advice")
    evidence.drain(rate)
    phase("band-double-clear", function() for _ = 1, 60 do link(22334); evidence.tick(rate) end end, false, true)
    tooltip:Hide()
    phase("band-rehover", function() link(22334) end, true, true)
    phase("rapid-movement", function() link(12587); link(12640); link(22334) end, true)
    evidence.drain(rate)
    phase("close", function()
        link(12587)
        tooltip:Hide()
        for _ = 1, 2 * rate do evidence.tick(rate) end
        assert(not tooltip.__bigBisListState and not tooltip.__bigBisSectionRefresh)
    end, false, true)
end
