# Publish ready item badges on the first eligible bag draw

Accepted on November 29, 2026 in [Big BiS List Planning](thread://01a21513-ef71-7f83-b0ea-8528a6656dc2?hostId=local) for the [bag badge reload fix](../approved-plans/14-bag-badge-reload.md). This follows the [item badge plan](../approved-plans/08-item-badges.md), the [visible-work timing decision](2026-11-27-badge-timing.md), and the [spec glyph tint decision](2026-11-29-stat-weight-evidence-and-badge-tint.md).

The level-60 replay produced ready Retribution advice for Blackveil Cape while the bag stayed blank. With 0.6 ms of earlier addon work per frame, the default 0.5 ms scheduler gate denied visible badge work a turn for ten simulated seconds. A separate comparison of both artwork styles produced the same initial and settled glyphs across 63 reconstructed buttons. The earlier single-cape replay advanced 480 frames before its first visibility assertion.

Use a shared, validated equip decision for each exact copy and gear setup. The first producer with sufficient evidence publishes the decision to the bound buttons. Protect current inventory decisions from eviction by Guide comparisons. Grant visible jobs and their required ownership work an allowance at dispatcher admission. A ready saved decision paints directly during the host callback.

Use Baganator’s three callback outcomes for a ready glyph, a resolved empty corner, and a pending decision. The base glyph carries the existing translucent tint. Acceptance starts at the host’s first eligible draw and includes the final earned badge. Fresh verdicts publish under continuous load. The reported client reload still requires an observation from the player.
