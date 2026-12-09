-- Exercise the client's personal bank-away layout with original AsBags ShowTab,
-- cached button pooling, actual corner arbitration, and unreadable live tabs.
return function(H, highlights, ui, host, registry, settings, root, checkFirstDraw, bankHostStart)
    local function noop() end
    local function cached(id) return {itemID=id, itemLink="item:"..id, itemCount=1, quality=2, iconTexture=1} end
    local own, alt = "owner", "alternate"
    local ownData = {details={character=own}, bankTabs={{slots={cached(901004),cached(901006),cached(901006),cached(901007)}}}}
    local altData = {details={character=alt}, bankTabs={{slots={cached(901004)}}}}
    Syndicator.API.GetCurrentCharacter = function() return own end
    Syndicator.API.GetCharacter = function(owner) return owner == own and ownData or owner == alt and altData end
    Syndicator.Constants.AllBankIndexes = {6}
    Syndicator.Constants.BankTabsAsBags, Syndicator.Constants.CharacterBankTabsActive = true, true
    Enum.BankType={Character=1,Account=2}
    local bankSources={"ItemViewCommon/BankViewCharacterTabsAsBagsView.lua", "CategoryViews/BankViewCharacterTabsAsBagsView.lua"}
    for _,path in ipairs(bankSources) do assert(loadfile(root.."/Baganator/"..path))("Baganator",host) end
    settings.CATEGORY_ITEM_GROUPING,settings.SHOW_SEARCH_BOX,settings.BANK_VIEW_WIDTH=true,true,8
    host.Locales={XS_BANK="%s's Bank"}; host.Constants.ButtonFrameOffset=0
    host.CategoryViews.ComputeGamepadGrid=noop
    host.CategoryViews.Utilities.GetBagTypes=function() return {0} end
    host.Utilities.GetSpacing=function()return 0,0,0 end
    host.Utilities.AddGeneralDropSlot=noop
    host.Utilities.AddBagSortManager,host.Utilities.AddBagTransferManager,host.Utilities.AddScrollBar=noop,noop,noop
    host.ItemViewCommon.BankContainerTabSlotsMixin={OnLoad=noop,SetMode=noop,Update=noop}
    local physical
    C_Container={GetContainerNumSlots=function(b)return b==6 and physical and #physical or 0 end,
        GetContainerItemLink=function(b,s)return b==6 and physical and physical[s] and physical[s].itemLink end,
        GetContainerItemID=function(b,s)return b==6 and physical and physical[s] and physical[s].itemID end}
    C_Container.GetContainerItemInfo=function(b,s)return {hyperlink=C_Container.GetContainerItemLink(b,s)} end
    GetContainerNumSlots,GetContainerItemLink,GetContainerItemID=C_Container.GetContainerNumSlots,C_Container.GetContainerItemLink,C_Container.GetContainerItemID
    C_Bank={FetchPurchasedBankTabIDs=function()return {6} end}
    C_Item.DoesItemExist=function(loc)return C_Container.GetContainerItemID(loc.bagID,loc.slotIndex)~=nil end
    C_Item.GetItemGUID,C_Item.GetItemSpell,C_Item.IsLocked=noop,noop,noop
    C_Item.GetItemMaxStackSizeByID=function()return 1 end
    SetItemButtonDesaturated,ClearItemButtonOverlay,SetItemButtonCount=noop,noop,noop
    host.ItemViewCommon.Utilities.GetCategoryDataKeyNoCount=function(data)return data.itemLink end
    host.ItemViewCommon.Utilities.GetCategoryDataKey=host.ItemViewCommon.Utilities.GetCategoryDataKeyNoCount
    host.ItemButtonUtil.GetPaddingAndSize=function()return 0,37 end
    local bank=CreateFrame("Frame","Baganator_CategoryViewBankViewFrameTest",UIParent)
    bank:SetSize(400,300);bank:SetPoint("CENTER")
    host.Skins.allFrames = {{regionType = "ButtonFrame", region = bank}}
    host.Skins.skinListeners = {}
    local pane=CreateFrame("Frame",nil,bank);pane:SetAllPoints(bank)
    bank.Character,bank.currentTab,bank.liveBankActive=pane,pane,false
    pane.location,pane.lastCharacter,pane.liveCharacter="character_bank",own,own
    pane.ScrollBox=CreateFrame("Frame",nil,pane);pane.ScrollBox:SetAllPoints(pane)
    pane.Container=CreateFrame("Frame",nil,pane.ScrollBox);pane.Container:SetAllPoints(pane.ScrollBox)
    pane.Container.Layouts,pane.LiveLayouts,pane.CachedLayouts={},{},{}
    bank.ButtonsManager={AddButton=noop,Arrange=noop,SetGamepadDown=noop,active={topLeft={}}}
    bank.SearchWidget=CreateFrame("Frame",nil,bank);bank.SearchWidget.SearchBox=CreateFrame("Frame",nil,bank.SearchWidget)
    bank.SearchWidget.LinkDown,bank.SetTitle,bank.OnTabFinished=noop,noop,noop
    pane.BankMissingHint=CreateFrame("Frame",nil,pane);pane.BankMissingHint:Hide()
    pane.CurrencyWidget=CreateFrame("Frame",nil,pane)
    pane.CurrencyWidget.UpdateCurrencies,pane.CurrencyWidget.UpdateCurrencyTextPositions=noop,noop
    pane.CurrencyWidget.AddGamepadUp,pane.CurrencyWidget.AddGamepadLeft=noop,noop
    pane.DepositReagentsButton=CreateFrame("Button",nil,pane)
    pane.GetButtonsWidth=function()return 0 end
    pane.OnFinished,pane.ApplySearch=noop,noop
    local mixin=BaganatorCategoryViewBankViewCharacterTabsAsBagsViewMixin
    pane.GetActiveLayouts=mixin.GetActiveLayouts
    pane.SetLiveCharacter,pane.NotifyBagUpdate=mixin.SetLiveCharacter,mixin.NotifyBagUpdate
    local draws=0
    function bank:UpdateView()
        draws=draws+1
        mixin.ShowTab(pane,pane.lastCharacter,self.liveBankActive)
    end
    BaganatorItemViewCommonBankViewCharacterTabsAsBagsViewMixin.OnLoad(pane)
    pane.refreshState.ItemData,pane.refreshState.ItemWidgets=true,true
    local function pool(create)
        local p={all={},active=0}
        function p:Acquire()
            self.active=self.active+1
            if not self.all[self.active] then self.all[self.active]=create() end
            return self.all[self.active]
        end
        function p:ReleaseAll() for _,v in ipairs(self.all) do v:Hide() end;self.active=0 end
        function p:Release(v) v:Hide() end
        return p
    end
    local create=CreateFrame
    local function label()
        local f=create("Frame",nil,pane);f.Resize=noop
        f.GetFontString=function()return {GetUnboundedStringWidth=function()return 70 end} end
        return f
    end
    local manager=Mixin(create("Frame",nil,pane),host.CategoryViews.BagLayoutMixin)
    pane.LayoutManager=manager
    manager.labelsPool,manager.dividerPool,manager.sectionButtonPool=pool(label),pool(label),pool(label)
    local function pass(_,x,done)done()end
    manager.SpecialisedSplitting={Cancel=noop,ApplySplitting=pass}
    manager.ItemsPreparation={PrepareItems=pass,CleanItems=noop}
    manager.CategoryFilter={Cancel=noop,ApplySearches=function(_,_,_,done)done()end}
    manager.CategoryGrouping={Cancel=noop,ApplyGroupings=pass}
    manager.CategorySort={Cancel=noop,ApplySorts=pass}
    manager.RestoreGamepadFocus=noop
    host.CategoryViews.ComposeCategories=function(items)
        return {details={{type="category",source="gear",label="Gear",section={},results=items}}}
    end
    host.ItemViewCommon.GetCachedItemButtonPool=function(layout)
        return pool(function()
            local b=create("Button",nil,layout);b:SetSize(37,37);b.icon=b:CreateTexture()
            local mixin = BaganatorRetailCachedItemButtonMixin
            b.SetItemButtonQuality,b.UpdateTooltip=noop,mixin.UpdateTooltip
            b.SetItemDetails,b.UpdateTextures=mixin.SetItemDetails,mixin.UpdateTextures
            b:SetScript("OnEnter", mixin.OnEnter)
            b:SetScript("OnLeave", mixin.OnLeave)
            return b
        end)
    end
    local f=assert(io.open(root.."/Baganator/ItemViewCommon/Layouts.xml","r"))
    local xml=f:read("*a");f:close()
    CreateFrame=function(kind,name,parent,template)
        local frame=create(kind,name,parent,template)
        if template=="BaganatorLiveCategoryLayoutTemplate" or template=="BaganatorCachedCategoryLayoutTemplate" then
            local def=assert(xml:match('<Frame name="'..template..'"[^>]+>'))
            table.insert(parent[assert(def:match('parentArray="([^"]+)"'))],frame)
            Mixin(frame,_G[assert(def:match('mixin="([^"]+)"'))])
            frame:SetSize(37,37)
            frame.refreshState,frame.buttons,frame.buttonsByKey,frame.indexFrames={},{},{},{}
            frame.indexFramesPool=pool(function()return create("Frame",nil,frame)end)
            if template=="BaganatorCachedCategoryLayoutTemplate" then frame.buttonPool=host.ItemViewCommon.GetCachedItemButtonPool(frame) end
            frame.SearchMonitor={StartSearch=noop}
        end
        return frame
    end
    local high=false
    local function init(b)return create("Frame",nil,b)end
    Baganator.API.RegisterCornerWidget("Higher","first",function()return high end,init,nil,true)
    Baganator.API.RegisterCornerWidget("Lower","last",function()return true end,init,nil,true)
    BigBiSListData.stat_rank.items["901008"]={901008,"Fixture better head","Head",1,{stamina=16,intellect=0}}
    BigBiSList:GetCharacterDB().bankCache={scanned=true,links={"item:901004","item:901006","item:901006"},
        locations={"6:1","6:2","6:3"},guids={},carriedAtScan={}}
    GetBuildInfo=function()return "1.60.1",os.getenv("BBL_REPLAY_BUILD") or "71139",nil,16001 end
    if checkFirstDraw then
        H.fireEvent("ADDON_LOADED", "BigBiSList")
        H.fireEvent("ADDON_LOADED", "Baganator")
    else
        highlights:Initialize()
    end
    host.ItemButtonUtil.UpdateSettings()
    ui:Invalidate("ownership","remote-bank-fixture");H.settle()
    bank:UpdateView();H.settle()
    local observer=BigBiSList.BadgeDiagnostics
    local function current(id)
        for _,l in ipairs(pane.activeLayouts or {}) do
            for _,b in ipairs(l.buttons or {}) do if b.BGR.itemID==id then return b end end
        end
    end
    local function shown(id)
        local row=current(id)
        local w=row and row.cornerPlugins.big_bis_list
        return w and w:IsVisible() and w.visualKey and w.icon:GetTexture()
    end
    local function outcome(id)
        local row=observer.rows[current(id)]
        return row and row.data.outcome
    end
    assert(shown(901004) and not shown(901006))
    local badge = current(901004).cornerPlugins.big_bis_list
    H.expectBadgeArt(badge, badge.icon, 135893)
    assert(current(901006).BGR.itemCount==2 and outcome(901006)=="negative", tostring(outcome(901006)))
    assert(outcome(901007)=="bankHistoryMismatch", tostring(outcome(901007)))
    local offer = highlights:GetTooltipOffer(current(901004),901004,"item:901004")
    assert(offer and offer.remoteBank and offer.sourceId=="6:1","winner lost held-copy tooltip identity")
    local function updateHistory(confirmed)
        ownData.bankTabs[1].slots[4] = cached(confirmed and 901007 or 901008)
        registry:TriggerEvent("BagCacheUpdate", own, {bank = {[6] = true}, bags = {}, containerBags = {}})
    end
    if bankHostStart then
        local scene = {bank = bank, pane = pane, owner = own, ownerData = ownData, current = current, badge = shown,
            outcome = outcome, setPhysical = function(value) physical = value end}
        return dofile("tests/replay_forever_bank_host_events.lua")(H, host, registry, settings, root, scene, bankHostStart)
    end
    if checkFirstDraw then return checkFirstDraw(current(901004), offer, current, updateHistory) end
    local addon, rating = BigBiSList, BigBiSList.ForeverGearRating
    local scorer, settingsProfile = addon.ForeverScoring, addon:GetAccountDB().profile
    local original, checks = rating.GetStorageComparison, 0
    function rating:GetStorageComparison(context, candidate, position, ...)
        if candidate.entry.item_id == 901004 and position == "6:1" then checks = checks + 1 end
        return original(self, context, candidate, position, ...)
    end
    IsModifiedClick, ResetCursor = noop, noop
    local row = current(901004)
    H.modifiers.alt = true
    BaganatorRetailCachedItemButtonMixin.UpdateTooltip(row)
    H.settle()
    assert(checks > 0 and H.tooltipText(GameTooltip):lower():find("best owned", 1, true), H.tooltipText(GameTooltip))
    local firstDraw, preparedChecks = H.tooltipText(GameTooltip), checks
    for _ = 1, 10 do BaganatorRetailCachedItemButtonMixin.UpdateTooltip(row); H.settle() end
    assert(checks == preparedChecks and H.tooltipText(GameTooltip) == firstDraw, "Cached bank redraw rescored the same copy")
    GameTooltip:Hide()
    H.modifiers.alt, rating.GetStorageComparison = false, original
    local tooltip = {normal = {lines = {"Prepared bank comparison"}}}
    highlights.warm = {owned = ui.currentOwned, player = addon:GetTooltipPlayerContext(), revision = scorer.revision,
        modelRevision = scorer.adviceModelRevision, talents = scorer.talentSignature, defense = ui.defenseSignature,
        quest = ui.questRevision, access = ui.currentAccess,
        settings = rating:SavedInputKey(settingsProfile.tooltips, addon:GetEncounterSignature()),
        entries = {["6:1"] = {kind = "bank", link = offer.link, guid = offer.guid, tooltip = tooltip}}}
    assert(not ui.personalBankOpen and highlights:GetWarmTooltip(901004, offer.link, offer.row, nil, offer) == tooltip)
    assert(not highlights:GetWarmTooltip(901004, offer.link, offer.row, nil, nil), "Closed bank requires a verified offer")
    assert(not highlights:GetWarmTooltip(901006, "item:901006", offer.row, nil, offer), "A recycled row used the old item's advice")
    updateHistory(false);H.settle()
    assert(not shown(901004) and outcome(901004)=="bankGroupUnconfirmed",tostring(outcome(901004)))
    updateHistory(true);H.settle()
    assert(shown(901004))
    assert(not pane.isLive and bank.currentTab==bank.Character and not current(901004).BGR.itemLocation)
    local first=draws
    high=true;registry:TriggerEvent("RefreshStateChange",{ItemWidgets=true})
    for _=1,12 do H.now=H.now+1/60;H.tick() end
    assert(draws-first<=2 and current(901004).cornerPlugins.first:IsVisible() and not shown(901004))
    high=false;registry:TriggerEvent("RefreshStateChange",{ItemWidgets=true});H.settle()
    assert(shown(901004))
    pane.lastCharacter=alt;pane.refreshState.ItemData=true;bank:UpdateView();H.settle()
    assert(not highlights:GetWarmTooltip(901004, offer.link, offer.row, nil, offer), "Foreign bank used the owner's warm advice")
    assert(not shown(901004),"foreign bank acquired player art")
    assert(not highlights:GetTooltipOffer(current(901004),901004,"item:901004"), "foreign owner retained player's tooltip")
    pane.lastCharacter=own;pane.refreshState.ItemData=true;bank:UpdateView();H.settle()
    assert(shown(901004))
    local rows=manager.state.composed.details[1].results
    rows[1],rows[2]=rows[2],rows[1];pane.refreshState.Cosmetic=true;bank:UpdateView()
    assert(not shown(901006),"cached button recycled to loser retained art")
    H.settle()
    H.equipped[1]=901008;ui:Invalidate("ownership","remote-equip-flip");H.settle()
    assert(not shown(901004) and outcome(901004)=="negative")
    H.equipped[1]=901001;ui:Invalidate("ownership","remote-equip-return");H.settle()
    assert(shown(901004))
    bank:Hide();H.settle();bank:Show();bank:UpdateView()
    assert(shown(901004),"cached bank upgrade missed reopen draw")
    badge = current(901004).cornerPlugins.big_bis_list
    H.expectBadgeArt(badge, badge.icon, 135893)
    physical={cached(901006),cached(901003)}
    ui.personalBankOpen=true;assert(ui:ScanBankItems());ui.personalBankOpen=false
    ownData.bankTabs[1].slots=physical
    H.fireEvent("BANKFRAME_CLOSED")
    pane.refreshState.ItemData=true;bank:UpdateView()
    ui:Invalidate("ownership","real-bank-reconciled");H.settle()
    assert(not current(901004) and shown(901003),"real bank revisit failed to reconcile")
    local seconds = tonumber(os.getenv("BBL_IDLE_SECONDS")) or 0
    if seconds > 0 then
        local probes, frames = observer.probes, observer.frames
        local requested, sliceCount = draws, ui:GetPerformanceStats().workSlices
        for _, fps in ipairs({20, 60, 144}) do
            for _ = 1, fps * seconds do
                H.now = H.now + 1 / fps
                assert(not H.tick(), "Static bank resumed work")
            end
            assert(observer.probes == probes and observer.frames == frames)
            assert(draws == requested and ui:GetPerformanceStats().workSlices == sliceCount)
            print(("static-open-bank seconds=%d fps=%d frames=0 timers=0 resumes=0 redraws=0 probes=0"):format(seconds, fps))
        end
    end
end
