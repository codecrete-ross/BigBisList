# Forever purpose and stability implementation evidence

Scope: Forever client 1.60.1.71037, unpublished 0.15.0 candidate. Anniversary
data and release preparation remain paused. Live gameplay acceptance is pending.

## Why the prior checks missed the reported problems

The investigation reproduced two lifecycle failures despite 69 existing tooltip,
rendering, and performance tests passing. An ownership coroutine exception left
its pending handle set, preventing later equipment events from starting work.
Separately, cached name/icon metadata with unavailable stats repeatedly triggered
an immediate load callback, invalidation, and native tooltip reconstruction:
61 requests and 60 rebuilds in 120 frames. A synchronous callback replay was also
unbounded. Neither successful worker completion nor nominal item-loading tests
covered these terminal and intermediate states.

These are demonstrated defects, not proof that either alone caused the user's
current empty Guide. Native rendering, font support, and the original live session
still require the user's acceptance results.

The recent development sequence explains the integration pressure:

| Commit | Change | Relevant interaction |
| --- | --- | --- |
| `efee380d` (Nov 18) | Unified activity rankings | Mixed survival, threat, and recovery into one ranking. |
| `ffa5e217` (Nov 19) | Best-owned comparisons | Added owned loadout selection, but alternative purposes reused the default baseline. |
| `ffb8a5f2` (Nov 19) | Responsive, actionable advice | Increased background work and asynchronous publication. |
| `5693519f` (Nov 21) | Guide and bank stabilization | Added staged Guide/cached ownership paths and compact presentation. |
| `e9d78e98`, `3dff2e58` (Nov 23) | Hover explanations and prepared advice | Added deferred explanation work interacting with item callbacks. |
| `6e6e1a6b` (Nov 24) | First-open and complete-stat fixes | Improved individual cases without proving integrated failure recovery. |

The compact renderer bypassed the recommendation color resolver. Several item
entries explicitly requested a native control instead of an item row. Those were
code paths, not presumed client rendering failures. Expanded text also contained
font-dependent arrows/minus signs and competing point terminology.

## Implementation stages

1. Shared worker completion, cancellation, and failure cleanup; stale publication
   rejection; ownership/Guide recovery with the previous valid view retained.
   Item metadata and stats now have separate readiness. Item requests are shared,
   facts are compared before invalidation, and three delayed retries follow the
   initial attempt. A missing callback times out; earlier request callbacks cannot
   publish into a retry. Exhausted items wait for relevant events or explicit
   refresh. Tooltip presentations are compared before native reconstruction.
2. Shared item rows for item actions, pooled role/identity resets, shared
   recommendation colors, ASCII arrow/minus replacements, consistent points and
   percentage-point wording. The outfit percentage is labeled a Guide reference
   score, separate from personal purpose advice.
3. Versioned purpose projections and independent legal owned baselines, including
   exact variants, paired slots, unique limits, bank items, and weapon/shield
   replacements. Outside the compared slot group, caps use the equipped loadout.
   Explicit selected-item comparisons retain that selected reference.
4. Guide shortlist, My Gear, ordinary/expanded tooltips, bag marks, and quest
   choices consume the same ordered purpose evaluations. Quest choices and
   shortlist competitiveness never compare points across different purposes.
   Saved comparison version 4 invalidates derived advice, preserving preferences,
   inventory records, and bank history.

The Defense safeguard uses permanent loadout stats, including active set bonuses,
passive effects, and exact modifiers. It excludes temporary proc/on-use Defense.
The live skill baseline subtracts the same permanent equipment contribution,
avoiding double-counted set Defense. Crossing below the supported raid reference
qualifies the result and suppresses unconditional equip advice.
Defense skill changes also invalidate personal advice, and the observed Defense
signature is part of persisted comparison identity. Unchanged skill events do
not repeatedly rebuild those comparisons.

## What the scoring audit establishes

