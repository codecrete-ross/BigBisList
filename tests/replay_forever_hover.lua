-- Measure from the native input callback through the last advice job.
return function(evidence)
    local H, scene, rate = evidence.harness, evidence.scene, evidence.fps
    local addon, tooltip = BigBiSList, GameTooltip
    local ui = addon.UI
    local rating, clock = addon.ForeverGearRating, os.clock
    local counts = {compares = 0, explanations = 0, builds = 0, callbacks = 0}
    local native = evidence.native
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

    if not native then
        function tooltip:GetPrimaryTooltipInfo() return self.replayInfo end
        function tooltip:GetPrimaryTooltipData() return self.replayData end
    end
    local function show(owner, link, getter, args)
        if native then
            if getter == "GetBagItem" then
                if evidence.host == "baganator" then
                    BaganatorClassicLiveContainerItemButtonMixin.OnEnter(owner)
                else
                    owner:GetScript("OnEnter")(owner)
                end
            elseif evidence.host == "baganator" then
                owner.BGR = {itemLink = link, itemID = tonumber(link:match("item:(%d+)"))}
                BaganatorClassicCachedItemButtonMixin.UpdateTooltip(owner)
            else
                tooltip:SetOwner(owner, "ANCHOR_RIGHT")
                tooltip:SetHyperlink(link)
            end
            return
        end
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
    local function phase(label, input, settle, unchanged, currentResult)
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
        local final
        if settle then
            for _ = 1, 15 * rate do
                evidence.tick(rate)
                if not first and visible() then first = (H.now - start) * 1000 end
                local state = tooltip.__bigBisListState
                if not final and state and state.settled and not state.identityPending and visible()
                    and not tooltip.__bigBisSectionRefresh and (not currentResult or currentResult(state)) then
                    final = (H.now - start) * 1000
                end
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
        print(("%s final_ms=%s frame_max_ms=%.3f frame_budget_ms=%.3f over_budget_frames=%d"):format(label,
            final and ("%.2f"):format(final) or "-", framePeak, budget, overBudget))
        evidence.printWork(label .. "-work", work)
        if unchanged and not evidence.baseline then
            assert(counts.compares == compares and counts.explanations == explanations and after.scans == before.scans,
                label .. " restarted settled tooltip work")
        end
        if pauseGC then collectgarbage("restart") end
        return first
    end

    local owner = CreateFrame("Button", nil, UIParent)
    local item
    for _, candidate in ipairs(scene.cache) do
        if native and candidate.itemID == 280061 then item = candidate; break end
        if not native and (candidate.itemID == 12548 or candidate.itemID == 20505) then item = candidate; break end
        if not item and rating:IsPotentialGear(candidate.itemID, candidate.itemLink) then item = candidate end
    end
    assert(item, "No exact storage item for hover replay")
    local function managedOwner(entry)
        for _, layout in ipairs(scene.panel.activeLayouts or {}) do
            for _, row in ipairs(layout.buttons or {}) do
                local location = row.BGR and row.BGR.itemLocation
                if location and location.bagID == entry.bagID and location.slotIndex == entry.slotID then return row end
            end
        end
    end
    if evidence.host == "baganator" then
        scene.panel:Show()
        scene.registry:TriggerEvent("RefreshStateChange", {ItemWidgets = true})
        owner = assert(managedOwner(item), "The paired Baganator did not expose the measured copy")
    end
    local stored, noop = {}, function() end
    if native then
        for _, candidate in ipairs(scene.cache) do stored[candidate.key] = candidate end
        native:Configure(function(bag, slot) return stored[bag .. ":" .. slot] end,
            function(link) return C_Item.GetItemInfo(link) or link end)
        ItemLocation = ItemLocation or {CreateFromBagAndSlot = function(_, bag, slot)
            return {bagID = bag, slotIndex = slot}
        end}
        ContainerFrameItemButton_OnEnter = function(button)
            tooltip:SetOwner(button, "ANCHOR_RIGHT")
            tooltip:SetBagItem(button:GetBagID(), button:GetID())
        end
        ResetCursor, ShowInspectCursor, IsModifiedClick = noop, noop, function() return false end
        if evidence.host == "native" then owner:SetScript("OnEnter", ContainerFrameItemButton_OnEnter) end
    end
    if evidence.cache == "cached" or evidence.cache == "invalidated" then
        H.fireEvent("PLAYER_LOGIN")
        addon.UI:PrepareRememberedWorkspace()
        evidence.drain(rate)
    end
    if window == "open" then addon.UI:Open(); evidence.drain(rate)
    elseif window == "combat" then InCombatLockdown = function() return true end end
    H.modifiers.alt = true
    local function bag()
        if native and evidence.host == "native" then
            owner.GetBagID = function() return item.bagID end
            owner.GetID = function() return item.slotID end
        end
        show(owner, item.itemLink, "GetBagItem", {item.bagID, item.slotID})
    end
    local linkOwner = (native or evidence.host == "baganator") and CreateFrame("Frame", nil, UIParent) or owner
    local function link(id)
        local exact = "item:" .. id
        show(linkOwner, exact, "GetHyperlink", {exact})
    end
    if os.getenv("BBL_HOVER_BAND_FIRST") == "1" then
        assert(phase("band-only-first-hover", function() link(22334) end, true), "No useful Band advice")
        evidence.drain(rate)
        return
    end
    if native and evidence.cache == "cold" then
        assert(item.itemID == 280061, "Spike Crested Bracers are absent from the replay")
        phase("late-item-identity", function()
            native.missing = item
            bag()
            assert(not tooltip:IsShown(), "A missing native result should close the tooltip")
            native.missing, native.partial = nil, item
            bag()
            assert(tooltip:IsShown() and (evidence.baseline or tooltip.__bigBisListState.identityPending))
            local postcalls = native:Postcalls()
            H.fireEvent("ITEM_DATA_LOAD_RESULT", 22334, true)
            assert(evidence.baseline or tooltip.__bigBisListState.identityPending)
            native.partial = nil
            H.fireEvent("ITEM_DATA_LOAD_RESULT", item.itemID, true)
            H.fireEvent("GET_ITEM_INFO_RECEIVED", item.itemID, true)
            assert(native:Postcalls() == postcalls, "Item load rebuilt the native tooltip")
            assert(evidence.baseline or tooltip.__bigBisListState.itemId == item.itemID
                and tooltip.__bigBisListState.link == item.itemLink)
            assert(evidence.baseline or H.tooltipText(tooltip):find("When you need hit", 1, true),
                "Known authored advice missed the first identified draw")
        end, true)
        if not evidence.baseline then
            local text = H.tooltipText(tooltip)
            assert(text:find("Great", 1, true) and text:find("When you need hit", 1, true)
                and text:find("Lightforge Bracers", 1, true), text)
            for line in text:gmatch("[^\n]+") do
                if line:find("Great", 1, true) or line:find("When you need hit", 1, true)
                    or line:find("Lightforge Bracers", 1, true) or line:find("points", 1, true) then
                    print("bracers-advice", line)
                end
            end
        end
        phase("recycled-pending-row", function()
            local probe
            for _, candidate in ipairs(scene.cache) do
                if candidate.itemID ~= item.itemID and rating:IsPotentialGear(candidate.itemID, candidate.itemLink) then
                    probe = candidate
                    break
                end
            end
            assert(probe)
            native.partial = item
            bag()
            local pending = tooltip.__bigBisListState
            local recycled = {itemID = probe.itemID, itemLink = probe.itemLink}
            stored[item.key] = recycled
            native.partial = nil
            H.fireEvent("ITEM_DATA_LOAD_RESULT", item.itemID, true)
            assert(tooltip.__bigBisListState == pending and (not pending or pending.identityPending),
                "The old item event changed a recycled native location")
            bag()
            H.fireEvent("GET_ITEM_INFO_RECEIVED", item.itemID, true)
            assert(evidence.baseline or tooltip.__bigBisListState.itemId == probe.itemID,
                "The old item event replaced the new hover")
            stored[item.key] = item
        end, false)
        tooltip:Hide()
    end
    local first = phase("storage-first-hover", bag, true, evidence.cache == "cached")
    assert(first, "No useful gear advice")
    if evidence.cache == "cached" and not evidence.baseline then assert(first == 0, "Prepared advice missed first draw") end
    evidence.drain(rate)
    if evidence.cache == "invalidated" then
        local revision = addon.ForeverScoring.revision
        phase("equipment-invalidates-held-hover", evidence.invalidate, true, false, function(state)
            return not ui.ownershipCheck and not ui.ownershipUpdating and state.revision ~= revision
                and state.revision == addon.ForeverScoring.revision
        end)
        evidence.drain(rate)
        assert(tooltip.__bigBisListState and tooltip.__bigBisListState.itemId == item.itemID and visible(),
            "Equipment invalidation lost the stationary hover")
    end
    phase("stationary", function() for _ = 1, 2 * rate do evidence.tick(rate) end end, false, true)
    if native then
        evidence.idle("stationary-bracers", evidence.duration, rate)
        if window == "open" then
            phase("hover-with-filters", function()
                local before = evidence.read()
                local request = assert(ui.currentWorkspaceTarget and ui.currentWorkspaceTarget.request)
                for _, slot in ipairs({"Head", "Wrist"}) do
                    ui:SetFilter("slots", {[slot] = true})
                    evidence.tick(rate)
                    evidence.drain(rate)
                    assert(ui.currentWorkspaceTarget.request == request, "Filter replaced the prepared request")
                    assert(tooltip.__bigBisListState and tooltip.__bigBisListState.itemId == item.itemID)
                end
                local after = evidence.read()
                assert(after.scores == before.scores and after.scans == before.scans and after.pages == before.pages
                    and after.checks == before.checks and after.reads == before.reads,
                    "Display filters started preparation or item reads")
            end, false, true)
        end
    end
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
    if native and os.getenv("BBL_CLASSIFY_BAGS") == "1" then
        local original, eligible = item, 0
        for _, candidate in ipairs(scene.cache) do
            if rating:IsPotentialGear(candidate.itemID, candidate.itemLink) then
                item, eligible = candidate, eligible + 1
                if evidence.host == "baganator" then owner = assert(managedOwner(item), item.key) end
                bag()
                evidence.drain(rate)
                local state = tooltip.__bigBisListState
                print("bag-classification", item.key, item.itemID,
                    not state and "unbound" or state.identityPending and "identity pending"
                    or state.waiting and "comparison pending" or state.adviceStage or "cached advice",
                    not not visible())
                tooltip:Hide()
            end
        end
        item = original
        print("inventory-count", #scene.cache, eligible)
    end
end
