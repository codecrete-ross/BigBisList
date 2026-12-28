import datetime as dt
import json
import sqlite3
import unittest
from contextlib import closing
from unittest.mock import patch
from tools import forever_qualify as qualify
from pathlib import Path
from tempfile import TemporaryDirectory

from tools.forever_investigate import analyze, alerts, broad_draw, distribution, interactions, record, regression
from tools.forever_explore import resources, inventory, paired, sequence, reduce_failure, validate_walk
from tools.forever_observe import best_pair, watch
from tools.forever_recovery import due
from tools.forever_development import scan, draft, qualified
from tools.forever_history_probe import audit, readings
from tools.forever_investigate import digest
from tools.forever_ring_explore import route, validate


class Investigation(unittest.TestCase):
    def test_ui_receipt(self):
        from tools.forever_ui_evidence import archive, FAULTS
        with TemporaryDirectory() as tmp, closing(sqlite3.connect(":memory:")) as db:
            root = Path(tmp)
            commit = "a"*40
            identity = dict(commit=commit,package="b"*64)
            src = root/"evidence"/commit/"37ui"
            src.mkdir(parents=True)
            outcomes = {k:dict(exit=1,expected=True) for k in FAULTS}
            outcomes["controls"] = dict(exit=0,expected=True)
            info = dict(commit=commit,dirty=False,simulated=True,schema="forever-ui-inspection-v1",
                        outcomes=outcomes)
            for key in FAULTS:
                (src/(key+".log")).write_text("lua: inspection/"+key+" ")
            (src/"inspection.json").write_text(json.dumps(info))
            row = "control\topen\t1\tmenu\tbar\t0\t0\t40\t28\ttrue\tfalse\tOnClick\n"
            rect = "rect\topen\tmenu\t0\t0\t40\t28\tA & B\n"
            (src/"inventory.tsv").write_bytes(row.encode())
            (src/"controls.log").write_text(row+rect+"inspection-passed\n")
            (src/"toolbar.html").write_text('<h2>open</h2><section><div style="left:0.0px;top:0.0px;'
                                            'width:40.0px;height:28.0px">A &amp; B</div></section>')
            (root/"after-mac.json").write_text(json.dumps(dict(commit=commit,name="after-mac",exit=0)))
            def check():
                return archive(root,root/"snapshot",identity,db)
            self.assertIsNone(check())
            (root/"sequence.json").write_text(json.dumps(dict(commit=commit,source_completed=True)))
            for _ in range(2):
                self.assertEqual(check()["observations"],1)
            self.assertEqual(db.execute("SELECT count(*) FROM ui_inspections").fetchone()[0],1)
            for name, value in [
                ("inspection.json",json.dumps(dict(info,dirty=True))),
                ("inspection.json",json.dumps(dict(info,commit="c"*40))),
                ("child.log","lua: inspection/inactive "),
                ("controls.log",row+rect+rect+"inspection-passed"),
                ("inventory.tsv",row.replace("\n","\r\n")),("inventory.tsv",""),("toolbar.html","stale")]:
                path = src/name
                previous = path.read_bytes()
                path.write_bytes(value.encode())
                with self.assertRaises(ValueError):
                    check()
                path.write_bytes(previous)
            (src/"missing.log").rename(src/"missing.old")
            with self.assertRaises(ValueError):
                check()

    def test_native_selection(self):
        from tools.forever_selection import selection
        warm = ("selection=warm host=native fps=60 updates=38 requests=0 ids=38 links=38 "
                "sync_ms=0.2 drain_ms=20 deferred_ids=0 deferred_links=0 schedules=0 scores=0 scans=0 badges=0")
        self.assertEqual(selection(warm)[1],[])
        for old,new,issue in [
            ("ids=38","ids=1330","slot-enumeration"),("links=38","links=722","slot-enumeration"),
            ("requests=0","requests=1","native-activation"),("scans=0","scans=1","selection-work"),
            ("deferred_ids=0","deferred_ids=1","selection-deferred-reads"),
            ("sync_ms=0.2","sync_ms=10.1","slow-selection"),("badges=0","badges=-","incomplete-selection")]:
            self.assertIn(issue,selection(warm.replace(old,new))[1])
        self.assertIn("recovery-work",selection("recovery=failed scans=0 scores=1")[1])

    def test_selection_archive(self):
        from tools.forever_selection import UPDATES
        with TemporaryDirectory() as temp, closing(sqlite3.connect(":memory:")) as db:
            run = Path(temp)
            identity = dict(commit="a"*40,package="b"*64)
            root = run/"evidence"/identity["commit"]
            (root/"34a").mkdir(parents=True)
            folder = root/"37h"
            folder.mkdir()
            (run/"after-mac.json").write_text(json.dumps(dict(identity,name="after-mac",exit=0)))
            (run/"sequence.json").write_text(json.dumps(dict(identity,source_completed=True)))
            lines = [f"selection={name} host=native fps=60 updates={n} requests={int(name in ('double','equip'))} "
                     "ids=0 links=0 sync_ms=0.2 drain_ms=1 deferred_ids=0 deferred_links=0 schedules=0 scores=0 scans=0 badges=0"
                     for name,n in UPDATES.items()]
            idle = " frames=0 timers=0 resumes=0 scans=0 checks=0 reads=0 scores=0 redraws=0"
            lines += ["recovery=failed scans=0 scores=0","recovery=interrupted scans=0 scores=0",
                      "stationary-after-selection/60fps"+idle]
            lines += [f"swap={i} intermediate_scans=0 scans=1 scores=0" for i in range(1,5)]
            lines.append("stationary-after-swaps/60fps"+idle)
            path = folder/"60-native-open.log"
            path.write_text("\n".join(lines))
            fault = folder/"fault.log"
            fault.write_text("Equipment enumeration during cold\n"+lines[0].replace("ids=0 ","ids=760 ",1))
            report = qualified(run,run,identity,db)
            self.assertEqual(len(report["missing"]),48)
            self.assertFalse(report["selection"]["positive_badge_observed"])
            self.assertEqual([x[1] for x in report["issues"]],["after-mac"])
            path.write_text("\n".join(lines[1:]))
            fault.write_text("Equipment enumeration during cold")
            bad = qualified(run,run,identity,db)
            self.assertIn(("development",path.stem,"incomplete-follow-up",0),bad["issues"])
            self.assertIn(("development","fault","missed-enumeration-fault",0),bad["issues"])

    def test_development_receipts(self):
        with TemporaryDirectory() as temp, closing(sqlite3.connect(":memory:")) as db:
            root = Path(temp)
            folder = root/"evidence"/"candidate"/"controls"
            folder.mkdir(parents=True)
            log = folder/"native-60.log"
            (folder/"summary.tsv").write_text("native-60\t0\n")
            log.write_text("swap=2 intermediate_scans=0 scans=1 scores=4\n"
                           "stationary-after-swaps/60fps frames=0 timers=1 resumes=0 scans=0 "
                           "checks=0 reads=0 scores=0 redraws=0\n"
                           "held native_ms=0 section_ms=0 primary_comparison_ms=200 final_primary_visible_ms=234\n")
            for _ in range(2):
                self.assertEqual(scan(root,root,db),[])
            rows = db.execute("SELECT commit_id, detail FROM observations").fetchall()
            self.assertEqual(len(rows),3)
            self.assertTrue(all(commit is None for commit,_ in rows))
            self.assertEqual({json.loads(d)["trigger"] for _,d in rows},
                             {"return-scores","post-swap-activity","publication-gap"})
            log.write_text("swap=2 intermediate_scans=0 scans=1 scores=0\n")
            self.assertEqual(scan(root,root,db),[])
            self.assertEqual(len(list((root/"development").glob("*.json"))),2)
            (folder/"summary.tsv").write_text("missing\t0\n")
            self.assertTrue(scan(root,root,db))

    def test_draft(self):
        with TemporaryDirectory() as temp:
            path = Path(temp)/"guide.log"
            path.write_text("Ran 142 tests in 245.142s\n\nOK\n")
            self.assertEqual(draft(path)["tests"],142)
            text = "".join(f"{label}\tbisList\tready\tnil\t0\t0\t{packed}\n"
                           for label,packed in zip(["open","top","slot","all","guide restored"],[0,0,22,327,327]))
            path.write_text(text)
            self.assertFalse(draft(path)["issues"])
            path.write_text(text.replace("nil\t0","nil\t1"))
            self.assertEqual(draft(path)["issues"],["passive-calculation"])
            path.write_text(text.splitlines()[0])
            with self.assertRaises(ValueError):
                draft(path)

    def test_follow_up(self):
        with TemporaryDirectory() as temp, closing(sqlite3.connect(":memory:")) as db:
            run = Path(temp)
            identity = dict(commit="a"*40,package="b"*64)
            probe = run/"evidence"/identity["commit"]/"34a"
            probe.mkdir(parents=True)
            (probe/"20-native-invalidated.log").write_text(
                "equipment-invalidates-held-hover native_ms=0 primary_comparison_ms=1100 final_primary_visible_ms=1350\n")
            (probe/"60-native-adaptive.log").write_text("badge-clock decision_ms=200 visible_ms=250 glyph=9\n")
            (run/"after-mac.json").write_text(json.dumps(dict(identity,name="after-mac",exit=0)))
            self.assertIsNone(qualified(run,run,identity,db))
            (run/"sequence.json").write_text(json.dumps(dict(identity,source_completed=True)))
            report = qualified(run,run,identity,db)
            self.assertEqual(len(report["missing"]),29)
            kinds = {row[2] for row in report["issues"]}
            self.assertTrue({"late-badge-glyph","publication-gap","slow-primary","incomplete-follow-up"}<=kinds)
            (run/"sequence.json").write_text("{}")
            with self.assertRaises(ValueError):
                qualified(run,run,identity,db)

    def test_inventory(self):
        rows = list(inventory())
        self.assertTrue(any(row.get("event")=="PLAYER_LOGIN" for row in rows))
        self.assertTrue(any(row["file"]=="UI.lua" for row in rows))
        self.assertNotIn("Data.lua",{row["file"] for row in rows})

    def test_badge_clock(self):
        with TemporaryDirectory() as temp:
            folder = Path(temp)
            (folder/"summary.tsv").write_text("native-adaptive-60\t0\n")
            log = folder/"native-adaptive-60.log"
            def sample(decision, glyph):
                log.write_text(f"badge-clock offered_ms=100 decision_ms={decision} visible_ms=516.67 glyph={glyph}\n"
                               "adaptive-band badge_ms=850 badge_visual_ms=516.667 badge_visual_glyph=42\n")
                return paired(folder)["native-adaptive-60"]["rows"][0]
            self.assertEqual(sample(500,42)["issues"],[])
            self.assertEqual(sample(500,42)["observed"]["offer_to_decision_ms"],400)
            self.assertIn("late-badge-glyph",sample(450,42)["issues"])
            self.assertIn("badge-draw-mismatch",sample(500,43)["issues"])
            self.assertIn("missing-badge-clock",sample("-",42)["issues"])

    def test_publication_queue(self):
        from tools.forever_explore import read_probe
        with TemporaryDirectory() as temp:
            path = Path(temp)/"20-native.log"
            def read(label, queued, paint):
                path.write_text(f"{label} primary_queued_ms={queued} primary_paint_start_ms={paint}\n"
                                "held native_ms=0 primary_comparison_ms=1100 final_primary_visible_ms=1350\n")
                return read_probe(path)[0]
            slow = read("held",1100,1250)
            self.assertEqual(slow["observed"]["queue_to_paint_ms"],150)
            self.assertEqual(slow["observed"]["paint_to_visible_ms"],100)
            self.assertIn("queue-over-frame",slow["issues"])
            self.assertNotIn("queue_to_paint_ms",read("held","-",1100)["observed"])
            self.assertNotIn("primary_queued_ms",read("other",1100,1250)["observed"])
            self.assertIn("paint-before-queue",read("held",1200,1100)["issues"])
            self.assertIn("visible-before-paint",read("held",1200,1400)["issues"])

    def test_paired(self):
        with TemporaryDirectory() as temp:
            path = Path(temp)
            (path/"summary.tsv").write_text("baseline\t0\ncurrent\t1\n")
            (path/"baseline.log").write_text("swap=1 host=native intermediate_scans=5 scans=6\n")
            (path/"current.log").write_text("captured-band native_ms=0 section_ms=0 primary_comparison_ms=- final_primary_visible_ms=2400\n")
            (path/"unfinished.log").write_text("swap=1")
            parsed = paired(path)
            self.assertEqual(parsed["baseline"]["rows"][0]["issues"],["swap-reconciliation"])
            self.assertEqual(parsed["current"]["exit"],1)
            self.assertNotIn("ready_to_visible_ms",parsed["current"]["rows"][0]["observed"])
            self.assertNotIn("unfinished",parsed)

    def test_clocks(self):
        row, = interactions("""native/invalidated/combat/20fps held first_ms=0.00 callback_max_ms=10.001
held final_ms=2400.00 frame_max_ms=1.50
held first_visible_section_ms=0.00 first_current_purpose_ms=2400.00
held native_ms=0.00 primary_comparison_ms=- final_primary_visible_ms=1100 settled_visible_ms=2400
held-work tooltip publication jobs=2 slices=4 cancelled=1""".splitlines())
        self.assertEqual(list(alerts(row)),["callback_max_ms","final_primary_visible_ms"])
        self.assertIsNone(row["primary_comparison_ms"])
        self.assertEqual(row["jobs"][0]["cancelled"],1)
        self.assertEqual(row["jobs"][0]["job"],"tooltip publication")
        self.assertNotIn("p95",distribution(range(19)))
        self.assertEqual(distribution(range(1,101))["p99"],99)

    def test_broad(self):
        normal = "broad-pinned mode=reload missing=0 losses=0 expected=15 present=15 comparisons=0 scores=0 last_ms=0"
        self.assertEqual(list(broad_draw(normal)),[])
        self.assertEqual(list(broad_draw(normal+" hidden=1")),["badge-loss"])
        empty = normal.replace("=15", "=0")
        self.assertEqual(list(broad_draw(empty)),["badge-loss"])
        self.assertEqual(list(broad_draw(empty.replace("mode=reload", "mode=historical"))),[])
        delayed = normal.replace("last_ms=0","last_ms=483.33")
        self.assertEqual(list(broad_draw(delayed,False)),[])
        self.assertEqual(list(broad_draw(delayed)),["saved-first-draw"])
        self.assertEqual(list(broad_draw(normal.replace("scores=0","scores=22"))),["repeat-score"])
        self.assertEqual(list(broad_draw(normal.replace("losses=0","losses=2"))),["badge-loss"])

    def test_matched(self):
        pairs = [dict(run=i,before=250,after=300,context="A",instrumented=False) for i in range(3)]
        self.assertIsNone(regression(pairs[:2]))
        self.assertFalse(regression(pairs))
        for p in pairs:
            p["after"] += 1
        self.assertTrue(regression(pairs))
        pairs[0]["context"]="B"
        self.assertIsNone(regression(pairs))

    def test_draws(self):
        key = ["item:1:2",1,"Protection","raid","reference-A"]
        draw = dict(type="draw",expected="best",displayed="best",bound=key,requested=key,
                    published=True,control="tooltip",semantic="best")
        self.assertEqual(list(watch([draw])),[])
        for change, issue in [
            (dict(bound=[key[0],0,*key[2:]]),"stale-publication"),
            (dict(control="badge",displayed=None),"wrong-badge"),
            (dict(control="compare",displayed="reference-B"),"wrong-compare"),
            (dict(published=False,eligible=True,validated_saved=True),"saved-first-draw"),
            (dict(published=False,eligible=True,ready_before_frame=True),"late-publication"),
            (dict(control="Details",semantic="worse"),"inconsistent-verdict")]:
            self.assertEqual(list(watch([draw,{**draw,**change}])),[(1,issue)])

    def test_work(self):
        for change, issue in [
            (dict(passive=True,personal_jobs=1),"passive-calculation"),
            (dict(closed=True,consumer_jobs=1),"missing-cancellation"),
            (dict(validated=True,scores=1),"repeat-score"),
            (dict(idle_seconds=600,recurring=1),"idle-work"),
            (dict(dispatch_count=2,one_shot=True),"duplicate-dispatch")]:
            self.assertEqual(list(watch([dict(type="work",**change)])),[(0,issue)])
        self.assertEqual(list(watch([dict(type="swap",intermediate_scans=5,scans=6)])),
                         [(0,"swap-reconciliation")])

    def test_pair(self):
        base = dict(owned=True,eligible=True,points=3,hit=4)
        items = [dict(base,guid="one",unique="A",set="T"),dict(base,guid="two",unique="A",points=7),
                 dict(base,guid="three",set="T"),dict(base,guid="four",eligible=False,points=100)]
        self.assertEqual(best_pair(items,5,{"T":5}),{("one","three")})

    def test_interrupted_and_wrong_draw(self):
        lines = ["step\t1\tabsent\tapply\tburst",
                 "display\tframe\t13452\tActive\tBags 0 · Bank 0 /  ",
                 "snapshot\tfirst\t1\t0\t0\tfalse\tfalse",
                 "publication\tabsent\tapply\tfirst\tActive\tActive\t1",
                 "snapshot\tsettled\t1\t0\t0\tfalse\tfalse",
                 "publication\tabsent\tapply\tsettled\tActive\tActive\t1",
                 "sample\t1\t1\t2\t666\t320000\t3.1", "completed\t1\t60"]
        validate_walk(lines,["apply burst"],60)
        for bad in (lines[:-1],lines[:2]+lines[3:],lines[:1]+lines[4:],
                    [s.replace("Bank 0","Bank 4") for s in lines],
                    [s.replace("13452","123") for s in lines],
                    [lines[0],lines[1].replace("Active","Missing"),*lines[2:]]):
            with self.assertRaises(ValueError):
                validate_walk(bad,["apply burst"],60)
        stats = resources(lines+["retained\t30\t225000\t666\t2","retained\t60\t226000\t667\t2"])
        self.assertEqual(stats["growth"],dict(heap_kib=1000,controls=1,timers=0))
        self.assertEqual(stats["action_cpu_ms"]["worst"],3.1)

    def test_storage(self):
        for mode in ("reload","relog"):
            self.assertEqual(readings("scores\t0\nidle_dispatches\t0",mode)["scores"],0)
            for line in ("scores\t0","scores\t1\nidle_dispatches\t0","scores\t0\nidle_dispatches\t1"):
                with self.assertRaises(ValueError):
                    readings(line,mode)

    def test_history_binding(self):
        with TemporaryDirectory() as temp:
            folder = Path(temp)
            data = folder/"populated-1.synthetic"
            data.write_text("x")
            for mode in ("seed","reload","relog"):
                log = folder/f"history-1-{mode}.log"
                seed = mode=="seed"
                log.write_text("memory_kib\t100\nparse_ms\t5\npeak_request_ms\t12\npeak_dispatch_ms\t0\n"
                               "idle_dispatches\t0\n"+("scores\t1\nbytes\t1\nwrite_ms\t2\nlogout_ms\t1\n"
                                                       if seed else "scores\t0\nfirst_draw_ms\t1\n"))
                key = dict(mode=mode,count=1,commit="a",package="p",serialized=None if seed else digest(data))
                log.with_suffix(".json").write_text(json.dumps(dict(inputs=key,exit=0,output=digest(log),
                                                                    files={data.name:digest(data)} if seed else {})))
            result = audit(folder,"a","p",[1])
            self.assertEqual(result["workloads"][1]["modes"]["seed"]["investigate"],["peak_request_ms"])
            with self.assertRaises(ValueError):
                audit(folder,"a","other",[1])
            data.write_text("y")
            with self.assertRaises(ValueError):
                audit(folder,"a","p",[1])

    def test_post_qualification(self):
        with TemporaryDirectory() as temp, patch.object(qualify.subprocess,"Popen") as start:
            out = Path(temp)
            qualify.investigate(out)
            start.assert_not_called()
            (out/"local.json").write_text("{}")
            qualify.investigate(out)
            self.assertEqual(start.call_args.args[0][-2:],["--receipt",str(out/"local.json")])
            self.assertTrue(start.call_args.kwargs["start_new_session"])
            start.side_effect = OSError("offline")
            with patch("builtins.print") as message:
                qualify.investigate(out)
                self.assertIn("deferred",message.call_args.args[0])

    def test_ring_candidate_pin(self):
        from tools import forever_ring_explore as ring
        live = {"build": "1.60.1.71619", "commit": "b"*40}
        pin = json.dumps({"live": live}).encode()
        replay = b"current header"
        with TemporaryDirectory() as tmp, patch.object(ring, "ROOT", Path(tmp)):
            source = Path(tmp)/"tests/replay_forever_wishlist_ring.lua"
            source.parent.mkdir()
            source.write_bytes(replay)
            with patch("subprocess.check_output", side_effect=[pin, replay]):
                self.assertEqual(ring.candidate_inputs("a"*40), live)
            source.write_bytes(b"old header")
            with patch("subprocess.check_output", side_effect=[pin, replay]):
                with self.assertRaisesRegex(ValueError, "Ring replay"):
                    ring.candidate_inputs("a"*40)

    def test_ring_route(self):
        for seed in range(100):
            self.assertEqual(len(list(route(seed,120))),120)
        steps = list(route(35,1))
        lines = ["walk-start\tBS\tBS\twishlist\t1",
                 "publication\tBS\twishlist\tsettled\tWS\tWS\t1",
                 "walk\tBS\tBS\twishlist\tWS\tWS", "ring-complete\t1\tWS"]
        validate(lines,steps)
        with self.assertRaises(ValueError):
            validate([lines[0],lines[1].replace("WS","BS"),*lines[2:]],steps)
        with self.assertRaises(ValueError):
            validate(lines[:1]+lines[2:],steps)

    def test_missed_week(self):
        with TemporaryDirectory() as temp:
            store = Path(temp)
            self.assertFalse(due(store,dt.date(2026,12,15)))
            self.assertTrue(due(store,dt.date(2026,12,17)))
            (store/"last-weekly.txt").write_text("2026-12-17")
            self.assertFalse(due(store,dt.date(2026,12,18)))
            self.assertTrue(due(store,dt.date(2026,12,23)))

    def test_reduction(self):
        self.assertEqual(sequence(5,20),sequence(5,20))
        self.assertEqual(reduce_failure(list("abcde"),lambda s:"d" in s and "b" in s),(["b","d"],True))
        self.assertFalse(reduce_failure(list("abc"),lambda s:False,1)[1])

    def test_duplicate_and_stale(self):
        with closing(sqlite3.connect(":memory:")) as db, db:
            for commit in ("a","a","b"):
                record(db,dict(commit=commit,package=commit,issues=[["hosts","case","idle",1]],
                               cases={},reports={"hosts":dict(sha256=commit)}))
            self.assertEqual(db.execute("SELECT count(*) FROM defects").fetchone()[0],1)
            self.assertEqual(db.execute("SELECT count(*) FROM observations").fetchone()[0],2)
        with TemporaryDirectory() as temp:
            root=Path(temp)
            (root/"manifest.json").write_text(json.dumps(dict(commit="stale",archive_sha256="x")))
            with self.assertRaises(ValueError):
                analyze(root)
