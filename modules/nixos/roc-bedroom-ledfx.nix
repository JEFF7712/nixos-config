{
  lib,
  config,
  ...
}:

{
  options.roc-bedroom-ledfx.enable = lib.mkEnableOption "stream a copy of the default output to the homelab bedroom LedFx over ROC";

  config = lib.mkIf config.roc-bedroom-ledfx.enable {
    services.pipewire.extraConfig.pipewire."60-roc-bedroom-ledfx"."context.modules" = [
      {
        name = "libpipewire-module-roc-sink";
        args = {
          "remote.ip" = "10.0.30.20";
          "remote.source.port" = 10001;
          "remote.repair.port" = 10002;
          "remote.control.port" = 10003;
          "fec.code" = "rs8m";
          "sink.name" = "ROC to bedroom LedFx";
          "sink.props" = {
            "node.name" = "roc-bedroom-ledfx";
            "node.description" = "ROC to bedroom LedFx";
            # Below every real sink so WirePlumber never makes it the default.
            "priority.session" = 1;
            "priority.driver" = 1;
          };
        };
      }
      {
        name = "libpipewire-module-loopback";
        args = {
          "node.description" = "ROC bedroom LedFx tap";
          "audio.channels" = 2;
          "audio.position" = [
            "FL"
            "FR"
          ];
          # No target.object: WirePlumber links it to the default sink's monitor and moves it on default changes.
          "capture.props" = {
            "node.name" = "roc-bedroom-capture";
            "stream.capture.sink" = true;
            "node.passive" = true;
          };
          "playback.props" = {
            "node.name" = "roc-bedroom-playback";
            "target.object" = "roc-bedroom-ledfx";
            "node.passive" = true;
            "node.dont-fallback" = true;
          };
        };
      }
    ];
  };
}
