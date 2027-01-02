"""Live view of the coding agents and load on this machine and its peers."""

import asyncio
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import time
from pathlib import Path

from rich.markup import escape
from rich.text import Text
from textual.app import App, ComposeResult
from textual.containers import Horizontal
from textual.widgets import DataTable, Footer, Static

COLLECTOR = Path(os.environ["AGENTS_COLLECTOR"])
LOCAL = socket.gethostname()
PEERS = os.environ.get("AGENTS_PEERS", "").split()
REFRESH_SECONDS = 4
GIB = 1024**3
# The same limits homelab-agent uses to place a new session.
MIN_AVAILABLE = 2 * GIB
MAX_LOAD_PER_CPU = 1.5
WORKING = {"busy", "shell"}


async def collect(host: str) -> dict | None:
    command = (
        [sys.executable, "-"]
        if host == LOCAL
        else ["ssh", "-T", "-oBatchMode=yes", "-oConnectTimeout=5", host, "python3 -"]
    )
    process = await asyncio.create_subprocess_exec(
        *command,
        stdin=asyncio.subprocess.PIPE,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.DEVNULL,
    )
    try:
        output, _ = await asyncio.wait_for(
            process.communicate(COLLECTOR.read_bytes()), 15
        )
        return json.loads(output)
    except (TimeoutError, ValueError):
        if process.returncode is None:
            process.kill()
            await process.wait()
        return None


def verdict(data: dict) -> tuple[str, str]:
    load = data["load"] / data["cpus"]
    if data["available"] < MIN_AVAILABLE:
        return "red", "full: low on memory"
    if load > MAX_LOAD_PER_CPU:
        return "red", "overloaded: CPU"
    if load > 0.8 or data["available"] < 2 * MIN_AVAILABLE:
        return "yellow", "busy: room for a light agent"
    return "green", "room for more agents"


def best_host(hosts: dict[str, dict | None]) -> str | None:
    """The machine with the most room, ranked as homelab-agent ranks them."""
    ranked = [
        (d["load"] / d["cpus"] <= MAX_LOAD_PER_CPU, d["available"], host)
        for host, d in hosts.items()
        if d and d["available"] >= MIN_AVAILABLE
    ]
    return max(ranked)[2] if ranked else None


def bar(percent: float, width: int = 18) -> str:
    percent = max(0, min(100, percent))
    color = "green" if percent < 60 else "yellow" if percent < 85 else "red"
    filled = round(width * percent / 100)
    return f"[{color}]{'━' * filled}[/][dim]{'━' * (width - filled)}[/] {percent:3.0f}%"


def card(host: str, data: dict | None, best: str | None) -> str:
    if data is None:
        return f"[b]{host}[/]\n[red]unreachable[/]"
    color, text = verdict(data)
    used = 100 * (1 - data["available"] / data["memory"])
    waiting = sum(a["status"] == "waiting" for a in data["agents"])
    working = sum(a["status"] in WORKING for a in data["agents"])
    return "\n".join(
        [
            f"[b]{host}[/]"
            + ("  [black on green] best for a new agent [/]" * (host == best)),
            f"CPU  {bar(data['cpu'])}  load {data['load']:.1f} on {data['cpus']} CPUs",
            f"Mem  {bar(used)}  {data['available'] / GIB:.1f} GiB free",
            f"Disk {bar(100 * (1 - data['disk_free'] / data['disk']))}"
            f"  {data['disk_free'] / GIB:.0f} GiB free",
            f"{len(data['agents'])} agents, {working} working"
            + (f", [b yellow]{waiting} waiting for you[/]" if waiting else ""),
            f"[{color}]● {text}[/]",
        ]
    )


def project(agent: dict, home: str) -> str:
    path = re.sub(r"/(\.claude/worktrees|\.worktrees)/.*", "", agent["cwd"])
    path = path.removesuffix("/.checkout").replace(home, "~", 1)
    return path.replace("~/workspace/", "", 1)


def age(seconds: float) -> str:
    for size, unit in ((86400, "d"), (3600, "h"), (60, "m")):
        if seconds >= size:
            return f"{seconds / size:.0f}{unit}"
    return f"{max(0, seconds):.0f}s"


def rows(hosts: dict[str, dict | None]) -> list[tuple[str, dict, list[str]]]:
    result = []
    for host, data in hosts.items():
        for agent in sorted(
            (data or {}).get("agents", []),
            key=lambda a: (
                a["status"] != "waiting",
                a["status"] not in WORKING,
                -a["updated"],
            ),
        ):
            result.append(
                (
                    host,
                    agent,
                    [
                        host,
                        agent["status"] or "running",
                        age(data["now"] - agent["updated"]) if agent["updated"] else "",
                        agent["name"] or agent["client"],
                        project(agent, data["home"]),
                        f"{agent['cpu']}%",
                        f"{agent['rss'] / GIB:.1f}G",
                        "terminal"
                        if agent["tmux"]
                        else "web"
                        if agent["bridge"]
                        else "",
                    ],
                )
            )
    return result


