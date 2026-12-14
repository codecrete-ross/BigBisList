# Plan 31 — Automated Forever item discovery, integration and publication

## 1. Objective and schedule

Make Big BiS List continuously discover new Forever items, acquisition methods, progression requirements, balance changes and updated recommendations.

Begin immediately alongside existing development. Supply the data needed for the subsequent raid progression plan.

| Schedule | Work |
|---|---|
| Daily at 9:25 a.m. Pacific | Incremental discovery, hotfix detection, changed sources and unresolved discoveries |
| Wednesday at 9:25 a.m. Pacific | Comprehensive collection, reconciliation, regeneration and verification |
| On demand | Full collection or targeted recovery using the same tools |

Update the existing scheduled automation to GPT‑6.3 Astra Medium. Prevent duplicate runs, preserve interrupted work and catch up missed collection cycles.

## 2. Expand discovery and research

Discover every publicly identifiable Forever item ID. Fully research equipment and everything involved in obtaining, modifying or enhancing it.

| Category | Information to collect |
|---|---|
| Equipment | Exact identities, variants, stats, restrictions, sockets where applicable, binding and unique-equipped rules |
| Raids and dungeons | Bosses, trash, chests, shared loot, unlock requirements and observed drop rates |
| Tier sets | Tokens, exchange quests, crafted alternatives, set bonuses and equipment restrictions |
| Professions | Recipes, outputs, reagents, specialization, trainers, vendors and recipe acquisition |
| Vendors and reputations | Prices, currencies, stock, standing, requirements and locations |
| Quests | Prerequisites, chains, selectable rewards, class and faction differences |
| Other acquisition sources | World drops, rares, PvP, events and other discovered activities |
| Enhancements | Enchants, consumables, temporary effects, reagents and acquisition sources |
| Item mechanics | Passive effects, procs, cooldowns, conditional bonuses and interactions |
| Recommendations | Published builds, BiS selections, alternatives, stat priorities and situational advice |

Extend the existing collectors with dedicated raid, tier, profession, reputation and quest discovery.

Monitor Blizzard announcements and hotfixes, Wowhead's Forever database and latest discoveries, Icy Veins, Method, WoWSims, build-matched client exports, verified hotfix caches, observed loot databases and relevant community trackers.

Follow newly discovered relationships recursively. A discovered raid reagent should lead to its recipes, crafted equipment and associated requirements.

Retain Wowhead as the primary published recommendation source, with Icy Veins and Method supplying independent cross-checks.

## 3. Verified and provisional item catalogs

Record item existence, exact statistics, acquisition evidence, progression availability and recommendation eligibility independently.

| Evidence state | Treatment |
|---|---|
| Verified | Automatically integrate into applicable addon data |
| Provisional | Include in the discovery catalog and addon search with explicit labeling |
| Conflicting | Preserve competing evidence and the last verified facts |
| Unavailable or retired | Preserve historical identity and record confirmed availability changes |

Require authoritative Forever evidence or corroborated independent observations before confirming acquisition. Preserve stronger existing evidence requirements for scoring mechanics and recommendations.

Record source URLs, revisions, collection dates, client builds, hotfix versions, exact item identities and supporting evidence. Detect reused item IDs, renamed equipment, variant differences and outdated Classic data.

Automatically revisit unresolved records when evidence changes. A missing source response cannot establish item removal.

### Player-facing provisional search

- Integrate provisional equipment and relevant acquisition items into the existing addon search using names, item IDs and item links.
- Display a clearly visible **Provisional** label in results, Details and applicable tooltip information.
- Show confirmed facts immediately and identify precisely which information remains unconfirmed.
- Keep provisional records separate from ranked results, BiS recommendations, Top 3 selections, upgrade badges and confirmed acquisition counts.
- Preserve independently verified personal comparisons when the exact equipment statistics and applicable effects are established. Explain when insufficient evidence prevents a reliable verdict.
- Deduplicate records by exact item identity and automatically remove provisional labeling when verification completes.
- Generate a compact searchable index offline. Preserve responsive search, saved-result reuse and zero recurring work after settlement.

### Phase-aware data

Introduce explicit progression metadata for Pre-Raid, the first raid tier and future content releases. Track raid availability, reputation gates, individual boss unlocks and multiple acquisition routes independently.

Preserve existing Pre-Raid eligibility. Newly discovered raid equipment must never enter Pre-Raid rankings through an implicit phase default.

Player-facing raid selection, tier views and raid-specific rankings belong to the subsequent progression plan.

## 4. Automatic development integration

