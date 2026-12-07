# Forever badge timing on build 71139

The local prerelease uses a **1.5 ms cooperative allowance for visible badge work outside combat**. A score can span several frames. A validated saved decision paints on the first host draw and needs no scoring. Ordinary background work and combat keep the existing 0.5 ms allowance. The dispatcher charges work already done in the frame before granting a badge slice. A comparison checkpoint cannot interrupt a Lua call, a host redraw, or garbage collection, so the allowance is not a cap on whole-frame addon time.

## Scheduler comparison

The fixture is the recorded level 59 Retribution Paladin inventory with six scored bag badges, observed on both native and managed buttons, mouse stationary and Guide closed. Each budget used three fresh Lua 5.1 processes per workload and cadence, 108 runs in total. The trial order alternated between ascending and descending budgets. The variable cadence cycles through 144, 20, 60, 240 and 30 FPS. A partial cache keeps three saved positive decisions and removes the others and a deterministic subset of the comparison cache. The new vendor offer uses an exact Naglering removed from inventory. The chest swap exposes two newly earned marks.

At 60 FPS, these are median simulated milliseconds until the last correct visible badge. The CPU column gives the median within-run 95th percentile for the chest change followed by the highest frame in its three runs. CPU figures are elapsed milliseconds inside timed addon callbacks, measured with Windows QueryPerformanceCounter. They can include OS scheduling and are not a native client frame profile.

| Visible allowance | Chest change | Partial cache | Vendor | Chest CPU p95 / largest frame |
| --- | ---: | ---: | ---: | ---: |
| 0.5 ms | 350 | 633 | 133 | 1.58 / 5.35 |
| 1.0 ms | 200 | 367 | 67 | 3.67 / 5.09 |
| **1.5 ms** | **183** | **250** | **50** | **3.22 / 3.79** |
| 2.5 ms | 100 | 167 | 33 | 4.48 / 8.21 |

The earlier 16.84 ms chest measurement took 22 rendered frames. A traced 0.5 ms control reproduced it in 21 frames and 15.78 ms of timed addon work. Inventory reconciliation took eight slices through frame eight (4.94 ms in the coroutine), input validation took four through frame twelve (3.26 ms), and held-copy comparisons took ten through frame twenty-one (4.85 ms). Coroutine completion, host callbacks and measurement account for additional time. The two chest marks landed at 267 and 350 ms. The wait for WoW item data was zero. The observed corner refresh took one 16.7 ms host interval which overlapped comparison work. Most of the elapsed time was the gap between dispatcher opportunities.

At 1.5 ms the first and last changed badges landed at 150 and 183 ms in the median 60 FPS run. A 1.0 ms allowance already removes most of the chest delay. The additional half millisecond helps partial caches and new offers. Going to 2.5 ms saves one further vendor frame at 60 FPS and another 83 ms on the median swap, while adding over 4 ms to the largest observed swap frame. Variable-rate partial-cache results were noisy, with the 1.0 ms median faster than the 1.5 ms median (501 versus 556 ms). Live perception of a frame spike needs player confirmation.

## What the host presented

Times below are measured from panel opening for bags and vendor, or from the in-place equipment change. First and last refer to winning art on the presented rows. Elapsed milliseconds and frame indices use the simulated host clock. Each CPU p95, total CPU and host delay is a three-run median. The peak is the highest individual traced frame across the three trials. The host column measures request to winning managed corner draw. Native vendor publication has no managed host wait. There was no item-data wait in these twelve cases.

| Workload | FPS | First / last ms | Last frame | Total CPU ms | Frame CPU p95 / peak ms | Host ms |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Saved inventory | 20 | 0 / 0 | 0 | 1.50 | 1.50 / 2.14 | 0 |
| Saved inventory | 60 | 0 / 0 | 0 | 1.49 | 1.49 / 1.70 | 0 |
| Saved inventory | Variable | 0 / 0 | 0 | 1.48 | 1.48 / 2.05 | 0 |
| Partial cache | 20 | 0 / 850 | 17 | 26.80 | 1.93 / 2.32 | 50 |
| Partial cache | 60 | 0 / 250 | 15 | 21.57 | 1.92 / 2.38 | 17 |
| Partial cache | Variable | 0 / 556 | 25 | 43.44 | 2.48 / 5.20 | 50 |
| Chest change | 20 | 350 / 450 | 9 | 15.95 | 3.14 / 4.00 | 50 |
| Chest change | 60 | 150 / 183 | 11 | 19.99 | 3.22 / 3.79 | 17 |
| Chest change | Variable | 222 / 279 | 12 | 22.65 | 4.10 / 5.81 | 33 |
| New vendor offer | 20 | 150 / 150 | 3 | 4.08 | 1.62 / 1.65 | 0 |
| New vendor offer | 60 | 50 / 50 | 3 | 4.36 | 1.61 / 2.04 | 0 |
| New vendor offer | Variable | 74 / 74 | 3 | 4.78 | 1.61 / 1.70 | 0 |

