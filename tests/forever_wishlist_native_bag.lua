-- Load the pinned native one-slot bag event consumer and its delayed redraw.
return function(pin, build, H, item)
    local function read(path)
        local file = assert(io.open(path, "rb"))
        local content = file:read("*a"):gsub("\r\n", "\n")
        file:close()
        return content
    end
    assert(read(pin .. "/version.txt"):match("^1[.]60[.]1[.]" .. build .. "%s*$"))
    local client = pin .. "/Interface/AddOns/"
    local declares = {}
    APIDocumentation = {AddDocumentationTable = function(_, document)
        for _, event in ipairs(document.Events or {}) do declares[event.LiteralName] = event end
    end}
    dofile(client .. "Blizzard_APIDocumentationGenerated/ContainerDocumentation.lua")
    assert(declares.BAG_UPDATE.SynchronousEvent and #declares.BAG_UPDATE.Payload == 1
        and declares.BAG_UPDATE.Payload[1].Type == "BagIndex" and declares.BAG_UPDATE.Payload[1].Nilable == false)
    assert(declares.BAG_UPDATE_DELAYED.UniqueEvent and not declares.BAG_UPDATE_DELAYED.Payload)
    local container = client .. "Blizzard_UIPanels_Game/Mainline/ContainerFrame"
    local bagCode = read(container .. ".lua")
    assert(read(container .. ".xml"):find('<OnEvent function="ContainerFrame_OnEvent"/>', 1, true))
    local function section(first, last)
        local from = assert(bagCode:find(first, 1, true))
        return bagCode:sub(from, assert(bagCode:find(last, from + #first, true)) - 1)
    end
    local bag, updater, cleanup = CreateFrame("Frame", nil, UIParent), {}, nil
    local nativeOwner, nativeUpdate = nil, 0
    local nativeEnv = setmetatable({
        ContainerFrameMixin = {},
        CreateFrame = function(kind)
            assert(kind == "FRAME")
            return updater
        end,
        Mixin = function(target, source)
            for key, value in pairs(source) do target[key] = value end
            return target
        end,
    }, {__index = _G})
    function updater:SetScript(event, callback)
        assert(event == "OnUpdate" and not cleanup)
        cleanup = callback
    end
    local consumer = section("local BagUpdaterMixin = {}", "local function ContainerFrame_IsHeldBag")
        .. section("function ContainerFrame_OnEvent(", "function ContainerFrame_AddButtons_BagFilters(")
        .. section("function ContainerFrameMixin:GetBagID(", "function ContainerFrameMixin:CanUseForBagID(")
    setfenv(assert(loadstring(consumer, "@" .. container .. ".lua")), nativeEnv)()
    bag.GetID = function() return 0 end
    bag.GetBagID, bag.MatchesBagID = nativeEnv.ContainerFrameMixin.GetBagID, nativeEnv.ContainerFrameMixin.MatchesBagID
    function bag:Update()
        nativeUpdate = nativeUpdate + 1
        nativeOwner = C_Container.GetContainerItemID(self:GetBagID(), 1)
    end
    bag:RegisterEvent("BAG_UPDATE")
    bag:SetScript("OnEvent", nativeEnv.ContainerFrame_OnEvent)

    local carried = false
    local function itemId(bagId, slot)
        if carried and bagId == 0 and slot == 1 then return item end
    end
    local function itemLink(bagId, slot)
        local id = itemId(bagId, slot)
        return id and "item:" .. id
    end
    C_Container = {
        GetContainerNumSlots = function(bagId) return bagId == 0 and 1 or 0 end,
        GetContainerItemID = itemId,
        GetContainerItemLink = itemLink,
        GetContainerItemInfo = function(bagId, slot)
            local id = itemId(bagId, slot)
            if id then return {itemID = id, hyperlink = itemLink(bagId, slot), stackCount = 1} end
        end,
    }

    local function setCarried(value)
        carried = value
        local previous = nativeUpdate
        H.fireEvent("BAG_UPDATE", 0)
        assert(nativeUpdate == previous and updater.dirtyBags and updater.dirtyBags[bag], "The pinned bag event did not queue its redraw")
        C_Timer.After(0, function()
            cleanup(updater)
            assert(nativeUpdate == previous + 1 and nativeOwner == (value and item or nil), "The native bag did not redraw the exact copy")
        end)
        H.fireEvent("BAG_UPDATE_DELAYED")
    end

    return {set = setCarried, owner = function() return nativeOwner end}
end
