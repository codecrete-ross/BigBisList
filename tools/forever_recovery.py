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

from tools.forever_investigate import analyze, digest, record
from tools.forever_qualify import ROOT, local_path

HOME = Path.home()/"Library/Application Support/BigBiSList"
STORE = HOME/"plan35"
SUITES = ("captures","controls","host-controls","adaptive","viewport","hosts")


def finished():
    for base, pattern in ((HOME,"*/qualification/*/local.json"),(Path("/private/tmp"),"bbl*/runs/*/local.json")):
        for receipt in sorted(base.glob(pattern)):
            if receipt.is_symlink() or receipt.stat().st_uid != os.getuid():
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


def recover(store, receipts):
    failed = []
    with closing(sqlite3.connect(store/"defects.sqlite")) as db, db:
        for receipt in receipts:
            try:
                directory = snapshot(receipt,store)
                result = analyze(directory)
                record(db,result)
                (directory/"analysis.json").write_text(json.dumps(result,indent=2))
                db.commit()
                print(result["commit"],"local exit",json.loads(receipt.read_text())["exit"],
                      "alerts",len(result["issues"]),"missing",result["gaps"])
            except (ValueError,KeyError,TypeError,OSError,IndexError) as exc:
                db.rollback()
                failed.append((str(receipt),str(exc)))
    (store/"retry.json").write_text(json.dumps(failed,indent=2))
    return failed


def main():
    import fcntl
    parser = argparse.ArgumentParser()
    parser.add_argument("--collect-only",action="store_true")
    args = parser.parse_args()
    os.umask(0o077)
    store = local_path(STORE)
    store.mkdir(parents=True,exist_ok=True)
    with (store/"recovery.lock").open("a") as lock:
        fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        failed = recover(store,finished())
        if not args.collect_only:
            from tools.forever_explore import explore
            now = dt.datetime.now(ZoneInfo("America/Los_Angeles")).date()
            lua = shutil.which("lua") or Path.home()/"Documents/Big BiS List/.migration/tools/lua-5.1.5/bin/lua"
            if subprocess.check_output(["git","status","--porcelain"],cwd=ROOT):
                raise ValueError("Exploration deferred for a clean checkout")
            lane = Path.home()/"Library/Caches/BigBiSList/qualification.lock"
            lane.parent.mkdir(parents=True,exist_ok=True)
            with lane.open("a") as handle:
                try:
                    fcntl.flock(handle,fcntl.LOCK_EX|fcntl.LOCK_NB)
                except BlockingIOError:
                    print("Deferred to qualification")
                    return 75
                if explore(store/"walks",now.toordinal(),now.weekday()==2,str(lua)):
                    return 1
    return bool(failed)


if __name__ == "__main__":
    raise SystemExit(main())
