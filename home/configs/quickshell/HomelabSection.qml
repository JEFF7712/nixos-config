import QtQuick

Column {
    id: root

    property QtObject homelabService: null
    property bool active: false
    property color themeFg: "#ffffff"
    property color themeAccent: "#ffffff"
    property color themeUrgent: "#f2a19a"
    property string barFont: "JetBrainsMono Nerd Font"

    readonly property var status: root.homelabService ? root.homelabService.status : ({})
    readonly property var groups: [[["Nodes", "cluster"], ["Flux", "flux"], ["Alerts", "alerts"]], [["CI", "ci"], ["Deployments", "failure"]], [["NAS", "nas"], ["Nix cache", "cache"], ["Hits · 24h", "hits"], ["Cache SSD", "space"]], [["NAS sync", "sync"], ["Backup", "backup"], ["Off-host", "offhost"]], [["Network", "network"], ["Checks", "canary"], ["Laptop", "deploy"]]]

    spacing: 8

    Repeater {
        model: root.groups

        delegate: Column {
            id: group
            required property var modelData
            width: root.width

            Repeater {
                model: group.modelData

                delegate: InfoRow {
                    required property var modelData
                    label: modelData[0]
                    value: root.status[modelData[1]] || (root.homelabService && root.homelabService.pending ? "..." : "unknown")
                    barFont: root.barFont
                    themeFg: value.includes("failed") || value === "offline" || value === "unreachable" ? root.themeUrgent : root.themeFg
                    active: root.active
                }
            }
        }
    }

    Row {
        spacing: 16

        Repeater {
            model: [["Laptop", "https://grafana.rupan.dev/d/laptop-health"], ["Fleet", "https://grafana.rupan.dev"], ["CI", "https://ci.rupan.dev" + (root.status.ciPath || "")], ["Failed", "https://ci.rupan.dev" + (root.status.failurePath || "")]]

            delegate: Item {
                id: link
                required property var modelData
                visible: modelData[0] !== "Failed" || !!root.status.failurePath
                width: linkText.implicitWidth + 3 + linkArrow.implicitWidth
                height: 26

                Text {
                    id: linkText
                    anchors.verticalCenter: parent.verticalCenter
                    text: link.modelData[0]
                    color: root.themeAccent
                    font {
                        family: root.barFont
                        pixelSize: 12
                        underline: linkMouse.containsMouse
                    }
                }

                Text {
                    id: linkArrow
                    anchors.left: linkText.right
                    anchors.leftMargin: 3
                    anchors.top: linkText.top
                    anchors.topMargin: -1
                    text: "\u2197"
                    color: root.themeAccent
                    opacity: linkMouse.containsMouse ? 1 : 0.7
                    font {
                        family: root.barFont
                        pixelSize: 9
                    }
                }

                MouseArea {
                    id: linkMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Qt.openUrlExternally(link.modelData[1])
                }
            }
        }
    }
}
