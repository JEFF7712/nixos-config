{
  lib,
  config,
  inputs,
  ...
}:

{
  imports = [ inputs.gaze.nixosModules.default ];

  options.gaze.enable = lib.mkEnableOption "Gaze facial authentication";

  config = lib.mkIf config.gaze.enable {
    services.gaze = {
      enable = true;
      gui.enable = true;
      mutableConfig = false;
      settings = {
        security.level = "high";
        cameras = {
          # One Shinetech USB device exposes color on interface 1.0 and IR on 1.2.
          rgb = "usb:3277:0033";
          ir = "usb:3277:0033";
          parallel_capture = "auto";
        };
        auth.require_confirmation_elevation = false;
        liveness.ir_model = true;
      };
    };

    security.pam.services.hyprlock-face.gaze.enable = true;
  };
}
