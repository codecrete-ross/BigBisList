# Proposed development sequence for Forever

**Planning only. Implementation stays paused.** This revises the approach to the existing work. No new implementation chat, engineering assignment, installation, automation change or release is authorized. The user must explicitly lift the pause for the scope they choose. Retain unfinished edits, failed evidence, ownership and pending retries.

[Purpose](../README.md) · [56 requirements](../requirements.md) · [Evidence standard](../review.md) · [Ordered work and checks](todo.md) · [Existing status](../../internal/approved-plans/status.md)

## Before any restart

Resolve the [documented omissions](challenges.md), reconcile the [surviving decisions](../decisions.md) in both directions and verify one pinned specification across the repository and planning views. Require a fresh independent review of scope, conflicting instructions and false passes. Record the result and remaining gaps under [G7](feedback.md). Only a new explicit decision can resume implementation. Changing the documents grants no operational authority.

The first handoff after authorization uses the independently reviewed written inventory for enforcement alone. G1 builds the executable mapping and requires renewed acknowledgment. Task 01 establishes [containment](enforcement.md#before-the-first-shared-write) before any shared write. Establish the enforcement system in isolation. G5 must prove it at the destinations before relying on it. G6 is a preliminary assessment until the final G7 exercise and independent exit decision.

## Phase 1 comes first

**Prove we can prevent the failures players already experienced.** Before changing the addon, run the proposed checks against the old packages. The Tier 1 tests once required the filter and Enchants to disappear. The new decision must reject that loss through the ordinary controls, accept a working example and reject the loss if it returns.

[Enforcement design](enforcement.md) · [Historical evidence and expected decisions](regressions.md) · [First-phase work](todo.md#phase-1) · [Feedback and revisions](feedback.md)

1. Give all 56 requirements executable checks or verified independent review decisions. Generate one scorecard with verified, partial, failing and unverified results. A missing required check blocks the decision it protects.
2. Keep the verifier independent of the candidate. Prove it catches the historical failures, deliberate faults and attempts to weaken the tests. Require uncoached task review for interface changes.
3. Prove the verifier can accept a legitimate guide update while detecting a bad one. Test the actual pipeline later on separate unseen inputs. Verify behavior, source changes and migration separately. Reject bad merges, stale first answers and incorrect environments.
4. Require the result before advancing integration, main, the collector, installation or publication. Check direct writes as well as pull requests. Preserve each destination's own approval and verification requirements.
5. Make [G7 · Feedback and revisions](feedback.md) mandatory. Prove that a discovery changes the affected guidance, checks and prior decisions. A routine correction must proceed without a new player decision. An attempt to weaken a requirement must stop.

**Exit only after independent verification.** The first phase must demonstrate both prevention and a safe route for repairs. Existing failures stay visible. A repaired case cannot return, and broader success cannot offset a lost task. See the [exit decision](enforcement.md#exit-decision). Later work requires this evidence and the player's authorization. Every [paired challenge](challenges.md) is mandatory. Include newly added requirements without fixing the count in the verifier.

## Feedback throughout planning and development

Apply G7 from the first planning discussion, including during Phase 1 itself. Record each discovery where the decision is made. At every handoff and checkpoint, reconcile the active requirements, documentation, implementation, tests and open work. Assign an owner, state the impact and keep unresolved evidence visible. No affected task is complete while its guidance conflicts or required evidence is stale.

Within authorized work, correct guidance and add examples or checks when the existing intent is clear. Bring material changes to Planning for a player decision. Reopen any earlier result that depended on a disproven assumption and preserve unrelated evidence. Require a short retrospective and a demonstrated safeguard for significant defects that escaped review. The [feedback process](feedback.md) defines the responsibilities and the [review record](../review.md#a-reusable-review-record) captures the outcome.

## What changes about development

The unit of progress is one decision a player can make correctly. The first addon workflow after Phase 1 is a player hovering a weapon while deciding whether to keep the matching shield. An implementation that changes the tooltip text but leaves a false bag arrow has failed that example. The same early milestone must handle a complete competing ring search, a confirmed negative, independent host painting and recovery, with a new reviewer able to make the right decision unassisted. Block adoption of the design beyond this slice until tasks 04–06 all pass.

- **Keep one accountable owner for the player task.** That owner carries the answer from evidence to the first useful display, through state changes and back. Existing specialists can investigate independent inputs or challenge the result. They do not each define a different meaning of “upgrade.”
- **Choose expected answers before changing the implementation.** Freeze a failure, a positive and a close counterexample. Record the source and independent calculation. Give an independent reviewer only a goal. Prove the test can detect a wrong answer. Do not adopt the last screen, a plan illustration or the current candidate's own arithmetic as its expected answer.
- **Build the smallest complete path first.** Independently test what makes a slow or wrong result inevitable. Resolve that limitation before copying the approach to more callers. Keep independent input research moving where authorized. Do not queue another broad qualification to diagnose a failure already isolated by a focused check.
- **Carry forward evidence only within its scope.** Check one integrated candidate at a time under the existing verification policy. Keep separate results for correctness, file generation, usability, cost, delivery and publication. Show which player outcome changed and which still fails. Preserve the failed run if a later one passes.
- **Make behavior changes explicit.** A newly missing task is a regression unless deliberately replaced with a recorded decision. Update the affected F entry and contradictory operating guidance together. A legitimate data revision changes the input examples in the publication check without redefining product behavior.

### What to do when a failure returns

If a new example breaks a rule that was already marked as covered, reopen that outcome. Find out why its earlier check passed. Identify the first point where the facts, the calculation or the visible answer diverged. Probe a related task where applicable. Retain the control if it fails, or independently verify where the defect stops if it passes. A change limited to one label or one fixture needs evidence that the cause is confined there.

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
| Update and recovery | Separate comparison inputs from source text, order and presentation. Validate dependencies on reuse and retain valid work through an interrupted upgrade. Reconcile outstanding changes and publish at most one patch per eligible cycle. | A spelling change wipes comparisons, a numerical change paints stale advice, or a retry creates two releases. |

**Performance is a design decision from the first case.** With facts ready, require useful personal advice and the correct badge or verified absence in 250 ms, useful Alt in 500 ms, saved rows in 100 ms at 60 FPS and valid saved advice and badges on the first eligible frame. Include the input callback in the 0.5 ms closed or combat and 2 ms ordinary open limits. At 20 FPS the first target spans five frame intervals. Trace acquisition, legal choices, calculation, formatting, actual paint, persistence and drain separately. A faster internal step cannot pay for missing or deferred work. Use the [measurement and noise rules](challenges.md#timing), including the narrow previously approved dynamic allowance.

If preparation and the cheapest correct decision already exceed the available budget, isolate the inputs, share invariant work and test a bounded exact alternative against full enumeration. Only discard an alternative when it is provably irrelevant for every applicable purpose, position, threshold, effect and warning. Fall back to exact evaluation when that proof is unavailable. A correct fallback that arrives late remains a performance failure. Reject a path that saves time by suppressing eligible answers or changing a tolerance. Record the blocking stage and reconsider the architecture before expanding that path.

## Order of proof

| Work | Outcome that permits depending on it |
| --- | --- |
| [Phase 1 · 01–03 and G1–G7](todo.md#phase-1) | Independent controls stop historical failures, admit legitimate work and reopen invalid decisions. All 56 requirements have a result and owner. G7 continues at every checkpoint. |
| [04–06 · Decide a real swap](todo.md#swap) | Both hovers and the bag agree on one complete action in time. A missing baseline, partner or legal gain cannot produce a false mark. |
| [07–09 · Choose a target](todo.md#target) | An unranked gain survives, a restriction gets the right reason, and an exact search reports the supported source without losing the list. |
| [10–12 · Stay in one window](todo.md#window) | The player can filter several slots, read one build, prepare gear, return and explain the result. |
| [13–15 · Keep the answer correct](todo.md#continuity) | Exact variants, equipped gear, host events and saved histories survive concurrent use, cancellation, upgrade and relog. |
| [16–18 · Establish breadth](todo.md#breadth) | The same rule holds across supported specs, levels, item families, character states and surfaces. Every unproven scope stays visible. |
| [19–21 · Survive source changes](todo.md#updates) | Independent update checks survive valid revisions, reject corrupt ones and recover without manual test edits or duplicate publication. |
| [22–24 · Qualify and deliver separately](todo.md#delivery) | The precise candidate has its own evidence and any required player decisions. Public release, activation and a subsequent real scheduled change are distinct. |

Phase 1 applies to every later task. After it passes, the checklist names the additional dependencies. Local review and replacement use the affected workflow checks and existing prerelease policy. The breadth and publication work can continue independently. Public release requires the strict checks and player acceptance on the final artifact. Within Phase 1, independent evidence, usability challenges and disposable update inputs can be prepared in parallel once authorized. Later checks must use the actual candidate. A failed checkpoint stops claims that depend on it. Preserve earlier evidence and the existing prerelease policy. No branch or approval can silently skip Phase 1.

## Resume and handoff boundaries

If the player later authorizes resumption, reconcile the actual shared tip, paused Plan 41 state, other owners' changes, current installation receipt and verified client at that time. Preserve the original work and evidence and choose a candidate only after the comparison. Use the reviewed documentation on the isolated base for the first checks. After containment and destination proof, admit the documentation through the trusted route and reconcile newer control text and status entries without overwriting them. Verify that the contributor instructions lead to the same 56 requirements and the revised handoff includes the full applicable approvals. Use the verified development source for the addon. Reuse the existing Plan 41 owner for its revised scope. Plan 31 retains scheduled intake, Plan 35 independent defect evidence, Plan 39 presentation and release work and Plan 40 performance. A separate newly approved plan would follow the existing registration procedure.

Coordinate overlapping files before editing. Serialize heavy work and use one combined source and qualification sequence on approved infrastructure. Never use a background milestone or a planning document to lift a pause. The original [delivery and handoff rules](../../internal/adr/2026-12-23-complete-plan-handoffs-and-visual-review.md), [release playbook](../../internal/release-process.md) and [verified installation procedure](../../internal/forever-client-installation.md) still apply.
