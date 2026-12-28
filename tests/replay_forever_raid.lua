return function(H, ui, addon, rating)
    addon:SetContentMode("endgame")
    addon:SetSelection("Paladin", "Retribution", "PR", "Enhance")
    ui:Open(); H.settle()
    local selection = ui:GetSelection()
    assert(selection.tab == "Enhance")
    local pre = ui:GetFilters("By Slot")
    ui.phaseButtons["raid-1"]:Click(); H.settle()
    assert(selection.tab == "Enhance" and selection.phase == "raid-1")
    assert(table.concat(ui:GetActiveTabNames(), "/") == "By Slot/Enhance/Consumables/Wishlist/Equipped")
    assert(ui.tabButtons.Consumables:IsVisible())
    assert(ui.tabButtons.Enhance:IsVisible())
    assert(BigBiSListData.runtime_indexes.raid.restrictions["18422"].starts_quest == 7490)
    assert(BigBiSListData.runtime_indexes.raid.restrictions["18423"].starts_quest == 7495)
    assert(not BigBiSListData.runtime_indexes.raid.routes["228166"])
    assert(ui:GetFilters() ~= pre)
    ui.tabButtons.Enhance:Click(); H.settle()
    assert(selection.tab == "Enhance" and ui.renderModel.rowCount>0)
    ui.tabButtons["By Slot"]:Click(); H.settle()
    assert(selection.tab == "By Slot" and selection.phase == "raid-1")
    assert(ui.statPriority:IsShown(), "Missing endgame stat panel")
    ui:SetFilter("search", "279035"); H.settle()
    assert(ui.renderModel.rowCount == 1, "All-tier search lost the selected token")
    ui:SetFilter("search", ""); H.settle()
    ui.upgradesViewButton:Click(); H.settle()
    assert(ui:GetViewState().newOnly)
    local page = addon:GetRaidPage("Paladin", "Retribution", "Wowhead")
    local original = page.byIdentity
    local injected = {publisher="Wowhead", phase="raid-1", source="raidFixture",
        identity="17064", item=17064, id="injected", grade="BiS", guide_rank="BiS",
        kind="ranked", order=1, slot="Trinket", positions={13,14}}
    page.byIdentity = {["17064"]={injected}}
    local index = BigBiSListData.runtime_indexes
    local item, routes = index.discovery["17064"], index.raid.routes["17064"]
    -- Isolate the simulated route from every real path, including later
    -- tooltip grants. Mutating just the first path can leave a valid alternate.
    local route = {activity="Onyxia's Lair", encounter="Onyxia", method="drop", new=true, verified=false}
    local priorStatus = item[4]
    local paths = index.raid.guides.routes["17064"]
    assert(not priorStatus and addon:RaidConfirmed("17064"))
    item[4], index.raid.routes["17064"], index.raid.guides.routes["17064"] = true, {route}, nil
    ui.topThreeButton:Click(); H.settle()
    assert(ui.renderModel.rowCount == 0, "Provisional top three")
    item[4], route.verified, injected.order = false, true, -1
    ui:RenderRaidTier(selection, ui:BuildFilterPayload())
    assert(ui.renderModel.rowCount == 0, "Invalid guide order accepted")
    injected.order, route.new = 1, false
    ui:RenderRaidTier(selection, ui:BuildFilterPayload())
    assert(ui.renderModel.rowCount == 0, "Earlier gear bypassed New this tier")
    injected.order, route.new = 4, true
    ui:RenderRaidTier(selection, ui:BuildFilterPayload())
    assert(ui.renderModel.rowCount == 1, "Eligible fourth choice lost after filtering the first three")
    for _, key in ipairs({"publisher","phase","conditional"}) do
        local before = injected[key]
        injected[key] = ({publisher="Method", phase="PR", conditional=true})[key]
        ui:RenderRaidTier(selection, ui:BuildFilterPayload())
        assert(ui.renderModel.rowCount == 0, "Admitted " .. key .. " conflict")
        injected[key] = before
    end
    item[4], route.verified = true, false
    page.byIdentity = original
    ui.topThreeButton:Click(); H.settle()
    ui:ToggleFacetFilter("zones", "Barrow Deeps", "zone"); H.settle()
    assert(ui.renderModel.rowCount > 0)
    for _, entry in ipairs(ui.renderModel.sourceModel.entries) do
        if entry.data then assert(entry.data.raidRoute.activity == "Barrow Deeps") end
    end
    ui:ClearFacetFilter("zones", "zone"); H.settle()
    ui:SetFilter("search", "item:17064"); H.settle()
    for _, query in ipairs({"17064", "item:17064"}) do
        local filters = ui:BuildFilterPayload()
        filters.search, filters.slots = query, {Head = true}
        ui:RenderRaidTier(selection, filters)
        assert(ui.renderModel.rowCount == 1 and filters.slots.Head, "Exact match lost the slot selection: " .. query)
        assert(ui.outfitTitle:IsVisible() and ui.outfitTitle:GetText():find("Slots paused", 1, true))
        for _, entry in ipairs(ui.renderModel.entries) do
            if entry.data then assert(entry.data.item_id == 17064 and entry.data.discoveryPending) end
        end
        filters.zones = {["Barrow Deeps"] = true}
        ui:RenderRaidTier(selection, filters)
        assert(ui.renderModel.rowCount == 0, "Exact search bypassed the unrelated raid filter")
    end
    ui:RenderRaidTier(selection, ui:BuildFilterPayload())
    local ring
    for _, entry in ipairs(ui.renderModel.entries) do
        if entry.data and entry.data.item_id == 17064 then ring = entry.data end
    end
    assert(ring and ring.discoveryPending, "Search did not expose exact provisional item")
    local probe = ui:BuildFilterPayload()
    probe.ownedItems = {[17064]="equipped", variants={}, variantUnknownItems={[17064]=true}}
    probe.ownedState = "missing"
    ui:RenderRaidTier(selection,probe)
    assert(ui.renderModel.rowCount==0,"Equipped trinket shown as missing before its link arrived")
    probe.ownedItems.variants["17064"]="equipped"
    ui:RenderRaidTier(selection,probe)
    assert(ui.renderModel.rowCount==0,"Equipped trinket shown as missing after its link arrived")
    probe.ownedState,probe.hideIgnored,probe.ignoredItems="all",true,{["17064"]=true}
    ui:RenderRaidTier(selection,probe)
    assert(ui.renderModel.rowCount==0,"Saved hide key ignored")
    ui:RenderRaidTier(selection,ui:BuildFilterPayload())
    ui:ShowInspectorFor(17064, ring, "phase"); H.settle()
    assert(ui.detailsWidgetPools.text[1].title:GetText() == "Acquisition")
    assert(ui.detailsWidgetPools.text[1].body:GetText():find("Onyxia",1,true))
    assert(ui.detailsWidgetPools.text[2].title:GetText()=="For you")
    local personal=ui.detailsWidgetPools.text[2].body:GetText()
    assert(personal:find("Cannot compare yet",1,true) and personal:find("Dragonkin",1,true),personal)
    assert(ui:OpenSlotComparison(ring, "phase")); H.settle()
    assert(ui.slotComparison.phase == "raid-1" and #ui.slotComparison.rows == 1)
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
    local expectedRaids = {["Barrow Deeps"]=true, ["Hyjal Summit"]=true, ["Onyxia's Lair"]=true}
    for _, entry in ipairs(ui.renderModel.entries) do
        assert(entry.kind=="section" and expectedRaids[entry.title], "unexpected raid overview entry")
        expectedRaids[entry.title] = nil
    end
    assert(not next(expectedRaids), "missing raid group")
    assert(ui.outfitTitle:IsVisible() and ui.outfitTitle:GetText():find("Partial loot list",1,true),
        "missing raid coverage warning")
    local nested
    for _, entry in ipairs(ui.renderModel.sourceModel.entries) do
        if entry.parentSection and entry.disclosable then nested=entry; break end
    end
    assert(nested, "Missing nested raid groups")
    ui:SelectGrouping("jump:"..nested.sectionKey); H.settle()
    assert(not ui.renderModel.hiddenSections[nested.sectionKey] and not ui.renderModel.hiddenSections[nested.parentSection])
    ui.collapseSections:Click(); H.settle()
    assert(not ui.collapseSections:IsEnabled())
    ui.expandSections:Click(); H.settle()
    assert(not ui.expandSections:IsEnabled())
    local count = 0
    for _, entry in ipairs(ui.renderModel.entries) do
        local row = entry.data
        if row and row.discoveryPending then
            assert(not row.rank and not row.published_pick and not row.planner_swap)
            count = count + 1
        end
    end
    assert(count > 0, "No provisional rows")
    ui.contentScroll:SetVerticalScroll(120)
    ui:SavePreparedViewport()
    local saved = addon:GetCharacterDB().raidViewport
    assert(saved.scroll == 120)
    ui:SetPhase("PR"); H.settle()
    ui:SetPhase("raid-1"); H.settle()
    assert(ui.contentScroll:GetVerticalScroll() == 120, "Lost phase scroll")
    local indexes = BigBiSListData.runtime_indexes
    local tier = indexes.raid
    -- Build the expected identities from the package facts, independently of
    -- the view's filtering, grouping and choice of the first matching route.
    local allTokens, newTokens = {}, {}
    for key, token in pairs(tier.tokens) do
        for _, class in ipairs(token.classes) do
            if class == "Paladin" then
                allTokens[key] = true
                for _, route in ipairs(tier.routes[key] or {}) do
                    if route.new then newTokens[key] = true end
                end
            end
        end
    end
    local function checkTokens(expected, newOnly)
        assert(ui:GetViewState().newOnly == newOnly)
        if ui.expandSections:IsEnabled() then ui:SelectGrouping("expand"); H.settle() end
        local seen = {}
        for _, entry in ipairs(ui.renderModel.entries) do
            local row = entry.data
            if row and tier.tokens[row.stat_identity] then
                local key = row.stat_identity
                assert(expected[key], "Unexpected tier token " .. key)
                assert(not seen[key], "Duplicate tier token " .. key)
                assert(row.discoveryPending and not row.rank and not row.published_pick and not row.planner_swap)
                assert(not newOnly or row.raidRoute and row.raidRoute.new, "Missing new route for " .. key)
                seen[key] = true
            end
        end
        for key in pairs(expected) do assert(seen[key], "Missing tier token " .. key) end
    end
    ui:SelectGrouping("sets"); H.settle()
    checkTokens(newTokens, true)
    ui.upgradesViewButton:Click(); H.settle()
    checkTokens(allTokens, false)
    ui.upgradesViewButton:Click(); H.settle()

    -- Keep these faults independent of future collector additions.
    local savedTokens, savedRoutes, savedSets = tier.tokens, tier.routes, tier.sets
    tier.sets = {}
    tier.tokens = {
        ["279025"] = {classes = {"Paladin"}, quest = "Alternate"},
        ["279038"] = {classes = {"Paladin"}, quest = "Unknown"},
        ["279034"] = {classes = {"Rogue"}, quest = "Other class"},
    }
    tier.routes = {
        ["279025"] = {{new = false, activity = "Earlier"}, {new = true, activity = "Alternate"},
                      {new = true, activity = "Alternate"}},
        ["279034"] = {{new = true, activity = "Wrong class"}},
    }
    ui:RenderRaidTier(selection, ui:BuildFilterPayload())
    checkTokens({["279025"] = true}, true)
    ui.upgradesViewButton:Click(); H.settle()
    checkTokens({["279025"] = true, ["279038"] = true}, false)
    ui.upgradesViewButton:Click(); H.settle()
    tier.tokens, tier.routes, tier.sets = savedTokens, savedRoutes, savedSets
    local pending = {name = "Test group", classes = {"Rogue"}, pieces = {}, provisional = {"17064"}, bonuses = {}}
    table.insert(tier.sets, pending)
    local function pendingMatches()
        ui:RenderRaidTier(selection, ui:BuildFilterPayload())
        local member = 0
        for _, entry in ipairs(ui.renderModel.sourceModel.entries) do
            local row = entry.data
            if row and row.stat_identity == "17064" then
                member = member + 1
            end
        end
        return member
    end
    local excluded = pendingMatches()
    pending.classes = {"Paladin"}
    assert(pendingMatches() == excluded + 1, "Provisional set ignored its class restriction")
    table.remove(tier.sets)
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
    owned.variants[key] = "missing"
    assert(ui:TierProgress(group, owned, "Paladin").owned == 0)
    local variant = key .. ":9"
    indexes.discovery[variant] = {"Variant", "Trinket", "rare", true, "item:17064::::::9"}
    indexes.raid.routes[variant] = indexes.raid.routes[key]
    group.pieces[1].key = variant
    owned.variants[variant] = "equipped"
    assert(ui:TierProgress(group, owned, "Paladin").equipped == 0)
    indexes.discovery[variant], indexes.raid.routes[variant] = nil, nil
    item[4], index.raid.routes[key], index.raid.guides.routes[key] = priorStatus, routes, paths
    assert(addon:RaidConfirmed(key), "Lost confirmed Onyxia paths after fixture restoration")
    ui:SetPhase("PR"); H.settle()
    assert(selection.tab == "By Slot" and ui:GetFilters("By Slot") == pre)
    ui:SetPhase("raid-1"); H.settle()
    assert(ui:GetViewState().groupBy == "sets" and ui:GetViewState().newOnly)
    ui:SetContentMode("leveling"); H.settle()
    assert(ui.phaseSelector:IsVisible() and ui.levelingModeButton.selected and ui.tabButtons.Enhance:IsVisible()
        and ui.tabButtons.Consumables:IsVisible())
    ui.phaseButtons["raid-1"]:Click(); H.settle()
    assert(selection.phase == "raid-1" and selection.tab == "By Slot")
    ui:SelectGrouping("slot"); H.settle()
    local old, calls, specs = rating.CompareTooltipItem, 0, 0
    function rating:CompareTooltipItem(...) calls = calls + 1; return old(self, ...) end
    for class, list in pairs(addon:GetClassSpecIndex().specsByClass) do
        for _, spec in ipairs(list) do
            specs = specs + 1
            addon:SetSelection(class, spec.name, "raid-1", "By Slot")
            ui:LayoutStatPriorityLine(36)
            assert(ui.statPriority:IsShown(), class .. "/" .. spec.name)
            local char = addon:GetCharacterDB()
            char.raidPublishers, char.raidOutfits = {}, {}
            for _, publisher in ipairs({"Wowhead", "Method", "Icy Veins"}) do
                char.raidPublishers["raid-1"] = publisher
                local page = assert(addon:GetRaidPage(class, spec.name))
                ui:GetViewState().newOnly = false
                ui:RenderRaidTier(ui:GetSelection(), ui:BuildFilterPayload())
                assert(ui.renderModel.raid)
                for _, entry in ipairs((ui.renderModel.sourceModel or ui.renderModel).entries) do
                    local row = entry.data
                    if row and row.raidClaim then
                        assert(row.raidClaim.publisher == publisher and row.raidClaim.phase == "raid-1")
                        if row.published_pick then
                            assert(not row.discoveryPending and not row.raidClaim.conditional)
                            assert(row.raidClaim.kind == "ranked" and addon:RaidConfirmed(row.stat_identity))
                        end
                    end
                end
                local _, key = ui:GetRaidOutfit(ui:GetSelection())
                for _, outfit in ipairs(page.outfits) do
                    char.raidOutfits[key] = outfit.name
                    ui:RenderRaidTier(ui:GetSelection(), ui:BuildFilterPayload())
                    local expected = {}
                    for _, claim in ipairs(page.claims) do
                        if claim.outfit == outfit.number and (not claim.faction or claim.faction == "Alliance") then
                            expected[claim.identity .. "/" .. claim.positions[1]] = true
                        end
                    end
                    for _, entry in ipairs((ui.renderModel.sourceModel or ui.renderModel).entries) do
                        local row = entry.data
                        if row then
                            assert(not row.published_pick and row.raidClaim.publisher == publisher)
                            local identity = row.stat_identity .. "/" .. row.outfitPosition
                            assert(expected[identity], identity)
                            expected[identity] = nil
                        end
                    end
                    assert(not next(expected), class .. "/" .. spec.name .. "/" .. publisher .. "/" ..
                        outfit.name .. " missing " .. tostring(next(expected)))
                end
            end
        end
    end
    assert(specs == 28 and calls == 0, "Raid browsing invoked scoring or missed a spec")
    rating.CompareTooltipItem = old
end
