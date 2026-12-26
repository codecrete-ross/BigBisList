# Plan 40 — Fast, accurate gear comparisons in Big BiS List

Give Forever players the first reliable gear decision within a quarter of a second on a cold hover, even at 20 FPS. Reuse a valid answer on the first eligible frame. Preserve the advice, the WoW interface and the time the game needs to draw each frame.

# In scope

- Change how the addon finds relevant gear, evaluates legal swaps and shares results between badges, tooltips, Details, Compare, My Gear and other existing views.

- Start with the captured Protection Paladin and Band of Mending in native bags and Baganator. Extend proven improvements across classes, purposes, equipment and supported hosts.

- Keep the approved scoring rules, badge meanings, saved history and existing frame limits. Coordinate with Plan 39 so its independent work continues.

# What the player should see

Band of Mending is a **Survivability downgrade** and **best owned for Threat** in the captured case. The first personal answer must show both outcomes and any drawback that could change the decision. The player should never see an unconditional upgrade during the wait.

| Player action | Proposed result | Target |
| --- | --- | ---: |
| Hover a new item with all facts available | See the correct personal verdict and eligible badge, or a confirmed decision to show none | 250 ms |
| Hold Alt while hovering | See the selected spec’s verdicts, deltas, warnings and exact replacement | 500 ms from hover |
| Press Alt later | See the same detail using the decision already made | 500 ms from keypress |
| Hover again or reload with valid results | See saved advice and correct badge state without repeat scoring | First eligible frame |

For this Band, expanded advice must retain **−12.2 points** for Survivability, **+3 estimated points** for Threat and the swap replacing Chivalrous Signet. Keep item text and known guide facts visible while comparisons run. Preserve every other enabled spec and the full explanation as they finish.

**If the game hasn’t supplied a required fact**, show what is known, identify the gap once and withhold any unsafe answer. Update the stationary tooltip when the fact arrives. If lookup fails, give a clear reason and stop retrying. Internal delays count in full.

# Why the design needs to change

The latest 20 FPS Baganator replay starts at login with an immediate hover and no saved comparisons. The first exact calculation starts at **850 ms**, already 17 frames in. The badge appears after 98 frames. The addon needs to reach the right item sooner and spend less time evaluating it.

| Development replay | Elapsed | Addon CPU so far |
| --- | ---: | ---: |
| First exact calculation starts | 850 ms | 9.1 ms |
| Correct badge appears | 4,900 ms | 39.9 ms |
| Selected Alt details settle | 11,500 ms | 91.9 ms |

These are simulated times from one start. CPU includes other addon work. The last measure requires a settled tooltip. We still need to capture the first readable details separately from that endpoint and from opening the Details pane.

**Five frames to a decision.** At 20 FPS the closed window allows 0.5 ms per frame. With the current reserve, the next five frames provide at most about 2.1 ms of scheduled work before competing callbacks. Achieving the targets is unproven. Increasing that allowance risks stutter. Scoring every item at login moves the delay to startup.

# Proposed redesign

1. **Find the relevant copies first.** Locate the exact item, both worn rings, plausible alternatives and any gear that could change the outcome. Avoid requiring unrelated items to finish loading. Widen the search whenever the addon cannot prove that an item is irrelevant.

2. **Compute the decision once.** Let the hovered item take priority. Have the badge and tooltip share the legal comparison, including all purposes that can affect the result. Show each proven result as soon as it is safe. Prepare extra rankings, other specs and optional explanation work afterward.

3. **Make every legal pair cheaper.** Reuse the contributions of unchanged gear. Reapply effects, caps, talents and set rules in the correct order. Keep the full calculation for uncertain cases. Combining searches helps only where it actually avoids a second pass.

4. **Reuse the answer safely.** Share completed and ongoing work across views. Invalidate only what changed. Keep numerical results separate from wording, filters and artwork. Never display the old item’s answer on a reused row.

# How to prove it

**First checkpoint.** Measure where each frame goes on the captured Band. Establish the cost of finding the item, proving its eligibility, comparing pairs and drawing the result. Test the smallest changes that could bring each stage within budget before expanding the work.

