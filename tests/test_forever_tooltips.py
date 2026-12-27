import os
import subprocess
import unittest

from tests.test_addon_runtime_lua import find_lua51
from tools.project import ADDON_DIR


FIXTURE = r'''
local H = dofile("tests/lua_ui_harness.lua")
local postItem
Enum = {TooltipDataType = {Item = 0}, BankType = {Character = 0, Account = 2}}
TooltipDataProcessor = {AddTooltipPostCall = function(kind, callback)
    assert(kind == Enum.TooltipDataType.Item)
    postItem = callback
end}
if fullCatalog then GetBuildInfo = function() return "Forever", "71037" end end
local ui = H.load("forever", fullCatalog)
if not fullCatalog then
    -- This fixture supplies its own one-stat profiles below. Production purpose
    -- models are exercised by full-catalog and explicit purpose replays.
    for _, p in pairs(BigBiSListData.character_scoring.profiles) do
        for _, scenario in pairs(p.scenarios) do scenario.purpose_models = nil end
    end
end
-- These fixtures check the expanded calculations and their native comparison basis.
BigBiSList:GetAccountDB().profile.tooltips.compact = false
local addon, rating = BigBiSList, BigBiSList.ForeverGearRating
local level, group, detected = 47, 1, "Protection"
UnitLevel = function() return level end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human" end
GetNumSpecGroups = function() return 2 end
C_SpecializationInfo = {GetActiveSpecGroup = function() return group end}
addon.DetectPlayerSpec = function() return detected end

local rows = {}
local function gear(id, name, slot, points, maximum, required, weapon)
    rows[tostring(id)] = {id, name, slot, required or 1, {stamina = points}, maximum, weapon}
end
gear(900001, "Stronger ring", "Ring", 8)
gear(900002, "Blood Ritual Ring", "Ring", 4)
gear(900003, "Bag ring", "Ring", 9)
gear(900004, "Bank ring", "Ring", 14)
gear(900005, "Future ring", "Ring", 100, nil, 55)
gear(900006, "Unique ring", "Ring", 11, 1)
gear(900007, "Worn sword", "One Hand", 8, nil, nil, "Sword")
gear(900008, "Worn off hand", "Off Hand", 5)
gear(900009, "Great sword", "Two Hand", 12, nil, nil, "Sword")
gear(900010, "Small sword", "One Hand", 6, nil, nil, "Sword")
gear(900011, "Off-hand weapon", "Off Hand", 5, nil, nil, "Sword")
gear(900012, "Empty-slot charm", "Trinket", 6)
gear(900013, "Lower ring", "Ring", 2)
local weights = {stamina = 1}
local slots = {"Ring", "Trinket", "Main Hand", "Off Hand", "Two Hand"}
local profile = {
    leveling = {slots = slots, weights = {{1, 59, weights}}, dual_wield_level = 20},
    pre_raid = {slots = slots, weights = weights, dual_wield = true,
        weapon_types = {"Sword"}, two_hand_weapon_types = {"Sword"}},
}
if not fullCatalog then BigBiSListData.stat_rank = {
    version = "forever-stat-ranks-1",
    profiles = {["Paladin/Protection"] = profile, ["Paladin/Retribution"] = profile, ["Paladin/Holy"] = profile},
    common_slots = slots,
    equipment = {Paladin = {weapon_types = {"Sword"}, two_hand_weapon_types = {"Sword"}}},
    item_fields = {"id", "name", "slot", "level", "stats", "max_equipped", "weapon_subtype"},
    items = rows,
} end
local colors = {
    [0] = {157, 157, 157}, {255, 255, 255}, {30, 255, 0}, {0, 112, 221}, {163, 53, 238}, {255, 128, 0},
}
GetItemQualityColor = function(quality)
    local color = colors[quality or 1]
    return color[1]/255, color[2]/255, color[3]/255
end

local function itemId(value)
    return tonumber(value) or tonumber(tostring(value):match("item:(%d+)"))
end
local function text(tooltip)
    return H.tooltipText(tooltip)
end
local function includes(tooltip, expected)
    assert(text(tooltip):find(expected, 1, true), "Expected " .. expected .. " in:\n" .. text(tooltip))
end
local function excludes(tooltip, unexpected)
    assert(not text(tooltip):find(unexpected, 1, true), "Unexpected " .. unexpected .. " in:\n" .. text(tooltip))
end
local function oneSection(tooltip)
    local _, count = text(tooltip):gsub("Big BiS List", "")
    assert(count == 1, text(tooltip))
end
local owner = CreateFrame("Button", nil, UIParent)
local nativeRequirements = {}
local function showNative(tooltip, link, getter, args, refresh)
    if not refresh then tooltip:Hide() end
    tooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if refresh then tooltip:GetScript("OnTooltipCleared")(tooltip) end
    tooltip.rowColors, tooltip.purposeColors = {}, {}
    tooltip.nativeData = {id = itemId(link), hyperlink = link}
    tooltip.nativeInfo = {getterName = getter or "GetHyperlink", getterArgs = args or {link}}
    tooltip.hyperlink = nil
    tooltip.lines = {"Native name", "Native enchant", "Native source"}
    local requirement = nativeRequirements[itemId(link)]
    if requirement then
        tooltip.lines[#tooltip.lines + 1] = requirement
        tooltip.nativeData.lines = {{leftText = requirement}}
    end
    tooltip:Show()
    postItem(tooltip, tooltip.nativeData)
    postItem(tooltip, tooltip.nativeData)
end
for _, tooltip in ipairs({GameTooltip, ItemRefTooltip}) do
    local addDoubleLine = tooltip.AddDoubleLine
    tooltip.AddDoubleLine = function(self, left, right, r,g,b, rr,rg,rb)
        self.purposeColors = self.purposeColors or {}
        self.purposeColors[left] = {rr,rg,rb}
        addDoubleLine(self, left, right, r,g,b,rr,rg,rb)
    end
    local addLine = tooltip.AddLine
    tooltip.AddLine = function(self, line, ...)
        self.rowColors = self.rowColors or {}
        self.rowColors[line] = {...}
        addLine(self, line, ...)
    end
    tooltip.GetPrimaryTooltipInfo = function(self) return self.nativeInfo end
    tooltip.GetPrimaryTooltipData = function(self) return self.nativeData end
    tooltip.RefreshData = function(self)
        self.rebuilds = (self.rebuilds or 0) + 1
        showNative(self, self.nativeData.hyperlink, self.nativeInfo.getterName, self.nativeInfo.getterArgs, true)
    end
end
'''


class ForeverTooltipTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.lua = find_lua51()
        if not cls.lua:
            raise RuntimeError("Tooltip regression checks require Lua 5.1")

    def lua_run(self, code, *, full_catalog=False):
        if not self.lua:
            self.skipTest("Lua 5.1 is unavailable")
        process = subprocess.run(
            [self.lua, "-"], cwd=ADDON_DIR, encoding="utf-8", capture_output=True, timeout=90,
            input=('local fullCatalog = true\n' if full_catalog else '') + FIXTURE + code
                  + '\nassert(#H.errors == 0, table.concat(H.errors, "\\n"))\n',
        )
        self.assertEqual(process.returncode, 0, process.stderr or process.stdout)

    def test_two_hand_swap_and_deathbone_visible_in_both_hosts(self):
        for host in ("native", "baganator"):
            for spec in ("Retribution", "Protection"):
                with self.subTest(host=host, spec=spec):
                    self.run_hand_case(host, spec)

    def test_wrong_partner_source_and_hidden_glyph_are_detected(self):
        for fault, message in (("partner", "Wrong equipped action partner"),
                               ("source", "Lost the verified group drop"),
                               ("paint", "Badge backing or glyph is hidden")):
            with self.subTest(fault=fault):
                self.run_hand_case("native", "Protection", fault, message)

    def run_hand_case(self, host, spec, fault="", expected=None):
        root = os.environ.get("BBL_FOREVER_RUNTIME_ROOT") or "."
        result = subprocess.run(
            [self.lua, "tests/replay_forever_hands.lua", root, host, "71619", spec, fault],
            cwd=ADDON_DIR, capture_output=True, encoding="utf-8", timeout=120)
        if expected:
            self.assertNotEqual(result.returncode, 0, fault)
            self.assertIn(expected, result.stderr)
        else:
            self.assertEqual(result.returncode, 0, result.stderr or result.stdout)
            self.assertEqual(result.stdout.count("settled\t"), 3)

    def test_external_guide_phase_follows_selection_without_changing_personal_inputs(self):
        self.lua_run(r'''
level = 60
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Protection", "PR", "By Slot")
addon:RefreshTooltipPlayerContext()
local profile = BigBiSListData.published_gear.profiles.Paladin.Protection
local function claim(label)
    return {Ring = {{identity = "272409", item = 272409, slot = "Ring", kind = "ranked",
        order = 1, guide_rank = label}}}
end
profile.PR, profile["raid-1"] = claim("Earlier pick"), nil
local function check(tooltip, expected, excluded)
    oneSection(tooltip)
    includes(tooltip, "vs Best owned")
    if expected then includes(tooltip, expected) end
    excludes(tooltip, excluded)
    assert(addon:GetTooltipPlayerContext().phase == "PR", "Changed numerical model")
end
showNative(GameTooltip, "item:272409"); H.settle()
check(GameTooltip, "Earlier pick", "Tier pick")
addon:SetSelection(nil, nil, "raid-1"); H.settle()
check(GameTooltip, nil, "Earlier pick")
excludes(GameTooltip, "Guide rank")
showNative(ItemRefTooltip, "item:272409"); H.settle()
check(ItemRefTooltip, nil, "Earlier pick")
-- The approved raid guide is stored separately from the legacy Pre-Raid table.
local page = addon:GetRaidPage("Paladin", "Protection", "Wowhead")
local exact = assert(addon:RaidGuideClaims("Paladin","Protection","Wowhead")["272409"])[1]
assert(exact.grade == "BIS" and exact.kind == "ranked")
-- Keep the raw publisher grade above and verify its normalized player-facing spelling separately.
local publishedLabel = "Wowhead · #"..exact.order.." · BiS · Acquisition unconfirmed"
includes(ItemRefTooltip, "75 Tarnished Undermine Real")
includes(ItemRefTooltip, "Vendor unconfirmed")
excludes(ItemRefTooltip, "Wowhead · BIS ·")
for _, phase in ipairs({"PR", "raid-1", "PR"}) do
    addon:SetSelection(nil, nil, phase); H.settle()
    for _, tooltip in ipairs({GameTooltip, ItemRefTooltip}) do
        check(tooltip, phase == "PR" and "Earlier pick" or publishedLabel,
            phase == "PR" and publishedLabel or "Earlier pick")
    end
end
BigBiSListData.runtime_indexes.discovery["272409"] = {"Ring of Awareness", "Ring", "rare", true}
addon:SetSelection(nil, nil, "raid-1"); H.settle()
check(GameTooltip, "Provisional", "Earlier pick")
includes(GameTooltip, publishedLabel)
excludes(GameTooltip, "Guide rank")
local ui = addon.UI
ui:ChooseRaidGuide("Method"); H.settle()
for _, tooltip in ipairs({GameTooltip, ItemRefTooltip}) do
    check(tooltip, nil, publishedLabel)
end
ui:ChooseRaidGuide("Wowhead"); H.settle()
for _, tooltip in ipairs({GameTooltip, ItemRefTooltip}) do
    check(tooltip, publishedLabel, "Earlier pick")
end
''', full_catalog=True)

    def test_alt_names_the_displaced_ring_without_wide_columns(self):
        self.lua_run(r'''
addon:GetAccountDB().profile.tooltips.compact = true
H.equipped[11], H.equipped[12] = 900001, 900002
addon:RefreshTooltipPlayerContext()
showNative(GameTooltip, "item:900003"); H.settle()
includes(GameTooltip, "  Damage upgrade")
excludes(GameTooltip, "Blood Ritual Ring")
excludes(GameTooltip, "points")
H.modifiers.alt = true
showNative(GameTooltip, "item:900003"); H.settle()
includes(GameTooltip, "Blood Ritual Ring")
includes(GameTooltip, "Stronger ring")
''')

    def test_alt_names_both_displaced_weapons(self):
        self.lua_run(r'''
addon:GetAccountDB().profile.tooltips.compact = true
rows["900009"][5].stamina = 20
H.equipped[16],H.equipped[17] = 900007,900008
addon:RefreshTooltipPlayerContext()
showNative(GameTooltip,"item:900009"); H.settle()
includes(GameTooltip,"Damage upgrade")
excludes(GameTooltip,"Worn sword")
excludes(GameTooltip,"points")
H.modifiers.alt = true
showNative(GameTooltip,"item:900009"); H.settle()
includes(GameTooltip,"Worn sword\n    Worn off hand")
''')

    def test_native_percentages_take_precedence_over_raw_rating(self):
        self.lua_run(r'''
C_Item = {
    GetItemInfo = function() return "Exact ring", nil, nil, nil, 30 end,
    GetItemInfoInstant = function() return nil,nil,nil,"INVTYPE_FINGER",nil,4,0 end,
    GetItemStats = function()
        return {ITEM_MOD_CRIT_RATING_SHORT=14, ITEM_MOD_HIT_RANGED_RATING_SHORT=10,
            ITEM_MOD_HIT_SPELL_RATING_SHORT=20}
    end,
}
C_TooltipInfo = {GetHyperlink = function()
    return {lines={{leftText="Equip: Improves your chance to get a critical strike by 1.25%."},
        {leftText="Equip: Increases your chance to hit with ranged attacks by 1.5%."}}}
end}
local exact = assert(rating:ReadNative(999991, "999991", "item:999991"))
assert(exact.stats.crit_percent == 1.25 and not exact.stats.crit_rating)
assert(exact.stats.ranged_hit_percent == 1.5 and not exact.stats.ranged_hit_rating)
assert(exact.stats.spell_hit_percent == 2, "The unrelated spell channel lost its rating fallback")
''')

    def test_recommendation_section_coalesces_changes_and_ignores_duplicate_notifications(self):
        self.lua_run(r'''
H.settle()
local widgets, tip = addon.Widgets, GameTooltip
local function lines(text) local out=widgets:TooltipPresentation(); out:AddLine(text); return out.lines end
tip:SetOwner(owner); tip:SetSize(250,180); tip:SetPoint("TOPLEFT",UIParent,"TOPLEFT",400,-120); tip:Show()
widgets:SetTooltipSection(tip,lines("Initial"),"initial",false,"hover")
local first, valid = H.now, true
local function current() return valid end
local top, left = tip.__bigBisSection:GetTop(), tip.__bigBisSection:GetLeft()
H.now=first+.1; widgets:QueueTooltipSection(tip,lines("Intermediate"),"intermediate",false,"hover",current)
H.now=first+.25; widgets:QueueTooltipSection(tip,lines("Latest"),"latest",false,"hover",current)
for i=1,4 do
    H.now=first+.25+i*.1
    widgets:QueueTooltipSection(tip,lines("Latest"),"latest",false,"hover",current); H.tick()
    assert(H.tooltipText(tip)=="Latest", "Completed advice missed the first available frame")
end
H.now=first+.81; H.tick()
assert(H.tooltipText(tip)=="Latest", "Duplicate events postponed publication")
assert(tip.__bigBisSection:GetTop()==top and tip.__bigBisSection:GetLeft()==left)
H.expectBounded(tip.__bigBisSection, UIParent, "recommendation section")
widgets:QueueTooltipSection(tip,lines("Old hover"),"old",false,"hover",current)
valid=false; H.settle()
assert(H.tooltipText(tip)=="Latest", "A stale completion changed the hover")
widgets:QueueTooltipSection(tip,lines("Never shown"),"late",false,"hover",function() return true end)
widgets:SetTooltipSection(tip,lines("Alt details"),"alt",true,"hover")
H.settle(); assert(H.tooltipText(tip)=="Alt details", "An automatic refresh overrode Alt")
assert(not tip.__bigBisSectionRefresh)
widgets:QueueTooltipSection(tip,lines("Failure"),"failure",true,"hover",function() error("fixture validity failure") end)
H.settle()
assert(not tip.__bigBisSectionRefresh and #H.errors==1, "A failed validity callback stranded publication")
H.errors={}
widgets:QueueTooltipSection(tip,lines("Recovered"),"recovered",true,"hover",function() return true end)
H.settle(); assert(H.tooltipText(tip)=="Recovered" and not tip.__bigBisSectionRefresh)
''')

    def test_native_owner_refreshes_reuse_the_finished_hover_and_unrelated_items_do_nothing(self):
        self.lua_run(r'''
addon:GetAccountDB().profile.tooltips.compact = true
addon:GetCharacterDB().tooltipTalentSpecs[2] = "Retribution"
H.equipped[11],H.equipped[12] = 900001,900002
addon:RefreshTooltipPlayerContext()
showNative(GameTooltip,"item:900003"); H.settle()
local ready=GameTooltip.__bigBisListState
local shown=text(GameTooltip)
local compare,calls=rating.CompareTooltipItem,0
function rating:CompareTooltipItem(...) calls=calls+1; return compare(self,...) end
for i=1,20 do showNative(GameTooltip,"item:900003",nil,nil,true); H.settle() end
assert(GameTooltip.__bigBisListState==ready and calls==0, "Native refresh restarted a completed hover")
assert(text(GameTooltip)==shown)
for i=1,20 do addon:ScheduleItemTooltipRefresh(900004); H.settle() end
assert(calls==0 and not GameTooltip.__bigBisSectionRefresh, "An unrelated item refreshed this hover")
addon:ScheduleItemTooltipRefresh(900003); H.settle()
assert(calls==0 and text(GameTooltip)==shown and not GameTooltip.__bigBisSectionRefresh,
    "A matching item event must reuse the resolved comparison while its inputs are unchanged")
assert((GameTooltip.rebuilds or 0)==0)
GameTooltip:Hide()
assert(not GameTooltip.__bigBisListState and not GameTooltip.__bigBisSection:IsShown())
''')

    def test_compact_rehover_in_busy_frame_keeps_the_current_native_section(self):
        self.lua_run(r'''
addon:GetAccountDB().profile.tooltips.compact = true
H.equipped[11], H.equipped[12] = 900001, 900002
addon:RefreshTooltipPlayerContext()
showNative(GameTooltip, "item:900003"); H.settle()
local ready = GameTooltip.__bigBisListState
local expected = assert(ready.normalAdvice).signature
local spent = rating.GetFrameSpent
function rating:GetFrameSpent() return self:GetFrameBudget() - .08 end
showNative(GameTooltip, "item:900004")
showNative(GameTooltip, "item:900003")
rating.GetFrameSpent = spent
local plain = GameTooltip.__bigBisTextSection
assert(plain and plain.signature == expected and plain.identity == ready.sectionKey, "Busy rehover relaid out a styled section")
oneSection(GameTooltip)
includes(GameTooltip, "Native enchant")
H.settle()
oneSection(GameTooltip)
assert(GameTooltip.__bigBisListState == ready and ready.normalAdvice.signature == expected)
showNative(GameTooltip, "item:900004"); H.settle()
assert(GameTooltip.__bigBisListState.itemId == 900004)
oneSection(GameTooltip)
''')

    def test_same_link_bag_replacement_waits_for_its_physical_copy(self):
        self.lua_run(r'''
local guid = "first-copy"
ui.GetStorageItemGUID = function(_, bag, slot) if bag == 0 and slot == 1 then return guid end end
ItemLocation = {CreateFromBagAndSlot = function(_, bag, slot) return {bag=bag, slot=slot} end}
C_Item = {GetItemGUID = function(slot) return ui:GetStorageItemGUID(slot.bag, slot.slot) end}
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end,
    GetContainerItemID = function() return 900003 end,
    GetContainerItemLink = function() return "item:900003" end,
}
H.equipped[11], H.equipped[12] = 900001, 900002
local tip = GameTooltip
showNative(tip, "item:900003", "GetBagItem", {0, 1}); H.settle()
includes(tip, "Damage best owned")
local state = tip.__bigBisListState
guid = "second-copy"
showNative(tip, "item:900003", "GetBagItem", {0, 1}, true); H.settle()
assert(tip.__bigBisListState ~= state)
includes(tip, "Assessment loading"); excludes(tip, "Damage loading"); excludes(tip, "best owned")
ui:Invalidate("ownership", "new physical ring")
addon:ScheduleItemTooltipRefresh(); H.settle()
includes(tip, "Damage best owned"); excludes(tip, "Assessment loading")
''')

    def test_short_inventory_checks_do_not_flash_updating_on_a_settled_hover(self):
        self.lua_run(r'''
addon:GetAccountDB().profile.tooltips.compact=true
H.equipped[11],H.equipped[12]=900001,900002
addon:RefreshTooltipPlayerContext()
showNative(GameTooltip,"item:900003"); H.settle()
local initial=text(GameTooltip)
local widgets, paints=addon.Widgets,0
local paint=widgets.SetTooltipSection
function widgets:SetTooltipSection(tooltip,lines,signature,...)
    if tooltip.__bigBisSection and tooltip.__bigBisSection.signature~=signature then paints=paints+1 end
    return paint(self,tooltip,lines,signature,...)
end
ui:MarkOwnershipUpdating()
showNative(GameTooltip,"item:900003",nil,nil,true) -- Native bag owners may refresh during the scan.
H.now=H.now+1/60; H.tick()
showNative(GameTooltip,"item:900003",nil,nil,true)
ui.ownershipUpdating=nil; ui:RestoreOwnershipAdvice(); H.settle()
assert(paints==0 and text(GameTooltip)==initial, "A short unchanged scan flashed Updating")
ui:MarkOwnershipUpdating(); H.settle()
includes(GameTooltip,"Updating"); assert(paints==1)
ui.ownershipUpdating=nil; ui:RestoreOwnershipAdvice(); H.settle()
assert(text(GameTooltip)==initial and paints==2)
''')

    def test_tooltip_checkpoints_wait_for_room_in_the_shared_frame(self):
        self.lua_run(r'''
H.settle()
local clock, open, combat = 0, false, false
debugprofilestop = function() return clock end
InCombatLockdown = function() return combat end
ui.IsWindowRequested = function() return open end
local stats = ui:GetPerformanceStats()
local function frame(spent)
    H.now = H.now + 1/60
    stats.timingFrame, stats.frameTime = H.now, spent
    H.tick()
    assert(stats.frameTime <= rating:GetFrameBudget() + .0001, "Tooltip exceeded the shared frame budget")
end
for _, mode in ipairs({"closed", "combat", "open"}) do
    open, combat = mode ~= "closed", mode == "combat"
    local completed = 0
    addon.Widgets:QueueTooltipWork(function(checkpoint)
        for _ = 1, 23 do
            checkpoint(.11)
            clock, completed = clock + .10, completed + 1
        end
    end, function() return true end)
    local budget = rating:GetFrameBudget()
    frame(budget - .04)
    frame(budget - .04)
    assert(completed == 0, "A resumed step bypassed the remaining portion of the frame")
    frame(.15)
    assert(completed > (open and not combat and 5 or 0), "Available slices did not advance the hover")
    for _ = 1, 20 do frame(0) end
    assert(completed == 23 and not rating.workScheduled)
end
''')

    def test_row_explanation_completion_cannot_update_a_recycled_exact_variant(self):
        self.lua_run(r'''
local data={item_id=900003,item_link="item:900003:1",stat_identity="900003:1"}
owner.detailData=data
GameTooltip:SetOwner(owner); GameTooltip:Show()
ui.GetLevelingGearView=function() return {swap={delta=5,replacements={{name="Blood Ritual Ring"}}}} end
rating.SwapExplanationPending=function() return true end
local current,complete
rating.QueueSwapExplanation=function(_,_,_,isCurrent,onReady) current,complete=isCurrent,onReady end
ui:AddLevelingGearTooltip(GameTooltip,data,"leveling",false)
assert(current() and complete)
local shown=text(GameTooltip)
owner.detailData={item_id=900003,item_link="item:900003:2",stat_identity="900003:2"}
assert(not current(), "The old exact variant remained eligible for publication")
addon.Widgets:RefreshTooltipSection(GameTooltip)
H.settle(); assert(text(GameTooltip)==shown and not GameTooltip.__bigBisSectionRefresh)
''')

    def test_embedded_section_stays_inside_native_border_on_shift(self):
        self.lua_run(r'''
addon:GetAccountDB().profile.tooltips.compact=true
H.equipped[11],H.equipped[12]=900001,900002
addon:RefreshTooltipPlayerContext()
GameTooltip:SetSize(240,650); GameTooltip:SetPoint("TOPLEFT",UIParent,"TOPLEFT",1400,-180)
showNative(GameTooltip,"item:900003"); H.settle()
local left,top=GameTooltip:GetLeft(),GameTooltip:GetTop()
ShoppingTooltip1=CreateFrame("Frame",nil,UIParent)
ShoppingTooltip2=CreateFrame("Frame",nil,UIParent)
for i,comparison in ipairs({ShoppingTooltip1,ShoppingTooltip2}) do
    comparison:SetSize(300,650); comparison:SetPoint("TOPLEFT",UIParent,"TOPLEFT",1400-i*300,-180)
    comparison:Show()
end
H.fireEvent("MODIFIER_STATE_CHANGED","LSHIFT",1); H.settle()
local section=GameTooltip.__bigBisSection
H.expectBounded(section,GameTooltip,"Advice must remain inside the owning tooltip")
assert(section:GetLeft()>ShoppingTooltip1:GetRight(), "Advice covers an equipped comparison")
assert(GameTooltip:GetLeft()==left and GameTooltip:GetTop()==top and (GameTooltip.rebuilds or 0)==0)
H.expectBounded(section,UIParent,"section beside ring comparisons")
''')

    def test_background_tooltip_completion_never_rebuilds_native_content_or_anchor(self):
        self.lua_run(r'''
addon:GetAccountDB().profile.tooltips.compact = true
addon:GetCharacterDB().tooltipTalentSpecs[2] = "Retribution"
H.equipped[11], H.equipped[12] = 900001, 900002
addon:RefreshTooltipPlayerContext(); ui:GetOwnedSnapshot()
local elapsed, compare = 0, rating.CompareTooltipItem
debugprofilestop = function() return H.now * 1000 + elapsed end
function rating:CompareTooltipItem(context, ...)
    local result = compare(self, context, ...)
    if context.spec == "Protection" then elapsed = elapsed + 2 end
    return result
end
local tip = GameTooltip
tip:SetSize(240, 150); tip:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 350, -150)
showNative(tip, "item:900003")
local left, top = tip:GetLeft(), tip:GetTop()
local ownerWrites, native = 0, table.concat({tip.lines[1],tip.lines[2],tip.lines[3]}, "\n")
local setOwner = tip.SetOwner
tip.SetOwner = function(self, ...) ownerWrites = ownerWrites + 1; return setOwner(self, ...) end
H.settle()
includes(tip, "Retribution")
assert((tip.rebuilds or 0) == 0 and ownerWrites == 0, "Async advice rebuilt the native tooltip")
assert(tip:GetLeft() == left and tip:GetTop() == top)
assert(table.concat({tip.lines[1],tip.lines[2],tip.lines[3]}, "\n") == native, "Async advice changed native item lines")
for i=1,20 do addon:ScheduleItemTooltipRefresh(); H.settle() end
assert((tip.rebuilds or 0) == 0 and ownerWrites == 0)
''')

    def test_compact_native_hover_names_each_spec_once_and_alt_adds_the_evidence(self):
        self.lua_run(r'''
addon:GetAccountDB().profile.tooltips.compact = true
addon:GetCharacterDB().tooltipTalentSpecs[2] = "Retribution"
H.equipped[11], H.equipped[12] = 900001, 900002
addon:RefreshTooltipPlayerContext()
local tip = GameTooltip
local explain, calls = rating.GetSwapExplanation, 0
function rating:GetSwapExplanation(...) calls = calls + 1; return explain(self, ...) end
showNative(tip, "item:900003"); H.settle()
includes(tip, "Protection\n  Damage upgrade")
local _, count = text(tip):gsub("Protection", "")
assert(count == 1 and calls > 0, text(tip))
local prepared = calls
local other = assert(text(tip):find("Retribution", 1, true), text(tip))
assert(text(tip):find("Protection", 1, true) < other)
excludes(tip, "points vs")
local frame = addon.tooltipModifierFrame
H.modifiers.alt = true
frame:GetScript("OnEvent")(frame, "MODIFIER_STATE_CHANGED", "LALT", 1); H.settle()
includes(tip, "Blood Ritual Ring\n    +5 points")
H.modifiers.alt = false
frame:GetScript("OnEvent")(frame, "MODIFIER_STATE_CHANGED", "LALT", 0)
assert(calls == prepared, "Alt rebuilt settled explanations")
includes(tip, "Protection\n  Damage upgrade")
excludes(tip, "points vs")

-- An item inside the Guide uses the same spec verdicts, including the Alt evidence.
ui.frame = CreateFrame("Frame", nil, UIParent)
ui:GetSelection().class = "Paladin"
owner:SetParent(ui.frame)
showNative(tip, "item:900003"); H.settle()
local ordinary = text(tip)
includes(tip, "Protection\n  Damage upgrade")
assert(ui:AddLevelingGearTooltip(tip, {item_id=900003}, "leveling", true) and text(tip) == ordinary)
H.modifiers.alt = true
frame:GetScript("OnEvent")(frame, "MODIFIER_STATE_CHANGED", "LALT", 1); H.settle()
includes(tip, "Blood Ritual Ring\n    +5 points")
''')

    def test_cold_secondary_spec_finishes_only_on_the_same_hover(self):
        self.lua_run(r'''
H.equipped[11], H.equipped[12] = 900001, 900002
addon:GetAccountDB().profile.tooltips.compact = true
addon:GetCharacterDB().tooltipTalentSpecs[2] = "Retribution"
addon:RefreshTooltipPlayerContext()
ui:GetOwnedSnapshot()
local compare, comparisons = rating.CompareTooltipItem, 0
function rating:CompareTooltipItem(context, ...)
    assert(coroutine.running(), "The first spec ran in the native tooltip callback")
    comparisons = comparisons + 1
    return compare(self, context, ...)
end
local tip = GameTooltip
local function binding() return {itemID=900003, itemLink="item:900003", guid="same-copy"} end
owner.BGR = binding()
showNative(tip, "item:900003")
assert(comparisons == 0)
includes(tip, "Native name"); excludes(tip, "Protection")
local first = assert(tip.__bigBisListState.job)
owner.BGR = binding()
showNative(tip, "item:900003", nil, nil, true)
assert(tip.__bigBisListState.job == first, "Double clear replaced in-flight work")
H.settle()
includes(tip, "Protection\n  Damage upgrade"); includes(tip, "Retribution"); oneSection(tip)
owner.BGR = nil
showNative(tip, "item:900005")
local obsolete = assert(tip.__bigBisListState.job)
showNative(tip, "item:900004")
assert(obsolete.cancelled, "Moving the hover left obsolete work alive")
H.settle()
assert(tip.__bigBisListState.itemId == 900004)
includes(tip, "Retribution"); oneSection(tip)
''')

    def test_retribution_ring_advice_at_58_59_and_60(self):
        self.lua_run(r'''
local combat = addon.ForeverScoring
local magni = assert(rating:GetTooltipItem(12548, "item:12548"))
local signet = assert(rating:GetTooltipItem(20505, "item:20505"))
detected = "Retribution"
UnitRace = function() return "Human", "Human", 1 end
H.equipped[11], H.equipped[12] = 12548, 17713
local function byId(advisory, id)
    for _, projection in ipairs(advisory) do
        if projection.id == id then return projection.result end
    end
end
local function close(points, expected)
    assert(math.abs(points - expected) < .001, tostring(points) .. " vs " .. expected)
end
for _, useTalents in ipairs({false, true}) do
    if useTalents then H.usePaladinReferenceTalents("Retribution") end
    for _, current in ipairs({58, 59, 60}) do
        level = current
        combat:Invalidate()
        addon:RefreshTooltipPlayerContext()
        local phase = current < 60 and "LEVELING" or "PR"
        local owned = {equippedSlots = {Finger0 = {item_id=12548, item_link="item:12548"},
            Finger1 = {item_id=17713, item_link="item:17713"}}, gearStatLinks = {}}
        local context = assert(rating:GetContext("Paladin", detected, phase, current, owned))
        local active = rating:WithCharacterBuild(context, useTalents)
        if useTalents then assert(active.activeBuild, "verified Ret talents were not acquired") end
        local projected = rating:GetAdvisoryContexts(context, useTalents, nil, current < 60)
        local solo = assert(projected.solo)
        assert(solo.level == current and solo.referenceScenario.enemy_level_delta == 0)
        assert(not solo.referenceScenario.intellect_crit and not solo.referenceScenario.unbounded_attack_tradeoffs)
        local primary = rating:GetPurposeContexts(active)[1]
        assert(primary.purpose.label == (current < 60 and "Damage" or "Pre-Raid"))
        local function points(view, candidate)
            local build = view.activeBuild
            return combat.ScoreLoadout({[11]=combat:ReferenceItem(candidate.facts, candidate.facts.stats)}, view.weights,
                build and build.profile.operations or {}, build and build.ranks or {},
                view.referenceScenario, view.raceId, view.level)
        end
        local function advantage(view) return points(view, magni) - points(view, signet) end
        local difference = advantage(primary)
        if current < 60 then
            assert(primary.referenceScenario.enemy_level_delta == 2)
            close(primary.weights.intellect, 0)
            local spellCritPerIntellect = current == 58 and .0172 or .0170
            local intDifference = (magni.facts.stats.intellect or 0) - (signet.facts.stats.intellect or 0)
            local scaledIntellect = intDifference * (useTalents and 1.1 or 1)
            local champion = useTalents and scaledIntellect * .6 * .65 or 0
            local expected = 3.1 + champion + scaledIntellect * spellCritPerIntellect * .3 * 7
            close(difference, expected)
            if useTalents then
                assert(difference < 0, "Champion of the Light and derived spell crit should favor the Signet")
            else
                close(rating:GetUnfilteredReferenceEntry(context, magni.facts, "Ring").score
                    - rating:GetUnfilteredReferenceEntry(context, signet.facts, "Ring").score, expected)
            end
            assert(advantage(rating:GetPurposeContexts(projected.pr)[1]) > 0)
        else assert(difference > 0) end
        if not useTalents then assert(advantage(solo) < 0 and advantage(solo) > -1) end
        local holy = assert(rating:GetContext("Paladin", "Holy", phase, current, owned))
        assert(advantage(rating:GetPurposeContexts(holy)[1]) < 0, "Signet lost its Holy value")
        local results = rating:GetAdvisoryComparisons(context, signet, {live=useTalents, extraCopy=true})
        assert(byId(results, "solo"))
        assert((byId(results, "pre_raid") ~= nil) == (current < 60))
    end
end
level = 58
combat:Invalidate()
local owned = {equippedSlots = {Finger0 = {item_id=12548, item_link="item:12548"}}}
local prot = assert(rating:GetContext("Paladin", "Protection", "LEVELING", level, owned))
local compared = rating:CompareTooltipItem(prot, signet, true, nil, true, { physical="Finger0", quest=true })
assert(compared.purposes[2].result.attackUncertainty == "Threat crit unmodeled")
local ret = assert(rating:GetContext("Paladin", detected, "LEVELING", level, owned))
local typed = {facts = {}, item_link = magni.item_link, entry = magni.entry, key = magni.key}
for field, value in pairs(magni.facts) do typed.facts[field] = value end
typed.facts.stats = {crit_percent=1, ranged_hit_percent=1, stamina=8, strength=7}
local swap = rating:CompareTooltipItem(ret, typed, true, nil, true, { physical="Finger0", quest=true })
assert(swap.conditional and swap.attackUncertainty == "Ranged hit unmodeled")
assert(#H.errors == 0, table.concat(H.errors, "\n"))
''', full_catalog=True)

    def test_level_60_projection_reuses_the_hover_and_rejects_a_recycled_binding(self):
        self.lua_run(r'''
level = 58
local widgets = addon.Widgets
addon:GetAccountDB().profile.tooltips.compact = true
H.equipped[11], H.equipped[12] = 900001, 900002
addon:RefreshTooltipPlayerContext()
local compare, deferred = rating.GetAdvisoryComparisons
function rating:GetAdvisoryComparisons(context, candidate, scope)
    assert(coroutine.running(), "preview ran in the native tooltip call")
    if candidate.entry.item_id ~= 900003 then return compare(self, context, candidate, scope) end
    deferred = true
    coroutine.yield()
    return {{id="pre_raid", label="Pre-Raid at 60 (est.)", result={delta=-4,
        replacements={{name="Banked ring",state="bank"}}}}}
end
local tip = GameTooltip
tip:SetSize(240, 150)
tip:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 350, -150)
showNative(tip, "item:900003")
includes(tip, "Native name"); excludes(tip, "Pre-Raid at 60")
local left, top = tip:GetLeft(), tip:GetTop()
for _=1,12 do H.tick(); if deferred then break end end
assert(deferred)
showNative(tip, "item:900013")
H.settle()
excludes(tip, "Banked ring"); excludes(tip, "Pre-Raid at 60")

showNative(tip, "item:900003"); H.settle()
includes(tip, "Damage upgrade"); includes(tip, "Pre-Raid at 60 (est.) downgrade")
excludes(tip, "Banked ring")
assert(tip:GetLeft() == left and tip:GetTop() == top and not tip.rebuilds)
assert(table.concat({tip.lines[1],tip.lines[2],tip.lines[3]}, "|") == "Native name|Native enchant|Native source")
H.modifiers.alt = true
local frame = addon.tooltipModifierFrame
frame:GetScript("OnEvent")(frame, "MODIFIER_STATE_CHANGED", "LALT", 1)
H.settle()
includes(tip, "Banked ring"); includes(tip, "-4 points")

local result={purpose={id="survival"},delta=1,roleDelta=1,roleDisplaced=12}
local _,_,row=widgets:PurposeRows(result)
assert(widgets:FitGearVerdict(row, 60)=="Upgrade")
''')

    def test_bag_hover_explains_the_equipped_glove_swap_before_other_specs(self):
        script = r'''
level = 55
UnitClass = function() return "Paladin", "PALADIN" end
if buildMode ~= "reference" then UnitRace = function() return "Human", "Human", 1 end end
local useTalents = buildMode == "active"
if useTalents then H.usePaladinReferenceTalents("Protection") end
addon:GetAccountDB().profile.tooltips.compact = true
addon:GetCharacterDB().tooltipTalentSpecs[2] = "Retribution"
local vice = assert(rating:GetPublishedFacts("9640:0:0:0:1:13027"))
local templar = assert(rating:GetPublishedFacts("10165:0:0:0:1:12754"))
local strength = assert(rating:GetPublishedFacts("9640:0:0:0:1:13021"))
local contents = {templar, strength}
GetInventoryItemID = function(_, slot) if slot == 10 then return vice.id end end
GetInventoryItemLink = function(_, slot) if slot == 10 then return vice.variant_link end end
C_Container = {GetContainerNumSlots = function(bag) return bag == 0 and #contents or 0 end,
    GetContainerItemID = function(bag, i) return contents[i].id end,
    GetContainerItemLink = function(bag, i) return contents[i].variant_link end}
local bank = addon:GetCharacterDB().bankCache
bank.scanned, bank.links, bank.locations = true, {"item:270025"}, {"20:1"}
addon:RefreshTooltipPlayerContext()
ui:GetOwnedSnapshot()
local tip = GameTooltip
if buildMode == "unreadable" then
    showNative(tip, templar.variant_link, "GetBagItem", {0,1}); H.settle()
    includes(tip, "Survivability best owned")
    includes(tip, "Talents unavailable")
    excludes(tip, "Equip now"); oneSection(tip)
    return
end
local function check(armor)
    H.modifiers.alt = false
    showNative(tip, templar.variant_link, "GetBagItem", {0,1}); H.settle()
    oneSection(tip)
    local survivalVerdict = "Survivability best owned"
    includes(tip, "Protection\n  " .. survivalVerdict); includes(tip, "Threat possible downgrade")
    excludes(tip, "Vice Grips of the Defender")
    includes(tip, "Retribution\n  Preview · No verified Retribution gear set")
    includes(tip, "Holy\n  Preview · No verified Holy gear set")
    excludes(tip,"Retribution\n  Damage possible downgrade")
    excludes(tip,"Holy\n  Sustain possible downgrade")
    excludes(tip, "points")
    local _, count = text(tip):gsub("\nProtection\n", ""); assert(count == 1, text(tip))
    assert(text(tip):find("Protection",1,true) < text(tip):find("Retribution",1,true))
    H.modifiers.alt = true
    addon.tooltipModifierFrame:GetScript("OnEvent")(addon.tooltipModifierFrame, "MODIFIER_STATE_CHANGED", "LALT", 1)
    H.settle(); oneSection(tip)
    includes(tip, survivalVerdict .. "\n    Templar Gauntlets of the Defender replaces Vice Grips of the Defender")
    includes(tip, armor == "+10 Armor" and "+6.1" or "+5.1")
    includes(tip, "Threat possible downgrade\n    vs Best owned\n    Vice Grips of Strength (bags)")
    includes(tip, "+2 Stamina")
    includes(tip, "-14 Attack Power")
    includes(tip, armor)
    excludes(tip, "vs Equipped")
end
check("+10 Armor")
local read = rating.ReadNative
function rating:ReadNative(id, key, link, base)
    if key == vice.key then
        return {id=id, name=vice.name, level=vice.level, slot="Hands", armor_type="Plate", effects={},
            stats={armor=330, stamina=11, spell_power=5, defense=4, attack_power=14}}
    end
    return read(self, id, key, link, base)
end
rating:InvalidateItem(vice.id)
check("-2 Armor")
H.modifiers.alt = false
rating:InvalidateItem(vice.id)
showNative(tip, templar.variant_link, "GetBagItem", {0,1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
showNative(tip, strength.variant_link, "GetBagItem", {0,2}); H.settle()
assert(tip.__bigBisListState.link == strength.variant_link and tip.__bigBisListState.bagSlot == 2)
excludes(tip, "2 Stamina nearly offsets"); oneSection(tip)
'''
        for mode in ("reference", "active", "unreadable"):
            with self.subTest(build=mode):
                self.lua_run(f'local buildMode = "{mode}"\n' + script, full_catalog=True)

    def test_bag_hover_compares_both_pairs_of_legs_and_the_equipped_shield(self):
        self.lua_run(r'''
level = 55
UnitClass = function() return "Paladin", "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
H.usePaladinReferenceTalents("Protection")
addon:GetAccountDB().profile.tooltips.compact = true
local guardian = assert(rating:GetPublishedFacts("11927"))
local revenant = assert(rating:GetPublishedFacts("10133:0:0:0:1:12754"))
assert(guardian.stats.armor == 682 and guardian.stats.defense == 15 and guardian.stats.block_percent == 2)
assert(revenant.stats.armor == 435 and revenant.stats.defense == 6)
guardian.variant_link = "item:11927"
local worn, bag, shield = guardian, revenant, nil
GetInventoryItemID = function(_, slot)
    return slot == 7 and worn.id or slot == 17 and shield and shield.id
end
GetInventoryItemLink = function(_, slot)
    return slot == 7 and worn.variant_link or slot == 17 and shield and "item:" .. shield.id
end
C_Container = {GetContainerNumSlots = function(index) return index == 0 and 1 or 0 end,
    GetContainerItemID = function() return bag.id end, GetContainerItemLink = function() return bag.variant_link end}
addon:RefreshTooltipPlayerContext()
local function view(old, new, shieldID)
    worn, bag = old, new
    shield = shieldID and assert(rating:GetPublishedFacts(tostring(shieldID)))
    rating:InvalidateItem(guardian.id)
    ui:Invalidate("ownership", "test equipment change")
    H.modifiers.alt = false
    showNative(GameTooltip, bag.variant_link, "GetBagItem", {0, 1})
    if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
    H.settle()
    oneSection(GameTooltip)
    excludes(GameTooltip, "Gaining 435 Armor")
    excludes(GameTooltip, "points")
    local _, specs = text(GameTooltip):gsub("\nProtection\n", "")
    assert(specs == 1, text(GameTooltip))
    local context = rating:GetContext("Paladin", "Protection", "LEVELING", 55, ui:GetOwnedSnapshot())
    local swap = assert(rating:GetGuideSwap(context, bag, "Legs", "Legs", bag.variant_link))
    return swap, assert(rating:GetSwapExplanation(swap))
end
local function changes(evidence, direction)
    for stat, amount in pairs({armor=-247, stamina=16, spell_power=8, defense=-9, block_percent=-2}) do
        assert(evidence.raw[stat] == amount * direction, stat)
    end
end
local swap, evidence = view(guardian, revenant)
changes(evidence, 1)
assert(math.abs(swap.delta - 8.8) < .001 and evidence.points.block_percent == 0)
assert(swap.purpose.id == "threat" and swap.purposes[1].delta < 0)
includes(GameTooltip, "Survivability possible downgrade"); includes(GameTooltip, "Threat best owned")
H.modifiers.alt = true
local modifier = addon.tooltipModifierFrame
modifier:GetScript("OnEvent")(modifier, "MODIFIER_STATE_CHANGED", "LALT", 1)
H.settle()
includes(GameTooltip, "-247 Armor")
includes(GameTooltip, "-2 percentage points Block Chance")
for _, selected in ipairs({false, true}) do
    rating:GetSwapExplanation(swap.purposes[1].result)
    local detail = table.concat(addon.Widgets:SwapExplanationLines(swap.purposes[1].result, selected, true), "\n")
    assert(detail:find("-247 Armor", 1, true), detail)
end
local reverse, reverseEvidence = view(revenant, guardian)
changes(reverseEvidence, -1)
for i, purpose in ipairs(swap.purposes) do assert(math.abs(reverse.purposes[i].delta + purpose.delta) < .001) end
includes(GameTooltip, "Survivability best owned"); includes(GameTooltip, "Threat downgrade")
local aegis, aegisEvidence = view(guardian, revenant, 1203)
changes(aegisEvidence, 1)
local survival = assert(rating:GetSwapExplanation(aegis.purposes[1].result))
assert(math.abs(survival.points.block_percent + 7.8) < .001 and math.abs(aegis.delta - 8.8) < .001)
assert(aegis.conditional and aegis.purposeUncertainty)
includes(GameTooltip, "Block threat unmodeled")
excludes(GameTooltip, "Equip now")
local deflector, deflectorEvidence = view(guardian, revenant, 12602)
assert(deflector.purposes[1].delta < aegis.purposes[1].delta and deflector.conditional)
assert(deflectorEvidence.points.block_percent == 0 and math.abs(deflector.delta - 8.8) < .001)
includes(GameTooltip, "Block threat unmodeled")
excludes(GameTooltip, "Equip now")

view(guardian, revenant)
addon:SetSelection("Paladin", "Protection", "LEVELING", "Equipped")
addon:SetSelectedLevelingLevel(55, false)
ui:PrepareRememberedWorkspace(); H.settle()
ui:Open(); H.settle()
local legs = assert(ui.gearFrame.slots.Legs)
legs:Click()
assert(ui.gearFrame.summary.rating:GetText():find("Bag upgrade\nRevenant Leggings of the Defender", 1, true), ui.gearFrame.summary.rating:GetText())
local action = assert(legs.gearData.gearAction)
assert(action.purpose.id == "threat")
assert(action.replacements[1].facts == guardian)
changes(assert(rating:GetSwapExplanation(action)), 1)
''', full_catalog=True)

    def test_missing_armor_uses_the_exact_native_total_and_blocks_only_the_affected_swap(self):
        self.lua_run(r'''
level = 55
UnitClass = function() return "Paladin", "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
H.usePaladinReferenceTalents("Protection")
addon:GetAccountDB().profile.tooltips.compact = true
local guardian = assert(rating:GetPublishedFacts("11927"))
local revenant = assert(rating:GetPublishedFacts("10133:0:0:0:1:12754"))
local vice = assert(rating:GetPublishedFacts("9640:0:0:0:1:13027"))
local templar = assert(rating:GetPublishedFacts("10165:0:0:0:1:12754"))
guardian.stats.armor = nil
local worn = {[7] = guardian, [10] = vice}
local bags = {revenant, templar}
GetInventoryItemID = function(_, slot) return worn[slot] and worn[slot].id end
GetInventoryItemLink = function(_, slot)
    local item = worn[slot]
    return item and (item.variant_link or "item:" .. item.id)
end
C_Container = {GetContainerNumSlots = function(bag) return bag == 0 and #bags or 0 end,
    GetContainerItemID = function(_, i) return bags[i].id end,
    GetContainerItemLink = function(_, i) return bags[i].variant_link end}
local readable, apiArmor, reads = false, nil, 0
C_Item = {
    GetItemInfo = function(link)
        if itemId(link) == guardian.id then return guardian.name, link, nil, nil, guardian.level end
    end,
    GetItemInfoInstant = function(link)
        return itemId(link), "Armor", "Plate", "INVTYPE_LEGS", 1, 4, 4
    end,
    GetItemStats = function(link)
        if itemId(link) ~= guardian.id then return end
        reads = reads + 1
        return {ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 15, RESISTANCE0_NAME = apiArmor}
    end,
}
C_TooltipInfo = {GetHyperlink = function(link)
    if itemId(link) ~= guardian.id then return {lines = {}} end
    local lines = {{leftText = "Equip: Increases your chance to Block attacks with a shield by 2.0%."}}
    if readable then
        lines[#lines + 1] = {leftText = "522 Armor"}
        lines[#lines + 1] = {leftText = "+160 Armor"}
    end
    return {lines = lines}
end}
addon:RefreshTooltipPlayerContext()
showNative(GameTooltip, revenant.variant_link, "GetBagItem", {0, 1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
H.settle()
assert(reads > 0, "Never asked the client for the fixed-stat worn legs")
includes(GameTooltip, "Survivability stats unavailable")
excludes(GameTooltip, "Equip now")
excludes(GameTooltip, "435 Armor")
H.modifiers.alt = true
local modifier = addon.tooltipModifierFrame
modifier:GetScript("OnEvent")(modifier, "MODIFIER_STATE_CHANGED", "LALT", 1)
H.settle()
excludes(GameTooltip, "+435 Armor")
H.modifiers.alt = false
local owned = ui:GetOwnedSnapshot()
local guide = rating:GetGuideContext("Paladin", "Protection", "LEVELING", 55, "Human", "Alliance")
local target = rating:GetGuideTargetVerdict({item_id=revenant.id, item_link=revenant.variant_link}, guide, addon:GetTooltipPlayerContext(), owned, true)
assert(target.kind == "unavailable" and target.detail == "Need Armor for Legplates of the Eternal Guardian.")
showNative(GameTooltip, templar.variant_link, "GetBagItem", {0, 2})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
H.settle()
includes(GameTooltip, "Protection\n  Survivability best owned")
excludes(GameTooltip, "Need Armor")
readable = true
for _, amount in ipairs({522, 682, false}) do
    apiArmor = amount or nil
    rating:InvalidateItem(guardian.id)
    local facts = assert(rating:GetExactBaseFacts(guardian.id, "item:11927"))
    assert(facts.stats.armor == 682 and facts.stats.block_percent == 2)
    showNative(GameTooltip, revenant.variant_link, "GetBagItem", {0, 1})
    if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
    H.settle()
    includes(GameTooltip, "Survivability possible downgrade"); includes(GameTooltip, "Threat best owned")
    excludes(GameTooltip, "Need Armor")
end
''', full_catalog=True)

    def test_bag_hover_subtracts_stamina_already_equipped_and_recognizes_a_tie(self):
        self.lua_run(r'''
slots[#slots + 1] = "Legs"
gear(900080, "Equipped legs", "Legs", 12)
gear(900081, "Bag legs", "Legs", 16)
gear(900082, "Equal legs", "Legs", 12)
H.equipped[7] = 900080
local bag = 900081
C_Container = {GetContainerNumSlots = function(index) return index == 0 and 1 or 0 end,
    GetContainerItemID = function() return bag end, GetContainerItemLink = function() return "item:" .. bag end}
addon:GetAccountDB().profile.tooltips.compact = true
addon:RefreshTooltipPlayerContext()
showNative(GameTooltip, "item:" .. bag, "GetBagItem", {0, 1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
H.settle()
includes(GameTooltip, "Damage best owned")
excludes(GameTooltip, "Equipped legs")
H.modifiers.alt = true; showNative(GameTooltip, "item:" .. bag, "GetBagItem", {0, 1}); H.settle()
includes(GameTooltip, "Equipped legs\n    +4 points")
includes(GameTooltip, "+4 Stamina")
H.modifiers.alt = false
excludes(GameTooltip, "Gains 16 Stamina.")
bag = 900082
ui:Invalidate("ownership", "tie")
showNative(GameTooltip, "item:" .. bag, "GetBagItem", {0, 1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
H.settle()
includes(GameTooltip, "Protection\n  Damage similar")
excludes(GameTooltip, "Equip now")
''')

    def test_shield_compares_the_actual_offhand_and_names_a_weapon_setup(self):
        self.lua_run(r'''
BigBiSListData.stat_rank.item_fields[8] = "armor_type"
BigBiSListData.stat_rank.equipment.Paladin.armor_tiers = {{level=1, types={"Shield"}}}
gear(900060, "Only shield", "Off Hand", 10)
gear(900061, "Bank sword", "Main Hand", 20, nil, nil, "Sword")
gear(900062, "Equal shield", "Off Hand", 10)
gear(900063, "Stronger shield", "Off Hand", 25)
gear(900064, "Bank greatsword", "Two Hand", 70, nil, nil, "Sword")
for _, id in ipairs({"900060", "900062", "900063"}) do rows[id][8] = "Shield" end
H.equipped[16], H.equipped[17] = 900007, 900060
addon:GetAccountDB().profile.tooltips.compact = true
local bank = addon:GetCharacterDB().bankCache
bank.scanned = true
local function visit(id)
    bank.links = id and {"item:" .. id} or {}
    ui:Invalidate("ownership", "bank visit")
    addon:RefreshTooltipPlayerContext()
end
local tip = GameTooltip
visit(900061)
showNative(tip, "item:900060", "GetInventoryItem", {"player", 17}); H.settle()
includes(tip, "Protection\n  Damage best owned")
excludes(tip, "better gear in your bank")
H.modifiers.alt = true; showNative(tip, "item:900060")
H.settle()
includes(tip, "Keep Bank sword (bank)")
includes(tip, "Only shield replaces Worn sword")
H.modifiers.alt = false; showNative(tip, "item:900062", "GetLootItem", {1}); H.settle()
includes(tip, "Protection\n  Damage similar"); excludes(tip, "your bank")
visit(900063); showNative(tip, "item:900060"); H.settle()
includes(tip, "Protection\n  Damage equipped")
includes(tip, "Stronger shield rates higher")
visit(900064); showNative(tip, "item:900060"); H.settle()
includes(tip, "Protection\n  Damage equipped")
includes(tip, "Bank greatsword rates higher")
H.equipped[17] = nil
visit(900060); showNative(tip, "item:900060"); H.settle()
includes(tip, "Protection\n  Damage best owned")
excludes(tip, "Empty slot")
excludes(tip, "better gear in your bank")
''')

    def test_offspec_and_future_decisions_keep_their_spec_level_and_basis(self):
        self.lua_run(r'''
slots[#slots+1] = "Hands"
gear(900070, "Worn gloves", "Hands", 12)
gear(900071, "Off-spec gloves", "Hands", 1)
rows["900071"][5].intellect = 30
BigBiSListData.stat_rank.profiles["Paladin/Retribution"] = {leveling = {slots=slots,
    weights={{1,59,{stamina=.01,intellect=2}}}}, pre_raid={slots=slots, weights={intellect=2}}}
gear(900072, "Future downgrade", "Hands", 1, nil, 55)
gear(900073, "Future equal", "Hands", 12, nil, 55)
H.equipped[10] = 900070
C_Container = {GetContainerNumSlots=function(bag) return bag == 0 and 1 or 0 end,
    GetContainerItemID=function() return 900071 end, GetContainerItemLink=function() return "item:900071" end}
addon:GetCharacterDB().tooltipTalentSpecs[2] = "Retribution"
addon:GetAccountDB().profile.tooltips.compact = true
addon:RefreshTooltipPlayerContext()
showNative(GameTooltip, "item:900071", "GetBagItem", {0,1}); H.settle()
includes(GameTooltip, "Protection\n  Damage downgrade")
includes(GameTooltip, "Retribution\n  Preview · No verified Retribution gear set")
includes(GameTooltip, "Off-spec gloves (bags)")
excludes(GameTooltip, "Retribution\n  Damage best owned")
excludes(GameTooltip, "Worn gloves")
excludes(GameTooltip, "Equip now")
showNative(GameTooltip, "item:900072", "GetMerchantItem", {1}); H.settle()
includes(GameTooltip, "Damage downgrade"); includes(GameTooltip, "Requires Level 55\nAt level 55")
showNative(GameTooltip, "item:900073", "GetMerchantItem", {1}); H.settle()
includes(GameTooltip, "Damage similar"); includes(GameTooltip, "Requires Level 55\nAt level 55")
''')

    def test_anonymous_withdrawal_cannot_fill_two_slots(self):
        self.lua_run(r'''
H.equipped[11], H.equipped[12] = 900004, 900002
local bank = addon:GetCharacterDB().bankCache
bank.scanned, bank.links, bank.locations = true, {"item:900004"}, {"20:1"}
local function compare()
    ui:Invalidate("ownership", "bank visit")
    local ctx = rating:GetContext("Paladin", "Protection", "LEVELING", 47, ui:GetOwnedSnapshot())
    local ring = rating:GetTooltipItem(900003, "item:900003")
    return rating:CompareTooltipItem(ctx, ring, false, nil, true, {live=true}).delta
end
assert(compare() == 5, "An anonymous bank entry counted the worn ring twice")
Enum.BankType = {Character=0}
C_Bank = {FetchPurchasedBankTabIDs=function() return {20} end}
C_Container = {
    GetContainerNumSlots=function(bag) return bag == 20 and 1 or 0 end,
    GetContainerItemID=function(bag) if bag == 20 then return 900004 end end,
    GetContainerItemLink=function(bag) if bag == 20 then return "item:900004" end end,
}
ui.personalBankOpen = true
assert(ui:ScanBankItems())
bank = addon:GetCharacterDB().bankCache
assert(compare() == -5, "Two copies observed together at the bank must remain distinct")
ui.personalBankOpen = false
assert(compare() == -5, "Lost the confirmed copy on closing the bank")
-- A background scan that resumes after closing the bank cannot overwrite the last visit.
C_Bank = {FetchPurchasedBankTabIDs=function() return {} end}
ui.personalBankOpen = true
rating.GetWorkCheckpoint = function() return function() ui.personalBankOpen = false end end
assert(ui:ScanBankItems() == false and addon:GetCharacterDB().bankCache == bank)
''')

    def test_my_gear_names_only_the_displaced_ring_and_names_the_uncertain_effect(self):
        self.lua_run(r'''
H.equipped[11], H.equipped[12] = 900001, 900002
local bank = addon:GetCharacterDB().bankCache
bank.scanned, bank.links, bank.locations = true, {"item:900004"}, {"20:1"}
addon:RefreshTooltipPlayerContext()
local owned = ui:GetOwnedSnapshot()
local ctx = rating:GetContext("Paladin","Protection","LEVELING",level,owned)
local action = assert(rating:GetOwnedGearAction(ctx,"Finger1",{"Ring"}))
assert(not rating:GetOwnedGearAction(ctx,"Finger0",{"Ring"}), "The stronger worn ring must stay equipped")
assert(#action.replacements == 1 and action.replacements[1].name == "Blood Ritual Ring")
assert(action.replacements[1].slot == "Finger 2" and #action.incoming == 1 and action.incoming[1].state == "bank")
local view = addon.Widgets:EquippedAdvice({gearAction=action,slot="Finger 2"}, {}, "Protection", addon:GetTooltipPlayerContext())
assert(view.today == "Bank upgrade" and view.swap == action)
bank.links, bank.locations = {}, {}; ui:Invalidate("ownership","visit")
BigBiSListData.stat_rank.item_fields[8] = "effects"
gear(900090,"Warding ring","Ring",14)
rows["900090"][8] = {"Use: Ward off flame."}
gear(900091,"Equal ring","Ring",4)
C_Container = {GetContainerNumSlots=function(bag) return bag == 0 and 1 or 0 end,
    GetContainerItemID=function() return 900091 end, GetContainerItemLink=function() return "item:900091" end}
addon:GetAccountDB().profile.tooltips.compact = true
showNative(GameTooltip,"item:900091","GetBagItem",{0,1}); H.settle()
includes(GameTooltip,"Protection\n  Damage similar")
includes(GameTooltip,"Damage similar"); excludes(GameTooltip,"Equip now")
showNative(GameTooltip,"item:900090","GetLootItem",{1}); H.settle()
includes(GameTooltip,"Protection\n  Damage possible upgrade")
includes(GameTooltip,"Effect unmodeled"); excludes(GameTooltip,"Equip now")
''')

    def test_one_sword_shows_the_players_swap_and_its_leveling_ranges(self):
        self.lua_run(r'''
profile.leveling.weights = {{1, 49, weights}, {50, 59, {stamina = 1, intellect = 1}}}
gear(900040, "Journey Sword", "Main Hand", 100, nil, 30, "Sword")
gear(900041, "Peer sword", "Main Hand", 102, nil, 30, "Sword")
gear(900042, "Stronger sword", "Main Hand", 116, nil, 34, "Sword")
gear(900043, "Late sword", "Main Hand", 150, nil, 38, "Sword")
rows["900040"][5].intellect = 48
rows["900007"][3] = "Main Hand"
H.equipped[16] = 900007
local tip = ItemRefTooltip
level = 22
addon:RefreshTooltipPlayerContext()
showNative(tip, "item:900040")
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "Requires Level 30")
includes(tip, "Lv 30-33 Top")
includes(tip, "Worn sword\n    +92 points")
H.settle()
includes(tip, "Lv 30-33 Top")

level = 31
addon:RefreshTooltipPlayerContext()
showNative(tip, "item:900040")
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "Worn sword\n    +92 points")
includes(tip, "Lv 30-33 Top")
excludes(tip, "Requires Level")

level = 38
H.equipped[16] = 900043
ui:Invalidate("ownership", "fixture level-up")
addon:RefreshTooltipPlayerContext()
showNative(tip, "item:900040")
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "Late sword\n    -50 points")
includes(tip, "Lv 38 Weaker")
includes(tip, "Lv 50-59 Top")
local current = rating:GetGuideContext("Paladin", "Protection", "LEVELING", 35, "Human", "Alliance")
local placement = rating:GetGuidePlacement(current, "Main Hand").byVariant["900040"]
local record = rating:GetLevelingRecord(rating:GetLevelingSummary(current), "Main Hand", "900040")
assert(#record.strength == 3 and record.strength[2].lastLevel == 37 and record.strength[3].firstLevel == 50)
local view = rating:LevelingPresentation({item = placement.item, placement = placement, record = record,
    swap = {delta = -50, replacements = {{name = "Late sword"}}}, playerLevel = 38, viewedLevel = 35, explicitPreview = true})
assert(view.today == "Downgrade at Level 38" and view.strength == "Strong at Level 35")
assert(rating:LevelingPresentationLines(view)[2] == "-50.0 points vs Late sword")
assert(rating:EstimateSwapPoints(0) == "0.0 points")
assert(rating:EstimateSwapPoints(0.02) == "+0.02 points")
assert(rating:EstimateSwapPoints(-0.02) == "-0.02 points")
assert(rating:EstimateSwapPoints(nil) == nil)
local quest = {type = "quest", quest_id = 9991, entity_name = "Sword quest", eligibility = {min_level = 32}}
local sourceLevel, sourceType = addon:GetLevelingSourceGate({
    option = {source = quest, source_type = "quest"},
    source_match = {source = quest},
})
local locked = rating:LevelingPresentation({item = placement.item, placement = placement, playerLevel = 22,
    sourceLevel = sourceLevel, sourceType = sourceType})
assert(locked.today == "Requires Level 30" and locked.acquisition == "Quest available at Level 32")

-- Keep the earlier sword on the same character. Replacing a stronger equipped
-- weapon with a weaker one changes its personal advice, including in a preview.
H.equipped[16] = 900007
ui:Invalidate("ownership", "sword-equipped")
local sword = {item_id = 900040, name = "Journey Sword", slot = "Main Hand", item_link = "item:900040",
    stat_identity = "900040", stat_rank = placement, class = "Paladin", spec = "Protection", phase = "LEVELING", leveling = true}
addon.GetLevelingRows = function() return {{slot = "Main Hand", items = {sword}}} end
addon.GetLevelingJourneyRows = function(_, _, _, _, _, _, current) return current end
ui:Open(); H.settle()
ui:SetClass("Paladin"); ui:SetSpec("Protection"); ui:SetContentMode("leveling"); ui:SetLevelingLevel(35); H.settle()
for _, mode in ipairs({"leveling", "wishlist", "comparison"}) do
    local same = assert(ui:GetLevelingGearView(sword, mode))
    assert(same.today == "Major upgrade at Level 38" and same.evidence == "+92.0 points vs Worn sword", same.today)
end
ui:ShowInspectorFor(sword.item_id, sword, "leveling"); ui:SetInspectorVisible(true); H.settle()
local contents = ""
for _, block in ipairs(ui.detailsWidgetPools.text or {}) do
    if block:IsVisible() then contents = contents .. block.body:GetText() end
end
assert(contents:find("Damage upgrade", 1, true), contents)
assert(contents:find("Worn sword\n+92 points", 1, true), contents)
local calculation
for _, block in ipairs(ui.detailsWidgetPools.collapsible or {}) do
    if block:IsVisible() and block.title:GetText():find("Rank and calculation", 1, true) then
        block.header:Click()
        calculation = block.body:GetText()
    end
end
assert(calculation and calculation:find("vs Best owned\nWorn sword", 1, true)
    and calculation:find("+92 points", 1, true), calculation)
local origin = ui.selectedRowKey
assert(ui:OpenSlotComparison(sword, "leveling", true)); H.settle()
assert(ui.slotComparison.level == 35 and ui.slotComparison.reference.slotKey == "MainHand")
ui:CloseSlotComparison(); H.settle()
assert(ui.selectedRowKey == origin and ui.selectedItemData.item_id == sword.item_id)
showNative(tip, sword.item_link, "GetQuestItem", {"choice", 1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "Worn sword\n    +92 points")
local modifiers = BigBiSListData.character_scoring
modifiers.enchants[9901] = {stamina = 3}
GetBuildInfo = function() return "Fixture", tostring(modifiers.build) end
local bagLink = "item:900040:9901"
GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end
GetContainerItemID = function() return 900040 end
GetContainerItemLink = function() return bagLink end
ui:Invalidate("ownership", "sword-looted"); ui:Refresh(); H.settle()
showNative(tip, bagLink, "GetBagItem", {0, 1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "Damage best owned")
includes(tip, "Journey Sword replaces Worn sword"); includes(tip, "+95 points")
excludes(tip, "points vs")
local inBags = assert(ui:GetLevelingGearView(sword, "leveling"))
assert(inBags.swap.status == "best_owned" and inBags.swap.equipSwap.delta > 0)
assert(inBags.swap.equipSwap.delta == 95)
''')

    def test_verdict_thresholds_require_net_and_role_gains(self):
        self.lua_run(r'''
local function verdict(net, role, displaced)
    local swap = {delta = net, roleDelta = role, roleDisplaced = displaced, replacements = {{name = "Old ring"}}}
    return rating:LevelingPresentation({item = {level = 1}, playerLevel = 31, viewedLevel = 31, swap = swap})
end
assert(verdict(0.001, 0.001, 100).today == "Slight upgrade")
assert(verdict(0.001, 0.001, 100).evidence == "+0.001 points vs Old ring")
assert(verdict(1.99, 8, 10).today == "Slight upgrade")
assert(verdict(8, 1.99, 10).today == "Slight upgrade")
assert(verdict(4.99, 8, 100).today == "Slight upgrade")
assert(verdict(2, 2, 40).today == "Upgrade")
assert(verdict(6, 5.99, 40).today == "Upgrade")
assert(verdict(14.99, 16, 100).today == "Upgrade")
assert(verdict(6, 6, 40).today == "Major upgrade")
assert(verdict(15, 15, 100).today == "Major upgrade")
assert(verdict(0, 0, 40).today == "Sidegrade")
local possible = rating:LevelingPresentation({item = {level = 1, effects = {"Chance on hit: deals additional damage."}},
    playerLevel = 31, swap = {conditional = true, delta = 2, replacements = {{name = "Old sword"}}}})
assert(possible.today == "Compare before equipping" and possible.tone == "uncertain")
''')

    def test_activities_sort_actual_and_forecast_owned_gains(self):
        self.lua_run(r'''
level = 22
local group = {slot = "Ring", items = {}}
local function pick(id, name, destination, score)
    gear(id, name, "Ring", score)
    local source = {type = "drop", zone = destination, entity_name = name, activity_zones = {destination}}
    local option = {source = source, source_type = "drop", zone = destination, is_primary = true, label = name}
    group.items[#group.items + 1] = {item_id = id, name = name, slot = "Ring", leveling = true, guide_order = 1,
        access_options = {option}, acquisition_display = {status = "ready", option = option, source_match = {source = source},
            activity_zone = destination}, matched_access_option = option}
end
H.equipped[11], H.equipped[12] = 900001, 900002
pick(900040, "Vault Band", "The Vault", 25)
pick(900041, "Miner's Band", "The Mine", 5)
pick(900042, "Foreman's Band", "The Mine", 5.01)
pick(900043, "Dusty Band", "The Mine", 1)
group.items[#group.items + 1] = group.items[3]
pick(900002, "Blood Ritual Ring", "The Mine", 4)
-- A known banked ring becomes the comparison only when the character can wear it.
gear(900044, "Banked band", "Ring", 22, nil, 35)
local bank = addon:GetCharacterDB().bankCache
bank.scanned, bank.links = true, {"item:900044", "item:900044"}
addon.GetLevelingRows = function() return {group} end
addon.GetLevelingJourneyRows = function(_, _, _, _, _, _, current) return current end
ui:Open(); H.settle()
ui:SetClass("Paladin"); ui:SetSpec("Protection"); ui:SetContentMode("leveling"); H.settle()
ui:SetLevelingLevel(22); H.settle()
ui:SelectGrouping("activity"); ui:Refresh()
-- Direct refreshes join the shared dispatcher and publish on a later frame.
H.now = H.now + 1/60; H.tick()
local function activities()
    local actions, labels = {}, {}
    for _, entry in ipairs(ui.renderModel.entries) do
        if entry.kind == "action" then actions[#actions + 1] = entry
        elseif entry.kind == "note" then labels[#labels + 1] = entry.text end
    end
    return actions, table.concat(labels, "\n")
end
local pending = activities()
assert(pending[1].detail == "4 guide items · Comparing upgrades…", pending[1].detail)
assert(ui.sortDropdown:IsVisible() and ui:GetSortDropdownText() == "Most loot")
H.settle()
local result = activities()
assert(result[1].title == "The Mine" and result[1].detail == "4 guide items · 2 upgrade options", result[1].detail)
ui:SelectSort("best_upgrade"); H.settle()
result = activities()
assert(result[1].title == "The Vault" and result[1].detail:find("Vault Band (+21.0 points)", 1, true), result[1].detail)
ui:SetLevelingActivity("The Mine"); H.settle()
ui:SelectSort("item"); H.settle()
ui:SetLevelingActivity(nil); H.settle()
assert(ui:GetSortDropdownText() == "Best upgrade" and ui:GetViewState().sort == "item")
ui:SelectSort("most_upgrades"); H.settle()
assert(activities()[1].title == "The Mine")
ui:SetLevelingLevel(35); H.settle()
ui:SelectSort("best_upgrade"); H.settle()
local forecasts, labels = activities()
assert(labels:find("Estimated at Level 35") and forecasts[1].detail:find("Vault Band (+3.0 points)", 1, true), labels)
level = 38
addon:RefreshTooltipPlayerContext()
ui:Invalidate("ownership", "fixture-level-up")
ui:Refresh(); H.settle()
local current, note = activities()
assert(note:find("Upgrades for you at Level 38") and current[1].detail:find("+3.0 points", 1, true), note)
''')

    def test_live_spec_blocks_show_full_details_and_approved_bis(self):
        self.lua_run(r'''
SlashCmdList = {}
addon.InitMinimapButton = function() end
assert(loadfile("Core.lua"))("BigBiSList")
local core = H.frames[#H.frames]
local onEvent = core:GetScript("OnEvent")
detected = nil
onEvent(core, "ADDON_LOADED", "BigBiSList")
addon:SetSelection("Druid", "Balance", "PR")
addon:SetSelectedLevelingLevel(14, true)
H.equipped[11], H.equipped[12] = 900001, 900002
local tip = GameTooltip
local levelSeen, roleSeen = nil, nil
addon.GetLevelingTooltipMatches = function(_, id, class, spec, current)
    levelSeen, roleSeen = current, spec
    return {{class = class, spec = spec or "Protection", phase = "LEVELING", slot = "Ring", leveling = true, level_label = "Guide fixture"}}
end
addon.GetGroupedLevelingTooltipMatches = addon.GetLevelingTooltipMatches
showNative(tip, "item:900003", "GetQuestItem", {"reward", 1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "Spec previews")
includes(tip, "No verified Protection gear set")
excludes(tip, "+5 points")
excludes(tip, "Equip now")
detected = "Protection"
onEvent(core, "PLAYER_TALENT_UPDATE"); H.settle()
excludes(tip, "Spec previews")
includes(tip, "Blood Ritual Ring\n    +5 points")
local protection = "Lv 47 Weaker"
includes(tip, "Damage upgrade")
includes(tip, protection)
excludes(tip, "Tier range")
local rgb = H.tooltipPurposeColor(tip, "Damage")
local expected = {0, 112 / 255, 221 / 255}
for i=1,3 do assert(math.abs(rgb[i] - expected[i]) <= 1/255, "purpose verdict lost its recommendation color") end
local rankColor = H.tooltipRowColor(tip, protection)
assert(rankColor, "rank strength remains visible")
excludes(tip, "· Owned")
excludes(tip, "Small pools use slot placement for color")
excludes(tip, "(Off-spec)")
includes(tip, "Guide fixture")
excludes(tip, "Hold Alt")
assert(addon.tooltipModifierFrame)
for index, line in ipairs(tip.__bigBisSection.lines) do
    if line.style and line.style.kind == "spec" and index > 1 then
        local row,previous=tip.__bigBisSection.rows[index],tip.__bigBisSection.rows[index-1]
        assert(row:GetTop()<previous:GetBottom()-3,"Spec groups need visual separation")
    end
end
assert(ui.frame == nil)
oneSection(tip)
local context = rating:GetContext("Paladin", "Protection", "LEVELING", 47, ui.currentOwned)
local before = context.lastTooltip.result
local scans = ui:GetPerformanceStats().ownershipBuilds
showNative(tip, "item:900003", "GetQuestItem", {"reward", 1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
assert(context.lastTooltip.result == before and ui:GetPerformanceStats().ownershipBuilds == scans)

H.modifiers.alt = true
local original = text(tip)
showNative(tip, "item:900003", "GetQuestItem", {"reward", 1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
assert(text(tip) == original, "The always-expanded preference keeps the same detail")
includes(tip, "Guide fixture")
assert(levelSeen == 47 and roleSeen == "Protection")
assert(tip.lines[2] == "Native enchant" and tip.lines[3] == "Native source")
oneSection(tip)
H.modifiers.alt = false
showNative(tip, "item:900003", "GetQuestItem", {"reward", 1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
assert(text(tip) == original)
includes(tip, "Guide fixture")

group, detected = 2, "Retribution"
onEvent(core, "ACTIVE_COMBAT_CONFIG_CHANGED"); H.settle()
local retri = assert(text(tip):find("\nRetribution\n", 1, true))
local prot = assert(text(tip):find("\nProtection\n", 1, true))
assert(retri < prot and prot < assert(text(tip):find("\nHoly\n", 1, true)))
group, detected = 1, "Protection"
onEvent(core, "ACTIVE_COMBAT_CONFIG_CHANGED"); H.settle()
excludes(tip, "(Off-spec)")
excludes(tip, "(Dual)")
assert(addon:GetCharacterDB().tooltipTalentSpecs[2] == "Retribution")
assert(text(tip):find("\nProtection\n", 1, true) < text(tip):find("\nRetribution\n", 1, true))
assert(text(tip):find("\nRetribution\n", 1, true) < text(tip):find("\nHoly\n", 1, true))

local events = addon.uiEventFrame
H.equipped[12] = 900013
events:GetScript("OnEvent")(events, "PLAYER_EQUIPMENT_CHANGED"); H.settle()
includes(tip, "Lower ring\n    +7 points")

showNative(tip, "item:900005", "GetMerchantItem", {1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "Requires Level 55")
includes(tip, "Lv 55 Highest known")
includes(tip, "Lower ring\n    +98 points")
addon.GetRecommendationHistory = function(_, id, class, spec, phase, slot)
    assert(class == "Paladin" and phase == "PR" and slot == "Ring")
    return {selected = {phase = phase, status = spec == "Protection" and "rated" or "conditional", rank_group = "bis"}}
end
-- Blizzard sends the level-up notice before applying UnitLevel.
H.fireEvent("PLAYER_LEVEL_UP", 60)
H.settle()
excludes(tip, "Pre-Raid BiS")
level = 60
H.fireEvent("PLAYER_LEVEL_CHANGED", 47, 60, true)
H.settle()
includes(tip, "Pre-Raid BiS")
local _, badges = text(tip):gsub("Pre%-Raid BiS", "")
assert(badges == 1)
includes(tip, "Guide rank #1 / 7")
local topTier = H.tooltipPurposeColor(tip, "Damage")
assert(topTier[1] == 1 and topTier[2] == 128/255 and topTier[3] == 0)
oneSection(tip)
showNative(tip, "item:900013", "GetInventoryItem", {"player", 12})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "Equipped")
includes(tip, "best owned")
excludes(tip, "points vs")

addon:GetAccountDB().profile.tooltips.enabled = false
showNative(ItemRefTooltip, "item:900003")
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
assert(#ItemRefTooltip.lines == 3)
''')

    def test_higher_level_tooltips_rank_at_first_eligible_level_and_forecast_the_swap(self):
        self.lua_run(r'''
profile.leveling.weights = {{1, 49, weights}, {50, 59, {stamina = 1, intellect = 5}}}
profile.pre_raid.weights = {stamina = 1, intellect = 10}
rows["900005"][5].intellect = 10
gear(900014, "Level 54 ring", "Ring", 200, nil, 54)
gear(900015, "Level 56 ring", "Ring", 300, nil, 56)
gear(900016, "Level 60 ring", "Ring", 150, nil, 60)
rows["900016"][5].intellect = 15
gear(900017, "Level 61 ring", "Ring", 1200, nil, 61)
slots[#slots + 1] = "Head"
local data = BigBiSListData.stat_rank
data.item_fields[#data.item_fields + 1] = "armor_type"
data.equipment.Paladin.armor_tiers = {{level = 1, types = {"Cloth"}}, {level = 40, types = {"Plate"}}}
gear(900018, "Level 30 plate helm", "Head", 30, nil, 30)
gear(900019, "Level 40 cloth helm", "Head", 40, nil, 40)
rows["900018"][8], rows["900019"][8] = "Plate", "Cloth"

H.equipped[11], H.equipped[12] = 900001, 900002
nativeRequirements[900005] = "|cffff2020Requires Level 55|r"
local tip = ItemRefTooltip
showNative(tip, "item:900005")
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
for _, spec in ipairs({"Protection", "Retribution"}) do
    local block = assert((text(tip) .. "\n \n"):match("\n" .. spec .. "\n(.-)\n \n"))
    assert(block:find("At level 55", 1, true) < block:find("Lv 55 Good", 1, true))
end
assert(tip.lines[4] == nativeRequirements[900005])
local _, requirements = text(tip):gsub("Requires Level 55", "")
assert(requirements == 1)
includes(tip, "Blood Ritual Ring\n    +146 points")
oneSection(tip)

local live = rating:GetContext("Paladin", "Protection", "LEVELING", 47, ui.currentOwned)
local current = rating:GetPlacement(live, "Finger0", {"Ring"})
assert(current.count == 6 and not current.byVariant["900005"])
local candidate = rating:GetTooltipItem(900005, "item:900005")
local result = rating:CompareTooltipItem(live, candidate, true, nil, nil, { live = true })
assert(not result.delta and not result.placement.rank and not result.bis, "Acquisition assessment requires eligibility")
local forecast = rating:CompareTooltipItem(live, candidate, false, nil, false, {live = true, lookahead = true}).forecast
assert(forecast.level == 55 and forecast.delta == 146)
showNative(tip, "item:900005")
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "Lv 55 Good")
H.settle()
includes(tip, "Lv 55 Good")
includes(tip, "Blood Ritual Ring\n    +146 points")
assert(tip.lines[4] == nativeRequirements[900005])
oneSection(tip)

showNative(GameTooltip, "item:900016", "GetMerchantItem", {1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(GameTooltip, "Guide rank #1 / 10")
includes(GameTooltip, "At level 60")
includes(GameTooltip, "Blood Ritual Ring\n    +296 points")
showNative(GameTooltip, "item:900017", "GetMerchantItem", {1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(GameTooltip, "Outside Pre-Raid rankings")
excludes(GameTooltip, "Likely upgrade")

level = 55
addon:RefreshTooltipPlayerContext()
showNative(GameTooltip, "item:900005", "GetMerchantItem", {1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(GameTooltip, "Lv 55 Good")
includes(GameTooltip, "Damage upgrade")
excludes(GameTooltip, "At level 55")

level = 20
addon:RefreshTooltipPlayerContext()
showNative(tip, "item:900018")
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "Requires Level 30")
includes(tip, "Can equip at Level 40")
includes(tip, "Lv 40-59 Good")
level = 35
addon:RefreshTooltipPlayerContext()
showNative(tip, "item:900018")
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
H.settle()
includes(tip, "Can equip at Level 40")
excludes(tip, "Requires Level 30")
includes(tip, "Lv 40-59 Good")

level = 59
addon:RefreshTooltipPlayerContext()
showNative(tip, "item:900005")
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "Lv 59 Weaker")
excludes(tip, "59–60")
''')

    def test_auction_forecast_includes_banked_gear_that_unlocks_at_the_same_level(self):
        self.lua_run(r'''
level = 49
slots[#slots + 1] = "Hands"
gear(900020, "Worn gloves", "Hands", 30, nil, 49)
gear(900021, "Gloves from the bank", "Hands", 39, nil, 50)
gear(900022, "Auction gloves", "Hands", 55.1, nil, 50)
gear(900023, "Equal gloves", "Hands", 39, nil, 50)
H.equipped[10] = 900020
local bank = addon:GetCharacterDB().bankCache
bank.scanned, bank.links = true, {"item:900021"}
local tip = GameTooltip
local settings = addon:GetAccountDB().profile.gearHighlights
for _, enabled in ipairs({true, false}) do
    settings.auction = enabled
    showNative(tip, "item:900022", "GetAuctionItem", {1})
    if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
    includes(tip, "Lv 50 Highest known")
    includes(tip, "Gloves from the bank (bank)\n    +16.1 points")
    includes(tip, "Gloves from the bank (bank)")
    showNative(tip, "item:900023", "GetAuctionItem", {1})
    if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
    includes(tip, "Damage similar")
    excludes(tip, "Likely upgrade")
end

local context = rating:GetContext("Paladin", "Protection", "LEVELING", level, ui.currentOwned)
local item = rating:GetTooltipItem(900022, "item:900022")
local assessment = rating:CompareTooltipItem(context, item, false, nil, true, {live = true})
assert(assessment.placement.status == "level" and assessment.delta == nil and not assessment.forecast)
local incomplete = rating:GetContext("Paladin", "Protection", "LEVELING", level, {equippedSlots = {}, bagsIncomplete = true})
local unavailable = rating:CompareTooltipItem(incomplete, item, false, nil, true, {lookahead = true})
assert(unavailable.placement.rank == 1 and unavailable.forecast.status == "unavailable" and not unavailable.forecast.delta)

showNative(tip, "item:900022", "GetAuctionItem", {1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
local protection = assert(text(tip):match("\nProtection\n(.-)\nHoly\n"))
local _, ranks = protection:gsub("Lv 50 Highest known", "")
assert(ranks == 1, protection)
excludes(tip, "Outdoor")
excludes(tip, "Dungeon")
''')

    def test_auction_forecast_waits_for_an_unknown_owned_equip_level(self):
        self.lua_run(r'''
level = 49
slots[#slots + 1] = "Hands"
gear(900020, "Worn gloves", "Hands", 30)
rows["900020"][4] = nil
gear(900021, "Auction gloves", "Hands", 46.1, nil, 50)
H.equipped[10] = 900020
local knownLevel, originalInfo, originalInstant = false, GetItemInfo, GetItemInfoInstant
GetItemInfo = function(value)
    if itemId(value) == 900020 then
        if knownLevel then return "Worn gloves", "item:900020", 2, 52, 49 end
        return nil
    end
    return originalInfo(value)
end
GetItemInfoInstant = function(value)
    if itemId(value) == 900020 then return 900020, "Armor", "Cloth", "INVTYPE_HAND", nil, 4, 1 end
    return originalInstant(value)
end
local tip = GameTooltip
showNative(tip, "item:900021", "GetAuctionItem", {1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "stats unavailable")
excludes(tip, " points")
excludes(tip, "empty slot")
showNative(tip, "item:900020")
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "stats unavailable")
knownLevel = true
rating:InvalidateItem(900020)
showNative(tip, "item:900021", "GetAuctionItem", {1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "Worn gloves\n    +16.1 points")
''')

    def test_overlapping_offers_keep_separate_gear_while_scoring(self):
        for interrupt in ("false", "true"):
            with self.subTest(interrupt=interrupt):
                self.lua_run("local interrupt = " + interrupt + "\n" + r'''
H.equipped[11], H.equipped[12] = 900001, 900002
level = 60
rows["900002"][5].defense = 140
local context = rating:GetContext("Paladin", "Protection", "PR", level, ui:GetOwnedSnapshot())
context.referenceScenario.purpose_models = {{id="threat", label="Threat", confidence="estimate",
    weights={{1,60,{stamina=1}}}, defense_reference={skill=440, minimum_level=60, enemy_level=63}}}
local ref = rating.ReferenceLoadout
local active, blocked, changed
function rating:ReferenceLoadout(ctx, gear, ...)
    local left = gear.Finger0
    local observe = not blocked and left and left.facts.id == 900003 and gear.Finger1 and gear.Finger1.facts.id == 900002
    if observe then active = true end
    local total, uncertain, loadout, breakdown = ref(self, ctx, gear, ...)
    if observe then
        active = false
        changed = gear.Finger0 ~= left
    end
    return total, uncertain, loadout, breakdown
end
local function ask(id)
    local item = rating:GetTooltipItem(id, "item:"..id)
    return rating:CompareTooltipItem(context, item, false, nil, true, {skipPlacement=true})
end
local result, other
if not interrupt then
    result, other = ask(900003), ask(900004)
else
    local first = coroutine.create(function() return ask(900003) end)
    -- Pause at a real checkpoint before the permanent Defense check.
    rating.work = {thread = first, steps = 0, checkpoint = function()
        if active and not blocked then
            blocked = true
            coroutine.yield("first")
        end
    end}
    local ok, stopped = coroutine.resume(first)
    local held = rating.work
    rating.work = nil
    assert(ok and stopped == "first", tostring(stopped))
    other = ask(900004)
    rating.work = held
    ok, result = coroutine.resume(first)
    rating.work = nil
    assert(ok and coroutine.status(first) == "dead", tostring(result))
end
local purpose = rating:GetPurposeContexts(context)[1]
for _, swap in ipairs({result, other}) do
    assert(swap.definition.key == "Finger0" and swap.gear.Finger1.facts.id == 900002,
        "The ring supplying 140 Defense moved out of Ring 2")
    assert(#swap.replacements == 1 and swap.replacements[1].name == "Stronger ring")
    local protected, defense = rating:DefenseReference(purpose, swap.gear)
    assert(protected and defense == 440)
end
assert(result.delta == 1 and result.gear.Finger0.facts.id == 900003)
assert(other.delta == 6 and other.gear.Finger0.facts.id == 900004)
if interrupt then assert(changed == false, "Concurrent proposal overwrote the suspended pair") end
''')

    def test_ring_proposal_reuses_only_interchangeable_pair_scores(self):
        unknown = 'item.facts.missing_effects = {"Unknown trigger"}; item.facts.unreadable_effects = true'
        for annotation in ("", unknown, "item.facts.set_bonuses = {{pieces=2}}"):
            with self.subTest(annotation=annotation):
                self.lua_run(r'''
H.equipped[11], H.equipped[12] = 900001, 900002
local context = rating:GetContext("Paladin", "Protection", "LEVELING", level, ui:GetOwnedSnapshot())
local item = rating:GetTooltipItem(900003, "item:900003")
''' + annotation + r'''
local scorer = addon.ForeverScoring
local score, reversed, forward = scorer.ScoreLoadout, 0, 0
function scorer.ScoreLoadout(gear, ...)
    local left, right = gear[11] and gear[11].id, gear[12] and gear[12].id
    if left == 900003 and right == 900002 then forward = forward + 1 end
    if left == 900002 and right == 900003 then reversed = reversed + 1 end
    return score(gear, ...)
end
local swap = rating:CompareTooltipItem(context, item, false, nil, true, {skipPlacement=true})
assert(swap.delta == 5 and swap.definition.key == "Finger1" and #swap.replacements == 1)
assert(swap.replacements[1].name == "Blood Ritual Ring" and swap.gear.Finger0.facts.id == 900001)
-- The other pair loses. Both legal placements must still be checked, but
-- the second calculation is necessary only when effects may differ.
assert(forward == 1)
if item.facts.missing_effects or item.facts.set_bonuses then
    assert(reversed == 1, "An effect-bearing ring skipped a physical placement")
    if item.facts.unreadable_effects then
        assert(swap.conditional and not rating:ReliableGain(swap), "An unpriced effect became a reliable gain")
    end
else
    assert(reversed == 0, "A plain candidate repeated the other ring's pair score")
end
''')

    def test_ring_slot_choice_matches_both_full_rating_orders(self):
        self.lua_run(r'''
-- Haste rating converts to fractions before the gear amounts are added.
-- Swapping two ordinary rings can change the last bit, which breaks an
-- otherwise exact score tie before the preference for a worn slot applies.
gear(900014, "Fixed", "Head", 0)
weights.stamina, weights.haste_percent = nil, 1
for id, amount in pairs({[900014]=1, [900001]=1, [900002]=2, [900003]=4}) do
    rows[tostring(id)][5] = {haste_rating=amount}
end
H.equipped[1], H.equipped[11], H.equipped[12] = 900014, 900001, 900002
local context = rating:GetContext("Paladin", "Protection", "LEVELING", level, ui:GetOwnedSnapshot())
local item = rating:GetTooltipItem(900003, "item:900003")
local scorer = addon.ForeverScoring
local score, totals = scorer.ScoreLoadout, {}
function scorer.ScoreLoadout(gear, ...)
    local left, right = gear[11] and gear[11].id, gear[12] and gear[12].id
    if left == 900003 and right == 900002 or left == 900002 and right == 900003 then
        local w, ops, ranks, scenario, race, lvl = ...
        totals[left] = score(gear, w, ops, ranks, scenario, race, lvl)
    end
    return score(gear, ...)
end
local swap = rating:CompareTooltipItem(context, item, false, nil, true, {skipPlacement=true})
local first, second = totals[900003], totals[900002]
assert(first and second, "A fractional rating reused the opposite physical placement")
assert(first ~= second, "The control did not distinguish the two summation orders")
assert(swap.definition.key == (first > second and "Finger0" or "Finger1"))
assert(#swap.replacements == 1 and swap.replacements[1].name == "Stronger ring")
''')

    def test_owned_comparison_matches_reformatted_links_without_proposing_an_extra_copy(self):
        self.lua_run(r'''
H.equipped[11], H.equipped[12] = 900001, 900002
local bagLink = "|cnIQ3:|Hitem:900003::::::::47:1486|h[Bag ring]|h|r"
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end,
    GetContainerItemID = function(bag) if bag == 0 then return 900003 end end,
    GetContainerItemLink = function(bag) if bag == 0 then return bagLink end end,
}
local context = rating:GetContext("Paladin", "Protection", "LEVELING", level, ui:GetOwnedSnapshot())
local item = rating:GetTooltipItem(900003, "item:900003")
local existing = rating:CompareTooltipItem(context, item, false, nil, false)
assert(existing.delta == 0 and existing.status == "best_owned", "The link refers to the ring already in the bag")
local extra = rating:CompareTooltipItem(context, item, false, nil, true)
assert(extra.delta == 1, "An auction listing can provide a second ring")
for _, offer in ipairs({{"GetLootItem", {1}}, {"GetMerchantItem", {1}}, {"GetAuctionItem", {1}},
    {"GetQuestItem", {"reward", 1}}, {"GetQuestLogItem", {"reward", 1}}}) do
    showNative(GameTooltip, "item:900003", offer[1], offer[2]); H.settle()
    includes(GameTooltip, "vs Best owned\n    Stronger ring")
    includes(GameTooltip, "+1 points")
end
GetLootSlotInfo = function() return 0, "Bank ring", 2 end
C_MerchantFrame = {GetItemInfo = function() return {stackCount = 2} end}
GetQuestItemInfo = function() return "Bank ring", 0, 2 end
GetQuestLogRewardInfo = GetQuestItemInfo
owner.rowData = {itemLink = "item:900004", quantity = 2}
for _, offer in ipairs({{"GetLootItem", {1}}, {"GetMerchantItem", {1}}, {"GetAuctionItem", {1}},
    {"GetQuestItem", {"reward", 1}}, {"GetQuestLogItem", {"reward", 1}}}) do
    showNative(GameTooltip, "item:900004", offer[1], offer[2]); H.settle()
    includes(GameTooltip, "+11 points")
end
owner.rowData = nil

local bank = addon:GetCharacterDB().bankCache
bank.scanned, bank.links, bank.locations = true, {"item:900004"}, {"20:1"}
local bagId, bagLinks = C_Container.GetContainerItemID, C_Container.GetContainerItemLink
C_Container.GetContainerNumSlots = function(bag) return bag == 0 and 2 or 0 end
C_Container.GetContainerItemID = function(bag, slot) return slot == 2 and 900006 or bagId(bag, slot) end
C_Container.GetContainerItemLink = function(bag, slot) return slot == 2 and "item:900006" or bagLinks(bag, slot) end
ui:Invalidate("ownership", "stronger rings")
for _, source in ipairs({{"GetBagItem", {0, 1}}, {"GetHyperlink", {bagLink}}, {"GetLootItem", {1}}}) do
    showNative(GameTooltip, bagLink, source[1], source[2]); H.settle()
    includes(GameTooltip, "Damage downgrade\n    vs Best owned")
    includes(GameTooltip, "Unique ring (bags)"); includes(GameTooltip, "Bank ring (bank)")
    includes(GameTooltip, "-2 points"); excludes(GameTooltip, "vs Equipped")
end
local updated = rating:GetContext("Paladin", "Protection", "LEVELING", level, ui:GetOwnedSnapshot())
local action = rating:CompareTooltipItem(updated, item, true, nil, false, {physical="Finger1", skipPlacement=true})
assert(action.delta == 5 and action.replacements[1].name == "Blood Ritual Ring")
''')

    def test_tooltip_ranges_reuse_the_guide_summary_and_find_the_first_stronger_item(self):
        self.lua_run(r'''
slots[#slots + 1] = "Hands"
gear(900014, "Earlier gloves", "Hands", 100, nil, 47)
gear(900015, "Later gloves", "Hands", 103, nil, 49)
gear(900016, "Tied gloves", "Hands", 103, nil, 50)
for offset = 1, 13 do gear(900020 + offset, "Gloves " .. offset, "Hands", offset) end
H.equipped[10] = 900014
local tip = GameTooltip
showNative(tip, "item:900014")
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "Lv 47 Highest known")
showNative(tip, "item:900015", "GetAuctionItem", {1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "Lv 49 Highest known")
includes(tip, "Earlier gloves\n    +3 points")
H.settle()
includes(tip, "Lv 49-59 Top")
assert((tip.rebuilds or 0) == 0 and #rating.levelingSummaryQueue == 0)

local context = rating:GetGuideContext("Paladin", "Protection", "LEVELING", 47, "Human", "Alliance")
local pool = rating:GetGuidePlacement(context, "Hands")
local leader = pool.byVariant["900014"]
local summary = rating:GetLevelingSummary(context)
local record = assert(rating:GetLevelingRecord(summary, "Hands", leader.item.key))
local range = assert(record.strength[1])
assert(range.firstLevel == 47 and range.lastLevel == 59)
local stronger = assert(rating:GetLevelingSuccessor(summary, leader))
assert(stronger.level == 49 and stronger.name == "Later gloves")

level = 50
addon:RefreshTooltipPlayerContext()
showNative(tip, "item:900014")
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "Lv 47-59 Top")
showNative(tip, "item:900015")
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "Lv 50 Tied highest")
''')

    def test_bank_snapshot_copy_counts_and_legal_weapon_and_ring_swaps(self):
        self.lua_run(r'''
gear(900019, "Loot ring", "Ring", 6)
local bankLinks = {"item:900004", "item:900004"}
local bags = {"item:900003"}
local bankReads, unreadable = 0, false
C_Bank = {FetchPurchasedBankTabIDs = function(bankType)
    assert(bankType == Enum.BankType.Character)
    bankReads = bankReads + 1
    return {20}
end}
C_Container = {
    GetContainerNumSlots = function(bag)
        if bag == 20 then return #bankLinks end
        return bag == 0 and #bags or 0
    end,
    GetContainerItemID = function(bag, slot)
        if bag == 20 and unreadable then error("Unavailable bank slot") end
        return bag == 20 and itemId(bankLinks[slot]) or (bag == 0 and itemId(bags[slot]) or nil)
    end,
    GetContainerItemLink = function(bag, slot)
        if bag == 20 then return bankLinks[slot] end
        if bag == 0 then return bags[slot] end
    end,
}
ItemLocation = {
    CreateFromBagAndSlot = function(_, bag, slot) return {bag = bag, slot = slot} end,
}
C_Item = {GetItemGUID = function(location)
    if location.bag == 20 then return "bank-" .. location.slot end
    if location.bag == 0 and location.slot == 2 then return "bank-1" end
end}
H.equipped[11], H.equipped[12] = 900001, 900002
H.equipped[16], H.equipped[17] = 900007, 900008
addon:InitUIEvents()
local frame = addon.uiEventFrame
local fire = frame:GetScript("OnEvent")
local tip = ItemRefTooltip
showNative(tip, "item:900019", "GetLootItem", {1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "Stronger ring"); includes(tip, "-2 points")
showNative(tip, "item:900003")
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "In bags")
includes(tip, "Damage best owned")
excludes(tip, "In your best gear")
excludes(tip, ", Best owned")
excludes(tip, "Hold Alt")
excludes(tip, "includes bank gear")
assert(not ui:ScanBankItems() and bankReads == 0)

fire(frame, "BANKFRAME_OPENED"); H.settle()
includes(tip, "Damage downgrade\n    vs Best owned")
includes(tip, "Bank ring (bank)"); includes(tip, "-5 points")
excludes(tip, "vs Equipped")
includes(tip, "Includes bank gear")
assert(tip.lines[2] == "Native enchant" and tip.lines[3] == "Native source")
showNative(tip, "item:900003")
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
local bank = addon:GetCharacterDB().bankCache
assert(bank.scanned and #bank.links == 2 and bankReads == 1)
unreadable, bankLinks = true, {"item:900006"}
fire(frame, "PLAYERBANKSLOTS_CHANGED"); H.settle()
assert(addon:GetCharacterDB().bankCache == bank)
includes(tip, "Bank ring (bank)"); excludes(tip, "vs Equipped")
fire(frame, "BANKFRAME_CLOSED"); H.settle()
fire(frame, "BAG_UPDATE_DELAYED"); H.settle()
assert(bankReads == 2 and addon:GetCharacterDB().bankCache == bank)
includes(tip, "Bank ring (bank)"); excludes(tip, "vs Equipped")
showNative(tip, "item:900004")
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "In bank (last visit)")
bags[2] = "item:900004"
fire(frame, "BAG_UPDATE_DELAYED"); H.settle()
local count = 0
for _, entry in ipairs(ui.currentOwned.gearCopies) do if entry.item_id == 900004 then count = count + 1 end end
assert(count == 2, "One cached bank copy moved into a bag")
includes(tip, "In bags")

unreadable, bankLinks = false, {}
fire(frame, "BANKFRAME_OPENED"); H.settle()
assert(#addon:GetCharacterDB().bankCache.links == 0)
excludes(tip, "In bank (last visit)")
showNative(tip, "item:900009", "GetLootItem", {1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "Worn sword\n    Worn off hand\n    -1 points")
H.equipped[16], H.equipped[17] = 900009, nil
fire(frame, "PLAYER_EQUIPMENT_CHANGED"); H.settle()
showNative(tip, "item:900010", "GetMerchantItem", {1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "Great sword\n    -6 points")
showNative(tip, "item:900011")
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "No legal swap")

H.equipped[11], H.equipped[12] = 900006, 900002
fire(frame, "PLAYER_EQUIPMENT_CHANGED"); H.settle()
showNative(tip, "item:900006", "GetLootItem", {1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "Unique ring"); includes(tip, "0 points")
excludes(tip, "vs Blood Ritual Ring")
showNative(tip, "item:900012", "GetLootItem", {1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "Empty slot\n    +6 points")
oneSection(tip)
''')

    def test_tooltip_distinguishes_spec_restrictions_from_rank_scope(self):
        self.lua_run(r'''
gear(900014, "One-handed axe", "One Hand", 15, nil, nil, "Axe")
addon.ComparisonItemInScope = function(_, id) return id ~= 900013 end
local tip = GameTooltip
showNative(tip, "item:900014")
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "No rank for this spec")
excludes(tip, "Est.")
showNative(tip, "item:900013")
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "Outside Leveling rankings")
excludes(tip, "Est.")
level = 60
addon:RefreshTooltipPlayerContext()
showNative(tip, "item:900013")
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
    includes(tip, "Protection\n  Damage upgrade")
    includes(tip, "+2 points")
    includes(tip, "Outside Pre-Raid rankings")
excludes(tip, "Est.")
oneSection(tip)
''')

    def test_exact_link_stats_loading_and_projected_pool(self):
        self.lua_run(r'''
local id = 900020
local linkA = "item:900020:8:9:0:0:0:-7:504:47:0:0:0:1:700"
local linkB = "item:900020:8:9:0:0:0:-7:504:47:0:0:0:1:800"
assert(addon:GetItemVariantIdFromLink(linkA) == rating:NormalizeLink(id, linkA))
assert(addon:GetItemVariantIdFromLink(linkA) ~= addon:GetItemVariantIdFromLink(linkB))
local ready, callbacks, reads = false, {}, {}
local fallbackInfo, fallbackInstant = GetItemInfo, GetItemInfoInstant
GetItemInfo = function(value)
    if itemId(value) ~= id then return fallbackInfo(value) end
    if ready then return "Tuned ring", value, 3, 48, 44, "Armor", "Misc", 1, "INVTYPE_FINGER", "ring" end
end
GetItemInfoInstant = function(value)
    if itemId(value) == id then return id, "Armor", "Misc", "INVTYPE_FINGER", "ring", 4, 0 end
    return fallbackInstant(value)
end
C_Item = {
    IsItemDataCachedByID = function(item) return item ~= id or ready end,
    GetItemStats = function(link)
        assert(link:find(":0:0:0:0:0:-7:504", 1, true), link)
        local bonus = tonumber(link:match(":(%d+)$"))
        reads[bonus] = (reads[bonus] or 0) + 1
        return {ITEM_MOD_STAMINA_SHORT = bonus == 700 and 10 or 13}
    end,
}
Item = {CreateFromItemID = function(_, item)
    return {ContinueOnItemLoad = function(_, callback) callbacks[item] = callback end,
        GetItemName = function() return "Tuned ring" end}
end}
H.equipped[11], H.equipped[12] = 900001, 900002
local tip = GameTooltip
showNative(tip, "item:900003")
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
H.settle()
local rebuilds = tip.rebuilds or 0
showNative(tip, linkA)
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "loading")
assert(callbacks[id] and not reads[700])
showNative(tip, "item:900003")
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
local original = text(tip)
ready = true
callbacks[id](); H.settle()
assert(text(tip) == original and (tip.rebuilds or 0) == rebuilds)
local context = rating:GetContext("Paladin", "Protection", "LEVELING", 47, ui.currentOwned)
local pool = rating:GetPlacement(context, "Finger1", {"Ring"})
local originalCount = #pool.rows
showNative(tip, linkA)
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "Lv 44-54 Good")
includes(tip, "possible upgrade")
includes(tip, "vs Best owned"); includes(tip, "Blood Ritual Ring")
includes(tip, "+6 Stamina (+6 points)")
assert(reads[700] == 1 and #pool.rows == originalCount)
showNative(tip, linkB)
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "possible upgrade")
includes(tip, "vs Best owned"); includes(tip, "Blood Ritual Ring")
includes(tip, "+9 Stamina (+9 points)")
assert(reads[800] == 1 and #pool.rows == originalCount)
showNative(tip, linkB)
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
assert(reads[800] == 1)
oneSection(tip)

rebuilds = tip.rebuilds or 0
tip:Hide()
addon:ScheduleItemTooltipRefresh()
H.settle()
assert((tip.rebuilds or 0) == rebuilds)

-- Loading while the same item stays under the cursor also uses the native source.
ready = false
rating:InvalidateItem(id)
rating.loadedItems[id] = nil
showNative(tip, linkA, "GetQuestItem", {"reward", 1})
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "loading")
ready = true
callbacks[id](); H.settle()
includes(tip, "possible upgrade")
includes(tip, "vs Best owned"); includes(tip, "Blood Ritual Ring")
includes(tip, "+6 Stamina (+6 points)")
-- The stat load can publish immediately; all visible spec ranges share one subsequent redraw.
assert((tip.rebuilds or 0) == rebuilds and tip.lines[3] == "Native source")
oneSection(tip)

C_Item.GetItemStats = function() return {ITEM_MOD_STAMINA_SHORT = 9} end
C_TooltipInfo = {GetHyperlink = function() return {lines = {{leftText = "<Random enchantment>"}}} end}
rating:InvalidateItem(id)
showNative(tip, "item:900020")
if not addon:GetAccountDB().profile.tooltips.compact then H.settle() end
includes(tip, "stats unavailable")
excludes(tip, "Projected ·")
''')
