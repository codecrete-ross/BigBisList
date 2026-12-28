-- Fixed level-56 Human Protection search. The 52729d5a comparison cohort
-- includes every exact roll that outranked Shieldplate Sabatons before the
-- Armor recovery. These are leveling scores, independent of guide edits.
local scores = {
    ["272718"]=92.03, ["274226"]=92.03, ["20710"]=89.21,
    ["273365"]=85.68, ["274258"]=85.68, ["250563"]=82.73,
    ["20711"]=81.86, ["16725"]=79.71, ["13070"]=78.41,
    ["250565"]=77.78, ["250562"]=76.93, ["250548"]=73.55,
    ["10376:0:0:0:1:12755"]=75.46, ["20662:0:0:0:1:12755"]=75.46,
    ["10376:0:0:0:1:12754"]=75.31, ["20662:0:0:0:1:12754"]=75.31,
    ["10376:0:0:0:1:12753"]=72.76, ["20662:0:0:0:1:12753"]=72.76,
    ["14932:0:0:0:1:12755"]=72.42, ["14932:0:0:0:1:12754"]=72.27,
}
-- Independent arithmetic from the reviewed armor observations and stat
-- lines. Human Spirit includes the racial modifier. No production scorer.
local armor, sta, str, agi, int, spirit, defense, mp5, spell =
    .08, 2, .8, .65, .55, .1 * 1.1, 1.25, 1.6, 1.1
scores["12021"] = 390*armor + 15*sta + 12*str + 9*spirit
scores["13259"] = 438*armor + 19*sta + 10*agi + 10*str
scores["14621"] = 438*armor + 11*sta + 10*defense + 14*int
scores["22270"] = 397*armor + 10*sta + 11*str + 7*spell + 10*int + 3*defense
scores["226974"] = 470*armor + 13*sta + 12*str + 12*int + 4*mp5 + 13*spell
scores["226983"] = 470*armor + 11*sta + 13*int + 2*mp5 + 7*spell + 20*spirit
scores["226991"] = 470*armor + 26*sta + 8*spell + 12*int + 3*defense

local target = scores["12021"]
local rank = 1
for _,score in pairs(scores) do if score > target then rank = rank + 1 end end
local function verify(rating)
    local context = rating:GetGuideContext("Paladin","Protection","LEVELING",56,"Human","Alliance")
    local seen = {}
    rating:PackedLevelEntries(context, "Feet", 56, function(entry)
        if entry.score and entry.score >= target - 1e-8 then
            local key = tostring(entry.item and entry.item.key or entry.key)
            assert(not seen[key] and scores[key] and math.abs(entry.score - scores[key]) < 1e-8,
                "Unexpected level-56 boot or score for "..key)
            seen[key] = true
        end
    end)
    for key in pairs(scores) do assert(seen[key], "Missing level-56 boot "..key) end
end
return { score=target, rank=rank, verify=verify }
