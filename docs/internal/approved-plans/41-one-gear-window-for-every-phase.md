# Big BiS List — One gear window for every phase

Start with a drop, a shopping list or the gear you own. **What should I equip? What comes off? Should I save this for another spec? Where do I get it, and how should I enchant it?** The addon should answer what it can prove and say exactly what it still needs.

# What stays the same

- **One window across Leveling, Pre-Raid and Tier 1.** Keep the same destinations, labels, order, keyboard paths and meaning. Switching phase changes the advice while the player stays on the same task.

- **Restore the paper-doll multiselect.** Keep it directly accessible beside search. Make Enchants and Consumables visible from every phase. Keep the native WoW look and the equipped character sheet.

- **Make the list about the selected spec.** Check gear even when the guide gives it no rank. Never make a player sift through the entire loot table to see useful items.

- **Preserve the rest of [Plan 41](41-rebuild-gear-advice-and-guide-updates.md).** This proposal revises the shared interface and the rules for what gets shown. The gear evidence, comparisons, bag badges, guide updates and release work continue with the same owner.

# What went wrong

**The Ret example on the installed version.** An offline replay of build [52729d5a](https://github.com/codecrete-ross/BigBisList/commit/52729d5a8ccf0afb02996d9483985e6f28c8b4ce) used the addon’s normal window and button, the packaged data, a simulated level 60 Human Retribution Paladin and the default Wowhead Tier 1 list. The screenshot and replay both have 394 records and 30 head items. We did not reconstruct the player's bags or claim a match to every visible cell.

The list starts with [all raid routes](https://github.com/codecrete-ross/BigBisList/blob/52729d5a/ForeverBrowse.lua#L5460-L5520) and adds guide picks. It showed 136 ranked items, 213 unranked items, 18 provisional entries and 27 acquisition components. A Warrior-only waistguard made it into the Paladin list.

The button finished at **367 of 367** in the replay. Only 24 items reached the comparison function, and 19 produced a result in the list. **None of the 213 unranked items reached it.** The observer saw the comparison for Lionheart Helm and Don Julio’s Band. A completed pass through the list can disguise how little it evaluated.

All 21 unranked helms entered the check. Sixteen lacked both supported stat inputs, including Crown of the Hollow Queen. Five depended on client reads the fixture could not supply. The replay used simulated gear and limited client data. It cannot establish how many items failed for the player in game.

The earlier checks [required the slot picker to disappear](https://github.com/codecrete-ross/BigBisList/blob/52729d5a/tests/replay_forever_opening.lua#L94-L105) and [rejected Enhancements in Tier 1](https://github.com/codecrete-ross/BigBisList/blob/52729d5a/tests/replay_forever_raid.lua#L3-L18). They protected a layout decision even when it broke a task.

A separate reproduction on the two most recent installations used simulated gear. Both Sageblade and Crystalline Rampart claimed a possible improvement over Demonshear without naming the partner. The shared answer must show Ret first, then a separate Protection combination. Without a verified Protection set, show a preview and withhold the upgrade claim.

# Proposed interaction

**Try the same task in each phase.** Select Head and Wrist on the paper doll, switch to Pre-Raid, then open Enchants. Return to Tier 1 and clear slots. Open Purified Loop to see how an item missing from the guide can still improve the sample character. On a narrow display, open **Slots** first.

This is a study of the common controls. The item names and guide examples come from the archived addon. Equipment, personal results and bag counts are simulated. The final review still needs the full controls, equipment slots, source evidence and real addon layout.

Compare the same gear across phases

**Open on useful gear.** Show the selected build’s ranks, verified upgrades that the guide missed, relevant set pieces and useful alternatives with a short reason. Keep unknowns that might matter in a compact group labeled with the missing fact. Direct search and **All loot** still find every item, including exclusions with a reason.

**Switch phases in place.** A player filtering Head and Wrist can move between all three lists with both slots still selected. Switching to Enchants shows what is applied, missing or worth changing. Returning restores the items, position and focus. A Pre-Raid reference carries its own label wherever it appears.

**Answer the item question immediately.** Opening a row or hovering a bag item requests its personal answer automatically. Show the relevant worn item, a better owned option, what comes off and any important loss. Guide grade, personal value and where to get it remain separate.

**Make checking automatic.** Screen the whole list, reuse valid results and compare plausible candidates, including those that guides omit. Prioritize equipped, hovered and visible items. Offer **Compare remaining** with its scope, progress and cancel command for anyone who wants the rest now. Show real comparison results, exclusions and missing facts separately. Leave gear equipped.

**Keep the character visible.** The labeled slot filter accepts multiple choices. Inspecting Ring 2 keeps its exact reference. If the best pair replaces Ring 1, say so. Grouping only changes the layout. Sorting stays on the column headers.

# How to prove it

1. **Reproduce the current failures.** Keep the installed package, both original screenshots and a fixed set of eligible, excluded and unresolved examples. Account for all 394 records in the original Ret case.

2. **Build the same route through all three phases.** Start with slots, gear, enchants and return navigation. Bring the rest of the controls through the same rules. Test every phase change while the list is busy.

3. **Prove the advice.** Include an unranked upgrade, a false upgrade, a set threshold, a missing partner, a wrong-class drop and a late client read. Verify actual comparisons, the first visible answer and the settled result in the list, bags, Details and tooltips.

4. **Test usability without coaching.** Give an independent reviewer player tasks before revealing the intended paths. Fix wrong turns and confusing labels. Recheck at minimum and full width with keyboard and mouse. Preserve the existing performance and publication requirements.

5. **Show the real candidate before installation.** Compare the populated addon with both player screenshots and show phase switches, the open picker, enchants and an unranked decision. Get separate player approval for that exact design. Gameplay and release remain separate decisions.

The [detailed checks](#how-a-gear-recommendation-earns-its-place) cover ranking, personal value, phase changes, the 21 helms, performance and the release workflow.

[How a gear recommendation earns its place](#how-a-gear-recommendation-earns-its-place)

# How a gear recommendation earns its place

Use these checks for the [shared window proposal](#big-bis-list--one-gear-window-for-every-phase). They extend [Plan 41](41-rebuild-gear-advice-and-guide-updates.md). The original brief and both specifications remain in force. The new interaction takes precedence over the layout study if approved.

# How each item gets a place

**Start with the character.** Track the active spec, the spec being viewed, the guide build, the purpose and the equipment used as a reference. Distinguish level being browsed from player level, current season from viewed season and personal value from the route to the item. Show the build behind every rank. Leave no blank personal cells that could mean either no gain or no check.

**Screen the whole catalog.** During data generation, record exact identity and variant, slot family, hard restrictions, verified stats, armor type, effects, sets, acquisition, publisher and why the item could matter. Keep the original evidence for each. Index by class, spec, purpose, level and phase. Preserve possible matches when information is incomplete.

**Decide what belongs in the default list.** A relevant recommendation can come from a named guide for the chosen build, a verified personal improvement, a meaningful sidegrade, a useful partner, an active set threshold or a supported effect. A row needs a reason the player can read. An item with a known route alone goes in All loot. Keep a distinct, compact count of plausible items waiting on evidence. Explain the gap and retry when the fact arrives.

**Catch real upgrades without ranks.** Do the inexpensive eligibility screen for every item. Check unresolved but viable items even when they start outside the visible rows. Reuse valid comparisons. Give immediate priority to hovered, equipped, owned, selected and visible items, then work through other plausible candidates within the existing budgets. Don’t make a full rescoring pass every time the window opens. If comparison remains incomplete, expose the count and let the player finish or resume the current selection.

**Preserve hard cases.** Never rule out an item solely for lacking a rank, low primary stats, uncertain acquisition or a loss in one purpose. Consider unusual effects, cap changes, set thresholds, unique rules, legal partners and both physical orders. A fallback must be conservative. If no safe shortcut exists, use the complete comparison. A tie, loss, unusable item, future upgrade, incomplete check and a missing input each need their own outcome.

**Keep every item findable.** Exact name, ID or link search and All loot explain class restrictions, incomplete facts and alternate builds. Make applicable filters and any search override visible. Keep tokens beside the gear they unlock. Retain route, dungeon, raid, outfit and set browsing. A known route grants no automatic gear recommendation. An otherwise proven upgrade in bags can earn its badge despite an unknown source.

# One window, several sources of evidence

**One shared interface.** Create each destination and command once. Give it an action, scope, visible caption, keyboard path, enabled reason and result. Keep gear, enchant, consumable and wishlist navigation fixed. Keep grouping separate from slot selection. Keep new this tier separate from obtainable now. Make My Gear a stable entry at the equipment pane. Use the same compact layout at the same width in every phase.

**Keep the right differences.** Leveling supplies level, route minimum and future options. Pre-Raid and Tier 1 supply rankings, builds and outfits where covered. Populate the same window from the appropriate data. Keep the selected task on a phase switch, with compatible search and slot choices. Preserve local choices such as a particular raid, outfit, level or seller for return. Show a brief reason when one cannot apply. Never leave an invisible filter active.

**Separate browsing and calculation.** Use the effective phase for the list. Derive live availability from the reviewed schedule. A max-level player browsing level 49 sees a preview. Keep both the selected guide and the actual player context explicit. Continue valid history under the existing view keys. Save the outgoing scroll anchor and focus, cancel obsolete requests, restore the target context and reject late results from the prior view.

**Let people manage gear from any phase.** Preserve enchant application and eligibility, build and purpose, missing or improved options, consumable quantities, active effects, materials, costs, recipes and suppliers. Source recommendations for each supported situation. While only a Pre-Raid reference exists, label it and show independently verified worn or bag facts. Never borrow an endgame enchant recommendation for a leveling character. Handle requirements and unsupported comparisons explicitly.

**Separate optional batch work from the normal answer.** Put scope and progress next to the action. Compare only the remaining eligible identities for the stated selection, distinguishing shown rows, checked gear, equipped gear, unresolved facts and exclusions. Count an item as compared only when a fresh or still valid saved answer applies to this character, build and gear. A visited row, failed lookup or pending result earns no credit. Keep the list stable as answers arrive. Let players cancel without losing valid results. Neither inspecting a specific item nor finding upgrades equips anything.

# Verification order

1. **Freeze the incident.** The offline sample used the installed files at 52729d5a, the normal Lua harness, a level 60 Alliance Ret Paladin, a simulated worn head item 22091 and no player saves. The 394 distinct records include 367 gear rows. Observe the normal button, comparison calls, binding and visible output separately. Confirm a positive comparison passes the same observer. Preserve the initial failures. Of 213 unranked items, 133 had neither a packaged stat record nor a supported client lookup. Another 69 depended on client data the replay could not supply. Of 11 with records, eight had empty stats, one lacked Armor, one was for reference only and one was restricted to Warriors. These counts describe the fixed replay only.

2. **Account for all 213 unranked items, including all 21 helms.** Start from the original item IDs and variants, independent of the new filters. Reconcile each with the full catalog and the default list. Make the test fail if a row disappears without a reason, an eligible item goes unchecked without a specific blocker, or a blocked item advances the comparison count. For each, record the relevant build and purposes, hard eligibility, stat and effect inputs, verdict or reason, source and final destination. Fix every recoverable evidence gap. Explain any remaining unknown and what would resolve it. Keep the list from passing by silently dropping these rows. Valiant’s Waistguard 272403 is Warrior-only in the installed data. Crown of the Hollow Queen 278615 has a source but lacks both comparison inputs. Recheck them independently before relying on those facts.

3. **Prove that positives survive.** Include an unranked winning ring, a better owned pair, a sixth set piece, a gain only in Threat, a missing shield partner, an unusable weapon, a later level and a late item read. Test a completed loss after relog. Break each outcome deliberately and require the test to catch it. Repeat across 28 specs with supported character and host variations, retaining every unexplained gap.

4. **Give a reviewer the goals alone.** Find helmets and bracers together. Change phase. Identify a missing enchant and a consumable to refill. Return to the same list. Explain a useful unlisted item and why a Warrior item is absent. Predict what the comparison action does, cancel and resume. Open Ring 2 and identify the actual replacement. Check whether the first click, return position and visible reasons match the intended tasks.

5. **Exercise all six directions between phases.** Start in gear, enchants, supplies and Wishlist. Include a pending search, a comparison, a filter, Details, Back and settings. Try a keyboard, mouse, scale and density changes, 1020 × 560, 1160 × 660, 1160 × 720 and the player’s captures. Check Escape, focus, both copies of rings and trinkets, unavailable models, saved choices and older histories. Removing a slot must not resurrect a stale physical selection.

6. **Check the same claim everywhere.** Compare the legal result with an independent reference before accepting any optimization. Check native bags, Baganator, stationary hovers, wishlist, Details, equipment and the list. Include both Demonshear hovers, the complete Sageblade and Crystalline Rampart pair, Deathbone Chestplate, grade colors and the live phase. Measure first useful results, full rendering, frame cost, idle and restored results at 20, 60 and 144 FPS. Preserve existing deadlines and report misses.

7. **Test change without freezing current guide content.** Run the historical failures from fixed inputs. Feed independent changed guide data through the same interfaces and verify against original evidence. Catch invalid ranks, wrong slot identity, missing neighbors, bad routes, duplicate claims and stale eligibility. Do not rewrite the expectation whenever a publisher moves an item. Require Plan 41’s repeat-update, strict qualification, player approval and launch safeguards.

# Where the current behavior comes from

- [Phase tabs and saved selection](https://github.com/codecrete-ross/BigBisList/blob/52729d5a/Config.lua#L1342-L1381) and [current navigation scope](https://github.com/codecrete-ross/BigBisList/blob/52729d5a/UI.lua#L4667-L4691).

- [Existing picker](https://github.com/codecrete-ross/BigBisList/blob/52729d5a/UI.lua#L10478-L10505), [single worn slot selection](https://github.com/codecrete-ross/BigBisList/blob/52729d5a/UI.lua#L10181-L10195), [hidden Tier 1 button](https://github.com/codecrete-ross/BigBisList/blob/52729d5a/UI.lua#L14677-L14683) and [Pre-Raid enchant scoring](https://github.com/codecrete-ross/BigBisList/blob/52729d5a/ForeverEnhancements.lua#L432-L477).

- [Route inclusion](https://github.com/codecrete-ross/BigBisList/blob/52729d5a/ForeverBrowse.lua#L5461-L5520), [the list check](https://github.com/codecrete-ross/BigBisList/blob/52729d5a/ForeverBrowse.lua#L2426-L2513), [Tier 1 assessment](https://github.com/codecrete-ross/BigBisList/blob/52729d5a/ForeverBrowse.lua#L5135-L5198) and [catalog and native stat checks](https://github.com/codecrete-ross/BigBisList/blob/52729d5a/ForeverItemDisplays.lua#L437-L466).
