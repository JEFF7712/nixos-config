#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Each suite owns its fixture state, background jobs and EXIT trap.
run_suite() (
  tmpdir="$(mktemp -d)"

  home="$tmpdir/home"
  profiles="$home/.config/desktop-profiles"
  bin_dir="$tmpdir/bin"
  log="$tmpdir/commands.log"
  real_jq="$(command -v jq)"
  bar_state="$tmpdir/bar.state"
  notification_state="$tmpdir/notification.state"
  export PROFILE_THEME_SELECTOR="$REPO_ROOT/home/scripts/select-quickshell-theme"
  export NOTIFICATION_STATE="$notification_state"

  for part in "$REPO_ROOT"/checks/profile-transition/[123]*.bash "$1"; do
    # shellcheck source=/dev/null
    source "$part"
  done
)

pids=()
for suite in "$REPO_ROOT"/checks/profile-transition/[4-9]*.bash; do
  run_suite "$suite" &
  pids+=("$!")
done

status=0
for pid in "${pids[@]}"; do
  wait "$pid" || status=$?
done
exit "$status"
