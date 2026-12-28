local H=dofile("tests/lua_ui_harness.lua")
local build = arg[2] == "supply-routes" and arg[4] or arg[5] or "71427"
assert(build == "71427" or build == "71619", "Review the enhancement replay client pin")
GetBuildInfo=function() return "1.60.1",build,nil,16001 end
UnitClass=function() return "Paladin","PALADIN" end
UnitClassBase=function() return "PALADIN" end
UnitRace=function() return "Human","Human",1 end
UnitFactionGroup=function() return "Alliance" end
UnitLevel=function() return 60 end
UnitGUID=function() return "Player-1-Plan30" end
H.equipped[9]=18754
local enchant=0
GetInventoryItemLink=function(_,slot) if slot==9 then return "item:18754:"..enchant..":0:0:0:0:0:0:60" end end
GetItemInfoInstant=function(id)
    if tonumber(id)==13452 or tostring(id):match("item:13452:") or id=="item:13452" then
        return 13452,"Consumable","Elixir","",1,0,2
    end
    return id,"Armor","Plate","INVTYPE_WRIST",1,4,4
end
local stacks={[0]={2,3},[6]={4}}
C_Container={
 GetContainerNumSlots=function(b) return stacks[b] and #stacks[b] or 0 end,
 GetContainerItemInfo=function(b,s) if stacks[b] and stacks[b][s] then return {itemID=13452,hyperlink="item:13452",stackCount=stacks[b][s]} end end,
 GetContainerItemID=function(b,s) if stacks[b] and stacks[b][s] then return 13452 end end,
 GetContainerItemLink=function(b,s) if stacks[b] and stacks[b][s] then return "item:13452" end end,
}
C_UnitAuras={GetPlayerAuraBySpellID=function(id) if id==17538 and H.now<90 then return {spellId=id, expirationTime=90} end end}
local mode, path, fault = arg[2], arg[3], arg[4]
if mode == "reload" or mode == "relog" then BigBiSListCharDB={forever={guideComparisons=dofile(path)}} end
local ui=H.loadForeverPackage(arg[1] or ".")
local compact = setmetatable({slot_label="Head"}, {__index=function(_, key)
    error("Unexpected hydration of a saved Guide row while grouping by slot: " .. key)
end})
assert(ui:GetRowSlotDisplay(compact)=="Head")
local addon, catalog = BigBiSList, BigBiSListData.foreverEnhancements
local scorer, rating = addon.ForeverScoring, addon.ForeverGearRating
if build == "71619" then
    local review=assert(catalog.permanent_builds[build])
    assert(review.push == 115258 and review.labels["2543"] == "Haste +1%")
    assert(review.unpriced["2543"] and scorer:EvaluatePermanentEnchant({},nil,1,2543)==nil)
end
local scores, jobs, requests, paints, peak = 0, 0, 0, 0, 0
local score, tag, compare, render = scorer.ScoreLoadout, rating.TagWork, scorer.EvaluatePermanentEnchant, ui.RenderListModel
scorer.ScoreLoadout=function(...) scores=scores+1; return score(...) end
function rating:TagWork(job,owner,...)
    if owner=="enchant comparisons" then jobs=jobs+1 end
    return tag(self,job,owner,...)
end
function scorer:EvaluatePermanentEnchant(...)
    requests=requests+1
    return compare(self,...)
end
function ui:RenderListModel(model,...)
    if self:GetSelection().tab=="Enhance" then
        paints=paints+1
        if paints==1 then assert(model.rowCount==120 and requests==0,"published first draw") end
    end
    return render(self,model,...)
end
local tick=H.tick
H.tick=function()
    local start=os.clock()
    local result=tick()
    peak=math.max(peak,(os.clock()-start)*1000)
    return result
