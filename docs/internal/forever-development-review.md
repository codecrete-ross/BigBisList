# Forever development and stability review

The before replays use the installed Plan 25 commit `ebd0630b6b2389695041aee48db370d0c99a6937` on the pinned 71309 client surface. The review follows the actual player controls, data lane, packaging and installation. Start a change from the [owner and verification map](agent-governance.md).

| Stage and requirement | What escaped review | Evidence, correction and future check |
| --- | --- | --- |
| Player report, plan and implementation. A slot filter should react immediately and show complete rows. | The approved zero-read counter measured work avoided. It also excluded the only acquisition of newly visible item metadata. The generic fixture accepted question marks as a successful icon. | On Plan 25 the shoulder selection kept its prepared request and painted six placeholders. The visible-row replay now observes real, distinct fixture textures and rarity on the bound row, plus late and failed completion and scroll reuse. Revise the plan and compare the same work counters through the last visible change. [Superseding decision](adr/2026-12-07-complete-visible-forever-rows.md) |
| Review and integration. A bag hover should finish on the same item without forcing a cursor move. | A storage producer could accept a tooltip waiter and finish along a cancellation path that skipped the promised per-item publication. A replay that started from an already warmed bag never exercised that exit. | A native bag replay suspended an actual producer for Spike Crested Bracers, then cancelled it after the preview appeared. The preview was still visible five simulated seconds later on Plan 25. Completion now wakes the matching waiter even if preparation stops early. Verify late, failed and recycled bindings in the native and paired host scenarios. Keep the reported Baganator trigger open until the player can reproduce or accept it. [Hover replay](../../tests/replay_forever_hover.lua) |
| Source review and generation. A recommendation must point at the intended obtainable version. | Coverage walked publisher rows alone. The live combined list let catalog members with similar names appear next to those rows without a reviewed distinction. | The Plan 25 combined list again produced 133 mixed-origin groups across 48 names in 23 specs. The ledger binds all 110 competing IDs to the 71309 identity and available grant or vendor evidence. The BiS List follows it before personal scoring and retains exact catalog search. The combined audit also observes saved rows and the actual on-screen version label. [Review ledger](../../data/canonical/forever/bis_variant_reviews.json) · [Combined audit](../../tools/forever_published_bis.py) |
| Test selection and CI. A check applies to the feature regardless of its filename. | The Forever method that verifies the Scroll of Wit recipe and class gate was in a mixed generator module. The release gate selected modules by prefix. Its public leveling hold also stopped scoring and gameplay checks from running. | The explicit scope inventory includes the mixed generator case and applicable shared cases. Mixed methods must have an assigned scope. A public hold has its own recorded result, and the gate continues independent stages. [Release gate](release-process.md#automated-release-gate) · [Scope inventory](../../tests/forever_release_suite.py) |
| Saved-data migrations. A restored view should reuse valid comparisons and discard only stale inputs. | The first Plan 25 cache stamp made 1,482 captured comparisons and 20 badge records fail generation matching before individual inputs could be checked. | Plan 25 added a scoped migration and revalidated 1,347 prior comparisons in the upgrade replay, rebuilding affected entries. Plan 26 includes the variant signature in the BiS List page key. The publisher signature, compiled Guide and exact comparison keys keep their identity. Verify the upgrade, exact catalogs, first draw and a fresh-process relog. [Plan 25 implementation record](approved-plans/status.md#forever-gear-effects) · [Retention decision](adr/2026-12-02-retain-valid-forever-comparisons.md) |
| Weekly source automation. An unavailable source or failed replay must preserve the last verified release. | A reachable publisher response, successful import and changed bytes each answer different questions. A resumed job can combine evidence from different revisions without a pinned checkout and validated checkpoints. | The weekly runner uses exact source and item-winner receipts in a disposable checkout. The combined audit now runs at the published BiS check used by that runner. Test missing sources, stale winner receipts, invalid cache content and an interrupted push before integrating a candidate. Keep the release eligibility state separate from what the weekly scan found. [Weekly runner](../../tools/forever_weekly.py) · [Recovery tests](../../tests/test_forever_weekly.py) |
| Mac package, Windows install and player feedback. The ordinary player must be able to load the exact package. | A correct ZIP or administrator-side hash could miss a TOC read failure caused by Windows permissions. A candidate archive also previously omitted a tracked icon atlas. | Verify the exact Camelot TOC and manifest, then compare the ordinary-player file inventory against the Mac package during Windows preflight, rehearsal and live receipt. Keep the rollback and record gameplay acceptance from the player's session. [Installer procedure](forever-client-installation.md) |

## Ownership and transitions

- **Exact equipment and its sources.** The native readiness event concerns an
  item request. The normalized link retains the exact roll, suffix and applicable
  equipped enchant. Catalog presence is evidence of identity. A recommendation
  also needs a qualified source and context. The current source review preserves
  conflicting legacy quest leads, faction gates, distinct equipment brackets and
  exact catalog search. Some publisher profiles also cite a legacy ID directly.
  Those profiles retain the exact authored claim and its source scope. The
  unresolved grant remains outside addon alternatives. Missing stock
  observations remain visible in the review.
- **Prepared results and comparisons.** Query identity includes the character,
  build, selection, equipment and applicable observed facts. Display filters
  reuse prepared results. Source review can invalidate a prepared BiS List page.
  The underlying exact scoring and owned advice remain reusable while those
  inputs match. A gear change follows the ownership revision to the affected
  groups and still-bound hover. A rebuilt list cannot publish through an old
  workspace token.
- **Presentation and pending work.** `UI.lua` holds the shared per-ID request
  and verifies the bind token on completion. `ForeverBrowse.lua` schedules only
  the committed viewport entries that need art. Source metadata completion can
  wake the scoring owner when it explicitly subscribed. Tooltip owners include
  the physical storage slot or managed row, exact link and generation. Storage
  preparation notifies outstanding waiters when it exits. The tooltip can retain
  authored advice when personal computation fails. If native identity fails to
  arrive, it releases its loading preview while keeping the native tooltip and
  the ability to recover on a later relevant event.
- **Interrupted tooling.** Normalize and validate in the source or patch staging
  directory. Use deterministic output and atomic file replacement for writes.
  Treat a multi-file candidate as ready only after the full validation and
  generation sequence finishes on clean committed inputs. Retain input URL,
  flavor, build, content digest and source attribution at the review boundary.
  Retain the last verified artifacts across a failed import, cache retry and
  hosted patch. Use the installer preflight and rollback to prove the same
  property at the live cutover. [Atomic write implementation](../../tools/project.py) · [HTTP cache](../../tools/forever_refresh_http.py) · [Weekly workflow](release-process.md#weekly-forever-data-releases)

## Native API references for this change

On 71309, `ItemDocumentation.lua` declares `C_Item.GetItemInfo` as possibly
returning no values and its successful texture value as a file ID.
`ItemMixin:ContinueWithCancelOnItemLoad` can call back synchronously for a
cached item. `ItemDataLoadResult` and `GetItemInfoReceived` identify an item
ID without a generation, so an old failure cannot cancel a newer binding.
`TooltipDataHandlerMixin:InternalProcessInfo` owns the native order of
processing and postcalls. A late item event wakes the addon section for the
same owner and native info identity. The new visible artwork path reuses the
existing item query, callback and events. [71309 item declarations](https://github.com/Gethe/wow-ui-source/blob/e52e9b10ac9a55e7e3a7956f407da0872bf8a922/Interface/AddOns/Blizzard_APIDocumentationGenerated/ItemDocumentation.lua#L626) · [Item callback consumer](https://github.com/Gethe/wow-ui-source/blob/e52e9b10ac9a55e7e3a7956f407da0872bf8a922/Interface/AddOns/Blizzard_ObjectAPI/Mainline/Item.lua#L328) · [Native tooltip handler](https://github.com/Gethe/wow-ui-source/blob/e52e9b10ac9a55e7e3a7956f407da0872bf8a922/Interface/AddOns/Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua) · [Presentation and event owner](../../UI.lua) · [Tooltip owner](../../Tooltip.lua)

## Plan 27 regression work

The Plan 27 control opens By Slot through the packaged slash command while its planner query is suspended. Both packaged baselines published Grand Crusader's Helm and Band of Mending under the phase columns, then published the helm as a headerless planner row when that same request completed. The availability filter now projects action membership onto the gear table. ForeverBrowse.lua owns the projection and UI.lua owns the bound acquisition cell, action tooltip, sort, grouping, and filter chips. The row keeps its ordinary item and Compare entry points. Clear All resets saved availability along with the other active choices. A parked request keeps its pending state visible. Fault cases deliberately drop the header and omit the membership predicate. The [coverage and transition model](forever-regression-model.md) records the uncovered views and host behaviors.

Plan 26's saved-row projection included a separate presentation record. Applying ownership filters could still hydrate full rows through facet eligibility checks. The By Slot producer has already vetted phase and faction. Its display projection uses that boundary and leaves active source facets to the shared source matcher. Saved loss flags can rule out a loss before inspecting the authored alternatives. Authored conditions still protect a row when the loss flag would otherwise hide it. Compare the prepared viewport, restored item facts and memory with the exact Plan 26 control before qualifying the change.

The two original December 7 saves and their matching account and inventory bytes were recovered. The Retribution save retained 166 confirmed Baganator bag badge appearances, with 36 over one second. Band of Mending recorded 7.366 seconds to the confirmed badge and 7.189 seconds of queue wait. The Protection save retained 156 appearances, with eight over one second. The badge observations leave the historical missing-tooltip trigger open.

A held, valid badge can be restored before the storage advice producer selects its row. The first-draw control seeds a narrow inventory, reads the actual persisted bracer advice, then opens a fresh Lua process and parks the producer before it reaches that copy. Both the pinned native bag consumer and live Baganator use their original item-button paths. A verified location or host binding can now read the saved advice without queuing a second comparison. The normal preparation job consumes that validated value when it reaches the same exact input. The cached Baganator case still needs a verified settled binding in this control.
