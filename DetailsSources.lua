local addon = BigBiSList
local UI = addon.UI
local widgets = addon.Widgets

local PAGE_SIZE = 5
local IDENTITY_HEIGHT = 44
local ORIGIN_HEIGHT = 36
local ORIGIN_HEADER_HEIGHT = 22
local RATE_WIDTH = 64
local GAP = 8

local function text(value)
    return value == nil and "" or tostring(value)
end

local function append(lines, value)
    if value ~= nil and text(value) ~= "" then lines[#lines + 1] = text(value) end
end

local function label(parent)
    local result = widgets:CreateLabel(parent, "", "GameFontNormalSmall")
    result:SetJustifyH("LEFT")
    result:SetJustifyV("MIDDLE")
    return result
end

local function setLabel(target, value, width, lines, lineHeight)
    widgets:SetCellText(target, value or "", lines or 1, lineHeight or 12, math.max(1, width))
    target:SetJustifyH("LEFT")
    target:SetJustifyV("MIDDLE")
    target:Show()
end

local function sourceRole(item)
    if item.kind == "quest_starter" then
        return item.relationship == "quest_chain_gate" and "Starts a required quest" or "Quest starter"
    elseif item.kind == "recipe" then
        return "Recipe"
    end
    return "Token"
end

local function refreshDetails()
    UI.detailsRenderSignature = nil
    UI:RefreshDetails(UI.selectedItemId, UI.selectedItemData, UI.selectedItemMode)
end

local function prerequisiteGesture(button, buttonName)
    if not button.itemId or not button:IsVisible() then return end
    local link = button.itemLink or ("item:" .. tostring(button.itemId))
    if buttonName == "LeftButton" then
        if IsShiftKeyDown and IsShiftKeyDown() then
            if ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
        elseif IsControlKeyDown and IsControlKeyDown() then
            if DressUpItemLink then DressUpItemLink(link) end
        elseif SetItemRef then
            SetItemRef(link, link, "LeftButton")
        end
    elseif buttonName == "RightButton" and SetItemRef then
        SetItemRef(link, link, "LeftButton")
    end
end

local function sourceTooltip(button)
    if not button.itemId or not button:IsVisible() then return end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT", 4, 0)
    GameTooltip:SetHyperlink(button.itemLink or ("item:" .. tostring(button.itemId)))
    GameTooltip:Show()
end

local function originDescription(origin)
    local source = origin.source or {}
    local details = {}
    if origin.available == false then
        append(details, origin.availability_label or "Unavailable in selected tier")
    elseif origin.availability_label then
        append(details, origin.availability_label)
    end
    if origin.matched == false then append(details, "Outside current filters") end
    append(details, origin.zone or source.zone or source.location_area)
    append(details, origin.difficulty or source.difficulty)
    return table.concat(details, " - ")
end

local function originRateText(origin)
    if origin.rate_text and origin.rate_text ~= "" then return origin.rate_text end
    local kind = origin.source_type or (origin.source and origin.source.type)
    return (kind == "drop" or kind == "world_drop") and "Unknown" or ""
end

local function originTooltip(origin)
    local source = origin.source or {}
    local lines = {}
    append(lines, origin.entity_name or source.entity_name or source.boss or source.name or "Source")
    append(lines, originDescription(origin))
    local rate = originRateText(origin)
    if rate ~= "" then append(lines, "Recorded drop rate: " .. rate) end
    for _, requirement in ipairs(origin.requirements or {}) do
        if type(requirement) == "string" then append(lines, requirement)
        elseif type(requirement) == "table" then append(lines, requirement.text or requirement.label or requirement.name) end
    end
    append(lines, origin.note or source.note or source.notes)
    append(lines, origin.source_url or source.source_url)
    if BigBiSList.GetSourceAttributionLines then
        for _, credit in ipairs(BigBiSList:GetSourceAttributionLines(source)) do append(lines, credit) end
    end
    return table.concat(lines, "\n")
end

local function resetCard(card)
    UI:ResetEntityButton(card.identity, card.name, "")
    card.identity:SetHovered(false)
    card.identity.__bigBisTooltip = nil
    card.sourceItem = nil
    card.pageKey = nil
    card.pageCount = nil
    for _, row in ipairs(card.originRows) do
        row.origin = nil
        row.__bigBisTooltip = nil
        row:Hide()
    end
    card.previous:Hide()
    card.next:Hide()
    card.pageLabel:Hide()
    card:Hide()
end

local function createOriginRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(ORIGIN_HEIGHT)
    row:EnableMouse(true)
    row.name = label(row)
    row.detail = label(row)
    row.rate = label(row)
    row.separator = row:CreateTexture(nil, "BACKGROUND")
    row.separator:SetColorTexture(1, 1, 1, 0.06)
    row.separator:SetHeight(1)
    row.separator:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.separator:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    widgets:BindTooltip(row, function(selfRow)
        return selfRow.origin and originTooltip(selfRow.origin) or nil
    end)
    return row
end

local function createCard(parent)
    local card = CreateFrame("Frame", nil, parent)
    card.role = label(card)
    card.role:SetTextColor(0.62, 0.66, 0.72, 1)
    card.identity = CreateFrame("Button", nil, card)
    card.identity:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    card.identity:SetHeight(IDENTITY_HEIGHT)
    card.identity.icon = card.identity:CreateTexture(nil, "ARTWORK")
    card.identity.icon:SetSize(28, 28)
    card.identity.icon:SetPoint("LEFT", card.identity, "LEFT", 0, 0)
    card.identity.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    card.identity.hover = card.identity:CreateTexture(nil, "BACKGROUND")
    card.identity.hover:SetAllPoints(card.identity)
    card.identity.hover:SetColorTexture(1, 0.82, 0.28, 0.06)
    card.identity.hover:Hide()
    function card.identity:SetHovered(hovered) self.hover:SetShown(hovered == true) end
    card.name = label(card.identity)
    card.name:SetPoint("LEFT", card.identity, "LEFT", 36, 0)
    card.quantity = label(card.identity)
    card.quantity:SetPoint("RIGHT", card.identity, "RIGHT", 0, 0)
    card.sourceHeading = label(card)
    card.rateHeading = label(card)
    local font, _, flags = card.rateHeading:GetFont()
    if font then card.rateHeading:SetFont(font, 11, flags) end
    card.sourceHeading:SetTextColor(0.62, 0.66, 0.72, 1)
    card.rateHeading:SetTextColor(0.62, 0.66, 0.72, 1)
    card.originRows = {}
    card.previous = widgets:CreateUtilityButton(card, "chevronLeft", 28, function()
        UI:ChangeDetailsSourcePage(card, -1)
    end, "Previous sources")
    card.next = widgets:CreateUtilityButton(card, "chevronRight", 28, function()
        UI:ChangeDetailsSourcePage(card, 1)
    end, "Next sources")
    card.pageLabel = label(card)
    card.pageLabel:SetJustifyH("CENTER")
    return card
end

function UI:GetDetailsSourceItems(option, context)
    if not option or not addon.GetAccessOptionSourceItems then return {} end
    return addon:GetAccessOptionSourceItems(option, context) or {}
end

function UI:ChangeDetailsSourcePage(card, delta)
    if not card or not card:IsVisible() or not card.pageKey or not card.sourceItem then return end
    self.detailsSourcePages = self.detailsSourcePages or {}
    local page = self.detailsSourcePages[card.pageKey] or 1
    local nextPage = math.max(1, math.min(card.pageCount or 1, page + delta))
    if nextPage == page then return end
    self.detailsSourcePages[card.pageKey] = nextPage
    refreshDetails()
end

function UI:BindDetailsSourceCard(card, sourceItem, stateKey, width)
    card:Show()
    card.sourceItem = sourceItem
    card.pageKey = text(stateKey) .. ":" .. text(sourceItem.key or sourceItem.item_id)
    self.detailsSourcePages = self.detailsSourcePages or {}
    local origins = sourceItem.routes or {}
    card.pageCount = math.max(1, math.ceil(#origins / PAGE_SIZE))
    local page = math.max(1, math.min(card.pageCount, self.detailsSourcePages[card.pageKey] or 1))
    self.detailsSourcePages[card.pageKey] = page
    card:SetWidth(width)
    card.role:ClearAllPoints()
    card.role:SetPoint("TOPLEFT", card, "TOPLEFT", 0, 0)
    setLabel(card.role, sourceRole(sourceItem), width, 1, 12)
    card.identity:ClearAllPoints()
    card.identity:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -14)
    card.identity:SetWidth(width)
    local quantity = tonumber(sourceItem.count)
    local quantityText = quantity and quantity > 1 and ("x" .. tostring(quantity)) or ""
    local quantityWidth = quantityText ~= "" and math.max(28, #quantityText * 7) or 0
    setLabel(card.quantity, quantityText, math.max(1, quantityWidth), 1, 12)
    card.quantity:SetShown(quantityWidth > 0)
    setLabel(card.name, sourceItem.name, width - 36 - (quantityWidth > 0 and quantityWidth + 4 or 0), 2, 13)
    self:SetItemButton(card.identity, sourceItem.item_id, card.name, sourceItem.name, nil, nil, nil)
    setLabel(card.name, card.name.fullText or sourceItem.name, width - 36 - (quantityWidth > 0 and quantityWidth + 4 or 0), 2, 13)
    card.identity:SetScript("OnClick", prerequisiteGesture)
    widgets:BindTooltip(card.identity, sourceTooltip)

    local y = 14 + IDENTITY_HEIGHT
    for _, row in ipairs(card.originRows) do row:Hide(); row.origin = nil; row.__bigBisTooltip = nil end
    card.sourceHeading:Hide()
    card.rateHeading:Hide()
    if #origins > 0 then
        card.sourceHeading:ClearAllPoints()
        card.sourceHeading:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -y - (ORIGIN_HEADER_HEIGHT - 12) / 2)
        setLabel(card.sourceHeading, "Source", width - RATE_WIDTH - GAP, 1, 12)
        card.rateHeading:ClearAllPoints()
        card.rateHeading:SetPoint("TOPLEFT", card, "TOPLEFT", width - RATE_WIDTH, -y)
        setLabel(card.rateHeading, "Recorded rate", RATE_WIDTH, 2, 11)
        y = y + ORIGIN_HEADER_HEIGHT + 4
    end
    local startIndex = (page - 1) * PAGE_SIZE + 1
    for index = startIndex, math.min(#origins, startIndex + PAGE_SIZE - 1) do
        local realizedIndex = index - startIndex + 1
        local row = card.originRows[realizedIndex]
        if not row then row = createOriginRow(card); card.originRows[realizedIndex] = row end
        local origin = origins[index]
        local source = origin.source or {}
        row.origin = origin
        widgets:BindTooltip(row, function(selfRow) return selfRow.origin and originTooltip(selfRow.origin) or nil end)
        row:Show()
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -y)
        row:SetWidth(width)
        local description = originDescription(origin)
        row.name:ClearAllPoints()
        row.name:SetPoint("LEFT", row, "LEFT", 0, description ~= "" and 7 or 0)
        setLabel(row.name, origin.entity_name or source.entity_name or source.boss or source.name or "Source", width - RATE_WIDTH - GAP, 1, 13)
        row.detail:ClearAllPoints()
        row.detail:SetPoint("LEFT", row, "LEFT", 0, -7)
        setLabel(row.detail, description, width - RATE_WIDTH - GAP, 1, 12)
        row.detail:SetShown(description ~= "")
        row.detail:SetTextColor(0.62, 0.66, 0.72, 1)
        row.name:SetTextColor(0.82, 0.85, 0.90, 1)
        row.rate:ClearAllPoints()
        row.rate:SetPoint("LEFT", row, "LEFT", width - RATE_WIDTH, 0)
        setLabel(row.rate, originRateText(origin), RATE_WIDTH, 1, 12)
        row.rate:SetTextColor(0.82, 0.85, 0.90, 1)
        y = y + ORIGIN_HEIGHT
    end
    local paged = card.pageCount > 1
    card.previous:SetShown(paged)
    card.next:SetShown(paged)
    card.pageLabel:SetShown(paged)
    if paged then
        y = y + 4
        card.previous:ClearAllPoints()
        card.previous:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -y)
        card.next:ClearAllPoints()
        card.next:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, -y)
        card.previous:SetEnabled(page > 1)
        card.next:SetEnabled(page < card.pageCount)
        card.pageLabel:ClearAllPoints()
        card.pageLabel:SetPoint("TOPLEFT", card, "TOPLEFT", 36, -y)
        setLabel(card.pageLabel, tostring(page) .. " / " .. tostring(card.pageCount) .. " pages", width - 72, 2, 12)
        card.pageLabel:SetJustifyH("CENTER")
        card.pageLabel:SetHeight(28)
        y = y + 28
    end
    card:SetHeight(y)
    return y
