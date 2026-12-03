# Warm Forever at login, speed up quest badges, and tighten tank gear

## Startup warmup

- At the first world entry after login or `/reload`, prepare all five Forever data views across both modes. That’s seven requests: Gear Guide, My Gear, and Wishlist for Leveling, plus Upgrades, By Slot, My Gear, and Wishlist for Endgame. Start with the remembered view, then the rest of its mode, then the other mode. Preserve the player’s selections and filters.
- Share one verified ownership and access snapshot. Restore valid saved results before scoring, and use the same requests for startup and navigation. Run one hidden preparation at a time under the existing **0.5 ms background budget**. Opening a view promotes its existing request and shows any finished Guide slots while the rest complete.
- Refresh affected work when facts change. Keep the Guide’s slot-level repair, save settled results atomically, and stop the startup worker when the queue settles. Repeated world-entry events leave it idle.

## Quest reward icons

- Give visible quest rewards their own request through the shared dispatcher. Run it ahead of startup and storage work, even when the BigBiSList window is closed. Reuse the warmed ownership and spec contexts, request missing reward data promptly, and coalesce duplicate updates for the same quest and choices.
- Show an individual upgrade badge as soon as its comparison and any required guaranteed rewards are resolved. Keep **Best reward** and the **gold coin** gated on the complete choice set. The coin still requires known quantities and prices and no plausible gear gain across tracked specs. Recheck the quest and row bindings before publishing so a late callback can’t mark a different reward.

## Tank armor

- Apply the rule to the eight body armor slots. **Protection Warriors and Paladins** get Mail through level 39 and Plate from level 40. **Feral tanks** get Leather. Cloaks, shields, jewelry, weapons, and relics keep their existing eligibility. Keep actual worn gear available for factual comparisons.
- **15% is low for an armor-tier exception.** Use the existing orange upgrade cutoff: at least **12 points and 30% in scored Threat** over the best legal owned Plate setup. Require a resolved Plate comparator, a gain over the current setup, and no Defense warning. Present qualifying Mail only as **Threat** advice. Keep it out of default tank rankings, equip badges, and the universal **Best reward** cue. [Existing upgrade thresholds](D:/codecrete-dev/BigBisList/ForeverGearRating.lua:3911)
- Apply the rule in both live recommendations and generated data. Preserve the level-39 upper bound for normal Mail recommendations in the packed Guide. Review replacement Plate waists from committed source evidence for both Protection specs, whose current Pre-Raid Waist lists contain only Cloth or Leather. Regenerate the Forever payloads, update affected ranking approvals, and invalidate saved advice from the old policy.

## Verification and delivery

- Replay login and reload with the window closed in both modes. Verify all seven requests settle, opening mid-warmup reuses the same request, and matching saved results produce zero candidate scans and scoring calls. Report readiness, click-to-content time, and frame cost at 60 and 20 FPS.
- Replay a quest panel opening during a busy warmup and storage queue. Verify ready badges publish without a hover, and measure addon processing separately from time waiting for WoW item data. Cover late prices and guaranteed rewards, duplicate updates, and switching quests before a callback returns.
- Test all three tank specs at levels 39, 40, and Pre-Raid. Cover Mail just below and at the Threat cutoff, unresolved comparisons, unchanged non-body slots and offspecs, and old-cache invalidation. Run the focused Forever checks, generated-data verification, and strict Pre-Raid coverage.
- Commit the verified build to `codex/wow-forever` and deploy that exact commit to your Forever client. Live acceptance stays with you.
