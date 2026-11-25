-- Run with Lua 5.1. Timings use the host clock and include publication.
-- Args: FPS, view, optional input cache, output cache, frame ledger, duration seconds.
local H=dofile('tests/lua_ui_harness.lua')
local fixture=dofile('tests/fixtures/forever_level56_gear.lua')
local fps,view=tonumber(arg[1]) or 60,arg[2] or 'Gear Guide'
local replaySeconds=tonumber(arg[6]) or 45
local endgame=view=='Upgrades' or view=='By Slot'
local savedPath,savePath=arg[3]~='-' and arg[3],arg[4]~='-' and arg[4]
local equipment,bags=fixture.equipment,fixture.bags
local slots={Head=1,Neck=2,Shoulder=3,Chest=5,Waist=6,Legs=7,Feet=8,Wrist=9,Hands=10,Finger0=11,Finger1=12,Trinket0=13,Trinket1=14,Back=15,MainHand=16,OffHand=17,Ranged=18}
io.stdout:setvbuf('no')
GetBuildInfo=function() return '1.60.1','71091',nil,16001 end
UnitClass=function() return 'Paladin','PALADIN' end
UnitClassBase=function() return 'PALADIN' end
UnitRace=function() return 'Human','Human',1 end
UnitFactionGroup=function() return 'Alliance' end
UnitLevel=function() return endgame and 60 or 56 end
GetInventorySlotInfo=function(name) return slots[name:gsub('Slot$','')] end
GetInventoryItemID=function(_,slot) return equipment[slot] and equipment[slot].id end
GetInventoryItemLink=function(_,slot) return equipment[slot] and equipment[slot].link end
C_Container={GetContainerNumSlots=function(bag) local max=0;for index in pairs(bags[bag] or {}) do max=math.max(max,index) end;return max end,
GetContainerItemID=function(bag,index) return bags[bag] and bags[bag][index] and bags[bag][index].id end,
GetContainerItemLink=function(bag,index) return bags[bag] and bags[bag][index] and bags[bag][index].link end}
debugprofilestop=function() return os.clock()*1000 end
SlashCmdList={};strmatch=string.match;H.installMinimap()
local started=os.clock()
for line in io.lines('BigBiSList_Camelot.toc') do
 local file=line:match('^%s*(.-%.lua)%s*$');if file then assert(loadfile(file))('BigBiSList',{}) end
end
print('load ms',(os.clock()-started)*1000)

local addon=BigBiSList;local ui=addon.UI
local rating=addon.ForeverGearRating
local nativeReads, infoReads, callbacks, redraws=0,0,0,0
local cold={} -- Required native facts are available for this acceptance replay.
local locations={Head='INVTYPE_HEAD',Neck='INVTYPE_NECK',Shoulder='INVTYPE_SHOULDER',Back='INVTYPE_CLOAK',Chest='INVTYPE_CHEST',Waist='INVTYPE_WAIST',Legs='INVTYPE_LEGS',Feet='INVTYPE_FEET',Wrist='INVTYPE_WRIST',Hands='INVTYPE_HAND',Ring='INVTYPE_FINGER',Trinket='INVTYPE_TRINKET',['One Hand']='INVTYPE_WEAPON',['Main Hand']='INVTYPE_WEAPONMAINHAND',['Off Hand']='INVTYPE_SHIELD',['Two Hand']='INVTYPE_2HWEAPON',Ranged='INVTYPE_RANGED'}
local armor={Cloth=1,Leather=2,Mail=3,Plate=4,Shield=6}
local weapons={Axe=0,Bow=2,Gun=3,Mace=4,Polearm=6,Sword=7,Staff=10,['Fist Weapon']=13,Dagger=15,Thrown=16,Crossbow=18,Wand=19}
local nativeKeys={strength='ITEM_MOD_STRENGTH_SHORT',agility='ITEM_MOD_AGILITY_SHORT',stamina='ITEM_MOD_STAMINA_SHORT',intellect='ITEM_MOD_INTELLECT_SHORT',spirit='ITEM_MOD_SPIRIT_SHORT',armor='RESISTANCE0_NAME',block_value='ITEM_MOD_BLOCK_VALUE_SHORT',defense='ITEM_MOD_DEFENSE_SKILL_RATING_SHORT',spell_power='ITEM_MOD_SPELL_POWER_SHORT',dps='ITEM_MOD_DAMAGE_PER_SECOND_SHORT',attack_power='ITEM_MOD_ATTACK_POWER_SHORT'}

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
 return f and f.name or 'Unknown','item:'..id,3,60,f and f.level or 1,'Armor',f and f.armor_type or 'Miscellaneous',1,f and locations[f.slot] or 'INVTYPE_HEAD','icon',100
