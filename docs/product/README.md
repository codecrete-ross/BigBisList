# Big BiS List for WoW Forever

**Help a player decide what to equip, what to keep for another spec, what to get next and how to prepare it.** Start with the character, the goal and the gear they own. Name the complete change, what they give up, where to go and what remains uncertain.

A Retribution Paladin with Demonshear hovers a new shield. They need to know which weapon goes with it, whether they have that weapon, what comes off and which set would benefit. Without a verified Protection set, show the possible pairing as a preview. A Protection upgrade arrow over current Retribution gear could cause the player to discard the wrong item.

This is the current product definition for Forever. It describes intended behavior. For the evidence and actual delivery state, see the [audit baseline](baseline.md) and [implementation status](../internal/approved-plans/status.md). **Implementation is paused.** The [development proposal](tasks/plan.md) starts with [enforcement](tasks/enforcement.md). The [historical cases](tasks/regressions.md) define what it must catch before further addon work. No restart is authorized.

## Start with the player's decision

| Situation | Answer the player needs | Requirements |
| --- | --- | --- |
| A drop appears | Is this useful to me or another set? What comes off? | [Character](requirements.md#f03), [legal changes](requirements.md#f15), [badges](requirements.md#f22) |
| Choosing a target | What is worth pursuing for this build? What can I get now? | [Guides](requirements.md#f07), [relevance](requirements.md#f11), [sources](requirements.md#f24), [restrictions](requirements.md#f49) |
| At the bank | Which copies do I have? Would buying another help? | [Wear or acquire](requirements.md#f17), [ownership](requirements.md#f37), [Wishlist](requirements.md#f35) |
| Preparing for a run | What should I enchant or refill? What does it cost? | [Preparation](requirements.md#f29), [one window](requirements.md#f02), [controls](requirements.md#f32) |
| A change lands | Can I trust the first answer, keep valid work and understand what changed? | [Continuity and timing](requirements.md#f38), [updates](requirements.md#f41), [release](requirements.md#f45), [support](requirements.md#f47) |

## Four questions behind every recommendation

1. **What did the guide say?** Keep publisher, build, situation, exact item and rank together. A named outfit, an individual ranking and a conditional alternative mean different things.
2. **What should I wear?** Compare a legal complete action with a named equipped reference. Identify all incoming, retained and outgoing pieces that matter, their physical positions and the losses. Separately compare with the best usable combination already owned.
3. **How do I get it?** Preserve the grant, prerequisites, cost and alternatives the evidence supports. A clear, uncontested Wowhead claim for the exact Forever item is usable at the precision supplied. A group drop does not establish a particular boss or this character's access.
4. **What can I trust?** Show a decisive restriction first. If a missing fact can change the result, say which fact, preserve other answers and retry when it arrives. Never silently price an unknown effect at zero or turn a preview into an upgrade.

Use the same answer for the same copy, purpose, inputs and reference in the list, equipment pane, Details, Compare, Wishlist, bag icon, link and hover. A context change that legitimately changes the answer must be visible.

## Terms that must stay consistent

| Term | Meaning |
| --- | --- |
| Active / preview | Active refers to the actual character and current equipment. A viewed spec, level or build is distinct. Name any separately verified equipment reference. |
| Live / selected | Live reflects the reviewed regional unlock. Selected is the player's browsing choice. Omit the live claim when the clock or schedule is uncertain. |
| Owned / available | Owned requires a verified copy, location and observation. Available requires the applicable access checks for the stated action. Last-known bank contents carry their age. |
| Equip now / acquire | An immediate action needs a usable, present combination. A bank visit, missing partner or unresolved input changes that answer. A gain over worn gear may have no additional acquisition value. |
| Ranked / unranked | A publisher placed the exact variant for that situation, or supplied no matching position. Both can merit personal evaluation. Keep item quality separate from grade. |
| Upgrade | A supported positive result for a named purpose and baseline after the whole swap. Show important losses, uncertainty and other purposes. A grade alone cannot earn a personal badge. |
| Screened / compared | Screening checks eligibility. A completed comparison returns usable personal advice, including a loss. Count reused and newly computed answers separately. |
| Pending / held / excluded | Work is actively waiting with a retry event, a named dependency prevents a reliable answer, or a known restriction rules out the action. Say which applies. |
| Shown / total | Filtered membership and the named inventory it comes from. Neither equals visible rows, checked items or completed comparisons. Count acquisition components separately. |

## One familiar workspace

Keep the native WoW theme. Changing Leveling, Pre-Raid or Tier 1 changes the evidence and applicable choices. Keep Gear, Enchants, Consumables and Wishlist reachable in place. Preserve compatible filters, selection, scroll and focus. Multi-slot filtering, grouping a list and inspecting a worn copy are three different actions. Help the player tell them apart. Keep unsupported recommendations explicit and allow a return to the original task.

Opening the relevant context requests answers automatically. Give equipped, owned, hovered, selected and visible gear priority. Painting a row, scrolling, expanding a group or inspecting the paper doll reads current results without starting another search. Offer an optional, scoped way to finish remaining work, cancel and resume. Leave equipment changes to the player.

## How to use these documents

- [Requirements F01–F49](requirements.md) define outcomes, checks and responsibilities. [Interaction inventory](../internal/forever-interactions.md) gives the control-level behavior. [Engineering ownership](../internal/agent-governance.md) identifies the module and verification route.
- [Review guide](review.md) explains what evidence would establish a result. [Audit baseline](baseline.md) records historical failures and limits. [Proposed work order](tasks/todo.md) is deliberately unchecked.
- [G7 · Feedback and revisions](tasks/feedback.md) is mandatory in Phase 1 and at every planning and development checkpoint. Reopen outcomes when their assumptions fail. Keep current guidance and evidence consistent.
- Current explicit player decisions take precedence. Keep [prior approvals](../internal/approved-plans/index.md) intact. Record a material reversal with its reason, affected tasks and replacement. Resolve a genuine conflict before changing the expected behavior. Never infer a new rule from an existing test or screen.
- [Release policy](../internal/release-process.md) and [installation procedure](../internal/forever-client-installation.md) retain their separate checks. Keep private captures, receipts and character evidence out of source control. Anniversary remains paused.

[Decision and maintenance responsibilities](../internal/adr/2026-12-28-forever-product-requirements.md)
