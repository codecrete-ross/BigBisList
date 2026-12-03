# Background preparation candidate

Scope: local Forever candidate on `codex/wow-forever`, based on `35dd55bb`.
Anniversary data and public release work remain paused. Live acceptance is pending.
No weights, canonical equipment facts, saved settings, ownership records, or bank
history were reset or changed.

## Implementation

- One idle-disabled dispatcher accounts for preparation, controls, painting, and
  publication. Visible work has a 2 ms budget; background/combat work has 0.5 ms.
  Cooperative checkpoints target 0.5 ms; indivisible calls can overrun and are
  included in measured totals. Clock/dispatcher overhead cannot starve all work.
- Shared preparation requests track signatures, progress, partial/ready/waiting
  results, failures, cancellation, and the last valid result. Terminal cleanup
  releases handles, including failures in publication callbacks.
- Login prepares My Gear and the remembered view. Hidden equipment changes start
  replacement work. Direct refreshes queue preparation. Ownership checks compare
  semantic snapshots, and publication validates exact current locations without
  requiring the event queue to become empty.
- The shell opens before construction finishes. My Gear shows identities before
  advice. Guide groups publish progressively while preserving hovered rows.
  Changed inventory retains rows with Updating instead of stale equip advice.
- Derived comparison cache version 5 retains three contexts, 256 comparisons,
  My Gear slots, and one page of at most 100 entries per context. Keys cover
  data/model/client versions, talents, level/spec, exact owned links, bank records,
  observed facts, defensive inputs, and page filters/progression dependencies.
  Qualified comparisons retain uncertainty through saved-state serialization.
- Tooltips share short purpose rows and one details hint. Expanded advice separates
  comparison names, points, and decisive differences. My Gear labels use actual
  font measurements. Comparison rows use the same short verdicts.
- Upgrade badges occupy an 18 px square at the icon's top-right corner, with a
  12 px spec icon and filled recommendation-color background. Secondary arrows,
  banners, and the former glow are hidden. Future/sell fallbacks remain supported.

## Regressions and checks

Tests were added and observed failing before repairs for the original font-height,
unchanged-event publication, and hidden-equipment issues. Additional failures
found and repaired during integration include unreadable-inventory retry loops,
first-group-only publication, dispatcher overhead starvation, partial window
construction recovery, synchronous direct refreshes, missing My Gear guide
history, stale advice while replacing an inventory snapshot, and reopening a failed
My Gear preparation. Failure reopening now uses the same recovery path in all
Forever views.

Fresh Lua 5.1 processes serialize and reload derived state. Replays check matching
caches and changed builds, models, talents, levels, exact links, equipment, bank,
observed facts, and page dependencies. Runtime coverage includes item callback
ordering, terminal failures, all five available Forever data views, recycled rows, font sizes/scales,
minimum window geometry, stationary hover stability, paired slots, and purposes.
Enhance remains intentionally hidden in Forever by the pre-existing navigation
policy. Shared enhancement rendering is covered by the compatibility UI suite.
Navigation replays explicitly assert that the requested tab was actually selected;
the initial all-view test omitted that assertion and overstated Enhance coverage.

The 233-test runtime/scoring/rendering integration run passed with Lua 5.1 and
no skips (`build/preparation-combined-verified.log`). A subsequent populated
endgame-view replay also passed. An additional 150-check UI run had 140 passes
and ten obsolete source-text check failures; nine were reproduced against the
unchanged starting commit using read-only `git show` sources. The tenth expected
the former synchronous Wishlist renderer. Updated architecture assertions all
pass (80 checks, `build/preparation-static-updated.log`). These source checks are
supplementary; behavioral replays establish publication and rendering correctness.

The first combined runtime, scoring, rendering, cache, and UI candidate suite passed **386
checks with Lua 5.1.5 and no skips** (`build/preparation-verified-candidate.log`,
683.621 seconds). This includes the final reopening, selected-view, and explicit
purpose-tie regressions. The formatter now preserves an evaluated tie despite
floating-point residue.

Timing then exposed two additional defects, both reproduced before repair:

