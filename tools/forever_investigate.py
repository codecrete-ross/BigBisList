"""Read finished Forever receipts. Never promote a timing observation to a gate."""
import argparse
import csv
import hashlib
import json
import math
import re
import sqlite3

from collections import Counter, defaultdict
from contextlib import closing
from pathlib import Path
from statistics import median

from tools.forever_observe import watch


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def distribution(samples):
    ordered = sorted(v for v in samples if v is not None)
    if not ordered:
        return {"n": 0}
    result = dict(n=len(ordered), median=median(ordered), worst=ordered[-1])
    for p, minimum in ((95, 20), (99, 100)):
        if len(ordered) >= minimum:
            result[f"p{p}"] = ordered[math.ceil(len(ordered)*p/100)-1]
    return result


def regression(pairs):
    # Each pair is predecessor then candidate. Require independent run IDs.
    if len(pairs) < 3 or len({p["run"] for p in pairs}) != len(pairs):
        return None
    if len({p["context"] for p in pairs}) != 1 or any(p["instrumented"] for p in pairs):
        return None
    return sum(p["after"] - p["before"] > 50 and p["after"] > 1.2*p["before"]
               for p in pairs) >= math.floor(len(pairs)/2)+1


def metrics(line):
    return {key: None if value == "-" else float(value)
            for key, value in re.findall(r"(\w+)=(-|\d+(?:\.\d+)?)(?=\s|$)", line)}


def interactions(lines):
    rows = []
    for number, line in enumerate(lines, 1):
        start = re.match(r"(\S+/\d+fps) (\S+) first_ms=", line)
        if start:
            rows.append(dict(label=start[2], context=start[1], line=number, jobs=[], **metrics(line)))
        elif rows:
            row = rows[-1]
            label = row["label"]
            if line.startswith(label+"-work "):
                row["jobs"].append(dict(job=line.split(" jobs=")[0][len(label)+6:], **metrics(line)))
            elif line.startswith((label+" final_ms=", label+" first_visible_section_ms=", label+" native_ms=")):
                row.update(metrics(line))
    return rows


def alerts(row):
    for key, limit in (("callback_max_ms", 10), ("first_visible_section_ms", 500),
                       ("final_primary_visible_ms", 1000), ("first_ms", 1000)):
        if (row.get(key) or 0) > limit:
            yield key
    if row["label"] == "equipment-invalidates-held-hover" and row.get("final_primary_visible_ms") is None:
        yield "unverified-revision"


def broad_draw(line, eligible=True):
    row = metrics(line)
    historical = "mode=historical " in line
    if (row["losses"] or row["missing"] or row.get("hidden") or row["expected"] != row["present"]
            or (row["expected"] != 0 if historical else row["expected"] <= 0)):
        yield "badge-loss"
    if "mode=reload " in line:
        if eligible and (row.get("last_ms") is None or row["last_ms"] > 0):
            yield "saved-first-draw"
        if row["scores"] or row["comparisons"]:
            yield "repeat-score"


def controls(base, identity):
    build = identity["client"]["build"].split(".")[-1]
    for log in sorted(base.glob(f"broad-bags-{build}-*.log")):
        receipt = log.with_suffix(".json")
        if not receipt.is_file():
            continue
        saved = json.loads(receipt.read_text())
        if saved["output"] != digest(log) or any(saved["inputs"][key] != identity[key]
                                                for key in ("commit","client","package")):
            raise ValueError(f"Stale broad control {log.name}")
        lines = log.read_text().splitlines()
        restricted = []
        for line in lines:
            if line.startswith("pinned-native-recovery\t"):
                _, build_id, frame, compares, scores, premature = line.split("\t")
                if int(compares) or int(scores):
                    restricted.append("restricted-work")
                if int(premature):
                    restricted.append("premature-badge")
            if line.startswith("pinned-native-startup\t") and any(map(int,line.split("\t")[2:])):
                restricted.append("premature-inventory")
        for line in lines:
            if line.startswith("broad-pinned "):
                yield dict(name=log.stem, injected=log.stem.endswith("-fault"),
                           issues=restricted + list(broad_draw(line, "-startup-" not in log.stem
                                                              and "-open-route" not in log.stem)),
                           measurements=metrics(line),
                           exit=saved["exit"], log=saved["output"])


