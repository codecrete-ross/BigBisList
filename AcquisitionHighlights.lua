local addon = BigBiSList
local rating, ui, widgets = addon.ForeverGearRating, addon.UI, addon.Widgets
local observer, displays = addon.BadgeDiagnostics, addon.ForeverItemDisplays
local highlights = {
    settings = {
        { "quest", "Quest rewards" }, { "vendor", "Vendors" }, { "loot", "Loot windows" },
        { "roll", "Group loot rolls" }, { "auction", "Auction House" }, { "trade", "Incoming trades" },
        { "mail", "Mail attachments" }, { "crafting", "Crafting outputs" },
        { "bags", "Gear in bags" }, { "bank", "Gear in your bank" },
    },
}
for _, setting in ipairs(displays.settings) do highlights.settings[#highlights.settings + 1] = setting end
highlights.settings[#highlights.settings + 1] = { "animate", "Animate gear highlights" }
addon.AcquisitionHighlights = highlights

highlights.visibleBudgetMs = 1.5
function highlights:ConfigureBadgeJob(job, phase)
    job.badgePhase = phase
    job.stepReserveMs = math.max(job.stepReserveMs or 0, .08)
end

local marks = {}
local offers = {}
local overlays = setmetatable({}, { __mode = "k" })
local watchedFrames = setmetatable({}, { __mode = "k" })
local watchedScrollBoxes = setmetatable({}, { __mode = "k" })
local rollCards = setmetatable({}, { __mode = "k" })
local storagePanels = setmetatable({}, { __mode = "k" })
local baganatorItems = setmetatable({}, { __mode = "k" })
local watchedCachedTooltips = setmetatable({}, { __mode = "k" })
local watchedPreviewRows = setmetatable({}, { __mode = "k" })
local nativeItems = setmetatable({}, { __mode = "k" })
local nativeBindingsPending = setmetatable({}, { __mode = "k" })
local visibleSources, pendingButtons = {}, {}
local storageCache = {}
local storageContext
local BAGANATOR_WIDGET_ID = "big_bis_list"
local lootSlotsCleared = {}
local hooked = {}
local offerBindings = setmetatable({}, {__mode = "k"})
local offerItemRequests = {}
local combatDisplayRows = setmetatable({}, {__mode = "k"})
local bindOffers, checkOffer, releaseStoragePanel
local NEUTRAL = { 0.72, 0.77, 0.84 }
local GOLD_COIN = "Interface\\MoneyFrame\\UI-GoldIcon"
local BADGE_SIZE, BADGE_ICON_SIZE, UPGRADE_ICON_SIZE = 16, 14, 12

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

-- Baganator owns corner visibility and coalesces requests until its layout
-- callback returns. It cannot schedule a second pass from inside that pass.
local function requestCornerRedraw()
    if not hooked.baganator then return end
    local now = GetTime()
    if highlights.cornerRedrawFrame == now then return end
    local api = Baganator and Baganator.API
    if not api or not api.RequestItemButtonsRefresh then return end
    local reasons = Baganator.Constants and Baganator.Constants.RefreshReason
    if not pcall(api.RequestItemButtonsRefresh, reasons and {reasons.ItemWidgets} or nil) then
        ui:CountPerformance("baganatorRefreshFailures")
        return
    end
    highlights.cornerRedrawFrame = now
    local progress = highlights.adviceProgress
    if progress then
        progress.redrawRequests = (progress.redrawRequests or 0) + 1
        progress.lastRedrawMs = (now - progress.queued) * 1000
        progress.firstRedrawMs = progress.firstRedrawMs or progress.lastRedrawMs
    end
end

local function redrawCorners(inHostDraw)
    if not hooked.baganator then return end
    if not (C_Timer and C_Timer.After)
        or not inHostDraw and highlights.cornerRedrawFrame ~= GetTime() then return requestCornerRedraw() end
    if highlights.cornerRedrawQueued then return end
    highlights.cornerRedrawQueued = true
    C_Timer.After(0, function()
        highlights.cornerRedrawQueued = nil
        runTimed("Baganator redraw request", requestCornerRedraw)
    end)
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
        if entry.kind == kind and (sourceId == nil or entry.sourceId == sourceId) then
            if kind == "quest" then addon:InvalidateOfferTooltip(entry) end
            clearMark(row, forget)
        end
    end
end

local function unsubscribe(binding)
    if binding and binding.members then
        for _, member in pairs(binding.members) do unsubscribe(member) end
        binding.members = nil
    end
    if binding and binding.decision then
        binding.decision.bindings[binding] = nil
        binding.decision = nil
    end
end

local function watchFrame(frame, kind)
    if not frame or not frame.HookScript then return end
    local kinds = watchedFrames[frame]
    if not kinds then kinds = {}; watchedFrames[frame] = kinds end
    if kinds[kind] then return end
    kinds[kind] = true
    local function onShow()
        if observer then observer:Open(frame, kind); observer:Schedule() end
        if bindOffers then bindOffers(kind) end
        highlights:ScheduleRefresh()
    end
    local function onHide()
        if observer then observer:Close(frame) end
        for row, binding in pairs(offerBindings) do
            if binding.kind == kind and (binding.panel == frame or not shown(row)) then
                addon:InvalidateOfferTooltip(binding)
                unsubscribe(binding)
                offerBindings[row] = nil
            end
        end
        if kind == "quest" then
            highlights:ClearQuestRequest()
            return
        end
        for row, entry in pairs(offers) do
            if entry.kind == kind and (entry.panel == frame or not shown(row)) then clearMark(row, true) end
        end
        highlights:ScheduleRefresh()
    end
    frame:HookScript("OnShow", function() runTimed("acquisition panel show", onShow) end)
    frame:HookScript("OnHide", function() runTimed("acquisition panel hide", onHide) end)
end

local function watchScrollBox(scrollBox, kind, panel)
    if not scrollBox or not ScrollUtil then return end
    if not ScrollUtil.AddInitializedFrameCallback or not ScrollUtil.AddReleasedFrameCallback then return end
    local kinds = watchedScrollBoxes[scrollBox]
    if kinds then kinds[kind] = panel or true; return end
    kinds = {[kind] = panel or true}
    watchedScrollBoxes[scrollBox] = kinds
    local function release(frame)
        local binding = offerBindings[frame]
        if binding then addon:InvalidateOfferTooltip(binding) end
        unsubscribe(binding)
        offerBindings[frame] = nil
        clearMark(frame, true)
    end
    local function onReuse(_, frame)
        release(frame)
        if bindOffers then
            for current, container in pairs(kinds) do
                bindOffers(current, {row = frame, panel = container ~= true and container or nil, viewport = scrollBox})
            end
        end
        highlights:ScheduleRefresh()
    end
    ScrollUtil.AddInitializedFrameCallback(scrollBox, onReuse, highlights)
    ScrollUtil.AddReleasedFrameCallback(scrollBox, function(owner, frame)
        if observer then observer:Release(frame, "released") end
        rollCards[frame] = nil
        release(frame)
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

local function present(panel, kind, row, source, link, only)
    if observer and not only and shown(row) then
        observer:Present(panel, kind, row, source, read(link, "string"), nil, panel.ScrollBox)
    end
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
                local link = call(getLink, kind, index)
                present(panel, "quest", row, source, link)
                local selected = kind == "choice" and (call(QuestInfoItem_IsSelected, row) == true)
                addItem(items, { kind = "quest", row = row, icon = row.Icon, sourceId = source,
                    group = kind, order = index, selected = selected, turnIn = not questLog and (shown(QuestFrameRewardPanel) or info.displayContext == "questComplete"),
                    quantity = read(quantity, "number") }, link, id)
            else present(panel, "quest", row) end
        end
    end
    return {choice = choiceCount, reward = rewardCount, questId = read(questId, "number"),
        completeChoices = not countChoices or choiceCount ~= nil, completeRewards = not countRewards or rewardCount ~= nil,
        panel = panel, log = questLog}
end

-- Offer links are source-specific. A link synthesized from the catalog ID
-- cannot identify the enchant or random suffix on a buyback item.
function highlights:ReadMerchantItem(index, buyback)
    if not index or index < 1 then return end
    local id, link, quantity
    if buyback then
        id = read(call(C_MerchantFrame and C_MerchantFrame.GetBuybackItemID, index), "number")
        link = read(call(GetBuybackItemLink, index), "string")
        local _, _, _, count = call(GetBuybackItemInfo, index)
        quantity = count
    else
        local info = read(call(C_MerchantFrame and C_MerchantFrame.GetItemInfo, index), "table")
        local currency = info and read(info.currencyID, "number")
        if currency and currency > 0 then return end
        id = read(call(GetMerchantItemID, index), "number")
        link = read(call(GetMerchantItemLink, index), "string")
        quantity = info and info.stackCount
    end
    if id and id <= 0 then id = nil end
    local linkedId = itemIdFromLink(link)
    if not linkedId or id and linkedId ~= id then link = nil end
    return id or linkedId, link, read(quantity, "number")
end

function highlights:RequestOfferIdentity(itemId)
    if not itemId or offerItemRequests[itemId] then return end
    offerItemRequests[itemId] = true
    ui:CountPerformance("offerIdentityRequests")
    if C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, itemId)
    else
        ui:QueueStatLoads({[itemId] = true})
    end
end

local function collectVendor(items, only)
    local panel = MerchantFrame
    watchFrame(panel, "vendor")
    if not shown(panel) then return end
    local tab = read(panel.selectedTab, "number")
    if tab ~= 1 and tab ~= 2 then return end
    local totalBuyback = (tab == 2 or not only or only.index == 0)
        and read(call(GetNumBuybackItems), "number") or 0
    local function collect(row, index, slot, buyback)
        if not shown(row) or not slot or slot < 1 then return end
        local id, link, quantity = highlights:ReadMerchantItem(slot, buyback)
        local source = buyback and ("buyback:" .. slot) or slot
        present(panel, "vendor", row, source, link, only)
        addItem(items, {kind = "vendor", panel = panel, index = index, row = row,
            sourceId = source, quantity = quantity}, link, id)
    end
    local visible = tab == 2 and math.min(totalBuyback, read(BUYBACK_ITEMS_PER_PAGE, "number") or 0)
        or tab == 1 and read(MERCHANT_ITEMS_PER_PAGE, "number") or 0
    if not only or only.index > 0 then
        for index = only and only.index or 1, only and math.min(only.index, visible) or visible do
            local row = _G["MerchantItem" .. index .. "ItemButton"]
            if shown(row) and (tab == 2 or read(row.hasItem, "boolean") == true) then
                collect(row, index, read(call(row.GetID, row), "number"), tab == 2)
            end
        end
    end
    if tab == 1 and (not only or only.index == 0) then
        collect(MerchantBuyBackItemItemButton, 0, totalBuyback, true)
    end
end

local function visitScroll(box, only, visit)
    if only then visit(only.row) else box:ForEachFrame(visit) end
end

local function collectLoot(items, only)
    local panel = LootFrame
    watchFrame(panel, "loot")
    if not shown(panel) then return end
    local box = panel.ScrollBox
    watchScrollBox(box, "loot")
    if not (box and box.ForEachFrame and Enum and Enum.LootSlotType) then return end
    visitScroll(box, only, function(row)
        local slot = shown(row) and read(call(row.GetSlotIndex, row), "number")
        if shown(row) then present(panel, "loot", row, slot, slot and call(GetLootSlotLink, slot), only) end
        if slot and slot > 0 and not lootSlotsCleared[slot]
            and read(call(GetLootSlotType, slot), "number") == Enum.LootSlotType.Item then
            local _, _, quantity = call(GetLootSlotInfo, slot)
            local link = read(call(GetLootSlotLink, slot), "string")
            local id
            if not itemIdFromLink(link) then link, id = getInfoLink(call(C_TooltipInfo and C_TooltipInfo.GetLootItem, slot)) end
            addItem(items, {kind = "loot", panel = panel, row = row, icon = row.Item,
                sourceId = slot, quantity = read(quantity, "number")}, link, id)
        end
    end)
end

local function collectRolls(items, only)
    watchFrame(GroupLootContainer, "roll")
    watchFrame(GamepadGroupLootRollFrame, "roll")
    watchScrollBox(GamepadGroupLootRollFrame and GamepadGroupLootRollFrame.ScrollBox, "roll")
    local active = read(call(GetActiveLootRollIDs), "table")
    local byId = {}
    for _, value in ipairs(active or {}) do
        local id = read(value, "number")
        if id then byId[id] = true end
    end
    for row in pairs(only and {[only.row] = true} or rollCards) do
        local id = shown(row) and read(row.rollID, "number")
        if shown(row) then present(call(row.GetParent, row) or row, "roll", row, id, id and call(GetLootRollItemLink, id), only) end
        local remaining = id and read(call(GetLootRollTimeLeft, id), "number")
        if rollCards[row] and remaining and remaining > 0 and (not active or byId[id]) then
            local link = read(call(GetLootRollItemLink, id), "string")
            local itemId
            if not itemIdFromLink(link) then
                link, itemId = getInfoLink(call(C_TooltipInfo and C_TooltipInfo.GetLootRollItem, id))
            end
            addItem(items, { kind = "roll", row = row, icon = row.IconFrame, sourceId = id }, link, itemId)
        end
    end
end

local function collectAuctions(items, only)
    local panel = AuctionHouseFrame and AuctionHouseFrame.ItemBuyFrame
    watchFrame(panel, "auction")
    if not shown(panel) then return end
    local box = panel.ItemList and panel.ItemList.ScrollBox
    watchScrollBox(box, "auction")
    if not (box and box.ForEachFrame) then return end
    visitScroll(box, only, function(row)
        local data = shown(row) and read(row.rowData, "table")
        local id = data and read(data.auctionID, "number")
        if shown(row) then present(panel, "auction", row, id, data and data.itemLink, only) end
        if id and id > 0 then
            local key = read(data.itemKey, "table")
            addItem(items, {kind = "auction", panel = panel, row = row, sourceId = id,
                copy = read(data.containsOwnerItem, "boolean") and "listed" or "incoming",
                quantity = read(data.quantity, "number")}, data.itemLink, key and read(key.itemID, "number"))
        end
    end)
end

local function collectTrade(items, only)
    watchFrame(TradeFrame, "trade")
    if not shown(TradeFrame) then return end
    for index = only and only.sourceId or 1, only and only.sourceId or (read(TRADE_ENCHANT_SLOT, "number") or 7) - 1 do
        local row = _G["TradeRecipientItem" .. index .. "ItemButton"]
        if shown(row) then
            local link = call(GetTradeTargetItemLink, index)
            present(TradeFrame, "trade", row, index, link, only)
            local _, _, quantity, _, _, _, _, id = call(GetTradeTargetItemInfo, index)
            addItem(items, {kind = "trade", panel = TradeFrame, row = row, sourceId = index,
                quantity = read(quantity, "number")}, link, id)
        end
    end
end

local function collectMail(items, only)
    local panel = OpenMailFrame
    watchFrame(panel, "mail")
    local id = shown(panel) and InboxFrame and read(InboxFrame.openMailID, "number")
    if not id or id < 1 then return end
    for index = only and only.index or 1, only and only.index or #(panel.OpenMailAttachments or {}) do
        local row = panel.OpenMailAttachments[index]
        if shown(row) then
            local link = read(call(GetInboxItemLink, id, index), "string")
            local itemId
            if not itemIdFromLink(link) then
                link, itemId = getInfoLink(call(C_TooltipInfo and C_TooltipInfo.GetInboxItem, id, index))
            end
            local _, attachmentID, _, quantity, _, _, currency = call(GetInboxItem, id, index)
            if read(currency, "boolean") == true then link, itemId, attachmentID = nil, nil, nil end
            itemId = itemId or read(attachmentID, "number")
            present(panel, "mail", row, id .. ":" .. index, link, only)
            addItem(items, { kind = "mail", panel = panel, index = index, row = row, sourceId = id .. ":" .. index, quantity = read(quantity, "number") }, link, itemId)
        end
    end
end

local function craftingForm()
    local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
    return page and page.SchematicForm
end

local function collectCrafting(items, only)
    local form = craftingForm()
    watchFrame(form, "crafting")
    if not (shown(form) and shown(form.OutputIcon) and C_TradeSkillUI and form.transaction) then return end
    local transaction = form.transaction
    local id = read(call(transaction.GetRecipeID, transaction), "number")
    local info = id and read(call(C_TradeSkillUI.GetRecipeInfo, id), "table")
    local schematic = read(form.recipeSchematic, "table")
    if not info or not schematic then return end
    local reagents = read(call(transaction.CreateCraftingReagentInfoTbl, transaction), "table")
    local allocatedItem = call(transaction.GetAllocationItemGUID, transaction)
    if not addon.IsReadableValue(allocatedItem) then return end
    local quality = read(call(form.GetOutputOverrideQualityID, form), "number")
    local itemId, link, quantity = displays:RecipeOutput(info, reagents, allocatedItem, quality, id)
    local row = form.OutputIcon
    present(form, "crafting", row, id, link, only)
    addItem(items, {kind = "crafting", panel = form, row = row, sourceId = id,
        copy = "preview", quantity = quantity}, link, itemId)
end

local function storageLink(bag, slot)
    local api = C_Container and C_Container.GetContainerItemLink or GetContainerItemLink
    local ok, value = pcall(api, bag, slot)
    if ok and addon.IsReadableValue(value) then return type(value) == "string" and value or nil, true end
    return nil, false
end

local function requestStorageItemData(itemId)
    if not (C_Item and C_Item.RequestLoadItemDataByID) then
        ui:QueueStatLoads({[itemId] = true})
        return
    end
    if C_Item.IsItemDataCachedByID then
        local ok, cached = pcall(C_Item.IsItemDataCachedByID, itemId)
        if ok and read(cached, "boolean") == true then return end
    end
    pcall(C_Item.RequestLoadItemDataByID, itemId)
end

local function storagePosition(row, kind)
    if kind == "bank" then
        return read(call(row.GetBankTabID, row), "number"), read(call(row.GetContainerSlotID, row), "number")
    end
    return read(call(row.GetBagID, row), "number"), read(call(row.GetID, row), "number")
end

local function managedPosition(row, state, details, knownSlot)
    local location = details and read(details.itemLocation, "table")
    local bag = location and read(location.bagID, "number")
    local slot = location and read(location.slotIndex, "number")
    -- Baganator drops itemLocation when the client temporarily rejects the
    -- GUID. The live category button is still parented to its bag index frame.
    if not state.ineligible then
        local physicalBag, physicalSlot
        if type(row.GetBagID) == "function" then
            physicalBag = read(call(row.GetBagID, row), "number")
            physicalSlot = knownSlot or read(call(row.GetID, row), "number")
        elseif state.live then
            local parent = call(row.GetParent, row)
            physicalBag = parent and read(call(parent.GetID, parent), "number")
            physicalSlot = knownSlot or read(call(row.GetID, row), "number")
        end
        if physicalBag and physicalSlot and physicalSlot > 0 then
            if bag and slot and (bag ~= physicalBag or slot ~= physicalSlot) then return end
            -- The live host has already built an ItemLocation for the same
            -- coordinates. Use it to read a new native GUID without allocating.
            return physicalBag, physicalSlot, state.live and bag and slot and location
        end
    end
    return bag, slot
end

local function samePlayerContext(first, second)
    if first == second then return true end
    if not first or not second or first.character ~= second.character or first.class ~= second.class
        or first.spec ~= second.spec or first.level ~= second.level or first.phase ~= second.phase
        or first.guidePhase ~= second.guidePhase or first.raidPresentation ~= second.raidPresentation or #first.specs ~= #second.specs then return false end
    for index, spec in ipairs(first.specs) do
        local other = second.specs[index]
        if spec.name ~= other.name or spec.role ~= other.role or spec.icon ~= other.icon or spec.reference ~= other.reference then return false end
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

local function storageBindingMatches(entry, bag, slot, preservingBadge)
    if not bag or not slot or entry.sourceId ~= bag .. ":" .. slot then return false end
    if entry.kind == "bank" and not ui.personalBankOpen then return false end
    if not entry.decision and (ui.ownershipUpdating and not preservingBadge
        or entry.kind == "bank" and ui.pendingPersonalBankScan) then return false end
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
    storagePanels[panel] = kind
    local function refreshBindings()
        local pending = nativeBindingsPending[panel]
        if not shown(panel) or pending and pending.frame == GetTime() then return end
        if observer then observer:Open(panel, kind); observer:Schedule() end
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
    local function onPresentation() return runTimed("native storage presentation", refreshBindings) end
    panel:HookScript("OnShow", onPresentation)
    panel:HookScript("OnHide", function() runTimed("native storage release", releaseStoragePanel, panel) end)
    for _, method in ipairs({ "UpdateItems", "GenerateItemSlotsForSelectedTab", "RefreshAllItemsForSelectedTab" }) do
        if type(panel[method]) == "function" then
            hooksecurefunc(panel, method, onPresentation)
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
            if settings.bags ~= false and shown(panel) and panel.EnumerateValidItems and not nativeBindingsPending[panel] then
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

local function watchPreviewRow(row)
    if watchedPreviewRows[row] or not row.HookScript then return end
    watchedPreviewRows[row] = true
    row:HookScript("OnEnter", function() addon:RefreshDisplayHover(row) end)
    row:HookScript("OnLeave", function() addon:ClearDisplayHover(row) end)
end

for kind, collector in pairs(displays:CreateCollectors({shown = shown, watch = watchFrame, watchList = watchScrollBox,
    present = present, add = addItem, hover = watchPreviewRow})) do collectors[kind] = collector end

local function sameOffer(a, b)
    return b and a.row == b.row and a.kind == b.kind and a.sourceId == b.sourceId and a.panel == b.panel
        and a.itemId == b.itemId and a.link == b.link and a.quantity == b.quantity and a.copy == b.copy
        and a.copySource == b.copySource and a.copyGUID == b.copyGUID and a.equippedKey == b.equippedKey
end

checkOffer = function(entry)
    if offerBindings[entry.row] ~= entry then return false end
    local live = {}
    collectors[entry.kind](live, entry)
    return sameOffer(entry, live[1])
end

local function unresolved(result)
    return result and (result.status == "loading" or result.status == "unavailable")
end

local function assessmentReady(result)
    -- A missing character model is a qualification, not missing item facts.
    -- ReliableGain still excludes it from unconditional reward/equip advice.
    if not result or unresolved(result) or unresolved(result.placement) or unresolved(result.forecast)
        or unresolved(result.equipSwap) or unresolved(result.equippedComparison)
        or result.pending and next(result.pending) then return false end
    for _, build in ipairs(result.buildOutcomes or {}) do
        local child = build.result
        if not child or unresolved(child) or child.pending and next(child.pending) then return false end
    end
    for _, purpose in ipairs(result.purposes or {}) do
        local child = purpose.result
        if not child or unresolved(child) or unresolved(child.equipSwap) or unresolved(child.equippedComparison)
            or child.pending and next(child.pending) then return false end
    end
    return true
end

local function upgradeStrength(result)
    return rating.GetUpgradeStrength and rating:GetUpgradeStrength(result)
end

local function uncertainStorageEffect(action)
    if action.procReversal or action.procBreakEven then return true end
    local trace = action.comparisonTrace
    if not (action.conditional and trace and trace.before and trace.after) then return end
    local function changesMissingEffect(gear, other)
        for slot, piece in pairs(gear) do
            local leads = piece.facts and piece.facts.missing_effects
            if leads and #leads > 0 and piece ~= other[slot] then return true end
        end
    end
    return changesMissingEffect(trace.before, trace.after) or changesMissingEffect(trace.after, trace.before)
end

local function strongestGain(result, storage)
    if not result then return end
    local unknownBuild = result.buildUnknownSplit
    if storage and result.equipBuildUnknownSplit ~= nil then unknownBuild = result.equipBuildUnknownSplit end
    if unknownBuild or result.blocker or result.defenseWarning or result.defenseUnconfirmed
        or (not storage and result.conditional) then return end
    local best, strength
    local function consider(swap)
        if storage and swap.status ~= "best_owned" then return end
        local action = swap.equipSwap or swap.equippedComparison or (not storage and swap)
        if not action or action.blocker or action.defenseWarning or action.defenseUnconfirmed
            or (action.delta or 0) <= 0 and not (storage and action.alternativeGain)
            or (storage and uncertainStorageEffect(action))
            or (not storage and not rating:ReliableGain(action)) then return end
        -- Compare tiers, not points across purposes. Purpose order breaks ties.
        local grade = upgradeStrength(action) or 0
        if not best or grade > strength then best, strength = action, grade end
    end
    if result.purpose and result.purpose.id == "damage" then
        consider(result)
    elseif result.purposes and #result.purposes > 0 then
        for _, purpose in ipairs(result.purposes) do
            if purpose.result.defenseWarning or purpose.result.defenseUnconfirmed then return end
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
        tostring(upgradeStrength(assessment.badgeAction or assessment.storageAction)),
        assessment.situation or "", addon:GetEncounterSignature() }, "\031")
    for _, replacement in ipairs(comparison.replacements or {}) do
        signature[#signature + 1] = replacement.name .. "\031" .. tostring(replacement.state)
    end
    for _, purpose in ipairs(comparison.purposes or {}) do
        local decision = purpose.result.equipSwap or purpose.result.equippedComparison or purpose.result
        signature[#signature + 1] = table.concat({purpose.id, tostring(purpose.delta), purpose.relation, purpose.confidence,
            tostring(decision.delta), tostring(decision.conditional), decision.attackUncertainty or "",
            tostring(upgradeStrength(decision))}, "/")
        for _, item in ipairs(purpose.baseline) do signature[#signature + 1] = item.key .. "/" .. tostring(item.state) end
        if decision ~= purpose.result then
            for _, item in ipairs(decision.replacements or {}) do
                signature[#signature + 1] = item.key .. "/" .. tostring(item.slot)
            end
        end
    end
    for _, build in ipairs(comparison.buildOutcomes or {}) do
        signature[#signature + 1] = table.concat({build.id, build.relation, tostring(build.conditional),
            tostring(build.result and build.result.delta), tostring(comparison.activeGuideBuild)}, "/")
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
    if not entry.owned and displays:PendingDiscoverySlot(id, entry.link) then return nil, true end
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
    if not comparison then return end
    local function collect(result)
        for itemId in pairs(result and result.pending or {}) do batch.pending[itemId] = true end
    end
    collect(comparison)
    collect(comparison.equipSwap or comparison.equippedComparison)
    for _, build in ipairs(comparison.buildOutcomes or {}) do collect(build.result) end
    for _, purpose in ipairs(comparison.purposes or {}) do
        collect(purpose.result)
        if purpose.result then collect(purpose.result.equipSwap or purpose.result.equippedComparison) end
    end
end

-- Inventory reconciliation may rebuild equivalent context tables within one verified scope.
local function questHintContext(context)
    return table.concat({context.class, context.spec, context.phase, tostring(context.level),
        context.activeBuild and "build" or "reference"}, "/")
end

local function assess(batch, entry, evaluation, verdictOnly)
    local candidate, exact = rewardItem(batch, entry)
    if not candidate then return nil, exact end
    local id, spec, context = entry.itemId, evaluation.spec, evaluation.context
    if entry.copy == "preview" and rating:IsUnresolvedVariant(id, candidate.key) then return nil, false end
    if context.owned.variantUnknownItems and context.owned.variantUnknownItems[id] then return nil, false end
    local quest = entry.kind == "quest"
    local key = not quest and rating:SavedInputKey(spec.name, entry.link, entry.quantity,
        entry.copySource, entry.copyGUID, entry.equippedKey, entry.copy == "received")
    local cached = key and batch.swaps[key]
    if cached then return cached.assessment, cached.ready end
    local hints = quest and batch.questHints and batch.questHints[questHintContext(context)]
    local hintKey = entry.link .. "/" .. tostring(entry.quantity)
    local hint = hints and hints[hintKey]
    if hint and hint.facts == candidate.facts and not evaluation.guaranteed then
        return {spec = spec, result = hint.result, badgeAction = hint.badgeAction, futureBiS = hint.futureBiS,
            situation = hint.situation, situationOnly = hint.situationOnly, publishedGearUse = hint.publishedGearUse}, true
    end

    local result
    if quest then
        result = rating:CompareTooltipItem(context, candidate, false, nil, true,
            {live = true, lookahead = true, quantity = entry.quantity, quest = true, skipPlacement = verdictOnly})
    else
        result = displays:CompareItem(context, candidate, entry.copy ~= "received", entry.quantity,
            entry.copySource, entry.copyGUID, entry.equippedKey)
    end
    local ready = assessmentReady(result)
    awaitComparison(batch, result)
    awaitComparison(batch, result.forecast)
    local assessment = {spec = spec, result = result, guaranteed = evaluation.guaranteed, badgeOnly = quest and verdictOnly,
        badgeAction = strongestGain(result, entry.copy == "held" or entry.copy == "received")}
    local advice = rating:GetPublishedSituations(context.class, spec.name, batch.guidePhase or context.phase, id, entry.link, result)
    if advice then
        assessment.situation, assessment.publishedGearUse = advice.cue, advice.plausible
        assessment.situationOnly = advice.cue ~= nil and not assessment.badgeAction
    end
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

local function rankOffers(batch, entry, verdictOnly)
    local primary, situational, assessments = nil, nil, {}
    local ready = #batch.contexts > 0 and not batch.missingContext
    for _, evaluation in ipairs(batch.contexts) do
        local assessment, settled = assess(batch, entry, evaluation, verdictOnly)
        if assessment then
            assessments[#assessments + 1] = assessment
            if assessment.result.defenseUnconfirmed then entry.defenseUnconfirmed = true end
            if not primary and ready and settled and assessment.badgeAction then primary = assessment end
            if not situational and settled and assessment.situation then situational = assessment end
            if primary and verdictOnly then break end
        end
        ready = ready and settled
    end
    primary = primary or ready and situational
    if primary then
        primary = exactMark(primary, entry)
        primary.assessments = assessments
        local signature = {}
        for _, assessment in ipairs(assessments) do appendComparisonSignature(signature, assessment) end
        entry.assessmentKey = table.concat(signature, "\030")
    end
    return primary, primary ~= nil or ready
end

local function considerStorage(verdict, spec, result, verdictOnly, entry, context, guidePhase)
    local resolved, earlierReady = assessmentReady(result), verdict.ready
    verdict.ready = earlierReady and resolved
    if not result then return end
    local gain = strongestGain(result, true)
    -- A drop assertion cannot authenticate a held copy. The storage resolver
    -- has already matched its identity, link and live location. Require the
    -- whole winning change to be available and independently priced.
    local personal = resolved and entry.owned and entry.kind == "bags" and not entry.remoteBank
        and (spec.role == "active" or spec.role == "dual") and not result.referenceMissing
        and not result.forecast and not result.preview and not result.buildUnknownSplit
        and rating:ReliableGain(gain) and gain.incoming and #gain.incoming > 0
    if personal then
        for _, piece in ipairs(gain.incoming) do
            if piece.state ~= "bag" then personal = false; break end
        end
    end
    -- Even with a known route an uncertain action cannot earn a bag
    -- arrow. Keep the assessment for the tooltip and separate guide cues.
    if entry.kind=="bags" and not personal then gain=nil end
    local assessment = {spec = spec, result = result, badgeOnly = verdictOnly, storageAction = gain,
        personalGain = personal or nil,
        currentOwnedComparison = verdictOnly and gain ~= nil and not result.preview and not result.forecast
            and not result.rankScope and not (result.placement and result.placement.rank) or nil}
    local advice = context and rating:GetPublishedSituations(context.class, spec.name, guidePhase or context.phase, entry.itemId, entry.link, result)
    local comparison = result.forecast or result
    if comparison.defenseUnconfirmed then entry.defenseUnconfirmed = true end
    assessment.situation = comparison.equipBuildCue and "build" or advice and advice.cue
    verdict.assessments[#verdict.assessments + 1] = assessment
    local _, futureLevel = rating:GetLevelingCue(result)
    assessment.situationOnly = assessment.situation ~= nil and not (gain or futureLevel)
    local prior = verdict.primary
    if resolved and (gain or futureLevel or assessment.situation)
        and (not prior or not prior.storageAction and gain or prior.situationOnly and futureLevel) then
        verdict.primary, verdict.current = assessment, earlierReady and gain ~= nil
    end
end

local function storageVerdict(verdict, entry, verdictOnly)
    entry.assessments = verdict.assessments
    if not verdictOnly then
        local signature = {}
        for _, assessment in ipairs(verdict.assessments) do appendComparisonSignature(signature, assessment) end
        entry.assessmentKey = table.concat(signature, "\030")
    end
    return verdict.primary and exactMark(verdict.primary, entry), verdict.ready or verdict.current
end

local function rankStorage(batch, entry, checkpoint, verdictOnly, record)
    local candidate, exact = rewardItem(batch, entry)
    if not candidate then return nil, exact end
    local verdict = {ready = #batch.contexts > 0 and not batch.missingContext, assessments = {}}
    for _, evaluation in ipairs(batch.contexts) do
        checkpoint()
        if record and record.mark ~= nil then
            entry.assessments, entry.assessmentKey = record.assessments, record.assessmentKey
            return record.mark and exactMark(record.mark, entry), true
        end
        local context, spec = evaluation.context, evaluation.spec
        local result = record and record.comparisons and record.comparisons[spec.name]
        if not result then
            result = rating:GetStorageComparison(context, candidate, entry.sourceId, entry.guid, verdictOnly)
        end
        awaitComparison(batch, result)
        awaitComparison(batch, result and result.forecast)
        considerStorage(verdict, spec, result, verdictOnly, entry, context, batch.guidePhase)
        if verdict.current and verdictOnly then break end
    end
    return storageVerdict(verdict, entry, verdictOnly)
end

local function rewardEvidence(result)
    if not result then return true end
    -- A preview without a verified loadout cannot enter the personal
    -- contest. It need not suppress a factual highest-price label either.
    if result.referenceMissing and result.status == "preview" then return true end
    if result.threatAdvice then return true, true end
    if unresolved(result) or result.blocker or unresolved(result.placement) then return false, true end
    if result.buildUnknownSplit or result.conditional or result.buildUnavailable or result.defenseWarning then return false, true end
    local status = result.status or (result.placement and result.placement.status)
    if status == "incompatible" or status == "blocked" or status == "level" or status == "out_of_scope" and result.delta == nil then
        return true
    end
    if result.delta == nil and status ~= "best_owned" and status ~= "equipped" then return false, true end
    return true, (result.delta or 0) > 0
end

local function rewardDominates(candidate, alternative)
    local trace = candidate.comparisonTrace
    if not (trace and trace.context.referenceScenario.provisional_weights) then return true end
    local first, second = rating:GetSwapExplanation(candidate), rating:GetSwapExplanation(alternative)
    if not first or not second then return false end
    -- Each option can improve on owned gear while improving different stats.
    -- A best-reward cue needs a winner across those still-provisional terms.
    for stat, points in pairs(second.points) do
        if (first.points[stat] or 0) + 0.000001 < points then return false end
    end
    for stat, points in pairs(first.points) do
        if second.points[stat] == nil and points < -0.000001 then return false end
    end
    return true
end

local function rankRewards(batch, rewards, evaluation, rows, baselineReady, decision, checkpoint, publish)
    local contests, contestOrder, projections = {}, {}, {}
    local ready, plausible = baselineReady, false
    local function consider(assessment, result, projection, label, id)
        local resolved, possible = rewardEvidence(result)
        ready, plausible = ready and resolved, plausible or possible
        if not resolved or not rating:ReliableGain(result) then return end
        local key = (projection or "current") .. "/" .. id
        local contest = contests[key]
        if not contest then
            contest = { label = label, current = projection == nil, gain = 0, winners = {}, options = {} }
            contests[key] = contest
        end
        contest.options[assessment] = result
        local meaningful = projection and rating:RoundedGain(result.delta) >= .1 or rating:IsMeaningfulOwnedUpgrade(result)
        if not meaningful then return end
        if #contest.winners == 0 then contestOrder[#contestOrder + 1] = contest end
        if result.delta - contest.gain > 0.000001 then contest.gain, contest.winners = result.delta, {} end
        if math.abs(result.delta - contest.gain) <= 0.000001 then contest.winners[#contest.winners + 1] = assessment end
    end
    local function considerPurposes(assessment, result, projection, label)
        if result.buildUnknownSplit then
            ready, plausible = false, true
        elseif result.purposes and #result.purposes > 0 then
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
                assessment.show = assessment.badgeAction ~= nil or futureLevel ~= nil or assessment.situation ~= nil
                if futureLevel then assessment.situationOnly = false end
                if assessment.show then publish(entry, assessment) end
            end
            if decision and baselineReady and quantityReady then
                plausible = plausible or assessment.publishedGearUse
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
            for assessment, alternative in pairs(contest.options) do
                if assessment ~= winner and not rewardDominates(contest.options[winner], alternative) then winner = nil; break end
            end
        end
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

local function badgeGlyph(mark)
    local _, future = rating:GetLevelingCue(mark.result)
    if (mark.appearance and mark.appearance.futureLevel) or future then return "clock" end
    if mark.situationOnly and mark.situation then return BigBiSListData.published_gear.situations[mark.situation].icon end
    return mark.sellValue and GOLD_COIN or mark.spec and mark.spec.icon or "upgradeArrow"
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
    mark.visualKey, mark.textKey, mark.glyph = visualKey, textKey, badgeGlyph(mark)
    marks[row] = mark
    if observer and observer.rows[row] then
        observer:Stage(row, "eligible")
        observer:Stage(row, "glyph", mark.glyph)
        observer:Stage(row, "verdict", true)
        observer:Stage(row, "requested")
        observer:Schedule()
    end
    if redraw then redrawCorners() end
    local progress = entry.kind == "quest" and highlights.questProgress
    if progress and (not previous or previous.entry.sourceId ~= entry.sourceId or previous.entry.link ~= entry.link
        or previous.visualKey ~= visualKey) then
        progress.badgesDrawn = (progress.badgesDrawn or 0) + 1
    end
end

local function recordVisible(row, badge)
    local mark, progress = marks[row], highlights.adviceProgress
    local visible = mark and shown(badge)
    if observer then
        if visible then observer:RecordHostDraw(row, badge, mark) end
        if observer.rows[row] then observer:Schedule() end
    end
    if not visible or not progress then return end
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

local function drawBadgeArt(frame, art, texture, glyph, r, g, b, upgrade)
    local size = upgrade and UPGRADE_ICON_SIZE or BADGE_ICON_SIZE
    local point = upgrade and "CENTER" or "BOTTOMLEFT"
    art:ClearAllPoints()
    art:SetSize(size, size)
    art:SetPoint(point, frame, point)
    if glyph then
        widgets:SetIcon(art, glyph)
    else
        art:SetTexture(texture)
        art:SetTexCoord(0, 1, 0, 1)
        art.iconKey = nil
    end
    art:SetAlpha(1)
    art:SetVertexColor(1, 1, 1, 1)
    art:Show()
    -- The full backing supplies the two-unit border around the centered glyph.
    frame.background:SetColorTexture(r, g, b, 1)
    frame.background:Show()
end

local function newStorageBadge(row)
    local badge = CreateFrame("Frame", nil, row)
    badge:EnableMouse(false)
    badge:SetSize(BADGE_SIZE, BADGE_SIZE)
    badge:Hide()
    return badge
end

local function situationLayout(badge, mark, future)
    if not mark.situation or future then return "" end
    if not badge.managed then return "below" end
    local scale = badge.GetEffectiveScale and badge:GetEffectiveScale()
    return type(scale) == "number" and scale * 7.5 < 7 and "single" or "compact"
end

local function drawSituation(badge, primary, mark, layout, r, g, b)
    if badge.situationArt then badge.situationArt:Hide() end
    if layout == "" then return end
    local definition = BigBiSListData.published_gear.situations[mark.situation]
    if layout == "single" then
        drawBadgeArt(badge, primary, mark.situationOnly and definition.icon or nil,
            not mark.situationOnly and "upgradeArrow" or nil, r, g, b, true)
        return
    end
    local art = badge.situationArt or badge:CreateTexture(nil, "OVERLAY")
    badge.situationArt = art
    art:SetTexture(definition.icon)
    art:ClearAllPoints()
    if layout == "compact" then
        primary:ClearAllPoints(); primary:SetPoint("TOP", badge, "TOP", 0, -.5)
        primary:SetSize(7.5, 7.5)
        art:SetPoint("BOTTOM", badge, "BOTTOM", 0, .5)
        art:SetSize(7.5, 7.5)
    else
        art:SetPoint("TOP", badge, "BOTTOM", 0, -1)
        art:SetSize(12, 12)
    end
    art:Show()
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
    local layout = situationLayout(badge, mark, futureLevel)
    local visualKey = table.concat({ entry.kind, entry.sourceId, tostring(icon), tostring(bis), r, g, b,
        futureLevel or "", mark.situation or "", layout, tostring(mark.situationOnly) }, "\031")
    if badge.visualKey == visualKey then
        if not badge.managed then badge:Show() end
        recordMark(mark, visualKey, immediate)
        if not badge.managed then recordVisible(entry.row, badge) end
        return
    end
    badge.visualKey = visualKey
    badge:SetSize(BADGE_SIZE, BADGE_SIZE)
    if not badge.icon then
        badge.background = badge:CreateTexture(nil, "BACKGROUND")
        badge.background:SetAllPoints()
        badge.icon = badge:CreateTexture(nil, "ARTWORK")
    end
    local glyph = futureLevel and "clock" or not icon and "upgradeArrow"
    drawBadgeArt(badge, badge.icon, icon, glyph, r, g, b, not futureLevel)
    drawSituation(badge, badge.icon, mark, layout, r, g, b)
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
    overlay.bis:SetTextColor(unpack(widgets.Theme.bisRank))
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
    elseif result and not futureLevel and not mark.situationOnly then
        r, g, b = widgets:ComparisonColor(mark.storageAction or mark.badgeAction, "gain")
    end
    local appearance = {r = r, g = g, b = b, futureLevel = futureLevel}
    mark.appearance = appearance
    return appearance
end

local function display(mark, animate, immediate)
    local entry, result = mark.entry, mark.result
    local row, spec = entry.row, mark.spec
    if displays:PendingDiscoverySlot(entry.itemId, entry.link)
        and not (entry.owned and entry.kind == "bags" and mark.personalGain) then
        clearMark(row, true)
        return
    end
    local appearance = prepareAppearance(mark)
    local r, g, b, futureLevel = appearance.r, appearance.g, appearance.b, appearance.futureLevel
    local bis = result and result.bis == true and (entry.kind ~= "quest" or mark.bestChoice)
    if entry.owned then displayStorage(mark, r, g, b, immediate, futureLevel); return end
    local overlay = overlays[row]
    if not overlay then
        if InCombatLockdown and InCombatLockdown() and read(call(row.IsProtected, row), "boolean") then
            combatDisplayRows[row] = true
            return
        end
        overlay = newOverlay(row)
        overlays[row] = overlay
    end
    overlay:SetFrameLevel((row:GetFrameLevel() or 0) + 3)
    local corner = overlay.corner
    overlay:ClearAllPoints()
    overlay:SetPoint("TOPRIGHT", entry.icon or row, "TOPRIGHT", -1, -1)
    corner.accent:Hide()
    overlay.glow:Hide()
    overlay.bis:Hide()
    for _, edge in ipairs(overlay.edges) do edge:Hide() end

    local icon = not futureLevel and (mark.sellValue and GOLD_COIN or spec and spec.icon) or nil
    local showsUpgrade = not futureLevel and rating:ReliableGain(result) ~= nil
    local layout = situationLayout(corner, mark, futureLevel)
    local visualKey = table.concat({ entry.kind, entry.sourceId, entry.link, tostring(icon), tostring(bis),
        r, g, b, tostring(showsUpgrade), tostring(animate), futureLevel or "",
        mark.situation or "", layout, tostring(mark.situationOnly) }, "\031")
    local wasShown = overlay:IsShown()
    overlay:Show()
    if overlay.visualKey ~= visualKey or not wasShown then
        overlay.visualKey = visualKey
        corner.level:Hide()
        corner.cue:Hide()
        corner.arrow:Hide()
        local glyph = futureLevel and "clock" or not icon and "upgradeArrow"
        drawBadgeArt(corner, corner.symbol, icon, glyph, r, g, b, not futureLevel and not mark.sellValue)
        drawSituation(corner, corner.symbol, mark, layout, r, g, b)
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
    batch.guidePhase = player and player.guidePhase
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
            if entry.owned and not entry.decision then clearMark(row, true) end
        end
    end
    current.owned = owned
    return current
end

local function liveStorageEntry(entry, settings, preservingBadge)
    local row, kind = entry.row, entry.kind
    if settings[kind] == false or not shown(row) then return false end
    if entry.remoteBank then
        local copies, panel = addon.BaganatorBank:Locate(row, row.BGR)
        if panel == entry.panel and copies then
            for _, copy in ipairs(copies) do if copy.source == entry.sourceId then return true end end
        end
        return false
    end
    local bag, slot
    if entry.widget then
        local state = baganatorItems[row]
        local details = read(row.BGR, "table")
        local expected = details and read(details.itemLink, "string")
        if not state or not state.active or not details
            or not (expected and rating:SameExactItemLink(entry.itemId, entry.link, expected)
                or not expected and state.live and read(details.itemID, "number") == entry.itemId)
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
    return storageBindingMatches(entry, bag, slot, preservingBadge)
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
    return {spec = {name = mark.spec.name, icon = mark.spec.icon, role = mark.spec.role},
        appearance = prepareAppearance(mark), bestChoice = mark.bestChoice, situation = mark.situation,
        situationOnly = mark.situationOnly, currentOwnedComparison = mark.currentOwnedComparison, personalGain = mark.personalGain,
        result = {bis = result.bis, delta = result.delta, status = result.status, bank = result.bank,
            equipSwap = result.equipSwap and {delta = result.equipSwap.delta, status = result.equipSwap.status},
            conditional = result.conditional, defenseWarning = result.defenseWarning, placement = {
                status = result.placement and result.placement.status, rank = result.placement and result.placement.rank,
                total = result.placement and result.placement.total}}}
end

local function warmSettings()
    return rating:SavedInputKey(addon:GetAccountDB().profile.tooltips, addon:GetEncounterSignature())
end

local function adviceContextMatches(warm)
    return warm and ui.currentOwned == warm.owned and not ui.ownershipUpdating
        and samePlayerContext(warm.player, addon:GetTooltipPlayerContext())
        and warm.modelRevision == addon.ForeverScoring.adviceModelRevision
        and warm.talents == addon.ForeverScoring.talentSignature and warm.defense == ui.defenseSignature
        and warm.quest == ui.questRevision and warm.access == ui.currentAccess
end

local function adviceCurrent(warm)
    return highlights.warm == warm and adviceContextMatches(warm) and warm.revision == addon.ForeverScoring.revision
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

local function releaseStorageRow(row, state)
    unsubscribe(state)
    bindSource(row, state, nil)
    pendingButtons[row] = nil
    state.active, state.pendingDraw, state.bankCopies = false, nil, nil
    state.locationRedraw = nil
    state.awaiting, state.owned, state.details = nil, nil, nil
    state.expected, state.expectedGUID, state.bag, state.slot = nil, nil, nil, nil
    state.itemId, state.nonGearLink = nil, nil
    state.waitingForLink, state.waitingItem = nil, nil
    if observer then
        observer.hostDraws[row] = nil
        observer:Release(row, "hidden")
    end
    clearMark(row, false, true)
end

releaseStoragePanel = function(panel)
    nativeBindingsPending[panel] = nil
    for _, bindings in pairs(visibleSources) do
        for row, state in pairs(bindings) do
            if state.panel == panel or not shown(row) then
                releaseStorageRow(row, state)
            end
        end
    end
    for row, state in pairs(pendingButtons) do
        if state.panel == panel or not shown(row) then releaseStorageRow(row, state) end
    end
    if observer then observer:Close(panel) end
    if highlights.packedWork and not highlights:HasRefreshConsumer() then
        highlights.packedWork:Cancel("storage closed")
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
        if not state.decision then bindResult(row, state, entry, false) end
    end
end

local badgeInputs
local decisions, heldDecisions, tooltipEvidence = {}, {}, {}
local requestDecision, refreshDecisionBindings, applyTooltipEvidence, retryVisible

local function isBadgeSpec(spec)
    return spec.role == "active" or spec.role == "dual"
end

local function inputContextCurrent(inputs)
    local owned = ui.currentOwned
    return inputs and not inputs.stale and owned and (inputs.owned == owned or owned.gearSnapshotKey and owned.gearSnapshotKey == inputs.owned.gearSnapshotKey
            and owned.bankRecordsKey == inputs.owned.bankRecordsKey and owned.inventoryIncomplete == inputs.owned.inventoryIncomplete)
        and inputs.data == BigBiSListData.stat_rank
        and inputs.encounter == addon:GetEncounterSignature()
        and (not next(inputs.waiting) or rating.inventory == inputs.inventory)
        and inputs.modelRevision == addon.ForeverScoring.adviceModelRevision
        and inputs.talents == addon.ForeverScoring.talentSignature and inputs.defense == ui.defenseSignature
        and samePlayerContext(inputs.player, addon:GetTooltipPlayerContext())
end

local function inputsCurrent(inputs)
    return inputContextCurrent(inputs) and inputs.observed == inputs.inventory.catalog.observedVersion
end

local function prepareDependentBadgeInputs(inputs)
    addon.BaganatorBank:Prepare(inputs)
    -- Visible rows call decisionFor with their actual slot. Avoid building
    -- large serialized scopes for every unseen group after a set switch.
    if inputs.owned.fromSetSwitch then return end
    for group in pairs(inputs.groups) do rating:GetBadgeScope(inputs, group) end
end

local function applyPendingTooltipEvidence()
    for source, evidence in pairs(tooltipEvidence) do
        if applyTooltipEvidence(evidence) then tooltipEvidence[source] = nil end
    end
end

local function hasUnreadableEquipment(owned)
    return owned.unreadableEquipmentSlots and next(owned.unreadableEquipmentSlots) ~= nil
end

local function activeBadgeScope(scope)
    return decisions[scope] and next(decisions[scope]) or heldDecisions[scope] and next(heldDecisions[scope])
end

-- A missing storage fact prevents a durable badge write for its group. Keep
-- only finished icons for one round trip between equipment sets. Never reuse
-- a tooltip, comparison, pending decision or verdict from another loadout.
function highlights:ReconcileSwitchBadges(before, after, held, step, current)
    if not before or not after.owned.fromSetSwitch or before.owned == after.owned then return end
    local function witness(inputs)
        if inputs.stale or not inputs.owned.gearSnapshotKey or inputs.owned.inventoryIncomplete
            or inputs.owned.bagsIncomplete or inputs.waiting.all or not next(inputs.waiting)
            or next(inputs.inventory.pending) or next(inputs.owned.unreadableEquipmentSlots or {})
            or #inputs.inventory.unresolvedCopies == 0 then return end
        local missing = {}
        for index, copy in ipairs(inputs.inventory.unresolvedCopies) do
            step(.12)
            if not current() or copy.status ~= "unavailable" or not copy.entry.item_link then return end
            local entry = copy.entry
            missing[index] = rating:SavedInputKey(entry.item_id, entry.item_link, entry.guid, entry.sourceId, copy.state)
        end
        return {gear = inputs.owned.gearSnapshotKey, bank = inputs.owned.bankRecordsKey, unavailable = missing,
            data = inputs.data, observed = inputs.observed, common = inputs.legacyCommon,
            character = inputs.characterKey, groups = inputs.groups, waiting = inputs.waiting}
    end
    local function same(a, b)
        for key, value in pairs(a) do
            step()
            if not current() or b[key] ~= value then return false end
        end
        for key in pairs(b) do
            step()
            if not current() or a[key] == nil then return false end
        end
        return true
    end
    local outgoing = witness(before)
    if not outgoing then return end
    local incoming = witness(after)
    if not incoming then return end
    local old, returned = before.previousSwitch
    if old and old.gear == incoming.gear and old.bank == incoming.bank and old.data == incoming.data
        and old.observed == incoming.observed and old.common == incoming.common and old.character == incoming.character
        and same(old.groups, incoming.groups) and same(old.waiting, incoming.waiting)
        and same(old.unavailable, incoming.unavailable) then
        returned = old.marks
    end
    if not current() then return end
    for group in pairs(before.waiting) do
        local scope = before.scopes[group]
        for key, record in pairs(held[scope] or {}) do
            step(.12)
            if not current() then return end
            if record.inputs == before and record.mark and not record.defenseUnconfirmed
                and not record.pending and not record.dispatched then
                local mark = portableMark(record.mark)
                if mark then
                    outgoing.marks = outgoing.marks or {}
                    outgoing.marks[scope] = outgoing.marks[scope] or {}
                    outgoing.marks[scope][key] = mark
                end
            end
        end
    end
    if current() then
        after.previousSwitch = outgoing.marks and outgoing or nil
        after.returnedMarks = returned
    end
end

local function prepareInputs(firstSavedDraw)
    local step = rating:GetWorkCheckpoint()
    local owned, inputs, current
    repeat
        owned = ui:GetOwnedSnapshot()
        if firstSavedDraw and hasUnreadableEquipment(owned) then return end
        inputs = rating:BuildBadgeInputs(owned, addon:GetTooltipPlayerContext())
        current = inputsCurrent(inputs)
        if current then
            if not badgeInputs and (firstSavedDraw or rating.work and rating.work.restoreOnDraw) then
                inputs.directBadgeStore = rating:CurrentBadgeStore()
            end
            if firstSavedDraw and (not inputs.directBadgeStore or inputs.waiting.all) then return end
            if inputs.directBadgeStore then break end
            local _, cacheStatus = rating:PrepareBadgeCache()
            inputs.cachePending = cacheStatus
            rating:GetGearSnapshotKey(owned)
            -- Serialize active groups cooperatively before rebinding any
            -- decisions. Recheck the snapshot after the final suspension.
            if owned.fromSetSwitch and step and badgeInputs then
                for group, scope in pairs(badgeInputs.scopes) do
                    if activeBadgeScope(scope) then
                        step(.12)
                        rating:GetBadgeScope(inputs, group)
                    end
                end
            end
        end
        if step then step() end
        -- Inventory or saved cache work can suspend before the binding commit.
        current = inputsCurrent(inputs)
        if current and owned.fromSetSwitch and badgeInputs and step and not firstSavedDraw then
            local before, revision = badgeInputs, highlights.switchRevision
            local function unchanged()
                return before == badgeInputs and owned == ui.currentOwned and revision == highlights.switchRevision
            end
            highlights:ReconcileSwitchBadges(before, inputs, heldDecisions, step, unchanged)
            current = unchanged() and inputsCurrent(inputs)
        end
    until not inputs or current or not step
    if current and owned == ui.currentOwned then
        local currentScopes = {}
        if badgeInputs then
            local changes = addon.BadgeDependencies:Changes(badgeInputs, inputs)
            local wornChangedGroups = {}
            for slot, group in pairs(badgeInputs.wornGroups) do
                if badgeInputs.worn[slot] ~= inputs.worn[slot] then
                    wornChangedGroups[group], inputs.changedGroups[group] = true, true
                end
            end
            for slot, group in pairs(inputs.wornGroups) do
                if badgeInputs.worn[slot] ~= inputs.worn[slot] then
                    wornChangedGroups[group], inputs.changedGroups[group] = true, true
                end
            end
            inputs.wornChangedGroups, inputs.wornChanged = wornChangedGroups, next(wornChangedGroups) ~= nil
            for group, oldScope in pairs(badgeInputs.scopes) do
                local active = not owned.fromSetSwitch or activeBadgeScope(oldScope)
                local scope = active and rating:GetBadgeScope(inputs, group)
                if scope then currentScopes[scope] = true end
                if scope and oldScope ~= scope and changes then
                    for key, record in pairs(heldDecisions[oldScope] or {}) do
                        if record.mark ~= nil and addon.BadgeDependencies:Retains(changes, badgeInputs, inputs, group, record.mark, record.itemId) then
                            local entries = heldDecisions[scope] or {}
                            heldDecisions[scope], entries[key] = entries, record
                            record.scope, record.inputs = scope, inputs
                            record.origin = "retained"
                            record.mark = record.mark and portableMark(record.mark) or false
                            record.assessments, record.assessmentKey, record.comparisons = nil, nil, nil
                            rating:SaveBadge(scope, key, record.mark, true)
                        end
                    end
                end
                if inputs.groups[group] ~= badgeInputs.groups[group] then inputs.changedGroups[group] = true end
            end
        end
        for _, cache in ipairs({decisions, heldDecisions}) do
            for scope in pairs(cache) do
                if not currentScopes[scope] then cache[scope] = nil end
            end
        end
        badgeInputs = inputs
        highlights.reconcilingOwned = nil
        if inputs.directBadgeStore then return inputs end
        prepareDependentBadgeInputs(inputs)
    end
    applyPendingTooltipEvidence()
end

local function decisionFor(entry, previousInputs)
    if not entry.owned and displays:PendingDiscoverySlot(entry.itemId, entry.link) then return end
    local inputs = previousInputs or badgeInputs
    if (not previousInputs and not inputsCurrent(inputs)) or inputs.cachePending then return end
    local group, exact, native, ordinal, guid, key, provisionalKey
    if entry.owned then
        local position = inputs.positions[entry.sourceId]
        if not position or not storageGUIDMatches(entry.guid, position.guid)
            or entry.link and entry.link ~= position.link and not rating:SameExactItemLink(entry.itemId, entry.link, position.link) then return end
        group, exact, ordinal, guid = position.group, position.exact, position.ordinal, position.guid or entry.guid
        if guid == position.guid and (not entry.quantity or entry.quantity == 1) then key = position.key end
        if guid and not position.guid and inputs.copyCounts[exact] == 1 and (not entry.quantity or entry.quantity == 1) then
            provisionalKey = position.key
        end
    else
        local candidate = rating:GetTooltipItem(entry.itemId, entry.link)
        if not candidate or not candidate.facts or candidate.status then return end
        group = rating:GetComparisonGroup(candidate.facts)
        exact = rating:GetOwnedCopyKey(entry.itemId, entry.link)
        if candidate.facts.native then native = candidate.facts.nativeFacts or candidate.facts end
    end
    local scope = rating:GetBadgeScope(inputs, group)
    if not scope then return end
    local dirty = ui.ownershipDirty and ui.ownershipDirty.badgeGroups
    if dirty and dirty[group] then return end
    local effects = not entry.owned and rating:SavedItemEffectKey(entry.itemId, entry.link) or nil
    local oldOffer
    if effects then oldOffer = rating:SavedInputKey("offer", exact, guid or false, ordinal, entry.quantity or 1, native) end
    key = key or rating:SavedInputKey(entry.owned and entry.kind or "offer", exact,
        guid or false, ordinal, entry.quantity or 1, native, effects)
    if entry.equippedKey or entry.copySource or entry.copy == "received" then
        key = rating:SavedInputKey(key, entry.equippedKey, entry.copySource, entry.copyGUID, entry.copy == "received")
    end
    local cache = entry.owned and heldDecisions or decisions
    local entries = cache[scope]
    if not entries then
        entries = entry.owned and {} or setmetatable({}, {__mode = "v"})
        cache[scope] = entries
    end
    local record = entries[key]
    local provisional = provisionalKey and entries[provisionalKey]
    if not record and provisional and provisional.mark ~= nil and storageGUIDMatches(provisional.witnessGUID, guid) then
        record = provisional
    end
    if not record then
        local singleton = entry.owned and not guid and inputs.copyCounts[exact] == 1
        local checkStorageEffects = entry.owned and (inputs.missingEffectGroups[group]
            or group == "Weapons" or group == "Ranged" or group == "Trinket")
        local waiting = inputs.waiting.all or inputs.waiting[group]
        if inputs.directBadgeStore then
            if waiting then return end
            local mark, witness = rating:ReadBadgeFromStore(inputs.directBadgeStore, scope, key, singleton, checkStorageEffects, group == "Ring" and entry)
            if mark == nil then return end
            record = {scope = scope, key = key, bindings = {}, inputs = inputs, group = group, itemId = entry.itemId,
                mark = mark, witnessGUID = witness, origin = "saved"}
            entries[key] = record
            return record
        end
        record = {scope = scope, key = key, bindings = {}, inputs = inputs, group = group, itemId = entry.itemId}
        entries[key] = record
        local returned = waiting and entry.owned and inputs.returnedMarks and inputs.returnedMarks[scope]
        if returned and returned[key] then
            record.mark, record.origin = returned[key], "retained"
        elseif not waiting then
            if oldOffer then rating:InvalidateMigratedBadge(scope, oldOffer, "candidate effect", scope, key) end
            record.mark, record.witnessGUID = rating:ReadBadge(scope, key, singleton, nil, checkStorageEffects, group == "Ring" and entry)
            if record.mark == nil and inputs.restorableEffectScopes then
                record.mark, record.witnessGUID = rating:ReadMigratedBadge(inputs, group, scope, key, singleton, oldOffer, checkStorageEffects, group == "Ring" and entry)
            end
            if record.mark == nil and not effects and inputs.encounter == "///" then
                record.mark, record.witnessGUID = rating:ReadPreviousBadge(inputs, group, key, singleton, checkStorageEffects, group == "Ring" and entry)
            end
            if record.mark ~= nil then record.origin = "saved" end
            if record.mark == nil and entry.owned and entry.link then
                local cached = cachedStorage(entry)
                if cached and cached.ready and storageContextMatches(cached) then
                    record.mark = portableMark(cached.mark) or false
                    record.assessments, record.assessmentKey = cached.assessments, cached.assessmentKey
                end
            end
        end
    end
    if record.inputs ~= inputs and record.inputs.legacyCommon ~= inputs.legacyCommon and record.mark ~= nil then
        record.mark = record.mark and portableMark(record.mark) or false
        record.assessments, record.assessmentKey = nil, nil
    end
    if record.inputs ~= inputs then record.pending, record.comparisons, record.dispatched = nil, nil, nil end
    record.inputs = inputs
    return record
end

local function decisionEntry(entry, record)
    entry.defenseUnconfirmed = entry.defenseUnconfirmed or record.defenseUnconfirmed
    if record.assessments then entry.assessments, entry.assessmentKey = record.assessments, record.assessmentKey end
    return record.mark and exactMark(record.mark, entry)
end

local function publishDecision(record, entry, mark, origin)
    if record.mark ~= nil then return end
    record.origin, record.pending, record.comparisons = origin or "comparison", nil, nil
    record.defenseUnconfirmed = entry.defenseUnconfirmed
    record.mark, record.assessments, record.assessmentKey = mark or false, entry.assessments, entry.assessmentKey
    if not entry.defenseUnconfirmed and not record.inputs.waiting.all and not record.inputs.waiting[record.group] then
        rating:SaveBadge(record.scope, record.key, mark and portableMark(mark) or false, entry.owned)
    end
    for binding, publish in pairs(record.bindings) do
        if binding.decision == record then publish() end
    end
end

local function observeDecision(row, record)
    if not observer or not observer.rows[row] then return end
    observer:Stage(row, "eligible")
    observer:Stage(row, "origin", record.origin)
    if record.mark ~= nil then
        observer:Stage(row, "facts")
        if record.mark then observer:Stage(row, "glyph", badgeGlyph(record.mark)) end
        observer:Stage(row, "verdict", record.mark ~= false)
    elseif record.pending and next(record.pending) then
        observer:Stage(row, "client")
        observer:Stage(row, "pending", "itemDataPending")
    elseif record.pending then observer:Stage(row, "pending", "comparisonUnavailable")
    elseif record.dispatched then
        observer:Stage(row, "dispatched")
        observer:Stage(row, "pending", "comparisonRunning")
    elseif record.queued then
        observer:Stage(row, "queued")
        observer:Stage(row, "pending", "comparisonQueued")
    else
        observer:Stage(row, "pending", "badgeVerdictPending")
    end
end

local function observeBindings(record)
    if not observer then return end
    for binding in pairs(record.bindings) do
        local row = binding.badgeRow
        local exposure = observer.rows[row]
        if exposure and exposure.dependency == record then observeDecision(row, record) end
    end
end

applyTooltipEvidence = function(evidence)
    local entry = evidence.entry
    if evidence.owned ~= ui.currentOwned or evidence.revision ~= addon.ForeverScoring.revision
        or not samePlayerContext(evidence.player, addon:GetTooltipPlayerContext()) then return true end
    if not inputsCurrent(badgeInputs) or badgeInputs.cachePending or badgeInputs.directBadgeStore then return end
    if entry.remoteBank then
        if not liveStorageEntry(entry, addon:GetAccountDB().profile.gearHighlights) then return true end
    elseif not storageBindingMatches(entry, entry.bag, entry.slot) then
        return true
    end
    local record = decisionFor(entry)
    if not record or record.mark ~= nil then return true end
    record.comparisons = record.comparisons or {}
    for spec, result in pairs(evidence.results) do record.comparisons[spec] = result end
    local verdict = {ready = true, assessments = {}}
    local player = badgeInputs.player
    for _, spec in ipairs(player.specs) do
        if isBadgeSpec(spec) and not badgeInputs.data.profiles[player.class .. "/" .. spec.name] then verdict.ready = false end
    end
    for _, spec in ipairs(player.specs) do
        if isBadgeSpec(spec) then
            considerStorage(verdict, spec, record.comparisons[spec.name], nil, entry, player, player.guidePhase)
            if verdict.current then break end
        end
    end
    local mark, ready = storageVerdict(verdict, entry)
    if ready then
        -- A completed negative belongs to the hovered copy too. Bind
        -- it now so a recycled slot cannot retain the previous icon.
        local unbound = not next(record.bindings)
        publishDecision(record, entry, mark, "tooltip")
        -- A host can have identified the row before the background pass
        -- reaches its binding. Recheck just this visible copy now.
        if unbound then
            for row, state in pairs(visibleSources[entry.sourceId] or {}) do
                if shown(row) and state.decision ~= record then retryVisible(row, state) end
            end
        end
    end
    return true
end

function highlights:PublishStorageComparison(source, context, spec, result, offer, player, revision)
    if not BigBiSListData.guide_index or not isBadgeSpec(spec) or not assessmentReady(result)
        or context.owned ~= ui.currentOwned or revision ~= addon.ForeverScoring.revision then return end
    local copy = context.storageCopies[source]
    local bag, slot = source:match("^(-?%d+):(%d+)$")
    if not copy or not bag then return end
    bag, slot = tonumber(bag), tonumber(slot)
    local kind = copy.state == "bank" and "bank" or "bags"
    local entry = offer and offer.remoteBank and offer or {owned = true, kind = kind, sourceId = source, bag = bag,
        slot = slot, itemId = copy.entry.item_id, link = copy.item_link, guid = copy.entry.guid}
    local evidence = tooltipEvidence[source]
    if not evidence or evidence.owned ~= context.owned or evidence.revision ~= revision then
        evidence = {entry = entry, owned = context.owned, revision = revision, player = player, results = {}}
    end
    evidence.results[spec.name] = result
    if applyTooltipEvidence(evidence) then tooltipEvidence[source] = nil
    else
        tooltipEvidence[source] = evidence
        refreshDecisionBindings()
        -- Finish the hovered copy's input check before secondary tooltip
        -- projections. The rest of the panel keeps its usual priority.
        if not self.inputJob.bindingRows then
            self.inputJob.hoverSource = source
            self.inputJob.priority, self.inputJob.adviceBackground = -5.5, nil
        end
    end
end

local function restoreUnavailableStorageAdvice(item, inputs, current, checkpoint)
    local store = addon:GetCharacterDB().guideComparisons
    local comparisons = type(store) == "table" and store.comparisons
    if type(comparisons) ~= "table" or not next(comparisons) then return end
    local scope = rating:AdviceScope(inputs.owned, inputs.player, item)
    local records = scope and rating:SavedScopeRecords(store, scope)
    if type(records) ~= "table" then return end
    local key = rating:SavedInputKey(item.kind, item.sourceId, item.link, item.guid)
    if type(records[key]) ~= "table" then return end
    local saved, dependencies = rating:ReadAdvice(inputs.owned, scope, key, current, checkpoint, item)
    if not saved or saved.unavailable ~= true or saved.mark ~= nil or type(saved.tooltip) ~= "table" then return end
    local warm = highlights.warm
    if warm and warm.owned == inputs.owned and adviceCurrent(warm) then
        warm.earlyAdvice = warm.earlyAdvice or {}
        warm.earlyAdvice[key] = {saved = saved, dependencies = dependencies}
    end
    return true
end

requestDecision = function(entry, binding, publish)
    local record = decisionFor(entry)
    if record ~= binding.decision then unsubscribe(binding) end
    if not record then return end
    local exposure = observer and entry.row and observer.rows[entry.row]
    if exposure and not entry.remoteBank then
        observer:Present(exposure.panel.frame, entry.kind, entry.row, exposure.source, exposure.link, exposure.guid,
            exposure.panel.viewport, record)
        observeDecision(entry.row, record)
    end
    binding.decision, binding.badgeRow, record.bindings[binding] = record, entry.row, publish
    if record.mark ~= nil then return record end
    local inputs = badgeInputs
    -- The equipped loadout is a shared input for these personal verdicts.
    -- Its ownership publication rebinds the row once the item is readable.
    if entry.owned and hasUnreadableEquipment(inputs.owned) then return record end
    if record.queued == inputs or record.pending then return record end
    record.queued = inputs
    if entry.row then observeDecision(entry.row, record) end
    inputs.requests = inputs.requests or {}
    local group = record.group
    local queue = inputs.requests[group]
    if queue then
        queue[#queue + 1] = {entry, record}
        return record
    end
    queue = {{entry, record}}
    inputs.requests[group] = queue
    -- Visible replacements for the changed worn slot are ready to compare
    -- alongside indirect changes such as hit-cap-sensitive trinkets.
    local changedWornSlot = inputs.wornChangedGroups and inputs.wornChangedGroups[group]
    local priority = not entry.owned and -5 or changedWornSlot and -4.5 or inputs.changedGroups[group] and -4 or -3
    local job = rating:QueueWork(priority, function(step)
        local batch
        for _, request in ipairs(queue) do
            local item, decision = request[1], request[2]
            if decision.mark == nil and next(decision.bindings) then
                decision.dispatched = true
                observeBindings(decision)
                local function current()
                    return badgeInputs == inputs and inputsCurrent(inputs) and next(decision.bindings) ~= nil
                end
                local restored = item.owned and restoreUnavailableStorageAdvice(item, inputs, current, step)
                if restored then
                    if current() and decision.mark == nil then
                        -- The completed tooltip verified the same unavailable inputs.
                        -- Keep this decision distinct from a settled negative badge.
                        decision.origin, decision.pending = "saved", {}
                        observeBindings(decision)
                    end
                elseif current() and decision.mark == nil then
                    batch = batch or newBatch(inputs.player, inputs.owned)
                    batch.pending = {}
                    local mark, ready
                    if item.owned then mark, ready = rankStorage(batch, item, step, true, decision)
                    else mark, ready = rankOffers(batch, item, true) end
                    step(.17)
                    if decisionFor(item) == decision then
                        if ready then publishDecision(decision, item, mark)
                        else
                            decision.pending = batch.pending
                            observeBindings(decision)
                            if next(batch.pending) then ui:QueueStatLoads(batch.pending) end
                        end
                    end
                end
                decision.dispatched = nil
            end
            step()
        end
    end, function()
        if badgeInputs ~= inputs or not inputsCurrent(inputs) then return false end
        for _, request in ipairs(queue) do
            if next(request[2].bindings) then return true end
        end
        return false
    end, nil, false, function(finished)
        inputs.requests[group] = nil
        for _, request in ipairs(queue) do
            if request[2].queued == inputs then request[2].queued, request[2].dispatched = nil, nil end
        end
        if finished.state == "cancelled" and badgeInputs == inputs and not inputsCurrent(inputs)
            and highlights:HasVisibleBindings() then
            refreshDecisionBindings(true)
        end
    end)
    job.visibleBadge = true
    job.badgeBoostMs = not entry.owned and 4.25 or inputs.wornChanged and 4 or nil
    rating:TagWork(job, "storage or offer decision", entry.kind, group)
    highlights:ConfigureBadgeJob(job, "comparison")
    return record
end

local function bindCachedBank(row, state, details, immediate)
    local bank = addon.BaganatorBank
    local copies, panel, reason = bank:Locate(row, details)
    local link = details and read(details.itemLink, "string")
    local id = itemIdFromLink(link)
    local source = copies and copies[1].source
    local pane = panel and panel.Character
    if state.link ~= link or state.panel ~= panel or state.source ~= source then
        unsubscribe(state)
        clearMark(row, true, immediate)
    elseif state.bankCopies ~= copies then
        unsubscribe(state)
    end
    state.bankCopies = copies
    state.panel, state.viewport, state.link = panel, pane and pane.ScrollBox, link
    bindSource(row, state, source)
    if not panel then
        if observer then observer:Release(row, "ownerChanged") end
        return false
    end
    local position = source and badgeInputs and badgeInputs.positions[source]
    local bound = offers[row]
    if bound and bound.remoteBank and bound.sourceId and bound.link == link then
        source = bound.sourceId
        position = badgeInputs and badgeInputs.positions[source]
    end
    local exposure = observer and observer:Present(panel, "bank", row, source, link, position and position.guid, state.viewport)
    if exposure and reason then exposure.data.outcome = reason end
    if addon:GetAccountDB().profile.gearHighlights.bank == false or id and not rating:IsPotentialGear(id, link) then
        clearMark(row, true, immediate)
        if observer then observer:Stage(row, "ineligible") end
        return false
    end
    if observer then observer:Stage(row, "eligible") end
    if not id then
        clearMark(row, true, immediate)
        return
    end
    local inputs = badgeInputs
    local dirty = ui.ownershipDirty and ui.ownershipDirty.badgeGroups
    if dirty and (not state.decision or dirty[state.decision.group]) then reason = "bankInputsPending" end
    if copies and not inputsCurrent(inputs) then
        refreshDecisionBindings()
        reason = "bankInputsPending"
    end
    local winner, settled, missing = nil, nil, reason
    if copies and not missing then
        state.members = state.members or {}
        for _, copy in ipairs(copies) do
            local position = inputs.positions[copy.source]
            if not position or not rating:SameExactItemLink(id, position.link, copy.link) then
                missing = "bankHistoryMismatch"
            else
                local member = state.members[copy.source] or {}
                state.members[copy.source] = member
                local entry = {owned=true, remoteBank=true, kind="bank", row=row, widget=state.widget, panel=panel,
                    sourceId=copy.source, bag=copy.bag, slot=copy.slot, itemId=id, link=link, guid=position.guid}
                local record = requestDecision(entry, member, function()
                    if shown(row) then retryVisible(row, state) end
                end)
                if record then
                    entry.decision = record
                    settled = settled or entry
                    if record.mark and not winner then winner = entry end
                end
                if not record or record.mark == nil then missing = missing or "bankVerdictPending" end
            end
        end
    end
    if winner or settled and not missing then
        local entry = winner or settled
        state.decision = entry.decision
        if observer then
            observer:Present(panel, "bank", row, entry.sourceId, link, entry.guid, state.viewport, entry.decision)
            observeDecision(row, entry.decision)
        end
        if not winner then clearMark(row, true, immediate) end
        offers[row] = entry
        if winner then display(decisionEntry(entry, entry.decision), false, immediate) end
        if (not bound or bound.sourceId ~= entry.sourceId or bound.decision ~= entry.decision)
            and addon.ScheduleItemTooltipRefresh and shown(GameTooltip) then
            local owner = call(GameTooltip.GetOwner, GameTooltip)
            if addon.IsReadableValue(owner) and owner == row then
                addon:ScheduleItemTooltipRefresh(id, true, GameTooltip, function()
                    local current = highlights:GetTooltipOffer(row, id, link)
                    return current and current.sourceId == entry.sourceId and current.decision == entry.decision
                end)
            end
        end
        return winner ~= nil
    else
        state.decision = settled and #copies == 1 and settled.decision or nil
        if exposure then exposure.data.outcome = missing or "bankHistoryUnavailable" end
        if state.decision then observeDecision(row, state.decision) end
    end
    clearMark(row, true, immediate)
    if settled and #copies == 1 then offers[row] = settled end
    -- There is no eligible exact copy until the two saved histories agree.
    -- Syndicator or the bank's next host draw will reevaluate the row.
    if missing == "bankHistoryMismatch" or missing == "bankGroupUnconfirmed" or missing == "ambiguousBankCopy"
        or missing == "bankHistoryUnavailable" then return false end
end

-- The callback can run before either Syndicator or the client has a location.
-- Read current physical facts again after every suspension, including recovery.
local function bindButton(row, state, details, immediate)
    local managed = state.widget ~= nil
    local bag, slot, location, expected, expectedGUID
    if managed then
        if details ~= row.BGR then return false end
        details = read(details, "table")
        state.details = details
        if state.cached then return bindCachedBank(row, state, details, immediate) end
        bag, slot, location = managedPosition(row, state, details)
        expected = details and read(details.itemLink, "string")
        expectedGUID = details and read(details.guid, "string")
    else bag, slot = storagePosition(row, state.kind) end
    local source = bag and slot and slot > 0 and bag .. ":" .. slot
    -- Recheck the physical identity when a pending binding is resumed.
    state.awaiting, state.owned = nil, nil
    local link, linkReadable
    if source then link, linkReadable = storageLink(bag, slot) end
    -- A known non-gear link cannot produce an offer. Keep the normal binding
    -- path for any change in the visible slot, link or host GUID.
    if managed and immediate and link and expected == link and state.source == source and state.nonGearLink == link
        and expectedGUID == state.guid and not state.decision and not offers[row] and not marks[row]
        and not pendingButtons[row] then return false end
    local id = state.link == link and state.itemId or itemIdFromLink(link)
    local guid = id and ui:GetStorageItemGUID(bag, slot, location)
    local kind = state.kind or (bag and bag >= 0 and bag <= ui:GetLastCarriedBagID() and "bags" or "bank")
    local enabled = addon:GetAccountDB().profile.gearHighlights[kind] ~= false
    local dirty = ui.ownershipDirty and ui.ownershipDirty.badgeGroups
    local previous = state.decision
    local offer = offers[row]
    -- Item events release pending decisions explicitly. A layout of the
    -- same verified copy can reuse its unavailable result or existing wait.
    local mark = marks[row]
    if managed and immediate and enabled and not state.ineligible and source and link and expected == link
        and source == state.source and link == state.link and guid == state.guid and liveGUIDMatches(expectedGUID, guid)
        and (kind ~= "bank" or ui.personalBankOpen) and previous and offer
        and offer.decision == previous and state.inputs == badgeInputs and (not dirty or previous.group and not dirty[previous.group])
        and (previous.mark == false or previous.mark and mark or previous.pending and not mark) and inputsCurrent(badgeInputs) then
        if mark and mark.situation then display(mark, false, immediate) end
        return not not previous.mark
    end
    if observer and state.panel then
        observer:Present(state.panel, kind, row, source, link or expected, guid, state.viewport)
        if not link and (expected or not linkReadable) then observer:Stage(row, "client") end
    end
    local confirmedGUID = guid and state.decision and state.decision.witnessGUID == guid
        and source == state.source and link == state.link
    local changed = source ~= state.source or link ~= state.link or guid ~= state.guid and not confirmedGUID
    if changed then
        state.waitingItem, state.waitingForLink = nil, nil
        unsubscribe(state)
        clearMark(row, state.link ~= link or state.guid ~= guid, immediate)
    end
    state.bag, state.slot, state.guid, state.link, state.itemId = bag, slot, guid, link, id
    bindSource(row, state, source)
    if id then state.waitingForLink = nil end
    local disabled = state.ineligible or (state.kind or source) and not enabled or source and kind == "bank" and not ui.personalBankOpen
    local nonGear = not disabled and id and not rating:IsPotentialGear(id, link)
    state.nonGearLink = nonGear and link or nil
    if disabled or nonGear then
        clearMark(row, true, immediate)
        pendingButtons[row] = nil
        if observer then observer:Stage(row, "ineligible") end
        return false
    end
    if not source or not id or managed and (expected and not rating:SameExactItemLink(id, link, expected)
        or not expected and not (state.live and details and read(details.itemID, "number") == id)
        or not liveGUIDMatches(expectedGUID, guid)) then
        clearMark(row, true, immediate)
        -- When only BGR's link is missing, a fresh widget pass lets its
        -- owner fetch the exact link after native data becomes readable.
        if managed and id and not expected and details and read(details.itemID, "number") == id
            and (state.recoverySource ~= source or state.recoveryLink ~= link) then
            state.recoverySource, state.recoveryLink = source, link
            redrawCorners(immediate)
        end
        local pendingId = details and read(details.itemID, "number") or itemIdFromLink(expected)
        if source and not id then
            if not pendingId then
                local getter = C_Container and C_Container.GetContainerItemID or GetContainerItemID
                local ok, value = pcall(getter, bag, slot)
                if ok and addon.IsReadableValue(value) then
                    pendingId = read(value, "number")
                    if linkReadable and value == nil then
                        pendingButtons[row] = nil
                        if observer then observer:Stage(row, "ineligible") end
                        return false
                    end
                end
            end
            -- Client and host data both resume through their own events.
            if pendingId or not linkReadable then
                pendingButtons[row] = state
                state.waitingForLink = true
                if pendingId and state.waitingItem ~= pendingId then
                    state.waitingItem = pendingId
                    -- An unreadable slot link can coexist with cached item facts.
                    -- Retry the slot on a host update or matching load event.
                    requestStorageItemData(pendingId)
                end
                if observer then
                    observer:Stage(row, "eligible")
                    observer:Stage(row, "client")
                    observer:Stage(row, "pending", "itemLinkPending")
                end
                return
            end
        end
        if observer then observer:Stage(row, "pending", "buttonBindingPending") end
        pendingButtons[row] = state
        return
    end
    if observer then observer:Stage(row, "eligible") end
    local owned = ui.currentOwned
    local copies = kind == "bags" and owned and owned.carriedSlots
    if copies then
        local copy = copies[bag] and copies[bag][slot]
        local recoveringGUID = copy and not copy.guid and guid and C_Item and C_Item.GetItemGUID
        if recoveringGUID and not confirmedGUID and inputsCurrent(badgeInputs) then
            local position = badgeInputs.positions[source]
            if position and badgeInputs.copyCounts[position.exact] == 1 then
                local saved = decisionFor({owned=true, kind=kind, itemId=id, link=link, sourceId=source, guid=guid})
                confirmedGUID = saved and saved.mark ~= nil
            end
        end
        if not copy or copy.item_id ~= id or not owned.locationReadability[source]
            or not rating:SameExactItemLink(id, copy.item_link, link) or not storageGUIDMatches(copy.guid, guid)
            or recoveringGUID and not confirmedGUID then
            clearMark(row, true, immediate)
            if observer then observer:Stage(row, "pending", "ownershipPending") end
            ui:QueueOwnershipCheck("visible bag slot", slot, bag)
            pendingButtons[row] = state
            return
        end
        if recoveringGUID then ui:QueueOwnershipCheck("visible bag slot", slot, bag) end
    end
    pendingButtons[row], state.recoverySource, state.recoveryLink = nil, nil, nil
    state.waitingItem = nil
    local position = badgeInputs and badgeInputs.positions[source]
    local group = state.decision and state.decision.group or position and position.group
    if dirty and (not group or dirty[group]) then
        clearMark(row, true, immediate)
        if observer then observer:Stage(row, "pending", "ownershipPending") end
        return
    end
    local priorOffer = not changed and offers[row]
    local reconciling = badgeInputs and highlights.reconcilingOwned == badgeInputs.owned
    if badgeInputs and (reconciling or dirty and badgeInputs.owned == owned) and group
        and priorOffer and priorOffer.owned and priorOffer.sourceId == source and marks[row] and not badgeInputs.stale
        and badgeInputs.talents == addon.ForeverScoring.talentSignature and badgeInputs.defense == ui.defenseSignature
        and samePlayerContext(badgeInputs.player, addon:GetTooltipPlayerContext()) then
        -- The event identifies the changed equipment group. Preserve the
        -- existing glyph until verified ownership can test its wider inputs.
        local decision = state.decision or decisionFor(priorOffer, badgeInputs)
        if decision then
            decision.mark = portableMark(marks[row])
            state.decision, priorOffer.decision = decision, decision
        end
        if reconciling then refreshDecisionBindings() end
        return true
    end
    if not inputsCurrent(badgeInputs) then
        if refreshDecisionBindings then refreshDecisionBindings() end
        -- Baganator may request the same bound copy synchronously after
        -- learning of an unowned reference. Keep only an earned current
        -- verdict while the input job rechecks the catalogue and bindings.
        local mark = priorOffer and marks[row]
        if mark and mark.currentOwnedComparison and not mark.situation and not dirty and not reconciling
            and priorOffer.owned and priorOffer.sourceId == source and badgeInputs and badgeInputs.owned == owned
            and state.decision and state.decision == priorOffer.decision and inputContextCurrent(badgeInputs)
            and addon.BadgeDependencies:OnlyUnownedAdditions(badgeInputs) then return true end
        local retained = not changed and badgeInputs and not badgeInputs.stale
            and highlights.reconcilingOwned == badgeInputs.owned
            and badgeInputs.talents == addon.ForeverScoring.talentSignature and badgeInputs.defense == ui.defenseSignature
            and samePlayerContext(badgeInputs.player, addon:GetTooltipPlayerContext()) and state.decision
        if retained and retained.mark ~= nil and offers[row] and offers[row].decision == retained
            and (retained.mark == false or marks[row]) then
            -- The host has presented exactly the same bound copy again while
            -- the ownership transaction is in progress. Reconciliation below
            -- releases affected decisions before publishing the new snapshot.
            return retained.mark ~= false
        end
    else
        local previous = not changed and state.decision
        if previous and state.inputs == badgeInputs and previous.mark ~= nil and offers[row]
            and offers[row].decision == previous and (previous.mark == false or marks[row]) and (not managed or immediate) then
            observeDecision(row, previous)
            if managed and marks[row] and marks[row].situation then display(marks[row], false, immediate) end
            if not managed and previous.mark and overlays[row] then overlays[row]:Show() end
            return previous.mark ~= false
        end
        local entry = {itemId = id, link = link, sourceId = source, guid = guid, kind = kind,
            owned = true, bag = bag, slot = slot, row = row, widget = state.widget, panel = state.panel}
        local record = requestDecision(entry, state, function()
            if shown(row) then retryVisible(row, state) end
        end)
        if record then
            state.inputs = badgeInputs
            entry.decision = record
            local mark = decisionEntry(entry, record)
            if mark then offers[row] = entry; display(mark, false, immediate)
            else clearMark(row, true, immediate); offers[row] = entry end
            if record.mark ~= nil then return record.mark ~= false end
            if record.pending and not next(record.pending) then return false end
            return
        end
        if state.decision then
            clearMark(row, true, immediate)
            return
        end
    end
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
    if observer then observer:Stage(row, "pending", "badgeInputsPending") end
end

retryVisible = function(row, state)
    state.pendingDraw = nil
    return bindButton(row, state, state.widget and row.BGR, false)
end

local function schedulePendingBindingRetry()
    local active = highlights.pendingBindingWork
    if active then
        if active.slices then active.recheck = true end
        return
    end
    local job = rating:QueueWork(1, function(checkpoint)
        local pending = {}
        for row, state in pairs(pendingButtons) do pending[row] = state end
        for row, state in pairs(pending) do
            checkpoint()
            if pendingButtons[row] == state and shown(row) then retryVisible(row, state) end
        end
    end, function() return next(pendingButtons) ~= nil end, nil, false, function(finished)
        highlights.pendingBindingWork = nil
        if finished.state == "completed" and finished.recheck and next(pendingButtons) then
            schedulePendingBindingRetry()
        end
    end)
    job.stepReserveMs, job.notBeforeFrame = .12, GetTime()
    highlights.pendingBindingWork = rating:TagWork(job, "pending storage bindings", "storage event", "visible rows")
end

refreshDecisionBindings = function(inputsChanged)
    local inUse = highlights:HasRefreshConsumer()
    local active = highlights.inputJob
    if active then
        if inputsChanged and active.slices then active.rebind = true end
        if inUse then active.priority, active.adviceBackground = math.min(-4, active.priority), nil end
        return
    end
    highlights.inputJob = rating:QueueWork(inUse and -4 or 2, function(step)
        if not inputsCurrent(badgeInputs) then
            local first = prepareInputs()
            if first then
                -- Leave the rest of this draw to the host. The work frame will index the ledger.
                rating.work.notBeforeFrame = GetTime()
                coroutine.yield()
            end
        elseif badgeInputs.cachePending then
            local inputs = badgeInputs
            local _, status = rating:PrepareBadgeCache()
            if badgeInputs == inputs then inputs.cachePending = status end
        end
        -- A cold native panel has no row subscriptions until this pass.
        -- Keep the hover priority until its exact source has been bound.
        local deferred = {}
        for panel, pending in pairs(nativeBindingsPending) do deferred[panel] = pending end
        for panel, pending in pairs(deferred) do
            if nativeBindingsPending[panel] == pending then
                if observer then observer:NativeBindingStarted(panel) end
                highlights:BindWarmStorage(panel, "bags", step)
                if nativeBindingsPending[panel] == pending then nativeBindingsPending[panel] = nil end
            end
        end
        rating.work.bindingRows = true
        if rating.work.hoverSource then
            rating.work.hoverSource, rating.work.priority = nil, -4
        end
        local first = badgeInputs
        if first and first.directBadgeStore then
            local status
            if inputsCurrent(first) then
                local _, cacheStatus = rating:PrepareBadgeCache()
                status = cacheStatus
            end
            if badgeInputs == first and inputsCurrent(first) then
                rating:GetGearSnapshotKey(first.owned)
                if badgeInputs == first and inputsCurrent(first) then
                    first.directBadgeStore, first.cachePending = nil, status
                    prepareDependentBadgeInputs(first)
                    applyPendingTooltipEvidence()
                else
                    rating.work.rebind = true
                end
            else
                rating.work.rebind = true
            end
        end
        local visible = {}
        for _, bindings in pairs(visibleSources) do
            for row, state in pairs(bindings) do visible[row] = state end
        end
        for row, state in pairs(baganatorItems) do
            if state.cached and state.active and not state.source then visible[row] = state end
        end
        for row, state in pairs(visible) do
            step(.17)
            if shown(row) and (nativeItems[row] == state or baganatorItems[row] == state) then retryVisible(row, state) end
        end
        if bindOffers then
            for kind in pairs(collectors) do
                step(.17)
                bindOffers(kind)
            end
        end
    end, function() return true end, nil, false, function(job)
        highlights.inputJob = nil
        -- An ownership or fact update may arrive after this job read its inputs.
        if job.rebind and job.state == "completed" and highlights:HasRefreshConsumer() then refreshDecisionBindings() end
    end)
    highlights.inputJob.adviceBackground = not inUse
    rating:TagWork(highlights.inputJob, "badge inputs", "gear or source changed", "owned inputs")
    highlights:ConfigureBadgeJob(highlights.inputJob, "inputs")
end

bindOffers = function(kind, only)
    local collect = collectors[kind]
    if not collect then return end
    local rows, present = {}, {}
    local settings = addon:GetAccountDB().profile.gearHighlights
    if kind ~= "equipment" or settings.equipment ~= false then collect(rows, only) end
    for _, item in ipairs(rows) do
        local row = item.row
        present[row] = true
        local entry = offerBindings[row]
        if not entry or not sameOffer(item, entry) then
            if entry then
                addon:InvalidateOfferTooltip(entry, item)
                unsubscribe(entry)
            end
            clearMark(row, true)
            entry = item
            offerBindings[row] = entry
            if GameTooltip and GameTooltip.__bigBisDisplayOwner == row then addon:RefreshDisplayHover(row) end
        end
        if settings[kind] == false then
            if entry.decision then unsubscribe(entry) end
            clearMark(row, true)
        elseif entry.link then
            local function paint()
                local record = entry.decision
                if record and record.mark ~= nil and checkOffer(entry) and decisionFor(entry) == record then
                    if observer then observer:Stage(row, "facts"); observer:Stage(row, "verdict", record.mark ~= false) end
                    local mark = decisionEntry(entry, record)
                    if mark then display(mark, settings.animate ~= false) else clearMark(row, true) end
                    offers[row] = entry
                end
            end
            local record = requestDecision(entry, entry, paint)
            if record and record.mark ~= nil then paint()
            elseif not inputsCurrent(badgeInputs) then refreshDecisionBindings() end
            if entry.decision and entry.decision.mark == nil then clearMark(row, true) end
        elseif entry.itemId and not entry.identityRequested and rating:IsPotentialGear(entry.itemId) then
            entry.identityRequested = true
            highlights:RequestOfferIdentity(entry.itemId)
        end
    end
    local function retire(row, entry)
        if entry and entry.kind == kind and not present[row] then
            addon:InvalidateOfferTooltip(entry)
            unsubscribe(entry)
            offerBindings[row] = nil
            clearMark(row, true)
        end
    end
    if only then retire(only.row, offerBindings[only.row])
    else for row, entry in pairs(offerBindings) do retire(row, entry) end end
end

local function waitForWarmTooltip(warm, id)
    warm.tooltipWaiters = warm.tooltipWaiters or {}
    warm.tooltipWaiters[id] = true
end

-- Formats 5 and 6 have the same input and mark contract. Only an unranked,
-- non-equipped item outside set transitions can reuse its old text.
local function compatibleAdviceText(warm, entry)
    if entry.kind == "equipment" then return false end
    local inventory = rating.snapshot == warm.owned and rating.inventory
    local copy = inventory and inventory.bySource[entry.sourceId]
    local group = copy and not copy.status and rating:GetComparisonGroup(copy.facts)
    if not group then return false end
    if not warm.setGroups then
        local groups = {}
        for _, instance in ipairs(inventory.copies) do
            local facts = instance.facts
            if facts and (facts.set_id or facts.set_key or facts.effect_set) then
                local slot = rating:GetComparisonGroup(facts)
                if slot then groups[slot] = true end
            end
        end
        warm.setGroups = groups
    end
    if warm.setGroups[group] then return false end
    local player = warm.player
    local filters = addon:GetAccountDB().profile.tooltips.specFilters
    local enabled = type(filters) == "table" and filters[player.class]
    for _, spec in ipairs(player.specs) do
        if type(filters) ~= "table" or type(enabled) == "table" and enabled[spec.name] then
            local evidence = rating:GetPublishedSituations(player.class, spec.name, player.guidePhase or player.phase,
                entry.itemId, entry.link)
            if evidence and evidence.recommendation then return false end
        end
    end
    return true
end

local function readOwnedAdvice(warm, entry, scope, key, current, checkpoint)
    local root = addon:GetCharacterDB().guideComparisons
    if scope and rating.adviceFormatVersion == 7 and rating:HasSavedAdvice() then
        local records = rating:SavedScopeRecords(root, scope)
        if type(records) ~= "table" or not records[key] then
            -- A qualified advice scope already contains every numerical,
            -- character and presentation input. Only the format varies.
            -- Look up records afresh even when the same scope was just used.
            local scopes = warm.previousScopes
            if not scopes or scopes.current ~= scope then
                scopes = {current = scope}
                warm.previousScopes = scopes
            end
            for version = 6, 5, -1 do
                local prior = scopes[version]
                if not prior then
                    prior = rating:AdviceScope(warm.owned, warm.player, entry, version)
                    scopes[version] = prior
                end
                local previous = prior and rating:SavedScopeRecords(root, prior)
                if type(previous) == "table" and previous[key] then
                    local saved, inputs = rating:ReadAdvice(warm.owned, prior, key, current, checkpoint, entry)
                    if saved then
                        if type(saved.tooltip) == "table" and (saved.unavailable or not compatibleAdviceText(warm, entry)) then
                            -- Keep the decision, but never display legacy set
                            -- warnings or blockers that omit the item name.
                            return {decisionOnly=true, mark=saved.mark, assessmentKey=saved.assessmentKey,
                                unavailable=saved.unavailable}, inputs
                        end
                        return saved, inputs
                    end
                    if not current() then return end
                end
            end
        end
    end
    return rating:ReadAdvice(warm.owned, scope, key, current, checkpoint, entry)
end

function highlights:GetWarmTooltip(id, link, owner, info, offer)
    if not link or ui.ownershipUpdating then return end
    local warm = self.warm
    if offer and offer.kind == "quest" then
        local request = self.questRequest
        local live = request and readQuest(true)
        if request and request.owned == ui.currentOwned and samePlayerContext(request.player, addon:GetTooltipPlayerContext())
            and request.revision == addon.ForeverScoring.revision and request.settings == warmSettings()
            and offer.tooltip and request.bindings[offer.row] == offer and sameQuest(request, live)
            and request.selections == live.selections then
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
    local working = warm.job and not warm.job.finished
    local building = working and sourceId and warm.buildingSource == sourceId
    local function stillBound(candidate)
        if not rating:SameExactItemLink(id, link, candidate.link) then return false end
        if offer and offer.remoteBank then
            return candidate.kind == "bank" and not ui.pendingPersonalBankScan and offer.sourceId == sourceId
                and storageGUIDMatches(candidate.guid, offer.guid) and offer.decision == decisionFor(offer)
                and liveStorageEntry(offer, addon:GetAccountDB().profile.gearHighlights)
        elseif candidate.kind == "equipment" then
            return rating:SameExactItemLink(id, link, call(GetInventoryItemLink, "player", candidate.slot))
        end
        return storageBindingMatches(candidate, candidate.bag, candidate.slot)
    end
    if entry and not stillBound(entry) then return end
    local tooltip = entry and entry.tooltip
    local decisionOnly = entry and entry.decisionOnly
    local bound = offer and offer.owned and offer.sourceId == sourceId and offer
    if not tooltip and not bound and getter == "GetInventoryItem" and sourceId then
        for key, copy in pairs(warm.owned.equippedSlots or {}) do
            if copy.slotId == args[2] and copy.item_id == id then
                bound = {kind = "equipment", sourceId = sourceId, equippedKey = key, slot = copy.slotId,
                    link = copy.item_link, guid = copy.guid}
                break
            end
        end
    end
    if not tooltip and not bound and getter == "GetBagItem" and sourceId and args then
        local bag, slot = read(args[1], "number"), read(args[2], "number")
        local bags = warm.owned.carriedSlots
        local copy = bag and slot and bags and bags[bag] and bags[bag][slot]
        if copy and copy.item_id == id and warm.owned.locationReadability[sourceId] then
            bound = {kind = "bags", sourceId = sourceId, bag = bag, slot = slot, itemId = id,
                link = copy.item_link, guid = copy.guid}
        end
    end
    if not tooltip and not decisionOnly and bound and stillBound(bound) and rating.snapshot == warm.owned and rating.inventory then
        local scope = warm.scope or rating:AdviceScope(warm.owned, warm.player, bound)
        local key = scope and rating:SavedInputKey(bound.kind, sourceId, bound.link, bound.guid)
        if key then
            warm.earlyAdvice = warm.earlyAdvice or {}
            local verified = warm.earlyAdvice[key]
            if not verified then
                local function current() return adviceCurrent(warm) and stillBound(bound) end
                local saved, dependencies = readOwnedAdvice(warm, bound, scope, key, current)
                if saved and (saved.decisionOnly or type(saved.tooltip) == "table") then
                    verified = {saved = saved, dependencies = dependencies}
                    warm.earlyAdvice[key] = verified
                end
            end
            tooltip = verified and verified.saved.tooltip
            decisionOnly = verified and verified.saved.decisionOnly
        end
    end
    if not tooltip then
        if working and sourceId and warm.positions and warm.positions[sourceId] then
            warm.nextSource = sourceId
            if warm.job then warm.job.priority = 0 end
            building = true
        end
        if building then waitForWarmTooltip(warm, id) end
        return nil, building, decisionOnly
    end
    if entry and not entry.firstHover and warm.progress then
        entry.firstHover = true
        warm.progress.firstHovers = warm.progress.firstHovers + 1
    end
    if building then waitForWarmTooltip(warm, id) end
    return tooltip, building
end

-- Validate the first saved draw once using current physical facts. Leave
-- scoring, migrations and indexing the detailed ledger to the dispatcher.
local function restoreVisibleBadgeInputs()
    local job = highlights.inputJob
    if not job or badgeInputs or rating.dispatching or not debugprofilestop then return end
    -- Keep the requested saved viewport in control of startup while it paints.
    if ui:IsWindowRequested() and not ui.hasRenderedContent and rating:HasSavedViews() then return end
    local saved = addon:GetCharacterDB().guideComparisons
    if type(saved) ~= "table" or type(saved.comparisons) ~= "table" or not next(saved.comparisons) then return end
    if not highlights.checkedFirstSavedDraw and not ui.ownershipUpdating
        and not (InCombatLockdown and InCombatLockdown()) then
        highlights.checkedFirstSavedDraw = true
        prepareInputs(true)
        if badgeInputs then return end
    end
    if rating.dispatchedFrame == GetTime() or not rating:HasFrameBudget() then return end
    job.priority, job.adviceBackground, job.restoreOnDraw = -4, nil, true
    rating:DispatchWork()
end

function highlights:BindWarmStorage(panel, kind, checkpoint)
    if not panel.EnumerateValidItems or not shown(panel)
        or kind == "bank" and not ui.personalBankOpen then return end
    local settings = addon:GetAccountDB().profile.gearHighlights
    if settings[kind] == false then return end
    if kind == "bank" and panel.GetActiveBankType then
        local personal = Enum and Enum.BankType and Enum.BankType.Character
        if not personal or read(call(panel.GetActiveBankType, panel), "number") ~= personal then return end
    end
    restoreVisibleBadgeInputs()
    local pending = nativeBindingsPending[panel]
    if kind == "bags" and not checkpoint and not badgeInputs and not storageContext and BigBiSList.isForever then
        if not pending then
            nativeBindingsPending[panel] = {frame = GetTime()}
            if observer then observer:NativeBindingQueued(panel) end
            refreshDecisionBindings(true)
        end
        return
    end
    if not checkpoint and pending then
        nativeBindingsPending[panel] = nil
        if observer then observer:NativeBindingStarted(panel) end
    end
    local function bind(row)
        if checkpoint then
            checkpoint(.17)
            if nativeBindingsPending[panel] ~= pending then return end
        end
        if shown(row) then
            local state = nativeItems[row]
            if not state then
                state = {kind = kind, panel = panel}
                nativeItems[row] = state
                row:HookScript("OnHide", function()
                    releaseStorageRow(row, state)
                end)
                row:HookScript("OnShow", function() retryVisible(row, state) end)
            end
            state.panel = panel
            bindButton(row, state, nil, true)
            local job = checkpoint and rating.work
            if job and job.hoverSource and state.source == job.hoverSource then
                job.hoverSource, job.priority = nil, -4
            end
        end
    end
    if kind == "bank" then
        for row in panel:EnumerateValidItems() do bind(row) end
    else
        for _, row in panel:EnumerateValidItems() do bind(row) end
    end
    if observer then observer:Schedule() end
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
                                    badgeAction = assessment.badgeAction, futureBiS = assessment.futureBiS,
                                    situation = assessment.situation, situationOnly = assessment.situationOnly,
                                    publishedGearUse = assessment.publishedGearUse}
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

function highlights:WarmOwnedAdvice(owned, retained)
    if not BigBiSListData.guide_index or not ui.workspacePlan or not owned or ui.ownershipUpdating
        or hasUnreadableEquipment(owned) then return end
    local player = addon:GetTooltipPlayerContext()
    if not player or not player.spec then return end
    local settings = warmSettings()
    if adviceCurrent(self.warm) and self.warm.settings == settings then return end
    if InCombatLockdown and InCombatLockdown() then
        self.warmAfterCombat = {owned = owned, retained = retained}
        return
    end
    self.warmAfterCombat = nil
    local warm = {owned = owned, player = player, revision = addon.ForeverScoring.revision,
        modelRevision = addon.ForeverScoring.adviceModelRevision,
        talents = addon.ForeverScoring.talentSignature, defense = ui.defenseSignature,
        quest = ui.questRevision, access = ui.currentAccess, entries = retained or {}, settings = settings}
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
            else warm.waiting = nil end
        end
        -- The visible badge bindings and the active hover already own
        -- their requests after a set switch. Keep the verified advice scope
        -- for saved first draws without a second tooltip producer.
        if owned.fromSetSwitch then
            warm.progress.expected, warm.settled = 0, true
            return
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
        local function resolve(entry, verdictOnly)
            checkpoint(.16)
            local entryScope = scope or rating:AdviceScope(owned, player, entry)
            local key = rating:SavedInputKey(entry.kind, entry.sourceId, entry.link, entry.guid)
            local direct = entry.kind ~= "equipment" and decisionFor(entry)
            local previous = retained and retained[entry.sourceId]
            local early = warm.earlyAdvice and warm.earlyAdvice[key]
            local saved, dependencies
            if previous then
                saved, dependencies = previous, previous.dependencies
                entry.adviceNeedsSave = previous.adviceNeedsSave
            elseif not early and not entryScope and warm.waiting and rating:HasSavedAdvice() then
                -- ResumeOwnedAdvice retries when the missing facts arrive or
                -- exhaust. Avoid scoring a provisional replacement for a
                -- saved answer before its scope can be checked.
                return {pending = {}}
            elseif early then
                saved, dependencies = early.saved, early.dependencies
                warm.earlyAdvice[key] = nil
            else
                saved, dependencies = readOwnedAdvice(warm, entry, entryScope, key, current, checkpoint)
            end
            local mark, ready, inputs
            batch.pending = {}
            if saved and (saved.decisionOnly or type(saved.tooltip) == "table") then
                entry.decisionOnly = saved.decisionOnly
                entry.tooltip, entry.assessmentKey, mark, ready = saved.tooltip, saved.assessmentKey, saved.mark, true
                if direct and direct.mark ~= nil then mark = decisionEntry(entry, direct) end
                entry.unavailable = saved.unavailable
                entry.dependencies = dependencies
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
                    if direct and direct.mark ~= nil then
                        mark, ready = decisionEntry(entry, direct), true
                    elseif cached and cached.context == context and cached.ready then
                        entry.assessmentKey, entry.assessments = cached.assessmentKey, cached.assessments
                        entry.defenseUnconfirmed = cached.defenseUnconfirmed
                        mark, ready = cached.mark and exactMark(cached.mark, entry), true
                    else mark, ready = rankStorage(batch, entry, checkpoint, verdictOnly, direct) end
                    if ready and current() then
                        warm.entries[entry.sourceId] = entry
                        verdictReady(entry, mark, context)
                        if mark then firstReady() end
                    end
                else ready = true end
            end
            if ready and not entry.unavailable and entry.kind ~= "equipment" and current() then
                local currentDecision = decisionFor(entry)
                if currentDecision and (not direct or direct == currentDecision) then
                    publishDecision(currentDecision, entry, mark, "prepared")
                end
            end
            return {key = key, scope = entryScope, inputs = inputs, mark = mark, ready = ready, pending = batch.pending}
        end
        -- Visible verdicts go first. Defer their richer hover models so one
        -- tooltip forecast cannot hold the remaining visible badges behind it.
        local prepared = {}
        for _, entry in ipairs(roster) do
            if visibleSources[entry.sourceId] then
                warm.job.priority = -1
                checkpoint()
                prepared[entry] = resolve(entry, true)
            end
        end
        warm.job.priority = 2
        prepareQuestHints(warm, checkpoint, batch)
        -- A hover may settle before this producer has an inventory roster.
        local sourceId, itemId, link, guid = addon:GetLiveStorageHover()
        local position = sourceId and warm.positions[sourceId]
        local hovered = position and roster[position]
        if hovered and hovered.itemId == itemId and rating:SameExactItemLink(itemId, link, hovered.link)
            and liveGUIDMatches(hovered.guid, guid) then
            warm.nextSource = sourceId
        end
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
            warm.buildingSource = entry.sourceId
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
            if entry.decisionOnly then
                warm.progress.deferred = (warm.progress.deferred or 0) + 1
            elseif entry.tooltip and (ready or entry.unavailable) and not next(batch.pending) then
                if entry.unavailable then warm.progress.unavailable = warm.progress.unavailable + 1
                else warm.progress.completed = warm.progress.completed + 1 end
                if not entry.unavailable then firstReady() end
                ui:CountPerformance("adviceReady")
                if inputs and not inputs.changed and not entry.defenseUnconfirmed then
                    entry.dependencies, entry.adviceNeedsSave = inputs, true
                end
                -- An unrelated item update can keep a completed tooltip while
                -- cancelling the suspended encoder that was saving it.
                if entry.adviceNeedsSave and not entry.defenseUnconfirmed then checkpoint(.15) end
                if entry.adviceNeedsSave and not entry.defenseUnconfirmed and rating:SaveAdvice(owned, result.scope, key, {tooltip = entry.tooltip,
                    assessmentKey = entry.assessmentKey, mark = ready and portableMark(mark) or nil,
                    unavailable = entry.unavailable}, entry.dependencies, current, checkpoint) then
                    entry.adviceNeedsSave = nil
                end
            else
                warm.progress.unavailable = warm.progress.unavailable + 1
                ui:CountPerformance("adviceUnavailable")
            end
            warm.buildingSource = nil
            if warm.tooltipWaiters then warm.tooltipWaiters[entry.itemId] = nil end
            addon:ScheduleItemTooltipRefresh(entry.itemId)
            ui:QueueStatLoads(batch.pending)
        end
        warm.positions, warm.settled = nil, true
    end
    warm.job = rating:QueueWork(2, build, current, nil, false, function(job)
        if warm.waiting then job.waitedFor = "client item facts" end
        warm.progress.cpuMs = job.cpuMs
        warm.progress.state = warm.waiting and "waiting for client" or job.state == "completed" and
            (warm.progress.unavailable > 0 and "settled with unavailable inputs" or "complete") or job.state
        -- The hovered source may never reach the normal per-entry publication.
        -- Release any waiting hover when this particular producer stops.
        for id in pairs(warm.tooltipWaiters or {}) do addon:ScheduleItemTooltipRefresh(id) end
        warm.tooltipWaiters = nil
    end)
    rating:TagWork(warm.job, "owned badge and tooltip advice", "verified inventory changed or login", "owned equipment, bags and bank")
    warm.job.adviceBackground = true
    warm.job.stepReserveMs = .08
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
    local bindings, fields, selections, pricesReady = {}, {}, {}, true
    for _, entry in ipairs(entries) do
        bindings[entry.row] = entry
        local price = withPrices and entry.link and read(select(11, call(C_Item and C_Item.GetItemInfo or GetItemInfo, entry.link)), "number")
        if entry.group == "choice" and type(price) ~= "number" then pricesReady = false end
        selections[#selections + 1] = tostring(entry.selected)
        fields[#fields + 1] = tostring(entry.selected) .. "/" .. tostring(price)
    end
    return {entries = entries, counts = counts, bindings = bindings, facts = table.concat(fields, "/"),
        selections = table.concat(selections, "/"), pricesReady = pricesReady}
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

-- Row upgrades need their candidate and guaranteed baseline. Best and sale
-- decisions also need the entire live choice set, quantities and prices.
local function questBadgeKeys(request)
    if not BigBiSListData.guide_index or not inputsCurrent(badgeInputs) then return end
    local counts, fixed, choices, keys = request.counts, {}, {}, {}
    local fixedReady = counts.completeRewards
    local choicesReady = counts.completeChoices
    for _, entry in ipairs(request.entries) do
        local candidate, status
        if entry.link then candidate, status = rating:GetTooltipItem(entry.itemId, entry.link) end
        local ready = entry.link and entry.quantity and entry.quantity >= 1 and entry.quantity % 1 == 0
            and not status and (not candidate or candidate.facts and not candidate.status)
        local group = candidate and rating:GetComparisonGroup(candidate.facts) or "non-equipment"
        if ready and not badgeInputs.waiting.all and not badgeInputs.waiting[group] then
            local scope = rating:GetBadgeScope(badgeInputs, group)
            local desc = rating:SavedInputKey(entry.group, entry.order, rating:GetOwnedCopyKey(entry.itemId, entry.link),
                entry.quantity, entry.turnIn, candidate and candidate.facts.nativeFacts,
                rating:SavedItemEffectKey(entry.itemId, entry.link))
            keys[entry.row] = {scope = scope, desc = desc}
            local list = entry.group == "choice" and choices or fixed
            list[#list + 1] = rating:SavedInputKey(desc, scope)
        elseif entry.group == "choice" then choicesReady = false
        else fixedReady = false end
    end
    table.sort(fixed); table.sort(choices)
    local baseline = fixedReady and #fixed == counts.reward and table.concat(fixed, "\030")
    local whole = baseline and choicesReady and #choices == counts.choice and rating:SavedInputKey(counts.questId, baseline, choices)
    for _, entry in ipairs(request.entries) do
        local key = keys[entry.row]
        if key then
            key.row = (entry.group == "reward" or baseline) and rating:SavedInputKey("rewardRow", key.desc, entry.group == "choice" and baseline)
            key.whole = whole and rating:SavedInputKey("rewardGear", whole, entry.sourceId, request.selections)
            key.sale = whole and request.pricesReady and rating:SavedInputKey("rewardSale", whole, entry.sourceId, request.facts)
        end
    end
    return keys
end

local function restoreQuestBadges(request)
    request.badgeKeys = questBadgeKeys(request)
    for _, entry in ipairs(request.entries) do
        local keys = request.badgeKeys and request.badgeKeys[entry.row]
        if keys then
            local saved
            if keys.sale then saved = rating:ReadBadge(keys.scope, keys.sale, nil, nil, nil, request.entries) end
            if saved == nil and keys.whole then saved = rating:ReadBadge(keys.scope, keys.whole, nil, nil, nil, request.entries) end
            if saved == nil and keys.row then saved = rating:ReadBadge(keys.scope, keys.row, nil, nil, nil,
                entry.group == "reward" and entry or request.entries) end
            if saved ~= nil then
                if saved then
                    entry.badgeLabels = saved.labels
                    display(exactMark(saved, entry), false)
                else clearMark(entry.row, true) end
                offers[entry.row] = entry
            end
        end
    end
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
            -- These labels and their prepared tooltip lines belong to the whole
            -- choice set. The underlying row upgrade has a narrower baseline.
            entry.tooltip, entry.badgeLabels = nil, nil
            for _, assessment in ipairs(entry.assessments or {}) do
                assessment.bestPurposes, assessment.bestChoice, assessment.wonLabels = nil, nil, nil
            end
            if mark then
                mark.bestChoice, mark.bestPurposes, mark.outline = nil, nil, nil
                for _, assessment in ipairs(mark.assessments or {}) do
                    assessment.bestPurposes, assessment.bestChoice, assessment.wonLabels = nil, nil, nil
                end
            end
            if not sameReward(entry, snapshot.bindings[row]) or entry.group == "choice" and not fixedReady
                or mark and mark.sellValue then
                addon:InvalidateOfferTooltip(entry)
                clearMark(row, true)
            end
            highlights.tooltipDirty = true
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
            if not previous.job and previous.gearSettled and not itemId and previous.selections == snapshot.selections
                and previous.facts ~= snapshot.facts then
                previous.facts, previous.pricesReady = snapshot.facts, snapshot.pricesReady
                if previous.saleEligible then
                    local choices = {}
                    for _, entry in ipairs(previous.entries) do
                        if entry.group == "choice" then choices[#choices + 1] = entry end
                    end
                    previous.pending = {}
                    local sale = highestSellValue(previous, choices)
                    local selected = false
                    for _, entry in ipairs(choices) do
                        selected = selected or entry.selected
                        if marks[entry.row] and marks[entry.row].sellValue then clearMark(entry.row, true) end
                        offers[entry.row] = entry
                    end
                    if sale then
                        sale.outline = not selected
                        display(sale, settings.animate ~= false)
                        previous.badgeKeys = questBadgeKeys(previous)
                        local key = previous.badgeKeys and previous.badgeKeys[sale.entry.row]
                        if key and key.sale then rating:SaveBadge(key.scope, key.sale,
                            {sellValue = sale.sellValue, appearance = prepareAppearance(sale), outline = sale.outline}) end
                    end
                    ui:QueueStatLoads(previous.pending)
                end
                return
            end
        end
        keepQuestMarks(previous, snapshot)
        if self.tooltipDirty then addon:ScheduleItemTooltipRefresh() end
    else self:ClearQuestRequest() end
    self.questRequest = snapshot
    if sameContext and previous.job then previous.job:Cancel() end
    snapshot.pending = {}
    if observer then
        for _, entry in ipairs(snapshot.entries) do
            observer:Present(snapshot.counts.panel, "quest", entry.row, entry.sourceId, entry.link)
            if not entry.link or not entry.quantity then observer:Stage(entry.row, "client") end
        end
        observer:Schedule()
    end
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
    restoreQuestBadges(snapshot)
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
            if ready and entry.quantity and observer then observer:Stage(entry.row, "facts") end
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
                roster[entry.sourceId] = {entry.group, entry.order, entry.link, entry.quantity, entry.turnIn,
                    rating:SavedItemEffectKey(entry.itemId, entry.link)}
            end
            key = rating:SavedInputKey("quest", snapshot.counts.questId, snapshot.counts.choice, snapshot.counts.reward, roster)
            local saved = rating:ReadAdvice(owned, scope, key, current, checkpoint, snapshot.entries)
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
                local rows, defenseUnconfirmed = {}, false
                -- Continue tracking the dependencies of the same reward set in this worker.
                rating.work.savedInputs = inputs
                for _, entry in ipairs(snapshot.entries) do
                    step()
                    local mark = results[entry.row]
                    entry.tooltip = addon:PrepareAdviceTooltip(entry, mark and not mark.sellValue and mark, nil, step)
                    defenseUnconfirmed = defenseUnconfirmed or entry.defenseUnconfirmed
                    if not entry.tooltip and batch.items[entry.link] and batch.items[entry.link].candidate then return end
                    rows[entry.sourceId] = {tooltip = entry.tooltip or false, mark = portableMark(mark),
                        assessmentKey = entry.assessmentKey}
                end
                if current() and publishable(true) and not defenseUnconfirmed then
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
            if observer and snapshot.gearSettled then observer:Stage(row, "verdict", results[row] ~= nil) end
            if entry.link then offers[row] = entry end
            if results[row] then display(results[row], settings.animate ~= false) end
            local keys = snapshot.badgeKeys and snapshot.badgeKeys[row]
            if keys and snapshot.gearSettled then
                local mark = results[row]
                if keys.row then
                    local independent = portableMark(mark)
                    if independent then independent.bestChoice = nil end
                    rating:SaveBadge(keys.scope, keys.row, independent or false)
                end
                if keys.whole then
                    local full = portableMark(mark) or false
                    if full then
                        full.outline = mark.outline
                        for _, assessment in ipairs(entry.assessments or {}) do
                            if assessment.bestChoice or assessment.bestPurposes then
                                full.labels = full.labels or {}
                                full.labels[assessment.spec.name] = assessment.bestChoice and "" or table.concat(assessment.bestPurposes, ", ")
                            end
                        end
                    end
                    rating:SaveBadge(keys.scope, keys.whole, full)
                    if keys.sale and mark and mark.sellValue and not next(snapshot.pending) then
                        rating:SaveBadge(keys.scope, keys.sale, {sellValue = mark.sellValue, appearance = prepareAppearance(mark),
                            outline = mark.outline})
                    end
                end
            end
        end
        if snapshot.finishAdvice then
            rating:TagWork(rating:QueueWork(0, snapshot.finishAdvice, current),
                "quest reward explanation", "reward decisions ready", "visible offers")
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
            job.waitedFor = "client reward data"
            progress.state, progress.waitingSince = "waiting for client", GetTime()
        else progress.state = snapshot.gearSettled and "complete" or "settled with unavailable inputs" end
        snapshot.job = nil
        if job.state == "cancelled" then self:ScheduleQuestRefresh()
        elseif snapshot.refreshAfter then self:ScheduleQuestRefresh(false, true) end
    end)
    rating:TagWork(snapshot.job, "quest reward advice", "quest rewards shown", "visible reward slots")
    self:ConfigureBadgeJob(snapshot.job, "quest")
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
        if collectors[kind] then
            bindOffers(kind)
            for _, binding in pairs(offerBindings) do
                if binding.kind == kind and settings[kind] ~= false and binding.link and not binding.decision then
                    items[#items + 1] = binding
                end
            end
        end
    end
    collectStorage(storage, settings, checkpoint)
    if #items > 0 or #storage > 0 then
        local player = addon:GetTooltipPlayerContext()
        local owned = player and player.spec and ui:GetOwnedSnapshot()
        local batch
        if owned and #storage > 0 then
            local context
            for _, entry in ipairs(storage) do
                checkpoint()
                local state = nativeItems[entry.row] or baganatorItems[entry.row]
                if not state or not state.decision and not highlights.inputJob then
                    context = context or selectStorageContext(owned, player)
                    entry.context = context
                    local direct, cached = decisionFor(entry), cachedStorage(entry)
                    local mark, ready
                    if direct and direct.mark ~= nil then
                        mark, ready = decisionEntry(entry, direct), true
                    elseif cached then
                        entry.assessments, entry.assessmentKey = cached.assessments, cached.assessmentKey
                        if cached.mark then mark = exactMark(cached.mark, entry) end
                        ready = cached.ready
                    elseif not hasUnreadableEquipment(owned)
                        and (not adviceCurrent(highlights.warm) or highlights.warm.settled or highlights.warm.waiting) then
                        batch = batch or newBatch(player, owned)
                        mark, ready = rankStorage(batch, entry, checkpoint, nil, direct)
                    end
                    if (cached or ready ~= nil) and storageContextMatches(entry) and liveStorageEntry(entry, settings) then
                        if ready and direct and direct == decisionFor(entry) then publishDecision(direct, entry, mark) end
                        if not cached then
                            if mark then prepareAppearance(mark) end
                            entry.mark, entry.ready = mark, ready
                            entry.waiting = not ready and next(batch.pending) ~= nil
                            storageCache[entry.sourceId] = entry
                        end
                        currentOffers[entry.row] = entry
                        publishStorage(entry, mark, settings.animate ~= false)
                    end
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
        if entry.widget and baganatorItems[row] and not baganatorItems[row].active then
            unsubscribe(baganatorItems[row])
            clearMark(row, true)
        elseif entry.decision and (entry.owned or offerBindings[row] == entry) then
            -- The exact binding owns this decision across background passes.
        elseif entry.owned and not currentOffers[row] then
            -- A warm result can own the glyph without a compact decision
            -- binding. Keep the exact copy visible while the new ownership
            -- snapshot is checked by the input job.
            local inputs = badgeInputs
            local position = inputs and inputs.positions[entry.sourceId]
            local dirty = ui.ownershipDirty and ui.ownershipDirty.badgeGroups
            local reconciling = marks[row] and position and entry.context and entry.context.owned == inputs.owned
                and (highlights.reconcilingOwned == inputs.owned or dirty and ui.currentOwned == inputs.owned)
                and (not dirty or not dirty[position.group]) and not inputs.stale
                and inputs.talents == addon.ForeverScoring.talentSignature and inputs.defense == ui.defenseSignature
                and samePlayerContext(inputs.player, addon:GetTooltipPlayerContext())
            if not (storageContextMatches(entry) or reconciling) or not liveStorageEntry(entry, settings, reconciling) then
                clearMark(row, true)
            end
        elseif entry.kind ~= "quest" and (not currentOffers[row] or (not entry.owned and marks[row] and not results[row])) then
            clearMark(row, true)
        end
    end
    for row, entry in pairs(currentOffers) do
        if not entry.owned and checkOffer(entry) then offers[row] = entry end
    end
    for row, mark in pairs(results) do
        if checkOffer(mark.entry) then display(mark, settings.animate ~= false) end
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

function highlights:ScheduleRefresh(restart, skipQuest, trigger)
    if not skipQuest then self:ScheduleQuestRefresh() end
    if restart then self.generation = (self.generation or 0) + 1 end
    if not self.eventFrame or not self:HasRefreshConsumer() then return end
    -- A stationary bag can retain a subscribed decision when the Guide
    -- switches phase. Rebind it before refresh skips already bound rows.
    if restart and badgeInputs and not samePlayerContext(badgeInputs.player, addon:GetTooltipPlayerContext()) then
        refreshDecisionBindings(true)
    end
    self.requested = true
    if BigBiSListData.guide_index and rating.QueueWork then
        local generation = self.generation
        if self.packedWork and self.packedGeneration == generation then return end
        self.packedGeneration = generation
        self.packedWork = rating:QueueWork(3, function()
            self.requested = nil
            self.worker, self.workerGeneration = coroutine.running(), generation
            refresh()
        end, function() return self.generation == generation and self:HasRefreshConsumer() end, function()
            self.packedWork, self.worker = nil, nil
            if self.requested then self:ScheduleRefresh() end
        end, false, function(job)
            if self.packedWork == job then self.packedWork, self.worker = nil, nil end
        end)
        rating:TagWork(self.packedWork, "acquisition highlights", trigger or "bindings changed", "visible offers and storage")
        return
    end
    if self.queued or self:GetCheckpoint() then return end
    self.queued = true
    C_Timer.After(0, step)
end

function highlights:SettingsChanged(key)
    self.switchRevision = (self.switchRevision or 0) + 1
    if badgeInputs then badgeInputs.previousSwitch, badgeInputs.returnedMarks = nil, nil end
    if collectors[key] then bindOffers(key) end
    if (key == "bags" or key == "bank") and self.eventFrame and self:HasRefreshConsumer() then
        refreshDecisionBindings(true)
    end
    self:ScheduleRefresh()
end

function highlights:OwnershipChanged()
    if self.eventFrame then refreshDecisionBindings(true) end
    self:ScheduleQuestRefresh(true)
    self:ScheduleRefresh(true, true)
end

function highlights:HasVisibleBindings()
    return next(visibleSources) ~= nil or next(pendingButtons) ~= nil or next(offerBindings) ~= nil or self.questRequest ~= nil
end

function highlights:HasRefreshConsumer()
    if self:HasVisibleBindings() or ui.pendingPersonalBankScan and ui.personalBankOpen or displays:IsOpen() then return true end
    -- Offer and bank frames may be created just before their first update event.
    if shown(MerchantFrame) or shown(LootFrame) or shown(TradeFrame) or shown(OpenMailFrame)
        or shown(AuctionHouseFrame and AuctionHouseFrame.ItemBuyFrame) or shown(craftingForm())
        or next(rollCards) or ui.personalBankOpen and shown(BankFrame and BankFrame.BankPanel or BankPanel) then return true end
    for panel in pairs(watchedFrames) do if shown(panel) then return true end end
    for panel in pairs(storagePanels) do if shown(panel) then return true end end
    return false
end

function highlights:GetStorageVisibility()
    local baganator = {}
    local api = Baganator and Baganator.API
    local skin = api and api.Skins and read(call(api.Skins.GetCurrentSkin), "string")
    if skin then
        baganator.bags = shown(_G["Baganator_CategoryViewBackpackViewFrame" .. skin]) == true
        baganator.bank = shown(_G["Baganator_CategoryViewBankViewFrame" .. skin]) == true
    end
    local native = {bags = false, bank = false}
    for panel, kind in pairs(storagePanels) do
        if shown(panel) then native[kind] = true end
    end
    return {baganator = baganator, native = native}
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

function highlights:DefenseChanged()
    local player = badgeInputs and badgeInputs.player or addon:GetTooltipPlayerContext()
    local spec = player and player.spec
    local redraw
    if spec then
        for row, mark in pairs(marks) do
            local overlay = overlays[row]
            if overlay and mark.entry and mark.entry.owned and not mark.situationOnly
                and mark.spec and mark.spec.name == spec then
                -- The host can refresh its corners later in another frame.
                if overlay.managed and overlay:IsShown() then
                    overlay:Hide()
                    redraw = true
                end
                clearMark(row, true, true)
            end
        end
    end
    self:InvalidateStorage()
    if redraw then redrawCorners(true) end
end

function highlights:InvalidateStorage(itemId, statsChanged, observed)
    self.switchRevision = (self.switchRevision or 0) + 1
    if badgeInputs then badgeInputs.previousSwitch, badgeInputs.returnedMarks = nil, nil end
    if (not itemId or statsChanged) and badgeInputs then badgeInputs.stale = true end
    if itemId then
        for _, cache in ipairs({heldDecisions, decisions}) do
            for _, entries in pairs(cache) do
                for _, record in pairs(entries) do
                    if record.pending and (record.pending[itemId] or record.itemId == itemId) then record.pending = nil end
                end
            end
        end
    end
    if self.eventFrame then refreshDecisionBindings(true) end
    local resumed = itemId and self:ResumeOwnedAdvice(itemId)
    if not resumed then
        local warm, retained = self.warm
        if itemId and adviceContextMatches(warm) and warm.settings == warmSettings()
            and not (warm.owned[itemId] and rating:IsPotentialGear(itemId)) then
            local groups = {}
            local group = rating:GetComparisonGroup(rating:GetPublishedFacts(tostring(itemId)))
            if group then groups[group] = true end
            for _, facts in pairs(observed or {}) do
                group = type(facts) == "table" and rating:GetComparisonGroup(facts)
                if group then groups[group] = true end
            end
            retained = {}
            for source, entry in pairs(warm.entries) do
                local inputs = entry.dependencies
                local relevant = entry.itemId == itemId
                if inputs and not relevant then
                    for slot in pairs(inputs.slots or {}) do
                        if groups[rating:GetComparisonGroup({slot = slot})] then relevant = true; break end
                    end
                end
                if inputs and not relevant then
                    for link in pairs(inputs.native) do
                        if itemIdFromLink(link) == itemId then relevant = true; break end
                    end
                end
                if inputs and not relevant and not entry.unavailable and entry.tooltip then
                    retained[source] = {kind = entry.kind, sourceId = source, itemId = entry.itemId,
                        bag = entry.bag, slot = entry.slot, link = entry.link, guid = entry.guid,
                        tooltip = entry.tooltip, assessmentKey = entry.assessmentKey,
                        mark = portableMark(entry.mark), dependencies = inputs, adviceNeedsSave = entry.adviceNeedsSave}
                end
            end
        end
        self.warm = nil
        self:WarmOwnedAdvice(ui.currentOwned, retained)
    end
    storageCache = {}
    storageContext = nil
    if itemId then
        self:QuestItemReady(itemId, statsChanged)
        self:ScheduleRefresh(true, true)
    else self:OwnershipChanged() end
end

local function isBaganatorCachedRow(row)
    if not row then return false end
    if watchedCachedTooltips[row] then return true end
    local setter = row.SetItemDetails
    local retail, classic = BaganatorRetailCachedItemButtonMixin, BaganatorClassicCachedItemButtonMixin
    return type(setter) == "function" and (retail and setter == retail.SetItemDetails
        or classic and setter == classic.SetItemDetails)
end

function highlights:WatchCachedTooltipRow(row)
    if watchedCachedTooltips[row] or not isBaganatorCachedRow(row) then return end
    local attached = pcall(hooksecurefunc, row, "SetItemDetails", function()
        local hover = GameTooltip and GameTooltip.__bigBisListState
        if hover and hover.owner == row then
            runTimed("cached tooltip rebind", addon.CachedTooltipRebound, addon, row)
        end
    end)
    if attached then watchedCachedTooltips[row] = true end
end

function highlights:IsStorageTooltipCurrent(owner, itemId, link, getter, args)
    local bag, slot, guid
    local state = owner and baganatorItems[owner]
    if (state and state.cached) or getter == "GetHyperlink" and isBaganatorCachedRow(owner) then
        local details = shown(owner) and read(owner.BGR, "table")
        if not details or not rating:SameExactItemLink(itemId, link, read(details.itemLink, "string")) then return false end
        local copies, bankPanel = addon.BaganatorBank:Locate(owner, details)
        if not copies or not copies[1] then
            local hyperlink = getter == "GetHyperlink" and read(args, "table") and read(args[1], "string")
            if rating:SameExactItemLink(itemId, link, hyperlink) then
                -- Only the current character's cached bank has a personal
                -- ownership claim to withhold while its copies are unverified.
                return true, nil, nil, true, bankPanel ~= nil
            end
            return false
        end
        local entry = offers[owner]
        if entry and entry.remoteBank and entry.itemId == itemId then
            for _, copy in ipairs(copies) do
                if copy.source == entry.sourceId then return true, copy.source, entry.guid end
            end
        end
        return true, copies[1].source
    end
    if state then
        local details = shown(owner) and read(owner.BGR, "table")
        local expected = details and read(details.itemLink, "string")
        if not details or not (expected and rating:SameExactItemLink(itemId, link, expected)
            or not expected and state.live and read(details.itemID, "number") == itemId) then return false end
        bag, slot = managedPosition(owner, state, details)
        guid = read(details.guid, "string")
        if not bag or not slot or not liveGUIDMatches(guid, ui:GetStorageItemGUID(bag, slot)) then return false end
    elseif owner and type(owner.GetBagID) == "function" then
        if not shown(owner) then return false end
        bag, slot = storagePosition(owner, "bags")
        if not bag or not slot then return false end
    elseif owner and type(owner.GetBankTabID) == "function" then
        if not shown(owner) or not ui.personalBankOpen then return false end
        bag, slot = storagePosition(owner, "bank")
        if not bag or not slot then return false end
    elseif getter == "GetBagItem" and read(args, "table") then
        bag, slot = read(args[1], "number"), read(args[2], "number")
        if not bag or not slot then return false end
    end
    if not bag or not slot then return true end
    if not rating:SameExactItemLink(itemId, link, storageLink(bag, slot)) then return false end
    return true, bag .. ":" .. slot, guid
end

function highlights:GetDisplayOffer(owner, itemId, link)
    local entry = owner and offerBindings[owner]
    if not entry or not shown(owner) or not checkOffer(entry) then return end
    if itemId and entry.itemId ~= itemId then return end
    if link and not rating:SameExactItemLink(entry.itemId, link, entry.link) then return end
    return entry
end

function highlights:GetTooltipOffer(owner, itemId, link)
    while owner do
        local entry = offers[owner]
        if entry and shown(owner) and entry.itemId == itemId and link then
            if entry.owned then
                if rating:SameExactItemLink(itemId, link, entry.link) then
                    local settings = addon:GetAccountDB().profile.gearHighlights
                    if liveStorageEntry(entry, settings) then
                        if entry.decision and decisionFor(entry) == entry.decision or storageContextMatches(entry) then
                            return entry, marks[owner]
                        end
                        local cached = cachedStorage(entry)
                        if cached and cached.ready and storageContextMatches(cached) then
                            entry.assessments, entry.assessmentKey = cached.assessments, cached.assessmentKey
                            return entry, cached.mark and exactMark(cached.mark, entry) or nil
                        end
                    end
                    self:ScheduleRefresh()
                end
            elseif rating:SameExactItemLink(itemId, link, entry.link) then
                if entry.kind == "quest" then
                    local request = self.questRequest
                    local live = request and readQuest(true)
                    local currentMark = marks[owner]
                    if request and sameQuest(request, live) and request.selections == live.selections
                        and (not currentMark or not currentMark.sellValue or request.facts == live.facts)
                        and sameReward(entry, request.bindings[owner])
                        then return entry, marks[owner] end
                elseif checkOffer(entry) and (not entry.decision or decisionFor(entry) == entry.decision) then
                    return entry, marks[owner]
                end
            end
        end
        local bound = link and self:GetDisplayOffer(owner, itemId, link)
        if bound then
            return bound, bound.decision and decisionFor(bound) == bound.decision and marks[owner] or nil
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

-- Set selection runs two passes over all slots before native activation
-- (Camelot PaperDollFrame.lua:1549-1571,2693-2728,3189-3228). Do not
-- refresh unrelated offers, bags, or quests for a presentation change.
function highlights:FlushEquipmentRows()
    if not self.pendingEquipment or self.equipmentJob or ui.equipmentSwap or ui.ownershipCheck then return end
    self.equipmentJob = rating:QueueWork(3, function(step)
        while next(self.pendingEquipment) and not ui.equipmentSwap and not ui.ownershipCheck do
            local row = next(self.pendingEquipment)
            self.pendingEquipment[row] = nil
            if shown(PaperDollFrame) and shown(row) and not offerBindings[row] then
                bindOffers("equipment", {row = row})
            end
            step(.17)
        end
    end, function() return true end, nil, false, function(job)
        self.equipmentJob = nil
        if job.state ~= "completed" or not next(self.pendingEquipment) then self.pendingEquipment = nil end
    end)
    rating:TagWork(self.equipmentJob, "equipment badges", "character slot changed", "changed buttons")
    self:ConfigureBadgeJob(self.equipmentJob, "equipment")
end

function highlights:EquipmentButtonUpdated(row)
    if not shown(PaperDollFrame) or not row then return end
    local binding = offerBindings[row]
    local enabled = addon:GetAccountDB().profile.gearHighlights.equipment ~= false
    if not enabled and not binding then return end
    local slot = displays:PlayerSlot(row)
    local id, link
    if enabled and slot and shown(row) then
        id = read(call(GetInventoryItemID, "player", slot), "number")
        link = read(call(GetInventoryItemLink, "player", slot), "string")
        if id and id <= 0 then id = nil end
    end
    if binding then
        if binding.kind ~= "equipment" or (slot and binding.sourceId == "player:" .. slot
            and binding.itemId == id and binding.link == link) then return end
        addon:InvalidateOfferTooltip(binding)
        unsubscribe(binding)
        offerBindings[row] = nil
        clearMark(row, true)
    end
    if id or link then
        self.pendingEquipment = self.pendingEquipment or {}
        self.pendingEquipment[row] = true
        self:FlushEquipmentRows()
    end
end

local function onUpdated(...)
    local kinds = {...}
    return function()
        for _, kind in ipairs(kinds) do bindOffers(kind) end
        highlights:ScheduleRefresh()
    end
end

local function hookPanelUpdate(panel, method, key, kind)
    if not panel or type(panel[method]) ~= "function" or hooked[key] then return end
    local updated = onUpdated(kind)
    hooksecurefunc(panel, method, function(...) return runTimed("acquisition panel update", updated, ...) end)
    hooked[key] = true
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

local function pendingManagedDraw(details, expected, live)
    local data = read(details, "table")
    local location = data and read(data.itemLocation, "table")
    local link, guid = data and read(data.itemLink, "string"), data and read(data.guid, "string")
    local id = data and read(data.itemID, "number")
    local bag, slot = location and read(location.bagID, "number"), location and read(location.slotIndex, "number")
    if expected then
        -- The pinned live host creates a new details table on each layout.
        -- Only complete native identity can keep a pending binding across them.
        local sameCopy = live and bag and slot and slot > 0 and link and guid
        return (expected.details == data or sameCopy) and expected.bag == bag and expected.slot == slot
            and expected.link == link and expected.guid == guid and expected.id == id
    end
    return {details = data, bag = bag, slot = slot, link = link, guid = guid, id = id}
end

local function hookBaganator()
    local api = Baganator and Baganator.API
    local attempts = highlights.baganatorRegistrationAttempts or 0
    if hooked.baganator or attempts >= 2 or not api or type(api.RegisterCornerWidget) ~= "function" then return end
    highlights.baganatorRegistrationAttempts = attempts + 1
    local function update(widget, details)
        local row = widget.itemButton
        local state = baganatorItems[row]
        if not state or state.widget ~= widget or details ~= row.BGR
            or state.panel and not shown(state.panel) and not shown(row) then return false end
        state.active = true
        if state.pendingDraw and pendingManagedDraw(details, state.pendingDraw, state.live and not state.cached
            and not state.waitingForLink) then return false end
        if not badgeInputs and not state.cached and not state.ineligible and read(details, "table")
            and read(details.itemID, "number") and addon:GetAccountDB().profile.gearHighlights.bags ~= false then
            restoreVisibleBadgeInputs()
        end
        state.pendingDraw = nil
        local result = bindButton(row, state, details, true)
        -- Baganator retries a nil result every frame. The pending binding is
        -- resumed by item, inventory or host data events and redraws on a mark.
        if result == nil then state.pendingDraw = pendingManagedDraw(details) end
        return result == true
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
        state.cached = isBaganatorCachedRow(row)
        for _, name in ipairs({"BaganatorClassicLiveGuildItemButtonMixin", "BaganatorRetailLiveGuildItemButtonMixin"}) do
            if _G[name] and row.SetItemDetails == _G[name].SetItemDetails then state.ineligible = true end
        end
        baganatorItems[row] = state
        widget:HookScript("OnShow", function() runTimed("Baganator badge shown", recordVisible, row, widget) end)
        row:HookScript("OnHide", function() runTimed("Baganator row release", releaseStorageRow, row, state) end)
        -- GetInfo arbitrates during the host's show/layout pass. A callback
        -- that lost to an earlier corner must not request another layout.
        local function onRowShow()
            if not state.cached and not state.active then
                state.active = true
                bindButton(row, state, row.BGR, true)
            elseif not state.cached and (state.waitingForLink or pendingButtons[row]) then retryVisible(row, state) end
        end
        row:HookScript("OnShow", function() runTimed("Baganator row shown", onRowShow) end)
        -- Live category layouts call SetID after rebinding a pooled location,
        -- including their fast path that skips all corner callbacks.
        if not state.cached and not state.ineligible and type(row.SetID) == "function" then
            local function onLocation(newID)
                if not state.active then return end
                local details = read(row.BGR, "table")
                local newSlot = read(newID, "number")
                local bag, slot = managedPosition(row, state, details, newSlot)
                local mark = marks[row]
                local link = details and read(details.itemLink, "string")
                local guid = details and read(details.guid, "string")
                if bag and slot and state.bag == bag and state.slot == slot then
                    if storageGUIDMatches(state.guid, guid) and (state.link == link
                        or mark and not link and state.live and details and read(details.itemID, "number") == mark.entry.itemId
                        and storageBindingMatches(mark.entry, bag, slot, true)) then
                        state.locationRedraw = nil
                        return
                    end
                end
                -- A higher-priority corner can win every pass without calling
                -- our widget. A repeated SetID with the same facts needs no retry.
                slot = slot or newSlot
                local id = details and read(details.itemID, "number")
                local redraw = state.locationRedraw
                if not mark and redraw and redraw.bag == bag and redraw.slot == slot
                    and redraw.link == link and redraw.guid == guid and redraw.id == id then
                    return
                end
                -- Unchanged layouts exit above. A change may write to the
                -- widget only while the row is visible and accessible.
                if not shown(row) then return end
                redraw = redraw or {}
                redraw.bag, redraw.slot, redraw.link, redraw.guid, redraw.id = bag, slot, link, guid, id
                state.locationRedraw = redraw
                if mark then widget:Hide() end
                clearMark(row, true, true)
                state.pendingDraw = nil
                pendingButtons[row] = state
                redrawCorners(true)
            end
            pcall(hooksecurefunc, row, "SetID", function(_, id) runTimed("Baganator row location", onLocation, id) end)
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
        { corner = "top_right", priority = 1 }, true)
    if ok then
        hooked.baganator = true
        local syndicator = Syndicator and Syndicator.CallbackRegistry
        if syndicator and syndicator.RegisterCallback then
            pcall(syndicator.RegisterCallback, syndicator, "BagCacheUpdate", function(_, owner, changes)
                if changes and (changes.bank == true or type(changes.bank) == "table" and next(changes.bank))
                    and owner == call(Syndicator.API.GetCurrentCharacter) then
                    addon.BaganatorBank:Invalidate()
                    addon.BaganatorBank:Prepare(badgeInputs)
                    for row, state in pairs(baganatorItems) do
                        if state.cached and state.active and shown(row) then retryVisible(row, state) end
                    end
                    -- The host can have drawn its bank before our cache invalidation.
                    if addon.CachedTooltipRebound and shown(GameTooltip) then
                        local owner = call(GameTooltip.GetOwner, GameTooltip)
                        local state = addon.IsReadableValue(owner) and baganatorItems[owner]
                        if state and state.cached then addon:CachedTooltipRebound(owner) end
                    end
                end
            end, highlights)
        end
        local registry = Baganator.CallbackRegistry
        if observer and registry and registry.RegisterCallback then
            local inspections = setmetatable({}, {__mode = "k"})
            local function visitCategory(panel, pane, kind, checkpoint)
                local container = pane and pane.Container
                local layouts = pane and (call(pane.GetActiveLayouts, pane) or pane.activeLayouts)
                    or container and container.Layouts
                if not panel or not pane or not shown(panel) or not shown(pane) or not layouts then return end
                local viewport = pane.ScrollBox
                local opening = observer:Open(panel, kind, viewport)
                if not opening then return end
                local seen = {}
                local enabled = addon:GetAccountDB().profile.gearHighlights[kind] ~= false
                for _, layout in ipairs(layouts) do
                    if shown(layout) then
                        for _, row in ipairs(layout.buttons or {}) do
                            checkpoint()
                            local details = read(row.BGR, "table")
                            if not row.isDummy and not seen[row] then
                                seen[row] = true
                                local state = baganatorItems[row]
                                local bag, slot = managedPosition(row, state or {}, details)
                                local source = bag and slot and bag .. ":" .. slot
                                local link = bag and slot and storageLink(bag, slot) or details and read(details.itemLink, "string")
                                local guid = details and read(details.guid, "string")
                                local remote = kind == "bank" and pane.isLive == false
                                local reason, copies
                                if remote then
                                    local ownerPanel
                                    copies, ownerPanel, reason = addon.BaganatorBank:Locate(row, details)
                                    local entry = offers[row]
                                    source = entry and entry.remoteBank and entry.sourceId or copies and copies[1].source
                                    link = details and read(details.itemLink, "string")
                                    local position = source and badgeInputs and badgeInputs.positions[source]
                                    guid = entry and entry.remoteBank and entry.guid or position and position.guid
                                end
                                local exposure = observer:Present(panel, kind, row, source, link, guid, viewport)
                                if exposure and reason then exposure.data.outcome = reason end
                                local id = itemIdFromLink(link) or details and read(details.itemID, "number")
                                if not enabled or not id or state and state.ineligible or not rating:IsPotentialGear(id, link) then
                                    observer:Stage(row, "ineligible")
                                elseif exposure then
                                    observer:Stage(row, "eligible")
                                    local position = inputsCurrent(badgeInputs) and badgeInputs.positions[source]
                                    if not reason and position and position.exact == rating:GetOwnedCopyKey(id, link)
                                        and storageGUIDMatches(position.guid, guid) and not marks[row] then
                                        local known = decisionFor({owned = true, itemId = id, sourceId = source,
                                            kind = kind, link = link, guid = guid})
                                        if remote and copies and #copies > 1 and (not state or state.decision ~= known) then known = nil end
                                        if known then
                                            observer:Present(panel, kind, row, source, link, guid, viewport, known)
                                            observeDecision(row, known)
                                        elseif remote then observer:Stage(row, "pending", "bankVerdictPending") end
                                    elseif state and state.waitingItem then
                                        observer:Stage(row, "client")
                                        observer:Stage(row, "pending", "itemLinkPending")
                                    end
                                end
                                if exposure and (exposure.data.earned or marks[row]) then
                                    local artShown, moved = shown(overlays[row]) == true, layout.moveOffscreen == true
                                    if exposure.artShown ~= artShown or exposure.moved ~= moved then
                                        exposure.artShown, exposure.moved = artShown, moved
                                        observer:RequestProbe(row)
                                    end
                                end
                                if state then state.panel, state.viewport = panel, viewport end
                                if state and pendingButtons[row] == state and not state.waitingForLink then
                                    local pending = state.pendingDraw
                                    if not pending or pending.bag ~= bag or pending.slot ~= slot or pending.link ~= link then
                                        retryVisible(row, state)
                                    end
                                end
                            end
                        end
                    end
                end
                local released = {}
                for row, exposure in pairs(opening.rows) do
                    checkpoint()
                    if not seen[row] then released[row] = exposure end
                end
                for row, exposure in pairs(released) do
                    checkpoint()
                    if observer.rows[row] == exposure then observer:Release(row, "released") end
                end
                observer:Schedule()
            end

            local function inspect(panel, pane, kind)
                local previous = inspections[panel]
                if previous then previous:Cancel("host layout changed") end
                local job
                local function current()
                    return inspections[panel] == job and shown(panel) and shown(pane)
                        and (kind ~= "bank" or panel.currentTab == pane)
                end
                job = rating:QueueWork(1, function(checkpoint)
                    visitCategory(panel, pane, kind, checkpoint)
                end, current, nil, false, function(finished)
                    observer.traceMs = (observer.traceMs or 0) + (finished.cpuMs or 0)
                    if inspections[panel] == job then inspections[panel] = nil end
                end)
                inspections[panel] = job
                job.stepReserveMs = .16
                rating:TagWork(job, "Baganator row observation", "host layout completed", kind)
            end

            local function observeCategories()
                local skin = api.Skins and read(call(api.Skins.GetCurrentSkin), "string")
                if not skin then return end
                local bags = _G["Baganator_CategoryViewBackpackViewFrame" .. skin]
                local bank = _G["Baganator_CategoryViewBankViewFrame" .. skin]
                if shown(bags) and bags.isLive ~= false then inspect(bags, bags, "bags") end
                local pane = bank and bank.currentTab
                if shown(bank) and shown(pane) and pane == bank.Character and (ui.personalBankOpen and pane.isLive ~= false or
                    pane.isLive == false and Syndicator and Syndicator.API and pane.lastCharacter == call(Syndicator.API.GetCurrentCharacter)) then
                    inspect(bank, pane, "bank")
                elseif bank and observer.panels[bank] then releaseStoragePanel(bank) end
                observer:Schedule()
            end
            local function watchView(details)
                if details.regionType ~= "ButtonFrame" then return end
                local panel = details.region
                local name = read(call(panel.GetName, panel), "string") or ""
                local bags = name:match("^Baganator_CategoryViewBackpackViewFrame")
                if not bags and not name:match("^Baganator_CategoryViewBankViewFrame") then return end
                panel:HookScript("OnShow", function()
                    local pane = bags and panel or panel.currentTab
                    if pane and (bags or pane == panel.Character) then
                        observer:Open(panel, bags and "bags" or "bank", pane.ScrollBox)
                    end
                end)
                panel:HookScript("OnHide", function() releaseStoragePanel(panel) end)
            end
            if api.Skins and api.Skins.RegisterListener then
                for _, details in ipairs(call(api.Skins.GetAllFrames) or {}) do watchView(details) end
                call(api.Skins.RegisterListener, watchView)
            end
            local function onHostLayout() runTimed("Baganator layout event", observeCategories) end
            for _, event in ipairs({"ViewComplete", "BankViewChanged", "FrameGroupSwapped"}) do
                pcall(registry.RegisterCallback, registry, event, onHostLayout, observer)
            end
        end
        if not pcall(migrateBaganatorCorner) then ui:CountPerformance("baganatorCornerMigrationFailures") end
    else
        ui:CountPerformance("baganatorRegistrationFailures")
    end
end

local function bindNativeBags()
    if type(ContainerFrameUtil_EnumerateContainerFrames) ~= "function" then return end
    for _, panel in ContainerFrameUtil_EnumerateContainerFrames() do
        -- Existing panels bind from their own OnShow and UpdateItems hooks.
        if watchStoragePanel(panel, "bags") and shown(panel) then highlights:BindWarmStorage(panel, "bags") end
    end
end

if observer then
    observer.probeRows = function(pending, checkpoint)
        local api = Baganator and Baganator.API
        for row, exposure in pairs(pending) do
            if exposure and checkpoint then checkpoint() end
            if exposure and pending[row] == exposure and observer.rows[row] == exposure and shown(exposure.panel.frame) then
                local start = debugprofilestop and debugprofilestop()
                local mark, badge = marks[row], overlays[row]
                local state = baganatorItems[row]
                local other
                if state and api and api.GetCurrentCornerForWidget and not shown(badge) then
                    local corner = call(api.GetCurrentCornerForWidget, BAGANATOR_WIDGET_ID)
                    for id, widget in pairs(row.cornerPlugins or {}) do
                        if id ~= BAGANATOR_WIDGET_ID and corner and shown(widget) and call(api.GetCurrentCornerForWidget, id) == corner then
                            other = true; break
                        end
                    end
                end
                if mark then
                    observer:Probe(row, badge, mark, other)
                elseif state and state.decision and state.decision.mark == false and state.source == exposure.source
                    and state.link == exposure.link then observer:Stage(row, "verdict", false)
                elseif other and exposure.data.earned then exposure.data.outcome = "otherCorner"
                elseif not badge then exposure.data.outcome = exposure.data.outcome or "missingWidget" end
                if start then
                    local duration = debugprofilestop() - start
                    observer.cpuMs = observer.cpuMs + duration
                    ui:RecordAddonTime("badge diagnostics", duration)
                end
            end
        end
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
    hookGlobal("TradeFrame_UpdateTargetItem", onUpdated("trade", "tradeEnchant"))
    hookGlobal("GroupLootFrame_SetupItemDisplay", function(row)
        rollCards[row] = true
        clearMark(row)
        highlights:ScheduleRefresh()
    end)
    hookGlobal("GroupLootFrame_OnHide", function(row) rollCards[row] = nil; clearMark(row, true) end)
    hookPanelUpdate(OpenMailFrame, "Update", "mail", "mail")
    local buy = AuctionHouseFrame and AuctionHouseFrame.ItemBuyFrame
    local list = buy and buy.ItemList
    if list then hookPanelUpdate(list, "RefreshScrollFrame", list, "auction") end
    hookPanelUpdate(craftingForm(), "UpdateOutputItem", "crafting", "crafting")
    hookGlobal("PaperDollItemSlotButton_Update", function(row) highlights:EquipmentButtonUpdated(row) end)
    displays:AttachHooks(hookGlobal, function(panel, method, ...)
        if not panel or type(panel[method]) ~= "function" then return end
        local key = tostring(panel) .. "/" .. method
        if hooked[key] then return end
        local updated = onUpdated(...)
        hooksecurefunc(panel, method, function() return runTimed("equipment display update", updated) end)
        hooked[key] = true
    end, onUpdated)
end

function highlights:Initialize()
    if self.eventFrame or not (hooksecurefunc and C_Timer and C_Timer.After) then return end
    local frame = CreateFrame("Frame")
    self.eventFrame = frame
    for _, event in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "QUEST_ITEM_UPDATE", "QUEST_FINISHED", "QUEST_DATA_LOAD_RESULT",
        "MERCHANT_SHOW", "MERCHANT_UPDATE", "MERCHANT_CLOSED", "LOOT_OPENED", "LOOT_CLOSED",
        "LOOT_SLOT_CHANGED", "LOOT_SLOT_CLEARED", "START_LOOT_ROLL", "CANCEL_LOOT_ROLL", "CANCEL_ALL_LOOT_ROLLS",
        "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "ITEM_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_ADDED", "BIDS_UPDATED",
        "TRADE_SHOW", "TRADE_CLOSED", "MAIL_SHOW", "MAIL_CLOSED", "MAIL_INBOX_UPDATE",
        "BAG_UPDATE_DELAYED", "BAG_CONTAINER_UPDATE", "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "BANK_TABS_CHANGED",
        "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT", "PLAYER_REGEN_ENABLED",
        "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "INSPECT_READY", "INSPECT_CLOSED",
        "GUILDBANKFRAME_OPENED", "GUILDBANKFRAME_CLOSED", "GUILDBANKBAGSLOTS_CHANGED",
        "OWNED_AUCTIONS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "MAIL_SEND_INFO_UPDATE" }) do
        pcall(frame.RegisterEvent, frame, event)
    end
    local function onEvent(_, event, id, success)
        if badgeInputs and badgeInputs.cachePending and event ~= "ADDON_LOADED" then
            refreshDecisionBindings(true)
        end
        if event == "BANKFRAME_OPENED" or event == "BANKFRAME_CLOSED" or event == "BANK_TABS_CHANGED" then
            addon.BaganatorBank:Invalidate()
        end
        if next(pendingButtons) and (event == "BAG_UPDATE_DELAYED" or event == "BAG_CONTAINER_UPDATE"
            or event == "BANK_TABS_CHANGED" or event == "PLAYER_REGEN_ENABLED"
            or event == "ITEM_DATA_LOAD_RESULT" or event == "GET_ITEM_INFO_RECEIVED") then
            local itemEvent = event == "ITEM_DATA_LOAD_RESULT" or event == "GET_ITEM_INFO_RECEIVED"
            if not itemEvent then
                schedulePendingBindingRetry()
            elseif read(success, "boolean") ~= false then
                for row, state in pairs(pendingButtons) do
                    local expected = state.waitingItem or state.details and read(state.details.itemID, "number")
                        or itemIdFromLink(state.link)
                    if expected and expected == id then retryVisible(row, state) end
                end
            end
        end
        if event == "ADDON_LOADED" or event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
            if event ~= "ADDON_LOADED" and BigBiSListData.guide_index
                and (event == "PLAYER_ENTERING_WORLD" or not inputsCurrent(badgeInputs) or badgeInputs.cachePending) then
                -- The dispatcher binds action buttons with the other displays after it has valid
                -- inputs. Keep the login frame available for host callbacks restoring saved badges.
                refreshDecisionBindings()
            end
            local baganatorLoaded = event == "ADDON_LOADED" and read(id, "string") == "Baganator"
            hookPanels(event == "PLAYER_ENTERING_WORLD" or baganatorLoaded,
                event == "ADDON_LOADED" and read(id, "string") == "Blizzard_ContainerUI")
            if event == "PLAYER_ENTERING_WORLD" and not BigBiSListData.guide_index then bindOffers("actions") end
        elseif event == "ACTIONBAR_SLOT_CHANGED" or event == "ACTIONBAR_PAGE_CHANGED" then
            bindOffers("actions")
            return
        elseif event == "QUEST_DATA_LOAD_RESULT" then
            local warm, questId = self.warm, read(id, "number")
            if read(success, "boolean") == true and questId and adviceCurrent(warm) and warm.questLoads
                and warm.questLoads[questId] == true then
                warm.questLoads[questId] = "loaded"
                local work = rating:QueueWork(2, function(step)
                    prepareQuestHints(warm, step, newBatch(warm.player, warm.owned), questId)
                end, function() return adviceCurrent(warm) end)
                rating:TagWork(work, "quest reward warmup", event, "new quest facts")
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
            if not itemId or not addon.IsReadableValue(success) then return end
            -- A completed request covers the current bindings. A fresh visit can
            -- request this ID again, including after a failed client load.
            offerItemRequests[itemId] = nil
            if success == false then return end
            -- The native tooltip can repaint without a merchant or list update.
            -- Rebind only visible rows that were waiting on this item.
            local waiting = {}
            for _, entry in pairs(offerBindings) do
                if entry.itemId == itemId and not entry.link then waiting[#waiting + 1] = entry end
            end
            for _, entry in ipairs(waiting) do bindOffers(entry.kind, entry) end
            self:QuestItemReady(itemId)
            if event == "ITEM_DATA_LOAD_RESULT" or not ((self.pendingItems and self.pendingItems[itemId])
                or (storageContext and storageContext.pending[itemId])) then return end
            storageCache, storageContext = {}, nil
            self:ScheduleRefresh(true, true)
            return
        elseif event == "PLAYER_REGEN_ENABLED" then
            rating:ResumeWork()
            local deferred = self.warmAfterCombat
            self.warmAfterCombat = nil
            if deferred and deferred.owned == ui.currentOwned then
                self:WarmOwnedAdvice(deferred.owned, deferred.retained)
            end
            for row in pairs(combatDisplayRows) do
                combatDisplayRows[row] = nil
                local binding = offerBindings[row]
                if binding and shown(row) then bindOffers(binding.kind, binding) end
            end
            -- The pending binding retry and deferred advice own combat recovery.
            return
        end
        if ui.equipmentSwap and (event == "PLAYER_EQUIPMENT_CHANGED" or event == "BAG_UPDATE_DELAYED"
            or event == "BAG_CONTAINER_UPDATE") then return end
        if (event == "BAG_UPDATE_DELAYED" or event == "BAG_CONTAINER_UPDATE") and not self:HasVisibleBindings() then return end
        self:ScheduleRefresh(nil, nil, event)
    end
    frame:SetScript("OnEvent", function(...)
        if ui.RunTimedEvent then return ui:RunTimedEvent("highlights", onEvent, ...) end
        return onEvent(...)
    end)
    hookPanels(true)
    self:ScheduleRefresh()
end
