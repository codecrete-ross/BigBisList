import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

from tools import forever_discovery as discovery
from tools.forever_refresh_http import workspace_lock
from tests import test_forever_guide_performance as guide_tests


class ObservationTests(unittest.TestCase):
    def test_independent_routes_and_missing_evidence(self):
        route = dict(method="drop", activity="Hyjal", encounter="A", phase="raid-1", source="tracker", family="wowhead")
        copies = [route, dict(route, source="wowhead")]
        self.assertEqual(discovery.resolve_routes(copies)[0]["status"], "provisional")
        more = copies + [dict(route, family="observed", source="log")]
        self.assertEqual(discovery.resolve_routes(more)[0]["status"], "verified")
        self.assertEqual(len(discovery.resolve_routes(more + [dict(route, encounter="B")])), 2)
        old = dict(name="Token", status="verified", evidence={"sha256": "a"})
        self.assertEqual(discovery.reconcile(old, None, [], None), (old, "missing"))
        self.assertEqual(discovery.reconcile(old, {"name": "Other"}, [], None), (old, "conflicting"))
        changed = dict(name="Token", inventory_slot=None, quality="rare", evidence={"sha256": "b"})
        self.assertEqual(discovery.reconcile(old, changed, [], None), (old, "review"))

    def test_untrusted_input_and_lock(self):
        for name in ("|Hitem:1", "X\nY", "", "<tag>"):
            with self.assertRaises(ValueError):
                discovery.safe_name(name)
        self.assertEqual(discovery.relationships("/classic/item=1 /forever/item=2 /forever/spell=3"),
                         ["item/2", "spell/3"])
        with TemporaryDirectory() as tmp, workspace_lock(Path(tmp)):
            with self.assertRaises(RuntimeError), workspace_lock(Path(tmp)):
                self.fail()

    def test_pagination_and_retry(self):
        class Cache:
            def get(self, key, url):
                return b'/forever/item=456 <a href="?page=2">', {"url": url}
        pages = list(discovery.follow_pages(Cache(), "a", "https://example.test", limit=1))
        self.assertEqual(pages[0][0], {"item/456"})
        self.assertEqual(pages[-1][2], 1)
        resumed = list(discovery.follow_pages(Cache(), "a", "https://example.test", start=2))
        self.assertEqual(resumed[-1][2], 0)

    def test_retry_bound_to_qualified_destination(self):
        from tools.forever_collector import settled
        day = "2026-12-14"
        prior = dict(day=day, development=dict(status="integrated", base="a", commit="b"))
        self.assertTrue(settled(prior, day, "b"))
        for base in ("a", "c"):
            self.assertFalse(settled(prior, day, base))
        for trigger in ("retry", "audit_due", "failures"):
            self.assertFalse(settled({**prior, trigger: True}, day, "b"))
        prior["development"] = dict(status="unchanged", base="c")
        self.assertTrue(settled(prior, day, "c"))
        self.assertFalse(settled(prior, "2026-12-15", "c"))

    def test_guide_fallback_and_outfit_headings(self):
        from tools.forever_published_gear import wowhead_outfits
        with TemporaryDirectory() as tmp:
            root = Path(tmp)
            cache = root / "cache/endgame-guides"
            raw = b"/forever/item=44 /forever/quest=12 /classic/item=1"
            sha = discovery.digest(raw)
            discovery.save(cache / "fetch.json", {"publishers": {"Wowhead": {"a": {"source_content_digest": sha}}}})
            path = cache / "wowhead/responses" / sha
            path.parent.mkdir(parents=True)
            path.write_bytes(raw)
            self.assertEqual(discovery.guide_leads(root), ["item/44", "quest/12"])
            path.write_bytes(b"/forever/item=13")
            self.assertEqual(discovery.guide_leads(root), [])
        for label in ("Item", "Name", "Enchant"):
            markup = f"[table][tr][td]Slot[/td][td]{label}[/td][/tr][/table]"
            self.assertEqual(len(wowhead_outfits(markup, "")[1]), int(label != "Enchant"))

    def test_raid_claim_review_preserves_only_matching_pre_raid_advice(self):
        from tools.forever_weekly import raid_claim_review
        claim = dict(phase="PR", item=42, slot="Ring", bonuses=[1], order=1)
        page = dict(publisher="Wowhead", profile="Druid/Balance", claims=[claim])
        verified = {"sources": [page]}
        claims = [claim, dict(claim, bonuses=[2], order=2), dict(claim, phase="raid-1"),
                  dict(claim, item=43, order=4), dict(claim, item=44)]
        candidate = {"sources": [dict(page, claims=claims)]}
        held = raid_claim_review(candidate, verified, {"42", "43"})
        self.assertEqual([v["order"] for v in held], [2, 4])

    def test_missed_wednesday(self):
        from tools.forever_collector import cycle
        self.assertEqual(cycle("2026-12-17", {"day": "2026-12-15"}), {"missed": 1, "full": True})
        self.assertFalse(cycle("2026-12-18", {"day": "2026-12-17"})["full"])
        self.assertTrue(cycle("2026-12-18", {"day": "2026-12-17", "audit_due": True})["full"])
        with self.assertRaises(ValueError):
            cycle("2026-12-16", {"day": "2026-12-17"})

    def test_exact_promotion(self):
        row = dict(identity="verified", recommendation=False, name="Token", phase="raid-1", status="provisional", slot="Acquisition", quality="rare", routes=[])
        row["item_link"] = "item:123::::::1"
        catalog = {"items": {"123:1": row}}
        self.assertTrue(discovery.search_index(catalog)["123:1"][3])
        row["status"] = "verified"
        with self.assertRaises(ValueError):
            discovery.search_index(catalog)
        row["routes"].append({"status": "verified", "activity": "Test", "encounter": "Boss"})
        self.assertFalse(discovery.search_index(catalog)["123:1"][3])


class SearchTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        guide_tests.ForeverGuidePerformanceTests.setUpClass()
        cls.lua = guide_tests.ForeverGuidePerformanceTests.lua

    lua_run = guide_tests.ForeverGuidePerformanceTests.lua_run

    def warden_cases(self):
        # The guide already lists Ravus on both builds. Only the independent
        # discovery record promotes when the exact tooltip grant is captured.
        item = discovery.load_json(guide_tests.ADDON_DIR / discovery.CATALOG)["items"]["279034"]
        self.assertIs(item["recommendation"], False)
        verified = [r for r in item["routes"] if r["status"] == "verified"]
        self.assertTrue(any(r["status"] == "provisional" and r.get("encounter") == "Ravus and Darlissa"
                            and discovery.TRACKER in r["sources"] for r in item["routes"]))
        if verified:
            self.assertTrue(any(not r.get("activity") and r.get("encounter") == "Ravus" and r["method"] == "drop"
                                and discovery.TOOLTIP + "item/279034" in r["sources"] for r in verified))
        self.assertEqual(item["status"], "verified" if verified else "provisional")
        yield "packaged", "local confirmed = " + ("true" if verified else "false") + "\n"
        # Exercise the other snapshot in a fresh process without changing saved data.
        alternate = 'false, "item:279034", "Ravus"' if not verified else 'true'
        yield "alternate", f'''local confirmed = {"false" if verified else "true"}
BigBiSListData.runtime_indexes.discovery["279034"] = {{
    "Corrupted Gloves of the Warden", "Acquisition", "epic", {alternate}
}}
'''

    def test_native_tooltip(self):
        from tests.test_forever_tooltips import ForeverTooltipTests
        ForeverTooltipTests.setUpClass()
        for case, setup in self.warden_cases():
            with self.subTest(case=case):
                ForeverTooltipTests().lua_run(setup + """
showNative(GameTooltip, "item:279034"); H.settle()
includes(GameTooltip, "Wowhead · Drop · Ravus · Location unconfirmed")
excludes(GameTooltip, "Barrow Deeps")
excludes(GameTooltip, "Darlissa")
excludes(GameTooltip, "Guide rank")
if confirmed then excludes(GameTooltip, "Provisional")
else includes(GameTooltip, "Provisional") end
oneSection(GameTooltip)
""", full_catalog=True)
        ForeverTooltipTests().lua_run("""
showNative(GameTooltip, "item:10090"); H.settle()
excludes(GameTooltip, "Provisional")
local display = addon.ForeverItemDisplays
local compare = display.CompareItem
local calls = 0
function display:CompareItem(...)
    calls = calls + 1
    return compare(self, ...)
end
BigBiSListData.runtime_indexes.discovery["272409"] = {"Ring of Awareness", "Ring", "rare", true}
showNative(GameTooltip, "item:272409"); H.settle()
includes(GameTooltip, "Provisional"); oneSection(GameTooltip)
assert(calls > 0, "A provisional route hid independently verified Ring of Awareness stats")
includes(GameTooltip, "vs Best owned")
excludes(GameTooltip, "Guide rank")
excludes(GameTooltip, "A comparison requires")
calls = 0
ui.frame = owner
showNative(GameTooltip, "item:10090"); H.settle()
calls = 0
showNative(GameTooltip, "item:272409"); H.settle()
assert(calls == 0, "A passive discovery row scored a comparison")
ui.frame = nil
local facts = rating:GetCatalog(BigBiSListData.stat_rank).items["272409"]
facts.unreadable_effects = true
showNative(ItemRefTooltip, "item:272409"); H.settle()
includes(ItemRefTooltip, "Provisional"); oneSection(ItemRefTooltip)
includes(ItemRefTooltip, "A comparison requires")
assert(calls == 0, "Missing effect evidence enabled a provisional verdict")
""", full_catalog=True)

    def test_search(self):
        setup = guide_tests.SETUP.replace("local level, worn = 49", "local level, worn = 60", 1)
        for case, fixture in self.warden_cases():
            with self.subTest(case=case):
                self.lua_run(fixture + r"""
addon:SetContentMode("endgame")
addon:SetSelection("Paladin", "Retribution", "PR", "By Slot")
ui:Open(); H.settle()
local function lookup(text, id, confirmed)
    local input = ui.searchBox
    input:SetFocus()
    input:SetText(text)
    input:GetScript("OnTextChanged")(input, true)
    input:GetScript("OnEnterPressed")(input)
    H.settle()
    assert(#H.errors == 0, table.concat(H.errors, "\n"))
    local result
    for _,entry in ipairs(ui.renderModel.entries) do
        local row = entry.data
        if row and row.item_id == id then
            assert(not result, "duplicate discovery")
            assert(row.catalogOnly and not row.published_pick and not row.stat_rank and not row.slotRank)
            assert(row.discoveryPending == (not confirmed), "wrong source state on " .. text)
            result = row
        end
    end
    assert(result, "missing " .. text)
    return result
end
for _, query in ipairs({"279034", "Corrupted Gloves of the Warden", "item:279034"}) do
    local row = lookup(query, 279034, confirmed)
    assert(row.stat_identity == "279034" and row.slot == "Acquisition")
    assert(not addon:RaidConfirmed(row.stat_identity), "token counted as equipment")
    if confirmed then assert(row.discoveryRoute == "Ravus", tostring(row.discoveryRoute))
    else assert(not row.discoveryRoute) end
    if query == "item:279034" then
        ui:ShowInspectorFor(279034, row, "phase"); H.settle()
        local acquisition, provisional, unknown = false, false, false
        for _, block in ipairs(ui.detailsWidgetPools.text) do
            if block:IsShown() then
                local title, body = block.title:GetText(), block.body:GetText()
                if title == "Acquisition" or title == "Source details" then
                    assert(not body:find("Barrow Deeps", 1, true) and not body:find("Darlissa", 1, true), body)
                    if title == "Acquisition" then acquisition = body:find("Ravus", 1, true) end
                    unknown = unknown or body:find("Location unconfirmed", 1, true)
                elseif title == "Provisional" then provisional = true end
            end
        end
        assert(acquisition and unknown and provisional == (not confirmed), "wrong Details state")
    end
end
local records = BigBiSListData.runtime_indexes.discovery
records["279034:1"] = {"Variant test", "Head", "rare", true, "item:279034::::::1"}
local variant = lookup("item:279034::::::1", 279034)
assert(variant.stat_identity == "279034:1" and not variant.discoveryRoute)
records["279034:1"] = nil
assert(lookup("272403", 272403, true).discoveryRoute:find("Ancient of Decay", 1, true))
local item = lookup("278253", 278253, true)
ui:ShowInspectorFor(278253, item, "phase"); H.settle()
local known = ui.detailsWidgetPools.text[1]
assert(known:IsShown() and known.title:GetText()=="Acquisition")
assert(known.body:GetText():find("Ancient of Decay",1,true))
local pending = lookup("279025", 279025)
ui:ShowInspectorFor(279025, pending, "phase"); H.settle()
local block = ui.detailsWidgetPools.text[1]
assert(block:IsShown() and block.title:GetText() == "Provisional")
assert(block.body:GetText():find("unconfirmed", 1, true))
local model = ui.renderModel
for _ = 1, 30 do H.tick() end
assert(ui.renderModel == model and not rating.work)

""", setup)


