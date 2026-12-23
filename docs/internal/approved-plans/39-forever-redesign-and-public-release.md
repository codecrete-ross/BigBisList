# Plan 39 — Big BiS List Forever redesign and public release

Help a WoW player decide what to wear, why it matters and where to get it without hunting through menus. Finish Forever for public release and keep recommendations current as the guides change.

# In scope

- Review every player action and display, from opening the BiS list to comparing a reward outside the addon. Simplify the controls, use familiar WoW language and keep the useful information in sight.

- Make Details useful. Correct missing and misleading sources such as Soulforge gear. Verify item identity, source, eligibility, comparisons and set effects independently.

- Meet the public release requirements. Publish verified player changes automatically when the source guides change.

- Keep the existing in-game WoW theme as the default. Preserve every feature and valid saved comparison. Any additional theme must be optional.

# Proposed gear window

**Keep the BiS List in view.** Put a compact My Gear paper doll beside it. Select Ring 2 to see rings. Select an item to see Details in that same pane with the worn ring still named. Back restores the exact list. The full My Gear assessment remains one action away. On a narrow window, use an equipment strip and a page with Back.

**What the sketch shows.** Try Ring 2 and Don Julio’s Band, or search for Soulforge Helm. The four sample slots illustrate how the list, worn reference, Details and Back work together. The sample rankings, gear, quest state, artwork, dimensions and omissions do not define the finished addon. Keep the current WoW theme.

*Big BiS List · Gear, Details and quest rewards*

**Make the list readable at a glance.** Keep the spec, purpose, phase, search and active filters obvious. Use Pre-Raid and Tier 1 directly. Replace Guide Pick with the publisher’s name and actual rank. Give personal advice a separate For you column. Keep conditions such as a six-piece bonus beside the verdict.

**Keep every distinct action.** Put sorting and grouping on the list itself. Keep Expand all and Collapse all beside grouped rows. Use the paper doll for quick slot selection and preserve multi-slot filters. Open one inline Filters section with the results still visible. Leave active choices in sight with individual removal and Clear all. Fix the white phase-button hover edge while keeping keyboard focus distinct.

**Make Details worth opening.** Lead with the swap, why it helps or hurts, how to get it, what it costs and the next unmet requirement. Keep the math and evidence below. Use the same facts in a short tooltip with Alt for depth. A player should never need a popup or modifier to learn about a drawback.

**Audit the whole addon.** Include Leveling, Pre-Raid, Tier 1, published outfits, personal upgrades, Compare, raids, dungeons, tier progress, Wishlist, enchants, consumables, Settings, minimap, commands, alerts and every supported external item view. Cover empty, delayed, failed, restored, combat and keyboard interactions.

