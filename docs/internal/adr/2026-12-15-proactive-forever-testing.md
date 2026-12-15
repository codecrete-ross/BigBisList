# Investigate Forever behavior alongside ongoing coverage

**December 15, 2026.** [Plan 35](../approved-plans/35-continuous-proactive-defect-discovery-and-performance-testing.md) starts alongside [Plan 34](../approved-plans/34-endgame-guide-and-personal-equipment-redesign.md).

## Why

The installed build's simulated Band link could take seconds to show the first addon section while the functional assertion passed. On a stationary hover the old section could be visible immediately while the new inventory revision was still pending. Individual equipment event tests also missed the beginning and end of a native equipment set change. Passing a route does not establish that every intermediate result was correct or timely.

## Decision

Investigate archived measurements first. Keep source, package, fixture, host, workload and clock identities attached to each result. Measure the first useful display, readiness of the personal comparison and actual publication separately. Missing clocks remain unknown. Replay identified problems through the real controls and confirm performance conclusions on matched, uninstrumented packages. Retain a small reproducible regression for each confirmed defect.

Plan 35 owns discovery, reduction and repairs without an active owner. Route overlapping defects to the existing owner and carry their controls into Plan 27c. Keep a single investigation and disposition for each finding. A confirmed departure from approved behavior needs a repair. Changes to scoring rules or gameplay design return to Planning.

## Operation

Preserve the [existing local timing policy](2026-12-09-forever-local-prerelease-timing.md), [ongoing coverage](2026-12-12-ongoing-forever-coverage.md) and [verification resources](2026-12-13-forever-verification.md). Investigation thresholds flag evidence for review. Only the established qualification rules govern delivery. Reserve Mac timing for qualification first. Use at most two additional free standard hosted workers for public inputs. Keep private fixtures, logs and player history on the Mac.

The [handoff queue](../forever-verification.md#resume-dependent-work) notifies the existing Plan 35 owner once when the shared branch contains the new publication and swap replays. Normal recurring analysis belongs to the scripted investigation system with recovery on the existing daily wake. No extra scheduled chat or addon instrumentation is needed.
