-- Drive the external broker and minimap APIs from the exact archive.
local H = dofile("tests/lua_ui_harness.lua")
local root = assert(arg[1])
H.loadForeverPackage(root)
local broker = LibStub("LibDataBroker-1.1")
local icons = LibStub("LibDBIcon-1.0")
local function rejects(description, fn, ...)
    local ok, failure = pcall(fn, ...)
    assert(not ok and tostring(failure):find(description, 1, true), tostring(failure))
end
local function signal(frame, event, ...)
    frame:GetScript(event)(frame, ...)
end

local stubName = "Forever fixture library"
assert(LibStub:GetLibrary(stubName, true) == nil)
rejects("Cannot find a library instance", LibStub.GetLibrary, LibStub, stubName)
rejects("string expected", LibStub.NewLibrary, LibStub, 19, 1)
rejects("Minor version must", LibStub.NewLibrary, LibStub, stubName, "unversioned")
local registered, old = LibStub:NewLibrary(stubName, "revision 2")
assert(type(registered) == "table" and old == nil)
assert(LibStub:NewLibrary(stubName, 1) == nil and LibStub:NewLibrary(stubName, 2) == nil)
local upgraded, minor = LibStub:NewLibrary(stubName, 3)
assert(upgraded == registered and minor == 2 and select(2, LibStub(stubName)) == 3)
local listed = {}
for name, library in LibStub:IterateLibraries() do listed[name] = library end
assert(listed[stubName] == registered and listed["LibDBIcon-1.0"] == icons)
assert(loadfile(root .. "/lib/LibStub/LibStub.lua"))()
assert(loadfile(root .. "/lib/LibDataBroker-1.1/LibDataBroker-1.1.lua"))()
assert(loadfile(root .. "/lib/LibDBIcon-1.0/LibDBIcon-1.0.lua"))()
assert(LibStub(stubName) == registered and LibStub("LibDBIcon-1.0") == icons)

