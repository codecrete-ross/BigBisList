-- Run from the repository root with Lua 5.1. Each invocation starts with a fresh save.
local build, payload = assert(tonumber(arg[1]), "Expected a Forever build number"), arg[2] or "full"
local endgame = arg[6] == "endgame"
local myGear = arg[6] == "mygear"
local spec, density = arg[3] or "Retribution", arg[4] or "comfortable"
assert(payload == "full" or payload == "core", "Expected full or core")
assert(spec == "Retribution" or spec == "Protection")
assert(density == "comfortable" or density == "compact")
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "Forever", tostring(build) end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return endgame and 60 or myGear and 55 or 51 end
GetInventoryItemID = function(_, slot) if slot == 1 then return 10090 end end
GetInventoryItemLink = function(_, slot)
    if slot == 1 then return "item:10090::::::::50:1486::1:1:12723:1:28:5253:::::" end
end
if spec == "Protection" then
    local worn = {14919, 7673, 9476, 0, 10203, 276742, 10133, 10131, 14914, 9410,
        274642, 11118, 280766, 17774, 276737, 17705, 1203}
    local bonuses = {[14919]=12754, [10203]=12754, [10133]=12754, [10131]=12754, [14914]=12752, [9410]=13182, [11118]=13099}
    if myGear then
        worn[10], bonuses[9640] = 9640, 13027
        C_Container = {GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end,
            GetContainerItemID = function() return 10165 end,
            GetContainerItemLink = function() return "item:10165::::::::::::1:12754" end}
    end
    GetInventoryItemID = function(_, slot) return worn[slot] ~= 0 and worn[slot] or nil end
    GetInventoryItemLink = function(unit, slot)
        local id = GetInventoryItemID(unit, slot)
        if id then return "item:" .. id .. (bonuses[id] and ("::::::::51:1486::1:1:" .. bonuses[id]) or "") end
    end
end

local function milliseconds() return os.clock() * 1000 end
-- Windows Lua 5.1 clock ticks are milliseconds. Floating-point subtraction can
-- represent exactly four ticks as 4.000000000000001; tolerate one nanosecond,
-- not another clock tick, when checking the unchanged frame budgets.
local function exceeds(value, budget) return value - budget > 0.000001 end
debugprofilestop = milliseconds
SlashCmdList = {}
strmatch = string.match
H.installMinimap()
local heap = collectgarbage("count")
local start = milliseconds()
local private = {}
for line in io.lines("BigBiSList_Camelot.toc") do
    local file = line:match("^%s*(.-%.lua)%s*$")
    if file and (payload == "full" or file ~= "GuideDataForever.lua" and file ~= "GuideRanksForever.lua") then
        assert(loadfile((file:gsub("\\", "/"))))("BigBiSList", private)
    end
end
local addon = BigBiSList
addon.DetectPlayerSpec = function() return spec end
-- Exercise the supported client's personal scorer. Omitting the talent APIs
-- only times the qualified fallback and misses the normal comparison workload.
if arg[7] ~= "fallback" then H.usePaladinReferenceTalents(spec) end
H.fireEvent("ADDON_LOADED", "BigBiSList")
local loaded = milliseconds()
local ui = addon.UI
if endgame then
    addon:SetContentMode("endgame")
    addon:SetSelection("Paladin", spec, "PR", "Upgrades")
else
    addon:SetSelection("Paladin", spec, "LEVELING", myGear and "Equipped" or "Gear Guide")
    addon:SetSelectedLevelingLevel(UnitLevel("player"), true)
end
local window = addon:GetAccountDB().profile.window
window.density = density
if spec == "Protection" then
    window.width, window.height = 1020, 790
    local bank = addon:GetCharacterDB().bankCache
    bank.scanned, bank.links, bank.locations = true, {"item:6829"}, {"20:1"}
end
if arg[5] == "details" then
    UIParent:SetSize(900, 500)
    window.width, window.height = 900, 500
end
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", true, arg[8] == "reload")
local loginTime = milliseconds() - loaded
collectgarbage("collect")
local retained = (collectgarbage("count") - heap) / 1024
assert(addon.loadTimeMs and addon.UI and addon.uiEventFrame, "The packaged addon did not initialize")
if arg[7] ~= "fallback" and addon.ForeverScoring:IsBuildSupported(BigBiSListData.character_scoring, build) then
    assert(addon.ForeverScoring:GetContext("Paladin", spec, endgame and "pre_raid" or "leveling",
        UnitLevel("player"), {live = true}), "Timing replay fell back from verified active talents")
