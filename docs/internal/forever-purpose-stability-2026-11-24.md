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
