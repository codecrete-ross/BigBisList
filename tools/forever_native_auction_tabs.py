"""Pinned auction tabs, two distinct Buy listings and their addon workspace.

The native Auctions/Bids selection survives leaving the tab and closing the
house. Keep it in each origin even when the main tab hides that selection.
The visible owner and bid counts are two and one. Both Buy listings remain
eligible, have different sellers and can receive a stationary pointer. Repeated
result and listing events use the same server facts. Changes in listing counts,
additional query types and purchase/payout workflows are outside this model.
"""

from collections import deque


ACTIONS = ("open", "close", "buy", "sell", "auctions", "browse", "listings", "hoverFirst", "hoverSecond", "leave",
           "myAuctions", "myBids", "ownedEvent", "bidsEvent", "settings", "return")
NATIVE = tuple(mode + tab for mode in ("C", "B", "P", "L0", "L1", "L2", "S", "A") for tab in "12")
STATES = tuple(f"{pane}/{native}" for pane in ("L", "S") for native in NATIVE)


def clear_pointer(native):
    return "L0" + native[-1] if native[:1] == "L" else native


def destination(state, action):
    pane, native = state.split("/")
    mode, tab = native[:-1], native[-1]
    if action == "settings":
        return f"S/{native}"
    if action == "return":
        return f"L/{clear_pointer(native)}" if pane == "S" else None
    if action in ("ownedEvent", "bidsEvent"):
        return state
    if action == "open" and mode == "C":
        return f"{pane}/B{tab}"
    if mode == "C":
        return None
    if action == "close":
        return f"{pane}/C{tab}"
    if action in ("buy", "sell", "auctions"):
        mode = {"buy": "B", "sell": "S", "auctions": "A"}[action]
        return f"{pane}/{mode}{tab}"
    if action == "browse" and mode == "B":
        return f"{pane}/P{tab}"
    if action == "listings" and (mode == "P" or mode.startswith("L")):
        return state if mode.startswith("L") else f"{pane}/L0{tab}"
    if action in ("myAuctions", "myBids") and mode == "A":
        return f"{pane}/A{1 if action == 'myAuctions' else 2}"
    hovers = {"hoverFirst": "L1", "hoverSecond": "L2", "leave": "L0"}
    if mode.startswith("L") and action in hovers and mode != hovers[action]:
        return f"{pane}/{hovers[action]}{tab}"
    return None


def display(state):
    _, native = state.split("/")
    mode, tab = native[:-1], native[-1]
    if mode.startswith("L"):
        seller = {"0": "-", "1": "Lira", "2": "Tess"}[mode[1]]
        return f"{state}/11/{seller}/-"
    if mode == "A":
        return f"{state}/--/-/{2 if tab == '1' else 1}"
    return f"{state}/--/-/-"


ROUTES = {state: {action: destination(state, action) for action in ACTIONS} for state in STATES}


def model_text(states=STATES, routes=ROUTES, presentation=display):
    for origin in states:
        pending, reachable = deque([origin]), {origin}
        while pending:
            for target in routes[pending.popleft()].values():
                if target and target not in reachable:
                    reachable.add(target)
                    pending.append(target)
        if reachable != set(states):
            raise ValueError(f"Disconnected auction tab model from {origin}")
    return "".join(f"{state}\t{action}\t{target or '-'}\t{presentation(target or state)}\n"
                   for state, actions in routes.items() for action, target in actions.items())


def listing_change(state, action):
    pane, key = state.split("/")
    _, tab, owned, bids = key
    if action == "return" and pane != "S":
        return None
    pane = {"settings":"S", "return":"L"}.get(action, pane)
    tab = {"myAuctions":"1", "myBids":"2"}.get(action, tab)
    owned = {"ownedEmpty":"0", "ownedRefill":"2"}.get(action, owned)
    bids = {"bidsEmpty":"0", "bidAdded":"1"}.get(action, bids)
    return f"{pane}/A{tab}{owned}{bids}"


class Listings:
    """Independently vary both server counts with the addon on the list or in Settings."""
    STATES = tuple(f"{pane}/A{tab}{owned}{bids}" for pane in "LS" for tab in "12"
                   for owned in "02" for bids in "01")
    ACTIONS = ("ownedEmpty", "ownedRefill", "bidsEmpty", "bidAdded", "ownedEvent", "bidsEvent",
               "myAuctions", "myBids", "settings", "return")

    @staticmethod
    def display(state):
        tab, owned, bids = state[-3:]
        return f"{state}/--/-/{owned if tab == '1' else bids}"

    @classmethod
    def model_text(cls):
        return model_text(cls.STATES, cls.ROUTES, cls.display)


Listings.ROUTES = {state: {action: listing_change(state, action) for action in Listings.ACTIONS}
                   for state in Listings.STATES}
