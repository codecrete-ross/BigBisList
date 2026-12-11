# Minimize unnecessary model calls during verification

On December 11, 2026 the player asked us to reduce unnecessary model calls. In the long-running Plan 27 chat, even a routine status check carried a large amount of prior context. This decision applies to Plans 27, 27a, 28 and future work.

Run independent checks together where their results and measurements permit it. Let the runner wait for long jobs and record their results. Use completion or failure notifications when available, or let a script poll with backoff. Read the summary first and open the relevant log excerpt when a failure or ambiguity needs investigation.

Keep the candidate stable through qualification when practical. Batch nonblocking follow-ups and reuse checkpoints when the existing gate validates the inputs for that check. Keep every approved acceptance check. Report an actionable blocker, an install decision or completion with links to the evidence. Give a status update whenever the player asks.
