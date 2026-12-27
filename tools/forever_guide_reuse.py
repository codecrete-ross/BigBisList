"""Prerelease Guide checkpoint transport. The caller authenticates artifact origin.

Use the ordinary producer CLI with RELEASE_QUALIFICATION=local-prerelease or
hosted-prerelease and dedicated BBL_GUIDE_IMPORT and/or BBL_GUIDE_EXPORT roots.
Only transfer the flat manifest.json and named .lua/.json pairs. Never transfer
the exact evidence tree. Each pair is independently usable after interruption.
"""
from __future__ import annotations

from hashlib import sha256
import json
import os
from pathlib import Path
import platform
import re
import sys
from tempfile import TemporaryDirectory
import time

if not __package__:
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from tools import forever_guide_index as producer

DEPENDENCIES = (*producer.INPUTS, "Config.lua", "tools/forever_guide_reuse.py",
                "tools/project.py", "tools/generate_lua.py", "tools/forever_scoring_checks.py",
                "tools/forever_guide_catalog.py", "tools/forever_guide_routes.py",
                "tools/sources.py", "tools/validate_data.py", "docs/internal/forever-api-builds.json",
                "data/canonical/forever/leveling_rules.json", "data/canonical/forever/runtime_compatibility.json",
                "data/canonical/forever/gear_effect_rules.json")
CLASS = re.compile(rb'^do\nlocal archive=\{strings=\{\},profiles=\{\}\}\n'
                   rb'BigBiSListData\.guide_index\.classes\["([A-Za-z]+)"\]=archive\n', re.M)


def encode(value):
    return (json.dumps(value, sort_keys=True, separators=(",", ":")) + "\n").encode()


def describe(data):
    return {"bytes": len(data), "sha256": sha256(data).hexdigest()}


def reference(signature, names):
    """Derive boundaries locally, never from offsets or hashes in an artifact."""
    middle = (len(names) + 1) // 2
    guard = f'if not BigBiSListData.guide_index or BigBiSListData.guide_index.generation ~= "{signature}" then return end\n'.encode()
    segments = ((producer.OUTPUT, names[:middle], b"",
                 f'BigBiSListData.guide_index.generation="{signature}"\n'.encode()),
                (producer.OUTPUT.with_name(producer.CONTINUATION), names[middle:],
                 guard, b""))
    indexes, parts = {}, {}
    for path, group, prefix, suffix in segments:
        data = path.read_bytes().replace(b"\r\n", b"\n")
        indexes[path.name] = describe(data)
        header, _, body = data.partition(b"\n")
        expected = f"-- Generated Forever Guide {signature} {sha256(body).hexdigest()}".encode()
        if header != expected or not body.startswith(prefix) or not body.endswith(suffix):
            raise ValueError(f"Invalid Guide envelope in {path.name}")
        payload = body[len(prefix):len(body) - len(suffix)]
        starts = [("catalog", 0)] if path == producer.OUTPUT else []
        starts.extend((m[1].decode(), m.start()) for m in CLASS.finditer(payload))
        if [name for name, _ in starts] != group or not starts or starts[0][1]:
            raise ValueError(f"Unexpected Guide boundaries in {path.name}")
        for (name, start), end in zip(starts, [pos for _, pos in starts[1:]] + [len(payload)]):
            parts[name] = describe(memoryview(payload)[start:end])
    return indexes, parts


def identity(inputs, indexes):
    # Deliberately exclude commit and package. The producer binds those anew.
    from tools.forever_regression import digest

    files = {name: digest(producer.ROOT / name) for name in DEPENDENCIES}
    runtime = {k: inputs[k] for k in ("lua", "python", "client", "fixtures", "model", "parts")}
    return sha256(encode({"schema": 1, "runtime": runtime, "files": files, "indexes": indexes,
                          "python": digest(Path(sys.executable)), "implementation": sys.implementation.name,
                          "platform": sys.platform, "machine": platform.machine()})).hexdigest()


def publish(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=path.parent) as temp:
        pending = Path(temp) / path.name
        pending.write_bytes(data)
        pending.replace(path)


def read(path, limit):
    if path.is_symlink() or not path.is_file() or path.stat().st_size > limit:
        raise ValueError("Invalid Guide file")
    with path.open("rb") as stream:
        return stream.read(limit + 1)


def manifest(root, key):
    if root and not root.is_symlink():
        try:
            raw = read(root / "manifest.json", 512)
            commit = json.loads(raw)["commit"]
            expected = {"commit": commit, "key": key}
            if re.fullmatch("[0-9a-f]{40}", commit) and raw == encode(expected):
                return expected
        except (ValueError, TypeError, KeyError, OSError, RecursionError):
            pass
    return None


