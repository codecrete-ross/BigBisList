-- A deterministic Lua 5.1 simulation of frame layout and native game APIs.
-- This exercises addon code; it does not render pixels or emulate the game client.
local H = { frames = {}, timers = {}, errors = {}, now = 0, epoch = 0, modifiers = {}, equipped = {}, itemNames = {}, coldItems = {} }
local methods = {}
local fractions = {
    TOPLEFT = { 0, 1 }, TOP = { .5, 1 }, TOPRIGHT = { 1, 1 },
    LEFT = { 0, .5 }, CENTER = { .5, .5 }, RIGHT = { 1, .5 },
    BOTTOMLEFT = { 0, 0 }, BOTTOM = { .5, 0 }, BOTTOMRIGHT = { 1, 0 },
}
local function changed() H.epoch = H.epoch + 1 end
local function plain(text)
    return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cnIQ%d+:", ""):gsub("|r", ""):gsub("|T.-|t", "XX"))
end
local function intrinsic(node)
    local longest, lines = 0, 0
    for line in (plain(node.text) .. "\n"):gmatch("(.-)\n") do
        longest = math.max(longest, #line * (node.fontSize or 12) * .51)
        -- Opt-in estimates for projections with explicit wrapping and widths.
        -- Each hard line wraps independently, including in GetHeight().
        if H.wrapDetails and node.parent and node.parent.parent == H.wrapDetails
            and node.wordWrap and node.width and node.width > 0 then
            local limit = math.max(1, math.floor(node.width / ((node.fontSize or 12) * .51)))
            local used, rows = 0, 1
            for word in line:gmatch("%S+") do
                if used > 0 and used + 1 + #word > limit then rows, used = rows+1, 0 end
                used = used + (used > 0 and 1 or 0) + #word
                while used > limit do rows, used = rows+1, used-limit end
            end
            lines = lines + rows
        else
            lines = lines + 1
        end
    end
    return longest, math.max(1, lines) * (node.fontSize or 12)
end
local function rect(node)
    if not node then return 0, 0, 0, 0 end
    if node.geometryEpoch == H.epoch then return unpack(node.geometry) end
    if node.resolving then return 0, 0, node.width or 0, node.height or 0 end
    node.resolving = true
    local px, py, pw, ph = 0, 0, 0, 0
    if node.parent then px, py, pw, ph = rect(node.parent) end
    local iw, ih = intrinsic(node)
    local width = node.width or (node.kind == "FontString" and iw) or 0
    local height = node.height or (node.kind == "FontString" and ih) or 0
    local constraints = { {}, {} }
    for _, point in ipairs(node.points) do
        local rx, ry, rw, rh = rect(point.relative)
        local own, relative = fractions[point.point], fractions[point.relativePoint]
        table.insert(constraints[1], { own[1], rx + rw * relative[1] + point.x })
        table.insert(constraints[2], { own[2], ry + rh * relative[2] + point.y })
    end
    local function solve(list, size, fallback, explicit)
        for _, first in ipairs(list) do
            for _, second in ipairs(list) do
                if first[1] ~= second[1] and (not explicit or math.abs(first[1] - second[1]) == 1) then
                    size = (second[2] - first[2]) / (second[1] - first[1])
                    return first[2] - first[1] * size, size
                end
            end
        end
        if list[1] then return list[1][2] - list[1][1] * size, size end
        return fallback, size
    end
    local x, y
    x, width = solve(constraints[1], width, px, node.width)
    y, height = solve(constraints[2], height, py, node.height)
    if #node.points == 0 and node.parent and node.parent.scrollChild == node then
        y = py + ph - height + (node.parent.verticalScroll or 0)
    end
    node.resolving = nil
    node.geometryEpoch, node.geometry = H.epoch, { x, y, width, height }
    return x, y, width, height
end
local function make(kind, name, parent)
    local node = setmetatable({ kind = kind, name = name, parent = parent, points = {}, scripts = {}, children = {}, regions = {}, shown = true, enabled = true }, { __index = methods })
    table.insert(H.frames, node)
    if parent then table.insert((kind == "FontString" or kind == "Texture") and parent.regions or parent.children, node) end
    if name then _G[name] = node end
    return node
end
function methods:GetName() return self.name end
function methods:GetParent() return self.parent end
function methods:SetParent(parent) self.parent = parent; changed() end
function methods:SetSize(width, height) self.width, self.height = width, height; changed() end
function methods:SetWidth(width) self.width = width; changed() end
function methods:SetHeight(height) self.height = height; changed() end
function methods:GetWidth() local _, _, width = rect(self); return width end
function methods:GetHeight() local _, _, _, height = rect(self); return height end
function methods:GetLeft() local x = rect(self); return x end
function methods:GetBottom() local _, y = rect(self); return y end
function methods:GetRight() return self:GetLeft() + self:GetWidth() end
function methods:GetTop() return self:GetBottom() + self:GetHeight() end
function methods:GetCenter() return self:GetLeft() + self:GetWidth() / 2, self:GetBottom() + self:GetHeight() / 2 end
function methods:ClearAllPoints() self.points = {}; changed() end
function methods:SetPoint(point, relative, relativePoint, x, y)
    if type(relative) == "table" and type(relativePoint) == "number" then
        x, y, relativePoint = relativePoint, x, point
    end
    if type(relative) == "number" then x, y, relative, relativePoint = relative, relativePoint, self.parent, point end
    relative = type(relative) == "string" and _G[relative] or relative or self.parent
    relativePoint = relativePoint or point
    local newPoint = { point = point, relative = relative, relativePoint = relativePoint, x = x or 0, y = y or 0 }
    for index, old in ipairs(self.points) do if old.point == point then self.points[index] = newPoint; changed(); return end end
    table.insert(self.points, newPoint); changed()
end
function methods:GetPoint(index) local p = self.points[index or 1]; if p then return p.point, p.relative, p.relativePoint, p.x, p.y end end
function methods:SetAllPoints(relative) self:ClearAllPoints(); self:SetPoint("TOPLEFT", relative or self.parent, "TOPLEFT"); self:SetPoint("BOTTOMRIGHT", relative or self.parent, "BOTTOMRIGHT") end
function methods:SetScript(event, callback) self.scripts[event] = callback end
function methods:GetScript(event) return self.scripts[event] end
function methods:HookScript(event, callback)
    local previous = self.scripts[event]
    self.scripts[event] = function(...) if previous then previous(...) end; callback(...) end
end
function methods:Show()
    if self.kind == "GameTooltip" and H.layoutTooltip then H.layoutTooltip(self) end
    local was = self.shown; self.shown = true
    if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function methods:Hide() local was = self.shown; self.shown = false; if was and self.scripts.OnHide then self.scripts.OnHide(self) end end
function methods:SetShown(shown) if shown then self:Show() else self:Hide() end end
function methods:IsShown() return self.shown end
function methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function methods:CreateFontString(name, layer, template)
    local node = make("FontString", name, self)
    node.fontTemplate = template
    node.fontSize = H.fontSizes and H.fontSizes[template] or 12
    return node
end
function methods:CreateTexture(name, layer)
    local texture = make("Texture", name, self)
    texture.drawLayer = layer or "ARTWORK"
    return texture
end
function methods:GetChildren() return unpack(self.children) end
function methods:GetRegions() return unpack(self.regions) end
function methods:SetText(text)
    local different = self.text ~= tostring(text or "")
    self.text = tostring(text or ""); changed()
    if self.kind == "EditBox" then self.cursor, self.selection = #self.text, nil end
    if self.tooltip and self.tooltip.lines then self.tooltip.lines[self.tooltipIndex] = self.text end
    if different and self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, false) end
