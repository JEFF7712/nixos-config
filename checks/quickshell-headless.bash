#!/usr/bin/env bash
# Run a command in a throwaway headless sway with two screens, so the shell
# probe works on the VMs and opens nothing on the desktop.
set -euo pipefail

state_dir=$(mktemp -d)
unset WAYLAND_DISPLAY
WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=2 WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 \
  sway --verbose --config /dev/null >"$state_dir/log" 2>&1 &
sway_pid=$!
trap 'kill "$sway_pid" 2>/dev/null || true; wait "$sway_pid" 2>/dev/null || true; rm -rf "$state_dir"' EXIT

display=
for _ in $(seq 100); do
  display=$(sed -nE "/wayland display '/{s/.*wayland display '([^']+)'.*/\1/p;q}" "$state_dir/log")
  [ -z "$display" ] || break
  kill -0 "$sway_pid" 2>/dev/null || break
  sleep 0.1
done
if [ -z "$display" ]; then
  tail -n 20 "$state_dir/log" >&2
  echo "headless sway did not start" >&2
  exit 1
fi
# The VMs have no GPU.
WAYLAND_DISPLAY=$display QUICKSHELL_TEST_HEADLESS=1 QT_QUICK_BACKEND=software "$@"