The per-specialization review is
[`purpose_review.json`](../../data/canonical/forever/purpose_review.json).
It records 28 specializations across four leveling bands and Pre-Raid: 140
contexts, with source, client build, activity, units, assumptions, talent
operations, coefficient provenance, and unresolved mechanics. See the
[scoring guide](forever-scoring.md#november-24-purpose-and-stability-revision)
for the model and source boundaries.

Guides establish purpose and ordered priorities, not numeric exchange rates.
The leveling coefficients remain editorial estimates. Existing published
endgame marginal coefficients stay scoped to their benchmark; sources sharing
WoWSims ancestry count as one model family. The original 56 numerical approval
fixture groups retain their expected values. Rebinding their model digests does
not claim new calibration. The 140-context checks exercise externally supported
mechanic directions, effective talent conversions, and rating units; Python/Lua
agreement alone is not treated as evidence of real combat accuracy.

Tanks compare physical survival and threat; healers compare sustained healing and
throughput. Damage projections remove the editorial survival budget. Additional
short-fight purposes exist only where reviewed coefficients already exist.
Leveling tank attack tables explicitly assume a fully trained enemy two levels
higher; endgame does not impose a 440 Defense target on leveling characters.
Defense continues to contribute beyond critical-strike protection. Positive
Warrior endgame block/threat coefficients are retained. Unsupported block-triggered
threat and resource returns qualify relevant swaps instead of borrowing a
physical-survival coefficient.

The permanent boots regression uses the exact Defender suffix. At level 56 the
retained estimate favors Shieldplate Sabatons in both projections; the existing
level-60 threat benchmark favors Revenant Boots of the Defender, while survival
favors Sabatons. This demonstrates scope sensitivity, not a universal item winner.
Mixed Agility coefficients, encounter damage mix, proc uptime, resource feedback,
and target-count/rotation changes remain explicit model limitations.

## Verification ledger

Logs are local development artifacts under `build/`; they are not packaged.

- The first combined 358-test run failed with 22 failures and one environment
  error. Failures included obsolete blended-score/text assertions and actual
  My Gear purpose-action and item-loading lifecycle gaps, which were fixed.
- Intermediate surface runs also failed; their results are retained in
  `purpose-surface-tests.log` and `purpose-targeted-*.log`. Tests were updated to
  assert purpose baselines, stat contributions, and uncertainty rather than keep
  the old scalar winner. The banked-chest replay now proves both the lack of an
  improvement over bank gear and the isolated value of five Defense.
- The Git fixture failed twice inside the Windows sandbox because MSYS could not
  create its local named object. The same narrow fixture passed outside that
  sandbox. This was not recorded as an addon pass or hidden by a blind rerun.
- The expanded runtime integration run passed 118 tests in 290.503 seconds
  (`purpose-integrated-runtime.log`). Shared UI/release tooling passed 30 tests
  in 21.089 seconds (`purpose-shared-checks.log`). The subsequent permanent-Defense
  regression failed before the fix and passed with the nine purpose checks.
- A subsequent ownership review added failing regressions for an event arriving
  during a failed scan and an exception during result publication. Both defects
  were fixed: newer work is retained and publication failures still produce a
  recovery notice after their pending handle has cleared. A Guide-row replay
  also asserts zero tooltip resets for repeated unchanged advice.
- Interrupted Guide generations were superseded after implementation defects
  were found; they were never published as validated candidates.
- The metadata-without-stats replay now bounds requests to the initial attempt
  plus three retries, reaches stable unavailability, and recovers on a data event.
  Unchanged warm presentations cause zero addon-triggered tooltip rebuilds.
- Lua 5.1.5 executes the replays. Inside the Windows sandbox the legacy standalone
  compiler has a system-DLL relocation failure; it runs successfully in the
  release gate outside that sandbox. A verified Lua 5.1 runtime `loadfile`
  fallback also provides required compile-only syntax checking. Its test proves
  compilation does not execute the source and rejects invalid Lua.
- The initial clean-commit gate passed 369 Forever tests, 16 gear workflows,
  14 shared release tests, and standalone Lua 5.1 compilation. It was stopped
  during canonical validation after an adversarial replay found that an older
  Guide-row refresh could reset a later hover of the same row. The original log
  remains in `purpose-release-gate-initial.log`. Publication now checks the hover
  generation as well as the owner and bound item. The focused replay first
  exposed a missing test-tooltip initialization; after correcting that fixture,
  all 56 relevant checks passed in 37.789 seconds. A negative control without
  the publication guard fails at the expected stale-hover assertion.
- Preliminary timing stopped on an obsolete My Gear wording assertion; after
  asserting the two purpose verdicts, the same scenario passed. No frame-budget
  limit was relaxed. The later final-candidate timings use the rebuilt payload.

## Final candidate timing and generation

Both Guide payloads were regenerated from the frozen scoring/compiler inputs;
the input/body digest check passes. `purpose-guide-generation-candidate.log`
records all nine class outputs. Shared source review and syntax checks found no
whitespace errors or PowerShell parse errors.

The following Lua 5.1 `os.clock` measurements use the combined runtime and rebuilt
payload. They are offline measurements on this host, not measured game FPS.

| Scenario | First complete viewport | Largest measured interaction |
| --- | --- | --- |
| Protection Guide, comfortable | Frame 1 | 3 ms |
| Retribution Guide, comfortable | Frame 1 | 2 ms |
| Protection Guide, compact, 900x500 details | Frame 1 | 2 ms |
| Protection My Gear, comfortable | Frame 1, 4 ms | 2 ms |
| Protection My Gear, compact, 900x500 details | Frame 1, 3 ms | 3 ms |
| Protection Pre-Raid Upgrades / BiS List | Frames 1 / 2, 3 / 7 ms | 1 / 2 ms |

Warm Guide reopens and hovers measured below the clock's millisecond resolution.
These scenarios made zero full-ranking requests and zero unindexed level-summary
requests. Addon source loading measured 1.139–1.351 seconds, login event work
0.124–2.155 seconds, and retained simulated Lua state 167.6–191.8 MiB. Loading and
login work are reported separately from interactive frame budgets.

The first final endgame run failed at a rounded 4.0 ms peak. That run remains in
`purpose-final-timing.log`; its original unrounded peak was not captured. A
deterministic arithmetic replay demonstrates that four milliseconds can subtract
as 4.0000000000001137. The harness now records unrounded endgame timings and allows
one nanosecond of floating-point error, retaining the 4 ms / 50 ms / three-frame
budgets. The diagnostic run measured a 3 ms peak; the final run measured 2 ms
(`purpose-timing-endgame-diagnostic.log`, `purpose-timing-endgame-final.log`). This
does not establish that every future frame or native client run meets the budget.

After the hover-generation repair, the Protection Guide timing replay again
published its first viewport on frame 1, with a 2 ms peak background slice,
2 ms route click, and zero full-ranking or unindexed-summary requests
(`purpose-hover-generation-timing.log`).

The authoritative `-FullData` gate ran from clean runtime candidate `0a45dd13`.
`build/purpose-full-release-gate.log` records:

- 370 Forever tests passed in 432.392 seconds; 16 gear workflows passed in
  79.952 seconds; 14 shared release tests passed in 3.212 seconds. Lua 5.1.5
  executed the replays, and the standalone Lua 5.1 compiler checked the manifest.
- Canonical validation, generated Lua consistency, committed-source audit,
  strict Pre-Raid coverage, and equipment-corpus fidelity passed.
- All nine class indexes were rebuilt independently. Both Guide payloads matched
  the rebuilt output.
- The reviewed 0.15.x exception passed: 3,448 uncovered leveling combinations
  and 242 pending items, with zero new/reopened cells or changed candidates
  against `5693519f0e32cd5090ba08b2b2325f5544b82e31`.
- Strict scoring verification passed all 56 existing approval groups with no
  issues or missing contexts. Its retained benchmark build is 1.60.1.70959;
  this is not a claim of new numerical calibration for the 140-context purpose
  review targeting 1.60.1.71037.
- The gate exited 1 only at required gameplay acceptance: the reviewer, build,
  evidence, artifact-specific checks, and live startup/first-open timings have
  not been supplied. The full release gate has **not passed**.

The explicit local prerelease deployment passed its scoring, coverage, generated
data, and compile checks, copied 25 entries with hash verification, and preserved
saved settings and bank history. A separate installed-artifact digest matched
the source before and after independent Guide verification. The local archive
also passed CRC and per-entry source-hash checks:

- Archive: `dist/BigBiSList-0.15.0-forever-prerelease.zip` (48,197,656 bytes).
- Archive SHA-256: `5da24e8a8da77751595b48398f64977fd11db3eaea4b94ecce913bcbfd1d9fa1`.
- Runtime artifact digest: `374d705deaeb05c18205765dc3719af882cfcd7b6ac4d7956664f902586cf0bb`.
- Install target: `G:/Battle.net Games/World of Warcraft/_forever_/Interface/AddOns/BigBiSList`.

This outcome was recorded in an internal-documentation-only follow-up; it does
not change the tested runtime artifact. Follow the [release playbook](release-process.md)
after live acceptance, including a fresh clean-commit gate before tagging.
Anniversary data/release checks were intentionally excluded because that work
remains paused. No public tag or release was created.

## Live acceptance

`data/canonical/forever/live_acceptance.json` remains pending. The user verifies
stable Guide contents, styled item rows, rarity-tier recommendation colors,
readable expanded tooltips, equipment/bag/bank updates, and no stationary-hover
flashing in Forever. Offline timing and UI replays do not substitute for this.

## Failed live run and follow-up candidate

The user rejected the installed candidate: the Guide remained empty, the game
stuttered even after closing it, BugSack showed no new error, and the native menu
tooltip attributed about 80% addon CPU usage to Big BiS List. That percentage is
the user's client display reading, not an independently measured percentage of
machine CPU. The latest saved comparison identifies client build 71091. The user
disabled the addon during a dungeon. Live acceptance has **failed for the prior
artifact** and remains pending for any replacement; no game automation was used.

The Retry button was also shown during normal preparation after 50 ms. It did
not prove that an error had occurred. The follow-up shows it only for an actual
reported failure, preserving its recovery action.

Two new negative controls reproduced unbounded same-frame polling. With a spent
frame budget and a dispatcher draining ready timers, the worker and Guide paint
loops each executed 100 callbacks without allowing time to advance. Continuation
timers now have a positive delay, the worker retains its dispatcher reservation
through completion callbacks, immediate work slices respect the shared budget,
and repeated UI refreshes wait for a new frame. Tiny native layout rounding
differences now use the same half-pixel tolerance as the surrounding layout,
instead of discarding prepared rows. These are reproduced defects; they are not
proof that the live client's timer behavior caused all the reported stuttering.

Logout/reload now saves one bounded `runtimeDiagnostics` snapshot under the
existing character database. It records event counts and times, worker counts
and outstanding job summaries, item readiness totals, and Guide publication
state. There is no periodic sampling loop or growing trace. This supplies
evidence for silent failures when BugSack has nothing to report.

A private offline replay reconstructs the saved level-56 Protection loadout,
including carried gear and the recorded bank, and exercises native item-fact
callbacks and the Baganator widget contract. It settles with the Guide open and
closed over 1,800 simulated frames; it does **not** reproduce the sustained live
CPU load. The earlier replay measured about 0.85 seconds of synchronous startup
preparation; supplying the recorded observed item facts raised that to about
1.1 seconds. Previous first-viewport figures measured opening **after** this
work and must not be presented as total first-load times. The candidate removes
precomputation of My Gear advice when another workspace is remembered. Startup
preparation itself remains synchronous; its cost is reported separately.

Private saved-variable copies and exploratory replay scripts remain ignored
under `build/live-stutter-2026-11-24`; they are not packaged or committed. The
replacement's verification and installation evidence follows below. Do not infer
live acceptance from the offline passes.

### Native completion loop and cold publication

The decisive additional reproduction models the native listener firing an item
callback before the addon receives the same `ITEM_DATA_LOAD_RESULT` event.
[Blizzard's callback implementation](https://raw.githubusercontent.com/Gethe/wow-ui-source/live/Interface/AddOns/Blizzard_ObjectAPI/Mainline/AsyncCallbackSystem.lua)
requests item data when registering a callback and dispatches callbacks from
that event. Our successful-event handler called `RetryItemStats`, which registered
another request after the callback had cleared its pending handle. The replay
produced **121 requests and 120 callbacks in 120 frames, with zero errors**, for
one already-readable item. This is a feedback loop missing from the earlier
fixtures, which invoked callbacks without their corresponding native event.

Successful events now inspect the available facts without requesting the item
again. Missing facts do not restart exhausted retries. A later event carrying
readable stats can still update comparisons; failed metadata requests can consume
the newly available presentation through the same completion function. The
regression now performs one request and one callback. Both callback orders,
synchronous and delayed delivery, permanent missing stats, and later recovery
are covered.

Cold-item replay also exposed a long first-page delay after this loop was fixed:
the Guide withheld every row until all slots finished. It first published at
frame 1,530 (25.5 seconds at the replay's simulated 60 Hz). The Guide now publishes
finished slot buckets while the remaining comparisons continue, explicitly
labeling that state. Unfinished buckets are never rendered. The first viewport
in the same saved-character scenario appeared at frame 171 (2.85 simulated
seconds); the complete comparison still takes longer in background. These frame
counts are offline measurements, not native-client timing guarantees.

The within-reach query also now distinguishes completion from a cleared worker
handle. Closing and reopening can restart cancelled work, including a completed
query whose legitimate result is empty. A failing-before/passing-after replay
covers that lifecycle independently of the item-event loop.

### Follow-up verification

The final combined run executed **139 tests in 276.700 seconds**, with no failures
or skipped Lua coverage. It covers recovery, Guide performance, tooltips,
acquisition highlights, render transactions, owned inventory, gear workflows,
and layout regressions. Lua 5.1 also compiled all 22 manifest source files.

The preceding combined attempt is retained in
`build/live-stutter-2026-11-24/final-candidate-tests-attempt1.log`: five subcases
failed because they asserted that the first visible viewport had already finished
every slot. The revised assertions allow at most an initial and completed page,
verify the current equipped identity on **every** publication, await completion,
and still reject duplicate-event redraws. The three focused tests passed before
the final combined run. No runtime failure was erased by simply rerunning it.

All nine class indexes and the catalog were regenerated. Comparing their bodies
with the prior commit confirmed that scoring values and item data were unchanged;
only generated input signatures and their guards changed. Both Guide-index
freshness and `generate_lua.py --flavor forever --check` passed.

Timing evidence, with startup separated from opening an already-prepared page:

- The final saved-character cold replay loaded files in 1,204 ms and prepared the
  remembered workspace in 907 ms. Its first viewport contained an item result
  at frame 173 (2.88 simulated seconds after opening). All 56 item results were
  published at frame 1,411 (23.52 simulated seconds). Four cold items produced
  four completion callbacks/events. All workers drained, with no errors; the
  final 600 frames added zero native reads, callbacks, refreshes, or bag redraws.
- A second instrumented cold replay measured every harness frame: its maximum
  was 7 ms, at frame 105. It first published at frame 168 and completed at frame
  1,532. This exceeds the 4 ms interaction target if attributed wholly to the
  addon, although the whole-harness measurement includes simulated native APIs.
  Preserve this result; the narrower interaction passes below do not erase it.
- The supported-build Protection Guide replay measured 1,175 ms for file load
  and 1,342 ms for login preparation. After preparation, the first viewport was
  on frame one, with a 1 ms measured addon-frame peak, 3 ms route click, and no
  full-ranking request on hover. The Protection My Gear replay measured a 4 ms
  first viewport and 3 ms peak interaction. Both asserted their existing timing
  and identity contracts successfully.

The finite cold comparison cost and synchronous startup preparation remain
limitations. These results establish bounded offline progress and idle behavior;
they do not establish native-client frame times or resolve the user's live CPU
reading without a new client run. The replacement remains a local prerelease.

The rebuilt archive contains 25 entries and passed CRC, exact entry-list,
per-file source equality, and runtime artifact-digest checks:

- Archive: `dist/BigBiSList-0.15.0-forever-prerelease.zip` (48,200,483 bytes).
- Archive SHA-256: `444d0e3e0b843e34044d8988caea2bac0e028596cde4795b0ad303b2f45c166b`.
- Runtime artifact digest: `333a922e7cb8ae3f7f339e7abbc76f1b3f4324154317fa9b8a5e9b10ea5d5b85`.

The prior archive is retained in the ignored evidence directory. The replacement
has not been tagged or publicly released. A new clean-commit `-FullData` release
gate remains required before tagging; it was not substituted with these focused
checks. Anniversary data generation, source review, and coverage remain paused.

The official `scripts/deploy.ps1 -Flavor forever -Prerelease -NoClean` run then
passed its strict scoring audit, reviewed leveling exception (3,448 uncovered
combinations), complete Pre-Raid coverage for 28 specs, generated-data check,
and Lua compile preflight. It copied and hash-verified 25 entries to
`G:/Battle.net Games/World of Warcraft/_forever_/Interface/AddOns/BigBiSList`.
An independent post-install check verified exact source equality for every
entry and the artifact digest above. Saved settings and bank history were not
changed. The addon remains under the user's control for re-enabling and live
acceptance after the dungeon; no game operation was automated.
