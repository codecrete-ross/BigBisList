"""Small deterministic packaged walks. No game access, installation or gate changes."""
import argparse
import hashlib
import itertools
import json
import random
import re
import shutil
import subprocess
from pathlib import Path

from tools.forever_regression import ROOT, digest, run_once, safe_path, verified_package

ACTIONS = ("apply", "remove", "restrict", "deposit", "duplicate")
DRIVER = ROOT/"tests/forever_explore.lua"


def sequence(seed, count):
    rng = random.Random(seed)
    directed = ["deposit normal", "apply reverse", "deposit burst", "apply normal",
                "deposit reverse", "apply burst", "duplicate burst", "restrict normal", "remove burst"]
    return (directed + [rng.choice(ACTIONS)+" "+rng.choice(("normal", "normal", "reverse", "burst"))
                        for _ in range(count)])[:count]


def reduce_failure(actions, reproduces, limit=64):
    """Exhaust short subsequences first. Report incomplete minimization explicitly."""
    best = list(actions)
    if len(best)>6:
        # Drop large chunks before spending the remaining attempts on a proof.
        size = len(best)//2
        while size and limit>4:
            for offset in range(0,len(best),size):
                trial = best[:offset]+best[offset+size:]
                limit -= 1
                if reproduces(trial):
                    best = trial
                    break
                if limit<=4:
                    break
            size //= 2
    for length in range(len(best)):
        for trial in itertools.combinations(actions, length):
            if not limit:
                return best, False
            limit -= 1
            if reproduces(list(trial)):
                return list(trial), True
    return best, True


def validate_walk(lines, steps, fps):
    expected = dict(apply="active", remove="absent", restrict="restricted", deposit="bank")
    labels = dict(active="Active", absent="Missing", restricted="Unconfirmed", bank="In bank")
    state, count, active, settled = "absent", 0, False, False
    for line in lines:
        fields = line.split("\t")
        if fields[0] == "step":
            if active or count >= len(steps) or fields[1:] != [str(count+1),state,*steps[count].split()]:
                raise ValueError("Unexpected step")
            act = fields[3]
            target = expected.get(act,state)
            active, settled = True, False
            frames, display, snapshot = 0, None, None
        elif active and fields[:2] == ["display","frame"]:
            if settled or display is not None or snapshot is not None or len(fields)!=5:
                raise ValueError("Unexpected frame")
            display = fields[2:]
        elif active and fields[0]=="snapshot":
            if settled or snapshot is not None or len(fields)!=7:
                raise ValueError("Unexpected snapshot")
            snapshot = fields[1:]
        elif fields[0]=="publication" and active:
            phase = fields[3] if len(fields)==7 else None
            if (settled or fields[1:3] != [state,act] or not snapshot or phase!=snapshot[0]
                    or fields[4:6] != [labels[target]]*2 or fields[6:] != [str(count+1)]):
                raise ValueError("Wrong publication")
            _, scans, confirmed, physical, pending, ownership = snapshot
            if physical != ("4" if target=="bank" else "0") or int(scans)<1:
                raise ValueError("Wrong fixture stock")
            if phase=="settled":
                if display or not frames or confirmed!=physical or (pending,ownership)!=("false","false"):
                    raise ValueError("Unsettled inventory")
                settled = True
            else:
                if phase!=("first" if frames==0 else "intervening") or not display:
                    raise ValueError("Missing or reordered frame")
                item, label, stock = display
                if (item,label)!=("13452",labels[target]):
                    raise ValueError("Wrong visible supply")
                if stock.partition(" / ")[0]!="Bags 0 · Bank "+confirmed:
                    raise ValueError("Displayed stock differs from completed scan")
                frames += 1
            display, snapshot = None, None
        elif fields[0] == "sample":
            if not active or not settled or len(fields)!=7 or fields[1:3]!=[str(count+1),str(frames)]:
                raise ValueError("Missing settled sample")
            state, count, active = target, count+1, False
    if active or count != len(steps) or lines[-1:] != [f"completed\t{len(steps)}\t{fps}"]:
        raise ValueError("Incomplete walk")


