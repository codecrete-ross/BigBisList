-- Full-catalog wheel steps and thumb jumps. The render clock is simulated;
-- timing uses the host clock when available.
local H = dofile("tests/lua_ui_harness.lua")
local fps, mode, density = tonumber(arg[1]) or 60, arg[2] or "leveling", arg[3] or "comfortable"
local controlled = arg[4] == "controlled"
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return mode == "leveling" and 49 or 60 end
H.equipped[1] = 10090
GetInventoryItemLink = function(_, slot)
    if slot == 1 then return "item:10090::::::::50:1486::1:1:12723:1:28:5253:::::" end
end
local ui = H.load("forever", true)
local addon, rating = BigBiSList, BigBiSList.ForeverGearRating
addon.DetectPlayerSpec = function() return "Retribution" end
addon:RefreshTooltipPlayerContext()
local selection, window = ui:GetSelection(), addon:GetAccountDB().profile.window
selection.class, selection.spec, selection.mode = "Paladin", "Retribution", mode
selection.phase, selection.tab = "LEVELING", "Gear Guide"
if mode == "endgame" then selection.phase, selection.tab = "PR", "By Slot" end
window.width, window.height, window.density, window.inspectorVisible = 1020, 790, density, false
addon:SetSelectedLevelingLevel(49, true)
ui:Open()
H.settle()
if ui.updateGuideButton:IsVisible() then ui.updateGuideButton:Click(); H.settle() end
local model, scroll = ui.renderModel, ui.contentScroll
local limit = scroll:GetVerticalScrollRange()
assert(model.packed and model.rowCount > 20 and limit > 1200)
local function hasBufferedRow(check)
    for _, frame in ipairs(ui.activeRenderFrames) do
        local entry = frame.__bigBisBoundRenderEntry
        if entry.data and not frame.guideIdentityOnly and check(entry) then return true end
    end
end
assert(hasBufferedRow(function(entry) return entry.top >= scroll:GetHeight() end), "No prepared buffer below")
local fixedHeaderTop = ui.contentHeaderHost:GetTop()
local function near(a, b) return math.abs(a - b) < 0.01 end

ui:ResetPerformanceStats()
local stats, scores, scans, prepared = ui:GetPerformanceStats(), 0, 0, 0
local score, scan = addon.ForeverScoring.ScoreLoadout, rating.GetGuideTargetVerdict
function addon.ForeverScoring:ScoreLoadout(...) scores = scores + 1; return score(self, ...) end
function rating:GetGuideTargetVerdict(...) scans = scans + 1; return scan(self, ...) end
local spent, fill = 0, ui.FillDataRow
function ui:FillDataRow(...)
    prepared = prepared + 1
    if controlled then spent = spent + 1.2 end
    return fill(self, ...)
end
local clock = hostClock or os.clock
debugprofilestop = controlled and function() return H.now * 1000 + spent end or function() return clock() * 1000 end

-- Exercise the actual row scripts without changing the query or opening Details.
local gesture, starred, advised
function ui:HandleEntityGesture(data) gesture = data end
function ui:ToggleWishlist(data) starred = data end
function ui:AddLevelingGearTooltip(_, data) advised = data end

local function checkDraw(offset)
    local display, pointer = assert(ui.guideDisplay)
    assert(ui.renderModel == model and display.offset == offset, "Display lagged behind the native scrollbar")
    assert(near(ui.contentHeaderHost:GetTop(), fixedHeaderTop), "Column headings moved")
    local seen, nearest = {}, math.huge
    ui:VisitListEntries(model, offset, offset + display.height, function(entry)
        if entry.bottom <= offset or entry.top >= offset + display.height then return end
        local frame = assert(display.byTop[entry.top], "Visible entry was missing")
        assert(not seen[frame] and frame:IsVisible() and ui:IsCurrentRenderFrame(frame))
        seen[frame] = true
        assert(near(frame:GetTop(), scroll:GetTop() + offset - entry.top), "Entry failed to follow native movement")
        if not entry.data then return end
        assert(frame.nameText:GetText() ~= "" and frame.iconButton.itemId == entry.data.item_id)
        assert(ui:GetRowKey(frame.boundData, entry.mode) == ui:GetRowKey(entry.data, entry.mode))
        local distance = math.abs((entry.top + entry.bottom) / 2 - offset - display.height / 2)
        if distance < nearest then nearest, pointer = distance, frame end
    end)
    if pointer then
        local icon, data = pointer.iconButton, pointer.boundData
        icon:GetScript("OnEnter")(icon)
        assert(GameTooltip:IsOwned(icon) and advised == data
            and tonumber((GameTooltip.hyperlink or ""):match("item:(%d+)")) == data.item_id)
        icon:Click()
        assert(gesture == data)
        if pointer.actionButton:IsVisible() then
            pointer.actionButton:Click()
            assert(starred == data)
        end
        icon:GetScript("OnLeave")(icon)
    end
    return display
