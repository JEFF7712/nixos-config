{
  config,
  lib,
  pkgs,
  ...
}:
let
  laptop = config.ai-tools.desktop;
  lab = if laptop then "homelab" else "workspace/homelab";
  tunnel = host: localPort: {
    Unit.Description = "T3 Code ${host} private tunnel";
    Service = {
      ExecStart = "${pkgs.openssh}/bin/ssh -NT -o BatchMode=yes -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 -o ServerAliveCountMax=3 -L 127.0.0.1:${toString localPort}:127.0.0.1:3774 ${host}";
      Restart = "always";
      RestartSec = 20;
    };
    Install.WantedBy = [ "default.target" ];
  };
in
{
  options.ai-tools.t3Port = lib.mkOption {
    type = lib.types.port;
    default = if laptop then 3773 else 3774;
    description = "Loopback port for the T3 Code server.";
  };

  config = lib.mkIf config.ai-tools.enable {
    home.packages = [ pkgs.t3-server ];
    home.file.".claude/skills/gpu-pool/SKILL.md".text = ''
      ---
      name: gpu-pool
      description: Plan, submit, monitor and retrieve training, inference, rendering and CUDA jobs on the shared GPU pool.
      ---
      Read ~/${lab}/gitops/gpu-hub/app/agents.md before using gpu-pool.
      Use gpu-pool status and gpu-pool plan before submitting work.
      Use the local agent key only. Never upload credentials or unrelated files.
      Save the job ID, checkpoint interruptible work and verify downloaded results.
      The homelab's own GPUs moved to the poolhouse skill. Use this one for friends' PCs.
    '';

    systemd.user.services = {
      t3code = {
        Unit = {
          Description = "T3 Code server";
          StartLimitIntervalSec = 300;
          StartLimitBurst = 5;
        };
        Service = {
          WorkingDirectory = "%h";
          Environment = [
            "T3CODE_HOME=%h/.t3"
            "T3CODE_LAN=false"
          ];
          ExecStart = "${pkgs.t3-server}/bin/t3 serve --host 127.0.0.1 --port ${toString config.ai-tools.t3Port}";
          Restart = "always";
          RestartSec = 5;
          KillMode = "mixed";
          OOMPolicy = "continue";
          CPUWeight = 1000;
          IOWeight = 1000;
          MemoryLow = "1536M";
          OOMScoreAdjust = 100;
          UMask = "0077";
          StandardOutput = "null";
          StandardError = "journal";
        };
        Install.WantedBy = [ "default.target" ];
      };
      t3-vm-tunnel = lib.mkIf laptop (tunnel "vm" 3774);
      t3-vm2-tunnel = lib.mkIf laptop (tunnel "vm2" 3775);
      t3-vm3-tunnel = lib.mkIf laptop (tunnel "vm3" 3776);
    };
  };
}
