local addonName = ...

BigBiSList = BigBiSList or {}
BigBiSList.addonName = addonName or BigBiSList.addonName or "BigBiSList"

local LEVELING_PHASE_KEY = BigBiSList.levelingPhaseKey or "LEVELING"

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
    if itemIdFromLink(link) == itemId then return link end
    data = readable(data) or call(tooltip.GetPrimaryTooltipData, tooltip)
    if type(readable(data)) == "table" then
        link = readable(data.hyperlink)
        if itemIdFromLink(link) == itemId then return link end
    end
    link = call(tooltip.GetHyperlink, tooltip)
    if itemIdFromLink(link) == itemId then return link end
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
    elseif getter == "GetTradeTargetItem" then
        link = call(GetTradeTargetItemLink, readable(args[1]))
    elseif getter == "GetInboxItem" then
        link = call(GetInboxItemLink, readable(args[1]), readable(args[2]))
    end
    if itemIdFromLink(link) == itemId then return link end
end

local function primaryInfo(tooltip)
    local info = readable(call(tooltip.GetProcessingTooltipInfo, tooltip)) or readable(call(tooltip.GetPrimaryTooltipInfo, tooltip))
    if type(readable(info)) == "table" then return info end
end

local function clearTooltipRenderGuard(tooltip)
    tooltip.__bigBisPreviousState = tooltip.__bigBisListState
    if tooltip.__bigBisPreviousState then
        tooltip.__bigBisPreviousState.interruptedSection = tooltip.__bigBisSectionRefresh
    end
    tooltip.__bigBisListState = nil
    tooltip.__bigBisGearAdvice = nil
    tooltip.__bigBisSectionRefresh = nil
end

local function shouldAnnotateTooltip(tooltip)
    if not tooltip or not tooltip.AddLine or not tooltip.AddDoubleLine
        or (tooltip.IsForbidden and readable(call(tooltip.IsForbidden, tooltip)) ~= false) then
        return false
    end

    return tooltip == GameTooltip or tooltip == ItemRefTooltip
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
    GetLootItem = true, GetLootRollItem = true, GetMerchantItem = true, GetQuestItem = true, GetQuestLogItem = true,
    GetAuctionItem = true, GetTradeTargetItem = true, GetInboxItem = true, GetRecipeResultItem = true,
}
local OWNED_LABELS = { equipped = "Equipped", bag = "In bags", bank = "In bank (last visit)" }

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

local function tooltipLevelingView(addon, tooltip, tooltipData, context, candidate, assessment, spec, offer)
    local rating = addon.ForeverGearRating
    local result, item = assessment.result, candidate.facts
    local placement = result.placement
    local leveling = (context.leveling and placement.phase ~= "PR") or placement.phase == LEVELING_PHASE_KEY
    local slot = placement.slot or item.slot
    local summary, record
    if slot and item.level <= addon.maxLevelingLevel and rating:GetPublishedFacts(item.key) then
        local guide = rating:GetGuideContext(context.class, context.spec, LEVELING_PHASE_KEY,
            math.min(context.level, addon.maxLevelingLevel), context.race, context.faction)
        summary = rating:GetLevelingSummary(guide)
        record = rating:GetLevelingRecord(summary, slot, item.key)
    end
    local viewed = placement.level or context.level
    local sourceLevel, sourceType
    local first = record and record.ranked[1]
    local routeLevel = first and first.firstLevel or placement.level
    if routeLevel and context.leveling and routeLevel > context.level then
        local access = addon:GetRowAcquisitionDisplay({ item_id = item.id }, { class = context.class, race = context.race,
            faction = context.faction, level = routeLevel, _leveling = true }, LEVELING_PHASE_KEY, false, true)
        sourceLevel, sourceType = addon:GetLevelingSourceGate(access)
    end
    if leveling and not placement.phase then
        placement = rating:LevelingPlacementAt(record, viewed)
            or {phase = LEVELING_PHASE_KEY, level = viewed, status = placement.status}
    end
    local view = rating:LevelingPresentation({ item = item, placement = placement, record = record,
        swap = result, playerLevel = context.level, sourceLevel = sourceLevel, sourceType = sourceType,
        comparisonBasis = "owned", ownership = offer and (offer.owned and result.ownership or "offered"),
        activeSpec = spec.role == "active", spec = spec.name, chooseReward = assessment.bestChoice and spec.role == "active"
            and offer and offer.turnIn, nativeRequirement = addon:TooltipHasLevelRequirement(tooltip, item.level, tooltipData) })
    return view, summary, slot
end

