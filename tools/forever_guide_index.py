"""Build the packed reference ranks embedded in the Forever addon."""

from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor
from hashlib import sha256
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
from threading import Lock

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from tools.forever_scoring_checks import find_lua51
from tools.project import ROOT, dataset_json, lua_string

OUTPUT = ROOT / "GuideDataForever.lua"
CONTINUATION = "GuideRanksForever.lua"
COMPILER = ROOT / "tools/build_forever_guide.lua"
INPUTS = ("DataForever.lua", "ForeverScoring.lua", "ForeverGearRating.lua", "DataIndex.lua",
          "tools/build_forever_guide.lua", "tools/forever_guide_index.py")
BLOCK = 420
CHUNK = 32768
ROW = re.compile(rb'a\[(\d+)\]="(.*)"\r?\n$')


def number(value: int, width: int) -> bytes:
    return bytes(48 + ((value >> (6 * shift)) & 63) for shift in reversed(range(width)))


def contents_digest() -> str:
    digest = sha256()
    for name in INPUTS:
        digest.update(name.encode())
        digest.update((ROOT / name).read_bytes().replace(b"\r\n", b"\n"))
    return digest.hexdigest()


def compress(data: bytes) -> bytes:
    """Encode short repeated strings using a bounded back reference."""
    latest = {}
    position = 0
    size = len(data)
    output = bytearray()
    while position + 4 <= size:
        key = data[position:position + 4]
        previous = latest.get(key)
        latest[key] = position
        if previous is None:
            output.append(data[position])
            position += 1
            continue
        length = 4
        distance = position - previous
        while length < 67 and position + length < size and data[position + length] == data[previous + length]:
            length += 1
        if length <= 4:
            output.append(data[position])
            position += 1
            continue
        output.extend(b"~" + number(distance, 2) + number(length - 4, 1))
        for index in range(position + 1, position + length):
            latest[data[index:index + 4]] = index
        position += length
    output.extend(data[position:])
    return bytes(output)


def chunk_literal(chunk: bytes) -> bytes:
    """Avoid Lua escape processing for large printable ASCII chunks."""
    value = chunk.decode("ascii")
    # Long strings normalize newlines. Check for a closing delimiter
    # both inside the data and overlapping the appended terminator.
    if len(chunk) >= 8192 and value.isprintable() and b"]==]" not in chunk + b"]==":
        return b"[==[" + chunk + b"]==]"
    return lua_string(value).encode()


def write_array(out, name: str, values: list[bytes]) -> None:
    payload = b"".join(values)
    starts, position = [number(0, 5)], 0
    for value in values:
        position += len(value)
        starts.append(number(position, 5))
    out.write(f"archive.{name}={{\n".encode())
    for index in range(0, len(payload), CHUNK):
        out.write(chunk_literal(payload[index:index + CHUNK]) + b",\n")
    out.write(b"}\n")
    # The offsets themselves can be addressed directly as one string.
    out.write(f"archive.{name}Offsets=".encode() + lua_string(b"".join(starts).decode("ascii")).encode() + b"\n")


def pack_archive(part: Path, packed: Path) -> None:
    values, blocks, indices, lines = [], [], {}, []
    with part.open("rb") as incoming:
        for line in incoming:
            match = ROW.fullmatch(line)
            if not match:
                if not line.startswith((b"(function(a)", b"end)(archive.strings)", b"end\n")):
                    lines.append(line)
                continue
            assert int(match[1]) == len(values) + 1
            value = match[2].replace(b"\\\\", b"\\")
            if len(value) > BLOCK:
                refs = [b"~", number(len(value), 4)]
                for offset in range(0, len(value), BLOCK):
                    block = value[offset:offset + BLOCK]
                    index = indices.get(block)
                    if index is None:
                        blocks.append(compress(block))
                        index = len(blocks)
                        indices[block] = index
                    refs.append(number(index, 4))
                value = b"".join(refs)
            values.append(value)
    with packed.open("wb") as out:
        out.writelines(lines)
        write_array(out, "strings", values)
        write_array(out, "blocks", blocks)
        out.write(b"end\n")


