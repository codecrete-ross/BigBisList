"""Independent publication expectations for the pinned Defense controls."""


VERDICTS = {"L": "best", "H": "conditional", "U": "unconfirmed", "UL": "unconfirmed", "UH": "unconfirmed"}


def destinations(base_states, base_actions, panes=()):
    confirmed, raw = {"UL": "L", "UH": "H"}, {"stage439": "UL", "stage440": "UH"}
    deliveries = {"apply439": "L", "apply440": "H", "restrict": "U"}
    result = {}
    for state in base_states:
        result[state] = {**deliveries, "skills": confirmed.get(state, state), "wait": state,
                         **{action: value if state.startswith("U") else None for action, value in raw.items()}}
        if set(result[state]) != set(base_actions):
            raise ValueError("The Defense model has a different control set from the replay")
    if not panes:
        return result
    workspace = {}
    for pane in panes:
        for reading, changes in result.items():
            workspace[pane + reading] = {
                **{action: pane + value if value is not None else None for action, value in changes.items()},
                "window": {"c": "l", "l": "c", "s": "x", "x": "s"}[pane] + reading,
                "settings": "s" + reading,
                "back": "l" + reading if pane == "s" else None,
                "skillsBack": "l" + changes["skills"] if pane == "s" else None,
                "backSkills": "l" + changes["skills"] if pane == "s" else None,
            }
    return workspace


def verify_publications(lines, model, workspace):
    active = None
    for number, line in enumerate(lines, 1):
        fields = line.rstrip("\r\n").split("\t")
        if fields[0] in {"direct-start", "walk-start"}:
            direct = fields[0] == "direct-start"
            if len(fields) != (4 if direct else 5):
                raise ValueError(f"Malformed Defense action at line {number}")
            source, action = fields[1:3] if direct else fields[2:4]
            if action not in model.get(source, {}):
                raise ValueError(f"Unexpected Defense control at line {number}")
            target = model[source][action] or source
            before, after = (source[1:], target[1:]) if workspace else (source, target)
            active = {"source": source, "action": action, "target": target, "before": VERDICTS[before],
                      "after": VERDICTS[after], "verdict_drawn": before == after,
                      "pane_drawn": source[0] == target[0]}
        elif fields[0] == "walk" or fields[:2] == ["model", "direct"]:
            active = None
        elif fields[0] == "publication":
            if not active or len(fields) not in {6, 7} or fields[1:3] != [active["source"], active["action"]]:
                raise ValueError(f"Defense publication has no matching action at line {number}")
            phase, actual = fields[3], fields[5]
            expected = active["after"]
            if phase in {"first", "intervening"}:
                allowed = {expected}
                if not active["verdict_drawn"]:
                    allowed.add("authored preview")
                if actual not in allowed:
                    raise ValueError(f"Defense verdict disagrees with the independent frame rule at line {number}")
                active["verdict_drawn"] = active["verdict_drawn"] or actual == expected
            elif phase == "workspace":
                target_pane = active["target"][0]
                allowed = {target_pane}
                if not active["pane_drawn"]:
                    allowed.update((active["source"][0], "preparing"))
                if not workspace or actual not in allowed:
                    raise ValueError(f"Defense workspace disagrees with the independent frame rule at line {number}")
                active["pane_drawn"] = active["pane_drawn"] or actual == target_pane
            elif phase == "immediate":
                if active["before"] == expected or expected == "best" or actual != "no dependent badge":
                    raise ValueError(f"Defense badge retirement disagrees with the independent frame rule at line {number}")