end

local function visibleRows()
    local count = 0
    for _, frame in ipairs(ui.activeRenderFrames or {}) do
        if frame:IsVisible() and frame.boundData and frame.boundData.stat_rank then count = count + 1 end
    end
    return count
end
local function tick() H.now = H.now + 1/60; H.tick() end
if myGear then
    print(string.format("%s %s: add-on load %.1f ms, login events %.1f ms, retained Lua heap %.1f MiB",
        build, payload, addon.loadTimeMs, loginTime, retained))
    ui:ResetPerformanceStats()
    local opened = milliseconds()
    ui:Open()
    local openMs = milliseconds() - opened
    local first, firstMs, clickMs, detailsBuilds, advice, rows
    for frame = 1, 4000 do
        tick()
        local gear = ui.gearFrame
        local neck = gear and gear.slots.Neck
        if not first and gear and gear:IsVisible() then
            assert(neck and neck.gearData and neck.gearData.item_id == 7673 and neck.gearData.gearRated,
                "My Gear showed before the first slot was ready")
            first, firstMs = frame, milliseconds() - opened
            local click = milliseconds()
            neck:Click()
            clickMs = milliseconds() - click
            advice, rows = gear.summary.rating:GetText(), gear.renderedRows
            assert(advice:find("Best you own for survival", 1, true)
                and advice:find("Best you own for threat", 1, true) and advice:find("Tied for 9th", 1, true), advice)
        end
        if first and frame == first + 1 then
            local click = milliseconds()
            gear.summary.detailsButton:Click()
            clickMs = math.max(clickMs, milliseconds() - click)
            assert(ui.selectedItemData == neck.gearData)
            detailsBuilds = ui:GetPerformanceStats().detailsBuilds
        end
        if detailsBuilds then
            assert(gear.renderedRows == rows and gear.summary.rating:GetText() == advice and ui.selectedItemData == neck.gearData,
                "My Gear changed while the character's gear stayed the same")
            assert(ui:GetPerformanceStats().detailsBuilds == detailsBuilds, "Details rebuilt after the first click")
            if frame == 10 then H.fireEvent("BAG_UPDATE_DELAYED"); H.fireEvent("PLAYER_EQUIPMENT_CHANGED", 2) end
            if frame >= 30 and not addon.ForeverGearRating.workScheduled then break end
        end
    end
    local gear = assert(ui.gearFrame)
    assert(first and gear.ratingRequest.ready and gear.summary.rating:GetText():find("Tied for 9th", 1, true))
    local bagButton = CreateFrame("Button", nil, UIParent)
    local link = C_Container.GetContainerItemLink(0, 1)
    local tip = GameTooltip
    tip.GetPrimaryTooltipInfo = function() return {getterName="GetBagItem", getterArgs={0, 1}} end
    tip.RefreshData = function(self) self:SetHyperlink(link) end
    tip:SetOwner(bagButton, "ANCHOR_RIGHT"); tip:Show()
    local hover = milliseconds()
    tip:SetHyperlink(link)
    local hoverMs = milliseconds() - hover
    for frame = 1, 1000 do
        tick()
        if table.concat(tip.lines, "\n"):find("Holy —", 1, true) and not addon.ForeverGearRating.workScheduled then break end
    end
    local shown = table.concat(tip.lines, "\n")
    assert(shown:find("Best you own for survival", 1, true) and shown:find("Holy —", 1, true), shown)
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    local stats = ui:GetPerformanceStats()
    local peak = math.max(stats.worstFrame or 0, openMs, clickMs, hoverMs)
    print(string.format("My Gear %dx%d %s: viewport frame %d (%.1f ms), open %.1f, select %.1f, bag hover %.1f, peak %.1f ms (%s)",
        window.width, window.height, density, first, firstMs, openMs, clickMs, hoverMs, peak, stats.worstFrameWork or ""))
    assert(first <= 3 and not exceeds(firstMs, 50), "My Gear exceeded the first-page budget")
    assert(not exceeds(peak, 4), "My Gear exceeded the interaction budget")
    return
