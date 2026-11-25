# Changelog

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

## 0.14.0 - 2026-09-05

- Reorganized the window around character context and task tabs, with a phase chooser that marks live content and nearby Current Spec and Current Level controls.
- Added Comfortable and Compact table densities, clearer utility icons, vertically centered rows, persistent selection, and one combined Source column for acquisition information.
- Moved advanced filters into a pop-out that preserves list space. Each workspace keeps its own filters, with removable filter chips, clearable search, and accurate reset behavior.
- Reworked Details with fixed item identity and actions, readable acquisition steps and requirements, alternative routes, and aligned phase rankings. Sections start expanded and remain collapsible.
- Kept Details beside the list at supported window widths, with Back to list when the screen is too narrow, and improved toolbar wrapping and scroll restoration.
- Added collapsible list sections and activity grouping for Upgrades and Wishlist. Wishlist rows now show concise relevance summaries, with complete rankings in Details.
- Rebuilt My Gear as a two-column equipment overview with direct Find upgrades actions and explicit empty or two-handed slots. Enhancements has an All, Gems, Enchants, and Consumables switcher and distinguishes unused alternatives from missing enhancements.
- Made item icons and informational cells open Details consistently, with wishlist stars, item action menus, and Undo for hiding or removing saved items. Shift-click linking and Ctrl-click preview remain available.
- Organized Settings into Appearance, Tooltips, and Hidden Items. Ownership feedback distinguishes unchecked bank contents, and tooltip details expand with Alt while hovering.
- Replaced ambiguous future-use counts with clear, phase-specific recommendation text.

## 0.13.0 - 2026-09-04

- Updated compatibility for the TBC Anniversary 2.5.6 client.
- Pre-Raid recommendations now follow the live content phase while preserving earlier gearing paths and manually selected raid tiers.
- Raid selectors and ranking labels use stable content names so historical phase numbering does not confuse progression.
- Refreshed gearing and enhancement recommendations, including Phase 3 epic gems with rare budget alternatives and recipe requirements.
- Corrected phase availability for Season 3 gear, vendors, recipes, and token exchanges across gearing views, tooltips, and Wishlist.
- Added the Phase 3 Mark of the Illidari purchases for bundles of ten Haste or Destruction Potions, including their reputation requirements.
- Existing leveling recommendations now respect verified item class restrictions.

## 0.12.3 - 2026-09-04

- No addon behavior changes.

## 0.12.2 - 2026-08-29

- No addon behavior changes.

## 0.12.1 - 2026-08-29

- No addon behavior changes.

## 0.12.0 - 2026-08-26

### Added

- Separate Endgame and Leveling content modes with mode-specific tabs and saved
  views. Existing character selections carry forward into the appropriate mode.
- Vendor and token turn-in details now show seller, location, cost, faction,
  reputation, and where required tokens come from.
- Tables adapt their columns when the window or item inspector changes width.
- Wishlist rankings span every phase and relevant spec across the expansion.

### Changed

- Leveling recommendations cover more items and acquisition sources, with
  improved acquisition filtering and fallback recommendations.
- Item details retain more complete stats, sockets, weapon information, and
  effects when an item appears in multiple sources.
- Tier 6 is recognized as the live phase beginning August 27, 2026 at 22:00 UTC.

### Fixed

- Vendor routes prefer complete purchase details and keep the selected
  acquisition path consistent across rows, filters, tooltips, and inspectors.
- Resizing the window and adjusting the layout reuse displayed rows for smoother
  refreshes.

## 0.11.0 - 2026-06-17

### Added

- Computed leveling recommendations with race-aware scoring and fallback item
  names and quality for additional recommended items.

### Changed

- Leveling recommendations suppress invalid projectile and relic rows while
  preserving valid ammo for ranged-weapon classes and hunter quiver support.
- Leveling recommendations cap at level 69 so level-70 raid and endgame items
  stay out of the leveling view.
- `/bbl status` reports both guide-backed leveling rows and computed leveling
  recommendations.

### Fixed

- Recommendation-only detail titles use fallback item quality.
- Unknown race filtering matches generic leveling recommendations without also
  matching race-specific alternatives.

## 0.10.0 - 2026-06-14

### Added

- Leveling gear recommendations with a dedicated Leveling phase view, level
  filtering, source notes, ownership state, wishlist actions, and item details.

### Changed

- Leveling mode uses compact arrow and numeric level controls clamped to 1-70.

## 0.9.1 - 2026-06-14

### Fixed

- Scrolling no longer rebuilds visible rows and hitches during item-list
  navigation.

## 0.9.0 - 2026-06-14

