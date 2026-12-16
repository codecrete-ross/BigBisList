# Plan 37 — Forever UI polish, interaction consistency and usability

## 1. Objective and execution strategy

Improve the entire Forever interface while preserving its World of Warcraft aesthetic, familiar tabs, recommendation accuracy and existing functionality.

Execute two workstreams concurrently.

| Workstream | Priority | Delivery |
|---|---|---|
| **37H — Equipment Manager hotfix** | Urgent | Independent installation as soon as verified |
| **37A–E — Comprehensive UI cleanup** | High | Cumulative installation after verification |

Neither workstream waits for gaming PC availability to begin development. The hotfix receives installation priority, and its changes must be incorporated into the subsequent cumulative UI build.

Continue existing Plan 36 remediation, collector development and automated defect discovery independently.

## 2. Plan 37H — Equipment Manager hotfix

### Reported behavior

With Big BiS List enabled, double-clicking an equipment set in Blizzard's character window causes substantial lag and frequently fails to equip the set until repeatedly clicked. The dedicated Equip button works. Disabling Big BiS List resolves the reported problem.

### Preliminary investigation

The build-pinned Blizzard implementation shows that selecting a gear-set row refreshes equipment-slot presentation before double-click equipment activation.

The installed addon's equipment-display hook responds to each individual slot update by collecting the visible equipment again.

Offline simulation against the installed runtime produced:

| Scenario | Slot updates | Item ID reads | Item link reads | Approximate CPU |
|---|---:|---:|---:|---:|
| Selection without addon hook | 38 | 0 | 0 | 0.02 ms |
| Cold selection | 38 | 722 | 722 | 10 ms |
| Warm selection | 38 | 1,216 | 1,216 | 20 ms |
| Selection with five ignored slots | 43 | 1,376 | 1,376 | 23 ms |
| Dedicated Equip handler | 0 | 0 | 0 | Negligible |

The excessive synchronous work is reproduced. Its precise relationship to failed double-click recognition remains unconfirmed in game.

### Required corrections

- Restrict equipment-display updates to the affected button wherever possible.
- Consolidate repeated slot notifications into bounded scheduled work.
- Avoid collecting unrelated equipment or revisiting unchanged comparisons.
- Skip unnecessary equipment-display processing when its highlights are disabled.
- Preserve immediate removal of invalid badges and stale advice.
- Preserve Blizzard's native mouse handling, double-click timing, ignored slots, equipment-set selection and equip execution.
- Never replace Blizzard's equipment handlers or synthesize additional equipment requests.
- Retain Plan 34A's consolidated inventory reconciliation after an actual equipment change.

### Verification

Exercise the build-pinned character window handlers and their complete notification sequence.

Include:

- Single-click selection, double-click activation and dedicated Equip.
- Repeated switching between different sets.
- Sets containing ignored slots, empty slots and duplicate equipment.
- Equipment highlights enabled and disabled.
- Cold, warm, invalidated and restored comparisons.
- Native bags, Baganator, open and closed addon windows.
- Combat restrictions, interrupted swaps and failed changes.
- Simulated 20, 60 and 144 FPS operation.

Measure synchronous callback time independently from scheduled work, item reads, comparisons, inventory rebuilds and visible badge publication.

Require:

- No full equipment enumeration per individual slot notification.
- No unnecessary scoring or inventory reconciliation from selection alone.
- One consolidated final reconciliation for successful equipment changes.
- No interference with native equipment activation.
- Zero recurring work after settlement.

Preserve these tests permanently in Plan 35.

Qualify and install the hotfix independently at the earliest verified opportunity. Actual double-click reliability remains a player acceptance check.

## 3. Plan 37A — Comprehensive UI and interaction audit

Conduct an independent review of every addon-owned interface using the installed engineering skills and specialist agents.

The following backlog is mandatory. Reviewers must also search for additional problems beyond these findings.

### Existing findings

