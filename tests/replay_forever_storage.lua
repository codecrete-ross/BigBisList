-- Private synthetic lifecycle probe. Only read files produced by this probe.
-- Args: package root, seed|interrupt|reload|relog, synthetic file, count, optional zlib proxy.
local runtime, mode, path, count, proxy = arg[1], arg[2], arg[3], tonumber(arg[4]), arg[5]
local H = dofile("tests/lua_ui_harness.lua")
local function metric(name, value) print(name, value) end
local function ms() return os.clock() * 1000 end
local start = ms()
local reading = mode == "reload" or mode == "relog"
if reading then
    local f = assert(io.open(path, "rb"))
    assert(f:read("*l") == "-- synthetic comparison history " .. count)
    local cache = {comparisons = {}}
    for line in f:lines() do
        local key, scope, value = assert(loadstring(line))()
        if scope == true then cache.comparisons[key] = value
        elseif scope then
            cache[scope] = cache[scope] or {}
            cache[scope][key] = value
        else cache[key] = value end
    end
    f:close()
    BigBiSListCharDB = {forever = {guideComparisons = cache}}
else
    BigBiSListCharDB = {forever = {guideComparisons = {version = 11}, badgeDiagnostics = {probe = true},
        runtimeDiagnostics = {probe = true}, wishlist = {["9479"] = true}}}
end
metric("parse_ms", ms()-start)
GetBuildInfo = function() return "1.60.1", os.getenv("BBL_REPLAY_BUILD") or "71427", nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 49 end
GetInventoryItemID = function(_, slot) if slot == 1 then return 7719 end end
GetInventoryItemLink = function(_, slot) if slot == 1 then return "item:7719" end end
if proxy then
    Enum = Enum or {}
    Enum.CompressionMethod, Enum.CompressionLevel = {Deflate = 0}, {OptimizeForSpeed = 1}
    C_EncodingUtil = {}
    for fn, sym in pairs({CompressString="def", DecompressString="inf", EncodeBase64="encode", DecodeBase64="decode"}) do
        C_EncodingUtil[fn] = assert(package.loadlib(proxy, sym))
    end
end
start = ms()
local ui = H.loadForeverPackage(runtime)
metric("package_ms", ms()-start)
start = ms()
local addon, rating = BigBiSList, BigBiSList.ForeverGearRating
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon.DetectPlayerSpec = function() return "Retribution" end
addon:RefreshTooltipPlayerContext()
local db = addon:GetCharacterDB()
if not reading then
    assert(db.badgeDiagnostics.probe and db.runtimeDiagnostics.probe and db.wishlist["9479"])
    if runtime == "." then assert(not db.guideComparisons) end
