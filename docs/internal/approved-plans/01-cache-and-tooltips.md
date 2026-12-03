# Restore Forever results across sessions and fix the tooltip crash

## Summary

- Restore completed results after `/reload` or relog so unchanged gear and selections don’t trigger another ranking pass. In the current offline replay, the Guide hit its saved cache but still took **617 ms** to show results and **2.8 seconds** to finish at simulated 60 FPS.
- Fix the tooltip crash at [Widgets.lua:500](D:/codecrete-dev/BigBisList/Widgets.lua:500). An offline reproduction confirmed that the layout code does arithmetic on `GetStringWidth()` before checking whether the client allows addons to read it. Blizzard’s API documentation also marks string width and height as potentially secret. The flight-path trigger still needs live verification. [Blizzard FontString API](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleFontStringAPIDocumentation.lua)

## Persistent results

- Upgrade the existing per-character Forever cache to store complete results for **Gear Guide, My Gear, Upgrades, By Slot, and Wishlist**. Include previously computed searches, filters, activity groups, and reference views. Reuse saved scores and comparisons in item details, tooltips, and upgrade badges.
- Save ordered row and route identities, resolved verdicts, forecasts, and comparison evidence as plain SavedVariables. Save stable empty and no-upgrade results too. Commit each completed view atomically, and retain individually completed comparisons for reuse if a reload interrupts the view. Treat old-format or damaged cache records as misses while preserving settings and bank history.
- Match entries on the client build, generated data and scoring version, character and selection, exact gear and applicable bank records, and the filters and access facts each result used. Recheck relevant live inputs before publishing personal advice. Scope native item facts to the client build and exact item link, and invalidate dependent results when fresh facts disagree.
- Restore the remembered view first through the existing background dispatcher. Bind the visible rows from saved results, then hydrate offscreen rows as needed. On a miss, use the existing progressive preparation path. Keep up to **32 completed view variants and 1,024 reusable comparison records** under a **4 MiB per-character cache budget**, evicting least-recently-used entries first.

## Tooltip fix

- Check client-provided geometry and text for readability before using them in tooltip publication or repositioning. When layout values are restricted, hide the embedded section and use the existing plain-text fallback once per hover where safe. Preserve native and other addons’ lines, clear only the addon’s own spacer when identifiable, and resume normal styling on the next readable hover.

## Verification

- Extend the fresh-process Lua 5.1 replay to cover reload and relog across all five views, including a Guide result over 100 rows. Assert identical ordering and advice, **zero repeated candidate scans or scoring on a validated hit**, and a cached Guide viewport within the existing **100 ms target at simulated 60 FPS**. Exercise low FPS, changed inputs, character isolation, and interruption during a cache write.
- Add regressions for restricted width and height on immediate hover and deferred refresh. Assert no Lua errors, duplicate advice, or lost native lines, and confirm normal styling returns. The existing 10 tooltip styling tests passed during planning.
- Run the focused Forever runtime and tooltip suites, Lua 5.1 compilation, and the Forever generation check. Regenerate the packed Guide bundles if a hashed runtime input changes. Live reload, relog, and flight-path acceptance remains pending in the Forever client.
