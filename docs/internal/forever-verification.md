# Running Forever verification

Check the [current execution decision](approved-plans/status.md) before
starting or resuming work. During a player pause, preserve the evidence and
existing owners. A milestone never authorizes a restart. The handoff and
resume procedures below apply only within currently authorized work.
Use the [product checks](../product/review.md) to define what a functional
result must show.

[Plan 27d](approved-plans/27d-accelerate-verification-and-implementation.md)
keeps one FullData decision for each frozen candidate. The target is 30–60 minutes
for a routine qualification. Report cold generation, verified reuse and overall
wall time separately. Measure from dispatch through the final check, including
setup and artifact collection. A target is never evidence that a run finished.

## Handoff

Use one GPT‑6.3 Astra Medium implementation chat per approved plan.
[Start independent work immediately](adr/2026-12-15-independent-forever-development.md)
from verified development source. While a frozen candidate is being tested,
work on subsequent phases in isolation. Reconcile `codex/forever-integration`
at safe checkpoints and keep checks tied to their original commits. Batch
related changes before freezing a new revision. Keep unfinished
code and UI coverage running independently under Plan 27c. A reproduced
functional problem still needs a disposition.

Record the plan, source branch, full commit, last known installation if available,
private evidence location, assigned resources, prior checkpoints, required
controls and handoff destination. Confirm both Guide indexes match the candidate
before qualification. Regenerate stale data from the matching producer.
Keep private captures, host fixtures, machine credentials and player data on
the Mac. Push only reviewed development files.

## Resume dependent work

