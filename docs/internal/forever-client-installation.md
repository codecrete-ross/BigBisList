# Install a local prerelease on the Windows Forever client

The implementation chat owns an approved deployment from the verified commit for `codex/forever-integration` through the Windows installation receipt. The Mac builds the package. Windows installs it into `G:\Battle.net Games\World of Warcraft\_forever_\Interface\AddOns\BigBiSList`. The player verifies behavior in game.

The primary Mac workspace holds the private host configuration, installer and receipts in `.migration`. Follow **Deploy a new Forever commit** in its `.migration/RUNBOOK.md` for the commands. An implementation in a separate checkout can use that same directory through `BBL_MIGRATION_ROOT`. The [release playbook](release-process.md#manual-release-evidence) defines the local prerelease checks and the separate public release gates.

Apply the [December 12 coverage decision](adr/2026-12-12-ongoing-forever-coverage.md) to local prereleases. Record unfinished code and UI coverage separately and continue it across changes. Proceed once the required functional and deployment checks succeed. Investigate observed regressions regardless of which run found them.

An [offline PC](adr/2026-12-15-independent-forever-development.md) defers only
the Windows portion. Preserve verified Mac and hosted results for the same
candidate. At delivery, agree on one owner and the latest compatible qualified
cumulative build. Reconcile its source with the shared tip and the actual
installed baseline before rehearsal. Skip superseded intermediate packages.
Never downgrade the player or treat a source-only result as an installation.

Before replacing the live addon for a redesign, follow the
[populated visual review](adr/2026-12-23-complete-plan-handoffs-and-visual-review.md#visual-review-before-installation).
The delivery owner checks the player's decision relayed by Planning and
matches the reviewed design to the candidate. Keep the live installation
unchanged if approval is missing or the design has materially changed.
This applies to the next Plan 39 replacement. Staging, isolated rehearsal
and rollback checks can proceed independently.

1. **Build on the Mac.** Use a clean named checkout at the full commit verified for the plan. Run that commit’s Forever prerelease checks and stage its Camelot TOC, runtime and assets. Retain the ZIP, its SHA-256 and the per-file manifest. The candidate determines the expected file count.
2. **Check the current installation.** Transfer the package and manifest through the configured, host-key-pinned SSH/SFTP connection into a fresh private Windows staging directory. Inspect the live addon against its most recent successful installation receipt. Resolve any extra, missing or changed files before replacing it.
3. **Rehearse the update.** Install the candidate into a staging copy and exercise rollback there. Verify the returned rehearsal receipt against the candidate commit, archive hash and every manifest entry. For a new commit, use the Mac package as built. The migration’s same-commit reinstall has a separate procedure for reproducing historical line endings.
4. **Install and return the receipt.** The Windows installer rechecks the live tree at cutover, preserves the previous addon outside `AddOns`, and verifies every installed file. Pull the live receipt back to the Mac. Check its target, commit, package and file hashes, zero extras, missing files or mismatches, and the rollback location. Retain the prior receipt and advance the current-install receipt to the verified result. The next deployment uses that result as its starting point.
5. **Report delivery.** Give planning the exact installed commit, client build, file count, receipt and rollback location. Record in-game acceptance as pending until the player supplies it. For an authorized rollback, use the live receipt and its preserved copy, then check the restored client against the preceding receipt.

### Windows player access

The installer assigns the Windows player read and execute access to the staged addon. A folder moved from private staging on the same volume can retain permissions that prevent the game from seeing its TOC even when every administrator-side file hash matches. Preflight, rehearsal, the live install and rollback must verify that the player's ordinary Windows account can list the addon folder, open `BigBiSList_Camelot.toc` and read every expected file. Check the resulting player inventory digest against the package or rollback manifest.

If the player reports that **Big BiS List** is missing from AddOns, check the executable path of the running Forever client and run the player access check against its addon directory. After repairing access, the player can restart Forever and confirm the entry in AddOns. Record addon visibility separately from acceptance of feature behavior.
