import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: panel
    required property string daemonState
    required property bool osdSuppressed
    required property var audio
    required property var style
    readonly property bool busy: daemonState === "transcribing"
    property var levels: []

    visible: !osdSuppressed && (busy || daemonState === "recording" || daemonState === "streaming")
    onVisibleChanged: levels = []
    anchors.bottom: true
    margins.bottom: 48
    implicitWidth: 120
    implicitHeight: 44
    color: "transparent"
    mask: Region {}
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "voxtype-osd"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Timer {
        running: panel.visible && !panel.busy
        repeat: true
        interval: 50
        onTriggered: panel.levels = panel.levels.slice(-12).concat(Math.min(1, Math.sqrt(panel.audio.rms * 12)))
    }

    Rectangle {
        anchors.centerIn: parent
        width: panel.busy ? 58 : 106
        height: 36
        radius: 18
        color: "#f218191e"
        border.color: "#32ffffff"
        Behavior on width {
            NumberAnimation {
                duration: 140
                easing.type: Easing.OutCubic
            }
        }

        Row {
            anchors.centerIn: parent
            visible: !panel.busy
            spacing: 10
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 7
                height: 7
                radius: 4
                color: "#ff736e"
            }
            Row {
                height: 22
                spacing: 2
                Repeater {
                    model: 13
                    Rectangle {
                        required property int index
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        radius: 1.5
                        height: 3 + 18 * (panel.levels[index] || 0)
                        color: "#f4f4f7"
                        Behavior on height {
                            NumberAnimation {
                                duration: 65
                            }
                        }
                    }
                }
            }
        }

        Row {
            anchors.centerIn: parent
            visible: panel.busy
            spacing: 5
            Repeater {
                model: 3
                Rectangle {
                    required property int index
                    width: 5
                    height: 5
                    radius: 3
                    color: "#e5deff"
                    SequentialAnimation on opacity {
                        running: panel.visible && panel.busy
                        loops: Animation.Infinite
                        PauseAnimation {
                            duration: index * 100
                        }
                        NumberAnimation {
                            to: 0.3
                            duration: 220
                        }
                        NumberAnimation {
                            to: 1
                            duration: 220
                        }
                        PauseAnimation {
                            duration: 300 - index * 100
                        }
                    }
                }
            }
        }
    }
}
