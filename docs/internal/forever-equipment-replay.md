## Plan 34A equipment and hover replay

The December 15 development runs used Forever 1.60.1.71427. The local source
export was pinned at `28a0b3411eda620d36866662e04400b8d27cdd2f`. In
`Blizzard_APIDocumentationGenerated/EquipmentManagerDocumentation.lua`
lines 312–327, the synchronous pending event takes no arguments. Completion
reports a boolean result and a nullable set ID. The native consumer is
`Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua` lines 3007 and 3086–3096.
The addon registers both in `BigBiSList:InitUIEvents`. `UI:BeginEquipmentSwap`
reconciles physical slot and bag facts even after failure. The inventory
worker defers an unreadable equipped link and uses the existing incomplete
inventory recovery if the link does not arrive. Active hosts request their
own badges. An active hover can request Alt details from the same comparison
block without a second full roster pass.

The reported package was `6500562e`. On the controlled development fixture,
seven Soulforge pieces favor Spike Crested Bracers by 18.95 points. Six favor
Soulforge by 11.09. The setup differs from the original report. The player's
actual gear, talents, hit and set thresholds still need in-game confirmation.

### Reproduction

Run `python -B -m unittest -v tests.test_forever_plan34` under Lua 5.1.
For paired host checks use the private fixtures and exact package from
[Forever verification](forever-verification.md). Set
`BBL_MEASURE_PUBLICATION=1` on the normal storage hover and adaptive Band
cases. The optional `BBL_SCORE_PATHS=1` trace attributes repeated calls to
the scorer and changes timings. Use separate runs for timing.

For Equipment Manager set `BBL_HOVER_CONTROL=equipment-manager`,
`BBL_HOVER_CACHE=cached`, `BBL_HOVER_WINDOW=open` and each of
`BBL_HOVER_HOST=native`, `baganator` and `baganator-cached`. Use the
existing paired storage fixture with the following driver, changing 60 to
20 and 144 as appropriate.

```sh
lua tests/replay_forever_idle.lua check "$BBL_FOREVER_HOST_FIXTURE" - - 60 600
```

Each of the four bursts per host exchanges six slots with the backpack
across six frames. Assertions cover the intermediate and final scan counts,
slot keys, invalidations, warm requests, return scores and stationary advice.
The final idle tally counts frames with addon activity, so zero is expected.

### Development results

At `4c34191e`, the revision-bound held-hover probe at 60 FPS measured
600, 700 and 617 ms between a completed comparison and a visible primary
verdict on the verified `b72d3622` predecessor. Native bags, live Baganator
and cached Baganator each took one frame in the repaired replay. The old
section was already visible at zero in these cases. Neither that section
nor a pending notice counts as a validated verdict.

At `a8645f5d`, the matched four-switch matrix at 20, 60 and 144 FPS
recorded 36 final scans and zero intermediate scans. All 27 returns to
previously prepared outfits scored zero times. All nine ten-minute idle
periods recorded no recurring work. The seven focused checks, 35 effect
tests and 74 tooltip, style and badge lifecycle tests passed.

First-use work remains significant. In the separate cold captured Band
case, at 20 FPS Baganator reached comparison readiness at 6,450 ms and a
visible primary verdict at 6,600 ms. At 60 FPS those figures were 567 and
617 ms. Native timings were 4,600 and 4,650 ms at 20 FPS, 450 and 467 ms
at 60 FPS. Full detail, actual badge, persistence and idle are independent
clocks. The first native switch at 60 FPS reached a 5.476 ms frame peak.
These are offline replay results only. FullData qualification, rollback,
ordinary-player verification and player acceptance remain separate.

### Combined 34A development replay

The isolated `f2a1b3a1` runtime includes the shared `5aa24c60` baseline,
the external phase fix at `48b835c6` and the saved numerical compatibility
check at `e95d0840`. All 23 batch jobs passed. The phase, focused,
preparation and acquisition, and tooltip and badge suites ran 2, 9, 92
and 75 checks respectively, with some overlap. The phase replay separately
covered stationary and clicked links, all 17 Pix rows, delayed and unavailable
identities, Buyback and compact and expanded provisional items. The comparison
of ready and delayed Pix rows ignores one extra native blank separator.

| 60 FPS combat replay, milliseconds | Native | Live Baganator | Cached Baganator |
| --- | ---: | ---: | ---: |
| Continuous section first seen | 0 | 0 | 0 |
| Revised held comparison ready | 367 | 417 | 267 |
| Revised held verdict visible | 400 | 433 | 300 |
| Separate Band link verdict visible | 683 | 217 | 1217 |

In the separate cold captured Band case, the native and live Baganator
verdicts took 4750 and 6150 ms at 20 FPS, and 483 and 600 ms at 60 FPS.
At 20 FPS, 4650 and 6000 ms elapsed before the primary comparison completed.
Protection compares multiple purposes and checks the actual worn equipment.
The 20 FPS delay remains significant.

Across 36 six-slot bursts, each final loadout had one scan, invalidation
and warm request, with zero intermediate scans and zero scores on 27
returns. Nine ten-minute idle windows recorded no recurring work. Splitting
active badge scope construction across frames lowered the peak input slice
from 5.034 to 1.490 ms and the peak frame from 5.048 to 3.811 ms in these
runs. Aggregate replay CPU increased from 5.787 to 6.075 seconds. Both
revisions scored 2211 times. A separate trial scored once more in the
first live Baganator switch at 144 FPS. Timing limits remain unchanged,
and observed budget overruns remain part of the qualification evidence.

### Independent cold badge clocks

For the captured Band of Mending cold replay, set
`BBL_MEASURE_PUBLICATION=1` and `BBL_MEASURE_BADGE=1`. Use the matched
native and live Baganator hosts separately. The optional Lua 5.1 probe
observes the actual storage policy and decision commit on the test host.
It does not change the addon package or run in the client.

* `gain_ms` is the first completed active-spec storage comparison with an
  eligible gain. This alone cannot authorize drawing a badge.
* `offered_ms` is when the tooltip offers its result to storage. The two
  input fields identify missing, pending or current badge inputs.
* `decision_ms` is the positive storage decision after current inputs,
  exact source, item, specialization and comparison revision are checked.
  `bound` reports whether the decision already has subscribers.
* `requested_ms` is the optional observed refresh request. `draw_ms` is
  the matching host callback. `visible_ms` verifies the actual icon,
  visibility, clipping and glyph. The slower diagnostic observer is separate.

The probe requires all four principal measurements and checks that the
active spec's icon followed its matching decision. A saved direct draw or
a different item fixture requires a separate probe.
