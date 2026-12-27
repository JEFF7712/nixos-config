import QtQuick
import "services" as Services

InfoPopup {
    id: root
    title: "SYSTEM"
    edgeSlide: true

    required property Services.SystemService systemService
    required property Services.NiriService niriService
    property color themeWarm: "#e6dcc6"
    property color themeUrgent: "#f2a19a"
    // Label of the action waiting for its confirming second click.
    property string armedAction: ""

    onShownChanged: {
        root.armedAction = "";
        if (shown)
            root.systemService.refreshLab();
    }

    readonly property string hostName: systemService.hostName !== "" ? systemService.hostName : "-"
    readonly property string kernel: systemService.kernel !== "" ? systemService.kernel : "-"
    readonly property string uptime: systemService.uptime !== "" ? systemService.uptime : "-"
    readonly property string cpuUsage: systemService.available ? systemService.cpuPercent + "%" : "-"
    readonly property string ramUsage: systemService.available ? systemService.ramUsedGiB.toFixed(1) + "G" : "-"
    readonly property string diskUsage: systemService.available ? systemService.diskPercent + "%" : "-"
    readonly property int ramPercent: systemService.available ? systemService.ramPercent : 0

    function percent(value) {
        const parsed = parseInt(String(value).replace("%", ""));
        return isNaN(parsed) ? 0 : Math.max(0, Math.min(100, parsed));
    }

    function systemMeta() {
        const parts = [];
        if (root.kernel !== "-")
            parts.push(root.kernel);
        if (root.systemService.nixGeneration !== "")
            parts.push("gen " + root.systemService.nixGeneration);
        return parts.join("  ");
    }

    Item {
        width: parent.width
        height: 38

        Column {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Text {
                width: parent.width
                text: root.hostName
                color: root.themeFg
                font {
                    family: root.barFont
                    pixelSize: 12
                    weight: Font.Medium
                }
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                text: root.systemMeta()
                color: Qt.rgba(root.themeFg.r, root.themeFg.g, root.themeFg.b, 0.44)
                font {
                    family: root.barFont
                    pixelSize: 10
                }
                elide: Text.ElideRight
            }
        }
    }

    InfoRow {
        label: "uptime"
        value: root.uptime
        barFont: root.barFont
        themeFg: root.themeFg
        active: root.shown
    }

    Repeater {
        model: [["Network", "network"], ["Checks", "canary"], ["Alerts", "alerts"], ["Nix cache", "cache"], ["Hits · 24h", "hits"], ["Cache SSD", "space"], ["Nodes", "cluster"], ["Flux", "flux"], ["CI", "ci"], ["Deployments", "failure"], ["NAS", "nas"], ["NAS sync", "sync"], ["Backup", "backup"], ["Off-host", "offhost"], ["Laptop", "deploy"]]
        delegate: InfoRow {
            required property var modelData
            label: modelData[0]
            value: root.systemService.lab[modelData[1]] || (root.systemService.labPending ? "..." : "unknown")
            barFont: root.barFont
            themeFg: value.includes("failed") || value === "offline" || value === "unreachable" ? root.themeUrgent : root.themeFg
            active: root.shown
        }
    }
    Row {
        spacing: 16
        Repeater {
            model: [["Laptop", "https://grafana.rupan.dev/d/laptop-health"], ["Fleet", "https://grafana.rupan.dev"], ["CI", "https://ci.rupan.dev" + (root.systemService.lab.ciPath || "")], ["Failed", "https://ci.rupan.dev" + (root.systemService.lab.failurePath || "")]]
            delegate: Text {
                required property var modelData
                visible: modelData[0] !== "Failed" || !!root.systemService.lab.failurePath
                text: modelData[0]
                color: root.themeAccent
                font.family: root.barFont
                font.pixelSize: 12
                height: 26
                verticalAlignment: Text.AlignVCenter
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Qt.openUrlExternally(parent.modelData[1])
                }
            }
        }
    }
    Rectangle {
        width: parent.width
        height: 1
        color: root.dividerColor
    }

    ResourceRow {
        label: "cpu"
        value: root.cpuUsage
        amount: root.percent(root.cpuUsage)
        themeFg: root.themeFg
        themeAccent: root.themeAccent
        pillBg: root.pillBg
        flatMode: root.flatMode
    }

    ResourceRow {
        label: "ram"
        value: root.ramUsage
        amount: root.ramPercent
        themeFg: root.themeFg
        themeAccent: root.themeAccent
        pillBg: root.pillBg
        flatMode: root.flatMode
    }

    ResourceRow {
        label: "disk"
        value: root.diskUsage
        amount: root.percent(root.diskUsage)
        themeFg: root.themeFg
        themeAccent: root.themeAccent
        pillBg: root.pillBg
        flatMode: root.flatMode
    }

    Rectangle {
        width: parent.width
        height: 1
        color: root.dividerColor
    }

    SystemAction {
        icon: "󰌾"
        label: "lock"
        themeFg: root.themeFg
        themeAccent: root.themeAccent
        onActivated: {
            root.systemService.lock();
            root.close();
        }
    }

    SystemAction {
        icon: "󰒲"
        label: "sleep"
        themeFg: root.themeFg
        themeAccent: root.themeAccent
        onActivated: {
            root.systemService.suspend();
            root.close();
        }
    }

    SystemAction {
        icon: "󰍃"
        label: "logout"
        confirm: true
        themeFg: root.themeFg
        themeAccent: root.themeAccent
        onActivated: {
            root.niriService.quitSession();
            root.close();
        }
    }

    SystemAction {
        icon: "󰜉"
        label: "restart"
        confirm: true
        warm: true
        themeFg: root.themeFg
        themeAccent: root.themeWarm
        onActivated: {
            root.systemService.reboot();
            root.close();
        }
    }

    SystemAction {
        icon: "󰐥"
        label: "shutdown"
        confirm: true
        warm: true
        themeFg: root.themeFg
        themeAccent: root.themeUrgent
        onActivated: {
            root.systemService.powerOff();
            root.close();
        }
    }

    component ResourceRow: Item {
        id: rowRoot
        property string label: ""
        property string value: "-"
        property int amount: 0
        property color themeFg: "#ffffff"
        property color themeAccent: "#ffffff"
        property color pillBg: Qt.rgba(1, 1, 1, 0.05)
        property bool flatMode: false

        width: parent.width
        height: 24

        Text {
            id: labelText
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: rowRoot.label
            color: Qt.rgba(rowRoot.themeFg.r, rowRoot.themeFg.g, rowRoot.themeFg.b, 0.55)
            font {
                family: root.barFont
                pixelSize: 11
            }
        }

        Rectangle {
            anchors.left: labelText.right
            anchors.right: valueText.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            height: 4
            radius: rowRoot.flatMode ? 0 : 2
            color: root.trackColor

            Rectangle {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width * Math.max(0, Math.min(100, rowRoot.amount)) / 100
                height: parent.height
                radius: parent.radius
                color: rowRoot.flatMode ? rowRoot.themeAccent : Qt.rgba(rowRoot.themeAccent.r, rowRoot.themeAccent.g, rowRoot.themeAccent.b, 0.72)
                Behavior on width {
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }

        Text {
            id: valueText
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: rowRoot.value
            color: rowRoot.themeFg
            font {
                family: root.barFont
                pixelSize: 11
                weight: Font.Medium
            }
        }
    }

    component SystemAction: Item {
        id: actionRoot
        property string icon: ""
        property string label: ""
        property bool warm: false
        property bool confirm: false
        readonly property bool armed: confirm && root.armedAction === label
        property color themeFg: "#ffffff"
        property color themeAccent: "#ffffff"
        signal activated

        width: parent.width
        height: 26

        Rectangle {
            anchors.fill: parent
            radius: root.flatMode ? 0 : 6
            color: actionRoot.armed || actionMouse.pressed ? root.pressFill : actionMouse.containsMouse ? root.hoverFill : "transparent"
            Behavior on color {
                ColorAnimation {
                    duration: 140
                    easing.type: Easing.OutCubic
                }
            }
        }

        Text {
            id: iconText
            anchors.left: parent.left
            anchors.leftMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            horizontalAlignment: Text.AlignHCenter
            text: actionRoot.icon
            color: actionRoot.warm || (root.flatMode && actionMouse.containsMouse) ? actionRoot.themeAccent : Qt.rgba(actionRoot.themeFg.r, actionRoot.themeFg.g, actionRoot.themeFg.b, 0.68)
            font {
                family: root.barFont
                pixelSize: 12
            }
        }

        Text {
            anchors.left: iconText.right
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: actionRoot.armed ? actionRoot.label + ", click again" : actionRoot.label
            color: actionRoot.warm || (root.flatMode && actionMouse.containsMouse) ? actionRoot.themeAccent : Qt.rgba(actionRoot.themeFg.r, actionRoot.themeFg.g, actionRoot.themeFg.b, 0.86)
            font {
                family: root.barFont
                pixelSize: 11
                weight: actionRoot.warm ? Font.Medium : Font.Normal
            }
        }

        MouseArea {
            id: actionMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onExited: if (actionRoot.armed)
                root.armedAction = ""
            onClicked: {
                if (actionRoot.confirm && !actionRoot.armed) {
                    root.armedAction = actionRoot.label;
                    return;
                }
                actionRoot.activated();
            }
        }
    }
}