end
function methods:GetText() return self.text or "" end
function methods:GetStringWidth() return intrinsic(self) end
function methods:GetStringHeight()
    local width, height = intrinsic(self)
    if self.wordWrap ~= false and self:GetWidth() > 0 then height = math.max(height, math.ceil(width / self:GetWidth()) * (self.fontSize or 12)) end
    return height + (self.fontLeading or H.fontLeading or 0)
end
function methods:SetFont(font, size, flags) self.font, self.fontSize, self.fontFlags = font, size, flags end
function methods:GetFont() return self.font or "Fonts\\FRIZQT__.TTF", self.fontSize or 12, self.fontFlags or "" end
function methods:SetWordWrap(wrap) self.wordWrap = wrap end
function methods:SetScale(scale) self.scale = scale end
function methods:GetScale() return self.scale or 1 end
function methods:GetEffectiveScale() return self:GetScale() * (self.parent and self.parent:GetEffectiveScale() or 1) end
function methods:GetAlpha() return self.alpha or 1 end
function methods:GetEffectiveAlpha() return self:GetAlpha() * (self.parent and self.parent:GetEffectiveAlpha() or 1) end
function methods:SetFrameLevel(level) self.frameLevel = level end
function methods:GetFrameLevel() return self.frameLevel or (self.parent and self.parent:GetFrameLevel() + 1) or 0 end
function methods:SetFrameStrata(strata) self.strata = strata end
function methods:GetFrameStrata() return self.strata or "MEDIUM" end
function methods:Enable() self.enabled = true end
function methods:Disable() self.enabled = false end
function methods:SetEnabled(value) self.enabled = value end
function methods:IsEnabled() return self.enabled end
function methods:SetChecked(value) self.checked = value end
function methods:GetChecked() return self.checked end
function methods:SetValue(value) self.value = value; if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value) end end
function methods:GetValue() return self.value or 0 end
function methods:SetMinMaxValues(minimum, maximum) self.minimum, self.maximum = minimum, maximum end
function methods:GetMinMaxValues() return self.minimum or 0, self.maximum or 1 end
function methods:SetScrollChild(child) self.scrollChild = child; changed() end
function methods:SetVerticalScroll(offset) self.verticalScroll = offset; changed(); if self.scripts.OnVerticalScroll then self.scripts.OnVerticalScroll(self, offset) end end
function methods:GetVerticalScroll() return self.verticalScroll or 0 end
function methods:GetVerticalScrollRange() return math.max(0, (self.scrollChild and self.scrollChild:GetHeight() or 0) - self:GetHeight()) end
function methods:HasFocus() return self.focused == true end
function methods:SetFocus() self.focused = true end
function methods:ClearFocus() self.focused = false end
function methods:Click(button)
    if self.kind == "CheckButton" and self:IsEnabled() then
        self.checked = not (self.checked == true or self.checked == 1)
    end
    if self.scripts.OnClick then self.scripts.OnClick(self, button or "LeftButton") end
