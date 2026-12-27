local addonName = ...

BigBiSList = BigBiSList or {}
BigBiSList.addonName = addonName or BigBiSList.addonName or "BigBiSList"

local Widgets = {}
BigBiSList.Widgets = Widgets

Widgets.Theme = {
    surface = { 0.055, 0.055, 0.065, 0.96 },
    control = { 0.09, 0.09, 0.105, 0.96 },
    hover = { 0.15, 0.15, 0.17, 0.98 },
    pressed = { 0.065, 0.065, 0.075, 1 },
    selected = { 0.18, 0.15, 0.075, 0.98 },
    border = { 0.26, 0.26, 0.29, 1 },
    accent = { 0.92, 0.76, 0.32, 1 },
    bisRank = { 1, 0.82, 0.32, 1 },
    text = { 0.90, 0.90, 0.92, 1 },
    muted = { 0.68, 0.68, 0.72, 1 },
    status = { 0.62, 0.62, 0.66, 1 },
    disabled = { 0.42, 0.42, 0.46, 1 },
}
if BigBiSList.isForever then
    Widgets.Theme.text = { 0.97, 0.96, 0.92, 1 }
    Widgets.Theme.muted = { 0.78, 0.81, 0.86, 1 }
    Widgets.Theme.status = Widgets.Theme.muted
    Widgets.Theme.accent = { 1, 0.82, 0.28, 1 }
    Widgets.Theme.bisRank = { 1, 128 / 255, 0, 1 }
end

-- This order is shared with tools/generate_ui_icons.py. Each glyph occupies a
-- padded 32px cell in the addon-owned 256px atlas; no client atlas API is needed.
local ICON_KEYS = {
    "search", "clear", "starOutline", "starFilled", "sortAscending", "sortDescending",
    "chevronLeft", "chevronRight", "chevronDown", "chevronUp", "settings", "filter",
    "details", "check", "bag", "bank", "equipped", "clock", "warning", "info",
    "plus", "minus", "restore", "hide", "menu", "upgradeArrow",
}
local ICON_INDEX = {}
for index, key in ipairs(ICON_KEYS) do ICON_INDEX[key] = index - 1 end

function Widgets:SetIcon(texture, key)
    if not texture then return false end
    local known = ICON_INDEX[key] ~= nil
    local index = ICON_INDEX[key] or ICON_INDEX.info
    local column, row = index % 8, math.floor(index / 8)
    texture:SetTexture("Interface\\AddOns\\BigBiSList\\assets\\ui-icons.tga")
    texture:SetTexCoord(column / 8, (column + 1) / 8, row / 8, (row + 1) / 8)
    texture.iconKey = known and key or "info"
    return known
end

function Widgets:GearAdviceColor(tone)
    if tone == "gain" then return 0.40, 0.96, 0.59 end
    if tone == "future" then return 0.62, 0.81, 1 end
    if tone == "uncertain" then return .65, .68, .72 end
    if tone == "neutral" then return 1, .80, .38 end
    if tone == "loss" then return 0.92, 0.66, 0.63 end
    return 0.83, 0.85, 0.88
end

function Widgets:RecommendationColor(view, result, tone)
    if view and view.comparisonBasis and view.swap and not tone then
        local _, _, primary = self:PurposeRows(view.swap, view)
        return self:PurposeColor(primary)
    end
    tone = tone or view and view.tone
    if tone == "loss" or tone == "uncertain" then return self:GearAdviceColor(tone) end
    local grade = view and view.grade
    local tier = result and result.placement and result.placement.tier
    if tier then return self:GetRankColor(tier.quality) end
    if grade and grade > 0 then return self:GetRankColor(grade) end
    return self:GearAdviceColor(tone)
end

function Widgets:ComparisonColor(result, tone)
    if tone == "uncertain" or result and (result.conditional or result.blocker or result.defenseWarning) then
        return self:GearAdviceColor("uncertain")
    end
    if tone == "gain" then
        local rating = BigBiSList.ForeverGearRating
        local strength = rating and rating.GetUpgradeStrength and rating:GetUpgradeStrength(result)
        if strength then return self:GetRankColor(strength) end
        return self:GearAdviceColor("uncertain")
    end
    return self:GearAdviceColor(tone or "neutral")
end

local function comparisonBasis(result)
    local trace = result and result.comparisonTrace
    return trace and trace.reference or "owned"
end

function Widgets:GearEffectCondition(result)
    result = result and (result.forecast or result)
    if not result then return end
    if result.procReversal then
        local breakEven = result.procBreakEven
        local short = breakEven and ("%.3f procs/min to tie"):format(breakEven.rate) or "Proc conditions matter"
        return short, result.procReversal
    end
end

-- "Set bonuses" is the canonical effect category produced by
-- forever_comparison. Name a family only if it is the sole uncertain
-- effect on the changed pieces. Keep ambiguous and weapon effects local.
local function uncertainSet(trace)
    local family
    if not trace or not trace.before or not trace.after then return end
    for slot, previous in pairs(trace.before) do
        local nextItem = trace.after[slot]
        if previous ~= nextItem then
            if not nextItem or slot == "MainHand" or slot == "OffHand" or slot == "Ranged" then return end
            for _, piece in ipairs({previous, nextItem}) do
                local item = piece.facts
                if not item or item.unreadable_effects then return end
                for _, effect in ipairs(item.effects or {}) do
                    local set = item.effect_set
                    if effect ~= "Set bonuses" or not set or not set.key or not set.name
                        or family and family.key ~= set.key then return end
                    family = set
                end
            end
        end
    end
    for slot in pairs(trace.after) do if not trace.before[slot] then return end end
    return family
end

