{
  description = "nixos config";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
    import-tree.url = "github:vic/import-tree";
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    spicetify-nix = {
      url = "github:Gerg-L/spicetify-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-vscode-extensions = {
      url = "github:nix-community/nix-vscode-extensions";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.1.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    intentd = {
      # Vendored baseline snapshot (vendor/intentd-baseline): the upstream
      # checkout has no remote, and the previous absolute /nix/store path
      # input evaluated only on machines already holding that store path.
      # Refresh vendor/ deliberately and re-lock when rebasing.
      url = "path:./vendor/intentd-baseline";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.lanzaboote.follows = "lanzaboote";
    };
    # Master: version tags are stale vs current nixpkgs vmTools (disko #1027).
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    preservation.url = "github:nix-community/preservation";
    comin = {
      url = "github:nlewo/comin/v0.14.0";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.treefmt-nix.follows = "treefmt-nix";
    };
    nixvim = {
      url = "github:nix-community/nixvim";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    claude-code-nix = {
      url = "github:sadjow/claude-code-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    codex-cli-nix = {
      url = "github:sadjow/codex-cli-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    code-cursor-nix = {
      url = "github:jacopone/code-cursor-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    antigravity-nix = {
      url = "github:jacopone/antigravity-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Daily LLM agent binaries. Dedicated opencode-nix flakes are archived.
    # Does NOT follow the main nixpkgs: its packages (e.g. fx) need a zig
    # version newer than our pin, so it carries its own newer nixpkgs.
    opencode-nix = {
      url = "github:numtide/llm-agents.nix";
    };
    nix-agent = {
      url = "github:JEFF7712/nix-agent?ref=v0.15.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    compchem-cctop = {
      url = "github:JEFF7712/cctop";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    mercury-cli = {
      url = "github:MercuryTechnologies/mercury-cli";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    globalprotect-openconnect = {
      url = "github:yuezk/GlobalProtect-openconnect";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    stasis = {
      url = "github:saltnpepper97/stasis";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    vicinae = {
      # 0.31.1 made the launcher a draggable full-screen surface, which breaks
      # the vicinae-top anchor patch in overlays/local-packages.nix.
      url = "github:vicinaehq/vicinae/v0.31.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    luciole = {
      url = "github:noctalia-dev/luciole/v1.0.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    asus-numberpad-driver = {
      url = "github:asus-linux-drivers/asus-numberpad-driver/v7.0.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Keep its own nixpkgs so release builds match the Gundu Labs binary cache.
    gaze = {
      url = "github:GunduLabs/gaze/v0.7.0";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      nix-vscode-extensions,
      ...
    }@inputs:
    let
      system = "x86_64-linux";
      overlays = import ./overlays {
        inherit nix-vscode-extensions;
        inherit (inputs) luciole vicinae;
      };

      pkgs = import nixpkgs {
        inherit system overlays;
        config.allowUnfree = true;
      };
    in
    inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [ system ];
      imports = [ inputs.treefmt-nix.flakeModule ];

      perSystem =
        { self', ... }:
        let
          pythonPackages =
            ps: with ps; [
              numpy
              pandas
              requests
              matplotlib
              openpyxl
              scipy
              plotly
            ];
          # Pandas 3 exposes extension strings and read-only views. Write only to the LH5 node.
          shellMdtraj = pkgs.python3Packages.mdtraj.overridePythonAttrs (old: {
            postPatch = (old.postPatch or "") + ''
              substituteInPlace mdtraj/formats/lh5.py \
                --replace-fail 'top.name.values' 'top.name.to_numpy(dtype="S4")' \
                --replace-fail 'top.resName.values' 'top.resName.to_numpy(dtype="S4")' \
                --replace-fail 'node = self._get_node(where="/", name=key)[:] = val[:]' 'node = self._get_node(where="/", name=key)'
              # netCDF4 rejects slices extending beyond the last partial chunk.
              substituteInPlace mdtraj/formats/netcdf.py \
                --replace-fail 'self._frame_index + min(n_frames, total_n_frames)' 'min(self._frame_index + n_frames, total_n_frames)'
            '';
          });
          pythonEnv = pkgs.python3.withPackages pythonPackages;
          cbeEnv = pkgs.python3.withPackages (
            ps:
            pythonPackages ps
            ++ [
              ps.openmm
              shellMdtraj
            ]
          );
          mlEnv = pkgs.python3.withPackages (
            ps:
            pythonPackages ps
            ++ (with ps; [
              scikit-learn
              torch
              torch-geometric
              openmm
              shellMdtraj
              jupyterlab
              virtualenv
            ])
          );
        in
        {
          _module.args.pkgs = pkgs;

          # Defer the full VM evaluation to the publication boot gate.
          legacyPackages.laptop-smoke = import ./checks/laptop-smoke.nix {
            inherit pkgs;
            laptop = self.nixosConfigurations.laptop;
            source = ./home;
          };
          packages.iris-python = pkgs.iris-python;

          devShells = {
            c = pkgs.mkShell {
              packages = with pkgs; [
                bear
                clang
                clang-tools
                cmake
                cppcheck
                gdb
                gcc
                gnumake
                lldb
                ninja
                pkg-config
                valgrind
              ];
              shellHook = ''
                export CC=gcc
                export CXX=g++
                echo "C development shell ready."
              '';
            };

            python = pkgs.mkShell {
              packages = [ pythonEnv ];
              shellHook = ''echo "Python Shell ready." '';
            };

            cbe = pkgs.mkShell {
              packages = [
                cbeEnv
                pkgs.openblas
              ];
              shellHook = ''echo "CBE Shell ready." '';
            };

            ml = pkgs.mkShell {
              packages = [
                mlEnv
                pkgs.uv
              ];
              shellHook = ''
                if [ ! -d ".venv" ]; then
                  echo "Creating new virtual environment..."
                  uv venv --system-site-packages --python ${mlEnv}/bin/python3 .venv
                fi
                source .venv/bin/activate
                export PYTHONPATH="${mlEnv}/${pkgs.python3.sitePackages}''${PYTHONPATH:+:$PYTHONPATH}"
                export LD_LIBRARY_PATH="/run/opengl-driver/lib:${pkgs.stdenv.cc.cc.lib}/lib:${pkgs.libGL}/lib:$LD_LIBRARY_PATH"
                unset SOURCE_DATE_EPOCH
                echo "Virtual environment (.venv) activated."
                echo "Machine Learning Python Shell ready."
              '';
            };

            homelab = pkgs.mkShell {
              packages = with pkgs; [
                kubectl
                terraform
                terragrunt
                ansible
                talosctl
                cilium-cli
                kubernetes-helm
                argocd
                k9s
                kubeseal
              ];
              shellHook = ''echo "Welcome to the homelab Development Shell."'';
            };

            default = self'.devShells.ml;
          };

          # Forces checks/laptop-safety.nix and checks/profiles.nix asserts at
          # eval; owned by `nix flake check` so just/CI share one laptop eval.
          checks.laptop-safety = pkgs.runCommand "laptop-safety" { } ''
            echo ${
              builtins.seq (import ./checks/laptop-safety.nix {
                config = self.nixosConfigurations.laptop.config;
              }) "ok"
            } > $out
          '';
          checks.profiles =
            let
              res = import ./checks/profiles.nix self.nixosConfigurations.laptop.config.home-manager.users.rupan.home.file;
            in
            assert res.ok && res.count > 0;
            pkgs.runCommand "desktop-profiles-check" { } ''
              echo "${toString res.count} profiles ok: ${builtins.concatStringsSep " " res.names}" > $out
            '';
          # The script, hook, QML and theme checks need no host evaluation. As
          # flake checks they gate Forgejo merges; on the GitHub mirror alone
          # they failed on main for three merges unseen (2027-01-02).
          checks.scripts =
            pkgs.runCommand "script-checks"
              {
                nativeBuildInputs = with pkgs; [
                  bc
                  fd
                  git
                  iris-python
                  jq
                  just
                  matugen
                  nix
                  nixfmt
                  python3
                  qt6.qtdeclarative
                  ripgrep
                  shellcheck
                  tmux
                ];
                PROFILE_GSETTINGS =
                  nixpkgs.lib.findFirst (package: package.name or "" == "desktop-profile-gsettings")
                    (throw "the laptop has no desktop-profile-gsettings")
                    self.nixosConfigurations.laptop.config.home-manager.users.rupan.home.packages;
              }
              ''
                cp -r ${self} repo && chmod -R u+w repo && cd repo
                # Checks also write stub scripts, so patchShebangs is not enough.
                grep -rlIF /usr/bin/env checks home/scripts hooks justfile tests |
                  xargs sed -i 's|/usr/bin/env |${pkgs.coreutils}/bin/env |g'
                export GIT_PAGER=cat HOME=$TMPDIR/home && mkdir -p "$HOME"
                # Checks parse and evaluate Nix without building.
                export NIX_STORE_DIR=$TMPDIR/store NIX_STATE_DIR=$TMPDIR/state
                export NIX_CONFIG="experimental-features = nix-command flakes"
                export GIT_AUTHOR_NAME=check GIT_AUTHOR_EMAIL=check@localhost
                export GIT_COMMITTER_NAME=check GIT_COMMITTER_EMAIL=check@localhost
                git init -q -b main . && git add -A && git commit -qm source
                just source-checks
                touch "$out"
              '';
          treefmt = {
            # CI and just check already run nix fmt explicitly.
            flakeCheck = false;
            projectRootFile = "flake.nix";
            programs.nixfmt.enable = true;
            programs.statix.enable = true;
            programs.deadnix.enable = true;
            programs.qmlformat.enable = true;
            # ruff-check off: its default rules move with nixpkgs; lock updates
            # would fail `nix fmt` / CI with no local change. Run `ruff check` by hand.
            programs.ruff-format.enable = true;
            # vendor/ holds frozen upstream snapshots (e.g. the intentd
            # baseline); never reformat them, refresh deliberately instead.
            settings.formatter.nixfmt.excludes = [ "vendor/*" ];
            settings.formatter.statix.excludes = [
              "hosts/laptop/hardware-configuration.nix"
              "vendor/*"
            ];
            settings.formatter.deadnix.excludes = [
              "hosts/laptop/hardware-configuration.nix"
              "vendor/*"
            ];
            # ruff-format matches *.py only; this script is python by shebang.
            settings.formatter.ruff-format.includes = [ "home/scripts/merge-ini-section" ];
          };
        };

      flake =
        let
          mkSystem =
            host: user: userModule:
            nixpkgs.lib.nixosSystem {
              inherit system pkgs;
              specialArgs = {
                inherit
                  inputs
                  self
                  ;
                diskoModule = "${inputs.disko}/module.nix";
              };
              modules = [
                ./hosts/${host}/configuration.nix
                inputs.nix-agent.nixosModules.default
                ./lib/nix-agent-package.nix
                home-manager.nixosModules.home-manager
                {
                  home-manager.useGlobalPkgs = true;
                  home-manager.useUserPackages = true;
                  home-manager.extraSpecialArgs = {
                    inherit
                      inputs
                      self
                      ;
                  };
                  home-manager.backupFileExtension = "backup";
                  home-manager.users.${user} = import userModule;
                }
              ];
            };
        in
        {
          nixosConfigurations = {
            laptop = mkSystem "laptop" "rupan" ./home/rupan/laptop.nix;
            iso = mkSystem "iso" "rupan" ./home/rupan/iso.nix;
            vm = mkSystem "vm" "developer" ./home/rupan/vm.nix;
            vm2 = mkSystem "vm2" "developer" ./home/rupan/vm.nix;
            vm3 = mkSystem "vm3" "developer" ./home/rupan/vm.nix;
          };
        };
    };
}