end
C_Item.GetItemInfoInstant=function(link)
 local f,id=facts(link)
 return id,'Armor','Plate',f and locations[f.slot] or 'INVTYPE_HEAD','icon',f and f.weapon_subtype and 2 or 4,f and (weapons[f.weapon_subtype] or armor[f.armor_type]) or 0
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
addon.DetectPlayerSpec=function() return 'Protection' end
for _,event in ipairs({'ADDON_LOADED','PLAYER_LOGIN','PLAYER_ENTERING_WORLD'}) do
 local before=os.clock();H.fireEvent(event,event=='ADDON_LOADED' and 'BigBiSList' or true,true)
 print(event..'_ms='..((os.clock()-before)*1000))
end
addon:SetContentMode(endgame and 'endgame' or 'leveling')
addon:SetSelection('Paladin','Protection',endgame and 'PR' or 'LEVELING',view)
addon:SetSelectedLevelingLevel(56,true)
local char=addon:GetCharacterDB()
if view=='Wishlist' then char.wishlist['9479']=true end
char.bankCache.links, char.bankCache.scanned = fixture.bank, true
if savedPath then
 local saved=dofile(savedPath)
 char.guideComparisons=saved
end
local costs={}
for _,name in ipairs({'RefreshControls','RenderLevelingTab','BuildPackedGuideModel','ApplyBodyLayout','RefreshDetails','CreateBody','CreateGearWorkspace','CreateDataRow','PublishGuidePage','BuildFilterPayload'}) do
 local fn=ui[name]
 ui[name]=function(self,...)
  local before,frame=os.clock(),H.now
  local result={fn(self,...)}
  if frame==H.now then costs[name]=math.max(costs[name] or 0,(os.clock()-before)*1000) end
  return unpack(result)
 end
end
local cacheHits,cacheReads,pageHits,pageReads=0,0,0,0
local read,page=rating.ReadSavedOpportunity,rating.GetSavedPreparedPage
function rating:ReadSavedOpportunity(...)
 local result=read(self,...);cacheReads=cacheReads+1;if result then cacheHits=cacheHits+1 end;return result
end
function rating:GetSavedPreparedPage(...)
 local result=page(self,...);pageReads=pageReads+1;if result then pageHits=pageHits+1 end;return result
