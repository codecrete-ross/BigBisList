-- Follow the worn second ring through My Gear, Gear Guide, the native picker,
-- Compare and their Settings returns.
local runtime, start = assert(arg[1]), assert(arg[2])
local H = dofile("tests/lua_ui_harness.lua")
local host = dofile("tests/forever_native_escape.lua")(H, assert(os.getenv("BBL_FOREVER_UI_SOURCE")))
local worn = dofile("tests/fixtures/forever_ret59_gear.lua").equipment
local piece = assert(worn[12])
GetBuildInfo = function() return "1.60.1", host.build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 59 end
GetInventoryItemID = function(_, slot) return worn[slot] and worn[slot].id end
GetInventoryItemLink = function(_, slot) return worn[slot] and worn[slot].link end
local ui = H.loadForeverPackage(runtime)
local addon = BigBiSList
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("leveling")
addon:SetSelection("Paladin", "Retribution", "LEVELING", "Gear Guide")
addon:SetSelectedLevelingLevel(59, true)
ui:GetViewState("Gear Guide").groupBy = "slot"
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 1280, 740, false
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
SlashCmdList.BIGBISLIST("")
H.settle()

local function click(button)
    assert(button and button:IsVisible() and button:IsEnabled(), "Expected a visible, enabled control")
    button:Click()
end

click(ui.tabButtons.Equipped)
H.settle()
local gear = ui.gearFrame
click(gear.slots.Finger1)
H.settle()

local states = {"G", "R", "P", "C", "SG", "SR", "SC"}
local routes = {
    G = {find = "R", settings = "SG"},
    R = {gear = "G", picker = "P", compare = "C", settings = "SR"},
    P = {gear = "G", picker = "R", escape = "R", compare = "C", settings = "SR"},
    C = {back = "R", settings = "SC"},
    SG = {back = "G"},
    SR = {back = "R"},
    SC = {back = "C"},
}
local actions = {"find", "gear", "picker", "escape", "compare", "settings", "back"}
assert(routes[start])

local function describe(target)
    local overlay = ui.slotPickerOverlay
    local picker = not not (overlay and overlay:IsVisible())
    assert(Menu.GetManager():IsAnyMenuOpen() == picker, "The visible picker lost native menu ownership")
    assert(picker == (target == "P"), "The picker appeared on another surface")
    local settings = target:sub(1, 1) == "S"
    local compare = target == "C" or target == "SC"
    local inGear = target == "G" or target == "SG"
    assert(addon:GetSelection().tab == (inGear and "Equipped" or "Gear Guide"),
        "Navigation changed the underlying Gear Guide or My Gear tab")
    if not inGear then
        local filters = ui:GetFilters("Gear Guide")
        local reference = ui.levelingSlotReference
        assert(filters.slots.Rings and not ui:GetViewState("Gear Guide").availableNow, "Find upgrades lost the Ring filter")
        if settings or compare then
            assert(reference and reference.slotKey == "Finger1", "The return path lost the selected physical ring")
        end
    end
    if compare then
        local state = ui.slotComparison
        assert(state and state.reference.slotKey == "Finger1" and state.origin.label == "BiS List",
            ("Compare opened with %s from %s"):format(
                tostring(state and state.reference.slotKey), tostring(state and state.origin.label)))
        if state.poolJob then
            assert(not settings and #state.entries == 1 and state.entries[1].title == "Comparing gear for this slot…",
                "Pending Compare exposed rows for a different reference")
            return target .. "-pending"
        end
        assert(state.reference.item_id == piece.id and #state.entries > 0
            and ui.comparisonBackButton.label:GetText() == "Back to BiS List", "Compare lost its settled reference")
    else
        assert(not ui.slotComparison, "Compare stayed active after its return")
    end
    if settings then
        assert(ui.settingsSelection, "Settings selection was lost before it rendered")
        if not (ui.settingsPanel and ui.settingsPanel:IsVisible()) then return target .. "-pending" end
        local label = target == "SG" and "My Gear" or target == "SC" and "comparison" or "BiS List"
        assert(ui.settingsBackButton.label:GetText() == "Back to " .. label, "Settings showed the wrong return control")
        return target
    end
    assert(not ui.settingsSelection, "Settings survived after returning")
    if inGear then
        if not (gear:IsVisible() and gear.summary:IsVisible()) then return target .. "-pending" end
        assert(gear.slots.Finger1.selected and gear.summary.itemButton.itemId == piece.id
            and gear.summary.slot:GetText() == "Finger 2", "My Gear selected the other physical ring")
    elseif not compare then
        local context = ui.slotContextFrame
        if not (context and context:IsVisible()) then return target .. "-pending" end
        assert(context.label:GetText() == "Finger 2" and context.items[1].data.slotKey == "Finger1"
            and context.items[1].iconButton.itemLink == piece.link and not context.items[2]:IsShown(),
            "The Guide displayed the other equipped ring")
        if picker then
            assert(overlay.popup.slots.Finger0.selected and not overlay.popup.slots.Finger1 and not overlay.popup.allButton.selected,
                "The native picker lost the Ring filter")
        end
    end
    return target
