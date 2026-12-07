# Require reputable sources for Forever stat weights and priorities

I left the source standard implicit in the last draft. **Every stat priority and numerical weight used to justify a confident recommendation must be traceable to reputable Forever-specific evidence that applies to that spec, level, build, and activity.** This covers all nine classes, all 28 specs, four leveling bands, and Pre-Raid.

## Which sources qualify

| Question | Evidence required |
|---|---|
| **What stats should a player prioritize?** | Review current, named class-author guides from **Wowhead, Icy Veins, and Method** wherever they cover the spec and activity. Cross-check independently authored guidance where available. Record the author, revision, build, stated priorities, ties, caps, and exceptions. A guide placing Strength slightly above Agility supports an ordering. An exact exchange rate needs numerical evidence of its own. [Wowhead Retribution](https://www.wowhead.com/forever/guide/classes/paladin/retribution/stat-priority-pve-dps) · [Icy Veins Retribution builds](https://www.icy-veins.com/wow-forever/retribution-paladin-melee-dps-pve-stat-priority) · [Method Holy Priest](https://www.method.gg/wow-forever/class-guides/holy-priest/bis-gear-and-stats) |
| **How does the mechanic work in Forever?** | Use Blizzard’s Forever patch and hotfix notes, matching client data, and controlled combat-log measurements for server behavior. Verify talent conversions, attack channels, caps, and weapon interactions against the build being shipped. Reopen affected reviews when a hotfix changes the mechanic. [Blizzard’s Forever hotfixes](https://worldofwarcraft.blizzard.com/en-us/news/24315281/wow-forever-hotfixes-november-20-2026) |
| **How much is one stat worth relative to another?** | Use a reproducible Forever simulation, controlled measurement, or documented role formula. Record the original source, engine revision, gear, talents, rotation, target, duration, units, and baseline cap state. Trace imported addon scales back to their generating work. Count publications derived from the same simulator as related evidence. [WoWSims Forever](https://github.com/wowsims/forever) · [SixtySim methodology](https://sixtysim.com/method/) · [GearMatic’s scale provenance](https://www.curseforge.com/wow/addons/gearmatic/files/9737035) |

## How the evidence changes the addon

- Build a review record for every spec and supported purpose. Show the published priority, current shipped weight, proposed weight, source, and reason for adopting or retaining it. Trace the calculation through unit conversion and overrides to the value the shipped Lua actually uses. Keep editorial estimates identifiable per stat.
- Reproduce source conditions before applying a number elsewhere. Equal-level Solo, +2-level group Damage or Threat, tank Survivability, healing Sustain or Throughput, and level-60 Pre-Raid each need evidence for their own workload. Where published numbers leave a gap, run controlled gear swaps offline. SixtySim’s published leveling method, for example, explicitly models solo questing against equal-level enemies. [Leveling methodology](https://sixtysim.com/guides/paladin/leveling/method/)
- When reputable sources disagree, test what explains the difference. A talent, weapon speed, cap, or fight length can legitimately reverse the order. If credible assumptions still produce different winners, show **possible upgrade** and explain the deciding uncertainty. Reserve **Equip now**, **Best reward**, and verified **BiS** for decisions supported by the evidence.
- Apply the corrections to the packed Guide, leveling fallback, forecasts, and live comparisons against the player’s legal equipment setup. Preserve the meaning of badge thresholds and expire saved decisions from the old model.

## What the player sees

- **Bags and bank** show the equip verdict against worn gear even when the candidate is also **best owned**. Confirmed gains use the existing tier colors. Qualified possible gains can use gray. Cover native bags and Baganator’s saved personal-bank view.
- **Badge artwork** gets the tier color as a translucent tint across the whole spec glyph. Remove the colored backing and border. Start at **35% opacity** for live review. Clear the tint on button reuse so coins and forecast clocks retain their own appearance.
- **Tooltips and gear views** keep compact spec order and one-line list advice. Alt and **Why this item** name the displaced gear, signed change, and deciding stat or cap. Equip from Bags explains the exact copy. Compare Slot keeps its baseline and peers visible. BiS List retains slot-local ranks and the Modest floor.
- Completed advice is ready on rehover. A stationary forecast updates in place and preserves native tooltip lines. Gear changes refresh dependent advice in the background while independent badges stay visible.

## Acceptance and delivery

The implementation report must show **which weights came from which sources, which shipped values changed, which slot leaders or upgrade calls changed, and where evidence remains weak**. Passing arithmetic tests alone cannot close the audit. Verify real item swaps withheld from calibration across all 140 spec-and-level contexts, compare their independently expected outcomes with the shipped Lua and visible UI, and include the reported Paladin cases alongside other classes.

Run the Forever scoring, generated-data, strict Pre-Raid, Lua 5.1, badge, tooltip, and cached-view checks. On approval, archive the full plan and hand it to one **GPT‑6.2 Sol Max** implementation chat. That chat commits to `codex/wow-forever`, deploys the exact verified commit to your Forever client, and reports directly here. Live recommendation quality and badge appearance remain for your acceptance.
