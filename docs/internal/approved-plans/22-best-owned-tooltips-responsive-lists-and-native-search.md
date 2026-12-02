# Plan 22 — Best-owned tooltips, responsive lists, and native search

Keep the Band of Mending correction. The replay found a real comparison issue, and the Windows client recorded a separate tooltip performance problem. Both belong in this follow-up to the installed acquisition fix.

## 1. Show the best-owned comparison for every tooltip

In your 5:54 p.m. save, Naglering was equipped, Chivalrous Signet and Magni’s Will were in your bags, and Band of Mending was in the bank. The addon rated the Band **Best owned** for Protection Threat alongside Magni’s Will. Alt omitted that winning pair and showed **+12.04 against the worn Naglering**. [Tooltip rendering](</Users/kehlankrumme/Documents/Big BiS List/Widgets.lua:1269>)

- Normal and Alt tooltips use the best legal owned setup for the displayed spec, purpose, and build. The verdict, color, item names, signed points, and explanation all come from that comparison. Explicit Equip and Compare Slot actions retain their worn or selected references.
- For an owned winner, Alt shows the strongest alternative with just that physical copy withheld. In your earlier capture, the expected explanation is **“Keep Magni’s Will. Band of Mending replaces Chivalrous Signet for about +3 estimated Threat points.”** The measured difference was **+2.98**. Survivability independently chose **Blood Ritual Ring + Naglering** and scored the Band **−12.25**. [Captured character evidence](</Users/kehlankrumme/Documents/Big BiS List/.migration/diagnostics/plan21/evidence-20261201T230741Z-uwTYMH/capture.json>)
- Apply this across native and Baganator bag and bank hovers, item links, and personal advice in the BiS List and Gear Guide. Cover exact variants, genuine additional copies, equip limits, paired trinkets, weapons, and set effects. Show pending advice while decisive inventory facts are loading. Expire saved tooltip text that uses the old comparison.

## 2. Fix the CPU cost of viewing a tooltip

The Windows save recorded a **139 ms tooltip callback** and a separate hover job that consumed **227 ms across 468 slices**. The previous stationary-tooltip test started its clock after queued work had finished. In a Mac replay, 60 refreshes of the same expanded Band tooltip, with two native clear events per refresh, entered the comparison routine **180 times** and the explanation routine **2,901 times**. [Existing idle test](</Users/kehlankrumme/Documents/Big BiS List/tests/replay_forever_idle.lua:390>) · [Tooltip refresh handling](</Users/kehlankrumme/Documents/Big BiS List/Tooltip.lua:136>)

- Show the native tooltip immediately and reuse prepared advice on the first draw. Bound cold work from the first spec onward. Compute the best pair and runner-up once for matching inventory and scoring inputs. Schedule any remaining work within the existing shared frame budgets of **0.5 ms in combat or with the addon window closed**, and **2 ms with it open out of combat**.
- An unchanged native or Baganator refresh may reattach the prepared section. It must trigger **zero new gear comparisons, explanation builds, or inventory scans**. Repeated clear events must preserve reusable work. Moving to a different item, recycling a row, or closing the tooltip must stop obsolete work.
- Measure first hover, holding still, native refreshes, Alt down/up, rapid movement across items, and close. Run cold and cached at 20, 60, and 144 FPS with Baganator 870 and Syndicator 293. Record time to first useful advice, worst callback, and total hover CPU. After settling, require zero recurring tooltip work.

## 3. Make section toggles change only the displayed list

I reproduced the reprocessing on a **13-row Retribution Head list**. Collapsing it started a fresh preparation job, requested the phase rows again, and rendered the list twice. Expanding it did the same. The chevron resets Guide publication, and the collapsed-section state participates in the prepared-data cache key. [Chevron handler](</Users/kehlankrumme/Documents/Big BiS List/UI.lua:6459>) · [Prepared view key](</Users/kehlankrumme/Documents/Big BiS List/UI.lua:3463>)

- Keep prepared rows, ordering, source facts, and scores when a section opens or closes. Store expansion as per-view display state. Update the chevron, visible rows, scroll geometry, and affected row bindings by the next frame. Preserve counts, nested groups, scroll position, selection, and the separate Compare action.
- Exercise individual sections and Expand/Collapse All in the BiS List, Gear Guide, Upgrades, and Wishlist wherever grouped sections are available. Test rapid toggles, cached reload, and toggling during an existing build. A display-only click must cause **zero new data-preparation jobs, item queries, scoring passes, or saved-page writes**. A subsequent real gear or filter change must still update the list.

## 4. Replace the search box with Blizzard’s native control

The current search box is a bare edit field inside a custom panel. In replay, typing **Warchief Rend Blackhand** reset Guide publication **21 times before the 120 ms search delay expired**. The earlier typing test supplied the entire draft after each character, which missed part of the native editing path. The installed Baganator already uses Blizzard’s `SearchBoxTemplate` on this client. [Current search field](</Users/kehlankrumme/Documents/Big BiS List/UI.lua:11732>) · [Native template in Baganator](</Users/kehlankrumme/Documents/Big BiS List/.migration/evidence/restored/forever-client/Interface/AddOns/Baganator/ItemViewCommon/Search.xml:9>)

- Replace the custom field, icon, placeholder, and clear button with one persistent `SearchBoxTemplate` control. Let the native control own typing, spaces, cursor, selection, and focus. Hook its edit events. Result refreshes must leave the focused editor alone.
- Keep the exact draft for each Forever view. After **120 ms** without another edit, apply the latest normalized query once. Enter finishes editing. Escape, the native clear button, removing the search chip, and Clear Filters reset it. A pending search must respect a newer edit, clear, or tab switch.
- Test actual insertion, deletion, paste, and selection replacement through the visible control. Type **Eye of Rend**, **Mark of Fordring**, and **Warchief Rend Blackhand**, pausing after spaces. Correct a word in the middle, paste an item link, and type while a tooltip finishes or a section changes. Check the caret, visible text, focus, and matching rows in both the BiS List and Gear Guide.

## Verification and delivery

Start from installed commit `bc44efa3b98c452b04ad126b301c185a1729edd5` on `codex/wow-forever`. Independently enumerate legal ring pairs for both captures, correct the Syndicator replay’s equipment-slot offset, and make the packaged gate fail if Threat displays **+12.04 against Naglering**. Retain the Scarlet Bonebreaker regression, first-draw badges, and closed-bag idle checks. [Earlier comparison acceptance cases](</Users/kehlankrumme/Documents/Big BiS List/docs/internal/approved-plans/15-best-owned-personal-advice.md:22>)

On approval, the best-owned comparison implementation chat owns the complete plan, before-and-after performance evidence, exact-commit FullData comparison, rollback rehearsal, and verified installation on the G-drive Forever client. Player acceptance covers the visible ring comparison, responsiveness while hovering and toggling sections, and uninterrupted typing in the native search box. [Starting installation receipt](</Users/kehlankrumme/Documents/Big BiS List/.migration/deployments/deploy-20261202T035500Z-bc44efa3-AgelHT/installation.json>)