def resources(lines):
    """Keep total action CPU separate from any single callback."""
    from tools.forever_investigate import distribution
    samples = [line.split("\t") for line in lines if line.startswith("sample\t")]
    retained = [line.split("\t") for line in lines if line.startswith("retained\t")]
    values = {name:distribution([float(row[i]) for row in samples])
              for i,name in enumerate(("frames","timers","controls","heap_kib","action_cpu_ms"),2)}
    if retained:
        values["post_gc"] = [dict(step=int(n),heap_kib=float(heap),controls=int(controls),timers=int(timers))
                             for _,n,heap,controls,timers in retained]
        first, last = values["post_gc"][0], values["post_gc"][-1]
        values["growth"] = {key:last[key]-first[key] for key in ("heap_kib","controls","timers")}
    return values


def inventory(runtime=ROOT):
    tests = "\n".join(p.read_text() for p in (ROOT/"tests").glob("*.lua"))
    patterns = {
        "registration": r'(?:[Rr]egister(?:Unit)?Event(?:Safe)?\(\s*|Register(?:Unit)?Event,\s*frame,\s*)"([A-Z_]+)"',
        "deferred": r'C_Timer\.|OnUpdate|:Schedule|:Enqueue',
        "invalidation": r'Invalidat|ClearCache|ResetCache',
        "traversal": r'\b(?:i?pairs)\(',
        "cancellation": r'Cancel|[Ss]tale|[Rr]evision',
    }
    for line in (runtime/"BigBiSList_Camelot.toc").read_text().splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        name = safe_path(line.strip())
        if not name.endswith(".lua") or (runtime/name).stat().st_size > 1_000_000:
            continue
        owner = None
        source = (runtime/name).read_text()
        array = r'for _, event in ipairs\(\{([^{}]*)\}\) do\s+pcall\(frame.RegisterEvent, frame, event\)'
        for group in re.finditer(array,source):
            for event in re.finditer(r'"([A-Z_]+)"',group[1]):
                yield dict(file=name,kind="registration",event=event[1],
                           line=source.count("\n",0,group.start(1)+event.start())+1,
                           literal_replay_reference=event[1] in tests)
        for n, line in enumerate(source.splitlines(),1):
            if line.strip().startswith("--"):
                continue
            fn = re.search(r'function\s+([\w.:]+)',line)
            if fn:
                owner = fn[1]
            for kind, pattern in patterns.items():
                hit = re.search(pattern,line)
                if hit:
                    row = dict(file=name,line=n,kind=kind,nearest_function=owner)
                    if kind == "registration":
                        row.update(event=hit[1], literal_replay_reference=hit[1] in tests)
                    yield row


