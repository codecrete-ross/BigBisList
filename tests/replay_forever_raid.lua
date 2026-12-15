return function(H, ui, addon, rating)
    addon:SetContentMode("endgame")
    addon:SetSelection("Paladin", "Retribution", "PR", "Enhance")
    ui:Open(); H.settle()
    local selection = ui:GetSelection()
    assert(selection.tab == "Enhance")
    local pre = ui:GetFilters("By Slot")
    ui.phaseButtons["raid-1"]:Click(); H.settle()
    assert(selection.tab == "By Slot" and selection.phase == "raid-1")
    assert(table.concat(ui:GetActiveTabNames(), "/") == "By Slot/Equipped/Wishlist")
    assert(not ui.tabButtons.Enhance:IsShown())
    assert(ui:GetFilters() ~= pre)
    addon:SetSelection(nil, nil, nil, "Enhance")
    assert(selection.tab == "By Slot")
    ui.upgradesViewButton:Click(); H.settle()
    assert(ui:GetViewState().newOnly)
    ui.topThreeButton:Click(); H.settle()
    assert(ui.renderModel.rowCount == 0, "Provisional top three")
    ui.topThreeButton:Click(); H.settle()
    ui:SetFilter("search", "item:17064"); H.settle()
    local ring
    for _, entry in ipairs(ui.renderModel.entries) do
        if entry.data and entry.data.item_id == 17064 then ring = entry.data end
    end
    assert(ring and ring.discoveryPending, "Search did not expose exact provisional item")
    ui:ShowInspectorFor(17064, ring, "phase"); H.settle()
    assert(ui.detailsWidgetPools.text[1].title:GetText() == "Acquisition")
    assert(ui:OpenSlotComparison(ring, "phase")); H.settle()
    assert(ui.slotComparison.phase == "raid-1")
    for _, row in ipairs(ui.slotComparison.rows) do assert(not row.rank and not row.history) end
    ui:CloseSlotComparison(); H.settle()
    ui:AddWishlist(17064, ring); H.settle()
    ui:SetTab("Wishlist"); H.settle()
    local found
    for _, entry in ipairs(ui.renderModel.entries) do
        if entry.data and entry.data.item_id == 17064 then found = entry.data end
    end
    assert(found and found.discoveryPending and not found.planner_swap, "Wishlist lost discovery status")
    ui:SetTab("By Slot"); H.settle()
    ui:SetFilter("search", ""); H.settle()
    ui:SelectGrouping("raids"); H.settle()
    assert(#ui.renderModel.entries == 4, "raid overview")
    ui:SelectGrouping("expand"); H.settle()
    local count = 0
    for _, entry in ipairs(ui.renderModel.entries) do
        local row = entry.data
        if row and row.discoveryPending then
            assert(not row.rank and not row.published_pick and not row.planner_swap)
            count = count + 1
        end
    end
    assert(count > 0, "No provisional rows")
    ui:SelectGrouping("sets"); H.settle()
    local tokens = 0
    for _, entry in ipairs(ui.renderModel.sourceModel.entries) do
        if entry.data and BigBiSListData.runtime_indexes.raid.tokens[entry.data.stat_identity] then
            tokens = tokens + 1
            assert(entry.data.discoveryPending)
        end
    end
    assert(tokens == 6)
    local indexes = BigBiSListData.runtime_indexes
    local key = "17064"
    local owned = {variants = {[key] = "equipped", ["279025"] = "equipped"}}
    local group = {classes = {"Paladin"}, pieces = {{key = key, status = "verified"},
        {key = "279025", status = "verified"}}, bonuses = {{count = 2, status = "verified", text = "Example"}}}
    indexes.discovery[key][4] = true
    indexes.raid.routes[key][1].verified = true
    assert(ui:TierProgress(group, owned, "Paladin").equipped == 0)
    indexes.discovery[key][4] = false
    local progress = ui:TierProgress(group, owned, "Paladin")
    assert(progress.equipped == 1 and progress.nextCount == 1)
    assert(not ui:TierProgress(group, owned, "Rogue"))
    indexes.discovery[key][4] = true
    ui:SetPhase("PR"); H.settle()
    assert(selection.tab == "Enhance" and ui:GetFilters("By Slot") == pre)
    ui:SetPhase("raid-1"); H.settle()
    assert(ui:GetViewState().groupBy == "sets" and ui:GetViewState().newOnly)
    ui:SetContentMode("leveling"); H.settle()
    assert(not ui.phaseSelector:IsShown() and not ui.tabButtons.Enhance:IsShown())
    ui:SetContentMode("endgame"); H.settle()
    assert(selection.phase == "raid-1" and selection.tab == "By Slot")
end
