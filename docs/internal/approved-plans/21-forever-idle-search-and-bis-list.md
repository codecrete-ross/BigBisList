# Make Forever quiet when idle, fix search, use legendary orange for top picks, show each BiS item once, and clean up acquisition details

## Fix sustained CPU use with Baganator closed

Your G-drive Forever client saved a reading of **11.57% recent CPU and 0.741 ms per frame** on December 1 at 2:32 p.m. Pacific. The BigBiSList window was hidden. Six jobs were still queued. One had consumed **2.23 seconds of CPU across 2,857 work slices**, and the last recorded invalidation was `BAG_UPDATE_DELAYED`. The save labels that job “view or tooltip” and records no bag visibility, so its owner and the cause of the sustained load are still open. **Baganator enabled with its bags closed is the primary case to fix.** [Saved diagnostic fields](</Users/kehlankrumme/Documents/Big BiS List/UI.lua:2863>)

Two offline replays exposed work the existing idle check misses. With all panels closed, ten Baganator `ViewComplete` notifications scheduled ten BigBiSList diagnostic probes. With a bag left open after its final badge decision, the recorder ran **3,600 times in one simulated minute at 60 FPS**. A separate closed-window inventory replay turned ten unchanged bag notifications into ten ownership checks, with zero full inventory or query rebuilds. Trace these paths separately so the fix addresses what actually costs time. [Baganator callbacks](</Users/kehlankrumme/Documents/Big BiS List/AcquisitionHighlights.lua:3457>) · [Badge recorder](</Users/kehlankrumme/Documents/Big BiS List/BadgeDiagnostics.lua:119>) · [Existing idle check](</Users/kehlankrumme/Documents/Big BiS List/tests/lua_ui_harness.lua:391>)

- Replay the installed build with **Baganator 870 and Syndicator 293**, the player’s saved inventory and settings, and the packed Forever data. Cover bags never opened, opened and closed after settling, and closed during unfinished work. Include a static open bag, bank, BiS List, and stationary tooltip as comparison cases. Exercise fresh login and cached reload.
- Identify each long-running job by its owner, trigger, affected inputs, useful progress, CPU time, and reason for restarting or waiting. Follow `BAG_UPDATE_DELAYED` through ownership, hidden Guide preparation, advice, tooltip refreshes, and Baganator redraws. Distinguish a real inventory change from a repeated notification with identical contents. Report which paths reproduce the closed-bag load and how much each contributes.
- Stop frame handlers and recurring timers when their work settles. Release hidden widget bindings and stop probing invisible or settled rows. Coalesce duplicate notifications, reuse valid results, and park work waiting for item or host data until the relevant event arrives. Preserve the seven-view login warmup, its existing **0.5 ms hidden-work budget**, and first-draw badge behavior. Keep diagnostics bounded and passive between measurements.
- **Idle acceptance:** After warmup, run ten simulated minutes at 20, 60, and 144 FPS. With no input, require zero recurring BigBiSList frame callbacks, polling timers, worker resumes, scans, scoring calls, and redraws. Count the badge recorder too. With ordinary unchanged game and host events, permit the minimum check needed to establish whether anything changed, with zero full rebuilds or hidden badge probes. Then equip an item, change a bag slot, deliver a pending item result, and reopen Baganator. Each affected result must update correctly and return to idle.
- Compare the old and new builds in the same stationary scene with Baganator enabled. Record recent **milliseconds per frame** alongside the displayed percentage, separately from startup, session averages, and peaks. A sustained reading like the saved 0.741 ms/frame keeps the live issue open. You own the in-game check.

## Keep the search box from deleting what you type

Typing **Eye of Rend** with a pause after each space produced **EyeofRend** and zero matches. The input handler trims each edit, then a refresh writes the trimmed value back into the focused box. [Input handler](</Users/kehlankrumme/Documents/Big BiS List/UI.lua:11634>) · [Control refresh](</Users/kehlankrumme/Documents/Big BiS List/UI.lua:10974>)

- Preserve the exact text, cursor, selection, and focus while the player edits. Derive a separate trimmed value for matching and keep the existing 120 ms results delay. Each Forever view restores its own search. Enter finishes editing. Escape, the clear button, removing the search chip, and clearing filters reset the search. An older refresh must respect a newer edit, clear, or tab switch.
- Test through the actual BiS List and Gear Guide edit box. Type **Eye of Rend**, **Mark of Fordring**, and **Warchief Rend Blackhand** character by character, pausing longer than 120 ms after spaces. Cover rapid typing, backspacing, replacing selected text, correcting a word in the middle, and pasting an item link. Verify the visible text and matching rows on fresh and cached views.

## Use legendary orange for every top pick

