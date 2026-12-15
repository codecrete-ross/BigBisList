# Plan 34 — Endgame Guide and Personal Equipment Redesign

## 1. Objective

Redesign Big BiS List around two complementary responsibilities.

- **The guide tells you what to pursue.**
- **The comparison engine tells you what to wear.**

Make published guide recommendations the default Endgame browsing experience. Retain the full personal comparison engine, universal item advice, addon-generated alternatives and equipment optimization capabilities.

Eliminate unnecessary background calculations, delayed tooltips and equipment-switching lag without sacrificing recommendation accuracy or responsiveness.

Begin immediately alongside existing development. Deliver improvements incrementally.

## 2. Fix tooltip correctness and performance first

### Confirmed regression cases

The installed `6500562e` package reproduced the reported Retribution bracer behavior using seven equipped Soulforge pieces.

| Item | Published recommendation | Controlled personal result |
|---|---|---|
| Soulforge Bracers | BiS for set bonus | Downgrade |
| Spike Crested Bracers | Great when additional hit is needed | Best owned |

In the controlled replay, replacing Soulforge retained the six-piece bonus and favored Spike Crested by 19.9 points. With exactly six Soulforge pieces, the comparison reversed and favored Soulforge by 8.7 points.

These are controlled results. The player's exact loadout and applicable mechanics require independent verification.

Additional confirmed problems include:

- A completed personal comparison withheld from display for approximately 800 ms.
- Existing installed-package replay measurements showing first-visible tooltip delays reaching 4.1 seconds.
- Six equipment-change events spread across separate frames causing six inventory rebuilds, six scoring invalidations and six advice preparation requests.
- 143 conditional published BiS recommendations across 15 specs requiring consistent presentation.

### Unified tooltip presentation

Keep published recommendations first, followed by personal advice.

An illustrative equipped Soulforge tooltip would read:

> **Retribution**  
> **Guide BiS** · Set bonus  
>  
> **Your gear**  
> Equipped · Spike Crested Bracers rates higher  
> 7 → 6 pieces · Six-piece bonus retained  
>  
> *Alt for comparison details*

The corresponding Spike Crested tooltip would read:

> **Retribution**  
> **Guide Great** · When you need hit  
>  
> **Your gear**  
> Best owned · Possible improvement  
> Replaces Soulforge Bracers  
> Six-piece bonus retained

Use existing Blizzard-compatible fonts, artwork, colors and icons.

- Always attach applicable conditions to published grades.
- Never describe an equipped item simply as a downgrade. Identify the stronger owned alternative and explain why.
- Distinguish equipped, best owned, selected reference and hypothetical additional copies.
- Explain relevant set thresholds, stat caps, restrictions and conditional effects.
- Preserve uncertainty where the scoring evidence is incomplete.
- Retain individual spec, build and purpose conclusions, including different Solo and Endgame results.
- Keep numerical differences, stat breakdowns, alternative comparisons and detailed mechanics accessible through Alt.
- Show personal advice for equipment absent from published guides.
- Audit every tooltip rendering path, including compact, expanded, clicked links, comparison tooltips and addon-owned tooltips.

Correct underlying comparison defects discovered during the audit. Preserve reviewed scoring policies and require evidence for any new scoring mechanics.

### Immediate tooltip publication

- Display available authored information on the first eligible draw.
- Publish validated personal advice immediately when available.
- Remove artificial publication delays for completed, corrected or newly available results.
- Separate primary advice preparation from secondary specs, detailed explanations and expanded formatting.
- Reuse completed comparisons even when their formatted tooltip has yet to be prepared.
- Identify genuinely missing information and recover automatically while the cursor remains stationary.
- Clear obsolete advice immediately when item identity or relevant inputs change.
- Preserve stable content during duplicate notifications and unrelated background updates.

Measure native tooltip appearance, first addon content, first correct personal verdict, comparison readiness and final presentation independently.

A placeholder cannot satisfy a completed-advice timing requirement.

### Native equipment-set switching

Integrate with the build-pinned Blizzard Equipment Manager, including `EQUIPMENT_SWAP_PENDING`, `EQUIPMENT_SWAP_FINISHED`, individual equipment changes and associated bag events.

- Treat a native equipment-set switch as one operation.
- Accumulate affected slots and inventory locations throughout the switch.
- Immediately retire invalid advice without repeatedly calculating intermediate loadouts.
- Consolidate inventory reconciliation when the final equipment state becomes readable.
- Invalidate only genuinely affected comparisons, including dependent set bonuses, stat thresholds and legal equipment combinations.
- Reuse valid results when switching back to a previously prepared loadout.
- Handle manual equips, rapid changes, interrupted switches, unsuccessful switches, missing completion notifications, combat and temporarily unreadable equipment.
- Profile all expensive callbacks, synchronous work, allocations, serialization and subsequent scheduled work.

