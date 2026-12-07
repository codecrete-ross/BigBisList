"""Read-only cross-references between a pinned Blizzard UI export and shipped Lua."""

from pathlib import Path
import re
import subprocess


GENERATED = "Interface/AddOns/Blizzard_APIDocumentationGenerated/"
PROJECT = "Interface/AddOns/Blizzard_ProjectConstants/Camelot/ProjectConstants.lua"
TOOLTIP = "Interface/AddOns/Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua"
PAYLOADS = {"DataForever.lua", "GuideDataForever.lua", "GuideRanksForever.lua", "PublishedGearForever.lua"}
API_CALL = re.compile(r"\b(C_[A-Za-z0-9_]+)\s*\.\s*([A-Za-z_]\w*)")
MEMBER = re.compile(r"^\t\t\{\n(?P<body>.*?)^\t\t\},?$", re.M | re.S)
WORD = re.compile(r"[A-Za-z_]\w*")


def git(repo, *args):
    run = subprocess.run(["git", "-C", str(repo), *args], capture_output=True)
    if run.returncode:
        raise ValueError(run.stderr.decode(errors="replace").strip() or f"Git failed at {args[0]}")
    return run.stdout.decode("utf-8", errors="replace")


def tree(repo, rev, path):
    files = {}
    for record in git(repo, "ls-tree", "-rz", rev, "--", path).split("\0"):
        if record:
            metadata, name = record.split("\t", 1)
            files[name] = metadata.split()[-1]
    return files


def blob_texts(repo, objects):
    """Read Git blobs in one process. Object lengths are bytes, including for UTF-8."""
    objects = sorted(set(objects))
    data = subprocess.run(["git", "-C", str(repo), "cat-file", "--batch"],
                          input="".join(key + "\n" for key in objects).encode(),
                          check=True, capture_output=True).stdout
    result = {}
    offset = 0
    for key in objects:
        end = data.index(b"\n", offset)
        oid, kind, size = data[offset:end].split()
        if oid.decode() != key or kind != b"blob":
            raise ValueError(f"Missing source blob {key}")
        offset = end + 1
        result[key] = data[offset:offset + int(size)].decode("utf-8-sig", errors="replace").replace("\r\n", "\n")
        offset += int(size) + 1
    return result


def declarations(text):
    """Keep complete generated member blocks, including arguments, results and restrictions."""
    header = re.split(r"^\t(?:Functions|Events|Tables|Scripts) =\s*$", text, 1, flags=re.M)[0]
    namespace = re.search(r'^\tNamespace = "([^"]+)"', header, re.M)
    system = re.search(r'^\tName = "([^"]+)"', header, re.M)
    output = {}
    for match in MEMBER.finditer(text):
        body = match["body"]
        named = re.search(r'^\t{3}Name = "([^"]+)"', body, re.M)
        if not named:
            continue
        literal = re.search(r'^\t{3}LiteralName = "([^"]+)"', body, re.M)
        name = named[1]
        kind = re.search(r'^\t{3}Type = "([^"]+)"', body, re.M)
        if literal:
            symbol = literal[1]
        elif namespace and kind and kind[1] == "Function":
            symbol = namespace[1] + "." + name
        elif 'Type = "ScriptObject"' in header and system:
            symbol = system[1] + ":" + name
        else:
            symbol = name
        output[symbol] = (header, body, text.count("\n", 0, match.start()) + 2)
    return output


def runtime_files(root):
    toc = (root / "BigBiSList_Camelot.toc").read_text(encoding="utf-8-sig")
    return [row for line in toc.splitlines() if (row := line.strip().replace("\\", "/")).endswith(".lua")
            and not row.startswith(("#", "lib/")) and row not in PAYLOADS]


def callsites(root):
    direct, words = {}, {}
    files = runtime_files(root)
    for name in files:
        for number, line in enumerate((root / name).read_text(encoding="utf-8-sig").splitlines(), 1):
            location = f"{name}:{number}"
            for group, member in set(API_CALL.findall(line)):
                direct.setdefault(group + "." + member, []).append(location)
            for word in set(WORD.findall(line)):
                words.setdefault(word, []).append(location)
    return files, direct, words


def catalog(repo, rev):
    paths = {name: oid for name, oid in tree(repo, rev, GENERATED).items() if name.endswith(".lua")}
    blobs = blob_texts(repo, paths.values())
    index = {}
    for name, oid in paths.items():
        for symbol, declaration in declarations(blobs[oid]).items():
            index.setdefault(symbol, []).append((name, declaration))
    return index


