# Big BiS List 0.15.0

Addon behavior changes in the 0.15.x releases, newest first. Each section describes changes introduced in that version.

## 0.15.0 - 2026-11-24

- Added earlier-tier recommendations for catch-up gearing, enabled by default in Upgrades and optional in BiS List, while keeping the selected tier as the gearing goal.
- Restored directly clickable tier choices with a Target tier label and a separate Live marker.
- Added Compare slot with equipped, bag, and cached bank items, selectable references, local specialization choices including Cat DPS and Bear Tank, and recommendations from Pre-Raid through Sunwell. Returning restores the original results and position.
- Compare slot stays accessible while scrolling Details. Comparison lists support guide-based ordering, sortable columns, and an Owned gear filter.
- Guide comparisons now explain higher, lower, equal, setup-dependent, or unresolved ratings and identify the supporting tier. Source-table positions no longer imply item strength.
- Replaced Upgrades only with Upgrade candidates, Higher guide rating, and All recommendations, preserving existing workspace preferences.
- Details, Wishlist, and tooltips now show specific later recommendation roles, including gaps and reappearances, without treating an absent recommendation as an expiration date.
- Improved equipment comparisons for unranked gear, paired slots, duplicate equipped items, two-handed weapons, and supported alternatives in bags or cached bank contents.
- Details now shows hoverable acquisition tokens and quest-starter items, their required quantities, and recorded drop rates for each source. Unknown rates remain explicit, and long source lists use paging.
- Corrected the Naaru Belt of Precision quest rewards to appear under their required Botanica and Mechanar activities instead of the Tempest Keep raid filter.
- Reorganized the gearing workspaces around Upgrades, By Slot, Gear Guide, and Equipped. Use the equipment slot picker to browse a specific slot and the Upgrades view to see prioritized actions.
- The spec and level selectors resume following your character when the selected value matches the live value. The level selector keeps a stable label while showing your chosen preview level.

### WoW Forever

- Tanks compare survival and threat against separate owned options. Healers compare sustained healing and throughput; advice names the purpose and the item it improves on.
- Gear Guide and quest choices retain useful purpose-specific alternatives. Leveling tank comparisons use dungeon enemy assumptions, while level-60 tank swaps warn when they lose the supported raid-boss Defense reference.
- Gear refreshes recover after item or inventory errors. Missing item stats stop retrying indefinitely, and unchanged tooltip content no longer triggers repeated rebuilds.
- Restored recommendation-strength colors, consistent item rows for equipped gear and actionable rewards, readable calculation symbols, and consistent points terminology.
- Calibrated specialization rankings against published stat weights, including Rogue Agility, Warrior weapons, caster spell schools, healer sustain, and mana recovery while leveling.
- Fixed personal talent, enchant, and random-property comparisons on client 1.60.1.71037, and applied updated class equipment restrictions.
- Corrected fractional Hit, Crit, Haste, Expertise, Defense, Dodge, Parry, Block, and flat weapon damage contributions. Hit and Expertise upgrades now account for the equipped loadout and passive talents.
- Comparisons qualify swaps whose value changes between the supported build or encounter assumptions. Pre-Raid guide choices and their stat rankings use the same reference calculation.
- Gear advice shows what you gain and give up from a swap. Hover for stat changes, and open Rank and calculation in Details for the score breakdown. Comparisons identify when a set bonus, Hit cap, item effect, or fight length affects the result.
- Ordinary bag tooltips explain the active spec’s trade-off and keep a verdict for every spec. My Gear names upgrades in your bags or bank, distinguishes your best owned gear from its Guide rank, and updates open Details when scoring finishes.
- Updated Whiteout Staff, Crackling Staff, and Channeler's Ring to their corrected Forever stats.
- Added a separate Forever client build with isolated saves and race- and faction-aware Leveling and level-60 Pre-Raid recommendations for 28 profiles.
- Leveling groups obtainable gear by activity and shows next quest steps. Acquisition details show quest progress, eligibility, and separate routes, with waypoint actions for verified Forever destinations.
- Gear Guide and item tooltips use the same reference ranks for each spec, activity, and level. Verified faction routes determine which items enter the pool. Common and Poor gear can earn a rank.
- Item tooltips mark ties, projected exact rolls, and unresolved effects. Above-level items show estimates against the best gear you already own at the first usable level, including items in your cached bank.
- Compare Slot labels ranks for the equipped setup. Details shows tier ranges, the first level a stronger option appears, and the largest stat gains and losses. Current swap estimates can use active talents where supported.
- Quest reward tooltips show which choices serve each spec and activity. Acquisition badges highlight upgrades in loot, quest rewards, auctions, bags, and bank. A quest with no gear upgrade can mark its highest-value vendor reward.
- The Forever window uses the game’s title, portrait, and Close button. Settings returns to the item or comparison you were viewing. Compare slot names the screen its Back button will open.
- Forever Upgrades and BiS List show Pre-Raid targets while your full results are prepared. Leveling Gear Guide keeps the item under your pointer while personalizing its recommendations.
- Gear comparisons account for a shield and its best owned weapon partner, including weapons from your last bank visit. Stoneslayer includes its reviewed bonus against Earth Elementals and its Archaedas drop in Uldaman.
- The Forever minimap button works with Leatrix Plus button collection.
