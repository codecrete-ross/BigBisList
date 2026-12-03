"""Use Blizzard's build-specific Forever API and UI source without launching the game."""

import argparse
from contextlib import contextmanager
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
from urllib.request import urlopen

from tools.forever_api_review import GENERATED, PROJECT, audit, compare, git, lookup, tree


ROOT = Path(__file__).resolve().parents[1]
REFERENCE = Path("vendor/reference/forever-ui-source")
LOCK = Path("docs/internal/forever-api-builds.json")
CACHE = Path("build/forever-api")
MIRROR = "https://github.com/Gethe/wow-ui-source.git"
FULL_SHA = re.compile(r"[0-9a-f]{40}")
VERSION = re.compile(r"\d+\.\d+\.\d+\.\d+")
PREVIEW_BRANCH = re.compile(r"(?:forever|camelot|wowf)[/_-](?:ptr\d*|xptr|test|beta|alpha)(?:[/_-][\w.-]+)*")


def write_json(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent, delete=False) as output:
        temporary = Path(output.name)
        json.dump(data, output, indent=2, sort_keys=True, ensure_ascii=False)
        output.write("\n")
    try:
        os.replace(temporary, path)
    finally:
        temporary.unlink(missing_ok=True)


def version(raw):
    value = raw.strip()
    if not VERSION.fullmatch(value):
        raise ValueError(f"Unexpected build marker {value!r}")
    return value


def newer(a, b):
    return tuple(map(int, a.split("."))) > tuple(map(int, b.split(".")))


def installed_build(raw):
    lines = raw.lstrip("\ufeff").splitlines()
    if not lines:
        raise ValueError("The Battle.net build file is empty")
    headers = [column.split("!", 1)[0] for column in lines[0].split("|")]
    rows = [dict(zip(headers, line.split("|"))) for line in lines[1:]]
    versions = {version(row.get("Version", "")) for row in rows
                if row.get("Product") == "wowf" and row.get("Active") == "1"}
    if len(versions) != 1:
        raise ValueError(f"Expected one active wowf version in .build.info, found {sorted(versions)}")
    return versions.pop()


@contextmanager
def update_lock(root):
    path = root / CACHE / "update.lock"
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("a+b") as lock:
        if os.name == "nt":
            import msvcrt
            if lock.tell() == 0:
                lock.write(b"\0")
                lock.flush()
            lock.seek(0)
            msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
        else:
            import fcntl
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        yield


def read_client(build_info, ssh_config):
    if build_info:
        return installed_build(build_info.read_text(encoding="utf-8-sig"))
    with tempfile.TemporaryDirectory() as temp:
        target = Path(temp) / "build.info"
        command = ["sftp", "-q", "-F", str(ssh_config), "-oBatchMode=yes", "-oConnectTimeout=6",
                   "-b", "-", "bbl-windows"]
        result = subprocess.run(command, input=f'get "/G:/Battle.net Games/World of Warcraft/.build.info" "{target}"\n',
                                capture_output=True, text=True, timeout=25)
        if result.returncode:
            raise ValueError("Could not read the installed wowf build over pinned SFTP: " + result.stderr.strip())
        return installed_build(target.read_text(encoding="utf-8-sig"))


def require_source(root):
    repo = root / REFERENCE
    if not (repo / ".git").exists():
        raise ValueError(f"Initialize the reference with git submodule update --init --depth 1 -- {REFERENCE}")
    return repo


def project_gitlink(root):
    entry = git(root, "ls-files", "--stage", "--", REFERENCE.as_posix()).split()
    if len(entry) != 4 or entry[0] != "160000" or entry[2] != "0":
        raise ValueError("The project has no unambiguous Git submodule pin for the Forever source")
    return entry[1]


def verify_live_checkout(root, repo, pin):
    if project_gitlink(root) != pin["commit"]:
        raise ValueError("The project gitlink and live lock differ. Stage both verified reference changes together.")
    if git(repo, "rev-parse", "HEAD").strip() != pin["commit"] or git(repo, "status", "--porcelain").strip():
        raise ValueError("Working reference differs from the live pin. Preserve local changes before hydration.")


