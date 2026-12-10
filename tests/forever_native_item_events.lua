-- Engine notifications around one stationary native bag hover.
return function(H, pin, build, native, buttons, owner, item)
    local source = pin .. "/Interface/AddOns/Blizzard_APIDocumentationGenerated/"
    local events = {}
    APIDocumentation = {AddDocumentationTable = function(_, document)
        for _, event in ipairs(document.Events or {}) do events[event.LiteralName] = event end
    end}
    dofile(source .. "ItemDocumentation.lua")
    dofile(source .. "KeyBindingsDocumentation.lua")
    APIDocumentation = nil
    local function fields(name, fields)
        local event = assert(events[name])
        assert(event.SynchronousEvent and #event.Payload == #fields)
        for index, field in ipairs(fields) do
            local value = event.Payload[index]
            assert(value.Name == field[1] and value.Type == field[2] and value.Nilable == false)
        end
    end
    fields("GET_ITEM_INFO_RECEIVED", {{"itemID", "number"}, {"success", "bool"}})
    fields("MODIFIER_STATE_CHANGED", {{"key", "cstring"}, {"down", "number"}})

    local tooltip = GameTooltip
    local settings = BigBiSList:GetAccountDB().profile.tooltips
    settings.enabled, settings.compact, settings.showAllOnAlt = true, true, true
    H.modifiers.alt = false
    native.partial = item
    buttons:Enter(owner, buttons.native)
    local getter = assert(tooltip:GetPrimaryTooltipInfo())
    assert(getter.getterName == "GetBagItem" and getter.tooltipData.hyperlink == nil)
    local pending = assert(tooltip.__bigBisListState)
    local postcalls = native:Postcalls()
    local function checkNative()
        assert(tooltip:IsShown() and tooltip:IsOwned(owner) and tooltip:GetPrimaryTooltipInfo() == getter
            and tooltip.lines[1] == "Spike Crested Bracers" and native:Postcalls() == postcalls,
            "Item facts or Alt replaced the native tooltip under the stationary cursor")
    end
    local function nextFrame()
        H.now = H.now + 1 / 60
        H.tick()
        checkNative()
    end
    assert(pending.identityPending)
    nextFrame()
    native.partial = nil
    H.fireEvent("GET_ITEM_INFO_RECEIVED", 12640, true)
    H.fireEvent("GET_ITEM_INFO_RECEIVED", item.itemID, false)
    nextFrame()
    assert(tooltip.__bigBisListState == pending and pending.identityPending,
        "An unrelated or unsuccessful item notification resolved the stationary hover")
    H.fireEvent("GET_ITEM_INFO_RECEIVED", item.itemID, true)
    nextFrame()
    local settled = assert(tooltip.__bigBisListState)
    assert(settled ~= pending and not settled.identityPending and settled.itemId == item.itemID
        and settled.link == item.itemLink, "The matching item event left the stationary native hover unresolved")
    local function body()
        return H.tooltipText(tooltip)
    end
    assert(body():find("When you need hit", 1, true), "The first matching-event draw lost the authored condition")
    local function drawn(mode)
        return mode and BigBiSList.Widgets:IsTooltipSectionCurrent(tooltip, settled.sectionKey, mode.signature)
    end
    for _ = 1, 120 do
        if settled.settled and drawn(settled.normalAdvice) and settled.expandedAdvice then break end
        nextFrame()
        assert(body():find("When you need hit", 1, true), "Preparation removed the known authored condition")
    end
    assert(settled.settled and drawn(settled.normalAdvice) and settled.expandedAdvice,
        "The native hover did not prepare both presentations and draw compact advice")
    local normal = body()
    assert(normal:find("When you need hit", 1, true) and normal:find("Alt for details", 1, true), normal)
    H.fireEvent("GET_ITEM_INFO_RECEIVED", item.itemID, true)
    nextFrame()
    assert(tooltip.__bigBisListState == settled and body() == normal,
        "A duplicate item notification replaced already settled advice")

    local function key(down, previous, advice)
        H.modifiers.alt = down
        H.fireEvent("MODIFIER_STATE_CHANGED", "LALT", down and 1 or 0)
        assert(settled.expanded == down, "The Alt event did not select the requested native advice")
        for frame = 1, 60 do
            nextFrame()
            if drawn(advice) then return frame end
            assert(body() == previous, "Changing Alt published different advice before the requested draw: " .. body())
        end
        error("The Alt event did not finish the requested native draw")
    end
    local frames = key(true, normal, settled.expandedAdvice)
    local expanded = body()
    assert(expanded ~= normal and expanded:find("When you need hit", 1, true)
        and not expanded:find("Alt for details", 1, true), "The expanded native draw lost its authored condition")
    local releaseFrames = key(false, expanded, settled.normalAdvice)
    assert(body() == normal, "Releasing Alt lost the compact native advice: " .. body())
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    print("native-stationary-item-events", build, item.itemID, postcalls, frames, releaseFrames, "passed")
end
