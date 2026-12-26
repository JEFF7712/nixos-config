# shellcheck shell=bash
# Sourced by checks/quickshell-services.bash; shares its globals.
assert_shell_wiring() {
  local production_dir="$repo_root/home/configs/quickshell"
  local shell="$production_dir/shell.qml"
  local media_model="$production_dir/services/internal/MediaModel.qml"
  local cava_service="$production_dir/services/CavaService.qml"
  local niri_model="$production_dir/services/internal/NiriModel.qml"
  local system_model="$production_dir/services/internal/SystemModel.qml"
  local power_model="$production_dir/services/internal/PowerModel.qml"

  rg -U -q 'VolumePopup[[:space:]]*\{[^}]*audioService:[[:space:]]*audioService' "$shell" \
    || fail 'production shell.qml does not wire audioService directly to VolumePopup'
  rg -U -q 'Services\.MediaService[[:space:]]*\{[^}]*audioService:[[:space:]]*audioService' "$shell" \
    || fail 'production shell.qml does not wire AudioService directly to MediaService'

  # playerctl --follow only reprints when the formatted string changes; status-only
  # misses track swaps while Playing (popup/bar stay stale until a click reconciles).
  rg -F -q '"{{status}}\t{{title}}\t{{artist}}\t{{album}}\t{{mpris:artUrl}}\t{{mpris:length}}\t{{shuffle}}\t{{loop}}"' "$media_model" \
    || fail 'MediaModel follow format must include track fields, not status alone'

  rg -U -q 'MediaPopup[[:space:]]*\{[^}]*mediaService:[[:space:]]*mediaService' "$shell" \
    || fail 'production shell.qml does not wire MediaService directly to MediaPopup'

  if ! rg -q '^bars = 12$' "$production_dir/cava-bar.conf" \
    || ! rg -q '^var barCount = 12;$' "$production_dir/services/internal/CavaParser.js"; then
    fail 'Cava parser width must match cava-bar.conf'
  fi
  rg -U -q 'command:[[:space:]]*\["setpriv",[[:space:]]*"--pdeathsig",[[:space:]]*"TERM",[[:space:]]*"--",[[:space:]]*"cava",[[:space:]]*"-p",[[:space:]]*root\._configPath\]' "$cava_service" \
    || fail 'CavaService.qml must own the parent-death-protected Cava command'

  rg -U -q 'Services\.CavaService[[:space:]]*\{[^}]*playing:[[:space:]]*mediaService\.playing[^}]*requested:[[:space:]]*root\.anyBarCavaRequested[[:space:]]*\|\|[[:space:]]*mediaPopup\.active' "$shell" \
    || fail 'production shell.qml must bind exact media, multi-bar, and popup Cava demand'

  rg -q 'readonly property bool cavaRequested:[[:space:]]*mediaPill\.visible' "$production_dir/Topbar.qml" \
    || fail 'Topbar.qml Cava demand must exactly follow mediaPill.visible'

  rg -U -q 'BatteryPopup[[:space:]]*\{[^}]*powerService:[[:space:]]*powerService' "$shell" \
    || fail 'production shell.qml does not wire PowerService directly to BatteryPopup'
  rg -U -q 'Services\.PowerService[[:space:]]*\{[^}]*detailedMonitoring:[[:space:]]*batteryPopup\.active[[:space:]]*\|\|[[:space:]]*batteryPopup\.warming' "$shell" \
    || fail 'production shell.qml must bind power cadence demand to BatteryPopup active and warming state'
  rg -q 'interval:[[:space:]]*root\.detailedMonitoring \? 5000 : 30000' "$power_model" \
    || fail 'PowerModel cadence must be five seconds shown and thirty seconds hidden'

  rg -U -q 'BrightnessPopup[[:space:]]*\{[^}]*brightnessService:[[:space:]]*brightnessService' "$shell" \
    || fail 'production shell.qml does not wire brightnessService directly to BrightnessPopup'
  rg -U -q 'Services\.BrightnessService[[:space:]]*\{[^}]*detailedMonitoring:[[:space:]]*brightnessPopup\.active' "$shell" \
    || fail 'production shell.qml must bind brightness cadence demand to BrightnessPopup active state'

  rg -U -q 'SystemPopup[[:space:]]*\{[^}]*systemService:[[:space:]]*systemService' "$shell" \
    || fail 'production shell.qml does not wire systemService directly to SystemPopup'
  rg -U -q 'Services\.SystemService[[:space:]]*\{[^}]*detailedMonitoring:[[:space:]]*systemPopup\.active[[:space:]]*\|\|[[:space:]]*systemPopup\.warming' "$shell" \
    || fail 'production shell.qml must bind system metadata cadence demand to SystemPopup active and warming state'

  rg -U -q 'id:[[:space:]]*metricsTimer[^}]*interval:[[:space:]]*3000' "$system_model" \
    || fail 'CPU and memory polling cadence must remain three seconds'
  rg -U -q 'id:[[:space:]]*diskTimer[^}]*interval:[[:space:]]*60000' "$system_model" \
    || fail 'Disk polling must use the slower sixty-second cadence'

  rg -U -q 'command:[[:space:]]*\["setpriv",[[:space:]]*"--pdeathsig",[[:space:]]*"TERM",[[:space:]]*"--",[[:space:]]*"niri",[[:space:]]*"msg",[[:space:]]*"-j",[[:space:]]*"event-stream"\]' "$niri_model" \
    || fail 'NiriModel.qml must own the exact parent-death-protected event-stream argv'

  rg -q 'visible:[[:space:]]*model\.output[[:space:]]*===[[:space:]]*topbarWindow\.screen\.name' "$production_dir/Topbar.qml" \
    || fail 'Topbar.qml must show only workspaces assigned to its screen'

  rg -F -q 'niriService.focusWorkspace(topbarWindow.screen.name,' "$production_dir/Topbar.qml" \
    || fail 'Topbar.qml workspace click must target its own screen'
  rg -F -q 'niriService.focusAdjacent(topbarWindow.screen.name,' "$production_dir/Topbar.qml" \
    || fail 'Topbar.qml workspace wheel must target its own screen'

  rg -U -q 'Services\.NetworkService[[:space:]]*\{[^}]*scanningRequested:[[:space:]]*wifiPopup\.active[[:space:]]*\|\|[[:space:]]*wifiPopup\.warming' "$shell" \
    || fail 'production shell.qml must bind scanningRequested to WifiPopup active and warming state'

  rg -U -q 'WifiPopup[[:space:]]*\{[^}]*networkService:[[:space:]]*networkService' "$shell" \
    || fail 'production shell.qml does not wire networkService directly to WifiPopup'

  rg -U -q 'Services\.BluetoothService[[:space:]]*\{[^}]*detailedMonitoring:[[:space:]]*bluetoothPopup\.active[[:space:]]*\|\|[[:space:]]*bluetoothPopup\.warming' "$shell" \
    || fail 'production shell.qml must bind bluetooth cadence demand to BluetoothPopup active and warming state'

  rg -U -q 'BluetoothPopup[[:space:]]*\{[^}]*bluetoothService:[[:space:]]*bluetoothService' "$shell" \
    || fail 'production shell.qml does not wire bluetoothService directly to BluetoothPopup'

  rg -U -q 'Variants[[:space:]]*\{[^}]*id:[[:space:]]*barVariants[^}]*model:[[:space:]]*Quickshell\.screens' "$shell" \
    || fail 'production shell.qml must create a Topbar variant for every connected screen'
  rg -U -q 'Topbar[[:space:]]*\{[^}]*property var modelData[^}]*screen:[[:space:]]*modelData' "$shell" \
    || fail 'each Topbar variant must bind its window to its model screen'
  rg -q 'root\.showOnly\([^,]+,[^,]+,[[:space:]]*modelData\)' "$shell" \
    || fail 'Topbar popups must open on the screen of the clicked bar'
  rg -q 'notificationCount:[[:space:]]*NotifService\.count' "$shell" \
    || fail 'production shell.qml must bind Topbar notificationCount from NotifService.count'

  rg -U -q 'function batteryIcon\(\)[^{]*\{[^}]*if \(!topbarWindow\.powerService\.available\)[[:space:]]*return "󰁹"' \
    "$production_dir/Topbar.qml" \
    || fail 'Topbar unavailable battery icon no longer preserves the previous full/default visual'
  ! rg -n 'Quickshell\.Io' "$production_dir/SystemPopup.qml" \
    || fail 'SystemPopup.qml must delegate IO to its service'

  local migrated_view
  for migrated_view in Topbar.qml VolumePopup.qml BrightnessPopup.qml WifiPopup.qml BluetoothPopup.qml BatteryPopup.qml SystemPopup.qml MediaPopup.qml; do
    ! rg -n '(^|[[:space:]])Process[[:space:]]*\{' "$production_dir/$migrated_view" \
      || fail "$migrated_view still owns a Process block"
    ! rg -n 'Quickshell\.execDetached|execDetached\(' "$production_dir/$migrated_view" \
      || fail "$migrated_view still constructs detached domain commands"
  done
  # Documented presentation timers: clock tick in Topbar, InfoPopup open/close/warm/ready,
  # shell themeReloadTimer. Migrated domain views must not grow new poll timers.
  ! rg -n '(^|[[:space:]])Timer[[:space:]]*\{' \
    "$production_dir/VolumePopup.qml" \
    "$production_dir/BrightnessPopup.qml" \
    "$production_dir/WifiPopup.qml" \
    "$production_dir/BluetoothPopup.qml" \
    "$production_dir/BatteryPopup.qml" \
    "$production_dir/SystemPopup.qml" \
    "$production_dir/MediaPopup.qml" \
    || fail 'migrated popups still own presentation-adjacent Timer blocks'
}

assert_variant_topbar_bindings_are_root_qualified() {
  local shell="$repo_root/home/configs/quickshell/shell.qml"
  local service

  for service in audio brightness media cava power system niri network bluetooth; do
    [ "$(rg -c "Services\\.${service^}Service[[:space:]]*\\{" "$shell")" = 1 ] \
      || fail "expected one ${service^}Service instance"
    rg -q "readonly property Services\\.${service^}Service shared${service^}Service:[[:space:]]*${service}Service" "$shell" \
      || fail "ShellRoot must expose ${service}Service under an unshadowed shared property"
    rg -U -q "Topbar[[:space:]]*\\{[^}]*${service}Service:[[:space:]]*root\\.shared${service^}Service" "$shell" \
      || fail "Topbar variant must bind ${service}Service from the ShellRoot"
  done
}
