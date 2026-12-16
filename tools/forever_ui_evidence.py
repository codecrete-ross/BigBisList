"""Check archived simulated controls without executing the inspected addon."""
from collections import Counter, defaultdict
import hashlib
import html
import json
import math
import re

FAULTS = ("overlap", "missing", "child", "wrong-click", "inactive", "selection",
          "filter", "contradiction", "stale-hover")


def require(condition, detail):
    if not condition:
        raise ValueError(f"UI inspection: {detail}")


def verify(files, commit):
    info = json.loads(files["inspection.json"])
    require(info["schema"] == "forever-ui-inspection-v1" and info["commit"] == commit
            and info["dirty"] is False and info["simulated"] is True, "identity")
    require(isinstance(info["outcomes"],dict) and set(info["outcomes"]) == {"controls", *FAULTS}, "outcomes")
    for key, row in info["outcomes"].items():
        text = files[key+".log"].decode()
        normal = key == "controls"
        require(type(row["exit"]) is int and row["exit"] == int(not normal)
                and row["expected"] is True, key)
        require(re.findall(r"inspection/([^\s]+)", text) == ([] if normal else [key]), key)
        require(text and (text.splitlines()[-1] == "inspection-passed") == normal, key)

    lines = files["controls.log"].decode().splitlines()
    records = [line for line in lines if line.startswith("control\t")]
    require(records and files["inventory.tsv"] == ("\n".join(records)+"\n").encode(), "inventory")
    counts, ids = Counter(), set()
    for line in records:
        _, state, index, name, parent, x, y, w, h, enabled, selected, actions = line.split("\t")
        require((state,index) not in ids and int(index)>0 and state and actions and name and parent, "control")
        require(all(math.isfinite(float(v)) for v in (x,y,w,h)) and float(w)>0 and float(h)>0, "geometry")
        require({enabled,selected} <= {"true","false"}, "flags")
        ids.add((state,index))
        counts[state] += 1

    boxes, render = defaultdict(list), defaultdict(list)
    for line in lines:
        if not line.startswith("rect\t"):
            continue
        _, state, name, x, y, w, h, label = line.split("\t")
        x,y,w,h = map(float,(x,y,w,h))
        require(state in counts and all(math.isfinite(v) for v in (x,y,w,h))
                and w>0 and h>0 and min(x,y)>=-.5, "rectangle")
        for left, top, right, bottom in boxes[state]:
            require(x+w<=left+.5 or right<=x+.5 or y+h<=top+.5 or bottom<=y+.5, "overlap "+state)
        boxes[state].append((x,y,x+w,y+h))
        render[state].append(f'<div style="left:{x}px;top:{y}px;width:{w}px;height:{h}px">'
                             f'{html.escape(label or name)}</div>')
    body = ''.join(f'<h2>{html.escape(k)}</h2><section>{"".join(v)}</section>' for k,v in render.items())
    require(body and files["toolbar.html"].decode().endswith(body), "preview")
    return dict(commit=commit, simulated=True, observations=len(records), states=counts,
                rectangles=sum(map(len,boxes.values())), panels=len(boxes), faults=FAULTS)


def archive(run, directory, result, db):
    commit = result["commit"]
    source = run/"evidence"/commit/"37ui"
    sequence, after = run/"sequence.json", run/"after-mac.json"
    if not source.exists() or not sequence.is_file() or not after.is_file():
        return
    end, receipt = (json.loads(path.read_text()) for path in (sequence,after))
    require(end["commit"] == receipt["commit"] == commit and receipt["name"] == "after-mac", "receipt")
    names = ["inspection.json","inventory.tsv","toolbar.html","controls.log",*(n+".log" for n in FAULTS)]
    require(not source.is_symlink() and all((source/n).is_file() and not (source/n).is_symlink()
                                          for n in names), "missing or indirect input")
    files = {n:(source/n).read_bytes() for n in names}
    review = verify(files,commit)
    require(all((source/n).read_bytes()==data for n,data in files.items()), "changed during read")
    review.update(source=str(source), package=result["package"], source_completed=end["source_completed"],
                  after_exit=receipt["exit"], inputs={k:hashlib.sha256(v).hexdigest() for k,v in files.items()})
    # The controlled helmet is a separate assertion from observed matrix glyphs.
    log = run/"after-mac.log"
    if log.is_file() and not log.is_symlink():
        content = log.read_bytes()
        review["after_log_sha256"] = hashlib.sha256(content).hexdigest()
        cue = "test_paper_doll_positive_cue_clears_before_work_runs"
        verdicts = [s for s in content.decode(errors="replace").splitlines()
                    if s.startswith(cue+" (tests.test_forever_badge_lifecycle.BadgeLifecycleTests."+cue+")")]
        review["positive_cue"] = ("passed" if len(verdicts)==1 and verdicts[0].endswith(" ... ok")
                                  else "unverified")
    body = json.dumps(review,sort_keys=True,indent=2)
    key = hashlib.sha256(body.encode()).hexdigest()
    dest = directory/"37ui"/key
    dest.mkdir(parents=True,exist_ok=True)
    for name,data in files.items():
        target = dest/name
        if not target.exists():
            temp = target.with_suffix(".partial")
            temp.write_bytes(data)
            temp.replace(target)
        require(target.read_bytes()==data,"snapshot "+name)
    path = dest/"review.json"
    temp = path.with_suffix(".partial")
    temp.write_text(body)
    temp.replace(path)
    db.execute("CREATE TABLE IF NOT EXISTS ui_inspections (evidence TEXT PRIMARY KEY,commit_id TEXT,review TEXT)")
    db.execute("INSERT OR IGNORE INTO ui_inspections VALUES(?,?,?)",(key,commit,str(path)))
    print(commit,"simulated controls",review["observations"],"panels",review["panels"])
    return review