end
function methods:SetTexture(texture) self.texture = texture end
function methods:GetTexture() return self.texture end
function methods:SetNormalTexture(texture) self.normalTexture = make("Texture", nil, self); self.normalTexture:SetTexture(texture) end
function methods:GetNormalTexture() return self.normalTexture end
function methods:SetHighlightTexture(texture) self.highlightTexture = make("Texture", nil, self); self.highlightTexture:SetTexture(texture) end
function methods:GetHighlightTexture() return self.highlightTexture end
function methods:SetPushedTexture(texture) self.pushedTexture = make("Texture", nil, self); self.pushedTexture:SetTexture(texture) end
function methods:GetPushedTexture() return self.pushedTexture end
function methods:SetCheckedTexture(texture) self.checkedTexture = make("Texture", nil, self); self.checkedTexture:SetTexture(texture) end
function methods:GetCheckedTexture() return self.checkedTexture end
function methods:SetClampedToScreen(value) self.clamped = value end
function methods:IsClampedToScreen() return self.clamped end
for _, name in ipairs({ "EnableMouse", "EnableMouseWheel", "RegisterForClicks", "SetToplevel", "SetMovable", "SetResizable", "SetResizeBounds", "SetMinResize", "SetMaxResize", "RegisterForDrag", "StartMoving", "StartSizing", "StopMovingOrSizing", "SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor", "SetTexCoord", "SetColorTexture", "SetVertexColor", "SetTextColor", "SetJustifyH", "SetJustifyV", "SetAlpha", "SetBlendMode", "SetDesaturated", "SetDrawLayer", "SetAutoFocus", "SetNumeric", "SetMaxLetters", "SetTextInsets", "SetMultiLine", "SetCursorPosition", "HighlightText", "SetValueStep", "SetObeyStepOnDrag", "SetOrientation", "SetThumbTexture", "SetHitRectInsets", "SetClipsChildren", "SetPropagateKeyboardInput", "EnableKeyboard", "SetFontObject", "SetDisabledFontObject", "SetNormalFontObject", "SetHighlightFontObject", "SetDisabledTexture", "SetButtonState", "SetAllPointsToParent", "SetMaxLines", "SetIndentedWordWrap" }) do
    methods[name] = function() end
end
function methods:SetColorTexture(r, g, b, a) self.colorTexture = { r, g, b, a } end
function methods:SetVertexColor(r, g, b, a) self.vertexColor = { r, g, b, a } end
function methods:SetAlpha(value) self.alpha = value end
function methods:SetDesaturated(value) self.desaturated = value end
function methods:SetTexCoord(...) self.texCoord = {...} end
function methods:SetDrawLayer(layer) self.drawLayer = layer end
function methods:SetBackdropColor(...) self.backdropColor = {...} end
function methods:SetBackdropBorderColor(...) self.backdropBorderColor = {...} end
function methods:SetTextColor(r, g, b, a) self.textColor = { r, g, b, a } end
function methods:RegisterEvent(event)
    self.events = self.events or {}
    self.events[event] = true
end
function methods:RegisterUnitEvent(event, ...)
    self:RegisterEvent(event)
    self.eventUnits = self.eventUnits or {}
    local units = {}
    for _, unit in ipairs({...}) do units[unit] = true end
    self.eventUnits[event] = units
end
function methods:GetCursorPosition() return self.cursor or 0 end
function methods:SetCursorPosition(position) self.cursor, self.selection = position, nil end
function methods:HighlightText(first, last) self.selection = {first or 0, last or #self:GetText()} end
function methods:Insert(text)
    assert(self:HasFocus() and self:IsVisible(), "User input needs a visible, focused edit box")
    local first, last = self:GetCursorPosition(), self:GetCursorPosition()
    if self.selection then first, last = unpack(self.selection) end
    local old = self:GetText()
    self.text = old:sub(1, first) .. text .. old:sub(last + 1)
    self.cursor, self.selection = first + #text, nil
    changed()
    if self.text ~= old and self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, true) end
