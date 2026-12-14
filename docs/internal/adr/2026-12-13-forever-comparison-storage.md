# December 13, 2026 — Compact Forever comparison storage

The player approved [Plan 32](../approved-plans/32-fast-reloads-through-efficient-comparison-storage.md)
after three observed reload intervals of 33.5–33.9 seconds. The December 13
character save contained 1,792,765,939 bytes in `guideComparisons` out of
1,793,202,015 total. Repeated serialized sections accounted for 1,057,456,271
bytes, concentrated in advice and native item inputs. The file's creation and
last write were 11.7 seconds apart. These measurements identify a major cost
without attributing the full client interval to the addon.

## One-time migration

The player is the sole user of this prerelease and explicitly chose to regenerate
old comparisons. On the first launch with the new schema, replace only the legacy
`BigBiSListCharDB.forever.guideComparisons` before any consumer reads it.
Preserve unrelated settings, character state, diagnostics, bank and Wishlist.
Do not edit live SavedVariables externally. WoW can still load the old file once.
Rebuild through the normal scheduler as needed.

This is a one-time exception to [Plan 24](../approved-plans/24-forever-comparison-persistence-and-session-progress.md).
The [retention rules](2026-12-02-retain-valid-forever-comparisons.md) continue
to protect every valid result in the new cache, including earlier loadouts and
confirmed no-badge outcomes. Keep exact identities and verify equality before
sharing data. Repair damaged blocks locally. Preserve completed work across
interruptions through a resumable journal and keep maintenance incremental.

## Evidence for delivery

Compare equivalent populated histories, including the observed 150,310 records
and larger workloads. Report the one-time reset separately. Distinguish client
observations from offline tests and measure packaged Lua loading independently.
A 90% reduction in saved-cache size is the target. Deliver the first substantial
verified improvement when behavior, reuse and responsiveness remain intact.

Protect Plan 27a scheduling, Plan 28 passive browsing and Plan 29 comparisons
across item sources. Follow the [verification workflow](../forever-verification.md)
at the next safe integration checkpoint. Preserve frozen candidates and verify
the combined build before installation. Player acceptance and Plan 31 public
release conditions remain separate.

## Implementation and replay boundaries

On Forever 1.60.1.71346, the pinned [EncodingUtil declarations](https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_APIDocumentationGenerated/EncodingUtilDocumentation.lua#L11-L43)
and lines 64–79, 107–121 and 194–217 describe string-view input, string
output, optional returns and the AllowedWhenUntainted restriction.
`ForeverGuide.lua` lines 922–944 use CompressString with Deflate and
OptimizeForSpeed, standard EncodeBase64 and DecodeBase64, and the default
Deflate method for DecompressString. Protected calls, readable strings
and a byte-for-byte round trip are required before storing compressed data.
The local proxy measures a different implementation. Only the player can
confirm native timings.

Core resumes the pending journal after database initialization, independently
of view requests. Plan 28's cold Available now filter can show unavailable
advice after reset. Opening a page must never score to recreate that history.

The private suite still verifies the archived installation and replay hashes.
For the candidate, `tests/replay_forever_repopulate.lua` checks the actual
reset and re-encodes the verified test writer's completed graphs through
the candidate's interning and journal code before a separate replay process.
This supplies the previous row and advice oracle for a populated history.
It is neither a live migration nor evidence of regeneration on cold browse.
Cold seeds, interrupted writes and fresh-process reuse run separately.
