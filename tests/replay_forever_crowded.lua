-- Use actual controls and rendered rows, without substituting widths.
return function(H, ui, addon, rating, mode)
    local baseline = mode=="baseline"
    local ids = {[11]=17713, [12]=19325}
    GetInventoryItemID = function(_, id) return ids[id] end
    GetInventoryItemLink = function(_, id) if ids[id] then return "item:"..ids[id] end end
    addon:SetContentMode("endgame")
    addon:SetSelection("Paladin","Holy","raid-1","By Slot")
    ui:Open(); H.settle()
    if mode=="phase" then
        local raid, pr = ui.phaseButtons["raid-1"], ui.phaseButtons.PR
        local before = table.concat(raid.segmentEdges.top.colorTexture, "/")
        raid:GetScript("OnEnter")(raid)
        assert(table.concat(raid.segmentEdges.top.colorTexture, "/")==before, "hover painted a bright edge")
        assert(raid:GetHighlightTexture():GetAlpha()==0 and raid.phaseTint:IsShown())
        assert(ui.filterToggleButton:GetHighlightTexture():GetAlpha()==1)
        assert(raid.selectionUnderline:IsShown() and not raid.focusRing:IsShown())
        raid:GetScript("OnMouseDown")(raid, "LeftButton")
        assert(not raid.phaseTint:IsShown() and raid.pressed)
        raid:GetScript("OnMouseUp")(raid, "LeftButton")
        assert(raid.phaseTint:IsShown() and not raid.pressed)
        raid:GetScript("OnLeave")(raid)
        ui.searchBox:SetFocus()
        ui.searchBox:GetScript("OnTabPressed")(ui.searchBox)
        local focus = assert(ui.phaseFocus)
        assert(focus:HasFocus() and raid.focusRing:IsShown())
        focus:GetScript("OnKeyDown")(focus,"LEFT")
        assert(pr.focusRing:IsShown() and raid.selectionUnderline:IsShown() and not raid.focusRing:IsShown())
        focus:GetScript("OnEnterPressed")(focus); H.settle()
        assert(pr.selectionUnderline:IsShown() and ui:GetSelection().phase=="PR")
        pr:GetScript("OnEnter")(pr); pr:SetEnabled(false)
        assert(not pr.phaseTint:IsShown() and not pr.focusRing:IsShown() and not pr.hovered)
        pr:SetEnabled(true)
        assert(not pr.phaseTint:IsShown() and not pr.focusRing:IsShown())
        assert(#H.errors==0,table.concat(H.errors,"\n"))
        return
    end
    local window = addon:GetAccountDB().profile.window
    local function measure(tag)
        local scroll, count, first = ui.contentScroll, 0
        for _, row in ipairs(ui.activeRenderFrames or {}) do
            if row.identity and row.boundEntityId and row:IsVisible()
                and row:GetTop() <= scroll:GetTop()+.5 and row:GetBottom() >= scroll:GetBottom()-.5 then
                first = first or row
                count = count + 1
            end
        end
        print("window",tag,window.width,window.density,ui.listToolbar:GetWidth(),ui.listToolbar:GetHeight(),
            scroll:GetWidth(),scroll:GetHeight(),count,ui.raidOutfit.dropdownText,ui.checkUpgradesButton.label:GetText())
        assert(#H.errors==0, table.concat(H.errors,"\n"))
        return count,first
    end
    local page = addon:GetRaidPage("Paladin","Holy","Wowhead")
    local outfit
    for _,entry in ipairs(page.outfits) do if not outfit or #entry.name>#outfit.name then outfit=entry end end
    assert(outfit and #outfit.name>=50)
    ui:ChooseRaidGuide(nil,outfit.name); H.settle()
    ui:SetFilter("ownedState","missing"); H.settle()
    for _, density in ipairs({"comfortable","compact"}) do
        for _, size in ipairs({{1160,660,1},{1020,560,1},{1160,660,1.15},{1020,560,.85}}) do
            window.width,window.height,window.scale,window.density=size[1],size[2],size[3],density
            ui:RestoreWindow(); H.settle()
            local count,row = measure("list")
            if not baseline then
                assert(ui.compactGear and ui.compactGear:IsVisible(),"no equipment beside results")
                assert(row.cells.personal and row.cells.personal:IsVisible(),"missing separate personal column")
                assert(row.cells.personal:GetText()=="Unchecked" or row.cells.personal:GetText()=="Equipped",
                    "passive display looked like a personal verdict")
                assert(row.cells.acquisition:IsVisible() and row.cells.stat_rank:IsVisible())
                assert(row.cells.personal:GetLeft() >= row.cells.stat_rank:GetRight(),"columns overlap")
                assert(ui.compactGear.strip==(size[1]==1020))
                for _,def in ipairs(addon:GetEquipmentSlotDefinitions()) do
                    assert(ui.compactGear.buttons[def.key]:IsVisible(),"lost physical slot "..def.key)
                end
                assert(ui.listToolbar:GetWidth()>=ui.body:GetWidth()-1 and ui.listToolbar:GetHeight()<=70)
                assert(ui.outfitTitle:IsVisible() and ui.outfitTitle:GetText():find(outfit.name,1,true))
                assert(ui.outfitTitle:GetText():find("No verified piece for #7",1,true))
                assert(count >= (size[1]==1160 and 6 or 4), "readable item count")
            end
            assert(row and ui.checkUpgradesButton:IsEnabled(),"empty outfit")
            ui.checkUpgradesButton:Click()
            assert(ui.upgradeCheck and ui.upgradeCheck.job,"upgrade check did not start")
            measure("checking")
            row.identity:GetScript("OnMouseUp")(row.identity,"LeftButton")
            measure("details")
            if not baseline then
                assert(ui.detailsBackButton:IsVisible() and not ui.compactGear:IsVisible())
                assert(ui.inspectorExclusive==(size[1]==1020))
            end
            if ui.upgradeCheck and ui.upgradeCheck.job then ui.checkUpgradesButton:Click() end
            if baseline then ui:SetInspectorVisible(false) else ui.detailsBackButton:Click() end
            H.settle()
            assert(ui:GetRaidOutfit(ui:GetSelection()).name==outfit.name)
        end
    end
    if baseline then return end
    ui:ChooseRaidGuide(nil,"slots"); ui:ClearFilters(); H.settle()
    ui.compactGear.buttons.Finger1:Click(); H.settle()
    assert(ui:GetFocusedBrowseSlot()=="Rings" and ui.compactGear.buttons.Finger1.selected)
    assert(not ui.compactGear.buttons.Finger0.selected)
    local _,ring=measure("rings")
    assert(ring, "no ring candidates")
    local y=ui.contentScroll:GetVerticalScroll()
    ring.identity:GetScript("OnMouseUp")(ring.identity,"LeftButton"); H.settle()
    assert(ui.detailsReference:GetText():find("Ring 2") and (ui.detailsReference:GetText():find("19325") or ui.detailsReference:GetText():find("Julio")))
    assert(ui.detailsSaveButton:IsVisible() and ui.detailsHideButton:IsVisible())
    local selected = ui.detailsCompareButton.boundData
    ui.detailsCompareButton:Click(); H.settle()
    local comparison = assert(ui.slotComparison)
    assert(comparison.reference and comparison.reference.slotKey=="Finger1", "Compare forgot Ring 2")
    local manual
    for _,row in ipairs(comparison.rows) do
        if addon.ForeverItemDisplays:ReviewedComparisonFacts(row.item_id,row.item_link) then manual = row; break end
    end
    assert(manual,"Need a verified alternative for Ring 2")
    local baselineSlot, original = nil, rating.GetComparisonBaseline
    rating.GetComparisonBaseline = function(self,context,row,slot,...)
        baselineSlot = slot
        return original(self,context,row,slot,...)
    end
    assert(ui:SetComparisonReference(manual))
    rating.GetComparisonBaseline = original
    assert(comparison.raidPhysical=="Finger1" and baselineSlot=="Finger1","Manual reference replaced Ring 1")
    assert(ui:SetComparisonReference(comparison.contexts[1]))
    assert(comparison.reference.slotKey=="Finger0")
    ui:CloseSlotComparison(); H.settle()
    assert(ui.detailsReference:GetText():find("Ring 2") and ui.selectedItemId==selected.item_id)
    ui.detailsSaveButton:Click(); H.settle()
    assert(ui:IsWishlisted(selected) and ui.detailsSaveButton.label:GetText()=="Remove")
    ui.detailsSaveButton:Click(); H.settle()
    assert(not ui:IsWishlisted(selected) and ui.detailsSaveButton.label:GetText()=="Save")
    ui.detailsHideButton:Click(); H.settle()
    assert(addon:GetCharacterDB().ignoredItems[tostring(selected.item_id)])
    assert(not ui:IsInspectorVisible() and ui.undoButton:IsVisible(),"hidden result left an empty inspector")
    ui.undoButton:Click(); H.settle()
    assert(not addon:GetCharacterDB().ignoredItems[tostring(selected.item_id)])
    local _,restored = measure("restored")
    assert(restored.boundData.item_id==selected.item_id)
    restored.identity:GetScript("OnMouseUp")(restored.identity,"LeftButton"); H.settle()
    ui.detailsBackButton:Click(); H.settle()
    assert(ui.contentScroll:GetVerticalScroll()==y and ui.compactGear.buttons.Finger1.selected)
    ui.compactGear.all:Click(); H.settle()
    assert(not next(ui:GetFilters().slots))
    ui.compactGear.full:Click(); H.settle()
    assert(ui:GetSelection().tab=="Equipped")
    assert(#H.errors==0,table.concat(H.errors,"\n"))
end
