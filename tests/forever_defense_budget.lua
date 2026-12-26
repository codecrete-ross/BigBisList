-- Observe the exact result coroutines reached by the pinned native bag hover.
return function(H, addon, mode)
    assert(mode == "restricted" or mode == "cold" or mode == "reuse")
    local rating, ui = addon.ForeverGearRating, addon.UI
    local raw = assert(debugprofilestop)
    local real = os.getenv("BBL_DEFENSE_BUDGET_REAL") == "1"
    local frame, ticks = nil, 0
    debugprofilestop = function()
        if real then return os.clock() * 1000 end
        if frame ~= H.now then frame, ticks = H.now, 0 end
        ticks = ticks + 1
        -- A shared score can now check its slice without suspending at
        -- each inner step. Charge 4 microseconds per probe in this stress
        -- replay so a faulty request reaches three healthy prior frames.
        -- The dispatcher limits and the real-clock control stay unchanged.
        return raw() + ticks * .004
    end
    GetCursorPosition = function() return 110, 220 end
    IsMouseButtonDown = function() return false end
    InCombatLockdown = function() return false end

    local function savedRecords()
        return assert(addon:GetCharacterDB().guideComparisons).comparisons
    end
    local exact = addon:GetCharacterDB().guideComparisons
    local soloScope, soloKey, soloHits, soloSave = nil, nil, 0, nil
    for scope, records in pairs(exact.comparisons) do
        local id = tonumber(scope:match("^result/3/(%d+)$"))
        local inputs = id and exact.shared.inputs[id]
        if inputs and inputs.purpose:match("^%{number:1=4:solo;") and inputs.defense == "" then
            for key in pairs(records) do
                if key:find("10:Protection", 1, true) and key:find("number:2=15:22334:0:0:0:0:0;number:3=5:owned;", 1, true) then
                    assert(not soloKey, "The saved Solo control must name exactly one record")
                    soloScope, soloKey = scope, key
                end
            end
        end
    end
    assert(soloKey, "The seed lacks the independent Band of Mending Solo answer")
    if mode == "cold" then savedRecords()[soloScope][soloKey] = nil end
    local read = rating.ReadSavedOpportunity
    function rating:ReadSavedOpportunity(context, facts, key, missing, scope)
        local value, damage = read(self, context, facts, key, missing, scope)
        if scope and scope.scope == soloScope and key == soloKey and value then soloHits = soloHits + 1 end
        return value, damage
    end

    local active, requests, keys, frames = {}, {}, {}, {}
    local miss = rating.onComparisonMiss
    function rating.onComparisonMiss(key, reason)
        keys[coroutine.running()] = key
        if miss then return miss(key, reason) end
    end
    local function sample()
        local job, timing = rating.work, rating.comparisonFrame
        local current = job and timing and timing.frame == H.now
        local extended = current and not not job.extendedComparison
        return {at = H.now, extended = extended, allowance = current and
            (extended and timing.allowance or timing.ordinary) or 0, available = current and timing.eligible or 0,
            phase = current and job.comparisonPhase or "-", slice = job and job.started and job.frameDeadline - job.started or 0}
    end
    local resume = coroutine.resume
    function coroutine.resume(thread, ...)
        local request = active[thread]
        local parent = active[coroutine.running()] or active[rating.sharedComparisonThread]
        if not (request or parent) and thread ~= rating.sharedComparisonThread then return resume(thread, ...) end
        local measured = sample()
        local started = debugprofilestop()
        local function record(...)
            local owner = request or active[thread] or parent
            if owner then
                measured.nested = owner.thread ~= thread
                measured.ms = debugprofilestop() - started
                owner.slices[#owner.slices + 1] = measured
            end
            return ...
        end
        return record(resume(thread, ...))
    end
    local tick = H.tick
    local function frameNumber() return math.floor(H.now * 60 + .5) end
    H.tick = function()
        local worked = tick()
        local timing = rating.comparisonFrame
        if timing and timing.frame == H.now then
            local stats = ui:GetPerformanceStats()
            local whole = stats.timingFrame == H.now and stats.frameTime or 0
            frames[frameNumber()] = {whole = whole, ordinary = whole - timing.score - timing.save,
                allowance = timing.allowance, before = timing.before, score = timing.score, save = timing.save}
        end
        if not soloSave and mode == "cold" and savedRecords()[soloScope][soloKey] then
            soloSave = {at = H.now, frame = assert(frames[frameNumber()])}
        end
        return worked
    end

    local function score(context, question, calculate)
        local thread = assert(coroutine.running(), "The native comparison did not run in a prepared coroutine")
        local purpose = context.purpose and context.purpose.id
        local kind = context.activeBuild and context.purpose and context.purpose.defense_reference and "affected" or "independent"
        local request = {thread = thread, kind = kind, purpose = purpose, question = question, slices = {}, key = assert(keys[thread])}
        assert(not active[thread])
        active[thread] = request
        requests[#requests + 1] = request
        local result = calculate()
        request.result = result
        return result
    end

    local function verify()
        H.tick, coroutine.resume, rating.onComparisonMiss = tick, resume, miss
        rating.ReadSavedOpportunity = read
        debugprofilestop = raw
        assert(not ui:IsWindowRequested(), "The pacing control must use the closed-window budget")
        local counts = {affected = 0, independent = 0}
        local borrowed, qualified = false, true
        for _, request in ipairs(requests) do
            local scope, key = request.key:match("/(result/3/%d+)/(.+)$")
            local durable = scope and savedRecords()[scope] and savedRecords()[scope][key] ~= nil or false
            local healthy, extra, max, nested, nestedExtra, wholePeak, ordinaryPeak = 0, 0, 0, 0, 0, 0, 0
            local extendedScore, extendedWrite = 0, 0
            for _, slice in ipairs(request.slices) do
                assert(slice.allowance > 0, "The decision was not billed through a measured frame")
                local number = math.floor(slice.at * 60 + .5)
                local observed = assert(frames[number], "The decision lacks a whole-frame measurement")
                local steady = number >= 3 and observed.before < .42
                for prior = number - 3, number - 1 do
                    local previous = frames[prior]
                    steady = steady and previous and previous.whole <= previous.allowance and previous.ordinary <= .5
                end
                if steady and slice.available == 4 then healthy = healthy + 1 end
                if slice.extended then
                    extra = extra + 1
                    if not slice.nested then
                        if slice.phase == "score" then extendedScore = extendedScore + slice.ms end
                        if slice.phase == "save" then extendedWrite = extendedWrite + slice.ms end
                    end
                end
                max = math.max(max, slice.allowance, slice.slice)
                if slice.nested then
                    nested = nested + 1
                    if slice.extended then nestedExtra = nestedExtra + 1 end
                end
                wholePeak = math.max(wholePeak, observed.whole)
                ordinaryPeak = math.max(ordinaryPeak, observed.ordinary)
            end
            counts[request.kind] = counts[request.kind] + 1
            print("defense-budget-request", mode, request.kind, request.purpose, request.question, #request.slices,
                healthy, extra, nested, nestedExtra, max, wholePeak, ordinaryPeak, extendedScore, extendedWrite, tostring(durable))
            if request.kind == "affected" then
                borrowed = borrowed or extra > 0 or max > .5 or nestedExtra > 0
                qualified = qualified and healthy > 0 and nested > 0 and request.result
                    and request.result.defenseUnconfirmed and not durable
            else
                assert(mode == "cold" and request.purpose == "solo" and scope == soloScope and key == soloKey
                    and (extra > 0 or real and soloSave and soloSave.frame.save > 0) and durable and soloSave,
                    "The genuinely missing Solo comparison did not use and persist fresh work")
                print("defense-budget-write", mode, "solo", scope, soloSave.at, soloSave.frame.allowance,
                    soloSave.frame.whole, soloSave.frame.ordinary, soloSave.frame.score, soloSave.frame.save)
            end
        end
        assert(not borrowed, "Restricted Defense work borrowed fresh comparison time")
        assert(qualified, "The restricted trace must show nested work, available headroom, a qualified answer and no durable result")
        assert(counts.affected == 2 and counts.independent == (mode == "cold" and 1 or 0),
            "The native Defense budget replay did not reach exactly the planned scores")
        if mode ~= "cold" then assert(soloHits > 0, "The independent exact Solo answer was not read from the saved result") end
        print("defense-budget-result", mode, counts.affected, counts.independent, soloHits, real and "stock-clock" or "controlled-clock")
    end

    return score, verify, function() return mode ~= "cold" or soloSave end
end
