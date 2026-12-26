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
reject("unconditional upgrade", "Guide facts\nUpgrade", 135893, true)
local function lost(why, final)
    local state = new("held")
    state:observe(100, good, true, 135893, true)
    state:observe(200, final, true, 135893, true)
    local ok, problem = pcall(function() state:result(0) end)
    assert(not ok and problem:find(why, 1, true), tostring(problem))
end
lost("lost personal verdict", "Guide facts")
lost("lost useful Alt details", "Survivability downgrade\nThreat best owned")
reject("duplicate exact calculation", good, 135893, true, 1)
reject("wrong Threat delta", good:gsub("%+3 estimated", "+2 estimated"), 135893, true)
reject("wrong Survivability delta", good:gsub("12%.2 points", "12.7 points"), 135893, true)
reject("replacement without a verdict", "Band of Mending replaces Chivalrous Signet", 135893, true)
reject("wrong replacement", good .. " II", 135893, true)
reject("missing useful Alt details", "Survivability downgrade\nThreat best owned", 135893, true)
local recovery = new("held")
recovery:observe(0, "Waiting for item data", true)
recovery:observe(1000, "Survivability downgrade\nThreat best owned", true, 135893, true)
recovery:observe(1250, good, true, 135893, true)
local met, personal, badge, detail = recovery:recovery(0, 750)
assert(met and personal == 250 and badge == 250 and detail == 500)
assert(not recovery:result(0) and not recovery:recovery(0, 749))
local okEarly, early = pcall(function() recovery:recovery(0, 1001) end)
assert(not okEarly and early:find("premature decision before dependency", 1, true))
local wrongFirst = new("held")
local ok, problem = pcall(function()
    wrongFirst:observe(50, good:gsub("%+3 estimated", "+4 estimated"), true, 135893, true)
    wrongFirst:observe(100, good, true, 135893, true)
end)
assert(not ok and problem:find("wrong Threat delta", 1, true))
local loss = "Survivability downgrade\nEzra's Seal of Authenticity\nNaglering\n-26.2 points\n"
    .. "Threat downgrade\nMagni's Will\nBand of Mending\n-16.1 points"
local function negative(why, text, icon, bound, completed)
    local state = new("held",true)
    local ok, problem = pcall(function()
        state:observe(100,text,true,icon,bound,completed)
        assert(state:result(0))
    end)
    if why then assert(not ok and problem:find(why,1,true),tostring(problem))
    else assert(ok,tostring(problem)) end
end
negative(nil,loss,nil,true,true)
negative("missing negative decision",loss,nil,true,false)
negative("negative copy acquired a glyph",loss,135893,true,true)
negative("stale negative decision",loss,nil,false,true)
negative("wrong negative Threat delta",loss:gsub("16%.1","12.1"),nil,true,true)
negative("wrong negative comparison basis",loss:gsub("Naglering","Other"),nil,true,true)
negative("premature negative verdict",good,nil,true,true)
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
