-- Run the existing captured filter replay and record the actual table cells.
local load = dofile
local extra = "tests/replay_forever_saved_filters.lua"
local original = load(extra)

local function normalized(value)
    return tostring(value or ""):gsub("[\r\n\t]", " "):gsub("  +", " ")
end

local function around(H, addon, spec, fps, repair)
    local check = original(H, addon, spec, fps, repair)
    local ui = addon.UI
    local testingPurposes = false
    local publish = ui.PublishGuidePage
    local function snapshot(model, reason)
        local filters = ui:GetFilters()
        if testingPurposes and filters.hideWorseThanOwned then
            print("purpose-draw",spec,reason,ui.renderModelSerial)
            return
        end
        local phase = filters.hideWorseThanOwned and "unchanged reload" or ui:GetViewState().availableNow and "clear one" or "clear all"
        local request = ui.currentWorkspaceTarget.request
        local scope = request and request.upgradeScope
        if scope then
            local n, checked, unknown = 0, 0, 0
            for key, decision in pairs(scope.states) do
                n=n+1
                if decision == "compared" then
                    checked=checked+1
                    local result = assert(scope.results[key], "Credited an item without a result")
                    local numeric = tonumber(result.gain) or tonumber(result.delta)
                    for _,value in pairs(result.purposes or {}) do numeric=numeric or tonumber(value) end
                    assert(numeric and numeric==numeric and math.abs(numeric)<math.huge,
                        "Credited an item without a finite comparison")
                else unknown=unknown+1 end
            end
            assert(checked==scope.totals.compared,"Displayed comparison count does not match the actual checks")
            print("table-evidence", spec, phase, reason, n, checked, unknown, #scope.rows, GetInventoryItemID("player", 1) or 0)
        end
        local columns = {}
        for _, button in ipairs(ui.stickyColumnHeader.columnButtons) do
            if button:IsVisible() then columns[#columns + 1] = normalized(button.label:GetText()) end
        end
        local top = ui.contentScroll:GetVerticalScroll()
        local bottom = top + ui.contentScroll:GetHeight()
        local list = {}
        for _, frame in ipairs(ui.activeRenderFrames or {}) do
            local entry = frame.__bigBisBoundRenderEntry
            if entry and entry.kind == "row" and frame:IsVisible() and entry.bottom > top and entry.top < bottom then
                local grade, source, owned = frame.cells.stat_rank, frame.cells.acquisition, frame.cells.owned
                list[#list + 1] = {
                    top = entry.top, id = entry.data.item_id, title = normalized(frame.nameText.fullText or frame.nameText:GetText()),
                    grade = grade and grade:IsShown() and normalized(grade.fullText) or "-",
                    source = source and source:IsShown() and normalized(source.fullText) or "-",
                    owned = owned and owned:IsShown() and normalized(owned.fullText) or "-",
                    personal = frame.cells.personal and normalized(frame.cells.personal:GetText()),
                    icon = normalized(frame.iconButton.icon.texture),
                    rarity = table.concat(frame.nameText.textColor or {}, ","),
                }
            end
        end
        table.sort(list, function(a, b) return a.top < b.top end)
        local status = ui.resultCountText and normalized(ui.resultCountText:GetText())
        print("table-publication", spec, phase, reason, tostring(model.complete), ui.stickyHeaderMode or "-",
              table.concat(columns, "|"), #list, status or "-", ui.renderModelSerial or 0)
        for position, row in ipairs(list) do
            print("table-cell", spec, phase, reason, position, row.id, row.title, row.grade, row.source, row.owned, row.icon, row.rarity)
            if phase~="clear all" then print("first-advice",spec,phase,reason,row.id,row.personal) end
        end
    end
    local publishedSerial, lastDraw
    function ui:PublishGuidePage(page)
        local serial = self.renderModelSerial
        publish(self, page)
        if page.model.endgameRequest and self.renderModelSerial ~= serial then
            publishedSerial = self.renderModelSerial
            snapshot(self.renderModel, "publication")
        end
    end
    local tick = H.tick
    function H.tick()
        local active = tick()
        local serial, model = ui.renderModelSerial, ui.renderModel
        if model and ui.frame and ui.frame:IsVisible() and serial ~= lastDraw
            and ui.contentListLayer:IsVisible() and addon:GetCharacterDB().selection.tab == "By Slot" then
            lastDraw = serial
            snapshot(model, serial == publishedSerial and "first eligible draw" or "separate draw")
        end
        return active
    end
    -- The two changes in this private inventory are gains for Threat only.
    -- Verify the actual cells after scrolling, including the row hidden by
    -- the initial viewport. Leave the normal filter replay at its old anchor.
    return function()
        if spec=="Protection" and not repair then
            local scroll = ui.contentScroll
            local previous = scroll:GetVerticalScroll()
            local bottom
            ui:VisitListEntries(ui.renderModel, 0, math.huge, function(entry)
                if entry.kind=="row" then bottom=entry.bottom end
            end)
            local function move(offset)
                scroll:SetVerticalScroll(offset)
                for _=1,10 do H.now=H.now+1/fps; H.tick() end
            end
            move(math.max(0,assert(bottom)-scroll:GetHeight()))
            for _, frame in ipairs(ui.activeRenderFrames) do
                local entry=frame.__bigBisBoundRenderEntry
                local offset=scroll:GetVerticalScroll()
                if entry and entry.kind=="row" and frame:IsVisible() and entry.bottom>offset
                    and entry.top<offset+scroll:GetHeight() then
                    local cell=frame.cells.personal
                    assert(cell and cell:IsVisible() and not cell.isTruncated,"Personal advice clipped on scroll")
                    print("scrolled-advice",entry.data.item_id,(normalized(cell:GetText())))
                end
            end
            move(previous)
        end
        testingPurposes = spec=="Protection" and not repair
        return check(testingPurposes)
    end
end

dofile = function(path)
    if path == extra then return around end
    return load(path)
end
load("tests/replay_forever_preparation.lua")
