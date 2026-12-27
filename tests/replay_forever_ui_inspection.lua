-- Geometry is in simulated UI units. No pixels or mouse recognition are emulated.
return function(H, ui, addon, rating, selection, fault)
    local function expect(ok, key, detail)
        assert(ok, "inspection/" .. key .. " " .. tostring(detail or ""))
    end
    local function settle()
        H.settle()
        expect(#H.errors == 0, "callback", table.concat(H.errors, "\n"))
    end
    local function visible(predicate)
        for _, frame in ipairs(ui.activeRenderFrames or {}) do
            if frame:IsVisible() and predicate(frame) then return frame end
        end
    end
    local function heading()
        return visible(function(frame) return frame.disclosable and frame.compareSlot end)
    end
    local function item()
        return visible(function(frame) return frame.boundEntityId and frame.identity end)
    end
    local function press(frame)
        expect(frame and frame:IsVisible() and frame:IsEnabled(), "inactive")
        frame:Click()
        settle()
    end
    local function inventory(label)
        if fault~="" then return end
        local names = {}
        for key, frame in pairs(ui) do
            if type(frame)=="table" and frame.scripts then names[frame]=key end
        end
        local function describe(frame)
            if names[frame] then return names[frame] end
            if type(frame.name)=="string" then return frame.name end
            return frame.kind or "Frame"
        end
        for index, frame in ipairs(H.frames) do
            local actions={}
            for _,event in ipairs({"OnClick","OnMouseDown","OnMouseUp","OnEnter","OnTabPressed","OnValueChanged","OnMouseWheel"}) do
                if frame.scripts[event] then actions[#actions+1]=event end
            end
            if #actions>0 and frame:IsVisible() then
                local parent=frame
                while parent and parent~=ui.frame do parent=parent.parent end
                if parent then
                    print("control",label,index,describe(frame), describe(frame.parent),
                        frame:GetLeft(),frame:GetBottom(),frame:GetWidth(),frame:GetHeight(),
                        tostring(frame:IsEnabled()),tostring(frame.selected==true),table.concat(actions,","))
                end
            end
        end
    end
    local function geometry(label)
        inventory(label)
        local bar = ui.listToolbar
        if not bar:IsVisible() then return end
        local menu,header=ui.sortDropdown,ui.stickyColumnHeader
        if header and menu:IsVisible() and menu:GetParent()==header then
            for _,button in ipairs(header.columnButtons) do
                if button:IsVisible() then
                    expect(menu:GetLeft()>=button:GetRight()-.5 or menu:GetRight()<=button:GetLeft()+.5,
                        "overlap",label.."/sort/"..button.label:GetText())
                end
            end
        end
        local names, rects = {}, {}
        for key, value in pairs(ui) do
            if type(value) == "table" and value.parent == bar then names[value] = key end
        end
        for _, frame in ipairs(H.frames) do
            if frame.parent == bar and frame:IsVisible() and
                (frame.kind ~= "Texture" and (frame.kind ~= "FontString" or frame == ui.resultCountText and not ui.resultTotal:IsShown() or frame == ui.resultTotal)) then
                local name = names[frame] or frame.name or frame.kind
                local x, y = frame:GetLeft()-bar:GetLeft(), bar:GetTop()-frame:GetTop()
                local w, h = frame:GetWidth(), frame:GetHeight()
                local text = frame.dropdownText or frame.label and frame.label:GetText() or frame:GetText() or ""
                print("rect", label, name, x, y, w, h, (text:gsub("[\r\n\t]", " ")))
                expect(w>0 and h>0 and frame:GetEffectiveAlpha()>0, "invisible", name)
                if ui.raidInline and (frame==ui.resultCountText or frame==ui.resultTotal) then
                    expect(frame:GetLeft()>=ui.outfitTitle:GetRight() and frame:GetRight()<=ui.tabBar:GetRight()
                        and frame:GetTop()<=ui.tabBar:GetTop() and frame:GetBottom()>=ui.tabBar:GetBottom(),
                        "bounds",label.."/"..name)
                else
                    expect(x>=-.5 and y>=-.5 and x+w<=bar:GetWidth()+.5 and y+h<=bar:GetHeight()+.5, "bounds", label.."/"..name)
                end
                if frame==ui.resultCountText or frame==ui.resultTotal then
                    expect(text~="" and frame:GetStringWidth()<=w+.5, "count", text)
                end
                if frame.label and frame.kind=="Button" then
                    expect(frame.label:GetStringWidth()<=w+.5, "label", name.."/"..text)
                end
                for _, prior in ipairs(rects) do
                    expect(x+w<=prior.x+.5 or prior.right<=x+.5 or y+h<=prior.y+.5 or prior.bottom<=y+.5,
                        "overlap", label.."/"..name.."/"..prior.name)
                end
                rects[#rects+1] = {name=name, x=x, y=y, right=x+w, bottom=y+h}
            end
        end
        if bar:GetWidth()>=808 or label:find("1020") then expect(bar:GetHeight()<=70, "toolbar", label.." "..bar:GetHeight()) end
    end
    local scores, requests = 0, 0
    local score, compare = addon.ForeverScoring.ScoreLoadout, rating.CompareOnce
    addon.ForeverScoring.ScoreLoadout = function(...) scores=scores+1; return score(...) end
    rating.CompareOnce = function(...) requests=requests+1; return compare(...) end
    selection.mode,selection.phase,selection.tab="endgame","PR","By Slot"
    addon:RefreshTooltipPlayerContext()
    -- Measure passive rendering separately from the automatic job.
    local scheduled=0
    function ui:ScheduleRemainingGear(check)
        if check.totals.remaining>0 then scheduled=scheduled+1 end
    end
    ui:Open()
    settle()
    local first=assert(heading(), "missing initial heading")
    if fault=="overlap" then
        local button=ui.slotPickerButton
        assert(button:IsVisible() and ui.filterToggleButton:IsVisible())
        button:ClearAllPoints()
        button:SetPoint("CENTER",ui.filterToggleButton,"CENTER")
    end
    geometry("open")
    if fault=="missing" then ui.collapseSections:Hide() end
    expect(ui.collapseSections:IsVisible() and not ui.expandSections:IsVisible(), "missing")
    local initialKey=first.sectionKey
    local before=ui:GetViewState().collapsedGroups and ui:GetViewState().collapsedGroups[initialKey]
    local open, activated=ui.OpenSlotComparison, nil
    ui.OpenSlotComparison=function(_,data) activated=data.slot end
    local compareSlot=first.compareSlot
    press(first.compareButton)
    ui.OpenSlotComparison=open
    if fault=="child" then press(first) end
    local after=ui:GetViewState().collapsedGroups and ui:GetViewState().collapsedGroups[initialKey]
    expect(activated==compareSlot and before==after,"child")
    if fault=="wrong-click" then first:SetScript("OnClick",function() ui.slotComparison={} end) end
    local key=first.sectionKey
    press(first)
    expect(not ui.slotComparison and ui:GetViewState().collapsedGroups[key], "wrong-click")
    if fault=="inactive" then ui.collapseSections:SetScript("OnClick",function() end) end
    press(ui.collapseSections)
    local groups=ui.renderModel.disclosures
    expect(groups.closed==groups.total and groups.visible==0 and not ui.collapseSections:IsEnabled(),"inactive")
    ui:SelectGrouping("jump:"..key)
    settle()
    expect(not ui.renderModel.hiddenSections[key] and ui.renderModel.disclosures.visible>0,"jump")
    if ui.expandSections:IsEnabled() then ui:SelectGrouping("expand"); settle() end
    expect(not ui.expandSections:IsEnabled() and ui.renderModel.disclosures.closed==0, "expand")
    ui:SelectSort("__asc"); settle()
    ui:SelectSort("__asc"); settle()
    expect(ui:GetViewState().sortDirection=="asc","direction")
    expect(scheduled>0 and scores==0 and requests==0,"passive",scores.."/"..requests)
    local row=assert(item())
    local data, id=row.boundData,row.boundEntityId
    local history=ui:GetRowRecommendationHistory(data)
    if fault=="contradiction" then history.selected.matched=false end
    expect(history and history.selected.matched and history.selected.published,"contradiction",id)
    row.identity:GetScript("OnEnter")(row.identity)
    expect(GameTooltip:IsShown() and GameTooltip:GetOwner()==row.iconButton,"hover")
    local scroll=ui.contentScroll
    local offset=scroll:GetVerticalScroll()
    scroll:SetVerticalScroll(scroll:GetVerticalScrollRange())
    settle()
    expect(not ui:IsCurrentRenderFrame(row) or row.boundEntityId~=id,"recycle")
    if fault=="stale-hover" then GameTooltip:Show() end
    expect(not GameTooltip:IsShown(),"stale-hover")
    scroll:SetVerticalScroll(offset)
    settle()
    row=assert(item())
    expect(row.boundEntityId==id, "return")
    row.identity:GetScript("OnMouseUp")(row.identity,"LeftButton")
    settle()
    if fault=="selection" then ui.selectedItemId=nil end
    expect(ui.selectedItemId==id and ui.details:IsVisible(),"selection")
    ui.detailsScroll:SetVerticalScroll(10)
    ui:ShowInspectorFor(id,ui.selectedItemData,ui.selectedItemMode)
    expect(ui.detailsScroll:GetVerticalScroll()==10,"scroll")
    inventory("inspector")
    press(ui.collapseSections)
    expect(ui.selectedItemId==id and ui.details:IsVisible(),"retained")
    local reveal
    for _, choice in ipairs(ui:GetGroupingDropdownItems()) do
        if choice.value:match("^reveal:") then reveal=choice.value end
    end
    expect(reveal, "reveal")
    ui:SelectGrouping(reveal); settle()
    expect(ui.selectedItemId==id and ui.renderModel.disclosures.visible>0,"reveal")
    if ui.expandSections:IsEnabled() then ui:SelectGrouping("expand"); settle() end
    ui:SetFilter("search","zzzznosuchitemzzzz")
    settle()
    if fault=="filter" then ui.renderModel.rowCount=1 end
    expect((ui.renderModel.rowCount or 0)==0 and not ui.expandSections:IsVisible(),"filter")
    ui:SetFilter("search",""); settle()
    ui:SetFilterDrawerOpen(true); settle(); inventory("filters")
    ui:SetFilterDrawerOpen(false); settle()
    ui:SetSlotPickerOpen(true); settle(); inventory("slot-picker")
    ui:SetSlotPickerOpen(false); settle()
    ui:OpenSettings("appearance"); settle(); inventory("settings")
    ui:ReturnFromSettings(); settle()
    ui:SelectGrouping("none"); settle()
    expect(not ui.expandSections:IsVisible() and not ui.collapseSections:IsVisible(),"ungrouped")
    ui:SelectGrouping("slot"); settle()
    local window=addon:GetAccountDB().profile.window
    for _,density in ipairs({"compact","comfortable"}) do
        window.density=density
        for _,size in ipairs({{1020,560,1},{1160,720,1},{1520,860,.85},{900,600,1.15}}) do
            UIParent:SetSize(size[1]==900 and 1035.5 or 1920,1080)
            window.width,window.height,window.scale=size[1],size[2],size[3]
            ui:RestoreWindow()
            expect(ui.frame:GetWidth()==size[1] and ui.frame:GetScale()==size[3],"window",size[1])
            for _,details in ipairs({false,true}) do
                ui:SetInspectorVisible(details)
                ui:ApplyBodyLayout()
                settle()
                geometry(density.."-"..size[1].."-"..tostring(details))
            end
        end
    end
    UIParent:SetSize(1920,1080)
    ui:SetInspectorVisible(false)
    for _,tab in ipairs({"Equipped","Enhance","Wishlist","By Slot"}) do
        ui:SetTab(tab); settle(); geometry(tab)
    end
    ui:SetPhase("raid-1"); settle(); geometry("raid")
    local contentWidth, barWidth = ui.contentRegion.GetWidth, ui.listToolbar.GetWidth
    for _, w in ipairs({808,830,876,920,1000,1020,1160,1199,1200,1360}) do
        ui.contentRegion.GetWidth=function() return w end
        ui.listToolbar.GetWidth=function() return w end
        ui:LayoutPrimaryControls()
        geometry("raid-" .. w)
    end
    ui.contentRegion.GetWidth,ui.listToolbar.GetWidth=contentWidth,barWidth
    ui:LayoutPrimaryControls()
    ui:SetContentMode("leveling"); settle(); geometry("leveling")
    if ui.searchBox:IsVisible() and ui.levelInput:IsVisible() then
        ui.levelInput:SetFocus()
        ui.levelInput:GetScript("OnTabPressed")(ui.levelInput)
        expect(ui.phaseFocus:HasFocus() and ui.levelingModeButton.focused and not ui.levelInput:HasFocus(),"focus")
        ui.phaseFocus:GetScript("OnEscapePressed")(ui.phaseFocus)
        ui.searchBox:SetFocus()
        ui.searchBox:GetScript("OnTabPressed")(ui.searchBox)
        expect(ui.levelInput:HasFocus() and not ui.searchBox:HasFocus(),"focus")
    end
    print("inspection-passed")
end
