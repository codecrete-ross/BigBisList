# Phase 1 · Enforce the Forever requirements

**Proposed work. Implementation is paused.** This is the first phase if the player authorizes a restart. No new addon feature, performance change, data promotion or repair begins under this proposal until enforcement is proven. Existing work, local edits, evidence, schedules and pending retries stay intact. Neither this plan nor a successful check grants permission to change a live system.

[Plan](plan.md) · [Checklist](todo.md#phase-1) · [Historical challenges](regressions.md) · [Product requirements](../requirements.md) · [Review guide](../review.md)

## What must change

The old opening test could pass precisely because Tier 1 hid the slot filter. A green result must mean the player can actually select Head and Wrist, switch phases, check preparation and return. The same rule applies to every player decision, including what someone should equip or keep.

At the December 28 review, GitHub required `release-check` and resolved conversations on main, with zero required approving reviews. The integration branch had no effective branch rules. [Exploration](../../../.github/workflows/forever-exploration.yml) follows a push. The [collector](../../../tools/forever_collector.py) qualifies a candidate and can push directly. A pull-request check alone leaves that path open. Recheck effective settings and all writers when authorized.

## Before the first shared write

Task 01 begins only with an explicit restart. Inventory every writer to integration, protected branches, checks, tags, releases, installation and switch state. Include humans, privileged bypasses, tokens, scheduled or local collectors, old commands, recovery jobs, retries, pending PRs and queued merges. Identify the actual destination, granted scope, holder, revocation path, current state and outstanding effect. Keep a dated readback and the original receipts independently of the candidate.

The release owner and an independent reviewer must verify that no pending or new write can cross the boundary while enforcement is being prepared. Reconcile in-flight outcomes first. Require effective destination denial, independently controlled access or proven isolation. A promise to avoid a command or a disabled local switch is insufficient. Any real change to permissions, pending work, scheduling or credentials needs its own authority. If any route is uncontrolled, keep work on disposable destinations without production credentials and keep shared advancement closed.

Bootstrap from a reviewed policy revision and independently controlled decision record outside the proposed changes. Test installation of the controls and recovery from interrupted setup in isolation. A separately authorized administrator can establish protection through the destination's administrative controls. Require independent effective readback before admitting even the first proposed integration through that protection. G5 proves enforcement and denies bypass. G6 and G7 complete exit. No self-approving first merge.

## Make the requirements executable

Build one machine-readable index keyed by [F01–F56](../requirements.md). Keep intent in the existing requirement text. Generate the review report from the index and actual results. Never maintain a second hand-edited checklist of passes. Discover all current IDs and subordinate conditions from the protected specification, including its [decision history](../decisions.md). Require a reviewed change to add or retire scope. Planning first supplies a human-readable, independently reviewed inventory of clauses and open gaps. The initial handoff after authorization covers only containment and isolated enforcement. It requires the inventory and original decisions, with no dependency on tools still to be built. At G1 reconcile the executable map against that inventory both ways, then require renewed acknowledgment before relying on it for subsequent work. A constant count cannot establish coverage.

| Every requirement needs | What the verifier must check |
| --- | --- |
| Owner and scope | Responsible owner, supported profiles, stages, hosts, item types, entry points, shared dependencies and affected neighboring tasks. |
| Independent expectation | Starting character, reference equipment, evidence, action, first and final result, a worthwhile positive case, a tempting false answer and expected treatment of incomplete inputs. |
| Required evidence | Named executable cases, actual assertions, expected number of observations, timing limits, opposite controls, any uncoached review or player evidence and the decisions they govern. |
| Feedback | Finding reference, affected requirements, evidence for changed scope, review decision, owner, reopened cases and the next check. |
| Identity and history | Approved policy version, base and candidate commits, package members, build, source and fixture revisions, verifier identity, raw evidence references and previous disposition. Keep private inputs out of public reports. |

Give each requirement a runnable decision. For work that needs judgment, automate checking that the correct independent review exists for the exact candidate, scope and task. Only a reviewer can judge whether an explanation is useful. Only the player can accept live gameplay.

Select required checks from the actual diff, both sides of renames, generated inputs and their consumers. Combine that set with the author's declared scope and the mandatory historical checks. Changes to shared logic expand the set. An unknown path or missing mapping requires broader verification or a stop. An author cannot opt out by omitting an F number.

Compare what should have run with what actually ran, down to the assertion and witnessed item or interaction. An absent, skipped, inconclusive, stale or interrupted required check blocks the decision it protects. A successful process exit or matching test count alone earns no credit.

## Reconcile new evidence at every decision

[G7](feedback.md) applies to the planning brief, owner handoffs, development, verification and later player feedback. The [Phase 1 exercises](feedback.md#phase-1-proof) demonstrate it. Reconcile each finding with the independently identified scope. Check the changed requirements, documentation, tests, review decisions and owner acknowledgments against the current revision. A link alone cannot verify that an instruction is correct. Independent review must resolve conflicting meanings.

When evidence undermines a prior pass, reopen the affected case before computing the next decision. Reject stale claims across connected tasks, including earlier phase results. Keep old receipts for their original scope and do not carry forward their invalidated conclusions. Review valid unchanged evidence separately. A new finding cannot add its own exception to the protected baseline.

Bind each decision to the applicable finding, requirement, guidance and review revisions as well as the candidate. Compare them with the latest trusted record at the handoff or write, including retries. Refuse a stale decision even when the commit is unchanged. Confirm the impact independently and recheck only the affected claims before issuing a fresh decision.

## Keep the judge independent

- Planning records the goal and existing player decisions. An independent reviewer checks the expected answers against original sources, complete legal gear changes and preserved player examples before the implementation owner works on the behavior.
- Run the controlling verifier and expected checks from a separately reviewed, trusted revision. The candidate supplies the proposed addon and data. Its own test files, log summary or self-reported score cannot establish acceptance. Keep authority to advance a protected destination separate from candidate execution.
- Compare tests, assertions, scenarios, fixtures, source exceptions, performance budgets, exclusions, workflow definitions and the verifier itself against the trusted version. Stop for independent review if a check disappears, becomes easier, changes meaning or can be skipped. A replacement must still catch the prior defect on the same inputs.
- Change an obsolete expectation separately. Preserve the rejected expectation and evidence, link the applicable player decision and show the replacement fails for the right reason before adopting it. Require explicit player approval for a material change in meaning, removed capability or relaxed requirement. No routine approvals for conforming data revisions.
- Require an independent review of changes to the rules or their enforcement. A review by the author under a different label is insufficient. If the available account or branch policy cannot enforce separation, record that gap and keep that path closed. Do not claim a second agent is a separate GitHub approver.

## Where the decision must stop work

| Gate | Evidence required before advancing |
| --- | --- |
| Requirements | Complete index, findings, consistent guidance and current evidence across affected scopes. Apply G7. Reject missing coverage, stale credit and silent weakening. |
| Behavior | Frozen player examples, deliberate failures and verified recovery. Loss of a familiar task or stale first answer fails even if a later redraw is correct. |
| Data | Independent publisher evidence, exact item and source, intact neighbors, stable positions, complete merge and both generated Guide files loaded by target Lua. |
| Comparisons | Independently calculated legal actions, full equipped sets, gains and losses, alternate sets, partners, slots, effects and actual text and icons. |
| Performance | Comparable populated trials. With facts ready, 250 ms for advice and mark or verified absence, 500 ms for useful Alt, 100 ms at 60 FPS for saved rows and first eligible frame for valid advice and badges. Check 0.5 ms closed or in combat and 2 ms ordinarily open, including callbacks and work after display. |
| Interface | Populated narrow and wide states, real controls, keyboard and mouse, focus, readability, unsupported states and uncoached completion. A replay or screenshot alone cannot establish discovery. |
| Delivery and publication | Same verified package and required approvals at each boundary. Separate installation, gameplay, strict public qualification, launch, downloaded file verification, activation and first real change. |

Use fast focused checks during work. Apply the required checks to the exact candidate **before** promotion. Keep one coordinated qualification. Reuse individual receipts only when all relevant identities match. Do not repeat heavy checks just to fill out another report.

1. **Integration.** Require a trusted result on the exact proposed change at the protected destination. Cover manual updates and the scheduled collector. If direct updates cannot be constrained equivalently, route them through checked pull requests. Keep the source branch available for experiments. A changed base, changed candidate or stale approval requires a fresh decision.
2. **Main and public tags.** Preserve the existing required release check and strict [release playbook](../../internal/release-process.md). Verify the actual merge result and content to be tagged before creating a numeric tag. Guard tag, release and publishing credentials as well as repository merges. A post-push alert cannot prevent ingestion. A green head-only job has no merge authority. Require the trusted decision on the exact combined tree and ordered parents or merge queue candidate, then verify the actual resulting commit again before tagging.
3. **Local replacement.** Require the applicable product evidence, functional checks, populated comparison beside both originals, explicit approval, live build check, rehearsal, rollback and ordinary-player readback. Apply the existing local timing rules. Ongoing broad coverage remains separate. A known functional regression still blocks installation.
4. **Automatic updates.** Keep the single existing scheduler. Verify the accepted release and actual published download before authorized activation. Check changed data through the same requirements. Verify enablement and the exact target again on retries. Reject duplicate effects and unverified contents. No automatic local replacement.

Use disposable destinations for negative tests. Inspect effective rules, bypass rights and credential paths for every real destination before claiming protection. No live write is a negative test. Record a missing permission or unprotected path explicitly.

**At the instant of each effect**, require the intended base, incoming revision, exact proposed result, current authorization, governing evidence revision and permitted state. Enforce that condition at the destination or through its only authorized writer with serialized state changes and a conditional update. A read followed by an unconditional write leaves a race. If the platform cannot enforce this for a delayed merge, prohibit unattended queued merges. Disablement must invalidate outstanding authority before another effect can start. Observe actual state after an interrupted response. Preserve already completed effects and stop the next one. A tag can trigger ingestion without any further action by us.

For the policy transition, remove stale alternate instructions, then prove old standalone commands, manual recovery, bypass credentials, scheduled retries and changes to the gate itself cannot bypass the boundary. If protection cannot be established on approved infrastructure, record the affected path as blocked.

## A scorecard that cannot turn failure into progress

Generate one row per requirement for each candidate. Show the decision a player can make, status, scope, baseline change, evidence, missing checks and owner. Keep individual cases under each row. Intermediate observations, existing failures and new regressions must be visible even if totals improve.

| Status | Meaning |
| --- | --- |
| Failing | At least one applicable case produced a wrong answer or missed a required limit. Keep the failure even if other evidence is absent. |
| Unverified | No trustworthy result exists for the claimed scope. |
| Partial | Some applicable cases passed, none failed, and required scope or review is still missing. |
| Verified | Every applicable result for that claim is present, current and satisfactory, including any required review. |

**Start from known failures.** Record the historical cases and current shared state separately. Always compute the absolute outcome first. For a prevention exercise, introduce the observed defect after a passing control and require a denial. Evaluate an unchanged pre-existing failure separately against the approved development baseline. Name each affected case, owner, permitted scope, review date and reason. A recorded failure stays red. A blanket exception for a feature, build or suite is invalid.

Keep the exception list in a protected record outside candidate control. Bind each entry to the current shared base, verifier version, case, inputs and precise failure. Require independent approval at onboarding. At each integration advance, retire repaired entries and bind the remaining ones to that advance as a single decision. If either update is interrupted, stop the next advance until the decision and destination agree. Reject an old parent, a candidate-edited exception or an attempt to revive a closed failure.

Allow incremental development only when every required case ran, previously passing cases still pass, existing failures have not worsened and the change meets its declared repair objective. Compare individual outcomes under the same inputs and existing timing rules. A genuine new failure, a lost observation or a different failure under the same name blocks advancement. Retire a recorded failure as soon as it is fixed. Reintroducing it must fail. An expired or changed record needs fresh independent review.

**Previously unobservable cost.** A missing glyph had no valid latency measurement. If a repair restores the correct glyph late, keep the previous missing result and the newly measured timing failure distinct and red in their respective records. Do not invent a zero-time baseline. Before any development-only advance, require independent proof that the original output was absent, the repair is correct and safe, the delayed first output and drain are fully measured, and no neighboring or previously measurable result worsened. The protected reviewer must explicitly authorize this exact staged repair with an owner, bounded scope, expiry and next timing check. Reject an ordinary regression, measurement loss or a relabeled old miss. Without approval it stays isolated. Carry the original failure, owner, narrowing scope, blocked consumers, expiry and installation restriction through every descendant, including unrelated changes and any rebaseline. No rollover may extend or erase them. Refuse adoption, installation of a descendant carrying the exception or strict clearance until the limits pass independently. Test an unrelated advance followed by a local diagnostic install request and reject it.

Apply the [paired timing rules](challenges.md#timing) to classify noise independently of the strict outcome. Keep every failed observation. No conclusion about improvement or parity from an unstable control.

This comparison allows staged repairs on the development line only. It cannot authorize installation, make an unsafe result acceptable, lower a public limit or mark a feature complete. Missing evidence for an affected check blocks promotion. Keep broader unfinished checks visible under the existing coverage policy.

## Prove routine changes can still pass

Keep three kinds of evidence separate. Frozen examples protect player behavior. Current publisher evidence establishes what legitimately changed. A real previous writer and current reader establish what can be reused or must be recomputed. Reject a mismatched environment before drawing a product conclusion.

For Phase 1 use independently prepared, disposable good and bad outputs. Test what the promotion decision does when presented with them. The broken pipeline need not produce its own correct examples before it can be repaired. Freeze the tests before replaying December 24–27, a withheld publication, two independent updates and a no-op. Preserve useful changes without replacing expected snapshots or adding accepted hashes. Require faulty inputs to stop at the intended assertion. Recover after lost acknowledgments without publishing twice. Test first with disposable services. Keep a different unseen publication sealed for [tasks 19–21](todo.md#updates). Those tasks must run the real intake, merge, generation and recovery code. A correct decision on supplied inputs cannot count as a working pipeline. Keep actual unattended acceptance pending until the first authorized real changed cycle.

## Exit decision

Phase 1 passes only when an independent reviewer can reproduce all of the following on the same trusted policy revision.

- All current IDs and their retained conditions have executable decisions, a present owner, required observations, controls and applicable review criteria. Require exact equality of the discovered active ID set, indexed requirements and generated scorecard rows, without duplicates. Reconcile every earlier finding separately, retaining failures.
- The [confirmed historical failures](regressions.md#why-the-old-package-would-fail) reach their specified assertions on the affected packages and are rejected. Matching controls pass and reintroducing a fault fails again. For separately identified symptoms with insufficient historical inputs, require independently reviewed positive and negative controls. Keep the original report unverified. Never downgrade a confirmed case after a failed replay. Require the [additional independent challenges](challenges.md) in the same decision.
- Removing a check, bypassing the reviewer, lowering a threshold, using stale evidence or omitting an affected scope prevents advancement. A clean control, a partial repair and a legitimate unrelated update can proceed. Reintroducing the repaired failure must stop the next advance even if another case improves. A no-op has no publication effect.
- The actual promotion decisions deny the bad examples with zero unwanted writes. Independent evidence shows the protected destinations require those decisions across every writer. If settings changes need separate authorization, the affected path remains unproven until that happens.
- The [G7 feedback exercises](feedback.md#phase-1-proof) show both a planning correction and a discovery after a prior pass. A missed dependency, unapproved reversal, ignored finding or incomplete required retrospective stops the affected decision. A legitimate routine correction proceeds. Recheck any G1–G6 result affected by the exercise.
- Record independent sign-off against the exact evidence with all remaining product failures visible. The verifier can pass while the addon still fails. Subsequent work targets those failures. No later task can begin unless the player has authorized its scope.

**Enforcement remains proposed and untested.** This document records no new test results, branch protections or authorization.
