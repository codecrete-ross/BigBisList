"""Read immutable Actions artifacts. No credentials or local replay fixtures are exported."""
from __future__ import annotations

import argparse
from contextlib import contextmanager
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import subprocess
from tempfile import TemporaryDirectory
from zipfile import ZipFile, BadZipFile

from tools.forever_ci import BUILD, EVIDENCE, partitions, require
from tools.forever_regression import digest, git

REPO = "codecrete-ross/BigBisList"
WORKFLOW = ".github/workflows/release-check.yml"
RESTORE = {
    "guide": {"guide-reproducibility"},
    "timing": {"timing"},
    "controls": {"controls", "saved-guide-phase-fixture"},
    "code": {"code", "saved-guide-phase-fixture"},
    "transitions": {"transitions"},
}


def api(url):
    return json.loads(subprocess.check_output(["gh", "api", f"repos/{REPO}/{url}"], timeout=60))


def available(run):
    items = api(f"actions/runs/{run}/artifacts?per_page=100")["artifacts"]
    return {item["name"]: item for item in items if not item["expired"]}


@contextmanager
def archive(item, run, commit):
    source = item["workflow_run"]
    require((source["id"], source["head_sha"]) == (int(run), commit), "Artifact origin differs")
    require(re.fullmatch(r"sha256:[\da-f]{64}", item.get("digest") or ""), "No artifact digest")
    with TemporaryDirectory(dir=BUILD) as temp:
        path = Path(temp) / "download.zip"
        with path.open("wb") as output:
            subprocess.run(["gh", "api", f"repos/{REPO}/actions/artifacts/{int(item['id'])}/zip"],
                           stdout=output, check=True, timeout=600)
        require("sha256:" + digest(path) == item["digest"], "Corrupt artifact")
        with ZipFile(path) as payload:
            yield payload


def unpack(payload, commit, target, scopes=None):
    seen = set()
    for info in payload.infolist():
        if info.is_dir():
            continue
        parts = PurePosixPath(info.filename).parts
        require(len(parts) >= 2 and parts[0] == commit and ".." not in parts
                and "\\" not in info.filename and ":" not in info.filename, "Unexpected artifact path")
        if scopes is not None and parts[1] not in scopes:
            continue
        name = target.joinpath(*parts[1:])
        require(name not in seen, "Duplicate artifact path")
        seen.add(name)
        name.parent.mkdir(parents=True, exist_ok=True)
        with payload.open(info) as src, name.open("xb") as dest:
            shutil.copyfileobj(src, dest)


def trusted_source(run, current):
    return (run["id"] != int(current) and run["event"] == "workflow_dispatch"
            and run["status"] == "completed" and run["path"] == WORKFLOW
            and run["head_repository"]["full_name"] == run["repository"]["full_name"] == REPO
            and run["actor"]["login"] == run["triggering_actor"]["login"] == REPO.split("/")[0]
            and run["head_branch"].startswith("codex/forever-")
            and re.fullmatch("[0-9a-f]{40}", run["head_sha"]) is not None)


