-- Verify the pinned Quest Log and async dispatch alongside the packaged quest
-- reward warmup and the visible Details for Mark of Fordring.
return function(H, client, events, methods, read)
    local quest, reward = 5944, 15411
    local active, completed, factsReady, requests, rewardReads = true, false, false, 0, 0
    local log = assert(C_QuestLog)
    local dataEvent, updateEvent = assert(events.QUEST_DATA_LOAD_RESULT), assert(events.QUEST_LOG_UPDATE)
    assert(dataEvent.SynchronousEvent and dataEvent.Payload[1].Name == "questID"
        and dataEvent.Payload[1].Type == "number" and dataEvent.Payload[2].Name == "success"
        and dataEvent.Payload[2].Type == "bool" and not updateEvent.Payload)
    assert(methods.GetInfo.Arguments[1].Name == "questLogIndex" and methods.GetInfo.Arguments[1].Type == "luaIndex"
        and methods.GetQuestLogItem.Arguments[3].Name == "questID")

    log.GetNumQuestLogEntries = function() return active and 1 or 0 end
    log.GetInfo = function(index)
        assert(index == 1)
        if active then return {questID = quest, title = "In Dreams"} end
    end
    log.IsQuestFlaggedCompleted = function(id) return id == quest and completed end
    log.IsOnQuest = function(id) return id == quest and active end
    log.IsComplete = function(id) return id == quest and completed end
    log.RequestLoadQuestByID = function(id)
        assert(id == quest)
        requests = requests + 1
    end
    GetNumQuestLogChoices = function(id)
        assert(id == quest)
        if factsReady then return 1 end
    end
    GetNumQuestLogRewards = function(id)
        assert(id == quest)
        if factsReady then return 0 end
    end
    C_TooltipInfo.GetQuestLogItem = function(kind, index, id)
        assert(kind == "choice" and index == 1 and id == quest)
        rewardReads = rewardReads + 1
        if factsReady then return {hyperlink = "item:" .. reward} end
    end

    local originalCall = xpcall
    xpcall = function(callback, handler, ...)
        local arguments = {...}
        return originalCall(function() return callback(unpack(arguments)) end, handler)
    end
    Mixin = function(destination, source)
        for key, value in pairs(source) do destination[key] = value end
        return destination
    end
    C_Spell = C_Spell or {}
    CallErrorHandler = geterrorhandler()
    dofile(client .. "Blizzard_ObjectAPI/Mainline/AsyncCallbackSystem.lua")

    local panelPath = client .. "Blizzard_UIPanels_Game/Mainline/QuestMapFrame"
    local xml = read(panelPath .. ".xml")
    assert(xml:find("QuestMapFrame_OnEvent", 1, true), "The pinned Quest Map event entry changed")
    local source = read(panelPath .. ".lua")
    local start = assert(source:find("function QuestMapFrame_OnEvent(", 1, true))
    local finish = assert(source:find("\nend\n", start, true))
    local logUpdates = 0
    local nativeEnv = setmetatable({QuestMapFrame_DoFullUpdate = function()
        if log.GetNumQuestLogEntries() > 0 then assert(log.GetInfo(1).questID == quest) end
        logUpdates = logUpdates + 1
    end}, {__index = _G})
    setfenv(assert(loadstring(source:sub(start, finish + 3), "@" .. panelPath .. ".lua")), nativeEnv)()
    local questMap = CreateFrame("Frame", nil, UIParent)
    questMap:SetScript("OnEvent", assert(nativeEnv.QuestMapFrame_OnEvent))
    questMap:RegisterEvent("QUEST_LOG_UPDATE")

    return function(addon)
        local ui, highlights = addon.UI, addon.AcquisitionHighlights
        local warm = assert(highlights.warm)
        local hintContext = "Paladin/Retribution/PR/60/build"
        local function hint()
            local choices = warm.questHints[hintContext]
            return choices and choices["item:" .. reward .. "/1"]
        end
        assert(warm.questLoads[quest] == true and requests == 1 and not hint(),
            "The unresolved active quest did not request its facts once")
        H.fireEvent("QUEST_DATA_LOAD_RESULT", quest + 1, true)
        H.fireEvent("QUEST_DATA_LOAD_RESULT", quest, false)
        H.settle()
        assert(warm.questLoads[quest] == true and requests == 1 and rewardReads == 0 and not hint(),
            "An unrelated or failed quest result completed the reward")
        print("quest-fact", "withheld/unrelated/failed", requests, rewardReads)

        local blizzard = 0
        QuestEventListener:AddCallback(quest, function(id, success)
            assert(id == quest and success == true)
            blizzard = blizzard + 1
        end)
        factsReady = true
        H.fireEvent("QUEST_DATA_LOAD_RESULT", quest, true)
        H.settle()
        local ready = hint()
        assert(blizzard == 1 and warm.questLoads[quest] == "loaded" and ready and rewardReads == 1,
            "The matching quest result did not prepare Mark of Fordring")
        H.fireEvent("QUEST_DATA_LOAD_RESULT", quest, true)
        H.settle()
        assert(blizzard == 1 and hint() == ready and requests == 2 and rewardReads == 1,
            "A repeated quest result prepared the same reward again")
        print("quest-fact", "matching/repeated", requests, rewardReads, reward)

        SlashCmdList.BIGBISLIST("")
        H.settle()
        local input = ui.searchBox
        assert(input:IsVisible())
        input:SetText("item:" .. reward)
        input:GetScript("OnTextChanged")(input, true)
        input:GetScript("OnEnterPressed")(input)
        H.settle()
        local choice
        for _, frame in ipairs(ui.activeRenderFrames or {}) do
            if frame:IsVisible() and frame.boundData and frame.boundData.item_id == reward then choice = frame end
        end
        assert(choice, "The exact quest reward is absent from By Slot")
        choice:GetScript("OnMouseUp")(choice, "LeftButton")
        H.settle()
        local function visible(expected)
            assert(ui.selectedItemId == reward and ui:IsInspectorVisible() and ui.details:IsVisible())
            local found, stale = false, false
            for _, row in ipairs(ui.detailsWidgetPools.text) do
                if row:IsVisible() then
                    local text = row.body:GetText() or ""
                    for _, value in ipairs({"In progress", "Completed"}) do
                        if text:find("In Dreams · " .. value, 1, true) then
                            if value == expected then found = true else stale = true end
                        end
                    end
                end
            end
            assert(found and not stale, "Quest Details did not publish " .. expected .. " for In Dreams")
        end
        visible("In progress")
        local version = ui.questRevision or 0
        active, completed = false, true
        H.fireEvent("QUEST_LOG_UPDATE")
        assert(logUpdates == 1 and ui.questRevision == version + 1, "A changed quest log did not invalidate its original Details")
        H.now = H.now + 1 / 60
        H.tick()
        visible("Completed")
        H.settle()
        visible("Completed")
        local builds = ui:GetPerformanceStats().detailsBuilds
        H.fireEvent("QUEST_LOG_UPDATE")
        H.settle()
        assert(logUpdates == 2 and ui.questRevision == version + 1 and ui:GetPerformanceStats().detailsBuilds == builds,
            "A duplicate quest log update invalidated Details again")
        visible("Completed")
        print("quest-details", "first-and-settled", reward, "In progress", "Completed", logUpdates)
        assert(#H.errors == 0, table.concat(H.errors, "\n"))
    end
end
