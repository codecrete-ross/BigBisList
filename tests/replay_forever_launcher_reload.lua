-- Use separate Lua processes for the client save event and first login draw.
local H = dofile("tests/lua_ui_harness.lua")
local root, mode, path, build, side, visibility = unpack(arg)
local angle = assert(({east = 0, west = 180})[side])
local hidden = visibility == "hidden"
assert(hidden or visibility == "shown")
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
if mode == "reload" then assert(loadfile(path))() end
local ui = H.loadForeverPackage(root)
H.fireEvent("ADDON_LOADED", "BigBiSList")
H.fireEvent("PLAYER_LOGIN")
local addon = BigBiSList
local launcher = assert(addon.minimapButton)
local minimap = addon:GetAccountDB().profile.minimap

local function verifyGeometry()
    local _, parent, _, x, y = launcher:GetPoint()
    assert(minimap.minimapPos == angle and parent == Minimap and math.abs(y) < .00001
        and (side == "east" and x > 0 or side == "west" and x < 0),
        "The first launcher draw lost its saved position")
end

local function openAppearance()
    SlashCmdList.BIGBISLIST("settings")
    H.settle()
    for _, row in ipairs(ui.settingsWidgetPools and ui.settingsWidgetPools.toggle or {}) do
        if row:IsVisible() and row.label:GetText() == "Show minimap button" then return row.button end
    end
    error("Appearance did not publish the minimap checkbox")
end

if mode == "seed" then
    local x, y = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    GetCursorPosition = function() return (x + (side == "east" and 20 or -20)) * scale, y * scale end
    launcher.LockHighlight, launcher.UnlockHighlight = function() end, function() end
    for _, event in ipairs({"OnDragStart", "OnUpdate", "OnDragStop"}) do
        assert(launcher:GetScript(event))(launcher)
    end
    verifyGeometry()
    if hidden then openAppearance():Click("LeftButton") end
    assert(launcher:IsVisible() ~= hidden)
    H.fireEvent("PLAYER_LOGOUT")
    local file = assert(io.open(path, "w"))
    local profile = BigBiSListDB.forever.profile
    file:write(("BigBiSListDB = {forever = {profile = {defaultsVersion = %d, minimap = {minimapPos = %d, hide = %s}}}}\n")
        :format(profile.defaultsVersion, profile.minimap.minimapPos, tostring(profile.minimap.hide == true)))
    assert(file:close())
    print(("launcher-saved\t%s\t%s"):format(side, visibility))
elseif mode == "reload" then
    assert(launcher:IsVisible() ~= hidden, "The first launcher draw lost its saved visibility")
    assert(not ui.frame or not ui.frame:IsVisible(), "Reload opened the addon window without input")
    verifyGeometry()
    if hidden then
        local checkbox = openAppearance()
        assert(not checkbox:GetChecked() and not launcher:IsVisible(), "Appearance did not retain the hidden launcher")
        checkbox:Click("LeftButton")
        assert(checkbox:GetChecked() and launcher:IsVisible(), "Appearance did not show the saved launcher")
        verifyGeometry()
    end
    assert(launcher:GetScript("OnEnter"))(launcher)
    assert(LibDBIconTooltip:IsVisible() and LibDBIconTooltip:GetOwner() == launcher
        and H.tooltipText(LibDBIconTooltip):find("Drag: move button", 1, true), "The first restored hover missed the launcher tooltip")
    assert(launcher:GetScript("OnLeave"))(launcher)
    assert(not LibDBIconTooltip:IsVisible())
    print(("launcher-restored\t%s\t%s"):format(side, visibility))
else
    error("Unknown launcher reload phase")
end
assert(#H.errors == 0, table.concat(H.errors, "\n"))
