-- Exercise both real Settings toggles while a verified storage badge is visible.
-- The paired host exposes its widget independently of any addon advice result.
return function(H, kind, getBadge, settle, hover)
    local addon, ui = BigBiSList, BigBiSList.UI
    local profile = addon:GetAccountDB().profile.gearHighlights
    local function badgeVisible()
        local badge = getBadge()
        return badge and badge:IsVisible() and badge.visualKey ~= nil or false
    end
    assert(badgeVisible(), "Settings control requires a settled positive badge")
    SlashCmdList.BIGBISLIST("")
    settle()
    local workspace = ui:GetSelection().tab
    assert(ui.settingsButton:IsVisible())
    ui.settingsButton:Click()
    settle()
    assert(ui.settingsPanel:IsVisible())
    local section = ui.settingsWidgetPools.navigation[1].buttons.gearhighlights
    assert(section:IsVisible())
    section:Click()
    settle()

    local labels, keys = {bags = "Gear in bags", bank = "Gear in your bank"}, {"bags", "bank"}
    local function checkButton(key)
        for _, row in ipairs(ui.settingsWidgetPools.toggle) do
            if row:IsVisible() and row.label:GetText() == labels[key] then return row.button end
        end
        error("Missing storage highlight checkbox")
    end
    local function state()
        assert(badgeVisible() == profile[kind], "Storage badge did not settle on the selected setting")
        for _, key in ipairs(keys) do
            assert((checkButton(key):GetChecked() == true) == profile[key], "Settings checkbox did not reflect the saved choice")
        end
        return (profile.bags and "1" or "0") .. (profile.bank and "1" or "0")
    end
    local function click(key)
        checkButton(key):Click()
        settle()
        state()
        hover()
        settle()
        return state()
    end
    local function reach(target)
        local route, from = {}, state()
        for index, key in ipairs(keys) do
            if from:sub(index, index) ~= target:sub(index, index) then
                click(key)
                route[#route + 1] = key
            end
        end
        assert(state() == target)
        return table.concat(route, ",")
    end
    local initial = state()
    local states = {"00", "01", "10", "11"}
    for _, from in ipairs(states) do
        for index, key in ipairs(keys) do
            reach(from)
            local first, second = from:sub(1, 1), from:sub(2, 2)
            local expected = index == 1 and (first == "1" and "0" or "1") .. second
                or first .. (second == "1" and "0" or "1")
            local seen = click(key)
            assert(seen == expected)
            print("storage-settings-direct", kind, from, key, expected, seen)
        end
        for _, to in ipairs(states) do
            reach(from)
            local route = reach(to)
            print("storage-settings-pair", kind, from, route, to, state())
        end
    end
    reach(initial)
    assert(ui.settingsBackButton:IsVisible())
    ui.settingsBackButton:Click()
    settle()
    assert(ui:GetSelection().tab == workspace and not ui.settingsPanel:IsVisible() and #H.errors == 0)
    print("storage-settings-passed", kind, 4, 8, 16)
end
