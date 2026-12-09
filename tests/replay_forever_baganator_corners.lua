-- Actual Baganator layout publications decide which corner can display a
-- verified copy. Hold the inventory and scoring context fixed.
return function(evidence, start, item, owner, enter, leave)
    local H, scene, fps = evidence.harness, evidence.scene, evidence.fps
    local tooltip = GameTooltip
    tooltip:Hide()
    evidence.drain(fps)
    local states = {"C00", "C10", "O00", "O01", "O10", "O11"}
    local actions = {"open", "close", "compete", "release", "hover", "leave", "redraw", "matchingFact", "otherFact"}
    local function expected(source, action)
        local panel, higher, hover = source:match("^(.)(.)(.)$")
        if action == "open" then return "O" .. higher .. hover end
        if action == "close" then return "C" .. higher .. "0" end
        if action == "compete" then return panel .. "1" .. hover end
        if action == "release" then return panel .. "0" .. hover end
        if action == "hover" and panel == "O" and hover == "0" then return panel .. higher .. "1" end
        if action == "leave" and panel == "O" and hover == "1" then return panel .. higher .. "0" end
        if action == "redraw" or action == "matchingFact" or action == "otherFact" then return source end
    end
    local function readState()
        local open = scene.panel:IsVisible()
        local higher = scene:CornerCompetitor()
        local hover = tooltip:IsShown()
        if open then
            local row = owner()
            assert(row.BGR.itemLocation.bagID == item.bagID and row.BGR.itemLocation.slotIndex == item.slotID)
            assert(row.cornerPlugins.first:IsVisible() == higher and row.cornerPlugins.big_bis_list:IsVisible() ~= higher
                and not row.cornerPlugins.last:IsVisible(), "The settled exact badge lost the host corner ordering")
            if hover then
                local native = assert(tooltip:GetPrimaryTooltipInfo())
                assert(tooltip:GetOwner() == row and native.getterName == "GetBagItem" and native.tooltipData.id == item.itemID)
                local text = H.tooltipText(tooltip)
                assert(text:find("When you need hit", 1, true) and text:find("Pre-Raid best owned", 1, true),
                    "Corner arbitration displaced the first eligible tooltip advice")
            end
        else assert(not hover, "Closing the storage container retained its native hover") end
        return (open and "O" or "C") .. (higher and "1" or "0") .. (hover and "1" or "0")
    end
    local function redraw()
        Baganator.API.RequestItemButtonsRefresh({scene.host.Constants.RefreshReason.ItemWidgets})
    end
    if os.getenv("BBL_HOVER_CORNER_RECYCLE") == "1" then
        local row = owner()
        local widget = assert(row.cornerPlugins.big_bis_list)
        assert(widget:IsVisible(), "The replay needs an already-badged row")
        local destinationSlot
        for slot = 1, C_Container.GetContainerNumSlots(item.bagID) do
            if not scene.slots[item.bagID .. ":" .. slot] then destinationSlot = slot; break end
        end
        assert(destinationSlot, "The replay needs a vacant slot in the same bag")
        scene:CornerCompetitor(true)
        redraw()
        evidence.drain(fps)
        assert(row.cornerPlugins.first:IsVisible() and not widget:IsVisible())
        local before, scores = scene.draws(), evidence.read().scores
        local destination = scene:MoveSlot(item, destinationSlot)
        scene.registry:TriggerEvent("RefreshStateChange", {[scene.host.Constants.RefreshReason.Layout] = true})
        local function verify()
            local found
            for _, layout in ipairs(scene.panel.activeLayouts) do
                for _, button in ipairs(layout.buttons) do
                    local location = button.BGR.itemLocation
                    if location and location.bagID == destination.bagID and location.slotIndex == destination.slotID then
                        found = button
                    end
                end
            end
            assert(found == row and row:GetID() == destinationSlot and row.BGR.itemLink == item.itemLink,
                "The pinned category did not rebind the original row to its new slot")
            assert(row.cornerPlugins.first:IsVisible() and not widget:IsVisible(),
                "The recycled row displayed its previous addon corner ahead of the competitor")
        end
        verify()
        assert(scene.draws() == before + 1, "The actual location change must publish one layout")
        -- WoW location changes during the host pass need its one queued retry.
        -- The host competitor wins both passes and never calls the addon corner.
        for _ = 1, 14 do
            evidence.tick(fps)
            verify()
            assert(scene.draws() <= before + 2, "An unchanged competing corner scheduled a third Baganator layout")
        end
        print("recycled-competing-corner", scene.draws() - before, item.slotID, destination.slotID,
            evidence.read().scores - scores)
        assert(scene.draws() == before + 2, "The settled competing corner missed the one follow-up")
        return
    end
    local publishing
    local layout = scene.panel.UpdateForCharacter
    function scene.panel:UpdateForCharacter(...)
        layout(self, ...)
        if publishing then
            publishing.layouts = publishing.layouts + 1
            assert(publishing.layouts <= 8, "An unchanged competing corner kept scheduling Baganator layouts")
            local seen = readState()
            assert(seen == publishing.target, "A Baganator layout published the old corner or hover")
            print(table.concat({"publication", publishing.source, publishing.action, "intervening",
                publishing.target, seen}, "\t"))
        end
    end
    local function play(source, action)
        assert(readState() == source)
        local target = expected(source, action)
        publishing = {source = source, action = action, target = target or source, layouts = 0}
        local before = evidence.read().scores
        if action == "hover" then assert((scene.panel:IsVisible() and not tooltip:IsShown()) == (target ~= nil)) end
        if action == "leave" then assert((tooltip:IsShown() == true) == (target ~= nil)) end
        if target then
            if action == "open" then scene.panel:Show(); redraw()
            elseif action == "close" then
                if tooltip:IsShown() then leave() end
                scene.panel:Hide()
            elseif action == "compete" or action == "release" then
                scene:CornerCompetitor(action == "compete")
                redraw()
            elseif action == "hover" then
                enter()
                assert(readState() == target, "The first eligible hover missed saved advice")
                print(table.concat({"publication", source, action, "first", target, target}, "\t"))
            elseif action == "leave" then leave()
            elseif action == "redraw" then redraw()
            elseif action == "matchingFact" then H.fireEvent("GET_ITEM_INFO_RECEIVED", item.itemID, true)
            else H.fireEvent("GET_ITEM_INFO_RECEIVED", 2901, true) end
        end
        evidence.drain(fps)
        local seen = readState()
        assert(seen == publishing.target, source .. "/" .. action .. " reached " .. seen .. " instead of " .. publishing.target)
        assert(evidence.read().scores == before, "Changing corner visibility rescored an unchanged exact copy")
        print(table.concat({"publication", source, action, "settled", publishing.target, seen}, "\t"))
        publishing = nil
        return seen, target
    end

    local function path(from, to)
        local queue, routes, index = {from}, {[from] = {}}, 1
        while queue[index] and not routes[to] do
            local current = queue[index]
            index = index + 1
            for _, action in ipairs(actions) do
                local target = expected(current, action)
                if target and not routes[target] then
                    local steps = {unpack(routes[current])}
                    steps[#steps + 1] = action
                    queue[#queue + 1], routes[target] = target, steps
                end
            end
        end
        return assert(routes[to])
    end
    local current = readState()
    local function visit(target)
        local steps = path(current, target)
        for _, action in ipairs(steps) do current = play(current, action) end
        assert(current == target)
        return table.concat(steps, ",")
    end
    for _, action in ipairs(actions) do
        visit(start)
        local target
        current, target = play(start, action)
        print(table.concat({"model", "direct", start, action, target or "unavailable", current}, "\t"))
    end
    for _, target in ipairs(states) do
        visit(start)
        local steps = visit(target)
        print(table.concat({"model", "pair", start, steps, target, current}, "\t"))
    end
    local before = scene.draws()
    for _ = 1, 8 do evidence.tick(fps) end
    assert(scene.draws() == before and readState() == current, "A settled competing corner resumed drawing")
end
