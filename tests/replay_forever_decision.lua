-- Acceptance reads the actual regions on a fresh packaged runtime. The
-- adaptive replay independently attributes scorer, save and queue milestones.
local function clickDetails(evidence, item)
    local H, ui, rate = evidence.harness, BigBiSList.UI, evidence.fps
    if not ui:IsWindowRequested() then SlashCmdList.BIGBISLIST("") end
    evidence.drain(rate)
    if ui.fixedActiveFilterBar.clearButton:IsVisible() then
        ui.fixedActiveFilterBar.clearButton:Click()
        evidence.drain(rate)
    end
    ui.searchBox:SetText("Band of Mending")
    ui.searchBox:GetScript("OnTextChanged")(ui.searchBox, true)
    ui.searchBox:GetScript("OnEnterPressed")(ui.searchBox)
    evidence.drain(rate)
    if ui:IsInspectorVisible() then
        ui.detailsCloseButton:Click()
        evidence.drain(rate)
    end
    local row
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        local data = frame.boundData
        if frame:IsVisible() and ui:IsCurrentRenderFrame(frame) and data and data.item_id == item.itemID
            and BigBiSList.ForeverGearRating:SameExactItemLink(item.itemID, item.itemLink, data.item_link) then
            row = frame
            break
        end
    end
    assert(row and not ui:IsInspectorVisible(), "Exact Band row unavailable for Details")
    local cell = assert(row.cellHovers.acquisition or row.cellHovers.source)
    assert(cell:IsVisible())
    -- The final search frame may have already consumed part of the budget.
    -- Keep the raw input cost independent of the runtime's own accounting.
    local stats = ui:GetPerformanceStats()
    local prior = stats.timingFrame == H.now and stats.frameTime or 0
    local start, scores, input = H.now, evidence.read().scores, os.clock()
    cell:GetScript("OnMouseUp")(cell, "LeftButton")
    local cost = (os.clock()-input)*1000
    local charged = stats.timingFrame == start and stats.frameTime or 0
    print(("decision-click-frame prior_ms=%.3f combined_ms=%.3f charged_ms=%.3f"):format(
        prior, prior + cost, charged))
    for _ = 0, 30*rate do
        if ui:IsInspectorVisible() and ui.details:IsVisible() and ui.detailsScroll:IsVisible()
            and ui.selectedItemId == item.itemID and ui.detailsCompareButton:IsVisible()
            and ui.detailsCompareButton.boundData and ui.detailsCompareButton.boundData.item_id == item.itemID then
            for _, child in ipairs({ui.detailsHeader:GetChildren()}) do
                if child.name and child:IsVisible() and child.name:IsVisible()
                    and child.name:GetText():find("Band of Mending", 1, true) then
                    print(("decision-click details_ms=%.3f input_cpu_ms=%.3f scores=%d"):format(
                        (H.now-start)*1000, cost, evidence.read().scores-scores))
                    return
                end
            end
        end
        evidence.tick(rate)
    end
    error("The selected Band Details did not draw")
end

