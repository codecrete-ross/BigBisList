-- Measure opportunities to present a badge at the host's own row bindings.
local addon = BigBiSList
local function wallTime()
    return GetServerTime and GetServerTime() or time and time()
end
local observer = {panels = {}, rows = {}, pendingProbes = {}, hostDraws = setmetatable({}, {__mode = "k"}),
    watched = setmetatable({}, {__mode = "k"}), openings = {}, totals = {},
    serial = 0, frames = 0, cpuMs = 0, startedAt = wallTime()}
addon.BadgeDiagnostics = observer
local function now()
    return GetTimePreciseSec and GetTimePreciseSec() * 1000
end
function observer:Measure(callback, ...)
    if self.measuring or not GetTimePreciseSec or not debugprofilestop then return callback(...) end
    self.measuring = true
    local before = debugprofilestop()
    local ok, result = pcall(callback, ...)
    local elapsed = debugprofilestop() - before
    self.measuring = nil
    self.traceMs = (self.traceMs or 0) + elapsed
    addon.UI:RecordAddonTime("badge diagnostics", elapsed)
    if not ok then error(result) end
    return result
end
local function read(frame, method)
    if not frame or type(frame[method]) ~= "function" then return end
    local ok, value = pcall(frame[method], frame)
    if ok and addon.IsReadableValue(value) then return value end
end
local function add(summary, key, n)
    summary[key] = (summary[key] or 0) + (n or 1)
end
local function count(panel, key)
    add(panel.summary, key)
    add(observer.totals, key)
end

-- Charge a top-level UI timing sample once per observed opening. Multiple
-- panels can share the same frame, so their totals are independent.
local function bucket(ms)
    if ms == 0 then return 1 end
    if ms <= 0.5 then return 2 end
    if ms <= 1 then return 3 end
    if ms <= 1.5 then return 4 end
    if ms <= 2.5 then return 5 end
    if ms <= 4 then return 6 end
    if ms <= 8 then return 7 end
    return 8
end
function observer:RecordFrameCost(frame, duration)
    local sampled
    for _, opening in pairs(self.panels) do
        if opening.outstanding > 0 or opening.lastExposureFrame == frame then
            sampled = true
            local cpu = opening.summary.frameCpu
            if opening.costFrame ~= frame then
                opening.costFrame, opening.frameMs = frame, 0
                cpu.frames = cpu.frames + 1
            else
                local previous = bucket(opening.frameMs)
                cpu.histogram[previous] = cpu.histogram[previous] - 1
            end
            opening.frameMs = opening.frameMs + duration
            local current = bucket(opening.frameMs)
            cpu.histogram[current] = (cpu.histogram[current] or 0) + 1
            cpu.totalMs = cpu.totalMs + duration
            cpu.peakMs = math.max(cpu.peakMs, opening.frameMs)
        end
    end
    if sampled and self.lastSample ~= frame then
        self.lastSample, self.frames = frame, self.frames + 1
    end
end
local function settleExposure(row)
    if not row.outstanding then return end
    row.outstanding = nil
    local panel = row.panel
    panel.outstanding = panel.outstanding - 1
    panel.lastExposureFrame = GetTime()
end

local function sampledFrame()
    -- A present/paint event can occur before the timing sample for that same frame.
    return observer.frames + (observer.lastSample ~= GetTime() and 1 or 0)
end
local function bounds(frame)
    if read(frame, "IsRectValid") == false then return end
    local scale = read(frame, "GetEffectiveScale")
    local l, b = read(frame, "GetLeft"), read(frame, "GetBottom")
    local r, t = read(frame, "GetRight"), read(frame, "GetTop")
    if type(scale) == "number" and scale > 0 and type(l) == "number" and type(b) == "number"
        and type(r) == "number" and type(t) == "number" and r > l and t > b then
        return l * scale, b * scale, r * scale, t * scale
    end