Check the current scope, [required decisions](../product/tasks/plan.md#before-any-restart), independent protections and [G7 review](../product/tasks/feedback.md) first. No milestone or missed notification can revive paused work. A source-only check on a PR head cannot qualify its combined merge result or supply delivery authority.

When an approved change lands on `codex/forever-integration` or a live install
is verified, the implementation owner sends the exact milestone to
[Planning](approved-plans/index.md) immediately. Preserve the source commit,
installation receipt when applicable, test scope and remaining limitations.
The recipient handles the event once. Do not poll implementation chats.

Planning runs `python -B -m tools.forever_handoffs claim` from the resident,
reviewed `codex/forever-plan33-records` checkout. The daily collector also
checks for missed handoffs after its run, even if collection fails. No extra
model is scheduled. The tool reads the shared Git tip and checks the ordinary
player's current receipt against its exact Git inventory. It caches a successful
file check only for byte-identical receipt contents and rechecks ancestry.
A missing Windows receipt leaves source handoffs independent. Plan 34 gets
`P33-source-v1` from shared progression code even with an older installation or
no receipt. A later `P33-installed-v1` refreshes only the installed baseline.
The original installation-dependent handoffs below are historical. For new
dependencies use the earliest available source or specific input. Start all
independent tasks even before that notice.

For each notice, use Codex `send_message_to_thread` with the returned local
thread, exact message and GPT‑6.3 Astra Medium. Only the approved owners in
the [index](approved-plans/index.md) can receive work. After a successful app
reply, run `python -B -m tools.forever_handoffs ack TOKEN RETURNED_THREAD_ID`.
Never acknowledge a missing, failed or mismatched reply. Record a matching
app reply already received for the same task instead of sending it again.

The private SQLite file in `~/Library/Application Support/BigBiSList/handoffs`
stores the task, recipient, evidence commit, claim and delivery timestamps.
Run `python -B -m tools.forever_handoffs status` to read it. Claims expire
after 30 minutes. The next pass rechecks current evidence before retrying.
An interruption after sending but before acknowledgement can repeat a notice.
The same task ID always resumes the existing assignment. Never create a chat,
start a duplicate run or claim a delivery from a source notification.

The one-time source notices connect the shared Enhancements tab, stat panel
and first revised discovery catalog to the raid owner. The first additional
raid phase goes to the external display and ongoing coverage owners. Live notices
cover the original Plan 29 to 30 dependency, the stat panel after Enhancements
and the raid owner's return after the panel and Buyback install. A single
combined install skips the obsolete panel delivery notice. A branch push or a
lab rehearsal cannot claim that live milestone. Later data updates use the collector
and the normal generated inputs without a new assignment per item.
When approving a new dependency, add its named recipient and evidence rule
to the reviewed routing table and test the interrupted and repeated paths.

The first shared Plan 34A hover driver connecting the revision-aware publication
probe and equipment swap replay triggers `P34A-replay-v1` for Plan 35. This is
a one-time source handoff. Match each report to its own tested package before
comparing measurements. Continue historical investigation without waiting for
this notice. The notice never establishes qualification or triggers installation.

## Plan 36 audit

When the remaining approved work through Plan 34C has landed, the Plan 34
owner records completion in `docs/internal/approved-plans/36-ready.json` on
the shared branch. Use one JSON object with exactly the keys `34A`, `34B`
and `34C`. Each value is the full lowercase Git SHA of its completed source
commit. A single cumulative commit may cover multiple phases. Verify that
applicable outstanding collector, storage, progression and investigation work
is included before adding the file. Never create a placeholder on shared.

Run the existing handoff check at that milestone. The first qualifying claim
pins the shared commit for `P36-audit-v1`. Deliver it to the registered audit
owner once. The owner checks the actual source before specialist review,
preserves independent findings, then compares them to existing evidence.
Keep a single baseline report keyed to the frozen SHA. If a milestone is
missing or contradicted, correct the completion record before auditing.
Daily recovery uses the same queue. No Windows or publication requirement.

## Mac and Windows

Use a resident checkout and private scratch space outside synced folders.
The Mac coordinator accepts reviewed, private Bash adapters. A typical command
from the candidate checkout is

```sh
python -m tools.forever_qualify --commit "$(git rev-parse HEAD)" \
    --scratch "$LOCAL_EVIDENCE" --hooks "$DELIVERY_TOOLS" --guide-workers 4 \
    --defer-windows
```

Use `--defer-windows` for development. The command requires the first four
adapters, omits `rehearse.sh` and exits zero only on source success. In
`sequence.json`, `source_completed` records that decision, `windows_deferred`
is true, and `completed` stays false. No rehearsal receipt is written. The
collector uses this mode for shipped changes. It retains refreshed evidence
privately when the catalog facts and other verified inputs have not changed.

The coordinator verifies the public remote branch, clean commit and resident
inputs. Each adapter receives the full commit as its only argument, starts
in that checkout and must return nonzero on a missing or failed check. Use
`BBL_QUALIFICATION_RUN` for private working files. Keep the verified delivery
paths and receipts the installation verifier needs. No adapter may install
into a live addon directory.

| Adapter | Work and evidence |
|---|---|
| `stage.sh` | Build the official Mac prerelease and verify the package, manifest and Guide continuity. Live inventory belongs to Windows delivery. |
| `local.sh` | Run `scripts/check-release.ps1 -FullData -LocalForeverPrerelease` against the verified ZIP and private fixtures. Save the exit record and complete logs. |
| `after-mac.sh` | Finish plan-specific controls and matched measurements on the same Mac after a successful local result. |
| `hosted.sh` | Find or dispatch the exact hosted prerelease once. Pass `BBL_CI_EXECUTION` to the execution input. Wait in the script, verify the hosted artifact and evaluate the hosted local disposition. |
| `rehearse.sh` | Use the official ZIP for an isolated Windows rehearsal, verify rollback and independently recheck the unchanged live installation under the ordinary player account. |

After staging, run Mac and hosted checks together. For a new run with an
available PC, omit `--defer-windows` to include rehearsal. The Mac lock ends
with the local measurements even if a peer is still running. For a deferred
run, the single delivery owner later uses the reviewed Windows adapter with
the exact archived commit, ZIP, manifest and source evidence. Refresh the
client and installed baseline, then record the actual Windows results
separately. Reuse exact valid checks and preserve the original sequence.
A changed candidate or incompatible client requires new matching evidence.

Invoke `scripts/verify-forever-mac.ps1` with `pwsh -File`, `-Version`,
`-PythonPath` and `-LocalForeverPrerelease` for the Mac FullData step.
Record its exit code and confirm the local pass line and final summary in the
log. Reading `$LASTEXITCODE` after a nested script can return a native
subcheck's exit code even after PowerShell accepted the complete run.
Reserve the Mac for timing, including the release suite and matched checks. The
coordinator serializes Mac owners with a per-user lock. Avoid competing local
work while those tests run. Use `--serial` for recovery. The coordinator records
per-adapter exit codes, durations and overall time. The delivery verifier still
checks the independent Mac, Windows and hosted receipts before any cutover.
The [Windows delivery procedure](forever-client-installation.md) still governs
the live install, rollback copy and independent ordinary-player readback.

## GitHub

Use the **Release check** workflow with `flavor=forever`,
`qualification=local-prerelease`, and `execution=parallel`. Public release
uses the default public profile. The workflow runs only in a public repository
on [standard GitHub-hosted runners](https://docs.github.com/en/billing/concepts/product-billing/github-actions).
Do not select larger runners or raise spending limits. Keep at most fourteen
parallel workers, under the [standard twenty-job limit](https://docs.github.com/en/actions/reference/limits).
Jobs queue when other workflows occupy capacity.

Preflight checks Guide consistency and recent behavioral failures. The
[stage map](../../scripts/forever-jobs.json) distributes FullData across
twelve prerelease workers. Two additional public workers run exhaustive
executable and UI checks. Timing and the unit suite each have a dedicated
runner. Worker success means the worker recorded evidence. The
`release-check` job verifies the complete set and applies the existing
PowerShell gate, including strict timing. A strict failure remains visible
when the [local disposition](adr/2026-12-09-forever-local-prerelease-timing.md)
accepts a verified numerical miss. Consult the complete stage summary and
the exact `forever-regression-<attempt>` archive.

Keep the same workflow run for recovery. On provider interruption, allow
the current attempt to finish publishing its checkpoints and rerun the
**whole** workflow with `gh run rerun "$RUN_ID"`. A partial job rerun
cannot supply the complete set of current-attempt receipts. Restore only
verified checkpoint inputs. A specific behavior failure needs investigation.
Use `execution=serial` to run the original gate if the parallel machinery
requires repair. Leave release, publication and unrelated weekly automation
settings unchanged.

## Guide parts

New local checks export verified parts to the private run directory.
Use `--guide-import "$TRUSTED_EXPORT"` only for a prior local export
from a verified owner. Use `--legacy-guide` to resume existing exact Mac
checkpoints through the original producer. The legacy format lacks the
additional provenance to authorize reuse across commits.

For a hosted prerelease the worker looks for an earlier owner dispatch in
the same repository with unchanged verification code. It verifies the GitHub
run, archive digest and producer receipt. Fresh Windows builds use MSVC
`/Brepro` for both compilation and linking to keep timestamps out of the
binary identity. A different Lua executable or DLL invalidates reuse even
if both report Lua 5.1.5. The producer independently checks
the client, fixtures, generator dependencies, runtime, both index bodies and
each part against the candidate. Interrupted generation can retain individual
completed parts. Changed, corrupt or unavailable inputs cause regeneration.
The worker assembles and compares both final indexes and emits
`guide-reuse.json` with per-part decisions, sizes and elapsed time. Public
checks always run the original producer with exact-run checkpoints.

Use the same source and platform for worker comparisons. Set
`BBL_GUIDE_WORKERS` to 1, 2 and 4 separately, point each run at a new
checkpoint directory, then run
`python -m tools.forever_guide_index --verify --lua "$LUA" --checkpoint "$NEW_ROOT"`.
Compare the verified payloads and elapsed times. A cache trial must identify
the source run and counts of imported, resumed and rebuilt parts. Never carry
a release verdict between commits.
