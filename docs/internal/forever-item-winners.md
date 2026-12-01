# Forever exact-item winner verification

Plan 18 adopts Wowhead for published gear, builds, and situations. Weekly
intake retains all three publishers' claims with their author and revision.
The rendered-list audit requires the Wowhead claims and reports secondary
agreements and differences. Personal comparisons use independently resolved
gear eligibility. [Source decision](adr/2026-11-30-wowhead-builds-and-scorer-verification.md)

## Reviewed coefficients and their scope

Zephan's Pre-Raid Demonology guide compares the two 2/31/18 Demonic Pact and
Ruin builds against a stationary boss over three minutes with realistic raid
buffs and consumables. The Fire Imp build uses Searing Pain. The Shadow Bolt
build keeps the Sayaad. The guide's realistic outfits supply the exact talents.
The scorer identifies the builds through Improved Imp and Improved Shadow
Bolt, using the verified trait, spell, and node identities on build 71139.
[Gear and build conditions](https://www.wowhead.com/forever/guide/classes/warlock/demonology/bis-gear)
· [Talents](https://www.wowhead.com/forever/guide/classes/warlock/demonology/talent-builds-pve-dps)

| Points per unit | Fire Imp | Shadow Bolt |
| --- | ---: | ---: |
| Generic spell damage or spell power per point | 1.00 | 1.00 |
| Fire damage per point | 0.750000 | 0.166667 |
| Shadow damage per point | 0.250000 | 0.820000 |
| Spell hit below cap per percentage point | 10 | 10 |
| Spell crit per percentage point | 7 | 10 |
| Spell haste per percentage point | 6 | 7 |

The school coefficients follow the approximate gear-guide shares. The 0.82
Shadow value lies within SixtySim's one-to-three-minute sensitivity range
for its related Shadow setup. Zephan gives approximate Hit, Crit, and Haste
exchanges. The article omits the simulator revision, which leaves its
relationship to the other simulators unverified. The Lua scorer receives percentage-point coefficients
and continues to normalize rated item stats. The reference uses one rank of
Suppression and a 17% total spell hit cap. The active comparison uses the
verified current rank. The source ledger keeps the outfit, target, scope,
uncertainty intervals and exact revisions. A strong mixed-school verdict must
hold over its school and Intellect bounds. Other opposing contributions,
including unverified set and proc effects, remain qualified. The gear article
describes zero Suppression. The realistic gear planners and the talent guide
give one rank for the three-minute builds. The replay uses the decoded realistic
setup. Personal comparisons use the active rank. The separate cap probe
exercises a higher active rank.
[Stat guide](https://www.wowhead.com/forever/guide/classes/warlock/demonology/stat-priority-pve-dps)
· [Related Shadow benchmarks](https://sixtysim.com/guides/warlock/demonology/stats/)
· [Canonical build evidence](../../data/canonical/forever/published_build_scoring.json)

Survival Hunter's generic 0.989765 AP coefficient in Pre-Raid already includes
0.632765 ranged AP. The Agility conversion applies the remaining 0.357 to its
one melee AP and 0.632765 to each of its two ranged AP. Crit and armor still
use the client conversion tables. Generic AP and Careful Aim retain their
combined coefficient. The same separation applies to leveling projections.
[Attribute conversions](../../data/canonical/forever/attribute_conversions.json)
· [Primary weights](../../data/canonical/forever/stat_weight_review.json)

## Qualification coverage

The roster ledger covers nine classes, 28 specs, and five level bands. It
enrolls each implemented purpose for 293 spec, band, purpose, and build
combinations, including the two Demonology builds. The gate requires
independent winner and holdout evidence for each enrolled published build.
Other matchups retain the estimates reviewed in the 71139 ledger and test
qualified verdicts with opposing stats on eligible, exact items. There are
288 such purpose checks. At levels 1–9 there is no reviewed mixed pair in the
Feral tank Solo, Beast Mastery Damage, or Marksmanship Damage pool. The replay
checks that those scopes retain provisional weights. The receipt lists the
evidence gaps with their individual scopes.
[Prior roster and conditions](forever-stat-advice-2026-11-29.md)
· [Qualification cases](../../tests/fixtures/forever_item_winner_qualifications.json)

| Class and spec | Independent winner scopes | Qualified exact swaps by scope | Earliest band without a mixed pair |
| --- | ---: | ---: | ---: |
| Druid Balance | 0 | 9 | 0 |
| Druid Feral dps | 0 | 9 | 0 |
| Druid Feral tank | 0 | 11 | 1 |
| Druid Restoration | 0 | 14 | 0 |
| Hunter Beast mastery | 0 | 8 | 1 |
| Hunter Marksmanship | 0 | 8 | 1 |
| Hunter Survival | 0 | 10 | 0 |
| Mage Arcane | 0 | 9 | 0 |
| Mage Fire | 0 | 9 | 0 |
| Mage Frost | 0 | 9 | 0 |
| Paladin Holy | 0 | 14 | 0 |
| Paladin Protection | 0 | 14 | 0 |
| Paladin Retribution | 0 | 9 | 0 |
| Priest Discipline | 0 | 14 | 0 |
| Priest Holy | 0 | 14 | 0 |
| Priest Shadow | 0 | 9 | 0 |
| Rogue Assassination | 0 | 9 | 0 |
| Rogue Combat | 0 | 9 | 0 |
| Rogue Subtlety | 0 | 9 | 0 |
| Shaman Elemental | 0 | 9 | 0 |
| Shaman Enhancement | 0 | 9 | 0 |
| Shaman Restoration | 0 | 14 | 0 |
| Warlock Affliction | 0 | 9 | 0 |
| Warlock Demonology | 2 | 8 | 0 |
| Warlock Destruction | 0 | 10 | 0 |
| Warrior Arms | 0 | 9 | 0 |
| Warrior Fury | 0 | 9 | 0 |
| Warrior Protection | 0 | 14 | 0 |

Open numerical gaps include the earliest Solo activities, +2 damage and threat,
mitigation under specified incoming attacks, mana-limited healing, and
encounter-specific build splits outside Demonology. L0uki's November 26 Feral
Bear Pawn scale combines mitigation and threat and identifies WoWSims. Its
0.688 per Hit Rating and 1.776 per Expertise Rating become 6.88 and 17.76 per
percentage point in the same Pawn units. The page omits the generating gear,
talents, target and cap state, so those rates stay out of the shipped Threat and
Survivability models. The two Survival benchmark variants use different melee
and ranged mixes, and Wowhead's current gear list primarily covers full melee.
Retribution's Unsealed Wrath and traditional lists vary hit talents, sets and
target count. The level-60 Assassination alternative breaks the four-piece
Darkmantle threshold. Wowhead links the four exact items to set 1676, and the
71139 client tables identify spell 27787 as an energy proc. A matched replay
still needs the supported proc rate, energy value and exact enchants. Those tradeoffs
remain provisional. [Feral Bear author scale](https://www.wowhead.com/forever/guide/classes/druid/feral/stat-priority-pve-tank)
· [Survival setups](https://sixtysim.com/guides/hunter/survival/stats/)
· [Assassination priorities](https://www.wowhead.com/forever/guide/classes/rogue/assassination/stat-priority-pve-dps)

## Replaying the candidate

Run `python -m tools.forever_item_winners --require-commit --self-test --report <path>`
from the clean candidate with Lua 5.1 on the path. The replay loads the Forever
TOC, calls the same comparison and presentation paths as the addon, and checks
both directions against independent expectations. The glove reversal is the
target regression. Spellweaver's Turban against Crimson Felt Hat is the
separate both-build holdout. Both are replayed as isolated swaps and in the
published Orc outfits with their exact modifier IDs. The client data prices
the reviewed flat enchant stats. Unmodeled effects keep their qualifications.
Mechanics probes cover a tie, cap crossing,
a set threshold and an owned set layout, a two-hand and off-hand change with
an enchant, separate best-owned gloves, and the active, alternate and unknown
build badges. The mutation changes Shadow Bolt's school weights only. Even a
visible possible upgrade fails if its raw winner is wrong.
[Winner fixtures](../../tests/fixtures/forever_item_winners.json)

The weekly prepare command runs both comparison and publication checks.
The release gate and local prerelease deploy both run the winner replay on
their candidate. Live client presentation and gameplay acceptance belong to
the player. [Release playbook](release-process.md)
