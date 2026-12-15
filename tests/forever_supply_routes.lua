-- Protection, Pre-Raid. Keep the searched supply visible through bank and aura updates.
return function(H, ui, stacks, settle, origin)
    local states = {"absent", "active", "restricted", "bank"}
    local labels = {absent="Missing", active="Active", restricted="Unconfirmed", bank="In bank"}
    local events = {remove="absent", apply="active", restrict="restricted", deposit="bank"}
    local actions = {"remove", "apply", "restrict", "deposit", "duplicate"}
    local aura, secret = nil, {}
    issecretvalue = function(value) return value == secret end
    C_UnitAuras.GetPlayerAuraBySpellID = function(spell)
        if spell == 17538 then return aura end
    end
    stacks[0], stacks[6] = {}, {}
    Enum = Enum or {}
    Enum.BankType = {Character=1}
    C_Bank = {FetchPurchasedBankTabIDs=function() return {6} end}
    H.fireEvent("BANKFRAME_OPENED")
    H.fireEvent("BAG_UPDATE", 0)
    H.fireEvent("BAG_UPDATE_DELAYED")
    settle()
    ui.enhancementSwitchButtons[3]:Click()
    settle()
    ui.searchBox:SetText("Elixir of the Mongoose")
    ui.searchBox.scripts.OnTextChanged(ui.searchBox, true)
    H.now = H.now + 1
    settle()

    local function read()
        local found
        for _, frame in ipairs(H.frames) do
            if frame.boundMode == "enhance" and frame.boundData and frame:IsVisible() then
                assert(not found and frame.boundData.item_id == 13452, "Unexpected filtered supply row")
                local status = frame.cells.readiness:GetText()
                local bank = status == "In bank" and 4 or 0
                assert(frame.cells.application:GetText():match("^[^\n]+$") == nil or status ~= "Active")
                assert(frame.cells.application:GetText():match("^[^\n]+") == "Bags 0 · Bank " .. bank,
                    "Supply status and visible inventory disagree")
                found = status
            end
        end
        return assert(found, "The filtered supply disappeared")
    end

    local function play(source, action, token, setup)
        local target = events[action] or source
        assert(read() == labels[source])
        local changedBank = (source == "bank") ~= (target == "bank")
        stacks[6] = target == "bank" and {4} or {}
        aura = nil
        if target == "active" then aura = {spellId=17538, expirationTime=0} end
        if target == "restricted" then aura = {spellId=17538, expirationTime=secret} end
        if changedBank then H.fireEvent("PLAYERBANKSLOTS_CHANGED") end
        H.fireEvent("UNIT_AURA", "player")
        local published = false
        local function sample(phase)
            local observed = read()
            local expected = labels[target]
            if not published and phase ~= "settled" and source ~= target then
                expected = "one of " .. labels[source] .. "|" .. labels[target]
                assert(observed == labels[source] or observed == labels[target], "Unexpected supply publication")
            else
                assert(observed == expected, source .. "/" .. action .. " displayed " .. observed .. " instead of " .. expected)
            end
            published = published or observed == labels[target]
            if not setup then
                print(table.concat({"publication", source, action, phase, expected, observed, token}, "\t"))
            end
        end
        local tick, first = H.tick, true
        H.tick = function()
            local result = tick()
            sample(first and "first" or "intervening")
            first = false
            return result
        end
        settle()
        H.tick = tick
        sample("settled")
        return target, target
    end

    local function paths()
        local routes = {}
        for action, destination in pairs(events) do routes[destination] = {action} end
        return routes
    end
    local current = "absent"
    local function restore()
        if current ~= origin then current = play(current, paths()[origin][1], nil, true) end
    end
    for index, action in ipairs(actions) do
        restore()
        print("direct-start", origin, action, index)
        current = play(origin, action)
        print("model", "direct", origin, action, current, current)
    end
    restore()
    dofile("tests/forever_transition_walk.lua")(origin, states, paths, play)
end
