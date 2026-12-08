-- Reach the generated dispatchers through both bundled publishers.
local H = dofile("tests/lua_ui_harness.lua")
local archive = assert(arg[1])
H.loadForeverPackage(archive)
local broker = LibStub("LibDataBroker-1.1")
local icon = LibStub("LibDBIcon-1.0")
local identity, all = {}, {}
local name = "Forever regression data source"
local function receive(event, ...)
    all[#all + 1] = {event, ...}
end
broker.RegisterCallback(identity, "LibDataBroker_DataObjectCreated", receive)
broker.RegisterCallback(identity, "LibDataBroker_AttributeChanged", receive)
icon.RegisterCallback(identity, "LibDBIcon_IconCreated", receive)
local object = assert(broker:NewDataObject(name, {type = "data source", text = "before", icon = 134400}))
assert(all[1][1] == "LibDataBroker_DataObjectCreated" and all[1][2] == name and all[1][3] == object)
object.text = "after"
assert(all[2][1] == "LibDataBroker_AttributeChanged" and all[2][2] == name
    and all[2][3] == "text" and all[2][4] == "after" and all[2][5] == object)
icon:Register(name, object, {hide = false})
assert(all[3][1] == "LibDBIcon_IconCreated" and all[3][2] == icon:GetMinimapButton(name) and all[3][3] == name)
broker.UnregisterAllCallbacks(identity)
icon.UnregisterCallback(identity, "LibDBIcon_IconCreated")
object.text = "quiet"
assert(#all == 3 and #H.errors == 0, table.concat(H.errors, "\n"))
local created, changed = "LibDataBroker_DataObjectCreated", "LibDataBroker_AttributeChanged"
local function fault(message)
    return function() error(message) end
end
broker.RegisterCallback({}, created, fault("fixture data object creation error"))
broker.RegisterCallback({}, changed, fault("fixture attribute change error"))

local registering, deferred = {}, {}
local observed = {}
function registering:OnChange(event, nameSeen, key, value, proxy)
    assert(event == changed and nameSeen == name and proxy == object)
    observed[#observed + 1] = key .. "/" .. value
    if key == "text" then
        broker.RegisterCallback(deferred, changed, function(_, _, nextKey, nextValue)
            observed[#observed + 1] = nextKey .. "/" .. nextValue .. "/deferred"
        end)
        object.label = "inside"
    end
end
broker.RegisterCallback(registering, changed, "OnChange")
assert(broker:NewDataObject("Forever callback error target"))
assert(#H.errors == 1 and H.errors[1]:find("fixture data object creation error", 1, true))
object.text = "outside"
assert(#observed == 2 and observed[1] == "text/outside" and observed[2] == "label/inside",
    "A nested dispatch changed its arguments or visited a deferred registration")
object.label = "later"
assert(#observed == 4, "Deferred registration did not reach exactly one subsequent publication")
local last = {[observed[3]] = true, [observed[4]] = true}
assert(last["label/later"] and last["label/later/deferred"], "Deferred registration lost its next event")
assert(#H.errors == 4)
for index = 2, #H.errors do assert(H.errors[index]:find("fixture attribute change error", 1, true)) end
print("Packaged dispatchers exercised at arities 3 and 5, including callback errors and deferred registration")
