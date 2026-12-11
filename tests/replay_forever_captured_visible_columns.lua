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
    local publish = ui.PublishGuidePage
    local function snapshot(model, reason)
        local filters = ui:GetFilters()
        local phase = filters.hideWorseThanOwned and "unchanged reload" or ui:GetViewState().availableNow and "clear one" or "clear all"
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
    return check
end

dofile = function(path)
    if path == extra then return around end
    return load(path)
end
load("tests/replay_forever_preparation.lua")
