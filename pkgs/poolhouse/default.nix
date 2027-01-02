{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  makeWrapper,
  python3,
}:
stdenvNoCC.mkDerivation {
  pname = "poolhouse";
  version = "1.0.0a1-unstable-2027-01-02";

  src = fetchFromGitHub {
    owner = "JEFF7712";
    repo = "poolhouse";
    rev = "6a5da4162c698c13038177a59f5f25882e293562";
    hash = "sha256-N83S1uKbS1OfRNyE77VLq3xUhVru9vjCnBJxdQulmDQ=";
  };

  nativeBuildInputs = [
    makeWrapper
    python3
  ];

  buildPhase = ''
    runHook preBuild
    bash deploy/build.sh pool.pyz
    runHook postBuild
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    $out/bin/pool guide | grep -q "pool status"
  '';

  installPhase = ''
    runHook preInstall
    install -Dm644 pool.pyz -t $out/lib/poolhouse
    install -Dm644 skills/poolhouse/SKILL.md -t $out/share/poolhouse
    makeWrapper ${python3}/bin/python3 $out/bin/pool --add-flags "-I $out/lib/poolhouse/pool.pyz"
    runHook postInstall
  '';

  meta = {
    description = "Client for a shared compute pool";
    homepage = "https://github.com/JEFF7712/poolhouse";
    license = lib.licenses.mit;
    mainProgram = "pool";
  };
}
