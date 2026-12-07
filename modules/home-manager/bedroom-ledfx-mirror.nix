{
  pkgs,
  lib,
  config,
  ...
}:

{
  options.bedroom-ledfx-mirror.enable = lib.mkEnableOption "mirror the bedroom music director's strip and matrix effects in local LedFx";

  config = lib.mkIf config.bedroom-ledfx-mirror.enable {
    systemd.user.services.bedroom-ledfx-mirror = {
      Unit = {
        Description = "Mirror Home Assistant's bedroom strip and matrix effects in laptop LedFx";
        After = [
          "docker.service"
          "pipewire-pulse.service"
        ];
      };
      Service = {
        EnvironmentFile = "${config.xdg.configHome}/home-assistant/openrgb.env";
        Environment = [
          "DOCKER_HOST=unix://%t/docker.sock"
          "PATH=${
            lib.makeBinPath [
              pkgs.docker
              pkgs.pulseaudio
            ]
          }"
        ];
        ExecStart = lib.getExe (pkgs.callPackage ../../pkgs/bedroom-ledfx-mirror { });
        Restart = "on-failure";
        RestartSec = 2;
      };
      Install.WantedBy = [ "default.target" ];
    };
  };
}
