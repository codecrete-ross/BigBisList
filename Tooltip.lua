local addonName = ...

BigBiSList = BigBiSList or {}
BigBiSList.addonName = addonName or BigBiSList.addonName or "BigBiSList"

local LEVELING_PHASE_KEY = BigBiSList.levelingPhaseKey or "LEVELING"
local itemTooltips = setmetatable({}, {__mode = "k"})
local hookTooltip

local function readable(value)
    if not issecretvalue or not issecretvalue(value) then return value end
end

local function checked(ok, ...)
    if ok then return ... end
end

local function call(method, ...)
    if type(method) == "function" then return checked(pcall(method, ...)) end
end

local function itemIdFromLink(link)
    if type(link) ~= "string" or (issecretvalue and issecretvalue(link)) then
        return nil
    end
    return tonumber(string.match(link, "item:(%d+)"))
end

local function linkMatches(link, itemId)
    local id = itemIdFromLink(link)
    return id and (not itemId or itemId == id)
end

local function itemIdFromTooltipData(data)
    if type(readable(data)) ~= "table" then
        return nil
    end

    local itemId = tonumber(readable(data.id) or readable(data.itemID) or readable(data.itemId))
    if itemId then
        return itemId
    end

    itemId = itemIdFromLink(readable(data.hyperlink) or readable(data.guid))
    if itemId then
        return itemId
    end

    if type(readable(data.lines)) == "table" then
        for _, line in ipairs(data.lines) do
            if type(readable(line)) == "table" then
                itemId = itemIdFromLink(readable(line.hyperlink) or readable(line.guid))
                if itemId then
                    return itemId
                end
            end
        end
    end

    return nil
end

local function itemIdFromTooltip(tooltip, tooltipData)
    tooltipData = readable(tooltipData) or readable(call(tooltip and tooltip.GetPrimaryTooltipData, tooltip))
    local itemId = itemIdFromTooltipData(tooltipData)
    if itemId then
        return itemId
    end

    if tooltip and tooltip.GetItem then
        local ok, _, link = pcall(tooltip.GetItem, tooltip)
        if ok then
            itemId = itemIdFromLink(link)
            if itemId then
                return itemId
            end
        end
    end

    if tooltip and tooltip.GetHyperlink then
        local ok, link = pcall(tooltip.GetHyperlink, tooltip)
        if ok then
            itemId = itemIdFromLink(link)
            if itemId then
                return itemId
            end
        end
    end

    if tooltip and tooltip.GetTooltipData then
        local ok, data = pcall(tooltip.GetTooltipData, tooltip)
        if ok then
            return itemIdFromTooltipData(data)
        end
    end

    return nil
end

local function itemLinkFromTooltip(tooltip, data, itemId, info)
    local _, link = call(tooltip.GetItem, tooltip)
    if linkMatches(link, itemId) then return link end
    data = readable(data) or call(tooltip.GetPrimaryTooltipData, tooltip)
    if type(readable(data)) == "table" then
        link = readable(data.hyperlink)
        if linkMatches(link, itemId) then return link end
    end
    link = call(tooltip.GetHyperlink, tooltip)
    if linkMatches(link, itemId) then return link end
    local getter = info and readable(info.getterName)
    local args = info and readable(info.getterArgs)
    if type(args) ~= "table" then return nil end
    if getter == "GetHyperlink" then
        link = readable(args[1])
    elseif getter == "GetInventoryItem" then
        link = call(GetInventoryItemLink, readable(args[1]), readable(args[2]))
    elseif getter == "GetBagItem" then
        local getLink = C_Container and C_Container.GetContainerItemLink or GetContainerItemLink
        link = call(getLink, readable(args[1]), readable(args[2]))
    elseif getter == "GetQuestItem" then
        link = call(GetQuestItemLink, readable(args[1]), readable(args[2]))
    elseif getter == "GetQuestLogItem" then
        link = call(GetQuestLogItemLink, readable(args[1]), readable(args[2]))
    elseif getter == "GetLootItem" then
        link = call(GetLootSlotLink, readable(args[1]))
    elseif getter == "GetLootRollItem" then
        link = call(GetLootRollItemLink, readable(args[1]))
    elseif getter == "GetMerchantItem" then
        link = call(GetMerchantItemLink, readable(args[1]))
    elseif getter == "GetBuybackItem" then
        link = call(GetBuybackItemLink, readable(args[1]))
    elseif getter == "GetTradeTargetItem" then
        link = call(GetTradeTargetItemLink, readable(args[1]))
    elseif getter == "GetInboxItem" then
        link = call(GetInboxItemLink, readable(args[1]), readable(args[2]))
    end
    if linkMatches(link, itemId) then return link end
end

local function primaryInfo(tooltip)
    if tooltip.__bigBisDisplayOwner == readable(call(tooltip.GetOwner, tooltip)) and tooltip.__bigBisDisplayInfo then
        return tooltip.__bigBisDisplayInfo
    end
    local info = readable(call(tooltip.GetProcessingTooltipInfo, tooltip)) or readable(call(tooltip.GetPrimaryTooltipInfo, tooltip))
    if type(readable(info)) == "table" then return info end
end

local function storagePosition(info)
    local args = info and readable(info.getterArgs)
    if not info or readable(info.getterName) ~= "GetBagItem" or type(args) ~= "table" then return end
    local bag, slot = readable(args[1]), readable(args[2])
    if type(bag) == "number" and type(slot) == "number" then return bag, slot end
end

local function merchantPosition(info)
    local getter = info and readable(info.getterName)
    if getter ~= "GetMerchantItem" and getter ~= "GetBuybackItem" then return end
    local args = readable(info.getterArgs)
    local index = type(args) == "table" and readable(args[1])
    if type(index) == "number" and index > 0 then return index, getter == "GetBuybackItem" end
end

local function tooltipIdentity(tooltip, data, info, bag, slot)
    local displayed = BigBiSList.AcquisitionHighlights
    local owner = tooltip.__bigBisDisplayOwner
    if owner and displayed and owner == readable(call(tooltip.GetOwner, tooltip)) then
        local offer = displayed:GetDisplayOffer(owner)
        if offer then return offer.itemId, offer.link, true end
        return nil, nil, true
    end
    local merchant, buyback = merchantPosition(info)
    local highlights = BigBiSList.isForever and BigBiSList.AcquisitionHighlights
    if merchant and highlights then
        local id, link = highlights:ReadMerchantItem(merchant, buyback)
        if id then return id, link, true end
    end
    local id = itemIdFromTooltip(tooltip, data)
    local link = itemLinkFromTooltip(tooltip, data, id, info)
    id = id or itemIdFromLink(link)
    local displays = BigBiSList.ForeverItemDisplays
    local getter = info and readable(info.getterName)
    if displays and getter and not link then
        local sourceID, sourceLink = displays:ReadTooltip(getter, readable(info.getterArgs))
        id = id or sourceID
        if linkMatches(sourceLink, id) then link = sourceLink end
    end
    if not id and bag then
        local readId = C_Container and C_Container.GetContainerItemID or GetContainerItemID
        id = readable(call(readId, bag, slot))
        if type(id) ~= "number" then id = nil end
    end
    return id, link, merchant ~= nil or (id ~= nil and bag == nil)
end

local function clearTooltipRenderGuard(tooltip)
    local state = tooltip.__bigBisListState
    if state then
        tooltip.__bigBisPreviousState = state
        state.detachedText = tooltip.__bigBisTextSection
    end
    tooltip.__bigBisListState = nil
    tooltip.__bigBisGearAdvice = nil
end

local function shouldAnnotateTooltip(tooltip)
    if not tooltip or not tooltip.AddLine or not tooltip.AddDoubleLine
        or (tooltip.IsForbidden and readable(call(tooltip.IsForbidden, tooltip)) ~= false) then
        return false
    end

    return tooltip == GameTooltip or tooltip == ItemRefTooltip or BigBiSList.isForever
        and (tooltip == ShoppingTooltip1 or tooltip == ShoppingTooltip2
            or tooltip == ItemRefShoppingTooltip1 or tooltip == ItemRefShoppingTooltip2
            or readable(call(tooltip.IsObjectType, tooltip, "GameTooltip")) == true and tooltip.GetPrimaryTooltipInfo)
end

local function reportTooltipError(err)
    local handler = geterrorhandler and geterrorhandler()
    if handler then
        pcall(handler, err)
    end
end

local function getTooltipPriorityContext()
    if not BigBiSList.DetectPlayerClass then
        return nil
    end

    local playerClass = BigBiSList:DetectPlayerClass()
    if not playerClass then
        return nil
    end

    return {
        playerClass = playerClass,
        playerSpec = BigBiSList.DetectPlayerSpec and BigBiSList:DetectPlayerSpec(playerClass) or nil,
    }
end

local function addTooltipInfoSafely(tooltip, tooltipData)
    if not shouldAnnotateTooltip(tooltip) or tooltip.__bigBisListAnnotating then
        return
    end

    if hookTooltip then hookTooltip(tooltip) end
    tooltip.__bigBisListAnnotating = true
    local ui = BigBiSList.UI
    local ok, err
    if ui and ui.RunTimed then
        ok, err = pcall(ui.RunTimed, ui, "tooltip", BigBiSList.AddTooltipInfo, BigBiSList, tooltip, tooltipData)
    else
        ok, err = pcall(BigBiSList.AddTooltipInfo, BigBiSList, tooltip, tooltipData)
    end
    tooltip.__bigBisListAnnotating = nil
    if not ok then
        reportTooltipError(err)
    end
end

local function addonTooltip(tooltip)
    if tooltip ~= GameTooltip then return false end
    local ui = BigBiSList.UI
    if not ui or not ui.frame then return false end
    local owner = readable(call(tooltip.GetOwner, tooltip))
    while owner do
        if owner == ui.frame or owner == ui.comparisonFrame or owner == ui.details then return true end
        owner = readable(call(owner.GetParent, owner))
    end
    return false
end

local function familiarTooltipText(value)
    local text = tostring(value or "")
    text = string.gsub(text, "No match", "Not ranked")
    text = string.gsub(text, "Hard Farm", "Hard")
    text = string.gsub(text, "Nice%-to%-have", "Optional")
    text = BigBiSList.isForever and BigBiSList:GetGuideRatingDisplay(text) or string.gsub(text, "%f[%a]Alt%f[%A]", "Alternative")
    return (string.gsub(string.gsub(text, "^%s+", ""), "%s+$", ""))
end

local function lineForTooltipMatch(match)
    local left = match.class .. " " .. match.spec
    if match.slot and match.slot ~= "" then
        left = left .. " - " .. match.slot
    end

    if match.tooltip_grouped then
        return left, familiarTooltipText(match.phase_summary)
    end

    local right = BigBiSList:GetPhaseDisplayName(match.phase)
    if match.leveling then
        right = match.tooltip_level_label or match.level_label or "Leveling"
    end
    local tagLabel = match.display_rank_label or match.rank_label
    if not match.leveling and tagLabel and tagLabel ~= "" then
        right = right .. " " .. familiarTooltipText(tagLabel)
    end

    return left, right
end

local function comparisonTooltipContext(tooltip)
    local ui = BigBiSList.UI
    local state = ui and ui.slotComparison
    if not state or tooltip ~= GameTooltip or not tooltip.GetOwner then return nil end
    local ok, owner = pcall(tooltip.GetOwner, tooltip)
    if not ok then return nil end
    -- Only addon-owned comparison surfaces inherit the local role. Native bag,
    -- equipment and item-reference tooltips continue using character settings.
    while owner do
        if owner == ui.comparisonFrame or (state.detailsOpen and owner == ui.details) then return state end
        owner = owner.GetParent and owner:GetParent()
    end
    return nil
end

local EXTRA_COPY_GETTERS = {
    GetLootItem = true, GetLootRollItem = true, GetMerchantItem = true, GetBuybackItem = true,
    GetQuestItem = true, GetQuestLogItem = true,
    GetAuctionItem = true, GetTradeTargetItem = true, GetInboxItem = true, GetRecipeResultItem = true,
    GetSendMailItem = true, GetTradePlayerItem = true, GetGuildBankItem = true, GetAction = true, GetItemKey = true,
}
local OWNED_LABELS = {equipped = "Equipped", bag = "In bags", bank = "In bank (last visit)",
    listed = "Your auction", mail = "Outgoing attachment", trade = "Your trade item", received = "Received"}

