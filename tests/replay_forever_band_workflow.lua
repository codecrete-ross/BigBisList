-- Follow the exact saved Band of Mending copy through the pinned live host
-- and both entry points to ring Compare. The harness supplies the item facts.
return function(evidence, item, row, bag, phase)
    local H, rate = evidence.harness, evidence.fps
    local addon, tooltip = BigBiSList, GameTooltip
    local ui, rating = addon.UI, addon.ForeverGearRating
    assert(item.itemID == 22334 and item.key == "1:8")
    local observer = addon.BadgeDiagnostics
    local function badgeResult(label)
        local record = observer.rows[row]
        local widget = row.cornerPlugins and row.cornerPlugins.big_bis_list
        local rendered = widget and widget:IsVisible() and record and record.data.outcome == "shown"
        assert(rendered, "Band of Mending lost its settled badge")
        print(label, "visible", rendered, "outcome", record.data.outcome)
    end
    local look, hits = rating.ReadAdvice, 0
    function rating:ReadAdvice(...)
        local value, dependencies = look(self, ...)
        if value and value.tooltip then hits = hits + 1 end
        return value, dependencies
    end
    badgeResult("band-badge-first")
    phase("band-paired-bag", bag, true)
    evidence.drain(rate)
    badgeResult("band-badge-settled")
    local advice = H.tooltipText(tooltip)
    assert(advice:find("Survivability downgrade", 1, true) and advice:find("-12.2 points", 1, true), advice)
    assert(advice:find("Threat best owned", 1, true) and advice:find("+3 estimated points", 1, true)
        and advice:find("Band of Mending replaces Chivalrous Signet", 1, true), advice)
    print("band-tip-settled", advice)
    local previous = evidence.read().scores
    phase("band-unchanged-bag-redraw", function()
        for _ = 1, 20 do bag(); evidence.tick(rate) end
    end, true, true)
    local repeated = evidence.read().scores - previous
    assert(repeated == 0, "Unchanged Band of Mending hover repeated scoring")
    print("band-repeated-scores", repeated, "saved-advice-hits", hits)
    tooltip:Hide()

    SlashCmdList.BIGBISLIST("")
    evidence.drain(rate)
    if ui.fixedActiveFilterBar.clearButton:IsVisible() then
        ui.fixedActiveFilterBar.clearButton:Click()
        evidence.drain(rate)
    end
    ui.searchBox:SetText("Band of Mending")
    ui.searchBox:GetScript("OnTextChanged")(ui.searchBox, true)
    ui.searchBox:GetScript("OnEnterPressed")(ui.searchBox)
    evidence.drain(rate)
    local band
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        if frame.boundData and frame.boundData.item_id == 22334 then band = frame; break end
    end
    assert(band and band:IsVisible(), "The captured Band of Mending search did not show its table row")
    assert(rating:SameExactItemLink(item.itemID, item.itemLink, band.boundData.item_link))
    print("band-bis-list", band.boundData.stat_identity, band.subText:GetText())
    local before = UIDropDownMenu_AddButton
    local selectCompare
    UIDropDownMenu_AddButton = function(info)
        if info.text == "Compare slot" then selectCompare = info.func end
        return before(info)
    end
    band:GetScript("OnMouseUp")(band, "RightButton")
    UIDropDownMenu_AddButton = before
    assert(selectCompare, "The list row did not offer Compare")
    selectCompare()
    evidence.drain(rate)
    local function pick(dropdown, choose)
        local selected, add = nil, UIDropDownMenu_AddButton
        UIDropDownMenu_AddButton = function(info)
            if choose(info.value) then selected = info.func end
            return add(info)
        end
        assert(dropdown:IsVisible())
        dropdown.clickCover:Click()
        UIDropDownMenu_AddButton = add
        assert(selected, "The expected control choice was missing")
        selected()
        evidence.drain(rate)
    end
    local function compareBand(label)
        local compare = assert(ui.slotComparison)
        print(label, compare.origin.label, compare.slot, compare.focusKey, compare.purpose,
            compare.reference and compare.reference.slotKey, #compare.rows)
        for _, row in ipairs(compare.rows) do
            if row.item_id == 22334 then
                assert(rating:SameExactItemLink(item.itemID, item.itemLink, row.item_link))
                local swap = row.stat_swap or {}
                print(label .. "-row", row.stat_identity, row.slotKey, swap.delta, swap.basis, swap.conditional)
                for _, old in ipairs(swap.replacements or {}) do print("compare-replaced", old.key, old.name) end
                return swap
            end
        end
        error("The ring comparison did not include the captured Band of Mending")
    end
    local survival = compareBand("band-bis-list-compare-survival")
    -- Compare defaults to worn gear. The tooltip's -12.2 uses the best owned pair.
    assert(survival.delta == -2 and survival.replacements[1].name == "Magni's Will")
    pick(ui.comparisonPurpose, function(value) return value == "threat" end)
    pick(ui.comparisonReference, function(value) return type(value) == "table" and value.slotKey == "Finger1" end)
    local fromList = compareBand("band-bis-list-compare-threat")
    assert(math.abs(fromList.delta - 2.983115) < 0.000001
        and fromList.replacements[1].name == "Chivalrous Signet" and fromList.conditional)
    assert(ui.tabButtons.Equipped:IsVisible())
    ui.tabButtons.Equipped:Click()
    evidence.drain(rate)
    local slot = assert(ui.gearFrame.slots.Finger1)
    assert(slot:IsVisible())
    slot:Click()
    evidence.drain(rate)
    local data = assert(slot.gearData)
    local nextStep = data.gearAction
    print("band-my-gear", ui:GetSelection().tab, data.item_id, data.name,
        nextStep and nextStep.delta, ui.gearFrame.summary.rating:GetText())
    local open = ui.gearFrame.summary.statCompare
    assert(open:IsVisible())
    open:Click()
    evidence.drain(rate)
    if ui.slotComparison.ownership == "recommended" then
        pick(ui.comparisonOwnership, function(value) return value == "owned" end)
    end
    local fromGear = compareBand("band-my-gear-compare-threat")
    assert(fromGear.delta == fromList.delta and fromGear.basis == fromList.basis
        and fromGear.replacements[1].key == fromList.replacements[1].key)
    print("band-workflow-passed", fromGear.delta)
end
