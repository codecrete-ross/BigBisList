-- The harness supplies frames and client data. The pinned Blizzard code owns
-- getter dispatch, clear/processing order, native rows and item identity.
return function(H, pinnedSource)
    local source = pinnedSource or os.getenv("BBL_FOREVER_UI_SOURCE") or "vendor/reference/forever-ui-source"
    local directory = source .. "/Interface/AddOns/Blizzard_SharedXMLGame/Tooltip/"
    local function extract(file, pattern)
        local source = assert(io.open(directory .. file, "r"))
        local body = source:read("*a")
        source:close()
        return assert(body:match(pattern), pattern)
    end
    local callback, postcalls, instance = nil, 0, 0
    Enum = Enum or {}
    Enum.TooltipDataType = {Item = 0}
    TooltipDataProcessor = {AddTooltipPostCall = function(kind, fn)
        assert(kind == Enum.TooltipDataType.Item and not callback)
        callback = fn
    end}

    local handler, tooltipUtil, dataAPI, guidLinks = {}, {}, {}, {}
    C_TooltipInfo, TooltipUtil = dataAPI, tooltipUtil
    local env = setmetatable({
        TooltipDataHandlerMixin = handler, TooltipUtil = tooltipUtil, C_TooltipInfo = dataAPI,
        SafeUnpack = unpack, securecallfunction = function(fn, ...) return fn(...) end,
        ProcessTooltipPreCalls = function() end,
        ProcessTooltipPostCalls = function(kind, tooltip, data)
            assert(callback and kind == Enum.TooltipDataType.Item)
            postcalls = postcalls + 1
            callback(tooltip, data)
        end,
    }, {__index = _G})
    local code = extract("TooltipDataHandler.lua", "(function TooltipDataHandlerMixin:ProcessInfo%b().-\nend)\n")
        .. "\n" .. extract("TooltipDataHandler.lua", "(function TooltipDataHandlerMixin:InternalProcessInfo%b().-\nend)\n")
        .. "\n" .. extract("TooltipDataHandler.lua", "(function AddTooltipDataAccessor%b().-\nend)\n")
        .. "\n" .. extract("TooltipDataHandler.lua", "(function TooltipDataHandlerMixin:ProcessLines%b().-\nend)\n")
        .. "\n" .. extract("TooltipDataHandler.lua", "(function TooltipDataHandlerMixin:RebuildFromTooltipInfo%b().-\nend)\n")
        .. "\n" .. extract("TooltipDataHandler.lua", "(function TooltipDataHandlerMixin:GetPrimaryTooltipInfo%b().-\nend)\n")
        .. "\n" .. extract("TooltipDataHandler.lua", "(function TooltipDataHandlerMixin:GetProcessingTooltipInfo%b().-\nend)\n")
        .. "\n" .. extract("TooltipDataHandler.lua", "(function TooltipDataHandlerMixin:GetPrimaryTooltipData%b().-\nend)\n")
        .. "\n" .. extract("TooltipUtil.lua", "(function TooltipUtil.ShouldDoItemComparison%b().-\nend)\n")
        .. "\n" .. extract("TooltipUtil.lua", "(function TooltipUtil.GetDisplayedItem%b().-\nend)\n")
    setfenv(assert(loadstring(code, "Pinned Forever tooltip handler")), env)()
    env.AddTooltipDataAccessor(handler, "SetBagItem", "GetBagItem")
    env.AddTooltipDataAccessor(handler, "SetHyperlink", "GetHyperlink")
    env.AddTooltipDataAccessor(handler, "SetInventoryItem", "GetInventoryItem")

    local replay = {}
    function replay:ConfigureRecipeResult(getResult)
        env.AddTooltipDataAccessor(handler, "SetRecipeResultItem", "GetRecipeResultItem")
        dataAPI.GetRecipeResultItem = getResult
        GameTooltip.SetRecipeResultItem = handler.SetRecipeResultItem
    end

    function replay:Configure(bagItem, itemName, equippedItem, tradeItem, inboxItem, lootItem, rollItem, merchantItem, buybackItem, questItem)
        local function payload(link, id, guid, name)
            instance = instance + 1
            return {type = Enum.TooltipDataType.Item, dataInstanceID = instance, guid = guid, hyperlink = link,
                id = id, lines = {{leftText = name}}}
        end
        local function guid(bag, slot)
            local item = bagItem(bag, slot)
            return item and ("Item-Replay-" .. bag .. "-" .. slot .. "-" .. item.itemID)
        end
        C_Item.GetItemGUID = function(location)
            return location.bagID and guid(location.bagID, location.slotIndex)
        end
        C_Item.GetItemLinkByGUID = function(identity)
            local item = guidLinks[identity]
            return item and self.partial ~= item and item.itemLink
        end
        dataAPI.GetBagItem = function(bag, slot)
            local item = bagItem(bag, slot)
            if not item or self.missing == item then return end
            local key = guid(bag, slot)
            guidLinks[key] = item
            if self.partial == item then return payload(nil, nil, key, itemName(item.itemLink)) end
            return payload(item.itemLink, item.itemID, key, itemName(item.itemLink))
        end
        dataAPI.GetHyperlink = function(link)
            return payload(link, tonumber(link:match("item:(%d+)")), nil, itemName(link))
        end
        dataAPI.GetInventoryItem = function(unit, slot)
            local link = equippedItem and equippedItem(unit, slot)
            if link then return payload(link, tonumber(link:match("item:(%d+)")), nil, itemName(link)) end
        end
        local function addItemGetter(setter, getter, itemLink)
            if not itemLink then return end
            assert(extract("TooltipDataHandler.lua", '(' .. setter .. ' = "' .. getter .. '")'))
            env.AddTooltipDataAccessor(handler, setter, getter)
            dataAPI[getter] = function(...)
                local link = itemLink(...)
                if link then return payload(link, tonumber(link:match("item:(%d+)")), nil, itemName(link)) end
            end
            GameTooltip[setter] = handler[setter]
        end
        addItemGetter("SetTradeTargetItem", "GetTradeTargetItem", tradeItem)
        addItemGetter("SetInboxItem", "GetInboxItem", inboxItem)
        addItemGetter("SetLootItem", "GetLootItem", lootItem)
        addItemGetter("SetLootRollItem", "GetLootRollItem", rollItem)
        addItemGetter("SetMerchantItem", "GetMerchantItem", merchantItem)
        addItemGetter("SetBuybackItem", "GetBuybackItem", buybackItem)
        addItemGetter("SetQuestItem", "GetQuestItem", questItem)
        local link, id = C_Container.GetContainerItemLink, C_Container.GetContainerItemID
        C_Container.GetContainerItemLink = function(bag, slot)
            if self.partial and self.partial == bagItem(bag, slot) then return end
            return link(bag, slot)
        end
        C_Container.GetContainerItemID = function(bag, slot)
            if self.partial and self.partial == bagItem(bag, slot) then return end
            return id(bag, slot)
        end
    end
    function replay:Postcalls() return postcalls end
    for _, tooltip in ipairs({GameTooltip, ItemRefTooltip}) do
        function tooltip:HasScript(event) return event ~= "OnTooltipSetItem" end
        tooltip.GetPrimaryTooltipInfo = handler.GetPrimaryTooltipInfo
        tooltip.GetProcessingTooltipInfo = handler.GetProcessingTooltipInfo
        tooltip.GetPrimaryTooltipData = handler.GetPrimaryTooltipData
        function tooltip:GetTooltipData() return self:GetPrimaryTooltipData() end
        function tooltip:IsTooltipType(kind)
            local data = self:GetPrimaryTooltipData()
            return data and data.type == kind
        end
        function tooltip:ClearLines()
            self.lines = {}
            if self.scripts.OnTooltipCleared then self.scripts.OnTooltipCleared(self) end
        end
        function tooltip:ProcessLineData(data) self:AddLine(data.leftText) end
        function tooltip:GetHyperlink() return nil end
        tooltip.GetItem, tooltip.ProcessLines = tooltipUtil.GetDisplayedItem, handler.ProcessLines
        tooltip.RebuildFromTooltipInfo = handler.RebuildFromTooltipInfo
        tooltip.ProcessInfo, tooltip.InternalProcessInfo = handler.ProcessInfo, handler.InternalProcessInfo
        tooltip.SetBagItem, tooltip.SetHyperlink = handler.SetBagItem, handler.SetHyperlink
        tooltip.SetInventoryItem = handler.SetInventoryItem
    end
    return replay
end