class GuideRebuildCheckpoint:
    def __init__(self, root: Path, lua: str, signature: str, names: list[str]):
        from tools.forever_regression import digest, git, verified_package
        from tools.project import load_json

        commit = git("rev-parse", "HEAD").decode().strip()
        supplied = os.getenv("BBL_FOREVER_REGRESSION_ARCHIVE")
        evidence = root / commit
        evidence.mkdir(parents=True, exist_ok=True)
        _, package = verified_package(evidence, commit, Path(supplied) if supplied else None)
        client = load_json(ROOT / "docs/internal/forever-api-builds.json")["live"]
        executable = Path(shutil.which(lua) or lua).resolve()
        runtime = {path.name: digest(path) for path in (executable, *sorted(executable.parent.glob("lua*.dll")))}
        self.inputs = {"commit": commit, "archive_sha256": package["archive_sha256"], "model": signature,
                       "client": client, "fixtures": {"Config.lua": digest(ROOT / "Config.lua"),
                           "leveling_rules": digest(ROOT / "data/canonical/forever/leveling_rules.json")},
                       "lua": runtime, "python": list(sys.version_info[:3]), "parts": names}
        key = sha256(json.dumps(self.inputs, sort_keys=True).encode()).hexdigest()
        self.directory = evidence / "guide-reproducibility" / key
        self.directory.mkdir(parents=True, exist_ok=True)
        self.lock = Lock()
        self.completed = {name: path for name in names if (path := self.read(name))}
        self.progress()

    def read(self, name: str) -> Path | None:
        from tools.forever_regression import digest
        from tools.project import load_json

        part = self.directory / f"{name}.lua"
        try:
            receipt = load_json(self.directory / f"{name}.json")
            if receipt == {"bytes": part.stat().st_size, "sha256": digest(part)}:
                return part
        except (OSError, ValueError, TypeError):
            pass
        return None

    def progress(self) -> None:
        from tools.forever_regression import dump

        dump(self.directory / "progress.json", {**self.inputs, "completed": sorted(self.completed),
             "outstanding": [name for name in self.inputs["parts"] if name not in self.completed]})

    def store(self, name: str, raw: Path) -> Path:
        from tools.forever_regression import digest, dump

        destination = self.directory / f"{name}.lua"
        with TemporaryDirectory(prefix="part-", dir=self.directory) as directory:
            pending = Path(directory) / destination.name
            shutil.copyfile(raw, pending)
            receipt = {"bytes": pending.stat().st_size, "sha256": digest(pending)}
            pending.replace(destination)
        dump(self.directory / f"{name}.json", receipt)
        with self.lock:
            self.completed[name] = destination
            self.progress()
        return destination


def compile_index(lua: str, *, output: Path = OUTPUT, checkpoint_root: Path | None = None) -> None:
    signature = contents_digest()
    names = ["catalog", *sorted({key.split("/")[0] for key in dataset_json("forever", "leveling_rules")["spec_policies"]})]
    checkpoint = GuideRebuildCheckpoint(checkpoint_root, lua, signature, names) if checkpoint_root else None
    build = ROOT / "build"
    build.mkdir(exist_ok=True)
    with TemporaryDirectory(prefix="forever-guide-", dir=build) as staging:
        staging = Path(staging)
        def compile_part(name: str) -> Path:
            saved = checkpoint and checkpoint.completed.get(name)
            if saved:
                print(f"{name} Guide index: resumed a verified part", flush=True)
                return saved
            raw = staging / (name + ".lua")
            process = subprocess.run([lua, str(COMPILER), name, str(raw), str(ROOT / "DataForever.lua")],
                                     cwd=ROOT, capture_output=True, check=False)
            if process.returncode:
                raise RuntimeError(process.stderr.decode("utf-8", "replace"))
            if name == "catalog":
                result = raw
            else:
                result = staging / (name + ".packed.lua")
                pack_archive(raw, result)
            print(f"{name} Guide index: {result.stat().st_size:,} bytes", flush=True)
            return checkpoint.store(name, result) if checkpoint else result

        workers = int(os.environ.get("BBL_GUIDE_WORKERS", "6"))
        if not 1 <= workers <= 6:
            raise ValueError("BBL_GUIDE_WORKERS must be between 1 and 6")
        with ThreadPoolExecutor(max_workers=min(workers, os.cpu_count() or 1)) as executor:
            parts = list(executor.map(compile_part, names))

        if contents_digest() != signature:
            raise ValueError("Forever Guide inputs changed during generation. Rebuild the index with the current inputs.")
        # Split at class boundaries so both text payloads stay below Git's hosting limit.
        middle = (len(parts) + 1) // 2
        # A conditional around an entire class pack exceeds Lua 5.1's
        # relative jump range as the catalog grows. Only jump over a return.
        guard = f'if not BigBiSListData.guide_index or BigBiSListData.guide_index.generation ~= "{signature}" then return end\n'.encode()
        segments = ((output, parts[:middle], b"", f'BigBiSListData.guide_index.generation="{signature}"\n'.encode()),
                    (output.with_name(CONTINUATION), parts[middle:],
                     guard, b""))
        for path, files, prefix, suffix in segments:
            body = prefix + b"".join(part.read_bytes() for part in files) + suffix
            (staging / path.name).write_bytes(f"-- Generated Forever Guide {signature} {sha256(body).hexdigest()}\n".encode() + body)
            check_lua_chunk(lua, staging / path.name)
        for path, *_ in reversed(segments):
            (staging / path.name).replace(path)


