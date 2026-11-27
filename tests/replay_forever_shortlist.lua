-- Compare the packed Pre-Raid pages to the scorer and audit the actual UI shortlist.
assert(_VERSION == "Lua 5.1")
local H = dofile("tests/lua_ui_harness.lua")
GetBuildInfo = function() return "Forever", "71139" end
H.load("forever", true)
local addon, rating, data = BigBiSList, BigBiSList.ForeverGearRating, BigBiSListData
local specs = {}
for key in pairs(data.stat_rank.profiles) do specs[#specs + 1] = key end
table.sort(specs)
assert(#specs == 28)

local function context(class, spec, race, faction)
    return assert(rating:GetGuideContext(class, spec, "PR", 60, race, faction))
end

local function checkOrder(class, spec, first, second, slot, race, faction)
    local function fill(a, b)
        rating.guideContexts = {}
        local base = context(class, spec, race, faction)
        -- The base may already have scored this slot or decoded its own index.
        local basePage = assert(rating:GetPackedGuide(base)[slot])
        rating:PackedLevelEntries(base, slot, 60, function(entry)
            if not base.referenceScores and not entry.item.has_random_stats then
                assert(rating:GetUnfilteredReferenceEntry(base, entry.item, slot).score)
            end
        end)
        assert(base.referenceScores, "fixture must populate the base score cache before derivation")
        local ranks = {}
        local caches = {[base.referenceScores] = true}
        for _, id in ipairs({a, b}) do
            local selected = assert(rating:ForPurpose(base, id))
            assert(selected.purpose.id == id and selected.key ~= base.key)
            local page = assert(rating:GetPackedGuide(selected)[slot])
            assert(not page.core and page ~= basePage, "missing purpose ranking page: " .. id)
            local points = {}
            rating:PackedLevelEntries(selected, slot, 60, function(entry)
                local measured = rating:GetUnfilteredReferenceEntry(selected, entry.item, slot)
                assert(math.abs(entry.score - measured.score) <= 0.000051, entry.item.name .. "/" .. id)
                points[entry.item.key] = entry.rank
            end)
            assert(selected.referenceScores and not caches[selected.referenceScores], "selected purpose reused another score cache")
            caches[selected.referenceScores] = true
            ranks[id] = points
        end
        return ranks
    end
    local forward, reverse = fill(first, second), fill(second, first)
    local distinct = false
    for key, rank in pairs(forward[first]) do
        assert(reverse[first][key] == rank and forward[second][key] == reverse[second][key], "cache fill order changed rank")
        distinct = distinct or rank ~= forward[second][key]
    end
    assert(distinct, class .. "/" .. spec .. " rankings never changed with purpose")
end

checkOrder("Paladin", "Protection", "survival", "threat", "Head", "Human", "Alliance")
checkOrder("Priest", "Holy", "sustained", "throughput", "Head", "Human", "Alliance")

local audited, empty, total = 0, 0, 0
for _, key in ipairs(specs) do
    local class, spec = key:match("^(.-)/(.+)$")
    local profile = data.stat_rank.profiles[key]
    local ids = {rating:GetEndgamePurpose(class, spec)}
    local expected = profile.role == "tank" and "survival" or profile.role == "healer" and "sustained" or "damage"
    assert(ids[1] == expected and rating:GetEndgamePurpose(class, spec, "unknown") == expected)
    ids[2] = profile.role == "tank" and "threat" or profile.role == "healer" and "throughput" or nil
    for _, persona in ipairs(data.leveling_availability_rules.races) do
        local legal
        for _, supported in ipairs(persona.classes) do if class == supported then legal = true end end
        if legal then
            for _, id in ipairs(ids) do
                local filters = {purpose = id, shortlist = true, race = persona.name, faction = persona.faction, class = class}
                local groups = addon:GetPhaseRows(class, spec, "PR", filters)
                local counts, gaps = {}, {}
                for _, group in ipairs(groups) do
                    counts[group.slot] = #group.items
                    local seen = {}
                    for index, row in ipairs(group.items) do
                        assert(row.slotRank <= index and row.stat_rank.tier.quality >= 1 and not seen[row.stat_identity])
                        local prev, nextRow = group.items[index - 1], group.items[index + 1]
                        if prev and prev.slotRank == row.slotRank or nextRow and nextRow.slotRank == row.slotRank then
                            assert(row.slotRankTie == (row.phase_reference_only and "Est. tie " or "Tied "), "unmarked tie")
                        else
                            assert(not row.slotRankTie and row.slotRank == index, "unfiltered slot position drifted")
                        end
                        seen[row.stat_identity] = true
                        local _, label = rating:GetEndgamePurpose(class, spec, id)
                        assert(row.purposeLabel == label)
                    end
                end
                if class == "Paladin" and spec == "Retribution" and persona.name == "Human" then
                    local exact
                    for _, group in ipairs(groups) do
                        if group.slot == "Head" then
                            for _, row in ipairs(group.items) do if row.item_id == 22267 then exact = row end end
                        end
                    end
                    assert(exact, "Spellweaver's Turban missing from legal Damage shortlist")
                    filters.search, filters.slots = exact.name, {Head = true}
                    local scan, rank = rating.GetBrowsePlacements, rating.GetGuideEntry
                    rating.GetBrowsePlacements = function() error("cached search rescanned the candidate pool") end
                    rating.GetGuideEntry = function() error("cached search reranked an item") end
                    local match = assert(addon:GetPhaseRows(class, spec, "PR", filters)[1]).items[1]
                    rating.GetBrowsePlacements, rating.GetGuideEntry = scan, rank
                    assert(match.stat_identity == exact.stat_identity and match.slotRank == exact.slotRank,
                        "filtered result lost its default Guide rank")
                end
                for _, slot in ipairs(profile.pre_raid.slots) do
                    total = total + 1
                    if not counts[slot] then gaps[#gaps + 1] = slot; empty = empty + 1 end
                end
                if #gaps > 0 then print("gap", key, persona.name .. "/" .. persona.faction, id, table.concat(gaps, ", ")) end
                audited = audited + 1
            end
        end
    end
    print("checked", key)
    io.flush()
    collectgarbage("collect")
end
print("Shortlists", #specs, "specializations", audited, "race/purpose contexts", total, "legal slots", empty, "empty")
assert(#H.errors == 0, table.concat(H.errors, "\n"))
