import json, unittest, copy
from pathlib import Path
from roadmap_unit_economics import model

class EconomicsTest(unittest.TestCase):
    def setUp(self):
        self.cfg=json.loads((Path(__file__).resolve().parents[1]/"docs/production/financial_assumptions.json").read_text())
    def test_scenarios(self):
        rows=model(self.cfg)
        self.assertEqual(len(rows),24)
        row=next(r for r in rows if r["scenario"]=="base" and r["users"]==1000 and r["conversion"]==0.05)
        self.assertAlmostEqual(row["net_revenue"],1047.15,places=1)
        self.assertEqual(row["variable_cost"],835.0)
        self.assertAlmostEqual(row["contribution"],-987.85,places=1)
    def test_costs_monotonic(self):
        rows=model(self.cfg)
        self.assertLess(next(x["contribution"] for x in rows if x["scenario"]=="stress"),rows[0]["contribution"])
    def test_invalid_inputs(self):
        cfg=copy.deepcopy(self.cfg); cfg["conversion"]=[1.1]
        with self.assertRaises(ValueError):model(cfg)
        cfg=copy.deepcopy(self.cfg);cfg["scenarios"]["base"]["document"]=-1
        with self.assertRaises(ValueError):model(cfg)
if __name__=="__main__":unittest.main()
