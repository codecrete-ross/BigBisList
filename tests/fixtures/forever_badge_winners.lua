-- A constructed level-59 inventory, disjoint from the historical Ret claims.
-- Keep the same occupied locations. All simulated gear has its own ID.
-- No estimator, native callback or artwork is replaced by a mock verdict.
return function(fixture)
    fixture.playerSpec = "Protection"
    fixture.expectedBadges = {}
    local slots = {"Head","Neck","Shoulder",false,"Chest","Waist","Legs","Feet","Wrist","Hands",
        "Ring","Ring","Trinket","Trinket","Back","Main Hand","Off Hand","Libram"}
    local keys = {"Head","Neck","Shoulder",false,"Chest","Waist","Legs","Feet","Wrist","Hands",
        "Finger0","Finger1","Trinket0","Trinket1","Back","MainHand","OffHand","Ranged"}
    local armor = {Head="Plate", Shoulder="Plate", Chest="Plate", Waist="Plate", Legs="Plate",
        Feet="Plate", Wrist="Plate", Hands="Plate", Back="Cloth", ["Off Hand"]="Shield"}
    local items = {}
    local function copy(id,slot,stamina,strength,hit)
        local stats = {stamina=stamina, strength=strength, hit_percent=hit}
        if armor[slot] then stats.armor=100 end
        if slot=="Off Hand" then stats.block_value=10 end
        local weapon = slot=="Main Hand" or slot=="Two Hand"
        if weapon then
            stats.dps,stats.weapon_speed,stats.weapon_min_damage,stats.weapon_max_damage=20,2,30,50
        end
        items[tostring(id)]={id,"Badge fixture "..id,slot,50,stats,armor[slot],weapon and "Sword" or nil}
        return {id=id,link="item:"..id,guid="Item-Fixture-"..id}
    end
    for i,slot in ipairs(slots) do
        if slot then
            fixture.equipment[i]=copy(941000+i,slot,i==5 and 30 or 2,i==5 and 30 or 2,
                i==5 and 1 or i==1 and 2 or nil)
        end
    end
    local map = {
        [0]={[2]=17,[3]=15,[5]=2,[6]=11,[7]=7,[9]=6,[13]=9,[15]=16,[17]=19},
        [1]={[2]=12,[4]=13,[6]=10}, [2]={[10]=8}, [3]={[4]=3,[13]=14},
    }
    local function bag(b,s,slot,stamina,strength,hit)
        local entry=copy(942000+100*b+s,slot,stamina,strength,hit)
        fixture.bags[b][s]=entry
        return entry
    end
    for b,group in pairs(map) do
        for s,index in pairs(group) do
            local entry=bag(b,s,slots[index] or "Two Hand",index==19 and 2 or index==12 and 10 or 12,
                index==19 and 12 or 2,(index==2 or index==13) and 1 or nil)
            fixture.expectedBadges[b..":"..s]=entry.id
        end
    end
    -- Competing items, including weapons and paired slots. The unused
    -- mining pick and hammer remain the recorded, unmodified copies.
    for b,group in pairs({[1]={[5]=10,[7]=9,[14]=8,[16]=8},
        [2]={[3]=15,[11]=8,[12]=10},[3]={[3]=9},[4]={[4]=8,[13]=10}}) do
        for s,index in pairs(group) do bag(b,s,slots[index],1,1) end
    end
    -- A head with unreadable Armor must retain its unavailable decision.
    -- It cannot compete with the active weapon pair or authorize an arrow.
    bag(0,18,"Head",1,1)
    items["942018"][5].armor=nil
    -- Two different winners in an empty chest, by tank purpose.
    bag(0,10,"Chest",20,2)
    fixture.badgeProbe=copy(942021,"Chest",2,20)
    -- Vendor-only two-hander strictly dominates both held weapons.
    fixture.merchant=copy(943001,"Two Hand",2,22)
    local retWeapon=bag(2,1,"Two Hand",2,2)
    local retChest=bag(2,8,"Chest",2,2)
    local reference={spec="Retribution",class="Paladin",observed=1798333200,slots={}}
    for i,key in ipairs(keys) do
        if key and i~=17 then
            local entry=i==16 and retWeapon or i==5 and retChest or fixture.equipment[i]
            reference.slots[key]={id=entry.id,guid=entry.guid,link=entry.id..":0:0:0:0:0"}
        end
    end
    function fixture.install(data)
        for key,row in pairs(items) do
            assert(not data.items[key])
            data.items[key]=row
            if data.slot_key_items==data.items then table.insert(data.slot_keys[row[3]],key) end
        end
    end
    function fixture.guidFor(location)
        local group=location.bagID and fixture.bags[location.bagID] or fixture.equipment
        local item=group and group[location.slotIndex or location.equipmentSlotIndex]
        if item then return item.guid or "Item-Recorded-"..item.id end
    end
    function fixture.setup(addon,character)
        ItemLocation=ItemLocation or {}
        function ItemLocation:CreateFromBagAndSlot(b,s) return {bagID=b,slotIndex=s} end
        function ItemLocation:CreateFromEquipmentSlot(i) return {equipmentSlotIndex=i} end
        C_Item.GetItemGUID=fixture.guidFor
        character.gearReferences=character.gearReferences or {Retribution={explicit=reference}}
        character.tooltipTalentSpecs={"Protection","Retribution"}
        addon.DetectPlayerSpec=function()
            return "Protection", {{displayName="Protection",icon=135893},{displayName="Retribution",icon=135873}}
        end
    end
end
