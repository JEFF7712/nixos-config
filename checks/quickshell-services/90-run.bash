# shellcheck shell=bash
# Sourced by checks/quickshell-services.bash; shares its globals.
assert_fixture_identity_guards
assert_shell_wiring
assert_variant_topbar_bindings_are_root_qualified

run_unit_tests

(
  trap cleanup_all_fixtures EXIT
  run_media_service_probe
  run_cava_service_probe
) &
media_pid=$!

(
  trap cleanup_all_fixtures EXIT
  run_power_service_probe
  run_power_destruction_probe probe
  run_power_destruction_probe action
) &
power_pid=$!

(
  trap cleanup_all_fixtures EXIT
  run_native_construction_probes
  run_brightness_service_probe
  run_power_native_construction_probe
  run_system_service_probe
  run_niri_service_probe
  run_network_native_construction_probe
  run_bluetooth_native_construction_probe
  run_popup_only_composition_probe
) &
native_pid=$!

status=0
for pid in "$media_pid" "$power_pid" "$native_pid"; do
  wait "$pid" || status=$?
done
exit "$status"
