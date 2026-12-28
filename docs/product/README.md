# Big BiS List for WoW Forever

**Help a player decide what to equip, what to keep for another spec, what to get next and how to prepare it.** Start with the character, the goal and the gear they own. Name the complete change, what they give up, where to go and what remains uncertain.

A Retribution Paladin with Demonshear hovers a new shield. They need to know which weapon goes with it, whether they have that weapon, what comes off and which set would benefit. Without a verified Protection set, show the possible pairing as a preview. A Protection upgrade arrow over current Retribution gear could cause the player to discard the wrong item.

A second surprise is just as costly. Two mutually exclusive bag rings beat worn gear by 5 and 7 points for the same purpose. Only the stronger ring earns an arrow. The other gives up 2 points against the best owned choice. If the better ring leaves, recompute. If a vendor offers a second copy, compare a setup using it with what you already own. A swap from 100 to 96 loses 4 even if you can decline. A turn-in that consumes gear must show what disappears. Judge each quest choice against the gear you would already have after guaranteed rewards. Never invent a duplicate while inspecting what is already in the bag.

This is the current product definition for Forever. It describes intended behavior. For the evidence and actual delivery state, see the [audit baseline](baseline.md) and [implementation status](../internal/approved-plans/status.md). **Implementation is paused.** The [development proposal](tasks/plan.md) starts with [enforcement](tasks/enforcement.md). The [historical cases](tasks/regressions.md) define what it must catch before further addon work. No restart is authorized.

## Start with the player's decision

