-- Read the visible section, independently of both tooltip settlement and
-- the storage diagnostic's eventual notification. No production hooks.
local function contains(text, part)
    return text:find(part, 1, true) ~= nil
end

return function(mode, negative)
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
    return seen
end
