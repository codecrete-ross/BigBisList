-- Follow the slot picker, painted rows and native scroll control.
return function(H, ui, addon, rating)
    local reads, missing, callbacks, requests = {}, {}, {}, {}
    local question = "Interface\\Icons\\INV_Misc_QuestionMark"
    local late, failed = 226969, 12927
    local function texture(id) return 100000 + id end
    local function itemID(query) return tonumber(query) or tonumber(tostring(query):match("item:(%d+)")) end
    local protectedTexture, priorSecretCheck = 999001, issecretvalue
    issecretvalue = function(value)
        return value == protectedTexture or priorSecretCheck and priorSecretCheck(value) or false
    end
    C_Item = C_Item or {}
    C_Item.GetItemIconByID = function(query)
        local id = itemID(query)
        if not id then return end
        if missing[id] then
            if id == failed then error("Icon data is unavailable") end
            return protectedTexture
        end
        return texture(id)
    end
    C_Item.GetItemQualityByID = function(query)
        if not missing[itemID(query)] then return 4 end
    end
    local originalInfo = GetItemInfo
    GetItemQualityColor = nil
    GetItemInfo = function(query)
        local id = itemID(query)
        if not id then return end
        reads[id] = (reads[id] or 0) + 1
        if missing[id] then return end
        local name, link, _, itemLevel, required, kind, subtype, count, slot = originalInfo(query)
        return name, link, 4, itemLevel, required, kind, subtype, count, slot, texture(id), 0
    end
    Item = {CreateFromItemID = function(_, id)
        return {ContinueWithCancelOnItemLoad = function(_, ready)
            requests[id] = (requests[id] or 0) + 1
            callbacks[id] = ready
            if not missing[id] then ready() end
            return function() end
        end}
    end}

    addon:SetContentMode("endgame")
    addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
    addon:RefreshTooltipPlayerContext()
    -- Keep the failure control inside the actual initial Shoulder viewport,
    -- including the room reserved for the stat priority line.
    addon:GetAccountDB().profile.window.height = 760
    ui:GetFilters().slots = {Head = true}
    if SlashCmdList and SlashCmdList.BIGBISLIST then SlashCmdList.BIGBISLIST("") else ui:Open() end
    H.settle()
    local request = assert(ui.currentWorkspaceTarget.request)
    assert(request.state == "ready" and ui.renderModel.complete)

    local function visible(slot)
        local offset, height = ui.contentScroll:GetVerticalScroll(), ui.contentScroll:GetHeight()
        local rows = {}
        for _, frame in ipairs(ui.activeRenderFrames) do
            local entry = frame.__bigBisBoundRenderEntry
            if entry and entry.kind == "row" and frame:IsVisible()
                and entry.bottom > offset and entry.top < offset + height then
                assert(ui:IsCurrentRenderFrame(frame) and frame.boundData.slot == slot)
                rows[#rows + 1] = frame
            end
        end
        assert(#rows > 0, "No visible rows for " .. slot)
        return rows
    end
    local function assertPaint(rows, expectedPlaceholder)
        local pending = 0
        local r, g, b = addon.Widgets:GetRankColor(4)
        for _, row in ipairs(rows) do
            local id = row.boundData.item_id
            assert(row.iconButton.itemId == id and row.nameText.fullText ~= "", "Wrong visible item identity")
            local art = row.iconButton.icon.texture
            if art == question then
                pending = pending + 1
                assert(id == expectedPlaceholder, "Stranded artwork for item " .. id)
            else
                assert(art == texture(id), "Artwork belongs to a different row")
                local color = row.nameText.textColor
                assert(color[1] == r and color[2] == g and color[3] == b, "Late art lost quality color")
            end
        end
        assert(pending == (expectedPlaceholder and 1 or 0))
    end
    assertPaint(visible("Head"))

    missing[late], missing[failed] = true, true
    local publish, sawPending, sawAvailable = ui.PublishGuidePage, false, false
    function ui:PublishGuidePage(page)
        local serial = self.renderModelSerial
        publish(self, page)
        if self.renderModelSerial == serial then return end
        for _, row in ipairs(visible("Shoulder")) do
            local id = row.boundData.item_id
            if missing[id] then
                sawPending = true
                assert(row.iconButton.icon.texture == question, "An unavailable item painted unexpected artwork")
            else
                sawAvailable = true
                assert(row.iconButton.icon.texture == texture(id), "A prepared row omitted its available artwork")
                local r, g, b = addon.Widgets:GetRankColor(4)
                local color = row.nameText.textColor
                assert(color[1] == r and color[2] == g and color[3] == b, "A prepared row omitted its available rarity")
            end
        end
    end
    assert(ui.slotPickerButton:IsVisible())
    ui.slotPickerButton:Click()
    local slots = assert(ui.slotPickerOverlay.popup.slots)
    slots.Shoulder:Click()
    slots.Head:Click()
    ui.slotPickerButton:Click()
    local started = H.now
    H.tick()
    assert(ui.currentWorkspaceTarget.request == request, "Choosing shoulders restarted preparation")
    H.settle()
    local rows = visible("Shoulder")
    local ready = 0
    for _, row in ipairs(rows) do
        if row.iconButton.icon.texture == texture(row.boundData.item_id) then ready = ready + 1 end
    end
    print(("shoulders after %.1f ms: %d/%d exact icons"):format((H.now - started) * 1000, ready, #rows))
    assert(sawPending and sawAvailable and ready > 0 and requests[late] == 1,
        "The settled filter did not exercise both first-draw art paths")

    -- A wrong item event and a failed request cannot publish another row's art.
    assert(callbacks[failed], "The failure control needs a visible item")
    callbacks[late](failed, true)
    callbacks[failed](failed, false)
    missing[late] = nil
    if os.getenv("BBL_VISIBLE_ROW_MUTATION") ~= "stranded-icon" then callbacks[late](late, true) end
    H.settle()
    assertPaint(visible("Shoulder"), failed)
    local model = ui.renderModel
    local authored
    for _, row in ipairs(visible("Shoulder")) do
        if row.boundData.item_id == late then authored = row; break end
    end
    assert(authored and authored.cells.stat_rank:GetText():find("BiS", 1, true), "The authored shoulder grade was lost")
    assert(authored.subText:GetText():find("Set bonus", 1, true), "The authored set condition was lost")
    local icon = authored.iconButton
    icon:GetScript("OnEnter")(icon)
    H.settle()
    assert(GameTooltip:GetOwner() == icon and H.tooltipText(GameTooltip):find("Set bonus", 1, true),
        "The list item hover lost its authored evidence")
    icon:GetScript("OnLeave")(icon)
    local before = reads[failed]
    H.now = H.now + 90; H.settle()
    assert(reads[failed] == before and requests[failed] == 1 and ui.renderModel == model,
        "A failed visual lookup started polling or rebuilt the page")

    -- Scroll through the real viewport and back. Locally available art is reused.
    ui.contentScroll:SetVerticalScroll(math.min(220, ui.contentScroll:GetVerticalScrollRange()))
    H.settle()
    for _, row in ipairs(visible("Shoulder")) do
        local id = row.boundData.item_id
        assert(row.iconButton.icon.texture == (id == failed and question or texture(id)), "Scroll stranded or reused the wrong art")
    end
    ui.contentScroll:SetVerticalScroll(0); H.settle()
    assertPaint(visible("Shoulder"), failed)
    assert(ui.currentWorkspaceTarget.request == request and ui.renderModel == model)
    assert(requests[late] == 1 and requests[failed] == 1)
    ui:Close(); H.settle()
end
