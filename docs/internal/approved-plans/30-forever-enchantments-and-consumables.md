# Plan 30 — Restore Enchantments and Consumables for Forever

Restore the **Enhancements** tab from Anniversary, adapted to Forever's equipment, scoring and acquisition systems. Make it easy to see what to apply, what to bring and what you're missing before heading into a dungeon or raid.

Begin recommendation data preparation alongside Plan 29. Integrate and install after Plan 29's verified delivery.

## 1. Restore the Enhancements tab

Add **Enhancements** between My Gear and Wishlist in Pre-Raid. Leave Leveling unchanged.

Reuse the existing class, spec, build and purpose selectors, search, filters, item tooltips and Details panel.

Provide three views — **All**, **Enchants** and **Consumables**. Retain the existing gem infrastructure for future supported content without displaying an empty Gems category.

Include a compact summary of missing enchants, available improvements and missing consumables. Selecting a summary count filters the corresponding rows.

## 2. Enchant recommendations

Group recommendations by equipment slot, including permanent enchants, applicable armor kits, shield enhancements and other supported modifications.

| Column | Information |
|---|---|
| Slot | Equipment slot and currently equipped item |
| Recommended | Published guide recommendation |
| Applied | Current enchant and its effects |
| Status | Recommended, alternative, improvement available, missing or unconfirmed |
| Source | How to obtain or apply the enhancement |

- Show the recommended enchant first, followed by worthwhile alternatives, budget options and situational choices.
- Highlight a **personal recommendation** when current equipment, talents, stat caps or scoring purpose support a better choice than the published recommendation.
- Automatically evaluate visible slots when Enhancements opens. Reuse valid saved results and process remaining slots within the existing frame budgets.
- Compare enchant alternatives on the same equipped item while preserving the remainder of the loadout. Account for the removal of the existing enchant, weapon restrictions, stat caps and supported effects.
- Keep permanent enchants separate from temporary weapon buffs. Respect their actual stacking and replacement rules.
- Distinguish an acceptable alternative from a genuinely missing enchant. Never declare an improvement when uncertain inputs prevent a reliable comparison.
- Selecting a recommendation opens Details with its benefits, personalized difference where supported, requirements, reagents, recipe and acquisition routes.
- Browsing another class or spec retains the complete published reference guide.

## 3. Consumables and preparation

Organize consumables into collapsible categories appropriate to Forever.

- Flasks and elixirs
- Food and drinks
- Healing, mana and performance potions
- Weapon oils, sharpening stones, weightstones and other temporary weapon enhancements
- Class-specific consumables, scrolls and situational utility items

Each recommendation shows its effect, duration where applicable, recommended use, inventory quantities and acquisition source.

| Status | Meaning |
|---|---|
| Active | The corresponding effect is currently verified on the character or weapon |
| In bags | Available to use immediately |
| In bank | Available in the last verified personal bank inventory |
| Missing | No applicable supply found in verified inventory |
| Unconfirmed | Required inventory or effect information is unavailable |

Show active effects and inventory quantities independently. An active buff can still have additional supplies available.

- Identify mutually exclusive choices and interchangeable alternatives. Owning one suitable alternative satisfies its recommendation group.
- Distinguish consumables intended for continuous use from emergency and encounter-specific items.
- Update quantities after purchases, transfers and consumption. Update active status after application, replacement and expiration, including while the tab remains open.
- Show remaining duration through the existing event-driven scheduling system without introducing permanent background polling.
- Provide filters for missing supplies, inactive effects, available alternatives and inventory location.

Custom restocking quantities and shopping lists are outside this initial scope.

## 4. Build the Forever recommendation catalog

Cover all **nine classes and 28 specs**, including supported build and purpose differences.

The existing archived Wowhead guides provide 28 dedicated Enchants & Consumables guide links and 51 published equipment sets containing 486 enchanted slots. Use these as the starting evidence and cross-check.

- Follow the established Wowhead-first policy. Use Icy Veins and Method for independent review of omissions and disagreements.
- Collect and normalize the dedicated Forever recommendations, including alternatives, conditions and explanations. Record publisher, author, revision and source.
- Verify item IDs, spell IDs, applied enchant IDs, effect values, durations, stacking rules and eligibility against build-pinned Forever data.
- Map each enchant service to its corresponding applied effect. Distinguish purchasing an enhancement, obtaining its recipe and hiring an enchanter.
- Reuse existing acquisition records for vendors, crafting, reputation, quests, drops, currencies and Auction House availability.
- Extend the existing canonical enhancement schemas and generated Forever payload. Generate lookup indexes offline and integrate the catalog into the weekly refresh.
- Preserve the last verified recommendations when a source refresh fails. Report meaningful changes and unresolved evidence for review.

## 5. Performance and shared behavior

- Reuse the existing scoring engine, exact item identities, ownership snapshots, saved comparison records and Plan 29's item presentation systems.
- Extend inventory records to retain actual stack quantities and verified bank counts.
- Draw the published recommendations immediately, including on a cold cache.
- Calculate personal enchant differences only while needed. Deduplicate requests across matching views and preserve completed results across reloads and relogs.
- Invalidate only affected recommendations after equipment, talent, purpose, inventory or effect changes.
- Preserve Plan 28's zero-comparison browsing behavior and Plan 27a's scheduling protections.
- Require zero recurring work after settlement, apart from necessary scheduled effect expirations.

## 6. Verification and delivery

- Exercise all 28 specs and supported purposes against the packaged addon.
- Verify published enchant choices, alternatives, incorrect and missing enchants, stat-cap reversals, dual wielding, shields and temporary weapon effects.
- Exercise active buffs, expiration, consumption, split stacks, bank transfers, unavailable bank information and mutually exclusive consumables.
- Test first draw, subsequent updates, filtering, Details, Back navigation, reloads and relogs through the actual controls.
- Inject wrong enchant identification, stale inventory quantities, false missing recommendations, incorrect stacking and repeated scoring. Each fault must fail its intended check.
- Measure comparison requests, jobs, scores, writes, frame costs, cached first draws and ten settled minutes of idle behavior.
- Feed the new runtime and UI paths into ongoing Plan 27 coverage. Outstanding exhaustive coverage remains independent of installation and subsequent plans.

On approval, archive the plan verbatim and assign one GPT‑6.2 Sol Max implementation chat. Prepare the catalog in an isolated worktree alongside Plan 29 without competing for its heavy verification lane. Reconcile the verified Plan 29 installation before runtime integration, merge into `codex/forever-integration`, qualify the exact candidate locally and through hosted FullData, rehearse rollback and verify the ordinary-player G-drive installation.

In-game acceptance remains with the player.
