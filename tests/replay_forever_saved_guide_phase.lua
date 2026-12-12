-- Damage one settled Guide page in the serialized character before ADDON_LOADED.
return function(harness, addon, saved, mode, fps)
    assert(mode == "intact" or mode == "damaged" or mode == "rebuilt", "Expected a saved Guide phase scenario")
    local damaged = mode == "damaged"
    local unknown = "Earlier Guide phase"
    local savedContext, packagedRowsOnly
    for key, entry in pairs(saved.character.guideComparisons.views) do
        if key:find("number:1=5:guide;", 1, true) then
            local record = entry.record or entry
            local root = record.nodes[tonumber(record.root:sub(2))]
            packagedRowsOnly = root[2].packagedRowsOnly == true
            for _, node in ipairs(record.nodes) do
                if type(node) == "table" and node[1] == "context" and node[4] == "LEVELING" and node[6] == true then
                    assert(not savedContext, "Expected one base context in the saved Guide page")
                    savedContext = node
                end
            end
        end
    end
    assert(savedContext, "The saved Guide page must contain its base context")
    if damaged then savedContext[4] = unknown end

    local rating = addon.ForeverGearRating
    local construct = rating.GetGuideContext
    function rating:GetGuideContext(class, spec, phase, ...)
        assert(phase ~= unknown, "The damaged persisted phase reached the Guide context constructor")
        return construct(self, class, spec, phase, ...)
    end

    return {
        damaged = damaged,
        checkRecovery = function(hits, reads, restored)
            assert(hits >= 5 and reads - hits == 1, "The damaged Guide context invalidated another saved view")
            if not packagedRowsOnly then
                assert((restored or 0) > 0, "The Guide page repair discarded its saved comparisons")
            end
            print("stored-guide-context-rebuilt", hits, reads, restored)
        end,
        checkRetention = function(ui, savedPath, current, literal, hits, reads, scores)
            if not packagedRowsOnly then return end
            -- A packaged page can keep personal results without requesting any of them.
            -- Re-read the input after timing so a mutation of the live table cannot mask a loss.
            local original = dofile(savedPath).character.guideComparisons.comparisons
            local count = 0
            for scope, records in pairs(original) do
                if scope:match("^result/") then
                    for _ in pairs(records) do count = count + 1 end
                end
            end
            assert(count > 0 and literal(original) == literal(current),
                "The packaged Guide changed its saved comparisons")
            local stats = ui:GetPerformanceStats()
            assert(scores == 0 and (stats.comparisonRestored or 0) == 0 and (stats.comparisonSaved or 0) == 0,
                "The packaged Guide repeated personal comparison work")
            assert(reads == 6 and hits == (damaged and 5 or 6), "Unexpected saved Guide page reuse")
            print("stored-guide-retained", mode, count, hits, reads, scores)
        end,
        openDetails = function(ui)
            local query = assert(ui.renderModel.targetQuery)
            if packagedRowsOnly then
                assert(query.readOnly and not query.savedPersonal, "The packaged Guide switched to personal rows")
            end
            -- Helm of Awareness leads the packaged ranks. Lifeblood Amulet leads the saved personal page.
            local expected = packagedRowsOnly and 18313 or 9641
            for _, frame in ipairs(ui.activeRenderFrames) do
                if frame:IsVisible() and frame.iconButton and frame.iconButton:IsVisible()
                    and frame.boundData and frame.boundData.stat_rank then
                    assert(frame.boundData.item_id == expected, "The first Guide recommendation changed")
                    frame.iconButton:Click()
                    for _ = 1, fps do
                        harness.now = harness.now + 1 / fps
                        harness.tick()
                    end
                    assert(ui:IsInspectorVisible() and ui.detailsScroll:IsVisible() and ui.selectedItemId == expected,
                        "The Guide item did not open its visible Details")
                    assert(#harness.errors == 0, table.concat(harness.errors, "\n"))
                    print("stored-guide-context-details", mode, ui.selectedItemId)
                    return
                end
            end
            error("No visible Guide recommendation could open Details")
        end,
    }
end
