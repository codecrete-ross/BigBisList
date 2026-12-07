local H = dofile("tests/lua_ui_harness.lua")
local native = arg[1] == "hosts" and dofile("tests/forever_native_tooltip.lua")(H)
local spec, equipped, contents = "Marksmanship", {}, {}
local level, horde = 60, false
local noMapping, unreadableLink
local function id(link) return link and tonumber(link:match("item:(%d+)")) end
local factsById = {
    [805] = {"Small Red Pouch", "INVTYPE_BAG", 1, 0, 0},
    [2662] = {"Ribbly's Quiver", "INVTYPE_BAG", 11, 2, 50},
    [12654] = {"Doomshot", "INVTYPE_AMMO", 6, 2, 54},
    [13023] = {"Eaglehorn Long Bow", "INVTYPE_RANGED", 2, 2, 54},
    [13139] = {"Guttbuster", "INVTYPE_RANGEDRIGHT", 2, 3, 40},
    [18714] = {"Ancient Sinew Wrapped Lamina", "INVTYPE_BAG", 11, 2, 60},
    [18738] = {"Carapace Spine Crossbow", "INVTYPE_RANGEDRIGHT", 2, 18, 58},
    [19319] = {"Harpy Hide Quiver", "INVTYPE_BAG", 11, 2, 55},
    [19320] = {"Gnoll Skin Bandolier", "INVTYPE_BAG", 11, 3, 55},
}
UnitLevel = function() return level end
UnitClass = function() return "Hunter", "HUNTER" end
UnitClassBase = function() return "HUNTER" end
UnitRace = function()
    if horde then return "Orc", "Orc", 2 end
    return "Night Elf", "NightElf", 4
end
UnitFactionGroup = function() return horde and "Horde" or "Alliance" end
UnitGUID = function() return "Player-1-ABC519" end
GetBuildInfo = function() return "1.60.1", arg[2] or "71139", nil, 16001 end
GetInventoryItemID = function(_, position) return id(equipped[position]) end
GetInventoryItemLink = function(_, position) if position ~= unreadableLink then return equipped[position] end end
C_Container = {
    -- The first bag uses Blizzard's paper doll lookup fallback.
    ContainerIDToInventoryID = function(bag) if not noMapping and bag ~= 1 then return bag + 19 end end,
    GetContainerNumSlots = function(bag) return bag == 0 and #contents or equipped[bag + 19] and 16 or 0 end,
    GetContainerItemID = function(bag, slot) return bag == 0 and id(contents[slot]) or nil end,
    GetContainerItemLink = function(bag, slot) return bag == 0 and contents[slot] or nil end,
    GetContainerItemInfo = function(bag, slot)
        local link = bag == 0 and contents[slot]
        if link then return {itemID = id(link), hyperlink = link, stackCount = 1} end
    end,
}
C_PaperDollInfo = {GetInventorySlotInfo = function(name)
    if not noMapping and name == "BAG0SLOT" then return 20 end
end}
local function itemInfo(link)
    return factsById[type(link) == "number" and link or id(link)]
end
C_Item = {
    IsItemDataCachedByID = function(itemId) return factsById[itemId] ~= nil end,
    GetItemInfoInstant = function(link)
        local item = itemInfo(link)
        if item then return type(link) == "number" and link or id(link), nil, nil, item[2], nil, item[3], item[4] end
    end,
    GetItemInfo = function(link)
        local item = itemInfo(link)
        if item then return item[1], link, 3, nil, item[5], nil, nil, nil, item[2] end
    end,
}

