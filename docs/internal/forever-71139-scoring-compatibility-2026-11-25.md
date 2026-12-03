# Forever 1.60.1.71139 scoring compatibility

The installed Forever executable and Blizzard's US build record identify
`1.60.1.71139`. The local readable enUS hotfix cache still identifies 71091.
The 71139 check used build-pinned Wago DB2 exports and five Raidbots community
captures with XFTH version 9 and a 71139 header. The captures came from the
unverified archive and were cross-checked against each other and the archived
verified 71091 control. A new or changed row needed agreement on its latest
observed value. Conflicting observations were excluded from the compatibility
scope. The evidence receipt pins the source hashes, scoring dependency hashes,
and accepted profiles. [Build record](https://www.blizztrack.com/view/wowf) ·
[71139 trait export](https://wago.tools/db2/TraitNode/csv?build=1.60.1.71139) ·
[Raidbots cache methodology](https://www.raidbots.com/developers) ·
[Review receipt](../../data/raw/client/forever/runtime-compatibility-71139.json)

The scope covers 27 specialization profiles in leveling and Pre-Raid,
including Protection Paladin. Their modeled talent entries, rank curves,
spell effects, 516 persistent enchants, two modeled flat set bonuses, racial
scaling, and ability triggers match the existing evidence. Random-property
templates and all 1,783 inferred equipment families match. The 54 class
restrictions carried from 71037 also match. This review checks the inputs to
the existing model. The role weights and encounter assumptions retain their
documented confidence.

Balance Druid remains qualified. Blizzard removed Moonfury and changed
Improved Starfire, Eclipse, and Moonkin Form. Some cached Moonfury records
disagree. They cannot establish the new active talent model. Feralheart energy
and Dark Inspiration remain outside modeled contributions. Encounter-dependent
weapon procs retain their existing effect qualifications. [November 25 Balance
changes](https://us.forums.blizzard.com/en/wow/t/balance-druid-adjustments-november-25/2429007) ·
[Blizzard hotfixes](https://worldofwarcraft.blizzard.com/en-us/news/24315281/wow-forever-hotfixes-november-13-2026)

## Weekly data intake

The hosted read-only workflow was absent from GitHub's default branch.
Its `refresh-availability --compare-build 1.60.1.71139 --online` intake ran
locally and staged 20 snapshots in 80 requests. It found one new client
item ID, three base-table equipment changes, and no changed source
dependencies. The 3,448 existing uncovered leveling combinations remain under
the local prerelease exception. The comparison report is staged at
`build/forever-71139/weekly/compare/1.60.1.71139/report.json`.

All five server captures retain Mining 175 for Digmaster 5000 despite the
base-table change. They agree on the Totem of the Maelstrom name, item level 60
for Spiritcaller Mantle, and removal of the level requirement for Filcher's
Cowl. The comparison payload now uses the current Totem name and Cowl
requirement. The weekly intake remains staged for any broader source review.

## Acceptance

The scoped proof changes personal comparisons and random-property confidence
on 71139. The reviewed 71037 reference inputs and approval remain in place.
Build support still requires readable live character facts and a legal exact
swap before showing a confirmed tier. Live Forever acceptance is pending.

The Lua 5.1.5 replay used the shipped catalog and the exact pair of Protection
Paladin boots. With Revenant Boots of the Defender equipped, Shieldplate
Sabatons showed the same blue Survival tier on the tooltip, native bag badge,
and Baganator widget. Ten unchanged refresh requests left the tooltip in
place. The replay also opened the verified Pre-Raid scoring context at 60.

The saved-character replays acquired active Protection scoring using the
reviewed reference ranks. All nine runs showed content and settled without
work or item-data polling. Render latencies are simulated at the listed FPS.
Frame costs use the Windows Lua host clock while the deployment preflight
was active. All times are in milliseconds.

| FPS | Cache | First viewport | Complete | Validated cache | Active P95 | Peak |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 15 | Cold | 8,467 | 68,200 | — | 3 | 59 |
| 15 | Warm | 1,533 | 7,333 | 7,333 | 3 | 4 |
| 30 | Cold | 4,300 | 36,167 | — | 3 | 7 |
| 30 | Warm | 767 | 4,067 | 4,067 | 3 | 4 |
| 60 | Cold | 2,317 | 18,683 | — | 3 | 15 |
| 60 | Warm | 350 | 1,950 | 1,950 | 3 | 3 |
| 144 | Cold | 958 | 7,813 | — | 3 | 29 |
| 144 | Warm | 181 | 965 | 965 | 3 | 4 |

My Gear at 60 FPS showed first advice at 283 ms and completed at 1,567 ms,
with 3 ms active P95 and a 9 ms peak. The shell appeared on the next frame
throughout. The replay did not record a distinct completed group event before
Guide completion. The 60 FPS first group, full Guide, validated cache, and
frame-cost targets remain open. Each frame and overrun is retained in
`build/forever-71139/replay-*.csv`.

The final payload passed 83 focused Lua and scoring tests. The strict scoring
audit passed all 56 reference contexts and 421 comparable pools. The existing
release metadata test for the Anniversary README count heading fails on the
unchanged heading. Forever coverage and deployment checks run independently
of that test.

The Forever prerelease deployment passed generated-data validation and Lua
syntax checks. All 25 installed files match the workspace candidate by
SHA-256. The installed artifact digest is
`4eeb4016900ae50d25ff338b681a2daa5c407b7b4f130265c2ffd92b222cdb4b`.
The installation updated the Forever addon folder. Saved variables remain in
the game's separate settings directory. Live acceptance is pending.