local function tooltipStatBlock(addon, candidate, player, info, offer, tooltip, tooltipData, deadline)
    local rating, ui = addon.ForeverGearRating, addon.UI
    local block = { rows = {}, pending = {} }
    if candidate.status == "loading" then block.pending[candidate.entry.item_id] = true end
    if not candidate.facts or not candidate.facts.level then
        block.rows[1] = { spec = player.spec or "Gear", result = { placement = { status = candidate.status or "unavailable" } } }
        return block
    end
    local getter = info and readable(info.getterName)
    local args = info and readable(info.getterArgs)
    local extraCopy = EXTRA_COPY_GETTERS[getter]
    if offer then extraCopy = not offer.owned end
    local quantity = extraCopy and offerQuantity(tooltip, getter, args, offer, candidate)
    local storageId, equippedKey
    if offer and offer.equippedKey then
        equippedKey = offer.equippedKey
    elseif offer and offer.owned then
        storageId = offer.sourceId
    elseif getter == "GetBagItem" and type(args) == "table" then
        local bag, index = readable(args[1]), readable(args[2])
        if type(bag) == "number" and type(index) == "number" then storageId = bag .. ":" .. index end
    elseif getter == "GetInventoryItem" and type(args) == "table" and readable(args[1]) == "player" then
        local slot = readable(args[2])
        for _, definition in ipairs(addon:GetEquipmentSlotDefinitions()) do
            if definition.inventorySlotId == slot then equippedKey = definition.key; break end
        end
    end
    local snapshot = ui:GetOwnedSnapshot()
    local offerAssessments = offer and offer.assessments or {}
    local state = tooltip.__bigBisListState
    local previous = state and state.revision == addon.ForeverScoring.revision
        and state.ownership == (ui.domainVersions and ui.domainVersions.ownership)
        and state.prepared and state.prepared.statBlock
    local inventoryPending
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
            local held
            if not assessment and (#offerAssessments == 0 or offer.kind ~= "quest") then
                local result
                if storageId and not snapshot.equippedOnly then
                    local revision = addon.ForeverScoring.revision
                    result = rating:GetStorageComparison(context, candidate, storageId, offer and offer.guid)
                    if result then
                        held = context.storageCopies[storageId]
                        local highlights = addon.AcquisitionHighlights
                        if highlights and (getter == "GetBagItem" or offer and offer.row) then
                            highlights:PublishStorageComparison(storageId, context, spec, result, offer, player, revision)
                        end
                    end
                elseif equippedKey then
                    held = context.equipmentFacts[equippedKey]
                    if held and held.facts and rating:SameExactItemLink(candidate.entry.item_id, candidate.item_link, held.item_link) then
                        result = rating:GetHeldComparison(context, held)
                    else held = nil end
                end
                assessment = { result = result or rating:CompareTooltipItem(context, candidate, false, nil, extraCopy,
                    { live = true, lookahead = true, quantity = quantity }) }
            end
            if assessment then
                local view, summary, slot = tooltipLevelingView(addon, tooltip, tooltipData, context, candidate, assessment, spec, offer)
                local row = {spec = spec.name, activeSpec = spec.role == "active", result = assessment.result, assessment = assessment,
                    view = view, summary = summary, summarySlot = slot, item = candidate.facts, context = context, advisory = assessment.advisory}
                if not row.advisory and previous and previous.candidate == candidate and previous.offer == offer then
                    for _, old in ipairs(previous.rows) do
                        if old.context == context and old.result == row.result then row.advisory = old.advisory; break end
                    end
                end
                if not row.advisory and not snapshot.equippedOnly and not (offer and offer.kind == "quest")
                    and rating:CanCompareAdvisory(context) then
                    row.projectionScope = { live = true, ownedCopy = held or offer and offer.owned and context.storageCopies[offer.sourceId],
                        extraCopy = extraCopy, quantity = quantity }
                end
                block.rows[#block.rows + 1] = row
                block.ownership = block.ownership or assessment.result.ownership
            end
        end
    end
    for index, spec in ipairs(player.specs) do
        if snapshot.equippedOnly and #block.rows > 0 then break end
        if block.rows[1] and deadline and debugprofilestop() >= deadline then
            block.finishSpecs = function(checkpoint)
                for remaining = index, #player.specs do
                    checkpoint()
                    addSpec(player.specs[remaining])
                end
                for id in pairs(inventoryPending or {}) do block.pending[id] = true end
            end
            break
        end
        addSpec(spec)
    end
    for id in pairs(inventoryPending or {}) do block.pending[id] = true end
    for id, request in pairs(ui.pendingItemLoads or {}) do
        if request.ownedMetadata then block.pending[id] = true end
    end
    if #block.rows > 0 then block.candidate, block.offer = candidate, offer; return block end
end

local function renderSpecBlocks(tooltip, statBlock, matches, selection, expanded, explanations, prepared)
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
    for _, row in ipairs(blocks) do
        local spec = row.class == selection.class and row.spec or row.class .. " " .. row.spec
        widgets:AddTooltipSpec(tooltip, row.class, row.spec, spec)
        local phase = row.context and row.context.phase or prepared.phase
        local evidence = row.guideEvidence or rating:GetPublishedSituations(row.class, row.spec, phase,
            prepared.itemId, prepared.itemLink, row.result)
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
            widgets:AddPurposeRows(tooltip, row.result, row.view, expanded, advisory)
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
            if row.result.forecast and row.result.forecast.level then
                tooltip:AddLine("At level " .. row.result.forecast.level, 0.76, 0.8, 0.86, false)
            end
            if choice.guaranteed then tooltip:AddLine("Includes guaranteed reward", 0.76, 0.8, 0.86, false) end
            if expanded then
                local placement = row.result.placement
                if not guideRank then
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
                    elseif placement and not placement.score and not (row.view and row.view.compact) then
                        tooltip:AddLine(rating:Label(placement, "compact"), 0.76, 0.8, 0.86, false)
                    end
                    if row.view and row.view.compactRange and row.view.compactRange ~= row.view.compact then
                        tooltip:AddLine(row.view.compactRange:gsub("–", "-"), 0.76, 0.8, 0.86, false)
                    end
                end
                local pending = rating:SwapExplanationPending(row.result)
                for _, projection in ipairs(row.advisory or {}) do
                    pending = pending or rating:SwapExplanationPending(projection.result)
                end
                if pending then explanations[#explanations + 1] = row end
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

local function tooltipStillMatches(tooltip, state)
    if not shouldAnnotateTooltip(tooltip) or not state or tooltip.__bigBisListState ~= state
        or tooltip.__bigBisListRefreshing then return end
    if tooltip.IsShown and not readable(call(tooltip.IsShown, tooltip)) then return end
    local owner = readable(call(tooltip.GetOwner, tooltip))
    local info = primaryInfo(tooltip)
    local itemId = itemIdFromTooltip(tooltip)
    if owner ~= state.owner or itemId ~= state.itemId
        or itemLinkFromTooltip(tooltip, nil, itemId, info) ~= state.link then return end
    if state.bag ~= nil then
        local args = info and readable(info.getterArgs)
        if not args or readable(info.getterName) ~= "GetBagItem" or readable(args[1]) ~= state.bag
            or readable(args[2]) ~= state.bagSlot then return end
    end
    local highlights = BigBiSList.AcquisitionHighlights
    if highlights and state.offerBinding then
        local entry, mark = highlights:GetTooltipOffer(owner, itemId, state.link)
        if entry ~= state.offerBinding or mark ~= state.offerMark then return end
    end
    if highlights and (state.bag ~= nil or state.storageOffer)
        and not highlights:IsStorageTooltipCurrent(owner, itemId, state.link, info and readable(info.getterName),
            info and readable(info.getterArgs)) then return end
    return true, owner, info
end

local prepareItemTooltip, tooltipPresentation, continueItemTooltip

local function needsFirstResult(prepared)
    if prepared.updating then return true end
    local block = prepared.statBlock
    if block then
        if block.finishSpecs or next(block.pending or {}) then return true end
        for _, row in ipairs(block.rows) do
            if row.projectionScope or row.result.status == "loading" then return true end
        end
    end
    return false
end

local function rebuildTooltip(tooltip, state, immediate)
    local matches, owner, info = tooltipStillMatches(tooltip, state)
    if not matches then return end
    local addon = BigBiSList
    local database = addon.isForever and addon:GetAccountDB() or BigBiSListDB
    local settings = database and database.profile and database.profile.tooltips
    if not settings or settings.enabled == false then
        if addon.Widgets then addon.Widgets:ClearTooltipSection(tooltip) end
        return
    end
    local ready = tooltip.__bigBisPrepared
    local prepared = ready and ready.state == state and ready.result
        or prepareItemTooltip(addon, tooltip, state.itemId, state.link, owner, info, settings, nil,
            debugprofilestop and debugprofilestop() + 1)
    if prepared then
        local lines, signature = tooltipPresentation(addon, prepared, settings)
        if tooltip.__bigBisTextSection then state.textLines = lines end
        if state.signature == signature and (not addon.isForever
            or addon.Widgets:IsTooltipSectionCurrent(tooltip, state.sectionKey, signature)) then
            tooltip.__bigBisSectionRefresh = nil
            state.prepared = prepared
            state.pending = prepared.statBlock and prepared.statBlock.pending or {}
            state.revision, state.ownership = addon.ForeverScoring and addon.ForeverScoring.revision,
                addon.UI and addon.UI.domainVersions and addon.UI.domainVersions.ownership
            state.player = addon:GetTooltipPlayerContext()
            continueItemTooltip(addon, tooltip, prepared)
            return
        end
        if addon.isForever then
            state.signature, state.prepared, state.expanded = signature, prepared, not not prepared.expanded
            state.pending = prepared.statBlock and prepared.statBlock.pending or {}
            state.stats = prepared.presentation ~= nil or prepared.statBlock ~= nil or prepared.updating
            local revision, ownership = addon.ForeverScoring.revision, addon.UI.domainVersions and addon.UI.domainVersions.ownership
            state.revision, state.ownership, state.player = revision, ownership, addon:GetTooltipPlayerContext()
            if immediate or state.awaitingFirst and not needsFirstResult(prepared) then
                state.awaitingFirst = nil
                addon.Widgets:SetTooltipSection(tooltip, lines, signature, prepared.expanded, state.sectionKey)
            else
                addon.Widgets:QueueTooltipSection(tooltip, lines, signature, prepared.expanded, state.sectionKey,
                    function() return tooltipStillMatches(tooltip, state) and (prepared.updating or not addon.UI.ownershipUpdating)
                        and revision == addon.ForeverScoring.revision
                        and ownership == (addon.UI.domainVersions and addon.UI.domainVersions.ownership) end)
            end
            continueItemTooltip(addon, tooltip, prepared)
            return
        end
    end
    if addon.isForever then addon.Widgets:ClearTooltipSection(tooltip); return end
    tooltip.__bigBisPrepared = prepared and {state = state, result = prepared}
    -- The native rebuild retains source-specific lines, position and the exact link.
    tooltip.__bigBisListRefreshing = true
    local function attempt(method, ...)
        return type(method) == "function" and pcall(method, ...) and tooltip.__bigBisListState ~= state
    end
    local refreshed = attempt(tooltip.RefreshData, tooltip)
        or (info and attempt(tooltip.RebuildFromTooltipInfo, tooltip))
        or (owner and attempt(owner.UpdateTooltip, owner))
    if not refreshed and state.link and (not BigBiSList.isForever or not info or readable(info.getterName) == "GetHyperlink") then
        refreshed = attempt(tooltip.SetHyperlink, tooltip, state.link)
    end
    if refreshed then
        addTooltipInfoSafely(tooltip)
        if tooltip.Show then tooltip:Show() end
    end
    tooltip.__bigBisListRefreshing, tooltip.__bigBisPrepared = nil, nil
end

local function refreshTooltipForModifier(tooltip)
    if not tooltip then return end
    local database = BigBiSList.isForever and BigBiSList:GetAccountDB() or BigBiSListDB
    local settings = database and database.profile and database.profile.tooltips
    if not settings or settings.enabled == false or not settings.showAllOnAlt then return end
    local expanded = (BigBiSList.isForever and settings.compact == false) or not not (IsAltKeyDown and IsAltKeyDown())
    local state = tooltip.__bigBisListState
    if state and state.expanded ~= expanded then rebuildTooltip(tooltip, state, true) end
    local advice = tooltip.__bigBisGearAdvice
    if advice and advice.expanded ~= expanded and advice.owner and advice.owner == readable(call(tooltip.GetOwner, tooltip))
        and readable(call(tooltip.IsShown, tooltip)) then
        BigBiSList.Widgets:RefreshTooltipSection(tooltip, true)
    end
end

function BigBiSList:ScheduleItemTooltipRefresh(itemId)
    local queued = self.queuedItemTooltips
    for _, tooltip in pairs({ GameTooltip, ItemRefTooltip }) do
        local state = tooltip.__bigBisListState
        if state and (state.stats or state.acquisition) and (not itemId or state.itemId == itemId or state.pending[itemId]) then
            queued = queued or {}
            queued[tooltip] = state
        end
    end
    if not queued or self.queuedItemTooltips then return end
    self.queuedItemTooltips = queued
    local function refresh()
        self.queuedItemTooltips = nil
        local rating = self.isForever and self.ForeverGearRating
        for tooltip, state in pairs(queued) do
            if rating and rating.QueueWork then
                local job = rating:QueueWork(0, function() end, function()
                    return tooltip:IsShown() and tooltip.__bigBisListState == state
                end,
                    function() rebuildTooltip(tooltip, state) end)
                rating:TagWork(job, "item tooltip refresh", "item or comparison data changed", state.itemId)
            elseif self.UI and self.UI.RunTimed then
                self.UI:RunTimed("tooltip refresh", rebuildTooltip, tooltip, state)
            else
                rebuildTooltip(tooltip, state)
            end
        end
    end
    if C_Timer and C_Timer.After then C_Timer.After(0, refresh) else refresh() end
end

prepareItemTooltip = function(self, tooltip, itemId, itemLink, owner, info, settings, tooltipData, deadline, source)
    local showExpanded = self.isForever and settings.compact == false or (settings.showAllOnAlt and IsAltKeyDown and IsAltKeyDown())
    local row = owner and (owner.detailData or owner.gearData)
    if self.UI and self.UI.ownershipUpdating or row and row.item_id == itemId and row.guideFreshness and row.guideFreshness.stale then
        return {updating = true, matches = {}, selection = {}, rawCount = 0, maxRows = 0, expanded = not not showExpanded}
    end
    local offer, mark
    if self.AcquisitionHighlights then offer, mark = self.AcquisitionHighlights:GetTooltipOffer(owner, itemId, itemLink) end
    local live, statBlock
    if source then
        offer, mark, showExpanded = source.offer, source.mark, source.expanded
    elseif self.AcquisitionHighlights and self.AcquisitionHighlights.GetWarmTooltip and not comparisonTooltipContext(tooltip) then
        local model = self.AcquisitionHighlights:GetWarmTooltip(itemId, itemLink, owner, info, offer)
        local presentation = model and (showExpanded and model.expanded or not showExpanded and model.normal)
        if presentation then
            if presentation.native and self:TooltipHasLevelRequirement(tooltip, model.level, tooltipData) then
                presentation = presentation.native
            end
            return {presentation = presentation, expanded = not not showExpanded, offer = offer, mark = mark,
                live = self:GetTooltipPlayerContext(), matches = {}, selection = {}, rawCount = 0, maxRows = 0}
        end
    end
    local comparisonContext = comparisonTooltipContext(tooltip)
    local rowVerdict = row and row.item_id == itemId and (row.targetVerdict or row.stat_swap or row.gearSwap)
    if self.ForeverGearRating and itemLink and self.UI and self.UI.GetOwnedSnapshot and not comparisonContext and not rowVerdict then
        live = self:GetTooltipPlayerContext()
        if live and addonTooltip(tooltip) and self.UI:GetSelection().class ~= live.class then live = nil end
        local exactLink = offer and offer.owned and offer.link or itemLink
        local candidate = live and self.ForeverGearRating:GetTooltipItem(itemId, exactLink)
        if candidate then statBlock = source and source.statBlock or tooltipStatBlock(self, candidate, live, info, offer, tooltip, tooltipData, deadline) else live = nil end
    end
    local selection = comparisonContext or live or self:GetCharacterDB().selection or {}
    local effectivePhaseKey = comparisonContext and comparisonContext.phase
        or (live and live.phase) or (self.GetEffectivePhaseKey and self:GetEffectivePhaseKey(selection) or selection.phase)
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
    local rawMatches
    if levelingMode and first and first.summary and first.summary.packed then
        rawMatches = {}
    else
        rawMatches = levelingMode
            and self:GetLevelingTooltipMatches(itemId, selection.class, selection.spec, selectedLevel, selectedSpecFirst, specFilters, priorityContext, itemLink)
            or self:GetTooltipMatches(itemId, selection.class, selection.spec, selectedSpecFirst, specFilters, priorityContext)
    end
    local guidePreview
    if self.ForeverGearRating and (not statBlock or #statBlock.rows == 0) then
        local context = comparisonContext or live or (not addonTooltip(tooltip) and self:GetTooltipPlayerContext()) or selection
        local class, spec = context.class, context.spec
        local classFilters = type(specFilters) == "table" and specFilters[class]
        local phase = context.phase or effectivePhaseKey
        if phase ~= LEVELING_PHASE_KEY and class and spec
            and (type(specFilters) ~= "table" or type(classFilters) == "table" and classFilters[spec] == true) then
            local evidence = self.ForeverGearRating:GetPublishedSituations(class, spec, phase, itemId, itemLink)
            if evidence and evidence.recommendation then guidePreview = {class = class, spec = spec, evidence = evidence} end
        end
    end
    if #rawMatches == 0 and not statBlock and not guidePreview and not mark then return end
    if #rawMatches > 0 then
        groupedMatches = levelingMode
            and self:GetGroupedLevelingTooltipMatches(itemId, selection.class, selection.spec, selectedLevel, selectedSpecFirst, specFilters, priorityContext, showExpanded, itemLink)
            or self:GetGroupedTooltipMatches(itemId, selection.class, selection.spec, selectedSpecFirst, specFilters, priorityContext, showExpanded)
    end
    local matches = groupedMatches
    local maxRows = showExpanded and #matches or (settings.compact and 4 or 8)
    return {
        offer = offer, statBlock = statBlock, mark = mark, live = live, selection = selection,
        itemId = itemId, itemLink = itemLink, phase = effectivePhaseKey,
        guidePreview = guidePreview,
        matches = matches, rawCount = #rawMatches, maxRows = maxRows, expanded = not not showExpanded,
    }
end

tooltipPresentation = function(self, prepared, settings)
    if prepared.presentation then
        local presentation = prepared.presentation
        if prepared.mark and prepared.mark.sellValue then
            local money = readable(call(GetMoneyString, prepared.mark.sellValue))
            local price = money and ("Highest sell value · " .. money) or "Highest sell value"
            local lines = {presentation.lines[1], {method = "AddLine", values = {price, 0.86, 0.88, 0.91, true}}}
            for index = 2, #presentation.lines do lines[#lines + 1] = presentation.lines[index] end
            return lines, presentation.signature .. "\031" .. price, {}
        end
        return presentation.lines, presentation.signature, {}
    end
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
    if prepared.updating then
        tooltip:AddLine("Updating", 0.83, 0.85, 0.88, false)
        return lines, tooltip:Signature(), {}
    end
    if mark and mark.sellValue then
        local money = readable(call(GetMoneyString, mark.sellValue))
        tooltip:AddLine(money and ("Highest sell value · " .. money) or "Highest sell value", 0.86, 0.88, 0.91, true)
    end
    if statBlock then
        if not live.spec and #statBlock.rows > 1 then tooltip:AddLine("Spec previews", 0.72, 0.77, 0.84) end
    end

    local explanations = {}
    if self.isForever then
        renderSpecBlocks(tooltip, statBlock, matches, selection, showExpanded, explanations, prepared)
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
    return lines, tooltip:Signature(), explanations
end

-- Build frame-independent lines while the exact item and its ownership are known.
function BigBiSList:PrepareAdviceTooltip(entry, mark, info, checkpoint, onNormal)
    local settings = self:GetAccountDB().profile.tooltips
    if settings.enabled == false then return {} end
    local source = {offer = entry, mark = mark, expanded = settings.compact == false}
    local prepared = prepareItemTooltip(self, {}, entry.itemId, entry.link, nil, info, settings, nil, nil, source)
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
        local lines, signature = tooltipPresentation(self, value, settings)
        local result = {lines = lines, signature = signature}
        if next(requirements) then
            for row in pairs(requirements) do row.view.requirement = nil end
            local native, key = tooltipPresentation(self, value, settings)
            for row, text in pairs(requirements) do row.view.requirement = text end
            result.native = {lines = native, signature = key}
        end
        return result
    end
    local model = {normal = capture(prepared), level = level}
    if onNormal and not source.expanded then onNormal(model) end
    if settings.showAllOnAlt or source.expanded then
        for _, row in ipairs(block and block.rows or {}) do
            checkpoint()
            self.ForeverGearRating:GetSwapExplanation(row.result)
            for _, projection in ipairs(row.advisory or {}) do self.ForeverGearRating:GetSwapExplanation(projection.result) end
        end
        source.expanded, source.statBlock = true, block
        local expanded = prepareItemTooltip(self, {}, entry.itemId, entry.link, nil, info, settings, nil, nil, source)
        if not expanded or expanded.updating then return end
        model.expanded = capture(expanded)
        if settings.compact == false then model.normal = model.expanded end
    end
    return model
end

continueItemTooltip = function(self, tooltip, prepared)
    if prepared.presentation then return end
    local offer, statBlock, mark = prepared.offer, prepared.statBlock, prepared.mark
    local live, selection, matches = prepared.live, prepared.selection, prepared.matches
    local showExpanded, maxRows = prepared.expanded, prepared.maxRows
    local database = self.isForever and self:GetAccountDB() or BigBiSListDB
    local _, _, explanations = tooltipPresentation(self, prepared, database.profile.tooltips)
    if statBlock then
        self.UI:QueueStatLoads(statBlock.pending)
        local state = tooltip.__bigBisListState
        local rating = self.ForeverGearRating
        local finish = statBlock.finishSpecs
        local revision = self.ForeverScoring.revision
        local ownership = self.UI.domainVersions and self.UI.domainVersions.ownership
        local binding = state.owner and state.owner.__bigBisTooltipGeneration
        local function current()
            return not self.UI.ownershipUpdating and tooltipStillMatches(tooltip, state) and self:GetTooltipPlayerContext() == live
                and (not state.owner or binding == state.owner.__bigBisTooltipGeneration)
                and revision == self.ForeverScoring.revision
                and ownership == (self.UI.domainVersions and self.UI.domainVersions.ownership)
                and state.prepared == prepared
        end
        local pending = #explanations > 0
        for _, row in ipairs(statBlock.rows) do pending = pending or row.projectionScope ~= nil end
        local function waitingForRanges()
            for _, row in ipairs(statBlock.rows) do
                if row.summary and not row.summary.packed and not row.summary.slots[row.summarySlot] then return true end
            end
            return false
        end
        if finish or pending then
            local job = rating:QueueWork(0, function(checkpoint)
                if finish then
                    finish(checkpoint)
                    statBlock.finishSpecs = nil
                end
                for _, row in ipairs(statBlock.rows) do
                    checkpoint()
                    if row.projectionScope then
                        row.advisory = rating:GetAdvisoryComparisons(row.context, statBlock.candidate, row.projectionScope) or {}
                        row.projectionScope = nil
                    end
                    if showExpanded then
                        rating:GetSwapExplanation(row.result)
                        for _, projection in ipairs(row.advisory or {}) do rating:GetSwapExplanation(projection.result) end
                    end
                end
            end, current, function()
                if current() then
                    -- Ranges and explanations share one presentation. Let the
                    -- range completion publish both instead of adding lines
                    -- and rebuilding the same hover again a moment later.
                    if showExpanded and waitingForRanges() then return end
                    tooltip.__bigBisPrepared = {state = state, result = prepared}
                    rebuildTooltip(tooltip, state)
                    tooltip.__bigBisPrepared = nil
                end
            end)
            rating:TagWork(job, "item tooltip advice", "hover", state.itemId)
        end
        local function rangesReady()
            if not current() or waitingForRanges() then return end
            rebuildTooltip(tooltip, state)
        end
        for _, row in ipairs(statBlock.rows) do
            if showExpanded and row.summary then
                self.ForeverGearRating:RequestLevelingSummary(row.summary, { row.summarySlot }, {
                    owner = tooltip,
                    isCurrent = current,
                    onReady = rangesReady,
                })
            end
        end
    end
end

local function showItemTooltip(self, tooltip, itemId, itemLink, owner, settings, prepared)
    local offer, statBlock, mark = prepared.offer, prepared.statBlock, prepared.mark
    local live, selection, matches = prepared.live, prepared.selection, prepared.matches
    local showExpanded, maxRows = prepared.expanded, prepared.maxRows
    tooltip.__bigBisListState = { itemId = itemId, link = itemLink, owner = owner, acquisition = offer ~= nil,
        expanded = not not showExpanded, stats = prepared.presentation ~= nil or statBlock ~= nil or prepared.updating, storageOffer = offer and offer.owned,
        pending = statBlock and statBlock.pending or {} }
    local state = tooltip.__bigBisListState
    if offer and not offer.owned then state.offerBinding, state.offerMark = offer, mark end
    state.player, state.revision = self:GetTooltipPlayerContext(), self.ForeverScoring and self.ForeverScoring.revision
    state.ownership = self.UI and self.UI.domainVersions and self.UI.domainVersions.ownership
    state.awaitingFirst = needsFirstResult(prepared)
    state.sectionKey = tostring(owner) .. "/" .. tostring(itemLink) .. "/" .. tostring(owner and owner.__bigBisTooltipGeneration)
    local info = primaryInfo(tooltip)
    local args = info and readable(info.getterArgs)
    if info and readable(info.getterName) == "GetBagItem" and type(args) == "table" then
        tooltip.__bigBisListState.bag, tooltip.__bigBisListState.bagSlot = readable(args[1]), readable(args[2])
    end

    local lines, signature = tooltipPresentation(self, prepared, settings)
    tooltip.__bigBisListState.signature, tooltip.__bigBisListState.prepared = signature, prepared
    if self.isForever then
        local section = tooltip.__bigBisSection
        if section and section.signature and section.identity == state.sectionKey and section.expanded == prepared.expanded then
            -- A native periodic refresh must not bypass our quiet period when
            -- character inputs change, or flash a transient inventory check.
            self.Widgets:RestoreTooltipSection(tooltip)
            self.Widgets:QueueTooltipSection(tooltip, lines, signature, prepared.expanded, state.sectionKey,
                function() return tooltipStillMatches(tooltip, state)
                    and (prepared.updating or not self.UI.ownershipUpdating)
                    and state.revision == self.ForeverScoring.revision
                    and state.ownership == (self.UI.domainVersions and self.UI.domainVersions.ownership) end)
        else self.Widgets:SetTooltipSection(tooltip, lines, signature, prepared.expanded, state.sectionKey) end
        if tooltip.__bigBisTextSection then state.textLines = lines end
    else for _, line in ipairs(lines) do tooltip[line.method](tooltip, unpack(line.values)) end end
    continueItemTooltip(self, tooltip, prepared)
end

function BigBiSList:AddTooltipInfo(tooltip, tooltipData)
    if not shouldAnnotateTooltip(tooltip) then return end
    local owner
    if tooltip.GetOwner then
        local ok, value = pcall(tooltip.GetOwner, tooltip)
        if not ok or issecretvalue and issecretvalue(value) then return end
        owner = value
    end
    if tooltip.__bigBisListState then
        if not self.isForever or tooltip.__bigBisListState.owner == owner then return end
        self.Widgets:ClearTooltipSection(tooltip)
        clearTooltipRenderGuard(tooltip)
    end
    local row = owner and (owner.detailData or owner.gearData)
    -- Addon rows use their own exact swap instead of rebuilding a bag-style comparison.
    if self.ForeverGearRating and row and (row.published_pick or row.stat_rank or row.targetVerdict or row.usesGearRating or row.stat_swap
        or row.preparedGearView or row.planner_swap) then return end
    local start = debugprofilestop and debugprofilestop()
    local database = self:EnsureDatabase() or (not self.isForever and BigBiSListDB)
    local settings = database and database.profile and database.profile.tooltips
    if not settings or settings.enabled == false then return end
    local itemId = itemIdFromTooltip(tooltip, tooltipData)
    if not itemId then return end
    local info = primaryInfo(tooltip)
    if info and readable(info.append) then return end
    local itemLink = itemLinkFromTooltip(tooltip, tooltipData, itemId, info)
    local observer = self.BadgeDiagnostics
    if observer then
        local button = owner
        while button and not observer.rows[button] and button.GetParent do button = button:GetParent() end
        if button then observer:Stage(button, "tooltip") end
    end
    -- Some native owners repopulate their tooltip on a timer. Reuse the complete
    -- hover presentation instead of oscillating between a budget-truncated first
    -- spec and a later full result on every native refresh.
    local previous = tooltip.__bigBisPreviousState
    tooltip.__bigBisPreviousState = nil
    local expanded = self.isForever and settings.compact == false or settings.showAllOnAlt and IsAltKeyDown and IsAltKeyDown()
    if self.isForever and previous and previous.prepared and previous.itemId == itemId and previous.link == itemLink
        and previous.owner == owner and previous.expanded == not not expanded
        and previous.player == self:GetTooltipPlayerContext()
        and previous.revision == self.ForeverScoring.revision
        and previous.ownership == (self.UI.domainVersions and self.UI.domainVersions.ownership)
        and previous.sectionKey == tostring(owner) .. "/" .. tostring(itemLink) .. "/" .. tostring(owner and owner.__bigBisTooltipGeneration) then
        tooltip.__bigBisListState = previous
        if tooltipStillMatches(tooltip, previous) then
            if tooltip.__bigBisSection and tooltip.__bigBisSection.signature then
                self.Widgets:RestoreTooltipSection(tooltip)
            else
                local lines = previous.textLines or tooltipPresentation(self, previous.prepared, settings)
                self.Widgets:SetTooltipSection(tooltip, lines, previous.signature, previous.expanded, previous.sectionKey)
            end
            -- A native owner may clear and refill the same item faster than
            -- deferred advice's reading interval. Continue only this hover.
            local pending = previous.interruptedSection
            previous.interruptedSection = nil
            if pending and pending.identity == previous.sectionKey then
                tooltip.__bigBisSectionRefresh = {first = pending.first, identity = pending.identity}
                self.Widgets:QueueTooltipSection(tooltip, pending.lines, pending.signature,
                    pending.expanded, pending.identity, pending.current)
            end
            return
        end
        tooltip.__bigBisListState = nil
    end
    local ready = tooltip.__bigBisPrepared
    if ready and ready.state.itemId == itemId and ready.state.link == itemLink and ready.state.owner == owner then
        showItemTooltip(self, tooltip, itemId, itemLink, owner, settings, ready.result)
        return
    end
    local highlights = self.AcquisitionHighlights
    if highlights and itemLink and highlights:ShouldDeferStorageTooltip(owner, info and readable(info.getterName)) then
        local state = { itemId = itemId, link = itemLink, owner = owner }
        tooltip.__bigBisListState = state
        local function isCurrent()
            local currentInfo = primaryInfo(tooltip)
            return tooltip.__bigBisListState == state and shouldAnnotateTooltip(tooltip)
                and readable(call(tooltip.IsShown, tooltip))
                and readable(call(tooltip.GetOwner, tooltip)) == owner and itemIdFromTooltip(tooltip) == itemId
                and itemLinkFromTooltip(tooltip, nil, itemId, currentInfo) == itemLink
                and highlights:IsStorageTooltipCurrent(owner, itemId, itemLink,
                    currentInfo and readable(currentInfo.getterName), currentInfo and readable(currentInfo.getterArgs))
        end
        highlights:QueueStorageTooltip(tooltip, function()
            if not isCurrent() then
                if tooltip.__bigBisListState == state then tooltip.__bigBisListState = nil end
                return
            end
            local prepared = prepareItemTooltip(self, tooltip, itemId, itemLink, owner, primaryInfo(tooltip), settings)
            local checkpoint = highlights:GetCheckpoint()
            if checkpoint then checkpoint() end
            if isCurrent() then
                tooltip.__bigBisListState = nil
                if prepared and settings.enabled ~= false then
                    showItemTooltip(self, tooltip, itemId, itemLink, owner, settings, prepared)
                    if not self.isForever and tooltip.Show then tooltip:Show() end
                end
            end
        end)
        return
    end
    local deadline = start and C_Timer and C_Timer.After and start + 1
    local prepared = prepareItemTooltip(self, tooltip, itemId, itemLink, owner, info, settings, tooltipData, deadline)
    if prepared then showItemTooltip(self, tooltip, itemId, itemLink, owner, settings, prepared) end
end

local function hookTooltip(tooltip)
    if not tooltip or tooltip.__bigBisListHooked then
        return
    end
    tooltip.__bigBisListHooked = true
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
        tooltip.__bigBisListState, tooltip.__bigBisPreviousState, tooltip.__bigBisGearAdvice = nil, nil, nil
        tooltip.__bigBisSectionRefresh = nil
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
        local function onModifier(_, _, key)
            if key == "LALT" or key == "RALT" or key == "ALT" then
                refreshTooltipForModifier(GameTooltip)
                refreshTooltipForModifier(ItemRefTooltip)
            elseif key == "LSHIFT" or key == "RSHIFT" or key == "SHIFT" then
                -- Keep the embedded section aligned after native comparisons
                -- finish fitting the owning tooltip.
                local function position()
                    BigBiSList.Widgets:PositionTooltipSection(GameTooltip)
                    BigBiSList.Widgets:PositionTooltipSection(ItemRefTooltip)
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
