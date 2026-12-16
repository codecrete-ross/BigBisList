# Continuous Forever investigations

[Plan 35](approved-plans/35-continuous-proactive-defect-discovery-and-performance-testing.md)
extends the [verification procedure](forever-verification.md). The investigation
does not authorize a cutover, change release criteria or override a functional
failure.

## Operations

The qualification coordinator records its verdict and releases the Mac before
starting an independent receipt reader. A missing receipt, including an early
exit for a moved integration parent, starts no reader. Inspect investigation.log
beside sequence.json. Recovery can repeat the same read with
`python3 -B -m tools.forever_recovery --receipt /absolute/path/to/local.json`.
The existing daily discovery wake runs `python3 -B -m tools.forever_recovery`
even if collection fails. It indexes completed local receipts from private
qualification directories and temporary bbl runs, then checks the shared Git
tip and attempts the Mac lock without queueing. Exit 75 defers a busy or moved
candidate. A missed Wednesday stays due until a weekly run succeeds. The
`--collect-only` option does not run a simulation.

Keep evidence in the private Mac directory
`~/Library/Application Support/BigBiSList/plan35`. Each runs directory holds
a receipt-bound snapshot, a manifest and a derived analysis. Treat an absent
suite as missing evidence. Read retry.json for discovery errors. The SQLite
defects table tracks ownership, correction, integration and delivery separately.
The observations table preserves each family and source report digest. Recheck
a raw receipt before changing a disposition. Deliberate broad-bag mutations
are reported separately. Neither a raw alert count nor a strict timing miss
counts confirmed defects.

## Reproduction

Run `python3 -B -m unittest tests.test_forever_investigate tests.test_forever_qualify`.
Use a clean checkout, Lua 5.1 and the Mac timing reservation for measured
walks. `python3 -B -m tools.forever_explore PRIVATE_DIRECTORY --seed 10`
checks the package, reopens saved enchant comparisons in fresh processes,
then runs the supply fixture at 20, 60 and 144 FPS. The random generator
adds FPS to the seed. Walk receipts include the sequence digest, runtime,
driver, fixture and interpreter. A failed reduction reports whether it proved
minimality. Reordered events are synthetic. The public worker uses only public
fixtures and yields during qualification fan-out. Check that its fixture step
actually ran.

Weekly mode runs 60 and 480 one-minute steps plus private uncompressed
150,310 and 300,620 record seed, reload and relog controls. Time jumps omit
activity between actions. The supply walk does not establish uninterrupted
eight-hour gameplay coverage. Frame labels apply to the exploratory walk,
not its preliminary setup. The static inventory lists source candidates and
literal references, not measured execution. The independent bounded scoring
model uses explicit fixture weights and does not establish class-wide correctness.

## First supply regression

The [failing replay](https://github.com/codecrete-ross/BigBisList/actions/runs/49498912983)
deposited four Elixirs of the Mongoose, then applied aura 17538 and removed
all bank stock in the same turn. At the first frame scan seven had accepted
zero, but the active row still showed four until settlement. The reversed
order exposed an equal-priority display refresh ahead of the bank scan.
The [corrected run](https://github.com/codecrete-ross/BigBisList/actions/runs/49499555591)
also verifies an active effect with four actual banked copies, an existing
control refresh and a closed bank. Only a newly queued bank-open effect
refresh yields. The player has not confirmed this sequence in the game.

Build 1.60.1.71427 at 28a0b3411eda620d36866662e04400b8d27cdd2f declares
PLAYERBANKSLOTS_CHANGED with its slot in BankDocumentation.lua lines 414–419
and UNIT_AURA with unit and update data in UnitAuraDocumentation.lua lines
647–654. Both are synchronous. These declarations do not establish relative
ordering. The aura payload may be secret. UI.lua at InitUIEvents uses the
unit and schedules the effect notification without reading aura details.
QueueOwnershipCheck runs ScanBankItems, and ForeverEnhancements.lua at
EnhancementEffectChanged schedules the display. Test application counts
against confirmed scans independently of the status text.

## Development evidence

Daily recovery also reads the Plan 34 private evidence archive and completed
draft test logs. It stores each distinct analysis under `development/` and
records read errors in `development-retry.json`. The attempt name distinguishes
the candidate, predecessor and overlay trials. Neither the name nor its parent
folder proves the package digest or source revision. Both remain unknown in
the register until a verified handoff. Failed attempts retain their exit code.
A gap over one frame between readiness and publication prompts review of
eligibility. A recorded post-swap counter alone cannot establish ten minutes
of recurring activity. Passive Guide checks cover open, Top 3 and search.
Explicit slot browsing can read packed data. Upgrades and My Gear can request
personal comparisons.

## Completed source follow-ups

The separate `follow-up-*.json` under a local snapshot records the source
sequence and after-Mac receipt, plus the digest and line for each measured
control. Inspect missing cases and the source outcome before interpreting
timing. Keep the original host suite and its revision gaps intact. In the
follow-up suite, use the held-hover comparison and current primary clocks.
A zero section clock shows continuity only. Refer delays to the tooltip
owner with the host, FPS and exact case.

After both private history sizes finish, `storage-verified.json` binds
seed, reload and relog to the generated bytes and matching package,
runner and fixtures. Check `investigate` for peaks over 10 ms. Request
time includes fixture setup in the result loop. Dispatch and request
peaks do not individually identify a slow addon callback.

## Native set selection

The Plan 37H follow-up reader consumes completed `37h` logs alongside the
original `34a` swap controls. It checks nine selection and activation actions,
two recovery paths, settlement, four successful swaps and the final idle sample
for each host, window and frame rate. Only double-click and dedicated Equip
should request activation. Synchronous reads and deferred work stay separate.
The cold enumeration fault needs both the Lua failure and measured excess reads.
A zero badge count leaves positive glyph publication unverified. The short
selection idle sample does not establish ten-minute idle behavior. Historical
34A-only runs retain their original coverage.

## UI inspection receipts

Daily recovery and the completed qualification reader consume existing
`37ui/inspection.json` receipts. A source-only sequence may finish while
Windows delivery remains pending. Check the commit, source outcome and
after-Mac exit in the private `37ui/<digest>/review.json`. The review records
simulated observations by state, compares the TSV with the control log,
checks toolbar rectangles and preview markup, and requires each injected
failure to match its named assertion. The separate synthetic positive cue
does not imply a visible glyph in the equipment matrix. Historical runs
without this inspection retain their previous scope. Real mouse routing,
text rendering and player acceptance remain separate.
