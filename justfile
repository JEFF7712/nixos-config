default:
  @just --list

fmt:
  nix fmt

fmt-check:
  nix fmt -- --fail-on-change --no-cache

shell-check:
  git grep -IlE '^#!.*\b(bash|sh|dash|ksh)\b|^# shellcheck shell=bash' -- home/scripts checks hooks | xargs -r -P 4 -n 20 shellcheck -S error

lid-close-check:
  bash checks/lid-close-action.bash

[parallel]
wallpaper-script-check: _profile-transition _wallpaper-checks

[private]
_profile-transition:
  bash checks/profile-transition.bash

[private]
_wallpaper-checks:
  printf '%s\n' wallpaper-scripts iris-render temperature-render sharp-matugen merge-ini-section spicetify-theme profile-manifest lock-screen profile-gsettings kitty-agent-colors | xargs -P 4 -I{} bash checks/{}.bash

check-local-bin:
  bash checks/local-bin-rot.bash

check-flake-update:
  bash checks/nix-pin-nixpkgs.bash
  bash checks/flake-update-gated.bash
  bash checks/nix-cascade-guard.bash

network-check:
  bash checks/network-events.bash

get-config-check:
  bash checks/get-config.bash

check-agent-docs:
  bash checks/agent-docs.bash

check-agent-workflows:
  bash checks/agent-workflows.bash

# Impure standalone eval of laptop-safety asserts; `nix flake check` owns the
# same asserts via flake.checks.laptop-safety — prefer flake-check.
check-laptop-safety:
  iets eval --impure --expr 'let config = (builtins.getFlake (toString ./.)).nixosConfigurations.laptop.config; in import ./checks/laptop-safety.nix { inherit config; }'

impermanence-check:
  bash checks/impermanence.bash

plymouth-theme-check:
  bash checks/plymouth-theme.bash

qml-lint:
  command -v qmllint >/dev/null || exec nix shell --inputs-from . nixpkgs#qt6.qtdeclarative -c just qml-lint; \
  qmllint \
    --import disable \
    --unqualified disable \
    --unresolved-type disable \
    --missing-property disable \
    --missing-type disable \
    --unresolved-alias disable \
    --block-scope-var-declaration disable \
    --confusing-expression-statement disable \
    --id-shadows-member disable \
    --max-warnings 0 \
    $(git ls-files '*.qml')

quickshell-test:
  QT_QPA_PLATFORM=offscreen nix shell --inputs-from . nixpkgs#qt6.qtdeclarative -c bash checks/quickshell-services.bash

eval target="laptop":
  iets eval ".#nixosConfigurations.{{target}}.config.system.build.toplevel.drvPath"

# Preview local builds and downloads. Switch runs its own native Nix cascade guard.
[positional-arguments]
plan target="laptop":
  #!/usr/bin/env bash
  set -euo pipefail
  ref=".#nixosConfigurations.$1.config.system.build.toplevel"
  if command -v iets >/dev/null && iets build --builder daemon --dry-run "$ref"; then
    exit 0
  fi
  printf 'iets could not produce a plan, retrying with Nix\n' >&2
  exec nix build --dry-run --no-link --no-write-lock-file "$ref"

eval-all:
  just eval laptop
  just eval iso
  just eval vm

# The vmVariant is a separate eval; `just eval` won't catch breakage in it.
eval-vm target="laptop":
  iets eval ".#nixosConfigurations.{{target}}.config.system.build.vm.drvPath"

flake-check:
  nix flake check

# Targeted standalone profile eval; `nix flake check` owns the same check via
# flake.checks.profiles so full `just check` / CI share one laptop evaluation.
# Builds the flake's profiles check (same asserts as `nix flake check`); an
# --apply import of ./checks/profiles.nix is refused in pure evaluation.
check-profiles:
  cat "$(nix build --no-link --no-write-lock-file --print-out-paths .#checks.x86_64-linux.profiles)"

