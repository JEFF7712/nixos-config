# shellcheck shell=bash
# Sourced by checks/quickshell-services.bash; shares its globals.
shell_ipc() {
  XDG_RUNTIME_DIR="$shell_state_dir/run" WAYLAND_DISPLAY="$shell_wayland" \
    "$quickshell_bin" ipc -p "$shell_state_dir/config" call "$@" 2>&1
}

expect_ipc() {
  local expected=$1 actual started=$SECONDS
  shift
  while actual=$(shell_ipc fixture "$@") || true; [ "$actual" != "$expected" ]; do
    if ((SECONDS - started >= 10)); then
      sed -n '1,240p' "$shell_state_dir/quickshell.log" >&2
      fail "shell $*: expected [$expected], got [$actual]"
    fi
    sleep 0.05
  done
}

# Runs the real shell.qml on two screens and opens every popup, so a missing or
# shadowed service binding fails here instead of on the desktop.
run_shell_probe() {
  local qs_pid bus_pid bus path module popup demand output helper record
  local -a records
  printf 'quickshell-services: run_shell_probe\n'
  [ -n "${QUICKSHELL_TEST_HEADLESS:-}" ] || fail 'run this through just quickshell-test: it would open bars on the desktop'
  shell_state_dir=$(mktemp -d "${TMPDIR:-/tmp}/quickshell-shell.XXXXXX")
  fixture_state_dirs+=("$shell_state_dir")
  mkdir -p "$shell_state_dir/fixture-bin" "$shell_state_dir/home" "$shell_state_dir/config"
  mkdir -m 700 "$shell_state_dir/run"
  cp -a "$repo_root/home/configs/quickshell/." "$shell_state_dir/config/"
  { sed '$d' "$repo_root/home/configs/quickshell/shell.qml"; cat "$shell_fixture_qml/probe.qml.in"; } \
    >"$shell_state_dir/config/shell.qml"
  ln -s "$audio_fixture_bin"/{niri,playerctl,cava,systemctl,lock-screen} "$shell_state_dir/fixture-bin/"
  jq '.scenarios.onePlayer.state | .status = "Playing"' "$media_fixture_qml/policy.json" >"$shell_state_dir/player.json"
  printf '[{"id":1,"idx":1,"output":"HEADLESS-1","is_active":true},{"id":2,"idx":2,"output":"HEADLESS-2"}]\n' \
    >"$shell_state_dir/workspaces.json"
  printf 'null\n' >"$shell_state_dir/focused-window.json"
  mkfifo "$shell_state_dir"/{niri-event,follow,cava}.fifo
  : >"$shell_state_dir/actions.log"

  # Keep the shell off the desktop's buses, sockets and personal scripts.
  dbus-daemon --nofork --config-file="$shell_fixture_qml/bus.conf" --print-address=1 \
    >"$shell_state_dir/bus" 2>"$shell_state_dir/bus.log" &
  bus_pid=$!
  until [ -s "$shell_state_dir/bus" ]; do
    kill -0 "$bus_pid" 2>/dev/null || fail "private bus did not start: $(cat "$shell_state_dir/bus.log")"
    sleep 0.05
  done
  register_fixture_qs "$bus_pid"
  bus=$(cat "$shell_state_dir/bus")
  shell_wayland=$WAYLAND_DISPLAY
  [[ "$shell_wayland" == /* ]] || shell_wayland="$XDG_RUNTIME_DIR/$shell_wayland"
  path=$(tr ':' '\n' <<<"$PATH" | grep -v "^$HOME/" | paste -sd:)
  env -u XDG_CONFIG_HOME -u XDG_CACHE_HOME -u XDG_STATE_HOME -u XDG_DATA_HOME \
    HOME="$shell_state_dir/home" XDG_RUNTIME_DIR="$shell_state_dir/run" WAYLAND_DISPLAY="$shell_wayland" \
    DBUS_SESSION_BUS_ADDRESS="$bus" DBUS_SYSTEM_BUS_ADDRESS="$bus" \
    PATH="$shell_state_dir/fixture-bin:$path" QS_TEST_STATE_DIR="$shell_state_dir" \
    QS_TEST_EXPECTED_CONFIG="$shell_state_dir/config/cava-bar.conf" QT_QPA_PLATFORM=wayland \
    "$quickshell_bin" --no-color -p "$shell_state_dir/config" >"$shell_state_dir/quickshell.log" 2>&1 &
  qs_pid=$!
  register_fixture_qs "$qs_pid"

  expect_ipc 'HEADLESS-1 HEADLESS-2' screens
  register_fixture_qs "$qs_pid"
  expect_ipc 'HEADLESS-1 HEADLESS-2' bars
  expect_ipc true cava

  while read -r module popup demand; do
    for output in HEADLESS-1 HEADLESS-2; do
      shell_ipc popup close
      shell_ipc fixture click "$output" "$module"
      expect_ipc "$popup@$output" open
      expect_ipc "$demand" demand
    done
  done <<'MODULES'
volume volume
brightness brightness brightness
wifi wifi wifi
bluetooth bluetooth bluetooth
battery battery battery
clock calendar
notifications notifications
system system system
media media media
MODULES
  shell_ipc popup close
  expect_ipc '' open
  expect_ipc '' demand

  # With the bar's media pill hidden, the popup alone keeps the visualizer going.
  shell_ipc fixture hideMediaPill
  expect_ipc false cava
  shell_ipc fixture click HEADLESS-1 media
  expect_ipc true cava
  shell_ipc popup close

  # Headless sway has no pointer to turn a wheel with.
  rg -F -q 'niriService.focusAdjacent(topbarWindow.screen.name,' "$repo_root/home/configs/quickshell/Topbar.qml" \
    || fail 'the workspace wheel must target the screen of its own bar'

  expect_ipc 1 workspaces HEADLESS-1
  expect_ipc 2 workspaces HEADLESS-2
  shell_ipc fixture clickWorkspace HEADLESS-2 2
  for _ in $(seq 100); do
    [ "$(wc -l <"$shell_state_dir/actions.log")" -lt 2 ] || break
    sleep 0.05
  done
  [ "$(cat "$shell_state_dir/actions.log")" = $'focus-monitor HEADLESS-2\nfocus-workspace 2' ] \
    || fail "workspace click ran: $(cat "$shell_state_dir/actions.log")"

  DBUS_SESSION_BUS_ADDRESS=$bus busctl --user call org.freedesktop.Notifications /org/freedesktop/Notifications \
    org.freedesktop.Notifications Notify 'susssasa{sv}i' fixture 0 '' Title Body 0 0 0 >/dev/null
  expect_ipc '1 1' notifications

  ! rg -n 'TypeError|ReferenceError|Unable to assign|Failed to load configuration|ERROR:' "$shell_state_dir/quickshell.log" \
    || fail 'the shell logged a binding or construction error'

  # A crashed shell must not leave its helpers running.
  kill -KILL "$qs_pid"
  { wait "$qs_pid" || true; } 2>/dev/null
  fixture_qs_reaped[$qs_pid]=1
  for helper in niri-stream follow cava; do
    records=("$shell_state_dir/processes/$helper".*.record)
    [ -e "${records[0]}" ] || fail "the shell never started $helper"
    for record in "${records[@]}"; do
      timeout 5 tail --pid="$(record_value pid "$record")" -f /dev/null \
        || fail "$helper survived a shell crash"
    done
  done
  stop_and_reap_fixture_qs "$bus_pid"
}
