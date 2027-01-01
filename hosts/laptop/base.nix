{
  lib,
  pkgs,
  inputs,
  config,
  ...
}:

{
  imports = [
    (inputs.import-tree ../../modules/nixos)
    inputs.vicinae.nixosModules.default
  ];

  nix = {
    package = pkgs.nix;
    # Pin registry + NIX_PATH to locked nixpkgs so ad-hoc `nix run` matches the system.
    channel.enable = false;
    registry.nixpkgs.flake = inputs.nixpkgs;
    nixPath = [ "nixpkgs=${inputs.nixpkgs}" ];
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      # `auto` OOM'd this ~31G box. oom-protection is the backstop.
      max-jobs = 2;
      cores = 8;
      max-substitution-jobs = 16;
      download-buffer-size = 268435456;
    };
  };

  nvidia.enable = true;
  secrets.enable = true;
  secureboot.enable = true;
  # Paused: the boot guard force-reboots any directly switched generation.
  # Re-enable only alongside the intentd host-transaction staging path.
  intentd-host.enable = false;
  niri.enable = true;
  niri-greeter.enable = true;
  asus-numpad.enable = true;
  gaze.enable = true;
  battery-threshold.enable = true;
  # workstation (audio, bluetooth, file manager, git) defaults on.
  local-containers.enable = true;
  homelab.enable = true;
  homelab.syncthing.enable = true;
  homelab.logShipping.enable = true;
  homelab.backup.enable = true;
  game.enable = true;
  programs.vicinae.input-server.package = pkgs.vicinae-top;
  # Daemon-owned Nix builds stay out of the desktop's way.
  systemd.services.nix-daemon.serviceConfig = {
    CPUWeight = 25;
    IOWeight = 25;
    MemoryHigh = "22G";
    MemoryMax = "25G";
    TasksMax = 4096;
  };
  # Monitor slices so runaway builds die early instead of thrashing swap.
  systemd.oomd = {
    enable = true;
    enableRootSlice = true;
    enableSystemSlice = true;
    enableUserSlices = true;
    settings.OOM = {
      SwapUsedLimit = "80%";
      DefaultMemoryPressureLimit = "60%";
      DefaultMemoryPressureDurationSec = "20s";
    };
  };
  # `just vm`: strip hardware-bound pieces; the real password is imperative state.
  virtualisation.vmVariant = {
    virtualisation = {
      memorySize = 8192;
      cores = 8;
    };
    nvidia.enable = lib.mkForce false;
    # docker.nix enables this; without the nvidia driver it fails an assert.
    hardware.nvidia-container-toolkit.enable = lib.mkForce false;
    # The VM's host key can't decrypt secrets.yaml; sops would fail activation.
    secrets.enable = lib.mkForce false;
    # restic reads its repository and password from sops.
    homelab.backup.enable = lib.mkForce false;
    services.btrfs.autoScrub.enable = lib.mkForce false;
    users.users.rupan.initialPassword = "rupan";
  };

  environment.shells = with pkgs; [
    fish
    bash
  ];
  system.activationScripts.binbash = lib.stringAfter [ "usrbinenv" ] ''
    mkdir -p -m 0755 /usr/bin
    ln -sfn ${pkgs.bash}/bin/bash /usr/bin/bash
    # binsh turns /bin into a symlink to usr/bin and aborts activation if the old
    # directory still holds our link, so clear it there and from a failed attempt.
    for dir in /bin /.bin.tmp; do
      if [ -d "$dir" ] && [ ! -L "$dir" ]; then
        rm -f "$dir/bash"
      fi
    done
    if [ -d /.bin.tmp ] && [ ! -L /.bin.tmp ]; then
      rmdir /.bin.tmp
    fi
  '';
  users.users.rupan.shell = pkgs.fish;
  programs.fish.enable = true;
  programs.fish.useBabelfish = true;

  programs.nix-ld.enable = true;
  programs.nix-ld.libraries = with pkgs; [
    stdenv.cc.cc
    zlib
    fuse3
    icu
    nss
    openssl
    curl
    expat
    pam
  ];

  services.power-profiles-daemon.enable = true;
  systemd.services.zenbook-thermal = {
    description = "Select the Zenbook AC profile from demand and thermal headroom";
    wantedBy = [ "multi-user.target" ];
    after = [
      "asusd.service"
      "power-profiles-daemon.service"
    ];
    unitConfig.ConditionPathExists = "/sys/firmware/acpi/platform_profile";
    path = [ pkgs.power-profiles-daemon ];
    serviceConfig = {
      # ASUS ProfileBalancedEpp 2 is BalancePerformance.
      ExecStartPre = "${pkgs.systemd}/bin/busctl set-property xyz.ljones.Asusd /xyz/ljones xyz.ljones.Platform ProfileBalancedEpp u 2";
      ExecStart = "${pkgs.python3}/bin/python3 ${../../modules/nixos/zenbook-thermal.py}";
      RuntimeDirectory = "zenbook-thermal";
      Restart = "on-failure";
      RestartSec = "30s";
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateNetwork = true;
      CapabilityBoundingSet = "";
      MemoryMax = "96M";
    };
  };
  services.thermald.enable = true;
  services.fwupd.enable = true;
  # fwupd requires polkit for authorization; avoid activation race and timer restart on switch.
  systemd.services.fwupd.after = [ "polkit.service" ];
  systemd.services.fwupd-refresh = {
    wants = [ "polkit.service" ];
    after = [ "polkit.service" ];
    restartIfChanged = false;
  };
  # Upstream refreshes hourly and catches up on every wake; metadata changes a
  # few times a month and updates are applied by hand anyway.
  systemd.timers.fwupd-refresh.timerConfig = {
    # Drop-in: the empty entry clears the upstream hourly OnCalendar.
    OnCalendar = [
      ""
      "weekly"
    ];
    Persistent = false;
  };
  services.smartd = {
    enable = true;
    autodetect = true;
    notifications.systembus-notify.enable = true;
  };
  services.asusd.enable = true;
  # zstd holds ~3.7:1 here; at the 50% default zram filled and spilled to the
  # disk swapfile. memoryPercent caps uncompressed size, not RAM used.
  zramSwap = {
    enable = true;
    priority = 100;
    memoryPercent = 100;
  };
  # MGLRU thrash guard: keep pages touched in the last second resident; OOM
  # (and oomd) fires instead of stalling the desktop.
  systemd.tmpfiles.rules = [ "w- /sys/kernel/mm/lru_gen/min_ttl_ms - - - - 1000" ];
  # Bolt activity coincided with early resumes. Keep the M510 available for wake.
  services.udev.extraRules = ''
    ACTION=="add|change", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="046d", ATTR{idProduct}=="c548", TEST=="power/wakeup", ATTR{power/wakeup}="disabled"
  '';

  # Apply the policy to already connected receivers on a live switch.
  system.activationScripts.boltWake = ''
    for device in /sys/bus/usb/devices/*; do
      [[ -w "$device/power/wakeup" && -r "$device/idVendor" && -r "$device/idProduct" ]] || continue
      [[ "$(<"$device/idVendor")" == 046d && "$(<"$device/idProduct")" == c548 ]] || continue
      printf 'disabled\n' > "$device/power/wakeup" || true
    done
  '';

  # logind cannot see idle inhibit; lid handling stays in Stasis (lid-close-action).
  services.logind.settings.Login = {
    HandleLidSwitch = "ignore";
    HandleLidSwitchDocked = "ignore";
    HandleLidSwitchExternalPower = "ignore";
  };
  services.tlp.enable = false;
  services.auto-cpufreq.enable = false;

  fonts = {
    fontDir.enable = true;
    enableDefaultPackages = true;
  };

  boot = {
    loader.systemd-boot.enable = true;
    # Brief flash instead of the ~5s default; hold a key to catch it.
    loader.timeout = 3;
    # `e` at the boot menu would append init=/bin/sh (defeats secure boot / LUKS).
    loader.systemd-boot.editor = false;
    # /tmp is on root and nothing prunes it (nix builds, chromium sockets, agent scratch).
    tmp.cleanOnBoot = true;
    # Watermark boosting triggers bursty reclaim after fragmentation events.
    kernel.sysctl = {
      "vm.swappiness" = 100;
      "vm.page-cluster" = 0;
      "vm.watermark_boost_factor" = 0;
    };
    # ESP entries only shrink at the next switch; cap so /boot can't fill up.
    loader.systemd-boot.configurationLimit = 10;
    loader.efi.canTouchEfiVariables = true;
    supportedFilesystems = [ "exfat" ];

    plymouth = {
      enable = true;
      theme = "nixos-logo";
      themePackages = [ pkgs.plymouth-nixos-logo ];
      inherit (pkgs.plymouth-nixos-logo) logo;
    };

    # Keep boot output quiet so Plymouth stays visible unless something fails.
    consoleLogLevel = 3;
    kernelParams = [
      "quiet"
      "splash"
      "udev.log_level=3"
      "systemd.show_status=auto"
      "rd.udev.log_level=3"
      # Lockup detector keeps a perf counter ticking on every CPU.
      "nmi_watchdog=0"
    ];
  };
  networking.hostName = "laptop-nixos";

  networking.networkmanager.enable = true;
  # Don't block boot on the network being fully up (~5s off graphical.target).
  systemd.services.NetworkManager-wait-online.enable = false;

  # Router advertises v6 but egress blackholes (~10s AAAA timeout). RFC 6724
  # defaults with IPv4 moved above global v6; any table replaces glibc's.
  networking.getaddrinfo.precedence = {
    "::1/128" = 50;
    "::ffff:0:0/96" = 45;
    "::/0" = 40;
    "2002::/16" = 30;
    "::/96" = 20;
  };

  time.timeZone = "America/Chicago";

  services.printing = {
    enable = true;
    drivers = [ pkgs.gutenprint ];
    # Network printers still appear via avahi/IPP Everywhere.
    browsed.enable = false;
  };

  # Journals had grown to 3.3G against the ~4G default cap.
  services.journald.settings.Journal = {
    SystemMaxUse = "1G";
  };

  # sudo is 4750 root:wheel instead of world-executable; nothing outside wheel
  # has any business invoking it here.
  security.sudo.execWheelOnly = true;

  security.sudo.extraConfig = ''
    Defaults lecture = never
  '';

  users.users.rupan = {
    isNormalUser = true;
    extraGroups = [
      "wheel"
      "networkmanager"
      "dialout"
      "i2c"
    ];
  };

  programs.nix-agent = {
    enable = true;
    flake = /home/rupan/nixos;
    # Module `--flake <dir>*` glob is too wide (fnmatch `*` matches `/` and `#`).
    privilegedAutomation.enable = false;
  };

  # Passwordless rebuild pinned to this repo's absolute path. sudo does not bind
  # cwd (`.` would run any flake); trailing `*` matches `/` and `#`. Exact
  # literals only; `#` and `:` escaped for the sudoers lexer. Keep in sync with
  # `just switch` / `just dry`. Root ignores user nix.conf.
  security.sudo.extraRules = [
    {
      users = [ "rupan" ];
      commands =
        let
          rebuild = "${pkgs.nixos-rebuild}/bin/nixos-rebuild";
          nh = "${pkgs.nh}/bin/nh";
          nixEnv = "${pkgs.nix}/bin/nix-env";
          flakeRefs = [
            "path\\:${config.repoPath}\\#laptop"
            "${config.repoPath}\\#laptop"
            config.repoPath
          ];
          actions = [
            "switch"
            "test"
            "dry-activate"
          ];
        in
        [
          {
            command = "${nh} os switch -R ${config.repoPath} -H laptop -- --max-jobs 2 --cores 8";
            options = [ "NOPASSWD" ];
          }
          {
            command = "${rebuild} switch --rollback";
            options = [ "NOPASSWD" ];
          }
          {
            command = "${nixEnv} ^-p /nix/var/nix/profiles/system --switch-generation [0-9]+$";
            options = [ "NOPASSWD" ];
          }
          {
            command = "/nix/var/nix/profiles/system/bin/switch-to-configuration switch";
            options = [ "NOPASSWD" ];
          }
        ]
        ++ lib.concatMap (
          action:
          map (ref: {
            command = "${rebuild} ${action} --flake ${ref}";
            options = [ "NOPASSWD" ];
          }) flakeRefs
        ) actions;
    }
  ];

  environment.systemPackages = with pkgs; [
    wget
    neovim
    pciutils
    qemu_kvm
    virtiofsd
    # System profile links share/polkit-1 so polkitd sees Bitwarden's unlock policy.
    bitwarden-desktop
  ];

  security.pam.services = {
    hyprlock.allowNullPassword = false;
    hyprlock-face.unixAuth = false;
  };

  programs.gnupg.agent.enable = true;

  hardware.graphics = {
    enable = true;
    enable32Bit = true;

    extraPackages = with pkgs; [
      intel-compute-runtime
      intel-media-driver
    ];
  };

  services.openssh.enable = false;

  networking.firewall = {
    enable = true;
    allowedTCPPorts = [ 53317 ];
    allowedUDPPorts = [
      53317
      5353
    ];
  };

  # systemd-resolved so GP/netbird can push per-link DNS. Do not set
  # `networking.nameservers` (becomes global DNS= and outranks per-link).
  services.resolved = {
    enable = true;
    settings.Resolve = {
      FallbackDNS = [
        "1.1.1.1"
        "8.8.8.8"
      ];
      # Unsigned/lying campus and hotel zones.
      DNSSEC = false;
      # avahi owns mDNS; two responders on 5353 conflict.
      MulticastDNS = false;
    };
  };
  networking.networkmanager.dns = "systemd-resolved";
  networking.networkmanager.wifi.scanRandMacAddress = false;
  networking.networkmanager.wifi.macAddress = "preserve";
  networking.wireless.iwd.enable = false;

  cominDeploy.enable = true;

  programs.nh = {
    enable = true;
    flake = config.repoPath;
    clean = {
      enable = true;
      dates = "daily";
      extraArgs = "--keep-since 7d --keep 3 --no-gcroots";
    };
  };

  # Dedupe as paths land instead of a daily full-store walk: the persistent
  # 03:45 timer always missed while asleep and ran on every wake.
  nix.settings.auto-optimise-store = true;

  # Homelab binary cache on nas-01 (niks3), through its read-only TLS front.
  # Signatures are enforced (no extra-trusted-substituters bypass); the key
  # below must match the live server key configured in the homelab repo.
  # Distinguish lookups behind the shared NetBird gateway.
  nix.settings.user-agent-suffix = "mobile";
  nix.settings.extra-substituters = [
    "https://nix.rupan.dev"
    "https://packages.gundulabs.com/nix"
  ];
  nix.settings.trusted-substituters = [ "https://nix.rupan.dev?priority=50" ];
  nix.extraOptions = "!include /run/laptop-network/nix.conf";
  systemd.timers.laptop-network = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "30s";
      OnUnitActiveSec = "2min";
      AccuracySec = "15s";
    };
  };
  systemd.services.laptop-network = {
    path = [
      pkgs.iproute2
      pkgs.networkmanager
    ];
    serviceConfig = {
      Type = "oneshot";
      RuntimeDirectory = "laptop-network";
      RuntimeDirectoryPreserve = "yes";
      ProtectSystem = "strict";
      ProtectHome = true;
      NoNewPrivileges = true;
    };
    script = ''
      profile=$(${pkgs.python3}/bin/python3 ${../../home/scripts/laptop-ops} profile)
      case "$profile" in
        home) lab=https://nix.rupan.dev ;;
        remote) lab=https://nix.rupan.dev?priority=50 ;;
        *) lab="" ;;
      esac
      printf 'substituters = https://cache.nixos.org/%s\n' "''${lab:+ $lab}" > "$RUNTIME_DIRECTORY/next"
      mv "$RUNTIME_DIRECTORY/next" "$RUNTIME_DIRECTORY/nix.conf"
    '';
  };
  nix.settings.extra-trusted-public-keys = [
    "homelab-niks3-1:LXFpoJ6mA2PYYca5dMeXCu+I2Qqt6i8WeOlh5qTUhec="
    "packages.gundulabs.com-1:uY5WonaqWCfZZgW0ICD5iCOKYykuy/8uwKko9g2z0AQ="
  ];
  # Flakes such as the homelab devShell propose substituters and keys via
  # nixConfig; those are restricted settings and need a trusted user.
  nix.settings.trusted-users = [
    "root"
    "@wheel"
  ];
  # direnv has no stdin to answer the interactive y/N prompt, so it hangs.
  nix.settings.accept-flake-config = true;

  system.stateVersion = "25.11"; # DO NOT EDIT
}
