# December 7, 2026 — Complete newly visible Forever rows

Plan 26 supersedes Plan 23's zero-item-query constraint for settled display
filters. A filter publishes prepared rows on the interaction path. Visible
item artwork and quality use already validated presentation facts where
available. A visible row may subscribe to a single shared request for missing
presentation facts after the first draw. Filtering and scrolling keep the
prepared results and valid comparisons. This also applies to saved views.

The request belongs to the item presentation coordinator. Success updates
only frames with the matching binding token. A failed or expired request
retains the item name and known facts, leaves a placeholder where needed, and
settles without periodic work. A later successful native event may recover
it. Completed comparison and badge keys continue to depend on their scoring
inputs. An artwork-only completion keeps those producers idle.

Plan 25 `ebd0630b` reproduced the Plan 23 gap. The first shoulder viewport had
zero out of six correct illustrations after the slot change, despite available
fixture metadata. The earlier replay accepted the frame because it counted
item queries and rechecked the prepared request alone. The replacement replay
reads the actual texture and item-name color on the bound row, exercises late
and failed readiness, and checks the retained request after scrolling.
[Plan 23 approved constraint](../approved-plans/23-forever-audit-tooltips-and-unified-bis-list.md) · [Plan 26 approval](../approved-plans/26-forever-development-process-and-stability.md) · [Visible-row replay](../../../tests/replay_forever_visible_rows.lua)