def check_lua_chunk(lua: str, path: Path) -> None:
    """Compile the actual member without executing addon code."""
    result = subprocess.run([lua, "-e", 'assert(loadfile(os.getenv("BBL_GUIDE_CHUNK")))'],
                            env={**os.environ, "BBL_GUIDE_CHUNK": str(path.resolve())},
                            capture_output=True, check=False)
    if result.returncode:
        raise ValueError(f"{path.name} cannot load in Lua 5.1: {result.stderr.decode('utf-8', 'replace')}")


def check_part(path: Path, signature: str) -> bool:
    if not path.is_file():
        return False
    with path.open("rb") as bundle:
        fields = bundle.readline().strip().split()
        if (len(fields) != 6 or fields[:4] != [b"--", b"Generated", b"Forever", b"Guide"]
                or fields[4].decode() != signature):
            return False
        digest = sha256()
        for line in bundle:
            digest.update(line[:-2] + b"\n" if line.endswith(b"\r\n") else line)
        return digest.hexdigest() == fields[5].decode()


def check_index() -> bool:
    signature = contents_digest()
    paths = (OUTPUT, OUTPUT.with_name(CONTINUATION))
    if not all(check_part(path, signature) for path in paths):
        return False
    # Keep digest-only verification available in environments without Lua.
    if lua := find_lua51(None):
        for path in paths:
            check_lua_chunk(lua, path)
    return True


def verify_index(lua: str, checkpoint_root: Path | None = None) -> bool:
    """Rebuild from the trusted compiler before accepting a data-only patch."""
    if not check_index():
        return False
    (ROOT / "build").mkdir(exist_ok=True)
    with TemporaryDirectory(prefix="forever-guide-verify-", dir=ROOT / "build") as directory:
        rebuilt = Path(directory) / OUTPUT.name
        if checkpoint_root:
            compile_index(lua, output=rebuilt, checkpoint_root=checkpoint_root)
        else:
            compile_index(lua, output=rebuilt)
        for path in (OUTPUT, OUTPUT.with_name(CONTINUATION)):
            with path.open("rb") as published, rebuilt.with_name(path.name).open("rb") as fresh:
                if any(published.readline().replace(b"\r\n", b"\n") != line for line in fresh) or published.read(1):
                    return False
        return True


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    checks = parser.add_mutually_exclusive_group()
    checks.add_argument("--check", action="store_true")
    checks.add_argument("--verify", action="store_true", help="Rebuild and compare the shipped Guide index.")
    parser.add_argument("--lua")
    parser.add_argument("--checkpoint", type=Path, help="Retain verified Guide parts for this release rebuild.")
    args = parser.parse_args()
    if args.checkpoint and not args.verify:
        parser.error("--checkpoint requires --verify on an exact packaged commit")
    if args.check:
        current = check_index()
        print(f"{OUTPUT.name} is {'up to date' if current else 'stale. Run tools/forever_guide_index.py'}.")
        return 0 if current else 1
    lua = find_lua51(args.lua)
    if not lua:
        parser.error("A working Lua 5.1 executable is required")
    if args.verify:
        valid = verify_index(lua, args.checkpoint)
        print(f"{OUTPUT.name} {'matches' if valid else 'differs from'} the rebuilt Guide index.")
        return 0 if valid else 1
    compile_index(lua)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
