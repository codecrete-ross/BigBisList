-- Constructed level-60 Paladin, reviewed Forever item identities and stats.
-- The simulated bindings exercise the two hosts separately. No player data.
local root, host, build, initial = unpack(arg)
local H = dofile("tests/lua_ui_harness.lua")
local items = {
    [13348]={"Demonshear",3,63,58,"Weapon","Sword","INVTYPE_2HWEAPON",2,8,{DAMAGE_PER_SECOND=204.5/3.8}},
    [22383]={"Sageblade",4,64,59,"Weapon","Sword","INVTYPE_WEAPONMAINHAND",2,7,
        {DAMAGE_PER_SECOND=56/1.8,STAMINA=14,INTELLECT=6,SPELL_POWER=94,HIT_RATING=10}},
    [278658]={"Crystalline Rampart",4,70,60,"Armor","Shields","INVTYPE_SHIELD",4,6,
        {ARMOR=2645,BLOCK_VALUE=48,STAMINA=11,INTELLECT=11,SPELL_POWER=19,HIT_RATING=10}},
    [14624]={"Deathbone Chestplate",3,61,56,"Armor","Plate","INVTYPE_CHEST",4,4,
        {ARMOR=637,STAMINA=16,INTELLECT=11,DEFENSE_SKILL_RATING=17}},
}
local bag, group, active = {22383,278658,14624}, 1, initial or "Retribution"
H.equipped[16]=13348
local function identify(value) return tonumber(value) or tonumber(tostring(value):match("item:(%d+)")) end
local function link(id) if id then return "item:"..id..":0:0:0:0:0:0:0:60" end end
GetBuildInfo=function() return "1.60.1",build,nil,16001 end
UnitClass=function() return "Paladin","PALADIN" end
UnitClassBase=function() return "PALADIN" end
UnitRace=function() return "Human","Human",1 end
UnitLevel=function() return 60 end
UnitFactionGroup=function() return "Alliance" end
UnitGUID=function(unit) if unit=="player" then return "Player-Constructed-1" end end
GetInventoryItemLink=function(_,slot) return link(H.equipped[slot]) end
GetNumSpecGroups=function() return 2 end
C_SpecializationInfo={GetActiveSpecGroup=function() return group end}
local baseInfo,baseInstant=GetItemInfo,GetItemInfoInstant
GetItemInfo=function(value)
    local id=identify(value)
    local t=items[id]
    if not t then return baseInfo(value) end
    return t[1],link(id),t[2],t[3],t[4],t[5],t[6],1,t[7],100000+id,0,t[8],t[9]
end
GetItemInfoInstant=function(value)
    local id=identify(value)
    local t=items[id]
    if not t then return baseInstant(value) end
    return id,t[5],t[6],t[7],100000+id,t[8],t[9]
end
C_Item={GetItemInfo=GetItemInfo,GetItemInfoInstant=GetItemInfoInstant,
    GetItemUniquenessByID=function() return false end,
    GetItemStats=function(value)
        local t=items[identify(value)]
        if t then
            local stats={}
            for key,n in pairs(t[10]) do stats["ITEM_MOD_"..key.."_SHORT"]=n end
            return stats
        end
    end}
C_Container={
    GetContainerNumSlots=function(b) return b==0 and #bag or 0 end,
    GetContainerItemID=function(b,i) if b==0 then return bag[i] end end,
    GetContainerItemLink=function(b,i) if b==0 then return link(bag[i]) end end,
    GetContainerItemInfo=function(b,i)
        if b==0 and bag[i] then return {itemID=bag[i],hyperlink=link(bag[i]),stackCount=1} end
    end,
}
local post,plugin,redraw
Enum={TooltipDataType={Item=0},BankType={Character=0,Account=2}}
TooltipDataProcessor={AddTooltipPostCall=function(kind,cb) assert(kind==0); post=cb end}
local panel,buttons=CreateFrame("Frame",nil,UIParent),{}
panel:Hide()
if host=="native" then
    ContainerFrameUtil_EnumerateContainerFrames=function() return ipairs({panel}) end
    panel.EnumerateValidItems=function() return ipairs(buttons) end
    panel.UpdateItems=function() end
else
    assert(host=="baganator")
    Baganator={Constants={RefreshReason={ItemWidgets="widgets"}},API={
        RegisterCornerWidget=function(_,_,update,init) plugin={update=update,init=init} end,
        IsCornerWidgetActive=function() return true end,
        RequestItemButtonsRefresh=function() redraw=true end,
    }}
end
local ui=H.loadForeverPackage(root)
local addon=BigBiSList
H.usePaladinReferenceTalents(active)
H.fireEvent("ADDON_LOADED","BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin","Protection","raid-1","By Slot")
addon:GetCharacterDB().tooltipTalentSpecs[2]=active=="Retribution" and "Protection" or "Retribution"
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD",false,true)
local player=addon:RefreshTooltipPlayerContext() or addon:GetTooltipPlayerContext()
print("context",host,player.spec,player.specs[2].name,ui:GetSelection().spec)
assert(player.spec==active and player.specs[2].role=="dual")
for slot,id in ipairs(bag) do
    local button=CreateFrame("Button",nil,panel)
    button.GetBagID=function() return 0 end
    button.GetID=function() return slot end
    if host=="baganator" then
        button.SetID=function(self,index) self.index=index end
        button.BGR={itemID=id,itemLink=link(id),itemLocation={bagID=0,slotIndex=slot}}
        button.widget=plugin.init(button)
    end
    buttons[slot]=button
