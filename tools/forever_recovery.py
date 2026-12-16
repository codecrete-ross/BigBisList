"""Recover completed local evidence independently of discovery or delivery."""
import argparse
import datetime as dt
import hashlib
from contextlib import closing
import json
import os
import re
import shutil
import sqlite3
import subprocess
import tempfile
from pathlib import Path
from zoneinfo import ZoneInfo

from tools.forever_development import qualified
from tools.forever_ui_evidence import archive as archive_ui
from tools.forever_investigate import analyze, digest, record
from tools.forever_qualify import ROOT, local_path

HOME = Path.home()/"Library/Application Support/BigBiSList"
STORE = HOME/"plan35"
SUITES = ("captures","controls","host-controls","adaptive","viewport","hosts")


def finished():
    for base, pattern in ((HOME,"*/qualification/*/local.json"),
                          (Path("/private/tmp"),"bbl*/runs/*/local.json"),
                          (Path("/private/tmp"),"plan37-*/qualification/*/local.json")):
        for receipt in sorted(base.glob(pattern)):
            if receipt.is_symlink() or receipt.stat().st_uid != os.getuid():
                continue
            if pattern.startswith("plan37-") and not (receipt.parent/"sequence.json").is_file():
                continue
            yield receipt


def snapshot(receipt, store):
    run = json.loads(receipt.read_text())
    commit = run["commit"]
    if run.get("name") != "local" or not re.fullmatch("[a-f0-9]{40}",commit):
        raise ValueError("Unrecognized local receipt")
    root = receipt.parent/commit
    if not root.is_dir():
        root = receipt.parent/"evidence"/commit
    if not root.is_dir():
        raise ValueError("No matching evidence directory")
    package, = root.glob("archives/*/package.json")
    manifest = json.loads(package.read_text())
    if manifest["commit"] != commit or manifest["archive_sha256"] != package.parent.name:
        raise ValueError("Stale package manifest")
    reports = [root/s/"report.json" for s in SUITES if (root/s/"report.json").exists()]
    identity = hashlib.sha256((str(receipt)+digest(receipt)+digest(package)
                               +"".join(map(digest,reports))).encode()).hexdigest()
    target = store/"runs"/identity
    if target.exists():
        return target/commit
    target.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=target.parent) as temp:
        work = Path(temp)/"snapshot"/commit
        work.mkdir(parents=True)
        files = {}
        for name, expected in manifest["members"].items():
            path = package.parent/"BigBiSList"/name
            if not path.resolve().is_relative_to(package.parent.resolve()) or digest(path) != expected:
                raise ValueError("Runtime member changed")
            files[str(path.relative_to(root))] = expected
        for report in reports:
            for path in report.parent.iterdir():
                if path.suffix not in (".json",".log",".csv") or path.is_symlink() or not path.is_file():
                    continue
                rel = path.relative_to(root)
                (work/rel).parent.mkdir(exist_ok=True)
                shutil.copyfile(path,work/rel)
                files[str(rel)] = digest(work/rel)
        (work/"index.json").write_text(json.dumps(dict(source=str(root),files=files,local=run)))
        (work/"manifest.json").write_text(json.dumps(manifest))
        analyze(work)
        work.parent.rename(target)
    return target/commit


def recover(store, receipts, retry=None):
    failed = []
    with closing(sqlite3.connect(store/"defects.sqlite")) as db, db:
        for receipt in receipts:
            try:
                directory = snapshot(receipt,store)
                result = analyze(directory)
                record(db,result)
                (directory/"analysis.json").write_text(json.dumps(result,indent=2))
                db.commit()  # An invalid supplemental log must not discard the primary observations.
                qualified(receipt.parent,directory,result,db)
                db.commit()
                archive_ui(receipt.parent,directory,result,db)
                db.commit()
                print(result["commit"],"local exit",json.loads(receipt.read_text())["exit"],
                      "alerts",len(result["issues"]),"missing",result["gaps"])
            except (ValueError,KeyError,TypeError,OSError,IndexError) as exc:
                db.rollback()
                failed.append((str(receipt),str(exc)))
    (retry or store/"retry.json").write_text(json.dumps(failed,indent=2))
    return failed


