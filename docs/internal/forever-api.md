# Forever client API reference

## Use the reference

The project pins Blizzard's complete exported interface source as a Git submodule at `vendor/reference/forever-ui-source`. The live pin follows the active `wowf` product installed on the player's G drive. The versioned lock also names any independently usable upcoming Forever builds. From a fresh development checkout, run these commands from the project root with Python 3.12 and Git.

```sh
python -m tools.forever_api hydrate
python -m tools.forever_api status
python -m tools.forever_api lookup C_TooltipInfo.GetBagItem
python -m tools.forever_api lookup TooltipDataProcessor.AddTooltipPostCall
python -m tools.forever_api lookup BAG_UPDATE_DELAYED
python -m tools.forever_api lookup SearchBoxTemplate
```

`hydrate` downloads the exact source revisions recorded by this project. `status` checks the live Git submodule pin, the export's own `version.txt`, Camelot project identity and each file named by Blizzard's generated documentation TOC. After hydration, lookups, audits and comparisons work offline. Each lookup prints the source path and line, the declaration where available, Blizzard UI uses and possible addon uses. To search the entire export directly, run `python -m tools.forever_api path` and use `rg` in that directory. The original source stays in its upstream repository. The addon package excludes the reference, its Git metadata, developer documentation and tools. [Version lock](forever-api-builds.json) · [Complete source checkout](../../vendor/reference/forever-ui-source) · [Blizzard's mirrored 71139 source](https://github.com/Gethe/wow-ui-source/tree/d9c22e32cb240afb82bb2ecefbb78ef935333f59)

### Which source answers which question

| Question | Where to look | What to check in the addon |
| --- | --- | --- |
| What can this function return? When is it restricted? | [Generated declarations](../../vendor/reference/forever-ui-source/Interface/AddOns/Blizzard_APIDocumentationGenerated) | Inspect arguments, nullable results, `MayReturnNothing`, secret values, restrictions and environment. Follow named structures into their definitions. |
| What does Blizzard do when an item tooltip opens, clears or refreshes? | [Tooltip data handler](../../vendor/reference/forever-ui-source/Interface/AddOns/Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua) and [item tooltip queries](../../vendor/reference/forever-ui-source/Interface/AddOns/Blizzard_APIDocumentationGenerated/TooltipInfoDocumentation.lua) | Trace which frame, owner, exact item and callback are present on first draw and refresh. Exercise missing data and a recycled bag row. |
| Who owns focus, keystrokes and the clear button? | [Native search XML](../../vendor/reference/forever-ui-source/Interface/AddOns/Blizzard_SharedXML/Shared/InputBox/InputBoxTemplates.xml) and [edit handlers](../../vendor/reference/forever-ui-source/Interface/AddOns/Blizzard_SharedXML/Shared/InputBox/InputBoxTemplates.lua) | Read the template hierarchy, its scripts and the hooks the addon adds. Exercise insertion and selection through the control. |
| Which variant actually loads? | Blizzard module TOCs, XML includes and [Camelot project constants](../../vendor/reference/forever-ui-source/Interface/AddOns/Blizzard_ProjectConstants/Camelot/ProjectConstants.lua) | Follow game-type conditions and load-on-demand dependencies. A file's presence alone establishes only that the export contains it. |
| What does a bag host supply? | The installed Baganator/Syndicator pair under `BBL_HOST_ADDONS` and the native bag implementation | Use the matching host versions. Test native and host bindings, first draw, same-item refresh, row reuse and late item data. Record a skipped host fixture explicitly. |

For example, on 71139 `C_TooltipInfo.GetBagItem` takes a bag index and a slot index. Blizzard marks it `MayReturnNothing` and marks its arguments `AllowedWhenUntainted`. A replay that always returns a filled tooltip table cannot establish the behavior of a cold bag hover. Test a missing result, the later matching item result and the case where the row has since been reused. Cite the declaration and the specific addon path. The implementation's timings and the player's observed result belong in separate evidence. [Exact declaration](https://github.com/Gethe/wow-ui-source/blob/d9c22e32cb240afb82bb2ecefbb78ef935333f59/Interface/AddOns/Blizzard_APIDocumentationGenerated/TooltipInfoDocumentation.lua#L137-L152)

### Inspect a change

```sh
python -m tools.forever_api audit --out build/forever-api/runtime.json
python -m tools.forever_api diff LIVE_SOURCE_SHA PREVIEW_SOURCE_SHA --out build/forever-api/delta.json
```

Replace the two SHA placeholders with full available source commits, or use `live` and a preview name printed by `status`. The audit reads the authored Lua modules in the Camelot addon TOC. It lists qualified API spellings, event names, global functions and possible widget methods, with file and line. Shared names, aliases, dynamic dispatch, mixins and third-party hooks need human review. For a changed contract, inspect return shape, readiness, restrictions and affected callers. The diff includes every changed file under `Interface`, including FrameXML, and points to recognisable declaration changes and possible addon uses. Use `git diff` between the two pinned source commits for the full patch. No direct match in the report still requires checking indirect uses of a changed dependency.

In the initial 71139 audit, 36 of 38 distinct qualified `C_` names in 18 authored modules matched generated declarations. Blizzard's professions UI itself calls one of the other two, `C_TradeSkillUI.IsTradeSkillLinked`. `C_Reputation.GetFactionDataByName` is a guarded lookup in `UI.lua` with a fallback. Its availability was unconfirmed in this export. These findings describe the static cross-check. Gameplay validation belongs to the player. [Professions consumer](../../vendor/reference/forever-ui-source/Interface/AddOns/Blizzard_Professions/Blizzard_ProfessionsFrame.lua) · [Runtime quality record](adr/2026-12-02-forever-runtime-quality.md)

## Keep live and upcoming builds in sync

The Mac documentation check runs **Wednesdays at 8:15 a.m. Pacific**. The publisher-data job follows at 9:25 a.m. Before starting work that depends on a client API, or after Battle.net patches, run `python -m tools.forever_api check-client`. This reads the launcher's `.build.info` over the pinned SFTP connection. A matching build uses the local reference with zero upstream requests. A changed installed build triggers a full source check immediately. If the PC is unavailable, the command reports the unknown live state and the prior verified pin remains available offline. `python -m tools.forever_api sync` performs the weekly live and preview discovery on demand. A machine with a matching launcher file can use `--build-info PATH`. Keep private build files, Windows configuration and receipts out of Git.

The Forever mirror recorded midweek contract changes on Thursday, November 12 and Friday, November 20, Pacific time. The first export added `C_TradeSkillUI.HasNoReagentCost` and changed two transmog declarations. The second changed `BNetGameAccountInfo` and added `C_BattleNet.IsGameAccountOnSameRealm`. None of the five symbols had a direct name match in the shipped first-party Lua. These are export timestamps. Weekly preview discovery plus the work-start build check covers known off-cycle live updates without a daily scheduled run. [November 12 export](https://github.com/Gethe/wow-ui-source/commit/bebcb6bf309cf41b41bd74f8ca651e6a105b2676) · [November 20 export](https://github.com/Gethe/wow-ui-source/commit/734f065329cff4992835b01a84f210a297db91b6)

1. Read the unique active `wowf` version. Read the mirror's Forever branch and find that exact `version.txt` in its history, even if Windows skipped a build. Retain the prior verified pin if the PC is unavailable or the mirror has no matching export. The command saves its observations and explains any hold.
2. Detect dedicated Forever preview branches and published Forever live source ahead of the installed PC. A historically shared Classic beta channel also needs a matching Forever version family and Camelot source identity. Other WoW products have independent APIs. Record official evidence of a new or renamed product channel before admitting it.
3. Keep each qualified future source at its own immutable revision under `build/forever-api/sources`. `python -m tools.forever_api path --lane NAME` prints that build's checkout. `lookup` and `audit` accept the same `--lane`. Open the live and preview trees side by side. A missing preview name is an explicit error. A retired preview drops out of the active lock and its prior Git revision remains available locally.
4. Save the timestamped observation under `build/forever-api/checks` and changed-file, contract and caller reports under `build/forever-api/diffs`. Review the live and preview results separately. Pin updates pair `docs/internal/forever-api-builds.json` with the live gitlink. Stage the two paths together, run `status` and the watcher tests, and commit only the reference changes. Preserve a dated project note for a material API change or an unresolved hold. An unchanged check needs no commit.
5. Keep evidence for an announced change, a reproduced preview behavior, and a verified live behavior distinct. Exercise affected addon paths against both source contracts and matching fixtures. Only a matching installed live build and its release checks can authorize an installation under the normal project procedure.

On December 2 the pinned SFTP check and the mirror both reported `1.60.1.71139`. Its API TOC listed 642 Lua files. The mirror published no dedicated Forever preview branch, and its shared Classic beta marker was `5.5.0.62071`. An offline comparison of real Forever builds 71091 and 71139 found two changed UI files and zero changed generated declarations. Builds 70755 to 71139 changed 64 UI files and nine indexed declarations. This gives the watcher a real unchanged-contract example and a real changed-contract example. [Mirror branches](https://github.com/Gethe/wow-ui-source/branches) · [71091 to 71139](https://github.com/Gethe/wow-ui-source/compare/c01a87b549bbc19e0f284c1616d18654c91297de...d9c22e32cb240afb82bb2ecefbb78ef935333f59)

On December 5 the pinned launcher check identified active Forever `1.60.1.71309`. The 71139-to-71309 source diff changed Quest Navigation and generated position-access declarations. The trait readers, item and weapon enchant APIs, bag mapping, tooltip accessors and Blizzard bag button handler used by Plan 25 match across both exports. The game data separately verifies the reviewed item and enchant graphs, earlier random-property families and the live talent changes. [Pinned UI source](https://github.com/Gethe/wow-ui-source/tree/e52e9b10ac9a55e7e3a7956f407da0872bf8a922) · [71309 scoring and gear receipt](../../data/raw/client/forever/runtime-compatibility-71309.json)

### Announcements awaiting an export

Record actionable, Forever-specific addon API announcements from Blizzard here with their publication date, source, affected calls or templates and the next evidence needed. A roadmap, content unlock or hotfix can warrant investigation without establishing a changed Lua signature. No specific upcoming addon API contract was verified in the December 2 check. [Blizzard's Forever roadmap](https://worldofwarcraft.blizzard.com/en-us/news/24303862/world-of-warcraft-forever-whats-next-panel-recap) · [Blizzard's December 1 Forever hotfixes](https://news.blizzard.com/en-gb/article/24315281/wow-forever-hotfixes-december-1-2026)