end
panel:Show()
redraw=plugin~=nil
local function pump()
    for _=1,8 do
        if redraw then
            redraw=false
            for _,button in ipairs(buttons) do
                button.widget:Hide()
                if plugin.update(button.widget,button.BGR) then button.widget:Show() end
            end
        end
        H.settle()
        if not redraw then break end
    end
    assert(not redraw and #H.errors==0 and not ui.failedRefresh, table.concat(H.errors,"\n"))
end
local function glyph(slot)
    local b=buttons[slot]
    local frame=b.widget or b:GetChildren()
    return frame and frame:IsVisible() and frame.visualKey or "none"
end
local tip=GameTooltip
tip.GetPrimaryTooltipInfo=function(self) return self.nativeInfo end
tip.GetPrimaryTooltipData=function(self) return self.nativeData end
local function show(slot,refresh)
    local id=bag[slot]
    if not refresh then tip:Hide() end
    tip:SetOwner(buttons[slot],"ANCHOR_RIGHT")
    if refresh then tip:GetScript("OnTooltipCleared")(tip) end
    tip.nativeData={id=id,hyperlink=link(id)}
    tip.nativeInfo={getterName="GetBagItem",getterArgs={0,slot}}
    tip.lines={items[id][1]}
    tip:Show()
    post(tip,tip.nativeData)
end
tip.RefreshData=function(self) show(self.nativeInfo.getterArgs[2],true) end
local fault = arg[5]
local function checkIcon(slot)
    local button = buttons[slot]
    local badge = button.widget or button:GetChildren()
    if active=="Retribution" and slot<3 then
        assert(not badge or not badge:IsVisible(), "Protection badge without a reference")
    else
        assert(badge and badge:IsVisible(), "Missing personal bag mark")
        if fault=="paint" and slot==1 then badge.icon:Hide() end
        H.expectBadgeArt(badge, badge.icon, active=="Retribution" and 135873 or 135893)
    end
end
local pair = "Sageblade (bags) + Crystalline Rampart (bags)"
local function verify(text, slot, final)
    local function has(value) return text:find(value,1,true) end
    if slot == 3 then
        if final then
            assert(has("Scholomance · Multiple bosses"), "Lost the verified group drop")
            assert(has("637 Armor · 16 Stamina · 11 Intellect · 17 Defense"), "Lost known chest stats")
            assert(not has("Provisional"), "Confirmed drop shown as provisional")
        end
        return
    end
    if active=="Retribution" then
        assert(not has("over Demonshear") and not has("Replaces Demonshear"), "Cross-spec verdict")
        if final then
            assert(has("No verified Protection gear set"), "Missing reference not explained")
            assert(has("Survivability · "..pair) and has("Threat · "..pair), "Wrong preview partner or location")
        end
    elseif final or has("over Demonshear") or has("Replaces Demonshear") then
        assert(has("Together · "..pair), "Wrong equipped action partner or location")
        assert(has("Replaces Demonshear") and has("Survivability") and has("Threat"), "Incomplete joint swap")
    end
end
H.fireEvent("BAG_OPEN",0)
pump()
for slot,id in ipairs(bag) do print("before-guide",id,glyph(slot)); checkIcon(slot) end
SlashCmdList.BIGBISLIST("")
pump()
if ui:GetSelection().spec~="Protection" then
    local selected,original=nil,UIDropDownMenu_AddButton
    UIDropDownMenu_AddButton=function(info)
        if info.value=="Paladin/Protection" and not info.disabled then selected=info.func end
    end
    ui.specDropdown.clickCover:Click()
    UIDropDownMenu_AddButton=original
    assert(selected,"missing Protection option")()
    pump()
end
if ui:GetSelection().phase~="raid-1" then ui.phaseButtons["raid-1"]:Click(); pump() end
assert(ui:GetSelection().spec=="Protection" and ui:GetSelection().phase=="raid-1")
for slot,id in ipairs(bag) do
    show(slot)
    print("first",id,glyph(slot),H.tooltipText(tip))
    local tick = H.tick
    local useful
    local function observe()
        local text = H.tooltipText(tip)
        if not useful and (text:find("Survivability",1,true) or text:find("637 Armor",1,true)) then
            useful = text
            print("useful",id,glyph(slot),text)
        end
        verify(text, slot, false)
    end
    observe()
    H.tick = function(...)
        local work = tick(...)
        observe()
        return work
    end
    pump()
    H.tick = tick
    assert(useful, "No useful hover")
    local text = H.tooltipText(tip)
    print("settled",id,glyph(slot),text)
    checkIcon(slot)
    if fault=="partner" and slot==1 then text=text:gsub("Crystalline Rampart","Wrong shield") end
    if fault=="source" and slot==3 then text=text:gsub("Multiple bosses","Unknown") end
    verify(text,slot,true)
    tip:Hide()
end
