# Forever tooltip and bag-marker follow-up

Local follow-up to `3e7b35a6`. Forever only; no coefficient changes, public
release, navigation changes, or saved-setting changes. Live acceptance is pending.

## Reproduced regressions

- A changed asynchronous presentation still called native `RefreshData` or the
  owner's tooltip callback. The old unchanged-content tests did not cover this
  stationary-hover path.
- Compact purpose labels used `AddDoubleLine`, which put their verdicts at the
  far edge of the native tooltip. Comparison names appeared only in expanded
  calculations.
- An unsupported client build discarded the equipped comparison and made the
  highlight layer treat complete item facts as unavailable. A positive bag
  comparison consequently produced no badge. The native-bag and Baganator
  replays now cover this condition explicitly.

The first three new regression replays failed before implementation. Intermediate
runs and failures remain in `build/tooltip-fixes-*.log`; a later pass does not
replace those records.

## Behavior

Forever advice uses an attached, shaded section with pooled font strings. It
does not clear native item content, call the native rebuild APIs, or reset the
native owner/anchor when advice changes. It shares the presentation formatter
with Guide and My Gear hovers. Native tooltip clears can reuse a completed
presentation only for the same item, owner, hover, and current input snapshot.
Shift positioning accounts for visible native comparison tooltips.

Automatic publication requires changed displayed content for the current hover.
It waits for 200 ms of quiet and at least 800 ms since the previous publication.
Continuously changing content has a 1.5-second maximum batching window. Duplicate
notifications do not restart that window. Alt is immediate. Temporary ownership
checks use the same quiet period, so a quick scan that confirms unchanged gear
does not flash `Updating`. Ongoing checks show that state after the quiet period;
main-window action labels are suppressed immediately. Delayed publication
rechecks item/owner identity and snapshot validity; it stops when hidden or idle.
The deferred section painting contributes to addon frame timing.

Compact advice keeps purpose and verdict together, with legal displaced items
indented beneath them: `Beats:`, `Below:`, or `vs:`. Paired-slot comparisons name
only displaced items, and a two-handed swap can name both displaced weapons.
Expanded calculations retain their names and points without duplicating the
compact comparison subrows. Native item rarity coloring is untouched.

Unverified models retain a qualified equipped comparison, without an `equipNow`
claim. Bag and Baganator markers use the filled top-right corner and show this
uncertainty in amber. Known defensive restrictions still suppress an upgrade
marker. Complete qualified results can be cached; derived comparison signatures
advance to `comparison-model-4` inside the existing version-5 cache. Settings,
ownership, and bank history are preserved.

## Verification and candidate

Lua 5.1.5 is required by the tooltip and acquisition regression suites. Coverage
includes relevant/irrelevant item notifications, transient inventory checks, native periodic refresh,
secondary-spec completion, quiet-period batching, Alt cancellation, recycled
variants, native comparison placement, rings, two-hand swaps, native bags, and
Baganator widget visibility. The harness reads rendered section font strings
and drains pending UI publication timers; inspecting only native `tooltip.lines`
would no longer test the visible recommendation.

Both generated Guide payloads were rebuilt. Their complete bodies match HEAD
byte-for-byte after generation metadata is normalized: numerical rankings did
not change. The digest check and `generate_lua.py --flavor forever --check`
passed (`build/tooltip-fixes-generation.log` and
`build/tooltip-fixes-generated-check.log`).

The final combined candidate passed **282 tests in 421.098 seconds, with no
skips**, using `build/forever-ranking-release-bin/lua.exe` (Lua 5.1.5) and the
project's release Python environment. Transcript:
`build/tooltip-fixes-verified.log`. The run covers tooltip/highlight/recovery
replays, widgets, My Gear, Guide performance, preparation and serialized-cache
reuse, purpose correctness across all 140 contexts, scoring and Python/Lua
parity, calibration, ownership, rendering transactions, refresh, and details.

The preceding combined run recorded one obsolete column-layout assertion and
one module-import error (the runner needed `tests` on `PYTHONPATH`). Both were
corrected. Two additional transient-inventory replays failed before the final
quiet-period fix, including a native refresh during the scan. Those failures
are retained; the final run uses the completed implementation.

The frozen runtime manifest is `build/tooltip-fixes-candidate-manifest.json`
(25 entries, based on `3e7b35a6`). Artifact digest:
`d2409db654d8ad9471a387e4368826259c711524659fc5133b0ad60f86b6cee2`.
The deployment preflight passed and installed all 25 entries into
`G:\Battle.net Games\World of Warcraft\_forever_\Interface\AddOns\BigBiSList`.
All source and installed hashes match the frozen manifest. Evidence:
`build/tooltip-fixes-deployment.log` and
`build/tooltip-fixes-install-receipt.json`. Pre-Raid coverage passed for all 28
specs with zero missing entries; the existing local prerelease exception retains
3448 uncovered leveling combinations. Saved settings and bank history were not
modified. The public clean-commit `-FullData` gate was not run: this is an uncommitted local
prerelease candidate, not a tagged or public release. Anniversary data work was
outside scope.

No game automation was used. The user must verify stationary hovers, compact
comparison names, Alt details, Shift comparisons, and bag markers in the Forever
client. Existing broader performance targets remain separate and unaccepted.
