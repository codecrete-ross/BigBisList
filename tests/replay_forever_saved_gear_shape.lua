-- Remove only the saved Head presentation flag. The dependencies, stat result
-- and inventory are those of a normal, unchanged fresh-process reload.
return function(saved, shape)
    local restored
    assert(saved and saved.character and (shape == "intact" or shape == "missing-presentation"))
    if shape == "missing-presentation" then
        local edited = 0
        for _, entry in pairs(saved.character.guideComparisons.views) do
            local record = entry.record or entry
            for _, node in ipairs(record.nodes or {}) do
                local fields = type(node) == "table" and node[2]
                if type(fields) == "table" and fields.slotKey == "Head" and fields.usesGearRating == true then
                    fields.usesGearRating = nil
                    edited = edited + 1
                end
            end
        end
        assert(edited == 2, "Expected the two prepared My Gear views in the fixture")
    end
    local function observe(ui, request, itemId, frame)
        local gear = ui.gearFrame
        -- Validation can finish while the visible tiles still use the preparing rows.
        if not request.validatedRestore or not request.ready or gear.ratingRequest ~= request
            or gear.renderedRows ~= request.rows or gear.renderedVersion ~= request.contentVersion then return end
        local tile = gear.slots.Head
        assert(tile.gearData.item_id == itemId and tile.iconButton.itemId == itemId,
            "A restored Head tile showed a different item")
        assert(not tile.rating:IsVisible(), "An exact saved Head row entered the legacy equipment layout")
        if not restored then
            restored = frame
            print("first_current_head_shape_frame=" .. frame)
        end
    end
    local function finish(ui, itemId)
        assert(restored, "The matching saved My Gear view did not restore")
        ui.gearFrame.slots.Head:Click()
        local summary = ui.gearFrame.summary
        assert(summary:IsVisible() and summary.itemButton.itemId == itemId and summary.statCompare:IsVisible())
        local advice = summary.rating:GetText()
        assert(advice:find("Survivability stats unavailable", 1, true) and advice:find("Threat stats unavailable", 1, true)
            and advice:find("Need armor type", 1, true), "An exact saved Head row lost its personal gear summary")
        print("first_saved_head_summary=" .. advice:gsub("\n", "|"))
    end
    return {observe = observe, finish = finish}
end
