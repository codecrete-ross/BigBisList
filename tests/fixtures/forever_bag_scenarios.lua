-- Positions and copy IDs from the sealed recording, including the supplemental
-- chest. Enumerate inventory before asking the addon to classify any of it.
local gear = {
    [0]={[2]=1203,[3]=276737,[5]=11755,[6]=274642,[7]=17711,[9]=16723,[10]=10203,[13]=11987,
        [15]=10804,[17]=20219,[18]=15863,[21]=276739},
    [1]={[2]=11669,[4]=17774,[5]=10165,[6]=276742,[7]=280061,[14]=13259,[16]=16670},
    [2]={[1]=11746,[3]=15789,[8]=16724,[10]=11927,[11]=10131,[12]=12637},
    [3]={[3]=16735,[4]=12465,[13]=7673},
    [4]={[4]=12021,[7]=5956,[11]=2901,[13]=13162},
}

return function(fixture, historical)
    fixture.historical=historical
    fixture.bags[0][21]=fixture.badgeProbe
    fixture.occupied,fixture.candidates={},{}
    for b=0,4 do
        for s,item in pairs(fixture.bags[b]) do
            local source=b..":"..s
            fixture.occupied[source]=item.id
            local expected=gear[b][s]
            if expected then
                assert(item.id==expected,"Changed historical bag identity at "..source)
                fixture.candidates[source]=true
            end
        end
    end
    for b,group in pairs(gear) do
        for s in pairs(group) do assert(fixture.candidates[b..":"..s],"Missing recorded slot") end
    end
    if historical then
        fixture.oldMarks,fixture.expectedBadges=fixture.expectedBadges,{}
    else
        dofile("tests/fixtures/forever_badge_winners.lua")(fixture)
        fixture.bags[0][21]=fixture.badgeProbe
        for b=0,4 do
            for s,item in pairs(fixture.bags[b]) do fixture.occupied[b..":"..s]=item.id end
        end
    end
    function fixture.art(id)
        if id==942017 then return 135873,"163/53/238" end
        if id==942010 or id==942021 then return 135893,"30/255/0" end
        return 135893,"255/128/0"
    end
    function fixture.audit(addon, hosts, expected)
        local warm=assert(addon.AcquisitionHighlights.warm)
        assert(warm.settled,"Unfinished bag workload")
        local count,total,arrows=0,0,0
        for source,id in pairs(fixture.occupied) do
            assert(hosts[source]==id,"No host for occupied slot "..source)
            total=total+1
            local entry=warm.entries[source]
            local disposition="non-gear"
            if fixture.candidates[source] then
                count=count+1
                assert(entry and entry.itemId==id,"Unbound candidate at "..source)
                if id==942018 then
                    assert(entry.unavailable and entry.tooltip and not entry.mark,"Missing Armor must stay unavailable")
                    disposition="Armor needed"
                elseif not entry.ready then
                    error("No decision for "..source)
                elseif expected[source] then
                    assert(entry.mark and entry.mark.personalGain and expected[source]==id,"Missing earned decision at "..source)
                    arrows=arrows+1
                    disposition="personal"
                else
                    assert(not entry.mark,"Unexpected award at "..source)
                    disposition="no verified gain"
                end
            else assert(not entry or not entry.mark,"Non-gear badge at "..source) end
            print("bag-disposition",source,id,disposition)
        end
        assert(total==57 and count==32 and (historical and arrows==0 or not historical and arrows>=15))
        print("bag-workload",historical and "historical" or "constructed",total,count,arrows)
    end
    -- Cost and first-paint observations must be complete before requesting
    -- expanded evidence. This does not run in the timed positive workload.
    function fixture.verifyWinners(addon,empty)
        local player=addon:GetTooltipPlayerContext()
        local rating,owned=addon.ForeverGearRating,addon.UI.currentOwned
        local function context(spec)
            return assert(rating:GetContext("Paladin",spec,player.phase,59,owned))
        end
        local tank,damage=context("Protection"),context("Retribution")
        assert(player.spec=="Protection" and rating:GearReferenceContext(damage,player))
        local verified=0
        for source in pairs(fixture.candidates) do
            local b,s=source:match("^(%d+):(%d+)$")
            local item=fixture.bags[tonumber(b)][tonumber(s)]
            local candidate=assert(rating:GetTooltipItem(item.id,item.link))
            local primary=assert(rating:GetStorageComparison(tank,candidate,source,item.guid))
            local alternate=assert(rating:GetStorageComparison(damage,candidate,source,item.guid))
            -- Survival values Stamina at 2. Hit/Strength changes have zero
            -- survival weight. Both rings and both trinkets beat a 2 Stamina
            -- copy, even when the other winner already fills the second slot.
            local delta,chosen
            if item.id==942017 then
                delta,chosen=(12-2)*1.6,alternate
            elseif fixture.expectedBadges[source] then
                delta,chosen=((source=="1:2" and 10 or 12)-2)*2,primary
            elseif empty and source=="0:10" then
                delta,chosen=20*2+100*1.10*.08,primary -- Toughness 5/5
            elseif empty and source=="0:21" then
                delta,chosen=20*1.10*.6,primary -- Divine Strength 5/5
            end
            if chosen then
                local action=assert(chosen.equipSwap or chosen.equippedComparison)
                assert(chosen.status=="best_owned" and not action.conditional and not action.blocker)
                assert(math.abs(action.delta-delta)<1e-7,"Changed exact gain for "..source)
                local matched=false
                for _,incoming in ipairs(action.incoming or {}) do
                    assert(incoming.state=="bag")
                    if incoming.key==tostring(item.id) and incoming.item_link==item.link then matched=true end
                end
                assert(matched,"Wrong incoming copy at "..source)
                verified=verified+1
            else
                assert(primary.status~="best_owned" and alternate.status~="best_owned","Missed gain at "..source)
            end
        end
        assert(verified==(empty and 17 or 15))
        print("verified-deltas",verified)
    end
    function fixture.verifyHistory(addon)
        local player=addon:GetTooltipPlayerContext()
        local rating,owned=addon.ForeverGearRating,addon.UI.currentOwned
        local function context(spec)
            return assert(rating:GetContext("Paladin",spec,player.phase,59,owned))
        end
        local ret,prot=context("Retribution"),context("Protection")
        assert(player.spec=="Retribution" and not rating:GearReferenceContext(prot,player))
        local unsupported=0
        for source in pairs(fixture.candidates) do
            local id=fixture.occupied[source]
            local b,s=source:match("^(%d+):(%d+)$")
            local item=fixture.bags[tonumber(b)][tonumber(s)]
            local candidate=assert(rating:GetTooltipItem(id,item.link))
            local off=assert(rating:GetStorageComparison(prot,candidate,source))
            assert(not off.delta and off.status~="best_owned")
            if fixture.oldMarks[source] then
                assert(off.status=="preview" and off.referenceMissing=="Protection")
            end
            local result=assert(rating:GetStorageComparison(ret,candidate,source))
            local action=result.equipSwap or result.equippedComparison
            if id==20219 then
                assert(action.conditional and action.attackUncertainty=="Leveling stat weights uncertain")
                assert(math.abs(action.delta-5.77452)<1e-7 and not rating:ReliableGain(action))
            else
                assert(result.status~="best_owned" and not rating:ReliableGain(action))
                if fixture.oldMarks[source] then unsupported=unsupported+1 end
            end
            local why=action and (action.attackUncertainty or action.conditional and "conditional"
                or action.delta and action.delta<=0 and "no gain")
            if not why then
                local slot=candidate.facts.slot
                assert(slot=="Main Hand" or slot=="One Hand" or slot=="Off Hand","Unexplained absence at "..source)
                why="requires two-handed weapon"
            end
            print("bag-evidence",source,id,why,action and action.delta,"no Protection reference")
        end
        assert(unsupported==14)
        print("unverified-protection",unsupported,"conditional-active",20219)
    end
end
