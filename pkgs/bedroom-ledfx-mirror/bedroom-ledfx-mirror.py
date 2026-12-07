"""Mirror the Home Assistant music director's bedroom strip and matrix in laptop LedFx."""

import asyncio
import json
import logging
import os
import signal
import subprocess
from collections.abc import Callable
from urllib.error import HTTPError, URLError
from urllib.parse import urlsplit
from urllib.request import Request, urlopen

import websockets

MODE = "input_boolean.bedroom_music_mode"
DIRECTOR = "sensor.music_director_bedroom"
STRIP = "bedroom-led-strip"
MATRIX = "bedroom-matrix-2d"
STRIP_DEVICE = {
    "id": STRIP,
    "type": "wled",
    "config": {
        "name": "Bedroom LED Strip",
        "ip_address": "10.0.20.114",
        "pixel_count": 91,
        "sync_mode": "DDP",
        "refresh_rate": 62,
    },
}
# The laptop streamer's DDP receiver, which forwards frames to the matrix.
MATRIX_DDP = ("127.0.0.1", 4048)
MATRIX_DEVICE = {
    "id": "bedroom-matrix-ddp",
    "type": "ddp",
    "config": {
        "name": "Bedroom Matrix DDP",
        "ip_address": MATRIX_DDP[0],
        "port": MATRIX_DDP[1],
        "pixel_count": 4096,
    },
}
LOG = logging.getLogger("bedroom-ledfx-mirror")


class Rejected(RuntimeError):
    pass


def ledfx(method: str, path: str, body: dict | None = None) -> dict:
    request = Request(
        f"http://127.0.0.1:8888{path}",
        data=None if body is None else json.dumps(body).encode(),
        headers={"Content-Type": "application/json"},
        method=method,
    )
    try:
        with urlopen(request, timeout=1) as response:
            result = json.load(response)
    except HTTPError as error:
        error.close()
        raise Rejected(f"{method} {path}: HTTP {error.code}") from error
    if result.get("status") in ("failed", "error"):
        raise Rejected(f"{method} {path}: {result.get('payload', {}).get('reason')}")
    return result


def command(*args: str) -> str:
    return subprocess.check_output(args, text=True, timeout=2, stderr=subprocess.PIPE)


def use_output_monitor() -> None:
    outputs = json.loads(command("pactl", "-f", "json", "list", "source-outputs"))
    captures = [
        output
        for output in outputs
        if output["properties"].get("application.process.user") == "ledfx"
    ]
    if not captures:
        return
    sink = command("pactl", "get-default-sink").strip()
    sources = json.loads(command("pactl", "-f", "json", "list", "sources"))
    monitor = next(
        (source for source in sources if source["name"] == f"{sink}.monitor"), None
    )
    if monitor is not None:
        for capture in captures:
            if capture["source"] != monitor["index"]:
                command(
                    "pactl",
                    "move-source-output",
                    str(capture["index"]),
                    monitor["name"],
                )


def ensure_virtuals() -> None:
    devices = ledfx("GET", "/api/devices")["devices"]
    if STRIP not in devices:
        ledfx("POST", "/api/devices", STRIP_DEVICE)
    # LedFx refuses a second device with the same DDP address, so reuse one.
    ddp = next(
        (
            device_id
            for device_id, device in devices.items()
            if device.get("type") == "ddp"
            and (
                device["config"].get("ip_address"),
                device["config"].get("port", 4048),
            )
            == MATRIX_DDP
        ),
        None,
    )
    if ddp is None:
        ddp = MATRIX_DEVICE["id"]
        ledfx("POST", "/api/devices", MATRIX_DEVICE)
    virtual = ledfx("GET", "/api/virtuals")["virtuals"].get(MATRIX)
    if virtual is None:
        ledfx("POST", "/api/virtuals", {"config": {"name": MATRIX, "rows": 64}})
    segments = [[ddp, 0, 4095, False]]
    if virtual is None or virtual.get("segments") != segments:
        ledfx("POST", f"/api/virtuals/{MATRIX}", {"segments": segments})


