local addon = BigBiSList
local displays = {
    settings = {
        { "auctionBrowse", "Auction browse results" }, { "auctionBids", "Auction bids" },
        { "auctionOwned", "Your auctions" }, { "auctionSell", "Auction selling" },
        { "tradeOutgoing", "Outgoing trades" }, { "tradeEnchant", "Trade enchant slots" },
        { "mailPreview", "Inbox previews" }, { "mailOutgoing", "Outgoing mail" },
        { "recipes", "Recipe lists" }, { "equipment", "Character equipment" },
        { "flyouts", "Equipment flyouts" }, { "inspect", "Inspected equipment" },
        { "guildBank", "Guild bank" }, { "notifications", "Loot notifications" },
        { "actions", "Item action buttons" }, { "dressing", "Dressing room" },
    },
}
addon.ForeverItemDisplays = displays

local defaults = addon.defaults and addon.defaults.profile.gearHighlights
if defaults then
    for _, setting in ipairs(displays.settings) do defaults[setting[1]] = true end
end

local function checked(ok, ...)
    if ok then return ... end
end

local function call(method, ...)
    if type(method) == "function" then return checked(pcall(method, ...)) end
end

local function read(value, kind)
    if addon.IsReadableValue(value) and type(value) == kind then return value end
end

local function itemID(link)
    link = read(link, "string")
    return link and tonumber(link:match("item:(%d+)"))
end

local function fromTooltip(method, ...)
    local data = read(call(method, ...), "table")
    if not data then return end
    local link = read(data.hyperlink, "string")
    local guid = read(data.guid, "string")
    if not link and guid then link = read(call(C_Item and C_Item.GetItemLinkByGUID, guid), "string") end
    return itemID(link) or read(data.id, "number"), link
end

local function recipeOutput(info, reagents, allocation, quality, recipeID)
    local id = info and read(info.recipeID, "number") or recipeID
    if not id or not C_TradeSkillUI then return end
    local output = read(call(C_TradeSkillUI.GetRecipeOutputItemData, id, reagents, allocation, quality), "table")
    local schematic = read(call(C_TradeSkillUI.GetRecipeSchematic, id, false, read(info.unlockedRecipeLevel, "number")), "table")
    local link = output and read(output.hyperlink, "string")
    local item = itemID(link) or output and read(output.itemID, "number") or schematic and read(schematic.outputItemID, "number")
    local minimum = schematic and read(schematic.quantityMin, "number")
    local maximum = schematic and read(schematic.quantityMax, "number")
    return item, link, minimum == maximum and minimum or nil
end

local function auctionSample(key)
    key = read(key, "table")
    local id = key and read(key.itemID, "number")
    if not id or id <= 0 or not C_AuctionHouse then return end
    local link = read(call(C_AuctionHouse.GetItemKeySampleLink, key), "string")
    if itemID(link) ~= id then link = nil end
    return id, link
end

local function inventory(unit, slot)
    return read(call(GetInventoryItemID, unit, slot), "number"), read(call(GetInventoryItemLink, unit, slot), "string")
end

local function equipmentKey(slot)
    for _, definition in ipairs(addon:GetEquipmentSlotDefinitions()) do
        if definition.inventorySlotId == slot then return definition.key end
    end
end

local function bagItem(detail, bag, slot)
    if not bag or not slot then return end
    local container = C_Container
    local info = read(call(container and container.GetContainerItemInfo, bag, slot), "table")
    local link = info and read(info.hyperlink, "string")
        or read(call(container and container.GetContainerItemLink or GetContainerItemLink, bag, slot), "string")
    local id = info and read(info.itemID, "number") or itemID(link)
    detail.copy, detail.copySource, detail.copyGUID = "held", bag .. ":" .. slot, addon.UI:GetStorageItemGUID(bag, slot)
    detail.quantity = info and read(info.stackCount, "number")
    return id, link
end

