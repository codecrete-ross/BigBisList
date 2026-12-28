# How a Forever change earns credit

[Product definition](README.md) · [Requirements](requirements.md) · [Baseline](baseline.md) · [Engineering checks](../internal/agent-governance.md)

Use this review for a proposed change to a player task. Keep the record with the change or its existing evidence. Do not create a parallel reporting system. Preserve private evidence locally. This procedure cannot authorize a paused task, an installation or a release.

## Enforcement before implementation

The proposed [first phase](tasks/enforcement.md) must show that these reviews can stop a change. Use the [historical challenges](tasks/regressions.md) to separate a detected defect from an unrelated failure. Require evidence for the exact candidate. The implementer cannot approve a weaker expectation. The scorecard must retain the failing case until a real change fixes it.

## At every decision

Use [G7](tasks/feedback.md) during planning, development and review. Attach new evidence to the existing decision. Reconcile affected instructions and earlier results before handoff or completion. If a significant defect escaped review, include its [retrospective and prevention](tasks/feedback.md#learn-from-defects-that-escaped-review). Preserve the original result and the reason it no longer suffices.

## Before a change

Choose one decision the player should be able to make. Name its F numbers, the neighboring tasks that could break and the person responsible for the complete result. Identify the old behavior and the deliberate change. Resolve disagreements with current requirements before altering any expected result. A test can faithfully describe a bug.

Write down the expected action independently of the implementation. Use a complete, valid outfit with a separately evaluated gain and a tempting false gain. Include the relevant item links, slots, positions, purpose, locations, current build and facts that can arrive late. Keep the incomplete historical reproduction as a separate case. For an interface change, give the reviewer the goal before showing the intended route.

### A reusable review record

Use one short record per workflow. Reuse an existing receipt by reference. Mark an unavailable check with the missing evidence, impact, owner and next verification step.

| Field | Record |
| --- | --- |
| Decision | Player goal, F numbers, changed rule, previously supported actions to preserve |
| Baseline | Installed receipt and previous behavior, candidate commit and package identity, client and host, guide revision, actual or constructed character |
| Independent expectation | Whole legal action with exact copy and purpose, expected loss, negative example, known missing input, source or independent arithmetic |
| Observations | First response, final result, first wrong answer if any, disqualifying fact, interruptions, returns and adjacent surfaces |
| Adversarial control | Which plausible defect was introduced in isolation, and which intended assertion caught it |
| Cost | Cold, warm, invalidated, recovered and idle observations on equivalent inputs, including input callback and work after paint |
| Findings | Reference, expected and observed behavior, affected rules and consumers, decision and rationale, authority, current guidance, reopened results and review evidence. Link related work or explain why none changed. |
| Disposition | Supported scope, failed cases, untested scope, prior evidence invalidated, owner and evidence pointers. Record delivery, player acceptance and release separately. |

**Example to use before editing a tooltip.** For F03, F15 and F22, a Ret Paladin carries a sword and a shield with Demonshear equipped. In the absence of a verified Protection set, neither hover can promise a personal Protection gain. Both must identify the partner if the opportunity needs both. Repeat with a verified Protection set and a known positive. Remove the partner. Intentionally hide one name or keep the obsolete glyph and prove the exercise detects it. These are expected outcomes. Record observations separately.

## Observe the actual outcome

1. Bind each claim to an exact package, input and entry point. Record first visible content and final stable content separately. Check real item text, slot, rank color, location, glyph and chosen reference. Internal callbacks or a successful exit code alone cannot establish visibility.
2. Start with an independently enumerated inventory. Retain one terminal disposition per identity and context. Distinguish new comparisons, validated reuse, exclusions, holds and components. Track pending, cancelled, failed and superseded attempts separately. A completed traversal cannot turn a failed lookup into an answer.
3. Check the opposite case at the same entry point. Reject the wrong hand, same-rounded stale ring, missing badge, hidden positive, unsupported gain or late previous selection. A broken case that stops on an unrelated row is an invalid test.
4. Use a fresh process with a real previous writer, an interrupted session, reload and relog. Count scoring calls at the actual scorer. Verify a positive control increments the counter. Time the same useful result on all paths through the last visible change and completion of scheduled work.
5. Report a failed observation even if a repeat passes. When two versions or hosts disagree, isolate the changing input first. Narrow the claim if the discrepancy remains. Preserve earlier results.

### First use without coaching

Give each reviewer only the applicable goal below and the character state. Keep this page and the expected answers away from them. Start with a populated character, native styling and usable keyboard and mouse controls. Have fresh reviewers try narrow and wide cases on equivalent unseen examples. Repeating a route measures recall. Record which exposure came first. Simulated reviews and in-game player verification are separate.

| Prompt to give the reviewer | What the observer checks privately |
| --- | --- |
| Your bags are full. What would you use now or keep for your other role? Why? | Inspect both halves of the weapon change. Compare a missing and a verified second set. A personal claim must have a valid baseline. |
| You’re tanking tonight and want survivability. You have currency for one ring and can visit the bank before the raid. Would you spend it today? What would you wear now and for the raid? | Fix a purpose, route and cost. Include a carried, unranked gain, a stronger second ring, a bank alternative and a same-looking loss. Identify the precise replacement. |
| You’re moving from Pre-Raid to Tier 1 to tank. Plan helmets and bracers together. Check their enchants and leave with two spare doses of your consumable. The bank is closed. Return to the same item. | Head is already enchanted. Wrist needs work. Give an active buff, one carried spare and stale bank information. The player needs one more dose to carry. A purchase is uncertain. Check focus and scroll on return. |
| A guildmate links 14624. Where is it from and what is unknown? Return to your previous selection. | Start with Rings active on Ret. The chest can be found. Distinguish the group drop from an unknown boss or effect. Clear the lookup back to the same filters, selection and scroll. |
| An item outside the guide looks useful. Would you keep it? Why can’t you use a different item your friend mentioned? | Seed one verified unranked gain and a Warrior-only item on Ret. Verify that the reviewer can explain the gain from the actual worn swap and find the excluded item with its restriction. |
| How much gear is still worth checking? Predict which items the next action will cover. Start it, pause for a pull and finish when ready. | Seed unfinished eligible work and one unresolved item. Interrupt during real work. Check that cancellation stops optional work, preserves another consumer and resumes valid results for the same selection. Change build separately and reject any late old answer. |

Record what the reviewer tried first, what they predicted before acting, their explanation in their own words, the visible evidence they pointed to, wrong turns, help needed and final location. A plausible alternative route can satisfy the goal while an absent required shortcut still fails its own check. A coached completion does not establish discovery. Unsafe first advice fails immediately even if the final screen recovers. Record recoverable navigation mistakes separately. Rerun the affected task on an unseen case after a correction. Never infer population-wide usability from a small sample.

## Decide which evidence is allowed to change

| Check | Independent input | Required control |
| --- | --- | --- |
| Product behavior | A fixed historical or constructed case, with sources and writer frozen | A guide refresh alone cannot rewrite the example. Change an expected behavior only with a documented decision. |
| Published content | Original response, provenance, exact claim, eligible neighbors, held siblings and observed display | Accept a genuine new rank. Reject duplicate or displaced claims, redirects to the wrong article and changed unrelated sections. |
| Upgrade and invalidation | A prior and incoming package with matching, source-only and numerical changes | Preserve unaffected work. Refuse stale results before the first paint. Verify corrected and interrupted relogs. |
| Environment | Intended client, receipt, ZIP and Git content, publisher revision, fixture and clock | A mismatch invalidates the comparison before any product or performance conclusion. |

When a check fails, classify the cause before changing code, data or expectations. Keep invalid source material held, keep a broken harness visibly unresolved and keep an actual product regression open until a known-bad case fails for the intended reason and the corrected case passes. Apply the existing [verification workflow](../internal/forever-verification.md) for candidate checks and the [release playbook](../internal/release-process.md) for publication.

## What cannot substitute for acceptance

- A technically passing branch cannot resolve an unsafe answer, lost capability, missed budget or unverified live assertion.
- A prototype, render or smaller button count cannot establish that a player can finish a task. Use the actual populated candidate beside both original screenshots. Label all simulated elements. Require the player's explicit design and replacement decision before installation.
- A qualified local development package does not establish a strict public pass. Keep ongoing broad coverage separate as required by the existing policy. An observed functional regression blocks installation until resolved.
- A successful installation establishes which files arrived. The player verifies gameplay on the exact package. Only separately authorized public release and activation can lead to autonomous data publishing.