end
local function visibleArt(row, pane, art, expected, glyph)
    if not art then return "missingWidget" end
    if expected ~= art.visualKey then return "differentArt" end
    local visible = read(art, "IsVisible")
    if visible == nil then return "unobservable" end
    if not visible then return "hidden" end
    local alpha = read(art, "GetEffectiveAlpha")
    local icon = art.icon or art.corner and art.corner.symbol
    local texture = read(icon, "GetTexture")
    local iconAlpha, iconVisible = read(icon, "GetAlpha"), read(icon, "IsVisible")
    if type(alpha) ~= "number" or type(iconAlpha) ~= "number" or iconVisible == nil or not texture then return "unobservable" end
    if alpha <= 0 or iconAlpha <= 0 or not iconVisible then return "transparent" end
    local actual = icon.iconKey or texture
    local l, b, r, t = bounds(art)
    if not l then return "unobservable" end
    local function clip(frame)
        local vl, vb, vr, vt = bounds(frame)
        if not vl then return "unobservable" end
        l, b, r, t = math.max(l, vl), math.max(b, vb), math.min(r, vr), math.min(t, vt)
        if l >= r or b >= t then return "clipped" end
    end
    local reason = clip(UIParent)
    if not reason and pane then reason = clip(pane) end
    local parent = row
    for _ = 1, 32 do
        if not parent or reason then break end
        local clips = read(parent, "DoesClipChildren")
        if clips == true then reason = clip(parent)
        elseif clips == nil and type(parent.DoesClipChildren) == "function" then reason = "unobservable" end
        parent = read(parent, "GetParent")
    end
    if reason then return reason end
    return glyph and glyph ~= actual and "differentGlyph" or "shown", actual
end
function observer:Open(panel, kind, viewport)
    if not panel or not GetTimePreciseSec then return end
    local current = self.panels[panel]
    if current and (not viewport or current.viewport == viewport) then return current end
    if current and not current.viewport then current.viewport = viewport; return current end
    if current then self:Close(panel, "paneChanged") end
    local host
    if kind == "bags" or kind == "bank" then
        local name = read(panel, "GetName")
        host = type(name) == "string" and name:match("^Baganator_") and "Baganator" or "native"
    end
    current = {start = now(), frame = panel, viewport = viewport, rows = {}, outstanding = 0,
        lastExposureFrame = GetTime(), summary = {kind = kind, host = host, rows = 0,
            frameCpu = {frames = 0, totalMs = 0, peakMs = 0, histogram = {}}}, details = {}}
    self.panels[panel] = current
    if not self.watched[panel] and panel.HookScript then
        self.watched[panel] = true
        panel:HookScript("OnHide", function() self:Close(panel) end)
        panel:HookScript("OnShow", function()
            local pane = kind == "bank" and panel.currentTab or panel
            self:Open(panel, kind, pane and pane.ScrollBox)
        end)
    end
    count(current, "opened")
    return current
end
function observer:NativeBindingQueued(panel)
    local opening = self:Open(panel, "bags")
    if opening then opening.summary.nativeBindingQueuedMs = now() - opening.start end
end

function observer:NativeBindingStarted(panel)
    local opening = self.panels[panel]
    if opening and opening.summary.nativeBindingQueuedMs then
        opening.summary.nativeBindingStartedMs = now() - opening.start
    end
end

