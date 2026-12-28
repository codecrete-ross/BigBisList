# Approved-plan index

This is the historical approval register. Read [current status](status.md)
and the [product definition](../../product/README.md) before a handoff.
A pause takes precedence over the procedure below. The
[December 28 proposal](../../product/tasks/plan.md) is not an implementation
approval. On a later authorized handoff, include the affected F numbers
and the current requirements alongside all approved source documents.

The [Mac planning chat](thread://01a22f0d-b3fb-7e13-8eb3-190c2582075f?hostId=local) receives implementation reports. Earlier approvals are in the [Windows planning chat](thread://01a21513-ef71-7f83-b0ea-8528a6656dc2?hostId=local).

## From approval to completion

1. On approval, archive the complete approved plan verbatim in this directory and add its entry below. Preserve the original text when a revision is approved. Give the revision its own archive entry and carry it to the same implementation chat.
2. For each new plan, create exactly one new BigBiSList project chat. Use GPT‑6.3 Astra Medium (`model: "gpt-6.3-astra"`, `thinking: "medium"`) for creation and next-turn handoffs. Include the latest [Plan 27d verification workflow](../adr/2026-12-13-forever-verification.md).
3. Send the full approved text, its constraints and acceptance criteria, the repository path, branch and starting commit SHA, and a link back to this planning chat. Include the user's instruction to send the completion report directly to that link. For Forever work, carry forward the [shared integration branch](../adr/2026-12-10-consolidate-forever-development.md) and [verification handoff](../forever-verification.md). Use [verified prerequisite handoffs](../adr/2026-12-14-forever-handoffs.md). Deliver eligible changes incrementally using each exact qualified package and ordinary-player verification.
4. All implementation phases, follow-up fixes, tests, verification and CI follow-through belong to that same implementation chat. The planning chat does not monitor it.
5. When execution ends, the implementation chat sends its report directly to the originating chat using `send_message_to_thread`. Include what landed, what was verified locally and live, anything incomplete, deferred or blocked and the reasons, plus relevant commits, PRs and evidence. Record pending player acceptance explicitly when applicable. The planning chat carries the report into the [implementation status record](status.md) and subsequent plans.

Use the [complete handoff and visual review procedure](../adr/2026-12-23-complete-plan-handoffs-and-visual-review.md) for each approval and revision. Planning checks the exact text, attachments and returned recipient. The registered owner acknowledges the full brief and reports evidence or gaps for each requirement. Show populated redesigns to the player for approval before installation.

Record material decisions or reversals in an ADR with the date, affected plans, decision and rationale. Link the ADR from the status record so future readers can trace changes from the original approval. [Governance decision](../adr/2026-11-29-implementation-chats.md)

## Archived approvals

Approval dates use Pacific time. The two gear-advice versions share a chat at the user's request.

| Approved | Verbatim plan | Implementation |
| --- | --- | --- |
| 2026-11-25 | [Restore Forever results across sessions and fix the tooltip crash](01-cache-and-tooltips.md) | [Implementation chat](thread://01a215ca-35ec-7051-8e9f-99a87bf0f48c?hostId=local) |
| 2026-11-25 | [Put group gear advice first in the existing UI](02-group-gear-advice.md) | [Implementation chat](thread://01a21619-83bf-71a1-b189-f42fc5ea0127?hostId=local) |
| 2026-11-25 | [Refine Forever gear advice in the existing UI](03-role-advice-revision.md) | [Same role-advice chat](thread://01a21619-83bf-71a1-b189-f42fc5ea0127?hostId=local) |
| 2026-11-25 | [Stop the Forever Gear Guide from restarting during preparation](04-guide-slot-repair.md) | [Implementation chat](thread://01a21663-fe2c-7f50-8765-9eb626c4cbe2?hostId=local) |
| 2026-11-26 | [Warm Forever at login, speed up quest badges, and tighten tank gear](05-login-quest-and-tank-gear.md) | [Implementation chat](thread://01a21700-b8e5-7751-84aa-599645568d17?hostId=local) |
| 2026-11-26 | [Audit every Forever spec and restore slot-first Endgame](06-roster-audit-and-endgame.md) | [Implementation chat](thread://01a21758-36f1-7dc1-af3f-6f6f9249a3d0?hostId=local) |
| 2026-11-26 | [Fix bag badges and restricted tooltips, then rebuild Forever’s gear views](07-bag-badges-tooltips-and-gear-views.md) | [Implementation chat](thread://01a21b91-aba6-7cc1-933e-f7b11dcce2d4?hostId=local) |
| 2026-11-27 | [Make Forever’s item badges ready when the items appear](08-item-badges.md) | [Implementation chat](thread://01a21c64-ab18-7462-a6be-691caa117033?hostId=local) |
| 2026-11-29 | [Make Forever’s lists scroll continuously and its selected controls consistent](12-continuous-scrolling-and-selection.md) | [Implementation chat](thread://01a229aa-e039-7793-939e-9686379bdfe7?hostId=local) |
| 2026-11-29 | [Require reputable sources for Forever stat weights and priorities](13-stat-weight-sources-and-advice.md) | [Implementation chat](thread://01a229f4-ea87-7600-a1e0-013d3c317221?hostId=local) |
| 2026-11-29 | [Fix bag badges that stay blank after reload](14-bag-badge-reload.md) | [Implementation chat](thread://01a22ab1-5174-76d3-bd11-b890295a2885?hostId=local) |
| 2026-11-30 | [Compare personal gear advice against the best item owned for each spec](15-best-owned-personal-advice.md) | [Implementation chat](thread://01a22bb1-1717-7682-a8a1-1ad85d64e1eb?hostId=local) |
| 2026-11-30 | [Restore the badge background and border](16-restore-badge-background-and-border.md) | [Same artwork implementation chat](thread://01a229f4-ea87-7600-a1e0-013d3c317221?hostId=local) |
| 2026-11-30 | [Rebuild Forever’s BiS List around published guides and show when each pick is useful](17-guide-backed-bis-and-situational-advice.md) | [Implementation chat](thread://01a22e39-fa43-7463-9ed4-d4ef65b89ef0?hostId=local) |
| 2026-11-30 | [Use Wowhead as Forever’s guide baseline and test the scorer against real item choices](18-wowhead-build-scoring-and-weekly-winners.md) | [Implementation chat](thread://01a22ebc-5dba-7450-bf11-4e7253161598?hostId=local) |
| 2026-11-30 | [Give each Endgame pick one guide rank and show only the situations that apply to it](19-guide-ranks-and-item-situations.md) | [Same guide implementation chat](thread://01a22e39-fa43-7463-9ed4-d4ef65b89ef0?hostId=local) |
| 2026-12-01 | [Fix school-specific damage scoring across all Forever specs](20-school-specific-damage-scoring.md) | [Plan 18 scoring implementation chat](thread://01a22ebc-5dba-7450-bf11-4e7253161598?hostId=local) |
| 2026-12-01 | [Make Forever quiet when idle, fix search, use legendary orange for top picks, show each BiS item once, and clean up acquisition details](21-forever-idle-search-and-bis-list.md) | [Plan 19 guide implementation chat](thread://01a22e39-fa43-7463-9ed4-d4ef65b89ef0?hostId=local) |
| 2026-12-02 | [Best-owned tooltips, responsive lists, and native search](22-best-owned-tooltips-responsive-lists-and-native-search.md) | [Best-owned comparison implementation chat](thread://01a22bb1-1717-7682-a8a1-1ad85d64e1eb?hostId=local) |
| 2026-12-02 | [Audit the Forever codebase, fix missing tooltips, and unify gear browsing](23-forever-audit-tooltips-and-unified-bis-list.md) | [Implementation chat](thread://01a23884-bf21-7741-a05f-d70a5f36e6ec?hostId=local) |
| 2026-12-02 | [Save completed gear comparisons and fix progress across sessions](24-forever-comparison-persistence-and-session-progress.md) | [Implementation chat](thread://01a23a67-d878-7ec3-971a-b7b86564e3e5?hostId=local) |
| 2026-12-03 | [How much is a unique item effect worth in Forever?](25-forever-unique-gear-effects.md) | [Implementation chat](thread://01a23f57-5aef-7350-ba42-dd9eeb9cbb95?hostId=local) |
| 2026-12-03 | [Review how we develop Forever and stabilize the addon](26-forever-development-process-and-stability.md) | [Implementation chat](thread://01a23f6a-4ff9-7280-bf88-8dc72cfe8c5c?hostId=local) |
| 2026-12-07 | [Stabilize the Forever gear browser and require regression proof before the next install](27-forever-gear-browser-and-regression-coverage.md) | [Implementation chat](thread://01a252a7-b71f-70d1-9308-72f17a3dd734?hostId=local) |
| 2026-12-08 | [Plan 27 amendment — Dynamic frame budgets](27a-forever-dynamic-frame-budgets.md) | [Same Plan 27 implementation chat](thread://01a252a7-b71f-70d1-9308-72f17a3dd734?hostId=local) |
| 2026-12-09 | [Plan 28 — Stat priorities, Top 3 per slot, and pre-raid dungeon targets](28-forever-stat-priorities-slot-picks-and-dungeon-targets.md) | [Implementation chat](thread://01a25cd3-60f2-7a23-921a-d5d0d97ac18f?hostId=local) |
| 2026-12-09 | [Plan 27 amendment — Timing for the local Forever prerelease](27b-forever-local-prerelease-timing.md) | [Same Plan 27 implementation chat](thread://01a252a7-b71f-70d1-9308-72f17a3dd734?hostId=local) |
| 2026-12-09 | [Plan 27 installation for player UI testing](../adr/2026-12-09-install-forever-plan27-for-ui-testing.md) | [Same Plan 27 implementation chat](thread://01a252a7-b71f-70d1-9308-72f17a3dd734?hostId=local) |
| 2026-12-12 | [Plan 27 amendment — Continue coverage alongside installation and later plans](27c-forever-ongoing-coverage.md) | [Plan 27 owner](thread://01a252a7-b71f-70d1-9308-72f17a3dd734?hostId=local) · [Plan 28 owner](thread://01a25cd3-60f2-7a23-921a-d5d0d97ac18f?hostId=local) |
| 2026-12-12 | [Plan 29 — Universal item comparisons and gear badges](29-forever-universal-item-comparisons-and-gear-badges.md) | [Implementation chat](thread://01a26c89-1be3-7f61-af16-d54ecba2ae97?hostId=local) |
| 2026-12-12 | [Plan 30 — Restore Enchantments and Consumables for Forever](30-forever-enchantments-and-consumables.md) | [Implementation chat](thread://01a26ca2-585b-7f01-b745-3f0f743bd587?hostId=local) |
| 2026-12-13 | [Plan 27d — Accelerate verification and implementation](27d-accelerate-verification-and-implementation.md) | [Implementation chat](thread://01a26ec2-be21-7792-8eea-1fc613d19a5b?hostId=local) |
| 2026-12-13 | [Plan 31 — Automated Forever item discovery, integration and publication](31-automated-forever-item-discovery-integration-and-publication.md) | [Implementation chat](thread://01a271d5-5fc4-7691-a3bd-7dbad7c44f56?hostId=local) |
| 2026-12-13 | [Plan 32 — Fast reloads through efficient comparison storage](32-fast-reloads-through-efficient-comparison-storage.md) | [Implementation chat](thread://01a272c4-ed42-7390-912f-b452de9b154c?hostId=local) |
| 2026-12-14 | [Plan 33 — Forever raid progression, stat priorities and outstanding delivery](33-forever-raid-progression-stat-priorities-and-outstanding-delivery.md) | [Implementation chat](thread://01a2776d-7089-7de2-84c4-8b74c3208af0?hostId=local) |
| 2026-12-14 | [Plan 34 — Endgame Guide and Personal Equipment Redesign](34-endgame-guide-and-personal-equipment-redesign.md) | [Implementation chat](thread://01a278a7-6004-7f02-9d68-1d552537797a?hostId=local) |
| 2026-12-15 | [Plan 35 — Continuous proactive defect discovery and performance testing](35-continuous-proactive-defect-discovery-and-performance-testing.md) | [Implementation chat](thread://01a278c1-0377-74a3-bc44-cf3271a64307?hostId=local) |
| 2026-12-15 | [Plan 36 — Post-integration engineering audit](36-post-integration-engineering-audit.md) | [Implementation chat](thread://01a27b82-71bb-7210-85b5-03c6a94ebc55?hostId=local) |
| 2026-12-16 | [Plan 37 — Forever UI polish, interaction consistency and usability](37-forever-ui-polish-interaction-consistency-and-usability.md) | [Implementation chat](thread://01a27e03-5ce8-7652-aaac-dd155a387295?hostId=local) |
| 2026-12-22 | [Plan 38 — Forever raid BiS recommendations](38-forever-raid-bis-recommendations.md) | [Implementation chat](thread://01a2a089-0d33-7d62-bf69-21ff248fedcc?hostId=local) |
| 2026-12-23 | [Plan 39 — Big BiS List Forever redesign and public release](39-forever-redesign-and-public-release.md) | [Implementation chat](thread://01a2a22c-5727-7872-bf39-07455e563ec6?hostId=local) |
| 2026-12-26 | [Plan 40 — Fast, accurate gear comparisons in Big BiS List](40-fast-accurate-gear-comparisons.md) | [Implementation chat](thread://01a2b177-ea52-7cc1-b23b-168b4671cd18?hostId=local) |
| 2026-12-27 | [Plan 41 — Rebuild gear advice and guide updates for Big BiS List](41-rebuild-gear-advice-and-guide-updates.md) · [December 27 revision — One gear window for every phase](41-one-gear-window-for-every-phase.md) | [Implementation chat](thread://01a2b96b-8627-7811-8303-442fd53d43bc?hostId=local) |

### Approvals found during the November 29 reconciliation

These approvals were given directly in the listed project chats. The footer plan overlapped the start of the planning chat. The other two extended work already assigned to the startup and scoring chats.

| Approved | Verbatim plan | Implementation |
| --- | --- | --- |
| 2026-11-25 | [Fix the Forever Guide restarts and stabilize the footer](11-guide-restarts-and-footer.md) | [Guide and footer work](thread://01a20fa7-dd6d-7a63-b5d9-ed30ce1fcba6?hostId=local) |
| 2026-11-26 | [Forever gear scoring and explanations](09-gear-scoring-explanations.md) | [Follow-up to the stat audit](thread://01a21758-36f1-7dc1-af3f-6f6f9249a3d0?hostId=local) |
| 2026-11-26 | [Make Forever advice ready before first hover](10-first-hover-advice.md) | [Follow-up to startup warmup](thread://01a21700-b8e5-7751-84aa-599645568d17?hostId=local) |
