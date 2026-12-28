# Release Process

This is the authoritative playbook for maintainers and automation agents
preparing Big BiS List releases. Other governance documents should link here
instead of copying an independent command list. The playbook stays internal;
`.pkgmeta` excludes `docs` from packaged addon artifacts.

**Forever is paused.** The controls below are required policy, not evidence of their implementation. Follow the [current decision](approved-plans/status.md), [destination checks](../product/tasks/enforcement.md#before-the-first-shared-write) and [product record](../product/review.md#player-verification). No instruction here activates a writer. Anniversary stays paused.

## Client Scope

Prepare releases for Forever by default. Anniversary work resumes only at the
user's explicit direction. That direction is required for Anniversary data
review, refreshes, validation, generation, coverage audits, schedule checks,
and live client verification. Keep existing Anniversary compatibility checks
available for work in that scope.

## Version Policy

Use plain numeric Git tags such as `0.6.0`; do not prefix tags with `v`.

- Major release: use for an intentional compatibility break, addon identity
  change, target-client change, saved-variable reset, or another change that
  existing users or packaging automation must handle manually.
- Minor release: use for user-visible features, behavior changes, settings or
  migration changes, data-family expansions, release-process changes, or any
  change that should be announced as more than a correction.
- Patch or point release: use only for compatible fixes, data corrections,
  validation hardening, packaging metadata fixes, or documentation corrections
  that do not introduce new user-facing behavior.

While the addon is still below `1.0.0`, keep the same decision rules. Do not use
`0.x` as permission to hide breaking changes; call out compatibility impact in
the changelog and choose the smallest version that honestly describes the
release.

When multiple changes are included, choose the highest required bump. For
example, a bug fix plus a new filter is a minor release.

## Release Preparation

1. Inspect the worktree with `git status --short --branch` and preserve unrelated
   dirty changes.
2. Review `git log <last-tag>..HEAD` and `git diff --stat <last-tag>..HEAD`.
3. If the user includes Anniversary in the release scope, review official
   Blizzard TBC Anniversary content announcements against
   `data/canonical/phases.json`. Record the authoritative URL and exact UTC
   timestamp for a changed schedule, update the epoch from that same instant,
   and cover the boundary immediately before and at launch. Record that the
   review found no change when applicable.
4. Choose the next version using the version policy above.
5. Prepend one `## VERSION - YYYY-MM-DD` section to the complete `CHANGELOG.md`,
   retaining all earlier releases in descending numeric version order. Describe
   only player-observable addon behavior shipped since the prior release tag.
   Appropriate notes cover UI, commands, settings, compatibility, runtime fixes,
   and addon data or recommendation changes. Never include governance,
   documentation, tests, CI, tooling, refactors, packaging metadata, release
   automation, or contributor workflow changes. Record those development details
   in commits, pull requests, and the internal release evidence. If there are no
   addon behavior changes, use the exact note `- No addon behavior changes.`
   Published entries are preserved; record later behavior changes under the new
   version. Every reachable numeric tag must have a dated entry with bullet notes.
6. Update release-specific README references and the fallback version in
   `Config.lua`.
7. Regenerate the affected client payload when canonical data or generator
   behavior changes. Pass the client explicitly with `--flavor`.
8. Run the release environment's Python with `tools/generate_release_notes.py`.
   Commit the generated `RELEASE_NOTES.md`: it contains all sections sharing the
   current version's exact `MAJOR.MINOR`, including its initial `.0`, newest
   first. Each section remains an incremental account of that version. A new
   minor or major starts a fresh view. Never edit the generated file by hand.
9. Commit release prep changes before running the release gate. The gate
   requires a clean worktree; if a failed check requires an edit, commit the fix
   and run the gate again.

Keep `BigBiSList.toc` on the Anniversary interface line unless the release task
explicitly changes the target client. The `## Version` field should stay
`@project-version@` so CurseForge packaging can substitute the tag version.

## Automated Release Gate

Forever is the default release gate scope. Select `-Flavor anniversary` explicitly for an
authorized Anniversary release. The authoritative gate runs on the final
clean release commit.

Use a dedicated Python 3.10-or-newer virtual environment installed from the
repository's `pyproject.toml` (for example, create the environment and run its
Python with `-m pip install .`). Do not rely on an unrelated global Python whose
installed packages merely happen to satisfy some tests. From the clean release
commit, run:

