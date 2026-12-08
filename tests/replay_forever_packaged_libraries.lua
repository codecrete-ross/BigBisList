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
print("Packaged dispatchers exercised at arities 3 and 5")
