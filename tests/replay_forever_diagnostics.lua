-- Exercise the registered diagnostics commands and the terminal logout save.
local root, mode, build = assert(arg[1]), assert(arg[2]), assert(arg[3])
assert(mode == "endgame" or mode == "leveling" or mode == "restricted")
local H = dofile("tests/lua_ui_harness.lua")
GetTimePreciseSec = function() return H.now end
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return mode == "leveling" and 56 or 60 end
local lines = {}
DEFAULT_CHAT_FRAME.AddMessage = function(_, message) lines[#lines + 1] = message end
local function messages(fragment)
    local found = 0
    for _, text in ipairs(lines) do if text:find(fragment, 1, true) then found = found + 1 end end
    return found
end
local metric = {SessionAverageTime = 0, RecentAverageTime = 1, EncounterAverageTime = 2, LastTime = 3, PeakTime = 4}
Enum = {AddOnProfilerMetric = metric}
local secret = {}
issecretvalue = function(value) return value == secret end
C_AddOnProfiler = {
    GetAddOnMetric = function(name, key)
        assert(name == "BigBiSList")
        if mode == "restricted" and key == metric.SessionAverageTime then error("Recorded restricted call") end
        if mode == "restricted" and key == metric.EncounterAverageTime then return -1 end
        if mode == "restricted" and key == metric.LastTime then return secret end
        if mode == "restricted" and key == metric.PeakTime then return math.huge end
        return (key + 1) / 4
    end,
    GetApplicationMetric = function(key)
        assert(key == metric.RecentAverageTime)
        return mode == "restricted" and 1 or 11.5
    end,
    GetOverallMetric = function(key)
        assert(key == metric.RecentAverageTime)
        return 2
    end,
}
BigBiSListCharDB = {forever = {badgeDiagnostics = mode == "restricted" and {version = 0}
    or {version = 1, sessions = {{sequence = 1}, {sequence = 2}, {sequence = 3}}}}}

local ui = H.loadForeverPackage(root)
local addon = BigBiSList
assert(SLASH_BIGBISLIST1 == "/bigbis" and SLASH_BIGBISLIST2 == "/bbl" and SLASH_BIGBISLISTTEST1 == "/bbltest")
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
local leveling = mode == "leveling"
addon:SetContentMode(leveling and "leveling" or "endgame")
addon:SetSelection("Paladin", "Retribution", "PR", leveling and "Gear Guide" or "By Slot")
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
SlashCmdList.BIGBISLIST("  STATUS  ")
assert(messages("WoW Forever 1.60.1." .. build .. " · Interface 16001") == 1 and messages("Data: ") == 1)

local incompleteHelmetChecks = 0
if mode == "endgame" then
    local rating = addon.ForeverGearRating
    local compare = rating.GetOwnedOpportunity
    function rating:GetOwnedOpportunity(context, item, ...)
        local result, status = compare(self, context, item, ...)
        if item and item.key == "10504:0:0:0:1:13057" and item.stats == false then
            incompleteHelmetChecks = incompleteHelmetChecks + 1
            assert(not (result and type(result.delta) == "number") and not self:ReliableGain(result),
                "The unresolved Goblin Rocket Helmet acquired a comparison score")
        end
        return result, status
    end
end
if mode == "endgame" or leveling then
    local success, failure = pcall(SlashCmdList.BIGBISLISTTEST, "")
    assert(success, "The registered smoke command failed: " .. tostring(failure))
    assert(messages("Smoke test passed. Saved variable BigBiSListDB is initialized.") == 1
        and messages("Timing GetDataIndex:") == 1 and messages("Timing filter availability:") == 1)
    if leveling then
        assert(messages("Timing leveling rows:") == 1 and messages("Timing planner rows:") == 0)
    else
        assert(messages("Timing phase rows:") == 1 and messages("Timing planner rows:") == 1 and incompleteHelmetChecks > 0,
            "The active Pre-Raid smoke test never checked its unresolved exact helmet")
    end
end
if mode == "endgame" then
    local function advance(frames)
        for _ = 1, frames do H.now = H.now + 1/60; H.tick() end
    end
    SlashCmdList.BIGBISLISTTEST("PeRf")
    advance(6)
    SlashCmdList.BIGBISLISTTEST("perf")
    advance(48)
    SlashCmdList.BIGBISLISTTEST("perf")
    advance(660)
    assert(ui.frame:IsVisible() and ui.hasRenderedContent and messages("warming for 0.5s, then sampling 10s idle") == 3)
    assert(messages("Big BiS List perf: first rows=") == 1, "A superseded performance smoke published a second result")
elseif leveling then
    SlashCmdList.BIGBISLIST("")
    H.settle()
end

H.fireEvent("PLAYER_LOGOUT")
local db = addon:GetCharacterDB()
local saved = assert(db.runtimeDiagnostics, "Logout did not record the runtime diagnostic")
local history = assert(db.badgeDiagnostics)
local session = assert(history.sessions[#history.sessions])
assert(saved.version == 3 and saved.build == build and saved.guideGeneration == BigBiSListData.guide_index.generation
    and saved.shown == (mode ~= "restricted") and session.clientBuild == build and session.interface == 16001
    and session.schema == 4 and history.version == 1)
assert(saved.view == (leveling and "gearGuide" or "bisList") and #saved.jobs == math.min(saved.queuedJobs, 12))
assert(saved.storageVisibility.native.bags == false and saved.storageVisibility.native.bank == false)
if mode == "restricted" then
    for name in pairs(saved.profilerMs) do
        assert(name == "RecentAverageTime", "An unreadable or invalid metric entered the logout record")
    end
    assert(#history.sessions == 1 and saved.profilerMs.RecentAverageTime == .5
        and saved.menuRecentCPUPercent == nil, "Restricted, negative or unbounded profiler data was persisted")
else
    assert(#history.sessions == 3 and history.sessions[1].sequence == 2 and history.sessions[2].sequence == 3)
    assert(saved.profilerMs.SessionAverageTime == .25 and saved.profilerMs.LastTime == 1 and saved.profilerMs.PeakTime == 1.25
        and saved.menuRecentCPUPercent == 5, "Logout diagnostic disagreed with reviewed AddOn List metric units")
end
assert(#H.errors == 0, table.concat(H.errors, "\n"))
print("diagnostic-logout", mode, saved.view, tostring(saved.shown), #history.sessions)
