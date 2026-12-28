-- A clean addon load isolates the comparison work caused by the BiS List controls.
local root, mode, pinned, build, testCase = arg[1] or ".", arg[2] or "endgame", arg[3], arg[4] or "71346", arg[5]
local H = dofile("tests/lua_ui_harness.lua")
local menu, options = dofile("tests/lua_dropdown_client.lua")(pinned)
if testCase == "roster" then
    UIParent:SetSize(396, 900)
    UIParent:SetScale(.8)
    H.fontSizes = {GameFontHighlight = 14, GameFontNormal = 14}
end
local displayFixture
if testCase == "ordered-routes" or testCase == "ordered-modes" then
    displayFixture = dofile("tests/fixtures/forever_plan28_display.lua")
    for id, name in pairs(displayFixture.names) do
        if tonumber(id) then H.itemNames[tonumber(id)] = name end
    end
end
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return mode == "leveling" and 36 or 60 end
UnitGUID = function() return "Player-1-Plan28" end

local unreadable = {}
local defense, openedLink = 125
issecretvalue = function(value) return value == unreadable end
UnitDefenseSkill = function() return 300, defense end
SetItemRef = function(link) openedLink = link end
local restoreLevelingAdvice = testCase == "reload-leveling-row-advice"
local coldAvailableOpen = testCase == "cold-available-open"
if testCase == "reload-top-three" or testCase == "reload-row-advice" or testCase == "reload-available"
    or testCase == "reload-dungeons" or restoreLevelingAdvice then
    BigBiSListCharDB = {forever = dofile(assert(arg[6]))}
end
local ui = H.loadForeverPackage(root)
local addon, rating = BigBiSList, BigBiSList.ForeverGearRating
H.usePaladinReferenceTalents("Protection")
H.fireEvent("ADDON_LOADED", "BigBiSList")
H.fireEvent("PLAYER_LOGIN")
addon:SetContentMode(mode)
addon:SetSelection("Paladin", "Protection", "PR", mode == "leveling" and "Gear Guide" or "By Slot")
if displayFixture or testCase == "save-available" or testCase == "save-row-advice" then
    addon:GetCharacterDB().recommendationSources = {PR = "combined"}
end
if coldAvailableOpen then
    local view = ui:GetViewState("By Slot")
    view.availableNow, view.topThree = true, true
end
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 960, 700, false
-- This walk isolates passive controls. Hold only the request boundary,
-- including while toggling Available now. Release the actual automatic
-- worker after the cold first-paint checks below. Other integration replays
-- run with normal scheduling from the first event.
local schedule, queued = ui.ScheduleRemainingGear
function ui:ScheduleRemainingGear(scope)
    if scope.totals.remaining > 0 then queued = scope end
end
local function unverified(model)
    local function notice(text)
        return text and text:match("^%d+ unverified") and text:find("Turn off Available now",1,true)
    end
    if notice(model.resultText) then return true end
    for _,entry in ipairs(model.entries) do
        if entry.kind=="note" and notice(entry.text) then return true end
    end
end
local counts = {requests = 0, jobs = 0, scores = 0, writes = 0}
local function count(object, name, bucket)
    local original = assert(object[name], name)
    object[name] = function(...)
        counts[bucket] = counts[bucket] + 1
        return original(...)
    end
end
for _, name in ipairs({"GetGuideTargetVerdict", "CompareTooltipItem", "CompareOnce", "GetLiveLevelingSwap"}) do
    count(rating, name, "requests")
end
count(addon.ForeverScoring, "ScoreLoadout", "scores")
count(rating, "SaveAdvice", "writes")
local tag = rating.TagWork
function rating:TagWork(job, owner, ...)
    if owner == "saved comparison" then counts.writes = counts.writes + 1 end
    if owner:find("comparison", 1, true) or owner == "reference row advice" then counts.jobs = counts.jobs + 1 end
    return tag(self, job, owner, ...)
end

local function noComparisons(action)
    assert(counts.requests == 0 and counts.jobs == 0 and counts.scores == 0 and counts.writes == 0,
        ("%s triggered %d comparison requests, %d jobs, %d scores and %d writes")
        :format(action, counts.requests, counts.jobs, counts.scores, counts.writes))
