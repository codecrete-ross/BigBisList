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
    if id == 18754 then return id,"Armor","Plate","INVTYPE_WRIST",1,4,4 end
    if id == 13348 then return id,"Weapon","Sword","INVTYPE_2HWEAPON",1,2,8 end
end
GetInventoryItemLink = function(_,slot)
    if H.equipped[slot] then return "item:"..H.equipped[slot]..":0:0:0:0:0:0:0:60" end
end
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
for _,phase in ipairs({"raid-1","PR"}) do
    if ui:GetSelection().phase~=phase then press(ui.phaseButtons[phase]) end
    local slots,enhance=ui.slotPickerButton,ui.tabButtons.Enhance
    print("start",spec,phase,displayed().boundData.name,"slot picker",slots:IsVisible(),"enhancements",enhance:IsVisible())
    visibleText(slots,"slots")
    visibleText(enhance,"Enhancements")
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
    local function checkType(index,kind)
        press(ui.enhancementSwitchButtons[index])
        local frame=displayed()
        local row=frame.boundData
        assert(row.enhancementPlan and row.definition and row.benefit and row.name and row.name~="")
        assert(frame.cells.readiness:IsVisible() and frame.cells.readiness:GetText()~="")
        assert(frame.cells.route:IsVisible() and frame.cells.route:GetText()~="")
        assert(ui:GetViewState().type==kind)
        print(phase,kind,row.name,frame.cells.readiness:GetText(),frame.cells.route:GetText())
        return row
    end
    local enchant=checkType(2,"enchant")
    assert(enchant.spell_id or enchant.definition.applied)
    press(ui.supplyButtons.missingEnchant)
    assert(displayed().boundData.flags.missingEnchant)
    press(ui.supplyButtons.missingEnchant)
    local supply=checkType(3,"consumable")
    assert(supply.item_id and not supply.position)
    press(ui.tabButtons["By Slot"])
    assert(ui:GetSelection().phase==phase and displayed().boundData.slot==initialSlot)
end
