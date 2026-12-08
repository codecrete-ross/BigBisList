-- The host supplies the original cached bank button and its verified offer.
-- Run seeding and the first eligible tooltip draw in separate Lua processes.
return function(H, addon, native, mode, save)
    local highlights, rating = addon.AcquisitionHighlights, addon.ForeverGearRating
    local ui = addon.UI
    local function serialize(value)
        local kind = type(value)
        if kind == "string" then return ("%q"):format(value) end
        if kind == "number" or kind == "boolean" then return tostring(value) end
        if kind ~= "table" then return "nil" end
        local fields = {"{"}
        for k, v in pairs(value) do
            fields[#fields + 1] = "[" .. serialize(k) .. "]=" .. serialize(v) .. ","
        end
        fields[#fields + 1] = "}"
        return table.concat(fields)
    end

    return function(row, offer, current, updateHistory)
        local function noItem() end
        native:Configure(noItem, function(link) return C_Item.GetItemInfo(link) end)
        IsModifiedClick, ResetCursor = noItem, noItem
        BattlePetTooltip = BattlePetTooltip or {Hide = noItem}
        if mode == "settings" then
            local function getBadge() return row.cornerPlugins.big_bis_list end
            local function nativeHover()
                BaganatorRetailCachedItemButtonMixin.UpdateTooltip(row)
                local tooltip = assert(GameTooltip:GetPrimaryTooltipInfo())
                assert(tooltip.getterName == "GetHyperlink" and tooltip.tooltipData.id == offer.itemId)
                GameTooltip:Hide()
            end
            return dofile("tests/replay_forever_storage_settings.lua")(H, "bank", getBadge, H.settle, nativeHover)
        end
        ui.workspacePlan = ui.workspacePlan or {}
        addon:RefreshTooltipPlayerContext()
        local owned = assert(ui.currentOwned)
        local scope, parked, waiting = rating.AdviceScope, false, mode == "reload"
        function rating:AdviceScope(...)
            while waiting and highlights.warm and self.work == highlights.warm.job do
                parked = true
                self.work.notBeforeFrame = GetTime()
                coroutine.yield()
            end
            return scope(self, ...)
        end
        highlights:WarmOwnedAdvice(owned)
        if mode == "routes" then
            H.settle()
            return dofile("tests/replay_forever_cached_bank_routes.lua")(H, addon, native, offer, current, updateHistory, save)
        end
        if mode == "seed" then
            H.settle()
            local warm = assert(highlights.warm)
            local entry = assert(warm.entries[offer.sourceId])
            local key = rating:SavedInputKey(entry.kind, entry.sourceId, entry.link, entry.guid)
            local value = rating:ReadAdvice(owned, warm.scope, key, function() return true end)
            assert(value and value.tooltip, "The verified bank copy did not save personal advice")
            H.fireEvent("PLAYER_LOGOUT")
            local stream = assert(io.open(save, "w"))
            stream:write("return ", serialize(BigBiSListCharDB), "\n")
            stream:close()
            return
        end

        for _ = 1, 40 do
            H.now = H.now + 1/60
            H.tick()
            if parked then break end
        end
        assert(parked and not highlights.warm.entries[offer.sourceId], "Advice producer already visited the bank copy")
        local read, reads = rating.ReadAdvice, 0
        function rating:ReadAdvice(...)
            local value, inputs = read(self, ...)
            if value and value.tooltip then reads = reads + 1 end
            return value, inputs
        end
        local compare, comparisons = rating.GetStorageComparison, 0
        function rating:GetStorageComparison(...)
            comparisons = comparisons + 1
            return compare(self, ...)
        end
        local postcalls = native:Postcalls()
        BaganatorRetailCachedItemButtonMixin.UpdateTooltip(row)
        local text = H.tooltipText(GameTooltip)
        assert(native:Postcalls() == postcalls + 1 and GameTooltip:GetPrimaryTooltipInfo().getterName == "GetHyperlink")
        assert(comparisons == 0 and reads == 1 and text:lower():find("best owned", 1, true), text)
        print(("cached bank first draw: saved_reads=%d comparisons=%d\n%s"):format(reads, comparisons, text))
        waiting = false
        H.settle()
    end
end
