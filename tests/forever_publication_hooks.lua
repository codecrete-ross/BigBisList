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
        local rows, qualification, primary = purposes(self, result, ...)
        local probe = current()
        if probe then probe:rows(tooltip.__bigBisListState, result, rows, primary) end
        return rows, qualification, primary
    end
end
