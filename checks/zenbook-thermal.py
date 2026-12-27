import runpy
import unittest
from pathlib import Path

module = runpy.run_path(
    str(Path(__file__).resolve().parents[1] / "modules/nixos/zenbook-thermal.py")
)
Policy = module["Policy"]


class ThermalTests(unittest.TestCase):
    def test_load_and_cooldown(self):
        p = Policy()

        def sample(t, cores=4, temp=80000, skin=54000):
            target = p.decide(t, True, p.previous or "balanced", cores, temp, skin)
            if target:
                p.previous = target
            return target

        self.assertEqual([sample(t) for t in (5, 10, 15)], [None, None, "performance"])
        self.assertEqual(sample(20, skin=60000), "balanced")
        for t in range(25, 80, 5):
            self.assertIsNone(sample(t))
        self.assertEqual(sample(80), "performance")
        self.assertEqual(sample(85, temp=95000), "balanced")

    def test_idle_and_manual(self):
        p = Policy()
        self.assertEqual(
            [
                p.decide(t, True, "performance", 0, 55000, 45000)
                for t in (5, 10, 15, 20)
            ],
            [None, None, None, "balanced"],
        )
        p.previous = "balanced"
        for t in (25, 30, 35, 40, 45, 50):
            self.assertIsNone(p.decide(t, True, "performance", 0, 55000, 45000))
        self.assertIsNone(p.decide(55, False, "performance", 0, 98000, 65000))
        self.assertEqual(p.hold_until, 0)
        self.assertIsNone(p.decide(60, True, "quiet", 5, 55000, 45000))

    def test_energy(self):
        old = {
            "time": 1,
            "busy": 0,
            "interrupts": 0,
            "switches": 0,
            "exits": 0,
            "deep": 0,
            "uj": 100,
        }
        new = dict(old, time=6, uj=50000100)
        self.assertEqual(module["measure"](old, new)["package_w"], 10)


if __name__ == "__main__":
    unittest.main()