Make `codex/forever-integration` the collector's authoritative development branch.

- Resolve the latest remote commit and collect against an isolated, clean checkout outside iCloud-managed storage.
- Run independent collection stages even when another source fails. Eliminate early exits that prevent unrelated discovery.
- Automatically regenerate affected canonical data, acquisition indexes, comparison facts, search catalogs, Guide packs and supported recommendation outputs.
- Incorporate Plan 30's enhancement collector when available.
- Separate verified factual updates from changes requiring new scoring logic, source policies or manual judgment.
- Commit verified updates and provisional catalog changes automatically after their applicable checks pass.
- Recheck the destination branch before merging. If it advances, regenerate and verify against the new tip using compatible cached evidence. Never overwrite another owner's work.
- Produce no commit for an unchanged run.

Require exact-candidate local and hosted functional qualification for changes affecting shipped data, retaining Plans 27b, 27c and 27d.

A failed source must preserve its last verified data without preventing independently verified changes from integrating.

Keep frozen installation candidates intact. Active implementation owners adopt new data at their next safe integration checkpoint. The collector does not independently replace the player's installed addon.

## 5. Automatic publication on any day

Prepare the publication pipeline now. Keep it disabled until all of the following are established.

- The player has accepted the working Forever addon in game.
- The accepted build has passed public release qualification.
- Its verified release is published from `main`.
- The published tag, packaged digest and gameplay acceptance receipt agree.

Once those conditions are met, automatically establish the verified baseline and enable the existing `FOREVER_LIVE_BASELINE_TAG` and `FOREVER_DATA_AUTO_RELEASE` controls. Respect subsequent explicit disablement.

**Publish a patch on any day that verified player-facing data changes.** Wednesday remains the comprehensive audit day. Publication does not wait for Wednesday.

Batch all eligible changes from a collection cycle into one release. A newly discovered provisional item qualifies for publication when its identity, displayed facts, uncertainty labeling and exclusion from rankings have been verified.

For each release:

1. Generate a data-only candidate from the current published baseline, excluding unfinished integration-branch features.
2. Verify the complete change set and run strict public FullData.
3. Increment the patch version only when shipped data changes.
4. Generate release notes summarizing new items, newly confirmed sources, balance changes, recommendation changes and provisional discoveries.
5. Submit the checked pull request to `main`, require successful branch checks and verify the actual merged commit.
6. Tag and publish the GitHub release, then verify CurseForge ingestion.

Preserve gameplay acceptance requirements for runtime, scoring-policy or compatibility changes. Never automatically approve new scoring behavior or publish incomplete release evidence.

## 6. Verification and delivery

Perform an initial comprehensive backfill covering all known Forever content, beginning with the December raid unlocks and subsequent itemization hotfixes.

Verify the collector against:

- Hyjal Summit, Barrow Deeps and Onyxia's Lair, including currently undiscovered boss loot.
- Tier tokens with known identities and unconfirmed drop sources.
- Multi-stage crafting, reputation, quest and legendary acquisition chains.
- Existing item IDs receiving new statistics or effects without a client build change.
- Newly confirmed provisional equipment, conflicting sources and disappearing records.
- Provisional search results, exact variants, Details, tooltip explanations, automatic promotion and exclusion from recommendations.
- Interrupted downloads, pagination limits, stale checkpoints, concurrent branch changes and failed publication attempts.
- Daily releases, unchanged days and changes arriving immediately after a previous release.
- An unchanged Wednesday audit, which must still execute independent item-winner checks.

Require every discovered ID to have a recorded disposition. Report coverage by source, activity, phase and acquisition method. Distinguish verified coverage of known items from undiscovered game content.

Use durable checkpoints, incremental requests, per-provider rate limits, bounded parallelism and automatic retries. Prevent existing request budgets from indefinitely starving newly discovered items.

Use Plan 27d's free standard GitHub runners, parallel verification and validated Guide reuse. Minimize model calls through scripted collection, supervision and reporting.

Notify the player only about meaningful discoveries, integrated changes, significant conflicts, persistent collection failures and publication outcomes.

**Implementation handoff:** On approval, archive this plan verbatim and assign one GPT‑6.3 Astra Medium implementation chat. Begin immediately from the latest verified `codex/forever-integration` commit. Update the existing automation, complete the initial backfill, demonstrate automatic integration and rehearse publication in isolation. Qualify the player-facing search changes through the established local and hosted verification process, rehearse rollback and coordinate installation with the existing delivery sequence.

Automatic public publication remains dormant until the accepted first-release conditions are satisfied.
