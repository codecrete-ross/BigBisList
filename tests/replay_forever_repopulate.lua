-- Test-only rebuild of a verified replay writer's output. No client saves.
-- Preserve the archived oracle independently of the candidate's cold seed.
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "1.60.1", arg[4], nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
H.loadForeverPackage(arg[1])
local addon, rating = BigBiSList, BigBiSList.ForeverGearRating
local file = assert(io.open(arg[2], "rb"))
assert(file:read(8) == "return {")
file:close()
local fixture = dofile(arg[2])
local char = fixture.character.forever or fixture.character
local old = assert(char.guideComparisons)
assert(old.version == 11)
local sentinel = {}
BigBiSListCharDB = {forever={guideComparisons=old, unrelated=sentinel}}
addon:EnsureDatabase()
local db = addon:GetCharacterDB()
assert(not db.guideComparisons and db.unrelated == sentinel)
local function up(fn, wanted)
    for i=1,100 do
        local name, value = debug.getupvalue(fn, i)
        if name == wanted then return value end
    end
    error(wanted)
end
local share = up(rating.CompareOnce, "sharedValue")
local storage = up(share, "storage")
local identity = old.generation
local inherited = arg[5] == "71309" and arg[4] == "71309"
if arg[5] and (arg[5] ~= arg[4] or inherited) then
    -- The original must validate under its own contract first. Build a new
    -- test history for the same character without touching the source file.
    assert(inherited or (arg[5] == "71346" and (arg[4] == "71427" or arg[4] == "71619")))
    local size, guid = identity:match(";number:8=(%d+):([^}]+)}$")
    assert(guid and #guid == tonumber(size))
    UnitGUID = function() return guid end
    local generation = up(up(rating.GetSavedPreparedPage, "savedCache"), "generation")
    local getBuild = GetBuildInfo
    GetBuildInfo = function() return "1.60.1", arg[5], nil, 16001 end
    local published = BigBiSListData.published_gear
    local current = published.signature
    -- Both sealed writers predate the two Ironfeather route corrections.
    assert(current == "b073df148ac415a4ec1c6eaf75b3959e793f9c3c0ef810a8b227512336a0a5ab"
        or current == "2855d5a6c399e1d9198193f872e88636ab029cee20bca7f27731275d920cff2d"
        -- Dec 25 changed Holy Two Hand and Discipline Legs only. The sealed
        -- Protection and Retribution profiles, situations and sets match.
        -- This is a fixture import, never a live comparison migration.
        or (current == "6a72014b208b6486337a9f4f552d97a8332fc72fa019dee45d4920b2a75c2405"
            and published.comparison_signature == "8c062645ac657846bdc410d0ca88917c9b2ab62c6d11ecf380949b7cf6bc7b0f"),
        "Review the historical fixture against the new publication")
    published.signature = "e9e4716ca49a1c7fd9e5fbbd55e1e40a92334693f4b5d07658fc28e1983d2b8a"
    assert(generation() == identity, "Unrecognized historical replay generation")
    published.signature = current
    GetBuildInfo = getBuild
    identity = assert(generation())
    assert(identity ~= old.generation)
end
local root = {version=12, generation=identity, bytes=0, views=old.views, comparisons={},
    comparisonHistory=old.comparisonHistory}
db.guideComparisons = root
local cache, ids = {root=root}, {}
for kind, values in pairs(old.shared) do
    ids[kind] = {}
    for k,v in pairs(values) do ids[kind][k] = assert(share(cache, kind, v)) end
end
for _, witness in pairs(root.comparisonHistory) do witness[1] = assert(ids.inputs[witness[1]]) end
local count = 0
for name, records in pairs(old.comparisons) do
    local input = tonumber(name:match("^result/3/(%d+)$"))
    local scope = input and "result/3/" .. assert(ids.inputs[input]) or name
    local target = root.comparisons[scope] or {}
    root.comparisons[scope] = target
    for key, record in pairs(records) do
        assert(not target[key])
        for _, node in ipairs(record.nodes) do
            local map = node[1]=="facts" and ids.facts or node[1]=="layout" and ids.layouts
            if map then node[2] = assert(map[node[2]]) end
        end
        target[key] = record
        storage.queue(cache, scope, key)
        count = count+1
    end
end
debugprofilestop = function() return os.clock()*1000 end
for i=1,60000 do
    if not rating.workScheduled then break end
    H.now = H.now + 1/60
    rating:DispatchWork(1/60)
end
assert(#H.errors==0 and count>0 and not next(root.pending), table.concat(H.errors,"\n"))
addon:EnsureDatabase()
assert(db.guideComparisons==root)
char.guideComparisons=root
local out=assert(io.open(arg[3],"wb"))
local function emit(v)
    if type(v)=="string" then out:write(("%q"):format(v))
    elseif type(v)=="number" then out:write(("%.17g"):format(v))
    elseif type(v)~="table" then out:write(tostring(v))
    else
        out:write("{")
        local keys={}
        for k in pairs(v) do keys[#keys+1]=k end
        table.sort(keys,function(a,b) return type(a)..tostring(a)<type(b)..tostring(b) end)
        for _,k in ipairs(keys) do out:write("["); emit(k); out:write("]="); emit(v[k]); out:write(",") end
        out:write("}")
    end
end
out:write("return ")
emit(fixture)
assert(out:close())
print("legacy reset and fixture repopulation passed",count)