end
function methods:Backspace()
    if not self.selection then
        local pos = self:GetCursorPosition()
        self:HighlightText(math.max(0, pos - 1), pos)
    end
    self:Insert("")
end
function methods:UnregisterEvent(event)
    if self.events then self.events[event] = nil end
end
function H.installMinimap()
    Minimap = CreateFrame("Frame", "Minimap", UIParent)
    Minimap:SetSize(140, 140)
    function methods:GetVertexColor() return 1, 1, 1 end
    function methods:CreateAnimationGroup() return make("AnimationGroup", nil) end
    function methods:CreateAnimation() return make("Animation", nil) end
    for _, name in ipairs({"SetOrder", "SetDuration", "SetFromAlpha", "SetToAlpha", "SetOffset", "SetStartDelay",
        "SetToFinalAlpha", "Play", "Stop"}) do methods[name] = function() end end
end
function H.fireEvent(event, ...)
    for index = 1, #H.frames do
        local frame = H.frames[index]
        local units = frame.eventUnits and frame.eventUnits[event]
        if frame.events and frame.events[event] and frame.scripts.OnEvent and (not units or units[(...)]) then
            frame.scripts.OnEvent(frame, event, ...)
        end
    end
end
CreateFrame = function(kind, name, parent, template)
    local node = make(kind, name, parent)
    if template == "SearchBoxTemplate" then
        node.Instructions = node:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        node.clearButton = make("Button", nil, node)
        node.clearButton:Hide()
        node:SetScript("OnTextChanged", function(edit)
            local empty = edit:GetText() == ""
            edit.Instructions:SetShown(empty)
            edit.clearButton:SetShown(not empty)
        end)
        node.clearButton:SetScript("OnClick", function() node:SetText(""); node:ClearFocus() end)
        node:SetScript("OnEscapePressed", methods.ClearFocus)
        node:SetScript("OnEnterPressed", methods.ClearFocus)
    end
    if template == "UIPanelButtonTemplate" then
        node.Text = node:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        function node:GetHighlightTexture()
            if not self.highlight then self.highlight = self:CreateTexture(nil, "HIGHLIGHT") end
            return self.highlight
        end
        function node:GetFontString() return self.Text end
        function node:SetNormalFontObject(font) self.normalFontObject = font end
        node:SetScript("OnMouseDown", function(self) self.nativePressed = self:IsEnabled() end)
        node:SetScript("OnMouseUp", function(self) self.nativePressed = false end)
        node:SetScript("OnShow", function(self) self.nativePressed = false end)
    end
    if template == "PortraitFrameTemplate" then
        if H.noPortraitTemplate then error("PortraitFrameTemplate unavailable") end
        local title = make("Frame", nil, node)
        title:SetFrameLevel(510); title:SetHeight(20)
        title:SetPoint("TOPLEFT", node, "TOPLEFT", 58, -1); title:SetPoint("TOPRIGHT", node, "TOPRIGHT", -24, -1)
        title.TitleText = title:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title.TitleText:SetPoint("TOP", title, "TOP", 0, -5)
        node.TitleContainer = title
        function node:SetTitle(text) self.TitleContainer.TitleText:SetText(text) end
        node.PortraitContainer = make("Frame", nil, node)
        node.PortraitContainer:SetFrameLevel(400)
        local portrait = node.PortraitContainer:CreateTexture(nil, "OVERLAY")
        portrait:SetSize(62, 62); portrait:SetPoint("TOPLEFT", node, "TOPLEFT", -5, 7)
        node.PortraitContainer.portrait = portrait
        node.CloseButton = make("Button", nil, node)
        node.CloseButton:SetSize(24, 24); node.CloseButton:SetPoint("TOPRIGHT", node, "TOPRIGHT")
        node.CloseButton:SetScript("OnClick", function() node:Hide() end)
    end
    if template and template:find("UICheckButtonTemplate", 1, true) then
        node:SetNormalTexture("Check-Normal")
        node:SetPushedTexture("Check-Pressed")
        node:SetHighlightTexture("Check-Highlight")
        node:SetCheckedTexture("Check-Checked")
    end
    if template and template:find("UIDropDownMenuTemplate", 1, true) then
        node:SetSize(160, 32)
        node.Button = make("Button", name and name .. "Button", node)
        node.Button:SetSize(24, 24)
        node.Button:SetPoint("RIGHT", node, "RIGHT")
        for _, suffix in ipairs({ "Left", "Middle", "Right", "Text" }) do make(suffix == "Text" and "FontString" or "Texture", name and name .. suffix, node) end
    elseif template and template:find("OptionsSliderTemplate", 1, true) then
        for _, suffix in ipairs({ "Text", "Low", "High" }) do node[suffix] = make("FontString", name and name .. suffix, node) end
    end
    return node