def analyze(root):
    manifest = json.loads((root/"manifest.json").read_text())
    commit, package = manifest["commit"], manifest["archive_sha256"]
    if root.name != commit:
        raise ValueError("Wrong evidence directory")
    index = root/"index.json"
    if index.exists():
        files = json.loads(index.read_text())["files"]
        expected = {k.split("/", 3)[3]: v for k, v in files.items() if k.startswith("archives/")}
        if expected != manifest["members"] or any(not k.startswith(f"archives/{package}/BigBiSList/")
                                                 for k in files if k.startswith("archives/")):
            raise ValueError("Wrong runtime inventory")
        for name, value in files.items():
            if not name.startswith("archives/") and digest(root/name) != value:
                raise ValueError(f"Changed evidence {name}")
    findings, groups = [], defaultdict(list)
    result = dict(commit=commit, package=package, reports={}, cases={}, issues=findings, gaps=[])
    for suite in ("captures", "controls", "host-controls", "adaptive", "viewport", "hosts"):
        path = root/suite/"report.json"
        if not path.exists():
            result["gaps"].append(suite)
            continue
        report = json.loads(path.read_text())
        identity = report["inputs"]
        if identity["commit"] != commit or identity["package"] != package:
            raise ValueError(f"Stale {suite} report")
        build = identity["client"]["build"]
        rows = report["cases"]
        if suite == "host-controls":
            result["broad"] = list(controls(path.parent,identity))
            for pos, control in enumerate(result["broad"]):
                if not control["injected"]:
                    findings.extend([suite,control["name"],issue,pos] for issue in control["issues"])
        result["reports"][suite] = dict(build=build, status=report["status"], count=len(rows),
            exits=dict(Counter(str(r.get("exit")) for r in rows)),
            local=report.get("local_prerelease", {}).get("status"), sha256=digest(path))
        if report["status"] == "failed" and result["reports"][suite]["local"] != "diagnostic":
            findings.append([suite,"report","behavior-or-incomplete",-1])
        for i, case in enumerate(rows):
            name = case.get("case") or case.get("name") or str(i)
            if case.get("detected_as_expected") is False or (case.get("exit") and not case.get("detected_as_expected")):
                findings.append([suite, name, "unexpected-exit", i])
            if suite == "adaptive":
                base = path.parent
                receipt = json.loads((base/(name+".json")).read_text())
                log = base/(name+".log")
                if (receipt["output"] != digest(log) or receipt["exit"] != case["exit"]
                        or any(receipt["inputs"][k] != identity[k] for k in ("commit","client","package"))):
                    raise ValueError(f"Unverified adaptive log {name}")
                timing = case["timings"]
                readings = [metrics(line) for line in log.read_text().splitlines() if line.startswith("adaptive-band ")]
                if len(readings) != 1:
                    raise ValueError(f"No unique adaptive sample for {name}")
                for key in ("visible_ms","badge_visual_ms","first_complete_advice_ms","exact_score_calls"):
                    if readings[0].get(key) != (None if timing[key] == "-" else float(timing[key])):
                        raise ValueError(f"Contradictory adaptive sample {name}/{key}")
                result.setdefault("adaptive",{})[name] = timing
                if (readings[0].get("visible_ms") or 0)>1000:
                    findings.append([suite,name,"settled-details",i])
                if (readings[0].get("badge_visual_lost_frames") or 0)>0:
                    findings.append([suite,name,"badge-loss",i])
            if suite != "hosts":
                continue
            base = path.parent
            log, ledger = base/(name+".log"), base/(name+"-frames.csv")
            receipt = json.loads((base/(name+".json")).read_text())
            inputs = receipt["inputs"]
            if (any(inputs[k] != identity[k] for k in ("package","commit","client"))
                    or any(inputs[k] != case[k] for k in ("host","fps","cache","window"))
                    or receipt["exit"] != case["exit"] or receipt["output"] != digest(log)
                    or receipt["files"].get(ledger.name) != digest(ledger)):
                raise ValueError(f"Invalid receipt {name}")
            lines = log.read_text().splitlines()
            with ledger.open() as f:
                frames = list(csv.DictReader(f))
            actions = interactions(lines)
            for number,line in enumerate(lines,1):
                if line.startswith("swap="):
                    for _,issue in watch([dict(type="swap", **metrics(line))]):
                        findings.append([suite,name,issue,number])
            result["cases"][name] = dict(exit=case["exit"], status=case["status"],
                idle=case["ten_minute_idle_passed"], actions=actions,
                frame_ms=distribution(float(r["addon_ms"]) for r in frames),
                over=sum(int(r["over_budget"]) for r in frames), log=digest(log))
            if not case["ten_minute_idle_passed"]:
                findings.append([suite,name,"idle",i])
            for row in actions:
                groups[row["label"]].append(row)
                for kind in alerts(row):
                    findings.append([suite,name,kind,row["line"]])
    result["scenarios"] = {label: {key: distribution(r.get(key) for r in rows)
        for key in ("first_ms","final_ms","first_visible_section_ms","final_primary_visible_ms",
                    "first_current_purpose_ms","total_addon_cpu_ms","callback_max_ms","scores","scans","max_queued_jobs")}
        for label, rows in groups.items()}
    return result


