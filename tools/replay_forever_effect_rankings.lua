-- Read exact placements from a staged Forever package.
assert(_VERSION == "Lua 5.1")
local path, cases = assert(arg[1]), assert(loadfile(arg[2]))()
for _, name in ipairs({"DataForever.lua", "PublishedGearForever.lua", "GuideDataForever.lua", "GuideRanksForever.lua",
    "Config.lua", "ForeverScoring.lua", "ForeverGearRating.lua", "DataIndex.lua", "ForeverGuide.lua"}) do
    dofile(path .. "/" .. name)
end
local addon, data = BigBiSList, BigBiSListData
assert(addon.isForever and data.guide_index and data.guide_index.signature == data.runtime_indexes.guide_signature,
    "The staged Forever package requires both matching Guide indexes")
local rating = addon.ForeverGearRating
for _, case in ipairs(cases) do
    local class, spec = case.profile:match("^([^/]+)/(.+)$")
    local level = case.phase == "LEVELING" and case.level or 60
    for _, persona in ipairs(data.leveling_availability_rules.races) do
        for _, allowed in ipairs(persona.classes) do
            if class == allowed then
                local context = assert(rating:GetGuideContext(class, spec, case.phase, level, persona.name, persona.faction))
                local exact = rating:NormalizeLink(case.item, case.link)
                local ranked = rating:GetPackedGuideEntry(context, case.slot, exact)
                local key = ("%d/%s/%s"):format(case.id, persona.faction, persona.name)
                local function value(number) return number and ("%.6f"):format(number) or "" end
                io.write(table.concat({key, ranked and (ranked.status or "ranked") or "unavailable", ranked and ranked.rank or "",
                    ranked and value(ranked.score) or "", ranked and value(ranked.effectPoints) or "",
                    ranked and ranked.conditional and "conditional" or ""}, "\t"), "\n")
                break
            end
        end
    end
end
