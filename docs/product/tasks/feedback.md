# G7 · Turn discoveries into verified changes

[Development plan](plan.md) · [Phase 1 checklist](todo.md#phase-1) · [F46](../requirements.md#f46) · [Review record](../review.md#a-reusable-review-record)

**Required in the revised plan. Implementation is paused.** Use this process while planning and at every later handoff, change, review and completion decision. Phase 1 must prove the process can stop an inconsistent change. Passing G7 once never exempts later work.

## First discrepancy

On December 28 the requirements Page at sequence 2 and [the repository at 7c2b884e](https://github.com/codecrete-ross/BigBisList/blob/7c2b884e7592862ae02e2515d678d8e5b8a364e3/docs/product/requirements.md) differed in the checks for F01, F09, F14, F21, F29, F30, F38 and F49. F21 in particular omitted the full distinction between held results, failed lookups and interrupted evaluations. A reviewer could credit a visit as a completed decision. Preserve those revisions as the negative example. Do not assume every wording difference changed meaning.

**Decision.** Planning maintains one repository specification at a named commit. A planning view either points to the exact rule and check or reproduces them from that commit. Mark historical observations separately. Bind the product, checklist, review, implementation brief, owner acknowledgment and verification record to the same revision. Recheck against the current decision record before reuse. If the repository version changes, regenerate affected copies or mark them stale before relying on them. Update links and independently inspect the rendered result. The candidate cannot update its own authority.

**Disposition.** Resolve the planning discrepancy by comparing every current rule and check to its Page reference, reopening affected reviews, checking dependent tasks and retaining the old comparison. Planning owns the document check now. The independent Phase 1 reviewer must later reject the eight stale versions, a renamed block that drops one clause, and a candidate citing the right commit but carrying the shorter F21 text. Admit a faithful revision and preserve independently unaffected evidence. Include one new discovery after acceptance, without a code change. Require invalidation before the next action. The enforcement exercise remains unrun.

## Second review of the proposed rules

Six fresh reviewers examined [the first revision](https://github.com/codecrete-ross/BigBisList/tree/23db8c271bfe65f2e3618512bd0121688ad19d2c/docs/product). The examples below reopened decisions before implementation. Preserve that version as a counterexample. A document correction closes only the wording issue. The named owner must still supply the paired evidence in [Phase 1](challenges.md) and the actual workflow later.

| Why the previous check could pass | Decision reopened and next proof |
| --- | --- |
| The sign of a worse offer disappeared when declining was allowed. A consumed chest could still earn a set bonus. Two valid alternate sets could disagree. | Comparison owner · F03, F17, F26, F50, F52–F53. Require the signed forced swap, net inventory and ordered references in G2. Use guaranteed rewards as the choice baseline, separate from the whole quest. |
| A passive list could start a new job. A loss in one purpose could hide an unfinished gain in another. Binding could move the deadline. | Runtime owner · F21, F38–F40, F55. Separate external events, passive gear reads, active enchant assessment, partial results, first-frame advice and the 100 ms list. Allow the minimum retention repair in 05. |
| One keyboard route, a mouse-only secondary action or a single Equip click could stand in for the whole experience. | Interaction owner · F32–F34, F45, F54, F56. Cover each command and gesture, stale price changes, the crowded minimum size, blind ring and dungeon tasks and each native manager action in G4 and 22–23. |
| The first handoff depended on an index still to be built. One exit sentence still fixed the scorecard to 49. A timing exception could shed restrictions on a new base. | Planning and verification · F46, F48. Use a reviewed written inventory before G1. Require exact active membership, independent mapping and inherited restrictions through G6 and G7. |
| Old pilot instructions, an unrelated scheduled success or newer evidence could bypass the release decision. A wrong public ZIP could also prevent its own correction. | Release owner · F41–F45. Retire competing instructions, require the actual updater before first release, reconcile retry lineage and supersession, then demonstrate safe terminal recovery in G3, G5 and 19–24. |

## When something changes

Whoever spots a gap records it and follows up until a named owner accepts it. Include player feedback, discoveries during planning, source or client changes, unexpected measurements, test failures and usability findings. Preserve the report even if it cannot yet be reproduced. Keep private captures, character data and exact logs out of public records.

Use the affected task's [review record](../review.md#a-reusable-review-record), or the planning brief before a task exists. Give the finding a stable reference and link later decisions back to it. Reuse the original entry for duplicates. A chat message alone cannot close a finding.

Record the player decision at risk, what was expected, what was observed, the version and evidence, uncertainty, affected requirements, owner, disposition and next check. While open, include the next review point. At closure, link the decision, changed material, checks and independent review. Keep a reason and supporting evidence for any decision to make no change.

## Decide who can act

| Finding | Response within the authorized scope |
| --- | --- |
| The addon violates a sound rule | Reopen the affected outcome. Preserve the failing example and correct the implementation when authorized. |
| A document is stale | Correct it against the controlling decision. Check other active descriptions of the same behavior. |
| A rule is ambiguous | Add examples and counterexamples when the existing decision resolves it. If reasonable interpretations change what a player should do, send the choice to Planning. |
| A use case is missing | Extend the applicable requirement and checks or propose a new stable ID. Record the gap before adding scope. |
| The current rule produces a poor experience | Show the failed player task, compare alternatives and identify the capability each preserves or loses. Reconsider the rule with Planning. |
| A technical limit challenges a requirement | Record the workload, measured limit and alternatives tried. Keep the missed target visible. The limitation alone cannot lower the target. |
| A test protects the wrong behavior | Preserve the old expectation and its history. Independently review its replacement against the controlling decision. Demonstrate that the replacement catches the original loss. |
| A player reports unexpected behavior | Preserve the exact case privately. Separate the report, reproduction, cause and acceptance. Check adjacent tasks. If unresolved, retain the uncertainty, owner and next probe. |

Owners may maintain documentation, technical explanations, examples and regression coverage within existing authority without a new player decision. A normal publisher revision can change evidence without changing a requirement. Substantive changes to expected results, tests, fixtures or enforcement require independent review even when the product promise stays the same.

Planning owns intent. Return material changes in meaning, lost capabilities, weaker acceptance criteria and significant scope additions to Planning for an explicit player decision. Cite an existing explicit decision when it already settles the choice. No owner may approve their own exception. Hold the dependent decision while it is unresolved. Preserve unrelated authorized work and every standing pause.

## Update what depends on the finding

1. **Trace the impact.** Check the product definition and F entries, architecture and technical documentation, controls and interactions, source and scoring rules, examples and tests, active plans, handoffs and open work. For each affected area link its revision or explain why it still applies. A local spelling correction can have one short record.
2. **Keep history.** Update current guidance and dependent checks together. Preserve original approvals and failed observations. Record material reversals, their rationale, affected tasks and the replacement in a decision record. Keep existing IDs stable. Give new requirements their own authority and provenance.
3. **Reopen invalid claims.** Identify the precise assumption that changed. Reopen affected tasks and remove unsupported credit from the current scorecard, even for previously completed work. Keep the old result tied to its original version. A known wrong answer stays failing. Without valid proof mark the claim unverified or partial. Preserve independent evidence that remains applicable.
4. **Propagate the decision.** Update the brief and affected work order. For active authorized owners, send the revision with its changed expectations and verify receipt against the actual references. For paused owners, record the queued revision without contacting or restarting them. Require acknowledgment before that owner resumes dependent work or anyone reuses their affected evidence. An unrelated task can proceed under its own authority.
5. **Verify and close.** Check the original case, its opposite, affected consumers and at least one neighboring use case where relevant. If the neighboring case is sound, record the evidence that bounds the defect. Recheck the first visible answer and final result on the actual candidate. Require independent confirmation of the scope, decision and proof before restoring credit. A documentation correction alone can close a documentation error. It cannot close a product defect.

If new evidence arrives after review, reopen the affected decision before anyone acts on it, even if the addon bytes are unchanged. Confirm the scope independently. Keep any still-valid approvals and record why they still apply. Seek another player decision only when the approved scope or meaning changed or the existing delivery rules require one.

At each checkpoint, reconcile open findings with the proposed decision and the actual changes. Missing dispositions, conflicting active instructions, unsupported carryover, ignored affected work or a missing required review block the affected handoff or completion. A deferral needs a reason, owner, next review and explicit impact. It cannot waive a failed gate. If no rule or guidance changed, record why in the existing review. Avoid empty document edits.

## Learn from defects that escaped review

For each significant defect that passed earlier review, record a short retrospective before closing it. State why it occurred, why the checks missed it, whether the requirement contributed, which other tasks share the cause and what permanent safeguard now detects it. Name the owner and link the failing and passing examples. Keep the gap open if the cause or prevention remains unproven.

## Phase 1 proof

Use isolated cases with the actual proposed verifier. Run them once during a planning handoff and again after a task has already earned credit. Reuse them on later changes to the process. These cases specify expected results. No checks have run. Begin with the [observed discrepancy](#first-discrepancy).

| Challenge | Expected decision |
| --- | --- |
| An old instruction tells a reviewer to hide Enchants in Tier 1 | Block the inconsistent handoff. Apply the existing phase decision, correct active guidance and preserve the historic text. Require a reviewed check for usable preparation before claiming the task works. |
| A previously accepted Protection assessment relied on the active Retribution set without a verified tank reference | Reopen the affected references, both weapon hovers, bag marks, list, equipment, Details, Compare, Wishlist and saved decisions. Reject stale first paint or reuse before the affected owner acknowledges the change. Preserve an independently proven unaffected case. |
| A report invalidates a verified example after approval but before promotion, with no code change | Refuse the stale decision before the write, including on retry. Recheck the affected evidence, keep the earlier record and allow an unrelated valid change. |
| An affected owner is paused | Preserve the queued correction. Block reuse of affected evidence until acknowledged and rechecked. Do not reopen independent decisions or restart the owner. |
| A candidate calls a relaxed deadline a clarification | Reject it. Keep the prior failure visible. Require authority for the change and separate review of any altered expectation. |
| A stale explanation is corrected or an approved source gains a precise drop | Accept a consistent correction without player escalation. Preserve valid unrelated comparisons. Reject a claim that the edit proves an improvement in gameplay. |
| A serious escaped defect is closed after one label changes | Refuse closure with a missing retrospective, stale neighboring instruction or skipped control. Accept the complete evidence and reject a later recurrence. |

The independent reviewer must show the intended rejection and a legitimate path through each case. Repeat with a missing impact link, a stale review and an unrelated valid update. The [Phase 1 decision](enforcement.md#exit-decision) stays open if a bad case advances, a valid correction cannot proceed or evidence is missing.
