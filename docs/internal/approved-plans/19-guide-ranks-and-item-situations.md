# Give each Endgame pick one guide rank and show only the situations that apply to it

I dropped the worked examples and verification details from the last revision. That was a mistake. I’ll carry the full plan forward as we revise it.

## What we verified

**Lionheart Helm has no set bonus.** I reproduced your screenshot through the installed Guide’s hover callback. Its ranked Wowhead row says **Single target**. The same helm also appears in Wowhead’s *4-set Soulforge* and *6-set Soulforge* outfits, where other pieces supply the bonus. A separate Icy Veins outfit includes it in an Unsealed Wrath build. The tooltip gathers labels from every entry mentioning the helm, which is how it ended up showing **Single target**, **Set bonus**, and **Build or rotation** together. A Wowhead-only replay still produced the false **Set bonus** label. [Lionheart Helm](https://www.wowhead.com/forever/item=12640/lionheart-helm) · [Wowhead’s Retribution helm comparison](https://www.wowhead.com/forever/guide/classes/paladin/retribution/bis-gear) · [Installed tooltip lookup](<G:/Battle.net Games/World of Warcraft/_forever_/Interface/AddOns/BigBiSList/UI.lua:5991>)

This extends beyond Lionheart. With Alliance selected, I checked 2,593 exact-item Wowhead ranked entries across all 28 specs. The item-wide lookup added a condition absent from the ranked row in **220 entries across 14 specs**. Stalwart Helm reproduced the same problem. Soulforge Greathelm provides the positive control: its own recommendation explicitly depends on completing the four- or six-piece bonus. [Soulforge Greathelm](https://www.wowhead.com/forever/item=226976/soulforge-greathelm)

The color issue has a separate cause. The **Rating** cell prints Wowhead’s grade above the addon’s reference-model grade, then uses the model grade to color both lines. That makes Wowhead’s **Great** white on Soulforge Greathelm and green on Mask of the Unforgiven. [Installed rating renderer](<G:/Battle.net Games/World of Warcraft/_forever_/Interface/AddOns/BigBiSList/UI.lua:6283>)

## What players will see

**Wowhead supplies the only visible rank for a published Endgame pick.** Rename the column **Guide rank** and identify Wowhead once in the header tooltip. Use the same authored grade in BiS List, Guide and item hovers, **Why this item**, and Compare. Keep the addon’s reference grades, slot ranks, and percent-of-best figures internal.

| Item | Guide rank | Condition beneath the item name and in its Guide hover |
|---|---|---|
| Lionheart Helm | **BiS** · gold | Single target |
| Stalwart Helm | **Near BiS** · purple | Multiple targets |
| Soulforge Greathelm | **Great** · blue | Soulforge 4- or 6-piece bonus |
| Black Dragonscale Helm | **Great** · blue | No condition on the ranked entry |
| Mask of the Unforgiven | **Great** · blue | When you need hit |
| Eye of Rend | **Good** · green | No condition on the ranked entry |

- Leave the condition line empty when the guide gives none. Use white for **Option** and **Alternative**. Give unranked outfit pieces and addon-generated alternatives a muted descriptive label. Keep qualifications such as *against Undead* or *with two set pieces* visible in words. Item names retain their native quality colors.
- **Personal advice still answers what to equip.** A tooltip can show **Damage possible upgrade** and explain the uncertainty. Alt, **Why this item**, and Compare can name the displaced gear, identify the best-owned or worn baseline, show the signed change, and explain the deciding stat or cap. A low or unavailable model score leaves the published pick, grade, and color intact.
- Keep the list slot-first and preserve the author’s order within each slot and situation. Replace the inactive **Stat rank** selector on the published list with **Guide order**. The installed list already bypasses that selector. [Installed ordering logic](<G:/Battle.net Games/World of Warcraft/_forever_/Interface/AddOns/BigBiSList/UI.lua:6883>)

## Fix how situations reach tooltips and badges

- **Bind the Guide hover to the exact recommendation being hovered.** Carry its source entry, item variant, slot or paired position, spec, tier, and applicable faction through compact, Alt, and deferred refresh. The row, item-icon hover, and rank-cell hover should agree. Compare must retain the selected recommendation when opened from a Guide row.
- **Keep outfit membership as outfit information.** Lionheart can appear in a four-piece Soulforge outfit and still show only **Single target** on its ranked row. An outfit detail can say which outfit uses it. Show a personal set effect when a legal before-and-after comparison establishes one. For example, if equipping an off-set helm would break the player’s four-piece bonus, name the bonus they would lose.
- For bags, bank, rewards, and Compare opened directly by slot, use item-specific guide evidence for the applicable spec and circumstances. Preserve genuine published build splits and the existing eligibility rules for situational badges. Outfit titles alone cannot create a personal situation icon. Keep potential uses available internally so a later gear or encounter change can refresh the right badge.
- Include the recommendation identity in cached hover results and deferred callbacks. Moving between two entries for the same item must refresh the reason, even when their item links match. Expire affected saved presentation data on upgrade.

## Verification and delivery

- Replace the existing check that requires two stacked grades. Verify the **actual text and color** of the helm rows above. Change or remove the model score and confirm that the visible guide rank, color, and source order stay correct. Exercise both densities, minimum width with the inspector docked, scrolling, recycled rows, and cached reload. [Existing rendered-row assertion](D:/codecrete-dev/BigBisList/build/forever-readiness/tests/replay_forever_published_bis.lua:88)
- Replay Lionheart’s ranked row and both outfit entries through compact and Alt hovers. Cover Stalwart’s multiple-target reason, Soulforge’s real set thresholds, Mask’s hit condition, and Bloodseeker’s documented multiple-target use. Switch between same-item entries during a pending refresh. Verify stationary updates, native tooltip lines, restricted-layout fallback, and first-draw badge restoration.
- Extend the all-spec published-guide check to catch a condition leaking from an outfit into a ranked row. Retain coverage for missing picks, exact variants, both paired positions, situation filters, source order, and cold and cached views.

On approval, archive this full revision and return it to the [existing GPT‑6.2 Sol Max guide implementation chat](thread://01a22e39-fa43-7463-9ed4-d4ef65b89ef0?hostId=local). That chat owns verification, commits to `codex/wow-forever`, deploys the exact verified local prerelease, and reports back here. Live color, readability, and hover acceptance remain with you.

