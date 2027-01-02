#!/usr/bin/env bash
# Only an idle, disconnected session showing the archive notice may be stopped.
set -euo pipefail

cd "$(dirname "$0")/.."

home=$(mktemp -d)
socket=$home/tmux
trap 'tmux -S "$socket" kill-server 2>/dev/null || true; rm -rf "$home"' EXIT
mkdir -p "$home/.claude/sessions"
notice="Remote Control disconnected — this session was ended or archived from another device or app (code 4090)"

# name, status, bridge id as JSON, text on screen, start time (default: real)
session() {
  local name=$1 status=$2 bridge=$3 text=$4 start=${5:-} pid
  # Forty columns, so the notice wraps as it does on a phone-sized pane.
  tmux -S "$socket" -f /dev/null new-session -d -s "$name" -x 40 -y 20 \
    "printf '%s\n' '$text'; exec sleep 300"
  pid=$(tmux -S "$socket" list-panes -t "$name" -F '#{pane_pid}')
  [ -n "$start" ] || start=$(sed 's/.*) //' "/proc/$pid/stat" | cut -d' ' -f20)
  printf '{"pid":%s,"procStart":"%s","sessionId":"%s","cwd":"/","status":"%s","bridgeSessionId":%s}\n' \
    "$pid" "$start" "$name" "$status" "$bridge" >"$home/.claude/sessions/$name.json"
}

export LC_ALL=C.UTF-8
session archived idle null "$notice"
session working busy null "$notice"
session reconnected idle '"session_x"' "$notice"
session offline idle null "Remote Control disconnected — network error"
session reused-pid idle null "$notice" 1
printf 'not json' >"$home/.claude/sessions/broken.json"
sleep 1

# The bare environment the systemd timer gives it.
env -i HOME="$home" PATH="$PATH" home/scripts/claude-close-archived
sleep 1

left=$(tmux -S "$socket" list-sessions -F '#{session_name}' | sort | paste -sd ' ')
if [ "$left" != "offline reconnected reused-pid working" ]; then
  echo "wrong sessions left running: $left" >&2
  exit 1
fi
echo 'claude-close-archived: only the archived session was stopped'
