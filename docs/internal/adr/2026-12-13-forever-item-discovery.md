# December 13, 2026 — Daily Forever discovery and verified data releases

The player approved [Plan 31](../approved-plans/31-automated-forever-item-discovery-integration-and-publication.md) after the December raids opened. A guide can list a recommended item while omitting an alternative drop, a reagent or the conditions for exchanging a token. The collector must track the evidence for each of those claims separately.

## Collection and integration

Use the existing local automation every day at 9:25 a.m. Pacific with GPT‑6.3 Astra Medium. This replaces the weekly-only schedule and the exception for the scheduled model in [Plan 27d](2026-12-13-forever-verification.md). Wednesday runs the full audit, including exact-item winners even when inputs are unchanged. Each other day checks changes, hotfixes and unresolved records. A missed Wednesday still requires the full audit. Keep the same tools and durable state for scheduled, recovery and on-demand runs.

Collect from a clean checkout of the current remote `codex/forever-integration` outside iCloud. The collector may integrate checked facts and verified provisional search data there before a public baseline exists. It must reapply and requalify on a moving destination. Preserve each source's last verified facts when its response is missing, contradictory or incomplete. Continue independent stages. Skip unchanged commits.

Track identity, statistics and effects, acquisition, availability and recommendation eligibility separately. A public ID starts a research trail. Require authoritative Forever acquisition evidence or independent corroboration. Keep Wowhead's published picks distinct from Icy Veins and Method cross-checks. Use Plan 30's enhancement sources when available. Preserve the existing evidence rules for effects and scoring. Report unresolved records and unknown boss loot separately from coverage of known IDs.

## Boundaries for the addon

Provisional discoveries belong in search, Details and applicable tooltip text with their precise uncertainties visible. Only verified statistics and effects can support a personal verdict. Exclude provisional records from ranks, Top 3, badges and confirmed acquisition totals. Carry explicit phase and route requirements so an unknown or raid-only route cannot admit an item to Pre-Raid. Raid views and raid rankings remain work for the subsequent progression plan.

Plans 28–30 and later implementation owners take data changes at safe checkpoints. Keep frozen builds intact. The collector never changes the installed addon. Player-facing data needs exact local and hosted verification under Plans 27b–27d. Search code follows normal coordinated delivery, rollback rehearsal and ordinary-player verification. Game acceptance belongs to the player.

## Publication

Keep public data releases dormant until the accepted artifact's digest, gameplay receipt, strict public qualification, published tag and release from `main` agree. Initialize `FOREVER_LIVE_BASELINE_TAG` and `FOREVER_DATA_AUTO_RELEASE` once from that evidence. Honor later disablement. Keep partial publication evidence so recovery can verify the existing PR, merge, tag and release before repeating a step.

Any day with verified player-facing changes can produce one data-only patch per cycle from the published baseline. New provisional rows qualify when identity, displayed facts, uncertainty labels and ranking exclusions are verified. Retain the full public gate, checked PR, actual merge verification, GitHub release and CurseForge ingestion check. An unchanged package keeps its version. Runtime, compatibility, eligibility and scoring-policy changes need fresh player acceptance. Keep unfinished development features off the publication path.
