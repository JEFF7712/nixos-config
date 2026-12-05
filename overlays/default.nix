{
  luciole,
  nix-vscode-extensions,
  vicinae,
}:

[
  (import ./local-packages.nix { inherit vicinae; })
  (import ./orca-slicer.nix)
  (import ./streamcontroller.nix)
  luciole.overlays.default
  (_final: prev: {
    luciole = prev.luciole.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./luciole-flat-surfaces.patch ];
    });
  })
  nix-vscode-extensions.overlays.default
]
