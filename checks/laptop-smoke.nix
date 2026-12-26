{
  laptop,
  pkgs,
  source,
}:
let
  machine = laptop.extendModules {
    modules = [
      ({ lib, ... }: {
        virtualisation.vmVariant =
          { config, ... }:
          let
            repo = config.home-manager.users.rupan.repoPath;
          in
          {
            virtualisation = {
              graphics = false;
              memorySize = lib.mkForce 2048;
              cores = lib.mkForce 2;
              qemu.networkingOptions = lib.mkForce [ "-nic none" ];
            };
            impermanence.enable = lib.mkForce false;
            boot.resumeDevice = lib.mkForce "";
            boot.initrd.luks.devices = lib.mkForce { };
            btrfs-snapshots.enable = lib.mkForce false;
            cominDeploy.enable = lib.mkForce false;
            homelab.syncthing.enable = lib.mkForce false;
            homelab.logShipping.enable = lib.mkForce false;
            boot.plymouth.enable = lib.mkForce false;
            systemd.services.home-manager-rupan.preStart = lib.mkBefore ''
              mkdir -p ${repo}
              ln -sfn ${source} ${repo}/home
            '';
            systemd.services.laptop-smoke = {
              wantedBy = [ "graphical.target" ];
              after = [
                "home-manager-rupan.service"
                "greetd.service"
              ];
              path = [
                pkgs.systemd
                pkgs.coreutils
              ];
              serviceConfig.Type = "oneshot";
              script = ''
                set -eu
                trap 'systemctl poweroff --no-block' EXIT
                exec >/dev/ttyS0 2>&1
                for unit in home-manager-rupan greetd nix-daemon.socket; do
                  if ! systemctl is-active "$unit"; then
                    journalctl -b -u "$unit" -n 30 --no-pager
                    exit 1
                  fi
                done
                test -x /run/current-system/sw/bin/fish
                test -s /home/rupan/.config/desktop-profiles/active
                test -e /home/rupan/.config/desktop-profiles/active-niri-overrides.kdl
                echo LAPTOP_BOOT_OK >/dev/ttyS0
              '';
            };
          };
      })
    ];
  };
in
pkgs.runCommand "laptop-smoke" { requiredSystemFeatures = [ ]; } ''
  export NIX_DISK_IMAGE="$TMPDIR/laptop.qcow2"
  set -o pipefail
  timeout 25m ${machine.config.system.build.vm}/bin/run-*-vm 2>&1 | tee boot.log | grep --line-buffered -E 'Failed|LAPTOP_BOOT_OK|inactive|emergency|home-manager|greetd' || {
    tail -100 boot.log
    exit 1
  }
  grep -q 'LAPTOP_BOOT_OK' boot.log || { tail -100 boot.log; exit 1; }
  touch "$out"
''