A successful six-slot equipment-set switch must produce one consolidated final inventory reconciliation and avoid repeated intermediate scoring.

## 3. Redesign the Endgame interface

### Navigation

Retain the existing main window, mode selector, specialization controls and character-sheet-inspired stat panel.

The intended structure is:

```text
 Leveling    [ Endgame ]       Phase: Pre-Raid ▾

 Paladin ▾     Retribution ▾       Damage ▾

 ⚔ Damage     Hit › Strength › Crit          Spec guide

 [ BiS List ]   My Gear   Enhancements   Wishlist
 ─────────────────────────────────────────────────────
 By Slot ▾    Guide picks ▾    Top 3    Filters   Search
```

| View | Responsibility |
|---|---|
| BiS List | Published gearing recommendations and acquisition |
| My Gear | Personal equipment optimization |
| Enhancements | Enchants, consumables and preparation |
| Wishlist | Player-selected acquisition targets |
| Compare | Explicit equipment evaluation |

Retain Leveling as a separate mode. Preserve Enhancements as a Pre-Raid-only feature until additional phase-specific recommendations are approved.

### Recommendation source selector

Introduce a compact Endgame display selector.

| Selection | Behavior |
|---|---|
| **Guide picks** | Published recommendations only. Default. |
| **Guide + addon picks** | Published recommendations followed by independently ranked addon alternatives. |

Remember the selection per character and phase.

Use Wowhead's reviewed Forever recommendations as the primary published source. Preserve independent cross-checks, exact variants, published alternatives, outfit choices and conditional recommendations.

Allow individual slots to reveal additional addon alternatives without changing the entire list's preference.

Avoid generating or preparing addon alternatives until requested. Applying a visibility filter after their preparation is insufficient.

### BiS List

Present a curated equipment table.

| Item | Guide rank | Where to go | Owned |
|---|---|---|---|
| Soulforge Bracers | BiS · Set bonus | Quest chain | Equipped |
| Spike Crested Bracers | Great · Hit | Acquisition source | Bags |

- Preserve published order, source attribution and applicable conditions.
- Keep equipped items or legal pairs in slot headings.
- Display ownership, acquisition routes and requirements without initiating personal scoring.
- Clearly separate addon alternatives from published recommendations.
- Maintain independent indicators for guide status and personal usefulness.
- Preserve item links, Details, Wishlist actions and Compare.
- Display useful empty states when guides contain no eligible recommendation for a slot.

### Top 3 per slot

Revise Plan 28's Endgame fallback behavior.

- Guide picks mode displays up to three distinct published choices after filtering.
- A slot with two published choices displays two.
- Guide + addon picks may fill vacancies from reviewed packaged alternatives.
- Preserve tied cutoffs, expansion, exact variants, conditions and the preferred display sort.
- Keep Leveling's existing fallback behavior.

### Filters and sorting

| Control | Updated behavior |
|---|---|
| Guide order | Default published recommendation order |
| Guide alternatives | Publisher-authored alternatives |
| BiS only | Published BiS selections, retaining conditions |
| Best upgrade | Personalized ordering |
| Available now | Verified obtainable personal opportunities |
| Hide worse than owned | Exclude established personal losses |
| Missing | Ownership-based filtering |
| Clear all | Clear filters while preserving recommendation source and display preferences |

Personal controls consume valid saved comparisons immediately.

When the necessary results are incomplete, provide a **Check upgrades** action that evaluates the applicable filtered candidates before Top 3 truncation. Show progress, allow cancellation and preserve completed results.

Do not silently exclude unresolved equipment or present incomplete results as proof that no upgrades exist.

Retain the normal gear table, headers, acquisition actions and navigation throughout preparation.

### Universal search

Search remains independent of recommendation source.

Support names, item IDs and exact item links across the complete known equipment catalog.

Group results into:

- **Guide recommendations**
- **Other equipment**
- **Provisional discoveries**

Preserve Details, ownership, Compare and Wishlist functionality for applicable equipment outside the guide.

Keep provisional records explicitly identified and excluded from unsupported rankings, confirmed acquisition counts and upgrade badges.

Clearing search restores the previous list, selection, filters and scroll position.

## 4. Expand My Gear into the personal equipment advisor

Make My Gear the primary destination for character-specific optimization.

| Slot | Equipped | Best owned | Assessment |
|---|---|---|---|
| Wrist | Soulforge Bracers | Spike Crested Bracers | Possible improvement |
| Head | Lionheart Helm | Lionheart Helm | Best owned |
| Ring | Current ring | Stronger stored ring | Upgrade in bank |

Provide clickable summary counts for:

