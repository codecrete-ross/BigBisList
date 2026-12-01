# Fix school-specific damage scoring across all Forever specs

**Protection counts Holy damage for threat.** I replayed Grand Crusader’s Helm against an equipped Foreman’s Head Protector using the stats saved by your G-drive client. At level 60, Protection favored Grand Crusader’s for both Threat and Survivability. Its **+17 Holy damage** contributed to Threat, and its **65 extra armor and 2 extra Stamina** contributed to Survivability.

I also found a definite bug. At level 59, Retribution gave the **+17 Holy damage zero credit** while counting Foreman’s **+14 generic spell power**. At level 60, Retribution counted both bonuses, but the reference build favored Foreman’s after including its 11 Intellect. These replays establish what the scorer does. Your exact live tooltip and talent setup still need to be matched.

## Scoring changes

- Audit **Holy, Fire, Frost, Nature, Shadow, and Arcane** across all 28 specs, all five supported level bands, and each supported build and purpose. Trace each bonus from the item through the score the player sees.
- Give a point of matching-school damage the same contribution as a point of generic spell damage **on the same eligible spell**. Weight the whole item using the build’s actual abilities, talents, and rotation. Apply that rule to Paladin threat and damage, mixed-school casters, and hybrids. Keep healing, physical attacks, and conditional item effects distinct.
- Correct the missing leveling weights and the alternate-rotation check that currently varies generic spell damage while leaving Holy fixed. Use build-matched measurements for disputed winners. Where the evidence permits either helm to win, show the deciding tradeoff in the existing comparison details.

## Acceptance and delivery

- Replay both helms in both swap directions for **Protection Threat, Protection Survivability, and Retribution Damage**, at 59 and 60. Verify the worn and best-owned comparisons, normal and Alt tooltips, Compare, and bag badges on cold and cached runs. Old saved scores must expire.
- Verify independent examples beyond Paladin, including Balance’s Arcane/Nature split and Demonology’s opposite Fire and Shadow glove winners. Deliberately suppress a relevant school and require the weekly winner check to catch it even when the published Guide picks still match.
- Treat this as a **Plan 18 scoring follow-up** on the integrated Plan 19 branch. Its implementation chat owns the generated-data checks, packed Guide replay, hosted FullData comparison, and verified local prerelease installation on the Windows G drive. In-game acceptance stays with you.
