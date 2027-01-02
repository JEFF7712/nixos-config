{
  pkgs,
  inputs,
  lib,
  config,
  ...
}:

{
  imports = [
    ./home.nix
    (inputs.import-tree ../../modules/home-manager)
    inputs.stasis.homeModules.default
  ];

  claude-remote-control.servers = {
    claude-remote-control-projects.directory = "projects";
    claude-remote-control-nixos.directory = "nixos";
    claude-remote-control-homelab = {
      directory = "homelab";
      spawn = "worktree";
    };
  };

  services.voxtype = {
    enable = true;
    # Types the words still in flight when recording stops (upstream #804) and
    # applies text.replacements to live text.
    package = (pkgs.voxtype.override { onnxSupport = true; }).overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ../../overlays/voxtype-live-typing.patch ];
    });
    environment = {
      RUST_LOG = "warn";
      VOXTYPE_OSD_QML_PATH = toString (
        pkgs.runCommand "voxtype-shell" { } ''
          cp -r ${config.services.voxtype.package.src}/quickshell "$out"
          chmod u+w "$out"
          cp --remove-destination ${../configs/voxtype/OsdSurface.qml} "$out/OsdSurface.qml"
        ''
      );
      PATH = lib.makeBinPath [
        pkgs.coreutils
        pkgs.which
        pkgs.quickshell
        config.services.voxtype.package
      ];
    };
    settings = {
      engine = "parakeet";
      state_file = "auto";
      hotkey.enabled = false;
      osd = {
        enabled = true;
        frontend = "quickshell";
      };
      audio.max_duration_secs = 180;
      parakeet = {
        streaming = true;
        # parakeet-rs rejects windows that are not multiples of 0.08s, which
        # voxtype's defaults are not.
        streaming_chunk_secs = 0.56;
        streaming_left_context_secs = 5.6;
        streaming_right_context_secs = 0.56;
        model =
          let
            fetch =
              file: hash:
              pkgs.fetchurl {
                url = "https://huggingface.co/bobNight/parakeet-unified-en-0.6b-onnx/resolve/09e9060322d99c5f070010724786e6ee090fd51d/${file}";
                inherit hash;
              };
            files = {
              "encoder.int8.onnx" =
                fetch "encoder.int8.onnx" "sha256-yBrfq3djTgDBZooiGhTyRMX7NAnnwU7uuvasljQlkQ8=";
              "encoder.int8.onnx.data" =
                fetch "encoder.int8.onnx.data" "sha256-PVTdBGRsFWd70oRKhN83cLEswc4YNIH3tuDe8xySEUo=";
              "decoder_joint.int8.onnx" =
                fetch "decoder_joint.int8.onnx" "sha256-f3atXzUDXyVjAHVpnGyUKiwMBf9CyzmPlm88JW0Ujh4=";
              "tokenizer.model" = fetch "tokenizer.model" "sha256-B9TlpjhApTqy1NEG0odHaBQ/s/vdR5OLORDS2gW/sKk=";
              "vocab.txt" = fetch "vocab.txt" "sha256-rmHJt0PLR8BM5vsTBEQhBkbtD0DJU8d+4YVRhZYK+U8=";
            };
          in
          # ONNX Runtime refuses external weights that symlink out of the model directory.
          toString (
            pkgs.runCommand "parakeet-unified-en-0.6b-int8" { } (
              "mkdir $out\n"
              + lib.concatStrings (lib.mapAttrsToList (name: src: "cp ${src} $out/${name}\n") files)
            )
          );
      };
      output = {
        mode = "type";
        pre_type_delay_ms = 150;
        notification.on_transcription = false;
      };
      text.replacements = {
        "nix os" = "NixOS";
        "nicks os" = "NixOS";
        "kubernetes" = "Kubernetes";
        "git ops" = "GitOps";
        "nix agent" = "nix-agent";
        "pod agent" = "pod-agent";
      };
    };
  };

  services.stasis = {
    enable = true;
    # Stasis PATH is only this list; missing `stasis` made lid-close inhibit a
    # silent no-op.
    extraPathPackages = [
      config.services.stasis.package
    ]
    ++ (with pkgs; [
      findutils
      gawk
      gnused
      hyprlock
      jq
      niri
      procps # pgrep, for lid-close-action's lock barrier
    ]);
    # Stasis 1.5 only uses default.ac / default.battery; missing knobs get the
    # bootstrap plan (swaylock, no lid_close_action).
    extraConfig = ''
      default:
        enable_loginctl_integration true
        enable_dbus_inhibit true
        monitor_media true
        ignore_remote_media true
        # Empty: browser autoplay is idle-inhibit, not stay-awake.
        suspend_inhibit_media [ ]
        inhibit_apps [
          "vlc"
          "mpv"
          r"steam_app_.*"
        ]
        suspend_inhibit_apps [ ]
        prepare_sleep_command "/home/rupan/.local/bin/lock-screen"
        lid_close_action "/home/rupan/.local/bin/lid-close-action"
        # No suspend on AC: Claude Remote Control must stay reachable.
        ac:
          lock_screen:
            timeout 300
            command "/home/rupan/.local/bin/lock-screen"
          end
        end
        battery:
          lock_screen:
            timeout 120
            command "/home/rupan/.local/bin/lock-screen"
          end
          suspend:
            timeout 180
            command "systemctl suspend"
          end
        end
      end
    '';
  };

  # The daemon once exited 0 on an I/O error and stayed dead:
  # Restart=on-failure ignores clean exits, which silently broke the bar
  # inhibit switch and auto-lock. Always restart; explicit target stops
  # on logout are still honored, but `stasis stop` while logged in will
  # be restarted.
  systemd.user.services.stasis.Service = {
    Restart = lib.mkForce "always";
    RestartSec = 2;
  };

  # Stasis can deadlock after a child crash (hyprlock segfault leaves the
  # daemon's IPC loop stuck on a futex). The process stays alive so
  # Restart=always never fires. This watchdog pings `stasis info` every 60 s
  # and restarts the service when it times out, recovering in ≤ 1 minute.
  systemd.user.services.stasis-watchdog = {
    Unit = {
      Description = "Stasis liveness watchdog";
      PartOf = [ "stasis.service" ];
      After = [ "stasis.service" ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = toString (
        pkgs.writeShellScript "stasis-watchdog" ''
          if ! timeout 5 stasis info >/dev/null 2>&1; then
            echo "stasis unresponsive, restarting" >&2
            systemctl --user restart stasis.service
          fi
        ''
      );
    };
  };
  systemd.user.timers.stasis-watchdog = {
    Unit = {
      Description = "Stasis liveness watchdog timer";
      PartOf = [ "stasis.service" ];
    };
    Timer = {
      OnActiveSec = "60s";
      OnUnitActiveSec = "60s";
    };
    Install.WantedBy = [ "stasis.service" ];
  };

  home.packages = with pkgs; [
    ibm-plex
    inter
    noto-fonts
    source-sans-pro
    cm_unicode
    nerd-fonts.fira-code
    nerd-fonts.hack
    nerd-fonts.iosevka
    nerd-fonts.jetbrains-mono
    nerd-fonts.symbols-only
    papirus-icon-theme
    colloid-icon-theme
    hyprlock
    maple-mono.NF
    prismlauncher
  ];

  niri.enable = true;
  quickshell.enable = true;
  bluetooth.enable = true;
  hass.enable = true;
  matrix-playback.enable = true;
  bedroom-ledfx-mirror.enable = true;
  terminal.enable = true;
  agent-sync.enable = true;
  agent-dashboard = {
    enable = true;
    peers = [
      "vm"
      "vm2"
      "vm3"
    ];
  };
  vm-theme-sync.hosts = [
    "vm"
    "vm2"
    "vm3"
  ];
  nixvim.enable = true;
  common-apps.enable = true;
  heavy-apps = {
    media.enable = true;
    office.enable = true;
    comms.enable = true;
    science.enable = true;
  };
  obsidian.enable = true;
  streamcontroller.enable = true;
  cli-toys.enable = true;
  cli-tools.enable = true;
  systemd.user.services.laptop-canary = {
    Unit.Description = "Check hardware and desktop after a generation change";
    Service = {
      Type = "oneshot";
      ExecStart = "${pkgs.python3}/bin/python3 ${../scripts/laptop-ops} canary";
      Environment = "PATH=${
        lib.makeBinPath [ pkgs.mesa-demos ]
      }:/etc/profiles/per-user/rupan/bin:/run/current-system/sw/bin";
    };
  };
  systemd.user.timers.laptop-canary = {
    Timer = {
      OnStartupSec = "5m";
      OnUnitActiveSec = "15m";
    };
    Install.WantedBy = [ "timers.target" ];
  };
  systemd.user.services.laptop-worker = {
    Unit = {
      Description = "Build homelab checks on AC with thermal headroom";
      ConditionACPower = true;
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${pkgs.python3}/bin/python3 ${../scripts/laptop-ops} worker";
      TimeoutStartSec = "30min";
      Nice = 19;
      CPUWeight = 10;
      MemoryMax = "5G";
    };
  };
  systemd.user.timers.laptop-worker = {
    Timer = {
      OnStartupSec = "10m";
      OnUnitActiveSec = "15m";
    };
    Install.WantedBy = [ "timers.target" ];
  };
  systemd.user.services.laptop-security = {
    Unit = {
      Description = "Review laptop and NAS Nix inventories";
      ConditionACPower = true;
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${pkgs.python3}/bin/python3 ${../scripts/laptop-ops} security";
      Environment = "PATH=${
        lib.makeBinPath [ pkgs.vulnix ]
      }:/etc/profiles/per-user/rupan/bin:/run/current-system/sw/bin";
      TimeoutStartSec = "60min";
      MemoryMax = "4G";
      Nice = 19;
    };
  };
  systemd.user.timers.laptop-security = {
    Timer = {
      OnCalendar = "Sun *-*-* 12:00";
      Persistent = true;
    };
    Install.WantedBy = [ "timers.target" ];
  };
  systemd.user.services.laptop-cache-audit = {
    Unit = {
      Description = "Measure realized project dependency coverage";
      ConditionACPower = true;
    };
    Service = {
      Type = "oneshot";
      ExecCondition = "${pkgs.python3}/bin/python3 ${../scripts/laptop-ops} ready";
      ExecStart = "${pkgs.python3}/bin/python3 ${../scripts/laptop-cache-audit} --record --adaptive";
      TimeoutStartSec = "5min";
      Nice = 15;
    };
  };
  systemd.user.timers.laptop-cache-audit = {
    Timer = {
      OnCalendar = "Sat *-*-* 14:00:00";
      RandomizedDelaySec = "15m";
      Persistent = true;
    };
    Install.WantedBy = [ "timers.target" ];
  };
  systemd.user.services.laptop-lab-watch = {
    Unit.Description = "Notify on homelab and laptop deployment failures";
    Service = {
      Type = "oneshot";
      ExecStart = "${pkgs.python3}/bin/python3 ${../scripts/laptop-health} watch";
      TimeoutStartSec = "45s";
    };
  };
  systemd.user.timers.laptop-lab-watch = {
    Timer = {
      OnStartupSec = "3m";
      OnUnitActiveSec = "10m";
      RandomizedDelaySec = "1m";
    };
    Install.WantedBy = [ "timers.target" ];
  };

  ai-tools.enable = true;
  agentConfig.enable = true;
  vicinae.enable = true;
  dev.enable = true;
  systemHealthNotify.enable = true;
  desktopProfiles.enable = lib.mkDefault true;

  # Scripts — out-of-store symlinks into ~/.local/bin so edits apply without
  # rebuild and `readlink -f` resolves back into the repo (profile-common
  # derives REPO_HOME from it). Root-only system unit helpers stay off user PATH.
  home.file =
    let
      systemOnlyScripts = [
        "homelab-network-event"
        "preserve-management-profile"
        "prune-old-roots"
      ];
    in
    lib.mapAttrs'
      (
        name: _:
        lib.nameValuePair ".local/bin/${name}" {
          source = config.lib.file.mkOutOfStoreSymlink "${config.repoPath}/home/scripts/${name}";
          # New scripts get hand-made symlinks before the first rebuild that
          # manages them; overwrite instead of aborting activation.
          force = true;
        }
      )
      (
        lib.filterAttrs (name: type: type == "regular" && !builtins.elem name systemOnlyScripts) (
          builtins.readDir ../scripts
        )
      );

  xdg.configFile."hypr/hyprlock.conf".source =
    config.lib.file.mkOutOfStoreSymlink "${config.repoPath}/home/configs/hypr/hyprlock.conf";

  home.sessionPath = [ "$HOME/.local/bin" ];

  qt.enable = true;
}
