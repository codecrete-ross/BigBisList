-- The same history change goes through the registered Syndicator inventory
-- handler and its queued cache scan. Baganator owns the two tab callbacks.
return function(H, host, registry, settings, root, scene, start)
    local bank, pane, own, ownData = scene.bank, scene.pane, scene.owner, scene.ownerData
    local function noop() end
    local loads, tabs = {}, 0
    registry:RegisterCallback("BagCacheUpdate", function(_, owner, changes)
        if owner == own and changes.bank[6] then loads[#loads + 1] = ownData.bankTabs[1].slots[4].itemID end
    end)
    registry:RegisterCallback("BankViewChanged", function() tabs = tabs + 1 end)
    local constants = Syndicator.Constants
    constants.AllBagIndexes, constants.AllWarbandIndexes = {}, {}
    Syndicator.API.GetContainerNumSlots = C_Container.GetContainerNumSlots
    Syndicator.Config, Syndicator.Utilities = {Options = {}, Get = noop}, {}
    local itemInfo = C_Container.GetContainerItemInfo
    C_Container.GetContainerItemInfo = function(bag, slot)
        local link = C_Container.GetContainerItemLink(bag, slot)
        if bag ~= 6 or not link then return itemInfo(bag, slot) end
        return {itemID = C_Container.GetContainerItemID(bag, slot), stackCount = 1, iconFileID = 1,
            hyperlink = link, quality = 2}
    end
    C_Item.GetItemID = function(location) return C_Container.GetContainerItemID(location.bagID, location.slotIndex) end
    C_Item.IsItemDataCachedByID = function() return true end
    ownData.bags = {}
    SYNDICATOR_DATA = {Characters = {[own] = ownData}, Warband = {{bank = {}}}}
    assert(loadfile(root .. "/Syndicator/Tracking/BagCache.lua"))("Syndicator", Syndicator)
    local tracker = Mixin(CreateFrame("Frame"), SyndicatorBagCacheMixin)
    tracker.currentCharacter, tracker.bankOpen = own, true
    tracker:SetupPending()
    tracker:RegisterEvent("BAG_UPDATE")
    tracker:SetScript("OnEvent", tracker.OnEvent)
    local function history(confirmed)
        local expected = confirmed and 901007 or 901008
        local newSlots = {unpack(ownData.bankTabs[1].slots)}
        newSlots[4] = {itemID = expected, itemLink = "item:" .. expected, itemCount = 1, iconTexture = 1, quality = 2}
        scene.setPhysical(newSlots)
        local old = #loads
        H.fireEvent("BAG_UPDATE", 6)
        assert(tracker.isUpdatePending and #loads == old, "The cache scan did not wait for the host tick")
        H.now = H.now + 1 / 60
        H.tick()
        scene.setPhysical(nil)
        assert(#loads == old + 1 and loads[#loads] == expected, "Syndicator did not publish the exact changed bank")
    end

    assert(loadfile(root .. "/Baganator/ItemViewCommon/BankView.lua"))("Baganator", host)
    local bankMixin = BaganatorItemViewCommonBankViewMixin
    bank.SetTab, bank.InitializeWarband = bankMixin.SetTab, bankMixin.InitializeWarband
    bank.SearchWidget.OnHide = noop
    host.Constants.BankTabType = {Character = 1, Warband = 2}
    host.Config.Set = function(name, value) settings[name] = value end
    host.Locales.CHARACTER, host.Locales.WARBAND = "Character", "Warband"
    Syndicator.Constants.WarbandBankActive = true
    PanelTemplates_SetTab, PanelTemplates_SetNumTabs = noop, noop
    bank.Tabs = {}
    bank.tabPool = {Acquire = function()
        local button = CreateFrame("Button", nil, bank)
        bank.Tabs[#bank.Tabs + 1] = button
        return button
    end}
    local update = bank.UpdateView
    function bank:UpdateView()
        if self.currentTab == pane then update(self) end
    end
    bank:InitializeWarband()
    local actions, states = {"character", "warband", "confirm", "withhold"}, {"C0", "C1", "W0", "W1"}
    local function expected(state, action)
        if action == "character" then return "C" .. state:sub(2) end
        if action == "warband" then return "W" .. state:sub(2) end
        return state:sub(1, 1) .. (action == "confirm" and "1" or "0")
    end
    local function observed()
        local verified = ownData.bankTabs[1].slots[4].itemID == 901007
        local character = bank.currentTab == pane
        assert(bank:IsVisible() and pane:IsVisible() == character and bank.Warband:IsVisible() ~= character)
        return (character and "C" or "W") .. (verified and "1" or "0")
    end
    local function appearance(state, settling)
        if state:sub(1, 1) == "W" then
            assert(not scene.badge(901004), "The account bank displayed the character's saved glyph")
            return "account"
        end
        if state == "C0" then
            assert(not scene.badge(901004), "Unverified bank history retained the previous glyph")
            if settling then assert(scene.outcome(901004) == "bankGroupUnconfirmed") end
            return "unverified"
        end
        if scene.badge(901004) then return "badge" end
        assert(not settling, "The verified bank copy lost its saved glyph")
        return "pending"
    end
    local function play(action)
        local from = observed()
        local want = expected(from, action)
        local ready = from == "C1" and want == "C1"
        local tab = action == "character" and 1 or action == "warband" and 2
        if tab then
            local button, old = bank.Tabs[tab], tabs
            assert(button:IsVisible() and button:IsEnabled())
            button:Click()
            assert(tabs == old + 1, "The Baganator tab did not deliver its own change event")
        else history(action == "confirm") end
        local function publication(phase)
            local actual = observed()
            assert(actual == want, from .. "/" .. action .. " reached " .. actual .. " instead of " .. want)
            local seen = appearance(actual, phase == "settled")
            local expectedArt = want:sub(1, 1) == "W" and "account" or want == "C0" and "unverified"
                or (phase == "settled" or ready or seen == "badge") and "badge" or "pending"
            assert(seen == expectedArt, "The settled bank glyph disappeared during a host publication")
            ready = ready or seen == "badge"
            print(table.concat({"publication", from, action, phase, want .. "/" .. expectedArt, actual .. "/" .. seen}, "\t"))
        end
        publication("first")
        local tick = H.tick
        function H.tick()
            local running = tick()
            publication("intervening")
            return running
        end
        H.settle()
        H.tick = tick
        publication("settled")
        return observed()
    end
    local function visit(target)
        local actionsTaken, actual = {}, observed()
        if actual:sub(1, 1) ~= target:sub(1, 1) then
            local action = target:sub(1, 1) == "C" and "character" or "warband"
            actionsTaken[#actionsTaken + 1], actual = action, play(action)
        end
        if actual:sub(2) ~= target:sub(2) then
            local action = target:sub(2) == "1" and "confirm" or "withhold"
            actionsTaken[#actionsTaken + 1], actual = action, play(action)
        end
        assert(actual == target)
        return table.concat(actionsTaken, ",")
    end
    assert(observed() == "C1" and scene.current(901004) and appearance("C1", true) == "badge")
    for _, action in ipairs(actions) do
        visit(start)
        local actual = play(action)
        print(table.concat({"model", "direct", start, action, expected(start, action), actual}, "\t"))
    end
    for _, target in ipairs(states) do
        visit(start)
        local path = visit(target)
        print(table.concat({"model", "pair", start, path, target, observed()}, "\t"))
    end
end
