{ appimageTools, fetchurl }:
let
  pname = "t3code-desktop";
  version = "0.1.18";
  src = fetchurl {
    url = "https://github.com/pingdotgg/t3code/releases/download/v${version}/T3-Code-x86_64.AppImage";
    hash = "sha256-djVZzTKDLRtku+Kf7s/ayzAKS8UbGieU4XfEWPHB9ow=";
  };
  contents = appimageTools.extractType2 { inherit pname version src; };
in
appimageTools.wrapType2 {
  inherit pname version src;
  extraInstallCommands = ''
    install -Dm644 ${contents}/t3code.png "$out/share/pixmaps/t3code.png"
    install -Dm644 ${contents}/t3code.desktop "$out/share/applications/t3code.desktop"
    substituteInPlace "$out/share/applications/t3code.desktop" \
      --replace-fail "Exec=AppRun" "Exec=$out/bin/${pname}"
  '';
  meta.platforms = [ "x86_64-linux" ];
}