end

function UI:CreateDetailsSourceItems(parent, anchor, option, stateKey, context, paneWidth)
    local items = self:GetDetailsSourceItems(option, context)
    if #items == 0 then return nil end
    local block = self:AcquireDetailsWidget("source-items", parent, function(widgetParent)
        local created = CreateFrame("Frame", nil, widgetParent)
        created.cards = {}
        created:SetScript("OnHide", function(selfBlock)
            -- Native OnHide also fires when an ancestor hides. Keep those
            -- cached cards ready for reopening; only explicit pool release
            -- invalidates their entity bindings.
            if selfBlock:IsShown() then return end
            for _, card in ipairs(selfBlock.cards) do resetCard(card) end
        end)
        return created
    end)
    block:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -GAP)
    local width = math.max(120, paneWidth or (parent:GetWidth() or 284) - 16)
    block:SetWidth(width)
    for _, card in ipairs(block.cards) do resetCard(card) end
    local y = 0
    local routeStateKey = text(stateKey) .. ":" .. text(option.source_identity or option.key or option.source or option)
    for index, sourceItem in ipairs(items) do
        local card = block.cards[index]
        if not card then card = createCard(block); block.cards[index] = card end
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", block, "TOPLEFT", 0, -y)
        y = y + self:BindDetailsSourceCard(card, sourceItem, routeStateKey, width) + GAP
    end
    block:SetHeight(math.max(1, y - GAP))
    block.contentHeight = block:GetHeight() + GAP
    return block
