-- Exercise registration against an already live callback set. All changes use the public APIs.
local H = dofile("tests/lua_ui_harness.lua")
-- An older shared stub can already exist when the addon loads.
local previous = {minor = 1, libs = {["Earlier shared fixture"] = {}}, minors = {["Earlier shared fixture"] = 1}}
local registered = previous.libs["Earlier shared fixture"]
LibStub = previous
local root = assert(arg[1])
H.loadForeverPackage(root)
assert(LibStub == previous and LibStub.minor == 2 and LibStub("Earlier shared fixture") == registered,
    "Upgrading a shared stub lost its registered library")
local api = LibStub("CallbackHandler-1.0")
local target, subscriber, replacement, late, removed = {}, {}, {}, {}, {}
local registry = api:New(target)
local calls, used = {}, {}
function registry:OnUsed(owner, event)
    assert(owner == target)
    used[#used + 1] = event
end
local function note(name)
    return function(event) calls[#calls + 1] = name .. "/" .. event end
end
local function fail() error("A retired or deferred callback ran in the wrong dispatch") end
target.RegisterCallback(subscriber, "live", function()
    target.RegisterCallback(late, "live", note("late"))
    target.RegisterCallback(removed, "new", fail)
    target.UnregisterCallback({}, "live")
    target.UnregisterCallback({}, "no-event")
    target.UnregisterCallback({}, "new")
    target.UnregisterCallback(removed, "new")
    target.RegisterCallback(subscriber, "live", note("replacement"))
    calls[#calls + 1] = "initial/live"
end)
registry:Fire("live")
assert(#calls == 1 and calls[1] == "initial/live" and used[1] == "live",
    "Finishing a live event ran a deferred callback during its original dispatch")
registry:Fire("new")
assert(#H.errors == 0, "A callback removed while queued ran after registration")
assert(#used == 1, "Finishing a live event re-announced an active event or announced a removed event")
registry:Fire("live")
assert(#calls == 3)
local observed = {[calls[2]] = true, [calls[3]] = true}
assert(observed["late/live"] and observed["replacement/live"], "An active replacement or deferred callback was lost")
local ended = 0
function registry:OnUnused(owner, event)
    assert(owner == target and event == "live")
    ended = ended + 1
end
target.UnregisterCallback(replacement, "live")
target.UnregisterCallback(subscriber, "live")
assert(ended == 0, "The still-used event was retired")
target.UnregisterCallback(late, "live")
assert(ended == 1, "The last listener did not retire its event")
registry:Fire("live")
assert(#calls == 3 and #H.errors == 0, "A removed callback stayed callable")
local ok, failure = pcall(target.UnregisterCallback, nil, "live")
assert(not ok and tostring(failure):find("bad 'self'", 1, true), "A missing callback receiver was accepted")
-- A default registry has no optional lifecycle methods.
local plain = {}
local plainRegistry = api:New(plain)
plain.RegisterCallback(subscriber, "outer", function()
    plain.RegisterCallback(late, "later", note("default"))
end)
plainRegistry:Fire("outer")
plainRegistry:Fire("later")
plain.UnregisterCallback(late, "later")
plainRegistry:Fire("later")
assert(#calls == 4 and calls[4] == "default/later" and #H.errors == 0)
-- An embedding host can discard an event bucket through the returned registry table.
local host = {}
local hosted = api:New(host)
host.RegisterCallback(subscriber, "outer", function()
    host.RegisterCallback(late, "recreated", note("restored"))
    assert(hosted.events.recreated)
    hosted.events.recreated = nil
end)
hosted:Fire("outer")
hosted:Fire("recreated")
assert(#calls == 5 and calls[5] == "restored/recreated" and #H.errors == 0,
    "A host-discarded event bucket lost a queued callback")
print("Bundled in-flight callback registration and cancellation passed", #calls, #used)

local broker = LibStub("LibDataBroker-1.1")
local label = "Fixture shared broker"
local object = assert(broker:NewDataObject(label, {text = "before", [1] = "first"}))
local notifications = 0
broker.RegisterCallback({}, "LibDataBroker_AttributeChanged", function(event, name, key, value, given)
    assert(name == label and key == "text" and given == object and type(value) == "string")
    notifications = notifications + 1
end)
object.text = "before"
assert(notifications == 0, "An unchanged assignment emitted a second attribute notice")
object.text = "updated"
assert(notifications == 1)
local unregistered = setmetatable({}, broker.domt)
unregistered.text = "local value"
assert(unregistered.text == "local value" and not broker:GetNameByDataObject(unregistered) and notifications == 1)
local fields = {}
for key, value in broker:pairs(object) do fields[key] = value end
assert(fields.text == "updated" and fields[1] == "first")
local entries = {}
for index, value in broker:ipairs(label) do entries[index] = value end
assert(entries[1] == "first" and #entries == 1)
-- Retained state models an embedded lower-minor registry. The archive owns the upgrade.
local callbacks = broker.callbacks
LibStub.minors["LibDataBroker-1.1"] = 3
assert(loadfile(root .. "/lib/LibDataBroker-1.1/LibDataBroker-1.1.lua"))()
assert(LibStub("LibDataBroker-1.1") == broker and select(2, LibStub("LibDataBroker-1.1")) == 4)
assert(broker.callbacks == callbacks and broker:GetDataObjectByName(label) == object)
object.text = "still registered"
assert(notifications == 2 and #H.errors == 0, "The shared broker upgrade lost an existing subscription")
local currentBroker = LibStub("LibDataBroker-1.1")
assert(loadfile(root .. "/lib/LibDataBroker-1.1/LibDataBroker-1.1.lua"))()
assert(LibStub("LibDataBroker-1.1") == currentBroker and currentBroker:GetDataObjectByName(label) == object,
    "An equal-version load replaced the registered broker")
