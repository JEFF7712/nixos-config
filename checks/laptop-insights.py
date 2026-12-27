import io
import runpy
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest.mock import Mock, patch

scripts = Path(__file__).resolve().parents[1] / "home/scripts"
health = runpy.run_path(str(scripts / "laptop-health"))
audit = runpy.run_path(str(scripts / "laptop-cache-audit"))


ops = runpy.run_path(str(scripts / "laptop-ops"))


class Insights(unittest.TestCase):
    def test_active_generation(self):
        parse = health["active_generation"]
        self.assertEqual(
            parse("comin-31-link /active", "/active"),
            {"generation": 31, "profile": "comin"},
        )
        self.assertEqual(parse("system-184-link /local", "/active"), {})
        self.assertEqual(parse("", "/active"), {})
        old = {"generation": 184, "ts": 1, "switch_seconds": 10}
        new = {"generation": 31, "profile": "comin", "ts": 2, "switch_seconds": 180}
        self.assertEqual(health["compare"]([old] * 3 + [new], new), {})

    def test_network(self):
        profile = ops["profile"]
        for expected, replies in [
            ("offline", [""]),
            ("metered", ["default dev wlo1", "yes"]),
            ("home", ["default dev wlo1", "no", "dev wlo1 src 10.0.20.50"]),
            (
                "remote",
                ["default dev wlo1", "no (guessed)", "dev wt0 src 100.94.191.33"],
            ),
            ("away", ["default dev wlo1", "no", "dev wlo1 src 192.168.1.180"]),
        ]:
            with patch.dict(profile.__globals__, run=Mock(side_effect=replies)):
                self.assertEqual(profile(), expected)

    def test_worker(self):
        self.assertEqual(ops["jobs"]("topology"), ["topology"])
        for unsafe in ("topology topology", "--impure", "", "topology; shutdown"):
            with self.assertRaises(ValueError):
                ops["jobs"](unsafe)
        available = ops["available"]
        for locked, ac, cool in (
            (False, True, True),
            (True, False, True),
            (True, True, False),
            (True, True, True),
        ):
            with patch.dict(
                available.__globals__,
                run=Mock(return_value=locked),
                ready=Mock(return_value=ac),
                cool=Mock(return_value=cool),
            ):
                self.assertEqual(available(), locked and ac and cool)

    def test_recurring_lookup(self):
        path = "/nix/store/" + "a" * 32 + "-tool"
        info = {
            "narSize": 10 << 20,
            "references": [],
            "signatures": ["cache.nixos.org-1:test"],
        }
        data = {"missing": [{"path": path, "size": info["narSize"], "public": True}]}
        for count in (0, 1, 2):
            self.assertEqual(
                audit["adaptive"]({path: info}, data, {"a" * 12: count}),
                [path] if count >= 2 else [],
            )
        self.assertEqual(
            audit["adaptive"]({path: info | {"narSize": 2 << 30}}, data, {"a" * 12: 5}),
            [],
        )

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
