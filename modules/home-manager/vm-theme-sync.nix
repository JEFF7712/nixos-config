# switch-profile writes the shell theme at runtime, so the VMs cannot get it
# from their own build. Push it when it changes; the timer covers a VM or
# network that was unreachable at that moment.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.vm-theme-sync;
  files = [
    "starship_matugen.toml"
    "fish/conf.d/fish_frozen_theme.fish"
    "fish/conf.d/matugen_theme.fish"
    "tmux/profile-colors.conf"
    "btop/btop.conf"
    "btop/themes/profile.theme"
  ];
  sync = pkgs.writeShellApplication {
    name = "sync-vm-theme";
    runtimeInputs = with pkgs; [
      openssh
      rsync
    ];
    text = ''
      cd "${config.xdg.configHome}"
      ssh_command="ssh -o BatchMode=yes -o ConnectTimeout=8"
      for host in ${lib.escapeShellArgs cfg.hosts}; do
        if rsync -rptR --no-implied-dirs --ignore-missing-args --timeout=20 -e "$ssh_command" \
          ${lib.escapeShellArgs files} "$host:.config/"; then
          $ssh_command "$host" 'tmux source-file ~/.config/tmux/profile-colors.conf' >/dev/null 2>&1 || true
        else
          echo "$host unreachable; the timer retries" >&2
        fi
      done
    '';
  };
in
{
  options.vm-theme-sync.hosts = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    description = "SSH hosts that receive the active shell theme.";
  };

  config = lib.mkIf (cfg.hosts != [ ]) {
    home.packages = [ sync ];
    systemd.user = {
      services.sync-vm-theme = {
        Unit.Description = "Copy the active shell theme to the development VMs";
        Service = {
          Type = "oneshot";
          # A profile switch writes the files one after another.
          ExecStartPre = "${pkgs.coreutils}/bin/sleep 2";
          ExecStart = lib.getExe sync;
        };
      };
      paths.sync-vm-theme = {
        Unit.Description = "Watch the active shell theme";
        Path.PathChanged = map (file: "${config.xdg.configHome}/${file}") [
          "starship_matugen.toml"
          "fish/conf.d/matugen_theme.fish"
          "tmux/profile-colors.conf"
          "btop/themes/profile.theme"
        ];
        Install.WantedBy = [ "default.target" ];
      };
      timers.sync-vm-theme = {
        Unit.Description = "Retry copying the shell theme to the development VMs";
        Timer = {
          OnStartupSec = "3m";
          OnUnitActiveSec = "30m";
        };
        Install.WantedBy = [ "timers.target" ];
      };
    };
  };
}
