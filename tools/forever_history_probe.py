"""Private comparison-history checks. Only read our own hashed synthetic outputs."""
import json
import os
from pathlib import Path

from tools.forever_regression import ROOT, digest, run_once

COUNTS = (150310, 300620)


def readings(text, mode):
    values = {}
    for line in text.splitlines():
        fields = line.split("\t")
        if len(fields)==2 and fields[0] in {"parse_ms","first_draw_ms","peak_dispatch_ms","peak_request_ms",
                                          "memory_kib","logout_ms","write_ms","scores","bytes","idle_dispatches"}:
            values[fields[0]] = float(fields[1])
    if mode in ("reload","relog") and (values.get("scores") != 0 or values.get("idle_dispatches") != 0):
        raise ValueError("Missing or repeated scores or idle dispatches on restored history")
    if mode=="seed" and not values.get("bytes"):
        raise ValueError("Missing serialized history")
    return values


def history(folder, runtime, lua, base, counts=COUNTS):
    driver = ROOT/"tests/replay_forever_storage.lua"
    if os.getenv("GITHUB_ACTIONS"):
        raise ValueError("The large history fixture runs privately")
    summary = {}
    verified_path = folder/"storage-verified.json"
    if verified_path.exists():
        # The previous summary remains historical while this attempt is in progress.
        prior = digest(verified_path)
        verified_path.replace(folder/f"storage-verified-{prior}.json")
    for count in counts:
        path = folder/f"populated-{count}.synthetic"
        summary[count] = {}
        for mode in ("seed","reload","relog"):
            key = dict(base, history=digest(driver), mode=mode, count=count,
                       serialized=None if mode=="seed" else digest(path))
            outcome, log = run_once(folder,f"history-{count}-{mode}",
                                    [lua,driver,runtime,mode,path,str(count)],key,
                                    files=(path,) if mode=="seed" else (),
                                    extra_env={"BBL_REPLAY_BUILD":"71427"},timeout=900)
            if outcome["exit"]:
                raise ValueError(f"History {count}/{mode} failed. See {log}")
            values = readings(log.read_text(),mode)
            summary[count][mode] = dict(measurements=values,
                investigate=[k for k in ("peak_dispatch_ms","peak_request_ms") if values.get(k,0)>10],
                log=digest(log))
            (folder/"storage.json").write_text(json.dumps(summary,indent=2))
    verified = audit(folder,base["commit"],base["package"],counts)
    temp = verified_path.with_suffix(".partial")
    temp.write_text(json.dumps(verified,indent=2))
    temp.replace(verified_path)
    return summary


def audit(folder, commit, package, counts=COUNTS):
    """Recheck both populated workloads without executing saved data."""
    summary = {}
    shared = None
    for count in counts:
        path = folder/f"populated-{count}.synthetic"
        saved = digest(path)
        modes = {}
        for mode in ("seed","reload","relog"):
            name = f"history-{count}-{mode}"
            receipt = json.loads((folder/(name+".json")).read_text())
            log = folder/(name+".log")
            key = dict(receipt["inputs"])
            if (receipt["exit"]!=0 or digest(log)!=receipt["output"]
                    or key.pop("mode")!=mode or key.pop("count")!=count
                    or key.pop("serialized")!=(None if mode=="seed" else saved)
                    or key["commit"]!=commit or key["package"]!=package
                    or (mode=="seed" and receipt["files"].get(path.name)!=saved)):
                raise ValueError("Stale history receipt "+name)
            if shared is None:
                shared = key
            if shared!=key:
                raise ValueError("History inputs changed between runs")
            values = readings(log.read_text(),mode)
            required = {"memory_kib","parse_ms","peak_request_ms","peak_dispatch_ms","scores","idle_dispatches"}
            required |= {"write_ms","logout_ms","bytes"} if mode=="seed" else {"first_draw_ms"}
            if not required.issubset(values) or values["idle_dispatches"]!=0:
                raise ValueError("Incomplete history or recurring work "+name)
            if mode=="seed":
                expected = count-count*47738//150310-count*14361//150310
                if values["scores"]!=expected or values["bytes"]!=path.stat().st_size:
                    raise ValueError("Unequal populated workload "+name)
            modes[mode] = dict(measurements=values,log=receipt["output"],
                               investigate=[k for k in ("peak_dispatch_ms","peak_request_ms") if values[k]>10])
        summary[count] = dict(serialized=saved,modes=modes)
    return dict(inputs=shared,workloads=summary)
