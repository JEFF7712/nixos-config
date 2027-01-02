# `agents`: where coding agents run, how loaded each machine is, and a way in.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.agent-dashboard;
in
{
  options.agent-dashboard = {
    enable = lib.mkEnableOption "the agents dashboard";
    peers = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "SSH hosts shown beside this machine.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [
      (pkgs.writeShellApplication {
        name = "agents";
        runtimeInputs = [ (pkgs.python3.withPackages (python: [ python.textual ])) ];
        text = ''
          export AGENTS_COLLECTOR=${./agent-dashboard/collect.py}
          export AGENTS_PEERS=${lib.escapeShellArg (toString cfg.peers)}
          exec python3 ${./agent-dashboard/agents.py} "$@"
        '';
      })
    ];
  };
}
