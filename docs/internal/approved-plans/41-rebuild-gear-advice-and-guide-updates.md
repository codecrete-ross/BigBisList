# Plan 41 — Rebuild gear advice and guide updates for Big BiS List

Players need to know **whether to keep an item, which spec can use it, what to equip with it, what comes off and where to get it**. An upgrade claim should survive a check against the actual gear. A routine guide edit should reach players without a developer rewriting a test.

# In scope

- Rebuild the path from source evidence to the item a player sees. Recheck every supported Forever category, spec, variant and route. Preserve useful facts when one detail is missing.

- Compare legal gear sets for the right spec. Give the same answer in bags, tooltips, rankings, the paper doll, Details, Compare and Wishlist. Show what a badge means and investigate every missed cue.

- Restore grade colors, correct the live tier and review every window, control and tooltip in the native WoW theme. Keep the paper doll, complete outfits, individual rankings, separate publishers, filters and personal comparisons.

- Make guide updates repeatable. Keep real errors from shipping and prove routine, valid changes can go through the existing schedule and release workflow unattended.

# What broke

**The installed addon is Review 10.** A read of the Windows installation on December 27 matched all 32 files of `15b49a4e` on Forever 1.60.1.71619. The development tree at `237de6a2` differs in nine packaged files. The disk check cannot identify the Lua already loaded in a running session.

