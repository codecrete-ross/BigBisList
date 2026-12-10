return function(pin, fault)
    local root = pin .. "/Interface/AddOns/"
    local function read(path)
        local file = assert(io.open(root .. path, "rb"))
        local source = file:read("*a")
        file:close()
        return source:gsub("\r\n", "\n")
    end
    local callers = read("Blizzard_GameTooltip/Mainline/GameTooltip.lua")
    local dataHandler = read("Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua")
    local scriptBindings = read("Blizzard_GameTooltip/Mainline/GameTooltip.xml")
    assert(scriptBindings:find('<OnEvent method="OnEvent"/>', 1, true)
        and scriptBindings:find('<OnUpdate function="GameTooltip_OnUpdate"/>', 1, true)
        and scriptBindings:find('key="supportsDataRefresh" value="true"', 1, true))
    local constants = read("Blizzard_SharedXML/SharedConstants.lua")
    local interval = tonumber(assert(constants:match("TOOLTIP_UPDATE_TIME%s*=%s*([%d.]+);")))
    assert(interval == .2)
    local events = {}
    APIDocumentation = {AddDocumentationTable = function(_, document)
        for _, event in ipairs(document.Events or {}) do events[event.LiteralName] = event end
    end}
    dofile(root .. "Blizzard_APIDocumentationGenerated/TooltipInfoDocumentation.lua")
    local payload = assert(events.TOOLTIP_DATA_UPDATE.Payload)
    assert(#payload == 1 and payload[1].Name == "dataInstanceID" and payload[1].Type == "number" and payload[1].Nilable)
    local environment = setmetatable({GameTooltipDataMixin = {}, TooltipDataHandlerMixin = {},
        SharedTooltip_OnLoad = function() end, TOOLTIP_UPDATE_TIME = interval}, {__index = _G})
    local function take(source, qualifiedName)
        local name = qualifiedName:gsub("%.", "%%.")
        local body = assert(source:match("(function " .. name .. "%b().-\nend)\n"), qualifiedName)
        return body
    end
    local slices = {
        take(callers, "GameTooltip_OnLoad"), take(callers, "GameTooltip_IsUpdateNeeded"),
        take(callers, "GameTooltip_OnUpdate"), take(callers, "GameTooltipDataMixin:RefreshData"),
        take(callers, "GameTooltipDataMixin:RefreshDataNextUpdate"), take(callers, "GameTooltipDataMixin:OnEvent"),
        take(dataHandler, "TooltipDataHandlerMixin:HasDataInstanceID"),
    }
    local body = table.concat(slices, "\n")
    if fault == "unrelated-notice" then
        local changed
        body, changed = body:gsub(
            "if not dataInstanceID or self:HasDataInstanceID%(dataInstanceID%) then", "if true then")
        assert(changed == 1)
    end
    setfenv(assert(loadstring(body, "Pinned native tooltip refresh")), environment)()
    GameTooltip.RefreshData = environment.GameTooltipDataMixin.RefreshData
    GameTooltip.RefreshDataNextUpdate = environment.GameTooltipDataMixin.RefreshDataNextUpdate
    GameTooltip.HasDataInstanceID = environment.TooltipDataHandlerMixin.HasDataInstanceID
    GameTooltip.supportsDataRefresh = true
    environment.GameTooltip_OnLoad(GameTooltip)
    GameTooltip:SetScript("OnEvent", environment.GameTooltipDataMixin.OnEvent)
    GameTooltip:SetScript("OnUpdate", environment.GameTooltip_OnUpdate)
    return interval
end
