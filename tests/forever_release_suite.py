"""Select Forever and shared release cases without running Anniversary data checks."""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import sys
import unittest

from tools.forever_regression import TimingThresholdMiss


SHARED_MODULES = frozenset({
    "test_project_io", "test_release_notes", "test_ui_widgets", "test_verify_plan_brief",
})

# These older modules use Anniversary data, fixtures or client entry points.
# Shared logic exercised inside them can be moved into a flavor-neutral case.
ANNIVERSARY_MODULES = frozenset({
    "test_acquisition_activities", "test_addon_runtime_lua", "test_addon_shell", "test_canonical_data",
    "test_catchup_evidence_integration", "test_druid_idol_audit", "test_guide_evidence", "test_manifest_coverage",
    "test_owned_comparison", "test_phase_enchant_alias_sources", "test_phase_enchants", "test_phase_gems",
    "test_phase_source_overrides", "test_planner_reason_labels", "test_progression_audit", "test_progression_data",
    "test_progression_runtime", "test_recommend_leveling", "test_recommendation_comparison", "test_reference_counts",
    "test_refresh_progression", "test_scrape_wowhead", "test_shared_item_refresh", "test_structured_sources",
    "test_ui_character_tracking", "test_ui_comparison", "test_ui_details", "test_ui_details_sources", "test_ui_integration",
    "test_ui_layout_regressions", "test_ui_models", "test_ui_owned_inventory", "test_ui_phase_selector",
    "test_ui_render_transactions", "test_ui_state",
})

FOREVER_IN_MIXED_MODULES = {
    "test_generator": {"test_forever_crafting_preserves_recipe_name_and_eligibility"},
    "test_release_metadata": {
        "test_changelog_history_and_generated_notes_match_fallback_version",
        "test_pkgmeta_and_publish_use_generated_notes",
        "test_changelog_policy_documents_source_generation_and_player_impact",
        "test_curseforge_ingestion_is_documented_as_automatic_only",
        "test_ci_runs_the_authoritative_full_release_gate_for_pull_requests_and_tags",
    },
}

ANNIVERSARY_IN_MIXED_MODULES = {
    "test_generator": {
        "test_generator_is_deterministic", "test_generated_lua_uses_bigbislist_globals",
        "test_compact_data_preserves_runtime_counts", "test_item_fallbacks_cover_recommendation_only_items",
        "test_item_fallbacks_preserve_acquisition_sources", "test_source_schema_preserves_vendor_detail_fields",
        "test_data_lua_is_current_after_generation",
    },
    "test_release_metadata": {"test_readme_generated_counts_match_canonical_validation_summary"},
}


def cases(suite):
    for test in suite:
        if isinstance(test, unittest.TestSuite):
            yield from cases(test)
        else:
            yield test


def select(tests_dir: Path) -> tuple[unittest.TestSuite, int]:
    # Some fixture modules are imported by basename, as in discover -s tests.
    if str(tests_dir) not in sys.path:
        sys.path.insert(0, str(tests_dir))
    loader = unittest.TestLoader()
    suite = unittest.TestSuite()
    outside_scope = 0
    for path in sorted(tests_dir.rglob("test_*.py")):
        module = ".".join(path.relative_to(tests_dir).with_suffix("").parts)
        if module in ANNIVERSARY_MODULES:
            outside_scope += 1
            continue
        known = (path.stem.startswith("test_forever") or module in SHARED_MODULES
                 or module in {"test_ui_gear_workflow", "test_addon_ui_static"})
        includes = FOREVER_IN_MIXED_MODULES.get(module)
        if not known and includes is None:
            raise ValueError(f"Declare the release scope of {path.name} in {Path(__file__).name}")
        loaded = list(cases(loader.loadTestsFromName(f"tests.{module}")))
        if loader.errors:
            raise ValueError("\n".join(loader.errors))
        if includes is not None:
            names = {test.id().rsplit(".", 1)[-1] for test in loaded}
            excluded = ANNIVERSARY_IN_MIXED_MODULES[module]
            if missing := names ^ (includes | excluded):
                raise ValueError(f"Review the release scope of {module}: {', '.join(sorted(missing))}")
            loaded = [test for test in loaded if test.id().rsplit(".", 1)[-1] in includes]
        suite.addTests(loaded)
    return suite, outside_scope


class ForeverReleaseResult(unittest.TextTestResult):
    def __init__(self, *args, local_prerelease=False):
        super().__init__(*args)
        self.local_prerelease = local_prerelease
        self.timing = []

    def record_timing(self, test, error):
        if error is None or error[0] is not TimingThresholdMiss:
            return False
        message = str(error[1])
        self.timing.append({"test": test.id(), "measurement": message})
        if self.local_prerelease:
            self.stream.writeln(f"DIAGNOSTIC {test.id()} {message}")
        return self.local_prerelease

    def addFailure(self, test, err):
        if not self.record_timing(test, err):
            super().addFailure(test, err)

    def addSubTest(self, test, subtest, err):
        super().addSubTest(test, subtest, None if self.record_timing(subtest, err) else err)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--list", action="store_true", help="show the exact selected test IDs")
    parser.add_argument("--receipt", type=Path, help="also emit the suite result for a partitioned run")
    parser.add_argument("--local-prerelease", action="store_true", help="report isolated numerical misses for local installation")
    args = parser.parse_args()
    os.environ["BBL_TEST_FLAVOR"] = "forever"
    try:
        suite, excluded = select(Path(__file__).parent)
    except ValueError as error:
        print(error, file=sys.stderr)
        return 1
    print(f"Forever release suite: {suite.countTestCases()} cases, {excluded} Anniversary-only modules outside scope", flush=True)
    if args.list:
        for test in cases(suite):
            print(test.id())
        return 0
    def result_class(*parameters):
        return ForeverReleaseResult(*parameters, local_prerelease=args.local_prerelease)
    result = unittest.TextTestRunner(verbosity=2, resultclass=result_class).run(suite)
    blocking = len(result.errors) + len(result.failures) - (0 if args.local_prerelease else len(result.timing))
    receipt = json.dumps({
        "tests": result.testsRun, "skipped": len(result.skipped), "blocking_failures": blocking,
        "timing": result.timing,
    }, sort_keys=True)
    if args.receipt:
        args.receipt.write_text(receipt + "\n", encoding="utf-8")
    print("Forever release suite timing disposition " + receipt)
    return int(not result.wasSuccessful())


if __name__ == "__main__":
    raise SystemExit(main())
