-- The pinned client opens its BankFrame while the addon listens to the same event.
local root, pin, start = assert(arg[1]), assert(arg[2]), assert(arg[3])
local H = dofile("tests/lua_ui_harness.lua")
local build = arg[4] or "71309"
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
local client = pin .. "/Interface/AddOns/Blizzard_UIPanels_Game/"
assert(assert(io.open(pin .. "/version.txt")):read("*line") == "1.60.1." .. build,
    "The native bank sources belong to a different client build")
Enum = {}
local clientEvents = {}
local declarations = pin .. "/Interface/AddOns/Blizzard_APIDocumentationGenerated/"
APIDocumentation = {AddDocumentationTable = function(_, document)
    for _, event in ipairs(document.Events or {}) do
        if event.LiteralName then clientEvents[event.LiteralName] = event end
    end
    for _, specification in ipairs(document.Tables or {}) do
        if specification.Type == "Enumeration" then
            local values = {}
            for _, value in ipairs(specification.Fields) do values[value.Name] = value.EnumValue end
            Enum[specification.Name] = values
        end
    end
end}
for _, name in ipairs({"PlayerInteractionManagerConstants", "PlayerInteractionManager", "ItemConstants", "BagConstants",
    "BagIndexConstants", "Bank", "Container"}) do
    dofile(declarations .. name .. "Documentation.lua")
end
for _, event in ipairs({"BANKFRAME_OPENED", "BANKFRAME_CLOSED", "BAG_CONTAINER_UPDATE"}) do
    local declaration = assert(clientEvents[event])
    assert(declaration.SynchronousEvent and not declaration.Payload, event .. " changed its declared arguments")
