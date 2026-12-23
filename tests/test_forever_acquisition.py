"""Exact Wowhead Forever grants are independent from access, gear and rank."""
import unittest
from copy import deepcopy
from tools import forever_acquisition as grants, forever_discovery as discovery


class Sources(unittest.TestCase):
    def test_guide_source_not_an_unrelated_link(self):
        self.assertEqual(grants.cell("Tailoring BoE", []), [{"method":"crafted","profession":"Tailoring","binding":"BoE"}])
        self.assertEqual(grants.cell("World drop", []), [{"method":"world_drop"}])
        self.assertEqual(grants.cell("PvP vendor Rank 8", [])[0]["rank"], 8)
        self.assertEqual(grants.cell("Sold by Pix Xizzix", [])[0]["name"], "Pix Xizzix")
        for s in ("Unknown", "Unconfirmed drop from Jed", "Comment: sold by Bob", "BiS", "Possibly a drop"):
            self.assertFalse(grants.cell(s, [["npc", 10509, "Jed"]]))
        self.assertFalse(grants.cell("Best in slot", [["item", 10, "Something else"]]))
        self.assertEqual(grants.cell("Enchanted Cloth (Tailoring)", [["spell", 12, "Enchanted Cloth"]])[0]["entity"], 12)
        self.assertEqual(grants.cell("Cache", [["object", 2, "Cache"]])[0]["method"], "container")
        self.assertEqual(grants.cell("Vendor (Horde) · 20 Marks", [["npc", 2, "Vendor"]])[0]["side"], "Horde")
        self.assertEqual(grants.cell("Sold by Pix Xizzix (75 )", [["npc",227853,"Pix Xizzix"]]),
                         [{"method":"vendor", "entity":227853, "name":"Pix Xizzix"}])

    def test_database_relations_all_categories(self):
        for rel, typ, method in (("drops","npc","drop"),("sells","npc","vendor"),("creates","spell","crafted"),
                                 ("reward_choice","quest","quest"),("rewards","quest","quest"),("contains","object","container")):
            edge = dict(subject_type=typ, subject_id=7, object_type="item", object_id=23, relation=rel,
                        confidence="wowhead_rendered_listview", source_url=f"https://www.wowhead.com/forever/{typ}=7")
            self.assertEqual(grants.database(edge, "23")["method"], method)
            for invalid in (dict(object_id=24),dict(subject_id=5),dict(confidence="guide_lead"),dict(status="unconfirmed"),
                            dict(source_url="https://www.wowhead.com/classic/npc=7"),
                            dict(source_url="https://www.wowhead.com.example/forever/npc=7")):
                self.assertIsNone(grants.database(dict(edge, **invalid), "23"))
            self.assertIsNone(grants.database(edge,"23:1"))

    def test_matched_tooltip_requires_no_tracker_and_no_inferred_gear(self):
        observation = dict(name="Thread", quality="common", inventory_slot=None,
                           evidence={"sha256":"b"*64, "url":discovery.TOOLTIP+"item/5"},
                           normalized_sources=[dict(type="drop", confidence="wowhead_tooltip",entity_name="Spider",
                                                    source_url="https://www.wowhead.com/forever/item=5")])
        row, state = discovery.reconcile(None, observation, [], "Thread", identity="5", phase="leveling")
        self.assertEqual(state, "verified")
        self.assertFalse(row["recommendation"])
        self.assertEqual(row["availability"],"unconfirmed")
        self.assertEqual(row["phase"], "leveling")
        self.assertIn("Spider",discovery.search_index({"items":{"5":row}})["5"][5])
        for key in ("5:1","6"):
            self.assertFalse(grants.tooltip(key, observation))
        second = deepcopy(observation)
        second["normalized_sources"][0]["entity_name"] = "Beetle"
        both, state = discovery.reconcile(row, second, [], "Thread", identity="5", phase="leveling")
        self.assertEqual(state, "verified")
        self.assertEqual({r["encounter"] for r in both["routes"]},{"Spider","Beetle"})
        self.assertEqual(row["routes"][0]["encounter"],"Spider")

    def test_conflict_is_scoped_to_a_fact_and_branch(self):
        vendor = dict(method="vendor", entity=7, name="Trader", cost=25, side="Horde")
        routes, holds = grants.resolve([vendor,dict(vendor, cost=30),dict(vendor,side="Alliance"),dict(method="drop",name="Spider")])
        self.assertEqual(len(routes),3)
        self.assertNotIn("cost",next(r for r in routes if r.get("side")=="Horde"))
        self.assertEqual(next(r for r in routes if r.get("side")=="Alliance")["cost"],25)
        self.assertEqual(holds[0]["field"],"cost")
        self.assertEqual(holds[0]["values"],[25,30])
        same, _ = grants.resolve(routes + routes)
        self.assertEqual(same, routes)


    def test_published_gear_and_quest_stock_without_inferred_access(self):
        from tools.forever_published_gear import corroborated_archive_routes
        from tools.forever import acquisition_facts
        for method,kind,relation in (("quest","quest","rewards"),("vendor","npc","sells"),
                                     ("crafted","spell","creates"),("container","object","contains")):
            url = grants.WEB+kind+"=7"
            e = dict(subject_type=kind,subject_id=7,relation=relation,object_type="item",object_id=123,
                     source_url=url,confidence="wowhead_rendered_listview")
            snapshots = {url:dict(flavor="forever",url=url,relationships=[e],name="Fixture")}
            key,_,source = next(acquisition_facts(snapshots))
            self.assertEqual((key,source["method"]),("123",method))
            item,row = next(corroborated_archive_routes([e],{},{},[]))
            self.assertEqual((item,row["type"]),(123,method))
            self.assertNotIn("eligibility",row)
            self.assertTrue(row["guide_reported"])
            self.assertEqual(list(acquisition_facts({url:dict(snapshots[url],flavor="other")})),[])

    def test_source_cells_cannot_cross_a_shared_pair(self):
        value = dict(text="Pix Xizzix / In Dreams",links=[dict(id=5944,kind="quest",name="In Dreams",
                     url=grants.WEB+"quest=5944")])
        page = dict(publisher="Wowhead",url=grants.WEB+"guide/example",claims=[
            dict(item=k,item_url=grants.WEB+"item="+str(k),slot="Ring",section="Rings",grade="BiS",
                 acquisition_digest="identical",acquisition=value) for k in (272407,16058)])
        self.assertEqual(list(grants.pre_facts({"sources":[page]})),[])
        value.update(text="Exalted with Stormpike Guard / Frostwolf Clan",links=[])
        found = list(grants.pre_facts({"sources":[page]}))
        self.assertEqual(len(found),4)
        self.assertEqual({f["side"] for _,_,f in found},{"Alliance","Horde"})
        self.assertTrue(all(f["method"]=="reputation" for _,_,f in found))
        self.assertFalse(grants.cell("Unobtainable", [["npc",2,"Fixture"]]))

    def test_raid_names_are_not_encounter_ids(self):
        from tools.forever_raid_guides import read_snapshot
        held = grants.encounter_conflicts(read_snapshot())
        self.assertIn("280928",held)
        for identity in ("280941", "278205", "278228", "278263"):
            self.assertNotIn(identity,held)

    def test_actor_names_and_ids_do_not_cross_namespaces(self):
        rows, _ = grants.resolve([dict(method="vendor",name="Seller",entity=7,side="Horde"),
                                  dict(method="quest",name="A",entity=7),
                                  dict(method="crafted",name="Seller")])
        self.assertNotIn("side",next(r for r in rows if r["method"]=="quest"))
        self.assertNotIn("entity",next(r for r in rows if r["method"]=="crafted"))

    def test_previously_verified_partial_dispute_does_not_remove_other_paths(self):
        seller = dict(method="vendor",encounter="Trader",cost=200,side="Horde",status="verified",sources=["one"])
        first = dict(identity="verified", name="Cloth", status="verified", routes=[seller,dict(seller,side="Alliance")])
        claim = dict(method="vendor",encounter="Trader",cost=100,side="Horde",authority="forever",source="two",family="game")
        both,state = discovery.reconcile(first,None,[claim],"Cloth")
        self.assertEqual((state,len(both["routes"])),("verified",2))
        by_side = {r["side"]:r for r in both["routes"]}
        self.assertNotIn("cost",by_side["Horde"])
        self.assertEqual(by_side["Alliance"]["cost"],200)
        self.assertEqual(by_side["Horde"]["disputes"],{"cost":[100,200]})
        self.assertEqual(seller["cost"],200)
        self.assertEqual(discovery.reconcile(both,None,[claim],"Cloth")[0],both)

    def test_new_verified_route_survives_missing_refresh(self):
        first = dict(identity="verified", name="Cloth", status="verified", routes=[
            dict(method="drop", encounter="First", status="verified",sources=["first"])])
        alternative = dict(method="vendor",encounter="Seller",authority="forever",source="other",family="game")
        both, state = discovery.reconcile(first,None,[alternative],"Cloth")
        self.assertEqual(state,"verified")
        self.assertEqual(len(both["routes"]),2)
        self.assertEqual(len(first["routes"]),1)
        self.assertEqual(discovery.reconcile(first,None,[alternative],"Other")[1],"conflicting")

    def test_archive_is_pinned_to_retained_body_and_variants_are_exact(self):
        import json
        from pathlib import Path
        from tempfile import TemporaryDirectory
        with TemporaryDirectory() as tmp:
            root = Path(tmp)
            raw = json.dumps(dict(name="Silk",tooltip="<b>Silk</b>")).encode()
            proof = dict(url=grants.ENDPOINT+"55",sha256=discovery.digest(raw))
            row = dict(name="Silk",evidence=proof, normalized_sources=[dict(type="drop",entity_name="Spider",
                       source_url=grants.WEB+"item=55",confidence="wowhead_tooltip")])
            for file in ("latest.json",proof["sha256"]+".json"):
                discovery.save(root/"observations/item/55"/file,row)
            capture = root/"captures/day/build"
            discovery.save(capture/"55.meta",proof)
            (capture/"55").write_bytes(raw + b" ")
            data, report = grants.archived(root,{})
            self.assertEqual(data,{})
            self.assertEqual(report["receipt_hold"],1)
            (capture/"55").write_bytes(raw)
            self.assertEqual(grants.archived(root,{})[0],{})  # body does not assert this drop
            with self.assertRaises(ValueError):
                list(grants.checked_assertions({"assertions":{"55:1":row}}))
