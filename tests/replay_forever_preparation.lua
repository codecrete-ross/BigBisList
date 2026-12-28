-- Run with Lua 5.1. Host timings measure work, including publication. Time to
-- visible content is expressed in simulated render time at the requested FPS.
-- Args: FPS, view, input cache, output cache, frame ledger, seconds, client build.
-- Optional replay controls (arguments 9 and 10) select a variant and entry
-- mode. Argument 8 is reserved for the late-fact replay.
-- Arguments 11 and 12 can select a deployed runtime and the baseline control.
-- Argument 13 selects a targeted replay, with the Ret level in argument 14
-- for compare-slot. Use '-' to omit paths. Build defaults to the installed Forever build.
-- Bag timing replays take cadence in argument 15, an optional badge slice in
-- argument 16, and an optional pinned storage host in argument 17.
-- The private session replay reads BBL_SESSION_CHARACTER, BBL_SESSION_ACCOUNT and BBL_SESSION_SYNDICATOR.
local replayClock = hostClock
local clockModule = os.getenv('BBL_REPLAY_CLOCK')
if clockModule then replayClock = assert(package.loadlib(clockModule, 'luaopen_bbl_replay_clock'))() end
if replayClock then os.clock = replayClock end
local H=dofile('tests/lua_ui_harness.lua')
GetTimePreciseSec = function() return H.now end
local bagReplay = arg[13] == 'bags'
local compareReplay = arg[13] == 'compare-slot'
local interrupt = arg[13] == 'session-interrupt'
local cycleSpecs = arg[13] == 'session-cycle'
local repairShortlist = arg[13] == 'legacy-shortlist-repair'
local privateCharacter = os.getenv('BBL_SESSION_CHARACTER')
local captureWorkflow = os.getenv('BBL_REPLAY_SAVED_FILTERS') == '1'
local viewportTimingOnly = os.getenv('BBL_MEASURE_SAVED_VIEWPORT_ONLY') == '1'
local containerInfo = os.getenv('BBL_REPLAY_CONTAINER_ITEM_INFO') == '1'
local processStarted = os.clock()
local recordedRet = bagReplay or compareReplay
local compareLevel = compareReplay and assert(tonumber(arg[14]), 'Ret level required')
local fixture=dofile(recordedRet and 'tests/fixtures/forever_ret59_gear.lua' or 'tests/fixtures/forever_level56_gear.lua')
if privateCharacter then
 local native=dofile('tests/fixtures/forever_ret59_gear.lua').native
 local bundle = fixture
 fixture=dofile('tests/fixtures/forever_private_session.lua')(privateCharacter,os.getenv('BBL_SESSION_ACCOUNT'),
  os.getenv('BBL_SESSION_SYNDICATOR'),native)
 fixture.badgeProbe, fixture.expectedBadges = bundle.badgeProbe, bundle.expectedBadges
end
if bagReplay then
 dofile("tests/fixtures/forever_bag_scenarios.lua")(fixture,arg[10]=="historical")
end
local playerSpec = fixture.playerSpec or (recordedRet and 'Retribution' or 'Protection')
local fps,view=tonumber(arg[1]) or 60,arg[2] or 'Gear Guide'
local replaySeconds=tonumber(arg[6]) or 45
local clientBuild=arg[7] and arg[7]~='-' and arg[7] or '71139'
assert(clientBuild:match('^%d+$'),'Expected the numeric Forever build as argument 7')
local endgame=view=='Upgrades' or view=='By Slot'
local lateTotal=tonumber(arg[8])
assert(not lateTotal or view=='Gear Guide' and (lateTotal==14 or lateTotal==15),'Late-fact replay requires a 14- or 15-slot Guide')
local variant, mode = arg[9] or 'default', arg[10] or 'seed'
if variant == 'upgrade-unaffected' then
    fixture.equipment[14] = {id = 13965, link = 'item:13965'}
    fixture.equipment[6] = {id = 13142, link = 'item:13142'}
end
local rememberScroll = os.getenv('BBL_REMEMBER_SCROLL') and (view=='By Slot' or view=='Gear Guide' and variant=='large')
local runtime = arg[11] and arg[11]~='-' and arg[11]..'/' or ''
local baselineControl = arg[12]=='baseline'
local workspace = arg[13] == 'workspace' or arg[13] == 'workspace-mid'
local openDuringWarmup = arg[13] == 'workspace-mid'
assert(not baselineControl or lateTotal, 'Baseline control requires a late-fact slot count')
local expectsHit = mode == 'reload' or mode == 'relog'
assert(not repairShortlist or captureWorkflow and expectsHit and view == 'By Slot',
 'The shortlist repair needs a captured saved table from an earlier process')
local variantReviewUpgrade = os.getenv('BBL_EXPECT_VARIANT_REVIEW_UPGRADE') == '1'
assert(not variantReviewUpgrade or (privateCharacter and mode=='relog' and view=='Gear Guide' and variant=='search'),
 'Use the same captured character on both sides of the variant-review upgrade')
local expectsMiss = mode == 'gear' or mode == 'bank' or mode == 'native' or mode == 'character' or mode == 'damaged'
local savedPath,savePath=arg[3]~='-' and arg[3],arg[4]~='-' and arg[4]
local ledgerPath=arg[5]~='-' and arg[5]
local equipment,bags=fixture.equipment,fixture.bags
local slots={Head=1,Neck=2,Shoulder=3,Chest=5,Waist=6,Legs=7,Feet=8,Wrist=9,Hands=10,Finger0=11,Finger1=12,Trinket0=13,Trinket1=14,Back=15,MainHand=16,OffHand=17,Ranged=18}
io.stdout:setvbuf('no')
GetBuildInfo=function() return '1.60.1',clientBuild,nil,16001 end
UnitClass=function() return 'Paladin','PALADIN' end
UnitClassBase=function() return 'PALADIN' end
UnitRace=function() return 'Human','Human',1 end
UnitFactionGroup=function() return 'Alliance' end
UnitGUID=function(unit) if unit=='player' then return mode=='character' and 'Player-Offline-2' or fixture.guid or 'Player-Offline-1' end end
UnitLevel=function() return compareLevel or bagReplay and 59 or endgame and 60 or 56 end
GetInventorySlotInfo=function(name) return slots[name:gsub('Slot$','')] end
GetInventoryItemID=function(_,slot) return equipment[slot] and equipment[slot].id end
GetInventoryItemLink=function(_,slot) return equipment[slot] and equipment[slot].link end
C_Container={GetContainerNumSlots=function(bag) local max=0;for index in pairs(bags[bag] or {}) do max=math.max(max,index) end;return max end,
GetContainerItemID=function(bag,index) return bags[bag] and bags[bag][index] and bags[bag][index].id end,
GetContainerItemLink=function(bag,index) return bags[bag] and bags[bag][index] and bags[bag][index].link end}
if containerInfo then
 -- The pinned API returns a ContainerItemInfo record or no results for an empty slot.
 C_Container.GetContainerItemInfo=function(bag,index)
  local item=bags[bag] and bags[bag][index]
  if item then return {itemID=item.id,hyperlink=item.link} end
 end
end
debugprofilestop=function() return os.clock()*1000 end
local clockSource=clockModule and 'Windows QueryPerformanceCounter' or replayClock and 'hostClock' or 'os.clock'
print('client_build='..clientBuild..' clock='..clockSource..' render_clock=simulated_fps variant='..variant..' entry='..mode)
print('bag_slot_api='..(containerInfo and 'container-info' or 'split'))
SlashCmdList={};strmatch=string.match;H.installMinimap()
local started=os.clock()
local parseMs,executeMs,private=0,0,{}
for line in io.lines(runtime..'BigBiSList_Camelot.toc') do
 local file=line:match('^%s*(.-%.lua)%s*$')
 if file then
  local before=os.clock()
  local chunk=assert(loadfile(runtime..file:gsub('\\', '/')))
  local parsed=os.clock()
  chunk('BigBiSList',private)
  parseMs=parseMs+(parsed-before)*1000
  executeMs=executeMs+(os.clock()-parsed)*1000
 end
end
print('load ms',(os.clock()-started)*1000)
print('toc_parse_ms='..parseMs..' toc_execute_ms='..executeMs)

local addon=BigBiSList;local ui=addon.UI
local rating=addon.ForeverGearRating
local bootSearch=view=='Gear Guide' and variant=='search' and not privateCharacter and not recordedRet
    and dofile('tests/fixtures/forever_level56_boots.lua')
