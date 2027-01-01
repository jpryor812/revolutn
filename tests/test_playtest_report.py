"""Standalone Python checks for replay handling and live report generation."""
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import playtest


class PlaytestReport(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)

    def record(self, segment, parent, *events):
        path = self.root / (segment + ".jsonl")
        header = dict(format=1, segment=segment, parent=parent)
        with path.open("w") as stream:
            for i, (kind, data) in enumerate([("start", header), *events], 1):
                print(json.dumps(dict(seq=i, day=1, event=kind, data=data)), file=stream)
            stream.write('{"seq":')  # another record is being written

    def test_replay_follows_exact_save(self):
        self.record("1-1-1", {}, ("trade/accepted", {"id":1, "expected_cents":640, "pay_day":4}),
                    ("issues", {"discarded":1}))
        self.record("2-1-1", {"segment":"1-1-1","seq":2}, ("issues", {"kept":2}))
        self.record("3-1-1", {"segment":"2-1-1","seq":2}, ("trade/paid",
                    dict(id=1,city="Havana",state="done",crates=20,landed=20,paid=115,overhead=6,departure=1440)))
        data = playtest.summarize(playtest.history(self.root,"3-1-1"))
        self.assertEqual(data["issues"],[{"location":"kept","count":2}])
        self.assertEqual(data["orders"][0]["forecast_cents"],640)
        self.assertEqual(data["orders"][0]["after_direct_costs"],109)
        self.assertEqual(data["orders"][0]["sailed"],2)
        playtest.export(self.root,data,"3-1-1")
        self.assertIn("Havana",(self.root/"report.html").read_text())

    def test_bad_ancestry(self):
        for key in ["1-1-1","../outside"]:
            self.record("1-1-1",{"segment":key,"seq":1})
            with self.assertRaises(ValueError):
                playtest.history(self.root,"1-1-1")

    def test_standings(self):
        def close(day, scores, sold):
            firms = [dict(cash=120,value=v,marks=n,debt=0,staff=12,ships=1)
                     for v,n in zip([100,200,100,20], scores)]
            data = dict(companies=firms, stats={}, happiness=20, bids=[],
                        cities={"havana":{str(i):dict(sold=n, gross=n*6) for i,n in enumerate(sold)}},
                        books=dict(cash=120,wages=0,sales=0,trading=0,net=0),
                        farm=dict(trees=16,cycle_min=360,stored=0,capacity=80))
            return dict(day=day, event="closed", data=data)

        events = [close(4,[1,3,3,2],[]), close(5,[4,4,3,2],[10,20]), close(6,[5,4,4,3],[10,0,20,40])]
        data = playtest.summarize(events)
        rows = data["companies"]
        self.assertIsNone(rows[0]["market_share_pct"])
        self.assertIsNone(rows[0]["score_change"])
        self.assertEqual([r["score_rank"] for r in rows[:4]], [4,1,1,3])
        self.assertEqual([r["score_vs_you"] for r in rows[-4:]], [0,-1,-1,-2])
        self.assertEqual(rows[4]["score_change"],3)
        self.assertEqual(rows[8]["value_rank"],2)
        self.assertEqual(rows[8]["market_share_pct"],20)
        self.assertIn("tied for first", playtest.findings(playtest.summarize(events[:2])))
        self.assertIn("2 points behind Imperial Fruit and El Dorado",
                      playtest.findings(playtest.summarize(events[:1])))
        html = playtest.dashboard(data,"1-1-1")
        self.assertIn("Company score",html)
        self.assertEqual(html.count("<article hidden>"),2)
        self.assertIn("<article><h3>After Day 6",html)

    def test_single_day(self):
        stats = {"menu_frames":120,"menu_ms":4000,"storage_samples":6,"storage_full":2,
                 "storage_sum_pct":450,"page_ms/Shipping":4000,"rebuilds/Shipping":2,
                 "rebuild_us/Shipping":28000,"slowest_us/Shipping":21000,
                 "work/farmer/idle":4}
        close = dict(stats=stats,books=dict(cash=125,wages=96,sales=200,trading=104,net=104),
                     companies=[dict(cash=29,value=5520,marks=1,debt=0,staff=12)]*4,
                     farm=dict(trees=16,cycle_min=300,stored=40,capacity=80),bids=[],cities={},happiness=28)
        self.record("1-1-1", {}, ("closed",close))
        data = playtest.summarize(playtest.history(self.root,"1-1-1"))
        self.assertEqual(data["days"][0]["full_pct"],33.3)
        self.assertEqual(data["days"][0]["menu_fps"],30)
        self.assertEqual(data["menus"][0]["mean_ms"],14)
        self.assertEqual(data["work"][0]["samples"],4)
        self.assertIn("Company value",playtest.dashboard(data,"1-1-1"))


if __name__ == "__main__":
    unittest.main()
