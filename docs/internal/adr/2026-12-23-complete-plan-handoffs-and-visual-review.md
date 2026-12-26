# Verify the full handoff and review the populated design

December 23, 2026. Applies to Plan 39 and future Big BiS List work.

## Why

The Plan 39 owner received all 110 blocks of the approved plan and three
specifications. Yet the installed Protection Paladin slot list opened on eight
unranked items. The layout replay counted rows in an outfit and accepted an
empty character pane. We need evidence of what players see as well as evidence
of what we sent.

## From approval to the original owner

1. Planning keeps the verbatim approval and a manifest of every linked
   specification, decision, attachment and constraint. Read the linked
   specifications. Include their full approved text, the project, branch,
   starting commit, acceptance criteria, exclusions and return address in the
   outgoing brief. Identify the purpose and private location of each reference.
   Keep screenshots, private prompts and client evidence out of Git and CI.
2. Check the exact prompt against the original sources before dispatch. Retain
   it privately. After registering the owner, check the actual returned thread
   ID against the index. Save the digest receipt. Use the same owner for
   corrections, including revised wording and later player decisions. If
   delivery is truncated or split, verify the ordered parts and send any
   omissions to that owner. Continue independent work.
3. The owner acknowledges the revision, named specifications, usable
   references, constraints and unresolved gaps directly to Planning. At the
   first checkpoint, map the requirements to work and tests. Read the map and
   original brief again after a restart or ownership transfer. Keep each
   specialist's relevant instructions complete and the overall responsibility
   with that one owner.
4. At review, return the map with an outcome for every requirement. Cite
   the approved section, expected player result, candidate revision, actual
   result and evidence. Identify gaps, their owner and next step. Preserve
   earlier failures. Explicitly flag deviations to Planning before treating
   a change as complete. Planning checks the map against the original brief
   and later decisions. A delivery receipt proves file delivery only.

## Offline verification

Use a clean project checkout with the verification tool. For a Pages approval,
include the complete private export in approved order, with the verbatim text
of all linked specifications. For plain text use the original document and
omit `--pages`. Supply separate documents as additional positional paths and
repeat `--reference` for each attached example. Keep paths private.

```sh
python3 -B -m tools.verify_plan_brief "$prompt" "$verbatim" \
  --pages "$pages" --reference "$example"
# After dispatch and registration, use the identical request and original files.
python3 -B -m tools.verify_plan_brief "$prompt" "$verbatim" \
  --pages "$pages" --reference "$example" --plan "$plan" --delivered-to "$returned_thread"
```

Compare the prompt, document and reference digests between checks. The tool
checks the supplied text, Pages links, file availability and registered
recipient. Planning still verifies that the manifest covers the original
approval. Only the owner can confirm receipt, access and implementation.

## Visual review before installation

For a redesign, show the player a private, fully populated side-by-side with
the original appearance before replacing the installed addon. Use the actual
candidate layout at matching scale, state and scroll. Include a full-size
view, name the revision, and label simulated art, character and item inputs.
Identify any references that could not be reproduced. Include narrow, busy
and failed-input cases, with working fallback behavior. Review the whole
window with an independent UX specialist. Account for every permanent
control, where each moved action went, before and after counts, first useful
ranked rows, clicks and nesting. Check the first visible result as well as
the settled one. A schematic, passing checks or a rectangle count alone
cannot settle the design.

For Plan 39, use the player's December 23 Protection Paladin, Survivability,
Tier 1 Wowhead slot list at scroll zero. Show the worn grade for each exact
slot when known, distinguish it from personal advice, put ranked wearable
gear first and retain access to acquisition items. Verify the paper doll,
the useful fallback and the consolidated controls against this screen.

Planning shows the evidence and relays the player's explicit decision for
the reviewed design to the installer. Record the comparison, revision and
decision privately. Pending, rejected, missing or materially changed designs
stay off the live client. Show material visual changes again. Keep unrelated
development, offline verification and isolated rehearsals moving. Ordinary
data-only updates retain their existing rules. Gameplay acceptance after
installation and approval for public launch remain separate decisions.

## Plan 39 development approval

On December 23 the player clarified the scope of the hold after it had
also prevented source edits. All remaining Plan 39 development may proceed,
including changes to the visible interface, bug fixes and verification.
The owner acknowledged the clarification and will return a new comparison.

For this hold, defer every installation, including automatic and data-only
updates. Planning must show the fully populated final candidate beside the
player's original screenshot and relay explicit approval of that exact
design before any installation. Review 4 remains a draft. Recheck any
material change with the player. Gameplay acceptance and public launch
approval remain separate.

## Review 10 installation decision

On December 24 the player approved the displayed Review 10 design and
requested its installation. The earlier hold is lifted for one replacement
with the qualified Forever package from
`15b49a4e32b7a98ff467cc54b39c0868c006dd34`. Planning checked the exact
screenshot, comparison, reviewed source and package and relayed the decision
to the Plan 39 owner. The approval evidence stays private.

The owner must reconcile the test-only shared branch advance against the
reviewed revision and verify the current live client, previous files,
rollback and ordinary player access. This decision covers no replacement
build, automatic installation, public launch or gameplay acceptance.
