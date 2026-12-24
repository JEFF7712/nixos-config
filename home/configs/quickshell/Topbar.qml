import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import Quickshell.Widgets
import "services" as Services
import "TrayFilter.js" as TrayFilter

PanelWindow {
    id: topbarWindow

    required property Services.AudioService audioService
    required property Services.BrightnessService brightnessService
    required property Services.MediaService mediaService
    required property Services.CavaService cavaService
    required property Services.PowerService powerService
    required property Services.SystemService systemService
    required property Services.NiriService niriService
    required property Services.NetworkService networkService
    required property Services.BluetoothService bluetoothService
    required property QtObject hassService

    property color themeFg
    property color themeBg
    property color themeRawBg
    property color themeAccent
    property color themeSecond
    property color themeWarm
    property color themeFresh
    property color themeUrgent
    property color tooltipBg: themeRawBg

    property int barRadius: 15
    property int barHeight: 44
    property int barMargin: 10
    property int barMarginTop: barMargin
    property int exclusiveZoneOffset: 0
    property bool showWorkspaces: true
    property bool showClock: true
    property bool showClockDate: true
    property bool showWorkspaceNumbers: true
    property bool showActiveWindow: false
    property bool showMedia: true
    property bool showVolume: true
    property bool showBrightness: true
    property bool showNetwork: true
    property bool showBluetooth: true
    property bool showBattery: true
    property bool showNotifications: true
    property bool showSystem: true
    property bool showTray: true
    property bool showHass: true
    property string barFont: "JetBrainsMono Nerd Font"
    // Proportional NF icons draw past 1em; AlignHCenter parks them. Mono keeps ink in-cell.
    property string iconFont: "Symbols Nerd Font Mono"
    property bool flatMode: false
    property bool showBarDividers: true
    property string moduleAnimationStyle: "fade"
    property string motionStyle: "default"
    property bool showWorkspaceIndicator: true
    property bool iconOnlyHover: false
    // Floating bars: modules sit inside the bar's curve instead of poking past it.
    readonly property int pillInset: 3
    readonly property int pillRadius: Math.max(4, Math.min(barRadius, barHeight / 2) - pillInset)
    readonly property int endInset: Math.max(4, Math.min(barRadius, barHeight / 2) / 2)
    readonly property bool dryMotion: motionStyle === "dry"
    readonly property int hoverMs: dryMotion ? 150 : 240
    readonly property int valueMs: dryMotion ? 120 : 160
    readonly property int activeFillMs: dryMotion ? 150 : 320
    property color dividerColor: "#1affffff"
    property color barBorderColor: "#3dffffff"
    property color barInnerHighlight: "#0fffffff"
    property color pillBg: "#0affffff"
    property color pillBorder: "#14ffffff"
    // shell.qml defaults match the floating clean-style bar; stay hidden until
    // select-quickshell-theme has applied so Mod+B / cold start never flash it.
    property bool themeReady: false

    // Name of the popup open on this screen ("" when none); its module stays lit.
    property string openPopup: ""
    property int notificationCount: 0
    property bool focusActive: false
    readonly property bool cavaRequested: mediaPill.visible
    readonly property string activeTitle: topbarWindow.niriService.focusedTitle || topbarWindow.niriService.focusedAppId || "no active window"
    readonly property int activeWorkspaceIndex: {
        let monitorIndex = 0;
        for (let i = 0; i < topbarWindow.niriService.workspaces.count; i++) {
            const workspace = topbarWindow.niriService.workspaces.get(i);
            if (workspace.output !== topbarWindow.screen.name)
                continue;
            if (workspace.active)
                return monitorIndex;
            monitorIndex++;
        }
        return -1;
    }

    signal wifiClicked(real anchorCenterX)
    signal volumeClicked(real anchorCenterX)
    signal brightnessClicked(real anchorCenterX)
    signal bluetoothClicked(real anchorCenterX)
    signal batteryClicked(real anchorCenterX)
    signal clockClicked(real anchorCenterX)
    signal notificationsClicked(real anchorCenterX)
    signal systemClicked(real anchorCenterX)
    signal mediaClicked(real anchorCenterX)
    signal hassClicked(real anchorCenterX)
    signal focusToggleRequested
    // Predictive layershell prewarm before click (InfoPopup.prewarm).
    signal wifiHovered(real anchorCenterX)
    signal volumeHovered(real anchorCenterX)
    signal brightnessHovered(real anchorCenterX)
    signal bluetoothHovered(real anchorCenterX)
    signal batteryHovered(real anchorCenterX)
    signal clockHovered(real anchorCenterX)
    signal notificationsHovered(real anchorCenterX)
    signal systemHovered(real anchorCenterX)
    signal mediaHovered(real anchorCenterX)
    signal hassHovered(real anchorCenterX)

    signal hoverEnded

    function fgAlpha(a) {
        return Qt.rgba(topbarWindow.themeFg.r, topbarWindow.themeFg.g, topbarWindow.themeFg.b, a);
    }

    // Touchpads send many small deltas; only a full wheel notch counts as a step.
    function wheelSteps(area, delta) {
        if (area.wheelAcc * delta < 0)
            area.wheelAcc = 0;
        area.wheelAcc += delta;
        const steps = Math.trunc(area.wheelAcc / 120);
        area.wheelAcc -= steps * 120;
        return steps;
    }

    property Item tipItem: null
    property bool tipShown: false

    function showTip(item) {
        topbarWindow.tipItem = item;
        if (!topbarWindow.tipShown)
            tipTimer.restart();
    }

    function hideTip(item) {
        // The next module's enter lands before this one's exit; it already took over.
        if (topbarWindow.tipItem !== item)
            return;
        topbarWindow.hoverEnded();
        tipTimer.stop();
        topbarWindow.tipItem = null;
        topbarWindow.tipShown = false;
    }

    onOpenPopupChanged: {
        tipTimer.stop();
        topbarWindow.tipShown = false;
    }

    Timer {
        id: tipTimer
        interval: 450
        onTriggered: topbarWindow.tipShown = topbarWindow.tipItem !== null && topbarWindow.openPopup === ""
    }

    function pillCenterX(item) {
        if (!item || !item.visible)
            return -1;
        const p = item.mapToItem(barRoot, item.width / 2, 0);
        return topbarWindow.barMargin + p.x;
    }

    function popupCenterX(name) {
        const pill = {
            volume: volumePill,
            brightness: brightnessPill,
            wifi: networkPill,
            bluetooth: bluetoothPill,
            battery: batteryPill,
            calendar: clockArea,
            notifications: notifPill,
            system: systemPill,
            media: mediaPill,
            home: hassPill
        }[name];
        return pillCenterX(pill);
    }

    function trayIconSource(icon) {
        if (!icon)
            return "";
        const marker = "?path=";
        const idx = String(icon).indexOf(marker);
        if (idx < 0)
            return icon;
        const name = icon.substring(0, idx);
        const dir = icon.substring(idx + marker.length);
        const file = name.slice(name.lastIndexOf("/") + 1);
        return "file://" + dir + "/" + file;
    }

    function networkIcon() {
        if (topbarWindow.networkService.wiredConnected)
            return "󰈀";
        if (!topbarWindow.networkService.activeSsid)
            return "󰤮";
        const strength = topbarWindow.networkService.activeSignal;
        if (strength >= 75)
            return "󰤨";
        if (strength >= 50)
            return "󰤥";
        if (strength >= 25)
            return "󰤢";
        return "󰤟";
    }

    function volumeIcon() {
        const percent = topbarWindow.audioService.volumePercent;
        if (topbarWindow.audioService.muted || percent <= 0)
            return "󰖁";
        if (percent < 34)
            return "󰕿";
        if (percent < 67)
            return "󰖀";
        return "󰕾";
    }

    function brightnessIcon() {
        const percent = topbarWindow.brightnessService.averagePercent;
        if (!topbarWindow.brightnessService.available || percent <= 0)
            return "󰃞";
        if (percent < 34)
            return "󰃞";
        if (percent < 67)
            return "󰃟";
        return "󰃠";
    }

    readonly property bool batteryDischarging: powerService.available && powerService.state === "discharging"
    readonly property bool batteryLow: batteryDischarging && powerService.chargePercent <= 20
    readonly property bool batteryCritical: batteryDischarging && powerService.chargePercent <= 10

    function batteryIcon() {
        if (!topbarWindow.powerService.available)
            return "󰁹";
        const step = Math.max(0, Math.min(10, Math.round(topbarWindow.powerService.chargePercent / 10)));
        if (topbarWindow.powerService.state === "charging")
            return ["󰢟", "󰢜", "󰂆", "󰂇", "󰂈", "󰢝", "󰂉", "󰢞", "󰂊", "󰂋", "󰂅"][step];
        return ["󰂎", "󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"][step];
    }

    function bluetoothIcon() {
        if (!topbarWindow.bluetoothService.enabled)
            return "󰂲";
        return topbarWindow.bluetoothService.connectedCount > 0 ? "󰂱" : "󰂯";
    }

    function bluetoothTip() {
        if (!topbarWindow.bluetoothService.enabled)
            return "Bluetooth off";
        const names = [];
        const devices = topbarWindow.bluetoothService.devices;
        for (let i = 0; i < devices.count; i++) {
            if (devices.get(i).connected)
                names.push(devices.get(i).name);
        }
        if (names.length > 0)
            return names.join(", ");
        const count = topbarWindow.bluetoothService.connectedCount;
        return count > 0 ? count + " connected" : "Bluetooth on, nothing connected";
    }

    function networkTip() {
        if (topbarWindow.networkService.wiredConnected)
            return "Wired";
        if (topbarWindow.networkService.activeSsid)
            return topbarWindow.networkService.activeSsid + "  " + topbarWindow.networkService.activeSignal + "%";
        return topbarWindow.networkService.wifiEnabled ? "Not connected" : "Wi-Fi off";
    }

    function batteryTip() {
        const p = topbarWindow.powerService;
        if (!p.available)
            return "No battery";
        const parts = [p.chargePercent + "%", p.state];
        if (p.secondsRemaining > 0 && (p.state === "charging" || p.state === "discharging")) {
            const mins = Math.round(p.secondsRemaining / 60);
            const span = mins >= 60 ? Math.floor(mins / 60) + "h " + (mins % 60) + "m" : mins + "m";
            parts.push(span + (p.state === "charging" ? " to full" : " left"));
        }
        if (p.profile)
            parts.push(p.profile);
        return parts.join("  ");
    }

    function hassConnected() {
        return topbarWindow.hassService && topbarWindow.hassService.phase === "connected";
    }

    readonly property bool onHomeNetwork: {
        if (!topbarWindow.networkService)
            return false;

        const activeSsid = topbarWindow.networkService.activeSsid;
        const wiredConnected = topbarWindow.networkService.wiredConnected;

        if (topbarWindow.networkService.vpnConnected)
            return true;

        if (activeSsid === "JSR")
            return true;

        const wiredList = topbarWindow.networkService.wiredConnections;
        if (wiredConnected && wiredList) {
            for (let i = 0; i < wiredList.count; i++) {
                const conn = wiredList.get(i);
                if (conn && conn.active) {
                    const name = (conn.name || "").toLowerCase();
                    if (name.includes("opnsense"))
                        return true;
                }
            }
        }

        if (topbarWindow.hassService && topbarWindow.hassService.trustedNetwork) {
            const trusted = topbarWindow.hassService.trustedNetwork.split(",").map(s => s.trim().toLowerCase()).filter(s => s.length > 0);
            if (activeSsid && trusted.includes(activeSsid.toLowerCase()))
                return true;
            if (wiredConnected && wiredList) {
                for (let i = 0; i < wiredList.count; i++) {
                    const conn = wiredList.get(i);
                    if (conn && conn.active) {
                        const name = (conn.name || "").toLowerCase();
                        if (trusted.includes(name))
                            return true;
                    }
                }
            }
        }

        return false;
    }

    WlrLayershell.namespace: "quickshell-topbar"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    visible: topbarWindow.themeReady
    anchors {
        top: true
        left: true
        right: true
    }
    margins {
        top: topbarWindow.barMarginTop
        left: topbarWindow.barMargin
        right: topbarWindow.barMargin
    }
    implicitHeight: topbarWindow.barHeight
    // No zone until themed — avoids reserving floating-bar space then snapping to profile height.
    exclusiveZone: topbarWindow.themeReady ? topbarWindow.barHeight + (topbarWindow.barMarginTop > 0 ? topbarWindow.barMarginTop : 0) + topbarWindow.exclusiveZoneOffset : -1
    color: "transparent"

    Rectangle {
        id: barRoot
        anchors.fill: parent
        radius: topbarWindow.barRadius
        color: topbarWindow.themeBg
        border.width: topbarWindow.flatMode ? 0 : 1
        border.color: topbarWindow.barBorderColor

        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: parent.radius - 1
            color: topbarWindow.barInnerHighlight
        }

        Item {
            id: trayArea
            visible: topbarWindow.showTray && trayRepeater.count > 0
            anchors.left: workspacesArea.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: visible && !topbarWindow.flatMode ? (workspacesArea.visible ? 14 : 0) : 0
            width: visible ? trayRow.implicitWidth + (topbarWindow.flatMode ? 16 : 22) : 0
            height: visible ? (topbarWindow.flatMode ? topbarWindow.barHeight : 26) : 0
            clip: true

            Rectangle {
                anchors.fill: parent
                radius: topbarWindow.flatMode ? 0 : topbarWindow.pillRadius
                color: topbarWindow.pillBg
                border.width: topbarWindow.flatMode ? 0 : 1
                border.color: topbarWindow.pillBorder
            }

            Row {
                id: trayRow
                anchors.centerIn: parent
                spacing: topbarWindow.flatMode ? 8 : 6

                Repeater {
                    id: trayRepeater
                    model: ScriptModel {
                        values: TrayFilter.visibleItems(SystemTray.items.values)
                    }
                    delegate: TrayIcon {}
                }
            }

            Rectangle {
                visible: trayArea.visible && topbarWindow.flatMode && topbarWindow.showBarDividers
                width: 1
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                color: topbarWindow.dividerColor
            }
        }

        Item {
            id: workspacesArea
            visible: topbarWindow.showWorkspaces
            anchors.left: clockArea.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: topbarWindow.flatMode ? 0 : 6
            width: visible ? wsRow.implicitWidth : 0
            height: visible ? parent.height : 0

            Row {
                id: wsRow
                spacing: topbarWindow.flatMode || !topbarWindow.showWorkspaceNumbers ? 0 : 8
                anchors.verticalCenter: parent.verticalCenter

                Repeater {
                    model: topbarWindow.niriService.workspaces
                    delegate: WorkspacePill {
                        visible: model.output === topbarWindow.screen.name
                        wsId: model.id
                        occupied: model.occupied
                        active: model.active
                        urgent: model.urgent
                    }
                }
            }

            Rectangle {
                id: wsIndicator
                visible: topbarWindow.showWorkspaceNumbers && !topbarWindow.flatMode && topbarWindow.showWorkspaceIndicator
                width: 18
                height: 2
                radius: 1
                color: topbarWindow.themeAccent
                anchors.bottom: parent.bottom
                opacity: 0.9
                x: Math.max(0, topbarWindow.activeWorkspaceIndex) * 36 + 5
                Behavior on x {
                    SpringAnimation {
                        spring: 3.5
                        damping: 0.32
                        mass: 0.6
                    }
                }
            }
        }

        Row {
            id: rightGroup
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.rightMargin: topbarWindow.flatMode ? 4 : topbarWindow.endInset
            spacing: 0

            StatPill {
                id: privacyPill
                tip: topbarWindow.audioService.privacySummary || "In use"
                hint: "middle-click mutes the mic"
                alert: true
                visible: topbarWindow.audioService.micCaptureActive || topbarWindow.audioService.cameraCaptureActive || topbarWindow.audioService.screenCaptureActive
                icon: topbarWindow.audioService.screenCaptureActive ? "󰹑" : topbarWindow.audioService.cameraCaptureActive ? "󰄀" : (topbarWindow.audioService.sourceMuted ? "󰍭" : "󰍬")
                value: topbarWindow.audioService.privacySummary.indexOf("·") !== -1 ? topbarWindow.audioService.privacySummary : ""
                tint: topbarWindow.themeWarm
                onActivated: topbarWindow.volumeClicked(topbarWindow.pillCenterX(privacyPill))
                onHovered: topbarWindow.volumeHovered(topbarWindow.pillCenterX(privacyPill))
                onMiddleClicked: topbarWindow.audioService.toggleSourceMute()
            }
            StatPill {
                id: volumePill
                open: topbarWindow.openPopup === "volume"
                tip: (topbarWindow.audioService.activeOutputLabel || "Output") + (topbarWindow.audioService.muted ? "  muted" : "  " + topbarWindow.audioService.volumePercent + "%")
                hint: "scroll to adjust, middle-click to mute"
                dim: topbarWindow.audioService.muted
                visible: topbarWindow.showVolume
                icon: topbarWindow.volumeIcon()
                value: (!topbarWindow.audioService.available || topbarWindow.audioService.muted || topbarWindow.audioService.volumePercent === 100 || topbarWindow.audioService.volumePercent === 0) ? "" : topbarWindow.audioService.volumePercent + "%"
                tint: topbarWindow.themeAccent
                onActivated: topbarWindow.volumeClicked(topbarWindow.pillCenterX(volumePill))
                onHovered: topbarWindow.volumeHovered(topbarWindow.pillCenterX(volumePill))
                onMiddleClicked: topbarWindow.audioService.toggleMute()
                onRightClicked: topbarWindow.audioService.openMixer()
                onScrolled: delta => topbarWindow.audioService.adjustVolume(delta)
            }
            StatPill {
                id: brightnessPill
                open: topbarWindow.openPopup === "brightness"
                tip: "Brightness  " + topbarWindow.brightnessService.averagePercent + "%"
                hint: "scroll to adjust"
                visible: topbarWindow.showBrightness
                icon: topbarWindow.brightnessIcon()
                value: (!topbarWindow.brightnessService.available || topbarWindow.brightnessService.averagePercent === 100 || topbarWindow.brightnessService.averagePercent === 0) ? "" : topbarWindow.brightnessService.averagePercent + "%"
                tint: topbarWindow.themeAccent
                onActivated: topbarWindow.brightnessClicked(topbarWindow.pillCenterX(brightnessPill))
                onHovered: topbarWindow.brightnessHovered(topbarWindow.pillCenterX(brightnessPill))
                onScrolled: delta => topbarWindow.brightnessService.adjustAll(delta > 0 ? 1 : -1)
            }
            StatPill {
                id: vpnPill
                tip: "VPN  " + topbarWindow.networkService.vpnName
                hint: "right-click for settings"
                visible: topbarWindow.showNetwork && topbarWindow.networkService.vpnConnected
                icon: "󰦝"
                value: ""
                tint: topbarWindow.themeFresh
                onActivated: topbarWindow.wifiClicked(topbarWindow.pillCenterX(vpnPill))
                onHovered: topbarWindow.wifiHovered(topbarWindow.pillCenterX(vpnPill))
                onRightClicked: topbarWindow.networkService.openSettings()
            }
            StatPill {
                id: networkPill
                open: topbarWindow.openPopup === "wifi"
                tip: topbarWindow.networkTip()
                hint: "right-click for settings"
                dim: !topbarWindow.networkService.connected
                visible: topbarWindow.showNetwork
                icon: topbarWindow.networkIcon()
                value: ""
                tint: topbarWindow.themeAccent
                onActivated: topbarWindow.wifiClicked(topbarWindow.pillCenterX(networkPill))
                onHovered: topbarWindow.wifiHovered(topbarWindow.pillCenterX(networkPill))
                onRightClicked: topbarWindow.networkService.openSettings()
            }
            StatPill {
                id: bluetoothPill
                open: topbarWindow.openPopup === "bluetooth"
                tip: topbarWindow.bluetoothTip()
                hint: "right-click for the manager"
                visible: topbarWindow.showBluetooth
                icon: topbarWindow.bluetoothIcon()
                dim: !topbarWindow.bluetoothService.enabled
                value: ""
                tint: topbarWindow.themeAccent
                onActivated: topbarWindow.bluetoothClicked(topbarWindow.pillCenterX(bluetoothPill))
                onHovered: topbarWindow.bluetoothHovered(topbarWindow.pillCenterX(bluetoothPill))
                onRightClicked: topbarWindow.bluetoothService.openManager()
            }
            StatPill {
                id: caffeinePill
                tip: "Staying awake"
                hint: "click to allow sleep"
                alert: true
                visible: topbarWindow.showBattery && topbarWindow.powerService.idleInhibited
                icon: "󰅶"
                value: ""
                tint: topbarWindow.themeAccent
                onActivated: topbarWindow.powerService.toggleIdleInhibit()
                onRightClicked: topbarWindow.batteryClicked(topbarWindow.pillCenterX(caffeinePill))
            }
            StatPill {
                id: batteryPill
                open: topbarWindow.openPopup === "battery"
                tip: topbarWindow.batteryTip()
                hint: "scroll to change power profile"
                alert: topbarWindow.batteryLow
                dim: !topbarWindow.powerService.available
                visible: topbarWindow.showBattery
                icon: topbarWindow.batteryIcon()
                value: !topbarWindow.powerService.available || topbarWindow.powerService.chargePercent === 100 ? "" : topbarWindow.powerService.chargePercent + "%"
                tint: topbarWindow.batteryCritical ? topbarWindow.themeUrgent : topbarWindow.batteryLow ? topbarWindow.themeWarm : topbarWindow.themeAccent
                onActivated: topbarWindow.batteryClicked(topbarWindow.pillCenterX(batteryPill))
                onHovered: topbarWindow.batteryHovered(topbarWindow.pillCenterX(batteryPill))
                onRightClicked: topbarWindow.powerService.cycleProfile(1)
                onScrolled: delta => topbarWindow.powerService.cycleProfile(delta > 0 ? 1 : -1)
            }
            StatPill {
                id: notifPill
                open: topbarWindow.openPopup === "notifications"
                tip: topbarWindow.focusActive ? "Focus mode on" : topbarWindow.notificationCount + (topbarWindow.notificationCount === 1 ? " notification" : " notifications")
                hint: "right-click toggles focus mode"
                alert: topbarWindow.focusActive
                visible: topbarWindow.showNotifications && (topbarWindow.focusActive || topbarWindow.notificationCount > 0)
                icon: topbarWindow.focusActive ? "󰂛" : "󰂚"
                value: topbarWindow.notificationCount > 9 ? "9+" : (topbarWindow.notificationCount > 0 ? topbarWindow.notificationCount.toString() : "")
                tint: topbarWindow.focusActive ? topbarWindow.themeWarm : topbarWindow.themeAccent
                onActivated: topbarWindow.notificationsClicked(topbarWindow.pillCenterX(notifPill))
                onHovered: topbarWindow.notificationsHovered(topbarWindow.pillCenterX(notifPill))
                onMiddleClicked: topbarWindow.focusToggleRequested()
                onRightClicked: topbarWindow.focusToggleRequested()
            }
            StatPill {
                id: hassPill
                open: topbarWindow.openPopup === "home"
                tip: topbarWindow.hassConnected() ? "Home Assistant" : "Home Assistant, offline"
                hint: "right-click to refresh"
                dim: !topbarWindow.hassConnected()
                visible: topbarWindow.showHass && topbarWindow.onHomeNetwork
                icon: "󰋜"
                value: ""
                tint: topbarWindow.themeAccent
                onActivated: topbarWindow.hassClicked(topbarWindow.pillCenterX(hassPill))
                onHovered: topbarWindow.hassHovered(topbarWindow.pillCenterX(hassPill))
                onRightClicked: topbarWindow.hassService.refresh()
            }
            StatPill {
                id: systemPill
                open: topbarWindow.openPopup === "system"
                tip: "System"
                hint: "right-click to lock"
                visible: topbarWindow.showSystem
                icon: ""
                iconSource: Qt.resolvedUrl("nixos-snowflake.png")
                value: ""
                tint: topbarWindow.themeAccent
                tintIcon: true
                onActivated: topbarWindow.systemClicked(topbarWindow.pillCenterX(systemPill))
                onHovered: topbarWindow.systemHovered(topbarWindow.pillCenterX(systemPill))
                onRightClicked: topbarWindow.systemService.lock()
            }
        }

        Item {
            id: clockArea
            readonly property bool open: topbarWindow.openPopup === "calendar"
            property string tip: ""
            readonly property string hint: ""
            visible: topbarWindow.showClock
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: topbarWindow.flatMode ? 0 : topbarWindow.endInset
            width: visible ? clockColumn.implicitWidth + 16 : 0
            height: visible ? topbarWindow.barHeight : 0

            Rectangle {
                anchors.fill: parent
                anchors.topMargin: topbarWindow.flatMode ? 0 : topbarWindow.pillInset
                anchors.bottomMargin: topbarWindow.flatMode ? 0 : topbarWindow.pillInset
                radius: topbarWindow.flatMode ? 0 : topbarWindow.pillRadius
                color: clockMouse.pressed ? topbarWindow.fgAlpha(0.16) : clockArea.open ? topbarWindow.fgAlpha(0.12) : (clockMouse.containsMouse && !topbarWindow.iconOnlyHover) ? topbarWindow.fgAlpha(0.08) : topbarWindow.pillBg
                border.width: topbarWindow.flatMode ? 0 : 1
                border.color: topbarWindow.iconOnlyHover ? topbarWindow.pillBorder : (clockMouse.containsMouse ? Qt.rgba(topbarWindow.themeAccent.r, topbarWindow.themeAccent.g, topbarWindow.themeAccent.b, 0.55) : topbarWindow.pillBorder)

                Behavior on color {
                    ColorAnimation {
                        duration: topbarWindow.hoverMs
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on border.color {
                    ColorAnimation {
                        duration: topbarWindow.hoverMs
                        easing.type: Easing.OutCubic
                    }
                }
            }

            ColumnLayout {
                id: clockColumn
                anchors.centerIn: parent
                spacing: -3

                Text {
                    id: clockTime
                    Layout.alignment: Qt.AlignHCenter
                    text: Qt.formatTime(new Date(), "h:mm AP")
                    color: clockMouse.containsMouse || clockArea.open ? topbarWindow.themeAccent : topbarWindow.fgAlpha(0.92)
                    Behavior on color {
                        ColorAnimation {
                            duration: topbarWindow.hoverMs
                            easing.type: Easing.OutCubic
                        }
                    }
                    font {
                        family: topbarWindow.barFont
                        pixelSize: 12
                        weight: Font.Medium
                        letterSpacing: 0.4
                    }
                    Timer {
                        interval: 10000
                        running: true
                        repeat: true
                        triggeredOnStart: true
                        onTriggered: {
                            clockTime.text = Qt.formatTime(new Date(), "h:mm AP");
                            clockDate.text = Qt.formatDate(new Date(), "ddd d MMM").toUpperCase();
                            clockArea.tip = Qt.formatDate(new Date(), "dddd, d MMMM");
                        }
                    }
                }

                Text {
                    id: clockDate
                    Layout.alignment: Qt.AlignHCenter
                    text: Qt.formatDate(new Date(), "ddd d MMM").toUpperCase()
                    color: topbarWindow.themeSecond
                    opacity: 0.6
                    font {
                        family: topbarWindow.barFont
                        pixelSize: 8
                        letterSpacing: 0.8
                        weight: Font.Medium
                    }
                    visible: topbarWindow.showClockDate
                }
            }

            MouseArea {
                id: clockMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: topbarWindow.clockClicked(topbarWindow.pillCenterX(clockArea))
                onContainsMouseChanged: {
                    if (containsMouse) {
                        topbarWindow.clockHovered(topbarWindow.pillCenterX(clockArea));
                        topbarWindow.showTip(clockArea);
                    } else {
                        topbarWindow.hideTip(clockArea);
                    }
                }
            }
        }

        Item {
            id: mediaPill
            visible: topbarWindow.showMedia && topbarWindow.mediaService.available && topbarWindow.mediaService.status !== "Stopped"
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter

            readonly property bool open: topbarWindow.openPopup === "media"
            readonly property string tip: topbarWindow.mediaService.title + (topbarWindow.mediaService.artist ? "  " + topbarWindow.mediaService.artist : "")
            readonly property string hint: "middle-click plays or pauses, scroll skips"
            readonly property bool flat: topbarWindow.flatMode
            readonly property bool playing: topbarWindow.mediaService.playing
            readonly property color tint: playing ? topbarWindow.themeAccent : topbarWindow.fgAlpha(0.55)

            width: mediaContent.implicitWidth + 20
            height: topbarWindow.barHeight
            clip: true

            Behavior on width {
                NumberAnimation {
                    duration: 180
                    easing.type: Easing.OutCubic
                }
            }

            Rectangle {
                anchors.fill: parent
                anchors.topMargin: mediaPill.flat ? 0 : topbarWindow.pillInset
                anchors.bottomMargin: mediaPill.flat ? 0 : topbarWindow.pillInset
                radius: mediaPill.flat ? 0 : topbarWindow.pillRadius
                color: mediaMouse.pressed ? topbarWindow.fgAlpha(0.16) : mediaPill.open ? topbarWindow.fgAlpha(0.12) : (mediaMouse.containsMouse && !topbarWindow.iconOnlyHover) ? topbarWindow.fgAlpha(0.08) : topbarWindow.pillBg
                Behavior on color {
                    ColorAnimation {
                        duration: topbarWindow.hoverMs
                        easing.type: Easing.OutCubic
                    }
                }

                border.width: mediaPill.flat ? 0 : 1
                border.color: topbarWindow.iconOnlyHover ? topbarWindow.pillBorder : (mediaMouse.containsMouse ? Qt.rgba(mediaPill.tint.r, mediaPill.tint.g, mediaPill.tint.b, 0.55) : topbarWindow.pillBorder)
                Behavior on border.color {
                    ColorAnimation {
                        duration: topbarWindow.hoverMs
                        easing.type: Easing.OutCubic
                    }
                }

                scale: mediaPill.flat ? 1.0 : (mediaMouse.pressed ? (topbarWindow.dryMotion ? 0.98 : 0.94) : 1.0)
                Behavior on scale {
                    enabled: !mediaPill.flat && !topbarWindow.dryMotion
                    SpringAnimation {
                        spring: 3
                        damping: 0.55
                        mass: 0.8
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: mediaPill.tint
                    opacity: !topbarWindow.iconOnlyHover && mediaMouse.containsMouse ? 0.18 : 0.0
                    Behavior on opacity {
                        NumberAnimation {
                            duration: topbarWindow.hoverMs
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                RowLayout {
                    id: mediaContent
                    anchors.centerIn: parent
                    spacing: 8

                    Text {
                        text: mediaPill.playing ? "󰏤" : "󰐊"
                        color: topbarWindow.iconOnlyHover ? (mediaMouse.containsMouse ? topbarWindow.themeAccent : topbarWindow.fgAlpha(0.5)) : (mediaMouse.containsMouse ? mediaPill.tint : topbarWindow.fgAlpha(0.75))
                        font {
                            family: topbarWindow.iconFont
                            pixelSize: 12
                        }
                        Behavior on color {
                            ColorAnimation {
                                duration: topbarWindow.hoverMs
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    Text {
                        text: topbarWindow.mediaService.title.length > 26 ? topbarWindow.mediaService.title.substring(0, 25) + "…" : topbarWindow.mediaService.title
                        color: topbarWindow.themeFg
                        opacity: 0.85
                        font {
                            family: topbarWindow.barFont
                            pixelSize: 11
                            weight: Font.Medium
                        }
                    }

                    Row {
                        id: cavaRow
                        Layout.preferredWidth: implicitWidth
                        Layout.preferredHeight: 14
                        Layout.alignment: Qt.AlignVCenter
                        height: 14
                        spacing: 2
                        visible: mediaPill.playing && topbarWindow.cavaService.values.length > 0

                        Repeater {
                            model: topbarWindow.cavaService.values
                            delegate: Rectangle {
                                width: 2
                                radius: 1
                                anchors.bottom: parent.bottom
                                height: Math.max(2, Math.min(14, (modelData / 100) * 14))
                                color: mediaPill.tint
                                Behavior on height {
                                    NumberAnimation {
                                        duration: 80
                                        easing.type: Easing.OutCubic
                                    }
                                }
                            }
                        }
                    }
                }
            }

            MouseArea {
                id: mediaMouse
                property int wheelAcc: 0
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                onClicked: mouse => {
                    if (mouse.button === Qt.MiddleButton)
                        topbarWindow.mediaService.togglePlaying();
                    else
                        topbarWindow.mediaClicked(topbarWindow.pillCenterX(mediaPill));
                }
                onContainsMouseChanged: {
                    if (containsMouse) {
                        topbarWindow.mediaHovered(topbarWindow.pillCenterX(mediaPill));
                        topbarWindow.showTip(mediaPill);
                    } else {
                        topbarWindow.hideTip(mediaPill);
                    }
                }
                onWheel: event => {
                    const steps = topbarWindow.wheelSteps(mediaMouse, event.angleDelta.y);
                    if (steps > 0)
                        topbarWindow.mediaService.next();
                    else if (steps < 0)
                        topbarWindow.mediaService.previous();
                    event.accepted = true;
                }
            }
        }

        RowLayout {
            visible: topbarWindow.showActiveWindow
            anchors.left: trayArea.right
            anchors.right: rightGroup.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 9

            Rectangle {
                width: 6
                height: 6
                radius: 3
                color: topbarWindow.themeFresh
                opacity: topbarWindow.activeTitle !== "no active window" ? 1.0 : 0.2
                SequentialAnimation on opacity {
                    running: topbarWindow.activeTitle !== "no active window"
                    loops: Animation.Infinite
                    NumberAnimation {
                        to: 0.45
                        duration: 1400
                        easing.type: Easing.InOutSine
                    }
                    NumberAnimation {
                        to: 1.0
                        duration: 1400
                        easing.type: Easing.InOutSine
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                text: topbarWindow.activeTitle
                color: topbarWindow.activeTitle === "no active window" ? topbarWindow.fgAlpha(0.4) : topbarWindow.themeFg
                elide: Text.ElideRight
                font {
                    family: topbarWindow.barFont
                    pixelSize: 12
                    weight: Font.Medium
                    letterSpacing: 0.3
                }
                Behavior on color {
                    ColorAnimation {
                        duration: 240
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }
    }

    PopupWindow {
        id: tipWindow
        readonly property string tip: topbarWindow.tipItem ? topbarWindow.tipItem.tip : ""
        readonly property string hint: topbarWindow.tipItem ? topbarWindow.tipItem.hint : ""
        visible: topbarWindow.tipShown && tip !== ""
        anchor.window: topbarWindow
        anchor.rect.x: topbarWindow.tipItem ? topbarWindow.pillCenterX(topbarWindow.tipItem) - topbarWindow.barMargin : 0
        anchor.rect.y: topbarWindow.barHeight + 6
        anchor.edges: Edges.Top
        anchor.gravity: Edges.Bottom
        anchor.adjustment: PopupAdjustment.SlideX
        implicitWidth: tipColumn.implicitWidth + 20
        implicitHeight: tipColumn.implicitHeight + 12
        color: "transparent"
        // Never take the pointer, or the module below would lose its hover.
        mask: Region {}

        Rectangle {
            anchors.fill: parent
            radius: topbarWindow.flatMode ? 0 : 8
            color: topbarWindow.tooltipBg
            border.width: 1
            border.color: topbarWindow.fgAlpha(0.14)

            Column {
                id: tipColumn
                anchors.centerIn: parent
                spacing: 2

                Text {
                    text: tipWindow.tip
                    color: topbarWindow.themeFg
                    font {
                        family: topbarWindow.barFont
                        pixelSize: 11
                        weight: Font.Medium
                    }
                }

                Text {
                    visible: tipWindow.hint !== ""
                    text: tipWindow.hint
                    color: topbarWindow.fgAlpha(0.62)
                    font {
                        family: topbarWindow.barFont
                        pixelSize: 10
                    }
                }
            }
        }
    }

    component TrayIcon: Item {
        id: trayRoot
        required property var modelData

        width: 16
        height: 16

        readonly property var trayItem: trayRoot.modelData
        readonly property string tip: trayRoot.trayItem ? (trayRoot.trayItem.tooltipTitle || trayRoot.trayItem.title || trayRoot.trayItem.id || "") : ""
        readonly property string hint: ""
        readonly property bool hovered: trayMouse.containsMouse
        readonly property bool pressed: trayMouse.pressed

        function toggleMenu() {
            const item = trayRoot.trayItem;
            if (!item || !item.hasMenu)
                return;
            if (trayMenu.visible)
                trayMenu.close();
            else
                trayMenu.open();
        }

        IconImage {
            id: trayGlyph
            anchors.fill: parent
            source: topbarWindow.trayIconSource(trayRoot.trayItem ? trayRoot.trayItem.icon : "")
            implicitSize: 16
            mipmap: true
            opacity: trayRoot.hovered ? 1.0 : (topbarWindow.iconOnlyHover ? 0.55 : 0.82)
            scale: {
                if (topbarWindow.dryMotion)
                    return 1.0;
                if (trayRoot.pressed)
                    return 0.9;
                if (trayRoot.hovered)
                    return 1.08;
                return 1.0;
            }
            Behavior on opacity {
                NumberAnimation {
                    duration: topbarWindow.hoverMs
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on scale {
                enabled: !topbarWindow.dryMotion
                SpringAnimation {
                    spring: 4
                    damping: 0.5
                    mass: 0.7
                }
            }
        }

        QsMenuAnchor {
            id: trayMenu
            menu: trayRoot.trayItem && trayRoot.trayItem.hasMenu ? trayRoot.trayItem.menu : null
            anchor.window: topbarWindow
            anchor.item: trayRoot
            anchor.edges: Edges.Bottom | Edges.Left
            anchor.gravity: Edges.Bottom | Edges.Left
        }

        MouseArea {
            id: trayMouse
            anchors.fill: parent
            anchors.margins: -3
            hoverEnabled: true
            onContainsMouseChanged: containsMouse ? topbarWindow.showTip(trayRoot) : topbarWindow.hideTip(trayRoot)
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            onClicked: mouse => {
                const item = trayRoot.trayItem;
                if (!item)
                    return;
                if (mouse.button === Qt.MiddleButton) {
                    item.secondaryActivate();
                    return;
                }
                if (mouse.button === Qt.RightButton) {
                    if (item.hasMenu)
                        trayRoot.toggleMenu();
                    else
                        item.secondaryActivate();
                    return;
                }
                if (item.onlyMenu)
                    trayRoot.toggleMenu();
                else
                    item.activate();
            }
            onWheel: event => {
                if (trayRoot.trayItem)
                    trayRoot.trayItem.scroll(event.angleDelta.y, false);
                event.accepted = true;
            }
        }
    }

    component WorkspacePill: Item {
        id: wsRoot
        property int wsId: 1
        property bool occupied: false
        property bool active: false
        property bool urgent: false
        readonly property bool isActive: wsRoot.active
        readonly property bool isOccupied: wsRoot.occupied
        readonly property bool noNumbers: !topbarWindow.showWorkspaceNumbers
        readonly property bool flat: topbarWindow.flatMode

        width: noNumbers ? (isActive ? 32 : 18) : 28
        height: topbarWindow.barHeight

        Behavior on width {
            NumberAnimation {
                duration: 240
                easing.type: Easing.OutCubic
            }
        }

        Rectangle {
            id: wsBase
            anchors.centerIn: parent
            width: wsRoot.noNumbers ? parent.width - 8 : parent.width
            height: wsRoot.noNumbers ? 10 : wsRoot.flat ? parent.height : 24
            radius: wsRoot.flat ? 0 : (wsRoot.noNumbers ? 5 : 9)

            color: (wsRoot.flat && topbarWindow.showWorkspaceNumbers) ? "transparent" : wsRoot.noNumbers ? (wsRoot.urgent && !wsRoot.isActive ? topbarWindow.themeUrgent : Qt.rgba(topbarWindow.themeAccent.r, topbarWindow.themeAccent.g, topbarWindow.themeAccent.b, wsRoot.isActive ? 1.0 : wsMouse.containsMouse ? 0.7 : wsRoot.isOccupied ? 0.55 : 0.25)) : (wsMouse.pressed ? topbarWindow.fgAlpha(0.12) : wsMouse.containsMouse ? topbarWindow.fgAlpha(0.08) : wsRoot.urgent && !wsRoot.isActive ? Qt.rgba(topbarWindow.themeUrgent.r, topbarWindow.themeUrgent.g, topbarWindow.themeUrgent.b, 0.18) : topbarWindow.fgAlpha(wsRoot.isOccupied ? 0.05 : 0.025))
            Behavior on color {
                ColorAnimation {
                    duration: topbarWindow.hoverMs
                    easing.type: Easing.OutCubic
                }
            }

            border.width: (wsRoot.noNumbers || wsRoot.flat) ? 0 : 1
            border.color: wsRoot.isActive ? "transparent" : wsRoot.urgent ? Qt.rgba(topbarWindow.themeUrgent.r, topbarWindow.themeUrgent.g, topbarWindow.themeUrgent.b, 0.75) : wsMouse.containsMouse ? Qt.rgba(topbarWindow.themeAccent.r, topbarWindow.themeAccent.g, topbarWindow.themeAccent.b, 0.55) : topbarWindow.fgAlpha(wsRoot.isOccupied ? 0.16 : 0.06)
            Behavior on border.color {
                ColorAnimation {
                    duration: topbarWindow.dryMotion ? 150 : 320
                    easing.type: Easing.OutCubic
                }
            }

            scale: wsRoot.flat ? 1.0 : (wsMouse.pressed ? (topbarWindow.dryMotion ? 0.98 : 0.94) : (topbarWindow.dryMotion ? 1.0 : (wsMouse.containsMouse ? 1.06 : 1.0)))
            Behavior on scale {
                enabled: !wsRoot.flat && !topbarWindow.dryMotion
                SpringAnimation {
                    spring: 3
                    damping: 0.55
                    mass: 0.8
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: topbarWindow.themeAccent
                opacity: wsRoot.isActive && (!wsRoot.noNumbers || wsRoot.flat) ? 1.0 : 0.0
                Behavior on opacity {
                    NumberAnimation {
                        duration: topbarWindow.activeFillMs
                        easing.type: topbarWindow.dryMotion ? Easing.OutCubic : Easing.OutQuart
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                text: wsRoot.wsId
                visible: topbarWindow.showWorkspaceNumbers
                color: wsRoot.isActive ? topbarWindow.themeRawBg : wsRoot.urgent ? topbarWindow.themeUrgent : wsRoot.isOccupied ? topbarWindow.themeFg : topbarWindow.fgAlpha(0.45)
                font {
                    family: topbarWindow.barFont
                    pixelSize: 12
                    weight: wsRoot.isActive ? Font.Bold : Font.Medium
                }
                scale: {
                    if (topbarWindow.dryMotion)
                        return 1.0;
                    if (wsMouse.pressed)
                        return 0.9;
                    if (wsMouse.containsMouse)
                        return 1.08;
                    return 1.0;
                }
                Behavior on scale {
                    enabled: !topbarWindow.dryMotion
                    SpringAnimation {
                        spring: 4
                        damping: 0.5
                        mass: 0.7
                    }
                }
                Behavior on color {
                    ColorAnimation {
                        duration: topbarWindow.hoverMs
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }

        Rectangle {
            visible: wsRoot.flat && topbarWindow.showBarDividers
            width: 1
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            color: topbarWindow.dividerColor
        }

        MouseArea {
            id: wsMouse
            property int wheelAcc: 0
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: topbarWindow.niriService.focusWorkspace(topbarWindow.screen.name, wsRoot.wsId)
            onWheel: event => {
                const steps = topbarWindow.wheelSteps(wsMouse, event.angleDelta.y);
                if (steps !== 0)
                    topbarWindow.niriService.focusAdjacent(topbarWindow.screen.name, steps > 0 ? -1 : 1);
                event.accepted = true;
            }
        }
    }

    component StatPill: Item {
        id: statRoot
        property string icon
        property url iconSource
        property string value
        property color tint
        property bool tintIcon: false
        property bool alert: false
        property bool dim: false
        property bool open: false
        property string tip: ""
        property string hint: ""
        signal activated
        signal hovered
        signal middleClicked
        signal rightClicked
        signal scrolled(int delta)

        readonly property bool flat: topbarWindow.flatMode
        readonly property bool hasValue: statRoot.value !== ""
        readonly property bool slideValue: topbarWindow.moduleAnimationStyle === "slide"
        readonly property bool lit: statMouse.containsMouse || statRoot.open
        readonly property bool hasIconImage: statRoot.iconSource.toString() !== ""

        width: statContent.implicitWidth + (hasValue ? 16 : 14)
        height: topbarWindow.barHeight
        clip: true

        Behavior on width {
            NumberAnimation {
                duration: 180
                easing.type: Easing.OutCubic
            }
        }

        Rectangle {
            anchors.fill: parent
            anchors.topMargin: statRoot.flat ? 0 : topbarWindow.pillInset
            anchors.bottomMargin: statRoot.flat ? 0 : topbarWindow.pillInset
            radius: statRoot.flat ? 0 : topbarWindow.pillRadius
            color: statMouse.pressed ? topbarWindow.fgAlpha(0.16) : statRoot.open ? topbarWindow.fgAlpha(0.12) : (statMouse.containsMouse && !topbarWindow.iconOnlyHover) ? topbarWindow.fgAlpha(0.08) : topbarWindow.pillBg
            Behavior on color {
                ColorAnimation {
                    duration: topbarWindow.hoverMs
                    easing.type: Easing.OutCubic
                }
            }

            border.width: statRoot.flat ? 0 : 1
            border.color: topbarWindow.iconOnlyHover ? topbarWindow.pillBorder : (statMouse.containsMouse ? Qt.rgba(statRoot.tint.r, statRoot.tint.g, statRoot.tint.b, 0.55) : topbarWindow.pillBorder)
            Behavior on border.color {
                ColorAnimation {
                    duration: topbarWindow.hoverMs
                    easing.type: Easing.OutCubic
                }
            }

            scale: statRoot.flat ? 1.0 : (statMouse.pressed ? (topbarWindow.dryMotion ? 0.98 : 0.94) : 1.0)
            Behavior on scale {
                enabled: !statRoot.flat && !topbarWindow.dryMotion
                SpringAnimation {
                    spring: 3
                    damping: 0.55
                    mass: 0.8
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: statRoot.tint
                opacity: !topbarWindow.iconOnlyHover && statRoot.lit ? 0.12 : 0.0
                Behavior on opacity {
                    NumberAnimation {
                        duration: topbarWindow.hoverMs
                        easing.type: Easing.OutCubic
                    }
                }
            }

            RowLayout {
                id: statContent
                anchors.centerIn: parent
                spacing: statRoot.hasValue ? 4 : 0

                Item {
                    id: statIconBox
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 16
                    Layout.alignment: Qt.AlignVCenter
                    readonly property color iconColor: statRoot.lit || statRoot.tintIcon || statRoot.alert ? statRoot.tint : topbarWindow.fgAlpha(statRoot.dim ? 0.42 : 0.82)
                    readonly property real glyphScale: {
                        if (topbarWindow.dryMotion)
                            return 1.0;
                        if (statMouse.pressed)
                            return 0.9;
                        if (statMouse.containsMouse)
                            return 1.08;
                        return 1.0;
                    }

                    // Scale the glyph, not the layout item — a spring on a
                    // RowLayout child retriggers layout and the scale pumps to infinity.
                    Item {
                        anchors.fill: parent
                        scale: statIconBox.glyphScale
                        transformOrigin: Item.Center
                        Behavior on scale {
                            enabled: !topbarWindow.dryMotion
                            SpringAnimation {
                                spring: 4
                                damping: 0.5
                                mass: 0.7
                            }
                        }

                        Text {
                            id: statIcon
                            visible: !statRoot.hasIconImage
                            anchors.fill: parent
                            text: statRoot.icon
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            color: statIconBox.iconColor
                            font {
                                family: topbarWindow.iconFont
                                pixelSize: 13
                            }
                            Behavior on color {
                                ColorAnimation {
                                    duration: topbarWindow.hoverMs
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }

                        Image {
                            id: statIconImage
                            visible: false
                            anchors.centerIn: parent
                            width: 14
                            height: 14
                            source: statRoot.iconSource
                            fillMode: Image.PreserveAspectFit
                            sourceSize.width: 64
                            sourceSize.height: 64
                            smooth: true
                            asynchronous: false
                        }

                        MultiEffect {
                            visible: statRoot.hasIconImage
                            anchors.fill: statIconImage
                            source: statIconImage
                            autoPaddingEnabled: false
                            colorization: 1
                            colorizationColor: statIconBox.iconColor
                            Behavior on colorizationColor {
                                ColorAnimation {
                                    duration: topbarWindow.hoverMs
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }
                    }
                }

                Item {
                    implicitWidth: statRoot.hasValue ? valueText.implicitWidth : 0
                    implicitHeight: valueText.implicitHeight
                    Layout.preferredWidth: implicitWidth
                    Layout.preferredHeight: implicitHeight
                    visible: statRoot.slideValue || statRoot.hasValue
                    clip: statRoot.slideValue

                    Behavior on Layout.preferredWidth {
                        enabled: statRoot.slideValue
                        NumberAnimation {
                            duration: 180
                            easing.type: Easing.OutCubic
                        }
                    }

                    Text {
                        id: valueText
                        text: statRoot.value
                        x: statRoot.slideValue && !statRoot.hasValue ? -implicitWidth : 0
                        color: statRoot.alert ? statRoot.tint : topbarWindow.themeFg
                        opacity: statRoot.slideValue ? 0.92 : (statRoot.hasValue ? 0.92 : 0.0)
                        font {
                            family: topbarWindow.barFont
                            pixelSize: 11
                            weight: Font.Medium
                        }

                        Behavior on x {
                            enabled: statRoot.slideValue
                            NumberAnimation {
                                duration: 180
                                easing.type: Easing.OutCubic
                            }
                        }
                        Behavior on opacity {
                            enabled: !statRoot.slideValue
                            NumberAnimation {
                                duration: topbarWindow.valueMs
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }
            }
        }

        MouseArea {
            id: statMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            onClicked: mouse => {
                if (mouse.button === Qt.MiddleButton)
                    statRoot.middleClicked();
                else if (mouse.button === Qt.RightButton)
                    statRoot.rightClicked();
                else
                    statRoot.activated();
            }
            property int wheelAcc: 0
            onContainsMouseChanged: {
                if (containsMouse) {
                    statRoot.hovered();
                    topbarWindow.showTip(statRoot);
                } else {
                    topbarWindow.hideTip(statRoot);
                }
            }
            onWheel: event => {
                const steps = topbarWindow.wheelSteps(statMouse, event.angleDelta.y);
                for (let i = 0; i < Math.abs(steps); i++)
                    statRoot.scrolled(steps > 0 ? 1 : -1);
                event.accepted = true;
            }
        }

        Rectangle {
            visible: statRoot.flat && topbarWindow.showBarDividers
            width: 1
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            color: topbarWindow.dividerColor
        }
    }
}
