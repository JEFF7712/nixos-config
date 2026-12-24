{
  pkgs,
  lib,
  config,
  inputs,
  ...
}:

let
  cfg = config.heavy-apps;
  jellyfinDesktop = pkgs.symlinkJoin {
    name = "jellyfin-desktop-${pkgs.jellyfin-desktop.version}";
    paths = [ pkgs.jellyfin-desktop ];
    postBuild = ''
      rm "$out/bin/jellyfin-desktop"
      cat > "$out/bin/jellyfin-desktop" <<'EOF'
      #!${pkgs.runtimeShell}
      export QT_QPA_PLATFORM=xcb
      if command -v nvidia-offload >/dev/null 2>&1; then
        exec nvidia-offload ${lib.getExe' pkgs.jellyfin-desktop "jellyfin-desktop"} "$@"
      fi
      exec ${lib.getExe' pkgs.jellyfin-desktop "jellyfin-desktop"} "$@"
      EOF
      chmod +x "$out/bin/jellyfin-desktop"
    '';
  };
in
{
  options.heavy-apps = {
    media.enable = lib.mkEnableOption "heavy media apps (DaVinci, OBS, VLC, ...)";
    office.enable = lib.mkEnableOption "heavy office apps (LibreOffice, GIMP, Bitwarden)";
    comms.enable = lib.mkEnableOption "heavy comms apps (Telegram, Slack, browsers, ...)";
    science.enable = lib.mkEnableOption "heavy science apps (OVITO, Avogadro, FreeCAD)";
  };

  config = {
    home.packages =
      lib.optionals cfg.media.enable (
        with pkgs;
        [
          # TODO: re-enable once nixpkgs updates the davinci-resolve hash
          # (Blackmagic silently re-uploaded the 21.1 zip + their CDN is flaky)
          # davinci-resolve
          obs-studio
          vlc
          mpv
          avidemux
          feishin
          f3d
          darktable
          jellyfinDesktop
        ]
      )
      ++ lib.optionals cfg.office.enable (
        with pkgs;
        [
          libreoffice-qt-stable
          bitwarden-desktop
          gimp
        ]
      )
      ++ lib.optionals cfg.comms.enable (
        with pkgs;
        [
          (chatgpt.override {
            codex = inputs.codex-cli-nix.packages.${stdenv.hostPlatform.system}.default;
          })
          telegram-desktop
          slack
          tor-browser
          google-chrome
          localsend
        ]
      )
      ++ lib.optionals cfg.science.enable (
        with pkgs;
        [
          ovito
          freecad
          orca-slicer
          avogadro2
        ]
      );
  };
}
