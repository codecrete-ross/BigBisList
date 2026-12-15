# Start approved Forever work independently of installation

**December 15, 2026.** The player directed

> I don’t want you waiting on installation and verification anymore. Plans should execute as soon as possible regardless of the gaming machine being reachable.

## Reason

The corrected Plan 33 source was available while the PC was offline. Waiting for
an installation receipt held up Plan 34 qualification. A Windows rehearsal also
failed during a collector run with unchanged equipment facts. Neither activity
needed an installed addon.

## Decision

This replaces earlier scheduling prerequisites for current and future Forever
plans, including the [prior handoff policy](2026-12-14-forever-handoffs.md).
Keep approved plan texts intact. Existing owners start all eligible work now.
Use the shared development tree, pinned client references and reproducible
offline fixtures. Mark missing live observations pending. Where a task needs
one specific output, hold just that task. Advance other work while tests,
reviews and installations are pending. Preserve frozen checkouts and results.

Use [source qualification](../forever-verification.md#mac-and-windows)
for development. Keep actual functional checks for shipped changes and fix
failures. The scheduled collector can integrate checked changes independently
of Windows. Keep raw provider receipts private when only collection evidence
changes. Maintain the free-runner limits and isolate Mac timing measurements.

Plan 34A can qualify against Plan 33 source. Continue 34B and 34C independently.
Plans 27c and 35 continue analysis, and Plans 30–33 can continue their remaining
offline work. Later live notices refresh the comparison baseline only.

## Delivery

Queue the newest compatible qualified build containing the pending changes.
One owner at a time handles [Windows delivery](../forever-client-installation.md).
Skip superseded packages and preserve rollback from what is actually installed.
Check the current client build, live tree, exact package and qualification evidence
before replacement. Require isolated rehearsal, rollback and an independent
ordinary-player readback. Only the player accepts gameplay. Public release
and automatic publication requirements remain unchanged.
