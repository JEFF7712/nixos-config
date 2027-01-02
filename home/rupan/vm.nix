{
  config,
  inputs,
  lib,
  osConfig,
  pkgs,
  ...
}:
{
  imports = [
    ../../modules/home-manager/ai-tools.nix
    ../../modules/home-manager/agent-browser.nix
    ../../modules/home-manager/agent-dashboard.nix
    ../../modules/home-manager/agent-sync.nix
    ../../modules/home-manager/agent-config.nix
    ../../modules/home-manager/claude-remote-control.nix
    ../../modules/home-manager/cli/cli-tools.nix
    ../../modules/home-manager/cli/cli-toys.nix
    ../../modules/home-manager/nixvim.nix
    ../../modules/home-manager/poolhouse.nix
    ../../modules/home-manager/repo-path.nix
    ../../modules/home-manager/terminal.nix
    ../../modules/home-manager/t3.nix
    inputs.nix-index-database.homeModules.nix-index
  ];

  agent-browser.enable = true;
  agentConfig.enable = true;
  agent-sync = {
    enable = true;
    remote =
      if osConfig.networking.hostName == "vm" then
        "${config.home.homeDirectory}/agent-shared.git"
      else
        "vm:agent-shared.git";
  };
  agent-dashboard = {
    enable = true;
    peers = lib.remove osConfig.networking.hostName [
      "vm"
      "vm2"
      "vm3"
    ];
  };
  cli-tools.enable = true;
  cli-toys.enable = true;
  nixvim.enable = true;
  terminal = {
    enable = true;
    desktop = false;
    flakeHost = osConfig.networking.hostName;
  };

  home = {
    username = "developer";
    homeDirectory = "/home/developer";
    stateVersion = "26.05";
    sessionVariables.EDITOR = "nvim";
    packages = with pkgs; [
      git
      gpu-pool-cli
      gh
      ripgrep
      fd
      jq
      just
      rsync
      curl
      wget
      unzip
      file
      gcc
      gnumake
      pkg-config
      python3
      uv
      ruff
      nodejs_24
      pnpm
      nixfmt
      statix
      deadnix
      shellcheck
      # Agent shells are non-interactive, so direnv never loads the homelab
      # dev shell; keep its live cluster tools on PATH directly.
      kubectl
      kubernetes-helm
      fluxcd
      sops
      age
      btop
      ncdu
    ];
  };
  ai-tools = {
    enable = true;
    desktop = false;
  };
  programs = {
    home-manager.enable = true;
    nix-index.enable = true;
    nix-index-database.comma.enable = true;
    direnv = {
      enable = true;
      nix-direnv.enable = true;
    };
    tmux = {
      enable = true;
      terminal = "tmux-256color";
      historyLimit = 50000;
      extraConfig = ''
        source-file -q ~/.config/tmux/profile-colors.conf
        set -g mouse on
        set -g destroy-unattached off
        # Let pane applications copy, both directly and through passthrough.
        set -s set-clipboard on
        set -g allow-passthrough on
        # Mosh drops OSC 52 without an explicit "c" selection, which tmux leaves
        # empty. %p1 is consumed at zero width because tmux rejects a string
        # that skips a parameter.
        set -as terminal-overrides ',xterm*:Ms=\E]52;c%p1%.0s;%p2%s\007'
      '';
    };
    git = {
      enable = true;
      settings = {
        user.name = "JEFF7712";
        user.email = "rupanpandyan@gmail.com";
        init.defaultBranch = "main";
      };
    };
  };
  # One server covers homelab with a worktree per session and the other covers
  # everything below ~/workspace.
  claude-remote-control = {
    servers = {
      claude-remote-control = {
        directory = "workspace/homelab";
        spawn = "worktree";
      };
      claude-remote-control-workspace.directory = "workspace";
    };
  };
  systemd.user.services = {
    # The daemon detaches and updates itself, so this only starts it at boot,
    # from a login shell so its sessions get the usual environment. Stopping
    # or switching the unit must leave the daemon and its sessions running.
    codex-daemon = {
      Unit = {
        Description = "Start the Codex app-server daemon";
        ConditionPathExists = "%h/.codex/app-server-daemon/settings.json";
        X-SwitchMethod = "keep-old";
      };
      Service = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "/run/current-system/sw/bin/bash -lc 'exec ${config.home.profileDirectory}/bin/codex app-server daemon start'";
        Restart = "on-failure";
        RestartSec = 30;
        KillMode = "process";
        OOMPolicy = "continue";
      };
      Install.WantedBy = [ "default.target" ];
    };
    # Rootless podman keeps one-off image pulls (renovate -full is 7 GiB) in
    # ~/.local/share/containers forever; virtualisation.podman.autoPrune only
    # covers root's storage.
    podman-image-prune = {
      Unit.Description = "Prune unused rootless podman images";
      Service = {
        Type = "oneshot";
        ExecStart = "/run/current-system/sw/bin/podman image prune --all --force --filter until=168h";
      };
    };
  };
  systemd.user.timers.podman-image-prune = {
    Unit.Description = "Weekly rootless podman image prune";
    Timer = {
      OnCalendar = "weekly";
      Persistent = true;
    };
    Install.WantedBy = [ "timers.target" ];
  };
  systemd.user.tmpfiles.rules = [
    "d %h/workspace 0750 - - -"
  ];
}