On unchanged login, reload, relog and reopen the first host draw performs zero repeated comparisons, candidate scans or scores. The two inventory presentations of each qualifying item are checked independently.

Single confirmation runs after adding per-opening CPU diagnostics also exercised a genuinely late link, host refresh after dispatch, and an empty saved cache. With one link unreadable for 750 ms at 60 FPS the other badges began at frame zero. The last drew at 850 ms, including a 16.7 ms managed redraw. At 20 FPS it drew at 1,100 ms after 750 ms of data wait, including a 50 ms redraw. With the host after dispatch, the 60 FPS chest replay took 150 / 167 ms with zero refresh wait. At fixed 144 FPS it took 63 / 69 ms. The 144 FPS chest run had a 13.68 ms traced frame and the late-link 60 FPS run had a 15.72 ms traced frame. These single-run peaks are retained as outliers. A cold inventory with no saved answers took 267 / 1,267 ms at 60 FPS and 800 / 3,300 ms at 20 FPS. First installation can therefore feel different from a reload with validated answers.

The regression checks require saved first-draw art, correct artwork for the recorded winners, and publication by the next eligible host pass once a decision is ready. The selected setting allows up to 10 frames for the new vendor offer, 24 for the chest swap, 48 for the partial cache, and 180 for the completely unseeded inventory. The late-link case allows 30 frames after readability. These ceilings allow for differences in machine speed and clock resolution while still catching the earlier multi-second behavior. They are fixture regression limits, not game latency promises.

## Client evidence and reproducibility

The predeployment character save from November 27, 2026 at 02:52 PST recorded a session-wide traced addon frame maximum of 25.11 ms, dispatcher callback maximum of 16.65 ms and Baganator callback maximum of 10.39 ms. WoW's addon profiler reported 0.157 ms average and 55.10 ms peak for the session. The legacy advice job reported a first positive after 1,556 ms, 1,020 ms of dispatch wait and zero recorded item-data wait. Its clock started at the job, and it recorded no matching visible widgets. It cannot establish latency from an actual bag opening.

The new per-character logout/reload record retains three sessions with panel-open, presentation, facts, verdict, request and observed art timing. It also retains aggregate CPU per observed opening while exposures are outstanding, with histogram boundaries of 0, 0.5, 1, 1.5, 2.5, 4 and 8 ms and an overflow bin. Multiple timed callbacks in one frame contribute to the same bin. Trace cost is recorded separately and is included in traced frame totals where it runs inside the timed region. These diagnostics describe opportunities to draw within the observed viewport. Actual pixels, occlusion and perceived hitching require the player's ordinary client opening.

Run `tests/replay_forever_preparation.lua` through the high-resolution replay host with the `bags` scenario. Argument 10 selects `reload`, `mixed`, `chest-change`, `chest-after`, `partial` or `vendor-change`. Argument 15 selects `fixed` or `variable`. Argument 16 overrides the visible budget for comparisons. Seed the fixture once using `seed` and pass that character cache to each new process. The separate installed-source category test follows layout assignment and corner priority through the winning widget draw.

## Unchanged bags and the last-seen personal bank

The November 27 level-60 client save held 12 earned and 19 confirmed negative bag decisions. A fresh-process replay supplied the recorded exact links, copy identities, talent ranks and native item facts to the installed Baganator layout. On `f0f8c8f7` all 12 earned marks won their corners on the first pass. All 19 negative rows also claimed their corners with empty widgets. The next pass returned those corners to the lower provider. This control demonstrates a visible change in corner ownership without any repeat scoring.

With the fix, the 31 rows had the expected winner on the first and twelve subsequent layout draws, with zero visible held comparisons, scoring calls or candidate scans. The replay covered a visible startup bag, immediate opening, and exact links becoming readable ahead of their copy GUIDs. The installed-source lifecycle suite also releases and reacquires pooled rows through three close/reopen cycles and reopens after a worn change. The host still hides and reselects its widgets within each synchronous arbitration pass.

The same character's bank history and Syndicator tabs reproduced the Retribution mark on Pauldrons of Vindication at 6:37. Its held score delta was zero and its equip gain was +6.4443. Desert Ziggurat Drape at 6:11 and Chivalrous Signet at 6:28 were confirmed negatives. The remote-bank regression exercises grouped copies, a conflicting saved competitor, another owner, an equipment change while the pane stays open and the following live bank scan. The original client bank opening counted zero rows. This evidence establishes offline host behavior. The player's next ordinary opening supplies the live viewport and perceived flicker check.