def build_at(repo, sha):
    return version(git(repo, "show", f"{sha}:version.txt"))


def verify_source(repo, pin):
    sha = pin["commit"]
    if not FULL_SHA.fullmatch(sha) or build_at(repo, sha) != pin["build"]:
        raise ValueError(f"Build or commit mismatch for {pin}")
    if "WOW_PROJECT_ID = WOW_PROJECT_CAMELOT" not in git(repo, "show", f"{sha}:{PROJECT}"):
        raise ValueError(f"Missing Camelot project identity at {sha}")
    files = tree(repo, sha, GENERATED)
    manifest = git(repo, "show", f"{sha}:{GENERATED}Blizzard_APIDocumentationGenerated.toc")
    entries = [line.split()[0].replace("\\", "/") for line in manifest.splitlines()
               if line.strip() and not line.lstrip().startswith("#")]
    missing = [name for name in entries if GENERATED + name not in files]
    if not entries or missing:
        raise ValueError(f"Incomplete generated documentation at {sha}: {missing}")
    return len(entries)


def fetch_object(repo, remote, sha):
    if not FULL_SHA.fullmatch(sha):
        raise ValueError(f"Invalid source revision {sha}")
    if subprocess.run(["git", "-C", str(repo), "cat-file", "-e", sha + "^{commit}"],
                      capture_output=True).returncode:
        git(repo, "fetch", "--no-tags", "--depth=1", remote, sha)


def source_heads(repo, remote):
    return {ref.removeprefix("refs/heads/"): sha for line in git(repo, "ls-remote", "--heads", remote).splitlines()
            for sha, ref in [line.split()]}


def shared_beta_version(sha):
    # Blizzard previously shipped Forever public beta builds via the shared Classic beta channel.
    with urlopen(f"https://raw.githubusercontent.com/Gethe/wow-ui-source/{sha}/version.txt", timeout=15) as stream:
        return version(stream.read(128).decode())


def resolve_live(repo, remote, head, target, prior):
    if build_at(repo, head) == target:
        return head
    if prior["build"] == target:
        return prior["commit"]
    # A PC can skip several patches or receive a rollback while the mirror continues ahead.
    depth = 64
    while True:
        git(repo, "fetch", "--no-tags", f"--depth={depth}", remote, head)
        for sha in git(repo, "log", "--format=%H", head, "--", "version.txt").splitlines():
            if build_at(repo, sha) == target:
                return sha
        history = git(repo, "rev-list", "--count", head)
        if int(history) < depth:
            return None
        depth *= 2


def resolve_lane(pins, name):
    if name == "live":
        return pins["live"]["commit"]
    if name in pins["previews"]:
        return pins["previews"][name]["commit"]
    if FULL_SHA.fullmatch(name):
        return name
    raise ValueError(f"No pinned lane named {name!r}. Available: {', '.join(['live', *pins['previews']])}")


def retain(repo, sha):
    git(repo, "update-ref", f"refs/bbl/forever-api/{sha}", sha)


def snapshot_path(root, repo, sha, live):
    if sha == live and git(repo, "rev-parse", "HEAD").strip() == sha:
        path = repo
    else:
        path = root / CACHE / "sources" / sha
        if not path.exists():
            path.parent.mkdir(parents=True, exist_ok=True)
            git(repo, "worktree", "add", "--detach", str(path), sha)
    if not (path / ".git").exists() or git(path, "rev-parse", "HEAD").strip() != sha or git(path, "status", "--porcelain").strip():
        raise ValueError(f"Existing reference workspace differs from {sha}: {path}")
    return path