| Situation | Answer the player needs | Requirements |
| --- | --- | --- |
| A drop appears | Is this useful to me or another set? What comes off? | [Character](requirements.md#f03), [legal changes](requirements.md#f15), [badges](requirements.md#f22) |
| Choosing a target | What is worth pursuing for this build? What can I get now? | [Guides](requirements.md#f07), [relevance](requirements.md#f11), [sources](requirements.md#f24), [restrictions](requirements.md#f49) |
| At the bank | Which copies do I have? Would buying another help? | [Wear or acquire](requirements.md#f17), [ownership](requirements.md#f37), [Wishlist](requirements.md#f35) |
| Preparing for a run | What should I enchant or refill? What does it cost? | [Preparation](requirements.md#f29), [one window](requirements.md#f02), [controls](requirements.md#f32) |
| At a quest or vendor | Which reward wins, what else do I get and can I really buy this here? | [Rewards](requirements.md#f50), [directions](requirements.md#f51), [exact offers](requirements.md#f53), [route](requirements.md#f25) |
| Planning a run | Which slots improve here? Does the planned piece need a new enchant? | [Targets](requirements.md#f56), [planned gear](requirements.md#f29) |
| Playing another role | Which set am I using, when was it verified and how do I change it? | [Reference sets](requirements.md#f52), [item interactions](requirements.md#f54) |
| A change lands | Can I trust the first answer, keep valid work and understand what changed? | [Continuity and timing](requirements.md#f38), [updates](requirements.md#f41), [release](requirements.md#f45), [support](requirements.md#f47) |

## Four questions behind every recommendation

1. **What did the guide say?** Keep publisher, build, situation, exact item and rank together. A named outfit, an individual ranking and a conditional alternative mean different things.
2. **What should I wear?** Compare a legal complete action with a named equipped reference. Identify all incoming, retained and outgoing pieces that matter, their physical positions and the losses. Separately compare with the best usable combination already owned. State whether this is a copy I have, an additional offer, or a swap I pinned. Recompute separately for each purpose.
3. **How do I get it?** Preserve the grant, prerequisites, cost and alternatives the evidence supports. A clear, uncontested Wowhead claim for the exact Forever item is usable at the precision supplied. A group drop does not establish a particular boss or this character's access. Use a single qualifying route for seller, cost, currency, faction, standing and access.
4. **What can I trust?** Show a decisive restriction first. If a missing fact can change the result, say which fact, preserve other answers and retry when it arrives. Never silently price an unknown effect at zero or turn a preview into an upgrade. Check the model against independent, applicable examples. Still missing a recoverable answer means work remains.

Use the same answer for the same copy, purpose, inputs and reference in the list, equipment pane, Details, Compare, Wishlist, bag icon, link and hover. A context change that legitimately changes the answer must be visible.

## Terms that must stay consistent

| Term | Meaning |
| --- | --- |
| Active / preview | Active refers to the actual character and current equipment. A viewed spec, level or build is distinct. For another spec prefer an explicit verified set, then the last complete verified set worn in that spec. Otherwise show a preview. |
| Live / selected | Live reflects the reviewed regional unlock. Selected is the player's browsing choice. Omit the live claim when the clock or schedule is uncertain. |
| Owned / available | Owned requires a verified copy, location and observation. Available requires the applicable access checks for the stated action. Last-known bank contents carry their age. |
| Equip now / acquire | An immediate action needs a usable, present combination. A bank visit, missing partner or unresolved input changes that answer. A gain over worn gear may have no additional acquisition value. |
| Ranked / unranked | A publisher placed the exact variant for that situation, or supplied no matching position. Both can merit personal evaluation. Keep item quality separate from grade. |
| Upgrade | A supported positive result for a named purpose and baseline after the whole swap. Show important losses, uncertainty and other purposes. A grade alone cannot earn a personal badge. |
| Personal arrow | This accessible copy earns a legal best-owned gain for the active or configured second spec with a verified reference. Browsing, a worn-only gain, a forecast or a possible future set cannot qualify it. |
| Screened / compared | Screening checks eligibility. A completed comparison returns usable personal advice, including a loss. Count reused and newly computed answers separately. An item is still partial if one requested purpose remains unresolved. |
| Pending / held / excluded | Work is actively waiting with a retry event, a named dependency prevents a reliable answer, or a known restriction rules out the action. Say which applies. |
| Shown / total | Filtered membership and the named inventory it comes from. Neither equals visible rows, checked items or completed comparisons. Count acquisition components separately. |

## One familiar workspace

Keep the native WoW theme. Changing Leveling, Pre-Raid or Tier 1 changes the evidence and applicable choices. Keep Gear, Enchants, Consumables and Wishlist reachable in place. Preserve compatible filters, selection, scroll and focus. Multi-slot filtering, grouping a list and inspecting a worn copy are three different actions. Help the player tell them apart. Keep unsupported recommendations explicit and allow a return to the original task. Let a new player discover these actions from the ordinary game controls, including by keyboard. After an update a press must still act on its intended copy or cancel safely.

A real change to the character or gear initiates automatic assessment. Opening an item or hovering a bag copy requests its answer. Passive gear browsing, changing the viewed phase or hovering an internal reference reads results and can reprioritize existing work. Opening Enchants automatically checks the visible slots. Give equipped, owned, hovered, selected and visible gear priority. Painting a row, scrolling, expanding a group or inspecting the paper doll reads current results without starting another search. Offer an optional, scoped way to finish remaining work, cancel and resume. Leave equipment changes to the player.

## When we can call it useful

A player should be able to decide in time, explain the choice and complete it without coaching. Demonstrate that whole task first on a populated character, including a hard paired swap and a justified absence of a badge, across both bag interfaces. Require the same answer on a second visit. Counting rows, green tests or explanations of missing information cannot establish this. Count the [whole inventory of claims and unresolved facts](requirements.md#f55).

A guide change should safely reach players through one checked update per eligible collection cycle. Preserve unrelated choices and valid saved work. Check the actual published contents even when the guide is unchanged. Launch, unattended publishing, local installation and player verification have separate decisions.

## How to use these documents

- [Requirements F01–F56](requirements.md) define outcomes, checks and responsibilities. [Interaction inventory](../internal/forever-interactions.md) gives the control-level behavior. [Engineering ownership](../internal/agent-governance.md) identifies the module and verification route.
- [Review guide](review.md) explains what evidence would establish a result. [Audit baseline](baseline.md) records historical failures and limits. [Proposed work order](tasks/todo.md) is deliberately unchecked.
- [G7 · Feedback and revisions](tasks/feedback.md) is mandatory in Phase 1 and at every planning and development checkpoint. Reopen outcomes when their assumptions fail. Keep current guidance and evidence consistent.
- Current explicit player decisions take precedence. Keep [prior approvals](../internal/approved-plans/index.md) intact. Record a material reversal with its reason, affected tasks and replacement. Resolve a genuine conflict before changing the expected behavior. Never infer a new rule from an existing test or screen.

- Treat this directory at an exact Git commit as one specification. This page sets intent. [Numbered requirements](requirements.md) and the [retained decisions](decisions.md) supply the checks and preserved details. The [work order](tasks/todo.md) sets prerequisites. The release playbook governs release operations. Stop the affected decision on any inconsistency. A Page, brief or verification report must identify its source revision, link back and be refreshed or marked historical when it changes. No second editable acceptance list.
- [Release policy](../internal/release-process.md) and [installation procedure](../internal/forever-client-installation.md) retain their separate checks. Keep private captures, receipts and character evidence out of source control. Anniversary remains paused.

[Decision and maintenance responsibilities](../internal/adr/2026-12-28-forever-product-requirements.md)