def audit(root, repo, rev):
    files, direct, words = callsites(root)
    index = catalog(repo, rev)
    # These are candidates: a matching name can also be an addon method, literal or comment.
    events, globals_used, widget_methods = {}, {}, {}
    for name, definitions in index.items():
        leaf = re.split(r"[.:]", name)[-1]
        if leaf not in words:
            continue
        if ":" in name:
            widget_methods[name] = words[leaf]
        elif re.fullmatch(r"[A-Z][A-Z0-9_]+", name) and "LiteralName =" in definitions[0][1][1]:
            events[name] = words[leaf]
        elif "." not in name and '\tType = "Function"' in definitions[0][1][1]:
            globals_used[name] = words[leaf]
    return {
        "source_commit": rev, "runtime_modules": files,
        "documented": {name: locations for name, locations in sorted(direct.items()) if name in index},
        "needs_other_evidence": {name: locations for name, locations in sorted(direct.items()) if name not in index},
        "event_name_matches": events, "global_name_matches": globals_used, "widget_method_name_matches": widget_methods,
        "scope": "Textual references in first-party Camelot TOC Lua. Confirm binding, aliases, templates, mixins, host callbacks, restrictions and runtime availability at the call site.",
    }


def lookup(root, repo, rev, symbol):
    index = catalog(repo, rev)
    leaf = re.split(r"[.:]", symbol)[-1]
    _, direct, words = callsites(root)
    found = False
    for name, entries in index.items():
        if name == symbol or (leaf == symbol and re.split(r"[.:]", name)[-1] == symbol):
            for path, (header, body, line) in entries:
                print(f"{name}  {path}:{line}\n{header.strip()}\n{body.strip()}")
            found = True
    search = subprocess.run(["git", "-C", str(repo), "grep", "-n", "-F", "-e", symbol, rev, "--",
                             "Interface", f":(exclude){GENERATED}**"], capture_output=True, text=True,
                            encoding="utf-8", errors="replace")
    if search.returncode not in (0, 1):
        raise ValueError(search.stderr)
    hits = search.stdout.splitlines()
    if hits:
        definition = re.compile(r"(?:\bfunction\s+" + re.escape(symbol) + r"\s*\(|\bname=\""
                                + re.escape(symbol) + r"\"|" + re.escape(symbol) + r"\s*=\s*function\b)")
        hits.sort(key=lambda line: not definition.search(line))
        print(f"Blizzard UI references ({len(hits)}). First 12:")
        for line in hits[:12]:
            print(line.removeprefix(rev + ":").strip())
    if symbol in direct:
        print("Addon references to qualified name:", ", ".join(direct[symbol]))
    elif leaf in words:
        print("Possible addon references by name:", ", ".join(words[leaf]))
    if not found and not hits:
        raise ValueError(f"No matching declaration or literal Blizzard UI reference for {symbol} at {rev}")


def implementation_references(repo, before, after, words):
    patch = git(repo, "diff", "--no-ext-diff", "--no-renames", "-U0", before, after, "--",
                "Interface", f":(exclude){GENERATED}**")
    references = {}
    path = None
    patterns = (r"\bfunction\s+([\w.:]+)", r'\b(?:name|mixin|inherits|function)="([\w.:]+)"',
                r'"([A-Z][A-Z_0-9]+)"', r"\b(C_\w+\.\w+)")
    for line in patch.splitlines():
        if line.startswith("diff --git "):
            path = line.partition(" b/")[2]
        elif path and line.startswith(("+", "-", "@@")) and not line.startswith(("+++", "---")):
            for pattern in patterns:
                for name in re.findall(pattern, line):
                    leaf = re.split(r"[.:]", name)[-1]
                    if leaf in words:
                        references.setdefault(path, {})[name] = words[leaf]
    return references


def compare(root, repo, before, after):
    old, new = (tree(repo, rev, "Interface") for rev in (before, after))
    changed = sorted(path for path in old.keys() | new.keys() if old.get(path) != new.get(path))
    docs = [p for p in changed if p.startswith(GENERATED) and p.endswith(".lua")]
    text = blob_texts(repo, [side[p] for p in docs for side in (old, new) if p in side])
    _, direct, words = callsites(root)
    records = []
    for path in docs:
        prior, current = (declarations(text[side[path]]) if path in side else {} for side in (old, new))
        for name in sorted(prior.keys() | current.keys()):
            if name in prior and name in current and prior[name][:2] == current[name][:2]:
                continue
            status = "added" if name not in prior else "removed" if name not in current else "changed"
            leaf = re.split(r"[.:]", name)[-1]
            records.append({"symbol": name, "change": status, "source": path,
                            "old_line": prior[name][2] if name in prior else None,
                            "new_line": current[name][2] if name in current else None,
                            "possible_callers": direct.get(name, words.get(leaf, []))})
    return {"from": before, "to": after, "source_changes": {
                p: "added" if p not in old else "removed" if p not in new else "changed" for p in changed},
            "declaration_changes": records,
            "possible_ui_callers": implementation_references(repo, before, after, words),
            "review": "Inspect the full Git diff for changed Lua, XML, TOCs, indirect callers and declarations outside the indexed format. A zero caller count does not establish compatibility."}
