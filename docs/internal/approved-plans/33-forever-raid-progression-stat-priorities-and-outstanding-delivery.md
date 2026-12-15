# Plan 33 — Forever raid progression, stat priorities and outstanding delivery

## 1. Keep all approved work moving

I missed the handoff from Plan 29 to Plan 30. That handoff has now been sent. Going forward, already-approved work should continue automatically when its prerequisites are satisfied.

| Work | Next action | Timing |
|---|---|---|
| Plan 27c | Expand executable and UI coverage | Continuously, in the background |
| Plan 28 | Redesign stat priorities | Immediately |
| Plan 29 | Maintain universal comparisons and address outstanding defects | Alongside subsequent updates |
| Plan 30 | Complete Enhancements, enchants and consumables | Immediately |
| Plan 31 | Recover pending discoveries, resolve collection failures and complete automatic integration | Immediately and daily thereafter |
| Plan 32 | Measure actual reload improvements and continue toward the 90% storage reduction target | Alongside feature development |
| Plan 33 | Raid progression, tier sets and raid recommendations | Begin immediately in parallel |

Maintain a durable record of dependencies, implementation owners, verified milestones and outstanding actions. Completion of a prerequisite automatically triggers the appropriate handoff to the existing implementation owner. Recover missed handoffs after interruptions and prevent duplicate assignments.

Preserve independent development worktrees and integrate completed changes at safe checkpoints. Do not require another player reminder to advance approved work.

## 2. Redesign stat priorities

Replace the current paragraph-style display in Leveling and endgame views with a compact **WoW character-sheet-inspired panel**.

- Use a dark inset background, subtle borders, specialization artwork, gold purpose labels and warm ivory stat names.
- Separate ordered priorities with small gold chevrons. Group equally important stats without implying an order.
- Show the leading three priority groups and applicable caps prominently.
- Give each selected purpose its own row without repeating the specialization.
- Keep the complete priority order, explanations, current character values and source attribution accessible through **Spec guide**.

For example, the compact Fury display would read:

**⚔ Fury**　 **Damage**　 Weapon Skill **305**　›　Hit **9%**　›　Crit　　　 **Spec guide**

Protection would distinguish its two purposes.

| Purpose | Priorities |
|---|---|
| **Survivability** | Defense **440** for raid crit protection · Stamina · Armor · Shield stats |
| **Threat** | Hit and Expertise · Spell Power and Crit |

Use the addon's existing artwork and Blizzard-compatible fonts. Preserve readability at supported window sizes and UI scales.

Generate structured display information from the reviewed guidance offline. Preserve conditional priorities, ties and leveling rules. Never invent an ordering where the source provides general advice.

Retain Plan 28's zero-comparison browsing requirement.

## 3. Introduce raid progression

Replace the Pre-Raid mode label with **Endgame** and introduce a phase selector. Keep Leveling separate.

Initially support:

- **Pre-Raid**
- **Raid Tier 1**, covering Hyjal Summit, Barrow Deeps and Onyxia's Lair.
- Additional phases as verified content becomes available.

Selecting a tier shows the best supported equipment available **through that tier**, including relevant earlier equipment. Add a filter for equipment newly obtainable in the selected tier.

Preserve the existing Pre-Raid recommendations and eligibility independently. Remember selections, filters and scroll positions per phase.

### Equipment and recommendations

- Extend By Slot, Top 3, Details, Compare, Wishlist, tooltips and applicable badges to the selected progression.
- Retain Wowhead as the primary published recommendation source, with independent cross-checks.
- Display confirmed equipment without published rankings in a separate unranked section. Preserve reliable personal comparisons.
- Keep provisional discoveries clearly labeled and excluded from recommendations, upgrade badges and confirmed target counts.
- Account for individual encounter unlocks, alternate sources, crafted equipment, reputation and quest requirements.

### Raids

Add a **Raids** view alongside the existing Dungeons view.

Show each raid's confirmed upgrade targets, relevant bosses, trash drops, chests, quests and associated crafting routes. Selecting a raid opens its encounter and equipment breakdown.

Include a collapsible **Provisional** section for discoveries awaiting verification. Clearly identify unknown loot and incomplete source coverage.

### Tier sets

Add a **Tier Sets** view showing:

- Owned, equipped and missing pieces.
- Active and potential set bonuses.
- Required tokens, exchange quests and acquisition routes.
- Applicable class and equipment restrictions.
- Progress toward the next confirmed set bonus.

Evaluate set-dependent recommendations using supported scoring mechanics. Preserve uncertainty where effects remain unverified.

## 4. Complete collection and performance work

Resume the pending Plan 31 discovery integration against the current verified branch and client build. Reconcile the 30 additional provisional discoveries, repair failed source collection and continue investigating missing encounters, acquisition chains, hotfixes and recommendation changes.

Feed verified progression information into Plan 33 automatically.

Continue Plan 32 optimization using equivalent populated histories and subsequent natural reload measurements. Preserve valid comparisons, responsiveness and saved character information. Investigate remaining storage, initialization and frame-time costs independently.

## 5. Verification and delivery

- Verify all 28 specs, supported purposes, leveling bands, phase transitions, stat thresholds, tier bonuses, alternate acquisition routes and incomplete evidence.
- Exercise cold opens, saved restores, narrow layouts, interrupted preparation, gear changes and settled idle behavior.
- Inject incorrect rankings, stale phases, missing priorities, false set progress, provisional ranking leakage and unnecessary scoring.
- Use Plan 27d's parallel qualification, free standard GitHub runners and validated checkpoint reuse. Continue minimizing unnecessary model calls.
- Integrate through `codex/forever-integration` and deliver qualified improvements incrementally. Independent unfinished features and exhaustive coverage must not delay otherwise eligible installations.
- Require exact local and hosted functional qualification, isolated rollback rehearsal and ordinary-player G-drive verification for each installation.

Keep strict public release requirements intact. Automatic publication remains dormant until the first working Forever release has been accepted in game, qualified and published.

On approval, archive this plan verbatim. Assign one GPT‑6.3 Astra Medium implementation chat to Plan 33, return existing-plan work to its original owners, and initiate all eligible work immediately.

Player gameplay acceptance remains with you.
