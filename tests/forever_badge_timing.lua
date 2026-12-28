-- Offline measurements use the simulated render clock for exposure latency and
-- debugprofilestop for actual addon work. Stop sampling when the last badge draws.
return function(H, addon)
    local rating, ui = addon.ForeverGearRating, addon.UI
    local active
    local queue = rating.QueueWork
    function rating:QueueWork(...)
        local job = queue(self, ...)
        if active then
            active.jobs[#active.jobs + 1] = job
            local ready = job.onReady
            if ready then
                job.onReady = function(...)
                    local start = debugprofilestop()
                    ready(...)
                    job.replayPublicationMs = debugprofilestop() - start
                end
            end
        end
        return job
    end
    local function spent()
        local perf = ui:GetPerformanceStats()
        return perf.timingFrame == H.now and perf.frameTime or 0
    end
    local timing = {}
    function timing:requested()
        if active and not active.requestAt then active.requestAt = H.now end
    end
    function timing:hostPass()
        if active then active.passRequest, active.requestAt = active.requestAt, nil end
    end
    function timing:draw(source, shown)
        if active and active.passRequest and shown and not active.host[source] then
            active.host[source] = (H.now - active.passRequest) * 1000
        end
    end
    function timing:start()
        active = {start=H.now, frame=0, samples={}, seen={}, host={}, jobs={}, startCost=spent(), first=nil, last=nil,
            firstFrame=nil, lastFrame=nil, hostWait=0, trace=(addon.BadgeDiagnostics or {}).traceMs or 0,
            budget=rating:GetFrameBudget()}
    end
    function timing:nextFrame(delta)
        if active then
            active.samples[#active.samples+1] = math.max(0, spent() - active.startCost)
            active.startCost = 0
            active.frame = active.frame + 1
        end
        H.now = H.now + delta
    end
    function timing:seen(source, native, managed)
        if not active then return end
        local elapsed = (H.now - active.start) * 1000
        local row = active.seen[source] or {}
        active.seen[source] = row
        if native and not row.native then row.native = elapsed end
        if managed and not row.managed then row.managed = elapsed end
        if (native or managed) and not active.first then active.first, active.firstFrame = elapsed, active.frame end
        if row.native and row.managed and not row.complete then
            row.complete = true
            active.last, active.lastFrame = elapsed, active.frame
            active.hostWait = math.max(active.hostWait, active.host[source] or 0)
        end
    end
    function timing:complete(count)
        assert(count>0, "A badge timing sample needs a positive control")
        if not active then return end
        local shown = 0
        for _, row in pairs(active.seen) do if row.complete then shown = shown + 1 end end
        return shown == count
    end
    function timing:report(case, fps, clientMs)
        if not active then return end
        local m = active
        active = nil
        m.samples[#m.samples+1] = math.max(0, spent()-m.startCost)
        local total = 0
        for _, ms in ipairs(m.samples) do total = total + ms end
        table.sort(m.samples)
        local phase = {}
        for _, job in ipairs(m.jobs) do
            local name = job.badgePhase or "other"
            local p = phase[name] or {slices=0, cpu=0, publish=0}
            phase[name] = p
            p.slices = p.slices + (job.slices or 0)
            p.cpu = p.cpu + (job.cpuMs or 0)
            p.publish = p.publish + (job.replayPublicationMs or 0)
            if job.lastRun and job.slices and job.slices > 0 then
                p.last = math.max(p.last or 0, (job.lastRun-m.start)*1000)
            end
        end
        for _, name in ipairs({"ownership","inputs","comparison","quest","other"}) do
            local p = phase[name]
            if p then print(string.format("badge_phase phase=%s slices=%d work_ms=%.3f publish_ms=%.3f last_ms=%.2f",
                name,p.slices,p.cpu,p.publish,p.last or 0)) end
        end
        print(string.format("badge_timing case=%s fps=%d cadence=%s budget=%.2f first_frame=%d last_frame=%d first_ms=%.2f last_ms=%.2f client_ms=%.2f host_wait_ms=%.2f addon_ms=%.3f p95_ms=%.3f peak_ms=%.3f trace_ms=%.3f",
            case,fps,arg[15] or "fixed",m.budget,m.firstFrame or -1,m.lastFrame or -1,
            m.first or -1,m.last or -1,clientMs or 0,m.hostWait,total,m.samples[math.ceil(#m.samples*.95)],m.samples[#m.samples],
            ((addon.BadgeDiagnostics or {}).traceMs or 0)-m.trace))
        return m
    end
    return timing
end