end
UIParent = make("Frame", "UIParent")
UIParent:SetSize(1920, 1080)
GameFontHighlight = {}
UISpecialFrames = {}
UIDROPDOWNMENU_MAXLEVELS = 2
UIDropDownMenu_SetWidth = function(frame, width, padding) frame:SetWidth(width + (padding or 40)) end
UIDropDownMenu_SetText = function(frame, text) frame.dropdownText = text end
UIDropDownMenu_Initialize = function(frame, callback, displayMode, level, menuList)
    frame.initialize, frame.displayMode, frame.menuList = callback, displayMode, menuList
    -- The client populates a dropdown during initialization, before it opens.
    if callback then callback(frame, level, menuList) end
end
UIDropDownMenu_CreateInfo = function() return {} end
UIDropDownMenu_AddButton = function() end
ToggleDropDownMenu = function(_, _, frame) if frame and frame.initialize then frame.initialize(frame, 1) end end
CloseDropDownMenus = function() end
hooksecurefunc = function() end
GetTime = function() return H.now end
GetServerTime = function() return 1788656400 end
GetCurrentRegionName = function() return "US" end
time = function() return 1788656400 end
date = os.date
debugprofilestop = function() return H.now * 1000 end
C_Timer = { After = function(delay, callback) table.insert(H.timers, { at = H.now + delay, callback = callback }) end }
geterrorhandler = function() return function(err) table.insert(H.errors, tostring(err)) end end
UnitClass = function() return "Druid", "DRUID" end
UnitClassBase = function() return "DRUID" end
UnitName = function() return "Fixture" end
UnitLevel = function() return 70 end
UnitRace = function() return "Night Elf", "NightElf" end
UnitFactionGroup = function() return "Alliance" end
GetRealmName = function() return "Simulation" end
GetNumTalentTabs = function() return 0 end
GetNumFactions = function() return 0 end
GetNumSkillLines = function() return 0 end
GetContainerNumSlots = function() return 0 end
GetInventoryItemID = function(_, slot) return H.equipped[slot] end
GetInventoryItemLink = function(_, slot) return H.equipped[slot] and ("item:" .. H.equipped[slot]) end
GetItemInfo = function(id)
    id = tonumber(id) or tonumber(tostring(id):match("item:(%d+)"))
    if not id or H.coldItems[id] then return nil end
    local data = BigBiSList and BigBiSList.dataIndex and BigBiSList.dataIndex.itemsById[id]
    return H.itemNames[id] or (data and data.name) or ("Fixture item " .. id), "item:" .. id, 4, 100, 70,
        "Armor", "Leather", 1, "INVTYPE_HEAD", 100000 + id, 0
end
GetItemInfoInstant = function(id) return id, "Armor", "Leather", "INVTYPE_HEAD" end
GetItemQualityColor = function() return .64, .21, .93 end
GetSpellInfo = function(id) return "Fixture spell " .. tostring(id), nil, "Interface\\Icons\\INV_Misc_QuestionMark" end
GetSpellLink = function(id) return "spell:" .. tostring(id) end
GetScreenWidth = function() return UIParent:GetWidth() end
GetScreenHeight = function() return UIParent:GetHeight() end
IsShiftKeyDown = function() return H.modifiers.shift == true end
IsControlKeyDown = function() return H.modifiers.control == true end
IsAltKeyDown = function() return H.modifiers.alt == true end
ChatEdit_InsertLink = function(link) H.chatLink = link end
DressUpItemLink = function(link) H.previewLink = link end
SetItemRef = function(link) H.referenceLink = link end
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
GameTooltip = make("GameTooltip", "GameTooltip")
ItemRefTooltip = make("GameTooltip", "ItemRefTooltip")
local function tooltipLine(tooltip, index)
    tooltip.nativeRows = tooltip.nativeRows or {}
    local row = tooltip.nativeRows[index]
    if not row then
        row = tooltip:CreateFontString(tooltip.name and tooltip.name .. "TextLeft" .. index, "ARTWORK", "GameTooltipText")
        row.tooltip, row.tooltipIndex = tooltip, index
        tooltip.nativeRows[index] = row
    end
    return row
end
function H.layoutTooltip(tooltip)
    local width, height = 140, 10
    for index, text in ipairs(tooltip.lines or {}) do
        local row = tooltipLine(tooltip, index)
        row:SetText(text)
        -- Inline textures reserve real native line geometry, including an
        -- embedded addon section. Do not infer geometry from that section.
        local textureHeight, textureWidth = text:match("ui%-icons%.tga:(%d+):(%d+)")
        local lineWidth = tonumber(textureWidth) or row:GetStringWidth()
        width = math.max(width, lineWidth + 20)
        row:ClearAllPoints(); row:SetPoint("TOPLEFT", tooltip, "TOPLEFT", 10, -height)
        row:SetWidth(lineWidth)
        row:SetHeight(tonumber(textureHeight) or select(2, intrinsic(row)))
        row:Show()
        height = height + row:GetHeight() + 2
    end
    for index = #(tooltip.lines or {}) + 1, #(tooltip.nativeRows or {}) do tooltip.nativeRows[index]:Hide() end
    tooltip:SetSize(width, height + 8)