return function(evidence, item, owner, enter, window, leave, showsBadge, visible, entry)
    local H, fps, tooltip = evidence.harness, evidence.fps, GameTooltip
    local addon, rating, ui = BigBiSList, BigBiSList.ForeverGearRating, BigBiSList.UI
    local observer, negative = addon.BadgeDiagnostics, os.getenv("BBL_HOVER_DECISION_NEGATIVE") == "1"
    local hosted = evidence.host == "baganator"
    if negative then assert(item.itemID == 12344 and item.key == "1:9")
    else assert(item.itemID == 22334 and item.key == "1:8") end
    local firstMiss, unique, repeated, notify = nil, {}, 0, rating.onComparisonMiss
    local key = assert(evidence.ringKey)
    local token = "number:2=" .. #key .. ":" .. key .. ";"
    function rating.onComparisonMiss(identity, ...)
        if identity:find(token, 1, true) then
            if unique[identity] then repeated = repeated + 1 end
            firstMiss = firstMiss or H.now
            unique[identity] = true
        end
        if notify then notify(identity, ...) end
    end
    -- Read the live binding without calling GetTooltipOffer, which can
    -- schedule a refresh. A host's diagnostic notification can be much later.
    local offers
    for index = 1, 100 do
        local name, value = debug.getupvalue(addon.AcquisitionHighlights.GetTooltipOffer, index)
        if not name then break end
        if name == "offers" then offers = value; break end
    end
    assert(offers, "Cannot observe exact storage binding")
    local start, prior, frames = H.now, evidence.read(), {}
    local input, native, settled, verdict, notice, firstFacts, firstIdentity, altCPU
    local function painted()
        if hosted then return owner.cornerPlugins and owner.cornerPlugins.big_bis_list end
        for _, child in ipairs({owner:GetChildren()}) do
            if child.visualKey and child.icon and child.background then return child end
        end
    end
    local function observe()
        local ms = (H.now-start)*1000
        local stats, phase = ui:GetPerformanceStats(), rating.comparisonFrame
        if phase and phase.frame ~= H.now then phase = nil end
        local base = window == "closed" and .5 or 2
        local whole = stats.timingFrame == H.now and stats.frameTime or 0
        -- Keypress and paint can occupy the very same frame.
        local index = #frames
        if index == 0 or frames[index][1] ~= ms then index = index + 1 end
        frames[index] = {ms, whole, phase and phase.allowance or base, base,
            phase and phase.score or 0, phase and phase.save or 0, evidence.read().scores-prior.scores}
        local state = tooltip.__bigBisListState
        local location = owner.BGR and owner.BGR.itemLocation
        local slot = hosted and location and location.bagID == item.bagID and location.slotIndex == item.slotID
            or not hosted and owner:GetParent():GetID() == item.bagID and owner:GetID() == item.slotID
        local current = slot and tooltip:IsShown() and tooltip:GetOwner() == owner
        if current and tooltip:NumLines() > 0 then native = native or ms end
        current = current and state and state.itemId == item.itemID
            and rating:SameExactItemLink(item.itemID, state.link, item.itemLink)
            and not state.identityPending and not state.updating and not ui.ownershipUpdating
            and state.revision == addon.ForeverScoring.revision
            and state.ownership == (ui.domainVersions and ui.domainVersions.ownership)
        if current then firstIdentity = firstIdentity or ms end
        local lines = tooltip:IsShown() and H.tooltipSectionLines(tooltip) or {}
        local text = #lines > 0 and table.concat(lines,"\n")
        local row, art = observer.rows[owner], painted()
        local d = row and row.data
        local matches = slot and row and row.source == item.key and row.link
            and rating:SameExactItemLink(item.itemID,row.link,item.itemLink)
            and (not item.nativeGUID or not row.guid or row.guid == item.nativeGUID)
        local offer = offers[owner]
        local exact = current and offer and offer.row == owner and offer.sourceId == item.key
            and offer.itemId == item.itemID and rating:SameExactItemLink(item.itemID,offer.link,item.itemLink)
            and (not item.nativeGUID or not offer.guid or offer.guid == item.nativeGUID)
        local decision = exact and offer.decision
        local inputs = decision and decision.inputs
        local ready = inputs and inputs.owned == ui.currentOwned and not inputs.stale and decision.mark ~= nil
        if ready or matches and d.factsMs then firstFacts = firstFacts or ms end
        if ready or matches and d.verdictMs then verdict = verdict or ms end
        if matches and (d.outcome == "shown" or d.outcome == "negative") then notice = notice or ms end
        local draw = observer.hostDraws[owner]
        local bound = slot and draw and draw.source == item.key
            and rating:SameExactItemLink(item.itemID,draw.link,item.itemLink)
            and (not item.nativeGUID or not draw.guid or draw.guid == item.nativeGUID)
        local icon = art and (art.icon or art.corner and art.corner.symbol)
        local glyph = icon and (icon.iconKey or icon:GetTexture())
        local shown = glyph and showsBadge(art,glyph,art.visualKey,row and row.panel.viewport)
        local absent = ready and decision.mark == false
            or matches and d.outcome == "negative" and d.verdictMs and d.earned == false
        -- A blank row is insufficient. Require the matching final decision
        -- as well as the absence of an icon on the actual live button.
        visible:observe(ms, text, current, shown and glyph,
            negative and (exact or matches) or bound and art and draw.visual == art.visualKey, absent)
        if visible.personal then
            local section = tooltip.__bigBisSection
            local fallback = not (section and section:IsVisible())
            if fallback then section = tooltip.__bigBisTextSection end
            local bound = current and state.owner == owner and state.bag == item.bagID and state.bagSlot == item.slotID
                and (not item.nativeGUID or state.nativeGUID == item.nativeGUID)
            local mode = bound and state.normalAdvice
            if bound and visible.alt then mode = state.expandedAdvice end
            visible:observePresentation(ms, text, bound, section, state and state.sectionKey, mode,
                tooltip.__bigBisSectionRefresh, fallback)
        end
        if current and state.settled and visible.personal and (visible.mode=="compact" or visible.details) then
            settled = settled or ms
        end
    end
    if entry == "recovery" then
        -- External wait starts at input. End it immediately before the real
        -- matching event, so delivery and every internal callback still count.
        return observe, function()
            observe()
            assert(not visible.personal and not visible.badge, "premature decision before dependency")
            local wait = (H.now-start)*1000
            return function()
                observe()
                rating.onComparisonMiss = notify
                assert(settled and native and firstIdentity, "Incomplete recovery witness")
                local pass, personal, badge, details = visible:recovery(repeated, wait)
                local finalText, finalVisible, stable = visible:finalPresentation()
                print(("decision-recovery host=%s fps=%d wait_ms=%.3f personal_ms=%.3f badge_ms=%.3f " ..
                    "details_ms=%.3f personal_after_ms=%.3f badge_after_ms=%.3f details_after_ms=%.3f " ..
                    "settled_ms=%.3f final_text_ms=%.3f final_visible_ms=%.3f stable_visible_ms=%.3f " ..
                    "drained_ms=%.3f met=%s"):format(evidence.host,fps,wait,
                    visible.personal,visible.badge,visible.details,personal,badge,details,
                    settled,finalText,finalVisible,stable,(H.now-start)*1000,tostring(pass)))
            end
        end
    end
    if entry == "login" then
        evidence.enterWorld()
        if window == "open" then SlashCmdList.BIGBISLIST("") end
    end
    input = os.clock()
    enter()
    input = (os.clock()-input)*1000
    observe()
    evidence.drain(fps, function()
        observe()
        if visible.mode == "later" and visible.personal and not visible.alt then
            visible.alt = (H.now-start)*1000
            H.modifiers.alt = true
            local began = os.clock()
            H.fireEvent("MODIFIER_STATE_CHANGED","LALT",1)
            altCPU = (os.clock()-began)*1000
            observe()
        end
    end)
    -- The callback can fire before the very last paint in the drain.
    observe()
    local output = assert(io.open(assert(os.getenv("BBL_HOVER_FRAME_LEDGER")),"w"))
    output:write("time_ms,addon_ms,allowance_ms,ordinary_cap,score_ms,save_ms,scores\n")
    for _, row in ipairs(frames) do
        output:write(("%.9f,%.9f,%.9f,%.9f,%.9f,%.9f,%d\n"):format(unpack(row)))
    end
    assert(output:close())
    assert(key == rating:GetOwnedCopyKey(item.itemID,item.itemLink), "Captured ring identity changed")
    local function clock(value) return value and ("%.3f"):format(value) or "-" end
    local finalText, finalVisible, stable = visible:finalPresentation()
    print(("decision entry=%s host=%s copy=%s item=%d mode=%s fps=%d window=%s load_cpu_ms=%s input_cpu_ms=%s " ..
        "native_ms=%s identity_ms=%s badge_facts_ms=%s section_ms=%s verdict_ms=%s glyph_ms=%s notification_ms=%s " ..
        "miss_ms=%s alt_cpu_ms=%s " ..
        "personal_ms=%s alt_ms=%s detail_ms=%s settled_ms=%s " ..
        "final_text_ms=%s final_visible_ms=%s stable_visible_ms=%s drained_ms=%s scores=%d"):format(
        entry,evidence.host,item.key,item.itemID,visible.mode,fps,window,clock(evidence.loadMs),clock(input),
        clock(native),clock(firstIdentity),clock(firstFacts),clock(visible.section),clock(verdict),
        clock(visible.badge),clock(notice),clock(firstMiss and (firstMiss-start)*1000),clock(altCPU),
        clock(visible.personal),clock(visible.alt),clock(visible.details),
        clock(settled),clock(finalText),clock(finalVisible),clock(stable),clock((H.now-start)*1000),evidence.read().scores-prior.scores))
    assert(visible.badge, "No completed physical badge decision")
    rating.onComparisonMiss = notify
    local pass, delay = visible:result(repeated)
    assert(settled and native and firstIdentity, "Incomplete visible timing witness")
    print("decision-result", tostring(pass), clock(delay))
    if os.getenv("BBL_HOVER_DECISION_CLICK") == "1" then
        leave()
        clickDetails(evidence, item)
    end
end
