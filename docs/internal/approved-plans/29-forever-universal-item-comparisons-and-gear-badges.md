# Plan 29 — Universal item comparisons and gear badges

Start after Plan 28. **Whenever the player can view a piece of equipment, Big BiS List should be able to tell them how it compares to their gear.** Earned badges should appear automatically on supported item icons, and hovering should provide the same personal advice regardless of where the item appears.

## 1. Fix vendors and missing item information

Use Pix Xizzix, the Tarnished Undermine Real vendor in Booty Bay, as the primary regression case. [Original investigation](</Users/kehlankrumme/Documents/Big BiS List/.migration/staging/forever-integration/merchant-sources-71346/report.json>)

- Support ordinary purchases, alternative currencies, mixed costs, limited stock, multiple pages and Buyback.
- Obtain the merchant item ID independently when its full link is unavailable. Request missing information and update the badge and stationary tooltip automatically when it arrives.
- Allow players to evaluate gear they cannot currently afford. Keep purchase restrictions separate from equipment comparisons.
- Display available guide information immediately. Show a pending or unavailable explanation when a personal comparison cannot yet be established. Never silently omit advice for identified equipment because its information arrived late.

## 2. Expand comparison coverage

Inventory every equipment display supported by the active Forever client and implement the following coverage.

| Item source | Required additions |
|---|---|
| Vendors | Complete purchase and Buyback coverage |
| Auction House | Browse results, individual listings, bids, owned auctions and selling |
| Trading | Incoming, outgoing and equipment presented for enchanting |
| Mail | Inbox previews, opened attachments and outgoing attachments |
| Professions | Recipe lists, learned and unlearned recipes, linked professions and identifiable equipment outputs |
| Character | Equipped gear, equipment flyouts and alternative equipment selections |
| Inspect | Another player's equipment, evaluated for your character |
| Storage | Personal and guild banks where supported, alongside native bags and Baganator |
| Rewards | Quest previews, rewards, loot windows, group rolls and identifiable reward notifications |
| Item previews | Chat links, action buttons, dressing-room equipment and other supported item previews |
| Other addons | Standard Blizzard item tooltips exposed through third-party interfaces |

Verify each surface against the build-pinned Blizzard implementation. Record any genuinely inaccessible or unsupported display, its technical limitation and the available fallback.

**Default badge policy:** retain existing upgrade and situational artwork, thresholds and spec precedence. Extend earned badges to supported preview icons. Sidegrades and downgrades remain available through tooltip advice.

## 3. One comparison shared everywhere

- Extend the existing item identification, comparison, badge and tooltip systems. Each surface supplies its exact item identity, quantity, ownership context and visible button.
- Distinguish owned physical copies, additional purchasable copies and hypothetical previews. Preserve exact variants, enchants, unique-equipped restrictions and legal weapon, ring and trinket combinations.
- Compare against the player's best legal owned equipment for each applicable spec and purpose. Preserve explicit Compare references and equipped-item comparisons.
- Compact tooltips, Alt details and badges must agree. Support ordinary item tooltips, clicked item links and native side-by-side comparison tooltips without duplicate advice.
- Preserve existing Gear Highlights and tooltip settings. Add independent controls for newly supported display categories, enabled by default.
- Clear obsolete advice immediately when buttons are recycled or the underlying item changes. Handle late information, failed requests, restrictions, combat and stationary hovers without requiring the player to move their cursor.

## 4. Performance and persistence

- Share completed and in-flight comparisons across every surface. Identical requests perform the calculation once, including when several windows display the same item.
- Prioritize hovered equipment, followed by visible equipment. Never scan an entire vendor catalog, Auction House inventory or recipe database merely because its window opened.
- Restore valid saved comparisons, including confirmed no-badge decisions, on the first eligible draw.
- Preserve Plan 28's zero-comparison requirement for passive guide browsing. Explicit Compare and external equipment inspection retain their appropriate calculation paths.
- Retain Plan 27a's adaptive scheduling, ordinary frame budgets and event-driven updates. Require zero recurring work after settlement.

## 5. Verification and delivery

- Replay the 17-item Undermine Real fixture with complete, delayed and permanently unavailable links. Verify recovery without a merchant refresh or cursor movement.
- Exercise every supported source through its actual controls. Cover cold opens, reloads, scrolling, recycled rows, page changes, simultaneous displays, ownership changes, combat and missing information.
- Verify consistent advice across all 28 specs and supported purposes. Include duplicate rings, unique-equipped items, random variants, conditional effects and inspected equipment.
- Inject missing badges, stale comparisons, incorrect ownership, lost tooltip updates and duplicate scoring. Each fault must fail its intended check.
- Measure requests, queued jobs, scores, writes, visible results and ten settled minutes of idle behavior independently.
- Feed new runtime paths and controls into Plan 27's ongoing coverage work. **Outstanding exhaustive coverage does not block installation or subsequent plans**, consistent with Plan 27c.
- Batch verification, reuse validated checkpoints and minimize unnecessary model calls.

On approval, archive the plan verbatim and assign one GPT‑6.2 Sol Max implementation chat. Begin from the verified Plan 28 handoff, integrate into `codex/forever-integration`, qualify the exact candidate locally and through hosted FullData, rehearse rollback, and verify the G-drive installation under the ordinary player account. In-game acceptance remains with the player.

Dedicated integrations for additional third-party addon interfaces are outside the initial scope unless specifically selected.
