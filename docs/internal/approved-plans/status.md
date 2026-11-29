# Implementation status

At handoff, record the implementation chat and the repository path, branch and starting commit. Update this record when the implementation chat sends its report or the player supplies live results. Keep the [approved texts and chat links](index.md) intact. Include local and live verification separately, outstanding work and reasons, and relevant commits, PRs and evidence.

## Historical handoffs recorded on 2026-11-29

The entries below reflect this planning chat's recorded handoffs and commits present on `codex/wow-forever`. A commit records landed work. Record full acceptance when supported by the implementation report or player evidence.

| Approved plan | Recorded outcome and evidence |
| --- | --- |
| [01 · Persistent results and tooltips](01-cache-and-tooltips.md) | `daf6684f` landed and the planning chat recorded a local deployment. Matching inputs restored all five views with zero repeated scans or scores in the replay. The cached Guide viewport exceeded the original 100 ms target in that report. Live flight-path acceptance was pending. |
| [02 · Group gear advice](02-group-gear-advice.md) | Paused before code changes. The user approved revised role labels in plan 03 and resumed the same implementation chat. [Role-advice decision](../adr/2026-11-25-role-advice.md) |
| [03 · Revised role advice](03-role-advice-revision.md) | `4975e4b0` landed the revised gear-advice and quest-reward work. |
| [04 · Guide slot repair](04-guide-slot-repair.md) | `2772e435` landed the Guide progress and slot-repair change. |
| [05 · Startup, rewards and tank gear](05-login-quest-and-tank-gear.md) | `87a6ef16` landed startup warmup, quest-reward priority and tank armor eligibility changes. |
| [06 · Stat audit and slot-first Endgame](06-roster-audit-and-endgame.md) | `503b4db5` landed the stat arithmetic and slot-first Endgame work. `37e32ebc` added derived-stat evidence and qualified leveling swaps. |
| [07 · Bag badges, tooltips and gear views](07-bag-badges-tooltips-and-gear-views.md) | `02a8437f` landed the bag badge, restricted tooltip and Pre-Raid comparison changes. The player subsequently reported bag badge delays, leading to plan 08. |
| [08 · Badges on the first draw](08-item-badges.md) | `f0f8c8f7` landed first-draw badges. After the player reported gear-swap, bag redraw and remote-bank issues, `9e1feb79` landed follow-up work in the same chat. Live confirmation of that follow-up is outstanding in this planning record. [Badge timing decision](../adr/2026-11-27-badge-timing.md) |

The project owner set the model at creation and the direct reporting procedure on 2026-11-29. [Implementation chat decision](../adr/2026-11-29-implementation-chats.md)
