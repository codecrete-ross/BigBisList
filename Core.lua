local addonName, private = ...

BigBiSList = BigBiSList or {}
BigBiSList.addonName = addonName or BigBiSList.addonName or "BigBiSList"

local function printLine(message)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99Big BiS List|r: " .. message)
    end
end

local function clockMilliseconds()
    if debugprofilestop then
        return debugprofilestop()
    elseif os and os.clock then
        return os.clock() * 1000
    end
    return nil
end

local function timingLabel(startMs)
    local nowMs = clockMilliseconds()
    if startMs and nowMs then
        return string.format("%.1f ms", nowMs - startMs)
    end
    return "completed"
end

local function timeSmokeStep(label, callback)
    local startMs = clockMilliseconds()
    local result = callback()
    printLine("Timing " .. label .. ": " .. timingLabel(startMs) .. ".")
    return result
end

function BigBiSList:GetDataSummary()
    local data = BigBiSListData or {}
    local classes = data.classes or {}
    local phases = data.phases or {}
    local items = data.items or {}
    local listCount = data.meta and data.meta.slot_list_count or 0
    local levelingGearCount = data.meta and data.meta.leveling_gear_count or #(data.leveling_gear or {})
    local levelingRecommendationCount = data.meta and data.meta.leveling_recommendation_count or #(data.leveling_recommendations or {})

    if listCount == 0 and data.bis_lists then
        for _, classData in ipairs(data.bis_lists) do
            for _, specData in ipairs(classData.specs or {}) do
                for _, phaseData in ipairs(specData.phases or {}) do
                    listCount = listCount + #(phaseData.slots or {})
                end
            end
        end
    end

    return string.format("%d classes, %d phases, %d items, %d slot lists, %d guide leveling rows, %d computed leveling recommendations", #classes, #phases, #items, listCount, levelingGearCount, levelingRecommendationCount)
end

function BigBiSList:ShowStatus()
    printLine(self.displayName .. " " .. self.version .. " loaded.")
    if self.isForever and GetBuildInfo then
        local version, build, _, interface = GetBuildInfo()
        printLine("WoW Forever " .. tostring(version) .. "." .. tostring(build) .. " · Interface " .. tostring(interface))
    end
    printLine("Data: " .. self:GetDataSummary() .. ".")
end

function BigBiSList:RunSmokeTest()
    self:EnsureDatabase()
    printLine("Smoke test passed. Saved variable BigBiSListDB is initialized.")
    local selection = self:GetCharacterDB().selection
    local effectivePhaseKey = self.GetEffectivePhaseKey and self:GetEffectivePhaseKey(selection) or selection.phase
    local levelingPhaseKey = self.levelingPhaseKey or "LEVELING"
    local contextLabel
    if effectivePhaseKey == levelingPhaseKey then
        local level = self.GetSelectedLevelingLevel and self:GetSelectedLevelingLevel() or (self.maxLevelingLevel or 69)
        contextLabel = "Leveling (level " .. tostring(level) .. ")"
    else
        contextLabel = self:GetPhaseDisplayName(selection.phase or effectivePhaseKey)
    end
    printLine("Viewing: " .. selection.class .. " / " .. selection.spec .. " / " .. contextLabel .. ".")
    self:RunTimingSmokeTest(selection)
end

function BigBiSList:RunTimingSmokeTest(selection)
    selection = selection or self:GetCharacterDB().selection
    local effectivePhaseKey = self.GetEffectivePhaseKey and self:GetEffectivePhaseKey(selection) or selection.phase
    local levelingPhaseKey = self.levelingPhaseKey or "LEVELING"
    local filters = {
        sourceType = "all",
        zone = "all",
        reputation = "all",
        rankGroup = "all",
        ownedState = "all",
        binding = "all",
        boe = "all",
        faction = "all",
        longevity = "all",
        slots = {},
        ownedItems = {},
        ignoredItems = {},
        hideIgnored = true,
    }

    timeSmokeStep("GetDataIndex", function()
        return self:GetDataIndex()
    end)
    if effectivePhaseKey == levelingPhaseKey then
        filters.level = self.GetSelectedLevelingLevel and self:GetSelectedLevelingLevel() or (self.maxLevelingLevel or 69)
        timeSmokeStep("leveling rows", function()
            return self:GetLevelingRows(selection.class, selection.spec, filters.level, filters)
        end)
    else
        timeSmokeStep("planner rows", function()
            return self:GetPlannerRows(selection.class, selection.spec, effectivePhaseKey, filters)
        end)
        timeSmokeStep("phase rows", function()
            return self:GetPhaseRows(selection.class, selection.spec, effectivePhaseKey, filters)
        end)
    end
    timeSmokeStep("filter availability", function()
        return self:GetFilterAvailabilitySnapshot(selection.class, selection.spec, effectivePhaseKey, selection.tab, filters)
    end)
    timeSmokeStep("repeated cached calls", function()
        for _ = 1, 3 do
            self:GetDataIndex()
            if effectivePhaseKey == levelingPhaseKey then
                self:GetLevelingRows(selection.class, selection.spec, filters.level, filters)
            else
                self:GetPlannerRows(selection.class, selection.spec, effectivePhaseKey, filters)
                self:GetPhaseRows(selection.class, selection.spec, effectivePhaseKey, filters)
            end
            self:GetFilterAvailabilitySnapshot(selection.class, selection.spec, effectivePhaseKey, selection.tab, filters)
        end
    end)
end

local function handleSlashCommand(input)
    input = string.lower((input or ""):gsub("^%s+", ""):gsub("%s+$", ""))

    if input == "test" then
        BigBiSList:RunSmokeTest()
        return
    end

    if input == "status" then
        BigBiSList:ShowStatus()
        return
    end

    if input == "tooltip" and BigBiSList.isForever then
        BigBiSList:ShowTooltipDiagnostic()
        return
    end

    if input == "settings" or input == "config" then
        if BigBiSList.isForever then
            BigBiSList.UI:OpenSettings()
        else
            BigBiSList:SetSelection(nil, nil, nil, "Settings")
        end
        BigBiSList:OpenMainFrame()
        return
    end

    BigBiSList:ToggleMainFrame()
end

local addonInitialized = false
local startupPrepared = false

local function retryDetectedPlayerSelection()
    if not addonInitialized or not BigBiSList.ApplyDetectedPlayerSelection then
        return
    end

    if BigBiSList.isForever then BigBiSList:RefreshTooltipPlayerContext() end
    local changed = BigBiSList:ApplyDetectedPlayerSelection()
    if BigBiSList.ApplyDetectedPlayerLevel and BigBiSList:ApplyDetectedPlayerLevel() then
        changed = true
    end

    if changed then
        BigBiSList:RefreshUI()
    end
    return changed
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
if BigBiSList.isForever then frame:RegisterEvent("PLAYER_LOGOUT") end
pcall(frame.RegisterEvent, frame, "PLAYER_TALENT_UPDATE")
pcall(frame.RegisterEvent, frame, "CHARACTER_POINTS_CHANGED")
if BigBiSList.isForever then
    pcall(frame.RegisterEvent, frame, "TRAIT_CONFIG_UPDATED")
    pcall(frame.RegisterEvent, frame, "ACTIVE_COMBAT_CONFIG_CHANGED")
end
-- Forever's level-up notification can precede the UnitLevel change.
local playerLevelEvent = BigBiSList.isForever and "PLAYER_LEVEL_CHANGED" or "PLAYER_LEVEL_UP"
if BigBiSList.isForever then
    frame:RegisterEvent("PLAYER_LEVEL_CHANGED")
else
    frame:RegisterEvent("PLAYER_LEVEL_UP")
end

local function onEvent(_, event, loadedAddon, newLevel, realLevel)
    if event == "PLAYER_LOGOUT" then
        BigBiSList.ForeverGearRating:FlushCompletedComparisons()
        local ui = BigBiSList.UI
        if ui.frame and ui.frame:IsShown() then ui:SavePreparedViewport() end
        ui:SavePerformanceDiagnostics()
        return
    end
    if event == "PLAYER_LOGIN"
        or event == "PLAYER_ENTERING_WORLD"
        or event == "PLAYER_TALENT_UPDATE"
        or event == "CHARACTER_POINTS_CHANGED"
        or event == "TRAIT_CONFIG_UPDATED"
        or event == "ACTIVE_COMBAT_CONFIG_CHANGED"
        or event == playerLevelEvent then
        if event == "PLAYER_LEVEL_CHANGED" and (not BigBiSList.IsReadableValue(realLevel) or realLevel ~= true
            or not BigBiSList.IsReadableValue(loadedAddon) or type(loadedAddon) ~= "number"
            or not BigBiSList.IsReadableValue(newLevel) or type(newLevel) ~= "number" or newLevel == loadedAddon) then return end
        local scoringChanged
        if addonInitialized and BigBiSList.ForeverScoring then
            scoringChanged = BigBiSList.ForeverScoring:PlayerTalentsChanged() or event == playerLevelEvent
            if scoringChanged then
                BigBiSList.ForeverScoring:Invalidate()
                BigBiSList:RefreshUI("query", event)
            elseif event ~= "PLAYER_LOGIN" and event ~= "PLAYER_ENTERING_WORLD" then
                return
            end
        end
        local selectionChanged = retryDetectedPlayerSelection()
        local ui = BigBiSList.UI
        if addonInitialized and event == "PLAYER_ENTERING_WORLD" and not startupPrepared
            and ui.HasIndexedGear and ui:HasIndexedGear() then
            startupPrepared = ui:PrepareRememberedWorkspace()
        end
        if scoringChanged or selectionChanged then
            if BigBiSList.isForever then BigBiSList:ScheduleItemTooltipRefresh() end
            if BigBiSList.AcquisitionHighlights then BigBiSList.AcquisitionHighlights:InvalidateStorage() end
        end
        return
    end

    if event ~= "ADDON_LOADED" or loadedAddon ~= BigBiSList.addonName then
        return
    end

    BigBiSList:EnsureDatabase()
    if BigBiSList.isForever and BigBiSList.ForeverGearRating then
        BigBiSList.ForeverGearRating:ResumeSavedRecords()
    end
    BigBiSList:ResetClassSpecAutoSelection()
    BigBiSList:InitUIEvents()
    BigBiSList:InitTooltip()
    if BigBiSList.AcquisitionHighlights then BigBiSList.AcquisitionHighlights:Initialize() end
    BigBiSList:InitMinimapButton()
    addonInitialized = true
    retryDetectedPlayerSelection()
    if type(private) == "table" and private.loadStarted and debugprofilestop then
        BigBiSList.loadTimeMs = debugprofilestop() - private.loadStarted
        BigBiSList.loadHeapKB = private.heapAtLoad and collectgarbage("count") - private.heapAtLoad
    end
    printLine("loaded. Use /bbl or /bigbis.")
end
frame:SetScript("OnEvent", function(...)
    local ui = BigBiSList.UI
    if ui.RunTimedEvent then return ui:RunTimedEvent("core", onEvent, ...) end
    return onEvent(...)
end)

SLASH_BIGBISLIST1 = "/bigbis"
SLASH_BIGBISLIST2 = "/bbl"
SlashCmdList.BIGBISLIST = handleSlashCommand

SLASH_BIGBISLISTTEST1 = "/bbltest"
SlashCmdList.BIGBISLISTTEST = function(input)
    input = string.lower((input or ""):gsub("^%s+", ""):gsub("%s+$", ""))
    if input == "perf" then
        local ui = BigBiSList.UI
        if ui and type(ui.RunPerformanceSmoke) == "function" then
            ui:RunPerformanceSmoke()
        else
            printLine("Performance smoke test is unavailable in this build.")
        end
        return
    end
    BigBiSList:RunSmokeTest()
end
