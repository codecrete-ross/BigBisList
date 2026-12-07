# Forever upgrade colors and runtime hardening

Local Forever candidate. The installed client at review was 1.60.1.71139.
The [compatibility review](forever-71139-scoring-compatibility-2026-11-25.md)
records why this build stays qualified. Scoring weights and the previously
verified client support are preserved. Live acceptance remains pending.

## Behavior

- Tooltip purpose groups and item badges use the actual legal personal swap.
  Green is a slight gain, blue starts at 2 points and 5%, purple at 6 points
  and 15%, and orange at 12 points and 30% of the displaced role score. We
  use the lower unrounded net or role gain. Empty slots use green. Confirmed
  downgrades are red, comparable results are amber, and uncertainty is gray.
  Native quality and Guide placement are separate.
- The weakest and strongest comparisons can appear in the same tooltip. The
  badge uses the strongest eligible purpose for its chosen spec. The opaque
  tooltip accent and the exposed edges of the 16 px badge carry the same color.
  A scoped refresh can publish a changed tier once during the same hover.
- Native item requests settle on failure, ignore stale completions, and release
  recycled row subscriptions. The corrected native unique limit count and
  category ID flow into legal loadout checks and versioned comparisons.
- Failed preparation retains the last valid content. Retry restarts the failed
  view or explanation. Optional Baganator registration gets a bounded retry.
- Native callbacks, addon events, tooltip publication, scroll work and worker
  completions share accounting. Nested work contributes to the frame only
  once. Reload diagnostics keep Blizzard millisecond metrics separate from
  the menu percentage.

## Regression evidence

Before the fixes, the Lua replays reproduced twenty native requests after
twenty redraws, a unique category ID of 777 being used as the limit, a worker
starting after a measured 5 ms event in the same frame, and Baganator
registration failing without recovery. The native presentation replays
reproduced the lost tooltip tier and the spec icon covering the badge color.

An intermediate presentation run exposed the text-only tooltip losing its
fallback after a native clear and two acquisition refresh cases. Those cases
are retained in `build/forever-hardening-surfaces-targeted.log`. The corrected
focused run passed 22 tests under Lua 5.1 in `build/forever-hardening-surfaces-final.log`.
The initial broad UI run also exposed two static checks tied to the old entry
points. That run remains in `build/strength-ui-checks.log`.

The scoring, purpose and stat calibration suite passed 68 tests in
`build/strength-scoring-checks.log`. The strict scoring audit passed all 56
contexts and strict Forever Pre-Raid coverage passed all 28 specializations.
The audit validates the committed scoring model and its evidence.

The broad Lua 5.1 integration run (`build/strength-combined-checks.log`)
executed 280 tests. Its only failure was the exact first-open Gear Guide error
copy. Restoring that copy through the shared recovery handler passed all four
focused replays in `build/strength-guide-retry-verified.log`, including the
unchanged failing replay. Leveling coverage was 3,448 uncovered combinations
with reviewed rules, zero review issues, and no validation errors, as permitted
by the existing local Forever prerelease exception.

The 144 FPS Equipped smoke ran alongside generation and other tests. It
confirmed a visible shell and actionable rows followed by idle, but observed
58 ms measured addon work and 115 ms whole-harness frame peaks. These are
concurrent-load diagnostics and are retained separately from the timing sweep.

## First isolated timing sweep

The replays use the actual Forever TOC and the saved-character fixture on
client build 71139. Rendering latency is simulated at the selected frame
rate. Addon frame costs and TOC phases use the Windows Lua 5.1 host clock.
Every frame is retained in `build/strength-<fps>-<cold|warm>.csv`. The
corresponding logs retain each measurement and replay failure.

