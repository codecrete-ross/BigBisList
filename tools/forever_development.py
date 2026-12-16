"""Read archived development attempts. Directory names do not identify packages."""
import hashlib
import json
import re

from tools.forever_explore import paired
from tools.forever_investigate import digest, record


def draft(log):
    lines = log.read_text().splitlines()
    if lines and (lines[-1] in ("OK","FAILED") or lines[-1].startswith(("FAILED (","OK ("))):
        tests, = [int(m[1]) for line in lines if (m:=re.fullmatch(r"Ran (\d+) tests? in [\d.]+s",line))]
        return dict(tests=tests, outcome=lines[-1], issues=[] if lines[-1].startswith("OK") else ["draft-failure"])
    if log.name not in ("guide.log","search.log"):
        raise ValueError("Missing draft outcome")
    labels = {"guide.log":["open","top","slot","all","guide restored"],
              "search.log":["open","280061","item:280061","Bracers",""]}
    rows = [line.split("\t") for line in lines]
    if [row[0] for row in rows]!=labels[log.name] or any(len(row)!=7 for row in rows):
        raise ValueError("Incomplete passive walk")
    issues = []
    for label,view,state,error,requests,scores,packed in rows:
        if (view,state,error)!=("bisList","ready","nil"):
            issues.append("passive-display")
        if int(requests) or int(scores):
            issues.append("passive-calculation")
        if (log.name=="search.log" or label in ("open","top")) and int(packed):
            issues.append("passive-lookup")
    return dict(draws=rows,issues=sorted(set(issues)),outcome="observations only")


def scan(store, root, db, extra=()):
    """Index closed summaries, keeping the distinct attempt and control for each issue."""
    folder = store/"development"
    folder.mkdir(exist_ok=True)
    sources = [*root.glob("evidence/*/*/summary.tsv"),*root.glob("drafts/*/*.log"),*extra]
    failures = []
    for path in sorted(set(sources)):
        try:
            if path.is_symlink() or not path.is_file():
                raise ValueError("Indirect or missing evidence")
            before = digest(path)
            if path.name=="summary.tsv":
                attempts = paired(path.parent)
                if not attempts:
                    raise ValueError("Empty summary")
            else:
                item = draft(path)
                attempts = {path.stem:dict(exit=None,sha256=before,rows=[
                    dict(line=1,label=path.stem,observed=item,issues=item["issues"])])}
            if before!=digest(path):
                raise ValueError("Source changed during analysis")
            result = dict(source=str(path),sha256=before,attempts=attempts,package=None,commit=None)
            body = json.dumps(result,sort_keys=True,indent=2)
            token = hashlib.sha256(body.encode()).hexdigest()
            target = folder/(token+".json")
            if not target.exists() or target.read_text()!=body:
                temp = target.with_suffix(".partial")
                temp.write_text(body)
                temp.replace(target)
            cases, reports, issues = {}, {}, []
            for name, attempt in attempts.items():
                rows = attempt["rows"]
                if attempt["exit"]:
                    rows = [*rows,dict(line=0,label="process",issues=["failed-attempt"])]
                cases[name] = dict(actions=rows)
                reports[name] = dict(sha256=attempt["sha256"],source=str(path),
                                     analysis=str(target),exit=attempt["exit"])
                for row in rows:
                    for issue in row["issues"]:
                        issues.append(("development",name,issue,row["line"]))
            record(db,dict(reports=reports,cases=cases,issues=issues,package=None,commit=None))
            print("development",path.parent.name,path.name,len(attempts),"attempts",len(issues),"alerts")
        except (OSError,ValueError,KeyError,IndexError,TypeError) as exc:
            failures.append((str(path),str(exc)))
    (store/"development-retry.json").write_text(json.dumps(failures,indent=2))
    return failures


