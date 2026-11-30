local H = dofile("tests/lua_ui_harness.lua")
UnitLevel = function() return 60 end
UnitClass = function() return "Hunter", "HUNTER" end
UnitClassBase = function() return "HUNTER" end
UnitRace = function() return "Orc", "Orc", 2 end
UnitFactionGroup = function() return "Horde" end
GetInventoryItemID = function(_, slot) return slot == 18 and 13023 or nil end
GetInventoryItemLink = function(_, slot) return slot == 18 and "item:13023" or nil end
GetBuildInfo = function() return "Forever", "71139" end
local ui = H.load("forever", true)
local addon, rating, widgets = BigBiSList, BigBiSList.ForeverGearRating, BigBiSList.Widgets
addon.DetectPlayerSpec = function() return "Beast mastery" end

local owned = ui:GetOwnedSnapshot()
local context = assert(rating:GetContext("Hunter", "Beast mastery", "PR", 60, owned))
local candidate = assert(rating:GetTooltipItem(19107, "item:19107"))
local result = rating:CompareTooltipItem(context, candidate, false, nil, true, {live = true})
addon:SetEncounterAssumption("targets", "multiple")
local decision = assert(rating:GetPublishedSituations("Hunter", "Beast mastery", "PR", 19107, "item:19107", result))
assert(decision.cue == "multiple-targets", "Documented legal swap lost its situation")
assert(decision == rating:GetPublishedSituations("Hunter", "Beast mastery", "PR", 19107, "item:19107", result))
addon:SetEncounterAssumption("targets", "single")
local single = rating:GetPublishedSituations("Hunter", "Beast mastery", "PR", 19107, "item:19107", result)
assert(not single.cue and single.plausible, "Opposite encounter erased gear value or earned a badge")
local blocked = rating:GetPublishedSituations("Hunter", "Beast mastery", "PR", 19107, "item:19107", {blocker = true})
assert(not blocked.cue, "Illegal swap earned a cue")

for _, expanded in ipairs({false, true}) do
    local tooltip = widgets:TooltipPresentation()
    widgets:AddTooltipSpec(tooltip, "Hunter", "Beast mastery")
    widgets:AddSituationRows(tooltip, decision, expanded)
    assert(tooltip.lines[1].style.icon == 132164)
    assert(tooltip.lines[2].style.icon == 132330 and tooltip.lines[2].values[1]:find("Multiple targets", 1, true))
    assert(not expanded or tooltip.lines[3].values[1]:find("Multi%-Shot"))
end
local count = 0
for _, class in ipairs(BigBiSListData.classes) do
    for _, spec in ipairs(class.specs) do
        local tooltip = widgets:TooltipPresentation()
        widgets:AddTooltipSpec(tooltip, class.name, spec.name)
        assert(tooltip.lines[1].style.icon == spec.icon)
        count = count + 1
    end
end
assert(count == 28)
assert(#H.errors == 0, table.concat(H.errors, "\n"))
print("Legal Bloodseeker evaluation, encounter matching, and 28 spec tooltip icons passed")
