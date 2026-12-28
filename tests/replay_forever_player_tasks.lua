-- Constructed level 60 character. Exercise player controls on the supplied
-- Camelot package without using list model counts as proof of a visible row.
local root, spec, build = unpack(arg)
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
H.equipped[9], H.equipped[16] = 18754, 13348
GetItemInfoInstant = function(value)
    local id = tonumber(value) or tonumber(tostring(value):match("item:(%d+)"))
    if id == 13452 then return id,'Consumable','Elixir','',1,0,2 end
    if id == 18754 then return id,"Armor","Plate","INVTYPE_WRIST",1,4,4 end
    if id == 13348 then return id,"Weapon","Sword","INVTYPE_2HWEAPON",1,2,8 end
end
GetInventoryItemLink = function(_,slot)
    if H.equipped[slot] then return "item:"..H.equipped[slot]..":0:0:0:0:0:0:0:60" end
end
C_Container = {
    GetContainerNumSlots=function(b) return b==0 and 1 or 0 end,
    GetContainerItemID=function(b,i) if b==0 and i==1 then return 13452 end end,
    GetContainerItemLink=function(b,i) if b==0 and i==1 then return "item:13452" end end,
    GetContainerItemInfo=function(b,i)
        if b==0 and i==1 then return {itemID=13452,hyperlink="item:13452",stackCount=3} end
    end,
}
local ui = H.loadForeverPackage(root)
local addon = BigBiSList
H.usePaladinReferenceTalents(spec)
H.fireEvent("ADDON_LOADED","BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin",spec,"raid-1","By Slot")
local win = addon:GetAccountDB().profile.window
win.width,win.height,win.inspectorVisible = 1160,740,false
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD",false,true)
SlashCmdList.BIGBISLIST("")
local function settle()
    H.settle()
    assert(#H.errors == 0 and not ui.failedRefresh and not ui.gearWorkError,table.concat(H.errors,"\n"))
end
local function press(button)
    assert(button and button:IsVisible() and button:IsEnabled(),"required action missing")
    button:Click()
    settle()
end
local function displayed()
    for _, frame in ipairs(ui.activeRenderFrames) do
        if frame:IsVisible() and frame.boundData and frame.boundEntityId and frame:GetTop()<=ui.contentScroll:GetTop()+.5
            and frame:GetBottom()>=ui.contentScroll:GetBottom()-.5 then return frame end
    end
    error("no item in viewport")
end
local function visibleText(button, expected)
    assert(button:IsVisible() and button.label:IsVisible() and button.label:GetText():find(expected,1,true),expected)
    assert(button.label:GetStringWidth()<=button:GetWidth()-10,"clipped "..expected)
end
settle()
assert(ui:GetSelection().spec==spec)
-- Every directed transition in the shared window, including a transition
-- from the same saved endgame phase and back out of Leveling.
local function sharedWindow()
    local tabs = ui.tabButtons
    visibleText(tabs.Enhance,"Enchants")
    visibleText(tabs.Consumables,"Consumables")
    visibleText(tabs.Wishlist,"Wishlist")
    assert(tabs.Enhance:GetRight() < tabs.Consumables:GetLeft())
    assert(tabs.Consumables:GetRight() < tabs.Wishlist:GetLeft())
    local gear=tabs[ui:IsLevelingMode() and "Gear Guide" or "By Slot"]
    visibleText(gear,"BiS List")
    assert(gear:GetRight()<tabs.Enhance:GetLeft())
    return gear
end
local function inspectPhase(phase,task)
    assert(ui:GetEffectivePhaseKey()==phase)
    local gear=sharedWindow()
    local filters=ui:GetFilters(ui:IsLevelingMode() and "Gear Guide" or "By Slot")
    assert(filters.slots.Head and filters.slots.Wrist,"Lost Head + Wrist")
    if task=="gear" then
        assert(gear.selected and ui.slotPickerButton:IsVisible())
        assert(ui.searchFrame:GetRight()<ui.slotPickerButton:GetLeft())
        assert(ui.compactGear:IsVisible() and ui.compactGear.buttons.Wrist:IsVisible())
        if phase=="LEVELING" then
            assert(ui.compactGear.buttons.Wrist.gradeText=="Wrist")
        else
            assert(ui.checkUpgradesButton:IsVisible() and ui.adviceHint:IsVisible())
        end
        local row=displayed().boundData
        assert(row.slot=="Head" or row.slot=="Wrist", "Wrong visible slot "..tostring(row.slot))
    elseif task=="wishlist" then
        assert(ui.tabButtons.Wishlist.selected)
    else
        assert(ui:GetSelection().tab=="Enhance" and ui:GetViewState().type==task, "Changed preparation task")
        assert(ui.tabButtons[task=="enchant" and "Enhance" or "Consumables"].selected)
        local row=displayed().boundData
        assert(row.enhancementPlan and row.benefit and row.name and row.statusText)
        if task=="enchant" then assert(row.position,"Not an equipped position")
        else assert(row.item_id and not row.position,"Expected supplies") end
        if phase=="LEVELING" then
            assert(row.inventoryOnly and not row.personal and not row.delta and not row.preferred)
            assert(not row.option.guide and not row.option.rank, "Endgame suggestion in Leveling")
        end
    end
end
press(ui.slotPickerButton)
local slots=ui.slotPickerOverlay.popup.slots
press(slots.Head)
press(slots.Wrist)
assert(slots.Head.check:IsVisible() and slots.Wrist.check:IsVisible() and not slots.Chest.check:IsVisible())
press(ui.slotPickerButton)
for _,task in ipairs({"gear","enchant","consumable","wishlist"}) do
    if task~="gear" then press(ui.tabButtons[({enchant="Enhance",consumable="Consumables",wishlist="Wishlist"})[task]]) end
    for _,phase in ipairs({"PR","LEVELING","raid-1","LEVELING","PR","raid-1"}) do
        press(ui.phaseButtons[phase])
        inspectPhase(phase,task)
        print("transition",task,phase)
    end
end
press(sharedWindow())
press(ui.slotPickerButton)
press(ui.slotPickerOverlay.popup.allButton)
press(ui.slotPickerButton)
assert(not next(ui:GetFilters().slots))
for _,phase in ipairs({"raid-1","PR"}) do
    if ui:GetSelection().phase~=phase then press(ui.phaseButtons[phase]) end
    local slots,enhance=ui.slotPickerButton,ui.tabButtons.Enhance
    print("start",spec,phase,displayed().boundData.name,"slot picker",slots:IsVisible(),"enhancements",enhance:IsVisible())
    visibleText(slots,"Slots")
    visibleText(enhance,"Enchants")
    local initialSlot=displayed().boundData.slot
    local grouping=ui:GetViewState().groupBy
    press(slots)
    local picker=ui.slotPickerOverlay.popup
    press(picker.slots.Head)
    assert(picker:IsVisible() and picker.slots.Head.selected and displayed().boundData.slot=="Head")
    press(picker.slots.Chest)
    assert(picker:IsVisible() and picker.slots.Head.selected and picker.slots.Chest.selected)
    local found={}
    for _,entry in ipairs((ui.renderModel.sourceModel or ui.renderModel).entries) do
        if entry.data and entry.data.item_id then
            local slot=entry.data.slot
            assert(slot=="Head" or slot=="Chest","unselected slot "..tostring(slot))
            found[slot]=true
        end
    end
    assert(found.Head and found.Chest and ui:GetViewState().groupBy==grouping)
    press(picker.slots.Head)
    assert(picker:IsVisible() and displayed().boundData.slot=="Chest" and not picker.slots.Head.selected)
    press(picker.allButton)
    assert(not next(ui:GetFilters().slots) and picker.allButton.selected)
    press(slots)
    assert(not picker:IsVisible())
    press(enhance)
    assert(ui:GetSelection().phase==phase and ui:GetSelection().tab=="Enhance")
    local function checkType(destination,kind)
        press(ui.tabButtons[destination])
        assert(#ui.enhancementSwitchButtons==1 and ui.enhancementSwitchButtons[1]:IsVisible())
        if ui.resultCountText:IsVisible() and ui:GetSelection().phase=="raid-1" then
            assert(ui.resultCountText:GetLeft()>=ui.lastDestination:GetRight(),"overlapping preparation status")
        end
        local frame=displayed()
        local row=frame.boundData
        assert(row.enhancementPlan and row.definition and row.benefit and row.name and row.name~="")
        assert(frame.cells.position:GetHeight()>=26 and frame.cells.position:GetHeight()<=frame:GetHeight())
        assert(frame.cells.readiness:IsVisible() and frame.cells.readiness:GetText()~="")
        assert(frame.cells.route:IsVisible() and frame.cells.route:GetText()~="")
        assert(ui:GetViewState().type==kind)
        print(phase,kind,row.name,frame.cells.readiness:GetText(),frame.cells.route:GetText())
        return row
    end
    local enchant=checkType("Enhance","enchant")
    assert(enchant.spell_id or enchant.definition.applied)
    press(ui.supplyButtons.missingEnchant)
    assert(displayed().boundData.flags.missingEnchant)
    press(ui.supplyButtons.missingEnchant)
    local supply=checkType("Consumables","consumable")
    assert(supply.item_id and not supply.position)
    press(ui.tabButtons["By Slot"])
    assert(ui:GetSelection().phase==phase and displayed().boundData.slot==initialSlot)
end
