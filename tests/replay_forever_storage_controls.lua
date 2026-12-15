-- Exercise the real comparison journal and advice readers without a player save.
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "1.60.1", os.getenv("BBL_REPLAY_BUILD") or "71427", nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 49 end
local ui = H.loadForeverPackage(arg[1] or ".")
local addon, rating = BigBiSList, BigBiSList.ForeverGearRating
local before = {version=11, comparisons={legacy=true}}
local char = {guideComparisons=before, badgeDiagnostics={sentinel=1}, runtimeDiagnostics={sentinel=2},
    wishlist={["9479"]=true}, bankCache={links={"item:9479"}}, unrelated={a=1}}
BigBiSListCharDB = {forever=char}
H.fireEvent("ADDON_LOADED","BigBiSList")
assert(not char.guideComparisons and char.badgeDiagnostics.sentinel==1 and char.runtimeDiagnostics.sentinel==2)
assert(char.wishlist["9479"] and char.bankCache.links[1]=="item:9479" and char.unrelated.a==1)
local owned = ui:GetOwnedSnapshot()
local function current() return true end
local function write(scope, key, text)
    local inputs = {native={}, quests={}, recipes={}, standings={}, progression=ui:GetProgressionCacheKey()}
    assert(rating:SaveAdvice(owned, scope, key, {mark=false, tooltip={{method="AddLine",
        values={[1]=text,[3]=.25,[5]=false}}}}, inputs, current))
end
local function read(scope, key)
    local v = rating:ReadAdvice(owned,scope,key,current)
    if v then
        local args = v.tooltip[1].values
        assert(v.mark==false and args[3]==.25 and args[5]==false)
        return args[1]
    end
