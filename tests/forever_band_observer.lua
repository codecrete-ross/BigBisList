-- Read the visible section, independently of both tooltip settlement and
-- the storage diagnostic's eventual notification. No production hooks.
local function contains(text, part)
    return text:find(part, 1, true) ~= nil
end

return function(mode)
    assert(mode == "held" or mode == "compact" or mode == "later")
    local seen = {mode = mode, alt = mode == "held" and 0 or nil}
    function seen:observe(ms, text, current, glyph, bound)
        if glyph then
            assert(bound, "stale badge binding")
            assert(glyph == 135893, "incorrect badge glyph")
            self.badge = self.badge or ms
        elseif self.badge then
            error("lost badge glyph")
        end
        if not text then return end
        self.section = self.section or ms
        local plain = text:gsub("|cn[%w_]+:", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        local personal = contains(plain, "Survivability downgrade") or contains(plain, "Threat best owned")
            or contains(plain, "Survivability upgrade") or contains(plain, "Threat upgrade")
            or contains(plain, "Equip now")
        if not personal then return end
        assert(current, "stale personal advice")
        assert(contains(plain, "Survivability downgrade") and contains(plain, "Threat best owned")
            and not contains(plain, "Survivability upgrade") and not contains(plain, "Threat upgrade"),
            "premature personal verdict")
        self.personal = self.personal or ms
        if not self.alt then return end
        if contains(plain, "Band of Mending replaces ") then
            assert(contains(plain, "Band of Mending replaces Chivalrous Signet"), "wrong replacement")
        end
        if contains(plain, "-12.2 points") and contains(plain, "+3 estimated points")
            and contains(plain, "Band of Mending replaces Chivalrous Signet") then
            self.details = self.details or ms
        end
    end
    function seen:result(duplicates)
        assert(duplicates == 0, "duplicate exact calculation")
        assert(self.badge, "missing badge glyph")
        assert(self.personal, "missing personal verdict")
        assert(self.mode == "compact" or self.alt and self.details, "missing useful Alt details")
        local delay = self.details and self.details - self.alt
        local pass = self.personal <= 250.000001 and self.badge <= 250.000001
            and (not delay or delay <= 500.000001)
        return pass, delay
    end
    return seen
end
