-- The physical Band and Mining Pick remain in the captured slots. Only the
-- comparison ledger is cold. Both package revisions take the same host route.
local function watchPendingHostBinding(ui, item)
    local nativeLink, nativeGUID = C_Container.GetContainerItemLink, C_Item.GetItemGUID
    local runTimed = ui.RunTimed
    local previous, checks, draws, binding = nil, 0, 0, false
    function C_Container.GetContainerItemLink(bag, slot)
        if binding and bag == item.bagID and slot == item.slotID then checks = checks + 1 end
        return nativeLink(bag, slot)
    end
    function ui:RunTimed(kind, callback, ...)
        if kind ~= "Baganator badge" then return runTimed(self, kind, callback, ...) end
        local widget, details = ...
        local location = details and details.itemLocation
        if not location or location.bagID ~= item.bagID or location.slotIndex ~= item.slotID
            or details.itemID ~= item.itemID or details.itemLink ~= item.itemLink
            or not details.guid or nativeGUID(location) ~= details.guid
            or nativeLink(location.bagID, location.slotIndex) ~= details.itemLink then
            return runTimed(self, kind, callback, ...)
        end
        binding = previous and previous.widget == widget and previous.details ~= details
            and previous.guid == details.guid and not previous.shown
        if binding then draws = draws + 1 end
        local shown = runTimed(self, kind, callback, ...)
        previous = {widget = widget, details = details, guid = details.guid, shown = shown}
        binding = false
        return shown
    end
    return function()
        ui.RunTimed, C_Container.GetContainerItemLink = runTimed, nativeLink
        print("pending-band-native-witness", draws, checks)
        assert(draws > 0, "The pinned host never redrew the unchanged pending Band with new details")
        assert(checks == 0, "A verified unchanged Baganator copy repeated its native slot lookup")
    end
end

