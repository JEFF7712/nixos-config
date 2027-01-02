# One set of Claude instructions, project memory and baseline settings on every
# machine. Instructions and memory are private, so they live in a Git repository
# on `vm` rather than here; agent-sync/agent_sync.py links and exchanges them.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.agent-sync;
  home = config.home.homeDirectory;
  sync = pkgs.runCommand "agent-sync" { nativeBuildInputs = [ pkgs.gitMinimal ]; } ''
    install -Dm644 ${./agent-sync/agent_sync.py} $out/lib/agent_sync.py
    cp ${./agent-sync/test_agent_sync.py} test_agent_sync.py
    HOME=$TMPDIR PYTHONPATH=$out/lib PYTHONDONTWRITEBYTECODE=1 \
      ${lib.getExe pkgs.python3} -m unittest test_agent_sync
    mkdir -p $out/bin
    cat > $out/bin/agent-sync <<EOF
    #!${pkgs.runtimeShell}
    export PATH=${
      lib.makeBinPath [
        pkgs.gitMinimal
        pkgs.openssh
      ]
    }:\$PATH
    exec ${lib.getExe pkgs.python3} $out/lib/agent_sync.py --remote ${lib.escapeShellArg cfg.remote}
    EOF
    chmod +x $out/bin/agent-sync
  '';
  # Filled in only where a machine has no value, so /config and /model choices stay.
  defaults = pkgs.writeText "agent-defaults.json" (
    builtins.toJSON {
      settings = {
        model = "opus";
        effortLevel = "high";
        tui = "fullscreen";
        remoteControlAtStartup = true;
        agentPushNotifEnabled = true;
        statusLine = {
          type = "command";
          command = "bash ${home}/.claude/statusline-command.sh";
        };
        skillOverrides = lib.genAttrs [
          "deep-research"
          "eval-audit"
          "grill-me"
          "improve-codebase-architecture"
          "pdf-extraction"
        ] (_: "off");
        enabledPlugins = {
          "claude-reflect@claude-reflect-marketplace" = true;
          "codex@openai-codex" = true;
          "tutor@rupans-ai-plugins" = true;
        };
        extraKnownMarketplaces =
          lib.mapAttrs
            (_: repo: {
              source = {
                source = "github";
                inherit repo;
              };
            })
            {
              claude-reflect-marketplace = "bayramannakov/claude-reflect";
              openai-codex = "openai/codex-plugin-cc";
              rupans-ai-plugins = "JEFF7712/rupans-ai-plugins";
            };
      };
      mcpServers = {
        context7 = {
          type = "stdio";
          command = "npx";
          args = [
            "-y"
            "@upstash/context7-mcp"
          ];
        };
        mcp-nixos = {
          type = "stdio";
          command = "mcp-nixos";
          args = [ ];
        };
        openaiDeveloperDocs = {
          type = "http";
          url = "https://developers.openai.com/mcp";
        };
      };
    }
  );
in
{
  options.agent-sync = {
    enable = lib.mkEnableOption "shared Claude instructions, memory and settings";
    remote = lib.mkOption {
      type = lib.types.str;
      default = "vm:agent-shared.git";
      description = "Git repository that holds the shared instructions and memory.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ sync ];
    home.activation.agentDefaults = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run ${lib.getExe pkgs.python3} ${sync}/lib/agent_sync.py --defaults ${defaults}
    '';
    systemd.user = {
      services.agent-sync = {
        Unit.Description = "Exchange Claude instructions and memory with the other machines";
        Service = {
          Type = "oneshot";
          ExecStart = "${sync}/bin/agent-sync";
          TimeoutStartSec = "5min";
        };
      };
      timers.agent-sync = {
        Unit.Description = "Exchange Claude instructions and memory every two minutes";
        Timer = {
          OnStartupSec = "1m";
          OnUnitInactiveSec = "2m";
        };
        Install.WantedBy = [ "timers.target" ];
      };
    };
  };
}
