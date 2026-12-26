-- Read the visible section, independently of both tooltip settlement and
-- the storage diagnostic's eventual notification. No production hooks.
local function contains(text, part)
    return text:find(part, 1, true) ~= nil
end

local function screenBounds(region)
    local scale = region:GetEffectiveScale()
    local left, bottom, right, top = region:GetLeft(), region:GetBottom(), region:GetRight(), region:GetTop()
    if left and bottom and right and top and scale and scale > 0 then
        return left * scale, bottom * scale, right * scale, top * scale
    end
end

local function intersectBounds(frame, left, bottom, right, top)
    local clipLeft, clipBottom, clipRight, clipTop = screenBounds(frame)
    if not clipLeft then return end
    left, bottom = math.max(left, clipLeft), math.max(bottom, clipBottom)
    right, top = math.min(right, clipRight), math.min(top, clipTop)
    if right > left and top > bottom then return left, bottom, right, top end
end

local function showsBadge(art, glyph, visual, viewport)
    if not art or art.visualKey ~= visual or not art:IsVisible() or art:GetEffectiveAlpha() <= 0 then return false end
    local icon = art.icon or art.corner and art.corner.symbol
    local texture = icon and icon:GetTexture()
    if not texture or (icon.iconKey or texture) ~= glyph or not icon:IsVisible() or icon:GetAlpha() <= 0 then
        return false
    end
    local left, bottom, right, top = screenBounds(icon)
    if not left then return false end
    left, bottom, right, top = intersectBounds(UIParent, left, bottom, right, top)
    if left and viewport then left, bottom, right, top = intersectBounds(viewport, left, bottom, right, top) end
    local parent = art:GetParent()
    while left and parent and parent ~= UIParent do
        if parent.DoesClipChildren and parent:DoesClipChildren() then
            left, bottom, right, top = intersectBounds(parent, left, bottom, right, top)
        end
        parent = parent:GetParent()
    end
    return left ~= nil
end

local function newObserver(mode, negative)
    assert(mode == "held" or mode == "compact" or mode == "later")
    local seen = {mode = mode, alt = mode == "held" and 0 or nil}
    function seen:observe(ms, text, current, glyph, bound, confirmed)
        -- Keep the current paint separate from the first readable one.
        -- A later repaint that loses a line must not inherit the first result.
        self.currentPersonal, self.currentDetails = nil, nil
        if negative then
            assert(not glyph, "negative copy acquired a glyph")
            if confirmed then
                assert(bound, "stale negative decision")
                self.badge = self.badge or ms
            end
        elseif glyph then
            assert(bound, "stale badge binding")
            assert(glyph == 135893, "incorrect badge glyph")
            self.badge = self.badge or ms
        elseif self.badge then
            error("lost badge glyph")
        end
        if not text then return end
        self.section = self.section or ms
        local plain = text:gsub("|cn[%w_]+:", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        local personal = contains(plain, "Survivability ") or contains(plain, "Threat ") or contains(plain, "Equip now")
        if not personal then
            assert(not ("\n" .. plain:lower()):match("\n%s*upgrade%f[%A]"), "unconditional upgrade")
            assert(not contains(plain,"Band of Mending replaces "), "replacement without a verdict")
            return
        end
        assert(current, "stale personal advice")
        if negative then
            assert(contains(plain, "Survivability downgrade") and contains(plain, "Threat downgrade")
                and not contains(plain, "Threat best owned") and not contains(plain, "Equip now")
                and not contains(plain, " upgrade"), "premature negative verdict")
            self.personal, self.currentPersonal = self.personal or ms, true
            if not self.alt then return end
            local split = assert(plain:find("Threat downgrade", 1, true))
            local survival = plain:sub(1, split-1)
            local threat = plain:sub(split):match("^(.-)\n%s*Solo ") or plain:sub(split)
            local defense = survival:match("Survivability downgrade.-([+-][%d%.]+) points")
            local loss = threat:match("Threat downgrade.-([+-][%d%.]+) points")
            if defense then assert(defense == "-26.2", "wrong negative Survivability delta") end
            if loss then assert(loss == "-16.1", "wrong negative Threat delta") end
            if defense and loss then
                assert(contains(survival,"Ezra's Seal of Authenticity") and contains(survival,"Naglering")
                    and contains(threat,"Magni's Will") and contains(threat,"Band of Mending"),
                    "wrong negative comparison basis")
                self.details, self.currentDetails = self.details or ms, true
            end
            return
        end
        assert(contains(plain, "Survivability downgrade") and contains(plain, "Threat best owned")
            and not contains(plain, "Survivability upgrade") and not contains(plain, "Threat upgrade"),
            "premature personal verdict")
        self.personal, self.currentPersonal = self.personal or ms, true
        if not self.alt then return end
        -- Read the two purpose blocks separately. A later correct paint,
        -- another spec, or a matching contribution must not mask a bad delta.
        local split = assert(plain:find("Threat best owned", 1, true))
        local survival = plain:sub(1, split-1)
        local threat = plain:sub(split):match("^(.-)\n%s*Solo ") or plain:sub(split)
        local after = threat:match("Band of Mending replaces ([^\n]+)")
        if after then assert(after:match("^Chivalrous Signet%s*$"), "wrong replacement") end
        local defense = survival:match("Survivability downgrade.-([+-][%d%.]+) points")
        local gain = threat:match("([+-][%d%.]+) estimated points")
        if defense then assert(defense == "-12.2", "wrong Survivability delta") end
        if gain then assert(gain == "+3", "wrong Threat delta") end
        if defense and gain and after then self.details, self.currentDetails = self.details or ms, true end
    end
    function seen:result(duplicates)
        assert(duplicates == 0, "duplicate exact calculation")
        assert(self.badge, negative and "missing negative decision" or "missing badge glyph")
        assert(self.personal, "missing personal verdict")
        assert(self.mode == "compact" or self.alt and self.details, "missing useful Alt details")
        assert(self.currentPersonal, "lost personal verdict")
        assert(self.mode == "compact" or self.currentDetails, "lost useful Alt details")
        local delay = self.details and self.details - self.alt
        local pass = self.personal <= 250.000001 and self.badge <= 250.000001
            and (not delay or delay <= 500.000001)
        return pass, delay
    end
    function seen:recovery(duplicates, wait)
        assert(self.mode == "held" and wait >= 0)
        self:result(duplicates)
        assert(self.personal >= wait and self.badge >= wait and self.details >= wait,
            "premature decision before dependency")
        local personal, badge, details = self.personal - wait, self.badge - wait, self.details - wait
        return personal <= 250.000001 and badge <= 250.000001 and details <= 500.000001, personal, badge, details
    end
    return seen
end

return newObserver, showsBadge
