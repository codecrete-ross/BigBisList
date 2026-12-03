import unittest
from pathlib import Path

from PIL import Image

from tests.test_addon_runtime_lua import find_lua51
from tests import test_forever_tooltips


class ForeverTooltipStyleTests(unittest.TestCase):
    lua_run = test_forever_tooltips.ForeverTooltipTests.lua_run

    @classmethod
    def setUpClass(cls):
        cls.lua = find_lua51()
        if not cls.lua:
            raise RuntimeError("Tooltip styling checks require Lua 5.1")

    def test_native_tooltip_renders_independent_upgrade_strength_in_both_modes(self):
        self.lua_run(r'''
addon:GetAccountDB().profile.tooltips.compact=true
H.equipped[11],H.equipped[12]=900001,900002
local getContext=rating.GetContext
function rating:GetContext(class,spec,...)
    local context=getContext(self,class,spec,...)
    if context and spec=="Protection" and not context.purpose then
        context.referenceScenario.purpose_models={
            {id="survival",label="Survival",weights={{1,60,{stamina=1}}}},
            {id="threat",label="Threat",weights={{1,60,{spell_power=1}}}},
        }
    end
    return context
end
for _,id in ipairs({900001,900002}) do
    rows[tostring(id)][5].spell_power=rows[tostring(id)][5].stamina
end
local delta={1,3,7,15}
for i,points in ipairs(delta) do
    gear(900100+i,"Test ring "..i,"Ring",4+points)
    rows[tostring(900100+i)][5].spell_power=4+delta[5-i]
end
local colors={{30,255,0},{0,112,221},{163,53,238},{255,128,0}}
local function check(group,word,color)
    assert(group.purpose==word and group:IsShown())
    local fill=group.fill.colorTexture
    local accent=group.accent and group.accent.colorTexture
    for channel=1,3 do
        assert(math.abs(fill[channel]*255-color[channel])<1,word.." has the wrong tier tint")
        assert(accent and math.abs(accent[channel]*255-color[channel])<1,word.." has no visible tier accent")
    end
    assert(accent[4]==1 and group.accent:GetWidth()==2,"Expected an opaque two-pixel tier accent")
end
addon:RefreshTooltipPlayerContext()
for _,expanded in ipairs({false,true}) do
    H.modifiers.alt=expanded
    for i=1,4 do
        showNative(GameTooltip,"item:"..(900100+i));H.settle()
        local section=GameTooltip.__bigBisSection
        check(section.groups[1],"Survivability",colors[i])
        check(section.groups[2],"Threat",colors[5-i])
        includes(GameTooltip,"Survivability upgrade")
        assert(GameTooltip.lines[1]=="Native name")
    end
end
GetBuildInfo=function() return "1.60.1","71140" end
addon.ForeverScoring:Invalidate()
addon:RefreshTooltipPlayerContext()
H.modifiers.alt=false
showNative(GameTooltip,"item:900104");H.settle()
local group=GameTooltip.__bigBisSection.groups[1]
local c=group.accent.colorTexture
assert(c[1]==.65 and c[2]==.68 and c[3]==.72,"Unverified builds must stay gray")
includes(GameTooltip,"Survivability possible upgrade")
includes(GameTooltip,"Client model unverified")
''')

    def test_71139_matches_a_real_protection_hover_and_bag_badge(self):
        self.lua_run(r'''
GetBuildInfo = function() return "1.60.1", "71139" end
UnitRace = function() return "Human", "Human", 1 end
UnitLevel = function() return 56 end
addon.DetectPlayerSpec = function()
    return "Protection", {{displayName = "Protection", icon = 10101}}
end
H.usePaladinReferenceTalents("Protection")
addon:GetAccountDB().profile.tooltips.compact = true
local defender = "item:10131::::::::56:1486::1:1:12754:1:28:5238:::::"
local sabatons = "item:12021"
GetInventoryItemID = function(_, slot) return slot == 8 and 10131 or nil end
GetInventoryItemLink = function(_, slot) return slot == 8 and defender or nil end
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end,
    GetContainerItemID = function(bag, slot) return bag == 0 and slot == 1 and 12021 or nil end,
    GetContainerItemLink = function(bag, slot) return bag == 0 and slot == 1 and sabatons or nil end,
}
owner:SetSize(36, 36)
owner.GetBagID = function() return 0 end
owner.GetID = function() return 1 end
local panel = CreateFrame("Frame", nil, UIParent)
owner:SetParent(panel)
panel.EnumerateValidItems = function() return ipairs({owner}) end
ContainerFrameUtil_EnumerateContainerFrames = function() return ipairs({panel}) end
hooksecurefunc = function() end
local updateWidget, createWidget
Baganator = {API = {
    RegisterCornerWidget = function(_, _, update, create) updateWidget, createWidget = update, create end,
    IsCornerWidgetActive = function() return true end,
}}
local scoring = addon.ForeverScoring
local model = BigBiSListData.character_scoring
assert(scoring:IsBuildSupported(model, 71139, "Paladin/Protection"))
assert(not scoring:IsBuildSupported(model, 71139, "Druid/Balance"))
local state, reason = scoring:GetContext("Paladin", "Protection", "leveling", 56, {live=true})
assert(state, tostring(reason))
addon:RefreshTooltipPlayerContext()
addon.AcquisitionHighlights:Initialize()
showNative(GameTooltip, sabatons, "GetBagItem", {0, 1})
H.settle()
includes(GameTooltip, "Survivability best owned")
excludes(GameTooltip, "Revenant Boots of the Defender")
excludes(GameTooltip, "Client model unverified")
local badge = assert(owner:GetChildren(), "Real bag slot lost its recommendation badge")
local accent = GameTooltip.__bigBisSection.groups[1].accent.colorTexture
local gray = {addon.Widgets:GearAdviceColor("uncertain")}
H.expectBadgeArt(badge, badge.icon, 135893, gray)
for channel = 1, 3 do
    assert(math.abs(accent[channel] - gray[channel]) < .001 and
        math.abs(accent[channel] - badge.background.colorTexture[channel]) < .001,
        "71139 bag badge and matching purpose have different tiers")
end
local rebuilds = GameTooltip.rebuilds or 0
for _ = 1, 10 do addon:ScheduleItemTooltipRefresh(12021); H.settle() end
assert((GameTooltip.rebuilds or 0) == rebuilds, "Warm stationary hover rebuilt")
panel:Hide()
local button = CreateFrame("Button", nil, UIParent)
button.BGR = {itemLink=sabatons, itemLocation={bagID=0, slotIndex=1}}
local widget = assert(createWidget)(button)
updateWidget(widget, button.BGR)
H.settle()
assert(updateWidget(widget, button.BGR), "Baganator lost the 71139 upgrade")
widget:Show()
H.expectBadgeArt(widget, widget.icon, 135893, gray)
for channel = 1, 3 do
    assert(math.abs(accent[channel] - widget.background.colorTexture[channel]) < .001,
        "Baganator showed a different tier for the same exact comparison")
end
UnitLevel = function() return 60 end
local preRaid, missing = scoring:GetContext("Paladin", "Protection", "pre_raid", 60, {live=true})
assert(preRaid, tostring(missing))
''', full_catalog=True)

    def test_missing_native_line_anchor_uses_colored_verdict_without_duplicate_lines(self):
        self.lua_run(r'''
addon:GetAccountDB().profile.tooltips.compact=true
H.equipped[11],H.equipped[12]=900001,900002
local tip=GameTooltip
tip.GetName=function() return nil end
addon:RefreshTooltipPlayerContext()
showNative(tip,"item:900003");H.settle()
assert(tip.lines[1]=="Native name" and tip.lines[2]=="Native enchant")
local function check()
    includes(tip,"Damage upgrade")
    assert(tip.lines[4]:find("|cff0070dd  Damage upgrade|r", 1, true), "Plain text lost the verdict tier")
    oneSection(tip)
end
check()
for n=1,3 do addon:ScheduleItemTooltipRefresh(900003);H.settle();check() end
showNative(tip,"item:900003",nil,nil,true);H.settle();check()
''')

    def test_restricted_native_hover_updates_the_same_block_and_recovers_its_style(self):
        self.lua_run(r'''
level = 58
UnitOnTaxi = function() return true end
addon:GetAccountDB().profile.tooltips.compact = true
H.equipped[11], H.equipped[12] = 900001, 900002
addon:RefreshTooltipPlayerContext()
local tip, widgets, secret = GameTooltip, addon.Widgets, {}
issecretvalue = function(value) return value == secret end
local original = rating.GetAdvisoryComparisons
function rating:GetAdvisoryComparisons(context, candidate, scope)
    if candidate.entry.item_id ~= 900003 then return original(self, context, candidate, scope) end
    coroutine.yield()
    return {{id="pre_raid", label="Pre-Raid at 60 (est.)", result={delta=-4,
        replacements={{name="Banked ring",state="bank"}}}}}
end
tip:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 346, -129)
showNative(tip, "item:900013"); H.settle()
local section = assert(tip.__bigBisSection)
assert(section:IsShown(), "Readable in-flight inputs lost their style")
local left, top = tip:GetLeft(), tip:GetTop()
local row, oldSpacer = section.rows[1], section.slot
local width = row.GetStringWidth
row.GetStringWidth = function(self)
    if select(2, section:GetPoint()) == oldSpacer then return secret end
    return width(self)
end
oldSpacer.IsAnchoringSecret = function() return true end
widgets:PositionTooltipSection(tip)
assert(not section:IsShown() and not section:GetPoint() and tip.__bigBisTextSection)
tip:Hide()
assert(not section:GetPoint() and not tip.__bigBisTextSection)
tip.IsAnchoringRestricted = function() return true end
showNative(tip, "item:900003"); H.settle()
local block = assert(tip.__bigBisTextSection)
local index = tip:NumLines()
tip:AddLine("Auction footer"); tip:Show()
includes(tip, "Damage upgrade")
includes(tip, "Pre-Raid at 60 (est.) downgrade")
local function alt(down)
    H.modifiers.alt = down
    H.fireEvent("MODIFIER_STATE_CHANGED", "LALT", down and 1 or 0)
    H.settle()
end
alt(true)
includes(tip, "Banked ring"); includes(tip, "-4 points"); oneSection(tip)
assert(tip.__bigBisTextSection == block and tip:NumLines() == index + 1)
local native = _G["GameTooltipTextLeft" .. index]
local getText, before = native.GetText, native:GetText()
native.GetText = function() return secret end
alt(false)
assert(tip.lines[index] == before and tip.lines[index+1] == "Auction footer")
native.GetText = getText
local setText, previousSignature = native.SetText, block.signature
native.SetText = function() end
addon:ScheduleItemTooltipRefresh(900003); H.settle()
assert(block.signature == previousSignature and native:GetText() == before, "Silent write accepted")
native.SetText = setText
addon:ScheduleItemTooltipRefresh(900003); H.settle()
excludes(tip, "Banked ring"); includes(tip, "Damage upgrade"); oneSection(tip)
assert(tip:GetLeft() == left and tip:GetTop() == top and not tip.rebuilds)
oldSpacer.IsAnchoringSecret, tip.IsAnchoringRestricted = nil, nil
showNative(tip, "item:900003", nil, nil, true); H.settle()
assert(section:IsShown() and not tip.__bigBisTextSection, "Next readable hover stayed plain")
oneSection(tip)
''')

    def test_restricted_anchor_and_shown_reads_cannot_publish_stale_work(self):
        self.lua_run(r'''
local tip, widgets, secret = GameTooltip, addon.Widgets, {}
issecretvalue = function(value) return value == secret end
local function lines(message)
    local out=widgets:TooltipPresentation(); out:AddLine(message); return out.lines
end
tip:SetOwner(owner); tip:AddLine("Native"); tip:Show()
widgets:SetTooltipSection(tip, lines("Before"), "before", false, "a")
local section = tip.__bigBisSection
tip:AddLine("Foreign"); tip:Show()
local oldPoint = section.slot.GetPoint
section.slot.GetPoint = function() return "TOPLEFT", UIParent, "TOPLEFT", secret, 0 end
widgets:PositionTooltipSection(tip)
assert(not section:IsShown() and not section:GetPoint() and tip.__bigBisTextSection)
assert(tip.lines[1] == "Native" and tip.lines[3] == "Foreign")
local before = text(tip)
widgets:QueueTooltipSection(tip, lines("Late"), "late", false, "a", function() return true end)
local shown = tip.IsShown
tip.IsShown = function() return secret end
H.settle()
assert(text(tip) == before and not tip.__bigBisSectionRefresh)
tip.IsShown = function() error("inaccessible shown state") end
widgets:SetTooltipSection(tip, lines("Hidden"), "hidden", false, "a")
assert(text(tip) == before)
tip.IsShown = shown
widgets:QueueTooltipSection(tip, lines("Old owner"), "old", false, "a", function() return true end)
tip:SetOwner(CreateFrame("Button", nil, UIParent))
tip:AddLine("New native"); tip:Show()
GameTooltipTextLeft2.GetPoint = oldPoint
widgets:SetTooltipSection(tip, lines("Current"), "current", false, "b")
H.settle()
includes(tip, "Current"); excludes(tip, "Old owner")
assert(section:IsShown() and not tip.__bigBisTextSection)
''')

    def test_advice_is_inside_native_border_and_uses_its_body_font(self):
        self.lua_run(r'''
addon:GetAccountDB().profile.tooltips.compact=true
H.equipped[11],H.equipped[12]=900001,900002
addon:RefreshTooltipPlayerContext()
showNative(GameTooltip,"item:900003"); H.settle()
GameTooltipTextLeft2:SetFont("Fonts\\CustomBody.ttf",16,"OUTLINE")
showNative(GameTooltip,"item:900003",nil,nil,true); H.settle()
local section=GameTooltip.__bigBisSection
assert(section:GetTop() < GameTooltipTextLeft3:GetBottom(),"Advice overlaps native item content")
H.expectBounded(section,GameTooltip,"Advice must share the native tooltip border")
assert(math.abs(section:GetWidth()-(GameTooltip:GetWidth()-20))<1,"Advice does not follow tooltip width")
for _, row in ipairs(section.rows) do
    if row:IsShown() then
        local path,size,flags=row:GetFont()
        assert(path=="Fonts\\CustomBody.ttf" and size==16 and flags=="OUTLINE","Advice ignored the native body font")
    end
end
includes(GameTooltip,"Damage upgrade")
excludes(GameTooltip,"Blood Ritual Ring")
includes(GameTooltip,"Alt for details")
''')

    def test_restricted_width_and_height_fall_back_and_recover(self):
        for method in ("GetStringWidth", "GetStringHeight", "GetText"):
            with self.subTest(method=method):
                self.lua_run(f'local method = "{method}"\n' + r'''
local widgets, tip, ui = addon.Widgets, GameTooltip, addon.UI
addon:GetAccountDB().profile.tooltips.compact = true
H.equipped[11], H.equipped[12] = 900001, 900002
addon:RefreshTooltipPlayerContext()
local secret = setmetatable({}, {__add = function() error("secret arithmetic") end})
issecretvalue = function(value) return value == secret end
local data = {item_id = 900003, item_link = "item:900003", slot = "Ring"}
local function open()
    tip:Hide()
    tip:SetOwner(owner, "ANCHOR_RIGHT")
    tip:AddLine("Native name")
    tip:AddLine("Native enchant")
    tip:Show()
    assert(ui:AddLevelingGearTooltip(tip, data, "wishlist"))
end
local function checkNative()
    assert(tip.lines[1] == "Native name" and tip.lines[2] == "Native enchant")
    oneSection(tip)
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
end
open()
local section = assert(tip.__bigBisSection)
assert(section:IsShown())
local row = assert(section.rows[1])
local measure = row[method]
row[method] = function() return secret end
open()
if method ~= "GetText" then
    checkNative()
    assert(not section:IsShown() and tip.__bigBisTextSection)
    ui:AddLevelingGearTooltip(tip, data, "wishlist")
    H.settle(); checkNative()
else
    -- The addon owns the value it passes to SetText. Restricted reads do not
    -- prevent positioning when both string measurements remain readable.
    assert(section:IsShown() and #H.errors == 0)
end
row[method] = measure
open(); checkNative(); assert(section:IsShown())

local previous = section.slotText
local spacerLine = tip:NumLines()
local nativeSlot, nativeText = section.slot, section.slot.GetText
tip:AddLine("Another addon's footer")
tip:Show()
if method == "GetText" then section.slot.GetText = function() return secret end
else row[method] = function() return secret end end
local changed = widgets:TooltipPresentation()
changed:AddLine("Big BiS List")
changed:AddLine("Updated advice")
local function queue()
    widgets:QueueTooltipSection(tip, changed.lines, changed:Signature(), false, section.identity, function() return true end)
end
queue(); H.settle()
assert(not section:IsShown())
assert(tip.lines[spacerLine] == (method == "GetText" and previous or ""), "Changed a line without identifying the spacer")
assert(tip.lines[spacerLine + 1] == "Another addon's footer")
if method ~= "GetText" then includes(tip, "Updated advice") end
local count = tip:NumLines()
queue(); H.settle(); checkNative()
assert(tip:NumLines() == count, "Deferred refresh duplicated the fallback")
row[method] = measure
nativeSlot.GetText = nativeText
open(); checkNative(); assert(section:IsShown() and not tip.__bigBisTextSection)
''')

    def test_summary_watch_requires_the_same_readable_hover(self):
        self.lua_run(r'''
local tip, secret = GameTooltip, {}
issecretvalue = function(value) return value == secret end
addon:GetAccountDB().profile.tooltips.compact = false
H.equipped[11], H.equipped[12] = 900001, 900002
addon:RefreshTooltipPlayerContext()
local watch
rating.RequestLevelingSummary = function(_, summary, slots, watcher) watch = watcher end
showNative(tip, "item:900003"); H.settle()
assert(watch and watch.isCurrent(), "Missing live leveling-summary watch")
local shown = tip.IsShown
tip.IsShown = function() return secret end
assert(not watch.isCurrent())
tip.IsShown = function() error("shown state unavailable") end
assert(not watch.isCurrent())
tip.IsShown = shown
local old = watch
showNative(tip, "item:900013"); H.settle()
assert(not old.isCurrent())
local before = text(tip)
old.onReady(); H.settle()
assert(text(tip) == before, "Old summary changed the next item's hover")
''')

    def test_native_refills_do_not_discard_a_current_deferred_publication(self):
        self.lua_run(r'''
local tip, widgets = GameTooltip, addon.Widgets
addon:GetAccountDB().profile.tooltips.compact = true
H.equipped[11], H.equipped[12] = 900001, 900002
addon:RefreshTooltipPlayerContext()
showNative(tip, "item:900003"); H.settle()
local state = tip.__bigBisListState
local forecast = widgets:TooltipPresentation()
forecast:AddLine("Prepared forecast")
widgets:QueueTooltipSection(tip, forecast.lines, forecast:Signature(), false, state.sectionKey,
    function() return tip.__bigBisListState == state end)
for i=1,20 do
    H.now = H.now + .1
    showNative(tip, "item:900003", nil, nil, true)
    H.tick()
end
H.settle()
includes(tip, "Prepared forecast")
assert(tip.lines[1] == "Native name" and not tip.rebuilds)
''')

    def test_each_purpose_gets_its_own_tint_and_uncertainty_is_neutral(self):
        self.lua_run(r'''
local widgets,tip=addon.Widgets,GameTooltip
local out=widgets:TooltipPresentation()
out:AddLine("Protection")
widgets:AddPurposeRows(out,{purposes={
 {id="survival",relation="upgrade",result={delta=7,roleDelta=7,roleDisplaced=4,placement={tier={quality=2}}}},
 {id="threat",relation="downgrade",result={delta=-2,replacements={{name="Threat ring"}}}},
 {id="damage",relation="tie",result={delta=0,placement={tier={quality=5}}}},
 {id="sustained",relation="upgrade",confidence="conditional",result={delta=5,conditional=true,placement={tier={quality=5}}}},
 {id="throughput",relation="downgrade",confidence="conditional",result={delta=-1,conditional=true}},
}})
tip:SetOwner(owner); tip:AddLine("Native item"); tip:Show()
widgets:SetTooltipSection(tip,out.lines,out:Signature(),false,"tints")
local groups=tip.__bigBisSection.groups
assert(groups and #groups==5,"Purpose groups were not styled independently")
local function rgb(group,r,g,b)
 local c=group.fill.colorTexture
 assert(math.abs(c[1]-r)<.01 and math.abs(c[2]-g)<.01 and math.abs(c[3]-b)<.01,"Wrong purpose background")
 assert(c[4]>0 and c[4]<=.15,"Purpose background overwhelms the text")
end
rgb(groups[1],163/255,53/255,238/255)
rgb(groups[2],.92,.66,.63)
rgb(groups[3],1,.80,.38)
rgb(groups[4],.65,.68,.72)
rgb(groups[5],.65,.68,.72)
includes(tip,"Threat downgrade")
excludes(tip,"Threat ring")
for _,row in ipairs(tip.__bigBisSection.rows) do
 if row:IsShown() and row:GetText():find("Survival",1,true) then
  assert(not row:GetText():find("|cff",1,true),"The verdict still carries ranking colors instead of the background")
 end
end
''')

    def test_embedded_updates_preserve_other_addons_lines_and_quiet_period(self):
        self.lua_run(r'''
H.settle()
local widgets,tip=addon.Widgets,GameTooltip
local function presentation(text)
 local out=widgets:TooltipPresentation(); out:AddLine(text); return out
end
tip:SetOwner(owner); tip:AddLine("Native rarity"); tip:AddLine("Auction price")
tip:SetPoint("TOPLEFT",UIParent,"TOPLEFT",400,-150); tip:Show()
local initial=presentation("Protection")
widgets:SetTooltipSection(tip,initial.lines,initial:Signature(),false,"embedded")
tip:AddLine("Other addon footer"); tip:Show()
local top,left=tip:GetTop(),tip:GetLeft()
local changed=presentation("Protection\nSurvivability upgrade\nBeats an item")
widgets:QueueTooltipSection(tip,changed.lines,changed:Signature(),false,"embedded",function() return true end)
H.now=H.now+.1; H.tick()
excludes(tip,"Beats an item")
H.settle()
assert(tip.lines[1]=="Native rarity" and tip.lines[2]=="Auction price" and tip.lines[#tip.lines]=="Other addon footer")
assert(tip:GetTop()==top and tip:GetLeft()==left,"Advice moved the native anchor")
assert(text(tip):find("Beats an item",1,true)<text(tip):find("Other addon footer",1,true))
H.expectBounded(tip.__bigBisSection,tip,"Updated embedded content")
local count=tip:NumLines()
for i=1,20 do widgets:QueueTooltipSection(tip,changed.lines,changed:Signature(),false,"embedded",function() return true end); H.settle() end
assert(tip:NumLines()==count and not tip.__bigBisSectionRefresh and (tip.rebuilds or 0)==0)
''')

    def test_a_color_only_change_publishes_once_after_quiet_time(self):
        self.lua_run(r'''
local widgets,tip=addon.Widgets,GameTooltip
local function advice(displaced)
    local out=widgets:TooltipPresentation()
    widgets:AddPurposeRows(out,{purpose={id="survival"},delta=7,roleDelta=7,roleDisplaced=displaced})
    return out
end
tip:SetOwner(owner);tip:AddLine("Native item");tip:Show()
local purple,blue=advice(4),advice(100)
assert(purple:Signature()~=blue:Signature(), "A tier-only change must invalidate the presentation")
widgets:SetTooltipSection(tip,purple.lines,purple:Signature(),false,"color change")
local section=tip.__bigBisSection
local publishedAt=section.publishedAt
local textWhenPurple=text(tip)
local function enqueue()
    widgets:QueueTooltipSection(tip,blue.lines,blue:Signature(),false,"color change",function() return true end)
end
enqueue()
H.now=H.now+.1;H.tick()
assert(section.publishedAt==publishedAt and section.groups[1].accent.colorTexture[1]>0)
H.settle()
local updatedAt=section.publishedAt
assert(updatedAt>=publishedAt+.8 and section.groups[1].accent.colorTexture[1]==0)
assert(text(tip)==textWhenPurple, "The upgrade sentence changed with the tier")
for i=1,5 do enqueue();H.settle() end
assert(section.publishedAt==updatedAt and (tip.rebuilds or 0)==0)
''')

    def test_cold_style_is_staged_offscreen_and_cancels_on_close(self):
        self.lua_run(r'''
local widgets, tip = addon.Widgets, GameTooltip
H.settle()
local clock, measures = 0, 0
debugprofilestop = function() return clock end
InCombatLockdown = function() return true end
local function open()
    tip:SetOwner(owner); tip:AddLine("Native item"); tip:Show()
    local initial = widgets:TooltipPresentation()
    initial:AddLine("Previous advice")
    widgets:SetTooltipSection(tip, initial.lines, initial:Signature(), false, "staged")
end
open()
local create = CreateFrame
CreateFrame = function(kind, name, parent, ...)
    local frame = create(kind, name, parent, ...)
    if parent == tip then
        local font = frame.CreateFontString
        function frame:CreateFontString(...)
            local row = font(self, ...)
            for _, method in ipairs({"GetStringWidth", "GetStringHeight"}) do
                local original = row[method]
                row[method] = function(...)
                    clock, measures = clock + .04, measures + 1
                    return original(...)
                end
            end
            return row
        end
    end
    return frame
end
local full = widgets:TooltipPresentation()
full:AddLine("Big BiS List")
for i = 1, 27 do full:AddLine("New advice line " .. i) end
local function queue()
    widgets:QueueTooltipSection(tip, full.lines, full:Signature(), true, "staged", function()
        return tip:IsShown()
    end, true, true)
end
local function advance()
    local before = clock
    H.now = H.now + 1/60; H.tick()
    assert(clock - before <= .5001, "Styled rows consumed too much of one frame")
end
queue(); advance()
assert(measures > 0 and measures < 27)
includes(tip, "Previous advice"); excludes(tip, "New advice line")
tip:Hide()
local count = measures
advance()
assert(measures == count and not rating.workScheduled and not tip.__bigBisSectionRefresh)
open(); queue()
for _ = 1, 30 do advance() end
includes(tip, "New advice line 27"); excludes(tip, "Previous advice")
oneSection(tip)
assert(not rating.workScheduled and not tip.__bigBisSectionRefresh)
''')

    def test_reservation_atlas_cell_is_transparent(self):
        with Image.open(Path(__file__).resolve().parents[1] / "assets/ui-icons.tga") as atlas:
            self.assertEqual(atlas.size, (256, 256))
            self.assertEqual(atlas.convert("RGBA").crop((224, 224, 256, 256)).getchannel("A").getextrema(), (0, 0))

    def test_moved_native_slot_clears_without_erasing_another_addon(self):
        self.lua_run(r'''
local widgets,tip=addon.Widgets,GameTooltip
tip:SetOwner(owner);tip:AddLine("Native item");tip:Show()
local out=widgets:TooltipPresentation();out:AddLine("Protection")
widgets:SetTooltipSection(tip,out.lines,out:Signature(),false,"move")
local section=tip.__bigBisSection
local reservation=section.slotText
section.slot:SetText("Other addon inserted price")
tip:AddLine(reservation)
-- Clear can run before the next native Show/position callback.
widgets:ClearTooltipSection(tip)
assert(not section:IsShown())
assert(tip.lines[1]=="Native item" and tip.lines[2]=="Other addon inserted price")
for _,line in ipairs(tip.lines) do assert(line~=reservation,"An orphan reservation leaves a blank block") end
''')

    def test_pooled_rows_keep_rarity_names_and_hide_old_spec_icons(self):
        self.lua_run(r'''
local widgets,tip=addon.Widgets,GameTooltip
local getContext=addon.GetTooltipPlayerContext
addon.GetTooltipPlayerContext=function() return {class="Paladin",specs={{name="Protection",icon=10101}}} end
RAID_CLASS_COLORS={PALADIN={r=1,g=.5,b=.7}}
local out=widgets:TooltipPresentation()
widgets:AddTooltipSpec(out,"Paladin","Protection")
widgets:AddPurposeRows(out,{status="upgrade",delta=2,replacements={
 {name="Green ring",item_link="|cnIQ2:|Hitem:1|h[Green ring]|h|r"},
 {name="Purple ring",item_link="|cffa335ee|Hitem:2|h[Purple ring]|h|r"},
}}, nil, true)
tip:SetOwner(owner);tip:AddLine("Native item");tip:Show()
widgets:SetTooltipSection(tip,out.lines,out:Signature(),true,"first")
local section=tip.__bigBisSection
assert(section.rows[1].icon:IsShown() and section.rows[1].icon:GetTexture()==135893)
assert(section.rows[1].textColor[2]==.5)
assert(section.rows[4]:GetText()=="|cnIQ2:Green ring|r")
assert(section.rows[5]:GetText()=="|cffa335eePurple ring|r")
local plain=widgets:TooltipPresentation();plain:AddLine("Stats unavailable")
widgets:SetTooltipSection(tip,plain.lines,plain:Signature(),false,"second")
assert(not section.rows[1].icon:IsShown() and not section.rows[2]:IsShown())
assert(not section.groups[1]:IsShown())
H.expectBounded(section,tip,"Recycled compact section")
addon.GetTooltipPlayerContext=getContext
''')


if __name__ == "__main__":
    unittest.main()
