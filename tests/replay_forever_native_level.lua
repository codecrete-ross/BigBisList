-- Follow the pinned two-event level change with a stationary bag tooltip.
local root, pin, build = assert(arg[1]), assert(arg[2]), assert(arg[3])
local H = dofile("tests/lua_ui_harness.lua")
local scenario = arg[4]
local itemEvents = scenario == "item-events"
local druidRelic = scenario == "druid-relic"
local levelingTooltips = scenario == "leveling-filters" or scenario == "leveling-ranges"
local persona = druidRelic and {name = "Druid", token = "DRUID", id = 11, race = "Night Elf", raceToken = "NightElf", raceId = 4,
    item = 263411, itemName = "Idol of Shifting Tides", level = 15}
    or {name = "Paladin", token = "PALADIN", id = 2, race = "Human", raceToken = "Human", raceId = 1,
    item = 280061, itemName = "Spike Crested Bracers", level = itemEvents and 60 or 59}
if scenario == "leveling-filters" then
    persona.item, persona.itemName, persona.level, persona.viewSpec = 2570, "Linen Cloak", 1, "Retribution"
elseif scenario == "leveling-ranges" then
    persona = {name = "Warrior", token = "WARRIOR", id = 1, race = "Night Elf", raceToken = "NightElf", raceId = 4,
        item = 263411, itemName = "Idol of Shifting Tides", level = 24, viewSpec = "Arms"}
end
local level = persona.level
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return persona.name, persona.token, persona.id end
UnitClassBase = function() return persona.token end
UnitRace = function() return persona.race, persona.raceToken, persona.raceId end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return level end
GetNumSpecGroups = function() return 1 end
local function read(path)
    local file = assert(io.open(path, "r"))
    local text = file:read("*a"):gsub("\r\n", "\n")
    file:close()
    return text
