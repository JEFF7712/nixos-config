# nix-agent takes fastmcp from our nixpkgs, where fastmcp is marked broken
# against the default mcp v2. Build it on mcp_1 once nixpkgs has that attribute.
{
  inputs,
  lib,
  pkgs,
  ...
}:

let
  pythonPackages = pkgs.python3Packages.overrideScope (
    final: prev: lib.optionalAttrs (prev ? mcp_1) { mcp = final.mcp_1; }
  );
in
{
  programs.nix-agent.package =
    inputs.nix-agent.packages.${pkgs.stdenv.hostPlatform.system}.default.overridePythonAttrs
      {
        propagatedBuildInputs = [ pythonPackages.fastmcp ];
      };
}
