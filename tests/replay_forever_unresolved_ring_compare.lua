-- Follow the real Compare controls while the stationary bag tooltip and worn
-- ring comparison have no answer. Only the matching client event resolves them.
return function(evidence, owner, wornID)
    local H, tooltip, ui = evidence.harness, GameTooltip, BigBiSList.UI
    local root = assert(os.getenv("BBL_FOREVER_UI_SOURCE")) .. "/Interface/AddOns/"
    local menu, _, _, matchingButton = dofile("tests/lua_dropdown_client.lua")(
        root .. "Blizzard_SharedXML/Mainline/UIDropDownMenu.lua",
        root .. "Blizzard_Game/Mainline/EventImplementation.lua")
    local draws, frame = evidence.native:Postcalls(), 0
    local unavailable = "Item data unavailable: Chivalrous Signet"

    local function advance()
        frame = frame + 1
        evidence.tick(evidence.fps)
    end
    local function visible(control)
        return control and control:IsVisible() and control:IsEnabled()
    end
    local function click(control)
        assert(visible(control), "The expected Compare control is unavailable")
        control:Click()
    end
    local function choose(control, value)
        click(control.clickCover)
        assert(menu:IsVisible() and menu.dropdown == control)
        local button = matchingButton(control, function(option) return option == value end)
        click(button)
        assert(not menu:IsVisible())
    end
    local function tooltipStage()
        assert(tooltip:IsShown() and tooltip:GetOwner() == owner and evidence.native:Postcalls() == draws,
            "Ring Compare displaced the stationary native hover")
        local info = assert(tooltip:GetPrimaryTooltipInfo())
        assert(info.getterName == "GetBagItem" and info.tooltipData.id == 22334)
        local text = H.tooltipText(tooltip)
        assert(text:find("Band of Mending", 1, true), text)
        if text:find("Threat best owned", 1, true) then
            assert(text:find("Survivability downgrade", 1, true)
                and text:find("Band of Mending replaces Chivalrous Signet", 1, true), text)
            return "ready"
        end
        if text:find(unavailable, 1, true) then return "unavailable" end
        assert(text:find("Waiting for item data:", 1, true) or text:find("Preparing", 1, true)
            or text:find("Calculating", 1, true), text)
        return "preparing"
    end
    local function compareStage()
        local state = assert(ui.slotComparison)
        assert(ui.comparisonFrame:IsVisible() and ui.comparisonTitle:GetText() == "Compare Ring"
            and state.reference.slotKey == "Finger1" and state.origin.label == "My Gear",
            "The matching event changed the Ring Compare surface or worn reference")
        local preparing
        for _, row in ipairs(ui.comparisonActiveRows) do
            if row:IsVisible() and row.comparisonKind == "empty" and row.sectionText:IsVisible() then
                preparing = row.sectionText:GetText() == "Comparing gear for this slot…"
            elseif row:IsVisible() and row.comparisonData and row.comparisonData.item_id == 22334 then
                assert(row.nameText:IsVisible() and row.evidenceText:IsVisible()
                    and row.nameText:GetText() == "Band of Mending", "Compare lost the visible Band row")
                local change, swap = row.evidenceText:GetText(), row.comparisonData.stat_swap
                if change == "Unavailable" then
                    assert(swap and not swap.delta, "Unavailable Band row has a definitive comparison")
                    return "unavailable"
                end
                if change == "Upgrade\nConditional" then
                    assert(swap and swap.delta and math.abs(swap.delta - 2.983115) < 0.000001
                        and swap.conditional and swap.replacements[1].name == "Chivalrous Signet",
                        "Recovered Ring Compare used a different Band answer")
                    return "ready"
                end
                error("Unexpected Band Compare verdict " .. tostring(change))
            end
        end
        assert(preparing, "The visible Ring Compare has no Band row or pending publication")
        return "preparing"
    end

    for _ = 1, evidence.fps do
        local gear = ui.gearFrame
        if gear and gear:IsVisible() and gear.slots.Finger1.gearData then break end
        advance()
        assert(tooltipStage() == "unavailable")
    end
    local gear = assert(ui.gearFrame)
    local slot, summary = assert(gear.slots.Finger1), gear.summary
    click(slot)
    assert(slot.gearData.item_id == wornID)
    for _ = 1, evidence.fps do
        if visible(summary.statCompare) then break end
        advance()
        assert(tooltipStage() == "unavailable")
    end
    click(summary.statCompare)
    assert(compareStage() == "preparing" and tooltipStage() == "unavailable")
    choose(ui.comparisonPurpose, "threat")
    assert(compareStage() == "preparing" and tooltipStage() == "unavailable")
    choose(ui.comparisonOwnership, "owned")
    local state = ui.slotComparison

    local last, publications, firstCompare, firstTooltip = nil, 0
    local function sample(action)
        local tip, comparison = tooltipStage(), compareStage()
        assert(ui.slotComparison == state and state.purpose == "threat" and state.ownership == "owned")
        publications = publications + 1
        local signature = action .. "/" .. comparison .. "/" .. tip
        if last ~= signature then
            print("unresolved-ring-compare", evidence.host, action, frame, comparison, tip)
            last = signature
        end
        return comparison, tip
    end
    local function beforeMatching(action)
        local comparison, tip = sample(action)
        assert(tip == "unavailable" and comparison ~= "ready", "An unverified ring produced a definitive verdict")
        return comparison
    end
    for _ = 1, evidence.fps * 3 do
        if beforeMatching("withheld") == "unavailable" then break end
        advance()
    end
    assert(beforeMatching("withheld") == "unavailable", "The missing ring did not reach the visible Unavailable result")
    H.fireEvent("ITEM_DATA_LOAD_RESULT", 2901, true)
    for _ = 1, 12 do
        assert(beforeMatching("unrelated") == "unavailable", "An unrelated item event reopened the failed comparison")
        advance()
    end
    local matchingFrame = frame
    evidence.completeItem(wornID)
    for _ = 1, evidence.fps * 15 do
        local comparison, tip = sample("matching")
        assert(not firstCompare or comparison == "ready", "The recovered Compare result flickered")
        assert(not firstTooltip or tip == "ready", "The recovered stationary tooltip flickered")
        if comparison == "ready" then firstCompare = firstCompare or frame end
        if tip == "ready" then firstTooltip = firstTooltip or frame end
        if firstCompare and firstTooltip then break end
        advance()
    end
    assert(firstCompare, "Matching ring data did not settle the existing Compare")
    assert(firstTooltip, "Matching ring data did not settle the stationary tooltip")
    H.fireEvent("ITEM_DATA_LOAD_RESULT", wornID, true)
    for _ = 1, 12 do
        local comparison, tip = sample("duplicate")
        assert(comparison == "ready" and tip == "ready", "A duplicate item event changed a recovered publication")
        advance()
    end
    click(ui.comparisonBackButton)
    assert(not ui:IsSlotComparisonOpen() and gear:IsVisible() and ui:GetSelection().tab == "Equipped"
        and tooltipStage() == "ready" and #H.errors == 0)
    print("unresolved-ring-compare-passed", evidence.host, matchingFrame, firstCompare, firstTooltip, publications)
end
