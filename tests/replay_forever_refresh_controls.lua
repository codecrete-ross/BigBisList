-- Interrupt the real cooperative toolbar refresh with a newer Settings click.
return function(H, addon, ui)
    local rating = addon.ForeverGearRating
    local tick, parked = ui.LayoutContextControls, false
    function ui:LayoutContextControls(...)
        local job = rating.work
        if not parked and job and job.owner == "view refresh" and self:GetSelection().tab == "Equipped" then
            parked = true
            job.notBeforeFrame = GetTime()
            coroutine.yield()
        end
        return tick(self, ...)
    end

    local frames = 0
    local function waitFor(condition, missing)
        for _ = 1, 180 do
            H.now = H.now + 1 / 60
            H.tick()
            assert(#H.errors == 0, table.concat(H.errors, "\n"))
            frames = frames + 1
            if condition() then return end
        end
        error(missing)
    end

    assert(ui.tabButtons.Equipped:IsVisible() and ui.settingsButton:IsVisible())
    ui.tabButtons.Equipped:Click()
    waitFor(function() return parked end, "The My Gear toolbar did not suspend its refresh")
    local render, publications = ui.RenderSettingsTab, 0
    function ui:RenderSettingsTab(...)
        assert(self.settingsBackButton:IsVisible() and not self.tabBar:IsVisible(),
            "Settings published with the superseded workspace toolbar")
        publications = publications + 1
        return render(self, ...)
    end
    assert(ui.settingsButton:IsVisible())
    ui.settingsButton:Click()
    waitFor(function() return publications > 0 end, "Settings did not publish after interrupting the toolbar")
    assert(ui.settingsPanel:IsVisible() and ui:GetSelection().tab == "Settings")
    assert(ui.settingsBackButton:IsVisible())
    ui.settingsBackButton:Click()
    waitFor(function() return ui.tabBar:IsVisible() and ui.gearFrame and ui.gearFrame:IsVisible() end,
        "The normal Back button did not restore My Gear")
    assert(ui:GetSelection().tab == "Equipped" and not ui.settingsPanel:IsVisible())
    print("settings toolbar suspension recovered", publications, frames)
end
