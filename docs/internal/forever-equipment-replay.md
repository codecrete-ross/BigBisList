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
