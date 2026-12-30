{
  config,
  lib,
  pkgs,
  ...
}:
let
  # A job's own logind idle inhibitor must not suppress input detection.
  idle = pkgs.swayidle.override { systemdSupport = false; };
  hint = "${pkgs.systemd}/bin/busctl call org.freedesktop.login1 /org/freedesktop/login1/session/auto org.freedesktop.login1.Session SetIdleHint b";
  # homelab 09730a2c, gitops/gpu-hub/app/gpu_pool_cli.py
  source = ../../vendor/gpu-pool/gpu_pool_cli.py;
  cli = pkgs.writeShellScriptBin "gpu-pool" ''
    exec ${pkgs.python3}/bin/python3 -I ${source} "$@"
  '';
  enroll = pkgs.writeShellScriptBin "gpu-pool-enroll" ''
    export PATH=${
      lib.makeBinPath [
        pkgs.docker
        pkgs.iptables
        pkgs.systemd
      ]
    }:/run/current-system/sw/bin
    export DOCKER_HOST=unix:///run/docker.sock
    exec ${pkgs.python3}/bin/python3 -I ${./enroll.py} ${source}
  '';
in
lib.mkIf config.nvidia.enable {
  virtualisation.docker = {
    enable = true;
    enableOnBoot = false;
  };
  preservation.preserveAt."/persist".directories = [
    "/etc/gpu-pool"
    "/var/lib/gpu-pool"
    "/var/lib/docker"
    "/var/lib/containerd"
  ];
  environment.systemPackages = [
    cli
    enroll
  ];
  systemd.user.services.gpu-pool-idle = {
    wantedBy = [ "graphical-session.target" ];
    partOf = [ "graphical-session.target" ];
    after = [ "graphical-session-pre.target" ];
    serviceConfig = {
      ExecStartPre = "${hint} false";
      ExecStart = "${idle}/bin/swayidle -w timeout 60 '${hint} true' resume '${hint} false'";
      ExecStopPost = "${hint} false";
      Restart = "on-failure";
    };
  };
  systemd.services.gpu-pool-helper = {
    wantedBy = [ "multi-user.target" ];
    requires = [ "docker.service" ];
    after = [
      "docker.service"
      "network-online.target"
    ];
    unitConfig.ConditionPathExists = "/etc/gpu-pool/helper.json";
    path = [
      pkgs.docker
      pkgs.iptables
      pkgs.systemd
      pkgs.coreutils
      pkgs.bash
      "/run/current-system/sw"
    ];
    environment.DOCKER_HOST = "unix:///run/docker.sock";
    serviceConfig = {
      ExecStartPre = "${cli}/bin/gpu-pool _check";
      ExecStart = "${cli}/bin/gpu-pool _helper";
      Restart = "always";
      RestartSec = 15;
      TimeoutStopSec = 60;
      StateDirectory = "gpu-pool";
    };
  };
}
