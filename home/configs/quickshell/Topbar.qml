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
    signal wifiHovered
    signal volumeHovered
    signal brightnessHovered
    signal bluetoothHovered
    signal batteryHovered
    signal clockHovered
    signal notificationsHovered
    signal systemHovered
    signal mediaHovered
    signal hassHovered

    function pillCenterX(item) {
        if (!item || !item.visible)
            return -1;
        const p = item.mapToItem(barRoot, item.width / 2, 0);
        return topbarWindow.barMargin + p.x;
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
        if (topbarWindow.networkService.activeSsid)
            return "󰖩";
        return "󰖪";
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

    function batteryIcon() {
        const percent = topbarWindow.powerService.chargePercent;
        if (!topbarWindow.powerService.available)
            return "󰁹";
        if (topbarWindow.powerService.state === "charging")
            return "󰂄";
        if (percent > 90)
            return "󰁹";
        if (percent > 70)
            return "󰂀";
        if (percent > 40)
            return "󰁾";
        if (percent > 10)
            return "󰁼";
        return "󰂎";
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
        border.width: 1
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
                radius: topbarWindow.flatMode ? 0 : 10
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
            anchors.leftMargin: topbarWindow.flatMode ? 0 : 14
            width: visible ? wsRow.implicitWidth : 0
            height: visible ? (topbarWindow.flatMode ? parent.height : wsRow.implicitHeight) : 0

            Row {
                id: wsRow
                spacing: topbarWindow.flatMode ? 0 : (topbarWindow.showWorkspaceNumbers ? 8 : 6)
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
            anchors.rightMargin: topbarWindow.flatMode ? 0 : 12
            spacing: topbarWindow.flatMode ? 0 : 6

            StatPill {
                id: privacyPill
                visible: topbarWindow.audioService.micCaptureActive || topbarWindow.audioService.cameraCaptureActive || topbarWindow.audioService.screenCaptureActive
                icon: topbarWindow.audioService.screenCaptureActive ? "󰹑" : topbarWindow.audioService.cameraCaptureActive ? "󰄀" : (topbarWindow.audioService.sourceMuted ? "󰍭" : "󰍬")
                value: topbarWindow.audioService.privacySummary.indexOf("·") !== -1 ? topbarWindow.audioService.privacySummary : ""
                tint: topbarWindow.themeWarm
                onActivated: topbarWindow.volumeClicked(topbarWindow.pillCenterX(privacyPill))
                onHovered: topbarWindow.volumeHovered()
                onMiddleClicked: topbarWindow.audioService.toggleSourceMute()
            }
            StatPill {
                id: volumePill
                visible: topbarWindow.showVolume
                icon: topbarWindow.volumeIcon()
                value: (!topbarWindow.audioService.available || topbarWindow.audioService.muted || topbarWindow.audioService.volumePercent === 100 || topbarWindow.audioService.volumePercent === 0) ? "" : topbarWindow.audioService.volumePercent + "%"
                tint: topbarWindow.audioService.muted ? Qt.rgba(topbarWindow.themeFg.r, topbarWindow.themeFg.g, topbarWindow.themeFg.b, 0.4) : topbarWindow.themeAccent
                onActivated: topbarWindow.volumeClicked(topbarWindow.pillCenterX(volumePill))
                onHovered: topbarWindow.volumeHovered()
                onMiddleClicked: topbarWindow.audioService.toggleMute()
                onRightClicked: topbarWindow.audioService.openMixer()
                onScrolled: delta => topbarWindow.audioService.adjustVolume(delta)
            }
            StatPill {
                id: brightnessPill
                visible: topbarWindow.showBrightness
                icon: topbarWindow.brightnessIcon()
                value: (!topbarWindow.brightnessService.available || topbarWindow.brightnessService.averagePercent === 100 || topbarWindow.brightnessService.averagePercent === 0) ? "" : topbarWindow.brightnessService.averagePercent + "%"
                tint: topbarWindow.themeAccent
                onActivated: topbarWindow.brightnessClicked(topbarWindow.pillCenterX(brightnessPill))
                onHovered: topbarWindow.brightnessHovered()
                onScrolled: delta => topbarWindow.brightnessService.adjustAll(delta > 0 ? 1 : -1)
            }
            StatPill {
                id: vpnPill
                visible: topbarWindow.showNetwork && topbarWindow.networkService.vpnConnected
                icon: "󰦝"
                value: ""
                tint: topbarWindow.themeFresh
                onActivated: topbarWindow.wifiClicked(topbarWindow.pillCenterX(vpnPill))
                onHovered: topbarWindow.wifiHovered()
                onRightClicked: topbarWindow.networkService.openSettings()
            }
            StatPill {
                id: networkPill
                visible: topbarWindow.showNetwork
                icon: topbarWindow.networkIcon()
                value: ""
                tint: topbarWindow.themeSecond
                onActivated: topbarWindow.wifiClicked(topbarWindow.pillCenterX(networkPill))
                onHovered: topbarWindow.wifiHovered()
                onRightClicked: topbarWindow.networkService.openSettings()
            }
            StatPill {
                id: bluetoothPill
                visible: topbarWindow.showBluetooth
                icon: "󰂯"
                value: ""
                tint: topbarWindow.themeSecond
                onActivated: topbarWindow.bluetoothClicked(topbarWindow.pillCenterX(bluetoothPill))
                onHovered: topbarWindow.bluetoothHovered()
                onRightClicked: topbarWindow.bluetoothService.openManager()
            }
            StatPill {
                id: caffeinePill
                visible: topbarWindow.showBattery && topbarWindow.powerService.idleInhibited
                icon: "󰅶"
                value: ""
                tint: topbarWindow.themeAccent
                onActivated: topbarWindow.powerService.toggleIdleInhibit()
                onRightClicked: topbarWindow.batteryClicked(topbarWindow.pillCenterX(caffeinePill))
            }
            StatPill {
                id: batteryPill
                visible: topbarWindow.showBattery
                icon: topbarWindow.batteryIcon()
                value: !topbarWindow.powerService.available || topbarWindow.powerService.chargePercent === 100 ? "" : topbarWindow.powerService.chargePercent + "%"
                tint: topbarWindow.themeAccent
                onActivated: topbarWindow.batteryClicked(topbarWindow.pillCenterX(batteryPill))
                onHovered: topbarWindow.batteryHovered()
                onRightClicked: topbarWindow.powerService.cycleProfile(1)
                onScrolled: delta => topbarWindow.powerService.cycleProfile(delta > 0 ? 1 : -1)
            }
            StatPill {
                id: notifPill
                visible: topbarWindow.showNotifications && (topbarWindow.focusActive || topbarWindow.notificationCount > 0)
                icon: topbarWindow.focusActive ? "󰂛" : "󰂚"
                value: topbarWindow.notificationCount > 9 ? "9+" : (topbarWindow.notificationCount > 0 ? topbarWindow.notificationCount.toString() : "")
                tint: topbarWindow.focusActive ? topbarWindow.themeWarm : (topbarWindow.notificationCount > 0 ? topbarWindow.themeAccent : topbarWindow.themeSecond)
                onActivated: topbarWindow.notificationsClicked(topbarWindow.pillCenterX(notifPill))
                onHovered: topbarWindow.notificationsHovered()
                onMiddleClicked: topbarWindow.focusToggleRequested()
                onRightClicked: topbarWindow.focusToggleRequested()
            }
            StatPill {
                id: hassPill
                visible: topbarWindow.showHass && topbarWindow.onHomeNetwork
                icon: "󰋜"
                value: ""
                tint: topbarWindow.hassConnected() ? topbarWindow.themeAccent : topbarWindow.themeSecond
                onActivated: topbarWindow.hassClicked(topbarWindow.pillCenterX(hassPill))
                onHovered: topbarWindow.hassHovered()
                onRightClicked: topbarWindow.hassService.refresh()
            }
            StatPill {
                id: systemPill
                visible: topbarWindow.showSystem
                icon: ""
                iconSource: Qt.resolvedUrl("nixos-snowflake.png")
                value: ""
                tint: topbarWindow.themeAccent
                tintIcon: true
                onActivated: topbarWindow.systemClicked(topbarWindow.pillCenterX(systemPill))
                onHovered: topbarWindow.systemHovered()
                onRightClicked: topbarWindow.systemService.lock()
            }
        }

        Item {
            id: clockArea
            visible: topbarWindow.showClock
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: topbarWindow.flatMode ? 0 : 14
            width: visible ? clockColumn.implicitWidth + 16 : 0
            height: visible ? (topbarWindow.flatMode ? topbarWindow.barHeight : clockColumn.implicitHeight + 8) : 0

            Rectangle {
                anchors.fill: parent
                radius: topbarWindow.flatMode ? 0 : 10
                color: topbarWindow.iconOnlyHover ? topbarWindow.pillBg : (clockMouse.pressed ? Qt.rgba(1, 1, 1, 0.12) : clockMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : topbarWindow.pillBg)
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
                    color: topbarWindow.iconOnlyHover ? (clockMouse.containsMouse ? topbarWindow.themeAccent : Qt.rgba(topbarWindow.themeFg.r, topbarWindow.themeFg.g, topbarWindow.themeFg.b, 0.55)) : topbarWindow.themeAccent
                    Behavior on color {
                        ColorAnimation {
                            duration: topbarWindow.hoverMs
                            easing.type: Easing.OutCubic
                        }
                    }
                    font {
                        family: topbarWindow.barFont
                        pixelSize: 12
                        weight: Font.Light
                        letterSpacing: 1.2
                    }
                    Timer {
                        interval: 10000
                        running: true
                        repeat: true
                        triggeredOnStart: true
                        onTriggered: {
                            clockTime.text = Qt.formatTime(new Date(), "h:mm AP");
                            clockDate.text = Qt.formatDate(new Date(), "ddd d MMM").toUpperCase();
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
                onContainsMouseChanged: if (containsMouse)
                    topbarWindow.clockHovered()
            }
        }

        Item {
            id: mediaPill
            visible: topbarWindow.showMedia && topbarWindow.mediaService.available && topbarWindow.mediaService.status !== "Stopped"
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter

            readonly property bool flat: topbarWindow.flatMode
            readonly property bool playing: topbarWindow.mediaService.playing
            readonly property color tint: playing ? topbarWindow.themeAccent : Qt.rgba(topbarWindow.themeFg.r, topbarWindow.themeFg.g, topbarWindow.themeFg.b, 0.55)

            width: mediaContent.implicitWidth + (flat ? 16 : 22)
            height: flat ? topbarWindow.barHeight : 26
            clip: true

            Behavior on width {
                NumberAnimation {
                    duration: 180
                    easing.type: Easing.OutCubic
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: mediaPill.flat ? 0 : 10
                color: topbarWindow.iconOnlyHover ? topbarWindow.pillBg : (mediaMouse.pressed ? Qt.rgba(1, 1, 1, 0.12) : mediaMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : topbarWindow.pillBg)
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
                        color: topbarWindow.iconOnlyHover ? (mediaMouse.containsMouse ? topbarWindow.themeAccent : Qt.rgba(topbarWindow.themeFg.r, topbarWindow.themeFg.g, topbarWindow.themeFg.b, 0.5)) : (mediaMouse.containsMouse ? mediaPill.tint : Qt.rgba(topbarWindow.themeFg.r, topbarWindow.themeFg.g, topbarWindow.themeFg.b, 0.75))
                        font {
                            family: topbarWindow.iconFont
                            pixelSize: 10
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
                            pixelSize: 10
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
                onContainsMouseChanged: if (containsMouse)
                    topbarWindow.mediaHovered()
                onWheel: event => {
                    if (event.angleDelta.y > 0)
                        topbarWindow.mediaService.next();
                    else if (event.angleDelta.y < 0)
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
                color: topbarWindow.activeTitle === "no active window" ? Qt.rgba(topbarWindow.themeFg.r, topbarWindow.themeFg.g, topbarWindow.themeFg.b, 0.4) : topbarWindow.themeFg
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

    component TrayIcon: Item {
        id: trayRoot
        required property var modelData

        width: 16
        height: 16

        readonly property var trayItem: trayRoot.modelData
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
            hoverEnabled: true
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

        width: flat ? (topbarWindow.showWorkspaceNumbers ? 28 : 18) : (noNumbers ? (isActive ? 30 : 14) : 28)
        height: flat ? topbarWindow.barHeight : (noNumbers ? 14 : 24)

        Behavior on width {
            NumberAnimation {
                duration: 240
                easing.type: Easing.OutCubic
            }
        }

        Rectangle {
            id: wsBase
            anchors.fill: parent
            radius: wsRoot.flat ? 0 : (wsRoot.noNumbers ? 4 : 9)

            color: (wsRoot.flat && topbarWindow.showWorkspaceNumbers) ? "transparent" : wsRoot.noNumbers ? (wsRoot.urgent && !wsRoot.isActive ? topbarWindow.themeWarm : Qt.rgba(topbarWindow.themeAccent.r, topbarWindow.themeAccent.g, topbarWindow.themeAccent.b, wsRoot.isActive ? 1.0 : wsMouse.containsMouse ? 0.7 : wsRoot.isOccupied ? 0.55 : 0.25)) : (wsMouse.pressed ? Qt.rgba(1, 1, 1, 0.12) : wsMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : wsRoot.urgent && !wsRoot.isActive ? Qt.rgba(topbarWindow.themeWarm.r, topbarWindow.themeWarm.g, topbarWindow.themeWarm.b, 0.18) : Qt.rgba(1, 1, 1, wsRoot.isOccupied ? 0.05 : 0.025))
            Behavior on color {
                ColorAnimation {
                    duration: topbarWindow.hoverMs
                    easing.type: Easing.OutCubic
                }
            }

            border.width: (wsRoot.noNumbers || wsRoot.flat) ? 0 : 1
            border.color: wsRoot.isActive ? "transparent" : wsRoot.urgent ? Qt.rgba(topbarWindow.themeWarm.r, topbarWindow.themeWarm.g, topbarWindow.themeWarm.b, 0.75) : wsMouse.containsMouse ? Qt.rgba(topbarWindow.themeAccent.r, topbarWindow.themeAccent.g, topbarWindow.themeAccent.b, 0.55) : Qt.rgba(1, 1, 1, wsRoot.isOccupied ? 0.16 : 0.06)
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
                color: wsRoot.isActive ? topbarWindow.themeRawBg : wsRoot.urgent ? topbarWindow.themeWarm : wsRoot.isOccupied ? topbarWindow.themeFg : Qt.rgba(topbarWindow.themeFg.r, topbarWindow.themeFg.g, topbarWindow.themeFg.b, 0.32)
                font {
                    family: topbarWindow.barFont
                    pixelSize: wsRoot.isActive ? 12 : 11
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
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: topbarWindow.niriService.focusWorkspace(topbarWindow.screen.name, wsRoot.wsId)
            onWheel: event => {
                topbarWindow.niriService.focusAdjacent(topbarWindow.screen.name, event.angleDelta.y > 0 ? -1 : 1);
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
        signal activated
        signal hovered
        signal middleClicked
        signal rightClicked
        signal scrolled(int delta)

        readonly property bool flat: topbarWindow.flatMode
        readonly property bool hasValue: statRoot.value !== ""
        readonly property bool slideValue: topbarWindow.moduleAnimationStyle === "slide"
        readonly property bool hasIconImage: statRoot.iconSource.toString() !== ""

        width: statContent.implicitWidth + (flat ? 16 : 22)
        height: flat ? topbarWindow.barHeight : 26
        clip: true

        Behavior on width {
            NumberAnimation {
                duration: 180
                easing.type: Easing.OutCubic
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: statRoot.flat ? 0 : 10
            color: topbarWindow.iconOnlyHover ? topbarWindow.pillBg : (statMouse.pressed ? Qt.rgba(1, 1, 1, 0.12) : statMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : topbarWindow.pillBg)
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
                opacity: !topbarWindow.iconOnlyHover && statMouse.containsMouse ? 0.18 : 0.0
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
                spacing: statRoot.hasValue ? 6 : 0

                Item {
                    id: statIconBox
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 16
                    Layout.alignment: Qt.AlignVCenter
                    readonly property color iconColor: topbarWindow.iconOnlyHover ? (statMouse.containsMouse ? topbarWindow.themeAccent : Qt.rgba(topbarWindow.themeFg.r, topbarWindow.themeFg.g, topbarWindow.themeFg.b, 0.5)) : ((statRoot.tintIcon || statMouse.containsMouse) ? statRoot.tint : Qt.rgba(topbarWindow.themeFg.r, topbarWindow.themeFg.g, topbarWindow.themeFg.b, 0.75))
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
                                pixelSize: 10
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
                        color: topbarWindow.themeFg
                        opacity: statRoot.slideValue ? 0.85 : (statRoot.hasValue ? 0.85 : 0.0)
                        font {
                            family: topbarWindow.barFont
                            pixelSize: 10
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
            onContainsMouseChanged: if (containsMouse)
                statRoot.hovered()
            onWheel: event => {
                statRoot.scrolled(event.angleDelta.y);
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
