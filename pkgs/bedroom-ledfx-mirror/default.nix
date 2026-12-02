{ writers, python3Packages }:

writers.writePython3Bin "bedroom-ledfx-mirror" {
  libraries = [ python3Packages.websockets ];
  flakeIgnore = [
    "E501"
    "W503"
  ];
} (builtins.readFile ./bedroom-ledfx-mirror.py)
