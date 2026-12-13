# Plan 27d — Accelerate verification and implementation

## 1. Immediate priority

Implement this as an independent infrastructure update starting immediately upon approval. Plan 28 and other active development continue uninterrupted.

The last installed Plan 27 [hosted qualification](https://github.com/codecrete-ross/BigBisList/actions/runs/49053407551/job/150887551300) took approximately 3 hours and 18 minutes. Guide reproduction alone consumed 106 minutes.

**Target a routine qualification time of 30–60 minutes**, with measured improvements reported separately for cold and cached runs. Preserve existing verification fidelity.

## 2. Accelerate CI and local workflows

| Area | Change |
|---|---|
| Mac and GitHub | Run independent qualification concurrently against the same frozen candidate. |
| Guide generation | Benchmark one, two and four parallel workers. Select the fastest reliable configuration for each environment. |
| FullData | Split independent unit, packaged behavior, data, scoring and Guide checks into parallel jobs. |
| Performance testing | Run timing measurements on isolated resources without competing workloads. |
| Windows deployment | Stage and rehearse rollback concurrently with qualification whenever the PC is available. |
| Local storage | Keep active qualification files outside iCloud-managed storage to prevent filesystem stalls. |
| Failure detection | Run inexpensive checks and previously failing scenarios first, before committing hours to broader verification. |

Replace the global single-heavy-workflow restriction with resource-aware scheduling. Independent machines can work simultaneously. Protect local timing measurements and avoid resource exhaustion.

## 3. Eliminate unnecessary repeat work

- Reuse independently verified Guide generation results across commits when every relevant source, compiler, configuration, client-data and toolchain dependency matches.
- Rebuild missing, changed or corrupted components and verify both resulting Guide payloads against the candidate.
- Use trusted, digest-verified [workflow artifacts](https://docs.github.com/en/actions/tutorials/store-and-share-data) across branches and runs.
- Preserve completed checkpoints during retries. Never transfer an earlier release verdict to a different commit.
- Batch implementation changes before expensive qualification. Avoid replacing active candidates for unrelated test improvements.
- Automate workflow supervision, retries and evidence collection with scripts. Minimize model calls and eliminate repetitive status polling by implementation agents.

## 4. Preserve qualification standards

Retain the existing `-FullData` interface and a single authoritative release decision aggregating all required results.

- Preserve every required functional check, fault-injection test, scoring validation and package integrity check.
- Preserve Plan 27b's local performance disposition and Plan 27c's independent exhaustive coverage work.
- Keep strict public release requirements intact.
- Reject incomplete, stale, contradictory or incorrectly reused evidence.
- Require successful local and hosted qualification, rollback rehearsal and ordinary-player verification before installation.

Benchmark the accelerated and existing workflows against identical addon contents. Verify equivalent results, deliberate failure detection, cache invalidation, interrupted-run recovery and lower elapsed time. Retain the serial runner as a recovery option.

## 5. Implementation model and immediate rollout

**GPT‑6.3 Astra Medium becomes the standard implementation model for Big BiS List upon approval.**

- Assign one new GPT‑6.3 Astra Medium implementation chat to this update.
- Use the same model for all future implementation chats and existing implementation owners on their next turn.
- Update project instructions and implementation handoff templates, preserving historical approved plans verbatim.
- Merge the verified infrastructure into `codex/forever-integration`.

Immediately distribute the completed update to every active and pending plan.

| Plan | Required adoption |
|---|---|
| 27 | Ongoing coverage and regression verification |
| 28 | Current qualification and delivery |
| 29 | Universal item comparisons and badges |
| 30 | Enhancements catalog, integration and delivery |
| Future plans | Default implementation and verification workflow |

Each owner finishes in-flight checks and adopts the update at the next safe checkpoint. Record adoption centrally and preserve compatible completed work.

This update requires no addon installation of its own and introduces no additional dependency delaying feature development. Existing installation ordering remains intact.