def read_probe(log):
    """Keep terminal setup errors distinct from a verdict or timing sample."""
    rows = []
    from tools.forever_investigate import metrics
    from tools.forever_observe import watch
    lines = log.read_text(errors="replace").splitlines()
    adaptive = [metrics(line) for line in lines if line.startswith("adaptive-band ")]
    cadence = re.match(r"^(?:inline-)?(20|60|144)-",log.stem) or re.search(r"-(20|60|144)$",log.stem)
    for number,line in enumerate(lines,1):
        if line.startswith(("selection=","recovery=")):
            from tools.forever_selection import selection
            info, issues = selection(line)
        elif line.startswith("swap="):
            info = metrics(line)
            issues = [issue for _,issue in watch([dict(type="swap",**info)])]
            if info.get("event_peak_ms",0)>10:
                issues.append("slow-event")
            if info["swap"]>1 and info.get("scores"):
                issues.append("return-scores")
        elif line.startswith(("stationary-after-swaps/","stationary-after-selection/")):
            info = metrics(line)
            required = ("frames","timers","resumes","scans","checks","reads","scores","redraws")
            issues = [] if all(k in info for k in required) else ["missing-idle-counters"]
            if any(info.values()):
                issues.append("post-selection-activity" if "after-selection/" in line else "post-swap-activity")
        elif line.startswith("badge-clock "):
            info = dict(field.split("=",1) for field in line.split()[1:] if "=" in field)
            info.update(metrics(line))
            issues = []
            offer, decision, visible = (info.get(key) for key in ("offered_ms","decision_ms","visible_ms"))
            if decision is None or visible is None:
                issues.append("missing-badge-clock")
            else:
                delay = visible-decision
                info["decision_to_glyph_ms"] = round(delay, 3)
                if delay < 0:
                    issues.append("clock-order")
                elif cadence and delay > 1000/int(cadence[1]) + .011:
                    issues.append("late-badge-glyph")
                if offer is not None:
                    info["offer_to_decision_ms"] = round(decision-offer,3)
            if len(adaptive)!=1:
                issues.append("unverified-badge-draw")
            else:
                draw = adaptive[0]
                paint = draw.get("badge_visual_ms")
                if (paint is None or visible is None or abs(paint-visible)>.006
                        or info.get("glyph") is None or draw.get("badge_visual_glyph")!=info["glyph"]):
                    issues.append("badge-draw-mismatch")
                if draw.get("badge_visual_lost_frames"):
                    issues.append("badge-loss")
        elif " native_ms=" in line and "final_primary_visible_ms=" in line:
            info = metrics(line)
            issues = []
            visible, ready = info.get("final_primary_visible_ms"), info.get("primary_comparison_ms")
            # Pair only an adjacent record for the same interaction. An inline
            # draw has no enqueue clock. Never infer a zero queue duration.
            previous = lines[number-2] if number>1 else ""
            if previous.startswith(line.split()[0]+" primary_queued_ms="):
                info.update(metrics(previous))
                queued, paint = info.get("primary_queued_ms"), info.get("primary_paint_start_ms")
                if paint is None and visible is not None:
                    issues.append("missing-paint-clock")
                if paint is not None and queued is not None:
                    info["queue_to_paint_ms"] = round(paint-queued,3)
                    if paint<queued:
                        issues.append("paint-before-queue")
                    elif cadence and paint-queued>1000/int(cadence[1])+.011:
                        issues.append("queue-over-frame")
                if visible is not None and paint is not None:
                    info["paint_to_visible_ms"] = round(visible-paint,3)
                    if visible<paint:
                        issues.append("visible-before-paint")
            if (info.get("section_ms") or 0)>500:
                issues.append("slow-section")
            if visible is not None and visible>1000:
                issues.append("slow-primary")
            if visible is not None and ready is not None:
                info["ready_to_visible_ms"] = visible-ready
                if ready > visible:
                    issues.append("clock-order")
                elif cadence and visible-ready>1000/int(cadence[1])+.011:
                    # Eligibility is unknown between the two clocks.
                    issues.append("publication-gap")
        else:
            continue
        rows.append(dict(line=number,label=line.split()[0],observed=info,issues=issues))
    return rows


def paired(directory):
    """Read only attempts with exit receipts. Never infer package identity from a log name."""
    result = {}
    for line in (directory/"summary.tsv").read_text().splitlines():
        name, code = line.split("\t")
        if not re.fullmatch(r"[a-zA-Z0-9_-]+",name) or name in result:
            raise ValueError("Invalid or duplicate attempt")
        log = directory/(name+".log")
        if log.is_symlink() or not log.is_file():
            raise ValueError("Missing or indirect replay log")
        before = digest(log)
        result[name] = dict(exit=int(code),sha256=before,rows=read_probe(log))
        if digest(log) != before:
            raise ValueError("Replay changed during analysis")
    return result


