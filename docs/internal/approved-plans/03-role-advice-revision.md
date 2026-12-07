# Refine Forever gear advice in the existing UI

## Presentation

- Use **Damage** for DPS, **Survivability / Threat** for tanks, and **Sustain / Throughput** for healers. Use these labels in the existing tooltip and detail sections. Keep the +2-level target assumption in expanded scoring evidence. Defer separate Single Target and AoE rankings.
- Keep Gear Guide, My Gear, and comparison tables at their current row heights and one-line layout. The primary verdict drives that line and the existing colored badge. Keep badge size, position, colors, and upgrade thresholds.
- In compact tooltips, keep the current spec order. Show **Solo** beneath the primary verdict only when it differs. At levels 58–59, an exact-item comparison can show **Pre-Raid at 60 (est.)** when it changes the advice. At level 60, Pre-Raid is primary. The existing first-equip forecast keeps its own cue.
- Keep comparison items, points, and reasoning in Alt and **Why this item**. Preserve the current verdict while a forecast runs. When it finishes, update the same hover in place and preserve its anchor and native lines.

## Scoring and rewards

- Use the existing +2-level combat assumptions for leveling DPS Guide rankings and personal Damage advice. Remove documented direct recovery credit, including Retribution’s flat Intellect value, and retain offensive conversions such as Champion of the Light. Solo retains the existing leveling weights and uses the final band for a same-level estimate at 60. Keep the existing tank and healer scoring purposes.
- Compare level-60 estimates against the best legal setup the player owns today. Evaluate every mutually exclusive leveling quest reward for each tracked spec across the current role purposes, Solo, and Pre-Raid, including rewards the player can already equip. Apply guaranteed rewards, exact copies, quantities, and paired-slot rules to each baseline.
- Reuse **Best reward** only when the complete choice set resolves, a unique meaningful current winner exists, and every other meaningful win agrees. On split results, use one short **Best for …** summary per relevant spec in the existing hover blocks. Filtered Guide results keep their choice-reward description. Solo and Pre-Raid estimates remain advisory. Show the vendor coin only after all relevant comparisons resolve without a plausible gear gain.
- Prefer explicit native tooltip percentages over equivalent raw ratings. Audit crit, hit, and caps across all 28 Forever specs, four leveling bands, and Pre-Raid, including ranged-hit gaps and leveling tank Threat crit. Use level-matched evidence for coefficient changes, qualify comparisons with insufficient evidence, and invalidate saved advice when the model changes.

## Verification and delivery

- Replay Magni’s Will versus Chivalrous Signet at 58, 59, and 60 with default and verified talents. Under default weights, Magni’s should lead for Damage and Pre-Raid. The Signet’s slight Solo edge and Holy value should appear in the relevant comparisons.
- Verify the labels, compact and Alt layouts, minimum-width rows, badge styling, stationary hovers, and stale callbacks. Exercise agreeing and split reward winners, ties, guaranteed rewards, missing stats, conditional gains, and Solo- or forecast-only wins.
- When implementation is authorized, resume the **same paused GPT‑6.2 Sol Max chat**. Run the Forever scoring audit and generated-data checks, commit to `codex/wow-forever`, and deploy that exact commit as a local Forever prerelease. Live acceptance stays with you.