end

local function play(source, action, execution)
    assert(describe(source) == source)
    local expected = assert(routes[source][action])
    if action == "escape" then
        host.casting = true
        local attempts = host.attempts
        host.press()
        assert(host.attempts == attempts and host.casting and ui.frame:IsVisible(), "Escape reached casting under the picker")
        host.casting = false
    else
        local button = ({find = gear.summary.findButton, gear = ui.tabButtons.Equipped, picker = ui.slotPickerButton,
            compare = ui.slotContextFrame.compareButton, settings = ui.settingsButton,
            back = source == "C" and ui.comparisonBackButton or ui.settingsBackButton})[action]
        host.mouse(action == "picker" and "opener" or "outside", ui)
        click(button)
    end
    local function publication(stage, expectedDisplay, actual)
        local fields = {"publication", source, action, stage, expectedDisplay, actual}
        fields[7] = execution
        print(table.concat(fields, "\t"))
    end
    local pending = action == "compare" and "C-pending"
    H.now = H.now + 1 / 60
    H.tick()
    local first = describe(expected)
    assert(first == expected or first == pending, "The first draw showed the wrong state")
    publication("first", pending and ("one of " .. pending .. "|" .. expected) or expected, first)
    local last = first
    local tick = H.tick
    function H.tick(...)
        local active = tick(...)
        local actual = describe(expected)
        assert(actual == expected or actual == pending and last == pending, "The view returned to a pending or stale state")
        if actual ~= last then
            publication("intervening", expected, actual)
            last = actual
        end
        return active
    end
    H.settle()
    H.tick = tick
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    local settled = describe(expected)
    assert(settled == expected)
    publication("settled", expected, settled)
    return settled, expected
end

local function paths(origin)
    local queue, known, nextIndex = {origin}, {[origin] = {}}, 1
    while queue[nextIndex] do
        local source = queue[nextIndex]
        nextIndex = nextIndex + 1
        for _, action in ipairs(actions) do
            local destination = routes[source][action]
            if destination and not known[destination] then
                local path = {unpack(known[source])}
                path[#path + 1] = action
                known[destination] = path
                queue[#queue + 1] = destination
            end
        end
    end
    return known
end

local current = "G"
local function visit(destination)
    for _, action in ipairs(assert(paths(current)[destination])) do current = play(current, action) end
    assert(current == destination)
end
for _, action in ipairs(actions) do
    if routes[start][action] then
        visit(start)
        local expected
        current, expected = play(current, action)
        print(table.concat({"model", "direct", start, action, expected, current}, "\t"))
    end
end
visit(start)
dofile("tests/forever_transition_walk.lua")(start, states, paths, play)