-- Presentation consumes decisions, never their English explanations or scores.
function Widgets:PurposeRows(result, view, advisory, expanded, namedBlocker)
    local firstEquip = result and result.forecast
    result = firstEquip or result
    local rows, qualification, qualificationPriority = {}, nil, math.huge
    local effectTrace
    local function qualify(text, priority, trace)
        if priority < qualificationPriority then qualification, qualificationPriority, effectTrace = text, priority, trace end
    end
    local labels = {survival = "Survivability", threat = "Threat", sustained = "Sustain", throughput = "Throughput"}
    local function add(evaluation, projection, basis)
        local decision = evaluation.result or result or {}
        local relation = evaluation.relation or decision.status or decision.placement and decision.placement.status
        local pending = relation == "loading" or decision.status == "loading"
        local missing = relation == "unavailable" or decision.status == "unavailable" or decision.blocker
        local conditional = decision.conditional or evaluation.confidence == "conditional" or decision.defenseWarning
        local weightTradeoff = decision.attackUncertainty == "Leveling stat weights uncertain"
            or decision.attackUncertainty == "Pre-Raid stat weights uncertain"
        local verdict, tone, effectDetail
        if pending then verdict, tone = "Loading", "uncertain"
        elseif missing then verdict, tone = "Stats unavailable", "uncertain"
        elseif decision.defenseUnconfirmed then verdict, tone = "Unconfirmed", "uncertain"
        elseif relation == "incompatible" or relation == "blocked" then
            verdict, tone = "Unavailable", "uncertain"
            qualify(relation == "incompatible" and "Wrong spec" or "No legal swap", 1)
        elseif relation == "best_owned" or relation == "equipped" then verdict, tone = "Best owned", "neutral"
        elseif relation == "tie" then verdict, tone = "Similar", "neutral"
        elseif relation == "upgrade" or (decision.delta or 0) > 0 or decision.alternativeGain then
            verdict, tone = conditional and "Possible upgrade" or "Upgrade", conditional and "uncertain" or "gain"
        elseif relation == "downgrade" or (decision.delta or 0) < 0 then
            local possible = weightTradeoff or conditional and (evaluation.build or decision.namedBuildsCompared or decision.procReversal)
            verdict, tone = possible and "Possible downgrade" or "Downgrade", possible and "uncertain" or "loss"
        elseif decision.delta == 0 then verdict, tone = "Similar", "neutral"
        else verdict, tone = "Stats unavailable", "uncertain" end
        if decision.ownership == "equipped" and (tone == "loss" or verdict == "Possible downgrade") then
            verdict, tone = "Equipped", conditional and "uncertain" or "neutral"
        end
        if decision.defenseUnconfirmed then
            qualify("Current Defense unavailable", 1)
        elseif decision.defenseWarning then
            qualify("Defense below " .. (decision.defenseWarning:match("%d+") or "requirement"), 1)
        elseif decision.blockReversal then qualify("Depends on melee attacks", 3)
        elseif decision.procReversal then
            local short, detail = self:GearEffectCondition(decision)
            if expanded then effectDetail = detail else qualify(short, 3) end
        elseif decision.weightReversal then qualify("Short fights may differ", 3)
        elseif decision.purposeUncertainty then qualify("Block threat unmodeled", 3)
        elseif decision.attackUncertainty and not weightTradeoff then qualify(decision.attackUncertainty, 3)
        elseif decision.blocker and decision.blocker.stat then
            local item = namedBlocker and decision.blocker.name ~= "Unknown" and decision.blocker.name
            local stat = decision.blocker.stat
            -- My Gear already names the item. A standalone tooltip can
            -- also depend on facts about a different item in the same slot.
            qualify(item and (stat .. " unavailable for " .. item) or "Need " .. stat, 2)
        elseif decision.buildUnavailable then
            qualify(decision.buildUnavailable == "talents" and "Talents unavailable" or "Client model unverified", 4)
        elseif weightTradeoff then qualify(decision.attackUncertainty, 5)
        elseif conditional then
            local trace = decision.comparisonTrace
            if trace and trace.hasEffects then qualify("Effect unmodeled", 6, trace)
            else qualify("Estimated", 6) end
        end
        rows[#rows + 1] = {id = evaluation.id, purpose = labels[evaluation.id] or evaluation.label
            or (evaluation.id == "damage" and "Damage")
            or ((pending or missing or verdict=="Stats unavailable" or verdict=="Unavailable") and "Assessment" or "Damage"),
            verdict = verdict, tone = tone, uncertain = conditional or pending or missing,
            result = decision, projection = projection, baseline = evaluation.baseline, effectDetail = effectDetail,
            comparisonBasis = basis or view and not projection and view.comparisonBasis or comparisonBasis(decision)}
        return rows[#rows]
    end
    if result and result.buildOutcomes then
        for _, build in ipairs(result.buildOutcomes) do
            local row = add({id = build.id, label = build.label, result = build.result or {}, relation = build.relation,
                confidence = build.conditional and "conditional", build = true}, nil, comparisonBasis(build.result))
            row.buildCondition = build.condition
        end
    elseif result and result.threatAdvice then
        add({id = "threat_only", label = "Threat only", result = result.threatAdvice})
    elseif result and result.purposes and #result.purposes > 0 then
        for _, evaluation in ipairs(result.purposes) do
            if expanded or evaluation.id ~= "short_fight" then add(evaluation) end
        end
    else add(result and result.purpose and {id = result.purpose.id, label = result.purpose.label} or {}) end
    local primary = rows[1]
    for _, row in ipairs(rows) do
        if result and (row.id == result.activeGuideBuild or result.purpose and row.id == result.purpose.id) then
            primary = row; break
        end
    end
    local function addProjection(projection, decision, label, evaluation)
        local priorQualification, priorPriority, priorTrace = qualification, qualificationPriority, effectTrace
        qualification, qualificationPriority = nil, math.huge
        local basis = projection.comparisonBasis
        if basis == "equipped" and view and view.comparisonBasis == "selected" then basis = "selected" end
        local row = add({label = label, result = decision, relation = evaluation and evaluation.relation,
            baseline = evaluation and evaluation.baseline, confidence = evaluation and evaluation.confidence,
            build = evaluation and evaluation.build}, projection.id, basis)
        row.qualification, qualification, qualificationPriority, effectTrace = qualification, priorQualification, priorPriority, priorTrace
        if not expanded and primary and row.verdict == primary.verdict and not projection.result.buildOutcomes then rows[#rows] = nil end
        return row
    end
    for _, projection in ipairs(advisory or {}) do
        local projected = projection.result
        local duplicate = projection.id == "pre_raid" and firstEquip and firstEquip.level == 60
        if not duplicate then
            local purposes = projected.purposes
            if projected.buildOutcomes then
                for _, build in ipairs(projected.buildOutcomes) do
                    local row = addProjection(projection, build.result or {}, projection.label .. " " .. build.label,
                        {relation = build.relation, confidence = build.conditional and "conditional", build = true})
                    row.buildCondition = build.condition
                end
            elseif projected.threatAdvice then
                addProjection(projection, projected.threatAdvice, projection.label .. " Threat only")
            elseif purposes and #purposes > 0 then
                for _, evaluation in ipairs(purposes) do
                    if expanded or projected.purpose and evaluation.id == projected.purpose.id then
                        local label = expanded and #purposes > 1 and (projection.label .. " " .. evaluation.label) or projection.label
                        addProjection(projection, evaluation.result, label, evaluation)
                    end
                end
            elseif projected.delta ~= nil then
                addProjection(projection, projected, projection.label)
            end
        end
    end
    return rows, qualification, primary, effectTrace
end

function Widgets:ColorText(text, r, g, b)
    return string.format("|cff%02x%02x%02x%s|r", math.floor(r * 255 + .5), math.floor(g * 255 + .5),
        math.floor(b * 255 + .5), text)
end

function Widgets:PurposeColor(row)
    return self:ComparisonColor(row.result, row.uncertain and "uncertain" or row.tone)
end

function Widgets:AddTooltipSpec(tooltip, class, spec, label)
    local icon = BigBiSList:GetSpecIcon(class, spec)
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[(class or ""):upper()]
    tooltip:AddLine(label or spec, color and color.r or .93, color and color.g or .93, color and color.b or .96, false)
    if tooltip.StyleLast then tooltip:StyleLast({kind = "spec", icon = icon}) end
end

local guideRankQuality = {near = 4, great = 3, good = 2, option = 1}

function Widgets:GuideGradeLabel(label)
    if label == "Defensive BiS" then return "BiS Defensive" end
    if label == "Offensive BiS" then return "BiS Offensive" end
    return (label:gsub("%f[%a][Bb][Ii][Ss]%f[%A]", "BiS"))
end

function Widgets:PublishedGuideRank(claim)
    local label = claim and claim.guide_rank and self:GuideGradeLabel(claim.guide_rank) or "Addon alternative"
    local tone = claim and claim.guide_rank_tone
    if tone == "bis" then return label, unpack(self.Theme.bisRank) end
    if guideRankQuality[tone] then return label, self:GetRankColor(guideRankQuality[tone]) end
    return label, unpack(self.Theme.muted)
end

function Widgets:AddGuideRecommendation(tooltip, decision, expanded, showAlternative)
    if decision and decision.raidLabel then
        if decision.standings then
            for _, claim in ipairs(decision.standings) do
                local _, r, g, b = self:PublishedGuideRank(claim)
                tooltip:AddLine("  " .. BigBiSList:RaidGuideLabel(claim, decision.sourceConfirmed), r, g, b, true)
                if expanded and claim.reported then tooltip:AddLine("  Guide lists " .. claim.reported, .76, .8, .86, true) end
            end
            return
        end
        local claim = decision.recommendation
        local _, r, g, b = self:PublishedGuideRank(claim)
        tooltip:AddLine("  " .. decision.raidLabel, r, g, b, true)
        if expanded and claim.reported then tooltip:AddLine("  Guide lists " .. claim.reported, .76, .8, .86, true) end
        return
    end
    local claim = decision and decision.recommendation
    if claim or showAlternative then
        local label, r, g, b = self:PublishedGuideRank(claim)
        tooltip:AddLine("  " .. (claim and claim.kind == "ranked" and "Guide " or "") .. label, r, g, b, false)
    end
    self:AddSituationRows(tooltip, decision, expanded)
    if claim then
        local condition = claim.condition
        for _, row in ipairs(decision.rows or {}) do
            if row.label == condition then condition = nil; break end
        end
        if condition then
            tooltip:AddLine("  " .. claim.condition, .86, .89, .95, true)
        end
        if claim.tabs then tooltip:AddLine("  Outfit · " .. table.concat(claim.tabs, " / "), .76, .80, .86, true) end
    end
end

function Widgets:AddSituationRows(tooltip, decision, expanded)
    for _, row in ipairs(decision and decision.rows or {}) do
        tooltip:AddLine("  " .. row.label, .86, .89, .95, false)
        if tooltip.StyleLast then tooltip:StyleLast({kind = "situation", icon = row.icon, indent = 12}) end
        if expanded then
            local claim = decision.recommendation
            if row.reason and (not claim or row.reviewed and row.reason ~= claim.grade) then
                tooltip:AddLine("    " .. row.reason, .76, .80, .86, true)
                if tooltip.StyleLast then tooltip:StyleLast({kind = "detail", indent = 24}) end
            end
            if row.active then
                tooltip:AddLine("    Fits a legal setup for these conditions.", .76, .80, .86, true)
                if tooltip.StyleLast then tooltip:StyleLast({kind = "detail", indent = 24}) end
            end
        end
    end
end

local function locatedPieces(pieces)
    local names = {}
    for _, item in ipairs(pieces or {}) do
        local location = item.state == "bag" and "bags" or item.state
        names[#names+1] = item.name .. (location and " (" .. location .. ")" or "")
    end
    return table.concat(names, " + ")
end

function Widgets:PreviewLines(result, compact)
    local lines = {"Preview · No verified " .. result.referenceMissing .. " gear set", "Reference talents"}
    for _, choice in ipairs(result.choices) do
        local setup = locatedPieces(choice.pieces)
        if setup == "" then setup = "No verified combination" end
        if choice.needs then setup = setup .. " · " .. choice.needs .. " missing" end
        lines[#lines+1] = choice.purpose .. " · " .. setup
        local alternative = locatedPieces(choice.alternative)
        if not compact and alternative ~= "" and not choice.incomplete then
            lines[#lines+1] = "Owned alternative · " .. alternative
        end
        if choice.incomplete then
            lines[#lines+1] = "Missing facts · " .. (choice.missing and choice.missing.name or "Inventory")
        end
    end
    return lines
end

local function partnerLine(action)
    if not action then return end
    local incoming, retained = locatedPieces(action.incoming), locatedPieces(action.retained)
    if retained ~= "" then return "Keep " .. retained end
    if #(action.incoming or {}) > 1 then return "Together · " .. incoming end
end

function Widgets:AddPurposeRows(tooltip, result, view, expanded, advisory, step, shared)
    if result and result.referenceMissing then
        for _, line in ipairs(self:PreviewLines(result,not expanded)) do tooltip:AddLine("  " .. line, .86, .89, .95, true) end
        return
    end
    local rows, qualification, _, effectTrace = self:PurposeRows(result, view, advisory, expanded, true)
    for _, row in ipairs(rows) do
        if step then step() end
        local r, g, b = self:PurposeColor(row)
        local line = "  " .. row.purpose .. " " .. row.verdict:lower()
        if tooltip.StyleLast then tooltip:AddLine(line, .93, .93, .96, false)
        else tooltip:AddLine(line, r, g, b, false) end
        local group = tooltip.lines and #tooltip.lines
        if tooltip.StyleLast then tooltip:StyleLast({kind = "purpose", indent = 12, group = group,
            color = {r, g, b}, purpose = row.purpose}) end
        local function detail(text, wrap)
            tooltip:AddLine("    " .. text, .76, .80, .86, wrap)
            if tooltip.StyleLast then tooltip:StyleLast({kind = "detail", indent = 24, group = group}) end
        end
        local decision = row.result
        if row.verdict == "Equipped" then
            local names = {}
            for _, item in ipairs(decision.replacements or {}) do names[#names + 1] = item.name end
            if #names > 0 then
                local subject = table.concat(names, " + ")
                detail(subject .. (row.uncertain and " may rate higher" or #names > 1 and " rate higher" or " rates higher"), true)
            end
            self:AddSetThresholds(detail, decision, true, not row.projection and shared)
        elseif row.verdict == "Best owned" and decision.comparisonTrace and decision.comparisonTrace.context
            and not decision.comparisonTrace.context.leveling and not row.projection then
            local action = decision.equipSwap or decision.equippedComparison
            if action and action.delta and action.delta > 0 and not action.blocker then
                local partner = partnerLine(action)
                if partner then detail(partner, true) end
                local names = {}
                for _, item in ipairs(action.replacements or {}) do names[#names + 1] = item.name end
                if #names > 0 then
                    detail((action.conditional or row.uncertain) and "Possible improvement over " .. table.concat(names, " + ")
                        or "Replaces " .. table.concat(names, " + "), true)
                end
                self:AddSetThresholds(detail, action, nil, shared)
            end
        elseif not expanded and not row.projection and decision.delta and decision.delta < 0 then
            self:AddSetThresholds(detail, decision.equippedComparison or decision, nil, shared)
        end
        if expanded then
            if row.buildCondition then detail(row.buildCondition, true) end
            local lines = self:PurposeExplanationLines(row, true)
            for index, text in ipairs(lines) do detail(text, lines.wrap and lines.wrap[index] == true) end
            if row.qualification then detail(row.qualification, false) end
            if row.effectDetail then detail(row.effectDetail, true) end
        end
    end
    if shared and effectTrace then
        local set = uncertainSet(effectTrace)
        if set and shared(effectTrace, false, set.name .. " bonus value uncertain", set.key) then qualification = nil end
    end
    if qualification then
        local defense = qualification:find("^Defense ") ~= nil
        tooltip:AddLine("  " .. qualification, defense and .98 or .76, defense and .65 or .80, defense and .57 or .86, true)
        if tooltip.StyleLast then tooltip:StyleLast({kind = "qualification", indent = 12}) end
    end
    return rows
end

local SHORT_VERDICT = {
    ["Possible upgrade"] = "Compare", ["Possible downgrade"] = "Compare",
    ["Stats unavailable"] = "No stats", ["Unavailable"] = "No swap",
}

function Widgets:FitGearVerdict(row, width)
    local text = row.purpose .. " " .. row.verdict:lower()
    if not width then return text end
    if not self.gearVerdictMeasure then
        self.gearVerdictMeasure = self:CreateLabel(UIParent, "", "GameFontNormalSmall")
        self.gearVerdictMeasure:Hide()
    end
    local measure = self.gearVerdictMeasure
    measure:SetText(text)
    if measure:GetStringWidth() <= width then return text end
    measure:SetText(row.verdict)
    if measure:GetStringWidth() <= width then return row.verdict end
    return SHORT_VERDICT[row.verdict] or row.verdict
end

function Widgets:GearAdviceSignature(view, expanded)
    if not view then return "" end
    local fields = {}
    if BigBiSList.isForever then
        if view.swap and view.swap.referenceMissing then return table.concat(self:PreviewLines(view.swap), "\031") end
        local rows, qualification = self:PurposeRows(view.swap, view, view.advisory, expanded)
        for _, row in ipairs(rows) do
            local r, g, b = self:PurposeColor(row)
            fields[#fields + 1] = table.concat({row.purpose, row.verdict, r, g, b}, "/")
            local action = row.result and (row.result.equipSwap or row.result.equippedComparison)
            if action then
                fields[#fields+1] = partnerLine(action) or ""
                fields[#fields+1] = locatedPieces(action.replacements)
            end
        end
        fields[#fields + 1] = qualification or ""
        if expanded then
            for _, row in ipairs(rows) do
                for _, line in ipairs(self:PurposeExplanationLines(row)) do fields[#fields + 1] = line end
                fields[#fields + 1] = row.qualification or ""
                if row.effectDetail then fields[#fields + 1] = row.effectDetail end
            end
        end
        return table.concat(fields, "\031")
    end
    for _, key in ipairs({"today", "action", "evidence", "strength", "range", "requirement", "acquisition", "comparisonDetail", "tone", "grade"}) do
        fields[#fields + 1] = tostring(view[key] or "")
    end
    return table.concat(fields, "\031")
end

-- Prepared advice retains its structure; the renderer owns only its embedded
-- native line and never clears item content or invokes the owner's callback.
function Widgets:TooltipPresentation()
    local out = {lines = {}, signatures = {}}
    local function add(method, ...)
        local values, signature = {...}, {method}
        for i = 1, select("#", ...) do
            if not BigBiSList.IsReadableValue(values[i]) then
                out.lines.unreadable = true
                return
            end
            signature[#signature + 1] = tostring(values[i])
        end
        out.lines[#out.lines + 1] = {method = method, values = values}
        out.signatures[#out.signatures + 1] = table.concat(signature, "\031")
    end
    function out:AddLine(...) add("AddLine", ...) end
    function out:AddDoubleLine(...) add("AddDoubleLine", ...) end
    function out:StyleLast(style)
        if self.lines.unreadable then return end
        self.lines[#self.lines].style = style
        local color = style.color or {}
        self.signatures[#self.signatures + 1] = table.concat({style.kind or "", style.indent or 0,
            style.group or "", style.purpose or "", style.icon or "", color[1] or "", color[2] or "", color[3] or ""}, "/")
    end
    function out:Signature() return table.concat(self.signatures, "\030") end
    return out
end

local function tooltipValue(region, method, ...)
    if not region or not region[method] then return end
    local ok, value = pcall(region[method], region, ...)
    if ok and BigBiSList.IsReadableValue(value) then return value end
end

local function tooltipNumber(region, method)
    local value = tooltipValue(region, method)
    if type(value) == "number" then return value end
end

local function nativeTooltipLine(tooltip, index)
    local name = tooltipValue(tooltip, "GetName")
    return type(name) == "string" and _G[name .. "TextLeft" .. index]
end

local function tooltipAccessible(tooltip)
    if not tooltip or not tooltip.AddLine then return false end
    return not tooltip.IsForbidden or tooltipValue(tooltip, "IsForbidden") == false
end

local function accessibleAnchor(region)
    if not region then return false end
    if region.IsAnchoringSecret and tooltipValue(region, "IsAnchoringSecret") ~= false
        or region.IsAnchoringRestricted and tooltipValue(region, "IsAnchoringRestricted") ~= false
        or region.CanAccessAllPoints and tooltipValue(region, "CanAccessAllPoints") ~= true then return false end
    if not region.GetPoint then return false end
    local ok, point, relative, relativePoint, x, y = pcall(region.GetPoint, region, 1)
    local readable = BigBiSList.IsReadableValue
    return ok and readable(point) and readable(relative) and readable(relativePoint) and readable(x) and readable(y)
end

local function runTooltipWork(kind, callback, ...)
    local ui = BigBiSList.UI
    if ui and ui.RunTimed then return ui:RunTimed(kind, callback, ...) end
    return callback(...)
end

local function sectionSlot(tooltip, section)
    if not section.slotText then return end
    local count = tooltipNumber(tooltip, "NumLines")
    if not count then return nil, true end
    local name = tooltipValue(tooltip, "GetName")
    if type(name) ~= "string" then return nil, true end
    local restricted, match = false, nil
    -- Track the actual line, including addons which move appended text on Show.
    for index = 1, count do
        local line = _G[name .. "TextLeft" .. index]
        if line then
            local text = tooltipValue(line, "GetText")
            if text == nil then restricted = true
            elseif text == section.slotText then
                if match then return nil, true end
                match = line
            end
        else restricted = true end
    end
    if match then return match end
    return nil, restricted
end

local function detachSection(section)
    section:Hide()
    section:ClearAllPoints()
    section.slot, section.slotText = nil, nil
end

function Widgets:ClearTooltipSection(tooltip, nativeCleared)
    local section = tooltip and tooltip.__bigBisSection
    local accessible = not nativeCleared and tooltipAccessible(tooltip)
    local changed
    if section then
        local slot = accessible and sectionSlot(tooltip, section)
        detachSection(section)
        if not nativeCleared then section.signature = nil end
        if slot then changed = pcall(slot.SetText, slot, "") end
    end
    if not tooltip then return end
    local plain = tooltip.__bigBisTextSection
    local line = accessible and plain and sectionSlot(tooltip, plain)
    if line then changed = pcall(line.SetText, line, "") or changed end
    tooltip.__bigBisTextSection = nil
    if not nativeCleared then tooltip.__bigBisSectionRefresh, tooltip.__bigBisSectionBuild = nil, nil end
    if changed and tooltipValue(tooltip, "IsShown") then tooltip:Show() end
end

local function tooltipBodyFont(tooltip)
    local body = nativeTooltipLine(tooltip, 2) or nativeTooltipLine(tooltip, 1) or GameTooltipText
    if body then
        local ok, path, size, flags = pcall(body.GetFont, body)
        local readable = BigBiSList.IsReadableValue
        if not (ok and readable(path) and readable(size) and readable(flags)) then return end
        if type(path) == "string" and type(size) == "number" then return path, size, flags end
    end
    return "Fonts\\FRIZQT__.TTF", 12, ""
end

local function sectionGroup(section, index)
    local group = section.groups[index]
    if not group then
        group = CreateFrame("Frame", nil, section)
        group:SetFrameLevel(section.groupLevel)
        group.fill = group:CreateTexture(nil, "BACKGROUND")
        group.fill:SetAllPoints()
        group.edges = {}
        for i = 1, 4 do group.edges[i] = group:CreateTexture(nil, "BORDER") end
        group.edges[1]:SetPoint("TOPLEFT"); group.edges[1]:SetPoint("TOPRIGHT"); group.edges[1]:SetHeight(1)
        group.edges[2]:SetPoint("BOTTOMLEFT"); group.edges[2]:SetPoint("BOTTOMRIGHT"); group.edges[2]:SetHeight(1)
        group.edges[3]:SetPoint("TOPLEFT"); group.edges[3]:SetPoint("BOTTOMLEFT"); group.edges[3]:SetWidth(1)
        group.edges[4]:SetPoint("TOPRIGHT"); group.edges[4]:SetPoint("BOTTOMRIGHT"); group.edges[4]:SetWidth(1)
        group.accent = group:CreateTexture(nil, "OVERLAY")
        group.accent:SetPoint("TOPLEFT"); group.accent:SetPoint("BOTTOMLEFT"); group.accent:SetWidth(2)
        section.groups[index] = group
    end
    return group
end

local function layoutSection(section, width, step)
    section:SetWidth(width)
    local y, used, active = 6, 0, nil
    for index, line in ipairs(section.lines) do
        if step and not step() then return false end
        local row, style = section.rows[index], line.style or {}
        if style.kind == "purpose" then
            if active then active:SetHeight(y - active.y + 2) end
            y, used = y + 6, used + 1
            active = sectionGroup(section, used)
            active.key, active.purpose = style.group, style.purpose
            active.fill:SetColorTexture(style.color[1], style.color[2], style.color[3], .10)
            for _, edge in ipairs(active.edges) do edge:SetColorTexture(style.color[1], style.color[2], style.color[3], .45) end
            active.accent:SetColorTexture(style.color[1], style.color[2], style.color[3], 1)
            active:ClearAllPoints(); active:SetPoint("TOPLEFT", section, "TOPLEFT", 3, -y + 3)
            active:SetWidth(width - 6); active.y = y - 3; active:Show()
        elseif not active or active.key ~= style.group then
            if active then active:SetHeight(y - active.y + 2); y = y + 5 end
            active = nil
            if style.kind == "spec" then y = y + 4 end
        end
        local indent = style.indent or 4
        row:ClearAllPoints(); row:SetPoint("TOPLEFT", section, "TOPLEFT", indent + (style.icon and section.fontSize + 4 or 0), -y)
        row:SetWidth(math.max(1, width - indent - 6 - (style.icon and section.fontSize + 4 or 0)))
        row.__bigBisIndent = style.indent
        if style.icon then
            if not row.icon then row.icon = section:CreateTexture(nil, "ARTWORK") end
            row.icon:SetTexture(style.icon); row.icon:SetSize(section.fontSize, section.fontSize)
            row.icon:ClearAllPoints(); row.icon:SetPoint("TOPLEFT", section, "TOPLEFT", indent, -y)
            row.icon:Show()
        elseif row.icon then row.icon:Hide() end
        local height = tooltipNumber(row, "GetStringHeight")
        if not height then return false end
        y = y + math.max(1, height) + 2
    end
    if active then active:SetHeight(y - active.y + 2) end
    for i = used + 1, #section.groups do
        if step and not step() then return false end
        section.groups[i]:Hide()
    end
    section.layoutWidth, section.layoutHeight = width, y + 5
    section:SetHeight(section.layoutHeight)
    return true
end

-- The unused bottom-right cell of our existing icon atlas is transparent. One
-- native line reserves its exact dimensions, so the normal tooltip border and
-- other addons' subsequent lines include our content without a detached frame.
local function reservation(section)
    return string.format("|TInterface\\AddOns\\BigBiSList\\assets\\ui-icons.tga:%d:%d:0:0:256:256:224:256:224:256|t",
        math.ceil(section.layoutHeight), math.ceil(section.minimumWidth))
end

local function anchorReservation(tooltip, section)
    local slot = section.slot
    if not slot or tooltipValue(slot, "GetText") ~= section.slotText then slot = sectionSlot(tooltip, section) end
    if not accessibleAnchor(slot) then return false end
    section:ClearAllPoints()
    if not pcall(section.SetPoint, section, "TOPLEFT", slot, "TOPLEFT") then return false end
    section.slot = slot
    return true
end

local function attachSection(tooltip, section, preparedLayout)
    local slot, restricted = sectionSlot(tooltip, section)
    if restricted then return false end
    local text = reservation(section)
    if not slot then
        tooltip:AddLine(text, 1, 1, 1, false)
        section.slotText = text
        slot = sectionSlot(tooltip, section)
    elseif not accessibleAnchor(slot) then return false
    elseif text ~= section.slotText then
        if not pcall(slot.SetText, slot, text) then return false end
        section.slotText = text
    end
    section.slot = slot
    local shown = tooltipValue(tooltip, "IsShown")
    if shown == nil then return false end
    if shown then tooltip:Show() end
    if not anchorReservation(tooltip, section) then return false end
    section:Show()
    if preparedLayout then return true end
    local tooltipWidth = tooltipNumber(tooltip, "GetWidth")
    if not tooltipWidth then return false end
    local width = math.max(section.minimumWidth, tooltipWidth - 20)
    if math.abs(width - section.layoutWidth) > .5 then
        if not layoutSection(section, width) then return false end
        text = reservation(section)
        if text ~= section.slotText then
            slot = sectionSlot(tooltip, section)
            if not accessibleAnchor(slot) or not pcall(slot.SetText, slot, text) then return false end
            section.slotText = text
            if shown then tooltip:Show() end
            if not anchorReservation(tooltip, section) then return false end
        end
    end
    return true
end

local function tooltipFallbackText(lines, checkpoint)
    local parts = {}
    for _, line in ipairs(lines) do
        if checkpoint then checkpoint() end
        local v, style = line.values, line.style
        if line.method == "AddDoubleLine" then
            parts[#parts + 1] = Widgets:ColorText(v[1], v[3] or 1, v[4] or 1, v[5] or 1) .. " "
                .. Widgets:ColorText(v[2], v[6] or 1, v[7] or 1, v[8] or 1)
        else
            local r, g, b = v[2] or 1, v[3] or 1, v[4] or 1
            if style and style.kind == "purpose" then r, g, b = unpack(style.color) end
            parts[#parts + 1] = Widgets:ColorText(v[1], r, g, b)
        end
    end
    return table.concat(parts, "\n")
end

-- One multiline FontString can grow or shrink around a later addon's footer.
-- Check its exact colored text before each write, even when an addon moves it.
local function useTooltipFallback(tooltip, lines, signature, identity, preparedText)
    local section = tooltip.__bigBisSection
    if section then
        local slot = sectionSlot(tooltip, section)
        detachSection(section)
        section.signature = nil
        if slot then pcall(slot.SetText, slot, "") end
    end
    local plain = tooltip.__bigBisTextSection
    if plain and plain.signature == signature and plain.identity == identity then return end
    local text = preparedText or tooltipFallbackText(lines)
    if plain then
        local line = sectionSlot(tooltip, plain)
        if not line or not pcall(line.SetText, line, text) or tooltipValue(line, "GetText") ~= text then return end
    else
        if not pcall(tooltip.AddLine, tooltip, text, 1, 1, 1, true) then return end
        plain = {}
        tooltip.__bigBisTextSection = plain
    end
    plain.slotText, plain.identity, plain.signature = text, identity, signature
    plain.lines = lines
    plain.publishedAt = GetTime and GetTime() or 0
    if tooltipValue(tooltip, "IsShown") then tooltip:Show() end
end

local function positionTooltipSection(tooltip)
    local section = tooltip and tooltip.__bigBisSection
    if not section or section.layouting or not tooltipAccessible(tooltip)
        or tooltipValue(tooltip, "IsShown") ~= true or not section.signature then return end
    local shown = tooltipValue(section, "IsShown")
    if shown == false then return end
    local width = tooltipNumber(tooltip, "GetWidth")
    local slot, restricted = sectionSlot(tooltip, section)
    if shown == nil or not width or restricted or slot and not accessibleAnchor(slot) then
        useTooltipFallback(tooltip, section.lines, section.signature, section.identity)
        return
    end
    if not slot then detachSection(section); return end
    width = math.max(section.minimumWidth, width - 20)
    if section.slot ~= slot or math.abs(width - section.layoutWidth) > .5 then
        section.layouting = true
        local valid = layoutSection(section, width) and attachSection(tooltip, section)
        section.layouting = nil
        if not valid then useTooltipFallback(tooltip, section.lines, section.signature, section.identity) end
    end
end

function Widgets:PositionTooltipSection(tooltip)
    return runTooltipWork("tooltip positioning", positionTooltipSection, tooltip)
end

function Widgets:RestoreTooltipSection(tooltip)
    local section = tooltip and tooltip.__bigBisSection
    if section and section.signature then
        self:SetTooltipSection(tooltip, section.lines, section.signature, section.expanded, section.identity, true)
    end
end

function Widgets:IsTooltipSectionCurrent(tooltip, identity, signature)
    local plain = tooltip.__bigBisTextSection
    if plain then return plain.identity == identity and plain.signature == signature end
    local section = tooltip.__bigBisSection
    return section and section.identity == identity and section.signature == signature
        and tooltipValue(section, "IsShown") == true and accessibleAnchor(tooltip) and accessibleAnchor(section.slot)
        and tooltipValue(section.slot, "GetText") == section.slotText
end

local function hookTooltipSection(self, tooltip)
    if not tooltip.__bigBisSectionHooked and tooltip.HookScript then
        tooltip:HookScript("OnHide", function() self:ClearTooltipSection(tooltip) end)
        if not tooltip.HasScript or tooltipValue(tooltip, "HasScript", "OnTooltipCleared") then
            tooltip:HookScript("OnTooltipCleared", function() self:ClearTooltipSection(tooltip, true) end)
        end
        tooltip.__bigBisSectionHooked = true
    end
end

local function tooltipLayout(tooltip, expanded)
    local name = tooltipValue(tooltip, "GetName")
    local lineCount = tooltipNumber(tooltip, "NumLines")
    local screenWidth, screenScale = tooltipNumber(UIParent, "GetWidth"), tooltipNumber(UIParent, "GetEffectiveScale")
    local tooltipScale, tooltipWidth = tooltipNumber(tooltip, "GetEffectiveScale"), tooltipNumber(tooltip, "GetWidth")
    if not (tooltip.CreateFontString and type(name) == "string" and lineCount and screenWidth and screenScale
        and tooltipScale and tooltipScale > 0 and tooltipWidth and accessibleAnchor(tooltip)) then return end
    local path, size, flags = tooltipBodyFont(tooltip)
    if not path then return end
    return {path = path, size = size, flags = flags, width = tooltipWidth,
        maximum = math.min(expanded and 440 or 340, screenWidth * screenScale / tooltipScale - 40)}
end

local function createTooltipSection(tooltip)
    local strata, level = tooltipValue(tooltip, "GetFrameStrata"), tooltipNumber(tooltip, "GetFrameLevel")
    if type(strata) ~= "string" or not level then return end
    local section = CreateFrame("Frame", nil, tooltip)
    section:EnableMouse(false)
    section:SetFrameStrata(strata)
    section:SetFrameLevel(level + 2)
    section.groupLevel = level + 1
    section.background = section:CreateTexture(nil, "BACKGROUND")
    section.background:SetAllPoints(); section.background:SetColorTexture(1, 1, 1, .025)
    section.rows, section.groups = {}, {}
    if not tooltip.__bigBisSectionPositionHooked then
        tooltip:HookScript("OnSizeChanged", function() Widgets:PositionTooltipSection(tooltip) end)
        if hooksecurefunc then hooksecurefunc(tooltip, "Show", function() Widgets:PositionTooltipSection(tooltip) end) end
        tooltip.__bigBisSectionPositionHooked = true
    end
    return section
end

local function fillTooltipSection(self, section, lines, signature, expanded, identity, layout, step)
    -- A pooled section can inherit restrictions through its previous native spacer.
    -- Measure while detached. Only a verified reservation may anchor it again.
    section:ClearAllPoints()
    section.expanded, section.lines, section.signature, section.identity = expanded, lines, signature, identity
    local path, size, flags, maximum = layout.path, layout.size, layout.flags, layout.maximum
    section.fontPath, section.fontSize, section.fontFlags, section.maximumWidth = path, size, flags, maximum
    local width = math.min(180, maximum)
    for index, line in ipairs(lines) do
        if step and not step() then return end
        local row = section.rows[index]
        if not row then
            row = section:CreateFontString(nil, "OVERLAY", "GameTooltipText")
            row:SetJustifyH("LEFT"); row:SetJustifyV("TOP")
            section.rows[index] = row
        end
        local values, style = line.values, line.style or {}
        local text, r, g, b, wrap = values[1], values[2], values[3], values[4], values[5]
        if line.method == "AddDoubleLine" then
            text = values[1] .. " " .. self:ColorText(values[2], values[6] or 1, values[7] or 1, values[8] or 1)
            r, g, b, wrap = values[3], values[4], values[5], false
        end
        row:SetFont(path, size, flags or "")
        row:SetWidth(0); row:SetWordWrap(wrap == true)
        row:SetTextColor(r or 1, g or 1, b or 1)
        if style.indent then text = text:gsub("^ +", "") end
        if tooltipValue(row, "GetText") ~= text then row:SetText(text) end
        local measuredWidth = tooltipNumber(row, "GetStringWidth")
        if not measuredWidth then return end
        width = math.max(width, math.min(maximum, measuredWidth + (style.indent or 4) + 6 + (style.icon and size + 4 or 0)))
        row:Show()
    end
    for index = #lines + 1, #section.rows do
        if step and not step() then return end
        section.rows[index]:Hide()
        if section.rows[index].icon then section.rows[index].icon:Hide() end
    end
    return width
end

local function commitTooltipSection(tooltip, section, lines, signature, identity)
    local prior = tooltip.__bigBisSection
    if prior then
        section.slot, section.slotText = prior.slot, prior.slotText
        detachSection(prior)
    end
    tooltip.__bigBisSection, tooltip.__bigBisSpareSection = section, prior
    section.publishedAt = GetTime and GetTime() or 0
    section.layouting = true
    local valid = attachSection(tooltip, section, true)
    section.layouting = nil
    if not valid then useTooltipFallback(tooltip, lines, signature, identity) end
end

local function setTooltipSection(self, tooltip, lines, signature, expanded, identity, restoring, prepared)
    if not tooltipAccessible(tooltip) or lines.unreadable then return end
    if tooltip.IsShown and tooltipValue(tooltip, "IsShown") == nil then return end
    if not restoring then
        tooltip.__bigBisSectionRefresh, tooltip.__bigBisSectionBuild = nil, nil
    end
    if prepared == true then
        hookTooltipSection(self, tooltip)
        return useTooltipFallback(tooltip, lines, signature, identity)
    end
    if type(prepared) == "string" then return useTooltipFallback(tooltip, lines, signature, identity, prepared) end
    if prepared then return commitTooltipSection(tooltip, prepared, lines, signature, identity) end
    hookTooltipSection(self, tooltip)
    local section = tooltip.__bigBisSection
    local plain = tooltip.__bigBisTextSection
    if plain then
        if plain.identity == identity then return useTooltipFallback(tooltip, lines, signature, identity) end
        local old = sectionSlot(tooltip, plain)
        if not old or not pcall(old.SetText, old, "") then return end
        tooltip.__bigBisTextSection = nil
    end
    local layout = tooltipLayout(tooltip, expanded)
    section = layout and (section or createTooltipSection(tooltip))
    if not section then return useTooltipFallback(tooltip, lines, signature, identity) end
    tooltip.__bigBisSection = section
    local unchanged = section.signature == signature and section.identity == identity
    local shown = tooltipValue(section, "IsShown")
    if shown == nil then return useTooltipFallback(tooltip, lines, signature, identity) end
    if unchanged and section.fontPath == layout.path and section.fontSize == layout.size and section.fontFlags == layout.flags
        and section.maximumWidth == layout.maximum and section.layoutHeight then
        if shown and accessibleAnchor(sectionSlot(tooltip, section)) then return end
        if restoring then
            section.layouting = true
            local attached = attachSection(tooltip, section)
            section.layouting = nil
            if not attached then useTooltipFallback(tooltip, lines, signature, identity) end
            return
        end
    end
    local width = fillTooltipSection(self, section, lines, signature, expanded, identity, layout)
    if not width then return useTooltipFallback(tooltip, lines, signature, identity) end
    if not unchanged then section.publishedAt = GetTime and GetTime() or 0 end
    section.minimumWidth = width
    section.layouting = true
    local valid = layoutSection(section, width) and attachSection(tooltip, section)
    section.layouting = nil
    if not valid then useTooltipFallback(tooltip, lines, signature, identity) end
end

-- Prepare native rows while hidden. Only the current complete section can
-- take over the spacer, even if the client clears and refills the same item.
function Widgets:PaintTooltipSection(tooltip, lines, signature, expanded, identity, checkpoint, current)
    if lines.unreadable or not current() then return end
    hookTooltipSection(self, tooltip)
    local layout = tooltipLayout(tooltip, expanded)
    local section = layout and (tooltip.__bigBisSpareSection or createTooltipSection(tooltip))
    local function paintFallback()
        local text = tooltipFallbackText(lines, checkpoint)
        checkpoint(.2)
        if current() then self:SetTooltipSection(tooltip, lines, signature, expanded, identity, nil, text) end
    end
    if not section or tooltip.__bigBisTextSection then
        return paintFallback()
    end
    section:Hide()
    local token = {}
    tooltip.__bigBisSpareSection, tooltip.__bigBisSectionBuild = section, token
    local function step()
        checkpoint()
        return tooltip.__bigBisSectionBuild == token
    end
    local width = fillTooltipSection(self, section, lines, signature, expanded, identity, layout, step)
    local ready
    if width then
        section.minimumWidth = math.max(width, layout.width - 20)
        ready = layoutSection(section, section.minimumWidth, step)
    end
    checkpoint(.2)
    if tooltip.__bigBisSectionBuild ~= token or not current() then return end
    if not ready then return paintFallback() end
    self:SetTooltipSection(tooltip, lines, signature, expanded, identity, nil, section)
end

function Widgets:SetTooltipSection(...)
    return runTooltipWork("tooltip publication", setTooltipSection, self, ...)
end

-- Publish verified advice through one native line when the styled layout
-- would need to yield. The native tooltip holds the complete colored text.
function Widgets:SetTooltipTextSection(tooltip, lines, signature, identity)
    return self:SetTooltipSection(tooltip, lines, signature, false, identity, nil, true)
end

function Widgets:QueueTooltipWork(build, current, ready, finished)
    local rating = BigBiSList.ForeverGearRating
    -- A held pointer participates in the same fair dispatch as visible badges.
    local job = rating:QueueWork(-5, build, current, ready, false, finished)
    job.badgePhase, job.stepReserveMs = "hover", .10
    return job
end

function Widgets:QueueTooltipSection(tooltip, lines, signature, expanded, identity, current, cooperative)
    if lines.unreadable then return end
    if not C_Timer or not C_Timer.After or not GetTime then
        local ok, valid = pcall(current)
        if ok and BigBiSList.IsReadableValue(valid) and valid then self:SetTooltipSection(tooltip, lines, signature, expanded, identity) end
        return
    end
    local queued = tooltip.__bigBisSectionRefresh
    if self:IsTooltipSectionCurrent(tooltip, identity, signature) then
        tooltip.__bigBisSectionRefresh = nil
        return
    end
    if queued and queued.identity == identity and queued.signature == signature then
        -- Keep the latest owner check without duplicating the paint job.
        queued.current = current
        return
    end
    if not queued or queued.identity ~= identity then queued = {}; tooltip.__bigBisSectionRefresh = queued end
    queued.lines, queued.signature, queued.expanded, queued.identity, queued.current = lines, signature, expanded, identity, current
    if queued.scheduled then return end
    queued.scheduled = true
    local enqueue
    local function stillQueued()
        if tooltip.__bigBisSectionRefresh ~= queued or not tooltipAccessible(tooltip)
            or not tooltipValue(tooltip, "IsShown") then return false end
        local ok, valid = pcall(queued.current)
        if not ok and geterrorhandler then pcall(geterrorhandler(), valid) end
        return ok and BigBiSList.IsReadableValue(valid) and valid
    end
    local function publish(checkpoint)
        if not stillQueued() then
            if tooltip.__bigBisSectionRefresh == queued then tooltip.__bigBisSectionRefresh = nil end
            return
        end
        if not checkpoint then return self:SetTooltipSection(tooltip, queued.lines, queued.signature, queued.expanded, queued.identity) end
        local signature = queued.signature
        self:PaintTooltipSection(tooltip, queued.lines, signature, queued.expanded, queued.identity, checkpoint,
            function() return queued.signature == signature and stillQueued() end)
        if tooltip.__bigBisSectionRefresh == queued then
            if queued.signature ~= signature then enqueue()
            else tooltip.__bigBisSectionRefresh = nil end
        end
    end
    enqueue = function()
        if tooltip.__bigBisSectionRefresh ~= queued then return end
        local rating = BigBiSList.ForeverGearRating
        if BigBiSList.isForever and rating and rating.QueueWork then
            local function pending() return tooltip.__bigBisSectionRefresh == queued end
            if cooperative then
                local finished
                local job = self:QueueTooltipWork(function(checkpoint)
                    publish(checkpoint)
                    finished = true
                end, function() return finished or stillQueued() end, nil, function(work)
                    if work.cancelled and pending() then
                        tooltip.__bigBisSectionRefresh, tooltip.__bigBisSectionBuild = nil, nil
                    end
                end)
                rating:TagWork(job, "tooltip publication", "prepared section", nil)
            else rating:QueueWork(0, function() end, pending, function() publish() end) end
        else
            runTooltipWork("tooltip publication", publish)
        end
    end
    enqueue()
end

function Widgets:RefreshTooltipSection(tooltip, immediate)
    local advice = tooltip and tooltip.__bigBisGearAdvice
    if self:IsTooltipAdviceCurrent(tooltip, advice) then
        advice.refresh(immediate)
    end
end

function Widgets:RecommendationKey(data)
    local claim = type(data) == "table" and data.published_pick
    return claim and table.concat({claim.source, claim.id, data.phase or "", claim.slot, claim.identity,
        table.concat(claim.positions or {}, ","), claim.faction or ""}, "\031")
end

function Widgets:TooltipOwnerData(owner)
    return owner and (owner.detailData or owner.gearData or owner.comparisonData or owner.tooltipRow and owner.tooltipRow.boundData)
end

function Widgets:TooltipItemKey(data)
    return data and table.concat({tostring(data.item_id), tostring(data.item_link or data.stat_identity),
        tostring(data.slotKey or data.slot), tostring(data.guid), self:RecommendationKey(data) or ""}, "/")
end

function Widgets:IsTooltipAdviceCurrent(tooltip, advice)
    local owner = advice and advice.owner
    if not owner or not tooltipAccessible(tooltip) or not tooltipValue(tooltip, "IsShown")
        or tooltipValue(tooltip, "GetOwner") ~= owner or owner.bindToken ~= advice.binding
        or owner.__bigBisTooltipGeneration ~= advice.generation then return false end
    local data = self:TooltipOwnerData(owner)
    return not data or self:TooltipItemKey(data) == advice.itemKey
end

function Widgets:GearIconText(key, text)
    local index = ICON_INDEX[key]
    if not index or not text then return text end
    local x, y = index % 8 * 32, math.floor(index / 8) * 32
    return string.format("|TInterface\\AddOns\\BigBiSList\\assets\\ui-icons.tga:13:13:0:0:256:256:%d:%d:%d:%d|t %s",
        x, x + 32, y, y + 32, text)
end

function Widgets:GearAdviceText(view, summary)
    local icon = view.tone == "gain" and "upgradeArrow" or view.tone == "future" and "clock"
    return self:GearIconText(icon, summary or view.today)
end

local gearStats = {
    stamina = {"Stamina", "health", "Stam"}, strength = {"Strength", "strength", "Str"},
    agility = {"Agility", "agility", "Agi"}, intellect = {"Intellect", "intellect", "Int"},
    spirit = {"Spirit", "spirit"}, healing_power = {"Healing Power", "healing"},
    spell_power = {"Spell Power", "spell power", "SP"}, spell_damage = {"Spell Damage", "spell damage"},
    dps = {"Weapon DPS", "weapon DPS", "DPS"}, ranged_dps = {"Ranged DPS", "ranged DPS"}, wand_dps = {"Wand DPS", "wand DPS"},
    attack_power = {"Attack Power", "AP"}, ranged_attack_power = {"Ranged Attack Power", "ranged AP", "RAP"},
    mp5 = {"Mana per 5 sec", "mana regen", "MP5"}, hp5 = {"Health per 5 sec", "health regen", "HP5"},
    expertise = {"Expertise", "expertise"}, proc_dps = {"Damage procs", "proc damage"}, proc_hps = {"Healing and absorbs", "proc healing"},
    defense = {"Defense", "defense", "Def"}, block_value = {"Block Value", "block value", "BV"},
    block_percent = {"Block Chance", "block chance", "Block"},
}

local function swapStatName(stat, style)
    local names = gearStats[stat]
    if names then return names[style] or names[2] or names[1] end
    local name = stat:gsub("_percent$", ""):gsub("_", " ")
    return style == 1 and name:gsub("%f[%a]%l", string.upper) or name
end

-- Display the base copy independently of route, set valuation and personal advice.
-- Never start a lookup or a comparison while rendering a row.
local baseOrder = {"armor", "block_value", "stamina", "strength", "agility", "intellect", "spirit", "defense"}
function Widgets:KnownItemStats(itemId, link)
    local rating = BigBiSList.ForeverGearRating
    local key = rating and rating:NormalizeLink(itemId, link)
    local item = key and rating:GetPublishedFacts(key)
    if not item or item.id ~= itemId or item.has_random_stats or not next(item.stats or {}) then return end
    local parts, seen, rest = {}, {}, {}
    local function add(stat)
        local value = item.stats[stat]
        if type(value) ~= "number" then return end
        local unit = stat:match("_percent$") and "%" or ""
        parts[#parts+1] = ("%g%s %s"):format(value, unit, swapStatName(stat, 1))
        seen[stat] = true
    end
    for _, stat in ipairs(baseOrder) do add(stat) end
    for stat in pairs(item.stats) do
        if not seen[stat] and stat ~= "weapon_min_damage" and stat ~= "weapon_max_damage"
            and stat ~= "weapon_speed" then rest[#rest+1] = stat end
    end
    table.sort(rest)
    for _, stat in ipairs(rest) do add(stat) end
    if #parts > 0 then return table.concat(parts, " · ") end
end

local function displayEvidence(rating, result)
    local evidence = rating:GetSwapExplanation(result, true)
    local trace = result.comparisonTrace
    if evidence and trace and evidence.armorComplete == nil and (evidence.raw.armor or 0) ~= 0 then
        evidence.armorComplete = true
        for _, loadouts in ipairs({{trace.before, trace.after}, {trace.after, trace.before}}) do
            for slot, piece in pairs(loadouts[1]) do
                if piece ~= loadouts[2][slot] and rating:IsArmorMissing(piece.facts) then
                    evidence.armorComplete = false
                    return evidence
                end
            end
        end
    end
    return evidence
end

local function scoredChanges(explanation)
    if explanation.statChanges then return explanation.statChanges end
    local stats, included, attributed = {}, {}, {}
    for _, derived in ipairs(explanation.derived or {}) do
        attributed[derived.stat] = (attributed[derived.stat] or 0) + derived.points
        stats[#stats + 1] = {stat = derived.target, amount = derived.amount, points = derived.points,
            source = derived.source, sourceAmount = explanation.raw[derived.source], scored = true}
    end
    local function add(stat)
        if included[stat] or stat == "weapon_min_damage" or stat == "weapon_max_damage" or stat == "weapon_speed"
            or (stat == "armor" and explanation.armorComplete == false) then return end
        included[stat] = true
        local amount = explanation.raw[stat] or 0
        local points = (explanation.points[stat] or 0) - (attributed[stat] or 0)
        if math.abs(amount) >= 0.000001 or math.abs(points) >= 0.000001 then
            stats[#stats + 1] = {stat = stat, amount = amount, points = points, scored = explanation.points[stat] ~= nil}
        end
    end
    for stat in pairs(explanation.raw) do add(stat) end
    for stat in pairs(explanation.points) do add(stat) end
    table.sort(stats, function(a, b)
        if math.abs(a.points) ~= math.abs(b.points) then return math.abs(a.points) > math.abs(b.points) end
        if a.stat ~= b.stat then return a.stat < b.stat end
        return (a.source or "") < (b.source or "")
    end)
    explanation.statChanges = stats
    return stats
end

local function tradeoff(explanation, delta)
    local gains, losses, totalGains, totalLosses = {}, {}, 0, 0
    for _, change in ipairs(scoredChanges(explanation)) do
        local points = change.points
        if points > 0.000001 then
            gains[#gains + 1], totalGains = change, totalGains + points
        elseif points < -0.000001 then
            losses[#losses + 1], totalLosses = change, totalLosses - points
        end
    end
    local winning, opposing = gains, totalLosses
    if delta < 0 then winning, opposing = losses, totalGains end
    local more = #winning > 1 and math.abs(winning[1].points) <= opposing
    return gains, losses, more
end

local function mechanicReason(explanation, delta)
    local mechanic = explanation.mechanic
    if not mechanic then return explanation.cap end
    local featured
    for _, change in ipairs(mechanic.changes) do
        if change.gained == (delta > 0) then
            if featured then return mechanic.kind == "set" and "Set bonuses tip the swap" or "Item effects tip the swap" end
            featured = change
        end
    end
    if not featured then return end
    if mechanic.kind == "set" then return (featured.gained and "Completes " or "Breaks ") .. featured.name, "Set bonus tips the swap" end
    if featured.rule and featured.rule.ppm_range then
        local school = featured.rule.school
        return (featured.gained and "Gains " or "You'd lose ") .. school:sub(1, 1):upper() .. school:sub(2) .. " damage on hit"
    end
    if featured.retained then return featured.name .. " tips the swap", "Item effect tips the swap" end
    return (featured.gained and "Gains " or "Loses ") .. featured.name, "Item effect tips the swap"
end

local function numberText(amount, signed)
    if math.abs(amount) < 0.05 and amount ~= 0 then return (amount < 0 and "-" or signed and "+" or "") .. "<0.1" end
    local text = string.format("%.1f", math.abs(amount)):gsub("0+$", ""):gsub("%.$", "")
    return (amount < 0 and "-" or signed and amount > 0 and "+" or "") .. text
end

local function statAmount(change, signed)
    local pct = (change.stat:find("_percent$", 1) or change.stat == "expertise")
        and (math.abs(change.amount) == 1 and " percentage point" or " percentage points") or ""
    return numberText(signed and change.amount or math.abs(change.amount), signed) .. pct .. " " .. swapStatName(change.stat, 1)
end

-- These are item stats, not point contributions. Keep losses visible even
-- when a cap makes them worth zero for the selected build.
function Widgets:BaseStatTradeoff(before, after)
    if not before or not after or not before.stats or not after.stats then return end
    local normalize = BigBiSList.ForeverScoring.NormalizeStats
    local changes, gains, losses = normalize(after.stats), {}, {}
    for stat, value in pairs(normalize(before.stats)) do
        if type(value) ~= "number" then return end
        changes[stat] = (changes[stat] or 0) - value
    end
    for stat, amount in pairs(changes) do
        if type(amount) ~= "number" then return end
        if math.abs(amount) >= .000001 and (stat ~= "armor" or not
            (BigBiSList.ForeverGearRating:IsArmorMissing(before) or BigBiSList.ForeverGearRating:IsArmorMissing(after))) then
            local list = amount > 0 and gains or losses
            list[#list+1] = statAmount({stat=stat,amount=amount},true)
        end
    end
    if #gains + #losses == 0 then return end
    table.sort(gains)
    table.sort(losses)
    for _, loss in ipairs(losses) do gains[#gains+1] = loss end
    return "Base stats · " .. table.concat(gains, ", ")
end

local function evidenceAmount(change)
    if not change.source then
        return change.amount ~= 0 and statAmount(change, true) or swapStatName(change.stat, 1)
    end
    local source = swapStatName(change.source, 1)
    if change.amount == 0 then return swapStatName(change.stat, 1) .. " from " .. source end
    if change.sourceAmount and change.sourceAmount ~= 0 then
        source = statAmount({stat = change.source, amount = change.sourceAmount}, true)
    end
    return source .. " gives " .. statAmount(change, true)
end

local function joinBenefits(changes, first, last, itemStats)
    local names = {}
    for index = first, math.min(last, #changes) do
        local change = changes[index]
        if not itemStats and change.amount * change.points <= 0 then return end
        local name = itemStats and change.stat == "block_percent"
            and (numberText(math.abs(change.amount)) .. "% chance to Block with a shield") or statAmount(change, false)
        names[#names + 1] = change.source and name .. " from " .. swapStatName(change.source, 1) or name
    end
    if #names > 1 then
        local lastName = table.remove(names)
        names[#names] = names[#names] .. " and " .. lastName
    end
    return table.concat(names, ", ")
end

local function procDamage(item)
    for _, rule in ipairs(item and item.effect_rules or {}) do
        if rule.ppm_range and rule.school then return rule.school:sub(1, 1):upper() .. rule.school:sub(2) .. " damage on hit" end
    end
end

local function armorTradeoff(explanation)
    local raw = explanation.raw
    if explanation.armorComplete == false or not raw.armor or raw.armor == 0 or not raw.block_percent or raw.block_percent == 0 then return end
    local gains, losses = {}, {}
    for _, change in ipairs(scoredChanges(explanation)) do
        if not change.source and change.amount ~= 0 then
            local side = change.amount > 0 and gains or losses
            side[#side + 1] = change
        end
    end
    if #gains == 0 or #losses == 0 or #gains > 3 or #losses > 3 then return end
    return "You gain " .. joinBenefits(gains, 1, #gains, true) .. ". You lose " .. joinBenefits(losses, 1, #losses, true) .. "."
end

function Widgets:SwapDecisionSummary(item, swap)
    local result = swap and (swap.forecast or swap)
    if result and result.purposes and #result.purposes > 1 then return end
    if result and result.status == "best_owned" then
        return self:DecisionReason(item, result)
    end
    if not result or result.delta == nil then return end
    if result.conditional and not result.blockReversal then return self:DecisionReason(item, result) end
    local evidence = displayEvidence(BigBiSList.ForeverGearRating, result)
    if not evidence then return end
    local mechanic = mechanicReason(evidence, result.delta)
    if mechanic then return mechanic end
    if result.delta == 0 then return "Both setups score equally." end
    local armor = armorTradeoff(evidence)
    if armor then return armor end
    if result.blockReversal then return BigBiSList.ForeverGearRating:ComparisonConcern(item, result, evidence) end
    local coming = procDamage(item)
    local leaving
    for _, old in ipairs(result.replacements or {}) do leaving = leaving or procDamage(old.facts) end
    local gains, losses = tradeoff(evidence, result.delta)
    if coming and leaving and coming ~= leaving then
        local change = "Trades " .. leaving:match("^%S+") .. " for " .. coming .. "."
        local gain = result.delta > 0 and joinBenefits(gains, 1, 2)
        return gain and gain ~= "" and (gain .. ". " .. change) or change
    end
    if leaving and not coming and (evidence.raw.hit_percent or 0) > 0 and (evidence.raw.crit_percent or 0) > 0 then
        return string.format("Gains %g%% Hit and %g%% Crit. Gives up %s.", evidence.raw.hit_percent, evidence.raw.crit_percent, leaving)
    end
    local gain, loss = gains[1], losses[1]
    if not gain or not loss then
        local changes = gain and gains or losses
        local text = joinBenefits(changes, 1, 3)
        if text and text ~= "" then return (gain and "Gains " or "Gives up ") .. text .. "." end
        return
    end
    local gained, lost = joinBenefits(gains, 1, 3), joinBenefits(losses, 1, 2)
    if not gained or not lost then return end
    -- Explain a close trade in the same units as the item tooltip. Use the
    -- contribution ratio only to choose words, never to decide the winner.
    if result.delta > 0 and #gains > 1 and #gains <= 4 and #losses <= 2
        and gain.points >= -loss.points * 0.8 and gain.points <= -loss.points then
        local rest = joinBenefits(gains, 2, 4)
        if rest then
            local extraLoss = ""
            if losses[2] then
                extraLoss = losses[2].stat == "armor" and (", even with " .. numberText(math.abs(losses[2].amount)) .. " less Armor")
                    or (", even with " .. statAmount(losses[2], false) .. " lost")
            end
            local verb = #gains == 2 and " puts" or " put"
            return statAmount(gain, false) .. " nearly offsets losing " .. statAmount(loss, false)
                .. ". The extra " .. rest .. verb .. " the swap ahead" .. extraLoss .. "."
        end
    end
    if #gains > 3 or #losses > 2 then return "Gains include " .. gained .. ". Losses include " .. lost .. "." end
    if result.delta > 0 then return "Gaining " .. gained .. " outweighs losing " .. lost .. "." end
    return "Losing " .. lost .. " outweighs gaining " .. gained .. "."
end

local function ordinal(rank)
    local last = rank % 10
    local suffix = rank % 100 >= 11 and rank % 100 <= 13 and "th"
        or last == 1 and "st" or last == 2 and "nd" or last == 3 and "rd" or "th"
    return rank .. suffix
end

-- My Gear asks what to do with a physical slot. The Guide rank describes
-- the published pool and can coexist with any personal equip decision.
function Widgets:AssessGearSlot(row, view, owned, context)
    local result = row.gearAction or row.gearSwap
    local category, label = "pending", "More information needed"
    local purpose = result and result.purpose
    if not row.item_id and not row.gearAction then
        view.assessment = "pending"
        return
    end
    local uncertain = not result or result.blocker or result.buildUnavailable or result.conditional
        or result.defenseWarning or next(result.pending or {}) or view.tone == "uncertain"
        or owned.bagsIncomplete or owned.inventoryIncomplete or next(owned.unreadableEquipmentSlots or {})
    if row.disabledReason then return end
    if not context or context.level ~= 60 then
        label, context = "Personal advice unavailable", nil
    elseif row.gearAction and not uncertain then
        local bank = false
        for _, piece in ipairs(result.incoming or {}) do bank = bank or piece.state == "bank" end
        if not bank or owned.bankScanned then
            category, label = bank and "bank" or "bags", bank and "Upgrade in bank" or "Upgrade in bags"
        end
    elseif uncertain then
        if row.gearAction then label = "Possible improvement" end
    elseif not owned.bankScanned then
        label = "Bank not checked"
    elseif result.status == "best_owned" and view.tileAction == "Best owned" then
        category, label = "best", "Best owned"
    end
    if context and not row.gearAction and result and result.delta and result.delta < -0.000001
        and not result.blocker and not result.buildUnavailable and not next(result.pending or {}) then
        local names = {}
        for _, item in ipairs(result.replacements or {}) do
            local location = item.state == "bank" and " · Bank" or item.state == "bag" and " · Bags" or ""
            names[#names+1] = item.name .. location
        end
        if #names > 0 then
            label = "Possible improvement"
            view.ownedChoice = table.concat(names, " + ")
        end
    end
    view.assessment, view.tileAction, view.today, view.action = category, label, label, label
    if category == "pending" then view.tone = "uncertain" end
    if context then
        local id, purposeLabel = BigBiSList.ForeverGearRating:GetEndgamePurpose(context.class, context.spec,
            purpose and purpose.id)
        if purpose and purpose.label and purpose.label ~= purposeLabel then
            purposeLabel = purposeLabel .. " · " .. purpose.label
        end
        view.basis = purposeLabel .. (row.gearAction and " · vs equipped" or " · vs owned")
            .. (category == "pending" and " · Unconfirmed" or " · Estimate")
    end
end

function Widgets:EquippedAdvice(data, view, spec, player)
    local rating, placement = BigBiSList.ForeverGearRating, data.stat_rank
    local swap, action = data.gearSwap, data.gearAction
    view.swap, view.evidence = action or swap, nil
    view.comparisonBasis = action and "equipped" or "owned"
    local today, compact, why = data.disabledReason or (not data.item_id and (data.overlay or "Empty slot"))
    local purposes, qualification, primary = self:PurposeRows(view.swap, view)
    local best, available = {}, false
    for _, purpose in ipairs(purposes) do
        if purpose.verdict == "Best owned" then best[#best + 1] = purpose.purpose:lower() end
        if purpose.verdict ~= "Stats unavailable" and purpose.verdict ~= "Loading" then available = true end
    end
    if action then
        local bank = false
        for _, piece in ipairs(action.incoming or {}) do bank = bank or piece.state == "bank" end
        compact = bank and "Bank upgrade" or "Bag upgrade"
        if action.conditional or action.defenseWarning then compact = "Compare" end
    elseif not data.disabledReason and data.item_id then
        if not swap then
            local state = BigBiSList.UI.statLoadStates and BigBiSList.UI.statLoadStates[data.item_id]
            local loading = placement and placement.status == "loading" and not (state and state.exhausted)
            compact = (not data.gearRated or loading) and "Loading" or "Stats unavailable"
        elseif swap.threatAdvice then compact = "Threat only"
        elseif #best == #purposes then compact = "Best owned"
        elseif #best == 1 then compact = "Best " .. best[1]
        elseif not available then compact = purposes[1].verdict
        else compact = "Compare" end
    end
    today, why = compact or today, qualification
    view.purposeRows = purposes
    view.tone = primary and (primary.uncertain and "uncertain" or primary.tone)
    view.today, view.action, view.tileAction, view.comparisonDetail = today, today, compact, why
    if swap and placement and player and placement.level and player.level ~= placement.level then
        view.personalScope = "Owned comparison at level " .. player.level .. "."
    end
    if placement and placement.rank then
        local scope = rating:ScopeLabel(placement)
        view.strength = scope .. " Guide · " .. (placement.tied and "Tied for " or "") .. ordinal(placement.rank)
        view.compact = "Guide #" .. placement.rank
        if placement.projected or placement.conditional or placement.conditional_tie then
            view.rankNote = placement.projected and "Guide rank estimated from this item's observed stats."
                or "Unverified item effects can change this Guide rank."
        end
    elseif placement then
        view.strength = rating:Label(placement, nil, true)
    end
    return view
end

function Widgets:DecisionReason(item, swap)
    local result = swap and (swap.forecast or swap)
    if not result then return end
    if result.status == "loading" or result.status == "unavailable" then
        if result.blocker and result.blocker.stat then
            return BigBiSList.ForeverGearRating:GuideItemDependency(result, item)
        end
        return result.blocker and result.blocker.name
    end
    local rating = BigBiSList.ForeverGearRating
    local explanation = rating and rating.GetSwapExplanation and displayEvidence(rating, result)
    if result.conditional then
        local concern = rating:ComparisonConcern(item, result, explanation)
        if result.attackUncertainty and explanation and explanation.cap then
            return explanation.cap .. " · " .. concern
        end
        return concern
    end
    if result.status == "empty" then return "fills an empty slot" end
    if result.status == "best_owned" then
        if result.equipSwap then
            local names = {}
            for _, old in ipairs(result.equipSwap.replacements or {}) do names[#names + 1] = old.name end
            return names[1] and ("replaces " .. table.concat(names, " + ")) or "fills an empty slot"
        end
        if item and item.armor_type == "Shield" then return "Best shield you own" end
        return "Best you own for this slot"
    end
    if result.delta == 0 then return "same score" end
    if explanation then
        local reason, short = mechanicReason(explanation, result.delta)
        if reason then return reason, short end
    end
    local previous = result.replacements or {}
    if (result.delta or 0) < 0 and result.weaponSetup and (#previous > 1 or previous[1] and previous[1].facts and
        (previous[1].facts.slot == "Two Hand") ~= (item and item.slot == "Two Hand")) then
        local names = {}
        for _, piece in ipairs(result.weaponSetup) do names[#names + 1] = piece.name end
        return "your setup uses " .. table.concat(names, " + ")
    end
    if (result.delta or 0) < 0 and previous[1] and (previous[1].state == "bank" or previous[1].state == "bag") then
        return previous[1].name .. (previous[1].state == "bank" and " in your bank" or " in your bags")
    end
    if explanation then
        local gains, losses, extra = tradeoff(explanation, result.delta)
        local win, lose = gains[1], losses[1]
        local more = win and swapStatName(win.stat, 2)
        local less = lose and swapStatName(lose.stat, 2)
        local gainText = win and ("+" .. swapStatName(win.stat, 3))
        local lossText = lose and ("-" .. swapStatName(lose.stat, 3))
        if extra then
            if result.delta > 0 then
                more = more .. " and " .. swapStatName(gains[2].stat, 2)
                gainText = gainText .. " +" .. swapStatName(gains[2].stat, 3)
            else
                less = less .. " and " .. swapStatName(losses[2].stat, 2)
                lossText = lossText .. " -" .. swapStatName(losses[2].stat, 3)
            end
        end
        if more and less then return "More " .. more .. ", less " .. less, gainText .. " / " .. lossText end
        if more then return win.amount > 0 and statAmount(win, true) or ("More " .. more), gainText end
        if less then return "Less " .. less, lossText end
    end
    if result.estimatedEffects then return "includes an estimated effect" end
    if (result.delta or 0) < 0 and previous[1] then return previous[1].name .. " is stronger" end
end

function Widgets:SwapAdvice(item, view)
    local swap = view.swap
    local actual = swap and (swap.forecast or swap)
    local verdict = view.today or view.strength
    if view.purposeAdvice then return verdict, view.comparisonDetail end
    if not actual or view.utility then return verdict, view.comparisonDetail end
    local reference = {}
    for _, old in ipairs(actual.replacements or {}) do reference[#reference + 1] = old.name end
    if #reference > 0 then
        local names = table.concat(reference, " + ")
        if actual.conditional then verdict = "Compare with " .. names
        elseif actual.delta and actual.delta < 0 then verdict = "Keep " .. names
        elseif actual.delta == 0 and actual.status ~= "best_owned" then verdict = "Sidegrade to " .. names
        elseif actual.delta and actual.delta > 0 then verdict = (verdict or "Upgrade") .. " over " .. names end
    end
    return verdict, self:SwapDecisionSummary(item, swap) or view.comparisonDetail
end

function Widgets:PurposeExplanationLines(row, rarityColors)
    if row.result.delta == nil and not row.result.comparisonTrace then return {} end
    local lines = self:SwapExplanationLines(row.result, row.comparisonBasis, true, row.baseline, rarityColors)
    local incoming, definition = row.result.incoming, row.result.definition
    if row.comparisonBasis == "equipped" and definition and incoming and #incoming > 1 then
        for _, piece in ipairs(incoming) do
            if piece.slot ~= definition.label then
                lines[#lines + 1] = "With " .. piece.name .. (piece.state == "bank" and " (bank)" or "")
                lines.wrap[#lines] = true
            end
        end
    end
    return lines
end

local function setThresholds(decision, add, keep, reverse)
    local trace = decision.comparisonTrace
    local published = BigBiSListData and BigBiSListData.published_gear
    if not (trace and trace.before and trace.after) or decision.blocker
        or trace.context and next(trace.context.pending or {}) then return end
    -- The trace contains a legal swap. A reviewed set threshold can change
    -- even when its effect has no numeric value in the scoring model.
    local function countPieces(gear, members)
        local count = 0
        for _, piece in pairs(gear) do
            if not piece.facts then return end
            for _, member in ipairs(members) do
                if member == piece.facts.id then count = count + 1; break end
            end
        end
        return count
    end
    local function report(name, thresholds, before, after)
        if before and after and before ~= after then
            if reverse then before, after = after, before end
            local retained, changed
            for _, entry in ipairs(thresholds) do
                local threshold = type(entry) == "table" and entry.pieces or entry
                local old, new = before >= threshold, after >= threshold
                if old ~= new then
                    changed = true
                    add(new, threshold .. "-piece " .. name .. " bonus")
                elseif old then retained = math.max(retained or 0, threshold) end
            end
            if retained and keep and not changed then keep(before, after, retained, name) end
        end
    end
    if published and published.set_bonuses then
        for name, set in pairs(published.set_bonuses) do
            report(name, set.thresholds, countPieces(trace.before, set.members), countPieces(trace.after, set.members))
        end
    end
    -- Scored families can share a display name with an entirely different
    -- guide set. Count the exact effect key on each side of the legal swap.
    local families
    local function collect(gear, side)
        for _, piece in pairs(gear) do
            if not piece.facts then return false end
            local set = piece.facts.effect_set
            if set and set.key and set.name and set.bonuses then
                families = families or {}
                local counts = families[set.key]
                if not counts then
                    counts = {set=set, before=0, after=0}
                    families[set.key] = counts
                end
                counts[side] = counts[side] + 1
            end
        end
        return true
    end
    if collect(trace.before, "before") and collect(trace.after, "after") and families then
        for _, counts in pairs(families) do
            report(counts.set.name, counts.set.bonuses, counts.before, counts.after)
        end
    end
end

function Widgets:AddSetThresholds(detail, decision, reverse, shared)
    -- Guide membership and the exact effect set can describe the same
    -- threshold. Collapse identical wording only within this swap and role.
    local seen
    local function once(text)
        if seen and seen[text] then return end
        seen = seen or {}
        seen[text] = true
        if shared and shared(decision.comparisonTrace, reverse, text) then return end
        detail(text, true)
    end
    setThresholds(decision, function(gained, bonus)
        once((gained and "Gains " or "Loses ") .. bonus)
    end, function(before, after, threshold, name)
        once(before .. " to " .. after .. " pieces · " .. threshold .. "-piece " .. name .. " bonus retained")
    end, reverse)
end

local function appendSetChanges(lines, decision, scored)
    local seen = {}
    local function add(gained, name)
        local text = (gained and "Gains " or "Loses ") .. name
        if not seen[text] then lines[#lines + 1] = text; seen[text] = true end
    end
    for _, change in ipairs(scored or {}) do add(change.gained, change.name) end
    setThresholds(decision, add)
end

function Widgets:SwapExplanationLines(swap, basis, detail, baseline, rarityColors)
    local result = swap and (swap.forecast or swap)
    if not result then return end
    local lines = {wrap = {}}
    local function name(item)
        local link = item.item_link or ""
        local color = rarityColors and (link:match("^(|c%x%x%x%x%x%x%x%x)") or link:match("^(|cnIQ%d+:)"))
        local rendered = color and color .. item.name .. "|r" or item.name
        return rendered .. (item.state == "bank" and " (bank)" or item.state == "bag" and " (bags)" or "")
    end
    local function add(decision, reference, label, baseline)
        if decision.defenseUnconfirmed then return end
        local alternative = reference == "owned" and decision.ownedAlternative
        if decision.status == "equipped" or decision.status == "best_owned" and not alternative then
            if decision.weaponSetup and #decision.weaponSetup > 0 then
                lines[#lines + 1] = "Weapon setup"
                for _, item in ipairs(decision.weaponSetup) do
                    lines[#lines + 1] = name(item)
                    lines.wrap[#lines] = true
                end
            end
            return
        end
        if label then lines[#lines + 1] = label end
        local estimated = decision.conditional
        if alternative then decision = alternative end
        if decision.delta == nil then
            lines[#lines + 1] = "Stats unavailable"
            if detail then appendSetChanges(lines, decision) end
            return
        end
        local trace = decision.comparisonTrace
        if alternative then
            for _, item in ipairs(decision.retained) do
                lines[#lines + 1] = "Keep " .. name(item)
                lines.wrap[#lines] = true
            end
            if #decision.incoming == 1 and #decision.replacements == 1 then
                lines[#lines + 1] = decision.candidate.name .. " replaces " .. name(decision.replacements[1])
                lines.wrap[#lines] = true
            else
                for _, item in ipairs(decision.incoming) do
                    lines[#lines + 1] = "Use " .. name(item)
                    lines.wrap[#lines] = true
                end
                for _, item in ipairs(decision.replacements) do
                    lines[#lines + 1] = "Replaces " .. name(item)
                    lines.wrap[#lines] = true
                end
            end
        else
            lines[#lines + 1] = reference == "selected" and "vs Selected" or reference == "equipped" and "vs Equipped" or "vs Best owned"
            local names = reference == "owned" and decision.ownedSetup or decision.weaponSetup or decision.replacements
            if not names or #names == 0 then names = baseline or {} end
            for _, item in ipairs(names) do
                lines[#lines + 1] = name(item)
                lines.wrap[#lines] = true
            end
            if #names == 0 then lines[#lines + 1] = "Empty slot" end
        end
        lines[#lines + 1] = numberText(decision.delta, true) .. (alternative and estimated and " estimated points" or " points")
        if detail then
            if trace and trace.context and trace.context.referenceScenario.enemy_level_delta == 2 then
                lines[#lines + 1] = "Target 2 levels higher"
            end
            local evidence = displayEvidence(BigBiSList.ForeverGearRating, decision)
            if evidence then
                local function addChange(change)
                    lines[#lines + 1] = evidenceAmount(change)
                        .. (change.scored and (" (" .. numberText(change.points, true) .. " points)") or "")
                    if change.source then lines.wrap[#lines] = true end
                end
                for index, change in ipairs(scoredChanges(evidence)) do
                    if index <= 3 or change.source or change.stat == "hit_percent" or change.stat:find("_hit_percent$", 1) then
                        addChange(change)
                    end
                end
                for _, cap in ipairs(evidence.caps or {}) do lines[#lines + 1] = cap end
                appendSetChanges(lines, decision, evidence.sets)
                if evidence.mechanic and evidence.mechanic.kind == "effect" then
                    for _, change in ipairs(evidence.mechanic.changes) do
                        lines[#lines + 1] = (change.gained and "Gains " or "Loses ") .. change.name
                    end
                end
                if evidence.unknown and evidence.unknown[1] then
                    lines[#lines + 1] = "Unmodeled effect"
                end
            else appendSetChanges(lines, decision) end
        end
    end
    local function addComparison(decision, label, baseline)
        local reference = basis == true and "selected" or basis or comparisonBasis(decision)
        add(decision, reference, label, baseline)
    end
    if result.purposes and #result.purposes > 0 then
        for _, purpose in ipairs(result.purposes) do
            addComparison(purpose.result, purpose.label, purpose.baseline)
        end
    else addComparison(result, nil, baseline) end
    return lines
end

function Widgets:AddGearAdviceLines(tooltip, service, view, spec, summary)
    if BigBiSList.isForever and view.swap then
        if spec then tooltip:AddLine(spec, 0.93, 0.93, 0.96, false) end
        self:AddPurposeRows(tooltip, view.swap, view)
        return
    end
    local verdict = self:GearAdviceText(view)
    for _, line in ipairs(service:LevelingPresentationLines(view, true)) do
        local r, g, b = 0.83, 0.85, 0.88
        if line == verdict then
            r, g, b = self:RecommendationColor(view)
            if spec then line = spec .. " — " .. line end
        elseif line == view.strength then
            if view.grade and view.grade > 0 then r, g, b = self:GetRankColor(view.grade)
            else r, g, b = 0.93, 0.93, 0.96 end
        end
        if not summary or line ~= view.evidence then tooltip:AddLine(line, r, g, b, true) end
    end
end

local function appendScript(frame, event, callback)
    if frame.HookScript then
        frame:HookScript(event, callback)
    else
        local previous = frame.GetScript and frame:GetScript(event)
        frame:SetScript(event, function(self, ...)
            if previous then previous(self, ...) end
            callback(self, ...)
        end)
    end
end

local function hideOwnedTooltip(frame)
    if GameTooltip and (not GameTooltip.IsOwned or GameTooltip:IsOwned(frame)) then
        GameTooltip:Hide()
    end
end

function Widgets:HideTooltipFor(frame)
    if not GameTooltip or not GameTooltip.GetOwner or GameTooltip.IsVisible and not GameTooltip:IsVisible() then return end
    local readable, owner = pcall(GameTooltip.GetOwner, GameTooltip)
    while readable and (not BigBiSList.IsReadableValue or BigBiSList.IsReadableValue(owner)) and owner do
        if owner == frame then GameTooltip:Hide(); return end
        if not owner.GetParent then return end
        readable, owner = pcall(owner.GetParent, owner)
    end
end

function Widgets:BindTooltip(frame, callback)
    frame.__bigBisTooltip = callback
    if frame.__bigBisTooltipBound then return end
    frame.__bigBisTooltipBound = true
    appendScript(frame, "OnEnter", function(self)
        self.__bigBisTooltipGeneration = (self.__bigBisTooltipGeneration or 0) + 1
        if self.SetHovered then self:SetHovered(true) end
        Widgets:ShowBoundTooltip(self)
    end)
    appendScript(frame, "OnLeave", function(self)
        self.__bigBisTooltipGeneration = (self.__bigBisTooltipGeneration or 0) + 1
        if self.SetHovered then self:SetHovered(false) end
        hideOwnedTooltip(self)
    end)
    appendScript(frame, "OnHide", function(self)
        self.__bigBisTooltipGeneration = (self.__bigBisTooltipGeneration or 0) + 1
        if self.SetHovered then self:SetHovered(false) end
        hideOwnedTooltip(self)
    end)
end

function Widgets:ShowBoundTooltip(owner)
    local content = owner.__bigBisTooltip
    if not content or not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local text = content
    if type(content) == "function" then text = content(owner, GameTooltip) end
    if type(text) == "string" then GameTooltip:AddLine(text, 0.90, 0.90, 0.92, true) end
    GameTooltip:Show()
end

local dropdownCounter = 0
local DROPDOWN_LIST_BASE_LEVEL = 1000

local function resolveDropdownOwner(owner)
    if type(owner) == "string" and _G then
        return _G[owner]
    end
    return owner
end

local function isBigBisDropdownOwner(owner)
    owner = resolveDropdownOwner(owner)
    return type(owner) == "table" and owner.__bigBisListDropdown == true
end

local function restoreDropdownList(listFrame)
    local state = listFrame and listFrame.__bigBisListDropdownState
    if not state then
        return
    end
    if state.strata and listFrame.SetFrameStrata then
        listFrame:SetFrameStrata(state.strata)
    end
    if state.level and listFrame.SetFrameLevel then
        listFrame:SetFrameLevel(state.level)
    end
    if state.mouseEnabled ~= nil and listFrame.EnableMouse then
        listFrame:EnableMouse(state.mouseEnabled)
    end
    listFrame.__bigBisListDropdownState = nil
end

local function prepareDropdownList(listFrame, listIndex, explicitOwner)
    if not listFrame then
        return
    end

    if listFrame.IsShown and not listFrame:IsShown() then
        restoreDropdownList(listFrame)
        return
    end

    local requestedOwner = resolveDropdownOwner(explicitOwner)
    local actualOwner = resolveDropdownOwner(listFrame.dropdown or (_G and _G.UIDROPDOWNMENU_OPEN_MENU))
    if requestedOwner and actualOwner and requestedOwner ~= actualOwner then
        restoreDropdownList(listFrame)
        return
    end
    local owner = actualOwner or requestedOwner
    if not isBigBisDropdownOwner(owner) then
        restoreDropdownList(listFrame)
        return
    end

    if not listFrame.__bigBisListDropdownState then
        local mouseEnabled
        if listFrame.IsMouseEnabled then
            mouseEnabled = listFrame:IsMouseEnabled()
        end
        listFrame.__bigBisListDropdownState = {
            strata = listFrame.GetFrameStrata and listFrame:GetFrameStrata() or nil,
            level = listFrame.GetFrameLevel and listFrame:GetFrameLevel() or nil,
            mouseEnabled = mouseEnabled,
        }
    end

    if listFrame.SetFrameStrata then
        listFrame:SetFrameStrata("FULLSCREEN_DIALOG")
    end
    local previousLevel = listFrame.GetFrameLevel and listFrame:GetFrameLevel() or 0
    if listFrame.SetFrameLevel then
        listFrame:SetFrameLevel(math.max(previousLevel or 0, DROPDOWN_LIST_BASE_LEVEL + (listIndex or 1)))
    end
    if listFrame.EnableMouse then
        listFrame:EnableMouse(true)
    end
end

local function installDropdownListHook(listFrame, listIndex)
    if not listFrame then
        return
    end
    if not listFrame.__bigBisListDropdownListHooked and listFrame.HookScript then
        listFrame.__bigBisListDropdownListHooked = true
        listFrame:HookScript("OnShow", function(shownList)
            prepareDropdownList(shownList, listIndex)
        end)
        listFrame:HookScript("OnHide", function(hiddenList)
            restoreDropdownList(hiddenList)
        end)
    end
end

local function prepareDropdownLists(owner)
    local maxLevels = tonumber(UIDROPDOWNMENU_MAXLEVELS) or 2
    maxLevels = math.max(2, maxLevels)
    for listIndex = 1, maxLevels do
        local listFrame = _G and _G["DropDownList" .. listIndex]
        installDropdownListHook(listFrame, listIndex)
        if owner then
            prepareDropdownList(listFrame, listIndex, owner)
        end
    end
end

local function restoreDropdownLists()
    local maxLevels = math.max(2, tonumber(UIDROPDOWNMENU_MAXLEVELS) or 2)
    for listIndex = 1, maxLevels do
        restoreDropdownList(_G and _G["DropDownList" .. listIndex])
    end
end

function Widgets:CloseDropdownMenus()
    if type(CloseDropDownMenus) == "function" then
        CloseDropDownMenus()
        restoreDropdownLists()
        return true
    end

    local closed = false
    local maxLevels = math.max(2, tonumber(UIDROPDOWNMENU_MAXLEVELS) or 2)
    for listIndex = 1, maxLevels do
        local listFrame = _G and _G["DropDownList" .. listIndex]
        if listFrame and listFrame.Hide then
            listFrame:Hide()
            closed = true
        end
    end
    restoreDropdownLists()
    return closed
end

local function setBackdrop(frame, bg, border)
    if frame.nativePanel or not frame.SetBackdrop then
        return
    end

    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })

    bg = bg or { 0.04, 0.04, 0.05, 0.94 }
    border = border or { 0.22, 0.22, 0.24, 1 }
    frame:SetBackdropColor(bg[1], bg[2], bg[3], frame.__bigBisStatusBadge and math.min(bg[4] or 1, 0.20) or bg[4])
    frame:SetBackdropBorderColor(border[1], border[2], border[3], frame.__bigBisStatusBadge and 0 or border[4])
end

function Widgets:CreatePanel(name, parent, bg, border, nativeTemplate)
    if BigBiSList.isForever and nativeTemplate then
        local ok, native = pcall(CreateFrame, "Frame", name, parent, nativeTemplate)
        if ok and native then native.nativePanel = true; return native end
    end
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local frame = CreateFrame("Frame", name, parent, template)
    setBackdrop(frame, bg, border)
    return frame
end

function Widgets:SetBackdrop(frame, bg, border)
    setBackdrop(frame, bg, border)
end

function Widgets:CreateLabel(parent, text, template)
    local label = parent:CreateFontString(nil, "OVERLAY", template or "GameFontNormalSmall")
    label:SetText(text or "")
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    return label
end

function Widgets:CreateCheckbox(parent, text, width, onChange)
    local button = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    button:SetSize(width or 220, 28)
    for _, getter in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetCheckedTexture" }) do
        local texture = button[getter] and button[getter](button)
        if texture then
            texture:ClearAllPoints()
            texture:SetPoint("LEFT", button, "LEFT", 0, 0)
            texture:SetSize(28, 28)
        end
    end
    button.label = self:CreateLabel(button, text)
    button.label:SetPoint("LEFT", button, "LEFT", 30, 0)
    button.label:SetPoint("RIGHT", button, "RIGHT", -2, 0)
    button:SetScript("OnClick", function(control)
        if onChange then onChange(control:GetChecked() == true or control:GetChecked() == 1) end
    end)
    return button
end

function Widgets:CreateWrappedLabel(parent, text, template)
    local label = parent:CreateFontString(nil, "OVERLAY", template or "GameFontNormalSmall")
    label:SetText(text or "")
    label:SetJustifyH("LEFT")
    label:SetWordWrap(true)
    return label
end

function Widgets:MeasureTextHeight(label, minimum)
    local height = minimum or 0
    if label and label.GetStringHeight then
        height = math.max(height, label:GetStringHeight() or 0)
    end
    return height
end

local function textTokens(text)
    local tokens, position = {}, 1
    while position <= #text do
        local byte = string.byte(text, position)
        local token
        if byte == 124 then -- WoW text escapes begin with a pipe.
            token = string.match(text, "^|c%x%x%x%x%x%x%x%x", position)
                or string.match(text, "^|H.-|h.-|h", position)
                or string.match(text, "^|T.-|t", position)
                or string.match(text, "^|r", position)
                or string.match(text, "^||", position)
        end
        if not token then
            local length = byte >= 240 and 4 or (byte >= 224 and 3 or (byte >= 192 and 2 or 1))
            token = string.sub(text, position, position + length - 1)
        end
        tokens[#tokens + 1] = token
        position = position + #token
    end
    return tokens
end

function Widgets:SetCellText(label, text, maxLines, lineHeight, width, measurements)
    text = tostring(text or "")
    maxLines = math.max(1, math.floor(tonumber(maxLines) or 2))
    lineHeight = math.max(1, tonumber(lineHeight) or 14)
    if width then label:SetWidth(math.max(1, width)) end
    label:SetWordWrap(maxLines > 1)
    if label.SetJustifyV then label:SetJustifyV("MIDDLE") end
    if label.SetNonSpaceWrap then label:SetNonSpaceWrap(maxLines > 1) end
    local font, fontHeight, flags
    if label.GetFont then
        font, fontHeight, flags = label:GetFont()
        lineHeight = math.max(lineHeight, tonumber(fontHeight) or 0)
    end
    -- Guide picks and first-draw names have fixed bounds. Clip the font string
    -- without measuring every word before the row can appear.
    if label.guideBounds then
        label:SetHeight(maxLines * lineHeight)
        label:SetText(text)
        label.fullText, label.displayedText, label.isTruncated = text, text, false
        label.maxLines, label.lineHeight = maxLines, lineHeight
        return text, false
    end
    local key = measurements and width and font and fontHeight and
        table.concat({font, fontHeight, flags or "", width, maxLines, lineHeight}, "\031")
    local metric = key and measurements[key]
    local fitted = metric and metric.text[text]
    if fitted then
        label:SetHeight(metric.height)
        label:SetText(fitted.displayed)
        label.fullText, label.displayedText, label.isTruncated = text, fitted.displayed, fitted.truncated
        label.maxLines, label.lineHeight = maxLines, metric.lineHeight
        return fitted.displayed, fitted.truncated
    end

    label:SetHeight(0)
    if metric then
        lineHeight = metric.lineHeight
    else
        -- Font templates and UI scales can have leading beyond their nominal size.
        label:SetText("Ag")
        if label.GetStringHeight then lineHeight = math.max(lineHeight, label:GetStringHeight() or 0) end
        if key then
            metric = {lineHeight = lineHeight, height = maxLines * lineHeight, text = {}}
            measurements[key] = metric
        end
    end
    local availableHeight = maxLines * lineHeight
    local function fits(value)
        label:SetText(value)
        if maxLines == 1 and label.GetStringWidth then
            -- Staged list labels have an explicit single-anchor width.
            -- Reuse it for each fit instead of resolving the parent layout.
            local available = measurements and width and math.max(1, width) or label:GetWidth()
            return label:GetStringWidth() <= available + 0.1
        end
        return not label.GetStringHeight or (label:GetStringHeight() or 0) <= availableHeight + 0.1
    end
    local displayed, truncated = text, not fits(text)
    if truncated then
        local tokens = textTokens(text)
        local low, high, best = 0, #tokens, "..."
        local resetColor = string.find(text, "|c", 1, true) and "|r" or ""
        while low <= high do
            local middle = math.floor((low + high) / 2)
            local prefix = string.gsub(table.concat(tokens, "", 1, middle), "%s+$", "")
            local candidate = prefix .. "..." .. resetColor
            if fits(candidate) then
                best = candidate
                low = middle + 1
            else
                high = middle - 1
            end
        end
        displayed = best
        label:SetText(displayed)
    end
    label:SetHeight(availableHeight)
    if metric then metric.text[text] = {displayed = displayed, truncated = truncated} end
    label.fullText = text
    label.displayedText = displayed
    label.isTruncated = truncated
    label.maxLines = maxLines
    label.lineHeight = lineHeight
    return displayed, truncated
end

local QUALITY_COLORS = {
    [0] = { 0x9d, 0x9d, 0x9d }, { 0xff, 0xff, 0xff }, { 0x1e, 0xff, 0x00 },
    { 0x00, 0x70, 0xdd }, { 0xa3, 0x35, 0xee }, { 0xff, 0x80, 0x00 },
}

local function staticItemNumber(getter, item)
    if type(getter) ~= "function" then return end
    local ok, value = pcall(getter, item)
    if ok and BigBiSList.IsReadableValue(value) and type(value) == "number" then return value end
end

function Widgets:GetStaticItemAppearance(item, needsQuality)
    if not C_Item then return end
    local texture = staticItemNumber(C_Item.GetItemIconByID, item)
    local quality = needsQuality and staticItemNumber(C_Item.GetItemQualityByID, item)
    return texture, quality
end

function Widgets:GetRankColor(quality)
    local getColor = GetItemQualityColor or (C_Item and C_Item.GetItemQualityColor)
    local r, g, b
    if getColor then r, g, b = getColor(quality) end
    if r then return r, g, b end
    local fallback = QUALITY_COLORS[quality]
    return fallback[1] / 255, fallback[2] / 255, fallback[3] / 255
end

function Widgets:SetEquippedBiS(frame, active)
    local highlight = frame.bisHighlight
    if not highlight then
        if not active then return end
        local color = self.Theme.bisRank
        local fill = frame:CreateTexture(nil, "ARTWORK", nil, -2)
        fill:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -2)
        fill:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
        fill:SetColorTexture(color[1], color[2], color[3], 0.12)
        highlight = { fill }
        for _, side in ipairs({ "TOP", "BOTTOM" }) do
            local y = side == "TOP" and -2 or 2
            local edge = frame:CreateTexture(nil, "OVERLAY")
            edge:SetPoint(side .. "LEFT", frame, side .. "LEFT", 2, y)
            edge:SetPoint(side .. "RIGHT", frame, side .. "RIGHT", -2, y)
            edge:SetHeight(1)
            edge:SetColorTexture(unpack(color))
            highlight[#highlight + 1] = edge
        end
        for _, side in ipairs({ "LEFT", "RIGHT" }) do
            local x = side == "LEFT" and 2 or -2
            local edge = frame:CreateTexture(nil, "OVERLAY")
            edge:SetPoint("TOP" .. side, frame, "TOP" .. side, x, -2)
            edge:SetPoint("BOTTOM" .. side, frame, "BOTTOM" .. side, x, 2)
            edge:SetWidth(1)
            edge:SetColorTexture(unpack(color))
            highlight[#highlight + 1] = edge
        end
        frame.bisHighlight = highlight
    end
    for _, texture in ipairs(highlight) do texture:SetShown(active == true) end
end

function Widgets:CreateStatusBadge(parent, text, width, height, bg, border)
    local badge = self:CreatePanel(nil, parent, bg, border)
    badge.__bigBisStatusBadge = true
    setBackdrop(badge, bg, border)
    badge:SetSize(width or 78, height or 18)

    local label = badge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", badge, "LEFT", 4, 0)
    label:SetPoint("RIGHT", badge, "RIGHT", -4, 0)
    label:SetJustifyH("CENTER")
    label:SetWordWrap(false)
    label:SetText(text or "")
    badge.label = label

    function badge:SetIcon(key)
        if not self.icon then
            self.icon = self:CreateTexture(nil, "ARTWORK")
            self.icon:SetSize(14, 14)
            self.icon:SetPoint("LEFT", self, "LEFT", 3, 0)
        end
        label:ClearAllPoints()
        label:SetPoint("LEFT", self, "LEFT", key and 21 or 4, 0)
        label:SetPoint("RIGHT", self, "RIGHT", -4, 0)
        if key then
            Widgets:SetIcon(self.icon, key)
            self.icon:Show()
            label:SetJustifyH("LEFT")
        else
            self.icon:Hide()
            label:SetJustifyH("CENTER")
        end
    end
    function badge:SetTone(background, foreground)
        setBackdrop(self, background, foreground)
        if foreground then
            self.label:SetTextColor(foreground[1], foreground[2], foreground[3], 1)
            if self.icon then self.icon:SetVertexColor(foreground[1], foreground[2], foreground[3], 1) end
        end
    end

    return badge
end

local function paintButton(button)
    local theme = Widgets.Theme
    local disabled = button.disabled
    local selected = button.selected and not button.selectionUnderline
    local background = disabled and theme.surface or (button.pressed and theme.pressed
        or (selected and theme.selected or (button.hovered and theme.hover or theme.control)))
    local border = (selected or button.focused) and theme.accent or theme.border
    if button.phaseTint then
        -- Native panel art and fallback both use this one inset highlight.
        button.phaseTint:SetShown(not disabled and button.hovered == true and not button.pressed)
        if not disabled and not button.pressed then background = theme.control end
        border = theme.border
    elseif button.hovered and not selected and not button.focused then border = theme.muted end
    if disabled then border = theme.border end
    if button.subtle then
        local active = not disabled and (button.hovered or button.pressed)
        button.tint:SetColorTexture(1, .66, .21, active and (button.pressed and .23 or .13) or 0)
        if not button.ownsLabelColor then
            local inactive = button.toggleMark and theme.muted or theme.disabled
            button.label:SetTextColor(unpack(disabled and inactive or active and theme.text or theme.accent))
        end
    elseif button.segmentEdges then
        setBackdrop(button, background, { 0, 0, 0, 0 })
        for side, edge in pairs(button.segmentEdges) do
            edge:SetColorTexture(border[1], border[2], border[3], border[4])
            edge:SetShown(selected or button.focused or side == "top" or side == "bottom"
                or (side == "left" and button.segmentFirst) or (side == "right" and button.segmentLast))
        end
        if button.segmentDivider then button.segmentDivider:SetShown(not selected and not button.focused) end
    else
        setBackdrop(button, background, border)
    end
    local foreground = disabled and theme.disabled or (selected and theme.accent or theme.text)
    if button.label and not button.ownsLabelColor and not button.subtle then button.label:SetTextColor(unpack(foreground)) end
    if button.icon then button.icon:SetVertexColor(foreground[1], foreground[2], foreground[3], foreground[4]) end
    if button.focusRing then
        if button.focused and not disabled then button.focusRing:Show() else button.focusRing:Hide() end
    end
    if button.selectionUnderline then button.selectionUnderline:SetShown(button.selected == true) end
    if button.toggleMark then
        button.toggleMark:SetTexture(button.pressed and "Interface\\Buttons\\UI-CheckBox-Down"
            or "Interface\\Buttons\\UI-CheckBox-Up")
        button.toggleMark:SetAlpha(disabled and .65 or 1)
        button.toggleCheck:SetShown(button.toggleMark:IsShown() and button.selected == true)
        button.toggleCheck:SetTexture(disabled and "Interface\\Buttons\\UI-CheckBox-Check-Disabled"
            or "Interface\\Buttons\\UI-CheckBox-Check")
    end
end

-- Keep one keyboard and mouse target. Use the same art as UICheckButtonTemplate.
function Widgets:StyleListToggle(button)
    local mark = button:CreateTexture(nil, "ARTWORK")
    mark:SetSize(20, 20)
    mark:SetPoint("LEFT", button, "LEFT", -1, 0)
    button.toggleMark = mark
    button.toggleCheck = button:CreateTexture(nil, "OVERLAY")
    button.toggleCheck:SetAllPoints(mark)
    button.label:SetPoint("LEFT", button, "LEFT", 18, 0)
    self:UseSelectionUnderline(button)
end

function Widgets:StylePhaseButton(button)
    if button.GetHighlightTexture then
        local highlight = button:GetHighlightTexture()
        if highlight and highlight.SetAlpha then highlight:SetAlpha(0) end
    end
    local tint = button:CreateTexture(nil, "ARTWORK", nil, 2)
    tint:SetPoint("TOPLEFT", button, "TOPLEFT", 3, -3)
    tint:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -3, 3)
    tint:SetColorTexture(1, .56, .14, .23)
    button.phaseTint = tint
    button.focusRing:ClearAllPoints()
    button.focusRing:SetPoint("TOPLEFT", button, "TOPLEFT", 5, -3)
    button.focusRing:SetPoint("TOPRIGHT", button, "TOPRIGHT", -5, -3)
    paintButton(button)
end

function Widgets:CreateSelectionUnderline(button)
    local underline = button:CreateTexture(nil, "OVERLAY")
    underline:SetColorTexture(0.88, 0.72, 0.24, 1)
    underline:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 8, 0)
    underline:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -8, 0)
    underline:SetHeight(2)
    underline:Hide()
    return underline
end

function Widgets:UseSelectionUnderline(button)
    button.selectionUnderline = self:CreateSelectionUnderline(button)
    if button.nativePanel and GameFontHighlight and button.SetNormalFontObject then
        button:SetNormalFontObject(GameFontHighlight)
    end
    paintButton(button)
end

function Widgets:CreateTextButton(parent, text, width, height, onClick, subtle)
    local button
    if BigBiSList.isForever and subtle then
        -- Secondary in-panel actions keep the native hit area and focus cue.
        button = CreateFrame("Button", nil, parent)
        button.subtle = true
        button.tint = button:CreateTexture(nil, "BACKGROUND")
        button.tint:SetAllPoints(button)
    elseif BigBiSList.isForever then
        local ok, native = pcall(CreateFrame, "Button", nil, parent, "UIPanelButtonTemplate")
        if ok and native then button = native; button.nativePanel = true end
    end
    button = button or CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    button:SetSize(width or 80, height or 24)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp")

    local label = button.GetFontString and button:GetFontString() or button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:ClearAllPoints()
    label:SetPoint("LEFT", button, "LEFT", 6, 0)
    label:SetPoint("RIGHT", button, "RIGHT", -6, 0)
    label:SetJustifyH("CENTER")
    label:SetWordWrap(false)
    label:SetText(text or "")
    button.label = label
    button.focusRing = button:CreateTexture(nil, "OVERLAY")
    button.focusRing:SetColorTexture(0.96, 0.90, 0.68, 1)
    button.focusRing:SetHeight(2)
    button.focusRing:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 3, 3)
    button.focusRing:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -3, 3)
    button.focusRing:Hide()

    local nativeSetEnabled = button.SetEnabled
    function button:SetEnabled(enabled)
        self.disabled = not enabled
        if self.disabled then
            self.pressed = false
            if self.phaseTint or self.toggleMark then self.focused, self.hovered = false, false end
        end
        if nativeSetEnabled then nativeSetEnabled(self, not self.disabled) end
        paintButton(self)
    end
    function button:SetSelected(selected)
        self.selected = selected and true or false
        paintButton(self)
    end
    function button:SetHovered(hovered)
        self.hovered = hovered and true or false
        if not self.hovered then self.pressed = false end
        paintButton(self)
    end
    function button:SetFocused(focused)
        self.focused = focused and true or false
        paintButton(self)
    end
    appendScript(button, "OnEnter", function(self)
        self:SetHovered(true)
    end)
    appendScript(button, "OnLeave", function(self)
        self:SetHovered(false)
    end)
    appendScript(button, "OnMouseDown", function(self, buttonName)
        self.pressed = buttonName == "LeftButton" and not self.disabled
        paintButton(self)
    end)
    appendScript(button, "OnMouseUp", function(self)
        self.pressed = false
        paintButton(self)
    end)
    button:SetScript("OnClick", function(self, buttonName)
        if not self.disabled and buttonName == "LeftButton" and onClick then onClick(self, buttonName) end
    end)
    appendScript(button, "OnDisable", function(self)
        self.disabled, self.pressed = true, false
        paintButton(self)
    end)
    appendScript(button, "OnEnable", function(self)
        self.disabled = false
        paintButton(self)
    end)
    function button:ResetFeedback()
        self.hovered, self.pressed, self.focused = false, false, false
        paintButton(self)
    end
    appendScript(button, "OnHide", button.ResetFeedback)
    paintButton(button)
    return button
end

function Widgets:CreateSegmentedControl(parent, options, onSelect)
    local control = CreateFrame("Frame", nil, parent)
    control:SetHeight(40) -- 28px target, 2px gap, and a reserved 10px caption.
    local measurement = control:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    measurement:Hide()
    control.buttons = {}
    control.buttonsByValue = {}
    for index, option in ipairs(options or {}) do
        local value = option.value
        local button = self:CreateTextButton(control, option.text, option.width, 28, function()
            if onSelect then onSelect(value) end
        end)
        button.value, button.minimumWidth = value, option.width or 28
        if BigBiSList.isForever then self:UseSelectionUnderline(button) end
        button.segmentFirst, button.segmentLast = index == 1, index == #options
        button.label:ClearAllPoints()
        button.label:SetPoint("TOPLEFT", button, "TOPLEFT", 8, 0)
        button.label:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -8, 0)
        button.label:SetJustifyV("MIDDLE")
        button.segmentEdges = {}
        for _, side in ipairs({ "top", "bottom", "left", "right" }) do
            local edge = button:CreateTexture(nil, "OVERLAY")
            if side == "top" or side == "bottom" then
                local point = side == "top" and "TOP" or "BOTTOM"
                edge:SetPoint(point .. "LEFT", button, point .. "LEFT", 0, 0)
                edge:SetPoint(point .. "RIGHT", button, point .. "RIGHT", 0, 0)
                edge:SetHeight(1)
            else
                local point = side == "left" and "LEFT" or "RIGHT"
                edge:SetPoint("TOP" .. point, button, "TOP" .. point, 0, 0)
                edge:SetPoint("BOTTOM" .. point, button, "BOTTOM" .. point, 0, 0)
                edge:SetWidth(1)
            end
            button.segmentEdges[side] = edge
        end
        if index > 1 then
            button.segmentDivider = button:CreateTexture(nil, "ARTWORK")
            button.segmentDivider:SetPoint("LEFT", button, "LEFT", 0, 0)
            button.segmentDivider:SetSize(1, 16)
            button.segmentDivider:SetColorTexture(unpack(self.Theme.border))
        end
        local caption = control:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        local font, _, flags = caption:GetFont()
        if font then caption:SetFont(font, 10, flags) end
        caption:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -2)
        caption:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 0, -2)
        caption:SetHeight(10)
        caption:SetJustifyH("CENTER")
        caption:SetJustifyV("MIDDLE")
        caption:SetWordWrap(false)
        caption:SetTextColor(0.48, 0.70, 0.96, 1)
        caption:Hide()
        button.caption = caption
        if option.tooltip then self:BindTooltip(button, option.tooltip) end
        control.buttons[index], control.buttonsByValue[value] = button, button
        paintButton(button)
    end
    function control:Layout()
        local x = 0
        for _, button in ipairs(self.buttons) do
            local font, size, flags = button.label:GetFont()
            if font then measurement:SetFont(font, size, flags) end
            measurement:SetText(button.label:GetText() or "")
            local textWidth = measurement:GetStringWidth() or 0
            local width = math.max(28, button.minimumWidth, math.ceil(textWidth) + 16)
            if button:GetWidth() ~= width then button:SetWidth(width) end
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", self, "TOPLEFT", x, 0)
            x = x + width
        end
        if self:GetWidth() ~= x then self:SetWidth(x) end
        return x
    end
    function control:SetSelectedValue(value)
        for _, button in ipairs(self.buttons) do button:SetSelected(button.value == value) end
    end
    function control:SetCaption(value, text)
        local button = self.buttonsByValue[value]
        if button then
            button.caption:SetText(text or "")
            button.caption:SetShown(text ~= nil and text ~= "")
        end
    end
    control:Layout()
    return control
end

function Widgets:CreateUtilityButton(parent, iconKey, size, onClick, tooltip, subtle)
    size = math.max(28, tonumber(size) or 28)
    local button = self:CreateTextButton(parent, "", size, size, onClick, subtle)
    button.label:Hide()
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(20, 20)
    button.icon:SetPoint("CENTER", button, "CENTER", 0, 0)
    function button:SetIcon(key)
        Widgets:SetIcon(self.icon, key)
        paintButton(self)
    end
    button:SetIcon(iconKey)
    self:BindTooltip(button, tooltip)
    return button
end

function Widgets:CreateIconButton(parent, size, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(size or 28, size or 28)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    button.icon = icon

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    border:SetBlendMode("ADD")
    border:SetPoint("CENTER")
    border:SetSize((size or 28) * 1.8, (size or 28) * 1.8)
    border:SetVertexColor(0.8, 0.8, 0.8, 0.35)
    border:Hide()
    button.border = border

    function button:SetHovered(hovered)
        self.hovered = hovered and true or false
        if self.hovered then self.border:Show() else self.border:Hide() end
    end
    button:SetScript("OnEnter", function(self)
        self:SetHovered(true)
    end)
    button:SetScript("OnLeave", function(self)
        self:SetHovered(false)
        hideOwnedTooltip(self)
    end)
    button:SetScript("OnHide", function(self)
        self:SetHovered(false)
        hideOwnedTooltip(self)
    end)
    button:SetScript("OnSizeChanged", function(self, width, height)
        self.border:SetSize((width or 28) * 1.8, (height or width or 28) * 1.8)
    end)
    button:SetScript("OnClick", function(self, buttonName)
        if onClick then
            onClick(self, buttonName)
        end
    end)

    return button
end

function Widgets:CreateDropdown(name, parent, width, getText, getItems, onSelect)
    dropdownCounter = dropdownCounter + 1
    local dropdownName = name or ("BigBiSListDropdown" .. dropdownCounter)
    local frame = CreateFrame("Frame", dropdownName, parent, "UIDropDownMenuTemplate")
    frame.__bigBisListDropdown = true
    UIDropDownMenu_SetWidth(frame, width or 120)

    local function refresh()
        local list = _G and _G.DropDownList1
        if frame.hasMultiSelect and list and list.dropdown == frame and list:IsShown() and UIDropDownMenu_Refresh then
            UIDropDownMenu_Refresh(frame, false, 1)
        end
        UIDropDownMenu_SetText(frame, getText and getText() or "Select")
    end

    -- The template calls the initializer at registration, before any menu is open.
    local installing = true
    UIDropDownMenu_Initialize(frame, function(_, level)
        if installing then return end
        local items = getItems and getItems() or {}
        frame.hasMultiSelect = false
        for _, item in ipairs(items) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = item.text
            info.value = item.value
            info.checked = item.isChecked or item.checked
            info.isNotRadio = item.isNotRadio
            info.keepShownOnClick = item.keepShownOnClick
            if item.keepShownOnClick then frame.hasMultiSelect = true end
            if item.isChecked then
                info.ignoreAsMenuSelection = true
            end
            info.notCheckable = item.notCheckable
            info.disabled = item.disabled
            info.func = function()
                if onSelect then
                    onSelect(item.value, item)
                end
                refresh()
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)
    installing = false

    prepareDropdownLists()

    local nativeButton = _G and _G[dropdownName .. "Button"]
    local clickCover = CreateFrame("Button", nil, frame)
    clickCover:SetAllPoints(frame)
    clickCover:EnableMouse(true)
    clickCover:RegisterForClicks("LeftButtonUp")
    -- Keep native outside-click dismissal from closing the menu before OnClick.
    function clickCover:HandlesGlobalMouseEvent(buttonName, event)
        return event == "GLOBAL_MOUSE_DOWN" and buttonName == "LeftButton"
    end
    if clickCover.SetFrameLevel then
        local nativeLevel = nativeButton and nativeButton.GetFrameLevel and nativeButton:GetFrameLevel() or 0
        local frameLevel = frame.GetFrameLevel and frame:GetFrameLevel() or 0
        clickCover:SetFrameLevel(math.max(nativeLevel or 0, frameLevel or 0) + 1)
    end
    clickCover:SetScript("OnClick", function()
        if nativeButton and nativeButton.IsEnabled and not nativeButton:IsEnabled() then
            return
        end

        if type(ToggleDropDownMenu) == "function" then
            ToggleDropDownMenu(1, nil, frame)
        elseif nativeButton and nativeButton.Click then
            nativeButton:Click()
        end

        prepareDropdownLists(frame)
        if C_Timer and C_Timer.After then
            C_Timer.After(0, function()
                prepareDropdownLists(frame)
            end)
        end
    end)

    frame.nativeButton = nativeButton
    frame.clickCover = clickCover
    function frame:RefreshOpenMenu()
        local list = _G and _G.DropDownList1
        if _G and _G.UIDROPDOWNMENU_OPEN_MENU == self and list and list:IsShown() and ToggleDropDownMenu then
            if self.hasMultiSelect then refresh(); return end
            ToggleDropDownMenu(1, nil, self)
            ToggleDropDownMenu(1, nil, self)
            prepareDropdownLists(self)
        end
    end

    frame.Refresh = refresh
    refresh()
    return frame
end

function Widgets:CreateScrollFrame(name, parent)
    local scroll = CreateFrame("ScrollFrame", name, parent, "UIPanelScrollFrameTemplate")
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    scroll.child = child

    scroll:SetScript("OnSizeChanged", function(self, width)
        child:SetWidth(width)
    end)

    return scroll, child
end

-- Opt-in for overlays whose chrome should disappear when all content fits.
-- Main list scroll frames keep their normal native scrollbar behavior.
function Widgets:UpdateScrollOverflow(scroll, contentHeight, viewportHeight)
    if not scroll then return false, 0 end
    local child = scroll.child or (scroll.GetScrollChild and scroll:GetScrollChild())
    contentHeight = tonumber(contentHeight) or (child and child.GetHeight and child:GetHeight()) or 0
    viewportHeight = tonumber(viewportHeight) or (scroll.GetHeight and scroll:GetHeight()) or 0
    local maximum = math.max(0, contentHeight - viewportHeight)
    local overflowing = maximum > 0
    local current = tonumber(scroll.GetVerticalScroll and scroll:GetVerticalScroll()) or 0
    local offset = math.min(maximum, math.max(0, current))
    if offset ~= current and scroll.SetVerticalScroll then scroll:SetVerticalScroll(offset) end

    local name = scroll.GetName and scroll:GetName()
    local bar = scroll.ScrollBar or scroll.scrollBar or (name and _G and _G[name .. "ScrollBar"])
    local function setEnabled(frame, enabled)
        if not frame then return end
        if frame.SetEnabled then frame:SetEnabled(enabled)
        elseif enabled and frame.Enable then frame:Enable()
        elseif not enabled and frame.Disable then frame:Disable() end
    end
    if bar then
        if bar.SetMinMaxValues then bar:SetMinMaxValues(0, maximum) end
        if bar.SetValue and (not bar.GetValue or bar:GetValue() ~= offset) then bar:SetValue(offset) end
        setEnabled(bar, overflowing)
        if overflowing then
            if bar.Show then bar:Show() end
        elseif bar.Hide then
            bar:Hide()
        end
        local barName = bar.GetName and bar:GetName()
        local up = bar.ScrollUpButton or scroll.ScrollUpButton
            or (barName and _G and _G[barName .. "ScrollUpButton"])
            or (name and _G and _G[name .. "ScrollUpButton"])
        local down = bar.ScrollDownButton or scroll.ScrollDownButton
            or (barName and _G and _G[barName .. "ScrollDownButton"])
            or (name and _G and _G[name .. "ScrollDownButton"])
        setEnabled(up, overflowing and offset > 0)
        setEnabled(down, overflowing and offset < maximum)
    end
    return overflowing, maximum
end

function Widgets:ClearChildren(parent)
    if not parent then
        return
    end

    local children = { parent:GetChildren() }
    for _, child in ipairs(children) do
        child:Hide()
        child:SetParent(nil)
    end

    local regions = { parent:GetRegions() }
    for _, region in ipairs(regions) do
        if region.Hide then
            region:Hide()
        end
    end
end

function Widgets:CreateSectionHeader(parent, text, yOffset)
    local header = CreateFrame("Frame", nil, parent)
    header:SetHeight(34)
    header:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, yOffset)
    header:SetPoint("RIGHT", parent, "RIGHT", -4, 0)

    local line = header:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.55, 0.55, 0.58, 0.45)
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 6)
    line:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 6)

    local label = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", header, "TOPLEFT", 8, -2)
    label:SetTextColor(1, 0.82, 0.28, 1)
    label:SetText(text)

    return header, 34
end

function Widgets:CreateItemRow(parent, height)
    local row = self:CreatePanel(nil, parent, Widgets.Theme.surface, { 0, 0, 0, 0 })
    row:SetHeight(height or 38)
    row:EnableMouse(true)

    local selection = row:CreateTexture(nil, "ARTWORK")
    selection:SetAllPoints()
    selection:SetColorTexture(0.88, 0.69, 0.22, 0.11)
    selection:Hide()
    row.selection = selection
    local accent = row:CreateTexture(nil, "OVERLAY")
    accent:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    accent:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    accent:SetWidth(2)
    accent:SetColorTexture(0.92, 0.76, 0.32, 1)
    accent:Hide()
    row.selectionAccent = accent

    local separator = row:CreateTexture(nil, "ARTWORK")
    separator:SetHeight(1)
    separator:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    separator:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    separator:SetColorTexture(0.25, 0.25, 0.29, 0.55)
    row.separator = separator

    local highlight = row:CreateTexture(nil, "ARTWORK")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.055)
    highlight:Hide()
    row.highlight = highlight

    function row:SetSelected(selected)
        self.selected = selected and true or false
        if self.selected then
            self.selection:Show()
            self.selectionAccent:Show()
        else
            self.selection:Hide()
            self.selectionAccent:Hide()
        end
    end
    function row:SetHovered(hovered)
        self.hovered = hovered and true or false
        if self.hovered then self.highlight:Show() else self.highlight:Hide() end
    end
    row:SetScript("OnEnter", function(self)
        self:SetHovered(true)
    end)
    row:SetScript("OnLeave", function(self)
        self:SetHovered(false)
    end)
    row:SetScript("OnHide", function(self)
        self:SetHovered(false)
        self:SetSelected(false)
    end)

    return row
end

function Widgets:InvalidateTooltipSection(tooltip)
    local section = tooltip.__bigBisSection
    local published = tooltip.__bigBisTextSection or section
    local slot = published and tooltipAccessible(tooltip) and sectionSlot(tooltip, published)
    -- Keep the native line for the replacement, including when drawing must yield.
    local spacer = reservation({layoutHeight = 1, minimumWidth = 1})
    if not slot or not pcall(slot.SetText, slot, spacer) then
        self:ClearTooltipSection(tooltip)
        return
    end
    if section then section:Hide() end
    published.slotText, published.signature = spacer, nil
    tooltip.__bigBisSectionRefresh, tooltip.__bigBisSectionBuild = nil, nil
    if tooltipValue(tooltip, "IsShown") then tooltip:Show() end
end
