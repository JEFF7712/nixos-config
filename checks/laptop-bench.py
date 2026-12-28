"""Sample the active Zenbook configuration without changing system policy."""

import argparse
import concurrent.futures
import json
import math
import os
import platform
import random
import statistics
import subprocess
import time
import zlib
from pathlib import Path

CPU = Path("/sys/devices/system/cpu")
AC = Path("/sys/class/power_supply/ADP1/online")
PROFILE = Path("/sys/firmware/acpi/platform_profile")
LIMIT = Path("/sys/class/powercap/intel-rapl-mmio:0/constraint_0_power_limit_uw")
GPU_STATUS = Path("/sys/bus/pci/devices/0000:01:00.0/power/runtime_status")


def pressure_us() -> int:
    return int(read(Path("/proc/pressure/cpu")).splitlines()[0].split("total=")[1])


def read(path: Path) -> str:
    return path.read_text().strip()


def cpus(kind: str) -> set[int]:
    allowed = os.sched_getaffinity(0)
    if kind == "all":
        return allowed
    selected: set[int] = set()
    for item in read(Path(f"/sys/devices/cpu_{kind}/cpus")).split(","):
        span = [int(n) for n in item.split("-")]
        selected.update(range(span[0], span[-1] + 1))
    if not selected & allowed:
        raise ValueError(f"No accessible {kind} CPUs")
    return selected & allowed


def worker(data: bytes, end: float, mask: set[int], nice: int) -> int:
    os.sched_setaffinity(0, mask)
    if nice:
        os.nice(nice)
    blocks = 0
    while time.monotonic() < end:
        zlib.compress(data, 1)
        blocks += 1
    return blocks


def command_ms() -> float:
    start = time.monotonic()
    subprocess.run(["fish", "-ic", "exit"], check=True, capture_output=True, timeout=5)
    return 1000 * (time.monotonic() - start)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--workers", type=int, default=0)
    parser.add_argument("--windows", type=int, default=3)
    parser.add_argument("--cores", choices=["all", "core", "atom"], default="all")
    parser.add_argument("--nice", type=int, choices=[0, 10], default=0)
    args = parser.parse_args()
    if not 0 <= args.workers <= len(cpus("all")) or not 1 <= args.windows <= 60:
        parser.error("Use 0 to one worker per logical CPU and 1 to 60 windows")
    mask = cpus(args.cores)
    hw = {read(p): p.parent for p in Path("/sys/class/hwmon").glob("hwmon*/name")}
    temp = hw["coretemp"] / "temp1_input"
    fan = hw["asus"] / "fan1_input"
    zones = {
        read(p): p.parent / "temp"
        for p in Path("/sys/class/thermal").glob("thermal_zone*/type")
    }
    throttle = CPU / "cpu0/thermal_throttle/package_throttle_total_time_ms"
    profile = read(PROFILE)
    data = random.Random(42).randbytes(262144)
    for index in range(args.windows):
        if read(AC) != "1" or read(PROFILE) != profile:
            raise SystemExit("Requires AC and a stable platform profile")
        throttled = int(read(throttle))
        pressure = pressure_us()
        limits: list[int] = []
        latency: list[float] = []
        temperatures: list[int] = []
        sen4: list[int] = []
        gpu_states: set[str] = set()
        with concurrent.futures.ThreadPoolExecutor(max(1, args.workers)) as pool:
            start = time.monotonic()
            end = start + 5
            jobs = [
                pool.submit(worker, data, end, mask, args.nice)
                for _ in range(args.workers)
            ]
            while time.monotonic() < end:
                temperatures.append(int(read(temp)))
                sen4.append(int(read(zones["SEN4"])))
                gpu_states.add(read(GPU_STATUS))
                limits.append(int(read(LIMIT)))
                if read(AC) != "1" or read(PROFILE) != profile:
                    raise SystemExit("Power source or profile changed")
                latency.append(command_ms())
                time.sleep(0.2)
            blocks = sum(job.result() for job in jobs)
        print(
            json.dumps(
                {
                    **vars(args),
                    "kernel": platform.release(),
                    "profile": profile,
                    "window": index + 1,
                    "blocks": blocks,
                    "cpu_pressure_pct": round(
                        (pressure_us() - pressure) / (time.monotonic() - start) / 10000,
                        2,
                    ),
                    "pl1_min_w": min(limits) / 1e6,
                    "pl1_max_w": max(limits) / 1e6,
                    "samples": len(latency),
                    "fish_median_ms": round(statistics.median(latency), 1),
                    "fish_p95_ms": round(
                        sorted(latency)[math.ceil(len(latency) * 0.95) - 1], 1
                    ),
                    "cpu_peak_c": max(temperatures) / 1000,
                    "sen4_min_c": min(sen4) / 1000,
                    "sen4_max_c": max(sen4) / 1000,
                    "gpu_runtime_states": sorted(gpu_states),
                    "fan_rpm": int(read(fan)),
                    "throttle_ms": int(read(throttle)) - throttled,
                }
            ),
            flush=True,
        )


if __name__ == "__main__":
    main()
