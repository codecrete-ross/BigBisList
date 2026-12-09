-- Keep the failed exact ring comparison on the original native tooltip while
-- switching workspaces and delivering the matching data in both orders.
return function(evidence, owner, wornID, order)
    local H, native, tooltip = evidence.harness, evidence.native, GameTooltip
    local addon, ui = BigBiSList, BigBiSList.UI
    local profile = addon:GetAccountDB().profile.tooltips
    local pinned = assert(os.getenv("BBL_FOREVER_UI_SOURCE")) .. "/Interface/AddOns/"
    local menu, _, _, matchingButton = dofile("tests/lua_dropdown_client.lua")(
        pinned .. "Blizzard_SharedXML/Mainline/UIDropDownMenu.lua",
        pinned .. "Blizzard_Game/Mainline/EventImplementation.lua")
    local draws = native:Postcalls()
    local missing = "Item data unavailable: Chivalrous Signet"
    local function visible(control)
        return control and control:IsVisible() and control:IsEnabled()
    end
    local function tooltipText()
        assert(tooltip:IsShown() and tooltip:GetOwner() == owner and native:Postcalls() == draws,
            "A ring or Settings transition replaced the stationary native draw")
        local info = assert(tooltip:GetPrimaryTooltipInfo())
        assert(info.getterName == "GetBagItem" and info.tooltipData.id == 22334)
        return H.tooltipText(tooltip)
    end
    local function stage()
        local text = tooltipText()
        if text:find("Threat best owned", 1, true) then
            assert(text:find("Survivability downgrade", 1, true)
                and text:find("Band of Mending replaces Chivalrous Signet", 1, true), text)
            return "settled"
        elseif text:find(missing, 1, true) then return "failed"
        elseif #H.tooltipSectionLines(tooltip) == 0 then return "native"
        elseif text:find("Waiting for item data:", 1, true) or text:find("Preparing", 1, true)
            or text:find("Calculating", 1, true) then return "pending" end
        error("Unexpected ring tooltip publication: " .. text)
    end
    local function follow(name, from, to, interim, action)
        assert(stage() == from)
        local last, published = {}, false
        local function inspect()
            local current = stage()
            if current ~= last[#last] then last[#last + 1] = current end
            if current == to then published = true
            else assert(not published and interim[current], "Unexpected intermediate ring result " .. current) end
        end
        action()
        inspect()
        evidence.drain(evidence.fps, inspect)
        assert(published and stage() == to, "Ring tooltip failed to publish " .. to)
        print(table.concat({"ring-settings-order", order, name, from, to, table.concat(last, ",")}, "\t"))
    end
    local function click(control)
        assert(visible(control))
        control:Click()
    end
    local function checkbox()
        for _, field in ipairs(ui.settingsWidgetPools.toggle or {}) do
            if visible(field.button) and field.label:GetText() == "Show Big BiS List info in item tooltips" then
                return field.button
            end
        end
        error("The tooltip Settings checkbox did not become available")
    end
    local function changeSetting(state)
        local control = checkbox()
        assert(profile.enabled ~= state)
        click(control)
        assert(profile.enabled == state and (control:GetChecked() == true) == state)
    end

    assert(order == "fact-first" or order == "setting-first")
    assert(ui:GetSelection().tab == "Equipped" and profile.enabled)
    local availability = ui:GetViewState("By Slot").availableNow
    follow("settings", "failed", "failed", {}, function() click(ui.settingsButton) end)
    follow("tooltips", "failed", "failed", {}, function() click(ui.settingsWidgetPools.navigation[1].buttons.tooltips) end)
    follow("disable", "failed", "native", {failed = true}, function() changeSetting(false) end)
    follow("unrelated", "native", "native", {}, function() H.fireEvent("ITEM_DATA_LOAD_RESULT", 2901, true) end)
    if order == "fact-first" then
        follow("matching", "native", "native", {}, function() evidence.completeItem(wornID) end)
        follow("enable", "native", "settled", {native = true, pending = true}, function() changeSetting(true) end)
    else
        local before, callbacks = evidence.read().scores, evidence.pendingItemCallbacks(wornID)
        follow("enable", "native", "failed", {native = true}, function() changeSetting(true) end)
        assert(evidence.pendingItemCallbacks(wornID) == callbacks and evidence.read().scores == before,
            "Re-enabling tooltip advice repeated a known failed ring lookup or score")
        follow("matching", "failed", "settled", {failed = true, pending = true}, function() evidence.completeItem(wornID) end)
    end
    follow("settings-back", "settled", "settled", {}, function() click(ui.settingsBackButton) end)
    assert(ui:GetSelection().tab == "Equipped" and ui.gearFrame:IsVisible())
    local slot = assert(ui.gearFrame.slots.Finger1)
    follow("select-ring", "settled", "settled", {}, function() click(slot) end)
    assert(slot.gearData and slot.gearData.item_id == wornID)
    follow("compare", "settled", "settled", {}, function() click(ui.gearFrame.summary.statCompare) end)
    assert(ui.slotComparison.origin.label == "My Gear" and ui.slotComparison.slot == "Ring"
        and ui.slotComparison.reference.slotKey == "Finger1", "Compare lost the recovered equipped ring")
    local function select(control, value, name)
        local matches = type(value) == "function" and value or function(option) return option == value end
        follow(name or value, "settled", "settled", {}, function()
            click(control.clickCover)
            assert(menu:IsVisible() and menu.dropdown == control)
            click(assert(matchingButton(control, matches), "The expected native Compare choice is unavailable"))
            assert(not menu:IsVisible(), "The native single-choice Compare menu stayed open")
        end)
    end
    local function bandSwap()
        for _, row in ipairs(ui.slotComparison.rows) do
            if row.item_id == 22334 then return row.stat_swap end
        end
    end
    local function reference(slotKey)
        return function(value) return type(value) == "table" and value.slotKey == slotKey end
    end
    if ui.slotComparison.purpose ~= "threat" then select(ui.comparisonPurpose, "threat") end
    if ui.slotComparison.ownership ~= "owned" then select(ui.comparisonOwnership, "owned") end
    local swap = bandSwap()
    assert(swap and math.abs(swap.delta - 2.983115) < 0.000001 and swap.conditional
        and swap.replacements[1].name == "Chivalrous Signet", "Compare used a different ring answer after recovery")
    follow("compare-settings", "settled", "settled", {}, function() click(ui.settingsButton) end)
    assert(ui.settingsSection == "tooltips" and ui.settingsReturnLabel == "comparison")
    local stableScores = evidence.read().scores
    follow("compare-tooltip-off", "settled", "native", {settled = true}, function() changeSetting(false) end)
    follow("same-band-while-off", "native", "native", {}, function() H.fireEvent("ITEM_DATA_LOAD_RESULT", 22334, true) end)
    follow("compare-tooltip-on", "native", "settled", {native = true}, function() changeSetting(true) end)
    assert(evidence.read().scores == stableScores, "The recovered comparison rescored when tooltip advice was re-enabled")
    follow("return-comparison", "settled", "settled", {}, function() click(ui.settingsBackButton) end)
    assert(ui.slotComparison and ui.slotComparison.slot == "Ring" and ui.slotComparison.reference.slotKey == "Finger1"
        and ui.slotComparison.purpose == "threat" and ui.slotComparison.ownership == "owned",
        "Settings left the recovered Ring Compare in a different scope")
    select(ui.comparisonPurpose, "survival")
    select(ui.comparisonReference, reference("Finger0"), "magni-reference")
    assert(ui.slotComparison.reference.item_id == 12548 and ui.slotComparison.ownership == "owned")
    local survival = bandSwap()
    assert(survival and math.abs(survival.delta + 2) < 0.000001
        and survival.replacements[1].name == "Magni's Will",
        "Changing the worn reference changed the verified Band survival comparison")
    select(ui.comparisonReference, reference("Finger1"), "signet-reference")
    select(ui.comparisonPurpose, "threat", "return-threat")
    local restored = bandSwap()
    assert(restored and math.abs(restored.delta - swap.delta) < 0.000001
        and restored.replacements[1].name == swap.replacements[1].name
        and ui.slotComparison.reference.item_id == wornID, "The original Threat result did not survive the return route")
    follow("compare-back", "settled", "settled", {}, function() click(ui.comparisonBackButton) end)
    assert(ui:GetSelection().tab == "Equipped" and ui:GetViewState("By Slot").availableNow == availability
        and not ui:IsSlotComparisonOpen() and #H.errors == 0)
    print("ring-settings-order-passed", evidence.host, order, wornID, swap.delta)
end