| FPS | Cache | First visible | Complete | Validated cached | Active P95 | Peak |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 15 | Cold | 9,133 | 74,400 | — | 4 | 27 |
| 15 | Warm | Failed | Failed | Failed | 3 | 10 |
| 30 | Cold | 3,600 | 28,900 | — | 3 | 8 |
| 30 | Warm | 700 | 2,067 | 2,067 | 3 | 4 |
| 60 | Cold | 2,100 | 18,483 | — | 5 | 35 |
| 60 | Warm | 450 | 1,800 | 1,800 | 4 | 17 |
| 144 | Cold | 1,097 | 6,667 | — | 4 | 103 |
| 144 | Warm | 125 | 444 | 444 | 3 | 4 |

All values are milliseconds. The shell was visible on frame one in every
case. At 60 FPS My Gear showed first and complete visible advice at 250 and
1,300 ms and measured 5 ms active P95 / 8 ms peak. The 60 FPS Guide loaded its
TOC in 2,683 ms cold and 2,947 ms warm, separate from post-world work. Successful
replays settled with no preparation jobs or native-data polling. The 15 FPS
warm replay stayed empty because its completed page belonged to a superseded
ownership snapshot. A publication check rejected the page, and the already
current inventory needed no scan result to trigger another render.

## Final timing sweep

The remembered workspace now uses the shared snapshot publisher so a yielding
startup scan cannot replace a published snapshot. When the Guide rejects a
superseded query, it requests a replacement for the current snapshot instead
of depending on another inventory change. Two deterministic regression replays
cover startup scan ordering and rejected publication, and the original warm
15 FPS replay now completes. The first failure and the isolated recovery are
retained in `build/strength-15-warm.log` and `build/strength-15-warm-recovery.log`.

| FPS | Cache | First visible | Complete | Validated cached | Active P95 | Peak |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 15 | Cold | 8,733 | 53,400 | — | 3 | 28 |
| 15 | Warm | 1,400 | 4,867 | 4,867 | 3 | 3 |
| 30 | Cold | 3,700 | 24,900 | — | 3 | 11 |
| 30 | Warm | 867 | 3,000 | 3,000 | 3 | 5 |
| 60 | Cold | 1,600 | 12,017 | — | 3 | 4 |
| 60 | Warm | 317 | 1,150 | 1,150 | 3 | 3 |
| 144 | Cold | 833 | 5,729 | — | 3 | 28 |
| 144 | Warm | 194 | 507 | 507 | 3 | 4 |

All nine final replays passed their functional assertions and stopped polling.
The shell was visible on frame one. At 60 FPS, My Gear first showed advice at
250 ms and completed at 1,200 ms, with a 3 ms active P95 and 4 ms peak. The
Guide TOC took 1,342 ms cold and 1,568 ms warm. Frame ledgers and logs use
`build/strength-postfix-*` and preserve the cost of publication, including
individual overruns. The 60 FPS validated cache, cold Guide completion, and
active frame P95 targets remain unmet. The first run's 103 ms peak is still
recorded above. Live client responsiveness has not been measured.

Both packed Guide bundles were compiled with Lua 5.1. Their ranking bodies
match the old bundles byte for byte after substituting their new generation
signature. The Forever data file retains its previously verified SHA-256 and
the canonical data inputs did not change. The Guide index digest check ran
against the regenerated files. The earlier full generator check was stopped
while the packed files were stale. This was local prerelease work, so the
public clean-commit release gate was outside this verification.

## Local candidate

`build/strength-candidate/BigBiSList-Forever-local.zip` contains the 25
files selected by the Forever TOC and runtime assets. Every archive member
matches its source SHA-256. All packaged Lua files compiled under Lua 5.1.
The archive SHA-256 is
`26eaad4e285aeadab614cb29318501199b22d22524314e079a246358b9c3523e`, with
individual hashes in `build/strength-candidate/candidate-manifest.json`.

The final candidate passed all 55 focused tests in
`build/strength-final-candidate-checks.log`, including the two warm Guide
regressions and the original first-open error/Retry replay. Packaging did
not touch the game installation or saved variables. Visible color parity,
stationary hover behavior, and play responsiveness remain live acceptance
checks. Personal results that depend on unverified 71139 mechanics retain
gray qualification.
