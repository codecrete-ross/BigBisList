import json
from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from tools import forever_api as api
from tools.forever_api_review import GENERATED, PROJECT, TOOLTIP, audit, compare, git


class ForeverAPIReference(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve()
        self.upstream = self.root / "mirror"
        self.upstream.mkdir()
        git(self.upstream, "init", "-b", "forever")
        (self.root / "BigBiSList_Camelot.toc").write_text("Tooltip.lua\n", encoding="utf-8")
        (self.root / "Tooltip.lua").write_text(
            "if C_TooltipInfo.GetBagItem then TooltipDataProcessor.AddTooltipPostCall(1, callback) end\n",
            encoding="utf-8")
        self.v1 = self.commit_build("1.60.1.100")
        self.pins = {"live": {"branch": "forever", "build": "1.60.1.100", "commit": self.v1}, "previews": {}}
        api.write_json(self.root / api.LOCK, self.pins)
        self.repo = self.root / api.REFERENCE
        self.repo.parent.mkdir(parents=True)
        subprocess.run(["git", "clone", "--quiet", "--depth=1", self.upstream.as_uri(), str(self.repo)], check=True)
        git(self.repo, "checkout", "--detach", self.v1)

    def file(self, path, text):
        dest = self.upstream / path
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_text(text, encoding="utf-8")

    def commit_build(self, build, optional=False):
        self.file("version.txt", build + "\n")
        self.file(PROJECT, "WOW_PROJECT_ID = WOW_PROJECT_CAMELOT;\n")
        self.file(GENERATED + "Blizzard_APIDocumentationGenerated.toc", "Tooltip.lua\n")
        self.file(GENERATED + "Tooltip.lua", 'local TooltipInfo =\n{\n\tName = "TooltipInfo",\n'
                  '\tNamespace = "C_TooltipInfo",\n\tFunctions =\n\t{\n\t\t{\n\t\t\tName = "GetBagItem",\n'
                  '\t\t\tType = "Function",\n' + ('\t\t\tMayReturnNothing = true,\n' if optional else '') +
                  '\t\t},\n\t},\n}\n')
        self.file(TOOLTIP, "function TooltipDataProcessor.AddTooltipPostCall()\n"
                  + ("    return true\n" if optional else "") + "end\n")
        return self.commit(build)

    def commit(self, label):
        git(self.upstream, "add", ".")
        git(self.upstream, "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
            "-c", "commit.gpgsign=false", "commit", "-m", label)
        return git(self.upstream, "rev-parse", "HEAD").strip()

    def update(self, installed, error=None):
        report = {}
        pins = json.loads((self.root / api.LOCK).read_bytes())
        api.sync(self.root, self.repo, pins, installed, error, report, self.upstream.as_uri(),
                 beta_marker=lambda sha: api.build_at(self.upstream, sha))
        return report

    def test_select_active_product_and_reject_conflicting_builds(self):
        source = "Active!DEC:1|Product!STRING:0|Version!STRING:0\n"
        source += "1|wow|12.0.0.001\n0|wowf|1.60.1.099\n1|wowf|1.60.1.100\n"
        self.assertEqual(api.installed_build("\ufeff" + source), "1.60.1.100")
        with self.assertRaisesRegex(ValueError, "one active wowf"):
            api.installed_build(source + "1|wowf|1.60.1.101\n")

    def test_work_start_uses_no_upstream_on_match_and_syncs_on_change(self):
        git(self.root, "init", "-b", "development")
        git(self.root, "update-index", "--add", "--cacheinfo", f"160000,{self.v1},{api.REFERENCE.as_posix()}")
        marker = self.root / ".build.info"
        header = "Active!DEC:1|Product!STRING:0|Version!STRING:0\n"
        args = ["check-client", "--build-info", str(marker)]
        marker.write_text(header + "1|wowf|1.60.1.100\n")
        with patch.object(api, "ROOT", self.root), redirect_stdout(StringIO()):
            with patch.object(api, "source_heads", side_effect=AssertionError("unexpected upstream lookup")):
                self.assertEqual(api.main(args), 0)
                receipt, = (self.root / api.CACHE / "checks").glob("*.json")
                self.assertEqual(json.loads(receipt.read_bytes())["upstream_requests"], 0)
            next_sha = self.commit_build("1.60.1.101", optional=True)
            marker.write_text(header + "1|wowf|1.60.1.101\n")
            sync = api.sync
            with patch.object(api, "sync", side_effect=lambda *args: sync(*args, remote=self.upstream.as_uri())):
                self.assertEqual(api.main(args), 0)
            self.assertEqual(json.loads((self.root / api.LOCK).read_bytes())["live"]["commit"], next_sha)

    def test_ahead_and_ptr_coexist_with_live_and_promote_only_matching_build(self):
        v2 = self.commit_build("1.60.1.101", optional=True)
        git(self.upstream, "switch", "-c", "forever_ptr")
        v3 = self.commit_build("1.61.0.102")
        git(self.upstream, "switch", "forever")
        first = self.update("1.60.1.100")
        self.assertEqual(first["holds"], [])
        previews = first["selected"]["previews"]
        self.assertEqual(previews["forever_ptr"]["commit"], v3)
        self.assertEqual(previews["upstream-live"]["commit"], v2)
        self.assertEqual(git(self.repo, "rev-parse", "HEAD").strip(), self.v1)
        for pin in previews.values():
            path = api.snapshot_path(self.root, self.repo, pin["commit"], self.v1)
            self.assertEqual((path / "version.txt").read_text().strip(), pin["build"])
        delta = json.loads((self.root / first["diffs"][self.v1 + ".." + v2]).read_bytes())
        contract, = delta["declaration_changes"]
        self.assertEqual((contract["symbol"], contract["change"], contract["possible_callers"]),
                         ("C_TooltipInfo.GetBagItem", "changed", ["Tooltip.lua:1"]))
        self.assertIn(TOOLTIP, delta["source_changes"])
        self.assertEqual(self.update("1.60.1.100")["changed"], False)
        promoted = self.update("1.60.1.101")
        self.assertEqual(promoted["selected"]["live"]["commit"], v2)
        self.assertEqual(set(promoted["selected"]["previews"]), {"forever_ptr"})
        self.assertEqual(git(self.repo, "rev-parse", "HEAD").strip(), v2)
        self.assertIn("C_TooltipInfo.GetBagItem", audit(self.root, self.repo, v2)["documented"])

    def test_sleeping_pc_missing_build_and_intermediate_build(self):
        middle = self.commit_build("1.60.1.101")
        self.commit_build("1.60.1.102")
        absent = self.update(None, "Windows unavailable")
        self.assertTrue(absent["holds"])
        self.assertEqual(absent["selected"]["live"]["commit"], self.v1)
        self.assertIn("upstream-live", absent["selected"]["previews"])
        absent = self.update("1.60.1.103")
        self.assertTrue(absent["holds"])
        self.assertEqual(absent["selected"]["live"]["commit"], self.v1)
        self.assertEqual(self.update("1.60.1.101")["selected"]["live"]["commit"], middle)

    def test_unrelated_retracted_and_broken_preview_do_not_displace_live(self):
        git(self.upstream, "switch", "-c", "classic_beta")
        self.commit_build("5.5.0.200")
        git(self.upstream, "switch", "forever")
        git(self.upstream, "switch", "-c", "forever_beta")
        preview = self.commit_build("1.60.2.110")
        first = self.update("1.60.1.100")
        self.assertEqual(set(first["selected"]["previews"]), {"forever_beta"})
        self.file(GENERATED + "Blizzard_APIDocumentationGenerated.toc", "Missing.lua\n")
        self.commit("incomplete preview export")
        git(self.upstream, "switch", "forever")
        live = self.commit_build("1.60.1.101")
        held = self.update("1.60.1.101")
        self.assertTrue(held["holds"])
        self.assertEqual(held["selected"]["previews"]["forever_beta"]["commit"], preview)
        self.assertEqual(held["selected"]["live"]["commit"], live)
        git(self.upstream, "branch", "-D", "forever_beta")
        self.assertEqual(self.update("1.60.1.101")["selected"]["previews"], {})
        self.assertEqual(api.build_at(self.repo, preview), "1.60.2.110")

    def test_add_remove_and_dirty_checkout(self):
        self.file(GENERATED + "Tooltip.lua", (self.upstream / (GENERATED + "Tooltip.lua")).read_text()
                  .replace("GetBagItem", "GetNewBagItem"))
        self.file("version.txt", "1.60.1.101\n")
        future = self.commit("rename")
        (self.repo / "local-notes").write_text("retain my work", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "local work"):
            self.update("1.60.1.101")
        self.assertEqual(json.loads((self.root / api.LOCK).read_bytes()), self.pins)
        self.assertEqual(git(self.repo, "rev-parse", "HEAD").strip(), self.v1)
        delta = compare(self.root, self.repo, self.v1, future)
        self.assertEqual({(d["symbol"], d["change"]) for d in delta["declaration_changes"]},
                         {("C_TooltipInfo.GetBagItem", "removed"), ("C_TooltipInfo.GetNewBagItem", "added")})