end
local first,allGear,guideFirst,complete,frames,addonTimes,activeTimes={},nil,nil,nil,{},{},{}
local visibleGearFirst,visibleGearAll
local openStart=os.clock();ui:Open();print('open_ms='..((os.clock()-openStart)*1000))
local function literal(v)
 if type(v)=='string' then return string.format('%q',v) end
 if type(v)~='table' then return tostring(v) end
 local keys,parts={},{};for k in pairs(v) do keys[#keys+1]=k end
 table.sort(keys,function(a,b)return tostring(a)<tostring(b)end)
 for _,k in ipairs(keys) do parts[#parts+1]='['..literal(k)..']='..literal(v[k]) end
 return '{'..table.concat(parts,',')..'}'
end
for frame=1,fps*replaySeconds do
 local working=rating.workScheduled
 H.now=H.now+1/fps;local step=os.clock();H.tick()
 frames[#frames+1]=(os.clock()-step)*1000
 local stats=ui:GetPerformanceStats()
 addonTimes[#addonTimes+1]=stats.timingFrame==H.now and stats.frameTime or 0
 if working then activeTimes[#activeTimes+1]=addonTimes[#addonTimes] end
 local request=ui.gearPreparation and ui.gearPreparation.preparations.gear
 if request then
  for _,row in ipairs(request.rows or {}) do
   if row.gearRated and not first.gear then first.gear=frame end
  end
  if request.ready and not allGear then allGear=frame end
  if view=='Equipped' and ui.gearFrame and ui.gearFrame:IsVisible() then
   local completeLabels=request.ready
   for _,row in ipairs(request.rows or {}) do
    if row.item_id then
     local tile=ui.gearFrame.slots[row.slotKey]
     local label=tile and tile.label:GetText()
     local useful=tile and tile.gearData and tile.gearData.gearRated and label
      and label~='' and label~='...' and label~='Loading' and label~='Updating'
     if useful and not visibleGearFirst then visibleGearFirst=frame end
     if not useful then completeLabels=false end
    end
   end
   if completeLabels and not visibleGearAll then visibleGearAll=frame end
  end
 end
 if not guideFirst and ui.renderModel and (ui.renderModel.rowCount or 0)>0 then guideFirst=frame end
 if not complete and ui.lastGuideRender and ui.lastGuideRender.done and not ui.guideStage then complete=frame end
end
if arg[5] then
 local ledger=assert(io.open(arg[5],'w'))
 ledger:write('frame,fps,view,whole_ms,addon_ms\n')
 for frame,ms in ipairs(frames)do
  ledger:write(string.format('%d,%d,%s,%.6f,%.6f\n',frame,fps,view,ms,addonTimes[frame]))
 end
 ledger:close()
end
local function summary(label,values)
 table.sort(values);local peak=values[#values];local p95=values[math.ceil(#values*.95)];local overruns=0
 for _,value in ipairs(values) do if value>2.000001 then overruns=overruns+1 end end
 print(label..'_p95_ms='..p95..' peak_ms='..peak..' over_2ms='..overruns)
end
local function elapsed(frame)return frame and string.format('%.1f',frame/fps*1000) or 'unavailable'end
print('fps='..fps..' view='..view..' gear_first_ms='..elapsed(first.gear)..' gear_all_ms='..elapsed(allGear)..' guide_first_ms='..elapsed(guideFirst)..' guide_all_ms='..elapsed(complete))
if view=='Equipped' then print('gear_visible_first_ms='..elapsed(visibleGearFirst)..' gear_visible_all_ms='..elapsed(visibleGearAll)) end
summary('whole_harness',frames);summary('addon',addonTimes);summary('active_addon',activeTimes)
for key,stat in pairs(ui:GetPerformanceStats().timings or {}) do print('timing '..key,stat,ui:GetPerformanceStats().totalTimes[key]) end
assert(#H.errors==0,table.concat(H.errors,'\n'))
assert(ui:GetSelection().tab==view,'The requested view was not selected')
if view=='Equipped' then assert(visibleGearFirst and visibleGearAll,'My Gear did not display advice')
else assert(guideFirst,'The requested view did not publish content') end
if view=='Gear Guide' then assert(complete,'The Guide did not finish') end
assert(#(rating.workQueue or {})==0 and not rating.workScheduled,'Background work did not settle')
local before=nativeReads+infoReads+callbacks
for i=1,fps*5 do H.now=H.now+1/fps;H.tick() end
assert(before==nativeReads+infoReads+callbacks,'Idle polling')
for name,ms in pairs(costs) do print('atomic '..name,ms) end
print('cache hits/reads',cacheHits,cacheReads,'page hits/reads',pageHits,pageReads)
print('idle=settled native_reads='..nativeReads..' metadata_reads='..infoReads..' callbacks='..callbacks)
if savePath then local out=assert(io.open(savePath,'w'));out:write('return ',literal(char.guideComparisons),'\n');out:close() end
