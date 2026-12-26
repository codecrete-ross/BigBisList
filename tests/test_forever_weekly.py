import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from tools import forever, forever_prerelease as gaps, forever_release as release, forever_weekly as weekly
from tools.forever_spell_evidence import audit_exports


class WeeklyReleaseTests(unittest.TestCase):
    def test_spell_evidence_reports_changed_source_new_links_and_additional_items(self):
        lead = "chance on hit: 1294430 Rage of Sul'thraze"
        new = "use: 102 Test Spell"
        catalog = {"items": [{"id": 9372, "effect_leads": [lead]}, {"id": 5, "effect_leads": [lead, new]}]}
        reviewed = {"references": {lead: {"items": [9372], "digest": "old"}}}
        refreshed = {"references": {lead: {"items": [5, 9372], "digest": "new"}}}
        report = audit_exports(catalog, reviewed, refreshed)
        self.assertEqual(report["new_references"], [new])
        self.assertEqual(report["changed_associations"], [lead])
        self.assertEqual(report["changed_sources"], [lead])
        self.assertTrue(weekly.effect_review_blocked(report))

    def test_weekly_replays_staged_effect_changes_and_keeps_the_review_gate(self):
        self.write(release.CANONICAL + "spell_effect_review.json", "{}")
        index = self.root / release.CANONICAL / "gear_effect_index.json"
        self.write(release.CANONICAL + "gear_effect_index.json", "{}")
        guides = {"sources": []}
        self.write("data/raw/forever-guides/recommendations.json", json.dumps(guides))
        archive = self.root / "archive"
        capture = archive / ("a" * 40)
        capture.mkdir(parents=True)
        database, log = capture / "export.sqlite", capture / "export.log"
        packages = self.root / "before", self.root / "after"
        pending = {"requires_export": True, "capture": {"directory": capture.name}}
        changes = {"affected_items": ["22268"], "affected_rankings": [{"profile": "Mage/Frost"}]}
        ranking = {"status": "replayed", "changed": 1}

        with (patch("tools.forever_gear_effect_index.read_archived_check", return_value=pending),
              patch("tools.forever_gear_effect_index.urlopen", side_effect=AssertionError("offline weekly replay requested a URL")),
              patch("tools.forever_gear_effect_index.replay_capture", return_value=({}, dict(changes))) as export,
              patch("tools.forever_effect_rankings.replay_rankings", return_value=ranking) as replay):
            self.assertEqual(weekly.effect_review(self.root, archive=archive), {"gear_effect_index": pending})
            with self.assertRaisesRegex(ValueError, "archived Forever export and log"):
                weekly.effect_review(self.root, archive=archive, packages=packages)
            export.assert_not_called()
            replay.assert_not_called()
            database.touch()
            log.touch()
            review = weekly.effect_review(self.root, archive=archive, packages=packages)

        export.assert_called_once_with(capture, database, log, index, guides)
        replay.assert_called_once_with(changes, guides, *packages)
        self.assertEqual(review["changed_gear_effects"], {**changes, "ranking_replay": ranking})
        self.assertTrue(weekly.effect_review_blocked(review))

    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name)
        release.git(self.root, "init", "-b", "main")
        self.write(forever.FOREVER_MANIFEST, "## Interface: 16001\nDataForever.lua\nGuideDataForever.lua\nGuideRanksForever.lua\nUI.lua\nConfig.lua\n")
        self.write("UI.lua", "return true\n")
        self.write("Config.lua", 'version = "0.15.0"\n')
        self.write("README.md", "Current release 0.15.0. Run -Version 0.15.0.\n")
        self.write("CHANGELOG.md", "# Changelog\n\n## 0.15.0 - 2026-11-17\n\n- Added Forever gear.\n")
        self.write("RELEASE_NOTES.md", "Initial notes\n")
        self.write(release.PAYLOAD, "return {1}\n")
        self.write(release.GUIDE_PAYLOAD, "return {}\n")
        self.write("GuideRanksForever.lua", "return {}\n")
        self.write("assets/icon.tga", "\x00icon\n")
        self.write(release.CANONICAL + "leveling_rules.json", json.dumps({"review": {"client_build": "1.60.1.70938"}}))
        self.write(release.CANONICAL + "reviewed_builds.json", json.dumps({
            "target_client": "1.60.1.71037", "leveling_sources": "1.60.1.70938", "guide_sources": "1.60.1.70959",
        }))
        for name in ("guide_equipment", "scoring_model", "effect_benchmarks"):
            self.write(release.CANONICAL + name + ".json", json.dumps({"client_build": "1.60.1.70959"}))
        self.write(release.LIVE_ACCEPTANCE, json.dumps({
            "status": "accepted", "reviewer": "Tester", "reviewed_at": "2026-11-17",
            "client_build": "1.60.1.71037", "reason": "Gameplay checks", "source_url": "https://example.com/evidence",
            "artifact_digest": forever.release_artifact_digest(self.root),
            "checks": dict.fromkeys(forever.LIVE_ACCEPTANCE_CHECKS, True),
            "performance": {"startup_ms": 12, "first_open_ms": 17},
        }))
        self.write(release.CANONICAL + "discovery.json", json.dumps({"items": {}}))
        self.base = self.commit("First live-tested release")
        release.git(self.root, "tag", "0.15.0")

    def write(self, name, contents):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(contents, encoding="utf-8", newline="\n")

    def commit(self, message):
        release.git(self.root, "add", "-A")
        release.git(self.root, *weekly.BOT, "commit", "-m", message)
        return release.commit_id(self.root, "HEAD")

    def data_patch(self, previous="0.15.0", *, parent=None):
        version = release.patch_version(previous)
        parent = parent or release.commit_id(self.root, "HEAD")
        self.write("Config.lua", release.with_config_version(release.blob(self.root, parent, "Config.lua").decode(), version))
        self.write("README.md", release.with_readme_version(release.blob(self.root, parent, "README.md").decode(), previous, version))
        history = release.blob(self.root, parent, "CHANGELOG.md").decode().removeprefix("# Changelog\n\n")
        self.write("CHANGELOG.md", f"# Changelog\n\n## {version} - 2026-11-18\n\n- Updated Forever gear.\n\n{history}")
        self.write("RELEASE_NOTES.md", f"## {version} - 2026-11-18\n\n- Updated Forever gear.\n")
        self.write(release.PAYLOAD, f'return {{ "{version}" }}\n')
        self.write(release.GUIDE_PAYLOAD, f'return {{ "{version}" }}\n')
        self.write(release.CANONICAL + "items.json", '{"items": []}\n')
        return self.commit(f"Data patch {version}")

    def test_valid_patch_reuses_live_baseline_without_modifying_it(self):
        candidate = self.data_patch()
        changes = release.verify_patch(self.root, self.base, candidate, "0.15.0", "0.15.1")
        self.assertIn(release.PAYLOAD, changes)
        self.assertIn(release.GUIDE_PAYLOAD, changes)
        self.assertNotIn(release.LIVE_ACCEPTANCE, changes)
        receipt = weekly.validate_candidate(self.root, candidate, "0.15.0")
        self.assertEqual(receipt["status"], "scripted_data_only")
        self.assertEqual(receipt["commit"], candidate)
        self.assertEqual(receipt["baseline_commit"], self.base)

    def test_disposable_checkout_leaves_another_worktree_untouched(self):
        self.write("UI.lua", "other session edit\n")
        copy = weekly.checkout(self.root, self.root / ".git" / "staged", self.base)
        self.assertEqual((copy / "UI.lua").read_text().strip(), "return true")
        self.assertEqual((self.root / "UI.lua").read_text().strip(), "other session edit")

    def test_pinned_winner_replay_runs_on_an_unchanged_week(self):
        self.write("tools/forever_item_winners.py", "# replay fixture\n")
        source = self.commit("Add the item winner gate")
        state = self.root / ".git" / "winner-run"
        events = []

        def run(worktree, *args, **kwargs):
            self.assertEqual(release.commit_id(worktree, "HEAD"), source)
            if "tools.forever_item_winners" in args:
                events.append("winners")
                self.assertIn("--require-commit", args)
                self.assertIn("--self-test", args)
                weekly.json_file(Path(args[args.index("--report") + 1]), {"ok": True, "source_commit": source,
                    "exact_commit": True, "mutation": {"caught": True}})
            else:
                self.assertIn("refresh-availability", args)
                events.append("sources")
                cache = state / "cache"
                cache.mkdir(exist_ok=True)
                weekly.json_file(cache / "report.json", {"build": "1.60.1.71139", "http_attempts": [],
                    "new_snapshot_count": 0, "uncovered_combinations": 0, "staged_snapshots": []})

        with (patch.object(weekly, "command", side_effect=run), patch.object(weekly, "effect_review", return_value={}),
              patch.object(weekly, "evaluate_leveling", side_effect=lambda report, *_: report),
              patch.object(weekly, "review_blocked", return_value=False)):
            result = weekly.prepare(self.root, state, "", "2026-11-30", online=False, comparison=None, source_commit=source)

        self.assertEqual(events, ["winners", "sources"])
        self.assertEqual(result["status"], "unchanged")
        self.assertEqual(result["item_winners"]["source_commit"], source)
        self.assertEqual(release.commit_id(self.root, "HEAD"), source)

    def test_stale_or_mismatched_winner_receipts_block_the_week(self):
        self.write("tools/forever_item_winners.py", "# replay fixture\n")
        source = self.commit("Add the item winner gate")
        state = self.root / ".git" / "winner-run"
        state.mkdir()
        report = state / "item-winners.json"
        verified = state / "cache" / "last-verified-item-winners.json"
        prior = {"ok": True, "source_commit": self.base, "exact_commit": True, "mutation": {"caught": True}}
        weekly.json_file(verified, prior)
        weekly.json_file(report, prior)
        with patch.object(weekly, "command"):
            stale = weekly.winner_gate(self.root, state, state / "prepare.log", exact=True)
        self.assertFalse(stale["ok"])
        self.assertFalse(report.exists())
        self.assertEqual(json.loads(verified.read_text()), prior)

        def write_mismatched_receipt(*_, **__):
            weekly.json_file(report, {"ok": True, "source_commit": "f" * 40, "exact_commit": True, "mutation": {"caught": True}})

        with patch.object(weekly, "command", side_effect=write_mismatched_receipt):
            mismatched = weekly.winner_gate(self.root, state, state / "prepare.log", exact=True)
        self.assertFalse(mismatched["ok"])
        self.assertIn("exact candidate commit", mismatched["errors"][0])
        self.assertEqual(json.loads(verified.read_text()), prior)

        def retry(*_, **__):
            weekly.json_file(report, {**prior, "source_commit": source})

        with patch.object(weekly, "command", side_effect=retry):
            self.assertTrue(weekly.winner_gate(self.root, state, state / "prepare.log", exact=True)["ok"])
        self.assertEqual(json.loads(verified.read_text())["source_commit"], source)

    def test_failed_winner_and_source_checks_retain_the_pinned_commit(self):
        self.write("tools/forever_published_bis.py", "# source intake fixture\n")
        source = self.commit("Add the guide intake")
        cases = (
            ({"ok": False}, [], "Forever item winner verification failed"),
            ({"ok": True}, ["Source retrieval failed"], "Publisher intake requires review"),
        )
        for i, (winner_result, source_errors, expected) in enumerate(cases):
            with self.subTest(reason=expected):
                state = self.root / ".git" / f"held-{i}"
                with (patch.object(weekly, "winner_gate", return_value=winner_result),
                      patch.object(weekly, "guide_intake", return_value={
                          "coverage_error": None, "errors": source_errors, "changed": [],
                      }),
                      patch.object(weekly, "command") as command):
                    result = weekly.prepare(self.root, state, "", "2026-11-30", online=False,
                                            comparison=None, source_commit=source)
                command.assert_not_called()
                self.assertEqual(result["reason"], expected)
                self.assertEqual(result["status"], "blocked")
                self.assertEqual(release.commit_id(self.root, "HEAD"), source)
                with patch.object(weekly, "prepare", return_value=result):
                    self.assertEqual(weekly.main(["prepare", "--state-dir", str(state), "--source-commit", source]), 1)
                self.assertEqual(json.loads((state / "weekly.json").read_text())["reason"], expected)

    def test_prepare_patch_gates_exact_clean_commit_and_keeps_source_checkout(self):
        self.write("UI.lua", "other session edit\n")
        state = self.root / ".git" / "prepared"
        candidate = weekly.checkout(self.root, state, self.base)
        log = state / "test.log"

        def build(worktree, *args, **_kwargs):
            if "tools.generate_lua" in args:
                (worktree / release.PAYLOAD).write_text("return {2}\n", encoding="utf-8")
            if "tools.generate_release_notes" in args:
                (worktree / "RELEASE_NOTES.md").write_text("Generated fixture notes\n", encoding="utf-8")

        with (patch.object(weekly, "command", side_effect=build),
              patch.object(weekly, "run_gate") as gate):
            result = weekly.prepare_patch(candidate, state, {}, "0.15.0", "0.15.0", "2026-11-18", log)
        self.assertEqual(result["status"], "ready")
        self.assertEqual(result["commit"], release.commit_id(candidate, "HEAD"))
        self.assertEqual(release.git(candidate, "status", "--porcelain").strip(), b"")
        gate.assert_called_once_with(candidate, "0.15.1", "0.15.0", log)
        self.assertEqual(release.commit_id(self.root, "HEAD"), self.base)
        self.assertEqual((self.root / "UI.lua").read_text().strip(), "other session edit")

    def test_release_delta_blocks_runtime_already_merged_before_data_pr(self):
        self.write("UI.lua", "return false\n")
        advanced = self.commit("Other work went to main")
        candidate = self.data_patch(parent=advanced)
        release.verify_patch(self.root, advanced, candidate, "0.15.0", "0.15.1")
        with self.assertRaisesRegex(ValueError, "UI.lua"):
            weekly.validate_candidate(self.root, candidate, "0.15.0")

    def test_build_assets_and_scoring_changes_require_new_live_checks(self):
        candidate = self.data_patch()
        for path, payload in (
            ("assets/icon.tga", "changed icon\n"),
            (release.CANONICAL + "scoring_model.json", '{"weights": [5]}\n'),
            (release.CANONICAL + "leveling_rules.json", '{"review":{"client_build":"1.60.1.70960"}}'),
        ):
            with self.subTest(path=path):
                self.write(path, payload)
                changed = self.commit("New baseline needed")
                self.assertFalse(release.baseline_acceptance("0.15.0", root=self.root, revision=changed)["ok"])
                self.assertTrue(release.baseline_acceptance("0.15.0", root=self.root, revision=candidate)["ok"])

    def test_guide_only_patch_and_effect_policy(self):
        self.data_patch()
        self.write(release.PAYLOAD, release.blob(self.root, self.base, release.PAYLOAD).decode())
        candidate = self.commit("Guide-only data")
        self.assertIn(release.GUIDE_PAYLOAD, release.verify_patch(self.root, self.base, candidate, "0.15.0", "0.15.1"))
        self.write(release.CANONICAL + "effect_benchmarks.json", '{"client_build":"1.60.1.70959","rules":[]}')
        changed = self.commit("Different benchmark")
        with self.assertRaisesRegex(ValueError, "effect_benchmarks"):
            release.verify_patch(self.root, self.base, changed, "0.15.0", "0.15.1")

    def test_app_author_alias_does_not_match_a_human_login(self):
        self.assertEqual(weekly.author_login("app/updates"), "updates[bot]")
        self.assertNotEqual(weekly.author_login("updates"), "updates[bot]")

    def test_non_version_config_edit_cannot_pass_scope_check(self):
        self.data_patch()
        self.write("Config.lua", 'version = "0.15.1"\nconfig = {}\n')
        candidate = self.commit("Extra config edit")
        with self.assertRaisesRegex(ValueError, "fallback version"):
            release.verify_patch(self.root, self.base, candidate, "0.15.0", "0.15.1")

    def test_uncovered_or_stale_batches_never_integrate(self):
        for bad in ({"uncovered_combinations": 1}, {"review_issues": {"leveling": [{"item_id": 3}]}},
                    {"conflicts": {"6": "an equipment gate changed"}}, {"unclassified_discoveries": 1},
                    {"unresolved": [{"item_id": 21}]}):
            self.assertTrue(weekly.review_blocked(bad))
        self.assertFalse(weekly.review_blocked({"review_issues": {"leveling": []}}))

    def test_prepare_can_export_equipment_while_release_coverage_is_open(self):
        state = self.root / ".git" / "equipment"
        candidate = weekly.checkout(self.root, state, self.base)
        report = {"build": "1.60.1.70959", "uncovered_combinations": 1}
        self.assertTrue(weekly.review_blocked(report))

        def build(worktree, *args, **_kwargs):
            if "tools.generate_lua" in args:
                (worktree / release.PAYLOAD).write_text("return {2}\n", encoding="utf-8")
                (worktree / release.GUIDE_PAYLOAD).write_text("return {2}\n", encoding="utf-8")

        with (patch.object(weekly, "apply_snapshots", return_value=1) as apply,
              patch.object(weekly, "command", side_effect=build)):
            result = weekly.prepare_evidence_patch(candidate, state, state, report, state / "test.log", equipment_only=True)
        apply.assert_called_once_with(report, state, report["build"], equipment_only=True)
        patch_text = (state / result["equipment_patch"]).read_text(encoding="utf-8")
        self.assertIn(release.PAYLOAD, patch_text)
        self.assertIn(release.GUIDE_PAYLOAD, patch_text)
        self.assertEqual(release.git(candidate, "diff", "--cached").strip(), b"")

    def test_baseline_free_dry_run_reports_changed_unchanged_and_conflicted_intake(self):
        state = self.root / ".git" / "staged"
        cache = state / "cache"
        cache.mkdir(parents=True)
        report = {"build": "1.60.1.70938", "http_attempts": 4, "new_snapshot_count": 1,
                  "uncovered_combinations": 0, "staged_snapshots": [{"file": "changed.json"}]}

        def run(updated, evidence=None):
            weekly.json_file(cache / "report.json", updated)
            with (patch.object(weekly, "fetch_main", return_value=self.base),
                  patch.object(weekly, "command", return_value=json.dumps(evidence or {}).encode()) as command,
                  patch.object(weekly, "submit") as submit):
                result = weekly.prepare(self.root, state, "", "2026-11-21", online=True, comparison=None)
            submit.assert_not_called()
            commands = [call.args for call in command.call_args_list]
            self.assertTrue(all("gh" not in args and "push" not in args for args in commands))
            return result, commands

        result, calls = run(report, {"verified_patch": "verified.patch", "verified_snapshots": 1})
        self.assertEqual((result["status"], result["verified_patch"]), ("review", "verified.patch"))
        self.assertIn("--write-patch", calls[-1])
        self.assertNotIn("--equipment-only", calls[-1])
        result, calls = run({**report, "staged_snapshots": []})
        self.assertEqual((result["status"], len(calls)), ("unchanged", 1))
        result, calls = run({**report, "conflicts": {"8": "Changed source facts"}})
        self.assertEqual((result["status"], len(calls)), ("blocked", 1))

    def test_hosted_bundle_restores_only_the_verified_commit(self):
        sha = self.data_patch()
        tree = weekly.git_text(self.root, "rev-parse", sha + "^{tree}")
        state = self.root / ".git" / "artifact"
        state.mkdir()
        receipt = {"status": "ready", "commit": sha, "tree": tree, "base": self.base}
        weekly.json_file(state / "weekly.json", receipt)
        weekly.transfer_candidate(self.root, state, restore=False)
        copy = weekly.checkout(self.root, state, self.base)
        weekly.transfer_candidate(copy, state, restore=True)
        self.assertEqual(release.commit_id(copy, "FETCH_HEAD"), sha)
        weekly.json_file(state / "weekly.json", {**receipt, "commit": self.base})
        with self.assertRaisesRegex(ValueError, "checked commit"):
            weekly.transfer_candidate(copy, state, restore=True)

    def test_interrupted_branch_push_resumes_and_checks_the_workspace_author(self):
        candidate = self.data_patch()
        remote = self.root / ".git" / "remote.git"
        release.git(self.root, "init", "--bare", str(remote))
        release.git(self.root, "remote", "add", "origin", str(remote))
        tree = weekly.git_text(self.root, "rev-parse", candidate + "^{tree}")
        branch = weekly.DATA_BRANCH + "0.15.1-" + tree[:12]
        release.git(self.root, "push", "origin", self.base + ":refs/heads/main", candidate + ":refs/heads/" + branch)
        state = self.root / ".git" / "state"
        state.mkdir()
        doc = {**weekly.validate_candidate(self.root, candidate, "0.15.0"), "base": self.base, "status": "ready"}
        weekly.json_file(state / "weekly.json", doc)
        pull = {"headRefName": branch, "headRefOid": candidate, "number": 3, "url": "review/3",
                "isCrossRepository": False, "author": {"login": "workspace-user"}}
        for existing in (None, pull, {**pull, "author": {"login": "another-user"}}):
            with (patch.object(weekly, "published", return_value={"isDraft": False}),
                  patch.object(weekly, "gh_json", side_effect=([[], pull] if existing is None else [[existing]])),
                  patch.object(weekly, "command") as command):
                if existing and existing["author"]["login"] == "another-user":
                    with self.assertRaisesRegex(ValueError, "another author"):
                        weekly.submit(self.root, state, "0.15.0", "2026-11-21", "workspace-user")
                    command.assert_not_called()
                    continue
                result = weekly.submit(self.root, state, "0.15.0", "2026-11-21", "workspace-user")
                self.assertEqual(result["status"], "submitted")
                self.assertIn("--match-head-commit", command.call_args.args)
                self.assertEqual(command.call_args.args[-1], candidate)

    def test_leveling_exception_follows_exact_cells_evidence_and_previous_release(self):
        row = {"class": "Paladin", "spec": "Holy", "race_id": 1, "faction": "Alliance", "slot": "Ring",
               "level_min": 1, "level_max": 2, "status": "unreviewed_availability", "items": [42]}
        pending = {"item_id": 42, "status": "missing_tooltip", "candidate_digest": "original", "missing_fact": "level"}
        baseline = gaps.cells([row]), gaps.reasons([pending])
        resolved = {**row, "level_max": 1}
        previous = gaps.cells([resolved]), gaps.reasons([pending])
        base_summary = {"reviewed_rules": True, "availability_inventory_complete": True, "review_issues": 0,
                        "pending_ranking_combinations": 0, "availability_pending_candidates": 1}
        with (patch.object(gaps, "recorded", side_effect=lambda root, ref: previous if ref == "last" else baseline),
              patch.object(release, "tag_commit", return_value="last")):
            def evaluate(current, candidate=pending, version="0.15.0", **extra):
                summary = {**base_summary, "uncovered_combinations": len(gaps.cells([current])), **extra}
                return gaps.evaluate(version, [current], [candidate], summary)["ok"]

            self.assertTrue(evaluate(row))
            self.assertTrue(evaluate(resolved, version="0.15.1"))
            self.assertFalse(evaluate(row, version="0.15.1"))
            self.assertFalse(evaluate({**row, "race_id": 3}))
            self.assertFalse(evaluate({**row, "items": [24]}))
            self.assertFalse(evaluate(row, {**pending, "candidate_digest": "replacement"}))
            self.assertFalse(evaluate(row, review_issues=1))
            self.assertFalse(evaluate(row, version="0.16.0"))

    def test_existing_mismatched_tag_is_never_replaced(self):
        candidate = self.data_patch()
        release.git(self.root, "tag", "0.15.1", self.base)
        state = self.root / ".git" / "receipts"
        state.mkdir()
        result = weekly.validate_candidate(self.root, candidate, "0.15.0")
        weekly.json_file(state / "publish.json", {**result, "status": "verified", "pr": 9})
        invoke_git = weekly.git_text

        def remote_tag(root, *args):
            if "ls-remote" in args:
                return "existing-tag"
            return invoke_git(root, *args)

        with (patch.object(weekly, "fetch_main", return_value=candidate),
              patch.object(weekly, "published", return_value={"isDraft": False}),
              patch.object(weekly, "git_text", side_effect=remote_tag),
              patch.object(weekly, "command") as write_remote):
            with self.assertRaisesRegex(ValueError, "different commit"):
                weekly.publish(self.root, state, "0.15.0")
            write_remote.assert_not_called()
        self.assertEqual(release.tag_commit(self.root, "0.15.1"), self.base)

    def test_retry_after_publication_verifies_regular_channel_and_notes(self):
        candidate = self.data_patch()
        release.git(self.root, "tag", "0.15.1", candidate)
        state = self.root / ".git" / "receipts"
        state.mkdir()
        result = weekly.validate_candidate(self.root, candidate, "0.15.0")
        weekly.json_file(state / "publish.json", {**result, "status": "verified", "pr": 9})
        notes = release.blob(self.root, candidate, "RELEASE_NOTES.md").decode()
        tag_info = {"tagName": "0.15.1", "isDraft": False, "isPrerelease": False, "body": notes}
        def published(_root, tag):
            return tag_info if tag == "0.15.1" else {"tagName": tag, "isDraft": False, "isPrerelease": False}
        with (patch.object(weekly, "fetch_main", return_value=candidate),
              patch.object(weekly, "published", side_effect=published),
              patch.object(weekly, "newest_tag", return_value="0.15.1"),
              patch.object(weekly, "git_text", return_value=candidate),
              patch.object(weekly, "command") as write_remote):
            self.assertEqual(weekly.publish(self.root, state, "0.15.0")["status"], "published")
            tag_info["isPrerelease"] = True
            with self.assertRaises(ValueError):
                weekly.publish(self.root, state, "0.15.0")
            write_remote.assert_not_called()

    def test_windows_checkout_line_endings_do_not_stale_receipt(self):
        def checkout_bytes(name):
            raw = (self.root / name).read_bytes()
            return raw.replace(b"\n", b"\r\n") if name.endswith((".lua", ".toc")) else raw
        same = forever.artifact_digest(checkout_bytes, ["assets/icon.tga"])
        accepted = json.loads((self.root / release.LIVE_ACCEPTANCE).read_text())
        self.assertEqual(same, accepted["artifact_digest"])
        self.write("assets/icon.tga", "changed icon")
        self.assertNotEqual(forever.release_artifact_digest(self.root), accepted["artifact_digest"])

    def test_exact_public_check_rejects_wrong_branch_head_and_newer_failure(self):
        from tools import forever_publication as daily
        for event, ref in (("pull_request", "data-branch"), ("push", "0.15.1")):
            good = dict(headSha=self.base, headBranch=ref, conclusion="success")
            with patch.object(weekly, "gh_json") as runs:
                for stale in ([], [dict(good, headBranch="other")], [dict(good, headSha="f"*40)],
                              [dict(good, conclusion=""), good]):
                    runs.return_value = stale
                    self.assertFalse(daily.public_check(self.root, self.base, event, ref))
                runs.return_value = [dict(good, conclusion="failure"), good]
                with self.assertRaisesRegex(ValueError, "failure"):
                    daily.public_check(self.root, self.base, event, ref)
                runs.return_value = [good]
                self.assertTrue(daily.public_check(self.root, self.base, event, ref))
                args = runs.call_args.args
                self.assertEqual(args[args.index("--workflow") + 1], "release-check.yml")
                self.assertEqual(args[args.index("--event") + 1], event)
                self.assertEqual(args[args.index("--commit") + 1], self.base)

    def test_daily_activation_isolated_and_disable_is_sticky(self):
        from unittest.mock import patch
        from tools import forever_publication as daily
        state = self.root / ".git" / "publication"
        switches = {}
        def create(root, *args):
            self.assertIn("POST", args)
            switches[args[-3].split("=")[1]] = args[-1].split("=")[1]
        with (patch.object(daily, "controls", side_effect=lambda root: dict(switches)),
              patch.object(weekly, "fetch_main", return_value=self.base),
              patch.object(weekly, "published", return_value={"tagName": "0.15.0", "isDraft": False,
                                                             "body": "Initial notes"}),
              patch.object(weekly, "gh_json", return_value=[]) as runs,
              patch.object(weekly, "command", side_effect=create) as writer):
            self.assertIsNone(daily.baseline(self.root, state, self.base))
            writer.assert_not_called()
            runs.return_value = [dict(headSha=self.base, headBranch="0.15.0", conclusion="success")]
            self.assertIsNone(daily.baseline(self.root, state, self.base))
            writer.assert_not_called()
            daily.save(state / "first-launch.json",dict(approved=True,tag="0.15.0",commit=self.base,
                       digest=release.artifact_digest(self.root,self.base),curseforge="BigBiSList-0.15.0.zip",
                       ingestion_sha256="b"*64))
            self.assertEqual(daily.baseline(self.root, state, self.base), "0.15.0")
            self.assertEqual(switches[daily.SWITCH], "true")
            marker = state / "activation.json"
            enabled = daily.load_json(marker)
            self.assertEqual(daily.baseline(self.root, state, self.base), "0.15.0")
            for invalid in (dict(enabled, mode="initializing"), dict(enabled, mode="unknown"),
                            dict(enabled, tag="0.14.0"), dict(enabled, commit="0" * 40)):
                daily.save(marker, invalid)
                self.assertIsNone(daily.baseline(self.root, state, self.base))
            daily.save(marker, enabled)
            switches[daily.SWITCH] = "false"
            self.assertIsNone(daily.baseline(self.root, state, self.base))
            switches.clear()
            self.assertIsNone(daily.baseline(self.root, state, self.base))
            self.assertEqual(writer.call_count, 2)

    def test_daily_consecutive_patches_and_unchanged_projection(self):
        from tools.forever_publication import change_notes
        first = self.data_patch()
        release.git(self.root, "tag", "0.15.1")
        second = self.data_patch("0.15.1", parent=first)
        self.assertEqual(weekly.validate_candidate(self.root, second, "0.15.0")["version"], "0.15.2")
        catalog = {"items": {}}
        self.assertFalse(change_notes(catalog, catalog))
        row = dict(identity="verified", recommendation=False, name="Token", phase="raid-1",
                   status="provisional", slot="Acquisition", quality="rare", routes=[])
        self.assertIn("provisional", change_notes(catalog, {"items": {"123": row}})[0])

    def test_daily_disable_at_each_submission_boundary(self):
        from tools import forever_publication as daily
        commit = self.data_patch()
        tag, cycle = "0.15.0", "a" * 40
        remote = self.root / ".git" / "remote.git"
        release.git(self.root, "init", "--bare", str(remote))
        release.git(self.root, "remote", "add", "origin", str(remote))
        release.git(self.root, "push", "origin", self.base + ":refs/heads/main")
        tree = weekly.git_text(self.root, "rev-parse", commit + "^{tree}")
        ready = dict(weekly.validate_candidate(self.root, commit, tag), status="ready",
                     base=self.base, tree=tree, cycle=cycle)
        state = self.root / ".git" / "collector"
        directory = state / "publication"
        daily.save(directory / "active.json", ready)
        daily.save(directory / "weekly.json", ready)
        branch = weekly.DATA_BRANCH + ready["version"] + "-" + tree[:12]
        pr = dict(number=3, headRefOid=commit, url="review/3", state="OPEN", headRefName=branch, baseRefName="main", isCrossRepository=False)
        settings = {daily.BASELINE: tag, daily.SWITCH: "true"}

        def query(root, *args):
            if args[0] == "api":
                return {"login": "tester"}
            if args[:2] == ("pr", "list"):
                return []
            self.assertEqual(args[:2], ("pr", "view"))
            return pr

        with (patch.object(daily, "baseline", return_value=tag),
              patch.object(weekly, "published", return_value={"isDraft": False}),
              patch.object(weekly, "gh_json", side_effect=query),
              patch.object(weekly, "command") as writer,
              patch.object(daily, "controls") as controls):
            # First attempt stops before pushing. The second pushes only to the
            # local bare repo. The third reuses it and stops after saving the PR.
            for expected_branch, expected_pr in ((False, False), (True, False), (True, True)):
                controls.side_effect = [settings] * (1 + int(expected_branch)) + [{}]
                self.assertEqual(daily.run(self.root, state, "2026-12-23", revision=cycle)["status"], "disabled")
                remote_head = weekly.git_text(self.root, "ls-remote", "--heads", "origin", weekly.DATA_BRANCH + "*")
                self.assertEqual(bool(remote_head), expected_branch)
                self.assertEqual(daily.load_json(directory / "active.json"), ready)
                self.assertEqual(daily.load_json(directory / "weekly.json")["status"],
                                 "submitted" if expected_pr else "ready")
                self.assertEqual(writer.call_count, int(expected_pr))
            self.assertEqual(writer.call_args.args[1:4], ("gh", "pr", "create"))
            controls.side_effect = None
            controls.return_value = settings
            with patch.object(daily, "public_check", return_value=False) as check:
                waiting = daily.run(self.root, state, "2026-12-24", revision=cycle)
                self.assertEqual(waiting["status"], "submitted")
                self.assertEqual(writer.call_count, 1)
                check.assert_called_once_with(self.root, commit, "pull_request", branch)
                check.return_value = True
                resumed = daily.run(self.root, state, "2026-12-24", revision=cycle)
            self.assertEqual(resumed["status"], "submitted")
            self.assertEqual(resumed["number"], 3)
            self.assertEqual(writer.call_count, 2)
            self.assertEqual(writer.call_args.args[1:5], ("gh", "pr", "merge", "3"))

    def test_daily_disable_before_tag_creation_or_push(self):
        commit = self.data_patch()
        tag, version = "0.15.0", "0.15.1"
        remote = self.root / ".git" / "remote.git"
        release.git(self.root, "init", "--bare", str(remote))
        release.git(self.root, "remote", "add", "origin", str(remote))
        release.git(self.root, "push", "origin", commit + ":refs/heads/main")
        state = self.root / ".git" / "receipts"
        state.mkdir()
        receipt = dict(weekly.validate_candidate(self.root, commit, tag), status="verified", pr=9)
        weekly.json_file(state / "publish.json", receipt)
        with (patch.object(weekly, "published", return_value={"isDraft": False}),
              patch.object(weekly, "command") as announce):
            for expected_local in (False, True):
                checks = iter([True, False] if expected_local else [False])
                result = weekly.publish(self.root, state, tag, expected=receipt, enabled=lambda: next(checks))
                self.assertEqual(result["status"], "disabled")
                self.assertEqual(bool(weekly.git_text(self.root, "tag", "--list", version)), expected_local)
                self.assertFalse(weekly.git_text(self.root, "ls-remote", "--tags", "origin", "refs/tags/" + version))
            announce.assert_not_called()

    def test_daily_restart_rejects_a_different_verified_journal(self):
        from tools import forever_publication as daily
        commit = self.data_patch()
        tag, cycle = "0.15.0", "c" * 40
        verified = dict(weekly.validate_candidate(self.root, commit, tag), status="verified", pr=9)
        state = self.root / ".git" / "collector"
        directory = state / "publication"
        active = dict(verified, cycle=cycle, held=[{"reason": "unavailable"}])
        daily.save(directory / "active.json", active)
        # Otherwise valid for the same tree and release. The active merge was a different PR.
        daily.save(directory / "publish.json", dict(verified, pr=10))
        release.git(self.root, "tag", verified["version"], commit)
        with (patch.object(weekly, "fetch_main", return_value=commit),
              patch.object(daily, "baseline", return_value=tag),
              patch.object(daily, "controls", return_value={daily.BASELINE: tag, daily.SWITCH: "true"}),
              patch.object(weekly, "gh_json", return_value={"login": "tester"}),
              patch.object(weekly, "newest_tag", return_value=verified["version"]),
              patch.object(weekly, "git_text", return_value=commit),
              patch.object(weekly, "published", side_effect=lambda root, v: {"isDraft": False}
                           if v == tag else None),
              patch.object(weekly, "command") as announce):
            with self.assertRaisesRegex(ValueError, "journal"):
                daily.run(self.root, state, "2026-12-23", revision=cycle)
            announce.assert_not_called()
            self.assertEqual(daily.load_json(directory / "active.json"), active)

    def test_ingestion_requires_matching_project_file_and_current_minor_notes(self):
        from tools import forever_publication as daily
        version = "0.15.1"
        listing = b'<a href="/wow/addons/big-bis-list/files/17">BigBiSList-0.15.1.zip</a>'
        file = (b'<div>BigBiSList-0.15.1.zip</div><h2>0.15.1 - 2026-11-18</h2><ul><li>New gear</li></ul>'
                b'<h2>0.15.0 - 2026-11-17</h2><ul><li>Old gear</li></ul>')
        notes = "## 0.15.1 - 2026-11-18\n- New gear\n## 0.15.0 - 2026-11-17\n- Old gear"
        with patch.object(daily.Capture, "get") as get:
            for invalid in (b'file="BigBiSList-0.15.1.zip"', listing.replace(b"big-bis-list", b"other"),
                            listing.replace(b"17", b"17?next=2"), listing.replace(b".zip", b".zip.old")):
                get.side_effect = [(invalid, {})]
                self.assertIsNone(daily.ingestion(self.root, version, notes))
            for invalid in (file.replace(b"New gear", b"Missing"), file.replace(b"0.15.0", b"0.14.0"),
                            file.replace(b".zip", b".zip.old"), file+b"<h2>0.14.1 - 2026-10-24</h2>"):
                get.side_effect = [(listing, {}), (invalid, {})]
                self.assertIsNone(daily.ingestion(self.root, version, notes))
            get.side_effect = [(listing, {"sha256": "list"}), (file, {"sha256": "detail"})]
            result = daily.ingestion(self.root, version, notes)
            self.assertEqual(result["file_id"], "17")
            self.assertEqual(result["file"]["sha256"], "detail")
            self.assertEqual(get.call_args.args[-1], daily.FILES.removesuffix("all")+"17")

    def test_daily_disable_between_tag_and_announcement_preserves_verified_cycle(self):
        from tools import forever_publication as daily
        commit = self.data_patch()
        tag, cycle = "0.15.0", "c" * 40
        state = self.root / ".git" / "collector"
        directory = state / "publication"
        verified = dict(weekly.validate_candidate(self.root, commit, tag), status="verified", pr=9)
        active = dict(verified, cycle=cycle, held=[{"reason": "unavailable"}])
        daily.save(directory / "active.json", active)
        daily.save(directory / "publish.json", verified)
        release.git(self.root, "tag", verified["version"], commit)
        settings = {daily.BASELINE: tag, daily.SWITCH: "true"}
        records = {tag: {"isDraft": False}}
        notes = release.blob(self.root, commit, "RELEASE_NOTES.md").decode()

        def published(root, version):
            if version == verified["version"] and not records.get(version):
                settings[daily.SWITCH] = "false"
            return records.get(version)

        def announce(root, *args):
            self.assertEqual(args[:4], ("gh", "release", "create", verified["version"]))
            records[verified["version"]] = dict(tagName=verified["version"], isDraft=False, body=notes)

        with (patch.object(weekly, "fetch_main", return_value=commit),
              patch.object(daily, "baseline", return_value=tag),
              patch.object(daily, "controls", side_effect=lambda root: settings.copy()),
              patch.object(weekly, "gh_json", return_value={"login": "tester"}),
              patch.object(weekly, "newest_tag", return_value=verified["version"]),
              patch.object(weekly, "git_text", return_value=commit),
              patch.object(daily, "public_check", return_value=False) as tag_check,
              patch.object(weekly, "published", side_effect=published) as lookup,
              patch.object(weekly, "command", side_effect=announce) as writer,
              patch.object(daily.Capture, "get", side_effect=[
                  (b"OtherBigBiSList-0.15.1.zip BigBiSList-0.15.1.zip.old", {}),
                  (b'<a href="/wow/addons/big-bis-list/files/17">BigBiSList-0.15.1.zip</a>', {"sha256": "list"}),
                  (b'<div>BigBiSList-0.15.1.zip</div><h2>0.15.1 - 2026-11-18</h2><li>Updated Forever gear.</li>',
                   {"sha256": "proof"})]) as observe):
            self.assertEqual(daily.run(self.root, state, "2026-12-23", revision=cycle)["status"], "verified")
            tag_check.assert_called_once_with(self.root, commit, "push", verified["version"])
            writer.assert_not_called()
            observe.assert_not_called()
            self.assertEqual(daily.load_json(directory / "active.json"), active)
            tag_check.return_value = True
            self.assertEqual(daily.run(self.root, state, "2026-12-23", revision=cycle)["status"], "disabled")
            writer.assert_not_called()
            observe.assert_not_called()
            self.assertEqual(daily.load_json(directory / "active.json"), active)
            settings[daily.SWITCH] = "true"
            lookup.side_effect = lambda root, version: records.get(version)
            for status in ("published", "ingested", "unchanged"):
                self.assertEqual(daily.run(self.root, state, "2026-12-24", revision=cycle)["status"], status)
            self.assertEqual(writer.call_count, 1)
            self.assertEqual(observe.call_count, 3)
            completed = daily.load_json(directory / "queue" / cycle / "complete.json")
            self.assertEqual(completed["cycle"], cycle)
            self.assertEqual(completed["held"], active["held"])
            self.assertEqual(completed["ingestion"]["file"], {"sha256": "proof"})

    def test_daily_disable_before_resuming_auto_merge(self):
        from tools import forever_publication as daily
        tag, commit, cycle = "0.15.0", "b" * 40, "c" * 40
        state = self.root / ".git" / "collector"
        active = state / "publication" / "active.json"
        submitted = dict(status="submitted", number=1, commit=commit, base=self.base, cycle=cycle)
        daily.save(active, submitted)
        settings = {daily.BASELINE: tag, daily.SWITCH: "true"}

        def query(root, *args):
            if args[0] == "api":
                return {"login": "tester"}
            settings.clear()
            return {"headRefOid": commit, "state": "OPEN", "autoMergeRequest": None}

        with (patch.object(weekly, "fetch_main", return_value=self.base),
              patch.object(daily, "baseline", return_value=tag),
              patch.object(daily, "controls", side_effect=lambda root: settings.copy()),
              patch.object(weekly, "gh_json", side_effect=query),
              patch.object(weekly, "command") as writer):
            self.assertEqual(daily.run(self.root, state, "2026-12-23", revision=cycle)["status"], "disabled")
            self.assertEqual(daily.load_json(active), submitted)
            writer.assert_not_called()

    def test_daily_release_recovery_verifies_merge_before_tagging(self):
        from unittest.mock import patch
        from tools import forever_publication as daily
        from tools.forever_discovery import save
        state = self.root / ".git" / "collector"
        directory = state / "publication"
        active = directory / "active.json"
        commit = self.data_patch()
        receipt = dict(status="submitted", number=4, commit=commit, version="0.15.1",
                       tree=weekly.git_text(self.root, "rev-parse", "HEAD^{tree}"))
        save(active, receipt)
        merge = {"state": "MERGED", "headRefOid": commit, "mergeCommit": {"oid": commit},
                 "headRefName": weekly.DATA_BRANCH + "0.15.1-" + receipt["tree"][:12], "baseRefName": "main", "isCrossRepository": False}
        with (patch.object(weekly, "fetch_main", return_value=commit),
              patch.object(daily, "baseline", return_value="0.15.0"),
              patch.object(daily, "controls", return_value={daily.BASELINE: "0.15.0", daily.SWITCH: "true"}),
              patch.object(weekly, "gh_json", side_effect=lambda root, *args: {"login": "tester"} if args[0]=="api" else merge),
              patch.object(daily, "public_check", return_value=True),
              patch.object(weekly, "verify_merge", return_value=dict(status="verified", commit=commit)) as verify,
              patch.object(weekly, "publish", side_effect=[ValueError("interruption"),
                           dict(status="published", version="0.15.1", commit=commit)]) as publish,
              patch.object(daily, "ingestion", return_value={"file_id": "17"})):
            with self.assertRaisesRegex(ValueError, "interruption"):
                daily.run(self.root, state, "2026-12-13")
            self.assertEqual(json.loads(active.read_text())["status"], "verified")
            result = daily.run(self.root, state, "2026-12-14")
            self.assertEqual(result["status"], "ingested")
            verify.assert_called_once()
            self.assertEqual(publish.call_count, 2)

    def test_two_frozen_cycles_resume_one_release_each_in_a_local_repository(self):
        """Use real Git trees, tags and journals. Simulate external providers and qualification."""
        import os
        from tools import forever_publication as daily
        from tools.generate_release_notes import parse_changelog, render_release_notes
        state = self.root / ".git" / "collector"
        remote = self.root / ".git" / "offline.git"
        self.enterContext(patch.dict(os.environ, GIT_ALLOW_PROTOCOL="file"))
        release.git(self.root, "init", "--bare", str(remote))
        release.git(self.root, "remote", "add", "origin", str(remote))
        release.git(self.root, "push", "origin", self.base + ":refs/heads/main")
        directory = state / "publication"
        tag = "0.15.0"
        daily.save(directory / "first-launch.json", {"tag": tag})
        previous = self.base
        route = dict(status="verified", phase="raid-1", method="quest", quest="First", sources=["fixture"])
        for quest in ("Second", "Third"):
            row = dict(name="Ring", identity="verified", recommendation=False, quality="rare", slot="Ring",
                       phase="raid-1", status="verified", routes=[route, dict(route, quest=quest)])
            self.write(daily.CATALOG, json.dumps({"items": {"123": row}}))
            revision = self.commit("Change the alternate quest")
            daily.freeze_cycle(self.root, directory, previous, revision, [])
            previous = revision

        tags = {tag: dict(isDraft=False, tagName=tag, body="Initial notes")}
        pulls, merges, gates, announced = {}, [], [], []
        active = {}
        checks = set()

        def query(root, *args):
            if args == ("api", "user"):
                return {"login": "tester"}
            if args[0] == "api":
                return pulls[int(args[1].split("/")[-1])]
            if args[:2] == ("run", "list"):
                sha = args[args.index("--commit") + 1]
                event = args[args.index("--event") + 1]
                if (sha, event) not in checks:
                    return []
                return [dict(headSha=sha, conclusion="success", headBranch=(
                    active["headRefName"] if event == "pull_request" else active["version"]))]
            if args[:2] == ("pr", "list"):
                return []
            self.assertEqual(args[:2], ("pr", "view"))
            return active

        def simulate(root, *args, **kwargs):
            if "tools.generate_lua" in args:
                catalog = daily.load_json(root / daily.CATALOG)
                quest = catalog["items"]["123"]["routes"][1]["quest"]
                (root / release.PAYLOAD).write_text(f'return "{quest}"\n', encoding="utf8")
            elif "tools.generate_release_notes" in args:
                history = parse_changelog((root / "CHANGELOG.md").read_text(encoding="utf8"))
                notes = render_release_notes(history, args[-1])
                (root / "RELEASE_NOTES.md").write_text(notes, encoding="utf8")
            elif args[:3] == ("gh", "pr", "create"):
                branch = args[args.index("--head") + 1]
                head = weekly.git_text(root, "ls-remote", "--heads", "origin", branch).split()[0]
                active.clear()
                active.update(number=len(pulls)+1, url="fixture", state="OPEN", headRefOid=head,
                              headRefName=branch, baseRefName="main", isCrossRepository=False,
                              version=branch.removeprefix(weekly.DATA_BRANCH).split("-")[0])
            elif args[:3] == ("gh", "pr", "merge"):
                head = active["headRefOid"]
                self.assertIn((head, "pull_request"), checks)
                self.assertEqual(args[-1], head)
                # A squash has a new commit ID and the exact tested tree.
                merge = weekly.git_text(root, *weekly.BOT, "commit-tree", head+"^{tree}",
                                        "-p", weekly.fetch_main(root), "-m", "Reviewed fixture")
                release.git(root, "push", "origin", merge + ":refs/heads/main")
                active.update(state="MERGED", mergeCommit=dict(oid=merge))
                pulls[active["number"]] = dict(number=active["number"], merged_at="fixture",
                    merge_commit_sha=merge, base=dict(ref="main"),
                    head=dict(ref=active["headRefName"], repo=dict(full_name=daily.REPO)), user=dict(login="tester"))
                merges.append(merge)
            elif args[:3] == ("gh", "release", "create"):
                version = args[3]
                self.assertIn((merges[-1], "push"), checks)
                self.assertNotIn(version, tags)
                tags[version] = dict(isDraft=False, tagName=version, body=Path(args[-1]).read_text(encoding="utf8"))
                announced.append(version)
                if len(announced) == 1:
                    raise OSError("lost acknowledgement")
            else:
                self.fail(f"Unexpected operation {args!r}")

        def gate(root, version, baseline, log):
            self.assertEqual(release.git(root, "status", "--porcelain"), b"")
            self.assertEqual(baseline, tag)
            gates.append((release.commit_id(root, "HEAD"), version))

        def run():
            return daily.run(self.root, state, "2026-11-19", revision=revision)["status"]

        with (patch.object(daily, "baseline", return_value=tag),
              patch.object(daily, "controls", return_value={daily.BASELINE: tag, daily.SWITCH: "true"}),
              patch.object(weekly, "gh_json", side_effect=query),
              patch.object(weekly, "published", side_effect=lambda root, version: tags.get(version)),
              patch.object(weekly, "command", side_effect=simulate),
              patch.object(weekly, "winner_gate", return_value={"ok": True}),
              patch.object(weekly, "run_gate", side_effect=gate),
              patch.object(daily, "ingestion", return_value={"file_id": "fixture"})):
            for i, quest in enumerate(("Second", "Third"), 1):
                version = f"0.15.{i}"
                self.assertEqual(run(), "submitted")
                self.assertEqual(len(merges), i-1)
                head = active["headRefOid"]
                checks.add((head, "pull_request"))
                self.assertEqual(run(), "submitted")
                self.assertEqual(run(), "verified")
                self.assertEqual(gates[-2:], [(head, version), (merges[-1], version)])
                self.assertEqual(release.tag_commit(self.root, version), merges[-1])
                self.assertIn(quest.encode(), release.blob(self.root, merges[-1], release.PAYLOAD))
                checks.add((merges[-1], "push"))
                if i == 1:
                    with self.assertRaisesRegex(OSError, "lost acknowledgement"):
                        run()
                self.assertEqual(run(), "followup" if i == 1 else "ingested")
            self.assertEqual(run(), "unchanged")
            self.assertEqual(announced, ["0.15.1", "0.15.2"])
            self.assertEqual(len(merges), 2)
            self.assertEqual(len(gates), 4)

    def test_publication_control_query_uses_supported_arguments(self):
        from unittest.mock import patch
        from tools import forever_publication as daily
        with patch.object(weekly, "gh_json", return_value=[{"name": "OTHER", "value": "ignored"},
                                                          {"name": daily.SWITCH, "value": "false"}]) as read:
            self.assertEqual(daily.controls(self.root), {daily.SWITCH: "false"})
            read.assert_called_once_with(self.root, "variable", "list", "--repo", daily.REPO, "--json", "name,value")
