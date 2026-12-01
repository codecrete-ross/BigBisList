-- Drive the real Compare pane or the installed bag host for the exact helm swaps.
return function(replay, mode, hostPath, spec, level, direction)
    local H, addon = replay.harness, BigBiSList
    local rating, scoring, ui = addon.ForeverGearRating, addon.ForeverScoring, addon.UI
    local baseline = direction == 1 and "item:22223" or "item:18718"
    local candidate = direction == 1 and "item:18718" or "item:22223"
    local itemId = tonumber(candidate:match("^item:(%d+)$"))
    local player = addon:GetCharacterDB()
    GetNumSpecGroups = function() return 1 end
    C_SpecializationInfo = {GetActiveSpecGroup=function() return 1 end}
    player.tooltipTalentSpecs = {[1]=spec}
    replay.setPlayer("Paladin", spec, "Human", 1, "Alliance")
    replay.setLevel(level)
    local context, offer = replay.exact(baseline, candidate, 1, nil, {candidate})
    scoring:PlayerTalentsChanged()
    addon:RefreshTooltipPlayerContext()

    local function checkDecision(swap, purpose, gain)
        local row = replay.visible(assert(swap), purpose)
        local basis = row.result.basis
        assert(basis == "active" or basis == "reference", "Compare lost its scoring basis")
        if spec == "Retribution" and level == 59 and basis == "reference" then gain = -gain end
        assert(row.result.delta * gain > 0, purpose .. " changed the " .. basis .. " helm verdict in Compare")
        return row.result.delta, basis
    end

    if mode == "school-compare" then
        local selection = player.selection
        selection.class, selection.spec, selection.phase, selection.tab = "Paladin", spec, "PR", "By Slot"
        selection.mode = level == 60 and "endgame" or "leveling"
        addon:SetSelectedLevelingLevel(level, false)
        ui:GetFilters("By Slot").slots = {Head = true}
        ui:Open()
        H.settle()
        local gearRow = {item_id=itemId, item_link=candidate, slot="Head", slotKey="Head",
            stat_identity=offer.key, class="Paladin", spec=spec, phase=level == 60 and "PR" or "LEVELING"}
        assert(ui:OpenSlotComparison(gearRow, selection.mode, true), "could not open Head Compare")
        H.settle()
        ui:SetComparisonOwnership("owned")
        H.settle()
        local expected = spec == "Protection" and {survival=direction == 1 and 1 or -1,
            threat=(direction == 1) == (level == 60) and 1 or -1} or {damage=direction == 1 and -1 or 1}
        for purpose, gain in pairs(expected) do
            if level == 60 then ui:SetBisPurpose(purpose); H.settle() end
            local function compare()
                local state = assert(ui.slotComparison)
                local item
                for _, row in ipairs(state.rows) do
                    if row.item_id == itemId then item = row; break end
                end
                assert(item and item.stat_swap, "Compare did not retain the exact offered helm")
                assert(state.reference.item_id == tonumber(baseline:match("^item:(%d+)$")), "Compare lost the worn helm")
                return checkDecision(item.stat_swap, purpose, gain)
            end
            local cold, basis = compare()
            ui:RefreshComparisonPool()
            H.settle()
            assert(compare() == cold, "cached Compare changed the selected purpose")
            replay.log("presentation", "helm-compare", spec, baseline, candidate, cold, purpose, "cold/cached", level .. " " .. basis)
        end
        ui:CloseSlotComparison()
        return
    end

    local highlights = addon.AcquisitionHighlights
    local category = dofile("tests/replay_forever_category.lua")
    category(H, highlights, ui, hostPath, {
        before = function(scene)
            scene.contents[1], scene.contents[2] = {id=itemId, link=candidate}, nil
            scene.cache[1], scene.cache[2] = {key="helm", bagID=0, slotID=1, itemID=itemId,
                itemLink=candidate, itemCount=1}, nil
            ui.currentOwned = context.owned
        end,
        run = function(scene)
            local function draw()
                scene.registry:TriggerEvent("RefreshStateChange", {ItemWidgets=true})
                H.settle()
                local layout = assert(scene.panel.activeLayouts[1], "the bag host lost the category")
                local button = assert(layout.buttons[1], "the bag host lost the exact helm button")
                assert(button.BGR.itemLink == candidate, "the bag host rebound the helm")
                local widget = button.cornerPlugins.big_bis_list
                local visible = widget and widget:IsVisible() or false
                return visible, visible and widget.visualKey or ""
            end
            scene.panel:Hide()
            H.settle()
            scene.panel:Show()
            local visible, key = draw()
            local inputs = assert(rating:BuildBadgeInputs(context.owned, addon:GetTooltipPlayerContext()))
            local position = assert(inputs.positions["0:1"])
            rating.savedResults = nil
            local mark = rating:ReadBadge(rating:GetBadgeScope(inputs, position.group), position.key, not position.guid)
            assert(mark ~= nil and (not not mark) == visible, "the saved host verdict differs from its cold badge")
            scene.panel:Hide()
            H.settle()
            scene.panel:Show()
            local cached, cachedKey = draw()
            assert(visible == cached and key == cachedKey, "reopened bag changed the school's badge")
            if spec == "Protection" and direction == 1 or spec == "Retribution" and direction == 2 then
                assert(visible, "the bag host hid a modeled helm gain")
            end
            replay.log("presentation", "helm-baganator", spec, baseline, candidate, 0,
                visible and "visible" or "hidden", "cold/cached", level)
            scene.panel:Hide()
        end,
    })
end
