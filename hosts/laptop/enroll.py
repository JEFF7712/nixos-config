import getpass
import json
import os
import runpy
import subprocess
import sys
from pathlib import Path


def main() -> None:
    if os.getuid() != 0:
        sys.exit("Run enrollment as root.")
    cli = runpy.run_path(sys.argv[1])
    path = Path("/etc/gpu-pool/helper.json")
    if path.exists():
        sys.exit("Already enrolled.")
    cli["check_host"]()
    uuid, gpu, gib = cli["find_gpu"]()
    url = cli["DEFAULT_URL"]
    api = cli["Api"](url, getpass.getpass("Personal GPU pool key (hidden): ").strip())
    status = api.call("GET", "status")
    name = "laptop-nixos"
    if status["me"]["name"] != "rupan" or any(
        m["name"] == name for m in status["machines"]
    ):
        sys.exit("Wrong account or machine already registered.")
    path.parent.mkdir(mode=0o700, exist_ok=True)
    os.chmod(path.parent, 0o700)
    machine = api.call("POST", "machines", {"name": name, "gpu": gpu, "gpu_gib": gib})
    config = dict(
        url=url,
        name=name,
        owner="rupan",
        key=machine["key"],
        gpu_uuid=uuid,
        cdi_index=0,
        profile="laptop",
        max_temp=80,
        cpus=2,
        memory_gib=4,
        accepts=None,
        telemetry=False,
        cache_gib=0,
    )
    cli["replace_file"](path, json.dumps(config).encode(), 0o600)
    subprocess.run(["systemctl", "start", "gpu-pool-helper"], check=True)
    print("Laptop enrolled.")


if __name__ == "__main__":
    main()
