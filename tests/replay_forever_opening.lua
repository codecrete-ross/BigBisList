return function(H,ui,addon,rating,mode)
    local before = mode=="baseline"
    local create, calls, hidden, scores, comparisons = CreateFrame,0,0,0,0
    local score, compare = addon.ForeverScoring.ScoreLoadout, rating.CompareOnce
    function addon.ForeverScoring:ScoreLoadout(...) scores=scores+1; return score(self,...) end
    function rating:CompareOnce(...) comparisons=comparisons+1; return compare(self,...) end
    local fail = mode=="failure"
    function CreateFrame(kind,...)
        local frame=create(kind,...)
        if kind=="PlayerModel" then
            function frame:SetUnit(unit)
                assert(unit=="player")
                calls=calls+1
                if not self:IsVisible() or self:GetWidth()<=0 or self:GetHeight()<=0 then hidden=hidden+1; return false end
                if fail then return false end
                if self.scripts.OnModelLoaded then self.scripts.OnModelLoaded(self) end
                return true
            end
        end
        return frame
    end
    if mode=="full" then
        local equipment={22091,275736,14552,nil,280941,278240,278267,280926,22088,278418,
            17713,19325,14557,13965,17078,22383,12602,23203}
        GetInventoryItemID=function(_,slot) return equipment[slot] end
        GetInventoryItemLink=function(_,slot) if equipment[slot] then return "item:"..equipment[slot] end end
        H.itemNames[17713],H.itemNames[19325]="Blackstone Ring","Don Julio's Band"
    end
    addon:SetContentMode("endgame")
    addon:SetSelection("Paladin","Protection","raid-1","By Slot")
    local win=addon:GetAccountDB().profile.window
    win.width,win.height,win.scale,win.density=1160,720,1,"compact"
    ui:Open(); H.settle()
    assert(addon:GetRaidPublisher()=="Wowhead" and ui:GetRecommendationSource("raid-1")=="guide")
    local gear=assert(ui.compactGear)
    local function measure()
        local count,ranked,slots,main,other,first=0,0,0,0,0
        local scroll=ui.contentScroll
        local function rect(frame,kind,text)
            print("draw",kind,frame:GetLeft()-ui.frame:GetLeft(),ui.frame:GetTop()-frame:GetTop(),
                frame:GetWidth(),frame:GetHeight(),(tostring(text or ""):gsub("[\t\n]"," ")))
        end
        print("screen",mode,win.width,win.height,win.scale,win.density)
        for _,frame in ipairs(H.frames) do
            if frame:IsVisible() and (frame.scripts.OnClick or frame==ui.searchBox or frame.scripts.OnMouseUp) then
                local p=frame
                while p and p~=ui.frame and p~=ui.titleBar and p~=ui.contextBar and p~=ui.tabBar
                    and p~=ui.listToolbar and p~=gear do p=p.parent end
                if p==ui.frame then other=other+1
                elseif p and frame.art and p==gear then
                    slots=slots+1
                    rect(frame,"slot",frame.grade and frame.grade:GetText())
                elseif p then
                    main=main+1
                    rect(frame,"button",frame==ui.searchBox and "Search" or frame.parent.dropdownText
                        or frame.label and frame.label:GetText() or frame.name or frame.kind)
                    if frame.label and frame.label:IsVisible() and frame.label:GetText()~="" and not before then
                        assert(frame.label:GetStringWidth()<=frame:GetWidth()-11, "clipped "..frame.label:GetText())
                    end
                end
            end
        end
        for _,frame in ipairs(ui.activeRenderFrames) do
            if frame:IsVisible() and frame:GetTop()<=scroll:GetTop()+.5 and frame:GetBottom()>=scroll:GetBottom()-.5 then
                if frame.identity and frame.boundEntityId then
                    local data=frame.boundData
                    count=count+1
                    first=first or data
                    if data.raidClaim and data.raidClaim.kind=="ranked" then
                        ranked=ranked+1
                        if not before then
                            assert(frame.cells.stat_rank:GetText():find("#"..data.raidClaim.order,1,true))
                            local route=frame.cells.acquisition:GetText()
                            assert(not route:find("PvP · PvP") and not route:find("Unconfirmed · Unconfirmed"))
                            assert(not frame.nameText.isTruncated,frame.nameText.fullText)
                            assert(frame.cells.personal:GetText()=="")
                            if ranked==1 then
                                assert(not data.published_pick and data.discoveryPending and data.raidClaim.grade=="BiS")
                                assert(frame.cells.acquisition:GetText()=="Drop or token disputed" and not frame.cells.acquisition.isTruncated)
                            elseif ranked==2 then
                                assert(data.item_id==278432 and data.raidClaim.conditional and not data.published_pick)
                            end
                        end
                    end
                    rect(frame,"item",table.concat({data.name,frame.cells.stat_rank:GetText(),frame.cells.personal:GetText(),
                        frame.cells.acquisition:GetText(),frame.cells.owned:GetText()}," | "))
                elseif frame.disclosable then rect(frame,"section",frame.label:GetText()) end
            end
        end
        print("opening",win.width,win.height,win.scale,win.density,main,slots,other,count,ranked,first and first.item_id,
            calls,hidden,ui.renderModel.rowCount)
        assert(scroll:GetVerticalScroll()==0 and #H.errors==0,table.concat(H.errors," / "))
        if before then return end
        assert(first and first.slot=="Head" and first.item_id==280937 and first.raidClaim.order==1,
            "wearable publisher rankings must lead")
        assert(main<=23 and slots==17 and ranked>=math.min(count,win.width>=1160 and 6 or 4) and ranked>=4)
        assert(not ui.slotPickerButton:IsVisible() and not ui.inspectorToggleButton:IsVisible())
        assert(ui.tabButtons.Equipped:IsVisible() and not gear.full)
        assert(ui.tabButtons.Equipped.label:GetText()=="Assess gear")
        assert(ui.expandSections.subtle and ui.collapseSections.subtle and ui.showAlternatives.subtle)
        assert(ui.checkUpgradesButton.nativePanel and ui.filterToggleButton.nativePanel)
        assert(ui.adviceHint:IsVisible() and ui.adviceHint:GetText()=="For you · Not checked")
        assert(ui.tabButtons.Equipped:GetParent()==(gear.strip and ui.tabBar or gear))
        assert(gear.caption:IsVisible() and gear.caption:GetText():find("Wowhead"))
        if win.width>=1160 then assert(ui.listToolbar:GetHeight()==34) end
        assert(not ui.targetTierLabel and #ui.phaseSelector.buttons==3 and ui.phaseButtons["raid-1"].selected)
        assert(not ui.classDropdown and ui.specDropdown.dropdownText:find("Paladin") and ui.specDropdown.dropdownText:find("Protection"))
        assert(ui.showAlternatives:IsVisible() and not ui.showAlternatives.selected)
        assert(gear.buttons.Head.grade:IsVisible() and gear.buttons.Head.grade:GetText()=="Unranked")
        assert(gear.buttons.Finger1.grade:GetText()==(mode=="full" and "#1 BiS" or "Empty"))
        assert(hidden==0 and calls>0,"model bound before visibility")
        if not gear.strip then
            assert(gear.model:IsVisible()==not fail and gear.fallback:IsVisible()==fail,"missing model or fallback")
        else assert(not gear.model:IsVisible()) end
    end
    measure()
    if mode=="full" then
        local function row(id)
            for _,frame in ipairs(ui.activeRenderFrames) do
                if frame:IsVisible() and frame.identity and frame.boundData.item_id==id then return frame end
            end
            error("Missing visible row "..id)
        end
        assert(gear.buttons.Chest.gradeText=="#1 BiS Defensive" and gear.buttons.Finger0.gradeText=="Unranked")
        for _,d in ipairs(addon:GetEquipmentSlotDefinitions()) do
            local b=gear.buttons[d.key]
            assert(b:IsVisible() and b.grade:IsVisible() and b.grade:GetStringWidth()<=b.grade:GetWidth())
            if d.key=="Finger1" then
                local pick,order=addon:PublishedWornPick("Paladin","Protection","19325",19325,d,"Alliance","survival")
                assert(pick.order~=order and order==1,"page-wide order used for a slot")
            end
        end
        local grade,claim,order=ui:WornGuideGrade(addon:GetEquipmentSlotDefinitions()[1],
            {item_id=280937,item_link="item:280937",slotId=1},ui:GetSelection(),"survival",nil,"Alliance")
        assert(grade=="Unverified" and claim.grade=="BiS" and order==1)
        local function press(frame,event,key) frame:GetScript(event)(frame,key) end
        local function gotoKey(key)
            local focus=ui.browseFocus
            for i=1,32 do
                if focus.key==key then return end
                press(focus,"OnKeyDown","DOWN")
            end
            error("No keyboard path to "..key)
        end
        gear.buttons.Finger1:Click(); H.settle()
        assert(gear.reference:GetText():find("Ring 2 · Don Julio's Band · #1 BiS",1,true))
        assert(ui.slotContextFrame.items[1].name:GetText()=="Ring 1 · Blackstone Ring")
        assert(ui.slotContextFrame.items[2].name:GetText()=="Ring 2 · Don Julio's Band")
        assert(ui:StartBrowseFocus())
        local focus=ui.browseFocus
        assert(focus.key=="Finger1" and ui.keyboardCaption:find("Don Julio",1,true))
        ui:MarkOwnershipUpdating()
        assert(gear.reference:GetText()=="Checking gear" and ui.keyboardCaption=="Checking gear")
        gear:Hide(); ui:ApplyBodyLayout(); H.settle()
        assert(not gear.model:IsVisible() and gear.fallback:IsVisible())
        ui.ownershipUpdating=false; ui:RestoreOwnershipAdvice(); ui:ScheduleRefresh(nil,"inventory confirmed"); H.settle()
        assert(gear.model:IsVisible() and gear.reference:GetText():find("Don Julio",1,true))
        assert(ui:StartBrowseFocus())
        gotoKey("filterToggleButton"); press(focus,"OnEnterPressed"); H.settle()
        assert(ui.filterSearch:HasFocus())
        ui.filterSearch:SetText("zone"); H.settle(); press(ui.filterSearch,"OnTabPressed")
        assert(focus.group=="filters" and focus.key:match("^zone/"))
        gotoKey("next"); press(focus,"OnEnterPressed"); H.settle()
        assert(ui.filterMatchPage==2)
        press(focus,"OnEscapePressed"); H.settle()
        assert(focus.key=="filterToggleButton" and not ui.filterDrawerOpen)
        assert(scores==0 and comparisons==0,"passive checks performed work")
        gotoKey("checkUpgradesButton"); press(focus,"OnEnterPressed")
        assert(ui.upgradeCheck.job and ui.adviceHint:GetText()=="For you · Checking")
        press(focus,"OnEnterPressed"); H.settle()
        assert(not ui.upgradeCheck.job and focus.key=="checkUpgradesButton",tostring(focus.key))
        press(focus,"OnEnterPressed"); H.settle()
        assert(ui.upgradeCheck.completed and ui.raidAvailable:IsVisible())
        local awareness=row(272409)
        assert(awareness.cells.personal:GetText()=="+19.3 points\nSwap Ring 1")
        assert(awareness.boundData.discoveryPending and not awareness.boundData.published_pick)
        assert(awareness.cells.acquisition:GetText()=="Pix Xizzix (reported)\n75 Tarnished Undermine Real")
        assert(row(272408).cells.acquisition:GetText():find("75 Tarnished Undermine Real",1,true))
        assert(row(19325).cells.acquisition:GetText():find("Stormpike Guard · Exalted",1,true))
        assert(row(19325).cells.personal:GetText()=="Equipped")
        assert(row(22339).cells.stat_rank:GetText():find("#4",1,true))
        local callsBefore=scores
        gear.all:Click(); H.settle()
        assert(row(280937).cells.personal:GetText()=="","untested result labelled unavailable")
        assert(scores==callsBefore)
        local function selectPurpose(id)
            local call,old=nil,UIDropDownMenu_AddButton
            UIDropDownMenu_AddButton=function(info) if id==info.value then call=info.func end end
            ui.bisPurposeDropdown.clickCover:Click()
            UIDropDownMenu_AddButton=old
            assert(call)(); H.settle()
        end
        selectPurpose("threat")
        assert(ui.currentWorkspaceTarget.filters.purpose=="threat" and ui:GetBisPurpose(ui:GetSelection())=="threat")
        assert(gear.buttons.Chest.gradeText=="Unranked")
        selectPurpose("survival")
        assert(ui.currentWorkspaceTarget.filters.purpose=="both")
        gear.buttons.Finger1:Click(); H.settle()
        ui.checkUpgradesButton:Click(); H.settle()
        local both=row(272409).cells.personal:GetText()
        assert(both:find("Survival ") and both:find("Threat ") and not row(272409).boundData.raidDelta)
        assert(#H.errors==0,table.concat(H.errors," / "))
        return
    end
    if fail then
        local previous=calls
        for i=1,120 do H.now=H.now+1/60; H.tick() end
        assert(calls==previous,"idle model retry")
        fail=false
        H.fireEvent("UNIT_MODEL_CHANGED","player"); H.settle()
        assert(gear.model:IsVisible() and not gear.fallback:IsVisible())
        return
    end
    for _,density in ipairs({"compact","comfortable"}) do
        for _,size in ipairs({{1020,560,1},{1020,560,.85},{1160,660,1.15},{1160,660,1}}) do
            win.width,win.height,win.scale,win.density=size[1],size[2],size[3],density
            ui:RestoreWindow(); H.settle(); measure()
        end
    end
    if before then return end
    local previous=calls
    H.fireEvent("UNIT_MODEL_CHANGED","target"); H.settle(); assert(calls==previous)
    ui.filterToggleButton:Click(); H.settle(); assert(not gear:IsVisible() and ui.tabButtons.Equipped:IsVisible())
    H.fireEvent("UNIT_MODEL_CHANGED","player"); H.settle(); assert(calls==previous)
    ui.filterToggleButton:Click(); H.settle(); assert(calls>previous and gear.model:IsVisible())
    local slot=gear.buttons.Finger1
    local equipped=ui.currentOwned.equippedSlots
    equipped.Finger1={item_id=19325,item_link="item:19325",slotId=12}
    ui:ApplyBodyLayout()
    assert(slot.grade:GetText()=="#1 BiS" and slot.grade:IsVisible())
    equipped.Finger1.item_link="item:19326"
    ui:ApplyBodyLayout()
    assert(slot.grade:GetText()=="Unknown","mismatched link retained rank")
    equipped.Finger1=nil
    ui:ApplyBodyLayout()
    local function find(id)
        for _,e in ipairs((ui.renderModel.sourceModel or ui.renderModel).entries) do
            if e.data and e.data.item_id==id then return e.data end
        end
    end
    assert(ui:PersonalColumn(assert(find(17966)),"missing")~="Token")
    assert(ui:PersonalColumn(assert(find(279025)),"missing")=="Token")
    ui:SetFilter("search","head of onyxia"); H.settle()
    local seen={}
    for _,row in ipairs(ui.activeRenderFrames) do
        if row.boundData and row.identity and row:IsVisible() then
            local id=row.boundData.item_id
            assert(row.subText:IsVisible() and row.subText:GetText():find(tostring(id),1,true))
            seen[id]=true
        end
    end
    assert(seen[18422] and seen[18423],"same-name drops lost")
    assert(scores==0 and comparisons==0,"passive list compared items")
    assert(#H.errors==0,table.concat(H.errors,"\n"))
end