def guide_import(current, target):
    """Only copy the flat producer export of a checked owner dispatch. Never execute it."""
    runs = api("actions/workflows/release-check.yml/runs?event=workflow_dispatch&status=completed&per_page=25")
    for run in runs["workflow_runs"]:
        if not trusted_source(run, current):
            continue
        commit, run_id = run["head_sha"], run["id"]
        if subprocess.run(["git", "cat-file", "-e", f"{commit}^{{commit}}"], stderr=subprocess.DEVNULL).returncode:
            continue
        if git("diff", "--name-only", commit, "HEAD", "--", WORKFLOW, ".github/actions",
               "tools/forever_ci.py", "tools/forever_ci_artifacts.py", "tools/forever_guide_reuse.py",
               "scripts/forever-jobs.json", "scripts/check-release.ps1"):
            continue
        inventory = available(run_id)
        item = (inventory.get(f"forever-part-{run['run_attempt']}-guide")
                or inventory.get(f"forever-regression-{run['run_attempt']}"))
        if not item:
            continue
        with archive(item, run_id, commit) as payload:
            prefix = f"{commit}/guide-export/"
            proof_name = f"{commit}/partitions/guide.json"
            if proof_name not in payload.namelist() or prefix + "manifest.json" not in payload.namelist():
                continue  # A serial or public run has no transferable Guide export.
            proof = json.loads(payload.read(proof_name))
            source = proof["identity"]
            require(source["commit"] == commit and source["GITHUB_RUN_ID"] == str(run_id)
                    and source["GITHUB_RUN_ATTEMPT"] == str(run["run_attempt"])
                    and source["GITHUB_REPOSITORY"] == REPO and proof["worker"] == "guide",
                    "Guide producer identity mismatch")
            if source["RELEASE_QUALIFICATION"] != "local-prerelease" or proof["stages"][0]["State"] != "passed":
                continue
            require(json.loads(payload.read(prefix + "manifest.json"))["commit"] == commit, "Wrong Guide source")
            with TemporaryDirectory(dir=BUILD) as root:
                incoming = Path(root) / "parts"
                for info in payload.infolist():
                    if not info.filename.startswith(prefix):
                        continue
                    short = info.filename.removeprefix(prefix)
                    require(re.fullmatch(r"[a-zA-Z]{1,24}\.(lua|json)", short) and info.file_size < 64 * 1024**2,
                            "Unexpected Guide transport member")
                    incoming.mkdir(exist_ok=True)
                    with payload.open(info) as src, (incoming / short).open("xb") as dest:
                        shutil.copyfileobj(src, dest)
                incoming.replace(target)
            print(f"Guide source {run_id} at {commit}, artifact {item['id']} {item['digest']}")
            return
    print("No eligible completed Guide export. Rebuild from source.")


def restore(run, attempt, commit, worker):
    if attempt <= 1 or worker not in RESTORE:
        return
    items = available(run)
    for previous in range(attempt - 1, 0, -1):
        item = items.get(f"forever-part-{previous}-{worker}") or items.get(f"forever-regression-{previous}")
        if not item:
            continue
        with archive(item, run, commit) as payload:
            unpack(payload, commit, EVIDENCE / commit, RESTORE[worker])
        print(f"Recheck {worker} checkpoints from attempt {previous}")
        return


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("restore", "collect"))
    args = parser.parse_args()
    require(os.environ["GITHUB_REPOSITORY"] == REPO, "Unexpected repository")
    run = int(os.environ["GITHUB_RUN_ID"])
    attempt = int(os.environ["GITHUB_RUN_ATTEMPT"])
    commit = os.environ["BBL_CHECKOUT_SHA"]
    require(git("rev-parse", "HEAD").decode().strip() == commit, "Checkout mismatch")
    BUILD.mkdir(exist_ok=True)
    if args.action == "collect":
        items = available(run)
        for worker in partitions(os.environ["RELEASE_QUALIFICATION"]):
            name = f"forever-part-{attempt}-{worker}"
            artifact_commit = items[name]["workflow_run"]["head_sha"]
            require(artifact_commit in (commit, os.environ["GITHUB_SHA"]), "Unexpected workflow commit")
            with archive(items[name], run, artifact_commit) as payload:
                unpack(payload, commit, BUILD / "worker-results" / name / commit)
        return
    worker = os.environ["BBL_WORKER"]
    try:
        restore(run, attempt, commit, worker)
        if (worker == "guide" and os.environ["RELEASE_QUALIFICATION"] == "local-prerelease"
                and os.environ["GITHUB_EVENT_NAME"] == "workflow_dispatch"):
            guide_import(run, BUILD / "guide-import")
    except (ValueError, KeyError, TypeError, OSError, BadZipFile, subprocess.SubprocessError) as error:
        print(f"Optional checkpoint import unavailable ({type(error).__name__}). Rebuild unchecked inputs.")


if __name__ == "__main__":
    main()
