# Plan 35 — Continuous proactive defect discovery and performance testing

## 1. Objective and implementation priority

**Begin immediately upon approval, alongside Plan 34A.** Establish a permanent system that actively searches for addon defects, performance problems and inconsistent player-facing behavior before the player encounters them.

The existing infrastructure already provides extensive simulated gameplay, executable coverage, timing measurements and regression controls. Extend it to investigate suspicious results, discover previously untested interactions and automatically produce reproducible defect reports.

### Implementation schedule

| Milestone | When | Objective |
|---|---|---|
| **35A — Historical investigation** | Immediately | Discover issues already recorded in existing evidence |
| **35B — Automated defect detection** | Alongside 34A | Detect incorrect behavior, unnecessary work and responsiveness problems |
| **35C — Exploratory simulation** | Alongside 34B | Generate and investigate previously untested gameplay sequences |
| **35D — Continuous operation** | Before 34C completes, where feasible | Automatically investigate subsequent development changes |
| **Ongoing** | Every eligible update | Prevent regressions and discover additional defects |

Preserve Plan 33's frozen qualification and installation. Supply findings to Plan 34 at its next safe checkpoint without delaying its immediate repairs.

Plan 35 remains independent of the installation queue. Its investigation infrastructure does not require an addon installation.

## 2. Investigate existing evidence

Build a scripted analyzer for historical and ongoing verification results.

Begin with the installed `b72d3622` package, the preceding `6500562e` installation, the combined Plan 33 candidate and subsequent Plan 34 revisions. Extend the investigation to earlier compatible evidence where useful.

Examine successful tests, failed tests, numerical diagnostics, interrupted runs and raw measurements independently.

### Initial investigation targets

The existing installed-package evidence already contains the following measurements.

| Scenario | Recorded delay |
|---|---:|
| Native first Band tooltip after invalidation, 20 FPS | 2,450 ms |
| Cached Baganator equivalent | 4,200 ms |
| Native stationary tooltip update after equipment change | 2,400 ms |
| Baganator equivalent | 2,800 ms |

The associated functional assertions passed. Determine which delays represent genuine processing requirements, artificial waiting, unnecessary calculations or incomplete measurement.

Investigate systematically for:

- Completed comparisons waiting for publication.
- Expensive operations hidden inside otherwise successful tests.
- Repeated calculations, inventory scans and invalidations.
- Abnormally high memory consumption or garbage collection.
- Work accumulating across repeated interactions.
- Performance scaling with frame rate, inventory size or saved-history size.
- Tests that verify eventual completion without checking responsiveness.
- Measurements that indicate success before the player can actually see the result.
- Previously recorded failures that have never received a verified disposition.

Preserve historical evidence unchanged. Record missing, incompatible and incomplete measurements explicitly.

## 3. Trace actual player interactions

Extend the existing replay and profiling infrastructure to follow each player action through its complete execution path.

Measure independently:

| Stage | Information to capture |
|---|---|
| Player input | Click, hover, equipment change or game event |
| Event processing | Handler calls, repeated notifications and invalidations |
| Preparation | Inventory reads, data requests and dependency checks |
| Scheduling | Queue duration, priority, interruptions and cancellations |
| Calculation | Comparisons, scores, explanations and duplicate work |
| Presentation | First useful information, current personal verdict and completed display |
| Persistence | Saved writes, restored results and invalidated records |
| Settlement | Remaining jobs, recurring callbacks and idle resource use |

Reuse Plan 34A's revised publication measurements. Bind observations to the exact item, variant, equipment revision, spec, purpose and visible control. Identical text from an earlier equipment state cannot establish that a new calculation has been published.

For each suspicious interaction, produce a breakdown identifying where time and work were spent.

Keep diagnostic instrumentation separate from ordinary runtime timing. Confirm performance findings using matched, uninstrumented packages.

### Static code-path investigation

Automatically inventory and review:

- Registered events and their downstream consumers.
- Operations capable of invalidating comparison or presentation caches.
- Initialization, background preparation and deferred callbacks.
- Synchronous catalog, inventory and saved-data traversal.
- Repeated derivation of identical information across modules.
- Event handlers without corresponding simulated coverage.
- Code paths that repeatedly schedule themselves or retain obsolete work.
- Missing cancellation, failure recovery and stale-result protections.

Compare this inventory with actual client event sequences and replay coverage. Generate prioritized investigation candidates for discrepancies.

## 4. Expand simulated gameplay

Build on the existing pinned Blizzard UI fixtures, native bag implementations, Baganator/Syndicator integrations and packaged runtime tests.