local function savedViewport(evidence, item, witness)
    local H, addon = evidence.harness, BigBiSList
    local ui, rating = addon.UI, addon.ForeverGearRating
    local finishWitness = witness and watchPendingHostBinding(ui, item)
    local character = addon:GetCharacterDB()
    character.recommendationSources = {PR="combined"} -- Match the archived viewport.
    local saved = assert(character.guideComparisons)
    local known = {}
    for scope, records in pairs(saved.comparisons) do
        if scope:match("^result/3/%d+$") then
            known[scope] = {}
            for key in pairs(records) do known[scope][key] = true end
        end
    end
    local repeated, restored, nestedDispatches, synchronousInputs = 0, 0, 0, 0
    local dispatch = rating.DispatchWork
    function rating:DispatchWork(elapsed)
        if not elapsed and ui:IsWindowRequested() and not ui.hasRenderedContent then
            nestedDispatches = nestedDispatches + 1
        end
        return dispatch(self, elapsed)
    end
    local buildBadgeInputs = rating.BuildBadgeInputs
    function rating:BuildBadgeInputs(...)
        if not self.dispatching and ui:IsWindowRequested() and not ui.hasRenderedContent then
            synchronousInputs = synchronousInputs + 1
        end
        return buildBadgeInputs(self, ...)
    end
    function rating.onComparisonMiss(key)
        local scope, record = key:match("/(result/3/%d+)/(.+)$")
        if known[scope] and known[scope][record] then repeated = repeated + 1 end
    end
    local getProjection = rating.GetSavedBrowseProjection
    function rating:GetSavedBrowseProjection(...)
        local result = getProjection(self, ...)
        if result then restored = restored + 1 end
        return result
    end
    local selection, view = character.selection, ui:GetViewState("By Slot")
    local filters = ui:GetFilters("By Slot")
    assert(selection.mode == "endgame" and selection.phase == "PR" and selection.tab == "By Slot"
        and selection.spec == "Protection" and view.availableNow and view.sort == "stat_rank"
        and view.sortDirection == "asc" and view.groupBy == "slot"
        and filters.ownedState == "missing" and filters.hideWorseThanOwned)
    local start, peak, late, first = H.now, 0, 0
    local function frame()
        local stats = ui:GetPerformanceStats()
        if stats.timingFrame == H.now then
            peak = math.max(peak, stats.frameTime)
            if stats.frameTime > 2.000001 then late = late + 1 end
        end
        local model = ui.renderModel
        if not (model and model.complete and model.endgameRequest and model.endgameRequest.validatedRestore) then return end
        assert(model.rowCount == 1 and ui.stickyHeaderMode == "phase" and ui.contentHeaderHost:IsVisible(),
            "The partial restart published the wrong saved table")
        for _, item in ipairs(ui.activeRenderFrames or {}) do
            if ui:IsCurrentRenderFrame(item) and item.boundData then
                assert(item.boundData.item_id == 17045 and item.boundMode == "phase"
                    and item.cells.stat_rank.fullText ~= "" and item.cells.owned.fullText == "Missing",
                    "The partial restart painted different saved gear or columns")
                first = H.now
                break
            end
        end
    end
    evidence.enterWorld()
    SlashCmdList.BIGBISLIST("")
    if evidence.openBagDuringViewport then
        assert(ui:IsWindowRequested() and not ui.hasRenderedContent, "The contention control needs a pending saved viewport")
        evidence.openBagDuringViewport()
    end
    frame()
    for _ = 1, 120 do
        if first then break end
        evidence.tick(evidence.fps)
        frame()
    end
    local viewport = first and (first - start) * 1000
    local withinTarget = viewport ~= nil and viewport <= 100.000001
    print(("adaptive-partial-viewport host=%s viewport_ms=%s peak_ms=%.3f over_2ms=%d restored=%d repeat_misses=%d nested_dispatches=%d synchronous_inputs=%d viewport_limit_met=%s"):format(
        evidence.host, viewport and ("%.3f"):format(viewport) or "-", peak, late, restored, repeated, nestedDispatches,
        synchronousInputs, tostring(withinTarget)))
    assert(nestedDispatches == 0, "A synchronous host draw dispatched saved viewport work")
    assert(synchronousInputs == 0, "A synchronous host draw validated inventory while the saved viewport was pending")
    assert(viewport and restored > 0, "The partial restart missed the prepared viewport")
    assert(repeated == 0, "The saved viewport repeated an exact comparison")
    if finishWitness then
        finishWitness()
    elseif not os.getenv("BBL_ADAPTIVE_VIEWPORT_REPORT_ONLY") then
        assert(withinTarget and late == 0, "The partial restart missed the saved viewport timing target")
    end
    print("adaptive-partial-viewport-behavior=passed")
end

local function watchStorageHoverPriority(evidence, item, enter, leave, mode)
    local H, addon = evidence.harness, BigBiSList
    local first, left
    local prepare = addon.PrepareAdviceTooltip
    function addon:PrepareAdviceTooltip(entry, ...)
        local warm = self.AcquisitionHighlights.warm
        if not first and warm and warm.buildingSource == entry.sourceId then first = entry.sourceId end
        return prepare(self, entry, ...)
    end
    evidence.enterWorld()
    SlashCmdList.BIGBISLIST("")
    enter()
    for _ = 1, 130 * evidence.fps do
        evidence.tick(evidence.fps)
        if mode == "left" and not left and H.tooltipText(GameTooltip):find("Threat best owned", 1, true) then
            leave()
            assert(not GameTooltip:IsShown(), "The actual leave callback kept the storage tooltip open")
            left = true
        end
        if first then break end
    end
    addon.PrepareAdviceTooltip = prepare
    assert(first and (mode ~= "left" or left), "The roster never reached the first owned item after the host control")
    print("hover-priority-first-owned", evidence.host, mode, first, item.key)
    if mode == "active" then
        assert(first == item.key, "The stationary exact hover fell behind other saved advice")
    else
        assert(first ~= item.key, "A departed hover retained priority in the saved advice roster")
    end
end

local function screenBounds(region)
    local scale = region:GetEffectiveScale()
    local left, bottom, right, top = region:GetLeft(), region:GetBottom(), region:GetRight(), region:GetTop()
    if left and bottom and right and top and scale and scale > 0 then
        return left * scale, bottom * scale, right * scale, top * scale
    end
end

