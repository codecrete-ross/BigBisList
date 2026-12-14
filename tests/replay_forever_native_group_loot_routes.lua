-- Native keyboard and mouse group loot uses the Mainline family in Camelot.
local root, start, build, panelSource, xmlSource, eventSource, routingSource, camelotRouting = unpack(arg)
local mode = arg[9]
local H = dofile("tests/lua_ui_harness.lua")
local function noop() end
local function no() return false end
local function zero() return 0 end
local function read(path)
    local file = assert(io.open(path))
    local result = file:read("*a")
    file:close()
    return result
end
local function hooked(args, count, hook, ...)
    hook(unpack(args, 1, count))
    return ...
end
function hooksecurefunc(object, method, hook)
    if type(object) == "string" then object, method, hook = _G, object, method end
    local original = assert(object[method], method)
    object[method] = function(...) return hooked({...}, select("#", ...), hook, original(...)) end
end
local function eventFrame(event, callback)
    local frame = CreateFrame("Frame")
    frame:SetScript("OnEvent", callback)
    frame:RegisterEvent(event)
end

UnitClass = function() return "Paladin", "PALADIN", 2 end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
C_Container = {GetContainerNumSlots = zero, GetContainerItemID = noop, GetContainerItemLink = noop}
local native = dofile("tests/forever_native_tooltip.lua")(H)
GameTooltip:Hide()
FrameUtil = {
    RegisterFrameForEvents = function(owner, events)
        for _, event in ipairs(events) do owner:RegisterEvent(event) end
    end,
    UnregisterFrameForEvents = function(owner, events)
        for _, event in ipairs(events) do owner:UnregisterEvent(event) end
    end,
}
InputUtil = {IsGamepadUIEnabled = no, RegisterForInterfaceTransitions = noop, RegisterGamepadInit = noop, RegisterGamepadUninit = noop}
AlertFrame = {AddExternallyAnchoredSubSystem = noop, SetSubSystemAnchorPriority = noop}
EventRegistry = {RegisterFrameEventAndCallback = function(_, event, callback) eventFrame(event, callback) end}
CursorUpdate, ResetCursor, CursorOnUpdate, StaticPopup_Hide = noop, noop, noop, noop
max = math.max
GenerateClosure = function(method, receiver) return function() return method(receiver) end end
ColorManager = {GetAtlasDataForLootBorderItemQuality = function() return "loottoast-itemborder-green" end,
                GetColorDataForItemQuality = noop}
Enum.ItemQuality = {Uncommon = 2}

local function create(kind, parent)
    return CreateFrame(kind, nil, parent)
end
local function script(frame, node, event)
    local named = node:match("<" .. event .. ' function="([^"]+)"/>')
    if named then
        frame:SetScript(event, assert(_G[named], named))
    else
        local body = assert(node:match("<" .. event .. ">(.-)</" .. event .. ">"), event)
        frame:SetScript(event, assert(loadstring("return function(self, ...) " .. body .. " end"))())
    end
end
assert(loadfile(panelSource))()
local xml = read(xmlSource)
local base = assert(xml:match('<Frame name="GroupLootFrameBaseTemplate".-\n\t</Frame>'))
local icon = assert(base:match('<Button parentKey="IconFrame".-\n\t\t\t</Button>'))
local buttons = assert(xml:match('<Button name="LootRollButtonTemplate".-\n\t</Button>'))
local container = assert(xml:match('<ContainedAlertFrame name="GroupLootContainer".-\n\t</ContainedAlertFrame>'))
local ordinary = assert(xml:match('<Frame name="MKBGroupLootFrameTemplate".-\n\t</Frame>'))
GroupLootContainer = create("Frame", UIParent)
GroupLootContainer.layoutParent = {Layout = noop}
GroupLootContainer:Hide()
script(GroupLootContainer, container, "OnLoad")
GroupLootContainer:GetScript("OnLoad")(GroupLootContainer)