local ui = H.load("forever", true)
local addon, rating, scoring = BigBiSList, BigBiSList.ForeverGearRating, BigBiSList.ForeverScoring
addon.DetectPlayerSpec = function() return spec, {{displayName = spec}} end
addon:EnsureDatabase()
local trees, seen = {}, {}
for _, trait in pairs(BigBiSListData.character_scoring.traits) do
    if not seen[trait.tree_id] then trees[#trees + 1], seen[trait.tree_id] = trait.tree_id, true end
end
local function close(actual, expected, label)
    assert(type(actual) == "number" and math.abs(actual - expected) < .000001,
        label .. " · " .. tostring(actual) .. " expected " .. tostring(expected))
end
local function prepare(bag, weapon, other)
    equipped[20], equipped[18], equipped[21] = bag and "item:" .. bag, weapon and "item:" .. weapon, other and "item:" .. other
    H.useReferenceTalents("Hunter", spec)
    C_Traits.GetConfigInfo = function() return {treeIDs = trees} end
    scoring:Invalidate()
    ui.currentOwned = ui:BuildOwnedItems()
    local phase = level == 60 and "PR" or "LEVELING"
    local context = assert(rating:GetContext("Hunter", spec, phase, level, ui.currentOwned))
    return level == 60 and assert(rating:ForPurpose(context, "damage", true)) or context, ui.currentOwned
end
local function compare(context, item, worn)
    local candidate = assert(rating:GetTooltipItem(item, "item:" .. item))
    return assert(rating:CompareTooltipItem(context, candidate, worn, nil, false,
        {skipPlacement = true, useContextBuild = true}))
end
local function authored()
    local picks = assert(addon:GetPublishedGear("Hunter", spec, "PR")).Quiver
    for _, pick in ipairs(picks or {}) do if pick.item == 19319 then return pick end end
end

local harpy = assert(rating:GetPublishedFacts("19319"))
assert(harpy.slot == "Quiver" and harpy.level == 55)
assert(harpy.effect_rules[1].spell_id == 29414 and harpy.effect_rules[1].haste_percent == 15)
assert(not rating:IsPotentialGear(12654, "item:12654"), "projectile ammunition cannot become a quiver")
assert(not rating:IsPotentialGear(805, "item:805"), "an ordinary bag has no ranged contribution")

contents = {"item:19319", "item:12654"}
local context, owned = prepare(2662, 13023, 805)
assert(authored(), "the authored Outfit row must be preserved")
assert(owned.equippedSlots.Quiver.item_id == 2662 and owned.equippedSlots.Quiver.slotId == 20)
assert(owned[19319] == "bag" and owned[12654] == "bag")
local compared = addon:GetEquipmentComparisonContexts("Hunter", spec, "PR", owned, "Quiver")
assert(#compared == 1 and compared[1].item_id == 2662 and compared[1].inventorySlotId == 20)
local result = compare(context, 19319, true)
local weaponWeight = context.weights.ranged_dps
assert(weaponWeight > 0)
close(result.delta, 32.22 * .01 * weaponWeight, "Harpy versus Ribbly")
close(1.15 / 1.14 - 1, .0087719298245614, "relative automatic frequency")
assert(not result.conditional)
local explanation = table.concat(rating:EffectComparisonLines(result) or {}, "\n")
assert(explanation:find("Auto Shot · +15% firing frequency", 1, true), explanation)
assert(explanation:find("Auto Shot · +14% firing frequency", 1, true), explanation)
assert(compare(context, 19319, true) == result, "the same comparison must reuse its completed answer")
local held = assert(context.storageCopies["0:1"])
assert(held.state == "bag")
local best = assert(rating:GetStorageComparison(context, assert(rating:GetTooltipItem(19319, "item:19319")), "0:1"))
assert(best.status == "best_owned" and best.equipSwap and best.equipNow)
close(best.equipSwap.delta, result.delta, "held upgrade follows the same swap")
assert(rating:ReliableGain(best.equipSwap))

-- A same-size container exchange leaves contents untouched. Weapon, the
-- physical bag and our available alternatives each invalidate their scope.
ui.ownershipDirty = {bags = true}
equipped[20] = "item:18714"
assert(not ui:OwnedLocationsMatch(owned), "changing the worn bag must invalidate cached advice")
context, owned = prepare(18714, 13023, 805)
close(compare(context, 19319, true).delta, 0, "equal-speed quivers")
assert(not rating:ReliableGain(rating:GetStorageComparison(context,
    assert(rating:GetTooltipItem(19319, "item:19319")), "0:1").equipSwap))
ui.ownershipDirty = {equipment = {[18] = true}}
equipped[18] = "item:13139"
assert(not ui:OwnedLocationsMatch(owned), "weapon changes must invalidate cached advice")
context = prepare(2662, 13139, nil)
local wrong = compare(context, 19319, true)
close(wrong.delta, 0, "Harpy with a gun")
assert(wrong.conditional and wrong.effectNote:find("Bow or Crossbow", 1, true))
close(compare(context, 19320, true).delta, 26.11 * .15 * context.weights.ranged_dps, "gun-compatible pouch")
context = prepare(2662, 18738, nil)
close(compare(context, 19319, true).delta, 31.21 * .01 * context.weights.ranged_dps, "crossbow eligibility")
context = prepare(805, 13023, nil)
close(compare(context, 19319, true).delta, 32.22 * .15 * context.weights.ranged_dps, "ordinary bag lacks the bonus")
context = prepare(nil, 13023, nil)
close(compare(context, 19319, true).delta, 32.22 * .15 * context.weights.ranged_dps, "empty bag slot")
context = prepare(2662, nil, nil)
local noWeapon = compare(context, 19319, true)
close(noWeapon.delta, 0, "empty weapon slot")
assert(noWeapon.conditional)
context = prepare(2662, 13023, 18714)
close(compare(context, 19319, true).delta, 0, "two equipped quivers never stack")
local score = rating:ReferenceLoadout(context, context.equipmentFacts)
local gear = {Ranged = context.equipmentFacts.Ranged, Quiver = context.equipmentFacts.Quiver}
close(score, rating:ReferenceLoadout(context, gear), "lower aura has no additional value")
context = prepare(2662, 13023, 19320)
local both = context.equipmentFacts
close(rating:ReferenceLoadout(context, both),
    rating:ReferenceLoadout(context, {Ranged = both.Ranged, Quiver = both.Quiver}), "pouch does not stack with quiver on a bow")

unreadableLink = 20
context, owned = prepare(2662, 13023, nil)
assert(owned.rangedContainersUnavailable and compare(context, 19319, true).status == "unavailable")
unreadableLink, noMapping = nil, true
context, owned = prepare(2662, 13023, nil)
assert(owned.rangedContainersUnavailable and compare(context, 19319, true).status == "unavailable")
noMapping = nil
context, owned = prepare(2662, 13023, nil)
contents = {"item:12654"}
ui.ownershipDirty = {bags = true}
assert(not ui:OwnedLocationsMatch(owned), "removing the held quiver must invalidate the owned comparison")
context, owned = prepare(2662, 13023, nil)
assert(owned[19319] == nil and owned[12654] == "bag")

for _, tested in ipairs({"Beast mastery", "Marksmanship", "Survival"}) do
    spec = tested
    context = prepare(2662, 13023, nil)
    assert(authored(), "missing authored Hunter Outfit pick")
    close(compare(context, 19319, true).delta, 32.22 * .01 * context.weights.ranged_dps, tested)
end

spec, level, horde = "Marksmanship", 59, true
context = prepare(2662, 13023, nil)
local leveling = compare(context, 19319, true)
assert(leveling.delta and leveling.delta > 0, "the equipped bow must price the quiver while leveling")
level = 54
context = prepare(2662, 13023, nil)
assert(not rating:ReliableGain(compare(context, 19319, true)), "a level-54 character cannot equip Harpy")

level, horde = 60, false
context, owned = prepare(2662, 13023, nil)
local selection = addon:GetCharacterDB().selection
selection.class, selection.spec, selection.phase, selection.tab, selection.mode =
    "Hunter", spec, "PR", "By Slot", "endgame"
ui:GetFilters("By Slot").slots = {["Ranged/Relic"] = true}
ui:GetFilters("By Slot").search = "Harpy Hide Quiver"
ui:Open()
H.settle()
assert(#H.errors == 0, table.concat(H.errors, "\n"))
local row
for _, entry in ipairs(ui.renderModel.entries) do
    if entry.kind == "row" and entry.data.item_id == 19319 and entry.data.published_pick then row = entry.data; break end
end
assert(row and row.published_pick.id == authored().id, "BiS List lost the selected Outfit pick")
assert(ui:OpenSlotComparison(row, "phase"))
H.settle()
assert(#H.errors == 0, table.concat(H.errors, "\n"))
assert(ui.slotComparison.reference.slotKey == "Quiver", "Compare targeted the wrong equipped slot")
local choice
for _, entry in ipairs(ui.slotComparison.rows) do
    if entry.item_id == 19319 and entry.published_pick then choice = entry; break end
end
assert(choice and choice.published_pick.id == row.published_pick.id, "Compare lost the authored recommendation")
assert(choice.stat_swap and choice.stat_swap.delta > 0 and not choice.stat_swap.conditional, "Compare lost the personal verdict")
ui:CloseSlotComparison()
H.settle()
print("Forever quivers · authored Outfit · owned and worn comparisons · native bag IDs · nonstacking · cache inputs")

if native then
    local function settle()
        H.settle()
        assert(#H.errors == 0, table.concat(H.errors, "\n"))
    end
    local function checkTooltip(id, getter)
        settle()
        local state = assert(GameTooltip.__bigBisListState)
        assert(state.itemId == id and state.settled and not state.identityPending)
        assert(GameTooltip:GetPrimaryTooltipInfo().getterName == getter)
        local text = H.tooltipText(GameTooltip)
        assert(text:find("Outfit piece", 1, true), text)
        return text
    end
    local slots = {}
    local function name(link) return itemInfo(link)[1] end
    native:Configure(function(bag, slot) return slots[bag .. ":" .. slot] end, name, GetInventoryItemLink)
    H.modifiers.alt = true
    addon:RefreshTooltipPlayerContext()

    local uiSource = os.getenv("BBL_FOREVER_UI_SOURCE") or "vendor/reference/forever-ui-source"
    local source = assert(io.open(uiSource .. "/Interface/AddOns/"
        .. "Blizzard_MainMenuBarBagButtons/Shared/MainMenuBarBagButtons.lua"))
    local code = source:read("*a"):gsub("\r\n", "\n")
    source:close()
    BaseBagSlotButtonMixin = {}
    for _, method in ipairs({"OnEnterInternal", "GetBagID"}) do
        assert(loadstring(assert(code:match("(function BaseBagSlotButtonMixin:" .. method .. "%b().-\nend)\n"))))()
    end
    KeybindFrames_InQuickKeybindMode = function() return false end
    ContainerFrame_CanContainerUseFilterMenu = function() return false end
    Enum.BagIndex = {Backpack = 0}
    local nativeBag = CreateFrame("ItemButton", nil, UIParent)
    nativeBag.GetID = function() return 20 end
    nativeBag.GetBagID = BaseBagSlotButtonMixin.GetBagID
    CharacterBag0Slot = nativeBag
    prepare(19319, 13023, nil)
    BaseBagSlotButtonMixin.OnEnterInternal(nativeBag)
    checkTooltip(19319, "GetInventoryItem")
    assert(GameTooltip:GetPrimaryTooltipInfo().getterArgs[2] == 20 and nativeBag:GetBagID() == 1)
    GameTooltip:Hide()

    contents = {"item:19319", "item:12654"}
    prepare(2662, 13023, nil)
    local highlights = addon.AcquisitionHighlights
    local priorContainer = C_Container
    dofile("tests/replay_forever_category.lua")(H, highlights, ui, assert(os.getenv("BBL_HOST_ADDONS")), {
        exactButtons = true,
        before = function(scene)
            scene.panel:Hide()
            for i = #scene.cache, 1, -1 do scene.cache[i] = nil end
            for i, itemLink in ipairs(contents) do
                local entry = {key = "0:" .. i, keyLink = itemLink, bagID = 0, slotID = i,
                    itemID = id(itemLink), itemLink = itemLink, itemCount = 1, quality = 3, iconTexture = 136243}
                slots[entry.key], scene.cache[i] = entry, entry
            end
            for key, method in pairs(priorContainer) do C_Container[key] = method end
            scene.host.Utilities.LoadItemData = function(_, callback) if callback then callback() end end
        end,
        run = function(scene)
            addon:InitUIEvents()
            addon:RefreshTooltipPlayerContext()
            local parent = CreateFrame("Frame", nil, UIParent)
            parent.GetID = function() return 0 end
            local button = CreateFrame("ItemButton", nil, parent, scene.buttons.native)
            button:SetID(1)
            button:Show()
            scene.buttons:Enter(button, scene.buttons.native)
            local text = checkTooltip(19319, "GetBagItem")
            assert(text:find("+2.1 points", 1, true) and text:find("Ranged DPS", 1, true), text)
            scene.buttons:Leave()

            local function refreshBag()
                scene.registry:TriggerEvent("RefreshStateChange", {[scene.host.Constants.RefreshReason.ItemWidgets] = true})
                settle()
            end
            local function harpyButton(live)
                for _, layout in ipairs(scene.panel.activeLayouts or {}) do
                    for _, row in ipairs(layout.buttons or {}) do
                        local location = row.BGR and row.BGR.itemLocation
                        if live and location and location.bagID == 0 and location.slotIndex == 1
                            or not live and row.replayEntry and row.replayEntry.key == "0:1" then return row end
                    end
                end
            end
            local function changeWornBag(id)
                equipped[20] = "item:" .. id
                H.fireEvent("PLAYER_EQUIPMENT_CHANGED", 20)
                H.fireEvent("BAG_UPDATE_DELAYED")
                refreshBag()
                assert(ui.currentOwned.equippedSlots.Quiver.item_id == id, "bag swap retained the old owned snapshot")
            end
            for _, live in ipairs({true, false}) do
                scene.panel:Hide()
                scene.panel.isLive = live
                scene.panel:Show()
                refreshBag()
                local owner = assert(harpyButton(live), "The pinned Baganator view did not expose Harpy")
                scene.buttons:Enter(owner, live and scene.buttons.live or scene.buttons.cached)
                local text = checkTooltip(19319, live and "GetBagItem" or "GetHyperlink")
                if live then
                    assert(text:find("+2.1 points", 1, true) and text:find("Ranged DPS", 1, true), text)
                    assert(owner.cornerPlugins.big_bis_list:IsVisible(), "the live Harpy upgrade needs its badge")
                else
                    assert(not text:find("Big BiS List In bags", 1, true), text)
                    assert(not owner.cornerPlugins.big_bis_list:IsVisible(), "a cached copy received the live player's badge")
                end
                scene.buttons:Leave()
                if live then
                    changeWornBag(18714)
                    assert(not assert(harpyButton(true)).cornerPlugins.big_bis_list:IsVisible(), "equal-speed bag kept the old upgrade badge")
                    changeWornBag(2662)
                    equipped[18] = "item:13139"
                    H.fireEvent("PLAYER_EQUIPMENT_CHANGED", 18)
                    refreshBag()
                    local gunOwner = assert(harpyButton(true))
                    assert(not gunOwner.cornerPlugins.big_bis_list:IsVisible(), "a gun kept the bow quiver's upgrade badge")
                    scene.buttons:Enter(gunOwner, scene.buttons.live)
                    assert(checkTooltip(19319, "GetBagItem"):find("Outfit piece", 1, true))
                    scene.buttons:Leave()
                    equipped[18] = "item:13023"
                    H.fireEvent("PLAYER_EQUIPMENT_CHANGED", 18)
                    refreshBag()
                    assert(assert(harpyButton(true)).cornerPlugins.big_bis_list:IsVisible(), "the restored bow lost its quiver upgrade")
                end
            end
            print("Forever quivers · pinned equipped-container tooltip · native contents · Baganator live and cached")
        end,
    })
end
