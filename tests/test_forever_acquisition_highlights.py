"""Native acquisition highlights and frame recycling in the Lua UI harness."""
import subprocess
import unittest

from tests.test_addon_runtime_lua import find_lua51
from tools.project import ADDON_DIR


FIXTURE = r'''
local H = dofile("tests/lua_ui_harness.lua")
local ui = H.load("forever")
-- Check the evidence behind each badge in the expanded tooltip.
H.modifiers.alt = true
local addon, rating = BigBiSList, BigBiSList.ForeverGearRating
local highlights = addon.AcquisitionHighlights
local publishedRanks = BigBiSListData.stat_rank
local getPreset = addon.ForeverScoring.GetPreset
function addon.ForeverScoring:GetPreset(...)
    local scenario, profile = getPreset(self, ...)
    if scenario and BigBiSListData.stat_rank ~= publishedRanks then
        local isolated = {}
        for key, value in pairs(scenario) do
            if key ~= "purpose_models" and key ~= "weight_alternatives" then isolated[key] = value end
        end
        return isolated, profile
    end
    return scenario, profile
end
local level = 47
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human" end
UnitLevel = function() return level end
GetNumSpecGroups = function() return 2 end
C_SpecializationInfo = {GetActiveSpecGroup = function() return 1 end}
addon.DetectPlayerSpec = function()
    return "Protection", {{displayName = "Protection", icon = 10101}, {displayName = "Holy", icon = 20202}}
end
addon:GetCharacterDB().tooltipTalentSpecs[2] = "Holy"
addon.ComparisonItemInScope = function() return true end
Enum = {LootSlotType = {Item = 1, Money = 2, Currency = 3}}

local slots = {"Head", "Neck"}
local items = {}
local function item(id, slot, stamina, intellect)
    items[tostring(id)] = {id, "Fixture gear " .. id, slot, 1, {stamina = stamina, intellect = intellect}}
end
item(901001, "Head", 6, 0)
item(901002, "Head", 10, 0)
item(901003, "Head", 9, 0)
item(901004, "Head", 12, 0)
item(901005, "Head", 3, 20)
item(901006, "Head", 2, 0)
item(901007, "Neck", 8, 0)
local function profile(weights)
    return {leveling = {slots = slots, weights = {{1, 59, weights}}}, pre_raid = {slots = slots, weights = weights}}
end
BigBiSListData.stat_rank = {version = "forever-stat-ranks-1", equipment = {Paladin = {}},
    common_slots = slots, profiles = {["Paladin/Protection"] = profile({stamina = 1}), ["Paladin/Holy"] = profile({intellect = 1})},
    item_fields = {"id", "name", "slot", "level", "stats"}, items = items}
local function idOf(link)
    return tonumber(link) or tonumber(tostring(link):match("item:(%d+)"))
end
local function link(id)
    return id and ("item:" .. id)
end
local prices = {[901010] = 15, [901011] = 50}
local cold = {}
GetItemInfo = function(value)
    local id = idOf(value)
    if not id or cold[id] then return end
    local info = items[tostring(id)]
    local name = info and info[2] or "Item " .. id
    return name, link(id), 2, 1, 1, "Armor", "Misc", 1, "INVTYPE_HEAD", 0, prices[id] or 0
end
GetItemInfoInstant = function(value)
    local id = idOf(value)
    local info = items[tostring(id)]
    local slot = info and info[3]
    local equip = slot == "Neck" and "INVTYPE_NECK" or (info or id == 901020) and "INVTYPE_HEAD" or ""
    return id, "Armor", "Misc", equip, 0, 4, 0
end
C_Item = {GetItemInfo = GetItemInfo, GetItemInfoInstant = GetItemInfoInstant,
    IsItemDataCachedByID = function(id) return not cold[id] end,
    GetItemStats = function(value)
        local id = idOf(value)
        if id == 901020 and not cold[id] then return {ITEM_MOD_STAMINA_SHORT = 15} end
        if id == 901006 and tostring(value):find(":700", 1, true) then return {ITEM_MOD_STAMINA_SHORT = 14} end
    end}
local coldCallbacks = {}
Item = {CreateFromItemID = function(_, id)
    return {ContinueOnItemLoad = function(_, callback) coldCallbacks[id] = callback end}
end}
local colors = {[0] = {157, 157, 157}, {255, 255, 255}, {30, 255, 0}, {0, 112, 221}, {163, 53, 238}, {255, 128, 0}}
GetItemQualityColor = function(quality)
    local rgb = colors[quality or 1]
    return rgb[1]/255, rgb[2]/255, rgb[3]/255
end
H.equipped[1] = 901001
GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end
GetContainerItemID = function() return 901002 end
GetContainerItemLink = function() return link(901002) end
hooksecurefunc = function(object, key, callback)
    if type(object) == "string" then object, key, callback = _G, object, key end
    local method = assert(object[key])
    object[key] = function(...)
        local results = {method(...)}
        callback(...)
        return unpack(results)
    end
end
local function row(parent, index, name)
    local button = CreateFrame("Button", name, parent)
    button:SetSize(175, 40)
    button.GetID = function(self) return self.slotIndex end
    button.slotIndex = index
    return button
end
local function bagView(contents)
    GetContainerNumSlots = function(bag) return bag == 0 and #contents or 0 end
    GetContainerItemLink = function(bag, slot) return bag == 0 and contents[slot] or nil end
    GetContainerItemID = function(bag, slot) return idOf(GetContainerItemLink(bag, slot)) end
    local panel, rows = CreateFrame("Frame", nil, UIParent), {}
    for index in ipairs(contents) do
        rows[index] = row(panel, index)
        rows[index].GetBagID = function() return 0 end
    end
    panel.EnumerateValidItems = function() return ipairs(rows) end
    panel.UpdateItems = function() end
    ContainerFrameUtil_EnumerateContainerFrames = function() return ipairs({panel}) end
    return panel, rows
end
local function scrollBox(rows)
    return {rows = rows, ForEachFrame = function(self, fn)
        for _, frame in ipairs(self.rows) do fn(frame) end
    end}
end
ScrollUtil = {
    AddInitializedFrameCallback = function(box, fn, owner) box.initRow = function(frame) fn(owner, frame) end end,
    AddReleasedFrameCallback = function(box, fn, owner) box.releaseRow = function(frame) fn(owner, frame) end end,
}
local function event(name, ...)
    local frame = highlights.eventFrame
    frame:GetScript("OnEvent")(frame, name, ...)
    H.settle()
end
local function mark(row, item)
    local _, displayed = highlights:GetTooltipOffer(row, idOf(item), type(item) == "string" and item or link(item))
    return displayed
end
local function bestSwap(row, item)
    local advice = mark(row, item)
    return advice and advice.result.equipSwap
end
-- Pin a complete second outfit for positive tests. Each otherwise
-- irrelevant position has one neutral, distinguishable owned copy.
local function associate(spec)
    local present={}
    for _,slot in ipairs(slots) do present[slot]=true end
    local equipment=BigBiSListData.stat_rank.equipment.Paladin
    equipment.special_slots={"Libram"}
    for _,def in ipairs(addon:GetEquipmentSlotDefinitions()) do
        local i=def.inventorySlotId
        local slot=i==18 and "Libram" or def.slots[1]
        if not present[slot] then slots[#slots+1]=slot; present[slot]=true end
        if not H.equipped[i] then
            local id=902000+i
            item(id,slot,0,0)
            if slot=="Back" then items[tostring(id)][5].armor=25 end
            H.equipped[i]=id
        end
    end
    ItemLocation={CreateFromEquipmentSlot=function(_,slot) return {slot=slot} end}
    C_Item.GetItemGUID=function(loc) return loc.slot and "copy-"..H.equipped[loc.slot] end
    GetServerTime=function() return 1800000000 end
    addon:RefreshTooltipPlayerContext()
    local player=addon:GetTooltipPlayerContext()
    local record=assert(ui:CaptureGearReference(ui:BuildOwnedItems(),player,spec))
    player.character.gearReferences={[spec]={explicit=record}}
    addon:RefreshTooltipPlayerContext()
end
local function startTip(row, item)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(item)
    GameTooltip:Show()
    return H.tooltipText(GameTooltip)
end
local function showTip(row, item)
    startTip(row, item)
    H.settle()
    return H.tooltipText(GameTooltip)
end
'''


class AcquisitionHighlightTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.lua = find_lua51()
        if not cls.lua:
            raise RuntimeError("Acquisition highlight checks require Lua 5.1")

    def run_lua(self, script):
        if not self.lua:
            self.skipTest("Lua 5.1 is unavailable")
        result = subprocess.run(
            [self.lua, "-"], cwd=ADDON_DIR, encoding="utf-8", capture_output=True, timeout=90,
            input=FIXTURE + script + '\nassert(#H.errors == 0, table.concat(H.errors, "\\n"))\n',
        )
        self.assertEqual(result.returncode, 0, result.stderr or result.stdout)

    def test_unverified_client_keeps_the_estimate_without_a_personal_arrow(self):
        self.run_lua(r'''
GetBuildInfo = function() return "Forever", "99999" end
local panel, rows = bagView({link(901002), link(901006)})
highlights:Initialize(); H.settle()
local offer,advice=highlights:GetTooltipOffer(rows[1],901002,link(901002))
assert(not advice and not mark(rows[2], 901006))
for _,child in ipairs(rows[1].children) do assert(not child.background or not child:IsVisible()) end
local context=rating:GetContext("Paladin","Protection","LEVELING",level,ui:GetOwnedSnapshot())
local candidate=assert(rating:GetTooltipItem(901002,link(901002)))
local estimate=assert(rating:GetStorageComparison(context,candidate,"0:1"))
assert(estimate.buildUnavailable=="build" and estimate.conditional)
assert(not estimate.equipNow and not estimate.equipSwap)
assert(estimate.equippedComparison and estimate.equippedComparison.delta>0)
local text = showTip(rows[1], link(901002))
assert(text:find("Damage best owned\n    Fixture gear 901002 replaces Fixture gear 901001\n    +4 estimated points", 1, true)
    and text:find("Client model unverified", 1, true), text)
''')

    def test_situation_refreshes_a_cached_negative_and_fits_a_managed_corner(self):
        self.run_lua(r'''
local source = "fixture/1"
local gear = BigBiSListData.published_gear
gear.sources[source] = {publisher = "Fixture", url = "https://example.invalid/"}
gear.profiles.Paladin.Protection.PR.Head = {{
    item = 901006, identity = "901006", positions = {1}, source = source,
    situations = {"multiple-targets"},
    advice = {{situation = "multiple-targets", reason = "Fixture has value against several targets."}},
}, {
    item = 901002, identity = "901002", positions = {1}, source = source,
    situations = {"multiple-targets"},
    advice = {{situation = "multiple-targets", reason = "Fixture has value against several targets."}},
}}
addon:SetEncounterAssumption("targets", "single")
local panel, rows = bagView({link(901006), link(901002)})
local initialize, update
Baganator = {API = {
    RegisterCornerWidget = function(_, _, updateWidget, createWidget) update, initialize = updateWidget, createWidget end,
    IsCornerWidgetActive = function() return true end,
}}
local button = CreateFrame("Button", nil, UIParent)
button:SetSize(37, 37)
button.BGR = {itemID = 901006, itemLink = link(901006), itemLocation = {bagID = 0, slotIndex = 1}}
highlights:Initialize(); H.settle()
local widget = assert(initialize(button))
widget.GetEffectiveScale = function() return 1 end
assert(not update(widget, button.BGR))
assert(not mark(rows[1], 901006))

addon:SetEncounterAssumption("targets", "multiple")
H.settle()
assert(update(widget, button.BGR), "Encounter change did not produce a first-draw cue")
widget:Show()
local native = assert(mark(rows[1], 901006))
assert(native.situationOnly and not native.result.equipNow and not native.bestChoice)
assert(native.result.delta < 0, "Expected an everyday downgrade")
assert(widget.icon:GetTexture() == 135893 and widget.situationArt:GetTexture() == 132330)
H.expectBounded(widget.icon, widget, "Managed specialization")
H.expectBounded(widget.situationArt, widget, "Managed situation")
local _, primaryY = H.rect(widget.icon)
local _, situationY = H.rect(widget.situationArt)
assert(primaryY > situationY, "Situation glyph belongs beneath the specialization")
assert(showTip(rows[1], link(901006)):find("Multiple targets", 1, true))

widget.GetEffectiveScale = function() return 0.5 end
assert(update(widget, button.BGR))
assert(widget.icon:GetTexture() == 132330 and not widget.situationArt:IsShown())

local upgradeButton = CreateFrame("Button", nil, UIParent)
upgradeButton:SetSize(37, 37)
upgradeButton.BGR = {itemID = 901002, itemLink = link(901002), itemLocation = {bagID = 0, slotIndex = 2}}
local upgradeWidget = assert(initialize(upgradeButton))
upgradeWidget.GetEffectiveScale = function() return 1 end
assert(update(upgradeWidget, upgradeButton.BGR))
local ordinary = assert(mark(rows[2], 901002))
assert(ordinary.storageAction and ordinary.situation and not ordinary.situationOnly)
assert(upgradeWidget.icon:GetTexture() == 135893 and upgradeWidget.situationArt:GetTexture() == 132330)
upgradeWidget.GetEffectiveScale = widget.GetEffectiveScale
assert(update(upgradeWidget, upgradeButton.BGR))
assert(upgradeWidget.icon.iconKey == "upgradeArrow" and not upgradeWidget.situationArt:IsShown())
assert(#H.errors == 0, table.concat(H.errors, "\n"))
''')

    def test_baganator_redraw_distinguishes_verified_and_unverified_gains(self):
        for verified in (False, True):
            with self.subTest(verified=verified):
                self.run_lua("local verified=" + str(verified).lower() + r'''
if not verified then GetBuildInfo = function() return "Forever", "99999" end end
local button = row(UIParent, 1); button:SetSize(36,36)
local plugin, widget
local details = {itemLink=link(901002), itemLocation={bagID=0,slotIndex=1}}
button.BGR = details
local function redraw()
    widget:Hide()
    if plugin.update(widget, details) then widget:Show() end
end
Baganator={Constants={RefreshReason={ItemWidgets="widgets"}}, API={
    RegisterCornerWidget=function(_,_,update,init) plugin={update=update,init=init} end,
    IsCornerWidgetActive=function() return true end,
    RequestItemButtonsRefresh=function() if widget then C_Timer.After(0,redraw) end end,
}}
highlights:Initialize(); H.settle()
widget=plugin.init(button)
local container=CreateFrame("Frame",nil,button); container:SetAllPoints(button)
widget:SetParent(container); widget:SetPoint("TOPRIGHT",button,"TOPRIGHT",-2,-2)
redraw(); H.settle()
for i=1,10 do
    redraw(); H.settle()
    assert((not not widget:IsVisible())==verified)
    local advice=mark(button,901002)
    if verified then
        assert(advice and advice.personalGain and not advice.result.conditional)
        H.expectBadgeArt(widget, widget.icon, 135893, {0,112/255,221/255})
    else
        assert(not advice)
    end
end
assert(not highlights.queued)
H.expectBounded(widget,button,"qualified Baganator corner")
''')

    def test_upgrade_badge_frames_the_full_color_spec_art(self):
        self.run_lua(r'''
local panel, rows = bagView({link(901002)})
rows[1]:SetSize(36,36)
highlights:Initialize(); H.settle()
local badge
for _, child in ipairs(rows[1].children) do if child.background then badge=child end end
assert(badge)
H.expectBadgeArt(badge, badge.icon, 135893, {0, 112/255, 221/255})
local point, parent, relative, x, y = badge:GetPoint()
assert(point == "TOPRIGHT" and parent == rows[1] and relative == "TOPRIGHT" and x == -1 and y == -1)
H.expectBounded(badge, rows[1], "corner badge")
''')

    def test_future_reward_and_bag_badges_show_the_equip_level(self):
        self.run_lua(r'''
items["901004"][4] = 50
item(901008, "Neck", 40, 0)
items["901008"][4] = 50
local panel, rows = bagView({link(901004)})
local frame = CreateFrame("Frame", nil, UIParent)
local reward = row(frame, 1)
reward.type, reward.objectType, reward.questID = "reward", "item", 42
frame.RewardButtons = {reward}
QuestInfoFrame = {rewardsFrame = frame}
GetQuestItemLink = function() return link(901008) end
GetQuestItemInfo = function() return "Item", 0, 1, 2, true, 901008 end
QuestInfo_Display = function() end
highlights:Initialize(); H.settle()

local bagBadge, questBadge
for _, child in ipairs(rows[1].children) do if child.background then bagBadge = child end end
for _, child in ipairs(reward.children) do if child.corner then questBadge = child.corner end end
assert(bagBadge and questBadge and not questBadge.level:IsShown() and not questBadge.arrow:IsShown())
H.expectBadgeArt(bagBadge, bagBadge.icon, "clock", {.72, .77, .84})
H.expectBadgeArt(questBadge, questBadge.symbol, "clock", {.72, .77, .84})
local tip = showTip(rows[1], link(901004))
local protection = tip:match("\nProtection\n(.-)\nHoly\n")
assert(protection and protection:find("Damage best owned", 1, true) and not protection:find("points vs", 1, true), tip)
level = 50
addon:RefreshTooltipPlayerContext()
highlights:InvalidateStorage()
H.settle()
H.expectBadgeArt(bagBadge, bagBadge.icon, 135893)
assert(not questBadge.level:IsShown())
''')

    def test_storage_refresh_slices_cold_work_and_reuses_results_after_non_gear_changes(self):
        self.run_lua(r'''
local contents = {link(901002), link(901006), link(901005)}
local panel, rows = bagView(contents)
local comparisons, elapsed = 0, 0
debugprofilestop = function()
    elapsed = elapsed + 0.002
    return elapsed
end
local compare = rating.GetStorageComparison
function rating:GetStorageComparison(...)
    comparisons, elapsed = comparisons + 1, elapsed + 2.1
    return compare(self, ...)
end
addon:InitUIEvents()
panel:Hide()
highlights:Initialize(); H.settle()
assert(comparisons == 0 and not addon.dataIndex, "hidden bags do no cold indexing or scoring")

panel:Show()
assert(not startTip(rows[1], contents[1]):find("Big BiS List", 1, true), "a cold hover returns the native tooltip")
assert(H.tick() and (highlights.queued or rating.workScheduled), "cold bag comparisons yield before publishing")
assert(comparisons <= 2, "item lookup can finish on the first frame within the scoring budget")
local syncIndex = addon:GetDataIndex()
local scoringFrames = 0
while highlights.queued or rating.workScheduled do
    local before = comparisons
    H.now = H.now + 1/60
    assert(H.tick())
    if comparisons > before then
        scoringFrames = scoringFrames + 1
        assert(comparisons - before <= 2, "comparisons must yield within the frame budget")
    end
end
H.settle()
assert(scoringFrames > 1 and addon:GetDataIndex() == syncIndex and mark(rows[1], 901002))
assert(H.tooltipText(GameTooltip):find("Big BiS List", 1, true), "the same hovered item gets its addon lines")
GameTooltip:Hide()

local original, priorComparisons = mark(rows[1], 901002).result, comparisons
panel:Hide(); panel:Show(); H.settle()
assert(comparisons == priorComparisons and mark(rows[1], 901002).result == original)
contents[2] = link(901006)
contents[4] = link(901099)
local junk = row(panel, 4)
junk.GetBagID = function() return 0 end
rows[4] = junk
panel:UpdateItems()
local inventory = addon.uiEventFrame
inventory:GetScript("OnEvent")(inventory, "BAG_UPDATE_DELAYED")
event("BAG_UPDATE_DELAYED")
assert(ui:GetOwnedSnapshot()[901099] == "bag", "the full ownership snapshot records non-gear additions")
assert(comparisons == priorComparisons and mark(rows[1], 901002).result == original)
assert(not mark(rows[2], 901006) and not mark(junk, 901099), "negative results and non-gear stay unmarked")
''')

    def test_storage_refresh_discards_a_cold_hover_and_stale_gear_when_a_slot_changes(self):
        self.run_lua(r'''
local contents = {link(901002), link(901006)}
local panel, rows = bagView(contents)
local elapsed = 0
debugprofilestop = function()
    elapsed = elapsed + 0.75
    return elapsed
end
addon:InitUIEvents()
panel:Hide()
highlights:Initialize(); H.settle()
panel:Show()
assert(not startTip(rows[1], contents[1]):find("Big BiS List", 1, true))
local obsolete = assert(GameTooltip.__bigBisListState)
assert(H.tick() and obsolete.job and (highlights.queued or rating.workScheduled),
    "The original hover needs an unfinished request before its slot changes")

contents[1], contents[2] = link(901004), link(901002)
panel:UpdateItems()
local inventory = addon.uiEventFrame
inventory:GetScript("OnEvent")(inventory, "BAG_UPDATE_DELAYED")
event("BAG_UPDATE_DELAYED")
assert(not GameTooltip.__bigBisListState and not obsolete.job
    and not H.tooltipText(GameTooltip):find("Big BiS List", 1, true), "a tooltip for the old slot item stays unannotated")
assert(not mark(rows[1], 901002) and not mark(rows[2], 901002), "the older snapshot may not publish a winner")
assert(bestSwap(rows[1], 901004).delta == 6)
local tip = showTip(rows[1], contents[1])
local protection = tip:match("\nProtection\n(.-)\nHoly\n")
assert(protection and protection:find("Damage best owned\n    Fixture gear 901004 replaces Fixture gear 901002 (bags)\n    +2 points", 1, true), tip)
''')

    def test_uncertain_drop_does_not_suppress_verified_personal_gain(self):
        self.run_lua(r'''
level = 60
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Protection", "raid-1", "By Slot")
addon:RefreshTooltipPlayerContext()
local index = BigBiSListData.runtime_indexes
index.discovery["901002"] = {"Fixture gear 901002", "Head", "rare", true}
index.discovery["901006"] = {"Fixture gear 901006", "Head", "rare", true}
local panel = CreateFrame("Frame", nil, UIParent)
local button = row(panel, 1)
button.GetBagID = function() return 0 end
panel.EnumerateValidItems = function() return ipairs({button}) end
panel.UpdateItems = function() end
ContainerFrameUtil_EnumerateContainerFrames = function() return ipairs({panel}) end
highlights:Initialize(); H.settle()
local function check()
    assert(addon.ForeverItemDisplays:PendingDiscoverySlot(901002, link(901002)))
    local result=assert(mark(button,901002),"earned badge missing on unconfirmed route")
    assert(result.spec.name=="Protection" and result.result.status=="best_owned")
    local badge = assert(button:GetChildren())
    assert(badge:IsVisible() and badge.visualKey)
    H.expectBadgeArt(badge,badge.icon,135893)
end
check()
addon:SetSelection(nil,nil,"PR"); H.settle(); check()
addon:SetSelection(nil,nil,"raid-1"); H.settle(); check()
GetContainerItemID = function() return 901006 end
GetContainerItemLink = function() return link(901006) end
event("BAG_UPDATE_DELAYED"); panel:UpdateItems(); H.settle()
assert(not mark(button,901006) and not button:GetChildren():IsVisible(),
    "an uncertain source supplied a personal gain")
''')

    def test_bags_and_personal_bank_mark_owned_upgrades_and_refresh_reused_slots(self):
        self.run_lua(r'''
local contents = {[0] = {link(901002), link(901005)}, [20] = {link(901004)}}
Enum.BankType = {Character = 1, Account = 2}
C_Bank = {FetchPurchasedBankTabIDs = function(kind) assert(kind == 1); return {20} end}
C_Container = {
    GetContainerNumSlots = function(bag) return contents[bag] and #contents[bag] or 0 end,
    GetContainerItemID = function(bag, slot) return contents[bag] and idOf(contents[bag][slot]) end,
    GetContainerItemLink = function(bag, slot) return contents[bag] and contents[bag][slot] end,
}
local bags, combined = CreateFrame("Frame", nil, UIParent), CreateFrame("Frame", nil, UIParent)
local first, second = row(bags, 1), row(combined, 2)
first.GetBagID, second.GetBagID = function() return 0 end, function() return 0 end
bags.EnumerateValidItems = function() return ipairs({first}) end
combined.EnumerateValidItems = function() return ipairs({second}) end
bags.UpdateItems, combined.UpdateItems = function() end, function() end
ContainerFrameUtil_EnumerateContainerFrames = function() return ipairs({bags, combined}) end
BankFrame = CreateFrame("Frame", nil, UIParent)
local panel = CreateFrame("Frame", nil, BankFrame)
BankFrame.BankPanel = panel
local bankItem = row(panel, 1)
bankItem.GetBankTabID, bankItem.GetContainerSlotID = function() return 20 end, function() return 1 end
local bankKind = 1
panel.GetActiveBankType = function() return bankKind end
panel.EnumerateValidItems = function() return next, {[bankItem] = true} end
panel.GenerateItemSlotsForSelectedTab, panel.RefreshAllItemsForSelectedTab = function() end, function() end
ui.personalBankOpen = true
assert(ui:ScanBankItems())
associate("Holy")
highlights:Initialize(); H.settle()
assert(not mark(first, 901002))
local offered = assert(mark(bankItem, 901004))
assert(offered.entry.owned and offered.result.status == "best_owned" and offered.result.equipSwap.delta == 6)
local badge
for _, child in ipairs(bankItem.children) do if child.background then badge = child end end
assert(badge and not badge.animation and not badge.glow)
H.expectBadgeArt(badge, badge.icon, 135893)
local compare = rating.GetStorageComparison
rating.GetStorageComparison = function() error("unchanged bank reopen rescored a held copy") end
BankFrame:Hide()
BankFrame:Show()
panel:RefreshAllItemsForSelectedTab()
assert(badge:IsVisible() and badge.visualKey, "the bank missed its first post-update draw on reopen: " ..
    tostring(badge:IsVisible()) .. "/" .. tostring(badge.visualKey) .. " open=" .. tostring(ui.personalBankOpen)
    .. " pending=" .. tostring(ui.pendingPersonalBankScan) .. " mark=" .. tostring(mark(bankItem,901004)))
rating.GetStorageComparison = compare
H.expectBounded(badge, bankItem, "bank badge")
H.expectBadgeArt(badge, badge.icon, 135893)
assert(mark(second, 901005).spec.name == "Holy", "The best Holy helm is a different physical item")
local tip = showTip(first, link(901002))
assert(tip:find("vs Best owned\n    Fixture gear 901004 (bank)\n    -2 points", 1, true), tip)
assert(tip:find("Includes bank gear", 1, true) and not tip:find("Equip now", 1, true), tip)
ui.personalBankOpen = false
event("BANKFRAME_CLOSED")
assert(not mark(bankItem, 901004) and not mark(first, 901002))
ui.personalBankOpen = true
local getLink = C_Container.GetContainerItemLink
C_Container.GetContainerItemLink = function(bag, slot)
    if bag == 20 then error("Unreadable bank tab") end
    return getLink(bag, slot)
end
assert(not ui:ScanBankItems() and addon:GetCharacterDB().bankCache.locations[1] == "20:1")
highlights:ScheduleRefresh(); H.settle()
assert(not mark(first, 901002) and not mark(bankItem, 901004))
C_Container.GetContainerItemLink = getLink
highlights:ScheduleRefresh(); H.settle()
assert(mark(bankItem, 901004))
contents[0][1], contents[20][1] = contents[20][1], contents[0][1]
assert(ui:ScanBankItems())
ui:Invalidate("ownership", "withdraw-winner"); event("BAG_UPDATE_DELAYED")
assert(bestSwap(first, 901004) and not mark(bankItem, 901002))
contents[0][1], contents[20][1] = contents[20][1], contents[0][1]
panel:RefreshAllItemsForSelectedTab()
assert(not badge:IsVisible() and not mark(bankItem, 901002), "bank row showed its previous occupant's badge before the scan")
assert(ui:ScanBankItems())

H.equipped[1] = 901002
ui:Invalidate("ownership", "equip-from-bag"); event("BAG_UPDATE_DELAYED")
assert(not mark(first, 901002) and bestSwap(bankItem, 901004).delta == 2)
contents[0][1] = "item:901006:0:0:0:0:0:0:0:47:0:0:0:1:700"
ui:Invalidate("ownership", "exact-variant-move"); bags:UpdateItems(); H.settle()
assert(not mark(first, 901002) and bestSwap(first, contents[0][1]).delta == 4)

contents[0][1], cold[901020] = link(901020), true
ui:Invalidate("ownership", "cold-bag-item"); bags:UpdateItems(); H.settle()
assert(not mark(first, 901020) and not mark(bankItem, 901004) and coldCallbacks[901020])
cold[901020] = nil
coldCallbacks[901020](); H.settle()
assert(bestSwap(first, 901020).delta == 5 and not mark(bankItem, 901004))

addon:GetAccountDB().profile.gearHighlights.bags = false
highlights:ScheduleRefresh(); H.settle()
assert(not mark(first, 901020) and not mark(bankItem, 901004))
contents[0][1] = link(901006)
ui:Invalidate("ownership", "bank-visible-winner"); event("BAG_UPDATE_DELAYED")
assert(mark(bankItem, 901004))
bankKind = 2
panel:GenerateItemSlotsForSelectedTab(); H.settle()
assert(not mark(bankItem, 901004), "The personal-bank adapter excludes account bank rows")
bankKind, ui.personalBankOpen = 1, false
event("BANKFRAME_CLOSED")
assert(not mark(bankItem, 901004))
''')

    def test_bags_choose_one_off_spec_belt_and_explain_close_alternatives(self):
        self.run_lua(r'''
slots[#slots + 1] = "Waist"
BigBiSListData.stat_rank.profiles["Paladin/Retribution"] = profile({strength = 1})
local active, group = "Retribution", 1
addon.DetectPlayerSpec = function()
    return active, {{displayName = "Retribution", icon = 10101}, {displayName = "Protection", icon = 20202}}
end
C_SpecializationInfo.GetActiveSpecGroup = function() return group end
addon:GetCharacterDB().tooltipTalentSpecs[2] = "Protection"
item(901031, "Waist", 6, 0)
item(901032, "Waist", 14, 0)
item(901033, "Waist", 11, 0)
item(901034, "Waist", 13, 0)
H.equipped[1], H.equipped[6] = nil, 901031
local panel, rows = bagView({link(901032), link(901033), link(901034)})

associate("Protection")
highlights:Initialize(); H.settle()
local best = assert(mark(rows[1], 901032))
assert(best.spec.name == "Protection" and best.result.status == "best_owned" and best.result.equipSwap.delta == 8)
assert(not mark(rows[2], 901033) and not mark(rows[3], 901034))
local inferior = showTip(rows[2], link(901033))
assert(inferior:find("Protection\n  Saved set · just now · Reference talents\n  Damage downgrade\n    vs Best owned\n    Fixture gear 901032 (bags)\n    -3 points", 1, true), inferior)
local near = showTip(rows[3], link(901034))
assert(near:find("Protection\n  Saved set · just now · Reference talents\n  Damage downgrade\n    vs Best owned\n    Fixture gear 901032 (bags)\n    -1 points", 1, true), near)
assert(not inferior:find("vs Equipped", 1, true) and not near:find("vs Equipped", 1, true), near)
local context = rating:GetContext("Paladin", "Protection", "LEVELING", level, ui:GetOwnedSnapshot())
for _, expected in ipairs({{901033, 5}, {901034, 7}}) do
    local candidate = assert(rating:GetTooltipItem(expected[1], link(expected[1])))
    local wornSwap = rating:CompareTooltipItem(context, candidate, true, nil, false, {live = true})
    assert(wornSwap.delta == expected[2] and wornSwap.replacements[1].name == "Fixture gear 901031")
end

panel:Hide(); highlights:ScheduleRefresh(); H.settle(); panel:Show()
assert(mark(rows[1], 901032).result == best.result, "An unchanged native bag reopens with the same recommendation")
H.settle()
active, group = "Protection", 2
addon:RefreshTooltipPlayerContext(); highlights:InvalidateStorage(); H.settle()
assert(mark(rows[1], 901032).spec.role == "active" and not bestSwap(rows[2], 901033))

level = 60
addon.GetRecommendationHistory = function(_, id, class, spec, phase)
    return {selected = {phase = phase, status = "rated", rank_group = id == 901033 and spec == "Protection" and "bis" or "option"}}
end
addon:RefreshTooltipPlayerContext(); highlights:InvalidateStorage(); H.settle()
assert(mark(rows[1], 901032) and not bestSwap(rows[2], 901033), "A Guide pick cannot displace the best legal bag action")
''')

    def test_best_owned_belt_drives_loot_badges_tooltips_lists_and_details(self):
        self.run_lua(r'''
slots[#slots + 1] = "Waist"
item(901031, "Waist", 10, 6)
item(901032, "Waist", 20, 0)
item(901033, "Waist", 4, 30)
item(901034, "Waist", 15, 10)
item(901035, "Waist", 25, 10)
H.equipped[1], H.equipped[6] = nil, 901031
local contents = {link(901032), link(901033)}
local _, bags = bagView(contents)

LootFrame = CreateFrame("Frame", nil, UIParent)
local drop, stronger = row(LootFrame, 1), row(LootFrame, 2)
for _, button in ipairs({drop, stronger}) do
    button.GetSlotIndex, button.Item = button.GetID, row(button, button.slotIndex)
end
LootFrame.ScrollBox = scrollBox({drop, stronger})
GetLootSlotLink = function(index) return link(index == 1 and 901034 or 901035) end
GetLootSlotType = function() return Enum.LootSlotType.Item end
GetLootSlotInfo = function() return 0, "Belt", 1, nil, 2, false, false, nil, false end

addon:InitUIEvents()
associate("Holy")
highlights:Initialize(); H.settle()
assert(not mark(drop.Item, 901034))
assert(mark(stronger.Item, 901035).result.delta == 5)
assert(mark(bags[1], 901032).spec.name == "Protection" and mark(bags[2], 901033).spec.name == "Holy")
local weakerTip = showTip(drop.Item, link(901034))
assert(weakerTip:find("Fixture gear 901032 (bags)\n    -5 points", 1, true), weakerTip)
assert(weakerTip:find("Fixture gear 901033 (bags)\n    -20 points", 1, true), weakerTip)
assert(showTip(stronger.Item, link(901035)):find("Fixture gear 901032 (bags)\n    +5 points", 1, true))
local winnerTip = showTip(bags[1], link(901032))
assert(winnerTip:find("Protection\n  Damage best owned\n    Fixture gear 901032 replaces Fixture gear 901031\n    +10 points", 1, true), winnerTip)

ItemRefTooltip:SetOwner(UIParent)
ItemRefTooltip:SetHyperlink(link(901034))
ItemRefTooltip:Show()
H.settle()
assert(H.tooltipText(ItemRefTooltip):find("Fixture gear 901032 (bags)\n    -5 points", 1, true))

local guide = rating:GetGuideContext("Paladin", "Protection", "LEVELING", level, "Human", "Alliance")
local pool = rating:GetGuidePlacement(guide, "Waist")
local candidate = {item_id = 901034, item_link = link(901034), name = items["901034"][2], slot = "Waist",
    slotKey = "Waist", class = "Paladin", spec = "Protection", phase = "LEVELING", leveling = true,
    stat_rank = pool.byVariant["901034"], stat_identity = "901034"}
addon.GetLevelingRows = function() return {{slot = "Waist", items = {candidate}}} end
addon.GetLevelingJourneyRows = function(_, _, _, _, _, _, current) return current end
ui:Open(); H.settle()
ui:SetClass("Paladin"); ui:SetSpec("Protection"); ui:SetContentMode("leveling"); ui:SetLevelingLevel(level); H.settle()
local player, owned = addon:GetTooltipPlayerContext(), ui.currentOwned
local target = rating:GetGuideTargetVerdict(candidate, guide, player, owned)
assert(target.kind == "hidden" and target.swap.delta == -5, target.kind)
local visible
for _, frame in ipairs(ui.activeRenderFrames) do
    if frame.boundData == candidate and frame.subText then visible = frame.subText.fullText end
end
assert(visible == "Damage downgrade", tostring(visible))
ui:ShowInspectorFor(candidate.item_id, candidate, "leveling")
ui:SetInspectorVisible(true); H.settle()
local detail = ""
for _, block in ipairs(ui.detailsWidgetPools.text or {}) do
    if block:IsVisible() then detail = detail .. block.body:GetText() end
end
assert(detail:find("Damage downgrade", 1, true) and not detail:find("Fixture gear 901031", 1, true), detail)
local calculation
for _, block in ipairs(ui.detailsWidgetPools.collapsible or {}) do
    if block:IsVisible() and block.title:GetText():find("Rank and calculation", 1, true) then
        block.header:Click()
        calculation = block.body:GetText()
    end
end
assert(calculation and calculation:find("vs Best owned\nFixture gear 901032 (bags)", 1, true)
    and calculation:find("-5 points", 1, true), calculation)

assert(ui:OpenSlotComparison(candidate, "leveling", true)); H.settle()
local manual
for _, compared in ipairs(ui.slotComparison.rows) do if compared.item_id == candidate.item_id then manual = compared end end
assert(manual and ui:GetLevelingGearView(manual, "comparison").swap.delta == 5)
ui:CloseSlotComparison(); H.settle()
ui:SetSpec("Holy"); H.settle()
assert(ui:GetLevelingGearView(candidate, "leveling").swap.delta == -20)

local bank = addon:GetCharacterDB().bankCache
bank.scanned, bank.links, bank.locations = true, {link(901032)}, {"20:1"}
contents[1] = link(901006)
local events = addon.uiEventFrame
events:GetScript("OnEvent")(events, "BAG_UPDATE_DELAYED")
event("BAG_UPDATE_DELAYED")
local refreshed = H.tooltipText(ItemRefTooltip)
assert(refreshed:find("Fixture gear 901032 (bank)\n    -5 points", 1, true) and refreshed:find("(bank)", 1, true), refreshed)
''')

    def test_level_49_revenant_chest_uses_verified_passives_and_storage_comparison(self):
        self.run_lua(r'''
BigBiSListData.stat_rank = publishedRanks
level = 49
local active="Retribution"
addon.DetectPlayerSpec = function()
    return active, {{displayName = "Retribution", icon = 10101}, {displayName = "Protection", icon = 20202}}
end
addon:GetCharacterDB().tooltipTalentSpecs[2] = "Protection"
local champion = "|cnIQ2:|Hitem:10128::::::::49:1486::1:1:12753:1:28:5238:::::|h[Revenant Chestplate of the Champion]|h|r"
local worn = "|cnIQ2:|Hitem:9966::::::::49:1486::1:1:12723:1:28:5255:::::|h[Embossed Plate Armor of the Gorilla]|h|r"
local golem = "|cnIQ3:|Hitem:274428::::::::49:1486::1::1:28:5253:::::|h[Dark Golem Breastplate]|h|r"
local mail = "|cnIQ3:|Hitem:9469::::::::49:1486::1::1:28:5255:::::|h[Gahz'rilla Scale Armor]|h|r"
local defenseOnly = "|Hitem:901061|h[Defense chest]|h"
local offense = "|Hitem:901062|h[Offense chest]|h"
local bankUpgrade = "|Hitem:901063|h[Bank upgrade]|h"
local defenseLine = "Equip: Increased Defense +5."
local fixtures = {
    [10128] = {link = champion, level = 49, armor = 515,
        stats = {ITEM_MOD_STAMINA_SHORT = 17, ITEM_MOD_STRENGTH_SHORT = 9}, lines = {defenseLine}},
    [9966] = {link = worn, level = 40, armor = 437,
        stats = {ITEM_MOD_INTELLECT_SHORT = 13, ITEM_MOD_STRENGTH_SHORT = 13}},
    [274428] = {link = golem, level = 39, armor = 471,
        stats = {ITEM_MOD_STAMINA_SHORT = 10, ITEM_MOD_STRENGTH_SHORT = 5},
        lines = {"Equip: Increases your chance to parry an attack by 1%."}},
    [9469] = {link = mail, level = 43, armor = 290, subclass = 3,
        stats = {ITEM_MOD_STAMINA_SHORT = 10, ITEM_MOD_SPIRIT_SHORT = 16},
        lines = {"Equip: Increases healing done by up to 33 and damage done by up to 11 for all magical spells and effects."}},
    [901061] = {link = defenseOnly, level = 40, armor = 437,
        stats = {ITEM_MOD_INTELLECT_SHORT = 13, ITEM_MOD_STRENGTH_SHORT = 13}, lines = {defenseLine}},
    [901062] = {link = offense, level = 40, armor = 400, stats = {ITEM_MOD_SPELL_POWER_SHORT = 11},
        lines = {"Equip: +20 Attack Power.", "Equip: Increases damage done by magical spells and effects by up to 11.",
            "Equip: Increases attack power by 30 when fighting Undead."}},
    [901063] = {link = bankUpgrade, level = 40, armor = 520, stats = {ITEM_MOD_STAMINA_SHORT = 30}},
}
GetItemInfo = function(value)
    local item = fixtures[idOf(value)]
    if item then return item.link:match("|h%[(.-)%]|h"), item.link, 2, 54, item.level end
end
GetItemInfoInstant = function(value)
    local id = idOf(value)
    local item = fixtures[id]
    if item then return id, "Armor", "Armor", "INVTYPE_CHEST", 1, 4, item.subclass or 4 end
end
C_Item.GetItemInfo, C_Item.GetItemInfoInstant = GetItemInfo, GetItemInfoInstant
C_Item.GetItemStats = function(value)
    local item = fixtures[idOf(value)]
    return item and item.stats
end
C_TooltipInfo = {GetHyperlink = function(value)
    local item = fixtures[idOf(value)]
    if not item then return end
    local lines = {{leftText = item.armor .. " Armor"}}
    for _, text in ipairs(item.lines or {}) do lines[#lines + 1] = {leftText = text} end
    return {lines = lines}
end}
H.equipped[1], H.equipped[5] = nil, 9966
GetInventoryItemLink = function(_, slot) if slot == 5 then return worn end end
local bank = addon:GetCharacterDB().bankCache
bank.scanned, bank.links, bank.locations = true, {mail}, {"20:1"}
local contents = {champion, golem}
local panel, rows = bagView(contents)
highlights:Initialize(); H.settle()
assert(not mark(rows[1],champion),"no Protection outfit was verified")
local preview=showTip(rows[1],champion)
assert(preview:find("No verified Protection gear set",1,true) and not preview:find("Stats unavailable",1,true),preview)
active="Protection"
addon:GetCharacterDB().tooltipTalentSpecs[2]="Retribution"
addon:RefreshTooltipPlayerContext()
highlights:InvalidateStorage(); H.settle()
local function checkChampion()
    local winner = assert(mark(rows[1], champion))
    assert(winner.spec.name == "Protection" and not winner.result.conditional)
    local survival=winner.result.purposes[1].result
    local evidence=assert(rating:GetSwapExplanation(survival.equipSwap))
    assert(evidence.raw.defense==5 and math.abs(evidence.points.defense-6.25)<.001, "Include the five Defense exactly once in survival")
    assert(math.abs(survival.equipSwap.delta - 46.5) < 0.06 and survival.equipSwap.replacements[1].name == "Embossed Plate Armor of the Gorilla")
    for _, purpose in ipairs(winner.result.purposes) do
        if purpose.label == "Solo" then assert(math.abs(purpose.result.equipSwap.delta - 36.1) < 0.06) end
    end
    assert(not mark(rows[2], golem))
    assert(bestSwap(rows[1], champion))
end
checkChampion()
assert(rating:GetExactBaseFacts(10128, champion).stats.defense == 5)
local plain = champion:match("item:[%d:]+"):gsub(":49:1486:", ":50:1486:")
local tip = showTip(rows[1], plain)
local replacement = "\n    Revenant Chestplate of the Champion replaces Dark Golem Breastplate (bags)\n    "
assert(tip:find("Survivability best owned" .. replacement .. "+15.8 estimated points", 1, true), tip)
assert(tip:find("Solo best owned" .. replacement .. "+19 estimated points", 1, true), tip)
assert(not tip:find("Equip now", 1, true), tip)
tip = showTip(rows[2], (golem:match("item:[%d:]+"):gsub("::1::1:", "::1:0:1:")))
assert(tip:find("Survivability possible downgrade\n    vs Best owned\n    Revenant Chestplate of the Champion (bags)\n    -15.8 points", 1, true), tip)
assert(not highlights:GetTooltipOffer(rows[1], 10128, plain:gsub("12753", "12723")))
assert(not highlights:GetTooltipOffer(rows[1], 10128, plain:gsub("item:10128::", "item:10128:1900:")))
assert(not highlights:GetTooltipOffer(rows[1], 10128, plain:gsub("item:10128:::", "item:10128::4001:")))
assert(not rating:SameExactItemLink(10128, "item:10128::::::-44", "item:10128::::::-45"))

local function refresh(id)
    if id then rating:InvalidateItem(id) end
    ui:Invalidate("ownership", "chest-replay"); panel:UpdateItems(); H.settle()
end
fixtures[10128].stats.ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 5
refresh(10128); checkChampion()
assert(rating:GetExactBaseFacts(10128, champion).stats.defense == 5)
local normalized = rating:GetExactBaseFacts(901062, offense)
assert(normalized.stats.attack_power == 20 and normalized.stats.spell_damage == 11 and not normalized.stats.spell_power)
assert(#normalized.effects == 1 and normalized.effects[1]:find("when fighting Undead", 1, true))

bank.links[1] = bankUpgrade
refresh()
assert(not mark(rows[1], champion))
tip = showTip(rows[1], plain)
assert(tip:find("Survivability possible downgrade\n    vs Best owned\n    Bank upgrade (bank)\n    -20.1 points", 1, true)
    and tip:find("Includes bank gear", 1, true), tip)
bank.links[1] = mail
fixtures[10128].lines[2] = "Use: Unleash a burst of Holy damage. (5 Min Cooldown)"
refresh(10128)
assert(not mark(rows[1], champion),"unresolved use effect granted a personal arrow")
local conditional = showTip(rows[1], plain)
assert(conditional:find("Survivability best owned", 1, true) and conditional:find("Unmodeled effect", 1, true), conditional)

contents[1], contents[2] = defenseOnly, nil
refresh()
-- While the Mail chest is banked, use the best legal Plate comparison.
local winner = assert(mark(rows[1], defenseOnly))
assert(winner.spec.name == "Protection" and math.abs(winner.result.equipSwap.delta - 6.25) < 0.001)
local offer = assert(highlights:GetTooltipOffer(rows[1], 901061, defenseOnly))
assert(offer.assessments[1].spec.name=="Protection")
local details=showTip(rows[1],defenseOnly)
assert(details:find("No verified Retribution gear set",1,true),details)
bank.links[1] = bankUpgrade; refresh()
assert(not mark(rows[1], defenseOnly), "A better banked Plate chest must suppress the badge")
''')

    def test_storage_winners_obey_pair_legality_and_copy_ties(self):
        self.run_lua(r'''
for _, slot in ipairs({"Ring", "Trinket", "Main Hand", "Off Hand", "Two Hand"}) do slots[#slots + 1] = slot end
local data = BigBiSListData.stat_rank
for _, field in ipairs({"max_equipped", "weapon_subtype", "armor_type"}) do
    data.item_fields[#data.item_fields + 1] = field
end
data.equipment.Paladin.weapon_types = {"Sword"}
data.equipment.Paladin.two_hand_weapon_types = {"Sword"}
data.equipment.Paladin.armor_tiers = {{level = 1, types = {"Shield"}}}
item(901041, "Ring", 3, 0)
item(901042, "Ring", 4, 0)
item(901043, "Ring", 10, 0)
item(901044, "Ring", 15, 0)
items["901044"][6] = 1
item(901047, "Ring", 5, 0)
item(901045, "Trinket", 10, 0)
item(901046, "Trinket", 7, 0)
item(901051, "Two Hand", 8, 0)
item(901052, "One Hand", 12, 0)
item(901053, "Off Hand", 10, 0)
items["901051"][7], items["901052"][7], items["901053"][8] = "Sword", "Sword", "Shield"
items["901053"][5].armor, items["901053"][5].block_value = 45, 1
H.equipped[11], H.equipped[12], H.equipped[16] = 901041, 901042, 901051
local links = {link(901043), link(901043), link(901043), link(901045), link(901046), link(901052), link(901053), link(901001)}
local panel, rows = bagView(links)
highlights:Initialize(); H.settle()
assert(bestSwap(rows[1], 901043) and bestSwap(rows[2], 901043))
assert(not mark(rows[3], 901043))
assert(showTip(rows[3], link(901043)):find("similar", 1, true))
assert(mark(rows[4], 901045) and mark(rows[5], 901046), "A legal pair may fill both trinket slots")
assert(not mark(rows[8], 901001), "An equipped copy wins a tie")
assert(bestSwap(rows[6], 901052).delta == 14 and bestSwap(rows[7], 901053).delta == 14)
local weaponTip = showTip(rows[7], link(901053))
assert(weaponTip:find("Damage best owned\n    Keep Fixture gear 901052 (bags)\n    Use Fixture gear 901053 (bags)\n    +10 points", 1, true), weaponTip)

links[1], links[2] = link(901044), link(901044)
ui:Invalidate("ownership", "unique-ring"); panel:UpdateItems(); H.settle()
assert(bestSwap(rows[1], 901044) and not bestSwap(rows[2], 901044) and bestSwap(rows[3], 901043))
links[2], links[3] = link(901047), link(901047)
ui:Invalidate("ownership", "independent-cutoff"); panel:UpdateItems(); H.settle()
assert(bestSwap(rows[1], 901044) and bestSwap(rows[2], 901047) and not bestSwap(rows[3], 901047))
local ringTip = showTip(rows[2], link(901047))
assert(ringTip:find("Damage best owned\n    Keep Fixture gear 901044 (bags)\n    Fixture gear 901047 replaces Fixture gear 901047 (bags)\n    0 points", 1, true), ringTip)
''')

    def test_storage_and_guide_use_the_same_ranking_outdoors_and_in_dungeons(self):
        self.run_lua(r'''
local saved = {
    defaultsVersion = addon:GetCharacterDB().defaultsVersion,
    foreverLevelingMigrated = true,
    selection = {class = "Paladin", spec = "Protection", mode = "leveling", phase = "PR"},
    foreverScenarios = {["Paladin/Protection"] = {leveling = "dungeon", pre_raid = "dungeon"}},
}
BigBiSListCharDB.forever = saved
assert(addon:GetCharacterDB() == saved and not saved.foreverScenarios)
assert(saved.selection.class == "Paladin" and saved.selection.spec == "Protection" and saved.selection.mode == "leveling")
saved.tooltipTalentSpecs[2] = nil
BigBiSListData.character_scoring.profiles["Paladin/Protection"].dungeon = {
    leveling = {min_level = 40, max_level = 59, weights = {{40, 59, {intellect = 1}}}},
}
local inside = false
IsInInstance = function() return inside, inside and "party" or "none" end
GetInstanceInfo = function() return inside and "Fixture instance" or "Fixture outdoors", inside and "party" or "none" end

item(901031, "Head", 14, 8)
item(901032, "Head", 10, 14)
item(901034, "Head", 16, 16)
local links = {link(901031), link(901032)}
local panel, rows = bagView(links)
ui:Open(); H.settle()
ui:SetClass("Paladin"); ui:SetSpec("Protection"); ui:SetContentMode("leveling"); ui:SetLevelingLevel(level)
ui:SetTab("Equipped"); H.settle()
assert(not ui.scenarioDropdown)
highlights:Initialize(); H.settle()

local function observe()
    local main = assert(mark(rows[1], 901031))
    assert(main.spec.name == "Protection" and main.result.equipSwap.delta == 8 and not mark(rows[2], 901032))
    for _, child in ipairs(rows[1].children) do assert(not child.alternate) end
    local guide = rating:GetGuideContext("Paladin", "Protection", "LEVELING", level, "Human", "Alliance")
    local pool = rating:GetGuidePlacement(guide, "Head")
    local first, second = pool.byVariant["901031"], pool.byVariant["901032"]
    assert(first.rank < second.rank and first.score == 14 and second.score == 10)
    local reach = assert(ui:GetWithinReach({{stat_rank = first, slot = "Head"}}))
    assert(reach[1][1].swap.delta == main.result.equipSwap.delta)
    showTip(rows[1], link(901031)); H.settle()
    local tip = H.tooltipText(GameTooltip)
    assert(tip:find("Damage best owned\n    Fixture gear 901031 replaces Fixture gear 901032 (bags)\n    +4 points", 1, true), tip)
    local head = ui.gearFrame.slots.Head
    head:Click()
    local view = ui:GetLevelingGearView(head.gearData, "gear")
    assert(view.today == "Bag upgrade", view.today)
    assert(ui.gearFrame.summary.rating:GetText():find(view.today, 1, true))
    assert(view.swap.delta == 8 and view.swap.replacements[1].name == "Fixture gear 901001")
    assert(not tip:find("Outdoor", 1, true) and not tip:find("Dungeon", 1, true))
    return tip
end
local outdoors = observe()
inside = true
highlights:InvalidateStorage(); panel:UpdateItems(); H.settle()
assert(observe() == outdoors)

links[2] = link(901034)
ui:Invalidate("ownership", "better-item"); panel:UpdateItems(); H.settle()
assert(not mark(rows[1], 901031) and bestSwap(rows[2], 901034))
''')

    def test_baganator_pending_binding_reuses_a_verified_copy_across_host_details(self):
        self.run_lua(r'''
local registration
Baganator = {API = {RegisterCornerWidget = function(_, _, redraw, initialize)
    registration = {draw = redraw, initialize = initialize}
end}}
local function hostBinding() end
BaganatorRetailLiveContainerItemButtonMixin = {SetItemDetails = hostBinding}
local reads, physicalGUID, physicalItem = 0, "Item-verified", 901002
C_Item.GetItemGUID = function(location)
    if location.bagID == 0 and location.slotIndex == 1 then return physicalGUID end
end
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end,
    GetContainerItemID = function(bag, slot) if bag == 0 and slot == 1 then return physicalItem end end,
    GetContainerItemLink = function(bag, slot)
        if bag ~= 0 or slot ~= 1 then return end
        reads = reads + 1
        return link(physicalItem)
    end,
}
local button = row(UIParent, 1)
button.SetItemDetails, button.GetBagID = hostBinding, function() return 0 end
highlights:Initialize()
H.fireEvent("ADDON_LOADED", "Baganator")
local plugin = assert(registration)
local overlay = assert(plugin.initialize(button))
local function draw(guid, id, location)
    local details = {itemID = id, itemLink = link(id), itemLocation = location, guid = guid}
    button.BGR = details
    local before = reads
    assert(not plugin.draw(overlay, details))
    return reads - before
end
local function location() return {bagID = 0, slotIndex = 1} end
assert(draw(physicalGUID, physicalItem, location()) == 1)
assert(draw(physicalGUID, physicalItem, location()) == 0,
    "A verified unchanged Baganator copy repeated its native slot lookup")
assert(draw(nil, physicalItem, location()) == 1, "An unverified copy skipped its native slot read")
physicalGUID = "Item-different-GUID"
assert(draw(physicalGUID, physicalItem, location()) == 1, "A changed GUID reused the previous pending copy")
physicalItem, physicalGUID = 901004, "Item-recycled"
assert(draw(physicalGUID, physicalItem, location()) == 1, "A recycled row reused the previous link")
H.settle()
assert(not mark(button, 901002) and mark(button, 901004),
    "Recovery did not publish only the current physical copy")
''')

    def test_baganator_corner_uses_live_slots_and_clears_stale_or_disabled_items(self):
        self.run_lua(r'''
local contents = {[0] = {link(901002)}, [20] = {link(901004)}}
Enum.BankType = {Character = 1}
C_Bank = {FetchPurchasedBankTabIDs = function() return {20} end}
C_Container = {
    GetContainerNumSlots = function(bag) return contents[bag] and #contents[bag] or 0 end,
    GetContainerItemID = function(bag, slot) return contents[bag] and idOf(contents[bag][slot]) end,
    GetContainerItemLink = function(bag, slot) return contents[bag] and contents[bag][slot] end,
}
local plugin, active, refreshes = nil, true, 0
local button, widget, alternative, details
local drawing = false
local function freshDetails()
    local location = details.itemLocation
    return {itemLink = details.itemLink, itemLocation = location and {bagID = location.bagID, slotIndex = location.slotIndex}}
end
local function redraw(nextDetails)
    details = nextDetails
    button.BGR = details
    drawing = true
    widget:Hide()
    alternative:Hide()
    local visible = active and plugin.update(widget, details)
    if visible then widget:Show() else alternative:Show() end
    drawing = false
    assert(not (widget:IsVisible() and alternative:IsVisible()), "One corner has one visible widget")
    return visible
end
local savedLeft = {"big_bis_list", "junk", "item_level"}
local savedRight = {"forever_leveling_bis"}
BAGANATOR_CONFIG = {Profiles = {
    DEFAULT = {icon_top_left_corner_array = savedLeft, icon_top_right_corner_array = savedRight},
    Custom = {icon_top_left_corner_array = {"item_level"}, icon_bottom_left_corner_array = {"big_bis_list"}},
    Disabled = {icon_top_left_corner_array = {"item_level"}, icon_top_right_corner_array = {"forever_leveling_bis"}},
}}
Baganator = {Constants = {RefreshReason = {ItemWidgets = "widgets"}}, API = {
    RegisterCornerWidget = function(label, id, update, init, position)
        assert(label == "Big BiS List" and id == "big_bis_list" and position.corner == "top_right" and position.priority == 1)
        plugin = {update = update, init = init}
    end,
    IsCornerWidgetActive = function() return active end,
    RequestItemButtonsRefresh = function(reason)
        assert(reason[1] == "widgets")
        refreshes = refreshes + 1
        if widget then C_Timer.After(0, function() redraw(freshDetails()) end) end
    end,
}}
highlights:Initialize(); H.settle()
assert(plugin)
assert(table.concat(savedLeft, ",") == "junk,item_level")
assert(table.concat(savedRight, ",") == "big_bis_list,forever_leveling_bis")
assert(BAGANATOR_CONFIG.Profiles.Custom.icon_bottom_left_corner_array[1] == "big_bis_list")
assert(BAGANATOR_CONFIG.Profiles.Disabled.icon_top_right_corner_array[1] == "forever_leveling_bis")
assert(addon:GetAccountDB().profile.gearHighlights.baganatorCornerVersion == 1)
button = row(UIParent, 1)
button:SetSize(36, 36)
widget = plugin.init(button)
widget:SetPoint("TOPRIGHT", button, "TOPRIGHT", -2, -2)
alternative = CreateFrame("Frame", nil, button)
alternative:SetSize(15, 15)
alternative:SetPoint("TOPRIGHT", button, "TOPRIGHT", -2, -2)
local show, hide = widget.Show, widget.Hide
widget.Show = function(self) assert(drawing, "Baganator owns widget visibility"); show(self) end
widget.Hide = function(self) assert(drawing, "Baganator owns widget visibility"); hide(self) end
details = {itemLink = link(901002), itemLocation = {bagID = 0, slotIndex = 1}}
assert(not redraw(details)); H.settle()
assert(widget:IsShown() and not alternative:IsShown())
assert(not widget.animation and not widget.glow)
H.expectBadgeArt(widget, widget.icon, 135893, {0, 112/255, 221/255})
H.expectBounded(widget, button, "Baganator badge")
H.expectBounded(widget.icon, widget, "Baganator talent icon")
assert(bestSwap(button, 901002).delta == 4 and mark(button, 901002).entry.widget == widget)
local initialRefreshes = refreshes
local cached = mark(button, 901002).result
local textureWrites, setTexture = 0, widget.icon.SetTexture
widget.icon.SetTexture = function(self, texture)
    textureWrites = textureWrites + 1
    setTexture(self, texture)
end
for index = 1, 8 do
    assert(redraw(freshDetails()))
    H.settle()
    assert(not highlights.queued and mark(button, 901002).result == cached)
end
local formatted = freshDetails()
formatted.itemLink = "|cnIQ3:|H" .. formatted.itemLink .. "|h[Fixture gear]|h|r"
assert(redraw(formatted), "The live slot and the corner widget can use different link wrappers")
assert(mark(button, formatted.itemLink).result == cached)
assert(not highlights:GetTooltipOffer(button, 901002, "item:901002:1900"))
assert(refreshes == initialRefreshes, "An unchanged Baganator row reuses its result")
button:Hide(); H.settle(); button:Show()
assert(redraw(freshDetails()), "A reopened bag gets the badge on its first draw")
H.settle()
assert(refreshes == initialRefreshes and mark(button, 901002).result == cached)
assert(textureWrites == 0, "An unchanged reopen reuses the rendered badge")

formatted.itemLink = "item:901002:1900"
assert(not redraw(formatted) and not mark(button, 901002), "A stale modifier must not bind a widget to the wrong copy")
formatted.itemLink = link(901002)
assert(redraw(formatted) and mark(button, 901002).result == cached)
local getGUID = ui.GetStorageItemGUID
ui.GetStorageItemGUID = function() return "current-physical-copy" end
formatted.guid = "previous-physical-copy"
assert(not redraw(formatted) and not mark(button, 901002))
formatted.guid = "current-physical-copy"
assert(redraw(formatted) and mark(button, 901002).result == cached)
ui.GetStorageItemGUID = getGUID
formatted.guid = nil

highlights.tooltipDirty = true
highlights:ScheduleRefresh(); H.settle()
assert(refreshes == initialRefreshes, "Tooltip-only updates do not redraw Baganator")

contents[0][1], details.itemLink = link(901006), link(901006)
ui:Invalidate("ownership", "baganator-recycle")
redraw(details); H.settle()
assert(not mark(button, 901002) and not mark(button, 901006) and not widget:IsShown())
details = {itemLink = link(901004), itemLocation = {bagID = 20, slotIndex = 1}}
button.BGR, ui.personalBankOpen = details, true
assert(ui:ScanBankItems())
ui:Invalidate("ownership", "bank-scan")
redraw(details); H.settle()
assert(bestSwap(button, 901004).delta == 6)
details = {itemLink = link(901004)}
button.BGR = details
redraw(details); H.settle()
assert(not mark(button, 901004), "Cached rows without a current character location have no live equip mark")
initialRefreshes = refreshes
for index = 1, 3 do redraw(freshDetails()); H.settle() end
assert(refreshes == initialRefreshes and not highlights.queued, "Cached previews stay settled")

details = {itemLink = link(901002), itemLocation = {bagID = 0, slotIndex = 1}}
contents[0][1], button.BGR = link(901002), details
contents[20] = {}
assert(ui:ScanBankItems())
ui:Invalidate("ownership", "restore-baganator-item")
redraw(details); H.settle()
assert(mark(button, 901002))
level = 60
addon:RefreshTooltipPlayerContext()
addon.GetRecommendationHistory = function(_, id, class, spec, phase)
    return {selected = {phase = phase, status = "rated", rank_group = id == 901002 and spec == "Protection" and "bis" or "option"}}
end
highlights:InvalidateStorage(); H.settle()
assert(mark(button,901002).result.bis)
H.expectBadgeArt(widget, widget.icon, 135893, {0, 112/255, 221/255})
H.expectBounded(widget.icon, widget, "BiS spec icon")
active = false
highlights:ScheduleRefresh(); H.settle()
assert(not mark(button, 901002) and not widget:IsShown())
active = true
redraw(details); H.settle()
assert(mark(button, 901002))
button:Hide()
assert(not mark(button, 901002) and not widget:IsVisible())
''')

    def test_reward_groups_approval_selection_and_sell_value(self):
        self.run_lua(r'''
local rewards = CreateFrame("Frame", nil, UIParent)
local first, second, fixed = row(rewards, 1), row(rewards, 2), row(rewards, 1)
first.type, second.type, fixed.type = "choice", "choice", "reward"
first.objectType, second.objectType, fixed.objectType = "item", "item", "item"
first.questID, second.questID, fixed.questID = 42, 42, 42
rewards.RewardButtons = {first, second, fixed}
QuestInfoFrame = {rewardsFrame = rewards}
local offers = {choice = {901003, 901004}, reward = {901005}}
local counts = {1, 1}
local function getReward(kind, index) return offers[kind][index] end
GetQuestItemLink = function(kind, index) return link(getReward(kind, index)) end
GetQuestItemInfo = function(kind, index)
    local quantity = counts[index]
    if kind == "reward" then quantity = 1 end
    return "Item", 0, quantity, 2, true, getReward(kind, index)
end
GetQuestLogItemLink = GetQuestItemLink
GetQuestLogChoiceInfo = function(index) return GetQuestItemInfo("choice", index) end
GetQuestLogRewardInfo = function(index) return GetQuestItemInfo("reward", index) end
QuestInfo_Display = function() end
QuestInfoItem_OnClick = function(selected)
    for _, reward in ipairs(rewards.RewardButtons) do reward.selected = reward == selected end
end
QuestInfoItem_IsSelected = function(reward) return reward.selected end
associate("Holy")
highlights:Initialize()
H.settle()
assert(not ui.frame)
assert(not mark(first, 901003))
assert(mark(second, 901004).outline and mark(second, 901004).result.delta == 2)
assert(mark(fixed, 901005).spec.role == "dual")
do local reward=showTip(second, link(901004)); assert(reward:find("Protection\n  Damage upgrade",1,true) and reward:find("Best reward",1,true),reward) end
QuestInfoItem_OnClick(first); H.settle()
assert(mark(second, 901004).bestChoice and not mark(second, 901004).outline and first.selected)
first.selected = nil
QuestInfoFrame.questLog = true
offers.choice = {901005, 901006}
offers.reward = {901004}
QuestInfo_Display(); H.settle()
assert(mark(first, 901005).outline and mark(first, 901005).spec.name == "Holy")
assert(not mark(second, 901006) and mark(fixed, 901004).spec.name == "Protection")

offers.choice, counts = {901010, 901011}, {4, 1}
QuestInfo_Display(); H.settle()
assert(mark(fixed, 901004).spec.role == "active")
assert(mark(first, 901010).sellValue == 60 and not mark(second, 901011))
assert(showTip(first, link(901010)):find("Highest sell value", 1, true))

offers.reward = {901005}
QuestInfo_Display(); H.settle()
assert(mark(fixed, 901005).spec.role == "dual")
assert(mark(first, 901010).sellValue == 60 and not mark(second, 901011))

counts[1] = nil
QuestInfo_Display(); H.settle()
assert(not mark(first, 901010) and not mark(second, 901011))

counts[1] = 4
offers.reward = {901006}
cold[901010] = true
QuestInfo_Display(); H.settle()
assert(not mark(first, 901010) and not mark(second, 901011) and coldCallbacks[901010])
cold[901010] = nil
coldCallbacks[901010](); H.settle()
assert(mark(first, 901010).sellValue == 60 and not mark(second, 901011))
local overlay = first:GetChildren()
assert(overlay.corner.symbol:IsVisible() and overlay.corner.symbol:GetTexture() == "Interface\\MoneyFrame\\UI-GoldIcon")
assert(showTip(first, link(901010)):find("Highest sell value", 1, true))

prices[901011] = 60
rewards.RewardButtons = {second, first, fixed}
QuestInfo_Display(); H.settle()
assert(mark(first, 901010).sellValue == 60 and not mark(second, 901011), "Break sale ties by quest choice index")
QuestInfoItem_OnClick(second); H.settle()
assert(not mark(first, 901010).outline and overlay.corner.symbol:IsVisible())
QuestInfoItem_OnClick(nil); H.settle()

offers.choice[2] = 901004
QuestInfo_Display(); H.settle()
assert(mark(second, 901004).bestChoice and not mark(first, 901010) and not overlay:IsShown())

level = 60
addon.GetRecommendationHistory = function(_, id, class, spec, phase)
    if id == 901006 and spec == "Protection" then
        return {selected = {phase = phase, status = "rated", rank_group = "bis"}}
    end
    return {}
end
addon:RefreshTooltipPlayerContext()
prices[901006] = 75
counts, offers.choice = {1, 1}, {901006, 901011}
local getLink = GetQuestLogItemLink
local bonus = "item:901006:0:0:0:0:0:0:0:60:0:0:0:1:700"
QuestInfo_Display(); H.settle()
assert(mark(first, 901006).sellValue == 75 and not mark(second, 901011))
local rankedTip = showTip(first, link(901006))
assert(rankedTip:find("Pre-Raid BiS", 1, true) and rankedTip:find("Highest sell value", 1, true))

offers.choice[2] = 901004
QuestInfo_Display(); H.settle()
assert(not mark(first, 901006) and mark(second, 901004).bestChoice)
GetQuestLogItemLink = function(kind, index)
    if kind == "choice" and index == 1 then return bonus end
    return getLink(kind, index)
end
QuestInfo_Display(); H.settle()
assert(not mark(first, 901006) and not mark(first, bonus).result.bis and mark(first, bonus).result.delta > 0)
assert(showTip(first, bonus):find("Protection", 1, true))
rewards:Hide(); H.settle()
assert(not mark(first, bonus))
''')

    def test_best_reward_requires_a_winner_across_provisional_stats(self):
        self.run_lua(r'''
GetNumSpecGroups = function() return 1 end
BigBiSListData.stat_rank.profiles["Paladin/Protection"] = profile({stamina=1, intellect=1})
item(901064, "Head", 10, 8)
item(901065, "Head", 15, 8)
local frame = CreateFrame("Frame", nil, UIParent)
local first, second = row(frame, 1), row(frame, 2)
for _, reward in ipairs({first, second}) do reward.type, reward.objectType, reward.questID = "choice", "item", 42 end
frame.RewardButtons = {first, second}
QuestInfoFrame = {rewardsFrame=frame}
local choices = {901004, 901064}
GetQuestItemLink = function(_, index) return link(choices[index]) end
GetQuestItemInfo = function(_, index) return "Item", 0, 1, 2, true, choices[index] end
QuestInfo_Display = function() end
highlights:Initialize(); QuestInfo_Display(); H.settle()
local a, b = assert(mark(first, 901004)), assert(mark(second, 901064))
assert(not a.result.conditional and not b.result.conditional)
assert(not a.bestChoice and not b.bestChoice)
choices[2] = 901065
QuestInfo_Display(); H.settle()
assert(mark(second, 901065).bestChoice, "A choice ahead on both stats should win")
''')

    def test_incompatible_quest_rewards_leave_only_the_highest_sell_badge(self):
        self.run_lua(r'''
local data = BigBiSListData.stat_rank
data.equipment.Paladin = publishedRanks.equipment.Paladin
data.profiles["Paladin/Retribution"] = publishedRanks.profiles["Paladin/Retribution"]
data.item_fields[#data.item_fields + 1] = "weapon_subtype"
addon.DetectPlayerSpec = function()
    return "Retribution", {{displayName = "Retribution", icon = 10101}, {displayName = "Holy", icon = 20202}}
end
addon:GetAccountDB().profile.gearHighlights.animate = false

local dagger, staff, sword, futureSword, fixedStaff = 901010, 901011, 901012, 901013, 901014
local function twoHanded(id, weapon, requiredLevel)
    items[tostring(id)] = {id, "Fixture " .. weapon, "Two Hand", requiredLevel, {strength = 100, dps = 40}, weapon}
end
twoHanded(staff, "Staff", 52)
twoHanded(sword, "Sword", 1)
twoHanded(futureSword, "Sword", 50)
twoHanded(fixedStaff, "Staff", 1)
local originalInstant, originalStats = C_Item.GetItemInfoInstant, C_Item.GetItemStats
C_Item.GetItemInfoInstant = function(value)
    if idOf(value) == dagger then return dagger, "Weapon", "Dagger", "INVTYPE_WEAPON", 0, 2, 15 end
    return originalInstant(value)
end
C_Item.GetItemStats = function(value)
    if idOf(value) == dagger then return {ITEM_MOD_STRENGTH_SHORT = 100} end
    return originalStats(value)
end

local frame = CreateFrame("Frame", nil, UIParent)
local first, second, fixed = row(frame, 1), row(frame, 2), row(frame, 1)
first.type, second.type, fixed.type = "choice", "choice", "reward"
for _, reward in ipairs({first, second, fixed}) do reward.objectType, reward.questID = "item", 42 end
frame.RewardButtons = {first, second, fixed}
QuestInfoFrame = {rewardsFrame = frame}
local rewards = {choice = {dagger, staff}, reward = {fixedStaff}}
GetQuestItemLink = function(kind, index) return link(rewards[kind][index]) end
GetQuestItemInfo = function(kind, index)
    local count = kind == "choice" and index == 1 and 4 or 1
    -- The trainable sword also reports unusable before the weapon skill is learned.
    return "Item", 0, count, 2, false, rewards[kind][index]
end
GetQuestLogItemLink = GetQuestItemLink
GetQuestLogChoiceInfo = function(index) return GetQuestItemInfo("choice", index) end
GetQuestLogRewardInfo = function(index) return GetQuestItemInfo("reward", index) end
QuestInfo_Display = function() end
highlights:Initialize()

for _, questLog in ipairs({false, true}) do
    QuestInfoFrame.questLog = questLog
    QuestInfo_Display(); H.settle()
    local sale = assert(mark(first, dagger))
    assert(sale.sellValue == 60 and not sale.spec, "Expected the highest total vendor value badge on the dagger")
    assert(not mark(second, staff) and not mark(fixed, fixedStaff))
    local overlay = first:GetChildren()
    assert(overlay.corner.symbol:IsVisible() and overlay.corner.symbol:GetTexture() == "Interface\\MoneyFrame\\UI-GoldIcon")
    assert(not overlay.corner.arrow:IsShown() and not overlay.bis:IsShown())
end

local corner = first:GetChildren().corner
rewards.choice[1] = sword
QuestInfo_Display(); H.settle()
local upgrade = assert(mark(first, sword))
assert(upgrade.spec.name == "Retribution" and upgrade.bestChoice)
assert(corner.symbol:IsVisible() and corner.symbol:GetTexture() == 135873)
assert(not mark(second, staff) and not mark(fixed, fixedStaff))

rewards.choice[1] = futureSword
QuestInfo_Display(); H.settle()
assert(mark(first, futureSword).result.forecast.level == 50)
assert(not corner.level:IsShown() and corner.symbol:IsVisible() and corner:GetWidth() == 16)
''')

    def test_quest_choice_badge_changes_with_owned_forecast_and_effects(self):
        self.run_lua(r'''
local weaker, stronger, unscored = 901006, 901004, 901008
items[tostring(weaker)][4], items[tostring(stronger)][4] = 50, 50
BigBiSListData.stat_rank.item_fields[6] = "effects"
item(unscored, "Head", 30, 0)
items[tostring(unscored)][6] = {"Use: Fixture effect"}
addon:GetAccountDB().profile.gearHighlights.animate = false

local frame = CreateFrame("Frame", nil, UIParent)
local first, second = row(frame, 1), row(frame, 2)
for _, reward in ipairs({first, second}) do reward.type, reward.objectType = "choice", "item" end
frame.RewardButtons = {first, second}
QuestInfoFrame = {rewardsFrame = frame, displayContext = "questComplete"}
local choices = {weaker, 901011}
GetQuestItemLink = function(_, index) return link(choices[index]) end
GetQuestItemInfo = function(_, index) return "Item", 0, 1, 2, true, choices[index] end
QuestInfo_Display = function() end
highlights:Initialize(); H.settle()

assert(not mark(first, weaker) and mark(second, 901011).sellValue == 50)
assert(showTip(first, link(weaker)):find("Damage downgrade", 1, true))
local coin = second:GetChildren()
assert(coin.corner.symbol:GetTexture() == "Interface\\MoneyFrame\\UI-GoldIcon")

choices[1] = stronger
QuestInfo_Display(); H.settle()
assert(mark(first, stronger).result.forecast.delta == 2 and not coin:IsShown())
local gearBadge = first:GetChildren()
assert(not gearBadge.corner.level:IsShown() and gearBadge.corner.symbol:IsVisible())

level = 50
addon:RefreshTooltipPlayerContext(); H.settle()
assert(mark(first, stronger).bestChoice and gearBadge.corner.symbol:GetTexture() == 135893)
assert(gearBadge.corner.symbol:IsVisible() and not gearBadge.corner.level:IsShown())

local compare = rating.CompareTooltipItem
local paused
function rating:CompareTooltipItem(context, candidate, ...)
    if candidate.entry.item_id == stronger and not paused then
        paused = true
        coroutine.yield()
    end
    return compare(self, context, candidate, ...)
end
highlights:ScheduleQuestRefresh(true)
for _ = 1, 10 do
    if paused then break end
    H.now = H.now + 1/60; H.tick()
end
assert(paused, "Pause an upgrade comparison before the quest reward changes")
rating.CompareTooltipItem = compare
choices[1] = unscored
QuestInfo_Display()
for _ = 1, 10 do
    H.tick()
    assert(not gearBadge:IsShown(), "A resumed comparison should never restore the old reward's upgrade icon")
    if mark(second, 901011) then break end
end
H.settle()
assert(not mark(first, unscored) and not gearBadge:IsShown())
assert(not mark(second, 901011) and not coin:IsShown())
local uncertain=showTip(first, link(unscored))
assert(uncertain:find("possible upgrade",1,true) and uncertain:find("Effect unmodeled",1,true),uncertain)
''')

    def test_quest_choices_use_guaranteed_gear_for_each_specialization(self):
        self.run_lua(r'''
local rewards = CreateFrame("Frame", nil, UIParent)
local first, second, fixed = row(rewards, 1), row(rewards, 2), row(rewards, 1)
first.type, second.type, fixed.type = "choice", "choice", "reward"
for _, reward in ipairs({first, second, fixed}) do reward.objectType = "item"; reward.questID = 42 end
rewards.RewardButtons = {first, second, fixed}
QuestInfoFrame = {rewardsFrame = rewards}
local choices, guaranteed = {901004, 901005}, 901003
local function rewardId(kind, index)
    if kind == "choice" then return choices[index] end
    return guaranteed
end
GetQuestItemLink = function(kind, index) return link(rewardId(kind, index)) end
GetQuestItemInfo = function(kind, index) return "Item", 0, 1, 2, true, rewardId(kind, index) end
QuestInfo_Display = function() end
associate("Holy")
highlights:Initialize(); H.settle()
assert(mark(first, 901004).spec.name == "Protection" and mark(first, 901004).result.delta == 2)
assert(mark(second, 901005).spec.name == "Holy" and mark(second, 901005).result.delta == 20)
do local reward=showTip(first, link(901004)); assert(reward:find("Protection\n  Damage upgrade",1,true) and reward:find("Best for Damage",1,true),reward) end
do local reward=showTip(second, link(901005)); assert(reward:find("Holy\n  Saved set · just now · Reference talents\n  Damage upgrade",1,true) and reward:find("Best for Damage",1,true),reward) end
QuestFrameRewardPanel = CreateFrame("Frame", nil, UIParent)
QuestFrameRewardPanel:Show()
QuestInfo_Display(); H.settle()
local turnIn = showTip(first, link(901004))
assert(turnIn:find("Best for Damage", 1, true) and turnIn:find("Fixture gear 901002 (bags)\n    +2 points", 1, true), turnIn)
assert(not showTip(second, link(901005)):find("Choose this reward", 1, true))

guaranteed = nil
QuestInfo_Display(); H.settle()
assert(not mark(first, 901004) and not mark(second, 901005))
assert(not showTip(first, link(901004)):find("Best choice", 1, true))

guaranteed = 901004
QuestInfo_Display(); H.settle()
assert(not mark(first, 901004) and mark(second, 901005).bestChoice)
assert(showTip(first, link(901004)):find("Includes guaranteed reward", 1, true))

choices, guaranteed = {901004, 901004}, 901003
QuestInfo_Display(); H.settle()
assert(mark(first, 901004) and not mark(first, 901004).bestChoice)
assert(mark(second, 901004) and not mark(second, 901004).bestChoice)
assert(not showTip(first, link(901004)):find("Best reward", 1, true))

choices = {901004, nil}
QuestInfo_Display(); H.settle()
assert(mark(first, 901004) and not mark(first, 901004).bestChoice)
assert(not showTip(first, link(901004)):find("Best choice", 1, true))

choices = {901004, 901005}
QuestInfo_Display(); H.settle()
local offer = highlights:GetTooltipOffer(second, 901005, link(901005))
assert(#offer.assessments == 2)
assert(offer.assessments[1].spec.name == "Protection" and not offer.assessments[1].bestChoice)
assert(offer.assessments[2].spec.name == "Holy" and not offer.assessments[2].bestChoice
    and offer.assessments[2].bestPurposes[1] == "Damage")
''')

    def test_advisory_reward_wins_withhold_universal_cues_and_vendor_coins(self):
        self.run_lua(r'''
local panel = CreateFrame("Frame", nil, UIParent)
local first, second = row(panel, 1), row(panel, 2)
for _, button in ipairs({first, second}) do button.type, button.objectType = "choice", "item" end
panel.RewardButtons = {first, second}
QuestInfoFrame = {rewardsFrame = panel}
local choices, count = {901004, 901006}, 2
GetNumQuestChoices = function() return count end
GetQuestItemInfo = function(_, index) return "Item", 0, 1, 2, true, choices[index] end
GetQuestItemLink = function(_, index) return link(choices[index]) end
QuestInfo_Display = function() end
prices[901003], prices[901006] = 5, 40

local projectionMode = "agree"
local native = rating.GetAdvisoryComparisons
function rating:GetAdvisoryComparisons(context, candidate, scope)
    if not scope.quest then return native(self, context, candidate, scope) end
    local firstChoice = candidate.entry.item_id == choices[1]
    if context.spec ~= "Protection" then return {} end
    if projectionMode == "agree" or projectionMode == "split" then
        local wins = (projectionMode == "agree") == firstChoice
        return {{id="pre_raid",label="Pre-Raid at 60 (est.)",result={delta=wins and 7 or -2}}}
    elseif projectionMode == "solo" then
        return {{id="solo",label="Solo",result={delta=firstChoice and .4 or -1}}}
    elseif projectionMode == "unknown" then
        return {{id="pre_raid",label="Pre-Raid at 60 (est.)",result={status="unavailable"}}}
    elseif projectionMode == "conditional" then
        return {{id="pre_raid",label="Pre-Raid at 60 (est.)",result={delta=-2,conditional=true}}}
    end
    return {}
end
highlights:Initialize()
H.settle()
assert(mark(first, choices[1]).bestChoice)
assert(not mark(second, choices[2]))

projectionMode = "split"
highlights:ScheduleQuestRefresh(true); H.settle()
assert(mark(first, choices[1]) and not mark(first, choices[1]).bestChoice)
assert(not mark(second, choices[2]), "An estimated Pre-Raid win acquired a badge")
local split = showTip(second, link(choices[2]))
assert(split:find("Best for Pre-Raid at 60 (est.)",1,true) and not split:find("Best reward",1,true),split)

-- The other choice changes while the first button and its exact item remain.
-- Inspect before the dispatcher gets a turn to settle the new contest.
local previous = assert(mark(first, choices[1]))
assert(previous.assessments[1].bestPurposes)
choices[2] = choices[1]
QuestInfo_Display()
local retained = mark(first, choices[1])
for _, a in ipairs(retained and retained.assessments or {}) do
    assert(not a.bestPurposes and not a.bestChoice, "reused row retained a full-choice winner")
end
H.settle()
choices[2] = 901006

choices[1], projectionMode = 901003, "solo"
QuestInfo_Display(); H.settle()
assert(not mark(first, choices[1]) and not mark(second, choices[2]), "A Solo-only gain allowed an acquisition badge or coin")
assert(showTip(first, link(choices[1])):find("Best for Solo",1,true))

for _, mode in ipairs({"conditional", "unknown", "resolved"}) do
    projectionMode = mode
    highlights:ScheduleQuestRefresh(true); H.settle()
    local badge = mark(second, choices[2])
    if mode == "resolved" then assert(badge and badge.sellValue == 40) else assert(not badge) end
end
count = 3
QuestInfo_Display(); H.settle()
assert(not mark(second, choices[2]), "An incomplete choice set allowed a coin")
''')

    def test_packed_quest_preempts_background_and_keeps_exact_bindings(self):
        self.run_lua(r"""
local panel = CreateFrame("Frame", nil, UIParent)
local first, second, fixed = row(panel, 1), row(panel, 2), row(panel, 1)
first.type, second.type, fixed.type = "choice", "choice", "reward"
first.objectType, second.objectType, fixed.objectType = "item", "item", "item"
panel.RewardButtons = {first, second}
panel:Hide()
QuestInfoFrame = {rewardsFrame = panel}
QuestInfo_Display = function() end
local questId, fixedCount = 42, 0
local offers = {choice = {901004, 901010}, reward = {901006}}
local missingLink = {[901010] = true}
cold[901010] = true
GetQuestID = function() return questId end
GetNumQuestChoices = function() return #offers.choice end
GetNumQuestRewards = function() return fixedCount end
GetQuestItemInfo = function(kind, index) return "Item", 0, 1, 2, true, offers[kind][index] end
GetQuestItemLink = function(kind, index)
    local id = offers[kind][index]
    if not missingLink[id] then return link(id) end
end
-- Synthetic item facts, with the same dispatcher that serves packed views.
BigBiSListData.guide_index = {}
local warmup = rating:QueueWork(2, function()
    for _ = 1, 30 do coroutine.yield() end
end, function() return true end)
highlights:Initialize()
assert(not highlights.packedWork, "Closed storage should not schedule a refresh")
MerchantFrame = CreateFrame("Frame", "MerchantFrame", UIParent)
H.fireEvent("MERCHANT_SHOW")
local storage = assert(highlights.packedWork)
local scores, compare = 0, rating.CompareTooltipItem
function rating:CompareTooltipItem(...)
    scores = scores + 1
    return compare(self, ...)
end
local fps = tonumber(os.getenv("BBL_QUEST_REPLAY_FPS")) or 60
local function tick()
    H.now = H.now + 1/fps
    H.tick()
end
panel:Show()
QuestInfo_Display()
local requested = assert(highlights.questRequest)
local job = assert(requested.job)
assert(job.priority < warmup.priority and job.priority < storage.priority)
for _ = 1, 10 do
    if mark(first, 901004) and coldCallbacks[901010] then break end
    tick()
end
local firstTime = H.now
assert(not warmup.finished and not ui:IsWindowRequested())
assert(coldCallbacks[901010] and mark(first, 901004) and not mark(first, 901004).bestChoice)
assert(not mark(second, 901010), "An unreadable choice acquired a cue")
while requested.job do tick() end
local done = H.now
local calls = scores
for _ = 1, 5 do H.fireEvent("QUEST_ITEM_UPDATE"); tick() end
assert(highlights.questRequest == requested and scores == calls and mark(first, 901004))
for _ = 1, 7 do tick() end
missingLink[901010], cold[901010] = nil, nil
local readyTime = H.now
coldCallbacks[901010]()
local afterNative = assert(requested ~= highlights.questRequest and highlights.questRequest.job)
assert(mark(first, 901004), "A late choice cleared an independent badge")
for _ = 1, 10 do
    local badge = mark(first, 901004)
    if badge and badge.bestChoice then break end
    tick()
end
assert(mark(first, 901004) and mark(first, 901004).bestChoice and not mark(second, 901010))
print(string.format("fps=%d ready_badge_ms=%.2f initial_work_ms=%.3f native_wait_ms=%.2f after_native_ms=%.2f after_native_work_ms=%.3f",
    fps, firstTime * 1000, job.cpuMs or 0, (readyTime - done)*1000, (H.now-readyTime)*1000, afterNative.cpuMs or 0))

fixedCount, panel.RewardButtons = 1, {first, second, fixed}
missingLink[901006], cold[901006] = true, true
QuestInfo_Display()
for _ = 1, 10 do if coldCallbacks[901006] then break end; tick() end
assert(coldCallbacks[901006] and not mark(first, 901004))
missingLink[901006], cold[901006] = nil, nil
coldCallbacks[901006]()
for _ = 1, 15 do if mark(first, 901004) then break end; tick() end
assert(mark(first, 901004), "Resolved guaranteed gear did not release the choice badge")

offers.reward = {901007}
missingLink[901007], cold[901007] = true, true
QuestInfo_Display()
for _ = 1, 15 do if coldCallbacks[901007] then break end; tick() end
local late = assert(coldCallbacks[901007])
questId, fixedCount, panel.RewardButtons = 43, 0, {first, second}
offers.choice = {901010, 901011}
prices[901011], cold[901011] = nil, true
QuestInfo_Display()
missingLink[901007], cold[901007] = nil, nil
late()
for _ = 1, 10 do tick() end
assert(not mark(first, 901004) and not mark(first, 901010) and not mark(second, 901011), "A stale callback published a cue")
prices[901011], cold[901011] = 50, nil
H.fireEvent("GET_ITEM_INFO_RECEIVED", 901011, true)
for _ = 1, 15 do if mark(second, 901011) then break end; tick() end
assert(mark(second, 901011).sellValue == 50 and not mark(first, 901010))
H.settle()
assert(not rating.workScheduled, "The settled quest kept the dispatcher awake")
""")

    def test_direct_loot_and_active_rolls_recycle_exact_bindings(self):
        self.run_lua(r'''
NUM_TOTAL_BAG_FRAMES = 5
GetContainerNumSlots = function(bag) return bag == 5 and 1 or 0 end
GetContainerItemID = function(bag, slot) return bag == 5 and slot == 1 and 901002 or nil end
GetContainerItemLink = function(bag, slot) return link(GetContainerItemID(bag, slot)) end

LootFrame = CreateFrame("Frame", nil, UIParent)
local lootRow = row(LootFrame, 1)
lootRow.GetSlotIndex = lootRow.GetID
lootRow.Item = row(lootRow, 1)
LootFrame.ScrollBox = scrollBox({lootRow})
local slots = {901003, 901006}
GetLootSlotLink = function(index) return link(slots[index]) end
GetLootSlotType = function() return Enum.LootSlotType.Item end
GetLootSlotInfo = function() return 0, "Item", 1, nil, 2, false, false, nil, false end

GroupLootContainer, GamepadGroupLootRollFrame = CreateFrame("Frame", nil, UIParent), CreateFrame("Frame", nil, UIParent)
local desktop, controller = row(GroupLootContainer, 1), row(GamepadGroupLootRollFrame, 1)
desktop.IconFrame, controller.IconFrame = row(desktop, 1), row(controller, 1)
GamepadGroupLootRollFrame.ScrollBox = scrollBox({controller})
local offers, time = {[84] = 901003, [85] = 901004, [86] = 901007}, {[84] = 1000, [85] = 1000, [86] = 1000}
local active = {84, 85, 86}
GetActiveLootRollIDs = function() return active end
GetLootRollTimeLeft = function(id) return time[id] end
C_TooltipInfo = {GetLootRollItem = function(id) return {id = offers[id], hyperlink = link(offers[id])} end}
GroupLootFrame_SetupItemDisplay = function(card)
    card.canNeed, card.canGreed = false, true
    return true
end
GroupLootFrame_OnHide = function(card) card.canNeed, card.canGreed = nil, nil end
highlights:Initialize()
desktop.rollID, controller.rollID = 84, 85
assert(GroupLootFrame_SetupItemDisplay(desktop) and GroupLootFrame_SetupItemDisplay(controller))
H.settle()
assert(not mark(lootRow.Item, 901003))
assert(showTip(lootRow.Item, link(901003)):find("Fixture gear 901002 (bags)\n    -1 points", 1, true))
assert(not mark(desktop, 901003))
assert(mark(controller.IconFrame, 901004).result.delta == 2)
assert(not controller.canNeed and controller.canGreed)
local tip = showTip(controller.IconFrame, link(901004))
assert(tip:find("Fixture gear 901002 (bags)\n    +2 points", 1, true))

lootRow.slotIndex = 2
LootFrame.ScrollBox.initRow(lootRow); H.settle()
assert(not mark(lootRow, 901003) and not mark(lootRow, 901006))
controller.rollID = 86
GroupLootFrame_SetupItemDisplay(controller)
GamepadGroupLootRollFrame.ScrollBox.initRow(controller); H.settle()
assert(not mark(controller, 901004) and mark(controller, 901007).result.status == "empty")
active, time[86] = {84}, 0
event("CANCEL_LOOT_ROLL", 86)
assert(not mark(controller, 901007))

lootRow.slotIndex = 1
slots[1] = 901004
LootFrame.ScrollBox.initRow(lootRow); H.settle()
assert(mark(lootRow, 901004).result.delta == 2)
event("LOOT_SLOT_CLEARED", 1)
assert(not mark(lootRow, 901004))
LootFrame:Hide(); H.settle()
assert(not mark(lootRow, 901004))
''')

    def test_action_buttons_share_the_dispatched_startup_binding(self):
        self.run_lua(r'''
BigBiSListData.guide_index = {}
local bar = CreateFrame("Frame", nil, UIParent)
ActionButton1 = row(bar, 1, "ActionButton1")
ActionButton1.action = 25
local reads = 0
GetActionInfo = function(slot)
    assert(slot == 25)
    reads = reads + 1
    return "item", 901004
end
highlights:Initialize()
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
assert(reads == 0, "Action discovery used the login frame before saved badges could draw")
H.settle()
local offer = assert(highlights:GetDisplayOffer(ActionButton1, 901004, link(901004)), "Missing startup action binding")
assert(offer.kind == "actions" and offer.sourceId == 25 and offer.copy == "preview")
assert(reads > 0, "The dispatched binding never read the action")
''')

    def test_buyback_badge_tracks_guide_phase_and_rejects_provisional_evidence(self):
        self.run_lua(r'''
level = 60
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Protection", "PR")
addon:RefreshTooltipPlayerContext()
MerchantFrame = CreateFrame("Frame", nil, UIParent)
MerchantFrame.selectedTab, MERCHANT_ITEMS_PER_PAGE, BUYBACK_ITEMS_PER_PAGE = 2, 1, 1
local vendor = row(MerchantFrame, 1, "MerchantItem1ItemButton")
GetNumBuybackItems = function() return 1 end
GetBuybackItemLink = function() return link(901004) end
local published = rating.GetPublishedSituations
function rating:GetPublishedSituations(class, spec, phase, id, ...)
    if id == 901004 then return phase == "PR" and {cue = "build"} or nil end
    return published(self, class, spec, phase, id, ...)
end
highlights:Initialize(); H.settle()
assert(mark(vendor, 901004).situation == "build")
addon:SetSelection(nil, nil, "raid-1"); H.settle()
assert(not mark(vendor, 901004).situation, "Reused an earlier situation")
addon:SetSelection(nil, nil, "PR"); H.settle()
assert(mark(vendor, 901004).situation == "build")
BigBiSListData.runtime_indexes.discovery["901004"] = {"Fixture gear", "Head", "rare", true}
addon:SetSelection(nil, nil, "raid-1"); H.settle()
assert(not mark(vendor, 901004), "Provisional badge survived a phase transition")
''')

    def test_failed_buyback_reopens_and_provisional_discoveries_never_earn_badges(self):
        self.run_lua(r'''
MerchantFrame = CreateFrame("Frame", nil, UIParent)
MerchantFrame.selectedTab, MERCHANT_ITEMS_PER_PAGE, BUYBACK_ITEMS_PER_PAGE = 2, 1, 1
local vendor = row(MerchantFrame, 1, "MerchantItem1ItemButton")
local ready, requests = false, 0
C_MerchantFrame = {GetBuybackItemID = function() return 901004 end}
GetNumBuybackItems = function() return 1 end
GetBuybackItemLink = function() if ready then return link(901004) end end
C_Item.RequestLoadItemDataByID = function(id)
    if id == 901004 then requests = requests + 1 end
end
highlights:Initialize()
H.settle()
assert(requests == 1 and not mark(vendor, 901004), "Unresolved Buyback item must request its own link")
event("ITEM_DATA_LOAD_RESULT", 901004, false)
event("MERCHANT_UPDATE")
assert(requests == 1, "Failed Buyback request repeated on an unchanged binding")
MerchantFrame:Hide()
H.settle()
MerchantFrame:Show()
H.settle()
assert(requests == 2, "A failed Buyback request blocked a new visit")
ready = true
event("ITEM_DATA_LOAD_RESULT", 901004, true)
assert(mark(vendor, 901004), "Missing late Buyback badge")
local badge = assert(vendor:GetChildren())
MerchantFrame:Hide()
H.settle()
BigBiSListData.runtime_indexes.discovery["901004"] = {"Fixture gear", "Head", "rare", true}
MerchantFrame:Show()
H.settle()
assert(not badge:IsVisible() and not mark(vendor, 901004), "Provisional item regained its cached badge")
BigBiSListData.runtime_indexes.discovery["901004"][4] = false
MerchantFrame:Hide()
MerchantFrame:Show()
H.settle()
assert(mark(vendor, 901004), "Verified item lost its earned Buyback badge")
''')

    def test_purchases_trade_mail_crafting_and_late_bank_scores(self):
        self.run_lua(r'''
MerchantFrame = CreateFrame("Frame", nil, UIParent)
MerchantFrame.selectedTab, MERCHANT_ITEMS_PER_PAGE = 1, 1
local vendor = row(MerchantFrame, 1, "MerchantItem1ItemButton")
vendor.hasItem = true
local stock, marketLinks = 1, {link(901004), link(901003)}
C_MerchantFrame = {GetItemInfo = function() return {isPurchasable = true, numAvailable = stock, isUsable = true} end}
GetMerchantItemLink = function(index) return marketLinks[index] end
MerchantFrame_Update = function() end

AuctionHouseFrame = CreateFrame("Frame", nil, UIParent)
local page = CreateFrame("Frame", nil, AuctionHouseFrame)
AuctionHouseFrame.ItemBuyFrame = page
local auction = row(page, 1)
auction.rowData = {auctionID = 93, containsOwnerItem = false, itemLink = link(901004)}
page.ItemList = {ScrollBox = scrollBox({auction})}

TradeFrame = CreateFrame("Frame", nil, UIParent)
local incoming = row(TradeFrame, 1, "TradeRecipientItem1ItemButton")
local service = row(TradeFrame, 7, "TradeRecipientItem7ItemButton")
TRADE_ENCHANT_SLOT = 7
local tradeItem = 901004
GetTradeTargetItemLink = function(index)
    return index == 1 and link(tradeItem) or index == 7 and link(901004)
end
TradeFrame_UpdateTargetItem = function() end

OpenMailFrame = CreateFrame("Frame", nil, UIParent)
InboxFrame = {openMailID = 1}
local attachment = row(OpenMailFrame, 1)
OpenMailFrame.OpenMailAttachments = {attachment}
OpenMailFrame.Update = function() end
GetInboxItemLink = function(mail) return mail == 1 and link(901004) or nil end

ProfessionsFrame = CreateFrame("Frame", nil, UIParent)
local form = CreateFrame("Frame", nil, ProfessionsFrame)
ProfessionsFrame.CraftingPage = {SchematicForm = form}
form.OutputIcon = row(form, 1)
form.recipeSchematic = {}
form.transaction = {GetRecipeID = function() return 77 end, CreateCraftingReagentInfoTbl = function() return {} end}
form.UpdateOutputItem = function() end
local learned = true
C_TradeSkillUI = {GetRecipeInfo = function() return {learned = learned} end,
    GetRecipeOutputItemData = function() return {hyperlink = link(901004)} end}
highlights:Initialize()
H.settle()
for _, tile in ipairs({vendor, auction, incoming, attachment, form.OutputIcon}) do
    local recommendation = assert(mark(tile, 901004))
    assert(recommendation.result.delta == 2)
end
assert(mark(service, 901004), "Identifiable equipment in the enchant slot should earn a preview badge")

local oldOverlay = assert(vendor:GetChildren())
vendor.slotIndex = 2
assert(not mark(vendor, 901004), "silent vendor reassignment returned a stale tooltip")
MerchantFrame_Update()
assert(not oldOverlay:IsShown(), "old vendor art survived the host update")
for _ = 1, 3 do
    H.now = H.now + 1/60; H.tick()
    assert(not oldOverlay:IsShown(), "suspended work repainted a recycled vendor row")
end
vendor.slotIndex = 1
MerchantFrame_Update()
H.settle()

addon:GetAccountDB().profile.gearHighlights.vendor = false
highlights:ScheduleRefresh(); H.settle()
assert(not mark(vendor, 901004) and mark(auction, 901004))
addon:GetAccountDB().profile.gearHighlights.vendor = true
vendor.slotIndex = 2
MerchantFrame_Update(); H.settle()
assert(not mark(vendor, 901004) and not mark(vendor, 901003))
local vendorTip = showTip(vendor, link(901003))
assert(vendorTip:find("vs Best owned\n    Fixture gear 901002 (bags)\n    -1 points", 1, true) and not vendorTip:find("Equip now", 1, true))
vendor.slotIndex, MerchantFrame.selectedTab = 1, 2
MerchantFrame_Update(); H.settle()
assert(not mark(vendor, 901004))
MerchantFrame.selectedTab = 1
MerchantFrame_Update(); H.settle()
assert(mark(vendor, 901004))

auction.rowData = {auctionID = 95, containsOwnerItem = false, itemKey = {itemID = 901004}}
page.ItemList.ScrollBox.initRow(auction); H.settle()
assert(not mark(auction, 901004))
tradeItem, InboxFrame.openMailID, learned = 901003, 2, false
TradeFrame_UpdateTargetItem(1); OpenMailFrame:Update(); form:UpdateOutputItem(); H.settle()
assert(not mark(incoming, 901004) and not mark(incoming, 901003))
assert(not mark(attachment, 901004) and mark(form.OutputIcon, 901004),
    "The unopened recipe should still expose its equipment output")

local bank = addon:GetCharacterDB().bankCache
bank.scanned, bank.links = true, {link(901020)}
cold[901020] = true
ui:Invalidate("ownership", "cold-bank-test"); H.settle()
assert(not mark(vendor, 901004) and coldCallbacks[901020])
local context = rating:GetContext("Paladin", "Protection", "LEVELING", 47, ui:GetOwnedSnapshot())
local pending = rating:CompareTooltipItem(context, rating:GetTooltipItem(901004, link(901004)), false, nil, true)
assert(pending.delta == nil and pending.status == "loading")
local neck = rating:CompareTooltipItem(context, rating:GetTooltipItem(901007, link(901007)), false, nil, true)
assert(neck.delta == 8)
cold[901020] = nil
coldCallbacks[901020](); H.settle()
assert(not mark(vendor, 901004))
context = rating:GetContext("Paladin", "Protection", "LEVELING", 47, ui:GetOwnedSnapshot())
local resolved = rating:CompareTooltipItem(context, rating:GetTooltipItem(901004, link(901004)), false, nil, true)
assert(resolved.delta == -3 and resolved.bank)
''')