def record(db, result):
    db.execute("""CREATE TABLE IF NOT EXISTS observations(
        family TEXT, evidence TEXT, commit_id TEXT, detail TEXT,
        PRIMARY KEY(family,evidence))""")
    db.execute("""CREATE TABLE IF NOT EXISTS defects(
        family TEXT PRIMARY KEY, priority TEXT DEFAULT 'Investigation',
        owner TEXT, cause TEXT, correction TEXT, integration TEXT, delivery TEXT)""")
    for suite, case, kind, pos in result["issues"]:
        report = result["reports"][case if suite=="development" else suite]
        action = next((r for r in result["cases"].get(case,{}).get("actions",[]) if r["line"] == pos), {})
        family = "/".join((suite,case,action.get("label",""),kind))
        measurement = action or result.get("adaptive",{}).get(case,{})
        if suite == "host-controls":
            measurement = next((x for x in result.get("broad",[]) if x["name"]==case),{})
        detail = dict(report=report, package=result["package"], case=case, position=pos,
                      measurement=measurement, artifact=report.get("source",f"{suite}/report.json"), trigger=kind)
        db.execute("INSERT OR IGNORE INTO defects(family) VALUES(?)", (family,))
        db.execute("INSERT OR IGNORE INTO observations VALUES(?,?,?,?)",
                   (family, report["sha256"], result["commit"], json.dumps(detail)))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("store", type=Path)
    args = parser.parse_args()
    with closing(sqlite3.connect(args.store/"defects.sqlite")) as db, db:
        for manifest in sorted(args.store.glob("*/manifest.json")):
            result = analyze(manifest.parent)
            record(db, result)
            output = manifest.parent/"analysis.json"
            output.write_text(json.dumps(result, indent=2)+"\n")
            print(result["commit"], result["gaps"], Counter(x[2] for x in result["issues"]))
            for name, rows in result["scenarios"].items():
                if (rows["first_ms"].get("worst") or 0)>500:
                    print(name,rows["first_ms"],rows["first_visible_section_ms"],rows["final_ms"])


if __name__ == "__main__":
    main()
