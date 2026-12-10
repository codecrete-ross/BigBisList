local root, mode, build = assert(arg[1]), assert(arg[2]), assert(arg[3])
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 56 end
local ui = H.loadForeverPackage(root)
local addon = BigBiSList
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("leveling")
addon:SetSelection("Paladin", "Retribution", "LEVELING", "Gear Guide")
local account, character = addon:GetAccountDB(), addon:GetCharacterDB()
local window = account.profile.window
window.width, window.height, window.inspectorVisible = 1060, 790, false
character.viewState.gearGuide.groupBy = "activity"
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
local button = assert(addon.minimapButton, "The packaged launcher did not register")
assert(button:IsVisible() and button:GetScript("OnClick"))
local broker = LibStub("LibDataBroker-1.1")
assert(broker:GetDataObjectByName("BigBiSList") == addon.minimapDataObject)
assert(LibStub("LibDBIcon-1.0"):GetMinimapButton("BigBiSList") == button)
if mode == "warm" then
    button:Click("LeftButton")
    H.settle()
    assert(ui.tabButtons["Gear Guide"].selected and ui.renderModel.viewKey == "gearGuide")
    button:Click("LeftButton")
    assert(not ui.frame:IsVisible())
else
    assert(not ui.frame, "The cold launcher case already had a constructed window")
end

button:GetScript("OnEnter")(button)
local tip = assert(LibDBIconTooltip)
assert(tip:IsVisible() and tip:IsOwned(button))
local tips = H.tooltipText(tip)
for _, label in ipairs({"Left-click: open or close", "Right-click: settings", "Drag: move button"}) do
    assert(tips:find(label, 1, true), "The actual launcher tooltip omitted " .. label)
end
button:GetScript("OnLeave")(button)

local function sample()
    if not ui.frame or not ui.frame:IsVisible() then return "inactive" end
    if ui.settingsPanel and ui.settingsPanel:IsVisible() then
        local label = ui.settingsBackButton.label:GetText()
        assert(ui.settingsBackButton:IsVisible() and label == "Back to Activities", "Wrong launcher return: " .. tostring(label))
        assert(not ui.tabBar:IsVisible() and not ui.contentPanel:IsVisible(),
            "The launcher exposed a guide table underneath Settings")
        return "settings"
    end
    if ui.tabBar and ui.tabBar:IsVisible() and ui.contentPanel and ui.contentPanel:IsVisible()
        and ui.hasRenderedContent then return "guide" end
    return "pending"
end

button:Click("RightButton")
print("minimap-settings\tcallback\t" .. sample())
local frame, reached
local step = H.tick
function H.tick()
    local activity = step()
    frame = (frame or 0) + 1
    local observed = sample()
    print("minimap-settings\t" .. frame .. "\t" .. observed)
    assert(observed ~= "guide", "A guide table painted before Settings from the actual launcher")
    assert(frame ~= 1 or observed == "settings", "Settings missed the first eligible launcher frame")
    assert(not reached or observed == "settings", "The launcher lost the settled Settings draw")
    if observed == "settings" then reached = reached or frame end
    return activity
end
H.now = H.now + 1 / 60
H.settle()
H.tick = step
assert(reached and sample() == "settings" and #H.errors == 0, "The actual launcher did not open Settings")
ui.settingsBackButton:Click()
H.settle()
assert(ui.tabButtons["Gear Guide"].selected and ui.renderModel.viewKey == "gearGuide"
    and character.selection.tab == "Gear Guide" and #H.errors == 0)
print("Launcher Settings first visible draw passed", mode, reached)