def director_attributes(states: dict) -> dict:
    """The director's attributes while it drives this LedFx, else {}."""
    if states.get(MODE, {}).get("state") != "on":
        return {}
    director = states.get(DIRECTOR, {})
    attrs = director.get("attributes", {})
    if (
        director.get("state") in ("unknown", "unavailable")
        or attrs.get("external_ledfx") is not True
    ):
        return {}
    return attrs


class Mirror:
    def __init__(self, virtual: str, attribute: str) -> None:
        self.virtual = virtual
        self.attribute = attribute
        self.effects = f"/api/virtuals/{virtual}/effects"
        self.requested: dict | None = None

    def look(self, states: dict) -> dict | None:
        looks = director_attributes(states).get(self.attribute)
        if not isinstance(looks, dict):
            return None
        look = looks.get(self.virtual)
        if (
            isinstance(look, dict)
            and isinstance(look.get("type"), str)
            and isinstance(look.get("config"), dict)
        ):
            return {"type": look["type"], "config": look["config"]}
        return None

    def apply(self, look: dict | None) -> None:
        running = ledfx("GET", self.effects)["effect"]
        if look is None:
            if running or self.requested is not None:
                ledfx("DELETE", self.effects)
                LOG.info("Cleared the %s effect", self.virtual)
            self.requested = None
            return

        effect_type = look["type"]
        if running.get("type") == effect_type and look == self.requested:
            return

        config = look["config"]
        try:
            if running.get("type") != effect_type:
                ledfx("POST", self.effects, look)
            else:
                before = running["config"]
                previous = self.requested
                if previous is not None and previous["type"] == effect_type:
                    previous_config = previous["config"]
                else:
                    previous_config = before
                changes = {
                    key: value
                    for key, value in config.items()
                    if key not in previous_config or previous_config[key] != value
                }
                if changes:
                    updated = ledfx(
                        "PUT", self.effects, {"type": effect_type, "config": changes}
                    )["effect"]["config"]
                    # LedFx 2.2.1 can return success with the old config on validation failure.
                    if any(
                        updated.get(key) == before.get(key) != value
                        for key, value in changes.items()
                    ):
                        raise Rejected("LedFx kept its previous config")
        except Rejected as error:
            LOG.warning(
                "LedFx rejected config for %s (%s); applying the type alone",
                effect_type,
                error,
            )
            try:
                ledfx("POST", self.effects, {"type": effect_type})
            except Rejected:
                ledfx("DELETE", self.effects)
                self.requested = None
                raise
        if running.get("type") != effect_type:
            LOG.info("Applied %s to %s", effect_type, self.virtual)
        self.requested = look


def reconcile(mirrors: list[Mirror], states: dict) -> None:
    looks = [mirror.look(states) for mirror in mirrors]
    try:
        ensure_virtuals()
    except URLError as error:
        if isinstance(error.reason, ConnectionRefusedError):
            if any(look is not None for look in looks):
                command("docker", "start", "ledfx-laptop")
            return
        raise
    if any(look is not None for look in looks):
        use_output_monitor()
    failure = None
    for mirror, look in zip(mirrors, looks):
        try:
            mirror.apply(look)
        except (OSError, Rejected, ValueError) as error:
            failure = failure or error
    if failure is not None:
        raise failure


class Flasher:
    """Plays each drop flash the director publishes once, on every virtual."""

    def __init__(self, virtuals: tuple[str, ...]) -> None:
        self.virtuals = virtuals
        self.seen: int | None = None

    def forget(self) -> None:
        """Take the next seq seen as already played."""
        self.seen = None

    def follow(self, states: dict) -> None:
        flash = states.get(DIRECTOR, {}).get("attributes", {}).get("flash")
        if not isinstance(flash, dict) or not isinstance(flash.get("seq"), int):
            return
        seq = flash["seq"]
        previous, self.seen = self.seen, seq
        if previous is None or seq <= previous:
            return
        tools = flash.get("tools")
        if not director_attributes(states) or not isinstance(tools, dict):
            return
        for virtual in self.virtuals:
            payload = tools.get(virtual)
            if not isinstance(payload, dict):
                continue
            try:
                ledfx("POST", f"/api/virtuals_tools/{virtual}", payload)
            except (OSError, Rejected, ValueError) as error:
                LOG.warning("Flash %s on %s failed: %s", seq, virtual, error)
            else:
                LOG.info("Flashed %s on %s", seq, virtual)