### Changed

- Class and spec selection re-detects the current character on addon load and
  reload while preserving other saved filters.
- Spec detection retries when talent information becomes available after login.

### Fixed

- Druid Feral Combat talent detection selects the Feral DPS list instead of
  another Druid spec.
- Owned-upgrade filtering follows the actual-upgrade planner mode without a
  separate owned-upgrade toggle.

## 0.8.0 - 2026-06-09

### Added

- Multi-select filters for source context, including cost, vendor, zone, and
  reputation where source details are available.
- Actual-upgrade filtering on the upgrades tab to focus on items that improve
  over equipped or already owned items.

### Fixed

- BiS labels preserve top-choice variants such as threat, mitigation, raid DPS,
  and personal DPS while keeping alternatives classified separately.

## 0.7.0 - 2026-06-08

### Added

- Source and zone filters reflect the selected content phase more accurately.
- Lower addon memory use and delayed rendering of views until they are needed.
- First-run class and spec selection uses the current character when saved
  selections still have their initial values.

### Fixed

- Items primarily acquired through PvP can also show raid token turn-in routes
  in their acquisition summaries.

## 0.6.0 - 2026-06-06

### Added

- Phase views distinguish the active content phase from future phases.
- Character selections and current addon state are saved independently for
  each character.

## 0.5.0 - 2026-06-01

### Added

- Quest rewards gated by raid drops show their quest-starting items, including
  tooltip matches and acquisition-phase and source filtering.

### Changed

- Tooltip summaries remove duplicate matches, group weapon slots, and collapse
  consecutive phase ranges where rank is unchanged.
- ALT tooltip expansion shows the full grouped summary.

### Fixed

- Quest reward chains show the appropriate starters for Ancient Petrified Leaf,
  Heart of Hakkar, Eye of C'Thun, The Phylactery of Kel'Thuzad, Magtheridon's
  Head, and Verdant Sphere.
- Hunter BiS lists no longer repeat identical weapon and waist entries.

## 0.4.0 - 2026-05-29

### Added

- Applied enhancement status shows which recommended enhancements are already
  on equipped gear.
- Drop-source filters distinguish raid, heroic dungeon, ordinary dungeon, and
  other drops.

### Changed

- Item tooltip matches prioritize the player's spec, and tooltip spec filters
  default to all enabled.
- Enhancement views use clearer wording and acquisition badges, with expanded
  enchant source details.

### Fixed

- Crafted item availability and enhancement acquisition badges reflect their
  acquisition routes more accurately.

## 0.3.0 - 2026-05-28

### Added

- A dedicated addon icon and minimap launcher support compatible minimap-button
  managers while retaining the saved button position and visibility.

### Changed

- Tooltip spec settings use an improved layout.
- Source filters offer sources available for the current selection and reset
  unavailable choices when the view changes.

### Fixed

- Consumable recommendations distinguish alternatives more accurately.

## 0.2.0 - 2026-05-28

### Added

- Tooltip settings select exactly which class and spec matches appear.
- Tooltip summaries group repeated matches by class, spec, and slot, with ALT
  expansion for full details.

### Changed

- Gear, planner, source, reputation, and access-path displays handle more item
  and acquisition cases.
- BiS annotations stay on primary item tooltips to avoid interfering with
  comparison and auxiliary tooltips.

### Fixed

- Addon tooltip errors no longer interrupt other tooltip updates.
- Spec filter headings align class labels with their All/None controls.
- Source and reputation details are more consistent across acquisition filters
  and access checks.

## 0.1.0 - 2026-05-27

### Added

- TBC Anniversary BiS browser for class, spec, phase, and slot lists.
- Gear, planner, enhance, wishlist, and settings tabs.
- Item tooltip integration with selected-spec ordering and ALT expansion.
- Minimap button and slash commands: `/bbl`, `/bigbis`, `/bbl status`,
  `/bbl settings`, and `/bbltest`.
- Bank item tracking after opening the bank, plus saved wishlists and ignored
  items.
- Gem, enchant, consumable, and leveling references.
- Acquisition paths for drops, vendors, quests, crafted items, token turn-ins,
  reputation gates, profession gates, and tradeable alternatives.

### Fixed

- BiS lists classify weapon, off-hand, two-hand, ranged, ammo, quiver, and relic
  slots and preserve Best, ranked, PvP, situational, and unrealistic rank groups.
- BiS lists omit duplicate entries, and consumable and leveling labels are
  easier to read.

### Known Limitations

- Planner priority is heuristic and not simulation-backed.
- Leveling references are guidance, not a full route.
- Bank ownership requires opening the bank once per character.