end
local function line()
    local guide = assert(ui.statPriority, "Missing stat priority control")
    assert(guide:IsVisible() and ui.tabBar:IsVisible(), "The priority line must appear above the list")
    local _, _, _, height = H.rect(guide)
    local _, selectorY = H.rect(ui.specDropdown)
    local _, guideY = H.rect(guide)
    local _, tabY, _, tabHeight = H.rect(ui.tabBar)
    assert(selectorY > guideY + height and (guideY > tabY + tabHeight or tabY >= ui.specDropdown:GetTop()), "The priority line overlaps the selectors or tabs")
    local spec = ui:GetSelection()
    assert(guide.icon:IsVisible() and guide.icon.texture and guide.icon.texture == addon:GetSpecIcon(spec.class, spec.spec),
        "Missing specialization artwork")
    assert(guide.spec:IsVisible() and guide.spec:GetText() == spec.spec)
    assert(guide.backdropColor[1] < .06 and guide.backdropBorderColor[1] > guide.backdropColor[1]
        and guide.backdropBorderColor[1] < .5, "Missing inset or subtle border")
    local values = {guide.spec:GetText()}
    local buttonX, buttonY = H.rect(guide.button)
    local guideX, _, guideWidth = H.rect(guide)
    local specX, _, specWidth = H.rect(guide.spec)
    local iconX, _, iconWidth = H.rect(guide.icon)
    assert(iconX >= guideX and iconX + iconWidth <= specX and specX + specWidth <= buttonX)
    if testCase == "roster" then assert(guideWidth < 396, "Narrow panel not exercised") end
    local bottom = guideY + height
    for _, row in ipairs(guide.rows) do
        if row.purpose:IsVisible() then
            local x, y, w, h = H.rect(row.purpose)
            local sx, sy, sw, sh = H.rect(row.stats)
            assert(row.stats:IsVisible() and row.stats:GetText() ~= "" and row.stats.fontTemplate == "GameFontHighlight")
            assert(row.purpose.textColor[2] == .81 and row.stats.textColor[2] == .94, "Missing gold and ivory styling")
            local stacked = y + h <= buttonY
            assert((stacked or x >= specX + specWidth) and sx >= x + w
                and sx + sw <= (stacked and guideX + guideWidth or buttonX) and y + h <= bottom + 1
                and sy + sh <= bottom + 1 and sy + sh - row.stats:GetStringHeight() >= guideY,
                "Overlapping stat panel for " .. spec.class .. "/" .. spec.spec)
            bottom = sy + sh - row.stats:GetStringHeight()
            values[#values + 1] = row.purpose:GetText()
            values[#values + 1] = row.stats:GetText()
        else
            assert(not row.stats:IsVisible(), "Stale priority row")
        end
    end
    assert(#values >= 3 and guide.button:IsVisible())
    if guide.expanded then
        local _, y, _, h = H.rect(guide.details)
        assert(y + h <= bottom + 1, "Spec guide overlaps the priority rows")
    end
    return table.concat(values, " ")
end

local levelingAdviceItem = 3836 -- Green Iron Helm
local function levelingAdviceRow()
    for _, frame in ipairs(ui.activeRenderFrames) do
        if frame:IsVisible() and frame.boundData and frame.boundData.stat_identity == tostring(levelingAdviceItem) then
            return frame
        end
    end
    error("The saved Leveling pick is missing from the viewport")
end

local function checkLevelingAdvice(stage)
    local query = ui.renderModel.targetQuery
    assert(query.validatedRestore and query.savedPersonal, stage .. " did not validate the saved Leveling page")
    local icon = levelingAdviceRow().iconButton
    assert(icon:IsVisible())
    icon:GetScript("OnEnter")(icon)
    assert(GameTooltip:IsVisible() and GameTooltip:GetOwner() == icon, stage .. " lost the Leveling tooltip")
    local text = table.concat(H.tooltipSectionLines(GameTooltip), "\n")
    assert(text:find("Survivability upgrade", 1, true)
        and not text:find("Saved upgrade advice is unavailable.", 1, true),
        stage .. " hid the completed Leveling comparison: " .. text)
    icon:GetScript("OnLeave")(icon)
    noComparisons(stage)
end

local savedLevelingPage
if testCase == "save-leveling-row-advice" then
    local queue = rating.QueuePreparedPage
    function rating:QueuePreparedPage(owned, key, page, inputs, ...)
        if ui:GetSelection().tab == "Gear Guide" and page.packagedRowsOnly and page.slots and page.slots.Head then
            savedLevelingPage = {owned = owned, key = key, page = page, inputs = inputs}
        end
        return queue(self, owned, key, page, inputs, ...)
    end
end

local first
local publish = ui.PublishGuidePage
function ui:PublishGuidePage(page)
    publish(self, page)
    local model = self.renderModel
    local dungeonRestore = testCase == "reload-dungeons" and self:IsDungeonView() and model and model.complete
    local availableTable = coldAvailableOpen and model and model.endgameDisplay
    if availableTable then
        assert(self.stickyHeaderMode == "phase", "Available now lost its table")
        self:VisitListEntries(model, 0, math.huge, function(entry)
            assert(not entry.availableAction, "Cold Available now claimed an unverified opportunity")
            if entry.kind == "row" then
                assert(not model.complete and entry.data.published_pick, "Unverified item passed Available now")
            end
        end)
        if model.complete then
            assert(unverified(model),
                "Cold Available now lost the pending count and check action")
        end
        noComparisons("Available now cold draw")
    end
    if not first and model and ((model.rowCount or 0) > 0 or dungeonRestore or availableTable) and self.statPriority then
        noComparisons("first draw")
        first = line()
        if restoreLevelingAdvice then checkLevelingAdvice("First saved Leveling hover") end
    end
end
SlashCmdList.BIGBISLIST("")
H.settle()
noComparisons("cold open")
assert(first and first:find("Protection", 1, true), "First visible gear draw lacked the selected spec guidance")
if coldAvailableOpen then
    local model = assert(ui.renderModel)
    assert(model.complete and model.rowCount == 0 and unverified(model) and ui.topThreeButton:IsVisible()
        and ui:GetViewState().topThree and ui:GetViewState().availableNow, "Cold Available now did not retain its saved controls")
    local check = assert(queued, "Cold open did not request background advice")
    assert(ui.checkUpgradesButton:IsVisible() and ui.checkUpgradesButton:IsEnabled()
        and ui.checkUpgradesButton.label:GetText() == "Compare remaining"
        and ui.adviceHint:GetText():find("0/"..check.totals.remaining.." compared",1,true),
        "Available now lost its explicit check action")
    coldAvailableOpen = false
    ui.ScheduleRemainingGear = schedule
    local original = addon.ForeverScoring.ScoreLoadout
    function addon.ForeverScoring:ScoreLoadout(...)
        assert(rating.work and rating.work.owner=="Compare remaining","Unattributed comparison")
        return original(self,...)
    end
    ui:ScheduleRemainingGear(check)
    H.settle()
    assert(#H.errors==0 and counts.requests>0 and counts.scores>0 and check.totals.remaining==0 and not check.job)
    assert(ui.currentWorkspaceTarget.request.upgradeScope==check and not ui.checkUpgradesButton:IsEnabled())
    ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
        if entry.kind=="row" then
            local key = entry.data.stat_identity or entry.data.variant_id or tostring(entry.data.item_id)
            assert(check.states[key]=="compared" and entry.availableAction and entry.availableAction.gain>0)
        end
    end)
    if check.totals.held>0 then assert(unverified(ui.renderModel)) end
    print("Plan 28 Available now cold open and Top 3 retained zero passive comparisons",
        "automatic",counts.requests,counts.scores,check.totals.compared,check.totals.held)
    return
end
if displayFixture then
    return dofile("tests/replay_forever_plan28_routes.lua")({
        harness = H, ui = ui, mode = mode, menu = menu, options = options,
        noComparisons = noComparisons, priorityLine = line, fixture = displayFixture, crossMode = testCase == "ordered-modes",
    }, assert(arg[6]), arg[7] == "direct")
end

if testCase == "leveling-hover" then
    assert(mode == "leveling")
    ui:Close()
    SlashCmdList.BIGBISLIST("")
    H.settle()

    local function hover(itemId, check)
        local frame
        for _, row in ipairs(ui.activeRenderFrames) do
            if row:IsVisible() and row.boundData and row.boundData.item_id == itemId then frame = row; break end
        end
        local icon = assert(frame and frame.iconButton, "The expected Leveling item is not visible")
        assert(frame.boundMode == "leveling" and icon:IsVisible())
        local function verify(stage)
            assert(GameTooltip:IsVisible() and GameTooltip:GetOwner() == icon, stage .. " lost the item tooltip owner")
            check(frame.boundData, table.concat(H.tooltipSectionLines(GameTooltip), "\n"))
            noComparisons(stage)
        end
        icon:GetScript("OnEnter")(icon)
        verify("First Leveling hover")
        H.settle()
        verify("Settled Leveling hover")
        icon:GetScript("OnLeave")(icon)
    end
    local function reference(data, text)
        assert(data.targetVerdict.reference and not data.exactLookup and not data.catalogOnly)
        assert(text:find("Guide pick for Protection", 1, true), "Leveling hover omitted the guide pick: " .. text)
        assert(text:find("Saved upgrade advice is unavailable.", 1, true)
            and not text:find("Damage stats unavailable", 1, true), "Leveling hover lost its cold advice status: " .. text)
    end
    hover(3836, reference) -- Green Iron Helm
    H.modifiers.alt = true
    hover(3836, reference)
    H.modifiers.alt = false

    local search = ui.searchBox
    search:SetFocus()
    search:SetText("item:287011") -- Guise of Battle, catalog only at this level.
    search:GetScript("OnTextChanged")(search, true)
    search:GetScript("OnEnterPressed")(search)
    H.settle()
    assert(ui.renderModel.exactSearch and ui.renderModel.rowCount == 1, "Exact catalog lookup lost the item")
    hover(287011, function(data, text)
        assert(data.exactLookup and data.stat_identity == "287011" and data.stat_rank.status == "incompatible"
            and data.lookupReason == "Only known source · Trade or Auction House")
        assert(text:find("stats unavailable", 1, true) and not text:find("Guide pick", 1, true),
            "Exact catalog lookup was presented as a guide pick: " .. text)
    end)
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    noComparisons("Leveling reference and exact catalog hovers")
    print("Plan 28 Leveling reference and exact catalog hovers: 0 requests, 0 jobs, 0 scores, 0 writes")
    return
end

local function writeFixture(fixture)
    local function serialize(value)
        if type(value) == "string" then return ("%q"):format(value) end
        if type(value) ~= "table" then return tostring(value) end
        local fields = {}
        for key, field in pairs(value) do
            fields[#fields + 1] = "[" .. serialize(key) .. "]=" .. serialize(field)
        end
        return "{" .. table.concat(fields, ",") .. "}"
    end
    local file = assert(io.open(assert(arg[6]), "w"))
    file:write("return " .. serialize(fixture))
    assert(file:close())
end

if testCase == "save-leveling-row-advice" then
    local saved = assert(savedLevelingPage, "The Leveling Guide did not prepare a save")
    assert(saved.owned == ui.currentOwned)
    local context = ui.renderModel.targetQuery.context
    local verdict = rating:GetGuideTargetVerdict(levelingAdviceRow().boundData, context.packagedFrom or context,
        addon:GetTooltipPlayerContext(), saved.owned)
    assert(verdict.swap, "The fixture needs a completed comparison")
    local matches = 0
    for _, row in ipairs(saved.page.slots.Head.rows) do
        if row.stat_identity == tostring(levelingAdviceItem) then
            row.targetVerdict = verdict
            matches = matches + 1
        end
    end
    assert(matches == 1, "The saved page needs one exact match")
    -- Simulate a completed personal page from before the passive Guide used packaged rows.
    saved.page.packagedRowsOnly, saved.inputs.packagedRowsOnly = nil, nil
    assert(rating:SavePreparedPage(saved.owned, saved.key, saved.page, saved.inputs, function() return true end))
    local char = addon:GetCharacterDB()
    writeFixture({defaultsVersion = char.defaultsVersion, viewState = char.viewState,
        recommendationSources = char.recommendationSources, guideComparisons = char.guideComparisons})
    return
elseif restoreLevelingAdvice then
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    checkLevelingAdvice("Settled saved Leveling hover")
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    print("Plan 28 first and settled Leveling hover retained completed advice with zero comparisons")
    return
end

local function checkAvailable(initial, full, top)
    local expectation, stage, publications
    local priorPublish = ui.PublishGuidePage
    local function membership(model, expected, when)
        local found = {}
        ui:VisitListEntries(model, 0, math.huge, function(entry)
            if entry.kind == "row" then
                local row = assert(entry.data)
                local key = row.stat_identity or row.variant_id or tostring(row.item_id)
                if expected and not next(expected) then
                    assert(row.published_pick and not entry.availableAction and not found[key],
                        when .. " mislabeled or duplicated an unresolved choice")
                elseif expected then
                    assert(expected[key], when .. " included " .. row.name .. " without exact saved availability")
                    assert(not found[key], when .. " duplicated available item " .. row.name)
                    assert((row.addonAlternative == true) == (expected[key] == "alternative"),
                        when .. " lost the authored or Addon alternative label for " .. row.name)
                    assert(entry.availableAction, when .. " lost the acquisition action for " .. row.name)
                end
                found[key] = true
            end
        end)
        if expected and not next(expected) then
            if model.complete then
                assert(not next(found) and unverified(model),
                    when .. " unverified choices should remain in the full list with an explicit notice")
            end
        elseif expected then
            for key in pairs(expected) do assert(found[key], when .. " lost available item " .. key) end
        else
            assert(next(found), when .. " lost the unfiltered table")
        end
    end
    function ui:PublishGuidePage(page)
        local serial = self.renderModelSerial
        priorPublish(self, page)
        if stage and self.renderModelSerial ~= serial and page.model.endgameDisplay then
            publications = publications + 1
            membership(self.renderModel, expectation, stage .. " publication " .. publications)
            noComparisons(stage .. " first draw")
        end
    end
    local function click(button, expected, label)
        assert(button:IsVisible(), label .. " control is hidden")
        expectation, stage, publications = expected, label, 0
        button:Click()
        H.settle()
        assert(publications > 0, label .. " did not publish")
        membership(ui.renderModel, expected, label .. " settled")
        assert(#H.errors == 0, table.concat(H.errors, "\n"))
        noComparisons(label .. " settled")
        stage = nil
    end
    membership(initial, nil, "Initial list")
    click(ui.upgradesViewButton, full, "Available now first")
    click(ui.topThreeButton, top, "Top 3 with Available now active")
    click(ui.topThreeButton, full, "Full table with Available now active")
    click(ui.upgradesViewButton, nil, "Cleared Available now")
    click(ui.topThreeButton, nil, "Top 3 first")
    click(ui.upgradesViewButton, top, "Available now with Top 3 active")
    click(ui.upgradesViewButton, nil, "Cleared Available now with Top 3 active")
end

if testCase == "cold-available" or testCase == "save-available" or testCase == "reload-available" then
    local authoredKey, alternativeKey = "280045", "13386:0:0:0:1:13028"
    local target = assert(ui.currentWorkspaceTarget)
    local request = assert(target.request)
    if testCase == "save-available" then
        local data, owned, selection = assert(request.data), target.owned, target.selection
        local gear = rating:GetGuideContext(selection.class, selection.spec, "PR", 60, target.filters.race, target.filters.faction)
        gear = rating:PackagedGuideContext(rating:ForPurpose(gear, target.filters.purpose) or gear)
        local back = assert(rating:GetPackedGuide(gear).Back)
        local filters = {}
        for key, value in pairs(target.filters) do filters[key] = value end
        filters.class, filters._guideTarget, filters._guideMarket = gear.class, true, addon:GetGuideMarket(gear.faction)
        local alternative = assert(addon:GetPackedGuideRow(gear, "Back", assert(back.indices.lookup[alternativeKey]), filters, true, 60))
        local authored
        for _, row in ipairs(data.rows) do
            assert(row.stat_identity ~= alternativeKey, "Expected a packaged-only alternative")
            if row.stat_identity == authoredKey then authored = row end
        end
        assert(authored and authored.published_pick and alternative.stat_identity == alternativeKey)
        local evidence = {}
        for _, row in ipairs({authored, alternative}) do
            local action = {}
            for key, value in pairs(row) do action[key] = value end
            action.hasCurrent, action.planner_swap = true, {delta = 2}
            evidence[#evidence + 1] = action
        end
        local actions = ui:GetNextUpgradeActions(evidence, target)
        assert(#actions == 2, "Fixture requires two available saved actions")
        local page = {rows = data.rows, actions = actions, gains = data.gains, workspaceKey = target.key, shortlistRows = true}
        assert(rating:SavePreparedPage(owned, request.key, page, request.savedInputs, function() return true end))
        local char = addon:GetCharacterDB()
        writeFixture({defaultsVersion = char.defaultsVersion, viewState = char.viewState,
        recommendationSources = char.recommendationSources, guideComparisons = char.guideComparisons})
    elseif testCase == "reload-available" then
        assert(ui:GetRecommendationSource("PR") == "combined", "Available now lost its saved source")
        assert(request.validatedRestore, "Partial availability did not restore through the saved-page reader")
        checkAvailable(ui.renderModel, {[authoredKey] = "authored"},
            {[authoredKey] = "authored", [alternativeKey] = "alternative"})
    else
        assert(request.data.packagedRowsOnly, "Cold fixture unexpectedly has saved actions")
        checkAvailable(ui.renderModel, {}, {})
    end
    print("Plan 28 Available now", testCase, "zero passive comparisons")
    return
end

if testCase == "save-row-advice" or testCase == "reload-row-advice" then
    local icon, data
    for _, row in ipairs(ui.activeRenderFrames) do
        if row:IsVisible() and row.boundData and row.boundData.published_pick then
            icon, data = row.iconButton, row.boundData
            break
        end
    end
    assert(icon and icon:IsVisible(), "Published row has no item tooltip")
    local text = "Saved Plan 28 purpose line"
    if testCase == "save-row-advice" then
        local owned, player, selection = ui.currentOwned, addon:GetTooltipPlayerContext(), ui:GetSelection()
        local scope = assert(rating:AdviceScope(owned, player))
        local key = rating:SavedInputKey("reference row", selection.class, selection.spec, selection.phase,
            data.purposeLabel, data.slot, data.item_id, data.item_link,
            data.variant_id or data.stat_rank and data.stat_rank.item and data.stat_rank.item.key or tostring(data.item_id),
            rating:SavedItemEffectKey(data.item_id, data.item_link))
        local presentation = addon.Widgets:TooltipPresentation()
        presentation:AddLine(text, 1, 1, 1, false)
        local inputs = {native = {}, quests = {}, recipes = {}, standings = {}, progression = ui:GetProgressionCacheKey()}
        assert(rating:SaveAdvice(owned, scope, key, {normal = presentation.lines, expanded = presentation.lines},
            inputs, function() return true end))
        local char = addon:GetCharacterDB()
        char.guideComparisons.views = {}
        writeFixture({defaultsVersion = char.defaultsVersion, viewState = char.viewState,
        recommendationSources = char.recommendationSources, guideComparisons = char.guideComparisons})
    else
        icon:GetScript("OnEnter")(icon)
        H.settle()
        assert((ui:GetPerformanceStats().adviceRestored or 0) > 0, "The published row did not validate its saved advice")
        assert(table.concat(H.tooltipSectionLines(GameTooltip), "\n"):find(text, 1, true), "The published row lost its saved advice")
        assert(#H.errors == 0, table.concat(H.errors, "\n"))
        noComparisons("Saved row hover")
        print("Plan 28 Pre-Raid restored valid row advice through the item tooltip with zero comparisons")
    end
    return
end

if testCase == "save-top-three" then
    ui.bisPurposeDropdown.clickCover:Click()
    options.threat:Click()
    H.settle()
    assert(line():find("Threat", 1, true))
    ui.topThreeButton:Click()
    H.settle()
    noComparisons("Saving Top 3")
    local char = addon:GetCharacterDB()
    writeFixture({defaultsVersion = char.defaultsVersion, viewState = char.viewState})
    return
elseif testCase == "reload-top-three" then
    assert(first:find("Threat", 1, true) and line() == first, "Saved priority changed between first draw and settlement")
    assert(ui:GetViewState().topThree and ui.topThreeButton:IsVisible(), "Top 3 preference was lost across processes")
    local retained
    ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
        if entry.kind == "section" and (entry.displayTitle or entry.title):find("Worn", 1, true) then retained = true end
    end)
    assert(retained, "Restored Top 3 did not draw its worn headings")
    local otherMode = mode == "leveling" and ui.phaseButtons.PR or ui.levelingModeButton
    otherMode:Click()
    H.settle()
    assert(not ui:GetViewState().topThree, "The other mode inherited the Top 3 preference")
    noComparisons("Top 3 preference reload")
    print("Plan 28 Top 3 survived a fresh process and stayed specific to its mode")
    return
end
local function selectPurpose(purpose)
    assert(ui.bisPurposeDropdown:IsVisible())
    if not menu:IsVisible() or menu.dropdown ~= ui.bisPurposeDropdown then ui.bisPurposeDropdown.clickCover:Click() end
    local choice = assert(options[purpose], "Purpose missing from the menu")
    choice:Click()
    H.settle()
    noComparisons(purpose)
    return line()
end
local threat = selectPurpose("threat")
assert(threat:find("Threat", 1, true) and threat:find(mode == "leveling" and "Strength" or "Expertise", 1, true))
selectPurpose("__clear")
local survival = selectPurpose("survival")
assert(survival:find("Survivability", 1, true) and survival:find(mode == "leveling" and "Armor" or "440", 1, true))
assert(survival ~= threat and not survival:find("Spell Power", 1, true))
local both = selectPurpose("threat")
local rows = ui.statPriority.rows
assert(rows[1].purpose:GetText() == "Survivability" and rows[2].purpose:GetText() == "Threat"
    and rows[2].stats:IsVisible() and not rows[2].stats:GetText():find("440", 1, true))
assert(not both:find("›", 1, true), "Invented a Protection priority order")
if mode == "endgame" then
    assert(rows[1].stats:GetText():find("|cffffd36a440|r for raid crit protection", 1, true))
    assert(rows[2].stats:GetText() == "Hit and Expertise  |cffe6b657·|r  Spell Power and Crit")
    ui.statPriority.button:Click()
    H.settle()
    local body = ui.statPriority.details.body:GetText()
    assert(body:find("Current 425 Defense", 1, true) and body:find("reliable attacks", 1, true))
    ui.statPriority.button:Click()
    H.settle()
end
assert(selectPurpose("threat") == survival, "Purpose removal left a stale stat row")
assert(#H.errors == 0, table.concat(H.errors, "\n"))
print("Plan 28 " .. mode .. " priority cold open and purpose changes: 0 requests, 0 jobs, 0 scores, 0 writes")
local function pickOption(control, value)
    if not menu:IsVisible() or menu.dropdown ~= control then control.clickCover:Click() end
    assert(options[value], "Missing menu choice " .. value):Click()
    H.settle()
end

if testCase == "save-dungeons" or testCase == "reload-dungeons" then
    if testCase == "save-dungeons" then pickOption(ui.groupDropdown, "dungeons") end
    assert(ui:IsDungeonView() and not ui:GetDungeonFocus() and ui.renderModel.complete, "Dungeons summary did not restore")
    local seen
    ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
        if entry.dungeon and entry.dungeon.count > 0 then seen = true; return false end
    end)
    assert(seen, "Restored Dungeons lost its ranked upgrade rows")
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    noComparisons("Dungeons preference " .. testCase)
    if testCase == "save-dungeons" then
        local char = addon:GetCharacterDB()
        writeFixture({defaultsVersion = char.defaultsVersion, viewState = char.viewState,
        recommendationSources = char.recommendationSources, guideComparisons = char.guideComparisons})
    end
    print("Plan 28 Dungeons", testCase, "zero passive comparisons")
    return
end

local function setLevel(level)
    local input = ui.levelInput
    assert(input:IsVisible())
    input:SetText(tostring(level))
    input:GetScript("OnEnterPressed")(input)
    H.settle()
end

-- Exercise the source-bound priorities in both modes through the class, spec
-- and level controls. No personal comparison data is installed in this run.
if testCase == "roster" then
    selectPurpose("__clear")
    if mode == "endgame" then
        local getPurpose = rating.GetEndgamePurpose
        rating.GetEndgamePurpose = function() return "damage", "Damage" end
        ui:LayoutStatPriorityLine(0)
        local row = ui.statPriority.rows[1]
        assert(row.purpose:GetText() == "General")
        local text = row.stats:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        assert(text == BigBiSListData.forever_spec_guides["Paladin/Protection"].pre_raid.default)
        rating.GetEndgamePurpose = getPurpose
        ui:LayoutStatPriorityLine(0)
    end
    local checked = 0
    for _, class in ipairs(addon:GetClassSpecIndex().classNames) do
        for _, entry in ipairs(addon:GetClassSpecIndex().specsByClass[class]) do
            local spec = entry.name
            if ui:GetSelection().class ~= class or ui:GetSelection().spec ~= spec then pickOption(ui.specDropdown, class.."/"..spec) end
            for _, level in ipairs(mode == "leveling" and {5, 15, 30, 52} or {60}) do
                if mode == "leveling" then setLevel(level) end
                local text = line()
                assert(text:find(spec, 1, true), class .. "/" .. spec .. "/" .. level)
                if mode == "leveling" and class == "Shaman" and spec == "Enhancement" then
                    assert(text:find("mana conversions", 1, true), "Canonical Enhancement rule disappeared")
                end
                local profile = BigBiSListData.forever_spec_guides[class .. "/" .. spec]
                local purpose = ui:GetBisPurpose(ui:GetSelection())
                local panel = profile.panel.pre_raid
                local band = level < 10 and "1" or level < 20 and "10" or level < 40 and "20" or "40"
                local expected = mode == "leveling" and (profile.panel.leveling[band] or profile.panel.leveling.default)
                    or panel[purpose] or panel.default
                local shown = ui.statPriority.rows[1].stats:GetText()
                local plain = shown:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                local last = 0
                for _, group in ipairs(expected.groups) do
                    local start, finish = plain:find(group, last + 1, true)
                    assert(start, "Missing leading priority " .. group .. " in " .. plain)
                    last = finish
                end
                for _, cap in ipairs(expected.extra or {}) do assert(plain:find(cap, 1, true), cap) end
                assert(select(2, shown:gsub("|cffe6b657›|r", "")) == (expected.ordered and #expected.groups - 1 or 0))
                if mode == "endgame" and spec == "Fury" then
                    assert(shown == "Weapon Skill |cffffd36a305|r  |cffe6b657›|r  Hit |cffffd36a9%|r  |cffe6b657›|r  Crit",
                        "Wrong visible Fury priorities")
                end
                ui.statPriority.button:Click()
                H.settle()
                assert(line() == text, "Expanding Spec guide changed the priorities")
                local details = ui.statPriority.details
                local body = details.body:GetText()
                local rules = mode == "leveling" and profile.leveling or profile.pre_raid
                local full = mode == "leveling" and (profile.leveling_milestones[band] or rules.default)
                    or rules[purpose] or rules.default
                assert(details.body:IsVisible() and body:find(full, 1, true) and body:find("Wowhead", 1, true))
                assert(details.scroll:GetHeight() + details.scroll:GetVerticalScrollRange() >= details.body:GetStringHeight())
                if class ~= "Paladin" then assert(not body:find(" · Current ", 1, true)) end
                ui.statPriority.button:Click()
                H.settle()
                noComparisons(class .. "/" .. spec .. "/" .. level)
                for _, item in ipairs(ui:GetPurposeMenuItems(ui:GetSelection())) do
                    selectPurpose(item.value)
                    local cell = ui.statPriority.rows[1]
                    local purposePanel = mode == "leveling" and (profile.panel.leveling[item.value]
                        or profile.panel.leveling[band] or profile.panel.leveling.default) or panel[item.value] or panel.default
                    assert(cell.purpose:GetText() == item.text and cell.stats:GetText():gsub("|c%x%x%x%x%x%x%x%x", "")
                        :gsub("|r", ""):find(purposePanel.groups[1], 1, true), "Incorrect purpose-specific leading stat")
                    selectPurpose("__clear")
                end
                checked = checked + 1
            end
        end
    end
    assert(checked == (mode == "leveling" and 112 or 28) and #H.errors == 0)
    print("Plan 28 roster", mode, checked)
    return
end

ui.contentScroll:SetVerticalScroll(math.min(140, ui.contentScroll:GetVerticalScrollRange()))
H.settle()
local selected
for _, frame in ipairs(ui.activeRenderFrames) do
    if frame:IsVisible() and frame.boundData and frame:GetScript("OnMouseUp") then selected = frame; break end
end
assert(selected, "Missing visible item row for Spec guide return")
selected:GetScript("OnMouseUp")(selected, "LeftButton")
H.settle()
local position, selectedKey = ui.contentScroll:GetVerticalScroll(), assert(ui.selectedRowKey)
ui.statPriority.button:Click()
H.settle()
noComparisons("Spec guide expansion")
local details = assert(ui.statPriority.details)
assert(details:IsVisible() and details.body:GetText():find("Wowhead", 1, true))
assert(details.links[1] and details.links[1]:IsVisible())
details.links[1]:Click()
assert(openedLink == details.links[1].target.link:match("|H([^|]+)|h") or openedLink == details.links[1].target.link)
if mode == "endgame" then
    assert(details.body:GetText():find("Current 425 Defense", 1, true))
    defense = unreadable
    H.fireEvent("COMBAT_RATING_UPDATE")
    H.settle()
    assert(not details.body:GetText():find("425 Defense", 1, true)
        and details.body:GetText():find("440 Defense", 1, true)
        and details.body:GetText():find("Current unavailable", 1, true))
    defense = 150
    H.fireEvent("SKILL_LINES_CHANGED")
    H.settle()
    assert(details.body:GetText():find("Current 450 Defense", 1, true))
    defense = unreadable
    H.fireEvent("PLAYER_REGEN_DISABLED")
    H.settle()
    assert(details.body:GetText():find("Current unavailable", 1, true) and line():find("440", 1, true))
    defense = 150
    H.fireEvent("PLAYER_REGEN_ENABLED")
    H.settle()
end
ui.statPriority.button:Click()
H.settle()
assert(ui.selectedRowKey == selectedKey and math.abs(ui.contentScroll:GetVerticalScroll() - position) < 1)
assert(not details:IsVisible() and not ui.statPriority.watching)
noComparisons("Spec guide return")
if ui.inspectorExclusive then
    assert(ui.detailsBackButton:IsVisible() and not ui.contentRegion:IsVisible())
    ui.detailsBackButton:Click()
    H.settle()
    assert(ui.contentRegion:IsVisible() and not ui:IsInspectorVisible())
    assert(ui.selectedRowKey == selectedKey and math.abs(ui.contentScroll:GetVerticalScroll() - position) < 1)
    noComparisons("Return to slot rankings")
end

if mode == "endgame" then
    pickOption(ui.specDropdown, "Warrior/Protection")
    ui.statPriority.button:Click()
    H.settle()
    local reference = ui.statPriority.details.body:GetText()
    assert(reference:find("Wowhead", 1, true) and not reference:find("Current", 1, true))
    ui.statPriority.button:Click()
    H.settle()
    pickOption(ui.specDropdown, "Warlock/Demonology")
    ui.statPriority.button:Click()
    H.settle()
    local body = ui.statPriority.details.body:GetText()
    assert(body:find("Felcloth Gloves · Shadow Realistic", 1, true)
        and body:find("Inferno Gloves · Fire Realistic", 1, true), "The published Demonology build split is missing")
    local gloveLinks = {}
    for _, button in ipairs(ui.statPriority.details.links) do
        if button:IsVisible() and button.target.name:find("Gloves", 1, true) then
            button:Click()
            gloveLinks[button.target.name] = openedLink
        end
    end
    assert(gloveLinks["Felcloth Gloves"] == "item:18407" and gloveLinks["Inferno Gloves"] == "item:18408")
    ui.statPriority.button:Click()
    H.settle()
    pickOption(ui.specDropdown, "Paladin/Protection")
end
assert(ui.topThreeButton:IsVisible() and ui:GetViewState().topThree ~= true)
ui.topThreeButton:Click()
H.settle()
noComparisons("Top 3 toggle")
assert(ui:GetViewState().topThree == true)
local function slots()
    local model = assert(ui.renderModel)
    local result = {}
    ui:VisitListEntries(model, 0, math.huge, function(entry)
        if entry.kind == "section" then
            result[entry.sectionKey] = {title = entry.displayTitle or entry.title, entry = entry, picks = {}, seen = {}}
        elseif entry.kind == "row" then
            local slot = assert(result[entry.sectionKey], "Pick lost its slot heading")
            local row = entry.data
            local id = assert(row.stat_identity or row.variant_id or row.item_id)
            assert(not slot.seen[id], "Duplicate pick " .. id)
            slot.seen[id] = true
            slot.picks[#slot.picks + 1] = row
        end
    end)
    return result
end
local top = slots()
local populated
for _, slot in pairs(top) do
    assert(slot.title:find("Worn", 1, true))
    assert(#slot.picks <= 3 and slot.entry.compareSlot)
    if #slot.picks > 0 then populated = true end
end
assert(populated, "Top 3 did not publish any gear")
if mode == "leveling" then
    -- Give the naturally eligible Chest rows a shared packaged rank. The
    -- actual filter, header, tie expansion, and display sort still run.
    local targetPage, placement = rating.GetGuideTargetPage, rating.GetPackedGuideEntry
    function rating:GetGuideTargetPage(data, level, purpose)
        if data and data.slot == "Chest" and purpose == "picks" then purpose = nil end
        return targetPage(self, data, level, purpose)
    end
    function rating:GetPackedGuideEntry(context, slot, ...)
        local entry, indexed = placement(self, context, slot, ...)
        if entry and entry.rank and slot == "Chest" then entry.rank = 1 end
        return entry, indexed
    end
    ui.topThreeButton:Click()
    H.settle()
    ui.topThreeButton:Click()
    H.settle()
    local chest = assert(slots()["leveling:Chest"])
    assert(#chest.picks == 3 and chest.entry.tieCount and chest.entry.tieCount > 0)
    local function toggleTies()
        local section = assert(slots()["leveling:Chest"]).entry
        ui.contentScroll:SetVerticalScroll(section.top)
        H.settle()
        for _, frame in ipairs(ui.activeRenderFrames) do
            if frame:IsVisible() and frame.sectionKey == section.sectionKey and frame.tieButton and frame.tieButton:IsVisible() then
                frame.tieButton:Click()
                H.settle()
                return
            end
        end
        error("Tied picks had no expand control")
    end
    toggleTies()
    local expanded = slots()["leveling:Chest"]
    assert(#expanded.picks == 3 + chest.entry.tieCount and expanded.entry.tiesExpanded)
    pickOption(ui.sortDropdown, "item")
    local alphabetical = slots()["leveling:Chest"].picks
    for index = 2, #alphabetical do
        assert(alphabetical[index - 1].name:lower() <= alphabetical[index].name:lower(), "Expanded ties lost the selected sort")
    end
    toggleTies()
    assert(#slots()["leveling:Chest"].picks == 3)
    rating.GetGuideTargetPage, rating.GetPackedGuideEntry = targetPage, placement
    noComparisons("Top 3 tied cutoff")
    if testCase == "fallback-ties" then
        -- The two published picks precede a packaged fallback tie. The owned
        -- item between the two alternatives is hidden by the real Owned filter.
        local published = {"10328", "3844"}
        local firstAlternative, hidden, tiedAlternative = "7688", "6642", "7963"
        local full = {published[1], published[2], firstAlternative, hidden, tiedAlternative}
        function rating:GetGuideTargetPage(data, level, purpose)
            if not (data and data.slot == "Chest" and self.work and self.work.owner == "Top 3 leveling display")
                or purpose and purpose ~= "picks" then
                return targetPage(self, data, level, purpose)
            end
            local keys = purpose == "picks" and published or full
            return {count = #keys, at = function(i) return assert(data.indices.lookup[keys[i]]) end}
        end
        function rating:GetPackedGuideEntry(context, slot, key, ...)
            local entry, indexed = placement(self, context, slot, key, ...)
            if entry and slot == "Chest" and (key == firstAlternative or key == hidden or key == tiedAlternative) then
                entry.rank = 78
            end
            return entry, indexed
        end
        H.equipped[5] = tonumber(hidden)
        H.fireEvent("PLAYER_EQUIPMENT_CHANGED", 5, true)
        H.settle()
        ui.filterToggleButton:Click()
        H.settle()
        pickOption(ui.ownedDropdown, "missing")
        ui.filterToggleButton:Click()
        H.settle()
        local filtered = assert(slots()["leveling:Chest"])
        assert(#filtered.picks == 3 and filtered.seen[published[1]] and filtered.seen[published[2]]
            and filtered.seen[firstAlternative] and not filtered.seen[hidden],
            "The filtered Top 3 did not show two guide picks and one valid fallback")
        assert(filtered.entry.tieCount == 1, "A filtered fallback hid the next eligible tied pick")
        toggleTies()
        local ties = assert(slots()["leveling:Chest"])
        assert(#ties.picks == 4 and ties.seen[tiedAlternative] and not ties.seen[hidden],
            "Expanding the fallback tie did not reveal exactly the eligible pick")
        for _, row in ipairs(ties.picks) do
            local alternative = row.stat_identity == firstAlternative or row.stat_identity == tiedAlternative
            assert(alternative == (row.addonAlternative == true), "The fallback lost its Addon alternative label")
        end
        noComparisons("Filtered fallback ties")
        print("Plan 28 Leveling kept the eligible tied fallback across an ownership-filtered pick")
        return
    end
end
if mode == "endgame" then
    if not menu:IsVisible() or menu.dropdown ~= ui.specDropdown then ui.specDropdown.clickCover:Click() end
    assert(options["Paladin/Retribution"], "Missing Retribution from spec selector"):Click()
    H.settle()
    noComparisons("Retribution Top 3")
    local libram = assert(slots()["phase:Libram"]).picks
    local shoulder = assert(slots()["phase:Shoulder"]).picks
    local setPick
    for _, row in ipairs(shoulder) do
        if row.name == "Soulforge Spaulders" and row.published_pick and row.published_pick.condition then setPick = row end
    end
    assert(#libram == 2 and libram[1].published_pick and libram[2].published_pick,
        "Guide picks must retain the two authored librams without padding")
    ui:ChooseRecommendationSource("combined", "Libram")
    H.settle()
    assert(ui:GetRecommendationSource("PR") == "guide", "A local expansion changed the phase preference")
    libram = assert(slots()["phase:Libram"]).picks
    assert(#libram == 3 and libram[1].published_pick and libram[2].published_pick and libram[3].addonAlternative,
        "Retribution's two published librams need one packaged alternative")
    assert(setPick and setPick.published_pick.condition:find("Set", 1, true), "Top 3 lost Soulforge's authored set condition")
    local search = ui.searchBox
    search:SetFocus()
    search:SetText("22093")
    search:GetScript("OnTextChanged")(search, true)
    search:GetScript("OnEnterPressed")(search)
    H.settle()
    local exact
    ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
        if entry.data and entry.data.item_id == 22093 then exact = true end
    end)
    assert(exact, "Top 3 hid the exact legacy Soulforge item from search")
    search.clearButton:Click()
    H.settle()
    assert(#slots()["phase:Libram"].picks == 3, "Top 3 preference was lost when clearing search")
end
assert(#H.errors == 0, table.concat(H.errors, "\n"))
print("Plan 28 " .. mode .. " Top 3 control drew distinct picks, worn headings and Compare with zero comparisons")
if mode == "endgame" then
    ui.groupDropdown.clickCover:Click()
    assert(options.dungeons, "Dungeons missing from Pre-Raid view selector"):Click()
    H.settle()
    noComparisons("Dungeons summary")
    local summaries, first, confirmed = 0, nil, {}
    local last
    ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
        local dungeon = entry.dungeon
        if dungeon then
            local count = 0
            for _ in pairs(dungeon.slots) do count = count + 1 end
            assert(count == dungeon.count, "Dungeon counted a slot more than once")
            if last then
                assert(last.count > count or last.count == count
                    and (last.best < dungeon.best or last.best == dungeon.best and last.name < dungeon.name), "Dungeon order")
            end
            for _, result in ipairs(dungeon.routes) do
                if result.status == "better" then
                    for _, option in ipairs(result.routes) do
                        local source = option.source
                        confirmed[dungeon.name .. "/" .. result.row.item_id] = source.entity_name
                    end
                end
            end
            last, summaries = dungeon, summaries + 1
            if not first and dungeon.count > 0 then first = entry end
        end
    end)
    assert(summaries > 0 and first, "No known dungeon upgrades from an empty loadout")
    assert(confirmed["Blackrock Spire/22321"] == "Overlord Wyrmthalak", "Missing confirmed boss route")
    assert(confirmed["Blackrock Spire/13959"] == "Maxwell's Mission", "Missing required-dungeon quest route")
    assert(confirmed["Blackmaw Hold/287032"] == "Trash mobs", "Missing confirmed trash route")
    local function activate(entry)
        ui.contentScroll:SetVerticalScroll(entry.top)
        H.settle()
        for _, button in ipairs(ui.activeRenderFrames) do
            local bound = button.__bigBisBoundRenderEntry
            if button:IsVisible() and bound and (bound == entry or bound.title == entry.title) then
                button:Click()
                H.settle()
                return
            end
        end
        error("Dungeon control missing: " .. entry.title)
    end
    local dungeon = first.dungeon.name
    activate(first)
    assert(ui:GetDungeonFocus() == dungeon and ui.renderModel.rowCount > 0)
    noComparisons("Dungeons detail")
    activate((ui.renderModel.sourceModel or ui.renderModel).entries[1])
    assert(not ui:GetDungeonFocus())
    noComparisons("Dungeons Back")
    print("Plan 28 Pre-Raid Dungeons", summaries, dungeon)
end
if mode == "endgame" then
    -- Return from a dungeon detail using the real Back control and verify that a
    -- physically banked copy changes a single-slot recommendation even with the
    -- display filtered to missing items.
    local function findDungeonItem()
        local item
        ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
            for _, target in ipairs(entry.dungeon and entry.dungeon.routes or {}) do
                if target.status == "better" and target.row.slot == "Chest" then item = target.row; return false end
            end
        end)
        return item
    end
    assert(ui:IsDungeonView(), "The summary must remain selected after Back")
    local item = findDungeonItem()
    if not item then
        pickOption(ui.groupDropdown, "slot")
        pickOption(ui.specDropdown, "Paladin/Retribution")
        pickOption(ui.groupDropdown, "dungeons")
        item = assert(findDungeonItem(), "No eligible Chest target for the bank fixture")
    end
    Enum = Enum or {}
    Enum.BankType = Enum.BankType or {Character = 0}
    C_Bank = {FetchPurchasedBankTabIDs = function() return {20} end}
    local bankId, bankLink = item.item_id, item.item_link or ("item:" .. item.item_id)
    C_Container = {
        GetContainerNumSlots = function(bag) return bag == 20 and (bankId and 1 or 0) or 0 end,
        GetContainerItemID = function(bag, slot) if bag == 20 and slot == 1 then return bankId end end,
        GetContainerItemLink = function(bag, slot) if bag == 20 and slot == 1 then return bankLink end end,
    }
    ui.filterToggleButton:Click()
    H.settle()
    pickOption(ui.ownedDropdown, "missing")
    ui.filterToggleButton:Click()
    H.settle()
    H.fireEvent("BANKFRAME_OPENED")
    H.settle()
    local stored
    for _, copy in ipairs(ui.currentOwned.gearCopies or {}) do
        if copy.state == "bank" and copy.item_id == bankId then stored = true end
    end
    assert(stored, "Dungeon ownership fixture did not verify the bank copy")
    local remained
    ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
        for _, result in ipairs(entry.dungeon and entry.dungeon.routes or {}) do
            if result.row.item_id == bankId and result.status == "better" then remained = true end
        end
    end)
    assert(not remained, "Owned equal-ranked chest was still counted")
    ui.filterToggleButton:Click()
    H.settle()
    assert(ui.clearFiltersButton:IsVisible())
    ui.clearFiltersButton:Click()
    H.settle()
    ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
        for _, result in ipairs(entry.dungeon and entry.dungeon.routes or {}) do
            assert(result.row.item_id ~= bankId or result.status ~= "better", "Bank rank was ignored after filter clear")
        end
    end)
    H.fireEvent("BANKFRAME_CLOSED")
    H.settle()
    noComparisons("Dungeon bank update")

    local function trinketStatus(id)
        local found
        ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
            for _, result in ipairs(entry.dungeon and entry.dungeon.routes or {}) do
                if result.row.item_id == id then found = result.status; return false end
            end
        end)
        return found
    end
    local heart = 22321 -- Heart of Wyrmthalak
    assert(trinketStatus(heart) == "better")
    H.equipped[13] = heart
    H.fireEvent("PLAYER_EQUIPMENT_CHANGED", 13, true)
    H.settle()
    assert(trinketStatus(heart) ~= "better", "A unique-equipped trinket was counted in the other position")
    H.equipped[13], H.equipped[14] = 11810, 18815
    H.fireEvent("PLAYER_EQUIPMENT_CHANGED", 13, true)
    H.fireEvent("PLAYER_EQUIPMENT_CHANGED", 14, true)
    H.settle()
    assert(trinketStatus(heart) == "unconfirmed", "Two unranked worn trinkets were treated as weaker")
    H.equipped[14] = nil
    H.fireEvent("PLAYER_EQUIPMENT_CHANGED", 14, false)
    H.settle()
    assert(trinketStatus(heart) == "better", "The empty trinket position was ignored")
    noComparisons("Dungeon paired ownership")
end

if testCase == "idle" then
    ui.statPriority.button:Click()
    H.settle()
    noComparisons("Idle fixture setup")
    local stats = ui:GetPerformanceStats()
    local keys = {"workSlices", "executedRefreshes", "layoutPasses", "ownershipBuilds", "itemLoadRequests"}
    local before = {}
    for _, key in ipairs(keys) do before[key] = stats[key] end
    for _ = 1, 36000 do
        H.now = H.now + 1 / 60
        H.tick()
    end
    for _, key in ipairs(keys) do assert(stats[key] == before[key], "Recurring work while settled: " .. key) end
    noComparisons("Ten settled minutes")
    print("Plan 28 " .. mode .. " settled 600 seconds at 60 FPS with zero recurring work")
else
    if mode == "endgame" then pickOption(ui.groupDropdown, "slot") end
    local head = assert(slots()[(mode == "leveling" and "leveling:" or "phase:") .. "Head"]).entry
    ui.contentScroll:SetVerticalScroll(head.top)
    H.settle()
    local button
    for _, frame in ipairs(ui.activeRenderFrames) do
        if frame:IsVisible() and frame.sectionKey == head.sectionKey and frame.compareButton:IsVisible() then
            button = frame.compareButton
            break
        end
    end
    noComparisons("Before explicit Compare")
    assert(button, "Top 3 has no Compare control"):Click()
    H.settle()
    assert(ui.slotComparison and ui.slotComparison.slot == "Head", "Top 3 Compare did not open the slot")
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    print("Plan 28 " .. mode .. " Compare opened the selected slot on demand")
end
