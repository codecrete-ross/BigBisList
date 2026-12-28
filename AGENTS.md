# Agent Governance

This is the canonical guidance for AI agents and automation working in this
repository. The files here are internal development material and are excluded
from CurseForge packaging.

Start with the [Forever product definition](docs/product/README.md) and
[feature requirements](docs/product/requirements.md). Check the
[current implementation status](docs/internal/approved-plans/status.md)
before acting. An explicit player pause overrides automatic starts and
handoffs until the player lifts it. Documentation and planning do not
authorize implementation.

For a behavior change, identify the affected F numbers, the decision the
player must make, the opposite case and the neighboring actions to preserve.
Use the [outcome review](docs/product/review.md) before changing a test
expectation or claiming completion. Keep current requirements and operating
guidance consistent. Preserve original approvals.

Use one exact [product revision](docs/product/README.md) and its
[retained decisions](docs/product/decisions.md). Follow
[G7](docs/product/tasks/feedback.md) during planning and at every checkpoint.
On resumption of the proposed recovery, [contain writers](docs/product/tasks/enforcement.md#before-the-first-shared-write)
before shared changes. Prove Phase 1 before expanding into addon work.
These prerequisites and any player hold govern all automatic starts below.

Use the [change owners and verification map](docs/internal/agent-governance.md)
to find the accountable module, input evidence and check for a change. Use its
completion criteria for player-facing plans and reviews.

## Approved plans and implementation chats

- When the user approves a new plan for implementation, the planning chat
  archives the complete approved text verbatim and creates exactly one new
  BigBiSList project chat. Use GPT‑6.3 Astra Medium (`gpt-6.3-astra`,
  `medium`) at creation and on the next turn of existing implementation owners.
  [Plan 27d](docs/internal/adr/2026-12-13-forever-verification.md) keeps
  the project public and uses free standard runners only. Adopt the shared
  verification workflow at safe checkpoints without cancelling active checks.
- Give that chat the full approved plan, all constraints and acceptance
  criteria, the repository working directory, branch and starting commit, and
  a link back to the originating planning chat. The same implementation chat
  owns every phase, follow-up fix, test, verification and CI run for that plan.
- Verify [complete plan handoffs and visual review](docs/internal/adr/2026-12-23-complete-plan-handoffs-and-visual-review.md).
  Send every approved specification and later decision to its owner. Check
  the exact prompt, references and returned recipient. Require the owner's
  acknowledgement and evidence or an explicit gap for each requirement.
  For a redesign, show the populated candidate beside the original and get
  the player's approval before replacing the installed addon. Keep other
  work moving. Installation and gameplay acceptance remain separate.
- Push commits for approved work to the project's development branches on
  the public `codecrete-ross/BigBisList` repository as part of implementation
  and CI. The user has given [standing approval for these pushes](docs/internal/adr/2026-12-04-development-branch-pushes.md),
  including follow-up fixes.
- The planning chat does not monitor implementation chats. When work finishes,
  the implementation chat sends its completion report directly to the linked
  planning chat. Report what was implemented, what was verified locally or
  live, what is incomplete, deferred or blocked and why, and the relevant
  commits, PRs and evidence.
- [Start authorized Forever work once its prerequisites pass](docs/internal/adr/2026-12-15-independent-forever-development.md).
  Develop, test and prepare later phases in parallel. A pending installation,
  verification run, gameplay check or offline gaming PC cannot hold other
  work. Only a step that consumes a missing result waits. Use the shared
  source and offline pin, label unverified live facts and keep each exact
  candidate intact. Defer Windows checks to delivery when necessary.
- On a verified Forever integration or installation milestone, send Planning
  the commit and evidence so it can [resume eligible dependent work](docs/internal/forever-verification.md#resume-dependent-work).
  Use the existing assignment and preserve in-flight checks. The daily
  collector recovers missed handoffs without polling implementation chats.
- Minimize unnecessary model calls during implementation and verification.
  Batch independent checks, let scripts or CI wait for long jobs, and bring
  the result back to the model when it needs a decision or a report.
  [Verification strategy](docs/internal/adr/2026-12-11-minimize-model-calls.md)
- Continue Forever code and UI coverage across new changes. Unfinished
  coverage never holds up local installation or the next plan. Preserve
  functional checks, rollback verification and public release requirements.
  [Ongoing coverage](docs/internal/adr/2026-12-12-ongoing-forever-coverage.md)
- Register approvals in the [approved-plan index](docs/internal/approved-plans/index.md).
  Keep [implementation status](docs/internal/approved-plans/status.md) separate
  from the archived text. Record material decisions and reversals, their
  reasons and the plans they affect in [ADRs](docs/internal/adr/).

## Project Invariants

- Forever is the default for development, data review, and release preparation.
  Anniversary is paused indefinitely. Resume it only at the user's explicit
  direction. Anniversary source and schedule reviews, validation, generation,
  and coverage audits require that direction. Keep its client support and
  compatibility checks available for explicitly scoped work.
- Keep `BigBiSList.toc` on the Anniversary interface line. Forever uses
  `BigBiSList_Camelot.toc` and must pass the Forever release gate.
- The addon uses a root addon layout for CurseForge packaging. The `.toc` and
  runtime Lua files live at repository root by design.
- Public addon identity is stable: folder `BigBiSList`, saved variable
  `BigBiSListDB`, globals `BigBiSList` and `BigBiSListData`, slash commands
  `/bigbis`, `/bbl`, and `/bbltest`.
- Do not add user-facing documentation or UI text unless the task explicitly
  asks for it.

## Sources Of Truth

- `data/canonical/*.json` is the source for generated addon data.
- `Data.lua` and `DataForever.lua` are generated by `tools/generate_lua.py`.
  Forever inputs live under `data/canonical/forever` and `data/raw/wowhead/forever`.
- `data/raw/wowhead/*` contains normalized source snapshots used as evidence
  for imports and audits. Full HTML cache files are not committed.
- `data/canonical/scrape_manifest.json` registers source coverage and source
  policy.
- `data/canonical/overrides.json` records reviewed manual corrections.
- `vendor/reference/BIS-TBC-1.15` is a parity and provenance reference, not the
  addon identity.

## Data Workflow

Before reviewing Forever leveling coverage, read
[Gear progression and gap triage](docs/internal/forever-leveling.md#gear-progression-and-gap-triage).
The [character-aware scoring guide](docs/internal/forever-scoring.md)
documents the local pilot and the remaining profile reviews. The explicit local
Forever prerelease can carry uncovered leveling combinations while dataset
completion is deferred. The public gate runs both audits and applies the reviewed 0.15.x leveling exception documented in the release playbook.

1. Register or update source coverage in `data/canonical/scrape_manifest.json`.
2. Fetch or reprocess Wowhead snapshots only when the task explicitly calls for
   it or source data is intentionally being refreshed.
3. Import snapshots into canonical JSON with
   `tools/scrape_wowhead.py import --flavor <anniversary|forever>`.
4. Use `data/canonical/overrides.json` for manual corrections that cannot be
   derived from source snapshots.
5. Regenerate the selected payload with
   `python tools/generate_lua.py --flavor <anniversary|forever>`.
6. Run validation and generation checks before finishing.

Do not use live network scraping for routine code changes. Prefer existing
committed snapshots unless a data-refresh task explicitly requires new fetches.

## Release Workflow

- For an approved local Forever deployment, the implementation chat stages the
  exact verified commit on the Mac, rehearses installation and rollback on the
  Windows host, and returns a checked live installation receipt. Use the
  [Forever client installation procedure](docs/internal/forever-client-installation.md).
- `docs/internal/release-process.md` is the authoritative release playbook for
  version selection, preparation, validation evidence, tagging, and publishing.
- Run `scripts/check-release.ps1 -Version <version> -FullData` from a clean
  release commit before tagging. Do not replace it with a hand-maintained subset
  of its commands in other documentation.
- Use plain numeric tags such as `0.6.0`; do not prefix release tags with `v`.
- Maintain `CHANGELOG.md` as the complete history with one dated section per
  numeric release, newest version first. Prepend the new release's incremental
  notes and retain published entries. Describe only player-observable addon
  behavior shipped since the prior release. Include UI, commands, settings,
  compatibility, runtime fixes, and addon data or recommendation changes when applicable.
  Exclude development-only work such as governance and documentation, tests and
  CI, tooling and refactors, packaging metadata, release automation, and
  contributor workflow changes. Put those details in commits, pull requests,
  and internal release evidence instead. If a release has no addon behavior
  changes, use the exact note `- No addon behavior changes.`
- Generate and commit `RELEASE_NOTES.md` with `tools/generate_release_notes.py`
  before the release commit. It contains all sections in the current exact
  `MAJOR.MINOR` line, newest first, and is the sole input to GitHub release notes
  and `.pkgmeta`'s `manual-changelog`. Never hand-edit this generated file. A
  new minor or major line starts a fresh view; historical notes stay in
  `CHANGELOG.md` and tags. The release gate checks generation and tag coverage
  using full Git history and tags.
- Update release-specific README references and the fallback version in
  `Config.lua` before tagging.
- CurseForge ingestion is automatic from the pushed Git tag and `.pkgmeta`.
  The release process has no manual CurseForge upload, changelog edit, or other
  author-UI step; make corrections in the repository and publish them through a
  subsequent normal release.
- Keep `BigBiSList.toc` using `@project-version@` unless packaging requirements
  explicitly change.

## Lua Workflow

- `Config.lua` owns addon metadata, saved-variable defaults, and migrations.
- `DataIndex.lua` owns indexing, derived rows, filtering, source summaries,
  ownership helpers, and planner/tooltip data access.
- `Widgets.lua` owns reusable UI primitives.
- `UI.lua` owns the main frame, tabs, filters, rows, settings, and bank scans.
- `Tooltip.lua` owns tooltip hooks and tooltip rendering.
- `Minimap.lua` owns minimap button state and interactions.
- `Core.lua` owns addon load, slash commands, smoke/status commands, and startup
  initialization.

Keep new runtime state under `BigBiSList` or saved variables already owned by
the addon. Avoid new globals. Keep Lua compatible with the target WoW client and
guard optional game APIs with capability checks or `pcall` where the surrounding
code already does so.

## Forever client APIs and runtime quality

- Use the [build-pinned Forever API reference](docs/internal/forever-api.md) for
  changes to client calls, events, templates, tooltip hooks and host integrations.
  Use `python -m tools.forever_api hydrate` in a fresh checkout. Run
  `python -m tools.forever_api check-client` before API-sensitive work or after
  a client patch. If the PC is unreachable, record the live check as pending,
  use `status` for the offline pin and proceed with independent work.
  Recheck the actual build before installation.
  Cite the exact live source declaration or Blizzard UI consumer and the addon
  call site. Check return shapes, nil/secret values, restrictions and event
  timing. Exercise the actual failure path with native and applicable host
  fixtures. Report what requires player verification.
- Keep the installed build and each verified preview independently usable.
  Upcoming API work needs results for both builds. The live client determines
  deployment eligibility. Record announced changes awaiting an export in the
  [API reference](docs/internal/forever-api.md#announcements-awaiting-an-export).
- Apply the [runtime quality review](docs/internal/adr/2026-12-02-forever-runtime-quality.md)
  when changing shared data, filters or item presentation. Verify the exact
  player example and controls through their normal entry points. Measure cold,
  cached, invalidated and idle behavior, including callbacks and jobs a user
  action starts. Keep reported symptoms, reproduced causes and acceptance distinct.
- Preserve completed Forever comparisons while their inputs remain valid. A storage
  cutoff requires a verified client maximum. For changes to preparation or reuse,
  exercise partial preparation, reload and relog in fresh processes. Measure first
  visible results and repeated scoring through the affected player-facing views.
  [Retention and cross-session verification](docs/internal/adr/2026-12-02-retain-valid-forever-comparisons.md)

## Agent Safety

- Check `git status --short --branch` before editing and preserve unrelated
  dirty worktree changes.
- Do not revert, reformat, regenerate, or stage files you did not intentionally
  change for the task.
- Do not run destructive git or filesystem commands unless the user explicitly
  asks for them.
- Keep generated output deterministic. Include the selected flavor's generated
  payload in any change to its canonical data.
- Keep internal docs internal. `.pkgmeta` must ignore `AGENTS.md`, `CLAUDE.md`,
  and `docs`.

## Required Checks

- The user personally verifies the addon in the Forever client. Agent verification
  uses offline replays, generated-data checks, and package checks. Do not use
  Computer Use to launch or operate the game for verification. Record live
  acceptance as pending until the user supplies their results.
- For release work, use the authoritative gate in
  `docs/internal/release-process.md`; a release run must include `-FullData`.
- For non-release changes, run the narrow checks relevant to the files changed.
  Before handoff, state which checks ran and why any applicable check was
  skipped.
