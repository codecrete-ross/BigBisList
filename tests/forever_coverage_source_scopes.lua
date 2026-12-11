-- Check the outer requirement fields of the packaged Forever item and use records.
dofile(assert(arg[1]))
local data = assert(BigBiSListData)
assert(data.format == 2)

local function fieldPosition(schema, field)
    for index, name in ipairs(assert(data.schemas[schema])) do
        if name == field then return index end
    end
    error("The reviewed compact schema lost " .. field)
end

local scopePosition = fieldPosition("requirement", "scope")
if arg[2] == "alternate-scope" then
    local requirement = {}
    requirement[scopePosition] = "source_access"
    data.items[1][fieldPosition("item", "requirements")] = {requirement}
end

local function inspect(records, schema)
    local field = fieldPosition(schema, "requirements")
    local count, requirementCount = 0, 0
    for _, record in pairs(records) do
        count = count + 1
        for _, rule in ipairs(record[field] or {}) do
            local scope = rule[scopePosition]
            assert(not scope or scope == "" or scope == "equip_or_use", "Unreviewed outer source requirement")
            requirementCount = requirementCount + 1
        end
    end
    print(schema, count, requirementCount)
end

inspect(assert(data.items), "item")
inspect(assert(data.item_fallbacks), "item_fallback")
inspect(assert(data.uses), "use")
inspect(assert(data.leveling_gear), "leveling_gear")
inspect(assert(data.leveling_recommendations), "leveling_recommendation")

local indexes = assert(data.runtime_indexes)
assert(indexes.item_records == data.items and indexes.fallback_records == data.item_fallbacks)
assert(indexes.use_records == data.uses and indexes.leveling_records == data.leveling_recommendations)
local columns = assert(indexes.recommendation_columns)
local itemId = assert(columns.item_id)
assert(columns.requirements == nil, "Unreviewed columnar source requirement")
assert(itemId[1] > 0 and #itemId[2] % itemId[1] == 0)
print("columnar", #itemId[2] / itemId[1])
