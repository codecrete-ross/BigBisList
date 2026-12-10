-- One saved item per relevance class. The pinned dropdown and bag caller
-- exercise their real callbacks against a fixed one-slot inventory.
local root, pin, start = assert(arg[1]), assert(arg[2]), assert(arg[3])
io.stdout:setvbuf("line")
local H = dofile("tests/lua_ui_harness.lua")
local build = assert(arg[4])
local function read(path)
    local file = assert(io.open(path, "rb"))
    local content = file:read("*a"):gsub("\r\n", "\n")
    file:close()
    return content
end
assert(read(pin .. "/version.txt"):match("^1[.]60[.]1[.]" .. build .. "%s*$"))
local client = pin .. "/Interface/AddOns/"
local declares = {}
APIDocumentation = {AddDocumentationTable = function(_, document)
    for _, event in ipairs(document.Events or {}) do declares[event.LiteralName] = event end
end}
dofile(client .. "Blizzard_APIDocumentationGenerated/ContainerDocumentation.lua")
assert(declares.BAG_UPDATE.SynchronousEvent and #declares.BAG_UPDATE.Payload == 1
    and declares.BAG_UPDATE.Payload[1].Type == "BagIndex" and declares.BAG_UPDATE.Payload[1].Nilable == false)
assert(declares.BAG_UPDATE_DELAYED.UniqueEvent and not declares.BAG_UPDATE_DELAYED.Payload)
local container = client .. "Blizzard_UIPanels_Game/Mainline/ContainerFrame"
local bagCode = read(container .. ".lua")
assert(read(container .. ".xml"):find('<OnEvent function="ContainerFrame_OnEvent"/>', 1, true))
local function section(first, last)
    local from = assert(bagCode:find(first, 1, true))
    return bagCode:sub(from, assert(bagCode:find(last, from + #first, true)) - 1)
end
local bag, updater, cleanup = CreateFrame("Frame", nil, UIParent), {}, nil
local nativeOwner, nativeUpdate
local nativeEnv = setmetatable({
    ContainerFrameMixin = {},
    CreateFrame = function(kind)
        assert(kind == "FRAME")
        return updater
    end,
    Mixin = function(target, source)
        for key, value in pairs(source) do target[key] = value end
        return target
    end,
}, {__index = _G})
function updater:SetScript(event, callback)
    assert(event == "OnUpdate" and not cleanup)
    cleanup = callback
end
local consumer = section("local BagUpdaterMixin = {}", "local function ContainerFrame_IsHeldBag")
    .. section("function ContainerFrame_OnEvent(", "function ContainerFrame_AddButtons_BagFilters(")
    .. section("function ContainerFrameMixin:GetBagID(", "function ContainerFrameMixin:CanUseForBagID(")
setfenv(assert(loadstring(consumer, "@" .. container .. ".lua")), nativeEnv)()
bag.GetID = function() return 0 end
bag.GetBagID, bag.MatchesBagID = nativeEnv.ContainerFrameMixin.GetBagID, nativeEnv.ContainerFrameMixin.MatchesBagID
function bag:Update()
    nativeUpdate = nativeUpdate + 1
    nativeOwner = C_Container.GetContainerItemID(self:GetBagID(), 1)
end
bag:RegisterEvent("BAG_UPDATE")
bag:SetScript("OnEvent", nativeEnv.ContainerFrame_OnEvent)

local menu, options, mouseInput = dofile("tests/lua_dropdown_client.lua")(
    client .. "Blizzard_SharedXML/Mainline/UIDropDownMenu.lua",
    client .. "Blizzard_Game/Mainline/EventImplementation.lua")
local band, tome, helm = 22334, 22253, 18718
H.itemNames[helm] = "Grand Crusader's Helm"
local worn = dofile("tests/fixtures/forever_ret59_gear.lua").equipment
local carried = false
nativeUpdate = 0
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
GetInventoryItemID = function(_, slot) return worn[slot] and worn[slot].id end
GetInventoryItemLink = function(_, slot) return worn[slot] and worn[slot].link end
local function itemId(bagId, slot)
    if carried and bagId == 0 and slot == 1 then return band end
end
local function itemLink(bagId, slot)
    local id = itemId(bagId, slot)
    return id and "item:" .. id
end
C_Container = {
    GetContainerNumSlots = function(bagId) return bagId == 0 and 1 or 0 end,
    GetContainerItemID = itemId,
    GetContainerItemLink = itemLink,
    GetContainerItemInfo = function(bagId, slot)
        local id = itemId(bagId, slot)
        if id then return {itemID = id, hyperlink = itemLink(bagId, slot), stackCount = 1} end
    end,
}

local ui = H.loadForeverPackage(root)
local addon = BigBiSList
H.usePaladinReferenceTalents("Protection")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Protection", "PR", "By Slot")
ui:GetFilters("By Slot").slots = { Rings = true }
local wishlist = addon:GetCharacterDB().wishlist
for _, id in ipairs({band, tome, helm}) do wishlist[tostring(id)] = true end
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 1260, 740, false
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
SlashCmdList.BIGBISLIST("")
H.settle()

local choices = {a = "all", s = "selected", c = "class"}
local titles = {a = "All saved items", s = "Selected spec", c = "Any class spec"}
local menuTitles = {a = "All saved items", s = "Selected spec", c = "Any Paladin spec"}
local tabs = {L = "By Slot", W = "Wishlist", M = "Wishlist", S = "By Slot", T = "Wishlist"}
local menuChoices = {all = "a", spec = "s", class = "c"}
local function clickable(control) return control and control:IsVisible() and control:IsEnabled() or false end
local function click(control, mouse)
    assert(clickable(control), "The choice is not visible and enabled")
    mouseInput("LeftButton", mouse == "inside")
    control:Click()
end
local function bindRows()
    local rows = {}
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        if frame:IsVisible() and ui:IsCurrentRenderFrame(frame) and frame.boundData then
            rows[#rows + 1] = {id = frame.boundData.item_id, top = -select(5, frame:GetPoint()),
                name = frame.nameText.fullText, owned = frame.cells.owned and frame.cells.owned.fullText,
                wished = frame.actionButton.selected}
        end
    end
    table.sort(rows, function(left, right)
        if left.top ~= right.top then return left.top < right.top end
        return left.id < right.id
    end)
    local text = {}
    for _, row in ipairs(rows) do text[#text + 1] = row.id .. ":" .. tostring(row.owned) end
    return table.concat(text, ","), rows
end
local function setCarried(value)
    carried = value
    local previous = nativeUpdate
    H.fireEvent("BAG_UPDATE", 0)
    assert(nativeUpdate == previous and updater.dirtyBags and updater.dirtyBags[bag], "The pinned bag event did not queue its redraw")
    C_Timer.After(0, function()
        cleanup(updater)
        assert(nativeUpdate == previous + 1 and nativeOwner == (value and band or nil), "The native bag did not redraw the exact copy")
    end)
    H.fireEvent("BAG_UPDATE_DELAYED")
end

local actions = {"list", "wishlist", "settings", "back", "menu", "dismiss", "all", "spec", "class",
    "take", "remove", "duplicate"}
local states = {}
for _, pane in ipairs({"L", "W", "M", "S", "T"}) do
    for _, relevance in ipairs({"a", "s", "c"}) do
        for _, owned in ipairs({"0", "1"}) do
            states[#states + 1] = pane .. relevance .. owned .. (pane == "T" and "0" or "")
            if pane == "T" then states[#states + 1] = pane .. relevance .. owned .. "1" end
        end
    end
end
local function route(state, action)
    local pane, relevance, owned, changed = state:match("^(%a)(%a)(%d)(%d?)$")
    local overlay = pane == "S" or pane == "T"
    local nextPane, nextRelevance, nextOwned = pane, relevance, owned
    if action == "settings" then nextPane = overlay and pane or pane == "L" and "S" or "T"
    elseif action == "back" and overlay then nextPane = pane == "S" and "L" or "W"
    elseif action == "list" and not overlay then nextPane = "L"
    elseif action == "wishlist" and not overlay then nextPane = "W"
    elseif action == "menu" and (pane == "W" or pane == "M") then nextPane = pane == "W" and "M" or "W"
    elseif action == "dismiss" and pane == "M" then nextPane = "W"
    elseif menuChoices[action] and pane == "M" then nextPane, nextRelevance = "W", menuChoices[action]
    elseif action == "take" and owned == "0" then nextOwned = "1"
    elseif action == "remove" and owned == "1" then nextOwned = "0"
    elseif action ~= "duplicate" then return nil end
    local hiddenChange = ""
    if nextPane == "T" then
        hiddenChange = (changed == "1" or owned ~= nextOwned) and "1" or "0"
    end
    return nextPane .. nextRelevance .. nextOwned .. hiddenChange
end

-- The fixture has one ranked Protection ring, one Tome ranked only for Holy
-- and one unranked Paladin helm. Missing saved items are grouped before owned
-- ones in this ordinary Wishlist order, so the ring moves to the end in two
-- modes without changing which choices match. The slot table is a fixed
-- Protection/Pre-Raid viewport independent of these Wishlist choices.
local rowsByChoice = {
    a0 = "22334:Missing,22253:Missing,18718:Missing", a1 = "22253:Missing,18718:Missing,22334:Bags",
    s0 = "22334:Missing", s1 = "22334:Bags",
    c0 = "22334:Missing,22253:Missing", c1 = "22253:Missing,22334:Bags",
}
local phaseRows = "19325:Missing,272409:Missing,10795:Missing,22339:Missing,22433:Missing,11669:Missing,17045:Missing,272408:Missing,13098:Missing"
local headers = {phase = "Item,Guide rank,Where to go,Owned", wishlist = "Item,Recommendation,Where to go,Owned"}
local function wishlistDisplay(pane, relevance, owned, rowChoice)
    return table.concat({pane, headers.wishlist, titles[relevance], rowsByChoice[rowChoice or relevance .. owned]}, "/")
end
local function expectedDisplay(state)
    local pane, relevance, owned = state:match("^(%a)(%a)(%d)")
    if pane == "S" then return "Settings/Back to BiS List" end
    if pane == "T" then return "Settings/Back to Wishlist" end
    if pane == "L" then return "L/" .. headers.phase .. "/" .. phaseRows end
    return wishlistDisplay(pane, relevance, owned)
end

local wishlistNames = {[band] = "Band of Mending", [tome] = "Tome of the Lost", [helm] = "Grand Crusader's Helm"}
local function displayed()
    assert(#H.errors == 0 and not ui.failedRefresh, table.concat(H.errors, "\n"))
    if ui.settingsPanel and ui.settingsPanel:IsVisible() then
        assert(not ui.contentPanel:IsVisible() and not ui.tabBar:IsVisible() and not menu:IsVisible(),
            "The hidden workspace drew across Settings")
        return "Settings/" .. ui.settingsBackButton.label:GetText()
    end
    if not ui.contentPanel:IsVisible() then return "pending" end
    local mode = ui.stickyHeaderMode
    local header = ui.stickyColumnHeader
    if not header:IsVisible() and not mode and ui.emptyLabel:IsVisible() and ui.emptyLabel:GetText() == "Loading" then
        return "pending"
    end
    assert(headers[mode] and header:IsVisible(), "A visible workspace lost its table or columns")
    local labels = {}
    for _, button in ipairs(header.columnButtons) do
        local label = button.label:GetText()
        if button:IsVisible() and label and label ~= "" then labels[#labels + 1] = label end
    end
    local title = table.concat(labels, ",")
    local rows, frames = bindRows()
    if mode == "phase" then
        assert(not menu:IsVisible(), "Wishlist menu stayed visible over By Slot")
        return "L/" .. title .. "/" .. rows
    end
    if rows == "" and ui.pendingNavigation then return "pending" end
    for _, row in ipairs(frames) do
        assert(wishlistNames[row.id] == row.name and row.wished, "A rendered Wishlist frame lost its name or saved star")
    end
    local dropdown = ui.wishlistRelevanceDropdown
    if menu:IsVisible() then
        assert(menu.dropdown == dropdown and menu.numButtons == 3, "The visible native menu belongs to another control")
        for relevance, value in pairs(choices) do
            local button = assert(options[value])
            assert(clickable(button) and button:GetText() == menuTitles[relevance]
                and button.check:IsShown() == (dropdown.dropdownText == titles[relevance]),
                "The visible Wishlist relevance choices lost their names or checked state")
        end
    end
    return table.concat({menu:IsVisible() and "M" or "W", title, dropdown.dropdownText, rows}, "/")
end

local function verifySelection(state)
    local pane, relevance, owned, changed = state:match("^(%a)(%a)(%d)(%d?)$")
    local selected = addon:GetSelection().tab
    assert(selected == tabs[pane] and (pane == "S" or pane == "T" or ui.tabButtons[selected].selected),
        "The selected tab disagreed with the workspace")
    assert((ui:GetViewState("Wishlist").relevance or "all") == choices[relevance]
        and ui:GetFilters("By Slot").slots.Rings, "A change erased the other workspace's saved filters")
    assert(nativeOwner == (owned == "1" and band or nil) and ui.currentOwned[band] == (owned == "1" and "bag" or nil),
        "The addon and the native bag did not settle to the same exact ownership")
    if pane == "T" then
        assert(ui.renderModel and (ui.renderModel.preparedOwned ~= ui.currentOwned) == (changed == "1"),
            "The private Settings snapshot did not match the modeled inventory history")
    end
    for id in pairs(wishlist) do assert(wishlistNames[tonumber(id)], "A filter action changed the saved collection") end
    for id in pairs(wishlistNames) do assert(wishlist[tostring(id)], "A filter action removed a saved item") end
end

local function act(action, expected)
    local choice = menuChoices[action]
    local button = ({
        list = ui.tabButtons["By Slot"], wishlist = ui.tabButtons.Wishlist, settings = ui.settingsButton,
        back = ui.settingsBackButton, menu = ui.wishlistRelevanceDropdown.clickCover,
    })[action]
    if choice then button = menu:IsVisible() and options[choices[choice]] end
    if action == "dismiss" then
        assert(menu:IsVisible() == (expected ~= nil))
        if expected then mouseInput("LeftButton") end
    elseif action == "take" or action == "remove" or action == "duplicate" then
        if expected then setCarried(expected:sub(3, 3) == "1") end
    else
        assert(clickable(button) == (expected ~= nil), "Unexpected control availability for " .. action)
        if expected then click(button, (choice or action == "menu" and menu:IsVisible()) and "inside" or nil) end
    end
end

local function play(source, action, execution)
    assert(displayed() == expectedDisplay(source), "The action began from an unexpected display")
    local expected = route(source, action)
    local target = expected or source
    local final = expectedDisplay(target)
    local stage, priorDisplay = ui.renderModelSerial, expectedDisplay(source)
    act(action, expected)
    local prior = {}
    if expected and source:sub(1, 1) ~= "T" and priorDisplay ~= final then prior[priorDisplay] = true end
    if menuChoices[action] then
        prior[wishlistDisplay("W", target:sub(2, 2), target:sub(3, 3), source:sub(2, 3))] = true
    elseif priorDisplay:sub(1, 2) == "M/" then
        prior["W/" .. priorDisplay:sub(3)] = true
    end
    local phasePrefix = "L/" .. headers.phase .. "/"
    local availableRows = {}
    for row in phaseRows:gmatch("[^,]+") do availableRows[#availableRows + 1] = row end
    if source:sub(1, 1) == "L" or target:sub(1, 1) == "L" then
        for count = 7, 8 do
            prior[phasePrefix .. table.concat(availableRows, ",", 1, count)] = "viewport"
        end
    end
    local returningWishlist = source:sub(1, 1) == "T" and action == "back"
    local changedBehindSettings = returningWishlist and source:sub(4) == "1"
    local canWait = expected and (not returningWishlist or changedBehindSettings)
    local terminal = false
    local function sample(phase)
        local display = displayed()
        local alternatives = {final}
        if phase ~= "settled" and canWait and not terminal then
            alternatives[#alternatives + 1] = "pending"
            for previous, kind in pairs(prior) do
                if kind == "viewport" or ui.renderModelSerial == stage then
                    alternatives[#alternatives + 1] = previous
                end
            end
        end
        if display ~= final and changedBehindSettings and display:sub(1, 2) == "W/" then
            error("A confirmed inventory change returned a stale Wishlist draw: " .. display, 0)
        end
        local matched = false
        for _, allowed in ipairs(alternatives) do matched = matched or allowed == display end
        assert(matched, source .. "/" .. action .. " produced a wrong " .. phase .. " display: " .. display .. " expected " .. final)
        terminal = terminal or display == final
        table.sort(alternatives)
        local oracle = #alternatives == 1 and final or "one of " .. table.concat(alternatives, "|")
        if execution then
            local fields = {"publication", source, action, phase, oracle, display}
            if execution > 0 and start ~= "storage-return" then fields[7] = execution end
            print(table.concat(fields, "\t"))
        end
    end
    H.now = H.now + 1 / 60
    H.tick()
    sample("first")
    local tick = H.tick
    function H.tick(...)
        local active = tick(...)
        sample("intervening")
        return active
    end
    H.settle()
    H.tick = tick
    sample("settled")
    verifySelection(target)
    return target, expected
end

local function paths(origin)
    local queue, known, nextIndex = {origin}, {[origin] = {}}, 1
    while queue[nextIndex] do
        local source = queue[nextIndex]
        nextIndex = nextIndex + 1
        for _, action in ipairs(actions) do
            local destination = route(source, action)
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
local current = "La0"
local function visit(destination)
    for _, action in ipairs(assert(paths(current)[destination], destination)) do current = play(current, action) end
    assert(current == destination)
end

if start == "storage-return" then
    -- Start with one carried ring and a fully settled table, then verify the
    -- removal behind Settings. Carry it again behind Settings and prove that
    -- both directions, plus the unchanged return, preserve a correct draw.
    visit("Wa1")
    current = play(current, "settings", 1)
    current = play(current, "remove", 2)
    current = play(current, "back", 3)
    current = play(current, "settings", 4)
    current = play(current, "take", 5)
    current = play(current, "back", 6)
    current = play(current, "settings", 7)
    current = play(current, "back", 8)
    assert(current == "Wa1")
    print("passed", "Wishlist Settings settled storage changes", build)
    return
end

visit(start)
for _, action in ipairs(actions) do
    local observed, expected = play(start, action, 0)
    print(table.concat({"model", "direct", start, action, expected or "unavailable", observed}, "\t"))
    current = observed
    visit(start)
end
dofile("tests/forever_transition_walk.lua")(start, states, paths, play)
print("passed", "Wishlist relevance, native inventory and Settings", build)