end
metric("init_ms", ms()-start)
local owned = ui:GetOwnedSnapshot()
local context = rating:GetContext("Paladin", "Retribution", "LEVELING", 49, owned)
local item = context.catalog.items["9479"]
local inputs = {native={}, quests={}, recipes={}, standings={}, progression=ui:GetProgressionCacheKey()}
local function current() return true end
local calls, peak, frames, requestPeak = 0, 0, 0, 0
debugprofilestop = ms
local function drain()
    while rating.workScheduled do
        H.now = H.now + 1/60
        local t = ms()
        rating:DispatchWork(1/60)
        peak = math.max(peak, ms()-t)
        frames = frames + 1
        assert(frames < 2000000 and #H.errors == 0, table.concat(H.errors, "\n"))
    end
end
local advice = math.floor(count * 47738 / 150310)
local badges = math.floor(count * 14361 / 150310)
local results = count - advice - badges
local function scope(i)
    return "advice/" .. math.floor((i-1)/63) .. "/" .. string.rep("native gear facts/12345/", 3050)
end
local function tip(i)
    local id = i % 9727
    local text = {}
    for line = 1, 48 do
        text[line] = {method="AddDoubleLine", values={"Slot " .. line, "Replacement " .. id, .5, .7, .2, .4, .6, .8}}
    end
    return {tooltip=text, mark=false}
end
local function result(i)
    local group = math.floor((i-1)/12)
    if i % 12 == 1 then
        context.comparisonInputs = nil
        context.weights = {history=group}
        local worn = assert(next(context.equipmentFacts))
        local instance = context.equipmentFacts[worn]
        instance.facts = {id=7719, level=49, key="7719", stats={strength=group%940},
            detail=string.rep("native/strength/stamina/", 1530)}
    end
    local function score()
        calls = calls + 1
        local replacements = {}
        for n=1,10 do
            replacements[n] = {key="item:" .. (i%17067+n), name="Item " .. n, state="worn", slot=n,
                delta=i%57812, reason="Conditional adjustment " .. n}
        end
        return {status="upgrade", delta=i%57812, replacements=replacements}
    end
    local v = rating:CompareOnce(context,item,"item:9479","candidate/" .. ((i-1)%12),nil,score)
    assert(v.delta == i%57812 and v.replacements[10].key == "item:" .. (i%17067+10))
end
start = ms()
if reading then
    if advice > 0 then
        local v = assert(rating:ReadAdvice(owned, scope(1), "1", current))
        assert(v.mark == false and v.tooltip[48].values[2] == "Replacement 1")
    end
    if badges > 0 then assert(rating:ReadBadge("badge/2/0" .. string.rep("badge/",1900),"1") == false) end
    metric("first_draw_ms", ms()-start)
else
    for i=1,advice do
        assert(rating:SaveAdvice(owned,scope(i),tostring(i),tip(i),inputs,current))
        if mode == "seed" and i%128 == 0 then drain() end
    end
    for i=1,badges do
        rating:SaveBadge("badge/2/" .. math.floor((i-1)/5) .. string.rep("badge/",1900),tostring(i),false,true)
    end
end
for i=1,results do
    local first = ms()
    result(i)
    requestPeak = math.max(requestPeak,ms()-first)
    if mode == "seed" and i%128 == 0 then drain() end
end
if mode ~= "interrupt" then drain() end
metric("work_ms", ms()-start)
metric("scores",calls)
metric("peak_dispatch_ms",peak)
metric("peak_request_ms",requestPeak)
metric("frames",frames)
assert(calls == (reading and 0 or results), "unexpected scoring")
local cache = count > 0 and db.guideComparisons or {comparisons={}}
local total = 0
for _, rows in pairs(cache.comparisons) do for _ in pairs(rows) do total = total + 1 end end
assert(total == count, total)
if mode ~= "interrupt" then
    assert(not cache.pending or not next(cache.pending))
    for i=1,36000 do
        H.now = H.now + 1/60
        assert(not rating.workScheduled and not (rating.workFrame and rating.workFrame.scripts.OnUpdate))
    end
    metric("idle_dispatches",0)
end
local blocks, compressed = 0, 0
for _, bucket in pairs(cache.blocks or {}) do
    for _, data in pairs(bucket) do
        blocks = blocks+1
        if data:sub(1,1)=="z" then compressed = compressed+1 end
    end
end
metric("blocks",blocks)
metric("compressed",compressed)
metric("memory_kib",collectgarbage("count"))
if reading then return end
start = ms()
H.fireEvent("PLAYER_LOGOUT")
metric("logout_ms",ms()-start)
start = ms()
local f = assert(io.open(path,"wb"))
f:write("-- synthetic comparison history ",count,"\n")
-- Emit table fields in order without materializing every nested
-- subtable as a separate Lua string in the benchmark process.
local parts = {}
local function put(token)
    parts[#parts+1] = token
    if #parts == 4096 then
        f:write(table.concat(parts))
        parts = {}
    end
end
local function literal(v)
    if type(v) == "string" then put((("%q"):format(v):gsub("\\\n","\\n")))
    elseif type(v) ~= "table" then put(tostring(v))
    else
        put("{")
        local first = true
        for k,value in pairs(v) do
            if not first then put(",") end
            first = false
            put("[")
            literal(k)
            put("]=")
            literal(value)
        end
        put("}")
    end
end
local function row(key,scope,value)
    put("return ")
    literal(key)
    put(",")
    literal(scope)
    put(",")
    literal(value)
    put("\n")
end
for k,v in pairs(cache) do
    if k == "blocks" or k == "references" or k == "shared" then
        for id, data in pairs(v) do row(id,k,data) end
    elseif k ~= "comparisons" then row(k,false,v) end
end
for k,v in pairs(cache.comparisons) do row(k,true,v) end
f:write(table.concat(parts))
metric("bytes",f:seek())
assert(f:close())
metric("write_ms",ms()-start)