end
assert(read(pin .. "/version.txt"):match("^1%.60%.1%." .. build .. "\n"))
local source = pin .. "/Interface/AddOns/"
local contracts = {}
APIDocumentation = {AddDocumentationTable = function(_, document)
    for _, event in ipairs(document.Events or {}) do contracts[event.LiteralName] = event end
end}
dofile(source .. "Blizzard_APIDocumentationGenerated/UnitDocumentation.lua")
APIDocumentation = nil
local early, applied = contracts.PLAYER_LEVEL_UP, contracts.PLAYER_LEVEL_CHANGED
assert(early.SynchronousEvent and applied.SynchronousEvent and #early.Payload == 10 and #applied.Payload == 3)
assert(early.Payload[1].Name == "level")
assert(applied.Payload[1].Name == "oldLevel" and applied.Payload[2].Name == "newLevel"
    and applied.Payload[3].Name == "real" and applied.Payload[3].Type == "bool")
local menuXml = read(source .. "Blizzard_MicroMenu/Mainline/MicroMenuContainer.xml")
assert(menuXml:find('<OnLoad method="OnLoad"', 1, true) and menuXml:find('<OnEvent method="OnEvent"', 1, true))
dofile(source .. "Blizzard_MicroMenu/Shared/MicroMenuContainer.lua")
local menu = CreateFrame("Frame", nil, UIParent)
local nativeLevels = {}
UpdateMicroButtons = function() nativeLevels[#nativeLevels + 1] = UnitLevel("player") end
MicroMenuContainerMixin.OnLoad(menu)
menu:SetScript("OnEvent", MicroMenuContainerMixin.OnEvent)

local item = {itemID = persona.item, itemLink = "item:" .. persona.item}
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end,
    GetContainerItemLink = function(bag, slot) if bag == 0 and slot == 1 then return item.itemLink end end,
    GetContainerItemID = function(bag, slot) if bag == 0 and slot == 1 then return item.itemID end end,
}
C_Item = {GetItemInfo = GetItemInfo, GetItemInfoInstant = GetItemInfoInstant}
function Mixin(frame, ...)
    for index = 1, select("#", ...) do
        for key, value in pairs(select(index, ...)) do frame[key] = value end
    end
    return frame
end
function CreateFromMixins(...) return Mixin({}, ...) end
Enum = {}
local buttons = dofile("tests/forever_bag_buttons.lua")(nil, pin)
local native = dofile("tests/forever_native_tooltip.lua")(H, pin)
native:Configure(function(bag, slot) if bag == 0 and slot == 1 then return item end end,
    function() return persona.itemName end)
if levelingTooltips then H.itemNames[item.itemID] = persona.itemName end
H.loadForeverPackage(root)
local addon = BigBiSList
if not druidRelic and not levelingTooltips then H.usePaladinReferenceTalents("Retribution") end
H.fireEvent("ADDON_LOADED", "BigBiSList")
if druidRelic then
    addon:SetContentMode("leveling")
    addon:SetSelection("Druid", "Feral tank", "PR", "Gear Guide")
elseif levelingTooltips then
    addon:SetContentMode("leveling")
    addon:SetSelection(persona.name, persona.viewSpec, "PR", "Gear Guide")
    local window = addon:GetAccountDB().profile.window
    window.width, window.height = 1280, 820
end
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", true, false)
if not itemEvents then
    local original = assert(addon:GetTooltipPlayerContext())
    assert(original.level == persona.level and original.phase == "LEVELING")
end
local bag = CreateFrame("Frame", nil, UIParent)
bag.GetID = function() return 0 end
local owner = CreateFrame("ItemButton", nil, bag, buttons.native)
owner:SetID(1)
owner:Show()
if itemEvents then
    return dofile("tests/forever_native_item_events.lua")(H, pin, build, native, buttons, owner, item)
end
if druidRelic then
    return dofile("tests/forever_native_druid_relic.lua")(H, pin, native, buttons, owner, item, nativeLevels,
        function(value) level = value end)
end
if levelingTooltips then
    return dofile("tests/forever_native_leveling_tooltips.lua")(H, pin, native, buttons, owner, persona,
        scenario, nativeLevels, function(value) level = value end)
end
buttons:Enter(owner, buttons.native)
local function checkHover(expected, phase)
    local tooltip = GameTooltip
    local primary = assert(tooltip:GetPrimaryTooltipInfo())
    assert(tooltip:IsShown() and tooltip:IsOwned(owner) and primary.getterName == "GetBagItem"
        and primary.tooltipData.id == item.itemID and tooltip.lines[1] == "Spike Crested Bracers",
        "The stationary location lost the native tooltip")
    local player = assert(tooltip.__bigBisListState and tooltip.__bigBisListState.player)
    assert(player.level == expected and player.phase == phase,
        ("The standing bag tooltip compared for level %d/%s instead of %d/%s"):format(player.level, player.phase, expected, phase))
end
checkHover(59, "LEVELING")
local scorer = addon.ForeverScoring
local revision = scorer.revision
H.fireEvent("PLAYER_LEVEL_UP", 60, 34, 0, 1, 0, 2, 1, 2, 1, 0)
assert(level == 59 and #nativeLevels == 0)
local earlyRevision = scorer.revision - revision
H.now = H.now + 1/60
H.tick()
checkHover(59, "LEVELING")
print("native-level-publication", "early", level, earlyRevision)
level = 60
H.fireEvent("PLAYER_LEVEL_CHANGED", 59, 60, true)
assert(nativeLevels[1] == 60 and nativeLevels[2] == nil)
local changed = assert(addon:GetTooltipPlayerContext())
assert(changed.level == 60 and changed.phase == "PR",
    "The Forever tooltip context stayed at the pre-level-up level after Blizzard applied the change")
assert(earlyRevision == 0 and scorer.revision == revision + 1, "The two native notifications invalidated advice more than once")
for _ = 1, 10 do
    H.now = H.now + 1/60
    H.tick()
    checkHover(60, "PR")
end
print("native-level-publication", "changed", level, scorer.revision - revision)
H.fireEvent("PLAYER_LEVEL_CHANGED", 60, 56, false)
assert(nativeLevels[2] == 60 and addon:GetTooltipPlayerContext() == changed and scorer.revision == revision + 1,
    "An effective level notification invalidated unchanged actual-level advice")
checkHover(60, "PR")
H.fireEvent("PLAYER_LEVEL_CHANGED", 60, 60, true)
assert(nativeLevels[3] == 60 and addon:GetTooltipPlayerContext() == changed and scorer.revision == revision + 1,
    "An unchanged actual-level notification invalidated advice")
assert(native:Postcalls() == 1, "The replay moved the cursor or replaced the native tooltip")
assert(#H.errors == 0, table.concat(H.errors, "\n"))
print("native-level-publication", "effective-only", level, scorer.revision - revision, native:Postcalls())
