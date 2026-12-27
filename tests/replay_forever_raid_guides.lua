return function(H, ui, addon, rating)
    addon:SetContentMode("endgame")
    addon:SetSelection("Paladin", "Protection", "raid-1", "By Slot")
    local calls, compare = 0, rating.CompareTooltipItem
    rating.CompareTooltipItem = function(self, ...)
        calls = calls + 1
        return compare(self, ...)
    end
    local render, first = ui.RenderListModel
    function ui:RenderListModel(model)
        if model.raid and not first then
            for _, entry in ipairs((model.sourceModel or model).entries) do
                local row = entry.data
                if row and row.stat_identity == "280941" then
                    first = assert(row.raidClaim).grade
                    assert(not row.discoveryPending and row.raidRoute.wowhead)
                    assert(row.raidRoute.method == "encounter" and not row.raidRoute.source)
                end
            end
            assert(first == "BiS Defensive", "first raid publication omitted the defensive reference")
        end
        return render(self, model)
    end
    ui:Open(); H.settle()
    assert(first == "BiS Defensive" and calls == 0)
    ui.RenderListModel = render
    assert(ui.raidPublisher:IsShown() and ui.raidOutfit:IsShown() and not ui.raidAvailable:IsShown())
    assert(addon:GetRaidPublisher() == "Wowhead")
    local function find(key)
        for _, entry in ipairs((ui.renderModel.sourceModel or ui.renderModel).entries) do
            if entry.data and entry.data.stat_identity == key then return entry.data end
        end
    end
    local chest = assert(find("280941"), "missing defensive chest")
    assert(chest.raidClaim.grade == "BiS Defensive" and not chest.discoveryPending)
    assert(chest.discoveryRoute:find("Valdrus Blackthorne",1,true))
    assert(chest.discoveryRoute:find("Method unconfirmed",1,true))
    assert(not addon:RaidAccessOptions(chest.raidRoute))
    assert(not find("280928") or not find("280928").raidClaim)
    assert(addon:RaidConfirmed("280941") and not addon:RaidConfirmed("280928"))
    local details = table.concat(ui:RaidGuideDetails(chest), " / ")
    assert(details:find("Wowhead") and details:find("Icy Veins") and details:find("Method"))
    ui:SetBisPurpose("threat"); H.settle()
    local threat = assert(find("280928"), "missing offensive chest")
    assert(threat.raidClaim.grade == "BiS Offensive")
    ui.topThreeButton:Click(); H.settle()
    assert(not find("280941") and not find("280928") and not find("279025"))
    ui.topThreeButton:Click(); H.settle()
    ui.contentScroll:SetVerticalScroll(120)
    ui:ChooseRaidGuide("Method"); H.settle()
    assert(addon:GetRaidPublisher() == "Method")
    ui:ChooseRaidGuide(nil, "BIS Gear"); H.settle()
    local outfit = assert(find("280928"), "missing Method chest")
    assert(outfit.outfitPosition == 5 and not outfit.published_pick and not find("279025"))
    assert(table.concat(ui:RaidGuideDetails(outfit)):find("279025"))
    ui:ChooseRaidGuide("Icy Veins"); H.settle()
    ui:ChooseRaidGuide(nil, "Full Raid Best in Slot"); H.settle()
    assert(find("280928").raidClaim.publisher == "Icy Veins")
    assert(not find("280928").published_pick)
    ui:SetPhase("PR"); H.settle()
    assert(not ui.raidPublisher:IsShown())
    ui:SetPhase("raid-1"); H.settle()
    assert(addon:GetRaidPublisher()=="Icy Veins" and find("280928").outfitPosition==5)
    ui:ChooseRaidGuide("Wowhead"); H.settle()
    assert(ui.contentScroll:GetVerticalScroll()==120, "publisher change lost scroll")
    ui:SetFilter("search", "280928"); H.settle()
    assert(ui.renderModel.rowCount == 1 and find("280928").raidClaim.publisher == "Wowhead")
    ui:SetFilter("search", ""); H.settle()
    assert(calls == 0, "Guide browsing calculated personal comparisons")
    assert(ui.checkUpgradesButton:IsShown() and ui.checkUpgradesButton:IsEnabled())
    ui.checkUpgradesButton:Click()
    assert(ui.upgradeCheck and ui.upgradeCheck.job, "upgrade job did not start")
    ui.checkUpgradesButton:Click(); H.settle()
    assert(not ui.upgradeCheck.job)
    ui.checkUpgradesButton:Click(); H.settle()
    local scope=ui.upgradeCheck
    assert(not scope.job and scope.totals.remaining==0)
    local compared=0
    for key,state in pairs(scope.states) do
        if state=="compared" then
            assert(type(scope.results[key].delta)=="number")
            compared=compared+1
        end
    end
    assert(compared==scope.done and compared>0 and scope.done<#scope.rows)
    assert(calls > 0, "No exact comparison executed")
    local finished = calls
    ui:ChooseRaidGuide("Method"); H.settle()
    ui:ChooseRaidGuide("Wowhead"); H.settle()
    assert(calls == finished, "publisher change recalculated scores")
    ui:SelectSort("best_upgrade"); H.settle()
    assert(ui.raidAvailable:IsVisible())
    ui.raidAvailable:Click(); H.settle()
    assert(find("13177") and not find("279038"), "Available now did not respect route evidence")
    for _,entry in ipairs((ui.renderModel.sourceModel or ui.renderModel).entries) do
        if entry.data then
            assert(not entry.data.discoveryPending and entry.data.raidDelta > 0)
        end
    end
    ui.raidAvailable:Click(); H.settle()
    assert(calls == finished, "post-settlement filters repeated scoring")
    assert(not addon.ForeverItemDisplays:PendingDiscoverySlot(280941,"item:280941"))
    assert(addon.ForeverItemDisplays:PendingDiscoverySlot(280928,"item:280928"))
end
