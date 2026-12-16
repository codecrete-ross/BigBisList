"""Personal strength, native item legality, and shared frame accounting."""

import unittest

from tests import test_forever_tooltips
from tests.test_addon_runtime_lua import find_lua51


class ForeverStrengthRuntimeTests(unittest.TestCase):
    lua_run = test_forever_tooltips.ForeverTooltipTests.lua_run

    @classmethod
    def setUpClass(cls):
        cls.lua = find_lua51()
        if not cls.lua:
            raise RuntimeError("These checks require Lua 5.1")

    def test_strength_uses_unrounded_net_and_role_gain(self):
        self.lua_run(r'''
local function strength(net, role, displaced, status)
    return rating:GetUpgradeStrength({delta=net,roleDelta=role,roleDisplaced=displaced,status=status})
end
assert(strength(1.9999,8,40)==2)
assert(strength(8,1.9999,40)==2)
assert(strength(2,2,40)==3)
assert(strength(5.9999,6,40)==3)
assert(strength(6,6,40)==4)
assert(strength(11.9999,12,40)==4)
assert(strength(12,12,40)==5)
assert(strength(29.9999,30,100)==4)
assert(strength(30,30,100)==5)
assert(strength(90,90,0,'empty')==2)
assert(strength(20,nil,nil)==nil, 'Pending role values cannot establish upgrade strength')
assert(strength(0,0,40)==nil and strength(-5,-5,40)==nil)
assert(not rating:GetUpgradeStrength({delta=50,roleDelta=50,roleDisplaced=40,conditional=true}))
assert(not rating:GetUpgradeStrength({delta=50,roleDelta=50,roleDisplaced=40,defenseWarning='Defense'}))
''')

    def test_bag_action_has_strength_before_any_explanation(self):
        self.lua_run(r'''
H.equipped[11], H.equipped[12] = 900001, 900002
GetContainerNumSlots = function(bag) return bag==0 and 1 or 0 end
GetContainerItemID = function() return 900003 end
GetContainerItemLink = function() return 'item:900003' end
local owned=ui:BuildOwnedItems()
local context=rating:GetContext('Paladin','Protection','LEVELING',47,owned)
local candidate=assert(rating:GetTooltipItem(900003,'item:900003'))
local result=assert(rating:GetStorageComparison(context,candidate,'0:1'))
local action=assert(result.equipSwap)
assert(action.delta==5 and action.roleDelta==5 and action.roleDisplaced==4)
assert(action.replacements[1].name=='Blood Ritual Ring')
assert(rating:GetUpgradeStrength(action)==3 and not action.comparisonTrace.explanation)
''')

    def test_native_unique_category_matches_different_names_without_using_id_as_limit(self):
        self.lua_run(r'''
local ids = {[910001]=60,[910002]=70,[910003]=40}
local function info(link)
    local id=itemId(link)
    return 'Native ring '..id, 'item:'..id, 2, 30, 25
end
C_Item={GetItemInfo=info,
    GetItemInfoInstant=function(link) return itemId(link),'Armor','Misc','INVTYPE_FINGER',1,4,0 end,
    GetItemStats=function(link) return {ITEM_MOD_STAMINA_SHORT=ids[itemId(link)]} end,
    GetItemUniquenessByID=function(id) if id~=910003 then return true, 'Category name '..id, 1, 777 end return false end}
local worn=assert(rating:ReadNative(910001,'910001','item:910001'))
local incoming=assert(rating:ReadNative(910002,'910002','item:910002'))
assert(incoming.max_equipped==1 and incoming.unique_group_id==777)
H.equipped[11], H.equipped[12] = 910001, 910003
local context=rating:GetContext('Paladin','Protection','LEVELING',47,ui:BuildOwnedItems())
local candidate=assert(rating:GetTooltipItem(910002,'item:910002'))
local result=rating:CompareTooltipItem(context,candidate,true,nil,true,{live=false})
assert(result.delta==10, 'Candidate should displace its own category, not the weaker unrelated ring')
assert(result.replacements[1].facts.id==worn.id)
''')

    def test_stationary_native_ring_waits_for_unique_category(self):
        self.lua_run(r'''
local available, calls = false, 0
local stamina = {[910001]=60, [910002]=50, [910003]=40}
C_Item = {
    GetItemInfo=function(link) return 'Native ring '..itemId(link),link,2,30,25 end,
    GetItemInfoInstant=function(link) return itemId(link),'Armor','Misc','INVTYPE_FINGER',1,4,0 end,
    GetItemStats=function(link) return {ITEM_MOD_STAMINA_SHORT=stamina[itemId(link)]} end,
    GetItemUniquenessByID=function(id)
        if id == 910003 then return false end
        if id == 910002 then
            calls = calls + 1
            if not available then return end
        end
        return true,'Category '..id,1,777
    end,
}
H.usePaladinReferenceTalents("Protection")
addon:InitUIEvents()
H.fireEvent("ADDON_LOADED","BigBiSList")
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD",true,false)
H.equipped[11], H.equipped[12] = 910001, 910003
showNative(GameTooltip,'item:910002')
H.settle()
excludes(GameTooltip, "+20 points")
assert(calls > 0 and rating.pendingUniqueness[910002])
available = true
H.fireEvent("ITEM_DATA_LOAD_RESULT",910002,true)
H.settle()
assert(text(GameTooltip):find("-20 points",1,true), text(GameTooltip))
local previous = calls
H.fireEvent("GET_ITEM_INFO_RECEIVED",910002,true)
H.settle()
assert(not rating.pendingUniqueness[910002] and calls == previous, "duplicate event reread the ring")
excludes(GameTooltip, "+20 points")
local link = "item:910002"
local key, exact = rating:NormalizeLink(910002, link)
local prior = assert(rating:ReadNative(910002, key, exact))
local saved = {native={[exact]=rating:SavedInputKey(prior,nil)}, exactFacts={[exact]=prior}}
local scope = {current=function() return true end, usesObservation=function(observed) return observed == key end}
available = false
rating.native[910002] = nil
assert(not rating:ValidateSavedNative(saved,nil,scope) and not saved.borrowed, "borrowed an unconfirmed unique limit")
available = true
assert(rating:ValidateSavedNative(saved,nil,scope), "lost a valid saved restriction")
''', full_catalog=True)

    def test_native_event_time_counts_once_and_prevents_same_frame_dispatch(self):
        self.lua_run(r'''
H.settle()
addon:InitUIEvents()
ui:ResetPerformanceStats()
H.now=H.now+1/60
local time, ran = 0, false
debugprofilestop=function() return time end
function ui:QuestStateChanged()
    self:RunTimed('nested item callback',function() time=time+3 end)
    time=time+2
    return false
end
rating:QueueWork(1,function() ran=true end,function() return true end)
H.fireEvent('QUEST_LOG_UPDATE')
local stats=ui:GetPerformanceStats()
assert(stats.events['ui/QUEST_LOG_UPDATE'].totalMs==5)
assert(stats.timings['nested item callback']==3 and stats.frameTime==5)
H.tick()
assert(not ran, 'Worker ran after event exhausted the frame budget')
H.now=H.now+1/60; H.tick()
assert(ran and not rating.workScheduled)
''')

    def test_dispatch_and_following_publication_share_one_frame(self):
        self.lua_run(r'''
H.settle()
ui:ResetPerformanceStats()
H.now=H.now+1/60
local time=0
debugprofilestop=function() return time end
rating:QueueWork(1,function() time=time+0.2 end,function() return true end,function()
    ui:RunTimed('publish section',function() time=time+0.2 end)
end)
H.tick()
ui:RunTimed('native redraw',function() time=time+0.15 end)
local stats=ui:GetPerformanceStats()
assert(math.abs(stats.frameTime-0.55)<0.0001, tostring(stats.frameTime))
assert(math.abs(stats.timings['publish section']-0.2)<0.0001)
local ok=pcall(function() ui:RunTimed('failed callback',function() time=time+0.1; error('fixture error') end) end)
assert(not ok and not ui.addonTimingStarted and math.abs(stats.frameTime-0.65)<0.0001)
''')

    def test_logout_keeps_profiler_milliseconds_and_menu_percent_separate(self):
        self.lua_run(r'''
Enum.AddOnProfilerMetric={RecentAverageTime=1,PeakTime=2}
C_AddOnProfiler={GetAddOnMetric=function(_, metric) return metric==1 and 4 or 12 end,
    GetApplicationMetric=function() return 10 end, GetOverallMetric=function() return 9 end}
ui:SavePerformanceDiagnostics()
local data=addon:GetCharacterDB().runtimeDiagnostics
assert(data.profilerMs.RecentAverageTime==4 and data.profilerMs.PeakTime==12)
assert(data.menuRecentCPUPercent==80)
''')
