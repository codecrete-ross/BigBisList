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
