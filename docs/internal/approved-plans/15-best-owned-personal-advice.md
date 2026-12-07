# Compare personal gear advice against the best item owned for each spec

With Protection gear equipped, Retribution’s tooltip for **Scarlet Bonebreaker** should say **Pre-Raid possible downgrade**. In the level-60 replay, Alt should name **Flameslash Crescent (bags)** and show **−106.4 points**. Today, adding Bonebreaker to a bag changes the headline to **possible upgrade, +163.8 points** against Energetic Rod and Petrified Bark Shield. The scorer already found the Crescent. The bag tooltip displays the wrong comparison, and the BiS List independently requests the wrong one. [Bag replay](D:/codecrete-dev/BigBisList/build/bonebreaker-investigation/held-hypothetical.log) · [BiS List replay](D:/codecrete-dev/BigBisList/build/bonebreaker-investigation/shortlist-row-control.log)

## What players see

| Where | Comparison to show |
|---|---|
| Item tooltips and personal advice in Gear Guide, BiS List, Upgrades, and Wishlist | Use the best legal gear owned for that **spec, purpose, and slot** across equipment, bags, and the last scanned personal bank. The compact verdict, Alt details, and **Why this item** agree on the comparison item and signed change. |
| A bagged or banked item that wins for a spec | Show **Best owned**, qualified when the evidence is uncertain. Keep its earned spec badge. Alt can separately show **vs Equipped** and the gear it would replace. A weaker stored item can show that secondary comparison in Alt while its main verdict identifies the stronger owned item. |
| Equip from Bags, My Gear equip actions, and Compare Slot | Equip actions show the change against what the player is wearing, including required partner pieces. Compare Slot uses its pinned reference and honors a replacement the player selects. |

## Implementation

- Make the comparison basis explicit when preparing each verdict. Use that same decision for the headline, color, displaced items, points, and stat explanation. Apply this across all 28 specs and their supported purposes, including Solo and forecasts. Preserve compact spec order, one-line list advice, and published Guide ranks.
- Route personal BiS List rows through the existing owned-item comparison. Apply the active or reference talent build before selecting the scoring purpose. Evaluate weapons, rings, and trinkets as legal pairs with the other worn slots held fixed. While relevant inventory facts are unavailable, show the existing pending state.
- Treat a bag, bank, or matching shortlist entry as the exact copy owned. Actual loot, vendor, auction, and quest offers evaluate the additional copies being offered. This preserves the case where one ring is already best owned and a second copy would improve the other finger.
- Version the saved **formatted advice** and refresh affected prepared Wishlist text. Reuse valid scores, shortlist ranks, and saved positive and negative badge decisions. Opening the Guide or hovering an item stays optional for bag badges.

## Acceptance and delivery

- Replay Bonebreaker as an unowned link, loot offer, bagged copy, banked copy, and BiS List row. Verify the compact and expanded verdicts on first display, rehover, and reload. Cover the ring that currently flips from **−2 vs best owned** to **+5 vs equipped**, plus off-spec belts, a genuine bag winner, a qualified winner, and paired weapons. [Ring replay](D:/codecrete-dev/BigBisList/build/bonebreaker-investigation/ring-control.log)
- Switch spec, purpose, and equipment while a tooltip is open. Verify that the displayed item, points, and reasoning update together. Restore a cache from the previous build and verify that every still-valid earned badge appears on its first eligible draw in native bags and Baganator with zero repeated badge comparisons.
- On approval, archive the plan verbatim and record the revision to Plan 13’s worn-first tooltip behavior in an ADR. One **GPT‑6.2 Sol Max** implementation chat will run the focused tooltip, badge, comparison, cache, Lua 5.1, and Forever prerelease checks, commit to `codex/wow-forever`, deploy that exact commit, and report back here. Live acceptance stays with you.
