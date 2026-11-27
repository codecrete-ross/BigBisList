-- Loaded by the full-TOC fresh-login replay with the recorded Ret inventory.
-- Host time includes the handler or frame. Simulated time counts rendered frames.
return function(H, addon, fps, seconds, level, mode)
    local ui = addon.UI
    local function elapsed(start) return (os.clock() - start) * 1000 end
    local function click(label, action)
        local start = os.clock()
        action()
        print(string.format("handler %s host_ms=%.3f", label, elapsed(start)))
    end
    local function summary(label, values, budget)
        table.sort(values)
        local misses = 0
        for _, value in ipairs(values) do if value > budget then misses = misses + 1 end end
        print(string.format("%s samples=%d p95_ms=%.3f max_ms=%.3f above_%.1fms=%d",
            label, #values, values[math.ceil(#values * .95)] or 0, values[#values] or 0, budget, misses))
    end
    local function tick()
        H.now = H.now + 1 / fps
        local start = os.clock()
        H.tick()
        local host = elapsed(start)
        assert(#H.errors == 0, table.concat(H.errors, "\n"))
        local stats = ui:GetPerformanceStats()
        return host, stats.timingFrame == H.now and stats.frameTime
    end
    local function trace(label, ready)
        local hostTimes, addonTimes, hostTotal = {}, {}, 0
        for frame = 0, fps * seconds do
            if ready() then
                print(string.format("%s simulated_ms=%.3f host_ticks_ms=%.3f", label, frame * 1000 / fps, hostTotal))
                summary(label .. "_host_tick", hostTimes, 4)
                summary(label .. "_addon_frame", addonTimes, 4)
                return
            end
            local host, measured = tick()
            hostTimes[#hostTimes + 1], hostTotal = host, hostTotal + host
            if measured then addonTimes[#addonTimes + 1] = measured end
        end
        local selection = addon:GetCharacterDB().selection
        error(label .. " never appeared; selection=" .. tostring(selection.tab) .. "/" .. tostring(selection.phase)
            .. "/" .. tostring(selection.mode) .. " rows=" .. tostring(ui.renderModel and ui.renderModel.rowCount)
            .. " shown=" .. tostring(ui.frame and ui.frame:IsShown()) .. " refreshError=" .. tostring(ui.failedRefresh))
    end

    if mode == "warm" then
        local times = {}
        for _ = 1, fps * seconds do
            local _, measured = tick()
            assert(not ui.frame or not ui.frame:IsShown(), "Background replay opened the addon window")
            if measured then times[#times + 1] = measured end
        end
        summary("closed_window_background", times, .5)
    end
    click("open", function() ui:Open() end)
    local heading, pick
    local function shortlist()
        local scroll, model = ui.contentScroll, ui.renderModel
        if not scroll or not scroll:IsVisible() or not model or not model.entries then return end
        local offset = (scroll:GetVerticalScroll() or 0) + (ui.guideLayerOffset or 0)
        local bottom, bound, count = offset + scroll:GetHeight(), {}, 0
        for _, frame in ipairs(ui.activeRenderFrames or {}) do
            if frame:IsVisible() and ui:IsCurrentRenderFrame(frame) and frame.__bigBisBoundRenderEntry then
                bound[frame.__bigBisBoundRenderEntry] = frame
            end
        end
        heading, pick = nil, nil
        for _, entry in ipairs(model.entries) do
            if entry.kind ~= "gap" and entry.top < bottom and entry.bottom > offset then
                local frame = bound[entry]
                if not frame then return end
                if entry.compareSlot == "Head" then heading = frame end
                if entry.data and entry.data.item_id and entry.data.slot == "Head" then
                    count = count + 1
                    pick = pick or frame
                end
            end
        end
        return heading and pick and count > 0
    end
    local function compared()
        local state = ui.slotComparison
        if not state or not state.poolSignature or not ui.comparisonFrame:IsVisible() then return end
        assert(state.reference.item_id == 22223 and state.candidateSlot == "Head")
        assert(state.purposeLabel == "Damage")
        assert(ui.comparisonScope.fullText:find(level == 58 and "estimate" or "Level 60", 1, true))
        for _, frame in ipairs(ui.comparisonActiveRows) do
            if frame:IsVisible() and frame.comparisonData and frame.comparisonData.item_id
                and frame.comparisonGeneration == state.generation then return true end
        end
    end
    trace("bis_first_viewport", shortlist)
    click("heading_compare", function() heading:Click() end)
    trace("heading_compare_viewport", compared)
    click("back_to_bis", function() ui.comparisonBackButton:Click() end)
    trace("back_to_bis_viewport", shortlist)
    click("inspect", function() pick:GetScript("OnMouseUp")(pick, "LeftButton") end)
    trace("inspector", function() return ui.detailsCompareButton and ui.detailsCompareButton:IsVisible() end)
    click("inspector_compare", function() ui.detailsCompareButton:Click() end)
    trace("inspector_compare_viewport", compared)
    local pool = ui.slotComparison.rows
    assert(ui.lastRecommendedComparison and ui.lastRecommendedComparison.rows == pool, "Unvalidated Recommended pool")
    ui.comparisonBackButton:Click()
    local scans, scores = 0, 0
    local build, score = addon.GetStatRankComparisonRows, addon.ForeverScoring.ScoreLoadout
    addon.GetStatRankComparisonRows = function(...) scans = scans + 1; return build(...) end
    addon.ForeverScoring.ScoreLoadout = function(...) scores = scores + 1; return score(...) end
    ui.detailsCompareButton:Click()
    assert(compared() and ui.slotComparison.rows == pool, "Validated Compare pool not reused when reopened")
    assert(scans == 0 and scores == 0, "Validated Compare hit repeated scans or scoring")
    print("validated_compare_hit candidate_scans=" .. scans .. " score_calls=" .. scores)
    print("Ret Head FPS=" .. fps .. " level=" .. level .. " mode=" .. mode .. " item_data_wait_ms=0")
end