### Scenario coverage

| Area | Required investigation |
|---|---|
| Equipment | Individual changes, complete gear sets, interrupted swaps, repeated swaps and partial failures |
| Tooltips | Rapid hovering, stationary updates, clicked links, Alt details, simultaneous tooltips and recycled controls |
| Bags and banks | Opening, sorting, moving equipment, stacking, bank synchronization and changed ownership |
| External items | Vendors, Buyback, Auction House, mail, trade, professions, inspection, quests and rewards |
| Gear browser | Filtering, searching, sorting, switching tabs, scrolling and returning to remembered views |
| Comparisons | Reference changes, ownership changes, exact variants, duplicate equipment and purpose changes |
| Character state | Leveling, talents, specialization, equipment effects, temporary bonuses and stat caps |
| Endgame progression | Pre-Raid and raid transitions, provisional equipment, tier bonuses and phase restrictions |
| Enhancements | Equipment changes, enchant alternatives, consumable counts, active effects and expiration |
| Persistence | Reloads, relogs, interrupted writes, partial preparation, damaged records and large saved histories |
| Lifecycle | Login, zoning, combat transitions, restricted APIs, missing data and delayed events |

### Exploratory testing

Introduce three complementary simulation methods.

**Directed sequence generation**

Generate valid combinations of actions from the existing UI transition models. Exercise longer sequences that cross feature boundaries, including actions performed before previous work settles.

**Randomized gameplay simulation**

Generate reproducible gameplay sessions using recorded random seeds. Vary action order, event timing, inventory contents, network-data availability, combat restrictions and frame rates.

Reduce a failing session automatically to the shortest reproducible sequence that retains the defect.

**Adversarial event simulation**

Exercise duplicate, delayed, missing and reordered notifications where permitted by the client's behavior. Include buttons changing identity during pending requests, interrupted calculations and obsolete callbacks arriving after newer results.

Distinguish realistic client sequences from deliberately synthetic resilience tests.

Run representative scenarios at 20, 60 and 144 FPS. Include cold, cached, partially prepared and invalidated states.

Use exhaustive combinations for narrowly bounded correctness problems and risk-weighted exploration for larger combinations. Track unexplored states honestly.

## 5. Independent correctness and performance checks

### Player-facing correctness

Verify actual rendered information independently of the function that produced it.

Require consistency among compact tooltips, expanded tooltips, badges, Guide rows, My Gear, Details, Compare and Wishlist whenever they describe the same item and context.

Independently verify:

- Equipped items and physical ownership.
- Best-owned equipment and legal replacements.
- Set bonus gains, retention and losses.
- Stat caps and conditional recommendations.
- Duplicate rings, trinkets, unique-equipped restrictions and exact variants.
- Published recommendations versus personal assessments.
- Pending, unavailable and genuinely unknown results.
- Phase eligibility and provisional information.

Build independent reference calculations for bounded equipment combinations using reviewed scoring rules and known fixtures. Detect cases where the production comparison engine consistently returns the wrong answer across every display.

### Responsiveness and resource use

Preserve existing Plan 27a, 27b and 34 acceptance requirements.

Add automatic investigation triggers for:

- Valid saved advice missing its first eligible draw.
- Completed advice delayed beyond its next eligible publication.
- More than one final inventory reconciliation for a completed native gear-set swap.
- Repeated scoring for unchanged, validated inputs.
- Passive guide browsing initiating personal calculations.
- Work continuing after the relevant interface closes.
- Recurring work during ten settled minutes.
- Missing, disappearing or stale information on visible controls.
- First useful information taking more than 500 ms.
- Personal information taking more than one second.
- Individual addon callbacks exceeding 10 ms.
- Repeatable matched interaction regressions exceeding both 20% and 50 ms.

The new numerical thresholds trigger investigation. They do not independently change the existing installation or public release criteria.

Measure median, 95th percentile, 99th percentile and worst observed values where sample counts support them. Preserve individual outliers. Use at least three alternating matched runs per package before attributing a timing regression.

### Long-session testing

Simulate extended gameplay with repeated equipment changes, item browsing, looting, trading, inventory updates and interface use.

Include one-hour routine sessions and accelerated eight-hour stress sessions. Measure memory growth, retained references, queue growth, cache effectiveness, saved-data expansion and performance degradation.

Compare equivalent populated workloads, including the existing 150,310-record and 300,620-record storage fixtures.

## 6. Defect investigation and remediation

Create a durable defect register shared by the implementation owners.

Every finding records its affected build, package digest, scenario, reproduction steps, expected behavior, observed behavior, source locations, measurements and supporting artifacts.

