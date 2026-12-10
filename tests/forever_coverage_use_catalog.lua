dofile(arg[1])
local data = assert(BigBiSListData)
assert(data.format == 2 and data.runtime_indexes.use_records == data.uses)

local function column(name)
    for index, field in ipairs(data.schemas.use) do
        if field == name then return index end
    end
    error("Missing compact use column " .. name)
end

local group, label = column("rank_group"), column("rank_label")
if arg[2] == "alternate-rank" then data.uses[1][group] = "bis" end
local count = 0
for index, row in pairs(data.uses) do
    assert(type(index) == "number" and index >= 1 and index <= #data.uses and index % 1 == 0)
    assert(row[group] == "ranked" and row[label] == "Alt", "Unreviewed compact use rank")
    count = count + 1
end
assert(count > 0 and count == #data.uses)

local function countReferences(value)
    if type(value) == "number" then
        assert(data.uses[value], "Unknown generated compact use index")
        return 1
    end
    assert(type(value) == "table")
    local references = 0
    for _, child in pairs(value) do references = references + countReferences(child) end
    return references
end

local references, phases = 0, 0
for _, phase in pairs(data.runtime_indexes.uses_by_phase) do
    assert(#phase == 4)
    references = references + countReferences(phase)
    phases = phases + 1
end
assert(references > count and phases >= 1)
print("ranked", "Alt", count, references, phases)