def explore(out, seed, weekly, lua, candidate=None, private=False, *, extended=False):
    commit = subprocess.check_output(["git","rev-parse","HEAD"],cwd=ROOT,text=True).strip()
    if not Path(lua).is_file():
        raise ValueError("A Lua 5.1 executable is required")
    driver_commit = commit
    commit = candidate or commit
    folder = out/commit
    folder.mkdir(parents=True,exist_ok=True)
    runtime, meta = verified_package(folder,commit,None)
    (folder/"inventory.json").write_text(json.dumps(list(inventory(runtime)),indent=2))
    base = dict(commit=commit, driver_commit=driver_commit, package=meta["archive_sha256"], client="1.60.1.71427",
                runner=digest(Path(lua)), driver=digest(DRIVER), generator=digest(Path(__file__)),
                fixtures={p:digest(ROOT/"tests"/p) for p in
                          ("lua_ui_harness.lua","replay_forever_enhancements.lua","forever_supply_routes.lua")})
    failed = False
    seed_file = folder/"enchants.lua"
    driver = ROOT/"tests/replay_forever_enhancements.lua"
    for mode in ("seed","reload","relog"):
        key = dict(base,mode=mode,save=None if mode=="seed" else digest(seed_file))
        rec, log = run_once(folder,"enhance-"+mode,[lua,driver,runtime,mode,seed_file],
                            key,files=(seed_file,) if mode=="seed" else ())
        text = log.read_text()
        if rec["exit"] or (mode!="seed" and not re.search(r"requests\s+0\s+jobs\s+0\s+scores\s+0",text)):
            print(mode,"failed",text[-500:])
            return True
    for fps in (20,60,144):
        for count, span in ([(60,60),(480,60)] if weekly or extended else [(24,0)]):
            actions = sequence(seed+fps,count)
            stopped = []
            def replay(steps):
                body = "".join(a+"\n" for a in steps)
                token = hashlib.sha256(body.encode()).hexdigest()
                name = f"walk-{seed}-{fps}-{span}-{token[:16]}"
                path = folder/(name+".txt")
                path.write_text(body)
                result, log = run_once(folder,name,[lua,DRIVER,runtime,path,str(fps),str(span)],
                                       dict(base,seed=seed,fps=fps,span=span,steps=token))
                lines = log.read_text(errors="replace").splitlines()
                if result["exit"] == 0:
                    try:
                        validate_walk(lines,steps,fps)
                        if steps == actions:
                            summary = dict(log=digest(log),steps=token,measurements=resources(lines))
                            print("resources",fps,count,json.dumps(summary["measurements"],sort_keys=True))
                            (folder/(name+".resources.json")).write_text(json.dumps(summary,indent=2))
                    except ValueError as failure:
                        return str(failure)
                    return None
                indices = [int(s.split("\t")[1]) for s in lines if s.startswith("step\t")]
                if not stopped:
                    stopped.append(max(indices,default=len(steps)))
                    print("Last observations",[s for s in lines if s.startswith(("step\t","display\t","snapshot\t"))][-10:])
                return next((s for s in lines if "forever_supply_routes.lua:" in s),
                            f"incomplete exit {result['exit']}")
            error = replay(actions)
            if error:
                failed = True
                print(fps,error)
                if not error.startswith("incomplete"):
                    prefix = actions[:stopped[0]] if stopped else actions
                    if replay(prefix)!=error:
                        prefix = actions
                    minimal, proved = reduce_failure(prefix,lambda trial: replay(trial)==error,22)
                    for variant in ("normal","burst"):
                        print("control",variant,replay([s.split()[0]+" "+variant for s in minimal]))
                    print("reproduction",minimal,"shortest proved",proved)
            else:
                print("verified",commit,seed,fps,count,span)
    if private:
        from tools.forever_ring_explore import run
        run(folder,runtime,lua,base,seed,weekly)
    if weekly and not failed:
        from tools.forever_history_probe import history
        history(folder,runtime,lua,base)
    if subprocess.check_output(["git","rev-parse","HEAD"],cwd=ROOT,text=True).strip() != driver_commit:
        raise ValueError("Checkout changed mid-walk")
    return failed


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("out",type=Path)
    parser.add_argument("--seed",type=int,default=35)
    parser.add_argument("--weekly",action="store_true")
    parser.add_argument("--extended",action="store_true",help="Run long public supply walks without private histories")
    args = parser.parse_args()
    raise SystemExit(explore(args.out.resolve(),args.seed,args.weekly,shutil.which("lua") or "lua",extended=args.extended))