```powershell
pwsh -File scripts/check-release.ps1 -Version <next-version> -Flavor forever -PythonPath <venv-python> -FullData
```

Pass `-PythonPath <path>` when the release interpreter is not available as
`python`, `python3`, or `py`. The script stops on a failed preflight. It
preflights declared Python dependencies and Lua 5.1 tooling, requires a clean
Git state and consistent release metadata, checks README data counts against
canonical validation, and owns the exact unit, compile, generation, scrape,
coverage, corpus, recommendation, suffix, snapshot, and requirements audit set.
It also runs `tools/generate_release_notes.py --version <next-version> --check`,
which validates the full changelog and compares the generated notes without
writing files. Use a full checkout with all tags; CI uses `fetch-depth: 0`.
The behavior-topic guard catches common development notes, but release review
must still assess whether each entry describes an actual player-visible impact.

`python -m tests.forever_release_suite --list` prints the exact Forever and
shared unit cases. The inventory checks explicit scope for mixed modules and
includes Forever cases from older modules. Lua 5.1 replays exercise the combined
BiS List, including addon alternatives, restored views and the version labels
that distinguish eligible same-name items. A FullData report lists each stage
as passed, failed, skipped or blocked. Independent stages continue after a
known publication hold, including scoring and gameplay acceptance. Any failed
or blocked stage keeps the release gate nonzero. [Test selection](../../tests/forever_release_suite.py)

The 0.12.3 migration restores earlier history from tags, reconstructs missing
0.3.0/0.4.0 notes, and removes development details. From that baseline onward,
the gate also compares published entries with the prior tag to prevent history
from being silently rewritten. Existing remote tags and release pages are not
changed by the migration.

Omitting `-FullData` is useful for a quicker local check but is not a release
gate. Do not tag from a partial run.

## Manual Release Evidence

Run smoke tests on each client in the release scope. For any
runtime, UI, saved-state, or migration change, record the client build, tester,
date, and outcome. Exercise the affected behavior and, when applicable:

- saved-variable migration from the prior release;
- Endgame/Leveling switching, responsive columns, inspectors, and dropdowns;
- acquisition paths, tooltips, ownership, wishlist, and ignore actions;
- `/bbltest`, `/bbl status`, and `/bbltest perf`.

