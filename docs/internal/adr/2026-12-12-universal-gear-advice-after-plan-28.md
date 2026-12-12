# Share Forever item advice across equipment displays after Plan 28

Approved December 12, 2026 for [Plan 29](../approved-plans/29-forever-universal-item-comparisons-and-gear-badges.md). The player wants to see how equipment compares wherever it appears. At Pix Xizzix the player saw neither badges nor personal advice. The [offline replay](../../../.migration/staging/forever-integration/merchant-sources-71346/report.json) showed how a tooltip can recover from late item information while the corresponding badge stays absent. The live trigger is still unknown.

Use one comparison for the same exact item, ownership context, quantity, character and scoring inputs. A newly offered copy can change the best legal pair even when the player already owns an identical ring. A merchant item ID can identify a pending request while the exact variant remains unresolved. Keep purchase restrictions separate from the comparison and preserve existing badge criteria.

The [Plan 28 guide views](../approved-plans/28-forever-stat-priorities-slot-picks-and-dungeon-targets.md) must still browse without requesting personal comparisons. To verify that behavior against the installed predecessor, assign the Plan 29 owner at approval and begin implementation from the verified Plan 28 installation. Pass the exact commit and ordinary-player receipt to the same owner at handoff and integrate verified changes into [the shared branch](2026-12-10-consolidate-forever-development.md).

Send new paths and regression cases to the [ongoing coverage effort](2026-12-12-ongoing-forever-coverage.md). A missing required functional check or an observed regression needs resolution. Exhaustive coverage can continue during local deployment and subsequent work.
