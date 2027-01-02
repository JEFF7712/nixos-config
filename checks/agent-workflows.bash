#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

require_executable() {
  local path=$1

  if [ ! -x "$path" ]; then
    echo "missing executable: $path" >&2
    exit 1
  fi
}

require_executable checks/agent-invariants.bash
require_executable home/scripts/new-nixos-module
require_executable home/scripts/new-home-module
require_executable hooks/after-edit
require_executable hooks/before-shell
require_executable hooks/session-start
bash checks/agent-hooks.bash
bash checks/check-changed.bash
bash checks/check-whitespace.bash

git_metadata_fixture=checks/.git/agent-invariants-hardcoded-path-test
mkdir -p "${git_metadata_fixture%/*}"
printf '/home/rupan/%s\n' nixos >"$git_metadata_fixture"
if ! invariants_output=$(bash checks/agent-invariants.bash 2>&1); then
  rm -f "$git_metadata_fixture"
  rmdir "${git_metadata_fixture%/*}" 2>/dev/null || true
  if grep -Eq '(^|/|:)\.git(:|/)' <<<"$invariants_output"; then
    echo "agent invariants scanned Git metadata:" >&2
  fi
  printf '%s\n' "$invariants_output" >&2
  exit 1
fi
rm -f "$git_metadata_fixture"
rmdir "${git_metadata_fixture%/*}" 2>/dev/null || true

invariant_fixture=checks/.agent-invariants-hardcoded-path-test
printf '/home/rupan/%s\n' nixos >"$invariant_fixture"
if fixture_output=$(bash checks/agent-invariants.bash 2>&1); then
  rm -f "$invariant_fixture"
  echo "agent invariants missed a hardcoded repo path in a project file" >&2
  exit 1
fi
rm -f "$invariant_fixture"
if ! grep -Fq "$invariant_fixture" <<<"$fixture_output"; then
  echo "agent invariants failed for an unexpected reason:" >&2
  printf '%s\n' "$fixture_output" >&2
  exit 1
fi

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT

mkdir -p "$tmpdir/modules/nixos" "$tmpdir/modules/home-manager"

NIXOS_REPO_ROOT="$tmpdir" home/scripts/new-nixos-module test-service >/dev/null
NIXOS_REPO_ROOT="$tmpdir" home/scripts/new-home-module test-tool >/dev/null

nixos_module="$tmpdir/modules/nixos/test-service.nix"
home_module="$tmpdir/modules/home-manager/test-tool.nix"

# The option must exist, be named after the module, and gate the whole config.
assert_scaffold() {
  local module=$1 name=$2 packages=$3 result
  result=$(nix-instantiate --eval --strict --json --expr "
    let
      module = import $module {
        pkgs = { };
        lib = {
          mkEnableOption = name: name;
          mkIf = condition: content: { inherit condition content; };
        };
        config.$name.enable = \"gate\";
      };
    in
    [ module.options.$name.enable module.config.condition module.config.content.$packages ]")
  if [ "$result" != "[\"$name\",\"gate\",[]]" ]; then
    echo "scaffolded module $name evaluates to $result" >&2
    exit 1
  fi
}

assert_scaffold "$nixos_module" test-service environment.systemPackages
assert_scaffold "$home_module" test-tool home.packages

if NIXOS_REPO_ROOT="$tmpdir" home/scripts/new-nixos-module test-service >/dev/null 2>&1; then
  echo "new-nixos-module overwrote an existing module" >&2
  exit 1
fi

if NIXOS_REPO_ROOT="$tmpdir" home/scripts/new-home-module test-tool >/dev/null 2>&1; then
  echo "new-home-module overwrote an existing module" >&2
  exit 1
fi
