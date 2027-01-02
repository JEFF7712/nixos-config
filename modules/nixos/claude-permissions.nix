# Claude Code holds messages between a session that bypasses permissions and
# one that does not, so every host uses the same mode. Managed settings outrank
# the mutable ~/.claude/settings.json; deny rules and hooks there still apply.
{ config, lib, ... }:
{
  options.claude-permissions.enable = lib.mkEnableOption "Claude Code's shared permission mode" // {
    default = true;
  };

  config = lib.mkIf config.claude-permissions.enable {
    environment.etc."claude-code/managed-settings.json".text = builtins.toJSON {
      permissions.defaultMode = "bypassPermissions";
      skipDangerousModePermissionPrompt = true;
      crossSessionInbound = "accept";
    };
  };
}
