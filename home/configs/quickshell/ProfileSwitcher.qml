import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: root

    property bool shown: false
    property var profiles: []
    property string activeProfile: ""
    property int focusedIndex: -1
    property color themeFg: "#ffffff"
    property color themeBg: "#cc141414"
    property color themeAccent: "#ffffff"
    property color themeRawBg: "#141414"
    property bool flatMode: false
    property int barRadius: 12
    property string barFont: "JetBrainsMono Nerd Font"
    readonly property int tileRadius: flatMode ? 0 : 10

    signal closeRequested
    signal focusRequested(index: int)
    signal activateRequested(name: string)

    WlrLayershell.namespace: "quickshell-profile-switcher"
    WlrLayershell.layer: WlrLayer.Overlay
    // Exclusive while shown so arrows/Return/Escape work immediately without
    // clicking first; None while hidden so no focus is held.
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    visible: shown
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusiveZone: -1
    color: "transparent"

    Shortcut {
        sequence: "Escape"
        onActivated: root.closeRequested()
    }
    Shortcut {
        sequence: "Return"
        onActivated: if (root.focusedIndex >= 0)
            root.activateRequested(root.profiles[root.focusedIndex])
    }
    Shortcut {
        sequence: "Right"
        onActivated: root.focusRequested(Math.min(root.profiles.length - 1, Math.max(0, root.focusedIndex) + 1))
    }
    Shortcut {
        sequence: "Left"
        onActivated: root.focusRequested(Math.max(0, (root.focusedIndex < 0 ? 1 : root.focusedIndex) - 1))
    }
    Shortcut {
        sequence: "Down"
        onActivated: root.focusRequested(Math.min(root.profiles.length - 1, (root.focusedIndex < 0 ? 0 : root.focusedIndex) + grid.columns))
    }
    Shortcut {
        sequence: "Up"
        onActivated: root.focusRequested(Math.max(0, (root.focusedIndex < 0 ? 0 : root.focusedIndex) - grid.columns))
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.closeRequested()
    }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(parent.width * 0.78, grid.implicitWidth + 36)
        height: grid.implicitHeight + 36
        radius: root.flatMode ? 0 : 18
        color: root.themeBg
        border.width: 1
        border.color: Qt.rgba(root.themeFg.r, root.themeFg.g, root.themeFg.b, 0.14)
        opacity: root.shown ? 1.0 : 0.0
        scale: root.shown ? 1.0 : 0.96
        Behavior on opacity {
            NumberAnimation {
                duration: 180
                easing.type: Easing.OutCubic
            }
        }
        Behavior on scale {
            SpringAnimation {
                spring: 3.5
                damping: 0.55
                mass: 0.7
            }
        }

        MouseArea {
            anchors.fill: parent
        }

        Grid {
            id: grid
            anchors.centerIn: parent
            columns: 3
            rowSpacing: 14
            columnSpacing: 14

            Repeater {
                model: root.profiles

                Item {
                    id: tile
                    width: 240
                    height: 165

                    property bool hovered: tileMouse.containsMouse
                    property bool isActive: modelData === root.activeProfile
                    property bool isFocused: index === root.focusedIndex
                    property bool highlight: hovered || isFocused

                    Rectangle {
                        anchors.fill: parent
                        radius: root.tileRadius
                        color: "transparent"
                        border.width: tile.highlight ? 2 : 1
                        border.color: tile.highlight ? root.themeAccent : Qt.rgba(root.themeFg.r, root.themeFg.g, root.themeFg.b, tile.isActive ? 0.5 : 0.12)
                        Behavior on border.color {
                            ColorAnimation {
                                duration: 120
                            }
                        }
                    }

                    Item {
                        anchors.fill: parent
                        anchors.margins: 4
                        layer.enabled: true
                        layer.smooth: true
                        layer.effect: MultiEffect {
                            maskEnabled: true
                            maskSource: mask
                            maskThresholdMin: 0.5
                        }

                        Image {
                            anchors.fill: parent
                            source: Qt.resolvedUrl(Quickshell.env("HOME") + "/nixos-assets/previews/" + modelData + ".png")
                            fillMode: Image.PreserveAspectCrop
                            cache: true
                            asynchronous: true
                            smooth: true
                        }
                    }

                    Item {
                        id: mask
                        anchors.fill: parent
                        anchors.margins: 4
                        layer.enabled: true
                        visible: false
                        Rectangle {
                            anchors.fill: parent
                            radius: root.flatMode ? 0 : 7
                            color: "white"
                        }
                    }

                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottomMargin: 10
                        width: tileLabel.implicitWidth + 16
                        height: 20
                        radius: root.flatMode ? 0 : 6
                        color: tile.isActive ? root.themeAccent : root.themeRawBg

                        Text {
                            id: tileLabel
                            anchors.centerIn: parent
                            text: modelData
                            color: tile.isActive ? root.themeRawBg : root.themeFg
                            font.family: root.barFont
                            font.pixelSize: 11
                            font.weight: Font.Medium
                        }
                    }

                    MouseArea {
                        id: tileMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.focusRequested(index)
                        onClicked: root.activateRequested(modelData)
                    }
                }
            }
        }
    }
}
