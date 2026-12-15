return function(H, addon, root, mode, path, withSituation)
    local rating, ui = addon.ForeverGearRating, addon.UI
    local source = BigBiSListData.guide_index
    source.data, source.classes = BigBiSListData.stat_rank, {}
    if withSituation then
        local published = BigBiSListData.published_gear
        published.sources["fixture/1"] = {publisher = "Fixture", url = "https://example.invalid/"}
        published.profiles.Paladin.Protection.PR.Head = {{
            item = 901006, identity = "901006", positions = {1}, source = "fixture/1",
            situations = {"multiple-targets"},
            advice = {{situation = "multiple-targets", reason = "Fixture effect against multiple targets."}},
        }}
        addon:GetCharacterDB().encounterAssumptions = {targets = "multiple"}
    end
    local exactButtons = os.getenv("BBL_FOREVER_UI_SOURCE") ~= nil
    local build = os.getenv("BBL_REPLAY_BUILD") or (exactButtons and "71309" or "71139")
    GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
    UnitGUID = function(unit) return unit == "player" and "restore-fixture" or nil end
    local comparisons, scores, scans = 0, 0, 0
    local function count(owner, name, note)
        local previous = owner[name]
        owner[name] = function(...) note(); return previous(...) end
    end
    count(rating, "GetStorageComparison", function() comparisons = comparisons + 1 end)
    count(addon.ForeverScoring, "ScoreLoadout", function() scores = scores + 1 end)
    for _, method in ipairs({"GetGuideTargetVerdict","GetGuideTargetPage","GetGearScore"}) do
        count(rating, method, function() scans = scans + 1 end)
    end
    local function serialize(value)
        if type(value) == "string" then return string.format("%q",value) end
        if type(value) ~= "table" then return tostring(value) end
        local fields = {}
        for k,v in pairs(value) do fields[#fields+1]="["..serialize(k).."]="..serialize(v) end
        return "{"..table.concat(fields,",").."}"
    end
    local playerGUID = UnitGUID
    local copyGUIDsReady = mode == "seed"
    local function before(scene)
        ItemLocation = {CreateFromBagAndSlot=function(_,bag,slot) return {bagID=bag,slotIndex=slot} end}
        C_Item.GetItemGUID = function(loc)
            if copyGUIDsReady and loc.bagID == 0 and loc.slotIndex <= 2 then return "Item-restore-"..loc.slotIndex end
        end
        scene.contents[2] = {id=901006,link="item:901006"}
        scene.contents[3] = {id=901007,link="item:901007"}
        if mode ~= "seed" then
            local getLink = C_Container.GetContainerItemLink
            C_Container.GetContainerItemLink = function(bag, slot)
                if bag ~= 0 or slot ~= 3 then return getLink(bag, slot) end
            end
            UnitGUID = function() return nil end
        end
        scene.cache[2].key,scene.cache[2].itemID,scene.cache[2].itemLink="weak",901006,"item:901006"
        if mode == "after" then scene.panel:Hide() end
    end
    local function run(scene)
        local saved = addon:GetCharacterDB().guideComparisons
        local boundedAlias = mode == "after" and withSituation and os.getenv("BBL_REPLAY_SAVED_ALIAS_BUDGET") == "1"
        local budgetChecks = 0
        if boundedAlias then
            local read, affordable = rating.ReadBadgeFromStore, rating.HasFrameBudget
            local scan
            function rating:HasFrameBudget()
                if not scan then return affordable(self) end
                budgetChecks = budgetChecks + 1
                return budgetChecks <= 2
            end
            function rating:ReadBadgeFromStore(root, scope, key, singleton, effects)
                local store = root and rating:SavedScopeRecords(root, scope)
                scan = singleton and store and store[key] == nil
                local mark, guid = read(self, root, scope, key, singleton, effects)
                scan = nil
                return mark, guid
            end
        end
        H.fireEvent("PLAYER_LOGIN")
        if mode ~= "seed" then
            assert(saved and addon:GetCharacterDB().guideComparisons == saved, "pending GUID replaced saved decisions")
            UnitGUID = playerGUID
        end
        H.fireEvent("PLAYER_ENTERING_WORLD",false,true)
        if mode == "after" then scene.panel:Show() end
        local function draw()
            scene.registry:TriggerEvent("RefreshStateChange", {[scene.host.Constants.RefreshReason.ItemWidgets] = true})
        end
        local function verify()
            local rows=assert(scene.panel.activeLayouts[1]).buttons
            assert(#rows==2)
            for _,button in ipairs(rows) do
                local badge=assert(button.cornerPlugins.big_bis_list)
                local art=badge:IsVisible() and badge.visualKey and badge.icon:GetTexture()
                if button.BGR.itemID==901002 then
                    assert(art,"saved winner missed host draw")
                    H.expectBadgeArt(badge, badge.icon, 135893)
                    if mode ~= "seed" then
                        local diagnostics = addon.BadgeDiagnostics
                        local draw = assert(diagnostics.hostDraws[button], "The restored glyph missed its first host callback")
                        local location = assert(button.BGR.itemLocation)
                        local source = location.bagID .. ":" .. location.slotIndex
                        assert(draw.visual == badge.visualKey and draw.source == source and draw.frame <= GetTime(),
                            "The host callback recorded the wrong restored glyph or storage copy")
                        local exposure = diagnostics.rows[button]
                        if exposure and exposure.data.shownMs then
                            local observed = exposure.data
                            assert(observed.expectedGlyph == 135893 and observed.expectedGlyph == observed.actualGlyph)
                        end
                    end
                elseif withSituation then
                    assert(art and badge.situationArt:GetTexture() == 132330 and badge.situationArt:IsVisible(),
                        "Saved situational use missed the host draw")
                    H.expectBounded(badge.situationArt, badge, "Managed situation glyph")
                else
                    assert(not art and not (badge.background and badge.background:IsVisible()) and button.cornerPlugins.last:IsVisible(),
                        "saved negative claimed empty corner")
                end
            end
        end
        draw()
        local stats = ui:GetPerformanceStats()
        print("first-category-frame", mode, stats.timingFrame == H.now and stats.frameTime or 0)
        if mode=="seed" then
            H.settle();verify()
            local positive,negative=0,0
            for scope,records in pairs(addon:GetCharacterDB().guideComparisons.comparisons) do
                if scope:sub(1,6)=="badge/" then
                    for _,record in pairs(records) do
                        if record.mark then positive=positive+1 else negative=negative+1 end
                    end
                end
            end
            assert(positive>0 and (withSituation or negative>0))
            local f=assert(io.open(path,"w"))
            f:write("return ",serialize(BigBiSListCharDB));f:close()
            return
        end
        verify()
        if boundedAlias then
            assert(budgetChecks == 2, "The first category draw did not share its completed saved-scope scan")
            print("category-saved-alias-budget", budgetChecks)
        end
        -- A pooled row can lose all runtime binding state between the GUID
        -- becoming readable and the ownership transaction publishing.
        scene.panel:Hide()
        copyGUIDsReady = true
        scene.panel:Show();draw();verify()
        for _=1,8 do draw();verify();H.now=H.now+1/60;H.tick();verify() end
        for _=1,3 do
            scene.panel:Hide();H.tick();scene.panel:Show();draw();verify();H.tick();verify()
        end
        H.settle()
        for _, button in ipairs(assert(scene.panel.activeLayouts[1]).buttons) do
            if button.BGR.itemID == 901002 then
                local observed = assert(addon.BadgeDiagnostics.rows[button]).data
                assert(observed.expectedGlyph == 135893 and observed.actualGlyph == 135893
                    and observed.hostDrawMs and observed.shownMs and observed.hostDrawMs <= observed.shownMs,
                    "The scheduled visibility probe did not confirm the restored first draw")
            end
        end
        assert(comparisons==0 and scores==0 and scans==0, "unchanged presentation repeated comparison work")
        assert(not ui:IsWindowRequested() and not select(2, GameTooltip:GetItem()), "restoration required opening or hovering")
        if withSituation then return end
        local alias = rating:SavedInputKey("bags", "probe", false, 1, 1)
        local scope = "badge/2/fixture-ambiguous"
        rating:SaveBadge(scope,rating:SavedInputKey("bags","probe","Item-history-a",1,1),false)
        local root = assert(rating:CurrentBadgeStore())
        assert(rating:ReadBadge(scope,alias,true)==false and rating:ReadBadge(scope,alias,false)==nil)
        assert(rating:ReadBadgeFromStore(root,scope,alias,true)==false and rating:ReadBadgeFromStore(root,scope,alias,false)==nil)
        rating:SaveBadge(scope,rating:SavedInputKey("bags","probe","Item-history-b",1,1),false)
        assert(rating:ReadBadge(scope,alias,true)==nil,"two historical GUIDs claimed one unreadable copy")
        assert(rating:ReadBadgeFromStore(root,scope,alias,true)==nil,"a new historical GUID left a stale singleton proof")
        local previous = comparisons
        H.equipped[2]=901007
        ui:QueueOwnershipCheck("PLAYER_EQUIPMENT_CHANGED",2)
        for _=1,30 do draw();verify();H.now=H.now+1/60;H.tick();verify() end
        assert(comparisons == previous, "independent worn neck forced head comparisons")
        scene.panel:Hide();H.equipped[1]=901004
        ui:QueueOwnershipCheck("PLAYER_EQUIPMENT_CHANGED",1)
        scene.panel:Show();draw()
        for _,button in ipairs(scene.panel.activeLayouts[1].buttons) do
            assert(not button.cornerPlugins.big_bis_list:IsVisible(),"closed gear change retained stale corner")
        end
        H.settle()
        for _,button in ipairs(scene.panel.activeLayouts[1].buttons) do
            assert(not button.cornerPlugins.big_bis_list:IsVisible(), "settled closed gear change has wrong corner")
        end
    end
    return dofile("tests/replay_forever_category.lua")(H,addon.AcquisitionHighlights,ui,root,{before=before,run=run,exactButtons=exactButtons})
end
