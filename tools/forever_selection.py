"""Independent reader for the pinned pre-swap PaperDoll controls."""
import re
from tools.forever_investigate import metrics

UPDATES = dict(cold=38, warm=38, switch=38, ignored=43, double=43, equip=0,
               combat=43, disabled=43, restored=43)
HOSTS = ("native","baganator","baganator-cached")
MATRIX = {f"{fps}-{host}-{window}" for fps in (20,60,144) for host in HOSTS
          for window in ("open","closed")}


def selection(line):
    label = line.split()[0].split("=",1)[1]
    info = metrics(line)
    issues = []
    if line.startswith("recovery="):
        if info.get("scans")!=0 or info.get("scores")!=0:
            issues.append("recovery-work")
        return info, issues
    host = re.search(r" host=(\S+) ",line)
    info["host"] = host[1] if host else None
    required = "fps updates requests ids links sync_ms drain_ms deferred_ids deferred_links schedules scores scans badges"
    if (label not in UPDATES or info["host"] not in HOSTS or
            any(info.get(k) is None or (not k.endswith("_ms") and not info[k].is_integer())
                for k in required.split())):
        return info, ["incomplete-selection"]
    count = UPDATES[label]
    if info["updates"]!=count or info["requests"]!=int(label in ("double","equip")):
        issues.append("native-activation")
    if max(info["ids"],info["links"])>(0 if label=="disabled" else count):
        issues.append("slot-enumeration")
    if info["scores"] or info["scans"] or info["schedules"]:
        issues.append("selection-work")
    if label!="cold" and (info["deferred_ids"] or info["deferred_links"]):
        issues.append("selection-deferred-reads")
    if info["sync_ms"]>10:
        issues.append("slow-selection")
    return info, issues


def complete(name, rows):
    fps, host = name.split("-",1)
    host = host.rsplit("-",1)[0] if name in MATRIX else host.removesuffix("-equipment-manager")
    expected = [f"selection={label}" for label in UPDATES]
    expected += ["recovery=failed","recovery=interrupted",f"stationary-after-selection/{fps}fps"]
    expected += [f"swap={n}" for n in range(1,5)] + [f"stationary-after-swaps/{fps}fps"]
    actual = [row["label"] for row in rows if row["label"].startswith(
        ("selection=","recovery=","stationary-after-","swap="))]
    return actual==expected and all(row["observed"].get("host")==host and
        row["observed"].get("fps")==int(fps) for row in rows if row["label"].startswith("selection="))


def detected_fault(text, rows):
    return ("Equipment enumeration during cold" in text and
            any(r["label"]=="selection=cold" and "slot-enumeration" in r["issues"] for r in rows))