end
H.usePaladinReferenceTalents("Protection")
H.fireEvent("ADDON_LOADED","BigBiSList")
H.fireEvent("PLAYER_LOGIN")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin","Protection","PR","Enhance")
local function settle()
    H.settle()
    assert(not ui.failedRefresh and not ui.gearWorkError and #H.errors==0,table.concat(H.errors,"\n"))
end
local function find(id)
    for _,entry in ipairs(ui.renderModel.entries) do
        local d=entry.data
        if d and (d.item_id==id or d.spell_id==id) then return d end
    end
    error("missing recommendation "..id)
end
local function click(button)
    assert(button:IsVisible(),"hidden control")
    button:Click()
    settle()
end
ui:Open()
settle()
assert(ui:GetSelection().tab=="Enhance" and #ui.enhancementSwitchButtons==1)
assert(ui.tabButtons.Enhance:IsVisible() and ui.tabButtons.Consumables:IsVisible())
assert(ui.enhancementSwitchButtons[1].label:GetText()=="Show both")
assert(find(1248665).statusText=="Missing" and ui.enhancementCounts.missingEnchant==1)
assert(find(20011).personal and find(20011).delta==18 and find(1248665).delta==11.25)
local function serialize(file, value)
    if type(value)=="table" then
        file:write("{")
        for k,v in pairs(value) do
            file:write("["); serialize(file,k); file:write("]="); serialize(file,v); file:write(",")
        end
        file:write("}")
    elseif type(value)=="string" then file:write(string.format("%q",value))
    else file:write(tostring(value)) end
end
local root=addon:GetCharacterDB().guideComparisons
local writes=0
for _,values in pairs(root.enhancements) do for _ in pairs(values) do writes=writes+1 end end
assert(writes==4)
print(mode,"requests",requests,"jobs",jobs,"scores",scores,"records",writes,"paints",paints,"peak fixture frame ms",peak)
if mode=="seed" then
    assert(requests==4 and jobs==1)
    local file=assert(io.open(path,"w"))
    file:write("return "); serialize(file,root); file:close()
    return
elseif mode=="reload" or mode=="relog" then
    assert(requests==0 and jobs==0 and scores==0,"cached first draw rescored")
    return
end
if mode == "supply-routes" then
    assert(arg[4] == select(2, GetBuildInfo()), "Review the enhancement replay client pin")
    return dofile("tests/forever_supply_routes.lua")(H, ui, stacks, settle, path)
end
local before=scores
click(ui.supplyButtons.missingEnchant)
assert(ui.renderModel.rowCount==4 and ui:GetViewState().appliedState=="missingEnchant")
local opened
for _,frame in ipairs(H.frames) do
    if frame.boundMode=="enhance" and frame:IsVisible() and frame.boundData and frame.scripts.OnMouseUp then
        assert(frame.cells.readiness:GetText()=="Missing")
        frame.scripts.OnMouseUp(frame,"LeftButton")
        settle()
        assert(ui:IsInspectorVisible() and ui.selectedItemId==frame.boundData.spell_id)
        click(ui.detailsBackButton)
        opened=true
        break
    end
end
assert(opened and not ui:IsInspectorVisible())
click(ui.supplyButtons.missingEnchant)
click(ui.tabButtons.Consumables)
assert(ui.renderModel.rowCount==81 and find(13452).active and find(13452).bankCount==nil)
assert(find(9187).statusText=="Alternative available","false missing")
local stock = ui.supplyButtons.missingSupply
assert(stock.label:GetText():find("Check stock",1,true) and stock.status=="unknown")
click(stock)
assert(ui:GetViewState().type=="consumable" and ui:GetViewState().appliedState=="unknown")
local unknown
for _,frame in ipairs(ui.activeRenderFrames) do
    local row=frame.boundData
    if frame:IsVisible() and row and row.item_id then
        assert(row.flags.unknown and not row.flags.missingSupply)
        assert(frame.cells.readiness:GetText()=="Check bank")
        unknown=true
    end
end
assert(unknown,"Unconfirmed supply action showed no unresolved items")
click(stock)
Enum=Enum or {}; Enum.BankType={Character=1}
C_Bank={FetchPurchasedBankTabIDs=function() return {6} end}
H.fireEvent("BANKFRAME_OPENED");settle()
assert(find(13452).bankCount==4 and find(13452).bagCount==5)
-- Both locations still own a copy. The bank quantities changed.
stacks[0][1],stacks[6][1]=1,5
H.fireEvent("PLAYERBANKSLOTS_CHANGED",1)
H.fireEvent("BAG_UPDATE",6)
H.fireEvent("BAG_UPDATE",0);H.fireEvent("BAG_UPDATE_DELAYED");settle()
assert(find(13452).bankCount==5 and ui:OwnedLocationsMatch(ui.currentOwned,true),"partial stack transfer left a stale bank snapshot")
if fault=="stale" then find(13452).bagCount=5 end
assert(find(13452).bagCount==4,"stale inventory")
if fault=="missing" then find(9187).flags.missingSupply=true end
assert(not find(9187).flags.missingSupply,"false missing")
H.now=92;settle()
assert(find(13452).active==false and find(13452).statusText=="In bags","expiration")
stacks[0],stacks[6]={},{8}
H.fireEvent("BAG_UPDATE",0); H.fireEvent("BAG_UPDATE",6);H.fireEvent("BAG_UPDATE_DELAYED");settle()
assert(find(13452).bagCount==0 and find(13452).bankCount==8 and find(13452).statusText=="In bank","transfer")
stacks[6]={}
H.fireEvent("PLAYERBANKSLOTS_CHANGED");settle()
assert(find(13452).statusText=="Missing" and find(13452).nextStep=="Missing · Refill","verified absence")
assert(stock.status=="missingSupply" and ui.enhancementCounts.missingSupply>0)
local secret={}
issecretvalue=function(v) return v==secret end
C_UnitAuras.GetPlayerAuraBySpellID=function() return secret end
H.fireEvent("UNIT_AURA","player");settle()
assert(find(13452).statusText=="Unconfirmed" and find(13452).nextStep=="Check active effect","restricted aura")
C_UnitAuras.GetPlayerAuraBySpellID=function() end
H.fireEvent("UNIT_AURA","player");settle()
click(ui.enhancementSwitchButtons[1])
if fault=="repeat" then scores=scores+1 end
assert(scores==before and requests==4,"repeated scoring")
enchant=1886
H.fireEvent("PLAYER_EQUIPMENT_CHANGED",9);settle()
if fault=="identity" then find(20011).applied=1900 end
assert(find(20011).applied==1886 and find(20011).statusText=="Alternative" and find(20011).delta==0,"wrong enchant")
assert(find(1248665).delta==-6.75,"old enchant removed")
if fault=="stacking" then find(20750).definition.exclusive="permanent_enchant" end
assert(find(20750).definition.exclusive=="weapon:temporary" and find(20011).definition.kind=="permanent","incorrect stacking")
-- Hold the item and loadout constant and move the cap past the crossover.
local ctx=rating:ForPurpose(rating:GetContext("Paladin","Protection","PR",60,ui.currentOwned),"survival",true)
local active=assert(ctx.activeBuild)
local isolated=setmetatable({weights={defense=4,stamina=1},scenario={caps={defense=100}}},{__index=active})
local wrist=ui.currentOwned.equippedSlots.Wrist
local function difference(id) return assert(scorer:EvaluatePermanentEnchant(isolated,wrist,9,id)) end
assert(difference(8214)>difference(1886),"below cap")
isolated.scenario.caps.defense=0
assert(difference(8214)<difference(1886),"capped defense")
ui:SetBisPurpose("threat");settle()
assert(find(1220624).preferred and not find(1248665).preferred)
click(ui.tabButtons.Enhance)
assert(ui.renderModel.rowCount==39)
ui.searchBox:SetText("Superior Deflection")
ui.searchBox.scripts.OnTextChanged(ui.searchBox,true)
H.now=H.now+1;settle()
assert(ui.renderModel.rowCount==1 and find(1248665).preferred==false,"search")
ui.searchBox:SetText("");ui.searchBox.scripts.OnTextChanged(ui.searchBox,true);H.now=H.now+1;settle()
click(ui.enhancementSwitchButtons[1])
local specs,purposes=0,0
for key,p in pairs(catalog.profiles) do
    local class,spec=key:match("([^/]+)/(.+)")
    ui:SetClass(class);ui:SetSpec(spec);settle()
    specs=specs+1
    for _,purpose in ipairs(ui:GetPurposeMenuItems(ui:GetSelection())) do
        ui:SetBisPurpose(purpose.value);settle()
        assert(ui.renderModel.rowCount==#p.enchants+#p.consumables,key.." incomplete")
        purposes=purposes+1
    end
end
assert(specs==28)
ui:SetClass("Paladin");ui:SetSpec("Protection");settle()
local oil,imbue=2627,catalog.consumables["277500"].weapon_effects[1].applied
Enum.WeaponSlot={MainHand=0,OffHand=1}
Enum.ItemEnchantType={Permanent=1,Temporary=2,Imbue=3}
C_Item=C_Item or {}
C_Item.GetWeaponEnchantInfo=function(hand)
    local effects={}
    if hand==0 and oil then effects[#effects+1]={enchantType=2,hasEnchant=true,enchantID=oil,timeLeft=65000} end
    if hand==0 and imbue then effects[#effects+1]={enchantType=3,hasEnchant=true,enchantID=imbue,timeLeft=120000} end
    return effects
end
local read=GetInventoryItemLink
GetInventoryItemLink=function(unit,slot)
    if slot==16 then return "item:19104:1900:0:0:0:0:0:0:60" end
    if slot==17 then return "item:"..H.equipped[17]..":1886:0:0:0:0:0:0:60" end
    return read(unit,slot)
end
local instant=GetItemInfoInstant
GetItemInfoInstant=function(id)
    if id==19104 or id==15806 then return id,"Weapon","Sword","INVTYPE_WEAPON",1,2,7 end
    if id==12602 then return id,"Armor","Shield","INVTYPE_SHIELD",1,4,6 end
    return instant(id)
end
H.equipped[16],H.equipped[17]=19104,12602
H.fireEvent("PLAYER_EQUIPMENT_CHANGED",16);H.fireEvent("PLAYER_EQUIPMENT_CHANGED",17);settle()
assert(find(20017).eligible and find(20017).applied==1886,"shield")
assert(find(20034).applied==1900 and find(20750).active,"permanent and temporary")
oil=26;H.fireEvent("UNIT_AURA","player");settle()
assert(find(3829).active and not find(20750).active and find(20034).applied==1900,"oil replacement")
H.equipped[17]=15806
H.fireEvent("PLAYER_EQUIPMENT_CHANGED",17);settle()
assert(not find(20017).eligible,"shield on sword")
local dual=false
for _,entry in ipairs(ui.renderModel.entries) do
    local row=entry.data
    if row and row.spell_id==20034 and row.position==17 and row.eligible then dual=true end
end
assert(dual,"dual wield")
oil=nil
H.fireEvent("UNIT_AURA","player");settle()
assert(not find(3829).active,"oil expired")

ui:SetClass("Mage");ui:SetSpec("Fire");settle()
assert(find(277500).active and find(277500).definition.exclusive=="weapon:imbue","imbue active")
oil,imbue=imbue,nil
H.fireEvent("UNIT_AURA","player");settle()
assert(not find(277500).active,"wrong channel")
oil=nil
H.fireEvent("UNIT_AURA","player");settle()
local settled={scores,jobs,requests,paints}
for _=1,600 do H.now=H.now+1;H.tick() end
assert(scores==settled[1] and jobs==settled[2] and requests==settled[3] and paints==settled[4],"idle work")
print("specs",specs,"purposes",purposes,"idle seconds",600,"idle scores/jobs/requests/paints",0,"peak fixture frame ms",peak)