def receipt(source, name, expected):
    return encode({**source, "name": name, **expected})


def validated(path, expected):
    data = read(path, expected["bytes"])
    if describe(data) != expected:
        raise ValueError("Guide part differs from the checked-in index")
    return data


class ReuseCheckpoint(producer.GuideRebuildCheckpoint):
    def __init__(self, root, lua, signature, names):
        from tools.forever_regression import git

        self.started = time.monotonic()
        super().__init__(root, lua, signature, names)
        # verified_package binds the archive to Git. Also reject local edits
        # to either comparison target or any source used for the reuse key.
        git("diff", "--quiet", self.inputs["commit"], "--", *DEPENDENCIES,
            producer.OUTPUT.name, producer.CONTINUATION)
        indexes, self.expected = reference(signature, names)
        key = identity(self.inputs, indexes)
        self.current = {"commit": self.inputs["commit"], "key": key}
        self.metrics = {"key": key, "resumed": [], "imported": [], "rebuilt": [],
                        "missed": [], "exported": [], "export_errors": []}
        incoming = os.getenv("BBL_GUIDE_IMPORT")
        outgoing = os.getenv("BBL_GUIDE_EXPORT")
        self.export = Path(outgoing) if outgoing else None
        source = manifest(Path(incoming), key) if incoming else None
        if self.export:
            try:
                if self.export.is_symlink():
                    raise ValueError("Invalid export root")
                publish(self.export / "manifest.json", encode(self.current))
            except (OSError, ValueError):
                self.metrics["export_errors"].append("manifest")
                self.export = None

        saved, self.completed = self.completed, {}
        for name in names:
            expected = self.expected[name]
            try:
                if name in saved and read(self.marker(name), 512) == receipt(self.current, name, expected):
                    data = validated(saved[name], expected)
                    self.completed[name] = saved[name]
                    self.record(name, data, "resumed")
                    continue
            except (OSError, ValueError):
                pass
            try:
                if not source or read(Path(incoming) / f"{name}.json", 512) != receipt(source, name, expected):
                    raise ValueError("Missing or stale Guide receipt")
                data = validated(Path(incoming) / f"{name}.lua", expected)
            except (OSError, ValueError):
                self.metrics["missed"].append(name)
                continue
            # Bind the validated snapshot, never reopen a transport path.
            with TemporaryDirectory(dir=self.directory) as temp:
                snapshot = Path(temp) / "snapshot"
                snapshot.write_bytes(data)
                super().store(name, snapshot)
            self.record(name, data, "imported")
        self.progress()
        self.report()

    def marker(self, name):
        return self.directory / f"{name}.reuse.json"

    def record(self, name, data, kind):
        proof = receipt(self.current, name, self.expected[name])
        publish(self.marker(name), proof)
        exported = None
        if self.export:
            try:
                publish(self.export / f"{name}.lua", data)
                publish(self.export / f"{name}.json", proof)
                exported = "exported"
            except OSError:
                exported = "export_errors"
        with self.lock:
            self.metrics[kind].append(name)
            if exported:
                self.metrics[exported].append(name)
            self.report()

    def report(self):
        elapsed = round(time.monotonic() - self.started, 3)
        sizes = {kind: sum(self.expected[name]["bytes"] for name in self.metrics[kind])
                 for kind in ("resumed", "imported", "rebuilt", "exported")}
        data = encode({**self.metrics, "bytes": sizes, "seconds": elapsed})
        publish(self.directory / "guide-reuse.json", data)
        print("Guide reuse", data.decode().strip(), flush=True)

    def store(self, name, raw):
        data = validated(raw, self.expected[name])
        result = super().store(name, raw)
        self.record(name, data, "rebuilt")
        return result


def main():
    if (os.getenv("RELEASE_QUALIFICATION") not in ("local-prerelease", "hosted-prerelease")
            or os.getenv("RELEASE_FLAVOR", "forever") != "forever"
            or not (os.getenv("BBL_GUIDE_IMPORT") or os.getenv("BBL_GUIDE_EXPORT"))):
        return producer.main()
    # The CLI owns this process. Leave parsing, package verification, compilation,
    # split assembly and final byte comparisons entirely with the original code.
    original = producer.GuideRebuildCheckpoint
    try:
        producer.GuideRebuildCheckpoint = ReuseCheckpoint
        return producer.main()
    finally:
        producer.GuideRebuildCheckpoint = original


if __name__ == "__main__":
    raise SystemExit(main())