local function offerQuantity(tooltip, getter, args, offer, candidate)
    local quantity = offer and offer.quantity
    if quantity or type(args) ~= "table" then return quantity end
    local first, second = readable(args[1]), readable(args[2])
    local _, ignored
    if getter == "GetLootItem" then
        _, ignored, quantity = call(GetLootSlotInfo, first)
    elseif getter == "GetLootRollItem" then
        _, ignored, quantity = call(GetLootRollItemInfo, first)
    elseif getter == "GetMerchantItem" then
        local info = readable(call(C_MerchantFrame and C_MerchantFrame.GetItemInfo, first))
        quantity = type(info) == "table" and info.stackCount or nil
    elseif getter == "GetBuybackItem" then
        local _, _, _, count = call(GetBuybackItemInfo, first)
        quantity = count
    elseif getter == "GetTradePlayerItem" then
        _, ignored, quantity = call(GetTradePlayerItemInfo, first)
    elseif getter == "GetTradeTargetItem" then
        _, ignored, quantity = call(GetTradeTargetItemInfo, first)
    elseif getter == "GetSendMailItem" then
        local _, _, _, count = call(GetSendMailItem, first)
        quantity = count
    elseif getter == "GetInboxItem" then
        local _, _, _, count = call(GetInboxItem, first, second or 1)
        quantity = count
    elseif getter == "GetGuildBankItem" then
        _, quantity = call(GetGuildBankItemInfo, first, second)
    elseif getter == "GetQuestItem" then
        _, ignored, quantity = call(GetQuestItemInfo, first, second)
    elseif getter == "GetQuestLogItem" then
        local info = first == "choice" and GetQuestLogChoiceInfo or GetQuestLogRewardInfo
        _, ignored, quantity = call(info, second)
    elseif getter == "GetAuctionItem" then
        local owner = readable(call(tooltip.GetOwner, tooltip))
        local rating = BigBiSList.ForeverGearRating
        while owner do
            local row = readable(owner.rowData)
            local link = type(row) == "table" and readable(row.itemLink)
            if type(link) == "string" and rating:SameExactItemLink(candidate.entry.item_id, candidate.item_link, link) then
                quantity = readable(row.quantity)
                break
            end
            owner = readable(call(owner.GetParent, owner))
        end
    end
    quantity = readable(quantity)
    if type(quantity) == "number" and quantity >= 1 and quantity % 1 == 0 then return quantity end
end

function BigBiSList:TooltipHasLevelRequirement(tooltip, level, tooltipData)
    if not level then return false end
    local text = call(string.format, ITEM_MIN_LEVEL or "Requires Level %d", level) or ("Requires Level " .. level)
    local function matches(value)
        value = readable(value)
        return type(value) == "string" and value:find(text, 1, true) ~= nil
    end
    local data = readable(tooltipData) or readable(call(tooltip.GetPrimaryTooltipData, tooltip))
    for _, line in ipairs(type(data) == "table" and readable(data.lines) or {}) do
        if type(readable(line)) == "table" and matches(line.leftText) then return true end
    end
    if tooltip.GetRegions then
        for _, region in ipairs({ call(tooltip.GetRegions, tooltip) }) do
            if matches(call(region.GetText, region)) then return true end
        end
    end
    return false
end

local function tooltipLevelingView(addon, context, candidate, assessment, spec, offer, nativeRequirement)
    local rating = addon.ForeverGearRating
    local checkpoint = rating:GetWorkCheckpoint()
    local result, item = assessment.result, candidate.facts
    local placement = result.placement
    local leveling = (context.leveling and placement.phase ~= "PR") or placement.phase == LEVELING_PHASE_KEY
    local slot = placement.slot or item.slot
    local summary, record
    if slot and item.level <= addon.maxLevelingLevel and rating:GetPublishedFacts(item.key) then
        local guide = rating:GetGuideContext(context.class, context.spec, LEVELING_PHASE_KEY,
            math.min(context.level, addon.maxLevelingLevel), context.race, context.faction)
        if checkpoint then checkpoint() end
        summary = rating:GetLevelingSummary(guide)
        record = rating:GetLevelingRecord(summary, slot, item.key)
    end
    local viewed = placement.level or context.level
    local sourceLevel, sourceType
    local first = record and record.ranked[1]
    -- A guide can identify a future level for a second spec even when
    -- there is no equipment for a personal forecast.
    local previewLevel = result.placement.status=="level" and first and first.firstLevel
    if previewLevel and previewLevel>context.level and previewLevel>=item.level then
        viewed=previewLevel
    else previewLevel=nil end
    local routeLevel = first and first.firstLevel or placement.level
    if routeLevel and context.leveling and routeLevel > context.level then
        if checkpoint then checkpoint() end
        local access = addon:GetRowAcquisitionDisplay({ item_id = item.id }, { class = context.class, race = context.race,
            faction = context.faction, level = routeLevel, _leveling = true }, LEVELING_PHASE_KEY, false, true)
        sourceLevel, sourceType = addon:GetLevelingSourceGate(access)
    end
    if leveling and not placement.phase then
        placement = rating:LevelingPlacementAt(record, viewed)
            or {phase = LEVELING_PHASE_KEY, level = viewed, status = placement.status}
    end
    if checkpoint then checkpoint() end
    local view = rating:LevelingPresentation({ item = item, placement = placement, record = record,
        swap = result, playerLevel = context.level, sourceLevel = sourceLevel, sourceType = sourceType,
        comparisonBasis = "owned", ownership = offer and (offer.owned and result.ownership or "offered"),
        activeSpec = spec.role == "active", spec = spec.name, chooseReward = assessment.bestChoice and spec.role == "active"
            and offer and offer.turnIn, nativeRequirement = nativeRequirement })
    view.previewLevel=previewLevel
    return view, summary, slot
end

local function tooltipSpecEnabled(settings, class, spec)
    local filters = settings.specFilters
    local specs = type(filters) == "table" and filters[class]
    return type(filters) ~= "table" or type(specs) == "table" and specs[spec] == true
end