local function detail(panel, row)
    local d = row.data
    local kind = panel.summary.kind
    if kind == "bags" or kind == "bank" then
        if d.eligible ~= false then
            if #panel.details < 160 then panel.details[#panel.details + 1] = d
            else count(panel, "detailsTruncated") end
        end
    elseif #panel.details < 10 or not d.shownMs and d.outcome ~= "negative" and #panel.details < 30 then
        panel.details[#panel.details + 1] = d
    end
end

local function stopWait(data, startKey, totalKey, elapsed)
    if data[startKey] then
        data[totalKey] = (data[totalKey] or 0) + elapsed - data[startKey]
        data[startKey] = nil
    end
end

function observer:Release(button, reason)
    local row = self.rows[button]
    if not row then return end
    local panel, d = row.panel, row.data
    settleExposure(row)
    if d.eligible ~= false and not d.shownMs and (d.earned or not d.verdictMs) then
        count(panel, d.earned and "earnedUnshown" or "unresolved")
        d.outcome = d.outcome or (d.earned and "hostDrawPending" or "verdictPending")
    end
    d.endedMs, d.endedBy = now() - panel.start, reason
    if d.dispatchedMs and d.queuedMs then d.dispatchWaitMs = math.max(0, d.dispatchedMs - d.queuedMs) end
    if d.shownMs and d.verdictMs then d.hostWaitMs = math.max(0, d.shownMs - (d.requestMs or d.verdictMs)) end
    stopWait(d, "waitStart", "clientWaitMs", d.endedMs)
    stopWait(d, "queueStart", "queueWaitMs", d.endedMs)
    detail(panel, row)
    panel.rows[button], self.rows[button] = nil, nil
    self:ClearProbe(button)
end
function observer:Close(panel, reason)
    local current = self.panels[panel]
    if not current then return end
    for button in pairs(current.rows) do self:Release(button, reason or "closed") end
    local summary = current.summary
    summary.durationMs = now() - current.start
    if summary.firstEligibleMs and summary.firstBadgeMs then
        summary.firstBadgeFromDrawMs = math.max(0, summary.firstBadgeMs - summary.firstEligibleMs)
        summary.lastBadgeFromDrawMs = math.max(0, summary.lastBadgeMs - summary.firstEligibleMs)
    end
    local opening = {summary = current.summary, details = current.details}
    if #self.openings >= 16 then
        local remove = 2
        for i = 2, #self.openings do
            local s = self.openings[i].summary
            if not s.unresolved and not s.earnedUnshown then remove = i; break end
        end
        table.remove(self.openings, remove)
    end
    self.openings[#self.openings + 1] = opening
    self.panels[panel] = nil
end
function observer:Present(panel, kind, button, source, link, guid, viewport, dependency)
    local current = self:Open(panel, kind, viewport)
    if not current then return end
    local row = self.rows[button]
    if row and row.panel == current and row.source == source and row.link == link and row.guid == guid then
        if not dependency or not row.dependency or row.dependency == dependency then
            row.dependency = dependency or row.dependency
            return row
        end
    end
    self:Release(button, "rebound")
    self.serial = self.serial + 1
    row = {panel = current, source = source, link = link, guid = guid, dependency = dependency, data = {id = self.serial,
        source = tostring(source or "?"):sub(1, 40), item = link and tonumber(link:match("item:(%d+)")),
        presentedMs = now() - current.start, presentedFrame = sampledFrame(), expectedGlyph = false, actualGlyph = false}}
    self.rows[button], current.rows[button] = row, row
    row.outstanding, current.outstanding = true, current.outstanding + 1
    count(current, "rows")
    return row
end
function observer:Stage(button, stage, value)
    local row = self.rows[button]
    if not row then return end
    local d, panel = row.data, row.panel
    local elapsed = now() - panel.start
    if stage == "origin" then
        if value and not d.origin then
            d.origin = value
            count(panel, value == "saved" and "restoredRows" or value == "retained" and "retainedRows" or "comparedRows")
        end
    elseif stage == "facts" then
        if not d.factsMs then d.factsMs = elapsed end
        stopWait(d, "waitStart", "clientWaitMs", elapsed)
    elseif stage == "eligible" then
        d.eligible = true
        panel.summary.firstEligibleMs = math.min(panel.summary.firstEligibleMs or d.presentedMs, d.presentedMs)
    elseif stage == "ineligible" then
        if not d.verdictMs and not d.eligible then d.eligible = false; settleExposure(row) end
    elseif stage == "pending" then
        if not d.verdictMs then d.outcome = value end
        if value == "comparisonUnavailable" then stopWait(d, "queueStart", "queueWaitMs", elapsed) end
    elseif stage == "glyph" then d.expectedGlyph = value or false
    elseif stage == "client" then
        stopWait(d, "queueStart", "queueWaitMs", elapsed)
        d.waitStart = d.waitStart or elapsed
    elseif stage == "requested" then
        d.requestMs = d.requestMs or elapsed
        if not d.shownMs then self.pendingProbes[button] = row end
    elseif stage == "queued" then
        stopWait(d, "waitStart", "clientWaitMs", elapsed)
        d.queuedMs, d.queueStart = d.queuedMs or elapsed, d.queueStart or elapsed
    elseif stage == "dispatched" then
        stopWait(d, "queueStart", "queueWaitMs", elapsed)
        d.dispatchedMs = d.dispatchedMs or elapsed
    elseif stage == "tooltip" then
        count(panel, "tooltipRequests")
        d.tooltipMs = d.tooltipMs or elapsed
    elseif stage == "verdict" then
        if not d.verdictMs then
            count(panel, value and "earned" or "negatives")
            if value then
                d.outcome = "hostDrawPending"
                self.pendingProbes[button] = row
            end
        end
        stopWait(d, "waitStart", "clientWaitMs", elapsed)
        stopWait(d, "queueStart", "queueWaitMs", elapsed)
        d.verdictMs, d.earned = d.verdictMs or elapsed, value or false
        if not value then
            d.outcome = "negative"
            self:ClearProbe(button)
            settleExposure(row)
        end
    end
end
-- A widget's show callback is separate from proof that its art is on screen.
function observer:RecordHostDraw(button, art, mark)
    if not GetTimePreciseSec or not mark or not art or art.visualKey ~= mark.visualKey then return end
    local entry = mark.entry
    local prior = self.hostDraws[button]
    if not prior or prior.source ~= entry.sourceId or prior.link ~= entry.link
        or prior.guid ~= entry.guid or prior.visual ~= mark.visualKey then
        self.hostDraws[button] = {source = entry.sourceId, link = entry.link, guid = entry.guid,
            visual = mark.visualKey, at = now(), frame = GetTime()}
    end
    local row = self.rows[button]
    if row and not row.data.shownMs then self:RequestProbe(button) end
end

function observer:Probe(button, art, mark, competitor)
    local row = self.rows[button]
    if not row or not mark or row.link ~= mark.entry.link or tostring(row.source) ~= tostring(mark.entry.sourceId)
        or row.guid and mark.entry.guid and row.guid ~= mark.entry.guid then return end
    local d, panel = row.data, row.panel
    local draw = self.hostDraws[button]
    if not d.hostDrawMs and draw and draw.source == mark.entry.sourceId and draw.link == mark.entry.link
        and draw.guid == mark.entry.guid and draw.visual == mark.visualKey and draw.at >= panel.start then
        d.hostDrawMs = draw.at - panel.start
        d.hostDrawConfirmedSameFrame = draw.frame == GetTime() or nil
    end
    if mark.glyph then d.expectedGlyph = mark.glyph end
    self:Stage(button, "verdict", true)
    local result, actual = visibleArt(button, panel.viewport, art, mark.visualKey, mark.glyph)
    if result == "hidden" and competitor then result = "otherCorner" end
    d.outcome, d.actualGlyph = result, actual or false
    if result == "shown" and not d.shownMs then
        self:ClearProbe(button)
        settleExposure(row)
        d.shownMs, d.shownFrame = now() - panel.start, sampledFrame()
        d.fromDrawMs = math.max(0, d.shownMs - d.presentedMs)
        count(panel, "shown")
        panel.summary.firstBadgeMs = math.min(panel.summary.firstBadgeMs or d.shownMs, d.shownMs)
        panel.summary.lastBadgeMs = math.max(panel.summary.lastBadgeMs or d.shownMs, d.shownMs)
    end
end
function observer:RequestProbe(button)
    if self.rows[button] then self.pendingProbes[button] = self.rows[button] end
end

function observer:ClearProbe(button)
    local pending, active = self.pendingProbes, self.activeProbes
    if pending[button] then pending[button] = nil end
    -- Keep the row key while the active iterator may resume from it.
    if active and active[button] then active[button] = false end
end

function observer:Schedule()
    if self.scheduled or not GetTimePreciseSec or not self.probeRows or not next(self.pendingProbes) then return end
    local rating = addon.ForeverGearRating
    local job = rating:QueueWork(3, function(checkpoint)
        while next(self.pendingProbes) do
            local pending = self.pendingProbes
            self.pendingProbes, self.activeProbes = {}, pending
            self.probes = (self.probes or 0) + 1
            self.probeRows(pending, checkpoint)
            self.activeProbes = nil
        end
    end, function() return self.scheduled ~= nil end, nil, false, function()
        self.scheduled, self.activeProbes = nil, nil
    end)
    self.scheduled = job
    job.stepReserveMs = .12
    rating:TagWork(job, "badge visibility", "host draw or layout changed")
end
function observer:Save(db)
    if not GetTimePreciseSec then return end
    if self.probeRows then
        if self.activeProbes then self.probeRows(self.activeProbes) end
        self.probeRows(self.pendingProbes)
    end
    for panel in pairs(self.panels) do self:Close(panel, "logout") end
    local history = db.badgeDiagnostics
    if type(history) ~= "table" or history.version ~= 1 or type(history.sessions) ~= "table" then
        history = {version = 1, sessions = {}}
        db.badgeDiagnostics = history
    end
    local sessions = history.sessions
    local clientVersion, clientBuild, _, interface
    if GetBuildInfo then clientVersion, clientBuild, _, interface = GetBuildInfo() end
    local model = BigBiSListData.character_scoring or {}
    history.sessions = {sessions[#sessions - 1], sessions[#sessions],
        {totals = self.totals, openings = self.openings, observedFrames = self.frames, probes = self.probes,
            probeMs = self.cpuMs, traceMs = self.traceMs,
            schema = 4, addonVersion = addon.version, modelRevision = addon.ForeverScoring.adviceModelRevision,
            modelVersion = model.version, modelBuild = model.build,
            clientVersion = clientVersion, clientBuild = clientBuild, interface = interface,
            startedAt = self.startedAt, endedAt = wallTime(), uptimeMs = now(),
            badgeBudgetMs = BigBiSList.AcquisitionHighlights and BigBiSList.AcquisitionHighlights.visibleBudgetMs}}
    local compact = {}
    for i = 1, 3 do if type(history.sessions[i]) == "table" then compact[#compact + 1] = history.sessions[i] end end
    history.sessions = compact
end

for _, method in ipairs({"Open", "Present", "Stage", "Release", "Close"}) do
    local implementation = observer[method]
    observer[method] = function(self, ...) return self:Measure(implementation, self, ...) end
end
