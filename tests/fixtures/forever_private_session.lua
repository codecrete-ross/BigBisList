-- Read the trusted private SavedVariables pair and a time-matched Syndicator
-- inventory. Keep the inputs and any generated copies outside Git.
local read = dofile("tests/forever_saved_literals.lua")
local function saved(variable, path)
    local values = read(assert(path, "Missing " .. variable .. " input"))
    return assert(values[variable])
end

return function(characterPath, accountPath, inventoryPath, native)
    local character = assert(saved("BigBiSListCharDB", characterPath).forever)
    local account = saved("BigBiSListDB", accountPath)
    local inventory
    for _, realm in pairs(saved("SYNDICATOR_DATA", inventoryPath)) do
        for _, row in pairs(type(realm) == "table" and realm or {}) do
            local details = type(row) == "table" and row.details
            if details and details.className == "PALADIN" and details.faction == "Alliance"
                and details.race == "Human" and row.bags and row.equipped then
                assert(not inventory, "The capture contains more than one matching character")
                inventory = row
            end
        end
    end
    assert(inventory, "No matching character inventory in the capture")
    local equipment, bags = {}, {}
    local function item(row)
        if row and row.itemID and row.itemLink then return {id = row.itemID, link = row.itemLink} end
    end
    for slot, row in pairs(inventory.equipped) do equipment[slot - 1] = item(row) end
    for bag, slots in ipairs(inventory.bags) do
        if bag <= 6 then
            bags[bag - 1] = {}
            for slot, row in ipairs(slots) do bags[bag - 1][slot] = item(row) end
        end
    end
    local spec = character.selection.spec
    local rankWitness
    for key in pairs(character.guideComparisons.views) do
        local ranks = key:match("Paladin/" .. spec .. "/60/([%d,]+)")
        if ranks then
            assert(not rankWitness or rankWitness == ranks, "The saved views contain different active talents")
            rankWitness = ranks
        end
    end
    return {character = character, account = account, equipment = equipment, bags = bags,
        bank = character.bankCache.links, native = native, playerSpec = spec, talentRanks = rankWitness,
        guid = assert(character.guideComparisons.generation:match("Player%-%d+%-%x+"), "Missing saved player identity")}
end
