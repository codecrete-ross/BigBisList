# Forever interaction inventory

This is the expected behavior used for offline inspection. The harness can record which controls appeared and which scripts were installed. A callback alone does not establish the result. The player checks real text, pointer routing, double clicks, modifier behavior and animation in the client.

## Conventions

Controls use the native button, checkbox, edit box or dropdown template, or an addon frame with a visible label, glyph or associated item. Mouse hover highlights the active row or button. Disabled actions are muted. A checked option or persistent selection indicator is distinct from a transient hover. Unless specified below, controls use left click only, have no right click command or modifier override and retain the current workspace and scroll. A missing destination hides the action or leaves explanatory text. A pending result must not reuse the last row's verdict.

Item gestures apply to icons, names, row space and cells in all item workspaces. Right click opens the applicable item commands. Shift links and Ctrl previews when the game supplies a usable link. Native gestures take precedence over item selection. Child controls consume their own click. When a frame is rebound, its tooltip, action target and selection must follow the new item.

| Workspace and control | Appearance, hover and activation | Result, recovery and edge cases |
|---|---|---|
| Launcher | Minimap icon with help. Left toggles the window, right opens Settings, drag moves it | Closing retains browsing state. Appearance restores a hidden launcher |
| Window | Title drag, corner resize, View, settings cog and close | Lock stops move and resize. View changes density and opens Appearance. Close and native Escape keep saved state |
| Context | Class, specialization and purpose menus show the chosen values. Use character returns to detected context | Update rows and explanations together. Omit unavailable builds and purposes |
| Progression | Endgame or Leveling with tier selection or level field, arrows and current level | Selected and live tiers have text indicators. Enter commits the level, Escape restores the last value. Tab transfers focus to the other visible input |
| Priorities | Stat priority panel and Spec guide button | Show the current specialization and qualifications. Closing returns to the same gear view |
| Tabs | BiS List, My Gear, Enhancements and Wishlist or the Leveling equivalent | Reopen the remembered view. Do not expose unavailable tabs for the tier |
| Browse toolbar | Group menu with jump entries, slot picker, Guide source, Top 3 and Available now or New this tier | Filter the complete model. Universal search suspends incompatible constraints. Pending and no-match states must remain distinguishable |
| Search | Edit box, clear icon, Enter, Escape and debounce | Change the query once. Clear restores the browsing context and prior availability choice. A slot destination clears an unrelated query |
| Filters | Drawer, checkbox labels, multi-select lists, chips, overflow, Clear all | Checked values and chips match applied constraints. A chip removes its own constraint. Closing an overlay retains choices |
| Upgrade calculation | Check upgrades with progress, cancel and resume. Status and retry controls name the work | Preserve completed valid results. Passive browsing and disclosure must not start personal scoring |
| Columns | Sortable labels highlight and show direction. Informational labels have no sort action | Clicking the active column reverses it. Checked Ascending and Descending menu entries set explicit directions. Guide order is the initial published order |
| Grouped lists | Slot, activity, dungeon, raid, boss, set and Wishlist section chevrons, title and count share one hit region | Toggle that section. Expand all and Collapse all cover nested and offscreen rows. Hide empty controls. Jump opens ancestors. Hidden selected items retain Details |
| Group actions | Compare slot, Addon picks and ties are separate buttons | Open Compare, change alternatives or disclose ties without also toggling the heading. Back restores group state |
| Item identity | Quality name and icon share the item tooltip and advice. Row space selects the item | Open Details. Re-selecting the same item does not reset inspector scroll. An empty slot has no item action |
| Item cells | Grade, assessment, route and ownership labels | Open the relevant explanation in Details. Unresolved comparisons remain explicit. Truncated routes retain requirements in Details |
| Item utilities | Star, compare command, right click reference, Hide and Restore | Star changes membership once. Hide removes applicable rows. Hidden items are recoverable in Settings. Do not offer an unusable reference |
| My Gear | Paper doll slots, summary, readiness counts, Browse slot, Details and Compare | Select the physical copy. Browse slot opens the matching filtered list. Compare keeps the worn baseline. Bank uncertainty stays visible |
| Compare | Reference and candidate rows, star, ownership and purpose menus, sort, phases, paging, Back | Keep the physical or selected reference. Name hover shows the item. Cell clicks reveal explanations. Back from Details returns to comparison before the originating list |
| Enhancements | Category buttons, build and supply choices, spell or item identity, source and applied cells | Revalidate build on specialization change. Show the applicable acquisition or application advice. Exclude invalid options |
| Wishlist | Saved versions, relevance menu, grouping and ownership | Include class context. Unsaving changes membership once. Empty list offers browsing |
| Details | Header actions and dedicated disclosure buttons above read-only text and phase cells | Explain Guide and personal evidence separately. Only headers toggle. Phase hovers preserve source and qualification. Back or the Details toggle restores the list |
| Settings | Section navigation, toggle rows, bulk selectors, build and encounter choices, Restore and Back | Labels activate the associated checkbox once. Changes update the relevant views. Back restores selection and viewport |
| Scrolling | Scroll thumb, wheel, paging arrows and list viewport | Recycle rows without stale item tips. Boundaries must not navigate to empty pages |
| Native and host displays | Bag, bank, Baganator, merchant, quest, loot, trade, mail, profession, inspect, flyout and equipment overlays | Additive badges and advice only. Native mouse actions, item activation and gestures stay with the host. Disabled or invalid displays remove stale marks |
| Equipment Manager | Native set selection, ignored slots, double click and Equip | Preserve the native request count and clear invalid marks synchronously. One successful swap reconciles once. Failed and interrupted swaps recover without recurring work |

## Reproduction

Use the reserved Mac lane and the Lua 5.1 interpreter selected by the project wrapper. Run the Forever UI inspection unittest module against the candidate. The module's preview function accepts a private output path and writes HTML from simulated frame coordinates. Keep the generated inventory, mutation receipts and replay logs private. The permanent selection replay is separate from the four swap observations. Run the enumeration fault in its own process. Verify the exact package again for installation.

Source anchors include the build-pinned Camelot PaperDollFrame.lua lines 1549–1571, 2177, 2693–2728 and 3189–3241, the SharedXML dropdown width implementation at UIDropDownMenu.lua 1378 and the edit box Tab callbacks in Blizzard_AutoComplete/AutoComplete.xml. Local consumers are AcquisitionHighlights, ForeverItemDisplays, UI, ComparisonUI and Widgets. Do not infer in-game click reliability from supplied simulator events.
