# Use one Sol Max project chat per approved plan

Accepted on 2026-11-29 by the project owner in [Big BiS List Planning](thread://01a21513-ef71-7f83-b0ea-8528a6656dc2?hostId=local).

## Decision

The planning chat creates one new project chat for each newly approved plan and selects `gpt-6.2-sol` with `max` reasoning at creation. This supersedes the prior Astra xhigh preference for new implementations. A plan's phases, follow-up fixes, tests, verification and CI stay with its implementation chat.

## Rationale and consequences

The owner wants a central planning history and a single accountable chat for each implementation. The planning chat does not monitor execution. The owner explicitly authorizes the implementation chat to send its completion report directly back to the originating planning chat. The handoff includes that destination and the full approved plan, constraints, acceptance criteria and repository starting point.

The approved text stays verbatim in the [index](../approved-plans/index.md). Reports, evidence and unresolved work belong in the [status record](../approved-plans/status.md). Subsequent material decisions and reversals get their own ADR.
