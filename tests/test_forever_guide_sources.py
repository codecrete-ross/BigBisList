"""Endgame browsing and demand-driven personal assessments on the full catalog."""

from collections import defaultdict
import subprocess
import unittest

from tests.test_addon_runtime_lua import find_lua51
from tests.test_forever_guide_performance import SETUP
from tools import forever_published_bis as inventory
from tools.generate_lua import forever_items
from tools.project import ADDON_DIR, ROOT, load_json


class GuideSourceTests(unittest.TestCase):
    def replay(self, case):
        result = subprocess.run(
            [find_lua51(), "-"], cwd=ADDON_DIR, timeout=120, encoding="utf-8", capture_output=True,
            input=SETUP + f'local case="{case}"\n' + REPLAY,
        )
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        return result.stdout

    def test_guide(self):
        self.replay("guide")

    def test_search(self):
        self.replay("search")

    def test_specs(self):
        # Compare the full visible claim inventory, including suffix identities,
        # against the source for this cycle. A fixed minimum BiS count can pass
        # both a missing neighbor and a duplicate.
        groups = defaultdict(list)
        for line in self.replay("specs").splitlines():
            if line.startswith("pick\t"):
                _, profile, purpose, claim, identity, slot, label = line.split("\t")
                groups[profile, purpose].append((claim, identity, slot, label))
        source, review = load_json(ROOT / inventory.SNAPSHOT), load_json(ROOT / inventory.REVIEW)
        items, _ = forever_items(load_json(ROOT / inventory.CANONICAL / "items.json")["items"], [])
        expected = inventory.expected_rows(
            source, review, inventory.bind_factions(items, review),
            load_json(ROOT / inventory.CANONICAL / "guide_equipment.json"),
            variants=inventory.reviewed_variants(ROOT))["Alliance"]
        self.assertEqual({profile for profile, purpose in groups},
                         {profile for profile, phase in expected if phase == "PR"})
        self.assertEqual(len(groups), 36)
        for (profile, purpose), rows in groups.items():
            cases = expected[profile, "PR"]
            claims = cases["all"]
            with self.subTest(profile=profile, purpose=purpose):
                self.assertCountEqual(rows, [(key, claims[key][-1], claims[key][0], claims[key][7])
                                             for key in inventory.row_groups(cases)["all"]])

    def test_automatic_comparisons_have_a_separate_owner_and_reuse_current_results(self):
        self.replay("automatic")

    def test_upgrades(self):
        self.replay("upgrades")

    def test_cancel(self):
        self.replay("cancel")

    def test_dungeons(self):
        self.replay("dungeons")

    def test_advisor(self):
        self.replay("advisor")