| Priority | Problem |
|---|---|
| High | Published BiS recommendations contradict their own specialization history |
| High | Clicking a slot heading unexpectedly opens Compare |
| High | Available now appears active during searches that ignore it |
| High | Find upgrades inherits unrelated searches and can return an empty list |
| High | Sort and Details controls overlap at minimum supported width |
| High | Narrow comparison rows lose upgrade or downgrade direction |
| High | Equipped raid items can appear under Missing |
| High | Hide actions can have no visible effect |
| Medium | Expand all and Collapse all are buried inside a dropdown |
| Medium | Jumping to a collapsed section leaves its contents hidden |
| Medium | Empty and ungrouped views offer meaningless disclosure actions |
| Medium | Identical-looking headings behave differently across views |
| Medium | A three-row toolbar consumes excessive vertical space |
| Medium | Result counts disappear or exceed their container |
| Medium | Selecting Ascending can switch the list to descending |
| Medium | New this tier lacks an active filter chip |
| Medium | Quest instructions and comparison explanations repeat themselves |
| Medium | Hovering item names provides no item tooltip |
| Medium | Clicking ordinary Details text collapses the section |
| Medium | Enhancement filters can retain an unrelated specialization |
| Medium | Wishlist relevance labels lose class context |
| Medium | Compact advice, Alt and Details omit different qualifications |
| Medium | Acquisition restrictions can be hidden behind truncated descriptions |
| Medium | Phase selection relies excessively on color |
| Medium | Disabled, selected and actionable controls need clearer differentiation |

### Interaction inventory

For every button, heading, row, cell, dropdown, icon, checkbox, link and interactive region, record:

- Visible appearance and enabled state.
- Hover behavior and tooltip.
- Left-click, right-click and modified-click actions.
- Expected destination or state change.
- Feedback after activation.
- Navigation and state restoration.
- Behavior while loading, disabled, empty or unavailable.
- Consistency with equivalent controls elsewhere.

Identify misleading affordances, invisible hit targets, dead areas, unnecessary clicks, duplicate actions, inaccessible functionality and unexpected navigation.

Review existing automated tests for assertions that preserve undesirable behavior.

## 4. Plan 37B — Clickable elements and list interactions

### Section headings

Establish one consistent disclosure convention across grouped equipment lists.

- Clicking a section heading, its label or its chevron expands or collapses the section.
- Compare slot exclusively opens Compare.
- Addon picks toggles the slot's additional recommendations.
- Tied-results controls reveal or hide the applicable results.
- Child buttons never activate the parent heading.
- Provide consistent hover highlights, chevrons and explanatory tooltips.
- Display matching item counts.
- Preserve the clicked heading's screen position wherever possible.
- Retain expansion preferences across refreshes, navigation and reloads.

Apply these conventions to slots, activities, dungeons, raids, bosses, tier sets, Wishlist and other grouped lists.

Visually distinguish destination controls from disclosure controls.

### Expand and collapse controls

Provide dedicated visible controls beside the grouping selector.

```text
By slot ▾   [Expand all] [Collapse all]       Guide picks ▾

▼ Head (11)                          [Addon picks] [Compare slot]
   Lionheart Helm
   ...

▶ Neck (8)                           [Addon picks] [Compare slot]
▶ Shoulders (6)                      [Addon picks] [Compare slot]
```

- Disable actions that would produce no change.
- Hide both controls when there are no collapsible sections.
- Apply bulk actions to the complete filtered model, including offscreen and nested sections.
- Preserve unrelated grouping preferences.
- Automatically expand ancestor sections when jumping to a hidden destination.
- Keep the selected item's Details available when its section closes and provide a way to reveal it again.
- Distinguish total matching results from currently expanded rows.
- Perform disclosure changes without rescoring equipment.

### Item rows and individual cells

| Target | Primary action |
|---|---|
| Item icon or name | Select the item and open Details |
| Item identity hover | Show applicable item tooltip and advice |
| Guide rank | Reveal the recommendation explanation |
| Personal assessment | Reveal the comparison explanation |
| Acquisition source | Reveal the acquisition route |
| Ownership | Reveal the ownership breakdown |
| Wishlist star | Toggle Wishlist membership |
| Compare button | Open the indicated comparison |
| Remaining row space | Select the item and open Details |

Context-specific cell actions should reveal the appropriate section within the existing inspector.

Preserve right-click menus, Shift-click linking, Ctrl-click previews and supported modified gestures. Prevent duplicate activation and stale actions on recycled rows.

Avoid resetting inspector scroll when reselecting the same item without requesting another destination.

Apply equivalent interaction rules to My Gear, Compare, Wishlist and Enhancements.

### Sorting

- Make meaningful sortable column headings clickable.
- Display hover feedback and current direction indicators.
- Reverse direction when clicking the active sort heading.
- Synchronize dropdown and column sorting.
- Provide explicit checked Ascending and Descending choices.
- Visually distinguish informational headings from sortable headings.
- Preserve published Guide order as the default.
- Prevent sorting from initiating unnecessary personal calculations.

### Secondary controls

Audit and correct context menus, utility icons, dropdowns, filter chips, checkboxes, pagination, scrolling, navigation and disclosure controls.