**Two hovers can hide one swap.** [Demonshear](https://www.wowhead.com/forever/item=13348/demonshear) takes both hands. [Sageblade](https://www.wowhead.com/forever/item=22383/sageblade) and [Crystalline Rampart](https://www.wowhead.com/forever/item=278658/crystalline-rampart) form a possible sword and shield pair. The addon can use the gear worn in Retribution for a Protection preview, then show only the outgoing name on both hovers. The player’s exact pair, Protection set and verdict still need a replay.

**Deathbone lost known facts in two places.** The captured guide says multiple Scholomance bosses. Our parser kept the dungeon and lost the drop. The comparison record lacks Armor and carries an unresolved set effect. The raid check can reject that partial record before trying to fill the gaps.

[Wowhead’s Forever entry for 14624](https://www.wowhead.com/forever/item=14624/deathbone-chestplate) lists 637 Armor, 16 Stamina, 11 Intellect and 17 Defense, plus the set bonuses. [The Forever drop table](https://wow-forever.gg/db/items/14624-deathbone-chestplate/) names six bosses in Scholomance. Check the exact item link and the same-name item 228000 separately. Known stats, drop, set mechanics and the effect on a particular character are four separate claims.

**The grade and tier problems are in the code and data.** The Tier 1 renderer reduces grades to BiS or muted and can drop color even on a published BiS row. The phase file contains only Pre-Raid. [Blizzard’s raid schedule](https://worldofwarcraft.blizzard.com/en-us/news/24303009) opened the three Tier 1 raids on December 9. A browse button never updated the schedule.

**Several tests made last week’s guide a permanent rule.** An item gained a drop and a ranking change correctly invalidated an old comparison. Both broke fixtures. Another change really did create 89 duplicate claim IDs. An unattended release must distinguish those outcomes.

# Proposed player experience

Try the gear examples and switch between Retribution rankings

**When Retribution is active, put Retribution first.** Give Protection a separate, labeled comparison against verified Protection gear. If there is no valid reference, show the usable pair, its best verified alternative and what is missing. Suppress any unsupported upgrade claim against the Retribution weapon.

**On either item, name both hands.** For a joint change, the same action should appear on both hovers. For a single change, name the partner that stays. State whether the partner is equipped, in bags, at the bank or missing. Keep survivability and threat separate.

**Show the facts players can use.** For Deathbone, lead with “Scholomance · Multiple bosses” and show the stats. If a particular set bonus could change the verdict, name that bonus and withhold just that claim. Losing a source must never erase a grade or a known stat.

**Account for each bag slot.** Check the actual icon after the decision, including when facts arrive late or a button is reused. A pending check, a known downgrade and an upgrade whose badge failed to draw need distinct evidence. The exact missing icons in the report remain unidentified.

**Make personal badges independent of the guide.** The [current Tier 1 rule](https://github.com/codecrete-ross/BigBisList/blob/15b49a4e32b7a98ff467cc54b39c0868c006dd34/ForeverItemDisplays.lua#L469-L477) can suppress the mark for a real bag item with an uncertain source. Let a verified, accessible best-owned upgrade earn a personal badge for the active or known second spec, even if the drop is disputed. Neither a publisher pick nor browsing another spec earns an arrow.

**Show one build’s rankings at a time.** The screenshot mixes Unsealed Wrath and Shockadin. The captured Wowhead list puts Soulforge Greathelm at #7 for the first build and #6 for the second. Keep a clearly labeled way to see both. The paper doll, list, filters, Wishlist and tooltip must agree for the same build and exact item.

**Give the rank its own color.** Keep item names in their actual quality colors. Show BiS in legendary orange, Near or Alternative BiS in epic purple, Great in rare blue, Good in uncommon green and Option in white. Keep the words, number and conditions readable even when an item’s source is unknown.

**Put Tier 1 live on the right button.** Keep the live schedule independent of the tier the player browses, personal eligibility and attunement. Drive transitions from a reviewed regional schedule. If the date cannot be established, omit the live marker.

**Clean up the whole window.** Center the spec row, move check status beside its action and reclaim the blank band. Put sorting on the headers. Separate checking upgrades from inspecting equipped gear. Replace clipped gear ranks and vague labels with complete terms. Preserve every filter and shortcut. Check narrow layouts, disabled and hover states, keyboard use and all tooltips.

The illustration uses the two captured helm lists and art from the supplied screenshot. The rest of the equipment labels illustrate spacing. It cannot establish actual game rendering or the character’s personal results.

# How to rebuild it

**Start from evidence.** Treat every existing data file, test, score, cache and screen as a claim to check. Reconstruct each important answer from the original source, exact item and client facts and a separate calculation of legal gear choices. Keep an existing component only where it meets that standard. Preserve valid player history.

**Trace the whole catalog.** A static check found 263 of 1,012 packaged Tier 1 item records lacked expected Armor. A further 278 of 1,403 distinct guide IDs had neither a static record nor a listed native check. These are leads, including reference entries. Measure actual comparison and display failures separately across all supported items. Recover known facts, resolve contradictions and account for every remaining gap.

**Use one comparison result everywhere.** All views read the same verified gear change, purpose, reference, evidence and remaining uncertainty. Re-evaluate only results affected by a change. A guide can publish a rank for an item the player cannot yet obtain. Neither fact decides whether the item in their bags is useful.

**Fix the tests before turning on publishing.** Pin old examples and older saved writers. Validate new guides independently against the captured changes and untouched neighbors. Keep invalidation checks separate from reuse checks. Reject real parser losses and broken merges. Never add another accepted digest just because a new guide arrived.

# Delivery and proof

1. **Prove the reported cases first.** Show the failure on the old path and the correct visible outcome on the replacement. Start the catalog audit and guide-change tests in parallel. Keep every original failure and identify what still needs a real player example.

2. **Complete the data and comparison work.** Fill the gaps, then exercise all supported specs, slots and sources through the actual addon controls. Check native bags and Baganator, simultaneous consumers, interrupted work, saved histories and performance. No unsupported upgrade, unexplained absent badge or dropped known fact passes.

3. **Review the populated redesign.** Compare the final Ret and Protection screens, bags, tooltips and narrower layouts against the originals. Require the player’s explicit approval of the exact design before any replacement. Verify a live installation and gameplay separately.

4. **Prove unattended updates.** Replay the Dec 24–27 changes, unseen guide revisions, outages, real corruption and restarts without hand edits. Verify the scheduled path can release one patch per meaningful verified change, skip no-ops and hold unsafe sections without losing unrelated updates.

5. **Keep release approval separate.** Existing performance, build, content, coverage, player and strict release checks still apply. Require first-launch approval and verify GitHub and CurseForge before enabling automatic publication. Confirm the first real changed cycle.

Approval starts development with one accountable implementation chat and the complete brief. It leaves the current installation, live saves, public release and automation switches untouched. The existing collector and performance owners keep their work. Coordinate changes before integration.

# Implementation specifications

Both supporting documents are part of the plan. Preserve the original screenshot, the interactive study, the decisions below and every acceptance check in the implementation handoff.

[Plan 41 — Item evidence, comparisons, badges and UI checks](#plan-41--item-evidence-comparisons-badges-and-ui-checks)

[Plan 41 — Tests that survive guide updates and release checks](#plan-41--tests-that-survive-guide-updates-and-release-checks)

# Plan 41 — Item evidence, comparisons, badges and UI checks

This specification accompanies [Plan 41](#plan-41--rebuild-gear-advice-and-guide-updates-for-big-bis-list). It defines how to prove that one item travels correctly from the source to the player. Implementation starts after approval. The example IDs are regression cases, never a list of exceptions to put in the addon.

# Decisions for approval · December 27

**Rebuild the path end to end and keep independently proven parts.** Fixing the wording alone would still leave acquisition, incomplete stats and inappropriate comparisons coupled. Replacing everything at once would make it harder to catch lost functions and saved results. Establish the correct result for one character from source to screen, then replace or verify each dependency across the full game.

**Prefer an honest preview to a cross-spec upgrade claim.** Calculating against any equipped weapon can produce a number even without Protection gear. When no valid reference exists, showing what goes together is more useful. The tradeoff is fewer off-spec arrows until a real set is available. Offer an explicit way to associate, inspect and clear a set without requiring setup for ordinary use.

**Supersede the blanket badge restriction.** Preserve the ban on a badge granted by an unverified guide claim. Decouple a verified owned item from that claim. The replacement must pass both the genuine positive with an unknown source and the unsupported provisional-only negative, including switching phases while the bags remain open.

**Keep publishers and builds distinct.** A single best rank assembled across builds can look stronger than either actual list. A named build is the default view. Restore the last valid selection and label it. If there is no preference, use the primary section the publisher identifies, otherwise show an explicit choice or labeled groups. Keep the active spec independent of this selection.

**Trust a clear source with the right identity.** Requiring every Wowhead acquisition to have a second source discarded good evidence. A direct, unambiguous Forever statement is enough for the fact it states. Conflicts, mismatched editions, variant ambiguity and missing context still need resolution. Source confidence never supplies a missing stat or grants eligibility.

# 1. Establish independent evidence

**Start with two distinct baselines.** Preserve the December 27 screenshot, the last approved [Review 10 code](https://github.com/codecrete-ross/BigBisList/tree/15b49a4e32b7a98ff467cc54b39c0868c006dd34), its exact installed package and the [shared development state inspected for planning](https://github.com/codecrete-ross/BigBisList/tree/237de6a210da9131399e020723af7affc85a28b3). Recheck the shared branch before work. Identify differences by file, behavior and measured cost. Neither baseline determines the expected answer.

**Write expected results first.** Hand-check small examples against the original Forever guide section, linked item or recipe, client declarations and observations, and an independent calculation of the legal choices. The check must work without the production parser, grade mapper, candidate builder, optimized scorer or renderer. Retain the evidence, build, assumptions, unrounded values and disagreements.

**Reproduce the four symptoms together.** Use a level 60 Paladin in Retribution wearing Demonshear, viewing Protection, with Sageblade, Crystalline Rampart and Deathbone. Drive normal hovers, visible storage, compare and spec change. Use native bags and Baganator. Record the first meaningful text, visible badge, final stable output and saved result for each item. Repeat from a fresh process with the same inventory.

Use a clearly labeled constructed inventory when the original is unavailable. Add a bounded, opt-in local diagnostic that can explain a hovered item or visible slots without exporting identities or inventory. Include active and alternate spec status, normalized copies, hosts, missing facts, eligibility and paint outcome. The player need only supply evidence for cases that cannot be reproduced independently. Keep the original report open until explained.

**Stop a false pass.** Demonstrate a failed check on each reproduced old behavior and a pass on the replacement. Independently inject a wrong partner, wrong build, swapped grade, omitted source, missing badge paint and stale decision with the same rounded number. Record which exact check caught each error.

# 2. Rebuild how facts reach the addon

**Give each fact its own record.** Store game edition, live or preview build, region and relevant locale, exact item ID and variant, field, value and unit, source type, original link and location in the source, revision, time observed and confidence. Keep a missing value separate from zero. Track who supplied a claim and why an alternative was held. Preserve names for display. Join on typed identities, including quest, NPC, item, spell and set.

**Match each question to its evidence.** Use Blizzard for phase and client behavior. Check exact item facts against matching live data, supported exports and Forever item tooltips. Use explicit unambiguous Wowhead Forever acquisition statements across all categories without a second-source requirement. Check disagreement field by field. Keep Wowhead, Icy Veins and Method recommendations independently attributed and scoped to the section, situation, spec, purpose, build, slot, faction and outfit.

**Follow the source through each transformation.** Keep the original capture and normalized facts, record which survived parsing, inspect canonical JSON, generated indexes, packed Lua, the query result and the actual visible text. Keep raw pages and player traces private. Use the existing source manifest, governed overrides, Forever generator and release package order. Never repair the generated Lua by hand.

**Retain partial truth.** Distinguish drop, encounter, zone, quest, craft, token exchange, vendor, reputation, currency and market observation. Preserve joins to the correct item, faction, variant and price. A known dungeon with several bosses is a useful drop route. A dungeon alone supplies a location. A vendor name does not establish today's stock. Keep existing good routes through failed observations and expose an actual disagreement only where it matters.

**Resolve current item facts.** Recheck each static field against the relevant build. Fill absent fields from exact supported evidence even when a row already exists. Record native values that are late, restricted, inconsistent or variant specific. Retry on relevant events, bound the wait and recover without another hover. Check armor, shield block, item level versus required level, enchants, rolls, weapons, sockets if applicable, permanent versus temporary stats, spell effects, procs, set thresholds and unique limits. Count a contribution once.

**Deathbone proof.** [The recorded guide text](https://github.com/codecrete-ross/BigBisList/blob/237de6a210da9131399e020723af7affc85a28b3/data/raw/forever-guides/recommendations.json#L81660-L81681) survives capture. [The parser](https://github.com/codecrete-ross/BigBisList/blob/237de6a210da9131399e020723af7affc85a28b3/tools/forever_acquisition.py#L213-L216) misses the phrase. Test all five items 14620–14624, alternate wording and genuine location-only negatives. Preserve the group drop even if a boss list is incomplete. Validate each named boss before printing it.

Verify [14624’s base stats and bonuses](https://www.wowhead.com/forever/item=14624/deathbone-chestplate) and the named [Scholomance drops](https://wow-forever.gg/db/items/14624-deathbone-chestplate/) against the correct item. Check level 56, plate, the four thresholds of set 124, mixed pieces, distinct item 228000 and set 1786. Test count unchanged, crossing each threshold in either direction and an unresolved proc. A proc never supplies permanent Defense. A scoring limitation cannot hide known Armor.

**Count losses instead of sampling the winners.** The static screen of 5,291 Tier 1 claims found 1,403 distinct IDs. Of these, 1,012 had packaged rows, 113 more had only a native check and 278 had neither path in the inspected tables. The 1,012 include 263 armor entries without Armor and 107 with flagged effects, overlapping on 40. Reference items, random rolls, tokens and client reads affect actual coverage. Reproduce the counts and account for differences before using them to judge a fix.

Build a census of every exact item and supported variant across all 28 specs, Leveling, Pre-Raid, Tier 1, non-guide items, storage and rewards. Include materials, professions, enchants, formulas, consumables and tokens. Report guide coverage, usable routes, complete stats, effects, comparison eligibility, and visible badges separately with denominators by scope and reason. Show discovered identities outside the guide too. List every unresolved case with evidence, owner and next lookup.

Require zero unexplained omissions, false claims, lost supported facts or silent coverage regressions. Reconcile each remaining gap against original evidence, including entries that never reached the catalog. Report both raw and eligible totals, previous versus current, plus every exclusion. A reason code alone does not close a recoverable gap. Missing mechanics stay open for modeling and verification.

Investigate the 13 unreadable rows from the 71619 export with reproducible extracts and an independent reader. Check table completeness, row identity where possible, hotfix order and affected joins. Preserve the failure if IDs cannot be resolved. Verify the player examples independently. No evidence yet ties those rows to these item failures.

# 3. Compute a legal action for the right player

**Choose the baseline explicitly.** Separate active spec, actual second talent group, browsed spec, chosen guide build, purpose and reference equipment. Use current confirmed gear for the active spec. For off-spec, prefer an explicitly associated verified equipment set, then a complete verified loadout last worn in that spec. Confirm every copy is still owned, usable and unchanged. Show the reference and age. Never bind on name alone or record transitional gear during a spec or outfit change.

**When there is no valid Protection set**, show a Protection preview with any verified usable combination, its location, guide context and best owned alternatives. A remembered spec alone is insufficient. Do not derive a Protection gain from a Retribution two-hander. If a player explicitly inspects a cross-spec change, show the physical change separately from an upgrade verdict. Keep both survivability and threat, with reference-talent assumptions marked.

**Compute the whole action.** Give both hovers a shared result containing full incoming, retained and outgoing items, physical positions, owned locations, applicable purposes, alternatives, deltas, caps, set changes, warnings and the exact unresolved inputs. Distinguish an upgrade to the reference set from the best option already owned. Pin decisions to a consistent inventory revision. Publish only if the consumer and facts still match.

**Test both directions.** [The old compact text](https://github.com/codecrete-ross/BigBisList/blob/15b49a4e32b7a98ff467cc54b39c0868c006dd34/Widgets.lua#L358-L368) reads the outgoing list. Check 13348 against the complete 22383 and 278658 pair, either item alone, bank-only partner, exact better alternate, kept partner, unavailable hand, illegal pair and two-hand reversal. Test active Protection, dual and preview separately. Match each hover to the same intended action without claiming the real character has a particular result.

Cross-check all supported specs and slot families, including ordered rings and trinkets, main hand, off hand, shields, ranged and other paired constraints. Check enchants, class, level, talents, unique rules, thresholds, competing builds and missing facts with an independent exhaustive reference. Preserve exact order and precision before rounding. Test the 440 Defense case without treating temporary bonuses as permanent. Validate the underlying rules independently before trusting either scorer.

**Separate dependencies.** Cache by the actual facts and rules that affect each answer. A source spelling or route change refreshes where to go. A changed guide condition recomputes the results that use that condition. A changed stat, spec, partner or effect invalidates affected decisions before first paint. Preserve valid histories and the original saved files. Prove interrupted recovery, reload and relog from older writers with actual scoring counters and a positive control. No blanket resets or old verdicts shown while checking.

# 4. Account for every bag button

**Replace broad acquisition suppression with an evidence check.** [The current lookup](https://github.com/codecrete-ross/BigBisList/blob/15b49a4e32b7a98ff467cc54b39c0868c006dd34/ForeverItemDisplays.lua#L469-L477) can block [badge drawing](https://github.com/codecrete-ross/BigBisList/blob/15b49a4e32b7a98ff467cc54b39c0868c006dd34/AcquisitionHighlights.lua#L1356-L1363) when a Tier 1 route is unknown. Allow a personal arrow on a verified, accessible owned copy only when the independent comparison proves a legal best-owned gain for a supported active or configured second spec. Mere browsing confers no eligibility. Keep guide, future and situational cues distinct.

A guide-only claim cannot create an arrow, eligible acquisition target, Top 3 credit or set bonus. An unreadable variant, missing partner, bank-only requirement or material uncertainty cannot imply ready to equip. An uncertain source alone must never erase a verified personal gain. Show the reason on demand, including when a better bag item wins. Avoid extra permanent icons.

**Observe the host independently.** Enumerate actual visible locations before relying on callbacks. For each copy compare expected outcome, evidence readiness, host binding, corner arbitration, glyph, paint time, geometry, clipping and survival through the next update. Distinguish unreadable identity, ineligible, disabled, no gain, pending, blocked, superseded, competing corner, earned but unseen and visible. A missing callback cannot count as a negative.

Exercise native bags, bank and equipped slots, live and cached Baganator, grouped copies, remote characters, stale storage, competing overlays, recycled buttons, hidden windows, stationary pointer, fast movement, combat and late facts. Include phases and guide switches, gear swaps, auto and manual spec event orders, cold start, reload and relog. No phantom marks on cached or ambiguous copies. Verify every eligible positive draws without opening the Guide or hovering, and every intentional absence has the correct reason.

Assign each wait to an owner. Item data completes on relevant fact events. Equipment settles on a coherent inventory revision. Badges wait for the exact host binding and a free corner. Tooltip and Details subscribers detach on close, cancel, spec change or rebind. Reject stale callbacks. Coalesce redraws, avoid unbounded polling and release idle work.

# 5. Prove the interface with populated views

**Follow the player’s eye.** Review the December 27 Ret screenshot at 2052 × 1279, the earlier Protection screenshot, supported minimum size, medium and wide layouts, UI scale changes and long names. Center the spec icon, priorities, separators and action together, then inspect optical balance with actual fonts. Align labels and hit areas. Preserve the native textures, compact equipment display and all 17 slots. Show full grades and reasons. Avoid clipped text, orphaned abbreviations, overlapping model or tooltips and stray white hover borders.

**Give each control a job.** Keep spec, tier, publisher and list mode together. Put the build beside its stat priorities. Group search, filters, grouping, sort and upgrade action with the list. Place status next to its action. Use one context-sensitive expand or collapse control, clear per-slot actions and a visible count for active filters. Keep filter chips removable and Clear all literal. Keep sorting with the applicable heading and show direction, keyboard focus and reset. Separate reviewing worn gear from checking upgrade candidates.

**Keep every path.** Inventory current actions and map each to its new label, location, enabled states and key or mouse path. Verify slot versus global alternatives, new this tier, Available now, Top 3, both purposes, seller and route filters, outfits, Wishlist, equipment sets, search by name, ID and link, settings, cancel and back. Distinguish shown, eligible and checked counts. Keep a direct path to frequent actions without new permanent control rows or nested menus.

**Use one grade vocabulary.** Preserve [the Pre-Raid grade mapping](https://github.com/codecrete-ross/BigBisList/blob/237de6a210da9131399e020723af7affc85a28b3/tools/forever_published_gear.py#L63-L68) and eliminate [the Tier 1 shortcut](https://github.com/codecrete-ross/BigBisList/blob/237de6a210da9131399e020723af7affc85a28b3/DataIndex.lua#L7534-L7554). Keep BiS orange, Near or Alternative BiS purple, Great blue, Good green and Option white. Parse qualifiers deliberately. Unknown words retain their publisher text in a neutral tone. Test each observed label, contextual BiS, ties, missing ranks and changing filters without accidental promotion or renumbering.

Verify actual colored text and fallback contrast on recycled rows, selected gear, all item and build variants, My Gear, paper doll, outfits, Details, Compare, Wishlist and native or addon tooltips. Maintain quality on the item name, grade on the rank and text for both. Preserve each guide’s order within its own situation. Offer an explicit all-build view that labels separate standings. Keep the selected situation on return. Do not infer a player’s build from a hovered item.

**Make the phase real.** Correct [the incomplete schedule](https://github.com/codecrete-ross/BigBisList/blob/237de6a210da9131399e020723af7affc85a28b3/data/canonical/forever/phases.json) from the official region and server unlock evidence. Test before, at and after the boundary, crossing it in an open session and after relog, missing clock, new phases, regional reset and manual browsing. If the schedule is uncertain, omit the live claim. Keep the current phase separate from saved preference, eligibility, attunement, cap scoring and tooltip context. Recheck guide generation, availability caches and old single-phase assertions.

**Check the whole product.** Replay pointer, keyboard, focus, Escape, scrolling, item links, disabled controls, resize, modal return, loading, empty, error, fallback model, stale, partial and busy states. Include set losses, manual comparisons, ring selection and actual replaced ring, repeated stationary hovers, shop, quest, bank, roll, auction and external tooltips. Keep the explanation short. Show the concrete benefit, cost, conflict, effect or next step before optional detail.

Show the exact final package’s populated Ret and Protection layouts beside the untouched originals. Include the weapon pair, Deathbone, rank colors, bag overlays and narrow or failed states. Bind every image and every runtime member to the reviewed artifact. Label simulated art, host, fonts, model and personal equipment. The planning examples never count as approval. Obtain new explicit approval for the final redesign and re-show material changes before any replacement.

# Plan 41 — Tests that survive guide updates and release checks

Routine source changes should pass unchanged tests. A broken merge, false upgrade or wrong release must still stop. This is the proposed engineering and release sequence for [Plan 41](#plan-41--rebuild-gear-advice-and-guide-updates-for-big-bis-list).

# Why the last four scheduled candidates stopped

| Date | Evidence | What the new tests must prove |
| --- | --- | --- |
| Dec 24 | A verified Ravus drop replaced a provisional-only assumption for 279034. Another valid Onyxia path escaped a test override. [Fixture repair](https://github.com/codecrete-ross/BigBisList/commit/ce477e40aab5a7d9a510c8f32bc1f12fc943f623). | A provisional case and an independently supported promotion both work. Do not infer a zone, second encounter or equip credit. |
| Dec 25 | Real Holy weapon grade and Discipline leg order changes invalidated old comparisons. A partial Pre-Raid merge also created 89 duplicate claim IDs. [Recovery](https://github.com/codecrete-ross/BigBisList/commit/07bda5ad6ca6df61b0cb49fde0b4b883517ef19a). | Detect a broken merge separately from legitimate changed inputs. Resolve ranked and outfit rows independently. |
| Dec 26 | A private hook supplied a receipt for the wrong client. The isolated corrected replay had no functional blockers and still missed timing. | Validate build, archive, current receipt and independent installed inventory before comparisons. Keep environment failures separate. |
| Dec 27 | Changed inputs correctly bypassed an older ring repair. Two tests required the repair path. [The fix](https://github.com/codecrete-ross/BigBisList/commit/237de6a210da9131399e020723af7affc85a28b3) split the cases. | Both valid paths display the correct physical ring and exact delta at first paint and on relog. A test repair gives no approval to the failed data package. |

**A recurring failure remains.** [The archived history harness](https://github.com/codecrete-ross/BigBisList/blob/237de6a210da9131399e020723af7affc85a28b3/tests/replay_forever_repopulate.lua#L34-L61) still checks three familiar publication digests. [The opening replay](https://github.com/codecrete-ross/BigBisList/blob/237de6a210da9131399e020723af7affc85a28b3/tests/replay_forever_opening.lua#L80-L106) and [raid guide expectations](https://github.com/codecrete-ross/BigBisList/blob/237de6a210da9131399e020723af7affc85a28b3/tests/replay_forever_raid_guides.lua#L15-L45) assume current picks. [The updater](https://github.com/codecrete-ross/BigBisList/blob/237de6a210da9131399e020723af7affc85a28b3/tools/forever_guide_updates.py#L88-L152) accepts valid reordering. A new digest or an intentional rank change can therefore require a human to edit a test.

# Test three different questions separately

**Does the code still work?** Pin small, complete, versioned inputs for every behavioral test that needs a specific item, grade, route, font string, row count, order, price, client, older writer or cache transition. Run them through the same Lua entry points as the addon. Keep full archived inputs immutable. Verify historical documents under their original writer and dependencies. Test importing them under current rules separately.

**Did this update preserve the meaning of the source?** Build an expected change list from the original, versioned source fields, links and section order with an independent reader. Include scope, provenance, IDs, group membership, conditions, physical slots, set relationships, rank and grade. Compare that list to canonical data, generated Lua, the built ZIP and the first and final rendered answers. Prove unchanged neighbors and out-of-scope files are intact. Blindly updating snapshots, using the same transformation twice or reading expected output from the candidate cannot pass.

**Does the transition preserve valid history?** Run old and new writers in fresh processes with unchanged, source-only and numerically changed input. Use a digest of the relevant evidence and rule dependencies, including consuming spec, position, effects and presentation context. Do not add accepted hashes for routine publications. Proven unchanged numerical history must survive without rescoring. Changed or unproved inputs cannot paint an old answer while checking. Preserve originals and other valid entries.

**Audit every moving assumption.** Inventory exact literals, row positions, default counts, baseline files, snapshots, time limits, localization, capture signatures and text-based fault injection in Python, Lua, PowerShell, hosted jobs and private scheduled hooks. Classify each as a frozen example, a product invariant, a source-dependent assertion or an environment prerequisite. Block new unscoped dependencies on current publisher data. Require each deliberate fault to alter the intended path and fail for the stated reason.

**Avoid a self-fulfilling test.** A grade mutation must change the grade even if the starting grade varies. A layout test uses frozen rows to measure geometry and a separate changed feed to verify genuine rendering. A warm check counts calls to the actual scorer and also shows cold work is detectable. A recorded failure remains in the evidence even if the retry passes.

# Qualify the data pipeline before it can publish

1. **Capture and classify.** Keep the daily 9:25 a.m. Pacific run, Wednesday full check, supported request limits, catch-up, single lock and private checkpoints. Pin the source and the last published baseline separately. Track section revisions rather than marking an entire page fresh after a partial merge. Handle errors and stale arrivals explicitly.

2. **Identify meaningful changes.** Compare grade, ordering, alternatives, outfits, conditions, item variants, grants, availability, enhancements, consumables and other shipped facts. A valid edit with a visible effect merits one data patch. Skip only dates, formatting, duplicate captures and evidence-only churn. Check effect on displayed data and computed decisions even if a catalog file did not change.

3. **Merge complete, well-understood changes.** Give each claim an identity that survives page reordering. Keep display order separate. Validate real additions, substitutions and removals under reviewed rules for complete captures, exact identities, eligibility and intact relationships. Hold ambiguous deletions, missing content, unsupported mechanics and unrecognized formats for specific review. Extend the auto-update rules only after evidence proves the new class of change safe. Never infer a deletion from an outage.

4. **Preserve independent updates.** Retain the last good section and its true revision when one section fails. Hold a whole linked outfit or dependency group when it cannot be split safely. Ship independent verified changes together. Record blocked scope, source, retry or owner. Replaying a merged capture must be stable. A held change must still be discoverable on the next wake.

5. **Fail cheaply first.** Check capture identity, build and receipt, current branch, publication inputs, duplicates, route loss, generation consistency, rank validity, exact variant joins and change coverage before heavy builds or hosted jobs. A newer baseline requires regeneration. Generate from reviewed inputs with the existing manifest. Check both Guide bodies, deterministic outputs, allowed files and the exact Forever package order. Retain failures. Preserve one coordinated source qualification.

6. **Rehearse consecutive cycles.** Use isolated repositories, fixed captures and disposable release destinations. Replay Dec 24–27 changes and a previously unseen fourth publication, then two further independent valid edits and an unchanged run. Freeze test code and expected behavioral fixtures before the first run. Require zero hand edits, new hash exceptions, skipped checks, repeated versions or manual success markers. Verify the change reached a visible control.

7. **Prove rejection and recovery.** Inject the 89 collisions, a missing outfit piece, duplicate or lost neighbor, a faction leak, bad link, mispriced enchant, false source, stale ring with the same rounded delta, wrong ZIP, bad release notes, partial outage, unchanged Wednesday and a changed baseline. Interrupt after merge, tag, upload or acknowledgement. Exercise retries, concurrent wake, disablement at each side effect and a second change after completion. A restart must reconcile external IDs before retrying.

8. **Verify the real schedule.** Let the existing scheduler alone regenerate the pending draft and qualify it. Compare its exact result to the rehearsed case. A green manual simulation does not establish real scheduled success. Keep production publication off during these proofs.

# Integration, performance and approval

**One owner after approval.** Archive both specifications, the main brief, visual, original screenshot reference and later decisions verbatim. Register one new BigBiSList implementation chat and a dedicated clean development worktree from the latest verified shared ancestor. Verify the prompt, paths, digests, branch, recipients and acknowledgement. Keep the iCloud checkout, private traces, live saves and other owners’ work intact. Document material decisions and track each requirement with evidence or a named gap.

**Coordinate existing work.** Plan 31 owns the existing scheduled collector and its retry. Plan 40 owns concurrent performance work. Plan 39 retains its presentation, coverage and release work. Plan 35 can link independent failures. Coordinate overlapping files before edits, preserve prior claims and use one integrated source, one serialized Mac timing run at a time and normal free CI. Start independent work immediately after approval. Never start a second collection or installation.

**Measure the same finished screen.** Compare verified packages and equivalent populated inputs. Check 20, 60 and 144 FPS, open and closed, native and applicable Baganator modes, normal and held Alt, later Alt, callbacks, actual glyph, useful and stable text, Details clicks, persistence and drained work. Retain every missed frame, failure and repeat. No improvement credit for hiding information or moving the cost after the first result.

Preserve the [performance targets](https://github.com/codecrete-ross/BigBisList/blob/237de6a210da9131399e020723af7affc85a28b3/docs/internal/approved-plans/40-fast-accurate-gear-comparisons.md). With facts available, require correct advice and badge or verified absence within 250 ms, useful Alt within 500 ms and saved rows within 100 ms. Record real external delays separately and time recovery from arrival. Reuse valid results on the first eligible frame. Keep 0.5 ms closed or combat and 2 ms ordinary open frame limits.

Do no new comparison work on passive lists or the paper doll. Exercise competing subscribers, canceled work, damaged records, prior populated histories and retained projections. Verify zero redundant scoring, a single completed inventory reconciliation with no intermediate scan per gear change, ten quiet minutes, memory, saved size and startup. The December development results still miss strict performance. [The last combined runtime check](https://github.com/codecrete-ross/BigBisList/actions/runs/52097590763) had 15 timing diagnostics.

**Keep the gates distinct.** Functional source checks include raw-to-screen evidence, independent winners, both client pins, generation, packaged and host controls, old writers, fault detection and UI replays. Continued broad coverage can proceed alongside development and an otherwise approved local prerelease. A strict failure stays visible. Public checks include build alignment, exact effect and data coverage, the reviewed leveling policy, connected workflows, timing and actual player acceptance. Reconcile the release target 71037 with observed 71619 and any newer build using real evidence.

**Review before replacement.** Retain Review 10. Plan approval permits development and isolated rehearsal. Any installation requires the populated visual review, explicit player authorization for the exact candidate, current client and predecessor check, rollback rehearsal and independent ordinary-player readback of every file and Camelot TOC. No game operation or live save changes. Only the player can confirm the live appearance and gameplay against the final artifact.

**Enable publishing separately.** Follow the [release playbook](https://github.com/codecrete-ross/BigBisList/blob/237de6a210da9131399e020723af7affc85a28b3/docs/internal/release-process.md) from a clean commit with full history. Run `scripts/check-release.ps1 -Version <version> -FullData` without waivers. Require separate first-launch approval, verified main, numeric tag, package, notes, public release and automatic CurseForge ingestion. No manual upload. Only then activate the approved baseline and switch.

**Prove a real automatic update.** From the accepted published main, allow only an approved data change and required release metadata. Run strict checks, resume or create the checked PR, verify the merged commit, tag once and verify the downloadable package and notes. Respect disablement on every retry. Confirm the first real changed cycle separately. Scheduled data publishing never gives permission to replace the player's local installation.
