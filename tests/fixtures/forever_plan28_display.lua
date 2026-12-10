-- Reviewed Protection fixtures on 71346, with empty equipment, bags and bank.
-- The filtered Rings and level-60 Head lists also match the independent control replay.
local function ordered(text)
    local entries = {}
    for entry in text:gmatch("%S+") do entries[#entries + 1] = entry end
    return entries
end

return {
    rows = {
        preRaidFull = ordered([[
            Head/250599 Head/250597 Head/226989 Head/272743 Head/276071 Head/12952 Head/18718
            Head/10388:0:0:0:1:12754 Head/16731 Head/16727 Head/18313 Head/22091 Head/7934 Neck/275736 Neck/19426
            Neck/22403 Neck/22149 Neck/13091 Neck/15856 Neck/13177 Neck/18691 Neck/7731 Neck/9641 Neck/275004
            Neck/20649 Shoulder/14552 Shoulder/226969 Shoulder/226987 Shoulder/250578 Shoulder/16733 Shoulder/18384
            Shoulder/12557 Shoulder/16729 Shoulder/7918 Back/272411 Back/18511 Back/18495 Back/272415 Back/280045
            Back/22269 Back/11311 Back/10776 Back/12967 Back/13397 Back/271810 Back/2059 Chest/226992 Chest/12895
            Chest/250595 Chest/22089 Chest/14624 Chest/18312 Chest/226973 Chest/16730 Chest/16726 Chest/13394
            Chest/7930 Wrist/226985 Wrist/250583 Wrist/22088 Wrist/287023 Wrist/250590 Wrist/226970 Wrist/18754
            Wrist/11767:0:0:0:1:12958 Hands/226990 Hands/250553 Hands/226975 Hands/14622 Hands/18383 Hands/12639
            Hands/16737 Hands/9410:0:0:0:1:13020 Hands/9640:0:0:0:1:13020 Hands/20650 Hands/15795 Hands/7938
            Waist/250573 Waist/272404 Waist/14620 Waist/226971 Waist/226986 Waist/13502 Waist/13142 Legs/22753
            Legs/226988 Legs/250596 Legs/22328 Legs/14623 Legs/11927 Legs/284261 Legs/18690 Legs/287013 Legs/16732
            Legs/16728 Legs/22092 Legs/11910 Legs/7921 Feet/226974 Feet/250563 Feet/14621 Feet/226991 Feet/22270
            Feet/287033 Feet/16734 Feet/22087 Feet/7933 Ring/19325 Ring/272409 Ring/10795:0:0:0:1:13027 Ring/22339
            Ring/22433 Ring/11669 Ring/17045 Ring/272408 Ring/13098 Ring/2246 Ring/13373 Ring/10795:0:0:0:1:13020
            Trinket/14557 Trinket/272437 Trinket/272440 Trinket/22321 Trinket/20512 Trinket/12930 Trinket/11810
            Trinket/20071 Trinket/19289 Main_Hand/22383 Main_Hand/2243 Main_Hand/871 Main_Hand/22332
            Main_Hand/13952 Main_Hand/18048 Main_Hand/227935 Main_Hand/281586 Main_Hand/15219:0:0:0:1:12906
            Main_Hand/15863 Main_Hand/11784 Main_Hand/9401 Main_Hand/7721 Main_Hand/280022 Main_Hand/6829
            Main_Hand/7941 Off_Hand/19321 Off_Hand/1169 Off_Hand/12602 Off_Hand/22336 Off_Hand/1168 Off_Hand/18696
            Off_Hand/280063 Off_Hand/7726 Off_Hand/9403 Off_Hand/11915 Off_Hand/2451 Libram/23203 Libram/272435
            Libram/279247 Libram/249397
        ]]),
        preRaidTop = ordered([[
            Head/250599 Head/250597 Head/226989 Neck/275736 Neck/19426 Neck/22403 Shoulder/14552 Shoulder/226969
            Shoulder/226987 Back/272411 Back/18511 Back/18495 Chest/226992 Chest/12895 Chest/250595 Wrist/226985
            Wrist/250583 Wrist/22088 Hands/226990 Hands/250553 Hands/226975 Waist/250573 Waist/272404 Waist/14620
            Legs/22753 Legs/226988 Legs/250596 Feet/226974 Feet/250563 Feet/14621 Ring/19325 Ring/272409
            Ring/10795:0:0:0:1:13027 Trinket/14557 Trinket/272437 Trinket/272440 Main_Hand/22383 Main_Hand/2243
            Main_Hand/871 Off_Hand/19321 Off_Hand/1169 Off_Hand/12602 Libram/23203 Libram/272435 Libram/279247
        ]]),
        preRaidRingsFull = ordered([[
            Ring/19325 Ring/272409 Ring/10795:0:0:0:1:13027 Ring/22339 Ring/22433 Ring/11669 Ring/17045 Ring/272408
            Ring/13098 Ring/2246 Ring/13373 Ring/10795:0:0:0:1:13020
        ]]),
        preRaidRingsTop = ordered("Ring/19325 Ring/272409 Ring/10795:0:0:0:1:13027"),
        level36Full = ordered([[
            Head/3836 Head/274291 Head/6686 Head/3891 Neck/7731 Neck/7746 Neck/274068 Neck/15690 Neck/6695
            Neck/277204 Neck/273049 Neck/273088 Neck/279837 Neck/273457 Neck/281321 Neck/270227 Shoulder/271811
            Shoulder/274607 Shoulder/279839 Shoulder/273028 Shoulder/15698 Shoulder/3841 Shoulder/3840
            Shoulder/4835 Shoulder/6189 Shoulder/4833 Back/271810 Back/279835 Back/6751 Back/274612 Back/6340
            Back/274613 Back/3719 Back/6632 Back/6629 Back/281305 Back/5444 Back/6667 Back/281319 Back/5965
            Back/6314 Back/2902 Back/271716 Back/274149 Back/2805 Back/273825 Back/10518 Back/5343 Back/6901
            Back/273005 Back/4793 Back/5542 Back/5610 Back/273045 Back/7004 Back/14149 Back/3511 Back/271097
            Back/4792 Back/4797 Back/4790 Back/4771 Back/1270 Back/4772 Back/2240 Back/5591 Back/5618 Back/2905
            Back/3153 Back/6185 Back/5405 Back/3070 Back/257277 Chest/10328 Chest/3844 Chest/6642 Chest/3845
            Chest/6627 Chest/273035 Chest/6721 Chest/1275 Chest/6907 Chest/3166 Chest/2417 Chest/2153 Chest/271098
            Chest/3151 Chest/271205 Chest/2379 Chest/263410 Wrist/3228 Wrist/6040 Wrist/10358 Wrist/6722 Wrist/6675
            Wrist/5943 Wrist/7003 Wrist/274600 Wrist/2868 Wrist/273293 Wrist/14147 Wrist/280095 Wrist/2421
            Wrist/279388 Wrist/2150 Wrist/263311 Wrist/15400 Wrist/6177 Wrist/257331 Wrist/1182 Wrist/6061
            Wrist/2384 Hands/6906 Hands/10584 Hands/3485 Hands/273810 Hands/270025 Hands/270075 Hands/9445
            Hands/6481 Hands/3559 Hands/7606 Hands/1303 Hands/3474:0:0:0:1:12759 Hands/2422 Hands/2151 Hands/15402
            Hands/271208 Hands/5589 Hands/2547 Hands/2385 Waist/279836 Waist/3758 Waist/11229 Waist/271201
            Waist/6460 Waist/270230 Waist/2857 Waist/273023 Waist/2419 Waist/2148 Waist/1154 Waist/5592 Waist/2690
            Waist/2172 Waist/257272 Waist/2380 Legs/9625 Legs/270097 Legs/3842 Legs/4741 Legs/3843 Legs/274161
            Legs/1943 Legs/2906 Legs/2418 Legs/2152 Legs/273048 Legs/9599 Legs/271209 Legs/2381 Feet/4653 Feet/9510
            Feet/3847 Feet/3846 Feet/6459 Feet/270047 Feet/273025 Feet/2910 Feet/10658 Feet/6666 Feet/273842
            Feet/271211 Feet/2037 Feet/15406 Feet/5944 Feet/2420 Feet/2149 Feet/273042 Feet/273646 Feet/270229
            Feet/2691 Feet/2383 Feet/257257 Feet/5399 Ring/282283 Ring/9461:0:0:0:1:13020 Ring/281320 Ring/273806
            Ring/278019 Ring/6757 Ring/274614 Ring/276899 Ring/278017 Ring/15689 Ring/271670 Ring/273031 Ring/1076
            Ring/10710 Ring/284715 Ring/273839 Ring/273030 Ring/6693 Ring/281304 Ring/7686 Ring/270051 Ring/1319
            Ring/6321 Ring/1449 Ring/6463 Ring/270050 Ring/273032 Ring/1156 Ring/5622 Trinket/273643 Trinket/274615
            Trinket/274152 Trinket/260802 Trinket/273298 Main_Hand/6829 Main_Hand/274603 Main_Hand/274598
            Main_Hand/9457 Main_Hand/10571 Main_Hand/273827 Main_Hand/7687 Main_Hand/6692 Main_Hand/4511
            Main_Hand/271664 Main_Hand/9446 Main_Hand/273637 Main_Hand/4126 Main_Hand/4978 Main_Hand/3849
            Main_Hand/9488 Main_Hand/3850 Main_Hand/6323 Main_Hand/9485 Main_Hand/270048 Main_Hand/271216
            Main_Hand/273297 Main_Hand/2520 Main_Hand/11121 Main_Hand/2522 Main_Hand/5191 Main_Hand/2524
            Main_Hand/3400 Main_Hand/6472 Main_Hand/5192 Main_Hand/276886 Main_Hand/270256 Main_Hand/272996
            Main_Hand/14145 Main_Hand/923 Main_Hand/925 Main_Hand/927 Main_Hand/2028 Main_Hand/3154 Main_Hand/3572
            Main_Hand/281254 Main_Hand/2029 Main_Hand/1480 Main_Hand/2027 Main_Hand/4765 Main_Hand/5587
            Main_Hand/853 Main_Hand/4766 Main_Hand/5459 Main_Hand/851 Main_Hand/852 Main_Hand/4932 Main_Hand/263329
            Main_Hand/285239 Main_Hand/2490 Main_Hand/2488 Main_Hand/1011 Main_Hand/2492 Main_Hand/2048
            Main_Hand/5586 Main_Hand/1161 Main_Hand/257276 Main_Hand/2134 Main_Hand/2131 Off_Hand/4129
            Off_Hand/4652 Off_Hand/3763 Off_Hand/6694 Off_Hand/9522 Off_Hand/15695 Off_Hand/9458 Off_Hand/15865
            Off_Hand/6223 Off_Hand/7002 Off_Hand/6828 Off_Hand/2916 Off_Hand/270065 Off_Hand/6320 Off_Hand/2448
            Off_Hand/6630 Off_Hand/5443 Off_Hand/6676 Off_Hand/17189 Off_Hand/13245 Off_Hand/1547 Off_Hand/276889
            Off_Hand/1276 Off_Hand/2446 Off_Hand/17192 Off_Hand/1557 Off_Hand/3160 Off_Hand/273055 Off_Hand/5593
            Off_Hand/274290 Off_Hand/2249 Off_Hand/2900 Off_Hand/273811 Off_Hand/6176 Off_Hand/2129 Off_Hand/6078
            Off_Hand/5395 Off_Hand/271213 Off_Hand/17184
        ]]),
        level36Top = ordered([[
            Head/3836 Head/274291 Head/6686 Neck/7731 Neck/7746 Neck/273049 Shoulder/271811 Shoulder/274607
            Shoulder/279839 Back/271810 Back/279835 Back/274612 Chest/10328 Chest/3844 Chest/3845 Wrist/3228
            Wrist/6040 Wrist/10358 Hands/6906 Hands/10584 Hands/3485 Waist/279836 Waist/3758 Waist/11229 Legs/9625
            Legs/270097 Legs/3842 Feet/4653 Feet/9510 Feet/3847 Ring/282283 Ring/9461:0:0:0:1:13020 Ring/281320
            Trinket/273643 Trinket/274615 Trinket/260802 Main_Hand/6829 Main_Hand/274603 Main_Hand/274598
            Off_Hand/4129 Off_Hand/4652 Off_Hand/6694
        ]]),
        level36HeadFull = ordered("Head/3836 Head/274291 Head/6686 Head/3891"),
        level36HeadTop = ordered("Head/3836 Head/274291 Head/6686"),
        level60HeadFull = ordered([[
            Head/22091 Head/16731 Head/16727 Head/18313 Head/20640 Head/7934 Head/9394 Head/7922 Head/10763
            Head/275006 Head/8092 Head/17734
        ]]),
        level60HeadTop = ordered("Head/22091 Head/16731 Head/16727"),
        scholomance = ordered("Main_Hand/22332 Ring/22433 Legs/18690"),
        scholomanceRings = ordered("Ring/22433"),
    },
    dungeons = {
        dungeonsRings = ordered([[
            Sunken_Temple/1=Ring/10795:0:0:0:1:13027/better
            Scholomance/1=Ring/22433/better
            Stratholme/1=Ring/17045/better
        ]]),
        dungeons = ordered([[
            Scholomance/3=Main_Hand/22332/better,Ring/22433/better,Legs/18690/better
            Stratholme/2=Neck/22403/better,Ring/17045/better
            Upper_Blackrock_Spire/2=Off_Hand/12602/better,Main_Hand/18048/better,Trinket/12930/unconfirmed
            Blackrock_Spire/2=Shoulder/16733/better,Neck/13177/better,Trinket/22321/unconfirmed
            Sunken_Temple/1=Ring/10795:0:0:0:1:13027/better
            The_Shaper's_Terrace/1=Back/280045/better
            Dire_Maul/1=Chest/18312/better
            Blackmaw_Hold/1=Off_Hand/280063/better
        ]]),
    },
    names = {
        ["10763"] = "Icemetal Barbute",
        ["10795:0:0:0:1:13027"] = "Drakeclaw Band of the Defender",
        ["16727"] = "Lightforge Helm",
        ["16731"] = "Helm of Valor",
        ["17734"] = "Helm of the Mountain",
        ["18313"] = "Helm of Awareness",
        ["19325"] = "Don Julio's Band",
        ["20640"] = "Southsea Head Bucket",
        ["22091"] = "Soulforge Helm",
        ["272409"] = "Ring of Awareness",
        ["274291"] = "Polished Skullcap",
        ["275006"] = "Krol'dok Warplate Helmet",
        ["3836"] = "Green Iron Helm",
        ["6686"] = "Tusken Helm",
        ["7922"] = "Steel Plate Helm",
        ["7934"] = "Heavy Mithril Helm",
        ["8092"] = "Platemail Helm",
        ["9394"] = "Horned Viking Helmet",
    },
}