- Remove duplicate, contradictory and inapplicable commands.
- Ensure Hide and Restore work consistently.
- Provide discoverable recovery for hidden items.
- Make checkbox labels clickable.
- Communicate current dropdown selections clearly.
- Preserve native Escape handling.
- Explain unavailable actions.
- Ensure overlays dismiss predictably without unintentionally discarding state.

## 5. Plan 37C — Visual hierarchy, layout and navigation

Preserve the existing tab structure and reorganize controls into predictable regions.

```text
 Big BiS List                                      [Settings] [×]

 Paladin ▾   Protection ▾   Use character     Endgame | Leveling
 Pre-Raid    Raid Tier 1

 🛡 Survivability    Defense › Stamina › Armor       Spec guide

 [ BiS List ]   My Gear   Enhancements   Wishlist
 ───────────────────────────────────────────────────────────────
 By slot ▾  [Expand] [Collapse]  Guide picks ▾       Search…
 Top 3   Available now   Check upgrades    Filters   Sort ▾
 ───────────────────────────────────────────────────────────────
 Item             Guide rank       Where to go          Owned
```

The illustration establishes grouping and hierarchy. Final dimensions must follow measured layout requirements.

### Layout and styling

- Preserve the native WoW visual language.
- Consolidate redundant controls.
- Move infrequently changed presentation preferences into a View menu.
- Keep common actions immediately accessible.
- Reserve sufficient space for Details before laying out toolbar controls.
- Target a maximum of two toolbar rows at supported standard widths.
- Keep result counts visible and readable.
- Prevent overlapping controls, truncated essential labels and excessive whitespace.
- Standardize padding, alignment, typography, borders, headings and button sizes.
- Preserve Compact and Comfortable density settings.
- Retain and refine the existing stat priority panel and Spec guide.
- Avoid unsupported glyphs and unnecessary decorative elements.

### Filters, search and navigation

- Represent every active filter with a removable chip.
- Include New this tier.
- Synchronize filter selections, counts, chips and actual results.
- Visibly suspend incompatible controls during universal search.
- Restore previous browsing state when clearing search.
- Replace misleading Find upgrades navigation with Browse slot.
- Prevent unrelated searches from producing empty slot destinations.
- Correct specialization-specific Enhancement and Wishlist labels.
- Provide actionable empty-state explanations.
- Preserve selection, scroll position, grouping, Compare references and remembered views.

## 6. Plan 37D — Recommendation clarity, Details and accessibility

### Consistent recommendation information

The initial investigation reproduced contradictory specialization history across all 28 specs. Of 702 published BiS rows examined, 685 returned an inconsistent Not listed history label.

Correct this across the underlying presentation system.

- Resolve published history using the appropriate Guide source, exact item identity, specialization, purpose and phase.
- Distinguish Guide recommendations, addon alternatives, equipped status and personal assessments.
- Keep list rows, Details, My Gear, Compare, badges and tooltips consistent.
- Preserve build requirements, set bonuses, conditional effects, stat caps and scoring qualifications.
- Eliminate invented default Damage assessments when personal advice is unavailable.
- Preserve upgrade and downgrade direction in narrow comparison columns.
- Retain explicit uncertainty and provisional status.
- Preserve verified personal comparisons independently of published rankings.

### Streamlined Details

Establish a consistent information order.

1. Item identity and primary actions.
2. Guide recommendation and personal assessment.
3. Important conditions and explanations.
4. Acquisition route and next actionable step.
5. Alternatives, phase history, calculations and supporting evidence.

Remove duplicate warnings, repeated quest instructions and redundant recommendation explanations.

Provide dedicated disclosure headers with a minimum 28-unit interaction height. Ordinary body text should remain readable without accidentally collapsing its section.

Make acquisition restrictions visible and identify selected and live phases with explicit text alongside existing visual indicators.

### Accessibility

- Improve text contrast while preserving recognizable item-quality styling.
- Provide non-color indicators for selection, availability and verdicts.
- Standardize hover, pressed, selected, focused and disabled states.
- Ensure appropriate interaction areas.
- Support window-scoped keyboard navigation where compatible with the game.
- Preserve native Escape behavior and game shortcuts.
- Verify readability across supported UI scales.
- Provide sufficient information without requiring precise pointer placement.

## 7. Plan 37E — Permanent inspection and verification

### Automated UI inspection

Build a reusable offline inspection system using the existing Lua UI simulation harness.

Automatically detect:

- Overlapping controls and hit targets.
- Elements extending beyond their containers.
- Essential text exceeding available space.
- Invisible or obscured interactive elements.
- Enabled controls that perform no meaningful action.
- Incorrect parent and child click behavior.
- Inconsistent equivalent controls.
- Stale hover content after scrolling and recycling.
- Lost selection, expansion and scroll state.
- Contradictory recommendations.
- Excessive synchronous work triggered by native UI interactions.

