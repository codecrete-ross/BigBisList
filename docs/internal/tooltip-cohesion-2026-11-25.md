# Forever tooltip cohesion and corner badge follow-up

Local follow-up to `0e9a10ad`. No scoring coefficient, canonical data, saved
setting, navigation, or public release changes. Live Forever acceptance remains
pending; no game automation was used.

## Presentation

The installed ForeverLevelingBiS 1.5.0 tooltip renderer and its official
[tooltip screenshot](https://media.forgecdn.net/attachments/2238/460/14-tooltips-png.png)
were reviewed read-only. Its native-border placement, native body font, class
headings, and subtle shaded groups informed the design. Its code and assets
were not copied.

Our prepared advice now occupies a reserved line inside the native tooltip.
The reservation uses a verified transparent cell in our existing icon atlas.
Pooled text and purpose backgrounds follow that line even when another addon
moves it. Other native/addon lines remain intact. Clearing the section finds
the current reservation instead of clearing a stale line pointer.

Purpose and verdict read together, for example `Survival upgrade`, followed by
indented `Beats ...` or `Loses to ...` comparisons. Names retain available item
rarity markup, including the client's named quality colors. Each purpose gets
its own subtle recommendation tint; comparable results use amber and uncertain
results use gray. Spec icons and class colors label the groups. Expanded
calculations stay inside their purpose group. `Alt for details` appears once.

Changed background presentations still wait for 200 ms of quiet and at least
800 ms since the last publication, with the existing 1.5-second batching bound.
Native clears restore prepared content without resetting this timer. Advice
updates fit the owned native line using `Show`; they do not reset the owner,
call native item rebuild APIs, or start a permanent polling loop. Meaningful
content/height changes can naturally change the tooltip's fitted size.

## Badge findings and changes

Two offline replays reproduced a valid Baganator badge disappearing on redraw
after a semantically identical inventory snapshot or player-context refresh.
The cache required the same Lua table identities. It now compares the prepared
gear fingerprint and spec/level/context values. Real equipment, exact variant,
physical-copy, level, talent-model revision, and data changes still invalidate
advice. The synchronous widget callback does not scan or score items.

Pooled textures also retained atlas coordinates when switching from a clock
to a spec icon. Native icon bindings now reset those coordinates explicitly.
Baganator continues to own managed-widget visibility and corner priority.

All corner badges are 16 by 16 pixels, down from 18; their icons are 14 by 14,
up from 12. Only the sell-value coin receives a dark neutral background.
Recommendation badges retain their tier fill, with gray for uncertainty.

## Verification record

Regression and migration failures are retained in `build/tooltip-cohesion-*`,
`build/badge-lifecycle-before.log`, and `build/cohesion-round*.log`. The initial
badge run recorded four failures. The texture-coordinate mock was then made
observable, and the completed regression checks the actual crop reset.
Intermediate tooltip runs also exposed outdated expectations for detached
positioning, native line counts, capitalization, indents, and calculation order;
these were updated to assert the new rendered grouping. The initial style test
module accidentally rediscovered the imported old test class; its import was
corrected so it runs each case only once.

The first broad run executed 315 tests and reported three failures: two My Gear
assertions expected capitalized verdicts within the new sentence-style rows,
and an older native-tooltip fixture omitted the presentation service and player
context accessor. The latter also fails against the unchanged HEAD tooltip
source (`build/cohesion-legacy-test-baseline.log`). The fixture now loads the
actual shared formatter. Targeted follow-up exposed one more capitalization
assertion in the same My Gear case; that correction and its passing rerun are
retained in `build/cohesion-assertion-fixes*.log`.

The combined run then passed **315 tests in 292.007 seconds**, with Lua 5.1.5
executing and no skips (`build/cohesion-verified.log`). It covers tooltip,
badge, recovery, preparation, serialized cache reuse, full-catalog Guide,
purpose correctness, scoring/parity, calibration, ownership, widget, My Gear,
render transaction, details, and refresh checks. A final color-edge adjustment
keeps the one-pixel badge padding visible beside the enlarged icon. All **59
tooltip/style/acquisition/badge tests** passed again on the frozen candidate in
25.038 seconds (`build/cohesion-final-presentation.log`).

The saved level-58 Paladin snapshot replay settles with five marked items among
22 bag entries, no errors, and no queued jobs. Across 100 identical inventory
and player-context redraws, all five markers remain visible, with zero new
comparisons and zero extra Baganator refresh requests. Widget callbacks measured
P95 1 ms and peak 2 ms on this host; these timings exclude snapshot preparation
and do not establish complete-frame or in-game performance targets. Evidence:
`build/badge-live-after.log` and `build/badge-live-replay.lua`.

Native font rasterization, other installed addons' final positioning, and
in-game badge stability require user acceptance.

## Local installation

The frozen 25-file Forever candidate is recorded in
`build/cohesion-candidate-manifest.json`, with artifact digest
`2bd281891a0584d486534ce0f69a2858ee2892290d3ceb1ec262b91503a7cf05`.
The established `scripts/deploy.ps1 -Flavor forever -Prerelease -NoClean`
workflow passed its scoring, coverage, deterministic generation, and explicit
Lua 5.1 compilation checks, then installed all 25 entries into the local
Forever `Interface/AddOns/BigBiSList` folder. Source and installed hashes match
the frozen manifest (`build/cohesion-install-receipt.json`).

Pre-Raid coverage passed for all 28 specs with zero missing entries. The existing
local prerelease exception still covers 3448 uncovered leveling combinations;
no coverage data was changed. Generation verification reported `DataForever.lua`
up to date. The deployment log is `build/cohesion-deployment.log`; the final copy
confirmation was also returned by the deployment process. Saved settings,
ownership, and bank history were not written by this work.

This is an uncommitted local candidate. No public tag/release was created, so
the public clean-commit `-FullData` gate was not run. Anniversary data work
remains paused. `git diff --check` passed. Live acceptance remains pending.