local function tooltipStatBlock(addon, candidate, player, info, offer, tooltip, tooltipData, firstSpec, settings, returning)
    local rating, ui = addon.ForeverGearRating, addon.UI
    local block = {rows = {}, pending = {}, candidate = candidate, offer = offer}
    if candidate.status == "loading" then block.pending[candidate.entry.item_id] = true end
    if not candidate.facts or not candidate.facts.level then
        for _, spec in ipairs(player.specs) do
            if tooltipSpecEnabled(settings, player.class, spec.name) then
                block.rows[1] = { spec = spec.name, result = { placement = { status = candidate.status or "unavailable" } } }
                return block
            end
        end
        return
    end
    local getter = info and readable(info.getterName)
    local args = info and readable(info.getterArgs)
    local extraCopy = EXTRA_COPY_GETTERS[getter]
    if offer then extraCopy = not offer.owned and offer.copy ~= "held" and offer.copy ~= "received" end
    local storageId, storageGUID, equippedKey, equippedContainerPosition, linkedPreview
    if offer and offer.equippedKey then
        equippedKey = offer.equippedKey
    elseif offer and offer.copySource then
        storageId, storageGUID = offer.copySource, offer.copyGUID
    elseif offer and offer.owned then
        storageId, storageGUID = offer.sourceId, offer.guid
    elseif getter == "GetBagItem" and type(args) == "table" then
        local bag, index = readable(args[1]), readable(args[2])
        if type(bag) == "number" and type(index) == "number" then
            storageId, storageGUID = bag .. ":" .. index, ui:GetStorageItemGUID(bag, index)
        end
    elseif getter == "GetInventoryItem" and type(args) == "table" and readable(args[1]) == "player" then
        local slot = readable(args[2])
        for _, definition in ipairs(addon:GetEquipmentSlotDefinitions()) do
            if definition.inventorySlotId == slot then equippedKey = definition.key; break end
        end
        if not equippedKey and candidate.facts.slot == "Quiver" then equippedContainerPosition = slot end
    elseif not extraCopy and addon.AcquisitionHighlights then
        local owner = readable(call(tooltip.GetOwner, tooltip))
        local _, source, guid, cachedLink = addon.AcquisitionHighlights:IsStorageTooltipCurrent(owner, candidate.entry.item_id,
            candidate.item_link, getter, args)
        storageId, storageGUID, linkedPreview = source, guid, cachedLink
    end
    if linkedPreview or extraCopy == nil and (tooltip == ItemRefTooltip and getter == "GetHyperlink" and readable(call(tooltip.GetOwner, tooltip)) == UIParent
        or getter == "GetInventoryItem" and type(args) == "table" and readable(args[1]) ~= "player") then extraCopy = true end
    local quantity = extraCopy and offerQuantity(tooltip, getter, args, offer, candidate)
    local snapshot = ui:GetOwnedSnapshot()
    -- The first copy of an unowned reward is never an additional copy.
    block.extraCopy = extraCopy and snapshot[candidate.entry.item_id] ~= nil
    if equippedContainerPosition then
        for key, entry in pairs(snapshot.equippedSlots or {}) do
            if entry.bagId and entry.slotId == equippedContainerPosition then equippedKey = key; break end
        end
    end
    local offerAssessments = offer and offer.assessments or {}
    local checkpoint = rating:GetWorkCheckpoint()
    if checkpoint then checkpoint() end
    block.nativeRequirement = candidate.facts.level > player.level
        and addon:TooltipHasLevelRequirement(tooltip, candidate.facts.level, tooltipData)
    local inventoryPending
    local function pending(result)
        if not result then return end
        if result.status == "loading" or result.placement and result.placement.status == "loading" then block.waiting = true end
        for id in pairs(result.pending or {}) do block.pending[id] = true end
        for _, purpose in ipairs(result.purposes or {}) do pending(purpose.result) end
        for _, build in ipairs(result.buildOutcomes or {}) do pending(build.result) end
        pending(result.forecast)
    end
    local function addSpec(spec)
        local context = rating:GetContext(player.class, spec.name, player.phase, player.level, snapshot)
        if context then
            inventoryPending = context.pending
            local assessment
            for _, existing in ipairs(offerAssessments) do
                if existing.spec.name == spec.name and not existing.badgeOnly then
                    assessment = existing
                    break
                end
            end
            local held, storageResult, storageRevision
            if not assessment and (#offerAssessments == 0 or offer.kind ~= "quest") then
                if checkpoint then checkpoint() end
                local result
                if storageId and not snapshot.equippedOnly then
                    storageRevision = addon.ForeverScoring.revision
                    result = rating:GetStorageComparison(context, candidate, storageId, storageGUID)
                    if result then
                        held = context.storageCopies[storageId]
                        if getter == "GetBagItem" or offer and offer.row then storageResult = result end
                    end
                elseif equippedKey then
                    held = context.equipmentFacts[equippedKey]
                    if held and held.facts and rating:SameExactItemLink(candidate.entry.item_id, candidate.item_link, held.item_link) then
                        result = rating:GetHeldComparison(context, held)
                    else held = nil end
                end
                if not result and (storageId or equippedKey) then
                    result = {status = "loading", placement = {status = "loading"}}
                end
                assessment = {result = result or addon.ForeverItemDisplays:CompareItem(context, candidate, extraCopy, quantity)}
            end
            if assessment then
                if checkpoint then checkpoint() end
                pending(assessment.result)
                local row = {spec = spec.name, activeSpec = spec.role == "active", result = assessment.result, assessment = assessment,
                    item = candidate.facts, context = context, advisory = assessment.advisory}
                block.rows[#block.rows + 1] = row
                if not linkedPreview and not extraCopy then block.ownership = block.ownership or assessment.result.ownership end
                block.ownership = offer and OWNED_LABELS[offer.copy] and offer.copy or block.ownership
                if not offer and getter == "GetSendMailItem" then block.ownership = "mail" end
                if not offer and getter == "GetTradePlayerItem" then block.ownership = "trade" end
                -- Do not hold the recovered row's badge while rebuilding
                -- both tooltip modes after a missing fact arrives.
                if firstSpec and not returning then firstSpec(block); firstSpec = nil end
                local highlights = addon.AcquisitionHighlights
                if highlights and storageResult then
                    if checkpoint then checkpoint(.11) end
                    highlights:PublishStorageComparison(storageId, context, spec, storageResult, offer, player, storageRevision)
                end
                if firstSpec then firstSpec(block); firstSpec = nil end
                row.view, row.summary, row.summarySlot = tooltipLevelingView(addon, context, candidate, assessment,
                    spec, offer, block.nativeRequirement)
                if not row.result.referenceMissing and not row.advisory and row.result.status ~= "loading" and not snapshot.equippedOnly and not (offer and offer.kind == "quest")
                    and rating:CanCompareAdvisory(context) then
                    row.projectionScope = { live = true, ownedCopy = held or offer and offer.owned and context.storageCopies[offer.sourceId],
                        extraCopy = extraCopy, quantity = quantity }
                end
            end
        end
    end
    for _, spec in ipairs(player.specs) do
        if snapshot.equippedOnly and #block.rows > 0 then break end
        if tooltipSpecEnabled(settings, player.class, spec.name) then
            if checkpoint then checkpoint() end
            addSpec(spec)
        end
    end
    for id in pairs(inventoryPending or {}) do block.pending[id] = true end
    for id, request in pairs(ui.pendingItemLoads or {}) do
        if request.ownedMetadata then block.pending[id] = true end
    end
    local _, unavailable = rating:UnresolvedEquippedAdvice(snapshot)
    block.unavailableFacts = unavailable
    for id in pairs(unavailable or {}) do block.pending[id] = nil end
    if #block.rows > 0 then return block end
end

-- Compact set changes describe a physical swap. Only share a warning
-- across roles when we can name both exact copies and the slot. Leave
-- composite swaps and projections attached to their original verdicts.
local function compactSetNotes(tooltip)
    local nextLine, seen = #tooltip.lines + 1
    return function(trace, reverse, text, family)
        local from, to, slot
        for key, old in pairs(trace.before) do
            if old ~= trace.after[key] then
                if slot then return end
                slot, from, to = key, old, trace.after[key]
            end
        end
        if not from or not to or not from.item_link or not to.item_link then return end
        for key in pairs(trace.after) do if not trace.before[key] then return end end
        if reverse then from, to = to, from end
        local named = reverse and to or from
        local name = named.facts and named.facts.name or named.name
        if not name then return end
        local key = table.concat({slot, from.item_link, to.item_link, family or "", text}, "\031")
        if seen and seen[key] then return true end
        seen = seen or {}
        seen[key] = true
        local lead = (reverse and "With " or "Replacing ") .. name
        local count = #tooltip.lines
        tooltip:AddLine(family and text or lead .. " · " .. text, 1, .82, .4, true)
        if not tooltip.lines.unreadable and #tooltip.lines == count + 1 then
            -- Keep the authored acquisition and native lines ahead of this
            -- note, outside the colored per-purpose groups.
            table.insert(tooltip.lines, nextLine, table.remove(tooltip.lines))
            nextLine = nextLine + 1
        end
        return true
    end
end

local function renderSpecBlocks(tooltip, statBlock, matches, selection, expanded, prepared, step)
    local blocks, bySpec = {}, {}
    for _, row in ipairs(statBlock and statBlock.rows or {}) do
        row.class, row.matches = selection.class, {}
        blocks[#blocks + 1] = row
        bySpec[row.class .. "/" .. row.spec] = row
    end
    for _, match in ipairs(matches) do
        local key = match.class .. "/" .. match.spec
        local row = bySpec[key]
        if not row then
            row = { class = match.class, spec = match.spec, matches = {} }
            blocks[#blocks + 1] = row
            bySpec[key] = row
        end
        row.matches[#row.matches + 1] = match
    end
    local preview = prepared.guidePreview
    if preview then
        local row = bySpec[preview.class .. "/" .. preview.spec]
        if row then row.guideEvidence = preview.evidence
        else
            blocks[#blocks + 1] = {class = preview.class, spec = preview.spec, matches = {},
                guideEvidence = preview.evidence}
        end
    end
    local widgets, rating = BigBiSList.Widgets, BigBiSList.ForeverGearRating
    local shared = not expanded and statBlock and compactSetNotes(tooltip)
    for _, row in ipairs(blocks) do
        if step then step() end
        local spec = row.class == selection.class and row.spec or row.class .. " " .. row.spec
        widgets:AddTooltipSpec(tooltip, row.class, row.spec, spec)
        local raid = prepared.phase == "raid-1"
        local phase = raid and prepared.phase or row.context and row.context.phase or prepared.phase
        local evidence = row.guideEvidence or (raid or not prepared.discoverySlot) and (not prepared.preview or row.result)
            and rating:GetPublishedSituations(row.class, row.spec, phase, prepared.itemId, prepared.itemLink, row.result)
        local guideRank = phase ~= LEVELING_PHASE_KEY and evidence and evidence.recommendation and evidence.recommendation.guide_rank
        if phase ~= LEVELING_PHASE_KEY then widgets:AddGuideRecommendation(tooltip, evidence, expanded)
        else widgets:AddSituationRows(tooltip, evidence, expanded) end
        if row.result then
            local advisory = row.advisory
            if advisory and not expanded and row.context.level < 58 then
                advisory = {}
                for _, projection in ipairs(row.advisory) do
                    if projection.id ~= "pre_raid" then advisory[#advisory + 1] = projection end
                end
            end
            if row.result.gearReference then
                tooltip:AddLine("  "..BigBiSList:GetGearReferenceLabel(row.result.gearReference).." · Reference talents",.86,.89,.95,true)
            elseif not row.result.referenceMissing and (guideRank or statBlock.extraCopy) then
                tooltip:AddLine(statBlock.extraCopy and "  Additional copy" or "  Your gear", .86, .89, .95, false)
            end
            widgets:AddPurposeRows(tooltip, row.result, row.view, expanded, advisory, step, shared)
            if row.view and row.view.requirement then tooltip:AddLine(row.view.requirement, 0.76, 0.8, 0.86, false) end
            local choice = row.assessment or row
            local offer = statBlock and statBlock.offer
            local savedLabel = not row.assessment and offer and offer.badgeLabels and offer.badgeLabels[row.spec]
            if choice.bestChoice or savedLabel == "" then tooltip:AddLine("Best reward", 0.86, 0.88, 0.91, false)
            elseif choice.bestPurposes then
                tooltip:AddLine("Best for " .. table.concat(choice.bestPurposes, ", "), 0.86, 0.88, 0.91, true)
            elseif savedLabel then
                tooltip:AddLine("Best for " .. savedLabel, 0.86, 0.88, 0.91, true)
            end
            local future=row.result.forecast and row.result.forecast.level or row.view and row.view.previewLevel
            if future then tooltip:AddLine("At level " .. future, 0.76, 0.8, 0.86, false) end
            if choice.guaranteed then tooltip:AddLine("Includes guaranteed reward", 0.76, 0.8, 0.86, false) end
            if expanded then
                local placement = row.result.placement
                if not guideRank and not prepared.discoverySlot and not raid then
                    if row.result.bis then
                        local color = widgets.Theme.bisRank
                        tooltip:AddLine(placement.phase == "PR" and "Pre-Raid BiS" or "BiS", color[1], color[2], color[3], false)
                    end
                    if row.view and row.view.compact and not row.view.compact:match("points$") then
                        tooltip:AddLine(row.view.compact:gsub("–", "-"), 0.76, 0.8, 0.86, false)
                    end
                    if placement and placement.rank then
                        tooltip:AddDoubleLine("Guide rank", "#" .. placement.rank .. " / " .. placement.total,
                            0.76, 0.8, 0.86, 0.76, 0.8, 0.86)
                    elseif placement and not placement.score and not row.result.referenceMissing
                        and not (row.view and row.view.compact) then
                        tooltip:AddLine(rating:Label(placement, "compact"), 0.76, 0.8, 0.86, false)
                    end
                    if row.view and row.view.compactRange and row.view.compactRange ~= row.view.compact then
                        tooltip:AddLine(row.view.compactRange:gsub("–", "-"), 0.76, 0.8, 0.86, false)
                    end
                end
                if row.result.bank then tooltip:AddLine("Includes bank gear", 0.76, 0.8, 0.86, false) end
            end
        elseif not guideRank then tooltip:AddLine("Guide pick", 0.76, 0.8, 0.86, false) end
        if expanded then
            for _, match in ipairs(row.matches) do
                if not guideRank or match.leveling then
                    local _, summary = lineForTooltipMatch(match)
                    local color = match.leveling and {0.76, 0.8, 0.86} or widgets.Theme.bisRank
                    tooltip:AddLine((match.leveling and "Guide: " or "BiS: ") .. summary, color[1], color[2], color[3], false)
                end
            end
        end
    end
end

local function tooltipSource(info)
    local getter = info and readable(info.getterName)
    local args = getter and readable(info.getterArgs)
    if type(args) == "table" then
        local first, second = readable(args[1]), readable(args[2])
        if type(first) == "string" or type(first) == "number" then
            return getter .. "/" .. tostring(first) .. "/" .. tostring(second)
        end
    end
    return getter
end

local function managedBinding(owner)
    local item = owner and readable(owner.BGR)
    if type(item) ~= "table" then return end
    local location = readable(item.itemLocation)
    local bag, slot
    if type(location) == "table" then bag, slot = readable(location.bagID), readable(location.slotIndex) end
    return table.concat({tostring(readable(item.itemID)), tostring(readable(item.itemLink)), tostring(readable(item.guid)),
        tostring(bag), tostring(slot)}, "/")
end

local function hoverOwnerMatches(tooltip, state, allowPendingBinding)
    local owner = state.owner
    if tooltip.__bigBisListState ~= state or readable(call(tooltip.GetOwner, tooltip)) ~= owner
        or owner and owner.__bigBisTooltipGeneration ~= state.generation then return end
    if not owner or managedBinding(owner) == state.managedBinding then return true end
    -- A live Baganator redraw can temporarily drop its GUID and location.
    -- The pending native tooltip still has to prove the same physical copy.
    return allowPendingBinding and state.managedBinding and state.nativeGUID and state.bag ~= nil and state.bagSlot ~= nil
        and readable(call(owner.GetBagID, owner)) == state.bag
        and readable(call(owner.GetID, owner)) == state.bagSlot
end

local function tooltipStillMatches(tooltip, state)
    if not shouldAnnotateTooltip(tooltip) or not hoverOwnerMatches(tooltip, state)
        or tooltip.IsShown and not readable(call(tooltip.IsShown, tooltip)) then return end
    local info = primaryInfo(tooltip)
    local itemId, link = tooltipIdentity(tooltip, nil, info, state.bag, state.bagSlot)
    if itemId ~= state.itemId or link ~= state.link
        or tooltipSource(info) ~= state.source then return end
    if state.nativeGUID and BigBiSList.UI:GetStorageItemGUID(state.bag, state.bagSlot) ~= state.nativeGUID then return end
    if state.inventoryBagSlot then
        local currentLink = call(GetInventoryItemLink, "player", state.inventoryBagSlot)
        if not BigBiSList.ForeverGearRating:SameExactItemLink(itemId, link, currentLink) then return end
    end
    local highlights = BigBiSList.AcquisitionHighlights
    if highlights and state.offer and not state.offer.owned then
        local offer = highlights:GetTooltipOffer(state.owner, itemId, state.link)
        if not offer or offer.kind ~= state.offer.kind or offer.sourceId ~= state.offer.sourceId
            or offer.quantity ~= state.offer.quantity then return end
    end
    if highlights and (state.bag ~= nil or state.storageOffer or state.managedBinding or state.nativeStorageRow) then
        local current, source = highlights:IsStorageTooltipCurrent(state.owner, itemId, state.link,
            info and readable(info.getterName), info and readable(info.getterArgs))
        if not current or source and state.bag ~= nil and source ~= state.bag .. ":" .. state.bagSlot then return end
        if state.storageOffer and state.offer.remoteBank and source ~= state.offer.sourceId then return end
    end
    return true, info
end

function BigBiSList:GetLiveStorageHover()
    local tooltip = GameTooltip
    local state = tooltip and tooltip.__bigBisListState
    if state and state.bag ~= nil and state.bagSlot and state.link and not state.identityPending
        and tooltipStillMatches(tooltip, state) then
        return state.bag .. ":" .. state.bagSlot, state.itemId, state.link, state.nativeGUID
    end
end

local function tooltipExpanded(addon, settings)
    return (addon.isForever and settings.compact == false) or not not (settings.showAllOnAlt and IsAltKeyDown and IsAltKeyDown())
end

function BigBiSList:DiscoveryExplanation(slot, compared)
    if compared or slot == "Acquisition" then return "Item identified. Acquisition and unlock requirements remain unconfirmed." end
    return "Item identified. Acquisition and unlock requirements remain unconfirmed. A comparison requires verified stats and effects."
end

local function prepareItemTooltip(self, tooltip, itemId, itemLink, owner, info, settings, tooltipData, source)
    local showExpanded = source and source.expanded
    if showExpanded == nil then showExpanded = tooltipExpanded(self, settings) end
    local row = owner and (owner.detailData or owner.gearData)
    if self.UI and self.UI.ownershipUpdating or row and row.item_id == itemId and row.guideFreshness and row.guideFreshness.stale then
        return {updating = true, matches = {}, selection = {}, rawCount = 0, maxRows = 0, expanded = showExpanded}
    end
    local offer, mark = source and source.offer, source and source.mark
    local live, statBlock = source and source.player
    local comparisonContext = comparisonTooltipContext(tooltip)
    local rowVerdict = row and row.item_id == itemId and (row.targetVerdict or row.stat_swap or row.gearSwap)
    local raidRow = row and row.item_id == itemId and row.phase == "raid-1"
    local raidAdvice = raidRow and row.class and row.spec and self.UI and self.UI.CheckedRaidAdvice
        and tooltipSpecEnabled(settings, row.class, row.spec) and self.UI:CheckedRaidAdvice(row, itemLink)
    local pendingDiscovery = raidRow and row.discoveryPending and row.slot or self.ForeverItemDisplays and self.ForeverItemDisplays:PendingDiscoverySlot(itemId, itemLink)
    -- An unconfirmed route cannot supply gear facts. An independently reviewed
    -- exact catalog entry can still support a personal comparison on hover.
    local allowComparison = not pendingDiscovery
    if pendingDiscovery and itemLink and pendingDiscovery ~= "Acquisition" and not addonTooltip(tooltip) then
        allowComparison = self.ForeverItemDisplays:ReviewedComparisonFacts(itemId, itemLink)
    end
    if self.ForeverGearRating and itemLink and self.UI and self.UI.GetOwnedSnapshot
        and not comparisonContext and not rowVerdict and not raidAdvice and allowComparison then
        live = self:GetTooltipPlayerContext()
        if live and addonTooltip(tooltip) and self.UI:GetSelection().class ~= live.class then live = nil end
        local exactLink = offer and offer.owned and offer.link or itemLink
        if source and source.compared then
            statBlock = source.statBlock
        else
            local candidate = live and self.ForeverGearRating:GetTooltipItem(itemId, exactLink)
            if candidate then
                statBlock = tooltipStatBlock(self, candidate, live, info, offer, tooltip, tooltipData, source and source.firstSpec,
                    settings, source and source.returning)
            else live = nil end
        end
    end
    local selection = comparisonContext or live or self:GetCharacterDB().selection or {}
    local effectivePhaseKey = comparisonContext and comparisonContext.phase
        or (live and live.phase) or (self.GetEffectivePhaseKey and self:GetEffectivePhaseKey(selection) or selection.phase)
    local external = self.isForever and not comparisonContext and not addonTooltip(tooltip) and (live or self:GetTooltipPlayerContext())
    if raidRow then effectivePhaseKey = "raid-1"
    elseif external then effectivePhaseKey = external.guidePhase or external.phase end
    local levelingMode = effectivePhaseKey == LEVELING_PHASE_KEY
    local selectedLevel = levelingMode and ((live and live.level)
        or (comparisonContext and comparisonContext.level) or (self.GetSelectedLevelingLevel and self:GetSelectedLevelingLevel())) or nil
    local selectedSpecFirst = comparisonContext ~= nil or settings.selectedSpecFirst ~= false
    local specFilters = settings.specFilters
    local priorityContext = live and { playerClass = live.class, playerSpec = live.spec } or getTooltipPriorityContext()
    priorityContext = priorityContext or {}
    if comparisonContext then priorityContext.playerClass, priorityContext.playerSpec = selection.class, selection.spec end
    priorityContext.selectedPhase = effectivePhaseKey
    priorityContext.itemLink = itemLink

    local groupedMatches = {}
    local first = statBlock and statBlock.rows[1]
    local preview = source and source.preview
    local rawMatches = source and source.rawMatches
    local step = self.ForeverGearRating and self.ForeverGearRating:GetWorkCheckpoint()
    if effectivePhaseKey == "raid-1" or pendingDiscovery or preview or levelingMode and first and first.summary and first.summary.packed then
        rawMatches = {}
    elseif not rawMatches then
        if step then step(.14) end
        rawMatches = levelingMode
            and self:GetLevelingTooltipMatches(itemId, selection.class, selection.spec, selectedLevel, selectedSpecFirst, specFilters, priorityContext, itemLink)
            or self:GetTooltipMatches(itemId, selection.class, selection.spec, selectedSpecFirst, specFilters, priorityContext)
        if source then source.rawMatches = rawMatches end
    end
    local guidePreview
    if (effectivePhaseKey == "raid-1" or not pendingDiscovery) and self.ForeverGearRating and (not statBlock or #statBlock.rows == 0) then
        local context = comparisonContext or live or (not addonTooltip(tooltip) and self:GetTooltipPlayerContext()) or selection
        local class, spec = context.class, context.spec
        if raidRow then class, spec = row.class, row.spec end
        local phase = effectivePhaseKey == "raid-1" and effectivePhaseKey or context.phase or effectivePhaseKey
        if phase ~= LEVELING_PHASE_KEY and class and spec
            and tooltipSpecEnabled(settings, class, spec) then
            local evidence = self.ForeverGearRating:GetPublishedSituations(class, spec, phase, itemId, itemLink)
            if evidence and evidence.recommendation then
                local claim = evidence.recommendation
                if raidRow and not row.outfitPosition and row.raidClaim == claim and claim.kind == "ranked" and claim.order then
                    local label = self.Widgets:GuideGradeLabel(claim.grade)
                    if claim.condition and claim.condition ~= claim.grade then label = label .. " · " .. claim.condition end
                    evidence.raidLabel = claim.publisher .. " · #" .. claim.order .. " · " .. label
                    if not pendingDiscovery and not self:RaidConfirmed(row.stat_identity) then
                        evidence.raidLabel = evidence.raidLabel .. " · Acquisition unconfirmed"
                    end
                end
                guidePreview = {class = class, spec = spec, evidence = evidence}
            end
        end
    end
    local acquisition = self.isForever and self.UI and self.UI.AcquisitionBrief and self.UI:AcquisitionBrief(itemId, itemLink, true)
    local baseStats
    if effectivePhaseKey == "raid-1" and itemLink and self.Widgets.KnownItemStats then
        -- Full native item descriptions already display the base stats.
        local body = tooltipData and readable(tooltipData.lines) and tooltipData.lines
        if raidRow or showExpanded or not (type(body) == "table" and body[2]) then
            baseStats = self.Widgets:KnownItemStats(itemId, itemLink)
        end
    end
    local sellerStep
    if raidAdvice and row.raidRoute and row.raidRoute.reportedSeller and row.discoveryRoute then
        local price, step = self.UI:ReportedVendorStep(row)
        if price and pendingDiscovery and not showExpanded then
            acquisition, sellerStep = price, step
        else
            acquisition = row.discoveryRoute
        end
    end
    if #rawMatches == 0 and not statBlock and not raidAdvice and not guidePreview and not mark and not pendingDiscovery and not acquisition then return end
    if #rawMatches > 0 then
        if step then step(.12) end
        groupedMatches = levelingMode
            and self:GetGroupedLevelingTooltipMatches(itemId, selection.class, selection.spec, selectedLevel, selectedSpecFirst, specFilters, priorityContext, showExpanded, itemLink, rawMatches)
            or self:GetGroupedTooltipMatches(itemId, selection.class, selection.spec, selectedSpecFirst, specFilters, priorityContext, showExpanded, rawMatches)
    end
    local matches = groupedMatches
    if self.isForever and not levelingMode then
        -- Legacy matches may have no claim in the published Guide.
        -- Keep their independent personal assessment in the stat block.
        matches = {}
        for _, match in ipairs(groupedMatches) do
            if match.phase_summary ~= "" then matches[#matches+1] = match end
        end
    end
    local maxRows = showExpanded and #matches or (settings.compact and 4 or 8)
    return {
        offer = offer, statBlock = statBlock, mark = mark, live = live, selection = selection,
        itemId = itemId, itemLink = itemLink, phase = effectivePhaseKey,
        guidePreview = guidePreview, preview = preview, discoverySlot = pendingDiscovery, acquisition = acquisition,
        raidAdvice = raidAdvice, sellerStep = sellerStep, baseStats = baseStats,
        matches = matches, rawCount = #rawMatches, maxRows = maxRows, expanded = not not showExpanded,
    }
end

local function unresolvedGearLabel(addon, pending, label)
    if not next(pending or {}) then return end
    local names = {}
    for id in pairs(pending) do
        local item = addon.ForeverGearRating:GetPublishedFacts(tostring(id))
        names[#names + 1] = item and item.name or ("item " .. tostring(id))
    end
    table.sort(names)
    local items = table.concat(names, ", ", 1, math.min(3, #names))
    if #names > 3 then items = items .. (" and %d more"):format(#names - 3) end
    return label .. items
end

local function tooltipPresentation(self, prepared, settings, checkpoint)
    local offer, statBlock, mark = prepared.offer, prepared.statBlock, prepared.mark
    local live, selection, matches = prepared.live, prepared.selection, prepared.matches
    local showExpanded, maxRows = prepared.expanded, prepared.maxRows
    local tooltip = self.Widgets:TooltipPresentation()
    local lines = tooltip.lines
    if not self.isForever then tooltip:AddLine(" ") end
    local ownership = statBlock and OWNED_LABELS[statBlock.ownership]
    if ownership then
        tooltip:AddDoubleLine("Big BiS List", ownership, 1, 0.82, 0.28, 0.72, 0.77, 0.84)
    else
        tooltip:AddLine("Big BiS List", 1.0, 0.82, 0.28)
    end
    if prepared.raidAdvice then
        tooltip:AddLine(prepared.raidAdvice, 0.92, 0.90, 0.83, true)
    end
    if prepared.acquisition then tooltip:AddLine(prepared.acquisition, 0.86, 0.88, 0.91, true) end
    if prepared.baseStats then tooltip:AddLine(prepared.baseStats, 0.86, 0.88, 0.91, true) end
    if prepared.sellerStep then
        tooltip:AddLine(prepared.sellerStep, 0.86, 0.88, 0.91, true)
    elseif prepared.discoverySlot then
        local concise = prepared.raidAdvice and prepared.acquisition and not showExpanded
        if not concise then tooltip:AddLine("Provisional", 1, 0.82, 0.28) end
        local note = self:DiscoveryExplanation(prepared.discoverySlot, statBlock or prepared.raidAdvice)
        if prepared.acquisition then
            note = concise and "Provisional · Unlock requirements unconfirmed." or "Unlock requirements unconfirmed."
            if not statBlock and not prepared.raidAdvice and prepared.discoverySlot ~= "Acquisition" then
                note = note .. " A comparison requires verified stats and effects."
            end
        end
        tooltip:AddLine(note, 0.86, 0.88, 0.91, true)
    end
    if prepared.updating then
        tooltip:AddLine("Updating", 0.83, 0.85, 0.88, false)
        return lines, tooltip:Signature()
    end
    if mark and mark.sellValue then
        local money = readable(call(GetMoneyString, mark.sellValue))
        tooltip:AddLine(money and ("Highest sell value · " .. money) or "Highest sell value", 0.86, 0.88, 0.91, true)
    end
    if statBlock then
        if not live.spec and #statBlock.rows > 1 then tooltip:AddLine("Spec previews", 0.72, 0.77, 0.84) end
    end

    if self.isForever then
        renderSpecBlocks(tooltip, statBlock, matches, selection, showExpanded, prepared, checkpoint)
        local pending = prepared.pending or statBlock and unresolvedGearLabel(self, statBlock.pending, "Waiting for item data: ")
        local unavailable = statBlock and unresolvedGearLabel(self, statBlock.unavailableFacts, "Item data unavailable: ")
        if pending then tooltip:AddLine(pending, 0.76, 0.8, 0.86, true) end
        if unavailable then tooltip:AddLine(unavailable, 0.76, 0.8, 0.86, true) end
    else
        for index = 1, math.min(#matches, maxRows) do
            local match = matches[index]
            local left, right = lineForTooltipMatch(match)
            if match.scoring_label and match.class == selection.class and match.spec == selection.spec then
                right = right .. " · " .. match.scoring_label
            end
            local selected = match.class == selection.class and match.spec == selection.spec
            if selected then
                tooltip:AddDoubleLine(left, right, 1.0, 0.9, 0.62, 1.0, 0.9, 0.62)
            else
                tooltip:AddDoubleLine(left, right, 0.76, 0.8, 0.86, 0.76, 0.8, 0.86)
            end
        end
    end

    local rawDiffersFromGrouped = prepared.rawCount ~= #matches
    local hasHiddenRows = #matches > maxRows
    if not showExpanded and settings.showAllOnAlt and (statBlock or prepared.guidePreview or rawDiffersFromGrouped or hasHiddenRows) then
        tooltip:AddLine("Alt for details", 0.62, 0.66, 0.72)
    end
    return lines, tooltip:Signature()
end

-- Build frame-independent lines while the exact item and its ownership are known.
function BigBiSList:PrepareAdviceTooltip(entry, mark, info, checkpoint, onNormal)
    local settings = self:GetAccountDB().profile.tooltips
    if settings.enabled == false then return {} end
    local prepareExpanded = settings.compact == false or settings.showAllOnAlt
    local source = {offer = entry, mark = mark, expanded = false}
    checkpoint(.15)
    local prepared = prepareItemTooltip(self, {}, entry.itemId, entry.link, nil, info, settings, nil, source)
    if not prepared or prepared.updating then return end
    local block = prepared.statBlock
    if block and next(block.pending) then self.UI:QueueStatLoads(block.pending); return end
    local level, requirements = nil, {}
    for _, row in ipairs(block and block.rows or {}) do
        checkpoint()
        if row.projectionScope then
            row.advisory = self.ForeverGearRating:GetAdvisoryComparisons(row.context, block.candidate, row.projectionScope) or {}
            row.projectionScope = nil
        end
        local waiting = false
        local function observe(result)
            if not result then return end
            if result.status == "unavailable" or result.blocker then entry.unavailable = true end
            if result.defenseUnconfirmed then entry.defenseUnconfirmed = true end
            if result.status == "loading" then waiting = true end
            for id in pairs(result.pending or {}) do block.pending[id], waiting = true, true end
        end
        local function observeSwap(swap)
            if not swap then return end
            observe(swap)
            observe(swap.placement)
            observe(swap.forecast)
        end
        observeSwap(row.result)
        for _, projection in ipairs(row.advisory or {}) do observeSwap(projection.result) end
        if waiting then self.UI:QueueStatLoads(block.pending); return end
        if row.view and row.view.requirement then requirements[row] = row.view.requirement end
        level = row.item and row.item.level
    end
    local function capture(value)
        checkpoint(.12)
        local lines, signature = tooltipPresentation(self, value, settings, checkpoint)
        local result = {lines = lines, signature = signature}
        if next(requirements) then
            -- Do not yield between hiding the native requirement and
            -- restoring it. Other readers must see a complete model.
            checkpoint(.16)
            for row in pairs(requirements) do row.view.requirement = nil end
            local native, key = tooltipPresentation(self, value, settings)
            for row, text in pairs(requirements) do row.view.requirement = text end
            result.native = {lines = native, signature = key}
        end
        return result
    end
    local model = {normal = capture(prepared), level = level}
    if onNormal then onNormal(model) end
    if prepareExpanded then
        for _, row in ipairs(block and block.rows or {}) do
            checkpoint()
            self.ForeverGearRating:GetSwapExplanation(row.result)
            for _, projection in ipairs(row.advisory or {}) do self.ForeverGearRating:GetSwapExplanation(projection.result) end
        end
        checkpoint(.15)
        source.expanded, source.statBlock, source.compared = true, block, true
        local expanded = prepareItemTooltip(self, {}, entry.itemId, entry.link, nil, info, settings, nil, source)
        if not expanded or expanded.updating then return end
        model.expanded = capture(expanded)
    end
    return model
end

local function capturePresentation(addon, prepared, settings, checkpoint)
    if not prepared then return end
    checkpoint()
    local lines, signature = tooltipPresentation(addon, prepared, settings, checkpoint)
    return {lines = lines, signature = signature}
end

local function publishHover(addon, tooltip, state, settings, immediate, checkpoint, defer, terminalNotice)
    local expanded = tooltipExpanded(addon, settings)
    local mode = expanded and state.expandedAdvice or state.normalAdvice
    local expandedMode = expanded and state.expandedAdvice ~= nil
    state.expanded = expanded
    if not mode then return end
    local widgets, key = addon.Widgets, state.sectionKey
    local section = tooltip.__bigBisTextSection or tooltip.__bigBisSection
    local firstDraw = not section or not section.signature or section.identity ~= key
    local function current()
        return tooltipStillMatches(tooltip, state) and tooltipExpanded(addon, settings) == expanded
            and (expanded and state.expandedAdvice or state.normalAdvice) == mode
            and state.revision == addon.ForeverScoring.revision
            and state.ownership == (addon.UI.domainVersions and addon.UI.domainVersions.ownership)
            and state.updating == not not addon.UI.ownershipUpdating
    end
    -- A scan alone is not a changed input. Give an unconfirmed scan one
    -- frame to finish before replacing a settled section with a notice.
    if state.updating and not addon.UI.equipmentSwap and not firstDraw and not immediate and C_Timer and C_Timer.After then
        C_Timer.After(0, function()
            if current() then widgets:QueueTooltipSection(tooltip, mode.lines, mode.signature, expandedMode, key, current, true) end
        end)
        return
    end
    local normal = state.normalAdvice
    local synchronous = immediate or firstDraw and not (checkpoint or defer)
    local rating = addon.ForeverGearRating
    local budget = rating:GetFrameBudget()
    local constrained = synchronous and not state.identityPending and C_Timer and C_Timer.After
        and rating:GetFrameSpent() + .25 > budget
    local largeExpansion = synchronous and expandedMode and normal and mode ~= normal and #mode.lines > #normal.lines
        and C_Timer and C_Timer.After and (budget <= .5 or constrained) and not terminalNotice
    if constrained and (terminalNotice or firstDraw and not expandedMode) then
        -- Preserve every colored line immediately when a second compact
        -- hover in the same frame has too little time for styled layout.
        widgets:SetTooltipTextSection(tooltip, mode.lines, mode.signature, key)
    elseif largeExpansion and state.defenseRecovering and firstDraw then
        widgets:SetTooltipTextSection(tooltip, mode.lines, mode.signature, key)
    elseif largeExpansion then
        if firstDraw then widgets:SetTooltipSection(tooltip, normal.lines, normal.signature, false, key) end
        widgets:QueueTooltipSection(tooltip, mode.lines, mode.signature, expanded, key, current, true)
    elseif constrained and not firstDraw then
        widgets:QueueTooltipSection(tooltip, mode.lines, mode.signature, expandedMode, key, current, true)
    elseif synchronous then
        widgets:SetTooltipSection(tooltip, mode.lines, mode.signature, expandedMode, key)
    -- Paint the primary verdict in the producing job, before it moves on
    -- to secondary specs. Keep the same combat budget and ownership guard.
    elseif checkpoint and (firstDraw or not widgets:IsTooltipSectionCurrent(tooltip, key, mode.signature)) then
        widgets:PaintTooltipSection(tooltip, mode.lines, mode.signature, expandedMode, key, checkpoint, current)
    else
        widgets:QueueTooltipSection(tooltip, mode.lines, mode.signature, expandedMode, key, current, checkpoint ~= nil or defer)
    end
end

local function enablePrimaryExpansion(addon, tooltip, state, settings, first, source, current, info, data)
    if not settings.showAllOnAlt or first.waiting or not first.rows[1] or not first.rows[1].activeSpec then return end
    -- The producer will append the other specs to this block.
    -- Keep just the finished row, and format it only on demand.
    local selection = {}
    for key, value in pairs(first) do selection[key] = value end
    local row = {}
    for key, value in pairs(first.rows[1]) do row[key] = value end
    selection.rows = {row}
    source.primaryMode = state.normalAdvice
    state.expandPrimary = function()
        if state.primaryJob or not current() or not tooltipStillMatches(tooltip, state) then return end
        local function eligible()
            return state.normalAdvice == source.primaryMode and not state.settled and current()
                and tooltipExpanded(addon, settings) and tooltipStillMatches(tooltip, state)
        end
        local job = addon.Widgets:QueueTooltipWork(function(step)
            step()
            local detail = {offer = source.offer, mark = source.mark, expanded = true, compared = true, statBlock = selection}
            local view = prepareItemTooltip(addon, tooltip, state.itemId, state.link, state.owner, info, settings, data, detail)
            local advice = capturePresentation(addon, view, settings, step)
            step()
            if not advice or not eligible() then return end
            state.expandedAdvice, state.expandPrimary = advice, nil
            publishHover(addon, tooltip, state, settings, false, step)
        end, eligible, nil, function(finished)
            if state.primaryJob == finished then state.primaryJob = nil end
        end)
        -- Run before the remaining specs, under the same hover budget.
        job.priority = -5.5
        state.primaryJob = addon.ForeverGearRating:TagWork(job, "item tooltip detail", "Alt", state.itemId)
    end
    if tooltipExpanded(addon, settings) then state.expandPrimary() end
end

local function stopPrimaryExpansion(state)
    if not state then return end
    state.expandPrimary = nil
    if state.primaryJob then state.primaryJob:Cancel("primary advice superseded") end
end

local function stopTooltipWork(state, reason)
    stopPrimaryExpansion(state)
    if state then state.requestExpansion = nil end
    if state and state.job then state.job:Cancel(reason) end
end

local function retireHover(tooltip, state, reason)
    -- Preserve the need for a breakdown, never the previous hover's closure.
    if state and state.requestExpansion then state.deferredOnHide = true end
    stopTooltipWork(state, reason)
    if state and state.identityTimeout then
        pcall(state.identityTimeout.Cancel, state.identityTimeout)
        state.identityTimeout = nil
    end
    if state then tooltip.__bigBisLastDiagnostic = state end
    if state and state.settled and state.normalAdvice and not state.waiting and not next(state.pending) then
        tooltip.__bigBisLastReady = state
    end
end

function BigBiSList:InvalidateOfferTooltip(offer, replacement)
    local function retire(tooltip)
        local state = tooltip.__bigBisListState or tooltip.__bigBisPreviousState
        if not state or state.offer ~= offer and not (state.displayIdentity and state.owner == offer.row
            and state.itemId == offer.itemId) then return end
        -- The item event can promote an unchanged offer without dropping its guide preview.
        if replacement and not offer.link and state.identityPending
            and replacement.sourceId == offer.sourceId and replacement.itemId == offer.itemId then return end
        retireHover(tooltip, state, offer.kind .. " offer changed")
        if tooltip.__bigBisLastReady == state then tooltip.__bigBisLastReady = nil end
        tooltip.__bigBisListState, tooltip.__bigBisPreviousState = nil, nil
        self.Widgets:ClearTooltipSection(tooltip)
    end
    for tooltip in pairs(itemTooltips) do retire(tooltip) end
end

function BigBiSList:CachedTooltipRebound(owner)
    local tooltip = GameTooltip
    local state = tooltip and tooltip.__bigBisListState
    if not state or state.owner ~= owner then return end
    if hoverOwnerMatches(tooltip, state)
        and (not state.storageOffer or not state.offer.remoteBank or tooltipStillMatches(tooltip, state)) then return end
    retireHover(tooltip, state, "cached button rebound")
    tooltip.__bigBisListState, tooltip.__bigBisPreviousState, tooltip.__bigBisGearAdvice = nil, nil, nil
    self.Widgets:ClearTooltipSection(tooltip)
    if state.storageOffer and state.offer.remoteBank and self.AcquisitionHighlights then
        local info = primaryInfo(tooltip)
        local _, _, _, _, unverified = self.AcquisitionHighlights:IsStorageTooltipCurrent(owner, state.itemId, state.link,
            info and readable(info.getterName), info and readable(info.getterArgs))
        if unverified then self:ScheduleItemTooltipRefresh(state.itemId, true, tooltip) end
    end
end

local function previewStorageAdvice(addon, state, settings, player, settled, pending)
    local evidence
    local phase = player and (player.guidePhase or player.phase)
    if player and player.spec and state.link and phase ~= LEVELING_PHASE_KEY
        and not addon.ForeverItemDisplays:PendingDiscoverySlot(state.itemId, state.link)
        and tooltipSpecEnabled(settings, player.class, player.spec) then
        evidence = addon.ForeverGearRating:GetPublishedSituations(player.class, player.spec, phase, state.itemId, state.link)
    end
    if not (pending or state.identityPending and not settled or evidence and evidence.recommendation) then return end
    local preview = evidence and evidence.recommendation and {class = player.class, spec = player.spec, evidence = evidence}
    local function present(expanded)
        local lines, signature = tooltipPresentation(addon, {selection = player or {}, matches = {}, rawCount = 0,
            maxRows = 0, phase = phase, guidePreview = preview, expanded = expanded,
            pending = pending or not settled and (state.identityPending and "Loading item data…" or "Comparing your gear…") or nil}, settings)
        return {lines = lines, signature = signature}
    end
    state.normalAdvice = present(false)
    state.expandedAdvice = (settings.showAllOnAlt or settings.compact == false) and present(true) or nil
end

local function previewDefenseAdvice(addon, tooltip, state, info, data, settings, player, notice)
    local authored = prepareItemTooltip(addon, tooltip, state.itemId, state.link, state.owner, info, settings, data,
        {compared = true, expanded = true})
    if not authored or authored.updating then
        previewStorageAdvice(addon, state, settings, player, false, notice)
        return
    end
    -- Publish a compact authored preview without waiting for personal work.
    local rows = {}
    for index = 1, math.min(#authored.matches, settings.compact and 4 or 8) do rows[index] = authored.matches[index] end
    authored.matches, authored.maxRows, authored.pending = rows, #rows, notice
    local lines, signature = tooltipPresentation(addon, authored, settings)
    local mode = {lines = lines, signature = signature}
    state.normalAdvice, state.expandedAdvice = mode, mode
end

local function gearNoticeIndex(advice, text)
    if not (advice and advice.lines and text) then return end
    for index, line in ipairs(advice.lines) do
        if line.method == "AddLine" and line.values[1] == text then return index end
    end
end

local function replaceWaitingNotice(advice, waiting, unavailable)
    local index = unavailable and gearNoticeIndex(advice, waiting)
    if not index then return end
    local lines = {}
    for key, line in ipairs(advice.lines) do lines[key] = line end
    local line = lines[index]
    lines[index] = {method = line.method, values = {unavailable, unpack(line.values, 2)}, style = line.style}
    return {lines = lines, signature = advice.signature .. "\030" .. unavailable}
end

local function refreshForeverTooltip(addon, tooltip, state, info, data, settings, invalidated, rehover)
    local ui, rating, highlights = addon.UI, addon.ForeverGearRating, addon.AcquisitionHighlights
    local revision, ownership, player = addon.ForeverScoring.revision,
        ui.domainVersions and ui.domainVersions.ownership, addon:GetTooltipPlayerContext()
    local input = rating:SavedInputKey(settings, addon:GetEncounterSignature())
    -- A failed dependency can invalidate the rating inventory before this
    -- same hover paints again. Keep its verified terminal status during that rebuild.
    local sameGearInputs = ownership == state.ownership and player == state.player
        and input == state.input and not ui.ownershipUpdating
    -- A successful dependency event can arrive while the old notice is
    -- still visible. Do not hold the selected spec for the remaining builds.
    local returning = invalidated and state.pending and state.pending[invalidated] and sameGearInputs
        and (state.bag or state.managedBinding)
    local failedLoad = invalidated and state.pending
        and (state.pending[invalidated] or state.unavailableFacts and state.unavailableFacts[invalidated])
        and sameGearInputs and ui.statLoadStates and ui.statLoadStates[invalidated]
    local offer, mark
    if highlights then offer, mark = highlights:GetTooltipOffer(state.owner, state.itemId, state.link) end
    local unverifiedBank
    if highlights and not (offer and offer.remoteBank) and state.managedBinding and info
        and readable(info.getterName) == "GetHyperlink" then
        local _, _, _, _, unverified = highlights:IsStorageTooltipCurrent(state.owner, state.itemId, state.link,
            "GetHyperlink", readable(info.getterArgs))
        unverifiedBank = unverified
    end
    local defense = ui.defenseSignature
    local defenseChanged = state.defense ~= defense and (state.defense ~= nil or defense == "unavailable")
        and rating:UsesLiveDefenseReference(player) and tooltipSpecEnabled(settings, player.class, player.spec)
    local oldNormal, oldExpanded = state.normalAdvice, state.expandedAdvice
    local oldWaiting
    if failedLoad and failedLoad.exhausted and state.pending[invalidated] and not defenseChanged then
        oldWaiting = unresolvedGearLabel(addon, state.pending, "Waiting for item data: ")
        local section = tooltip.__bigBisTextSection or tooltip.__bigBisSection
        if section and section.identity == state.sectionKey and section.signature then
            local published = {lines = section.lines, signature = section.signature}
            if tooltipExpanded(addon, settings) then oldExpanded = published else oldNormal = published end
        end
    end
    local changed = revision ~= state.revision or ownership ~= state.ownership or player ~= state.player
        or state.input ~= input or state.offer ~= offer or state.mark ~= mark
        or state.updating ~= not not ui.ownershipUpdating or state.unverifiedBank ~= unverifiedBank
    -- A badge can rebind between formatting and painting the selected row.
    -- Carry only the interrupted job's priority. The new offer must recheck
    -- missing facts and produce its own results for both tooltip modes.
    local rebound = (state.bag or state.managedBinding) and (state.offer ~= offer or state.mark ~= mark)
    if rebound and state.recoveringJob and state.recoveringJob == state.job and sameGearInputs and not defenseChanged then
        returning = true
    end
    local interrupted = (state.primaryJob or state.expandPrimary) and rebound
    local deferred = rehover and not changed and state.deferredOnHide
    state.deferredOnHide = nil
    if changed then
        stopTooltipWork(state, "tooltip inputs changed")
        if state.player and player and (state.player.guidePhase ~= player.guidePhase or state.player.raidPresentation ~= player.raidPresentation) then
            addon.Widgets:InvalidateTooltipSection(tooltip)
            oldNormal, oldExpanded = nil, nil
        elseif state.adviceStage == "authored advice" and state.player and player
            and state.player.phase == LEVELING_PHASE_KEY and state.player.level ~= player.level then
            -- An applied level can expire an authored range on the same item.
            -- Retire it before the current section enters the ordinary paint queue.
            ui:RunTimed("tooltip publication", addon.Widgets.InvalidateTooltipSection, addon.Widgets, tooltip)
        end
        state.revision, state.ownership, state.player, state.input = revision, ownership, player, input
        state.defense = defense
        state.offer, state.mark, state.updating = offer, mark, not not ui.ownershipUpdating
        state.storageOffer = offer and offer.owned
        state.unverifiedBank = unverifiedBank
        state.warmNormal, state.warmExpanded = nil, nil
        state.normalAdvice, state.expandedAdvice, state.settled = nil, nil, nil
        state.pending, state.waiting, state.unavailableFacts = {}, nil, nil
    elseif invalidated then
        if next(state.pending) or state.unavailableFacts and state.unavailableFacts[invalidated] then
            stopTooltipWork(state, "tooltip facts arrived")
        end
        if not state.job then state.settled = nil end
    elseif rehover then
        publishHover(addon, tooltip, state, settings, true)
        if not deferred then return end
    end
    local storageDefenseChanged = defenseChanged and (state.bag or state.managedBinding)
    if storageDefenseChanged then
        -- Retire the verdict from the previous Defense input.
        addon.Widgets:ClearTooltipSection(tooltip)
        state.defenseRecovering = defense ~= "unavailable" or nil
        if not state.defenseRecovering then
            previewDefenseAdvice(addon, tooltip, state, info, data, settings, player, "Current Defense unavailable")
            publishHover(addon, tooltip, state, settings, true)
        end
    end
    if unverifiedBank then
        if not state.settled then
            previewStorageAdvice(addon, state, settings, player, true, "Bank copy could not be verified.")
            publishHover(addon, tooltip, state, settings, true)
            state.settled, state.adviceStage = true, "unverified bank copy"
        end
        return
    end
    local function current()
        return hoverOwnerMatches(tooltip, state) and readable(call(tooltip.IsShown, tooltip))
            and revision == addon.ForeverScoring.revision
            and ownership == (ui.domainVersions and ui.domainVersions.ownership)
            and player == addon:GetTooltipPlayerContext() and state.updating == not not ui.ownershipUpdating
    end
    if deferred then
        if not tooltipExpanded(addon, settings) then
            state.requestExpansion = function()
                if not current() or state.job or not tooltipStillMatches(tooltip, state) then return end
                state.requestExpansion, state.settled = nil, nil
                refreshForeverTooltip(addon, tooltip, state, info, data, settings)
            end
            return
        end
        state.settled = nil
    end
    local warm, warming, decisionOnly
    if highlights and highlights.GetWarmTooltip and not comparisonTooltipContext(tooltip)
        and not addon.ForeverItemDisplays:PendingDiscoverySlot(state.itemId, state.link) then
        warm, warming, decisionOnly = highlights:GetWarmTooltip(state.itemId, state.link, state.owner, info, offer)
    end
    if warm and not warm.expanded and ((state.defenseRecovering or oldExpanded) and tooltipExpanded(addon, settings)
        or state.settled and state.expandedAdvice and not state.waiting and not next(state.pending or {})) then
        -- A compact-only producer must not replace a completed Alt section
        -- or interrupt the authored preview during Defense recovery.
        warm = nil
    end
    if warm then
        local native = addon:TooltipHasLevelRequirement(tooltip, warm.level, data)
        local function advice(mode)
            if not mode then return end
            if native and mode.native then mode = mode.native end
            if not (mark and mark.sellValue) then return mode end
            local money = readable(call(GetMoneyString, mark.sellValue))
            local price = money and ("Highest sell value · " .. money) or "Highest sell value"
            local lines = {mode.lines[1], {method = "AddLine", values = {price, 0.86, 0.88, 0.91, true}}}
            for index = 2, #mode.lines do lines[#lines + 1] = mode.lines[index] end
            return {lines = lines, signature = mode.signature .. "\031" .. price}
        end
        if state.warmNormal ~= warm.normal or state.warmExpanded ~= warm.expanded then
            state.warmNormal, state.warmExpanded = warm.normal, warm.expanded
            state.normalAdvice, state.expandedAdvice = advice(warm.normal), advice(warm.expanded)
            publishHover(addon, tooltip, state, settings, state.defenseRecovering)
        end
        if warm.expanded or not settings.showAllOnAlt and settings.compact ~= false then
            state.defenseRecovering = nil
            stopTooltipWork(state, "prepared tooltip available")
            state.settled, state.pending, state.waiting, state.unavailableFacts = true, {}, nil, nil
            state.adviceStage = "prepared advice"
            return
        end
    end
    if state.defenseRecovering and not state.normalAdvice then
        previewDefenseAdvice(addon, tooltip, state, info, data, settings, player, "Updating Defense comparison…")
        publishHover(addon, tooltip, state, settings, true)
    end
    if (not state.normalAdvice or invalidated) and (state.bag or state.managedBinding) then
        local pending, unavailable = rating:UnresolvedEquippedAdvice(ui.currentOwned)
        if failedLoad and failedLoad.exhausted then
            unavailable = unavailable or {}
            unavailable[invalidated] = true
        end
        local label = unresolvedGearLabel(addon, pending, "Waiting for item data: ")
            or unresolvedGearLabel(addon, unavailable, "Item data unavailable: ")
        returning = returning and not pending and not unavailable
        if pending then ui:QueueStatLoads(pending) end
        if pending or unavailable then
            state.pending, state.unavailableFacts = pending or {}, unavailable
        end
        local section = tooltip.__bigBisTextSection or tooltip.__bigBisSection
        local displayedNotice = section and section.identity == state.sectionKey and section.signature
            and gearNoticeIndex(section, label)
        if displayedNotice and not pending and sameGearInputs and not defenseChanged then
            -- A host refresh can replace its offer while the same item still has this failed dependency.
            -- Keep the complete visible section while the new offer's ordinary work runs.
            local published = {lines = section.lines, signature = section.signature}
            state.normalAdvice = state.normalAdvice or oldNormal or published
            state.expandedAdvice = state.expandedAdvice or oldExpanded
        elseif not state.normalAdvice or label and (changed or not displayedNotice) then
            local unavailableLabel = not pending and label
            local normal = replaceWaitingNotice(oldNormal, oldWaiting, unavailableLabel)
            local expanded = replaceWaitingNotice(oldExpanded, oldWaiting, unavailableLabel)
            if normal or expanded then
                state.normalAdvice, state.expandedAdvice = normal or expanded, expanded
            else
                previewStorageAdvice(addon, state, settings, player, false, label)
            end
            if state.normalAdvice then publishHover(addon, tooltip, state, settings, true, nil, nil, failedLoad and failedLoad.exhausted) end
        end
    end
    if not state.normalAdvice and not state.settled and not ui.ownershipUpdating then
        previewStorageAdvice(addon, state, settings, player)
        if state.normalAdvice then publishHover(addon, tooltip, state, settings, true) end
    end
    -- A warm producer may still be formatting another source or spec.
    -- The comparison service can already have this exact result.
    if (warming and warm) or state.job or state.settled then return end
    local source = {offer = offer, mark = mark, expanded = false, returning = returning}
    local function prepare(checkpoint, block)
        source.rawMatches = nil
        if not block and not warm and not state.defenseRecovering
            and (not oldNormal or not sameGearInputs or returning or interrupted) then
            source.firstSpec = function(first)
                if returning and (first.waiting or next(first.pending) or not first.rows[1].activeSpec) then return end
                checkpoint()
                local expanded = tooltipExpanded(addon, settings)
                if not current() or not tooltipStillMatches(tooltip, state) then return end
                -- Expanded advice must retain authored ranges while the other
                -- specs are still pending. Reuse those matches on completion.
                local primary = {offer = offer, mark = mark, expanded = expanded, compared = true,
                    statBlock = first, preview = not expanded}
                local prepared = prepareItemTooltip(addon, tooltip, state.itemId, state.link, state.owner, info, settings, data, primary)
                if expanded then source.rawMatches = primary.rawMatches end
                local mode = capturePresentation(addon, prepared, settings, checkpoint)
                local compact
                if (returning or interrupted) and expanded then
                    -- Releasing Alt needs the new offer or recovered facts too.
                    local summary = {offer = offer, mark = mark, expanded = false, compared = true,
                        statBlock = first, preview = true}
                    checkpoint()
                    local view = prepareItemTooltip(addon, tooltip, state.itemId, state.link, state.owner,
                        info, settings, data, summary)
                    compact = capturePresentation(addon, view, settings, checkpoint)
                end
                checkpoint()
                if not current() then return end
                if returning or interrupted then state.normalAdvice, state.expandedAdvice = compact, nil end
                if expanded then
                    state.expandedAdvice = mode
                else
                    state.normalAdvice = mode
                    enablePrimaryExpansion(addon, tooltip, state, settings, first, source, current, info, data)
                end
                publishHover(addon, tooltip, state, settings, false, checkpoint)
            end
        else source.firstSpec = nil end
        if block then
            for _, row in ipairs(block.rows) do
                checkpoint()
                if row.summary then
                    row.view, row.summary, row.summarySlot = tooltipLevelingView(addon, row.context,
                        block.candidate, row.assessment, row.assessment.spec or {name = row.spec}, offer, block.nativeRequirement)
                end
            end
        end
        source.statBlock, source.expanded, source.compared = block, false, block ~= nil
        local normal = prepareItemTooltip(addon, tooltip, state.itemId, state.link, state.owner, info, settings, data, source)
        if not normal then return end
        block = normal.statBlock
        for _, row in ipairs(block and block.rows or {}) do
            checkpoint()
            if row.projectionScope then
                row.advisory = rating:GetAdvisoryComparisons(row.context, block.candidate, row.projectionScope) or {}
                row.projectionScope = nil
            end
        end
        checkpoint()
        local normalAdvice = capturePresentation(addon, normal, settings, checkpoint)
        if not tooltipExpanded(addon, settings) and current() and tooltipStillMatches(tooltip, state) then
            -- Only this producer's completed compact rows can supersede
            -- its preview without losing the on-demand selected explanation.
            if source.primaryMode then source.primaryMode = normalAdvice end
            state.normalAdvice = normalAdvice
            publishHover(addon, tooltip, state, settings, false, checkpoint)
        end
        local expandedAdvice
        -- Migrated decisions have valid scores but no current explanation.
        -- Keep the swap and its drawbacks visible. Build the detailed math
        -- only when requested, just as after an equipment set change.
        local deferExpansion = (decisionOnly or ui.currentOwned and ui.currentOwned.fromSetSwitch)
            and settings.showAllOnAlt and not tooltipExpanded(addon, settings)
        if not deferExpansion and (settings.showAllOnAlt or settings.compact == false) then
            for _, row in ipairs(block and block.rows or {}) do
                checkpoint()
                rating:GetSwapExplanation(row.result)
                for _, projection in ipairs(row.advisory or {}) do
                    checkpoint()
                    rating:GetSwapExplanation(projection.result)
                end
            end
            checkpoint()
            source.statBlock, source.expanded, source.compared = block, true, true
            local expanded = prepareItemTooltip(addon, tooltip, state.itemId, state.link, state.owner, info, settings, data, source)
            expandedAdvice = capturePresentation(addon, expanded, settings, checkpoint)
        end
        return {normal = normalAdvice, expanded = expandedAdvice, block = block, deferExpansion = deferExpansion}
    end
    local function queue(block)
        local job = addon.Widgets:QueueTooltipWork(function(checkpoint)
            checkpoint()
            if not tooltipStillMatches(tooltip, state) then return end
            return prepare(checkpoint, block)
        end, current, function(result)
            if not tooltipStillMatches(tooltip, state) then return end
            state.settled = true
            stopPrimaryExpansion(state)
            state.normalAdvice, state.expandedAdvice = result and result.normal, result and result.expanded
            state.adviceStage = result and (result.block and "personal advice" or "authored advice") or "no matching advice"
            if not result then addon.Widgets:ClearTooltipSection(tooltip); return end
            local statBlock = result.block
            state.requestExpansion = nil
            if result.deferExpansion then
                state.requestExpansion = function()
                    if not current() or state.job or not tooltipStillMatches(tooltip, state) then return end
                    state.requestExpansion, state.settled = nil, nil
                    queue(statBlock)
                end
            end
            state.pending = statBlock and statBlock.pending or {}
            state.waiting = statBlock and statBlock.waiting
            state.unavailableFacts = statBlock and statBlock.unavailableFacts
            ui:QueueStatLoads(state.pending)
            publishHover(addon, tooltip, state, settings, false, nil, true)
            for _, row in ipairs(statBlock and statBlock.rows or {}) do
                if row.summary and not BigBiSListData.guide_index and (settings.showAllOnAlt or settings.compact == false) then
                    rating:RequestLevelingSummary(row.summary, {row.summarySlot}, {
                        owner = tooltip,
                        isCurrent = current,
                        onReady = function() if current() and not state.job then queue(statBlock) end end,
                    })
                end
            end
        end, function(job)
            if state.job ~= job then return end
            state.job, state.recoveringJob = nil, nil
            if job.state ~= "completed" then stopPrimaryExpansion(state) end
            if job.state == "failed" and current() and tooltipStillMatches(tooltip, state) then
                state.pending, state.waiting, state.settled = {}, nil, true
                state.normalAdvice, state.expandedAdvice = nil, nil
                state.adviceStage = "comparison unavailable"
                previewStorageAdvice(addon, state, settings, player, true)
                if state.normalAdvice then publishHover(addon, tooltip, state, settings, false, nil, true)
                else addon.Widgets:ClearTooltipSection(tooltip) end
            end
        end)
        state.job = rating:TagWork(job, "item tooltip advice", "hover", state.itemId)
        state.recoveringJob = returning and state.job or nil
    end
    queue()
end

local function pendingIdentityCurrent(tooltip, state)
    if not shouldAnnotateTooltip(tooltip) or not hoverOwnerMatches(tooltip, state, true)
        or not readable(call(tooltip.IsShown, tooltip)) then return end
    local info = primaryInfo(tooltip)
    if info ~= state.identityInfo or tooltipSource(info) ~= state.source then return end
    if state.nativeGUID and BigBiSList.UI:GetStorageItemGUID(state.bag, state.bagSlot) ~= state.nativeGUID then return end
    return info
end

local function previewDisplayIdentity(addon, tooltip, state, info, settings)
    local player = addon:GetTooltipPlayerContext()
    local source = {compared = true, player = player}
    local notice = state.identityUnavailable and "Exact item details unavailable."
        or "Waiting for exact item details…"
    local function mode(expanded)
        source.expanded = expanded
        local prepared = prepareItemTooltip(addon, tooltip, state.itemId, nil, state.owner, info, settings, nil, source)
        prepared = prepared or {selection = player or {}, matches = {}, rawCount = 0, maxRows = 0, expanded = expanded}
        prepared.pending = notice
        local lines, signature = tooltipPresentation(addon, prepared, settings)
        return {lines = lines, signature = signature}
    end
    state.normalAdvice = mode(settings.compact == false)
    state.expandedAdvice = settings.showAllOnAlt and mode(true) or nil
    state.adviceStage = state.identityUnavailable and "item link unavailable" or "item link pending"
    publishHover(addon, tooltip, state, settings, true)
end

local function hoverWake(tooltip, state, itemId)
    local info = pendingIdentityCurrent(tooltip, state)
    if not info then return end
    local id, link = tooltipIdentity(tooltip, nil, info, state.bag, state.bagSlot)
    if id ~= itemId or state.itemId and id ~= state.itemId or not link then return end
    if state.bag and not state.nativeGUID and not itemLinkFromTooltip(tooltip, nil, id) then return end
    local addon = BigBiSList
    local highlights = addon.AcquisitionHighlights
    if highlights and not state.displayIdentity and not highlights:IsStorageTooltipCurrent(state.owner, id, link,
        readable(info.getterName), readable(info.getterArgs)) then return end
    addTooltipInfoSafely(tooltip)
end

local function itemIdentityEvent(itemId, success)
    itemId, success = readable(itemId), readable(success)
    if type(itemId) ~= "number" or type(success) ~= "boolean" then return end
    for tooltip in pairs(itemTooltips) do
        local state = tooltip.__bigBisListState
        if state and state.identityPending and (not state.itemId or state.itemId == itemId) then
            if success then
                hoverWake(tooltip, state, itemId)
            elseif state.displayIdentity and not state.identityUnavailable and pendingIdentityCurrent(tooltip, state) then
                state.identityUnavailable = true
                local settings = BigBiSList:GetAccountDB().profile.tooltips
                if settings.enabled ~= false then previewDisplayIdentity(BigBiSList, tooltip, state, state.identityInfo, settings) end
            end
        end
    end
end

function BigBiSList:ShowTooltipDiagnostic()
    local tooltip = GameTooltip
    local state = tooltip and (tooltip.__bigBisListState or tooltip.__bigBisPreviousState or tooltip.__bigBisLastDiagnostic)
    if not state then return print("Big BiS List: No bag item tooltip has been observed.") end
    local stage = state.identityPending and (state.adviceStage or "waiting for the exact item link")
        or state.job and "preparing advice"
        or (state.waiting or next(state.pending or {})) and "waiting for comparison data"
        or state.adviceStage or (state.normalAdvice and "cached advice" or "checking for cached advice")
    local pending = {}
    for id in pairs(state.pending or {}) do pending[#pending + 1] = id end
    table.sort(pending)
    print(("Big BiS List: Item %s, %s · %s%s"):format(state.itemId or "unknown", state.source or "unknown source",
        stage, #pending > 0 and (" · item data " .. table.concat(pending, ", ")) or ""))
end

local function refreshTooltipForModifier(tooltip)
    if not tooltip then return end
    local addon = BigBiSList
    local database = addon.isForever and addon:GetAccountDB() or BigBiSListDB
    local settings = database and database.profile and database.profile.tooltips
    if not settings or settings.enabled == false or not settings.showAllOnAlt then return end
    local expanded = tooltipExpanded(addon, settings)
    local state = tooltip.__bigBisListState
    if state and state.expanded ~= expanded then
        if addon.isForever then
            if state.identityPending and pendingIdentityCurrent(tooltip, state) or tooltipStillMatches(tooltip, state) then
                if expanded and state.expandPrimary then state.expandPrimary() end
                if expanded and state.requestExpansion then state.requestExpansion() end
                publishHover(addon, tooltip, state, settings, true)
            end
        elseif tooltip.RefreshData then
            clearTooltipRenderGuard(tooltip)
            call(tooltip.RefreshData, tooltip)
            addTooltipInfoSafely(tooltip)
        end
    end
    local advice = tooltip.__bigBisGearAdvice
    if advice and advice.expanded ~= expanded and advice.owner and advice.owner == readable(call(tooltip.GetOwner, tooltip))
        and readable(call(tooltip.IsShown, tooltip)) then
        addon.Widgets:RefreshTooltipSection(tooltip, true)
    end
end

function BigBiSList:RetireEquipmentTooltips()
    for tooltip in pairs(itemTooltips) do
        local state = tooltip.__bigBisListState
        if state and not state.identityPending and shouldAnnotateTooltip(tooltip) then
            stopTooltipWork(state, "equipment swap")
            self.Widgets:InvalidateTooltipSection(tooltip)
        end
    end
end

function BigBiSList:ScheduleItemTooltipRefresh(itemId, restoreVisible, targetTooltip, isCurrent)
    if not self.isForever then return end
    local queued = self.queuedItemTooltips
    for tooltip in pairs(targetTooltip and {[targetTooltip] = true} or itemTooltips) do
        local state = tooltip.__bigBisListState
        if state and (not itemId or not state.identityPending and (state.itemId == itemId or state.pending[itemId]
            or state.unavailableFacts and state.unavailableFacts[itemId])) then
            queued = queued or {}
            local prior = queued[tooltip]
            queued[tooltip] = {state = state, changedItem = itemId or prior and prior.state == state and prior.changedItem,
                isCurrent = isCurrent}
        elseif restoreVisible and not state and shouldAnnotateTooltip(tooltip)
            and readable(call(tooltip.IsShown, tooltip)) then
            -- A native item can stay under the pointer while advice is disabled.
            local info = primaryInfo(tooltip)
            local data = info and readable(info.tooltipData)
            local owner = readable(call(tooltip.GetOwner, tooltip))
            local kind = Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item
            if owner and kind and type(data) == "table" and readable(data.type) == kind then
                queued = queued or {}
                queued[tooltip] = {info = info, data = data, owner = owner, isCurrent = isCurrent}
            end
        end
    end
    if not queued or self.queuedItemTooltips then return end
    self.queuedItemTooltips = queued
    local function refresh()
        self.queuedItemTooltips = nil
        local settings = self:GetAccountDB().profile.tooltips
        for tooltip, request in pairs(queued) do
            local state = request.state
            local current = not request.isCurrent or request.isCurrent()
            if current and request.info then
                local info = primaryInfo(tooltip)
                if settings.enabled ~= false and not tooltip.__bigBisListState and info == request.info
                    and readable(info.tooltipData) == request.data
                    and readable(call(tooltip.IsShown, tooltip)) and readable(call(tooltip.GetOwner, tooltip)) == request.owner then
                    addTooltipInfoSafely(tooltip, request.data)
                end
            elseif current and tooltip.__bigBisListState == state then
                local matches, info
                if state.identityPending then matches = pendingIdentityCurrent(tooltip, state)
                else matches, info = tooltipStillMatches(tooltip, state) end
                if matches and settings.enabled ~= false then
                    if not state.identityPending then refreshForeverTooltip(self, tooltip, state, info, nil, settings, request.changedItem) end
                else
                    stopTooltipWork(state, matches and "tooltip advice disabled" or "hover binding changed")
                    self.Widgets:ClearTooltipSection(tooltip)
                    tooltip.__bigBisListState = nil
                end
            end
        end
    end
    if C_Timer and C_Timer.After then C_Timer.After(0, refresh) else refresh() end
end

function BigBiSList:AddTooltipInfo(tooltip, tooltipData)
    if not shouldAnnotateTooltip(tooltip) then return end
    local owner
    if tooltip.GetOwner then
        local ok, value = pcall(tooltip.GetOwner, tooltip)
        if not ok or issecretvalue and issecretvalue(value) then return end
        owner = value
    end
    if not self.isForever and tooltip.__bigBisListState then return end
    local row = owner and (owner.detailData or owner.gearData)
    -- Addon rows use their own exact swap instead of rebuilding a bag-style comparison.
    if self.ForeverGearRating and row and (row.published_pick or row.stat_rank or row.targetVerdict or row.usesGearRating or row.stat_swap
        or row.preparedGearView or row.planner_swap) then return end
    local database = self:EnsureDatabase() or (not self.isForever and BigBiSListDB)
    local settings = database and database.profile and database.profile.tooltips
    if not settings or settings.enabled == false then return end
    local info = primaryInfo(tooltip)
    if info and readable(info.append) then return end
    local bag, bagSlot
    if self.isForever then bag, bagSlot = storagePosition(info) end
    local itemId, itemLink, displayIdentity = tooltipIdentity(tooltip, tooltipData, info, bag, bagSlot)
    local managed = self.isForever and managedBinding(owner)
    displayIdentity = self.isForever and self.AcquisitionHighlights and displayIdentity and itemId and not itemLink
        and self.ForeverGearRating:IsPotentialGear(itemId) or nil
    local identityPending = (bag ~= nil or managed or displayIdentity) and not itemLink
    if not (itemId or identityPending) then return end
    local observer = self.BadgeDiagnostics
    if observer then
        local button = owner
        while button and not observer.rows[button] and button.GetParent do button = button:GetParent() end
        if button then observer:Stage(button, "tooltip") end
    end
    if not self.isForever then
        local prepared = prepareItemTooltip(self, tooltip, itemId, itemLink, owner, info, settings, tooltipData)
        if prepared then
            tooltip.__bigBisListState = {itemId = itemId, link = itemLink, owner = owner, expanded = prepared.expanded}
            local lines = tooltipPresentation(self, prepared, settings)
            for _, line in ipairs(lines) do tooltip[line.method](tooltip, unpack(line.values)) end
        end
        return
    end
    local previous = tooltip.__bigBisPreviousState
    local state = tooltip.__bigBisListState or previous
    local generation = owner and owner.__bigBisTooltipGeneration
    local source = tooltipSource(info)
    local guid = bag and self.UI:GetStorageItemGUID(bag, bagSlot)
    tooltip.__bigBisPreviousState = nil
    local function isSame(bound)
        return bound and bound.itemId == itemId and bound.link == itemLink and bound.source == source
            and bound.owner == owner and bound.generation == generation and bound.managedBinding == managed and bound.nativeGUID == guid
    end
    if isSame(state) then
        tooltip.__bigBisListState = state
        if previous then
            local section, plain = tooltip.__bigBisSection, state.detachedText
            if section and section.identity == state.sectionKey and section.signature then
                self.Widgets:RestoreTooltipSection(tooltip)
            elseif plain and plain.signature and plain.identity == state.sectionKey then
                self.Widgets:SetTooltipSection(tooltip, plain.lines, plain.signature, state.expanded, state.sectionKey, true)
            end
            state.detachedText = nil
        end
        if state.identityPending then
            state.identityInfo = info
            return
        end
        if state.revision ~= self.ForeverScoring.revision or state.player ~= self:GetTooltipPlayerContext()
            or state.ownership ~= (self.UI.domainVersions and self.UI.domainVersions.ownership)
            or state.updating ~= not not self.UI.ownershipUpdating then
            refreshForeverTooltip(self, tooltip, state, info, tooltipData, settings)
        elseif state.expanded ~= tooltipExpanded(self, settings) then
            publishHover(self, tooltip, state, settings, true)
        end
        return
    end
    local cached = tooltip.__bigBisLastReady
    retireHover(tooltip, state, "hover moved")
    if state then self.Widgets:ClearTooltipSection(tooltip) end
    local highlights = self.AcquisitionHighlights
    if managed and info and readable(info.getterName) == "GetHyperlink" and highlights and highlights.WatchCachedTooltipRow then
        highlights:WatchCachedTooltipRow(owner)
    end
    if isSame(cached) and cached.settled then
        -- Reopening can start a deferred Alt job. Its mutable state belongs
        -- to this hover until it settles again, even if the user leaves now.
        if tooltip.__bigBisLastReady == cached then tooltip.__bigBisLastReady = nil end
        tooltip.__bigBisListState = cached
        refreshForeverTooltip(self, tooltip, cached, info, tooltipData, settings, nil, true)
        return
    end
    local bagButton = owner and type(owner.GetBagID) == "function"
    local inventoryArgs = bagButton and info and readable(info.getterName) == "GetInventoryItem" and readable(info.getterArgs)
    local inventoryBagSlot = type(inventoryArgs) == "table" and readable(inventoryArgs[1]) == "player" and readable(inventoryArgs[2])
    inventoryBagSlot = type(inventoryBagSlot) == "number" and inventoryBagSlot or nil
    state = {itemId = itemId, link = itemLink, owner = owner, generation = generation, managedBinding = managed,
        stats = itemLink ~= nil,
        source = source, pending = {}, expanded = tooltipExpanded(self, settings), bag = bag, bagSlot = bagSlot,
        nativeStorageRow = not inventoryBagSlot and owner and (bagButton or type(owner.GetBankTabID) == "function"),
        inventoryBagSlot = inventoryBagSlot,
        nativeGUID = guid, identityPending = identityPending, identityInfo = identityPending and info or nil,
        displayIdentity = displayIdentity}
    state.sectionKey = table.concat({tostring(owner), tostring(itemId), tostring(itemLink), tostring(generation), tostring(source),
        tostring(managed), tostring(guid)}, "/")
    tooltip.__bigBisListState = state
    if identityPending then
        if displayIdentity then
            previewDisplayIdentity(self, tooltip, state, info, settings)
            self.AcquisitionHighlights:RequestOfferIdentity(itemId)
        else
            previewStorageAdvice(self, state, settings)
            publishHover(self, tooltip, state, settings, true)
        end
        local function expire()
            state.identityTimeout = nil
            if not pendingIdentityCurrent(tooltip, state) then return end
            if state.displayIdentity then
                if not state.identityUnavailable then
                    state.identityUnavailable = true
                    local currentSettings = self:GetAccountDB().profile.tooltips
                    if currentSettings.enabled ~= false then previewDisplayIdentity(self, tooltip, state, info, currentSettings) end
                end
            else
                state.normalAdvice, state.expandedAdvice = nil, nil
                state.adviceStage = "item link unavailable"
                self.Widgets:ClearTooltipSection(tooltip)
            end
        end
        if C_Timer and C_Timer.NewTimer then state.identityTimeout = C_Timer.NewTimer(5, expire)
        elseif C_Timer and C_Timer.After then C_Timer.After(5, expire) end
        return
    end
    refreshForeverTooltip(self, tooltip, state, info, tooltipData, settings)
end

function BigBiSList:RefreshDisplayHover(row)
    local tooltip = GameTooltip
    local settings = self:GetAccountDB().profile.tooltips
    if not tooltip or settings.enabled == false then return end
    local entry = self.AcquisitionHighlights:GetDisplayOffer(row)
    if not entry then return end
    local owner = readable(call(tooltip.GetOwner, tooltip))
    local visible = readable(call(tooltip.IsShown, tooltip))
    if visible and owner ~= row then return end
    local state = tooltip.__bigBisListState
    if visible and state and state.owner == row and state.link == entry.link and state.itemId == entry.itemId then return end
    if not visible then
        tooltip:SetOwner(row, "ANCHOR_RIGHT")
        if entry.link then tooltip:SetHyperlink(entry.link)
        else
            local facts = self.ForeverGearRating:GetPublishedFacts(tostring(entry.itemId))
            tooltip:AddLine(facts and facts.name or ("Item " .. entry.itemId))
        end
        tooltip:Show()
        tooltip.__bigBisDisplayOpened = true
    end
    tooltip.__bigBisDisplayOwner = row
    tooltip.__bigBisDisplayInfo = {getterName = "BigBiSListDisplay", getterArgs = {tostring(entry.sourceId)}}
    addTooltipInfoSafely(tooltip)
end

function BigBiSList:ClearDisplayHover(row)
    local tooltip = GameTooltip
    if not tooltip or tooltip.__bigBisDisplayOwner ~= row then return end
    local opened = tooltip.__bigBisDisplayOpened
    tooltip.__bigBisDisplayOwner, tooltip.__bigBisDisplayInfo, tooltip.__bigBisDisplayOpened = nil, nil, nil
    if opened and readable(call(tooltip.GetOwner, tooltip)) == row then tooltip:Hide() end
end

hookTooltip = function(tooltip)
    if not tooltip or tooltip.__bigBisListHooked or not tooltip.HookScript then
        return
    end
    tooltip.__bigBisListHooked = true
    itemTooltips[tooltip] = true
    -- Forever uses TooltipDataProcessor and no longer exposes the legacy item script.
    if not tooltip.HasScript or tooltip:HasScript("OnTooltipSetItem") then
        tooltip:HookScript("OnTooltipSetItem", function(hookedTooltip)
            addTooltipInfoSafely(hookedTooltip)
        end)
    end
    if not tooltip.HasScript or tooltip:HasScript("OnTooltipCleared") then
        tooltip:HookScript("OnTooltipCleared", clearTooltipRenderGuard)
    end
    tooltip:HookScript("OnHide", function()
        retireHover(tooltip, tooltip.__bigBisListState or tooltip.__bigBisPreviousState, "tooltip closed")
        tooltip.__bigBisListState, tooltip.__bigBisPreviousState, tooltip.__bigBisGearAdvice = nil, nil, nil
        tooltip.__bigBisSectionRefresh = nil
        tooltip.__bigBisDisplayOwner, tooltip.__bigBisDisplayInfo, tooltip.__bigBisDisplayOpened = nil, nil, nil
    end)
end

function BigBiSList:InitTooltip()
    if self.tooltipInitialized then
        return
    end

    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, tooltipData)
            addTooltipInfoSafely(tooltip, tooltipData)
        end)
    end

    hookTooltip(GameTooltip)
    hookTooltip(ItemRefTooltip)

    if CreateFrame then
        local modifierFrame = CreateFrame("Frame")
        modifierFrame:RegisterEvent("MODIFIER_STATE_CHANGED")
        if self.isForever then
            modifierFrame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
            modifierFrame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
        end
        local function onModifier(_, event, key, success)
            if event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
                return itemIdentityEvent(key, success)
            end
            if self.ForeverGearRating then self.ForeverGearRating:NotePlayerInput() end
            if key == "LALT" or key == "RALT" or key == "ALT" then
                for tooltip in pairs(itemTooltips) do refreshTooltipForModifier(tooltip) end
            elseif key == "LSHIFT" or key == "RSHIFT" or key == "SHIFT" then
                -- Keep the embedded section aligned after native comparisons
                -- finish fitting the owning tooltip.
                local function position()
                    for tooltip in pairs(itemTooltips) do BigBiSList.Widgets:PositionTooltipSection(tooltip) end
                end
                if C_Timer and C_Timer.After then C_Timer.After(0, position) else position() end
            end
        end
        modifierFrame:SetScript("OnEvent", function(...)
            if self.UI and self.UI.RunTimedEvent then return self.UI:RunTimedEvent("tooltip", onModifier, ...) end
            return onModifier(...)
        end)
        self.tooltipModifierFrame = modifierFrame
    end

    self.tooltipInitialized = true
end
