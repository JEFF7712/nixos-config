# shellcheck shell=bash
# Sourced by checks/quickshell-services.bash; shares its globals.
run_unit_tests() {
  local qmltestrunner_bin qt_qml_dir
  printf 'quickshell-services: run_unit_tests\n'
  qmltestrunner_bin=$(command -v qmltestrunner || true)
  [ -n "$qmltestrunner_bin" ] || fail 'qmltestrunner is absent from the test environment'
  qt_qml_dir="$(dirname "$(dirname "$qmltestrunner_bin")")/lib/qt-6/qml"
  QT_QPA_PLATFORM=offscreen qmltestrunner \
    -import "$qt_qml_dir" \
    -input "${repo_root}/tests/quickshell/unit"
}

run_native_construction_probes() {
  local state_dir qs_pid rc=0
  printf 'quickshell-services: run_native_construction_probes\n'
  [ -n "$quickshell_bin" ] || fail 'host quickshell is absent; expected quickshell 0.3.0 or newer on PATH'

  state_dir=$(mktemp -d "${TMPDIR:-/tmp}/quickshell-audio-native.XXXXXX")
  fixture_state_dirs+=("$state_dir")
  mkdir -p "$state_dir/fixture-bin" "$state_dir/config/services/internal"
  ln -s "$audio_fixture_bin/pavucontrol" "$state_dir/fixture-bin/pavucontrol"
  cp "$audio_native_fixture_qml/shell.qml" "$state_dir/config/shell.qml"
  cp "$repo_root/home/configs/quickshell/services/AudioService.qml" "$state_dir/config/services/AudioService.qml"
  cp "$repo_root/home/configs/quickshell/services/internal/AudioReducer.js" "$state_dir/config/services/internal/AudioReducer.js"
  cp "$repo_root/home/configs/quickshell/services/internal/AudioModel.qml" "$state_dir/config/services/internal/AudioModel.qml"
  cp "$repo_root/home/configs/quickshell/services/internal/PipewireAudioBackend.qml" "$state_dir/config/services/internal/PipewireAudioBackend.qml"

  PATH="$state_dir/fixture-bin:$PATH" QS_TEST_STATE_DIR="$state_dir" QT_QPA_PLATFORM=offscreen \
    "$quickshell_bin" --no-color -p "$state_dir/config" >"$state_dir/quickshell.log" 2>&1 &
  qs_pid=$!
  register_fixture_qs "$qs_pid"

  if ! wait_for_path "$state_dir/ready" 10; then
    kill -TERM "$qs_pid" 2>/dev/null || true
    sed -n '1,240p' "$state_dir/quickshell.log" >&2
    fail 'native audio fixture did not become ready within ten seconds'
  fi
  wait_for_process "$qs_pid" 10 || rc=$?
  if ((rc != 0)); then
    kill -TERM "$qs_pid" 2>/dev/null || true
    sed -n '1,240p' "$state_dir/quickshell.log" >&2
    fail "native audio fixture exited unsuccessfully or timed out (rc=${rc})"
  fi
  jq -e '.passed == true and
    (.diagnostics.available | type == "boolean") and
    (.diagnostics.skipped | type == "boolean") and
    (.diagnostics.volumePercent | type == "number") and
    (.diagnostics.volumePercent | floor) == .diagnostics.volumePercent and
    (.diagnostics.volumePercent >= 0) and
    (.diagnostics.volumePercent <= 100) and
    (.diagnostics.muted | type == "boolean") and
    if .diagnostics.skipped == true then
      .diagnostics.available == false
    else
      .diagnostics.skipped == false and
      .diagnostics.available == true
    end' \
    "$state_dir/result.json" >/dev/null || {
    jq . "$state_dir/result.json" >&2 || true
    fail 'native audio fixture reported invalid construction diagnostics'
  }
  ! rg -n 'TypeError|ReferenceError|Failed to load configuration|ERROR:' "$state_dir/quickshell.log" \
    || {
    sed -n '1,240p' "$state_dir/quickshell.log" >&2
    fail 'native audio fixture logged a binding or construction error'
  }
  [ "$(cat "$state_dir/pavucontrol-actions.log")" = launch ] \
    || fail 'native audio fixture did not record exactly one detached mixer launch'
  jq -c '.diagnostics' "$state_dir/result.json"
}