end

local function beginFrame()
    H.now = H.now + 1 / fps
    spent = 0
end

local section, row
for _, frame in ipairs(ui.activeRenderFrames) do
    local entry = frame.__bigBisBoundRenderEntry
    if entry.kind == "section" and entry.bottom > 40 then section = section or frame end
    if entry.data and entry.bottom > 40 then row = row or frame end
end
local sectionTop, rowTop = assert(section):GetTop(), assert(row):GetTop()
local bindings = prepared
beginFrame()
if controlled then stats.timingFrame, stats.frameTime = H.now, rating:GetFrameBudget() end
scroll:SetVerticalScroll(40)
local display = checkDraw(40)
assert(display.byTop[section.__bigBisBoundRenderEntry.top] == section and near(section:GetTop() - sectionTop, 40))
assert(display.byTop[row.__bigBisBoundRenderEntry.top] == row and near(row:GetTop() - rowTop, 40))
assert(prepared == bindings, "Synchronous movement prepared detailed cells")
H.tick()

local inputs, scrollTimes, frameTimes = {}, {}, {}
for i = 1, 30 do inputs[#inputs + 1] = math.min(limit, 40 + i * 80) end
local middle = math.floor(limit / 2)
for i = 1, 12 do inputs[#inputs + 1] = middle + (i % 2 == 0 and 120 or -120) end
for _, offset in ipairs({0, limit, middle, limit, 0, limit}) do inputs[#inputs + 1] = offset end
local restarts = stats.guidePaintRestarts or 0
for _, offset in ipairs(inputs) do
    beginFrame()
    local start = clock()
    scroll:SetVerticalScroll(offset)
    scrollTimes[#scrollTimes + 1] = (clock() - start) * 1000
    checkDraw(offset)
    H.tick()
    frameTimes[#frameTimes + 1] = stats.timingFrame == H.now and stats.frameTime or 0
end
local last
ui:VisitListEntries(model, limit, limit + scroll:GetHeight(), function(entry)
    if entry.data then last = entry end
end)
assert(last and ui.guideDisplay.byTop[last.top], "Final item was unreachable")
assert((stats.guidePaintRestarts or 0) == restarts and not ui.guideStage, "Scrolling restarted the page")
for _ = 1, 120 do
    if not ui.guideDisplay.fill then break end
    beginFrame()
    H.tick()
end
assert(not ui.guideDisplay.fill, "Destination details and buffer did not settle")
assert(hasBufferedRow(function(entry) return entry.bottom <= limit end), "No prepared buffer above")
local lastFrame = ui.guideDisplay.byTop[last.top]
assert(not lastFrame.guideIdentityOnly and lastFrame.statusIcon:IsShown())
assert(scores == 0 and scans == 0 and stats.queryBuilds == 0, "Scrolling recalculated scores or rebuilt the query")
assert(#H.errors == 0, table.concat(H.errors, "\n"))
if controlled then
    local bind = ui.BindListEntry
    function ui:BindListEntry(...)
        bind(self, ...)
        error("interrupted destination bind")
    end
    local ok, message = pcall(scroll.SetVerticalScroll, scroll, 0)
    assert(not ok and message:find("interrupted destination bind", 1, true))
    ui.BindListEntry = bind
    ui:UpdateVirtualList(true)
    checkDraw(0)
end
table.sort(scrollTimes)
table.sort(frameTimes)
local percentile = math.ceil(#inputs * .95)
print(string.format("%s %s at %d FPS (%s), %d rows, %d moves, %d detail binds, %d scans, %d scores",
    mode, density, fps, controlled and "injected" or (hostClock and "host clock" or "os.clock"),
    model.rowCount, #inputs, prepared, scans, scores))
print(string.format("scroll callback p95 %.3f ms, peak %.3f ms, addon frame p95 %.3f ms, peak %.3f ms",
    scrollTimes[percentile], scrollTimes[#inputs], frameTimes[percentile], frameTimes[#inputs]))
