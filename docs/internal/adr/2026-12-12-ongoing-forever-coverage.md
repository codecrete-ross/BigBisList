# Continue Forever coverage alongside development and installation

On December 12, 2026 the player changed how we decide when to install and when to move to another plan. [Player direction](../approved-plans/27c-forever-ongoing-coverage.md)

On `f47c0ebb` all 57 defined UI models completed, while seven larger areas of interaction still needed evidence. New controls also exposed a real delay in the notice for an unavailable item. Waiting for every possible path to be covered kept delaying delivery as the addon changed. The delay in the notice deserved its own repair. [UI report](../../../.migration/staging/plan27/exact/f47c0ebbf9a3c4935e909ac722a1b1cef96cf385/transitions/report.json) · [Timeout repair](https://github.com/codecrete-ross/BigBisList/commit/4c1e518c2876d15cf30da4a876dce7c1f7d32172)

## Local installation and plan handoff

Plans 27, 27a, 28 and later Forever plans can proceed with outstanding statement, branch and UI transition coverage. This supersedes the coverage condition in the [December 7 installation decision](2026-12-07-gate-next-forever-install-on-regression-coverage.md), [December 9 timing decision](2026-12-09-forever-local-prerelease-timing.md) and [December 10 sequencing decision](2026-12-10-overlap-forever-guide-view-development.md).

- Give the verified candidate and the next plan priority over exhaustive exploration. A coverage run may be queued, in progress or incomplete at handoff. Keep those states visible. A timeout confined to coverage can resume from its checkpoint. Avoid holding a candidate for a coverage-only rerun or restarting its verification for each new test.
- Evaluate the exact candidate's required local and hosted functional checks independently. Keep player workflows, scoring and data correctness, reuse, idle behavior, and the [local timing rules](2026-12-09-forever-local-prerelease-timing.md). A missing required functional result or an observed regression still needs resolution, including a failure found during coverage work. Preserve raw failures and distinguish a broken test from a broken addon.
- Retain the [Mac package, Windows rollback and ordinary-player installation checks](../forever-client-installation.md). Plan 28 can integrate and test new work now. Reconcile the exact predecessor before delivering its own package. The player verifies gameplay. Public release keeps the [release playbook](../release-process.md) and its strict FullData requirements.

## Ongoing coverage

The Plan 27 owner continues the coverage work. Each plan owner supplies changed runtime paths, controls and relevant regression replays when integrating changes. Refresh the inventory against the latest combined package, including new files, events and UI states. Preserve historical results against their original package. Reuse evidence only where the existing checks validate the inputs. Report actual hits, supported exclusions and remaining gaps separately.

Batch changes from [the shared branch](2026-12-10-consolidate-forever-development.md) and use the existing serialized heavy jobs with checkpoint recovery. Prioritize changed and previously failing paths. Keep timing runs uncontended. Let scripts wait for results and [limit model calls](2026-12-11-minimize-model-calls.md) to decisions, actionable failures and completion reports.