def sync(root, repo, pins, client, client_error, report, remote=MIRROR, beta_marker=shared_beta_version):
    heads = source_heads(repo, remote)
    main = heads["forever"]
    fetch_object(repo, remote, main)
    latest = {"branch": "forever", "build": build_at(repo, main), "commit": main}
    verify_source(repo, latest)
    report.update(installed=client, upstream=latest, holds=[client_error] if client_error else [])
    live = pins["live"]
    if client:
        matched = resolve_live(repo, remote, main, client, live)
        if matched:
            live = {"branch": "forever", "build": client, "commit": matched}
        else:
            report["holds"].append(f"Installed build {client} has no exact source in the Forever history yet")
    verify_source(repo, live)
    previews = {}
    if newer(latest["build"], live["build"]):
        previews["upstream-live"] = latest
    branches = {name: sha for name, sha in heads.items() if PREVIEW_BRANCH.fullmatch(name)}
    report["dedicated_preview_branches"] = sorted(branches)
    def hold_preview(name, reason):
        old = pins["previews"].get(name)
        if old and newer(old["build"], live["build"]):
            previews[name] = old
        report["holds"].append(f"Preview {name} could not be verified: {reason}")

    if "classic_beta" in heads:
        try:
            marker = beta_marker(heads["classic_beta"])
            report["shared_beta_build"] = marker
            if marker.split(".")[:2] == live["build"].split(".")[:2] and newer(marker, live["build"]):
                branches["classic_beta"] = heads["classic_beta"]
        except (ValueError, OSError) as exc:
            hold_preview("classic_beta", exc)
    for name, sha in sorted(branches.items()):
        try:
            fetch_object(repo, remote, sha)
            pin = {"branch": name, "build": build_at(repo, sha), "commit": sha}
            verify_source(repo, pin)
            if newer(pin["build"], live["build"]):
                previews[name] = pin
        except (ValueError, OSError) as exc:
            hold_preview(name, exc)
    new = {"live": live, "previews": previews}
    report.update(previous=pins, selected=new, diffs={})
    # Record real source diffs even when a preview disappears or is superseded.
    pairs = set()
    if live != pins["live"]:
        pairs.add((pins["live"]["commit"], live["commit"]))
    for name, preview in previews.items():
        old = pins["previews"].get(name)
        if old != preview or live != pins["live"]:
            pairs.add((live["commit"], preview["commit"]))
        if old and old != preview:
            pairs.add((old["commit"], preview["commit"]))
    for left, right in sorted(pairs):
        diff_file = CACHE / "diffs" / f"{left}..{right}.json"
        write_json(root / diff_file, compare(root, repo, left, right))
        report["diffs"][f"{left}..{right}"] = diff_file.as_posix()
    for pin in [pins["live"], *pins["previews"].values(), live, *previews.values()]:
        retain(repo, pin["commit"])
    current = git(repo, "rev-parse", "HEAD").strip()
    target = live["commit"]
    if current not in (pins["live"]["commit"], target) or git(repo, "status", "--porcelain").strip():
        raise ValueError("Reference checkout has local work. Preserve it before advancing the source pin.")
    for pin in previews.values():
        snapshot_path(root, repo, pin["commit"], target)
    if current != target:
        git(repo, "checkout", "--detach", target)
    if new != pins:
        write_json(root / LOCK, new)
    report["changed"] = new != pins


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__)
    sub = p.add_subparsers(dest="command", required=True)
    sub.add_parser("status", help="verify every pinned source file listed in the API TOC, offline")
    sub.add_parser("hydrate", help="initialize an exact reference in a fresh checkout")
    sync_parser = sub.add_parser("sync", help="check the installed client and published sources, then refresh exact pins")
    client_parser = sub.add_parser("check-client", help="check the installed build and sync only if it differs")
    for command_parser in (sync_parser, client_parser):
        command_parser.add_argument("--build-info", type=Path, help="local Battle.net .build.info from the launcher")
        command_parser.add_argument("--ssh-config", type=Path, default=ROOT / ".migration/ssh_config")
    for name in ("lookup", "path", "audit"):
        cmd = sub.add_parser(name)
        cmd.add_argument("--lane", default="live", help="live, a named preview, or an available full source SHA")
        if name == "lookup":
            cmd.add_argument("symbol")
        if name == "audit":
            cmd.add_argument("--out", type=Path)
    delta = sub.add_parser("diff")
    delta.add_argument("before")
    delta.add_argument("after")
    delta.add_argument("--out", type=Path)
    args = p.parse_args(argv)
    if args.command == "hydrate":
        if not (ROOT / REFERENCE / ".git").exists():
            git(ROOT, "submodule", "update", "--init", "--depth=1", "--", str(REFERENCE))
    repo = require_source(ROOT)
    pins = json.loads((ROOT / LOCK).read_text(encoding="utf-8"))
    if args.command in ("status", "hydrate"):
        if args.command == "hydrate" and git(repo, "rev-parse", "HEAD").strip() != pins["live"]["commit"]:
            if project_gitlink(ROOT) != pins["live"]["commit"]:
                raise ValueError("The indexed reference and live source lock disagree")
            if git(repo, "status", "--porcelain").strip():
                raise ValueError("Preserve local changes in the reference checkout before hydration")
            fetch_object(repo, MIRROR, pins["live"]["commit"])
            git(repo, "checkout", "--detach", pins["live"]["commit"])
        for name, pin in [("live", pins["live"]), *pins["previews"].items()]:
            if args.command == "hydrate":
                fetch_object(repo, MIRROR, pin["commit"])
                snapshot_path(ROOT, repo, pin["commit"], pins["live"]["commit"])
            count = verify_source(repo, pin)
            print(name, pin["build"], pin["commit"], f"{count} generated files in the API TOC")
        verify_live_checkout(ROOT, repo, pins["live"])
        if not pins["previews"]:
            print("No verified upcoming Forever source is pinned.")
    elif args.command in ("sync", "check-client"):
        report = {"checked_utc": datetime.now(timezone.utc).isoformat()}
        client = error = None
        try:
            try:
                client = read_client(args.build_info, args.ssh_config)
            except (ValueError, OSError, subprocess.SubprocessError) as exception:
                error = str(exception)
            with update_lock(ROOT):
                pins = json.loads((ROOT / LOCK).read_text(encoding="utf-8"))
                if args.command == "check-client" and (error or client == pins["live"]["build"]):
                    if not error:
                        verify_source(repo, pins["live"])
                        verify_live_checkout(ROOT, repo, pins["live"])
                    report.update(installed=client, selected=pins, holds=[error] if error else [],
                                  changed=False, upstream_requests=0)
                else:
                    sync(ROOT, repo, pins, client, error, report)
        except (ValueError, OSError, subprocess.SubprocessError, KeyError) as exception:
            report.setdefault("holds", []).append(str(exception))
        output = ROOT / CACHE / "checks" / (report["checked_utc"].replace(":", "-") + ".json")
        write_json(output, report)
        print(json.dumps(report, indent=2), "\nReceipt:", output)
        return 1 if report.get("holds") else 0
    elif args.command == "diff":
        result = compare(ROOT, repo, resolve_lane(pins, args.before), resolve_lane(pins, args.after))
        if args.out:
            write_json(args.out, result)
        else:
            print(json.dumps(result, indent=2))
    else:
        rev = resolve_lane(pins, args.lane)
        if args.command == "path":
            print(snapshot_path(ROOT, repo, rev, pins["live"]["commit"]))
        elif args.command == "lookup":
            lookup(ROOT, repo, rev, args.symbol)
        else:
            result = audit(ROOT, repo, rev)
            if args.out:
                write_json(args.out, result)
            print(f"{len(result['runtime_modules'])} authored modules, {len(result['documented'])} documented "
                  f"C_ references, {len(result['needs_other_evidence'])} require other evidence.")
            for name, sites in result["needs_other_evidence"].items():
                print(name, ", ".join(sites))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        sys.exit(str(error))
