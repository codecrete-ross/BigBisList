# Put group gear advice first in the existing UI

## What players would see

- **Gear Guide, My Gear, and comparison tables** keep their current layout, row heights, and one-line advice. The current group verdict drives that line and the existing colored item badge. Keep the badge’s size, position, colors, and upgrade thresholds.
- **Compact tooltips** keep the current spec order and styling. For leveling DPS, the first verdict is **Dungeon Damage**. Add **Solo** beneath it only when the verdict differs. At levels 58–59, an exact-item comparison can also show **Pre-Raid at 60 (est.)** when it changes the advice. Keep that estimate distinct from the existing first-equip forecast. At 60, Pre-Raid is primary.
- **Alt and “Why this item”** hold the named comparison items, points, and reasoning. A forecast that finishes during a hover updates the same tooltip in place, preserving its anchor and native lines. The current verdict stays visible while the forecast runs.
- **Quest choices** reuse the existing **Best reward** line for one clear winner. When different rewards win for different specs or purposes, use one short **Best for …** summary per relevant spec in the existing hover blocks. Solo and estimated Pre-Raid wins are advisory. Current group upgrades keep their existing badges. The vendor coin appears only after all relevant comparisons resolve without a plausible gear gain.

## Scoring and reward decisions

- Use the existing +2-level dungeon combat assumptions for leveling DPS Guide rankings and personal advice. Remove documented direct recovery credit from Dungeon Damage, including Retribution’s flat Intellect value, and retain offensive conversions such as Champion of the Light. Retain the existing leveling weights for Solo, including the final leveling band as a same-level estimate at 60. Keep tank and healer group purposes separate.
- Compare level-60 estimates against the best legal setup the player owns today. Evaluate every mutually exclusive leveling quest reward across current group, Solo, and Pre-Raid for each tracked spec, including already-equippable rewards. Apply guaranteed rewards, quantities, exact copies, and paired-slot rules to each baseline.
- Award **Best reward** only when the full choice set is resolved, there is a unique meaningful current group winner, and every other meaningful win agrees. A tie, a competing win, or unresolved evidence withholds the cue. Filtered Guide results retain their existing choice-reward description because the full reward set determines the winner.
- Prefer explicit native tooltip percentages over equivalent raw ratings. Audit applicable crit and hit channels and caps across all 28 Forever specs, four leveling bands, and Pre-Raid, including ranged-hit gaps and leveling tank Threat crit. Use level-matched evidence for coefficient changes and qualify comparisons where evidence remains insufficient. Invalidate saved advice when the scoring model changes.

## Verification and delivery

- Replay Magni’s Will versus Chivalrous Signet at 58, 59, and 60 with default and verified talents. With default weights, Magni’s should lead for Dungeon Damage and Pre-Raid, while the Signet’s slight Solo edge and Holy value remain visible in the relevant comparisons.
- Verify compact and Alt layouts, one-line fit at minimum widths, existing badge styling, stationary hover updates, and stale callback rejection. Cover agreeing and split quest winners, ties, guaranteed rewards, missing stats, conditional gains, and Solo- or forecast-only wins.
- Run the Forever scoring audit and generated-data checks. After offline verification, commit to `codex/wow-forever` and deploy that exact commit as a local Forever prerelease. Live presentation and reward acceptance remain pending in your client.
