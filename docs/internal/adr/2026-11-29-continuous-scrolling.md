# Let native scrolling move visible Forever rows

Accepted on 2026-11-29 in [Big BiS List Planning](thread://01a21513-ef71-7f83-b0ea-8528a6656dc2?hostId=local). [Approved UI plan](../approved-plans/12-continuous-scrolling-and-selection.md)

The renderer pinned the old rows to the screen while preparing a new viewport. A test at `c76a0a80` required that behavior. With deliberately slow row binding, a full-catalog replay advanced the scrollbar by 2,400 UI units over 30 inputs while the first row stayed still. The renderer restarted preparation 29 times. This made the scrollbar an unreliable guide to which items the player could see and click.

For player-initiated scrolling, the native offset determines the position of visible rows on each draw. On a large jump, publish the destination item identities and headings first and fill in secondary details as they become available. Tooltip, click and wishlist actions use the identity displayed by their row. The existing reading-position and selection behavior on returning from Compare or Details also applies during a pending update. [Earlier gear-view plan](../approved-plans/07-bag-badges-tooltips-and-gear-views.md)

The active tab’s thin gold underline supplies the shared persistent selection cue. My Gear advice owns its text color, and the labeled gold frame identifies equipped BiS. Hover and press give temporary feedback.
