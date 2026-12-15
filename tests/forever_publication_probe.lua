-- Measure visible, current advice separately from a native section that
-- remains on screen through a change of equipment or tooltip ownership.
return function(addon, tooltip, currentResult)
    local probe = {seen={}, ready={}, decisions={}, primary={}, layout={}, firstLayout={}}
    local rating = addon.ForeverGearRating
    local function identity(state)
        return table.concat({state.sectionKey, state.itemId, state.link or "", tostring(state.revision),
            tostring(state.ownership), state.player.spec or ""}, "\031")
    end
    local function valid(state)
        local ui = addon.UI
        return state and state.player and not state.identityPending and not state.updating and not ui.ownershipUpdating
            and state.revision == addon.ForeverScoring.revision
            and state.ownership == (ui.domainVersions and ui.domainVersions.ownership)
            and (not currentResult or currentResult(state))
    end
    function probe:comparison(state, context, candidate, result, now)
        local facts = candidate and candidate.facts
        if not valid(state) or not facts or facts.id ~= state.itemId or context.spec ~= state.player.spec
            or context.class ~= state.player.class or not rating:SameExactItemLink(state.itemId, state.link, candidate.item_link)
            or not result or result.blocker or result.status == "loading" or result.status == "unavailable" then return end
        local purpose = rating:GetEndgamePurpose(context.class, context.spec)
        -- Multi-purpose results select the primary by outcome. The actual
        -- PurposeRows return below identifies that specific decision.
        if not result.purposes and (context.purpose and context.purpose.id ~= purpose
            or result.purpose and result.purpose.id ~= purpose) then return end
        local key = identity(state)
        local prior = self.decisions[result]
        if not prior or prior.key ~= key then self.decisions[result] = {key=key, at=now} end
    end
    function probe:rows(state, result, rows, primary)
        local decision = result and self.decisions[result]
        if not decision or not valid(state) or decision.key ~= identity(state) or not primary then return end
        for index, row in ipairs(rows) do
            if row == primary then
                local key = table.concat({decision.key,state.player.spec,index,row.purpose,
                    row.purpose .. " " .. row.verdict:lower()},"\031")
                self.primary[decision.key] = key
                self.ready[key] = self.ready[key] or decision.at
                return
            end
        end
    end
    -- Bind dispatch and painting to the exact row array eventually seen.
    -- Replacing a queued section must not credit a discarded presentation.
    function probe:dispatch(state, lines, stage, now)
        if not valid(state) or not lines then return end
        local trace = self.layout[lines]
        local key = identity(state)
        if not trace or trace.key ~= key then
            trace = {key=key}
            self.layout[lines] = trace
        end
        trace[stage] = trace[stage] or now
    end
    function probe:observe(elapsed)
        if not tooltip:IsShown() then return end
        self.native = self.native or elapsed
        local state = tooltip.__bigBisListState
        local section = tooltip.__bigBisSection
        if section and section:IsVisible() and section.signature then self.section = self.section or elapsed end
        if not valid(state) then return end
        local mode = state.expanded and state.expandedAdvice or state.normalAdvice
        if not mode or not section or not section:IsVisible() or not addon.Widgets:IsTooltipSectionCurrent(
            tooltip,state.sectionKey,mode.signature) then return end
        local spec, index = nil, 0
        for i, line in ipairs(mode.lines) do
            local style = line.style
            if style and style.kind == "spec" then spec, index = line.values[1], 0 end
            if style and style.kind == "purpose" and spec == state.player.spec then
                index = index + 1
                local row = section.rows[i]
                local text = line.values[1]:gsub("^ +","")
                if not row or not row:IsVisible() or row:GetText() ~= text then return end
                local key = identity(state)
                local result = table.concat({key,spec,index,style.purpose or "",text},"\031")
                local verdict = text:sub(#(style.purpose or "") + 2)
                if verdict == "loading" or verdict == "stats unavailable" or verdict == "unavailable"
                    or verdict == "unconfirmed" or verdict == "" then return end
                if (self.primary[key] and self.primary[key] == result) or (not self.primary[key] and index == 1) then
                    local trace = self.layout[mode.lines]
                    if not self.seen[result] and trace and trace.key == key then self.firstLayout[result] = trace end
                    self.seen[result] = self.seen[result] or elapsed
                    if state.settled then
                        self.settled = self.final == result and self.settled or elapsed
                        self.final, self.key = result, key
                    end
                    return
                end
            end
        end
    end
    function probe:report(label, start)
        local function ms(value) return value and ("%.2f"):format(value) or "-" end
        local ready = self.ready[self.final]
        local layout = self.firstLayout[self.final]
        if layout then
            print(("%s primary_queued_ms=%s primary_paint_start_ms=%s"):format(label,
                ms(layout.queued and (layout.queued-start)*1000), ms(layout.paint and (layout.paint-start)*1000)))
        end
        print(("%s native_ms=%s section_ms=%s primary_comparison_ms=%s final_primary_visible_ms=%s settled_visible_ms=%s"):format(
            label, ms(self.native), ms(self.section), ms(ready and (ready-start)*1000), ms(self.seen[self.final]), ms(self.settled)))
    end
    return probe
end
