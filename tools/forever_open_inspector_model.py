"""Independent model for the warm By Slot and Wishlist inspectors."""

ACTIONS = ('biSList', 'wishlist', 'details', 'close', 'compare', 'settings', 'back')
WORKSPACES = tuple(screen + pane for screen in 'BW' for pane in 'LDX')
STATES = WORKSPACES + tuple(state + 'S' for state in WORKSPACES)


def successors(origin):
    results = dict.fromkeys(ACTIONS)
    if origin.endswith('S'):
        results.update(settings=origin, back=origin[:-1])
        return results
    tab, pane = origin
    for trigger, target in (('biSList', 'B'), ('wishlist', 'W')):
        results[trigger] = target + ('L' if tab == target or pane == 'L' else 'D')
    results['settings'] = origin + 'S'
    if pane == 'X':
        results['back'] = tab + 'D'
    else:
        results['details'] = tab + 'D'
        if pane == 'D':
            results.update(close=tab + 'L', compare=tab + 'X')
    return results


DESTINATIONS = {state: successors(state) for state in STATES}




def model_text():
    return "".join(f"{source}\t{action}\t{target or '-'}\n"
                   for source, actions in DESTINATIONS.items() for action, target in actions.items())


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
            if request and phase != "settled" and not ready:
                switching = action in {"biSList", "wishlist"} and request[0] != source[0]
                opening = action == "compare" and request.endswith("X")
                if switching or opening:
                    allowed.append(request + "-pending")
            expected_field = target if len(allowed) == 1 else "one of " + "|".join(allowed)
            if active != (source, action) or expected != expected_field or observed not in allowed:
                raise ValueError(f"Open-inspector publication {number} did not match {source}/{action}/{phase}")
            ready = observed == target
