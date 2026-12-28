-- Browse personally useful targets. Exact lookups share the full reference ranking.
local addon, UI = BigBiSList, BigBiSList.UI
local rating = addon.ForeverGearRating
if not rating then return end

function UI:HasIndexedGear()
    local core = (BigBiSListData.runtime_indexes or {}).guide_core
    local bundle = BigBiSListData.guide_index
    return bundle and bundle.data == BigBiSListData.stat_rank or core and core.data == BigBiSListData.stat_rank and core.items == core.data.items
end

local statReads = {
    melee = function() return GetCombatRatingBonus(CR_HIT_MELEE), GetHitModifier() end,
    ranged = function() return GetCombatRatingBonus(CR_HIT_RANGED), GetRangedHitModifier() end,
    spell = function() return GetCombatRatingBonus(CR_HIT_SPELL), GetSpellHitModifier() end,
    defense = function() return rating:ReadPlayerDefense() end,
    expertise = function() return GetExpertisePercent() end,
}

local weaponSkillLines = {Sword = 43, Axe = 44, Mace = 54, Staff = 136, Dagger = 173, ["Fist Weapon"] = 162, Polearm = 229}
local twoHandSkillLines = {Sword = 55, Axe = 172, Mace = 160, Staff = 136, Polearm = 229}
local specGuideEvents = {"SKILL_LINES_CHANGED", "COMBAT_RATING_UPDATE", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED"}

local function watchGuideStats(guide, watching)
    if (guide.watching == true) == watching then return end
    for _, event in ipairs(specGuideEvents) do
        if watching then guide:RegisterEvent(event) else guide:UnregisterEvent(event) end
    end
    guide.watching = watching or nil
end

local function readableStat(value)
    return addon.IsReadableValue(value) and type(value) == "number" and value == value
        and value > -math.huge and value < math.huge
end

local function mainHandSkill(owned)
    local worn = owned and owned.equippedSlots.MainHand
    local item = worn and rating:GetPublishedFacts(tostring(worn.item_id))
    local skills = item and item.slot == "Two Hand" and twoHandSkillLines or weaponSkillLines
    local skillId = item and skills[item.weapon_subtype]
    local read = C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID
    if not skillId or not read then return end
    local ok, info = pcall(read, skillId)
    if ok and addon.IsReadableValue(info) and type(info) == "table" and readableStat(info.rank)
        and readableStat(info.modifier) then return tostring(info.rank + info.modifier) .. " main-hand skill" end
end

local function currentGuideStat(kind, owned)
    if kind == "skill" then return mainHandSkill(owned) end
    local read = statReads[kind]
    if not read then return end
    local ok, first, second = pcall(read)
    if not ok or not readableStat(first) then return end
    if kind == "expertise" then
        return string.format("Main hand %.1f%%", first)
    end
    if not readableStat(second) then return end
    if kind == "defense" then return tostring(first + second) .. " Defense" end
    return string.format("%.1f%% on the character panel", first + second)
end

local function levelingBand(level)
    if level >= 40 then return 40, 59 end
    if level >= 20 then return 20, 39 end
    if level >= 10 then return 10, 19 end
    return 1, 9
end

local function specGuideLinks(selection, leveling, level, situation)
    local links, notes, seen = {}, {}, {}
    local function add(id, name, link, identity)
        if not id or not name or #links == 3 then return end
        link = link or ("item:" .. id)
        local key = identity or link
        if seen[key] then return end
        seen[key] = true
        links[#links + 1] = {name = name, link = link}
        return true
    end
    if leveling then
        local guide = UI.renderModel and UI.renderModel.guideContext
        if not guide or guide.class ~= selection.class or guide.spec ~= selection.spec or guide.level ~= level then
            guide = UI:GetLevelingGuideContext(selection, level,
                {race = addon:GetPlayerRaceName(), faction = addon:GetPlayerFactionName()})
        end
        local slots = guide and rating:GetPackedGuide(guide)
        for _, slot in ipairs({"Two Hand", "Main Hand", "Ranged", "Chest", "Head"}) do
            local data = slots and slots[slot]
            local page = data and rating:GetGuideTargetPage(data, level, "picks")
            local item = page and page.count > 0 and guide.catalog.items[data.indices.keys[page.at(1)]]
            if item then add(item.id, item.name, item.variant_link) end
        end
    else
        local gear = addon:GetPublishedGear(selection.class, selection.spec, selection.phase or "PR") or {}
        local faction = addon:GetPlayerFactionName()
        local function include(pick)
            return not pick.faction or pick.faction == "Both" or pick.faction == faction
        end
        local function addConditionalPicks(buildFirst)
            for _, slot in ipairs(addon.slotOrder) do
                for _, pick in ipairs(gear[slot] or {}) do
                    if #links == 3 then return end
                    if include(pick) and pick.condition then
                        local matches, build = not situation, false
                        for _, key in ipairs(pick.situations or {}) do
                            matches = matches or key == situation
                            build = build or key == "build"
                        end
                        if matches and build == buildFirst and add(pick.item, pick.name, pick.link, pick.identity) then
                            local reason = pick.advice and pick.advice[1] and pick.advice[1].reason or pick.condition
                            notes[#notes + 1] = pick.name .. " · " .. reason
                        end
                    end
                end
            end
        end
        addConditionalPicks(true)
        addConditionalPicks(false)
        for _, slot in ipairs({"Two Hand", "Main Hand", "Chest", "Head", "Trinket"}) do
            for _, pick in ipairs(gear[slot] or {}) do
                if pick.kind == "ranked" and include(pick) then
                    add(pick.item, pick.name, pick.link, pick.identity)
                    break
                end
            end
        end
    end
    return links, notes
end

function UI:ToggleStatGuide()
    local guide = self.statPriority
    local closing = guide.expanded
    if not closing then
        guide.returnContext = self:GetNavigationContextKey()
        guide.returnScroll = self.contentScroll and self.contentScroll:GetVerticalScroll()
    end
    guide.expanded = not closing
    self:LayoutContextControls()
    self:ApplyBodyLayout()
    if closing and guide.returnScroll and guide.returnContext == self:GetNavigationContextKey() then
        self.contentScroll:SetVerticalScroll(math.min(guide.returnScroll, self.contentScroll:GetVerticalScrollRange()))
        self:UpdateVirtualList(true, true)
    end
    if closing then guide.returnContext, guide.returnScroll = nil, nil end
end

function UI:CreateStatPriorityLine(parent)
    local widgets = addon.Widgets
    local guide = widgets:CreatePanel(nil, parent, {.038, .033, .028, .98}, {.36, .28, .15, .85})
    guide.rows = {}
    guide.icon = guide:CreateTexture(nil, "ARTWORK")
    guide.icon:SetSize(24, 24)
    guide.icon:SetPoint("TOPLEFT", guide, "TOPLEFT", 7, -5)
    guide.icon:SetTexCoord(.07, .93, .07, .93)
    guide.icon:Show()
    guide.spec = widgets:CreateLabel(guide, "", "GameFontNormal")
    guide.spec:SetPoint("TOPLEFT", guide, "TOPLEFT", 37, -8)
    guide.spec:SetTextColor(1, .94, .81)
    guide.spec:Show()
    guide.button = widgets:CreateTextButton(guide, "Spec guide", 90, 24, function() self:ToggleStatGuide() end, true)
    guide.button:SetPoint("TOPRIGHT", guide, "TOPRIGHT", -6, -5)
    widgets:BindTooltip(guide.button, function(_, tooltip)
        local source = guide.source
        if source then
            tooltip:AddLine("Wowhead · " .. source.author, 1, .82, .28, true)
            tooltip:AddLine(source.url, .75, .8, .86, true)
        end
    end)
    guide:SetScript("OnEvent", function()
        if guide.expanded and guide:IsVisible() then self:ScheduleLayoutRefresh("spec guide stats") end
    end)
    guide:SetScript("OnHide", function() watchGuideStats(guide, false) end)
    guide:Hide()
    self.statPriority = guide
end

function UI:LayoutExpandedStatGuide(guide, lineHeight, width, profile, selection, leveling, level, rows, selected, situation)
    local widgets = addon.Widgets
    local player = addon:GetTooltipPlayerContext()
    local active = player and player.class == selection.class
    local details = guide.details
    if not details then
        details = widgets:CreatePanel(nil, guide)
        details.scroll, details.content = widgets:CreateScrollFrame(nil, details)
        details.scroll:SetPoint("TOPLEFT", details, "TOPLEFT", 8, -6)
        details.scroll:SetPoint("TOPRIGHT", details, "TOPRIGHT", -30, -6)
        details.body = widgets:CreateWrappedLabel(details.content, "", "GameFontHighlightSmall")
        details.body:SetPoint("TOPLEFT", details.content, "TOPLEFT")
        details.body:Show()
        details.content:Show()
        details.scroll:Show()
        details.links = {}
        guide.details = details
    end
    local key = table.concat({selection.class, selection.spec, leveling and level or (selection.phase or "PR"),
        situation or "", addon:GetPlayerRaceName() or "", addon:GetPlayerFactionName() or ""}, "/")
    if details.key ~= key then
        details.targets, details.notes = specGuideLinks(selection, leveling, level, situation)
        details.key = key
    end
    local source = guide.source
    local lines = {("Wowhead · %s · %s"):format(source.author, source.revision)}
    for _, row in ipairs(rows) do
        lines[#lines + 1] = row.label .. " · " .. row.rule
    end
    if leveling then
        local first, last = levelingBand(level)
        local checkpoints = profile.checkpoints[first .. "-" .. last]
        if checkpoints and #checkpoints > 0 then
            lines[#lines + 1] = "Leveling checkpoints · " .. table.concat(checkpoints, ", ")
        end
        if rows[1].rule ~= profile.leveling.default then
            lines[#lines + 1] = profile.leveling.default
        end
        lines[#lines + 1] = "Class leveling context from Method · " .. profile.leveling_context
    else
        for _, cap in ipairs(profile.caps) do
            if not cap[3] or selected[cap[3]] then
                local stat = active and currentGuideStat(cap[1], self.currentOwned)
                lines[#lines + 1] = cap[2] .. (stat and (" · Current " .. stat) or active and " · Current unavailable" or "")
            end
        end
        lines[#lines + 1] = profile.pre_raid_context
        for _, note in ipairs(details.notes) do lines[#lines + 1] = note end
    end
    watchGuideStats(guide, not leveling and not not active and guide:IsVisible())
    details:ClearAllPoints()
    details:SetPoint("TOPLEFT", guide, "TOPLEFT", 0, -lineHeight)
    details:SetPoint("TOPRIGHT", guide, "TOPRIGHT", 0, -lineHeight)
    local text = table.concat(lines, "\n")
    if details.body:GetText() ~= text then details.body:SetText(text) end
    local page = key .. "/" .. rows[1].label .. "/" .. #rows
    if details.page ~= page then
        details.scroll:SetVerticalScroll(0)
        details.page = page
    end
    local textWidth = math.max(1, width - 12)
    details.body:SetWidth(math.max(1, width - 40))
    local fullHeight = math.ceil(widgets:MeasureTextHeight(details.body, 14)) + 3
    local bodyHeight = math.min(fullHeight, math.max(64, math.floor(self.frame:GetHeight() * .2)))
    details.content:SetHeight(fullHeight)
    details.scroll:SetHeight(bodyHeight)
    widgets:UpdateScrollOverflow(details.scroll, fullHeight, bodyHeight)
    local linkWidth = math.floor(textWidth / math.max(1, #details.targets))
    for i, target in ipairs(details.targets) do
        local button = details.links[i]
        if not button then
            button = widgets:CreateTextButton(details, "", 100, 24, function(owner)
                local item = owner.target
                if item and SetItemRef then SetItemRef(item.link:match("|H([^|]+)|h") or item.link, item.name, "LeftButton") end
            end)
            details.links[i] = button
        end
        button.target = target
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", details, "TOPLEFT", 6 + (i - 1) * linkWidth, -bodyHeight - 10)
        button:SetWidth(linkWidth - 4)
        widgets:SetCellText(button.label, target.name, 1, 14, linkWidth - 12)
        button:Show()
    end
    for i = #details.targets + 1, #details.links do details.links[i]:Hide(); details.links[i].target = nil end
    local detailHeight = bodyHeight + (#details.targets > 0 and 38 or 12)
    details:SetHeight(detailHeight)
    details:Show()
    return detailHeight
end

local function priorityText(panel)
    local function highlight(value)
        return "|cffffd36a" .. value .. "|r"
    end
    local parts = {}
    for i, group in ipairs(panel.groups) do
        if i > 1 then parts[#parts + 1] = panel.ordered and "  |cffe6b657›|r  " or "  |cffe6b657·|r  " end
        parts[#parts + 1] = group:gsub("%d[%d.]*%%?", highlight)
    end
    for _, extra in ipairs(panel.extra or {}) do
        parts[#parts + 1] = "   |cffe6b657·|r   " .. extra:gsub("%d[%d.]*%%?", highlight)
    end
    return table.concat(parts)
end

local function layoutPriorities(guide, width, selection, rows)
    local widgets = addon.Widgets
    guide.icon:SetTexture(addon:GetSpecIcon(selection.class, selection.spec))
    guide.spec:SetText(selection.spec)
    local compact = selection.phase=="raid-1" and selection.mode~="leveling" and #rows==1
    guide.spec:SetShown(not compact)
    local left = compact and 40 or math.ceil(guide.spec:GetStringWidth()) + 52
    local purposeWidth = 0
    for i, row in ipairs(rows) do
        local cell = guide.rows[i]
        if not cell then
            cell = {purpose = widgets:CreateLabel(guide, "", "GameFontNormal"),
                    stats = widgets:CreateWrappedLabel(guide, "", "GameFontHighlight")}
            cell.purpose:SetTextColor(1, .81, .36)
            cell.stats:SetTextColor(1, .94, .81)
            guide.rows[i] = cell
        end
        cell.purpose:SetText(row.label)
        purposeWidth = math.max(purposeWidth, math.ceil(cell.purpose:GetStringWidth()) + 16)
    end
    -- Below a full column of text, give the spec and disclosure their own header.
    if compact then purposeWidth=0 end
    local narrow = width - left - purposeWidth - 104 < 265
    if narrow then left = 9 end
    local top = narrow and 36 or 8
    for i, row in ipairs(rows) do
        local cell = guide.rows[i]
        cell.purpose:ClearAllPoints()
        cell.purpose:SetPoint("TOPLEFT", guide, "TOPLEFT", left, -top)
        cell.purpose:SetShown(not compact)
        cell.stats:ClearAllPoints()
        cell.stats:SetPoint("TOPLEFT", guide, "TOPLEFT", left + purposeWidth, -top)
        cell.stats:SetWidth(math.max(1, width - left - purposeWidth - (narrow and 10 or 104)))
        cell.stats:SetText(priorityText(row.panel))
        cell.stats:Show()
        top = top + math.ceil(widgets:MeasureTextHeight(cell.stats, 15)) + 5
    end
    for i = #rows + 1, #guide.rows do
        guide.rows[i].purpose:Hide()
        guide.rows[i].stats:Hide()
    end
    return math.max(34, top + 3)
end

function UI:LayoutStatPriorityLine(height)
    local guide = self.statPriority
    if not guide then return height end
    local selection = self:GetSelection()
    local leveling = selection.tab == "Gear Guide" and self:IsLevelingMode()
    local endgame = selection.tab == "By Slot" and not self:IsLevelingMode()
    local profiles = BigBiSListData.forever_spec_guides
    local profile = (leveling or endgame) and profiles and profiles[selection.class .. "/" .. selection.spec]
    if not profile or self.slotComparison then
        guide:Hide()
        return height
    end
    local rules = leveling and profile.leveling or profile.pre_raid
    local purposes = self:GetBrowsePurposes(selection)
    local purpose, label = self:GetBisPurpose(selection)
    local level = leveling and addon:GetSelectedLevelingLevel() or 60
    local first = levelingBand(level)
    local levelingRule = leveling and profile.leveling_milestones[tostring(first)]
    local situation = endgame and self:GetFilters().situation
    if situation == "all" then situation = nil end
    local situationLabel
    if situation then
        local _, labels = self:GetSituationChoices(selection)
        situationLabel = labels[situation]
    end
    guide.source = leveling and profile.leveling_source or profile.pre_raid_source
    local rows, selected = {}, {}
    local panels = leveling and profile.panel.leveling or profile.panel.pre_raid
    local function addRow(key, name)
        local rule = rules[key] or levelingRule or rules.default
        local panel = panels[key] or (leveling and panels[tostring(first)]) or panels.default
        -- A partial scoring profile can suggest a purpose absent from the published guide.
        if not panel then
            key, name, rule = "default", "General", rules.default
            panel = {groups = {rule}}
        end
        rows[#rows + 1] = {label = name, panel = panel, rule = rule}
        selected[key] = true
    end
    for _, item in ipairs(self:GetPurposeMenuItems(selection)) do
        if purposes[item.value] then addRow(item.value, item.text) end
    end
    if #rows == 0 then
        if leveling then purpose, label = "leveling", "Leveling" end
        addRow(purpose, situationLabel or label)
    end
    local width = math.max(1, self.contextBar:GetWidth() - 12)
    guide:ClearAllPoints()
    guide:SetPoint("TOPLEFT", self.contextBar, "TOPLEFT", 4, -height)
    guide:SetPoint("TOPRIGHT", self.contextBar, "TOPRIGHT", -4, -height)
    guide.button:SetSelected(guide.expanded == true)
    guide:Show()
    local lineHeight = layoutPriorities(guide, width, selection, rows)
    local details = 0
    if guide.expanded then
        details = self:LayoutExpandedStatGuide(guide, lineHeight, width, profile, selection, leveling, level, rows, selected, situation)
    else
        if guide.details then guide.details:Hide() end
        watchGuideStats(guide, false)
    end
    guide:SetHeight(lineHeight + details)
    return height + lineHeight + details
end

local function any(values)
    for _, active in pairs(values or {}) do if active then return true end end
end

local function filtered(filters)
    if filters.search and filters.search ~= "" or filters.hideIgnored and next(filters.ignoredItems or {}) then return true end
    for _, name in ipairs({"sourceType", "zone", "cost", "vendor", "reputation", "ownedState", "binding", "boe",
        "recommendationCategory", "rankGroup", "longevity"}) do
        local value = filters[name]
        if value and value ~= "all" and value ~= "any" then return true end
    end
    for _, name in ipairs({"sourceTypes", "zones", "costs", "vendors", "reputations", "rankGroups"}) do
        if any(filters[name]) then return true end
    end
end

local function slotSelected(filters, slot)
    if not any(filters.slots) or filters.slots[slot] or slot == "Two Hand" and filters.slots["Main Hand"] then
        return true
    end
    for _, filter in ipairs(addon:GetDisplaySlotFilters()) do
        if filters.slots[filter.key] then
            for _, member in ipairs(filter.slots) do if member == slot then return true end end
        end
    end
    return false
end

local function gearIdentity(row)
    return row.stat_identity or row.variant_id or tostring(row.item_id)
end

function UI:OffersTopThree()
    return self:IsPreparedBisList() and (self:IsLevelingMode() or self:GetEffectivePhaseKey() == "PR" or self:IsRaidTier())
        and (self:GetViewState().groupBy or "slot") == "slot"
end

function UI:TopThreeActive(filters)
    return self:OffersTopThree() and self:GetViewState().topThree == true and (filters.search or "") == ""
end

function UI:ToggleTopThreeTies(slot)
    local target = self.currentWorkspaceTarget
    if not target or not self:TopThreeActive(self.currentFilterPayload or {}) then return end
    target.expandedTopThree = target.expandedTopThree or {}
    target.expandedTopThree[slot] = not target.expandedTopThree[slot] or nil
    self:RefreshListChoice("tied guide picks", "presentation")
end

local function wornHeading(slot, owned)
    if not owned then return slot end
    local names = {}
    for _, position in ipairs(addon:GetEquipmentSlotDefinitions(true)) do
        for _, supported in ipairs(position.slots) do
            if supported == slot then
                local entry = owned.equippedSlots[position.key]
                if entry then
                    local key = entry.item_link and rating:NormalizeLink(entry.item_id, entry.item_link)
                    local item = rating:GetPublishedFacts(key or tostring(entry.item_id)) or addon:GetItemData(entry.item_id)
                    names[#names + 1] = item and item.name or ("Item " .. entry.item_id)
                else
                    local unreadable = owned.unreadableEquipmentSlots
                    names[#names + 1] = unreadable and unreadable[position.key] and "Unknown" or "Empty"
                end
                break
            end
        end
    end
    return #names == 0 and slot or slot .. " · Worn " .. table.concat(names, " / ")
end

local function markAlternative(row)
    local alternative = {}
    for key, value in pairs(row) do alternative[key] = value end
    alternative.addonAlternative = true
    return alternative
end

local function topThreePicks(rows, weight, expanded, checkpoint)
    local choices, seen, result = {}, {}, {}
    for _, row in ipairs(rows) do
        checkpoint()
        local group, position = weight(row)
        if group and position then choices[#choices + 1] = {row = row, group = group, rank = position} end
    end
    choices = rating:SortInWork(choices, function(a, b)
        if a.group ~= b.group then return a.group < b.group end
        if a.rank ~= b.rank then return a.rank < b.rank end
        return gearIdentity(a.row) < gearIdentity(b.row)
    end, checkpoint)
    local cutoff, count, ties
    for _, choice in ipairs(choices) do
        checkpoint()
        local identity = gearIdentity(choice.row)
        if not seen[identity] then
            seen[identity] = true
            if count == 3 then
                if choice.group ~= cutoff.group or choice.rank ~= cutoff.rank then break end
                ties = (ties or 0) + 1
                if expanded then
                    result[#result + 1] = choice.group == 2 and markAlternative(choice.row) or choice.row
                end
            else
                result[#result + 1] = choice.group == 2 and markAlternative(choice.row) or choice.row
                count, cutoff = (count or 0) + 1, choice
            end
        end
    end
    return result, ties
end

local function rowWithRoute(row, route)
    local display = {}
    for key, value in pairs(row) do display[key] = value end
    display.acquisition_display, display.matched_access_option = route, route.option
    return display
end

local function restoredRouteRow(row, route, paint)
    local basePaint = rating:GetSavedPhasePresentation(row)
    if not basePaint or type(paint) ~= "table" or type(paint.source) ~= "string" or type(paint.location) ~= "string" then return end
    local display = {acquisition_display = route, matched_access_option = route.option}
    local function hydrate(data, checkpoint)
        if not rating:HydrateSavedRow(row, checkpoint) then return end
        for key, value in pairs(row) do
            if rawget(data, key) == nil then data[key] = value end
        end
        setmetatable(data, nil)
        return true
    end
    return setmetatable(display, {__index = row, hydrate = hydrate,
        phasePresentation = setmetatable({savedPhasePaint = paint}, {__index = basePaint})})
end

local function restoreProjectedRows(base, saved, checkpoint)
    local rows, seen = {}, {}
    for index, reference in ipairs(saved) do
        checkpoint()
        local ordinal = type(reference) == "table" and reference[1]
        local row
        if type(ordinal) == "number" then
            if base.readPreparedRow then row = base.readPreparedRow(ordinal, checkpoint)
            else row = base.rows[ordinal] end
        end
        if not row or seen[ordinal] or gearIdentity(row) ~= reference[2] then return end
        seen[ordinal] = true
        local route = reference[3]
        if route ~= nil then
            if type(route) ~= "table" then return end
            row = restoredRouteRow(row, route, reference[4])
            if not row then return end
        end
        rows[index] = row
    end
    return rows
end

local function projectRows(rows, filters, phase, available, checkpoint, references, ordinals)
    local search = filters.search or ""
    local linkId = tonumber(search:match("item:(%d+)"))
    local id = linkId or tonumber(search:match("^(%d+)$"))
    if id then
        local matches = {}
        for _, row in ipairs(rows or {}) do
            if checkpoint then checkpoint() end
            if row.item_id == id then matches[#matches + 1] = row end
        end
        if #matches == 0 then return matches end
        rows = matches
    end
    local link = linkId and search:match("(item:%d+[^|%s]*)")
    local exact = link and rating:NormalizeLink(linkId, link)
    local scope = {}
    for key, value in pairs(filters) do scope[key] = value end
    if id then scope.search = nil end
    scope.slots = nil
    local routeFilter
    for _, name in ipairs({"sourceType", "zone", "cost", "vendor", "reputation"}) do
        routeFilter = routeFilter or scope[name] and scope[name] ~= "all"
    end
    for _, name in ipairs({"sourceTypes", "zones", "costs", "vendors", "reputations"}) do
        routeFilter = routeFilter or any(scope[name])
    end
    local restrictive = filtered(scope)
    local zone = scope.zone and scope.zone ~= "all" and scope.zone or nil
    local zones = any(scope.zones) and scope.zones or nil
    local phaseIndex = (zone or zones) and phase and addon:GetAvailabilityPhaseIndex(phase)
    local slotMask
    if any(filters.slots) then
        slotMask = {}
        for _, choice in ipairs(addon:GetDisplaySlotFilters()) do
            if filters.slots[choice.key] then
                for _, slot in ipairs(choice.slots) do slotMask[slot] = true end
            end
        end
        for slot, enabled in pairs(filters.slots) do if enabled then slotMask[slot] = true end end
    end
    local situation, results, claims = filters.situation, {}, {}
    local requiresFacts = restrictive or filters.hideWorseThanOwned
    local replaced
    local nameQuery = search ~= "" and search:lower()
    for ordinal, row in ipairs(rows or {}) do
        if checkpoint then checkpoint() end
        local claim, identity = row.published_pick, gearIdentity(row)
        local rowScope = scope
        if row.leveling and row.guide_route_level and scope.level and row.guide_route_level > scope.level then
            rowScope = setmetatable({level = row.guide_route_level}, {__index = scope})
        end
        local relevant = not situation or situation == "all"
        if not relevant and claim then
            for _, condition in ipairs(claim.situations or {}) do
                if condition == situation then relevant = true; break end
            end
        end
        local explicit = id or nameQuery and (row.catalogOnly or row.exactLookup) and row.name:lower() == nameQuery
        if (not available or available[identity]) and relevant and (not exact or exact == identity)
            and (not slotMask or slotMask[row.slot] or row.slot == "One Hand" and slotMask["Main Hand"] or explicit)
            and (ordinals or not phaseIndex or row.catalogOnly or rating:SavedRowMayMatchZone(row, zone, zones, phaseIndex, checkpoint)) then
            local savedFacts, savedFactsCurrent
            if phaseIndex then savedFacts, savedFactsCurrent = rating:ReadSavedRouteFacts(row, checkpoint) end
            local facts = savedFacts or row
            if savedFacts ~= false and (not requiresFacts or savedFacts or rating:HydrateSavedRow(row, checkpoint))
                and not (filters.hideWorseThanOwned and rating:IsWorseThanOwned(facts, filters))
                and (not restrictive or addon:RowMatchesFilters(facts, rowScope, not row.catalogOnly and phase or nil))
                and (not savedFactsCurrent or savedFactsCurrent()) then
                local displayRow, reference = row, nil
                local ordinal = ordinals and ordinals[ordinal] or ordinal
                if routeFilter or scope.search and scope.search ~= "" and not row.name:lower():find(nameQuery, 1, true) then
                    if not savedFacts then rating:HydrateSavedRow(row, checkpoint) end
                    local route = addon:GetRowAcquisitionDisplay(facts, rowScope, phase, row.catalogOnly or facts.future_phase ~= nil, claim)
                    if savedFacts then
                        displayRow = setmetatable({acquisition_display = route, matched_access_option = route.option}, {__index = facts})
                    else
                        displayRow = rowWithRoute(row, route)
                    end
                    if references or savedFacts then
                        local ui = addon.UI
                        local source, location = ui:GetRowAcquisitionDisplay(displayRow)
                        local step, where = ui:GetSourceNextStep(displayRow)
                        local paint = {source = source, location = location, step = step, where = where,
                            sourceSummary = displayRow.source_summary}
                        if references then reference = {ordinal, identity, route, paint} end
                        if savedFacts then
                            displayRow = nil
                            if savedFactsCurrent() then
                                displayRow = restoredRouteRow(row, route, paint)
                                if not displayRow and rating:HydrateSavedRow(row, checkpoint) then
                                    displayRow = rowWithRoute(row, route)
                                end
                            end
                        end
                    end
                elseif references then reference = {ordinal, identity} end
                if displayRow and claim then
                    local key = row.slot .. "/" .. identity
                    local priority = claim.kind == "ranked" and ((not claim.condition or situation and situation ~= "all") and 1 or 2)
                        or claim.kind == "alternative" and 3 or 4
                    local prior = claims[key]
                    if not prior or priority < prior.priority then
                        if prior then results[prior.index], replaced = false, true end
                        results[#results + 1] = displayRow
                        if references then references[#results] = reference end
                        claims[key] = {index = #results, priority = priority}
                    end
                elseif displayRow then
                    results[#results + 1] = displayRow
                    if references then references[#results] = reference end
                end
            end
        end
    end
    if replaced then
        local count = 0
        for index, row in ipairs(results) do
            if row then
                count = count + 1
                results[count] = row
                if references then references[count] = references[index] end
            end
        end
        for index = count + 1, #results do
            results[index] = nil
            if references then references[index] = nil end
        end
    end
    return results
end

local function topThreeEndgame(rows, target, context, filters, available, checkpoint)
    local bySlot, chosen, headings = {}, {}, {}
    for _, row in ipairs(rows) do
        checkpoint()
        bySlot[row.slot] = bySlot[row.slot] or {}
        bySlot[row.slot][#bySlot[row.slot] + 1] = row
    end
    local purpose = rating:ForPurpose(context.packagedFrom or context, target.filters.purpose)
    local guide = rating:PackagedGuideContext(purpose or context)
    local allowFallback = not filters.guideOnly or next(filters.alternativeSlots or {})
    local slots = allowFallback and (not available or next(available)) and rating:GetPackedGuide(guide)
    local scoped = {}
    for key, value in pairs(filters) do scoped[key] = value end
    scoped._guideTarget, scoped.class, scoped.race, scoped.faction = true, guide.class, guide.race, guide.faction
    scoped.level, scoped._guideMarket = 60, addon:GetGuideMarket(guide.faction)
    for _, slot in ipairs(addon.slotOrder) do
        checkpoint()
        local options = bySlot[slot] or {}
        local expanded = target.expandedTopThree and target.expandedTopThree[slot]
        local function weight(row)
            if row.published_pick then return 1, row.published_pick.order end
            if row.stat_rank and not row.future_phase then return 2, row.stat_rank.rank or row.packagedPickOrder end
        end
        local picks, tied = topThreePicks(options, weight, expanded, checkpoint)
        local combined = not filters.guideOnly or filters.alternativeSlots and filters.alternativeSlots[slot]
        local data = combined and #picks < 3 and slotSelected(filters, slot) and slots and slots[slot]
        if data then
            local seen = {}
            for _, row in ipairs(options) do
                local group, rank = weight(row)
                if group and rank then seen[gearIdentity(row)] = true end
            end
            for _, selection in ipairs({"picks", "all"}) do
                local page = rating:GetGuideTargetPage(data, 60, selection == "picks" and "picks" or nil)
                local cutoff, added, needed = nil, 0, 3 - #picks
                for index = 1, page and page.count or 0 do
                    checkpoint()
                    local ordinal = page.at(index)
                    local key = data.indices.keys[ordinal]
                    if not seen[key] then
                        seen[key] = true
                        local entry = rating:GetPackedGuideEntry(guide, slot, key)
                        if cutoff and (not entry or not entry.rank or entry.rank > cutoff) then break end
                        if entry and (entry.rank or selection == "picks") and (not available or available[key]) then
                            local row = addon:GetPackedGuideRow(guide, slot, ordinal, scoped, true, 60)
                            local access = row and row.acquisition_display
                            if access and access.status == "ready" and access.source_match then
                                row.packagedPickOrder = 100000 + index
                                local eligible = projectRows({row}, filters, target.phase, available, checkpoint)[1]
                                if eligible then
                                    options[#options + 1] = eligible
                                    added = added + 1
                                    if added >= needed then
                                        cutoff = cutoff or entry.rank
                                        if not cutoff then break end
                                    end
                                end
                            end
                        end
                    end
                end
                picks, tied = topThreePicks(options, weight, expanded, checkpoint)
                if #picks >= 3 then break end
            end
        end
        headings[slot] = {title = wornHeading(slot, target.owned), tied = tied, expanded = expanded}
        for _, row in ipairs(picks) do chosen[#chosen + 1] = row end
    end
    return chosen, headings
end

local function focusedRoute(filters)
    return filters.search and filters.search ~= "" or any(filters.zones) or any(filters.vendors)
        or filters.zone and filters.zone ~= "all" or filters.vendor and filters.vendor ~= "all"
end

local function oneRow(context, filters, slot, ordinal, match)
    return addon:GetPackedGuideRow(context, slot, ordinal, filters, match)
end

local function append(bucket, row)
    bucket.rows[#bucket.rows + 1] = row
    bucket.positions[row.stat_identity] = #bucket.rows
end

local function locateAt(span, index)
    if not index or index < 1 or index > span.count then return end
    local top = span.top + span.rowHeight * (index - 1)
    return {top = top, bottom = top + span.rowHeight}
end

-- Most stored gear competes within one slot group. Worn gear, set pieces and
-- shared equip limits can affect another slot's best legal setup.
function UI:GetGuideStorageChanges(previous, owned)
    local model = self.pendingGuideModel or self.renderModel
    local query = model and model.targetQuery
    if not query or not query.done or query.owned ~= previous or previous.bagsIncomplete ~= owned.bagsIncomplete
        or previous.inventoryIncomplete ~= owned.inventoryIncomplete then return end
    for _, def in ipairs(addon:GetEquipmentSlotDefinitions()) do
        local old, new = previous.equippedSlots[def.key], owned.equippedSlots[def.key]
        if (old and old.item_link) ~= (new and new.item_link) or (old and old.item_id) ~= (new and new.item_id)
            or previous.unreadableEquipmentSlots[def.key] ~= owned.unreadableEquipmentSlots[def.key] then return end
    end
    local counts, changed = {}, {}
    local checkpoint = rating:GetWorkCheckpoint()
    local function count(snapshot, sign)
        for _, entry in ipairs(snapshot.gearCopies or {}) do
            if checkpoint then checkpoint() end
            local key = table.concat({entry.state, entry.item_id, entry.item_link or ""}, "\031")
            local record = counts[key] or {id = entry.item_id, count = 0}
            counts[key], record.count = record, record.count + sign
        end
    end
    count(previous, -1)
    count(owned, 1)
    for _, record in pairs(counts) do
        if checkpoint then checkpoint() end
        if record.count ~= 0 then
            local item = model.guideContext.catalog.items[tostring(record.id)]
            local sets = BigBiSListData.character_scoring and BigBiSListData.character_scoring.item_sets
            if not item or item.set_key or item.unique_group or sets and (sets[record.id] or sets[tostring(record.id)]) then return end
            local slot = item.slot
            if slot == "Two Hand" or slot == "One Hand" or slot == "Main Hand" or slot == "Off Hand" then
                changed["Two Hand"], changed["Main Hand"], changed["Off Hand"] = true, true, true
            else changed[slot] = true end
        end
    end
    return {query = query, changed = changed, owned = owned}
end

function UI:RequestPackedReach(context, filters, query)
    local target = query and query.workspaceTarget
    local readOnly = query and query.readOnly or not query and self:IsPassiveGearList("leveling")
    local player, owned = addon:GetTooltipPlayerContext(), target and target.owned or self.currentOwned
    if not player or player.class ~= context.class or player.level ~= context.level or not owned or owned.equippedOnly then return end
    local current = query and query.reachRequest or not query and self.packedReach
    local revision = addon.ForeverScoring.revision
    local purpose = filters.purpose
    if current and current.context == context and current.filters == filters and current.owned == owned
        and current.scoringRevision == revision and current.purpose == purpose and current.questRevision == self.questRevision
        and (current.error or current.done or current.job and not current.job.cancelled) then return current.result end
    local questItems = (BigBiSListData.guide_index or {}).quests
    if self.questLogSignature == nil and self.QuestStateChanged then self:QuestStateChanged() end
    local prior = current and current.context == context and current.filters == filters and current.owned == owned
        and current.scoringRevision == revision and current.purpose == purpose and current.result
    local request = {context = context, filters = filters, owned = owned, questRevision = self.questRevision,
        scoringRevision = revision, purpose = purpose, result = prior}
    if query then query.reachRequest = request end
    if not target or self:IsWorkspaceTargetActive(target) then self.packedReach = request end
    local function current()
        if self.questRevision ~= request.questRevision or addon.ForeverScoring.revision ~= revision or filters.purpose ~= purpose then return false end
        if (target and target.owned or self.currentOwned) ~= owned then return false end
        if query then return query.reachRequest == request and query.matches()
            and (not target or self:CanPrepareWorkspaceTarget(target)) end
        return self.packedReach == request and self:IsPreparationRequested() and self.currentFilterPayload == filters
            and self:GetViewKey() == "gearGuide"
    end
    local function build(checkpoint)
        request.savedInputs = rating:BeginSavedInputCollection()
        local keys, rows = {}, {}
        if not readOnly then
            for _, entry in ipairs(owned.gearCopies or {}) do
                checkpoint()
                if entry.state == "bag" then
                    local key = rating:NormalizeLink(entry.item_id, entry.item_link) or tostring(entry.item_id)
                    keys[key] = true
                end
            end
        end
        local function addQuest(questId)
            for _, key in ipairs(questItems[questId] or {}) do keys[key] = true end
        end
        if questItems and self.activeQuestIds then
            for _, id in ipairs(self.activeQuestIds) do addQuest(id) end
        elseif questItems and C_QuestLog and C_QuestLog.IsOnQuest then
            for id in pairs(questItems) do
                checkpoint()
                local ok, active = pcall(C_QuestLog.IsOnQuest, id)
                if ok and addon.IsReadableValue(active) and active == true then addQuest(id) end
            end
        end
        local slots = rating:GetPackedGuide(context)
        for _, slot in ipairs(addon.slotOrder) do
            local info = slotSelected(filters, slot) and slots[slot]
            if info then
                if not questItems and info.core then
                    for _, key in ipairs(info.members) do keys[key] = true end
                end
                for key in pairs(keys) do
                    checkpoint()
                    local ordinal = info.indices.lookup[key]
                    local row = ordinal and oneRow(context, filters, slot, ordinal, true)
                    if row then rows[#rows + 1] = row end
                end
            end
        end
        if readOnly then
            local groups, seen = {{}, {}, {}}, {}
            for _, row in ipairs(rows) do
                checkpoint()
                local identity = gearIdentity(row)
                if not seen[identity] then
                    local quest, choiceReward = self:GetActiveGuideQuest(row, target)
                    if quest then
                        seen[identity] = true
                        local group = groups[quest.turnIn and 2 or 3]
                        group[#group + 1] = {row = row, quest = quest, choiceReward = choiceReward}
                    end
                end
            end
            return groups
        end
        return self:GetWithinReach(rows, target, purpose) or {}
    end
    request.owner = readOnly and "Active guide quests" or "Gear within reach"
    local job = rating:StartPreparation(request, context.key, build, current, function(result)
        request.result, request.done = result, true
        -- A new request has a new inventory, quest or scoring context. An
        -- equal point gain can involve a different copy, partner or worn item.
        if not next(result[1] or {}) and not next(result[2] or {}) and not next(result[3] or {})
            and prior and not next(prior[1] or {}) and not next(prior[2] or {}) and not next(prior[3] or {}) then
            request.result = prior
        end
        if (not target or self:IsWorkspaceTargetActive(target)) and (request.result ~= prior or request.awaitingGuide) then
            self:ScheduleRefresh(nil, "gear within reach")
        end
    end, 1)
    job.workspaceTarget = target
    return prior
end

local guideExplanation = "Compares equipped gear, bags, and your last readable bank scan. Catalog rank includes gear with unverified sources."
function UI:BuildPackedGuideModel(context, filters, title, query, reach)
    local model = self:NewListRenderModel()
    model.packed, model.guideContext, model.guideFilters = true, context, filters
    local spans, marketSpans, empty = {}, {}, {}
    local slots = query.previewSlots or (query.done and query.slots or query.completedSlots) or {}
    model.guideSlots = slots
    local explanation = query.readOnly and "Guide ranks use the published setup and packaged rankings." or guideExplanation
    self:AddListRenderEntry(model, {kind = "note", text = title, height = 22, tooltip = explanation})
    if query.lookupReason then self:AddListRenderEntry(model, {kind = "note", text = query.lookupReason, height = 24}) end
    if reach then self:AddWithinReach(model, nil, "guide", reach) end
    local grouped = (self:GetViewState().groupBy or "slot") == "slot"
    local mainHand = filters.slots and filters.slots["Main Hand"] and not filters.slots["Two Hand"]
    local twoHand = mainHand and slots["Two Hand"]
    for _, slot in ipairs(addon.slotOrder) do
        local bucket = slots[slot]
        local complete = query.done or query.completedSlots and query.completedSlots[slot] == bucket
        if bucket and #bucket.rows > 0 then
            if grouped then self:AddListSection(model, slot, "leveling", nil, slot) end
            local span = {key = slot, bucket = bucket, get = function(i) return bucket.rows[i] end}
            self:AddListSpan(model, span, #bucket.rows)
            if span.top then spans[slot] = span end
            model.activeSection = nil
            if grouped then self:AddListGap(model, 6) end
            if bucket.comparisonDetail and complete then
                self:AddListRenderEntry(model, {kind = "note", text = bucket.comparisonDetail, height = 22})
            end
        elseif bucket and not (bucket.market and #bucket.market.rows > 0)
            and not (mainHand and slot == "Two Hand")
            and not (mainHand and slot == "Main Hand" and twoHand
                and (#twoHand.rows > 0 or (twoHand.market and #twoHand.market.rows > 0)))
            and complete and not query.search and not query.reference then
            local notice
            if bucket.comparisonDetail then notice = slot .. " · " .. bucket.comparisonDetail
            else
                notice = "No confirmed " .. slot .. " upgrade at level " .. context.level
                    .. ((any(filters.slots) or filtered(filters)) and " with these filters." or ".")
            end
            if bucket.best and bucket.best ~= "" then notice = notice .. " · Best owned · " .. bucket.best end
            empty[#empty + 1] = notice
        end
    end
    local marketSection
    for _, slot in ipairs(addon.slotOrder) do
        local bucket = slots[slot]
        local market = bucket and bucket.market
        if market and #market.rows > 0 then
            if not marketSection then marketSection = self:AddListSection(model, "Auction House", "leveling", false, "guide-market") end
            local span = {key = "market:" .. slot, bucket = market, get = function(i) return market.rows[i] end}
            self:AddListSpan(model, span, #market.rows)
            if span.top then marketSpans[slot] = span end
        end
    end
    model.activeSection = nil
    if #empty > 0 then
        local section = #empty > 1 and model.rowCount > 0 and self:AddListSection(model, "Other slots", nil, true, "guide-empty-slots")
        if section then section.count = #empty end
        for _, notice in ipairs(empty) do
            self:AddListRenderEntry(model, {kind = "note", text = notice, height = 28, sectionKey = section and section.sectionKey})
        end
        model.activeSection = nil
    end
    if not query.done and not query.previewSlots and not query.reference then
        self:AddListRenderEntry(model, {kind = "note", text = "Comparing remaining slots...", height = 22})
    elseif model.rowCount == 0 and #empty == 0 then
        local message = query.comparisonDetail or "No obtainable gear matches these filters."
        self:AddListRenderEntry(model, {kind = "note", text = message, height = 22})
    end
    local function parse(key)
        if key then return key:match("^item\031%d+\031([^\031]+)\031(.+)$") end
    end
    model.rebind = function(key)
        local slot, identity = parse(key)
        local bucket = slots[slot]
        local found = bucket and bucket.rows[bucket.positions[identity]]
        local market = bucket and bucket.market
        found = found or market and market.rows[market.positions[identity]]
        if not found and not query.displayProjection and self.selectedItemData and self:IsInspectorVisible() and query.owned == self.currentOwned
            and self.selectedItemData.targetVerdict and self.selectedItemData.stat_identity == identity then
            local stamp = bucket and bucket.guideFreshness or self.selectedItemData.guideFreshness
            if stamp and (stamp.stale or stamp == self.selectedItemData.guideFreshness) then return self.selectedItemData end
            local copy = {}
            for k, v in pairs(self.selectedItemData) do copy[k] = v end
            copy.guideFreshness = stamp
            copy.targetVerdict = query and query.readOnly and {kind = "reference", reference = true}
                or rating:GetGuideTargetVerdict(copy, context, addon:GetTooltipPlayerContext(), self.currentOwned, copy.exactLookup)
            found = copy
        end
        return found
    end
    model.locate = function(navigation, display)
        local slot, key = parse(navigation.anchorKey)
        local visible = display and display.visibleSpans
        local spanBySlot = visible or spans
        local market = visible and slot and visible["market:" .. slot] or not visible and marketSpans[slot]
        local span = market and market.bucket.positions[key] and market or spanBySlot[slot]
        if not span and slot then
            local first
            for index, name in ipairs(addon.slotOrder) do if name == slot then first = index; break end end
            for distance = 1, first and #addon.slotOrder or 0 do
                span = spanBySlot[addon.slotOrder[first + distance]]
                if span then return locateAt(span, 1) end
                span = spanBySlot[addon.slotOrder[first - distance]]
                if span then return locateAt(span, span.count) end
            end
        end
        if not span then return end
        local position = span.bucket.positions[key]
        if position then return locateAt(span, position) end
        if navigation.anchorIndex then
            local old = navigation.anchorSpan
            for distance = 1, old and old.bucket and old.count or 0 do
                local after = old.bucket.rows[navigation.anchorIndex + distance]
                local before = old.bucket.rows[navigation.anchorIndex - distance]
                local found = after and span.bucket.positions[after.stat_identity] or before and span.bucket.positions[before.stat_identity]
                if found then return locateAt(span, found) end
            end
            return locateAt(span, math.min(span.count, navigation.anchorIndex))
        end
    end
    return model
end

local weaponSlots = { ["Main Hand"] = true, ["Off Hand"] = true, ["Two Hand"] = true, ["Dual Wield"] = true }

local function usesOwnedFact(query, id, keys)
    local owned = not query.reference and query.owned
    if not (owned and owned[id]) then return false end
    if not keys or owned.variantUnknownItems and owned.variantUnknownItems[id] then return true end
    for key in pairs(keys) do
        if owned.variants and owned.variants[key] then return true end
    end
    return false
end

local function usesNativeInput(inputs, id, keys)
    if not inputs then return false end
    for link in pairs(inputs.native) do
        if tonumber(link:match("item:(%d+)")) == id and (not keys or keys[rating:NormalizeLink(id, link)]) then return true end
    end
    return false
end

-- Item facts can change while a bucket is suspended at a work checkpoint.
-- Invalidate its evidence immediately, then let the same request repair it.
function UI:MarkGuideFactsChanged(itemId, exactKey, quest)
    local catalog = rating.catalog
    local item = itemId and type(exactKey) == "string" and catalog and catalog.observed[exactKey]
    -- A comparison can learn native facts before an item-data event arrives.
    local endgame
    if item and self.workspaceObservedVersion ~= catalog.observedVersion then
        self.workspaceObservedVersion = catalog.observedVersion
        endgame = self:RefreshPreparedItem(itemId, {[exactKey] = true}, item)
        local highlights = addon.AcquisitionHighlights
        if highlights and highlights.warm then
            highlights:InvalidateStorage(itemId, true, {[exactKey] = item})
        end
    end
    local target = self.workspaceTargets and self.workspaceTargets["leveling/Gear Guide"]
    local query = target and target.request or self.activePackedGuide
    if not (query and query.matches and query.matches()) then return endgame == true end
    local changed, bundle = {}, BigBiSListData.guide_index
    local search = target and target.search
    local searchGroup = item and rating:GetComparisonGroup(item)
    local refreshSearch = search and (not rating.work or search.job ~= rating.work)
        and (quest or itemId and (search.items[itemId] or search.waitingFor[itemId])
            or searchGroup and searchGroup == search.group)
    if refreshSearch then
        target.search = nil
        if search.job then search.job:Cancel("search inputs changed") end
    end
    local lookupChange = itemId and query.lookupId == itemId
    local keys = type(exactKey) == "table" and exactKey or {}
    if itemId and type(exactKey) ~= "table" then keys[exactKey or tostring(itemId)] = true end
    local ownedChange = itemId and usesOwnedFact(query, itemId, exactKey and keys)
    local personalRows = not query.readOnly or query.savedPersonal
    local refreshOwnedDisplay = ownedChange and not personalRows
    if ownedChange then query.inventoryReady = nil end
    local changedQuests = quest and self.changedGuideQuests or {}
    for id in pairs(changedQuests) do
        for _, key in ipairs(bundle and bundle.quests and bundle.quests[id] or {}) do keys[key] = true end
    end
    for slot, indices in pairs(query.scopeSlots) do
        local bucket = query.slots[slot]
        local inFlight = query.scoringSlot == slot and query.scoringBucket
        local pending = itemId and (bucket and bucket.pending and bucket.pending[itemId]
            or inFlight and inFlight.pending and inFlight.pending[itemId])
        local inputs = query.scoringSlot == slot and query.scoringInputs or query.slotInputs[slot]
        if ownedChange and personalRows or lookupChange or pending or quest and not bundle
            or itemId and usesNativeInput(inputs, itemId, exactKey and keys) then changed[slot] = true end
        for id in pairs(changedQuests) do
            if inputs and inputs.quests[id] then changed[slot] = true end
        end
        for key in pairs(keys) do
            if indices.lookup[key] and (quest or not refreshOwnedDisplay) then changed[slot] = true end
        end
    end
    for slot in pairs(weaponSlots) do
        if changed[slot] then
            for linked in pairs(weaponSlots) do if query.scopeSlots[linked] then changed[linked] = true end end
            break
        end
    end
    local marked
    for slot in pairs(changed) do
        local bucket = query.slots[slot]
        if bucket and bucket.guideFreshness then bucket.guideFreshness.stale = true end
        local stamp = query.slotStamps[slot]
        local reused = query.reuse and query.reuse.query.slots[slot]
        if reused and not query.scored[slot] then
            query.reuse.changed[slot] = true
            if reused.guideFreshness then reused.guideFreshness.stale = true end
        end
        if stamp then stamp.stale = true end
        if bucket or stamp or query.restoring or query.scoringLookup then
            query.dirtySlots[slot], marked = true, true
        end
    end
    local reach = query.reachRequest or self.packedReach
    if quest or ownedChange and personalRows or itemId and (query.validatedRestore and personalRows
        or reach and usesNativeInput(reach.savedInputs, itemId, exactKey and keys)) then
        if self.packedReach == reach then self.packedReach = nil end
        query.reachRequest, query.reach = nil, nil
        if quest then query.validatedRestore = nil end
    end
    if ownedChange and query.savedPersonal then
        query.savedPersonal, query.restoredInputs = nil, nil
    end
    if marked then
        local restored = query.restoredInputs
        if restored then
            for id in pairs(changedQuests) do restored.quests[id] = nil end
            if itemId then
                for link in pairs(restored.native) do
                    if tonumber(link:match("item:(%d+)")) == itemId and (not exactKey or keys[rating:NormalizeLink(itemId, link)]) then
                        restored.native[link], restored.exactFacts[link] = nil, nil
                    end
                end
            end
        end
        query.repairing, query.validatedRestore = true, nil
        query.factRevision = query.factRevision + 1
        if query.done then
            query.done, query.awaitingPaint = nil, nil
            if not target or self:IsWorkspaceTargetActive(target) and self:IsWindowRequested() then
                if self:IsPreparationRequested() then query.start() end
            else self:ScheduleWorkspacePreparation() end
        end
        for _, frame in ipairs(self.activeRenderFrames or {}) do
            local row = frame.boundData
            if row and changed[row.slot] and row.guideFreshness and row.guideFreshness.stale and frame.gearAdvice then
                frame.subText:SetText("Updating")
            end
        end
        local tooltip = GameTooltip
        local advice = tooltip and tooltip.__bigBisGearAdvice
        local hovered = advice and advice.owner and advice.owner.detailData
        if hovered and hovered.guideFreshness and hovered.guideFreshness.stale and not query.refreshingHover then
            query.refreshingHover = true
            local job = rating:QueueWork(0, function()
                addon.Widgets:RefreshTooltipSection(tooltip)
            end, function() return tooltip:IsShown() and tooltip.__bigBisGearAdvice == advice end, nil, false,
                function() query.refreshingHover = nil end)
            rating:TagWork(job, "Guide tooltip refresh", "item facts changed", itemId)
        end
    end
    query.questRevision, query.catalogRevision = self.questRevision, query.context.catalog.observedVersion
    if quest and target then target.accessEvaluations = nil end
    local displayOnly = refreshOwnedDisplay and self.hasRenderedContent
    if (marked or quest or refreshSearch or displayOnly) and (not target or self:IsWorkspaceTargetActive(target)) then
        local reason = quest and "quest targets" or "item stats ready"
        if displayOnly then self:MarkBrowseDisplayChanged() end
        self:Invalidate({"availability", "details"}, reason)
        self:ScheduleRefresh(nil, reason)
    end
    return true
end

function UI:RefreshPackedRows(itemId, quest, exactKeys)
    local guide = self:MarkGuideFactsChanged(itemId, exactKeys, quest)
    local view = self:GetViewKey()
    if guide and view == "gearGuide" then return true end
    if quest and (view == "upgrades" or view == "bisList") then
        self:ScheduleRefresh(nil, "quest targets")
        return true
    end
    local model = self.pendingGuideModel or self.renderModel
    if not (model and model.packed and self.frame and self.frame:IsShown()) or model.endgame and not quest then return guide end
    local pending = {}
    for _, frame in ipairs(self.activeRenderFrames or {}) do
        local entry = frame.__bigBisBoundRenderEntry
        local data = entry and entry.data
        if data and ((itemId and data.item_id == itemId) or (quest and data.matched_access_option
            and data.matched_access_option.source_type == "quest")) then
            pending[#pending + 1] = {frame = frame, token = frame.bindToken, entry = entry}
        end
    end
    local details = self:IsInspectorVisible() and (quest or self.selectedItemId == itemId)
    if #pending == 0 and not details and not quest then return true end
    local function current() return self.renderModel == model and self.frame:IsShown() end
    local job = rating:QueueWork(1, function(checkpoint)
        for _, row in ipairs(pending) do
            checkpoint()
            if row.frame.bindToken == row.token and self:IsCurrentRenderFrame(row.frame) then
                local entry = row.entry
                self:CreateDataRow(row.frame:GetParent(), -entry.top, entry.data, entry.mode, row.frame, entry.rowHeight)
            end
        end
        if details and current() and self:IsInspectorVisible() then
            self:RefreshDetails(self.selectedItemId, self.selectedItemData, self.selectedItemMode)
        end
    end, current)
    rating:TagWork(job, "visible row updates", quest and "quest progress" or "item facts changed", itemId or #pending)
    if not model.endgame and quest and self.currentFilterPayload == model.guideFilters then
        self:RequestPackedReach(model.guideContext, model.guideFilters)
    end
    return true
end

local function newBucket()
    return {rows = {}, positions = {}, rewards = {}}
end

local function targetBucket(bucket, row, market)
    if not addon:IsGuideMarketRoute(row.matched_access_option, market) then return bucket end
    bucket.market = bucket.market or newBucket()
    return bucket.market
end

local function questAvailable(option)
    local source = option.source
    if source and source.type == "quest" and not source.repeatable then
        local id = source.quest_id or source.entity_id
        return not id or UI:GetAcquisitionQuestState(id) ~= "Completed"
    end
    return true
end

local function rewardKey(row, context)
    local base = context.catalog.items[tostring(row.item_id)]
    if base and base.has_random_stats then
        if row.name ~= base.name then row.targetRoll = row.name:sub(#base.name + 2) end
        local swap = row.targetVerdict and row.targetVerdict.swap
        swap = swap and (swap.forecast or swap)
        if swap and swap.purposes and #swap.purposes > 1 then return row.stat_identity end
        return tostring(row.item_id)
    end
    return row.stat_identity
end

local function visible(verdict, search)
    return verdict.kind == "upgrade" or verdict.kind == "utility" or verdict.kind == "reference"
        or (search or verdict.purposeImprovement) and verdict.kind == "situational"
end

local function guideSpecialty(row)
    local item = row.stat_rank.item
    for _, rule in ipairs(item and item.effect_rules or {}) do
        if rule.bonus_targets and (rule.bonus_multiplier or 0) > 1 then
            return "Bonus damage against " .. rule.bonus_targets
        end
    end
end

local function visitTargets(context, data, filters, search, player, owned, checkpoint, visit, progress, readOnly)
    local seen = {}
    -- The shipped page already applies slot, class, race, faction, level and phase.
    -- The live access check still handles finished quests and alternative routes.
    local matchFilters = filtered(filters) == true
    local matches = search and rating:GuideSearchPredicate(data.indices, search)
    local last = search and context.leveling and not data.core and addon.maxLevelingLevel or context.level
    local focused = search or matchFilters
    for level = context.level, last do
        local page = rating:GetGuideTargetPage(data, level, not focused and "candidates" or nil)
        if progress then progress.itemSlot, progress.itemsDone, progress.itemTotal = data.slot, 0, page and page.count end
        for index = 1, page and page.count or 0 do
            checkpoint()
            local ordinal = page.at(index)
            if not seen[ordinal] and (not matches or matches(ordinal)) then
                local row = addon:GetPackedGuideRow(context, data.slot, ordinal, filters, matchFilters, level)
                local access = row and row.acquisition_display
                if access and access.status == "ready" and access.source_match then
                    seen[ordinal] = true
                    checkpoint()
                    if readOnly then
                        row.targetVerdict = {kind = "reference", reference = true}
                        row.guideSpecialty = guideSpecialty(row)
                    else
                        row.targetVerdict = rating:GetGuideTargetVerdict(row, context, player, owned)
                    end
                    visit(row, level)
                end
            end
            if progress then progress.itemsDone = index end
        end
    end
    if progress then progress.itemTotal = nil end
end

local function comparisonValue(row)
    local verdict = row.targetVerdict
    local swap = verdict.swap and (verdict.swap.forecast or verdict.swap)
    return verdict.gain or swap and swap.delta or row.stat_rank.score or 0
end

-- Within the same activity and requirements, a weaker reward only earns a
-- separate trip if it opens earlier. Unknown gates stay with their named source.
local function selectTargets(bucket, focused, context, checkpoint, search)
    local trips, approaches, gates, bestGain, strongest = {}, {}, {}, nil, nil
    local bestScore = 0
    local purposeGains, purposeStrongest, allPurposeGains = {}, {}, {}
    for _, row in ipairs(bucket.rows) do
        checkpoint()
        local verdict, route = row.targetVerdict, row.matched_access_option
        local source = route and route.source or {}
        local state, ready
        if source.type == "quest" then state, ready = UI:GetAcquisitionQuestState(source.quest_id or source.entity_id) end
        row.immediate = verdict.owned and verdict.owned.state == "bag" or state == "In progress" and ready
        local gain = verdict.gain
        local purpose = verdict.purpose or "overall"
        row.targetPurpose = purpose
        row.purposeGains = nil
        local swap = verdict.swap and (verdict.swap.forecast or verdict.swap)
        if swap and swap.purposes and #swap.purposes > 1 then
            row.purposeGains = {}
            for _, evaluation in ipairs(swap.purposes) do
                local value = rating:ReliableGain(evaluation.result)
                if value then
                    row.purposeGains[evaluation.id] = value
                    allPurposeGains[evaluation.id] = math.max(allPurposeGains[evaluation.id] or 0, value)
                end
            end
        end
        if gain and (not purposeGains[purpose] or gain > purposeGains[purpose]) then
            purposeGains[purpose], purposeStrongest[purpose] = gain, row
        end
        bestScore = math.max(bestScore, row.stat_rank.score or 0)
        if gain and (not bestGain or gain > bestGain) then bestGain, strongest = gain, row end
        local gate = addon:GetLevelingSourceGate(row.acquisition_display)
        gates[row] = gate
        local method = route and route.source_type or ""
        local approach = method .. "/" .. purpose
        if gain and (not approaches[approach] or gain > approaches[approach].targetVerdict.gain) then approaches[approach] = row end
        row.guideSpecialty = guideSpecialty(row)
        local specific = not gate or next(route and route.requirements or {}) or next(source.dependencies or {})
        local trip = table.concat({addon:GetActivityGroup(row) or "", method,
            route and route.cost_summary or "", table.concat(route and route.reputations or {}, ","),
            specific and (source.entity_name or row.name) or "", row.guideSpecialty or verdict.purpose or verdict.kind}, "\031")
        local group = trips[trip] or {}
        trips[trip], group[#group + 1] = group, row
    end
    local choices, superseded = {}, {}
    for _, group in pairs(trips) do
        local ordered = rating:SortInWork(group, function(a, b)
            local left, right = gates[a] or 0, gates[b] or 0
            if left ~= right then return left < right end
            left, right = comparisonValue(a), comparisonValue(b)
            if left ~= right then return left > right end
            return a.stat_identity < b.stat_identity
        end, checkpoint)
        local best
        for _, row in ipairs(ordered) do
            checkpoint()
            local dominated
            if row.purposeGains and next(row.purposeGains) then
                for _, other in ipairs(ordered) do
                    if other ~= row and (gates[other] or 0) <= (gates[row] or 0) then
                        local covers, strict = true, false
                        for id, value in pairs(row.purposeGains) do
                            local alternative = other.purposeGains and other.purposeGains[id] or 0
                            covers, strict = covers and alternative >= value, strict or alternative > value
                        end
                        if covers and (strict or other.stat_identity < row.stat_identity) then dominated = other; break end
                    end
                end
                if dominated then superseded[row] = dominated else choices[row] = true end
            elseif not best or comparisonValue(row) > comparisonValue(best) then
                choices[row], best = true, row
            else superseded[row] = best end
        end
    end
    local rows, positions, rewards = {}, {}, {}
    for _, row in ipairs(bucket.rows) do
        checkpoint()
        local verdict = row.targetVerdict
        local method = (row.matched_access_option or {}).source_type
        local purpose = row.targetPurpose
        local leader = purposeStrongest[purpose] or strongest
        local competitive = (row.stat_rank.score or 0) >= bestScore * 0.85 or verdict.gain and verdict.gain >= (purposeGains[purpose] or 0) * 0.85
        local earlier = leader and gates[leader] and gates[row] and gates[row] < gates[leader]
        local practical = row == approaches[(method or "") .. "/" .. purpose] or earlier or competitive and verdict.meaningful
        local gain = verdict.gain and rating:RoundedGain(verdict.gain) > 0 and practical
        for id, value in pairs(row.purposeGains or {}) do
            if rating:RoundedGain(value) > 0 and (focused or value >= (allPurposeGains[id] or 0) * .85) then gain = true end
        end
        local namedUse = row.guideSpecialty and verdict.kind == "upgrade"
            or verdict.kind == "utility" and (verdict.note or verdict.purpose)
            or (search or verdict.purposeImprovement) and verdict.kind == "situational"
        local waiting = verdict.kind == "loading" or verdict.kind == "unavailable"
        if row.immediate or choices[row] and (gain or namedUse or verdict.reference and competitive or waiting and (focused or competitive)) then
            rows[#rows + 1] = row
            positions[row.stat_identity], rewards[rewardKey(row, context)] = #rows, #rows
        elseif verdict.gain then
            bucket.exclusions = bucket.exclusions or {}
            local alternative = superseded[row] or strongest
            bucket.exclusions[row.stat_identity] = rating:RoundedGain(verdict.gain) == 0 and "The gain is too small to pursue."
                or superseded[row] and comparisonValue(alternative) == comparisonValue(row) and ("Same gain from this activity · " .. alternative.name)
                or alternative and ("Stronger target · " .. alternative.name) or "A stronger reward comes from this activity."
        end
    end
    bucket.rows, bucket.positions, bucket.rewards = rows, positions, rewards
end

local function better(row, old)
    if not old then return true end
    local a, b = row.targetVerdict.gain, old.targetVerdict.gain
    if a ~= b then return a ~= nil and (b == nil or a > b) end
    local first = row.targetVerdict.swap
    local second = old.targetVerdict.swap
    local left = first and (first.forecast or first).delta
    local right = second and (second.forecast or second).delta
    if left and right and left ~= right then return left > right end
    return (row.stat_rank.rank or math.huge) < (old.stat_rank.rank or math.huge)
end

local function keep(bucket, row, key)
    local index = bucket.rewards[key]
    if index then
        if better(row, bucket.rows[index]) then
            bucket.positions[bucket.rows[index].stat_identity] = nil
            bucket.rows[index], bucket.positions[row.stat_identity] = row, index
        end
    else
        append(bucket, row)
        bucket.rewards[key] = #bucket.rows
    end
end

local function activityEntry(activities, name)
    if name == "Deadmines" then name = "The Deadmines" end
    local dest = activities.byName[name]
    if not dest then
        dest = newBucket()
        dest.name, dest.items, dest.itemCount, dest.upcoming = name, {}, 0, {}
        activities.byName[name] = dest
        activities.ordered[#activities.ordered + 1] = dest
    end
    return dest
end

local function activityLoot(dest, key)
    if not dest.items[key] then dest.items[key], dest.itemCount = true, dest.itemCount + 1 end
end

local function summarizeActivities(activities, playerLevel, spec, checkpoint)
    local batch = {totals = {}, playerLevel = playerLevel, spec = spec}
    local kept = {}
    for _, dest in ipairs(activities.ordered) do
        if #dest.rows > 0 or dest.comparisonDetail then
            kept[#kept + 1] = dest
            local total = {upgrades = 0, bestGain = 0, situational = 0, comparisonDetail = dest.comparisonDetail}
            for _, row in ipairs(dest.rows) do
                if checkpoint then checkpoint() end
                local verdict = row.targetVerdict or {}
                local gain = verdict.gain
                if gain then
                    total.upgrades = total.upgrades + 1
                    UI:AddActivityPurposeGain(total, row, gain, verdict.purpose)
                elseif verdict.kind == "utility" or verdict.kind == "situational" then
                    total.situational = total.situational + 1
                end
            end
            total.unconfirmed = total.upgrades == 0
            batch.totals[dest] = total
        else activities.byName[dest.name] = nil end
    end
    activities.ordered, activities.batch = kept, batch
    return activities
end

local function finishActivities(query, player, context, checkpoint)
    local activities = {ordered = {}, byName = {}, context = context, targets = true, reference = query.reference}
    for _, slot in ipairs(addon.slotOrder) do
        local bucket = query.slots[slot]
        for _, part in ipairs(bucket and bucket.activities and bucket.activities.ordered or {}) do
            local dest = activityEntry(activities, part.name)
            for _, row in ipairs(part.rows) do
                checkpoint()
                local key = rewardKey(row, context)
                activityLoot(dest, key)
                keep(dest, row, key)
            end
            dest.comparisonDetail = dest.comparisonDetail or part.comparisonDetail
        end
    end
    return summarizeActivities(activities, player and player.level, context.spec, checkpoint)
end

local function targetSort(ui, rows, state, checkpoint, target)
    local sort, direction = state.sort, state.sortDirection
    return rating:SortInWork(rows, function(a, b)
        local levelA, levelB = a.guide_route_level or math.huge, b.guide_route_level or math.huge
        if levelA ~= levelB then return levelA < levelB end
        if sort == "best_upgrade" then
            local leftAdvice, rightAdvice = a.targetVerdict or {}, b.targetVerdict or {}
            local left, right = leftAdvice.gain, rightAdvice.gain
            if (left == nil) ~= (right == nil) then return left ~= nil end
            local ap, bp = leftAdvice.purpose or "", rightAdvice.purpose or ""
            if ap ~= bp then return ap < bp end
            if left ~= right then
                if not left or not right then return left ~= nil end
                if direction == "asc" then return left < right end
                return left > right
            end
        elseif sort and sort ~= "priority" and sort ~= "stat_rank" then
            local left, right = ui:GetDisplaySortValue(a, sort, "leveling", target), ui:GetDisplaySortValue(b, sort, "leveling", target)
            if left ~= right then
                if direction == "desc" then return left > right end
                return left < right
            end
        end
        local left = a.stat_rank and a.stat_rank.rank or math.huge
        local right = b.stat_rank and b.stat_rank.rank or math.huge
        if left ~= right then
            if (sort == "priority" or sort == "stat_rank") and direction == "desc" then return left > right end
            return left < right
        end
        if a.name ~= b.name then return a.name < b.name end
        return a.stat_identity < b.stat_identity
    end, checkpoint)
end

function UI:FindBestGearGuideTarget(context, slots, player, owned, checkpoint, publishedPicks)
    local packed = rating:GetPackedGuide(context)
    if not packed then return end
    local filters = {
        _guideTarget = true, _guideMarket = addon:GetGuideMarket(context.faction), _questAvailable = questAvailable,
        class = context.class, race = context.race, faction = context.faction, level = context.level,
        _leveling = context.leveling, hideIgnored = true, ignoredItems = addon:GetCharacterDB().ignoredItems,
    }
    local query = self.lastUnfilteredGuide
    if query and (query.context.key ~= context.key or query.owned ~= owned or query.questRevision ~= self.questRevision
        or query.catalogRevision ~= context.catalog.observedVersion) then query = nil end
    local best
    local function consider(row)
        local verdict, route = row.targetVerdict, row.acquisition_display
        if verdict.kind == "upgrade" and (not verdict.level or verdict.level <= player.level)
            and route and route.status == "ready" and route.source_match and better(row, best) then best = row end
    end
    for _, slot in ipairs(slots) do
        local bucket = query and query.slots[slot]
        if bucket and bucket.guideFreshness and bucket.guideFreshness.stale then bucket = nil end
        if not bucket and publishedPicks and packed[slot] then
            local data = packed[slot]
            local page = rating:GetGuideTargetPage(data, context.level, "picks")
            for i = 1, page and page.count or 0 do
                checkpoint()
                local row = addon:GetPackedGuideRow(context, slot, page.at(i), filters, false, context.level)
                local route = row and row.acquisition_display
                if route and route.status == "ready" and route.source_match then
                    row.targetVerdict = rating:GetGuideTargetVerdict(row, context, player, owned)
                    consider(row)
                    if best then break end
                end
            end
        end
        if not bucket and not publishedPicks and packed[slot] then
            bucket = newBucket()
            visitTargets(context, packed[slot], filters, nil, player, owned, checkpoint, function(row)
                if visible(row.targetVerdict) then keep(targetBucket(bucket, row, filters._guideMarket), row, rewardKey(row, context)) end
            end)
            selectTargets(bucket, false, context, checkpoint)
            if bucket.market then selectTargets(bucket.market, false, context, checkpoint) end
        end
        if bucket then
            for _, row in ipairs(bucket.rows) do checkpoint(); consider(row) end
            for _, row in ipairs(bucket.market and bucket.market.rows or {}) do checkpoint(); consider(row) end
        end
    end
    return best
end

local function exactLookup(context, slot, ordinal, key, search, filters, player, owned, wornLink, readOnly)
    local id = tonumber(search:match("item:(%d+)"))
    local native = id and rating:GetTooltipItem(id, search)
    local item = native and native.facts or context.catalog.items[key]
    if not item then return end
    local lookup = {class = context.class, level = context.level, race = context.race, faction = context.faction, _leveling = true}
    for _, field in ipairs({"sourceType", "sourceTypes", "zone", "zones", "vendor", "vendors", "cost", "costs", "reputation", "reputations"}) do
        lookup[field] = filters[field]
    end
    local row = ordinal and addon:GetPackedGuideRow(context, slot, ordinal, lookup, false, context.level)
    if not row then
        row = {item_id = item.id, variant_id = item.variant_id, item_link = item.variant_link, name = item.name,
            class = context.class, spec = context.spec, slot = slot, stat_identity = key, leveling = true,
            guide_route_level = math.max(context.level, item.level or 0),
            stat_rank = rating:GetPackedGuideEntry(context, slot, key, context.level) or
                {item = item, slot = slot, spec = context.spec, level = context.level, phase = "LEVELING",
                status = item.has_random_stats and "unavailable" or "incompatible"}}
        row.acquisition_display = addon:GetRowAcquisitionDisplay(row, lookup, "LEVELING", true, true)
        row.matched_access_option = row.acquisition_display.option
    end
    if wornLink or id then row.item_link = wornLink or search end
    row.exactLookup = true
    row.targetVerdict = readOnly and {kind = "reference", reference = true}
        or rating:GetGuideTargetVerdict(row, context, player, owned)
    lookup._guideTarget, lookup._guideMarket = true, filters._guideMarket
    lookup.level = row.guide_route_level or context.level
    local display = addon:GetRowAcquisitionDisplay(row, lookup, "LEVELING", true, true)
    local later, hasTarget
    if not display.option then
        local levels, options = addon:GetGuideRouteTransitions(item.id)
        for _, option in ipairs(options or {}) do
            if addon:IsGuideTargetRoute(option) or addon:IsGuideMarketRoute(option, filters._guideMarket or false) then
                hasTarget = true; break
            end
        end
        if hasTarget then
            for _, at in ipairs(levels) do
                if at > lookup.level then
                    lookup.level = at
                    display = addon:GetRowAcquisitionDisplay(row, lookup, "LEVELING", true, true)
                    if display.option then later = at; break end
                end
            end
        end
    end
    if display.option then row.acquisition_display, row.matched_access_option = display, display.option end
    lookup.level, lookup._questAvailable = context.level, filters._questAvailable
    local route = addon:GetMatchingRowAccessOption(row, lookup, "LEVELING", false, true)
    if item.has_random_stats then row.lookupReason = "Look up the exact roll to compare its stats."
    elseif not route then
        local option = row.matched_access_option
        local source = option and option.source
        row.lookupReason = source and source.type == "quest" and not questAvailable(option)
                and ("Quest already completed · " .. (source.entity_name or row.name))
            or later and ((source and source.type == "quest" and "Quest available at Level " or "Available at Level ") .. later)
            or not hasTarget and option and option.source_type == "trade" and "Only known source · Trade or Auction House"
            or option and option.source_type == "world_drop" and "World drop · No known farming spot"
            or row.guide_route_level > context.level and ("Available at Level " .. row.guide_route_level)
            or row.stat_rank.status == "incompatible" and "No ranking for this spec at this level" or "No available farming route at this level"
    elseif row.targetVerdict.kind == "hidden" and (row.targetVerdict.swap or {}).status ~= "best_owned" then
        row.lookupReason = "Gear you own is as good or better."
    else
        local last = UI.lastGuideSelection
        local bucket = last and last.context.key == context.key and last.owned == owned and last.questRevision == UI.questRevision and last.slots[slot]
        local excluded = bucket and bucket.exclusions and bucket.exclusions[key]
        if row.targetVerdict.gain and rating:RoundedGain(row.targetVerdict.gain) == 0
            and not (row.targetVerdict.owned and row.targetVerdict.owned.state == "bag") then
            row.lookupReason = "The gain is too small to make a trip for this item."
        elseif excluded then row.lookupReason = excluded
        elseif row.targetVerdict.swap and row.targetVerdict.swap.status == "best_owned" then row.lookupReason = "Already one of your best owned items."
        elseif bucket and not bucket.positions[key] and not (bucket.market and bucket.market.positions[key]) then
            local best = bucket.rows[1]
            row.lookupReason = best and ("Another target for this slot · " .. best.name) or "No personal upgrade confirmed."
        elseif not bucket and row.targetVerdict.kind == "upgrade" and not row.targetVerdict.meaningful then
            row.lookupReason = "Small gain · Worth checking if you can claim it now."
        end
    end
    return row
end

-- The core archive already restricts each pick to its spec, race and level.
-- A reviewed, unrestricted normal-dungeon drop needs only its published access level.
local function coreDropHint(context, item)
    if not context.leveling or not item.level or item.level > context.level then return end
    local record = addon:GetItemData(item.id)
    local route = record and record.primary_source
    if not route or route.type ~= "drop" or route.content_type ~= "dungeon" or route.confidence ~= "reviewed"
        or route.available_from_phase ~= "PR" or route.available_until_phase or route.side ~= "Both"
        or not route.entity_name or not route.zone or next(record.requirements or {}) or next(route.requirements or {})
        or next(route.dependencies or {}) then return end
    for key, value in pairs(route.eligibility or {}) do
        if key == "min_level" then
            if value > context.level then return end
        elseif key ~= "basis" then return end
    end
    local eligibility = BigBiSListData.item_eligibility
    local gate = eligibility and (eligibility[item.id] or eligibility[tostring(item.id)])
    if gate and ((gate.min_level or 0) > context.level or next(gate.races or {}) or next(gate.classes or {})) then return end
    return {route.zone, "drop", route.entity_name, route.zone, 0, "", 0, "", route.entity_type or ""}
end

local routeVerbs = {drop = "Drops from ", quest = "Quest reward · ", vendor = "Buy from ", pvp = "Buy from ", token_turnin = "Turn in to "}

local function previewRows(context, packed, filters, activity, checkpoint, limit)
    local slots, count = {}, 0
    local destinations = activity and {ordered = {}, byName = {}, context = context, targets = true, pending = true}
    local match = filtered(filters) == true
    local function available(hint)
        return (hint[6] == "" or hint[6] == filters._guideMarket)
            and (not filters._questAvailable or hint[5] == 0 or hint[7] == 1 or UI:GetAcquisitionQuestState(hint[5]) ~= "Completed")
    end
    for _, slot in ipairs(addon.slotOrder) do
        local data = slotSelected(filters, slot) and packed[slot]
        local page = data and rating:GetGuideTargetPage(data, context.level, "picks")
        for i = 1, page and page.count or 0 do
            if checkpoint then checkpoint() end
            local ordinal = page.at(i)
            local key = data.indices.keys[ordinal]
            local item = context.catalog.items[key]
            local row
            if match then
                row = addon:GetPackedGuideRow(context, slot, ordinal, filters, true, context.level)
            elseif item then
                local hint = page.route and page.route(i, available) or data.core and coreDropHint(context, item)
                if hint or not page.route then
                    row = {item_id = item.id, item_link = item.variant_link, variant_id = item.variant_id, name = item.name,
                        quality = item.quality, slot = slot, class = context.class, spec = context.spec, phase = context.phase,
                        leveling = context.leveling, stat_identity = key, guide_route_level = context.level, guide_available_now = true,
                        stat_rank = {item = item, level = context.level, slot = slot, spec = context.spec, phase = context.phase}}
                    if hint then
                        local source = {type = hint[2], entity_name = hint[3], zone = hint[4], quest_id = hint[5] ~= 0 and hint[5],
                            profession = hint[8] ~= "" and hint[8], entity_type = hint[9]}
                        local option = {source = source, source_type = hint[2], zone = hint[4], is_primary = true}
                        local action = routeVerbs[source.type]
                        if source.type == "drop" and (source.entity_type == "gameobject" or source.entity_type == "object") then action = "Loot " end
                        row.previewActivity, row.previewMarket = hint[1], hint[6] ~= ""
                        row.previewNext = row.previewMarket and "Check Auction House" or action and action .. hint[3]
                            or source.type == "crafted" and ("Craft · " .. (source.profession or hint[3])) or hint[3]
                        row.acquisition_display = {option = option, status = "ready", available = true,
                            source_match = {activity_zone = hint[1]}, activity_zone = hint[1], source_label = row.previewNext,
                            location_label = hint[1], source_summary = hint[3]}
                    else
                        row.acquisition_display = addon:GetRowAcquisitionDisplay(row, filters, context.phase, false, true)
                    end
                    row.matched_access_option = row.acquisition_display.option
                end
            end
            if row and row.acquisition_display.status == "ready" and row.acquisition_display.source_match then
                row.guidePreview, row.guideOrdinal = context, ordinal
                row.guideFilters = filters
                row.targetVerdict = {kind = "reference", reference = true}
                local bucket = slots[slot] or newBucket()
                slots[slot] = bucket
                local market = row.previewMarket or not row.previewActivity and addon:IsGuideMarketRoute(row.matched_access_option, filters._guideMarket)
                if market then bucket.market = bucket.market or newBucket(); bucket = bucket.market end
                local identity = rewardKey(row, context)
                keep(bucket, row, identity)
                count = count + 1
                if limit and count >= limit then return slots end
                if destinations and not market then
                    local dest = activityEntry(destinations, row.previewActivity or addon:GetActivityGroup(row))
                    activityLoot(dest, identity)
                    keep(dest, row, identity)
                end
            end
        end
    end
    return slots, destinations
end

-- Resume the same preview when a refresh has already used its frame budget.
local function stepPreview(request, deadline, build)
    if not request.previewThread then
        request.previewThread = coroutine.create(function(stopAt)
            local function checkpoint()
                if stopAt and debugprofilestop() >= stopAt then stopAt = coroutine.yield() end
            end
            return build(checkpoint)
        end)
    end
    local ok, result, activities = coroutine.resume(request.previewThread, deadline)
    if not ok then
        request.previewThread = nil
        error(result, 0)
    end
    if result then request.previewThread = nil end
    return result, activities
end

-- Show routed Pre-Raid reference picks while the unchanged personal queries finish.
-- A preview never claims a gain before the comparison has actually run.
local function searchIdentity(text)
    local link = text:match("(item:%d+[^|%s]*)")
    return link and tonumber(link:match("item:(%d+)")) or tonumber(text:match("^(%d+)$")), link
end

local function catalogRows(context, search, checkpoint)
    local catalog = context.catalog
    local id, link = searchIdentity(search)
    local lower = search:lower()
    local rows, included = {}, {}
    local discovery = BigBiSListData.runtime_indexes.discovery or {}
    local function discover(key, record)
        if not record or included[key] then return end
        local number = tonumber(key:match("^%d+"))
        rows[#rows + 1] = {class = context.class, spec = context.spec, item_id = number,
            stat_identity = key, name = record[1], slot = record[2], quality = record[3],
            item_link = link or record[5] or ("item:" .. key), catalogOnly = true, discoveryOnly = true,
            discoveryPending = record[4], discoveryRoute = record[6],
            acquisition_display = {source_label = record[6] or "Unconfirmed acquisition"}}
        included[key] = true
    end
    local function add(key, exactLink)
        local item = catalog.items[key]
        if item and item.name and item.slot then
            local metadata = addon:GetItemData(item.id)
            local row = {class = context.class, spec = context.spec, item_id = item.id, slot = item.slot,
                name = item.name, item_link = exactLink or item.variant_link or ("item:" .. item.id),
                stat_identity = item.key, variant_id = item.variant_id, catalogOnly = true,
                required_level = item.level, leveling = context.leveling or nil,
                binding = metadata and metadata.binding, boe = metadata and metadata.boe,
                quality = metadata and metadata.quality}
            local scope = {race = context.race, faction = context.faction, class = context.class,
                level = math.max(context.level, item.level or 0), _leveling = context.leveling}
            row.acquisition_display = addon:GetRowAcquisitionDisplay(row, scope, context.phase, true)
            row.matched_access_option = row.acquisition_display.option
            included[key] = true
            local record = discovery[key]
            if record then
                row.discoveryPending, row.discoveryRoute = record[4], record[6]
                local tier = BigBiSListData.runtime_indexes.raid
                local facts = UI:AcquisitionLines(tier, key)
                if facts then row.discoveryRoute = table.concat(facts, "\n") end
            end
            rows[#rows + 1] = row
        end
    end
    if id then
        local key
        if link then key = rating:NormalizeLink(id, link) else key = tostring(id) end
        if key then
            add(key, link)
            discover(key, discovery[key])
        end
        if not link then
            local prefix = tostring(id) .. ":"
            for variant, record in pairs(discovery) do
                checkpoint()
                if variant:sub(1, #prefix) == prefix then discover(variant, record) end
            end
        end
        return rows
    end
    local fields, nameIndex, rolls = catalog.data.item_fields, nil, {}
    for index, field in ipairs(fields) do if field == "name" then nameIndex = index; break end end
    for suffix, template in pairs(catalog.data.roll_templates or {}) do
        local ending = " " .. template[1]:lower()
        if #lower > #ending and lower:sub(-#ending) == ending then
            rolls[#rolls + 1] = {suffix = suffix, name = lower:sub(1, -#ending - 1)}
        end
    end
    if nameIndex then
        for key, item in pairs(catalog.data.items) do
            checkpoint()
            local name = item[nameIndex]:lower()
            if name:find(lower, 1, true) then add(key) end
            for _, roll in ipairs(rolls) do
                if name:find(roll.name, 1, true) then add(key .. ":0:0:0:1:" .. roll.suffix) end
            end
        end
    end
    for key, record in pairs(discovery) do
        checkpoint()
        if record[1]:lower():find(lower, 1, true) then discover(key, record) end
    end
    return rating:SortInWork(rows, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.stat_identity < b.stat_identity
    end, checkpoint)
end

local function authoredVariants(row, context, filters)
    local variants = {row}
    for _, claim in ipairs(row.published_claims or {}) do
        if claim ~= row.published_pick then
            local alternate = {}
            for key, value in pairs(row) do alternate[key] = value end
            alternate.published_pick, alternate.item_link = claim, claim.link
            if row.gearEffectCondition and not rating:SameExactItemLink(row.item_id, row.item_link, claim.link) then
                alternate.gearEffectCondition, alternate.gearEffectDetail = nil, nil
            end
            alternate.rank, alternate.rank_group, alternate.rank_label = claim.order, claim.rank_group, claim.grade
            alternate.faction, alternate.guide_bis = claim.faction, claim.rank_group == "bis"
            alternate.source_note = claim.family
            alternate.source_url = BigBiSListData.published_gear.sources[claim.source].url
            local display = addon:GetRowAcquisitionDisplay(alternate, filters, context.phase, false, claim)
            if not display.option then display.source_label = "Unverified acquisition" end
            alternate.acquisition_display, alternate.matched_access_option = display, display.option
            variants[#variants + 1] = alternate
        end
    end
    return variants
end

function UI:GetBrowseSearchRows(target, context, search)
    local previous = target.search
    if previous and previous.text == search then return previous.rows, previous.exact end
    if previous and previous.job then previous.job:Cancel("search changed") end
    target.search = nil
    if search == "" then return end
    local id, link = searchIdentity(search)
    local request = {text = search, items = {}, waitingFor = {}, exactLookup = id ~= nil}
    local savedViews = rating:HasSavedViews()
    local priority = target.mode == "leveling" and request.exactLookup and savedViews and not self.hasRenderedContent and -1 or 1
    target.search = request
    local function current()
        local filters = self.currentWorkspaceTarget == target and self.currentFilterPayload or self:GetFilters(target.tab)
        return self:IsWorkspaceTargetActive(target) and self:IsWindowRequested() and target.search == request
            and filters.search == search
    end
    local function build(checkpoint)
        local key = self:PreparedViewKey("bis-list-search", target.selection, target.phase, target.level, target.filters,
            target.owned, search, target)
        local facts = id and rating:GetPublishedFacts(link and rating:NormalizeLink(id, link) or tostring(id))
        local group = facts and rating:GetComparisonGroup(facts)
        request.group = group
        local options = id and {current = current, usesObservation = function(_, item)
            return item.id == id or target.owned[item.id] or group and rating:GetComparisonGroup(item) == group
        end}
        local restored = rating:GetSavedPreparedPage(target.owned, key, checkpoint, options,
            {kind = "bis-list-search", id = id, link = link, group = group})
        if restored and type(restored.rows) == "table" and type(restored.exact) == "table" then
            for _, rows in ipairs({restored.rows, restored.exact}) do
                for _, row in ipairs(rows) do checkpoint(); request.items[row.item_id] = true end
            end
            request.validatedRestore = true
            return restored
        end
        if request.job and request.job.priority < 0 then
            request.job.priority = 1
            coroutine.yield()
        end
        local inputs = rating:GetSavedInputs()
        local rows = catalogRows(context, search, checkpoint)
        for _, row in ipairs(rows) do checkpoint(); request.items[row.item_id] = true end
        local exact = {}
        if context.leveling then
            local packed = rating:GetPackedGuide(context)
            local text = link or id and ("item:" .. id) or search
            local player = addon:GetTooltipPlayerContext()
            local scope = {race = context.race, faction = context.faction, _guideMarket = addon:GetGuideMarket(context.faction),
                _questAvailable = player and player.class == context.class and questAvailable or nil}
            local seen = {}
            local function add(slot, ordinal, key, query, worn)
                if not key or seen[key] then return end
                seen[key] = true
                local row = exactLookup(context, slot, ordinal, key, query, scope, player, target.owned, worn, true)
                if row then
                    exact[#exact + 1] = row
                    request.items[row.item_id] = true
                    for itemId in pairs(row.targetVerdict and row.targetVerdict.pending or {}) do request.waitingFor[itemId] = true end
                end
            end
            for _, slot in ipairs(addon.slotOrder) do
                checkpoint()
                local data = packed and packed[slot]
                if data then
                    local ordinal, key, worn = rating:FindGuideItem(context, data.indices, text, target.owned, slot)
                    local item = key and context.catalog.items[key]
                    if ordinal or item and (item.slot == slot or item.slot == "One Hand" and slot == "Main Hand") then
                        add(slot, ordinal, key, text, worn)
                    end
                end
            end
            if not id and #rows <= 32 then
                for _, candidate in ipairs(rows) do
                    checkpoint()
                    local slot = candidate.slot == "One Hand" and "Main Hand" or candidate.slot
                    local data = packed and packed[slot]
                    local ordinal = data and data.indices.lookup[candidate.stat_identity]
                    if data and candidate.required_level and candidate.required_level > context.level then
                        add(slot, ordinal, candidate.stat_identity, candidate.name)
                    end
                end
            end
            if not id and #rows == 0 and #search >= 3 then
                scope.search, scope._guideTarget = search, true
                for _, slot in ipairs(addon.slotOrder) do
                    checkpoint()
                    local data = packed and packed[slot]
                    if data then
                        visitTargets(context, data, scope, search, player, target.owned, checkpoint, function(row)
                            local key = row.stat_identity
                            if not seen[key] and visible(row.targetVerdict, search) then
                                exact[#exact + 1], seen[key] = row, true
                                request.items[row.item_id] = true
                            end
                            for id in pairs(row.targetVerdict.pending or {}) do request.waitingFor[id] = true end
                        end, nil, true)
                    end
                end
            end
        end
        self:QueueStatLoads(request.waitingFor)
        local result = {rows = rows, exact = exact}
        if key and not next(request.waitingFor) and self:CanPublishOwned(target.owned) then
            rating:QueuePreparedPage(target.owned, key, result, inputs, current)
        end
        return result
    end
    request.job = rating:TagWork(rating:QueueWork(priority, build, current, function(result)
        request.rows, request.exact = result.rows, result.exact
        if self.currentWorkspaceTarget ~= target or not self.currentFilterPayload or self.framePreparing then return end
        if request.validatedRestore and request.exactLookup and #result.exact > 0 and target.mode == "leveling"
            and not self.hasRenderedContent and not (InCombatLockdown and InCombatLockdown())
            and rating:GetFrameSpent() < rating:GetFrameBudget() then
            self:RenderLevelingTab()
        else
            self:ScheduleBrowseDisplay("catalog search ready")
        end
    end, false, function(job)
        request.job = nil
        if job.state == "cancelled" and target.search == request then target.search = nil end
        if job.state == "failed" then
            request.error = job.error
            self:ReportGearWorkFailure(job.error)
            if self.currentWorkspaceTarget == target and target.search == request then
                self:ScheduleBrowseDisplay("catalog search failed")
            end
        end
    end), "equipment catalog search", "search changed", target.mode)
    request.job.workspaceTarget = target
    request.job.restoringView = savedViews
end

local function includeCatalogResults(rows, catalog, exact)
    local seen = {}
    for _, row in ipairs(rows) do seen[row.stat_identity or row.variant_id or tostring(row.item_id)] = true end
    for _, source in ipairs({exact or {}, catalog or {}}) do
        for _, row in ipairs(source) do
            if not seen[row.stat_identity] then
                rows[#rows + 1], seen[row.stat_identity] = row, true
            end
        end
    end
    return rows
end

local function endgameRows(buckets, checkpoint)
    local rows, visited, gains, waiting, items = {}, {}, {}, {}, {}
    for _, slot in ipairs(addon.slotOrder) do
        local bucket = buckets[slot]
        if bucket then
            visited[slot] = true
            for _, row in ipairs(bucket.rows) do
                if checkpoint then checkpoint() end
                rows[#rows + 1] = row
            end
            for key, gain in pairs(bucket.gains) do gains[key] = gain end
            for id in pairs(bucket.waiting) do waiting[id] = true end
            for id in pairs(bucket.items) do
                items[id] = items[id] or {}
                items[id][slot] = true
            end
        end
    end
    return {rows = rows, visited = visited, gains = gains}, items, waiting
end

local function restoredShortlistGaps(page, record, checkpoint)
    local missing = {}
    if page.shortlistRows then return missing end
    local viewport = type(record.viewport) == "table" and record.viewport
    local rows = viewport or (page.readPreparedField and page:readPreparedField("rows", checkpoint) or page.rows)
    local checked = 0
    for _, row in pairs(rows or {}) do
        if checked % 16 == 0 then checkpoint() end
        checked = checked + 1
        -- Compact pages store both phase rows and planner actions. A phase
        -- row always has a shortlist rank, including authored alternatives.
        if type(row) == "table" and (not viewport or row.savedPhasePaint)
            and row.slot and type(row.slotRank) ~= "number" then
            missing[row.slot] = true
        end
    end
    return missing
end

function UI:IsForeverBisCandidate(row, faction)
    local published = BigBiSListData.published_gear
    local reviewed = published and published.variant_reviews and published.variant_reviews[tostring(row.item_id)]
    if not reviewed then return true end
    if reviewed.catalog_only and not row.published_pick then return false end
    local side = reviewed.faction
    return not side or side == "Both" or not faction or faction == "all" or side == faction
end

function UI:IsDungeonView()
    local selection = self:GetSelection()
    return addon.isForever and selection.tab == "By Slot" and selection.phase == "PR" and not self:IsLevelingMode()
        and self:GetViewState().groupBy == "dungeons"
end

function UI:GetDungeonFocus()
    local selection, focus = self:GetSelection(), self.dungeonFocus
    if focus and focus.class == selection.class and focus.spec == selection.spec then return focus.name end
end

function UI:SetDungeonFocus(name)
    self:BeginNavigationChange("activity-overview")
    local selection = self:GetSelection()
    self.dungeonFocus = name and {class = selection.class, spec = selection.spec, name = name} or nil
    self:RefreshListChoice("dungeon navigation", "presentation")
end

local function sameFaction(claim, faction)
    return not claim.faction or claim.faction == "Both" or faction == claim.faction
end

local function exactOwnedItem(copy)
    local key = copy.item_link and rating:NormalizeLink(copy.item_id, copy.item_link)
    local base = rating:GetPublishedFacts(tostring(copy.item_id))
    if not key and base and not base.has_random_stats then key = tostring(copy.item_id) end
    local item = key and rating:GetPublishedFacts(key) or base
    if item and item.has_random_stats then return nil, item end
    if not item then
        local metadata = addon:GetItemData(copy.item_id)
        if metadata and metadata.inventory_slot then item = {id = copy.item_id, slot = metadata.inventory_slot} end
        key = nil
    end
    return key, item
end

local function setPiecesFit(claim, slot, ownedItems)
    if not claim.condition then return true end
    for _, advice in ipairs(claim.advice or {}) do
        if advice.set_pieces and advice.set_counts then
            local members, places, count = {}, {[slot] = true}, 1
            for _, id in ipairs(advice.set_pieces) do members[id] = true end
            if not members[claim.item] then return end
            for _, copy in ipairs(ownedItems) do
                local item = copy.item
                if copy.key and item and members[item.id] and not places[item.slot] then
                    places[item.slot], count = true, count + 1
                end
            end
            for _, pieces in ipairs(advice.set_counts) do if count >= pieces then return true end end
        end
    end
end

local function dungeonOwnership(owned)
    local items, equipped, seen = {}, {}, {}
    local function append(copy, position)
        if copy.guid and seen[copy.guid] then return end
        if copy.guid then seen[copy.guid] = true end
        local key, item = exactOwnedItem(copy)
        local value = {key = key, item = item, position = position}
        items[#items + 1] = value
        if position then equipped[position] = value end
    end
    for position, copy in pairs(owned and owned.equippedSlots or {}) do append(copy, position) end
    for _, copy in ipairs(owned and owned.gearCopies or {}) do
        if copy.state == "bag" or copy.state == "bank" then append(copy) end
    end
    return items, equipped
end

local function dungeonRanks(context, items)
    local results = {}
    for slot, claims in pairs(addon:GetPublishedGear(context.class, context.spec, "PR") or {}) do
        local byIdentity, byClaim, index = {}, {}, 0
        results[slot] = {byIdentity = byIdentity, byClaim = byClaim}
        for _, claim in ipairs(claims) do
            if (claim.kind == "ranked" or claim.kind == "alternative") and sameFaction(claim, context.faction) then
                index = index + 1
                if setPiecesFit(claim, slot, items) then
                    byClaim[claim.id] = index
                    byIdentity[claim.identity] = byIdentity[claim.identity] or index
                end
            end
        end
    end
    return results
end

local function dungeonSlotInventory(context, slot, owned, items, ranks)
    local positions = {}
    for _, definition in ipairs(addon:GetEquipmentSlotDefinitions(true)) do
        for _, supported in ipairs(definition.slots) do
            if supported == slot then positions[definition.key] = true; break end
        end
    end
    local unknown, ranked = {}, {}
    for _, copy in ipairs(items) do
        if copy.position and positions[copy.position] or rating:GuideRankedItemFits(context, copy.item, slot) then
            local rank = copy.key and ranks[copy.key]
            local entry = {rank = rank or 0, item = copy.item}
            local list = rank and ranked or unknown
            list[#list + 1] = entry
        end
    end
    for position in pairs(owned.unreadableEquipmentSlots or {}) do
        if positions[position] then unknown[#unknown + 1] = {rank = 0} end
    end
    table.sort(ranked, function(a, b) return a.rank < b.rank end)
    return {positions = positions, ranked = ranked, unknown = unknown, pair = slot == "Ring" or slot == "Trinket"}
end

local function pairedRank(first, items)
    for _, second in ipairs(items) do
        if first ~= second and rating:GuideRankedPairFits(first.item, second.item) then return second.rank end
    end
    return math.huge
end

local function fillsBothPositions(items, ceiling)
    for first, a in ipairs(items) do
        if a.rank > ceiling then break end
        for second = first + 1, #items do
            local b = items[second]
            if b.rank > ceiling then break end
            if rating:GuideRankedPairFits(a.item, b.item) then return true end
        end
    end
end

local function improvesPublishedRank(inventory, candidate, includeUnknown)
    local items = {}
    if includeUnknown then for _, entry in ipairs(inventory.unknown) do items[#items + 1] = entry end end
    for _, entry in ipairs(inventory.ranked) do items[#items + 1] = entry end
    local first = items[1]
    local current = first and first.rank or math.huge
    if not inventory.pair then return candidate.rank < current end
    if fillsBothPositions(items, candidate.rank) then return false end
    local other = first and pairedRank(first, items) or math.huge
    local partner = pairedRank(candidate, items)
    local left, right = math.min(candidate.rank, partner), math.max(candidate.rank, partner)
    return left <= current and right <= other and (left < current or right < other)
end

local function dungeonUpgrade(context, row, owned, items, equipped, ranks, inventories)
    local claim = row.published_pick
    local slot = claim.slot
    local item = rating:GetPublishedFacts(claim.identity)
    local rank = ranks[slot] and ranks[slot].byClaim[claim.id]
    if not rank or not item or item.has_random_stats or not owned or owned.equippedOnly or owned.bagsIncomplete then
        return "unconfirmed"
    end
    if slot == "Off Hand" and owned.equippedTwoHand then return "unconfirmed" end
    if slot == "Two Hand" and (equipped.OffHand or (owned.unreadableEquipmentSlots or {}).OffHand) then
        return "unconfirmed"
    end
    local inventory = inventories[slot]
    if not inventory then
        inventory = dungeonSlotInventory(context, slot, owned, items, ranks[slot].byIdentity)
        inventories[slot] = inventory
    end
    for position, copy in pairs(equipped) do
        if not inventory.positions[position] and not rating:GuideRankedPairFits(item, copy.item) then
            return "unconfirmed"
        end
    end
    local candidate = {rank = rank, item = item}
    if not improvesPublishedRank(inventory, candidate, false) then return "satisfied" end
    if inventory.pair then
        for _, entry in ipairs(inventory.unknown) do
            if not entry.item then return "unconfirmed" end
        end
    end
    if improvesPublishedRank(inventory, candidate, true) then return "better", rank end
    return "unconfirmed"
end

local function dungeonTargets(rows, context, target, filters, checkpoint)
    local checked = target.request and target.request.upgradeScope
    local results = checked and checked.scoring == addon.ForeverScoring.revision
        and checked.facts == target.request.factsRevision and checked.results or {}
    local groups, ordered, inventories = {}, {}, {}
    local player = addon:GetTooltipPlayerContext()
    local owned = player and player.class == context.class and target.owned
    local items, equipped = dungeonOwnership(owned)
    local ranks = dungeonRanks(context, items)
    local function append(name, row, option, status, rank)
        local group = groups[name]
        if not group then
            group = {name = name, count = 0, best = math.huge, slots = {}, unconfirmed = 0, items = {}, routes = {},
                guide = {}, improvements = {}, pending = {}, guideCount = 0, improvementCount = 0, pendingCount = 0}
            groups[name], ordered[#ordered + 1] = group, group
        end
        local slot = row.slot == "Two Hand" and "Main Hand" or row.slot
        local function countOnce(set, field)
            if not set[slot] then set[slot], group[field] = true, group[field]+1 end
        end
        countOnce(group.guide, "guideCount")
        local result = results[gearIdentity(row)]
        if not result then countOnce(group.pending,"pendingCount")
        elseif result.gain and result.gain > 0 then countOnce(group.improvements,"improvementCount") end
        local identity = row.slot .. "/" .. gearIdentity(row)
        local entry = group.items[identity]
        if not entry then
            entry = {row = row, routes = {}, seen = {}, rank = rank or math.huge, status = status}
            group.items[identity] = entry
            group.routes[#group.routes + 1] = entry
            if status == "unconfirmed" then group.unconfirmed = group.unconfirmed + 1 end
        end
        local routeKey = option.source_identity or option.source.source_url or option.source.entity_name
        if not entry.seen[routeKey] then
            entry.seen[routeKey] = true
            entry.routes[#entry.routes + 1] = option
        end
        if status == "better" then
            local distinctSlot = row.slot == "Two Hand" and "Main Hand" or row.slot
            if not group.slots[distinctSlot] then
                group.slots[distinctSlot], group.count = true, group.count + 1
            end
            group.best = math.min(group.best, rank)
        end
    end
    for _, row in ipairs(rows) do
        checkpoint()
        local claim = row.published_pick
        if claim and claim.kind ~= "planner" and sameFaction(claim, context.faction) and rating:HydrateSavedRow(row, checkpoint) then
            local status, rank
            for _, option in ipairs(addon:GetRowAccessOptions(row) or {}) do
                checkpoint()
                local zones = addon:GetDungeonRouteZones(option)
                if zones and addon:IsPreRaidAccessOption(option, context.phaseIndex)
                    and addon:AccessOptionMatchesCharacter(option, filters)
                    and addon:GetAccessOptionFilterMatch(option, filters, "PR", claim, context.class)
                    and (not owned or option.source_type ~= "quest" or questAvailable(option)) then
                    if not status then status, rank = dungeonUpgrade(context, row, owned, items, equipped, ranks, inventories) end
                    for _, name in ipairs(zones) do append(name, row, option, status, rank) end
                end
            end
        end
    end
    ordered = rating:SortInWork(ordered, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        if a.best ~= b.best then return a.best < b.best end
        return a.name < b.name
    end, checkpoint)
    for _, group in ipairs(ordered) do
        checkpoint()
        group.routes = rating:SortInWork(group.routes, function(a, b)
            if a.rank ~= b.rank then return a.rank < b.rank end
            return a.row.name < b.row.name
        end, checkpoint)
    end
    return ordered, groups
end

function UI:BuildDungeonModel(rows, context, target, filters, checkpoint)
    local ordered, byName = dungeonTargets(rows, context, target, filters, checkpoint)
    local model = self:NewListRenderModel()
    local focus = self:GetDungeonFocus()
    if focus then
        self:AddListRenderEntry(model, {kind = "action", title = "Back to dungeons", height = 28,
            activate = function() self:SetDungeonFocus(nil) end})
        local group = byName[focus]
        self:AddListRenderEntry(model, {kind = "note", text = focus, height = 26})
        for _, result in ipairs(group and group.routes or {}) do
            checkpoint()
            local routes, labels = result.routes, {}
            for _, option in ipairs(routes) do labels[#labels + 1] = option.source.entity_name end
            local row = {}
            for key, value in pairs(result.row) do row[key] = value end
            row.access_options, row.matched_access_option = routes, routes[1]
            row.acquisition_display = addon:GetRowAcquisitionDisplay(row, filters, "PR", false, row.published_pick)
            self:AddListRow(model, row, "phase")
            local label = (result.status == "unconfirmed" and "Unconfirmed · " or
                result.status == "satisfied" and "Guide slot covered · " or "Missing · ") .. table.concat(labels, " / ")
            self:AddListRenderEntry(model, {kind = "note", text = label, height = 22})
        end
        if not group then
            self:AddListRenderEntry(model, {kind = "note", text = "No remaining targets match your filters.", height = 26})
        end
    else
        for _, group in ipairs(ordered) do
            checkpoint()
            local leaders = {}
            for index = 1, math.min(2, #group.routes) do
                local result = group.routes[index]
                leaders[#leaders + 1] = result.row.name .. " · " .. result.routes[1].source.entity_name
            end
            local name = group.name
            local title = name .. " · " .. group.guideCount .. " guide slots · " .. group.count .. " missing"
            table.insert(leaders, 1, group.improvementCount .. " upgrades · " .. group.pendingCount .. " pending")
            if group.unconfirmed > 0 then title = title .. " · " .. group.unconfirmed .. " unconfirmed" end
            self:AddListRenderEntry(model, {kind = "action", title = title, detail = table.concat(leaders, "\n"),
                height = 72, activityName = name, dungeon = group,
                activate = function() self:SetDungeonFocus(name) end})
        end
        if #ordered == 0 then model.emptyMessage = "No published dungeon targets match your filters." end
    end
    model.columnMode = focus and "phase" or nil
    return model
end

local function endgameDisplayData(ui, request)
    local first = request.firstPartial
    if first and not ui.guideDisplay and not request.error and first.facts == request.factsRevision then
        return first.data
    end
    return request.data or request.partial
end

local function checkable(row)
    if row.discoveryOnly or row.discoveryPending or row.catalogOnly then return false end
    -- A published row can have no stat placement. Check the saved row
    -- flag directly, falling back to the full record for older writers.
    local saved = rating:GetSavedPhasePresentation(row)
    if saved and saved.savedPhasePaint.futurePhase~=nil then return not saved.savedPhasePaint.futurePhase end
    return not row.future_phase
end

-- The iterator, evidence and visible results have different denominators.
-- A set warning without a numerical answer never earns comparison credit.
local function completedAdvice(result)
    if type(result) ~= "table" then return false end
    local function number(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
    if number(result.delta) or number(result.gain) then return true end
    for _, n in pairs(result.purposes or {}) do if number(n) then return true end end
    return false
end

local function isTradeoff(reason)
    return reason=="Pre-Raid stat weights uncertain" or reason=="Crit weighting varies"
        or reason=="Agility weighting varies" or reason=="The better choice depends on the fight."
end

function UI:RecordGearCheck(check, key, state, reason)
    local old = check.states[key]
    if old=="held" and isTradeoff(check.reasons[key]) then check.tradeoffs=check.tradeoffs-1 end
    if state=="held" and isTradeoff(reason) then check.tradeoffs=(check.tradeoffs or 0)+1 end
    if old ~= state then
        if old then check.totals[old] = check.totals[old] - 1 end
        check.totals[state] = check.totals[state] + 1
        check.states[key] = state
    end
    check.reasons[key] = reason
end

function UI:ResetGearChecks(check)
    check.totals = {compared=0, remaining=0, held=0, excluded=0, equipped=0, pending=0}
    check.states, check.reasons, check.tradeoffs = {}, {}, 0
end

function UI:CheckProgress(check)
    local c = check and check.totals
    if not c then return "No candidates", "No candidates to compare in this list." end
    local active = c.compared + c.remaining
    local line = c.remaining>0 and c.compared .. "/" .. active .. " compared" or c.compared .. " compared"
    local waits = c.held + c.pending
    if waits > 0 then
        if check.raid and check.player and check.player.spec~=self:GetSelection().spec and not check.reference then
            line = "Need "..self:GetSelection().spec.." gear\n"..waits.." on hold"
        else
            line = line .. "\n" .. waits .. " on hold"
        end
    end
    local tradeoffs=check.tradeoffs or 0
    local detail = ("For this selection before Top 3 and Available now\n%d compared · %d left · %d equipped\n%d tradeoffs · %d blocked · %d pending · %d excluded")
        :format(c.compared, c.remaining, c.equipped, tradeoffs, c.held-tradeoffs, c.pending, c.excluded)
    return line,detail
end

function UI:UpdateUpgradeCheck()
    local button = self.checkUpgradesButton
    if not button then return end
    local target = self.currentWorkspaceTarget
    local request = target and target.request
    local scope = request and request.upgradeScope
    if scope and (scope.target ~= target or scope.revision ~= self.browseDisplayRevision) then scope = nil end
    local running = scope and scope.job
    local status, detail = self:CheckProgress(scope)
    if self.raidAvailable and self:IsRaidTier() and self:GetSelection().tab=="By Slot" then
        local state = self:GetViewState()
        local checked = scope and scope.raid and (scope.hasEstimate or scope.hasPurposes)
        self.raidAvailable:SetShown(state.groupBy~="sets" and (state.availableNow==true or not running and not not checked))
        self.raidAvailable:SetSelected(state.availableNow==true)
    end
    if self.adviceHint then
        self.adviceHint:SetShown(button:IsShown())
        self.adviceHint:SetText(status)
    end
    local remaining = scope and scope.totals and scope.totals.remaining or 0
    button:SetEnabled(not not running or remaining>0)
    addon.Widgets:BindTooltip(button, (running and "Stop comparing. Completed results stay available."
        or remaining>0 and "Compare remaining gear with your best owned options for this spec and purpose."
        or "No remaining gear is ready to compare.") .. "\n" .. detail .. "\nNothing is equipped.")
    local separate = self.adviceHint and self.adviceHint:IsShown()
    button.label:SetText(running and (separate and "Cancel" or "Cancel · "..scope.totals.compared.." compared")
        or remaining>0 and "Compare remaining" or separate and "Compare remaining"
        or scope and scope.totals and (scope.totals.compared.." compared")
        or "Compare remaining")
end

function UI:PrioritizeGearRow(row)
    local target = self.currentWorkspaceTarget
    local check = target and target.request and target.request.upgradeScope
    if not check or not check.states or not row or not row.item_id or not target.current() then return end
    local id = gearIdentity(row)
    if check.states[id] == "remaining" then check.requested = id end
end

-- Schedule one bounded background pass per selection. Painting and scrolling
-- only read the projection. A cancelled pass stays paused until resumed.
function UI:ScheduleRemainingGear(check)
    if not check or check.job or check.paused or check.queued or not check.totals
        or check.totals.remaining==0 or not C_Timer or not C_Timer.After then return end
    local target, revision = check.target, check.revision
    check.queued=true
    C_Timer.After(0,function()
        check.queued=nil
        if self.currentWorkspaceTarget~=target or not self:IsWindowRequested() or not target.request
            or target.request.upgradeScope~=check or check.job or check.paused or check.revision~=revision
            or self.browseDisplayRevision~=revision or not target.current() or self.ownershipUpdating
            or not check.totals or check.totals.remaining==0 then return end
        local player=addon:GetTooltipPlayerContext()
        if player and player.level==60 and player.class==target.selection.class then
            self:CheckEndgameUpgrades(true)
        end
    end)
end

-- Checked gear is shared across filters. Retain the item dependencies
-- collected by earlier selections, including blocked comparisons. A late
-- observation on either an owned copy or a checked candidate invalidates
-- the personal page even if the published list is unchanged.
local function restoreChecks(check, checkpoint, current)
    local owned = check.target.owned
    local saved, inputs = rating:GetSavedPreparedPage(owned,check.key,checkpoint,{
        current=current,
        usesObservation=function(_, item, dependencies)
            local ids=dependencies.comparisonItems
            return type(ids)~="table" or owned[item.id] or ids[item.id]
        end,
    })
    if not saved or type(saved.assessments)~="table" or next(inputs.borrowed or {}) then return end
    check.results, check.inputs = saved.assessments, inputs
    local selection = check.target.selection
    if not check.raid and rating:GetEndgamePurpose(selection.class,selection.spec)~="damage" then
        -- Older writers stored only the winning purpose. Reproject from
        -- saved opportunities without discarding other decisions.
        check.results, check.legacyResults = {}, {}
        for id, result in pairs(saved.assessments) do
            checkpoint()
            if type(result.purposes)=="table" and type(result.actionsByPurpose)=="table" then
                check.results[id]=result
            else
                check.legacyResults[id]=result
            end
        end
    end
    if type(saved.holds)=="table" then
        check.attempted={}
        for key,reason in pairs(saved.holds) do
            if type(reason)=="string" and reason~="Pending" and not completedAdvice(check.results[key]) then
                check.attempted[key]=reason
            end
        end
    end
end

-- A best-owned opportunity can have different outgoing pieces for each
-- purpose. Retain the per-purpose decisions when projecting the shorter list.
local function personalAssessment(ui, target, row, verdict)
    local swap = verdict.swap
    local function actionFor(value)
        if not rating:ReliableGain(value) then return end
        local candidate = {}
        for field, data in pairs(row) do candidate[field]=data end
        candidate.planner_swap, candidate.hasCurrent = value, not row.future_phase
        local action = ui:GetNextUpgradeActions({candidate}, target)[1]
        if action then
            return {reason=action.reason, source=action.source, priority=action.priority, gain=action.gain}
        end
    end
    local result = {gain=verdict.gain, delta=swap.delta, loss=rating:PreparedOwnedLoss(row,verdict),
        action=actionFor(swap)}
    if swap.purposes and #swap.purposes>1 then
        result.purposes, result.holds, result.actionsByPurpose = {}, {}, {}
        for _, entry in ipairs(swap.purposes) do
            local value = entry.result
            if value and not value.conditional and not value.blocker and not value.buildUnknownSplit
                and not next(value.pending or {}) and type(value.delta)=="number" then
                result.purposes[entry.id] = value.delta
                if swap.purpose and entry.id==swap.purpose.id then
                    result.actionsByPurpose[entry.id] = result.action
                else
                    result.actionsByPurpose[entry.id] = actionFor(value)
                end
            else
                result.holds[entry.id] = value and rating:ComparisonConcern(row,value) or "Check gear"
            end
        end
    end
    return result
end

-- An older list page retained the winning delta but not the other
-- purpose. Only recover a fully validated pair of saved decisions. A miss
-- goes through the ordinary candidate queue, never a score in the renderer.
local function recoverPurposes(ui, check, row, old, checkpoint)
    local target = check.target
    local player = addon:GetTooltipPlayerContext()
    if not player or player.spec~=target.selection.spec or player.class~=target.selection.class
        or player.level~=60 or not rating:HydrateSavedRow(row,checkpoint) then return end
    local item, pending = rating:GetRowItem(row)
    local group = item and rating:GetComparisonGroup(item)
    if not group or pending=="loading" or target.owned[item.id] then return end
    local base = rating:GetContext(player.class,player.spec,"PR",60,target.owned)
    if not base then return end
    local build, missing = rating:WithCharacterBuild(base,true)
    if not build or missing then return end
    local swap = {purposes={}}
    for _,context in ipairs(rating:GetPurposeContexts(build)) do
        local value = rating:CompareOnce(context,item,row.item_link,"owned",nil,nil,{[group]=true})
        if not value then return end
        local purpose = context.purpose
        -- Old list pages used the Lua writer's numeric strings. These
        -- identify the primary purpose only. Never reuse their precision.
        if type(value.delta)=="number" and not value.conditional and not value.blocker and not value.buildUnknownSplit
            and (value.delta==old.delta or tonumber(tostring(value.delta))==old.delta) then
            if swap.purpose then return end
            swap.purpose,swap.delta=purpose,value.delta
        end
        swap.purposes[#swap.purposes+1]={id=purpose.id,result=value}
    end
    if #swap.purposes~=2 or not swap.purpose then return end
    local result=personalAssessment(ui,target,row,{swap=swap,gain=rating:ReliableGain(swap)})
    if completedAdvice(result) then return result end
end

local function selectedAssessment(result, selected)
    if not result or not result.purposes or not selected then return result end
    local purpose = next(selected)
    if not purpose or next(selected,purpose) then return result end
    local delta = result.purposes[purpose]
    if not delta then return nil, result.holds and result.holds[purpose] or "Check gear" end
    return {delta=delta, gain=delta>0 and delta or nil, action=result.actionsByPurpose[purpose], loss=result.loss}
end

function UI:CheckEndgameUpgrades(automatic)
    local target = self.currentWorkspaceTarget
    local request = target and target.request
    local check = request and request.upgradeScope
    if not check or check.target ~= target or check.revision ~= self.browseDisplayRevision then return end
    if check.job then
        if not automatic then check.paused=true; check.job:Cancel("player cancelled") end
        return
    end
    if not check.totals or check.totals.remaining==0 or automatic and check.paused then return end
    check.paused=nil
    local player = addon:GetTooltipPlayerContext()
    if not player or player.class ~= target.selection.class or player.level ~= 60 then
        self:SetStatusMessage("Personal comparisons require your level 60 class.")
        return
    end
    self.upgradeCheck = check
    local function valid()
        return target.current() and request.upgradeScope == check and self.currentWorkspaceTarget == target
            and addon:GetGearReferenceKey(addon:GetTooltipPlayerContext(),target.selection.spec)
                == addon:GetGearReferenceKey(player,target.selection.spec)
            and check.revision == self.browseDisplayRevision and self:IsWindowRequested()
            and self.currentOwned == target.owned and not self.ownershipUpdating
            and addon.ForeverScoring.revision == check.scoring and request.factsRevision == check.facts
    end
    local function build(step)
        local inputs = rating:GetSavedInputs()
        rating:MergeSavedInputs(inputs, check.inputs, step)
        inputs.comparisonItems={}
        for id in pairs(check.inputs and check.inputs.comparisonItems or {}) do inputs.comparisonItems[id]=true end
        check.inputs = inputs
        local pending, seen, order, buckets = {}, {}, {}, {{},{},{},{}}
        local visible = {}
        for _, frame in ipairs(self.activeRenderFrames or {}) do
            local row = frame.boundData
            if row and row.item_id and frame:IsVisible() then visible[gearIdentity(row)] = true end
        end
        for _,row in ipairs(check.rows) do
            step()
            local key=gearIdentity(row)
            if not seen[key] and check.states[key]=="remaining" then
                seen[key]=true
                local bucket=buckets[visible[key] and 1 or row.owned and 2 or row.raidClaim and 3 or 4]
                bucket[#bucket+1]=row
            end
        end
        for _, bucket in ipairs(buckets) do
            for _,row in ipairs(bucket) do order[#order+1]=row end
        end
        check.positions = {}
        for index,row in ipairs(order) do check.positions[gearIdentity(row)] = index end
        for index = 1,#order do
            step()
            local priority = check.requested and check.positions[check.requested]
            check.requested = nil
            if priority and priority > index then
                order[priority],order[index] = order[index],order[priority]
                check.positions[gearIdentity(order[priority])] = priority
            end
            local row = order[index]
            local key = gearIdentity(row)
            check.positions[key] = nil
            inputs.comparisonItems[row.item_id]=true
            local result, waiting, reason
            if check.raid then
                result, waiting, reason = self:RaidSwap(row, target.owned, true, target.filters.purpose)
            elseif checkable(row) and rating:HydrateSavedRow(row,step) then
                local verdict = rating:GetGuideTargetVerdict(row, check.context, player, target.owned)
                waiting = verdict.pending
                if verdict.reference then reason = verdict.detail or "Preview only"
                elseif verdict.swap and (verdict.swap.conditional or verdict.swap.blocker) then
                    reason=rating:ComparisonConcern(rating:GetPublishedFacts(key),verdict.swap,
                        rating:GetSwapExplanation(verdict.swap,true))
                elseif verdict.kind=="unavailable" then reason=verdict.detail or "Stats needed" end
                if verdict.kind ~= "loading" and verdict.kind ~= "unavailable" and not verdict.reference
                    and not next(waiting or {}) and verdict.swap and not verdict.swap.blocker
                    and not verdict.swap.conditional and not verdict.swap.buildUnknownSplit then
                    result = personalAssessment(self,target,row,verdict)
                end
            end
            if not valid() then return end
            for id in pairs(waiting or {}) do
                pending[id] = true
                check.waiting = check.waiting or {}
                check.waiting[id] = check.waiting[id] or {}
                check.waiting[id][key] = true
            end
            check.attempted = check.attempted or {}
            if completedAdvice(result) then
                check.results[key], check.attempted[key] = result, nil
                local projected, hold = selectedAssessment(result,check.selectedPurposes)
                self:RecordGearCheck(check,key,projected and "compared" or "held",hold)
            else
                if result and result.setNote then check.results[key]=result; reason="Set change" end
                local loading = next(waiting or {})~=nil
                reason = loading and "Pending" or reason or "Check gear"
                check.attempted[key] = reason
                self:RecordGearCheck(check,key,loading and "pending" or reason=="Not for "..row.spec and "excluded" or "held",reason)
            end
            check.done = check.totals.compared
            if index%5==0 or index==#order then self:UpdateUpgradeCheck() end
        end
        self:QueueStatLoads(pending)
    end
    local function retain()
        local inputs = check.inputs
        if not check.key or not inputs then return end
        local function current()
            return check.inputs == inputs and request.factsRevision == check.facts
                and addon:GetGearReferenceKey(addon:GetTooltipPlayerContext(),target.selection.spec)
                    == addon:GetGearReferenceKey(player,target.selection.spec)
                and addon.ForeverScoring.revision == check.scoring and self.currentOwned == target.owned
        end
        local save = rating:QueueWork(5, function(step)
            local completed = {}
            for id, result in pairs(check.results) do
                step()
                completed[id] = result
            end
            local holds={}
            for id,reason in pairs(check.attempted or {}) do
                step()
                -- Never persist an asynchronous wait as a completed decision.
                if reason~="Pending" and reason~="Talents needed" and reason~="Current Defense unavailable"
                    and reason~="Check gear" and not completed[id] then holds[id]=reason end
            end
            if current() and (next(completed) or next(holds)) then
                rating:QueuePreparedPage(target.owned, check.key, {assessments=completed,holds=holds}, inputs, current)
            end
        end, current)
        rating:TagWork(save, "saved upgrade results", "completed comparisons", target.phase)
    end
    check.done = check.totals.compared
    check.job = rating:QueueWork(automatic and 5 or 1,build,valid,nil,false,function(job)
        if check.job ~= job then return end
        check.job=nil
        check.completed = job.state~="failed" and not job.endReason and check.totals.remaining==0 and check.totals.pending==0
        if job.state ~= "failed" then retain() end
        self:UpdateUpgradeCheck()
        if job.state=="failed" then self:ReportGearWorkFailure(job.error) end
        if valid() and job.endReason~="filters changed" then
            local state=self:GetViewState(target.tab)
            if check.raid or state.availableNow or state.sort=="best_upgrade" or target.filters.hideWorseThanOwned
                or not self.renderModel or self.renderModel.endgameRequest~=request then
                self:ScheduleBrowseDisplay("upgrade results")
            else
                -- In the ordinary guide order only the personal cells change.
                -- Rebuilding the table here would disturb focus and scroll.
                for _,row in ipairs(self.activeRenderFrames or {}) do
                    if row.boundData and row.columnLayout and row.columnLayout.personal and self:IsCurrentRenderFrame(row) then
                        self:UpdateRowOwnership(row, row.boundData)
                    end
                end
            end
        end
    end)
    check.job.stepReserveMs=.08
    rating:TagWork(check.job,"Compare remaining",automatic and "background" or "player request",target.phase)
    self:UpdateUpgradeCheck()
end

function UI:RenderPreparedEndgame(target, context, prepare)
    local request = target.request
    if not request or request.state == "cancelled" then
        if self.drawingBrowseDisplay then return true end
        request = {workspaceTarget = target, owner = "BiS List rows", buckets = {}, dirtySlots = {}, keepBackground = true,
            changedFacts = {},
            updateProgress = self:NewUpdateProgress("slots", #addon.slotOrder)}
        target.request = request
        local filters, selection, owned = target.filters, target.selection, target.owned
        local progress = request.updateProgress
        local function current() return self:CanPrepareWorkspaceTarget(target) and target.request == request end
        local function visible() return self:IsWorkspaceTargetActive(target) and self:IsWindowRequested() end
        local function showPartial()
            if visible() then
                self:ScheduleRefresh(nil, "endgame preview")
                coroutine.yield()
            end
        end
        local function prepareSlot(slot, scoped, checkpoint)
            local bucket = {rows = {}, gains = {}, waiting = {}, items = {}, inputs = rating:BeginSavedInputCollection()}
            request.scoringSlot, request.scoringBucket = slot, bucket
            scoped.slots = {[slot] = true}
            scoped.guideOnly = filters.guideOnly and not (filters.alternativeSlots and filters.alternativeSlots[slot])
            local published = addon:GetPublishedGear(selection.class, selection.spec, selection.phase)
            for _, group in ipairs(addon:GetPhaseRows(selection.class, selection.spec, selection.phase, scoped)) do
                -- A display choice such as Main Hand can return several equipment slots.
                if group.slot == slot then
                    local authored, alternatives = {}, {}
                    progress.itemSlot, progress.itemsDone, progress.itemTotal = slot, 0, #group.items
                    for _, row in ipairs(group.items) do
                        checkpoint()
                        if self:IsForeverBisCandidate(row, scoped.faction or context.faction) then
                            bucket.items[row.item_id] = true
                            if row.published_pick then
                                for _, variant in ipairs(authoredVariants(row, context, scoped)) do
                                    authored[variant.published_pick] = variant
                                end
                            else alternatives[#alternatives + 1] = row end
                        end
                        progress.itemsDone = progress.itemsDone + 1
                    end
                    for index, claim in ipairs(published and published[slot] or {}) do
                        local row = authored[claim]
                        if row then
                            row.slotRank = index
                            bucket.rows[#bucket.rows + 1] = row
                        end
                    end
                    for _, row in ipairs(alternatives) do bucket.rows[#bucket.rows + 1] = row end
                end
            end
            progress.itemTotal = nil
            request.scoringSlot, request.scoringBucket = nil, nil
            if not request.buckets[slot] then self:AdvanceUpdateProgress(progress) end
            request.buckets[slot] = bucket
        end
        local function rememberRestored(result, excluded)
            if next(request.buckets) then return end
            for _, slot in ipairs(addon.slotOrder) do
                if not excluded or not excluded[slot] then
                    request.buckets[slot] = {rows = {}, gains = {}, waiting = {}, items = {}}
                end
            end
            local checkpoint = rating:GetWorkCheckpoint()
            local rows = result.readPreparedField and result:readPreparedField("rows", checkpoint) or result.rows
            local gains = result.readPreparedField and result:readPreparedField("gains", checkpoint) or result.gains
            for _, row in ipairs(rows) do
                if checkpoint then checkpoint() end
                local bucket = request.buckets[row.slot]
                if bucket then
                    bucket.rows[#bucket.rows + 1], bucket.items[row.item_id] = row, true
                    if row.stat_identity then bucket.gains[row.stat_identity] = gains and gains[row.stat_identity] end
                    request.items[row.item_id] = request.items[row.item_id] or {}
                    request.items[row.item_id][row.slot] = true
                end
            end
        end
        local function build(checkpoint)
            local savedActionPage
            if not request.cacheChecked and rating:HasSavedViews() then
                -- Startup can discover ordinary inventory facts in a parallel badge job.
                -- Finish that snapshot before checking the prepared row's saved witnesses.
                rating:ResolveOwnedInventory(owned)
            end
            local key = request.key or self:PreparedViewKey("bis-list-rows", selection, target.phase, target.level, filters, owned, nil, target)
            request.key = key
            if not request.cacheChecked then
                request.cacheChecked, request.items = true, {}
                progress.title = "Restoring results"
                local observedSinceSave = {}
                local restored, savedInputs, record = rating:GetSavedPreparedPage(owned, key, checkpoint, {
                    current = current, usesObservation = function(_, item, inputs)
                        if type(inputs.comparisonItems) ~= "table" then return true end
                        if owned[item.id] or inputs.comparisonItems[item.id] then observedSinceSave[item.id] = item end
                        return false
                    end,
                    damagedRow = function(row)
                        if row.item_id then request.itemChanged(row.item_id)
                        else self:Invalidate("query", "saved results unreadable") end
                        self:ScheduleRefresh(nil, "saved results unreadable")
                    end,
                }, "bis-list-rows")
                if restored and (restored.readPreparedRow or type(restored.rows) == "table") and self:CanPublishOwned(owned) then
                    request.savedInputs, request.restoredInputs = savedInputs, savedInputs
                    local excluded = restoredShortlistGaps(restored, record, checkpoint)
                    progress.completed = progress.total
                    if next(excluded) then
                        savedActionPage = restored
                    else
                        request.validatedRestore = true
                        request.savedDisplayPage = {key = key, record = record, data = restored}
                        request.partial = restored
                    end
                    for slot in pairs(excluded) do
                        request.dirtySlots[slot] = true
                        progress.completed = progress.completed - 1
                    end
                    if next(observedSinceSave) then
                        rememberRestored(restored, excluded)
                        for id, item in pairs(observedSinceSave) do request.itemChanged(id, nil, item) end
                    end
                    if not next(request.dirtySlots) then return restored end
                    rememberRestored(restored, excluded)
                end
            end
            local scoped = {packagedOnly = true}
            for field, value in pairs(filters) do scoped[field] = value end
            repeat
                progress.title = "Preparing guide picks"
                for _, slot in ipairs(addon.slotOrder) do
                    checkpoint()
                    if request.dirtySlots[slot] or not request.buckets[slot] then
                        request.dirtySlots[slot] = nil
                        prepareSlot(slot, scoped, checkpoint)
                        if not request.data and #request.buckets[slot].rows > 0 then
                            request.partial, request.items, request.waitingFor = endgameRows(request.buckets, checkpoint)
                            request.partial.packagedRowsOnly = not savedActionPage
                            showPartial()
                        end
                    end
                end
                local result, items, waiting = endgameRows(request.buckets, checkpoint)
                request.items, request.waitingFor = items, waiting
                local actions
                if savedActionPage and not next(request.changedFacts) then
                    actions = savedActionPage.readPreparedField and savedActionPage:readPreparedField("actions", checkpoint)
                        or savedActionPage.actions
                end
                result.actions, result.workspaceKey, result.packagedRowsOnly = actions or {}, target.key, not actions
                if not next(request.dirtySlots) then
                    self:QueueStatLoads(waiting)
                    local inputs = rating:BeginSavedInputCollection()
                    local inherited = request.restoredInputs
                    local considered = {}
                    for id in pairs(items) do considered[id] = true end
                    for id in pairs(inherited and inherited.comparisonItems or {}) do considered[id] = true end
                    inputs.comparisonItems = considered
                    if inherited then
                        local previous = {quests = inherited.quests, recipes = inherited.recipes, standings = inherited.standings,
                            progression = inherited.progression, native = {}, exactFacts = {}}
                        for link, fingerprint in pairs(inherited.native) do
                            local id = tonumber(link:match("item:(%d+)"))
                            if not request.changedFacts[id] then
                                previous.native[link] = fingerprint
                                previous.exactFacts[link] = inherited.exactFacts and inherited.exactFacts[link]
                            end
                        end
                        rating:MergeSavedInputs(inputs, previous, checkpoint)
                    end
                    for _, bucket in pairs(request.buckets) do rating:MergeSavedInputs(inputs, bucket.inputs, checkpoint) end
                    for _, observed in pairs(rating.catalog and rating.catalog.observed or {}) do
                        checkpoint()
                        if (owned[observed.id] or considered[observed.id]) and observed.statLink and observed.nativeFacts then
                            rating:TrackSavedNative({}, observed.statLink, observed.nativeFacts)
                        end
                    end
                    request.savedInputs = inputs
                    if key and not next(waiting) then
                        local revision = request.factsRevision
                        rating:QueuePreparedPage(owned, key, {rows = result.rows, actions = result.actions,
                            gains = result.gains, workspaceKey = target.key, shortlistRows = true,
                            packagedRowsOnly = result.packagedRowsOnly}, inputs,
                            function() return target.current() and target.request == request and request.factsRevision == revision end,
                            function(record)
                                local page = {key = key, record = record, data = result}
                                request.savedDisplayPage = page
                                local display = request.displayProjection
                                if display and display.data == result and display.save then display.save(page) end
                            end)
                    end
                    return result
                end
            until not current()
        end
        function request.start()
            if request.job then return end
            request.repairing = next(request.dirtySlots) ~= nil
            local job = rating:StartPreparation(request, context.key .. "/bis-list", build, current, function(result)
                -- Finish the first pending display even if preparation ran ahead of painting.
                if visible() and request.partial and not (self.guideDisplay or request.validatedRestore) then
                    request.firstPartial = {data = request.partial, facts = request.factsRevision}
                end
                request.data, request.partial, request.repairing = result, nil, nil
                request.awaitingPaint = visible() and result ~= nil
                if request.awaitingPaint and request.validatedRestore and self.currentWorkspaceTarget == target
                    and self.currentFilterPayload and rating:GetFrameSpent() < rating:GetFrameBudget()
                    and not (InCombatLockdown and InCombatLockdown()) then
                    self:RenderPreparedEndgame(target, context)
                end
            end, visible() and 0 or 2)
            job.stepReserveMs = .08
            job.restoringView = not request.cacheChecked and rating:HasSavedViews()
        end
        function request.itemChanged(id, keys, observed)
            if not request.cacheChecked then return end
            local item = observed or rating.catalog and rating.catalog.items[tostring(id)]
            local group = item and rating:GetComparisonGroup(item)
            local equipped
            for _, entry in pairs(owned.equippedSlots or {}) do
                if entry.item_id == id then equipped = true; break end
            end
            if request.validatedRestore and request.data then rememberRestored(request.data) end
            local slots = request.items and request.items[id]
            local active = request.scoringBucket
            local considered = request.savedInputs and request.savedInputs.comparisonItems
            if not (equipped or owned[id] or slots or considered and considered[id] or request.waitingFor and request.waitingFor[id]
                or active and (active.items[id] or active.waiting[id])) then return end
            local sets = BigBiSListData.character_scoring and BigBiSListData.character_scoring.item_sets or {}
            local linked = owned[id] and (not item or item.set_id or item.set_key or item.effect_set or sets[tostring(id)]
                or item.unique_group or item.unique_group_id)
            for _, slot in ipairs(addon.slotOrder) do
                local slotGroup = group and rating:GetComparisonGroup({slot = slot})
                if equipped or linked or slots and slots[slot] or group and group == slotGroup
                    or not group and request.waitingFor and request.waitingFor[id] then
                    request.dirtySlots[slot] = true
                end
            end
            if active and active.waiting[id] then request.dirtySlots[request.scoringSlot] = true end
            request.changedFacts[id] = true
            request.factsRevision = (request.factsRevision or 0) + 1
            if next(request.dirtySlots) and not request.job then request.start() end
        end
        request.start()
    end
    if prepare then return true end
    self:PromoteWorkspaceRequest(request)
    self:TrackViewUpdate(request, self.currentFilterPayload)
    local data = endgameDisplayData(self, request)
    if not data then return true end
    local complete = data == request.data
    local filters = self.currentFilterPayload or target.filters
    local search = filters.search or ""
    if search ~= "" then
        -- A catalog search temporarily leaves the filtered guide. Keep
        -- the stored filters untouched so clearing it restores the list.
        filters = {search=search, slots=filters.slots, shortlist=filters.shortlist, class=filters.class, race=filters.race,
            level=filters.level, faction=filters.faction, ownedItems=filters.ownedItems,
            endgamePhase=filters.endgamePhase, purpose=filters.purpose,
            sourceTypes=filters.sourceTypes, zones=filters.zones, vendors=filters.vendors,
            costs=filters.costs, reputations=filters.reputations, sourceType=filters.sourceType,
            zone=filters.zone, vendor=filters.vendor, cost=filters.cost, reputation=filters.reputation}
    end
    local catalog = self:GetBrowseSearchRows(target, context, search)
    local searchRequest = target.search
    local searchState = not catalog and searchRequest and (searchRequest.error and "failed"
        or searchRequest.job and "pending") or nil
    local currentModel = self.renderModel
    local published = currentModel and currentModel.endgameDisplay
    -- Retain the matching search while its replacement catalog is prepared.
    if searchState == "pending" and published and published.catalog and published.search == search
        and not self.pendingNavigation and currentModel.contextKey == self:GetNavigationContextKey() then return true end
    local displayRevision = self.browseDisplayRevision or 0
    local state = self:GetViewState(target.tab)
    local status, hasPersonalContext
    local dungeons = search == "" and self:IsDungeonView()
    if dungeons and not complete then return true end
    local availableNow = search == "" and not dungeons and state.availableNow == true
    if availableNow then
        local player = addon:GetTooltipPlayerContext()
        hasPersonalContext = player and player.class == context.class and player.level == context.level
        if request.error then
            status = "Availability could not be checked."
        elseif not complete or request.repairing then
            status = "Checking available upgrades…"
        elseif not hasPersonalContext then
            status = "Availability is unavailable for this character."
        elseif data.packagedRowsOnly then
            status = "Saved upgrade advice is unavailable."
        else
            for id in pairs(request.waitingFor or {}) do
                local load = self.statLoadStates and self.statLoadStates[id]
                if not (load and (load.ready or load.exhausted)) then
                    status = "Checking available upgrades…"
                    break
                end
            end
        end
    end
    -- Start with the full filtered guide scope. Personal projections and
    -- the optional three-item cutoff are applied in that order below.
    local availability = availableNow and not data.packagedRowsOnly and not status
    local previous = request.displayProjection
    local revision = request.factsRevision
    local staged = self.guideStage and self.guideStage.model
    local sameStage = staged and (staged.sourceModel or staged) == request.model
    local held = self.pendingGuideModel
    local sameHeld = held and (held.sourceModel or held) == request.model
    local shown = self.renderModel and (self.renderModel.sourceModel or self.renderModel)
    if previous and previous.data == data and previous.revision == displayRevision and previous.catalog == catalog
        and previous.available == availability and previous.status == status and previous.facts == revision
        and previous.error == request.error and previous.searchState == searchState
        and (previous.job or sameStage or sameHeld or shown and shown.endgameDisplay == previous and not self.pendingNavigation) then return true end
    if previous and previous.job then previous.job:Cancel("display inputs changed") end
    local display = {data = data, revision = displayRevision, catalog = catalog, search = search, available = availability,
        status = status, facts = revision, error = request.error, searchState = searchState}
    request.displayProjection = display
    local function inputsMatch()
        return self.currentWorkspaceTarget == target and self:IsWorkspaceTargetActive(target)
            and target.request == request and request.displayProjection == display
            and endgameDisplayData(self, request) == data and (self.browseDisplayRevision or 0) == displayRevision
            and request.factsRevision == revision and request.error == display.error
    end
    local function current() return self:IsWindowRequested() and inputsMatch() end
    local cachedOnly = self.drawingBrowseDisplay == true or request.validatedRestore == true
    local persist = complete and not request.repairing and not request.error and not next(request.waitingFor or {})
        and search == "" and not catalog
    local function build(checkpoint)
        local available
        if availability then
            available = {}
            local actions = data.readPreparedField and data:readPreparedField("actions", checkpoint) or data.actions
            for _, action in ipairs(actions or {}) do
                checkpoint()
                local key = action.data.stat_identity or action.key
                if key then available[key] = action end
            end
        end
        local key
        if persist then
            local scope = {}
            for field, value in pairs(filters) do
                if field ~= "wishlistItems" then scope[field] = value end
            end
            key = rating:SavedInputKey("bis-display/3", scope, availability)
        end
        local page = request.savedDisplayPage
        local base = page and page.data == data and page.record
        local saved = key and rating:GetSavedBrowseProjection(base, key, target.owned, checkpoint)
        local rows = saved and restoreProjectedRows(data, saved, checkpoint)
        local references
        if not rows then
            references = key and {} or nil
            local baseRows, ordinals
            if data.readZoneRows and search == "" then
                local zone = filters.zone and filters.zone ~= "all" and filters.zone or nil
                local zones = any(filters.zones) and filters.zones or nil
                local phase = (zone or zones) and addon:GetAvailabilityPhaseIndex(target.phase)
                if phase then baseRows,ordinals = data.readZoneRows(zone,zones,phase,checkpoint,filters.faction) end
            end
            if not baseRows then
                baseRows = data.readPreparedField and data:readPreparedField("rows", checkpoint) or data.rows
            end
            rows = projectRows(baseRows, filters, target.phase, available, checkpoint, references, ordinals)
        end
        if dungeons then
            local model = self:BuildDungeonModel(rows, context, target, filters, checkpoint)
            model.workspaceKey, model.packed, model.endgame, model.complete, model.preparedOwned =
                target.key, true, true, complete, target.owned
            model.endgameRequest, model.endgameDisplay = request, display
            model.cachedOnly, model.unified = true, true
            return model
        end
        if catalog then includeCatalogResults(rows, projectRows(catalog, filters, target.phase, available, checkpoint)) end
        local personal = availableNow or filters.hideWorseThanOwned or state.sort=="best_upgrade"
        local assessments
        if complete and search=="" and not request.repairing then
            local key = self:PreparedViewKey("checked-upgrades",target.selection,target.phase,target.level,
                target.filters,target.owned,"assessment/1",target)
            local check = request.upgradeScope
            if not check or check.key~=key or check.facts~=revision or check.scoring~=addon.ForeverScoring.revision
                or not key and check.revision~=self.browseDisplayRevision then
                check = {results={},key=key,target=target,facts=revision,scoring=addon.ForeverScoring.revision}
                if key then restoreChecks(check,checkpoint,current) end
            end
            check.context, check.rows, check.revision = context, rows, self.browseDisplayRevision
            check.selectedPurposes=filters.purposes
            if not check.job then
                self:ResetGearChecks(check)
                for _,row in ipairs(rows) do
                    checkpoint()
                    local id = gearIdentity(row)
                    local reason = check.attempted and check.attempted[id]
                    if check.legacyResults and check.legacyResults[id] then
                        check.results[id]=recoverPurposes(self,check,row,check.legacyResults[id],checkpoint)
                        check.legacyResults[id]=nil
                    end
                    local projected, hold = selectedAssessment(check.results[id],check.selectedPurposes)
                    reason = hold or reason
                    local status = not checkable(row) and "excluded" or completedAdvice(projected) and "compared"
                        or reason=="Pending" and "pending" or reason and "held" or "remaining"
                    self:RecordGearCheck(check,id,status,reason)
                end
                check.done=check.totals.compared
            end
            if current() then
                request.upgradeScope=check
                self:UpdateUpgradeCheck()
            end
            if current() then self:ScheduleRemainingGear(check) end
            assessments=check.results
        end
        local opportunities
        if state.sort == "best_upgrade" then
            local gains = data.readPreparedField and data:readPreparedField("gains", checkpoint) or data.gains
            opportunities = {gains = gains}
        end
        if assessments and personal and not available and (not availableNow or hasPersonalContext) then
            local projected, unknown, actions, gains = {},0,{},{}
            for _,row in ipairs(rows) do
                checkpoint()
                local id = gearIdentity(row)
                local result = selectedAssessment(assessments[id],filters.purposes)
                if not completedAdvice(result) or not checkable(row) then
                    unknown=unknown+1
                    -- A hold is not a verified acquisition action. Preserve
                    -- these identities in the full list and in the count.
                    if not availableNow then projected[#projected+1]=row end
                else
                    gains[row.variant_id or tostring(row.item_id)]=result.gain
                    if result.action then
                        actions[id]={data=row,key=id,reason=result.action.reason,source=result.action.source,
                            priority=result.action.priority,gain=result.action.gain}
                    end
                    local hide = filters.hideWorseThanOwned and rating:IsWorseThanOwned({preparedLoss=result.loss,
                        published_pick=row.published_pick},filters)
                    if not hide and (not availableNow or actions[id]) then projected[#projected+1]=row end
                end
            end
            rows, opportunities = projected, {gains=gains}
            if availableNow then available=actions end
            if availableNow then
                status = unknown>0 and (unknown.." unverified · Turn off Available now to inspect") or nil
            else
                status = nil
            end
        end
        local headings
        if self:TopThreeActive(filters) then
            rows, headings = topThreeEndgame(rows, target, context, filters, available, checkpoint)
        elseif search == "" and (state.groupBy or "slot") == "slot" then
            headings = {}
            for _, slot in ipairs(addon.slotOrder) do headings[slot] = {title=wornHeading(slot, target.owned)} end
        end
        local presentation = {selection = target.selection, filters = filters, state = state, density = self:GetDensityMetrics(),
            opportunities = opportunities, displayOnly = true, guideOrder = search == "", slotHeadings = headings,
            owned = target.owned, level = target.level, phase = target.phase, availableActions = available}
        local coldNotice = available and data.packagedRowsOnly and #rows == 0 and status
        local model = self:BuildGroupedModel(rows, "phase", search ~= "" and #rows > 0 and "catalog" or state.groupBy or "slot", "BiS List",
            coldNotice and {coldNotice} or nil, presentation, checkpoint, data.visited)
        model.columnMode, model.resultText = "phase", status
        model.revealAvailableRow = available ~= nil
        if #rows == 0 then
            local searchNotice = searchState == "failed" and "Gear could not be refreshed."
                or searchState == "pending" and (status or "Finishing display")
            local message = searchNotice or available and (status or "No available upgrades match your filters.")
                or complete and search ~= "" and "No matching equipment."
                or status or not complete and "Preparing recommendations…"
                or "No recommendations match your filters."
            -- Keep the count compact. Show the longer explanation in the
            -- list itself so it fits even when no actions qualify.
            if availableNow and available and data.packagedRowsOnly then model.resultText=nil
            else model.resultText = searchNotice or model.resultText end
            if not coldNotice then self:AddListRenderEntry(model, {kind = "note", text = message, height = 28}) end
        end
        model.workspaceKey, model.packed, model.endgame, model.complete, model.preparedOwned =
            target.key, true, true, complete, target.owned
        model.endgameRequest, model.endgameDisplay = request, display
        model.cachedOnly, model.unified = cachedOnly, true
        if references then
            display.save = function(page)
                if display.saved or not inputsMatch() or page.data ~= data then return end
                display.saved = true
                rating:QueueSavedBrowseProjection(page.record, page.key, key, target.owned, references, inputsMatch)
            end
        end
        return model
    end
    if complete then request.awaitingPaint = true end
    local job = rating:QueueWork(0, build, current, function(model)
        request.model = model
        if display.save and request.savedDisplayPage then display.save(request.savedDisplayPage) end
        self:RenderListModel(model)
    end, nil, function(job)
        display.job = nil
        if job.state == "failed" and current() then
            if complete then request.awaitingPaint = nil end
            self:ReportGearWorkFailure(job.error)
        end
    end)
    display.job = job
    job.restoringView = request.validatedRestore == true and not self.guideDisplay
    job.viewportBuild, job.stepReserveMs = job.restoringView, .17
    rating:TagWork(job, "BiS List display", "prepared results or filters", target.key)
    return true
end

function UI:RenderEndgamePage(mode, selection, filters, prepare)
    local target = prepare or self.currentWorkspaceTarget
    if target then selection, filters = target.selection, target.filters end
    if selection.phase ~= "PR" or not self:HasIndexedGear() or not (C_Timer and C_Timer.After) then return false end
    local context = rating:GetGuideContext(selection.class, selection.spec, selection.phase, 60,
        filters.race or addon:GetPlayerRaceName(), filters.faction or addon:GetPlayerFactionName())
    if not context then return false end
    if target and target.unified then
        return self:RenderPreparedEndgame(target, rating:PackagedGuideContext(context), prepare)
    end
    local request
    if target then
        request = target.request
        if not request or request.state == "cancelled" then
            request = {workspaceTarget = target}
            target.request = request
        end
    else request = self:GetCachedViewQuery("endgame-" .. mode, function() return {} end) end
    local presentation = self.domainVersions and self.domainVersions.presentation or 0
    local view = mode == "planner" and "upgrades" or "bisList"
    request.owner = mode == "planner" and "Upgrades rows" or "BiS List rows"
    local function current()
        if target then return self:CanPrepareWorkspaceTarget(target) and target.request == request end
        return self.currentFilterPayload == filters and self:IsPreparationRequested() and not self.settingsSelection
            and self:GetViewKey() == view
            and (self.domainVersions.presentation or 0) == presentation and not self.slotComparison
    end
    if not target and (request.presentation ~= presentation or request.questRevision ~= self.questRevision) then
        if request.job then request.job:Cancel() end
        request.preview, request.previewThread = nil, nil
        if request.questRevision ~= self.questRevision then
            request.rows = nil
        end
        request.model, request.job, request.error, request.updateProgress, request.cacheChecked = nil, nil, nil, nil, nil
        request.presentation, request.questRevision = presentation, self.questRevision
    end
    if not request.updateProgress then
        request.updateProgress = self:NewUpdateProgress("steps", 2)
        if request.rows then request.updateProgress.completed = 1 end
    end
    if not prepare and not request.preview and not self.pendingNavigation and self.guideDisplay and self.renderModel
        and self.renderModel.endgame and self.renderModel.contextKey == self:GetNavigationContextKey()
        and self.guideDisplay.intent == (self.guideRequestSerial or 0) then
        request.preview = self.renderModel.sourceModel or self.renderModel
    end
    local checkSaved = not request.cacheChecked and rating:HasSavedViews()
    if not request.preview and not request.model and not prepare and not checkSaved then
        local allowance = mode == "phase" and not self.hasRenderedContent and self:IsWindowRequested() and 4 or 0.5
        local deadline = debugprofilestop and (debugprofilestop() + math.min(allowance,
            math.max(0, rating:GetFrameBudget() - rating:GetFrameSpent())))
        request.preview = stepPreview(request, deadline, function(checkpoint)
            local state = target and target.state or self:GetViewState()
            local referenceOnly = mode == "planner"
            local grouping = self:GetListGrouping(selection.tab, state, referenceOnly)
            local limit
            if not referenceOnly and grouping == "slot" and (not state.sort or state.sort == "rank" or state.sort == "stat_rank")
                and state.sortDirection ~= "desc" then
                local height = self.contentScroll and self.contentScroll:GetHeight() or 400
                limit = math.ceil(math.max(1, height) / self:GetDensityMetrics()) + 3
            end
            local rows = {}
            local groups, visited = addon:GetPhasePreviewRows(selection.class, selection.spec, selection.phase, filters, checkpoint, limit)
            for _, group in ipairs(groups) do
                for _, row in ipairs(group.items) do
                    if self:IsForeverBisCandidate(row, filters.faction or context.faction) then
                        if referenceOnly then
                            local reference = {planner_reference_only = true}
                            for key, value in pairs(row) do reference[key] = value end
                            row = reference
                        end
                        rows[#rows + 1] = row
                    end
                end
            end
            local model = self:BuildGroupedModel(rows, mode, grouping, referenceOnly and "Upgrades" or "BiS List", nil, target, checkpoint, visited)
            model.workspaceKey = target and target.key
            model.packed, model.endgame, model.guideContext = true, true, context
            model.referenceOnly = referenceOnly
            return model
        end)
        if not request.preview then
            self.refreshPending, self.pendingRefreshReason = true, "endgame preview"
            self:TrackViewUpdate(request, self.currentFilterPayload)
            return true
        end
    end
    if request.job and request.job.cancelled then request.job = nil end
    -- Give the first clickable page the whole interaction frame before ranking starts.
    local active = self.renderModel
    local activeSource = active and (active.sourceModel or active)
    if not request.model and not request.job and not request.error and (prepare or checkSaved or request.preview == activeSource) then
        local function build(checkpoint)
            local owned = filters.ownedItems
            local key = self:PreparedViewKey("endgame-" .. mode, selection, selection.phase, 60, filters, owned, nil, target)
            local restored, savedInputs = rating:GetSavedPreparedPage(owned, key, checkpoint, nil, "endgame-" .. mode)
            request.cacheChecked = true
            if restored and type(restored.entries) == "table" and restored.complete and self:CanPublishOwned(owned) then
                self:RestorePreparedListActions(restored)
                request.savedInputs = savedInputs
                request.updateProgress.completed = 2
                return restored
            end
            local inputs = rating:GetSavedInputs()
            request.savedInputs = inputs
            local rows = request.rows
            if not rows then
                if mode == "planner" then rows = addon:GetPlannerRows(selection.class, selection.spec, selection.phase, filters)
                else
                    rows = {}
                    for _, group in ipairs(addon:GetPhaseRows(selection.class, selection.spec, selection.phase, filters)) do
                        checkpoint()
                        for _, row in ipairs(group.items) do
                            if self:IsForeverBisCandidate(row, filters.faction or context.faction) then rows[#rows + 1] = row end
                        end
                    end
                end
                request.rows = rows
            end
            request.updateProgress.completed = 1
            request.waitingFor = rows.statsPending
            self:QueueStatLoads(request.waitingFor)
            local model
            if mode == "planner" then
                local actions = self:GetNextUpgradeActions(rows, target)
                model = self:BuildPlannerModel(rows, actions, target)
                model.hasActions = #actions > 0
            else
                local state = target and target.state or self:GetViewState()
                model = self:BuildGroupedModel(rows, "phase", state.groupBy or "slot", "BiS List", nil, target)
            end
            model.workspaceKey = target and target.key
            model.packed, model.endgame, model.complete, model.preparedOwned = true, true, true, owned
            request.updateProgress.completed = 2
            if not rows.statsPending or not next(rows.statsPending) then
                local function preparedCurrent() return target.current() and target.request == request end
                rating:QueuePreparedPage(owned, key, model, inputs, target and preparedCurrent or current)
            end
            return model
        end
        rating:StartPreparation(request, context.key .. "/" .. mode, build, current, function(model)
            request.model = model
            if not target then self:ScheduleRefresh(nil, "endgame rows ready") end
        end, prepare and 2 or 1)
    end
    if prepare then return true end
    self:PromoteWorkspaceRequest(request)
    self:TrackViewUpdate(request, self.currentFilterPayload)
    local model = request.model or request.preview
    if request.model then
        if mode == "planner" then
            self:SetUpgradeActionsAvailable(model.hasActions)
        end
        if model.rowCount == 0 and (mode == "planner" or #model.entries == 0) then
            model.emptyMessage = mode == "planner" and "No upgrade candidates match your gear and filters."
                or "No recommendations match this phase and filters."
        end
    end
    local staged = self.guideStage and self.guideStage.model
    if model and model ~= activeSource and model ~= (staged and (staged.sourceModel or staged)) then
        self:RenderListModel(model)
    end
    return true
end

function UI:ResolveGuidePreview(row)
    local context = row.guidePreview
    local filters = {}
    for key, value in pairs(row.guideFilters or self.currentFilterPayload or self:BuildFilterPayload()) do filters[key] = value end
    filters._guideTarget, filters.level = true, context.level
    filters.class, filters.race, filters.faction = context.class, context.race, context.faction
    filters._guideMarket = addon:GetGuideMarket(context.faction)
    local player = addon:GetTooltipPlayerContext()
    if player and player.class == context.class then filters._questAvailable = questAvailable end
    local full = addon:GetPackedGuideRow(context, row.slot, row.guideOrdinal, filters, false, context.level)
    if full then
        local advertised = row.matched_access_option and row.matched_access_option.source
        local actual = full.matched_access_option and full.matched_access_option.source
        if advertised and actual and (advertised.entity_name ~= actual.entity_name or advertised.type ~= actual.type) then
            local display = row.acquisition_display
            for _, route in ipairs(addon:GetLevelingActivityRows(full, filters, context.level)) do
                local option = route.matched_access_option and route.matched_access_option.source
                if option and option.entity_name == advertised.entity_name and option.type == advertised.type then
                    display = route.acquisition_display
                    break
                end
            end
            full.acquisition_display, full.matched_access_option = display, display.option
        end
        full.targetVerdict = row.targetVerdict or {kind = "reference", reference = true}
        return full
    end
    return row
end

function UI:RequestPackedGuideRows(context, filters, activity, prepare, target)
    local state = target and target.state or self:GetViewState()
    local key = table.concat({"targets", context.key, activity and "activities" or "items", state.sort or "", state.sortDirection or ""}, "/")
    local query
    if target then
        query = target.request or {slots = {}, workspaceTarget = target}
        target.request = query
    else query = self:GetCachedViewQuery(key, function() return {slots = {}} end) end
    local cache, player, owned = self.currentViewQueryCache, addon:GetTooltipPlayerContext(), filters.ownedItems or self.currentOwned
    if not target and query.owned and query.owned ~= owned then
        query = {slots = {}}
        cache[key] = query
    end
    local function active() return not target or self:IsWorkspaceTargetActive(target) end
    local function viewVisible() return active() and self:IsWindowRequested() end
    if active() then self.activePackedGuide = query end
    if not prepare and target then self:PromoteWorkspaceRequest(query) end
    if query.done or query.error or query.job and not query.job.cancelled then return query end
    if query.start then query.start(); return query end
    local packed = rating:GetPackedGuide(context)
    local scoped = {}
    for k, v in pairs(filters) do scoped[k] = v end
    scoped._guideTarget, scoped.class, scoped.race, scoped.faction = true, context.class, context.race, context.faction
    scoped.level, scoped._leveling = context.level, context.leveling
    scoped._guideMarket = addon:GetGuideMarket(context.faction)
    query.reference = not player or player.class ~= context.class
    query.readOnly = target and target.unified
    query.keepBackground = target ~= nil and not query.reference
    if not query.reference then scoped._questAvailable = questAvailable end
    local search = (filters.search or ""):match("^%s*(.-)%s*$")
    query.search = search ~= "" and search or nil
    scoped.search = query.search
    local slots, lookups, scope = {}, query.search and {}, {}
    for _, slot in ipairs(addon.slotOrder) do
        local data = packed[slot]
        if data and slotSelected(filters, slot) then
            slots[#slots + 1], scope[slot] = slot, data.indices
        end
        if lookups then
            local indices = data and data.indices or ((BigBiSListData.guide_index or {}).slots or {})[slot]
            if indices then lookups[#lookups + 1], scope[slot] = {slot, indices}, indices end
        end
    end
    query.updateProgress = query.updateProgress or (lookups and self:NewUpdateProgress("slots searched", #lookups, "Finding item")
        or self:NewUpdateProgress("slots", #slots))
    query.scopeSlots, query.slotStamps, query.scored, query.dirtySlots = scope, {}, {}, {}
    query.slotInputs = {}
    query.completedSlots, query.completedCount = query.slots, 0
    query.factRevision, query.contentRevision = 0, 0
    query.lookupId = tonumber(search:match("item:(%d+)"))
    query.context, query.sort, query.direction, query.owned = context, state.sort, state.sortDirection, owned
    query.questRevision, query.catalogRevision = self.questRevision, context.catalog.observedVersion
    local retry = self.targetRetry
    if retry and (not retry.query.done or retry.query.context ~= context or query.search or
        retry.query.activities and not activity or activity and not retry.query.activities or retry.query.sort ~= state.sort
        or retry.query.direction ~= state.sortDirection or retry.filters ~= filters and retry.owned ~= owned) then retry = nil end
    self.targetRetry = nil
    query.reuse = retry
    local function matches()
        if target then return target.current() and target.request == query end
        return self.currentViewQueryCache == cache and cache[key] == query and self.activePackedGuide == query
            and self.currentOwned == owned
            and self:GetViewKey() == "gearGuide" and self:IsLevelingActivityView() == activity
            and state.sort == query.sort and state.sortDirection == query.direction
    end
    local function current()
        if not matches() then return false end
        if target then return self:CanPrepareWorkspaceTarget(target) end
        return self:IsPreparationRequested()
    end
    query.owner = target and target.unified and "BiS List leveling rows" or "Gear Guide rows"
    query.matches = matches
    local function usesObservation(key, item, savedInputs)
        if query.lookupId == item.id then return true end
        if query.readOnly and (savedInputs and savedInputs.packagedRowsOnly or not savedInputs and not query.savedPersonal) then
            return false
        end
        if usesOwnedFact(query, item.id, {[key] = true}) then return true end
        for _, indices in pairs(scope) do
            if indices.lookup[key] then return true end
        end
        return false
    end
    if not query.search and not prepare and query.reference and not rating:HasSavedViews() then
        local previous = self.renderModel and self.renderModel.targetQuery
        local unfiltered = not activity and not filtered(scoped) and not any(scoped.slots)
        if unfiltered and previous and previous.openingMarket == scoped._guideMarket and previous.previewSlots
            and previous.openingAccess == self.currentAccess and previous.context == context
            and previous.questRevision == query.questRevision and previous.catalogRevision == query.catalogRevision
            and previous.reference == query.reference then
            query.previewSlots, query.previewThread = previous.previewSlots, nil
        elseif self.openingGuide and self.refreshStartedAt and C_Timer and C_Timer.After then
            local slots, destinations = stepPreview(query, debugprofilestop() + math.min(0.5,
                math.max(0, rating:GetFrameBudget() - rating:GetFrameSpent())), function(checkpoint)
                return previewRows(context, packed, scoped, activity, checkpoint)
            end)
            if not slots then self.refreshPending = true; return query end
            query.previewSlots, query.preview = slots, destinations
        else
            query.previewThread = nil
            query.previewSlots, query.preview = previewRows(context, packed, scoped, activity)
        end
        query.first = true
        if owned and owned.equippedOnly and not query.reference then
            if unfiltered then query.openingMarket, query.openingAccess = scoped._guideMarket, self.currentAccess end
            return query
        end
    end
    local priming = not self.renderModel or not self.renderModel.targetQuery
    local function pageKey()
        return self:PreparedViewKey("guide", context, context.phase, context.level, filters, owned,
            {activity, self.questLogSignature, target and target.referenceSlot or not target and self:GetLevelingReferenceSlot()}, target)
    end
    local function restore(progress, checkpoint, key)
        local revision = query.factRevision
        query.restoring = true
        local saved, inputs = rating:GetSavedPreparedPage(owned, key, checkpoint, {
            current = function() return current() and revision == query.factRevision end,
            usesObservation = usesObservation,
        }, "guide")
        local activities = saved and saved.activities
        if saved and activity and not saved.exact and not activities and type(saved.slots) == "table" then
            activities = finishActivities({slots = saved.slots, reference = query.reference}, player, context, checkpoint)
        end
        query.restoring, query.cacheChecked = nil, true
        if not saved or type(saved.slots) ~= "table" or type(saved.completedCount) ~= "number"
            or activity and not saved.exact and type(activities) ~= "table"
            or next(query.dirtySlots) or revision ~= query.factRevision or not current() or not self:CanPublishOwned(owned) then return end
        query.restoredInputs, query.lookupDone = inputs, true
        query.slots, query.completedSlots, query.validatedRestore = saved.slots, saved.slots, true
        query.savedPersonal = query.readOnly and not saved.packagedRowsOnly or nil
        query.lookupReason, query.comparisonDetail, query.exact = saved.lookupReason, saved.comparisonDetail, saved.exact
        query.activities, query.completedCount, query.reach = activities, saved.completedCount, saved.reach
        query.catalogRevision = context.catalog.observedVersion
        for slot, bucket in pairs(query.slots) do
            if not bucket.guideFreshness then
                -- Older records lack a shared freshness marker for their rows.
                bucket.guideFreshness = {}
                for _, row in ipairs(bucket.rows) do row.guideFreshness = bucket.guideFreshness end
                for _, row in ipairs(bucket.market and bucket.market.rows or {}) do row.guideFreshness = bucket.guideFreshness end
                for _, part in ipairs(query.activities and query.activities.ordered or {}) do
                    for _, row in ipairs(part.rows) do
                        if row.slot == slot then row.guideFreshness = bucket.guideFreshness end
                    end
                end
            end
            query.slotStamps[slot] = bucket.guideFreshness
        end
        for _, slot in ipairs(slots) do query.scored[slot] = true end
        progress.completed = progress.total
        query.contentRevision = query.contentRevision + 1
        return true
    end
    local function prepareInventory()
        if query.reference or not owned or query.inventoryReady then return end
        -- Discover shared worn and stored item facts before a slot starts
        -- using them. If they change during the scan, discard that inventory.
        local work = rating.work
        work.savedInputs, work.savedInventory = nil, nil
        repeat
            query.inventoryReady = true
            rating:ResolveOwnedInventory(owned)
            if not query.inventoryReady then rating.inventory, rating.contexts = nil, nil end
        until query.inventoryReady or not current()
    end
    local function lookup(progress, checkpoint)
        local foundSlots, reason = {}, nil
        progress.itemSlot, progress.itemsDone, progress.itemTotal = "Searching", 0, #lookups
        local native = query.lookupId and rating:GetTooltipItem(query.lookupId, search)
        for index, lookup in ipairs(lookups) do
            checkpoint()
            local slot, indices = unpack(lookup)
            local ordinal, identity, link = rating:FindGuideItem(context, indices, search, owned, slot)
            local found = identity and (native and native.facts or context.catalog.items[identity])
            if ordinal or found and (found.slot == slot or found.slot == "One Hand" and slot == "Main Hand") then
                local row = exactLookup(context, slot, ordinal, identity, search, scoped, player, owned, link, query.readOnly)
                if row then
                    local bucket = newBucket()
                    bucket.guideFreshness = {}
                    row.guideFreshness = bucket.guideFreshness
                    bucket.pending = row.targetVerdict.pending
                    self:QueueStatLoads(bucket.pending)
                    append(bucket, row)
                    foundSlots[slot], reason = bucket, row.lookupReason or reason
                end
            end
            progress.itemsDone = index
        end
        progress.itemTotal = nil
        return foundSlots, reason
    end
    local function score(slot, progress, checkpoint)
        local reused = query.reuse and not query.reuse.changed[slot] and query.reuse.query.slots[slot]
        if reused and not (reused.guideFreshness and reused.guideFreshness.stale) then
            query.slotStamps[slot] = reused.guideFreshness
            local inputs = query.reuse.query.slotInputs[slot]
            if not inputs then query.missingSavedInputs = true end
            return reused, inputs
        end
        local bucket, stamp = newBucket(), {}
        local inputs = rating:BeginSavedInputCollection()
        bucket.guideFreshness, query.slotStamps[slot] = stamp, stamp
        if activity then bucket.activities = {ordered = {}, byName = {}} end
        query.scoringSlot, query.scoringBucket, query.scoringInputs = slot, bucket, inputs
        visitTargets(context, packed[slot], scoped, query.search, player, owned, checkpoint, function(row, level)
            row.guideFreshness = stamp
            local verdict, reward = row.targetVerdict, rewardKey(row, context)
            local waiting = verdict.kind == "loading" or verdict.kind == "unavailable"
            if waiting then bucket.comparisonDetail = bucket.comparisonDetail or verdict.detail end
            if visible(verdict, query.search) or waiting and query.search then
                keep(targetBucket(bucket, row, scoped._guideMarket), row, reward)
            end
            if verdict.pending and next(verdict.pending) then
                bucket.pending = bucket.pending or {}
                for id in pairs(verdict.pending) do bucket.pending[id] = true end
            end
            if activity then
                checkpoint()
                for _, routed in ipairs(addon:GetLevelingActivityRows(row, scoped, level)) do
                    checkpoint()
                    local dest = activityEntry(bucket.activities, addon:GetActivityGroup(routed))
                    if visible(verdict) then keep(dest, routed, reward)
                    elseif waiting then dest.comparisonDetail = dest.comparisonDetail or verdict.detail end
                end
            end
        end, progress, query.readOnly)
        if not query.readOnly then selectTargets(bucket, focusedRoute(scoped), context, checkpoint, query.search) end
        bucket.rows = targetSort(self, bucket.rows, state, checkpoint, target)
        for index, row in ipairs(bucket.rows) do bucket.positions[row.stat_identity] = index end
        if bucket.market then
            local market = bucket.market
            if not query.readOnly then selectTargets(market, focusedRoute(scoped), context, checkpoint, query.search) end
            market.rows = targetSort(self, market.rows, state, checkpoint, target)
            for index, row in ipairs(market.rows) do market.positions[row.stat_identity] = index end
        end
        self:QueueStatLoads(bucket.pending)
        if not query.readOnly then
            for _, dest in ipairs(bucket.activities and bucket.activities.ordered or {}) do selectTargets(dest, true, context, checkpoint) end
        end
        if not query.readOnly and (not activity or target and target.unified) and not query.reference and not query.search and not bucket.rows[1] then
            local level = math.max(context.level, player.level)
            local personal = rating:GetContext(context.class, context.spec, level == 60 and "PR" or "LEVELING", level, owned)
            bucket.best = rating:GetGuideOwnedNames(personal, slot, level == player.level)
        end
        query.scoringSlot, query.scoringBucket, query.scoringInputs = nil, nil, nil
        return bucket, inputs
    end
    local function scoreAndAccept(slot, progress, checkpoint)
        if not query.readOnly then prepareInventory() end
        local bucket, inputs = score(slot, progress, checkpoint)
        if bucket.guideFreshness and bucket.guideFreshness.stale then return false end
        local completed = {}
        for key, previous in pairs(query.slots) do completed[key] = previous end
        completed[slot], query.dirtySlots[slot] = bucket, nil
        query.slots, query.completedSlots = completed, completed
        query.slotInputs[slot] = inputs
        if not query.scored[slot] then
            query.scored[slot], query.completedCount = true, query.completedCount + 1
            self:AdvanceUpdateProgress(progress)
        end
        query.contentRevision = query.contentRevision + 1
        return bucket
    end
    local function finish(checkpoint)
        local revision = query.factRevision
        local function valid() return current() and revision == query.factRevision end
        local function preparedCurrent() return matches() and revision == query.factRevision end
        local inputs = rating:BeginSavedInputCollection()
        local waiting, detail = {}, nil
        for _, slot in ipairs(addon.slotOrder) do
            local bucket = query.slots[slot]
            if bucket then
                for id in pairs(bucket.pending or {}) do waiting[id] = true end
                detail = detail or bucket.comparisonDetail
            end
        end
        local activities = activity and not query.exact and finishActivities(query, player, context, checkpoint)
        if not valid() then return false end
        query.activities, query.waitingFor, query.comparisonDetail = activities, waiting, detail
        local reachInputs
        if not query.search and not query.reference and player.level == context.level then
            self:RequestPackedReach(context, filters, target and query or nil)
            local reach = target and query.reachRequest or self.packedReach
            local work, priority = rating.work, rating.work.priority
            work.priority = 4
            while reach and reach.job and not reach.job.cancelled do
                checkpoint()
                coroutine.yield()
            end
            work.priority = priority
            if reach and reach.done and reach.savedInputs then
                reachInputs, query.reach = reach.savedInputs, reach.result
            end
        end
        if not valid() then return false end
        local identity = not query.missingSavedInputs and not next(waiting) and pageKey()
        if identity then
            -- Each accepted slot owns its evidence. A repair replaces that
            -- evidence before we build the single saved-view record.
            rating:MergeSavedInputs(inputs, query.restoredInputs, checkpoint)
            rating:MergeSavedInputs(inputs, query.lookupInputs, checkpoint)
            for _, slot in ipairs(slots) do rating:MergeSavedInputs(inputs, query.slotInputs[slot], checkpoint) end
            rating:MergeSavedInputs(inputs, reachInputs, checkpoint)
            for key, item in pairs(context.catalog.observed) do
                if item.statLink and item.nativeFacts and usesObservation(key, item) then
                    rating:TrackSavedNative({}, item.statLink, item.nativeFacts)
                end
            end
            if not valid() then return false end
            if self:CanPublishOwned(owned) then
                local savedSlots = {}
                for slot, bucket in pairs(query.slots) do
                    checkpoint()
                    local saved = {}
                    for field, value in pairs(bucket) do saved[field] = value end
                    if bucket.activities then
                        local shelves = {}
                        for index, part in ipairs(bucket.activities.ordered) do
                            shelves[index] = {name = part.name, rows = part.rows, comparisonDetail = part.comparisonDetail}
                        end
                        saved.activities = {ordered = shelves}
                    end
                    savedSlots[slot] = saved
                end
                inputs.packagedRowsOnly = query.readOnly and not query.savedPersonal or nil
                rating:QueuePreparedPage(owned, identity,
                    {slots = savedSlots, completedCount = query.completedCount, lookupReason = query.lookupReason,
                        comparisonDetail = detail, exact = query.exact, reach = query.reach, activities = query.activities,
                        packagedRowsOnly = inputs.packagedRowsOnly},
                    inputs, target and preparedCurrent or valid)
            end
        end
        return true
    end
    local function build(checkpoint)
        local progress = query.updateProgress
        if self.questLogSignature == nil and self.QuestStateChanged then self:QuestStateChanged() end
        if not query.restoredAttempted then
            -- A concurrent startup scan can learn unchanged owned facts and
            -- invalidate the query while it validates the saved page.
            if rating:HasSavedViews() then prepareInventory() end
            if not current() then return end
            query.restoredAttempted = true
            if restore(progress, checkpoint, pageKey()) then return end
        end
        if query.reference and not query.search and not query.previewSlots and not query.first and viewVisible() then
            query.previewSlots, query.preview = previewRows(context, packed, scoped, activity, checkpoint)
            query.first = true
            self:ScheduleRefresh(nil, "gear targets ready")
            coroutine.yield()
        end
        if lookups and (not query.lookupDone or query.exact) then
            while current() do
                prepareInventory()
                local revision = query.factRevision
                local inputs = rating:BeginSavedInputCollection()
                query.scoringLookup = true
                local found, reason = lookup(progress, checkpoint)
                query.scoringLookup = nil
                if revision == query.factRevision then
                    query.lookupDone, query.lookupInputs = true, inputs
                    query.slots, query.completedSlots, query.lookupReason = found, found, reason
                    query.dirtySlots, query.slotStamps = {}, {}
                    query.exact = next(found) and true or nil
                    if not query.exact then
                        progress.unit, progress.completed, progress.total, progress.stage = "slots", 0, #slots, nil
                        query.completedCount, query.scored = 0, {}
                        break
                    end
                    for slot, bucket in pairs(found) do query.slotStamps[slot] = bucket.guideFreshness end
                    progress.completed, query.completedCount = progress.total, progress.total
                    query.contentRevision = query.contentRevision + 1
                    if finish(checkpoint) then return end
                end
            end
        end
        if not progress.estimateFrom and not query.reuse and GetTime then progress.estimateFrom = GetTime() end
        for _, slot in ipairs(slots) do
            if not query.scored[slot] then
                local bucket = scoreAndAccept(slot, progress, checkpoint)
                query.state = "partial"
                if bucket and viewVisible() and (not activity or target and target.unified) and not query.search and not query.reference
                    and not (target and target.unified and self.openingGuide and any(self:GetFilters("Gear Guide").slots))
                    and (#bucket.rows > 0 or bucket.market and #bucket.market.rows > 0 or query.completedCount >= 3)
                    and current() then
                    query.first = true
                    self:ScheduleRefresh(nil, "gear targets ready")
                    coroutine.yield()
                end
            end
        end
        query.reuse = nil
        if next(query.dirtySlots) and self.statusRequest == query then self:UpdateStatusBar() end
        while current() do
            for _, slot in ipairs(slots) do
                if query.dirtySlots[slot] then scoreAndAccept(slot, progress, checkpoint) end
            end
            for slot in pairs(query.dirtySlots) do
                if not packed[slot] or not slotSelected(scoped, slot) then query.dirtySlots[slot] = nil end
            end
            if not next(query.dirtySlots) and finish(checkpoint) then return end
        end
    end
    local function ready()
        query.done, query.first, query.job, query.previewSlots = true, true, nil, nil
        query.repairing = nil
        query.questRevision, query.catalogRevision = self.questRevision, context.catalog.observedVersion
        query.awaitingPaint = viewVisible() and true or nil
        query.result = query.slots
        if not filtered(filters) and not query.reference and (not activity or target and target.unified) then
            self.lastGuideSelection = query
            if not any(filters.slots) then self.lastUnfilteredGuide = query end
        end
        if query.awaitingPaint and query.validatedRestore and target and self.currentWorkspaceTarget == target
            and self.currentFilterPayload and not self.hasRenderedContent and not (InCombatLockdown and InCombatLockdown())
            and rating:GetFrameSpent() < rating:GetFrameBudget() then
            self:RenderLevelingTab()
        elseif not priming and not target then self:ScheduleRefresh(nil, "gear targets ready") end
    end
    query.start = function()
        query.restoring, query.scoringLookup, query.scoringSlot, query.scoringBucket, query.scoringInputs = nil, nil, nil, nil, nil
        local savedViews = rating:HasSavedViews()
        local priority = target and (viewVisible() and 0 or 2) or savedViews and 0 or 1
        local job = rating:StartPreparation(query, key, build, current, ready, priority)
        job.restoringView = not query.restoredAttempted and savedViews
        priming = false
    end
    query.start()
    return query
end

local function pageEntryKey(entry)
    if entry.data then
        local data = entry.data
        return (entry.sectionKey or "") .. "/" .. (data.slot or "") .. "/" .. (data.stat_identity or tostring(data.item_id))
    end
    if entry.activityName then return "activity/" .. entry.activityName end
    return entry.sectionKey or entry.title or entry.text or entry.kind
end

local function sameGuideOrder(old, new)
    if old.rowCount ~= new.rowCount or #old.entries ~= #new.entries then return false end
    for index, entry in ipairs(old.entries) do
        local nextEntry = new.entries[index]
        if entry.kind ~= nextEntry.kind or entry.height ~= nextEntry.height then return false end
        if entry.kind == "span" then
            if entry.key ~= nextEntry.key or entry.count ~= nextEntry.count then return false end
            for i = 1, entry.count do
                if entry.get(i).stat_identity ~= nextEntry.get(i).stat_identity then return false end
            end
        elseif entry.kind ~= "note" and pageEntryKey(entry) ~= pageEntryKey(nextEntry) then return false end
    end
    return true
end

function UI:CancelGuideStage()
    local page = self.guideStage
    if not page then return end
    self.guideStage = nil
    for _, frame in ipairs(page.prepared) do
        frame:Hide()
        frame:ClearAllPoints()
        self:PoolRenderFrame(frame.__bigBisListRenderKind, frame)
    end
end

function UI:ResetGuidePublication()
    self:CancelGuideStage()
    self.guideRequestSerial = (self.guideRequestSerial or 0) + 1
    self.pendingGuideModel, self.guidePersonalized, self.lastGuideRender = nil, nil, nil
    if self.updateGuideButton then self.updateGuideButton:Hide() end
end

-- Keep the position and mouse owner. Only the item's evidence changes while
-- a newer list waits for the player in the footer.
function UI:UpdateGuideRowAdvice(frame, data)
    frame.boundData, frame.detailData, frame.iconButton.detailData = data, data, data
    frame.__bigBisBoundRenderEntry.data = data
    if frame.guideIdentityOnly then return end
    local view = self:GetLevelingGearView(data, "leveling")
    if not view then return end
    local text = view.today and self:GearRowText(view, data, frame.subText:GetWidth()) or ""
    local settings = addon:GetAccountDB().profile.tooltips
    local expanded = settings.compact == false or settings.showAllOnAlt and IsAltKeyDown and IsAltKeyDown()
    local changed = addon.Widgets:GearAdviceSignature(frame.gearAdvice, expanded) ~= addon.Widgets:GearAdviceSignature(view, expanded)
    frame.gearAdvice = view.today and view or nil
    frame.subText:SetTextColor(addon.Widgets:RecommendationColor(view))
    addon.Widgets:SetCellText(frame.subText, text, 1, 12, frame.subText:GetWidth())
    frame.subText:SetShown(text ~= "")
    local rank = frame.cells.stat_rank
    if rank then addon.Widgets:SetCellText(rank, view.strength or self:GetRowRecommendationText(data, "leveling") or "", 2, 13, rank:GetWidth()) end
    local route = frame.cells.acquisition
    if route then
        local step, zone = self:GetSourceNextStep(data)
        if step and zone and zone ~= "" and not step:find(zone, 1, true) then step = step .. "\n" .. zone end
        addon.Widgets:SetCellText(route, step or view.acquisition or "", 2, 13, route:GetWidth())
    end
    self:UpdateRowOwnership(frame, data)
    local owner = GameTooltip and GameTooltip:GetOwner()
    if changed and owner and (owner == frame.iconButton or owner == frame.cellHovers.stat_rank) then
        local generation = owner.__bigBisTooltipGeneration
        C_Timer.After(0, function()
            if self:IsCurrentRenderFrame(frame) and frame.boundData == data and GameTooltip:IsVisible()
                and owner.__bigBisTooltipGeneration == generation
                and GameTooltip:GetOwner() == owner then addon.Widgets:RefreshTooltipSection(GameTooltip) end
        end)
    end
end

local function holdGuidePage(ui, model)
    if ui.pendingGuideModel == model then return end
    ui.pendingGuideModel = model
    ui.updateGuideButton:Show()
    local query = model.targetQuery
    if model.guideComplete and query.factRevision == model.guideFactRevision then query.awaitingPaint = nil end
    ui:UpdateStatusBar()
    if model.endgame then return end
    local display = ui.renderModel
    local function current()
        return ui:IsWindowRequested() and ui.pendingGuideModel == model and ui.renderModel == display
            and (not query or query.matches() and query.factRevision == model.guideFactRevision)
    end
    local job = rating:QueueWork(1, function(checkpoint)
        local overrides = {}
        display.rowUpdates = overrides
        ui:VisitListEntries(display, 0, math.huge, function(entry)
            checkpoint()
            local old = entry.data
            if not old or not old.stat_identity then return end
            local bucket = model.guideSlots and model.guideSlots[old.slot]
            if bucket and display.guideSlots and display.guideSlots[old.slot] == bucket then return end
            local fresh = bucket and bucket.rows[bucket.positions[old.stat_identity]]
            if not fresh and bucket and bucket.market then fresh = bucket.market.rows[bucket.market.positions[old.stat_identity]] end
            if not fresh then
                fresh = {}
                for k, v in pairs(old) do fresh[k] = v end
                if fresh.guidePreview then fresh = ui:ResolveGuidePreview(fresh) end
                local stamp = bucket and bucket.guideFreshness or fresh.guideFreshness
                if not (stamp and stamp.stale) then
                    fresh.guideFreshness = stamp
                    fresh.targetVerdict = query and query.readOnly and {kind = "reference", reference = true}
                        or rating:GetGuideTargetVerdict(fresh, model.guideContext, addon:GetTooltipPlayerContext(), ui.currentOwned)
                end
            end
            overrides[old] = fresh
            for _, frame in ipairs(ui.activeRenderFrames or {}) do
                if frame.boundData and frame.boundData.stat_identity == old.stat_identity and frame.boundData.slot == old.slot then
                    ui:UpdateGuideRowAdvice(frame, fresh)
                end
            end
            if ui.selectedItemData and ui.selectedItemData.stat_identity == old.stat_identity then
                ui.selectedItemData = fresh
                if ui:IsInspectorVisible() then ui:RefreshDetails(fresh.item_id, fresh, ui.selectedItemMode) end
            end
        end)
    end, current)
    rating:TagWork(job, "Gear Guide advice update", "page changed under hover", "visible rows")
end

local function hoveredGuideEntry(ui)
    local display = ui.guideDisplay
    if not display then return end
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        local entry = frame.__bigBisBoundRenderEntry
        if entry and (entry.data or entry.activityName or entry.nextAction) and frame:IsVisible()
            and entry.bottom > display.offset and entry.top < display.offset + display.height
            and (frame.hovered or frame.IsMouseOver and frame:IsMouseOver()) then return frame, entry end
    end
end

local function wouldMovePointer(ui, page)
    local frame, old = hoveredGuideEntry(ui)
    if not frame then return false end
    local point = old.top - ui.guideDisplay.offset
    for _, entry in ipairs(page.entries) do
        if pageEntryKey(entry) == pageEntryKey(old) and math.abs(entry.top - page.offset - point) < 0.5 then return false end
    end
    return true
end

local function viewportHeight(ui, model)
    local height = ui.contentScroll:GetHeight()
    if model.columnMode and not ui.stickyHeaderMode then return height - ui.contentHeaderHost:GetHeight() - 4 end
    if not model.columnMode and ui.stickyHeaderMode then return height + ui.contentHeaderHost:GetHeight() + 4 end
    return height
end

local function moved(a, b) return math.abs(a - b) > 0.5 end

local function withGuideRowUpdate(model, entry)
    local updated = model.rowUpdates and model.rowUpdates[entry.data]
    if not updated then return entry end
    local copy = {}
    for key, value in pairs(entry) do copy[key] = value end
    copy.data = updated
    return copy
end

local function guideEntries(ui, model, top, bottom)
    local entries = {}
    ui:VisitListEntries(model, top, bottom, function(entry)
        if entry.bottom > top and entry.top < bottom then
            entries[#entries + 1] = withGuideRowUpdate(model, entry)
        end
    end)
    return entries
end

local function entryLayout(ui, display, entry)
    if entry.mode and entry.mode ~= display.model.columnMode then
        return ui:GetTableColumnLayout(display.width, entry.mode)
    end
    return display.layout
end

local function bindGuideFrame(ui, host, entry, layout, identityOnly, cachedOnly)
    local kind = entry.nextAction and "planner-action" or entry.kind
    if kind == "row" then kind = kind .. ":" .. entry.mode .. (layout.compact and ":compact" or ":wide") end
    local reuse = ui:AcquireRenderFrame(kind)
    local ok, frame = pcall(ui.BindListEntry, ui, host, entry, reuse, layout, identityOnly, cachedOnly)
    if (not ok or not frame) and reuse then
        reuse:Hide()
        reuse:ClearAllPoints()
        ui:PoolRenderFrame(kind, reuse)
    end
    if not ok then
        if host == ui.contentListLayer then
            for _, child in ipairs({host:GetChildren()}) do
                if child:GetParent() == host and child.__bigBisManaged and not ui.renderActiveMembership[child]
                    and not (ui.renderPoolMembership and ui.renderPoolMembership[child]) then
                    child:Hide()
                    child:ClearAllPoints()
                    ui:PoolRenderFrame(kind, child)
                end
            end
        end
        error(frame, 0)
    end
    if frame then frame.__bigBisListRenderKind = kind end
    return frame
end

local function trackGuideFrame(ui, display, frame, entry)
    frame.__bigBisBoundRenderModel, frame.__bigBisBoundRenderEntry = display.model, entry
    frame.__bigBisBoundRenderSerial = ui.renderModelSerial
    ui.renderActiveMembership[frame] = true
    display.byTop[entry.top] = frame
end

local function releaseGuideFrame(ui, frame)
    ui.renderActiveMembership[frame] = nil
    frame:Hide()
    frame:ClearAllPoints()
    ui:PoolRenderFrame(frame.__bigBisListRenderKind, frame)
end

local function selectGuideFrame(ui, frame)
    if frame.SetSelected and frame.boundData then
        frame:SetSelected(ui.selectedRowKey ~= nil and ui:GetRowKey(frame.boundData, frame.boundMode) == ui.selectedRowKey)
    end
end

local function collectGuideFrames(ui, display)
    local frames = {}
    for _, entry in ipairs(display.entries) do
        local frame = display.byTop[entry.top]
        if frame then frames[#frames + 1] = frame end
    end
    ui.activeRenderFrames = frames
    if ui.browseFocus then ui.browseFocus:Resolve() end
end

local function sameDisplayedEntry(first, second)
    if first == second then return true end
    if first.kind ~= second.kind or first.height ~= second.height then return false end
    if first.data then
        return first.data == second.data and first.mode == second.mode and first.availableAction == second.availableAction
    end
    if first.kind == "section" then
        return first.sectionKey == second.sectionKey and first.title == second.title
            and first.collapsed == second.collapsed and first.count == second.count
            and first.compareSlot == second.compareSlot and first.openComparison == second.openComparison
            and first.tieCount == second.tieCount and first.tiesExpanded == second.tiesExpanded
    end
    if first.kind == "note" then return first.text == second.text and first.tooltip == second.tooltip end
    return first.activate == second.activate and first.detail == second.detail and first.title == second.title
end

-- Native movement applies to every retained frame. Bind the new visible
-- identities on this draw, then fill cells and the offscreen buffer in slices.
function UI:UpdateGuideViewport(cachedOnly)
    if self.slotComparison or self.settingsSelection then return end
    local display, model = self.guideDisplay, self.renderModel
    if display and display.model == model then
        local scroll = self.contentScroll
        local offset, height = scroll:GetVerticalScroll(), scroll:GetHeight()
        local width = self:GetTableViewportWidth(self.contentListLayer)
        local resize = moved(display.width, width) or moved(display.height, height)
        if not display.buffered or resize or display.offset ~= offset then
            self:RunRenderTransaction(function()
                local layout = resize and self:GetTableColumnLayout(width, model.columnMode or "phase") or display.layout
                local bottom = offset + height
                local buffer = 120
                local entries = guideEntries(self, model, math.max(0, offset - buffer), bottom + buffer)
                local keep, released = {}, display.byTop
                for _, entry in ipairs(entries) do
                    local frame = released[entry.top]
                    if frame and layout.signature == display.layout.signature
                        and sameDisplayedEntry(frame.__bigBisBoundRenderEntry, entry) then
                        keep[entry.top], released[entry.top] = frame, nil
                    end
                end
                for _, frame in pairs(released) do releaseGuideFrame(self, frame) end
                display.byTop, display.entries, display.layout = keep, entries, layout
                display.offset, display.height, display.width = offset, height, width
                display.buffered, display.fill = nil, nil
                display.viewportRevision = (display.viewportRevision or 0) + 1
                local visible, buffered = {}, {}
                local ok, message = pcall(function()
                    for _, entry in ipairs(entries) do
                        local frame = keep[entry.top]
                        if entry.bottom > offset and entry.top < bottom then
                            if not frame then
                                frame = bindGuideFrame(self, self.contentListLayer, entry, entryLayout(self, display, entry),
                                    not cachedOnly, cachedOnly)
                            end
                            if frame then
                                trackGuideFrame(self, display, frame, entry)
                                self:QueueVisibleItemPresentation(frame)
                            end
                            if frame and frame.guideIdentityOnly then visible[#visible + 1] = entry end
                        else
                            if frame then trackGuideFrame(self, display, frame, entry) end
                            if not frame or frame.guideIdentityOnly then buffered[#buffered + 1] = entry end
                        end
                    end
                end)
                collectGuideFrames(self, display)
                if not ok then error(message, 0) end
                for _, entry in ipairs(buffered) do visible[#visible + 1] = entry end
                display.buffered, display.fill, display.fillIndex = true, #visible > 0 and visible or nil, 1
                display.fillCachedOnly = cachedOnly
            end)
        end
        if display.selected ~= self.selectedRowKey then
            display.selected = self.selectedRowKey
            for _, frame in ipairs(self.activeRenderFrames) do selectGuideFrame(self, frame) end
        end
    end
    if self.guideStage or display and display.fill then self:ScheduleGuidePaint() end
end

function UI:FillGuideViewport()
    local display = self.guideDisplay
    if not display or not display.fill then return end
    local start, spent, budget = debugprofilestop(), rating:GetFrameSpent(), rating:GetFrameBudget()
    local restoredPhase = display.restored and display.model.endgameDisplay and display.model.cachedOnly
    if restoredPhase and (display.publishedAt == GetTime() or not self:IsWindowRequested()) then return end
    local reserve = math.min(restoredPhase and .45 or .22, budget * .75)
    local realized = 0
    while display.fillIndex <= #display.fill do
        if C_Timer and C_Timer.After and spent + debugprofilestop() - start >= budget - reserve then break end
        local entry = display.fill[display.fillIndex]
        local frame = display.byTop[entry.top]
        if not frame then
            entry = withGuideRowUpdate(display.model, entry)
            frame = bindGuideFrame(self, self.contentListLayer, entry, entryLayout(self, display, entry), true, display.fillCachedOnly)
            if frame then
                trackGuideFrame(self, display, frame, entry)
                realized = realized + 1
            end
        end
        if frame and frame.guideIdentityOnly then self:FillDataRow(frame, true) end
        display.fillIndex = display.fillIndex + 1
    end
    if realized > 0 then
        collectGuideFrames(self, display)
        self:CountPerformance("realizedEntries", realized)
    end
    if display.fillIndex > #display.fill then display.fill = nil end
end

local function currentGuidePage(ui, model)
    model = model.sourceModel or model
    local query = model.targetQuery
    if model.workspaceKey then
        local target = ui.currentWorkspaceTarget
        local request = target and target.request
        local projection = model.endgameDisplay
        return target and target.key == model.workspaceKey and ui:IsWorkspaceTargetActive(target) and request
            and (request.model == model or request.result == model or request.preview == model)
            and (not projection or request.displayProjection == projection
                and projection.data == endgameDisplayData(ui, request) and projection.facts == request.factsRevision
                and projection.error == request.error and projection.revision == (ui.browseDisplayRevision or 0))
    end
    if not query then return true end
    if ui.activePackedGuide == query and query.owned then
        if query.owned ~= ui.currentOwned then return ui:CanPublishOwned(query.owned) end
        if ui.ownershipCheck and not ui:OwnedLocationsMatch(query.owned) then return false end
    end
    if query.workspaceTarget and (not ui:IsWorkspaceTargetActive(query.workspaceTarget)
        or ui.currentWorkspaceTarget ~= query.workspaceTarget) then return false end
    return query.matches() and model.guideFactRevision == query.factRevision
end

function UI:QueueGuidePage(model, apply)
    model = model.sourceModel or model
    apply = apply or model.cachedOnly
    local query = model.targetQuery
    if query and model.guideFactRevision == nil then
        model.guideFactRevision, model.guideComplete = query.factRevision, query.done
    end
    if not currentGuidePage(self, model) then return end
    model = self:ProjectListSections(model)
    local old, display = self.renderModel, self.guideDisplay
    local contextKey = self:GetNavigationContextKey()
    local intent = self.guideRequestSerial or 0
    local committed = not self.pendingNavigation and display and old and display.intent == intent and old.contextKey == contextKey
    local personal = model.guideComplete == true and self:GetViewKey() == "gearGuide"
    local updateFacts = not apply and committed and self.guidePersonalized and personal
    if updateFacts then
        if not sameGuideOrder(old, model) then
            self:CancelGuideStage()
            holdGuidePage(self, model)
            return
        end
    end
    local nativeOffset = self.contentScroll:GetVerticalScroll() or 0
    local nav = {scroll = nativeOffset}
    local pending = self.pendingNavigation
    local target = self.currentWorkspaceTarget
    local request = model.endgameRequest or query or (target and model.workspaceKey == target.key and target.request)
    local restored = model.validatedSearchRestore or request and request.validatedRestore
    local savedViewport = restored and not display and not pending and self:GetSavedPreparedViewport(contextKey)
    if savedViewport then nav = savedViewport
    elseif pending then nav = pending.restore and self.navigationStates and self.navigationStates[contextKey] or {scroll = 0}
    elseif display and old.contextKey == contextKey then nav = self:CaptureNavigationState()
    else nav.scroll = 0 end
    if not display then self:SetStickyHeaderMode(model.columnMode) end
    local height, width = viewportHeight(self, model), self:GetTableViewportWidth(self.contentListLayer)
    local offset = self:GetNavigationOffset(model, nav, height)
    if model.revealAvailableRow and model.rowCount > 0 and offset == 0 and (not display or pending) then
        -- Empty slot headings still offer Compare. Keep the first matching row
        -- reachable on the initial filtered viewport after the priority line takes its space.
        self:VisitListEntries(model, 0, math.huge, function(entry)
            if entry.kind == "row" then
                if entry.top >= height then
                    offset = self:GetNavigationOffset(model, {scroll = entry.bottom - height}, height)
                end
                return false
            end
        end)
    end
    local layout = self:GetTableColumnLayout(width, model.columnMode or "phase")
    local page = {model = model, navigation = nav, offset = offset, nativeOffset = nativeOffset, height = height,
        width = width, layout = layout, intent = intent, entries = guideEntries(self, model, offset, offset + height),
        prepared = {}, frames = {}, claimed = {}, index = 1, viewportRevision = display and display.viewportRevision,
        automatic = committed and (personal or model.targetQuery and model.targetQuery == old.targetQuery
            or model.endgame and model.complete) and old ~= model and not apply,
        personal = personal, apply = apply, updateFacts = updateFacts, restored = restored, savedViewport = savedViewport}
    self:CancelGuideStage()
    if page.automatic and wouldMovePointer(self, page) then
        if model.endgameRequest then model.endgameRequest.awaitingPaint = nil end
        holdGuidePage(self, model)
        return
    end
    self.pendingGuideModel = nil
    if self.updateGuideButton then self.updateGuideButton:Hide() end
    self.guideStage = page
    if not query then
        if not model.endgameRequest then
            page.updateProgress = self:NewUpdateProgress("rows", #page.entries)
            page.updateProgress.title = "Showing results"
        end
    end
    if self.guidePainting or model.endgameDisplay and not rating:HasFrameBudget() then self:ScheduleGuidePaint()
    else self:PaintGuidePage() end
    if page.updateProgress or query then self:UpdateStatusBar() end
end

function UI:ScheduleGuidePaint(nextFrame)
    local frame = nextFrame and GetTime and GetTime()
    if self.packedPaintPending then
        if frame then self.packedPaintPending.notBeforeFrame = frame end
        return
    end
    local job = rating:QueueWork(0, function()
        self.packedPaintPending = nil
        self:PaintGuidePage()
    end, function() return self:IsPreparationRequested() end, nil, false, function(job)
        if self.packedPaintPending == job then self.packedPaintPending = nil end
        if job.state == "failed" then self:ReportGearWorkFailure(job.error) end
    end)
    self.packedPaintPending = job
    job.notBeforeFrame = frame
    job.restoringView = not self.guideDisplay and self.guideStage and self.guideStage.restored
    job.viewportBuild = job.restoringView
    local display = not self.guideStage and self.guideDisplay
    if not frame and display and display.restored and display.model.endgameDisplay and display.model.cachedOnly then
        job.notBeforeFrame = display.publishedAt
    end
    rating:TagWork(job, "Guide painting", "page ready", self:GetViewKey())
end

function UI:PaintGuidePage()
    if self.guidePainting or self.publishingGuide or self.slotComparison or self.settingsSelection then return end
    self.guidePainting = true
    local ok, message = pcall(function()
        if self.guideStage then self:PaintGuideSlice() end
        self:FillGuideViewport()
    end)
    self.guidePainting = nil
    if not ok then
        self.publishingGuide = nil
        self:CancelGuideStage()
        local display = self.guideDisplay
        if display then
            display.buffered, display.fill = nil, nil
            collectGuideFrames(self, display)
        end
        if self.guideStagingLayer then
            for _, child in ipairs({self.guideStagingLayer:GetChildren()}) do
                if child:GetParent() == self.guideStagingLayer then
                    child:Hide()
                    if child.__bigBisManaged then self:PoolRenderFrame(child.__bigBisListRenderKind or "row", child) end
                end
            end
        end
        if self.openingGuide and not self.refreshInProgress then self:GuideOpenFailed(message)
        else error(message, 0) end
    end
    local display = self.guideDisplay
    if display and display.fill and self:IsWindowRequested() then self:ScheduleGuidePaint(true) end
end

function UI:PaintGuideSlice()
    if self.publishingGuide or not (self:IsPreparationRequested() or self.preparingLoginPage) then return end
    local page, display = self.guideStage, self.guideDisplay
    if not currentGuidePage(self, page.model) then
        self:CancelGuideStage()
        self:UpdateStatusBar()
        return
    end
    if self:ProjectListSections(page.model) ~= page.model then
        return self:QueueGuidePage(page.model, page.apply)
    end
    self:CountPerformance("guidePaintSlices")
    local scroll = self.contentScroll
    local offset = scroll:GetVerticalScroll() or 0
    local height = viewportHeight(self, page.model)
    local width = self:GetTableViewportWidth(self.contentListLayer)
    if page.viewportRevision ~= (display and display.viewportRevision)
        or moved(page.nativeOffset, offset) or moved(page.width, width) or moved(page.height, height) then
        self:CountPerformance("guidePaintRestarts")
        return self:QueueGuidePage(page.model, page.apply)
    end
    if not self.guideStagingLayer then
        self.guideStagingLayer = CreateFrame("Frame", nil, self.contentChild)
        self.guideStagingLayer:SetAllPoints(self.contentListLayer)
        self.guideStagingLayer:Hide()
    end
    local host, start = self.guideStagingLayer, debugprofilestop and debugprofilestop()
    local spent = rating:GetFrameSpent()
    if not rating.dispatching and not self.addonTimingStarted and self.refreshStartedAt and start then
        spent = spent + start - self.refreshStartedAt
    end
    -- Leave room for the refresh bookkeeping and the background work sharing
    -- this interaction frame; a paint can finish on the next frame.
    local firstRestored = not display and page.restored
    local paintBudget = rating:GetFrameBudget()
    local buildReserve = page.model.endgameDisplay and math.min(.35, paintBudget / 3) or 0
    -- Replacing a visible page can verify ownership and release the old
    -- rows during the commit. Keep those costs in the ordinary allowance.
    local publishReserve = display and math.min(.55, paintBudget * .5) or 0
    local buildHeadroom = display and math.min(publishReserve + .16, paintBudget * .60) or 0
    local reserve = math.max(buildReserve, buildHeadroom)
    while page.index <= #page.entries do
        if C_Timer and C_Timer.After and start and spent + debugprofilestop() - start >= paintBudget - reserve then break end
        local entry = page.entries[page.index]
        local prior = display and display.byTop[entry.top]
        local reused = prior and prior.__bigBisBoundRenderEntry
        if reused then
            local same = sameDisplayedEntry(reused, entry)
                or entry.data and page.updateFacts and pageEntryKey(reused) == pageEntryKey(entry)
            if page.claimed[prior] or not same or display.layout.signature ~= page.layout.signature
                or reused.height ~= entry.height or prior.guideIdentityOnly then prior = nil end
        end
        local frame = prior
        if prior then
            page.claimed[prior] = true
        else
            frame = bindGuideFrame(self, host, entry, entryLayout(self, page, entry), nil, page.model.cachedOnly)
            if not frame then self:CancelGuideStage(); return end
            page.prepared[#page.prepared + 1] = frame
        end
        page.frames[page.index], page.index = frame, page.index + 1
    end
    if self.guideStage ~= page then return end
    if moved(scroll:GetVerticalScroll(), page.nativeOffset) then
        self:QueueGuidePage(page.model, page.apply)
    elseif page.index > #page.entries then
        if (display or page.model.endgame) and start and C_Timer and C_Timer.After
            and (not firstRestored or paintBudget <= 0.5)
            and spent + debugprofilestop() - start >= paintBudget - publishReserve
            and (display or not page.commitDeferred) then
            page.commitDeferred = true
            self:ScheduleGuidePaint(true)
        elseif page.automatic and wouldMovePointer(self, page) then
            self:CancelGuideStage()
            holdGuidePage(self, page.model)
        else self:PublishGuidePage(page) end
    else self:ScheduleGuidePaint(true) end
    if start and not self.refreshInProgress then self:RecordAddonTime("visible rows", debugprofilestop() - start) end
end

function UI:PublishGuidePage(page)
    local query = page.model.targetQuery
    local owned = query and query.owned or page.model.preparedOwned
    local unchanged = page.model.cachedOnly and owned == self.currentOwned and not self.ownershipCheck
    if not currentGuidePage(self, page.model) or owned and not unchanged and not self:CanPublishOwned(owned) then
        self:CancelGuideStage()
        self:UpdateStatusBar()
        return
    end
    if page.model.emptyMessage then
        self:CancelGuideStage()
        if query and page.model.guideComplete then query.awaitingPaint = nil end
        if page.model.endgameRequest then page.model.endgameRequest.awaitingPaint = nil end
        self:RenderEmpty(page.model.emptyMessage)
        self:UpdateStatusBar()
        return
    end
    self.publishingGuide = page
    self.guideStage = nil
    if page.savedViewport then self.savedViewportApplied = true end
    local pointed, oldEntry = hoveredGuideEntry(self)
    local model, old = page.model, self.activeRenderFrames or {}
    local endgameRequest = model.endgameRequest
    if endgameRequest then
        endgameRequest.firstPartial = nil
        if model.complete then endgameRequest.awaitingPaint = nil end
    end
    if model.actionsAvailable ~= nil then self:SetUpgradeActionsAvailable(model.actionsAvailable) end
    self:RenderListModel(model)
    self.renderActiveMembership, page.byTop = {}, {}
    for index, frame in ipairs(page.frames) do
        local entry = page.entries[index]
        if page.updateFacts and entry.data and page.claimed[frame] and frame.boundData ~= entry.data then
            self:UpdateGuideRowAdvice(frame, entry.data)
        end
        if pointed and entry.data and oldEntry.data and not entry.nextAction and entry.data.stat_identity
            and pageEntryKey(entry) == pageEntryKey(oldEntry) and pointed ~= frame
            and pointed.__bigBisListRenderKind == frame.__bigBisListRenderKind then
            frame:Hide()
            self:PoolRenderFrame(frame.__bigBisListRenderKind, frame)
            frame = self:CreateDataRow(self.contentListLayer, -entry.top, entry.data, entry.mode, pointed,
                entry.rowHeight, true, page.layout, nil, model.cachedOnly, entry.availableAction)
            page.frames[index] = frame
        elseif frame:GetParent() ~= self.contentListLayer then frame:SetParent(self.contentListLayer) end
        trackGuideFrame(self, page, frame, entry)
        selectGuideFrame(self, frame)
    end
    for _, frame in ipairs(old) do
        if not self.renderActiveMembership[frame] then releaseGuideFrame(self, frame) end
    end
    self.activeRenderFrames = page.frames
    if self.browseFocus then self.browseFocus:Resolve() end
    page.selected = self.selectedRowKey
    page.frames, page.prepared, page.claimed, page.navigation = nil, nil, nil, nil
    page.textMeasurements = nil
    page.publishedAt = GetTime and GetTime()
    self.guideDisplay, self.publishingGuide = page, nil
    if query and model.guideComplete then query.awaitingPaint = nil end
    if page.personal then self.guidePersonalized = true end
    if self.openingGuide then self:FinishGuideOpen() end
    self:UpdateStatusBar()
    if self.viewportStarted then
        local stats = self:GetPerformanceStats()
        stats.firstViewportMs = debugprofilestop() - self.viewportStarted
        stats.firstRowsMs = stats.firstViewportMs
        self.viewportStarted, self.firstRowsStarted = nil, nil
    end
    self:CountPerformance("realizedEntries", #self.activeRenderFrames)
    self:UpdateGuideViewport(model.cachedOnly)
    local projection = model.endgameDisplay
    if model.endgame and not model.complete and (not model.unified
        or projection and endgameDisplayData(self, endgameRequest) ~= projection.data) then
        self:ScheduleRefresh(nil, "endgame preview")
    end
end

local function projectGuideBuckets(ui, query, filters, target, catalog, exact)
    local state = ui:GetViewState(target.tab)
    if query.done and not catalog and not exact and not filtered(filters) and not any(filters.slots)
        and not filters.hideWorseThanOwned and (not filters.situation or filters.situation == "all")
        and state.sort == "stat_rank" and state.sortDirection ~= "desc" then return query end
    local initial = query.previewSlots or (query.done and query.slots or query.completedSlots) or {}
    local projected, seen, lookup = {}, {}, {}
    for _, row in ipairs(exact or {}) do lookup[row.stat_identity] = row end
    for _, slot in ipairs(addon.slotOrder) do
        local bucket = initial[slot]
        if bucket then
            local projectedBucket = newBucket()
            projectedBucket.pending, projectedBucket.guideFreshness = bucket.pending, bucket.guideFreshness
            projectedBucket.exclusions = bucket.exclusions
            projected[slot] = projectedBucket
            local added = {}
            local function add(row, destination)
                local identity = row.stat_identity
                if added[identity] then return end
                local searched = lookup[identity]
                if searched then
                    -- pairs skips __index on a saved exact row that still holds only identity fields.
                    if not rating:HydrateSavedRow(searched) then return end
                    local matched = {}
                    for key, value in pairs(searched) do matched[key] = value end
                    matched.acquisition_display = row.acquisition_display
                    matched.matched_access_option = row.matched_access_option
                    row = matched
                end
                append(destination, row)
                added[identity], seen[identity] = true, true
            end
            for _, row in ipairs(projectRows(bucket.rows, filters, target.phase)) do
                add(row, projectedBucket)
            end
            if bucket.market then
                local market = newBucket()
                for _, row in ipairs(projectRows(bucket.market.rows, filters, target.phase)) do
                    add(row, market)
                end
                projectedBucket.market = market
            end
            if focusedRoute(filters) or any(filters.sourceTypes) or filters.sourceType and filters.sourceType ~= "all" then
                for _, activity in ipairs(bucket.activities and bucket.activities.ordered or {}) do
                    for _, row in ipairs(projectRows(activity.rows, filters, target.phase)) do
                        add(row, projectedBucket)
                    end
                end
            end
            if (filters.search or "") == "" then
                projectedBucket.best, projectedBucket.comparisonDetail = bucket.best, bucket.comparisonDetail
            end
            if not slotSelected(filters, slot) and #projectedBucket.rows == 0
                and not (projectedBucket.market and #projectedBucket.market.rows > 0) then projected[slot] = nil end
        end
    end
    if catalog or exact then
        for _, row in ipairs(projectRows(includeCatalogResults({}, catalog, exact), filters, target.phase)) do
            if not seen[row.stat_identity] then
                local slot = row.slot == "One Hand" and "Main Hand" or row.slot
                projected[slot] = projected[slot] or newBucket()
                append(projected[slot], row)
                seen[row.stat_identity] = true
            end
        end
    end
    local function sortBucket(bucket)
        if state.sort == "stat_rank" and state.sortDirection ~= "desc" then return end
        bucket.rows = targetSort(ui, bucket.rows, state, nil, target)
        for index, row in ipairs(bucket.rows) do bucket.positions[row.stat_identity] = index end
    end
    for _, bucket in pairs(projected) do
        sortBucket(bucket)
        if bucket.market then sortBucket(bucket.market) end
    end
    return setmetatable({slots = projected, completedSlots = projected, previewSlots = query.previewSlots and projected or false,
        displayProjection = true, search = filters.search ~= "" and filters.search or false,
        lookupReason = exact and #exact == 1 and exact[1].lookupReason or query.lookupReason}, {__index = query})
end

local function projectActivities(source, context, filters, phase)
    if not filtered(filters) and not any(filters.slots) and not filters.hideWorseThanOwned
        and (not filters.situation or filters.situation == "all") then return source end
    local activities = {ordered = {}, byName = {}, context = context, targets = true,
        reference = source.reference, pending = source.pending}
    for _, prior in ipairs(source.ordered) do
        local rows = projectRows(prior.rows, filters, phase)
        if #rows > 0 or prior.comparisonDetail and not (filtered(filters) or any(filters.slots)) then
            local dest = activityEntry(activities, prior.name)
            dest.comparisonDetail = prior.comparisonDetail
            for _, row in ipairs(rows) do
                append(dest, row)
                activityLoot(dest, rewardKey(row, context))
            end
        end
    end
    return summarizeActivities(activities, source.batch and source.batch.playerLevel, context.spec)
end

local function projectReach(source, filters)
    if not source then return end
    local groups = {}
    local hasActions
    for index, prior in ipairs(source) do
        local actions, rows = {}, {}
        groups[index] = actions
        for _, action in ipairs(prior) do rows[#rows + 1] = action.row end
        local visible = {}
        for _, row in ipairs(projectRows(rows, filters, "LEVELING")) do
            visible[row.copyIdentity or gearIdentity(row)] = true
        end
        for _, action in ipairs(prior) do
            if visible[action.row.copyIdentity or gearIdentity(action.row)] then
                actions[#actions + 1] = action
                hasActions = true
            end
        end
    end
    return hasActions and groups or nil
end

function UI:RenderLevelingTopThree(query, target, context, filters, title)
    local previous, revision = query.topThreeDisplay, self.browseDisplayRevision or 0
    if previous and previous.revision == revision and previous.facts == query.factRevision
        and (previous.job or previous.model and (self.renderModel == previous.model
            or self.renderModel and self.renderModel.sourceModel == previous.model
            or self.pendingGuideModel == previous.model or self.guideStage and self.guideStage.model == previous.model)) then return end
    if previous and previous.job then previous.job:Cancel("guide pick display changed") end
    local display = {revision = revision, facts = query.factRevision}
    query.topThreeDisplay = display
    local function current()
        return self:IsWindowRequested() and self:IsWorkspaceTargetActive(target) and target.request == query
            and query.topThreeDisplay == display and query.factRevision == display.facts
            and (self.browseDisplayRevision or 0) == revision and self:TopThreeActive(self.currentFilterPayload or {})
    end
    local job = rating:QueueWork(0, function(checkpoint)
        local model = self:NewListRenderModel()
        model.packed, model.unified, model.columnMode = true, true, "leveling"
        model.guideContext, model.guideFilters, model.guideComplete = context, filters, true
        model.targetQuery, model.guideFactRevision, model.cachedOnly = query, query.factRevision, true
        self:AddListRenderEntry(model, {kind = "note", text = title, height = 22})
        local slots = rating:GetPackedGuide(context)
        local state = self:GetViewState(target.tab)
        for _, slot in ipairs(addon.slotOrder) do
            checkpoint()
            local data = slotSelected(filters, slot) and slots[slot]
            if data then
                local scoped = {}
                for key, value in pairs(filters) do scoped[key] = value end
                scoped._guideTarget, scoped.class, scoped.faction, scoped.race = true, context.class, context.faction, context.race
                scoped._leveling, scoped.level, scoped._guideMarket = true, context.level, addon:GetGuideMarket(context.faction)
                local player = addon:GetTooltipPlayerContext()
                if player and player.class == context.class then scoped._questAvailable = questAvailable end
                local page = rating:GetGuideTargetPage(data, context.level, "picks")
                local posted, examined, rows = {}, {}, {}
                local function add(ordinal)
                    if examined[ordinal] then return end
                    examined[ordinal] = true
                    local row = addon:GetPackedGuideRow(context, slot, ordinal, scoped, true, context.level)
                    local access = row and row.acquisition_display
                    if not row or not row.stat_rank.rank or row.guide_route_level ~= context.level or not access
                        or access.status ~= "ready" or not access.source_match then return end
                    local bucket = query.validatedRestore and query.slots[slot]
                    local prior = bucket and bucket.positions and bucket.rows[bucket.positions[row.stat_identity]]
                    local market = not prior and bucket and bucket.market
                    if market and market.positions then prior = market.rows[market.positions[row.stat_identity]] end
                    row.targetVerdict = prior and prior.targetVerdict or {kind = "reference", reference = true}
                    row.preparedLoss = prior and prior.preparedLoss
                    local eligible = projectRows({row}, scoped, target.phase, nil, checkpoint)[1]
                    if eligible then
                        rows[#rows + 1] = eligible
                        return eligible.stat_rank.rank
                    end
                end
                for i = 1, page and page.count or 0 do
                    checkpoint()
                    local ordinal = page.at(i)
                    posted[data.indices.keys[ordinal]] = true
                    add(ordinal)
                end
                if #rows < 3 then
                    local all = rating:GetGuideTargetPage(data, context.level)
                    local cutoff
                    for i = 1, all and all.count or 0 do
                        checkpoint()
                        local ordinal = all.at(i)
                        if cutoff and not examined[ordinal] then
                            local placement = rating:GetPackedGuideEntry(context, slot, data.indices.keys[ordinal])
                            if placement and placement.rank and placement.rank > cutoff then break end
                        end
                        local rank = add(ordinal)
                        if rank and #rows == 3 then cutoff = rank end
                    end
                end
                local expanded = target.expandedTopThree and target.expandedTopThree[slot]
                local picks, tied = topThreePicks(rows, function(row)
                    return posted[gearIdentity(row)] and 1 or 2, row.stat_rank.rank
                end, expanded, checkpoint)
                local section = self:AddListSection(model, wornHeading(slot, target.owned), "leveling", nil, slot)
                section.compareSlot, section.compareMode = slot, "leveling"
                section.tieSlot, section.tieCount, section.tiesExpanded = slot, tied, expanded
                picks = targetSort(self, picks, state, checkpoint, target)
                for _, row in ipairs(picks) do self:AddListRow(model, row, "leveling") end
                self:AddListGap(model, 6)
            end
        end
        if model.rowCount == 0 then model.emptyMessage = "No guide picks match your filters." end
        return model
    end, current, function(model)
        display.model = model
        self:RenderListModel(model)
    end, nil, function(job)
        display.job = nil
        if job.state == "failed" and current() then self:ReportGearWorkFailure(job.error) end
    end)
    display.job = job
    rating:TagWork(job, "Top 3 leveling display", "guide picks or filters", target.key)
end

function UI:RenderPackedGuide(context, filters, title, prepare, target)
    local activity = target and target.activity or not target and self:IsLevelingActivityView() == true
    local unified = target and target.unified
    if unified and self.drawingBrowseDisplay and (not target.request or target.request.state == "cancelled") then return end
    if prepare and unified and not self.hasRenderedContent and self:IsWindowRequested()
        and self:IsWorkspaceTargetActive(target) and rating:HasSavedViews() then
        -- The remembered exact item has its own saved dependencies. Start its
        -- validation while the Guide and window are still preparing.
        local search = self:GetFilters(target.tab).search or ""
        if searchIdentity(search) then self:GetBrowseSearchRows(target, context, search) end
    end
    local query = self:RequestPackedGuideRows(context, filters, activity, prepare, target)
    if prepare then return end
    if unified then activity = self:IsLevelingActivityView() end
    self:TrackViewUpdate(query, self.currentFilterPayload)
    local catalog, exact, savedSearch
    if unified then
        filters = self.currentFilterPayload or filters
        catalog, exact = self:GetBrowseSearchRows(target, context, filters.search or "")
        if filters.search and filters.search ~= "" then activity = false end
        local search = target.search
        -- A Guide bucket can finish before the exact lookup. Its generic
        -- row lacks the requested item link. Search completion redraws it.
        if search and search.exactLookup and search.job and not exact then return end
        savedSearch = search and search.exactLookup and search.validatedRestore and exact and #exact > 0
    end
    -- A slot-filtered first page can already have all its visible rows
    -- while the reference query finishes the other groups. Bind it once.
    if unified and not query.done and not query.previewSlots and self.openingGuide
        and any(filters.slots) and not query.search and not self.guideDisplay then return end
    if unified and self:TopThreeActive(filters) then
        if query.done or not rating:HasSavedViews() then self:RenderLevelingTopThree(query, target, context, filters, title) end
        return
    end
    if query.previewThread and not savedSearch then return end
    local reach = query.reach
    if not self.drawingBrowseDisplay and query.done and query.cacheChecked and not query.validatedRestore and not query.search and not reach then
        reach = self:RequestPackedReach(context, target and target.filters or filters, target and query or nil)
    end
    if not savedSearch and not query.done and not query.previewSlots and not query.first
        and not (self:IsWindowRequested() and (query.completedCount or 0) > 0 and not activity and not query.search) then return end
    if activity and query.activities and not query.done then return end
    local existing = self.renderModel
    if not query.done and query.repairing and existing and existing.targetQuery == query then return end
    if not savedSearch and not query.done and existing and existing.targetQuery ~= query and existing.packed
        and existing.contextKey == self:GetNavigationContextKey()
        and (not query.previewSlots or self.guideDisplay and self.guideDisplay.intent == (self.guideRequestSerial or 0)) then
        return
    end
    local density = self:GetDensityMetrics()
    local last = self.lastGuideRender
    local displayRevision = self.browseDisplayRevision or 0
    local completedGroups, factRevision, complete = query.completedCount or 0, query.factRevision, query.done
    if last and last.query == query and last.done == query.done and last.completedGroups == completedGroups
        and last.contentRevision == query.contentRevision and last.factRevision == query.factRevision
        and last.reach == reach and last.density == density
        and (not unified or last.displayRevision == displayRevision and last.catalog == catalog and last.exact == exact) then return end
    self.lastGuideRender = {query = query, done = query.done, completedGroups = completedGroups, reach = reach, density = density,
        contentRevision = query.contentRevision, factRevision = query.factRevision, displayRevision = displayRevision,
        catalog = catalog, exact = exact}
    if unified then
        local available = reach and (#(reach[1] or {}) + #(reach[2] or {}) + #(reach[3] or {}) > 0)
        self:SetUpgradeActionsAvailable(available == true)
        if not filters.search or filters.search == "" then
            reach = projectReach(reach, filters)
            if available and self:GetViewState(target.tab).availableNow then
                local model = self:NewListRenderModel()
                model.packed, model.guideContext, model.guideFilters = true, context, filters
                model.targetQuery, model.guideComplete = query, query.done
                model.cachedOnly = self.drawingBrowseDisplay == true or query.validatedRestore == true
                if reach then self:AddWithinReach(model, nil, "guide", reach)
                else model.emptyMessage = "No available upgrades match your filters." end
                self:RenderListModel(model)
                return
            end
        else reach = nil end
    end
    if query.exact then title = title .. " · Exact item lookup" end
    if not query.exact then
        local guideOnly = query.previewSlots or query.reference or query.readOnly and not query.savedPersonal
        title = title .. (guideOnly and " · Guide picks for " or " · Targets for ") .. context.spec
    end
    if activity and not query.exact then
        local activities = query.done and query.activities or query.preview
        if unified and activities and #activities.ordered > 0 then
            activities = projectActivities(activities, context, filters, target.phase)
        end
        if activities and #activities.ordered > 0 then
            self:RenderLevelingActivities({}, self:GetSelection(), context.level, filters, "No activities offer an upgrade at this level.",
                title, true, activities, reach, query, factRevision)
        else
            local model = self:NewListRenderModel()
            model.packed, model.guideContext, model.guideFilters, model.targetQuery = true, context, filters, query
            model.guideFactRevision, model.guideComplete = factRevision, complete
            self:AddListRenderEntry(model, {kind = "note", text = title, height = 22, tooltip = guideExplanation})
            if reach then self:AddWithinReach(model, nil, "activities", reach) end
            local message = not query.done and (query.readOnly and "Preparing guide picks…" or "Comparing gear…")
                or (query.reference or query.readOnly and not query.validatedRestore) and "No matching activities"
                or query.comparisonDetail
                or ("No known upgrades from activities at Level " .. context.level)
            self:AddListRenderEntry(model, {kind = "note", height = 28, text = message})
            self:RenderListModel(model)
        end
        return
    end
    local projection = unified and projectGuideBuckets(self, query, filters, target, catalog, exact) or query
    -- The exact search page has its own validated dependencies. Its results
    -- can be shown while the offscreen Guide buckets continue restoring.
    if savedSearch and projection ~= query then projection.done = true end
    local model = self:BuildPackedGuideModel(context, filters, title, projection, reach)
    model.targetQuery, model.completedGroups = query, completedGroups
    model.exactSearch = exact ~= nil and #exact > 0
    model.validatedSearchRestore = savedSearch == true
    model.guideFactRevision, model.guideComplete = factRevision, complete
    model.cachedOnly = self.drawingBrowseDisplay == true or query.validatedRestore == true or model.validatedSearchRestore
    self:RenderListModel(model)
end

function UI:GetPackedFilterAvailability(selection, phase, filters)
    local target = self.currentWorkspaceTarget
    if not (target and target.unified) then target = nil end
    local context = target and target.signature or self:GetNavigationContextKey()
    local inputs = target or self.currentFilterPayload
    if target then filters = target.filters end
    local cached = self.lastPackedFacetContext == context and self.lastPackedFilterAvailability
        or {sourceTypes = {}, zones = {}, costs = {}, vendors = {}, reputations = {}, costLabels = {}, vendorLabels = {}}
    local version = self.domainVersions and self.domainVersions.availability
    local request = self.facetPreparation
    if request and request.inputs == inputs and request.context == context and request.version == version
        and request.state ~= "cancelled" then return request.result or cached end
    if not self.filterDrawerOpen then return cached end
    request = {inputs = inputs, filters = filters, context = context, version = version, lastValid = cached, owner = "Guide filters"}
    self.facetPreparation = request
    local function current()
        local matches = target and self:IsWorkspaceTargetActive(target)
            or not target and self.currentFilterPayload == inputs and self:GetNavigationContextKey() == context
        return self.facetPreparation == request and self.frame and self.frame:IsShown() and self.filterDrawerOpen
            and matches
            and (self.domainVersions and self.domainVersions.availability) == version
    end
    rating:StartPreparation(request, context .. "/" .. tostring(version), function(checkpoint)
        local guide = self.renderModel and self.renderModel.guideContext
        if not guide or guide.class ~= selection.class or guide.spec ~= selection.spec or guide.level ~= filters.level then
            guide = rating:GetGuideContext(selection.class, selection.spec, phase, filters.level, filters.race, filters.faction)
        end
        if target and target.unified then guide = rating:PackagedGuideContext(guide) end
        local slots = guide and rating:GetPackedGuide(guide)
        if not slots then return addon:GetFilterAvailabilitySnapshot(selection.class, selection.spec, phase, selection.tab, filters) end
        local player, scoped = addon:GetTooltipPlayerContext(), {}
        for key, value in pairs(filters) do scoped[key] = value end
        scoped.class, scoped.race, scoped.faction, scoped._guideTarget = guide.class, guide.race, guide.faction, true
        scoped._guideMarket = addon:GetGuideMarket(guide.faction)
        if player and player.class == guide.class then scoped._questAvailable = questAvailable end
        local function visit(base, collect)
            local search = base.search and base.search ~= "" and base.search
            for _, slot in ipairs(addon.slotOrder) do
                local prepared = target and target.request and target.request.done and target.request.slots[slot]
                if prepared then
                    for _, row in ipairs(prepared.rows) do checkpoint(); collect(row, row.guide_route_level) end
                    for _, row in ipairs(prepared.market and prepared.market.rows or {}) do
                        checkpoint(); collect(row, row.guide_route_level)
                    end
                elseif slotSelected(base, slot) and slots[slot] then
                    visitTargets(guide, slots[slot], base, search, player, self.currentOwned, checkpoint, function(row, level)
                        if visible(row.targetVerdict) then collect(row, level) end
                    end, nil, target and target.unified)
                end
            end
        end
        return addon:GetFilterAvailabilitySnapshot(selection.class, selection.spec, phase, selection.tab, scoped, visit)
    end, current, function(snapshot)
        self.currentAvailabilitySnapshot, self.lastPackedFilterAvailability, self.lastPackedFacetContext = snapshot, snapshot, context
        for _, control in ipairs({self.sourceDropdown, self.zoneDropdown, self.costDropdown, self.vendorDropdown, self.reputationDropdown}) do
            if control.RefreshOpenMenu then control:RefreshOpenMenu() end
        end
    end, 2)
    return cached
end

-- Raid evidence is separate from the PR Guide. Never use an item's catalog
-- position, a token or the existence of an encounter as a recommendation.
local function raidRoute(route)
    if route.description then
        local note=route.reportedSeller and ("\nReported seller · "..route.reportedSeller.." · Current stock unverified") or ""
        return "Wowhead · "..route.description..note
    end
    local parts = {}
    for _, field in ipairs({"activity", "encounter", "method", "quest", "reputation", "recipe", "unlock", "requirement"}) do
        if route[field] then parts[#parts + 1] = route[field] end
    end
    return table.concat(parts, " · ")
end

-- The price is a current claim. This seller is only a lead from a
-- previous offer at the same price, never evidence of stock or access.
function UI:ReportedVendorStep(row)
    local path = row and row.raidRoute
    if row and row.discoveryPending and path and path.wowhead and path.price and path.reportedSeller
        and not path.verified and not path.reputation and not path.standing and row.discoveryRoute == raidRoute(path) then
        return "Wowhead price · " .. path.price, "Check with " .. path.reportedSeller ..
            " (reported seller). Stock and unlock requirements unconfirmed."
    end
end

-- Stable order within each evidence level. A matching seller or quest
-- remains first only if it also passes the active source filters.
local function playerRaidPaths(paths, side)
    if not paths[2] or not side then return paths end
    local matching = false
    for _,route in ipairs(paths) do
        if route.side == side then matching = true; break end
    end
    if not matching then return paths end
    local ordered = {}
    for _,verified in ipairs({true,false}) do
        for _,same in ipairs({true,false}) do
            for _,route in ipairs(paths) do
                if (route.verified == true) == verified and (route.side == side) == same then
                    ordered[#ordered+1] = route
                end
            end
        end
    end
    return ordered
end

local function tierRow(key, selection, route, pending, description)
    local indexes = BigBiSListData.runtime_indexes
    local record = indexes.discovery[key]
    local reviewed = indexes.raid.acquisitions and indexes.raid.acquisitions[key]
    if not record and reviewed then
        record = {reviewed.name, reviewed.slot, reviewed.quality, reviewed.held ~= nil}
    end
    if not record and indexes.raid.guides then
        local item = indexes.raid.guides.items[key]
        if item then
            local quality = ({"common", "uncommon", "rare", "epic", "legendary"})[item[3]]
            record = {item[1], item[2], quality, not addon:RaidConfirmed(key), item[4]}
        end
    end
    if not record then return end
    local id = tonumber(key:match("^%d+"))
    local tier = BigBiSListData.runtime_indexes.raid
    if tier.quarantine[tostring(id)] then return end
    local rules = tier.restrictions[key]
    if rules then
        local notes = {description}
        if rules.classes then notes[#notes + 1] = table.concat(rules.classes, ", ") end
        if rules.required_level then notes[#notes + 1] = "Requires level " .. rules.required_level end
        if rules.starts_quest then notes[#notes + 1] = "Starts quest #" .. rules.starts_quest end
        if rules.skill then notes[#notes + 1] = "Skill #" .. rules.skill .. " · " .. (rules.skill_rank or "") end
        if rules.faction_id then notes[#notes + 1] = "Faction #" .. rules.faction_id .. " · " .. (rules.standing or "") end
        description = table.concat(notes, "\n")
    end
    return {class = selection.class, spec = selection.spec, phase = "raid-1", item_id = id,
        stat_identity = key, variant_id = key ~= tostring(id) and key or nil,
        name = record[1], slot = record[2], quality = record[3], item_link = record[5] or "item:" .. key,
        raidRoute = route, catalogOnly = true, discoveryOnly = true,
        discoveryPending = pending or record[4] and not (route and route.source and addon:RaidConfirmed(key)),
        discoveryRoute = description, acquisition_display = {source_label = route and route.encounter or "Unknown loot",
            location_label = route and route.activity or "Unconfirmed"}, source_summary = description}
end

local function applies(classes, class)
    for _, name in ipairs(classes or {}) do if name == class then return true end end
    return false
end

function UI:TierProgress(group, owned, class)
    if group.classes and #group.classes > 0 and not applies(group.classes, class) then return end
    local indexes = BigBiSListData.runtime_indexes
    local progress = {owned = 0, equipped = 0, missing = 0, pieces = {}, bonuses = {}}
    local seen = {}
    for _, piece in ipairs(group.pieces) do
        local key = piece.key
        local record = indexes.discovery[key]
        local verified = false
        for _, route in ipairs(indexes.raid.routes[key] or {}) do verified = verified or route.verified end
        local rules = indexes.raid.restrictions[key]
        if verified and record and not record[4] and not seen[key] and not indexes.raid.tokens[key]
            and not indexes.raid.quarantine[key:match("^%d+")]
            and (not rules or not rules.classes or applies(rules.classes, class))
            and piece.status == "verified" and (not piece.classes or applies(piece.classes, class)) then
            seen[key] = true
            local state = owned.variants and owned.variants[key]
            if state ~= "equipped" and state ~= "bag" and state ~= "bank" then state = nil end
            local equipped = state == "equipped"
            if equipped then progress.equipped = progress.equipped + 1 end
            if state then progress.owned = progress.owned + 1 else progress.missing = progress.missing + 1 end
            progress.pieces[#progress.pieces + 1] = {key = key, state = state or "missing", piece = piece}
        end
    end
    for _, bonus in ipairs(group.bonuses) do
        if bonus.status == "verified" then
            local remaining = bonus.count - progress.equipped
            if remaining > 0 then progress.nextCount = progress.nextCount or remaining end
            progress.bonuses[#progress.bonuses + 1] = (remaining <= 0 and "Active" or "Potential")
                .. " · " .. bonus.count .. " pieces · " .. bonus.text
        end
    end
    return progress
end

local function raidPurposes(class, spec)
    local first = rating:GetEndgamePurpose(class, spec)
    return first, first == "survival" and "threat" or "throughput"
end

function UI:RaidMissingSlots(outfit)
    local missing = {}
    for i, position in ipairs(outfit.missing) do
        missing[i] = "#" .. position
        for _,slot in ipairs(addon:GetEquipmentSlotDefinitions()) do
            if slot.inventorySlotId == position then
                missing[i] = slot.label:gsub("^Finger", "Ring")
                break
            end
        end
    end
    return table.concat(missing, ", ")
end

-- The slot used for browsing need not be the slot displaced by a legal swap.
local function comparisonOwned(ui)
    local target=ui.currentWorkspaceTarget
    local check=target and target.request and target.request.upgradeScope
    if check and check.target==target and check.reference and target.owned==ui.currentOwned then
        return check.reference.owned
    end
    return ui.currentOwned
end

local function wornReference(ui, label)
    if not label then return end
    for _,slot in ipairs(addon:GetEquipmentSlotDefinitions()) do
        if slot.label:gsub("^Finger", "Ring")==label then return ui:WornSlotLabel(slot, comparisonOwned(ui)) end
    end
    return label
end

local function setNote(result)
    local text
    addon.Widgets:AddSetThresholds(function(line)
        text = text and (text .. "\n" .. line) or line
    end, result)
    return text
end

local function withSetNote(text, note)
    return note and (text .. "\n" .. note) or text
end

-- Keep the stored reason stable for restored pages. A raid rank and a
-- personal score have different sources. RaidSwap uses the level-60 PR model.
local function raidConcern(why)
    if why=="Pre-Raid stat weights uncertain" then
        return "Pre-Raid model · Gains may not outweigh losses"
    end
    return why
end

function UI:RaidPurposeText(swap, detailed)
    local values = swap.purposes
    local tank = values.survival ~= nil or values.threat ~= nil
        or swap.setsByPurpose and (swap.setsByPurpose.survival or swap.setsByPurpose.threat)
    local function describe(id, label)
        local value = values[id]
        local points = value and rating:EstimateSwapPoints(value)
        if not points then
            local why=swap.holds and swap.holds[id]
            if not detailed then
                return label .. (isTradeoff(why) and " varies" or " on hold")
            end
            return withSetNote(label .. " · "..(raidConcern(why) or "No reliable estimate"), swap.setsByPurpose and swap.setsByPurpose[id])
        end
        if not detailed then return label .. " " .. points:gsub(" points$", "") end
        local old = swap.replacementsByPurpose and swap.replacementsByPurpose[id]
        local reference = swap.reference or wornReference(self, old)
        return withSetNote(label .. " " .. points .. (reference and " vs " .. reference or " vs best owned"),
            swap.setsByPurpose and swap.setsByPurpose[id])
    end
    if tank then return describe("survival","Survival") .. "\n" .. describe("threat","Threat") end
    return describe("sustained","Sustain") .. "\n" .. describe("throughput","Throughput")
end

local function withTradeoff(ui, row, advice, reference)
    if not reference or ui.ownershipUpdating or not ui.currentOwned then return advice end
    local equipped = comparisonOwned(ui).equippedSlots
    for _,slot in ipairs(addon:GetEquipmentSlotDefinitions()) do
        local copy = equipped and equipped[slot.key]
        if copy and copy.slotId == slot.inventorySlotId and slot.label:gsub("^Finger", "Ring") == reference then
            local before = addon.ForeverItemDisplays:ReviewedComparisonFacts(copy.item_id, copy.item_link)
            local after = addon.ForeverItemDisplays:ReviewedComparisonFacts(row.item_id, row.item_link)
            if not after or after.key ~= row.stat_identity or not before or before.slot ~= after.slot then return advice end
            local tradeoff = addon.Widgets:BaseStatTradeoff(before, after)
            return tradeoff and (advice .. "\n" .. tradeoff) or advice
        end
    end
    return advice
end

function UI:CheckedRaidAdvice(row, link)
    if self.ownershipUpdating or not row.stat_identity or rating:NormalizeLink(row.item_id, link) ~= row.stat_identity then return end
    if row.comparison then
        local state = self.slotComparison
        if not state or state.raidOwned ~= self.currentOwned or state.raidPurpose ~= self:GetRaidBrowsePurpose(state) then return end
        for _,candidate in ipairs(state.rows or {}) do
            if row == candidate then return self:RaidSwapText(row) end
        end
        return
    end
    local target = self.currentWorkspaceTarget
    local request = target and target.request
    local scope = request and request.upgradeScope
    if not scope or not scope.raid or scope.target ~= target or target.owned ~= self.currentOwned or request.repairing
        or scope.revision ~= self.browseDisplayRevision or scope.facts ~= request.factsRevision
        or scope.scoring ~= addon.ForeverScoring.revision then return end
    if not target.current() or scope.states and scope.states[row.stat_identity] ~= "compared"
        and not row.raidSetNote then return end
    local result = scope.results[row.stat_identity]
    if result and (row.raidPurposes == result or (row.raidDelta or row.raidSetNote) and row.raidDelta == result.delta
        and row.raidReplaces == result.replaces and row.raidSetNote == result.setNote) then
        return self:RaidSwapText(row)
    end
end

local function raidEstimate(ui, row, delta)
    local text = rating:EstimateSwapPoints(delta)
    if not row.class or not row.spec then return text end
    local _, label = rating:GetEndgamePurpose(row.class, row.spec, ui:GetRaidBrowsePurpose(row))
    return label .. " " .. text
end

function UI:RaidSwapText(row)
    if row.slot ~= "Acquisition" then
        if row.comparison and row.comparison.purposes then
            return self:RaidPurposeText(row.comparison, true)
        elseif row.comparison and row.comparison.score_delta then
            return withSetNote(raidEstimate(self, row, row.comparison.score_delta)
                .. " vs " .. (row.comparison.reference or "best owned"), row.comparison.setNote)
        elseif row.comparison then
            return withSetNote("No reliable estimate for this reference", row.comparison.setNote)
        elseif row.raidPurposes then
            local swap, reference = row.raidPurposes
            local advice = self:RaidPurposeText(swap, true)
            for purpose in pairs(swap.purposes) do
                local slot = swap.replacementsByPurpose and swap.replacementsByPurpose[purpose]
                if not slot or reference and slot ~= reference then return advice end
                reference = slot
            end
            return withTradeoff(self, row, advice, reference)
        elseif row.raidDelta then
            if row.raidReplaces == nil and not row.raidSetNote then
                return raidEstimate(self, row, row.raidDelta) .. " vs best owned\nExact swap not saved · Choose a reference in Compare"
            end
            local reference = row.raidReplaces and (" · Replaces " .. wornReference(self, row.raidReplaces)) or " vs best owned"
            local advice = withSetNote(raidEstimate(self, row, row.raidDelta) .. reference, row.raidSetNote)
            return withTradeoff(self, row, advice, row.raidReplaces)
        elseif row.raidSetNote then
            return withSetNote("No reliable estimate", row.raidSetNote)
        elseif row.raidReason then
            local facts=rating:GetPublishedFacts(row.stat_identity)
            local missing=facts and facts.missing_effects
            if missing and #missing>0 then return "Cannot compare yet · "..table.concat(missing," · ") end
            local reason=raidConcern(row.raidReason)
            if reason~=row.raidReason and row.class and row.spec then
                local purpose=self:GetRaidBrowsePurpose(row)
                if purpose~="both" then
                    local _, label=rating:GetEndgamePurpose(row.class,row.spec,purpose)
                    reason=label.." · "..reason
                end
            end
            if row.slot then return withTradeoff(self,row,reason,row.slot) end
            return reason
        elseif not addon.ForeverItemDisplays:ReviewedComparisonFacts(row.item_id, row.item_link) then
            return "Personal comparison unavailable · Exact stats or effects unverified"
        end
    end
end

function UI:RaidGuideDetails(row, evidenceOnly)
    local lines = {}
    local confirmed = addon:RaidConfirmed(row.stat_identity)
    if not evidenceOnly then lines[1] = self:RaidSwapText(row) end
    local known = addon.Widgets:KnownItemStats(row.item_id, row.item_link)
    if known then lines[#lines+1] = known end
    for _, publisher in ipairs({"Wowhead", "Method", "Icy Veins"}) do
        local page = addon:GetRaidPage(row.class, row.spec, publisher)
        local items = addon:RaidGuideClaims(row.class, row.spec, publisher)[row.stat_identity]
        if not items then
            lines[#lines+1] = publisher .. " · " .. (page and page.gap or "No matching entry")
        else
            local seen = {}
            for _, claim in ipairs(items) do
                local label = addon:RaidGuideLabel(claim, confirmed)
                if claim.reported then label = label .. " · Guide lists " .. claim.reported end
                if not seen[label] then
                    lines[#lines+1], seen[label] = label, true
                    for _, id in ipairs(claim.token or {}) do
                        local key = tostring(id)
                        local token = BigBiSListData.runtime_indexes.raid.tokens[key]
                        local owned = self.currentOwned or {}
                        local state = owned.variants and owned.variants[key] or owned[id]
                        lines[#lines+1] = "Token #" .. key .. " · " .. (state or "not seen") .. " · "
                            .. (token and token.quest or "Quest unknown") .. " · Exchange unconfirmed"
                    end
                end
            end
            lines[#lines+1] = (page.revision or "Revision unavailable") .. " · " .. page.url
        end
    end
    return lines
end

local function eligibleRank(claim, class)
    if claim.kind ~= "ranked" or claim.conditional or not addon:RaidConfirmed(claim.identity) then return false end
    local rules = BigBiSListData.runtime_indexes.raid.restrictions[claim.identity]
    return not rules or not rules.classes or applies(rules.classes, class)
end

-- Browsing worn equipment must not request a comparison or use a bare ID
-- when an exact link, physical position or publisher is unavailable.
function UI:WornGuideGrade(definition, copy, selection, purpose, outfit, faction)
    if self.ownershipUpdating or not self.currentOwned then return "Checking" end
    if not copy then
        local unread = self.currentOwned.unreadableEquipmentSlots
        return unread and unread[definition.key] and "Unknown" or "Empty"
    end
    -- Leveling has no publisher grade. Show the actual physical slot
    -- without borrowing the Pre-Raid rank or scoring a passive sheet.
    if self:IsLevelingMode() then return definition.label:gsub("^Finger","Ring"), nil end
    local id, position = copy.item_id, definition.inventorySlotId
    local key = rating:NormalizeLink(id, copy.item_link)
    if not key or copy.slotId ~= position or rating:IsUnresolvedVariant(id, key) then return "Unknown" end
    local class, spec = selection.class, selection.spec
    local claim,ordinal
    if selection.phase=="raid-1" then
        claim = addon:RaidGuidePick(class, spec, key, nil, outfit and outfit.number, purpose, faction, position)
        if not claim then
            local page=addon:GetRaidPage(class,spec)
            if not page or page.gap then return "No data" end
            if not outfit and not page.hasRanks then return "No ranks" end
            for _, missing in ipairs(outfit and outfit.missing or {}) do
                if missing==position then return "Unknown" end
            end
            return outfit and "Outside" or "Unranked"
        end
        ordinal=not outfit and claim.kind=="ranked" and claim.order or nil
        if outfit then return claim.choice and "Alternative" or "In outfit", claim end
        if claim.conditional then return "Conditional", claim, ordinal end
    else
        claim,ordinal=addon:PublishedWornPick(class,spec,key,id,definition,faction,purpose,self:GetFilters().situation)
        if not claim then return "Unranked" end
        if claim.condition or claim.kind~="ranked" then return "Conditional", claim, ordinal end
    end
    return claim.guide_rank or claim.grade, claim, ordinal
end

function UI:BindRaidClaim(row, claim, page)
    if not claim or not row or row.stat_identity ~= claim.identity or row.item_id ~= claim.item then return end
    if row.slot ~= claim.slot then
        local hand = {["One Hand"]=true, ["Main Hand"]=true, ["Off Hand"]=true}
        if not hand[row.slot] or not hand[claim.slot] then return end
        row.slot = claim.slot
    end
    row.raidClaim, row.source_url = claim, page.url
    local confirmed = not row.discoveryPending and addon:RaidConfirmed(row.stat_identity)
    row.raidGuideText = addon:RaidGuideLabel(claim, confirmed)
    if not confirmed then
        local tier = BigBiSListData.runtime_indexes.raid
        local facts = self:AcquisitionLines(tier, row.stat_identity)
        row.acquisition_display.source_label = row.raidRoute and row.raidRoute.wowhead and row.raidRoute.encounter
            or facts and facts[1] or "Unconfirmed"
    end
    if claim.reported then row.discoveryRoute = row.discoveryRoute .. "\nGuide lists " .. claim.reported end
    if confirmed and eligibleRank(claim, row.class) then
        row.published_pick, row.catalogOnly, row.discoveryOnly = claim, false, false
    end
end

-- The prepared page holds only independent, exact numerical outcomes. Route
-- eligibility, publisher grades and ownership labels are projected on display.
-- This screen reads only indexed facts. Native reads and evaluation belong
-- to the interruptible comparison worker, never to a row or paper-doll paint.
function UI:ScreenRaidItem(row, check)
    local key = row.stat_identity
    local tier = BigBiSListData.runtime_indexes.raid
    local guide = tier.guides.items[key]
    local rules = tier.restrictions[key]
    local facts = rating:GetPublishedFacts(key)
    local classes = rules and rules.classes
    local restricted = classes and not applies(classes,row.class) and classes
        or facts and facts.classes and not applies(facts.classes,row.class) and facts.classes
    if restricted then
        return "excluded", #restricted>0 and table.concat(restricted,"/").." only" or "Class ineligible"
    end
    if guide and guide[5] or facts and facts.excluded then return "excluded","Reference only" end
    local player = check.player
    local level = rules and rules.required_level or facts and facts.level
    if player and level and level > player.level then return "excluded","Level " .. level end
    if not player or player.class ~= row.class then return "held","Preview only" end
    if player.level < 60 then return "held","Level 60 preview" end
    local inventory = check.target and check.target.owned
    if not inventory or inventory.inventoryIncomplete or inventory.bagsIncomplete or inventory.equippedOnly
        or next(inventory.unreadableEquipmentSlots or {}) then return "held","Check inventory" end
    if row.ownership_state == "equipped" then return "equipped","Equipped" end
    if player.spec ~= row.spec and not check.reference then return "held","Need "..row.spec.." gear" end
    if not facts and not tier.guides.native[key] then return "held","Stats needed" end
    if facts then
        if facts.has_random_stats then return "held","Exact roll needed" end
        if next(facts.missing_effects or {}) then
            return "held",facts.missing_effects[1]=="Set bonuses" and "Set effect" or "Effect needed"
        end
    end
    local result = check.results[key]
    if completedAdvice(result) then return "compared" end
    if result and result.setNote then return "held","Set change" end
    local wait = check.attempted and check.attempted[key]
    if wait then
        if wait=="Not for "..row.spec then return "excluded",wait end
        return wait=="Pending" and "pending" or "held", wait
    end
    return "remaining","Not checked"
end

-- Value for this character and where to get the item are independent.
-- A useful unranked piece belongs in the open list even if the route
-- is provisional. It still earns no acquisition or publisher credit.
local function personalAlternative(result)
    if not result then return false end
    if result.setNote or result.setsByPurpose or result.delta and result.delta>=0 then return true end
    for _,n in pairs(result.purposes or {}) do if n>=0 then return true end end
    return false
end

function UI:IncludeRaidItem(row, filters, state, check)
    if not check or not filters.guideOnly or (filters.search or "") ~= ""
        or filters.alternativeSlots and filters.alternativeSlots[row.slot] or state.groupBy~="slot" then return true end
    if row.slot=="Acquisition" then return false end
    local key = row.stat_identity
    if check.states[key]=="excluded" then return false end
    if row.raidClaim then return true end
    if check.states[key]=="equipped" then return true end
    if check.states[key]=="compared" then return row.personalAlternative end
    row.raidTradeoff=isTradeoff(check.reasons[key])
    row.raidNeedsFacts=not row.raidTradeoff
    return true
end

function UI:RaidCheckScope(selection, filters)
    local target = self.currentWorkspaceTarget
    if not target or target.phase ~= "raid-1" or target.tab ~= "By Slot"
        or target.selection.class~=selection.class or target.selection.spec~=selection.spec then return end
    self.browseDisplayRevision = self.browseDisplayRevision or 0
    local revision = BigBiSListData.runtime_indexes.discovery_revision
    local request = target.request or {state="ready"}
    target.request, request.factsRevision = request, revision
    local key = self:PreparedViewKey("checked-upgrades", selection, "raid-1", 60,
        filters, target.owned, "raid/1", target)
    local check = request.upgradeScope
    if not check or check.key ~= key or check.facts ~= revision or check.scoring ~= addon.ForeverScoring.revision then
        check = {target=target, facts=revision, key=key, scoring=addon.ForeverScoring.revision, results={}, raid=true}
        if key then restoreChecks(check,function() end,target.current) end
        request.upgradeScope = check
    end
    if not check.job then
        self:ResetGearChecks(check)
        check.player = addon:GetTooltipPlayerContext()
        if check.player and check.player.class == selection.class and check.player.spec ~= selection.spec then
            local context=rating:GetContext(selection.class, selection.spec, "PR",60,target.owned)
            check.reference=context and rating:GearReferenceContext(context,check.player)
        else check.reference=nil end
        check.rows, check.seen, check.revision = {}, {}, self.browseDisplayRevision
        check.hasEstimate,check.unchecked,check.hasPurposes=nil,nil,nil
    end
    return check
end

function UI:ProjectRaidCheck(row, filters, check, state)
    if not check or row.slot == "Acquisition" then return not state.availableNow end
    local key = row.stat_identity
    if not check.job and not check.seen[key] then
        check.seen[key] = true
        check.rows[#check.rows+1] = row
        self:RecordGearCheck(check, key, self:ScreenRaidItem(row,check))
    end
    row.raidReason = check.reasons[key]
    local result = check.states[key]=="compared" and check.results[key] or nil
    if not result and check.results[key] and check.results[key].setNote then result = check.results[key] end
    row.personalAlternative = personalAlternative(result)
    row.raidDelta, row.raidReplaces, row.raidPurposes, row.raidSetNote = nil, nil, nil, nil
    if not result and not (check.attempted and check.attempted[key]) then check.unchecked=true end
    if result then
        if result.purposes then
            check.hasPurposes, row.raidPurposes = true, result
        elseif type(result.delta) == "number" then
            check.hasEstimate = true
            row.raidDelta, row.raidReplaces, row.raidSetNote = result.delta, result.replaces, result.setNote
        elseif result.setNote then
            row.raidSetNote = result.setNote
        end
        if filters.hideWorseThanOwned and result.loss and rating:IsWorseThanOwned({preparedLoss=result.loss,
            published_pick=row.raidClaim},filters) then return false end
        if state.availableNow and not row.discoveryPending and addon:RaidConfirmed(key) then
            -- Availability is a union of independently useful swaps. It must
            -- never turn two different scoring scales into one sortable value.
            local function available(delta)
                if not delta or delta <= 0 then return false end
                local candidate = {hasCurrent=true, planner_swap={delta=delta},
                    access_options=addon:RaidAccessOptions(row.raidRoute)}
                setmetatable(candidate, {__index=row})
                return candidate.access_options and self:GetNextUpgradeActions({candidate},check.target)[1] ~= nil
            end
            if result.purposes then
                local first, second = raidPurposes(row.class, row.spec)
                return available(result.purposes[first]) or available(result.purposes[second])
            end
            return available(result.delta)
        end
    end
    return not state.availableNow
end

function UI:ApplyRaidWishlist(rows, selection)
    local indexes = BigBiSListData.runtime_indexes
    for _, row in ipairs(rows) do
        local key = row.variant_id or row.item_link and rating:NormalizeLink(row.item_id, row.item_link)
        if not key and not row.item_link then key = tostring(row.item_id) end
        local record = indexes.discovery[key]
        row.spec_rankings, row.relevant_spec_rankings = {}, {}
        row.selected_spec_ranking, row.best_use, row.published_pick = nil, nil, nil
        row.raidGuideText, row.raidClaim, row.source_url = nil, nil, nil
        local outfit = self:GetRaidOutfit(selection)
        local claim = addon:RaidGuidePick(selection.class, selection.spec, key, nil, outfit and outfit.number,
            self:GetRaidBrowsePurpose(selection), addon:GetPlayerFactionName())
        local reviewed = indexes.raid.acquisitions and indexes.raid.acquisitions[key]
        if record or claim or reviewed then
            local lines, paths = {}, playerRaidPaths(addon:RaidAcquisitionPaths(key), addon:GetPlayerFactionName())
            if reviewed and reviewed.held then lines[1] = reviewed.held end
            for _, route in ipairs(paths) do
                lines[#lines + 1] = (route.verified and "" or "Provisional · ") .. raidRoute(route)
            end
            local item = tierRow(key, selection, paths[1], not addon:RaidConfirmed(key), table.concat(lines, "\n"))
            self:BindRaidClaim(item, claim, addon:GetRaidPage(selection.class, selection.spec))
            for field, value in pairs(item or {}) do row[field] = value end
        end
    end
end

-- Rendering only reads the cache. Explicit Compare and the bounded
-- background worker evaluate the same inventory and reference.
function UI:RaidSwap(row, owned, evaluate, selectedPurpose)
    local player = addon:GetTooltipPlayerContext()
    if not player or player.class ~= row.class or player.level ~= 60 or not owned or owned.equippedOnly
        or row.slot == "Acquisition" or self.ownershipUpdating then return end
    local guideItem = BigBiSListData.runtime_indexes.raid.guides.items[row.stat_identity]
    if guideItem and guideItem[5] then return end
    local rules = BigBiSListData.runtime_indexes.raid.restrictions[row.stat_identity]
    if rules and (rules.classes and not applies(rules.classes, row.class)
        or rules.required_level and rules.required_level > player.level) then return end
    local purpose = selectedPurpose or self:GetRaidBrowsePurpose(row)
    -- Retain each estimate independently. Comparing or averaging two
    -- different scales would create a misleading sort order.
    if purpose=="both" then
        local first, second = raidPurposes(row.class, row.spec)
        local a,left,whyFirst = self:RaidSwap(row,owned,evaluate,first)
        local b,right,whySecond = self:RaidSwap(row,owned,evaluate,second)
        local pending = {}
        for id in pairs(left or {}) do pending[id]=true end
        for id in pairs(right or {}) do pending[id]=true end
        if next(pending) then return nil,pending end
        if a or b then
            local lostA, lostB = a and a.loss and a.loss[first], b and b.loss and b.loss[second]
            return {purposes={[first]=a and a.delta, [second]=b and b.delta},
                holds={[first]=whyFirst, [second]=whySecond},
                replacementsByPurpose={[first]=a and a.replaces, [second]=b and b.replaces},
                setsByPurpose=(a and a.setNote or b and b.setNote) and {[first]=a and a.setNote,[second]=b and b.setNote},
                loss={[first]=lostA, [second]=lostB, all=lostA and lostB or false}}
        end
        return nil,nil,whyFirst or whySecond
    end
    local revision = addon.ForeverScoring.revision
    local cache = self.raidSwaps
    local key = table.concat({row.class, row.spec, purpose, row.stat_identity, addon:GetEncounterSignature(),
        tostring(self.defenseSignature), tostring(addon.ForeverScoring.talentSignature),
        BigBiSListData.runtime_indexes.discovery_revision}, "/")
    if cache and cache.owned == owned and cache.revision == revision and cache.player == player then
        if cache[key] then return cache[key] end
    else
        cache = {owned = owned, revision = revision, player = player}
        self.raidSwaps = cache
    end
    if not evaluate then return end
    local facts, status = addon.ForeverItemDisplays:ReviewedComparisonFacts(row.item_id, row.item_link)
    if not facts then
        local known = rating:GetPublishedFacts(row.stat_identity)
        return nil, status == "loading" and {[row.item_id]=true} or nil,
            known and rating:IsArmorMissing(known) and "Armor needed"
            or known and known.unreadable_effects and "Effect needed" or "Stats needed"
    end
    local candidate = facts.native and {key=facts.key, facts=facts, entry={item_id=row.item_id, item_link=row.item_link},
        item_link=row.item_link} or rating:GetTooltipItem(row.item_id, row.item_link)
    if not candidate or candidate.key ~= row.stat_identity or not candidate.facts then return end
    -- The level-60 personal model supplies deltas only, never a PR placement.
    local base = rating:GetContext(row.class, row.spec, "PR", 60, owned)
    local reference = base and rating:GearReferenceContext(base,player)
    if not reference then return nil,nil,"Need "..row.spec.." gear" end
    local context = rating:ForPurpose(reference, purpose, player)
    if not context then return nil,nil,"Model unavailable" end
    if context.missingBuild then
        local reason = context.missingBuild=="talents" and "Talents needed"
            or context.missingBuild=="equipment" and "Check worn gear" or "Build unverified"
        return nil,nil,reason
    end
    local result = rating:CompareTooltipItem(context, candidate, false, nil, false, {skipPlacement = true})
    if result and result.status ~= "loading" and not result.blocker and not result.conditional and not result.buildUnknownSplit
        and type(result.delta) == "number" and not next(result.pending or {}) then
        -- The best owned pair can displace a different ring or trinket
        -- from the one used to open the list. Never infer it from focus.
        local old = result.replacements and #result.replacements==1 and result.replacements[1]
        local replaces = old and old.state=="equipped" and old.slot and old.slot:gsub("^Finger", "Ring")
        cache[key] = {delta=result.delta, loss=rating:PreparedOwnedLoss(row, {swap=result}),
            -- False records that we checked and no single equipped copy
            -- was displaced. Older pages have no replacement field.
            replaces=replaces or false, setNote=setNote(result)}
        return cache[key]
    end
    -- A legal swap can have a known set change even if effects prevent
    -- a reliable score. Never turn that evidence into an upgrade target.
    if result and result.conditional and not result.blocker and not result.buildUnknownSplit
        and result.status ~= "loading" and not next(result.pending or {}) then
        local note = setNote(result)
        if note then return {setNote=note} end
    end
    local status = result and (result.status or result.placement and result.placement.status)
    local reason
    if status=="incompatible" then
        reason = "Not for "..row.spec
    elseif status=="level" then reason="Level required"
    elseif result and result.buildUnknownSplit then reason="Talents needed"
    elseif result and (result.blocker or result.conditional) then
        reason = rating:ComparisonConcern(facts,result,rating:GetSwapExplanation(result,true))
    end
    return nil, result and result.pending, reason or "No legal swap"
end

function UI:RaidComparisonRows(state)
    local model = state.origin.model
    local rows = {contexts = addon:GetEquipmentComparisonContexts(state.class, state.spec, state.phase, self.currentOwned, state.slot),
        target_phase = state.phase, slot = state.slot}
    local seen, candidates = {}, {}
    local origin = state.raidOrigin
    local purpose = self:GetRaidBrowsePurpose(state)
    local function selectedRoute(row)
        if origin and origin.stat_identity == row.stat_identity and origin.phase == state.phase
            and origin.slot == state.slot and origin.raidRoute then return origin end
        return row
    end
    for _, entry in ipairs(model and (model.sourceModel or model).entries or {}) do
        local row = entry.data
        if row and row.phase == state.phase and row.slot == state.slot and row.stat_identity and not seen[row.stat_identity] then
            candidates[#candidates+1], seen[row.stat_identity] = selectedRoute(row), true
        end
    end
    if #candidates == 0 then
        local tier = BigBiSListData.runtime_indexes.raid
        local page = addon:GetRaidPage(state.class, state.spec)
        local outfit = self:GetRaidOutfit(state)
        for key in pairs(addon:RaidGuideClaims(state.class, state.spec)) do
            local claim = addon:RaidGuidePick(state.class, state.spec, key, nil, outfit and outfit.number, purpose, addon:GetPlayerFactionName())
            if claim and claim.slot == state.slot then
                local route = playerRaidPaths(addon:RaidAcquisitionPaths(key), addon:GetPlayerFactionName())[1]
                local row = tierRow(key, state, route, not addon:RaidConfirmed(key), route and raidRoute(route) or "Acquisition unconfirmed")
                self:BindRaidClaim(row, claim, page)
                if row then candidates[#candidates+1] = selectedRoute(row) end
            end
        end
    end
    local physical = rows.contexts[1] and rows.contexts[1].slotKey
    local manual = state.raidReference
    local chosen = state.raidPhysical or type(state.reference) == "table" and state.reference.slotKey
    if chosen then
        for _, context in ipairs(rows.contexts) do
            if context.slotKey == chosen then
                physical, rows.reference = context.slotKey, context
            end
        end
    end
    local live = addon:GetTooltipPlayerContext()
    local base = live and live.level == 60 and live.class == state.class and physical and not self.ownershipUpdating
        and rating:GetContext(state.class, state.spec, "PR", 60, self.currentOwned)
    if manual then rows.reference = manual end
    local function forPurpose(id)
        local context = base and rating:ForPurpose(base, id, live)
        if not context or context.missingBuild then return end
        if not manual then return context end
        local facts = addon.ForeverItemDisplays:ReviewedComparisonFacts(manual.item_id, manual.item_link)
        if not facts or facts.key ~= manual.stat_identity then return end
        return rating:GetComparisonBaseline(context, {stat_rank={item=facts}, slot=manual.slot,
            copyIdentity=manual.copyIdentity, item_link=manual.item_link}, physical)
    end
    local first, second = raidPurposes(state.class, state.spec)
    local dual = purpose == "both"
    local primary = rows.reference and forPurpose(dual and first or purpose)
    local secondary = rows.reference and dual and forPurpose(second)
    local function evaluate(context, row, facts)
        if not context or not facts or facts.key ~= row.stat_identity then return end
        local result = rating:GetGuideSwap(context, facts, physical, row.slot, row.item_link)
        if result and not result.blocker and not result.buildUnknownSplit and result.status ~= "loading"
            and not next(result.pending or {}) and type(result.delta) == "number" then
            return not result.conditional and result.delta or nil, setNote(result)
        end
    end
    for _, row in ipairs(candidates) do
        if row.stat_identity then
            seen[row.stat_identity] = true
            local copy = {}
            for field, value in pairs(row) do copy[field] = value end
            copy.raidDelta, copy.raidReplaces, copy.raidPurposes, copy.raidSetNote = nil, nil, nil, nil
            local comparison = {reference=rows.reference and rows.reference.name}
            if rows.reference then
                local facts = addon.ForeverItemDisplays:ReviewedComparisonFacts(row.item_id, row.item_link)
                local value, primaryNote = evaluate(primary, row, facts)
                if dual then
                    local other, secondaryNote = evaluate(secondary, row, facts)
                    if value or other or primaryNote or secondaryNote then comparison.purposes = {[first]=value, [second]=other} end
                    if primaryNote or secondaryNote then comparison.setsByPurpose = {[first]=primaryNote, [second]=secondaryNote} end
                else
                    comparison.score_delta, comparison.setNote = value, primaryNote
                end
            else
                local swap = self:RaidSwap(row, self.currentOwned, true, purpose)
                if swap then
                    comparison.score_delta, comparison.purposes = swap.delta, swap.purposes
                    comparison.reference = wornReference(self, swap.replaces)
                    comparison.replacementsByPurpose = swap.replacementsByPurpose
                    comparison.setsByPurpose, comparison.setNote = swap.setsByPurpose, swap.setNote
                end
            end
            copy.comparison = comparison
            rows[#rows + 1] = copy
        end
    end
    return rows
end

-- Best upgrade uses the purpose named by the sort control. Group totals
-- instead count a slot once when either selected purpose has a reliable gain.
local function raidSortDelta(row)
    if not row.raidPurposes then return row.raidDelta end
    return row.raidPurposes.purposes[rating:GetEndgamePurpose(row.class,row.spec)]
end

local function raidTargetStatus(row, check)
    if row.raidPurposes then
        for _, delta in pairs(row.raidPurposes.purposes) do
            if rating:ReliableGain({delta=delta}) then return "gain" end
        end
    elseif row.raidDelta then
        if rating:ReliableGain({delta=row.raidDelta}) then return "gain" end
    elseif row.raidSetNote then return "unavailable"
    else
        local status = check and check.attempted and check.attempted[row.stat_identity]
        return status and status ~= "Pending" and "unavailable" or "pending"
    end
end

function UI:RenderRaidTier(selection, filters)
    local indexes = BigBiSListData.runtime_indexes
    local tier, state = indexes.raid, self:GetViewState()
    local model, grouping = self:NewListRenderModel(), state.groupBy
    model.raid = true
    local function note(text, parent)
        self:AddListRenderEntry(model, {kind = "note", text = text, height = 32,
            sectionKey = parent and parent.sectionKey})
    end
    local function section(label, key, parent, collapsed)
        return self:AddListSection(model, label, "phase", collapsed, key, parent)
    end
    local function add(row)
        if row then self:AddListRow(model, row, "phase") end
    end
    local function keys(map)
        local result = {}
        for key in pairs(map) do result[#result + 1] = key end
        table.sort(result)
        return result
    end
    local function selected(mask, scalar, value)
        if any(mask) then return value and mask[value] end
        return not scalar or scalar == "all" or scalar == value
    end
    local search = (filters.search or ""):lower()
    local link = search:match("(item:%d+[^|%s]*)")
    local requested = link and rating:NormalizeLink(tonumber(link:match("%d+")), link)
    local itemID = tonumber(search)
    local slotsPaused
    local function matches(row)
        local route = row.raidRoute
        if not selected(filters.sourceTypes, filters.sourceType, route and route.method)
            or not selected(filters.zones, filters.zone, route and route.activity)
            or not selected(filters.reputations, filters.reputation, route and route.reputation)
            or state.newOnly and (not route or not route.new) then return false end
        local owned = filters.ownedItems or {}
        local location = owned.variants and owned.variants[row.stat_identity]
        if not location and not row.variant_id and not rating:IsUnresolvedVariant(row.item_id) then
            location = owned[row.item_id]
        end
        if not location then
            location = (owned.inventoryIncomplete or owned.variantUnknownItems and owned.variantUnknownItems[row.item_id])
                and "unknown" or "missing"
        end
        row.owned, row.ownership_state = location ~= "missing" and location ~= "unknown", location
        local wanted = filters.ownedState
        if wanted and wanted ~= "all" and not (wanted == "owned" and row.owned or location == wanted) then return false end
        if filters.hideIgnored and filters.ignoredItems and filters.ignoredItems[tostring(row.item_id)] then return false end
        if search ~= "" then
            if link then
                if not requested or requested ~= row.stat_identity then return false end
            elseif itemID then
                if itemID ~= row.item_id then return false end
            else
                -- A publisher may list both sellers on the claim. Keep a
                -- seller search on the same path as the other facets.
                local summary = row.raidRoute and row.source_summary or row.discoveryRoute
                if not (row.name .. " " .. summary):lower():find(search, 1, true) then return false end
            end
        end
        if any(filters.slots) and not filters.slots[row.slot] then
            for _, choice in ipairs(addon:GetDisplaySlotFilters()) do
                if filters.slots[choice.key] and applies(choice.slots, row.slot) then return true end
            end
            -- Pause only the incompatible family for this exact lookup.
            -- Keep the inspected copy and all filters intact for Back.
            if link or itemID or search ~= "" and search == row.name:lower() then
                slotsPaused = true
                return true
            end
            return false
        end
        return true
    end
    local function pendingSetRow(key, description)
        local routes = tier.routes[key]
        if not routes or #routes == 0 then
            local row = tierRow(key, selection, nil, true, description or "Unknown loot")
            if row and matches(row) then return row end
            return
        end
        for _, route in ipairs(routes) do
            local row = tierRow(key, selection, route, true, description or raidRoute(route))
            if row and matches(row) then return row end
        end
    end
    if grouping == "sets" then
        for _, group in ipairs(tier.sets) do
            local progress = self:TierProgress(group, filters.ownedItems or {}, selection.class)
            if progress and #progress.pieces > 0 then
                local parent = section(group.name, group.name)
                note(progress.owned .. " owned · " .. progress.equipped .. " equipped · " .. progress.missing .. " missing"
                    .. (progress.nextCount and " · " .. progress.nextCount .. " to next bonus" or ""), parent)
                for _, text in ipairs(progress.bonuses) do note(text, parent) end
                for _, member in ipairs(progress.pieces) do
                    local routes = {member.state}
                    for _, route in ipairs(tier.routes[member.key]) do
                        if route.verified then routes[#routes + 1] = raidRoute(route) end
                    end
                    for _, route in ipairs(tier.routes[member.key]) do
                        if route.verified then
                            local row = tierRow(member.key, selection, route, false, table.concat(routes, "\n"))
                            if row and matches(row) then add(row); break end
                        end
                    end
                end
            end
        end
        if #model.entries == 0 then note("No confirmed set progress. Tokens and provisional pieces do not count.") end
        for _, group in ipairs(tier.sets) do
            if #group.provisional > 0 and (not group.classes or #group.classes == 0
                or applies(group.classes, selection.class)) then
                local parent = section("Provisional · " .. group.name, group.name .. "/pending", nil, true)
                note("Client set data · Acquisition unconfirmed · Excluded from progress", parent)
                for _, bonus in ipairs(group.bonuses) do
                    note(bonus.count .. " pieces · " .. bonus.text .. " · Effect unscored", parent)
                end
                for _, key in ipairs(group.provisional) do
                    add(pendingSetRow(key))
                end
            end
        end
        local parent = section("Provisional · Token exchanges", "tokens", nil, true)
        for _, key in ipairs(keys(tier.tokens)) do
            local token = tier.tokens[key]
            if applies(token.classes, selection.class) then
                local routes = {table.concat(token.classes, ", "), token.quest}
                for _, route in ipairs(tier.routes[key] or {}) do routes[#routes + 1] = raidRoute(route) end
                local row = pendingSetRow(key, table.concat(routes, "\n"))
                if row then note(token.quest, parent); add(row) end
            end
        end
    else
        local groups = {}
        if grouping == "raids" then
            for _, name in ipairs(tier.raids) do groups[name] = {} end
        end
        local top = self:TopThreeActive(filters)
        local eligible, claims = {}, {}
        local publisher = addon:GetRaidPublisher()
        local page = addon:GetRaidPage(selection.class, selection.spec, publisher)
        local outfit = self:GetRaidOutfit(selection)
        if outfit then top = false end
        local outfitList = outfit and self:GetListGrouping("By Slot", state)=="outfit"
        local check = self:RaidCheckScope(selection, filters)
        local references, paths = {}, {}
        for key in pairs(tier.routes) do paths[key] = addon:RaidAcquisitionPaths(key) end
        -- A search may find an exact catalog identity absent from every publisher.
        -- Never add an unranked item to a named outfit or Top 3.
        if not top and not outfit and grouping == "slot" and (not filters.guideOnly or (filters.search or "") ~= "") then
            for key in pairs(tier.acquisitions or {}) do
                local routes = addon:RaidAcquisitionPaths(key)
                paths[key] = #routes > 0 and routes or {false}
            end
        end
        if page then
            for key in pairs(addon:RaidGuideClaims(selection.class, selection.spec, publisher)) do
                local claim = addon:RaidGuidePick(selection.class, selection.spec, key, publisher,
                    outfit and outfit.number, filters.purpose, filters.faction)
                if claim then
                    references[key] = claim
                    paths[key] = paths[key] or tier.guides.routes[key] or {false}
                    if eligibleRank(claim, selection.class) then claims[key] = claim end
                elseif not outfit and page.builds then
                    -- A different build can be the only source for a
                    -- candidate. Evaluate it without borrowing its rank.
                    local alternate = addon:RaidGuidePick(selection.class, selection.spec, key, publisher,
                        nil, filters.purpose, filters.faction, nil, "all")
                    if alternate and alternate.build then
                        paths[key] = paths[key] or tier.guides.routes[key] or {false}
                    end
                end
            end
            if (not filters.guideOnly or filters.alternativeSlots) and not outfit then
                for key, routes in pairs(tier.guides.routes) do
                    local item = tier.guides.items[key]
                    if not paths[key] and item and (not filters.guideOnly or filters.alternativeSlots[item[2]]) then
                        paths[key] = routes
                    end
                end
            end
        end
        if not top and not outfit and grouping == "slot" and not state.newOnly and not state.availableNow then
            for key, token in pairs(tier.tokens) do
                if not tier.routes[key] and (not filters.guideOnly or (filters.search or "")~="" or applies(token.classes, selection.class)) then
                    local row = tierRow(key, selection, nil, true, token.quest .. " · Unknown loot")
                    if row and matches(row) then
                        groups[row.slot] = groups[row.slot] or {}
                        groups[row.slot][key] = row
                    end
                end
            end
        end
        local side = filters.faction or addon:GetPlayerFactionName()
        for _, key in ipairs(keys(paths)) do
            local standings = not outfit and references[key] and references[key].build
                and addon:RaidStandings(selection.class, selection.spec, key, publisher, filters.purpose, filters.faction)
            for index=1,standings and #standings or 1 do
                local reference = standings and standings[index] or references[key]
                for _, route in ipairs(playerRaidPaths(paths[key], side)) do
                    local reviewed = tier.acquisitions and tier.acquisitions[key]
                    local row = tierRow(key, selection, route or nil, not route or not route.verified,
                        route and raidRoute(route) or reviewed and reviewed.held or "Acquisition unconfirmed")
                    if row and reference then self:BindRaidClaim(row, reference, page) end
                    if row and outfit and grouping == "slot" and not reference then row = nil end
                    if row and not reference and not tier.routes[key] and not reviewed then row.addonAlternative = true end
                    local name = grouping == "raids" and route and route.activity
                        or grouping == "dungeons" and route and route.method == "dungeon" and route.activity
                        or grouping ~= "dungeons" and row and row.slot
                    if row and name and (grouping ~= "raids" or groups[name]) and matches(row)
                        and self:ProjectRaidCheck(row, filters, check, state) and (not top or row.published_pick)
                        and (outfit or self:IncludeRaidItem(row,filters,state,check)) then
                        if top then
                            local pool = row.slot .. "/" .. (row.published_pick.build or "")
                            eligible[pool] = eligible[pool] or {}
                            eligible[pool][key] = row.published_pick.order
                        end
                        do
                            groups[name] = groups[name] or {}
                            local bucket = groups[name]
                            local identity = grouping == "raids" and key .. "/" .. row.discoveryRoute or key
                            if reference and reference.build then identity = identity .. "/" .. reference.build end
                            local old = bucket[identity]
                            if not old then bucket[identity] = row
                            else
                                if old.discoveryPending and not row.discoveryPending then
                                    bucket[identity], old, row = row, row, old
                                end
                                old.discoveryRoute = old.discoveryRoute .. "\n" .. (row.discoveryPending and "Provisional · " or "") .. row.discoveryRoute
                            end
                        end
                    end
                end
            end
        end
        if top then
            local cutoffs = {}
            for slot, entries in pairs(eligible) do
                local ranks = {}
                for _, rank in pairs(entries) do ranks[#ranks + 1] = rank end
                table.sort(ranks)
                cutoffs[slot] = ranks[3] or math.huge
            end
            for _, bucket in pairs(groups) do
                for key, row in pairs(bucket) do
                    local pool = row.slot .. "/" .. (row.published_pick.build or "")
                    if row.published_pick.order > cutoffs[pool] then bucket[key] = nil end
                end
            end
        end
        if check then
            check.done=check.totals.compared
            self:ScheduleRemainingGear(check)
        end
        self:UpdateUpgradeCheck()
        local status = top and "Top 3 · Confirmed rankings only" or page and page.gap
            or outfit and (outfit.name .. (outfit.partial and " · Partial" or "") .. " · Unconfirmed pieces excluded from set credit")
            or page and not page.hasRanks and "No slot rankings · See named outfits"
            or "Incomplete loot coverage · Check encounter access separately."
        local build = not outfit and addon:GetRaidBuild(selection.class, selection.spec, publisher)
        self.raidStatus = publisher .. " · " .. (build and ((build=="all" and "All builds" or build).." · ") or "") .. status
        self.raidSummary = not top and not (page and (page.gap or not page.hasRanks))
            and "Partial loot list · Check raid access" or status
        if slotsPaused and next(groups) then self.raidSummary = "Exact match · Slots paused" end
        if not outfit and self.outfitTitle then
            self.outfitTitle:SetText(self.raidSummary)
            self.outfitTitle:Show()
        elseif not outfitList then note(self.raidStatus) end
        if page and outfit and outfit.partial and not outfitList then
            note("No verified piece for " .. self:RaidMissingSlots(outfit))
        end
        if not next(groups) then
            if state.availableNow then note("No verified upgrade available · Turn off Available now to inspect other gear.")
            else note(top and "No supported rankings for this selection." or "No supported routes for this selection.") end
        end
        local outfitRows, names = {}, keys(groups)
        if grouping == "slot" then
            -- Preserve the paper-doll order among ranked slots. Keep every
            -- other group reachable, including grants that cannot be equipped.
            local priority, ranked = {}, {}
            for i, slot in ipairs(addon.slotOrder) do priority[slot] = i end
            for name, bucket in pairs(groups) do
                for _, row in pairs(bucket) do
                    if row.raidClaim and row.raidClaim.kind=="ranked" then ranked[name] = true; break end
                end
            end
            local function order(name)
                if name == "Acquisition" then return math.huge end
                return (ranked[name] and 0 or #addon.slotOrder+1) + (priority[name] or #addon.slotOrder+1)
            end
            table.sort(names,function(a,b)
                if order(a)==order(b) then return a<b end
                return order(a)<order(b)
            end)
        end
        local byName = {}
        for _, name in ipairs(names) do
            local bucket = groups[name]
            if next(bucket) or grouping == "raids" and (filters.search or "") == "" then
                local parent = outfitList and {count=0} or section(name, name, nil, grouping == "raids" and (filters.search or "") == "")
                if grouping == "raids" then
                    for _, gap in ipairs(tier.gaps) do
                        if gap[1] == name then note(gap[2] .. " · Unknown loot", parent) end
                    end
                end
                if grouping == "slot" and not outfit and name ~= "Acquisition" and page and page.hasRanks
                    and page.coverage[name] ~= "ranked" then note(publisher .. " · No verified slot ranking", parent) end
                if grouping == "raids" or grouping == "dungeons" then
                    local targets, unknown, unavailable, guideSlots, missing = {}, {}, {}, {}, {}
                    local guideItems, equipped = dungeonOwnership(filters.ownedItems)
                    local ranks, inventories = {}, {}
                    local context = rating:GetGuideContext(selection.class, selection.spec, "PR", 60, filters.race, filters.faction)
                    for _, claim in pairs(claims) do
                        local slot = claim.slot
                        ranks[slot] = ranks[slot] or {byIdentity={}, byClaim={}}
                        ranks[slot].byClaim[claim.id], ranks[slot].byIdentity[claim.identity] = claim.order, claim.order
                    end
                    for _, row in pairs(bucket) do
                        local slot = row.slot == "Two Hand" and "Main Hand" or row.slot
                        if row.published_pick and context then
                            guideSlots[slot] = true
                            local status = dungeonUpgrade(context, row, filters.ownedItems, guideItems, equipped, ranks, inventories)
                            if status == "better" then missing[slot] = true end
                        end
                        if not row.discoveryPending and not row.owned and row.slot ~= "Acquisition" and addon:RaidConfirmed(row.stat_identity) then
                            local result = raidTargetStatus(row, check)
                            if result=="gain" then targets[slot]=true
                            elseif result=="pending" then unknown[slot]=true
                            elseif result=="unavailable" then unavailable[slot]=true end
                        end
                    end
                    note(#keys(guideSlots) .. " guide slots · " .. #keys(missing) .. " missing", parent)
                    local count = #keys(targets)
                    note(count .. (count == 1 and " confirmed upgrade target" or " confirmed upgrade targets")
                        .. (next(unknown) and " · " .. #keys(unknown) .. " comparisons pending" or "")
                        .. (next(unavailable) and " · " .. #keys(unavailable) .. " unavailable" or ""), parent)
                elseif grouping == "slot" and name ~= "Acquisition" then
                    parent.compareSlot = name
                    if filters.guideOnly and not outfit and not top and (filters.search or "")=="" then
                        parent.alternativeSlot = name
                        parent.alternativesShown = filters.alternativeSlots and filters.alternativeSlots[name]
                    end
                end
                local ordered = keys(bucket)
                local sort = state.sort or "stat_rank"
                local desc = (state.sortDirection or self:GetDefaultSortDirection(sort)) == "desc"
                local values = {}
                for id, row in pairs(bucket) do
                    local other = byName[row.name]
                    if other and other.stat_identity ~= row.stat_identity then
                        other.showIdentity, row.showIdentity = true, true
                    end
                    byName[row.name] = row
                    if sort == "best_upgrade" then values[id] = raidSortDelta(row)
                    elseif sort == "stat_rank" then values[id] = row.raidClaim and row.raidClaim.order
                    else values[id] = self:GetDisplaySortValue(row, sort, "phase") end
                end
                table.sort(ordered, function(a,b)
                    local left, right, first, second = bucket[a], bucket[b], values[a], values[b]
                    if sort == "stat_rank" and build == "all" then
                        local aBuild = left.raidClaim and left.raidClaim.build
                        local bBuild = right.raidClaim and right.raidClaim.build
                        if aBuild ~= bBuild then
                            for _, label in ipairs(page.builds) do
                                if aBuild == label or bBuild == label then return aBuild == label end
                            end
                        end
                    end
                    if first ~= second then
                        if not first or not second then return first ~= nil end
                        if desc then return first > second end
                        return first < second
                    end
                    local x, y = left.discoveryRoute .. left.name, right.discoveryRoute .. right.name
                    if x == y then return a < b end
                    return x < y
                end)
                -- An explicit sort crosses publisher and route boundaries.
                -- When sorting gains keep rows without a score separate.
                local sections=sort=="best_upgrade" and {"Compared","No estimate"}
                    or sort~="stat_rank" and {"Sorted"}
                    or {"Published", "Guide references", "Unranked", "Tradeoffs", "Provisional", "Needs evidence"}
                for _, kind in ipairs(sections) do
                    local heading
                    for _, id in ipairs(ordered) do
                        local row = bucket[id]
                        -- Source certainty never changes a publisher's row order. Keep
                        -- the stricter published_pick for credit, targets and Top 3.
                        local listed = row.published_pick or grouping=="slot" and row.raidClaim and row.raidClaim.kind=="ranked"
                        if (sort=="best_upgrade" and (values[id] and "Compared" or "No estimate")
                            or sort~="stat_rank" and "Sorted" or listed and "Published" or row.raidClaim and "Guide references"
                            or row.raidTradeoff and "Tradeoffs" or row.raidNeedsFacts and "Needs evidence"
                            or row.discoveryPending and not row.personalAlternative and "Provisional" or "Unranked") == kind then
                            if not outfitList and kind~="Sorted" then
                                heading = heading or section(kind, name .. "/" .. kind, parent, (kind == "Provisional" or kind=="Needs evidence" or kind=="Tradeoffs") and (filters.search or "") == "")
                                if kind=="Published" and grouping=="slot" then
                                    heading.displayTitle=publisher.." · "..(build and (build=="all" and "All builds" or build) or "Rankings")
                                elseif kind=="Unranked" then heading.displayTitle="Outside the rankings" end
                            end
                            if outfit and row.raidClaim then
                                for _, entry in ipairs(addon:RaidGuideClaims(selection.class, selection.spec)[row.stat_identity]) do
                                    if entry.outfit == outfit.number then
                                        local piece = {}
                                        for field,value in pairs(row) do piece[field]=value end
                                        piece.outfitPosition = entry.positions[1]
                                        piece.raidClaim = entry
                                        piece.raidGuideText = "#" .. piece.outfitPosition .. " · " .. piece.ownership_state
                                            .. (entry.choice and " · Alternative" or "") .. " · " .. row.raidGuideText
                                        if outfitList then outfitRows[#outfitRows+1] = piece else add(piece) end
                                    end
                                end
                            else add(row) end
                            parent.count = parent.count + 1
                        end
                    end
                end
            end
        end
        if outfitList then
            -- One row per physical position, retaining alternatives. Choosing
            -- By slot restores the ordinary collapsible section hierarchy.
            local sort = state.sort or "stat_rank"
            local desc = (state.sortDirection or self:GetDefaultSortDirection(sort))=="desc"
            local function value(row)
                if sort=="stat_rank" then return row.outfitPosition end
                if sort=="best_upgrade" then return raidSortDelta(row) end
                return self:GetDisplaySortValue(row, sort, "phase")
            end
            table.sort(outfitRows,function(a,b)
                local x,y = value(a),value(b)
                if x==y then return a.raidClaim.id < b.raidClaim.id end
                if not x or not y then return x~=nil end
                if desc then return x>y end
                return x<y
            end)
            local height = self:GetDensityMetrics()==40 and 35 or 37
            for _, piece in ipairs(outfitRows) do self:AddListRow(model,piece,"phase",height) end
            model.outfitList = true
        end
    end
    if (filters.search or "") ~= "" and not model.outfitList then
        local filtered = self:NewListRenderModel()
        filtered.raid, filtered.columnMode, filtered.rowCount = true, model.columnMode, model.rowCount
        local keep = {}
        for _,entry in ipairs(model.entries) do
            if entry.kind == "section" and entry.count > 0 then keep[entry.sectionKey] = true end
        end
        for _,entry in ipairs(model.entries) do
            if entry.sectionKey and keep[entry.sectionKey] then
                if entry.kind == "section" then filtered.hasSections, entry.defaultCollapsed = true, false end
                self:AddListRenderEntry(filtered, entry)
            end
        end
        model = filtered
        if model.rowCount == 0 then note("No matching items. Clear search or change the filters.") end
    end
    self:RenderListModel(model)
end
