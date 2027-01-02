{
  pkgs,
  lib,
  config,
  ...
}:

let
  fishInit = pkgs.runCommand "terminal-fish-init" { } ''
    mkdir -p $out
    ${lib.getExe pkgs.starship} init fish --print-full-init > $out/starship.fish
    ${lib.getExe pkgs.zoxide} init fish > $out/zoxide.fish
    HOME=$TMPDIR ${lib.getExe pkgs.atuin} init fish > $out/atuin.fish
  '';
in
{
  options.terminal = {
    enable = lib.mkEnableOption "user terminal config";
    desktop = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Install the kitty terminal and the interactive bash config alongside the shell.";
    };
    flakeHost = lib.mkOption {
      type = lib.types.str;
      default = "laptop";
      description = "Flake host that the switch aliases build on this machine.";
    };
  };

  config = lib.mkIf config.terminal.enable {

    home.packages =
      with pkgs;
      [
        eza
        bat
        fzf
      ]
      ++ lib.optional config.terminal.desktop kitty;

    xdg.configFile."eza/theme.yml".source =
      config.lib.file.mkOutOfStoreSymlink "${config.repoPath}/home/configs/eza/theme.yml";

    programs.tealdeer.enable = true;

    programs.bash = {
      enable = true;
      initExtra = lib.mkIf config.terminal.desktop (builtins.readFile ../../home/configs/bashrc/.bashrc);
    };
    programs.fish = {
      enable = true;
      shellAliases = {
        cniri = "$EDITOR ${config.repoPath}/home/configs/niri/config.kdl";
        ls = "eza --icons=auto";
        ll = "eza -l --icons=auto";
        l = "eza --icons=auto";
        lt = "eza --tree --level=2 --icons=auto";
        ltt = "eza --tree --level=3 --icons=auto";
        la = "eza -a --icons=auto";
        lla = "eza -la --icons=auto";
        cd = "z";
        cds = "zi";
        # Field selectors are ANDed, so each phase needs its own delete.
        kprune = "kubectl delete pods -A --field-selector=status.phase=Failed; kubectl delete pods -A --field-selector=status.phase=Succeeded";
        gg = "git add . && gmc && git push";
        cities = "env WINEDLLOVERRIDES='d3d11=n,b;dxgi=n,b' __NV_PRIME_RENDER_OFFLOAD=1 __NV_PRIME_RENDER_OFFLOAD_PROVIDER=NVIDIA-G0 __GLX_VENDOR_LIBRARY_NAME=nvidia __VK_LAYER_NV_optimus=NVIDIA_only wine ~/games/cities-skylines-II/Cities2.exe";
        stellaris = "env WINEDLLOVERRIDES='d3d11=n,b;dxgi=n,b' __NV_PRIME_RENDER_OFFLOAD=1 __NV_PRIME_RENDER_OFFLOAD_PROVIDER=NVIDIA-G0 __GLX_VENDOR_LIBRARY_NAME=nvidia __VK_LAYER_NV_optimus=NVIDIA_only wine ~/games/stellaris/stellaris.exe";
        factorio = "env WINEDLLOVERRIDES='d3d11=n,b;dxgi=n,b' __NV_PRIME_RENDER_OFFLOAD=1 __NV_PRIME_RENDER_OFFLOAD_PROVIDER=NVIDIA-G0 __GLX_VENDOR_LIBRARY_NAME=nvidia __VK_LAYER_NV_optimus=NVIDIA_only wine ~/games/Factorio/bin/x64/factorio.exe";
        jellyfin = "jellyfin-desktop";
        zed = "zeditor";
        njs = "cd ${config.repoPath} && just switch ${config.terminal.flakeHost}";
        njst = "cd ${config.repoPath} && sudo (readlink -f (command -v nixos-rebuild)) test --flake path:${config.repoPath}#${config.terminal.flakeHost}";
        njp = "cd ${config.repoPath} && nix fmt . && git add -A && gmc -y && git push";
        nju = "cd ${config.repoPath} && just update";
        ngc = "cd ${config.repoPath} && just gc";
      }
      // lib.optionalAttrs config.terminal.desktop {
        kssh = "${lib.getExe' pkgs.kitty "kitten"} ssh";
      };
      shellAbbrs = {
        sp = "switch-profile";
        k = "kubectl";
        t = "talosctl";
        tf = "terragrunt";
        zz = "zeditor .";
        ga = "git add .";
        gs = "git status";
        gp = "git push";
        gd = "git diff";
        gl = "git log";
        cc = "cursor .";
        claude = "claude --dangerously-skip-permissions";
        codex = "codex --yolo";
        opencode = "opencode --auto";
        pi = "pi --approve";
        agent = "env AGENT_CLI_DISABLE_HALF_BLOCK_PROMPT_BAR=true agent --force";
        muse = "muse --yolo";
        agy = "agy --dangerously-skip-permissions";
        ci = "$HOME/projects/ci-dashboard.sh";
        lsblk = "lsblk -o NAME,FSTYPE,SIZE,TYPE,MOUNTPOINT,LABEL,UUID";
      };
      interactiveShellInit = ''
        set fish_greeting ""
        set -gx STARSHIP_CONFIG $HOME/.config/starship_matugen.toml
        # Cursor Agent's ▄/▀ prompt padding is opaque foreground; Kitty can only
        # tint matching cell backgrounds. Keep the bar as a background fill.
        set -gx AGENT_CLI_DISABLE_HALF_BLOCK_PROMPT_BAR true

        source ${fishInit}/zoxide.fish
        source ${fishInit}/atuin.fish
        if test "$TERM" != dumb
          source ${fishInit}/starship.fish
        end
      '';
    };

    programs.starship = {
      enable = true;
      enableFishIntegration = false;
    };

    programs.zoxide = {
      enable = true;
      enableFishIntegration = false;
    };

    programs.atuin = {
      enable = true;
      enableFishIntegration = false;
      settings = {
        update_check = false;
        style = "compact";
        inline_height = 20;
        enter_accept = true;
        filter_mode_shell_up_key_binding = "session";
        search_mode = "fuzzy";
        auto_sync = true;
        sync_address = "https://atuin.rupan.dev";
        sync_frequency = "5m";
      };
    };
  };
}