def qualified(run, directory, result, db):
    """Join the follow-up probes only after the source sequence closed."""
    from tools.forever_explore import read_probe
    from tools import forever_selection as selection
    commit = result["commit"]
    sequence = run/"sequence.json"
    after = run/"after-mac.json"
    if not sequence.is_file() or not after.is_file():
        return
    probe = run/"evidence"/commit/"34a"
    if not probe.is_dir():
        return
    end = json.loads(sequence.read_text())
    receipt = json.loads(after.read_text())
    if end.get("commit")!=commit or receipt.get("commit")!=commit or receipt.get("name")!="after-mac":
        raise ValueError("Mismatched follow-up receipt")
    expected = {f"{fps}-{host}-{mode}" for fps in (20,60,144)
                for host in ("native","baganator","baganator-cached")
                for mode in ("cold","invalidated","equipment-manager","adaptive")
                if mode!="adaptive" or (fps!=144 and host!="baganator-cached")}
    matrix = probe.parent/"37h"
    has_selection = matrix.is_dir() or any("selection=cold " in f.read_text(errors="replace")
                                           for f in probe.glob("*-equipment-manager.log") if not f.is_symlink())
    if has_selection:
        expected.update(selection.MATRIX | {"fault"})
    for_selection = selection.MATRIX | {"fault"}
    cases, reports, issues = {}, {}, []
    for name in sorted(expected):
        path = (matrix if name in for_selection else probe)/(name+".log")
        if not path.is_file() or path.is_symlink():
            continue
        sha = digest(path)
        rows = read_probe(path)
        if digest(path)!=sha:
            raise ValueError("Follow-up log changed")
        reports[name] = dict(source=str(path),sha256=sha,sequence=digest(sequence),receipt=digest(after))
        cases[name] = dict(actions=rows)
        labels = [row["label"] for row in rows]
        if name=="fault":
            reports[name]["injected"] = True
            if not selection.detected_fault(path.read_text(),rows):
                issues.append(("development",name,"missed-enumeration-fault",0))
            continue
        if name in selection.MATRIX or (has_selection and name.endswith("-equipment-manager")):
            complete = selection.complete(name,rows)
        elif name.endswith("-equipment-manager"):
            complete = [s for s in labels if s.startswith("swap=")]==[f"swap={i}" for i in range(1,5)]
            complete &= sum(s.startswith("stationary-after-swaps/") for s in labels)==1
        elif name.endswith("-adaptive"):
            complete = labels.count("badge-clock")==labels.count("captured-band")==1
        else:
            label = "equipment-invalidates-held-hover" if name.endswith("-invalidated") else "band-link-first-hover"
            selected = [r["observed"] for r in rows if r["label"]==label]
            complete = len(selected)==1 and all(selected[0].get(k) is not None for k in
                                               ("primary_comparison_ms","final_primary_visible_ms"))
        if not complete:
            issues.append(("development",name,"incomplete-follow-up",0))
        for row in rows:
            issues.extend(("development",name,kind,row["line"]) for kind in row["issues"])
    missing = sorted(expected-cases.keys())
    if missing or receipt["exit"]!=0:
        cases["after-mac"] = dict(actions=[])
        reports["after-mac"] = dict(source=str(after),sha256=digest(after),missing=missing,exit=receipt["exit"])
        issues.append(("development","after-mac","incomplete-follow-up",0))
    report = dict(commit=commit,package=result["package"],cases=cases,reports=reports,issues=issues,
                  missing=missing,source_completed=end.get("source_completed"),after_exit=receipt["exit"])
    if has_selection:
        samples = [r["observed"].get("badges") for n in selection.MATRIX if n in cases
                   for r in cases[n]["actions"] if r["label"].startswith("selection=")]
        report["selection"] = dict(observations=len(samples),positive_badge_observed=any(samples))
    body = json.dumps(report,sort_keys=True,indent=2)
    target = directory/("follow-up-"+hashlib.sha256(body.encode()).hexdigest()+".json")
    if not target.exists() or target.read_text()!=body:
        temp = target.with_suffix(".partial")
        temp.write_text(body)
        temp.replace(target)
    record(db,report)
    print(commit,"follow-up",len(expected)-len(missing),"logs",len(issues),"alerts",len(missing),"missing")
    return report