def attach_command(host: str, agent: dict) -> list[str] | None:
    if not agent["tmux"]:
        return None
    target = f"={agent['tmux']}"
    if host == LOCAL:
        return ["tmux", "attach-session", "-t", target]
    return ["ssh", "-t", host, f"tmux attach-session -t '{target}'"]


class Agents(App):
    TITLE = "agents"
    CSS = """
    Screen { background: transparent; }
    #hosts { height: 8; }
    .host { width: 1fr; border: round $primary-darken-1; padding: 0 1; }
    DataTable { height: 1fr; background: transparent; }
    #hint { height: 1; padding: 0 1; color: $text-muted; }
    """
    BINDINGS = [
        ("enter", "open", "Open"),
        ("w", "web", "Open in browser"),
        ("r", "refresh_now", "Refresh"),
        ("q", "quit", "Quit"),
    ]

    def __init__(self) -> None:
        super().__init__()
        self.hosts: dict[str, dict | None] = {}
        self.shown: list[tuple[str, dict, list[str]]] = []

    def compose(self) -> ComposeResult:
        with Horizontal(id="hosts"):
            for index, host in enumerate([LOCAL, *PEERS]):
                yield Static(
                    f"[b]{host}[/]\n[dim]checking[/]", id=f"host{index}", classes="host"
                )
        yield DataTable(cursor_type="row", zebra_stripes=True)
        yield Static(
            "Enter opens the agent: its terminal if it has one, otherwise the browser.",
            id="hint",
        )
        yield Footer()

    def on_mount(self) -> None:
        self.query_one(DataTable).add_columns(
            "Machine", "Status", "For", "Agent", "Project", "CPU", "Memory", "Opens in"
        )
        for host in [LOCAL, *PEERS]:
            self.run_worker(self.watch_host(host), group=host)

    async def watch_host(self, host: str) -> None:
        while True:
            await self.update_host(host)
            await asyncio.sleep(REFRESH_SECONDS)

    async def update_host(self, host: str) -> None:
        self.hosts[host] = await collect(host)
        self.render_all()

    def render_all(self) -> None:
        order = [LOCAL, *PEERS]
        best = best_host(self.hosts) if len(self.hosts) == len(order) else None
        for index, host in enumerate(order):
            if host in self.hosts:
                self.query_one(f"#host{index}", Static).update(
                    card(host, self.hosts[host], best)
                )
        table = self.query_one(DataTable)
        selected = self.selected()
        identity = selected and (selected[0], selected[1]["cwd"], selected[1]["name"])
        self.shown = rows({h: self.hosts[h] for h in order if h in self.hosts})
        table.clear()
        for index, (host, agent, cells) in enumerate(self.shown):
            color = {"busy": "green", "shell": "green", "waiting": "bold yellow"}.get(
                agent["status"], "dim"
            )
            table.add_row(
                *[Text(c, style=color if i == 1 else "") for i, c in enumerate(cells)]
            )
            if identity == (host, agent["cwd"], agent["name"]):
                table.move_cursor(row=index)

    def selected(self) -> tuple[str, dict, list[str]] | None:
        row = self.query_one(DataTable).cursor_row
        return self.shown[row] if 0 <= row < len(self.shown) else None

    def on_data_table_row_selected(self) -> None:
        self.action_open()

    def action_open(self) -> None:
        if not (selected := self.selected()):
            return
        host, agent, _ = selected
        if command := attach_command(host, agent):
            environment = {k: v for k, v in os.environ.items() if k != "TMUX"}
            with self.suspend():
                subprocess.run(command, env=environment, check=False)
        else:
            self.action_web()

    def action_web(self) -> None:
        if not (selected := self.selected()):
            return
        if not selected[1]["bridge"]:
            self.notify(
                "This agent runs in a plain terminal, so it can't be opened here."
            )
            return
        url = f"https://claude.ai/code/{selected[1]['bridge']}"
        if shutil.which("xdg-open") and os.environ.get("WAYLAND_DISPLAY"):
            subprocess.Popen(
                ["xdg-open", url],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
        else:
            self.notify(escape(url), timeout=20)

    async def action_refresh_now(self) -> None:
        await asyncio.gather(*(self.update_host(h) for h in [LOCAL, *PEERS]))


async def snapshot() -> None:
    from rich.console import Console
    from rich.table import Table

    order = [LOCAL, *PEERS]
    hosts = dict(zip(order, await asyncio.gather(*(collect(h) for h in order))))
    console = Console()
    for host in order:
        console.print(card(host, hosts[host], best_host(hosts)), "")
    table = Table(
        "Machine", "Status", "For", "Agent", "Project", "CPU", "Memory", "Opens in"
    )
    for _, _, cells in rows(hosts):
        table.add_row(*map(escape, cells))
    console.print(table)


if __name__ == "__main__":
    if "--once" in sys.argv[1:]:
        asyncio.run(snapshot())
    else:
        Agents().run()
