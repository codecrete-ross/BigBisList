# Proposed development sequence for Forever

**Planning only. Implementation stays paused.** This revises the approach to the existing work. No new implementation chat, engineering assignment, installation, automation change or release is authorized. The user must explicitly lift the pause for the scope they choose. Retain unfinished edits, failed evidence, ownership and pending retries.

[Purpose](../README.md) · [49 requirements](../requirements.md) · [Evidence standard](../review.md) · [Ordered work and checks](todo.md) · [Existing status](../../internal/approved-plans/status.md)

## What changes about development

The unit of progress is one decision a player can make correctly. The first example is a player hovering a weapon while deciding whether to keep the matching shield. An implementation that changes the tooltip text but leaves a false bag arrow has failed that example.

- **Keep one accountable owner for the player task.** That owner carries the answer from evidence to the first useful display, through state changes and back. Existing specialists can investigate independent inputs or challenge the result. They do not each define a different meaning of “upgrade.”
- **Choose expected answers before changing the implementation.** Freeze a failure, a positive and a close counterexample. Record the source and independent calculation. Give an independent reviewer only a goal. Prove the test can detect a wrong answer. Do not adopt the last screen, a plan illustration or the current candidate's own arithmetic as its expected answer.
- **Build the smallest complete path first.** Independently test what makes a slow or wrong result inevitable. Resolve that limitation before copying the approach to more callers. Keep independent input research moving where authorized. Do not queue another broad qualification to diagnose a failure already isolated by a focused check.
- **Carry forward evidence only within its scope.** Check one integrated candidate at a time under the existing verification policy. Keep separate results for correctness, file generation, usability, cost, delivery and publication. Show which player outcome changed and which still fails. Preserve the failed run if a later one passes.
- **Make behavior changes explicit.** A newly missing task is a regression unless deliberately replaced with a recorded decision. Update the affected F entry and contradictory operating guidance together. A legitimate data revision changes the input examples in the publication check without redefining product behavior.

### What to do when a failure returns

If a new example breaks a rule that was already marked as covered, reopen that outcome. Find out why its earlier check passed. Identify the first point where the facts, the calculation or the visible answer diverged. Reproduce the same cause on an adjacent task and keep a control that detects it. A change limited to one label or one fixture needs evidence that the cause is confined there.

Report progress as a decision a player can now make, the case that still fails and the evidence for both. For example, “The bag and both hovers now name the paired weapon. Without a verified tank set the bag still shows a Protection arrow. The swap remains open.” Test totals belong with the supporting evidence.

## Design to prove before broad adoption

This is a proposed architecture. Compare it with the working parts of the paused source. Preserve any implementation that earns the required result. No blanket rewrite, new storage schema or universal cache reset is assumed.

| Boundary | Responsibility | Failure the design must prevent |
| --- | --- | --- |
| Exact facts | Keep source text, published position, mechanical fields, acquisition paths, access and observed copies separately attributable by item, variant, client and revision. | A missing effect erases an explicit group drop. A price becomes a confirmed seller. |
| Character and eligibility | Resolve active, preview and verified alternate references, purpose, phase and location. Check known decisive restrictions before requesting expensive facts. | A Ret player gets a Protection gain on the wrong set, or a bow waits for a proc value. |
| One legal action | Evaluate the whole worn change and separately the best relevant owned combination. Preserve exact positions, partner, gains, losses, thresholds, assumptions and unresolved reasons. Keep a complete independent evaluator as a reference. | Two separate upgrades describe half of the same swap. An owned gain appears worthless because acquiring another copy adds nothing. |
| Shared work | Coalesce identical questions. Prioritize the active input and already visible work. Track subscribers, invalidating inputs, outstanding native reads and completion. Cancel obsolete subscribers without abandoning another consumer. | A stale result arrives after a spec change, a single item starts several searches, or moving cost after paint hides a frame stall. |
| Presentation | Deliver the same underlying action to the list, equipment pane, tooltips, badges and inspectors. Use context-specific detail while keeping the meaning. Record the actual visible outcome. | A label is correct in the data and wrong, truncated or missing on a recycled button. |
| Update and recovery | Separate comparison inputs from source text, order and presentation. Validate dependencies on reuse and retain valid work through an interrupted upgrade. Publish a meaningful data change once. | A spelling change wipes comparisons, a numerical change paints stale advice, or a retry creates two releases. |

