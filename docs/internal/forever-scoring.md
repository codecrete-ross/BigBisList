# Character-aware gear scoring for WoW Forever

The Forever review covers 28 specializations across four leveling bands and
Pre-Raid (140 contexts). Personal comparisons optimize the affected slots
independently for each purpose using the player's owned copies. Catalog ranks
use reference equipment and assumptions.

## November 26 source and arithmetic audit

The [stat audit](../../data/canonical/forever/stat_arithmetic_review.json)
records all 140 spec-and-level contexts and each supported purpose. It includes
source revisions, the 28 current SixtySim benchmarks and their exact gear and
talents, the historical comparison inputs, published Solo checkpoints, and a
real equipped-item swap for every spec. GearMatic 6.2.0 and 6.7.1 ship the same
Forever scale file. The archive gives partial source settings. SixtySim's
published comparisons use its own beta build, rotations, cap states and
one-minute outfits. Treat the simulated DPS and Threat evidence as related to
WoWSims. The GearMatic sustained healing and tank survival terms also use role
formulas. The audit records each applied anchor, unit conversion and override.
[GearMatic 6.2.0](https://www.curseforge.com/wow/addons/gearmatic/files/9737035) ·
[GearMatic 6.7.1](https://www.curseforge.com/wow/addons/gearmatic/files/9776718) ·
[SixtySim method](https://sixtysim.com/method/)

The [attribute review](../../data/canonical/forever/attribute_conversions.json)
binds levels 1–60 for the nine classes to the matching rows from builds 70959,
71037 and 71139. Physical crit from Agility passes through the same channels
as direct physical crit. Unified item Crit also applies to the model's spell
channel where supported. Agility still supplies the applicable melee or ranged
attack power and armor. Cat Form attack power starts at 20. The survival
estimate keeps the reviewed Agility budget because dodge per Agility remains
unresolved. Tank Threat uses its own weights. Changes in applicable direct or
derived crit qualify leveling Threat, whose marginal crit value is unresolved.
[Client attributes](https://wago.tools/db2/PlayerExpectedStat/csv?build=1.60.1.71139) ·
[Class attack power](https://wago.tools/db2/ChrClasses/csv?build=1.60.1.71139) ·
[Character-sheet source](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_UIPanels_Game/Camelot/PaperDollFrameStats.lua)

Leveling publications offer equal-level solo cycles and stat perturbations at
five-level checkpoints beginning at 10. They leave open the additive score ratios
for +2 enemies, group tanking and healing, and levels 1–9. The equal-level studies
also use Classic mob values. The addon keeps its documented purpose-specific
edits to editorial weights. At 60 the current one-minute results provide a
crit sensitivity check for Damage, Threat and healing Throughput. A swap whose
sign depends on that marginal estimate is conditional. The separate physical
and spell shares are estimates, and a verdict that depends on the split is also
conditional.
[Paladin leveling method](https://sixtysim.com/guides/paladin/leveling/method/) ·
[Retribution benchmark](https://sixtysim.com/guides/paladin/retribution/stats/)

The equipped Leggings of the Ursa (21316) beat Centurion Legplates (10740) for
Retribution Damage. At level 58 the Centurion swap loses 3.1486 from crit and
3.2 from Strength at default ranks, or 3.52 from Strength with the verified
talents in the isolated outfit. The physical crit change uses 15 × 0.0524
percentage points before applying the physical share. The level-60 model uses
the calibrated 23.147787 points per percentage point of unified crit. The
Protection replay evaluates the same worn item separately for Survival and
Threat. Magni's Will exercises an unpriced-crit Threat gain and an equal-crit
swap whose Strength and attack-power contributions remain meaningful.

Strict scoring independently recalculates the published and retained inputs,
checks the reviewed coefficient digests and every emitted purpose coefficient,
and replays rating units and caps. The packed Gear Guide uses the Agility
conversion at each character level. Its order and scores are checked
with real gear at both ends of each leveling band, at 58, and in Pre-Raid for
every spec. By Slot leads with the approved Pre-Raid shortlist,
including on the first preview and cached restore. Switching from Leveling
opens it, and an Endgame reload restores the active tab. Cache version 8
discards old advice. Live client acceptance is pending.

## November 26 derived stats and leveling tradeoffs

The [attribute data](../../data/canonical/forever/attribute_conversions.json)
also supplies spell crit per Intellect. The spell channel prices that chance
in 44 leveling Damage contexts and 20 healing Throughput contexts. Those
projections remove the flat mana coefficient before adding the combat
conversion. Active Intellect scaling runs once. Solo, sustained healing,
the combined reference and Pre-Raid retain their reviewed Intellect budgets.

The [stat audit](../../data/canonical/forever/stat_arithmetic_review.json)
records Strength, melee and ranged AP, Crit, and Hit for each purpose and
level band. The leveling studies measure equal-level solo cycles. The raid
studies measure level-60 encounters. Neither supplies a matched bound for
the +2 Damage or Threat stat tradeoff. Opposing credited stat groups make
these estimates conditional. Strength and melee AP share one group. Hit
above a cap contributes zero and cannot oppose another benefit.
[Leveling method](https://sixtysim.com/guides/paladin/leveling/method/) ·
[Retribution boss benchmark](https://sixtysim.com/guides/paladin/retribution/stats/)

At 56, the captured +18 Strength Vice Grips roll scores +17.9312 against
Reiver Claws for a trained two-handed Retribution setup. It gains 11.872 AP
points and 13.0592 Strength points and loses 7 Crit points. That swap is
conditional. At 60 its calibrated score is -2.614449. Worgbinder's Treads
earn +6.8211 from 9.9 Spell Damage via Champion of the Light, and +0.627165
from 0.29865 percentage points of Intellect-derived spell crit. Losing 10
Agility costs 2.6656 points. The shared explanation shows each source and
credits it once. The same trace applies to Enhancement's Intellect
conversions, and the Hit breakdown identifies the capped attack channels.

Reference score reuse and packed ranks follow both active conversion rates
by level. Cache version 9 discards stale prepared advice.

## November 25 Damage and reward comparisons

Leveling Damage uses the existing fully trained +2 target table. Its weights
omit the flat mana budget, regeneration, and survivability. Talent conversions
still contribute through their destination stat. Solo keeps the original
leveling weights and same-level table. At 60 it uses the final leveling band.
Pre-Raid estimates use the level-60 reference and currently verified talent
ranks, with the gear the player already owns. The first-equip comparison
continues to use the first legal level.

The attack-table audit checks the four leveling bands and Pre-Raid for every
spec using the typed channels in `stat_weight_review.json`. The physical
special and ranged caps are 5% for a same-level target, 6% at +2, and 8% in
Pre-Raid. The corresponding spell caps are 4%, 6%, and 17%. Reviewed dual-wield
curves carry a separate higher swing boundary. The score applies known talent
bonuses before evaluating marginal hit. Melee, ranged, spell, and combined
physical Crit reach their supported attack channels via the reviewed shares.
Effective Crit limits depend on the attack table, other avoidance, and buffs.
The review establishes no fixed Crit cap for these gear comparisons.

Level-matched numerical evidence is still needed for leveling Threat Crit
for Feral tank, Protection Paladin, and Protection Warrior. The affected Crit
changes are qualified. Hunters price ranged Hit in every band, including the
ranged portion of Survival. Paladin Judgements can use a ranged attack table,
but the reviewed hybrid budgets do not resolve that marginal share. Swaps
changing typed ranged Hit in the affected Paladin profiles are qualified.
Existing healer purposes keep their healing-focused coefficients.

The quest recommendation uses the complete reward set, each tracked spec,
and the best legal paired-slot setup in each purpose after guaranteed rewards.
Shared current and advisory wins can produce one Best reward cue. A split can
show the winning purposes by spec. Positive or unresolved gear evidence
withholds the vendor recommendation. Solo and level-60 estimates carry no
acquisition badge. Changing the scoring model invalidates saved comparisons.

## November 24 purpose and stability revision

`data/canonical/forever/purpose_review.json` records the 140-context source review,
activity, units, coefficient provenance, assumptions, and limitations. The existing
numerical approval fixtures remain the evidence for the original coefficients.
The new projections do not constitute 140 new combat simulations or independent
validation of published simulator ratios. Guides establish purposes and priorities;
they do not establish numerical ratios. Sources with WoWSims ancestry count as one
model family.

Tanks compare physical survival and threat separately. Healing compares sustained
healing and throughput. Damage comparisons exclude the editorial survival budget;
short-fight alternatives exist only where a reviewed numerical alternative already
exists. Healing purposes exclude direct offensive and survival points. Leveling
throughput projects healing statistics and supported conversions without giving
mana recovery direct output credit. The level-60 throughput reference retains its
published short-fight mana coefficients.

Each purpose finds its own best legal outfit from equipped items, bags, and recorded
bank contents. Paired slots, exact suffix/enchant identities, unique restrictions,
and weapon/shield compatibility still apply. An explicit equipped-slot comparison
keeps that selected baseline. The result contains ordered evaluations, baseline
identities, replacements, delta, verdict, confidence, and reasons; Guide membership,
My Gear, native/expanded tooltips, bag marks, and quest choices consume that result.
Points from different purposes are never compared to choose a quest reward.

Leveling tank purposes and Damage use a fully trained enemy two levels higher:
6% physical and spell miss and 6% dodge/parry reduction. Pre-Raid keeps the
documented level-63 attack table. These
references assume zero spell resistance; target resistance and weapon skill can
change hit value. The level-60 shield-tank Defense reference is 440 against a
level-63 boss, with full base skill and no additional critical-strike reduction.
An available live Defense skill replaces the assumed base. A swap crossing below
that reference is conditional and cannot receive unconditional equip advice.
Defense keeps its avoidance value beyond the reference; leveling never inherits
440 as a universal target.

The survival model is a physical-damage budget, not effective health or a combat
simulation. Its retained Agility coefficient mixes offense and avoidance, and it
does not independently calibrate Strength-to-block. Threat cannot promise a
multi-target winner from a single-target benchmark. Unknown procs, resistances,
weapon-speed changes, and unsupported effects retain qualifications. No new AoE,
magic-survival, or encounter profile has been fabricated to fill a matrix.

The exact boots regression uses Shieldplate Sabatons (12021: 390 Armor, 15 Stamina,
12 Strength, 9 Spirit) and Revenant Boots (10131, Defender bonus 12754: 330 Armor,
12 Stamina, 4 Defense, 6 Spell Power). The current level-56 estimate favors the
Sabatons in both projections; the documented level-60 threat benchmark favors
Defender while survival favors Sabatons. That is evidence of model sensitivity,
not proof of a universal in-game winner. The tooltip exposes the purpose and
reference assumptions instead of claiming that six Spell Power always wins.

Runtime regression replays cover failed worker cleanup, stale completion,
synchronous metadata callbacks with missing stats, bounded delayed retries,
unchanged warm hovers, and item-row reuse. Data callbacks compare observed facts
before invalidation. Three delayed retries follow the initial request; exhausted
items wait for relevant data/inventory events or explicit refresh. Comparison-cache
version 4 invalidates derived advice without resetting settings or bank records.
Live acceptance remains pending for the final generated artifact.

## November 22 calibration for client 1.60.1.71037

The numerical audit and release checklist are retained in
[the Forever pilot](forever-pilot.md#0150-release-plan). The reference review in
`data/canonical/forever/stat_weight_review.json` records all 28 profiles, published
coefficients, normalization units, representative talent ranks, attack channels,
and short-fight alternatives. GearMatic's November 21 scales use WoWSims
`df3746362c`; its healers use a sustainable healing formula and its tank scales
include a survival formula. SixtySim's current pages use multiple engines and
publication dates, recorded individually in `comparison_sources`. Its current
methodology names `92b1673580`; nine numerical pages still use `fcf5afe` and Arms
still uses `6d3ac2a`. All are based on the older client and the selected one-minute
boss benchmark. They share simulator ancestry.
[GearMatic 6.2.0](https://www.curseforge.com/wow/addons/gearmatic/files/9737035) ·
[SixtySim method](https://sixtysim.com/method/)

The [source ledger](forever-stat-source-review-0.15.0.json) records all 28
endgame references, actual verification outfits and benchmark limitations.
Current short-fight and threat alternatives were reviewed through 18 fixture
swaps and 1,153 approved-pool swaps. Twenty-three qualifications change; default
numerical coefficients do not. Do not transplant a capped benchmark's small Hit
derivative into an uncapped tank reference. The tank alternatives retain the
primary Hit model where the published outfit is already capped.

Damage profiles use the published marginal ratios in the addon's reference
units. Tanks retain the reviewed survival budget with physical and spell threat
ratios calibrated to weapon DPS. Healers use the sustainable formula and also
evaluate the published short-fight weights. Each supported alternative has an independent owned baseline. A purpose
tradeoff is reported directly; uncertain effects still qualify the swap. The default weights include the explicit
representative talents. Personal scoring inverts that reference pipeline on
the coefficients, then applies the verified active ranks to the gear. This
preserves scaling before conversion and removes a weapon talent when its shield
or two-handed condition is lost. Leveling
retains its four level-matched bands and adds the reviewed recovery and school
corrections. Pure recovery gear can contribute to the Guide.

Client gametable units are 10 rating per percent Hit, Haste or dodge/parry
reduction, 14 per percent Crit, 12 per percent Dodge, 15 per percent Parry,
5 per percent Block, and one rating per Defense skill. A tooltip percentage
supersedes the equivalent raw rating on the same item. Flat weapon damage
contributes through the affected weapon's swing period. Feral attack power
contributes in the applicable form.
[Simulator client-table constants](https://github.com/wowsims/forever/blob/master/sim/core/base_stats_auto_gen.go)

GearMatic's scale artifact publishes coefficients and simulator provenance without
embedding a complete loadout and encounter configuration for each profile. The
addon records representative talent ranks and its own boss reference rather than
claiming to reproduce that simulation. SixtySim supplies a separate documented
loadout and one-minute comparison. Damage per hit and weapon-speed interactions
still require a rotation model. Different-speed swaps therefore retain conditional
advice even after calibrating the fixed-speed weapon-DPS coefficient.

Hit is a marginal loadout calculation. Physical specials and shots use the
8% level-63 cap, spells use 17%, and dual-wield white attacks retain value to
27%. The ordinary reference fights from behind for damage and from the front
for tanks. Expertise is capped at 6.5% behind. The tank reference counts both
dodge and parry until 6.5%, then retains half the value against parry through
14%. The ordinary same-level leveling reference caps Expertise at 5%; tank purposes use the +2-level reference above.
Split physical, spell and off-hand channels preserve different caps and passive
talent bonuses. Gear scores exclude the flat value of a talent already present
without gear. The leveling reference uses equal-level enemies with 5% physical
and 4% spell miss. Different weapon speeds and encounter-dependent procs retain
the model's uncertainty qualification.

The build comparison binds the entire reviewed talent, enchant, set, racial
and trigger scope for source 70959 to target 71037. All values match. The 1,783
inferred random-property families also match in templates, budgets, links and
equipment facts. Unknown builds retain the fallback. The 54 changed class
restrictions on other item IDs come directly from target ItemSparse metadata.
`runtime_compatibility.json` binds the normalized target snapshot and both
comparison digests. Changing either scope requires a new comparison.

Build 71139 carries the shared equipment proof and the verified talent scope
for 27 profiles. Balance Druid uses qualified reference comparisons pending
review of its new talents. The [71139 compatibility review](forever-71139-scoring-compatibility-2026-11-25.md)
records the exact client and hotfix sources behind this scoped approval.

The refreshed Whiteout Staff and Crackling Staff tooltips both show 25 Stamina,
25 Intellect and 74 Spell Power. The plan's 92.75-point fixture used the prior
Frost coefficients. Their revised scores must be equal under the calibrated
Frost coefficients. Channeler's Ring now has nine Spell Power in place of Spirit.
[Blizzard hotfixes](https://news.blizzard.com/en-us/article/24315281/wow-forever-hotfixes-november-20-2026)

## Earlier review on client 1.60.1.70959

The November 17 build review compared the exact client tables and verified
hotfix caches for 70938 and 70959. All 1,014 published item IDs had matching
equipment facts. The published item effect links and the quest records present
in the caches matched. The base training table change was the Rogue Poisons
skill tier. The mechanics snapshot binds that comparison to the reviewed
equipment rules and published gear. Changing those inputs calls for a new
comparison.
[Build-pinned client tables](https://wago.tools/db2/ItemSparse/csv?build=1.60.1.70959) ·
[Verified hotfix caches](https://www.raidbots.com/api/dbcache/verified)

Both contexts start with the reviewed role weights. Retribution's pilot gives
Intellect an independent mana value of 0.5 score units per point and uses
the reviewed pre-raid spell power weight for spell damage in both contexts.
Champion of the Light adds 12%, 24%, 36%, 48%, or 60% of Intellect as spell
damage at ranks one through five. Enhancement applies Ancestral Knowledge
before Mental Dexterity. Mental Dexterity uses the current 33%, 66%, and 100%
rank values from hotfix 113722. Restoration values the gear-derived healing
values affected by Purification and the mana budget affected by Tidal
Focus. The latter estimates available healing casts at a fixed cost mix.
Protection Warrior uses the Defensive Stance preset. With a shield equipped,
Defiance scales melee weapon DPS and Attack Power. The level-63 pre-raid
benchmark gives 14 Attack Power the same value as 1 raw autoattack DPS and caps
melee hit at 8%. Strength contributes 2 Attack Power and 0.05 Block Value with a
shield equipped. Direct Attack Power scaling on Sunder Armor and other
abilities needs a rotation estimate.
[Forever Protection Warrior stat guide](https://www.icy-veins.com/wow-forever/protection-warrior-tank-pve-stat-priority)

Protection Paladin reads Divine Intellect, Divine Strength, Toughness, and
Shield Specialization from the active talent tree. The first three add 2–10%
to Intellect, Strength, or armor from gear. Shield Specialization adds 15%
or 30% to gear-derived Block Value with a shield equipped. The level-42
Human test scores Guise of Battle at 58.31 and Icemetal Barbute at 57.98 with
no Toughness. At two ranks, Barbute leads 59.07 to 59.02. Pre-raid reuses the
reviewed leveling coefficients for mana and Holy damage. The block-based mana
return needs a reviewed block and Holy Strike cadence.
[Forever Paladin development notes](https://us.forums.blizzard.com/en/wow/t/wow-forever-beta-development-notes-%E2%80%93-updated-november-2/2360696)

The current model evaluates Human Spirit's 10% Spirit increase and the
three-piece Lightforge Armor and Battlegear of Valor bonuses. The latter add
18 Spell Power and 15 Strength respectively. Mindfulness now has verified
17%, 33%, and 50% ranks. Its impact on effective Spirit needs the time spent
inside the five-second rule. Random suffix scoring still needs an obtainable
Forever variant with a confirmed ID and stats.

The item effect inventory groups evidence by exact item or suffix, linked spell
where present, and effect text. Permanent dodge and school-specific chance
lines contribute through their appropriate stat channels. The audit includes
exact set spell IDs and reports the flat enchant effects verified for the
client build. The exception queue groups repeat descriptions so one review
can cover the mechanic across multiple items.

The build-pinned presets in `data/canonical/forever/effect_benchmarks.json`
specify attack participation, landed casts, incoming hits, blocks, damage
delivery, useful healing and cooldown usage for ordinary single-target combat.
An exact item and spell mechanic takes precedence over a comparable-family
estimate. A future exact variant and encounter override takes precedence over
the preset. The audit lists every remaining description and spell link with
the input it still needs.

### Forever gear-effect qualification

The effect ledger binds reviewed values to the exact `wowf` item, trigger,
linked spells and hotfix-applied declarations. Run
`python -m tools.forever_gear_effect_coverage --report <private-path>` for counts
by item, spell clause, set threshold, enchant and published pick. A raw client
declaration identifies an input for review. A numeric comparison also needs the
conditions and encounter inputs that determine how much of the effect applies.

Darkmoon Card: Maelstrom uses its declared 250 average Nature damage,
doubled against Aquatic enemies. The effective Forever proc rate remains
unmeasured. The owned comparison shows the rate at which the legal trinket
pair pulls ahead. The estimate uses the current character, purpose, other
trinket and selected target family. The publisher's authored grade stays
visible. [Forever item](https://www.wowhead.com/forever/item=19289/darkmoon-card-maelstrom)

Draconic Infused Emblem uses the observed class direct-hit rates when the
study reports them. Its pooled fallback is 58,762 of 735,654 qualifying
landings. For Consecration, the fitted estimate is 7.2% per target at cast
time. The 6.5–8.0% sensitivity range covers the observed four- and five-target
groups held out of the fit. It describes model sensitivity across those
groups. Player settings can supply Consecration casts per minute and
targets in range. Helpful-only casts and periodic ticks supply no rolls.
[Forever combat-log study](https://github.com/wowsims/forever/blob/d7a4d6760dc44264abc7cc1b43b9f0466c25f14d/docs/evidence/EV-0115-chance-procs-whose-column-reads-100.md)

The weekly check archives a verified Forever cache when its immutable build,
push list or extractor pin advances. It verifies the cache against the full push
manifest before any candidate replaces the saved evidence. Reproduce an
archived comparison with `python -m tools.forever_gear_effect_index replay`
using the capture, its staged offline DB2 export and export log. Weekly
`prepare` also identifies affected claims from `export.sqlite` and
`export.log` placed next to the archived cache. Pass
`--effect-packages BEFORE AFTER` to reproduce placements for affected Wowhead
items with the staged addon packages. Changed outfit enchant associations
remain visible for review. The last verified winner receipt stays in the
weekly cache through failed retries.

For example, Stoneslayer deals 196 Physical damage per proc, or 588 against
Earth Elementals, Golems and Titan-forged. The leveling Retribution preset
uses the one-proc-per-minute damaging-weapon family estimate and 85% landed
attack participation. Its ordinary effect adds
`196 × 0.85 × 0.70 × 5 / 60 = 9.72` points. At level 51 with default
weights, Stoneslayer reaches 223.17 versus 217.70 for Mograine's Might.
The break-even is 0.372 effective procs per combat minute. The family rate
comes from the published simulator assumptions for Firebreather and Iceblade
Hacker. Stoneslayer's individual rate remains unverified.
[Strength of Stone](https://bindonforever.com/spell/12731) · [Forever warrior simulator](https://gtsims.com/forever.html)

Extra attacks use the relevant weapon's average damage and swing period.
Isolated trinket ranks use a level-banded reference weapon from the bundled
catalog. Worn comparisons use the equipped weapon. Temporary stats are valued
while active with the rest of the loadout in place. Shared trinket uses are
staggered and independent buffs use maximum overlap at caps. The Guide ships
precomputed ordinary rankings and effect points. Personal comparisons cache
the adjusted result and compute the per-item explanation on demand.

Set bonuses use the complete member list and thresholds linked by a saved
Forever tooltip. The scorer counts equipped pieces and awards each supported
threshold once. Unmodeled active thresholds, limited charges and abilities
with insufficient mechanics retain their individual descriptions.

Unreadable gear or talents use reference scores with the available evidence.

The usable Alliance level-49 reference includes both Sword of Serenity and
Thrash Blade. Thrash uses the extra-attack family estimate for its confirmed
additional swing. The Guide route
checks use quest acceptance levels and prerequisites. At a choice, the
choice baseline removes surrendered copies and adds guaranteed rewards first.
Evaluate choices independently for each specialization in the character’s level
scope. The individual choice mark uses the change from that common baseline.
Keep whole-quest gains separate under [F50](../product/requirements.md#f50).
[Client-derived Thrash effect](https://wow-forever.gg/db/spells/21919-thrash/)
[November 13 Blizzard hotfixes](https://us.forums.blizzard.com/en/wow/t/wow-forever-hotfixes-november-13-2026/2403040/10)

For a bounded, cache-first mechanics refresh and the current review status:

```powershell
python tools/scrape_wowhead.py collect-mechanics --flavor forever
python tools/scrape_wowhead.py scoring-audit --flavor forever --effects
```

Add `--online` for the public sources and `--write` to register the staged
evidence. The scoring audit prints a digest for each context for use in review.
The imported data and generator require the reviewed digest and bound evidence
before compiling the active candidate pools.

## Reference weight verification

Forever's Gear Guide ranks equip-compatible items with known stats against the
default weights for its selected spec and level or phase. The pool is shared
across browsing filters. Compare Slot retains the exact equipped reference
and shows the live swap estimate when that comparison has a reviewed model.
My Gear uses the same reference weights for its outfit score and respects
weapon configurations and unique-equip limits when finding the benchmark.

Big Bad Pauldrons uses the observed Forever server tooltip and the published
OneForAll dungeon loot record.
[Big Bad Pauldrons tooltip](https://bindonforever.com/item/9476)
· [Zul’Farrak loot record](https://guide.wow4ever.se/en/items/9476)

Gear advice shows every reliable positive swap. The size of an upgrade depends
on both its net gain and its gain for the role. The full Guide includes lower
scores and exact random properties. The 70%, 85%, and 97% thresholds describe
strength at the viewed level. Known equip restrictions and verified route gates
determine when an item enters the pool. Missing acquisition evidence is shown
as **Source unknown**. Activities use verified routes. Unresolved stats or
effects in the slot qualify its leading score. Personal comparisons retain the
rest of the actual loadout and enforce weapon and unique-equip restrictions.

The independent inventory and random-property budgets are pinned in
`data/canonical/forever/guide_equipment.json`. To reproduce it from the listed
client tables, run `python -m tools.forever_guide_catalog DIRECTORY --build 1.60.1.70959`.
The exporter records each input digest. Source context can accompany a suffix
on an observed link. Unknown modifiers retain their own identities.

Dungeon Set 2 equipment has no equip-level requirement on several original
item IDs. The 64 class and faction exchanges award 72 pieces. The Guide uses
the verified level-58 quest gate and the character's class and faction for
these items. The source reviews retain the reward and eligibility evidence
separately from the equipment stats. The planner also checks the immediate
prerequisite before suggesting pickup.

The historical combined Protection Paladin catalog reference retains the tank survivability
weights and credits Intellect at 0.55, mana per five seconds at 1.6, shield
block value at 0.9, and general spell power, spell damage, and Holy-only
damage at 1.1 per point. Spell and block value weights follow the existing
pre-raid Protection profile. The mana weights reuse existing caster and healer
reference coefficients. This combined catalog reference mixed mitigation,
threat, and recovery. Personal comparisons now use the separate purpose models
described above; this combined reference no longer determines the tanking winner.
Supported talent conversions apply per purpose. Mana refunds remain qualified.
Specialization weight revisions reopen the rankings for that specialization.
[Blizzard Paladin deep dive](https://worldofwarcraft.blizzard.com/en-us/news/24302099/world-of-warcraft-forever-class-deep-dives-paladin)
[Forever leveling stat guidance](https://www.icy-veins.com/wow-forever/protection-paladin-leveling/#stats)

The level-49 Crested Heater Shield comparison isolates 170 Armor and one
Block Value against five Spell Damage and ten Spirit on Battered Viking
Shield. The leveling weights put those shields 7.9 points apart. In
an illustrative setup with 2,000 Armor outside the shield, extrapolating the
curve measured in beta combat logs to a level-49 attacker gives about 1.23
percentage points more physical mitigation from Crested. The Block Value
gain prevents one additional point on a successful block. The reference
weights need a measured balance of incoming damage, threat, and recovery
for further calibration.
[Forever beta combat-log measurements](https://github.com/magey/forever-warrior/issues/24)

A November 18 review of build 1.60.1 combat logs found 55 dungeon boss
encounters with a Holy Shield caster who took at least three landed melee
attacks. Across 2,309 seconds of encounter time, the logs recorded 471 blocks,
84,235 white melee damage and 212,671 Holy damage. The sample includes
Zul'Farrak, Uldaman and Maraudon. It supports including physical attacks,
block events and Holy damage in a Protection evaluation. The marginal threat
from Strength, Attack Power and weapon DPS and the mana saved between pulls
still need controlled gear changes. The sample contained no identified
level-60 Pre-Raid boss comparison with controlled gear changes. The retained
leveling Spell Power coefficient is 1.1. The old level-60 survival reference
gave Strength, Attack Power and weapon DPS zero direct weight; the separate
threat purpose now uses the existing published threat benchmark coefficients.
Aegis of the Scarlet Commander averages
14 Holy damage per block. The ordinary tank presets use four blocks per minute
while leveling and six in Pre-Raid, worth 2.66 and 3.78 points respectively.

At level 43, Assassination's leveling scores for Rondel and Thornspike are
144.36 and 125.77. Their listed weapon DPS is 24.06 and 20.59. Thornspike
gains 2.23 points for its primary-target damage. At level 49,
Protection Warrior's leveling scores for Platemail Leggings and Mighty Chain
Pants are 31.92 and 26.40. The higher score comes entirely from 399 Armor.

Feral tank previously inherited the Cat DPS weights after level 9. The Bear
revision uses the tank mitigation and threat coefficients with the reviewed
Feral tank Agility and weapon DPS weights. It values no shield block or parry.
At level 49, Grimlok's Charge scores 115.90 against Ironshod Bludgeon's 102.20.
This comparison weighs the higher weapon DPS against the extra Stamina on
Ironshod.
The replay retained the same item and route scope. It updated 409 approvals,
with a change in item choice or order in 211. The level 1–9 casting weights
and other specializations retain their existing approvals. The prior decisions
and both decision digests are in the
[November 17 review batch](../../data/canonical/forever/leveling_ranking_history/029-2026-11-17.json).

The level-42 Protection reference ranked Guise of Battle (58.31), Icemetal
Barbute (57.98), and Serpentbane Crown (49.04) among 16 reviewed Human head
options. Guise receives 24 points for Stamina, 17.76 for armor, 11.05 for
Agility, and 5.50 for Intellect. Barbute trades some of that Stamina and Agility
for more armor. The 0.33-point lead is sensitive to the balance of armor and
avoidance in the reference weights. Crown scores on 213 armor and 16 Stamina.
Its on-use fire damage is recorded for later encounter review, when cooldown,
time on target, and creature type can be accounted for.
[Guise of Battle item record](https://www.wowhead.com/forever/item=287011/guise-of-battle) ·
[Icemetal Barbute item record](https://www.wowhead.com/forever/item=10763/icemetal-barbute) ·
[Serpentbane Crown item record](https://www.wowhead.com/forever/item=274609/serpentbane-crown)

In the active scorer, rank a ring or trinket by its best legal position.
An explicit equipment comparison uses the selected position so it preserves
the correct other ring or trinket and any equip restrictions. A reviewed suffix
has its own score. An equipped suffix outside the reviewed pool uses the
reference build.

## November 16 guide comparison

- **Enhancement Shaman.** Build 1.60.1.70938 confirms that Mental Quickness
  converts 15% or 30% of Intellect to spell damage and healing. The pilot applies
  both curves after Ancestral Knowledge alongside the post-hotfix Mental
  Dexterity conversion. Enhancement's current weights score the damage
  contribution. With max Ancestral Knowledge and Mental Dexterity, level-42 Orc
  Owl Bracers move from 7.70 to 8.44 at rank two, overtaking Patterned Bronze
  Bracers at 8.00. The leveling weights put value on the extra mana, which
  contributes to that reversal. Pre-raid gives 10 Strength 16.00 points and 10
  Intellect 15.46 at all three talents' maximum ranks. Hit still uses a flat
  weight. The next calibration needs separate melee and spell hit curves and
  the weapon-speed effect on Maelstrom Weapon.
  [Icy Veins Enhancement stat guide](https://www.icy-veins.com/wow-forever/enhancement-shaman-melee-dps-pve-stat-priority) ·
  [Mental Quickness spell record](https://www.wowhead.com/forever/spell=30812/mental-quickness)
- **Retribution Paladin.** With Champion of the Light at rank five, 10 Intellect
  keeps its 5.00 points and adds 3.90 points through 6 spell damage. Guide
  priorities vary by Seal and Holy Shock build. Icy Veins and Method also give
  different Intellect-to-spell-crit conversions. Resolve that coefficient from
  client data and measure the spell share before adding separate weights for
  those builds.
  [Icy Veins Retribution stat guide](https://www.icy-veins.com/wow-forever/retribution-paladin-melee-dps-pve-stat-priority) ·
  [Method Retribution stat guide](https://www.method.gg/wow-forever/class-guides/retribution-paladin/bis-gear-and-stats)
- **Restoration Shaman.** The pilot gives positive weight to healing, Crit,
  Intellect, Spirit, and MP5. The guide places Spirit higher with Mindfulness
  and attributes part of Crit's value to Water Shield. Quantifying those
  effects calls for a cast mix, time spent inside the five-second rule, and
  Water Shield returns by rank. The current values describe a fixed healing
  budget.
  [Icy Veins Restoration stat guide](https://www.icy-veins.com/wow-forever/restoration-shaman-healer-pve-stat-priority)
- **Protection Warrior.** Blizzard confirms Attack Power contributes threat
  through Sunder Armor. The pilot's pre-raid preset gives melee weapon DPS a
  threat contribution and prioritizes mitigation on other gear. Calibrate
  Attack Power and Defiance against a sustained Defensive Stance rotation
  before treating these rankings as a threat model.
  [Blizzard Warrior deep dive](https://worldofwarcraft.blizzard.com/en-us/news/24301514) ·
  [Icy Veins Protection Warrior stat guide](https://www.icy-veins.com/wow-forever/protection-warrior-tank-pve-stat-priority)

## Scoring contexts

- **Levels 1–59.** Tank personal comparisons evaluate survival and threat for
  group PvE against the explicit level-relative enemy assumption. Healers
  evaluate sustained healing and throughput. The historical combined catalog
  reference remains available for solo leveling context and reference placement,
  but does not select the personal tanking winner.
- **Level 60 Pre-Raid.** Rank gear obtainable before raiding for first-tier
  raid bosses. Verify the combat tables and caps. Evaluate sustained damage
  for DPS, effective healing and mana for healers, and survivability and threat
  for tanks.

## Evidence and reviews

Extend the existing scraper to register, cache, and normalize mechanics
snapshots in batches. Collect build-pinned client tables, resolved tooltips
for each relevant rank, official hotfixes, and attributable observations. Keep
stable IDs, flavor, build and hotfix revision, source URL, content digest,
collection time, and attribution. Follow the item snapshot workflow described
in the [internal provenance guide](provenance.md).

Inventory effects that can change gear choices, including talents, learned
abilities and ranks, class passives, racials, Legacy perks, forms and stances,
stat conversions, caps, weapon interactions, procs, on-use effects, sets,
enchants, and suffixes. Review triggers, inputs, units, stacking order, and caps.
Use a reviewed estimate for encounter-dependent uptime and rotations. Flag
rankings that unresolved effects could change and keep those effects out of
numeric scoring. Use guides to identify builds, mechanics, and benchmarks.
Record the evidence and calculation behind material differences in order.

Use Champion of the Light as the first conversion fixture. Verify each rank's
Intellect-to-spell-damage coefficient for the supported build, and account for
ordinary Intellect benefits separately. Use Judgement of Command as the first
proc fixture. Record the November 13 hotfix that made it a melee attack that
activates on-hit effects. [Blizzard's Deep Dive recap](https://worldofwarcraft.blizzard.com/en-us/news/24303313),
[November 13 hotfixes](https://worldofwarcraft.blizzard.com/en-us/news/24315281/wow-forever-hotfixes-november-13-2026).

Bind scoring approvals to the supporting mechanics, scenario, profile version,
and candidate pool. Reopen affected reviews when a prerequisite, coefficient,
proc trigger, or eligible candidate changes. Keep diagnostics readable and
reject stale approvals during production import.

## Addon behavior

Use one versioned model for offline reference rankings and in-addon scoring,
with shared Python and Lua test cases. Compare legal loadouts in the same
scenario. Hold the other slots fixed, replace the affected item or weapon pair,
and recalculate conversions, caps, set thresholds, and expected proc value.

Read the active Forever trait configuration by stable trait and spell IDs and
confirmed ranks. Combine it with level, race, learned abilities, persistent
bonuses, and readable equipment. Use the preset's combat assumptions to keep
rankings stable through temporary buffs and form changes. Invalidate cached
scores on relevant talent, level, and equipment events. Use reviewed reference
rankings for previews, unreadable inputs, and unsupported builds.
[Forever client trait API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/SharedTraitsDocumentation.lua).

Filter the full reviewed candidate pool for faction, race, class, acquisition,
and legal equipment before ranking. Apply the existing selection and
tie-breaking policies after scoring. Use the same scoring result in gear
recommendations, comparisons, tooltips, and planner upgrade indicators. Label
live swap scores **Your setup** and reference estimates **Default spec weights**.
Details identifies contributing talents and reviewed set bonuses the swap gains
or loses.

### Gear presentation

- Placement and swaps use the reviewed facts for a matching exact variant.
  The client stat API supplies other exact rolls. Forever's importer and
  live reader share the verified flat-passive rules for Defense, Attack
  Power, and spell damage. The live reader fills missing stats from those
  tooltip lines and keeps unresolved effects conditional.
- Guide and item tooltip reference ranks use the same eligible pool for a
  given spec, slot, level, and content phase. Compare Slot identifies its
  equipped setup. Details shows tier persistence, the first level a known contender
  scores higher, and the largest weighted changes in the selected swap.
  Above-level tooltips compare both sides at the first usable level with
  owned items, including future-eligible bags and cached bank gear.
- Stat tiers use the client rarity palette from poor gray through common white,
  uncommon green, rare blue, epic purple, and legendary orange. Placements
  use the full eligible variant pool and exact score ties. Percent of best uses
  the underlying score. Readable exact native items join the same slot pool.
  The tier colors the spec heading and rank in its tooltip block and the rank
  text in the gear views. Item names use their actual item quality. Forever
  tooltip blocks always show their comparisons and matching guide notes.
- Pools with 2–12 scored variants and a positive best score group scores within
  the larger of 0.1 points and 1% of the best score from the group's leader.
  Up to six groups spread across the palette from orange. The bottom group's
  color is the lower of its score-gap tier and rarity index `6 − group count`.
  Wider pools or seven distinct groups use the 25%, 50%, 70%, 85%, and 97%
  score-gap cutoffs. The hover text identifies placement-based colors.
- For acceptance use [F22](../product/requirements.md#f22), [F52](../product/requirements.md#f52)
  and [F53](../product/requirements.md#f53). The talent icon identifies the spec.
  A personal arrow requires a legal best-owned gain for the exact accessible
  copy, purpose and verified active or configured second reference. A gain
  over worn alone cannot earn it. Preserve a verified gain under source doubt.
  Gold BiS requires an unconditional approval for the exact variant and guide
  context. A neutral coin identifies a resolved quest choice's best sell value.
- My Gear and Compare Slot follow the selected spec and level. Native item
  acquisition uses Leveling weights through 59, then Pre-Raid weights. For the
  active and explicitly configured second specs with verified references,
  show the signed change for a setup using the exact offer versus the
  previous optimum across worn, carried and verified personal bank copies.
  Remove turn-ins before projecting grants. The option to decline cannot
  erase a downgrade. For a held item compare with the best alternative
  withholding only that physical copy. Never add a held copy twice. Missing partner, bank dependence or
  material uncertainty blocks a ready-to-equip cue. Quest choices account for
  guaranteed rewards under [F50](../product/requirements.md#f50). The coin
  requires all relevant comparisons resolved without plausible gear value
  and known prices and quantities.
- Storage tooltips compare the exact copy with the best legal slot or paired
  setup from equipment, bags, and the last readable personal bank scan. A
  winning copy shows **Best you own**. Apply the personal arrow rule above even when
  a stored winner improves the worn setup. On an exact tie, equipped copies take priority,
  followed by bags and bank. Native containers and Baganator share the verdict.
  Storage marks are static badges in the upper-right corner. A talent icon has
  a rank-colored border, and an approved item uses a gold BiS label in the same
  footprint. Baganator owns the visibility and priority of its corner widget.
  Redraws with unchanged item facts and physical locations reuse the assessment.
  Storage tooltips match the same physical copy and allow different hyperlink
  formatting. Baganator requires a current item location and agrees with the
  native link and readable GUID. Unverified cached character views retain
  their regular item tooltip.

## Verification and rollout

- Full-slot rankings include every compatible catalog item. The 70%, 85% and
  97% thresholds describe strength and its useful leveling ranges. The Gear
  Guide browses verified targets at the viewed level with a positive swap over
  the best legal owned setup, plus specifically reviewed utility. Exact item
  lookup explains hidden gear against the same ranking. Activities count eligible
  loot separately from distinct upgrades and share the Guide's owned comparison.
- In the level-51 Retribution replay with Gothic Plate Helmet of the Gorilla,
  the four helm targets were Embrace of the Lycan, Bloomsprout Headpiece,
  Raging Berserker's Helm and Icemetal Barbute. Herod's helm was rank 143
  and gained 2.1 points. Tusken Helm lost 6.5 points. A stored Embrace removed
  Herod's helm from the shortlist and became its comparison in exact lookup.
- Six fresh Windows Lua 5.1 processes loaded the shipped data and opened the
  Guide at 60 frames per second using an elapsed-time clock. First useful
  rows took 34.8–41.4 ms across all slots, Head, and the three Activity sorts.
  The longest recorded addon frame was 4.0 ms. The shared worker checks a
  1 ms deadline. Individual callbacks took up to 3.1 ms. Idle and duplicate-event
  replays produced zero list rebuilds. The native bag tooltip showed its
  signed verdict on the first call. Client measurements use `/bbltest perf`.
- The November 19 source pass checked 483 items recorded only through trade in
  the canonical leveling and Pre-Raid item families against the committed Forever
  item, NPC, spell, and provider snapshots. It recovered Muad's Small Green
  Dagger, Wallace the Blind's Fine Longbow, and recipes for Earthen Silk Slippers
  and Gnomish Universal Remote. The 54 client spell-output leads include Flying
  Tiger Goggles and Azure Silk Hood. A client spell-output link alone still
  needs evidence that the craft is available in Forever.
- The Malignant Root exchange takes one Rotheap Innards. Its canonical source
  records the cost as a quantity. The exporter carries that quantity into the
  runtime cost so the Guide can name Rethiel the Greenwarden and the turn-in.
- Automatic native and in-addon comparisons share the best-owned evaluator.
  Compare Slot scores against the selected reference. Placement uses base gear.
  Swap estimates apply verified permanent modifiers from exact links. Unknown
  modifiers, unscored effects, and weapon-speed or hit changes outside the
  reviewed model can make an estimate conditional. The active spec uses
  verified live talents when available. Other specs use their default weights.
- The scoring audit checks four Leveling bands and Pre-Raid for each of the
  28 specs. At least one exact swap in every context must change with an active
  talent. Each fixture records the reason, character, physical slots, exact
  variants, talent ranks, and independently calculated expectations in
  [the scoring model](../../data/canonical/forever/scoring_model.json).
  The reference matrix at levels 9, 19, 39, 59, and 60 checks eligibility,
  role contribution, score bands, and stable Guide membership.
- Test loadout switches, level previews, unavailable API values, and changed
  mechanics evidence. Compare Python and Lua results. Check startup, first-open,
  and tooltip performance.
- `scoring-audit --flavor forever --ranking-coverage` checks the full
  level and persona matrix. It reports promising equipment excluded from the
  verified pool or the displayed Guide, unresolved effects, and places where
  lower-rarity gear outscores a higher-rarity choice. The contender check enumerates the independent equipment inventory and its
  exact rolls in occupied and empty slots, and reports omitted leaders.
  Use `--coverage-levels` for a narrower run. `--strict --breakdowns` adds the
  per-stat points from reviewed swap fixtures and checks them against Lua.
- `suffix-audit --flavor forever --client-tables <directory> --client-build <build>`
  compares exact-roll reviews with captured bonus trees. Tree membership is an
  evidence lead. Roll approvals bind the actual stats and link payload to the
  reviewed build. The canonical `bonus_fields` list preserves link fields 11
  onward, including the bonus count, IDs, and subsequent modifiers. A negative
  `random_suffix_id` can carry a `suffix_parameter` when it changes stats.
  Specify `required_level` or `item_level` on a reviewed roll when scaling
  changes those values.
- `python tools/scrape_wowhead.py scoring-audit --flavor forever --strict`
  checks approved inputs and executes the independent swap fixtures in Python
  and Lua 5.1. Both calculations must match expected points within 0.01,
  legality, and order. Local Forever deployment and the full release check
  require all 56 contexts. Follow the [release playbook](release-process.md)
  for data coverage, reproducible generation, and recorded gameplay acceptance.

### Scope of the talent models

The fixed presets apply verified gear-dependent talent curves in the class's
stat channels. The points remain editorial units. Damage effects that apply
only to specified spells use the preset documented on the profile. Crit
multipliers change the selected school's weighted Crit contribution. The
direct-healing presets estimate the affected healing and mana budget. Healing
mix, actual overheal, and time inside the five-second rule need encounter
observations before they enter a score.

| Class | Verified effects used in the comparison | Inputs requiring separate observations |
|---|---|---|
| Druid | Heart of the Wild scales Intellect, Bear Stamina, and Cat Strength separately. Cat applies after level 19. Naturalist, Moonfury, Living Spirit, Natural Instinct, and Gift of Nature affect the relevant damage, recovery, or healing. | Swing cadence uses the 1.0-second cat and 2.5-second bear benchmark. Periodic effects, shifting frequency, and rage feedback need encounter evidence. |
| Hunter | Lightning Reflexes scales Agility. Survivalist scales gear-derived health through Stamina. Careful Aim contributes once in the selected Attack Power channel. Ranged Weapon Specialization adjusts the ranged contribution. | Family-specific pet stats, focus and damage share, and Survival's melee and ranged mix. |
| Mage | Arcane Mind scales Intellect, with a separate Arcane critical-bonus curve. Arcane Instability, Ice Shards, Frost Channeling, and Wand Specialization use the appropriate school or damage channel. | Fire Power depends on the caster's active Fire effects. Freeze, mana refunds, mixed schools, and proc effects depend on the target and casts. |
| Paladin | Divine Intellect and Divine Strength apply when invested. Holy uses the Healing Light direct-heal preset. Protection applies Toughness and shield Block Value. Retribution uses Champion of the Light and two-handed damage scaling. | Oath uptime, Illumination refunds, block mana returns, different Judgement attack tables, and seal uptime. |
| Priest | Mental Strength, Wand Specialization, Spiritual Guidance, Spiritual Healing, and Darkness apply to the relevant healing, recovery, and damage contributions. Spiritual Guidance models separate 25% healing and 8% damage at rank five. | Meditation time, Divine Aegis and absorption share, Spirit Tap uptime, and target-specific Shadow damage. |
| Rogue | Dual Wield Specialization uses the off-hand weapon damage component and verified 25% and 50% rank bonuses. Item stats remain fully valued for either hand. | Poison cadence, attack-specific hit, weapon-specific Hack and Slash, and the defense and bleed mechanics in Serrated Blades. |
| Shaman | Elemental applies Concussion and Convection to its Lightning and Earth Shock preset. Enhancement uses the current Intellect conversions. Restoration uses its direct healing and mana-cost curves. | Mixed melee and spell hit, Maelstrom Weapon stacks and casts, Windfury, and time spent casting or recovering mana. |
| Warlock | Demonic Embrace scales gear Stamina. Shadow Mastery and Agonizing Flames apply in their supported spell contributions. | Fel Vitality scales mana independently of Intellect's spell crit. Life Tap needs a health and mana budget. Pet and Fire or Shadow buffs need pet, cast, and uptime evidence. |
| Warrior | Weapon specialization scopes damage to the equipped two-hander or the off-hand damage component. Bastion and Defiance require a shield for the modeled contributions. | Separate off-hand hit, Flurry, Deep Wounds, rage, and weapon-type effects require encounter evidence. |

The Rogue and Warrior off-hand benchmark uses half the item weapon DPS as
the autoattack contribution. The fixture score adds the verified talent
multiplier to that component. Weapon abilities and energy or rage return
may differ from the autoattack estimate and stay conditional. The initial
leveling bands also include rank-zero swap fixtures.

The unified Hit stat can affect melee specials, dual-wield swings, ranged
attacks, spells, and Rogue poisons against different caps. Only the reviewed
Protection Warrior melee benchmark currently has a priced cap. Judgement of
Command activates melee on-hit effects. Other Judgements use ranged attacks.
Rank-five Maelstrom Weapon has a nominal chance of `10 × main-hand speed / 60`
on a qualifying attack. Blizzard's 3.6 and 2.0 benchmarks yield 60% and about
33%. The scorer uses changes to that chance to detect uncertainty and keeps
effective stack and cast uptime outside the numeric estimate.
[Blizzard Hunter and Druid](https://worldofwarcraft.blizzard.com/en-us/news/24301515/) ·
[Blizzard Mage and Shaman](https://worldofwarcraft.blizzard.com/en-us/news/24302097) ·
[Blizzard Priest and Warrior](https://worldofwarcraft.blizzard.com/en-us/news/24301514/) ·
[Blizzard Rogue and Warlock](https://worldofwarcraft.blizzard.com/en-us/news/24310968) ·
[November 16 Forever hotfixes](https://worldofwarcraft.blizzard.com/en-us/news/24315281/wow-forever-hotfixes-november-16-2026)

## Ranking checks for a data refresh

1. Save a reference ranking report from the last generated Forever payload.
   Use the same reviewed content phase for both reports. Each report uses the
   addon query and includes all 28 specs at each band end and Pre-Raid, plus
   the level-48 Human Retribution case. It records the score, placement,
   guide section, selected source, and input digests.

   ```powershell
   New-Item -ItemType Directory -Path build -Force | Out-Null
   python tools/scrape_wowhead.py scoring-audit --flavor forever --rankings --content-phase PR > build/forever-ranks-before.json
   ```

2. Replay the cached availability refresh or collect new evidence from the
   registered sources. Inspect `ranking_review` in
   `build/forever-refresh/report.json` for changed item IDs, their known
   scoring contexts, and newer client builds. On a build or hotfix change,
   collect the pinned mechanics again and review any changed trait IDs,
   coefficients, attack rules, and equipment compatibility evidence.
3. Review the updated item and route decisions, then derive the new scoring
   bindings before importing. Pass the full snapshot directory to
   `scoring-audit --input-dir` to compute the draft bindings without writing
   canonical files. A changed cross-build equipment proof reports the
   proposed scope digest. Verify the equipment inputs against both builds
   before updating that proof. Recalculate changed talent fixtures from the
   source curves and item facts, explain rank reversals, and record the
   reviewer and reasoning. A weight revision can name the affected Leveling
   bands so an update preserves earlier, unaffected approvals. Change the
   model version when the arithmetic or assumptions change across all profiles.
   Follow the
   [Forever availability intake](forever-leveling.md#public-collection)
   to register accepted evidence and regenerate the payload.

   ```powershell
   python tools/scrape_wowhead.py scoring-audit --flavor forever --input-dir data/raw/wowhead/forever
   ```
4. Capture the same ranking report again. Check changes to eligibility,
   shortlist membership, sources, and order against the evidence.

   ```powershell
   python tools/generate_lua.py --flavor forever --check
   python tools/scrape_wowhead.py scoring-audit --flavor forever --rankings --content-phase PR > build/forever-ranks-after.json
   git diff --no-index -- build/forever-ranks-before.json build/forever-ranks-after.json
   python tools/scrape_wowhead.py scoring-audit --flavor forever --strict
   ```

   The last command runs both engines against the approved fixtures before
   the local prerelease can be installed. Keep the source revisions, report
   diff, and validation evidence with the refresh review.

The final Restoration reference follows the published 11/0/40 healing build:
two Heart of the Wild, three Living Spirit and five Gift of Nature. Deep-Feral
Natural Instinct is available to verified hybrid characters but is absent from
this reference. Assuming it in the healing baseline incorrectly made Intellect
harmful for a player without it under the short-fight comparison. The source's
small negative MP5 measurement is retained in the evidence; the non-mana-limited
alternative uses zero, matching the source's stated interpretation. The source
ledger records 132 real swaps replayed after this correction with no changed
qualifications. The all-profile regression covers untalented and reference
marginal values for every default and alternative.