check-changed base="":
  CHECK_CHANGED_BASE='{{base}}' bash checks/run-changed-checks.bash

check-changed-test:
  bash checks/check-changed.bash

diff-check base="HEAD":
  bash checks/run-whitespace-check.bash '{{base}}'

# check-local-bin also runs here because only the real home has files to scan.
[parallel]
check: fmt-check check-local-bin diff-check quickshell-test flake-check

# What `nix flake check` runs in its `scripts` check, which CI builds.
[parallel]
source-checks: check-agent-docs check-agent-workflows shell-check check-flake-update network-check get-config-check impermanence-check check-local-bin lid-close-check qml-lint plymouth-theme-check wallpaper-script-check

# Laptop eval (iets, tracing-cached) only when changes can affect eval;
# QUICK_FORCE_EVAL=1 forces it. Run once per batch of edits.
quick:
  bash checks/quick.bash

agent-context:
  #!/usr/bin/env bash
  set -euo pipefail

  repo=$(pwd)
  active_profile="unknown"
  active_variant="unknown"
  profile_dir="${HOME}/.config/desktop-profiles"

  if [ -r "${profile_dir}/active" ]; then
    active_profile=$(cat "${profile_dir}/active")
  fi

  if [ -r "${profile_dir}/active-variant" ]; then
    active_variant=$(cat "${profile_dir}/active-variant")
  fi

  printf 'Repo\n'
  printf '  path: %s\n' "$repo"
  printf '  branch: %s\n' "$(git branch --show-current 2>/dev/null || printf 'unknown')"
  printf '\n'

  printf 'Git\n'
  if git diff --quiet -- . && git diff --cached --quiet -- .; then
    printf '  working tree: clean\n'
  else
    git status --short | sed 's/^/  /'
  fi
  printf '\n'

  printf 'Hosts\n'
  find hosts -mindepth 1 -maxdepth 1 -type d -printf '  %f\n' | sort
  printf '\n'

  printf 'Active desktop profile\n'
  printf '  profile: %s\n' "$active_profile"
  printf '  variant: %s\n' "$active_variant"
  printf '\n'

  printf 'Suggested validation\n'
  printf '  low-risk Nix edit: just quick\n'
  printf '  profile/theme edit: just check-profiles && just fmt-check\n'
  printf '  shell script edit: just shell-check\n'
  printf '  Quickshell edit: just qml-lint && just eval laptop\n'
  printf '  package/overlay edit: just build laptop\n'
  printf '  pre-handoff: just check-changed\n'
  printf '  broad/risky changes: just check\n'
  printf '\n'

  printf 'Self-improvement\n'
  printf '  closeout: agent-self-improve --check\n'
  printf '  edit tooling only when durable friction appears\n'

update *inputs:
  ./home/scripts/flake-update-gated --repo "{{ justfile_directory() }}" {{inputs}}

build target="laptop":
  nix build --no-write-lock-file ".#nixosConfigurations.{{target}}.config.system.build.toplevel"

build-iso:
  nix build .#nixosConfigurations.iso.config.system.build.isoImage

# Build the live ISO and publish to https://nix.rupan.dev
publish-iso:
  ./home/scripts/publish-iso

# Boot the host config in a throwaway QEMU VM (login rupan/rupan, see
# virtualisation.vmVariant in the host config). Disk image lives in /tmp so
# state never accumulates in the repo.
vm target="laptop":
  nix build --no-write-lock-file --out-link result-vm ".#nixosConfigurations.{{target}}.config.system.build.vm"
  NIX_DISK_IMAGE=/tmp/nixos-vm-{{target}}.qcow2 ./result-vm/bin/run-*-vm

