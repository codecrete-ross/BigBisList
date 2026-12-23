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
    -- Observe the fixture counts at the successful scan. An active aura
    -- can coexist with banked copies, so its label cannot establish stock.
    local confirmed, scans = nil, 0
    local scan = ui.ScanBankItems
    function ui:ScanBankItems(...)
        local count = stacks[6][1] or 0
        local ok = scan(self,...)
        if ok then confirmed, scans = count, scans+1 end
        return ok
    end
    if arg[5] == "explore" then
        assert(not ui.personalBankOpen and not ui.refreshJob, "Expected settled closed bank")
        H.fireEvent("UNIT_AURA","player",{isFullUpdate=true})
        assert(ui.refreshJob and ui.refreshJob.priority == 0, "Closed-bank aura priority changed")
        settle()
    end
    H.fireEvent("BANKFRAME_OPENED")
    H.fireEvent("BAG_UPDATE", 0)
    H.fireEvent("BAG_UPDATE_DELAYED")
    settle()
    if arg[5] == "explore" then
        ui:ScheduleRefresh(nil,"control")
        local existing = assert(ui.refreshJob)
        assert(existing.priority == 0)
        H.fireEvent("UNIT_AURA","player",{isFullUpdate=true})
        assert(ui.refreshJob == existing and existing.priority == 0,"Existing control refresh was demoted")
        settle()
    end
    ui.enhancementSwitchButtons[3]:Click()
    settle()
    ui.searchBox:SetText("Elixir of the Mongoose")
    ui.searchBox.scripts.OnTextChanged(ui.searchBox, true)
    H.now = H.now + 1
    settle()

    local function read(phase)
        local found
        for _, frame in ipairs(H.frames) do
            if frame.boundMode == "enhance" and frame.boundData and frame:IsVisible() then
                assert(not found and frame.boundData.item_id == 13452, "Unexpected filtered supply row")
                local status = frame.cells.readiness:GetText()
                local bank = assert(confirmed,"Missing bank snapshot")
                if phase and arg[5] == "explore" then
                    print("snapshot",phase,scans,bank,stacks[6][1] or 0,
                        not not ui.pendingPersonalBankScan,not not ui.ownershipCheck)
                end
                local application = frame.cells.application:GetText()
                assert((application:find("\n", 1, true) ~= nil) == (status == "Active"))
                assert(application:match("^[^\n]+") == "Bags 0 · Bank " .. bank,
                    "Supply inventory disagrees with completed scan: "..application.." expected bank "..bank)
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
        local reverse = arg[5] == "aura-first"
        if changedBank and not reverse then H.fireEvent("PLAYERBANKSLOTS_CHANGED",1) end
        H.fireEvent("UNIT_AURA", "player",{isFullUpdate=true})
        if changedBank and reverse then H.fireEvent("PLAYERBANKSLOTS_CHANGED",1) end
        local function sample(phase)
            local observed = read(phase)
            if phase == "settled" then
                assert(confirmed == (stacks[6][1] or 0),"Bank scan did not confirm the final inventory")
            end
            local expected = labels[target]
            assert(observed == expected, source .. "/" .. action .. " " .. phase ..
                " displayed " .. observed .. " instead of " .. expected)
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
    if arg[5] == "explore" or arg[5] == "aura-first" then
        current = play(current,"deposit",nil,true)
        local before = scans
        aura = {spellId=17538, expirationTime=0}
        H.fireEvent("UNIT_AURA","player",{isFullUpdate=true})
        settle()
        assert(read("active-with-stock") == "Active" and confirmed == 4 and scans == before,
            "Aura change lost banked supplies or rescanned inventory")
        aura = nil
        H.fireEvent("UNIT_AURA","player",{isFullUpdate=true})
        settle()
        assert(read() == "In bank")
        restore()
    end
    dofile("tests/forever_transition_walk.lua")(origin, states, paths, play)
end
