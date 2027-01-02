{
  pkgs,
  lib,
  config,
  inputs,
  ...
}:

{
  options.cli-tools.enable = lib.mkEnableOption "cli tools";

  config = lib.mkIf config.cli-tools.enable {
    home.packages =
      let
        inherit (pkgs.stdenv.hostPlatform) system;
      in
      with pkgs;
      [
        tmux
        tree
        btop
        ffmpeg
        parted
        smartmontools
        ncdu
        yazi
        unrar
        inotify-tools
        mtr
        just
        ripgrep
        fd
        ast-grep
        dust
        hyperfine
        difftastic
        lazygit
        watchexec
        nvd
        nix-output-monitor
        nixfmt
        statix
        deadnix
        shellcheck
        nurl
        nix-init
        usbutils
      ]
      ++ [
        inputs.compchem-cctop.packages.${system}.default
        inputs.mercury-cli.packages.${system}.default
      ];
  };
}