REPLAY = r"""
level=60
selection.mode,selection.phase,selection.tab="endgame","PR","By Slot"
addon:RefreshTooltipPlayerContext()

-- Hold the optional background queue at its scheduling boundary for passive
-- navigation, manual runs and cancellation. Exercise ordinary scheduling in
-- a separate fresh process and attribute every evaluation to its owner.
local scheduled, automatic=0, case=="automatic"
local schedule=ui.ScheduleRemainingGear
function ui:ScheduleRemainingGear(scope)
    scheduled=scheduled+1
    if automatic then return schedule(self,scope) end
    scope.paused=true
end
local scores,requests,packed=0,0,0
local score=addon.ForeverScoring.ScoreLoadout
addon.ForeverScoring.ScoreLoadout=function(...)
    if automatic then
        assert(rating.work and rating.work.owner=="Compare remaining","unexpected passive scoring")
    end
    scores=scores+1
    return score(...)
end
local compare=rating.CompareOnce
function rating:CompareOnce(...) requests=requests+1; return compare(self,...) end
local get=rating.GetPackedGuide
function rating:GetPackedGuide(...) packed=packed+1; return get(self,...) end
local function check(label)
    H.settle()
    assert(#H.errors==0,table.concat(H.errors,"\n"))
    local target=ui.currentWorkspaceTarget
    local request=target and target.request
    assert(request and not request.error)
    return request
end
ui:Open()
local request=check("open")
assert(ui.showAlternatives:IsVisible())
if case=="advisor" then
    ui:SetTab("Equipped");check("My Gear")
    assert(ui.gearFrame.countButtons[4]:IsVisible())
    ui.gearFrame.countButtons[4]:Click();check("select")
elseif case=="guide" then
    assert(ui:GetRecommendationSource("PR")=="guide")
    for _,row in ipairs(request.data.rows) do assert(row.published_pick) end
    ui.topThreeButton:Click();check("top")
    assert(requests==0 and scores==0 and packed==0)
    ui:ChooseRecommendationSource(nil,"Wrist")
    request=check("slot")
    for _,row in ipairs(request.data.rows) do assert(row.published_pick or row.slot=="Wrist") end
    local old=assert(ui.currentWorkspaceTarget.filters.alternativeSlots)
    assert(old.Wrist and not ui:GetExpandedRecommendationSlots({class="Mage",spec="Frost",phase="PR"}))
    ui:ChooseRecommendationSource(nil,"Wrist")
    check("collapse")
    assert(old.Wrist and not ui.currentWorkspaceTarget.filters.alternativeSlots)
    ui.showAlternatives:Click()
    request=check("all")
    assert(ui.showAlternatives.selected)
    assert(packed>0 and requests==0 and scores==0)
    ui.showAlternatives:Click();check("guide restored")
    assert(not ui.showAlternatives.selected)
elseif case=="search" then
    for _,query in ipairs({"280061","item:280061","Bracers",""}) do
        local filters=ui:GetFilters()
        filters.searchText=query
        ui:ApplySearchDraft(filters);check(query)
    end
    assert(requests==0 and scores==0)
elseif case=="upgrades" then
    assert(request.upgradeScope and #request.upgradeScope.rows>0)
    ui.checkUpgradesButton:Click();check("upgrades")
    assert(requests>0)
end
local function visible()
    local rows,headers={},{}
    for _,entry in ipairs(ui.renderModel.entries or {}) do
        if entry.kind=="row" then rows[#rows+1]=entry.data end
        if entry.kind=="section" then headers[entry.title]=entry end
    end
    return rows,headers
end
if case=="guide" then
    local rows=visible()
    local bySlot={}
    for _,row in ipairs(rows) do
        assert(row.published_pick)
        local claims=bySlot[row.slot] or {}
        bySlot[row.slot]=claims
        claims[#claims+1]=row.published_pick.order
    end
    for slot,claims in pairs(bySlot) do
        for i=2,#claims do assert(claims[i]>=claims[i-1],slot) end
    end
    assert(#rows>0 and requests==0 and scores==0)
    assert(addon:GetCharacterDB().recommendationSources.PR=="guide")
    ui:SetViewStateValue("By Slot","groupBy","activity");check("activities")
    ui:SetViewStateValue("By Slot","groupBy","slot");check("slots")
    assert(requests==0 and scores==0)
elseif case=="search" then
    local scroll=ui.contentScroll
    scroll:SetVerticalScroll(240);H.settle()
    local start=scroll:GetVerticalScroll()
    local filters=ui:GetFilters()
    filters.searchText="item:280061"; ui:ApplySearchDraft(filters);check("exact")
    local rows,headers=visible()
    assert(#rows>=1 and headers["Guide recommendations"])
    for _,row in ipairs(rows) do assert(row.item_id==280061) end
    filters.searchText=""; ui:ApplySearchDraft(filters);check("return")
    assert(start>0 and math.abs(scroll:GetVerticalScroll()-start)<1)
    assert(requests==0 and scores==0 and packed==0)
elseif case=="upgrades" or automatic then
    local done=request.upgradeScope
    assert(scheduled>0 and requests>0 and scores>0 and not done.job and next(done.results))
    local unique,verified,held={},0,0
    for _,row in ipairs(done.rows) do
        local key=row.stat_identity or row.variant_id or tostring(row.item_id)
        local status=assert(done.states[key],key)
        if not unique[key] then
            unique[key]=true
            local answer=done.results[key]
            if status=="compared" then
                assert(answer and type(answer.delta)=="number")
                verified=verified+1
            else
                assert(status=="excluded" or status=="held" and done.reasons[key],status)
                held=held+1
            end
        end
    end
    assert(verified>0 and done.done==verified and done.totals.compared==verified)
    assert(done.totals.remaining==0 and done.totals.pending==0 and held==done.totals.held+done.totals.excluded)
    local before=scores
    ui:SetViewStateValue("By Slot","sort","best_upgrade");check("sort")
    ui:SetFilter("hideWorseThanOwned",true);check("hide")
    ui:SetViewStateValue("By Slot","availableNow",true);check("available")
    local rows=visible()
    assert(before==scores)
    if automatic then
        assert(request.upgradeScope.totals.compared==verified)
        assert(#H.errors==0 and not ui.gearWorkError)
        return
    end
    ui:ChooseRecommendationSource("combined")
    local expanded=check("personal source")
    local key=assert(next(done.results))
    assert(expanded.upgradeScope.results[key] and scores==before,"valid assessment lost")
    local gap=0
    for _,row in ipairs(expanded.upgradeScope.rows) do
        local id=row.stat_identity or row.variant_id or tostring(row.item_id)
        if expanded.upgradeScope.states[id]~="compared" then gap=gap+1 end
    end
    assert(gap>0 and ui.renderModel.resultText==gap.." unverified · Turn off Available now to inspect",
        tostring(gap).." vs "..tostring(ui.renderModel.resultText))
elseif case=="advisor" then
    assert(ui.gearFrame.counts and #ui.gearFrame.counts.pending>0)
    assert(#ui.gearFrame.counts.best==0)
    local gear=ui.gearFrame
    local slots=gear.counts.pending
    local button=gear.countButtons[4]
    assert(button:IsVisible() and button:GetWidth()>0 and button.label:GetText()=="Check "..#slots)
    local previous=ui.gearSlotKey
    button:Click()
    assert(#slots==1 or previous~=ui.gearSlotKey)
    assert(gear.summary.gearData==gear.slots[ui.gearSlotKey].gearData)
    assert(gear.countButtons[2].label:GetText()=="Bank ?")
    for _,slot in ipairs(slots) do
        local data=gear.slots[slot].gearData
        assert(data.gearAdvice.assessment=="pending" and data.gearAdvice.today~="Best owned")
    end
    local owned,verified=ui.currentOwned,{}
    for key,value in pairs(owned) do verified[key]=value end
    verified.bankScanned=true
    local function assess(snapshot)
        return ui:PrepareGearAdvice(ui:GetSelection(),"PR",60,snapshot)
    end
    local initial=assess(owned)
    assert(not owned.bankScanned and rating:GetGearSnapshotKey(owned)==rating:GetGearSnapshotKey(verified))
    assert(initial~=assess(verified),"First empty bank scan reused unverified advice")
    assert(assess(owned)==initial,"Lost the original equipment assessment")
    local context={class="Paladin",spec="Protection",level=60}
    local row={item_id=1,gearSwap={status="best_owned",delta=0}}
    local function category(snapshot)
        local view={tileAction="Best owned"}
        addon.Widgets:AssessGearSlot(row,view,snapshot,context)
        return view.assessment
    end
    assert(category({})=="pending" and category({bankScanned=true})=="best")
    assert(category({bankScanned=true,bagsIncomplete=true})=="pending")
    row.gearAction={incoming={{state="bank"}}}
    assert(category({})=="pending" and category({bankScanned=true})=="bank")
    row.gearAction.incoming[1].state="bag"
    assert(category({})=="bags")
    row.gearAction.conditional=true
    assert(category({bankScanned=true})=="pending")
    ui:SetTab("By Slot");check("back")
elseif case=="cancel" then
    local clock,elapsed=debugprofilestop,0
    debugprofilestop=function() elapsed=elapsed+.002;return elapsed end
    ui.checkUpgradesButton:Click()
    local run=request.upgradeScope
    assert(run.job)
    for i=1,300 do
        H.now=H.now+1/60
        H.tick()
        if next(run.results) then break end
    end
    local saved=assert(next(run.results),"missing partial results")
    assert(run.job and run.done<#run.rows)
    ui.checkUpgradesButton:Click()
    debugprofilestop=clock
    check("cancel")
    assert(not run.job)
    local previous=requests
    ui:ChooseRecommendationSource("combined")
    local restored=check("partial")
    assert(restored.upgradeScope.key==run.key and restored.upgradeScope.results[saved],"lost partial result")
    assert(requests==previous)
    ui:ChooseRecommendationSource("guide")
    request=check("return")
    assert(request.upgradeScope.results[saved])
    ui.checkUpgradesButton:Click()
    check("resume")
    assert(next(request.upgradeScope.results))
end
if case=="specs" then
    local profiles, purposes, published=0,0,0
    for class, specs in pairs(BigBiSListData.published_gear.profiles) do
        ui:SetClass(class)
        for spec in pairs(specs) do
            profiles=profiles+1
            ui:SetSpec(spec)
            for _,id in ipairs({"damage","threat","survival","throughput","sustained"}) do
                if rating:GetEndgamePurpose(class,spec,id)==id then
                    ui:SetBisPurpose(id)
                    local active=check(class.."/"..spec.."/"..id)
                    purposes=purposes+1
                    local list=visible()
                    for _,row in ipairs(list) do
                        assert(row.published_pick and row.class==class and row.spec==spec)
                        local claim=row.published_pick
                        local identity = row.variant_id or row.stat_identity or tostring(row.item_id)
                        print("pick",class.."/"..spec,id,claim.id,identity,row.slot,claim.guide_rank)
                        if claim.guide_rank=="BiS" then
                            local history=ui:GetRowRecommendationHistory(row)
                            local found=false
                            for _,use in ipairs(history.selected.uses) do
                                local source=use.published_pick
                                if source and source.id==claim.id and source.source==claim.source
                                    and source.identity==identity and source.slot==row.slot then found=true end
                            end
                            assert(found, class.."/"..spec.." "..identity.." lost its published Guide source")
                            if claim.condition then
                                assert(not addon:IsConfirmedGearBiS(history,"PR",row.item_id,identity))
                            end
                            local summary=addon:GetWishlistExpansionSummary(row.item_id,class,spec,"PR",identity)
                            assert(summary.selected_spec_relevant and summary.class_relevant,identity)
                            published=published+1
                        end
                    end
                    assert(#list>0 and scores==0 and requests==0 and packed==0)
                end
            end
        end
    end
    assert(profiles==28 and purposes==36)
    print("verified published rows",published)
end

if case=="dungeons" then
    ui:SetViewStateValue("By Slot","groupBy","dungeons");check("dungeons")
    local group
    for _,entry in ipairs(ui.renderModel.entries) do
        if entry.dungeon then
            local d=entry.dungeon
            assert(d.guideCount>=d.count and d.pendingCount<=d.guideCount)
            group=entry
        end
    end
    assert(group)
    group.activate();check("dungeon")
    assert(ui.renderModel.rowCount>0)
    assert(scores==0 and packed==0 and requests==0)
end
assert(#H.errors==0,table.concat(H.errors,"\n"))
"""