end

local function questFlag(method, questId)
    if type(method) ~= "function" then return nil end
    local ok, value = pcall(method, questId)
    if ok and BigBiSList.IsReadableValue(value) and type(value) == "boolean" then return value end
end

local function readQuestState(questId)
    local log = C_QuestLog or {}
    local completed = questFlag(log.IsQuestFlaggedCompleted, questId)
    if completed then return "Completed", nil end
    local active = questFlag(log.IsOnQuest, questId)
    if active then return "In progress", questFlag(log.IsComplete, questId) end
    if completed == false and active == false then return "Not started", nil end
    return "Unknown", nil
end

function UI:GetAcquisitionQuestState(questId)
    local state, turnIn = readQuestState(questId)
    self.watchedQuests = self.watchedQuests or {}
    if questId then
        local value = state .. "/" .. tostring(turnIn)
        self.watchedQuests[questId] = value
        local rating = BigBiSList.ForeverGearRating
        if rating and rating.RecordSavedInput then rating:RecordSavedInput("quests", questId, value) end
    end
    return state, turnIn
end

function UI:QuestStateChanged()
    local log = C_QuestLog or {}
    local before = self.questLogSignature
    local entries = {}
    if log.GetInfo and log.GetNumQuestLogEntries then
        local ok, count = pcall(log.GetNumQuestLogEntries)
        if ok and BigBiSList.IsReadableValue(count) and type(count) == "number" then
            for index = 1, count do
                local readable, entry = pcall(log.GetInfo, index)
                if readable and BigBiSList.IsReadableValue(entry) and type(entry) == "table"
                    and BigBiSList.IsReadableValue(entry.questID) and entry.questID and entry.questID > 0 then
                    entries[#entries + 1] = entry.questID
                end
            end
            self.activeQuestIds = entries
        end
    end
    table.sort(entries)
    self.questLogSignature = table.concat(entries, "/")
    local changed = before ~= nil and before ~= self.questLogSignature
    self.changedGuideQuests = {}
    if changed then
        local prior = {}
        for id in before:gmatch("%d+") do prior[tonumber(id)] = true end
        for _, id in ipairs(entries) do
            if not prior[id] then self.changedGuideQuests[id] = true end
            prior[id] = nil
        end
        for id in pairs(prior) do self.changedGuideQuests[id] = true end
    end
    for questId, previous in pairs(self.watchedQuests or {}) do
        local state, turnIn = readQuestState(questId)
        local current = state .. "/" .. tostring(turnIn)
        if current ~= previous then
            self.watchedQuests[questId] = current
            self.changedGuideQuests[questId] = true
            changed = true
        end
    end
    return changed
end

function UI:GetAcquisitionQuestProgress(source)
    local progress, nextQuest = {}, nil
    local rewardId = source.type == "quest" and (source.quest_id or source.entity_id)
    local hasRewardStep = false
    local function addStep(step)
        if step.quest_id == rewardId and step.kind ~= "alternative" then hasRewardStep = true end
        local state, turnIn = self:GetAcquisitionQuestState(step.quest_id)
        local quest = {step = step, state = state, turnIn = turnIn}
        progress[#progress + 1] = quest
        if not nextQuest and step.kind ~= "alternative" and state ~= "Completed" then
            if state == "Not started" then quest.destination = step.start
            elseif turnIn then quest.destination = step.finish end
            nextQuest = quest
        end
    end
    for _, step in ipairs(source.quest_steps or {}) do addStep(step) end
    if BigBiSList.isForever and rewardId and not hasRewardStep then
        addStep({ quest_id = rewardId, name = source.entity_name or source.name or ("Quest " .. rewardId), kind = "reward" })
    end
    local required = source.eligibility and source.eligibility.prerequisite_quest
    if required and nextQuest and nextQuest.step.quest_id == rewardId and nextQuest.state == "Not started" then
        local state, turnIn = self:GetAcquisitionQuestState(required.quest_id)
        if state ~= "Completed" then
            nextQuest = {step = required, state = state == "In progress" and state or "Prerequisite", turnIn = turnIn}
        end
    end
    return nextQuest, progress
end

-- This is display evidence only. Never infer completion from ownership, an
-- identically named item, a publisher grade or a missing quest-log result.
function UI:AcquisitionBrief(itemId, link, compact)
    local indexes = BigBiSListData.runtime_indexes
    local tier = indexes and indexes.raid
    if not tier or not addon.ForeverGearRating then return end
    local items = tier.acquisitions
    local key = tostring(itemId)
    if link then key = addon.ForeverGearRating:NormalizeLink(itemId, link) end
    if not key or tier.quarantine[tostring(itemId)] then return end
    local item = items and items[key]
    local lines = tier.sourceFacts and tier.sourceFacts[key]
    if not item or not item.turn_in and not item.held then
        if not lines or not lines[1] then return end
        local first, warning = 1, nil
        if #lines > 1 then
            -- The emitted side is a separate field. It can choose the
            -- display order, never eligibility or the route used to score.
            local side = addon:GetPlayerFactionName()
            local other = side == "Horde" and "Alliance" or side == "Alliance" and "Horde"
            local function hasSide(line, value)
                return (line .. " · "):find(" · " .. value .. " · ",1,true)
            end
            local prefer = other and hasSide(lines[1],other)
            for i,line in ipairs(lines) do
                if prefer and hasSide(line,side) then first,prefer = i,false end
                if not warning and line:find("^Conflicting ") then warning = line end
            end
        end
        local result = "Wowhead · " .. lines[first]
        if compact then
            if warning and warning ~= lines[first] then result = result .. "\n" .. warning end
            return result
        end
        for i,line in ipairs(lines) do
            if i ~= first then result = result .. "\n" .. line end
        end
        return result, true
    end
    if item.held then return item.held .. " · Item " .. key .. " · Set " .. item.set_id end
    local turn = item.turn_in
    if not turn then return end
    local source
    for _, path in ipairs(tier.guides.routes[key] or {}) do
        local grant = path.source and path.source.primary_source
        if path.verified and grant and grant.quest_id == turn.quest then source = grant; break end
    end
    if not source then return end
    local rules = source.eligibility
    local requirement = rules.side .. " · " .. table.concat(rules.classes, ", ") .. " · Level " .. rules.min_level
        .. "+ · After " .. rules.prerequisite_quest.name
    local place = turn.npc .. " in " .. turn.zone .. " (" .. turn.x .. ", " .. turn.y .. ")"
    local cost = table.concat(turn.consumes, " and ")
    -- Portable tooltip presentations can outlive a quest state. Only put
    -- unconditional requirements in them. Details observes the live step.
    if compact then return source.entity_name .. " · " .. requirement .. "\n" .. place .. " · Consumes " .. cost end
    local player = addon:GetTooltipPlayerContext()
    local eligible = player and type(player.level) == "number" and player.level >= rules.min_level and addon:GetPlayerFactionName() == rules.side
    local classMatch = false
    for _, name in ipairs(rules.classes) do if player and player.class == name then classMatch = true end end
    local lead = requirement
    if eligible and classMatch then
        local nextQuest = self:GetAcquisitionQuestProgress(source)
        if not nextQuest then
            lead = source.entity_name .. " · Completed"
        elseif nextQuest.step.quest_id == turn.quest and nextQuest.turnIn then
            lead = "Take " .. cost .. " to " .. place .. ". Both pieces will be consumed."
        elseif nextQuest.state ~= "Unknown" then
            lead = self:GetQuestStepText(nextQuest)
        end
    end
    local lines = {lead}
    if not lead:find(place, 1, true) then lines[#lines+1] = place .. " · Consumes " .. cost end
    lines[#lines+1] = source.entity_name .. " · Rewards " .. table.concat(turn.rewards, " and ")
    return table.concat(lines, "\n")
end

function UI:GetQuestStepText(quest)
    if not quest then return nil end
    if quest.turnIn then return "Turn in " .. quest.step.name end
    if quest.state == "Prerequisite" then return "Requires " .. quest.step.name end
    if quest.state == "Not started" then return "Pick up " .. quest.step.name end
    return quest.step.name .. " · " .. quest.state
end

function UI:DescribeAcquisitionRoute(data, option, access)
    if not option then return end
    local source, where = option.source or {}, option.zone
    if where and source.guide_wing then where = where .. " (" .. source.guide_wing .. ")" end
    if not data.published_pick and access and access.blockingRequirement and access.blockingRequirement.type == "reputation" then
        return self:GetAccessBlockingReason(access), where
    end
    local kind, who = source.type, source.entity_name
    if BigBiSList:IsGuideMarketRoute(option, BigBiSList:GetGuideMarket(BigBiSList:GetPlayerFactionName())) then
        return "Check AH" .. (data.targetRoll and (" · " .. data.targetRoll) or "")
    elseif kind == "crafted" then
        local profession = source.profession or "the required profession"
        local selfCraft = (data.binding or (data.item and data.item.binding)) == "bind_on_pickup" or source.guide_self_craft
        local recipe = source.recipe_name or who
        local action = (selfCraft and "Craft it yourself · " or "Have it crafted · ") .. profession
        if source.recipe_skill then action = action .. " " .. source.recipe_skill end
        for _, requirement in ipairs(option.requirements or {}) do
            if requirement.type == "profession" and requirement.scope == "equip_or_use" then
                action = action .. " · Requires " .. (requirement.profession or profession)
                    .. (requirement.skill and (" (" .. requirement.skill .. ")") or "")
                break
            end
        end
        return action, recipe
    elseif kind == "drop" or kind == "world_drop" then
        if source.world_drop or kind == "world_drop" then return "World drop", where end
        if not who then return where and "Zone drop" or "Drop source unlisted", where end
        if source.entity_type == "gameobject" or source.entity_type == "object"
            or source.source_url and source.source_url:find("/object=", 1, true) then return "Loot " .. who, where end
        return "Drops from " .. who, where
    elseif kind == "container" and who then
        return "Open " .. who, where
    elseif kind == "quest" and who then
        if source.guide_quest_reference then return "Guide quest · " .. who, where end
        local quest = self:GetAcquisitionQuestProgress(source)
        if quest and quest.state ~= "Unknown" then
            local destination = quest.destination
            local step = self:GetQuestStepText(quest)
            if destination and destination.name then step = step .. " · " .. destination.name end
            return step, destination and destination.zone or where
        end
        return "Quest reward · " .. who, where
    elseif kind == "vendor" or kind == "pvp" or kind == "token_turnin" then
        local action = who and ((kind == "token_turnin" and "Turn in to " or "Buy from ") .. who)
            or (kind == "token_turnin" and "Token exchange" or "Vendor purchase")
        return action .. (option.cost_summary and option.cost_summary ~= "" and (" · " .. option.cost_summary) or ""), where
    elseif kind == "trade" or option.is_trade_option then
        return who == "Auction House" and "Check Auction House" or "Trade or Auction House", where
    elseif source.guide_text then
        if who and who ~= "" then
            local cost = option.cost_summary
            return "Guide lists " .. who .. (cost and cost ~= "" and (" · " .. cost) or ""), where
        end
        if where and source.guide_text == where then return "Guide lists this location", where end
        return "Guide lists " .. source.guide_text, where
    end
end

function UI:GetSourceNextStep(data)
    if not data then return end
    if data.previewNext then return data.previewNext, data.previewWhere end
    if not data.acquisition_display then return end
    local option, access = self:GetSelectedAcquisitionRoute(data)
    return self:DescribeAcquisitionRoute(data, option, access)
end

function UI:GetAcquisitionRouteFields(data, option, access)
    if not option then return {} end
    local action, where = self:DescribeAcquisitionRoute(data, option, access)
    if not action then return BigBiSList:GetAccessOptionDetailFields(option) end
    local source = option.source or {}
    local fields = {{key = "route", label = "Source", value = action}}
    if where and where ~= "" and not action:lower():find(where:lower(), 1, true) then
        fields[#fields + 1] = {key = "location", label = source.type == "crafted" and "Recipe" or "Where to go", value = where}
    end
    if source.guide_reported then
        local evidence = "Current availability unverified."
        if source.type == "unknown" then
            evidence = "Reported source. Acquisition method unconfirmed."
        elseif source.guide_confirmed_drop then
            evidence = source.drop_percent and ("Archived drop rate · " .. tostring(source.drop_percent) .. "%")
                or "Drop rate unverified."
        elseif source.type == "drop" and not source.entity_name then
            evidence = "Exact drop source unverified."
        elseif source.type == "drop" and not where then
            evidence = "Drop location unverified."
        elseif source.guide_quest_reference then
            evidence = "Guide-linked quest. Exact reward and eligibility unverified."
        elseif source.type == "quest" and not source.quest_steps then
            evidence = source.guide_note or "Quest prerequisites unverified."
        elseif option.vendor_details_missing and #option.vendor_details_missing > 0 then
            local labels = {vendor = "seller", cost = "cost", area = "location"}
            local missing = {}
            for _, key in ipairs(option.vendor_details_missing) do missing[#missing + 1] = labels[key] or key end
            evidence = "Unverified " .. table.concat(missing, ", ") .. "."
        elseif source.type == "crafted" and not source.recipe_sources then
            evidence = "Recipe acquisition unverified."
        end
        fields[#fields + 1] = {key = "evidence", label = "Source evidence", value = evidence}
    end
    local publishedVariant = data.published_pick and data.stat_identity and data.stat_identity ~= tostring(data.item_id)
    if source.guide_base_item or publishedVariant and source.guide_variant ~= data.stat_identity then
        fields[#fields + 1] = {key = "roll", label = "Item variant", value = "The source is for the base item. Exact roll availability is unverified."}
    end
    if source.guide_note and source.type ~= "crafted" and (source.type ~= "quest" or source.quest_steps) then
        fields[#fields + 1] = {key = "guide_note", label = "Route note", value = source.guide_note}
    end
    if source.type == "crafted" then
        local recipeSource
        for _, field in ipairs(BigBiSList:GetAccessOptionDetailFields(option)) do
            if field.key == "recipe_source" or field.key == "recipe_cost" or field.key == "recipe_reputation" then
                if field.key == "recipe_source" then recipeSource = true end
                fields[#fields + 1] = {key = field.key, label = field.key == "recipe_source" and "How to get the recipe" or field.label,
                    value = field.value, note = field.note}
            end
        end
        if not recipeSource and (source.recipe_item_id or source.guide_note) then
            fields[#fields + 1] = {key = "recipe_item", label = "How to get the recipe",
                value = source.guide_note or "Recipe source unverified."}
        end
    end
    if source.reward_container then
        fields[#fields + 1] = {key = "container", label = "Reward container", value = source.reward_container}
    end
    local directions = {}
    for sentence in (option.location_note or ""):gmatch("[^.!?]+[.!?]*") do
        local name = source.entity_name
        local line = sentence:lower()
        local repeatsPlace = option.zone and line:find(option.zone:lower(), 1, true)
        local repeatsWing = source.guide_wing and line:find(source.guide_wing:lower(), 1, true)
        if (not name or not line:find(name:lower(), 1, true)) and not repeatsPlace and not repeatsWing then
            directions[#directions + 1] = sentence:match("^%s*(.-)%s*$")
        end
    end
    if #directions > 0 then
        fields[#fields + 1] = {key = "directions", label = "Directions", value = table.concat(directions, " ")}
    end
    return fields
end

local function canSetWaypoint(destination)
    if not destination or not C_Map or not C_Map.CanSetUserWaypointOnMap or not C_Map.SetUserWaypoint
        or not UiMapPoint or not UiMapPoint.CreateFromCoordinates then return false end
    if type(destination.map_id) ~= "number" or destination.map_id <= 0
        or type(destination.x) ~= "number" or destination.x < 0 or destination.x > 1
        or type(destination.y) ~= "number" or destination.y < 0 or destination.y > 1 then return false end
    local ok, canSet = pcall(C_Map.CanSetUserWaypointOnMap, destination.map_id)
    return ok and BigBiSList.IsReadableValue(canSet) and canSet == true
end

function UI:SetAcquisitionWaypoint(destination)
    if (InCombatLockdown and InCombatLockdown()) or not canSetWaypoint(destination) then return false end
    local ok, point = pcall(UiMapPoint.CreateFromCoordinates, destination.map_id, destination.x, destination.y)
    if not ok or not point then return false end
    local set, result = pcall(C_Map.SetUserWaypoint, point)
    return set and BigBiSList.IsReadableValue(result) and result ~= false
end

function UI:CreateAcquisitionSteps(parent, anchor, option, accessStatus)
    local source = option and option.source
    if not BigBiSList.isForever or not source then return anchor, 0 end

    local nextQuest, progress = self:GetAcquisitionQuestProgress(source)
    local lines = {}
    for _, quest in ipairs(progress) do
        local step = quest.step
        local prefix = step.kind == "alternative" and "Alternative: " or ""
        lines[#lines + 1] = prefix .. step.name .. " · " .. quest.state
        if step.guide_note then lines[#lines + 1] = step.guide_note end
        if step.start and step.start.name then lines[#lines + 1] = "Start: " .. step.start.name end
        if step.finish and step.finish.name then lines[#lines + 1] = "Turn in: " .. step.finish.name end
    end

    local height = 0
    local destination = #lines == 0 and source.destination or nil
    if nextQuest then
        destination = nextQuest.destination
        local canStart = accessStatus == "ready" or accessStatus == "ready_alternate" or nextQuest.turnIn
        local summary = canStart and self:GetQuestStepText(nextQuest) or (nextQuest.step.name .. " · " .. nextQuest.state)
        if destination and destination.name then summary = summary .. "\n" .. destination.name end
        anchor = self:CreateDetailsText(parent, anchor, "Next quest", summary, 0.86, 0.90, 0.96)
        height = anchor.contentHeight
    end

    if accessStatus ~= "future" and accessStatus ~= "unavailable" and canSetWaypoint(destination) then
        local block = self:AcquireDetailsWidget("source-waypoint", parent, function(widgetParent)
            local created = CreateFrame("Frame", nil, widgetParent)
            created:SetSize(124, 24)
            created.button = widgets:CreateTextButton(created, "Set waypoint", 124, 24, function()
                if created:IsVisible() then UI:SetAcquisitionWaypoint(created.destination) end
            end)
            created.button:SetPoint("TOPLEFT")
            return created
        end)
        block.destination = destination
        block:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -GAP)
        block.contentHeight = 24 + GAP
        anchor, height = block, height + block.contentHeight
    end
    if #lines > 0 then
        anchor = self:CreateDetailsText(parent, anchor, "Quest steps", table.concat(lines, "\n"))
        height = height + anchor.contentHeight
    end
    return anchor, height
end

function UI:CreateDetailsSourceRoutes(parent, anchor, sectionKey, title, entries, context, defaultExpanded)
    if not entries or #entries == 0 then return nil end
    local block = self:AcquireDetailsWidget("source-routes", parent, function(widgetParent)
        local created = CreateFrame("Frame", nil, widgetParent)
        created.header = CreateFrame("Button", nil, created)
        created.header:SetSize(120, 28)
        created.header:RegisterForClicks("LeftButtonUp")
        created.header.label = label(created.header)
        created.header.label:SetTextColor(1, 0.82, 0.28, 1)
        created.header:SetScript("OnClick", function(_, buttonName)
            if buttonName ~= "LeftButton" then return end
            if not created.sectionKey or not created:IsVisible() then return end
            UI.expandedSellerSections = UI.expandedSellerSections or {}
            UI.expandedSellerSections[created.sectionKey] = not UI:IsDetailsSectionExpanded(created.sectionKey, created.defaultExpanded)
            refreshDetails()
        end)
        created.header:SetScript("OnEnter", function(selfHeader) selfHeader.label:SetTextColor(1, 0.9, 0.48, 1) end)
        created.header:SetScript("OnLeave", function(selfHeader) selfHeader.label:SetTextColor(1, 0.82, 0.28, 1) end)
        created.header:SetScript("OnHide", function(selfHeader) selfHeader.label:SetTextColor(1, 0.82, 0.28, 1) end)
        created.header.disclosure = created.header:CreateTexture(nil, "ARTWORK")
        created.header.disclosure:SetSize(12, 12)
        created.header.disclosure:SetPoint("LEFT", created.header, "LEFT", 0, 0)
        created.header.label:ClearAllPoints()
        created.header.label:SetPoint("LEFT", created.header, "LEFT", 18, 0)
        created.routeTexts = {}
        created:SetScript("OnHide", function(selfBlock)
            if not selfBlock:IsShown() then selfBlock.sectionKey = nil end
        end)
        return created
    end)
    block.sectionKey, block.defaultExpanded = sectionKey, defaultExpanded
    block:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -12)
    block:SetPoint("RIGHT", parent, "RIGHT", -8, 0)
    local width = math.max(120, (parent:GetWidth() or 284) - 16)
    block:SetWidth(width)
    block.header:SetPoint("TOPLEFT", block, "TOPLEFT", 0, 0)
    block.header:SetWidth(width)
    setLabel(block.header.label, title .. " (" .. tostring(#entries) .. ")", width - 18, 1, 12)
    local expanded = self:IsDetailsSectionExpanded(sectionKey, defaultExpanded)
    widgets:SetIcon(block.header.disclosure, expanded and "chevronDown" or "chevronRight")
    for _, routeText in ipairs(block.routeTexts) do routeText:Hide() end
    local y = 28
    if expanded then
        for index, entry in ipairs(entries) do
            local routeText = block.routeTexts[index]
            if not routeText then routeText = label(block); block.routeTexts[index] = routeText end
            routeText:Show()
            routeText:ClearAllPoints()
            routeText:SetPoint("TOPLEFT", block, "TOPLEFT", 0, -y)
            routeText:SetWidth(width)
            routeText:SetHeight(0)
            routeText:SetWordWrap(true)
            routeText:SetText(entry.text or "")
            routeText:SetJustifyV("TOP")
            local textHeight = math.max(1, routeText:GetStringHeight() or 12)
            routeText:SetHeight(textHeight)
            y = y + textHeight
            local sourceBlock = self:CreateDetailsSourceItems(block, routeText, entry.option,
                sectionKey .. ":" .. text(entry.key or (entry.option and (entry.option.source_identity or entry.option.key)) or index),
                context, width)
            if sourceBlock then y = y + sourceBlock.contentHeight end
            local _, acquisitionHeight = self:CreateAcquisitionSteps(block, sourceBlock or routeText, entry.option)
            y = y + acquisitionHeight
            y = y + 12
        end
    end
    block:SetHeight(y)
    block.contentHeight = y + 12
    return block
end