local function locationItem(detail, location)
    if not read(location, "table") or read(call(location.IsValid, location), "boolean") == false then return end
    if read(call(location.IsBagAndSlot, location), "boolean") then
        local bag, slot = call(location.GetBagAndSlot, location)
        return bagItem(detail, read(bag, "number"), read(slot, "number"))
    end
    if read(call(location.IsEquipmentSlot, location), "boolean") then
        local slot = read(call(location.GetEquipmentSlot, location), "number")
        if not slot then return end
        detail.copy, detail.equippedKey = "held", equipmentKey(slot)
        return inventory("player", slot)
    end
end

local function actionItem(slot)
    local kind, id = call(GetActionInfo, slot)
    if read(kind, "string") ~= "item" or not read(id, "number") or not addon.ForeverGearRating:IsPotentialGear(id) then return end
    local _, link = fromTooltip(C_TooltipInfo and C_TooltipInfo.GetAction, slot)
    if not link and not addon.ForeverGearRating:IsUnresolvedVariant(id) then
        local _, baseLink = call(C_Item and C_Item.GetItemInfo or GetItemInfo, id)
        link = read(baseLink, "string")
    end
    if itemID(link) ~= id then link = nil end
    return id, link
end

local function slotRange(only, length)
    if only then return only.index, only.index end
    return 1, length
end

local function rowData(row)
    local data = read(row.rowData, "table") or read(call(row.GetElementData, row), "table")
    return data and (read(call(data.GetData, data), "table") or data)
end

local function recipeListRows(page, visit)
    local list = page and page.RecipeList
    if list and list.ScrollBox then visit(list, list.ScrollBox) end
    local results = page and page.MinimizedSearchResults
    if results and results.ScrollBox then visit(results, results.ScrollBox) end
end

local function alertSystems(visit)
    if LootAlertSystem then visit(LootAlertSystem) end
    if LootUpgradeAlertSystem then visit(LootUpgradeAlertSystem) end
end

local playerSlots = { "Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Tabard", "Wrist",
    "Hands", "Waist", "Legs", "Feet", "Finger0", "Finger1", "Trinket0", "Trinket1", "MainHand", "SecondaryHand", "Ranged" }
-- Camelot PaperDollFrame.lua:2177 passes the actual button, including
-- non-gear buttons. Only collect the character slot that owns this ID.
local playerSlotNames = {"Head","Neck","Shoulder","Shirt","Chest","Waist","Legs","Feet","Wrist","Hands",
    "Finger0","Finger1","Trinket0","Trinket1","Back","MainHand","SecondaryHand","Ranged","Tabard"}
function displays:PlayerSlot(row)
    local slot = row and read(call(row.GetID, row), "number")
    local name = playerSlotNames[slot]
    if name and _G["Character" .. name .. "Slot"] == row then return slot end
end

local actionBars = { "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarRightButton",
    "MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button" }

