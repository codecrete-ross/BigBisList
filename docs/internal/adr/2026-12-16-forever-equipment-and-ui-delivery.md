# Deliver the Equipment Manager repair independently of the UI cleanup

**December 16, 2026.** The player approved [Plan 37](../approved-plans/37-forever-ui-polish-interaction-consistency-and-usability.md) and prioritized a small standalone repair while UI work continues.

## Reason

The player reports lag and missed double-clicks in Blizzard's Equipment Manager with Big BiS List enabled. A selection replay found repeated equipment reads before the swap begins. Existing swap tests start later. The player still needs to confirm double-click reliability in game.

## Decision

One owner runs 37H and the broader UI review in parallel. Keep native selection and activation intact. Test the complete pre-swap sequence and preserve Plan 34A's final reconciliation. Give 37H the first installation slot as soon as it qualifies. Keep 37A–E moving and incorporate the verified repair into the cumulative UI candidate.

Qualify each exact build locally and on hosted runners. For each installation, check the current client and predecessor, rehearse rollback and verify the installed files as the ordinary player. Use one installer at a time. Apply the [independent development policy](2026-12-15-independent-forever-development.md) when Windows is unavailable.

Section 8 preserves earlier owners' work, including Plan 36 referrals and ongoing Plans 27c and 35. The urgent repair does not depend on the larger UI changes, exhaustive coverage or the collector. Public release remains separate.
