-- Measure from the native input callback through the last advice job.
return function(evidence)
    local H, scene, rate = evidence.harness, evidence.scene, evidence.fps
    local addon, tooltip = BigBiSList, GameTooltip
    local ui = addon.UI
    local rating, clock = addon.ForeverGearRating, os.clock
    local counts = {compares = 0, explanations = 0, builds = 0, callbacks = 0}
    local native, buttons = assert(evidence.native), assert(scene.buttons)
    local hosted = evidence.host ~= "native"
    local cachedHost = evidence.host == "baganator-cached"
    local template = cachedHost and buttons.cached or hosted and buttons.live or buttons.native
    local peak, inputCpu = 0, 0
    local window = os.getenv("BBL_HOVER_WINDOW") or "closed"
    local pauseGC = os.getenv("BBL_HOVER_PAUSE_GC") == "1"
    local control = os.getenv("BBL_HOVER_CONTROL")
    local frameDetails
    local function measure(kind, duration)
        if not frameDetails then return end
        local row = frameDetails[H.now]
        if not row then row = {}; frameDetails[H.now] = row end
        row[kind] = (row[kind] or 0) + duration
    end
    if os.getenv("BBL_HOVER_TRACE") == "1" then
        local recordedTime = ui.RecordAddonTime
        function ui:RecordAddonTime(kind, duration)
            if not self.addonTimingStarted and not rating.dispatching then measure(kind, duration)
            elseif kind == "Baganator badge" then measure("badge inside callback", duration) end
            return recordedTime(self, kind, duration)
        end
        local layout = H.layoutTooltip
        H.layoutTooltip = function(...)
            local started = clock()
            layout(...)
            measure("simulated native layout", (clock() - started) * 1000)
        end
        local hostLayout = scene.panel.UpdateForCharacter
        function scene.panel:UpdateForCharacter(...)
            local started = clock()
            hostLayout(self, ...)
            measure("host layout including hooks", (clock() - started) * 1000)
        end
    end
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

    local function visible()
        local section = tooltip.__bigBisSection
        if section and section:IsVisible() then
            for _, group in ipairs(section.groups) do if group:IsVisible() then return true end end
        end
    end
    local frames, startFrame, previousSpent, queuePeak, heapStart, heapDelta
    local ledgerPath = os.getenv("BBL_HOVER_FRAME_LEDGER")
    local wholeFrames = ledgerPath and {}
    local function recordFrame()
        local stats = ui:GetPerformanceStats()
        if stats.timingFrame == H.now then
            frames[H.now] = stats.frameTime - (H.now == startFrame and previousSpent or 0)
            if wholeFrames then
                local combat = InCombatLockdown and InCombatLockdown()
                local base = not combat and ui:IsWindowRequested() and 2 or 0.5
                local timing = rating.comparisonFrame
                local comparison = not combat and timing and timing.frame == H.now and timing
                local budget = comparison and comparison.allowance or base
                local ordinary = stats.frameTime - (comparison and comparison.score + comparison.save or 0)
                local existing = wholeFrames[H.now]
                if existing then
                    existing.ms = math.max(existing.ms, stats.frameTime)
                    existing.ordinary = math.max(existing.ordinary, ordinary)
                    existing.base = math.min(existing.base, base)
                    existing.budget = combat and base or math.max(existing.budget, budget)
                else wholeFrames[H.now] = {ms = stats.frameTime, budget = budget, ordinary = ordinary, base = base} end
            end
        end
        if heapStart then
            local heap = collectgarbage("count")
            heapDelta[H.now] = (heapDelta[H.now] or 0) + heap - heapStart
            heapStart = heap
        end
        queuePeak = math.max(queuePeak, #(rating.workQueue or {}))
    end
    local tick = evidence.tick
    evidence.tick = function(rate, before)
        if frames then recordFrame() end
        tick(rate, before)
        if frames then recordFrame() end
    end
    local drain = evidence.drain
    evidence.drain = function(rate, observe)
        if not frames then return drain(rate, observe) end
        recordFrame()
        return drain(rate, function()
            recordFrame()
            if observe then observe() end
        end)
    end
    local function writeLedger()
        if not ledgerPath then return end
        local ledger = assert(io.open(ledgerPath, "w"))
        local order = {}
        for frame in pairs(wholeFrames) do order[#order + 1] = frame end
        table.sort(order)
        ledger:write("simulated_seconds,addon_ms,budget_ms,ordinary_ms,ordinary_budget_ms,over_budget,ordinary_over_budget\n")
        for _, frame in ipairs(order) do
            local sample = wholeFrames[frame]
            ledger:write(("%.9f,%.9f,%.9f,%.9f,%.2f,%d,%d\n"):format(frame, sample.ms, sample.budget, sample.ordinary,
                sample.base, sample.ms > sample.budget and 1 or 0, sample.ordinary > sample.base and 1 or 0))
        end
        assert(ledger:close())
    end
    -- Optional matched replay. Record the first actual purpose line that
    -- survives settlement, independently of authored text and model readiness.
    local observeAdvice = os.getenv("BBL_MEASURE_PUBLICATION") == "1"
    local measured
    local probe = observeAdvice and dofile("tests/forever_publication_probe.lua")
    if observeAdvice then
        dofile("tests/forever_publication_hooks.lua")(addon, tooltip, H, function() return measured end)
    end
    local function phase(label, input, settle, unchanged, currentResult)
        if pauseGC then
            collectgarbage("collect")
            collectgarbage("stop")
        end
        local before, work = evidence.read(), evidence.work()
        local start, cpu, inputStarted = H.now, evidence.cpu(), inputCpu
        local stats = ui:GetPerformanceStats()
        startFrame, previousSpent = start, stats.timingFrame == start and stats.frameTime or 0
        local compares, explanations, builds, callbacks = counts.compares, counts.explanations, counts.builds, counts.callbacks
        peak, frames, queuePeak = 0, {}, 0
        if os.getenv("BBL_HOVER_TRACE") == "1" then
            frameDetails, heapDelta, heapStart = {}, {}, collectgarbage("count")
        end
        measured = probe and probe(addon,tooltip,currentResult)
        input()
        local first = visible() and 0
        local firstSection, firstAuthored, firstCurrent, final
        local measureBracers = label == "late-item-identity" or label == "storage-first-hover"
        local function observeSection(elapsed)
            local state = tooltip.__bigBisListState
            if measured then measured:observe(elapsed) end
            local checkAuthored = measureBracers and not firstAuthored and state and state.itemId == 280061
            if firstSection and not checkAuthored then return end
            local lines = H.tooltipSectionLines(tooltip)
            if #lines > 1 then firstSection = firstSection or elapsed end
            if checkAuthored then
                local text = table.concat(lines, "\n")
                if text:find("When you need hit", 1, true) then firstAuthored = elapsed end
            end
        end
        observeSection(0)
        if settle then
            for _ = 1, 15 * rate do
                evidence.tick(rate)
                local elapsed = (H.now - start) * 1000
                if not first and visible() then first = elapsed end
                observeSection(elapsed)
                local state = tooltip.__bigBisListState
                if not firstCurrent and currentResult and state and currentResult(state) and visible() then
                    local section = tooltip.__bigBisSection
                    local advice = state.expanded and state.expandedAdvice or state.normalAdvice
                    if advice and section.identity == state.sectionKey and section.signature == advice.signature then
                        firstCurrent = elapsed
                    end
                end
                if not final and state and state.settled and not state.identityPending and visible()
                    and not tooltip.__bigBisSectionRefresh and (not currentResult or currentResult(state)) then
                    final = elapsed
                end
                if first and (not currentResult or final) and not (state and state.job or tooltip.__bigBisSectionRefresh or rating.workScheduled) then break end
            end
        end
        recordFrame()
        local framePeak, overBudget = 0, 0
        local budget = rating:GetFrameBudget()
        local peakAt, late = nil, {}
        for at, ms in pairs(frames) do
            if ms > framePeak then peakAt = at end
            framePeak = math.max(framePeak, ms)
            if ms > budget then overBudget = overBudget + 1; late[#late + 1] = at end
        end
        frames = nil
        local after = evidence.read()
        print(('%s/%s/%s/%dfps %s first_ms=%s callback_max_ms=%.3f total_addon_cpu_ms=%.3f callbacks=%d compares=%d explanations=%d builds=%d scores=%d scans=%d'):format(
            evidence.host, evidence.cache, window, rate, label, first and ('%.2f'):format(first) or '-',
            peak, evidence.cpu() - cpu + inputCpu - inputStarted, counts.callbacks-callbacks, counts.compares-compares,
            counts.explanations-explanations, counts.builds-builds, after.scores-before.scores, after.scans-before.scans))
        print(("%s final_ms=%s frame_max_ms=%.3f frame_budget_ms=%.3f over_budget_frames=%d"):format(label,
            final and ("%.2f"):format(final) or "-", framePeak, budget, overBudget))
        print(("%s first_visible_section_ms=%s first_authored_bracers_ms=%s first_current_purpose_ms=%s max_queued_jobs=%d"):format(label,
            firstSection and ("%.2f"):format(firstSection) or "-",
            firstAuthored and ("%.2f"):format(firstAuthored) or "-",
            firstCurrent and ("%.2f"):format(firstCurrent) or "-", queuePeak))
        if measured then measured:report(label,start); measured = nil end
        if frameDetails then
            local function describe(at)
                local costs = {("lua heap delta KiB=%.1f"):format(heapDelta[at] or 0)}
                for key, value in pairs(frameDetails[at] or {}) do costs[#costs + 1] = ("%s=%.3f"):format(key, value) end
                table.sort(costs)
                return table.concat(costs, "; ")
            end
            if peakAt then print("peak-frame", label, ("%.3f"):format(framePeak), describe(peakAt)) end
            table.sort(late)
            for _, at in ipairs(late) do print("over-budget-frame", label, ("%.3f"):format((at - start) * 1000), describe(at)) end
        end
        frameDetails, heapStart, heapDelta = nil, nil, nil
        evidence.printWork(label .. "-work", work)
        if unchanged and not evidence.baseline then
            assert(counts.compares == compares and counts.explanations == explanations and after.scans == before.scans,
                label .. " restarted settled tooltip work")
        end
        if pauseGC then collectgarbage("restart") end
        return first
    end

    local owner, bagFrame
    local item
    local band = control == "band-workflow" or control == "band-relevant" or control == "adaptive-band"
        or control == "band-redraw-reentrant" or control == "band-pending-bag-event" or control == "band-pending-data"
        or control == "band-native-pending-data"
    local targetId = (band or control == "storage-settings") and 22334 or 280061
    local entry = os.getenv("BBL_HOVER_DECISION_ENTRY")
    if entry then
        assert(control == "adaptive-band" and evidence.cache == "cold" and not cachedHost)
        assert(entry == "login" or entry == "play")
        if os.getenv("BBL_HOVER_DECISION_NEGATIVE") == "1" then targetId = 12344 end
    end
    for _, candidate in ipairs(scene.cache) do
        if candidate.itemID == targetId then item = candidate; break end
        if not band and not item and rating:IsPotentialGear(candidate.itemID, candidate.itemLink) then item = candidate end
    end
    assert(item, "No exact storage item for hover replay")
    if control == "adaptive-band" or control == "band-relevant" then
        -- Both captured rings have no roll, enchant or sockets. Derive the
        -- observer key without priming the addon's link or catalog caches.
        assert(item.itemID == targetId and (targetId == 22334 or targetId == 12344))
        evidence.ringKey = targetId .. ":0:0:0:0:0"
    end
    local function anotherGear()
        for _, candidate in ipairs(scene.cache) do
            if candidate.itemID ~= item.itemID and rating:IsPotentialGear(candidate.itemID, candidate.itemLink) then return candidate end
        end
        error("No second item for row reuse")
    end
    local function managedOwner(entry)
        for _, layout in ipairs(scene.panel.activeLayouts or {}) do
            for _, row in ipairs(layout.buttons or {}) do
                local location = row.BGR and row.BGR.itemLocation
                if cachedHost and row.replayEntry and row.replayEntry.key == entry.key
                    or not cachedHost and location and location.bagID == entry.bagID and location.slotIndex == entry.slotID then
                    return row
                end
            end
        end
    end
    local function refreshBag()
        scene.registry:TriggerEvent("RefreshStateChange", {[scene.host.Constants.RefreshReason.ItemWidgets] = true})
    end
    local function loginForPlay()
        assert(item.itemID == targetId and not evidence.reload, "Wrong cold decision input")
        if entry == "play" then
            -- Keep the bag closed until the first hover. Count every earlier
            -- callback and reject a comparison already prepared during login.
            local started, cpu, misses = H.now, evidence.cpu(), 0
            local key = assert(evidence.ringKey)
            local token = "number:2=" .. #key .. ":" .. key .. ";"
            local notify = rating.onComparisonMiss
            function rating.onComparisonMiss(identity, ...)
                if identity:find(token, 1, true) then misses = misses + 1 end
                if notify then notify(identity, ...) end
            end
            evidence.enterWorld()
            if window == "open" then SlashCmdList.BIGBISLIST("") end
            for _ = 1, rate do evidence.tick(rate) end
            rating.onComparisonMiss = notify
            print(("decision-login elapsed_ms=%.3f callbacks_ms=%.3f scores=%d prior_misses=%d"):format(
                (H.now-started)*1000, evidence.cpu()-cpu, evidence.read().scores, misses))
            assert(misses == 0, "This in-play case was already scored before hover")
        end
    end
    if hosted then
        if entry then loginForPlay() end
        scene.panel.isLive = not cachedHost
        assert(scene.host.Constants.IsForever and not scene.host.Constants.IsClassic, "The initialized host is not Forever")
        local function openManagedBag()
            scene.panel:Show()
            refreshBag()
            owner = assert(managedOwner(item), "The paired Baganator did not expose the measured copy")
        end
        if control == "adaptive-band" and os.getenv("BBL_ADAPTIVE_CASE") == "partial-viewport-contention" then
            evidence.openBagDuringViewport = openManagedBag
        else
            openManagedBag()
        end
    else
        bagFrame = CreateFrame("Frame", nil, UIParent)
        bagFrame.GetID = function() return item.bagID end
        owner = CreateFrame("ItemButton", nil, bagFrame, template)
        owner:Show()
        if band or control == "badge-stability" or control == "storage-settings" then
            owner:SetSize(37, 37)
            owner:SetPoint("CENTER", UIParent)
            owner:SetID(item.slotID)
            bagFrame.EnumerateValidItems = function() return ipairs({owner}) end
            bagFrame.UpdateItems = function() end
            ContainerFrameUtil_EnumerateContainerFrames = function() return ipairs({bagFrame}) end
            if entry == "play" then
                bagFrame:Hide()
                loginForPlay()
                bagFrame:Show()
            end
        end
    end
    local getter = cachedHost and "GetHyperlink" or "GetBagItem"
    if owner then print("bag-button-template", evidence.host, owner.replayTemplate, getter) end
    if evidence.cache == "cached" or evidence.cache == "invalidated" then
        evidence.enterWorld()
        addon.UI:PrepareRememberedWorkspace()
        evidence.drain(rate)
    end
    if window == "open" and control ~= "adaptive-band" then
        if SlashCmdList and SlashCmdList.BIGBISLIST then SlashCmdList.BIGBISLIST("") else ui:Open() end
        evidence.drain(rate)
    elseif window == "combat" then InCombatLockdown = function() return true end end
    H.modifiers.alt = true
    local function bag()
        if hosted then owner = assert(managedOwner(item), item.key)
        else owner:SetID(item.slotID) end
        buttons:Enter(owner, template)
        if tooltip:IsShown() then
            local info = assert(tooltip:GetPrimaryTooltipInfo())
            assert(info.getterName == getter, "The selected bag button used a different tooltip getter")
            local args = info.getterArgs
            if cachedHost then
                assert(rating:SameExactItemLink(item.itemID, args[1], item.itemLink),
                    "Cached button opened a different link: " .. tostring(args[1]) .. " for " .. item.key)
            else assert(args[1] == item.bagID and args[2] == item.slotID, "Live button opened a different slot") end
        end
    end
    local linkOwner = CreateFrame("Frame", nil, UIParent)
    local function link(id)
        buttons:Leave()
        tooltip:SetOwner(linkOwner, "ANCHOR_RIGHT")
        tooltip:SetHyperlink("item:" .. id)
    end
    if control == "equipment-manager" then
        frames, queuePeak = {}, 0
        return dofile("tests/replay_forever_equipment_manager.lua")(evidence, bag, hosted and refreshBag, writeLedger)
    end
    if control == "storage-settings" then
        local function getBadge()
            local row = hosted and assert(managedOwner(item)) or owner
            if hosted then return row.cornerPlugins.big_bis_list end
            for _, frame in ipairs(H.frames) do
                if frame.parent == row and frame.icon and frame.background then return frame end
            end
        end
        local function nativeHover()
            local scores = evidence.read().scores
            bag()
            local info = assert(tooltip:GetPrimaryTooltipInfo())
            assert(info.getterName == "GetBagItem" and info.tooltipData.id == item.itemID,
                "Turning off the badge displaced the native bag tooltip")
            local text = H.tooltipText(tooltip)
            assert(item.itemID == 22334 and text:find("Threat best owned", 1, true)
                and text:find("Survivability downgrade", 1, true) and evidence.read().scores == scores,
                "The storage checkbox displaced the Band's first eligible tooltip advice")
            buttons:Leave()
        end
        return dofile("tests/replay_forever_storage_settings.lua")(H, "bags", getBadge,
            function() evidence.drain(rate) end, nativeHover)
    end
    local firstSaved = os.getenv("BBL_HOVER_FIRST_SAVED")
    local repeatCompare = os.getenv("BBL_HOVER_REPEAT_COMPARE_SESSION") == "1"
    if band then
        local pick = scene.slots["0:13"]
        local conditioned = os.getenv("BBL_HOVER_CONDITIONED_PICK") == "1"
        if entry and targetId == 12344 then assert(item.itemID == 12344 and item.key == "1:9")
        else assert(item.itemID == 22334 and item.key == "1:8") end
        assert(conditioned and not pick or not conditioned and pick and pick.itemID == 2901, "Wrong Mining Pick control input")
    end
    if control == "adaptive-band" then
        return dofile("tests/replay_forever_adaptive.lua")(evidence, item, owner, bag, window, function() buttons:Leave() end)
    end
    if control == "baganator-corners" then
        local start = assert(os.getenv("BBL_HOVER_CORNER_START"))
        assert(hosted and not cachedHost and item.itemID == 280061 and evidence.cache == "cached")
        return dofile("tests/replay_forever_baganator_corners.lua")(evidence, start, item,
            function() return assert(managedOwner(item)) end, bag, function() buttons:Leave() end)
    end
    if control == "baganator-corner-settings" then
        local start = assert(os.getenv("BBL_HOVER_CORNER_START"))
        assert(hosted and not cachedHost and item.itemID == 280061 and evidence.cache == "cached")
        return dofile("tests/replay_forever_baganator_corner_settings.lua")(evidence, start, item,
            function() return assert(managedOwner(item)) end, bag, function() buttons:Leave() end)
    end
    if control == "band-pending-bag-event" or control == "band-pending-data" then
        assert(hosted and not cachedHost and evidence.cache == "cached")
        assert(owner.cornerPlugins.big_bis_list:IsVisible(), "The controlled Band must begin with a settled badge")
        local combatExit = os.getenv("BBL_HOVER_PENDING_COMBAT_EXIT") == "1"
        if combatExit then
            assert(window == "combat" and InCombatLockdown())
            InCombatLockdown = function() return H.inCombat == true end
            H.inCombat = true
            H.fireEvent("PLAYER_REGEN_DISABLED")
        end
        if ledgerPath then
            evidence.tick(rate)
            frames, startFrame, previousSpent, queuePeak = {}, H.now, 0, 0
        end
        local scoringBefore = evidence.read().scores
        local timingBefore = os.getenv("BBL_HOVER_TRACE") == "1" and {}
        local scoreOwners = {}
        local warmBefore = timingBefore and addon.AcquisitionHighlights.warm
        local adviceRestoredBefore = timingBefore and (ui:GetPerformanceStats().adviceRestored or 0)
        local bandJobs = 0
        if timingBefore then
            local score, scoring = addon.ForeverScoring.ScoreLoadout, addon.ForeverScoring
            local ownedAtStart = ui.currentOwned
            function scoring.ScoreLoadout(...)
                local work, owned = rating.work, ui.currentOwned
                local source = work and work.owner or "callback"
                local snapshot = owned == ownedAtStart and "original" or not owned and "absent"
                    or owned.inventoryIncomplete and "partial" or "complete"
                local key = source .. "/" .. snapshot
                scoreOwners[key] = (scoreOwners[key] or 0) + 1
                return score(...)
            end
            local compareStorage = rating.GetStorageComparison
            function rating:GetStorageComparison(context, candidate, position, ...)
                if candidate and candidate.entry and candidate.entry.item_id == item.itemID and position == item.key then
                    bandJobs = bandJobs + 1
                end
                return compareStorage(self, context, candidate, position, ...)
            end
        end
        local itemDataRequests
        local presentationRequests = ui:GetPerformanceStats().itemLoadRequests or 0
        if control == "band-pending-data" then
            itemDataRequests = {}
            C_Item.RequestLoadItemDataByID = function(id)
                itemDataRequests[id] = (itemDataRequests[id] or 0) + 1
            end
        end
        local originalLink = C_Container.GetContainerItemLink
        local originalInfo = C_Container.GetContainerItemInfo
        local originalID, timed = C_Container.GetContainerItemID, ui.RunTimed
        local countHostReads = os.getenv("BBL_HOVER_KNOWN_HOST_ITEM") == "1"
        local knownDraws, extraReads, hostDraw = 0, 0, false
        if countHostReads then
            function ui:RunTimed(kind, callback, ...)
                local _, details = ...
                if kind ~= "Baganator badge" or not details or type(details.itemID) ~= "number" then
                    return timed(self, kind, callback, ...)
                end
                knownDraws = knownDraws + 1
                hostDraw = true
                local result = timed(self, kind, callback, ...)
                hostDraw = false
                return result
            end
            function C_Container.GetContainerItemID(...)
                if hostDraw then extraReads = extraReads + 1 end
                return originalID(...)
            end
        end
        local linkReads = 0
        C_Container.GetContainerItemLink = function()
            linkReads = linkReads + 1
        end
        C_Container.GetContainerItemInfo = function(...)
            local info = originalInfo(...)
            if info then info.hyperlink = nil end
            return info
        end
        Baganator.API.RequestItemButtonsRefresh({scene.host.Constants.RefreshReason.ItemWidgets})
        evidence.tick(rate)
        assert(linkReads >= 20 and not owner.cornerPlugins.big_bis_list:IsVisible(),
            "The pinned Baganator layout did not expose the controlled pending bindings")
        if countHostReads then
            C_Container.GetContainerItemID, ui.RunTimed = originalID, timed
            print("pending-host-known-item-draws-and-native-id-reads", knownDraws, extraReads)
            assert(knownDraws > 0 and extraReads == 0, "A known Baganator item repeated the native ID lookup")
        end
        if itemDataRequests then
            assert(not next(itemDataRequests) and ui:GetPerformanceStats().itemLoadRequests == presentationRequests,
                "A missing bag link started an item request despite cached item facts")
        end
        local reads = linkReads
        if timingBefore then
            for kind, ms in pairs(ui:GetPerformanceStats().totalTimes) do timingBefore[kind] = ms end
        end
        evidence.tick(rate, function()
            H.fireEvent("BAG_UPDATE_DELAYED")
            H.fireEvent("BAG_UPDATE_DELAYED")
            local stats = ui:GetPerformanceStats()
            assert(stats.timingFrame == H.now)
            print("pending-bag-event", #scene.cache, linkReads - reads, stats.frameTime)
            assert(linkReads == reads, "A broad bag event rechecked pending storage rows synchronously")
        end)
        local charged = ui:GetPerformanceStats()
        assert(charged.timingFrame == H.now)
        print("pending-bag-event-frame", charged.frameTime)
        if timingBefore then
            local changes = {}
            for kind, ms in pairs(charged.totalTimes) do
                local delta = ms - (timingBefore[kind] or 0)
                if delta > 0 then changes[#changes + 1] = ("%s=%.3f"):format(kind, delta) end
            end
            table.sort(changes)
            print("pending-bag-event-timing", table.concat(changes, "; "))
        end
        local retry = assert(addon.AcquisitionHighlights.pendingBindingWork, "The broad event did not queue a retry")
        assert(not retry.slices, "Pending storage binding work ran in the broad event frame")
        local retryQueuedAt = H.now
        for _ = 1, rate * 5 do
            if (retry.progress or 0) > 0 then break end
            evidence.tick(rate)
        end
        assert(linkReads > reads and (retry.progress or 0) > 0 and not retry.finished,
            "The queued binding pass was not in progress before the next bag event")
        print("pending-bag-retry-wait-ms", ("%.3f"):format((H.now - retryQueuedAt) * 1000))
        if combatExit then
            local beforeExit = evidence.read().scores
            H.inCombat = false
            H.fireEvent("PLAYER_REGEN_ENABLED")
            evidence.drain(rate)
            local waiting = assert(managedOwner(item))
            assert(not waiting.cornerPlugins.big_bis_list:IsVisible(),
                "Combat ending published the Band while its exact link was unreadable")
            print("pending-combat-exit-awaits-link", evidence.host, evidence.read().scores - beforeExit)
        end
        C_Container.GetContainerItemLink, C_Container.GetContainerItemInfo = originalLink, originalInfo
        H.fireEvent("BAG_UPDATE_DELAYED")
        evidence.drain(rate)
        local returned = assert(managedOwner(item))
        assert(returned.cornerPlugins.big_bis_list:IsVisible(), "An event during pending binding work lost the verified Band badge")
        local scoringBeforeHover = evidence.read().scores
        bag()
        if window == "combat" then
            local draws = native:Postcalls()
            assert(H.tooltipText(tooltip):find("Band of Mending", 1, true))
            evidence.drain(rate, function()
                assert(tooltip:IsShown() and tooltip:GetOwner() == returned and native:Postcalls() == draws,
                    "Pending bag recovery in combat redrew the native tooltip")
            end)
        end
        local text = H.tooltipText(tooltip)
        if timingBefore then
            local warm, state = addon.AcquisitionHighlights.warm, tooltip.__bigBisListState
            print("pending-bag-advice", warm and warm.owned == ui.currentOwned, warm and warm.entries[item.key] ~= nil,
                state and state.adviceStage, ui.workspaceSettled)
            print("pending-bag-advice-reuse", warmBefore and warm and warmBefore.scope and warmBefore.scope == warm.scope,
                (ui:GetPerformanceStats().adviceRestored or 0) - adviceRestoredBefore, bandJobs)
            local counts = {}
            for key, count in pairs(scoreOwners) do counts[#counts + 1] = key .. "=" .. count end
            table.sort(counts)
            print("pending-bag-score-owners", table.concat(counts, "; "))
        end
        assert(text:find("Threat best owned", 1, true) and text:find("Survivability downgrade", 1, true),
            "Bag event recovery lost the exact Band tooltip advice")
        print("pending-bag-event-scoring", scoringBeforeHover - scoringBefore, evidence.read().scores - scoringBeforeHover)
        if itemDataRequests then
            assert(evidence.read().scores == scoringBeforeHover, "The recovered Band hover repeated scoring")
        end
        if ledgerPath then
            -- Include the native tooltip's initial geometry updates in recovery.
            for _ = 1, 2 * rate do evidence.tick(rate) end
            evidence.drain(rate)
            writeLedger()
            frames = nil
            evidence.idle("baganator-pending-bag-event-settled", evidence.duration, rate)
        end
        print("pending-bag-event-recovered", evidence.host)
        return
    end
    if control == "band-native-pending-data" then
        assert(not hosted and window == "closed" and evidence.cache == "cached")
        local widget
        for _, frame in ipairs(H.frames) do
            if frame.parent == owner and frame.icon and frame.background then widget = frame; break end
        end
        assert(widget and widget:IsVisible(), "The native Band must begin with a settled badge")
        local cached, originalLink = C_Item.IsItemDataCachedByID, C_Container.GetContainerItemLink
        local withheld, reads, requests = true, 0, {}
        C_Item.IsItemDataCachedByID = function(id)
            if id == item.itemID then return not withheld end
            return cached(id)
        end
        C_Item.RequestLoadItemDataByID = function(id) requests[id] = (requests[id] or 0) + 1 end
        C_Container.GetContainerItemLink = function(bagId, slotId)
            if bagId == item.bagID and slotId == item.slotID then
                reads = reads + 1
                if withheld then return end
            end
            return originalLink(bagId, slotId)
        end
        bagFrame:Hide()
        bagFrame:Show()
        local firstRequest = requests[item.itemID]
        assert(firstRequest == 1 and not widget:IsVisible(), "The unresolved native Band did not request its matching item data")
        withheld = false
        local before = reads
        H.fireEvent("ITEM_DATA_LOAD_RESULT", 2901, true)
        H.fireEvent("ITEM_DATA_LOAD_RESULT", item.itemID, false)
        assert(before == reads and not widget:IsVisible(), "Unrelated or failed item data resumed the pending native Band")
        H.fireEvent("ITEM_DATA_LOAD_RESULT", item.itemID, true)
        assert(reads > before, "Matching item data did not recheck the physical Band slot")
        evidence.drain(rate)
        local scoringBefore = evidence.read().scores
        bag()
        local text = H.tooltipText(tooltip)
        assert(requests[item.itemID] == firstRequest and widget:IsVisible() and text:find("Threat best owned", 1, true)
            and text:find("Survivability downgrade", 1, true), "Matching item data lost the native Band badge or advice")
        assert(evidence.read().scores == scoringBefore, "The recovered native Band hover repeated scoring")
        print("pending-native-item-data-recovered", firstRequest)
        return
    end
    if control == "host-redraw-reentrant" or control == "band-redraw-reentrant" then
        assert(hosted and not cachedHost and evidence.cache == "cached")
        local tracked = assert(owner.cornerPlugins.big_bis_list)
        assert(tracked:IsVisible(), "The live host must show the settled badge before reuse")
        local replacement
        for _, candidate in ipairs(scene.cache) do
            if candidate.bagID == item.bagID and candidate.itemID ~= item.itemID then
                replacement = candidate
                break
            end
        end
        assert(replacement, "The same bag needs a different reuse target")
        local passes, reboundAt = 0, nil
        local pendingDraws, decisionLookups, checkingPending = 0, 0, false
        local verifyPendingReuse = os.getenv("BBL_HOVER_PENDING_REDRAW_REUSE") == "1"
        local verifyGUIDFallback = os.getenv("BBL_HOVER_GUID_LOCATION_FALLBACK") == "1"
        local rejectedLocations, nativeFallbacks, hostLocation = 0, 0, nil
        local nativeGUID = C_Item.GetItemGUID
        local runTimed, getBadgeScope = ui.RunTimed, rating.GetBadgeScope
        if verifyPendingReuse then
            local observer = addon.BadgeDiagnostics
            function ui:RunTimed(kind, callback, ...)
                local widget, details = ...
                if kind ~= "Baganator badge" or not details then return runTimed(self, kind, callback, ...) end
                local row = widget.itemButton
                local exposure = observer.rows[row]
                local decision = exposure and exposure.dependency
                local location = details.itemLocation
                if not (decision and decision.mark == nil and decision.pending and location
                    and row:GetParent():GetID() == location.bagID and row:GetID() == location.slotIndex
                    and exposure.link == details.itemLink and exposure.guid == details.guid
                    and C_Container.GetContainerItemLink(location.bagID, location.slotIndex) == details.itemLink
                    and C_Item.GetItemGUID(location) == details.guid) then return runTimed(self, kind, callback, ...) end
                checkingPending = true
                pendingDraws = pendingDraws + 1
                local drawn = runTimed(self, kind, callback, ...)
                checkingPending = false
                assert(not drawn, "A pending comparison drew a badge on an unchanged row")
                return drawn
            end
            function rating:GetBadgeScope(...)
                if checkingPending then decisionLookups = decisionLookups + 1 end
                return getBadgeScope(self, ...)
            end
        elseif verifyGUIDFallback then
            function ui:RunTimed(kind, callback, ...)
                local _, details = ...
                if kind ~= "Baganator badge" or not details or details.itemID ~= item.itemID then
                    return runTimed(self, kind, callback, ...)
                end
                hostLocation = details.itemLocation
                local drawn = runTimed(self, kind, callback, ...)
                hostLocation = nil
                return drawn
            end
            function C_Item.GetItemGUID(location)
                if hostLocation and hostLocation == location then
                    rejectedLocations = rejectedLocations + 1
                    error("The fixture withheld the host ItemLocation")
                end
                if hostLocation then
                    assert(location.bagID == hostLocation.bagID and location.slotIndex == hostLocation.slotIndex)
                    nativeFallbacks = nativeFallbacks + 1
                end
                return nativeGUID(location)
            end
        end
        local listener = {}
        local function recycle()
            scene.registry:RegisterCallback("RefreshStateChange", function()
                passes = passes + 1
                if passes ~= 1 then return end
                reboundAt = H.now
                assert(owner.BGR.itemLocation.slotIndex == item.slotID)
                -- The live host has drawn the old binding and is still sending
                -- its refresh event. SetID exposes the new physical slot
                -- before BGR gets its replacement data.
                owner:SetID(replacement.slotID)
                assert(not tracked:IsShown(), "The recycled Baganator row showed its previous glyph")
            end, listener)
            Baganator.API.RequestItemButtonsRefresh({scene.host.Constants.RefreshReason.ItemWidgets})
            for _ = 1, 3 do evidence.tick(rate) end
            scene.registry:UnregisterCallback("RefreshStateChange", listener)
            assert(reboundAt and passes >= 2, "A Baganator rebind inside its queued refresh lost the follow-up layout")
            local restored = assert(managedOwner(item), "The next pinned layout did not restore the recorded slot")
            assert(restored.cornerPlugins.big_bis_list:IsVisible(), "The verified copy lost its glyph after the next layout")
            evidence.drain(rate)
        end
        if ledgerPath then
            -- Start this measurement after the existing work has settled.
            evidence.tick(rate)
            local scores = evidence.read().scores
            phase("baganator-recycled-row", recycle, false)
            assert(evidence.read().scores == scores, "Recycling a settled Baganator row repeated scoring")
            writeLedger()
            evidence.idle("baganator-recycled-row-settled", evidence.duration, rate)
        else recycle() end
        if verifyPendingReuse then
            ui.RunTimed, rating.GetBadgeScope = runTimed, getBadgeScope
            print("stable-pending-badge-redraws", pendingDraws, decisionLookups)
            assert(pendingDraws > 0, "The pinned layout never redrew an unchanged pending comparison")
            assert(decisionLookups == 0, "An unchanged pending badge reentered the decision lookup")
        end
        if verifyGUIDFallback then
            ui.RunTimed, C_Item.GetItemGUID = runTimed, nativeGUID
            print("baganator-guid-location-fallback", rejectedLocations, nativeFallbacks)
            assert(rejectedLocations > 0 and nativeFallbacks >= rejectedLocations,
                "The redraw did not try an independent native GUID read")
        end
        print("host-redraw-reentrant-passed", passes)
        return
    end
    if control == "band-relevant" then
        local id = assert(evidence.relevantRing)
        local key = assert(evidence.ringKey)
        local witness = "number:2=" .. #key .. ":" .. key .. ";"
        local matched, pendingMisses, recoveredMisses = false, 0, 0
        local completeItem = evidence.completeItem
        function evidence.completeItem(readyId)
            if readyId == id then matched = true end
            return completeItem(readyId)
        end
        function rating.onComparisonMiss(recordKey)
            if not recordKey:find(witness, 1, true) then return end
            if matched then recoveredMisses = recoveredMisses + 1
            else pendingMisses = pendingMisses + 1 end
        end
        local function reportMisses()
            assert(evidence.ringKey == rating:GetOwnedCopyKey(item.itemID,item.itemLink))
            print("band-relevant-exact-misses", evidence.host, pendingMisses, recoveredMisses)
            assert(pendingMisses == 0,
                "The cold Band admitted an exact cache miss without its worn-ring facts")
            assert(matched and recoveredMisses > 0, "The matching worn-ring event did not admit the cold Band comparison")
        end
        evidence.enterWorld()
        ui:PrepareRememberedWorkspace()
        local function pendingInventory()
            return ui.currentOwned and rating.snapshot == ui.currentOwned
                and rating.inventory and rating.inventory.pending[id]
        end
        for _ = 1, rate do
            if pendingInventory() then break end
            evidence.tick(rate)
        end
        assert(pendingInventory(), "The captured inventory did not begin the missing equipped ring lookup")
        local observe, delivery
        if not os.getenv("BBL_HOVER_RELEVANT_TIMEOUT") and not os.getenv("BBL_HOVER_UNRESOLVED_RING_COMPARE")
            and not os.getenv("BBL_HOVER_RELEVANT_SETTINGS_ORDER") then
            local newObserver, showsBadge = dofile("tests/forever_band_observer.lua")
            observe, delivery = dofile("tests/replay_forever_decision.lua")(evidence, item, owner, bag, window, nil,
                showsBadge, newObserver("held"), "recovery")
        end
        bag()
        if observe then observe() end
        local state = assert(tooltip.__bigBisListState)
        local postcalls = native:Postcalls()
        local text = H.tooltipText(tooltip)
        assert(state.itemId == 22334 and tooltip:GetOwner() == owner and text:find("Band of Mending", 1, true), text)
        print("band-relevant-before", evidence.host, id, state.adviceStage, tostring(state.settled), text)
        assert(text:find("Waiting for item data: Chivalrous Signet", 1, true)
            and not text:find("Threat best owned", 1, true), "The tooltip did not name the missing equipped ring")
        local entry = {kind = "bags", sourceId = item.key, itemId = item.itemID, link = item.itemLink}
        assert(not rating:AdviceScope(assert(ui.currentOwned), addon:GetTooltipPlayerContext(), entry),
            "A missing equipped ring allowed portable advice")
        H.fireEvent("ITEM_DATA_LOAD_RESULT", 2901, true)
        for _ = 1, 15 do
            evidence.tick(rate)
            if observe then observe() end
        end
        text = H.tooltipText(tooltip)
        assert(text:find("Waiting for item data: Chivalrous Signet", 1, true)
            and not text:find("Threat best owned", 1, true), "An unrelated item event settled the ring comparison")
        if os.getenv("BBL_HOVER_RELEVANT_TIMEOUT") == "1" then
            H.fireEvent("ITEM_DATA_LOAD_RESULT", id, false)
            local exhaustedAt, authoredAtTimeout
            local publications = 0
            for frame = 1, 7 * rate do
                evidence.tick(rate)
                local load = ui.statLoadStates and ui.statLoadStates[id]
                if exhaustedAt then
                    text = H.tooltipText(tooltip)
                    assert(text:find("Item data unavailable: Chivalrous Signet", 1, true)
                        and not text:find("Waiting for item data:", 1, true),
                        "The stationary worn-ring notice missed its first eligible timeout draw at frame " .. frame .. ": " .. text)
                    assert(text:find("Band of Mending", 1, true)
                        and (not authoredAtTimeout or text:find("Modest #370/2464", 1, true))
                        and not text:find("Threat best owned", 1, true) and tooltip:GetOwner() == owner,
                        "The missing worn ring displaced the item or its qualified advice at frame " .. frame .. ": " .. text)
                    publications = publications + 1
                elseif load and load.exhausted then
                    exhaustedAt = frame
                    authoredAtTimeout = H.tooltipText(tooltip):find("Modest #370/2464", 1, true)
                end
            end
            assert(exhaustedAt and exhaustedAt < 7 * rate, "The exact worn-ring request never reached its timeout")
            print("band-relevant-timeout-publications", evidence.host, exhaustedAt, exhaustedAt + 1, publications)
            text = H.tooltipText(tooltip)
            assert(text:find("Band of Mending", 1, true) and text:find("Item data unavailable: Chivalrous Signet", 1, true)
                and not text:find("Waiting for item data:", 1, true), text)
            assert(native:Postcalls() == postcalls and tooltip:GetOwner() == owner, "Timeout moved the native hover")
            print("band-relevant-timed-out", evidence.host, id, text)
        end
        if os.getenv("BBL_HOVER_RELEVANT_REHOVER") == "1" then
            local unavailable = "Item data unavailable: Chivalrous Signet"
            assert(H.tooltipText(tooltip):find(unavailable, 1, true))
            evidence.drain(rate, function()
                assert(tooltip:GetOwner() == owner and H.tooltipText(tooltip):find(unavailable, 1, true))
            end)
            local callbacks, scores = evidence.pendingItemCallbacks(id), evidence.read().scores
            buttons:Leave()
            assert(not tooltip:IsShown())
            bag()
            assert(native:Postcalls() == postcalls + 1 and tooltip:GetOwner() == owner)
            assert(H.tooltipText(tooltip):find(unavailable, 1, true), "The first rehover lost the known failed exact fact")
            for _ = 1, rate do
                evidence.tick(rate)
                local current = assert(tooltip.__bigBisListState)
                assert(current.itemId == 22334 and tooltip:IsShown() and tooltip:GetOwner() == owner
                    and H.tooltipText(tooltip):find("Band of Mending", 1, true)
                    and H.tooltipText(tooltip):find(unavailable, 1, true)
                    and not H.tooltipText(tooltip):find("Threat best owned", 1, true))
            end
            print("rehover-settled", evidence.host, evidence.pendingItemCallbacks(id) - callbacks,
                evidence.read().scores - scores, H.tooltipText(tooltip))
            assert(H.tooltipText(tooltip):find(unavailable, 1, true), "The failed exact fact did not settle after a second hover")
            assert(evidence.pendingItemCallbacks(id) == callbacks, "Rehover requested an exhausted exact fact again")
            assert(evidence.read().scores == scores, "Rehover repeated scoring with the same unavailable fact")
            postcalls = native:Postcalls()
        end
        local visitWorkspace = os.getenv("BBL_HOVER_RELEVANT_WORKSPACE") == "1"
        if visitWorkspace then
            SlashCmdList.BIGBISLIST("")
            for _ = 1, rate do
                if ui.tabButtons and ui.tabButtons.Equipped:IsVisible() then break end
                evidence.tick(rate)
            end
            assert(ui.tabButtons.Equipped:IsVisible())
            ui.tabButtons.Equipped:Click()
            assert(ui:GetSelection().tab == "Equipped" and tooltip:GetOwner() == owner)
            assert(H.tooltipText(tooltip):find("Item data unavailable: Chivalrous Signet", 1, true),
                "My Gear changed the failed bag tooltip before the matching event")
        end
        if os.getenv("BBL_HOVER_UNRESOLVED_RING_COMPARE") == "1" then
            dofile("tests/replay_forever_unresolved_ring_compare.lua")(evidence, owner, id)
            reportMisses()
            return
        end
        local settingsOrder = os.getenv("BBL_HOVER_RELEVANT_SETTINGS_ORDER")
        if settingsOrder then
            dofile("tests/replay_forever_ring_settings.lua")(evidence, owner, id, settingsOrder)
            reportMisses()
            return
        end
        local finish = delivery and delivery()
        local requests = evidence.completeItem(id)
        if observe then observe() end
        evidence.drain(rate, function()
            if observe then observe() end
            if visitWorkspace then
                assert(tooltip:IsShown() and tooltip:GetOwner() == owner and native:Postcalls() == postcalls,
                    "Workspace publication changed the stationary native tooltip")
            end
        end)
        text = H.tooltipText(tooltip)
        if finish then finish() end
        local settled = assert(tooltip.__bigBisListState)
        assert(settled.settled and settled.itemId == 22334 and tooltip:GetOwner() == owner and native:Postcalls() == postcalls,
            "The matching ring event failed to complete the stationary tooltip")
        assert(text:find("Survivability downgrade", 1, true) and text:find("Threat best owned", 1, true)
            and text:find("Band of Mending replaces Chivalrous Signet", 1, true), text)
        assert(rating:AdviceScope(assert(ui.currentOwned), addon:GetTooltipPlayerContext(), entry),
            "The verified ring did not reopen the exact storage-advice scope")
        if visitWorkspace then
            assert(ui.gearFrame:IsVisible(), "My Gear failed to settle after the matching facts")
            SlashCmdList.BIGBISLIST("")
            assert(not ui:IsWindowRequested() and H.tooltipText(tooltip) == text, "Closing My Gear changed the recovered advice")
        end
        print("band-relevant-recovered", evidence.host, id, requests, text)
        reportMisses()
        return
    end
    if control == "band-workflow" and not firstSaved then
        return dofile("tests/replay_forever_band_workflow.lua")(evidence, item, owner, bag, phase)
    end
    if firstSaved then
        local highlights = addon.AcquisitionHighlights
        local scope = rating.AdviceScope
        local parked, waiting
        if firstSaved == "reload" then
            assert(evidence.reload, "A fresh saved-advice process requires the matching seed")
            function rating:AdviceScope(...)
                local warm = highlights.warm
                while waiting and warm and rating.work == warm.job do
                    parked = true
                    rating.work.notBeforeFrame = GetTime()
                    coroutine.yield()
                end
                return scope(self, ...)
            end
            waiting = true
        end
        evidence.enterWorld()
        ui:PrepareRememberedWorkspace()
        if firstSaved == "seed" then
            evidence.drain(rate)
            local warm = assert(highlights.warm)
            local entry = warm.entries[item.key]
            local owned = warm.owned
            local inventory = rating.inventory
            print("seed inputs", item.itemID, warm.scope ~= nil, entry ~= nil, entry and entry.tooltip ~= nil,
                warm.progress.state, owned.inventoryIncomplete, owned.bagsIncomplete, owned.equippedOnly,
                inventory and next(inventory.pending or {}) ~= nil, inventory and next(inventory.unresolvedCopies or {}) ~= nil)
            local seedScope = entry and rating:AdviceScope(warm.owned, warm.player, entry)
            assert(entry and entry.tooltip and seedScope, "The seed did not produce portable advice for the measured item")
            local seedKey = rating:SavedInputKey(entry.kind, entry.sourceId, entry.link, entry.guid)
            local saved = rating:ReadAdvice(warm.owned, seedScope, seedKey, function() return true end)
            assert(saved and saved.tooltip and saved.tooltip.normal, "The seed did not write a valid saved tooltip record")
            if repeatCompare then
                assert(band)
                dofile("tests/replay_forever_band_workflow.lua")(evidence, item, owner, bag, phase, "seed")
                H.fireEvent("PLAYER_LOGOUT")
            end
            evidence.saveSession(assert(os.getenv("BBL_HOVER_FIRST_SAVE_PATH")))
            print("first-draw seed saved", evidence.host, item.itemID)
            return
        end
        local offer, mark
        for _ = 1, 300 do
            evidence.tick(rate)
            offer, mark = highlights:GetTooltipOffer(owner, item.itemID, item.itemLink)
            if parked and (not hosted or offer and mark) then break end
        end
        assert(parked, "The storage-advice producer did not park before publishing")
        assert(not hosted or offer and mark, "The replay needs the exact item with its badge already settled")
        local warm = assert(highlights.warm)
        assert(not (warm.entries[item.key] and warm.entries[item.key].tooltip))
        local scoreCalls = evidence.read().scores
        local readAdvice, requests, hits = rating.ReadAdvice, 0, 0
        local draws = native:Postcalls()
        function rating:ReadAdvice(...)
            requests = requests + 1
            local saved, dependencies = readAdvice(self, ...)
            if saved and saved.tooltip then hits = hits + 1 end
            print("first-storage-read", saved ~= nil, saved and saved.tooltip ~= nil)
            return saved, dependencies
        end
        bag()
        rating.ReadAdvice = readAdvice
        local text = H.tooltipText(tooltip)
        local drawn = tooltip.__bigBisListState
        print("first-storage-draw", drawn and drawn.adviceStage, drawn and drawn.settled, rating.snapshot == warm.owned, text)
        local known = band and text:find("Survivability downgrade", 1, true) and text:find("Threat best owned", 1, true)
            or not band and text:find("When you need hit", 1, true) and text:find("Pre-Raid best owned", 1, true)
        assert(drawn and drawn.itemId == item.itemID and drawn.settled and known,
            "Validated saved advice missed the first eligible tooltip draw")
        assert(evidence.read().scores == scoreCalls, "First draw repeated scoring")
        assert(requests == 1 and hits == 1 and native:Postcalls() - draws == 1,
            "First eligible draw did not use a single matching saved record")
        print("first-draw counters", evidence.host, requests, hits, evidence.read().scores - scoreCalls, native:Postcalls() - draws)
        waiting = false
        evidence.drain(rate)
        print("first-draw saved advice", evidence.host, item.itemID)
        if band and os.getenv("BBL_HOVER_TOOLTIP_SETTINGS") == "1" then
            return dofile("tests/replay_forever_tooltip_settings.lua")(evidence, item, owner, bag,
                function() buttons:Leave() end)
        end
        local routeStart = os.getenv("BBL_HOVER_SURFACE_START")
        if band and routeStart then
            return dofile("tests/replay_forever_storage_routes.lua")(evidence, item, owner, bag, function() buttons:Leave() end, routeStart)
        end
        local settingsStart = os.getenv("BBL_HOVER_STORAGE_SETTINGS_START")
        if band and settingsStart then
            return dofile("tests/replay_forever_storage_settings_routes.lua")(evidence, item, owner, bag,
                function() buttons:Leave() end, settingsStart)
        end
        if band then
            return dofile("tests/replay_forever_band_workflow.lua")(evidence, item, owner, bag, phase,
                repeatCompare and "reload" or nil)
        end
        return
    end
    local checkDiagnostic = control == "tooltip-diagnostic"
    if os.getenv("BBL_HOVER_IDENTITY_TIMEOUT") == "1" or control == "pending-host-binding" or checkDiagnostic then
        assert(not cachedHost, "The GUID-only control requires a location-backed tooltip")
        local function diagnostic(stage, identity)
            if not checkDiagnostic then return end
            local expected = stage and ("Big BiS List: Item %s, GetBagItem/%s/%s · %s"):format(
                identity or item.itemID, item.bagID, item.slotID, stage)
                or "Big BiS List: No bag item tooltip has been observed."
            local text, shown, requested = H.tooltipText(tooltip), tooltip:IsShown(), ui:IsWindowRequested()
            local postcalls, scores = native:Postcalls(), evidence.read().scores
            local messages, original = {}, print
            print = function(message) messages[#messages + 1] = message end
            SlashCmdList.BIGBISLIST("  ToOlTiP  ")
            print = original
            assert(#messages == 1 and messages[1] == expected,
                ("Wrong tooltip diagnostic at %s: expected %q, saw %q"):format(
                    stage or "empty", expected, table.concat(messages, " / ")))
            assert(H.tooltipText(tooltip) == text and tooltip:IsShown() == shown and ui:IsWindowRequested() == requested
                and native:Postcalls() == postcalls and evidence.read().scores == scores,
                "The tooltip diagnostic changed the inspected surface or repeated scoring")
            print("tooltip-diagnostic", evidence.host, stage or "empty", messages[1])
        end
        diagnostic()
        native.partial = item
        bag()
        local loading = "Loading item data…"
        assert(H.tooltipText(tooltip):find(loading, 1, true), "Missing exact identity should show a transient preview")
        local postcalls = native:Postcalls()
        local original = assert(tooltip.__bigBisListState)
        diagnostic("waiting for the exact item link", "unknown")
        if control == "pending-host-binding" then
            assert(hosted and not cachedHost and owner.BGR.itemLocation and owner.BGR.guid == original.nativeGUID,
                "The cold recovery needs an initially verified live Baganator binding")
        end
        H.fireEvent("ITEM_DATA_LOAD_RESULT", item.itemID, false)
        H.fireEvent("GET_ITEM_INFO_RECEIVED", 22334, true)
        diagnostic("waiting for the exact item link", "unknown")
        for _ = 1, 6 * rate do evidence.tick(rate) end
        local text = H.tooltipText(tooltip)
        local timedOut = text:find("Spike Crested Bracers", 1, true) and not text:find(loading, 1, true)
        if control == "pending-host-binding" then
            assert(not owner.BGR.itemLocation and not owner.BGR.guid and ui:GetStorageItemGUID(item.bagID, item.slotID) == original.nativeGUID,
                "The original host did not temporarily omit the location and GUID for the same physical copy")
            assert(timedOut and tooltip.__bigBisListState == original and original.identityPending,
                "A temporary host redraw broke the stationary tooltip timeout")
        else
            assert(timedOut, "Missing identity left stale loading text or hid the native item")
        end
        diagnostic("item link unavailable", "unknown")
        native.partial = nil
        local order = os.getenv("BBL_HOVER_TIMEOUT_REUSE_ORDER")
        if order then
            assert(order == "before" or order == "after")
            local held, button = item, owner
            local function deliver()
                H.fireEvent("ITEM_DATA_LOAD_RESULT", held.itemID, true)
            end
            if order == "before" then
                deliver()
                local woken = assert(tooltip.__bigBisListState)
                assert(woken.itemId == held.itemID and not woken.identityPending and woken.job,
                    "The matching event did not start advice for the original item before reuse")
            end
            item = scene:ReplaceSlot(held, anotherGear())
            if hosted then refreshBag() end
            bag()
            local function checkBinding()
                local state = assert(tooltip.__bigBisListState)
                assert(owner == button and tooltip:IsShown() and tooltip:GetOwner() == button and state.itemId == item.itemID,
                    "A matching event for the timed-out item disturbed the recycled button")
                assert(not H.tooltipText(tooltip):find("Spike Crested Bracers", 1, true),
                    "The recycled button kept the previous item's tooltip")
            end
            checkBinding()
            if order == "after" then deliver() end
            evidence.drain(rate, checkBinding)
            assert(tooltip.__bigBisListState.settled and visible(), "The recycled item's tooltip failed to settle")
            print("timed-out hover row reuse", evidence.host, order)
            return
        end
        H.fireEvent("ITEM_DATA_LOAD_RESULT", item.itemID, true)
        diagnostic("preparing advice")
        evidence.drain(rate)
        text = H.tooltipText(tooltip)
        local resolved = tooltip.__bigBisListState
        assert(resolved and resolved.itemId == item.itemID and resolved.settled and not resolved.identityPending
            and text:find("When you need hit", 1, true) and text:find("Lightforge Bracers", 1, true), text)
        assert(native:Postcalls() == postcalls and tooltip:GetOwner() == owner, "Late identity required a native rehover")
        diagnostic("personal advice")
        if checkDiagnostic then
            SlashCmdList.BIGBISLIST("settings")
            evidence.drain(rate)
            assert(ui.settingsPanel:IsVisible() and tooltip:IsShown() and tooltip:GetOwner() == owner
                and native:Postcalls() == postcalls, "Opening Settings changed the stationary native hover")
            diagnostic("personal advice")
            ui.settingsBackButton:Click()
            evidence.drain(rate)
            assert(not ui.settingsPanel:IsVisible() and tooltip:IsShown() and native:Postcalls() == postcalls,
                "Returning from Settings changed the stationary native hover")
            diagnostic("personal advice")
            buttons:Leave()
            assert(not tooltip:IsShown(), "The host did not close the tooltip when the pointer left")
            diagnostic("personal advice")
        end
        print("identity timeout and matching event recovered", evidence.host)
        return
    end
    if os.getenv("BBL_HOVER_WARM_CANCEL") == "1" then
        -- Suspend a real storage preparation while its actual host button is
        -- hovered, then finish the job without providing its promised section.
        local highlights = addon.AcquisitionHighlights
        evidence.enterWorld()
        evidence.drain(rate)
        local owned = assert(ui.currentOwned)
        highlights.warm = nil
        local prepare, reached = addon.PrepareAdviceTooltip, false
        function addon:PrepareAdviceTooltip(entry, ...)
            if entry.itemId == item.itemID and entry.sourceId == item.key then
                reached = true
                -- The dispatcher can resume a job again within this frame.
                rating.work.notBeforeFrame = GetTime()
                coroutine.yield()
            end
            return prepare(self, entry, ...)
        end
        highlights:WarmOwnedAdvice(owned)
        local warm = assert(highlights.warm)
        for _ = 1, 600 do
            evidence.tick(rate)
            if reached then break end
            -- Test cancellation at this source without first timing the rest of the bag.
            if warm.positions and warm.positions[item.key] then warm.nextSource = item.key end
        end
        assert(reached and warm.buildingSource == item.key,
            ("The owner never parked at %s (current %s, job %s)"):format(item.key, tostring(warm.buildingSource), warm.job.state))
        bag()
        local pending = "Comparing your gear…"
        assert(H.tooltipText(tooltip):find(pending, 1, true), "The host never showed the expected pending preview")
        local postcalls, started = native:Postcalls(), H.now
        addon.PrepareAdviceTooltip = prepare
        if os.getenv("BBL_HOVER_MUTATION") ~= "permanently-pending" then
            warm.job:Cancel("replay cancelled the storage preparation before publishing")
        else
            -- Model a completion that strands the subscribed tooltip.
            warm.job.isCurrent = function() return false end
            addon.ScheduleItemTooltipRefresh = function() end
        end
        for _ = 1, 5 * rate do
            evidence.tick(rate)
            if not H.tooltipText(tooltip):find(pending, 1, true) then break end
        end
        local rendered = H.tooltipText(tooltip)
        print("storage-cancellation", evidence.host, ("%.1f ms"):format((H.now - started) * 1000), rendered)
        assert(not rendered:find(pending, 1, true), "Stationary tooltip remained permanently pending")
        assert(rendered:find("When you need hit", 1, true) and rendered:find("Lightforge Bracers", 1, true), rendered)
        assert(native:Postcalls() == postcalls and tooltip:GetOwner() == owner, "Recovery required a native rehover")
        return
    end
    if cachedHost and evidence.cache == "cached" then
        bag()
        evidence.drain(rate)
        buttons:Leave()
    end
    if os.getenv("BBL_HOVER_BAND_FIRST") == "1" then
        assert(phase("band-only-first-hover", function() link(22334) end, true), "No useful Band advice")
        evidence.drain(rate)
        return
    end
    if not cachedHost and evidence.cache == "cold" then
        assert(item.itemID == 280061, "Spike Crested Bracers are absent from the replay")
        local postcalls
        phase("late-item-identity", function()
            native.missing = item
            bag()
            assert(not tooltip:IsShown(), "A missing native result should close the tooltip")
            native.missing, native.partial = nil, item
            bag()
            local data = assert(tooltip:GetPrimaryTooltipData())
            assert(tooltip:IsShown() and data.guid and not data.hyperlink and not data.id, "Expected a GUID-only native tooltip")
            postcalls = native:Postcalls()
            local prior = H.tooltipText(tooltip)
            H.fireEvent("ITEM_DATA_LOAD_RESULT", 22334, true)
            assert(H.tooltipText(tooltip) == prior, "An unrelated item event changed the tooltip")
            native.partial = nil
            H.fireEvent("ITEM_DATA_LOAD_RESULT", item.itemID, true)
            H.fireEvent("GET_ITEM_INFO_RECEIVED", item.itemID, true)
            assert(native:Postcalls() == postcalls, "Item load rebuilt the native tooltip")
        end, true)
        assert(native:Postcalls() == postcalls, "The stationary tooltip required a native rebuild")
        assert(H.tooltipText(tooltip):find("When you need hit", 1, true), "Matching item events left the stationary bracers tooltip unannotated")
        if os.getenv("BBL_GUID_ONLY_REPLAY") == "1" then return end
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
            local probe = anotherGear()
            native.partial = item
            bag()
            local pending = tooltip.__bigBisListState
            local original, originalOwner = item, owner
            item = scene:ReplaceSlot(original, probe)
            native.partial = nil
            H.fireEvent("ITEM_DATA_LOAD_RESULT", item.itemID, true)
            H.fireEvent("ITEM_DATA_LOAD_RESULT", original.itemID, true)
            assert(tooltip.__bigBisListState == pending and (not pending or pending.identityPending),
                "The old item event changed a recycled native location")
            if hosted then refreshBag(); owner = assert(managedOwner(item)) end
            bag()
            assert(owner == originalOwner, "The live slot replacement did not exercise the same button")
            local current = H.tooltipText(tooltip)
            H.fireEvent("GET_ITEM_INFO_RECEIVED", original.itemID, true)
            assert(evidence.baseline or (tooltip.__bigBisListState.itemId == probe.itemID and H.tooltipText(tooltip) == current),
                "The old item event replaced the new hover")
            buttons:Leave()
            evidence.tick(rate)
            item = scene:ReplaceSlot(item, original)
            if hosted then refreshBag(); owner = assert(managedOwner(item)) end
        end, false)
        buttons:Leave()
    end
    local first = phase("storage-first-hover", function()
        bag()
        if cachedHost then
            local state = assert(tooltip.__bigBisListState)
            assert(not state.unverifiedBank and not state.storageOffer,
                "The cached backpack was treated as an unverified personal bank copy")
        end
    end, true, evidence.cache == "cached")
    assert(first, "No useful gear advice")
    if evidence.cache == "cached" and not evidence.baseline then assert(first == 0, "Prepared advice missed first draw") end
    if cachedHost then
        local text = H.tooltipText(tooltip)
        assert(not text:find("Big BiS List In bags", 1, true) and not text:find("Big BiS List In bank", 1, true),
            "A cached backpack row claimed ownership")
    end
    if cachedHost and os.getenv("BBL_REPLAY_NO_BADGE_CORNER") == "1" then
        assert(not owner.cornerPlugins.big_bis_list, "The badge-free control registered a corner widget")
    end
    evidence.drain(rate)
    if control == "stale-callback" then
        local previous = assert(tooltip.__bigBisListState)
        UnitDefenseSkill = function(unit)
            assert(unit == "player")
            return 300, 1
        end
        H.fireEvent("SKILL_LINES_CHANGED")
        local queued = assert(addon.queuedItemTooltips and addon.queuedItemTooltips[tooltip],
            "The pinned Defense event did not queue advice for the first hover")
        assert(queued.state == previous, "The old binding did not own a queued tooltip update")
        local original, originalOwner = item, owner
        item = scene:ReplaceSlot(original, anotherGear())
        if hosted then refreshBag() end
        bag()
        local rebound = assert(tooltip.__bigBisListState)
        assert(owner == originalOwner and rebound.itemId == item.itemID and rebound ~= previous,
            "The stale callback control did not reuse the same item button")
        evidence.tick(rate)
        assert(tooltip:GetOwner() == originalOwner and tooltip.__bigBisListState == rebound and tooltip:IsShown(),
            "A queued tooltip callback cleared the recycled button's current advice")
        evidence.drain(rate)
        assert(visible(), "No advice settled for the new item")
        print("queued tooltip callback respected the recycled button", evidence.host)
        return
    end
    if control == "badge-stability" then
        local highlights = addon.AcquisitionHighlights
        local function badge()
            local _, mark = highlights:GetTooltipOffer(owner, item.itemID, item.itemLink)
            local widget = hosted and owner.cornerPlugins.big_bis_list
            if not hosted then
                for _, frame in ipairs(H.frames) do
                    if frame.parent == owner and frame.visualKey and frame.icon and frame.background then widget = frame; break end
                end
            end
            assert(mark and widget and widget:IsVisible(), "An unchanged settled badge disappeared")
            return widget.visualKey, widget.icon:GetTexture()
        end
        local visual, texture = badge()
        local before = evidence.read()
        for _ = 1, 5 do
            if hosted then refreshBag() else bagFrame:UpdateItems() end
            evidence.tick(rate)
            local current, art = badge()
            assert(current == visual and art == texture, "An unchanged settled badge changed appearance")
        end
        if hosted then
            local data = assert(owner.BGR)
            local link, location, guid = data.itemLink, data.itemLocation, data.guid
            assert(link and location and owner:GetBagID() == item.bagID and owner:GetID() == item.slotID)
            data.itemLink, data.itemLocation, data.guid = nil, nil, nil
            owner:SetID(item.slotID)
            local current, art = badge()
            assert(current == visual and art == texture, "A host metadata rebuild changed an unchanged settled badge")
            data.itemLink, data.itemLocation, data.guid = link, location, guid
            refreshBag()
            evidence.tick(rate)
            badge()
        end
        assert(evidence.read().scores == before.scores, "An unchanged settled badge repeated scoring")
        print("settled badge survived unchanged host redraws", evidence.host)
        return
    end
    phase("native-rebuild", function()
        local postcalls = native:Postcalls()
        tooltip:RebuildFromTooltipInfo()
        assert(native:Postcalls() == postcalls + 1 and tooltip:GetOwner() == owner and visible(),
            "Rebuilding the tooltip lost the prepared section")
    end, false, true)
    if cachedHost and evidence.cache == "cold" then
        local original = item
        phase("cached-row-reuse", function()
            local previous = H.tooltipText(tooltip)
            owner:SetItemDetails(item)
            assert(H.tooltipText(tooltip) == previous, "The same cached item lost its prepared section")
            item = scene:ReplaceSlot(original, anotherGear())
            refreshBag()
            assert(owner.replayEntry and owner.replayEntry.itemID ~= original.itemID,
                "The cached pool did not rebind the same frame")
            assert(#H.tooltipSectionLines(tooltip) == 0, "A reused cached button kept the old addon section")
            bag()
            H.fireEvent("ITEM_DATA_LOAD_RESULT", original.itemID, true)
            H.fireEvent("GET_ITEM_INFO_RECEIVED", original.itemID, true)
            assert(tooltip.__bigBisListState and tooltip.__bigBisListState.itemId == item.itemID)
            buttons:Leave()
        end, false)
        evidence.tick(rate)
        item = scene:ReplaceSlot(item, original)
        refreshBag()
        bag()
        evidence.drain(rate)
    end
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
                    ui.slotPickerButton:Click()
                    local choice = assert(ui.slotPickerOverlay.popup.slots[slot])
                    assert(choice:IsVisible(), "The active view could not reach the slot filter")
                    choice:Click()
                    ui.slotPickerButton:Click()
                    evidence.tick(rate)
                    evidence.drain(rate)
                    assert(ui.currentWorkspaceTarget.request == request, "Filter replaced the prepared request")
                    assert(tooltip.__bigBisListState and tooltip.__bigBisListState.itemId == item.itemID)
                end
                local after = evidence.read()
                assert(after.scores == before.scores and after.scans == before.scans and after.pages == before.pages
                    and after.checks == before.checks, "Display filters started comparison or inventory preparation")
            end, false, true)
            if os.getenv("BBL_FOREVER_EXACT_HOST_PACKAGE") then
                local previous = ui.currentOwned
                local revision = addon.ForeverScoring.revision
                local expected = item.itemID
                phase("hover-filter-ownership-completion", function()
                    evidence.invalidate()
                    assert(ui.ownershipCheck, "The equipment event did not queue ownership work")
                    ui.slotPickerButton:Click()
                    local hands = assert(ui.slotPickerOverlay.popup.slots.Hands)
                    assert(hands:IsVisible())
                    hands:Click()
                    ui.slotPickerButton:Click()
                    bag()
                end, true, false, function(state)
                    return state.itemId == expected and state.revision ~= revision and ui.currentOwned ~= previous
                end)
                evidence.drain(rate)
                assert(ui.currentOwned ~= previous and not ui.ownershipCheck and visible()
                    and tooltip.__bigBisListState.itemId == expected, "Hover did not settle after filtering and the equipment event")
                print("simultaneous hover, filter and inventory publication", evidence.host)
            end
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
    local function classifyBags(mode)
        local expectationFile = os.getenv("BBL_BAG_EXPECTATIONS")
        local expected = mode ~= "observe" and dofile(assert(expectationFile, "Supply the reviewed private bag expectations"))
        if expected then expected = assert(expected[cachedHost and "cached" or "live"]) end
        local original, eligible = item, 0
        for _, candidate in ipairs(scene.cache) do
            if rating:IsPotentialGear(candidate.itemID, candidate.itemLink) then
                item, eligible = candidate, eligible + 1
                if hosted then owner = assert(managedOwner(item), item.key) end
                bag()
                evidence.drain(rate)
                local state = tooltip.__bigBisListState
                local lines = H.tooltipSectionLines(tooltip)
                local status = not state and "unbound" or state.identityPending and "identity pending"
                    or state.waiting and "comparison pending" or state.adviceStage or "cached advice"
                local rendered = table.concat(lines, "\031")
                local groups = 0
                local section = tooltip.__bigBisSection
                if section and section:IsVisible() then
                    for _, group in ipairs(section.groups) do if group:IsVisible() then groups = groups + 1 end end
                    assert(state and section.identity == state.sectionKey, item.key .. " kept another tooltip's section")
                end
                if state then
                    assert(state.itemId == item.itemID and rating:SameExactItemLink(item.itemID, state.link, item.itemLink),
                        item.key .. " kept another tooltip's binding")
                end
                if expected then
                    local case = assert(expected[item.key], item.key .. " lacks a reviewed expectation")
                    assert(case.id == item.itemID and case.groups == groups and state and not state.identityPending and state.settled,
                        ("%s %d %s groups=%d\n%s"):format(item.key, item.itemID, status, groups, rendered))
                    for _, term in ipairs(case.lines) do assert(rendered:find(term, 1, true), item.key .. " lost " .. term) end
                    if cachedHost then
                        assert(not (state.offer and state.offer.owned) and not rendered:find("Big BiS List In bags", 1, true),
                            item.key .. " treated a cached hyperlink as the player's held copy")
                    end
                end
                local candidate = rating:GetTooltipItem(item.itemID, item.itemLink)
                print("bag-classification", item.key, item.itemID, status, groups,
                    candidate and candidate.status or "-", (rendered:gsub("[\t\r\n]", " ")))
                buttons:Leave()
                assert(not tooltip:IsShown() and #H.tooltipSectionLines(tooltip) == 0, "Mouse-out kept the old section")
            end
        end
        item = original
        print("inventory-count", #scene.cache, eligible)
        assert(eligible == 28 and #scene.cache == 60, "The captured bag inventory changed")
    end
    local classification = os.getenv("BBL_CLASSIFY_BAGS")
    if classification == "observe" or classification == "1" then classifyBags(classification) end
    writeLedger()
end
