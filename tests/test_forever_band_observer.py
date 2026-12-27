"""Independent first-display checks, including negative controls."""

import subprocess
import unittest

from tests.test_addon_runtime_lua import find_lua51
from tools.project import ADDON_DIR


class BandObserverTests(unittest.TestCase):
    def test_final_presentation_tracks_visible_text_and_binding_through_drain(self):
        lua = find_lua51()
        self.assertTrue(lua)
        script = r"""
local new = dofile("tests/forever_band_observer.lua")
local function line(text)
    return {method = "AddLine", values = {text}}
end
local first = {signature = "primary", lines = {line("Verdict")}}
local full = {signature = "all", lines = {
    line("Verdict"),
    {method = "AddDoubleLine", values = {"Gear", "owned"}},
    {method = "AddLine", values = {"  |cffffffffLoss|r"}, style = {indent = 24}},
}}
local text = "Verdict\nGear owned\n    Loss"
local slot = {IsVisible = function() return true end, GetText = function() return "space" end}
local function draw(s, ms, visible, signature, requested, queued)
    s:observePresentation(ms, visible, true, {identity = "copy", signature = signature,
        slot = slot, slotText = "space"},
        "copy", requested, queued, false)
end
local function start()
    local s = new("held")
    s.personal, s.currentPersonal = 100, true
    draw(s, 100, "Verdict", "primary", first)
    -- The producer has settled. Its replacement section is still queued.
    draw(s, 500, "Verdict", "primary", full, true)
    return s
end
local function rejects(message, change)
    local s = start()
    local ok, err = pcall(function()
        change(s)
        s:finalPresentation()
    end)
    assert(not ok and err:find(message, 1, true), tostring(err))
end
for _, delay in ipairs({0, 100}) do
    for _, onlyLayout in ipairs({true, false}) do
        local s = start()
        if onlyLayout then draw(s, 700, text, "primary", full, true) end
        draw(s, 700 + delay, text, "all", full)
        draw(s, 1200, text, "all", full)
        local lines, visible, stable = s:finalPresentation()
        assert(lines == (onlyLayout and 700 or 700 + delay))
        assert(visible == 700 + delay and stable == visible and s.personal == 100)
    end
end
-- Revalidation can briefly drop the producer's target while the signed
-- section stays visible. Keep both the first paint and the final binding.
local resumed = start()
draw(resumed, 700, text, "all", full)
draw(resumed, 750, text, "all", nil)
draw(resumed, 800, text, "all", full)
local printed, painted, stable = resumed:finalPresentation()
assert(printed == 700 and painted == 700 and stable == 800)
rejects("not published", function() end)
rejects("not published", function(s) draw(s, 700, text, "other", full) end)
rejects("not published", function(s) draw(s, 700, text, "all", full, true) end)
rejects("stale tooltip owner", function(s)
    draw(s, 700, text, "all", full)
    s:observePresentation(750, text, false, {identity = "copy", signature = "all"}, "copy", full)
end)
rejects("wrong tooltip section binding", function(s)
    s:observePresentation(700, text, true, {identity = "other", signature = "all"}, "copy", full)
end)
rejects("lost tooltip reservation", function(s)
    s:observePresentation(700, text, true, {identity = "copy", signature = "all",
        slot = slot, slotText = "old space"}, "copy", full)
end)
rejects("missing visible personal advice", function(s) draw(s, 700, nil, "all", full) end)
rejects("visible text differs", function(s)
    draw(s, 700, "Verdict", "all", full)
    draw(s, 750, text, "all", full)
end)
rejects("lost final tooltip", function(s)
    draw(s, 700, text, "all", full)
    draw(s, 750, text, "other", full)
    draw(s, 800, text, "all", full)
end)
rejects("lost final tooltip", function(s)
    draw(s, 700, text, "all", full)
    draw(s, 750, "Verdict", "primary", first)
    draw(s, 800, text, "all", full)
end)
local native = start()
native:observePresentation(650, "Verdict\nGear owned\n  Loss", true,
    {identity = "copy", signature = "all"}, "copy", full, false, true)
assert(native:finalPresentation() == 650)
"""
        subprocess.run([lua, "-"], input=script, text=True, cwd=ADDON_DIR, check=True, timeout=30)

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
