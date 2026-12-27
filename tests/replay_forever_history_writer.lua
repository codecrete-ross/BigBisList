-- Isolated test for sealed format 11. No player identifiers are logged.
local H=dofile("tests/lua_ui_harness.lua")
local f=dofile(arg[2])
local c=f.character.forever or f.character
local old=assert(c.guideComparisons)
assert(old.version==11)
local size,guid=old.generation:match(";number:8=(%d+):([^}]+)}$")
assert(guid and tonumber(size)==#guid)
UnitGUID=function() return guid end
GetBuildInfo=function() return "1.60.1",arg[3],nil,16001 end
UnitClass=function() return "Paladin","PALADIN" end
UnitClassBase=function() return "PALADIN" end
UnitRace=function() return "Human","Human",1 end
UnitFactionGroup=function() return "Alliance" end
UnitLevel=function() return 60 end
H.loadForeverPackage(arg[1])
local addon=BigBiSList
BigBiSListCharDB={forever={guideComparisons=old}}
addon:EnsureDatabase()
local function up(fn,wanted)
 for i=1,100 do
   local name,val=debug.getupvalue(fn,i)
   if name==wanted then return val end
 end
 error(wanted)
end
local rating=addon.ForeverGearRating
local cache=up(rating.GetSavedPreparedPage,"savedCache")
local generation=up(cache,"generation")
assert(generation(old)==old.generation,"legacy writer rejected the source")
assert(addon:GetCharacterDB().guideComparisons==old)
local n,m=0,0
for _ in pairs(old.comparisons) do n=n+1 end
for _ in pairs(old.views) do m=m+1 end
assert(n>0 and m>0 and not next(H.errors))
print("validated",arg[3],old.version,n,m)
