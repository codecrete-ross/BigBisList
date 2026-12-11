"""Independent state and publication oracle for the pinned Wishlist Ring route."""

ACTIONS = ("list", "wishlist", "wishDetails", "close", "compare", "refMenu", "purposeMenu", "scopeMenu",
           "first", "second", "survival", "threat", "recommended", "owned", "all", "dismiss", "settings", "back")
MENUS = {"refMenu": "V", "purposeMenu": "P", "scopeMenu": "F"}
PAGE = tuple(page + purpose for page in "BWD" for purpose in "ST")
COMPARE = tuple("X" + purpose + reference + scope for purpose in "ST" for reference in "AB" for scope in "ROA")
STATES = PAGE + COMPARE + tuple(code + menu for code in COMPARE for menu in "VPF") + tuple(
    code + "s" for code in PAGE + COMPARE)


def route(code):
    result = dict.fromkeys(ACTIONS)
    pane, purpose = code[:2]
    if code.endswith("s"):
        result.update(settings=code, back=code[:-1])
        return result
    result.update(list="B" + purpose, wishlist="W" + purpose)
    if pane in "DX":
        # An immediate tab switch leaves the inspector open. Its blank and
        # rebound states require an additional model beyond this closed return.
        del result["list"]
    if pane != "X":
        result["settings"] = code + "s"
        if pane in "WD":
            result["wishDetails"] = "D" + purpose
        if pane == "D":
            result.update(close="W" + purpose, compare="X" + purpose + "AR")
        return result
    base = code[:4]
    menu = code[4:]
    result.update(settings=base + "s", back="D" + purpose)
    result.update({control: base if menu == letter else base + letter for control, letter in MENUS.items()})
    if menu:
        result["dismiss"] = base
    if menu == "V":
        result.update(first=base[:2] + "A" + base[-1], second=base[:2] + "B" + base[-1])
    if menu == "P":
        result.update(survival="XS" + base[2:], threat="XT" + base[2:])
    if menu == "F":
        result.update(recommended=base[:3] + "R", owned=base[:3] + "O", all=base[:3] + "A")
    return result


ROUTES = {state: route(state) for state in STATES}


def allowed(source, action, target, stage):
    target = target or source
    if stage == "settled" or target[0] != "X" or target.endswith("s"):
        if stage != "settled" and action == "list" and target[0] == "B" and source[0] in "WDX":
            return {target, target + "-pending"}
        return {target}
    # A new request can show the target inputs with its own pending row.
    churn = action in {"compare", "first", "second", "threat", "survival", "recommended", "owned", "all"}
    return {target, target + "-pending"} if churn and target[:4] != source[:4] else {target}


def check_publications(lines):
    active = None
    settled = False
    ready = False
    for number, line in enumerate(lines, 1):
        fields = line.rstrip("\r\n").split("\t")
        if fields[0] in {"direct-start", "walk-start"}:
            source, action = fields[1:3] if fields[0] == "direct-start" else fields[2:4]
            active = source, action
            settled = False
            ready = False
        elif fields[0] == "walk" or fields[:2] == ["model", "direct"]:
            active = None
        elif fields[0] == "publication":
            if active != tuple(fields[1:3]):
                raise ValueError(f"The publication is detached from its action at line {number}")
            source, action = active
            phase, claimed, observed = fields[3:6]
            destination = ROUTES[source][action]
            if settled or claimed != observed or observed not in allowed(source, action, destination, phase):
                raise ValueError(f"The visible publication violates the Wishlist Ring model at line {number}")
            if ready and observed.endswith("-pending"):
                raise ValueError(f"The completed comparison disappeared at line {number}")
            ready = not observed.endswith("-pending")
            if phase == "settled":
                settled = True


def model_text():
    return "".join(f"{source}\t{action}\t{target or '-'}\n"
                   for source, choices in ROUTES.items() for action, target in choices.items())
