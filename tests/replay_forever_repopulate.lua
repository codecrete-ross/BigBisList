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
-- Validate identity with the actual writer first, in a separate process.
-- This conversion only changes the representation of shared dictionaries.
-- Keep the complete source generation, including its original publication,
-- unchanged even when the destination would discard all of its numbers.
local identity = assert(old.generation)
local size, guid = identity:match(";number:8=(%d+):([^}]+)}$")
assert(guid and #guid == tonumber(size))
UnitGUID = function() return guid end
local generation = up(up(rating.GetSavedPreparedPage, "savedCache"), "generation")
local destination = assert(generation())
local sourceBuild = assert(identity:match(";number:7=5:(%d+);number:8="))
assert(sourceBuild == arg[5], "Wrong archived replay build")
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
assert(root.generation == identity)
if destination ~= identity then
    -- Exercise the reader on an actual changed writer. Never give the
    -- converted records a current key or count an invalidation as reuse.
    local import = up(rating.GetSavedPreparedPage, "savedCache")
    assert(import("views"))
    local accepted = db.guideComparisons
    assert(accepted.generation == destination and accepted ~= root
        and not next(accepted.views) and not next(accepted.comparisons),
        "Unproven archived dependencies were silently reused")
    assert(root.generation == identity and next(root.views) and next(root.comparisons))
    print("history transition rejected stale input")
end
print("legacy reset and fixture repopulation passed",count,
    destination == identity and "matching-generation" or "different-generation")
