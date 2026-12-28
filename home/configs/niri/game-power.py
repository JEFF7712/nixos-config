import asyncio
import json
import re
import subprocess
from pathlib import Path

AC = Path("/sys/class/power_supply/ADP1/online")
GAME = re.compile(r"com\.mojang\.minecraft|steam_app_\d+|gamescope", re.IGNORECASE)


class GamePower:
    def __init__(self):
        self.games = set()
        self.focus = None
        self.hold = None

    def update(self, event):
        if "WindowsChanged" in event:
            self.games.clear()
            self.focus = None
            for window in event["WindowsChanged"]["windows"]:
                self.window(window)
        elif "WindowOpenedOrChanged" in event:
            self.window(event["WindowOpenedOrChanged"]["window"])
        elif "WindowClosed" in event:
            self.games.discard(event["WindowClosed"]["id"])
        elif "WindowFocusChanged" in event:
            self.focus = event["WindowFocusChanged"]["id"]
        elif "power" not in event:
            return

        if self.focus in self.games and AC.read_text().strip() == "1":
            # A manual override cancels the hold until focus or AC changes.
            if self.hold is None:
                self.hold = subprocess.Popen(
                    [
                        "powerprofilesctl",
                        "launch",
                        "--profile",
                        "performance",
                        "--appid",
                        "niri-game-power",
                        "--reason",
                        "Focused game on AC",
                        "sleep",
                        "infinity",
                    ]
                )
        elif self.hold is not None:
            self.hold.terminate()
            self.hold.wait(timeout=3)
            self.hold = None

    def window(self, window):
        key = window["id"]
        if GAME.fullmatch(window["app_id"] or ""):
            self.games.add(key)
        else:
            self.games.discard(key)
        if window["is_focused"]:
            self.focus = key


async def watch(power, *command):
    process = await asyncio.create_subprocess_exec(
        *command, stdout=asyncio.subprocess.PIPE, limit=2**22
    )
    async for line in process.stdout:
        power.update(json.loads(line) if command[0] == "niri" else {"power": True})
    raise RuntimeError(f"{command[0]} stream closed")


async def main():
    power = GamePower()
    await asyncio.gather(
        watch(power, "niri", "msg", "-j", "event-stream"),
        watch(
            power,
            "stdbuf",
            "-oL",
            "udevadm",
            "monitor",
            "--udev",
            "--subsystem-match=power_supply",
        ),
    )


if __name__ == "__main__" and AC.exists():
    asyncio.run(main())