end
local function settle()
    for i=1,1000 do
        if not rating.workScheduled then break end
        H.now = H.now + 1/60
        rating:DispatchWork(1/60)
    end
    assert(#H.errors==0 and not rating.workScheduled,table.concat(H.errors,"\n"))
end
-- Opaque tokens isolate API failure and fallback behavior from the zlib benchmark.
local tokens, seq, max = {}, 0, 0
Enum = Enum or {}
Enum.CompressionMethod, Enum.CompressionLevel = {Deflate=0},{OptimizeForSpeed=1}
local function compress(s, method, level)
    assert(method==0 and level==1)
    max = math.max(max,#s)
    seq = seq+1
    tokens[tostring(seq)] = s
    return tostring(seq)
end
C_EncodingUtil = {CompressString=compress, EncodeBase64=function(x) return x end,
    DecodeBase64=function(x) return x end, DecompressString=function(x) return tokens[x] end}
local a,b = "advice/one","advice/two"
local text = string.rep("same/;\001|{}",1900)
write(a,"1",text)
write(b,"2",text)
write(b,"3","unrelated")
local root = char.guideComparisons
assert(root.version==12 and root.pending and read(a,"1")==text)
H.fireEvent("PLAYER_LOGOUT")
assert(root.pending[a] and not root.blocks)
settle()
assert(max==8192 and not next(root.pending))
local x,y,z = root.comparisons[a]["1"],root.comparisons[b]["2"],root.comparisons[b]["3"]
assert(x.nodes==y.nodes and x.nodes~=z.nodes and x.packed and y.packed)
local id = x.nodes:match("^[^,]+")
local blocks, counts = root.blocks[tonumber(id)%256], root.references[tonumber(id)%256]
assert(blocks[id]:sub(1,1)=="z" and counts[id]==2)
assert(read(a,"1")==text and read(b,"2")==text)
local old = z.nodes
z.nodes = x.nodes
assert(not read(b,"3"),"invalid reference accepted")
z.nodes = old
blocks[id] = "z-1"
assert(not read(a,"1") and not read(b,"2") and read(b,"3")=="unrelated")
write(a,"1",text)
settle()
assert(read(a,"1")==text and read(b,"3")=="unrelated")
write(b,"2","changed")
settle()
assert(not blocks[id] and read(b,"2")=="changed" and read(a,"1")==text)
for i,fn in ipairs({function() error("unavailable") end, function() end, function() return "bogus" end}) do
    C_EncodingUtil.CompressString = fn
    local key = "fallback" .. i
    write(a,key,key)
    settle()
    local record = root.comparisons[a][key]
    assert(root.blocks[tonumber(record.nodes)%256][record.nodes]:sub(1,1)=="r" and read(a,key)==key)
end
write(a,"race","obsolete")
write(a,"race","new")
settle()
assert(read(a,"race")=="new")
-- Faults must trip the specific invariant, including failures in the
-- verifier itself that might otherwise make an empty history look cheap.
local function verify()
    local seen, counts = {}, {}
    for _, rows in pairs(root.comparisons) do
        for _, record in pairs(rows) do
            assert(not seen[record], "duplicate record")
            seen[record] = true
            for block in record.nodes:gmatch("[^,]+") do
                counts[block] = (counts[block] or 0)+1
            end
        end
    end
    assert(root.comparisons[a].race, "lost write")
    for _, bucket in pairs(root.references) do
        for key, count in pairs(bucket) do
            assert(counts[key]==count, "invalid reference count")
            counts[key] = nil
        end
    end
    assert(not next(counts), "missing reference")
end
local function reject(reason,check)
    local ok,err = pcall(check)
    assert(not ok and tostring(err):find(reason,1,true),reason)
end
verify()
local store = root.comparisons[a]
store.duplicate = store.race
reject("duplicate record",verify)
store.duplicate = nil
local retained = store.race
store.race = nil
reject("lost write",verify)
store.race = retained
local original = retained.nodes
retained.nodes = store["1"].nodes
reject("invalid reference count",verify)
assert(not read(a,"race"),"stale result reached a reader")
retained.nodes = original
assert(read(a,"race")=="new")
verify()
-- Different first two little-endian words cancel in the 65599 hash.
-- Both scopes must survive exact matching, a lost fragment and a repair.
local suffix = string.rep("s", 4096)
local prefix = "advice/" .. string.rep("x", 1017)
local left = prefix .. string.char(0,0,0,0,63,0,1,0) .. string.rep("y", 1016) .. suffix
local right = prefix .. string.char(1,0,0,0,0,0,0,0) .. string.rep("y", 1016) .. suffix
write(left,"1","left")
write(right,"1","right")
settle()
assert(not root.comparisons[left] and not root.comparisons[right])
assert(read(left,"1")=="left" and read(right,"1")=="right")
local collision, token
for _, bucket in pairs(root.fragments) do
    if next(bucket,next(bucket)) then
        collision = bucket
        for id, part in pairs(bucket) do if part:byte()==0 then token = id end end
    end
end
assert(collision and token, "control did not exercise a fragment collision")
local held = collision[token]
collision[token] = nil
assert(not read(left,"1"), "missing fragment retained a stale hit")
assert(read(right,"1")=="right", "damaged sibling hid an intact fragment")
collision[token] = held
assert(read(left,"1")=="left")
local badge = "badge/2/" .. prefix .. suffix
rating:SaveBadge(badge, "item", false, true)
assert(rating:ReadBadge(badge,"item")==false and rating:ReadBadgeFromStore(root,badge,"item")==false)
assert(rating:ReadBadge(badge.."changed","item")==nil)
-- A pre-existing raw version 12 scope is authoritative on upgrade.
local raw = "advice/" .. suffix .. "/legacy"
root.comparisons[raw] = root.comparisons[a]
assert(rating:SavedScopeRecords(root,raw)==root.comparisons[a])
root.comparisons[raw] = nil
addon:EnsureDatabase()
assert(char.guideComparisons==root)
print("migration, journal, shared blocks, damaged reference, local repair, fallback, supersession passed")
