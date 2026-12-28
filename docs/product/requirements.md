# Forever feature requirements

[Product definition](README.md) · [Review guide](review.md) · [Dated audit](baseline.md) · [Proposed work](tasks/plan.md)

These are target behaviors. A passing case or an old approval does not establish that a version currently meets them. Preserve the full approved examples and scope behind each entry. Each ID stays fixed as the implementation changes. Add IDs for new jobs and mark a replacement explicitly if one is retired.

Read these checks with the [surviving commitments](decisions.md) and [Phase 1 challenges](tasks/challenges.md). The examples set a minimum. Earlier material conditions still apply unless a recorded decision specifically replaces them. Resolve conflicts before accepting work. Link the complete rule, check and reference at one commit.

## Find a task

| Area | Checks | Responsible role |
| --- | --- | --- |
| Product | [F01 Drop decisions](#f01) · [F02 Existing tasks](#f02) · [F46 Requirement changes](#f46) | Product owner and independent reviewer |
| Character | [F52 Set lifecycle](#f52) · [F03 Reference gear](#f03) · [F04 Phase and level](#f04) · [F05 Future gear](#f05) · [F06 Spec eligibility](#f06) | Character and eligibility owner |
| Guides | [F07 Rankings](#f07) · [F08 Outfits](#f08) · [F09 Pre-Raid](#f09) · [F10 Rank colors](#f10) | Published guide owner |
| Discovery | [F56 Run targets](#f56) · [F11 Relevant gear](#f11) · [F12 Exact lookup](#f12) · [F13 Filters and sorting](#f13) · [F14 Planning](#f14) · [F49 Restrictions](#f49) | Gear list owner |
| Advice | [F53 Copies and offers](#f53) · [F15 Weapon pairs](#f15) · [F16 Paired slots](#f16) · [F17 Wear or acquire](#f17) · [F18 Tradeoffs](#f18) · [F19 Sets and effects](#f19) · [F20 Inspectors](#f20) · [F21 Automatic checks](#f21) | Comparison owner |
| Badges | [F54 Item surfaces](#f54) · [F22 Bag upgrades](#f22) · [F23 Physical copies](#f23) | Inventory and host owner |
| Sources | [F50 Rewards](#f50) · [F51 Directions](#f51) · [F24 Drop sources](#f24) · [F25 Access](#f25) · [F26 Components](#f26) · [F27 Stats](#f27) · [F28 Client evidence](#f28) | Item data owner |
| Preparation | [F29 Enchants](#f29) · [F30 Consumables](#f30) · [F31 Recipes](#f31) | Enhancement owner |
| Workspace | [F32 Equipped pane](#f32) · [F33 First use](#f33) · [F34 Keyboard and recovery](#f34) · [F35 Wishlist](#f35) · [F36 Settings and help](#f36) | Interface owner |
| State | [F37 Ownership](#f37) · [F38 Saved work](#f38) · [F39 Response time](#f39) · [F40 Frame cost](#f40) | Runtime and persistence owner |
| Updates | [F41 Source changes](#f41) · [F42 Merge safety](#f42) · [F43 Stable tests](#f43) · [F44 Publishing](#f44) | Guide update owner |
| Release | [F45 Delivery](#f45) | Release owner |
| Support | [F55 Coverage](#f55) · [F47 Private diagnostics](#f47) · [F48 Handoffs](#f48) | Verification and integration owner |

## Reading the references

Each reference points to the approved text in one of the two December 27 archives. For example, M1 is the first block after the main title. The numbers count paragraphs, headings, captions, cross-references and complete tables separated by blank lines in each original document. They include context as well as requirements. Private previews are represented by their captions. No reference authorizes delivery. M, I, T, W and R cover Plan 41. The history index also covers earlier decisions. The number of references says nothing about completeness.

| Prefix | Archived text | Blocks |
| --- | --- | --- |
| M | [Gear advice and guide updates](../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md) | 1–41 |
| I | [Items, comparisons, badges and UI](../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md#plan-41--item-evidence-comparisons-badges-and-ui-checks) | 1–47 |
| T | [Tests and release](../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md#plan-41--tests-that-survive-guide-updates-and-release-checks) | 1–29 |
| W | [One gear window](../internal/approved-plans/41-one-gear-window-for-every-phase.md) | 1–30 |
| R | [Recommendation criteria](../internal/approved-plans/41-one-gear-window-for-every-phase.md#how-a-gear-recommendation-earns-its-place) | 1–26 |

Use the affected role with the [module map](../internal/agent-governance.md). The reference to a role identifies responsibility. The [pause](../internal/approved-plans/status.md) remains in effect.

## Product

### F01

**Decide what to do with a drop.** A current feature index must define equip, keep, obtain and prepare for a Forever character. Every screen must answer the same question the same way.

**Check.** Give a new reviewer a drop and no instructions. They should predict what is compared and identify the next action. Reject a spec change that silently changes the reference set. For an item the player cannot use, return the reason and a sensible next action. Check that browsing another spec does not change the active reference.

Approved sections · [M1] · [M2] · [M7] · [M14] · [I1] · [I3] · [W1] · [R1]

### F02

**Preserve the existing jobs.** A phase may change data and eligibility. The player keeps access to equipment, multi-slot filtering, enchants, consumables, Wishlist and comparison.

**Check.** From Head plus Wrist move through all six phase directions and return from preparation. Fail a missing task, a lost choice or silent reuse of a level 60 recommendation at level 49.

Approved sections · [M5] · [I42] · [W2] · [W3] · [W4] · [W7] · [W12] · [W15] · [W19] · [W25] · [R9] · [R10] · [R20] · [R24] · [R25]

### F46

**Change a requirement deliberately.** Every feature has a named responsibility, a current rule, a positive and negative example, and evidence of the first and final answer on an exact candidate. Record a superseded rule and its reason.

**Check.** Trace a proposed edit through every affected task. Reject an obsolete test protecting a lost workflow. Keep history immutable and explicitly record any removed capability. An independent reviewer must find and complete the task without coaching. Delete one condition while keeping the paragraph link, then change just a Page check. Stop both through the discrepancy procedure. Require a matched, independently reviewed repair.

**Ongoing review.** Apply [G7](tasks/feedback.md) from planning through later feedback. Record the finding, authority and affected work. Keep active guidance, examples and tests consistent. Reopen unsupported prior passes. Require independent proof of the correction and a prevention check for significant escaped defects. A routine clarification that preserves intent can proceed within existing authority.

Approved sections · [M26] · [M38] · [M39] · [M40] · [M41] · [I2] · [I3] · [I10] · [I13] · [T10] · [W6] · [W23] · [W29] · [W30] · [R15] · [R23]

## Character

### F03

**Choose spec and reference gear.** Distinguish active character, alternate spec, guide build, purpose and preview. Use current confirmed equipment for the active spec. For another spec prefer its explicit verified association, then its last complete verified worn set. Name the reference and withhold personal advice if it is missing.

**Check.** Hover before opening the window. Supply, delete and invalidate a real Protection set. Require a preview without it and recomputed advice with it. Include hunter ammo and quiver facts where relevant. Require player-discoverable association and clearing under F52.

Approved sections · [M4] · [M16] · [I4] · [I27] · [I28] · [R3]

### F04

**See the right phase and level.** Show Live only for a supported unlock time and region. Keep browsing, actual eligibility and selected level separate. Treat unknown live status honestly.

**Check.** Check either side of the unlock, an open window, missing clock, other regions and relog. Browsing an earlier phase must not relabel it as live or change worn advice.

Approved sections · [M12] · [M23] · [I45] · [R11] · [R12] · [R24]

### F05

**Plan a future upgrade.** Show first usable level, current route restrictions, expected longevity and alternatives by class, faction, race and activity. A future item is a preview.

**Check.** Check real level boundaries, an earlier obtainable substitute and a gated route. Independently resolve new or reopened cases. Reject treating the historical exception as automatic coverage.

Approved sections · [R3] · [R11]

### F06

**Use a recommendation for the right spec.** Keep class restrictions and build-specific talent and effect support explicit. A weight model from another phase must be identified and justified.

**Check.** Verify complete equipped examples for all 28 profiles with supported talents, selected purpose, one gain, a downgrade and a refused unsupported claim. Never substitute a nearby model silently. Start with all nine classes and 28 specs across 1–9, 10–19, 20–39, 40–59 and 60 Pre-Raid. Expand those 140 contexts by talent build, activity, purpose and each supported tier. Include Solo, +2-level Damage or Threat, Survivability, Sustain and Throughput as applicable. Prove each selection uses its own legal owned optimum.

Approved sections · [I31] · [R3]

## Guides

### F07

**Read a publisher’s ranking.** Show one publisher, build, purpose and slot at a time. Preserve its actual ranks, ties and qualifiers. A combined view must label each standing.

**Check.** Verify the same variant across list, gear, Details, Wishlist and hover. Keep both standings available. Removing a conflicting alternate must never renumber the rest.

Approved sections · [M21] · [I6] · [I44] · [R21]

### F08

**Read an entire outfit.** Preserve independent publishers and sets. Label partial coverage, alternatives, unranked choices and missing sections. Do not assign individual ranks from an outfit alone.

**Check.** Inspect every required slot, both hands, pairs and conditions with one partial and one complete outfit per available source. A source gap must not silently select Wowhead.

Approved sections · [I6] · [R11]

### F09

**Understand Pre-Raid coverage.** Show the origin of a public grade and distinguish comparison sources from selectable guides. Preserve useful, independent recommendations and hold malformed entries.

**Check.** Check the held chest and shoulder pair stays out of the wrong slot. A selector must describe the real support for that phase. Keep source coverage differences visible. Do not silently substitute another publisher.

Approved sections · [I6]

### F10

**Recognize rank and item quality.** Color the grade separately from the name. BiS is orange, Near or Alternative BiS purple, Great blue, Good green and Option white. Keep text, ties and unfamiliar labels readable.

**Check.** Check each grade and unknown text on recycled, selected and disabled rows, gear, outfits, Wishlist, Details, Compare and both tooltip types. Never infer quality from grade.

Approved sections · [M5] · [M12] · [M22] · [I43] · [I44]

## Discovery

### F11

**Find worthwhile gear without scrolling through everything.** Every default row needs a reason for this character. Screen unlisted items. Surface supported gains, partners, thresholds and alternatives. Separate unresolved possibilities and acquisition components.

**Check.** Use a complete outfit. Seed an unranked upgrade, a set enabler, a legal sidegrade and unusable loot. Reject both a hidden gain and a default row justified only by a route. Reconcile every omission against F55. A missing result hidden before screening is still a failure.

Approved sections · [I23] · [W5] · [W8] · [W9] · [W10] · [W11] · [W18] · [W24] · [R2] · [R4] · [R5] · [R6] · [R16] · [R17] · [R18] · [R26]

### F12

**Locate an exact item or exclusion.** Name, item ID and link search must find cataloged items outside the current spec and filters. Explain exclusion, source, variant and which filter to clear.

**Check.** Repeat across phases, incompatible slots, collapsed sections and full links. A valid ID returns a reason or record without clearing the saved work. A genuinely absent variant cannot borrow another item’s facts.

Approved sections · [W18] · [R8] · [R26]

### F13

**Filter, sort and return.** Expose all active filters and scopes including slots, availability, ownership, zone, faction, reputation, source, grade, tradeability, level and longevity. Preserve local choices and reset exactly what the command says.

**Check.** Compare independent membership and visible counts before and after grouping, Top 3, personal sort, exact search, clear, Back and relog. A collapsed or hidden match needs a discoverable route.

Approved sections · [I42] · [W3] · [W19] · [W25] · [R11] · [R12] · [R20] · [R25]

### F14

**Make a shopping or upgrade plan.** Distinguish upgrades to wear now, missing targets to pursue and future options. Rank the next action by named purpose and usable route, with blockers visible.

**Check.** Give a reviewer one bag upgrade, a future improvement, a bank item and a vendor goal. They must identify what to wear and what to pursue without counting already owned copies as missing. Fix the purpose, time available, eligibility and currency before judging the proposed ordering. A bank alternative is not a purchase.

Approved sections · [I42]

### F49

**Explain why an item is unusable.** Check equipment restrictions before deferring work for an unknown effect. Keep the item in search and All loot with the most decisive reason. Separate a missing effect from inability to equip the item.

**Check.** Check bow versus Paladin, plate versus cloth-only class, shields and both hand positions. For a valid class retain the effect warning. For an incompatible one require the restriction first. Recheck special cases on independent build evidence. A new effect may change a legal item’s value. It cannot by itself make a prohibited weapon usable. Distinguish equipment law from recommendation policy. Across eight body slots require Mail through 39 and Plate from 40 for Protection Warriors and Paladins, Leather for Feral tanks. From 40 a legal Mail alternative earns Threat-only advice at both ≥12 points and ≥30% over resolved best legal owned Plate, a gain over current gear and no Defense warning. Never give this exception default tank rank, equip arrow or universal Best reward. Test both thresholds just below and at the limit, absent Plate, 39→40, cloaks, shields, jewelry, weapons, relics, worn facts, packed lists and saved advice. Keep a legal but discouraged piece inspectable.

Approved sections · [I23] · [I31] · [W5] · [W11] · [R4] · [R5] · [R8] · [R17]

## Advice

### F15

**See the complete weapon change.** Name every piece entering and leaving a legal setup on either hover. Verify the partner and its location. Never turn an incomplete alternate-spec setup into a personal upgrade.

**Check.** Ret gets its own verdict first. No verified Protection set yields a labeled possibility without a mark. Supply the set, remove the partner, put it in bank and change talents. Check both directions on both bag hosts.

Approved sections · [M1] · [M4] · [M9] · [M15] · [M17] · [M29] · [M32] · [I4] · [I11] · [I26] · [I28] · [I29] · [I30] · [W1] · [W13] · [W20] · [W24] · [W26]

### F16

**Choose which ring, trinket or paired item comes off.** Preserve legal order, exact arithmetic, unique rules, equipped slots and best combinations. A highlighted slot is a reference. It need not be the replacement.

**Check.** Require exact identity and unrounded change, including reversed order and interrupted work. A stronger Ring 2 must survive a Ring 1 gain. Reject a wrong replacement that rounds to the same score.

Approved sections · [M4] · [M33] · [I29] · [I30] · [I31] · [W26] · [R7] · [R18]

### F17

**Tell wear now from worth acquiring.** Show separately how the change compares with current equipment and with the best set already owned. Name bag, bank or partner requirements and the exact slot.

**Check.** Use current, bag, bank and new alternatives in both orders. A gain over worn gear remains visible even if acquisition adds nothing. A bank-only action must not masquerade as equip now. Use F53 to distinguish an extra offer from the selected held copy. Name a stronger owned option even when it is filtered out.

Approved sections · [M17] · [I27] · [I29] · [W20]

### F18

**Understand tradeoffs and caps.** Name purpose, reference set, signed change, material cost and uncertainty. Do not collapse Survival and Threat. Evaluate permanent Defense, hit, expertise and talent caps on the complete result. Use matching published numbers only within their stated conditions. Trace author, date, units, conversion, talents, target, rotation, equipment and caps to the shipped result. Priority order cannot supply exchange rates. For missing numbers require a matched reproducible simulation, measurement or documented role formula. Identify shared authors and simulators.

**Check.** Cross-check both purposes without rounding first. Test 440 to 430 with temporary Defense, a hit cap crossing, a competing talent choice and conflicting effects. Reject a confident win from unsupported weights. For every confident mixed-stat scope in F06 reserve exact competing swaps outside calibration. Derive expected winners independently from applicable evidence, in both directions, with ties, build reversals and paired swaps. Verify cold and restored visible advice and marks. Break a coefficient without changing any published rank. A clear wrong winner must fail even if labeled possible. Missing evidence blocks confidence and a missing required example fails verification. Repeat on Wednesdays even if unchanged, and on local prerelease and public candidates.

Approved sections · [I29] · [I31] · [W26] · [R7]

### F19

**Protect a set bonus or useful effect.** Check exact set family, count, piece identity and permanent or timed effects. Show the material loss without Alt. Keep uncertain costs visible even when the base item is known.

**Check.** Cross each threshold both ways with and without a mixed family. Keep an unchanged count unchanged. Require one clear compact warning. Check an unsupported effect never silently becomes zero.

Approved sections · [M11] · [I21] · [I31] · [R5] · [R7]

### F20

**Trust Details, Compare and tooltips.** Present the same item, chosen build, slot, partner, baseline and reason across compact and expanded tips, clicked links, Details, Compare and the list. Show precise missing information.

**Check.** Test hover, Alt, hide, item rebinding, stale callbacks, inspected gear, return and relog. Compare the first useful text, complete stable text and independently expected changed items. Fail a late wrong first answer.

Approved sections · [M29] · [W20] · [R21]

### F21

**See and control automatic checks.** A confirmed character or equipment change starts or resumes the appropriate assessment independently of browsing. Screen the eligible scope and evaluate plausible gains, including offscreen ones, with priority for worn, hovered, selected and visible items. Explicitly opening an item, external hover or Compare may request that decision. Share in-flight answers. Passive gear browsing can read and reprioritize existing work only. Opening Enchants requests the separate assessment in F29. Optional Compare remaining must describe its scope, progress, cancel and resume. No automatic equip. Track every requested purpose separately. A resolved loss for one purpose and a held answer for another leave the item partially checked.

**Check.** Give a reviewer the goal alone. They must predict the action, cancel safely and resume. Account for every scoped identity as compared, waiting for a specific event, held for a named unresolved fact, excluded or a component. Keep failed and interrupted attempts separately visible until resolved. On a cold idle character require zero new gear comparison requests, jobs, scores and writes from opening a passive gear list, changing the viewed phase or filters, internal reference hover, focus, drawing, scrolling, expanding, restoring or reading the doll. Repeat with an independent producer, isolating its work. An unseen gain must surface without an optional batch. Include a failed lookup and an interrupted evaluation. Neither earns completion credit. Seed an unranked Survival loss with a pending Threat gain. Interrupt and relog. Require one identity, visible partial status and a remaining purpose until the late fact brings the Threat gain to the default list and the qualifying mark to its actual copy.

Approved sections · [I41] · [W10] · [W21] · [R6] · [R14]

## Badges

### F22

**Recognize a real gain in a bag.** Require an exact accessible owned copy in a legal best-owned improvement over the named reference for a supported active or configured second spec. Require a verified set for that spec and the correct purpose. Browsing, a weaker gain over worn, a bank-only dependency, unreadable variant, absent partner, policy exception or uncertainty that could reverse the decision cannot earn a personal arrow. Guide interest stays separate. A disputed route alone cannot erase an earned gain.

**Check.** Use an independently positive bag and the old negative bag. Require every eligible gain, a no-gain control and an unsupported case. An empty bag of badges is never sufficient proof. In one purpose give mutually exclusive bag rings A and B +5 and +7 vs equipped. Show A −2 vs B, B best owned and only B marked. Remove B, require A, restore B, require only B. Repeat with a stronger verified bank alternative, the other purpose, no verified second set and a disputed source. Check before any hover or open and again after rebinding.

Approved sections · [M20] · [M32] · [I5] · [I11] · [I34] · [I35]

### F23

**Keep the icon attached to the right copy.** Account for each actual visible location, callback, identity, pending cause, corner conflict and on-screen glyph on native and Baganator views. Recover when facts arrive.

**Check.** Check bank and live or cached copies, delayed item info, moving stacks, recycled buttons, simultaneous consumers, post-combat, relog, host disabled and source-only changes. Independently enumerate locations even when a callback is absent.

Approved sections · [M19] · [I13] · [I33] · [I36] · [I37] · [I38]

## Sources

### F24

**Know where a drop comes from.** Accept explicit, uncontested Wowhead evidence for the exact Forever item at the precision supplied. A multi-boss drop is useful. Do not imply a named boss, personal access or direct loot from area alone.

**Check.** Compare original cell, normalized fields, generated record and every player surface. Show Scholomance and multiple bosses once. Keep the area if a named boss is disputed. Never erase a verified alternative.

Approved sections · [M3] · [M10] · [M11] · [M18] · [M28] · [M32] · [I7] · [I11] · [I14] · [I15] · [I17] · [I18] · [I20]

### F25

**Separate the route from access.** State which drop, quest, vendor, craft, container or exchange grants the item. Preserve faction, gates, starter, prerequisites, standing, cost and viable alternatives. Claims and access are independent.

**Check.** Exercise both factions on quest item 13965 and vendors for 19325. Verify a cost and unconfirmed seller separately. Unknown eligibility must not pass Available now. Preserve a valid alternate when another route changes. Give eligible seller A a cost of 100 and ineligible B a cost of 75. With 75 in the wallet neither is actionable. At 100 only A qualifies. Reverse faction or standing and expire the cheap route. Verify the same complete route on the row, filter, Details and next step. Never combine the best fields from different branches.

Approved sections · [I7] · [I16] · [I18]

### F26

**Find a token or component without confusing it with gear.** Keep tokens, quest starters and materials out of default ranked gear. An evidenced exchange establishes a route. Verify actual receipt before crediting ownership, and actual equipment before granting a worn bonus. Neither a token nor a completed exchange is evidence of direct loot.

**Check.** Test 279025, 280928 and 280941, ambiguous turn-ins and same-name variations. Search finds the component and cost. Equipping a token must never be suggested. Check an unspent token, a proven exchange, a completed turn-in, a received piece and the worn piece separately.

Approved sections · [I16]

### F27

**Use exact stats, including late or missing data.** Resolve build, variant, random suffix, enchant, armor, shield block, item versus required level, attributes, set and effects independently. Preserve verified partial information and retry late facts.

**Check.** Independently check Deathbone 14624 against 228000, a random variant, a contradictory value, a late native response and an unsupported effect. A missing field cannot erase a known source, grade or base stat.

Approved sections · [M3] · [M10] · [M11] · [M18] · [M28] · [M33] · [I15] · [I19] · [I21] · [I22] · [I23] · [I24]

### F28

**Know which build supports the evidence.** Tie every field to the correct live or archived build and hotfix. Bound affected joins explicitly. Do not guess which items inaccessible database rows represent.

**Check.** Require independent extraction, row identity where available, hotfix sequence, field-specific joins and scope. Resolve target alignment and pending acceptance before public claims. Preserve the historical failure if IDs remain unknown. Keep the 71037 release reference, 71139 winner examples, 71619 installation evidence, preview and any successor distinct. Re-prove a scope on the target or independently demonstrate unchanged inputs, mechanics, formulas, APIs and outcomes for every transferred claim. Inject a changed hotfix or talent under an unchanged item ID. Reject the transfer. Matching numerical code alone cannot validate the model.

Approved sections · [I25]

## Preparation

### F29

**Check enchants on worn or planned gear.** Access Enchants from any phase. Opening it automatically evaluates visible slots first, reuses valid results and prepares remaining slots within budget. Show current, missing and improved options, slot, eligibility, spec and purpose. Identify Pre-Raid-only references. Preserve supported socket or gem checks separately.

**Check.** Find a missing Wrist enchant with Head also selected. Check an already satisfied choice and an ineligible item. A leveling character must not inherit an endgame recommendation. Check gem advice only where the exact Forever item and client support it. Select an enchanted worn bracer and a bare planned replacement. Reverse them. Name the exact target, existing enchant, eligibility, missing improvement, cost and materials. Never borrow satisfaction from the other copy. Compare on that same item with the old enchant removed, all other pieces retained, caps and permanent versus temporary effects respected. Test an acceptable alternative. Contrast a cold passive gear list with zero new work against a cold Enchants opening that evaluates visible slots. Switch slots and phase, then return without rescoring valid results.

Approved sections · [I42] · [W4] · [W19] · [R13] · [R25]

### F30

**Refill consumables.** Separate carried quantities, bank reserve, observed active effects and unknown stock. Show the need for the selected task. Keep a recommendation independent of current inventory.

**Check.** Use a buff with no spare, one item in bank only, a partial carried stack and unknown bank. Ask which supplies to replenish. A hidden Missing enchant filter must not empty the supply list. With a goal of two spare doses, one carried, an active effect and stale bank information, report one more dose to carry. Whether a purchase is necessary remains unknown.

Approved sections · [I42] · [W4] · [W19] · [R13]

### F31

**Trace a recipe to its ingredients.** Follow every recommended enhancement to an exact recipe, materials, quantities, seller or other source and cost where known. Keep an honest gap for each unsupported link.

**Check.** Follow each formula, ingredient and purchase option. Reject unresolved joins presented as complete. Check Rumsey Rum Dark, Scroll of Cat Familiar, Restored Mana Potion and Bogling Root individually.

Approved sections · [I23] · [I42] · [R13]

## Workspace

### F32

**Read the equipment pane and act on it.** Keep the character and two-sided paper doll in the same WoW window. Distinguish slot selection, worn grade, actual replacement and missing equipment. Preserve a usable fallback.

**Check.** At narrow and wide sizes select several slots, inspect Ring 2 when Ring 1 changes and return. Disable the model. The player must still read both slots, build and actual replacement.

Approved sections · [M24] · [I40] · [I46] · [W22] · [R10]

### F33

**Understand controls at first use.** Keep the existing WoW theme. Give each control one visible job, clear scope, alignment and state. Avoid unexplained empty space, truncated commands and duplicate actions. Keep the spec summary centered.

**Check.** Review populated originals and candidate at minimum, intermediate and wide sizes. Ask for an uncoached task prediction. Fail clipping, a threadbare hover state, a changed label with the old action, or a misaligned row.

Approved sections · [M5] · [M15] · [M24] · [M25] · [M34] · [I39] · [I40] · [I41] · [I46] · [W14] · [W15] · [W16] · [W17] · [W27] · [R19]

### F34

**Use the keyboard and recover from interruptions.** Preserve readable text independent of color, focus order, Escape and Back, resize, model failure, hover, disabled states and context across open, busy and empty views.

**Check.** Complete a comparison, filter, preparation and cancellation without a mouse. Check focus through scrolling, settings, nested panels, resize, stale jobs and return. Verify native contrast and screen-edge placement separately. Begin with game focus and /bbl. Without a mouse or assigned focus, select Head and Wrist, change phase, inspect Enchants, compare, cancel work, close nested panels with Escape and return input to the game. For every shared command in each applicable phase record a reachable keyboard path, visible focus, enabled state or reason, outcome and return. Remove only the keyboard path to restoring hidden gear and require failure. Hidden, clipped or trapped focus fails even if the handler ran. Repeat in a narrow window and across a late reorder.

Approved sections · [M24] · [I46] · [W27] · [R19]

### F35

**Save, hide and recover a precise item.** Wishlist, ignore, links and item gestures must retain the exact variant, publisher, purpose and reference. Explain hidden states and make removal reversible. Keep unrelated variants available.

**Check.** Save two same-name variants and two publisher claims. Hide one, return through Details and Wishlist, change the purpose, unhide and relog. Verify first visible order, actions, exact details and no collateral loss.

Approved sections · [I42] · [R21]

### F36

**Open, configure and get help.** Keep minimap, slash commands, status, tooltip settings and access to hidden controls discoverable. Explain changes and preserve them across reload. Opening the bag must not require opening the addon.

**Check.** Open with /bigbis and /bbl. Move the minimap button, open settings by right click, hide and recover it, disable tips, inspect status and use /bbltest. Preserve the previous task and saved preferences.

Approved sections · [I42] · [I46]

## State

### F37

**Know what is owned and usable now.** Label equipped, carried, banked, previously seen, missing, active and unknown separately. Show the bank observation age and never duplicate a copy while it changes location.

**Check.** Test first login without a bank visit, stale history and a fresh visit, duplicate copies, bank-to-bag movement and grouped swaps. Ensure availability and badges update once on the confirmed final state.

Approved sections · [I34] · [I37]

### F38

**Keep valid work across an upgrade.** Restore valid saved advice and badges on the first eligible frame. Restore the remembered list and position within 100 ms at 60 FPS. Invalidate only changed dependencies. Reformat changed labels without discarding still-valid comparisons. Keep full populated 150,310 and 300,620 entry histories in the comparison. Measure startup, peak and settled memory, serialized bytes, save and logout, reload and relog. No unproven size cutoff or silent discard.

**Check.** Write a populated save with 52729d5a. Read it unchanged on the exact new package, interrupt and relog. Independently count repeated scoring for unaffected rows and require changed Armor and wrong-slot rows to be recomputed before display. Use the recorded installed writer as well as a fresh current writer. Repeat the transition with the same rank and a different source, then a changed numerical input.

Approved sections · [I32] · [T8] · [T25] · [R12] · [R22]

### F39

**Get the answer before the moment passes.** With facts available require correct advice and badge or proven absence by 250 ms, useful Alt by 500 ms and saved rows by 100 ms at 60 FPS. Reuse saved advice and badges on the first eligible frame.

**Check.** Measure input, first useful and final stable answer, actual icon, delayed facts, recovery and drain separately at 20, 60 and 144 FPS. Preserve missed trials. Removing a valid result cannot count as faster. Start before login events for historical login, at input for hover and held Alt, and at keypress for later Alt. Include internal binding, acquisition and queue waits. Retain total elapsed time and start a separate recovery clock for each affected output at independent delivery of its last required external fact. Observe restored advice and badges at the first independently eligible draw. Use the complete workload in [the timing cases](tasks/challenges.md#timing).

Approved sections · [I38] · [T23] · [T24]

### F40

**Keep the game responsive.** Keep callbacks and scheduled work in the same frame budget. Meet 0.5 ms closed or in combat and 2 ms ordinarily open. Cancel stale work, preserve correct results and stay quiet at idle.

**Check.** Include preceding jobs and host callbacks, initial registration and work after display. Require exact badges and late recovery without idle polling, rescoring or repeated container scans. Compare equal populated saves. Apply [the dynamic allowance](../internal/adr/2026-12-08-forever-dynamic-frame-budgets.md) only to eligible new reusable computation and persistence within a preassigned whole-frame cap. Measure ordinary costs separately in mixed frames. No extension for callbacks, redraw, reuse, recent input, slow or unknown pacing, waiting for facts or combat.

Approved sections · [I38] · [T23] · [T24]

## Updates

### F41

**Ingest changed source evidence safely.** Bind accepted facts to the publisher, actual page, revision, retrieval and content. Distinguish unchanged, unavailable, contradictory and genuinely revised evidence. Keep last known good sections and original source wording.

**Check.** Replay redirects, cached responses, equal and older revisions, malformed tables and valid partial edits. A blocked section retains its old evidence while independently safe edits proceed.

Approved sections · [M3] · [I17] · [I24] · [T7] · [T11] · [T12] · [T13] · [T15]

### F42

**Protect neighboring ranks and claims.** Merge by stable identity and complete section. Recompute final unique positions, preserve genuine order changes and dependent fields, reject collisions, and load both generated Lua files on the target interpreter.

**Check.** Replay the original corruption. Verify all positions, IDs, neighbor values, changed source links, both planner selections and a repeat merge. A corrupted or unloadable candidate must stop before replacement. Accept a complete evidenced insertion, substitution and removal with unchanged tests. Hold a truncation, missing neighbor, ambiguous variant or changed sibling without deleting the last verified section. Verify final ordinals, references, displaced selections and saved dependencies independently of page offsets.

Approved sections · [T3] · [T7] · [T14] · [T15] · [T16]

### F43

**Keep tests stable through legitimate edits.** Freeze behavioral cases, independently check current source meaning and separately exercise old-to-new transitions. A new route, grade or order can be valid without editing a test.

**Check.** With tests frozen, replay all four historical cases, an unseen publication, two independent edits and a no-op. Reject the bad collision and intentionally stale first paint. Require the intended ring assertion to run regardless of unrelated Wrist content.

Approved sections · [M6] · [M13] · [M30] · [T1] · [T2] · [T3] · [T4] · [T5] · [T6] · [T8] · [T9] · [T16] · [T17] · [R22]

### F44

**Run unattended, recover and publish exactly once.** One scheduled owner reconciles incoming evidence, development, accepted main and the last verified published contents on every wake. Bundle the eligible changes of a collection cycle in one patch. Keep held work explicit, recover unfinished cycles before duplicating any effect and keep true no-ops quiet. Disablement must stop new effects even on retry. Verify the actual downloadable bytes, notes and version.

**Check.** Simulate interruption at each external effect and lost acknowledgement. Reject wrong bytes with the right filename and a disabled retry. After separate activation observe a real changed run from accepted main through verified ingestion. Bind a real disabled-publication scheduled qualification to the pending retry and rehearsed output or its independently reconciled successor first. Reconcile conflicting successive edits, wrong downloads and an authorized corrective version under the [single release path](../internal/release-process.md#one-publication-path-including-recovery). Change only published lag, change the base during checks and disable a queued merge. Reject stale authorization at the destination. Exercise every command including recovery through the same authority. A pushed tag may already have triggered external ingestion.

Approved sections · [M6] · [M30] · [M35] · [T13] · [T17] · [T18] · [T19] · [T28] · [T29]

## Release

### F45

**Approve the version actually being delivered.** Keep engineering checks, populated visual review, installation, in-game acceptance, public release and subsequent automation distinct. Preserve an exact rollback and require the ordinary account readback.

**Check.** Compare the exact populated design with both untouched originals. Require separate authorization for replacement. Use the full release playbook, gameplay on the final artifact and separate first-launch approval. No automatic local replacement. Use the [complete player record](review.md#player-verification) even where older receipt fields are less specific.

Approved sections · [M31] · [M34] · [M36] · [I47] · [T20] · [T26] · [T27] · [T28] · [W28]

## Support

### F47

**Explain a wrong or missing result privately.** A bounded opt-in diagnostic should identify the spec, reference, normalized copy, missing inputs, outcome and actual paint for a hovered item or visible location. Keep character identities and raw inventory local.

**Check.** Verify consent, disabled behavior, limits and redaction. Remove a callback and show a missing paint distinctly from a real no-gain. Never export bank or character records as part of a report.

Approved sections · [M19] · [I12] · [I36]

### F48

**Keep ownership and evidence clear.** Keep one accountable person or chat per approved change. Preserve the exact brief, independent expectations and archive. Distinguish installed, shared, draft and simulated versions. Preserve pending retries and unfinished work.

**Check.** Reject mismatched receipts, wrong build, stale writer and missing sections. A reviewer should be able to reproduce the determination from a named source version and artifact without launching another job.

Approved sections · [M8] · [M27] · [M37] · [I8] · [I9] · [T21] · [T22]

## Preserved player tasks

### F50

**Choose a quest reward.** First remove the exact turn-ins, quantities and costs, retain non-consuming prerequisites and real spares, then add all guaranteed grants. For each spec and purpose use the best legal setup in this projected inventory as the common choice baseline. Evaluate each exclusive choice separately against it, requiring use of that choice for its signed verdict. Only that incremental comparison can earn its individual upgrade mark. Separately show the whole quest’s net effect against the original inventory. Recheck access, sets and partners on each branch. Do not mutate observed inventory until the actual outcome is verified. An individual earned mark can appear as soon as its own dependencies resolve. Require the complete set and agreement on a unique meaningful current winner for Best reward. Name split spec winners separately. Keep Solo and forecast views advisory. A vendor coin requires known quantities and prices and no plausible gear gain across tracked specs.

**Check.** With 100 before turn-in, 110 after guaranteed grants and 106 when wearing a choice, the choice is −4 and earns no mark. The forced change gains 6 vs the original. Keeping the guaranteed setup gains 10. Reverse the winner with a guaranteed partner. Test split purposes, tie, conditional gain, forecast-only win, missing price and one delayed choice. A late reply must bind to the same quest and row. Compare total vendor values including stack sizes. Filtered-out rewards remain in the decision. On quest 9002 consume both Lightforge pieces for Soulforge 22091 and 22089. Forbid keeping the spent chest with the new helm. Test set loss, a real spare, an unresolved surrender, a retained prerequisite and cancellation. Withhold an unsafe mark. Verify the first actual turn-in paint and later inventory agree.

Earlier authority · [Role advice](../internal/approved-plans/03-role-advice-revision.md) · [Rewards and armor](../internal/approved-plans/05-login-quest-and-tank-gear.md)

### F51

**Follow the next acquisition step.** Identify the exact quest chain, current prerequisite, faction, objective and destination at the precision supported. Offer map or waypoint actions only on an explicit request with a supported client call and verified map and position for that step. Protect existing destinations and explain unavailable actions.

**Check.** Move from prerequisite to turn-in, change faction, then change selection before the lookup resolves. Check map-only evidence, wrong map, missing coordinates, a blocked call and an existing pin. Verify a successful chosen destination, cancellation and no silent replacement or stale navigation.

Earlier authority · [Quest and map workflows](../internal/approved-plans/39-forever-redesign-and-public-release.md)

### F52

**Control the gear used for another spec.** Let a player discover, associate, inspect, verify and clear the reference. Show spec, purpose, provenance, age, pieces and what to do when invalid. For an alternate spec use a valid explicit association first, then its last verified complete worn set, otherwise preview only. Recheck every copy for identity, ownership, usability and changes. Before clearing an association explain whether the last worn set will take over or advice will become a preview. Where off-spec advice can be disabled, keep that action distinct from clearing the association. A set name alone cannot establish the reference. Never capture a transitional outfit or silently treat current off-spec gear as that set.

**Check.** Start with Ret and no Protection reference. Browse, establish the correct association from normal controls, inspect it without relying on hover, switch gear and talents in both event orders, invalidate a piece, recover and clear. Inspect worn, bag, list and tips before and after relog. Seed two valid sets with opposite answers. On clearing the association or invalidation, withdraw its claims immediately, display the verified fallback and recompute. With no valid fallback or advice disabled require preview only. Check first paint and relog on both hosts. Preserve unrelated work.

Earlier authority · [Equipment controls](../internal/approved-plans/34-endgame-guide-and-personal-equipment-redesign.md) · [Reference and badge eligibility](../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md)

### F53

**Distinguish a held copy, an additional offer and a pinned swap.** For a held item compare the best legal setup using the exact copy against the strongest alternative withholding just that copy. For a new offer add only the actual offered quantity after removing any required inputs. Compare the best legal setup required to use the offer with the previous owned optimum for a signed verdict. A prohibited placement is ineligible. Separately compare the best attainable outcome including the option to decline against the same optimum. This optional value can be zero for both a loss and a tie. Show worn change separately. Compare Slot honors the explicit pinned replacement. Equip from Bags uses actual worn gear.

**Check.** Hold one non-unique ring. Inspect it, offer an identical second that improves the other finger, then forbid the pair with a unique rule. Include two same-link copies, suffixes, an absent bank copy and a pinned finger that differs from the optimum. Against 100 owned, distinguish a 96 forced swap (−4), a 100 tie, an illegal action and a gain. Reverse order and relog. Check signs, copy counts, explanations, badge and actual replacement on native and supported host surfaces, including cached displays.

Earlier authority · [Owned vs equipped](../internal/approved-plans/15-best-owned-personal-advice.md) · [Offers and pairs](../internal/approved-plans/22-best-owned-tooltips-responsive-lists-and-native-search.md)

### F54

**Inspect the intended item wherever it appears.** Inventory native and supported host surfaces independently. Cover bags, storage, equipment, quests and loot, vendors and buyback, auctions, mail, trade, inspection, recipes, flyouts, links, previews and supported third-party frames. Identify the actual item, copy or offer, permission and intended gesture. Preserve native actions and explain a restricted or unsupported comparison.

**Check.** Press row A, deliver a late fact, reorder, filter or recycle onto B, then release. Only the original still-valid A action or a safe cancellation is allowed. Match original identity, physical copy, action, enabled status, purpose, price, target and binding revision. Cancel on changed terms even with the same ID, release outside, hidden control or Escape. Require no stale, duplicate or parent activation. A fresh press on B fires exactly once. Compare native handling with the addon disabled. Never swallow or synthesize a host action. Repeat by keyboard, modified link and drag, on a stationary tooltip and on both bag hosts. Check blocked APIs, native ownership, conflict with an overlay, closing and reopening.

Earlier authority · [Item interactions](../internal/approved-plans/29-forever-universal-item-comparisons-and-gear-badges.md) · [Usability](../internal/approved-plans/37-forever-ui-polish-interaction-consistency-and-usability.md)

### F55

**Expose recoverable gaps.** Before filtering, independently enumerate exact identities, variants, claims, candidate contexts, physical locations, facts and routes from source evidence and character inventories. Separate static, native-only, both, conflicting, genuinely unavailable and recoverable fields. Give each missing answer an owner, dependency, next evidence and retry condition. A reason label does not complete the work.

**Check.** Reconcile every input to every display or justified disposition and back, by identity and requested purpose separately, across all 28 profiles, including unranked and other-spec records. Preserve the 394-item Ret example with 213 unranked and 21 unranked helms, plus the historical 1,403-identity audit and 263 Armor gaps as fixed cases. Recount changing inputs independently. Remove a recoverable fact, hide a candidate upstream and report every remaining row explained. Fail each loss. Require recovery through the normal view, with equipped examples separate from empty-slot accounting.

Earlier authority · [Evidence and discovery](../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md) · [Relevance](../internal/approved-plans/41-one-gear-window-for-every-phase.md)

### F56

**Choose where to run.** Keep Top 3 optional per character and mode. Select distinct eligible picks after filters, keep published conditions and ties, label permitted addon alternatives and leave true vacancies. Preserve full exact search. Count distinct demonstrably improved slots per Pre-Raid dungeon using confirmed drops, trash and required dungeon quests against eligible equipped, bag and verified bank copies. Name targets, encounters and route. Retain raid, outfit and set progress separately.

**Check.** Count duplicate routes once. Test equal or better hidden owned gear, unranked or unknown variants, both legal ring and trinket positions, unique restrictions and a tied third pick. Unknown improvement stays unconfirmed. Expand ties, change filters and inspect a dungeon. Sort by slot count, best rank and name. Top 3 cannot truncate the dungeon calculation. Count set progress only for compatible pieces.

Earlier authority · [Slot picks and dungeon targets](../internal/approved-plans/28-forever-stat-priorities-slot-picks-and-dungeon-targets.md) · [Raid sets](../internal/approved-plans/38-forever-raid-bis-recommendations.md)

[M1]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L3
[M2]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L5
[M3]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L7
[M4]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L9
[M5]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L11
[M6]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L13
[M7]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L15
[M8]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L17
[M9]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L19
[M10]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L21
[M11]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L23
[M12]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L25
[M13]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L27
[M14]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L29
[M15]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L31
[M16]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L33
[M17]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L35
[M18]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L37
[M19]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L39
[M20]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L41
[M21]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L43
[M22]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L45
[M23]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L47
[M24]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L49
[M25]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L51
[M26]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L53
[M27]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L55
[M28]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L57
[M29]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L59
[M30]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L61
[M31]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L63
[M32]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L65
[M33]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L67
[M34]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L69
[M35]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L71
[M36]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L73
[M37]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L75
[M38]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L77
[M39]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L79
[M40]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L81
[M41]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L83
[I1]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L87
[I2]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L89
[I3]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L91
[I4]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L93
[I5]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L95
[I6]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L97
[I7]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L99
[I8]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L101
[I9]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L103
[I10]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L105
[I11]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L107
[I12]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L109
[I13]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L111
[I14]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L113
[I15]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L115
[I16]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L117
[I17]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L119
[I18]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L121
[I19]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L123
[I20]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L125
[I21]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L127
[I22]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L129
[I23]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L131
[I24]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L133
[I25]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L135
[I26]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L137
[I27]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L139
[I28]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L141
[I29]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L143
[I30]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L145
[I31]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L147
[I32]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L149
[I33]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L151
[I34]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L153
[I35]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L155
[I36]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L157
[I37]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L159
[I38]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L161
[I39]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L163
[I40]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L165
[I41]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L167
[I42]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L169
[I43]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L171
[I44]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L173
[I45]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L175
[I46]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L177
[I47]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L179
[T1]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L183
[T2]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L185
[T3]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L187-L192
[T4]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L194
[T5]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L196
[T6]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L198
[T7]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L200
[T8]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L202
[T9]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L204
[T10]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L206
[T11]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L208
[T12]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L210
[T13]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L212
[T14]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L214
[T15]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L216
[T16]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L218
[T17]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L220
[T18]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L222
[T19]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L224
[T20]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L226
[T21]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L228
[T22]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L230
[T23]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L232
[T24]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L234
[T25]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L236
[T26]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L238
[T27]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L240
[T28]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L242
[T29]: ../internal/approved-plans/41-rebuild-gear-advice-and-guide-updates.md?plain=1#L244
[W1]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L3
[W2]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L5
[W3]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L7
[W4]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L9
[W5]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L11
[W6]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L13
[W7]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L15
[W8]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L17
[W9]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L19
[W10]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L21
[W11]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L23
[W12]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L25
[W13]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L27
[W14]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L29
[W15]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L31
[W16]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L33
[W17]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L35
[W18]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L37
[W19]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L39
[W20]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L41
[W21]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L43
[W22]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L45
[W23]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L47
[W24]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L49
[W25]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L51
[W26]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L53
[W27]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L55
[W28]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L57
[W29]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L59
[W30]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L61
[R1]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L65
[R2]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L67
[R3]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L69
[R4]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L71
[R5]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L73
[R6]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L75
[R7]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L77
[R8]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L79
[R9]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L81
[R10]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L83
[R11]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L85
[R12]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L87
[R13]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L89
[R14]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L91
[R15]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L93
[R16]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L95
[R17]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L97
[R18]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L99
[R19]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L101
[R20]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L103
[R21]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L105
[R22]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L107
[R23]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L109
[R24]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L111
[R25]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L113
[R26]: ../internal/approved-plans/41-one-gear-window-for-every-phase.md?plain=1#L115
