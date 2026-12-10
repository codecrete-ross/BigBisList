# Install Plan 27 on G: for player UI testing while qualification continues

On December 9, 2026 the player authorized an immediate local installation so they could test the UI themselves.

> i want it installed anyways for ui testing. tired of waiting. have the agent install then continue its work

Use `8d95409d1cbd0760468b326d0e9508e66188f9af`, the 29-file Mac package already rehearsed against Forever `1.60.1.71346`. Its ZIP SHA-256 is `8828ef4507b607ca13df82be5a263fced8d1c54a9deef732f90c5979c4418cb2`. The Plan 27 owner checks the active build and live files, installs on G:, preserves the prior addon for rollback, and returns the independent ordinary-player TOC and file verification. [Package manifest](../../../.migration/deployments/deploy-20261209T231957Z-8d95409d-1G7ZwF/package-manifest.json) · [Rollback rehearsal](../../../.migration/deployments/deploy-20261209T231957Z-8d95409d-1G7ZwF/rehearsal.json) · [Installation procedure](../forever-client-installation.md)

For this installation, the player moved live UI testing ahead of the remaining executable coverage, UI transitions, timing work and exact local and hosted FullData checks. The same implementation chat continues that work and the subsequent My Gear fix after cutover. Record the installed package separately from later development commits so player observations can be reproduced. The player supplies gameplay feedback. Plan 27’s completion handoff and the public release retain their respective verification requirements. [Prior installation decision](2026-12-07-gate-next-forever-install-on-regression-coverage.md) · [Local timing decision](2026-12-09-forever-local-prerelease-timing.md) · [Plan 28 sequencing](2026-12-09-sequence-forever-guide-views.md)