def due(store, today):
    last = store/"last-weekly.txt"
    wednesday = today - dt.timedelta(days=(today.weekday()-2)%7)
    if not last.exists():
        first = store/"first-recovery.txt"
        if not first.exists():
            first.write_text(today.isoformat())
        return dt.date.fromisoformat(first.read_text()) <= wednesday
    return dt.date.fromisoformat(last.read_text()) < wednesday


def shared():
    ref = "refs/heads/codex/forever-integration"
    repo = "https://github.com/codecrete-ross/BigBisList.git"
    tip, branch = subprocess.check_output(["git","ls-remote","--exit-code",repo,ref],
                                          cwd=ROOT,text=True,timeout=60).strip().split()
    if not re.fullmatch("[0-9a-f]{40}",tip) or branch != ref:
        raise ValueError("Unknown shared source")
    if subprocess.call(["git","cat-file","-e",tip+"^{commit}"],cwd=ROOT):
        subprocess.run(["git","fetch","--no-tags","--no-write-fetch-head",repo,ref],
                       cwd=ROOT,check=True,timeout=120)
    subprocess.run(["git","cat-file","-e",tip+"^{commit}"],cwd=ROOT,check=True)
    return tip


def main():
    import fcntl
    parser = argparse.ArgumentParser()
    parser.add_argument("--collect-only",action="store_true")
    parser.add_argument("--receipt",type=Path,help="Index one finished qualification without launching walks")
    args = parser.parse_args()
    os.umask(0o077)
    store = local_path(STORE)
    store.mkdir(parents=True,exist_ok=True)
    with (store/"recovery.lock").open("a") as lock:
        if args.receipt:
            receipt = local_path(args.receipt)
            if receipt.name != "local.json" or receipt.stat().st_uid != os.getuid():
                raise ValueError("Unknown local evidence")
            fcntl.flock(lock,fcntl.LOCK_EX)
            return bool(recover(store,[receipt],retry=store/f"retry-{digest(receipt)}.json"))
        fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        failed = recover(store,finished())
        from tools.forever_development import scan
        with closing(sqlite3.connect(store/"defects.sqlite")) as db, db:
            failed.extend(scan(store, HOME/"plan34", db))
        if not args.collect_only:
            from tools.forever_explore import explore
            now = dt.datetime.now(ZoneInfo("America/Los_Angeles")).date()
            lua = shutil.which("lua") or Path.home()/"Documents/Big BiS List/.migration/tools/lua-5.1.5/bin/lua"
            if subprocess.check_output(["git","status","--porcelain"],cwd=ROOT):
                raise ValueError("Exploration deferred for a clean checkout")
            tip = shared()
            weekly = due(store,now) or (store/"weekly-pending").exists()
            if weekly:
                (store/"weekly-pending").write_text(now.isoformat())
            lane = Path.home()/"Library/Caches/BigBiSList/qualification.lock"
            lane.parent.mkdir(parents=True,exist_ok=True)
            with lane.open("a") as handle:
                try:
                    fcntl.flock(handle,fcntl.LOCK_EX|fcntl.LOCK_NB)
                except BlockingIOError:
                    print("Deferred to qualification")
                    return 75
                if explore(store/"walks",now.toordinal(),weekly,str(lua),tip,private=True):
                    return 1
            if shared() != tip:
                print("Integration advanced during the replay. Retaining the original evidence.")
                return 75
            if weekly:
                (store/"last-weekly.txt").write_text(now.isoformat())
                (store/"weekly-pending").unlink(missing_ok=True)
    return bool(failed)


if __name__ == "__main__":
    raise SystemExit(main())