[The gear window, controls and tooltip audit](#the-gear-window-controls-and-tooltip-audit)

# Fix the facts behind the advice

**Start with Soulforge.** The addon already has a reviewed quest for Soulforge Helm 22091. A second helm, 226997, has the same name. Test both before attributing the report. Keep verified sources visible alongside less certain alternatives. Extend the fix to every item family.

**Account for all known items.** Audit every recommendation and acquisition path across the supported specs, levels and publishers. Keep Wowhead, Icy Veins and Method separately attributed. Show a reported source with a precise warning. Keep unverified claims out of confirmed upgrade targets and set credit. Preserve independent personal advice when the item facts support it.

**Recover missing client data.** Thirteen unreadable table rows prevented a complete raid refresh for build 71619. Their item IDs are unknown. Recheck supported exports, isolate affected facts and reprocess the catalog when the missing data becomes available. Report remaining gaps and the exact advice affected.

[Soulforge, missing records and gear data quality](#soulforge-missing-records-and-gear-data-quality)

# Get Forever ready for release

**Close the public blockers.** The installed [Plan 38 build](https://github.com/codecrete-ross/BigBisList/commit/3a8c6f9e669aa16f806b0abd9c70d3c1e2272d8d) passed local checks. Strict timing still failed. Fix slow first draws, cold tooltips, badges, gear changes and reloads. Finish connected UI and code coverage, leveling review and gameplay acceptance under the existing public rules.

**Ship guide changes automatically.** After the first accepted public release, publish one verified data patch per changed collection cycle on any day. A new rank, outfit, source or condition counts even if every item ID stays the same. Ignore timestamp and formatting edits. Keep the last verified section if a publisher fails. New scoring rules or runtime changes need fresh acceptance.

[Public release checks and automatic guide updates](#public-release-checks-and-automatic-guide-updates)

# Delivery order and proof

1. **After approval**, archive the approved plan and its specifications verbatim. Assign one implementation chat with automatic model selection. Start from the latest verified codex/forever-integration in an isolated checkout. Keep Anniversary paused. Begin the audit, data work, performance measurements and publication rehearsal in parallel.

2. **Prove the full layout before settling it.** Use all equipment slots, the real Tier 1 controls, a long outfit name, active filters, group controls and a running upgrade check. Walk the two ring and two helm cases through Details, tooltip, Wishlist and Back. Compare clicks, nesting, readable rows and first useful content with the installed build. Adjust the design where it loses information or actions.

3. **Finish and review every workflow.** Have UX, accessibility, architecture and performance specialists independently recheck the combined result. Map each old action to its new home. Require no stale advice, no work from idle windows and no personal scoring from passive browsing. Detect deliberately broken behavior in automated replays.

4. **Deliver a local candidate.** Qualify the exact package locally and on free standard GitHub runners. Keep source work moving while the PC is offline or exhaustive coverage continues. Recheck the live build, rehearse rollback, install once per accepted candidate and independently verify all files as the ordinary player.

5. **Release only after sign-off.** Gather real player results on the final package. Pass strict public FullData and obtain explicit first-release approval. Verify the merged version, tag, notes, GitHub release and CurseForge file. Enable scheduled data patches against that accepted baseline. Confirm the first real changed cycle separately.

# The gear window, controls and tooltip audit

The player should be able to compare an item with worn gear, see the important tradeoff and find the next step without losing their place. Preserve every useful action. Remove redundant ways to reach it.

# Keep the current WoW theme

**Keep the current look on fresh installs and upgrades.** Use the existing [portrait frame and addon icon](https://github.com/codecrete-ross/BigBisList/blob/3a8c6f9e669aa16f806b0abd9c70d3c1e2272d8d/UI.lua#L14371-L14386), inset panels, native buttons, GameFont styles, quality colors, orange BiS text and compact gold selection mark. Use live item icons and a supported character model with a static slot fallback. Preserve existing appearance and density choices. Any extra theme must be opt-in and reversible with identical behavior. A picker is optional.

**Change how the controls fit together.** Use the [pinned Blizzard panels](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_UIPanels_Game/Blizzard_UIPanels_Game.toc#L53-L72) as the design system. Borrow Character’s physical slots, Skills’ grouped list and Reputation’s selection panel. Reuse the addon’s widgets and guarded fallbacks.

For the same ring swap, [Narcissus Classic](https://www.curseforge.com/wow/addons/narcissus-classic) offers a strong character view, but a large model costs room for alternatives. [AceGUI](https://www.wowace.com/projects/ace3/pages/ace-gui-3-0-widgets) provides standard controls, but still needs custom handling for linked rings and the current skin. The native approach keeps room for the list and adds no library dependency.

**Remove the white hover edge.** Trace both the [segmented control overlay](https://github.com/codecrete-ross/BigBisList/blob/3a8c6f9e669aa16f806b0abd9c70d3c1e2272d8d/Widgets.lua#L2112-L2136) and Blizzard’s highlight on the [phase selector](https://github.com/codecrete-ross/BigBisList/blob/3a8c6f9e669aa16f806b0abd9c70d3c1e2272d8d/UI.lua#L13172-L13218). The code paints a light edge on hover. Verify the full in-game effect. Use one warm hover tint, one gold selection underline and a distinct keyboard focus cue. Test selected, pressed, disabled, hover and focus together. Preserve item borders and native controls outside the addon.

# Where the existing controls go

**Use the illustration to evaluate one interaction.** It shows changing slots, reading the list and returning from Details. It omits most of the [current toolbar](https://github.com/codecrete-ross/BigBisList/blob/3a8c6f9e669aa16f806b0abd9c70d3c1e2272d8d/UI.lua#L13350-L13722) and [view-specific filters](https://github.com/codecrete-ross/BigBisList/blob/3a8c6f9e669aa16f806b0abd9c70d3c1e2272d8d/UI.lua#L13866-L13893). It cannot establish how much fits. Build the complete, most crowded case before settling widths or placement.

## Proposed placement at normal width

- **Character and content.** Show the active class and spec together, the purpose and one choice of Leveling, Pre-Raid or Tier 1. Retain automatic selection, manual browsing, multiple applicable purposes and the level range. Show a direct return to Current spec when browsing another character. Mark live content when it differs. Keep stat priorities readable near the character.

- **Destinations.** Keep the BiS List and Wishlist easy to switch between. Keep Enhancements in Pre-Raid. The paper doll shows current gear alongside the list. Give it a visible action for the full My Gear assessment. Preserve the full assessment when the compact pane is hidden. Keep appearance and window preferences in Settings.

- **List controls.** Give search, the current grouping, Filters and Check upgrades a stable place. Show the active publisher and, for raids, Slot rankings or the selected outfit. Use the full width above the list and paper doll before wrapping. Controls should not jump when work finishes.

- **On the list itself.** Put Expand all and Collapse all beside grouped lists. A heading toggles its rows only. A jump reveals the requested group. Sort visible fields from column headings. Keep a compact sort choice for fields without a column, including Best upgrade. Preserve direction, grouping, section state and counts.

- **When useful.** Keep Top 3 beside slot rankings, Available now with the upgrade results and New this tier beside the raid phase. Explain why an incompatible choice is paused, such as Top 3 during an exact search or a named outfit. Restore it when appropriate. Check upgrades becomes progress and Cancel in place. Reuse completed results on resume.

- **Guide and personal results.** Wowhead, Method and Icy Veins choose whose advice is shown. Show alternatives adds the addon’s suggestions for the phase, with a local action for one slot. Identify their origin. Check upgrades compares gear for the player. These are three separate choices. A published recommendation must never look like a completed personal comparison.

- **On the item.** Clicking an item opens Details with Compare, save or remove, hide or restore and the next source action. One click on a star or source performs just that action. Preserve native link and preview gestures, context shortcuts and explicit Compare references. Make common actions available without right click.

## How Filters works

Open one inline panel that leaves results visible and can stay open as filters change. Group short options together. Longer lists such as zones and vendors use searchable choices within the same panel. Keep multi-select, show result counts and update as choices change. Avoid an Apply step and nested menus.

- **Gear.** Keep slot, situation, rank, binding, Hide worse than owned and ownership. Ownership includes All, Missing, Owned, Equipped, Bags and Bank. The paper doll is a single-slot shortcut. Keep multi-slot filtering, empty slots and a way to return to all slots without opening a second paper doll.

- **Where to get it.** Keep source type, zone, cost, vendor and reputation where supported. Match the chosen conditions on a real acquisition path. Never combine the vendor from one path with the price from another.

- **View-specific choices.** Keep all eleven published Pre-Raid filter types. In Tier 1 show the applicable ownership, hide, slot, source, zone and reputation controls. Keep raid, dungeon and tier set groupings. Leveling keeps recommendation categories and activity views. Wishlist retains spec and class scope. Enhancements retains type, build and applied or missing state.

- **Applied choices.** Leave a compact, removable summary next to the result count even when the panel is closed. Show the full set on demand if it wraps. Keep query scope explicit. Match names, IDs and links consistently. Clear individual choices or all list filters without changing the selected spec, tier, publisher or outfit. Offer a direct way out of empty results.

## Prove it with real tasks

Select Ring 2, choose Missing and Vendor, then close Filters. Rings, Missing and Vendor stay visible. Clear Vendor to see other sources. Open a candidate, compare both rings and return to the same rows with the selection, filters, scroll and worn copy intact. A better legal pair may replace Ring 1. Name the actual change.

Test Tier 1 with a long outfit name, multiple purposes, active filters, grouped results, personal calculations in progress and Details open. Repeat with every supported equipment slot, the minimum window, both densities, long names and high UI scale. Give the list space first. Use an in-frame page on narrow windows. Never shrink away the reason for a result.

Before retiring any control, record its existing behavior, proposed location, supported views, disabled state, shortcut and successful replay. Demonstrate every distinct action from the complete window. Keep a control if the proposed replacement loses a capability or buries a frequent task.

# Details and hover

**Name the item, the change and the next step.** Put the worn reference, upgrade or loss, relevant purpose, decisive stat cap or set condition, source and current blocker in the first view. State if a result uses an explicitly chosen item. Show the alternate path, recipe chain, set effects, stat deltas and publisher evidence below. Do not require Alt to discover a penalty.

On Soulforge Bracers show Equipped and the verified guide rating separately. If Spike Crested Bracers win, name the reason and whether the set bonus survives. Show an effect only where supported. Never call a worn item a downgrade against itself.

Use the same advice in a short tooltip. Alt expands the comparison, references and exceptions. Keep the original item text, link actions and comparison tips intact. Show known facts immediately, explain pending or unavailable facts once, clear recycled rows and update a stationary pointer. Honor category settings and existing badge rules.

# Account for every feature

- Map each old control to its proposed home and prove it works. Cover all 28 specs, purposes, levels, published sets, alternatives, stat priorities, independent publishers, Top 3, Available now, Best upgrade, Compare, full My Gear, preparation, cancellation and resume.

- Cover raids, bosses, dungeons, reputation, New this tier, tokens, set progress, all ownership states, Hide, Missing, Wishlist, quest steps, map or waypoint actions, Pre-Raid enchants and consumables, stock and buffs, Settings, minimap, slash commands, feedback and errors.

- Check worn gear, flyouts and native set changes, inspect, native bags and banks, live and cached Baganator, supported guild storage, vendors including Pix and Buyback, auctions, trade, mail, professions, quests, loot, rolls, reward notices, chat, action buttons, dressing room and standard third-party item tips. Record unsupported host limits and the fallback.

# Proposed usability checks

Measure visible controls, clicks, nesting depth and readable item count before and after on the same tasks. Aim for two rows of primary controls, six readable items at 1160 × 660 and four at 1020 × 560. Target two clicks from Ring 2 to a candidate on wide screens, three on narrow screens. Show the source without an extra click. No nested menus on common paths.

Review both densities, UI scale extremes, long names, item quality contrast, color-independent cues, keyboard and Escape behavior, screen edges, empty and failed states, combat and focus after refresh. Reuse the 27-state interaction audit, add every changed path and inject wrong actions, clipped controls and stale data. Compare actual rendered examples and solicit player verification of the native appearance. Geometry alone cannot establish readability.

# Soulforge, missing records and gear data quality

The addon should distinguish a publisher’s recommendation, a confirmed way to get the item, access for this character and a reliable comparison. Each needs its own evidence. Show what is useful even when one answer is missing.

# Start with the two Soulforge Helms

**Soulforge Helm 22091.** The [reviewed reward record](https://github.com/codecrete-ross/BigBisList/blob/3a8c6f9e669aa16f806b0abd9c70d3c1e2272d8d/data/canonical/forever/guide_source_reviews.json#L119) lists this helm and Soulforge Breastplate 22089 as guaranteed rewards from [Saving the Best for Last](https://questing.wiki/wow-forever/quests/9002/). It applies to Alliance Paladins at level 58 or higher after Back to the Beginning, quest 8997.

For a character ready to turn in, lead with “Take Lightforge Helm and Lightforge Breastplate to Deliana in Ironforge (43.5, 52.6). Both pieces will be consumed.” Show the two rewards. If the player is earlier in the chain, name the next unfinished step. When the game cannot tell us their progress, show the requirement and leave readiness open.

**Soulforge Helm 226997.** This [separate item](https://github.com/codecrete-ross/BigBisList/blob/3a8c6f9e669aa16f806b0abd9c70d3c1e2272d8d/data/canonical/forever/comparison_item_stats.json#L217571) belongs to a different set. Preserve the distinction between sets 516 and 1673. Research its own acquisition independently. Never copy quest 9002 across by name.

Neither helm has a direct published Tier 1 claim in the installed snapshot. The exact link behind the report is unknown. Reproduce both versions through list, search, outfit, Details, My Gear, Compare, Wishlist and external links where available. Test eligible and ineligible characters before declaring the symptom fixed.

# Where verified information gets lost

The [general generator](https://github.com/codecrete-ross/BigBisList/blob/3a8c6f9e669aa16f806b0abd9c70d3c1e2272d8d/tools/generate_lua.py#L577-L598) reads manual reviews as well as standard routes. The [raid import](https://github.com/codecrete-ross/BigBisList/blob/3a8c6f9e669aa16f806b0abd9c70d3c1e2272d8d/tools/forever_raid_guides.py#L455-L484) reads one catalog and requires a matching link in a current guide. The [runtime lookup](https://github.com/codecrete-ross/BigBisList/blob/3a8c6f9e669aa16f806b0abd9c70d3c1e2272d8d/DataIndex.lua#L7576-L7606) can prefer a provisional route over a verified earlier one. These are broad omissions to test separately from the reported helm.

**Proposed correction.** Compile one searchable set of acquisition paths offline. Join exact item links, variants and the reward, crafting spell, NPC, object or encounter that grants them. Deduplicate identical paths. Preserve alternative paths with their own requirements, evidence, dates, build and availability. Revisit the nine manual overlaps, including Soulforge Breastplate and Blackstone Ring.

Carry a verified older path forward when it still applies. Keep it out of New this tier. A recent guide mention can suggest where to look. Confirm grants from authoritative Forever evidence or independent corroboration. Do not promote a claim merely because two pages copy the same source.

# What the thirteen unreadable records mean

The [build 71619 export through hotfix 115258](https://github.com/codecrete-ross/BigBisList/blob/3a8c6f9e669aa16f806b0abd9c70d3c1e2272d8d/data/raw/client/forever/runtime-compatibility-71619.json#L2551-L2606) records 13 unreadable rows across 11 tables. The evidence gives counts by table. It does not identify their contents or the affected item IDs.

- **Item identity and stats** — one Item and one ItemSparse row.

- **Item effects and their links** — two ItemEffect and two ItemXItemEffect rows.

- **Skills and spells** — one SkillLineAbility row and one each in Spell, SpellName, SpellCategories, SpellCooldowns, SpellEffect and SpellMisc.

An item, its stats, linked effects, recipe or cooldown could be incomplete. Several rows may describe the same dependency. There is no evidence that thirteen items are absent or that Soulforge is among them. The incomplete export prevented wholesale replacement of the raid data from 71427. The scoped review checked 298 progression identities and 120 items used for native comparisons.

**Recovery.** Recheck the live build, then repeat two independent extractions with matching supported tools, public client data and verified hotfixes. Reconcile each table, trace the changed dependencies to actual items and recommendations, and rerun on later data until the missing records can be accounted for. Keep a full export incomplete while any rows remain unreadable.

Use current, independently proven facts where sufficient. Keep prior verified facts only where continued applicability is proved. Isolate unresolved effects and withhold unsafe verdicts. Recheck the items requiring live stats, Balance fallback, Purification timing and changed haste effects. Never assign invented values or claim complete support.

# Completion checks

At the installed baseline, 5,291 Tier 1 claims cover 1,403 identities. Recorded grants cover 119 earlier identities plus 51 corroborated drops. That is the addon’s evidence coverage. Audit every identity, all 84 publisher and spec combinations, 76 outfits including five partials, 24 Method gaps and 111 held source issues. Report the before and after counts, remaining gaps and reason for each hold.

Extend the audit through Leveling, Pre-Raid, dungeons, raids, world drops, PvP, professions, reputation, vendors, quests, token exchanges, enchants and consumables. Check locations, currencies, stock, prerequisites, faction, class, costs, set thresholds and effect conditions. Prefer the shortest verified next step for this character. Never imply affordability is required to compare.

Test both Justice chests 280941 and 280928, token 279025, reused ID 228166, duplicate rings, weapon combinations, suffixes, enchants, caps and late unique restrictions. Require zero leaked ranks, badges, eligible targets and set credits from unconfirmed claims. Keep verified personal comparisons available independently. Confirm valid results survive source-only changes without repeat scoring.

# Public release checks and automatic guide updates

A release is successful when a player gets the intended version through CurseForge, with useful, accurate advice. Track source readiness, installed files, gameplay acceptance, public qualification, publication and the first automatic update separately.

# Close the current release gaps

The [last hosted check](https://github.com/codecrete-ross/BigBisList/actions/runs/51265175303) passed the local decision with 15 timing diagnostics and failed strict qualification. The [gameplay receipt](https://github.com/codecrete-ross/BigBisList/blob/3a8c6f9e669aa16f806b0abd9c70d3c1e2272d8d/data/canonical/forever/live_acceptance.json) is pending. Open a release checklist against the latest shared source and assign every unresolved check an owner, evidence and exit condition.

**Time to useful content.** Archived tests restored 18 rows at scroll offset 505 with zero repeat scoring. The window appeared in 16.7 ms. Correct rows took 383.3 ms at 60 FPS against a 100 ms target. At 20 FPS, the first correct cold Band badge took 4.75 seconds in native bags and 6.15 seconds in Baganator. Those measurements describe simulated draws. They do not measure a blank tooltip or live gameplay.

Measure readiness, queue time, first correct text and badge, first actionable Details, complete persistence, reload cost and frame spikes separately. Prioritize the hovered item and visible rows. Reuse completed and in-flight work. Test when multiple views show the same item. Address the slow work and keep public thresholds intact.

Preserve 0.5 ms closed or combat and 2 ms ordinary open frame budgets. Limit adaptive work to eligible tasks. Passive lists and the compact paper doll must issue zero comparison requests, jobs, scores or writes. Draw valid saved results and confirmed no-badge decisions on the first eligible frame. Reuse unchanged scores through reload, relog, theme and route changes.

Exercise 20, 60 and 144 FPS, native and live or cached Baganator, cold, warm, partial, damaged, invalidated and repopulated histories. Include held hovers, failed facts, combat and interrupted preparation. Require one final reconciliation per completed set swap, zero intermediate scans and ten settled minutes without recurring work. Measure memory and saved size on comparable histories.

**Coverage.** The [connected test model](https://github.com/codecrete-ross/BigBisList/blob/3a8c6f9e669aa16f806b0abd9c70d3c1e2272d8d/tools/forever_regression.py#L31-L38) lists six pending groups. Cover Compare across contexts, settings and collections, storage and tooltip hosts, saved focus through failures or combat, recycled controls and event order, and the remaining auction workflows. Close additional history and fixture obligations too. Replace each pending entry only with executed evidence. Finish public statement, branch, UI and host checks. Keep exhaustive work independent of local installation.

**Leveling.** Comparing the installed source with the [reviewed 0.15.x baseline](https://github.com/codecrete-ross/BigBisList/blob/3a8c6f9e669aa16f806b0abd9c70d3c1e2272d8d/tools/forever_prerelease.py#L10-L74) gives 4,500 uncovered combinations and 1,660 pending items. Of these, 1,052 combinations are new or reopened and 1,418 item reviews differ. Resolve the changes with evidence. Check strict Pre-Raid and scoring, all publishers, all affected winners and unchanged Wednesday winners. Follow the actual target version’s rules. Never quietly move the reference or drop a failing case.

# Make guide updates reach players

**Fix the current gap.** The [collector](https://github.com/codecrete-ross/BigBisList/blob/3a8c6f9e669aa16f806b0abd9c70d3c1e2272d8d/tools/forever_collector.py#L231-L278) can count guide and enhancement changes while the [publisher](https://github.com/codecrete-ross/BigBisList/blob/3a8c6f9e669aa16f806b0abd9c70d3c1e2272d8d/tools/forever_publication.py#L91-L125) still sees no catalog or facts patch. Pass verified recommendation changes through collection, development integration, generation and release even when every item ID stays the same.

1. Keep the existing daily 9:25 a.m. Pacific check and full Wednesday run. Recover missed cycles. Lock once, limit provider requests, preserve checkpoints and recheck provider revisions, source links, client builds and effects. Respect supported intake methods. Isolate missing pages or changed formats.

2. Compare what players see by publisher, spec, purpose, phase and exact item. Include grade, order, alternatives, outfit, conditions, source, approved provisional discoveries, availability, enchants and consumables. Keep the last good section on conflicts or failed intake. Ship independent verified changes together. Retain the reason and next retry for held changes.

3. Rebuild the affected catalogs, indexes and Guide packs. Verify semantic changes, advice, eligibility and visible rows. Recheck integration before a fast-forward. Regenerate after a branch advance. Use a narrow [data allowlist](https://github.com/codecrete-ross/BigBisList/blob/3a8c6f9e669aa16f806b0abd9c70d3c1e2272d8d/tools/forever_release.py#L17-L33) covering reviewed guide inputs and generated enhancement output. Keep producers, policy, mechanics, runtime and compatibility changes on the gameplay path.

4. Generate a single data patch from the current published main baseline on any day with verified player-facing changes. Skip date, formatting, duplicate or evidence-only changes. Run strict FullData with the accepted baseline, create or resume the checked pull request, verify the merged commit, and publish and verify its numeric tag, notes and CurseForge file.

5. Rehearse in isolation with a grade-only edit, reordered outfit, changed quest, enhancement, partial provider outage, ambiguous removal, unchanged Wednesday, interrupted upload, moving branch, explicit disablement, failed checks, restart after merge or tag and a second genuine change just after release. Require no repeated version, tag or announcement. Report meaningful failures and releases.

# Deliver the first release

Use one exact package. Run Mac and hosted functional checks in parallel on free standard public runners using validated Guide reuse and isolated timing. At installation, verify the live build and prior files, rehearse rollback, install to G, then independently read back every file and the Camelot TOC as the ordinary player. Keep a rollback copy. Avoid all live save edits.

Have the player verify the eleven [gameplay checks](https://github.com/codecrete-ross/BigBisList/blob/3a8c6f9e669aa16f806b0abd9c70d3c1e2272d8d/tools/forever.py#L25-L26), measured startup and first open, appearance, search, real tooltips, native double clicks and swaps. Bind the receipt to the exact digest. Repair failures and renew acceptance when the accepted artifact changes.

Follow the [release playbook](https://github.com/codecrete-ross/BigBisList/blob/3a8c6f9e669aa16f806b0abd9c70d3c1e2272d8d/docs/internal/release-process.md#L85-L117) from a clean commit with full history. Verify version, README, changelog, generated notes, CurseForge metadata, package contents and load order. Require strict public FullData and successful branch checks. Obtain explicit first-launch approval before releasing from main.

Verify GitHub and automatic CurseForge ingestion. Only after accepted gameplay, strict results, main, published tag and digest agree may FOREVER_LIVE_BASELINE_TAG and FOREVER_DATA_AUTO_RELEASE activate. Honor later disablement. Verify the first real changed cycle separately. A rehearsal proves readiness only.