local function intersectBounds(frame, left, bottom, right, top)
    local clipLeft, clipBottom, clipRight, clipTop = screenBounds(frame)
    if not clipLeft then return end
    left, bottom = math.max(left, clipLeft), math.max(bottom, clipBottom)
    right, top = math.min(right, clipRight), math.min(top, clipTop)
    if right > left and top > bottom then return left, bottom, right, top end
end

local function showsBadge(art, glyph, visual, viewport)
    if not art or art.visualKey ~= visual or not art:IsVisible() or art:GetEffectiveAlpha() <= 0 then return false end
    local icon = art.icon or art.corner and art.corner.symbol
    local texture = icon and icon:GetTexture()
    if not texture or (icon.iconKey or texture) ~= glyph or not icon:IsVisible() or icon:GetAlpha() <= 0 then
        return false
    end
    local left, bottom, right, top = screenBounds(icon)
    if not left then return false end
    left, bottom, right, top = intersectBounds(UIParent, left, bottom, right, top)
    if left and viewport then left, bottom, right, top = intersectBounds(viewport, left, bottom, right, top) end
    local parent = art:GetParent()
    while left and parent and parent ~= UIParent do
        if parent.DoesClipChildren and parent:DoesClipChildren() then
            left, bottom, right, top = intersectBounds(parent, left, bottom, right, top)
        end
        parent = parent:GetParent()
    end
    return left ~= nil
end

