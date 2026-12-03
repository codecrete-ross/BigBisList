# Audit every Forever spec and restore slot-first Endgame

## What we verified

- The earlier web review fed Pre-Raid. Retribution’s published crit coefficient traces through rating conversion and Strength normalization to the shipped **23.15 points per 1% crit**. Leveling still inherits **1.2 points per Agility** and **7 per 1% crit** from shared melee defaults. That mismatch gave Centurion Legplates a false **+7.48 Damage** win over Ursa with verified talents. [Previous source review](D:/codecrete-dev/BigBisList/docs/internal/forever-stat-source-review-0.15.0.json)
- Switching to Endgame at level 58 opened **Upgrades**, where 44 rows appeared under one **Alternatives** heading. The same character’s **By Slot** view showed 15 separate slot sections.

## Full-roster stat-weight audit

- **Audit all nine Forever classes and all 28 specs.** Cover each spec’s four leveling bands and Pre-Raid, for **140 spec-and-level contexts**, including every scoring purpose each context supports. The items you report become regression tests. The roster and supported contexts determine the audit scope.
- For every context, look up published evidence and record its source revision, client build, level, talents, gear, encounter, and units. Trace adopted numbers through normalization and overrides to the effective runtime weights and generated rankings. Identify inherited defaults, retained values, conflicts, and evidence gaps explicitly. Treat sources that share a simulator as related evidence.
- Match evidence to the recommendation. A level-60 boss benchmark can inform Pre-Raid, and equal-level solo evidence can inform Solo. The addon’s +2-level Damage and Threat contexts need evidence for those assumptions. When missing or conflicting evidence could reverse a verdict, qualify it and withhold confident upgrade cues. [Pre-Raid benchmark](https://sixtysim.com/guides/paladin/retribution/stats/) · [Leveling methodology](https://sixtysim.com/guides/paladin/leveling/method/)
- Price Agility-derived crit and direct crit through the same applicable channel. Preserve verified attack power, avoidance, and talent effects where they matter. Correct the Paladin Damage and Threat paths and fix confirmed mismatches from the other specs’ reviews. Verify the effective numbers in the shipped Lua and the resulting order in the packed Guide.

## Endgame presentation

- Switching from Leveling into Endgame opens **By Slot**. Reloading within Endgame restores the active tab. Keep **Upgrades** separately available.
- Use slot headings by default from first preview through completion and cached restore. Lead each slot with its highest reviewed pick and keep alternatives under that slot. Reserve **BiS** for explicitly verified picks. Preserve supported grouping choices and filters, and normalize invalid saved grouping.
- Group reference-only Upgrades results by slot. Keep the existing action and priority presentation when personal upgrade results are available.

## Verification and delivery

- Require an audit record for every context and at least one real gear comparison per spec. Add automated checks for source-to-runtime arithmetic, derived and direct stat equivalence, and applicable caps. Replay Ursa versus Centurion at 58–60 with default and verified talents, plus the Magni’s Will regression and the Protection Threat uncertainty case.
- Replay cold and cached Endgame entry at levels 58 and 60. Verify slot membership, reviewed pick order, filters, Upgrades navigation, and tab restoration after reload.
- Regenerate affected Forever data and invalidate old saved advice. Run the scoring audit, generated-data checks, and strict Pre-Raid coverage. Commit the verified build to `codex/wow-forever` and deploy that exact commit to your Forever client. Live acceptance stays with you.