local cards, updates, icons = {}, {}, {}
for slot = 1, 4 do
    assert(xml:find('name="GroupLootFrame' .. slot .. '" inherits="MKBGroupLootFrameTemplate"', 1, true))
    local card = create("Frame", UIParent)
    _G["GroupLootFrame" .. slot], cards[slot] = card, card
    card:Hide()
    card.Border, card.Name = card:CreateTexture(), card:CreateFontString()
    card.Timer, card.IconFrame = create("StatusBar", card), create("Button", card)
    card.IconFrame.Icon, card.IconFrame.Border = card.IconFrame:CreateTexture(), card.IconFrame:CreateTexture()
    card.IconFrame.Border.SetAtlas = noop
    card.IconFrame.Count = card.IconFrame:CreateFontString()
    card.NeedRollAnim = create("Frame", card)
    card.NeedRollAnim.Animation = {IsPlaying = no, Stop = noop}
    local control = create("Frame", card)
    control.LootButtons = {}
    card.LootButtonContainer = control
    for _, choice in ipairs({"Need", "Greed", "Pass", "Transmog"}) do
        local key = choice .. "Button"
        local id = tonumber(assert(ordinary:match('parentKey="' .. key .. '" inherits="LootRollButtonTemplate" id="(%d+)"')))
        local button = create("Button", control)
        button:SetNormalTexture(134400)
        button:GetNormalTexture().SetDesaturated = noop
        button.GetID = function() return id end
        script(button, buttons, "OnClick")
        control.LootButtons[#control.LootButtons + 1], control[key] = button, button
    end
    for _, event in ipairs({"OnLoad", "OnShow", "OnHide", "OnEvent", "OnUpdate"}) do script(card, base, event) end
    for _, event in ipairs({"OnLoad", "OnEnter", "OnLeave", "OnUpdate"}) do script(card.IconFrame, icon, event) end
    card:GetScript("OnLoad")(card)
    card.IconFrame:GetScript("OnLoad")(card.IconFrame)
    updates[card], icons[card] = card:GetScript("OnUpdate"), card.IconFrame:GetScript("OnUpdate")
    -- Native timer and pointer callbacks are dispatched on the relevant
    -- presentation frames. They must not keep the addon settle loop alive.
    card:SetScript("OnUpdate", nil)
    card.IconFrame:SetScript("OnUpdate", nil)
end

EventUtil = {RegisterOnceFrameEventAndCallback = noop}
GameEvent = {RegisterSharedEvents = noop}
function GameEvent.RegisterInternalEvents(routes)
    if routes.START_LOOT_ROLL then eventFrame("START_LOOT_ROLL", routes.START_LOOT_ROLL) end
end
local handler = assert(read(eventSource):match("(function GameEvent.HandleStartLootRoll%b().-\nend)"))
assert(loadstring(handler, "@Pinned GameEvent.HandleStartLootRoll"))()
assert(loadfile(routingSource))()
assert(loadfile(camelotRouting))()
GameEvent.InitEvents()

local offers = {
    G = {id = 15411, name = "Mark of Fordring", quality = 3, slot = "INVTYPE_NECK", need = true, greed = true},
    F = {id = 15411, name = "Mark of Fordring", quality = 3, slot = "INVTYPE_NECK", need = true, greed = true, linkMissing = true},
    D = {id = 15411, name = "Mark of Fordring", quality = 3, slot = "INVTYPE_NECK", need = false, greed = false},
    L = {id = 2589, name = "Linen Cloth", quality = 1, slot = "", need = false, greed = true},
}
local active, sequence, clicked = {}, 100, {}
local function metadata(link)
    local id = tonumber(link) or tonumber(link:match("item:(%d+)"))
    if id == offers.G.id then return offers.G end
    if id == offers.L.id then return offers.L end
    return {id = id, name = "Item " .. id, quality = 1, slot = ""}
end
local function linkFor(id)
    local offer = active[id]
    return offer and ("item:" .. offer.id)
end
GetActiveLootRollIDs = function()
    local ids = {}
    for id in pairs(active) do ids[#ids + 1] = id end
    return ids
end
GetLootRollItemLink = function(id)
    if active[id] and not active[id].linkMissing then return linkFor(id) end
end
GetLootRollTimeLeft = function(id) return active[id] and 30000 or 0 end
GetLootRollItemInfo = function(id)
    local offer = active[id]
    if not offer then return end
    return 134400, offer.name, 1, offer.quality, true, offer.need, offer.greed, false, 1, 1, 1, 0, false
end
C_Item = {
    GetItemInfoInstant = function(link)
        local item = metadata(link)
        return item.id, "", "", item.slot, 134400, item.slot == "" and 7 or 4, 0
    end,
    GetItemInfo = function(link)
        local item = metadata(link)
        return item.name, "item:" .. item.id, item.quality, 60, 40, "", "", 1, item.slot, 134400
    end,
    IsItemDataCachedByID = function() return true end,
}
GetItemInfo, GetItemInfoInstant = C_Item.GetItemInfo, C_Item.GetItemInfoInstant
native:Configure(noop, function(link) return metadata(link).name end, noop, nil, nil, nil, linkFor)

local function arrive(page)
    sequence = sequence + 1
    active[sequence] = offers[page]
    H.fireEvent("START_LOOT_ROLL", sequence, 60000, nil)
end
local function cancel(id, all)
    if all then active = {} else active[id] = nil end
    if all then H.fireEvent("CANCEL_ALL_LOOT_ROLLS") else H.fireEvent("CANCEL_LOOT_ROLL", id) end
end
RollOnLoot = function(id, choice)
    local offer = assert(active[id], "The native roll button referenced a stale roll")
    assert(choice == 0 or choice == 1 and offer.need or choice == 2 and offer.greed)
    clicked[#clicked + 1] = {roll = id, choice = choice}
    C_Timer.After(0, function() cancel(id) end)
end

H.loadForeverPackage(root)
local addon = BigBiSList
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, false)
H.settle()

local function exercise(start, states, actions, expected, observe, check, directOnly)
    local function paths(source)
        local queue, routes, position = {source}, {[source] = {}}, 1
        while queue[position] do
            local current = queue[position]
            position = position + 1
            for _, action in ipairs(actions) do
                local target = expected(current, action)
                if target and not routes[target] then
                    local path = {unpack(routes[current])}
                    path[#path + 1] = action
                    routes[target], queue[#queue + 1] = path, target
                end
            end
        end
        return routes
    end
    local current = observe()
    local function reach(target)
        local sequence = assert(paths(current)[target], current .. " cannot reach " .. target)
        for _, action in ipairs(sequence) do current = check(current, action) end
        return table.concat(sequence, ",")
    end
    for _, action in ipairs(actions) do
        reach(start)
        local target
        current, target = check(current, action)
        print(table.concat({"model", "direct", start, action, target or "unavailable", current}, "\t"))
    end
    if not directOnly then
        for _, target in ipairs(states) do
            reach(start)
            local path = reach(target)
            print(table.concat({"model", "pair", start, path, target, current}, "\t"))
        end
    end
end

local row = cards[1]
local states, actions = {"C", "G0", "G1", "F0", "F1", "D0", "D1", "L0", "L1"},
    {"gear", "linkless", "ineligible", "cloth", "hover", "leave", "need", "greed", "pass", "cancel", "cancelAll", "unrelated"}
local arrives = {gear = "G", linkless = "F", ineligible = "D", cloth = "L"}
local controls = {need = "NeedButton", greed = "GreedButton", pass = "PassButton"}
local choiceIds = {need = 1, greed = 2, pass = 0}
local function expected(source, action)
    local page, hover = source:sub(1, 1), source:sub(2)
    local replacement = arrives[action]
    if replacement and replacement ~= page then return replacement .. (page == "C" and "0" or hover) end
    if action == "unrelated" then return source end
    if page == "C" then return end
    if action == "hover" and hover == "0" then return page .. "1" end
    if action == "leave" and hover == "1" then return page .. "0" end
    if action == "pass" or action == "cancel" or action == "cancelAll" then return "C" end
    if action == "need" and (page == "G" or page == "F") or action == "greed" and page ~= "D" then return "C" end
end
local function getState()
    if not row:IsVisible() then
        assert(not GroupLootContainer:IsVisible() and not GameTooltip:IsShown())
        return "C"
    end
    assert(GroupLootContainer:IsVisible())
    for index = 2, #cards do assert(not cards[index]:IsVisible()) end
    local offer = assert(active[row.rollID])
    local page = offer == offers.L and "L" or not row.canNeed and not row.canGreed and "D"
        or not GetLootRollItemLink(row.rollID) and "F" or "G"
    assert(row.Name:GetText() == offers[page].name)
    if GameTooltip:IsShown() then
        local info = assert(GameTooltip:GetPrimaryTooltipInfo())
        assert(GameTooltip:GetOwner() == row.IconFrame and info.getterName == "GetLootRollItem"
            and info.getterArgs[1] == row.rollID and info.tooltipData.id == offer.id,
            "The pinned native tooltip kept the previous roll")
    end
    return page .. (GameTooltip:IsShown() and "1" or "0")
end
local function mark(card)
    card = card or row
    for _, anchor in ipairs({card, card.IconFrame}) do
        for _, child in ipairs({anchor:GetChildren()}) do
            if child.corner and child.corner.symbol and child:IsVisible() then
                assert(child.corner.symbol:GetTexture() == 135873, "Group loot used the wrong badge artwork")
                return true
            end
        end
    end
    return false
end
local function advise()
    return GameTooltip:IsShown() and H.tooltipText(GameTooltip):find("Pre%-Raid upgrade") ~= nil
end
local function pointer(enter)
    local scriptName = enter and "OnEnter" or "OnLeave"
    row.IconFrame:GetScript(scriptName)(row.IconFrame)
end
if mode == "queue" then
    return dofile("tests/replay_forever_group_loot_queue.lua")({
        harness = H, cards = cards, offers = offers, active = function() return active end,
        arrive = arrive, cancel = cancel, mark = mark, advise = advise, pointer = pointer, iconUpdate = icons[row],
    }, start, exercise)
end
local function check(source, action)
    assert(getState() == source)
    local target = expected(source, action)
    local destination = target or source
    local oldRoll, oldClicks, oldDraws = row.rollID, #clicked, native:Postcalls()
    local button = controls[action] and row.LootButtonContainer[controls[action]]
    local alive = source ~= "C"
    local replacement = alive and target and arrives[action]
    local wasHovering = source:sub(2) == "1"
    local alreadyMarked = mark() and not replacement
    local alreadyAdvised = advise() and not replacement
    if button then assert((button:IsVisible() and button:IsEnabled()) == (target ~= nil), source .. "/" .. action) end
    if action == "hover" then assert((row.IconFrame:IsVisible() and not wasHovering) == (target ~= nil)) end
    if action == "leave" then assert(GameTooltip:IsShown() == (target ~= nil)) end
    local draws = 0
    if target and arrives[action] then
        if alive then cancel(oldRoll) end
        arrive(arrives[action])
        assert(row.rollID ~= oldRoll)
        assert(not mark(), "A recycled group loot card retained its old badge")
        if wasHovering then icons[row](row.IconFrame); draws = 1 end
    elseif target and (action == "cancel" or action == "cancelAll" or button) then
        if wasHovering then pointer(false) end
        if button then button:Click("LeftButton") else cancel(oldRoll, action == "cancelAll") end
    elseif target and (action == "hover" or action == "leave") then
        pointer(action == "hover")
        if action == "hover" then draws = 1 end
    elseif action == "unrelated" then
        H.fireEvent("CANCEL_LOOT_ROLL", 1)
    end
    local function sample(phase, settled)
        local state = destination
        if button and target and row:IsVisible() then state = source:sub(1, 1) .. "0" end
        assert(getState() == state, source .. "/" .. action .. " reached " .. getState() .. " instead of " .. state)
        local page, hovered = state:sub(1, 1), state:sub(2) == "1"
        local expectedTitle = hovered and offers[page].name or "-"
        local title = GameTooltip:IsShown() and H.tooltipText(GameTooltip):match("^[^\n]+") or "-"
        assert(title == expectedTitle, "The native group loot tooltip showed a different item")
        local badgeRequired = page == "G" or page == "F" or page == "D"
        local adviceRequired = hovered and page ~= "L"
        local badge, advice = mark(), advise()
        local expectedBadge = badgeRequired and (settled or alreadyMarked)
        local expectedAdvice = adviceRequired and (settled or alreadyAdvised)
        if badgeRequired and not expectedBadge or adviceRequired and not expectedAdvice then
            print(table.concat({"roll-observed", source, action, phase, title, tostring(badge), tostring(advice)}, "\t"))
        end
        if badgeRequired and not expectedBadge then
            alreadyMarked = badge
            expectedBadge, badge = "pending", "pending"
        end
        if adviceRequired and not expectedAdvice then
            alreadyAdvised = advice
            expectedAdvice, advice = "pending", "pending"
        end
        assert(badge == expectedBadge, source .. "/" .. action .. " " .. phase .. " showed the wrong roll badge")
        assert(advice == expectedAdvice, source .. "/" .. action .. " " .. phase .. " showed the wrong roll advice")
        assert(#H.errors == 0, table.concat(H.errors, "\n"))
        local function display(value, mark, advice)
            return table.concat({value, tostring(mark), tostring(advice)}, "|")
        end
        print(table.concat({"publication", source, action, phase, display(expectedTitle, expectedBadge, expectedAdvice),
                            display(title, badge, advice)}, "\t"))
    end
    if row:IsVisible() then updates[row](row, 1/60) end
    sample("first", false)
    local tick = H.tick
    H.tick = function()
        local worked = tick()
        sample("intervening", false)
        return worked
    end
    H.settle()
    H.tick = tick
    sample("settled", true)
    assert(getState() == destination)
    if button and target then
        assert(#clicked == oldClicks + 1 and clicked[#clicked].roll == oldRoll and clicked[#clicked].choice == choiceIds[action])
    else assert(#clicked == oldClicks) end
    assert(native:Postcalls() == oldDraws + draws, source .. "/" .. action .. " unexpectedly redrew native loot advice")
    return destination, target
end
exercise(start, states, actions, expected, getState, check, mode == "direct")