end
function methods:SetOwner(owner) self.owner = owner; self.lines = {}; if self.scripts.OnTooltipCleared then self.scripts.OnTooltipCleared(self) end end
function methods:GetOwner() return self.owner end
function methods:IsOwned(owner) return self.owner == owner end
function methods:AddLine(text, r, g, b, wrap)
    self.lines = self.lines or {}; table.insert(self.lines, text)
    if self.kind == "GameTooltip" then
        local row = tooltipLine(self, #self.lines)
        row:SetText(text); row:SetTextColor(r or 1, g or 1, b or 1); row:SetWordWrap(wrap)
    end
end
function methods:AddDoubleLine(left, right) self:AddLine(left .. " " .. right) end
function methods:SetHyperlink(link)
    self.hyperlink = link; self.lines = { "Native: " .. link }
    if self.scripts.OnTooltipCleared then self.scripts.OnTooltipCleared(self) end
    if link:find("item:", 1, true) and self.scripts.OnTooltipSetItem then self.scripts.OnTooltipSetItem(self) end
end
function methods:SetItemByID(id) self:SetHyperlink("item:" .. tostring(id)) end
function methods:SetSpellByID(id) self:SetHyperlink("spell:" .. tostring(id)) end
function methods:GetItem() return "Fixture", self.hyperlink end
function methods:NumLines() return #(self.lines or {}) end
function H.tooltipSectionLines(tooltip)
    local lines = {}
    local section = tooltip.__bigBisSection
    if section and section:IsVisible() then
        for _, row in ipairs(section.rows) do
            if row:IsShown() then lines[#lines + 1] = (row.__bigBisIndent == 24 and "    " or row.__bigBisIndent == 12 and "  " or "") .. plain(row:GetText()) end
        end
    elseif tooltip.__bigBisTextSection and tooltip:IsShown() then
        local text = tooltip.__bigBisTextSection.slot and tooltip.__bigBisTextSection.slot:GetText()
        for line in plain(text):gmatch("[^\n]+") do lines[#lines + 1] = line end
    end
    return lines
end
function H.tooltipLines(tooltip)
    local lines = {}
    local section = tooltip.__bigBisSection
    local function addSection()
        if section and section:IsShown() then
            for _, line in ipairs(H.tooltipSectionLines(tooltip)) do lines[#lines + 1] = line end
        end
    end
    local embedded
    for _, text in ipairs(tooltip.lines or {}) do
        if section and text == section.slotText then addSection(); embedded = true
        else lines[#lines + 1] = plain(text) end
    end
    if not embedded then addSection() end
    return lines
end
function H.tooltipText(tooltip) return table.concat(H.tooltipLines(tooltip), "\n") end
function H.tooltipPurposeColor(tooltip, purpose)
    for _, group in ipairs(tooltip.__bigBisSection and tooltip.__bigBisSection.groups or {}) do
        if group:IsShown() and group.purpose == purpose then return group.fill.colorTexture end
    end
end
function H.tooltipRowColor(tooltip, text)
    for _, row in ipairs(tooltip.__bigBisSection and tooltip.__bigBisSection.rows or {}) do
        if row:IsShown() and plain(row:GetText()) == text then return row.textColor end
    end
    return tooltip.rowColors and tooltip.rowColors[text]
end
function H.tick()
    local activity = false
    for _, node in ipairs(H.frames) do
        local width, height = node:GetWidth(), node:GetHeight()
        if node.lastWidth ~= width or node.lastHeight ~= height then
            node.lastWidth, node.lastHeight = width, height
            if node.scripts.OnSizeChanged then node.scripts.OnSizeChanged(node, width, height); activity = true end
        end
    end
    local pending = H.timers
    H.timers = {}
    for _, timer in ipairs(pending) do
        if timer.at <= H.now then
            local done = H.onWork and H.onWork("timers", timer.callback)
            timer.callback(); activity = true
            if done then done() end
        else table.insert(H.timers, timer) end
    end
    for _, node in ipairs(H.frames) do
        if node.scripts.OnUpdate and node:IsVisible() and node.lastUpdate ~= H.now then
            local elapsed = H.now - (node.lastUpdate or H.now - 1/60)
            node.lastUpdate = H.now
            local done = H.onWork and H.onWork("frames", node.scripts.OnUpdate)
            node.scripts.OnUpdate(node, elapsed)
            if done then done() end
            local observer = BigBiSList and BigBiSList.BadgeDiagnostics
            if not observer or node ~= observer.intervalFrame then activity = true end
        end
    end
    return activity
end

function H.settle()
    -- Each visible tooltip can project up to 58 levels per spec.
    for pass = 1, 600 do
        if not H.tick() then
            local nextFrameTimer = false
            for _, timer in ipairs(H.timers) do
                if timer.at <= H.now + 1/60 then nextFrameTimer = true; break end
            end
            for _, frame in ipairs(H.frames) do
                local observer = BigBiSList and BigBiSList.BadgeDiagnostics
                if (not observer or frame ~= observer.intervalFrame) and frame:IsVisible() and frame.scripts.OnUpdate then
                    nextFrameTimer = true; break
                end
            end
            for _, tooltip in ipairs({GameTooltip, ItemRefTooltip}) do
                if tooltip.__bigBisSectionRefresh then nextFrameTimer = true end
            end
            if not nextFrameTimer then return end
        end
        -- Each active pass is a new rendered frame. Keeping GetTime frozen
        -- would starve work correctly deferred after a spent frame budget.
        H.now = H.now + 1/60
    end
    error("UI geometry or refresh timers did not settle after 600 passes")
end
function H.useReferenceTalents(className, spec, recorded)
    local model = BigBiSListData.character_scoring
    local profile = model.profiles[className .. "/" .. spec]
    local ranks = profile.scenarios.pre_raid.reference_ranks
    if recorded then
        ranks = {}
        local index = 0
        for rank in recorded:gmatch("%d+") do
            index = index + 1
            ranks[tostring(assert(profile.entries[index]))] = tonumber(rank)
        end
        assert(index == #profile.entries, "The captured talent ranks do not match the active profile")
    end
    local nodes, definitions = {}, {}
    for entry, trait in pairs(model.traits) do
        nodes[trait.node_id], definitions[trait.definition_id] = tonumber(entry), trait.spell_id
    end
    local trees, present = {}, {}
    for _,entry in ipairs(profile.entries) do
        local tree = assert(model.traits[tostring(entry)].tree_id)
        if not present[tree] then
            trees[#trees+1],present[tree]=tree,true
        end
    end
    C_ClassTalents = {GetActiveConfigID = function() return 1 end}
    C_Traits = {
        GetConfigInfo = function() return {treeIDs = trees} end,
        GetGroupDisplayInfoByTreeID = function() return {{groupID = 1, displayName = spec}} end,
        GetGroupCurrencyInfo = function() return {{traitNodeGroupID = 1, currencyInfos = {{spent = 31}}}} end,
        GetNodeInfo = function(_, node)
            local entry = assert(nodes[node])
            local rank = ranks[tostring(entry)] or 0
            return {entryIDs = {entry}, activeEntry = rank > 0 and {entryID = entry, rank = rank} or nil}
        end,
        GetDefinitionInfo = function(id) return {spellID = definitions[id]} end,
    }
end

function H.usePaladinReferenceTalents(spec, recorded)
    return H.useReferenceTalents("Paladin", spec, recorded)
end

function H.loadForeverPackage(root)
    SlashCmdList = {}
    strmatch = string.match
    H.installMinimap()
    local private = {}
    for entry in io.lines(root .. "/BigBiSList_Camelot.toc") do
        local file = entry:match("^%s*(.-%.lua)%s*$")
        if file then assert(loadfile(root .. "/" .. file:gsub("\\", "/")))("BigBiSList", private) end
    end
    return BigBiSList.UI
end

function H.load(flavor, fullGuide)
    local forever = flavor == "forever"
    local root = forever and os.getenv("BBL_FOREVER_RUNTIME_ROOT")
    if root and fullGuide and os.getenv("BBL_TEST_EXACT_TOC") == "1" then
        local ui = H.loadForeverPackage(root)
        if not GetBuildInfo then
            GetBuildInfo = function() return "Forever", BigBiSListData.stat_rank.roll_build end
            BigBiSList.ForeverGearRating:GetCatalog(BigBiSListData.stat_rank)
            GetBuildInfo = nil
        end
        BigBiSList:EnsureDatabase()
        BigBiSList:InitTooltip()
        return ui
    end
    local function chunk(name) return loadfile(root and root .. "/" .. name or name) end
    assert(chunk(forever and "DataForever.lua" or "Data.lua"))("BigBiSList")
    if forever then assert(chunk("PublishedGearForever.lua"))() end
    if forever and fullGuide then
        assert(chunk("GuideDataForever.lua"))()
        -- Single-file historical writers predate the generation stamp.
        -- Once the writer advertises a pair, a missing or unparseable
        -- continuation is a broken package even for a first-file class.
        local continuation, message = chunk("GuideRanksForever.lua")
        if continuation or BigBiSListData.guide_index and BigBiSListData.guide_index.generation then
            assert(continuation,message)()
        end
    end
    assert(chunk("Config.lua"))("BigBiSList")
    if forever then
        assert(chunk("ForeverScoring.lua"))("BigBiSList")
        assert(chunk("ForeverGearRating.lua"))("BigBiSList")
        -- Existing offline scoring fixtures use the published rolls and omit the live talent APIs.
        if not GetBuildInfo then
            GetBuildInfo = function() return "Forever", BigBiSListData.stat_rank.roll_build end
            BigBiSList.ForeverGearRating:GetCatalog(BigBiSListData.stat_rank)
            GetBuildInfo = nil
        end
    end
    for _, file in ipairs({ "DataIndex.lua", "Widgets.lua", "UI.lua", "DetailsSources.lua", "ComparisonUI.lua" }) do assert(chunk(file))("BigBiSList") end
    if forever then assert(chunk("ForeverItemDisplays.lua"))("BigBiSList") end
    assert(chunk("Tooltip.lua"))("BigBiSList")
    if forever then
        for _, file in ipairs({"ForeverGuide.lua", "ForeverBrowse.lua", "BadgeDiagnostics.lua", "BadgeDependencies.lua", "BaganatorBank.lua", "AcquisitionHighlights.lua"}) do
            assert(chunk(file))("BigBiSList")
        end
    end
    BigBiSList:EnsureDatabase()
    BigBiSList:InitTooltip()
    return BigBiSList.UI
end
function H.rect(frame) return rect(frame) end
function H.expectBadgeArt(frame, art, expected, color)
    local clock = expected == "clock"
    local coin = expected == "Interface\\MoneyFrame\\UI-GoldIcon"
    local oldGeometry = clock or coin
    local size = oldGeometry and 14 or 12
    local anchor = oldGeometry and "BOTTOMLEFT" or "CENTER"
    local background = frame.background
    assert(background:IsVisible() and art:IsVisible(), "Badge backing or glyph is hidden")
    assert(background.drawLayer == "BACKGROUND" and art.drawLayer == "ARTWORK", "Badge layers changed")
    assert(not frame.tint and not art.desaturated and art:GetAlpha() == 1 and
        table.concat(art.vertexColor, ",") == "1,1,1,1", "Badge glyph lost its original colors")
    local x, y, w, h = H.rect(frame)
    local bx, by, bw, bh = H.rect(background)
    assert(w == 16 and h == 16 and x == bx and y == by and w == bw and h == bh, "Backing must fill the 16-unit badge")
    local point, relative, relativePoint, dx, dy = art:GetPoint()
    assert(point == anchor and relative == frame and relativePoint == anchor and dx == 0 and dy == 0 and not art:GetPoint(2),
        "Badge artwork kept a pooled anchor")
    assert(art:GetWidth() == size and art:GetHeight() == size, "Badge glyph has wrong dimensions")
    local rgba = background.colorTexture
    assert(rgba[4] == 1, "Badge backing is translucent")
    for channel, value in ipairs(color or {}) do assert(math.abs(rgba[channel] - value) < .001, "Badge backing lost its tier color") end
    assert((art.iconKey or art:GetTexture()) == expected, "Badge has the wrong artwork")
    local crop = clock and {.125,.25,.25,.375} or expected == "upgradeArrow" and {.125,.25,.375,.5} or {0,1,0,1}
    assert(table.concat(art.texCoord, ",") == table.concat(crop, ","), "Badge artwork kept a pooled crop")
end
function H.expectBounded(frame, parent, label)
    local x, y, width, height = rect(frame)
    local px, py, pw, ph = rect(parent)
    assert(width >= -0.1 and height >= -0.1, label .. " has negative geometry")
    assert(x >= px - 1 and x + width <= px + pw + 1, label .. " exceeds horizontal bounds: " .. x .. "," .. width .. " vs " .. px .. "," .. pw)
    assert(y >= py - 1 and y + height <= py + ph + 1, label .. " exceeds vertical bounds")
end
function H.expectHorizontalBounds(frame, parent, label)
    local x, _, width = rect(frame)
    local px, _, pw = rect(parent)
    assert(x >= px - 1 and x + width <= px + pw + 1, label .. " exceeds horizontal bounds")
end
function H.expectRowsBounded(ui, label)
    for _, row in ipairs(ui.activeRenderFrames or {}) do
        H.expectBounded(row, ui.contentListLayer, label .. " realized row")
        if row.boundData then
            for _, name in ipairs({ "iconButton", "nameText", "subText", "rankText", "findButton", "actionButton" }) do
                if row[name] and row[name]:IsVisible() then H.expectBounded(row[name], row, label .. " " .. name) end
            end
            for name, cell in pairs(row.cells or {}) do
                if cell:IsVisible() then H.expectBounded(cell, row, label .. " " .. name .. " cell") end
            end
        end
    end
end
return H