- Wishlist row binding still called the personal scorer synchronously. Its
  `CreateDataRow` call measured 9–10 ms (and the enclosing frame reached 16 ms).
  The Wishlist query now prepares its advice, and row binding reuses it. The
  regression asserts that comparisons run inside a budgeted worker and never
  inside row binding, retain meaningful advice, and are reused on refresh.
- Guide painting used only already-recorded frame time, overlooking preparation
  in the active dispatcher. The regression spent 1.75 ms preparing, then observed
  another 2 ms painting in the same frame. Painting now uses shared frame
  accounting; the same replay stops at 2 ms and completes on later frames.

The final combined run including these two regressions passed **388 checks in
522.638 seconds**, with Lua 5.1.5 executing and no skips
(`build/preparation-verified-final.log`). The clean-commit `-FullData`
gate is deliberately not run: this is local prerelease work, with no public
release or tag. A later publication must follow the release playbook.

## Timing method and unresolved targets

`tests/replay_forever_preparation.lua` loads the actual Forever TOC with anonymous
level-56 Protection Paladin inventory facts. Native item facts are available.
Cold and restored-cache runs start fresh Lua 5.1 processes. File parsing is
reported separately from post-world preparation. The replay records every frame,
including publication, and verifies eventual completion plus five seconds without
idle polling. Active-frame percentiles are reported separately so idle frames do
not conceal preparation cost. Windows `os.clock` has roughly 1 ms resolution here;
these are offline measurements, not a substitute for Blizzard's client profiler.

The final sweep ran with test and generation jobs stopped. Logs and every-frame
ledgers are `build/preparation-final-<FPS>-<cold|warm>.log` / `.csv`. Warm runs
load serialized comparison/page state in a fresh process. All durations below
are milliseconds; first/full refer to the Guide.

| FPS | Cache | First | Full | Active addon P95 | Addon peak | Frames over 2 ms |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 15 | Cold | 6333 | 41467 | 3 | 4 | 51 |
| 15 | Warm | 1800 | 5867 | 3 | 4 | 14 |
| 30 | Cold | 3300 | 21467 | 3 | 4 | 64 |
| 30 | Warm | 600 | 1900 | 3 | 3 | 8 |
| 60 | Cold | 1417 | 10650 | 3 | 4 | 77 |
| 60 | Warm | 317 | 1267 | 3 | 4 | 6 |
| 144 | Cold | 556 | 4014 | 3 | 4 | 49 |
| 144 | Warm | 174 | 493 | 3 | 3 | 14 |

At 60 FPS, visible My Gear advice appeared at 167 ms and all owned-item advice
at 917 ms. Cold Upgrades, By Slot, and Wishlist first content appeared at
233/133/250 ms respectively. Their addon peaks were 4/3/3 ms. My Gear's peak was
4 ms. Wishlist row binding measured at most 2 ms in the final sweep; a focused
post-fix replay measured 1 ms. Corresponding logs/ledgers use `Equipped`,
`Upgrades`, `By-Slot`, and `Wishlist` in place of the FPS/cache suffix.

The shell opens synchronously with construction deferred. In the final 60 FPS
Guide runs, TOC file parsing took 1276 ms cold / 1267 ms warm; it is excluded
from post-world timings. Addon-loaded/login/enter-world event handlers measured
0–1 ms each, separately from the queued initialization they start. The replay
opens immediately after entering the world. Background preparation before a
later open is covered by functional tests, not used to improve these timings.

Every final run completed and settled with no preparation jobs or native-data
polling for the following five simulated seconds. The warm Guide reused 59 of
60 comparison lookups and its saved page; cold compared 933 candidates.

**Acceptance remains incomplete:** the 100 ms cached-first-viewport, 10-second
cold shortlist, and 2 ms active-frame P95 targets are missed. The final peak was
4 ms, but earlier outliers below remain recorded. Idle frames yield a much lower
aggregate P95; they are not used to claim that active preparation meets budget.

