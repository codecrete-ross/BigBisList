"""Warmed 71346 two-row Auction House results across By Slot and Settings.

Both listings are Lionheart Helm. The first listing stays eligible and its
seller stays Lira. The second is either Tess's eligible listing or the
player's listing. The model includes two distinct physical hover locations,
passive result replacements and the public controls that reach or leave the
result screen. It holds the player's equipment, filters and available
scoring inputs fixed. Other Auction House tabs, searches and payouts need
additional models. Common screens are the warmed closed house, browse
screen, pending results and empty results, in each addon workspace.
"""

from collections import deque


ACTIONS = (
    "open", "close", "browse", "back", "pending", "empty", "available", "owned",
    "hoverFirst", "hoverSecond", "leave", "duplicate", "settings", "return",
)
NATIVE = ("C", "B", "P", "E", "A0", "A1", "A2", "O0", "O1", "O2")
STATES = tuple(f"{pane}/{native}" for pane in "LS" for native in NATIVE)


def away(native):
    return native[0] + "0" if len(native) == 2 else native


def destination(state, action):
    pane, native = state.split("/")
    tag = native[0]
    hover = native[1] if len(native) == 2 else "0"
    if action == "settings":
        return f"S/{native}"
    if action == "return" and pane == "S":
        return f"L/{away(native)}"
    if action == "duplicate":
        return state
    if action == "open" and tag == "C":
        return f"{pane}/B"
    if action == "close" and tag != "C":
        return f"{pane}/C"
    if action == "browse" and tag == "B":
        return f"{pane}/P"
    if tag in "CB":
        return None
    if action in {"back", "pending", "empty", "available", "owned"}:
        results = {"back": "B", "pending": "P", "empty": "E", "available": "A" + hover, "owned": "O" + hover}
        return f"{pane}/{results[action]}"
    if tag in "AO":
        hovers = {"hoverFirst": "1", "hoverSecond": "2", "leave": "0"}
        position = hovers.get(action)
        if position is not None and position != hover:
            return f"{pane}/{tag}{position}"
    return None


def display(state):
    _, native = state.split("/")
    if len(native) == 1:
        return state + "/--/-"
    tag, hover = native
    glyphs = "11" if tag == "A" else "10"
    seller = {"0": "-", "1": "Lira", "2": "Tess" if tag == "A" else "You"}[hover]
    return f"{state}/{glyphs}/{seller}"


ROUTES = {state: {action: destination(state, action) for action in ACTIONS} for state in STATES}


def connected(origin):
    visited = {origin}
    waiting = deque([origin])
    while waiting:
        for target in ROUTES[waiting.popleft()].values():
            if target is not None and target not in visited:
                visited.add(target)
                waiting.append(target)
    return len(visited) == len(STATES)


def model_text():
    assert all(connected(origin) for origin in STATES)
    return "".join(f"{origin}\t{action}\t{target or '-'}\t{display(target or origin)}\n"
                   for origin, routes in ROUTES.items() for action, target in routes.items())