Maintain an interaction inventory describing expected behavior for each control type and workspace.

Produce representative layout previews for specialist review. Distinguish simulated geometry from actual in-game rendering.

### Required coverage

- All 28 specs and supported purposes.
- Pre-Raid, Raid Tier 1 and Leveling.
- Guide-only and combined recommendation sources.
- Grouped, ungrouped, nested and empty lists.
- Every active tab, inspector, filter, menu and comparison workflow.
- Minimum, default, wide and screen-constrained windows.
- Multiple UI scales and both density settings.
- Expand all, collapse all, individual disclosures and jump navigation.
- Long names, acquisition descriptions, variants and conditional advice.
- Rapid interactions, simultaneous displays, scrolling and resizing.
- Cold, warm, invalidated, restricted and restored states.
- Reload and relog in fresh processes.
- Native Equipment Manager selection and activation.

Inject deliberate wrong-click actions, missing disclosures, overlapping hit targets, inactive controls, ignored filters, stale selections, contradictory recommendations and excessive equipment-display refreshes. Each fault must fail its intended regression check.

### Performance

Preserve:

- Zero personal comparison work during passive Guide browsing.
- Zero additional scoring for presentation-only interactions.
- Valid completed comparisons and saved results.
- Responsive first-visible feedback.
- Adaptive scheduling and existing frame budgets.
- Zero recurring work after settlement.

Measure against the installed baseline and independently verified hotfix.

Feed permanent controls into Plans 27c and 35. Exhaustive coverage remains independent of installation eligibility.

## 8. Preserve all other approved work

Plan 37 supplements the existing development backlog.

Continue the following work through its assigned owners:

| Existing work | Remaining responsibility |
|---|---|
| Plan 27c | Continuous code and UI coverage |
| Plan 27d | Verification efficiency and defensive receipt validation |
| Plan 29 | External comparison surfaces, tooltip and badge correctness |
| Plan 30 | Enhancement behavior, filter correctness and unresolved acquisition evidence |
| Plan 31 | Automated discovery, evidence recovery, integration and dormant publication |
| Plan 32 | Reload performance, persistence integrity and measured optimization |
| Plan 33 | Raid progression, item eligibility and verified data expansion |
| Plan 34 | Personal comparison correctness, cold readiness and equipment optimization |
| Plan 35 | Continuous simulated defect discovery and regression coverage |
| Plan 36 | Previously identified defects and engineering follow-up |

Specifically retain the four high-priority Plan 36 findings:

- Continuous ownership rebuilding after partial bank transfers.
- Incorrect saved scores following encounter-setting changes.
- Delayed unique-equipped restrictions reversing recommendations.
- Specialization changes leaving lists and tooltips on different specs.

Retain the outstanding cold tooltip latency investigation, performance diagnostics, data-projection findings and existing release requirements.

Coordinate ownership to prevent duplicate fixes and unnecessary qualification runs. Preserve separate approval requirements for unrelated architectural redesigns, feature expansion and discovery-policy changes.

## 9. Implementation and delivery

| Phase | Responsibility | Execution |
|---|---|---|
| **37H** | Equipment Manager hotfix | Immediate, independent priority delivery |
| **37A** | Interaction inventory and expanded defect discovery | Concurrent with hotfix |
| **37B** | Clickable elements and interaction consistency | Begin as findings are confirmed |
| **37C** | Visual hierarchy, toolbar, filtering and navigation | Parallel where independent |
| **37D** | Recommendation consistency, Details and accessibility | Parallel where independent |
| **37E** | Independent review, regression verification and cumulative delivery | After integration |

On approval:

- Archive this complete plan verbatim.
- Assign one dedicated implementation chat using automatic model selection.
- Use the installed UX Researcher, Accessibility Auditor, Software Architect and Performance Benchmarker for distinct specialist investigations.
- Require reviewers to actively discover additional problems beyond this backlog.
- Coordinate with existing owners and retain their completed work.
- Use isolated development worktrees and integrate into `codex/forever-integration`.
- Use free standard GitHub runners, parallel verification and validated Guide reuse.
- Minimize unnecessary model calls and use scripted supervision.
- Qualify the hotfix and cumulative UI update independently through required local and hosted checks.
- Rehearse rollback and verify the G-drive installation under the ordinary player account for each delivery.
- Continue independent development regardless of gaming PC availability.

The hotfix must never be held for completion of the larger UI cleanup.

Actual in-game appearance, double-click reliability, interaction feel and gameplay acceptance remain with the player. No public release is authorized.