async def receive(ws) -> dict:
    return json.loads(await asyncio.wait_for(ws.recv(), timeout=5))


async def follow_ha(
    states: dict, changed: asyncio.Event, on_connect: Callable[[], None]
) -> None:
    url = urlsplit(os.environ["HASS_URL"])
    scheme = {"http": "ws", "https": "wss"}[url.scheme]
    ws_url = f"{scheme}://{url.netloc}{url.path.rstrip('/')}/api/websocket"
    delay = 1
    while True:
        try:
            async with websockets.connect(
                ws_url, open_timeout=5, close_timeout=1, ping_interval=2, ping_timeout=2
            ) as ws:
                try:
                    if (await receive(ws))["type"] != "auth_required":
                        raise RuntimeError(
                            "Expected Home Assistant authentication challenge"
                        )
                    await ws.send(
                        json.dumps(
                            {"type": "auth", "access_token": os.environ["HASS_TOKEN"]}
                        )
                    )
                    if (await receive(ws))["type"] != "auth_ok":
                        raise RuntimeError("Home Assistant authentication failed")
                    await ws.send(
                        json.dumps(
                            {
                                "id": 1,
                                "type": "subscribe_events",
                                "event_type": "state_changed",
                            }
                        )
                    )
                    result = await receive(ws)
                    if result.get("id") != 1 or not result.get("success"):
                        raise RuntimeError(
                            "Home Assistant rejected the state subscription"
                        )
                    await ws.send(json.dumps({"id": 2, "type": "get_states"}))
                    while (result := await receive(ws)).get("id") != 2:
                        pass
                    if not result.get("success"):
                        raise RuntimeError(
                            "Home Assistant rejected the initial state request"
                        )
                    on_connect()
                    states.update(
                        {
                            state["entity_id"]: state
                            for state in result["result"]
                            if state["entity_id"] in (MODE, DIRECTOR)
                        }
                    )
                    changed.set()
                    delay = 1
                    LOG.info("Connected to Home Assistant")
                    async for raw in ws:
                        data = json.loads(raw).get("event", {}).get("data", {})
                        entity = data.get("entity_id")
                        if entity in (MODE, DIRECTOR):
                            states[entity] = data.get("new_state") or {}
                            changed.set()
                finally:
                    states.clear()
                    changed.set()
        except (
            OSError,
            RuntimeError,
            ValueError,
            websockets.WebSocketException,
        ) as error:
            LOG.warning(
                "Home Assistant connection ended (%s); retrying in %ss", error, delay
            )
        await asyncio.sleep(delay)
        delay = min(delay * 2, 30)


async def main() -> None:
    loop = asyncio.get_running_loop()
    stop = asyncio.Event()
    for sig in (signal.SIGTERM, signal.SIGINT):
        loop.add_signal_handler(sig, stop.set)
    states: dict = {}
    changed = asyncio.Event()
    flasher = Flasher((STRIP, MATRIX))
    connection = asyncio.create_task(follow_ha(states, changed, flasher.forget))
    mirrors = [Mirror(STRIP, "strip_looks"), Mirror(MATRIX, "matrix_looks")]
    last_error = None
    try:
        while not stop.is_set():
            changed.clear()
            try:
                reconcile(mirrors, states)
            except (OSError, Rejected, ValueError, subprocess.SubprocessError) as error:
                if str(error) != last_error:
                    LOG.warning("Local LedFx reconciliation failed: %s", error)
                    last_error = str(error)
            else:
                last_error = None
            flasher.follow(states)
            try:
                await asyncio.wait_for(changed.wait(), timeout=1)
            except TimeoutError:
                pass
            if connection.done():
                connection.result()
    finally:
        connection.cancel()
        reconcile(mirrors, {})
        await asyncio.gather(connection, return_exceptions=True)


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    asyncio.run(main())
