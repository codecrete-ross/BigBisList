-- Exercise the packaged inventory event path when a carried roll loses and regains its exact link.
local runtime, build = assert(arg[1]), assert(arg[2])
local H = dofile("tests/lua_ui_harness.lua")
local worn = dofile("tests/fixtures/forever_ret59_gear.lua").equipment
local item = 10090
local bear = "item:10090::::::::50:1486::1:1:12722:1:28:5253:::::"
local gorilla = "item:10090::::::::50:1486::1:1:12723:1:28:5253:::::"
local bearKey, gorillaKey = "10090:0:0:0:1:12722", "10090:0:0:0:1:12723"
local plain = "item:10090"
local link = bear

GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
GetInventoryItemID = function(_, slot) return worn[slot] and worn[slot].id end
GetInventoryItemLink = function(_, slot) return worn[slot] and worn[slot].link end
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end,
    GetContainerItemID = function(bag, slot) if bag == 0 and slot == 1 then return item end end,
    GetContainerItemLink = function(bag, slot) if bag == 0 and slot == 1 then return link end end,
    GetContainerItemInfo = function(bag, slot)
        if bag == 0 and slot == 1 then return {itemID = item, hyperlink = link, stackCount = 1} end
    end,
}

local ui = H.loadForeverPackage(runtime)
local addon = BigBiSList
local rating = addon.ForeverGearRating
H.usePaladinReferenceTalents("Retribution")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
ui:GetFilters("By Slot").slots = {Head = true}
H.fireEvent("PLAYER_LOGIN")
H.fireEvent("PLAYER_ENTERING_WORLD", false, true)
SlashCmdList.BIGBISLIST("")
H.settle()

local left, right = rating:GetPublishedFacts(bearKey), rating:GetPublishedFacts(gorillaKey)
assert(left.name == "Gothic Plate Helmet of the Bear" and left.stats.stamina == 13)
assert(right.name == "Gothic Plate Helmet of the Gorilla" and right.stats.intellect == 13)

local function snapshot(expectedLink, expectedKey)
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    local owned = assert(ui.currentOwned)
    assert(owned[item] == "bag" and owned.carriedSlots[0][1].item_link == expectedLink, "The known carried copy changed identity")
    assert(not owned.variants[tostring(item)], "An unresolved roll became an owned exact variant")
    if expectedKey then
        assert(owned.variants[expectedKey] == "bag" and not owned.variantUnknownItems[item],
            "The matching bag event failed to confirm the carried roll")
    else
        assert(owned.variantUnknownItems[item], "A base item link falsely settled a carried roll")
    end
    for _, key in ipairs({bearKey, gorillaKey}) do
        assert(key == expectedKey or not owned.variants[key], "The previous roll remained owned")
    end
    assert(ui.stickyColumnHeader:IsVisible() and ui.tabButtons["By Slot"].selected, "The inventory event displaced the gear list")
    print("snapshot", expectedLink, expectedKey or "unresolved", owned[item])
end

local function update(nextLink, nextVariant)
    link = nextLink
    H.fireEvent("BAG_UPDATE", 0)
    H.fireEvent("BAG_UPDATE_DELAYED")
    H.settle()
    snapshot(nextLink, nextVariant)
end

snapshot(bear, bearKey)
update(plain)
link = gorilla
for _ = 1, 3 do H.now = H.now + 1 / 60; H.tick() end
snapshot(plain)
update(gorilla, gorillaKey)
update(gorilla, gorillaKey)
print("passed", "carried exact variant recovery", build)
