# Plan 40 verification record

[Approved brief and engineering specification](approved-plans/40-fast-accurate-gear-comparisons.md).
B and E numbers count the original blocks on each page, including headings.
The owner is Plan 40 for each open check unless identified otherwise. A row
without a result remains open. Its last column gives the next check. Runs
belong to the recorded revision only. Timing and correctness are independent.

## Cases selected before tuning

Apply 250 ms for the first complete decision and glyph or confirmed absence,
500 ms for useful expanded lines from entry or later Alt, and first eligible
frame for valid reuse. Require every primary trial to pass. Unit fixtures below
establish answers before timing. They do not establish player-visible latency.

| Case | Expected result | Independent reference |
| --- | --- | --- |
| Captured 22334, Protection | Survivability downgrade −12.2, Threat best owned +3 estimated, Chivalrous Signet replaced, glyph 135893 | Exact text and clipped icon on the live physical button, exhaustive owned search |
| Captured 2901 | No personal upgrade glyph, clear matching physical row after a completed negative decision | Matching decision and actual icon, never infer from timeout |
| Level 55 Protection gloves | Templar replaces Vice Grips of the Defender, Survivability best owned, Threat possible downgrade | test_bag_hover_explains_the_equipped_glove_swap_before_other_specs |
| Leveling ring 900003 | +5 in Finger1, Blood Ritual Ring replaced, other placement evaluated if effects uncertain | test_ring_proposal_reuses_only_interchangeable_pair_scores |
| Retribution 280061 | 7→6 retains bonus, 6→5 warns once before the spec, distinct family has no false warning | test_short_tip_preserves_exact_soulforge_family_when_the_bonus_changes |
| Level 47 Protection 900009 | Both hands displaced and both purposes lose, unique copy appears at most once | test_each_purpose_respects_unique_pairs_and_two_hand_replacements |
| Tank boots 901203 | 440→430, conditional, no equip-now even with timed Defense | test_defense_requirement_includes_permanent_sets_but_not_temporary_procs |
| Raid trinket 17064 | Equipped copy stays absent from missing results before and after link resolution | replay_forever_raid.lua |

## Brief

| Block | Player outcome or obligation | Evidence or next check |
| --- | --- | --- |
| B01 | Cold decision by 250 ms, valid reuse on first eligible frame | Measure visible output and new scores per frame |
| B02 | Scope includes every affected existing view | Reconcile B03–05 and E29–32 |
| B03 | Views agree for the same question | Compare badge, tooltip, Details, Compare and My Gear using exact keys |
| B04 | Protection Band first, then other builds, equipment and hosts | Run case table and native plus host replays |
| B05 | Scoring, history, badges and frame limits preserved | Compare original evaluator, prior save and callback ledgers, coordinate with Plan 39 |
| B06 | Player sees dependable advice during preparation | Inspect all transitional paints in B07–10 |
| B07 | Both Band outcomes and relevant drawbacks on first personal paint | Reject premature upgrade and single-purpose paint |
| B08 | Compact, held, pressed and repeat deadlines | Evaluate glyph separately from text for each clock |
| B09 | Exact deltas and replacement, native facts preserved, remaining specs finish | Read actual lines before and after settlement |
| B10 | One gap, stationary recovery or terminal reason | Withhold worn link, deliver success and failure, check idle |
| B11 | Distinguish the sources of delay | Reproduce B12–15 against frozen inputs |
| B12 | Cold login with no hidden preparation | Record enter-world, input, first calculation and icon |
| B13 | Retain 850/4900/11500 ms historical observation | Compare B frame ledger cumulative CPU at those timestamps |
| B14 | First readable lines, settlement and clicked Details are separate | Timestamp each actual control |
| B15 | Keep 0.5 ms closed budget and reserve | Count all five frames, callback and excess costs |
| B16 | Safe structural improvements | Check B17–20 separately and together |
| B17 | Relevant copies resolved first or full fallback | Compare unresolved, crossed sets and unique groups to complete inventory |
| B18 | Decision ahead of optional work | Count selected comparisons and other jobs before first draw |
| B19 | Lower pair cost with exact scores and tie order | Differential scoring and visit counts per group |
| B20 | Reuse without stale output | Rebind moved copies, change one dependency at a time and recycle row |
| B21 | Independent observations prove player outcomes | Verify E06–14 and E28–34 |
| B22 | First checkpoint covers finding, eligibility, scoring and drawing | Attribute frame ledger and resolved-input microtrial |
| B23 | Every matched trial passes without displaced work | Report medians, worst, each miss and controls through final idle |
| B24 | One owner, archive and combined qualification | 0c6ed195 registration verified, coordinate clean tips with Plan 39 |
| B25 | Review 10 remains installed | Plan 39 owns release readiness, player owns design and gameplay acceptance |
| B26 | Linked specification included | Both sequence 1 documents verified, E01–34 follow |

## Engineering design and verification

