-- Continue the existing two-row acquisition replay after Clear All. The model
-- fixes the character, the phase and one target item, and has no other stars.
return function(H, addon, ui, requested)
    local helm = 18718
    local tabs = {list = "By Slot", wishlist = "Wishlist"}
    local states, byId = {}, {}
    local function stateFor(view, saved, undo)
        return byId[view .. (saved and "+" or "-") .. (undo and "u" or "-")]
    end
    for _, view in ipairs({"list", "wishlist"}) do
        for _, saved in ipairs({false, true}) do
            for _, undo in ipairs({false, true}) do
                local id = view .. (saved and "+" or "-") .. (undo and "u" or "-")
                local state = {id = id, view = view, saved = saved, undo = undo}
                byId[id], states[#states + 1] = state, state
            end
        end
    end

    local function helmRow()
        for _, row in ipairs(ui.activeRenderFrames or {}) do
            if row:IsVisible() and ui:IsCurrentRenderFrame(row) and row.boundData and row.boundData.item_id == helm then
                return row
            end
        end
    end
    local function available(button)
        return button and button:IsVisible() and button:IsEnabled() or false
    end
    local function click(button)
        assert(available(button))
        button:Click()
    end
    local function observe()
        assert(#H.errors == 0 and not ui.failedRefresh, table.concat(H.errors, "\n"))
        local selected = ui:GetSelection().tab
        local view = selected == tabs.list and "list" or selected == tabs.wishlist and "wishlist"
        assert(view, tostring(selected))
        local wishlist = addon:GetCharacterDB().wishlist
        local saved = wishlist[tostring(helm)] ~= nil
        local row = helmRow()
        assert((row ~= nil) == (view == "list" or saved), "The visible membership disagreed with the saved Wishlist")
        if row then
            assert(available(row.actionButton) and row.actionButton.selected == saved,
                ("The visible star disagreed with the saved Wishlist in %s, item %d, saved=%s shown=%s selected=%s"):format(
                    view, helm, tostring(saved), tostring(available(row.actionButton)), tostring(row.actionButton.selected)))
        end
        local count = 0
        for key in pairs(wishlist) do assert(key == tostring(helm)); count = count + 1 end
        assert(count == (saved and 1 or 0))
        return stateFor(view, saved, available(ui.undoButton))
    end
    local function chooseRowAction(saved)
        local row = assert(helmRow())
        local label = saved and "Remove from Wishlist" or "Add to Wishlist"
        local reverse = saved and "Add to Wishlist" or "Remove from Wishlist"
        local add, choose = UIDropDownMenu_AddButton, nil
        UIDropDownMenu_AddButton = function(info)
            assert(info.text ~= reverse, "The pooled row offered the stale Wishlist action")
            if info.text == label then choose = info.func end
            return add(info)
        end
        assert(row:GetScript("OnMouseUp"))(row, "RightButton")
        UIDropDownMenu_AddButton = add
        assert(choose, "Missing actual menu action " .. label)()
    end
    local actions = {"list", "wishlist", "star", "menu", "undo", "expire"}
    local function destination(state, action)
        local view, saved, undo = state.view, state.saved, state.undo
        if tabs[action] then return stateFor(action, saved, undo) end
        if action == "star" or action == "menu" then
            if view == "list" or saved then return stateFor(view, not saved, true) end
        elseif action == "undo" and undo then
            return stateFor(view, not saved, false)
        elseif action == "expire" and undo then
            return stateFor(view, saved, false)
        end
    end

    local publications, target = 0, nil
    local originalRender = ui.RenderListModel
    function ui:RenderListModel(model)
        local prior = self.renderModelSerial
        originalRender(self, model)
        if target and self:GetSelection().tab == tabs.wishlist and self.renderModelSerial ~= prior and self.renderModel then
            local found = 0
            self:VisitListEntries(self.renderModel, 0, math.huge, function(entry)
                if entry.kind == "row" then
                    assert(entry.data.item_id == helm, "The Wishlist published an unrelated item")
                    found = found + 1
                end
            end)
            assert(found == (target.saved and 1 or 0), "An intervening Wishlist publication used old membership")
            publications = publications + 1
        end
    end

    local function replay(from, action)
        assert(observe() == from)
        target = destination(from, action)
        local control = tabs[action] and ui.tabButtons[tabs[action]] or action == "undo" and ui.undoButton
        local row = helmRow()
        if action == "star" then control = row and row.actionButton end
        if action == "menu" then
            assert((row and type(row:GetScript("OnMouseUp")) == "function" or false) == (target ~= nil))
            if target then chooseRowAction(from.saved) end
        elseif action == "expire" then
            assert(available(ui.undoButton) == (target ~= nil))
            if target then H.now = H.now + 8.01 end
        else
            assert(available(control) == (target ~= nil))
            if target then click(control) end
        end
        if target and row and target.saved ~= from.saved and row:IsVisible() then
            assert(row.actionButton.selected == target.saved, "The visible Wishlist star stayed stale after the action")
        end
        if target then H.settle() end
        local actual = observe()
        assert(actual == (target or from), ("%s %s reached %s instead of %s"):format(
            from.id, action, actual.id, (target or from).id))
        local expected = target
        target = nil
        return actual, expected
    end

    local paths = {}
    for _, from in ipairs(states) do
        local routes, queue = {[from] = {}}, {from}
        local index = 1
        while index <= #queue do
            local current = queue[index]
            index = index + 1
            for _, action in ipairs(actions) do
                local to = destination(current, action)
                if to and not routes[to] then
                    routes[to] = {unpack(routes[current])}
                    table.insert(routes[to], action)
                    queue[#queue + 1] = to
                end
            end
        end
        assert(#queue == #states)
        paths[from] = routes
    end
    local current = observe()
    local function go(to)
        local sequence = paths[current][to]
        for _, action in ipairs(sequence) do current = replay(current, action) end
        assert(current == to)
        return table.concat(sequence, ",")
    end
    local requestedState = requested and assert(byId[requested], "Unknown Wishlist start state")
    local starts = requestedState and {requestedState} or states
    for _, from in ipairs(starts) do
        for _, action in ipairs(actions) do
            go(from)
            local expected
            current, expected = replay(from, action)
            print(table.concat({"model", "direct", from.id, action, expected and expected.id or "unavailable", current.id}, "\t"))
        end
        for _, to in ipairs(states) do
            go(from)
            local sequence = go(to)
            print(table.concat({"model", "pair", from.id, sequence, to.id, current.id}, "\t"))
        end
    end
    print(("Wishlist publications checked: %d"):format(publications))
end
