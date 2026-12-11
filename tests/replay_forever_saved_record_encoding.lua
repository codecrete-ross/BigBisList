-- Use the package's own writers once per case. Change one input boundary
-- before reading the record, with an independently asserted outcome.
local runtime, build = assert(arg[1]), assert(arg[2])
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "1.60.1", build, nil, 16001 end
UnitClass = function() return "Paladin", "PALADIN" end
UnitClassBase = function() return "PALADIN" end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 60 end
local ui = H.loadForeverPackage(runtime)
local addon = BigBiSList
local rating = addon.ForeverGearRating
H.usePaladinReferenceTalents("Protection")
H.fireEvent("ADDON_LOADED", "BigBiSList")
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Protection", "PR", "By Slot")
local owned = ui:GetOwnedSnapshot()
local function current() return true end
local function inputs()
    return {progression = ui:GetProgressionCacheKey(), quests = {}, recipes = {}, standings = {}, native = {}, observed = {}}
end
local ref = "\001"
local band = 22334
local trueName = "Band of Mending"
local results, failures = {}, {}
local function trial(name, test)
    local ok, err = pcall(test, name)
    results[#results + 1] = name
    if not ok then failures[#failures + 1] = name end
    print("case", name, ok and "passed" or tostring(err))
end

local function page(name, compact)
    local item = {item_id = band, name = trueName, ready = true}
    local value = {rows = {item}, actions = {}, complete = true, owned = owned}
    if compact ~= false then value.workspaceKey = "endgame/By Slot" end
    return assert(rating:SavePreparedPage(owned, name, value, inputs(), current))
end
local function replaceRootNode(record, text)
    record.nodes[assert(tonumber(record.root:sub(2)))] = text
end
local function readPage(name, options)
    return rating:GetSavedPreparedPage(owned, name, function() end, options)
end
local function evicted(name)
    assert(not addon:GetCharacterDB().guideComparisons.views[name], "The damaged page is still eligible")
end

trial("compact-valid", function(name)
    page(name)
    local restored = assert(readPage(name))
    local row = assert(restored.rows[1])
    assert(row.item_id == band and row.name == trueName and restored.complete)
    assert(rating:HydrateSavedRow(row).ready and restored.hasActions == false)
end)
trial("legacy-valid", function(name)
    page(name, false)
    local restored = assert(readPage(name))
    assert(restored.rows[1].item_id == band and restored.rows[1].name == trueName and restored.complete and restored.owned == owned)
end)

local damagedNodes = {
    {"unknown-node-tag", "x"},
    {"missing-separator", "tn1"},
    {"negative-infinity-token", "tn-1e999;f"},
    {"positive-infinity-token", "tn1e999;f"},
    {"malformed-number", "tnbad;f"},
    {"wrong-string-id", "ts0;f"},
    {"invalid-reference", "tn1;rinvalid;"},
    {"missing-reference-node", "tn1;r999999;"},
    {"duplicate-field", "tn1;tn1;f"},
    {"unknown-field-tag", "tn1;u3;"},
    {"incomplete-pair", "tn1;"},
    {"missing-table-data", {"table", false}},
    {"unsupported-field-type", {"table", { value = {} }}},
    {"unsupported-key-type", {"table", {[{}] = false}}},
    {"zero-reference", {"table", { value = ref .. "0" }}},
    {"fractional-reference", {"table", { value = ref .. "1.5" }}},
    {"negative-reference", {"table", { value = ref .. "-1" }}},
}
for _, mutation in ipairs(damagedNodes) do
    trial(mutation[1], function(name)
        local record = page(name)
        replaceRootNode(record, mutation[2])
        assert(readPage(name) == nil, "Invalid page data reached its caller")
        evicted(name)
    end)
end

trial("count-mismatch", function(name)
    local record = page(name)
    record.nodeCount = record.nodeCount + 1
    assert(not readPage(name))
    evicted(name)
end)
trial("wrong-viewport-dependencies", function(name)
    local record = page(name)
    record.viewportInputs = {observed = false}
    assert(not readPage(name))
    evicted(name)
end)
trial("deferred-damaged-row", function(name)
    local record = page(name)
    local index, rowViewport = next(record.viewport)
    assert(rowViewport.item_id == band and rowViewport.name == trueName)
    record.nodes[index] = "rs0;"
    local events = {}
    local restored = assert(readPage(name, {current = current, damagedRow = function(row) events[#events + 1] = row end}))
    local row = restored.rows[1]
    assert(row.item_id == band and row.name == trueName and #events == 0, "A damaged offscreen body spoiled the valid projection")
    assert(rating:GetSavedPhasePresentation(row).name == trueName)
    assert(not rating:HydrateSavedRow(row, function() end), "A damaged hydrated row was accepted")
    assert(#events == 1 and events[1] == row, "The precise damaged row was not reported")
    evicted(name)
end)

local function routePage(name)
    local data = {item_id = band, name = trueName, ready = true, access_options = {{zone = "route probe"}}}
    local value = {rows = {data}, actions = {}, complete = true, owned = owned, workspaceKey = "endgame/By Slot"}
    return assert(rating:SavePreparedPage(owned, name, value, inputs(), current))
end

trial("saved-route-facts", function(name)
    routePage(name)
    local row = assert(readPage(name)).rows[1]
    local facts, valid = rating:ReadSavedRouteFacts(row, function() end)
    assert(facts and facts.item_id == band and facts.access_options[1].zone == "route probe")
    assert(facts.ready and valid() and not rawget(row, "ready"), "Selective route reads hydrated the base row")
    assert(rating:HydrateSavedRow(row).ready)
end)

trial("damaged-saved-route-facts", function(name)
    local record = routePage(name)
    local badString
    for index, value in ipairs(record.strings) do
        if value == "route probe" then badString = index; break end
    end
    assert(badString, "The compact case lost its route marker")
    record.strings[badString] = false
    local events = {}
    local restored = assert(readPage(name, {current = current, damagedRow = function(row) events[#events + 1] = row end}))
    local row = restored.rows[1]
    assert(rating:ReadSavedRouteFacts(row, function() end) == false, "A damaged route remained eligible for fallback")
    assert(rating:ReadSavedRouteFacts(row, function() end) == false and not rating:HydrateSavedRow(row),
        "A damaged row became eligible on a repeated read")
    assert(#events == 1 and events[1] == row, "A damaged route did not invalidate its saved row")
    evicted(name)
end)

local adviceScope = "advice/encoded-case"
local function advice(name)
    local content = {tooltip = {{method = "AddDoubleLine", values = {"Left", "Right", 0.1, 0.2, 0.3, 0.4, 0.5, 0.6},
        style = {align = "left", enabled = false}}}, mark = false}
    assert(rating:SaveAdvice(owned, adviceScope, name, content, inputs(), current))
    local nodeRecord = assert(addon:GetCharacterDB().guideComparisons.comparisons[adviceScope][name])
    local result, node
    for index, part in ipairs(nodeRecord.nodes) do
        if type(part) == "table" and part[1] == "line" then
            assert(not result)
            result, node = index, part
        end
    end
    return assert(node)
end
local function readAdvice(name)
    return rating:ReadAdvice(owned, adviceScope, name, current, function() end)
end
trial("valid-line-style", function(name)
    advice(name)
    local restored = assert(readAdvice(name))
    local line = restored.tooltip[1]
    assert(restored.mark == false and line.method == "AddDoubleLine" and line.values[2] == "Right"
        and line.style.align == "left" and line.style.enabled == false)
end)
local lineCases = {
    {"invalid-method", function(line) line[2] = "Unknown" end},
    {"named-line-argument", function(line) line.bad = true end},
    {"underflow-line-argument", function(line) line[0] = true end},
    {"overflow-line-argument", function(line) line[20] = true end},
    {"fractional-line-argument", function(line) line[6.5] = true end},
}
for _, mutation in ipairs(lineCases) do
    trial(mutation[1], function(name)
        mutation[2](advice(name))
        assert(readAdvice(name) == nil, "An invalid encoded tooltip line reached a caller")
    end)
end
assert(#H.errors == 0, table.concat(H.errors, "\n"))
print("complete", #results - #failures, #results, build)
assert(#failures == 0, table.concat(failures, ","))
