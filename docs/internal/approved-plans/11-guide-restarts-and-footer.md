# Fix the Forever Guide restarts and stabilize the footer

## What’s happening

The 71139 replay reproduced the reset three times. A late native item observation at 12/15 slots replaced the active request and sent progress back to 0/15. A separate replay reproduced the same reset through the item-stat callback, even though it had identified the affected slot. The fix needs to preserve completed work as well as improve the text.

## Footer

Use one line with fixed positions, starting with the stable information and ending with the fastest-changing detail.

`Updating Guide · Slots 11/14 · 18s elapsed · ~4s left · Legs 53/180`

- Reserve space for the slot count, elapsed time, and ETA so changes in digit count or the appearance of an estimate leave the other fields in place. At narrow widths, drop the active-slot detail first, then the ETA.
- Keep one elapsed clock for the update. Keep the slot count visible through the final paint, with `Rechecking 2 slots` or `Showing results` at the end as appropriate. Routine inventory checks leave the active Guide status in place.
- Keep the existing Undo and failure messages. Stop the footer timer when the window closes or the work settles.

## Guide refreshes

- Keep one active request for the current Guide selection and gear snapshot. Late item observations, stat callbacks, and quest updates mark affected slots within that request. Explicit changes to filters, spec, level, or the comparison loadout can start a new request.
- Finish the first pass and reuse unaffected results. A slot that hasn’t started uses the latest facts when it begins. A slot whose inputs change during or after scoring goes into a deduplicated recheck queue. Keep the previous usable page visible and suppress stale equip advice for affected slots until they’re revalidated.
- Route successful, duplicate, and exhausted stat callbacks through the same change check. A candidate-only change rechecks its slot group, including linked weapon slots where applicable. A changed owned item that can affect the full loadout rechecks all dependent groups within the same update. Preserve the existing bounded retries and exact-ownership checks before publication.

## Verification and rollout

- Replay late observations and callbacks at 11/14 and 12/15. Verify that completed work survives, unrelated items leave the Guide undisturbed, affected slots are corrected, and the Guide settles. Also cover an actual gear change so obsolete advice stays suppressed.
- Check footer alignment across digit changes, the switch from seconds to minutes, ETA appearance, and minimum window width. Verify that closing the window stops the ticker and a stationary hover keeps its position.
- Run the Lua 5.1 regressions and a timed 71139 replay. Rebuild any affected Forever payloads, install the local prerelease through the existing deployment script, and verify the installed files. Live acceptance stays pending until you check it in Forever.
