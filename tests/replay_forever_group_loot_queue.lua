-- Fixed five-roll sequence. Four native cards can be shown at once.
return function(evidence, start, exercise)
    local H, cards, offers, active = evidence.harness, evidence.cards, evidence.offers, evidence.active
    local mark, advise, pointer, iconUpdate = evidence.mark, evidence.advise, evidence.pointer, evidence.iconUpdate
    local row = cards[1]
    local panel, tooltip = GroupLootContainer, GameTooltip
    local states = {"E", "P0", "P1", "Q0", "Q1", "W0", "W1", "R0", "R1", "T"}
    local actions = {"fill", "queue", "cancelWaiting", "cancelFront", "clear", "hover", "leave", "unrelated"}
    local function expected(source, action)
        local pane, hover = source:sub(1, 1), source:sub(2)
        if action == "unrelated" then return source end
        if action == "fill" and pane == "E" then return "P0" end
        if action == "clear" and pane ~= "E" then return "E" end
        if action == "queue" and pane == "P" then return "Q" .. hover end
        if action == "cancelWaiting" and pane == "Q" then return "W" .. hover end
        if action == "cancelFront" then
            if pane == "Q" then return "R" .. hover end
            if pane == "P" or pane == "W" or pane == "R" then return "T" end
        end
        if action == "hover" and hover == "0" then return pane .. "1" end
        if action == "leave" and hover == "1" then return pane .. "0" end
    end
    local function observed(allowPendingTooltip)
        local count, head = 0, row:IsVisible() and row.rollID
        for _, card in ipairs(cards) do
            if card:IsVisible() then
                count = count + 1
                assert(active()[card.rollID], "The native roll queue drew a canceled reward")
            end
        end
        local waiting = panel.waitingRolls
        if count == 0 then
            assert(#waiting == 0 and not panel:IsVisible() and not tooltip:IsShown())
            return "E"
        end
        assert(panel:IsVisible())
        if not head then
            assert(count == 3 and #waiting == 0 and not tooltip:IsShown())
            return "T"
        end
        assert(count == 4 and (active()[head] == offers.G or active()[head] == offers.L))
        local stage
        if #waiting == 1 then stage = active()[waiting[1].rollID] and "Q" or "W"
        elseif active()[head] == offers.G then stage = "P"
        else stage = "R" end
        if tooltip:IsShown() and not allowPendingTooltip then
            local info = assert(tooltip:GetPrimaryTooltipInfo())
            assert(tooltip:GetOwner() == row.IconFrame and info.getterName == "GetLootRollItem"
                and info.getterArgs[1] == head and info.tooltipData.id == active()[head].id,
                "The native queued-roll tooltip kept the previous roll")
        end
        return stage .. (tooltip:IsShown() and "1" or "0")
    end
    local function presentation(title, badge, advice)
        return table.concat({title, tostring(badge), tostring(advice)}, "|")
    end
    local function publication(source, action, phase, expected, seen)
        assert(expected == seen, source .. "/" .. action .. " " .. phase .. " expected " .. expected .. ", saw " .. seen)
        print(table.concat({"publication", source, action, phase, expected, seen}, "\t"))
    end
    local function check(source, action)
        assert(observed() == source)
        local target = expected(source, action)
        local destination = target or source
        local oldBadge, oldAdvice, oldHead = mark(row), advise(), row.rollID
        local wasHovering = source:sub(2) == "1"
        local waiting = panel.waitingRolls[1]
        local hasHead = row.IconFrame:IsVisible()
        if action == "hover" then assert((hasHead and not wasHovering) == (target ~= nil)) end
        if action == "leave" then assert(wasHovering == (target ~= nil)) end
        if target and action == "fill" then
            for index, offer in ipairs({"G", "L", "D", "L"}) do
                evidence.arrive(offer)
                local visible = 0
                for _, card in ipairs(cards) do if card:IsVisible() then visible = visible + 1 end end
                publication(source, action, "immediate", tostring(index), tostring(visible))
            end
        elseif target and action == "queue" then
            evidence.arrive("L")
            assert(panel.waitingRolls[1] and panel.waitingRolls[1].rollID ~= oldHead)
        elseif target and action == "cancelWaiting" then
            evidence.cancel(waiting.rollID)
        elseif target and action == "cancelFront" then
            if wasHovering and source:sub(1, 1) ~= "Q" then pointer(false) end
            evidence.cancel(oldHead)
            if source:sub(1, 1) == "Q" then
                assert(row.rollID == waiting.rollID and observed(true) == target, "The first queued roll did not reuse the released card")
                local beforeUpdate = tooltip:IsShown() and H.tooltipText(tooltip):match("^[^\n]+") or "-"
                publication(source, action, "immediate", presentation(wasHovering and "Mark of Fordring" or "-", false, oldAdvice),
                            presentation(beforeUpdate, mark(row), advise()))
                if wasHovering then iconUpdate(row.IconFrame) end
            end
        elseif target and action == "clear" then
            if wasHovering then pointer(false) end
            evidence.cancel(nil, true)
        elseif target and (action == "hover" or action == "leave") then
            pointer(action == "hover")
        elseif action == "unrelated" then
            H.fireEvent("CANCEL_LOOT_ROLL", 1)
        end
        local sawBadge, sawAdvice = oldBadge, oldAdvice
        local function sample(phase, settled)
            assert(observed() == destination)
            local pane, hovered = destination:sub(1, 1), destination:sub(2) == "1"
            local gear = pane == "P" or pane == "Q" or pane == "W"
            local title = hovered and (gear and "Mark of Fordring" or "Linen Cloth") or "-"
            local actualTitle = tooltip:IsShown() and H.tooltipText(tooltip):match("^[^\n]+") or "-"
            for index = 2, #cards do
                local card = cards[index]
                if card:IsVisible() and active()[card.rollID] == offers.D then
                    if settled then assert(mark(card), "Identifiable ineligible equipment lost its preview badge") end
                else
                    assert(not mark(card), "A non-equipment filler drew a personal upgrade badge")
                end
            end
            local marked, advice = mark(row), advise()
            local expectedBadge = gear and (settled or sawBadge)
            local expectedAdvice = gear and hovered and (settled or sawAdvice)
            if gear and not expectedBadge or gear and hovered and not expectedAdvice then
                print(table.concat({"roll-observed", source, action, phase, actualTitle, tostring(marked), tostring(advice)}, "\t"))
            end
            if gear and not expectedBadge then
                sawBadge = marked
                expectedBadge, marked = "pending", "pending"
            end
            if gear and hovered and not expectedAdvice then
                sawAdvice = advice
                expectedAdvice, advice = "pending", "pending"
            end
            assert(#H.errors == 0, table.concat(H.errors, "\n"))
            publication(source, action, phase, presentation(title, expectedBadge, expectedAdvice),
                        presentation(actualTitle, marked, advice))
        end
        sample("first", false)
        local tick = H.tick
        H.tick = function()
            local worked = tick()
            sample("intervening", false)
            return worked
        end
        H.settle()
        H.tick = tick
        sample("settled", true)
        return destination, target
    end
    exercise(start, states, actions, expected, observed, check)
end
