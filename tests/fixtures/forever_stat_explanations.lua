local H = dofile("tests/lua_ui_harness.lua")
local capture = dofile("tests/fixtures/forever_level56_gear.lua")
local viceLink = capture.bags[0][16].link
local viceFacts = capture.native["9640:0:0:1:1:13021:1:28:5255"]
local class, classToken, spec, race, raceId, faction = "Paladin", "PALADIN", "Retribution", "Human", 1, "Alliance"
local level, worn = 56, {}
GetBuildInfo = function() return "1.60.1", "71139", nil, 16001 end
UnitClass = function() return class, classToken end
UnitClassBase = function() return classToken end
UnitRace = function() return race, race, raceId end
UnitFactionGroup = function() return faction end
UnitLevel = function() return level end
GetInventoryItemID = function(_, slot) return worn[slot] and worn[slot].item_id end
GetInventoryItemLink = function(_, slot) return worn[slot] and worn[slot].item_link end

H.load("forever", false)
local addon = BigBiSList
local rating, scoring, widgets = addon.ForeverGearRating, addon.ForeverScoring, addon.Widgets
function addon:DetectPlayerSpec() return spec end

local locations = {Hands="INVTYPE_HAND", Feet="INVTYPE_FEET", ["Two Hand"]="INVTYPE_2HWEAPON",
    ["Main Hand"]="INVTYPE_WEAPONMAINHAND", ["Off Hand"]="INVTYPE_SHIELD",
    Back="INVTYPE_CLOAK", Head="INVTYPE_HEAD", Ring="INVTYPE_FINGER", Wrist="INVTYPE_WRIST"}
local armor = {Cloth=1, Leather=2, Mail=3, Plate=4, Shield=6}
local apiStats = {strength="ITEM_MOD_STRENGTH_SHORT", agility="ITEM_MOD_AGILITY_SHORT", stamina="ITEM_MOD_STAMINA_SHORT",
    intellect="ITEM_MOD_INTELLECT_SHORT", attack_power="ITEM_MOD_ATTACK_POWER_SHORT", armor="RESISTANCE0_NAME",
    spell_power="ITEM_MOD_SPELL_POWER_SHORT", spell_damage="ITEM_MOD_SPELL_DAMAGE_DONE_SHORT",
    crit_percent="ITEM_MOD_CRIT_RATING_SHORT", hit_percent="ITEM_MOD_HIT_RATING_SHORT",
    block_value="ITEM_MOD_BLOCK_VALUE_SHORT"}
local function facts(link)
    local id = tonumber(link) or tonumber(tostring(link):match("item:(%d+)"))
    local key = type(link) == "string" and rating:NormalizeLink(id, link) or tostring(id)
    if id == 9640 and tostring(link):find("13021", 1, true) then return viceFacts, id end
    return capture.native[key] or rating:GetPublishedFacts(key) or rating:GetPublishedFacts(tostring(id)), id
end
C_Item = {}
function C_Item.GetItemInfo(link)
    local item = facts(link)
    local name = link == viceLink and "Vice Grips of Strength" or item.name
    return name, link, 3, 60, item.level, item.weapon_subtype and "Weapon" or "Armor",
        item.armor_type or item.weapon_subtype, 1, locations[item.slot]
end
function C_Item.GetItemInfoInstant(link)
    local item, id = facts(link)
    return id, item.weapon_subtype and "Weapon" or "Armor", item.weapon_subtype or item.armor_type,
        locations[item.slot], nil, item.weapon_subtype and 2 or 4, item.weapon_subtype and 7 or armor[item.armor_type] or 0
end
function C_Item.GetItemStats(link)
    local item, stats = facts(link), {}
    for stat, amount in pairs(item.stats) do
        if apiStats[stat] then stats[apiStats[stat]] = amount * (stat == "crit_percent" and 14 or stat == "hit_percent" and 10 or 1) end
    end
    return stats