**Acceptance.** Run matched trials at 20, 60 and 144 FPS. Require the targets on every primary trial with inputs available, exact agreement at first display and completion, and no transfer of delay to login, other badges, gear switching, saves or combat. A safe but late answer still misses. Retain every failure and revise the design if a target proves out of reach.

**Ownership and delivery.** After approval, archive this brief and its linked specification verbatim. Give one Plan 40 implementation owner the full handoff and verify receipt. Coordinate overlapping changes with Plan 39 before editing. Use one integration and qualification sequence. Keep independent work moving while Windows is offline.

Plan 39 keeps the broader release, data, coverage and publishing work. This proposal covers development and verification only. Review 10 stays installed. A future installation needs separate approval, and any material visual change needs a new populated comparison. Gameplay and public release remain separate decisions.

[Plan 40 — Engineering design and verification](#plan-40--engineering-design-and-verification) covers implementation choices, replay cases and the evidence required for each result.

# Plan 40 — Engineering design and verification

Use this specification with Plan 40. The first proof is a correct cold hover on Band of Mending, item 22334. The same rules must work when the character, source and item change.

# What to measure

Use the paired 20 FPS Baganator capture with the addon window closed. Run the archived Review 10 package `15b49a4e`, the Plan 39 talent change `1f5599c8` as recorded at `cfb56cb9`, and the eventual candidate. Include the actual starting integration revision if it differs. Match the package files, host, character, cache state and inputs. Keep private captures and raw logs outside Git and CI.

The earlier comparison used the private `plan39-perf.hSqOSGXA/verified-{A,B}-baganator-20closed` logs and frame ledgers. A took 5,500 ms to display the glyph and 12,950 ms to settle selected Alt advice. B took 4,900 ms and 11,500 ms. B reached its first exact calculation at 850 ms. Both recorded 478 Band scoring calls over the observation period. Their counts before first paint are unknown.

[The hover driver](https://github.com/codecrete-ross/BigBisList/blob/cfb56cb9221d885673ee7bf84e6c252c5482a9f6/tests/replay_forever_hover.lua#L304) holds Alt. [The detail check](https://github.com/codecrete-ross/BigBisList/blob/cfb56cb9221d885673ee7bf84e6c252c5482a9f6/tests/replay_forever_adaptive.lua#L399-L415) requires a settled tooltip. Preserve both measures. Add a separate check for the first frame with the right visible lines, even while other work continues. Record the actual icon and its owner separately from the later diagnostic notification.

## Keep the clocks honest

- Start the historical clock just before login events and immediate hover. Also time an ordinary mid-session hover, including its input callback. Record addon load and all earlier work separately. Run cold with no saved comparisons, no hidden warm-up and the same populated inventory.

- Trace time to native text, first addon text, available external facts, resolved identity, comparison request, first calculation, decision, first correct personal text, visible badge or confirmed absence, useful Alt lines, final presentation, first durable save and completed background work. Time opening the Details pane from its own click.

- Tag each milestone with the item link, physical copy, host binding, gear revision, spec, purpose and comparison basis. Count scans, pair visits, full and incremental scores, cache hits, queue waits, yields, paints, writes and per-frame CPU up to each milestone. Attribute other jobs separately. Count actual `ForeverScoring.ScoreLoadout` calls and prove the counter sees a known cold calculation.

- Use instrumented traces to explain delays. Confirm timing on the unchanged packaged runtime with independent visible-output checks. Compare five fresh runs per primary case per host and frame rate in alternating order. Keep every observation, median, worst case and frame overrun. Repeat a noisy result with its paired control and preserve the first outcome.

- Test the two time limits separately for compact hover and Alt held at entry. For Alt pressed later, start its 500 ms clock at the press. Count internal loading, queues, validation, scoring and drawing. If a required external fact arrives late, retain total elapsed time and measure recovery from its arrival. Never subtract internal delays. A placeholder, missing measurement or incorrect first frame cannot pass.

## Primary cases and expansion

Apply the 250 ms verdict and badge target to the hovered copy. Apply 500 ms to the first useful Alt lines. Test the captured Band in native bags and live Baganator at 20, 60 and 144 FPS, with the addon closed and open. Cover compact, Alt held and Alt pressed later. Include login with immediate hover and the first cold hover during play. Test the same cases with a confirmed negative decision. Establish absence through a completed decision for the right copy and a clear row.

Before tuning, select additional representative cases from the existing fixtures for single items, paired items, sets and weapons across roles. Record expected answers and applicable deadlines in advance. Keep those results separate by case. The rest of the bag retains its own deadlines. Use the same response targets after an external fact arrives and keep the original wait visible.

## Order of work

1. **Find the cost.** Reproduce the baseline and prove the observers catch bad output. Measure the least work needed to reach the exact scorer. Measure the scorer separately on fully resolved inputs for diagnosis only.

2. **Prove the change on one path.** Test narrower input resolution, earlier shared decisions and cheaper pair evaluation separately, then together. Compare with the current full calculation on the same inventory. Revert experiments that save time by losing results, shifting costs or increasing frame spikes.

3. **Expand and verify.** Extend each proven improvement to matching item groups and consumers. If the Band still misses, use the measured remaining cost to choose the next structural change. Report a hard limit and its evidence before proposing any change to accuracy, timing or scope. Keep the existing safe path available throughout verification.

# Proposed implementation boundaries

**Find relevant gear first.** [Inventory resolution](https://github.com/codecrete-ross/BigBisList/blob/cfb56cb9221d885673ee7bf84e6c252c5482a9f6/ForeverGearRating.lua#L1392-L1435) can inspect every potential gear copy. Profile that work, the catalog, saved input validation and competing host callbacks. Use the existing ownership snapshot to identify the hovered copy, worn items and all plausible competitors. Resolve those facts first. A missing slot, unknown restriction, set, unique group or cross-slot effect can widen the search. Prove omitted copies cannot change the outcome or fall back to the complete search.

**Share the decision.** [The tooltip](https://github.com/codecrete-ross/BigBisList/blob/cfb56cb9221d885673ee7bf84e6c252c5482a9f6/Tooltip.lua#L517-L553) can prepare a full result before offering evidence to the badge. [The badge worker](https://github.com/codecrete-ross/BigBisList/blob/cfb56cb9221d885673ee7bf84e6c252c5482a9f6/AcquisitionHighlights.lua#L964-L985) already requests a narrower result. Measure which produces the answer first. Extend [CompareOnce](https://github.com/codecrete-ross/BigBisList/blob/cfb56cb9221d885673ee7bf84e6c252c5482a9f6/ForeverGuide.lua#L3989-L4037) so simultaneous consumers advance one exact calculation for the same question. Share facts across different questions while keeping their answers distinct.

Keep separate results for the best legal owned combination, the actual change against worn gear and a player-selected comparison. Retain exact slots, alternative gains, negative outcomes, conditions, warnings and dependencies. Let each surface publish only the fields it can substantiate. Badge evidence alone cannot stand in for full personal advice.

**Reuse unchanged contributions.** Keep [the legal pair search](https://github.com/codecrete-ross/BigBisList/blob/cfb56cb9221d885673ee7bf84e6c252c5482a9f6/ForeverGearRating.lua#L4468-L4513) and [the existing scorer](https://github.com/codecrete-ross/BigBisList/blob/cfb56cb9221d885673ee7bf84e6c252c5482a9f6/ForeverScoring.lua#L1305-L1423) as references. For eligible pairs, prepare immutable raw contributions for unaffected slots once per relevant build and purpose. Apply each changed piece in the original order. Reapply dependent talent effects, caps, thresholds, procs, rounding, preferences and tie rules. Avoid subtracting final scores as if all effects were additive.

Compare each shortcut with the full evaluator in offline tests. Separate work saved on the first item from savings across the whole bag. Record the best placement for a requested copy during the pair search only when that removes measured repeats. Keep the full evaluator for coupled or ambiguous cases. If the exact search remains too costly, test skipping candidates only where a proven upper bound cannot affect a winner, tie, warning or alternative.

**Keep work interruptible.** The dispatcher owns time slicing. The comparison service owns shared requests. Tooltips and bag rows subscribe only while their copy and revision match. On leave, hide, row reuse, input change or failure, detach obsolete consumers, clear invalid output and preserve work another view still needs. Revalidate after each yield. One offer must never mutate another offer’s gear.

**Keep useful answers.** Extend existing [comparison retention](https://github.com/codecrete-ross/BigBisList/blob/cfb56cb9221d885673ee7bf84e6c252c5482a9f6/docs/internal/adr/2026-12-02-retain-valid-forever-comparisons.md) and badge dependencies. Check exact variant, held or offered copy, enchants, worn gear, owned alternatives, bank confidence, talents, effects, encounter, level, phase, build, purpose, model and relevant native facts. Rebind an unchanged moved copy. Refresh presentation for changed labels, routes or themes. Recompute a numerical answer only for a real input change and record the reason.

Keep temporary work in memory and use the existing saved format if possible. Preserve valid results and confirmed absences through interruption, logout, reload and relog. Verify prior writers and unknown generations. Keep display revisions separate from numerical inputs. Never wipe history, add an arbitrary storage cutoff or store every possible pair to meet a timing goal.

# Test cases and evidence

- **Correctness.** Start with the captured Band, then cover a plain single slot, duplicate rings, trinkets, weapons, shields, level changes, multiple builds and coupled sets. Include the 440 Defense interrupted swap, both six-piece Soulforge families, late uniqueness, bank moves, suffixes, changed enchants, unsupported effects and identical names on distinct items. Check enabled spec precedence and negative decisions.

- **Interaction.** Use native bags, Baganator’s live slots and cached links, bank, equipped gear, clicked links and supported reward and merchant views. Exercise closed and open windows, combat, rapid pointer movement, delayed facts, Alt toggling, repeated hide, stationary refresh and simultaneous Details, Wishlist, My Gear and Compare. A cached hyperlink alone cannot justify a live slot badge.

- **Reuse.** Test cold, warm, partial, damaged, invalidated and restored comparisons in fresh processes. Include large populated histories. Check idle CPU, allocations, memory retained after collection, save size, login, logout and reuse across source updates. Keep passive browsing and the compact paper doll at zero new comparison requests, jobs, scores and writes.

- **Timing.** Preserve the [ordinary and adaptive budgets](https://github.com/codecrete-ross/BigBisList/blob/cfb56cb9221d885673ee7bf84e6c252c5482a9f6/ForeverGearRating.lua#L377-L449), including callback costs, input backoff and whole-frame checks. Keep existing [full bag deadlines](https://github.com/codecrete-ross/BigBisList/blob/cfb56cb9221d885673ee7bf84e6c252c5482a9f6/tests/replay_forever_bags.lua#L240-L259), 100 ms saved viewport at 60 FPS, no intermediate gear scans, one final reconciliation per completed switch and ten settled minutes with zero recurring work. Track time to settle the rest of the visible bag to detect starvation.

- **Test the tests.** Inject wrong swaps, stale or missing glyphs, premature verdicts, a duplicated score and a delayed first paint. Require the intended failure on each. [Existing stress controls](https://github.com/codecrete-ross/BigBisList/blob/cfb56cb9221d885673ee7bf84e6c252c5482a9f6/tools/forever_regression.py#L11110-L11129) expect extended frames and partial work. Keep those proofs on deliberately demanding cases if the faster path finishes too early. Do not force production busywork or relax an existing limit.

- **Handoff.** Check the pinned client and hosts, generation consistency, prior comparison compatibility, independent winners and stage the exact package. Use the established release playbook for coordinated source qualification. Distinguish functional success from every strict miss. Include results for each requirement, per-stage measurements, rejected approaches, fallback frequency, failed controls, owner and next step for any gap.
