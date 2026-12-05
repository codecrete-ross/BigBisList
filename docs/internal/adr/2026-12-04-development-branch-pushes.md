# Standing approval for development branch pushes

Accepted December 4, 2026 in the [Mac planning chat](thread://01a22f0d-b3fb-7e13-8eb3-190c2582075f?hostId=local).

The owner gave standing approval for ordinary Git pushes of approved BigBiSList work to development branches on the public `codecrete-ross/BigBisList` repository. This applies to plan branches and `codex/wow-forever`. Implementation chats can push follow-up fixes and rerun hosted CI under the same authorization.

The clarification came when a Windows FullData run on Plan 25 exposed a line-ending bug that the Mac run had missed. The immediate application is commit `67b5a8a9` on `codex/forever-plan25-gear-effects`. [Hosted Windows result](https://github.com/codecrete-ross/BigBisList/actions/runs/47485421362/job/145565831348)

Migration checkpoints and private character evidence stay in their private stores. Public release tags follow the [release playbook](../release-process.md).
