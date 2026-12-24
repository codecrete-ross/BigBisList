"""Visible Forever advice and Equipment Manager regressions."""

import os
import subprocess
import unittest
from tempfile import TemporaryDirectory

from tests.test_addon_runtime_lua import find_lua51
from tests.test_forever_preparation import SERIALIZE
from tests.test_forever_tooltips import FIXTURE
from tools.forever_regression import TimingThresholdMiss
from tools.project import ADDON_DIR


class ForeverEquipmentAdviceTests(unittest.TestCase):
    def replay(self, body):
        result = subprocess.run(
            [find_lua51(), "-"], cwd=ADDON_DIR, timeout=90, capture_output=True, encoding="utf-8",
            input="local fullCatalog=true\n" + FIXTURE + GEAR + body +
            "\nassert(#H.errors==0, table.concat(H.errors,'\\n'))",
        )
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        return result.stdout

    def test_unchanged_owned_variant_preserves_scoring_through_relog(self):
        with TemporaryDirectory() as directory:
            path = os.path.join(directory, "owned.lua")
            for mode in ("seed", "reload", "relog"):
                with self.subTest(mode=mode):
                    result = subprocess.run(
                        [find_lua51(), "tests/replay_forever_preparation.lua", "60", "By Slot",
                         "-" if mode == "seed" else path, path if mode == "seed" else "-", "-", "180",
                         "71427", "-", "default", mode, os.environ.get("BBL_FOREVER_RUNTIME_ROOT") or str(ADDON_DIR),
                         "variant-retry"],
                        env={**os.environ, "BBL_SAVED_VIEWPORT_REPORT_ONLY": "1"},
                        cwd=ADDON_DIR, timeout=180, capture_output=True, encoding="utf-8",
                    )
                    self.assertEqual(result.returncode, 0, mode + result.stderr + result.stdout[-600:])
                    if mode != "seed":
                        self.assertIn("candidate_scans=0 score_calls=0", result.stdout)
                        self.assertRegex(result.stdout, r"cached_viewport_target_met=(true|false)")
                        if "cached_viewport_target_met=false" in result.stdout:
                            timings = [line for line in result.stdout.splitlines()
                                       if "validated_cached_viewport_ms=" in line or line.startswith("active_addon_p95_ms=")]
                            raise TimingThresholdMiss("Cached BiS List missed the 100 ms viewport target. " + " ".join(timings))

    def test_spell_event_order_keeps_automatic_and_manual_selections(self):
        root = os.environ.get("BBL_FOREVER_RUNTIME_ROOT") or str(ADDON_DIR)
        result = subprocess.run(
            [find_lua51(), "tests/replay_forever_native_talent_routes.lua", root, "spell-order", "71427", "-"],
            cwd=ADDON_DIR, timeout=90, capture_output=True, encoding="utf-8",
        )
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)

    def test_identical_text_does_not_validate_a_stale_revision(self):
        self.replay(r"""
gear[10]=nil
ui.currentOwned=ui:BuildOwnedItems(false)
showNative(GameTooltip,"item:226970","GetInventoryItem",{"player",9})
H.settle()
local state=assert(GameTooltip.__bigBisListState)
local probe=dofile("tests/forever_publication_probe.lua")(addon,GameTooltip)
local lines=(state.expanded and state.expandedAdvice or state.normalAdvice).lines
probe:dispatch(state, {}, "queued", H.now-1)
probe:dispatch(state, lines, "queued", H.now)
probe:dispatch(state, lines, "paint", H.now+0.05)
probe:observe(0)
assert(probe.firstLayout[probe.final].queued==H.now and probe.firstLayout[probe.final].paint==H.now+0.05)
local original=assert(probe.final)
local function compare(link, purpose)
    probe:comparison(state,{class=state.player.class,spec=state.player.spec,purpose={id=purpose}},
        {facts={id=state.itemId},item_link=link},{delta=1},H.now)
end
compare("item:226970:1234","damage")
compare(state.link,"threat")
assert(not next(probe.decisions))
compare(state.link,"damage")
assert(next(probe.decisions))
addon.ForeverScoring:Invalidate()
probe:observe(50)
assert(probe.final==original)
state.revision=addon.ForeverScoring.revision
probe:observe(200)
assert(not probe.firstLayout[probe.final])
assert(probe.final~=original and probe.seen[probe.final]==200 and probe.seen[original]==0)
""")

    def test_conditions_survive_other_situations(self):
        self.replay(r"""
local tested, specs = 0, {}
for class, profiles in pairs(BigBiSListData.published_gear.profiles) do
    for spec, phases in pairs(profiles) do
        for _, claims in pairs(phases.PR or {}) do
            for _, claim in ipairs(claims) do
                if claim.guide_rank == "BiS" and claim.condition then
                    tested = tested + 1
                    specs[class .. "/" .. spec] = true
                    for _, expanded in ipairs({false, true}) do
                        local out = addon.Widgets:TooltipPresentation()
                        addon.Widgets:AddGuideRecommendation(out, {recommendation=claim, rows={{label="Build"}}}, expanded)
                        assert(out.lines[1].values[1]:find(claim.guide_rank,1,true))
                        assert(out.lines[#out.lines].values[1]:find(claim.condition,1,true))
                    end
                end
            end
        end
    end
end
local count=0
for _ in pairs(specs) do count=count+1 end
assert(tested>=143 and count>=15, tested.." conditions in "..count.." specs")
""")

    def test_prior_format_retains_decisions_and_rebuilds_bracer_text_on_hover(self):
        probe = r"""
gear[10]=nil
local highlights=addon.AcquisitionHighlights
local scorer=assert(addon.ForeverScoring)
local score,calls=assert(scorer.ScoreLoadout),0
function scorer.ScoreLoadout(...) calls=calls+1; return score(...) end
"""
        for previous, interrupt in ((5, False), (6, False), (5, True), (6, True)):
            with self.subTest(previous=previous, interrupt=interrupt):
                saved = self.replay(probe + "rating.adviceFormatVersion=" + str(previous) + r"""
ui:PrepareRememberedWorkspace()
H.settle()
assert(calls>0,"Cold equipment preparation did not reach the scoring probe")
local prior=assert(highlights.warm)
assert(prior.entries["0:1"] and prior.entries["0:1"].tooltip,"Missing original bag model")
assert(prior.entries["equipment:9"] and prior.entries["equipment:9"].tooltip,"Missing original equipped model")
""" + SERIALIZE)
                reopen = "local interrupt=" + ("true" if interrupt else "false") + "\n"
                self.replay(probe + reopen + "addon:GetCharacterDB().guideComparisons=" + saved + r"""
ui:PrepareRememberedWorkspace()
H.settle()
assert(calls==0,"Repeated scoring during a formatting upgrade")
local warm=assert(highlights.warm)
for _,id in ipairs({"0:1","equipment:9"}) do
    local entry=assert(warm.entries[id],id)
    assert(entry.decisionOnly and not entry.tooltip,"Restored stale bracer text for "..id)
end
showNative(GameTooltip,"item:226970","GetInventoryItem",{"player",9})
showNative(ItemRefTooltip,"item:280061","GetBagItem",{0,1})
H.settle()
includes(GameTooltip,"Spike Crested Bracers may rate higher")
includes(ItemRefTooltip,"When you need hit")
for _,tip in ipairs({GameTooltip,ItemRefTooltip}) do
    includes(tip,"7 to 6 pieces · 6-piece Soulforge Armor bonus retained")
end
assert(calls==0,"Hover rescored an existing comparison after the text format changed")
-- Reopen equipment while compact, and reopen the bag with Alt held.
showNative(GameTooltip,"item:226970","GetInventoryItem",{"player",9})
ItemRefTooltip:Hide()
H.settle()
includes(GameTooltip,"6-piece Soulforge Armor bonus retained")
assert(calls==0,"Compact rehover scored before Alt")
local function alt(down)
    H.modifiers.alt=down
    H.fireEvent("MODIFIER_STATE_CHANGED","LALT",down and 1 or 0)
    if not ItemRefTooltip:IsShown() then
        showNative(ItemRefTooltip,"item:280061","GetBagItem",{0,1})
        if interrupt then
            -- Neither queued expansion has been allowed a frame yet.
            for _,tip in ipairs({GameTooltip,ItemRefTooltip}) do
                assert(tip.__bigBisListState.job,"Expected a queued Alt explanation")
                tip:Hide()
            end
            showNative(GameTooltip,"item:226970","GetInventoryItem",{"player",9})
            showNative(ItemRefTooltip,"item:280061","GetBagItem",{0,1})
        end
    end
    H.settle()
    for _,tip in ipairs({GameTooltip,ItemRefTooltip}) do
        oneSection(tip)
        local state=assert(tip.__bigBisListState)
        assert(state.expanded==down and state.expandedAdvice and not state.requestExpansion,
            tip==GameTooltip and "Alt after compact rehover" or "Alt held during rehover")
        includes(tip,"6-piece Soulforge Armor bonus retained")
    end
end
alt(true)
local expandedCalls=calls
alt(false)
alt(true)
assert(calls==expandedCalls,"Toggling Alt repeated a completed explanation")
""")

    def test_prior_advice_recovers_only_valid_compatible_text(self):
        self.replay(r"""
gear={}
local highlights=addon.AcquisitionHighlights
local version=rating.adviceFormatVersion
rating.adviceFormatVersion=5
ui:PrepareRememberedWorkspace()
H.settle()
local prior=assert(highlights.warm)
local bag=assert(prior.entries["0:1"])
-- Isolate the old-format reader from this fixture's missing native armor.
rating.inventory.bySource["0:1"].status=nil
assert(bag.tooltip,"Missing original bag presentation")
rating.adviceFormatVersion=version
local v5=assert(rating:AdviceScope(prior.owned,prior.player,bag,5))
local v6=assert(rating:AdviceScope(prior.owned,prior.player,bag,6))
local bagKey=rating:SavedInputKey(bag.kind,bag.sourceId,bag.link,bag.guid)
local records,read=rating.SavedScopeRecords,rating.ReadAdvice
-- Isolate a non-set, unranked copy that would normally reuse old text.
function rating:GetPublishedSituations() end
local mode,seen
function rating:SavedScopeRecords(root, scope)
    if scope==v6 then
        if mode=="broken scope" then return 31 end
        if mode=="stale inputs" then return {[bagKey]=true} end
    end
    return records(self,root,scope)
end
function rating:ReadAdvice(owned,scope,key,...)
    if scope==v6 and key==bagKey then seen.invalid=true; return end
    local item,inputs=read(self,owned,scope,key,...)
    if scope==v5 and key==bagKey and item then
        seen.valid=true
        item.unavailable=mode=="unavailable"
    end
    return item,inputs
end
for _,case in ipairs({"compatible","unavailable","stale inputs","broken scope"}) do
    mode,seen=case,{}
    highlights.warm=nil
    highlights:WarmOwnedAdvice(ui.currentOwned)
    H.settle()
    local entry=assert(highlights.warm.entries["0:1"],case)
    assert(seen.valid and (not not seen.invalid)==(case=="stale inputs"),"Wrong fallback for "..case)
    if case=="unavailable" then
        assert(entry.decisionOnly and entry.unavailable and not entry.tooltip,"Reused an old generic blocker")
    else
        assert(entry.tooltip and not entry.decisionOnly,"Dropped a compatible tooltip for "..case)
    end
end
""")

    def test_short_tip_preserves_exact_soulforge_family_when_the_bonus_changes(self):
        self.replay(r"""
local function check(wrist, covered)
    ui.currentOwned=ui:BuildOwnedItems(false)
    showNative(GameTooltip,"item:"..wrist,"GetInventoryItem",{"player",9})
    showNative(ItemRefTooltip,"item:280061","GetBagItem",{0,1})
    H.settle()
    for _,tip in ipairs({GameTooltip,ItemRefTooltip}) do
        oneSection(tip)
        local test=covered and includes or excludes
        test(tip,"7 to 6 pieces · 6-piece Soulforge Armor bonus retained")
    end
    includes(GameTooltip,"Big BiS List Equipped")
    excludes(GameTooltip,"Pre-Raid downgrade")
    excludes(GameTooltip,"Guide BiS")
    includes(ItemRefTooltip,"When you need hit")
    H.fireEvent("EQUIPMENT_SWAP_PENDING")
    gear[1]=nil
    H.fireEvent("PLAYER_EQUIPMENT_CHANGED",1,false)
    H.fireEvent("EQUIPMENT_SWAP_FINISHED",true,3)
    H.settle()
    if covered then
        includes(ItemRefTooltip,"Pre-Raid downgrade")
        local shown=text(ItemRefTooltip)
        local warning="Loses 6-piece Soulforge Armor bonus"
        assert(select(2,shown:gsub("Loses 6%-piece Soulforge Armor bonus",""))==1,shown)
        assert(shown:find(warning,1,true)<shown:find("Retribution",1,true),shown)
        includes(ItemRefTooltip,"Soulforge Bracers")
        includes(ItemRefTooltip,"Threat downgrade")
        includes(ItemRefTooltip,"Sustain downgrade")
        includes(ItemRefTooltip,"Throughput downgrade")
        excludes(ItemRefTooltip,"Need Armor")
        includes(ItemRefTooltip,"Armor unavailable for Spike Crested Bracers")
        assert(select(2,shown:gsub("Soulforge Armor bonus value uncertain",""))==1,shown)
        excludes(ItemRefTooltip,"Effect unmodeled")
    else
        excludes(ItemRefTooltip,"Loses 6-piece Soulforge Armor bonus")
        includes(ItemRefTooltip,"Pre-Raid best owned")
    end
end
-- One 22088 and six similarly named pieces from a different family.
gear[9],gear[10]=22088,nil
check(22088,false)
H.fireEvent("EQUIPMENT_SWAP_PENDING")
gear={[1]=22091,[3]=22093,[5]=22089,[6]=22086,[7]=22092,[8]=22087,[9]=22088}
for slot in pairs(gear) do H.fireEvent("PLAYER_EQUIPMENT_CHANGED",slot,true) end
H.fireEvent("EQUIPMENT_SWAP_FINISHED",true,4)
H.settle()
check(22088,true)
""")

    def test_raid_conditional_swap_preserves_threshold_without_assigning_points(self):
        self.replay(r'''
addon:SetContentMode("endgame")
addon:SetSelection("Paladin","Retribution","raid-1","By Slot")
gear[10]=nil
C_Container.GetContainerNumSlots=function() return 0 end
local row={item_id=10333,item_link="item:10333",stat_identity="10333",phase="raid-1",class="Paladin",spec="Retribution",slot="Wrist"}
local state={class=row.class,spec=row.spec,slot=row.slot,phase="raid-1",raidPhysical="Wrist",origin={model={entries={{data=row}}}}}
local function verify(text)
    ui.currentOwned=ui:BuildOwnedItems(false)
    local result=assert(ui:RaidSwap(row,ui.currentOwned,true,"damage"),"missing conditional evidence")
    assert(not result.delta and result.setNote==text)
    local check={job=true,results={["10333"]=result}}
    assert(not ui:ProjectRaidCheck(row,{},check,{availableNow=true}))
    assert(not row.raidDelta and ui:RaidSwapText(row):find(text,1,true))
    local explicit=ui:RaidComparisonRows(state)[1]
    assert(not explicit.comparison.score_delta and ui:RaidSwapText(explicit):find(text,1,true))
end
verify("7 to 6 pieces · 6-piece Soulforge Armor bonus retained")
gear[1]=nil
verify("Loses 6-piece Soulforge Armor bonus")
''')

    def test_two_stationary_tooltips_and_set_reversal(self):
        self.replay(r"""
gear[10]=nil
ui.currentOwned=ui:BuildOwnedItems(false)
local held, ready = rating.GetHeldComparison, {}
function rating:GetHeldComparison(context, copy, ...)
    local result=held(self,context,copy,...)
    if context.spec=="Retribution" and result and result.delta then ready[copy.facts.id]=H.now end
    return result
end
showNative(GameTooltip,"item:226970","GetInventoryItem",{"player",9})
showNative(ItemRefTooltip,"item:280061","GetBagItem",{0,1})
includes(GameTooltip,"Set bonus")
includes(ItemRefTooltip,"When you need hit")
local function frame() H.now=H.now+1/60; H.tick() end
frame()
assert(ready[226970] and ready[280061])
includes(GameTooltip,"Pre-Raid equipped")
includes(GameTooltip,"Spike Crested Bracers may rate higher")
includes(ItemRefTooltip,"Pre-Raid best owned")
includes(ItemRefTooltip,"Possible improvement over Soulforge Bracers")
for _, tip in ipairs({GameTooltip,ItemRefTooltip}) do
    includes(tip,"7 to 6 pieces · 6-piece Soulforge Armor bonus retained")
    local shown=H.tooltipText(tip)
    assert(select(2,shown:gsub("bonus retained",""))==1,shown)
    oneSection(tip)
end
H.fireEvent("EQUIPMENT_SWAP_PENDING")
gear[1]=nil
H.fireEvent("PLAYER_EQUIPMENT_CHANGED",1,false)
frame()
excludes(GameTooltip,"Spike Crested Bracers may rate higher")
excludes(ItemRefTooltip,"Pre-Raid best owned")
H.fireEvent("EQUIPMENT_SWAP_FINISHED",true,3)
H.settle()
includes(GameTooltip,"Pre-Raid best owned")
includes(ItemRefTooltip,"Pre-Raid downgrade")
includes(ItemRefTooltip,"Loses 6-piece Soulforge Armor bonus")
excludes(GameTooltip,"7 to 6")
local shown=H.tooltipText(ItemRefTooltip)
assert(select(2,shown:gsub("Loses 6%-piece Soulforge Armor bonus",""))==1,shown)
assert(shown:find("Loses 6-piece",1,true)<shown:find("Retribution",1,true),shown)
local state=assert(GameTooltip.__bigBisListState)
assert(not state.expandedAdvice and state.requestExpansion)
H.modifiers.alt=true
H.fireEvent("MODIFIER_STATE_CHANGED","LALT",1)
H.settle()
assert(state.expandedAdvice and state.expanded and not state.requestExpansion)
includes(GameTooltip,"Pre-Raid best owned")
""")

    def test_hypothetical_copy_is_not_the_worn_item(self):
        self.replay(r"""
gear[10]=nil
ui.currentOwned=ui:BuildOwnedItems(false)
showNative(GameTooltip,"item:226970","GetLootItem",{1})
H.settle()
includes(GameTooltip,"Additional copy")
excludes(GameTooltip,"Big BiS List Equipped")
excludes(GameTooltip,"Pre-Raid equipped")
includes(GameTooltip,"Set bonus")
""")

    def test_six_frames_one_reconciliation_and_recovery(self):
        self.replay(r"""
local build, invalidate, warm = ui.BuildOwnedItems, addon.ForeverScoring.Invalidate, addon.AcquisitionHighlights.WarmOwnedAdvice
ui.currentOwned=ui:BuildOwnedItems(false)
H.settle()
local builds, invalidations, requests=0,0,0
function ui:BuildOwnedItems(...) builds=builds+1; return build(self,...) end
function addon.ForeverScoring:Invalidate(...) invalidations=invalidations+1; return invalidate(self,...) end
function addon.AcquisitionHighlights:WarmOwnedAdvice(...) requests=requests+1; return warm(self,...) end
local function frame(fps) H.now=H.now+1/fps; H.tick() end
local original={}
for slot,id in pairs(gear) do original[slot]=id end
local rounds=0
-- At four changes per second the burst outlasts the missing-finish
-- timeout. The last two slots still belong to this same switch.
for _,fps in ipairs({4,20,60,144}) do
    for _,combat in ipairs({false,true}) do
        InCombatLockdown=function() return combat end
        H.fireEvent("EQUIPMENT_SWAP_PENDING")
        for _,slot in ipairs({1,3,5,6,7,8}) do
            gear[slot]=combat and original[slot] or nil
            H.fireEvent("PLAYER_EQUIPMENT_CHANGED",slot,combat)
            H.fireEvent("BAG_UPDATE",0)
            H.fireEvent("BAG_UPDATE_DELAYED")
            frame(fps)
            assert(builds==rounds and invalidations==rounds and requests==rounds,"intermediate equipment work")
        end
        H.fireEvent("EQUIPMENT_SWAP_FINISHED",true,4)
        H.settle()
        rounds=rounds+1
        assert(builds==rounds and invalidations==rounds and requests==rounds)
        assert(not ui.ownershipUpdating and not ui.ownershipCheck)
    end
end
InCombatLockdown=function() return false end
H.fireEvent("EQUIPMENT_SWAP_PENDING")
H.fireEvent("EQUIPMENT_SWAP_FINISHED",false)
H.settle()
assert(not ui.ownershipUpdating and builds==rounds)
H.fireEvent("EQUIPMENT_SWAP_PENDING")
gear[3]=nil
H.fireEvent("PLAYER_EQUIPMENT_CHANGED",3,false)
H.now=H.now+1.1; H.settle()
assert(not ui.ownershipUpdating and builds==rounds+1)
H.fireEvent("EQUIPMENT_SWAP_PENDING")
gear[3]=original[3]
local link=GetInventoryItemLink
GetInventoryItemLink=function(_,slot) if slot~=3 then return link(_,slot) end end
H.fireEvent("PLAYER_EQUIPMENT_CHANGED",3,true)
H.fireEvent("EQUIPMENT_SWAP_FINISHED",true,5)
frame(60)
assert(ui.ownershipUpdating and builds==rounds+1)
GetInventoryItemLink=link
H.now=H.now+.1; H.settle()
assert(not ui.ownershipUpdating and builds==rounds+2)
gear[3]=nil
H.fireEvent("PLAYER_EQUIPMENT_CHANGED",3,false)
H.settle()
assert(builds==rounds+3 and not ui.currentOwned.equippedSlots.Shoulder)
""")


GEAR = r"""
level,detected=60,"Retribution"
H.usePaladinReferenceTalents(detected)
addon:GetAccountDB().profile.tooltips.compact=true
addon:RefreshTooltipPlayerContext()
addon:InitUIEvents()
local gear={[1]=226976,[3]=226969,[5]=226973,[6]=226971,[7]=226972,[8]=226974,[9]=226970,[10]=226975}
GetInventoryItemID=function(_,s) return gear[s] end
GetInventoryItemLink=function(_,s) if gear[s] then return "item:"..gear[s] end end
C_Container={
    GetContainerNumSlots=function(b) return b==0 and 1 or 0 end,
    GetContainerItemInfo=function() return {itemID=280061,hyperlink="item:280061",stackCount=1} end,
    GetContainerItemLink=function(b,s) if b==0 and s==1 then return "item:280061" end end,
}
"""
