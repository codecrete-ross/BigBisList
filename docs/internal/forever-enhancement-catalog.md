# Forever enhancement catalog

The independent catalog work for [Plan 30](approved-plans/30-forever-enchantments-and-consumables.md)
provides the Pre-Raid recommendation data. Plan 29 was installed at `79427ec9`. Plan 30 builds on the subsequent verified Plan 32 installation at `6500562e`.

## Sources and compilation

- The Forever scrape manifest registers 28 dedicated Wowhead guides alongside
  the Method and Icy Veins review addresses. The normalized archive records the
  author, revision, source and SHA-256 for 28 Wowhead and 27 Method guides.
  Method returned HTTP 404 for Discipline. Icy Veins returned HTTP 403 to
  scripted collection. The dated Discipline claims in the review use the
  published gear and consumables pages read through the web research tool.
  The review also records Icy Veins cross-checks for Assassination, Subtlety,
  Elemental and Protection Paladin. [Discipline enchants](https://www.icy-veins.com/wow-forever/discipline-priest-healer-pve-gear-best-in-slot) · [Discipline consumables](https://www.icy-veins.com/wow-forever/discipline-priest-healer-pve-consumables-consumables)
- The December 9 BiS inputs supplied the dedicated guide links and an
  independent cross-check of 51 outfits. All 486 encoded enchanted positions
  resolve to exactly one applied effect and agree with the declared equipment
  restrictions. Outfit choices and dedicated recommendations differ at some
  positions. The catalog preserves those differences as review evidence.
- The installation baseline is Forever 1.60.1.71427. The interface pin is
  `28a0b3411eda620d36866662e04400b8d27cdd2f`. The verified DB2 export
  through 115033 has SHA-256 `22001573647b690d796c66827aa1968dc3e582d61224a69f424ff457367db083`.
  The matching [hotfix capture](https://github.com/wowsims/gamedata/tree/8788efccaf65504394d5f8bb5f28d6f7c589dd3c)
  through 115062 was checked against the export. SpellMisc changed outside
  the selected spells. SpellReagents comes from the base CSV and needs every
  applicable cache row, including changes older than the SQLite export.
  The applied name for 1503 now says HP +150. The selected item, spell and
  outfit identities are unchanged. The 71427 acquisition feed returned 404.
  Keep the separately attributed 71346 observations until refreshed.
- A linked formula teaches a spell, a service casts it, and a purchased
  enhancement item has its own use binding. All three can point to the same
  applied enchant. Acquirable products require a published or observed route.
  For example, Crusader formula `16252` teaches cast `20034`, which applies
  effect `1900`. The scroll `273566` has a client binding and stays
  outside the acquisition options. [Wowhead enchanting overview](https://www.wowhead.com/forever/guide/professions/enchanting/overview) · [Method recipes](https://www.method.gg/wow-forever/all-enchanting-recipes-and-best-enchants-in-wow-forever)
- The catalog keeps published recommendations, alternate ranks, purpose and
  build qualifications, exact aura and enchant identities, and concrete
  acquisition routes when there is evidence. Character auras, per-weapon
  applications, exclusive choices and shared cooldowns have separate fields.
  The server's stacking behavior is publisher-reviewed and awaits in-game
  acceptance. [Wowhead stacking guide](https://www.wowhead.com/forever/guide/consumables-elixirs-stacking-overview-guide)

## Refresh

`python -m tools.forever_enhancement_sources --bis-cache <wowhead-bis-cache> --state-dir <private-cache>`
replays normalized publisher evidence from SHA-verified responses. Add
`--online` for a scoped collection. The weekly refresh writes an intake report
and a candidate when the publisher changes. Failed or blocked fetches retain
the accepted catalog and record the last verified revision. The weekly hook
leaves a changed candidate for review without writing it into the release
worktree.

`python -m tools.forever_enhancement_facts --help` describes the inputs for
rebuilding the scoped client facts. Use the verified 71427 export and its matching receipt. A subsequent matching client capture supplies the
validated hotfix cache and build-pinned DB2 layouts. The same inputs yield the
same scoped facts. The acquisition intake reads build-matched vendor, loot,
quest and trainer observations through the existing Efficient Games importer.

`python -m tools.forever_enhancement_catalog` compiles
`data/canonical/forever/enhancements.json` and `EnhancementsForever.lua`.
Use `--check` to verify both files. The normal Forever generator checks the
same Lua archive. Full publisher HTML, DB2 archives, credentials and player
records stay outside Git.

## Protection Paladin

The dedicated guide recommends Superior Deflection for a defensive wrist
slot and Greater Spellpower for an offensive wrist slot. It recommends
Agility and Crusader for the corresponding weapon choices, and Greater
Stamina and a Thorium Shield Spike for the shield. The separate defensive
outfit uses Lesser Block, along with a spell power necklace. These differences
stay visible in the catalog audit. The Life Steal link refers to the proc
`20004`. The independent spell record establishes that service `20032`
applies Lifestealing `1898`. [Dedicated guide](https://www.wowhead.com/forever/guide/classes/paladin/protection/enchants-consumables-pve-tank) · [Lifestealing spell](https://www.wowhead.com/forever/spell%3D20032/enchant-weapon-lifestealing)


## Runtime and verification

The Pre-Raid scope above describes the source of these recommendations.
[Preparation requirements](../product/requirements.md#f29) keep Enchants
and Consumables reachable in every phase. Label a Pre-Raid reference.
Use only applicable advice for the actual level, item, spec and purpose.
Worn and carried facts remain useful even without a matching recommendation.
The historical runtime description below is not a phase visibility rule.

The Camelot TOC loads the generated catalog after PublishedGear and the
runtime after the existing item display module. The workspace warms only
the existing six personal gear views. Enhancements draws the selected
reference page on demand. Only an eligible equipped slot in the matching
player profile can request personal scoring. The delta replaces the second
item-link field and preserves the original variant and temporary enchant.
The character comparison generation owns saved differences. Equipment,
talents, build, purpose, encounter and defense inputs distinguish records.
Unknown effects suppress automatic improvements. A bag count or aura change
can redraw supply rows without requesting another score.

The following paths are relative to the pinned
`Interface/AddOns/Blizzard_APIDocumentationGenerated` directory.

| Source | Consumer and guard |
| --- | --- |
| ContainerDocumentation.lua 192 and 771 | UI.SupplyCount validates a matching readable ID and positive stackCount. UI.ScanBankItems records counts only on completed scans. A legacy snapshot without quantities cannot prove absence. |
| ItemDocumentation.lua 659 | ForeverEnhancements.equipped checks the optional item lookup, class, subclass and inventory type before applying masks. |
| ItemDocumentation.lua 1141 and ItemConstantsDocumentation.lua 382–393 | ForeverEnhancements.weaponChannels distinguishes Temporary and Imbue per hand. ForeverGearRating.ReadTemporaryWeaponEnchants retains its scoring window. |
| UnitAuraDocumentation.lua 397 and 645 | UI.InitUIEvents listens for player UNIT_AURA. ForeverEnhancements.auraState protects the optional query and rejects secret values or a mismatched spell. A one-shot expiry can redraw an open view. |

Run `lua tests/replay_forever_enhancements.lua <runtime> controls` for the
UI, all profiles and purposes, equipment, bank and effect cases. Use
`seed`, `reload` and `relog` in separate processes with a private synthetic
file as the third argument. The controls accept the fourth argument
`identity`, `stale`, `missing`, `stacking` or `repeat` for negative checks.
The workspace transition ledger includes the new tab and retains the three
Leveling tabs. Player verification covers real effect stacking, restricted
aura responses, purchase and bank events, and the equipped character.