local verified=addon.ForeverScoring:IsBuildSupported(BigBiSListData.character_scoring,clientBuild,'Paladin/'..playerSpec)
print('scoring_build_verified='..tostring(verified))
local nativeReads, infoReads, callbacks, redraws=0,0,0,0
local cold={} -- Required native facts are available for this acceptance replay.
if mode=='relog' and variant=='default' and not endgame and not recordedRet then cold[9640]=true end
local locations={Head='INVTYPE_HEAD',Neck='INVTYPE_NECK',Shoulder='INVTYPE_SHOULDER',Back='INVTYPE_CLOAK',Chest='INVTYPE_CHEST',Waist='INVTYPE_WAIST',Legs='INVTYPE_LEGS',Feet='INVTYPE_FEET',Wrist='INVTYPE_WRIST',Hands='INVTYPE_HAND',Ring='INVTYPE_FINGER',Trinket='INVTYPE_TRINKET',['One Hand']='INVTYPE_WEAPON',['Main Hand']='INVTYPE_WEAPONMAINHAND',['Off Hand']='INVTYPE_SHIELD',['Two Hand']='INVTYPE_2HWEAPON',Ranged='INVTYPE_RANGED'}
local armor={Cloth=1,Leather=2,Mail=3,Plate=4,Shield=6}
local weapons={Axe=0,Bow=2,Gun=3,Mace=4,Polearm=6,Sword=7,Staff=10,['Fist Weapon']=13,Dagger=15,Thrown=16,Crossbow=18,Wand=19}
local nativeKeys={strength='ITEM_MOD_STRENGTH_SHORT',agility='ITEM_MOD_AGILITY_SHORT',stamina='ITEM_MOD_STAMINA_SHORT',intellect='ITEM_MOD_INTELLECT_SHORT',spirit='ITEM_MOD_SPIRIT_SHORT',armor='RESISTANCE0_NAME',block_value='ITEM_MOD_BLOCK_VALUE_SHORT',defense='ITEM_MOD_DEFENSE_SKILL_RATING_SHORT',spell_power='ITEM_MOD_SPELL_POWER_SHORT',dps='ITEM_MOD_DAMAGE_PER_SECOND_SHORT',attack_power='ITEM_MOD_ATTACK_POWER_SHORT'}

if fixture.install then fixture.install(BigBiSListData.stat_rank) end
local catalog=rating:GetCatalog(BigBiSListData.stat_rank)
local nativeSaved=fixture.native
local function facts(link)
 local id=tonumber(link) or tonumber(tostring(link):match('item:(%d+)'))
 local key=type(link)=='string' and rating:NormalizeLink(id,link)
 return nativeSaved[key or tostring(id)] or catalog.items[key or tostring(id)] or catalog.items[tostring(id)], id
end
C_Item={IsItemDataCachedByID=function(id) return not cold[id] end}
C_Item.GetItemInfo=function(link)
 infoReads=infoReads+1
 local f,id=facts(link)
 local texture = captureWorkflow and (100000 + id) or "icon"
 return f and f.name or 'Unknown','item:'..id,3,60,f and f.level or 1,'Armor',f and f.armor_type or 'Miscellaneous',1,f and locations[f.slot] or 'INVTYPE_HEAD',texture,100
end
if captureWorkflow then
 C_Item.GetItemIconByID=function(link)
  local id=tonumber(link) or tonumber(tostring(link):match('item:(%d+)'))
  return id and 100000 + id
 end
 C_Item.GetItemQualityByID=function() return 3 end
end
C_Item.GetItemInfoInstant=function(link)
 local f,id=facts(link)
 return id,'Armor','Plate',f and locations[f.slot] or ((recordedRet or privateCharacter) and '' or 'INVTYPE_HEAD'),'icon',f and f.weapon_subtype and 2 or 4,f and (weapons[f.weapon_subtype] or armor[f.armor_type]) or 0
end
C_Item.GetItemStats=function(link)
 nativeReads=nativeReads+1
 local f,id=facts(link);if cold[id] then return nil end;local stats={}
 for k,v in pairs(f and f.stats or {}) do if nativeKeys[k] then stats[nativeKeys[k]]=v end end
 return stats
