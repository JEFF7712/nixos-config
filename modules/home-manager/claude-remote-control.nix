{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.claude-remote-control;
in
{
  options.claude-remote-control = {
    permissionMode = lib.mkOption {
      type = lib.types.str;
      default = "bypassPermissions";
      description = "Permission mode for new sessions.";
    };
    servers = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            directory = lib.mkOption {
              type = lib.types.str;
              description = "Trusted directory below the home directory. Claude refuses the home directory itself.";
            };
            spawn = lib.mkOption {
              type = lib.types.enum [
                "same-dir"
                "worktree"
              ];
              default = "same-dir";
              description = "Whether sessions share the directory or get a Git worktree each.";
            };
          };
        }
      );
      default = { };
      description = "Claude Code Remote Control servers, keyed by user service name.";
    };
  };

  # Lets the Claude mobile app and claude.ai/code start sessions here. A server
  # only offers the directory it runs in. A switch keeps running servers,
  # because a restart ends every session started from them.
  config.systemd.user.services =
    lib.mapAttrs (_: server: {
      Unit = {
        Description = "Claude Code Remote Control server for ~/${server.directory}";
        X-SwitchMethod = "keep-old";
      };
      Service = {
        WorkingDirectory = "%h/${server.directory}";
        Environment = [
          "PATH=${config.home.profileDirectory}/bin:/run/wrappers/bin:/run/current-system/sw/bin:%h/.local/bin"
        ];
        ExecStart = "${config.home.profileDirectory}/bin/claude remote-control --spawn ${server.spawn} --no-create-session-in-dir --permission-mode ${cfg.permissionMode}";
        Restart = "always";
        RestartSec = 30;
      };
      Install.WantedBy = [ "default.target" ];
    }) cfg.servers
    // lib.optionalAttrs (cfg.servers != { }) {
      # Archiving in the app stops sessions started there, but not terminal ones.
      claude-close-archived = {
        Unit.Description = "Stop tmux Claude sessions archived from the app";
        Service = {
          Type = "oneshot";
          Environment = [ "PATH=${lib.makeBinPath [ pkgs.tmux ]}" ];
          ExecStart = "${lib.getExe pkgs.python3} ${../../home/scripts/claude-close-archived}";
        };
      };
    };

  config.systemd.user.timers = lib.mkIf (cfg.servers != { }) {
    claude-close-archived = {
      Unit.Description = "Look for archived Claude sessions every minute";
      Timer = {
        OnStartupSec = 60;
        OnUnitActiveSec = 60;
      };
      Install.WantedBy = [ "timers.target" ];
    };
  };
}
