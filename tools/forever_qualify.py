"""Coordinate a frozen Forever prerelease. The private delivery verifier owns installation."""
from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
REPO = "codecrete-ross/BigBisList"
HOOKS = ("stage", "local", "after-mac", "hosted", "rehearse")


def check(condition, reason):
    if not condition:
        raise ValueError(reason)


def local_path(path):
    path = path.expanduser().resolve()
    for location in ("Documents", "Desktop", "Library/Mobile Documents", "Library/CloudStorage"):
        check(not path.is_relative_to(Path.home() / location), f"Use an unsynced working directory for {path}")
    return path


def resident(path):
    check(path.is_file() and not getattr(path.stat(), "st_flags", 0) & getattr(stat, "SF_DATALESS", 0x40000000),
          f"Missing or offloaded qualification input {path}")


def check_inputs():
    # The pinned UI submodule has its own build verification and may be
    # provided externally. A gitlink is not a resident file in this checkout.
    for row in output("git", "ls-files", "--stage", "-z").split("\0"):
        if row and not row.startswith("160000 "):
            resident(ROOT / row.split("\t", 1)[1])


def output(*args):
    return subprocess.check_output(args, cwd=ROOT, text=True, timeout=90).strip()


def frozen(commit):
    check(re.fullmatch("[0-9a-f]{40}", commit) and output("git", "rev-parse", "HEAD") == commit,
          "Expected a full commit matching the candidate")
    check(not output("git", "status", "--porcelain"), "The candidate must be clean")


def public_branch(commit):
    branch = output("git", "branch", "--show-current")
    check(branch.startswith("codex/forever-"), "Expected a Forever development branch")
    check(output("gh", "api", f"repos/{REPO}", "--jq", ".visibility") == "public",
          "No automatic qualification on a private repository")
    ref = f"refs/heads/{branch}"
    check(output("git", "ls-remote", "--refs", f"https://github.com/{REPO}.git", ref)
          == f"{commit}\t{ref}", "Remote branch differs from frozen candidate")


@contextmanager
def mac_lane():
    """One timing owner per Mac user, shared by every worktree."""
    import fcntl
    lock = Path.home() / "Library/Caches/BigBiSList/qualification.lock"
    lock.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with lock.open("a") as handle:
        fcntl.flock(handle.fileno(), fcntl.LOCK_EX)
        yield


def schedule(invoke, serial=False):
    # Do not dispatch an unbuildable candidate. Only the Mac sequence runs local
    # timing. Failing a peer never destroys another machine's usable checkpoints.
    if invoke("stage"):
        return False

    def mac():
        return invoke("local") or invoke("after-mac")

    work = [mac, lambda: invoke("hosted"), lambda: invoke("rehearse")]
    with ThreadPoolExecutor(max_workers=1 if serial else len(work)) as pool:
        errors = list(pool.map(lambda fn: fn(), work))
    return not any(errors)


def current_parent(base):
    check(re.fullmatch("[0-9a-f]{40}", base) and output("git", "rev-parse", "HEAD^") == base,
          "Expected the collection candidate's exact parent")
    ref = "refs/heads/codex/forever-integration"
    return output("git", "ls-remote", "--exit-code", f"https://github.com/{REPO}.git", ref) == f"{base}\t{ref}"


def investigate(out):
    """Start private analysis after releasing timing. Never change the gate decision."""
    receipt = out/"local.json"
    if not receipt.is_file():
        return
    try:
        with (out/"investigation.log").open("ab") as log:
            subprocess.Popen([sys.executable,"-B","-m","tools.forever_recovery","--receipt",str(receipt)],
                             cwd=ROOT,stdin=subprocess.DEVNULL,stdout=log,stderr=subprocess.STDOUT,
                             start_new_session=True)
    except OSError as error:
        print(f"Investigation deferred to daily recovery: {error}",flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--commit", required=True)
    parser.add_argument("--integration-base", help="Recheck the collection parent after waiting for the Mac")
    parser.add_argument("--hooks", type=Path, required=True, help="Private, reviewed delivery adapters")
    parser.add_argument("--scratch", type=Path, required=True)
    parser.add_argument("--serial", action="store_true", help="Also request the serial hosted workflow")
    parser.add_argument("--guide-workers", type=int, choices=(1, 2, 4), default=4)
    parser.add_argument("--guide-import", type=Path, help="Trusted local producer export")
    parser.add_argument("--legacy-guide", action="store_true", help="Resume a pre-27d exact Mac checkpoint")
    args = parser.parse_args()
    os.umask(0o077)
    local_path(ROOT)
    hooks, scratch = local_path(args.hooks), local_path(args.scratch)
    check(not scratch.is_relative_to(ROOT) and not hooks.is_relative_to(ROOT),
          "Keep private inputs and outputs outside the checkout")
    check(not (args.legacy_guide and args.guide_import), "Legacy checkpoints cannot be imported")
    for name in HOOKS:
        resident(hooks / (name + ".sh"))
    frozen(args.commit)
    public_branch(args.commit)
    scratch.mkdir(parents=True, exist_ok=True)
    out = Path(tempfile.mkdtemp(prefix=args.commit[:8] + "-", dir=scratch))
    started = time.monotonic()
    print(f"Private qualification evidence in {out}", flush=True)

    def invoke(name):
        frozen(args.commit)
        env = dict(os.environ, BBL_CHECKOUT=str(ROOT), BBL_QUALIFICATION_RUN=str(out),
                   BBL_CI_EXECUTION="serial" if args.serial else "parallel",
                   BBL_GUIDE_WORKERS=str(args.guide_workers), GH_PROMPT_DISABLED="1")
        for key in ("BBL_GUIDE_IMPORT", "BBL_GUIDE_EXPORT"):
            env.pop(key, None)
        if name == "local" and not args.legacy_guide:
            env["BBL_GUIDE_EXPORT"] = str(out / "guide-export")
            if args.guide_import:
                env["BBL_GUIDE_IMPORT"] = str(local_path(args.guide_import))
        if name == "hosted":
            public_branch(args.commit)
        start = time.monotonic()
        with (out / (name + ".log")).open("xb") as log:
            result = subprocess.run(["bash", str(hooks / (name + ".sh")), args.commit], env=env,
                                    cwd=ROOT, stdout=log, stderr=subprocess.STDOUT)
        receipt = {"name": name, "exit": result.returncode, "start": round(start - started, 3),
                   "seconds": round(time.monotonic() - start, 3), "commit": args.commit}
        (out / (name + ".json")).write_text(json.dumps(receipt) + "\n")
        print(json.dumps(receipt), flush=True)
        return result.returncode

    with mac_lane():
        frozen(args.commit)
        if args.integration_base and not current_parent(args.integration_base):
            print("Integration advanced while queued. Regenerate before dispatch.", flush=True)
            return 75
        check_inputs()
        success = schedule(invoke, args.serial)
        frozen(args.commit)
    report = {"commit": args.commit, "mode": "serial" if args.serial else "parallel",
              "completed": success, "seconds": round(time.monotonic() - started, 3),
              "guide_workers": args.guide_workers, "legacy_guide": args.legacy_guide}
    (out / "sequence.json").write_text(json.dumps(report) + "\n")
    investigate(out)
    return 0 if success else 1


if __name__ == "__main__":
    raise SystemExit(main())
