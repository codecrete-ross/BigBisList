# Forever interaction inventory

These are the intended [Forever player tasks](../product/README.md).
See the [dated evidence](../product/baseline.md) for the gap between
earlier packages and this inventory. Verify outcomes on an exact candidate.

This is the expected behavior used for offline inspection. The harness can record which controls appeared and which scripts were installed. A callback alone does not establish the result. The player checks real text, pointer routing, double clicks, modifier behavior and animation in the client.

## Conventions

Controls use the native button, checkbox, edit box or dropdown template, or an addon frame with a visible label, glyph or associated item. Mouse hover highlights the active row or button. Disabled actions are muted. A checked option or persistent selection indicator is distinct from a transient hover. Unless specified below, controls use left click only, have no right click command or modifier override and retain the current workspace and scroll. A missing destination hides the action or leaves explanatory text. A pending result must not reuse the last row's verdict.

Item gestures apply to icons, names, row space and cells in all item workspaces. Right click opens the applicable item commands. Shift links and Ctrl previews when the game supplies a usable link. Native gestures take precedence over item selection. Child controls consume their own click. When a frame is rebound, its tooltip, action target and selection must follow the new item. On press capture the intended action and identity. If the target changes before release, cancel or act only on the original still-valid target. Never transfer a gesture to its new occupant. Test the same transition from the keyboard.

