# Keep separate budgets for saved Forever views and personal advice

Plan 24 superseded these storage limits on December 2, 2026. [Current retention policy](2026-12-02-retain-valid-forever-comparisons.md)

Confirmed by the project owner in the November 26, 2026 approval of [first-hover advice](../approved-plans/10-first-hover-advice.md).

The [original persistence plan](../approved-plans/01-cache-and-tooltips.md) specified a combined 4 MiB per-character budget. Startup warmup expanded to seven requests across both modes. Commit `87a6ef16` allocated 12 MiB for saved views alongside 4 MiB for personal advice and comparisons. The later approval explicitly retained both limits.

Track saved views and reusable comparisons against their respective budgets. Treat the combined 4 MiB figure in the original archive as superseded. The first-hover implementation reported retaining 76 owned-item models within the advice budget. [Runtime cache limits](../../../ForeverGuide.lua) · [Implementation report](thread://01a21700-b8e5-7751-84aa-599645568d17?hostId=local)
