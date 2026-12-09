# Plan 28 — Stat priorities, Top 3 per slot, and pre-raid dungeon targets

Start from the verified Plan 27/27a installation. All three features use packaged guide data, known ownership, and valid saved advice. **Opening, filtering, expanding, or restoring these views must enqueue zero personal gear comparisons**, including on a cold cache.

## Stat priorities under the class and spec selectors

- Put the priority line directly beneath the selectors and above the BiS List in both Leveling and Pre-Raid. Show the selected build or purpose, the ordered stats or priority groups, and any threshold that changes their order. Protection’s Threat and Survivability selections should give visibly different guidance.
- Add **Spec guide** beside the line. Expand it in place to explain the relevant caps, weapon or talent choices, set conditions, and linked chase items. For the active character, show verified current values beside applicable targets. Browsing another class or encountering an unreadable stat still gives the player the full reference guide. Closing it returns to the selected gear row and scroll position.
- Build the display from the existing reviews for all 28 specs. Follow the established Wowhead source policy and attribute build-specific guidance. Most leveling source records link to a guide without supplying an ordered list. Use the reviewed leveling checkpoints and source text for those cases. Where the evidence supports a gearing rule rather than an exact order, display that rule. [Stat advice records](</Users/kehlankrumme/Documents/Big BiS List/data/canonical/forever/stat_advice_review.json>) · [Published-guide source policy](</Users/kehlankrumme/Documents/Big BiS List/docs/internal/approved-plans/18-wowhead-build-scoring-and-weekly-winners.md>)

## Top 3 per slot

- Add an optional **Top 3 per slot** control to By Slot in **both Leveling and Pre-Raid**. Default to the full list and remember the choice per character and mode. Put the worn item or pair in each slot heading. Keep the normal columns, acquisition action, and Compare.
- Choose up to three distinct eligible picks after applying the active filters. Use the packaged guide for the selected level while leveling and published guide order in Pre-Raid. **Fill vacancies from the existing packaged rankings**, labeled *Addon alternative*. For example, Retribution’s two published librams can be followed by a third packaged alternative. Show fewer when the package has no eligible third item.
- Preserve exact variants, authored grades, and conditions such as **Soulforge Spaulders · BiS – Set**. At a tied cutoff, show how many additional picks are tied and let the player expand the slot in place. Preserve the player’s sort for display and the full catalog search for exact item lookups.

## Pre-raid dungeon summary

- Add **Dungeons** to the Pre-Raid BiS List view selector. Each dungeon row shows **how many distinct slots offer a better guide-ranked target than the gear you own**, followed by its leading named targets and bosses or quests. Sort by slot count, then best guide rank, then dungeon name. Opening a dungeon shows its qualifying items and routes.
- Count confirmed boss drops, trash drops, and **quest rewards that require that dungeon**. Count each slot once per dungeon across multiple items or routes. Evaluate both legal ring or trinket positions and respect unique-equipped restrictions. Use all known eligible equipped, bag, and verified bank copies even when a display filter hides one.
- An owned equal-or-better guide pick satisfies that position. An unranked owned item, unresolved variant, or unknown condition gets an **unconfirmed** result. Only a demonstrably better published rank contributes to the count. The Top 3 display limit does not truncate the dungeon calculation.

## Implementation, proof, and delivery

- Reuse the existing guide packs, exact item identities, acquisition routes, ownership records, and saved-advice reader. Generate any missing display indexes offline. A cache miss draws the guide immediately and leaves personal advice unavailable. Ordinary item or ownership events update affected fields. **Compare** retains its explicit player action.
- Exercise all 28 specs across the four leveling bands and Pre-Raid. Replay cold opens, unchanged reloads, spec and purpose changes, filter clearing, ties, paired slots, bank updates, and missing or late facts through the actual controls. Check the first draw, intervening updates, settled display, and Back navigation. Inject a score-on-cache-miss, a duplicate dungeon slot, and a lost set condition. Each must fail its own check.
- Carry the new controls into Plan 27’s packaged code and UI coverage gates. Measure comparison requests, queued jobs, actual scores, and writes independently. Verify first-draw cached advice, the 100 ms saved viewport at 60 FPS, ordinary frame budgets, and ten settled minutes with zero recurring work.
- On approval, archive the plan verbatim and assign one GPT‑6.2 Sol Max implementation chat. After the verified Plan 27 handoff, qualify the exact candidate locally and in hosted FullData, rehearse rollback, and verify the G-drive installation under the ordinary player account. In-game acceptance stays with the player.
