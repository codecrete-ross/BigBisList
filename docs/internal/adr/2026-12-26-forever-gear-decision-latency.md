# Give the hovered item priority and preserve the full comparison

Accepted December 26, 2026 with [Plan 40](../approved-plans/40-fast-accurate-gear-comparisons.md).

## Why

The captured Protection Paladin hovered Band of Mending immediately after login.
In one closed-window Baganator replay at 20 FPS, the first exact calculation
started after 850 ms. The badge appeared at 4,900 ms and expanded advice
settled at 11,500 ms. That last measurement includes later tooltip work.
It cannot tell us when the player could first read the answer or how long
the separate Details pane took to open.

## Decision

Plan 40 will measure the first accurate decision separately from settlement.
Resolve the copies relevant to the current item first. Share identical questions
across the tooltip, badge and other views. Preserve distinct worn, owned and
selected comparisons. Reuse unchanged gear contributions only where the full
calculation proves equivalent, including effects, restrictions and tie rules.
Retain the full search whenever a shortcut cannot be justified.

Keep the existing frame budget. With inputs available, require the correct
verdict and badge decision within 250 ms and useful Alt advice within 500 ms
of the relevant input. A valid saved answer must be available on the first
eligible frame without repeated scoring. Check the whole interaction for
displaced costs, especially first save, login and the rest of the bag.

## Ownership and delivery

Plan 39 handed off the shared comparison work at
[1b33360d](https://github.com/codecrete-ross/BigBisList/commit/1b33360de595e0d85c9bbd53aca0035c4cff5a18).
It retains saved-list display, gear-return verification, broader coverage,
data and release preparation. Coordinate file ownership and qualify one
combined source revision under the [verification workflow](../forever-verification.md).

This approval covers development and verification. Review 10 stays installed.
A new installation requires separate authorization. Material visual changes
require [a fresh populated comparison](2026-12-23-complete-plan-handoffs-and-visual-review.md).
Player acceptance and public launch remain open.
