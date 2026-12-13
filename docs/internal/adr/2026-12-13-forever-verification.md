# December 13, 2026 — Parallel verification and implementation defaults

The player approved [Plan 27d](../approved-plans/27d-accelerate-verification-and-implementation.md)
and explicitly kept Big BiS List public. Use free standard GitHub-hosted runners only.
Keep the existing CurseForge path, visibility, spending limits and private fleet unchanged.
There is no paid fallback. Public release and prerelease criteria remain distinct.

This decision supersedes the earlier single global worker rule. Run independent
Mac, hosted and isolated Windows verification together. Give each machine's
timing tests exclusive access and serialize live installation. Current owners
finish in-flight work and take the change at the next safe checkpoint.

For this update and every new implementation chat, use GPT‑6.3 Astra Medium.
Pass `model: "gpt-6.3-astra"` and `thinking: "medium"` when creating a chat
and when handing off to existing implementation owners on their next turn.
Keep one owner per approved plan. This replaces the model choice in the
[original chat decision](2026-11-29-implementation-chats.md). Historical
approvals and the separate weekly scheduled verification remain unchanged.