Legendary orange (`#FF8000`) already appears on legendary item names, the scorer’s **Top tier** rating, and the strongest personal-upgrade badges. The published BiS List currently uses gold (`#FFD152`) for all 724 published BiS entries across 28 specs. [Rank colors](</Users/kehlankrumme/Documents/Big BiS List/Widgets.lua:220>)

- Use legendary orange wherever an item is explicitly marked **BiS** or **Top tier**, including tied and situational top picks. Cover the BiS List, Guide, normal and Alt tooltips, **Why this item**, Compare, and equipped-BiS highlights. Item names retain their rarity colors.
- Verify all 724 published BiS entries, including after scrolling and cached reload. Lionheart Helm must have a **purple name**, an **orange BiS grade**, and **Single target** as its condition. Its outfit entries use the muted **Outfit piece** label in details. Use Stalwart’s purple **Near BiS**, Soulforge Greathelm’s blue **Great**, and Eye of Rend’s green **Good** as controls. [Helm replay](</Users/kehlankrumme/Documents/Big BiS List/tests/replay_forever_guide_ranks.lua:55>)

## Show each item once in the BiS List

The current list has **1,096 repeat appearances** across 28 specs. Group the exact item variant within the visible spec, phase, and slot. Apply faction and situation filters before selecting the displayed recommendation. Preserve the author’s order, distinct suffixes and versions, and both legal positions for rings and trinkets.

| Retribution pick | Expected result |
| --- | --- |
| Lionheart Helm | One **BiS** row with **Single target**. Details show membership in the four- and six-piece Soulforge outfits. |
| Mark of Fordring | One **Near BiS** row with both outfit references in details. |
| Soulforge Spaulders | One **BiS** row with its authored set condition. Details distinguish its real set effect from outfit membership. |
| Black Dragonscale Helm | One **Great** row, as it appears today. |

Fifteen groups contain genuinely different authored grades. Fire Mage’s **Briarwood Reed**, for example, is **Good** generally and **BiS** in marsh and swamp biomes. Show the general grade in the unfiltered list and the matching grade when that situation is selected. Keep every applicable situation and outfit reachable from the row. Hover, Alt, and Compare must follow the exact selected recommendation.

## Show how to get each item

**Unverified acquisition** appeared on 131 of 171 Alliance Retribution guide entries. The Wowhead importer keeps a hash of the acquisition cell and discards its text and links. The archived pages for all 28 specs are available locally, including Lionheart’s Blacksmithing recipe, Mark of Fordring’s *In Dreams* quest, and Eye of Rend’s named boss. [Guide importer](</Users/kehlankrumme/Documents/Big BiS List/tools/forever_published_gear.py:369>)

- Recover acquisition text and linked NPC, quest, recipe, item, and zone IDs from the archived pages. Reconcile them with Forever acquisition records and game data. Carry the facts through generation and future weekly imports. Resolve outfit-only entries through the exact item’s known routes. Show supported partial information when a price, location, or prerequisite remains unknown.
- Build **Where to go** and **How to get it** from the same selected route for published picks and addon recommendations. Eye of Rend’s list row should say **Drops from Warchief Rend Blackhand** on the first line and **Upper Blackrock Spire** on the second. Its details should name the boss once and the dungeon once.
- Give each acquisition method natural wording. Quests show the next known pickup or turn-in. Vendors show seller, location, and supported cost or reputation. Crafts show profession, recipe, and applicable self-crafting requirements. Put recipe acquisition under **how to get the recipe**. Preserve token exchanges, containers, world drops, and alternate routes. For Soulforge Spaulders, retain both *Anthion’s Parting Words* quest IDs and resolve the player’s eligibility before choosing a route.

## Verify and deliver

Run the shipped UI across all 28 specs and both factions. Check source and situation filters, both display densities, minimum width, scrolling, recycled rows, and saved-page restoration. Refresh stale saved views. Require one visible row per eligible exact item, with every original recommendation, condition, and outfit reachable. Report recovered acquisition routes and exact remaining gaps. The checks must catch a removed known source, a duplicate row, a lost conditional grade, and an incorrect merge of distinct variants.

Use one end-to-end player action to join the checks: type **Warchief Rend Blackhand** at an ordinary pace, find the single **Eye of Rend** row, confirm that the boss and dungeon each appear once in details, then close the list and bags and verify that the addon settles again.

The original Plan 19 guide implementation chat owns this follow-up through verification, CI, and local prerelease installation. Build the clean verified commit on `codex/wow-forever`, rehearse rollback, and verify the installed files and ordinary-player read access on the **G-drive Forever client**. Return the installed SHA, receipt, before-and-after CPU evidence, and any remaining live acceptance items directly to planning. [Forever installation procedure](</Users/kehlankrumme/Documents/Big BiS List/docs/internal/forever-client-installation.md>)
