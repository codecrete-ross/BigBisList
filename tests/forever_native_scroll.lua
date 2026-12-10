-- XML creation and the engine's stable Slider value live outside Lua.
return function(client, scrollName)
    local stem = client .. "/Interface/AddOns/Blizzard_SharedXML/SecureScrollTemplates"
    local stream = assert(io.open(stem .. ".xml", "rb"))
    local xml = stream:read("*a")
    stream:close()
    for _, binding in ipairs({
        '<ScrollFrame name="UIPanelScrollFrameTemplate" virtual="true" inherits="UIPanelScrollFrameCodeTemplate">',
        '<Slider name="$parentScrollBar" inherits="UIPanelScrollBarTemplate" parentKey="ScrollBar">',
        '<OnLoad function="UIPanelScrollFrame_OnLoad"/>',
        '<OnScrollRangeChanged function="ScrollFrame_OnScrollRangeChanged"/>',
        '<OnVerticalScroll function="ScrollFrame_OnVerticalScroll"/>',
        '<OnValueChanged function="UIPanelScrollBar_OnValueChanged"/>',
    }) do assert(xml:find(binding, 1, true), "The pinned ScrollFrame template changed " .. binding) end
    local native = setmetatable({GetCurrentEnvironment = function() return _G end}, {__index = _G})
    setfenv(assert(loadfile(stem .. ".lua")), native)()
    local create = CreateFrame
    CreateFrame = function(kind, name, parent, template, ...)
        local frame = create(kind, name, parent, template, ...)
        if name ~= scrollName then return frame end
        assert(kind == "ScrollFrame" and template == "UIPanelScrollFrameTemplate")
        local bar = create("Slider", name .. "ScrollBar", frame, "UIPanelScrollBarTemplate")
        frame.ScrollBar = bar
        bar.ScrollUpButton = create("Button", name .. "ScrollBarScrollUpButton", bar)
        bar.ScrollDownButton = create("Button", name .. "ScrollBarScrollDownButton", bar)
        bar.ThumbTexture = bar:CreateTexture()
        local setValue = bar.SetValue
        function bar:SetValue(value)
            local minimum, maximum = self:GetMinMaxValues()
            value = math.max(minimum, math.min(value, maximum))
            if value ~= self:GetValue() then setValue(self, value) end
        end
        local setScroll = frame.SetVerticalScroll
        function frame:SetVerticalScroll(offset)
            if offset ~= self:GetVerticalScroll() then setScroll(self, offset) end
        end
        frame:SetScript("OnScrollRangeChanged", native.ScrollFrame_OnScrollRangeChanged)
        frame:SetScript("OnVerticalScroll", native.ScrollFrame_OnVerticalScroll)
        bar:SetScript("OnValueChanged", native.UIPanelScrollBar_OnValueChanged)
        function frame:UpdateScrollChildRect()
            local range = self:GetVerticalScrollRange()
            if range ~= self.lastNativeRange then
                self.lastNativeRange = range
                self:GetScript("OnScrollRangeChanged")(self, 0, range)
            end
        end
        native.UIPanelScrollFrame_OnLoad(frame)
        return frame
    end
end
