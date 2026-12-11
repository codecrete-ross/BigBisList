"""Model two warmed inspector histories and the controls connecting both Ring Compare origins."""
from itertools import product

ACTIONS = ("switch", "compare", "back", "settings", "first", "second", "survival", "threat")
DETAILS = tuple(tab + "D" + purpose for tab, purpose in product("BW", "ST"))
COMPARE = tuple(tab + "X" + purpose + reference + scope
                for tab, scopes in (("B", "AR"), ("W", "R"))
                for purpose, reference, scope in product("ST", "AB", scopes))
BASE = DETAILS + COMPARE
STATES = BASE + tuple(state + "s" for state in BASE)


def successors(state):
    choices = dict.fromkeys(ACTIONS)
    if state.endswith("s"):
        choices.update(settings=state, back=state[:-1])
        return choices
    tab, pane, purpose = state[:3]
    other = "W" if tab == "B" else "B"
    choices.update(switch=other + "D" + purpose, settings=state + "s")
    if pane == "D":
        scope = "A" if tab == "B" and purpose == "S" else "R"
        choices["compare"] = tab + "X" + purpose + "A" + scope
    else:
        choices.update(
            back=tab + "D" + purpose,
            first=state[:3] + "A" + state[4],
            second=state[:3] + "B" + state[4],
            survival=state[:2] + "S" + state[3:],
            threat=state[:2] + "T" + state[3:],
        )
    return choices


DESTINATIONS = {state: successors(state) for state in STATES}


def model_text():
    return "".join(f"{source}\t{action}\t{target or '-'}\n"
                   for source, routes in DESTINATIONS.items() for action, target in routes.items())


def check_publications(lines):
    active = None
    ready = False
    for number, line in enumerate(lines, 1):
        fields = line.rstrip("\r\n").split("\t")
        if fields[0] in {"direct-start", "walk-start"}:
            active = tuple(fields[1:3] if fields[0] == "direct-start" else fields[2:4])
            ready = False
        elif fields[0] == "walk" or fields[:2] == ["model", "direct"]:
            active = None
        elif fields[0] == "publication":
            source, action, phase, expected, observed = fields[1:6]
            request = DESTINATIONS[source][action]
            target = request or source
            allowed = [target]
            may_start_work = action in {"switch", "compare", "first", "second", "survival", "threat"}
            returning_new_purpose = (action == "back" and source[:2] == "BX" and not source.endswith("s")
                                     and source[2] != {"A": "S", "R": "T"}[source[4]])
            if request and request != source and (may_start_work or returning_new_purpose) and phase != "settled" and not ready:
                allowed.append(target + "-pending")
            wanted_field = target if len(allowed) == 1 else "one of " + "|".join(allowed)
            if active != (source, action) or expected != wanted_field or observed not in allowed:
                raise ValueError(f"Remembered Ring publication {number} differs from {source}/{action}/{phase}")
            ready = observed == target
