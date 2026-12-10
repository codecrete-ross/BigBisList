return function(H, ui, host)
    local function pickerShown()
        local overlay = ui.slotPickerOverlay
        return not not (overlay and overlay:IsVisible() and overlay.popup:IsVisible())
    end
    local function clickPicker()
        host.mouse("opener", ui)
        ui.slotPickerButton:Click()
    end
    local function observeDispatcher(label)
        local priorities, castingIndex = host.snapshot()
        print(("escape-dispatch %s priorities=%s casting-index=%d casting-calls=%d"):format(
            label, priorities, castingIndex, host.attempts))
        return priorities, castingIndex
    end

    local initial, initialIndex = observeDispatcher("before-first-open")
    assert(ui.frame:IsVisible() and not pickerShown() and not GameMenuFrame:IsShown())
    host.casting = true
    host.press()
    assert(host.attempts == 1 and not host.casting and ui.frame:IsVisible() and not GameMenuFrame:IsShown(),
        "The native binding failed to stop a cast before the picker had opened")

    clickPicker()
    assert(pickerShown(), "The slot control did not open a visible picker")
    local opened, openedIndex = observeDispatcher("picker-open")
    host.casting = true
    host.press()
    assert(not pickerShown() and not ui.slotPickerOverlay:IsShown() and not ui.slotPickerButton.selected
        and ui.frame:IsVisible() and host.casting and host.attempts == 1,
        "The first Escape did not dismiss only the picker while a cast was active")
    host.press()
    assert(not host.casting and host.attempts == 2 and ui.frame:IsVisible(),
        "The next Escape did not reach Blizzard's casting callback")
    local closed, closedIndex = observeDispatcher("picker-closed")
    assert(initial == opened and opened == closed and initialIndex == openedIndex and openedIndex == closedIndex,
        "Opening the slot picker changed Blizzard's shared Escape dispatcher")

    local overlay = ui.slotPickerOverlay
    host.targeting = true
    host.press()
    assert(not host.targeting and not GameMenuFrame:IsShown() and ui.frame:IsVisible(),
        "Escape did not reach native spell targeting after the picker closed")

    clickPicker()
    H.expectBounded(overlay.popup, ui.body, "native slot picker")
    host.mouse("inside", ui)
    overlay.popup.slots.Head:Click()
    H.settle()
    assert(pickerShown() and overlay.popup.slots.Head.selected, "A slot click dismissed the picker")
    clickPicker()
    assert(not pickerShown(), "Clicking the opener again failed to close the picker")
    clickPicker()
    host.mouse("outside", ui, "RightButton")
    assert(not pickerShown(), "Outside right click did not dismiss the native picker")

    InCombatLockdown = function() return true end
    H.fireEvent("PLAYER_REGEN_DISABLED")
    clickPicker()
    assert(pickerShown(), "The picker did not open during combat")
    host.casting = true
    host.press()
    assert(not pickerShown() and host.casting, "Escape failed to dismiss only the picker during combat")
    host.press()
    assert(not host.casting, "Escape no longer reached the native cast callback during combat")
    InCombatLockdown = function() return false end
    H.fireEvent("PLAYER_REGEN_ENABLED")

    host.press()
    assert(not ui.frame:IsVisible() and not GameMenuFrame:IsShown(), "Ordinary Escape did not close the addon window")
    host.press()
    assert(GameMenuFrame:IsShown(), "Ordinary Escape did not open the native game menu")
    host.press()
    assert(not GameMenuFrame:IsShown(), "Ordinary Escape did not close the native game menu")
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    print("pass native Escape before, during and after opening the slot picker")
end
