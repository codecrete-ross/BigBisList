"""Isolated Guide pairs. The jump-limit regression also runs in Lua 5.1."""
from contextlib import redirect_stdout
from hashlib import sha256
from io import StringIO
import json
import os
from pathlib import Path
import sys
from tempfile import TemporaryDirectory
from types import SimpleNamespace
import unittest
from unittest.mock import patch

from tools import forever_guide_reuse as reuse
from tools import forever_regression as regression

guide = reuse.producer


class GuideLiteralTests(unittest.TestCase):
    def test_long_rank_pack_compiles_and_only_loads_for_the_matching_generation(self):
        from subprocess import run
        lua = guide.find_lua51(None)
        if not lua:
            self.skipTest("Lua 5.1 required for the executable jump limit test")
        with TemporaryDirectory() as folder:
            root = Path(folder)
            first = root / guide.OUTPUT.name
            second = root / guide.CONTINUATION
            signature = "d" * 64
            # This fixed, ordinary series of assignments previously exceeded
            # Lua 5.1's signed jump range for the enclosing conditional.
            payload = b"BigBiSListData.seen=true\n" * 70000
            def compile_part(args, **kwargs):
                if args[1] == "-e":
                    return run(args, **kwargs)
                Path(args[3]).write_bytes(payload if args[2]=="Mage" else b"BigBiSListData.guide_index={}\n")
                return SimpleNamespace(returncode=0)
            with patch.multiple(guide, ROOT=root, contents_digest=lambda:signature,
                                dataset_json=lambda *_: {"spec_policies":["Mage/A"]},
                                pack_archive=lambda a,b:b.write_bytes(a.read_bytes()),
                                subprocess=SimpleNamespace(run=compile_part)), redirect_stdout(StringIO()):
                guide.compile_index(lua, output=first)
            code = f'''
local load = assert(loadfile("{second.name}"))
BigBiSListData={{}}
load()
assert(not BigBiSListData.seen)
BigBiSListData.guide_index={{generation="other"}}
load()
assert(not BigBiSListData.seen)
dofile("{first.name}")
load()
assert(BigBiSListData.seen)
'''
            result = run([lua, "-"], cwd=root, text=True, input=code, capture_output=True)
            self.assertEqual(result.returncode, 0, result.stderr)

    def test_long_literal_boundaries(self):
        prefix = b"a" * 8192
        for chunk in (prefix, prefix + b'"\\', prefix + b"]=", prefix + b"==]"):
            self.assertEqual(guide.chunk_literal(chunk), b"[==[" + chunk + b"]==]")
        for chunk in (prefix[:-1], prefix + b"]==]", prefix + b"]==", prefix + b"\r",
                      b"\n" + prefix, prefix + b"\t", prefix + b"\x00"):
            self.assertEqual(guide.chunk_literal(chunk), guide.lua_string(chunk.decode("ascii")).encode())


