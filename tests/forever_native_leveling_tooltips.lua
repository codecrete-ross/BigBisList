-- Exercise the authored leveling matches through the native bag and Tooltip Settings.
return function(H, pin, native, buttons, owner, persona, scenario, nativeLevels, setLevel)
    local addon = BigBiSList
    local ui = addon.UI
    local chat = dofile("tests/forever_native_chat.lua")(pin)
    IsAltKeyDown = function() return true end
    chat("/bbl")
    H.settle()

    local function click(button)
        assert(button and button:IsVisible() and button:IsEnabled(), "The Tooltip Settings control is unavailable")
        button:Click("LeftButton")
        H.settle()
    end
    local function settings()
        chat("/bbl settings")
        H.settle()
        click(ui.settingsWidgetPools.navigation[1].buttons.tooltips)
        assert(ui.settingsPanel:IsVisible() and ui.settingsSection == "tooltips")
    end
    local function heading(title, control)
        for _, header in ipairs(ui.settingsWidgetPools["action-header"]) do
            if header:IsVisible() and header.label:GetText() == title then
                click(header[control])
                return
            end
        end
        error("The visible Tooltip Settings heading is missing: " .. title)
    end

    local expected = {
        others = {"Hunter Beast mastery", "Hunter Marksmanship", "Hunter Survival", "Mage Arcane", "Mage Fire", "Mage Frost",
            "Priest Discipline", "Priest Holy", "Priest Shadow", "Rogue Assassination", "Rogue Combat", "Rogue Subtlety",
            "Warlock Affliction", "Warlock Demonology", "Warlock Destruction", "Warrior Arms", "Warrior Fury", "Warrior Protection"},
        none = {},
        mage = {"Mage Arcane", "Mage Fire", "Mage Frost"},
    }
    local function cloakText(specs)
        local lines = {persona.itemName}
        if #specs > 0 then lines[#lines + 1] = "Big BiS List" end
        for _, label in ipairs(specs) do
            lines[#lines + 1] = label
            lines[#lines + 1] = "Guide pick"
            lines[#lines + 1] = "Guide: Leveling 1-2"
        end
        return table.concat(lines, "\n")
    end
    local function sample(playerLevel)
        local tooltip = GameTooltip
        local info = assert(tooltip:GetPrimaryTooltipInfo())
        local state = assert(tooltip.__bigBisListState)
        assert(tooltip:IsShown() and tooltip:IsOwned(owner) and info.getterName == "GetBagItem"
            and info.tooltipData.id == persona.item and tooltip.lines[1] == persona.itemName,
            "The stationary bag lost the native item tooltip")
        assert(state.player and state.player.level == playerLevel and state.player.class == persona.name)
        return H.tooltipText(tooltip)
    end
    local function follow(label, playerLevel, check)
        local tick, frame, previous = H.tick, 0, nil
        local function observe(phase)
            local visible = sample(playerLevel)
            check(visible, phase)
            if frame == 1 or phase == "settled" or visible ~= previous then
                print("native-leveling-tooltip", scenario, label, phase, playerLevel, frame,
                    native:Postcalls(), (visible:gsub("\n", " | ")))
            end
            previous = visible
        end
        H.tick = function()
            local active = tick()
            frame = frame + 1
            observe("frame")
            return active
        end
        H.settle()
        H.tick = tick
        observe("settled")
        assert(#H.errors == 0, table.concat(H.errors, "\n"))
    end
    local function beginHover()
        click(ui.settingsBackButton)
        assert(not ui.settingsPanel:IsVisible())
        buttons:Enter(owner, buttons.native)
    end

    if scenario == "leveling-filters" then
        local function confirmCloak(label)
            beginHover()
            local wanted, ready = cloakText(expected[label]), false
            local function check(visible, phase)
                if not ready and phase ~= "settled" and visible == persona.itemName then return end
                assert(visible == wanted, "The native leveling tooltip changed its authored items or spec order")
                ready = true
            end
            check(sample(1), "native entry")
            follow(label, 1, check)
            buttons:Leave()
        end
        settings(); heading("Paladin", "noneButton"); confirmCloak("others")
        settings(); heading("Tooltip Specs", "noneButton"); confirmCloak("none")
        settings(); heading("Mage", "allButton"); confirmCloak("mage")
        assert(native:Postcalls() == 3)
    else
        settings()
        heading("Tooltip Specs", "noneButton")
        heading("Druid", "classToggle")
        local feralTank
        for _, row in ipairs(ui.settingsWidgetPools.toggle) do
            if row:IsVisible() and row.label:GetText() == "Feral tank" then feralTank = row.button; break end
        end
        click(feralTank)

        local expectedRanges = {[24] = "20-39/2/packed,20-24/2/manual", [25] = "25-27/2/manual,20-39/2/packed"}
        local observedRanges = {}
        local getMatches = addon.GetLevelingTooltipMatches
        function addon:GetLevelingTooltipMatches(id, class, spec, level, ...)
            local matches = getMatches(self, id, class, spec, level, ...)
            if id == persona.item then
                assert(class == persona.name and spec == nil)
                local ranges = {}
                for _, use in ipairs(matches) do
                    assert(use.class == "Druid" and use.spec == "Feral tank" and use.slot == "Idol")
                    ranges[#ranges + 1] = ("%d-%d/%d/%s"):format(use.level_min, use.level_max, use.rank,
                        use.computed_recommendation and "packed" or "manual")
                end
                assert(table.concat(ranges, ",") == expectedRanges[level], "The native leveling tooltip sorted overlapping ranges incorrectly")
                observedRanges[level] = true
            end
            return matches
        end

        local function visibleIdol(ranges)
            return persona.itemName .. "\nBig BiS List\nWowhead · Quest · Aquatic Form · Guaranteed"
                .. "\nDruid Feral tank\nGuide pick\nGuide: " .. ranges
        end
        local old = visibleIdol("Leveling 20-24, Leveling 20-39")
        local current = visibleIdol("Leveling 20-39, Leveling 25-27")
        beginHover()
        follow("cold", 24, function(visible, phase)
            assert(visible == old or phase ~= "settled" and visible == persona.itemName)
        end)
        local revision = addon.ForeverScoring.revision
        H.fireEvent("PLAYER_LEVEL_UP", 25, 34, 0, 1, 0, 2, 1, 2, 1, 0)
        follow("early notification", 24, function(visible) assert(visible == old) end)
        assert(#nativeLevels == 0 and addon.ForeverScoring.revision == revision)
        setLevel(25)
        H.fireEvent("PLAYER_LEVEL_CHANGED", 24, 25, true)
        follow("applied level", 25, function(visible)
            assert(not visible:find("Leveling 20-24", 1, true), "The expired authored range survived the first applied-level draw")
            assert(visible == current, "The renewed authored advice altered the native tooltip layout or missed its eligible draw")
        end)
        H.fireEvent("PLAYER_LEVEL_CHANGED", 25, 25, true)
        follow("duplicate notification", 25, function(visible) assert(visible == current) end)
        assert(observedRanges[24] and observedRanges[25] and nativeLevels[1] == 25 and nativeLevels[2] == 25
            and native:Postcalls() == 1 and addon.ForeverScoring.revision == revision + 1)
    end
    print("native-leveling-tooltip-pass", scenario)
end