class IntegrationTests(unittest.TestCase):
    def test_only_source_receipts_can_be_ignored(self):
        from tools import forever_collector as collector
        from tools.project import ROOT, load_json
        prior = load_json(ROOT / discovery.CATALOG)
        identity, row = next(iter(prior["items"].items()))
        updated = dict(row, evidence={"sha256": "b" * 64})
        refresh = dict(prior, source_revisions={}, items={**prior["items"], identity: updated})
        with TemporaryDirectory() as tmp:
            folder = Path(tmp)

            def status(candidate):
                return collector.candidate(ROOT, folder, folder, "current", candidate)["status"]

            self.assertEqual(status(refresh), "unchanged")
            self.assertEqual(updated["evidence"]["sha256"], "b" * 64)
            for field, change in (("routes", [{"method": "drop"}]), ("effects", "revised"),
                                  ("phase", "new-phase"), ("statistics", "updated")):
                items = {**refresh["items"], identity: dict(updated, **{field: change})}
                self.assertEqual(status(dict(refresh, items=items)), "qualification adapters required")
            self.assertEqual(status(dict(refresh, progression={})), "qualification adapters required")
            (folder / "verified.patch").write_text("verified change")
            discovery.save(folder / "started.json", {"base": "current"})
            self.assertEqual(status(refresh), "qualification adapters required")

    def test_development_changes_require_source_success_without_windows(self):
        import subprocess
        from unittest.mock import patch
        from tools import forever_collector as collector
        from tools.project import ROOT, load_json
        base, commit = "1" * 40, "2" * 40
        catalog = load_json(ROOT / discovery.CATALOG)
        catalog["items"].pop(next(iter(catalog["items"])))
        for exit_code in (0, 1):
            with self.subTest(exit_code=exit_code), TemporaryDirectory() as tmp:
                folder = Path(tmp)
                hooks = folder / "hooks"
                hooks.mkdir()
                for name in ("stage", "local", "after-mac", "hosted"):
                    (hooks / (name + ".sh")).touch()
                with (patch.object(collector.weekly, "checkout", return_value=folder),
                      patch.object(collector.weekly, "command"),
                      patch.object(collector.weekly, "git_text", side_effect=["tree", ""]),
                      patch.object(collector.release, "git", return_value=b"changed") as git,
                      patch.object(collector.release, "commit_id", return_value=commit),
                      patch.object(collector.release, "changed_paths", return_value={"PublishedGearForever.lua"}),
                      patch.object(collector, "destination", return_value=base),
                      patch.object(collector.subprocess, "run",
                                   return_value=subprocess.CompletedProcess(["test"], exit_code)) as run):
                    if exit_code:
                        with self.assertRaises(subprocess.CalledProcessError):
                            collector.candidate(ROOT, folder, folder, base, catalog)
                    else:
                        result = collector.candidate(ROOT, folder, folder, base, catalog)
                        self.assertEqual(result["status"], "integrated")
                    self.assertIn("--defer-windows", run.call_args.args[0])
                    self.assertIn(commit, run.call_args.args[0])
                    pushed = [call for call in git.call_args_list if call.args[-1] == commit + ":" + collector.REF]
                    self.assertEqual(len(pushed), int(exit_code == 0))

    def test_unchanged_and_moving_destination(self):
        from unittest.mock import patch
        from tools import forever_collector as collector
        from tools.project import ROOT, load_json
        catalog = load_json(ROOT / discovery.CATALOG)
        with TemporaryDirectory() as tmp:
            folder = Path(tmp)
            sha = collector.release.commit_id(ROOT, "HEAD")
            self.assertEqual(collector.candidate(ROOT, folder, folder, sha, catalog)["status"], "unchanged")
            new = "1" * 40
            with (patch.object(collector, "destination", side_effect=[sha, new]),
                  patch.object(collector, "candidate", side_effect=[{"status": "advanced"},
                               {"status": "integrated", "base": new}]) as check,
                  patch.object(collector.release, "git"),
                  patch.object(collector.release, "is_ancestor", return_value=True),
                  patch.object(collector.release, "commit_id", return_value=sha),
                  patch.object(collector.release, "changed_paths", return_value=set()),
                  patch.object(collector.weekly, "checkout", return_value=ROOT),
                  patch.object(collector, "collect", return_value=(catalog, {})) as collect):
                result = collector.integrate(folder, folder, sha, catalog, "2026-12-13")
                self.assertEqual(result["base"], new)
                self.assertEqual(check.call_count, 2)
                self.assertFalse(collect.call_args.args[3])

    def test_effect_failure_cannot_skip_guides_or_winners(self):
        from unittest.mock import patch
        from tools import forever_collector as collector
        with TemporaryDirectory() as tmp:
            state = Path(tmp)
            with (patch.object(collector.weekly, "effect_review", side_effect=ValueError("offline")),
                  patch.object(collector.weekly, "guide_intake", return_value={"changed": []}) as guides,
                  patch.object(collector.weekly, "winner_gate", return_value={"ok": True}) as winners,
                  patch.object(collector.weekly, "command", side_effect=OSError("interrupted"))):
                results = collector.independent(state, state, state, "2026-12-16", True, True)
                self.assertTrue(results["effects"]["failed"] and results["availability"]["failed"])
                winners.assert_called_once()
                guides.assert_called_once()

    def test_malformed_cached_response_and_hotfix(self):
        with TemporaryDirectory() as tmp:
            state = Path(tmp)
            cache = discovery.Capture(state, False)
            (state / "1").write_bytes(b"stale")
            (state / "1.meta").write_text('{"url":"test","sha256":"bad"}')
            with self.assertRaises(FileNotFoundError):
                cache.get("1", "test")
            url = discovery.TOOLTIP + "item/1"
            def observe(stat):
                raw = ('{"name":"Test","tooltip":"<b>Test</b><br>+' + str(stat) + ' Strength"}').encode()
                return discovery.observe("item/1", raw, dict(url=url, sha256=discovery.digest(raw), build="same"))
            self.assertNotEqual(observe(5)["detail_digest"], observe(6)["detail_digest"])
            self.assertNotIn("phase", observe(5)["item_stats"])