| Workspace and control | Appearance, hover and activation | Result, recovery and edge cases |
|---|---|---|
| Launcher | Minimap icon with help. Left toggles the window, right opens Settings, drag moves it | Closing retains browsing state. Appearance restores a hidden launcher |
| Window | Title drag, corner resize, View, settings cog and close | Lock stops move and resize. View changes density and opens Appearance. Close and native Escape keep saved state |
| Context | Class, specialization and purpose menus show the chosen values. Use character returns to detected context | Update rows and explanations together. Omit unavailable builds and purposes |
| Progression | Leveling, Pre-Raid and Tier 1 share the same task controls. Show level input when relevant | Distinguish selected from verified regional live phase. Omit an uncertain live claim. Enter accepts the level, Escape restores it, Tab advances focus |
| Priorities | Stat priority panel and Spec guide button | Center text, icon and action vertically. Show the current specialization and qualifications. Closing returns to the same gear view |
| Tasks | Gear, Enchants, Consumables and Wishlist remain reachable in each phase | Preserve compatible filters, precise selection, position and focus. Restore local choices on return. Explain limits in place |
| Browse toolbar | Visible multi-slot paper-doll filter, separate grouping and jump actions, publisher and build, Top 3, Available now or New this tier where applicable | Keep Head and Wrist together on phase changes. Grouping cannot replace filtering. Search preserves the return context. Expose every active constraint |
| Search | Search by name, exact ID or link. Keep clear, Enter, Escape and debounce | Exact lookup reaches the broader catalog and explains exclusions without changing the active spec. Clearing the query restores choices and anchor. Distinguish pending from no match |
| Filters | Drawer, checkbox labels, multi-select lists, chips, overflow, Clear all | Checked values and chips match applied constraints. A chip removes its own constraint. Closing an overlay retains choices |
| Personal advice | Context changes, opening, selection and hover request answers. Compare remaining names scope, progress, cancel and resume | Count valid new and reused results separately from pending, excluded held items, failed lookups, interrupted attempts and components. Drawing, scrolling, expanding or reading the paper doll must not start scoring. Never auto-equip |
| Columns | Sortable labels highlight and show direction. Informational labels have no sort action | Clicking the active column reverses it. Checked Ascending and Descending menu entries set explicit directions. Guide order is the initial published order |
| Grouped lists | Slot, activity, dungeon, raid, boss, set and Wishlist section chevrons, title and count share one hit region | Toggle that section. Expand all and Collapse all cover nested and offscreen rows. Hide empty controls. Jump opens ancestors. Hidden selected items retain Details |
| Group actions | Compare slot, Addon picks and ties are separate buttons | Open Compare, change alternatives or disclose ties without also toggling the heading. Back restores group state |
| Item identity | Quality name and icon share the item tooltip and advice. Row space selects the item | Open Details. Re-selecting the same item does not reset inspector scroll. An empty slot has no item action |
| Item cells | Grade, assessment, route and ownership labels | Open the relevant explanation in Details. Unresolved comparisons remain explicit. Truncated routes retain requirements in Details |
| Item utilities | Star, compare command, right click reference, Hide and Restore | Star changes membership once. Hide removes applicable rows. Hidden items are recoverable in Settings. Do not offer an unusable reference |
| Equipped gear | Adjacent character pane with physical slots, visible build-specific grades, inspection, Details and Compare | Keep inspecting a copy distinct from the multi-slot filter. Show the actual replacement even when another ring was selected. Preserve bank uncertainty and a model-free fallback |
| Compare | Reference and candidate rows, star, ownership and purpose menus, sort, phases, paging, Back | Keep the physical or selected reference. Name hover shows the item. Cell clicks reveal explanations. Back from Details returns to comparison before the originating list |
| Enchants and Consumables | Applicable build, spell, item, application, quantities, materials and source in each phase | Label any Pre-Raid-only reference. Name the worn or planned target. Check enchanted and bare copies in both orders. Recheck eligibility after changes. Distinguish active effects, carried stock and bank knowledge. Keep tasks available when comparison is unsupported |
| Wishlist | Saved versions, relevance menu, grouping and ownership | Include class context. Unsaving changes membership once. Empty list offers browsing |
| Details | Header actions and dedicated disclosure buttons above read-only text and phase cells | Explain Guide and personal evidence separately. Only headers toggle. Phase hovers preserve source and qualification. Back or the Details toggle restores the list |
| Settings | Section navigation, toggle rows, bulk selectors, build and encounter choices, Restore and Back | Labels activate the associated checkbox once. Changes update the relevant views. Back restores selection and viewport |
| Scrolling | Scroll thumb, wheel, paging arrows and list viewport | Recycle rows without stale item tips. Boundaries must not navigate to empty pages |
| Native and host displays | Bag, bank, Baganator, merchant, quest, loot, trade, mail, profession, inspect, flyout and equipment overlays | Additive badges and advice only. Native mouse actions, item activation and gestures stay with the host. Disabled or invalid displays remove stale marks |
| Equipment Manager | Native set selection, ignored slots, double click and Equip | Preserve the native request count and clear invalid marks synchronously. One successful swap reconciles once. Failed and interrupted swaps recover without recurring work |
| Alternate gear reference | Discover, associate, inspect pieces and age, reverify or clear | Browsing alone never configures a set. Clear the personal cue when the reference is invalid, including on relog |
| Route, quest and reward | Inspect quest step, guaranteed items, candidate choices, exact seller or destination | Verify the whole route and reward conditions. Change the map or saved pin only by explicit, supported action on the current step |
| Keyboard journey | Ordinary game focus and /bbl through slots, phase, Enchants, Compare and cancel | Visible focus follows the real target, Escape unwinds overlays and returns input to play. Do not inject focus as discovery proof |
| Dungeon and slot targets | Inspect better slots, tied picks, alternatives and underlying routes | Count improved distinct slots using all relevant owned copies even when filtered. Keep the full calculation when Top 3 is on |

## Reproduction

Use the reserved Mac lane and the Lua 5.1 interpreter selected by the project wrapper. Run the Forever UI inspection unittest module against the candidate. The module's preview function accepts a private output path and writes HTML from simulated frame coordinates. Keep the generated inventory, mutation receipts and replay logs private. The permanent selection replay is separate from the four swap observations. Run the enumeration fault in its own process. Verify the exact package again for installation.

Source anchors include the build-pinned Camelot PaperDollFrame.lua lines 1549–1571, 2177, 2693–2728 and 3189–3241, the SharedXML dropdown width implementation at UIDropDownMenu.lua 1378 and the edit box Tab callbacks in Blizzard_AutoComplete/AutoComplete.xml. Local consumers are AcquisitionHighlights, ForeverItemDisplays, UI, ComparisonUI and Widgets. Do not infer in-game click reliability from supplied simulator events.
