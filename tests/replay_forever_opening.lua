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
    -- Isolate passive paint from the automatic comparison subscriber.
    -- Real automatic completion and restore run in the paired ring test.
    local scheduled=0
    if not before then
        function ui:ScheduleRemainingGear(check)
            if check.totals.remaining>0 then scheduled=scheduled+1 end
        end
    end
    ui:Open(); H.settle()
    if not before then assert(scheduled>0,"the list did not request automatic comparison") end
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
                            local personal=frame.cells.personal:GetText()
                            assert(personal~="" and not personal:find("points",1,true) and not frame.cells.personal.isTruncated,personal)
                            if ranked==1 then
                                assert(not data.published_pick and data.discoveryPending and data.raidClaim.grade=="BiS")
                                assert(frame.cells.acquisition:GetText()=="Drop or token disputed" and not frame.cells.acquisition.isTruncated)
                            elseif ranked==2 then
                                assert(data.item_id==278432 and data.raidClaim.conditional and not data.published_pick)
                                assert(frame.subText:IsVisible() and frame.subText:GetText()=="Outside a tier set")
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
        local supplies = ui.tabButtons.Consumables
        assert(supplies:IsVisible() and supplies.label:GetText()=="Consumables")
        assert(ui.tabButtons.Enhance:GetRight()<supplies:GetLeft() and supplies:GetRight()<ui.tabButtons.Wishlist:GetLeft())
        -- The dedicated Consumables destination shares the original header.
        assert(main-1<=23 and slots==17 and ranked>=math.min(count,win.width>=1160 and 6 or 4) and ranked>=4)
        assert(ui.slotPickerButton:IsVisible() and ui.tabButtons.Enhance:IsVisible() and not ui.inspectorToggleButton:IsVisible())
        assert(ui.tabButtons.Equipped:IsVisible() and not gear.full)
        assert(ui.tabButtons.Equipped.label:GetText()=="My Gear")
        assert(ui.expandSections.subtle and ui.collapseSections.subtle and ui.showAlternatives.subtle)
        assert(ui.topThreeButton.toggleMark:GetTexture()=="Interface\\Buttons\\UI-CheckBox-Up")
        assert(not ui.topThreeButton.toggleCheck:IsShown())
        if mode=="full" and gear.strip then
            local grade=gear.buttons.Chest.grade
            assert(grade:GetText()=="#1 BiS\nDefense" and grade:GetBottom()>=gear:GetBottom())
        end
        assert(ui.checkUpgradesButton.nativePanel and ui.filterToggleButton.nativePanel)
        assert(ui.adviceHint:IsVisible() and ui.adviceHint:GetText():match("^0/%d+ compared"))
        assert(ui.adviceHint:GetLeft()>ui.checkUpgradesButton:GetRight() and ui.adviceHint:GetRight()<=ui.frame:GetRight())
        assert(ui.sortDropdown:IsVisible() and ui.sortDropdown:GetParent()==ui.stickyColumnHeader)
        assert(ui.tabButtons.Equipped:GetParent()==(gear.strip and ui.tabBar or gear))
        assert(gear.caption:IsVisible() and gear.caption:GetText():find("Wowhead"))
        if win.width>=1160 then assert(ui.listToolbar:GetHeight()==34) end
        assert(not ui.targetTierLabel and #ui.phaseSelector.buttons==3 and ui.phaseButtons["raid-1"].selected)
        assert(not ui.classDropdown and ui.specDropdown.dropdownText:find("Paladin") and ui.specDropdown.dropdownText:find("Protection"))
        assert(ui.showAlternatives:IsVisible() and not ui.showAlternatives.selected)
        assert(gear.buttons.Head.grade:IsVisible() and gear.buttons.Head.grade:GetText()=="No rank")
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
        assert(grade=="BiS" and claim.grade=="BiS" and order==1)
        local function press(frame,event,key) frame:GetScript(event)(frame,key) end
        local function gotoKey(key)
            local focus=ui.browseFocus
            for i=1,64 do
                if focus.key==key then return end
                press(focus,"OnKeyDown","DOWN")
            end
            error("No keyboard path to "..key)
        end
        win.width,win.height=1020,560
        ui:RestoreWindow(); H.settle(); measure()
        win.width,win.height=1160,720
        ui:RestoreWindow(); H.settle()
        local top=ui.topThreeButton
        top:Click(); H.settle()
        assert(top.toggleCheck:IsVisible() and top.selectionUnderline:IsShown())
        local search=ui:GetFilters()
        search.searchText="280937"; ui:ApplySearchDraft(search); H.settle()
        assert(not top:IsEnabled() and top.toggleCheck:IsVisible() and top.pauseReason=="Top 3 paused during search")
        assert(ui.statusText:GetText():find(top.pauseReason,1,true))
        search.searchText=""; ui:ApplySearchDraft(search); H.settle()
        assert(top:IsEnabled() and top.toggleCheck:IsVisible() and not top.pauseReason)
        top:Click(); H.settle()
        assert(not top.toggleCheck:IsShown() and not top.selectionUnderline:IsShown())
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
        assert(ui.upgradeCheck.job and ui.adviceHint:GetText():match("^%d+/%d+ compared") and ui.checkUpgradesButton.label:GetText()=="Cancel")
        press(focus,"OnEnterPressed"); H.settle()
        assert(not ui.upgradeCheck.job and focus.key=="checkUpgradesButton",tostring(focus.key))
        press(focus,"OnEnterPressed"); H.settle()
        assert(ui.upgradeCheck.completed and ui.raidAvailable:IsVisible())
        local awareness=row(272409)
        assert(awareness.cells.personal:GetText()=="+19.3 points\nSwap Ring 1")
        assert(ui:CheckedRaidAdvice(awareness.boundData,awareness.boundData.item_link):find("Survivability +19.3 points",1,true))
        assert(awareness.boundData.discoveryPending and not awareness.boundData.published_pick)
        assert(awareness.cells.acquisition:GetText()=="Pix Xizzix (reported)\n75 Tarnished Undermine Real")
        assert(row(272408).cells.acquisition:GetText():find("75 Tarnished Undermine Real",1,true))
        assert(row(19325).cells.acquisition:GetText():find("Stormpike Guard · Exalted",1,true))
        assert(row(19325).cells.personal:GetText()=="Equipped")
        assert(row(22339).cells.stat_rank:GetText():find("#4",1,true))
        local callsBefore=scores
        do
            -- Installed Tier 1 pages persisted the delta and loss alone.
            -- Ring 2 is selected, but this swap displaced Ring 1.
            local saved=ui.currentWorkspaceTarget.request.upgradeScope
            local key=awareness.boundData.stat_identity
            local exact=saved.results[key]
            local comparisonsBefore=comparisons
            local copy={}
            for field,value in pairs(awareness.boundData) do copy[field]=value end
            saved.results[key]={delta=exact.delta,loss=exact.loss}
            assert(ui:ProjectRaidCheck(copy,{},saved,{}))
            assert(ui:PersonalColumn(copy)=="+19.3 points\nPrior check")
            local text=assert(ui:CheckedRaidAdvice(copy,copy.item_link))
            assert(text:find("Exact swap not saved",1,true) and text:find("Compare",1,true))
            assert(not text:find("Ring 1") and not text:find("Ring 2"))
            assert(not ui:CheckedRaidAdvice(awareness.boundData,copy.item_link))
            saved.results[key]=exact
            assert(not ui:CheckedRaidAdvice(copy,copy.item_link))
            assert(ui:ProjectRaidCheck(copy,{},saved,{}))
            assert(ui:PersonalColumn(copy)=="+19.3 points\nSwap Ring 1")
            assert(scores==callsBefore and comparisons==comparisonsBefore,"Restoring a prior score requested work")
        end
        do
            -- A zero offset would also pass if Back always jumped to the top.
            local list=ui.contentScroll
            list:SetVerticalScroll(math.min(28,list:GetVerticalScrollRange())); H.settle()
            local top=list:GetVerticalScroll()
            local ring=row(272409)
            assert(top>0 and ring:GetTop()<=list:GetTop()+.5 and ring:GetBottom()>=list:GetBottom()-.5)
            H.wrapDetails=ui.detailsContent
            ring.identity:GetScript("OnMouseUp")(ring.identity,"LeftButton"); H.settle()
            assert(ui:IsInspectorVisible() and ui.selectedItemId==272409)
            assert(ui.detailsReference:GetText():find("Ring 2 · Don Julio",1,true))
            ui.detailsBackButton:Click(); H.settle()
            assert(not ui:IsInspectorVisible() and math.abs(list:GetVerticalScroll()-top)<.5)
            assert(row(272409).cells.personal:GetText():find("Swap Ring 1",1,true))
            assert(gear.reference:GetText():find("Ring 2 · Don Julio",1,true))
            print("ring-back",top,list:GetVerticalScroll(),scores-callsBefore)
        end
        gear.all:Click(); H.settle()
        local unchecked=row(280937).cells.personal:GetText()
        assert(unchecked=="Not checked" or unchecked=="Effect needed" or unchecked=="Set effect",unchecked)
        assert(scores==callsBefore)
        local function selectPurpose(id)
            local call,old=nil,UIDropDownMenu_AddButton
            UIDropDownMenu_AddButton=function(info) if id==info.value then call=info.func end end
            ui.bisPurposeDropdown.clickCover:Click()
            UIDropDownMenu_AddButton=old
            assert(call)(); H.settle()
        end
        -- Independent budget from the reviewed level-60 Paladin model and
        -- this fixed equipment. The raid guide supplies neither score.
        local observe,seen=rating.CompareTooltipItem,{}
        function rating:CompareTooltipItem(context, candidate, ...)
            local result=observe(self,context,candidate,...)
            if candidate.key=="272409" and context.purpose and result then
                local purpose=context.purpose.id
                assert(context.phase=="PR" and context.purpose.scope=="pre_raid" and context.level==60)
                local w=context.weights
                if purpose=="survival" then
                    assert(w.stamina==2 and w.defense==1.25)
                    assert(math.abs(result.delta-(4*2+9*1.25))<1e-8 and not result.conditional)
                elseif purpose=="threat" then
                    -- 5.3 worn Hit plus 3 from talents. Removing 1 loses
                    -- 0.7 melee below cap and a full spell point.
                    local melee=math.min(8,5.3+3)-math.min(8,4.3+3)
                    local hit=(0.7*melee+0.3)*5
                    local expected=8*0.469043-20*0.196998-hit
                    assert(w.hit_percent==5 and w.strength==0.469043 and w.attack_power==0.196998)
                    assert(expected<0 and math.abs(result.delta-expected)<1e-8)
                    assert(result.conditional and result.attackUncertainty=="Pre-Raid stat weights uncertain")
                else error("Unexpected Protection purpose") end
                seen[purpose]=true
            end
            return result
        end
        selectPurpose("threat")
        assert(ui.currentWorkspaceTarget.filters.purpose=="threat" and ui:GetBisPurpose(ui:GetSelection())=="threat")
        assert(gear.buttons.Chest.gradeText=="Unranked")
        selectPurpose("survival")
        assert(ui.currentWorkspaceTarget.filters.purpose=="both")
        gear.buttons.Finger1:Click(); H.settle()
        ui.checkUpgradesButton:Click(); H.settle()
        rating.CompareTooltipItem=observe
        assert(seen.survival and seen.threat,"Missing independent purpose comparison")
        local both=row(272409).cells.personal:GetText()
        assert(both:find("Survival ") and both:find("Threat varies",1,true) and not row(272409).boundData.raidDelta)
        local selection = ui:GetSelection()
        -- Hold access constant to exercise the two independent estimates. A
        -- positive Threat result must not override a disputed route or a lock.
        local scope=ui.currentWorkspaceTarget.request.upgradeScope
        local getRoute=ui.GetSelectedAcquisitionRoute
        local ready=false
        function ui:GetSelectedAcquisitionRoute(candidate,target)
            local option=getRoute(self,candidate,target)
            return option,{status=ready and "ready" or "unknown"}
        end
        local function available(id,a,b)
            local copy={}
            for name,value in pairs(row(id).boundData) do copy[name]=value end
            local check={job=true,target=scope.target,states={[copy.stat_identity]="compared"},reasons={},
                results={[copy.stat_identity]={purposes={survival=a,threat=b}}}}
            local visible=ui:ProjectRaidCheck(copy,{},check,{availableNow=true})
            assert(not copy.raidDelta and copy.raidPurposes==check.results[copy.stat_identity])
            return visible
        end
        assert(not available(22339,-8,4),"unknown access was marked ready")
        ready=true
        assert(available(22339,-8,4) and available(22339,3,nil))
        assert(not available(22339,-8,0) and not available(272409,10,10))
        ui.GetSelectedAcquisitionRoute=getRoute
        local sample={{item_id=280928,item_link="item:280928"},{item_id=280941,item_link="item:280941"}}
        ui:ApplyRaidWishlist(sample,{class=selection.class,spec=selection.spec,phase="raid-1",tab="Wishlist"})
        assert(sample[1].raidClaim and sample[1].raidClaim.grade=="BiS Offensive" and not sample[1].published_pick,
            "dual Wishlist lost the disputed offensive claim or promoted it")
        assert(sample[2].raidClaim and sample[2].raidClaim.grade=="BiS Defensive")
        local function external()
            return rating:GetPublishedSituations("Paladin","Protection","raid-1",280928,"item:280928")
        end
        local situation=assert(external(),"dual external grade missing")
        assert(not situation.plausible and situation.recommendation==sample[1].raidClaim)
        assert(ui.raidAvailable:IsVisible(),"missing Available now after checking two purposes")
        local ring=row(272409)
        local function checkHover()
            ring.identity:GetScript("OnEnter")(ring.identity)
            H.settle()
            local text=H.tooltipText(GameTooltip)
            ring.identity:GetScript("OnLeave")(ring.identity)
            return text
        end
        local hover=checkHover()
        assert(hover:find("Survival +19.3 points vs Ring 1 · Blackstone Ring",1,true),hover)
        assert(hover:find("Threat · Pre-Raid model · Gains may not outweigh losses",1,true) and hover:find("75 Tarnished",1,true))
        assert(hover:find("Wowhead price · 75 Tarnished Undermine Real",1,true))
        assert(hover:find("Check with Pix Xizzix (reported seller)",1,true) and hover:find("Stock and unlock requirements unconfirmed",1,true))
        assert(not hover:find("Vendor unconfirmed",1,true))
        assert(hover:find("Wowhead · #2 · BiS",1,true))
        assert(not hover:find("A comparison requires",1,true))
        assert(hover:find("+9 Defense",1,true) and hover:find("-20 Attack Power",1,true)
            and hover:find("-1 percentage point Hit",1,true),hover)
        assert(not ui:CheckedRaidAdvice(ring.boundData,"item:272408"))
        local rev=scope.revision
        scope.revision=rev-1
        assert(not ui:CheckedRaidAdvice(ring.boundData,"item:272409"))
        scope.revision=rev
        local details=table.concat(ui:RaidGuideDetails(ring.boundData),"\n")
        assert(details:find("Survival ") and details:find("Threat "),"missing separate estimates in Details")
        H.wrapDetails=ui.detailsContent
        ring.identity:GetScript("OnMouseUp")(ring.identity,"LeftButton"); H.settle()
        local blocks=ui.detailsWidgetPools.text
        assert(blocks[1].title:GetText()=="For you" and blocks[1].body:GetText():find("Survival +19.3 points vs Ring 1",1,true))
        assert(blocks[1].body:GetText():find("Threat · Pre-Raid model · Gains may not outweigh losses",1,true))
        assert(blocks[2].title:GetText()=="Acquisition" and blocks[2].body:GetText():find("75 Tarnished",1,true))
        assert(blocks[1].body:GetText():find("Ring 1 · Blackstone Ring",1,true))
        assert(blocks[1].body:GetText():find("+9 Defense",1,true) and blocks[1].body:GetText():find("-20 Attack Power",1,true))
        assert(ui.detailsReference:GetText():find("Selected Ring 2 · Don Julio",1,true))
        assert(blocks[2].body:GetText():find("Wowhead price · 75 Tarnished Undermine Real",1,true))
        assert(blocks[3].title:GetText()=="Next step" and blocks[3].body:GetText():find("Check with Pix Xizzix (reported seller)",1,true))
        assert(blocks[3].body:GetText():find("Stock and unlock requirements unconfirmed",1,true))
        assert(not blocks[3].body:GetText():find("A comparison requires",1,true))
        ui:MarkOwnershipUpdating()
        assert(blocks[1].body:GetText()=="Checking gear" and not ui:CheckedRaidAdvice(ring.boundData,"item:272409"))
        ui.ownershipUpdating=false; ui:RestoreOwnershipAdvice(); H.settle()
        assert(blocks[1].body:GetText():find("Blackstone Ring",1,true))
        assert(ui:StartBrowseFocus() and focus.group=="details")
        local scroll=ui.detailsScroll
        press(focus,"OnKeyDown","PAGEDOWN")
        assert(scroll:GetVerticalScroll()>0 and ui.selectedItemId==272409)
        press(focus,"OnKeyDown","PAGEUP")
        assert(scroll:GetVerticalScroll()==0 and focus.key=="Back")
        ui.detailsCompareButton:Click(); H.settle()
        local comparison=assert(ui.slotComparison)
        assert(comparison.reference.slotKey=="Finger1")
        local checked, partial, explicit = 0, 0
        for _,candidate in ipairs(comparison.rows) do
            local swap=candidate.comparison
            if swap and swap.purposes then
                assert(not swap.score_delta and (swap.purposes.survival or swap.purposes.threat))
                if swap.purposes.survival and swap.purposes.threat then checked=checked+1 else partial=partial+1 end
                assert(not candidate.raidDelta and not candidate.raidPurposes)
                if candidate.item_id==272409 then
                    assert(swap.purposes.survival==11.25 and not swap.purposes.threat)
                    local text=table.concat(ui:RaidGuideDetails(candidate),"\n")
                    assert(text:find("Don Julio",1,true) and text:find("Threat · No reliable estimate",1,true))
                    local hovered=assert(ui:CheckedRaidAdvice(candidate,"item:272409"))
                    assert(hovered:find("Survival +11.3 points vs Don Julio",1,true) and not hovered:find("Blackstone",1,true))
                    explicit=candidate
                end
            end
        end
        assert(checked>0 and partial>0 and explicit,"Compare silently collapsed two purposes")
        -- Rebuild with an earlier same-ID variant ahead of the chosen row.
        local build=ui.RaidComparisonRows
        function ui:RaidComparisonRows(state)
            local rows=build(self,state)
            local sibling={}
            for k,v in pairs(explicit) do sibling[k]=v end
            sibling.stat_identity="272409:999"
            sibling.item_link="item:272409::::::999"
            table.insert(rows,1,sibling)
            return rows
        end
        ui:ShowComparisonDetails(explicit)
        ui:RefreshComparisonPool(true)
        assert(ui.selectedItemData.stat_identity=="272409","Compare rebound Details to another variant")
        ui.RaidComparisonRows=build
        ui:BackToSlotComparison(); H.settle()
        ui:RefreshComparisonPool(true)
        for _,v in ipairs(comparison.rows) do if v.stat_identity=="272409" then explicit=v end end
        assert(ui:SetComparisonReference(explicit))
        assert(comparison.raidPhysical=="Finger1" and comparison.raidReference==explicit)
        for _,candidate in ipairs(comparison.rows) do
            assert(not candidate.comparison.score_delta and candidate.comparison.reference==explicit.name)
        end
        ui:CloseSlotComparison(); H.settle()
        ui.detailsBackButton:Click(); H.settle()
        assert(not ui:CheckedRaidAdvice(explicit,"item:272409"),"held Compare row survived close")
        ui:SelectSort("best_upgrade"); H.settle()
        assert(ui:GetSortDropdownText()=="Best Survival")
        local last,count=math.huge,0
        for _,entry in ipairs((ui.renderModel.sourceModel or ui.renderModel).entries) do
            local data=entry.data
            local delta=data and data.raidPurposes and data.raidPurposes.purposes.survival
            if delta then
                assert(last>=delta,"dual estimates sorted on different scales")
                last,count=delta,count+1
            end
        end
        assert(count>=5)
        ui:SelectGrouping("dungeons"); H.settle()
        ui.checkUpgradesButton:Click(); H.settle()
        local targets=0
        for _,entry in ipairs((ui.renderModel.sourceModel or ui.renderModel).entries) do
            if entry.text and entry.text:find("confirmed upgrade target",1,true) then
                assert(not entry.text:find("pending",1,true),"completed purpose marked pending")
                if entry.text:find("1 confirmed upgrade target",1,true) then targets=targets+1 end
            end
        end
        assert(targets>=1,"dungeon totals ignored completed dual results")
        ui:SelectGrouping("slot"); ui:SelectSort("stat_rank"); H.settle()
        local bothKey=addon:GetTooltipPlayerContext().raidPresentation
        ui.tabButtons.Equipped:Click(); H.settle()
        local assessment = assert(ui.gearPreparation.request)
        assert(assessment.state=="ready" and ui:GetRaidBrowsePurpose(ui:GetSelection())=="both")
        local found
        for _,item in ipairs(assessment.rows) do
            if item.slotKey=="Finger1" then
                local roles={}
                for _,v in ipairs(item.gearAdvice.purposeRows) do roles[v.id]=true end
                found=roles.survival and roles.threat and not item.gearAction
            end
        end
        assert(found,"My Gear lost either the selected copy or one of its purposes")
        ui.tabButtons["By Slot"]:Click(); H.settle()
        local function availableChip()
            for _,chip in ipairs(ui:GetActiveFilterChips()) do
                if chip.label=="Available now" then return chip end
            end
        end
        ui.raidAvailable:Click(); H.settle()
        assert(ui:GetViewState().availableNow and availableChip())
        assert(ui:StartBrowseFocus())
        gotoKey("remove/Available now"); press(focus,"OnEnterPressed"); H.settle()
        assert(focus:HasFocus() and focus.key=="filterToggleButton")
        assert(not ui:GetViewState().availableNow and not availableChip())
        selectPurpose("survival")
        assert(ui:GetBisPurpose(selection)=="threat" and external())
        ui.checkUpgradesButton:Click(); H.settle()
        ui.raidAvailable:Click(); H.settle()
        assert(ui:GetViewState().availableNow)
        assert(ui:StartBrowseFocus())
        gotoKey("clearFilters"); press(focus,"OnEnterPressed"); H.settle()
        assert(focus:HasFocus() and focus.key=="filterToggleButton")
        assert(ui:GetBisPurpose(selection)=="survival" and not external(),"role did not reset")
        assert(addon:GetTooltipPlayerContext().raidPresentation~=bothKey)
        assert(not ui:GetViewState().availableNow and not next(ui:GetActiveFilterChips()))
        assert(row(280937).boundData.raidClaim.order==1 and addon:GetRaidPublisher()=="Wowhead")
        local parent=CreateFrame("Frame",nil,ui.frame)
        parent:SetSize(302,28)
        local removed=false
        local chips={{label=string.rep("x",40)},{label="Bags",clear=function() removed=true end}}
        local layout=ui:GetActiveFilterChipLayout(parent,chips)
        assert(not layout.positions[1] and layout.positions[2])
        ui.fixedActiveFilterBar=ui:CreateActiveFilterBar(parent,chips,layout)
        assert(ui:StartBrowseFocus())
        gotoKey("remove/Bags"); press(focus,"OnEnterPressed")
        assert(removed and focus.key=="filterToggleButton")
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
        for _,size in ipairs({{1020,560,1},{1020,560,1.15},{1020,560,.85},{1160,660,1.15},{1160,660,1}}) do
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
    assert(not find(279025),"an acquisition component was recommended as equipment")
    ui.showAlternatives:Click(); H.settle()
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
