-- A clean addon load isolates the comparison work caused by the BiS List controls.
local root, mode, pinned = arg[1] or ".", arg[2] or "endgame", arg[3]
local H = dofile("tests/lua_ui_harness.lua")
local menu, options = dofile("tests/lua_dropdown_client.lua")(pinned)
GetBuildInfo = function() return "1.60.1", "71346", nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return mode == "leveling" and 36 or 60 end
UnitGUID = function() return "Player-1-Plan28" end

local ui = H.loadForeverPackage(root)
local addon, rating = BigBiSList, BigBiSList.ForeverGearRating
H.usePaladinReferenceTalents("Protection")
H.fireEvent("ADDON_LOADED", "BigBiSList")
H.fireEvent("PLAYER_LOGIN")
addon:SetContentMode(mode)
addon:SetSelection("Paladin", "Protection", "PR", mode == "leveling" and "Gear Guide" or "By Slot")
local window = addon:GetAccountDB().profile.window
window.width, window.height, window.inspectorVisible = 960, 700, false
local counts = {requests = 0, jobs = 0, scores = 0, writes = 0}
local function count(object, name, bucket)
    local original = assert(object[name], name)
    object[name] = function(...)
        counts[bucket] = counts[bucket] + 1
        return original(...)
    end
end
for _, name in ipairs({"GetGuideTargetVerdict", "CompareTooltipItem", "CompareOnce", "GetLiveLevelingSwap"}) do
    count(rating, name, "requests")
end
count(addon.ForeverScoring, "ScoreLoadout", "scores")
count(rating, "SaveAdvice", "writes")
local tag = rating.TagWork
function rating:TagWork(job, owner, ...)
    if owner == "saved comparison" then counts.writes = counts.writes + 1 end
    if owner:find("comparison", 1, true) or owner == "reference row advice" then counts.jobs = counts.jobs + 1 end
    return tag(self, job, owner, ...)
end

local function noComparisons(action)
    assert(counts.requests == 0 and counts.jobs == 0 and counts.scores == 0 and counts.writes == 0,
        ("%s triggered %d comparison requests, %d jobs, %d scores and %d writes")
        :format(action, counts.requests, counts.jobs, counts.scores, counts.writes))
end
local function line()
    local guide = assert(ui.statPriority, "Missing stat priority control")
    assert(guide:IsVisible() and ui.tabBar:IsVisible(), "The priority line must appear above the list")
    local _, _, _, height = H.rect(guide)
    local _, selectorY = H.rect(ui.specDropdown)
    local _, guideY = H.rect(guide)
    local _, tabY, _, tabHeight = H.rect(ui.tabBar)
    assert(selectorY > guideY + height and guideY > tabY + tabHeight, "The priority line overlaps the selectors or tabs")
    return guide.line:GetText()
end
local first
local publish = ui.PublishGuidePage
function ui:PublishGuidePage(page)
    publish(self, page)
    if not first and self.renderModel and (self.renderModel.rowCount or 0) > 0 and self.statPriority then
        noComparisons("first draw")
        first = line()
    end
end
SlashCmdList.BIGBISLIST("")
H.settle()
noComparisons("cold open")
assert(first and first:find("Protection", 1, true), "First visible gear draw lacked the selected spec guidance")
local function selectPurpose(purpose)
    assert(ui.bisPurposeDropdown:IsVisible())
    if not menu:IsVisible() or menu.dropdown ~= ui.bisPurposeDropdown then ui.bisPurposeDropdown.clickCover:Click() end
    local choice = assert(options[purpose], "Purpose missing from the menu")
    choice:Click()
    H.settle()
    noComparisons(purpose)
    return line()
end
local threat = selectPurpose("threat")
assert(threat:find("Threat", 1, true) and threat:find(mode == "leveling" and "Strength" or "Expertise", 1, true))
selectPurpose("__clear")
local survival = selectPurpose("survival")
assert(survival:find("Survivability", 1, true) and survival:find(mode == "leveling" and "Armor" or "440", 1, true))
assert(survival ~= threat and not survival:find("Spell Power", 1, true))
assert(#H.errors == 0, table.concat(H.errors, "\n"))
print("Plan 28 " .. mode .. " priority cold open and purpose changes: 0 requests, 0 jobs, 0 scores, 0 writes")
