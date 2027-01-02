"""Print this machine's load and running agents as JSON.

The dashboard pipes this file to `python3 -` over SSH, so it uses only the
standard library and nothing has to be installed first.
"""

import json
import os
import subprocess
import time
from pathlib import Path

SAMPLE_SECONDS = 0.6
TERMINAL_AGENTS = {"codex", "opencode", "cursor-agent", "pi"}


def processes() -> dict[int, dict]:
    found = {}
    for entry in Path("/proc").iterdir():
        if not entry.name.isdigit():
            continue
        try:
            text = (entry / "stat").read_text()
        except OSError:
            continue
        name = text[text.index("(") + 1 : text.rindex(")")]
        fields = text[text.rindex(")") + 2 :].split()
        found[int(entry.name)] = {
            "name": name,
            "parent": int(fields[1]),
            "tty": int(fields[4]),
            "ticks": int(fields[11]) + int(fields[12]),
            "start": fields[19],
            "rss": int(fields[21]) * os.sysconf("SC_PAGE_SIZE"),
        }
    return found


def cpu_times() -> tuple[int, int]:
    fields = [
        int(x) for x in Path("/proc/stat").read_text().split("\n")[0].split()[1:9]
    ]
    return sum(fields), fields[3] + fields[4]


def run(*command: str) -> str:
    try:
        return subprocess.run(
            command, capture_output=True, text=True, timeout=5, check=False
        ).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


def read_link(pid: int, name: str) -> str:
    try:
        return os.readlink(f"/proc/{pid}/{name}")
    except OSError:
        return ""


def main() -> None:
    before, (total_before, idle_before) = processes(), cpu_times()
    time.sleep(SAMPLE_SECONDS)
    now, (total_after, idle_after) = processes(), cpu_times()
    elapsed = SAMPLE_SECONDS * os.sysconf("SC_CLK_TCK")

    children: dict[int, list[int]] = {}
    for pid, info in now.items():
        children.setdefault(info["parent"], []).append(pid)

    def tree(pid: int) -> list[int]:
        pids, queue = [], [pid]
        while queue:
            current = queue.pop()
            pids.append(current)
            queue.extend(children.get(current, []))
        return pids

    panes = {}
    for line in run(
        "tmux", "list-panes", "-a", "-F", "#{pane_pid} #{session_name}"
    ).splitlines():
        pid, _, session = line.partition(" ")
        panes[int(pid)] = session

    def tmux_session(pid: int) -> str:
        while pid in now:
            if pid in panes:
                return panes[pid]
            pid = now[pid]["parent"]
        return ""

    def usage(pid: int) -> dict:
        pids = tree(pid)
        ticks = sum(
            max(0, now[p]["ticks"] - before[p]["ticks"]) for p in pids if p in before
        )
        return {
            "cpu": round(100 * ticks / elapsed),
            "rss": sum(now[p]["rss"] for p in pids),
            "tmux": tmux_session(pid),
        }

    agents, claimed = [], set()
    for path in (Path.home() / ".claude/sessions").glob("*.json"):
        try:
            session = json.loads(path.read_text())
            pid = int(session["pid"])
        except (OSError, ValueError, KeyError):
            continue
        # A dead session's file can outlive it, and its PID can be reused.
        if pid not in now or str(session.get("procStart")) != now[pid]["start"]:
            continue
        claimed.update(tree(pid))
        agents.append(
            {
                "client": "claude",
                "name": session.get("name") or "",
                "status": session.get("status") or "",
                "updated": (session.get("statusUpdatedAt") or 0) / 1000,
                "cwd": session.get("cwd") or "",
                "bridge": session.get("bridgeSessionId") or "",
                **usage(pid),
            }
        )
    for pid, info in now.items():
        parent = now.get(info["parent"], {})
        if (
            info["name"] in TERMINAL_AGENTS
            and info["tty"]
            and pid not in claimed
            and parent.get("name") != info["name"]
        ):
            agents.append(
                {
                    "client": info["name"],
                    "name": "",
                    "status": "",
                    "updated": 0,
                    "cwd": read_link(pid, "cwd"),
                    "bridge": "",
                    **usage(pid),
                }
            )

    memory = {
        key: int(value.split()[0]) * 1024
        for key, value in (
            line.split(":", 1)
            for line in Path("/proc/meminfo").read_text().splitlines()
        )
    }
    disk = os.statvfs("/")
    print(
        json.dumps(
            {
                "home": str(Path.home()),
                "now": time.time(),
                "cpus": os.cpu_count(),
                "load": os.getloadavg()[0],
                "cpu": round(
                    100
                    * (
                        1
                        - (idle_after - idle_before)
                        / max(1, total_after - total_before)
                    )
                ),
                "memory": memory["MemTotal"],
                "available": memory["MemAvailable"],
                "swap": memory["SwapTotal"],
                "swap_used": memory["SwapTotal"] - memory["SwapFree"],
                "disk": disk.f_blocks * disk.f_frsize,
                "disk_free": disk.f_bavail * disk.f_frsize,
                "agents": agents,
            }
        )
    )


main()