end
C_TooltipInfo = {GetHyperlink=function(link)
    local item, lines = facts(link), {}
    local stats = item.stats
    if stats.crit_percent then lines[#lines + 1] = {leftText="Equip: Improves your chance to get a critical strike by " .. stats.crit_percent .. "%."} end
    if stats.hit_percent then lines[#lines + 1] = {leftText="Equip: Improves your chance to hit by " .. stats.hit_percent .. "%."} end
    if stats.dps then
        lines[#lines + 1] = {leftText="Speed " .. stats.weapon_speed}
        lines[#lines + 1] = {leftText=stats.weapon_min_damage .. " - " .. stats.weapon_max_damage .. " Damage"}
    end
    return {lines=lines}
end}
GetItemInfo, GetItemInfoInstant, GetItemStats = C_Item.GetItemInfo, C_Item.GetItemInfoInstant, C_Item.GetItemStats

local function check(actual, expected, label)
    assert(actual and math.abs(actual - expected) < .00001,
        label .. ": expected " .. expected .. ", observed " .. tostring(actual))
end
local function contains(text, expected)
    assert(text:find(expected, 1, true), expected .. " missing from " .. text)
end
local function compare(offer, link, reference, name, slot, position, setup, capped, checkHeld)
    local phase = level == 60 and "PR" or "LEVELING"
    addon:SetContentMode(level == 60 and "endgame" or "leveling")
    addon:SetSelection(class, spec, phase, level == 60 and "By Slot" or "Gear Guide")
    addon:SetSelectedLevelingLevel(level, false)
    addon:RefreshTooltipPlayerContext()
    if setup == "verified" then H.usePaladinReferenceTalents(spec)
    elseif setup == "default" then C_ClassTalents, C_Traits = nil, nil end
    scoring:Invalidate()

    local equipped = {}
    worn = {}
    local function equip(key, index, id, itemLink)
        local item = {item_id=id, item_link=itemLink or "item:" .. id}
        equipped[key], worn[index] = item, item
    end
    equip(slot, position, reference)
    if class == "Paladin" then equip("MainHand", 16, 15251, capture.bank[13]) end
    if capped then
        equip("Head", 1, 12640)
        equip("Finger0", 11, 17713)
    end
    local snapshot = {equippedSlots=equipped}
    if checkHeld then snapshot.gearCopies = {{item_id=offer, item_link=link, sourceId="0:1", state="bag"}} end
    local context = assert(rating:GetContext(class, spec, phase, level, snapshot))
    local item = assert(rating:GetTooltipItem(offer, link))
    local swap = assert(rating:CompareTooltipItem(context, item, true, nil, true, {physical=slot, live=true, breakdown=true}))
    local purpose = assert(swap.purposes[1])
    assert(purpose.baseline[1].name == name and purpose.baseline[1].facts.id == reference)
    local result = purpose.result
    assert(result.basis == (setup == "default" and "reference" or "active"))
    if checkHeld then
        local copy = assert(context.storageCopies["0:1"])
        local held = rating:CompareTooltipItem(context, item, false, nil, false, {ownedCopy=copy, skipPlacement=true})
        local membership = assert(held.purposes[1].result)
        local action = membership.equipSwap or membership.equippedComparison or membership
        check(action.delta, result.delta, "Exact held copy and worn comparison")
        assert(action.replacements[1].facts.id == reference)
        contains(table.concat(widgets:SwapExplanationLines(held, true, true), "\n"), name)
    end
    local logicalSlot = slot == "Finger0" and "Ring" or slot
    local guide = assert(rating:GetGuideSwap(context, item.facts, slot, logicalSlot, link))
    check(guide.delta, result.delta, "Guide and tooltip agreement")
    assert(guide.attackUncertainty == result.attackUncertainty, "Guide and tooltip confidence differ")
    if level == 60 then
        local comparison = addon:CompareRecommendationItems(offer, reference, class, spec, phase, logicalSlot,
            {ownedSnapshot=snapshot, slotKey=slot, item_link=equipped[slot].item_link}, {item_link=link})
        check(comparison.score_delta, result.delta, "Compare Slot and tooltip agreement")
    end
    local evidence = assert(rating:GetSwapExplanation(result))
    local guideEvidence = assert(rating:GetSwapExplanation(guide))
    assert(table.concat(guideEvidence.caps, "\n") == table.concat(evidence.caps, "\n"), "Guide and tooltip caps differ")
    local guideDerived = {}
    for _, row in ipairs(guideEvidence.derived) do guideDerived[row.source .. "/" .. row.target] = row end
    assert(#guideEvidence.derived == #evidence.derived, "Guide and tooltip derivations differ")
    for _, row in ipairs(evidence.derived) do
        local other = assert(guideDerived[row.source .. "/" .. row.target])
        check(other.amount, row.amount, "Guide and tooltip derived amounts")
        check(other.points, row.points, "Guide and tooltip derived points")
    end
    local lines = table.concat(widgets:SwapExplanationLines(swap, true, true), "\n")
    for _, target in ipairs({"Spell Damage", "Attack Power", "percentage points Crit"}) do
        assert(not lines:find("\n0 " .. target, 1, true), lines)
    end
    local total = 0
    for stat, points in pairs(evidence.points) do
        check(guideEvidence.points[stat], points, "Guide and tooltip " .. stat .. " points")
        total = total + points
    end
    check(total, result.delta, "Contribution sum")
    return result, evidence, lines
end

for _, lv in ipairs({56, 59, 60}) do
    level = lv
    for _, setup in ipairs({"default", "verified"}) do
        local gloves, evidence = compare(9640, viceLink, 13162, "Reiver Claws", "Hands", 10, setup)
        if lv == 60 then
            check(gloves.delta, -2.614449, "Pre-Raid glove verdict")
            assert(gloves.attackUncertainty ~= "Leveling stat weights uncertain")
        elseif setup == "verified" then
            check(gloves.delta, 17.9312, "Leveling glove verdict")
            check(evidence.points.attack_power, 11.872, "Vice AP")
            check(evidence.points.strength, 13.0592, "Vice Strength")
            check(evidence.points.crit_percent, -7, "Reiver Crit")
            assert(gloves.attackUncertainty == "Leveling stat weights uncertain" and not rating:ReliableGain(gloves))
        else
            check(gloves.delta, 15.4, "Default leveling glove verdict")
            assert(gloves.conditional)
        end
        local boots, details, lines = compare(275003, "item:275003", 13259, "Ribsteel Footguards", "Feet", 8, setup)
        if lv == 60 then check(boots.delta, 6.4694488446, "Retain calibrated Pre-Raid Intellect") end
        if lv < 60 then
            local rates = lv == 56 and {.0181, .0544} or {.0170, .0518}
            local int = setup == "verified" and 16.5 or 15
            local spellCrit = int * rates[1]
            local spellDamage = setup == "verified" and 6.8211 or 0
            check(boots.delta, spellDamage + spellCrit * .3 * 7 - 10 * rates[2] * .7 * 7, "Damage from derived stats")
            local derived = {}
            for _, row in ipairs(details.derived) do derived[row.target] = row end
            check(derived.spell_crit_percent.amount, spellCrit, "Spell Crit from Intellect")
            if setup == "verified" then
                check(derived.spell_damage.amount, 9.9, "Champion of the Light")
                check(derived.spell_damage.points, 6.8211, "Two-handed spell damage valuation")
                contains(lines, "+15 Intellect gives +9.9 Spell Damage (+6.8 points)")
                assert(boots.conditional and not rating:ReliableGain(boots))
            end
        end
    end
end

for _, lv in ipairs({56, 59}) do
    level = lv
    for _, setup in ipairs({"default", "verified"}) do
        for _, hitGear in ipairs({false, true}) do
            local result, evidence, lines = compare(276737, "item:276737", 12465, "Nightfall Drape", "Back", 15, setup, hitGear)
            local capped = hitGear and setup == "verified"
            check(evidence.points.hit_percent, capped and 0 or 5, "Credited leveling Hit")
            contains(lines, capped and "+0.5 percentage points Hit (0 points)" or "+0.5 percentage points Hit (+5 points)")
            if capped then
                contains(lines, "Both reach the melee Hit cap")
                contains(lines, "Both reach the spell Hit cap")
                assert(not result.attackUncertainty, "Stacked Hit past the cap cannot reverse the verdict")
            elseif setup == "verified" then
                assert(result.attackUncertainty == "Leveling stat weights uncertain")
            end
        end
    end
end
level = 59
for _, setup in ipairs({"default", "verified"}) do
    local ring, ringStats = compare(12548, "item:12548", 20505, "Chivalrous Signet", "Finger0", 11, setup)
    assert(ringStats.raw.crit_percent == 1 and (ringStats.raw.strength or 0) == 0)
    assert(ringStats.raw.spell_damage == -6 and ring.conditional, "Crit versus spell output needs a qualified verdict")
    local cape, capeStats = compare(11626, "item:11626", 20219, "Tattered Hakkari Cape", "Back", 15, setup, false, true)
    assert(capeStats.raw.strength == -5 and capeStats.raw.agility == 14)
    assert(capeStats.points.strength < 0 and capeStats.points.crit_percent > 0 and cape.conditional)
end
level = 60
for _, setup in ipairs({"default", "verified"}) do
    local _, evidence = compare(276737, "item:276737", 12465, "Nightfall Drape", "Back", 15, setup, true)
    assert(evidence.points.hit_percent > 0 and #evidence.caps == 0, "The raid encounter leaves room beneath both caps")

    -- Nov 28's independent one-minute setups put 9 Spell Power at 6.85 or
    -- 15.56 Strength, straddling the 9 Strength on Bloodlust Cape.
    local rotation, changes = compare(12465, "item:12465", 14801, "Bloodlust Cape", "Back", 15, setup)
    assert(changes.raw.strength == -9 and changes.raw.spell_power == 9)
    assert(rotation.alternativeGain and rotation.attackUncertainty == "Spell damage value varies with rotation")
    assert(not rating:ReliableGain(rotation))
    local rows = widgets:PurposeRows(rotation)
    assert(rows[1].verdict == "Possible upgrade")
end

spec, level = "Protection", 56
for _, setup in ipairs({"default", "verified"}) do
    if setup == "verified" then H.usePaladinReferenceTalents(spec) else C_ClassTalents, C_Traits = nil, nil end
    scoring:Invalidate()
    worn = {}
    local snapshot = {equippedSlots={}, gearCopies={{item_id=276737, item_link=capture.bank[33], sourceId="0:1", state="bag"}}}
    for slot, position in pairs({Back=15, MainHand=16, OffHand=17}) do
        local item = capture.equipment[position]
        worn[position] = {item_id=item.id, item_link=item.link}
        snapshot.equippedSlots[slot] = worn[position]
    end
    local context = assert(rating:GetContext(class, spec, "LEVELING", level, snapshot))
    local offered = assert(context.storageCopies["0:1"])
    local held = assert(rating:CompareTooltipItem(context, offered, false, nil, false,
        {ownedCopy=offered, skipPlacement=true}))
    local observed = {}
    for _, line in ipairs(widgets:PurposeRows(held)) do observed[line.id] = line end
    local survival = assert(observed.survival)
    local threat = assert(observed.threat)
    local action = assert(survival.result.equipSwap or survival.result.equippedComparison)
    check(action.delta, 59 * .08 * (setup == "verified" and 1.1 or 1) - 2, "Tidemistress Armor and Stamina")
    assert(survival.verdict == "Best owned" and survival.uncertain and threat.verdict == "Possible downgrade")
    assert(threat.result.delta < 0 and action.replacements[1].facts.id == 12465)
end

class, classToken, spec, race, raceId, faction = "Shaman", "SHAMAN", "Enhancement", "Orc", 2, "Horde"
level = 42
local model = BigBiSListData.character_scoring
local ranks = scoring:GetPreset(class, spec, "pre_raid").reference_ranks
local nodes, definitions = {}, {}
for entry, trait in pairs(model.traits) do nodes[trait.node_id], definitions[trait.definition_id] = tonumber(entry), trait.spell_id end
C_ClassTalents = {GetActiveConfigID=function() return 1 end}
C_Traits = {
    GetConfigInfo=function() return {treeIDs={1082}} end,
    GetGroupDisplayInfoByTreeID=function() return {{groupID=1, displayName=spec}} end,
    GetGroupCurrencyInfo=function() return {{traitNodeGroupID=1, currencyInfos={{spent=31}}}} end,
    GetDefinitionInfo=function(id) return {spellID=definitions[id]} end,
    GetNodeInfo=function(_, node)
        local entry = assert(nodes[node])
        local rank = ranks[tostring(entry)] or 0
        return {entryIDs={entry}, activeEntry=rank > 0 and {entryID=entry, rank=rank} or nil}
    end,
}
local _, shaman, lines = compare(4796, "item:4796", 2868, "Patterned Bronze Bracers", "Wrist", 9, "shaman")
check(shaman.points.attack_power, 4.4, "Mental Dexterity")
check(shaman.points.spell_damage, .7425, "Mental Quickness")
assert(shaman.points.crit_percent > 0, "Mental Dexterity retains separate Intellect spell crit")
contains(lines, "+5 Intellect gives +5.5 Attack Power (+4.4 points)")
contains(lines, "Spell Damage (+0.7 points)")
local _, defaultShaman = compare(4796, "item:4796", 2868, "Patterned Bronze Bracers", "Wrist", 9, "default")
assert(defaultShaman.points.crit_percent > 0, "Default Enhancement still prices spell crit from Intellect")
check(defaultShaman.points.attack_power or 0, 0, "No default Mental Dexterity")
check(defaultShaman.points.spell_damage or 0, 0, "No default Mental Quickness")
assert(#H.errors == 0, table.concat(H.errors, "\n"))
