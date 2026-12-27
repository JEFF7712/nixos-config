import json
import os
import subprocess
import time
from dataclasses import dataclass
from pathlib import Path


def read(path: Path) -> str:
    try:
        return path.read_text().strip()
    except OSError:
        return ""


def number(path: Path) -> int | None:
    value = read(path)
    return int(value) if value.isdigit() else None


@dataclass
class Policy:
    previous: str = ""
    demand: int = 0
    idle: int = 0
    hold_until: float = 0
    retry_at: float = 0

    def decide(
        self, now: float, ac: bool, current: str, cores: float, cpu: int, skin: int
    ) -> str | None:
        if not ac:
            self.previous = ""
            self.hold_until = self.demand = self.idle = 0
            return None
        if self.previous and self.previous != current:
            self.hold_until = now + 1800
            self.demand = self.idle = 0
        self.previous = current
        if current not in ("balanced", "performance") or now < self.hold_until:
            return None
        self.demand = self.demand + 1 if cores >= 3 else 0
        self.idle = self.idle + 1 if cores < 1.5 else 0
        if cpu >= 95000 or skin >= 60000:
            self.retry_at = now + 60
            self.demand = 0
            return "balanced" if current == "performance" else None
        if current == "performance" and self.idle >= 4:
            return "balanced"
        if (
            current == "balanced"
            and self.demand >= 3
            and now >= self.retry_at
            and cpu < 90000
            and skin < 58000
        ):
            return "performance"
        return None


def snapshot() -> dict:
    lines = Path("/proc/stat").read_text().splitlines()
    ticks = [int(v) for v in lines[0].split()[1:9]]
    idle = list(Path("/sys/devices/system/cpu").glob("cpu[0-9]*/cpuidle/state*"))
    return {
        "time": time.monotonic(),
        "busy": sum(ticks) - ticks[3] - ticks[4],
        "interrupts": int(next(l for l in lines if l.startswith("intr ")).split()[1]),
        "switches": int(next(l for l in lines if l.startswith("ctxt ")).split()[1]),
        "exits": sum(number(p / "usage") or 0 for p in idle),
        "deep": sum(number(p / "time") or 0 for p in idle if p.name == "state3"),
        "uj": number(Path("/sys/class/powercap/intel-rapl:0/energy_uj")),
    }


def measure(old: dict, new: dict) -> dict:
    elapsed = new["time"] - old["time"]
    stats = {
        key + "_s": round((new[key] - old[key]) / elapsed)
        for key in ("interrupts", "switches", "exits")
    }
    stats["cores"] = round(
        (new["busy"] - old["busy"]) / os.sysconf("SC_CLK_TCK") / elapsed, 2
    )
    stats["c3_pct"] = round(
        (new["deep"] - old["deep"]) / 10000 / elapsed / (os.cpu_count() or 1), 1
    )
    if old["uj"] is not None and new["uj"] is not None:
        delta = new["uj"] - old["uj"]
        if delta < 0:
            delta += (
                number(Path("/sys/class/powercap/intel-rapl:0/max_energy_range_uj"))
                or 0
            )
        if delta >= 0:
            stats["package_w"] = round(delta / 1e6 / elapsed, 2)
    return stats


def main() -> None:
    policy = Policy()
    old = snapshot()
    path = Path(os.environ["RUNTIME_DIRECTORY"])
    last = 0.0
    while True:
        time.sleep(5)
        new = snapshot()
        stats = measure(old, new)
        old = new
        zones = {
            read(p / "type"): number(p / "temp")
            for p in Path("/sys/class/thermal").glob("thermal_zone*")
        }
        cpu, skin = zones.get("x86_pkg_temp"), zones.get("SEN4")
        ac = read(Path("/sys/class/power_supply/ADP1/online")) == "1"
        profile = read(Path("/sys/firmware/acpi/platform_profile"))
        now = new["time"]
        if cpu is None or skin is None:
            continue
        stats.update(ac=int(ac), profile=profile, cpu_c=cpu / 1000, sen4_c=skin / 1000)
        cpu_root = Path("/sys/devices/system/cpu")
        stats["no_turbo"] = number(cpu_root / "intel_pstate/no_turbo")
        stats["epp"] = read(cpu_root / "cpu0/cpufreq/energy_performance_preference")
        battery = Path("/sys/class/power_supply/BAT0")
        if read(battery / "status") == "Discharging":
            amps, volts = (
                number(battery / "current_now"),
                number(battery / "voltage_now"),
            )
            if amps is not None and volts is not None:
                stats["battery_w"] = round(amps * volts / 1e12, 2)
        target = policy.decide(now, ac, profile, stats["cores"], cpu, skin)
        if target:
            holds = subprocess.check_output(
                ["powerprofilesctl", "list-holds"], text=True, timeout=5
            )
            if (
                not holds.strip()
                and read(Path("/sys/class/power_supply/ADP1/online")) == "1"
            ):
                subprocess.run(
                    ["powerprofilesctl", "set", target], check=True, timeout=5
                )
                policy.previous = target
                stats["selected"] = target
        if target or now - last >= 30:
            print(
                "zenbook_thermal", *(f"{k}={v}" for k, v in stats.items()), flush=True
            )
            last = now
        temp = path / "next"
        temp.write_text(json.dumps(stats))
        temp.replace(path / "status.json")


if __name__ == "__main__":
    main()
