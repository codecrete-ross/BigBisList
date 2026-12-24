-- Only observe full comparisons that feed the real rendered row.
return function(addon, tooltip, H, current)
    local rating = addon.ForeverGearRating
    local compare = rating.CompareTooltipItem
    function rating:CompareTooltipItem(context, item, worn, slot, extra, scope)
        local result = compare(self, context, item, worn, slot, extra, scope)
        local probe = current()
        if probe and not (scope and scope.badgeOnly) then
            probe:comparison(tooltip.__bigBisListState, context, item, result, H.now)
        end
        return result
    end
    local purposes = addon.Widgets.PurposeRows
    function addon.Widgets:PurposeRows(result, ...)
        local rows, qualification, primary, effectTrace = purposes(self, result, ...)
        local probe = current()
        if probe then probe:rows(tooltip.__bigBisListState, result, rows, primary) end
        return rows, qualification, primary, effectTrace
    end
    local function watch(name, stage)
        local original = addon.Widgets[name]
        if not original then return end
        addon.Widgets[name] = function(self, target, lines, ...)
            local probe = current()
            if target == tooltip and probe then probe:dispatch(target.__bigBisListState, lines, stage, H.now) end
            return original(self, target, lines, ...)
        end
    end
    watch("QueueTooltipSection", "queued")
    watch("PaintTooltipSection", "paint")
end