- Improvements available in bags.
- Improvements available in the bank.
- Slots already optimized.
- Comparisons requiring additional information.

Include the relevant purpose, comparison basis and confidence in each result.

Evaluate the best legal owned equipment across worn items, bags and the last verified personal bank inventory. Preserve exact physical copies, unique-equipped restrictions, enchantments, ring and trinket combinations, weapon combinations and set-dependent interactions.

Keep equip actions based on the actual equipped loadout. Continue using explicitly selected references in Compare.

Do not claim that equipment is optimal when relevant ownership, equipment statistics or mechanics remain unresolved.

When browsing another class or an unsupported character context, retain published guidance and clearly identify unavailable personal assessments.

## 5. Make every connected feature consistent

### Badges and visual language

| Indicator | Meaning |
|---|---|
| Gold BiS designation | Published guide recommendation |
| Green upgrade arrow | Confirmed personal improvement |
| Situational artwork | Conditional personal improvement |
| Specialization icon | Benefiting specialization |
| Wishlist star | Player-tracked target |
| Ownership indicator | Equipped, carried or banked |

Preserve existing badge artwork, qualification thresholds and specialization precedence.

Guide membership alone must never earn a personal upgrade arrow. Equipment absent from published recommendations remains eligible for personal upgrade badges.

The recommendation-source selector must have no effect on universal item comparisons.

### External item displays

Preserve and verify all Plan 29 integrations, including:

- Native bags, Baganator and supported bank displays.
- Equipped equipment, flyouts and inspected characters.
- Vendors, alternative currencies and Buyback.
- Auction House, trade and mail.
- Professions and identifiable crafting outputs.
- Quest rewards, loot, group rolls and reward notifications.
- Chat links, item previews and standard third-party Blizzard tooltips.

Include the original 17-item Pix Xizzix vendor fixture, delayed links, unavailable links and stationary recovery.

### Details and Compare

Use consistent sections for published guidance, personal assessment, ownership, acquisition and relevant mechanics.

Compare offers **Guide picks**, **Owned gear** and **All candidates** independently of the main browsing preference.

Preserve selected physical references, purpose selection, comparison scope and Back navigation. Clearly identify whether calculations use best owned, equipped or manually selected equipment.

### Wishlist

Preserve every tracked item across source changes, including unranked equipment and addon alternatives.

Display published status, personal assessment, ownership and acquisition progress independently. Changes in published recommendations must never remove player-selected targets.

### Dungeons, Raids and Tier Sets

Coordinate with Plan 33.

Activity summaries distinguish:

- Confirmed guide targets.
- Missing guide targets.
- Known personal improvements.
- Pending personal comparisons.

Guide target counts must remain available without personal scoring. Count distinct eligible slots and respect legal ownership combinations.

Preserve cumulative phase eligibility and newly available equipment filters.

When a raid phase lacks published rankings, retain a clearly identified section for confirmed unranked equipment and a separate collapsible section for provisional discoveries.

Retain tier ownership, equipped counts, active bonuses, achievable bonuses, tokens and acquisition requirements. Account for removing surplus set pieces while retaining active thresholds.

### Stat priorities and Enhancements

Preserve Plan 28 and Plan 33's compact stat panel and Spec guide.

Connect relevant stat thresholds and set conditions to personal comparison explanations.

Retain Plan 30's published enchant guidance, personal enchant optimization, supply counts, active effects and missing consumables. Automatic enchant evaluation remains scoped to the open Enhancements view.

## 6. Change background preparation and caching

### Work priorities

| Priority | Work |
|---|---|
| 1 | Currently hovered equipment and required identity recovery |
| 2 | Visible equipment requiring badges |
| 3 | Active Compare, My Gear and visible Enhancements |
| 4 | Explicitly requested personalized filtering and sorting |
| 5 | Bounded opportunistic preparation during genuine idle periods |
| Deferred | Unopened views and unrequested addon alternatives |

Retain shared inventory facts necessary for accurate comparisons.

- Load published recommendations directly from packaged data.
- Avoid preparing unused tabs, hidden views and unrequested alternative rankings.
- Share completed and in-flight requests across every surface.
- Reprioritize work when an item becomes visible or hovered.
- Cancel obsolete work while retaining reusable completed results.
- Keep visible results independent of unrelated pending items.
- Preserve Plan 27a's adaptive scheduling, combat limits and interaction backoff.
- Require zero recurring work after settlement.

Passive Guide browsing, filtering, expanding, restoring and internal reference hovers must retain Plan 28's zero-new-comparison requirement. Explicit Compare, Check upgrades and external item inspection may initiate appropriate scoring.

### Persistence and migration

Build on Plan 32's compact comparison storage and subsequent verified improvements.

