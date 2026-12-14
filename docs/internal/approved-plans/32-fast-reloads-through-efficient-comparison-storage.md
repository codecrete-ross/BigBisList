# Plan 32 — Fast reloads through efficient comparison storage

## 1. Objective and baseline

Make `/reload`, login and logout substantially faster while preserving addon responsiveness, comparison accuracy and cross-session reuse.

Begin immediately alongside Plan 29. Deliver the fastest verified improvement at the next safe integration checkpoint, then continue optimizing remaining costs.

The December 13 client inspection established the following baseline.

| Measurement | Current result |
|---|---:|
| Observed reload intervals | 33.5–33.9 seconds |
| Character save | 1.79 GB, subsequently 1.88 GB |
| Saved comparison records | 150,310 |
| Repeated serialized data | 1.06 GB |
| Measured save-file write interval | 11.7 seconds |
| Packaged addon Lua | 217 MB |

[Client diagnostic evidence](</Users/kehlankrumme/Documents/Big BiS List/.migration/diagnostics/forever-reload-20261213/summary.json>)

## 2. Redesign persistent storage

**Preserve every valid comparison without arbitrary storage, age or record-count limits.**

- Introduce a new version of `guideComparisons`. On the first launch of the updated addon, discard the existing comparison cache and regenerate it. Preserve settings, Wishlist, filters, bank information, selections and all unrelated character data.
- Accept one final potentially slow load of the old save. Require no manual cleanup or external modification of SavedVariables.
- Store equipment facts, native item information, effects, talents, loadouts and comparison results once. Reference them through compact identifiers.
- Store reusable tooltip advice once, sharing identical content across inventory and equipment configurations.
- Separate the information required to validate a comparison from its presentation. Preserve exact variants, physical copies, conditional effects, replacement choices and explanations.
- Identify precisely which inputs affect each comparison. An unrelated inventory change must not create a new copy of existing results.
- Remove unreachable storage records and redundant representations safely. Preserve valid historical configurations and verify equality before sharing records.

### Compression

Use Forever's build-pinned [native encoding and compression APIs](https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_APIDocumentationGenerated/EncodingUtilDocumentation.lua) where available.

An initial in-memory compression experiment on 24 MiB sampled from the player's save produced these results using speed-optimized Deflate and Base64.

| Block size | Original size retained |
|---|---:|
| 4 KiB | 38.9% |
| 8 KiB | 31.6% |
| 16 KiB | 26.5% |
| 32 KiB | 22.3% |
| 64 KiB | 20.0% |

These are preliminary measurements outside WoW. Validate actual runtime performance independently.

- Start with independently decodable 8 KiB blocks and benchmark alternatives.
- Combine compact encoding, deduplication and compression.
- Maintain a small, directly searchable index for saved results.
- Decode only the blocks required for current work.
- Provide a compatible compact fallback when native compression is unavailable.
- Detect damaged blocks and rebuild only affected results.

## 3. Preserve gameplay performance

- Make current equipment, visible badges, hovered items and remembered viewports immediately accessible.
- Restore valid comparisons and confirmed no-badge decisions without repeated scoring.
- Perform compression and storage maintenance incrementally using Plan 27a's adaptive scheduler.
- Avoid synchronous whole-cache indexing, compression, decompression or cleanup during login, reload, logout and ordinary interactions.
- Preserve completed comparisons across interrupted work through a small pending-write journal that resumes after reload.
- Maintain the existing ordinary frame budgets, 0.5 ms combat allowance and zero recurring work after settlement.
- Preserve Plan 28's zero-comparison passive browsing and Plan 29's universal comparison behavior.

## 4. Measure and eliminate remaining reload costs

Add a permanent private regression suite measuring the complete save and startup lifecycle.

Compare the installed and candidate packages using equivalent workloads covering:

- Empty, newly populated and long-running character histories.
- The observed 150,310-record workload and substantially larger histories.
- Repeated equipment changes, talent switches, inventory changes and returns to previous configurations.
- Interrupted preparation, immediate reloads, fresh-process relogs and corrupted records.

Measure serialized bytes, save time, parsing time, addon initialization, memory consumption, first useful display, comparison reuse, frame-time peaks and settled idle behavior independently.

Use the player's existing diagnostic measurements as the historical baseline. Measure subsequent natural client reloads with matching log markers. Keep simulated results and actual client observations separate.

**Target at least a 90% reduction in saved-cache size**, with reload performance approaching the same client without BigBiSList. Deliver earlier when a substantial improvement is demonstrated and all functional safeguards pass.

Profile the additional 217 MB of packaged addon Lua independently. If it materially affects remaining startup time, optimize generated payloads, loading and decoding while preserving complete offline data access.

## 5. Verification and delivery

- Require zero repeated scoring for identical valid inputs after the initial cache reset.
- Verify first-draw advice, badges, saved viewports, exact comparison outcomes and ten-minute settled idle behavior.
- Exercise native bags, Baganator, vendors, tooltips, Guide, Compare and other integrated Plan 29 surfaces.
- Inject duplicate records, invalid references, damaged compressed blocks, lost writes, stale results and unnecessary rescoring. Each must fail its intended check.
- Preserve Plans 27b–27d, including parallel verification, free standard GitHub runners, checkpoint reuse and ongoing nonblocking exhaustive coverage.
- Integrate through `codex/forever-integration`, coordinate with active implementation owners and preserve frozen candidates.
- Qualify the exact combined candidate locally and through hosted FullData. Rehearse rollback and verify the G-drive installation under the ordinary player account.

On approval, archive this plan verbatim and assign one dedicated implementation chat. Begin immediately in an isolated worktree alongside Plan 29.

The player owns in-game acceptance. Automatic public publication remains dormant under Plan 31.
