-- Follow one exact saved recommendation through the list, empty or populated
-- Wishlist, and the Settings return for each tab. The fixture fixes the class,
-- phase, table order, target item and all other collection entries.
return function(H, addon, ui, start, menu, options, mouseInput, scenario)
    io.stdout:setvbuf("line")
    local helm = 18718
    local tabs = {list = "By Slot", wishlist = "Wishlist"}
    local returns = {["settings-list"] = "list", ["settings-wishlist"] = "wishlist"}
    local actions = {"list", "wishlist", "settings", "back", "star", "menu", "undo", "expire", "browse"}
    local states = {}
    local function key(view, saved, undo)
        return view .. (saved and "+" or "-") .. (undo and "u" or "-")
    end
    for _, view in ipairs({"list", "wishlist", "settings-list", "settings-wishlist"}) do
        for _, saved in ipairs({false, true}) do
            for _, undo in ipairs({false, true}) do
                states[#states + 1] = key(view, saved, undo)
            end
        end
    end

    local function available(button)
        return button and button:IsVisible() and button:IsEnabled() or false
    end
    local function helmRow()
        for _, row in ipairs(ui.activeRenderFrames or {}) do
            if row:IsVisible() and ui:IsCurrentRenderFrame(row) and row.boundData and row.boundData.item_id == helm then
                return row
            end
        end
    end
    local function browseButton()
        for _, button in ipairs(ui.emptyActions or {}) do
            if available(button) and button.label:GetText() == "Browse items" then return button end
        end
    end
    local function describe()
        assert(#H.errors == 0 and not ui.failedRefresh, table.concat(H.errors, "\n"))
        local character = addon:GetCharacterDB()
        local selected = character.selection.tab
        local view = assert(selected == tabs.list and "list" or selected == tabs.wishlist and "wishlist", tostring(selected))
        local wishlist = character.wishlist
        for entry in pairs(wishlist) do
            assert(entry == tostring(helm), "The saved Wishlist contains a different item")
        end
        return ui.settingsSelection and "settings-" .. view or view, wishlist[tostring(helm)] ~= nil, available(ui.undoButton)
    end
    local emptyText = "No saved items yet. Select a star beside an item to save it here."
    local function checkRows(model, view)
        local seen = {}
        ui:VisitListEntries(model, 0, math.huge, function(entry)
            if entry.kind == "row" then seen[#seen + 1] = entry.data.item_id end
        end)
        local expectedKey, expectedRows = "wishlist", "18718"
        if view == "list" then expectedKey, expectedRows = "bisList", "18718,22334" end
        assert(model.viewKey == expectedKey and table.concat(seen, ",") == expectedRows,
            "An intervening Wishlist route published the wrong table items")
    end

    local targetView, targetSaved, priorDisplay
    local render = ui.RenderListModel
    function ui:RenderListModel(model)
        local serial = self.renderModelSerial
        render(self, model)
        if targetView == "wishlist" and self.renderModelSerial ~= serial then
            assert(targetSaved, "The Wishlist published a row after its removal")
            checkRows(self.renderModel, targetView)
        end
    end

    local function checkContent(view, saved, pendingAllowed)
        if returns[view] then
            if not (ui.settingsPanel and ui.settingsPanel:IsVisible()) then
                assert(pendingAllowed, "Settings never drew its panel")
                return true
            end
            local label = view == "settings-list" and "Back to BiS List" or "Back to Wishlist"
            assert(available(ui.settingsBackButton) and ui.settingsBackButton.label:GetText() == label
                and not ui.tabBar:IsVisible(), "Settings lost its Wishlist return target")
            return false
        end
        assert(not (ui.settingsPanel and ui.settingsPanel:IsVisible()), "Settings stayed visible after returning")
        if not ui.contentPanel:IsVisible() then
            assert(pendingAllowed, "The workspace never drew its content")
            return true
        end
        local row = helmRow()
        local message = ui.emptyLabel:IsVisible() and ui.emptyLabel:GetText()
        if pendingAllowed and view == "wishlist" then
            if message == "Loading" and not row then return true end
            -- While a collection write is acknowledged, the previous snapshot
            -- may stay mounted. A new render must carry the new membership.
            if priorDisplay and priorDisplay.membershipChanged and ui.renderModelSerial == priorDisplay.serial
                    and ui.renderModel == priorDisplay.model and (row ~= nil) ~= saved then
                assert(ui.statusText:GetText():find("Grand Crusader's Helm", 1, true),
                    "Changing Wishlist membership left the old display without acknowledging the item")
                assert(not row or row.actionButton.selected == saved, "The retained row showed an obsolete star")
                return true
            end
        end
        if view == "wishlist" and not saved then
            assert(not row and not ui.renderModel and not ui.stickyHeaderMode and message == emptyText and browseButton(),
                ("The empty Wishlist lost its message or Browse items control: row=%s model=%s header=%s message=%s status=%s pending=%s")
                    :format(tostring(row ~= nil), tostring(ui.renderModel and ui.renderModel.viewKey), tostring(ui.stickyHeaderMode),
                        tostring(message), tostring(ui.statusText:GetText()), tostring(pendingAllowed)))
        else
            checkRows(assert(ui.renderModel, ("The populated table was missing from %s: notice=%s status=%s browse=%s request=%s pending=%s")
                :format(view, tostring(message), tostring(ui.statusText:GetText()), tostring(browseButton() ~= nil),
                    tostring(ui.statusRequest and ui.statusRequest.state), tostring(pendingAllowed))), view)
            assert(row and available(row.actionButton) and row.actionButton.selected == saved,
                ("The visible Wishlist star disagreed with the saved item: view=%s saved=%s row=%s star=%s status=%s pending=%s")
                    :format(view, tostring(saved), tostring(row ~= nil), tostring(row and row.actionButton.selected),
                        tostring(ui.statusText:GetText()), tostring(pendingAllowed)))
            if view == "list" then assert(ui.stickyHeaderMode == "phase", "The By Slot table lost its phase columns") end
        end
        return false
    end

    local function observe(pendingAllowed)
        local view, saved, undo = describe()
        local pending = checkContent(view, saved, pendingAllowed)
        return key(view, saved, undo) .. (pending and "-pending" or "")
    end
    local function chooseRowAction(row, saved)
        local label = saved and "Remove from Wishlist" or "Add to Wishlist"
        local reverse = saved and "Add to Wishlist" or "Remove from Wishlist"
        mouseInput("RightButton")
        assert(row:GetScript("OnMouseUp"))(row, "RightButton")
        assert(menu:IsVisible() and menu.dropdown == ui.itemActionMenu, "The row did not open its native action menu")
        assert(available(options[label]) and not available(options[reverse]), "The pooled row offered the stale Wishlist action")
        mouseInput("LeftButton", true)
        options[label]:Click()
        assert(not menu:IsVisible(), "The native Wishlist action did not close the row menu")
    end

    local function destination(source, action)
        local view, saved, undo = source:match("^(.+)([+-])([u-])$")
        saved, undo = saved == "+", undo == "u"
        if action == "undo" and undo then return key(view, not saved, false) end
        if action == "expire" and undo then return key(view, saved, false) end
        if action == "settings" then return key(returns[view] and view or "settings-" .. view, saved, undo) end
        if returns[view] then
            if action == "back" then return key(returns[view], saved, undo) end
            return
        end
        if tabs[action] then return key(action, saved, undo) end
        if action == "browse" and view == "wishlist" and not saved then return key("list", saved, undo) end
        if (action == "star" or action == "menu") and (view == "list" or saved) then return key(view, not saved, true) end
    end

    local function play(source, action, execution)
        assert(observe() == source)
        local expected = destination(source, action)
        local target = expected or source
        targetView, targetSaved = target:match("^(.+)([+-])[u-]$")
        targetSaved = targetSaved == "+"
        if source:match("^wishlist[+-][u-]$") and targetView == "wishlist" then
            priorDisplay = {model = ui.renderModel, serial = ui.renderModelSerial,
                membershipChanged = source:sub(-2, -2) ~= target:sub(-2, -2)}
        end
        local row = helmRow()
        local control = tabs[action] and ui.tabButtons[tabs[action]] or ({
            back = ui.settingsBackButton, settings = ui.settingsButton, star = row and row.actionButton,
            undo = ui.undoButton, browse = browseButton(),
        })[action]
        if action == "menu" then
            assert((row and type(row:GetScript("OnMouseUp")) == "function" or false) == (expected ~= nil))
            if expected then chooseRowAction(row, source:sub(-2, -2) == "+") end
        elseif action == "expire" then
            assert(available(ui.undoButton) == (expected ~= nil))
            if expected then H.now = H.now + 8.01 end
        else
            assert(available(control) == (expected ~= nil), "Wrong action availability at " .. source .. "/" .. action)
            if expected then control:Click() end
        end
        if row and row:IsVisible() and source:sub(-2, -2) ~= target:sub(-2, -2) then
            assert(row.actionButton.selected == (target:sub(-2, -2) == "+"),
                "The visible Wishlist star stayed stale after the action")
        end
        local function sample(phase, allowPending)
            local actual = observe(allowPending)
            local pending = allowPending and target .. "-pending"
            assert(actual == target or actual == pending,
                ("%s/%s %s expected %s, saw %s"):format(source, action, phase, target, actual))
            local fields = {"publication", source, action, phase, pending and "one of " .. pending .. "|" .. target or target, actual}
            fields[7] = execution
            print(table.concat(fields, "\t"))
            return actual
        end
        H.now = H.now + 1 / 60
        H.tick()
        local returningKnownEmpty = scenario == "settings-empty" and action == "back"
        sample("first", not returningKnownEmpty)
        local tick = H.tick
        function H.tick(...)
            local active = tick(...)
            sample("intervening", true)
            return active
        end
        H.now = H.now + 1 / 60
        H.settle()
        H.tick = tick
        local actual = sample("settled")
        targetView, targetSaved, priorDisplay = nil, nil, nil
        return actual, expected
    end

    local function paths(source)
        local result, queue, at = {[source] = {}}, {source}, 1
        while at <= #queue do
            local current = queue[at]
            at = at + 1
            for _, action in ipairs(actions) do
                local nextState = destination(current, action)
                if nextState and not result[nextState] then
                    local path = {unpack(result[current])}
                    path[#path + 1] = action
                    result[nextState], queue[#queue + 1] = path, nextState
                end
            end
        end
        assert(#queue == #states)
        return result
    end
    local current = observe()
    if scenario then
        local script = assert(({
            ["settings-star"] = {target = "list--", "star", "settings", "undo", "back"},
            ["settings-empty"] = {target = "wishlist--", "star", "wishlist", "settings", "undo", "back"},
            ["settings-membership"] = {target = "wishlist+-", "star", "wishlist", "star", "settings", "undo", "back"},
        })[scenario])
        for _, action in ipairs(script) do current = play(current, action) end
        assert(current == script.target)
        return
    end
    local function go(to)
        for _, action in ipairs(assert(paths(current)[to], "Unknown Wishlist state")) do current = play(current, action) end
        assert(current == to)
    end
    for _, action in ipairs(actions) do
        go(start)
        local expected
        current, expected = play(start, action)
        print(table.concat({"model", "direct", start, action, expected or "unavailable", current}, "\t"))
    end
    go(start)
    dofile("tests/forever_transition_walk.lua")(start, states, paths, play)
end
