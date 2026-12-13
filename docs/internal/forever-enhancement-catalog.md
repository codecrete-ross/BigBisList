# Forever enhancement catalog

The independent catalog work for [Plan 30](approved-plans/30-forever-enchantments-and-consumables.md)
provides the Pre-Raid recommendation data. The verified Plan 29 installation is
the handoff for wiring the catalog into the game.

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
- The source API export is build 71346 at
  `733304ddcbc8d5253be566457fd2e95f59985d76`. The client fact extractor
  reads the archived, SHA-verified DB2 export and applies the selected tables'
  newer records from a verified cache in memory. The latest captured upstream
  revision is `752387f7d61f5b97f2f747273add63f929da13fa`, through push
  `115019`. The data records the base export, hotfix, layout and reagent
  hashes. The December 11 changes are visible in the client records for
  elixir duration and the smaller flask and potion recipes.
  [Blizzard's hotfix notes](https://worldofwarcraft.blizzard.com/en-us/news/24315281/wow-forever-hotfixes-november-16-2026)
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
rebuilding the scoped client facts. The December 9 weekly run holds the base
export and receipt. A subsequent matching client capture supplies the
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