Classify findings as follows.

| Priority | Treatment |
|---|---|
| Critical | Data loss, client-breaking errors, severe stalls or materially incorrect equipment decisions. Notify the responsible owner immediately. |
| High | Reproducible incorrect or missing advice, misleading badges, significant interaction delays and recurring expensive work. Prioritize the next eligible repair. |
| Medium | Smaller performance regressions, inefficient processing and recoverable presentation defects. Batch with related work. |
| Investigation | Suspicious measurements, incomplete evidence and unconfirmed causes. Reproduce before assigning severity. |

Automatically deduplicate related findings across releases and preserve their history.

For each confirmed defect:

1. Establish a minimal reproduction against the affected package.
2. Identify its underlying cause and other affected features.
3. Add a permanent regression test that fails on the defective implementation.
4. Correct the defect within the existing approved behavior.
5. Verify the correction and adjacent interactions.
6. Confirm integration and subsequent delivery separately.

Route defects touching active work directly to the existing implementation owner. The Plan 35 owner handles independent, unassigned defects. Coordinate changes to shared modules before editing them.

Changes requiring new scoring policy, gameplay design decisions or unsupported assumptions return to Planning for review.

## 7. Continuous operation and CI

Use the existing Plan 27d verification infrastructure and free standard public GitHub runners.

| Trigger | Work |
|---|---|
| Completed qualification | Automatically analyze available measurements, including successful runs |
| Relevant integration-branch change | Run targeted simulations for changed code and dependent features |
| Daily | Resume interrupted investigations, revisit unresolved findings and run rotating exploratory scenarios |
| Weekly | Run extended stress tests, broader randomized exploration and historical performance comparisons |
| Confirmed defect | Add the permanent regression to the appropriate ongoing verification suite |

Use the existing daily automation wake for recovery and reporting. Keep investigation independent of collector success.

Start with up to two additional standard hosted workers. Keep the project's existing concurrency and spending limits intact. Defer exploratory work when qualification needs capacity.

Protect the Mac timing reservation. Run private host fixtures, player captures and controlled measurements locally outside iCloud-managed storage.

Use deterministic scripts for collection, comparison, simulation, reduction, prioritization and reporting. Invoke implementation models only for actionable findings, ambiguous evidence and required engineering work.

Reuse validated checkpoints for identical inputs. Retain reproductions, significant measurements and unresolved evidence. Compact successful routine results and remove obsolete duplicate artifacts under the established cleanup policy.

Do not introduce continuous diagnostic overhead into the installed addon. Any future optional in-client diagnostics require bounded storage and explicit activation.

## 8. Verification and delivery

Before declaring the investigation system operational, demonstrate that it independently detects the following historical problems.

- Repeated inventory rebuilds during native equipment switching.
- Completed tooltip advice delayed before publication.
- The Soulforge and Spike Crested Bracers presentation conflict.
- A stale or missing badge after an item changes.
- An obsolete comparison appearing after an inventory change.
- Repeated calculations following an unchanged reload.
- Incorrect publication timing caused by identical text from different equipment revisions.
- Unnecessary background work during passive guide browsing.

Inject additional faults for duplicate processing, missing cancellation, cache invalidation, incorrect comparison references and recurring idle work. Each must fail the intended detector.

Demonstrate recovery from interrupted simulations, stale evidence, concurrent development changes and previously reported duplicate findings.

Report:

- Confirmed defects and their severity.
- Historical issues recovered from existing evidence.
- Newly discovered failures.
- Corrected and outstanding regressions.
- Performance changes against the installed predecessor.
- Remaining untested interactions and measurement limitations.

Notify the player only about meaningful findings, implemented corrections, significant blockers and delivery milestones.

### Implementation handoff

On approval, archive this plan verbatim and assign exactly one GPT‑6.3 Astra Medium implementation chat.

Begin immediately from the latest verified `codex/forever-integration` revision in an isolated worktree. Coordinate with the Plan 27c coverage owner and Plan 34 implementation owner. Consolidate completed changes into the shared development branch at safe checkpoints.

**The first priority is investigating existing evidence while Plan 34A is still addressing the reported performance problems.** This offers the fastest opportunity to discover related issues without adding another lengthy qualification cycle.

Outstanding exploratory testing must never delay installation or subsequent plans. Confirmed functional defects retain their existing qualification requirements. Runtime repairs follow the established local and hosted FullData, Windows rollback and ordinary-player installation procedures.

Anniversary remains paused. Public release requirements remain unchanged. Final in-game acceptance remains with the player.
