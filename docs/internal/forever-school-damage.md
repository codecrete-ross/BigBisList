# Forever school damage review for build 71139

The six damage bonuses enter the same scoring path from native item stats,
English tooltip fallback, and the compiled item catalog. The scoring model
uses the spell’s per-point coefficient for either generic or matching-school
damage. A school’s weight is the part of a build’s generic damage response
attributed to that school. A point of generic damage contributes to each
eligible spell in the rotation. A point of Holy damage contributes to the
eligible Holy spells. The scorer keeps the raw amounts and their individual
contributions available in comparison details. [Plan decision](adr/2026-12-01-school-specific-damage.md)

The client evidence lists the captured 71139 SpellMisc, SpellEffect and
SpellName exports. Examples include Judgement of Righteousness and Smite
for Holy, Starfire and Moonfire for Arcane, and Wrath and Chain Lightning
for Nature. The Fireball, Frostbolt and Shadow Bolt records identify the
other three channels. Healing spell effects, physical weapon damage and
triggered item effects keep their existing evaluation. The compiled talent
pipeline updates the matching part of generic damage for Two-Handed Weapon
Specialization, Darkness, Concussion and Shadow Mastery. General spell
modifiers cover every modeled school. [Client evidence and roster policy](../../data/canonical/forever/school_damage_review.json)

## Five level bands and the supported purposes

The roster policy enrolls all 28 specs. A single leveling row applies across
the four bands. Four rows follow the band starts 1, 10, 20 and 40. The
allocation represents that band's reference playstyle. The starter Mage,
Priest and pre-form Druid rows cover spells used within their band. The rates
are provisional because rank availability and the encounters change during
leveling. The archived level-59 Paladin Solo runs use their own talents,
equipment, recovery policy and equal-level opponents. Their cast logs confirm
the Holy workload. They give no verdict for these helms in the +2 group
workload.

The physical projections have no priced school-dependent spell-power channel.
This includes the Hunter and Rogue models. The healer projections price
Spell Power and Healing Power for healing. These projections have no modeled
offensive spell mix. Survivability gives zero points to school damage.
Protection Threat credits Holy. The transient damage and healing models
retain their own trigger and uptime evidence. [Roster and ability allocation](../../data/canonical/forever/school_damage_review.json)
· [Purpose definitions](../../data/canonical/forever/purpose_review.json)

At Pre-Raid, the compiler uses matching recorded school slopes for Balance,
Arcane, Fire, Frost, Retribution, Elemental and Affliction. The one-minute
benchmarks determine the relative channel weights and the existing grade
models retain their scale. A benchmark's incomplete school attribution remains
an unallocated generic slope. The source ledger keeps the outfits, talents,
targets, cap state, units and simulator revision. Enhancement and Destruction
retain reviewed rotations with incomplete matching alternative measurements.
Demonology uses the two published build profiles and both crafted glove
verdicts. [Benchmark ledger](../../data/canonical/forever/stat_advice_review.json)
· [Demonology evidence](forever-item-winners.md)

## Exact opposing swaps

Grand Crusader’s Helm (18718) gains 17 Holy damage, 65 Armor, 2 Stamina and
1 Strength against Foreman’s Head Protector (22223). It gives up 14 Spell
Power and 11 Intellect. These are the addon point changes in the offline
test with Foreman’s worn. The active fixture uses the disclosed modeled
talent ranks. The player’s exact current ranks and in-game results remain
open.

| Purpose | Level | Prior reference | Updated reference | Updated active |
| --- | ---: | ---: | ---: | ---: |
| Protection Threat | 59 | −2.150 | −2.150 | −2.695 |
| Protection Threat | 60 | +3.541 | +3.541 | +3.541 |
| Protection Survivability | 59 | +9.200 | +9.200 | +9.720 |
| Protection Survivability | 60 | +9.200 | +9.200 | +9.200 |
| Retribution Damage | 59 | −7.893 | +3.157 | −1.441 |
| Retribution Damage | 60 | −9.096 | −8.878 | −8.706 |

The level-59 Retribution reference credits both sides of the spell exchange
at 0.65 per point. The active fixture also gives up spell damage from
Champion of the Light’s Intellect conversion. The two one-minute level-60
Retribution marginal comparisons each favor Foreman’s by 5.2591 or 13.0274
Strength-equivalent points with the complete Holy, generic damage, Strength
and Intellect perturbations. These are small item projections of the
benchmark slopes at their recorded outfits. The separate Threat benchmark
favors Grand Crusader’s by 7.4884 Strength-equivalent points. The level-59
Threat estimate and its crit and mana assumptions remain qualified.
[Helm and benchmark fixtures](../../tests/fixtures/forever_item_winners.json)

Cloak of the Divine Storm (277205) trades 8 Strength for 8 Holy against
Shadewood Cloak (18328). The two recorded Retribution variants put the
trade on opposite sides of zero. The tooltip and owned comparator check
both rotations when the only changed magic stat is Holy damage. Balance’s
matched marginal weights favor Orphic Bracers (18337) over Green Whelp
Bracers (7386) by 3.6061 generic spell-damage equivalents. The installed
client’s Balance trait fallback remains qualified. Demonology’s Fire Imp
and Shadow Bolt gloves and the helmet holdout remain in the same exact-item
gate. [Held-out comparisons](../../tests/fixtures/forever_item_winners.json)

Cold and cached Compare preserve the exact worn helm, the scoring basis and
each purpose. Leveling Compare uses the verified active fixture. The compact
Pre-Raid Compare shows its existing default spec weights. The paired
Baganator 870 and Syndicator 293 replay restores the visible or hidden result
from the saved bag verdict for each swap. In the level-59 Protection fixture,
one direction gains Survivability and the reverse gains estimated Threat.

The arithmetic audit checks every school and both generic channels across
the supported reference, Solo, Damage, Threat, Survivability and healing
purposes, plus the published build replays and approved alternates. The
exact weekly gate tests the Holy and Shadow mutations with the published
Guide picks intact. The saved comparison generation changes with the
scorer model. The authored Guide grades and occurrence identities remain
the input to the Guide views. [Winner gate](forever-item-winners.md)
