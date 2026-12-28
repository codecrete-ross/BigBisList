# Internal Agent Governance

Start here after reading `AGENTS.md`. Use the owner, input and verification
path for the behavior being changed. Higher-level release and installation
decisions belong to the linked playbooks.

The [Forever requirements](../product/requirements.md) define the player's
outcome. The table below identifies where to check it. Use the
[review record](../product/review.md) with the change. Record the affected
F numbers, reference gear, expected action, a tempting false action, retained
neighboring tasks and the failure that would disprove the change. Give an
independent reviewer only the player's goal before revealing the expected
path. Keep implementation status and unverified behavior explicit.

Use the same pinned product revision across [retained decisions](../product/decisions.md), Pages, briefs and verification. Apply [G7](../product/tasks/feedback.md) on every discovery. Treat the [additional challenges](../product/tasks/challenges.md) as prerequisites alongside the historical failures. Keep shared writes closed pending [independent containment](../product/tasks/enforcement.md#before-the-first-shared-write).

If the test, old screen and current rule disagree, classify the discrepancy
first. Reproduce it with frozen inputs. Check current guide content against
source evidence and verify the actual previous-to-current transition in
separate cases. Do not edit an expectation just to make today's data pass.
When behavior deliberately changes, update the rule and its operating
instructions together and retain the reason in an ADR.

## Change owners and verification

| Change | Owner and valid inputs | Verification entry point |
| --- | --- | --- |
| Client and host API calls | The module calling the API owns its timing and restrictions. `Core.lua` owns startup and the diagnostics commands. `BaganatorBank.lua` handles the remote-bank integration. | Follow the [build-pinned API reference](forever-api.md). Verify the installed build and any affected verified preview using native and paired host replays. |
| Exact item facts and tier or faction eligibility | `ForeverGearRating.lua` normalizes links and reads exact facts, including random rolls. `UI.lua` coordinates the native item request. `DataIndex.lua` builds the endgame shortlist. `ForeverBrowse.lua` applies the reviewed versions when preparing BiS List recommendations. Catalog search receives the exact identities from the same catalog. | Run the relevant `tests.test_forever_recovery` cases and `python -m tools.forever_published_bis --lua <lua51>`. Review levels, faction, variant link, grant evidence and the unresolved disposition independently. |
| Personal comparisons and retained records | `ForeverScoring.lua` owns scoring. `ForeverGearRating.lua` owns comparison keys and contexts. `ForeverGuide.lua` owns the portable prepared views, saved comparisons and reuse. `Config.lua` owns saved-variable schema and migration. | Run `python -m tools.forever_item_winners --lua <lua51> --self-test` and the affected controls in `tests/replay_forever_preparation.lua`. Follow [retention and cross-session verification](adr/2026-12-02-retain-valid-forever-comparisons.md). |
| Lists, selection, visible item facts and inspectors | `ForeverBrowse.lua` owns prepared requests, viewport binding and paint scheduling. `UI.lua` binds pooled rows, presents item art and rarity and manages interaction. `Widgets.lua` owns reusable painting and tooltip sections. `ComparisonUI.lua` and `DetailsSources.lua` own the respective layouts. | Run `python -m unittest tests.test_forever_bis_list tests.test_ui_gear_workflow` and the affected scroll, search, slot picker and saved-view replays. [Runtime quality review](adr/2026-12-02-forever-runtime-quality.md) |
| Standing hover and storage badge | `Tooltip.lua` owns the tooltip identity and rendered advice. `AcquisitionHighlights.lua` owns verified bag and bank bindings and their shared comparison subscribers. `BadgeDependencies.lua` tracks invalidation from exact comparison inputs. | Run `python -m unittest tests.test_forever_tooltips tests.test_forever_badge_lifecycle`. Replay native and actual Baganator live and cached rows using `tests/replay_forever_idle.lua` and the private fixtures. |
| Source intake, generation and a weekly candidate | Registered normalized evidence lives under `data/raw`. Review decisions and datasets live under `data/canonical/forever`. The importer and generator own shipped Lua. `tools.forever_weekly` owns source checkpoints, review holds and disposable patch preparation. | Use the [data and weekly release workflow](release-process.md#forever-collection-and-data-releases) and the importer, cache and weekly recovery tests. Use `python tools/generate_lua.py --flavor forever --check` on generated changes. |
| Public gate and local installation | `scripts/check-release.ps1` owns release checks. The Mac builds the package at the verified commit. The Windows installer verifies the staged and installed file sets and the ordinary player's access. | Run the [authoritative release gate](release-process.md#automated-release-gate). Follow the [Forever G-drive procedure](forever-client-installation.md) for preflight, rollback rehearsal and ordinary-player file reads. |

The root is the CurseForge addon layout. Forever loads `BigBiSList_Camelot.toc`,
`DataForever.lua`, `PublishedGearForever.lua` and the Guide archives. Anniversary
uses `BigBiSList.toc` and `Data.lua` for explicitly scoped work. The reference
addon under `vendor/reference/BIS-TBC-1.15` serves parity and provenance.

## Change Decisions

- For UI/runtime behavior, edit the smallest responsible Lua module and add or
  adjust a replay of the player interaction. Use the exact-build declarations,
  Blizzard UI code and host fixtures in the [Forever API reference](forever-api.md)
  to check the harness assumptions. Static checks can supplement a replay.
- For data correctness, prefer source snapshots and importer changes over
  hand-editing large canonical files. Use overrides only for reviewed
  exceptions.
- For generated data, never patch `Data.lua` directly. Change canonical data or
  tooling, then regenerate.
- For release packaging, update `.pkgmeta`, `.toc`, and release docs only when
  the task is explicitly about packaging or release preparation.
- For release preparation, follow `docs/internal/release-process.md` for version
  selection, required checks, manual smoke evidence, tagging, and publishing.
  It is the authoritative release checklist; invoke
  `scripts/check-release.ps1 -Version <version> -FullData` rather than copying
  individual gate commands into another document.
- For internal governance, use `AGENTS.md` for concise rules and
  `docs/internal` for deeper policy. Keep `CLAUDE.md` as a pointer only.

## Define completion before implementation

For each player-facing change, record the first useful result, the finished
result, the result when an expected input never arrives, and the adjacent
views or controls that must keep working. Name the owner of every pending
operation, the event that finishes it, and how it releases its consumer when
cancelled, failed, closed or rebound. Keep reviewed grades, catalog identities,
observed client facts and personal comparisons distinct in the evidence.

Review those outcomes independently of the patch. Make the regression fail
at the affected control on the known runtime, then verify the corrected
outcome on the candidate. Use faults that the test must detect for combined
recommendations, artwork and stationary advice. An unreproduced report stays
open with the cases already exercised. Preserve dates, builds, item links,
source variants and host mode in the replay receipt.

Use the same finished screen to judge both behavior and timing. Time the
input callback and work it starts through final visible publication. Check
focus, selected values, scroll position, quality color, exact link, rank and
advice through actual controls. Measure cold, cached, invalidated and idle
cases. For saved behavior, open the save in fresh processes and identify
which records reused their validated inputs. [Review findings and repairs](forever-development-review.md)

## Worktree Discipline

- Start by checking `git status --short --branch`.
- Treat existing modifications as user or prior-agent work. Do not revert them.
- If a required edit touches a dirty file, inspect the current diff first and
  make a narrow additive change that preserves existing work.
- Avoid broad formatting passes unless formatting is the requested task.
- Keep generated files and their source inputs together in one logical change.

## Review Checklist

- The change preserves the Forever target and root addon packaging. Anniversary
  review requires explicit player direction.
- User-facing docs, addon text, slash commands, saved variables, and globals are
  unchanged unless explicitly requested.
- Data lineage remains traceable through manifest entries, snapshots,
  canonical JSON, overrides, and generated Lua.
- Manual data corrections have an override record with id, target, reason,
  reviewer, reviewed date, and source URL.
- The selected flavor's generated data is current if its canonical inputs changed.
- `.pkgmeta` excludes internal-only docs and development-only directories.
- The authoritative release gate was run with `-FullData` for a release, and
  its result is recorded.
- The client scope and any applicable official schedule review are recorded.
- Runtime and UI reports identify offline verification and the player's dated
  in-game observations separately. Mark gameplay acceptance pending until
  the player supplies a result.
- Any skipped check records the reason, risk, owner, and follow-up rather than
  being silently omitted.

## Agent-Authored Work

Agent decisions that matter after the chat ends should be recorded in durable
repo artifacts: commit messages, PR descriptions, review notes, or internal
docs. Chat history is not a substitute for provenance when a future maintainer
needs to understand why a policy, source, override, or generated artifact
changed.
