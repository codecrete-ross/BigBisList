-- Optional cold Band attribution. These wrappers change wall-clock costs.
-- Keep this diagnostic out of ordinary timing and release decisions.
return function(evidence, item, tooltip, start, badgeSample, hasVerdicts, hasDetails, scoringItem)
    local addon, H = BigBiSList, evidence.harness
    local rating, ui = addon.ForeverGearRating, addon.UI
    local milestones, work, cumulative, scoreTime, saveTime = {}, {}, 0, 0, 0
    local thread, active = {}, {}
    local defenses, exactOwned = 0, 0
    local permanent = addon.ForeverScoring.PermanentDefense
    function addon.ForeverScoring:PermanentDefense(...)
        defenses = defenses + 1
        return permanent(self, ...)
    end
    local reference = rating.ReferenceLoadout
    function rating:ReferenceLoadout(context, ...)
        local id = coroutine.running() or thread
        local previous = active[id]
        local result = work[context]
        if not result then
            result = {requests=0, scores=0, ownedRequests=0, ownedScores=0}
            work[context] = result
        end
        result.requests = result.requests + 1
        if id == self.sharedLoadoutThread then result.ownedRequests = result.ownedRequests + 1 end
        active[id] = result
        local function finish(...)
            active[id] = previous
            return ...
        end
        return finish(reference(self, context, ...))
    end
    local scorer = addon.ForeverScoring
    local score = scorer.ScoreLoadout
    function scorer.ScoreLoadout(...)
        local id = coroutine.running() or thread
        local result = active[id]
        if result then
            result.scores = result.scores + 1
            if id == rating.sharedLoadoutThread then
                result.ownedScores = result.ownedScores + 1
                if scoringItem() then exactOwned = exactOwned + 1 end
            end
        end
        return score(...)
    end
    return function(whole, phaseScore, phaseSave, requests, calculations, hits, misses, exactScores,
                    firstScore, firstPaint, settled, persisted, complete)
        cumulative = cumulative + whole
        scoreTime, saveTime = scoreTime + phaseScore, saveTime + phaseSave
        local function mark(label, found)
            if not found or milestones[label] then return end
            milestones[label] = true
            local now = (H.now - start) * 1000
            local refs, scored, owned, ownedScores, contexts, purposes = 0, 0, 0, 0, 0, {}
            for context, entry in pairs(work) do
                refs, scored = refs + entry.requests, scored + entry.scores
                owned, ownedScores = owned + entry.ownedRequests, ownedScores + entry.ownedScores
                contexts = contexts + 1
                if entry.ownedRequests > 0 then
                    local purpose = context.purpose and context.purpose.id or "base"
                    purposes[#purposes+1] = ("%s/%s/%d/%d"):format(context.spec, purpose, entry.ownedRequests, entry.ownedScores)
                end
            end
            table.sort(purposes)
            print(("band-work step=%s ms=%.3f cpu=%.3f adaptive_score=%.3f adaptive_save=%.3f requests=%d calculations=%d "
                .. "hits=%d misses=%d exact_scores=%d total_scores=%d contexts=%d references=%d reference_scores=%d "
                .. "owned_references=%d owned_scores=%d exact_owned=%d defenses=%d groups=%s"):format(label, now, cumulative, scoreTime, saveTime,
                requests, calculations, hits, misses, exactScores, evidence.read().scores, contexts, refs, scored, owned,
                ownedScores, exactOwned, defenses, table.concat(purposes, ",")))
        end
        local b = badgeSample()
        mark("score", firstScore)
        mark("verdict-start", b.verdictStart)
        mark("full-start", b.fullStart)
        mark("verdict-ready", b.verdict)
        mark("full-ready", b.full)
        mark("offered", b.offered)
        mark("decision", b.decision)
        mark("paint", firstPaint)
        if not milestones.expanded then
            local state, section = tooltip.__bigBisListState, tooltip.__bigBisSection
            if state and state.itemId == item.itemID and state.player and state.expanded and state.expandedAdvice
                and rating:SameExactItemLink(item.itemID, state.link, item.itemLink)
                and tooltip:IsShown() and section and section:IsVisible() then
                local text = H.tooltipText(tooltip)
                mark("matching", hasDetails(text))
                if not state.identityPending and not state.updating and not ui.ownershipUpdating
                    and state.revision == scorer.revision and state.ownership == (ui.domainVersions and ui.domainVersions.ownership)
                    and addon.Widgets:IsTooltipSectionCurrent(tooltip, state.sectionKey, state.expandedAdvice.signature) then
                    mark("verdicts", hasVerdicts(text))
                    mark("expanded", hasDetails(text))
                end
            end
        end
        mark("settled", settled)
        mark("saved", persisted)
        mark("advice", complete)
    end
end