**Performance is a design decision from the first case.** With facts ready, require useful personal advice and the correct badge or verified absence in 250 ms, useful Alt in 500 ms, saved rows in 100 ms and validated reuse on the first eligible frame. Include the input callback in the 0.5 ms closed or combat and 2 ms ordinary open limits. At 20 FPS the first target spans five frame intervals. Trace acquisition, legal choices, calculation, formatting, actual paint, persistence and drain separately. A faster internal step cannot pay for missing or deferred work.

If preparation and the cheapest correct decision already exceed the available budget, isolate the inputs, share invariant work and test a bounded exact alternative against full enumeration. Only discard an alternative when it is provably irrelevant for every applicable purpose, position, threshold, effect and warning. Fall back to exact evaluation when that proof is unavailable. A correct fallback that arrives late remains a performance failure. Reject a path that saves time by suppressing eligible answers or changing a tolerance. Record the blocking stage and reconsider the architecture before expanding that path.

## Order of proof

| Work | Outcome that permits depending on it |
| --- | --- |
| [01–03 · Establish the evidence](todo.md#evidence) | An independent expected result, known failure and usable populated controls exist. Version and environment mistakes are caught early. |
| [04–06 · Decide a real swap](todo.md#swap) | Both hovers and the bag agree on one complete action in time. A missing baseline, partner or legal gain cannot produce a false mark. |
| [07–09 · Choose a target](todo.md#target) | An unranked gain survives, a restriction gets the right reason, and an exact search reports the supported source without losing the list. |
| [10–12 · Stay in one window](todo.md#window) | The player can filter several slots, read one build, prepare gear, return and explain the result. |
| [13–15 · Keep the answer correct](todo.md#continuity) | Exact variants, equipped gear, host events and saved histories survive concurrent use, cancellation, upgrade and relog. |
| [16–18 · Establish breadth](todo.md#breadth) | The same rule holds across supported specs, levels, item families, character states and surfaces. Every unproven scope stays visible. |
| [19–21 · Survive source changes](todo.md#updates) | Independent update checks survive valid revisions, reject corrupt ones and recover without manual test edits or duplicate publication. |
| [22–24 · Qualify and deliver separately](todo.md#delivery) | The precise candidate has its own evidence and any required player decisions. Public release, activation and a subsequent real scheduled change are distinct. |

The checklist names actual dependencies. Local review and replacement use the affected workflow checks and existing prerelease policy. The breadth and publication work can continue independently. Public release requires the strict checks and player acceptance on the final artifact. A team can prepare independent evidence, usability cases and disposable update inputs alongside the first workflow after authorization. A failed checkpoint stops claims that depend on it. It does not block unrelated authorized work, erase test history or change the existing local prerelease policy.

## Resume and handoff boundaries

If the player later authorizes resumption, reconcile the actual shared tip, paused Plan 41 state, other owners' changes, current installation receipt and verified client at that time. Preserve the original work and evidence and choose a candidate only after the comparison. Bring the reviewed documentation changes into the authorized development line before editing behavior. Apply the documentation changes alone and reconcile newer control text and status entries without overwriting them. Verify that the contributor instructions lead to the same 49 requirements and the revised handoff includes the full applicable approvals. Use the verified development source for the addon. Reuse the existing Plan 41 owner for its revised scope. Plan 31 retains scheduled intake, Plan 35 independent defect evidence, Plan 39 presentation and release work and Plan 40 performance. A separate newly approved plan would follow the existing registration procedure.

Coordinate overlapping files before editing. Serialize heavy work and use one combined source and qualification sequence on approved infrastructure. Never use a background milestone or a planning document to lift a pause. The original [delivery and handoff rules](../../internal/adr/2026-12-23-complete-plan-handoffs-and-visual-review.md), [release playbook](../../internal/release-process.md) and [verified installation procedure](../../internal/forever-client-installation.md) still apply.
