{
  stdenvNoCC,
  fetchurl,
  makeWrapper,
}:
stdenvNoCC.mkDerivation rec {
  pname = "t3-server";
  version = "0.1.18";
  src = fetchurl {
    url = "https://github.com/pingdotgg/t3code/releases/download/v${version}/t3-${version}-linux-x64.tar.gz";
    hash = "sha256-8OEXyh/ZMZphYdtDL5nbf1HvJtWeHv213TAB6rl/dbI=";
  };
  # Preserve the embedded Node executable and bundled modules for nix-ld.
  dontFixup = true;
  nativeBuildInputs = [ makeWrapper ];
  installPhase = ''
    mkdir -p "$out/bin" "$out/libexec"
    cp -r . "$out/libexec/"
    makeWrapper "$out/libexec/t3" "$out/bin/t3"
  '';
  meta.platforms = [ "x86_64-linux" ];
}
