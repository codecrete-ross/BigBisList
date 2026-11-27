-- Full TOC replay driven by replay_forever_preparation.lua with argument 13 = bags.
-- Open both bag presentations at login, leave the Guide closed and mouse still.
return function(H, addon, fixture, mode)
    local rating, ui = addon.ForeverGearRating, addon.UI
    local highlights = addon.AcquisitionHighlights
    local panel = CreateFrame("Frame", nil, UIParent)
    panel:Hide()
    local plugin, visible, native, managed = nil, false, {}, {}
    local now, redraws, queued = 0, 0, false
    local function draw(button)
        local widget = button.widget
        widget:Hide()
        local result = plugin.update(widget, button.BGR)
        if result then widget:Show() end
        button.pending = result == nil
    end
    Baganator = {Constants = {RefreshReason = {ItemWidgets = "widgets"}}, API = {
        RegisterCornerWidget = function(_, _, update, init) plugin = {update = update, init = init} end,
        IsCornerWidgetActive = function() return true end,
        RequestItemButtonsRefresh = function() queued = true; redraws = redraws + 1 end,
    }}
    -- Baganator category ShowGroup assigns BGR.itemLocation and calls SetID
    -- when reusing an already visible frame without invoking the widget.
    hooksecurefunc = function(owner, method, callback)
        if type(owner) == "string" then owner, method, callback = _G, owner, method end
        local original = owner[method]
        owner[method] = function(...)
            local args = {original(...)}
            callback(...)
            return unpack(args)
        end
    end
    ContainerFrameUtil_EnumerateContainerFrames = function() return ipairs({panel}) end
    panel.EnumerateValidItems = function() return ipairs(native) end
    panel.UpdateItems = function() end
    GetNumSpecGroups = function() return 2 end
    C_SpecializationInfo = {GetActiveSpecGroup = function() return 1 end}
    addon.DetectPlayerSpec = function()
        return "Retribution", {{displayName="Retribution", icon=135873}, {displayName="Protection", icon=135893}}
    end
    local colors = {{255,255,255}, {30,255,0}, {0,112,221}, {163,53,238}, {255,128,0}}
    GetItemQualityColor = function(quality)
        local rgb = colors[quality] or {157,157,157}
        return rgb[1]/255, rgb[2]/255, rgb[3]/255
    end
    BigBiSListCharDB.forever.tooltipTalentSpecs = {[1] = "Retribution", [2] = "Protection"}
    if mode == "mixed" then
        local saved = assert(BigBiSListCharDB.forever.guideComparisons)
        local removed = 0
        for scope, records in pairs(saved.comparisons) do
            if scope:match("^advice/") then
                local bagKeys = {}
                for key in pairs(records) do
                    if key:find("=4:bags;",1,true) then bagKeys[#bagKeys+1] = key end
                end
                table.sort(bagKeys)
                for index=1,#bagKeys,2 do records[bagKeys[index]]=nil; removed=removed+1 end
            end
        end
        assert(removed > 0, "mixed replay requires a seeded bag cache")
    end
    local control = {id = 276739, link = "item:276739::::::::59:1486"}
    fixture.bags[0][21] = control -- Explicit probe in addition to the recorded inventory.
    if mode == "chest-control" then fixture.equipment[5] = nil end
    local readLink = C_Container.GetContainerItemLink
    local partial = mode == "partial"
    C_Container.GetContainerItemLink = function(bag, slot)
        if partial and bag == 0 and slot == 21 then return nil end
        return readLink(bag, slot)
    end
    local started = H.now
    local comparisons, scans, scores = 0, 0, 0
    local function count(owner, method, hit)
        local original = owner[method]
        owner[method] = function(...) hit(); return original(...) end
    end
    count(rating, "GetStorageComparison", function() comparisons = comparisons + 1 end)
    count(rating, "GetGuideTargetVerdict", function() scans = scans + 1 end)
    count(rating, "GetGuideTargetPage", function() scans = scans + 1 end)
    count(rating, "GetGearScore", function() scans = scans + 1 end)
    count(addon.ForeverScoring, "ScoreLoadout", function() scores = scores + 1 end)
    local function open()
        assert(plugin and not (ui.frame and ui.frame:IsVisible()))
        for bag = 0, 4 do
            for slot = 1, C_Container.GetContainerNumSlots(bag) do
                local item = fixture.bags[bag] and fixture.bags[bag][slot]
                if item and rating:IsPotentialGear(item.id,item.link) then
                    local button = CreateFrame("Button", nil, panel)
                    button.GetBagID = function() return bag end
                    button.GetID = function() return slot end
                    button.item, button.source = item, bag .. ":" .. slot
                    native[#native+1] = button
                    local category = CreateFrame("Button", nil, panel)
                    category.SetID = function(self, index) self.index = index end
                    category.BGR = {itemID = item.id, itemLink = item.link, itemLocation = {bagID = bag, slotIndex = slot}}
                    category.item, category.source, category.widget = item, button.source, plugin.init(category)
                    managed[#managed+1] = category
                end
            end
        end
        panel:Show()
        for _, button in ipairs(managed) do draw(button) end
        visible = true
    end
    local function shownBadge(button, managedButton)
        if managedButton then return button.widget:IsVisible() end
        local badge = button:GetChildren()
        return badge and badge:IsVisible() and badge.visualKey ~= nil
    end
    local function serialize(value)
        if type(value) == "string" then return string.format("%q", value) end
        if type(value) ~= "table" then return tostring(value) end
        local out = {}
        for key, child in pairs(value) do out[#out+1] = "[" .. serialize(key) .. "]=" .. serialize(child) end
        return "{" .. table.concat(out, ",") .. "}"
    end
    return function(fps, seconds, char, _, savePath, old)
        local first, ready, paints, maxLag, costs = {}, {}, {}, {native=0,managed=0}, {}
        local loadWait, firstVerdict, firstDraw
        local initial = os.clock()
        open()
        print(string.format("open_cpu_ms=%.3f", (os.clock()-initial)*1000))
        for frame = 1, fps * seconds do
            H.now = H.now + 1/fps
            now = H.now - started
            if partial and now >= 0.75 then partial = false; loadWait = now end
            local repaint = queued
            queued = false
            for _, button in ipairs(managed) do if repaint or button.pending then draw(button) end end
            H.tick()
            local stats = ui:GetPerformanceStats()
            costs[#costs+1] = stats.timingFrame == H.now and stats.frameTime or 0
            local warm = highlights.warm
            for index, button in ipairs(managed) do
                local entry = warm and warm.entries[button.source]
                if entry and entry.mark then
                    if not ready[button.source] then ready[button.source] = frame end
                    firstVerdict = firstVerdict or now
                    for _, kind in ipairs({"native", "managed"}) do
                        if shownBadge(kind == "native" and native[index] or button, kind=="managed") then
                            firstDraw = firstDraw or now
                            local key = kind .. "/" .. button.source
                            if not paints[key] then
                                paints[key] = frame
                                maxLag[kind] = math.max(maxLag[kind], frame-ready[button.source])
                                print(string.format("paint %s %d %s ready=%.3f visible=%.3f", kind, entry.itemId,
                                    button.source, ready[button.source]/fps, frame/fps))
                            end
                        end
                    end
                end
            end
            if warm and warm.settled and frame > fps then
                first.settled = first.settled or frame
                local complete = true
                for source in pairs(ready) do
                    if not paints["native/"..source] or not paints["managed/"..source] then complete = false end
                end
                if complete and frame - first.settled >= 3 then break end
            end
        end
        assert(visible and #(H.errors or {}) == 0, table.concat(H.errors or {}, "\n"))
        assert(not (ui.frame and ui.frame:IsVisible()), "addon window opened during bag replay")
        -- Golden physical decisions from 2896ad90 using this exact inventory.
        -- Each winner uses its Protection icon; Naglering has the blue gain tier.
        local expected = {["0:3"]=276737, ["0:5"]=11755, ["0:6"]=274642, ["1:2"]=11669, ["1:4"]=17774, ["2:10"]=11927}
        if mode == "chest-control" then expected["0:10"], expected["0:21"] = 10203, 276739 end
        local count, ids = 0, {}
        for _, button in ipairs(managed) do
            if ready[button.source] then
                count = count + 1
                assert(paints["native/"..button.source] and paints["managed/"..button.source], "missing visible " .. button.source)
                ids[#ids+1] = button.item.id
                local _, mark = highlights:GetTooltipOffer(button, button.item.id, button.item.link)
                assert(mark and mark.spec and mark.result, "missing published verdict")
                local rgba = button.widget.background.colorTexture
                local id = button.item.id
                local icon = id == 276739 and 135873 or 135893
                local color = (id == 276739 or id == 10203) and "30/255/0" or id == 11669 and "0/112/221" or "255/128/0"
                local paintedColor = string.format("%d/%d/%d", math.floor(rgba[1]*255+.5), math.floor(rgba[2]*255+.5), math.floor(rgba[3]*255+.5))
                assert(expected[button.source] == id and mark.result.status == "best_owned" and button.widget.icon:GetTexture() == icon
                    and paintedColor == color,
                    "changed badge decision at " .. button.source)
                expected[button.source] = nil
                print(string.format("decision %s %d %s %s icon=%s tier=%s", button.source, id,
                    mark.spec.name, tostring(mark.result.status), tostring(button.widget.icon:GetTexture()), paintedColor))
            end
        end
        table.sort(ids)
        assert(not next(expected), "missing a previously qualifying badge at " .. tostring(next(expected)))
        if mode == "chest-control" then
            assert(ready["0:21"] and paints["native/0:21"] and paints["managed/0:21"],
                "eligible Cutthroat Chestguard missing from a visible slot")
        end
        local before, beforeScans, beforeScores = comparisons, scans, scores
        for _, button in ipairs(managed) do draw(button) end
        panel:UpdateItems()
        assert(comparisons == before and scans == beforeScans and scores == beforeScores, "validated bag draw repeated scoring or candidate scan")
        local diagnostics = highlights.adviceProgress
        if not old then
            assert(diagnostics.verdictsReady and diagnostics.redrawRequests and diagnostics.visiblePublications,
                "bag publication diagnostics missing")
        end
        print("ready/redraw/visible", diagnostics.verdictsReady, diagnostics.redrawRequests, diagnostics.visiblePublications,
            "saved_hits", ui:GetPerformanceStats().adviceRestored or 0)
        if mode == "reload" or mode == "mixed" then
            assert((ui:GetPerformanceStats().adviceRestored or 0) > 0, "reload did not validate saved advice")
            if mode == "mixed" then assert((ui:GetPerformanceStats().adviceMisses or 0) > 0, "mixed cache lacked a miss") end
        end
        local overBg, overInteraction = 0, 0
        for _, v in ipairs(costs) do
            if v > 0.5 then overBg = overBg + 1 end
            if v > 4 then overInteraction = overInteraction + 1 end
        end
        table.sort(costs)
        print(string.format("fps=%d mode=%s badges=%d verdicts=%s wait_s=%.3f ready_s=%s painted_s=%s lag_frames=%d/%d redraws=%d repeated_scans=0 repeated_scoring=0 p95_ms=%.3f peak_ms=%.3f over_0_5=%d over_4=%d",
            fps, mode, count, table.concat(ids, ","), loadWait or 0, tostring(firstVerdict), tostring(firstDraw),
            maxLag.native, maxLag.managed, redraws, costs[math.ceil(#costs*0.95)], costs[#costs], overBg, overInteraction))
        assert(count > 0 and first.settled, "bag advice did not finish")
        if not old then assert(maxLag.native <= 1 and maxLag.managed <= 1, "publication missed next widget pass") end
        if savePath then
            local file = assert(io.open(savePath, "w"))
            file:write("return ", serialize({character=char})); file:close()
        end
    end
end
