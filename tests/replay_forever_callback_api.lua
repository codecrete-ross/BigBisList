-- Exercise the external library API separately from the bundled publishers.
local H = dofile("tests/lua_ui_harness.lua")
H.loadForeverPackage(assert(arg[1]))
local callback = LibStub("CallbackHandler-1.0")
local target = {}
local registry = callback:New(target)
local function expectError(fn, description, ...)
    local success, failure = pcall(fn, ...)
    assert(not success and tostring(failure):find(description, 1, true), tostring(failure))
end
expectError(callback.New, "deprecated", callback, {}, nil, nil, nil, true)
expectError(target.RegisterCallback, "'eventname' - string expected", {}, false, function() end)
expectError(target.RegisterCallback, "'methodname' - string or function expected", {}, "fixture", 1)
expectError(target.RegisterCallback, "self was not a table", "addonId", "missing", "OnTest")
expectError(target.RegisterCallback, "use your own 'self'", target, "missing", "OnTest")
expectError(target.RegisterCallback, "not found on self", {}, "missing", "OnTest")
expectError(target.RegisterCallback, "table or string or thread expected", 1, "fixture", function() end)
expectError(target.UnregisterCallback, "bad 'self'", target, "fixture")
expectError(target.UnregisterCallback, "'eventname' - string expected", {}, false)
expectError(target.UnregisterAllCallbacks, "missing 'self'")
expectError(target.UnregisterAllCallbacks, "supply a meaningful 'self'", target)
local alternate = {}
callback:New(alternate, "Add", "Remove", false)
assert(type(alternate.Add) == "function" and type(alternate.Remove) == "function" and not alternate.UnregisterAllCallbacks)

local used, unused, calls = 0, 0, 0
function registry:OnUsed(owner, event)
    assert(self == registry and owner == target and type(event) == "string")
    used = used + 1
end
function registry:OnUnused(owner, event)
    assert(self == registry and owner == target and type(event) == "string")
    unused = unused + 1
end
local id = "external addon fixture"
local receiver = {}
local thread = coroutine.create(function() end)
local seen = {}
function receiver:Explicit(prefix, event, ...)
    assert(prefix == nil and event == "Arguments" and self == receiver)
    local count = select("#", ...)
    for index = 1, count do
        local value = select(index, ...)
        if index == 2 then assert(value == nil)
        else assert(value == index) end
    end
    seen[count + 1] = (seen[count + 1] or 0) + 1
end
function receiver:Default(event) assert(event == "Default"); calls = calls + 1 end
target.RegisterCallback(receiver, "Default")
target.RegisterCallback(receiver, "Arguments", "Explicit", nil)
target.RegisterCallback(id, "Arguments", function(marker, event, ...)
    assert(marker == nil and event == "Arguments")
    calls = calls + 1
end, nil)
target.RegisterCallback(thread, "Thread", function(event)
    assert(event == "Thread")
    calls = calls + 1
end)
registry:Fire("Default")
registry:Fire("Thread")
registry:Fire("unused")
local payload = {}
for index = 1, 55 do if index ~= 2 then payload[index] = index end end
for arity = 1, 55 do
    registry:Fire("Arguments", unpack(payload, 1, arity - 1))
    assert(seen[arity] == 1)
end
assert(calls == 57 and used == 3 and unused == 0, table.concat({calls,used,unused,table.concat(H.errors,"|")}," / "))

local queued, removed = {}, {}
target.RegisterCallback({}, "outer", function()
    target.RegisterCallback(queued, "deferred", function(event) assert(event == "deferred"); calls = calls + 1 end)
    target.RegisterCallback(removed, "later", function() error("a removed deferred callback ran") end)
    target.UnregisterCallback(removed, "later")
    target.RegisterCallback(removed, "another", function() error("a removed deferred callback ran") end)
    target.UnregisterAllCallbacks(removed, thread)
end)
registry:Fire("outer")
registry:Fire("deferred")
registry:Fire("later")
registry:Fire("another")
registry:Fire("Thread")
assert(calls == 58 and used == 5 and unused == 1, table.concat({calls,used,unused,table.concat(H.errors,"|")}," / "))
target.UnregisterCallback(receiver, "Default")
target.UnregisterAllCallbacks(id, receiver, queued)
registry:Fire("Arguments")
registry:Fire("deferred")
assert(calls == 58 and unused == 4, table.concat({calls,used,unused,table.concat(H.errors,"|")}," / "))
assert(#H.errors == 0, table.concat(H.errors, "\n"))

-- The dispatch closure holds next, xpcall, eh, method, call, and all
-- forwarded arguments, including the event name.
-- The first over-limit public call must fail in Lua 5.1.5 before execution.
local boundaryTarget = {}
local boundary = callback:New(boundaryTarget)
boundaryTarget.RegisterCallback({}, "Limit", function() error("an over-limit dispatcher executed") end)
expectError(boundary.Fire, "upvalues", boundary, "Limit", unpack(payload, 1, 55))
print("callback-api-arities", 1, 55, "first rejected", 56)
