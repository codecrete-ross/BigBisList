"""Protection Pre-Raid Wishlist facets across the list and Settings.

The ordered row oracle uses 22334 and 22253 from canonical Forever items and
the reviewed crafted route for 12640 in published_gear.json. The saved By Slot
search for Band of Mending is independent of Wishlist settings. This scope
holds the outfit, inventory, sort, and source data fixed. It models only the
Crafted source and Stratholme zone options of the native menus. Selecting one
removes the other from the viable options for the three saved items.
"""

ACTIONS = (
    "drawer", "source", "zone", "outside", "crafted", "stratholme",
    "clearSource", "clearZone", "removeCrafted", "removeZone", "clearAll",
    "emptyClear", "browse", "otherTab", "settings", "back",
)
FLAGS = ("00", "01", "10")
STATES = tuple(pane + flags for pane in "WFSZBKADTU" for flags in FLAGS)
DROPDOWNS = {"source": "S", "zone": "Z"}
WISHLIST = "WFSZ"
VISIBLE = WISHLIST + "BK"
DRAWER_OPEN = "FSZK"
RETURN_FROM = {"A": "W", "D": "F", "T": "B", "U": "K"}
SETTINGS_FROM = {"W": "A", "F": "D", "S": "D", "Z": "D", "B": "T", "K": "U"}
OTHER_TAB = {"W": "B", "F": "K", "S": "K", "Z": "K", "B": "W", "K": "F"}
DRAWER = {"W": "F", "F": "W", "S": "W", "Z": "W", "B": "K", "K": "B"}

# Printed item-name order. Stratholme is the Band's source and neither
# Lionheart nor Tome has a recorded Stratholme acquisition option.
ROWS = {"00": "22334,12640,22253", "01": "22334", "10": "12640"}


def destination(state, action):
    pane, crafted, zone = state
    flags = crafted + zone
    if action == "settings":
        return SETTINGS_FROM.get(pane, pane) + flags
    if action == "back" and pane in RETURN_FROM:
        return RETURN_FROM[pane] + flags
    if pane not in VISIBLE:
        return None
    if action == "otherTab":
        return OTHER_TAB[pane] + flags
    if action == "drawer":
        return DRAWER[pane] + flags
    if pane in "BK":
        return None
    if action in DROPDOWNS and pane in DRAWER_OPEN:
        target = DROPDOWNS[action]
        return ("F" if pane == target else target) + flags
    if action == "outside" and pane in "SZ":
        return "F" + flags
    if action in ("crafted", "clearSource") and pane == "S":
        if action == "crafted" and zone == "1":
            return None
        return pane + ("1" if action == "crafted" and crafted == "0" else "0") + zone
    if action in ("stratholme", "clearZone") and pane == "Z":
        if action == "stratholme" and crafted == "1":
            return None
        return pane + crafted + ("1" if action == "stratholme" and zone == "0" else "0")
    closed = "W" if pane == "W" else "F"
    if action == "removeCrafted" and crafted == "1":
        return closed + "0" + zone
    if action == "removeZone" and zone == "1":
        return closed + crafted + "0"
    if action == "clearAll" and flags != "00":
        return "W00"
    return None


ROUTES = {state: {action: destination(state, action) for action in ACTIONS} for state in STATES}


def display(state):
    pane, flags = state[0], state[1:]
    if pane in RETURN_FROM:
        return state + (":Settings:Back to Wishlist" if pane in "AD" else ":Settings:Back to BiS List")
    if pane in "BK":
        return state + ":phase:22334"
    return state + ":wishlist:" + ROWS[flags]


def pending_display(source, target):
    if target[0] not in WISHLIST or source[1:] == target[1:]:
        return None
    return f"{target}:wishlist:Finishing display"


def model_text():
    return "".join(
        "\t".join((state, action, target or "-", display(target or state), pending_display(state, target or state) or "-")) + "\n"
        for state in STATES for action, target in ROUTES[state].items()
    )


def check_publications(lines):
    already_drawn = False
    for number, line in enumerate(lines, 1):
        fields = line.rstrip("\r\n").split("\t")
        if fields[0] != "publication":
            continue
        if len(fields) not in {6, 7} or fields[1] not in ROUTES or fields[2] not in ACTIONS:
            raise ValueError(f"Malformed Wishlist acquisition publication at line {number}")
        _, source, action, stage, expected, observed, *_ = fields
        target = ROUTES[source][action] or source
        settled = display(target)
        acceptable = {settled}
        if not already_drawn and stage in {"first", "intervening"}:
            pending = pending_display(source, target)
            if pending:
                acceptable.add(pending)
        if observed not in acceptable:
            raise ValueError(f"Wrong {stage} Wishlist acquisition display at line {number}: {observed}")
        described = set(expected[7:].split("|")) if expected.startswith("one of ") else {expected}
        if described != acceptable:
            raise ValueError(f"Publication oracle differs from the model at line {number}")
        already_drawn = stage != "settled" and observed == settled
