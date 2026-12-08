-- Exercise delayed row artwork from the exact archive and normal viewport.
local runtime = assert(arg[1], "Pass the extracted Forever addon directory")
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "1.60.1", "71309", nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
GetInventoryItemID = function(_, slot) if slot == 1 then return 10090 end end
GetInventoryItemLink = function(_, slot)
    if slot == 1 then return "item:10090::::::::50:1486::1:1:12723:1:28:5253:::::" end
end
local ui = H.loadForeverPackage(runtime)
local addon = BigBiSList
addon.DetectPlayerSpec = function() return "Retribution" end
H.fireEvent("ADDON_LOADED", "BigBiSList")
H.fireEvent("PLAYER_LOGIN")
dofile("tests/replay_forever_visible_rows.lua")(H, ui, addon, addon.ForeverGearRating)
assert(#H.errors == 0, table.concat(H.errors, "\n"))