end
GetItemInfo,GetItemInfoInstant,GetItemStats=C_Item.GetItemInfo,C_Item.GetItemInfoInstant,C_Item.GetItemStats
C_TooltipInfo={GetHyperlink=function(link)
 local f=facts(link);local lines={}
 for _,effect in ipairs(f and f.effects or {}) do lines[#lines+1]={leftText=effect} end

 local stats=f and f.stats or {}
 if stats.weapon_speed then lines[#lines+1]={leftText='Speed '..stats.weapon_speed} end
 if stats.weapon_min_damage then lines[#lines+1]={leftText=stats.weapon_min_damage..' - '..stats.weapon_max_damage..' Damage'} end
 return {lines=lines}
end}
Item={CreateFromItemID=function(_,id) return {ContinueOnItemLoad=function(_,cb) callbacks=callbacks+1;C_Timer.After(0,function() cold[id]=nil;cb();H.fireEvent('ITEM_DATA_LOAD_RESULT',id,true) end) end} end}
addon.DetectPlayerSpec=function() return playerSpec end
if verified then H.usePaladinReferenceTalents(playerSpec, fixture.talentRanks) end
local saveReadStarted=os.clock()
local saved=savedPath and dofile(savedPath)
local savedGearShape
local savedGuidePhase
if arg[13] == 'saved-gear-shape' then
 assert(view == 'Equipped' and expectsHit)
 savedGearShape = dofile('tests/replay_forever_saved_gear_shape.lua')(saved, arg[14])
elseif arg[13] == 'saved-guide-phase' then
 assert(view == 'Gear Guide' and expectsHit)
 savedGuidePhase = dofile('tests/replay_forever_saved_guide_phase.lua')(H, addon, saved, arg[14], fps)
end
if savedPath then print(('saved_input_read_ms=%.3f lua_memory_kib=%.0f'):format((os.clock()-saveReadStarted)*1000,collectgarbage('count'))) end
local original = saved and saved.character
local transition = mode == 'history-change' and assert(original.guideComparisons)
if mode=='gear' then equipment[1]=nil end
if mode=='native' then
 local worn=equipment[10]
 local key=assert(rating:NormalizeLink(worn.id,worn.link))
 local original=assert(facts(worn.link))
 local changed, stats={},{}
 for name, value in pairs(original) do changed[name]=value end
 for stat, value in pairs(original.stats) do stats[stat]=value end
 stats.stamina=(stats.stamina or 0)+500
 changed.stats=stats
 nativeSaved[key]=changed
end
if variant=='large' then
 equipment={}
end
local character = original or fixture.character or {guideComparisons=saved,bankCache={links=fixture.bank,scanned=true}}
if privateCharacter and not original and not os.getenv('BBL_SESSION_KEEP_HISTORY') then character.guideComparisons=nil end
if mode=='character' then
 local isolated={}
 for k,v in pairs(character) do if k~='guideComparisons' then isolated[k]=v end end
 character=isolated
elseif mode=='bank' then character.bankCache.links={}
elseif mode=='damaged' then
 for _,record in pairs(character.guideComparisons.views) do record.root='damaged' end
end
-- SavedVariables are present before ADDON_LOADED on both entry paths.
-- The historical table oracle includes packaged alternatives. Restore
-- that source explicitly in this replay, leaving the player's saves untouched.
if captureWorkflow or viewportTimingOnly or privateCharacter and os.getenv("BBL_REPLAY_NATIVE_CHAT")=="1" then character.recommendationSources = {PR = "combined"} end
BigBiSListCharDB={forever=character}
BigBiSListDB=fixture.account or BigBiSListDB
local replayBags
if bagReplay then
 local pinnedHost = arg[17]
 if pinnedHost then
  replayBags = dofile('tests/replay_forever_broad_pinned.lua')(H, addon, fixture, mode, pinnedHost)
 else
  replayBags = dofile('tests/replay_forever_bags.lua')(H, addon, fixture, mode)
 end
end
if fixture.setup then fixture.setup(addon,character) end
local guideRestoreOrder = arg[13] == 'guide-restore-inventory'
local releaseStartupInventory, inventoryLedRestore
local holdExact = arg[13] == 'guide-before-exact'
if guideRestoreOrder or holdExact then
 assert(view == 'Gear Guide' and (mode == 'reload' or holdExact and variant == 'search' and mode == 'relog'))
 local resolveInventory = rating.ResolveOwnedInventory
 function rating:ResolveOwnedInventory(owned)
  local job = self.work
  if job and (job.owner == "workspace warmup" or job.owner == "badge inputs") then
   while not releaseStartupInventory do
    job.notBeforeFrame = GetTime()
    coroutine.yield()
   end
  end
  return resolveInventory(self, owned)
 end
end
local loginAt
for _,event in ipairs({'ADDON_LOADED','PLAYER_LOGIN','PLAYER_ENTERING_WORLD'}) do
 local before=os.clock()
 if event=='PLAYER_LOGIN' then loginAt=H.now end
 local reloading=mode=='reload' or mode=='recover' or mode=='history-change'
 H.fireEvent(event,event=='ADDON_LOADED' and 'BigBiSList' or not reloading,reloading)
 if event=='ADDON_LOADED' and not original and not os.getenv('BBL_SESSION_KEEP_HISTORY') then
  addon:SetContentMode(endgame and 'endgame' or 'leveling')
  local class, spec = 'Paladin', playerSpec
  if variant=='reference' then class,spec='Warrior','Arms' end
  addon:SetSelection(class,spec,endgame and 'PR' or 'LEVELING',view)
  -- The scroll-scale control needs room for normal changes in the level-56 shortlist.
  local selectedLevel = compareReplay and math.min(compareLevel, 59)
   or bagReplay and 59 or variant=='large' and 58 or 56
  addon:SetSelectedLevelingLevel(selectedLevel, true)
  if compareReplay then ui:GetFilters('By Slot').slots={Head=true} end
  if lateTotal==14 then
   local context=rating:GetGuideContext('Paladin','Protection','LEVELING',56,'Human','Alliance')
   local picked={}
   for _,slot in ipairs(addon.slotOrder) do
    if slot~='Libram' and rating:GetPackedGuide(context)[slot] then picked[slot]=true end
   end
   ui:GetFilters().slots=picked
   ui:Invalidate('query','late-fact replay selection')
  end
  if variant=='activity' then ui:GetViewState().groupBy='activity' end
  if variant=='search' then ui:GetFilters().search='item:12021' end
  if variant=='empty' then ui:GetFilters().search='unmatchable replay filter' end
  if workspace or view=='Wishlist' and variant~='empty' then addon:GetCharacterDB().wishlist['9479']=true end
 end
 if event=='ADDON_LOADED' and clientBuild~='71139' and os.getenv('BBL_BROAD_NATIVE_STARTUP_ROUTE')=='held' then
  -- The hidden personal workspace still needs the unreadable equipment guard.
  addon:SetSelection('Paladin',playerSpec,'LEVELING','Equipped')
 end
 print(event..'_ms='..((os.clock()-before)*1000))
end
local char=addon:GetCharacterDB()
if replayBags then
 replayBags(fps, replaySeconds, char, savedPath, savePath, arg[12] == 'old')
 return
end
if compareReplay then
 return dofile('tests/replay_forever_compare_timing.lua')(H, addon, fps, replaySeconds, compareLevel, mode)
end
local costs={}
if not viewportTimingOnly then
 for _,name in ipairs({'RefreshControls','RenderLevelingTab','BuildPackedGuideModel','ApplyBodyLayout','RefreshDetails','CreateBody','CreateGearWorkspace','CreateDataRow','PublishGuidePage','BuildFilterPayload'}) do
  local fn=ui[name]
  ui[name]=function(self,...)
   local before,frame=os.clock(),H.now
   local result={fn(self,...)}
   if frame==H.now then costs[name]=math.max(costs[name] or 0,(os.clock()-before)*1000) end
   return unpack(result)
  end
 end
end
local cacheHits,cacheReads,pageHits,pageReads=0,0,0,0
local inherited, inheritedHits, inheritedPersonalHits = {}, 0, 0
local firstGuideRestore
local viewMisses = {}
for _, record in pairs(original and original.guideComparisons and original.guideComparisons.views or {}) do
 inherited[record] = true
end
local read,page=rating.ReadSavedOpportunity,rating.GetSavedPreparedPage
function rating:ReadSavedOpportunity(...)
 local result, damaged = read(self, ...)
 cacheReads = cacheReads + 1
 if result then cacheHits = cacheHits + 1 end
 return result, damaged
end
function rating:GetSavedPreparedPage(owned,key,checkpoint,options,purpose)
 local root=char.guideComparisons
 local record=root and root.views and root.views[key]
 local kind=type(purpose)=='table' and purpose.kind or purpose
 if record and not firstGuideRestore and (kind=='guide' or kind=='bis-list-search') then firstGuideRestore=kind end
 if record and kind=='bis-list-search' and os.getenv('BBL_DELAY_EXACT_SEARCH')=='1' then
  local start=GetTime()
  while GetTime()-start < .45 do
   self.work.notBeforeFrame=GetTime()
   coroutine.yield()
  end
  print('delayed_exact_search=true')
 end
 if guideRestoreOrder and kind == 'guide' and not releaseStartupInventory then
  releaseStartupInventory = true
  inventoryLedRestore = self.snapshot == owned and self.inventory ~= nil
  local job, start = assert(self.work), GetTime()
  while self.snapshot ~= owned or not self.inventory do
   assert(GetTime() - start <= 2, "The background inventory did not publish")
   job.notBeforeFrame = GetTime()
   coroutine.yield()
  end
  print("guide-inventory-before-validation", inventoryLedRestore, "query-current", options.current())
 end
 local result,dependencies,savedRecord=page(self,owned,key,checkpoint,options,purpose)
 if holdExact and kind == 'bis-list-search' then
  releaseStartupInventory = true
  local row = assert(result and result.exact[1], 'Exact search was not restored')
  assert(getmetatable(row) and not rawget(row, 'stat_rank'), 'Expected a lazy exact result')
  local job, start = assert(self.work), GetTime()
  -- Let the Guide publish its matching bucket before returning the validated exact page.
  while not (ui.activePackedGuide and ui.activePackedGuide.done) do
   assert(GetTime()-start < 5, 'Guide did not finish before exact lookup')
   job.notBeforeFrame = GetTime()
   coroutine.yield()
  end
  print('held_lazy_exact=true')
 end
 pageReads=pageReads+1
 if result then
  pageHits=pageHits+1
  if inherited[record] then
   -- The published-only table has no ownership inputs. A background
   -- hit for this page must never supply personal actions.
   if kind=='bis-list-rows' and key:find('published/1',1,true) and (mode=='gear' or mode=='bank') then
    assert(result.packagedRowsOnly and not next(result.actions or {}), 'Personal actions in a published page')
   else
    inheritedHits=inheritedHits+1
   end
   if not (result.packagedRowsOnly or dependencies and dependencies.packagedRowsOnly) then
    inheritedPersonalHits=inheritedPersonalHits+1
   end
  end
 elseif variantReviewUpgrade then
  kind=kind or 'unknown'
  viewMisses[kind]=(viewMisses[kind] or 0)+1
 end
 return result,dependencies,savedRecord
end
local browseProjectionReads, restoredProjections=0,0
local readProjection=rating.GetSavedBrowseProjection
if readProjection then
 function rating:GetSavedBrowseProjection(...)
  local result=readProjection(self,...)
  browseProjectionReads=browseProjectionReads+1
  if result then restoredProjections=restoredProjections+1 end
  return result
 end
end
local scans, scores=0,0
local variantRetry
if arg[13] == "variant-retry" then
 assert(not privateCharacter and not recordedRet and view == "By Slot")
 variantRetry = {invalidations=0, reads=0}
 local invalidate, read = rating.InvalidateItem, rating.ReadNative
 function rating:InvalidateItem(id,...)
  if id == 6256 then variantRetry.invalidations = variantRetry.invalidations + 1 end
  return invalidate(self,id,...)
 end
 function rating:ReadNative(id,key,link,...)
  if id == 6256 and ui.statLoadStates and ui.statLoadStates[id] then
   assert(key == "6256:0:0:14", "Variant retry lost its exact key")
   variantRetry.reads = variantRetry.reads + 1
  end
  return read(self,id,key,link,...)
 end
end
local scoreWork = {}
local exactScores, missReasons, repeatedScores = {}, {}, 0
if privateCharacter then
 function rating.onComparisonMiss(key, reason)
  if exactScores[key] then repeatedScores = repeatedScores + 1 end
  exactScores[key] = true
  missReasons[reason] = (missReasons[reason] or 0) + 1
 end
end
local slotScans={}
local function countCalls(owner, names, onCall)
 for _, name in ipairs(names) do
  local original=owner[name]
  owner[name]=function(...)
   onCall()
   return original(...)
  end
 end
end
countCalls(rating,{'GetGuideTargetPage','GetGuideTargetVerdict','GetGearScore'},function() scans=scans+1 end)
local compare=rating.GetGuideTargetVerdict
function rating:GetGuideTargetVerdict(row,...)
 if row.slot and self:GetWorkCheckpoint() then slotScans[row.slot]=(slotScans[row.slot] or 0)+1 end
 return compare(self,row,...)
end
countCalls(addon,{'GetPlannerRows','GetPhaseRows','GetWishlistRows'},function() scans=scans+1 end)
local repairedSlots = {}
if repairShortlist then
 local phaseRows = addon.GetPhaseRows
 function addon:GetPhaseRows(class,spec,phase,filters)
  if rating.work and rating.work.owner == 'BiS List rows' then
   for slot in pairs(filters.slots or {}) do repairedSlots[slot] = (repairedSlots[slot] or 0) + 1 end
  end
  return phaseRows(self,class,spec,phase,filters)
 end
end
countCalls(addon.ForeverScoring,{'ScoreLoadout'},function()
 scores=scores+1
 local work = rating.work and rating.work.owner or 'outside work dispatcher'
 scoreWork[work] = (scoreWork[work] or 0) + 1
end)
local projections = 0
countCalls(rating, {'GetAdvisoryComparisons'}, function() projections = projections + 1 end)
local adviceTrace = {}
if os.getenv('BBL_TRACE_RESTORED_ADVICE') then
 local function itemKey(key)
  return key and key:match('item:(%d+)') or '-'
 end
 local function addTrace(kind,key,...)
  local fields={kind,itemKey(key)}
  for index=1,select('#',...) do fields[#fields+1]=tostring(select(index,...)) end
  adviceTrace[#adviceTrace+1]=table.concat(fields,' ')
 end
 local function record(scope,key)
  local cache=char.guideComparisons
  local group=scope and cache and rating:SavedScopeRecords(cache, scope)
  return group and group[key]
 end
 local read,save,validate=rating.ReadAdvice,rating.SaveAdvice,rating.ValidateSavedNative
 function rating:ReadAdvice(owned,scope,key,...)
  local work=self.work
  if work then work.tracedAdvice=key end
  local value,inputs=read(self,owned,scope,key,...)
  if work then work.tracedAdvice=nil end
  if expectsHit and not value then addTrace('read-miss',key,scope~=nil,record(scope,key)~=nil) end
  return value,inputs
 end
 function rating:SaveAdvice(owned,scope,key,value,inputs,current,...)
  save(self,owned,scope,key,value,inputs,current,...)
  if not record(scope,key) then addTrace('save-miss',key,scope~=nil,inputs.changed,current()) end
 end
 function rating:ValidateSavedNative(inputs,checkpoint,options)
  local valid=validate(self,inputs,checkpoint,options)
  local item=self.work and self.work.tracedAdvice
  if not valid and item then
   addTrace('native-miss',item)
   for key,observed in pairs(self.catalog.observed or {}) do
    if not inputs.native[observed.statLink] and (not options or not options.usesObservation or options.usesObservation(key,observed,inputs)) then
     addTrace('new-observation',item,itemKey(observed.statLink),observed.slot)
    end
   end
  end
  return valid
 end
 local prepare=addon.PrepareAdviceTooltip
 function addon:PrepareAdviceTooltip(entry,...)
  local result=prepare(self,entry,...)
  if not result then addTrace('tooltip-incomplete',entry.link,entry.unavailable) end
  return result
 end
end
local captureControls = captureWorkflow and not viewportTimingOnly
    and dofile("tests/replay_forever_saved_filters.lua")(H, addon, playerSpec, fps, repairShortlist)
local nativeChat = os.getenv('BBL_REPLAY_NATIVE_CHAT') == '1' and dofile('tests/forever_native_chat.lua')()
local firstGear,allGear,visibleGearFirst,visibleGearAll
local shell,firstViewport,firstGroup,validatedCachedViewport,complete
local frames,addonTimes,activeTimes,activeFrames={},{},{},{}
local openStart, openFrame
if not workspace then
 openStart=os.clock()
 if nativeChat then nativeChat('/bigbis') elseif captureWorkflow or savedGuidePhase then SlashCmdList.BIGBISLIST("") else ui:Open() end
 print('open_ms='..((os.clock()-openStart)*1000))
 if nativeChat then print('entry_control=native-chat-enter') end
 local openStats = ui:GetPerformanceStats()
 print('open_frame_addon_ms=' .. (openStats.timingFrame == H.now and openStats.frameTime or 0))
end
local function shellVisible()
 local frame=ui.frame
 return frame and frame:IsVisible() and frame:GetWidth()>0 and frame:GetHeight()>0
end
if not workspace then print('shell_ready_on_open='..tostring(shellVisible()==true)) end

local function visibleListEntries(visit)
 local scroll=ui.contentScroll
 if not scroll or not scroll:IsVisible() or scroll:GetHeight()<=0 then return end
 local offset=scroll:GetVerticalScroll() or 0
 local bottom=offset+scroll:GetHeight()
 for _,frame in ipairs(ui.activeRenderFrames or {}) do
  local entry=frame.__bigBisBoundRenderEntry
  if entry and entry.bottom>offset and entry.top<bottom and frame:IsVisible() and ui:IsCurrentRenderFrame(frame)
   and ((entry.kind=='row' and entry.data) or entry.activityName or entry.nextAction
    or ((entry.kind=='action' or entry.kind=='item-action') and entry.activate)) then
   visit(entry)
  end
 end
end

local function topVisibleRow()
 local key, top
 visibleListEntries(function(entry)
  if entry.data and (not top or entry.top < top) then
   key, top = ui:GetRowKey(entry.data, entry.mode), entry.top
  end
 end)
 return key
end

local function literal(v)
 if type(v)=='string' then return string.format('%q',v) end
 if type(v)~='table' then return tostring(v) end
 local keys,parts={},{};for k in pairs(v) do keys[#keys+1]=k end
 table.sort(keys,function(a,b)return tostring(a)<tostring(b)end)
 for _,k in ipairs(keys) do parts[#parts+1]='['..literal(k)..']='..literal(v[k]) end
 return '{'..table.concat(parts,',')..'}'
end

local function pendingVerification()
 if next(rating.borrowedNative or {}) or ui.workspacePreparation then return true end
 for _, request in pairs(ui.pendingItemLoads or {}) do
  if request.requested and (request.statRating or request.ownedMetadata) then return true end
 end
 for _, state in pairs(ui.statLoadStates or {}) do
  if state.scheduled then return true end
 end
 local progress=addon.AcquisitionHighlights and addon.AcquisitionHighlights.adviceProgress
 return progress and progress.state~='complete' and progress.state~='settled with unavailable inputs'
end

-- Whole-workspace login and reload use the real Core events and dispatcher.
-- Keep the window closed until settlement, or open the Guide during its job.
if workspace then
 assert(BigBiSListData.guide_index, "Workspace measurements require the generated Guide index")
 local function elapsed(frame) return string.format('%.1f', frame/fps*1000) end
 local function frameCost(label, values)
  table.sort(values)
  local peak, p95, over = values[#values], values[math.ceil(#values*.95)], 0
  for _, value in ipairs(values) do if value > 0.500001 then over = over + 1 end end
  print(label..'_p95_ms='..tostring(p95)..' peak_ms='..tostring(peak)..' over_background_budget='..over..' frames='..#values)
 end
 local endgameList = addon.NormalizeWorkspaceTab and {'By Slot','Equipped','Wishlist'} or {'Upgrades','By Slot','Equipped','Wishlist'}
 local expected = {leveling = {'Gear Guide','Equipped','Wishlist'}, endgame = endgameList}
 local total = #expected.leveling + #expected.endgame
 local selectionBefore = literal(char.selection)
 local filterBefore = {}
 for _, tabs in pairs(expected) do
  for _, tab in ipairs(tabs) do filterBefore[tab] = literal(ui:GetFilters(tab)) end
 end
 local order, start = {}, rating.StartPreparation
 function rating:StartPreparation(request,...)
  local target = request.workspaceTarget
  if target and target.request == request then order[#order+1] = target.key end
  return start(self, request, ...)
 end
 local ready, readyCount, hidden, active, adopted, allReady, clicked, content = {}, 0, {}, {}
 local elapsedAtReadiness, settled, firstJob, partial
 local scansOnClick, scoresOnClick, openCpuMs
 local function open(frame)
  clicked, scansOnClick, scoresOnClick = frame, scans, scores
  local start = os.clock()
  ui:Open()
  openCpuMs = (os.clock() - start) * 1000
 end
 for frame = 1, replaySeconds*fps do
  H.now = H.now + 1/fps
  H.tick()
  local stats = ui:GetPerformanceStats()
  local cost = stats.timingFrame == H.now and stats.frameTime or 0
  local costs = clicked and active or hidden
  costs[#costs+1] = cost
  local jobs, currentlyReady = 0, 0
  for modeName, tabs in pairs(expected) do
   for _, tab in ipairs(tabs) do
    local key = modeName..'/'..tab
    local target = ui.workspaceTargets and ui.workspaceTargets[key]
    local request = target and target.request
    if request and request.job then jobs = jobs + 1 end
    if request and request.state == 'ready' and not request.repairing then currentlyReady=currentlyReady+1 end
    if request and request.state == 'ready' and not ready[key] then
     ready[key], readyCount = frame, readyCount+1
     print('ready '..key..' ms='..elapsed(frame))
    end
    assert(not request or request.state ~= 'failed', key..': '..tostring(request and request.error))
   end
  end
  if not clicked then assert(jobs <= 1, 'More than one hidden view was prepared at a time') end
  local guide = ui.workspaceTargets and ui.workspaceTargets['leveling/Gear Guide']
  local isGuide = view == 'Gear Guide' and not endgame
  if openDuringWarmup and not clicked and guide and guide.request and guide.request.job and guide.request.completedCount > 0 then
   assert(isGuide and not guide.request.done)
   adopted, firstJob = guide.request, guide.request.job
   open(frame)
  end
  if readyCount == total and not allReady then
   allReady, elapsedAtReadiness = frame, elapsed(frame)
   assert(literal(char.selection) == selectionBefore, 'Warmup changed the selected mode, phase, spec or view')
   for tab, filters in pairs(filterBefore) do
    assert(literal(ui:GetFilters(tab)) == filters, tab..' filters changed during warmup')
   end
   for key in pairs(ready) do
    local target = ui.workspaceTargets[key]
    assert(target.access == ui.currentAccess and target.owned == ui.currentOwned, 'Request did not share the verified snapshot')
   end
   local expectedTab = addon.NormalizeWorkspaceTab and addon:NormalizeWorkspaceTab(view, endgame and 'endgame' or 'leveling') or view
   assert(order[1] == (endgame and 'endgame/' or 'leveling/')..expectedTab, 'Remembered view did not start first')
  end
  local waiting = pendingVerification()
  if allReady and currentlyReady==total and not waiting and not rating.workScheduled and not settled then
   settled = frame
   if not clicked then
    assert(not ui:IsWindowRequested(), 'Startup unexpectedly opened the window')
    open(frame)
   end
  end
  if clicked and not content then
   if view == 'Equipped' then
    if ui.gearFrame and ui.gearFrame:IsVisible() and ui.gearFrame.ratingRequest and ui.gearFrame.ratingRequest.ready then content = frame end
   else
    visibleListEntries(function() content = frame end)
    local model = ui.renderModel
    if adopted and content == frame and model and model.targetQuery == adopted and not adopted.done then
     partial = adopted.completedCount
    end
    if not content and shellVisible() and model and model.rowCount == 0
     and (model.guideComplete or model.complete) and not ui.guideStage then content = frame end
   end
  end
  if settled and content and currentlyReady==total and not waiting and not rating.workScheduled then break end
 end
 assert(#H.errors==0, table.concat(H.errors, '\n'))
 if not (allReady and settled and content) then
  print('settled='..tostring(settled)..' clicked='..tostring(clicked)..' shell='..tostring(shellVisible())
   ..' rows='..tostring(ui.renderModel and ui.renderModel.rowCount)..' display='..tostring(not not ui.guideDisplay)
   ..' finished='..tostring(ui.activePackedGuide and ui.activePackedGuide.done)
   ..' workQueue='..#(rating.workQueue or {})..' workspaceWorker='..tostring(not not ui.workspacePreparation))
  if ui.activePackedGuide then
   local query = ui.activePackedGuide
   print('guide groups='..tostring(query.completedCount)..' cur='..tostring(query.matches())
    ..' active='..tostring(ui:IsWorkspaceTargetActive(query.workspaceTarget))
    ..' target='..tostring(query.workspaceTarget == ui.currentWorkspaceTarget))
  end
 end
 assert(allReady and settled and content, 'Workspace did not settle or publish: '..readyCount..' ready')
 assert(not ui.workspacePreparation and not rating.workScheduled)
 if openDuringWarmup then
  assert(ui.activePackedGuide == adopted and firstJob.state == 'completed', 'Opening replaced the queued Guide request')
  assert(partial and partial > 0, "Opening hid completed Guide slots until the end of the request")
  print('midwarmup_reused_request=true partial_slots='..partial)
 else
  assert(scans == scansOnClick and scores == scoresOnClick, 'Opening a prepared view repeated scoring')
 end
 local before, started = #rating.workQueue, #order
 H.fireEvent('PLAYER_ENTERING_WORLD', false, false)
 for _ = 1, fps do H.now=H.now+1/fps; H.tick() end
 assert(not ui.workspacePreparation and #rating.workQueue == before and #order == started, 'World entry restarted workspace preparation')
 local savedViews = 0
 for _, _ in pairs(char.guideComparisons and char.guideComparisons.views or {}) do savedViews = savedViews + 1 end
 print('saved_views='..savedViews..' saved_bytes='..tostring(char.guideComparisons and char.guideComparisons.bytes))
 print('workspace_ready_ms='..elapsedAtReadiness..' dispatcher_idle_ms='..elapsed(settled)
  ..' click_to_content_ms='..elapsed(content-clicked)..' open_handler_ms='..string.format('%.3f',openCpuMs))
 print('candidate_scans='..scans..' score_calls='..scores..' view_hits='..pageHits..' zone_event_view_requests='..(#order-started)..' projection_calls='..projections)
 local advice=addon.AcquisitionHighlights and addon.AcquisitionHighlights.adviceProgress
 if advice then
  assert(advice.completed+advice.unavailable==advice.expected, 'Unaccounted advice inputs')
  print('advice_first_ready_ms='..tostring(advice.firstReadyMs)..' advice_ready='..advice.completed
   ..' advice_unavailable='..advice.unavailable..' advice_expected='..advice.expected
   ..' advice_cpu_ms='..tostring(advice.cpuMs)..' advice_client_wait_ms='..tostring(advice.clientWaitMs))
 end
 frameCost('hidden_addon', hidden)
 frameCost('visible_addon', active)
 if expectsHit then assert(pageHits == total and scans == 0 and scores == 0 and projections == 0, 'Matching saved views or advice repeated work') end
 if savePath then
  local out=assert(io.open(savePath,'w'))
  out:write('return ',literal({character=char}),'\n')
  out:close()
 end
 return
end
local late,lateStarted,lateBuckets,lateFeet,lateScans,latePreparedTotal
local baselineRestarts,baselinePrior,baselineHead=0,nil,nil
local function unrelatedObservation(id)
 nativeSaved[tostring(id)]={name='Unrelated observation',slot='Back',armor_type='Cloth',level=56,stats={armor=19,stamina=4}}
 return ui:RunTimed('late item observation',rating.GetExactBaseFacts,rating,id,'item:'..id)
end

local function replayBaselineRestart()
 local query=ui.statusRequest or ui.renderModel and ui.renderModel.targetQuery
 if not query or query.updateProgress.total~=lateTotal then return end
 local count=query.completedCount
 local headScans=slotScans.Head or 0
 if baselinePrior then
  if query~=baselinePrior and (count or 0)>0 then
   assert(count==1 and headScans>baselineHead and query.updateProgress.startedAt>baselinePrior.updateProgress.startedAt,
    'Expected a fresh timer and Head comparisons on the first group after the restart')
   baselineRestarts,baselinePrior=baselineRestarts+1,nil
   print('baseline_restart='..(lateTotal-3)..'->'..count..' head_compares='..baselineHead..'->'..headScans)
  end
 elseif baselineRestarts<2 and count==lateTotal-3 then
  baselinePrior,baselineHead=query,headScans
  assert(unrelatedObservation(999909+baselineRestarts))
 end
end

local function replayLateFacts()
 local query=ui.activePackedGuide
 if late then
  assert(query==late and query.updateProgress.startedAt==lateStarted and query.completedCount>=latePreparedTotal-3,
   'Late facts restarted the Guide or its progress')
  for slot,bucket in pairs(lateBuckets) do
   assert(query.completedSlots[slot]==bucket,'Late facts discarded the '..slot..' bucket')
   assert(slotScans[slot]==lateScans[slot],'Late facts rescored the '..slot..' bucket')
  end
 elseif query and query.updateProgress.total>=lateTotal and query.completedCount==query.updateProgress.total-3 then
  latePreparedTotal = query.updateProgress.total
  late,lateStarted,lateBuckets,lateFeet,lateScans=query,query.updateProgress.startedAt,{},query.completedSlots.Feet,{}
  assert(query.completedSlots.Head,'Expected Head to finish before the late-fact milestone')
  for slot,bucket in pairs(query.completedSlots) do
   if slot~='Feet' then lateBuckets[slot],lateScans[slot]=bucket,slotScans[slot] end
  end
  local selected
  for _,bucket in ipairs({lateFeet,lateFeet.market}) do
   for _,row in ipairs(bucket.rows) do if not query.owned[row.item_id] then selected=row;break end end
   if selected then break end
  end
  assert(selected,'Late-fact replay needs an unowned Feet candidate')
  local id=selected.item_id
  local key,link=rating:NormalizeLink(id,selected.item_link or 'item:'..id)
  lateFeet.pending={[id]=true}
  rating.pendingStatLinks=rating.pendingStatLinks or {}
  rating.pendingStatLinks[id]={[key]=link}
  ui.statLoadStates=ui.statLoadStates or {}
  ui.statLoadStates[id]={attempts=1}
  local revision=query.factRevision
  assert(unrelatedObservation(999909) and unrelatedObservation(999910))
  assert(query.factRevision==revision,'Unrelated native evidence dirtied the Guide')
  H.fireEvent('ITEM_DATA_LOAD_RESULT',id,true)
  H.fireEvent('ITEM_DATA_LOAD_RESULT',id,true)
  assert(query.factRevision==revision+1,'The exact callback did not mark one change')
  assert(ui:GetLevelingGearView(selected,'leveling').updating,'The old Feet advice remained actionable')
  print('late_facts_at='..query.completedCount..'/'..latePreparedTotal..' simulated_ms='..math.floor(H.now*1000))
 end
end
local reportedErrors, failedJobs = 0, {}
for frame=1,fps*replaySeconds do
 H.now=H.now+1/fps;local step=os.clock();H.tick()
 if #H.errors>reportedErrors then
  for _, job in ipairs(rating.recentWork or {}) do
   if job.state=='failed' and not failedJobs[job] then
    failedJobs[job]=true
    print('failed_job',job.kind,job.reason,job.slices,job.progress)
   end
  end
  reportedErrors=#H.errors
 end
 if baselineControl then replayBaselineRestart()
 elseif lateTotal and not expectsHit then replayLateFacts() end
 frames[#frames+1]=(os.clock()-step)*1000
 local stats=ui:GetPerformanceStats()
 local measured=stats.timingFrame==H.now
 addonTimes[frame]=measured and stats.frameTime or 0
 -- A timed scope marks the frame even when it measures 0 ms on a coarse clock.
 activeFrames[frame]=measured
 if activeFrames[frame] then activeTimes[#activeTimes+1]=addonTimes[frame] end
 if not shell and shellVisible() then shell=frame end
 local request=ui.gearPreparation and ui.gearPreparation.preparations.gear
 if request then
  for _,row in ipairs(request.rows or {}) do
   if row.gearRated and not firstGear then firstGear=frame end
  end
  if request.ready and not allGear then allGear=frame end
  if view=='Equipped' and ui.gearFrame and ui.gearFrame:IsVisible() then
   if savedGearShape then savedGearShape.observe(ui, request, equipment[1].id, frame) end
   local completeLabels=request.ready
   for _,row in ipairs(request.rows or {}) do
    if row.item_id then
     local tile=ui.gearFrame.slots[row.slotKey]
     local label=tile and tile.label:GetText()
     local useful=tile and tile:IsVisible() and tile.label:IsVisible() and tile.gearData
      and tile.gearData.gearRated and label and label~='' and label~='...'
      and label~='Loading' and label~='Updating' and label~='Unavailable'
     if useful and not visibleGearFirst then visibleGearFirst=frame end
     if not useful then completeLabels=false end
    end
   end
   if completeLabels and not visibleGearAll then visibleGearAll=frame end
  end
 end
 if view~='Equipped' then
  local display,last=ui.guideDisplay,ui.lastGuideRender
  local model=ui.renderModel
  local query=model and model.targetQuery
  local viewportVisible=false
  visibleListEntries(function(entry)
   if bootSearch then
    assert(model.exactSearch and entry.data.item_link=='item:12021', 'Guide published a generic row before exact lookup')
    assert(entry.data.guide_route_level == 56 and entry.data.targetVerdict and entry.data.targetVerdict.kind == 'reference'
     and entry.data.stat_rank and entry.data.stat_rank.rank == bootSearch.rank
     and math.abs(entry.data.stat_rank.score - bootSearch.score) < 1e-8,
     'Exact Guide row lost its level, verdict, rank or score')
   end
   viewportVisible=true
   if not firstViewport then firstViewport=frame end
   local slot=entry.data and entry.data.slot
   local slots=model and model.guideSlots
   if not firstGroup and query and slots and slot and query.completedSlots
    and slots[slot] and query.completedSlots[slot] then firstGroup=frame end
  end)
  local endgameRequest = model and model.endgameRequest
  if not viewportVisible and model and model.complete and model.columnMode == "phase" and model.rowCount == 0 then
   local displayed = ui.resultCountText:GetText()
   if captureWorkflow and displayed == "0 results" then
    viewportVisible, firstViewport = true, firstViewport or frame
   elseif (view == 'Upgrades' or captureWorkflow and mode == 'seed')
    and displayed == "Saved upgrade advice is unavailable." then
    for _, row in ipairs(ui.activeRenderFrames or {}) do
     local entry = row.__bigBisBoundRenderEntry
     if row:IsVisible() and ui:IsCurrentRenderFrame(row) and entry and entry.kind == 'note'
      and entry.text == displayed and row.label and row.label:GetText() == displayed then
      viewportVisible, firstViewport = true, firstViewport or frame
      break
     end
    end
   end
  end
  if viewportVisible and (model and model.validatedSearchRestore
   or query and query.validatedRestore and query.done and model.guideSlots
   or endgameRequest and endgameRequest.validatedRestore and model.complete)
   and not validatedCachedViewport then
   if saved and saved.viewport then
    assert(math.abs(ui.contentScroll:GetVerticalScroll()-saved.viewport.offset)<1, 'The restored viewport changed its scroll position')
    assert(topVisibleRow()==saved.viewport.row, 'The restored viewport changed its first visible row')
    print('remembered_scroll_offset='..saved.viewport.offset)
   end
   validatedCachedViewport=frame
  end
  local settledView = query and query.done or not query and model and (model.complete or view=='Wishlist')
  if not complete and settledView and not ui.guideStage and (viewportVisible or variant=='empty') then complete=frame end
 end
 if interrupt and savePath then
  local request = ui.currentWorkspaceTarget and ui.currentWorkspaceTarget.request
  local current = ui:GetPerformanceStats()
  if request and request.job and request.updateProgress.completed >= 2 and (current.comparisonSaved or 0) > 0 then
   H.fireEvent('PLAYER_LOGOUT')
   local out=assert(io.open(savePath,'w'))
   local before=os.clock()
   out:write('return ',literal({character=char}),'\n')
   local bytes=out:seek()
   out:close()
   print(('interrupted_slots=%d interrupted_comparisons=%d save_bytes=%d save_ms=%.3f'):format(
    request.updateProgress.completed,current.comparisonSaved,bytes,(os.clock()-before)*1000))
   return
  end
 end
 if (complete or visibleGearAll or variant=='empty' and ui.emptyLabel and ui.emptyLabel:IsVisible() and pageReads>0)
  and not pendingVerification() and not rating.workScheduled and not ui.refreshScheduled then break end
end
if ledgerPath then
 local ledger=assert(io.open(ledgerPath,'w'))
 ledger:write('frame,fps,view,whole_ms,addon_ms,addon_active\n')
 for frame,ms in ipairs(frames)do
  ledger:write(string.format('%d,%d,%s,%.6f,%.6f,%d\n',frame,fps,view,ms,addonTimes[frame],activeFrames[frame] and 1 or 0))
 end
 ledger:close()
end
local function summary(label,values)
 if #values==0 then print(label..'_p95_ms=unavailable peak_ms=unavailable over_2ms=0 frames=0');return end
 table.sort(values);local peak=values[#values];local p95=values[math.ceil(#values*.95)];local overruns=0
 for _,value in ipairs(values) do if value>2.000001 then overruns=overruns+1 end end
 print(label..'_p95_ms='..p95..' peak_ms='..peak..' over_2ms='..overruns..' frames='..#values)
end
local function elapsed(frame)return frame and string.format('%.1f',frame/fps*1000) or 'unavailable'end
print('fps='..fps..' view='..view..' gear_first_ms='..elapsed(firstGear)..' gear_all_ms='..elapsed(allGear)..' guide_first_ms='..elapsed(firstViewport)..' guide_all_ms='..elapsed(complete))
print('shell_render_ms='..elapsed(shell)..' first_useful_viewport_ms='..elapsed(firstViewport or visibleGearFirst)
 ..' guide_first_completed_group_ms='..elapsed(firstGroup)
 ..' validated_cached_viewport_ms='..elapsed(validatedCachedViewport))
if validatedCachedViewport then
 print(('validated_since_login_ms=%.1f'):format((validatedCachedViewport/fps-loginAt)*1000))
end
if view=='Equipped' then print('gear_visible_first_ms='..elapsed(visibleGearFirst)..' gear_visible_all_ms='..elapsed(visibleGearAll)) end
summary('whole_harness',frames);summary('addon',addonTimes);summary('active_addon',activeTimes)
for key,stat in pairs(ui:GetPerformanceStats().timings or {}) do print('timing '..key,stat,ui:GetPerformanceStats().totalTimes[key]) end
assert(#H.errors==0,table.concat(H.errors,'\n'))
local expectedTab = addon.NormalizeWorkspaceTab and addon:NormalizeWorkspaceTab(view, endgame and 'endgame' or 'leveling') or view
assert(ui:GetSelection().tab==expectedTab,'The requested view was not selected')
assert(shell,'The window shell did not become visible')
if view=='Equipped' then assert(visibleGearFirst and visibleGearAll,'My Gear did not display advice')
elseif variant~='empty' then assert(firstViewport,'The requested view did not publish visible content') end
if view=='Gear Guide' then assert(complete,'The Guide did not finish') end
if baselineControl then
 assert(baselineRestarts==2,'Two unrelated observations should reproduce both baseline resets')
elseif lateTotal and not expectsHit then
 assert(late and late.done and late.completedCount==latePreparedTotal and late.completedSlots.Feet~=lateFeet
  and not late.completedSlots.Feet.guideFreshness.stale,'The affected slot did not settle')
 assert(not ui.statusBar:GetScript('OnUpdate'),'The settled Guide footer is still ticking')
 local retained=0
 for _ in pairs(lateBuckets) do retained=retained+1 end
 print('late_facts_recheck=settled retained_completed_slots='..retained..' head_compares='..slotScans.Head)
end
assert(#(rating.workQueue or {})==0 and not rating.workScheduled,'Background work did not settle')
local before=nativeReads+infoReads+callbacks
for i=1,fps*5 do H.now=H.now+1/fps;H.tick() end
assert(before==nativeReads+infoReads+callbacks,'Idle polling')
for name,ms in pairs(costs) do print('atomic '..name,ms) end
print('cache hits/reads',cacheHits,cacheReads,'page hits/reads',pageHits,pageReads)
print('candidate_scans='..scans..' score_calls='..scores..' view_hits='..pageHits..' projection_calls='..projections)
local scoreSources = {}
for work, count in pairs(scoreWork) do scoreSources[#scoreSources+1] = work..'='..count end
table.sort(scoreSources)
print('scoring_jobs='..table.concat(scoreSources,', '))
print('idle=settled native_reads='..nativeReads..' metadata_reads='..infoReads..' callbacks='..callbacks)
local function swap(value)
 if not value then return end
 local purposes, old, incoming = {}, {}, {}
 for _, purpose in ipairs(value.purposes or {}) do
  purposes[#purposes+1] = {purpose.id,purpose.relation,purpose.confidence,swap(purpose.result)}
 end
 for _, item in ipairs(value.replacements or {}) do old[#old+1]={item.key,item.name,item.slot,item.state,item.item_link} end
 for _, item in ipairs(value.incoming or {}) do incoming[#incoming+1]={item.key,item.name,item.slot,item.state,item.item_link} end
 return {delta=value.delta,basis=value.basis,status=value.status,conditional=value.conditional,slot=value.slot,
  placement=value.placement and {value.placement.rank,value.placement.score,value.placement.status},
  level=value.level,purposes=purposes,old=old,incoming=incoming,forecast=swap(value.forecast),
  equip=swap(value.equipSwap),comparison=swap(value.equippedComparison)}
end
local entries, rowCount = {}, 0
local function snapshotRow(row)
 rating:HydrateSavedRow(row)
 local stat, verdict = row.stat_rank or {}, row.targetVerdict or {}
 local display = row.acquisition_display or {}
 local source = (row.matched_access_option or display.option or {}).source or {}
 local gear = row.gearAdvice or row.preparedGearView and row.preparedGearView.view or {}
 rowCount=rowCount+1
 return {row.item_id or false,row.stat_identity or row.variant_id or false,row.slot or row.slotKey,row.item_link,
  rank=stat.rank, score=stat.score, kind=verdict.kind, gain=verdict.gain, note=verdict.note, purpose=verdict.purpose,
  level=verdict.level, guideLevel=row.guide_route_level, source={source.type,source.quest_id,source.entity_id,source.entity_name},
  route=display.source_label, action=gear.today,
  swap=swap(verdict.swap or row.planner_swap or row.gearSwap), gearAction=swap(row.gearAction)}
end
local score, model = nil, ui.renderModel
if view=='Equipped' then
 local request=assert(ui.gearPreparation.preparations.gear)
 assert(request.scoreResolved)
 for _, row in ipairs(request.rows) do entries[#entries+1]=snapshotRow(row) end
 score=request.score
elseif model then
 if model.guideActivities then
  for _, part in ipairs(model.guideActivities.ordered) do
   local rows = {part.name, part.itemCount}
   for _, row in ipairs(part.rows) do rows[#rows+1]=snapshotRow(row) end
   entries[#entries+1]=rows
  end
 else
  for _, entry in ipairs(model.entries) do
   if entry.kind=='span' then
    for index=1,entry.count do entries[#entries+1]=snapshotRow(entry.get(index)) end
   elseif entry.data then entries[#entries+1]={snapshotRow(entry.data),entry.nextAction and entry.nextAction.reason}
   elseif captureWorkflow and entry.kind=='section' and entry.compareSlot then
    local title=assert(entry.displayTitle:match('^(.-) · Worn .+$'), 'Missing captured equipment heading')
    assert('phase:'..title==entry.sectionKey, 'Worn equipment assigned to the wrong slot')
    entries[#entries+1]={entry.kind,title,entry.text,entry.detail,entry.count}
   elseif entry.kind~='gap' then entries[#entries+1]={entry.kind,entry.title,entry.text,entry.detail,entry.count} end
  end
 end
end
local result = literal({entries=entries,score=score})
print('completed_rows='..rowCount)
local counters = ui:GetPerformanceStats()
local comparisons = {}
for key,value in pairs(counters) do
 if key:match('^comparison') then comparisons[#comparisons+1]=key..'='..tostring(value) end
end
table.sort(comparisons)
print('comparison_totals '..table.concat(comparisons,' '))
if variantRetry then
 assert(variantRetry.invalidations == 0, 'Unchanged variant invalidated owned comparisons')
 if mode == 'seed' then
  assert(variantRetry.reads > 0 and ui.statLoadStates[6256].ready, 'Missing variant recovery')
  assert(counters.comparisonSaved > 0, 'No comparison results persisted')
 end
end
local effectMigration = rating.savedResults and rating.savedResults.effectStats
if effectMigration then
 local function describe(counts)
  local reasons={}
  for reason,count in pairs(counts) do reasons[#reasons+1]=reason..'='..count end
  table.sort(reasons)
  return table.concat(reasons,',')
 end
 for _, kind in ipairs({'views','comparisons','badges'}) do
  local invalidated=0
  for _,count in pairs(effectMigration.invalidated[kind]) do invalidated=invalidated+count end
  local unexercised=effectMigration.initial[kind]-effectMigration.retained[kind]-invalidated
  local rebuilt=effectMigration.rebuilt[kind]
  local otherWrites=effectMigration.writes[kind]-rebuilt
  assert(unexercised>=0 and rebuilt<=invalidated and otherWrites>=0,'Invalid migration accounting for '..kind)
  print(('effect_upgrade %s initial=%d revalidated=%d invalidated_count=%d rebuilt=%d unexercised=%d other_writes=%d retained_reasons=%s invalidated=%s rebuilt_reasons=%s'):format(kind,
   effectMigration.initial[kind],effectMigration.retained[kind],invalidated,rebuilt,unexercised,otherWrites,
   describe(effectMigration.retainedReasons[kind]),describe(effectMigration.invalidated[kind]),
   describe(effectMigration.rebuiltReasons[kind])))
 end
 if mode == 'upgrade' and variant == 'default' and os.getenv('BBL_REQUIRE_PLAN24_EFFECT_MIGRATION') then
  assert(effectMigration.rebuiltReasons.comparisons['loadout effect'],
   'A new rule on the worn shield-reactive Girdle hid every old comparison')
  assert(effectMigration.rebuiltReasons.badges['loadout effect'],
   'The worn Girdle hid every old badge')
 elseif mode == 'upgrade' and variant == 'upgrade-unaffected' then
  assert(effectMigration.retained.comparisons > 0, 'An unchanged comparison lost its exact witness')
  assert(effectMigration.retained.badges > 0, 'Unchanged badge decisions were discarded')
 end
end
for _,line in ipairs(adviceTrace) do print('saved-advice '..line) end
if variant=='large' then assert(rowCount>100,'The large Guide fixture must exceed 100 rows') end
local cachedViewportFailure
if expectsHit then
 if savedGuidePhase and savedGuidePhase.damaged then
  savedGuidePhase.checkRecovery(pageHits, pageReads, counters.comparisonRestored)
 elseif repairShortlist then
  assert(repairedSlots.Head == 1, 'The saved unranked Head bucket was not repaired once')
  repairedSlots.Head = nil
  assert(not next(repairedSlots), 'An unaffected saved slot was rebuilt')
  assert(pageHits > 0 and repeatedScores == 0, 'Repair lost saved views or repeated an exact comparison')
  print('legacy_shortlist_repair=Head prepared_views='..pageHits..' score_calls='..scores)
 elseif variantReviewUpgrade then
  assert(pageHits > 0 and pageReads-pageHits == 1 and viewMisses['bis-list-rows'] == 1,
   'Only the prepared BiS List page may miss during the variant-review upgrade')
  assert(projections == 0 and next(exactScores) == nil and scores == (scoreWork['BiS List rows'] or 0)
   and (counters.comparisonRestored or 0) > 0, 'The variant review discarded valid personal comparisons')
  print('variant_review_upgrade=rebuilt_bis_list_page retained_views='..pageHits
   ..' retained_exact_comparisons='..counters.comparisonRestored)
 else
  if captureControls then
   print("matched_reload observed_exact_scores=" .. tostring(next(exactScores) ~= nil), "scores=" .. scores,
    "scans=" .. scans, "projections=" .. projections, "restored_views=" .. pageHits)
  end
  if view=='Wishlist' and variant=='empty' then
   -- RenderWishlistTab returns before requesting a page for an empty list.
   assert(rowCount==0 and pageHits==0 and not next(char.wishlist or {}) and ui.emptyLabel:IsVisible(),
    'Empty Wishlist used an unrelated page or lost its empty state')
  else
   assert(pageHits>0,'The requested page did not restore')
  end
  assert(scans==0 and scores==0 and projections==0,'A validated result repeated preparation work')
 end
 if saved.result~=result and variant=='search' and not privateCharacter and not recordedRet then
  local i=1
  while saved.result:byte(i)==result:byte(i) and i<=#result do i=i+1 end
  print('search mismatch at byte',i,'expected',saved.result:sub(i,i+80),'observed',result:sub(i,i+80))
 end
 assert(saved.result==result,'Saved ordering or advice changed')
 if guideRestoreOrder then
  assert(releaseStartupInventory and inventoryLedRestore, 'The Guide started validation before establishing the owned facts')
 end
 if view=='Gear Guide' and variant=='search' then
  assert(firstGuideRestore=='bis-list-search','The remembered exact search did not start validation first')
 end
 local guideViewport = view=='Gear Guide' and (variant=='default' or variant=='large' or variant=='search' or variant=='activity')
 if (guideViewport or endgame and variant=='default') and fps==60 and not repairShortlist
  and not (savedGuidePhase and savedGuidePhase.damaged) then
  assert(validatedCachedViewport, 'The saved viewport was never published')
  local withinTarget = validatedCachedViewport/fps <= .100001
  print('cached_viewport_target_met='..tostring(withinTarget))
  if os.getenv('BBL_REQUIRE_GUIDE_TARGET') then assert(withinTarget, 'Cached Guide missed the 100 ms viewport target') end
  if endgame and not withinTarget and not os.getenv('BBL_SAVED_VIEWPORT_REPORT_ONLY') then
   cachedViewportFailure='Cached BiS List missed the 100 ms viewport target'
  end
 end
elseif expectsMiss then
 if mode=='native' and view=='Gear Guide' then
  assert(inheritedPersonalHits==0 and not scoreWork['BiS List leveling rows']
   and (scans>0 or inheritedHits>0 and (counters.comparisonMiss_native or 0)>0),
   'Changed native data restored personal Guide advice or scored the packaged Guide')
 else
  assert(inheritedHits==0 and scans>0,'Changed inputs reused an inherited page: '..inheritedHits)
 end
elseif transition then
 assert(inheritedHits==0 and char.guideComparisons~=transition and char.guideComparisons.generation~=transition.generation,
     "A changed publication reused the archived history")
 assert(next(transition.views) and next(char.guideComparisons.views) and pageReads>0,
     "Transition did not exercise the stale and current pages")
 print("changed_history_old_views=0 changed_history_new_views=ready")
elseif mode=='recover' then
 assert((counters.comparisonRestored or 0)>0,'An interrupted session restored no completed comparisons')
end
if cycleSpecs then
 local originalSpec=playerSpec
 local originalTalents=addon.ForeverScoring:GetPlayerTalentSignature()
 local alternative=originalSpec=='Protection' and 'Retribution' or 'Protection'
 local function selectSpec(spec, ranks)
  playerSpec=spec
  H.usePaladinReferenceTalents(spec,ranks)
  H.fireEvent('TRAIT_CONFIG_UPDATED',1)
  local selected, addButton = nil, UIDropDownMenu_AddButton
  UIDropDownMenu_AddButton = function(info)
   if info.value == (ui.classDropdown and spec or "Paladin/"..spec) and not info.disabled then selected = info.func end
  end
  assert(ui.specDropdown and ui.specDropdown.clickCover:IsVisible(), 'The spec menu is unavailable')
  ui.specDropdown.clickCover:Click()
  UIDropDownMenu_AddButton = addButton
  assert(selected, 'The spec menu did not offer '..spec)()
  for frame=1,replaySeconds*fps do
   H.now=H.now+1/fps;H.tick()
   local active=ui.currentWorkspaceTarget
   if active and active.selection.spec==spec and active.request and active.request.state=='ready'
    and not rating.workScheduled and not ui.guideStage and not pendingVerification() then return end
  end
  error('Changing specialization did not settle for '..spec)
 end
 selectSpec(alternative)
 local before, repeats = scores, repeatedScores
 local priorOwners, newInputs = {}, {}
 for owner, count in pairs(scoreWork) do priorOwners[owner] = count end
 local validate = rating.ValidateSavedNative
 function rating:ValidateSavedNative(dependencies, checkpoint, options)
  local owner = self.work and self.work.owner or 'outside work dispatcher'
  local observed = {}
  for key, value in pairs(options or {}) do observed[key] = value end
  observed.current = observed.current or function() return true end
  observed.usesObservation = function(key, item, inputs)
   local used = not options or options.usesObservation(key, item, inputs)
   if used then
    newInputs[owner] = newInputs[owner] or {}
    newInputs[owner][key] = item.slot
   end
   return used
  end
  return validate(self, dependencies, checkpoint, observed)
 end
 selectSpec(originalSpec,fixture.talentRanks)
 rating.ValidateSavedNative = validate
 assert(addon.ForeverScoring:GetPlayerTalentSignature()==originalTalents, 'Returning changed the recorded talents')
 for owner, total in pairs(scoreWork) do
  local calls = total - (priorOwners[owner] or 0)
  if calls > 0 then
   local facts = {}
   for identity, slot in pairs(newInputs[owner] or {}) do facts[#facts+1] = identity .. '/' .. slot end
   table.sort(facts)
   print('spec_return_work='..owner..' score_calls='..calls..' changed_native_inputs='..table.concat(facts,','))
   assert(#facts > 0, 'A spec return rescored without a changed native input in '..owner)
  end
 end
 print('scores_after_first_spec_return='..(scores-before)..' repeated_exact_comparisons='..(repeatedScores-repeats))
 assert(repeats==repeatedScores, 'Restoring the spec repeated an identical exact comparison')
 selectSpec(alternative)
 before=scores
 selectSpec(originalSpec,fixture.talentRanks)
 print('scores_after_restoring_original_spec='..(scores-before))
 assert(scores==before, 'Returning with unchanged comparison inputs repeated scoring')
end
if privateCharacter then
 local reasons, count = {}, 0
 for _ in pairs(exactScores) do count = count + 1 end
 for reason, misses in pairs(missReasons) do reasons[#reasons + 1] = reason .. '=' .. misses end
 table.sort(reasons)
 print('exact_comparisons_scored='..count..' repeated_exact_comparisons='..repeatedScores
  ..' miss_reasons='..table.concat(reasons, ','))
end
if captureControls and expectsHit and not repairShortlist then captureControls() end
if savedGuidePhase then
 savedGuidePhase.openDetails(ui)
 savedGuidePhase.checkRetention(ui, savedPath, char.guideComparisons.comparisons, literal, pageHits, pageReads, scores)
end
if savePath then
 local viewport = saved and saved.viewport
 if rememberScroll and mode=='seed' then
  local offset=math.floor(ui.contentScroll:GetVerticalScrollRange()*.55)
  assert(offset>0, 'The viewport fixture needs enough rows to scroll')
  ui.contentScroll:SetVerticalScroll(offset)
  for _=1,10 do H.now=H.now+1/fps; H.tick() end
  viewport={offset=offset,row=assert(topVisibleRow(), 'The scrolled viewport needs a visible item')}
  if variant=='large' then ui:Close() end
 end
 local logoutStarted=os.clock()
 H.fireEvent('PLAYER_LOGOUT')
 assert(#H.errors==0, table.concat(H.errors,'\n'))
 print(('PLAYER_LOGOUT_ms=%.3f'):format((os.clock()-logoutStarted)*1000))
 local out=assert(io.open(savePath,'w'))
 local saveStarted=os.clock()
 local characterText=literal(char)
 local characterBytes=#characterText
 out:write('return {character=',characterText,',result=',literal(result),',viewport=',literal(viewport),'}\n')
 local bytes=out:seek()
 out:close()
 local saveMs, allocated=(os.clock()-saveStarted)*1000, collectgarbage('count')
 characterText=nil
 collectgarbage('collect')
 print(('replay_save_bytes=%d replay_character_bytes=%d save_ms=%.3f lua_memory_kib=%.0f retained_lua_memory_kib=%.0f process_cpu_ms=%.3f'):format(
  bytes,characterBytes,saveMs,allocated,collectgarbage('count'),(os.clock()-processStarted)*1000))
end
if captureControls and repairShortlist then captureControls() end
print('browse_projection_reads='..browseProjectionReads..' restored='..restoredProjections)
-- The captured control supplies its own functional assertions. Its timing
-- receipt is evaluated independently from the captured workflow in FullData.
if not captureControls then assert(not cachedViewportFailure, cachedViewportFailure) end
if privateCharacter and os.getenv('BBL_REQUIRE_EXACT_REUSE') then
 assert(repeatedScores == 0, 'Scoring repeated on the same verified comparison inputs')
end

if savedGearShape then savedGearShape.finish(ui, equipment[1].id) end
if bootSearch then bootSearch.verify(rating) end
