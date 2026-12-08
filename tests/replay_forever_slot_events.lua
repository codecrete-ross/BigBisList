-- Capture the actual temporary slot-picker registration and its lifetime.
return function(H, addon, ui, publications, columns)
    local opener = assert(ui.slotPickerButton)
    local function check(label, expectOpen, expectHead, action)
        local prior = #publications
        action()
        H.settle()
        local overlay = assert(ui.slotPickerOverlay)
        assert(overlay:IsVisible() == expectOpen and opener.selected == expectOpen, label)
        assert((overlay.events and overlay.events.GLOBAL_MOUSE_DOWN == true or false) == expectOpen,
            "The outside-click registration outlived the slot picker")
        local head = overlay.popup.slots.Head.filterKey
        assert((ui:GetFilters().slots[head] == true) == expectHead, label)
        local expected = expectHead and "18718" or "18718,22334"
        for index = prior + 1, #publications do
            local event = publications[index]
            assert(event.list == expected and event.mode == "phase" and event.columns == columns, label)
        end
        assert(publications[#publications].list == expected and #H.errors == 0, label)
        print("slot-event", label, expectOpen, expected, #publications - prior)
    end
    local inside, overOpener
    check("open-slot-picker", true, false, function()
        assert(opener:IsVisible() and opener:IsEnabled())
        opener:Click()
        ui.slotPickerOverlay.popup.IsMouseOver = function() return inside end
        opener.IsMouseOver = function() return overOpener end
    end)
    check("select-head", true, true, function()
        local head = ui.slotPickerOverlay.popup.slots.Head
        assert(head:IsVisible() and head:IsEnabled())
        head:Click()
    end)
    check("inside-left", true, true, function()
        inside = true
        H.fireEvent("GLOBAL_MOUSE_DOWN", "LeftButton")
        inside = nil
    end)
    check("opener-right", true, true, function()
        overOpener = true
        H.fireEvent("GLOBAL_MOUSE_DOWN", "RightButton")
        overOpener = nil
    end)
    check("outside-middle", true, true, function() H.fireEvent("GLOBAL_MOUSE_DOWN", "MiddleButton") end)
    check("outside-right", false, true, function() H.fireEvent("GLOBAL_MOUSE_DOWN", "RightButton") end)
    check("unit-event-on-target", false, true, function() H.fireEvent("UNIT_AURA", "target") end)
    check("unit-events-on-player", false, true, function()
        H.fireEvent("UNIT_INVENTORY_CHANGED", "player")
        H.fireEvent("UNIT_AURA", "player")
    end)
    check("reopen-slot-picker", true, true, function() opener:Click() end)
    check("all-slots", true, false, function()
        local all = ui.slotPickerOverlay.popup.allButton
        assert(all:IsVisible() and all:IsEnabled())
        all:Click()
    end)
    check("outside-left", false, false, function() H.fireEvent("GLOBAL_MOUSE_DOWN", "LeftButton") end)
    print("slot-event controls passed", 11)
end
