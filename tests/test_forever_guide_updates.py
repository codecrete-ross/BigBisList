"""Offline cycle fixtures. No provider, remote, activation or upload calls."""
from copy import deepcopy
from pathlib import Path, PureWindowsPath
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

from tools import forever_guide_updates as updates, forever_release as release
from tools import forever_raid_guides as raid
from tools.forever_published_gear import check_claim_positions
from tools.project import ROOT, load_json


class SemanticChanges(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.before = raid.read_snapshot()
        cls.profile = "Paladin/Holy"
        cls.original = cls.before["profiles"][cls.profile]["Wowhead"]

    def observe(self, page):
        incoming = {"phase": "raid-1", "profiles": {self.profile: {"Wowhead": page}}}
        return updates.merge_raid(self.before, incoming, ROOT)

    def test_grade_only_and_failed_neighbor(self):
        page = deepcopy(self.original)
        row = next(r for r in page["claims"] if r["kind"] == "ranked")
        changed = "Great" if row["grade"] != "Great" else "Good"
        row["grade"] = changed
        page["sections"] = raid.section_manifest(page)
        doc, held = self.observe(page)
        self.assertEqual(len(held), 83)
        compiled = raid.compile_guides(doc)
        target = compiled["profiles"][self.profile]["Wowhead"]
        self.assertEqual(next(r["grade"] for r in target["claims"] if r["kind"]=="ranked"), changed)
        self.assertEqual(doc["profiles"][self.profile]["Method"], self.before["profiles"][self.profile]["Method"])
        self.assertNotEqual(updates.semantic(updates.RAID, doc), updates.semantic(updates.RAID, self.before))

    def test_outfit_metadata_and_numbered_pieces_remain_together(self):
        profile,publisher,page = next((key,pub,p) for key,providers in self.before["profiles"].items()
                                      for pub,p in providers.items() if len(p["outfits"])>1)
        incoming = deepcopy(page)
        incoming["sections"] = raid.section_manifest(incoming)
        incoming["outfits"].reverse()
        incoming["outfits"][0]["name"] = "Six piece configuration"
        observed = {"profiles":{profile:{publisher:incoming}}}
        self.assertTrue(raid.compare_sections(self.before, observed)["changed"])
        doc, _ = updates.merge_raid(self.before,observed,ROOT)
        compiled = raid.compile_guides(doc)["profiles"][profile][publisher]
        self.assertEqual(compiled["outfits"][0]["name"],"Six piece configuration")
        self.assertEqual(compiled["outfits"][0]["number"],page["outfits"][-1]["number"])
        self.assertEqual(doc["profiles"][profile][publisher]["claims"],page["claims"])
        incoming["outfits"][0]["number"] = 9999
        doc, holds = updates.merge_raid(self.before,observed,ROOT)
        self.assertEqual(doc,self.before)
        self.assertTrue(any("outfit references" in h["reason"] for h in holds))

    def test_ambiguous_removal_retains_section_while_another_changes(self):
        page = deepcopy(self.original)
        first, second = [next(r for r in page["claims"] if r["slot"] == slot and r["kind"] == "ranked")
                         for slot in ("Head", "Chest")]
        page["claims"].remove(first)
        second["grade"] = "Good" if second["grade"] != "Good" else "Great"
        page["sections"] = raid.section_manifest(page)
        doc, held = self.observe(page)
        changed = doc["profiles"][self.profile]["Wowhead"]
        self.assertIn(first, changed["claims"])
        self.assertIn(second, changed["claims"])
        self.assertTrue(any("identity" in h["reason"] for h in held))
        self.assertTrue(all(h.get("retry") for h in held))
        raid.compile_guides(doc)

    def test_evidence_only_and_unverified_link(self):
        page = deepcopy(self.original)
        page["revision"] = "date only"
        page["body"] = "unrelated markup"
        doc, _ = self.observe(page)
        self.assertEqual(doc, self.before)
        row = next(r for r in page["claims"] if r["kind"] == "ranked")
        row["link"] = "item:226997" if row["item"] != 226997 else "item:226998"
        page["sections"] = raid.section_manifest(page)
        doc, held = self.observe(page)
        self.assertEqual(doc, self.before)
        self.assertTrue(any("identity" in h["reason"] for h in held))

    def test_order_source_condition_and_enhancement(self):
        for field, value in (("order", 25), ("conditions", ["Six pieces"]),
                             ("route", {"links": [["quest", 9002, "Saving the Best for Last"]]})):
            page = deepcopy(self.original)
            page["claims"][0][field] = value
            self.assertNotEqual(updates.visible(page), updates.visible(self.original))
        page = deepcopy(self.original)
        page["claims"][0], page["claims"][1] = page["claims"][1], page["claims"][0]
        self.assertNotEqual(updates.visible(page), updates.visible(self.original))
        before = {"sections":[{"heading":"Enchants", "tables":[{"rows":[[{"links":[{"id":1},{"id":2}]}]]}]}]}
        after = deepcopy(before)
        after["sections"][0]["tables"][0]["rows"][0][0]["links"].reverse()
        self.assertNotEqual(updates.visible(before), updates.visible(after))
        after = deepcopy(before)
        after["sections"][0]["tables"][0]["rows"][0][0]["text_digest"] = "noise"
        self.assertEqual(updates.visible(before), updates.visible(after))

    def test_pre_raid_and_branch_pin(self):
        before = load_json(ROOT / updates.PRE)
        index, ordinal = next((i, j) for i, source in enumerate(before["sources"])
                              if source["publisher"] == "Wowhead" for j, claim in enumerate(source["claims"])
                              if claim["kind"] == "ranked")
        page = deepcopy(before["sources"][index])
        row = page["claims"][ordinal]
        row["grade"] = "Great" if row["grade"] != "Great" else "Good"
        merged, _ = updates.merge_pre(before, {"sources": [page]}, ROOT)
        self.assertNotEqual(before, merged)
        expected = deepcopy(before)
        expected["sources"][index]["claims"][ordinal]["grade"] = row["grade"]
        self.assertEqual(merged, expected)
        with TemporaryDirectory() as folder:
            out = Path(folder)
            updates.save(out / "guide-delta.json", {"base": "a", "inputs": {updates.PRE:merged}})
            with self.assertRaisesRegex(ValueError, "repin"):
                updates.read_delta(out, "b")

    def test_pre_raid_partial_merge_preserves_ordinals(self):
        def claim(item, order, slot="Legs", grade="Great"):
            return dict(item=item, order=order, slot=slot, grade=grade, kind="ranked",
                        phase="PR", positions=[7 if slot == "Legs" else 1])

        prior = dict(profile="Priest/Discipline", publisher="Wowhead", url="fixture",
                     revision="old", claims=[claim(18386, 1), claim(11841, 2, grade="Good"),
                                             claim(1, 3, "Head")])
        observed = dict(prior, revision="new", claims=[claim(11841, 3), claim(18386, 4),
                                                       claim(2, 5, "Head")])
        held = []
        merged = updates.merge_sections(prior, observed, held, tier=False)
        self.assertEqual(merged["claims"], [claim(11841, 1), claim(18386, 2), claim(1, 3, "Head")])
        check_claim_positions(merged)
        self.assertEqual(len(held), 1)
        self.assertEqual(observed["claims"][0]["order"], 3)
        self.assertEqual(updates.merge_sections(merged, observed, [], tier=False), merged)
        offset = deepcopy(prior)
        for row in offset["claims"]:
            row["order"] += 100
        self.assertIs(updates.merge_sections(prior, offset, [], tier=False), prior)
        baseline = {"sources": [prior]}
        live = deepcopy(baseline)
        updates.publication_input(updates.PRE, live, baseline, {"sources": [merged]}, [])
        self.assertEqual(live["sources"][0]["claims"], merged["claims"])

    def test_partial_revisions_survive_publication_and_clear_when_replaced(self):
        def claim(item, slot, order, grade):
            return dict(item=item, order=order, slot=slot, grade=grade, kind="ranked",
                        phase="PR", positions=[{"Head":1,"Chest":5,"Legs":7}[slot]])

        initial=dict(profile="Paladin/Holy",publisher="Wowhead",url="fixture",revision="first",claims=[
            claim(101,"Head",1,"Good"),claim(102,"Chest",2,"Good"),claim(103,"Legs",3,"Good")])
        second=deepcopy(initial)
        second["revision"]="second"
        second["claims"][0]["grade"]="Great"
        second["claims"][1]["item"]=202
        held=[]
        mixed=updates.merge_sections(initial,second,held,tier=False)
        self.assertEqual(len(held),1)
        self.assertEqual(mixed["revision"],"first")
        self.assertEqual(mixed["section_revisions"],{"/ranked/Head/":"second"})
        self.assertEqual(mixed["claims"][1:],initial["claims"][1:])
        for concurrent in (False,True):
            main=deepcopy(initial)
            if concurrent:
                main["claims"][2]["grade"]="Option"
            current={"sources":[main]}
            blocked=[]
            updates.publication_input(updates.PRE,current,{"sources":[initial]},{"sources":[mixed]},blocked)
            self.assertEqual(blocked,[])
            self.assertEqual(main["claims"][0],second["claims"][0])
            self.assertEqual(main.get("section_revisions"),mixed["section_revisions"])
            self.assertEqual(main["claims"][2]["grade"],"Option" if concurrent else "Good")
            copy=deepcopy(current)
            updates.publication_input(updates.PRE,current,{"sources":[initial]},{"sources":[mixed]},blocked)
            self.assertEqual(current,copy)

        refreshed=deepcopy(initial)
        refreshed["revision"]="third"
        refreshed["claims"][0]["grade"]="BiS"
        merged=updates.merge_sections(mixed,refreshed,[],tier=False)
        self.assertEqual(merged["revision"],"third")
        self.assertNotIn("section_revisions",merged)
        self.assertEqual(initial["claims"][0]["grade"],"Good")

    def test_final_pre_raid_claim_positions_are_exact(self):
        for orders in ((1, 1), (1, 3), (2, 1), (True, 2)):
            with self.subTest(orders=orders), self.assertRaisesRegex(ValueError, "claim order"):
                check_claim_positions(dict(profile="Fixture", claims=[{"order": n} for n in orders]))

    def test_release_scope_is_positive(self):
        for path in (updates.PRE, updates.RAID, updates.ENHANCE, release.CANONICAL+"enhancements.json"):
            self.assertTrue(release.allowed_data(path), path)
        for key, module in ((updates.PRE, updates.guides), (updates.RAID, updates.raid),
                            (updates.ENHANCE, updates.enhancements)):
            windows = PureWindowsPath(module.SNAPSHOT)
            self.assertEqual(key, windows.as_posix())
            self.assertFalse(release.allowed_data(str(windows)))
        self.assertIn("EnhancementsForever.lua", release.PAYLOADS)
        for path in ("new_policy", "enhancement_review", "published_gear", "attribute_conversions",
                     "acquisition_reviews", "raid_progression", "runtime_compatibility", "leveling_rules"):
            self.assertFalse(release.allowed_data(release.CANONICAL+path+".json"), path)
        self.assertFalse(release.allowed_data("data/raw/forever-guides/private.json"))
        self.assertFalse(release.allowed_data("data/raw/wowhead/forever/../other.json"))

    def test_reordered_rings_and_preserved_neighbor_sections(self):
        profile = "Paladin/Protection"
        page = deepcopy(self.before["profiles"][profile]["Wowhead"])
        rings = [r for r in page["claims"] if r["slot"]=="Ring" and r.get("outfit")==1]
        self.assertEqual(len(rings),2)
        # Each physical copy, order and position are independently checked.
        a,b = rings
        for field in ("order","positions"):
            a[field],b[field] = b[field],a[field]
        page["sections"] = raid.section_manifest(page)
        current, held = updates.merge_raid(self.before,{"profiles":{profile:{"Wowhead":page}}},ROOT)
        self.assertEqual(len(held),83)
        self.assertEqual(page["claims"],current["profiles"][profile]["Wowhead"]["claims"])
        self.assertNotEqual(updates.semantic(updates.RAID,self.before),updates.semantic(updates.RAID,current))

    def test_no_release_for_changed_proof_only(self):
        from tools.forever_publication import change_notes
        evidence = dict(name="Cloth",sha256="a"*64,facts=[dict(method="drop",name="Spider")])
        prior = {"items":{},"assertions":{"1":evidence}}
        newer = deepcopy(prior)
        newer["assertions"]["1"]["sha256"] = "b"*64
        self.assertFalse(change_notes(prior,newer))
        newer["assertions"]["1"]["facts"][0]["name"] = "Beetle"
        self.assertTrue(change_notes(prior,newer))

    def test_secondary_route_after_evidence_only_cycle(self):
        import json
        from tools import forever_publication as public
        grant = dict(status="verified", phase="raid-1", method="quest", quest="First", sources=["a"])
        item = dict(name="Ring", identity="verified", recommendation=False, quality="rare", slot="Ring",
                    phase="raid-1", status="verified", routes=[grant, dict(grant, quest="Second")])
        assertion = dict(name="Stone", slot="Other", quality="rare", sha256="a"*64,
                         facts=[dict(method="drop", name="Spider")])
        main = {"items":{"123":item}, "assertions":{"456":assertion}}
        proof = deepcopy(main)
        proof["items"]["123"]["routes"][1]["sources"] = ["b"]
        proof["assertions"]["456"]["sha256"] = "b"*64
        self.assertFalse(public.change_notes(main, proof))
        changed = deepcopy(proof)
        changed["items"]["123"]["routes"][1]["quest"] = "Third"
        self.assertTrue(public.change_notes(proof, changed))
        for field in ("unlock", "requirement"):
            alternative = deepcopy(proof)
            alternative["items"]["123"]["routes"][1][field] = "Attunement"
            self.assertTrue(public.change_notes(proof, alternative))
        missing = deepcopy(proof)
        missing["items"]["123"]["routes"][1]["sources"] = []
        self.assertTrue(public.change_notes(proof, missing))
        changed["assertions"]["456"]["quality"] = "epic"
        self.assertTrue(public.change_notes({"items":{}, "assertions":proof["assertions"]},
                                            {"items":{}, "assertions":changed["assertions"]}))
        snapshots = dict(main=main, proof=proof, changed=changed)
        cycle = dict(base="proof", commit="changed")
        with patch.object(release, "blob", side_effect=lambda root, rev, path: json.dumps(snapshots[rev]).encode()):
            held = []
            self.assertEqual(public.published_catalog(ROOT, "main", cycle, held), changed)
            self.assertFalse(held)
            item["routes"][1]["quest"] = "Conflicting edit"
            result = public.published_catalog(ROOT, "main", cycle, held)
            self.assertEqual([r["identity"] for r in held], ["123"])
            self.assertEqual(result["items"]["123"], item)
            self.assertEqual(result["assertions"], changed["assertions"])

    def test_unchanged_id_source_flows_through_collector_and_publication(self):
        import json
        from tools import forever_publication as public, forever_collector as collector
        page = deepcopy(self.original)
        row = next(r for r in page["claims"] if r["kind"]=="ranked" and r.get("route"))
        row["route"] = {"links":[["quest",713,"New quest"]],"facts":[dict(method="quest",entity=713,name="New quest")]}
        page["sections"] = raid.section_manifest(page)
        with TemporaryDirectory() as directory:
            run = Path(directory)
            updates.save(run / "raid-candidate.json",{"profiles":{self.profile:{"Wowhead":page}}})
            report = updates.stage(ROOT,run,run,{"raid_guides":{"changed":[self.profile]}}, "first")
            self.assertEqual(report["inputs"],[updates.RAID])
            checked = updates.read_delta(run,"first")
            self.assertEqual(collector.candidate(ROOT,run,run,"first",load_json(ROOT/collector.CATALOG))["status"],
                             "qualification adapters required")
            with self.assertRaisesRegex(ValueError,"repin"):
                collector.candidate(ROOT,run,run,"next",load_json(ROOT/collector.CATALOG))
            def blob(root,sha,name):
                return json.dumps(checked[name]).encode() if name in checked and sha=="integration" else (root/name).read_bytes()
            with patch.object(release,"blob",side_effect=blob):
                cycle = dict(inputs=[updates.RAID],base="first",commit="integration")
                self.assertEqual(public.guide_changes(ROOT,"main",cycle,[]),checked)
                self.assertFalse(public.guide_changes(ROOT,"integration",cycle,[]))

    def test_release_replays_only_changed_sections_on_main(self):
        current,base,after = (deepcopy(self.before) for _ in range(3))
        def row(data,slot):
            return next(r for r in data["profiles"][self.profile]["Wowhead"]["claims"]
                        if r["kind"]=="ranked" and r["slot"]==slot)
        for doc in (base,after):
            row(doc,"Head")["grade"]="Unrelated development change"
        row(current,"Chest")["grade"]="Published correction"
        row(after,"Chest")["grade"]="Conflicting edit"
        row(after,"Back")["grade"]="Great"
        held = []
        output = updates.publication_input(updates.RAID,current,base,after,held)
        self.assertEqual(row(output,"Head"),row(self.before,"Head"))
        self.assertEqual(row(output,"Chest")["grade"],"Published correction")
        self.assertEqual(row(output,"Back")["grade"],"Great")
        self.assertEqual(len(held),1)
        raid.compile_guides(output)

    def test_availability_outlives_crash_and_waits_for_prior_ingestion(self):
        import json
        from tools import forever_publication as public
        first,second = "a"*40,"b"*40
        parents = {first:"0"*40,second:first}
        def git(root,*args):
            return parents[args[-1]]
        def ancestor(root,old,new):
            return old==new or (old,new)==(first,second)
        with TemporaryDirectory() as directory, patch.object(public.weekly,"git_text",side_effect=git), \
                patch.object(release,"is_ancestor",side_effect=ancestor), \
                patch.object(release,"blob",return_value=b'{"name":"frozen"}'):
            folder = Path(directory)
            updates.save(folder/"first-launch.json",dict(tag="0.16.0"))
            report = {"staged_snapshots":[dict(file="snapshots/a.json",target=release.CANONICAL+"guide_routes.json")]}
            public.freeze_cycle(ROOT,folder,parents[first],first,[updates.RAID])
            public.freeze_cycle(ROOT,folder,parents[second],second,[],report)
            self.assertIsNone(public.pending_cycle(ROOT,folder,"0"*40,"0.16.0"))
            self.assertEqual(public.pending_cycle(ROOT,folder,second,"0.16.0")["commit"],first)
            report["staged_snapshots"].clear()
            updates.save(folder/"queue"/first/"complete.json",dict(status="ingested"))
            self.assertEqual(public.pending_cycle(ROOT,folder,second,"0.16.0")["commit"],second)
            self.assertEqual(load_json(folder/"queue"/second/"snapshots/a.json"),{"name":"frozen"})
            updates.save(folder/"queue"/second/"integration.json",report)
            with self.assertRaisesRegex(ValueError,"changed"):
                public.pending_cycle(ROOT,folder,second,"0.16.0")

    def test_replay_ready_and_submitted_checkpoints(self):
        from tools import forever_publication as daily
        commit, tag, head = "a"*40, "0.16.0", "b"*40
        ready = dict(status="ready", tree="tree", base=head, cycle=commit, commit="c"*40, version="0.16.1")
        submitted = dict(ready, status="submitted", number=1)
        pr = dict(headRefOid=ready["commit"], state="OPEN", autoMergeRequest={"enabled":True},
                  headRefName=daily.weekly.DATA_BRANCH+"0.16.1-tree", baseRefName="main", isCrossRepository=False)
        for interrupted in (False, True):
            with (TemporaryDirectory() as temp,
                  patch.object(daily.weekly,"fetch_main",return_value=head),
                  patch.object(daily,"baseline",return_value=tag),
                  patch.object(daily,"controls",return_value={daily.BASELINE:tag,daily.SWITCH:"true"}),
                  patch.object(daily,"public_check",return_value=True),
                  patch.object(daily.weekly,"gh_json",side_effect=[{"login":"tester"},pr]*2),
                  patch.object(daily.weekly,"submit",return_value=dict(submitted)) as submit):
                directory = Path(temp)/"publication"
                updates.save(directory/"active.json",ready)
                updates.save(directory/"weekly.json",submitted if interrupted else ready)
                for _ in range(2):
                    result = daily.run(ROOT,Path(temp),"2026-12-23",revision=commit)
                    self.assertEqual(result,submitted)
                    self.assertEqual(load_json(directory/"active.json"),submitted)
                self.assertEqual(submit.call_count, int(not interrupted))

    def test_replay_snapshot_conflict_keeps_independent_evidence(self):
        from tools import forever_publication as daily
        paths = [release.CANONICAL+s+".json" for s in ("guide_routes","item_stats","comparison_item_stats","bis_lists")]
        with TemporaryDirectory() as directory:
            folder = Path(directory)
            entries = [dict(file="snapshots/"+str(i)+".json",target=p) for i,p in enumerate(paths)]
            report = {"staged_snapshots":entries}
            updates.save(folder/"integration.json",report)
            for item in entries:
                updates.save(folder/item["file"],{"target":item["target"]})
            cycle = dict(base="a"*40,commit="b"*40,facts=updates.digest(report))
            held = []
            with patch.object(release,"changed_paths",side_effect=[set(paths[:3]),set(paths[1:3]),{paths[0],paths[2],paths[3]}]):
                result = daily.snapshot_changes(ROOT,folder,"c"*40,cycle,held)
            self.assertEqual([r["target"] for r in held],[paths[2]])
            self.assertEqual(load_json(result/"integration.json")["staged_snapshots"],entries[:1])
            self.assertEqual(load_json(result/entries[0]["file"]),{"target":paths[0]})
            self.assertEqual(load_json(folder/"integration.json"),report)

    def test_replay_disputed_outfit_keeps_old_name_and_all_pieces(self):
        page = deepcopy(self.original)
        page["outfits"][0]["name"] = "Changed set"
        claims = [r for r in page["claims"] if r.get("outfit")]
        claims[0]["item"] += 1000000
        claims[1]["grade"] = "Great"
        next(r for r in page["claims"] if r["kind"]=="ranked")["grade"] = "Great"
        page["sections"] = raid.section_manifest(page)
        held = []
        merged = updates.merge_sections(self.original,page,held,tier=True)
        self.assertTrue(held)
        self.assertEqual(merged["outfits"],self.original["outfits"])
        self.assertEqual([r for r in merged["claims"] if r.get("outfit")],
                         [r for r in self.original["claims"] if r.get("outfit")])
        self.assertEqual(next(r for r in merged["claims"] if r["kind"]=="ranked")["grade"],"Great")

    def test_replay_held_cycle_does_not_block_next_change(self):
        from tools import forever_publication as daily
        first,second,main = "a"*40,"b"*40,"c"*40
        tag = "0.16.0"
        parents = {first:"0"*40,second:first}
        with (TemporaryDirectory() as temp, patch.object(daily.weekly,"fetch_main",return_value=main),
              patch.object(daily,"baseline",return_value=tag),
              patch.object(daily.weekly,"git_text",side_effect=lambda root,*args:parents[args[-1]]),
              patch.object(release,"is_ancestor",side_effect=lambda root,x,y:x==y or (x,y)==(first,second)),
              patch.object(daily,"prepare",return_value={"status":"unchanged","held":[{"reason":"advanced"}]})):
            folder = Path(temp)/"publication"
            updates.save(folder/"first-launch.json",dict(tag=tag))
            for sha in (first,second):
                daily.freeze_cycle(ROOT,folder,parents[sha],sha,[updates.RAID])
            result = daily.run(ROOT,Path(temp),"2026-12-23",revision=second)
            self.assertEqual(result["status"],"followup")
            self.assertEqual(load_json(folder/"queue"/first/"review.json")["held"],[{"reason":"advanced"}])
            self.assertEqual(daily.pending_cycle(ROOT,folder,second,tag)["commit"],second)

    def test_replay_moving_main_requires_rebuild_and_journal_must_match(self):
        from tools import forever_publication as daily
        tag, cycle, base, new = "0.16.0","d"*40,"a"*40,"b"*40
        ready = dict(status="ready", tree="tree", commit="c"*40, base=base, cycle=cycle)
        with (TemporaryDirectory() as temp,
              patch.object(daily.weekly,"fetch_main",return_value=new),
              patch.object(daily,"baseline",return_value=tag),
              patch.object(daily,"controls",return_value={daily.BASELINE:tag,daily.SWITCH:"true"}),
              patch.object(daily.weekly,"gh_json",return_value={"login":"tester"}),
              patch.object(daily.weekly,"submit") as submit):
            directory = Path(temp)/"publication"
            updates.save(directory/"active.json",ready)
            updates.save(directory/"weekly.json",dict(ready,cycle="e"*40))
            with self.assertRaisesRegex(ValueError,"journal"):
                daily.run(ROOT,Path(temp),"2026-12-23",revision=cycle)
            updates.save(directory/"weekly.json",ready)
            self.assertEqual(daily.run(ROOT,Path(temp),"2026-12-23",revision=cycle)["status"],"followup")
            self.assertEqual(load_json(directory/"active.json")["status"],"repin")
            with (patch.object(daily,"pending_cycle",side_effect=[dict(commit=cycle),None]),
                  patch.object(daily,"prepare",return_value={"status":"unchanged"}) as prepare):
                self.assertEqual(daily.run(ROOT,Path(temp),"2026-12-23",revision=cycle)["status"],"unchanged")
                self.assertEqual(prepare.call_args.args[2],new)
            submit.assert_not_called()