For the first Forever release, record the
[retained pilot observations](forever-pilot.md#retained-player-observations), including quest progress, waypoint behavior,
and the Forever package load list. Require the actual updater proof in [tasks 19–20](../product/tasks/todo.md#updates) on the release candidate before first publication. After automated ingestion, verify that
CurseForge recognizes the Forever package.

Forever source review and live acceptance are separate gates. Reviewed profile
documents may use `source_reviewed` before the user's gameplay session. Standard
local deployment requires both strict data families (`leveling` and `bis_lists`).
The explicit local Forever prerelease command
`scripts/deploy.ps1 -Flavor forever -Prerelease -NoClean` permits uncovered
leveling combinations. It checks leveling for validation errors, requires strict
pre-raid coverage, and verifies generated and installed files. Both Forever
deployment paths require the scoring audit to pass for all supported Leveling
bands and Pre-Raid. Public publishing runs both audits and the version-scoped leveling check below. It also requires
`data/canonical/forever/live_acceptance.json` to pass
`python tools/scrape_wowhead.py live-acceptance-audit --flavor forever`;
the authoritative `-FullData` gate runs that audit itself.

The Forever Guide rebuild records each completed class pack and lists the outstanding packs in the FullData evidence directory. The checkpoint is tied to the exact commit, packaged archive, compiler model, pinned client, fixtures and Lua runtime. A resumed hosted attempt verifies each part's bytes and still compares the complete rebuilt indexes against the packaged indexes.
[Scoring audit](forever-scoring.md#verification-and-rollout) · [Parallel verification, checkpoint reuse and recovery](forever-verification.md)

For a local prerelease built on the Mac, follow the [Windows Forever client installation procedure](forever-client-installation.md) for staging, rollback rehearsal and the checked installation receipt.

For a Forever G-drive prerelease, run FullData on the Mac with `-LocalForeverPrerelease` and dispatch the Release check on the exact development commit with `flavor=forever` and `qualification=local-prerelease`. The hosted run retains the strict timing result. The local decision uses the completed behavioral evidence and the Plan 27b timing rules. An isolated 0.5 ms, 2 ms, dynamic allowance or 100 ms miss can be diagnostic after the replay verifies its behavior. Missing required evidence, early exits, stale or missing advice, missed first eligible cached draws, repeat scoring, idle work and invalid scheduling grants block installation. Assess suspected interaction stalls with matched installed and candidate replays. [Local timing decision](adr/2026-12-09-forever-local-prerelease-timing.md)

Both prerelease runs record executable and UI transition coverage as deferred. Continue those checks with `tools.forever_regression code` and `tools.forever_regression transitions` against the combined package on resources independent of timing measurements. Retain exact checkpoints, raw totals and observed failures. A required check or an observed functional regression still needs resolution before installation, including a regression first discovered during coverage work. Public FullData still runs both exhaustive checks, strict timing, leveling qualification and gameplay acceptance. [Ongoing coverage decision](adr/2026-12-12-ongoing-forever-coverage.md)

The prerelease storage checks run focused native and Baganator workflows and their deliberate runtime regressions. Continue the complete storage and host models with `python -m tools.forever_regression host-controls --host-controls-scope ongoing --lua <lua-5.1.5>` using the private fixtures and the same exact package. The ongoing run writes `host-controls/coverage-report.json` alongside the required host report and resumes the same per-origin checkpoints. Public FullData retains the complete host models.

For 0.15.x only, the full gate compares outstanding leveling cells and their unresolved item IDs
with the reviewed integration commit `5693519f0e32cd5090ba08b2b2325f5544b82e31`.
It also checks each candidate’s evidence digest, outstanding facts, disclosure, and route evidence.
A patch must additionally fit the previous numeric tag’s remaining gaps. This permits
resolved cases to drop out while blocking new or reopened cases, stale approvals, and
scoring or Pre-Raid failures. Retain the integration history when merging the release PR.
The ordinary strict coverage command continues reporting every unresolved cell.

Record `status: accepted`, the tester, date, client build, supporting evidence
URL, reason, and `artifact_digest`. Obtain the digest from
`tools.forever.release_artifact_digest()` after generation; it covers the
Forever manifest, its listed runtime files, and the packaged assets. All keys in
`tools.forever.LIVE_ACCEPTANCE_CHECKS` must be true, and `performance` must
include measured `startup_ms` and `first_open_ms`. A later runtime or data
change invalidates that artifact-specific acceptance. Leave this document
pending until the user supplies the actual gameplay results. The automated
data-only path uses the baseline described below and records its own
scripted verification receipt.

Record the automated gate result, content-schedule review, and in-game result in
the release PR or handoff. A skipped applicable check must include its reason,
risk, owner and follow-up. A documented skip cannot waive an applicable
blocking requirement. Apply only existing explicitly scoped policy exceptions.
Require the itemized player evidence in addition to the legacy fields for a
new gameplay baseline.

## Publish

For Forever, use one protected release-preparation PR route for first launch,
subsequent releases, authorized data patches and recovery. No direct push
to main. No separate local tagging or publication shortcut. A qualified
development branch or head-only PR check is insufficient.

1. Freeze the accepted base, exact proposed tree and parents, version, evidence,
   product revision, authorization and prepared notes. Require independent
   review and strict FullData on the clean combined result. A moved target
   invalidates stale approval and demands a new combined check.
2. Require the current decision at the destination before merge. Use a
   conditional writer or equivalently enforced protected merge. Do not queue
   an autonomous merge that can outlive its authorization. Verify the actual
   merged SHA, parents and tree against the approved result. Require strict
   release qualification on that exact commit before any numeric tag. Reuse
   proof only for the same exact candidate under the verification policy.
3. The sole authorized writer rechecks release authority and destination
   immediately before the numeric tag. That tag can trigger CurseForge
   ingestion immediately. Never move it to recover. Verify the tag target
   and hosted tag gate before publishing the GitHub announcement with
   generated notes. Verify both public results independently. On uncertainty
   preserve the journal, read back each completed effect and stop further
   writes until reconciled.

The generated, player-facing `RELEASE_NOTES.md` is the source for both GitHub
release notes and the `.pkgmeta` `manual-changelog` field. `CHANGELOG.md` remains
the complete source history and is excluded from the installable package.
Public release notes must describe addon behavior only; internal development
work belongs in release
evidence and repository history. The `manual-changelog` field is CurseForge
configuration terminology; CurseForge automatically reads it from the pushed
Git tag through the repository webhook, builds the release file, and publishes
that tag's changelog. Verify
automatic ingestion separately. There is no manual CurseForge upload step.

Do not manually upload generated zip files, edit a published CurseForge
changelog, or change release metadata through the CurseForge author UI. If
packaging metadata or release notes need correction, update the repository and
ship the correction through a subsequent normal release.

Verify that the GitHub body matches `RELEASE_NOTES.md`, that the tag points at
the validated commit, and that the hosted release gate succeeds.

### Verify the published Forever file

For [F44](../product/requirements.md#f44), check the public CurseForge
project, version and file identity. Verify the notes against the current
minor line with no older entries. Download the actual published addon and
compare its packaged members with the expected contents of the validated
tag, accounting for documented packaging substitutions such as the version
token. Check for missing, extra and mismatched members. Save the evidence
with the release. A matching filename, release body or upload status cannot
establish content equality.

If the file or its contents cannot be verified, keep ingestion pending and
automatic activation blocked. A mismatched package is a failed check. Retain
the failure and use the normal repository correction process. Verification
does not add a manual publishing step. This is an acceptance requirement.
Check the evidence before relying on automation to enforce it.

<a id="weekly-forever-data-releases"></a>
## Forever collection and data releases

The **Forever daily discovery and Wednesday audit** automation runs at 9:25 a.m.
Pacific on GPT‑6.3 Astra Medium. Wednesday runs the full audit in place of the
daily incremental check. Use the [Plan 31 decision](adr/2026-12-13-forever-item-discovery.md)
for discovery scope, provisional search and publication eligibility.

The Mac dispatcher checks the dedicated checkout, fetches the remote
`codex/forever-integration` commit and verifies its identity before launch.
It holds a single lock for the child process and records the command and result
under `~/Library/Application Support/BigBiSList/collector/dispatch`. Use
`--check` to verify the source and CLI without starting collection.

```bash
"$HOME/Documents/Big BiS List/.migration/tools/venv/bin/python" -I -B \
  "$HOME/Library/Application Support/BigBiSList/run-scheduled-collector.py" --check
```

The scheduled invocation uses `--run`. It selects `tools.forever_collector scheduled`
once that entry point reaches the shared branch. During rollout it runs
`tools.forever_weekly prepare` for evidence only. Keep any missed discovery
work open for backfill. The older read-only **Forever weekly data** workflow
is supplementary and requires an eligible workflow ref.

## Operating the Forever collector

Use a clean detached checkout at the current remote integration commit. The dispatcher handles this for the scheduled run. The private state directory must be outside the repository and synced storage. Use the pinned Mac toolchain and four Guide workers.

```bash
export BBL_CHECKOUT="$PWD" BBL_GUIDE_WORKERS=4
bbl="$HOME/Documents/Big BiS List/.migration/bin/bbl"
collector_state="$HOME/Library/Application Support/BigBiSList/collector"
sha="$(git rev-parse HEAD)"
day="$(TZ=America/Los_Angeles date +%F)"
common=(--state-dir "$collector_state" --date "$day" --source-commit "$sha")
"$bbl" python -B -m tools.forever_collector full "${common[@]}" --online
"$bbl" python -B -m tools.forever_collector targeted "${common[@]}" --item 279034 --item 228166 --online
"$bbl" python -B -m tools.forever_collector recover "${common[@]}"
```

Choose one command per run. Full performs the independent winner replay and all sources. Targeted restricts the initial queue to the supplied IDs and their relationships. Recovery replays retained responses for the supplied Pacific day. Add `--online` for missing or corrupt downloads. These modes write private proposals only. Scheduled runs alone can advance a development branch and evaluate public eligibility. A first run or a missed Wednesday requests a full audit. A successful date skips only the same qualified integration tip. Re-run the existing dispatcher with `--run` after a failure or branch change. It pins the latest tip, separates same-day captures by client build, and can resume the identical candidate when both its parent and full Git tree match. Older captures remain available for offline review. Guide page links supplement blocked listings without establishing acquisition. Missed dates share the current observation and never receive invented historical evidence.

The collector locks its state directory. Daily bodies live under `captures`, normalized observations under `observations`, and per-attempt summaries under `runs/<date>/<commit>/<mode>`. Inspect `discovery.json` there for per-ID dispositions and empty encounters, and `result.json` for independent stage failures. The previous verified winner and the last published facts survive a failed request. The availability audit owns its separate `cache`. Never copy the private state into Git. The local qualification hooks use the five adapters described in [Forever verification](forever-verification.md) and only rehearse the Windows operation.

New raid leads have no Pre-Raid default. A [community listing](https://wowforeverraid.com/raid-loot) derived from Wowhead counts as the same observation family. The [December opening](https://worldofwarcraft.blizzard.com/en-gb/news/24320506/world-of-warcraft-forever-raids-go-live-9-december) establishes raid access separately from boss loot. The [item update announcement](https://us.forums.blizzard.com/en/wow/t/wow-forever-raid-items-update-incoming/2447823/1) has an expected date of December 14 and supplies no applied stats. Verify the hotfix export separately even when the build is unchanged.

### Raid client evidence

Use `python -B -m tools.forever_raid_evidence --capture <verified-directory> --output <private-review-file>` after replaying the exact hotfix export. The directory contains the receipt, manifest, cache, export.sqlite and export.log. The optional `--catalog` selects a pending discovery catalog. Compare every identity against the build-pinned export and retain the normalized projection under `data/raw/client/forever` for progression review. Require new evidence after either build or hotfix changes. The [upstream hotfix reader](https://github.com/wowsims/forever/blob/e52b44f22d984586386a595eb6a9f9f71d0ed0bb/tools/db2tool/wdc/hotfix.go) discards synthetic rows superseded by a later server record.

The 71427 projection at push 115062 covers 298 identities, including two Head of Onyxia quest starters. The 245 changed ItemSparse records include 176 item level changes versus the prior export at push 115033. Keep base levels, set links and quest starters separate from actual drop evidence, exact variant stats and scoring eligibility. A client record for 228166 conflicts with the older Guide identity and is excluded.

### Release controls

The accepted main tag owns release generation. Before any activation require a separately authorized, successful real scheduled qualification with publication disabled and zero publishing effects. Tie the normal scheduler receipt to the failed attempt awaiting retry, captured sources, approved parent, expected changes and rehearsal. Compare the regenerated output exactly. If sources or base have moved require an independent reconciliation from the old attempt to its successor, accounting for every changed, held and superseded entry. A different success, manual replay, unchanged no-op or simulated scheduler is insufficient. Also require matching gameplay and artifact evidence, a successful public tag check, published release and [verified downloaded file](#verify-the-published-forever-file) before one-time initialization. An explicit disable or interrupted activation needs review. Recovery uses the saved publication state to check the same PR, actual merge tree, tag, release and CurseForge file. Missing ingestion evidence stays pending. Never rerun the former weekly publisher alongside the collector.

### Source review and historical recovery

Each run records Wowhead, Icy Veins, and Method responses and revisions.
For Pre-Raid, Wowhead defines the packaged rankings. The other sources remain
in the comparison report with additional claims, grade differences and author
information. For [Tier 1](adr/2026-12-22-forever-raid-guide-sources.md),
verify each selectable publisher, build, slot ranking and outfit separately.
Preserve coverage gaps and attribution. The visible replay checks both
factions, exact links, physical positions, source order, situation filters
and saved views. [Product acceptance for changing guides](../product/requirements.md#f41)
distinguishes fixed behavior, updated source evidence and migration checks.

The pinned checkout also runs the independent exact-item winner replay,
including when the client build and generated data are unchanged. The winner
receipt records directions, visible advice, source conditions, and evidence
gaps. Refreshed data is checked again before it can become a verified patch.
Failed source intake, stale scoring inputs, missing required comparisons, and
wrong winners fail the weekly job and preserve the last verified data.
[Exact-item winner evidence](forever-item-winners.md)

When Icy Veins direct HTTPS is unavailable, the same-date public browser
capture can qualify an unchanged article. Use the Icy Veins URLs and
`source_link_id` fields in
`data/raw/forever-guides/recommendations.json`. Save each page's original
web-tool opening fragments as `NN-*.web.txt`, where `NN` is its zero-padded
index in `inventory.json` (an array of `url` and `index` records). Cover every
numbered line from the article heading through the end of the page. Click each
unique originating recommendation link and save `link-observations.json`.
Its `pages` map uses the page URL and contains the `article_digest` and a
`links` map keyed by source link ID. Each observation retains its
`source_ref`, `requested_url`, `final_url`, `fetch_status`, and tool
`header`. The observation digest hashes the sorted numbered lines beginning
at line 198 as compact UTF-8 JSON. The qualifier rechecks the text and the
absolute publication date while ignoring the relative age in the Last Updated
line. It checks each originating hyperlink against the committed evidence. A failed
supplemental item page can still expose its exact originating URL.

```powershell
python -m tools.forever_icy_browser_receipt --capture-dir $capture --date $pacificDate --output $qualification
python -m tools.forever_weekly prepare --state-dir $state --date $pacificDate --source-commit $source --online --icy-qualification $qualification
```

These preparation commands collect evidence only within separately authorized source review. They may never substitute for the normal scheduled run or its publication controls. The optional comparison build stages its equipment evidence separately.

The first release uses the release-preparation PR and requires gameplay
acceptance for the final packaged digest. Complete release preparation,
including the version in `Config.lua` and generated data, before identifying
that digest. If it changes, renew gameplay acceptance for the new artifact.
Keep automatic publication dormant until the release from `main`, its tag,
strict qualification, package, verified ingestion and gameplay receipt agree. Only then and with separate activation approval may the publisher initialize
`FOREVER_LIVE_BASELINE_TAG` and `FOREVER_DATA_AUTO_RELEASE`. Respect later
disablement. Any day with verified shipped changes can produce one data-only
patch per cycle from the published baseline. Require branch checks and keep
unfinished integration work out of the release.

### One publication path, including recovery

For later data patches verify the accepted baseline, current main and
published artifact chain. The existing scheduled collector owns proposed
updates. Use the protected PR route above. Former standalone weekly submit,
merge verification and publish commands are outside the authorized path,
including during recovery. Retain archived reports as evidence only. Until
every competing path is proven contained and the writer itself enforces the
decision, keep publication disabled.

- On every wake compare fresh source evidence, retained development
  changes, unfinished journals, accepted main, latest tag and verified
  public contents. An unchanged guide can still leave an eligible patch.
  A main, tag or ingestion discrepancy requires recovery before a new cycle.
- Verify receipt source SHA, parent, tree, exact changed inputs and approved
  data-only scope. Group all independent eligible changes from one cycle in
  one patch. Hold dependent changes together and carry unresolved claims
  forward explicitly. A true no-op consumes no version.
- Reconcile each outstanding claim with newer authenticated evidence before
  every effect. A contradiction, retraction or dependency change suspends
  the older authorization. Retire the stale proposal before merge, retain
  the revision trail and carry independent changes into one requalified
  successor. After merge and before tag, hold the tag and repair through a
  fresh protected PR on the actual merged base. No rewriting main.
  If the outcome is uncertain, recover the exact recorded effect before
  deciding what remains possible.
- Serialize each effect against disablement and changed authority. Revalidate
  the live switch, governing record, baseline, proposed result and target
  at the protected writer. Disabled, stale or unknown means no new effect.
  Include outstanding merges and retries. If revocation cannot be enforced,
  do not enable unattended operation.
- If interrupted, reconcile the same cycle, branch, PR, merge SHA, tag,
  release and [download](#verify-the-published-forever-file) before any retry.
  Recover by verified identity, never by filename alone. Do not duplicate
  or move a completed effect. After activation verify the first real changed
  cycle independently from end to end.

**After a tag.** Treat any known-bad content or irreparably wrong download
as a failed publication. Preserve the original version, immutable tag,
observed bytes and failed decision. Distinguish pending ingestion from a
confirmed terminal failure. Stop automation and all ordinary progression.
An independently reviewed, explicitly authorized corrective release may
use the same protected PR, full applicable checks and a new numeric version
from the reconciled main tip. Record the failed predecessor and last good
baseline separately. Never count the failed release as a valid baseline,
retag or announce it as successful. Reverify the correction, public download
and baseline chain before any separately approved reactivation.

The same live-tested baseline covers data-only patches for the same client
build, manifest, runtime, assets, eligibility rules, and scoring configuration.
Records of live tests stay with the baseline tag. The `-BaselineTag` gate
verifies each changed data artifact and records scripted acceptance separately.
The target client and the leveling and Guide source builds are recorded independently in
`data/canonical/forever/reviewed_builds.json`. Record a fresh live baseline when the target client, runtime, or rules change.

## Convention References

- [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and
  [Common Changelog](https://common-changelog.org/) inform the durable,
  version-by-version history. Current-minor release notes are this project's
  presentation choice for players installing the latest patch.
- [CurseForge PackageMeta](https://support.curseforge.com/support/solutions/articles/9000197952-preparing-the-packagemeta-file)
  consumes the entire configured changelog file; it does not select a version.
