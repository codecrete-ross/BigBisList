# One integration branch for Forever development

On December 10, 2026 the player asked for one branch containing the full Forever update. Use `codex/forever-integration` to review the combined source. Plan owners can continue their work on the existing branches and merge subsequent verified fixes into the integration branch under their original commit IDs. [Integration branch](https://github.com/codecrete-ross/BigBisList/tree/codex/forever-integration)

| History included | Tip at consolidation | What it contributes |
| --- | --- | --- |
| `codex/forever-plan27-connected-storage-evidence` | `a78b9695` | Plan 27 and 27a, rebuilt Guide data, player-facing fixes, and corrected regression checks |
| `codex/forever-plan28` | `9e49c4b1` | Stat priorities, Spec guide, Top 3 per slot, Pre-Raid Dungeons, and their browsing tests |
| Local `codex/wow-forever` | `a3823b3c` | Approved plans, decisions, and qualification and installation records |

The two plan branches share installed UI-test commit `8d95409d`. Their merge retains the reviewed versions of the regression runner and UI model, including the Plan 27 SpellBook return check and all three Plan 28 browsing models. Older Forever branch tips are reachable through these histories. The original refs identify the source of earlier checks and rehearsals. [Reviewed conflict resolution](../../../.migration/staging/plan28/rebuilt-plan27-resolution-a78b9695-9e49c4b1/resolution.json)

The integration branch allows joint development review while the Plan 27 owner qualifies the exact installation candidate. The Plan 28 owner still reconciles the combined source against the verified installed Plan 27 commit before final generation, FullData, and deployment. The installation receipt identifies the build running on G:. [Plan sequencing](2026-12-10-overlap-forever-guide-view-development.md) · [Current installation](../../../.migration/receipts/current-forever-install.json)