function displays:CreateCollectors(api)
    local shown, watch, watchList = api.shown, api.watch, api.watchList
    local function emit(items, only, kind, panel, row, detail, id, link)
        if not (shown(panel) and shown(row)) or only and only.row ~= row then return end
        if detail.sourceId == row then detail.sourceId = tostring(row) end
        detail.kind, detail.panel, detail.row = kind, panel, row
        if (kind == "recipes" or kind == "notifications" or kind == "dressing") and (id or link) then api.hover(row) end
        api.present(panel, kind, row, detail.sourceId, link, only)
        api.add(items, detail, link, id)
    end

    local function visitList(panel, box, kind, only, visit)
        if not panel or only and (only.panel ~= panel or only.viewport and only.viewport ~= box) then return end
        watch(panel, kind)
        watchList(box, kind, panel)
        if not shown(panel) or not shown(box) or not box.ForEachFrame then return end
        if only then visit(only.row) else box:ForEachFrame(visit) end
    end

    local function auctions(items, only, kind, panel, list, copy)
        local box = list and list.ScrollBox
        if not box then return end
        visitList(panel, box, kind, only, function(row)
            if not shown(row) then return end
            local data = rowData(row)
            if not data then return end
            local link = read(data.itemLink, "string")
            local id = itemID(link)
            local auction = read(data.auctionID, "number")
            if not id then
                if auction then
                    -- Only a selected listing can promise its individual enchant and gems.
                    local key = read(data.itemKey, "table")
                    id = key and read(key.itemID, "number")
                else
                    id, link = auctionSample(data.itemKey)
                end
            end
            local detail = {sourceId = auction or row, viewport = box, copy = auction and copy or "preview",
                quantity = auction and read(data.quantity, "number"), icon = row.Icon}
            emit(items, only, kind, panel, row, detail, id, link)
        end)
    end

    local collectors = {}
    function collectors.auctionBrowse(items, only)
        local panel = AuctionHouseFrame and AuctionHouseFrame.BrowseResultsFrame
        auctions(items, only, "auctionBrowse", panel, panel and panel.ItemList, "preview")
    end

    local function ownedAuctionLists(items, only, kind, bids)
        local panel = AuctionHouseFrame and AuctionHouseFrame.AuctionsFrame
        if not panel then return end
        local list = bids and panel.BidsList or panel.AllAuctionsList
        local copy = bids and "incoming" or "listed"
        auctions(items, only, kind, panel, list, copy)
        if read(call(panel.IsDisplayingBids, panel), "boolean") == bids then
            auctions(items, only, kind, panel, panel.ItemList, copy)
            local display = panel.ItemDisplay
            local row = display and display.ItemButton
            if shown(row) then
                local item, link = auctionSample(call(panel.GetItemKey, panel))
                emit(items, only, kind, panel, row, {sourceId = row, copy = "preview"}, item, link)
            end
        end
    end

    function collectors.auctionBids(items, only) ownedAuctionLists(items, only, "auctionBids", true) end
    function collectors.auctionOwned(items, only) ownedAuctionLists(items, only, "auctionOwned", false) end

    function collectors.auctionSell(items, only)
        local panel = AuctionHouseFrame and AuctionHouseFrame.ItemSellFrame
        local display = panel and panel.ItemDisplay
        watch(panel, "auctionSell")
        local row = display and display.ItemButton
        if not shown(row) then return end
        local detail = {sourceId = row, copy = "listed"}
        local id, link = locationItem(detail, call(display.GetItemLocation, display))
        emit(items, only, "auctionSell", panel, row, detail, id, link)
    end

    local function trade(items, only, kind, outgoing, enchant)
        local panel = TradeFrame
        watch(panel, kind)
        if not shown(panel) then return end
        local enchantSlot = read(TRADE_ENCHANT_SLOT, "number") or 7
        local first, last = slotRange(only, enchant and enchantSlot or enchantSlot - 1)
        if enchant then first = enchantSlot end
        local prefix = outgoing and "TradePlayerItem" or "TradeRecipientItem"
        local getInfo = outgoing and GetTradePlayerItemInfo or GetTradeTargetItemInfo
        local getLink = outgoing and GetTradePlayerItemLink or GetTradeTargetItemLink
        for index = first, last do
            local row = _G[prefix .. index .. "ItemButton"]
            if shown(row) and (not only or row == only.row) then
                local _, _, count, _, _, _, _, id = call(getInfo, index)
                local detail = {sourceId = prefix .. index, index = index, quantity = read(count, "number"),
                    copy = outgoing and "trade" or enchant and "preview" or "incoming"}
                emit(items, only, kind, panel, row, detail, read(id, "number"), call(getLink, index))
            end
        end
    end

    function collectors.tradeOutgoing(items, only) trade(items, only, "tradeOutgoing", true, false) end
    function collectors.tradeEnchant(items, only)
        trade(items, only, "tradeEnchant", true, true)
        trade(items, only, "tradeEnchant", false, true)
    end

    function collectors.mailPreview(items, only)
        local panel = InboxFrame
        watch(panel, "mailPreview")
        if not shown(panel) then return end
        local first, last = slotRange(only, read(INBOXITEMS_TO_DISPLAY, "number") or 0)
        for index = first, last do
            local row = _G["MailItem" .. index .. "Button"]
            local message = shown(row) and read(row.index, "number")
            if message and read(row.itemCount, "number") == 1 then
                local _, id, _, count = call(GetInboxItem, message, 1)
                emit(items, only, "mailPreview", panel, row,
                    {sourceId = message, index = index, quantity = read(count, "number"), copy = "incoming"},
                    read(id, "number"), call(GetInboxItemLink, message, 1))
            end
        end
    end

    function collectors.mailOutgoing(items, only)
        local panel = SendMailFrame
        watch(panel, "mailOutgoing")
        if not shown(panel) then return end
        local buttons = panel.SendMailAttachments or {}
        local first, last = slotRange(only, #buttons)
        for index = first, last do
            local row = buttons[index]
            if shown(row) and read(call(HasSendMailItem, index), "boolean") == true then
                local _, id, _, count = call(GetSendMailItem, index)
                emit(items, only, "mailOutgoing", panel, row,
                    {sourceId = index, index = index, quantity = read(count, "number"), copy = "mail"},
                    read(id, "number"), call(GetSendMailItemLink, index))
            end
        end
    end

    function collectors.recipes(items, only)
        recipeListRows(ProfessionsFrame and ProfessionsFrame.CraftingPage, function(panel, box)
            visitList(panel, box, "recipes", only, function(row)
                if not shown(row) then return end
                local data = rowData(row)
                local info = data and read(data.recipeInfo, "table")
                if not info then return end
                local id, link, quantity = recipeOutput(info)
                emit(items, only, "recipes", panel, row,
                    {sourceId = read(info.recipeID, "number"), viewport = box, copy = "preview",
                        quantity = quantity, icon = row.Icon}, id, link)
            end)
        end)
    end

    local function equipment(items, only, inspecting)
        local kind = inspecting and "inspect" or "equipment"
        local panel = inspecting and InspectPaperDollFrame or not inspecting and PaperDollFrame
        watch(panel, kind)
        local unit = inspecting and InspectFrame and read(InspectFrame.unit, "string") or not inspecting and "player"
        if not shown(panel) or not unit then return end
        local names = inspecting and INSPECTPAPERDOLLFRAME_SLOTS or playerSlots
        local guid = inspecting and read(call(UnitGUID, unit), "string")
        local function visit(row, index, slot)
            if not shown(row) or only and only.row ~= row then return end
            slot = slot or read(call(row.GetID, row), "number")
            if slot and slot > 0 then
                local id, link = inventory(unit, slot)
                local detail = {sourceId = (guid or unit) .. ":" .. slot, index = index,
                    copy = inspecting and "preview" or "held", equippedKey = not inspecting and equipmentKey(slot) or nil}
                emit(items, only, kind, panel, row, detail, id, link)
            end
        end
        if only and not inspecting then
            local slot = displays:PlayerSlot(only.row)
            if slot then visit(only.row, slot, slot) end
            return
        end
        for index, name in ipairs(names or {}) do
            visit(_G[inspecting and name or "Character" .. name .. "Slot"], index)
        end
    end

    function collectors.equipment(items, only) equipment(items, only, false) end
    function collectors.inspect(items, only) equipment(items, only, true) end

    function collectors.flyouts(items, only)
        local panel = EquipmentFlyoutFrame
        watch(panel, "flyouts")
        if not shown(panel) then return end
        local buttons = panel.buttons or {}
        local first, last = slotRange(only, #buttons)
        for index = first, last do
            local row = buttons[index]
            if shown(row) then
                local detail = {sourceId = row, index = index, copy = "held"}
                local id, link = locationItem(detail, call(row.GetItemLocation, row))
                local location = read(row.location, "number")
                if not id and not link and location
                    and (not EQUIPMENTFLYOUT_FIRST_SPECIAL_LOCATION or location < EQUIPMENTFLYOUT_FIRST_SPECIAL_LOCATION) then
                    local player, bank, bags, void, slot, bag = call(EquipmentManager_UnpackLocation, location)
                    slot, bag = read(slot, "number"), read(bag, "number")
                    if read(bags, "boolean") and not read(void, "boolean") and slot then
                        id, link = bagItem(detail, bag, slot)
                    elseif read(player, "boolean") and not read(bank, "boolean") and slot then
                        detail.equippedKey = equipmentKey(slot)
                        id, link = inventory("player", slot)
                    end
                end
                if detail.equippedKey or detail.copySource then emit(items, only, "flyouts", panel, row, detail, id, link) end
            end
        end
    end

    function collectors.guildBank(items, only)
        local panel = GuildBankFrame
        watch(panel, "guildBank")
        local tab = shown(panel) and read(call(GetCurrentGuildBankTab), "number")
        if not tab or tab < 1 then return end
        local function rowItem(row)
            local slot = shown(row) and read(call(row.GetID, row), "number")
            if not slot or slot < 1 then return end
            local _, count = call(GetGuildBankItemInfo, tab, slot)
            local link = read(call(GetGuildBankItemLink, tab, slot), "string")
            local detail = {sourceId = tab .. ":" .. slot, copy = "preview", quantity = read(count, "number")}
            emit(items, only, "guildBank", panel, row, detail, itemID(link), link)
        end
        if only then rowItem(only.row); return end
        for _, column in ipairs(panel.Columns or {}) do
            for _, row in ipairs(column.Buttons or {}) do rowItem(row) end
        end
    end

    function collectors.notifications(items, only)
        local function alert(row)
            watch(row, "notifications")
            if not shown(row) or read(row.isCurrency, "boolean") then return end
            emit(items, only, "notifications", row, row, {sourceId = row, copy = "received", icon = row.Icon},
                nil, read(row.hyperlink, "string"))
        end
        if only then alert(only.row); return end
        alertSystems(function(system)
            local pool = system.alertFramePool
            if not pool or not pool.EnumerateActive then return end
            for row in pool:EnumerateActive() do alert(row) end
        end)
        if BonusRollLootWonFrame then alert(BonusRollLootWonFrame) end
    end

    function collectors.actions(items, only)
        local function action(row)
            local slot = shown(row) and read(row.action, "number")
            if not slot or slot < 1 then return end
            local id, link = actionItem(slot)
            emit(items, only, "actions", call(row.GetParent, row), row, {sourceId = slot, copy = "preview"}, id, link)
        end
        if only then action(only.row); return end
        for _, bar in ipairs(actionBars) do
            for index = 1, (read(NUM_ACTIONBAR_BUTTONS, "number") or 12) do
                action(_G[bar .. index])
            end
        end
    end

    function collectors.dressing(items, only)
        local panel = DressUpFrame and DressUpFrame.CustomSetDetailsPanel
        watch(panel, "dressing")
        if not shown(panel) then return end
        local function slot(row)
            local item = shown(row) and read(row.item, "table")
            local link = item and call(item.GetItemLink, item)
            if item then emit(items, only, "dressing", panel, row, {sourceId = row, copy = "preview"}, nil, link) end
        end
        if only then slot(only.row); return end
        local pool = panel.slotPool
        if pool and pool.EnumerateActive then
            for row in pool:EnumerateActive() do slot(row) end
        end
    end
    return collectors
end

function displays:ReviewedComparisonFacts(itemId, link)
    local rating = addon.ForeverGearRating
    local key, statLink = rating:NormalizeLink(itemId, link)
    local data = BigBiSListData.stat_rank
    local facts = key and data and data.items[key] and rating:GetCatalog(data).items[key]
    if facts then
        if facts.has_random_stats or next(facts.missing_effects or {}) then return end
        local status
        if rating:IsArmorMissing(facts) or facts.armor_type == "Shield" and not (facts.stats or {}).block_value
            or facts.stats_unavailable or not facts.level or facts.unreadable_effects then
            if not statLink or key ~= tostring(itemId) or not rating:GetCatalog(data).rollBuildMatches then return end
            facts, status = rating:GetExactBaseFacts(itemId, link)
            if status or not facts then return nil, status end
        end
        if facts.id == itemId and facts.level and next(facts.stats or {}) and not facts.stats_unavailable
            and not facts.has_random_stats and not rating:IsArmorMissing(facts)
            and (facts.armor_type ~= "Shield" or (facts.stats.block_value or 0) > 0)
            and not facts.unreadable_effects and not next(facts.missing_effects or {}) then return facts end
        return
    end
    if not key or key ~= tostring(itemId) or not statLink then return end
    local tier = BigBiSListData.runtime_indexes and BigBiSListData.runtime_indexes.raid
    local guides = tier and tier.guides
    local check = guides and guides.native and guides.native[key]
    if not check or not C_Item or not C_Item.GetItemUniquenessByID
        or addon:GetEffectivePhaseKey(addon:GetCharacterDB().selection) ~= "raid-1" then return end
    -- ReadNative owns nil, secret and pending handling. The signed-off export
    -- excludes sets and spell bindings. The publisher can detect a partial
    -- native read but never supplies stats to the comparison service.
    local native, status = rating:ReadNative(itemId, key, statLink)
    if status or not native then return nil, status end
    local item = guides.items[key]
    local build = tostring(rating.nativeBuild)
    if (build ~= guides.build and not (guides.nativeBuilds and guides.nativeBuilds[build]))
        or native.name ~= item[1] or native.slot ~= item[2]
        or native.level ~= 60 or not native.native or native.unreadable_effects or next(native.effects or {})
        or next(native.missing_effects or {}) or rating:IsArmorMissing(native) then return end
    local expected = addon.ForeverScoring.NormalizeStats(check)
    for stat, value in pairs(expected) do if native.stats[stat] ~= value then return end end
    for stat, value in pairs(native.stats) do if expected[stat] ~= value then return end end
    rating:TrackSavedNative({}, statLink, native)
    return native
end

function displays:PendingDiscoverySlot(itemId, link)
    local index = BigBiSListData and BigBiSListData.runtime_indexes
    if not index or not index.discovery or not itemId then return end
    local key = link and addon.ForeverGearRating:NormalizeLink(itemId, link) or tostring(itemId)
    local record = index.discovery[key]
    local raid = index.raid and index.raid.guides
    if raid and raid.items[key] and addon:GetEffectivePhaseKey(addon:GetCharacterDB().selection) == "raid-1"
        and not addon:RaidConfirmed(key) then return raid.items[key][2] end
    return record and record[4] and record[2] or nil
end

function displays:CompareItem(context, candidate, extraCopy, quantity, source, guid, equippedKey)
    local rating = addon.ForeverGearRating
    if source then
        local result = rating:GetStorageComparison(context, candidate, source, guid)
        return result or {status = "loading", placement = {status = "loading"}}
    end
    if equippedKey then
        local instance = context.equipmentFacts[equippedKey]
        if instance and rating:SameExactItemLink(candidate.entry.item_id, candidate.item_link, instance.item_link) then
            return rating:GetHeldComparison(context, instance)
        end
        return {status = "loading", placement = {status = "loading"}}
    end
    quantity = extraCopy and type(quantity) == "number" and quantity > 1 and quantity % 1 == 0 and quantity or nil
    local revision = addon.ForeverScoring.revision
    if not context.displayComparisons or context.displayComparisonRevision ~= revision then
        context.displayComparisonRevision, context.displayComparisons = revision, {}
    end
    local exact = rating:GetOwnedCopyKey(candidate.entry.item_id, candidate.item_link) or candidate.item_link
    local key = rating:SavedInputKey(exact, extraCopy, quantity,
        addon:GetGearReferenceKey(addon:GetTooltipPlayerContext(),context.spec))
    local cached = context.displayComparisons[key]
    if cached and cached.facts == candidate.facts then return cached.result end
    -- The shared owned swap behind this path persists and can be resumed by
    -- either the visible badge or the hover when the other view closes.
    local result = rating:CompareTooltipItem(context, candidate, false, nil, extraCopy,
        {live = true, lookahead = true, quantity = quantity})
    local function complete(value)
        if not value or value.status == "loading" or value.status == "unavailable"
            or value.placement and (value.placement.status == "loading" or value.placement.status == "unavailable")
            or value.pending and next(value.pending) then return false end
        if value.forecast and not complete(value.forecast) then return false end
        if value.equipSwap and not complete(value.equipSwap) then return false end
        if value.equippedComparison and not complete(value.equippedComparison) then return false end
        for _, comparison in ipairs(value.purposes or {}) do if not complete(comparison.result) then return false end end
        for _, build in ipairs(value.buildOutcomes or {}) do if not complete(build.result) then return false end end
        return true
    end
    if complete(result) then context.displayComparisons[key] = {facts = candidate.facts, result = result} end
    return result
end

function displays:RecipeOutput(...)
    return recipeOutput(...)
end

local tooltipReaders = {
    GetAction = actionItem,
    GetInboxItem = function(message, index)
        index = index or 1
        local _, id = call(GetInboxItem, message, index)
        return read(id, "number"), call(GetInboxItemLink, message, index)
    end,
    GetSendMailItem = function(index)
        local _, id = call(GetSendMailItem, index)
        return read(id, "number"), call(GetSendMailItemLink, index)
    end,
    GetTradePlayerItem = function(index)
        local _, _, _, _, _, _, _, id = call(GetTradePlayerItemInfo, index)
        return read(id, "number"), call(GetTradePlayerItemLink, index)
    end,
    GetTradeTargetItem = function(index)
        local _, _, _, _, _, _, _, id = call(GetTradeTargetItemInfo, index)
        return read(id, "number"), call(GetTradeTargetItemLink, index)
    end,
    GetGuildBankItem = function(tab, slot)
        local link = call(GetGuildBankItemLink, tab, slot)
        return itemID(link), link
    end,
    GetRecipeResultItem = function(id, reagents, allocation, level, quality)
        return recipeOutput({recipeID = id, unlockedRecipeLevel = level}, reagents, allocation, quality)
    end,
    GetItemKey = function(id, level, suffix)
        return auctionSample({itemID = id, itemLevel = level, itemSuffix = suffix, battlePetSpeciesID = 0})
    end,
}

function displays:ReadTooltip(getter, args)
    local reader = tooltipReaders[getter]
    if not reader or not read(args, "table") then return end
    local first, second = args[1], args[2]
    if not addon.IsReadableValue(first) or not addon.IsReadableValue(second)
        or not addon.IsReadableValue(args[3]) or not addon.IsReadableValue(args[4])
        or not addon.IsReadableValue(args[5]) then return end
    return reader(first, second, args[3], args[4], args[5])
end

function displays:AttachHooks(global, method, update)
    global("TradeFrame_UpdatePlayerItem", update("tradeOutgoing", "tradeEnchant"))
    global("SendMailFrame_Update", update("mailOutgoing"))
    global("InspectPaperDollItemSlotButton_Update", update("inspect"))
    global("InspectPaperDollFrame_Update", update("inspect"))
    global("EquipmentFlyout_UpdateItems", update("flyouts"))
    global("LootWonAlertFrame_SetUp", update("notifications"))
    global("LootUpgradeFrame_SetUp", update("notifications"))
    global("GuildBankFrame_Update", update("guildBank"))
    method(DressUpFrame and DressUpFrame.CustomSetDetailsPanel, "Refresh", "dressing")
    method(InboxFrame, "Update", "mailPreview")
    method(GuildBankFrame, "Update", "guildBank")
    local house = AuctionHouseFrame
    if house then
        local browse, auctions, sell = house.BrowseResultsFrame, house.AuctionsFrame, house.ItemSellFrame
        method(browse and browse.ItemList, "RefreshScrollFrame", "auctionBrowse")
        if auctions then
            method(auctions.AllAuctionsList, "RefreshScrollFrame", "auctionOwned")
            method(auctions.BidsList, "RefreshScrollFrame", "auctionBids")
            method(auctions.ItemList, "RefreshScrollFrame", "auctionOwned", "auctionBids")
        end
        method(sell, "SetItem", "auctionSell")
    end
    alertSystems(function(system) method(system, "ShowAlert", "notifications") end)
end

function displays:IsOpen()
    local frames = {AuctionHouseFrame, InboxFrame, SendMailFrame, TradeFrame, PaperDollFrame,
        InspectPaperDollFrame, EquipmentFlyoutFrame, GuildBankFrame, DressUpFrame}
    for _, frame in pairs(frames) do
        if read(call(frame.IsVisible or frame.IsShown, frame), "boolean") then return true end
    end
end