local primary, hidden, direct = "Forever replay primary", "Forever replay hidden", "Forever replay direct"
local clicks, leaves, entries = 0, 0, 0
local object = assert(broker:NewDataObject(primary, {icon = 134400, text = "First", [1] = "one", [2] = "two"}))
object.OnTooltipShow = function(tip) tip:AddLine("Broker tooltip") end
object.OnClick = function(_, button) assert(button == "LeftButton"); clicks = clicks + 1 end
object.OnLeave = function() leaves = leaves + 1 end
local other = assert(broker:NewDataObject(hidden))
assert(other.icon == nil and broker:NewDataObject(primary) == nil)
other.icon = 134401
local unconfigured = assert(broker:NewDataObject(direct, {icon = 134402, OnEnter = function() entries = entries + 1 end}))
rejects("Invalid dataobj", broker.NewDataObject, broker, "Invalid object", 9)
assert(broker:GetDataObjectByName(primary) == object and broker:GetNameByDataObject(other) == hidden)
local values = {}
for key, value in broker:pairs(primary) do values[key] = value end
assert(values.icon == 134400 and values.text == "First" and values[2] == "two")
values = {}
for index, value in broker:ipairs(object) do values[index] = value end
assert(#values == 2 and values[1] == "one" and values[2] == "two")
for _, iterate in ipairs({broker.pairs, broker.ipairs}) do
    rejects("Usage:", iterate, broker, false)
    rejects("Data object not found", iterate, broker, "Unknown object")
end
local proxies = {}
for name, proxy in broker:DataObjectIterator() do proxies[name] = proxy end
assert(proxies[primary] == object and proxies[hidden] == other and proxies[direct] == unconfigured)

rejects("without icons set", icons.Register, icons, "Invalid icon", {})
local saved, parked = {minimapPos = 0}, {hide = true, minimapPos = 90}
icons:Register(primary, object, saved)
icons:Register(hidden, other, parked)
rejects("already registered", icons.Register, icons, primary, object)
rejects("already registered", icons.Register, icons, hidden, other)
assert(icons:IsRegistered(hidden) and icons:GetMinimapButton(hidden) == nil)
assert(not icons:IsRegistered("absent"))
icons:Lock("absent")
icons:Unlock("absent")
icons:Hide("absent")
icons:Show("absent")
icons:ShowOnEnter("absent", true)
icons:Lock(hidden)
assert(parked.lock and not icons:GetMinimapButton(hidden))
icons:Unlock(hidden)
assert(not parked.lock and not icons:GetMinimapButton(hidden))

local button = icons:GetMinimapButton(primary)
-- A settings change before login must affect the already constructed button.
saved.hide = true
H.fireEvent("ADDON_LOADED", "BigBiSList")
H.fireEvent("PLAYER_LOGIN")
assert(not button:IsShown())
icons:Register(direct, unconfigured)
local noDB = assert(icons:GetMinimapButton(direct))
assert(noDB:IsShown())
local function near(value, expected)
    assert(math.abs(value - expected) < 0.00001, tostring(value) .. " differs from " .. tostring(expected))
end
icons:Show(primary)
assert(button:IsShown())
near(select(4, button:GetPoint()), 75)
near(select(5, button:GetPoint()), 0)
icons:Show(hidden)
local late = assert(icons:GetMinimapButton(hidden))
assert(late:IsShown())
icons:Refresh(hidden)
assert(not late:IsShown())
local replacement = {minimapPos = 90, lock = true}
icons:Refresh(primary, replacement)
assert(button:IsShown() and not button:GetScript("OnDragStart") and button.db == replacement)
near(select(4, button:GetPoint()), 0)
near(select(5, button:GetPoint()), 75)
icons:Unlock(primary)
assert(not replacement.lock and button:GetScript("OnDragStart"))
icons:Lock(direct)
assert(not noDB:GetScript("OnDragStart"))
icons:Unlock(direct)
assert(noDB:GetScript("OnDragStart"))
icons:Hide(direct)
assert(not noDB:IsShown())
icons:Refresh(direct)
assert(noDB:IsShown())

function button.icon:GetVertexColor() return unpack(self.vertexColor or {1, 1, 1}) end
function button.icon:SetTexCoord(...) self.coordinates = {...} end
object.icon = 134403
assert(button.icon:GetTexture() == 134403)
object.iconR, object.iconG, object.iconB = .2, .4, .6
local r, g, b = button.icon:GetVertexColor()
assert(r == .2 and g == .4 and b == .6)
object.iconCoords = {.1, .9, .2, .8}
near(button.icon.coordinates[1], .14)
signal(button, "OnMouseDown")
near(button.icon.coordinates[1], .1)
signal(button, "OnMouseUp")
near(button.icon.coordinates[1], .14)
button:Click("LeftButton")
noDB:Click("LeftButton")
assert(clicks == 1)

local iconTip = LibDBIconTooltip
local lastAnchor, lastTarget, lastSide
local setPoint = iconTip.SetPoint
function iconTip:SetPoint(anchor, target, side, ...)
    lastAnchor, lastTarget, lastSide = anchor, target, side
    return setPoint(self, anchor, target, side, ...)
end
signal(button, "OnEnter")
assert(iconTip:IsVisible() and iconTip:GetOwner() == button and H.tooltipText(iconTip) == "Broker tooltip")
signal(button, "OnLeave")
assert(not iconTip:IsVisible() and leaves == 1)
local center = button.GetCenter
button.GetCenter = function() return nil end
signal(button, "OnEnter")
assert(lastAnchor == "CENTER" and lastTarget == nil and lastSide == nil)
signal(button, "OnLeave")
button.GetCenter = center
Minimap:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -40, -40)
signal(button, "OnEnter")
assert(lastAnchor == "TOPRIGHT" and lastTarget == button and lastSide == "BOTTOMRIGHT")
signal(button, "OnLeave")
assert(leaves == 3)
signal(noDB, "OnEnter")
signal(noDB, "OnLeave")
assert(entries == 1)
icons:ShowOnEnter(primary, true)
assert(button:GetAlpha() == 0)
signal(Minimap, "OnEnter")
assert(button:GetAlpha() == 1)
signal(Minimap, "OnLeave")
icons:ShowOnEnter(primary, false)
assert(button:GetAlpha() == 1)

local function drag(frame)
    function frame:LockHighlight() self.highlighted = true end
    function frame:UnlockHighlight() self.highlighted = false end
    signal(frame, "OnDragStart")
    assert(frame.highlighted and frame:GetScript("OnUpdate"))
    signal(Minimap, "OnEnter")
    signal(Minimap, "OnLeave")
    signal(frame, "OnEnter")
    signal(frame, "OnLeave")
    local x, y = Minimap:GetCenter()
    GetCursorPosition = function() return x - 20, y end
    signal(frame, "OnUpdate")
    signal(frame, "OnDragStop")
    assert(not frame.highlighted and not frame:GetScript("OnUpdate"))
end
icons:ShowOnEnter(primary, true)
drag(button)
drag(noDB)
near(replacement.minimapPos, 180)
near(noDB.minimapPos, 180)
GetMinimapShape = function() return "SQUARE" end
icons:SetButtonRadius(10)
icons:SetButtonRadius("retain radius")
icons:SetButtonToPosition(primary, 45)
near(select(4, button:GetPoint()), 80 - math.sqrt(50))
near(select(5, button:GetPoint()), 80 - math.sqrt(50))
icons:SetButtonToPosition(late, 225)
near(select(4, late:GetPoint()), -80 + math.sqrt(50))
near(select(5, late:GetPoint()), -80 + math.sqrt(50))
for _, name in ipairs(icons:GetButtonList()) do proxies[name] = true end
assert(proxies[primary] == true and proxies[hidden] == true and proxies[direct] == true)
assert(#H.errors == 0, table.concat(H.errors, "\n"))
print("Bundled LibStub, broker, and minimap contracts passed")
