-- Exercise the ordinary UI subscription with a stationary host hover. The
-- event payloads follow EquipmentManagerDocumentation.lua at build 71427.
return function(evidence, hover, redraw, writeLedger)
    local addon, H, fps = BigBiSList, evidence.harness, evidence.fps
    local ui, rating = addon.UI, addon.ForeverGearRating
    dofile("tests/replay_forever_set_selection.lua")(evidence)
    local slots = {1,3,5,6,7,8}
    local counters = {}
    local function instrument(object, method)
        local prior = assert(object[method])
        object[method] = function(...)
            counters[method] = (counters[method] or 0) + 1
            return prior(...)
        end
    end
    instrument(addon.ForeverScoring, "Invalidate")
    instrument(addon.AcquisitionHighlights, "WarmOwnedAdvice")
    instrument(rating, "SaveAdvice")
    instrument(rating, "GetHeldComparison")
    instrument(rating, "QueueWork")
    instrument(rating, "DispatchWork")
    local function tick()
        evidence.tick(fps)
    end
    H.modifiers.alt = false
    hover()
    evidence.drain(fps)
    assert(GameTooltip:IsShown() and H.tooltipText(GameTooltip):find("When you need hit",1,true))
    evidence.reportScores("before")
    local function switch(index)
        counters = {}
        local prior, work, start = evidence.read(), evidence.work(), H.now
        local heap, cpu = collectgarbage("count"), os.clock()
        local peak, eventPeak, eventTotal, callbacks = 0, 0, 0, 0
        local function sample()
            local stats = ui:GetPerformanceStats()
            if stats.timingFrame == H.now then peak = math.max(peak, stats.frameTime) end
        end
        local function event(...)
            local started = os.clock()
            H.fireEvent(...)
            local elapsed = (os.clock()-started)*1000
            eventPeak, eventTotal, callbacks = math.max(eventPeak, elapsed), eventTotal+elapsed, callbacks+1
        end
        tick()
        event("EQUIPMENT_SWAP_PENDING")
        for bagSlot, slot in ipairs(slots) do
            evidence.scene:EquipFromBackpack(slot, bagSlot)
            event("PLAYER_EQUIPMENT_CHANGED",slot,true)
            event("BAG_UPDATE",0)
            event("UNIT_INVENTORY_CHANGED","player")
            event("BAG_UPDATE_DELAYED")
            if redraw then redraw() end
            sample()
            tick()
        end
        local intermediate = evidence.read()
        event("EQUIPMENT_SWAP_FINISHED",true,index)
        sample()
        evidence.drain(fps,sample)
        -- The final paint can resize the tooltip after this frame's
        -- geometry pass. Charge its OnSizeChanged to the swap before idle.
        tick()
        sample()
        local after = evidence.read()
        local function count(key) return counters[key] or 0 end
        print(("swap=%d host=%s fps=%d intermediate_scans=%d scans=%d invalidations=%d warm=%d scores=%d " ..
            "reads=%d callbacks=%d event_peak_ms=%.3f events_ms=%.3f frame_peak_ms=%.3f cpu_ms=%.3f " ..
            "wall_ms=%.2f heap_delta_kib=%.1f held_requests=%d advice_save_calls=%d queue_calls=%d dispatches=%d"):format(
            index,evidence.host,fps,intermediate.scans-prior.scans,after.scans-prior.scans,count("Invalidate"),
            count("WarmOwnedAdvice"),after.scores-prior.scores,after.reads-prior.reads,callbacks,eventPeak,eventTotal,
            peak,(os.clock()-cpu)*1000,(H.now-start)*1000,collectgarbage("count")-heap,count("GetHeldComparison"),
            count("SaveAdvice"),count("QueueWork"),count("DispatchWork")))
        evidence.printWork("swap-"..index,work)
        evidence.reportScores("swap-"..index)
        if not evidence.baseline then
            assert(intermediate.scans==prior.scans, "Rebuilt an intermediate loadout")
            assert(after.scans-prior.scans==1 and count("Invalidate")==1 and count("WarmOwnedAdvice")==1,
                "Expected one final reconciliation")
            assert(not ui.ownershipUpdating and not ui.equipmentSwap)
            if index > 1 then assert(after.scores == prior.scores, "Repeated scoring for a prepared loadout") end
            for _,slot in ipairs(slots) do
                assert(ui.currentOwned.locationKeys["equipment:"..slot]==GetInventoryItemID("player",slot).."/"..GetInventoryItemLink("player",slot))
            end
            assert(GameTooltip:IsShown() and H.tooltipText(GameTooltip):find("When you need hit",1,true),
                "Stationary bracer advice did not return")
        end
    end
    for index=1,4 do switch(index) end
    evidence.idle("stationary-after-swaps",evidence.duration,fps)
    writeLedger()
end
