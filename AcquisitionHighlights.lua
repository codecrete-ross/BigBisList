local addon = BigBiSList
local rating, ui, widgets = addon.ForeverGearRating, addon.UI, addon.Widgets
local highlights = {
    settings = {
        { "quest", "Quest rewards" }, { "vendor", "Vendors" }, { "loot", "Loot windows" },
        { "roll", "Group loot rolls" }, { "auction", "Auction House" }, { "trade", "Incoming trades" },
        { "mail", "Mail attachments" }, { "crafting", "Crafting outputs" },
        { "bags", "Gear in bags" }, { "bank", "Gear in your bank" }, { "animate", "Animate gear highlights" },
    },
}
addon.AcquisitionHighlights = highlights

local marks = {}
local offers = {}
local overlays = setmetatable({}, { __mode = "k" })
local watchedFrames = setmetatable({}, { __mode = "k" })
local watchedScrollBoxes = setmetatable({}, { __mode = "k" })
local rollCards = setmetatable({}, { __mode = "k" })
local storagePanels = setmetatable({}, { __mode = "k" })
local baganatorItems = setmetatable({}, { __mode = "k" })
local nativeItems = setmetatable({}, { __mode = "k" })
local visibleSources, pendingButtons = {}, {}
local storageCache = {}
local storageContext
local tooltipJobs = {}
local BAGANATOR_WIDGET_ID = "big_bis_list"
local lootSlotsCleared = {}
local hooked = {}
local NEUTRAL = { 0.72, 0.77, 0.84 }
local GOLD_COIN = "Interface\\MoneyFrame\\UI-GoldIcon"
local BADGE_SIZE, BADGE_ICON_SIZE = 16, 14

local function runTimed(kind, callback, ...)
    if ui.RunTimed then return ui:RunTimed(kind, callback, ...) end
    return callback(...)
end

local function checked(ok, ...)
    if ok then return ... end
end

local function call(api, ...)
    if type(api) == "function" then return checked(pcall(api, ...)) end
end

local function read(value, wantedType)
    if addon.IsReadableValue(value) and type(value) == wantedType then return value end
end

local function shown(frame)
    return frame and read(call(frame.IsVisible or frame.IsShown, frame), "boolean") == true
        and read(call(frame.IsForbidden, frame), "boolean") ~= true
end

local function itemIdFromLink(link)
    return link and tonumber(link:match("item:(%d+)"))
end

local function getInfoLink(data)
    if not read(data, "table") then return end
    local link = read(data.hyperlink, "string")
    if not link and read(data.guid, "string") then
        link = read(call(C_Item and C_Item.GetItemLinkByGUID, data.guid), "string")
    end
    return link, read(data.id, "number")
end

-- Baganator owns the corner's visibility. Its refresh API schedules a widget
-- pass, so issue the first request immediately and coalesce the rest this frame.
local function redrawCorners()
    if not hooked.baganator then return end
    local now = GetTime()
    if highlights.redrawFrame == now then return end
    local api = Baganator and Baganator.API
    if not api or not api.RequestItemButtonsRefresh then return end
    highlights.redrawFrame = now
    local reasons = Baganator.Constants and Baganator.Constants.RefreshReason
    if not pcall(api.RequestItemButtonsRefresh, reasons and {reasons.ItemWidgets} or nil) then
        ui:CountPerformance("baganatorRefreshFailures")
    end
    local progress = highlights.adviceProgress
    if progress then
        progress.redrawRequests = (progress.redrawRequests or 0) + 1
        progress.lastRedrawMs = (now - progress.queued) * 1000
        progress.firstRedrawMs = progress.firstRedrawMs or progress.lastRedrawMs
    end
end

local function clearMark(row, forget, quiet)
    local overlay = overlays[row]
    local redraw = overlay and overlay.managed and marks[row] and not quiet
    if offers[row] or marks[row] then highlights.tooltipDirty = true end
    offers[row] = nil
    marks[row] = nil
    if redraw then redrawCorners() end
    if not overlay then return end
    if forget then overlay.visualKey = nil end
    if overlay.managed then return end
    if overlay.animation and overlay.animation:IsPlaying() then overlay.animation:Stop() end
    overlay:Hide()
end

local function clearKind(kind, forget, sourceId)
    for row, entry in pairs(offers) do
        if entry.kind == kind and (sourceId == nil or entry.sourceId == sourceId) then clearMark(row, forget) end
    end
end

local function watchFrame(frame, kind)
    if not frame or not frame.HookScript or watchedFrames[frame] then return end
    watchedFrames[frame] = true
    local function onShow() highlights:ScheduleRefresh() end
    local function onHide()
        clearKind(kind, true)
        if kind == "quest" then highlights:ClearQuestRequest()
        else highlights:ScheduleRefresh() end
    end
    frame:HookScript("OnShow", function() runTimed("acquisition panel show", onShow) end)
    frame:HookScript("OnHide", function() runTimed("acquisition panel hide", onHide) end)
end

local function watchScrollBox(scrollBox)
    if not scrollBox or not ScrollUtil or watchedScrollBoxes[scrollBox] then return end
    if not ScrollUtil.AddInitializedFrameCallback or not ScrollUtil.AddReleasedFrameCallback then return end
    watchedScrollBoxes[scrollBox] = true
    local function onReuse(_, frame)
        clearMark(frame, true)
        highlights:ScheduleRefresh()
    end
    ScrollUtil.AddInitializedFrameCallback(scrollBox, onReuse, highlights)
    ScrollUtil.AddReleasedFrameCallback(scrollBox, function(owner, frame)
        rollCards[frame] = nil
        onReuse(owner, frame)
    end, highlights)
end

