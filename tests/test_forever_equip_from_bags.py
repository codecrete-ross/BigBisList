import unittest

from tests.test_addon_runtime_lua import find_lua51
from tests import test_forever_tooltips


class EquipFromBagsTests(unittest.TestCase):
    lua_run = test_forever_tooltips.ForeverTooltipTests.lua_run

    @classmethod
    def setUpClass(cls):
        cls.lua = find_lua51()
        if not cls.lua:
            raise RuntimeError("Equip from Bags checks require Lua 5.1")

    def test_recorded_retribution_legs(self):
        self.lua_run(r'''
local recorded = dofile("tests/fixtures/forever_ret59_gear.lua")
level, detected = 59, "Retribution"
GetBuildInfo = function() return "1.60.1", "71139", nil, 16001 end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitClass = function() return "Paladin", "PALADIN" end
H.usePaladinReferenceTalents(detected)
addon:SetContentMode("leveling")
addon:SetSelection("Paladin", detected, "LEVELING", "Gear Guide")
addon:SetSelectedLevelingLevel(level, false)
addon:RefreshTooltipPlayerContext()
local probe = {id=10740, link="item:10740"}
assert(not recorded.bags[4][10] and recorded.bags[4][11])
recorded.bags[4][10] = probe -- The recorded bags do not contain Centurion Legplates.
GetInventoryItemID = function(_, slot) return recorded.equipment[slot] and recorded.equipment[slot].id end
GetInventoryItemLink = function(_, slot) return recorded.equipment[slot] and recorded.equipment[slot].link end
NUM_TOTAL_EQUIPPED_BAG_SLOTS = 6
C_Container = {
    GetContainerNumSlots=function(bag)
        local max = 0
        for index in pairs(recorded.bags[bag] or {}) do max = math.max(max, index) end
        return max
    end,
    GetContainerItemID=function(bag, slot) local copy=(recorded.bags[bag] or {})[slot]; return copy and copy.id end,
    GetContainerItemLink=function(bag, slot) local copy=(recorded.bags[bag] or {})[slot]; return copy and copy.link end,
}
local native = rating.ReadNative
function rating:ReadNative(id, key, link, base)
    local fact = recorded.native[key]
    if fact and fact.id and fact.slot then return fact end
    return native(self, id, key, link, base)
end
local owned = ui:BuildOwnedItems()
local context = assert(rating:GetContext("Paladin", detected, "LEVELING", level, owned))
assert(context.equipmentFacts.Legs.entry.item_id == 21316)
local copy = assert(context.storageCopies["4:10"])
local result = assert(rating:CompareTooltipItem(context, copy, true, nil, true,
    {physical="Legs", breakdown=true, live=true}))
local damage = assert(result.purposes[1])
assert(damage.id=="damage" and damage.baseline[1].facts.id == 21316)
assert(math.abs(damage.result.delta - (-6.9239)) < .00001, tostring(damage.result.delta))
local held = assert(rating:GetHeldComparison(context, copy))
assert(not held.equipNow and not held.equipSwap)
local row = {name=copy.facts.name, item_id=probe.id, slot="Legs", stat_rank={item=copy.facts}}
local actions = ui:GetWithinReach({row}, {selection=ui:GetSelection(), level=level, owned=owned})
assert(actions and #actions[1]==0, "Centurion Legplates appeared as an equip action")
''', full_catalog=True)

    def test_endgame_damage_caption_uses_the_scored_playstyle(self):
        self.lua_run(r'''
level, detected = 60, "Retribution"
H.equipped[11], H.equipped[12] = 900001, 900002
GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end
GetContainerItemID = function() return 900003 end
GetContainerItemLink = function() return "item:900003" end
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", detected, "PR", "Upgrades")
addon:RefreshTooltipPlayerContext()
local owned = ui:BuildOwnedItems()
local context = assert(rating:GetContext("Paladin", detected, "PR", level, owned))
local copy = assert(context.storageCopies["0:1"])
local row = {item_id=900003, name=copy.facts.name, stat_rank={item=copy.facts}}
local actions = assert(ui:GetWithinReach({row}, {selection=ui:GetSelection(), level=level, owned=owned}))
local action = assert(actions[1][1])
assert(action.row.equipReason:match("^Damage "), action.row.equipReason)
''')

    def test_exact_pair_and_same_gain_replacements_reach_the_row_hover_and_inspector(self):
        self.lua_run(r'''
local content = {900007, 900008}
local guids = {"sword-a", "shield-a"}
gear(900014, "Other shield", "Off Hand", 5)
gear(900015, "Other worn greatsword", "Two Hand", 12, nil, nil, "Sword")
H.equipped[16] = 900009
GetContainerNumSlots = function(bag) return bag == 0 and #content or 0 end
GetContainerItemID = function(_, i) return content[i] end
GetContainerItemLink = function(_, i) return "item:" .. content[i] end
ItemLocation = {CreateFromBagAndSlot=function(_, bag, index) return {bag=bag,index=index} end}
C_Item = {GetItemGUID=function(location) return guids[location.index] end}
addon:SetContentMode("leveling")
addon:SetSelection("Paladin", detected, "LEVELING", "Gear Guide")
addon:SetSelectedLevelingLevel(level, false)
addon:RefreshTooltipPlayerContext()
ui:CreateMainFrame(true)
ui.frame:Show()
local function model()
    local owned = ui:BuildOwnedItems()
    ui.currentOwned = owned
    local context = rating:GetContext("Paladin", detected, "LEVELING", level, owned)
    local copy = assert(context.storageCopies["0:1"])
    local held = assert(rating:GetHeldComparison(context, copy))
    local placement = assert(held.placement)
    local row = {item_id=900007, name=copy.facts.name, slot="Main Hand", stat_identity=copy.facts.key,
        class="Paladin", spec=detected, phase="LEVELING", leveling=true, stat_rank=placement}
    local actions = assert(ui:GetWithinReach({row}, {selection=ui:GetSelection(), level=level, owned=owned}))
    local action = assert(actions[1][1])
    assert(action.swap == held.equipSwap and action.swap.delta == 1)
    local model = ui:NewListRenderModel()
    ui:AddWithinReach(model, nil, "guide", actions)
    for _, entry in ipairs(model.entries) do if entry.kind=="item-action" then return model, entry end end
    error("Missing equip action")
end
local first, action = model()
local exact = action.item
local function contains(s, needle) assert(s:find(needle, 1, true), needle .. " absent from " .. s) end
contains(exact.copyIdentity, "sword-a"); contains(exact.copyIdentity, "0:1")
contains(action.detail, "+1.0 points together")
contains(action.detail, "Main Hand"); contains(action.detail, "Worn off hand")
local why = table.concat(exact.equipExplanation, "\n")
contains(why, "Great sword"); contains(why, "Stamina"); contains(why, "Worn off hand")
local widgets = addon.Widgets
local gearView = widgets:EquippedAdvice({gearAction = exact.bagEquipSwap}, {}, detected, addon:GetTooltipPlayerContext())
local _, _, gearPurpose = widgets:PurposeRows(gearView.swap, gearView)
local gearDetails = table.concat(widgets:PurposeExplanationLines(gearPurpose), "\n")
contains(gearDetails, "vs Equipped\nGreat sword\n+1 points")
contains(gearDetails, "With Worn off hand")
ui:RenderListModel(first)
local button
for _, candidate in ipairs(ui.activeRenderFrames) do
    if candidate.__bigBisBoundRenderEntry == action then button = candidate end
end
assert(button, "Equip action was not bound to a visible row")
contains(button.detail:GetText(), action.detail)
button:GetScript("OnEnter")(button)
contains(H.tooltipText(GameTooltip), why)
button.iconButton:GetScript("OnEnter")(button.iconButton)
assert(button.iconButton.detailData == exact and button.iconButton.itemLink == exact.item_link)
contains(H.tooltipText(GameTooltip), action.detail)
contains(H.tooltipText(GameTooltip), why)
button:GetScript("OnMouseUp")(button, "LeftButton")
assert(ui.selectedItemData == exact and ui.selectedItemData.item_link == "item:900007",
    "Click lost the exact action: " .. tostring(button:IsVisible()) .. "/" .. tostring(ui:IsCurrentRenderFrame(button)))
local function inspector()
    for _, block in ipairs(ui.detailsWidgetPools.text or {}) do
        if block:IsShown() and block.title:GetText()=="Why this item" then return block.body:GetText() end
    end
    error("Missing Why in inspector")
end
contains(inspector(), why)
content[2], H.equipped[16] = 900014, 900015
local nextModel, updated = model()
ui:RebindSelectedRowFromModel(nextModel)
assert(ui.selectedItemData == updated.item)
ui:RefreshDetails(updated.item.item_id, updated.item, "leveling")
contains(updated.detail, "Other shield")
contains(inspector(), "Other worn greatsword")
assert(not inspector():find("Worn off hand", 1, true))
guids[1] = "sword-b"
local replaced, copy = model()
contains(copy.item.copyIdentity, "sword-b")
ui:RebindSelectedRowFromModel(replaced)
assert(not ui.selectedItemData, "Old physical copy remained selected")
''')

    def test_packed_reach_refreshes_equal_deltas_and_reuses_a_valid_hit(self):
        self.lua_run(r'''
addon:RefreshTooltipPlayerContext()
local context = {class="Paladin",spec=detected,level=level,key="fixture"}
local filters = {purpose="survival"}
local query = {matches=function() return true end}
local owned = {gearCopies={{state="bag", item_id=900007, item_link="item:900007", guid="first"}}}
ui.currentOwned = owned
ui.questLogSignature = "fixture"
rating.GetPackedGuide = function() return {["Main Hand"]={indices={lookup={["900007"]=1}}}} end
addon.GetPackedGuideRow = function() return {stat_identity="900007"} end
local calls, partner = 0, "First shield"
function ui:GetWithinReach(candidates, target, purpose)
    calls = calls + 1
    assert(candidates[1].stat_identity=="900007")
    return {{{row=candidates[1], swap={delta=1}, copy=self.currentOwned.gearCopies[1].guid,
        purpose=purpose, partner=partner}}}
end
local function request()
    ui:RequestPackedReach(context, filters, query)
    H.settle()
    local result = ui:RequestPackedReach(context, filters, query)
    assert(result and result[1][1].swap.delta == 1)
    return result[1][1]
end
local first = request()
assert(first.copy=="first" and first.purpose=="survival" and request()==first and calls==1)
ui.currentOwned = {gearCopies={{state="bag",item_id=900007,item_link="item:900007",guid="second"}}}
assert(request().copy=="second" and calls==2)
partner = "Second shield"
addon.ForeverScoring:Invalidate()
assert(request().partner==partner and calls==3)
filters.purpose="threat"
assert(request().purpose=="threat" and calls==4)
''')