vm-iso: build-iso
  qemu-system-x86_64 -enable-kvm -m 8192 -smp 4 -boot d -cdrom result/iso/*.iso

# Boot the laptop's real disko layout (GPT + LUKS2 + btrfs subvolumes) inside
# QEMU and boot from it.
vm-disko:
  nix run --no-write-lock-file -L ".#nixosConfigurations.laptop.config.system.build.vmWithDisko"

dry:
  sudo "$(readlink -f "$(command -v nixos-rebuild)")" dry-activate --flake "{{ justfile_directory() }}#laptop"

# Caps must match hosts/laptop/base.nix sudoers pin. Root ignores user nix.conf.
# flock serializes switches: two full builds OOM the ~31G box.
switch host="laptop":
  #!/usr/bin/env bash
  set -euo pipefail
  case '{{host}}' in
    laptop) max_jobs=2; build_cores=8 ;;
    vm|vm2) max_jobs=1; build_cores=2 ;;
    *) echo "unsupported switch target: {{host}}" >&2; exit 1 ;;
  esac
  lock="${TMPDIR:-/tmp}/nixos-switch.lock"
  exec {fd}>>"$lock"
  if ! flock -n "$fd"; then
    echo "another switch or flake update holds $lock; wait for it to finish." >&2
    exit 1
  fi
  # A local switch is an experiment: keep comin from replacing it.
  if systemctl cat comin.service >/dev/null 2>&1 && [ ! -e /var/lib/nixos-deploy/paused ]; then
    ./home/scripts/nixos-deploy pause
  fi
  # Refuse a toolchain-cascade switch. FORCE=1 to override.
  toplevel=".#nixosConfigurations.{{host}}.config.system.build.toplevel"
  pin=./home/scripts/nix-pin-nixpkgs-running
  if [ "${FORCE:-0}" != "1" ]; then
    rc=0
    ./home/scripts/nix-cascade-guard "$toplevel" || rc=$?
    if [ "$rc" = "10" ]; then
      echo "cascade: this switch would rebuild the toolchain from source (nixpkgs tip not cached yet)." >&2
      running=$("$pin" --rev)
      locked=$("$pin" --locked-rev)
      if [ "$running" = "$locked" ]; then
        echo "nixpkgs is already the running revision ${running:0:7}; pinning will not help." >&2
        echo "options: wait ~a day for hydra, or override with 'FORCE=1 just switch'." >&2
        exit 1
      fi
      answer=
      if [ -t 0 ]; then
        printf 'Pin nixpkgs back to running revision %s and continue? [y/N] ' "${running:0:7}" >&2
        read -r answer || true
      elif exec 3<>/dev/tty; then
        printf 'Pin nixpkgs back to running revision %s and continue? [y/N] ' "${running:0:7}" >&3
        read -r -t 60 answer <&3 || true
        exec 3>&-
      fi
      case "$answer" in
        y | Y | yes | YES)
          "$pin"
          rc=0
          ./home/scripts/nix-cascade-guard "$toplevel" || rc=$?
          if [ "$rc" = "10" ]; then
            echo "cascade: still above threshold after pinning; wait for hydra or FORCE=1 just switch." >&2
            exit 1
          elif [ "$rc" != "0" ]; then
            echo "cascade-guard error (rc=$rc); proceeding without it." >&2
          fi
          ;;
        *)
          echo "options: wait ~a day for hydra, pin nixpkgs back, or override with 'FORCE=1 just switch'." >&2
          exit 1
          ;;
      esac
    elif [ "$rc" != "0" ]; then
      echo "cascade-guard error (rc=$rc); proceeding without it." >&2
    fi
  fi
  started=$SECONDS
  sudo "$(readlink -f "$(command -v nh)")" os switch -R "{{ justfile_directory() }}" -H '{{host}}' -- --max-jobs "$max_jobs" --cores "$build_cores"
  home/scripts/laptop-health switch "$((SECONDS - started))" | logger -t laptop-health || true

# Deliver the current branch to protected main: preflight, checks, push,
# PR, wait for Woodpecker green, merge, sync, delete the branch. See docs/deployment.md.
[positional-arguments]
ship *args:
  ./home/scripts/nixos-ship "$@"

gc:
  nh clean all --keep-since 30d
