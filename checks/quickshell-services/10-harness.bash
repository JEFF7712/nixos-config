# shellcheck shell=bash
# Sourced by checks/quickshell-services.bash; shares its globals.
fail() {
  printf 'quickshell-services: %s\n' "$*" >&2
  exit 1
}

record_value() {
  local key=$1 record=$2
  awk -F= -v key="$key" '$1 == key { print substr($0, length(key) + 2); exit }' "$record"
}

process_signature() {
  sha256sum "/proc/$1/cmdline" | awk '{ print $1 }'
}

process_start_time() {
  awk '{ print $22 }' "/proc/$1/stat"
}

register_fixture_qs() {
  local pid=$1
  fixture_qs_pids+=("$pid")
  fixture_qs_known[$pid]=1
  fixture_qs_start[$pid]=$(process_start_time "$pid")
  fixture_qs_signature[$pid]=$(process_signature "$pid")
}

fixture_qs_matches() {
  local pid=$1 start signature
  [ -n "${fixture_qs_known[$pid]:-}" ] || return 1
  [ -r "/proc/${pid}/stat" ] || return 1
  start=$(process_start_time "$pid" 2>/dev/null) || return 1
  signature=$(process_signature "$pid" 2>/dev/null) || return 1
  [ "$start" = "${fixture_qs_start[$pid]}" ] \
    && [ "$signature" = "${fixture_qs_signature[$pid]}" ]
}

recorded_pid_matches() {
  local record=$1 prefix=$2 pid start signature state current_start current_signature
  pid=$(record_value "${prefix}pid" "$record")
  start=$(record_value "${prefix}start_time" "$record")
  signature=$(record_value "${prefix}command_signature" "$record")
  [ -n "$pid" ] && [ -r "/proc/${pid}/stat" ] || return 1
  state=$(awk '{ print $3 }' "/proc/${pid}/stat" 2>/dev/null) || return 1
  [ "$state" != Z ] || return 1
  current_start=$(process_start_time "$pid" 2>/dev/null) || return 1
  [ "$current_start" = "$start" ] || return 1
  current_signature=$(process_signature "$pid" 2>/dev/null) || return 1
  [ "$current_signature" = "$signature" ]
}

cleanup_fixture_processes() {
  local state_dir record pid
  for state_dir in "${fixture_state_dirs[@]}"; do
    [ -d "$state_dir/processes" ] || continue
    for record in "$state_dir"/processes/*.record; do
      [ -e "$record" ] || continue
      for prefix in '' child_; do
        if recorded_pid_matches "$record" "$prefix"; then
          pid=$(record_value "${prefix}pid" "$record")
          kill -TERM "$pid" 2>/dev/null || true
        fi
      done
    done
  done
}

wait_for_registered_qs() {
  local pid=$1 timeout_seconds=$2 started rc=0
  [ -z "${fixture_qs_reaped[$pid]:-}" ] || return 0
  started=$SECONDS
  while fixture_qs_matches "$pid"; do
    if ((SECONDS - started >= timeout_seconds)); then
      return 124
    fi
    sleep 0.05
  done
  wait "$pid" 2>/dev/null || rc=$?
  fixture_qs_reaped[$pid]=1
  return "$rc"
}

stop_and_reap_fixture_qs() {
  local pid=$1 rc=0
  [ -z "${fixture_qs_reaped[$pid]:-}" ] || return 0
  if fixture_qs_matches "$pid"; then
    kill -TERM "$pid" 2>/dev/null || true
  fi
  wait_for_registered_qs "$pid" 2 || rc=$?
  if ((rc == 124)); then
    if fixture_qs_matches "$pid"; then
      kill -KILL "$pid" 2>/dev/null || true
    fi
    wait_for_registered_qs "$pid" 2 >/dev/null 2>&1 || true
  fi
  fixture_qs_reaped[$pid]=1
}

cleanup_all_fixtures() {
  local status=$? pid state_dir
  trap - EXIT
  set +e
  for pid in "${fixture_qs_pids[@]}"; do
    stop_and_reap_fixture_qs "$pid"
  done
  cleanup_fixture_processes
  if ((status == 0)); then
    for state_dir in "${fixture_state_dirs[@]}"; do
      [ -d "$state_dir" ] || continue
      rm -rf -- "$state_dir"
    done
  else
    for state_dir in "${fixture_state_dirs[@]}"; do
      [ -d "$state_dir" ] || continue
      printf 'quickshell-services: preserved failed fixture state: %s\n' "$state_dir" >&2
    done
  fi
  exit "$status"
}

trap cleanup_all_fixtures EXIT

wait_for_path() {
  local path=$1 timeout_seconds=$2 started
  started=$SECONDS
  while [ ! -e "$path" ]; do
    if ((SECONDS - started >= timeout_seconds)); then
      return 1
    fi
    sleep 0.05
  done
}

wait_for_process() {
  local pid=$1 timeout_seconds=$2 started rc=0
  started=$SECONDS
  while kill -0 "$pid" 2>/dev/null; do
    if ((SECONDS - started >= timeout_seconds)); then
      return 124
    fi
    sleep 0.05
  done
  wait "$pid" || rc=$?
  if [ -n "${fixture_qs_known[$pid]:-}" ]; then
    fixture_qs_reaped[$pid]=1
  fi
  return "$rc"
}

write_process_identity_record() {
  local pid=$1 record=$2
  {
    printf 'pid=%s\n' "$pid"
    printf 'start_time=%s\n' "$(process_start_time "$pid")"
    printf 'command_signature=%s\n' "$(process_signature "$pid")"
  } >"$record"
}

wait_for_recorded_process() {
  local record=$1 prefix=$2 timeout_seconds=$3 pid started rc=0
  pid=$(record_value "${prefix}pid" "$record")
  started=$SECONDS
  while recorded_pid_matches "$record" "$prefix"; do
    if ((SECONDS - started >= timeout_seconds)); then
      return 124
    fi
    sleep 0.05
  done
  wait "$pid" 2>/dev/null || rc=$?
  return "$rc"
}

assert_fixture_identity_guards() (
  register_fixture_qs "$$"
  fixture_qs_matches "$$" || fail 'live process identity mismatch'
  fixture_qs_start[$$]=stale
  ! fixture_qs_matches "$$" || fail 'cleanup accepted a reused PID'
  fixture_qs_start[$$]=$(process_start_time "$$")
  fixture_qs_signature[$$]=stale
  ! fixture_qs_matches "$$" || fail 'cleanup accepted a changed command'
)
