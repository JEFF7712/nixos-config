{
  pkgs,
  lib,
  config,
  ...
}:

{
  options.bluetooth.enable = lib.mkEnableOption "bluetooth";

  config = lib.mkIf config.bluetooth.enable {
    home.packages = [ pkgs.librepods ];

    systemd.user.services.librepods = {
      Unit = {
        Description = "LibrePods AirPods controller (noise control via librepods-ctl)";
        PartOf = [ "graphical-session.target" ];
        After = [
          "graphical-session.target"
          "bluetooth.target"
        ];
      };
      Service = {
        ExecStart = "${pkgs.librepods}/bin/librepods --hide";
        Restart = "on-failure";
        RestartSec = 3;
      };
      Install = {
        WantedBy = [ "graphical-session.target" ];
      };
    };

    systemd.user.services.mpris-proxy = {
      Unit = {
        Description = "Bluetooth AVRCP to MPRIS bridge (headset buttons)";
        After = [ "bluetooth.target" ];
      };
      Service = {
        ExecStart = "${pkgs.bluez}/bin/mpris-proxy";
        Restart = "on-failure";
        RestartSec = 3;
      };
      Install = {
        WantedBy = [ "default.target" ];
      };
    };
  };
}
