# Stop the Forever Gear Guide from restarting during preparation

## Reproduced behavior

In an offline replay of your installed build, two unrelated item-stat updates each dropped the Guide from **11 of 14 slots complete back to 1 of 14**. The Head slot was scored three times. An existing local candidate completed all 14 slots in the same request and scored Head once. The replay confirms a restart bug that matches what you saw. The exact trigger in your live session remains unverified.

## Implementation

- Build on the candidate’s slot-level refresh. Keep one Guide request and elapsed timer while item and quest facts arrive. Ignore duplicate or unrelated updates. Recheck only affected slots and linked weapon slots, retain finished groups, and reject results calculated with outdated facts. Preserve the visible Guide and hover position while a repair runs.
- Apply the same rule during and after saved-result restoration. If a saved view becomes invalid before publication, continue with one replacement pass in the same request. If a deferred item check disagrees after restoration, recheck the affected slots. Coalesce broader changes, such as a new spec or equipped setup, into one replacement for the latest confirmed inputs.
- Save the finished view atomically with its refreshed dependencies. A Guide that completes after a slot repair should restore on the next reload. Unfinished or superseded work leaves the previous complete record available.

## Verification and delivery

- Reproduce the 11-to-1 reset against the installed baseline, then verify that the candidate reaches completion without rescoring untouched slots or resetting the timer. Cover duplicate callbacks, a quest update during scoring, saved-view validation and first paint, a delayed exact-item mismatch, and an equipped change that warrants a full refresh.
- Save a repaired Guide, start a fresh Lua 5.1 process, and verify that a matching reload restores it with zero candidate scans and scoring calls. Report first viewport and completion times at 60 and 20 FPS, and verify that background work settles.
- Integrate with the latest `codex/wow-forever` while preserving unrelated workspace edits. Run the focused Forever checks and generated-data verification, commit the fix, and deploy that exact commit to your Forever client. Live reload acceptance stays with you.
