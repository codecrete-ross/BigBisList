-- One native bag owner stays hovered through the applied Druid level change.
return function(H, pin, native, buttons, owner, item, nativeLevels, setLevel)
    local addon = BigBiSList
    buttons:Enter(owner, buttons.native)
    local function checkRelic(expected, previews)
        local tooltip = GameTooltip
        local primary = assert(tooltip:GetPrimaryTooltipInfo())
        assert(tooltip:IsShown() and tooltip:IsOwned(owner) and primary.getterName == "GetBagItem"
            and primary.tooltipData.id == item.itemID and tooltip.lines[1] == "Idol of Shifting Tides", "Native bag relic tooltip lost its source")
        local state = assert(tooltip.__bigBisListState, "The native bag lost its managed relic state")
        assert(state.player and state.player.class == "Druid" and state.player.level == expected and state.player.phase == "LEVELING",
            "The relic tooltip used the wrong applied Druid level")
        if previews then
            local text = H.tooltipText(tooltip)
            assert(state.settled and text:find("Feral tank", 1, true) and text:find("Threat best owned", 1, true),
                "The standing relic tooltip lost its known preview")
        end
    end
    checkRelic(15)
    H.settle()
    checkRelic(15, true)
    local scorer = addon.ForeverScoring
    local revision = scorer.revision
    H.fireEvent("PLAYER_LEVEL_UP", 16, 34, 0, 1, 0, 2, 1, 2, 1, 0)
    H.now = H.now + 1/60
    H.tick()
    checkRelic(15, true)
    assert(scorer.revision == revision and #nativeLevels == 0, "The early notification applied the new relic level")
    setLevel(16)
    H.now = H.now + 1/60
    H.tick()
    checkRelic(15, true)
    H.fireEvent("PLAYER_LEVEL_CHANGED", 15, 16, true)
    assert(nativeLevels[1] == 16 and scorer.revision == revision + 1, "The actual native level notification was missed")
    H.now = H.now + 1/60
    H.tick()
    checkRelic(16, true)
    H.settle()
    H.fireEvent("PLAYER_LEVEL_CHANGED", 16, 16, true)
    H.now = H.now + 1/60
    H.tick()
    checkRelic(16, true)
    assert(nativeLevels[2] == 16 and scorer.revision == revision + 1 and native:Postcalls() == 1,
        "A duplicate event rebuilt the standing native relic tooltip")
    print("native-druid-relic-publication", "pass", 15, 16, native:Postcalls())

    local messages = {}
    DEFAULT_CHAT_FRAME.AddMessage = function(_, message) messages[#messages + 1] = message end
    local chat = dofile("tests/forever_native_chat.lua")(pin)
    chat("/bbltest")
    local output = table.concat(messages, "\n")
    assert(output:find("Viewing: Druid / Feral tank / Leveling (level 16).", 1, true), "The smoke command lost the saved Druid view")
    assert(output:find("Timing leveling rows:", 1, true) and output:find("Timing repeated cached calls:", 1, true),
        "The public smoke command skipped the leveling work")
    assert(#H.errors == 0, table.concat(H.errors,"\n"))
    print("native-druid-relic-smoke", "pass")
end
