# Trust explicit Wowhead Forever acquisition facts for every item

Accepted December 23, 2026 at the player's direction during [Plan 39](../approved-plans/39-forever-redesign-and-public-release.md).

## Reason for the change

[Plan 31](2026-12-13-forever-item-discovery.md) allowed authoritative Forever evidence or independent corroboration. We wanted to avoid carrying a legacy source into Forever, counting a token as the item it buys or confusing a recommendation with a drop. The [raid compiler](https://github.com/codecrete-ross/BigBisList/blob/1401016644553638a781c6372bd148ae586a1cb1/tools/forever_raid_guides.py#L686-L715) required agreement among Wowhead, Icy Veins and a tracker for direct raid drops. Earlier routes also depended on narrow catalog and link matches. That left valid sources out even when the publisher stated them clearly.

## Decision

Treat explicit Wowhead Forever acquisition information as authoritative on its own unless evidence conflicts. This supersedes any additional corroboration requirement for those facts in Plans 31, 33, 38 and 39 and their consumers. Keep the historical approved texts intact. The rule covers every existing and future item in every phase, including leveling gear, non-equipment, recipes, reagents, tokens, consumables, enchants and quest items. It applies regardless of the player's selected recommendation publisher.

- Accept an unambiguous relation to the exact item or variant from the Forever database, tooltip or published guide, including plain source text. Preserve the source, revision and precise claim. Require no second site, tracker entry or separate manual approval for a clear, uncontested fact.
- Confirm each stated fact independently. If the vendor is known but the cost is missing, show the vendor. If only the profession is known, show it without inventing a recipe. A source for a token establishes how to obtain that token. The redemption and finished reward need their own stated relationship, which Wowhead can also supply.
- Keep compatible alternatives and distinguish faction, class, phase and variant differences. Missing coverage elsewhere is not a conflict. A genuine contradiction holds only the disputed fact for review. Preserve competing evidence and previously verified history, flag the disagreement and keep all unaffected facts available.
- Listing an item in an outfit, an unrelated link, a comment or a page marked unconfirmed does not establish an acquisition method. Match the correct game version and identity. Retain the existing evidence rules for claims from other sources.

## Application and checks

Reprocess the existing catalog and apply this decision through the same daily, Wednesday, on-demand and recovery collection paths. Carry the results through search, filters, list rows, Details, tooltips and eligibility checks. Verify examples from every item category including a Wowhead-only fact, a conflicting claim, separate valid sources, missing details, identical names on different IDs and a token exchange. Report confirmed sources, partial details and unresolved conflicts separately.

This decision concerns acquisition. Keep personal access, ownership, stats, effect mechanics, comparisons, recommendation order, set credit and release acceptance independent. A source-only change must preserve valid numerical results. The [release decision](2026-12-23-forever-redesign-and-public-release.md) remains in force.