- Preserve valid comparisons, confirmed no-badge results and reusable calculations.
- Version formatted advice and affected display projections independently from numerical results.
- Separate published-list cache identity from optional addon-ranking and personal-assessment inputs.
- Invalidate only affected records after equipment, talent, phase, purpose, source or verified item-data changes.
- Preserve Wishlist, bank information, character settings, remembered selections and interrupted writes.
- Migrate existing display preferences safely. Existing users default to Guide picks without losing stored filters or personal results.
- Never require a global comparison reset solely because presentation changed.

## 7. UI completeness and regression requirements

Audit every affected heading, column, dropdown, filter, chip, setting, help description, loading indicator, progress message and empty state.

Verify:

- Narrow and wide windows, supported UI scales and open Details.
- Keyboard navigation, Escape, Back and remembered scroll.
- Switching class, spec, purpose, mode and progression phase.
- Source changes with active filters, searches and selected items.
- Missing published recommendations and ranks changing during data updates.
- Previously saved searches, personal filters and incomplete caches.
- Unavailable bank information, unsupported effects and restricted equipment facts.
- Exact variants, duplicate items, conditional rankings and tied choices.
- Rapid navigation during preparation and immediate return to previous views.

Never draw outgoing rows beneath newly selected controls. Retain matching content or show useful progress until the replacement is ready.

## 8. Performance and verification

Establish matched measurements against the actual installed predecessor and the current combined development baseline.

Use equivalent populated inventories, saved histories, client builds, host versions and settings.

| Measurement | Acceptance requirement |
|---|---|
| Valid saved tooltip advice | First eligible draw |
| Completed new advice | First eligible publication without artificial delay |
| Passive guide browsing | Zero new personal requests, jobs, scores and comparison writes |
| Guide picks mode | Zero unnecessary addon-alternative preparation |
| Native set switching | One consolidated final inventory reconciliation |
| Unchanged reload | Zero repeated scoring for valid retained results |
| Settled idle | Zero recurring work over ten simulated minutes |

Measure cold and cached opens, filtering, search, tab switching, hover, rapid cursor movement, inventory changes, native set switching, repeated set switching, reload and relog.

Record CPU time, frame peaks, queue waits, dispatch counts, allocations, requests, scores, saved writes and actual visible results independently.

Exercise 20, 60 and 144 FPS, combat, native bags and Baganator. Include actual pinned Blizzard controls and supported storage hosts.

Cover all 28 specs, supported purposes, all applicable Soulforge set counts, hit-cap transitions and the existing December 7 player captures.

Inject deliberate faults covering:

- Incorrect personal winners and comparison references.
- Lost conditional rankings and set bonuses.
- Guide-only mode leaking addon recommendations.
- Hidden personal scoring and duplicate preparation.
- Missing, misleading or stale badges.
- Delayed or missing tooltip publication.
- Repeated equipment-set invalidation.
- Lost Wishlist entries and damaged saved presentations.
- Provisional ranking leakage and incorrect phase restoration.

Each fault must fail its intended assertion.

Preserve strict timing measurements and Plan 27b's local disposition rules. A demonstrated player-visible stall or responsiveness regression requires correction. Exhaustive coverage continues independently under Plan 27c.

## 9. Implementation and delivery

Deliver in three ordered milestones.

| Milestone | Deliverables |
|---|---|
| **34A — Immediate repairs** | Equipment-set lag, tooltip publication, comparison correctness and qualified verdicts |
| **34B — Guide-first Endgame** | Curated lists, optional alternatives, universal search, revised filters and activity summaries |
| **34C — Personal equipment advisor** | Expanded My Gear, connected feature refinements and demand-driven background preparation |

Prioritize 34A for the earliest qualified installation. Do not wait for the entire redesign before delivering verified performance repairs.

On approval:

1. Archive this plan verbatim and register it in the approved-plan index.
2. Assign exactly one GPT‑6.3 Astra Medium implementation chat to own Plan 34 through completion.
3. Begin from the latest verified `codex/forever-integration` commit in an isolated worktree outside iCloud-managed storage.
4. Coordinate with Plans 28–33 and preserve existing frozen installation candidates. Adopt their verified changes at safe checkpoints.
5. Keep all completed work consolidated in `codex/forever-integration`.
6. Use Plan 27d parallel verification, free standard GitHub runners, independently validated Guide reuse, batched checks and scripted supervision.
7. Require exact-candidate local and hosted FullData functional qualification, isolated Windows rollback rehearsal and ordinary-player G-drive verification for each installation.
8. Continue eligible work automatically after each milestone without requiring another reminder or approval.

Keep the existing public release requirements intact. Automatic publication remains dormant until the accepted first-release conditions are satisfied.

Anniversary remains paused. Final in-game acceptance remains with the player.
