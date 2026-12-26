"""Independent first-display checks, including negative controls."""

import subprocess
import unittest

from tests.test_addon_runtime_lua import find_lua51
from tools.project import ADDON_DIR


class BandObserverTests(unittest.TestCase):
    def test_observer_controls(self):
        lua = find_lua51()
        self.assertTrue(lua)
        script = r"""
local new = dofile("tests/forever_band_observer.lua")
local good = "Survivability downgrade -12.2 points\nThreat best owned +3 estimated points\n"
    .. "Band of Mending replaces Chivalrous Signet"
local function reject(why, text, glyph, bound, repeats)
    local seen = new("held")
    local ok, failure = pcall(function()
        seen:observe(50, text, true, glyph, bound)
        seen:result(repeats or 0)
    end)
    assert(not ok and failure:find(why, 1, true), tostring(failure))
end
reject("wrong replacement", good:gsub("Chivalrous Signet", "another ring"), 135893, true)
reject("stale badge binding", good, 135893, false)
reject("missing badge glyph", good, nil, true)
reject("incorrect badge glyph", good, 1, true)
reject("premature personal verdict", "Survivability upgrade", 135893, true)
reject("duplicate exact calculation", good, 135893, true, 1)
reject("missing useful Alt details", good:gsub("%+3 estimated", "+2 estimated"), 135893, true)
for _, deadline in ipairs({250, 251}) do
    local seen = new("held")
    seen:observe(0, "Guide facts", true)
    seen:observe(deadline, good, true, 135893, true)
    assert(seen:result(0) == (deadline == 250), "late paint accepted")
end
for _, delay in ipairs({500, 501}) do
    local seen = new("later")
    seen:observe(200, "Survivability downgrade\nThreat best owned", true, 135893, true)
    seen.alt = 900
    seen:observe(900 + delay, good, true, 135893, true)
    assert(seen:result(0) == (delay == 500), "wrong Alt clock")
end
"""
        subprocess.run([lua, "-"], input=script, text=True, cwd=ADDON_DIR, check=True, timeout=30)