| Block | Player outcome or obligation | Evidence or next check |
| --- | --- | --- |
| E01 | Same decision rules beyond 22334 | Cross-check each selected case above |
| E02 | Matched baseline and independent endpoints | Collect E03–05 |
| E03 | Identical host, inventory, cold cache and package members | Compare archived 15b49a4e, cfb56cb9, 1b33360d and candidate digests |
| E04 | Keep 478 historical calls distinct from first-paint counts | Preserve prior logs and recompute each new counter |
| E05 | Held Alt and original settlement endpoint preserved | Compare actual clipped icon and first useful text to later diagnostics |
| E06 | Clocks include every internal delay | Audit E07–11 |
| E07 | Login and first in-play input timed separately | Record load, earlier work and input CPU without prewarming |
| E08 | Trace native through background and Details | Sample actual first text, facts, identity, request, score, decision, glyph, Alt, settlement, save and completion |
| E09 | Attribute copy, owner, revision, spec, purpose and basis | Validate score counter with known call, reconcile scans, visits, queues, yields, writes and CPU |
| E10 | Instrumentation only diagnoses | Alternate five fresh packaged trials per primary cell, retain all samples, repeat noise with control |
| E11 | No missing, placeholder or wrong paint passes | Measure compact, held, later press, external arrival and total independently |
| E12 | Primary and additional cases remain separate | Audit E13–14 case coverage |
| E13 | Positive and confirmed negative outcomes | Cross two hosts, 20/60/144 FPS, open/closed, three Alt modes and two entry points |
| E14 | Predetermined broader expectations | Use case table, retain rest-of-bag deadlines and external wait |
| E15 | Evidence before optimization and expansion | Follow E16–18 |
| E16 | Identify baseline and prove observers | Fault controls and isolated resolved scoring trial |
| E17 | No hidden cost transfers | Compare resolution, shared decision and pair changes individually then combined |
| E18 | Retain safe fallback and report measured limits | Expand proven paths, report misses before any scope decision |
| E19 | Preserve interfaces and semantics | Review E20–27 against full path |
| E20 | No unsafe exclusion from inventory | Include equipment, unknowns, restrictions, unique, cross-slot and set closure, measure competing work |
| E21 | Shared requests with distinct answers | Race badge-first and tooltip-first through CompareOnce, count true evaluations |
| E22 | Owned, worn and selected bases stay separate | Compare slots, negatives, gains, dependencies, warnings and conditional flags |
| E23 | Reapply all nonlinear and order-sensitive scoring | Compare talent, cap, proc, rounding, threshold and tie cases to full scorer |
| E24 | Preserve alternatives and uncertain paths | Count first-item and bag visits, full fallbacks and repeated placements |
| E25 | Interruptible and revision safe | Detach on leave, hide, failure or reuse, resume concurrent offers at each yield |
| E26 | Valid reuse across cosmetic changes and moves | Mutate links, enchants, gear, bank, talents, effects, encounter, level, phase, model, purpose and native facts |
| E27 | No history loss or arbitrary cutoff | Fresh-process interruption, logout, reload, relog, prior and unknown writer checks |
| E28 | Test coverage and delivery | Reconcile E29–34 with frozen revision |
| E29 | Correct single, pair, weapon, shield and set decisions | Exercise captured and selected cases plus 440 interruption, late uniqueness, bank, suffix, enchants, identical names and precedence |
| E30 | Hosts and adjacent controls remain functional | Run native, live and cached Baganator, bank, equipped, links, rewards, merchants, combat, Alt, rapid reuse and concurrent views |
| E31 | Valid reuse and idle behavior | Compare fresh-process cold, partial, corrupt, changed, restored and large histories, memory, login, save, source change, passive zero-work counters |
| E32 | Ordinary and adaptive limits, no starvation | Frame ledger, full bag deadlines, 100 ms viewport, switch scans and ten-minute zero idle |
| E33 | Observers reject wrong results and delays | Inject swap, stale and missing glyph, premature answer, duplicate score and late paint, preserve stress witnesses |
| E34 | Single coordinated package with separate dispositions | Verify pins, hosts, both Guide generations, winners, prior writers and exact package, report functional and strict results to Planning |

## First checkpoint at 1b33360d

The December 26 live read matched 1.60.1.71619. Offline status verified this
export and 1.60.2.71567. The exact captured host inputs matched Baganator
870 and Syndicator 293. The archive, two source reconstructions and individual
hashes matched all 32 package members per arm. These are developmental
observations for B11–15, B22 and E03–09. They do not qualify a candidate.

| Closed, cold 20 FPS | Calculation ms | Glyph ms | Settled Alt ms | First exact save ms | Over allowance |
| --- | ---: | ---: | ---: | ---: | ---: |
| Review 10 Baganator | 800 | 5650 | 13100 | 34550 | 9 |
| cfb56cb9 Baganator | 800 | 5050 | 12550 | 34000 | 13 |
| 1b33360d Baganator | 850 | 4900 | 12850 | 48050 | 15 |
| Review 10 native | 750 | 4500 | 9600 | 12650 | 5 |
| cfb56cb9 native | 750 | 4000 | 8650 | 9550 | 4 |
| 1b33360d native | 750 | 3900 | 8550 | 27500 | 11 |

Each observed 478 exact score calls by settlement. Archived B's cumulative
CPU still sums to 9.104, 39.940 and 91.855 ms at 850, 4900 and 11500 ms.
The new starting Baganator run used 9.109, 39.649 and 103.221 ms at its
three milestones. Ten simulated settled minutes had no recurring work.

A separate instrumented Baganator run reached the selected lines at 5250 ms
with 135 Band calls, 90 in owned searches. The icon followed at 5300 ms.
The tooltip supplied the decision before the badge worker. Native reached
the same text at 3700 ms and glyph at 3950 ms. All instrumented milestone
CPU sums matched the frame ledgers within 0.001 ms. Another diagnostic
isolated 90 resolved full-loadout calls. Five repetitions took 4.865–5.002 ms
for scoring alone, before any inventory, scheduling, Defense or UI costs.
These calls already exceed five closed-frame slices. This bounds the existing
algorithm only. No change to the approved deadlines follows from it.

The first observer used the later diagnostic row as proof of the owner and
rejected a real visible glyph. The corrected observer checks the actual live
slot, exact painted entry and texture. Independent held-Alt trials read both
lines at 4750 ms on Baganator and 3550 ms on native. Both miss. For E33,
test_forever_band_observer rejects injected wrong replacements, stale, wrong
and absent glyphs, a premature upgrade, a repeated key, a wrong delta and
late paints. A live score counter and full integration controls remain due.
