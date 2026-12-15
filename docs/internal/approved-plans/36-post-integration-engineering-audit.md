# Plan 36 — Post-integration engineering audit

## 1. Objective and timing

Conduct a fresh, independent audit of the complete Forever codebase using the newly installed engineering skills, specialist agents and automatic model selection.

Begin automatically once `codex/forever-integration` includes the outstanding approved development work through Plans 33, 34A, 34B and 34C, together with the applicable Plan 31, 32 and 35 changes.

- Register a one-time source-based handoff through the existing planning workflow.
- Verify inclusion of the completed changes and freeze the audit against that exact commit.
- Do not wait for Windows availability, installation, gameplay acceptance, exhaustive coverage or ongoing collection activities.
- Continue all independent development while the audit runs.

## 2. Independent engineering review

Use one dedicated audit owner with the new automatic model-selection policy. Delegate distinct, read-only reviews to the available specialists.

| Specialist | Investigation |
|---|---|
| Software Architect | Architecture, dependencies, duplicated responsibilities, state management and maintainability |
| Performance Benchmarker | Frame-time spikes, unnecessary computation, caching, memory consumption and reload performance |
| UX Researcher | Navigation, terminology, visual consistency, confusing workflows and contradictory advice |
| Accessibility Auditor | Readability, contrast, scaling, color dependence, keyboard interaction and information accessibility |

Apply the relevant installed engineering skills, particularly code review, debugging, performance optimization, observability, API design, migration and testing.

Have reviewers form their initial findings independently before comparing them with known defects and historical reports. This will help establish whether the new methodology identifies previously overlooked issues.

## 3. Audit coverage

Review the entire Forever project, prioritizing these areas.

### Runtime and architecture

- Duplicate calculations, competing event handlers and unnecessary background work.
- Cache invalidation, stale results and persistence integrity.
- Initialization order, memory retention and oversized saved variables.
- Obsolete code, abandoned implementation paths and unnecessary complexity.
- Compatibility with the pinned Forever client and supported addons.

### Equipment and recommendation correctness

- Consistency between Guide picks, personal comparisons, My Gear, badges and tooltips.
- Stat caps, set bonuses, unique-equipped restrictions and legal equipment combinations.
- Phase eligibility, provisional equipment and acquisition requirements.
- Conflicting recommendations across specs, purposes and equipment states.
- Correct handling of equipped items and multiple owned copies.

### User experience

- Every tab, filter, search path, inspector and connected workflow.
- Missing or misleading feedback during preparation and unavailable states.
- Inconsistent labels, layouts, controls and information hierarchy.
- Features that technically work but require unnecessary interaction or are difficult to understand.

### Data and development infrastructure

- Collector completeness, evidence provenance and automatic integration safeguards.
- Generated-data consistency and outdated assumptions.
- CI efficiency, redundant tests and avoidable verification delays.
- Tests that pass while overlooking incorrect player-visible behavior.
- Repository instructions and automation compatibility with the new centralized development settings.

## 4. Verification strategy

Keep this a focused audit, targeting approximately 30–60 minutes of active investigation.

- Reuse existing Plan 27c and Plan 35 evidence.
- Run targeted simulations against suspicious paths and interactions.
- Challenge existing assertions with deliberate faults where useful.
- Check first-visible results independently from eventual settlement.
- Compare cold, warm, invalidated and restored states.
- Verify suspected performance issues with measured evidence.
- Avoid another exhaustive FullData cycle solely for the audit.

Distinguish confirmed defects, probable defects, architectural risks, usability concerns and unsupported hypotheses.

## 5. Findings and follow-up

Deliver one consolidated report containing:

- Findings prioritized by severity and player impact.
- Relevant code locations and reproduction steps.
- Supporting measurements and evidence.
- Recommended corrections and estimated implementation effort.
- Existing test coverage and why the issue escaped detection.
- Identification of which new skill or specialist uncovered each finding.

Explicitly distinguish newly discovered problems from known issues already awaiting correction.

Recommend a prioritized remediation plan after the review. Route defects already covered by approved plans to their existing owners. Reserve new behavioral changes, architectural redesigns and additional features for separate approval.

The audit itself remains read-only with respect to addon behavior. It introduces no installation or public release gate.

## 6. Completion criteria

The audit is complete when all four specialist perspectives have been reconciled, high-impact findings have been investigated, duplicate findings have been consolidated and the report identifies what the new development setup contributed beyond our existing verification processes.

Preserve the report as a baseline for evaluating future engineering improvements.