The preceding candidate sweep measured 60 FPS cold content at 1367 ms / 9850 ms
full and warm at 317 ms / 1183 ms. Its first 15 FPS cold run did not complete
within the original 45-second replay limit (`preparation-candidate-15-cold.log`).
The extended 90-second replay completed at 43933 ms and recorded a 12 ms peak.
The final low-FPS replays retain that 90-second observation window. The original
failure is not replaced or treated as a pass. Earlier integration sweeps also
recorded 10 ms peaks. A supplementary high-resolution host reproduced the
Wishlist binding overrun, but uses a different 32-bit Lua runtime; it is diagnostic
evidence, separate from the primary Lua 5.1.5 x64 acceptance measurements.

Earlier development runs also missed the 10 s Guide target (10.4–12.1 s), recorded
5–12 ms addon peaks, and included 22/72 ms outliers. They are not erased by later
successful runs. The first combined run in this integration stage ran 224 tests
with seven failures; fixes and changed presentation expectations were verified
in focused reruns before the final combined run. Two empty-output check sessions
were interrupted and restarted with verbose logs; generation was restarted after
an additional model-qualification fix changed its runtime inputs. A complete
subsequent compilation failed its final Windows file replacement with WinError 5
while runtime tests were reading the old payload. The old files remained intact;
the temporary compilation was cleaned up by the generator. The retry used the
generator's existing separate-output API and succeeded, with publication after
readers stopped (`build/preparation-generation-staged.log`). Both staged payloads
passed their digest checks. Their complete ranking bodies matched the preceding
payloads byte-for-byte after substituting generation metadata. Published
`GuideDataForever.lua` and `GuideRanksForever.lua` passed the generated-index
check; `DataForever.lua` remained unchanged. The complete
`generate_lua.py --flavor forever --check` also passed
(`build/preparation-generated-check.log`). No numerical rankings changed.

## Local candidate

The immutable source manifest is `build/preparation-candidate-manifest.json`:
25 Forever manifest/runtime/asset entries, based on `35dd55bb`, with artifact
digest `84afc2dcbc7131230177f157dde4cd21a17df53f943f5a00848fc7c5ded00b88`.
Live acceptance is not granted to this artifact.

Installed on 2026-11-25 in
`G:\Battle.net Games\World of Warcraft\_forever_\Interface\AddOns\BigBiSList`.
The local Forever prerelease path preserved settings and bank history; it did
not publish or tag a release. This receipt describes the locally installed
candidate; live and performance acceptance remain pending.

`scripts/deploy.ps1 -Flavor forever -Prerelease -NoClean -LuaPath <Lua 5.1.5>`
passed its strict scoring audit and strict Pre-Raid coverage (28 specs, zero
missing combinations). Its existing local-prerelease policy accepted 3448
uncovered leveling combinations with no validation/review errors. No source
coverage was refreshed in this task. The transcript is
`build/preparation-deployment.log`.

Deployment also passed complete deterministic generation and Lua 5.1 compile
checks. It copied and hash-verified 25 entries using `-NoClean`. A separate
post-install comparison verified every installed entry against the frozen source
manifest and confirmed the full installed artifact digest matched. Receipt:
`build/preparation-install-receipt.json`. No WTF files were written, the addon
was not enabled automatically, and the game was not operated.

## Technical references

- [Lua 5.1 coroutines](https://www.lua.org/manual/5.1/manual.html#2.11): cooperative
  execution requires explicit yielding; protected C call boundaries cannot be
  crossed by a yield in Lua 5.1.
- [WeakAuras scheduler](https://github.com/WeakAuras/WeakAuras2/blob/main/WeakAuras/WeakAuras.lua):
  active-work dispatch is the reference pattern; idle work must stop dispatching.
- [Blizzard profiler API](https://raw.githubusercontent.com/Gethe/wow-ui-source/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/AddOnProfilerDocumentation.lua):
  `GetAddOnMetric(name, metric)` returns milliseconds. Optional capability checks
  preserve these units in reload/logout diagnostics.

## Acceptance

The user must verify stable contents in every view, meaningful My Gear labels,
compact readable tooltips, top-right filled badges, reload/relog behavior,
responsive gameplay, equipment updates, and stationary-hover stability. No game
automation was used. Live acceptance and the unmet timing targets remain pending.