local function addItem(items, entry, link, id)
    entry.link = read(link, "string")
    entry.itemId = itemIdFromLink(entry.link) or read(id, "number")
    if entry.itemId and entry.itemId <= 0 then entry.itemId = nil end
    if not itemIdFromLink(entry.link) then entry.link = nil end
    if entry.link or entry.kind == "quest" or entry.itemId then items[#items + 1] = entry end
end

local function questRewardInfo(questLog, kind, index)
    if not questLog then return call(GetQuestItemInfo, kind, index) end
    local getter = kind == "choice" and GetQuestLogChoiceInfo or GetQuestLogRewardInfo
    return call(getter, index)
end

local function collectQuest(items)
    local info = QuestInfoFrame
    local panel = info and info.rewardsFrame
    watchFrame(panel, "quest")
    if not shown(panel) then return end
    local questLog = read(info.questLog, "boolean") == true
    local questId = questLog and call(C_QuestLog and C_QuestLog.GetSelectedQuest) or call(GetQuestID)
    local getLink = questLog and GetQuestLogItemLink or GetQuestItemLink
    local countChoices, countRewards = GetNumQuestChoices, GetNumQuestRewards
    if questLog then countChoices, countRewards = GetNumQuestLogChoices, GetNumQuestLogRewards end
    local choiceCount, rewardCount = read(call(countChoices), "number"), read(call(countRewards), "number")
    for _, row in ipairs(panel.RewardButtons or {}) do
        local kind = read(row.type, "string")
        if shown(row) and read(row.objectType, "string") == "item" and (kind == "choice" or kind == "reward") then
            local index = read(call(row.GetID, row), "number")
            if index and index > 0 then
                local _, _, quantity, _, _, id = questRewardInfo(questLog, kind, index)
                local source = tostring(read(row.questID, "number") or read(questId, "number") or "") .. ":" .. kind .. ":" .. index
                local selected = kind == "choice" and (call(QuestInfoItem_IsSelected, row) == true)
                addItem(items, { kind = "quest", row = row, icon = row.Icon, sourceId = source,
                    group = kind, order = index, selected = selected, turnIn = not questLog and (shown(QuestFrameRewardPanel) or info.displayContext == "questComplete"),
                    quantity = read(quantity, "number") }, call(getLink, kind, index), id)
            end
        end
    end
    return {choice = choiceCount, reward = rewardCount, questId = read(questId, "number"),
        completeChoices = not countChoices or choiceCount ~= nil, completeRewards = not countRewards or rewardCount ~= nil,
        panel = panel, log = questLog}
end

local function collectVendor(items)
    local panel = MerchantFrame
    watchFrame(panel, "vendor")
    if not shown(panel) or read(panel.selectedTab, "number") ~= 1 then return end
    for index = 1, read(MERCHANT_ITEMS_PER_PAGE, "number") or 0 do
        local row = _G["MerchantItem" .. index .. "ItemButton"]
        if shown(row) and read(row.hasItem, "boolean") == true then
            local id = read(call(row.GetID, row), "number")
            local info = id and read(call(C_MerchantFrame and C_MerchantFrame.GetItemInfo, id), "table")
            if info and read(info.isPurchasable, "boolean") == true and read(info.numAvailable, "number") ~= 0
                and read(info.isUsable, "boolean") ~= false and not read(info.currencyID, "number") then
                addItem(items, { kind = "vendor", row = row, sourceId = id }, call(GetMerchantItemLink, id), info.itemID)
            end
        end
    end
end

local function collectLoot(items)
    local panel = LootFrame
    watchFrame(panel, "loot")
    if not shown(panel) then return end
    local box = panel.ScrollBox
    watchScrollBox(box)
    if not (box and box.ForEachFrame and Enum and Enum.LootSlotType) then return end
    box:ForEachFrame(function(row)
        local slot = shown(row) and read(call(row.GetSlotIndex, row), "number")
        if slot and slot > 0 and not lootSlotsCleared[slot]
            and read(call(GetLootSlotType, slot), "number") == Enum.LootSlotType.Item then
            local _, _, _, _, _, locked = call(GetLootSlotInfo, slot)
            if addon.IsReadableValue(locked) and not locked then
                addItem(items, { kind = "loot", row = row, icon = row.Item, sourceId = slot }, call(GetLootSlotLink, slot))
            end
        end
    end)
end

local function collectRolls(items)
    watchFrame(GroupLootContainer, "roll")
    watchFrame(GamepadGroupLootRollFrame, "roll")
    watchScrollBox(GamepadGroupLootRollFrame and GamepadGroupLootRollFrame.ScrollBox)
    local active = read(call(GetActiveLootRollIDs), "table")
    local byId = {}
    for _, value in ipairs(active or {}) do
        local id = read(value, "number")
        if id then byId[id] = true end
    end
    for row in pairs(rollCards) do
        local id = shown(row) and read(row.rollID, "number")
        local remaining = id and read(call(GetLootRollTimeLeft, id), "number")
        local available = read(row.canNeed, "boolean") == true or read(row.canGreed, "boolean") == true
            or read(row.canTransmog, "boolean") == true
        if remaining and remaining > 0 and available and (not active or byId[id]) then
            local link = read(call(GetLootRollItemLink, id), "string")
            local itemId
            if not itemIdFromLink(link) then
                link, itemId = getInfoLink(call(C_TooltipInfo and C_TooltipInfo.GetLootRollItem, id))
            end
            addItem(items, { kind = "roll", row = row, icon = row.IconFrame, sourceId = id }, link, itemId)
        end
    end
end

local function collectAuctions(items)
    local panel = AuctionHouseFrame and AuctionHouseFrame.ItemBuyFrame
    watchFrame(panel, "auction")
    if not shown(panel) then return end
    local box = panel.ItemList and panel.ItemList.ScrollBox
    watchScrollBox(box)
    if not (box and box.ForEachFrame) then return end
    box:ForEachFrame(function(row)
        local data = shown(row) and read(row.rowData, "table")
        local id = data and read(data.auctionID, "number")
        if id and id > 0 and read(data.containsOwnerItem, "boolean") == false then
            addItem(items, { kind = "auction", row = row, sourceId = id }, data.itemLink)
        end
    end)
end

local function collectTrade(items)
    watchFrame(TradeFrame, "trade")
    if not shown(TradeFrame) then return end
    for index = 1, (read(TRADE_ENCHANT_SLOT, "number") or 7) - 1 do
        local row = _G["TradeRecipientItem" .. index .. "ItemButton"]
        if shown(row) then
            local link = call(GetTradeTargetItemLink, index)
            addItem(items, { kind = "trade", row = row, sourceId = index }, link)
        end
    end
end

local function collectMail(items)
    local panel = OpenMailFrame
    watchFrame(panel, "mail")
    local id = shown(panel) and InboxFrame and read(InboxFrame.openMailID, "number")
    if not id or id < 1 then return end
    for index, row in ipairs(panel.OpenMailAttachments or {}) do
        if shown(row) then
            local link = read(call(GetInboxItemLink, id, index), "string")
            local itemId
            if not itemIdFromLink(link) then
                link, itemId = getInfoLink(call(C_TooltipInfo and C_TooltipInfo.GetInboxItem, id, index))
            end
            addItem(items, { kind = "mail", row = row, sourceId = id .. ":" .. index }, link, itemId)
        end
    end
end

local function craftingForm()
    local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
    return page and page.SchematicForm
end

local function collectCrafting(items)
    local form = craftingForm()
    watchFrame(form, "crafting")
    if not (shown(form) and shown(form.OutputIcon) and C_TradeSkillUI and form.transaction) then return end
    local transaction = form.transaction
    local id = read(call(transaction.GetRecipeID, transaction), "number")
    local info = id and read(call(C_TradeSkillUI.GetRecipeInfo, id), "table")
    local schematic = read(form.recipeSchematic, "table")
    if not info or read(info.learned, "boolean") ~= true or not schematic
        or read(schematic.isRecraft, "boolean") == true or read(info.supportsQualities, "boolean") == true
        or read(schematic.hasCraftingOperationInfo, "boolean") == true or read(form.isInspection, "boolean") == true
        or read(call(C_TradeSkillUI.IsTradeSkillLinked), "boolean") == true then return end
    local reagents = read(call(transaction.CreateCraftingReagentInfoTbl, transaction), "table")
    local allocatedItem = call(transaction.GetAllocationItemGUID, transaction)
    if not reagents or not addon.IsReadableValue(allocatedItem) or allocatedItem then return end
    local link = getInfoLink(call(C_TradeSkillUI.GetRecipeOutputItemData, id, reagents))
    local itemId = itemIdFromLink(link)
    if itemId then
        addItem(items, { kind = "crafting", row = form.OutputIcon, sourceId = id }, link)
    end
end

local function storageLink(bag, slot)
    local api = C_Container and C_Container.GetContainerItemLink or GetContainerItemLink
    local ok, value = pcall(api, bag, slot)
    if ok and addon.IsReadableValue(value) then return read(value, "string"), true end
    return nil, false
end

local function storagePosition(row, kind)
    if kind == "bank" then
        return read(call(row.GetBankTabID, row), "number"), read(call(row.GetContainerSlotID, row), "number")
    end
    return read(call(row.GetBagID, row), "number"), read(call(row.GetID, row), "number")
end

local function managedPosition(row, state, details)
    local location = details and read(details.itemLocation, "table")
    local bag = location and read(location.bagID, "number")
    local slot = location and read(location.slotIndex, "number")
    -- Baganator drops itemLocation when the client temporarily rejects the
    -- GUID. The live category button is still parented to its bag index frame.
    if not state.ineligible then
        local physicalBag, physicalSlot
        if type(row.GetBagID) == "function" then physicalBag, physicalSlot = storagePosition(row, "bags")
        elseif state.live then
            local parent = call(row.GetParent, row)
            physicalBag, physicalSlot = parent and read(call(parent.GetID, parent), "number"), read(call(row.GetID, row), "number")
        end
        if physicalBag and physicalSlot and physicalSlot > 0 then
            if bag and slot and (bag ~= physicalBag or slot ~= physicalSlot) then return end
            return physicalBag, physicalSlot
        end
    end
    return bag, slot
end

local function samePlayerContext(first, second)
    if first == second then return true end
    if not first or not second or first.character ~= second.character or first.class ~= second.class
        or first.spec ~= second.spec or first.level ~= second.level or first.phase ~= second.phase
        or #first.specs ~= #second.specs then return false end
    for index, spec in ipairs(first.specs) do
        local other = second.specs[index]
        if spec.name ~= other.name or spec.role ~= other.role or spec.icon ~= other.icon then return false end
    end
    return true
end

highlights.SamePlayerContext = samePlayerContext

local function storageContextMatches(entry)
    local context = entry.context
    local owned = ui.currentOwned
    -- Ownership scans also replace snapshots after non-gear changes. Compare the
    -- already prepared fingerprint here; a bag redraw must never scan or score.
    return context ~= nil and context == storageContext and owned ~= nil
        and (context.owned == owned or context.key == owned.gearSnapshotKey)
        and samePlayerContext(context.player, addon:GetTooltipPlayerContext())
        and context.revision == (addon.ForeverScoring and addon.ForeverScoring.revision)
        and context.phaseIndex == addon:GetAvailabilityPhaseIndex(context.player.phase)
        and context.data == BigBiSListData.stat_rank
end

local function storageGUIDMatches(first, second)
    return not first or not second or first == second
end

local function liveGUIDMatches(expected, actual)
    if expected and ItemLocation and ItemLocation.CreateFromBagAndSlot and C_Item and C_Item.GetItemGUID then
        return expected == actual
    end
    return storageGUIDMatches(expected, actual)
end

local function storageBindingMatches(entry, bag, slot)
    if not bag or not slot or entry.sourceId ~= bag .. ":" .. slot then return false end
    if entry.kind == "bank" and (not ui.personalBankOpen or ui.pendingPersonalBankScan) then return false end
    if ui.ownershipUpdating then return false end
    local owned = ui.currentOwned
    if entry.kind == "bags" and owned and owned.carriedSlots then
        local copy = owned.carriedSlots[bag] and owned.carriedSlots[bag][slot]
        if not copy or copy.item_id ~= entry.itemId or not owned.locationReadability[entry.sourceId]
            or not rating:SameExactItemLink(entry.itemId, entry.link, copy.item_link)
            or not storageGUIDMatches(entry.guid, copy.guid) then return false end
    end
    return rating:SameExactItemLink(entry.itemId, entry.link, storageLink(bag, slot))
        and liveGUIDMatches(entry.guid, entry.guid and ui:GetStorageItemGUID(bag, slot))
end

local function watchStoragePanel(panel, kind)
    if not panel or not panel.HookScript or storagePanels[panel] then return end
    storagePanels[panel] = true
    local function refreshBindings()
        local bankType = Enum and Enum.BankType and Enum.BankType.Character
        local validPanel = kind ~= "bank" or (bankType ~= nil and call(panel.GetActiveBankType, panel) == bankType)
        for row, entry in pairs(offers) do
            if entry.kind == kind and entry.panel == panel and shown(row) then
                local bag, slot = storagePosition(row, kind)
                if not validPanel or not storageBindingMatches(entry, bag, slot) then
                    clearMark(row, true)
                end
            end
        end
        if validPanel and highlights.BindWarmStorage then
            highlights:BindWarmStorage(panel, kind)
            if kind ~= "bank" or not ui.pendingPersonalBankScan then return end
        end
        highlights:ScheduleRefresh(nil, true)
    end
    panel:HookScript("OnShow", refreshBindings)
    for _, method in ipairs({ "UpdateItems", "GenerateItemSlotsForSelectedTab", "RefreshAllItemsForSelectedTab" }) do
        if type(panel[method]) == "function" then
            hooksecurefunc(panel, method, refreshBindings)
        end
    end
    return true
end

local function collectStorage(items, settings, checkpoint)
    local bankTabs = {}
    local bindings = {}
    local bankType = Enum and Enum.BankType and Enum.BankType.Character
    if ui.personalBankOpen and bankType ~= nil and settings.bank ~= false then
        for _, tab in ipairs(read(call(C_Bank and C_Bank.FetchPurchasedBankTabIDs, bankType), "table") or {}) do
            if read(tab, "number") then bankTabs[tab] = true end
        end
    end
    local lastBag = ui:GetLastCarriedBagID()
    local function add(row, bag, slot, panel, expectedLink, widget, expectedGUID)
        if not shown(row) or not bag or not slot or slot < 1 then return end
        local kind = bankTabs[bag] and "bank" or (bag >= 0 and bag <= lastBag and "bags")
        if not kind or settings[kind] == false then return end
        if kind == "bank" and not ui.personalBankOpen then return end
        local link = storageLink(bag, slot)
        local id = itemIdFromLink(link)
        if not id or not rating:IsPotentialGear(id, link)
            or (expectedLink and not rating:SameExactItemLink(id, link, expectedLink)) then return end
        local guid = ui:GetStorageItemGUID(bag, slot)
        if not storageGUIDMatches(guid, expectedGUID) then return end
        addItem(items, { kind = kind, row = row, panel = panel, sourceId = bag .. ":" .. slot, bag = bag, slot = slot,
            guid = guid or expectedGUID, owned = true, widget = widget }, link)
    end
    if type(ContainerFrameUtil_EnumerateContainerFrames) == "function" then
        for _, panel in ContainerFrameUtil_EnumerateContainerFrames() do
            if watchStoragePanel(panel, "bags") and shown(panel) then highlights:BindWarmStorage(panel, "bags") end
            if settings.bags ~= false and shown(panel) and panel.EnumerateValidItems then
                for _, row in panel:EnumerateValidItems() do
                    local bag, slot = storagePosition(row, "bags")
                    bindings[#bindings + 1] = { row = row, bag = bag, slot = slot, panel = panel }
                end
            end
        end
    end
    local panel = BankFrame and BankFrame.BankPanel or BankPanel
    watchStoragePanel(panel, "bank")
    if ui.personalBankOpen and settings.bank ~= false and shown(panel) and bankType ~= nil
        and call(panel.GetActiveBankType, panel) == bankType and panel.EnumerateValidItems then
        for row in panel:EnumerateValidItems() do
            local bag, slot = storagePosition(row, "bank")
            bindings[#bindings + 1] = { row = row, bag = bag, slot = slot, panel = panel }
        end
    end
    local api = Baganator and Baganator.API
    local active = api and call(api.IsCornerWidgetActive, BAGANATOR_WIDGET_ID) ~= false
    for row, entry in pairs(baganatorItems) do
        entry.active = active
        if active and not entry.ineligible then
            local details = read(row.BGR, "table")
            local bag, slot = managedPosition(row, entry, details)
            if bag and slot and details and read(details.itemLink, "string") then
                bindings[#bindings + 1] = { row = row, bag = bag, slot = slot, widget = entry.widget,
                    link = read(details.itemLink, "string"), guid = read(details.guid, "string") }
            end
        end
    end
    for _, binding in ipairs(bindings) do
        checkpoint()
        add(binding.row, binding.bag, binding.slot, binding.panel, binding.link, binding.widget, binding.guid)
    end
end

local collectors = { vendor = collectVendor, loot = collectLoot, roll = collectRolls,
    auction = collectAuctions, trade = collectTrade, mail = collectMail, crafting = collectCrafting }

local function unresolved(result)
    return result and (result.status == "loading" or result.status == "unavailable")
end

local function assessmentReady(result)
    -- A missing character model is a qualification, not missing item facts.
    -- ReliableGain still excludes it from unconditional reward/equip advice.
    return result and not unresolved(result)
        and not unresolved(result.placement) and not unresolved(result.forecast)
end

local function upgradeStrength(result)
    return rating.GetUpgradeStrength and rating:GetUpgradeStrength(result)
end

local function strongestGain(result, storage)
    if not result or result.blocker or result.defenseWarning or (not storage and result.conditional) then return end
    local best, strength
    local function consider(swap)
        local action = swap.equipSwap or swap.equippedComparison or (not storage and swap)
        if not action or action.blocker or action.defenseWarning or (action.delta or 0) <= 0
            or (not storage and not rating:ReliableGain(action)) then return end
        -- Compare tiers, not points across purposes. Purpose order breaks ties.
        local grade = upgradeStrength(action) or 0
        if not best or grade > strength then best, strength = action, grade end
    end
    if result.purpose and result.purpose.id == "damage" then
        consider(result)
    elseif result.purposes and #result.purposes > 0 then
        for _, purpose in ipairs(result.purposes) do
            if purpose.result.defenseWarning then return end
            consider(purpose.result)
        end
    else
        consider(result)
    end
    return best
end

local function appendComparisonSignature(signature, assessment)
    local result = assessment.result
    local comparison = result.forecast or result
    local placement = result.placement
    signature[#signature + 1] = table.concat({ assessment.spec.name, tostring(comparison.delta),
        tostring(comparison.status), tostring(comparison.bank), tostring(comparison.equipNow),
        tostring(result.conditional or comparison.conditional), tostring(comparison.level),
        tostring(placement.status), tostring(placement.rank), tostring(placement.total),
        tostring(upgradeStrength(assessment.badgeAction or assessment.storageAction)) }, "\031")
    for _, replacement in ipairs(comparison.replacements or {}) do
        signature[#signature + 1] = replacement.name .. "\031" .. tostring(replacement.state)
    end
    for _, purpose in ipairs(comparison.purposes or {}) do
        local decision = purpose.result.equipSwap or purpose.result.equippedComparison or purpose.result
        signature[#signature + 1] = table.concat({purpose.id, tostring(purpose.delta), purpose.relation, purpose.confidence,
            tostring(upgradeStrength(decision))}, "/")
        for _, item in ipairs(purpose.baseline) do signature[#signature + 1] = item.key .. "/" .. tostring(item.state) end
    end
    for _, projection in ipairs(assessment.advisory or {}) do
        local projected = projection.result
        signature[#signature + 1] = table.concat({projection.id, tostring(projected.status), tostring(projected.delta),
            tostring(projected.conditional), projected.attackUncertainty or ""}, "/")
        for _, purpose in ipairs(projected.purposes or {}) do
            signature[#signature + 1] = table.concat({purpose.id, purpose.relation, tostring(purpose.delta), purpose.confidence}, "/")
            for _, item in ipairs(purpose.baseline) do signature[#signature + 1] = item.key .. "/" .. tostring(item.state) end
        end
        for _, item in ipairs(projected.replacements or {}) do signature[#signature + 1] = item.key .. "/" .. tostring(item.state) end
    end
end

local function rewardItem(batch, entry)
    local id = entry.itemId
    if not entry.link then
        if id and not (rating.loadedItems and rating.loadedItems[id]) then batch.pending[id] = true end
        return nil, false
    end
    local item = batch.items[entry.link]
    if not item then
        local candidate, status = rating:GetTooltipItem(id, entry.link)
        item = { candidate = candidate, status = status }
        batch.items[entry.link] = item
    end
    local candidate, status = item.candidate, item.status
    if status == "loading" or (candidate and candidate.status == "loading") then
        batch.pending[id] = true
        return nil, false
    end
    if not candidate then return nil, status == nil end
    if not candidate.facts then return nil, false end
    return candidate, true
end

local function awaitComparison(batch, comparison)
    for itemId in pairs(comparison and comparison.pending or {}) do batch.pending[itemId] = true end
end

-- Inventory reconciliation may rebuild equivalent context tables within one verified scope.
local function questHintContext(context)
    return table.concat({context.class, context.spec, context.phase, tostring(context.level),
        context.activeBuild and "build" or "reference"}, "/")
end

local function assess(batch, entry, evaluation)
    local candidate, exact = rewardItem(batch, entry)
    if not candidate then return nil, exact end
    local id, spec, context = entry.itemId, evaluation.spec, evaluation.context
    if entry.kind == "crafting" and rating:IsUnresolvedVariant(id, candidate.key) then return nil, false end
    if context.owned.variantUnknownItems and context.owned.variantUnknownItems[id] then return nil, false end
    local quest = entry.kind == "quest"
    local key = not quest and (spec.name .. "\031" .. entry.link)
    local cached = key and batch.swaps[key]
    if cached then return cached.assessment, cached.ready end
    local hints = quest and batch.questHints and batch.questHints[questHintContext(context)]
    local hintKey = entry.link .. "/" .. tostring(entry.quantity)
    local hint = hints and hints[hintKey]
    if hint and hint.facts == candidate.facts and not evaluation.guaranteed then
        return {spec = spec, result = hint.result, badgeAction = hint.badgeAction, futureBiS = hint.futureBiS}, true
    end

    local result = rating:CompareTooltipItem(context, candidate, false, nil, true,
        { live = true, lookahead = true, quantity = entry.quantity, quest = quest })
    local ready = assessmentReady(result)
    awaitComparison(batch, result)
    awaitComparison(batch, result.forecast)
    local assessment = { spec = spec, result = result, guaranteed = evaluation.guaranteed,
        badgeAction = strongestGain(result) }
    if quest then
        local slot = result.slot or result.placement.item and result.placement.item.slot
        if context.leveling and slot and addon.IsConfirmedGearBiS then
            local history = addon:GetRecommendationHistory(id, context.class, spec.name, "PR", slot, candidate.key)
            if addon:IsConfirmedGearBiS(history, "PR", id, candidate.key) then
                assessment.futureBiS = true
            end
        end
    else
        batch.swaps[key] = { assessment = assessment, ready = ready }
    end
    return assessment, ready
end

local function exactMark(mark, entry)
    local copy = {}
    for key, value in pairs(mark) do copy[key] = value end
    copy.entry = entry
    return copy
end

local function rankOffers(batch, entry)
    local primary, assessments = nil, {}
    for _, evaluation in ipairs(batch.contexts) do
        local assessment, ready = assess(batch, entry, evaluation)
        if assessment then
            assessments[#assessments + 1] = assessment
            if not primary and ready and assessment.badgeAction then primary = assessment end
        end
    end
    if primary then
        primary = exactMark(primary, entry)
        primary.assessments = assessments
        local signature = {}
        for _, assessment in ipairs(assessments) do appendComparisonSignature(signature, assessment) end
        entry.assessmentKey = table.concat(signature, "\030")
    end
    return primary
end

local function rankStorage(batch, entry, checkpoint)
    local candidate, exact = rewardItem(batch, entry)
    if not candidate then return nil, exact end
    local primary, ready, assessments, signature = nil, #batch.contexts > 0, {}, {}
    for _, evaluation in ipairs(batch.contexts) do
        checkpoint()
        local context, spec = evaluation.context, evaluation.spec
        local result = rating:GetStorageComparison(context, candidate, entry.sourceId, entry.guid)
        local resolved = assessmentReady(result)
        ready = ready and resolved
        if result then
            local assessment = { spec = spec, result = result }
            assessments[#assessments + 1] = assessment
            local _, futureLevel = rating:GetLevelingCue(result)
            local gain = strongestGain(result, true)
            assessment.storageAction = gain
            if resolved and (gain or futureLevel) then
                if not primary or (not primary.storageAction and gain) then primary = assessment end
            end
            appendComparisonSignature(signature, assessment)
        end
    end
    entry.assessments, entry.assessmentKey = assessments, table.concat(signature, "\030")
    return primary and exactMark(primary, entry), ready
end

local function rewardEvidence(result)
    if not result then return true end
    if result.threatAdvice then return true, true end
    if unresolved(result) or result.blocker or unresolved(result.placement) then return false, true end
    if result.conditional or result.buildUnavailable or result.defenseWarning then return false, true end
    local status = result.status or (result.placement and result.placement.status)
    if status == "incompatible" or status == "blocked" or status == "level" or status == "out_of_scope" then return true end
    if result.delta == nil and status ~= "best_owned" and status ~= "equipped" then return false, true end
    return true, (result.delta or 0) > 0
end

local function rankRewards(batch, rewards, evaluation, rows, baselineReady, decision, checkpoint, publish)
    local contests, contestOrder, projections = {}, {}, {}
    local ready, plausible = baselineReady, false
    local function consider(assessment, result, projection, label, id)
        local resolved, possible = rewardEvidence(result)
        ready, plausible = ready and resolved, plausible or possible
        if not resolved or not rating:ReliableGain(result) then return end
        local meaningful = projection and rating:RoundedGain(result.delta) >= .1 or rating:IsMeaningfulOwnedUpgrade(result)
        if not meaningful then return end
        local key = (projection or "current") .. "/" .. id
        local contest = contests[key]
        if not contest then
            contest = { label = label, current = projection == nil, gain = 0, winners = {} }
            contests[key], contestOrder[#contestOrder + 1] = contest, contest
        end
        if result.delta - contest.gain > 0.000001 then contest.gain, contest.winners = result.delta, {} end
        if math.abs(result.delta - contest.gain) <= 0.000001 then contest.winners[#contest.winners + 1] = assessment end
    end
    local function considerPurposes(assessment, result, projection, label)
        if result.purposes and #result.purposes > 0 then
            for _, purpose in ipairs(result.purposes) do
                local comparison = projection or (purpose.id == "short_fight" and purpose.id or nil)
                consider(assessment, purpose.result, comparison, label or purpose.label, purpose.id)
            end
        else
            consider(assessment, result, projection, label or result.purpose and result.purpose.label or "Damage", "overall")
        end
    end
    for _, entry in ipairs(rewards) do
        checkpoint()
        local assessment, resolved = assess(batch, entry, evaluation)
        local quantityReady = entry.quantity and entry.quantity >= 1 and entry.quantity % 1 == 0
        ready = ready and resolved and quantityReady
        if assessment then
            assessment.entry = entry
            rows[entry.row][#rows[entry.row] + 1] = assessment
            if not baselineReady or not quantityReady then
                assessment.result = setmetatable({ conditional = true }, { __index = assessment.result })
            elseif resolved then
                local _, futureLevel = rating:GetLevelingCue(assessment.result)
                assessment.show = assessment.badgeAction ~= nil or futureLevel ~= nil
                if assessment.show then publish(entry, assessment) end
            end
            if decision and baselineReady and quantityReady then
                local result, firstEquip = assessment.result, assessment.result.forecast
                if firstEquip then
                    considerPurposes(assessment, firstEquip, "equip/" .. firstEquip.level, "Level " .. firstEquip.level)
                else
                    considerPurposes(assessment, result)
                end
            end
            if evaluation.projectionContext then projections[#projections + 1] = assessment end
        end
    end
    -- Current comparisons can paint while the complete set is still being projected.
    for _, assessment in ipairs(projections) do
        checkpoint()
        local entry = assessment.entry
        local candidate = rewardItem(batch, entry)
        assessment.advisory = rating:GetAdvisoryComparisons(evaluation.projectionContext, candidate,
            {live = true, quest = true, extraCopy = true, quantity = entry.quantity, rewards = evaluation.rewards})
        local quantity = entry.quantity
        local comparable = decision and baselineReady and quantity and quantity >= 1 and quantity % 1 == 0
        for _, projection in ipairs(assessment.advisory or {}) do
            awaitComparison(batch, projection.result)
            if comparable then
                considerPurposes(assessment, projection.result, projection.id, projection.label)
            end
        end
    end
    if not decision then return end
    decision.ready, decision.plausible = decision.ready and ready, decision.plausible or plausible
    if not ready then return end
    for _, contest in ipairs(contestOrder) do
        local winner = #contest.winners == 1 and contest.winners[1]
        if winner then
            if decision.winner and decision.winner.entry ~= winner.entry then decision.conflict = true end
            decision.winner = decision.winner or winner
            if contest.current then decision.current = decision.current or winner end
            winner.bestPurposes = winner.bestPurposes or {}
            winner.wonLabels = winner.wonLabels or {}
            if not winner.wonLabels[contest.label] then
                winner.bestPurposes[#winner.bestPurposes + 1] = contest.label
                winner.wonLabels[contest.label] = true
            end
        else
            decision.conflict = true
        end
    end
end

local function highestSellValue(batch, entries)
    local best, complete = nil, true
    for _, entry in ipairs(entries) do
        local getter = C_Item and C_Item.GetItemInfo or GetItemInfo
        local price = read(select(11, call(getter, entry.link)), "number")
        if not price or not entry.quantity or entry.quantity < 1 or entry.quantity % 1 ~= 0 then
            if not price and entry.itemId then batch.pending[entry.itemId] = true end
            complete = false
        else
            local value = price * entry.quantity
            if value > 0 and (not best or value > best.sellValue) then best = {entry = entry, sellValue = value} end
        end
    end
    if complete then return best end
end

local function recordMark(mark, visualKey, immediate)
    local entry, result = mark.entry, mark.result
    local row = entry.row
    local previous = marks[row]
    local redraw = entry.widget and not immediate and (not previous or previous.visualKey ~= visualKey)
    local placement = result and result.placement or {}
    local textKey = table.concat({ visualKey, tostring(mark.sellValue), tostring(mark.bestChoice),
        tostring(result and result.delta), tostring(result and result.bank), tostring(placement.rank), tostring(placement.total),
        tostring(placement.score_percent), tostring(placement.placement_color), mark.spec and mark.spec.name or "" }, "\031")
    textKey = textKey .. (entry.assessmentKey or "")
    if not previous or previous.textKey ~= textKey then highlights.tooltipDirty = true end
    mark.visualKey, mark.textKey = visualKey, textKey
    marks[row] = mark
    if redraw then redrawCorners() end
    local progress = entry.kind == "quest" and highlights.questProgress
    if progress and (not previous or previous.entry.sourceId ~= entry.sourceId or previous.entry.link ~= entry.link
        or previous.visualKey ~= visualKey) then
        progress.badgesDrawn = (progress.badgesDrawn or 0) + 1
    end
end

local function recordVisible(row, badge)
    local mark, progress = marks[row], highlights.adviceProgress
    if not mark or not progress or not shown(badge) then return end
    local entry = mark.entry
    if badge.publishedSource == entry.sourceId and badge.publishedLink == entry.link and badge.publishedGUID == entry.guid
        and badge.publishedVisual == mark.visualKey and badge.publishedContext == entry.context then return end
    badge.publishedSource, badge.publishedLink, badge.publishedGUID = entry.sourceId, entry.link, entry.guid
    badge.publishedVisual, badge.publishedContext = mark.visualKey, entry.context
    progress.badgesDrawn = (progress.badgesDrawn or 0) + 1
    progress.visiblePublications = progress.badgesDrawn
    progress.firstVisibleMs = progress.firstVisibleMs or (GetTime() - progress.queued) * 1000
    progress.lastVisibleMs = (GetTime() - progress.queued) * 1000
end

local function newStorageBadge(row)
    local badge = CreateFrame("Frame", nil, row)
    badge:EnableMouse(false)
    badge:SetSize(BADGE_SIZE, BADGE_SIZE)
    badge.background = badge:CreateTexture(nil, "BACKGROUND")
    badge.background:SetAllPoints()
    badge.icon = badge:CreateTexture(nil, "ARTWORK")
    badge.icon:SetSize(BADGE_ICON_SIZE, BADGE_ICON_SIZE)
    badge.icon:SetPoint("BOTTOMLEFT")
    badge.cue = badge:CreateTexture(nil, "OVERLAY")
    badge.cue:SetSize(11, 11)
    badge.cue:SetPoint("LEFT", badge, "LEFT", 1, 0)
    badge.bis = badge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    badge.bis:SetAllPoints()
    badge.bis:SetJustifyH("CENTER")
    badge.bis:SetJustifyV("MIDDLE")
    badge.bis:SetText("BiS")
    badge.bis:SetTextColor(unpack(widgets.Theme.bisGold))
    badge.border = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local edge = badge:CreateTexture(nil, "OVERLAY")
        if side == "TOP" or side == "BOTTOM" then
            edge:SetPoint(side .. "LEFT")
            edge:SetPoint(side .. "RIGHT")
            edge:SetHeight(1)
        else
            edge:SetPoint("TOP" .. side)
            edge:SetPoint("BOTTOM" .. side)
            edge:SetWidth(1)
        end
        badge.border[#badge.border + 1] = edge
    end
    badge:Hide()
    return badge
end

local function displayStorage(mark, r, g, b, immediate, futureLevel)
    local entry, result = mark.entry, mark.result
    local badge = overlays[entry.row]
    if not badge then
        badge = newStorageBadge(entry.row)
        badge:SetPoint("TOPRIGHT", entry.row, "TOPRIGHT", -1, -1)
        badge:SetFrameLevel((entry.row:GetFrameLevel() or 0) + 3)
        overlays[entry.row] = badge
    end
    local bis = result.bis == true
    local icon = mark.spec and mark.spec.icon
    local visualKey = table.concat({ entry.kind, entry.sourceId, tostring(icon), tostring(bis), r, g, b, futureLevel or "" }, "\031")
    if badge.visualKey == visualKey then
        if not badge.managed then badge:Show() end
        recordMark(mark, visualKey, immediate)
        if not badge.managed then recordVisible(entry.row, badge) end
        return
    end
    badge.visualKey = visualKey
    badge:SetSize(BADGE_SIZE, BADGE_SIZE)
    badge.icon:ClearAllPoints()
    badge.icon:SetPoint("BOTTOMLEFT", badge, "BOTTOMLEFT")
    badge.icon:SetVertexColor(1, 1, 1)
    if futureLevel then widgets:SetIcon(badge.icon, "clock")
    elseif icon then
        badge.icon:SetTexture(icon)
        badge.icon:SetTexCoord(0, 1, 0, 1)
        badge.icon.iconKey = nil
    else widgets:SetIcon(badge.icon, "upgradeArrow") end
    badge.icon:Show()
    badge.cue:Hide()
    badge.bis:Hide()
    badge.background:SetColorTexture(r, g, b, 1)
    for _, edge in ipairs(badge.border) do edge:SetColorTexture(r, g, b, 1) end
    if not badge.managed then badge:Show() end
    recordMark(mark, visualKey, immediate)
    if not badge.managed then recordVisible(entry.row, badge) end
end

local function newOverlay(row)
    local overlay = CreateFrame("Frame", nil, row)
    overlay:EnableMouse(false)
    overlay:SetSize(BADGE_SIZE, BADGE_SIZE)
    local corner = CreateFrame("Frame", nil, overlay)
    corner:EnableMouse(false)
    corner:SetAllPoints(overlay)
    corner.background = corner:CreateTexture(nil, "BACKGROUND")
    corner.background:SetAllPoints()
    corner.background:SetColorTexture(0.05, 0.05, 0.06, 0.88)
    corner.accent = corner:CreateTexture(nil, "OVERLAY")
    corner.accent:SetPoint("BOTTOMLEFT")
    corner.accent:SetPoint("BOTTOMRIGHT")
    corner.accent:SetHeight(2)
    corner.symbol = corner:CreateTexture(nil, "ARTWORK")
    corner.symbol:SetSize(BADGE_ICON_SIZE, BADGE_ICON_SIZE)
    corner.symbol:SetPoint("BOTTOMLEFT")
    corner.arrow = corner:CreateTexture(nil, "OVERLAY")
    corner.arrow:SetAllPoints(corner.symbol)
    widgets:SetIcon(corner.arrow, "upgradeArrow")
    corner.cue = corner:CreateTexture(nil, "OVERLAY")
    corner.cue:SetSize(11, 11)
    corner.cue:SetPoint("RIGHT", corner, "LEFT", 1, 0)
    corner.level = corner:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    corner.level:SetPoint("CENTER")
    overlay.corner = corner

    overlay.glow = overlay:CreateTexture(nil, "ARTWORK")
    overlay.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    overlay.glow:SetDesaturated(true)
    overlay.glow:SetBlendMode("ADD")
    overlay.glow:SetSize(29, 29)
    overlay.glow:SetPoint("CENTER", corner)
    overlay.bis = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    overlay.bis:SetPoint("TOPLEFT", corner, "BOTTOMLEFT", 0, -1)
    overlay.bis:SetText("BiS")
    overlay.bis:SetTextColor(unpack(widgets.Theme.bisGold))
    overlay.edges = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local edge = overlay:CreateTexture(nil, "OVERLAY")
        if side == "TOP" or side == "BOTTOM" then
            local y = side == "TOP" and -1 or 1
            edge:SetPoint(side .. "LEFT", 1, y)
            edge:SetPoint(side .. "RIGHT", -1, y)
            edge:SetHeight(1)
        else
            local x = side == "LEFT" and 1 or -1
            edge:SetPoint("TOP" .. side, x, -1)
            edge:SetPoint("BOTTOM" .. side, x, 1)
            edge:SetWidth(1)
        end
        overlay.edges[#overlay.edges + 1] = edge
    end
    overlay:Hide()
    return overlay
end

local function prepareAppearance(mark)
    if mark.appearance then return mark.appearance end
    local result = mark.result
    local _, futureLevel = rating:GetLevelingCue(result)
    local r, g, b = unpack(NEUTRAL)
    if mark.sellValue then
        r, g, b = .05, .05, .06
    elseif result and not futureLevel then
        r, g, b = widgets:ComparisonColor(mark.storageAction or mark.badgeAction, "gain")
    end
    local appearance = {r = r, g = g, b = b, futureLevel = futureLevel}
    mark.appearance = appearance
    return appearance
end

local function display(mark, animate, immediate)
    local entry, result = mark.entry, mark.result
    local row, spec = entry.row, mark.spec
    local appearance = prepareAppearance(mark)
    local r, g, b, futureLevel = appearance.r, appearance.g, appearance.b, appearance.futureLevel
    local bis = result and result.bis == true and (entry.kind ~= "quest" or mark.bestChoice)
    if entry.owned then displayStorage(mark, r, g, b, immediate, futureLevel); return end
    local overlay = overlays[row]
    if not overlay then overlay = newOverlay(row); overlays[row] = overlay end
    overlay:SetFrameLevel((row:GetFrameLevel() or 0) + 3)
    local corner = overlay.corner
    overlay:ClearAllPoints()
    overlay:SetPoint("TOPRIGHT", entry.icon or row, "TOPRIGHT", -1, -1)
    corner.background:SetColorTexture(r, g, b, 1)
    corner.accent:Hide()
    overlay.glow:Hide()
    overlay.bis:Hide()
    for _, edge in ipairs(overlay.edges) do edge:Hide() end

    local icon = not futureLevel and (mark.sellValue and GOLD_COIN or spec and spec.icon) or nil
    local showsUpgrade = not futureLevel and rating:ReliableGain(result) ~= nil
    local visualKey = table.concat({ entry.kind, entry.sourceId, entry.link, tostring(icon), tostring(bis),
        r, g, b, tostring(showsUpgrade), tostring(animate), futureLevel or "" }, "\031")
    local wasShown = overlay:IsShown()
    overlay:Show()
    if overlay.visualKey ~= visualKey or not wasShown then
        overlay.visualKey = visualKey
        corner.level:Hide()
        corner.cue:Hide()
        corner.arrow:Hide()
        corner.symbol:SetVertexColor(1, 1, 1)
        if futureLevel then widgets:SetIcon(corner.symbol, "clock")
        elseif icon then
            corner.symbol:SetTexture(icon)
            corner.symbol:SetTexCoord(0, 1, 0, 1)
            corner.symbol.iconKey = nil
        else widgets:SetIcon(corner.symbol, "upgradeArrow") end
        corner.symbol:Show()
    end
    recordMark(mark, visualKey)
end

local function checkpoint()
    if rating.work and coroutine.running() == rating.work.thread then
        rating.work.checkpoint()
        return
    end
    highlights.steps = highlights.steps + 1
    if highlights.generation ~= highlights.workerGeneration
        or (debugprofilestop and debugprofilestop() >= highlights.deadline)
        or (not debugprofilestop and highlights.steps >= 64) then
        coroutine.yield()
    end
end

function highlights:GetCheckpoint()
    if self.worker and coroutine.running() == self.worker then return checkpoint end
end

local function newBatch(player, owned, batch)
    batch = batch or { contexts = {}, items = {}, swaps = {}, pending = {} }
    if player and player.spec then
        for _, spec in ipairs(player.specs) do
            if spec.role == "active" or spec.role == "dual" then
                local context = rating:GetContext(player.class, spec.name, player.phase, player.level, owned)
                if context then
                    batch.contexts[#batch.contexts + 1] = { spec = spec, context = context }
                    for id in pairs(context.pending) do batch.pending[id] = true end
                else
                    batch.missingContext = true
                end
            end
        end
    end
    return batch
end

local function selectStorageContext(owned, player)
    local key = rating:GetGearSnapshotKey(owned)
    local revision = addon.ForeverScoring and addon.ForeverScoring.revision
    local phaseIndex = addon:GetAvailabilityPhaseIndex(player.phase)
    local data = BigBiSListData.stat_rank
    checkpoint()
    local current = storageContext
    if not current or current.key ~= key or not samePlayerContext(current.player, player) or current.revision ~= revision
        or current.phaseIndex ~= phaseIndex or current.data ~= data then
        storageCache = {}
        current = { key = key, player = player, revision = revision, phaseIndex = phaseIndex,
            data = data, pending = {} }
        storageContext = current
        for row, entry in pairs(offers) do
            if entry.owned then clearMark(row, true) end
        end
    end
    current.owned = owned
    return current
end

local function liveStorageEntry(entry, settings)
    local row, kind = entry.row, entry.kind
    if settings[kind] == false or not shown(row) then return false end
    local bag, slot
    if entry.widget then
        local state = baganatorItems[row]
        local details = read(row.BGR, "table")
        if not state or not state.active or not details or not rating:SameExactItemLink(entry.itemId, entry.link, read(details.itemLink, "string"))
            or not storageGUIDMatches(entry.guid, read(details.guid, "string")) then return false end
        bag, slot = managedPosition(row, state, details)
        local api = Baganator and Baganator.API
        if not api or call(api.IsCornerWidgetActive, BAGANATOR_WIDGET_ID) == false then return false end
    else
        if kind == "bank" then
            local bankType = Enum and Enum.BankType and Enum.BankType.Character
            if not bankType or call(entry.panel.GetActiveBankType, entry.panel) ~= bankType then return false end
        end
        bag, slot = storagePosition(row, kind)
    end
    return storageBindingMatches(entry, bag, slot)
end

local function cachedStorage(entry)
    local cached = storageCache[entry.sourceId]
    if cached and cached.kind == entry.kind and rating:SameExactItemLink(entry.itemId, cached.link, entry.link)
        and storageGUIDMatches(cached.guid, entry.guid) then return cached end
end

local function publishStorage(entry, mark, animate)
    local row = entry.row
    local previous = offers[row]
    if not previous or previous.assessmentKey ~= entry.assessmentKey
        or previous.sourceId ~= entry.sourceId or previous.link ~= entry.link then highlights.tooltipDirty = true end
    if marks[row] and not mark then clearMark(row, true) end
    offers[row] = entry
    if mark then display(mark, animate) end
end

local readQuest, sameQuest
local function portableMark(mark)
    if not mark or mark.sellValue then return end
    local result = mark.result or {}
    return {spec = mark.spec, appearance = prepareAppearance(mark), bestChoice = mark.bestChoice,
        result = {bis = result.bis, delta = result.delta, status = result.status, bank = result.bank,
            conditional = result.conditional, defenseWarning = result.defenseWarning, placement = {
                status = result.placement and result.placement.status, rank = result.placement and result.placement.rank,
                total = result.placement and result.placement.total}}}
end

local function warmSettings()
    local profile = addon:GetAccountDB().profile
    return rating:SavedInputKey(profile.tooltips, profile.gearHighlights.bags, profile.gearHighlights.bank)
end

local function adviceCurrent(warm)
    return warm and highlights.warm == warm and ui.currentOwned == warm.owned and not ui.ownershipUpdating
        and samePlayerContext(warm.player, addon:GetTooltipPlayerContext()) and warm.revision == addon.ForeverScoring.revision
        and warm.quest == ui.questRevision and warm.access == ui.currentAccess
end

local function bindSource(row, state, source)
    local old = state.source
    if old == source then return end
    if old and visibleSources[old] then
        visibleSources[old][row] = nil
        if not next(visibleSources[old]) then visibleSources[old] = nil end
    end
    state.source = source
    if source then
        visibleSources[source] = visibleSources[source] or {}
        visibleSources[source][row] = state
    end
end

local function bindResult(row, state, cached, immediate)
    if not storageContextMatches(cached) then return end
    local entry = exactMark(cached, nil)
    entry.row, entry.panel, entry.widget = row, state.panel, state.widget
    local settings = addon:GetAccountDB().profile.gearHighlights
    if not liveStorageEntry(entry, settings) then return end
    if cached.mark then
        offers[row] = entry
        display(exactMark(cached.mark, entry), false, immediate)
    else
        clearMark(row, true, immediate)
        offers[row] = entry
    end
    return cached.mark ~= nil
end

local function verdictReady(entry, mark, context)
    local prior = storageCache[entry.sourceId]
    entry.context, entry.mark, entry.ready = context, mark, true
    storageCache[entry.sourceId] = entry
    local progress = highlights.adviceProgress
    if progress and prior ~= entry then
        progress.verdictsReady = (progress.verdictsReady or 0) + 1
        progress.lastVerdictMs = (GetTime() - progress.queued) * 1000
        if mark then progress.firstBadgeVerdictMs = progress.firstBadgeVerdictMs or progress.lastVerdictMs end
    end
    for row, state in pairs(visibleSources[entry.sourceId] or {}) do
        bindResult(row, state, entry, false)
    end
end

local retryVisible
local function retryButton(row, state)
    pendingButtons[row] = state
    if not highlights.retryScheduled then
        highlights.retryScheduled = true
        C_Timer.After(0.20, function()
            local pending = pendingButtons
            pendingButtons, highlights.retryScheduled = {}, nil
            local function recover(step)
                for button, binding in pairs(pending) do
                    if step then step() end
                    if shown(button) then retryVisible(button, binding) else bindSource(button, binding, nil) end
                end
            end
            if BigBiSListData.guide_index then
                rating:QueueWork(0, recover, function() return true end)
            else
                recover()
            end
        end)
    end
end

-- The callback can run before either Syndicator or the client has a location.
-- Read current physical facts again after every suspension, including recovery.
local function bindButton(row, state, details, immediate)
    local managed = state.widget ~= nil
    local bag, slot, expected, expectedGUID
    if managed then
        if details ~= row.BGR then return end
        details = read(details, "table")
        state.details = details
        bag, slot = managedPosition(row, state, details)
        expected = details and read(details.itemLink, "string")
        expectedGUID = details and read(details.guid, "string")
    else bag, slot = storagePosition(row, state.kind) end
    local source = bag and slot and slot > 0 and bag .. ":" .. slot
    -- A pending corner pass can repeat every frame. Its physical identity
    -- will be checked again when a verdict exists, before any paint.
    if immediate and managed and source and state.awaiting == source and not storageCache[source]
        and expected and state.expected == expected and state.expectedGUID == expectedGUID and ui.currentOwned == state.owned then
        return nil
    end
    state.awaiting, state.owned = nil, nil
    local link, linkReadable
    if source then link, linkReadable = storageLink(bag, slot) end
    local id = itemIdFromLink(link)
    local guid = id and ui:GetStorageItemGUID(bag, slot)
    local kind = state.kind or (bag and bag >= 0 and bag <= ui:GetLastCarriedBagID() and "bags" or "bank")
    local enabled = addon:GetAccountDB().profile.gearHighlights[kind] ~= false
    local changed = source ~= state.source or link ~= state.link or guid ~= state.guid
    state.bag, state.slot, state.guid, state.link = bag, slot, guid, link
    bindSource(row, state, source)
    if state.ineligible or (state.kind or source) and not enabled or source and kind == "bank" and not ui.personalBankOpen
        or id and not rating:IsPotentialGear(id, link) then
        clearMark(row, true, immediate)
        pendingButtons[row] = nil
        return false
    end
    if not source or not id or managed and (not rating:SameExactItemLink(id, link, expected)
        or not liveGUIDMatches(expectedGUID, guid)) then
        clearMark(row, true, immediate)
        -- When only BGR's link is missing, a fresh widget pass lets its
        -- owner fetch the exact link after native data becomes readable.
        if managed and id and not expected and details and read(details.itemID, "number") == id
            and (state.recoverySource ~= source or state.recoveryLink ~= link) then
            state.recoverySource, state.recoveryLink = source, link
            redrawCorners()
        end
        if source and linkReadable and not id and not expected and not (details and read(details.itemID, "number")) then
            local getter = C_Container and C_Container.GetContainerItemID or GetContainerItemID
            local ok, value = pcall(getter, bag, slot)
            if ok and addon.IsReadableValue(value) and value == nil then pendingButtons[row] = nil; return false end
        end
        retryButton(row, state)
        return
    end
    local owned = ui.currentOwned
    local copies = kind == "bags" and owned and owned.carriedSlots
    if copies then
        local copy = copies[bag] and copies[bag][slot]
        if not copy or copy.item_id ~= id or not owned.locationReadability[source]
            or not rating:SameExactItemLink(id, copy.item_link, link) or not storageGUIDMatches(copy.guid, guid)
            or guid and not copy.guid and C_Item and C_Item.GetItemGUID then
            clearMark(row, true, immediate)
            ui:QueueOwnershipCheck("visible bag slot", slot, bag)
            retryButton(row, state)
            return
        end
    end
    pendingButtons[row], state.recoverySource, state.recoveryLink = nil, nil, nil
    local cached = storageCache[source]
    if cached and cached.kind == kind and rating:SameExactItemLink(id, cached.link, link) and storageGUIDMatches(cached.guid, guid or expectedGUID) then
        if cached.waiting and not cached.mark then return nil end
        local painted = bindResult(row, state, cached, immediate)
        if painted ~= nil then return painted end
    end
    local warm = highlights.warm
    if adviceCurrent(warm) and warm.positions and warm.positions[source] and warm.job then
        warm.job.priority = -1
    end
    if changed or marks[row] then
        clearMark(row, true, immediate)
        highlights:ScheduleRefresh(nil, true)
    end
    state.awaiting, state.expected, state.expectedGUID, state.owned = source, expected, expectedGUID, owned
    return nil
end

retryVisible = function(row, state)
    return bindButton(row, state, state.widget and row.BGR, false)
end

function highlights:GetWarmTooltip(id, link, owner, info, offer)
    if not link or ui.ownershipUpdating then return end
    local warm = self.warm
    if offer and offer.kind == "quest" then
        local request = self.questRequest
        if request and request.owned == ui.currentOwned and samePlayerContext(request.player, addon:GetTooltipPlayerContext())
            and request.revision == addon.ForeverScoring.revision and request.settings == warmSettings()
            and offer.tooltip and request.bindings[offer.row] == offer and sameQuest(request, readQuest()) then
            return offer.tooltip
        end
        return
    end
    if not adviceCurrent(warm) or warm.settings ~= warmSettings() then return end
    local getter, args = info and read(info.getterName, "string"), info and read(info.getterArgs, "table")
    local sourceId
    if offer and offer.owned and getter == "GetBagItem" and args then
        local bag, slot = read(args[1], "number"), read(args[2], "number")
        if not bag or not slot or offer.sourceId ~= bag .. ":" .. slot then return end
    end
    if getter == "GetInventoryItem" and args and read(args[1], "string") == "player" then
        local slot = read(args[2], "number")
        if slot then sourceId = "equipment:" .. slot end
    elseif offer and offer.owned then sourceId = offer.sourceId
    elseif getter == "GetBagItem" and args and read(args[1], "number") and read(args[2], "number") then
        sourceId = args[1] .. ":" .. args[2]
    elseif owner and baganatorItems[owner] then
        local state = baganatorItems[owner]
        if state.active and state.bag and state.slot and state.details == owner.BGR then sourceId = state.source end
    end
    local entry = sourceId and warm.entries[sourceId]
    if not entry or not entry.tooltip then
        if sourceId and warm.positions and warm.positions[sourceId] then
            warm.nextSource = sourceId
            if warm.job then warm.job.priority = 0 end
        end
        return
    end
    if not rating:SameExactItemLink(id, link, entry.link) then return end
    if entry.kind == "bank" and (not ui.personalBankOpen or ui.pendingPersonalBankScan) then return end
    if entry.kind == "equipment" then
        if not rating:SameExactItemLink(id, link, call(GetInventoryItemLink, "player", entry.slot)) then return end
    elseif not storageBindingMatches(entry, entry.bag, entry.slot) then return end
    if entry.tooltip and not entry.firstHover and warm.progress then
        entry.firstHover = true
        warm.progress.firstHovers = warm.progress.firstHovers + 1
    end
    return entry.tooltip
end

function highlights:BindWarmStorage(panel, kind)
    if not panel.EnumerateValidItems or not shown(panel)
        or kind == "bank" and (ui.pendingPersonalBankScan or not ui.personalBankOpen) then return end
    local settings = addon:GetAccountDB().profile.gearHighlights
    if settings[kind] == false then return end
    if kind == "bank" and panel.GetActiveBankType then
        local personal = Enum and Enum.BankType and Enum.BankType.Character
        if not personal or read(call(panel.GetActiveBankType, panel), "number") ~= personal then return end
    end
    local function bind(row)
        if shown(row) then
            local state = nativeItems[row]
            if not state then
                state = {kind = kind, panel = panel}
                nativeItems[row] = state
                row:HookScript("OnHide", function() bindSource(row, state, nil); pendingButtons[row] = nil end)
                row:HookScript("OnShow", function() retryVisible(row, state) end)
            end
            state.panel = panel
            bindButton(row, state, nil, true)
        end
    end
    if kind == "bank" then
        for row in panel:EnumerateValidItems() do bind(row) end
    else
        for _, row in panel:EnumerateValidItems() do bind(row) end
    end
end

local function prepareQuestHints(warm, checkpoint, batch, requestedId)
    local guide = BigBiSListData.guide_index
    local hints = guide and guide.quests
    if not hints then return end
    local pending = {}
    warm.questHints = warm.questHints or {}
    warm.questLoads = warm.questLoads or {}
    local function prepare(id)
        checkpoint()
        for _, key in ipairs(hints[id] or {}) do
            local itemId = tonumber(key:match("^%d+"))
            if itemId and not rating:GetPublishedFacts(key) then pending[itemId] = true end
        end
        local getItem = C_TooltipInfo and C_TooltipInfo.GetQuestLogItem
        if not getItem then return end
        local missing = false
        local saved = rating:HasSavedRewardSet(warm.scope, id)
        for _, group in ipairs({"choice", "reward"}) do
            local countFn = group == "choice" and GetNumQuestLogChoices or GetNumQuestLogRewards
            local count = read(call(countFn, id), "number")
            if not count then missing = true end
            for index = 1, count or 0 do
                checkpoint()
                local data = read(call(getItem, group, index, id), "table")
                local link = data and read(data.hyperlink, "string")
                local itemId = itemIdFromLink(link)
                if itemId and saved then
                    local candidate, status = rating:GetTooltipItem(itemId, link)
                    if status == "loading" or candidate and candidate.status == "loading" then pending[itemId] = true end
                elseif itemId then
                    -- Quantities read later from the panel must match this hint before reuse.
                    local entry = {kind = "quest", itemId = itemId, link = link, quantity = 1}
                    for _, evaluation in ipairs(batch.contexts) do
                        local context = group == "choice" and rating:WithCharacterBuild(evaluation.context, true)
                            or evaluation.context
                        local contextKey = questHintContext(context)
                        local choices = warm.questHints[contextKey] or {}
                        warm.questHints[contextKey] = choices
                        local hintKey = link .. "/1"
                        if not choices[hintKey] then
                            local assessment, ready = assess(batch, entry, {context = context, spec = evaluation.spec})
                            if ready and assessment then
                                local candidate = batch.items[link].candidate
                                choices[hintKey] = {facts = candidate.facts, result = assessment.result,
                                    badgeAction = assessment.badgeAction, futureBiS = assessment.futureBiS}
                            end
                        end
                    end
                else missing = true end
            end
        end
        if missing and not warm.questLoads[id] and C_QuestLog and C_QuestLog.RequestLoadQuestByID then
            warm.questLoads[id] = true
            call(C_QuestLog.RequestLoadQuestByID, id)
        end
    end
    for _, id in ipairs(ui.activeQuestIds or {}) do
        if not requestedId or id == requestedId then prepare(id) end
    end
    for id in pairs(batch.pending) do pending[id] = true end
    ui:QueueStatLoads(pending)
end

local function trackAdviceSlot(inputs, candidate)
    if not inputs or not candidate or not candidate.facts then return end
    local slot = candidate.facts.slot
    if not slot then return end
    inputs.slots = inputs.slots or {}
    inputs.slots[slot] = true
    if slot == "Main Hand" or slot == "Off Hand" or slot == "One Hand" or slot == "Two Hand" then
        for _, weapon in ipairs({"Main Hand", "Off Hand", "One Hand", "Two Hand"}) do inputs.slots[weapon] = true end
    end
    for _, item in pairs(rating.catalog and rating.catalog.observed or {}) do
        if inputs.slots[item.slot] and item.statLink and item.nativeFacts then rating:TrackSavedNative({}, item.statLink, item.nativeFacts) end
    end
end

function highlights:WarmOwnedAdvice(owned)
    if not BigBiSListData.guide_index or not ui.workspacePlan or not owned or ui.ownershipUpdating then return end
    local player = addon:GetTooltipPlayerContext()
    if not player or not player.spec then return end
    local settings = warmSettings()
    if adviceCurrent(self.warm) and self.warm.settings == settings then return end
    local warm = {owned = owned, player = player, revision = addon.ForeverScoring.revision,
        quest = ui.questRevision, access = ui.currentAccess, entries = {}, settings = settings}
    warm.progress = {queued = GetTime(), verified = 0, completed = 0, unavailable = 0, firstHovers = 0,
        verdictsReady = 0, redrawRequests = 0, visiblePublications = 0}
    self.warm, self.adviceProgress = warm, warm.progress
    local function current() return adviceCurrent(warm) end
    local function firstReady()
        self.firstAdviceReadyMs = self.firstAdviceReadyMs or (GetTime() - (ui.workspaceStartedAt or warm.progress.queued)) * 1000
        warm.progress.firstReadyMs = self.firstAdviceReadyMs
    end
    local function build(checkpoint)
        warm.progress.dispatchWaitMs = (GetTime() - warm.progress.queued) * 1000
        warm.progress.clientWaitMs, self.adviceWaitMs = self.adviceWaitMs or 0, nil
        local scope = rating:AdviceScope(owned, player)
        warm.scope = scope
        local inventory = rating.snapshot == owned and rating.inventory
        if not scope and inventory and next(inventory.pending or {}) then
            warm.waiting = {}
            for id in pairs(inventory.pending) do
                local state = ui.statLoadStates and ui.statLoadStates[id]
                if not (state and state.exhausted) then warm.waiting[id] = true end
            end
            if next(warm.waiting) then
                warm.progress.waitingSince = GetTime()
                ui:QueueStatLoads(warm.waiting)
                if next(visibleSources) then highlights:ScheduleRefresh(nil, true) end
                return
            end
            warm.waiting = nil
        end
        local context = selectStorageContext(owned, player)
        local batch = newBatch(player, owned)
        local roster = {}
        for _, definition in ipairs(addon:GetEquipmentSlotDefinitions()) do
            local copy = owned.equippedSlots[definition.key]
            if copy and copy.slotId and copy.item_link then
                roster[#roster + 1] = {kind = "equipment", owned = true, equippedKey = definition.key, slot = copy.slotId,
                    sourceId = "equipment:" .. copy.slotId, itemId = copy.item_id, link = copy.item_link, guid = copy.guid}
            end
        end
        for _, copy in ipairs(owned.gearCopies or {}) do
            checkpoint()
            local bag, slot
            if copy.sourceId then bag, slot = copy.sourceId:match("^(-?%d+):(%d+)$") end
            if bag and copy.item_link and rating:IsPotentialGear(copy.item_id, copy.item_link) then
                roster[#roster + 1] = {kind = copy.state == "bank" and "bank" or "bags", owned = true,
                    sourceId = copy.sourceId, bag = tonumber(bag), slot = tonumber(slot), itemId = copy.item_id,
                    link = copy.item_link, guid = copy.guid}
            end
        end
        warm.progress.expected = #roster
        ui:CountPerformance("adviceExpected", #roster)
        warm.positions = {}
        for index, entry in ipairs(roster) do warm.positions[entry.sourceId] = index end
        local function resolve(entry)
            local key = rating:SavedInputKey(entry.kind, entry.sourceId, entry.link, entry.guid)
            local saved = rating:ReadAdvice(owned, scope, key, current, checkpoint)
            local mark, ready, inputs
            batch.pending = {}
            if saved and type(saved.tooltip) == "table" then
                entry.tooltip, entry.assessmentKey, mark, ready = saved.tooltip, saved.assessmentKey, saved.mark, true
                entry.unavailable = saved.unavailable
                if current() then
                    warm.entries[entry.sourceId] = entry
                    if entry.kind ~= "equipment" then verdictReady(entry, mark, context) end
                end
            else
                inputs = rating:BeginSavedInputCollection()
                trackAdviceSlot(inputs, rating:GetTooltipItem(entry.itemId, entry.link))
                if rating.inventory then rating:TrackSavedInventory(rating.inventory) end
                if entry.kind ~= "equipment" then
                    local cached = cachedStorage(entry)
                    if cached and cached.context == context and cached.ready then
                        entry.assessmentKey, entry.assessments = cached.assessmentKey, cached.assessments
                        mark, ready = cached.mark and exactMark(cached.mark, entry), true
                    else mark, ready = rankStorage(batch, entry, checkpoint) end
                    if ready and current() then
                        warm.entries[entry.sourceId] = entry
                        verdictReady(entry, mark, context)
                        if mark then firstReady() end
                    end
                else ready = true end
            end
            return {key = key, inputs = inputs, mark = mark, ready = ready, pending = batch.pending}
        end
        -- Visible verdicts go first. Defer their richer hover models so one
        -- tooltip forecast cannot hold the remaining visible badges behind it.
        local prepared = {}
        for _, entry in ipairs(roster) do
            if visibleSources[entry.sourceId] then
                warm.job.priority = -1
                checkpoint()
                prepared[entry] = resolve(entry)
            end
        end
        warm.job.priority = 2
        prepareQuestHints(warm, checkpoint, batch)
        for index = 1, #roster do
            checkpoint()
            local promoted = warm.nextSource and warm.positions[warm.nextSource]
            if not promoted then
                for candidate = index, #roster do
                    if visibleSources[roster[candidate].sourceId] and not prepared[roster[candidate]] then promoted = candidate; break end
                end
            end
            if promoted and promoted ~= index then
                roster[index], roster[promoted] = roster[promoted], roster[index]
                warm.positions[roster[promoted].sourceId] = promoted
            end
            local entry = roster[index]
            warm.positions[entry.sourceId], warm.nextSource = nil, nil
            warm.job.priority = promoted and -1 or 2
            local result = prepared[entry] or resolve(entry)
            local key, inputs, mark, ready = result.key, result.inputs, result.mark, result.ready
            batch.pending = result.pending
            if inputs then
                warm.job.savedInputs, warm.job.savedInventory = inputs, nil
                entry.tooltip = addon:PrepareAdviceTooltip(entry, mark, nil, checkpoint, function(model)
                    if current() then
                        entry.tooltip, entry.context = model, context
                        if not entry.unavailable then firstReady() end
                        warm.entries[entry.sourceId] = entry
                        addon:ScheduleItemTooltipRefresh(entry.itemId)
                    end
                end)
            end
            if not current() then return end
            if ready then warm.progress.verified = warm.progress.verified + 1 end
            entry.context = context
            warm.entries[entry.sourceId] = entry
            if entry.kind ~= "equipment" and ready then
                entry.mark = mark
                storageCache[entry.sourceId] = entry
            end
            if entry.tooltip and (ready or entry.unavailable) and not next(batch.pending) then
                if entry.unavailable then warm.progress.unavailable = warm.progress.unavailable + 1
                else warm.progress.completed = warm.progress.completed + 1 end
                if not entry.unavailable then firstReady() end
                ui:CountPerformance("adviceReady")
                if inputs then
                    rating:SaveAdvice(owned, scope, key, {tooltip = entry.tooltip, assessmentKey = entry.assessmentKey,
                        mark = ready and portableMark(mark) or nil, unavailable = entry.unavailable}, inputs, current, checkpoint)
                end
            else
                warm.progress.unavailable = warm.progress.unavailable + 1
                ui:CountPerformance("adviceUnavailable")
            end
            if entry.tooltip then addon:ScheduleItemTooltipRefresh(entry.itemId) end
            ui:QueueStatLoads(batch.pending)
        end
        warm.positions, warm.settled = nil, true
    end
    warm.job = rating:QueueWork(2, build, current, nil, false, function(job)
        warm.progress.cpuMs = job.cpuMs
        warm.progress.state = warm.waiting and "waiting for client" or job.state == "completed" and
            (warm.progress.unavailable > 0 and "settled with unavailable inputs" or "complete") or job.state
    end)
    warm.job.adviceBackground = true
end

local function evaluateQuest(request, batch, publish, checkpoint)
    local questCounts, results = request.counts, {}
    local rewards = {choice = {}, reward = {}}
    for _, entry in ipairs(request.entries) do
        local group = rewards[entry.group]
        group[#group + 1] = entry
    end
    local guaranteed, selected = {}, false
    local fixedReady = questCounts.completeRewards and (questCounts.reward == nil or questCounts.reward == #rewards.reward)
    for _, entry in ipairs(rewards.reward) do
        local candidate, ready = rewardItem(batch, entry)
        if candidate and candidate.facts.level and entry.quantity and entry.quantity >= 1 and entry.quantity % 1 == 0 then
            guaranteed[#guaranteed + 1] = { candidate = candidate, quantity = entry.quantity }
        elseif candidate or not ready then
            fixedReady = false
        end
    end
    local rows = {}
    local decision = {ready = fixedReady and batch and #batch.contexts > 0 and not batch.missingContext
        and questCounts.completeChoices and (questCounts.choice == nil or questCounts.choice == #rewards.choice)}
    for _, kind in ipairs({ "reward", "choice" }) do
        table.sort(rewards[kind], function(a, b) return a.order < b.order end)
        for _, entry in ipairs(rewards[kind]) do
            rows[entry.row] = {}
            selected = selected or entry.selected
        end
    end
    if next(rows) then
        for _, evaluation in ipairs(batch.contexts) do
            rankRewards(batch, rewards.reward, evaluation, rows, true, nil, checkpoint, publish)
            local build = rating:WithCharacterBuild(evaluation.context, true)
            local hasGuaranteed = #guaranteed > 0
            local choice = { spec = evaluation.spec, context = rating:WithGuaranteedRewards(build, guaranteed),
                guaranteed = hasGuaranteed, projectionContext = evaluation.context, rewards = hasGuaranteed and guaranteed or nil }
            rankRewards(batch, rewards.choice, choice, rows, fixedReady, decision, checkpoint, publish)
        end
        local best = decision.ready and not decision.conflict and #rewards.choice > 1 and decision.current
        for _, kind in ipairs({ "reward", "choice" }) do
            for _, entry in ipairs(rewards[kind]) do
                entry.assessments = rows[entry.row]
                local primary
                local signature = {}
                for _, assessment in ipairs(entry.assessments) do
                    if assessment.show and (not primary or assessment.badgeAction and not primary.badgeAction) then
                        primary = assessment
                    end
                    assessment.bestChoice = best == assessment or nil
                    if best or not decision.ready or #rewards.choice < 2 then assessment.bestPurposes = nil end
                    assessment.wonLabels = nil
                    appendComparisonSignature(signature, assessment)
                    signature[#signature + 1] = table.concat({
                        tostring(assessment.bestChoice), table.concat(assessment.bestPurposes or {}, ","), tostring(assessment.futureBiS),
                        tostring(assessment.guaranteed), tostring(entry.turnIn)}, "\031")
                end
                entry.assessmentKey = table.concat(signature, "\030")
                local previous = offers[entry.row]
                if not previous or previous.assessmentKey ~= entry.assessmentKey then highlights.tooltipDirty = true end
                if primary then
                    local mark = exactMark(primary, entry)
                    mark.assessments, mark.bestChoice = entry.assessments, best and best.entry == entry or nil
                    mark.outline = not selected and mark.bestChoice
                    results[entry.row] = mark
                end
            end
        end
        local rosterReady = fixedReady and not batch.missingContext and #batch.contexts > 0
            and questCounts.completeChoices and questCounts.choice == #rewards.choice
            and questCounts.reward == #rewards.reward
        for _, entry in ipairs(request.entries) do
            rosterReady = rosterReady and entry.link and entry.quantity and entry.quantity >= 1
                and entry.quantity % 1 == 0
        end
        -- A qualified verdict can settle without a universal Best reward or a vendor coin.
        request.gearSettled = rosterReady and not next(batch.pending)
        request.saleEligible = decision.ready and not decision.plausible and #rewards.choice > 1
        if request.saleEligible then
            local sale = highestSellValue(batch, rewards.choice)
            if sale then sale.outline = not selected; results[sale.entry.row] = sale end
        end
    end
    return results
end

-- The native panel can recycle the same button objects for a different quest.
readQuest = function(withPrices)
    local entries = {}
    local counts = collectQuest(entries)
    if not counts or #entries == 0 then return end
    local bindings, fields = {}, {}
    for _, entry in ipairs(entries) do
        bindings[entry.row] = entry
        local price = withPrices and entry.link and read(select(11, call(C_Item and C_Item.GetItemInfo or GetItemInfo, entry.link)), "number")
        fields[#fields + 1] = tostring(entry.selected) .. "/" .. tostring(price)
    end
    return {entries = entries, counts = counts, bindings = bindings, facts = table.concat(fields, "/")}
end

local function sameQuestPanel(first, second)
    if not first or not second then return false end
    local a, b = first.counts, second.counts
    return a.panel == b.panel and a.log == b.log and a.questId == b.questId
end

local function sameReward(entry, match)
    return match and match.sourceId == entry.sourceId and match.itemId == entry.itemId and match.icon == entry.icon
        and match.link == entry.link and match.quantity == entry.quantity and match.turnIn == entry.turnIn
end

sameQuest = function(first, second)
    if not sameQuestPanel(first, second) then return false end
    local a, b = first.counts, second.counts
    if a.choice ~= b.choice or a.reward ~= b.reward or a.completeChoices ~= b.completeChoices
        or a.completeRewards ~= b.completeRewards or #first.entries ~= #second.entries then return false end
    for _, entry in ipairs(first.entries) do
        if not sameReward(entry, second.bindings[entry.row]) then return false end
    end
    return true
end

local function keepQuestMarks(previous, snapshot)
    local fixedReady = previous.counts.reward == snapshot.counts.reward
        and previous.counts.completeRewards == snapshot.counts.completeRewards
    for _, entry in ipairs(previous.entries) do
        if entry.group == "reward" and not sameReward(entry, snapshot.bindings[entry.row]) then fixedReady = false end
    end
    for row, entry in pairs(offers) do
        if entry.kind == "quest" then
            local mark = marks[row]
            if not sameReward(entry, snapshot.bindings[row]) or entry.group == "choice" and not fixedReady
                or mark and (mark.bestChoice or mark.sellValue) then clearMark(row, true) end
        end
    end
end

function highlights:ClearQuestRequest()
    local request = self.questRequest
    self.questRequest = nil
    if request and request.job then request.job:Cancel() end
    clearKind("quest", true)
    if self.tooltipDirty then
        self.tooltipDirty = nil
        addon:ScheduleItemTooltipRefresh()
    end
end

function highlights:QuestItemReady(itemId, statsChanged)
    local request = self.questRequest
    if not request then return end
    local relevant = request.pending[itemId] or statsChanged and request.owned and request.owned[itemId]
    if statsChanged and not relevant then
        for _, entry in ipairs(request.entries) do
            if entry.itemId == itemId then relevant = true; break end
        end
    end
    if relevant then
        if request.job then request.refreshAfter = true
        else self:ScheduleQuestRefresh(false, itemId) end
    end
end

function highlights:ScheduleQuestRefresh(ownershipChanged, itemId)
    if not self.eventFrame then return end
    local settings = addon:GetAccountDB().profile.gearHighlights
    local snapshot = settings.quest ~= false and readQuest(true)
    local previous = self.questRequest
    if not snapshot then
        if previous then self:ClearQuestRequest() end
        return
    end
    snapshot.player = addon:GetTooltipPlayerContext()
    local scorer = addon.ForeverScoring
    snapshot.talents, snapshot.defense = scorer and scorer.talentSignature, ui.defenseSignature
    local sameContext = not ownershipChanged and sameQuestPanel(previous, snapshot)
        and samePlayerContext(previous.player, snapshot.player) and previous.talents == snapshot.talents
        and previous.defense == snapshot.defense and (not previous.owned or previous.owned == ui.currentOwned)
    if sameContext then
        if sameQuest(previous, snapshot) then
            if previous.facts == snapshot.facts and not itemId then return end
        else keepQuestMarks(previous, snapshot) end
    else self:ClearQuestRequest() end
    self.questRequest = snapshot
    if sameContext and previous.job then previous.job:Cancel() end
    snapshot.pending = {}
    local now = GetTime()
    local earlier = sameContext and previous.progress
    local clientWaitMs = earlier and earlier.clientWaitMs or 0
    if earlier and earlier.waitingSince then clientWaitMs = clientWaitMs + 1000 * (now - earlier.waitingSince) end
    local progress = {queued = now, verified = 0, completed = 0, published = 0, clientWaitMs = clientWaitMs}
    snapshot.progress = progress
    if snapshot.counts.completeChoices and snapshot.counts.completeRewards and snapshot.counts.choice and snapshot.counts.reward then
        progress.expected = snapshot.counts.choice + snapshot.counts.reward
    end
    self.questProgress = progress
    local function current()
        return self.questRequest == snapshot and samePlayerContext(snapshot.player, addon:GetTooltipPlayerContext())
            and snapshot.talents == (scorer and scorer.talentSignature) and snapshot.defense == ui.defenseSignature
            and addon:GetAccountDB().profile.gearHighlights.quest ~= false
    end
    local verifiedFrame, verifiedRevision
    local function publishable(complete)
        if not current() then return false end
        local live = readQuest(complete)
        if not sameQuest(snapshot, live) or complete and snapshot.facts ~= live.facts then
            self:ScheduleQuestRefresh()
            return false
        end
        if snapshot.owned ~= ui.currentOwned or ui.ownershipUpdating then return false end
        local frame = GetTime and GetTime()
        if frame and verifiedFrame == frame and verifiedRevision == ui.ownershipCheckRevision then return true end
        if not ui:CanPublishOwned(snapshot.owned) then return false end
        verifiedFrame, verifiedRevision = frame, ui.ownershipCheckRevision
        return true
    end
    local function build(checkpoint)
        progress.dispatchWaitMs = (GetTime() - progress.queued) * 1000
        local batch = {contexts = {}, items = {}, swaps = {}, pending = snapshot.pending}
        for _, entry in ipairs(snapshot.entries) do
            checkpoint()
            local _, ready = rewardItem(batch, entry)
            if ready then progress.verified = progress.verified + 1 end
        end
        ui:QueueStatLoads(batch.pending)
        local owned = snapshot.player and snapshot.player.spec and ui:GetOwnedSnapshot()
        snapshot.owned = owned
        local tracked = rating.ReadAdvice and BigBiSListData.guide_index and snapshot.counts.questId
        local scope, key, inputs
        if tracked then
            scope = rating:AdviceScope(owned, snapshot.player)
            snapshot.revision, snapshot.settings = scorer.revision, warmSettings()
            local roster = {}
            for _, entry in ipairs(snapshot.entries) do
                if not entry.link or not entry.quantity then scope = nil; break end
                roster[entry.sourceId] = {entry.group, entry.order, entry.link, entry.quantity, entry.turnIn}
            end
            key = rating:SavedInputKey("quest", snapshot.counts.questId, snapshot.counts.choice, snapshot.counts.reward, roster)
            local saved = rating:ReadAdvice(owned, scope, key, current, checkpoint)
            local complete = saved and type(saved.rows) == "table"
            for _, entry in ipairs(snapshot.entries) do
                local row = complete and saved.rows[entry.sourceId]
                if type(row) ~= "table" or row.mark and type(row.mark.appearance) ~= "table"
                    or row.tooltip ~= false and type(row.tooltip) ~= "table" then complete = false; break end
            end
            if complete then
                snapshot.gearSettled, snapshot.saleEligible = true, saved.saleEligible
                local results, choices, selected = {}, {}, false
                for _, entry in ipairs(snapshot.entries) do
                    local row = saved.rows[entry.sourceId]
                    entry.tooltip, entry.assessmentKey = row.tooltip, row.assessmentKey
                    if row.mark then results[entry.row] = exactMark(row.mark, entry) end
                    if entry.group == "choice" then choices[#choices + 1] = entry end
                    selected = selected or entry.selected
                end
                for _, mark in pairs(results) do mark.outline = not selected and mark.bestChoice end
                if saved.saleEligible then
                    table.sort(choices, function(a, b) return a.order < b.order end)
                    local sale = highestSellValue(batch, choices)
                    if sale then sale.outline = not selected; results[sale.entry.row] = sale end
                end
                ui:QueueStatLoads(batch.pending)
                return results
            end
            inputs = rating:BeginSavedInputCollection()
            for _, item in pairs(batch.items) do trackAdviceSlot(inputs, item.candidate) end
        end
        newBatch(snapshot.player, owned, batch)
        if scope and adviceCurrent(self.warm) and self.warm.scope == scope then batch.questHints = self.warm.questHints end
        local published = {}
        local function publish(entry, assessment)
            local prior = published[entry.row]
            if prior and (prior.badgeAction or not assessment.badgeAction) then return end
            if not publishable() then return end
            if not prior then progress.published = progress.published + 1 end
            progress.firstPublicationMs = progress.firstPublicationMs or (GetTime() - progress.queued) * 1000
            published[entry.row] = assessment
            local mark = exactMark(assessment, entry)
            mark.assessments = {assessment}
            if entry.link then offers[entry.row] = entry end
            display(mark, settings.animate ~= false)
        end
        local results = evaluateQuest(snapshot, batch, publish, checkpoint)
        if inputs and snapshot.gearSettled then
            snapshot.finishAdvice = function(step)
                local rows = {}
                -- Continue tracking the dependencies of the same reward set in this worker.
                rating.work.savedInputs = inputs
                for _, entry in ipairs(snapshot.entries) do
                    step()
                    local mark = results[entry.row]
                    entry.tooltip = addon:PrepareAdviceTooltip(entry, mark and not mark.sellValue and mark, nil, step)
                    if not entry.tooltip and batch.items[entry.link] and batch.items[entry.link].candidate then return end
                    rows[entry.sourceId] = {tooltip = entry.tooltip or false, mark = portableMark(mark),
                        assessmentKey = entry.assessmentKey}
                end
                if current() and publishable(true) then
                    rating:SaveAdvice(owned, scope, key, {rows = rows, saleEligible = snapshot.saleEligible, questId = snapshot.counts.questId},
                        inputs, function() return current() and snapshot.owned == ui.currentOwned and not ui.ownershipUpdating
                            and snapshot.revision == scorer.revision and snapshot.settings == warmSettings()
                            and sameQuest(snapshot, readQuest()) end, step)
                    addon:ScheduleItemTooltipRefresh()
                end
            end
        end
        ui:QueueStatLoads(batch.pending)
        return results
    end
    snapshot.job = rating:QueueWork(-1, function(step)
        local results = build(step)
        progress.readyAt = GetTime()
        return results
    end, current, function(results)
        if not publishable(true) then return end
        progress.publicationDelayMs = (GetTime() - progress.readyAt) * 1000
        progress.published = 0
        for _, entry in ipairs(snapshot.entries) do
            local row = entry.row
            if entry.link then progress.published = progress.published + 1 end
            if snapshot.gearSettled or entry.assessments and #entry.assessments > 0 and not snapshot.pending[entry.itemId] then
                progress.completed = progress.completed + 1
            end
            if not results[row] and marks[row] then clearMark(row, true) end
            if entry.link then offers[row] = entry end
            if results[row] then display(results[row], settings.animate ~= false) end
        end
        if snapshot.finishAdvice then
            rating:QueueWork(0, snapshot.finishAdvice, current)
            snapshot.finishAdvice = nil
        end
        if self.tooltipDirty then
            self.tooltipDirty = nil
            addon:ScheduleItemTooltipRefresh()
        end
    end, false, function(job)
        if self.questRequest ~= snapshot then return end
        progress.cpuMs = job.cpuMs
        if job.state ~= "completed" then progress.state = job.state
        elseif next(snapshot.pending) or not progress.expected or progress.expected ~= #snapshot.entries then
            progress.state, progress.waitingSince = "waiting for client", GetTime()
        else progress.state = snapshot.gearSettled and "complete" or "settled with unavailable inputs" end
        snapshot.job = nil
        if job.state == "cancelled" then self:ScheduleQuestRefresh()
        elseif snapshot.refreshAfter then self:ScheduleQuestRefresh(false, true) end
    end)
end

local function refresh()
    local scan = ui.pendingPersonalBankScan
    if scan then
        local scanned = ui.personalBankOpen and ui:ScanBankItems()
        checkpoint()
        ui.pendingPersonalBankScan = nil
        if scanned then
            addon:RefreshUI("ownership", "personal-bank-scan")
            checkpoint()
        end
    end
    local settings = addon:GetAccountDB().profile.gearHighlights
    local items, storage, results, currentOffers = {}, {}, {}, {}
    for _, setting in ipairs(highlights.settings) do
        local kind = setting[1]
        local collect = collectors[kind]
        if collect and settings[kind] ~= false then collect(items) end
    end
    collectStorage(storage, settings, checkpoint)
    if #items > 0 or #storage > 0 then
        local player = addon:GetTooltipPlayerContext()
        local owned = player and player.spec and ui:GetOwnedSnapshot()
        local batch
        if owned and #storage > 0 then
            local context = selectStorageContext(owned, player)
            for _, entry in ipairs(storage) do
                checkpoint()
                entry.context = context
                local cached = cachedStorage(entry)
                local mark, ready
                if cached then
                    entry.assessments, entry.assessmentKey = cached.assessments, cached.assessmentKey
                    if cached.mark then mark = exactMark(cached.mark, entry) end
                elseif not adviceCurrent(highlights.warm) or highlights.warm.settled or highlights.warm.waiting then
                    batch = batch or newBatch(player, owned)
                    mark, ready = rankStorage(batch, entry, checkpoint)
                end
                if (cached or ready ~= nil) and storageContextMatches(entry) and liveStorageEntry(entry, settings) then
                    if not cached then
                        if mark then prepareAppearance(mark) end
                        entry.mark, entry.ready = mark, ready
                        entry.waiting = not ready and next(batch.pending) ~= nil
                        storageCache[entry.sourceId] = entry
                        if not ready then context.unavailable = true end
                    end
                    currentOffers[entry.row] = entry
                    publishStorage(entry, mark, settings.animate ~= false)
                end
            end
        end
        if #items > 0 then batch = batch or newBatch(player, owned) end
        for _, entry in ipairs(items) do
            checkpoint()
            if entry.link then
                local previous = offers[entry.row]
                if not previous or previous.link ~= entry.link or previous.sourceId ~= entry.sourceId
                    or previous.kind ~= entry.kind then highlights.tooltipDirty = true end
                currentOffers[entry.row] = entry
            end
            local mark = rankOffers(batch, entry)
            if mark then entry.assessments, results[entry.row] = mark.assessments, mark end
        end
        if batch then
            highlights.pendingItems = batch.pending
            if #storage > 0 and storageContext and storageContext.owned == owned then
                for id in pairs(batch.pending) do storageContext.pending[id] = true end
            end
            ui:QueueStatLoads(batch.pending)
        end
    else
        highlights.pendingItems = nil
    end
    for row, entry in pairs(offers) do
        if not currentOffers[row] and entry.kind == "bags" and not entry.widget and not shown(row)
            and settings.bags ~= false and storageContextMatches(entry) then
            -- The parent hides its badge. Keep the binding for a synchronous reopen.
            currentOffers[row] = entry
        elseif entry.owned and not currentOffers[row] and storageContextMatches(entry) and liveStorageEntry(entry, settings) then
            currentOffers[row] = entry
        elseif entry.kind ~= "quest" and (not currentOffers[row] or (not entry.owned and marks[row] and not results[row])) then
            clearMark(row, true)
        end
    end
    for row, entry in pairs(currentOffers) do
        if not entry.owned and shown(row) then offers[row] = entry end
    end
    for row, mark in pairs(results) do
        if shown(row) then display(mark, settings.animate ~= false) end
    end
    for tooltip, work in pairs(tooltipJobs) do
        checkpoint()
        work()
        if tooltipJobs[tooltip] == work then tooltipJobs[tooltip] = nil end
    end
    if highlights.tooltipDirty then
        highlights.tooltipDirty = nil
        addon:ScheduleItemTooltipRefresh()
    end
end

local function step()
    local self = highlights
    self.queued = nil
    if not self.worker or self.workerGeneration ~= self.generation then
        self.worker = coroutine.create(refresh)
        self.workerGeneration = self.generation
        self.requested = nil
    end
    self.steps = 0
    self.deadline = debugprofilestop and debugprofilestop() + 4
    local ok, err = coroutine.resume(self.worker)
    if not ok or coroutine.status(self.worker) == "dead" then self.worker = nil end
    if not ok then geterrorhandler()(err) end
    if self.worker or self.requested then
        self.queued = true
        C_Timer.After(0, step)
    end
end

function highlights:ScheduleRefresh(restart, skipQuest)
    if not skipQuest then self:ScheduleQuestRefresh() end
    if restart then self.generation = (self.generation or 0) + 1 end
    if not self.eventFrame then return end
    self.requested = true
    if BigBiSListData.guide_index and rating.QueueWork then
        local generation = self.generation
        if self.packedWork and self.packedGeneration == generation then return end
        self.packedGeneration = generation
        self.packedWork = rating:QueueWork(3, function()
            self.requested = nil
            self.worker, self.workerGeneration = coroutine.running(), generation
            refresh()
        end, function() return self.generation == generation end, function()
            self.packedWork, self.worker = nil, nil
            if self.requested then self:ScheduleRefresh() end
        end, false, function(job)
            if self.packedWork == job then self.packedWork, self.worker = nil, nil end
        end)
        return
    end
    if self.queued or self:GetCheckpoint() then return end
    self.queued = true
    C_Timer.After(0, step)
end

function highlights:OwnershipChanged()
    self:ScheduleQuestRefresh(true)
    self:ScheduleRefresh(true, true)
end

function highlights:ResumeOwnedAdvice(itemId)
    local warm = self.warm
    if not (warm and warm.waiting and warm.waiting[itemId]) then return end
    local state = ui.statLoadStates and ui.statLoadStates[itemId]
    if not state or not (state.ready or state.exhausted) then return end
    warm.waiting[itemId] = nil
    if next(warm.waiting) then return end
    self.adviceWaitMs = (GetTime() - warm.progress.waitingSince) * 1000
    if rating.snapshot == warm.owned then rating.inventory, rating.contexts = nil, nil end
    self.warm = nil
    self:WarmOwnedAdvice(ui.currentOwned)
    return true
end

function highlights:InvalidateStorage(itemId, statsChanged)
    local resumed = itemId and self:ResumeOwnedAdvice(itemId)
    if not resumed then self.warm = nil end
    self:WarmOwnedAdvice(ui.currentOwned)
    storageCache = {}
    storageContext = nil
    if itemId then
        self:QuestItemReady(itemId, statsChanged)
        self:ScheduleRefresh(true, true)
    else self:OwnershipChanged() end
end

function highlights:ShouldDeferStorageTooltip(owner, getter)
    if BigBiSListData.guide_index then return false end
    if not self.eventFrame or (ui.currentOwned and not self.worker and not self.queued) then return false end
    return getter == "GetBagItem" or (owner and (baganatorItems[owner]
        or type(owner.GetBagID) == "function" or type(owner.GetBankTabID) == "function"))
end

function highlights:IsStorageTooltipCurrent(owner, itemId, link, getter, args)
    local bag, slot
    local state = owner and baganatorItems[owner]
    if state then
        local details = shown(owner) and read(owner.BGR, "table")
        if not details or not rating:SameExactItemLink(itemId, link, read(details.itemLink, "string")) then return false end
        bag, slot = managedPosition(owner, state, details)
        if not bag or not slot or not liveGUIDMatches(read(details.guid, "string"), ui:GetStorageItemGUID(bag, slot)) then return false end
    elseif owner and type(owner.GetBagID) == "function" then
        if not shown(owner) then return false end
        bag, slot = storagePosition(owner, "bags")
    elseif owner and type(owner.GetBankTabID) == "function" then
        if not shown(owner) or not ui.personalBankOpen then return false end
        bag, slot = storagePosition(owner, "bank")
    elseif getter == "GetBagItem" and read(args, "table") then
        bag, slot = read(args[1], "number"), read(args[2], "number")
    end
    return not bag or not slot or rating:SameExactItemLink(itemId, link, storageLink(bag, slot))
end

function highlights:QueueStorageTooltip(tooltip, work)
    tooltipJobs[tooltip] = work
    self:ScheduleRefresh()
end

function highlights:GetTooltipOffer(owner, itemId, link)
    while owner do
        local entry = offers[owner]
        if entry and shown(owner) and entry.itemId == itemId and link then
            if entry.owned then
                if rating:SameExactItemLink(itemId, link, entry.link) then
                    local settings = addon:GetAccountDB().profile.gearHighlights
                    if storageContextMatches(entry) and liveStorageEntry(entry, settings) then return entry, marks[owner] end
                    self:ScheduleRefresh()
                end
            elseif rating:SameExactItemLink(itemId, link, entry.link) then
                return entry, marks[owner]
            end
        end
        owner = call(owner.GetParent, owner)
    end
end

local function hookGlobal(name, callback)
    if not hooked[name] and type(_G[name]) == "function" then
        hooksecurefunc(name, function(...) return runTimed("acquisition panel update", callback, ...) end)
        hooked[name] = true
    end
end

local function onUpdated(kind)
    return function()
        clearKind(kind)
        highlights:ScheduleRefresh()
    end
end

local function migrateBaganatorCorner()
    -- Baganator applies each widget's default corner once per profile.
    local settings = addon:GetAccountDB().profile.gearHighlights
    local config = read(BAGANATOR_CONFIG, "table")
    local profiles = config and read(config.Profiles, "table")
    if settings.baganatorCornerVersion == 1 or not profiles then return end
    for _, profile in pairs(profiles) do
        local left = read(profile.icon_top_left_corner_array, "table") or {}
        local moved = false
        for index = #left, 1, -1 do
            if left[index] == BAGANATOR_WIDGET_ID then
                table.remove(left, index)
                moved = true
            end
        end
        if moved then
            local right = read(profile.icon_top_right_corner_array, "table") or {}
            for index = #right, 1, -1 do
                if right[index] == BAGANATOR_WIDGET_ID then table.remove(right, index) end
            end
            table.insert(right, 1, BAGANATOR_WIDGET_ID)
            profile.icon_top_right_corner_array = right
        end
    end
    settings.baganatorCornerVersion = 1
end

local function hookBaganator()
    local api = Baganator and Baganator.API
    local attempts = highlights.baganatorRegistrationAttempts or 0
    if hooked.baganator or attempts >= 2 or not api or type(api.RegisterCornerWidget) ~= "function" then return end
    highlights.baganatorRegistrationAttempts = attempts + 1
    local function update(widget, details)
        local row = widget.itemButton
        local state = baganatorItems[row]
        if not state or state.widget ~= widget then return false end
        state.active = true
        return bindButton(row, state, details, true)
    end
    local function initialize(row)
        local widget = newStorageBadge(row)
        widget.itemButton = row
        widget.managed = true
        overlays[row] = widget
        local state = {widget = widget, active = true}
        for _, name in ipairs({"BaganatorClassicLiveContainerItemButtonMixin", "BaganatorRetailLiveContainerItemButtonMixin"}) do
            if _G[name] and row.SetItemDetails == _G[name].SetItemDetails then state.live = true end
        end
        for _, name in ipairs({"BaganatorClassicCachedItemButtonMixin", "BaganatorRetailCachedItemButtonMixin",
                "BaganatorClassicLiveGuildItemButtonMixin", "BaganatorRetailLiveGuildItemButtonMixin"}) do
            if _G[name] and row.SetItemDetails == _G[name].SetItemDetails then state.ineligible = true end
        end
        baganatorItems[row] = state
        widget:HookScript("OnShow", function() recordVisible(row, widget) end)
        row:HookScript("OnHide", function()
            clearMark(row, false, true)
            state.awaiting, state.owned, state.details = nil, nil, nil
            pendingButtons[row] = nil
            bindSource(row, state, nil)
        end)
        row:HookScript("OnShow", function()
            C_Timer.After(0, function()
                if shown(row) and not marks[row] then retryVisible(row, state) end
            end)
        end)
        -- Live category layouts call SetID after rebinding a pooled location,
        -- including their fast path that skips all corner callbacks.
        if type(row.SetID) == "function" then
            pcall(hooksecurefunc, row, "SetID", function()
                if not shown(row) then return end
                local details = read(row.BGR, "table")
                local location = details and read(details.itemLocation, "table")
                if not location or state.bag ~= read(location.bagID, "number")
                    or state.slot ~= read(location.slotIndex, "number")
                    or not storageGUIDMatches(state.guid, read(details.guid, "string")) then
                    retryVisible(row, state)
                    redrawCorners()
                end
            end)
        end
        return widget
    end
    local function timedUpdate(...)
        return runTimed("Baganator badge", update, ...)
    end
    local function timedInitialize(...)
        return runTimed("Baganator badge creation", initialize, ...)
    end
    local ok = pcall(api.RegisterCornerWidget, "Big BiS List", BAGANATOR_WIDGET_ID, timedUpdate, timedInitialize,
        { corner = "top_right", priority = 1 })
    if ok then
        hooked.baganator = true
        if not pcall(migrateBaganatorCorner) then ui:CountPerformance("baganatorCornerMigrationFailures") end
    else
        ui:CountPerformance("baganatorRegistrationFailures")
    end
end

local function bindNativeBags()
    if type(ContainerFrameUtil_EnumerateContainerFrames) ~= "function" then return end
    for _, panel in ContainerFrameUtil_EnumerateContainerFrames() do
        watchStoragePanel(panel, "bags")
        if shown(panel) then highlights:BindWarmStorage(panel, "bags") end
    end
end

local function hookPanels(integrationReady, containersReady)
    if integrationReady then hookBaganator() end
    if integrationReady or containersReady then bindNativeBags() end
    for _, name in ipairs({"OpenAllBags", "OpenBackpack", "OpenBag", "ToggleAllBags"}) do hookGlobal(name, bindNativeBags) end
    local function questUpdated() highlights:ScheduleQuestRefresh() end
    hookGlobal("QuestInfo_Display", questUpdated)
    hookGlobal("QuestInfo_ShowRewards", questUpdated)
    hookGlobal("QuestInfoItem_OnClick", questUpdated)
    hookGlobal("MerchantFrame_Update", onUpdated("vendor"))
    hookGlobal("TradeFrame_UpdateTargetItem", onUpdated("trade"))
    hookGlobal("GroupLootFrame_SetupItemDisplay", function(row)
        rollCards[row] = true
        clearMark(row)
        highlights:ScheduleRefresh()
    end)
    hookGlobal("GroupLootFrame_OnHide", function(row) rollCards[row] = nil; clearMark(row, true) end)
    if OpenMailFrame and OpenMailFrame.Update and not hooked.mail then
        hooksecurefunc(OpenMailFrame, "Update", onUpdated("mail"))
        hooked.mail = true
    end
    local form = craftingForm()
    if form and form.UpdateOutputItem and not hooked.crafting then
        hooksecurefunc(form, "UpdateOutputItem", onUpdated("crafting"))
        hooked.crafting = true
    end
end

function highlights:Initialize()
    if self.eventFrame or not (hooksecurefunc and C_Timer and C_Timer.After) then return end
    local frame = CreateFrame("Frame")
    self.eventFrame = frame
    for _, event in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "QUEST_ITEM_UPDATE", "QUEST_FINISHED", "QUEST_DATA_LOAD_RESULT",
        "MERCHANT_SHOW", "MERCHANT_UPDATE", "MERCHANT_CLOSED", "LOOT_OPENED", "LOOT_CLOSED",
        "LOOT_SLOT_CHANGED", "LOOT_SLOT_CLEARED", "START_LOOT_ROLL", "CANCEL_LOOT_ROLL", "CANCEL_ALL_LOOT_ROLLS",
        "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "ITEM_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_ADDED", "BIDS_UPDATED",
        "TRADE_SHOW", "TRADE_CLOSED", "MAIL_SHOW", "MAIL_CLOSED", "MAIL_INBOX_UPDATE",
        "BAG_UPDATE_DELAYED", "BAG_CONTAINER_UPDATE", "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "BANK_TABS_CHANGED",
        "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT", "PLAYER_REGEN_ENABLED" }) do
        pcall(frame.RegisterEvent, frame, event)
    end
    local function onEvent(_, event, id, success)
        if event == "ADDON_LOADED" or event == "PLAYER_ENTERING_WORLD" then
            local baganatorLoaded = event == "ADDON_LOADED" and read(id, "string") == "Baganator"
            hookPanels(event == "PLAYER_ENTERING_WORLD" or baganatorLoaded,
                event == "ADDON_LOADED" and read(id, "string") == "Blizzard_ContainerUI")
        elseif event == "QUEST_DATA_LOAD_RESULT" then
            local warm, questId = self.warm, read(id, "number")
            if read(success, "boolean") == true and questId and adviceCurrent(warm) and warm.questLoads
                and warm.questLoads[questId] == true then
                warm.questLoads[questId] = "loaded"
                local work = rating:QueueWork(2, function(step)
                    prepareQuestHints(warm, step, newBatch(warm.player, warm.owned), questId)
                end, function() return adviceCurrent(warm) end)
                work.adviceBackground = true
            end
            return
        elseif event == "QUEST_ITEM_UPDATE" then
            self:ScheduleQuestRefresh()
            return
        elseif event == "QUEST_FINISHED" then
            self:ClearQuestRequest()
            return
        elseif event == "LOOT_SLOT_CHANGED" or event == "LOOT_SLOT_CLEARED" then
            local slot = read(id, "number")
            if slot then lootSlotsCleared[slot] = event == "LOOT_SLOT_CLEARED" or nil end
            clearKind("loot", true, slot)
        elseif event == "CANCEL_LOOT_ROLL" or event == "CANCEL_ALL_LOOT_ROLLS" then
            local rollId = read(id, "number")
            for row in pairs(rollCards) do
                if event == "CANCEL_ALL_LOOT_ROLLS" or (rollId and read(row.rollID, "number") == rollId) then
                    rollCards[row] = nil
                    clearMark(row, true)
                end
            end
        elseif event == "LOOT_OPENED" or event == "LOOT_CLOSED" then
            lootSlotsCleared = {}
            clearKind("loot", true)
        elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
            local itemId = read(id, "number")
            if not itemId or not addon.IsReadableValue(success) or success == false then return end
            self:QuestItemReady(itemId)
            if event == "ITEM_DATA_LOAD_RESULT" or not ((self.pendingItems and self.pendingItems[itemId])
                or (storageContext and storageContext.pending[itemId])) then return end
            storageCache, storageContext = {}, nil
            self:ScheduleRefresh(true, true)
            return
        elseif event == "PLAYER_REGEN_ENABLED" then
            if not storageContext or not storageContext.unavailable then return end
            self:InvalidateStorage()
        end
        self:ScheduleRefresh()
    end
    frame:SetScript("OnEvent", function(...)
        if ui.RunTimedEvent then return ui:RunTimedEvent("highlights", onEvent, ...) end
        return onEvent(...)
    end)
    hookPanels(true)
    self:ScheduleRefresh()
end
