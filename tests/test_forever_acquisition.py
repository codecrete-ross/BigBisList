"""Exact Wowhead Forever grants are independent from access, gear and rank."""
import unittest
from copy import deepcopy
from tools import forever_acquisition as grants, forever_discovery as discovery


class Sources(unittest.TestCase):
    def test_group_drops_keep_the_zone_without_inventing_an_actor(self):
        expected = dict(method="drop", zone="Scholomance", group="Multiple bosses")
        for text in ("Multiple Scholomance Bosses", "Multiple Bosses Scholomance",
                     "Various Bosses (Scholomance)", "Several bosses Scholomance",
                     "Drops from several bosses in Scholomance", "Scholomance · Multiple bosses",
                     "Multiple bosses of Scholomance", "Scholomance: several bosses"):
            with self.subTest(text=text):
                self.assertEqual(grants.cell(text, []), [expected])
        self.assertTrue(grants.grant(expected))
        self.assertIsNone(grants.missing(expected))
        self.assertEqual(grants.label(expected), "Scholomance · Multiple bosses")
        self.assertEqual(grants.cell("Several Dire Maul bosses", []), [dict(expected, zone="Dire Maul")])
        self.assertEqual(grants.cell("Scholomance", []), [dict(method="area", zone="Scholomance")])
        for text in ("Multiple Scholomance quests", "Multiple Scholomance bosses?",
                     "Multiple bosses in Scholomance or Stratholme", "Not several bosses in Scholomance",
                     "Does not drop from multiple Scholomance bosses", "Scholomance bosses unconfirmed",
                     "Several bosses near Scholomance", "Multiple Unknown bosses"):
            with self.subTest(text=text):
                self.assertFalse(any(map(grants.grant, grants.cell(text, []))))
        self.assertFalse(any(map(grants.grant, grants.cell("Multiple Scholomance bosses",
                                                          [("zone", 1, "Stratholme")]))))
        named = dict(method="drop", zone="Scholomance", name="One known boss", entity=10)
        facts, holds = grants.resolve([expected, named, expected])
        self.assertCountEqual(facts, [named, expected])
        self.assertFalse(holds)

    def test_frozen_pre_raid_group_requires_the_exact_forever_item(self):
        # Dec 27 captured source cells. The behavioral fixture is independent
        # of whether these pieces feature in the latest ranked list.
        claims = [dict(item=i, item_url=grants.WEB + "item=" + str(i), name="Deathbone " + piece,
                       acquisition=dict(text="Multiple Scholomance Bosses", links=[]))
                  for i, piece in enumerate(("Girdle", "Sabatons", "Gauntlets", "Legguards", "Chestplate"), 14620)]
        page = dict(publisher="Wowhead", url=grants.WEB + "guide/protection", claims=claims)
        facts = list(grants.pre_facts(dict(sources=[page])))
        self.assertEqual([key for key, _, _ in facts], list(map(str, range(14620, 14625))))
        for _, _, row in facts:
            self.assertEqual(row, dict(method="drop", zone="Scholomance", group="Multiple bosses"))
        claims[-1]["item_url"] = grants.WEB + "item=228000/deathbone-chestplate"
        self.assertEqual(list(grants.pre_facts(dict(sources=[page]))), facts[:-1])
        page["url"] = "https://www.wowhead.com/classic/guide/protection"
        self.assertFalse(list(grants.pre_facts(dict(sources=[page]))))

    def test_historical_seller_requires_exact_currency_stock_identity(self):
        names = {"272409":"Ring of Awareness"}
        currency = {"272409":{(3469,"Tarnished Undermine Real")}}
        vendors = {227853:dict(name="Pix Xizzix",flavor="forever")}
        cost = dict(amount=75,currencyId=3469,name="Tarnished Undermine Real")
        stock = dict(name=names["272409"],itemId=272409,stack=1,costItems=[cost])
        edge = dict(object_type="item",object_id=272409,relation="sells",subject_type="npc",
                    subject_id=227853,stock=stock,confidence="eg_link_observation",
                    source_url="https://raw.githubusercontent.com/JIVESCORP/eg-link-output-wowf/"
                               + "a"*40 + "/data/wowf/1.60.1.70959/vendors.json#gear-guide")
        def offer(**change):
            return grants.stock_offer(dict(edge,**change),names,currency,vendors)
        self.assertEqual(offer(),("272409","75 Tarnished Undermine Real","Pix Xizzix"))
        for field,value in (("itemId",272408),("stack",2),("name","Another item"),
                            ("costItems",[dict(cost,currencyId=1)]),("costItems",[dict(cost,amount=0)])):
            self.assertIsNone(offer(stock=dict(stock,**{field:value})))
        self.assertIsNone(offer(object_id=272408))
        self.assertIsNone(offer(relation="drops"))
        self.assertIsNone(offer(source_url="https://example.invalid/"))
        self.assertIsNone(offer(subject_id=2))
        self.assertNotEqual(offer(stock=dict(stock,costItems=[dict(cost,amount=50)]))[1],offer()[1])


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

    def test_actor_labels_and_restrictions_stay_on_their_own_paths(self):
        pair = [["quest",4974,"For The Horde!"],["quest",5102,"General Drakkisath's Demise"]]
        for links in (pair, pair[::-1]):
            plain = " / ".join(link[2] for link in links)
            self.assertTrue(all("side" not in f for f in grants.cell(plain,links)))
        text = "For The Horde! (Horde) ( Blackrock Spire ) General Drakkisath's Demise (Alliance) ( Blackrock Spire )"
        facts = grants.cell(text,pair + [["zone",1583,"Blackrock Spire"]])
        self.assertEqual([(r["entity"],r["side"]) for r in facts],[(4974,"Horde"),(5102,"Alliance")])
        self.assertEqual(grants.resolve(facts+grants.cell("For The Horde! / General Drakkisath's Demise",pair))[0],
                         grants.resolve(facts)[0])
        repeated = [["quest",84180,"Anthion's Parting Words"],["zone",1537,"Ironforge"],
                    ["quest",84188,"Anthion's Parting Words"],["zone",1637,"Orgrimmar"]]
        facts = grants.cell("Anthion's Parting Words (Alliance) ( Ironforge ) Anthion's Parting Words (Horde) ( Orgrimmar )",repeated)
        self.assertEqual([(r["entity"],r["side"],r["zone"]) for r in facts],
                         [(84180,"Alliance","Ironforge"),(84188,"Horde","Orgrimmar")])

    def test_affiliation_constraints_cannot_cross_a_shared_cell(self):
        vendors = [["npc",1,"John"],["npc",2,"Jill"]]
        facts = grants.cell("Sold by John (Alliance) Honored or Jill (Horde) Exalted",vendors)
        self.assertEqual([(r["entity"],r["side"],r["standing"]) for r in facts],
                         [(1,"Alliance","Honored"),(2,"Horde","Exalted")])
        facts = grants.cell("John (Alliance Only) or Jill",vendors)
        self.assertNotIn("side",facts[1])
        both = grants.cell("John Jill Alterac Valley , Exalted", vendors + [["zone",2597,"Alterac Valley"]])
        self.assertEqual([f["standing"] for f in both],["Exalted","Exalted"])
        partial = grants.cell("John Honored or Jill",vendors)
        self.assertNotIn("standing",partial[1])
        unnamed = grants.cell("The Barrow Deeps",[["npc",7,""],["zone",1,"The Barrow Deeps"]])
        self.assertEqual(unnamed,[dict(method="npc",entity=7,zone="The Barrow Deeps")])
        self.assertEqual(facts[0]["side"],"Alliance")
        sources = grants.cell("Frostwolf Clan (Horde) Honored, Stormpike Guard (Alliance) Exalted",[])
        self.assertEqual({r["side"]:r["standing"] for r in sources},{"Horde":"Honored","Alliance":"Exalted"})

    def test_standing_attaches_to_the_named_faction_only(self):
        def standing(text):
            return {f["side"]:f.get("standing") for f in grants.cell(text,[])}
        self.assertEqual(standing("Frostwolf Clan (Horde) Honored, Stormpike Guard (Alliance)"),
                         {"Horde":"Honored","Alliance":None})
        self.assertEqual(standing("Frostwolf Clan (Horde), Stormpike Guard (Alliance) Honored"),
                         {"Horde":None,"Alliance":"Honored"})
        self.assertEqual(standing("Exalted with The Defilers Honored with The League of Arathor"),
                         {"Horde":"Exalted","Alliance":"Honored"})
        for shared in ("Exalted with Stormpike Guard / Frostwolf Clan",
                       "Frostwolf Clan Stormpike Guard Exalted",
                       "Frostwolf Clan / Stormpike Guard (Exalted)",
                       "Stormpike Guard (Alliance): Requires Exalted, Frostwolf Clan (Horde): Requires Exalted,"):
            self.assertEqual(standing(shared), {"Alliance":"Exalted","Horde":"Exalted"})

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

    def test_location_aliases_preserve_distinct_zone_disputes(self):
        for alias, canonical in (("The Barrow Deeps", "Barrow Deeps"),
                                 ("The Temple of Atal'Hakkar", "Sunken Temple")):
            first = dict(method="drop", name="One", zone=alias, entity=7)
            other = dict(first, zone=canonical)
            rows, held = grants.resolve([first, other])
            self.assertEqual((rows, held), ([other], []))
            self.assertEqual(first["zone"], alias)
            rows, held = grants.resolve([first, other, dict(first, zone="Hyjal Summit")])
            self.assertNotIn("zone", rows[0])
            self.assertEqual(held[0]["values"], sorted([canonical, "Hyjal Summit"]))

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

    def test_unseen_items_share_existing_budget_without_becoming_raid_seeds(self):
        from tempfile import TemporaryDirectory
        from pathlib import Path
        with TemporaryDirectory() as tmp:
            root = Path(tmp)
            data = root / "data/canonical/forever"
            discovery.save(data/"enhancements.json",dict(materials={"5":{}},enchants={"22":{"formula_items":[6]}},
                consumables={"7":{"recipes":[{"formula_items":[8]}]}}))
            discovery.save(data/"raid_guides.json",dict(items={"9":{}, "10:4":{}, "11":{}}))
            discovery.save(data/"guide_equipment.json",dict(items=[[12,"Plate","Shoulder",40,"Plate"],
                [13,"Mail","Hands",26,"Mail"]]))
            discovery.save(data/"leveling_candidate_audit.json",dict(candidate_reviews=[
                dict(item_id=14,status="missing_tooltip"),dict(item_id=15,status="verified_route")]))
            discovery.save(root/"observations/item/9/latest.json",{"name":"old"})
            from tools.scrape_wowhead import snapshot_name
            url="https://www.wowhead.com/forever/item=16"
            discovery.save(data/"leveling_items.json",dict(items=[dict(id=16)]))
            discovery.save(data/"scrape_manifest.json",dict(item_seeds=[url]))
            discovery.save(root/"data/raw/wowhead/forever"/snapshot_name(url),dict(url=url))
            pending={"item/5":"2026-12-21"}
            keys=discovery.acquisition_queue(root,root,pending,{"11"})
            self.assertEqual(set(keys),{"item/"+str(i) for i in (6,7,8,10,12,14)})
            self.assertEqual(pending["item/5"],"2026-12-21")
            self.assertNotIn("item/9",pending)
            self.assertNotIn("item/11",pending)
            self.assertNotIn("item/13",pending)
            self.assertNotIn("item/15",pending)
            self.assertEqual(keys,discovery.acquisition_queue(root,root,pending,{"11"}))