end
local slotPayload = assert(clientEvents.PLAYERBANKSLOTS_CHANGED.Payload)
assert(#slotPayload == 1 and slotPayload[1].Type == "number" and not slotPayload[1].Nilable)
StaticPopupDialogs = {}
function Mixin(target, ...)
    for index = 1, select("#", ...) do
        local mixin = select(index, ...)
        for name, method in pairs(mixin) do target[name] = method end
    end
    return target
end
function CreateFromMixins(...) return Mixin({}, ...) end
CallbackRegistryMixin = {GenerateCallbackEvents = function() end}
ShowUIPanel = function(panel) panel:Show() end
HideUIPanel = function(panel) panel:Hide() end
IsModifiedClick = function() return false end
GameTooltip_Hide = function() GameTooltip:Hide() end
ResetCursor = function() end

local primary, alternate = 22334, 18718
local contents, available = primary, true
local tabId, selection = 20, Enum.BankType.Character
local scans, nativeSlots, nativeRefreshes = 0, 0, 0
C_Bank = {
    AreAnyBankTypesViewable = function() return true end,
    FetchPurchasedBankTabIDs = function(bankType)
        assert(bankType == selection, "The addon tried to copy the account bank")
        scans = scans + 1
        return {tabId}
    end,
    ShouldUsePlayerBagsInBank = function() return false end,
}
C_Container = {
    GetContainerNumSlots = function(bag) return bag == tabId and 1 or 0 end,
    GetContainerItemID = function(bag, slot) return bag == tabId and slot == 1 and contents or nil end,
    GetContainerItemLink = function(bag, slot)
        if bag ~= tabId or slot ~= 1 then return nil end
        if not available then error("Fixture bank link is temporarily unreadable") end
        return "item:" .. contents
    end,
}
local replayMode = arg[6]
local stationary = replayMode == "stationary-hover"
local native
if stationary then
    C_Item = {GetItemInfo = GetItemInfo}
    native = dofile("tests/forever_native_tooltip.lua")(H, pin)
    local names = {[22334] = "Band of Mending", [18718] = "Grand Crusader's Helm"}
    local data = {}
    for id, name in pairs(names) do
        H.itemNames[id] = name
        data[id] = {itemID = id, itemLink = "item:" .. id}
    end
    native:Configure(function(bag, slot)
        if bag == tabId and slot == 1 and available then return data[contents] end
    end, function(link)
        return assert(names[tonumber(link:match("item:(%d+)"))])
    end)
    dofile("tests/forever_pinned_tooltip_refresh.lua")(pin, arg[7])
    GameTooltip:Hide()
else
    function GameTooltip:SetBagItem(bag, slot)
        local ok, link = pcall(C_Container.GetContainerItemLink, bag, slot)
        if ok and link then self:SetHyperlink(link); self:Show(); return true end
        self.hyperlink = nil
        self:Hide()
        return false
    end
end
BankFrame = CreateFrame("Frame", "BankFrame", UIParent)
BankFrame.SetPortraitToUnit = function() end
BankFrame:Hide()
dofile(client .. "Shared/PlayerInteractionFrameManager.lua")
dofile(client .. "Mainline/BankFrameTemplates.lua")
SidePanelTabButtonMixin = {}
dofile(client .. "Camelot/BankFrame.lua")
dofile(pin .. "/Interface/AddOns/Blizzard_ObjectAPI/Mainline/ItemLocation.lua")

-- The interaction opens the inherited panel, and Camelot bag selectors
-- receive separate engine notifications for slot identity and layout.
BankFrame.RefreshAll = BankFrameMixin.RefreshAll
BankFrame.RefreshBagButtons = function() nativeRefreshes = nativeRefreshes + 1 end
BankFrame.RefreshBankTabHighlights = function() end
local panel = CreateFrame("Frame", nil, BankFrame)
BankFrame.BankPanel = panel
Mixin(panel, BankPanelMixin)
panel.bankType = selection
panel.MoneyDisplay = {Refresh = function() end}
panel.Reset = function(self) self:RefreshAllItemsForSelectedTab() end
panel.MarkDirty = function(self) self:RefreshAllItemsForSelectedTab() end
panel.selectedTabID = tabId
panel:RegisterEvent("BANK_TABS_CHANGED")
panel:RegisterEvent("BAG_UPDATE")
panel:SetScript("OnEvent", BankPanelMixin.OnEvent)
local row = Mixin(CreateFrame("ItemButton", nil, panel), BankPanelItemButtonMixin, CamelotBankPanelItemButtonMixin)
row:SetBankTabID(tabId)
row:SetContainerSlotID(1)
row.Refresh = function() end
row:SetScript("OnEnter", BankPanelItemButtonMixin.OnEnter)
row:SetScript("OnLeave", BankPanelItemButtonMixin.OnLeave)
panel.itemButtonPool = {EnumerateActive = function() return next, {[row] = true} end}
local bankBag = Mixin(CreateFrame("ItemButton", nil, BankFrame), BankItemButtonBagMixin)
bankBag.bankType, bankBag.bagSlotID = selection, 1
bankBag.SetItemLocation = function(_, location)
    local bag, slot = location:GetBagAndSlot()
    assert(bag == Enum.BagIndex.Characterbanktab and slot == 1, "The native selector refreshed the wrong bank bag")
    nativeSlots = nativeSlots + 1
end
FrameUtil = {
    RegisterFrameForEvents = function(frame, events) for _, event in ipairs(events) do frame:RegisterEvent(event) end end,
    UnregisterFrameForEvents = function(frame, events) for _, event in ipairs(events) do frame:UnregisterEvent(event) end end,
}
bankBag:SetScript("OnEvent", BankItemButtonBagMixin.OnEvent)
BankFrame:HookScript("OnShow", function() bankBag:OnShow() end)
BankFrame:HookScript("OnHide", function() bankBag:OnHide() end)

-- The native equipment manager consumes the two no-argument bank notices.
KEYRING_CONTAINER, NUM_TOTAL_EQUIPPED_BAG_SLOTS = -2, 4
dofile(pin .. "/Interface/AddOns/Blizzard_FrameXML/Mainline/EquipmentManager.lua")
assert(EquipmentManager.events.BANKFRAME_OPENED and EquipmentManager.events.BANKFRAME_CLOSED)

local ui = H.loadForeverPackage(root)
local addon = BigBiSList
H.usePaladinReferenceTalents(stationary and "Protection" or "Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
local interaction = "PLAYER_INTERACTION_MANAGER_FRAME_"
for _, suffix in ipairs({"SHOW", "HIDE"}) do
    local payload = assert(clientEvents[interaction .. suffix].Payload)
    assert(#payload == 1 and payload[1].Type == "PlayerInteractionType" and payload[1].Nilable == false)
end
local banker = Enum.PlayerInteractionType.Banker
local characterBanker = assert(Enum.PlayerInteractionType.CharacterBanker)
local function open() H.fireEvent(interaction .. "SHOW", banker) end
local function close() H.fireEvent(interaction .. "HIDE", banker) end
local function openCharacter() H.fireEvent(interaction .. "SHOW", characterBanker) end
local function closeCharacter() H.fireEvent(interaction .. "HIDE", characterBanker) end
open()
H.settle()
assert(addon:GetCharacterDB().bankCache.links[1] == "item:" .. primary, "The first native bank scan did not commit")
close()
H.settle()

local workspaceModel = arg[5]
if workspaceModel then
    local function notify() H.fireEvent("PLAYERBANKSLOTS_CHANGED", 1) end
    local function changeSlot()
        contents = contents == primary and alternate or primary
        if stationary then H.fireEvent("BAG_UPDATE", tabId) end
        notify()
    end
    local function setReadable(value)
        available = value
        notify()
    end
    return dofile(workspaceModel)({
        harness = H, ui = ui, addon = addon, bank = BankFrame, row = row, native = native,
        primary = primary, alternate = alternate,
        open = open, close = close, changeSlot = changeSlot, readable = setReadable, notify = notify,
    }, start, replayMode)
end

if start == "account" then
    panel.bankType = assert(Enum.BankType.Account)
    local before = scans
    local accountBanker = assert(Enum.PlayerInteractionType.AccountBanker)
    H.fireEvent(interaction .. "SHOW", accountBanker)
    H.settle()
    assert(BankFrame:IsVisible() and not ui.personalBankOpen and scans == before,
        "An account banker replaced the last verified personal bank")
    H.fireEvent(interaction .. "HIDE", accountBanker)
    H.settle()
    assert(not BankFrame:IsVisible() and not ui.personalBankOpen and scans == before and #H.errors == 0)
    print("The pinned account banker did not open a personal storage scope")
    return
elseif start == "character-only" then
    contents = alternate
    openCharacter()
    H.settle()
    assert(BankFrame:IsVisible() and ui.personalBankOpen, "The CharacterBanker panel opened without a personal storage scope")
    assert(addon:GetCharacterDB().bankCache.links[1] == "item:" .. alternate)
    closeCharacter()
    H.settle()
    assert(not BankFrame:IsVisible() and not ui.personalBankOpen and #H.errors == 0)
    print("The pinned character banker refreshed and closed the personal storage scope")
    return
end

local states = {}
local actions = {"open", "close", "openCharacter", "closeCharacter", "alternate", "primary", "fail", "recover",
    "tabs", "merchant", "hover", "openNotice", "closeNotice", "bankSlot", "containerNotice"}
for _, page in ipairs({"O", "C"}) do
    for _, readable in ipairs({"R", "F"}) do
        for _, physical in ipairs({"A", "B"}) do
            for _, saved in ipairs({"A", "B"}) do
                if page ~= "O" or readable ~= "R" or physical == saved then
                    states[#states + 1] = page .. readable .. physical .. saved
                end
            end
        end
    end
end
local function expected(source, action)
    local page, readable, physical, saved = source:match("(.)(.)(.)(.)")
    if action == "open" or action == "openCharacter" or action == "openNotice" then page = "O"
    elseif action == "close" or action == "closeCharacter" or action == "closeNotice" then page = "C"
    elseif action == "alternate" then physical = "B"
    elseif action == "primary" then physical = "A"
    elseif action == "fail" then readable = "F"
    elseif action == "recover" then readable = "R"
    elseif action == "bankSlot" then
        if page ~= "O" then return end
        physical = physical == "A" and "B" or "A"
    elseif action == "hover" and page ~= "O" then return end
    if page == "O" and readable == "R" then saved = physical end
    return page .. readable .. physical .. saved
end
local function snapshot()
    local cache = addon:GetCharacterDB().bankCache
    assert(cache.scanned and #cache.links == 1 and cache.locations[1] == ("20:1"))
    assert(cache.links[1] == "item:" .. primary or cache.links[1] == "item:" .. alternate)
    assert(cache.items[tostring(cache.links[1]:match("item:(%d+)"))])
    assert(BankFrame:IsShown() == ui.personalBankOpen, "Native bank visibility and the addon bank scope disagree")
    return (BankFrame:IsShown() and "O" or "C") .. (available and "R" or "F")
        .. (contents == primary and "A" or "B") .. (cache.links[1] == "item:" .. primary and "A" or "B")
end

local function observe()
    assert(not ui.pendingPersonalBankScan and not ui.ownershipError and #H.errors == 0, table.concat(H.errors, "\n"))
    return snapshot()
end

local from, control, token, reporting
local function publish(from, control, stage, wanted, seen)
    if not reporting then return end
    local fields = {"publication", from, control, stage, wanted, seen}
    if token then fields[#fields + 1] = token end
    print(table.concat(fields, "\t"))
end

local function redraw()
    if BankFrame:IsVisible() then
        H.fireEvent("BAG_UPDATE", tabId)
        H.fireEvent("BAG_UPDATE_DELAYED")
    end
end
local function observeNotice(frameWasOpen, bankWasOpen, prior)
    local expected = (frameWasOpen and "open" or "closed") .. (bankWasOpen and "/personal" or "/inactive") .. "/retained"
    local seen = (BankFrame:IsShown() and "open" or "closed") .. (ui.personalBankOpen and "/personal" or "/inactive")
        .. (prior == addon:GetCharacterDB().bankCache and "/retained" or "/replaced")
    assert(seen == expected, "A synchronous bank notice published a different scope or saved bank")
    publish(from, control, "immediate", expected, seen)
end

local controls = {
    open = open, close = close, openCharacter = openCharacter, closeCharacter = closeCharacter,
    openNotice = function()
        local prior = addon:GetCharacterDB().bankCache
        open()
        observeNotice(true, true, prior)
        H.fireEvent("BANKFRAME_OPENED")
        observeNotice(true, true, prior)
    end,
    closeNotice = function()
        local frameWasOpen, prior = BankFrame:IsShown(), addon:GetCharacterDB().bankCache
        H.fireEvent("BANKFRAME_CLOSED")
        observeNotice(frameWasOpen, false, prior)
        close()
    end,
    bankSlot = function()
        local before = nativeSlots
        contents = contents == primary and alternate or primary
        H.fireEvent("PLAYERBANKSLOTS_CHANGED", 1)
        assert(nativeSlots == before + 1, "The native Camelot bank selector missed the slot event")
    end,
    containerNotice = function()
        local before = nativeRefreshes
        local openBank = BankFrame:IsVisible()
        H.fireEvent("BAG_CONTAINER_UPDATE")
        assert(nativeRefreshes == before + (openBank and 1 or 0), "The native bank refreshed the wrong layout lifetime")
    end,
    alternate = function() contents = alternate; redraw() end,
    primary = function() contents = primary; redraw() end,
    fail = function() available = false; redraw() end,
    recover = function() available = true; redraw() end,
    tabs = function() H.fireEvent("BANK_TABS_CHANGED", selection) end,
    merchant = function() H.fireEvent(interaction .. "SHOW", Enum.PlayerInteractionType.Merchant) end,
    hover = function()
        row:GetScript("OnEnter")(row)
        assert(GameTooltip:IsOwned(row))
        if available then
            assert(GameTooltip:IsVisible() and GameTooltip.hyperlink == "item:" .. contents,
                "The pinned bank-row hover lost the physical item")
        else
            assert(not GameTooltip:IsVisible() and not GameTooltip.hyperlink,
                "An unreadable bank slot reused the last hovered item")
        end
        row:GetScript("OnLeave")(row)
        assert(not GameTooltip:IsVisible(), "Bank-row OnLeave kept the native tooltip visible")
    end,
}
local function perform(source, action, step, record)
    assert(observe() == source)
    local goal, before = expected(source, action), scans
    if action == "hover" then assert(row:IsVisible() == (goal ~= nil)) end
    if action == "bankSlot" then assert(bankBag:IsVisible() == (goal ~= nil)) end
    from, control, token, reporting = source, action, step, record
    local wanted = goal or source
    local priorSave = wanted:sub(1, 3) .. source:sub(4)
    if goal then
        controls[action]()
        local seen = snapshot()
        assert(seen == priorSave, "The bank changed its saved copy during a synchronous event")
        publish(source, action, "immediate", priorSave, seen)
    end
    local tick, frames, currentPublished = H.tick, 0, false
    H.tick = function(...)
        local work = tick(...)
        frames = frames + 1
        local seen = snapshot()
        local allowed = (currentPublished or priorSave == wanted) and wanted or "one of " .. priorSave .. "|" .. wanted
        assert(seen == wanted or (not currentPublished and seen == priorSave),
            "A bank frame published the wrong scope or regressed its saved copy")
        publish(source, action, frames == 1 and "first" or "intervening", allowed, seen)
        currentPublished = currentPublished or seen == wanted
        return work
    end
    H.now = H.now + 1 / 60
    H.settle()
    H.tick = tick
    assert(frames > 0, "The bank action had no player-visible frame")
    if source:sub(1, 1) == "C" and (not goal or goal:sub(1, 1) == "C") then
        assert(scans == before, "A closed bank accepted a scan")
    end
    local seen = observe()
    assert(seen == wanted, ("%s/%s reached %s instead of %s"):format(source, action, seen, wanted))
    publish(source, action, "settled", wanted, seen)
    from, control, token, reporting = nil, nil, nil, nil
    return seen, goal
end
local function routes(source)
    local queue, paths, index = {source}, {[source] = {}}, 1
    while queue[index] do
        local state = queue[index]
        index = index + 1
        for _, action in ipairs(actions) do
            local to = expected(state, action)
            if to and not paths[to] then
                local path = {unpack(paths[state])}
                path[#path + 1] = action
                paths[to], queue[#queue + 1] = path, to
            end
        end
    end
    return paths
end
local current = observe()
local function follow(destination)
    local sequence = assert(routes(current)[destination])
    for _, action in ipairs(sequence) do current = perform(current, action) end
    assert(current == destination)
    return table.concat(sequence, ",")
end
for execution, action in ipairs(actions) do
    follow(start)
    print(table.concat({"direct-start", start, action, execution}, "\t"))
    local goal
    current, goal = perform(start, action, nil, true)
    print(table.concat({"model", "direct", start, action, goal or "unavailable", current}, "\t"))
end
follow(start)
dofile("tests/forever_transition_walk.lua")(start, states, routes, function(source, action, step)
    return perform(source, action, step, true)
end)
print("Native bank scans", start, scans)