return function(evidence, item, owner, enter, window, leave)
    local H, fps = evidence.harness, evidence.fps
    local addon, tooltip = BigBiSList, GameTooltip
    local ui, rating = addon.UI, addon.ForeverGearRating
    local observer = addon.BadgeDiagnostics
    local mode = os.getenv("BBL_ADAPTIVE_CASE") or "cold"
    if mode == "hover-priority-active" or mode == "hover-priority-left" then
        assert(not evidence.reload and window == "open" and fps == 60)
        return watchStorageHoverPriority(evidence, item, enter, leave, mode:match("priority%-(.+)"))
    end
    if mode == "partial-viewport" or mode == "partial-viewport-witness" or mode == "partial-viewport-contention" then
        local witness = mode == "partial-viewport-witness"
        assert(evidence.reload and window == "closed" and fps == 60 and (not witness or evidence.host == "baganator"))
        return savedViewport(evidence, item, witness)
    end
    assert((mode == "cold" or mode == "protected") and (window == "closed" or window == "open") and not evidence.reload)
    local start, frames, exact, observedKeys = H.now, {}, {}, {}
    local trial = os.getenv("BBL_HOVER_BAND_TRIAL")
    local visible = trial and dofile("tests/forever_band_observer.lua")(trial, os.getenv("BBL_HOVER_DECISION_NEGATIVE") == "1")
    if visible then H.modifiers.alt = trial == "held" end
    local entry = os.getenv("BBL_HOVER_DECISION_ENTRY")
    if entry then
        return dofile("tests/replay_forever_decision.lua")(evidence, item, owner, enter, window, leave,
            showsBadge, assert(visible), entry)
    end
    local publication
    if os.getenv("BBL_MEASURE_PUBLICATION") == "1" then
        publication = dofile("tests/forever_publication_probe.lua")(addon,tooltip)
        dofile("tests/forever_publication_hooks.lua")(addon,tooltip,H,function() return publication end)
    end
    local measureBand = os.getenv("BBL_MEASURE_BAND_WORK") == "1"
    local badgeClock, badgeSample
    if measureBand or os.getenv("BBL_MEASURE_BADGE") == "1" then
        badgeClock, badgeSample = dofile("tests/forever_badge_publication_probe.lua")(addon, item, owner, H, start)
    end
    local firstScore, firstSaved, lastSaved, firstBadge, firstVisible
    local badgeQueueWait, badgeOrigin, scorerQueueWait
    local badgeArt, badgeGlyph, badgeVisual, paintedEntry
    local firstBadgePaint, firstPaintGlyph, lostBadgeFrames = nil, nil, 0
    local hostDraw = observer.RecordHostDraw
    function observer:RecordHostDraw(button, art, mark)
        if button == owner and mark and mark.entry.sourceId == item.key and mark.entry.itemId == item.itemID
            and rating:SameExactItemLink(item.itemID, mark.entry.link, item.itemLink) then
            badgeArt, badgeGlyph, badgeVisual, paintedEntry = art, mark.glyph, mark.visualKey, mark.entry
        end
        return hostDraw(self, button, art, mark)
    end
    local ordinaryHigh, wholeHigh, maximum = 0, 0, 0
    local phaseFrames, requests, scoring, cacheHits, exactScores = 0, 0, 0, 0, 0
    local initialDraws = evidence.native:Postcalls()
    local mainThread, scoringThreads = {}, setmetatable({}, {__mode = "k"})
    local firstDispatch = setmetatable({}, {__mode = "k"})
    local workContinues, combat, inputAt = false, false, -math.huge
    local repeatedKeys, cachedProjectionInPhase, atDispatch = 0, false
    local diagnose = os.getenv("BBL_ADAPTIVE_PROFILE") == "1"
    local costs, peakHeap = {}, diagnose and collectgarbage("count")
    InCombatLockdown = function() return combat end
    local copyKey = assert(rating:GetOwnedCopyKey(item.itemID, item.itemLink))
    local token = "number:2=" .. #copyKey .. ":" .. copyKey .. ";"
    function rating.onComparisonMiss(key)
        if key:find(token, 1, true) then
            local scope, record = key:match("/(result/3/%d+)/(.+)$")
            assert(scope and record, "Cannot identify the exact saved comparison")
            if observedKeys[key] then repeatedKeys = repeatedKeys + 1 end
            observedKeys[key] = true
            exact[#exact + 1] = {scope, record}
        end
    end
    local compare = rating.CompareOnce
    function rating:CompareOnce(context, facts, link, question, held, calculate, ...)
        if facts.id ~= item.itemID then return compare(self, context, facts, link, question, held, calculate, ...) end
        requests = requests + 1
        local function score()
            if not firstScore then
                firstScore = H.now
                local job = rating.work
                if job and job.queuedAt then
                    local dispatched = firstDispatch[job] or job.lastRun or H.now
                    scorerQueueWait = (dispatched - job.queuedAt) * 1000
                end
            end
            scoring = scoring + 1
            local thread = coroutine.running() or mainThread
            local previous = scoringThreads[thread]
            scoringThreads[thread] = true
            local function complete(...)
                scoringThreads[thread] = previous
                return ...
            end
            return complete(calculate())
        end
        return compare(self, context, facts, link, question, held, score, ...)
    end
    local firstLoadout
    local scoreLoadout = addon.ForeverScoring.ScoreLoadout
    function addon.ForeverScoring.ScoreLoadout(...)
        if scoringThreads[coroutine.running() or mainThread] or scoringThreads[rating.sharedComparisonThread] then
            firstLoadout = firstLoadout or H.now
            exactScores = exactScores + 1
        end
        return scoreLoadout(...)
    end
    local read = rating.ReadSavedOpportunity
    function rating:ReadSavedOpportunity(context, facts, ...)
        local value, damage = read(self, context, facts, ...)
        if facts.id == item.itemID and value then cacheHits = cacheHits + 1 end
        return value, damage
    end
    local function hasSelectedVerdicts(text)
        return text and text:find("Survivability downgrade", 1, true)
            and text:find("Threat best owned", 1, true)
    end
    local function hasSelectedDetails(text)
        if not hasSelectedVerdicts(text) then return false end
        local plain = text:gsub("|cn[%w_]+:", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        return plain:find("-12.2 points", 1, true)
            and plain:find("+3 estimated points", 1, true)
            and plain:find("Band of Mending replaces Chivalrous Signet", 1, true) ~= nil
    end
    local bandWork = measureBand and dofile("tests/forever_band_work_probe.lua")(
        evidence, item, tooltip, start, badgeSample, hasSelectedVerdicts, hasSelectedDetails, function()
            return scoringThreads[coroutine.running() or mainThread] or scoringThreads[rating.sharedComparisonThread]
        end)
    local adviceWrites, firstAdvice = {}, nil
    local firstAdvicePath = os.getenv("BBL_ADAPTIVE_FIRST_ADVICE_PATH")
    local saveAdvice = rating.SaveAdvice
    local adviceKey
    function rating:SaveAdvice(owned, scope, key, value, inputs, ...)
        local model = value.tooltip
        if model and not adviceKey and key:find(item.key, 1, true) and key:find("item:22334", 1, true) then
            local guid = ui:GetStorageItemGUID(item.bagID, item.slotID)
            adviceKey = rating:SavedInputKey("bags", item.key, item.itemLink, guid)
        end
        local saved = saveAdvice(self, owned, scope, key, value, inputs, ...)
        if model and key == adviceKey and saved then
            local root = addon:GetCharacterDB().guideComparisons
            local store
            if rating.SavedScopeRecords then store = rating:SavedScopeRecords(root, scope)
            else store = root.comparisons[scope] end
            local record = assert(store[key], "The reported completion has no durable exact advice")
            local settings = addon:GetAccountDB().profile.tooltips
            local complete = not value.unavailable and hasSelectedVerdicts(model.normal and model.normal.signature)
                and (not (settings.compact == false or settings.showAllOnAlt) or hasSelectedDetails(model.expanded and model.expanded.signature))
            local write = {at = H.now, scope = scope, key = key, store = store, record = record, value = value,
                inputs = inputs, sharedNative = self.snapshot == owned and self.inventory and self.inventory.nativeInputs,
                complete = not not complete, scores = exactScores}
            adviceWrites[#adviceWrites + 1] = write
            if complete and not firstAdvice then firstAdvice = write end
        end
        return saved
    end
    local function watchOrdinaryWork(owner, method)
        local run = assert(owner[method])
        owner[method] = function(self, ...)
            local job = rating.work
            if job and job.extendedComparison then cachedProjectionInPhase = true end
            return run(self, ...)
        end
    end
    watchOrdinaryWork(rating, "GetSavedPreparedPage")
    watchOrdinaryWork(ui, "RenderListModel")
    watchOrdinaryWork(ui, "PublishGuidePage")
    local onWork = H.onWork
    H.onWork = function(kind, work)
        local frame = rating.workFrame
        if kind == "frames" and frame and work == frame.scripts.OnUpdate then
            local stats = ui:GetPerformanceStats()
            atDispatch = atDispatch or {}
            atDispatch.at, atDispatch.viewport = H.now, window == "open" and not ui.hasRenderedContent
            atDispatch.spent = stats.timingFrame == H.now and stats.frameTime or 0
        end
        return onWork(kind, work)
    end

    local function observe(elapsed, signal, viewportBefore, activeBefore)
        -- Capture the first advancing dispatch of a worker that remains
        -- queued. A worker first seen inside scoring is running this frame.
        if not firstScore then
            for _, job in ipairs(rating.workQueue or {}) do
                if job.lastRun and not firstDispatch[job] then firstDispatch[job] = job.lastRun end
            end
        end
        local stats = ui:GetPerformanceStats()
        local whole = stats.timingFrame == H.now and stats.frameTime or 0
        local timing = rating.comparisonFrame
        local ordinary = combat and .5 or window == "open" and 2 or .5
        local phase = timing and timing.frame == H.now and timing
        local score, save = phase and phase.score or 0, phase and phase.save or 0
        local allowance = phase and phase.allowance or ordinary
        local used = allowance > ordinary
        local sample = atDispatch and atDispatch.at == H.now and atDispatch
        local viewport = sample and sample.viewport or not sample and viewportBefore
        if used then phaseFrames = phaseFrames + 1 end
        ordinaryHigh = math.max(ordinaryHigh, whole - score - save)
        wholeHigh, maximum = math.max(wholeHigh, whole), math.max(maximum, allowance)
        frames[#frames + 1] = {H.now, elapsed, signal, combat and 1 or 0,
            viewport and 1 or 0,
            H.mouseDown and 1 or 0, H.now - inputAt, ordinary, activeBefore and 1 or 0,
            sample and 1 or 0, sample and sample.spent or 0, phase and phase.eligible or 0, allowance, whole, score, save,
            phase and phase.actual or 0, phase and phase.callbacks or 0}
        if diagnose then
            local heap = collectgarbage("count")
            local over = whole > allowance or whole - score - save > ordinary
            local changes = {}
            for kind, total in pairs(stats.totalTimes or {}) do
                local delta = total - (costs[kind] or 0)
                if over and delta > .025 then changes[#changes + 1] = ("%s=%.3f"):format(kind, delta) end
                costs[kind] = total
            end
            if over then
                table.sort(changes)
                print(("adaptive-profile %.6fs whole=%.3f allowance=%.3f score=%.3f save=%.3f heap_KiB=%+.2f %s"):format(
                    H.now, whole, allowance, score, save, heap - peakHeap, table.concat(changes, ", ")))
            end
            peakHeap = heap
        end
        if publication then publication:observe((H.now-start)*1000) end
        if not firstVisible then
            local state = tooltip.__bigBisListState
            if state and state.settled and state.itemId == item.itemID then
                local text = H.tooltipText(tooltip)
                if hasSelectedDetails(text) or trial == "compact" and hasSelectedVerdicts(text) then firstVisible = H.now end
            end
        end
        local row = observer.rows[owner]
        -- Read the rendered icon after updates. The scheduled probe below can run much later.
        if showsBadge(badgeArt, badgeGlyph, badgeVisual, row and row.panel.viewport) then
            if not firstBadgePaint then firstBadgePaint, firstPaintGlyph = H.now, badgeGlyph end
        elseif firstBadgePaint then
            lostBadgeFrames = lostBadgeFrames + 1
        end
        if visible then
            local now = (H.now - start) * 1000
            local state = tooltip.__bigBisListState
            local current = state and state.itemId == item.itemID and tooltip:GetOwner() == owner
                and rating:SameExactItemLink(item.itemID, state.link, item.itemLink)
                and state.revision == addon.ForeverScoring.revision and not state.identityPending
                and not state.updating and not ui.ownershipUpdating
                and state.ownership == (ui.domainVersions and ui.domainVersions.ownership)
            local lines = tooltip:IsShown() and H.tooltipSectionLines(tooltip) or {}
            -- The diagnostic row can be absent until well after the icon appears.
            local location = owner.BGR and owner.BGR.itemLocation
            local sameSlot = location and location.bagID == item.bagID and location.slotIndex == item.slotID
                or evidence.host == "native" and owner:GetParent():GetID() == item.bagID and owner:GetID() == item.slotID
            local bound = sameSlot and paintedEntry and paintedEntry.sourceId == item.key
                and rating:SameExactItemLink(item.itemID, paintedEntry.link, item.itemLink)
                and (not item.nativeGUID or not paintedEntry.guid or paintedEntry.guid == item.nativeGUID)
            visible:observe(now, #lines > 0 and table.concat(lines, "\n"), current,
                firstBadgePaint and lostBadgeFrames == 0 and badgeGlyph, bound)
        end
        if not firstBadge and row and row.data.outcome == "shown" then
            firstBadge, badgeQueueWait, badgeOrigin = H.now, row.data.queueWaitMs, row.data.origin
        end
        local root = addon:GetCharacterDB().guideComparisons
        for _, record in ipairs(exact) do
            if not record[3] and root and root.comparisons[record[1]] and root.comparisons[record[1]][record[2]] then
                record[3], firstSaved, lastSaved = true, firstSaved or H.now, H.now
            end
        end
        if bandWork then
            bandWork(whole, score, save, requests, scoring, cacheHits, #exact, exactScores,
                firstScore, firstBadgePaint, firstVisible, firstSaved, firstAdvice)
        end
        -- Interrupt after scoring or persistence actually needs the extra time.
        return used and score + save > ordinary + .000001
    end

    evidence.enterWorld()
    if window == "open" then
        inputAt = H.now
        SlashCmdList.BIGBISLIST("")
    end
    enter()
    observe(0, "start", window == "open", rating.workScheduled)
    local protection = {"input", "moving", "held", "slow", "recovering", "combat", "combat", "combat", "left-combat"}
    local protectIndex, seed = nil, os.getenv("BBL_HOVER_FIRST_SAVE_PATH")
    local needsViewport = seed and window == "open"
    local firstAdviceSnapshot, interruptedAtFirst
    local function viewportSaved()
        local target = ui.workspaceTargets and ui.workspaceTargets["endgame/By Slot"]
        local page = target and target.request and target.request.savedDisplayPage
        return page and page.record and page.record.browseProjection
    end
    for _ = 1, 240 * fps do
        local signal = protectIndex and protection[protectIndex] or "steady"
        local elapsed = signal == "slow" and .085 or 1 / fps
        local active = rating.workScheduled
        local pending = window == "open" and not ui.hasRenderedContent
        evidence.tick(1 / elapsed, function()
            if trial == "later" and not visible.alt and visible.personal then
                visible.alt = (H.now - start) * 1000
                H.modifiers.alt = true
                H.fireEvent("MODIFIER_STATE_CHANGED", "LALT", 1)
            end
            H.mouseDown = signal == "held"
            combat = signal == "combat"
            if signal == "input" then
                inputAt = H.now
                H.fireEvent("GLOBAL_MOUSE_DOWN", "LeftButton")
            elseif signal == "moving" then
                H.pointerX, inputAt = 40, H.now
            end
        end)
        local spentExtra = observe(elapsed, signal, pending, active)
        if protectIndex then protectIndex = protectIndex + 1
        elseif mode == "protected" and (spentExtra or fps == 20 and active and firstScore) then protectIndex = 1 end

        if firstAdvicePath and firstAdvice and not firstAdviceSnapshot then
            assert(firstAdvice.store[firstAdvice.key] == firstAdvice.record,
                "A later write replaced the first complete advice in its publication frame")
            interruptedAtFirst = rating.workScheduled or #H.timers > 0
            evidence.saveSession(firstAdvicePath)
            firstAdviceSnapshot = true
        end
        if firstAdvice and firstVisible and firstBadge and firstSaved and (not needsViewport or viewportSaved())
            and (mode ~= "protected" or protectIndex and protectIndex > #protection) then
            workContinues = rating.workScheduled or #H.timers > 0
            if seed and workContinues then
                H.fireEvent("PLAYER_LOGOUT")
                evidence.saveSession(seed)
            end
            break
        end
    end
    if publication then publication:report("captured-band",start) end
    evidence.reportScores("captured-band")
    if firstAdvicePath and firstAdviceSnapshot then evidence.drain(fps) end
    local output = assert(io.open(assert(os.getenv("BBL_HOVER_FRAME_LEDGER")), "w"))
    output:write("seconds,elapsed,signal,combat,viewport_pending,mouse_held,input_age,ordinary_cap,work_pending,dispatch,prior_ms,eligible_cap,allowance_ms,addon_ms,score_ms,save_ms,dispatch_frame_ms,ordinary_callback_ms\n")
    for _, row in ipairs(frames) do
        output:write(("%.9f,%.9f,%s,%d,%d,%d,%.9f,%.2f,%d,%d,%.9f,%.9f,%.9f,%.9f,%.9f,%.9f,%.9f,%.9f\n"):format(unpack(row)))
    end
    assert(output:close())
    local function ms(at) return at and ("%.3f"):format((at - start) * 1000) or "-" end
    local persisted = 0
    for _, record in ipairs(exact) do if record[3] then persisted = persisted + 1 end end
    local function duration(value) return value and ("%.3f"):format(value) or "-" end
    local previous
    for _, write in ipairs(adviceWrites) do
        local inputs, native = write.inputs, {}
        for link, fact in pairs(inputs.native) do
            if not write.sharedNative or write.sharedNative[link] ~= fact then native[link] = fact end
        end
        local dependencies = rating:SavedInputKey(native, inputs.slots, inputs.progression, inputs.quests, inputs.recipes, inputs.standings)
        local contents = rating:SavedInputKey(write.value)
        print(("adaptive-advice-write at_ms=%s complete=%s scope_changed=%s dependencies_changed=%s contents_changed=%s exact_scores=%d"):format(
            ms(write.at), tostring(write.complete), previous and tostring(previous.scope ~= write.scope or previous.key ~= write.key) or "-",
            previous and tostring(previous.dependencies ~= dependencies) or "-",
            previous and tostring(previous.contents ~= contents) or "-", write.scores))
        previous = {scope = write.scope, key = write.key, dependencies = dependencies, contents = contents}
    end
    local lastAdvice = adviceWrites[#adviceWrites]
    local settled = not (rating.workScheduled or #H.timers > 0 or observer.scheduled)
    print(("adaptive-band visible_ms=%s badge_ms=%s queue_ms=%s badge_origin=%s scorer_queue_ms=%s first_score_ms=%s "
        .. "first_saved_ms=%s last_saved_ms=%s first_complete_advice_ms=%s last_advice_write_ms=%s advice_writes=%d "
        .. "advice_observed_until_ms=%s advice_observed_settled=%s requests=%d calculations=%d comparison_hits=%d "
        .. "exact_saved=%d exact_misses=%d score_calls=%d exact_score_calls=%d native_draws=%d "
        .. "extended_frames=%d allowance_ms=%.3f whole_ms=%.3f ordinary_ms=%.3f unfinished=%s "
        .. "badge_visual_ms=%s badge_visual_glyph=%s badge_visual_lost_frames=%d"):format(
        ms(firstVisible), ms(firstBadge), duration(badgeQueueWait), badgeOrigin or "-", duration(scorerQueueWait),
        ms(firstScore), ms(firstSaved), ms(lastSaved), ms(firstAdvice and firstAdvice.at), ms(lastAdvice and lastAdvice.at),
        #adviceWrites, ms(H.now), tostring(settled), requests, scoring,
        cacheHits, persisted, #exact, evidence.read().scores, exactScores, evidence.native:Postcalls() - initialDraws,
        phaseFrames, maximum, wholeHigh, ordinaryHigh, tostring(workContinues == true),
        ms(firstBadgePaint), tostring(firstPaintGlyph or "-"), lostBadgeFrames))
    if visible then
        local passed, delay = visible:result(repeatedKeys)
        assert(firstLoadout and exactScores > 0, "no exact cold score observed")
        print(("band-visible mode=%s section_ms=%.3f personal_ms=%.3f glyph_ms=%.3f alt_ms=%s details_ms=%s "
            .. "alt_delay_ms=%s loadout_ms=%s deadlines=%s"):format(trial, visible.section, visible.personal,
            visible.badge, duration(visible.alt), duration(visible.details), duration(delay), ms(firstLoadout), tostring(passed)))
    end
    if badgeClock then badgeClock(firstBadgePaint and (firstBadgePaint - start) * 1000, firstPaintGlyph) end
    assert(firstBadgePaint, "The actual Band badge glyph never became visible")
    if mode == "cold" then assert(lostBadgeFrames == 0, "The visible Band badge disappeared during the unchanged cold replay") end
    assert(firstScore and firstSaved and firstAdvice and firstBadge and firstVisible,
        "The cold exact Band did not finish its durable and visible advice")
    if firstAdvicePath then
        assert(firstAdviceSnapshot and interruptedAtFirst,
            "The first-advice witness did not capture a complete record with unfinished work")
    end
    assert(firstSaved >= firstScore and persisted > 0 and persisted <= scoring and exactScores > 0,
        "The cold Band comparison did not persist an actual scoring result")
    assert(repeatedKeys == 0, "An identical exact Band comparison scored again")
    assert(not cachedProjectionInPhase, "The saved list projected rows inside an extended comparison phase")
    if seed then
        assert(not needsViewport or viewportSaved(), "The partial run did not write a prepared viewport")
        assert(workContinues, "The partial seed let all work finish before interruption")
    end
    if mode == "protected" then
        assert(protectIndex and protectIndex > #protection, "The protection sequence never interrupted adaptive work")
    end
    if os.getenv("BBL_ADAPTIVE_IDLE") == "1" then
        evidence.drain(fps)
        evidence.idle("adaptive-band-settled", evidence.duration, fps)
    end
end
