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
    return summary
