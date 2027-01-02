# Claude Code holds messages between a session that bypasses permissions and
# one that does not, so every host uses the same mode. Managed settings outrank
# the mutable ~/.claude/settings.json; deny rules and hooks there still apply.
{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.claude-settings.enable = lib.mkEnableOption "managed Claude Code settings" // {
    default = true;
  };

  config = lib.mkIf config.claude-settings.enable {
    environment.etc."claude-code/managed-settings.json".text = builtins.toJSON {
      permissions.defaultMode = "bypassPermissions";
      skipDangerousModePermissionPrompt = true;
      crossSessionInbound = "accept";
      # Claude deletes transcripts after 30 days by default.
      cleanupPeriodDays = 3650;
      hooks.PreToolUse = [
        {
          matcher = "Bash";
          hooks = [
            {
              type = "command";
              command = "${lib.getExe pkgs.rtk} hook claude";
            }
          ];
        }
      ];
    };
  };
}
