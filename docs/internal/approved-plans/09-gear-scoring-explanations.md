# Forever gear scoring and explanations

## What the installed build does

I replayed `503b4db5` offline using the captured Vice Grips roll and a level-56 Ret Paladin with verified talents and a two-hander.

- **Vice Grips of Strength beat Reiver Claws by 17.93 Damage points.** The swap gains 14 Attack Power and 7 Strength, worth about 29.4 AP after Divine Strength, and loses one percentage point of Crit. The leveling model awards **+11.87 for AP, +13.06 for Strength, and −7.00 for Crit**. That explains the recommendation. The seven-point Crit weight is an inherited leveling estimate. The same swap loses **2.61 points** under the installed level-60 model. SixtySim’s level-60 boss benchmark also values 1% Crit above 30 AP. Its leveling study uses equal-level solo pulls, so it leaves the addon’s +2-target tradeoff unresolved. [Boss benchmark](https://sixtysim.com/guides/paladin/retribution/stats/) · [Leveling method](https://sixtysim.com/guides/paladin/leveling/method/)
- **Worgbinder’s Treads reproduced `0 Spell Damage (+6.8 points)` exactly.** The zero is the change in Spell Damage printed on the gear. Divine Intellect raises the extra 15 Intellect to 16.5, and Champion of the Light converts that into **9.9 general Spell Damage**. With Two-Handed Weapon Specialization, that earns **+6.82 points**. Losing Ribsteel’s 10 Agility costs **2.67 points** through physical Crit, leaving **+4.16** in the shipped model. The same display bug gave Enhancement Shaman’s Owl Bracers `0 Attack Power (+4.4 points)`. [Blizzard’s talent notes](https://us.forums.blizzard.com/en/wow/t/wow-forever-beta-development-notes-%E2%80%93-updated-november-2/2360696)
- **Hit is scored below 60.** The Tidemistress cloak’s +0.5% Hit earned **+5.00 Damage points** at level 56 with room under the cap. It earned zero with 3% Precision and 3% Hit already on gear, which reaches the modeled caps for that +2 target. All 80 leveling Damage contexts and 11 supported leveling Threat contexts scored uncapped generic Hit.
- **There is a wider scoring omission.** The scorer values direct Spell Crit but drops Intellect-derived Spell Crit in **44 leveling Damage contexts across 11 specs** and **20 leveling healing Throughput contexts**. In the boot replay, the extra Intellect supplies about **0.30 percentage points of Spell Crit** that the Damage score leaves out. [Build-pinned attribute data](D:/codecrete-dev/BigBisList/build/forever-stat-audit-install-503b4db51a08-exact/data/canonical/forever/attribute_conversions.json)

## Changes

- Extend the shared comparison explanation to show the source of a derived stat, such as **`+15 Intellect → +9.9 Spell Damage (+6.8 points)`**. Use the same evidence in tooltips, Gear Guide, and Compare Slot. Show which Hit channels were capped and how much Hit earned points.
- Price Intellect-derived Spell Crit through the same channel as direct Spell Crit, using the verified class and level conversion. Apply verified talent scaling once. Preserve mana and other talent effects, and add the derived contribution only where it is separate from the existing Intellect coefficient.
- Audit AP, Strength, Crit, and Hit tradeoffs across all 28 specs and four leveling bands. Keep Solo, +2 Damage and Threat, and Pre-Raid evidence scoped to their encounters. Mark a mixed-stat verdict conditional when the evidence cannot establish its direction. Vice Grips versus Reiver Claws is the first regression for that rule.

## Verification

Replay the exact glove, boot, cloak, and Shaman bracer comparisons, including active and default talents, under-cap and capped Hit, and the 59→60 transition. Check the 140 spec-and-level contexts for rating equivalence, derived-stat arithmetic, and double counting. Key runtime and packed scores by the applicable level-specific conversion rates, invalidate old advice, regenerate the Forever payloads, and run strict scoring, Pre-Raid, package, and startup replays.
