import io
import runpy
import unittest
from contextlib import redirect_stdout
from pathlib import Path

scripts = Path(__file__).resolve().parents[1] / "home/scripts"
health = runpy.run_path(str(scripts / "laptop-health"))
audit = runpy.run_path(str(scripts / "laptop-cache-audit"))


class Insights(unittest.TestCase):
    def test_baseline(self):
        old = {
            "ts": 1,
            "generation": 1,
            "load": 1,
            "battery": 1,
            "watts": 6,
            "free_gib": 100,
        }
        new = {**old, "ts": 86401, "generation": 2, "watts": 14, "free_gib": 91}
        compare = health["compare"]
        for control in [old | {"battery": 0}, old | {"load": 7}]:
            self.assertNotIn("watts_delta", compare([control] * 12 + [new] * 6, new))
        with redirect_stdout(io.StringIO()) as output:
            rows = [old] * 12
            self.assertEqual(compare(rows + [new] * 5, new), {"growth_gib": 9})
            self.assertEqual(
                compare(rows + [new | {"watts": 6}] * 5 + [new], new)["watts_delta"], 0
            )
            self.assertEqual(output.getvalue(), "")
            self.assertEqual(compare(rows + [new] * 6, new)["watts_delta"], 8)
            self.assertIn("metric=watts generation=2 baseline=1", output.getvalue())

    def test_plan(self):
        size = 8 << 20
        info = {
            "narSize": size,
            "signatures": ["cache.nixos.org-1:test"],
            "references": [],
        }
        paths = {"root": info | {"references": ["dep"]}, "dep": info}
        data = {"missing": [{"public": True, "size": size, "path": "root"}]}
        self.assertEqual(audit["plan"](paths, data, size), [])
        self.assertEqual(audit["plan"](paths, data, size * 2), ["root"])
        paths["dep"] = info | {"signatures": []}
        self.assertEqual(audit["plan"](paths, data, size * 2), [])

    def test_smart(self):
        log = {
            "percentage_used": 3,
            "media_errors": 1,
            "available_spare": 99,
            "critical_warning": 2,
            "data_units_written": 1000000,
        }
        self.assertEqual(
            health["smart"]({"nvme_smart_health_information_log": log}),
            {
                "wear": 3,
                "media_errors": 1,
                "spare": 99,
                "critical": 2,
                "written_tb": 0.51,
            },
        )


if __name__ == "__main__":
    unittest.main()
