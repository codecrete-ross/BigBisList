# Measure fresh badge comparisons separately from cached first draws

Accepted on 2026-11-27 in [Big BiS List Planning](thread://01a21513-ef71-7f83-b0ea-8528a6656dc2?hostId=local).

The approved badge plan required new, readable comparisons to appear by the next frame and within 50 ms. The player asked the implementation chat to establish a realistic budget from measurements. The planning chat withdrew that deadline for fresh comparisons and kept first-draw publication for validated saved decisions.

In the original chest-swap replay, 16.84 ms of measured addon work was spread over 22 frames. The implementation compared several scheduler allowances and selected 1.5 ms for visible badge work outside combat. Keep the elapsed wait for correct badges and the addon work spent per frame as separate measurements. Client acceptance still depends on player observations. The timing study is recorded in `docs/internal/forever-badge-timing.md` at commit `f0f8c8f7`. [Approved badge plan](../approved-plans/08-item-badges.md)
