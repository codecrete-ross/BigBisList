local H = dofile("tests/lua_ui_harness.lua")
local native = arg[1] == "hosts" and dofile("tests/forever_native_tooltip.lua")(H)
C_Timer.NewTimer = function(delay, callback)
    local handle = {Cancel = function(self) self.cancelled = true end}
    C_Timer.After(delay, function() if not handle.cancelled then callback() end end)
    return handle
end
local qualifiedBuild = tonumber(arg[2]) or 71139
local build, equipped, oils = qualifiedBuild, {}, {}
local items = {
    [13368] = {"Bonescraper", "INVTYPE_WEAPON", 2, 15, 58},
    [15806] = {"Mirah's Song", "INVTYPE_WEAPON", 2, 7, 60},
    [19100] = {"Electrified Dagger", "INVTYPE_WEAPON", 2, 15, 60},
}
local contents = {"item:19100"}
local function id(link) return link and tonumber(link:match("item:(%d+)")) end
local function info(link) return items[type(link) == "number" and link or id(link)] end
local function close(actual, expected, label)
    assert(type(actual) == "number" and math.abs(actual - expected) < 0.00001,
        label .. " · " .. tostring(actual) .. " expected " .. tostring(expected))
end
UnitLevel = function() return 60 end
UnitClass = function() return "Rogue", "ROGUE" end
UnitClassBase = function() return "ROGUE" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitGUID = function() return "Player-1-ABC525" end
GetBuildInfo = function() return "1.60.1", tostring(build), nil, 16001 end
GetInventoryItemID = function(_, slot) return id(equipped[slot]) end
GetInventoryItemLink = function(_, slot) return equipped[slot] end
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and #contents or 0 end,
    GetContainerItemID = function(bag, slot) return bag == 0 and id(contents[slot]) or nil end,
    GetContainerItemLink = function(bag, slot) return bag == 0 and contents[slot] or nil end,
    GetContainerItemInfo = function(bag, slot)
        local link = bag == 0 and contents[slot]
        if link then return {itemID = id(link), hyperlink = link, stackCount = 1} end
    end,
}
C_Item = {
    IsItemDataCachedByID = function(itemId) return items[itemId] ~= nil end,
    GetItemInfoInstant = function(link)
        local item = info(link)
        if item then return type(link) == "number" and link or id(link), nil, nil, item[2], nil, item[3], item[4] end
    end,
    GetItemInfo = function(link)
        local item = info(link)
        if item then return item[1], link, 3, nil, item[5], nil, nil, nil, item[2] end
    end,
    GetWeaponEnchantInfo = function(hand)
        if oils[hand] == false then return nil end
        local rows = {{hasEnchant = true, enchantType = 1, enchantID = 1900, timeLeft = 0}}
        local oil = oils[hand]
        if oil then
            local timeLeft = math.max(0, (oil.expires - H.now) * 1000)
            rows[#rows + 1] = {hasEnchant = true, enchantType = 2, enchantID = oil.id, timeLeft = timeLeft, charges = 0}
            rows[#rows + 1] = {hasEnchant = true, enchantType = 3, enchantID = 777, timeLeft = timeLeft, charges = 0}
        end
        return rows
    end,
}
Enum = Enum or {}
Enum.WeaponSlot = {MainHand = 0, OffHand = 1, Ranged = 2}
Enum.ItemEnchantType = {None = 0, Permanent = 1, Temporary = 2, Imbue = 3}

local ui = H.load("forever", true)
local addon, rating, scoring = BigBiSList, BigBiSList.ForeverGearRating, BigBiSList.ForeverScoring
addon.DetectPlayerSpec = function() return "Combat", {{displayName = "Combat"}} end
addon:EnsureDatabase()
H.useReferenceTalents("Rogue", "Combat")
local trees, seen = {}, {}
for _, trait in pairs(BigBiSListData.character_scoring.traits) do
    if not seen[trait.tree_id] then trees[#trees + 1], seen[trait.tree_id] = trait.tree_id, true end
end
C_Traits.GetConfigInfo = function() return {treeIDs = trees} end

local frost, shadow = assert(scoring:TemporaryWeaponEnchantRule(26)), assert(scoring:TemporaryWeaponEnchantRule(25))
assert(frost.spell_id == 350025 and shadow.spell_id == 350026)
local function range(rule, level, low, high)
    local first, last = scoring:TemporaryWeaponDamageRange(rule, level)
    assert(first == low and last == high, ("%s level %d · %s–%s"):format(rule.spell_name, level, first, last))
end
range(frost, 12, 39, 44)
range(frost, 60, 39, 44)
range(shadow, 14, 60, 69)
range(shadow, 17, 63, 72)
range(shadow, 60, 63, 72)
local _, fake, linkRules = scoring:GetExactStats(15806, {}, "item:15806:26")
assert(fake and not linkRules, "the permanent item-link field must never supply Frost Oil")
local _, _, permanent = scoring:GetExactStats(15806, {}, "item:15806:1900")
assert(permanent and permanent[1].spell_id == 20007)
local function weapon(oil, seconds, enchants)
    local temporary = oil and {id = oil == frost and 26 or 25, seconds = seconds or 120}
    return scoring:ReferenceItem({id = 15806, name = "Mirah's Song", key = "15806", slot = "Main Hand"},
        {weapon_speed = 2, dps = 40}, enchants, temporary)
end
assert(#weapon(frost, 120, permanent).effect_rules == 2, "the permanent and temporary effects must both survive")
local scenario = {
    fight_seconds = 60, effect_benchmark = {class = "Rogue", magic = 1, melee = 1},
    gear_effect_events = {eligible_weapon_hits_by_slot = {[16] = 30, [17] = 10}},
}
local function observations(main, off, power)
    local loadout = {[16] = main, [17] = off, [5] = {stats = power or {}}}
    local _, _, applied = scoring.ScoreLoadout(loadout, {proc_dps = 1}, {}, {}, scenario, 1, 60)
    return applied
end
local main = observations(weapon(frost), weapon(nil))
close(main[16][frost.label].per_minute, 3, "Frost Oil main hand")
assert(not main[17], "the other hand must not inherit the oil")
local off = observations(weapon(nil), weapon(frost), {spell_power = 100, frost_damage = 10, shadow_damage = 99})
close(off[17][frost.label].per_minute, 1, "Frost Oil off hand")
close(off[17][frost.label].damage_per_proc, 41.5 + 110 * (qualifiedBuild == 71619 and 0 or .269), "gear spell power and Frost damage")
local sh = observations(weapon(shadow), weapon(nil), {spell_damage = 100, frost_damage = 100})
close(sh[16][shadow.label].per_minute, 4.5 / 1.75, "Shadow Oil provisional cooldown")
close(sh[16][shadow.label].damage_per_proc, 67.5 + 100 * (qualifiedBuild == 71619 and 0 or .56), "Shadow Oil spell damage")
local dual = observations(weapon(shadow), weapon(shadow, 30))
close(dual[16][shadow.label].per_minute, 2.25 / 2 + 2.25 / 1.75, "main hand overlapping and independent windows")
close(dual[17][shadow.label].per_minute, .75 / 2, "off hand overlaps the shared listener")
scenario.form_attack_period, scenario.form_min_level = 1, 10
assert(observations(weapon(shadow), weapon(nil))[16][shadow.label].applicable == false)
scenario.form_attack_period, scenario.form_min_level = nil, nil
scenario.proc_rate_bound = 2
close(observations(weapon(shadow), weapon(nil))[16][shadow.label].per_minute, 30, "eligible-hit ceiling")
scenario.proc_rate_bound = 3
close(observations(weapon(shadow), weapon(nil))[16][shadow.label].per_minute, 4.5, "no-cooldown control")

equipped[16], equipped[17] = "item:13368", "item:15806"
addon:InitUIEvents()
local selection = addon:GetCharacterDB().selection
selection.class, selection.spec, selection.phase, selection.tab, selection.mode =
    "Rogue", "Combat", "PR", "By Slot", "endgame"
ui:GetFilters("By Slot").slots = {["Off Hand"] = true}
ui:GetFilters("By Slot").search = "Electrified Dagger"
ui:Open()
local function settle()
    H.settle()
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
end
settle()
local function publishedRow()
    for _, entry in ipairs(ui.renderModel.entries) do
        if entry.kind == "row" and entry.data.item_id == 19100 and entry.data.published_pick then return entry.data end
    end
end
local pick = assert(publishedRow(), "Combat lost the authored off-hand pick")
local function compare()
    local owned = ui:GetOwnedSnapshot()
    local context = assert(rating:GetContext("Rogue", "Combat", "PR", 60, owned))
    local candidate = assert(rating:GetTooltipItem(19100, "item:19100"))
    local result = assert(rating:CompareTooltipItem(context, candidate, true, nil, false,
        {physical = "OffHand", slot = "Off Hand", skipPlacement = true, useContextBuild = true}))
    return result.equipSwap or result.equippedComparison or result, owned
end
local bare, emptyOwned = compare()
assert(bare.delta, "the bare owned comparison did not complete")
assert(not emptyOwned.equippedSlots.OffHand.temporaryEnchant)
oils[1] = {id = 25, expires = H.now + 300}
H.fireEvent("UNIT_AURA", "target")
settle()
assert(ui.currentOwned == emptyOwned, "a non-player aura must not rebuild ownership")
H.fireEvent("UNIT_INVENTORY_CHANGED", "player")
settle()
local active, activeOwned = compare()
assert(activeOwned ~= emptyOwned and activeOwned.equippedSlots.OffHand.temporaryEnchant
    and activeOwned.equippedSlots.OffHand.temporaryEnchant.id == 25, "the ownership event must capture Shadow Oil")
assert(active.delta and active.delta < bare.delta,
    ("the worn oil must make the off-hand swap less favorable · bare %s, active %s"):format(bare.delta, tostring(active.delta)))
assert(active.conditional and active.procReversal and not rating:ReliableGain(active),
    "the unverified oil rate can reverse this swap")
assert(not activeOwned.equippedSlots.MainHand.temporaryEnchant, "the oil must stay on the corresponding hand")
local activeLines = table.concat(assert(rating:EffectComparisonLines(active)), "\n")
assert(activeLines:find("Shadow Oil", 1, true) and activeLines:find("declared chance", 1, true), activeLines)
local breakEven = tonumber(activeLines:match("Mirah's Song pulls ahead above ([%d.]+) procs/min"))
assert(breakEven and breakEven > 0,
    "the one-sided oil is missing its break-even rate: " .. activeLines)
contents[2] = equipped[17]
H.fireEvent("BAG_UPDATE_DELAYED")
settle()
local duplicateContext = assert(rating:GetContext("Rogue", "Combat", "PR", 60, ui:GetOwnedSnapshot()))
local copies = duplicateContext.storageCopies
local bareCopy = assert(copies["0:2"])
local withOil, withoutOil = duplicateContext.equipmentFacts, {}
for slot, instance in pairs(withOil) do withoutOil[slot] = instance end
withoutOil.OffHand = bareCopy
assert(bareCopy.item_link == withOil.OffHand.item_link and not bareCopy.entry.temporaryEnchant)
local reused = rating:ReferenceLoadout(duplicateContext, withOil)
assert(reused > rating:ReferenceLoadout(duplicateContext, withoutOil),
    "an identical carried link must not inherit the equipped copy's temporary enchant")
close(rating:ReferenceLoadout(duplicateContext, withOil), reused, "memo retains the worn copy's effect")
contents[2] = nil
H.fireEvent("BAG_UPDATE_DELAYED")
settle()
local activePick = assert(publishedRow())
assert(activePick.published_pick.id == pick.published_pick.id, "the oil changed the authored recommendation")
ui:SetFilter("hideWorseThanOwned", true)
settle()
assert(publishedRow(), "an oil-dependent choice must stay visible under Hide worse than owned")
ui:SetFilter("hideWorseThanOwned", false)
settle()
assert(ui:OpenSlotComparison(activePick, "phase"))
settle()
assert(ui.slotComparison.reference.slotKey == "OffHand")
local choice
for _, row in ipairs(ui.slotComparison.rows) do
    if row.item_id == 19100 and row.published_pick then choice = row; break end
end
assert(choice and choice.published_pick.id == pick.published_pick.id and choice.stat_swap,
    "Compare lost the authored pick or its actual swap")
ui:CloseSlotComparison()
settle()
if native then
    local storageItem = {itemID = 19100, itemLink = contents[1]}
    native:Configure(function(bag, slot) if bag == 0 and slot == 1 then return storageItem end end,
        function(link) return info(link)[1] end, GetInventoryItemLink)
    H.modifiers.alt = true
    addon:RefreshTooltipPlayerContext()
    GameTooltip:SetOwner(UIParent, "ANCHOR_RIGHT")
    GameTooltip:SetBagItem(0, 1)
    settle()
    assert(GameTooltip.__bigBisListState and GameTooltip.__bigBisListState.itemId == 19100)
    assert(GameTooltip:GetPrimaryTooltipInfo().getterName == "GetBagItem")
    local tip = H.tooltipText(GameTooltip)
    assert(tip:find("Keep Mirah's Song", 1, true), tip)
    GameTooltip:Hide()

    local priorContainer = C_Container
    dofile("tests/replay_forever_category.lua")(H, addon.AcquisitionHighlights, ui,
        assert(os.getenv("BBL_HOST_ADDONS")), {
            exactButtons = true,
            before = function(scene)
                scene.panel:Hide()
                for i = #scene.cache, 1, -1 do scene.cache[i] = nil end
                scene.cache[1] = {key = "0:1", keyLink = storageItem.itemLink, bagID = 0, slotID = 1,
                    itemID = storageItem.itemID, itemLink = storageItem.itemLink, itemCount = 1, quality = 3, iconTexture = 136243}
                for key, method in pairs(priorContainer) do C_Container[key] = method end
                scene.host.Utilities.LoadItemData = function(_, callback) if callback then callback() end end
            end,
            run = function(scene)
                for _, live in ipairs({true, false}) do
                    scene.panel:Hide()
                    scene.panel.isLive = live
                    scene.panel:Show()
                    scene.registry:TriggerEvent("RefreshStateChange", {[scene.host.Constants.RefreshReason.ItemWidgets] = true})
                    settle()
                    local button
                    for _, layout in ipairs(scene.panel.activeLayouts or {}) do
                        for _, row in ipairs(layout.buttons or {}) do
                            local location = row.BGR and row.BGR.itemLocation
                            if live and location and location.bagID == 0 and location.slotIndex == 1
                                or not live and row.replayEntry and row.replayEntry.key == "0:1" then button = row end
                        end
                    end
                    assert(button, "Baganator did not display the fixture weapon")
                    scene.buttons:Enter(button, live and scene.buttons.live or scene.buttons.cached)
                    settle()
                    assert(GameTooltip:GetPrimaryTooltipInfo().getterName == (live and "GetBagItem" or "GetHyperlink"))
                    local lines = H.tooltipText(GameTooltip)
                    if live then
                        assert(lines:find("Keep Mirah's Song", 1, true), lines)
                    else
                        assert(not lines:find("Big BiS List In bags", 1, true), lines)
                        assert(not button.cornerPlugins.big_bis_list:IsVisible(), "cached storage acquired a live badge")
                    end
                    scene.buttons:Leave()
                end
                scene.panel:Hide()
            end,
        })
    print("Forever weapon oils · pinned native and Baganator tooltip associations")
end

oils[1].expires = H.now + 4
H.fireEvent("UNIT_AURA", "player")
settle()
local ending, endingOwned = compare()
assert(endingOwned ~= activeOwned and ending.delta > active.delta and ending.delta < bare.delta)
H.now = oils[1].expires + 0.04
settle()
local expired, expiredOwned = compare()
close(expired.delta, bare.delta, "expiry without an inventory event")
assert(expiredOwned ~= endingOwned and not expiredOwned.equippedSlots.OffHand.temporaryEnchant)
assert(not ui.temporaryWeaponTimer)
oils[1] = {id = 26, expires = H.now + 300}
H.fireEvent("UNIT_INVENTORY_CHANGED", "player")
settle()
local frosted, frostedOwned = compare()
assert(frostedOwned.equippedSlots.OffHand.temporaryEnchant.id == 26 and frosted.delta < bare.delta)
assert(table.concat(rating:EffectComparisonLines(frosted), "\n"):find("Frost Oil", 1, true))
H.now = oils[1].expires + 0.04
settle()
local endedFrost, endedFrostOwned = compare()
close(endedFrost.delta, bare.delta, "Frost Oil expiry")
assert(not endedFrostOwned.equippedSlots.OffHand.temporaryEnchant and not ui.temporaryWeaponTimer)
oils[0] = {id = 26, expires = H.now + 300}
H.fireEvent("UNIT_AURA", "player")
settle()
local otherHand, otherHandOwned = compare()
assert(otherHandOwned.equippedSlots.MainHand.temporaryEnchant.id == 26 and not otherHandOwned.equippedSlots.OffHand.temporaryEnchant)
close(otherHand.delta, bare.delta, "an unchanged main-hand oil cannot change this off-hand swap")
local otherHandLines = table.concat(assert(rating:EffectComparisonLines(otherHand)), "\n")
assert(otherHandLines:find("Frost Oil", 1, true), otherHandLines)
assert(not otherHandLines:find("Bonescraper pulls ahead above", 1, true),
    "retaining the same main-hand oil produced a false break-even rate: " .. otherHandLines)
oils[0], oils[1] = {id = 25, expires = H.now + 300}, {id = 25, expires = H.now + 300}
H.fireEvent("UNIT_AURA", "player")
settle()
local shared = compare()
local sharedLines = table.concat(assert(rating:EffectComparisonLines(shared)), "\n")
assert(sharedLines:find("Shadow Oil", 1, true) and shared.procReversal, sharedLines)
assert(not sharedLines:find("Mirah's Song pulls ahead above", 1, true),
    "a shared oil cooldown produced a one-handed break-even rate: " .. sharedLines)
oils[0], oils[1] = nil, nil
H.fireEvent("UNIT_INVENTORY_CHANGED", "player")
settle()
oils[1] = {id = 25, expires = H.now + 300}
build = 79999
local later = rating:ReadTemporaryWeaponEnchants(expiredOwned.equippedSlots)
assert(later.OffHand.unreadable and not scoring:TemporaryWeaponEnchantRule(25))
build, oils[1] = qualifiedBuild, false
local unreadable = rating:ReadTemporaryWeaponEnchants(expiredOwned.equippedSlots)
assert(unreadable.OffHand.unreadable, "a failed API probe needs explicit uncertainty")
print(("Forever weapon oils · exact hands and expiry · bare %+.4f · Shadow %+.4f · ending %+.4f · expired %+.4f · Frost %+.4f · one-sided Shadow break-even %.2f procs/min")
    :format(bare.delta, active.delta, ending.delta, expired.delta, frosted.delta, breakEven))
