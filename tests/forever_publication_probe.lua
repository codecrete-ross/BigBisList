-- Measure visible, current advice separately from a native section that
-- remains on screen through a change of equipment or tooltip ownership.
return function(addon, tooltip, currentResult)
    local probe = {seen={}, ready={}}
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
    function probe:comparison(state, context, facts, result, now)
        if not valid(state) or not facts or facts.id ~= state.itemId or context.spec ~= state.player.spec
            or not result or result.blocker or result.status == "loading" or not (result.delta or result.status == "best_owned") then return end
        local key = identity(state)
        self.ready[key] = self.ready[key] or now
    end
    function probe:observe(elapsed)
        if not tooltip:IsShown() then return end
        self.native = self.native or elapsed
        local state = tooltip.__bigBisListState
        if not valid(state) then return end
        local mode = state.expanded and state.expandedAdvice or state.normalAdvice
        local section = tooltip.__bigBisSection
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
                self.seen[result] = self.seen[result] or elapsed
                if state.settled then
                    self.settled = self.final == result and self.settled or elapsed
                    self.final, self.key = result, key
                end
                return
            end
        end
    end
    function probe:report(label, start)
        local function ms(value) return value and ("%.2f"):format(value) or "-" end
        local ready = self.ready[self.key]
        print(("%s native_ms=%s primary_comparison_ms=%s final_primary_visible_ms=%s settled_visible_ms=%s"):format(
            label, ms(self.native), ms(ready and (ready-start)*1000), ms(self.seen[self.final]), ms(self.settled)))
    end
    return probe
end
