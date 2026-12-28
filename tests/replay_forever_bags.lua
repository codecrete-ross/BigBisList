-- Full TOC replay driven by replay_forever_preparation.lua with argument 13 = bags.
-- Open both bag presentations at login, leave the Guide closed and mouse still.
return function(H, addon, fixture, mode)
    local rating, ui = addon.ForeverGearRating, addon.UI
    local highlights = addon.AcquisitionHighlights
    -- The after-dispatch host pass also covers readable inventory in flight.
    if mode == "chest-after" then UnitOnTaxi = function(unit) return unit == "player" end end
    local timing = dofile("tests/forever_badge_timing.lua")(H, addon)
    if tonumber(arg[16]) then highlights.visibleBudgetMs = tonumber(arg[16]) end
    local enforceDeadline = not os.getenv("BBL_COVERAGE_LOG") and (not arg[16] or tonumber(arg[16]) == 1.5)
    local panel = CreateFrame("Frame", nil, UIParent)
    panel:Hide()
    local plugin, visible, native, managed = nil, false, {}, {}
    local now, redraws, queued = 0, 0, false
    local vendor, merchantOffer
    if mode == "vendor-change" then
        merchantOffer = assert(fixture.merchant)
        MerchantFrame = CreateFrame("Frame", nil, UIParent)
        MerchantFrame.selectedTab = 1
        MerchantFrame:Hide()
        vendor = CreateFrame("Button", nil, MerchantFrame)
        vendor.GetID = function() return 1 end
        vendor.hasItem, MERCHANT_ITEMS_PER_PAGE, MerchantItem1ItemButton = true, 1, vendor
        GetMerchantItemLink = function() return merchantOffer.link end
        MerchantFrame_Update = function() end
        C_MerchantFrame = {GetItemInfo = function()
            return {itemID=merchantOffer.id, stackCount=1, numAvailable=-1, isPurchasable=true, isUsable=true}
        end}
    end
    local function draw(button)
        local widget = button.widget
        widget:Hide()
        local result = plugin.update(widget, button.BGR)
        if result then widget:Show() end
        timing:draw(button.source, widget:IsVisible())
        button.pending = result == nil
    end
    Baganator = {Constants = {RefreshReason = {ItemWidgets = "widgets"}}, API = {
        RegisterCornerWidget = function(_, _, update, init) plugin = {update = update, init = init} end,
        IsCornerWidgetActive = function() return true end,
        RequestItemButtonsRefresh = function() timing:requested(); queued = true; redraws = redraws + 1 end,
    }}
    -- Baganator category ShowGroup assigns BGR.itemLocation and calls SetID
    -- when reusing an already visible frame without invoking the widget.
    hooksecurefunc = function(owner, method, callback)
        if type(owner) == "string" then owner, method, callback = _G, owner, method end
        local original = owner[method]
        owner[method] = function(...)
            local args = {original(...)}
            callback(...)
            return unpack(args)
        end
    end
    ContainerFrameUtil_EnumerateContainerFrames = function() return ipairs({panel}) end
    panel.EnumerateValidItems = function() return ipairs(native) end
    panel.UpdateItems = function() end
    GetNumSpecGroups = function() return 2 end
    C_SpecializationInfo = {GetActiveSpecGroup = function() return 1 end}
    addon.DetectPlayerSpec = function()
        return "Retribution", {{displayName="Retribution", icon=135873}, {displayName="Protection", icon=135893}}
    end
    local colors = {{255,255,255}, {30,255,0}, {0,112,221}, {163,53,238}, {255,128,0}}
    GetItemQualityColor = function(quality)
        local rgb = colors[quality] or {157,157,157}
        return rgb[1]/255, rgb[2]/255, rgb[3]/255
    end
    BigBiSListCharDB.forever.tooltipTalentSpecs = {[1] = "Retribution", [2] = "Protection"}
    if mode == "mixed" then
        local saved = assert(BigBiSListCharDB.forever.guideComparisons)
        local removed, positives = 0, {}
        for scope, records in pairs(saved.comparisons) do
            if scope:match("^advice/") then
                local bagKeys = {}
                for key in pairs(records) do
                    if key:find("=4:bags;",1,true) then bagKeys[#bagKeys+1] = key end
                end
                table.sort(bagKeys)
                for index=1,#bagKeys,2 do records[bagKeys[index]]=nil; removed=removed+1 end
            elseif scope:sub(1,6) == "badge/" then
                for key, record in pairs(records) do
                    if record.mark then positives[#positives+1] = {scope, key} end
                end
            end
        end
        assert(removed > 0, "mixed replay requires a seeded bag cache")
        table.sort(positives, function(a,b) return a[1] < b[1] or a[1] == b[1] and a[2] < b[2] end)
        assert(#positives >= 5, "mixed replay requires positive compact decisions")
        -- The old six-badge recording missed three positive decisions. Keep
        -- that workload for the deadline while also exercising the new badges.
        for _, index in ipairs({1, 3, 5}) do
            local location = positives[index]
            saved.comparisons[location[1]][location[2]] = nil
        end
    end
    if mode == "damaged-badges" then
        local broken
        for scope, records in pairs(BigBiSListCharDB.forever.guideComparisons.comparisons) do
            if scope:sub(1, 6) == "badge/" then
                for _, record in pairs(records) do
                    if record.mark and record.mark.result then
                        record.mark.result.delta = {}
                        broken = true
                        break
                    end
                end
            end
            if broken then break end
        end
        assert(broken, "the damaged-record replay needs a confirmed positive")
    end
    fixture.bags[0][21] = fixture.badgeProbe -- Explicit probe in addition to the recorded inventory.
    local emptyChest=mode=="chest-control" or mode=="proof-empty"
    if emptyChest then fixture.equipment[5] = nil end
    local readLink = C_Container.GetContainerItemLink
    local partial = mode == "partial"
    C_Container.GetContainerItemLink = function(bag, slot)
        if partial and bag == 1 and slot == 2 then return nil end
        return readLink(bag, slot)
    end
    local started = H.now
    local comparisons, scans, scores = 0, 0, 0
    local function count(owner, method, hit)
        local original = owner[method]
        owner[method] = function(...) hit(); return original(...) end
    end
    local currentBadgeComparisons = 0
    local compareStorage = rating.GetStorageComparison
    function rating:GetStorageComparison(context, item, source, guid, badgeOnly)
        comparisons = comparisons + 1
        local result = compareStorage(self, context, item, source, guid, badgeOnly)
        if mode == "mixed" and badgeOnly and result and result.delta and result.placement and not result.forecast then
            assert(result.placement.rank == nil, "A current badge calculated a reference rank for its tooltip")
            currentBadgeComparisons = currentBadgeComparisons + 1
        end
        return result
    end
    count(rating, "GetGuideTargetVerdict", function() scans = scans + 1 end)
    count(rating, "GetGuideTargetPage", function() scans = scans + 1 end)
    count(rating, "GetGearScore", function() scans = scans + 1 end)
    count(addon.ForeverScoring, "ScoreLoadout", function() scores = scores + 1 end)
    local function open()
        assert(plugin and not (ui.frame and ui.frame:IsVisible()))
        for bag = 0, 4 do
            for slot = 1, C_Container.GetContainerNumSlots(bag) do
                local item = fixture.bags[bag] and fixture.bags[bag][slot]
                if item then
                    local button = CreateFrame("Button", nil, panel)
                    button.GetBagID = function() return bag end
                    button.GetID = function() return slot end
                    button.item, button.source = item, bag .. ":" .. slot
                    native[#native+1] = button
                    local category = CreateFrame("Button", nil, panel)
                    category.SetID = function(self, index) self.index = index end
                    category.BGR = {itemID = item.id, itemLink = item.link, itemLocation = {bagID = bag, slotIndex = slot}}
                    category.item, category.source, category.widget = item, button.source, plugin.init(category)
                    managed[#managed+1] = category
                end
            end
        end
        panel:Show()
        for _, button in ipairs(managed) do draw(button) end
        visible = true
    end
    local function shownBadge(button, managedButton)
        if managedButton then return button.widget:IsVisible() end
        local badge = button:GetChildren()
        return badge and badge:IsVisible() and badge.visualKey ~= nil
    end
    local expectedArt = fixture.art
    local function heldBadge(button, managedButton)
        if not shownBadge(button, managedButton) then return false end
        local badge = managedButton and button.widget or button:GetChildren()
        local expectedIcon, expectedColor = expectedArt(button.item.id)
        H.expectBadgeArt(badge, badge.icon, expectedIcon)
        local color = badge.background.colorTexture
        local paintedColor = string.format("%d/%d/%d", color[1]*255+0.5, color[2]*255+0.5, color[3]*255+0.5)
        assert(paintedColor == expectedColor, string.format("incorrect tier at first exposure of %s: got %s, expected %s",
            button.source, paintedColor, expectedColor))
        return true
    end
    local function serialize(value)
        if type(value) == "string" then return string.format("%q", value) end
        if type(value) ~= "table" then return tostring(value) end
        local out = {}
        for key, child in pairs(value) do out[#out+1] = "[" .. serialize(key) .. "]=" .. serialize(child) end
        return "{" .. table.concat(out, ",") .. "}"
    end
    return function(fps, seconds, char, _, savePath, old)
        local _, build = GetBuildInfo()
        local first, ready, paints, maxLag, costs = {}, {}, {}, {native=0,managed=0}, {}
        local loadWait, readableFrame, firstVerdict, firstDraw
        local initial = os.clock()
        local expected = {}
        for source, itemId in pairs(fixture.expectedBadges) do expected[source] = itemId end
        if emptyChest then expected["0:10"], expected["0:21"] = 942010, 942021 end
        local exposure = {native = {}, managed = {}}
        local exposureTimes, drawErrors, timingMisses = {}, {}, {}
        local allDrawn = false
        local function recordTimingMiss(case, actual, limit)
            if actual > limit then
                local detail = string.format("%s\tobserved=%d\tlimit=%d", case, actual, limit)
                timingMisses[#timingMisses + 1] = detail
                print("bag_timing_miss", detail)
            end
        end
        local function checkExposureDeadline(case, actual, oldFrames, oldShare)
            local currentShare = math.min(rating:GetFrameBudget(), highlights.visibleBudgetMs)
            local limit = math.ceil(oldFrames * math.max(1, oldShare / currentShare))
            print(string.format("recorded deadline case=%s observed=%d historical=%d capped=%d share_ms=%.2f",
                case, actual, oldFrames, limit, currentShare))
            recordTimingMiss(case, actual, limit)
        end
        local intervals = {1/144, 1/20, 1/60, 1/240, 1/30}
        local function advance(frame)
            timing:nextFrame((mode == "variable" or arg[15] == "variable") and intervals[(frame-1) % #intervals+1] or 1/fps)
        end
        local countExpected = 0
        for _ in pairs(expected) do countExpected = countExpected + 1 end
        local seedTargetMet, seedLastFrame, seedDeadline
        local function observe(frame)
            for kind, buttons in pairs({native = native, managed = managed}) do
                for index, button in ipairs(buttons) do
                    local shown = shownBadge(button, kind=="managed")
                    if shown and not expected[button.source] then error("Unexpected badge at "..button.source) end
                    if exposure[kind][index] and not shown then error(kind.." lost badge at "..button.source) end
                    if shown and heldBadge(button, kind=="managed") and not exposure[kind][index] then
                        exposure[kind][index] = frame
                        exposureTimes[frame] = (H.now - started) * 1000
                    end
                end
            end
            for index, button in ipairs(native) do
                if expected[button.source] then
                    timing:seen(button.source, exposure.native[index] ~= nil, exposure.managed[index] ~= nil)
                end
            end
            if not fixture.historical and timing:complete(countExpected) then
                allDrawn = true
                local measured = timing:report(mode, fps, (loadWait or 0)*1000)
                if enforceDeadline then
                    if mode == "mixed" then
                        if measured.firstFrame ~= 0 then
                            drawErrors[#drawErrors + 1] = "The mixed cache missed its first available draw"
                        end
                        checkExposureDeadline("partial cache draw", measured.lastFrame, 48, 1.5)
                    elseif mode == "partial" then
                        assert(readableFrame, "The exact link never became readable")
                        checkExposureDeadline("late exact link recovery", measured.lastFrame - readableFrame, 30, 1.5)
                    elseif mode == "seed" then
                        -- The cold control starts with the addon window closed.
                        -- Allow the reduced per-frame share while continuing to
                        -- bound the wait and report the actual frame count.
                        seedDeadline = rating:GetFrameBudget() <= 0.5 and 240 or 180
                        seedLastFrame = measured.lastFrame
                        seedTargetMet = seedLastFrame <= seedDeadline
                    end
                end
            end
        end
        local function addonSpent()
            local perf = ui:GetPerformanceStats()
            return perf.timingFrame == H.now and perf.frameTime or 0
        end
        local beforeDraw = addonSpent()
        local observer = addon.BadgeDiagnostics
        local beforeTrace = observer and observer.traceMs or 0
        timing:start()
        open()
        print(string.format("open_cpu_ms=%.3f traced_addon_ms=%.3f observer_ms=%.3f", (os.clock()-initial)*1000,
            addonSpent() - beforeDraw, (observer and observer.traceMs or 0) - beforeTrace))
        observe(0)
        print("initial draw", "native", #native, "held comparisons", comparisons, "candidate scans", scans, "scores", scores)
        local restored = mode == "reload" or mode == "relog" or mode == "login" or mode == "variable"
        if restored and (comparisons ~= 0 or scans ~= 0 or scores ~= 0) then
            drawErrors[#drawErrors + 1] = "first host draw repeated a comparison or score"
        end
        for frame = 1, fps * seconds do
            advance(frame)
            now = H.now - started
            if partial and now >= 0.75 then
                partial, readableFrame, loadWait = false, frame, now
                H.fireEvent("GET_ITEM_INFO_RECEIVED", fixture.bags[1][2].id, true)
                H.fireEvent("BAG_UPDATE_DELAYED")
            end
            local repaint = queued
            queued = false
            if repaint then timing:hostPass() end
            for _, button in ipairs(managed) do if repaint or button.pending then draw(button) end end
            H.tick()
            observe(frame)
            local stats = ui:GetPerformanceStats()
            costs[#costs+1] = stats.timingFrame == H.now and stats.frameTime or 0
            local warm = highlights.warm
            for index, button in ipairs(managed) do
                local entry = warm and warm.entries[button.source]
                if entry and entry.mark then
                    if not ready[button.source] then ready[button.source] = frame end
                    firstVerdict = firstVerdict or now
                    for _, kind in ipairs({"native", "managed"}) do
                        if shownBadge(kind == "native" and native[index] or button, kind=="managed") then
                            firstDraw = firstDraw or now
                            local key = kind .. "/" .. button.source
                            if not paints[key] then
                                paints[key] = frame
                                maxLag[kind] = math.max(maxLag[kind], frame-ready[button.source])
                                print(string.format("paint %s %d %s ready=%.3f visible=%.3f", kind, entry.itemId,
                                    button.source, ready[button.source]/fps, frame/fps))
                            end
                        end
                    end
                end
            end
            if warm and warm.settled and frame > fps then
                first.settled = first.settled or frame
                local complete = true
                for source in pairs(ready) do
                    if not paints["native/"..source] or not paints["managed/"..source] then complete = false end
                end
                if (fixture.historical or allDrawn) and complete and frame - first.settled >= 3 then break end
            end
        end
        assert(visible and #(H.errors or {}) == 0, table.concat(H.errors or {}, "\n"))
        assert(not (ui.frame and ui.frame:IsVisible()), "addon window opened during bag replay")
        local hosts={}
        for index,button in ipairs(managed) do
            assert(button.source==native[index].source and native[index].item.id==button.item.id)
            hosts[button.source]=button.item.id
        end
        fixture.audit(addon,hosts,expected)
        if fixture.historical then
            assert(first.settled and not next(ready) and not firstDraw)
            fixture.verifyHistory(addon)
            return
        end
        if mode == "mixed" then assert(currentBadgeComparisons > 0, "No missing current badge was compared") end
        -- Check the held copy, spec glyph and evidence tier for this exact inventory.
        for kind, buttons in pairs({native = native, managed = managed}) do
            local first, last, missing = nil, nil, 0
            for index, button in ipairs(buttons) do
                if expected[button.source] then
                    local frame = exposure[kind][index]
                    if frame then first, last = math.min(first or frame, frame), math.max(last or frame, frame)
                    else missing = missing + 1 end
                end
            end
            print("host exposure", kind, "first frame", first, "last frame", last, "unshown", missing,
                "badge saves", ui:GetPerformanceStats().badgeSaved, "badge hits", ui:GetPerformanceStats().badgeRestored)
            print(table.concat({"bag-host-exposure", build, fps, mode, kind, #buttons, countExpected,
                tostring(first), tostring(last), first and ("%.3f"):format(exposureTimes[first]) or "unavailable",
                last and ("%.3f"):format(exposureTimes[last]) or "unavailable", missing}, "\t"))
            if restored then
                if last ~= 0 or missing ~= 0 then
                    drawErrors[#drawErrors + 1] = "unchanged held gear missed first " .. kind .. " draw"
                end
            elseif mode == "mixed" then
                assert(last and missing == 0, "missing badge with mixed inventory")
            elseif mode == "partial" then
                for index, button in ipairs(buttons) do
                    if button.source == "1:2" then
                        local at = exposure[kind][index]
                        print("late exact link", kind, "readable", readableFrame, "shown", at)
                        assert(at and at >= readableFrame, "badge failed exact-link recovery")
                    end
                end
            end
        end
        if restored and scores ~= 0 then
            drawErrors[#drawErrors + 1] = "unchanged recorded inventory repeated scoring through settlement"
        end
        local performance = ui:GetPerformanceStats()
        print(table.concat({"bag-work-totals", build, fps, mode, tostring(first.settled), comparisons, scans, scores,
            performance.badgeRestored or 0, performance.adviceRestored or 0, ("%.3f"):format(now * 1000)}, "\t"))
        local count, ids = 0, {}
        for _, button in ipairs(managed) do
            if ready[button.source] then
                count = count + 1
                assert(paints["native/"..button.source] and paints["managed/"..button.source], "missing visible " .. button.source)
                ids[#ids+1] = button.item.id
                local _, mark = highlights:GetTooltipOffer(button, button.item.id, button.item.link)
                assert(mark and mark.spec and mark.result, "missing published verdict at " .. button.source)
                local rgba = button.widget.background.colorTexture
                local id = button.item.id
                local icon, color = expectedArt(id)
                local paintedColor = string.format("%d/%d/%d", math.floor(rgba[1]*255+.5), math.floor(rgba[2]*255+.5), math.floor(rgba[3]*255+.5))
                assert(expected[button.source] == id and mark.result.status == "best_owned" and button.widget.icon:GetTexture() == icon
                    and paintedColor == color,
                    "changed badge decision at " .. button.source)
                expected[button.source] = nil
                print(string.format("decision %s %d %s %s icon=%s tier=%s", button.source, id,
                    mark.spec.name, tostring(mark.result.status), tostring(button.widget.icon:GetTexture()), paintedColor))
            end
        end
        table.sort(ids)
        assert(not next(expected), "missing a previously qualifying badge at " .. tostring(next(expected)))
        if mode == "chest-control" then
            assert(ready["0:21"] and paints["native/0:21"] and paints["managed/0:21"],
                "eligible Cutthroat Chestguard missing from a visible slot")
        end
        local before, beforeScans, beforeScores = comparisons, scans, scores
        panel:Hide()
        panel:Show()
        for _, button in ipairs(managed) do draw(button) end
        panel:UpdateItems()
        for index, button in ipairs(managed) do
            if ready[button.source] then
                assert(shownBadge(button, true) and shownBadge(native[index], false), "reopen missed first draw: " .. button.source)
            end
        end
        assert(comparisons == before and scans == beforeScans and scores == beforeScores, "validated bag draw repeated scoring or candidate scan")
        local diagnostics = highlights.adviceProgress
        if not old then
            assert(diagnostics.verdictsReady and diagnostics.redrawRequests and diagnostics.visiblePublications,
                "bag publication diagnostics missing")
        end
        print("ready/redraw/visible", diagnostics.verdictsReady, diagnostics.redrawRequests, diagnostics.visiblePublications,
            "saved_hits", ui:GetPerformanceStats().adviceRestored or 0)
        if mode == "reload" or mode == "mixed" then
            assert((ui:GetPerformanceStats().adviceRestored or 0) > 0, "reload did not validate saved advice")
            if mode == "mixed" then assert((ui:GetPerformanceStats().adviceMisses or 0) > 0, "mixed cache lacked a miss") end
        end
        local overBg, overInteraction = 0, 0
        for _, v in ipairs(costs) do
            if v > 0.5 then overBg = overBg + 1 end
            if v > 4 then overInteraction = overInteraction + 1 end
        end
        table.sort(costs)
        print(string.format("fps=%d mode=%s badges=%d verdicts=%s wait_s=%.3f ready_s=%s painted_s=%s lag_frames=%d/%d redraws=%d repeated_scans=0 repeated_scoring=0 p95_ms=%.3f peak_ms=%.3f over_0_5=%d over_4=%d",
            fps, mode, count, table.concat(ids, ","), loadWait or 0, tostring(firstVerdict), tostring(firstDraw),
            maxLag.native, maxLag.managed, redraws, costs[math.ceil(#costs*0.95)], costs[#costs], overBg, overInteraction))
        if not first.settled then
            for _, job in ipairs(rating.workQueue or {}) do
                print("unfinished bag work", job.owner, job.state, job.slices, job.progress, job.nextReserveMs)
            end
        end
        assert(count > 0 and first.settled, "bag advice did not finish")
        if not old then assert(maxLag.native <= 1 and maxLag.managed <= 1, "publication missed next widget pass") end
        assert(#drawErrors == 0, table.concat(drawErrors, "\n"))
        if vendor then
            local at, scoreCount = H.now, scores
            timing:start()
            MerchantFrame:Show()
            H.fireEvent("MERCHANT_SHOW")
            MerchantFrame_Update()
            local firstDraw
            for frame = 0, 90 * fps do
                if shownBadge(vendor, false) then firstDraw = frame; timing:seen("vendor", true, true); break end
                advance(frame+1)
                H.tick()
            end
            local entry, mark = highlights:GetTooltipOffer(vendor, merchantOffer.id, merchantOffer.link)
            print(string.format("unseen vendor item=%d fps=%d first_earned_frame=%s elapsed_ms=%.2f scores=%d spec=%s",
                merchantOffer.id, fps, tostring(firstDraw), (H.now-at)*1000, scores-scoreCount, tostring(mark and mark.spec.name)))
            assert(entry and mark and mark.spec.name == "Retribution" and vendor:GetChildren().corner.symbol:GetTexture() == 135873,
                "the stronger two-hander never displayed its Retribution badge")
            timing:report("offer", fps)
            if enforceDeadline then
                checkExposureDeadline("new merchant comparison", assert(firstDraw), 10, 4.25)
            end
        elseif mode == "chest-profile" then
            fixture.equipment[5] = nil
            local previous = assert(ui.currentOwned)
            local started = debugprofilestop()
            local inventory = ui:BuildOwnedItems(false, nil, previous, {equipment = {[5] = true}})
            local snapshotMs = debugprofilestop() - started
            local player = addon:GetTooltipPlayerContext()
            ui.currentOwned = inventory
            addon.ForeverScoring:Invalidate()
            local profileJob = {visibleBadge = true}
            rating.work = profileJob
            local scoreMs, calls = 0, 0
            local score = addon.ForeverScoring.ScoreLoadout
            addon.ForeverScoring.ScoreLoadout = function(...)
                local before = debugprofilestop()
                local points, explanations, applied, sets, breakdown = score(...)
                scoreMs, calls = scoreMs + debugprofilestop() - before, calls + 1
                return points, explanations, applied, sets, breakdown
            end
            for _, spec in ipairs(player.specs) do
                local before = debugprofilestop()
                local context = assert(rating:GetContext(player.class, spec.name, player.phase, player.level, inventory))
                local contextMs = debugprofilestop() - before
                for _, slot in ipairs({10, 21}) do
                    local copy = assert(fixture.bags[0][slot])
                    local candidate = assert(rating:GetTooltipItem(copy.id, copy.link))
                    local priorMs, priorCalls = scoreMs, calls
                    before = debugprofilestop()
                    local result = assert(rating:GetStorageComparison(context, candidate, "0:" .. slot))
                    print(string.format("direct held comparison spec=%s item=%d snapshot_ms=%.3f context_ms=%.3f verdict_ms=%.3f ScoreLoadout_ms=%.3f score_calls=%d gain=%s",
                        spec.name, copy.id, snapshotMs, contextMs, debugprofilestop() - before, scoreMs - priorMs, calls - priorCalls,
                        tostring(result.equipSwap and result.equipSwap.delta or result.delta)))
                end
            end
            addon.ForeverScoring.ScoreLoadout, rating.work = score, nil
        elseif mode == "chest-change" or mode == "chest-after" or mode == "chest-overlap" then
            local paused, released, previousOwned
            local bank = addon.BaganatorBank
            local prepareBank = bank.Prepare
            if mode == "chest-overlap" then
                function bank:Prepare(inputs)
                    prepareBank(self, inputs)
                    if not paused and rating.work == highlights.inputJob then
                        paused = true
                        while not released do
                            rating.work.notBeforeFrame = GetTime()
                            coroutine.yield()
                        end
                    end
                end
                highlights:InvalidateStorage()
                for frame = 1, 120 do
                    advance(frame)
                    H.tick()
                    if paused then break end
                end
                assert(paused, "Badge input job never paused with the old inventory")
                previousOwned = ui.currentOwned
            end
            local at, startScores = H.now, scores
            local retained, capChecks, repeated = {}, {}, 0
            local independent = {["0:3"]=true, ["0:6"]=true, ["1:2"]=true, ["2:10"]=true}
            for i, button in ipairs(managed) do
                -- Removing the chest also removes 1% Hit. Recheck the Neck
                -- and Trinket separately from four Hit-independent gains.
                if ready[button.source] and independent[button.source] then retained[i] = button.source end
            end
            local compare = rating.GetStorageComparison
            function rating:GetStorageComparison(context, candidate, source, ...)
                for _, held in pairs(retained) do if source == held then repeated = repeated + 1 end end
                if source == "0:5" or source == "1:4" then capChecks[source] = true end
                return compare(self, context, candidate, source, ...)
            end
            local function stillDrawn(frame)
                for index, source in pairs(retained) do
                    assert(heldBadge(native[index], false) and heldBadge(managed[index], true),
                        "previously earned badge disappeared at " .. source .. " on frame " .. frame)
                end
            end
            timing:start()
            local elapsed, resultFrame, totalCost, peakCost = 0, nil, 0, 0
            fixture.equipment[5] = nil
            H.fireEvent("PLAYER_EQUIPMENT_CHANGED", 5, false)
            panel:UpdateItems()
            stillDrawn(0)
            for frame = 1, fps * 90 do
                advance(frame)
                local repaint = queued
                queued = false
                if repaint and mode ~= "chest-after" then timing:hostPass(); for _, button in ipairs(managed) do draw(button) end end
                H.tick()
                if paused and not released and ui.currentOwned ~= previousOwned then
                    local chest = ui.currentOwned.equippedSlots.Chest
                    if not (chest and chest.item_id) then released = true end
                end
                if mode == "chest-after" and (repaint or queued) then
                    queued = false
                    timing:hostPass()
                    for _, button in ipairs(managed) do draw(button) end
                end
                local stats = ui:GetPerformanceStats()
                stillDrawn(frame)
                local cost = stats.timingFrame == H.now and stats.frameTime or 0
                totalCost, peakCost = totalCost + cost, math.max(peakCost, cost)
                local earned = 0
                for index, button in ipairs(managed) do
                    if button.source == "0:10" or button.source == "0:21" then
                        local nativeShown, managedShown = heldBadge(native[index], false), heldBadge(button, true)
                        timing:seen(button.source, nativeShown, managedShown)
                        if nativeShown and managedShown then earned = earned + 1 end
                    end
                end
                if earned == 2 then resultFrame, elapsed = frame, (H.now - at) * 1000; break end
            end
            if paused then bank.Prepare = prepareBank end
            print(string.format("%s fps=%d first-complete-frame=%s elapsed_ms=%.2f addon_ms=%.2f peak_frame_ms=%.2f scores=%d",
                mode, fps, tostring(resultFrame), elapsed, totalCost, peakCost, scores - startScores))
            timing:report("swap", fps)
            assert(resultFrame, "readable equipment change failed to publish")
            local function expectedAfterSwap(source)
                return fixture.expectedBadges[source] ~= nil or source == "0:10" or source == "0:21"
            end
            local function unsettledBadge()
                for index, button in ipairs(managed) do
                    local expectedMark = expectedAfterSwap(button.source)
                    if not not shownBadge(native[index], false) ~= expectedMark
                        or not not shownBadge(button, true) ~= expectedMark then
                        return button.source
                    end
                end
            end
            -- The original observation window measures visible recovery. The
            -- two new Chest awards can arrive while other groups still work.
            local observationLimit = 180
            local completeFrame, outstanding
            for frame = 1, math.max(observationLimit, fps * 90) do
                advance(frame)
                H.tick()
                if queued then
                    queued = false
                    for _, button in ipairs(managed) do draw(button) end
                end
                stillDrawn(resultFrame + frame)
                if frame >= observationLimit then
                    outstanding = unsettledBadge()
                    if frame == observationLimit and outstanding then
                        print("chest badge pending at observation limit", outstanding, frame)
                    end
                    if not outstanding and capChecks["0:5"] and capChecks["1:4"] then
                        completeFrame = frame
                        break
                    end
                end
            end
            assert(completeFrame, "chest badges did not settle" .. (outstanding and (" at " .. outstanding) or " after hit-cap changes"))
            for index, button in ipairs(managed) do
                draw(button)
                local expectedMark = expectedAfterSwap(button.source)
                assert(not not heldBadge(native[index], false) == expectedMark
                    and not not heldBadge(button, true) == expectedMark, "final chest verdict on " .. button.source)
            end
            assert(capChecks["0:5"] and capChecks["1:4"], "hit-cap-sensitive choices bypassed comparison")
            assert(repeated == 0, "unchanged badge comparisons repeated: " .. repeated)
            local kept = 0
            for _ in pairs(retained) do kept = kept + 1 end
            assert(kept == 4)
            print("continuous prior winners", kept, "repeated held comparisons", repeated)
            if enforceDeadline then
                checkExposureDeadline("visible equipment comparisons", resultFrame, 24, 4)
                recordTimingMiss("changed badge settlement", completeFrame, observationLimit)
            end
        end
        if mode=="proof" or mode=="proof-empty" then fixture.verifyWinners(addon,emptyChest) end
        local measuresBagTiming = mode == "mixed" or mode == "partial" or mode == "vendor-change"
            or mode == "chest-change" or mode == "chest-after" or mode == "chest-overlap"
        if enforceDeadline and measuresBagTiming then
            print("bag_replay_target_met=" .. tostring(#timingMisses == 0))
            if os.getenv("BBL_BAG_REPLAY_REPORT_ONLY") ~= "1" then
                assert(#timingMisses == 0, table.concat(timingMisses, "\n"))
            end
        end
        if mode == "seed" and enforceDeadline then
            assert(seedTargetMet ~= nil, "Uncached inventory badge draws did not finish")
        end
        if savePath then
            local file = assert(io.open(savePath, "w"))
            assert(file:write("return ", serialize({character=char})))
            assert(file:close())
        end
        if seedTargetMet ~= nil then
            print(string.format("bag_seed_draw_frames=%d bag_seed_frame_limit=%d", seedLastFrame, seedDeadline))
            print("bag_seed_target_met=" .. tostring(seedTargetMet))
            if os.getenv("BBL_BAG_SEED_REPORT_ONLY") ~= "1" then
                assert(seedTargetMet, "Uncached inventory badge draws exceeded their frame deadline")
            end
        end
    end
end