class GuideReuse(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.transport = self.root / "export"
        self.files = {
            "catalog": b"BigBiSListData.guide_index = {}\n",
            **{name: (f'do\nlocal archive={{strings={{}},profiles={{}}}}\n'
                      f'BigBiSListData.guide_index.classes["{name}"]=archive\nend\n').encode()
               for name in ("Druid", "Mage")},
        }
        self.signature = "f" * 64
        self.output = self.root / guide.OUTPUT.name
        self.write_indexes()
        for name in reuse.DEPENDENCIES:
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(b'{"live":{"build":"1"}}')
        self.calls = []
        self.commit = "a" * 40
        self.archive = "1" * 64
        self.lua = self.root / "lua"
        self.lua.write_bytes(b"runtime")
        self.env = {"RELEASE_QUALIFICATION": "local-prerelease", "BBL_GUIDE_WORKERS": "1",
                    "BBL_GUIDE_EXPORT": str(self.transport)}
        self.original = guide.GuideRebuildCheckpoint
        for mock in (
            patch.dict(os.environ, self.env, clear=True),
            patch.multiple(guide, ROOT=self.root, OUTPUT=self.output,
                           contents_digest=lambda: self.signature,
                           dataset_json=lambda *_: {"spec_policies": ["Mage/A", "Druid/B"]},
                           find_lua51=lambda value: value, pack_archive=lambda p, q: q.write_bytes(p.read_bytes())),
            patch.object(regression, "git", lambda *_: self.commit.encode()),
            patch.object(regression, "verified_package", lambda *_: (None, {"archive_sha256": self.archive})),
            # Windows platform detection also calls subprocess.run. Replace
            # only the producer's compiler binding, never the shared module.
            patch.object(guide, "subprocess", SimpleNamespace(run=self.compile)),
            patch.object(sys, "argv", ["tools.forever_guide_reuse", "--verify", "--lua", str(self.lua),
                                       "--checkpoint", str(self.root / "evidence")]),
        ):
            mock.start()
            self.addCleanup(mock.stop)

    def compile(self, args, **kwargs):
        if args[1] == "-e":
            member = Path(kwargs["env"]["BBL_GUIDE_CHUNK"])
            self.assertTrue(member.is_file())
            if member.name == getattr(self, "broken", None):
                return SimpleNamespace(returncode=1, stderr=b"control structure too long")
            return SimpleNamespace(returncode=0)
        name = args[2]
        self.calls.append(name)
        Path(args[3]).write_bytes(self.files[name])
        return SimpleNamespace(returncode=0)

    def write_indexes(self):
        first = (self.files["catalog"] + self.files["Druid"] +
                 f'BigBiSListData.guide_index.generation="{self.signature}"\n'.encode())
        second = (f'if not BigBiSListData.guide_index or BigBiSListData.guide_index.generation ~= '
                  f'"{self.signature}" then return end\n'.encode() + self.files["Mage"])
        for path, body in [(self.output, first), (self.root / guide.CONTINUATION, second)]:
            header = f"-- Generated Forever Guide {self.signature} {sha256(body).hexdigest()}\n"
            path.write_bytes(header.encode() + body)

    def verify(self, rebuilt, status=0):
        self.calls.clear()
        with redirect_stdout(StringIO()):
            self.assertEqual(reuse.main(), status)
        self.assertIs(guide.GuideRebuildCheckpoint, self.original)
        self.assertEqual(self.calls, list(rebuilt))

    def seed(self):
        self.verify(self.files)
        self.assertEqual({p.name for p in self.transport.iterdir()},
                         {"manifest.json"} | {f"{n}.{ext}" for n in self.files for ext in ("lua", "json")})
        self.commit = "b" * 40
        self.archive = "2" * 64
        os.environ["BBL_GUIDE_IMPORT"] = os.environ.pop("BBL_GUIDE_EXPORT")

    def metrics(self):
        folder = self.root / "evidence" / self.commit
        path, = folder.rglob("guide-reuse.json")
        return json.loads(path.read_bytes()), json.loads(path.with_name("progress.json").read_bytes())

    def test_compile_failure_preserves_both_previous_members(self):
        paths = self.output, self.output.with_name(guide.CONTINUATION)
        original = [path.read_bytes() for path in paths]
        self.broken = guide.CONTINUATION
        self.signature = "b" * 64
        with self.assertRaisesRegex(ValueError, "control structure too long"), redirect_stdout(StringIO()):
            guide.compile_index(str(self.lua), output=self.output)
        self.assertEqual(original, [path.read_bytes() for path in paths])

    def test_cross_commit_then_exact_resume(self):
        self.seed()
        self.verify([])
        metrics, progress = self.metrics()
        self.assertEqual(metrics["imported"], list(self.files))
        self.assertEqual(progress["commit"], self.commit)
        self.assertEqual(progress["archive_sha256"], self.archive)
        self.assertEqual(progress["outstanding"], [])
        (self.transport / "manifest.json").unlink()
        self.verify([])
        self.assertEqual(self.metrics()[0]["resumed"], list(self.files))

    def test_independent_misses(self):
        self.seed()
        for i, fault in enumerate(("missing", "mixed", "corrupt", "forged", "oversized", "stale", "malformed")):
            with self.subTest(fault=fault):
                self.commit = str(i) * 40
                part = self.transport / "Mage.lua"
                proof = self.transport / "Mage.json"
                original = proof.read_bytes()
                fields = json.loads(original)
                if fault == "missing":
                    part.unlink()
                elif fault == "mixed":
                    proof.write_bytes(reuse.encode({**fields, "commit": "c" * 40}))
                elif fault == "corrupt":
                    part.write_bytes(b"x" * fields["bytes"])
                elif fault == "forged":
                    part.write_bytes(b"x" * fields["bytes"])
                    proof.write_bytes(reuse.encode({**fields, **reuse.describe(part.read_bytes())}))
                elif fault == "oversized":
                    part.write_bytes(part.read_bytes() + b"x")
                elif fault == "stale":
                    proof.write_bytes(reuse.encode({**fields, "key": "0" * 64}))
                else:
                    proof.write_bytes(b"{")
                self.verify(["Mage"])
                self.assertEqual(self.metrics()[0]["imported"], ["catalog", "Druid"])
                part.write_bytes(self.files["Mage"])
                proof.write_bytes(original)

    def test_runtime_generator_fixture_client_and_both_indexes_invalidate(self):
        self.seed()
        with patch.object(reuse.platform, "machine", return_value="different-architecture"):
            self.verify(self.files)
        for i, path in enumerate((self.lua, self.root / "tools/generate_lua.py", self.root / "Config.lua",
                                  self.root / "docs/internal/forever-api-builds.json")):
            with self.subTest(path=path):
                self.commit = str(i) * 40
                original = path.read_bytes()
                path.write_bytes(original + b" ")
                self.verify(self.files)
                path.write_bytes(original)
        for name in ("catalog", "Mage"):
            original = self.files[name]
            self.files[name] += b"-- changed\n"
            self.write_indexes()
            self.verify(self.files)
            self.files[name] = original

    def test_same_commit_invalidates_on_generator_change(self):
        self.seed()
        self.verify([])
        (self.root / "tools/generate_lua.py").write_bytes(b"changed")
        self.verify(self.files)

    def test_stale_split_never_passes(self):
        self.seed()
        for path in (self.output, self.root / guide.CONTINUATION):
            path.write_bytes(path.read_bytes() + b"bad")
            self.verify([], 1)
            self.write_indexes()

    def test_interrupted_rebuild_retains_only_good_parts(self):
        self.files["Mage"] = b"bad"
        with self.assertRaises(ValueError):
            self.verify([])
        self.assertFalse((self.transport / "Mage.lua").exists())
        self.assertEqual(self.metrics()[1]["outstanding"], ["Mage"])

    def test_public_and_unconfigured_handoff(self):
        self.seed()
        os.environ["RELEASE_QUALIFICATION"] = "public"
        self.verify(self.files)
        self.assertFalse(list((self.root / "evidence" / self.commit).rglob("guide-reuse.json")))
        os.environ.clear()
        self.commit = "c" * 40
        self.verify(self.files)


if __name__ == "__main__":
    unittest.main()