end
local function completePage()
    if not ui.frame:IsVisible() then assert(visibleRows() == 0); return end
    local display = assert(ui.guideDisplay, "Window became visible before its Guide page")
    local seen = {}
    ui:VisitListEntries(ui.renderModel, display.offset, display.offset + display.height, function(entry)
        if entry.bottom > display.offset and entry.top < display.offset + display.height then
            local frame = assert(display.byTop[entry.top], "Partial viewport")
            assert(not seen[frame], "Two entries share a frame")
            seen[frame] = true
            local bound = frame.__bigBisBoundRenderEntry
            assert(frame:IsVisible() and ui:IsCurrentRenderFrame(frame) and bound.top == entry.top and bound.kind == entry.kind)
            if entry.data then
                assert(frame.boundData and frame.boundData.item_id == entry.data.item_id
                    and frame.boundData.stat_identity == entry.data.stat_identity and frame.iconButton.itemId == entry.data.item_id)
            end
        end
    end)
    for _, frame in ipairs(ui.activeRenderFrames) do
        local entry = frame.__bigBisBoundRenderEntry
        if entry.bottom > display.offset and entry.top < display.offset + display.height then
            assert(seen[frame], "Untracked frame overlaps the viewport")
        end
    end
end

if endgame then
    print(string.format("%d %s %s %s: add-on load %.1f ms, login events %.1f ms, retained Lua heap %.1f MiB",
        build, payload, spec, density, loaded - start, loginTime, retained))
    local budgetFailures = {}
    local function check(tab, open)
        ui:ResetPerformanceStats()
        local first, firstMs, ready
        local openedAt = milliseconds()
        open()
        local openMs = milliseconds() - openedAt
        for frame = 1, 4000 do
            tick()
            local model = ui.renderModel
            if model and model.endgame and model.contextKey == ui:GetNavigationContextKey() and model.rowCount > 0 then
                completePage()
                local clickable = 0
                for _, button in ipairs(ui.activeRenderFrames or {}) do
                    if button.boundData then
                        assert(button:IsVisible() and ui:IsCurrentRenderFrame(button), "Stale endgame click target")
                        clickable = clickable + 1
                    end
                end
                if clickable > 0 and not first then first, firstMs = frame, milliseconds() - openedAt end
                if model.complete and not ui.guideStage then ready = model; break end
            end
        end
        assert(first and ready and #H.errors == 0, table.concat(H.errors, "\n"))
        local stats = ui:GetPerformanceStats()
        local peak, work = stats.worstFrame or 0, stats.worstFrameWork
        if openMs > peak then peak, work = openMs, "open" end
        print(string.format("%s: first viewport on frame %d (%.1f ms), peak %.1f ms (%s), %d results",
            tab, first, firstMs, peak, work or "", ready.rowCount))
        print(string.format("raw timing: first %.17g ms, peak %.17g ms", firstMs, peak))
        if first > 3 or exceeds(firstMs, 50) or exceeds(peak, 4) then
            budgetFailures[#budgetFailures + 1] = string.format("%s exceeded the first-page or interaction budget (frame %d, first %.17g ms, peak %.17g ms)",
                tab, first, firstMs, peak)
        end

        local expected = {}
        local filters = ui.currentFilterPayload
        if tab == "Upgrades" then
            local rows = addon:GetPlannerRows("Paladin", spec, "PR", filters)
            local actions = ui:GetNextUpgradeActions(rows)
            if #actions > 0 then for _, action in ipairs(actions) do expected[#expected + 1] = action.data end
            else expected = rows end
        else
            for _, group in ipairs(addon:GetPhaseRows("Paladin", spec, "PR", filters)) do
                for _, row in ipairs(group.items) do expected[#expected + 1] = row end
            end
        end
        local function identity(row)
            local option = row.matched_access_option or {}
            local source = option.source or {}
            return table.concat({row.slot, row.variant_id or row.item_id, row.stat_rank and row.stat_rank.rank or "",
                source.entity_id or source.quest_id or source.entity_name or "", row.owned_state or ""}, "/")
        end
        local index = 0
        for _, entry in ipairs(ready.entries) do
            if entry.data then
                index = index + 1
                assert(identity(entry.data) == identity(expected[index]), "Changed rank, route, or owner at row " .. index)
            end
        end
        assert(ready.rowCount == #expected and index == #expected)
    end
    check("Upgrades", function() ui:Open() end)
    check("BiS List", function() ui:SetTab("By Slot") end)
    ui:SetTab("Upgrades"); tick(); ui:SetTab("Wishlist")
    for _ = 1, 45 do tick() end
    assert(ui:GetViewKey() == "wishlist" and not (ui.renderModel and ui.renderModel.endgame))
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    assert(#budgetFailures == 0, table.concat(budgetFailures, "; "))
    return
end

local first, viewport
ui:ResetPerformanceStats()
ui:Open()
for frame = 1, 3000 do
    tick()
    completePage()
    if not first and visibleRows() > 0 then first = frame end
    if not viewport and ui:GetPerformanceStats().firstViewportMs then viewport = frame end
    if viewport and ui.guideDisplay.personal and not ui.guideStage
        and not ui.refreshScheduled and not ui.layoutScheduled and not ui.packedPaintPending then break end
end
assert(viewport and ui.renderModel.targetQuery.done, "The Guide did not finish personalizing")
assert(first == viewport, "Gear became visible in multiple paints")
local displayed, serial, bindings, pointed = ui.guideDisplay, ui.renderModelSerial, {}
for index, frame in ipairs(ui.activeRenderFrames) do
    bindings[index] = {frame = frame, token = frame.bindToken, top = frame:GetTop(), left = frame:GetLeft(),
        item = frame.iconButton and frame.iconButton.itemId}
    if not pointed and frame.boundData then pointed = frame end
end
assert(pointed); pointed:SetHovered(true)
for frame = 1, 930 do
    if frame == 901 then
        for _ = 1, 4 do
            for _, event in ipairs({"BAG_UPDATE_DELAYED", "QUEST_LOG_UPDATE", "UPDATE_FACTION", "SPELLS_CHANGED",
                "SKILL_LINES_CHANGED", "PLAYER_TALENT_UPDATE"}) do H.fireEvent(event) end
        end
    end
    tick()
    assert(ui.guideDisplay == displayed and ui.renderModelSerial == serial and pointed.hovered, "Idle Guide replaced its page or hover")
    for index, row in ipairs(ui.activeRenderFrames) do
        local fixed = bindings[index]
        assert(row == fixed.frame and row.bindToken == fixed.token and row:GetTop() == fixed.top and row:GetLeft() == fixed.left,
            "Idle row moved or rebound")
        assert((row.iconButton and row.iconButton.itemId) == fixed.item, "Idle click target changed")
    end
end
pointed:SetHovered(false)
ui:Close()
ui:Open()
assert(visibleRows() > 0, "Warm reopen lost its visible rows")
tick()
local button
for _, frame in ipairs(ui.activeRenderFrames) do
    if frame:IsVisible() and frame.iconButton and frame.boundData and frame.boundData.stat_rank then
        button = frame.iconButton
        break
    end
end
assert(button, "Warm Guide has no selectable item")
local hoverAt = milliseconds()
button:GetScript("OnEnter")(button)
local hoverTime = milliseconds() - hoverAt
button:GetScript("OnLeave")(button)
tick()
local detailsAt = milliseconds()
button:Click()
local detailsTime = milliseconds() - detailsAt
assert(ui.selectedItemData and ui.selectedItemData.matched_access_option, "Item click lost its route")
if arg[5] == "details" then
    assert(ui.frame:GetWidth() <= 900 and ui.frame:GetHeight() <= 500 and ui:IsInspectorVisible())
end
assert(#H.errors == 0, table.concat(H.errors, "\n"))
local stats, rating = ui:GetPerformanceStats(), addon.ForeverGearRating
assert((rating.fullPoolRequests or 0) == 0 and (rating.unindexedSummaryRequests or 0) == 0,
    "Opening, hovering, or selecting gear requested a full ranking")
print(string.format("%d %s %s %s: add-on load %.1f ms, login events %.1f ms, retained Lua heap %.1f MiB",
    build, payload, spec, density, loaded - start, loginTime, retained))
print(string.format("first row on frame %d, first viewport on frame %d (%.1f ms of harness time), warm reopen %.1f ms",
    first, viewport, stats.firstViewportMs, stats.warmOpenMs))
print(string.format("peak measured addon frame %.1f ms (%s), full ranking requests %d, unindexed level summaries %d",
    stats.worstFrame, stats.worstFrameWork or "unsampled", rating.fullPoolRequests or 0, rating.unindexedSummaryRequests or 0))
print(string.format("item hover %.1f ms, route click %.1f ms", hoverTime, detailsTime))
collectgarbage("collect")
print(string.format("retained after browsing %.1f MiB including simulated widgets", (collectgarbage("count") - heap) / 1024))
assert(first <= 3 and not exceeds(stats.firstViewportMs, 50), "Complete first viewport exceeded 50 ms at 60 Hz")
assert(not exceeds(math.max(stats.worstFrame, hoverTime, detailsTime), 4), "Interaction exceeded the 4 ms frame budget")
