{ config, lib, ... }:
let
  cfg = config.claude-remote-control;
in
{
  options.claude-remote-control = {
    permissionMode = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Permission mode for new sessions. Null follows the Claude settings.";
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
  config.systemd.user.services = lib.mapAttrs (_: server: {
    Unit = {
      Description = "Claude Code Remote Control server for ~/${server.directory}";
      X-SwitchMethod = "keep-old";
    };
    Service = {
      WorkingDirectory = "%h/${server.directory}";
      Environment = [
        "PATH=${config.home.profileDirectory}/bin:/run/wrappers/bin:/run/current-system/sw/bin:%h/.local/bin"
      ];
      ExecStart =
        "${config.home.profileDirectory}/bin/claude remote-control --spawn ${server.spawn} --no-create-session-in-dir"
        + lib.optionalString (cfg.permissionMode != null) " --permission-mode ${cfg.permissionMode}";
      Restart = "always";
      RestartSec = 30;
    };
    Install.WantedBy = [ "default.target" ];
  }) cfg.servers;
}
