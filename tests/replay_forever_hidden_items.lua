-- Enter Hidden Items from the actual workspace and verify the published gear
-- membership after the Settings panel returns control to the list.
return function(H, addon, ui)
    local helm, band = 18718, 22334
    local function rowFor(id)
        for _, frame in ipairs(ui.activeRenderFrames or {}) do
            if frame:IsVisible() and ui:IsCurrentRenderFrame(frame) and frame.boundData
                and frame.boundData.item_id == id then return frame end
        end
    end
    local function expectRows(head, ring, message)
        assert(ui:GetSelection().tab == "By Slot" and ui.stickyHeaderMode == "phase")
        assert((rowFor(helm) ~= nil) == head and (rowFor(band) ~= nil) == ring, message)
        assert(#H.errors == 0, table.concat(H.errors, "\n"))
    end
    local function hide(id)
        local row = assert(rowFor(id))
        local choose, add = nil, UIDropDownMenu_AddButton
        UIDropDownMenu_AddButton = function(info)
            if info.text == "Hide item" then choose = info.func end
            return add(info)
        end
        row:GetScript("OnMouseUp")(row, "RightButton")
        UIDropDownMenu_AddButton = add
        assert(choose, "The row did not offer Hide item")
        choose()
        H.settle()
        assert(addon:GetCharacterDB().ignoredItems[tostring(id)], "Hide item did not save the choice")
    end
    local function restore(label)
        assert(ui.settingsButton:IsVisible())
        ui.settingsButton:Click()
        H.settle()
        local hidden = assert(ui.settingsWidgetPools.navigation[1].buttons.hidden)
        assert(hidden:IsVisible())
        hidden:Click()
        H.settle()
        for _, row in ipairs(ui.settingsWidgetPools.action) do
            if row:IsVisible() and row.button.label:GetText() == label then
                row.button:Click()
                H.settle()
                assert(not next(addon:GetCharacterDB().ignoredItems))
                assert(ui.settingsBackButton:IsVisible())
                ui.settingsBackButton:Click()
                H.settle()
                return
            end
        end
        error("Missing Settings action " .. label)
    end
    local function undo()
        assert(ui.undoButton:IsVisible(), "The Undo button was unavailable")
        ui.undoButton:Click()
        H.settle()
    end

    expectRows(true, true, "The fixture requires both visible gear rows")
    hide(helm)
    expectRows(false, true, "Hiding a row kept its visible binding")
    restore("Restore")
    expectRows(true, true, "Restoring an item in Settings left the gear table filtered")
    undo()
    expectRows(false, true, "Undoing the restore did not hide the item")
    restore("Restore")
    expectRows(true, true, "Restoring the same item returned a stale table")

    hide(helm)
    hide(band)
    expectRows(false, false, "The view retained a hidden gear row")
    restore("Restore All")
    expectRows(true, true, "Restoring all items in Settings left the gear table filtered")
    undo()
    expectRows(false, false, "Undoing Restore All did not hide both items")
    restore("Restore All")
    expectRows(true, true, "Restoring all items again returned a stale table")
    print("pass hidden item restores and Undo through Settings")
end
